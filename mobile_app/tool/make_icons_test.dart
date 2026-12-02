// Renders the Little Bloom logo (lib/shared/widgets/bloom_logo.dart) to PNG:
// Android launcher icons, adaptive-icon foregrounds, and a 1024 px copy for
// slides and the report. Run from mobile_app/:
//   flutter test tool/make_icons_test.dart
// (It is a test only so it can use Flutter's painting engine.)
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:little_bloom/shared/widgets/bloom_logo.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _png(String path, int px, {bool background = true, double scale = 1}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  BloomLogoPainter(withBackground: background, scale: scale).paint(canvas, Size.square(px.toDouble()));
  final image = await recorder.endRecording().toImage(px, px);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  await File(path).create(recursive: true);
  await File(path).writeAsBytes(bytes!.buffer.asUint8List());
}

void main() {
  test('render logo PNGs', () async {
    const res = 'android/app/src/main/res';
    // Legacy icon 48 dp; adaptive foreground 108 dp (figures in the safe middle).
    const densities = {'mdpi': 1.0, 'hdpi': 1.5, 'xhdpi': 2.0, 'xxhdpi': 3.0, 'xxxhdpi': 4.0};
    for (final MapEntry(key: d, value: k) in densities.entries) {
      await _png('$res/mipmap-$d/ic_launcher.png', (48 * k).round());
      await _png('$res/mipmap-$d/ic_launcher_foreground.png', (108 * k).round(), background: false, scale: 0.72);
    }
    await _png('assets/brand/little_bloom_logo_1024.png', 1024);
  });
}
