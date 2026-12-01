import 'package:flutter_test/flutter_test.dart';
import 'package:forge_model_store/forge_model_store.dart';

import 'support/fixtures.dart';

void main() {
  test('parses a good entry', () {
    final parsed = parseCatalog([goodJson]);

    expect(parsed.rejected, isEmpty);
    final e = parsed.entries.single;
    expect(e.id, 'gemma-3n-e2b');
    expect(e.format, ModelFormat.litertlm);
    expect(e.capabilities, {ModelCapability.text, ModelCapability.vision});
    expect(e.file.bytes, 3000);
    expect(e.projector, isNull);
    expect(e.totalBytes, 3000);
  });

  test('parses a projector and counts its bytes', () {
    final e = ModelEntry.tryFromJson(
      jsonWith({
        'projector': {
          'url': 'https://huggingface.co/x/mm.gguf',
          'sha256': sha256Of('mm'),
          'bytes': 400,
        },
      }),
    )!;

    expect(e.projector!.bytes, 400);
    expect(e.totalBytes, 3400);
  });

  test('toJson and tryFromJson round-trip', () {
    final entry = entryOf('m', projector: 'mm');

    expect(ModelEntry.tryFromJson(entry.toJson()), entry);
  });

  test('keeps the good entries and names the bad ones', () {
    final parsed = parseCatalog([
      goodJson,
      jsonWith({'id': 'bad-format', 'format': 'onnx'}),
      jsonWith({'id': 'other'}),
      'junk',
      {'name': 'no id'},
    ]);

    expect(parsed.entries.map((e) => e.id), ['gemma-3n-e2b', 'other']);
    expect(parsed.rejected, ['bad-format', '#3', '#4']);
  });

  test('rejects a duplicate id after the first', () {
    final parsed = parseCatalog([
      goodJson,
      jsonWith({'name': 'again'}),
    ]);

    expect(parsed.entries.single.name, 'Gemma 3n E2B');
    expect(parsed.rejected, ['gemma-3n-e2b']);
  });

  test('a catalog that is not a list is rejected whole', () {
    expect(parseCatalog({'models': []}).entries, isEmpty);
    expect(parseCatalog(null).rejected, ['#catalog']);
    expect(parseCatalog(<Object?>[]).rejected, isEmpty);
  });

  group('rejects', () {
    final cases = <String, Map<String, Object?>>{
      'an id that could leave its folder': {'id': '../x'},
      'an uppercase id': {'id': 'Gemma'},
      'an http url': {'url': 'http://huggingface.co/m.gguf'},
      'a short sha256': {'sha256': 'abc'},
      'an uppercase sha256': {
        'sha256':
            '0123456789ABCDEF0123456789abcdef0123456789abcdef0123456789abcdef',
      },
      'zero bytes': {'bytes': 0},
      'bytes as text': {'bytes': '3000'},
      'no memory need': {'minMemoryBytes': 0},
      'an unknown capability': {
        'capabilities': ['text', 'telepathy'],
      },
      'no capabilities': {'capabilities': <String>[]},
      'a blank licence': {'licence': ''},
      'a broken projector': {
        'projector': {'url': 'https://x.test/m', 'bytes': 1},
      },
    };
    for (final MapEntry(:key, :value) in cases.entries) {
      test(key, () {
        expect(ModelEntry.tryFromJson(jsonWith(value)), isNull);
      });
    }
  });
}
