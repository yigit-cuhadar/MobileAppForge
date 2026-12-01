import 'package:flutter_test/flutter_test.dart';

import 'dart:typed_data';

import 'package:forge_rag/src/domain/rag_models.dart';
import 'package:forge_rag/src/domain/search_math.dart';

void main() {
  group('reciprocalRankFusion', () {
    test('ranks ids found by both searches first', () {
      final fused = reciprocalRankFusion([1, 2, 3], [3, 4]);
      expect(fused.map((h) => h.id), [3, 1, 2, 4]);
      expect(fused.first.origin, HitOrigin.both);
      expect(fused[1].origin, HitOrigin.vector);
      expect(fused[3].origin, HitOrigin.keyword);
    });

    test('scores 1 / (k + rank), k = 60', () {
      final fused = reciprocalRankFusion([7], [7]);
      expect(fused.single.score, closeTo(2 / 61, 1e-12));
    });

    test('ties keep the vector order, and limit cuts', () {
      final fused = reciprocalRankFusion([1, 2], [3, 4], limit: 3);
      expect(fused.map((h) => h.id), [1, 3, 2]);
    });

    test('empty rankings give nothing', () {
      expect(reciprocalRankFusion([], []), isEmpty);
    });
  });

  group('embeddings', () {
    test('are stored normalized, as float32', () {
      final bytes = encodeEmbedding([3, 4]);
      expect(bytes.length, 8);
      final vector = decodeEmbedding(bytes);
      expect(vector[0], closeTo(0.6, 1e-6));
      expect(vector[1], closeTo(0.8, 1e-6));
    });

    test('the dot product of normalized vectors is their cosine', () {
      final a = normalize([1, 0]);
      expect(dot(a, normalize([2, 0])), closeTo(1, 1e-6));
      expect(dot(a, normalize([0, 5])), closeTo(0, 1e-6));
      expect(dot(a, normalize([-1, 0])), closeTo(-1, 1e-6));
      expect(dot(a, normalize([0, 0])), 0);
    });

    test('an unaligned blob is decoded by copy', () {
      final bytes = encodeEmbedding([1, 0]);
      final shifted = Uint8List(bytes.length + 1)..setAll(1, bytes);
      final view = Uint8List.sublistView(shifted, 1);
      expect(decodeEmbedding(view), [1.0, 0.0]);
    });
  });
}
