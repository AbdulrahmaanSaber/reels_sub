import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:reels_sub/models/subtitle_style_config.dart';

/// Copies bundled Arabic Bold TTF fonts into the app's documents directory so
/// FFmpeg's `ass` filter can load them via `fontsdir`.
class FontAssetService {
  static const String _fontsSubdir = 'reels_sub_fonts';

  Future<String> ensureFontsExtracted() async {
    final docsDir = await getApplicationDocumentsDirectory();
    final fontsDir = Directory('${docsDir.path}/$_fontsSubdir');
    if (!await fontsDir.exists()) {
      await fontsDir.create(recursive: true);
    }

    for (final font in SubtitleFont.values) {
      final targetFile = File('${fontsDir.path}/${font.assetFileName}');
      if (await targetFile.exists() && await targetFile.length() > 0) {
        continue;
      }
      final byteData = await rootBundle.load('assets/fonts/${font.assetFileName}');
      final bytes = byteData.buffer.asUint8List(
        byteData.offsetInBytes,
        byteData.lengthInBytes,
      );
      await targetFile.writeAsBytes(bytes, flush: true);
    }

    return fontsDir.path;
  }
}
