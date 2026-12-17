import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

/// The character to glyph map of a TrueType font's format 4 subtables;
/// throws on a subtable of another format, so none goes unread.
Map<int, int> _cmap(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  final tables = data.getUint16(4);
  var cmap = -1;
  for (var i = 0; i < tables; i++) {
    final record = 12 + 16 * i;
    if (String.fromCharCodes(bytes.sublist(record, record + 4)) == 'cmap') {
      cmap = data.getUint32(record + 8);
    }
  }
  final map = <int, int>{};
  final subtables = data.getUint16(cmap + 2);
  for (var i = 0; i < subtables; i++) {
    final at = cmap + data.getUint32(cmap + 4 + 8 * i + 4);
    final format = data.getUint16(at);
    if (format != 4) throw UnsupportedError('cmap format $format');
    final segments = data.getUint16(at + 6) ~/ 2;
    final ends = at + 14;
    final starts = ends + 2 * segments + 2;
    final deltas = starts + 2 * segments;
    final offsets = deltas + 2 * segments;
    for (var s = 0; s < segments; s++) {
      final start = data.getUint16(starts + 2 * s);
      final end = data.getUint16(ends + 2 * s);
      final delta = data.getInt16(deltas + 2 * s);
      final offset = data.getUint16(offsets + 2 * s);
      for (var c = start; c <= end && c != 0xFFFF; c++) {
        final glyph = offset == 0
            ? (c + delta) & 0xFFFF
            : data.getUint16(offsets + 2 * s + offset + 2 * (c - start));
        if (glyph != 0) map[c] = glyph;
      }
    }
  }
  return map;
}

void main() {
  final fonts = Directory('fonts')
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.ttf'))
      .toList();

  test('finds the bundled fonts', () {
    expect(fonts, hasLength(7));
  });

  for (final font in fonts) {
    test('${font.uri.pathSegments.last} draws no letter as another case', () {
      final cmap = _cmap(font.readAsBytesSync());
      final shared = [
        for (final MapEntry(key: c, value: glyph) in cmap.entries)
          if (String.fromCharCode(c).toUpperCase() case final upper
              when upper.runes.length == 1 &&
                  upper.runes.single != c &&
                  cmap[upper.runes.single] == glyph)
            'U+${c.toRadixString(16).toUpperCase()}',
      ];
      expect(shared, isEmpty);
    });

    // A Greek word would mix Geist's few Greek letters with the system
    // font's: tools/geist_greek.py unmaps them.
    test('${font.uri.pathSegments.last} maps no Greek letter', () {
      final cmap = _cmap(font.readAsBytesSync());
      expect([
        for (final c in cmap.keys)
          if (c >= 0x370 && c <= 0x3FF)
            'U+${c.toRadixString(16).toUpperCase()}',
      ], isEmpty);
    });
  }
}
