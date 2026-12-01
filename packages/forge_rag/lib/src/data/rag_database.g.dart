// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'rag_database.dart';

// ignore_for_file: type=lint
class $RagDocumentsTable extends RagDocuments
    with TableInfo<$RagDocumentsTable, DocumentRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $RagDocumentsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  late final GeneratedColumnWithTypeConverter<SourceKind, String> kind =
      GeneratedColumn<String>(
        'kind',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      ).withConverter<SourceKind>($RagDocumentsTable.$converterkind);
  static const VerificationMeta _pageCountMeta = const VerificationMeta(
    'pageCount',
  );
  @override
  late final GeneratedColumn<int> pageCount = GeneratedColumn<int>(
    'page_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _addedAtMeta = const VerificationMeta(
    'addedAt',
  );
  @override
  late final GeneratedColumn<DateTime> addedAt = GeneratedColumn<DateTime>(
    'added_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  late final GeneratedColumnWithTypeConverter<DocumentStatus, String> status =
      GeneratedColumn<String>(
        'status',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      ).withConverter<DocumentStatus>($RagDocumentsTable.$converterstatus);
  static const VerificationMeta _embeddingModelMeta = const VerificationMeta(
    'embeddingModel',
  );
  @override
  late final GeneratedColumn<String> embeddingModel = GeneratedColumn<String>(
    'embedding_model',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _dimensionMeta = const VerificationMeta(
    'dimension',
  );
  @override
  late final GeneratedColumn<int> dimension = GeneratedColumn<int>(
    'dimension',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    title,
    kind,
    pageCount,
    addedAt,
    status,
    embeddingModel,
    dimension,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'rag_documents';
  @override
  VerificationContext validateIntegrity(
    Insertable<DocumentRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('page_count')) {
      context.handle(
        _pageCountMeta,
        pageCount.isAcceptableOrUnknown(data['page_count']!, _pageCountMeta),
      );
    } else if (isInserting) {
      context.missing(_pageCountMeta);
    }
    if (data.containsKey('added_at')) {
      context.handle(
        _addedAtMeta,
        addedAt.isAcceptableOrUnknown(data['added_at']!, _addedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_addedAtMeta);
    }
    if (data.containsKey('embedding_model')) {
      context.handle(
        _embeddingModelMeta,
        embeddingModel.isAcceptableOrUnknown(
          data['embedding_model']!,
          _embeddingModelMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_embeddingModelMeta);
    }
    if (data.containsKey('dimension')) {
      context.handle(
        _dimensionMeta,
        dimension.isAcceptableOrUnknown(data['dimension']!, _dimensionMeta),
      );
    } else if (isInserting) {
      context.missing(_dimensionMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  DocumentRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return DocumentRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      kind: $RagDocumentsTable.$converterkind.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}kind'],
        )!,
      ),
      pageCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}page_count'],
      )!,
      addedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}added_at'],
      )!,
      status: $RagDocumentsTable.$converterstatus.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}status'],
        )!,
      ),
      embeddingModel: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}embedding_model'],
      )!,
      dimension: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}dimension'],
      )!,
    );
  }

  @override
  $RagDocumentsTable createAlias(String alias) {
    return $RagDocumentsTable(attachedDatabase, alias);
  }

  static JsonTypeConverter2<SourceKind, String, String> $converterkind =
      const EnumNameConverter<SourceKind>(SourceKind.values);
  static JsonTypeConverter2<DocumentStatus, String, String> $converterstatus =
      const EnumNameConverter<DocumentStatus>(DocumentStatus.values);
}

class DocumentRow extends DataClass implements Insertable<DocumentRow> {
  final String id;
  final String title;
  final SourceKind kind;
  final int pageCount;
  final DateTime addedAt;
  final DocumentStatus status;

