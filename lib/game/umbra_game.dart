import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/flame.dart';
import 'package:flame/components.dart' show Component;
import 'package:flame/input.dart' show HasKeyboardHandlerComponents;
import 'package:flame_forge2d/flame_forge2d.dart';
import 'package:flutter/foundation.dart'
    show kIsWeb, mapEquals, visibleForTesting;
import 'package:flutter/services.dart' show HapticFeedback;

import '../config/game_config.dart';
import '../config/game_settings.dart';
import '../character/character_interactions.dart';
import '../audio/ambient_audio.dart';
import '../audio/sound_bank.dart';
import '../config/palette.dart';
import '../combat/combat_controller.dart';
import '../combat/combat_fx.dart';
import '../combat/combat_target.dart';
import '../combat/projectile.dart';
import '../combat/weapons.dart';
import '../entities/player.dart';
import '../entities/weapon_pickup.dart';
import '../input/keyboard_input.dart';
import '../input/player_intent.dart';
import '../input/touch_controls.dart';
import '../render/render_quality.dart';
import '../render/debug_hud.dart';
import '../render/death_feedback.dart';
import '../render/fog_backdrop.dart';
import '../render/chapter_backdrop.dart';
import '../render/npc_atlas.dart';
import '../render/foreground_overlay.dart';
import '../render/firefly_counter.dart';
import '../render/gameplay_guidance.dart';
import '../story/chapter_card.dart';
import '../story/chapter_director.dart';
import '../chapters/chapter.dart';
import '../story/night_bat.dart';
import '../story/progress_store.dart';
import '../world/checkpoint_service.dart';
import '../world/death_sequence.dart';
import '../world/level.dart';
import '../world/stage.dart';

/// The root of the game.
///
/// Its only jobs are to configure the physics world, set up the camera, and
/// wire the input layer to the level. It deliberately contains no gameplay
/// logic: the moment a game class starts knowing how jumping works, it is on
/// its way to becoming the God class that every other file has to import.
///
/// ## Why [Forge2DGame] rather than a plain FlameGame
///
/// [Forge2DGame] owns a [Forge2DWorld], which wraps a Box2D world and steps it
/// once per frame before dispatching the contact events that step produced. It
/// also swaps in a viewfinder that understands the metres-to-pixels conversion,
/// so the rest of the code can think purely in metres.
///
/// ## Two ways to run
///
/// By default the game opens the proving ground, the 96 m test level every
/// physics and character test runs on. With [campaign] it is the real game:
/// the title over the first scene, then the chapters of the story one after
/// another, run by a [ChapterDirector].
class UmbraGame extends Forge2DGame with HasKeyboardHandlerComponents {
  /// [debugTools] adds the on-screen development buttons; it defaults to
  /// on only in `UMBRA_DEBUG` builds.
  UmbraGame({
    this.debugTools = DebugHud.enabled,
    this.campaign = false,
    ProgressStore? progress,
    GameSettings? settings,
    this.audioEnabled = false,
  }) : settings = settings ?? GameSettings(),
       progress = progress ?? ProgressStore.memory(),
       super(
         // Gravity is handed to the physics world at construction. Positive y is
         // downwards in Flame's coordinate system.
         gravity: GameConfig.gravity,
         world: _ProfiledWorld(),

         // How large a metre is on screen. This is a *rendering* setting: change
         // it and the game looks bigger, but the simulation is bit-for-bit
         // identical. Older versions of flame_forge2d abused the camera's `zoom`
         // for this, which conflated "how big is the world" with "how far is the
         // camera zoomed in". They are separate here.
         metersToPixels: GameConfig.metersToPixels,
       );

  final bool debugTools;
  final GameSettings settings;

  /// Explicitly enabled by the application; headless physics tools stay silent.
  final bool audioEnabled;

  /// Whether this is the story rather than the proving ground.
  final bool campaign;

  /// The furthest chapter reached, kept between runs.
  final ProgressStore progress;

  /// The sword and the stars: what Chapter 1 gives him, and every later
  /// chapter starts with.
  late final CombatKit kit = CombatKit(
    hasSword: !campaign,
    hasShuriken: !campaign,
  );
  late final CombatController combat = CombatController(
    kit: kit,
    intent: _intent,
    onCue: _combatCue,
    onKill: _onKill,
  );

  /// The frame held still when a blow kills, counting down.
  double _hitStop = 0;

  /// Runs the story when [campaign] is set.
  ChapterDirector? director;

