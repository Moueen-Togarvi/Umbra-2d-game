import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../chapters/campaign_catalog.dart';
import '../platform/cloud_save.dart';

/// One atomic, versioned record. Checkpoints restore authored safe states.
class ProgressStore {
  ProgressStore.memory([this._reached = 0])
    : _prefs = null,
      _current = _reached,
      weaponTiers = {},
      equippedWeapons = [null, null, null],
      activeWeaponSlot = 0,
      weaponPickups = {};
  ProgressStore._(
    this._prefs,
    this._reached,
    this._current,
    this.checkpoint, {
    required this.weaponTiers,
    required this.equippedWeapons,
    required this.activeWeaponSlot,
    required this.weaponPickups,
  });
  final SharedPreferences? _prefs;
  static const key = 'umbra.campaign.v3';

  /// The chapters' room layout. A saved checkpoint is an index into a
  /// chapter's checkpoints, so when the layout changes (2: the shorter
  /// chapters of 2026-12-03) an old one could name the wrong room: it is
  /// dropped once, and Continue starts that chapter from its beginning.
  static const layout = 2;
  static const backupKey = 'umbra.campaign.v3.backup';
  static const _legacyKey = 'umbra.campaign.v2';
  static const _legacyBackupKey = 'umbra.campaign.v2.backup';
  bool saveFailed = false;
  int _reached, _current;
  String? checkpoint;
  Map<String, int> weaponTiers;
  List<String?> equippedWeapons;
  int activeWeaponSlot;
  Set<int> weaponPickups;

  /// This run through the current chapter, kept with its checkpoint so
  /// Continue carries it on: fireflies taken, deaths, seconds played.
  Set<int> runFireflies = {};
  int runDeaths = 0;
  double runSeconds = 0;

  /// The best stars (1–3) earned in each chapter, by chapter id.
  Map<String, int> stars = {};
  Future<void> _pending = Future.value();
  int get reached => _reached;
  int get current => _current;
  bool get canContinue => _current > 0 || checkpoint != null;

