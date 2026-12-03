import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:umbra/story/progress_store.dart';

/// Chapters were shortened (fewer rooms, so fewer checkpoints): a save
/// from the older layout keeps its chapter and progress but starts that
/// chapter from the beginning, never from a checkpoint in the wrong room.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'a save from the older chapter layout drops its checkpoint once',
    () async {
      SharedPreferences.setMockInitialValues({
        ProgressStore.key: jsonEncode({
          'version': 3,
          'furthest': 'graveyard',
          'chapter': 'hunters_road',
          'checkpoint': 'checkpoint-4',
          'stars': {'home': 3},
        }),
      });
      final progress = await ProgressStore.load();
      expect(progress.reached, 3);
      expect(progress.current, 2);
      expect(progress.checkpoint, isNull);
      expect(progress.stars['home'], 3);
      expect(progress.canContinue, isTrue);

      // Saved again in the new layout: its next checkpoint is kept.
      await progress.saveCheckpoint('hunters_road', 'checkpoint-1');
      final again = await ProgressStore.load();
      expect(again.checkpoint, 'checkpoint-1');
    },
  );
}