  /// The shared intent object that input writes to and the player reads from.
  final PlayerIntent _intent = PlayerIntent();
  PlayerIntent get intent => _intent;
  late final AmbientAudio _audio = AmbientAudio(
    settings: settings,
    outputEnabled: audioEnabled,
  );
  void unlockAudio() => _audio.unlock();

  /// A tap or click on the screen: the touch buttons come back.
  void noteScreenInput({bool touch = false}) =>
      _intent.noteScreenInput(touch: touch);

  /// The platform reports a desktop computer: see PlayerIntent.desktopDevice.
  set desktopDevice(bool value) => _intent.desktopDevice = value;

  /// No on-screen buttons at all, Pause included: only for clean captures
  /// (store shots and preview videos), never in play.
  bool hideHud = false;
  double _controlScale = 1;
  bool _leftHanded = false;
  Map<String, Offset> _controlPositions = {};
  int _heardLandings = 0, _heardSits = 0;
  bool _combatWasDead = false;
  double _interactionSoundCooldown = 0;
  bool _controlsMounted = false;
  late final GameplayGuidance _guidance;
  bool _performanceReduced = false;
  double _lowFpsSeconds = 0;

  /// Owns the held-state of the on-screen walk buttons. Held as a field because
  /// the button callbacks close over it and it has to outlive [onLoad].
  late final TouchControls _touchControls = TouchControls(
    _intent,
    settings: settings,
    onRope: () => _player?.isOnRope ?? false,
    debugVisible: () => _debugVisible,
    hidden: () =>
        hideHud ||
        _stage == null ||
        isGameplayPaused ||
        _intent.isScripted ||
        (_stage?.controlsHidden ?? false) ||
        (director?.hidesControls ?? false),
    onPause: pauseGameplay,
    hasSword: () => kit.hasSword,
    hasShuriken: () => kit.hasShuriken,
    threatNear: () => _threatNear,
    stars: () => kit.stars,
    attackReadiness: () => combat.readiness,
    dashReadiness: () => _player?.dashReadiness ?? 1,
    nearCrate: () => _player?.canGrabCrate ?? false,
    prompt: () => _guidance.prompt,
    debugTools: debugTools,
  );

  /// Whether something he can fight is close: the Dash and Throw buttons
  /// show only then. Looked for four times a second, not every frame.
  bool get threatNear => _threatNear;
  bool _threatNear = false;
  double _threatClock = 0;
  static const double threatRange = 14;

  void _senseThreat(double dt) {
    _threatClock -= dt;
    if (_threatClock > 0) return;
    _threatClock = .25;
    final stage = _stage;
    final player = _player;
    // Bodies live in native Box2D: never read one that is gone.
    if (stage == null ||
        player == null ||
        !player.isMounted ||
        player.isRemoving ||
        !world.physicsWorld.isValid ||
        !player.body.isValid ||
        player.isDead) {
      _threatNear = false;
      return;
    }
    final at = player.body.position.clone();
    _threatNear = stage.descendants().whereType<CombatTarget>().any(
      (t) =>
          t.canReceiveCombatHit &&
          (t.combatPosition.x - at.x).abs() < threatRange &&
          (t.combatPosition.y - at.y).abs() < 8,
    );
  }

  static const String pauseOverlay = 'pause';
  bool get isGameplayPaused => overlays.isActive(pauseOverlay);

  /// The main menu covers the whole screen: nothing of the world shows, so
  /// none of it is drawn (the stage behind it keeps its sound).
  bool coveredByMenu = false;

  /// What Android's back does while the main menu is up; the menu sets it.
  VoidCallback? titleBack;

  @override
  void render(Canvas canvas) {
    if (coveredByMenu) return;
    super.render(canvas);
  }

  /// Android's back button: the menu handles its own; in play it pauses,
  /// and paused it plays on. It never drops out of the game mid-chapter.
  void backPressed() {
    if (director?.showingTitle ?? false) {
      titleBack?.call();
    } else if (director?.awaitingChoice ?? false) {
      // The completed chapter stays put until one of its choices is made.
    } else if (isGameplayPaused) {
      resumeGameplay();
    } else {
      pauseGameplay();
    }
  }

  void pauseGameplay() {
    if (isGameplayPaused || (director?.hidesControls ?? false)) return;
    _touchControls.clear();
    _intent.clear();
    pauseEngine();
    overlays.add(pauseOverlay);
    _audio.pause();
  }

  void resumeGameplay() {
    if (!isGameplayPaused) return;
    overlays.remove(pauseOverlay);
    _simulationAccumulator = 0;
    resumeEngine();
    _audio.resume();
  }

