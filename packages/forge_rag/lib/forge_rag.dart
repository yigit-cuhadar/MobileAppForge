/// Questions over the user's own documents, on the device: add a PDF, text
/// or Markdown file, search it, and answer from what was found with cited
/// sources.
///
/// Register `RagModule(databasePath: ...)` after `LlmModule`; the package
/// keeps its own database file there. The app loads an embedding model into
/// the `LlmEngine` before `DocumentIndex.addDocument` or `search`, and a chat
/// model before answering.
///
/// Answering: `search`, then `buildGroundedMessages(question, hits)` into a
/// `ChatRequest`, then `parseCitations(answer, hits)` for the `Source`s the
/// model cited. Failures are `Result`s; `addDocument` ends with
/// `IndexFailed`, `NoTextFailure` for a scan. PDF text comes from PDFium
/// (pdfrx), so a PDF scan needs OCR, which this package does not do.
/// Cancelling the `addDocument` stream before `IndexDone` drops the
/// document; once the document is complete it stays.
///
/// Documents remember the embedding model that made their vectors. After the
/// app changes the model, `search` fails with `EmbeddingMismatchFailure`
/// naming the documents to index again (delete, then add).
///
/// The drift code is generated and committed (`dart run build_runner build`
/// after changing `rag_database.dart`).
library;

export 'src/domain/document_index.dart';
export 'src/domain/grounded_prompt.dart';
export 'src/domain/rag_failure.dart';
export 'src/domain/rag_models.dart';
export 'src/rag_module.dart';