  /// The embedding model that made its vectors, and their length.
  final String embeddingModel;
  final int dimension;
  const DocumentRow({
    required this.id,
    required this.title,
    required this.kind,
    required this.pageCount,
    required this.addedAt,
    required this.status,
    required this.embeddingModel,
    required this.dimension,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['title'] = Variable<String>(title);
    {
      map['kind'] = Variable<String>(
        $RagDocumentsTable.$converterkind.toSql(kind),
      );
    }
    map['page_count'] = Variable<int>(pageCount);
    map['added_at'] = Variable<DateTime>(addedAt);
    {
      map['status'] = Variable<String>(
        $RagDocumentsTable.$converterstatus.toSql(status),
      );
    }
    map['embedding_model'] = Variable<String>(embeddingModel);
    map['dimension'] = Variable<int>(dimension);
    return map;
  }

  RagDocumentsCompanion toCompanion(bool nullToAbsent) {
    return RagDocumentsCompanion(
      id: Value(id),
      title: Value(title),
      kind: Value(kind),
      pageCount: Value(pageCount),
      addedAt: Value(addedAt),
      status: Value(status),
      embeddingModel: Value(embeddingModel),
      dimension: Value(dimension),
    );
  }

  factory DocumentRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return DocumentRow(
      id: serializer.fromJson<String>(json['id']),
      title: serializer.fromJson<String>(json['title']),
      kind: $RagDocumentsTable.$converterkind.fromJson(
        serializer.fromJson<String>(json['kind']),
      ),
      pageCount: serializer.fromJson<int>(json['pageCount']),
      addedAt: serializer.fromJson<DateTime>(json['addedAt']),
      status: $RagDocumentsTable.$converterstatus.fromJson(
        serializer.fromJson<String>(json['status']),
      ),
      embeddingModel: serializer.fromJson<String>(json['embeddingModel']),
      dimension: serializer.fromJson<int>(json['dimension']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'title': serializer.toJson<String>(title),
      'kind': serializer.toJson<String>(
        $RagDocumentsTable.$converterkind.toJson(kind),
      ),
      'pageCount': serializer.toJson<int>(pageCount),
      'addedAt': serializer.toJson<DateTime>(addedAt),
      'status': serializer.toJson<String>(
        $RagDocumentsTable.$converterstatus.toJson(status),
      ),
      'embeddingModel': serializer.toJson<String>(embeddingModel),
      'dimension': serializer.toJson<int>(dimension),
    };
  }

  DocumentRow copyWith({
    String? id,
    String? title,
    SourceKind? kind,
    int? pageCount,
    DateTime? addedAt,
    DocumentStatus? status,
    String? embeddingModel,
    int? dimension,
  }) => DocumentRow(
    id: id ?? this.id,
    title: title ?? this.title,
    kind: kind ?? this.kind,
    pageCount: pageCount ?? this.pageCount,
    addedAt: addedAt ?? this.addedAt,
    status: status ?? this.status,
    embeddingModel: embeddingModel ?? this.embeddingModel,
    dimension: dimension ?? this.dimension,
  );
  DocumentRow copyWithCompanion(RagDocumentsCompanion data) {
    return DocumentRow(
      id: data.id.present ? data.id.value : this.id,
      title: data.title.present ? data.title.value : this.title,
      kind: data.kind.present ? data.kind.value : this.kind,
      pageCount: data.pageCount.present ? data.pageCount.value : this.pageCount,
      addedAt: data.addedAt.present ? data.addedAt.value : this.addedAt,
      status: data.status.present ? data.status.value : this.status,
      embeddingModel: data.embeddingModel.present
          ? data.embeddingModel.value
          : this.embeddingModel,
      dimension: data.dimension.present ? data.dimension.value : this.dimension,
    );
  }

  @override
  String toString() {
    return (StringBuffer('DocumentRow(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('kind: $kind, ')
          ..write('pageCount: $pageCount, ')
          ..write('addedAt: $addedAt, ')
          ..write('status: $status, ')
          ..write('embeddingModel: $embeddingModel, ')
          ..write('dimension: $dimension')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    title,
    kind,
    pageCount,
    addedAt,
    status,
    embeddingModel,
    dimension,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DocumentRow &&
          other.id == this.id &&
          other.title == this.title &&
          other.kind == this.kind &&
          other.pageCount == this.pageCount &&
          other.addedAt == this.addedAt &&
          other.status == this.status &&
          other.embeddingModel == this.embeddingModel &&
          other.dimension == this.dimension);
}

class RagDocumentsCompanion extends UpdateCompanion<DocumentRow> {
  final Value<String> id;
  final Value<String> title;
  final Value<SourceKind> kind;
  final Value<int> pageCount;
  final Value<DateTime> addedAt;
  final Value<DocumentStatus> status;
  final Value<String> embeddingModel;
  final Value<int> dimension;
  final Value<int> rowid;
  const RagDocumentsCompanion({
    this.id = const Value.absent(),
    this.title = const Value.absent(),
    this.kind = const Value.absent(),
    this.pageCount = const Value.absent(),
    this.addedAt = const Value.absent(),
    this.status = const Value.absent(),
    this.embeddingModel = const Value.absent(),
    this.dimension = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  RagDocumentsCompanion.insert({
    required String id,
    required String title,
    required SourceKind kind,
    required int pageCount,
    required DateTime addedAt,
    required DocumentStatus status,
    required String embeddingModel,
    required int dimension,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       title = Value(title),
       kind = Value(kind),
       pageCount = Value(pageCount),
       addedAt = Value(addedAt),
       status = Value(status),
       embeddingModel = Value(embeddingModel),
       dimension = Value(dimension);
  static Insertable<DocumentRow> custom({
    Expression<String>? id,
    Expression<String>? title,
    Expression<String>? kind,
    Expression<int>? pageCount,
    Expression<DateTime>? addedAt,
    Expression<String>? status,
    Expression<String>? embeddingModel,
    Expression<int>? dimension,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (title != null) 'title': title,
      if (kind != null) 'kind': kind,
      if (pageCount != null) 'page_count': pageCount,
      if (addedAt != null) 'added_at': addedAt,
      if (status != null) 'status': status,
      if (embeddingModel != null) 'embedding_model': embeddingModel,
      if (dimension != null) 'dimension': dimension,
      if (rowid != null) 'rowid': rowid,
    });
  }

  RagDocumentsCompanion copyWith({
    Value<String>? id,
    Value<String>? title,
    Value<SourceKind>? kind,
    Value<int>? pageCount,
    Value<DateTime>? addedAt,
    Value<DocumentStatus>? status,
    Value<String>? embeddingModel,
    Value<int>? dimension,
    Value<int>? rowid,
  }) {
    return RagDocumentsCompanion(
      id: id ?? this.id,
      title: title ?? this.title,
      kind: kind ?? this.kind,
      pageCount: pageCount ?? this.pageCount,
      addedAt: addedAt ?? this.addedAt,
      status: status ?? this.status,
      embeddingModel: embeddingModel ?? this.embeddingModel,
      dimension: dimension ?? this.dimension,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(
        $RagDocumentsTable.$converterkind.toSql(kind.value),
      );
    }
    if (pageCount.present) {
      map['page_count'] = Variable<int>(pageCount.value);
    }
    if (addedAt.present) {
      map['added_at'] = Variable<DateTime>(addedAt.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(
        $RagDocumentsTable.$converterstatus.toSql(status.value),
      );
    }
    if (embeddingModel.present) {
      map['embedding_model'] = Variable<String>(embeddingModel.value);
    }
    if (dimension.present) {
      map['dimension'] = Variable<int>(dimension.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('RagDocumentsCompanion(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('kind: $kind, ')
          ..write('pageCount: $pageCount, ')
          ..write('addedAt: $addedAt, ')
          ..write('status: $status, ')
          ..write('embeddingModel: $embeddingModel, ')
          ..write('dimension: $dimension, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $RagChunksTable extends RagChunks
    with TableInfo<$RagChunksTable, ChunkRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $RagChunksTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _documentIdMeta = const VerificationMeta(
    'documentId',
  );
  @override
  late final GeneratedColumn<String> documentId = GeneratedColumn<String>(
    'document_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES rag_documents (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _pageMeta = const VerificationMeta('page');
  @override
  late final GeneratedColumn<int> page = GeneratedColumn<int>(
    'page',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ordinalMeta = const VerificationMeta(
    'ordinal',
  );
  @override
  late final GeneratedColumn<int> ordinal = GeneratedColumn<int>(
    'ordinal',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bodyMeta = const VerificationMeta('body');
  @override
  late final GeneratedColumn<String> body = GeneratedColumn<String>(
    'body',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _embeddingMeta = const VerificationMeta(
    'embedding',
  );
  @override
  late final GeneratedColumn<Uint8List> embedding = GeneratedColumn<Uint8List>(
    'embedding',
    aliasedName,
    false,
    type: DriftSqlType.blob,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    documentId,
    page,
    ordinal,
    body,
    embedding,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'rag_chunks';
  @override
  VerificationContext validateIntegrity(
    Insertable<ChunkRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('document_id')) {
      context.handle(
        _documentIdMeta,
        documentId.isAcceptableOrUnknown(data['document_id']!, _documentIdMeta),
      );
    } else if (isInserting) {
      context.missing(_documentIdMeta);
    }
    if (data.containsKey('page')) {
      context.handle(
        _pageMeta,
        page.isAcceptableOrUnknown(data['page']!, _pageMeta),
      );
    } else if (isInserting) {
      context.missing(_pageMeta);
    }
    if (data.containsKey('ordinal')) {
      context.handle(
        _ordinalMeta,
        ordinal.isAcceptableOrUnknown(data['ordinal']!, _ordinalMeta),
      );
    } else if (isInserting) {
      context.missing(_ordinalMeta);
    }
    if (data.containsKey('body')) {
      context.handle(
        _bodyMeta,
        body.isAcceptableOrUnknown(data['body']!, _bodyMeta),
      );
    } else if (isInserting) {
      context.missing(_bodyMeta);
    }
    if (data.containsKey('embedding')) {
      context.handle(
        _embeddingMeta,
        embedding.isAcceptableOrUnknown(data['embedding']!, _embeddingMeta),
      );
    } else if (isInserting) {
      context.missing(_embeddingMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ChunkRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ChunkRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      documentId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}document_id'],
      )!,
      page: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}page'],
      )!,
      ordinal: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}ordinal'],
      )!,
      body: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}body'],
      )!,
      embedding: attachedDatabase.typeMapping.read(
        DriftSqlType.blob,
        data['${effectivePrefix}embedding'],
      )!,
    );
  }

  @override
  $RagChunksTable createAlias(String alias) {
    return $RagChunksTable(attachedDatabase, alias);
  }
}

class ChunkRow extends DataClass implements Insertable<ChunkRow> {
  final int id;
  final String documentId;
  final int page;
  final int ordinal;
  final String body;

  /// Float32, little-endian.
  final Uint8List embedding;
  const ChunkRow({
    required this.id,
    required this.documentId,
    required this.page,
    required this.ordinal,
    required this.body,
    required this.embedding,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['document_id'] = Variable<String>(documentId);
    map['page'] = Variable<int>(page);
    map['ordinal'] = Variable<int>(ordinal);
    map['body'] = Variable<String>(body);
    map['embedding'] = Variable<Uint8List>(embedding);
    return map;
  }

  RagChunksCompanion toCompanion(bool nullToAbsent) {
    return RagChunksCompanion(
      id: Value(id),
      documentId: Value(documentId),
      page: Value(page),
      ordinal: Value(ordinal),
      body: Value(body),
      embedding: Value(embedding),
    );
  }

  factory ChunkRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ChunkRow(
      id: serializer.fromJson<int>(json['id']),
      documentId: serializer.fromJson<String>(json['documentId']),
      page: serializer.fromJson<int>(json['page']),
      ordinal: serializer.fromJson<int>(json['ordinal']),
      body: serializer.fromJson<String>(json['body']),
      embedding: serializer.fromJson<Uint8List>(json['embedding']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'documentId': serializer.toJson<String>(documentId),
      'page': serializer.toJson<int>(page),
      'ordinal': serializer.toJson<int>(ordinal),
      'body': serializer.toJson<String>(body),
      'embedding': serializer.toJson<Uint8List>(embedding),
    };
  }

  ChunkRow copyWith({
    int? id,
    String? documentId,
    int? page,
    int? ordinal,
    String? body,
    Uint8List? embedding,
  }) => ChunkRow(
    id: id ?? this.id,
    documentId: documentId ?? this.documentId,
    page: page ?? this.page,
    ordinal: ordinal ?? this.ordinal,
    body: body ?? this.body,
    embedding: embedding ?? this.embedding,
  );
  ChunkRow copyWithCompanion(RagChunksCompanion data) {
    return ChunkRow(
      id: data.id.present ? data.id.value : this.id,
      documentId: data.documentId.present
          ? data.documentId.value
          : this.documentId,
      page: data.page.present ? data.page.value : this.page,
      ordinal: data.ordinal.present ? data.ordinal.value : this.ordinal,
      body: data.body.present ? data.body.value : this.body,
      embedding: data.embedding.present ? data.embedding.value : this.embedding,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ChunkRow(')
          ..write('id: $id, ')
          ..write('documentId: $documentId, ')
          ..write('page: $page, ')
          ..write('ordinal: $ordinal, ')
          ..write('body: $body, ')
          ..write('embedding: $embedding')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    documentId,
    page,
    ordinal,
    body,
    $driftBlobEquality.hash(embedding),
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ChunkRow &&
          other.id == this.id &&
          other.documentId == this.documentId &&
          other.page == this.page &&
          other.ordinal == this.ordinal &&
          other.body == this.body &&
          $driftBlobEquality.equals(other.embedding, this.embedding));
}

class RagChunksCompanion extends UpdateCompanion<ChunkRow> {
  final Value<int> id;
  final Value<String> documentId;
  final Value<int> page;
  final Value<int> ordinal;
  final Value<String> body;
  final Value<Uint8List> embedding;
  const RagChunksCompanion({
    this.id = const Value.absent(),
    this.documentId = const Value.absent(),
    this.page = const Value.absent(),
    this.ordinal = const Value.absent(),
    this.body = const Value.absent(),
    this.embedding = const Value.absent(),
  });
  RagChunksCompanion.insert({
    this.id = const Value.absent(),
    required String documentId,
    required int page,
    required int ordinal,
    required String body,
    required Uint8List embedding,
  }) : documentId = Value(documentId),
       page = Value(page),
       ordinal = Value(ordinal),
       body = Value(body),
       embedding = Value(embedding);
  static Insertable<ChunkRow> custom({
    Expression<int>? id,
    Expression<String>? documentId,
    Expression<int>? page,
    Expression<int>? ordinal,
    Expression<String>? body,
    Expression<Uint8List>? embedding,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (documentId != null) 'document_id': documentId,
      if (page != null) 'page': page,
      if (ordinal != null) 'ordinal': ordinal,
      if (body != null) 'body': body,
      if (embedding != null) 'embedding': embedding,
    });
  }

  RagChunksCompanion copyWith({
    Value<int>? id,
    Value<String>? documentId,
    Value<int>? page,
    Value<int>? ordinal,
    Value<String>? body,
    Value<Uint8List>? embedding,
  }) {
    return RagChunksCompanion(
      id: id ?? this.id,
      documentId: documentId ?? this.documentId,
      page: page ?? this.page,
      ordinal: ordinal ?? this.ordinal,
      body: body ?? this.body,
      embedding: embedding ?? this.embedding,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (documentId.present) {
      map['document_id'] = Variable<String>(documentId.value);
    }
    if (page.present) {
      map['page'] = Variable<int>(page.value);
    }
    if (ordinal.present) {
      map['ordinal'] = Variable<int>(ordinal.value);
    }
    if (body.present) {
      map['body'] = Variable<String>(body.value);
    }
    if (embedding.present) {
      map['embedding'] = Variable<Uint8List>(embedding.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('RagChunksCompanion(')
          ..write('id: $id, ')
          ..write('documentId: $documentId, ')
          ..write('page: $page, ')
          ..write('ordinal: $ordinal, ')
          ..write('body: $body, ')
          ..write('embedding: $embedding')
          ..write(')'))
        .toString();
  }
}

class RagChunksFts extends Table
    with
        TableInfo<RagChunksFts, RagChunksFt>,
        VirtualTableInfo<RagChunksFts, RagChunksFt> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  RagChunksFts(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _bodyMeta = const VerificationMeta('body');
  late final GeneratedColumn<String> body = GeneratedColumn<String>(
    'body',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: '',
  );
  @override
  List<GeneratedColumn> get $columns => [body];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'rag_chunks_fts';
  @override
  VerificationContext validateIntegrity(
    Insertable<RagChunksFt> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('body')) {
      context.handle(
        _bodyMeta,
        body.isAcceptableOrUnknown(data['body']!, _bodyMeta),
      );
    } else if (isInserting) {
      context.missing(_bodyMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => const {};
  @override
  RagChunksFt map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return RagChunksFt(
      body: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}body'],
      )!,
    );
  }

  @override
  RagChunksFts createAlias(String alias) {
    return RagChunksFts(attachedDatabase, alias);
  }

  @override
  bool get dontWriteConstraints => true;
  @override
  String get moduleAndArgs =>
      'fts5(body, content=\'rag_chunks\', content_rowid=\'id\', tokenize=\'unicode61 remove_diacritics 2\')';
}

class RagChunksFt extends DataClass implements Insertable<RagChunksFt> {
  final String body;
  const RagChunksFt({required this.body});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['body'] = Variable<String>(body);
    return map;
  }

  RagChunksFtsCompanion toCompanion(bool nullToAbsent) {
    return RagChunksFtsCompanion(body: Value(body));
  }

  factory RagChunksFt.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return RagChunksFt(body: serializer.fromJson<String>(json['body']));
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{'body': serializer.toJson<String>(body)};
  }

  RagChunksFt copyWith({String? body}) => RagChunksFt(body: body ?? this.body);
  RagChunksFt copyWithCompanion(RagChunksFtsCompanion data) {
    return RagChunksFt(body: data.body.present ? data.body.value : this.body);
  }

  @override
  String toString() {
    return (StringBuffer('RagChunksFt(')
          ..write('body: $body')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => body.hashCode;
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RagChunksFt && other.body == this.body);
}

class RagChunksFtsCompanion extends UpdateCompanion<RagChunksFt> {
  final Value<String> body;
  final Value<int> rowid;
  const RagChunksFtsCompanion({
    this.body = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  RagChunksFtsCompanion.insert({
    required String body,
    this.rowid = const Value.absent(),
  }) : body = Value(body);
  static Insertable<RagChunksFt> custom({
    Expression<String>? body,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (body != null) 'body': body,
      if (rowid != null) 'rowid': rowid,
    });
  }

  RagChunksFtsCompanion copyWith({Value<String>? body, Value<int>? rowid}) {
    return RagChunksFtsCompanion(
      body: body ?? this.body,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (body.present) {
      map['body'] = Variable<String>(body.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('RagChunksFtsCompanion(')
          ..write('body: $body, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$RagDatabase extends GeneratedDatabase {
  _$RagDatabase(QueryExecutor e) : super(e);
  $RagDatabaseManager get managers => $RagDatabaseManager(this);
  late final $RagDocumentsTable ragDocuments = $RagDocumentsTable(this);
  late final $RagChunksTable ragChunks = $RagChunksTable(this);
  late final RagChunksFts ragChunksFts = RagChunksFts(this);
  late final Trigger ragChunksAi = Trigger(
    'CREATE TRIGGER rag_chunks_ai AFTER INSERT ON rag_chunks BEGIN INSERT INTO rag_chunks_fts ("rowid", body) VALUES (new.id, new.body);END',
    'rag_chunks_ai',
  );
  late final Trigger ragChunksAd = Trigger(
    'CREATE TRIGGER rag_chunks_ad AFTER DELETE ON rag_chunks BEGIN INSERT INTO rag_chunks_fts (rag_chunks_fts, "rowid", body) VALUES (\'delete\', old.id, old.body);END',
    'rag_chunks_ad',
  );
  late final Trigger ragChunksAu = Trigger(
    'CREATE TRIGGER rag_chunks_au AFTER UPDATE OF body ON rag_chunks BEGIN INSERT INTO rag_chunks_fts (rag_chunks_fts, "rowid", body) VALUES (\'delete\', old.id, old.body);INSERT INTO rag_chunks_fts ("rowid", body) VALUES (new.id, new.body);END',
    'rag_chunks_au',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    ragDocuments,
    ragChunks,
    ragChunksFts,
    ragChunksAi,
    ragChunksAd,
    ragChunksAu,
  ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules([
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'rag_documents',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('rag_chunks', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'rag_chunks',
        limitUpdateKind: UpdateKind.insert,
      ),
      result: [TableUpdate('rag_chunks_fts', kind: UpdateKind.insert)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'rag_chunks',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('rag_chunks_fts', kind: UpdateKind.insert)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'rag_chunks',
        limitUpdateKind: UpdateKind.update,
      ),
      result: [TableUpdate('rag_chunks_fts', kind: UpdateKind.insert)],
    ),
  ]);
}

typedef $$RagDocumentsTableCreateCompanionBuilder =
    RagDocumentsCompanion Function({
      required String id,
      required String title,
      required SourceKind kind,
      required int pageCount,
      required DateTime addedAt,
      required DocumentStatus status,
      required String embeddingModel,
      required int dimension,
      Value<int> rowid,
    });
typedef $$RagDocumentsTableUpdateCompanionBuilder =
    RagDocumentsCompanion Function({
      Value<String> id,
      Value<String> title,
      Value<SourceKind> kind,
      Value<int> pageCount,
      Value<DateTime> addedAt,
      Value<DocumentStatus> status,
      Value<String> embeddingModel,
      Value<int> dimension,
      Value<int> rowid,
    });

final class $$RagDocumentsTableReferences
    extends BaseReferences<_$RagDatabase, $RagDocumentsTable, DocumentRow> {
  $$RagDocumentsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$RagChunksTable, List<ChunkRow>>
  _ragChunksRefsTable(_$RagDatabase db) => MultiTypedResultKey.fromTable(
    db.ragChunks,
    aliasName: 'rag_documents__id__rag_chunks__document_id',
  );

  $$RagChunksTableProcessedTableManager get ragChunksRefs {
    final manager = $$RagChunksTableTableManager(
      $_db,
      $_db.ragChunks,
    ).filter((f) => f.documentId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_ragChunksRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$RagDocumentsTableFilterComposer
    extends Composer<_$RagDatabase, $RagDocumentsTable> {
  $$RagDocumentsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<SourceKind, SourceKind, String> get kind =>
      $composableBuilder(
        column: $table.kind,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnFilters<int> get pageCount => $composableBuilder(
    column: $table.pageCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get addedAt => $composableBuilder(
    column: $table.addedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<DocumentStatus, DocumentStatus, String>
  get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnWithTypeConverterFilters(column),
  );

  ColumnFilters<String> get embeddingModel => $composableBuilder(
    column: $table.embeddingModel,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get dimension => $composableBuilder(
    column: $table.dimension,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> ragChunksRefs(
    Expression<bool> Function($$RagChunksTableFilterComposer f) f,
  ) {
    final $$RagChunksTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.ragChunks,
      getReferencedColumn: (t) => t.documentId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$RagChunksTableFilterComposer(
            $db: $db,
            $table: $db.ragChunks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$RagDocumentsTableOrderingComposer
    extends Composer<_$RagDatabase, $RagDocumentsTable> {
  $$RagDocumentsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get pageCount => $composableBuilder(
    column: $table.pageCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get addedAt => $composableBuilder(
    column: $table.addedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get embeddingModel => $composableBuilder(
    column: $table.embeddingModel,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get dimension => $composableBuilder(
    column: $table.dimension,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$RagDocumentsTableAnnotationComposer
    extends Composer<_$RagDatabase, $RagDocumentsTable> {
  $$RagDocumentsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumnWithTypeConverter<SourceKind, String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<int> get pageCount =>
      $composableBuilder(column: $table.pageCount, builder: (column) => column);

  GeneratedColumn<DateTime> get addedAt =>
      $composableBuilder(column: $table.addedAt, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DocumentStatus, String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<String> get embeddingModel => $composableBuilder(
    column: $table.embeddingModel,
    builder: (column) => column,
  );

  GeneratedColumn<int> get dimension =>
      $composableBuilder(column: $table.dimension, builder: (column) => column);

  Expression<T> ragChunksRefs<T extends Object>(
    Expression<T> Function($$RagChunksTableAnnotationComposer a) f,
  ) {
    final $$RagChunksTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.ragChunks,
      getReferencedColumn: (t) => t.documentId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$RagChunksTableAnnotationComposer(
            $db: $db,
            $table: $db.ragChunks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$RagDocumentsTableTableManager
    extends
        RootTableManager<
          _$RagDatabase,
          $RagDocumentsTable,
          DocumentRow,
          $$RagDocumentsTableFilterComposer,
          $$RagDocumentsTableOrderingComposer,
          $$RagDocumentsTableAnnotationComposer,
          $$RagDocumentsTableCreateCompanionBuilder,
          $$RagDocumentsTableUpdateCompanionBuilder,
          (DocumentRow, $$RagDocumentsTableReferences),
          DocumentRow,
          PrefetchHooks Function({bool ragChunksRefs})
        > {
  $$RagDocumentsTableTableManager(_$RagDatabase db, $RagDocumentsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$RagDocumentsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$RagDocumentsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$RagDocumentsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<SourceKind> kind = const Value.absent(),
                Value<int> pageCount = const Value.absent(),
                Value<DateTime> addedAt = const Value.absent(),
                Value<DocumentStatus> status = const Value.absent(),
                Value<String> embeddingModel = const Value.absent(),
                Value<int> dimension = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => RagDocumentsCompanion(
                id: id,
                title: title,
                kind: kind,
                pageCount: pageCount,
                addedAt: addedAt,
                status: status,
                embeddingModel: embeddingModel,
                dimension: dimension,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String title,
                required SourceKind kind,
                required int pageCount,
                required DateTime addedAt,
                required DocumentStatus status,
                required String embeddingModel,
                required int dimension,
                Value<int> rowid = const Value.absent(),
              }) => RagDocumentsCompanion.insert(
                id: id,
                title: title,
                kind: kind,
                pageCount: pageCount,
                addedAt: addedAt,
                status: status,
                embeddingModel: embeddingModel,
                dimension: dimension,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$RagDocumentsTable, DocumentRow>(table),
                  $$RagDocumentsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({ragChunksRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [if (ragChunksRefs) db.ragChunks],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (ragChunksRefs)
                    await $_getPrefetchedDataByColumns<
                      DocumentRow,
                      $RagDocumentsTable,
                      ChunkRow,
                      $RagChunksTable
                    >(
                      currentTable: table,
                      referencedTable: $$RagDocumentsTableReferences
                          ._ragChunksRefsTable(db),
                      managerFromTypedResult: (p0) =>
                          $$RagDocumentsTableReferences(
                            db,
                            table,
                            p0,
                          ).ragChunksRefs,
                      currentColumn: 'id',
                      referencedColumn: 'document_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$RagDocumentsTableProcessedTableManager =
    ProcessedTableManager<
      _$RagDatabase,
      $RagDocumentsTable,
      DocumentRow,
      $$RagDocumentsTableFilterComposer,
      $$RagDocumentsTableOrderingComposer,
      $$RagDocumentsTableAnnotationComposer,
      $$RagDocumentsTableCreateCompanionBuilder,
      $$RagDocumentsTableUpdateCompanionBuilder,
      (DocumentRow, $$RagDocumentsTableReferences),
      DocumentRow,
      PrefetchHooks Function({bool ragChunksRefs})
    >;
typedef $$RagChunksTableCreateCompanionBuilder = RagChunksCompanion Function({
  Value<int> id,
  required String documentId,
  required int page,
  required int ordinal,
  required String body,
  required Uint8List embedding,
});
typedef $$RagChunksTableUpdateCompanionBuilder = RagChunksCompanion Function({
  Value<int> id,
  Value<String> documentId,
  Value<int> page,
  Value<int> ordinal,
  Value<String> body,
  Value<Uint8List> embedding,
});

final class $$RagChunksTableReferences
    extends BaseReferences<_$RagDatabase, $RagChunksTable, ChunkRow> {
  $$RagChunksTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $RagDocumentsTable _documentIdTable(_$RagDatabase db) =>
      db.ragDocuments.createAlias('rag_chunks__document_id__rag_documents__id');

  $$RagDocumentsTableProcessedTableManager get documentId {
    final $_column = $_itemColumn<String>('document_id')!;

    final manager = $$RagDocumentsTableTableManager(
      $_db,
      $_db.ragDocuments,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_documentIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$RagChunksTableFilterComposer
    extends Composer<_$RagDatabase, $RagChunksTable> {
  $$RagChunksTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get page => $composableBuilder(
    column: $table.page,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get ordinal => $composableBuilder(
    column: $table.ordinal,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<Uint8List> get embedding => $composableBuilder(
    column: $table.embedding,
    builder: (column) => ColumnFilters(column),
  );

  $$RagDocumentsTableFilterComposer get documentId {
    final $$RagDocumentsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.documentId,
      referencedTable: $db.ragDocuments,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$RagDocumentsTableFilterComposer(
            $db: $db,
            $table: $db.ragDocuments,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$RagChunksTableOrderingComposer
    extends Composer<_$RagDatabase, $RagChunksTable> {
  $$RagChunksTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get page => $composableBuilder(
    column: $table.page,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get ordinal => $composableBuilder(
    column: $table.ordinal,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<Uint8List> get embedding => $composableBuilder(
    column: $table.embedding,
    builder: (column) => ColumnOrderings(column),
  );

  $$RagDocumentsTableOrderingComposer get documentId {
    final $$RagDocumentsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.documentId,
      referencedTable: $db.ragDocuments,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$RagDocumentsTableOrderingComposer(
            $db: $db,
            $table: $db.ragDocuments,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$RagChunksTableAnnotationComposer
    extends Composer<_$RagDatabase, $RagChunksTable> {
  $$RagChunksTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get page =>
      $composableBuilder(column: $table.page, builder: (column) => column);

  GeneratedColumn<int> get ordinal =>
      $composableBuilder(column: $table.ordinal, builder: (column) => column);

  GeneratedColumn<String> get body =>
      $composableBuilder(column: $table.body, builder: (column) => column);

  GeneratedColumn<Uint8List> get embedding =>
      $composableBuilder(column: $table.embedding, builder: (column) => column);

  $$RagDocumentsTableAnnotationComposer get documentId {
    final $$RagDocumentsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.documentId,
      referencedTable: $db.ragDocuments,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$RagDocumentsTableAnnotationComposer(
            $db: $db,
            $table: $db.ragDocuments,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$RagChunksTableTableManager
    extends
        RootTableManager<
          _$RagDatabase,
          $RagChunksTable,
          ChunkRow,
          $$RagChunksTableFilterComposer,
          $$RagChunksTableOrderingComposer,
          $$RagChunksTableAnnotationComposer,
          $$RagChunksTableCreateCompanionBuilder,
          $$RagChunksTableUpdateCompanionBuilder,
          (ChunkRow, $$RagChunksTableReferences),
          ChunkRow,
          PrefetchHooks Function({bool documentId})
        > {
  $$RagChunksTableTableManager(_$RagDatabase db, $RagChunksTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$RagChunksTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$RagChunksTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$RagChunksTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> documentId = const Value.absent(),
                Value<int> page = const Value.absent(),
                Value<int> ordinal = const Value.absent(),
                Value<String> body = const Value.absent(),
                Value<Uint8List> embedding = const Value.absent(),
              }) => RagChunksCompanion(
                id: id,
                documentId: documentId,
                page: page,
                ordinal: ordinal,
                body: body,
                embedding: embedding,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String documentId,
                required int page,
                required int ordinal,
                required String body,
                required Uint8List embedding,
              }) => RagChunksCompanion.insert(
                id: id,
                documentId: documentId,
                page: page,
                ordinal: ordinal,
                body: body,
                embedding: embedding,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$RagChunksTable, ChunkRow>(table),
                  $$RagChunksTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({documentId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (documentId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.documentId,
                        referencedTable: $$RagChunksTableReferences
                            ._documentIdTable(db),
                        referencedColumn: $$RagChunksTableReferences
                            ._documentIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$RagChunksTableProcessedTableManager =
    ProcessedTableManager<
      _$RagDatabase,
      $RagChunksTable,
      ChunkRow,
      $$RagChunksTableFilterComposer,
      $$RagChunksTableOrderingComposer,
      $$RagChunksTableAnnotationComposer,
      $$RagChunksTableCreateCompanionBuilder,
      $$RagChunksTableUpdateCompanionBuilder,
      (ChunkRow, $$RagChunksTableReferences),
      ChunkRow,
      PrefetchHooks Function({bool documentId})
    >;
typedef $RagChunksFtsCreateCompanionBuilder = RagChunksFtsCompanion Function({
  required String body,
  Value<int> rowid,
});
typedef $RagChunksFtsUpdateCompanionBuilder = RagChunksFtsCompanion Function({
  Value<String> body,
  Value<int> rowid,
});

class $RagChunksFtsFilterComposer
    extends Composer<_$RagDatabase, RagChunksFts> {
  $RagChunksFtsFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnFilters(column),
  );
}

class $RagChunksFtsOrderingComposer
    extends Composer<_$RagDatabase, RagChunksFts> {
  $RagChunksFtsOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnOrderings(column),
  );
}

class $RagChunksFtsAnnotationComposer
    extends Composer<_$RagDatabase, RagChunksFts> {
  $RagChunksFtsAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get body =>
      $composableBuilder(column: $table.body, builder: (column) => column);
}

class $RagChunksFtsTableManager
    extends
        RootTableManager<
          _$RagDatabase,
          RagChunksFts,
          RagChunksFt,
          $RagChunksFtsFilterComposer,
          $RagChunksFtsOrderingComposer,
          $RagChunksFtsAnnotationComposer,
          $RagChunksFtsCreateCompanionBuilder,
          $RagChunksFtsUpdateCompanionBuilder,
          (
            RagChunksFt,
            BaseReferences<_$RagDatabase, RagChunksFts, RagChunksFt>,
          ),
          RagChunksFt,
          PrefetchHooks Function()
        > {
  $RagChunksFtsTableManager(_$RagDatabase db, RagChunksFts table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $RagChunksFtsFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $RagChunksFtsOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $RagChunksFtsAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> body = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) => RagChunksFtsCompanion(body: body, rowid: rowid),
          createCompanionCallback: ({
            required String body,
            Value<int> rowid = const Value.absent(),
          }) => RagChunksFtsCompanion.insert(body: body, rowid: rowid),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<RagChunksFts, RagChunksFt>(table),
                  BaseReferences<_$RagDatabase, RagChunksFts, RagChunksFt>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $RagChunksFtsProcessedTableManager =
    ProcessedTableManager<
      _$RagDatabase,
      RagChunksFts,
      RagChunksFt,
      $RagChunksFtsFilterComposer,
      $RagChunksFtsOrderingComposer,
      $RagChunksFtsAnnotationComposer,
      $RagChunksFtsCreateCompanionBuilder,
      $RagChunksFtsUpdateCompanionBuilder,
      (RagChunksFt, BaseReferences<_$RagDatabase, RagChunksFts, RagChunksFt>),
      RagChunksFt,
      PrefetchHooks Function()
    >;

class $RagDatabaseManager {
  final _$RagDatabase _db;
  $RagDatabaseManager(this._db);
  $$RagDocumentsTableTableManager get ragDocuments =>
      $$RagDocumentsTableTableManager(_db, _db.ragDocuments);
  $$RagChunksTableTableManager get ragChunks =>
      $$RagChunksTableTableManager(_db, _db.ragChunks);
  $RagChunksFtsTableManager get ragChunksFts =>
      $RagChunksFtsTableManager(_db, _db.ragChunksFts);
}
