// Section 4.4.3 asks the built-in viewer to "honour EXIF orientation".
//
// It does, and the viewer contains no code for it, because Flutter's own
// decoder applies the tag. That is an assumption worth a test rather than a
// comment: if a future engine stopped applying it, every portrait photo taken
// on a phone would show sideways in the viewer and nothing else in this
// repository would notice.
//
// The fixtures are two JPEGs of the same 120x60 red rectangle, one with no
// orientation tag and one with orientation 6 (rotate 90 clockwise on
// display). Generated with PIL; `test_server/seed_dataset.py` has the same
// dependency.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<ui.Image> decode(String name) async {
    final bytes = File('test/fixtures/$name').readAsBytesSync();
    final codec = await ui.instantiateImageCodec(bytes);
    return (await codec.getNextFrame()).image;
  }

  test('an untagged image decodes at its stored size', () async {
    final image = await decode('orient1.jpg');

    expect(image.width, 120);
    expect(image.height, 60);
  });

  test('orientation 6 decodes rotated, so the viewer needs no code', () async {
    // The whole point: 120x60 stored, 60x120 displayed. A decoder ignoring
    // the tag would report 120x60 here and the test would fail, which is the
    // signal the viewer would otherwise never get.
    final image = await decode('orient6.jpg');

    expect(image.width, 60);
    expect(image.height, 120);
  });
}