  static Future<ProgressStore> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final recordKey in [key, backupKey, _legacyKey, _legacyBackupKey]) {
        final raw = prefs.getString(recordKey);
        if (raw != null) {
          try {
            final data = jsonDecode(raw) as Map<String, dynamic>;
            final reached = CampaignCatalog.indexOf(data['furthest'] as String);
            final current = CampaignCatalog.indexOf(data['chapter'] as String);
            final version = data['version'];
            if ((version == 2 || version == 3) &&
                reached >= 0 &&
                current >= 0 &&
                current <= reached) {
              // Version 2 predates weapons: chapters after the first start
              // with the whole kit, and Chapter 1 teaches it again.
              final migratedTiers = <String, int>{};
              final migratedPickups = <int>{};
              final tiersRaw = data['weapons'];
              final slotsRaw = data['equipped'];
              final pickupsRaw = data['pickups'];
              final bool sameLayout =
                  (data['layout'] as num?)?.toInt() == layout;
              final store = ProgressStore._(
                prefs,
                reached,
                current,
                sameLayout ? data['checkpoint'] as String? : null,
                weaponTiers: version == 3 && tiersRaw is Map
                    ? {
                        for (final entry in tiersRaw.entries)
                          if (entry.key is String && entry.value is num)
                            entry.key as String: (entry.value as num)
                                .toInt()
                                .clamp(1, 4),
                      }
                    : migratedTiers,
                equippedWeapons: version == 3 && slotsRaw is List
                    ? [
                        for (var i = 0; i < 3; i++)
                          i < slotsRaw.length && slotsRaw[i] is String
                              ? slotsRaw[i] as String
                              : null,
                      ]
                    : [
                        ...migratedTiers.keys.take(3),
                        ...List<String?>.filled(
                          (3 - migratedTiers.length).clamp(0, 3),
                          null,
                        ),
                      ],
                activeWeaponSlot:
                    (data['activeWeaponSlot'] as num?)?.toInt().clamp(0, 2) ??
                    0,
                weaponPickups: version == 3 && pickupsRaw is List
                    ? {
                        for (final value in pickupsRaw)
                          if (value is num && value >= 0 && value < 40)
                            value.toInt(),
                      }
                    : migratedPickups,
              );
              store._readRun(data);
              if (version == 2 || !sameLayout) await store._save();
              return store;
            }
          } catch (_) {
            /* Recover using the untouched legacy record. */
          }
        }
      }
      final old = prefs.getInt('umbra.reachedChapter') ?? 0;
      final migrated = CampaignCatalog.migrateIndex(old);
      final store = ProgressStore._(
        prefs,
        migrated,
        migrated,
        null,
        weaponTiers: {},
        equippedWeapons: [null, null, null],
        activeWeaponSlot: 0,
        weaponPickups: {},
      );
      await store._save();
      return store;
    } catch (_) {
      return ProgressStore.memory();
    }
  }

  void _readRun(Map<String, dynamic> data) {
    final run = data['run'];
    if (run is Map && run['chapter'] == CampaignCatalog.ids[_current]) {
      final fireflies = run['fireflies'];
      runFireflies = {
        if (fireflies is List)
          for (final value in fireflies)
            if (value is num) value.toInt(),
      };
      runDeaths = (run['deaths'] as num?)?.toInt() ?? 0;
      runSeconds = (run['seconds'] as num?)?.toDouble() ?? 0;
    }
    final best = data['stars'];
    if (best is Map) {
      stars = {
        for (final entry in best.entries)
          if (entry.key is String && entry.value is num)
            entry.key as String: (entry.value as num).toInt().clamp(1, 3),
      };
    }
  }

  void _resetRun() {
    runFireflies = {};
    runDeaths = 0;
    runSeconds = 0;
  }

  /// The best stars for chapter [index] so far, 0 if never finished.
  int starsFor(int index) => stars[CampaignCatalog.ids[index]] ?? 0;

  /// Keeps [earned] for chapter [index] if it beats the best so far.
  Future<void> recordStars(int index, int earned) {
    final id = CampaignCatalog.ids[index];
    if (earned <= (stars[id] ?? 0)) return Future.value();
    stars[id] = earned.clamp(1, 3);
    return _save();
  }

  Future<void> _save() {
    final value = jsonEncode({
      'version': 3,
      'layout': layout,
      'furthest': CampaignCatalog.ids[_reached],
      'chapter': CampaignCatalog.ids[_current],
      'checkpoint': checkpoint,
      'weapons': weaponTiers,
      'equipped': equippedWeapons,
      'activeWeaponSlot': activeWeaponSlot,
      'pickups': weaponPickups.toList()..sort(),
      'run': {
        'chapter': CampaignCatalog.ids[_current],
        'fireflies': runFireflies.toList()..sort(),
        'deaths': runDeaths,
        'seconds': runSeconds,
      },
      'stars': stars,
    });
    _pending = _pending.then((_) async {
      if (_prefs == null) return;
      for (var attempt = 0; attempt < 3; attempt++) {
        try {
          if (!await _prefs.setString(key, value)) {
            throw StateError('Progress write failed');
          }
          saveFailed = false;
          await _prefs.setString(backupKey, value);
          CloudSave.schedule();
          return;
        } catch (_) {
          saveFailed = true;
          if (attempt < 2) {
            await Future<void>.delayed(
              Duration(milliseconds: 100 * (attempt + 1)),
            );
          }
        }
      }
    });
    return _pending;
  }

  Future<void> reach(int index) {
    if (index < 0 || index >= CampaignCatalog.ids.length) return Future.value();
    if (index > _reached) _reached = index;
    return _save();
  }

  Future<void> enter(int index, {bool resume = false}) {
    if (index < 0 || index >= CampaignCatalog.ids.length) return Future.value();
    if (!resume || _current != index) {
      checkpoint = null;
      _resetRun();
    }
    _current = index;
    if (index > _reached) _reached = index;
    return _save();
  }

  Future<void> saveCheckpoint(String chapterId, String checkpointId) {
    if (CampaignCatalog.ids[_current] != chapterId) return Future.value();
    checkpoint = checkpointId;
    return _save();
  }

  Future<void> saveWeaponState({
    required Map<String, int> tiers,
    required List<String?> equipped,
    required int activeSlot,
    int? collectedChapter,
    bool clearPickups = false,
  }) {
    weaponTiers = {
      for (final entry in tiers.entries) entry.key: entry.value.clamp(1, 4),
    };
    equippedWeapons = [
      for (var i = 0; i < 3; i++) i < equipped.length ? equipped[i] : null,
    ];
    activeWeaponSlot = activeSlot.clamp(0, 2);
    if (clearPickups) weaponPickups = {};
    if (collectedChapter != null) weaponPickups.add(collectedChapter);
    return _save();
  }
}
