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

/// [vector] scaled to length 1 as float32 (a zero vector stays zero), so the
/// dot product of two of them is their cosine similarity.
Float32List normalize(List<double> vector) {
  var sum = 0.0;
  for (final v in vector) {
    sum += v * v;
  }
  final scale = sum == 0 ? 1.0 : 1 / sqrt(sum);
  return Float32List.fromList([for (final v in vector) v * scale]);
}

/// Float32, little-endian, normalized.
Uint8List encodeEmbedding(List<double> vector) =>
    normalize(vector).buffer.asUint8List();

/// A view of [bytes] when its offset is aligned, else a copy.
Float32List decodeEmbedding(Uint8List bytes) {
  final length = bytes.lengthInBytes ~/ Float32List.bytesPerElement;
  return bytes.offsetInBytes % Float32List.bytesPerElement == 0
      ? Float32List.view(bytes.buffer, bytes.offsetInBytes, length)
      : Uint8List.fromList(bytes).buffer.asFloat32List();
}

double dot(Float32List a, Float32List b) {
  var sum = 0.0;
  for (var i = 0; i < a.length; i++) {
    sum += a[i] * b[i];
  }
  return sum;
}
