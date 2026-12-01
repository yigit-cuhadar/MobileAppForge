import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';

import '../domain/rag_models.dart';

part 'rag_database.g.dart';

@DataClassName('DocumentRow')
class RagDocuments extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get kind => textEnum<SourceKind>()();
  IntColumn get pageCount => integer()();
  DateTimeColumn get addedAt => dateTime()();
  TextColumn get status => textEnum<DocumentStatus>()();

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

/// The package's own database, `rag.sqlite`. Search text is mirrored into an
/// FTS5 table by triggers, so deleting a document removes it there too.
@DriftDatabase(tables: [RagDocuments, RagChunks])
class RagDatabase extends _$RagDatabase {
  RagDatabase(super.executor);

  /// Opens (creating) the database file at [path], on a background isolate.
  RagDatabase.file(String path)
    : super(NativeDatabase.createInBackground(File(path)));

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await customStatement('''
CREATE VIRTUAL TABLE rag_chunks_fts USING fts5(
  body, content='rag_chunks', content_rowid='id',
  tokenize='unicode61 remove_diacritics 2')''');
      await customStatement('''
CREATE TRIGGER rag_chunks_ai AFTER INSERT ON rag_chunks BEGIN
  INSERT INTO rag_chunks_fts(rowid, body) VALUES (new.id, new.body);
END''');
      await customStatement('''
CREATE TRIGGER rag_chunks_ad AFTER DELETE ON rag_chunks BEGIN
  INSERT INTO rag_chunks_fts(rag_chunks_fts, rowid, body)
  VALUES ('delete', old.id, old.body);
END''');
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
      // A crash or cancel mid-index leaves a half-built document.
      await (delete(
        ragDocuments,
      )..where((d) => d.status.equals(DocumentStatus.indexing.name))).go();
    },
  );
}