  void resetFromPause() {
    final player = _player;
    if (player == null) return;
    deathSequence.cancel();
    final current = _stage;
    if (current is Chapter) {
      current.resetCurrentPuzzle();
    } else {
      checkpoints.respawn(player);
    }
    resumeGameplay();
  }

  Future<void> returnToTitle() async {
    if (director == null) return;
    deathSequence.cancel();
    resumeGameplay();
    await director!.start();
  }

  void _settingsChanged() {
    _audio.updateMix();
    if (_controlScale != settings.controlsScale ||
        _leftHanded != settings.leftHanded ||
        !mapEquals(_controlPositions, settings.controlPositions)) {
      _controlScale = settings.controlsScale;
      _leftHanded = settings.leftHanded;
      _controlPositions = Map.of(settings.controlPositions);
      _touchControls.removeButtons();
      camera.viewport.addAll(
        _touchControls.buildButtons(camera.viewport.virtualSize),
      );
    }
  }

  /// Respawn state: the current stage's.
  CheckpointService checkpoints = CheckpointService(
    initialCheckpoint: GameConfig.playerSpawn,
  );

  /// Plays out a death: the limp body, the fade to black, the respawn.
  late DeathSequence deathSequence = DeathSequence(checkpoints: checkpoints);

  /// The player, once the level has built it. The camera follows this.
  Player? _player;
  Player? get player => _player;

  /// The level or chapter being played.
  Stage? _stage;
  Stage? get stage => _stage;
  Component? _backdrop;

  /// Where the camera is heading. Kept separate from the camera's actual
  /// position so it can ease towards it.
  final Vector2 _cameraTarget = Vector2.zero();

  /// The smoothly following camera position, before any shake.
  final Vector2 _cameraBase = Vector2.zero();
  double _cameraVelocityX = 0;
  double _lookAhead = 0;

  /// Camera shake from hard landings: 0 to 1, dying away.
  double _trauma = 0;
  double _shakeClock = 0;
  int _seenLandings = 0;
  double get cameraTrauma => _trauma;

  static const double _simulationStep = 1 / 120;

  /// The most simulation ticks one displayed frame may run. Each tick
  /// updates the whole game, so letting a slow frame catch up with a dozen
  /// made the next frame slower still (a spiral on weak laptops in the
  /// browser). Below 30 FPS the game runs a little slow instead.
  static const int _maxTicksPerFrame = 4;
  double _simulationAccumulator = 0;
  bool _debugVisible = DebugHud.enabled;
  double _fps = 0, _frameElapsed = 0;
  int _displayFrames = 0;
  double get framesPerSecond => _fps;
  double get physicsMilliseconds => (world as _ProfiledWorld).stepMilliseconds;
  bool get debugVisible => _debugVisible;

  @override
  Color backgroundColor() => Palette.background;

