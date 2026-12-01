import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';

import '../domain/rag_models.dart';
import 'schema_versions.dart';

part 'rag_database.g.dart';

@DataClassName('DocumentRow')
class RagDocuments extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get kind => textEnum<SourceKind>()();
  IntColumn get pageCount => integer()();
  DateTimeColumn get addedAt => dateTime()();
  TextColumn get status => textEnum<DocumentStatus>()();

  /// The embedding model that made its vectors, and their length.
  TextColumn get embeddingModel => text()();
  IntColumn get dimension => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('ChunkRow')
class RagChunks extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get documentId =>
      text().references(RagDocuments, #id, onDelete: KeyAction.cascade)();
  IntColumn get page => integer()();
  IntColumn get ordinal => integer()();
  TextColumn get body => text()();

  /// Float32, little-endian.
  BlobColumn get embedding => blob()();
}

/// The package's own database, `rag.sqlite`; its FTS5 table is in
/// `rag_search.drift`.
@DriftDatabase(tables: [RagDocuments, RagChunks], include: {'rag_search.drift'})
class RagDatabase extends _$RagDatabase {
  RagDatabase(super.executor) : _removeUnfinished = true;

  /// Opens (creating) the database file at [path], on a background isolate.
  RagDatabase.file(String path)
    : _removeUnfinished = true,
      super(NativeDatabase.createInBackground(File(path)));

  /// A second view of an open database inside `computeWithDatabase`.
  RagDatabase.worker(DatabaseConnection super.connection)
    : _removeUnfinished = false;

  final bool _removeUnfinished;

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: stepByStep(),
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
      // A crash mid-index leaves a half-built document.
      if (_removeUnfinished) {
        await (delete(
          ragDocuments,
        )..where((d) => d.status.equals(DocumentStatus.indexing.name))).go();
      }
    },
  );
}
