import 'package:flutter_test/flutter_test.dart';
import 'package:forge_rag/forge_rag.dart';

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

  group('cosine', () {
    test('similarity', () {
      expect(cosineSimilarity([1, 0], [1, 0]), closeTo(1, 1e-12));
      expect(cosineSimilarity([1, 0], [0, 1]), 0);
      expect(cosineSimilarity([1, 0], [-1, 0]), closeTo(-1, 1e-12));
      expect(cosineSimilarity([0, 0], [1, 0]), 0);
      expect(cosineSimilarity([1], [1, 0]), 0);
    });

    test('embeddings round-trip as float32', () {
      final bytes = encodeEmbedding([1.5, -2.0, 0.25]);
      expect(bytes.length, 12);
      expect(decodeEmbedding(bytes), [1.5, -2.0, 0.25]);
    });

    test('rankByCosine orders by similarity and skips other sizes', () async {
      final ranked = await rankByCosine(
        [1, 0],
        {
          1: encodeEmbedding([0, 1]),
          2: encodeEmbedding([1, 0.1]),
          3: encodeEmbedding([1, 1]),
          4: encodeEmbedding([1, 0, 0]),
        },
        limit: 2,
      );
      expect(ranked, [2, 3]);
    });
  });
}