  @override
  Future<void> onLoad() async {
    // This await is mandatory and must come first.
    //
    // Forge2DGame.onLoad initialises the physics backend, and on the web that
    // means fetching and instantiating the Box2D WebAssembly module. Creating
    // any body before it finishes throws. Native builds happen to be
    // synchronous, so forgetting this line produces code that works perfectly
    // on desktop and dies on the web.
    await super.onLoad();

    // Every piece of baked art, up front. The backdrop and the ground pull
    // them from the cache by name; loading here means no component has to
    // wait on the network mid-frame.
    //
    // If the assets are missing — which is the case in a bare test binding —
    // the scenery simply does not draw. The physics does not depend on it.
    await _loadArt();
    // Only a browser needs a tap before it plays anything: on a phone the
    // menu's music starts as the game opens.
    if (!kIsWeb) unawaited(_audio.unlock());
    _controlScale = settings.controlsScale;
    _controlPositions = Map.of(settings.controlPositions);
    settings.addListener(_settingsChanged);

    // Frame a 16 x 9 m window on the world, in metres. Flame fits it to the
    // screen and keeps it fitted through resizes; a wider phone sees more of
    // the level to the sides rather than a stretched picture.
    camera.viewfinder.visibleGameSize = Vector2(
      GameConfig.cameraVisibleWidth,
      GameConfig.cameraVisibleHeight,
    );

    // Out-of-focus shapes and the lens in front of the world, and the
    // black the picture fades to when he dies or a scene ends.
    await camera.viewport.addAll([
      if (!campaign) ForegroundFog(camera: camera),
      ForegroundOverlay(
        camera: camera,
        settings: settings,
        reducedEffects: () => _performanceReduced,
      ),
      ScreenFade(camera: camera, blackness: () => blackness),
      DeathFeedback(
        camera: camera,
        player: () => _player,
        checkpoints: () => checkpoints,
      ),
      FireflyCounter(
        chapter: () => campaign && _stage is Chapter ? _stage as Chapter : null,
        hidden: () =>
            hideHud ||
            coveredByMenu ||
            isGameplayPaused ||
            (director?.hidesControls ?? false) ||
            (_stage?.controlsHidden ?? false),
      ),
      _guidance = GameplayGuidance(
        camera: camera,
        player: () => _player,
        stage: () => _stage,
        intent: _intent,
        settings: settings,
        chapterIndex: () => director?.index ?? 0,
        tutorialEnabled: () => campaign && (director?.index ?? -1) == 0,
        kit: () => kit,
      ),
    ]);

    // The keyboard listener lives on the game, not in the world: it is not a
    // thing in the room, it is a source of events. HasKeyboardHandlerComponents
    // walks the component tree and delivers key events to any KeyboardHandler.
    //
    // Kept even though Umbra ships on Android, where there is no keyboard: it
    // costs nothing at runtime, it is what the test suite drives the player
    // with, and it means the game is still playable on a desktop while
    // developing.
    await add(
      KeyboardInput(_intent, onPause: pauseGameplay, onActivity: unlockAudio),
    );

    // Touch controls go in the camera's *viewport*, not in the world. The
    // viewport is screen space, so the buttons keep a constant thumb-sized
    // footprint in pixels and never scale or pan with the camera. They must be
    // added directly to it so Flame can calculate resize margins against its
    // immediate parent's size.
    await camera.viewport.addAll(
      _touchControls.buildButtons(camera.viewport.virtualSize),
    );
    _controlsMounted = true;

    await world.add(
      PhysicsDebugOverlay(world: world, isVisible: () => _debugVisible),
    );
    await camera.viewport.add(
      DebugHud(
        camera: camera,
        player: () => _player,
        isVisible: () => _debugVisible,
        framesPerSecond: () => _fps,
        physicsMilliseconds: () => physicsMilliseconds,
      ),
    );

    if (campaign) {
      final director = this.director = ChapterDirector(
        game: this,
        progress: progress,
      );
      await camera.viewport.add(
        ChapterCard(camera: camera, director: director),
      );
      await director.start();
    } else {
      // Everything physical goes into the physics world.
      await setStage(
        Level(
          intent: _intent,
          checkpoints: CheckpointService(
            initialCheckpoint: GameConfig.playerSpawn,
          ),
        ),
      );
    }
  }

  /// How black the picture is: a death, a stage's own fade or the story's
  /// fades between chapters, whichever is darkest.
  double get blackness => math.max(
    deathSequence.blackness,
    math.max(_stage?.blackness ?? 0, director?.blackness ?? 0),
  );

  /// Swaps in [stage]: the old one and every body in it are removed, the
  /// fog behind is rebuilt for the new mood, and the camera starts on the
  /// boy.
  Future<void> setStage(Stage stage) async {
    _audio.cancelEffects();
    final Stage? old = _stage;
    if (old != null) {
      world.remove(old);
      // Removal happens at the end of the tick; wait for it, so the old
      // bodies are gone before the new ones are made.
      await old.removed;
    }
    _touchControls.clear();
    // Out of any close-up the old stage ended on.
    _zoom = 1;
    camera.viewfinder.visibleGameSize = Vector2(
      GameConfig.cameraVisibleWidth,
      GameConfig.cameraVisibleHeight,
    );
    // A scene in the old stage may have held the controls.
    _intent.endScript();
    _intent.clear();
    _simulationAccumulator = 0;
    _hitStop = 0;
    combat.reset();
    _stage = stage;
    checkpoints = stage.checkpoints;
    deathSequence = DeathSequence(checkpoints: checkpoints);
    // Decode before any new bodies start simulating. Asset I/O must not
    // advance a hanging cage or a cutscene before the chapter is ready.
    final Component nextBackdrop = stage.backgroundPlan != null
        ? ChapterBackdrop(
            camera: camera,
            plan: stage.backgroundPlan!,
            stageWidth: stage.width,
            groundFor: stage.backdropGround,
            moods: stage.moods,
            props: () => stage.backdropProps,
          )
        : FogBackdrop(
            camera: camera,
            moods: stage.moods,
            layerSpecs: stage.backdropSpecs,
            groundFor: stage.backdropGround,
            props: () => stage.backdropProps,
          );
    final Component? oldBackdrop = _backdrop;
    if (oldBackdrop != null) camera.backdrop.remove(oldBackdrop);
    await camera.backdrop.add(_backdrop = nextBackdrop);
    await world.add(stage);
    final Player player = _player = stage.player;
    player.debugEnabled = _debugVisible;
    player.drainFootContacts();
    _heardLandings = player.landings;
    _heardSits = player.sitDowns;
    await _mountCombat(stage, player);

    // Start the camera on the boy so the first frame is not a pan.
    _lookAhead = 0;
    _cameraVelocityX = 0;
    _trauma = 0;
    _seenLandings = 0;
    _cameraTarget.setFrom(
      _clampCamera(stage.cameraFocus ?? _idealCameraFor(player.position, 0)),
    );
    camera.viewfinder.position = _cameraTarget.clone();
    _cameraBase.setFrom(_cameraTarget);
  }

