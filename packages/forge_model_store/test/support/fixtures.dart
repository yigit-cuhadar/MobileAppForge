import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:forge_model_store/forge_model_store.dart';

String sha256Of(String text) => sha256.convert(utf8.encode(text)).toString();

const goodJson = <String, Object?>{
  'id': 'gemma-3n-e2b',
  'name': 'Gemma 3n E2B',
  'family': 'gemma',
  'format': 'litertlm',
  'url': 'https://huggingface.co/x/resolve/main/m.litertlm',
  'sha256': '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
  'bytes': 3000,
  'minMemoryBytes': 4000,
  'capabilities': ['text', 'vision'],
  'licence': 'gemma',
};

Map<String, Object?> jsonWith(Map<String, Object?> changes) => {
  ...goodJson,
  ...changes,
};

/// An entry whose files hold [model] and [projector] as text.
ModelEntry entryOf(String id, {String model = 'weights', String? projector}) =>
    ModelEntry(
      id: id,
      name: id,
      family: 'f',
      format: ModelFormat.gguf,
      file: ModelFile(
        url: 'https://x.test/$id.gguf',
        sha256: sha256Of(model),
        bytes: 1000,
      ),
      minMemoryBytes: 2000,
      capabilities: const {ModelCapability.text},
      licence: 'mit',
      projector: projector == null
          ? null
          : ModelFile(
              url: 'https://x.test/$id-mm.gguf',
              sha256: sha256Of(projector),
              bytes: 500,
            ),
    );
