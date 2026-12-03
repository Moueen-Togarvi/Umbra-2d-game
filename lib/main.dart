import 'dart:async';

import 'package:flame/game.dart';
import 'package:flame_forge2d/flame_forge2d.dart' show initializeForge2D;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'config/game_settings.dart';
import 'platform/cloud_save.dart';
import 'platform/crazygames.dart';
import 'platform/playables.dart';

import 'chapters/campaign_catalog.dart';
import 'chapters/chapters.dart';
import 'config/palette.dart';
import 'game/umbra_game.dart';
import 'story/chapter_director.dart';
import 'story/progress_store.dart';
import 'ui/title_screen.dart';
import 'ui/startup_intro.dart';
import 'ui/pause_screen.dart';
import 'ui/chapter_complete_screen.dart';

Future<void> main() async {
  // Required before touching SystemChrome: those calls go over a platform
  // channel, and the channel does not exist until the binding is initialised.
  WidgetsFlutterBinding.ensureInitialized();

  // On CrazyGames the SDK is started first: its init also preloads the
  // player's saves, which CloudSave.restore reads below. The loading report
  // ends when the title is ready (TitleScreen).
  await CrazyGames.init();
  CrazyGames.loadingStart();

  // Use Flutter's bundled package asset directly instead of probing the
  // standalone Dart web path (which produces avoidable HTTP 404s).
  if (kIsWeb) {
    await initializeForge2D(
      wasmUri: Uri.base.resolve(
        'assets/packages/forge2d/lib/src/backend/wasm/box2d.wasm',
      ),
    );
  }

  // Umbra is a landscape game. Locking the orientation here covers the Flutter
  // side; AndroidManifest.xml also declares `screenOrientation`, which is what
  // stops the app flashing up in portrait for a frame during a cold start
  // before Dart has had a chance to run. Both are needed.
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);

  // Hide the status and navigation bars. On a phone they would eat the play
  // area and, worse, sit exactly where the thumbs rest. `immersiveSticky`
  // brings them back temporarily on a swipe from the edge and then hides them
  // again, rather than permanently giving up the space.
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

  // On YouTube Playables or CrazyGames the saves come from the cloud (before anything reads
  // the preferences), and the platform decides when there is sound.
  await CloudSave.restore();

  final progress = await ProgressStore.load();
  // `--dart-define=UMBRA_UNLOCK_ALL=true` opens every chapter in the list,
  // for checking a later chapter on a device.
  if (const bool.fromEnvironment('UMBRA_UNLOCK_ALL')) {
    await progress.reach(Chapters.all.length - 1);
  }

  // `--dart-define=UMBRA_PROVING_GROUND=true` opens the test level instead
  // of the story.
  const bool provingGround = bool.fromEnvironment('UMBRA_PROVING_GROUND');
  final game = UmbraGame(
    campaign: !provingGround,
    progress: progress,
    settings: await GameSettings.load(),
    audioEnabled: true,
  );

  // The platform asks the game to stop when it is put away, and to be quiet
  // when its audio is off. Nothing runs during the pause but the save.
  Playables.onPause(() {
    game.pauseGameplay();
    unawaited(CloudSave.flush());
  });
  Playables.onAudioEnabledChange((enabled) {
    game.settings.setPlatformMuted(!enabled);
  });
  game.settings.setPlatformMuted(!Playables.audioEnabled);
  if (CrazyGames.active) {
    // CrazyGames knows desktop from phone better than touch detection does
    // (laptops have touchscreens): a desktop gets no touch buttons until a
    // finger is actually used.
    game.desktopDevice = CrazyGames.deviceType == 'desktop';
    // CrazyGames' mute wins over the game's own volume settings.
    void applyMute() => game.settings.setPlatformMuted(CrazyGames.muteAudio);
    applyMute();
    CrazyGames.onSettingsChange(applyMute);
    _reportToCrazyGames(game, progress);
  }
  WidgetsBinding.instance.addPostFrameCallback(
    (_) => Playables.firstFrameReady(),
  );

  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        colorScheme: const ColorScheme.dark(
          primary: Colors.white,
          onPrimary: Colors.black,
          secondary: Colors.white,
          onSecondary: Colors.black,
          surface: Color(0xFF181818),
          onSurface: Colors.white,
        ),
      ),
      builder: (context, child) => ListenableBuilder(
        listenable: game.settings,
        builder: (context, _) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations:
                MediaQuery.disableAnimationsOf(context) ||
                game.settings.reducedMotion,
          ),
          child: child!,
        ),
      ),
      home: Stack(
        fit: StackFit.expand,
        children: [
          PopScope(
            // Back never closes the game by itself: see UmbraGame.backPressed.
            canPop: false,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) game.backPressed();
            },
            child: Listener(
              onPointerDown: (event) {
                game.unlockAudio();
                game.noteScreenInput(
                  touch: event.kind == PointerDeviceKind.touch,
                );
              },
              child: GameWidget<UmbraGame>(
                game: game,
                loadingBuilder: (_) =>
                    const ColoredBox(color: Palette.brandBlack),
                overlayBuilderMap: {
                  ChapterDirector.titleOverlay: (context, game) =>
                      TitleScreen(game: game),
                  UmbraGame.pauseOverlay: (context, game) =>
                      PauseScreen(game: game),
                  ChapterDirector.completeOverlay: (context, game) =>
                      ChapterCompleteScreen(game: game),
                },
              ),
            ),
          ),
          StartupIntro(settings: game.settings),
        ],
      ),
    ),
  );
}

/// Tells CrazyGames when the player is actually playing (no title, pause or
/// chapter-complete screen up, and the game running) and how much of the
/// campaign is finished. Checked four times a second; only changes are sent.
void _reportToCrazyGames(UmbraGame game, ProgressStore progress) {
  var playing = false;
  var percent = -1;
  Timer.periodic(const Duration(milliseconds: 250), (_) {
    final overlays = game.overlays;
    final nowPlaying =
        game.isLoaded &&
        !game.paused &&
        !overlays.isActive(ChapterDirector.titleOverlay) &&
        !overlays.isActive(UmbraGame.pauseOverlay) &&
        !overlays.isActive(ChapterDirector.completeOverlay);
    if (nowPlaying != playing) {
      playing = nowPlaying;
      playing ? CrazyGames.gameplayStart() : CrazyGames.gameplayStop();
    }
    final total = CampaignCatalog.ids.length;
    final finished = progress.stars.keys
        .where(CampaignCatalog.ids.contains)
        .length;
    final nowPercent = total == 0 ? 0 : (finished * 100) ~/ total;
    if (nowPercent != percent) {
      percent = nowPercent;
      CrazyGames.reportCompletedPercentage(percent);
    }
  });
}