  /// The fight's marks for this stage, and what the boy carries in it.
  /// Chapter 1 hands him the sword, then the stars; every chapter after it
  /// starts with both.
  Future<void> _mountCombat(Stage stage, Player player) async {
    final fx = stage.combatFx = CombatFx();
    await stage.add(fx);
    if (!campaign) return;
    final chapter = director?.index ?? 0;
    final lesson = chapter == 0 && stage is Chapter;
    kit
      ..hasSword = !lesson
      ..hasShuriken = !lesson
      ..refill();
    _pickups.clear();
    if (!lesson) return;
    double ground(double x) => stage.groundAt(x);
    for (final (item, x) in const [
      (KitItem.sword, swordStumpX),
      (KitItem.shuriken, starPouchX),
    ]) {
      final pickup = KitPickup(
        item: item,
        stage: stage,
        enabled: () => director?.isPlaying ?? false,
        onCollected: _collect,
        groundPosition: Vector2(x, ground(x) + .06),
      );
      _pickups.add(pickup);
      await stage.add(pickup);
    }
    await stage.add(
      TrainingEffigy(position: Vector2(dummyX, ground(dummyX) + .05)),
    );
  }

  /// Where Chapter 1 puts the sword, the dummy and the stars.
  static const double swordStumpX = 19.6, dummyX = 27.5, starPouchX = 45.2;
  final List<KitPickup> _pickups = [];

  void _collect(KitItem item) {
    switch (item) {
      case KitItem.sword:
        kit.hasSword = true;
      case KitItem.shuriken:
        kit.hasShuriken = true;
        kit.refill();
    }
    sound('checkpoint', .55);
    _feel(.45);
  }

  /// A restore or a respawn past a gift he has not picked up hands it over
  /// quietly, so a later checkpoint never leaves him without it.
  void _catchUpPickups(Player player) {
    for (final pickup in _pickups) {
      if (pickup.taken || player.body.position.x < pickup.position.x + 1.5) {
        continue;
      }
      pickup.markTaken();
      _collect(pickup.item);
    }
  }

  void _onKill(Vector2 at) {
    _hitStop = .075;
    _trauma = math.max(_trauma, .32);
    _feel(.7);
  }

  /// Shared film grain. Chapter artwork is owned by its backdrop.
  Future<void> _loadArt() async {
    if (campaign) {
      await Future.wait([
        Flame.images.load('characters/mother_reference.png'),
        NpcAtlas.load('vampire'),
      ]);
    }
    try {
      await Flame.images.load('grain.png');
    } catch (_) {}
    // The control icons, before the buttons are built.
    try {
      await Flame.images.loadAll(TouchControls.icons);
    } catch (_) {}
    // The sword, the stars, the stump, the pouch and the dummy.
    try {
      await Flame.images.loadAll([
        Player.swordArt,
        Shuriken.art,
        TrainingEffigy.art,
        ...KitPickup.arts,
        ...NightBat.arts,
      ]);
    } catch (_) {}
  }

  // ---------------------------------------------------------------------------
  // Camera
  // ---------------------------------------------------------------------------
  //
  // A slow, weighted follow: the camera aims a little above the player and a
  // little ahead of where they are walking, and eases towards that point
  // rather than locking onto it. Clamped to the level so the edges never show.

