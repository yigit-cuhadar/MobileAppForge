import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'rag_models.dart';

class FusedHit {
  const FusedHit(this.id, this.score, this.origin);

  final int id;
  final double score;
  final HitOrigin origin;
}

/// Merges two best-first rankings of chunk ids: each id scores
/// `1 / (k + rank)` per ranking, ranks from 1. Equal scores keep the vector
/// ranking's order first.
List<FusedHit> reciprocalRankFusion(
  List<int> vector,
  List<int> keyword, {
  int k = 60,
  int? limit,
}) {
  final scores = <int, double>{};
  final inVector = vector.toSet();
  final inKeyword = keyword.toSet();
  for (final ranking in [vector, keyword]) {
    for (var rank = 1; rank <= ranking.length; rank++) {
      scores.update(
        ranking[rank - 1],
        (score) => score + 1 / (k + rank),
        ifAbsent: () => 1 / (k + rank),
      );
    }
  }
  final order = scores.keys.toList();
  final hits =
      [
        for (final MapEntry(:key, :value) in scores.entries)
          FusedHit(
            key,
            value,
            inVector.contains(key) && inKeyword.contains(key)
                ? HitOrigin.both
                : inVector.contains(key)
                ? HitOrigin.vector
                : HitOrigin.keyword,
          ),
      ]..sort((a, b) {
        final byScore = b.score.compareTo(a.score);
        return byScore != 0
            ? byScore
            : order.indexOf(a.id) - order.indexOf(b.id);
      });
  return limit == null ? hits : hits.take(limit).toList();
}

/// 0 when either vector is zero or the lengths differ.
double cosineSimilarity(List<double> a, List<double> b) {
  if (a.length != b.length) return 0;
  var dot = 0.0, normA = 0.0, normB = 0.0;
  for (var i = 0; i < a.length; i++) {
    dot += a[i] * b[i];
    normA += a[i] * a[i];
    normB += b[i] * b[i];
  }
  return normA == 0 || normB == 0 ? 0 : dot / (sqrt(normA) * sqrt(normB));
}

/// Float32, little-endian.
Uint8List encodeEmbedding(List<double> vector) =>
    Float32List.fromList(vector).buffer.asUint8List();

Float32List decodeEmbedding(Uint8List bytes) =>
    Uint8List.fromList(bytes).buffer.asFloat32List();

/// The ids of the [limit] embeddings most similar to [query], best first,
/// computed in an isolate. Embeddings of another length are skipped.
Future<List<int>> rankByCosine(
  List<double> query,
  Map<int, Uint8List> embeddings, {
  required int limit,
}) => Isolate.run(() {
  final scored = <(int, double)>[];
  for (final MapEntry(:key, :value) in embeddings.entries) {
    final vector = decodeEmbedding(value);
    if (vector.length != query.length) continue;
    scored.add((key, cosineSimilarity(query, vector)));
  }
  scored.sort((a, b) => b.$2.compareTo(a.$2));
  return [for (final (id, _) in scored.take(limit)) id];
});
