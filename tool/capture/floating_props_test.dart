// Finds scenery standing on the path whose base floats above the ground
// (a gap under its feet), in every chapter:
//   flutter test tool/capture/floating_props_test.dart
// Prints one FLOAT line per prop with the largest gap, in metres.
import 'package:flame/components.dart' show Vector2;
import 'package:flutter_test/flutter_test.dart';
import 'package:umbra/chapters/chapter.dart';
import 'package:umbra/render/scenery.dart';

import '../../test/support/campaign.dart';

void main() {
  testWidgets('floating props', (tester) async {
    final game = await bootCampaign(tester);
    var found = 0;
    for (var index = 0; index < 40; index++) {
      final chapter = await enterChapter<Chapter>(tester, game, index);
      for (var i = 0; i < 40; i++) {
        game.update(1 / 60);
      }
      for (final p in chapter.descendants().whereType<SceneryProp>()) {
        if (p.inBackdrop || p.depth < .85) continue;
        final r = p.rectFor(Vector2(p.x, p.baseY));
        if (r.width <= 0) continue;
        var worst = -9.0, nearest = 9.0;
        for (var k = 0; k <= 8; k++) {
          final x = r.left + r.width * (.15 + .7 * k / 8);
          final gap = chapter.groundAt(x) - p.baseY;
          worst = gap > worst ? gap : worst;
          nearest = gap < nearest ? gap : nearest;
        }
        // Hung from above (chains, cages, a sign on a wall): not standing.
        if (nearest > 1.0) continue;
        if (worst > .18) {
          found++;
          // ignore: avoid_print
          print('FLOAT ch${index + 1} ${p.image} x=${p.x.toStringAsFixed(1)} '
              'gap=${worst.toStringAsFixed(2)} width=${r.width.toStringAsFixed(1)}');
        }
      }
    }
    // ignore: avoid_print
    print('FLOAT total $found');
  });
}