  @override
  void update(double dt) {
    // Keep contacts, acceleration and jump timing consistent on different
    // displays. Discard long stalls instead of simulating a resume in one step.
    final double frameDt = dt.clamp(0.0, 0.10);
    _senseThreat(frameDt);
    if (dt > 0) {
      _frameElapsed += dt;
      _displayFrames++;
      if (_frameElapsed >= 0.5) {
        _fps = _displayFrames / _frameElapsed;
        if (_fps < 42) {
          _lowFpsSeconds += _frameElapsed;
        } else {
          _lowFpsSeconds = 0;
        }
        // Once the frame rate has stayed low, the cheaper drawing stays for
        // the session: switching back and forth only made it stutter.
        if (_lowFpsSeconds >= 3 && !_performanceReduced) {
          _performanceReduced = true;
          RenderQuality.reduced = true;
        }
        _frameElapsed = 0;
        _displayFrames = 0;
      }
    }
    final Player? currentPlayer = _player;
    if (currentPlayer != null && currentPlayer.isMounted) {
      if (_intent.consumeAudioToggleRequest()) _audio.toggle();
      if (_intent.consumeDebugToggleRequest()) {
        _debugVisible = !_debugVisible;
        currentPlayer.debugEnabled = _debugVisible;
      }
      if (_intent.consumeResetRequest()) {
        _touchControls.clear();
        _intent.clear();
        deathSequence.cancel();
        checkpoints.respawn(currentPlayer);
        _simulationAccumulator = 0;
      }
    }
    // A killing blow holds the frame for a beat; a lesson can slow time.
    final double held = _hitStop > 0 ? .06 : 1;
    _hitStop = math.max(0, _hitStop - frameDt);
    final simulationFrameDt = frameDt * held * (_stage?.timeScale ?? 1);
    _simulationAccumulator += simulationFrameDt;
    var ticks = 0;
    while (_simulationAccumulator + 1e-10 >= _simulationStep &&
        ticks < _maxTicksPerFrame) {
      ticks++;
      super.update(_simulationStep);
      final player = _player;
      if (player != null && player.isMounted) {
        player
          ..carriesSword = kit.hasSword
          ..canDash = kit.hasSword;
        _catchUpPickups(player);
        combat.update(_simulationStep, player, _stage);
        // Consume after every physics tick: a slow render frame can contain
        // more than one foot contact. Each contact gets its own sound.
        for (final contact in player.drainFootContacts()) {
          _footstep(player, contact);
        }
      }
      _simulationAccumulator = math.max(
        0,
        _simulationAccumulator - _simulationStep,
      );
    }
    // Time the cap left over is dropped, not carried into the next frame.
    if (ticks == _maxTicksPerFrame) {
      _simulationAccumulator = math.min(
        _simulationAccumulator,
        _simulationStep,
      );
    }
    // Cards and credits follow active elapsed time, like the music. The
    // physics catch-up cap must not stretch a sixty-second ending at low FPS.
    director?.update(math.max(0.0, dt));
    final Stage? place = _stage;
    if (place != null) {
      _audio.bed(place.ambience);
    }
    _audio.score(_scoreNow());
    _audio.update(frameDt);
    final Player? player = _player;
    if (player == null || !player.isMounted) {
      return;
    }
    deathSequence.update(frameDt, player);
    if (_combatWasDead && !player.isDead) combat.reset();
    _combatWasDead = player.isDead;
    _hapticRest -= frameDt;
    if (player.isDead && !_feltDeath) {
      _feel(1);
      if (campaign && (director?.isPlaying ?? false)) progress.runDeaths++;
    }
    if (campaign && (director?.isPlaying ?? false) && !player.isDead) {
      progress.runSeconds += frameDt;
    }
    _feltDeath = player.isDead;
    // What the stage asked to be heard, and felt.
    final Stage? stage = _stage;
    if (stage != null) {
      for (final (name, weight, pan) in stage.cues) {
        _audio.effect(name, weight, pan);
        if (name == 'checkpoint') {
          kit.refill();
          _tap(HapticFeedback.selectionClick);
          _guidance.checkpointReached();
        }
      }
      stage.cues.clear();
      if (stage.shake > 0) {
        _trauma = math.max(_trauma, stage.shake);
        _feel(stage.shake);
        stage.shake = 0;
      }
    }
    final String surface = _surface(player, onProp: player.onProp);
    if (player.landings != _heardLandings) {
      _heardLandings = player.landings;
      final double impact = (player.lastLandingImpact / 7).clamp(0.15, 1.0);
      _audio
        ..effect(_stepSound(surface), 0.4 + 0.4 * impact)
        ..effect('land', impact);
      // Only a hard landing is felt.
      if (player.lastLandingImpact > GameConfig.cameraShakeImpact) {
        _feel(impact * 0.6);
      }
    }
    if (player.sitDowns != _heardSits) {
      _heardSits = player.sitDowns;
      // Settling on the ground: a soft scuff.
      _audio
        ..effect(_stepSound(surface), 0.22)
        ..effect('land', 0.12);
    }
    _interactionSoundCooldown -= frameDt;
    if (_interactionSoundCooldown <= 0 && player.velocity.length > 0.2) {
      final mode = player.interactions.mode;
      if (mode == InteractionMode.swinging) {
        _audio.effect('rope', 0.35);
        _interactionSoundCooldown = 1.2;
      } else if (mode == InteractionMode.pushing ||
          mode == InteractionMode.pulling) {
        _audio.effect('drag', 0.45);
        _interactionSoundCooldown = 0.45;
      }
    }

    // Lead the way he is running, easing the lead itself so a turn swings
    // the view round instead of jerking it.
    final double running =
        (player.velocity.x.abs() / GameConfig.moveSpeedMetersPerSecond).clamp(
          0.0,
          1.0,
        );
    final double lead = player.isDead
        ? 0
        : player.facing * running * GameConfig.cameraLookAhead;
    final bool reversing =
        lead != 0 && _lookAhead != 0 && lead.sign != _lookAhead.sign;
    final double maxLeadChange = (reversing ? 5.5 : 3.0) * frameDt;
    _lookAhead += (lead - _lookAhead).clamp(-maxLeadChange, maxLeadChange);

    final Vector2? focus = _stage?.cameraFocus;
    final Vector2 ideal =
        focus?.clone() ?? _idealCameraFor(player.cameraPosition, _lookAhead);
    if (focus == null && !player.isOnGround && player.velocity.y > 2.5) {
      ideal.y += ((player.velocity.y - 2.5) / 7).clamp(0.0, 1.15);
    }
    final current = _cameraBase;
    // Ignore small vertical landing corrections and idle motion.
    if (focus == null && (ideal.y - current.y).abs() < 0.35) {
      ideal.y = current.y;
    }
    _cameraTarget.setFrom(_clampCamera(ideal));

    // Horizontal: a critically damped spring, which starts and stops
    // smoothly. Vertical: an exponential ease, a fixed fraction of the
    // remaining distance per second.
    final double nextX = _smoothDamp(
      current.x,
      _cameraTarget.x,
      GameConfig.cameraHorizontalSmoothSeconds,
      frameDt,
    );
    final double t = 1 - math.exp(-GameConfig.cameraFollowSpeed * frameDt);
    _cameraBase.setValues(nextX, current.y + (_cameraTarget.y - current.y) * t);
    camera.viewfinder.position = _cameraBase + _shake(player, frameDt);
    // Coming in close (or back out) slowly, for a scene's close-up.
    final double want = _stage?.cameraZoom ?? 1;
    if ((want - _zoom).abs() > 1e-4) {
      _zoom += (want - _zoom) * (1 - math.exp(-1.6 * frameDt));
      if ((want - _zoom).abs() < 1e-3) _zoom = want;
      camera.viewfinder.visibleGameSize = Vector2(
        GameConfig.cameraVisibleWidth / _zoom,
        GameConfig.cameraVisibleHeight / _zoom,
      );
    }
  }

