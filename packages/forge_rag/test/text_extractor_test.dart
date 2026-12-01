import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:forge_rag/forge_rag.dart';
import 'package:forge_rag/src/data/text_extractor.dart';

void main() {
  test('stripMarkdown removes syntax and keeps the words', () {
    const markdown = '''
---
title: x
---
# Heading

Some **bold** and _italic_ text with `code` and a [link](http://a.b).
snake_case_name stays.

- item one
1. item two
> quoted

![alt](img.png)
```dart
```
''';
    expect(
      stripMarkdown(markdown),
      'Heading\n\nSome bold and italic text with code and a link.\n'
      'snake_case_name stays.\n\nitem one\nitem two\nquoted',
    );
  });

  test('reads text and Markdown files as one page', () async {
    final dir = await Directory.systemTemp.createTemp('rag_extract');
    addTearDown(() => dir.delete(recursive: true));
    final txt = File('${dir.path}/a.txt')..writeAsStringSync('Plain text');
    final md = File('${dir.path}/b.md')..writeAsStringSync('# Title\nBody');
    const extractor = FileTextExtractor();
    expect(await extractor.extract(txt.path, SourceKind.text), ['Plain text']);
    expect(await extractor.extract(md.path, SourceKind.markdown), [
      'Title\nBody',
    ]);
  });

  test('a missing file is an ExtractionFailure', () {
    expect(
      const FileTextExtractor().extract('/no/such/file.txt', SourceKind.text),
      throwsA(isA<ExtractionFailure>()),
    );
  });
}
