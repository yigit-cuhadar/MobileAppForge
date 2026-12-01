import 'dart:io';

import 'package:pdfrx/pdfrx.dart';

import '../domain/rag_failure.dart';
import '../domain/rag_models.dart';

/// The text of a file, one string per page.
abstract interface class TextExtractor {
  /// Throws `ExtractionFailure` when the file cannot be read.
  Future<List<String>> extract(String path, SourceKind kind);
}

/// PDFs through PDFium (pdfrx); text files read as UTF-8, Markdown with its
/// syntax removed. Text and Markdown are a single page.
class FileTextExtractor implements TextExtractor {
  const FileTextExtractor();

  @override
  Future<List<String>> extract(String path, SourceKind kind) async {
    try {
      return switch (kind) {
        SourceKind.pdf => await _pdfPages(path),
        SourceKind.text => [await File(path).readAsString()],
        SourceKind.markdown => [stripMarkdown(await File(path).readAsString())],
      };
    } catch (error) {
      throw ExtractionFailure('Could not read the document', cause: error);
    }
  }

  Future<List<String>> _pdfPages(String path) async {
    await pdfrxFlutterInitialize();
    final document = await PdfDocument.openFile(path);
    try {
      return [
        for (final page in document.pages)
          (await page.loadStructuredText(ensureLoaded: true)).fullText,
      ];
    } finally {
      await document.dispose();
    }
  }
}

/// Markdown as plain text: headings, emphasis, lists, quotes, code fences,
/// links (kept as their text) and images (dropped) lose their markup.
String stripMarkdown(String markdown) {
  var text = markdown
      .replaceAll('\r\n', '\n')
      .replaceAll(RegExp(r'^---\n[\s\S]*?\n---\n'), '')
      .replaceAll(RegExp(r'^[ \t]*(```|~~~).*$', multiLine: true), '')
      .replaceAll(RegExp(r'!\[[^\]]*\]\([^)]*\)'), '')
      .replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]*\)'), (m) => m.group(1)!)
      .replaceAll(RegExp(r'^[ \t]{0,3}#{1,6}[ \t]+', multiLine: true), '')
      .replaceAll(RegExp(r'^[ \t]*>[ \t]?', multiLine: true), '')
      .replaceAll(RegExp(r'^[ \t]*([-*+]|\d+\.)[ \t]+', multiLine: true), '')
      .replaceAll(RegExp(r'^[ \t]*([-*_][ \t]*){3,}$', multiLine: true), '');
  text = text
      .replaceAllMapped(
        RegExp(r'(\*\*|(?<!\w)__)(.+?)(\*\*|__(?!\w))'),
        (m) => m.group(2)!,
      )
      .replaceAllMapped(RegExp(r'\*(.+?)\*'), (m) => m.group(1)!)
      .replaceAllMapped(RegExp(r'(?<!\w)_(.+?)_(?!\w)'), (m) => m.group(1)!)
      .replaceAllMapped(RegExp(r'~~(.+?)~~'), (m) => m.group(1)!)
      .replaceAllMapped(RegExp(r'`([^`]+)`'), (m) => m.group(1)!);
  return text.trim();
}