  double _zoom = 1;

  /// The menu has its own score. Gameplay alternates its two scores by
  /// chapter, beginning with Tomb in chapter one.
  @visibleForTesting
  String get musicNow => _scoreNow();

  String _scoreNow() {
    if (director?.showingTitle ?? false) return SoundBank.menu;
    return (director?.index ?? 0).isEven
        ? SoundBank.gameplayTomb
        : SoundBank.gameplayWastelands;
  }

  /// What his feet fall on: water, something that moves (wood), or the
  /// place's own ground (grass, gravel, stone).
  String _surface(Player player, {required bool onProp}) =>
      player.waterDepth > 0.05
      ? 'water'
      : onProp
      ? 'wood'
      : _stage?.footing ?? 'grass';

  /// The step sound for [surface]: on stone, wood and in water their own;
  /// on grass and in the caves, the recorded step.
  static String _stepSound(String surface) =>
      surface == 'grass' || surface == 'gravel' ? 'step_run' : 'step_$surface';

  /// One foot coming down: a soft step on what it came down on.
  void _footstep(Player player, FootContact contact) {
    final String surface = _surface(player, onProp: contact.onProp);
    // Every step carries: even a creep is clearly heard over the music.
    _audio.effect(
      _stepSound(surface),
      0.35 + 0.65 * contact.strength,
      ((contact.x - player.body.position.x) * 2).clamp(-0.2, 0.2),
    );
  }

  void music(String? name) => _audio.music(name);

  /// Plays one effect now, from outside a stage (a card, the credits).
  void sound(String name, [double weight = 1]) => _audio.effect(name, weight);

  void _combatCue(String name, double strength) {
    final effect = name == 'empty' ? 'tick' : name;
    sound(effect, .35 + strength * .45);
    _feel(strength);
  }

  double _hapticRest = 0;
  bool _feltDeath = false;

