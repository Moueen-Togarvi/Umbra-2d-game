import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:umbra/chapters/campaign_catalog.dart';

/// Every picture the game asks for by path exists, so removing unused or
/// duplicate files can never break a chapter.
void main() {
  test('every chapter has its background and chapter card', () {
    for (final id in CampaignCatalog.ids) {
      final art = CampaignCatalog.artId(id);
      expect(
        File('assets/images/backgrounds/$art.webp').existsSync(),
        isTrue,
        reason: '$id background ($art)',
      );
      expect(
        File('assets/images/chapter_cards/$art.webp').existsSync(),
        isTrue,
        reason: '$id card ($art)',
      );
    }
  });

  test('shared art points at a chapter that keeps its own files', () {
    for (final id in CampaignCatalog.ids) {
      final art = CampaignCatalog.artId(id);
      expect(CampaignCatalog.ids, contains(art));
      expect(CampaignCatalog.artId(art), art, reason: 'no chains: $id');
    }
  });

  test('every literal asset path in lib/ is a bundled file', () {
    final literal = RegExp(
      r"""['"]((?:assets/)?(?:images|brand|audio)/[A-Za-z0-9_/.\-]+\.(?:png|webp|jpg|ogg|wav))['"]""",
    );
    final missing = <String>[];
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      for (final m in literal.allMatches(file.readAsStringSync())) {
        var path = m.group(1)!;
        if (!path.startsWith('assets/')) {
          path = path.startsWith('brand/') || path.startsWith('audio/')
              ? 'assets/$path'
              : 'assets/images/$path';
        }
        if (!File(path).existsSync()) missing.add('${file.path}: $path');
      }
    }
    expect(missing, isEmpty);
  });
}
