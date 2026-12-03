/// Stable identity is independent of display position and save format.
abstract final class CampaignCatalog {
  /// Chapters whose painted background and chapter card are byte-for-byte
  /// the same as an earlier chapter's: they load that chapter's files, so
  /// each picture ships once. Keyed by chapter id, valued by the id whose
  /// files they share.
  static const Map<String, String> _sharedArt = {
    'bone_pit': 'chainworks',
    'shadow_gallery': 'chainworks',
    'abandoned_ward': 'chainworks',
    'servants_passage': 'crypt',
    'bell_foundry': 'crypt',
    'coffin_gallery': 'cage',
    'halls': 'cage',
    'children': 'cage',
    'floodworks': 'caves',
    'chandeliers': 'caves',
    'drainways': 'caves',
    'chase': 'drowned_quarry',
    'clock_tower': 'drowned_quarry',
    'furnace_passage': 'drowned_quarry',
    'lower_castle': 'sluice_tunnels',
    'organ_loft': 'sluice_tunnels',
    'mill': 'sluice_tunnels',
  };

  /// The id whose background and chapter card files chapter [id] uses.
  static String artId(String id) => _sharedArt[id] ?? id;

  static const ids = <String>[
    "home",
    "old_orchard",
    "hunters_road",
    "graveyard",
    "forest",
    "cage",
    "chainworks",
    "caves",
    "sluice_tunnels",
    "drowned_quarry",
    "crypt",
    "coffin_gallery",
    "bone_pit",
    "floodworks",
    "lower_castle",
    "chase",
    "servants_passage",
    "halls",
    "shadow_gallery",
    "chandeliers",
    "organ_loft",
    "clock_tower",
    "bell_foundry",
    "watchers_walk",
    "children",
    "abandoned_ward",
    "drainways",
    "mill",
    "broken_aqueduct",
    "black_reservoir",
    "furnace_passage",
    "outer_ramparts",
    "great_gate",
    "moat",
    "storm",
    "shattered_coast",
    "last_watch",
    "eastern_woods",
    "homeward_road",
    "dawn",
  ];
  static const titles = <String>[
    "Home",
    "Old Orchard",
    "Hunters’ Road",
    "Graveyard",
    "The Night Forest",
    "The Cage",
    "Chainworks",
    "The Caves",
    "Sluice Tunnels",
    "Drowned Quarry",
    "The Crypt",
    "Coffin Gallery",
    "The Bone Pit",
    "Floodworks",
    "Lower Castle",
    "The Chase",
    "Servants’ Passage",
    "The Halls",
    "Shadow Gallery",
    "The Chandeliers",
    "Organ Loft",
    "The Clock Tower",
    "Bell Foundry",
    "Watchers’ Walk",
    "The Children",
    "Abandoned Ward",
    "Drainways",
    "The Mill",
    "Broken Aqueduct",
    "Black Reservoir",
    "Furnace Passage",
    "Outer Ramparts",
    "The Great Gate",
    "The Moat",
    "The Storm",
    "Shattered Coast",
    "Last Watch",
    "Eastern Woods",
    "Homeward Road",
    "Dawn",
  ];
  static const legacyPositions = <int>[
    1,
    5,
    6,
    8,
    11,
    13,
    16,
    18,
    20,
    22,
    25,
    28,
    33,
    35,
    40,
  ];
  static int indexOf(String id) => ids.indexOf(id);
  static int migrateIndex(int old) => legacyPositions[old.clamp(0, 14)] - 1;
  static String roman(int value) {
    var n = value;
    final out = StringBuffer();
    for (final entry in const [
      (40, 'XL'),
      (10, 'X'),
      (9, 'IX'),
      (5, 'V'),
      (4, 'IV'),
      (1, 'I'),
    ]) {
      while (n >= entry.$1) {
        out.write(entry.$2);
        n -= entry.$1;
      }
    }
    return out.toString();
  }
}
