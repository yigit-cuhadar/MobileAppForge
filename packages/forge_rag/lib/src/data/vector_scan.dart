import 'dart:typed_data';

import 'package:collection/collection.dart';
import 'package:drift/drift.dart';

import '../domain/search_math.dart';
import 'rag_database.dart';

const _pageSize = 256;

/// The ids of the [limit] chunks of ready documents closest to [query],
/// best first. The scan runs in an isolate that reads the rows itself, a page
/// at a time, so no embedding passes through the caller's isolate and only
/// [limit] best scores are held.
Future<List<int>> closestChunks(
  RagDatabase db,
  List<double> query, {
  required Set<String>? documentIds,
  required int limit,
}) {
  final unit = normalize(query);
  final ids = documentIds?.toList();
  return db.computeWithDatabase<List<int>, RagDatabase>(
    connect: RagDatabase.worker,
    computation: (worker) => _scan(worker, unit, ids, limit),
  );
}

Future<List<int>> _scan(
  RagDatabase db,
  Float32List query,
  List<String>? documentIds,
  int limit,
) async {
  final filter = documentIds == null
      ? ''
      : 'AND c.document_id IN (${List.filled(documentIds.length, '?').join(',')})';
  final best = PriorityQueue<(int, double)>((a, b) => a.$2.compareTo(b.$2));
  var after = 0;
  while (true) {
    final rows = await db
        .customSelect(
          'SELECT c.id AS id, c.embedding AS embedding FROM rag_chunks c '
          'JOIN rag_documents d ON d.id = c.document_id '
          "WHERE c.id > ? AND d.status = 'ready' $filter "
          'ORDER BY c.id LIMIT $_pageSize',
          variables: [
            Variable.withInt(after),
            for (final id in documentIds ?? const <String>[])
              Variable.withString(id),
          ],
        )
        .get();
    if (rows.isEmpty) break;
    for (final row in rows) {
      final id = row.read<int>('id');
      after = id;
      final vector = decodeEmbedding(row.read<Uint8List>('embedding'));
      if (vector.length != query.length) continue;
      best.add((id, dot(query, vector)));
      if (best.length > limit) best.removeFirst();
    }
  }
  return [
    for (final (id, _) in best.toList()..sort((a, b) => b.$2.compareTo(a.$2)))
      id,
  ];
}