  /// A jolt in the hand as well as on the screen, as strong as [strength]
  /// (0–1): a gate slamming, a trap, a boulder, dying. Never two at once.
  void _feel(double strength) {
    if (strength < 0.12 || _hapticRest > 0) return;
    _hapticRest = 0.18;
    _tap(
      strength > 0.55
          ? HapticFeedback.heavyImpact
          : strength > 0.25
          ? HapticFeedback.mediumImpact
          : HapticFeedback.lightImpact,
    );
  }

  void _tap(Future<void> Function() haptic) {
    if (!settings.vibration) return;
    unawaited(haptic().catchError((Object _) {}));
  }

  /// A hard landing jolts the view: mostly up and down, a little sideways,
  /// fading out fast.
  Vector2 _shake(Player player, double dt) {
    if (!settings.cameraShake) {
      _seenLandings = player.landings;
      _trauma = 0;
      return Vector2.zero();
    }
    if (player.landings != _seenLandings) {
      _seenLandings = player.landings;
      final double impact = player.lastLandingImpact;
      if (impact > GameConfig.cameraShakeImpact) {
        _trauma = math.min(
          1,
          _trauma + (impact - GameConfig.cameraShakeImpact + 1) / 7,
        );
      }
    }
    _trauma = math.max(0, _trauma - dt / GameConfig.cameraShakeSeconds);
    if (_trauma <= 0) return Vector2.zero();
    _shakeClock += dt;
    final double amount = GameConfig.cameraShakeMeters * _trauma * _trauma;
    return Vector2(
      amount * 0.4 * math.sin(_shakeClock * 41 + 0.7),
      amount * math.sin(_shakeClock * 53),
    );
  }

  /// Unity-style SmoothDamp: moves [current] towards [target] like a
  /// critically damped spring that settles in about [smoothTime] seconds.
  double _smoothDamp(
    double current,
    double target,
    double smoothTime,
    double dt,
  ) {
    if (dt <= 0) return current;
    final double omega = 2 / smoothTime;
    final double x = omega * dt;
    final double decay = 1 / (1 + x + 0.48 * x * x + 0.235 * x * x * x);
    final double change = current - target;
    final double temp = (_cameraVelocityX + omega * change) * dt;
    _cameraVelocityX = (_cameraVelocityX - omega * temp) * decay;
    return target + (change + temp) * decay;
  }

  @override
  void lifecycleStateChange(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      // Back from a call or a notification, he waits on the pause menu
      // rather than running on before the thumbs are back.
      if (overlays.registeredOverlays.contains(pauseOverlay)) pauseGameplay();
      _touchControls.clear();
      _intent.clear();
      _simulationAccumulator = 0;
      _audio.pause();
    } else {
      _audio.resume();
    }
    super.lifecycleStateChange(state);
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    if (!_controlsMounted) return;
    _touchControls.removeButtons();
    camera.viewport.addAll(
      _touchControls.buildButtons(camera.viewport.virtualSize),
    );
  }

  @override
  void onRemove() {
    settings.removeListener(_settingsChanged);
    _audio.dispose();
    _intent.clear();
    super.onRemove();
  }

  Vector2 _idealCameraFor(Vector2 playerPosition, double lead) {
    return Vector2(
      playerPosition.x + lead,
      playerPosition.y - GameConfig.cameraLookUp,
    );
  }

  /// Keeps the camera's window inside the level.
  Vector2 _clampCamera(Vector2 target) {
    final Rect visible = camera.visibleWorldRect;
    final double halfW = visible.width / 2;
    final double halfH = visible.height / 2;
    final double width = _stage?.width ?? GameConfig.levelWidth;
    final double height = _stage?.height ?? GameConfig.levelHeight;
    final double minX = halfW;
    final double maxX = width - halfW;
    final double minY = halfH - 1.0; // a little sky above the level's top
    final double maxY = math.min(
      _stage?.cameraMaxY ?? GameConfig.cameraMaxY,
      height - halfH,
    );
    return Vector2(
      maxX < minX ? width / 2 : target.x.clamp(minX, maxX),
      maxY < minY ? height / 2 : target.y.clamp(minY, maxY),
    );
  }
}

/// Times the native physics step and contact dispatch, excluding rendering.
class _ProfiledWorld extends Forge2DWorld {
  final Stopwatch _watch = Stopwatch();
  double stepMilliseconds = 0;
  @override
  void update(double dt) {
    _watch.reset();
    _watch.start();
    super.update(dt);
    _watch.stop();
    final sample = _watch.elapsedMicroseconds / 1000;
    stepMilliseconds += (sample - stepMilliseconds) * 0.10;
  }
}
