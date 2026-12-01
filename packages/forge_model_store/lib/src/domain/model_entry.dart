import 'package:forge_core/forge_core.dart';

final _idPattern = RegExp(r'^[a-z0-9][a-z0-9._-]*$');
final _sha256Pattern = RegExp(r'^[0-9a-f]{64}$');

enum ModelFormat { gguf, litertlm }

enum ModelCapability { text, vision, audio, tools, embedding, speech }

/// One file to download: the model itself or its multimodal projector.
class ModelFile extends Equatable {
  const ModelFile({
    required this.url,
    required this.sha256,
    required this.bytes,
  });

  final String url;

  /// Lowercase hex.
  final String sha256;
  final int bytes;

  @override
  List<Object?> get props => [url, sha256, bytes];
}

/// A model the app offers, as its catalog describes it.
class ModelEntry extends Equatable {
  const ModelEntry({
    required this.id,
    required this.name,
    required this.family,
    required this.format,
    required this.file,
    required this.minMemoryBytes,
    required this.capabilities,
    required this.licence,
    this.projector,
  });

  /// Names the model's folder on disk: lowercase letters, digits, `.`, `_`
  /// and `-`.
  final String id;
  final String name;
  final String family;
  final ModelFormat format;
  final ModelFile file;

  /// Free memory the model needs to run.
  final int minMemoryBytes;
  final Set<ModelCapability> capabilities;
  final String licence;

  /// The multimodal projector some vision and audio models load beside the
  /// model.
  final ModelFile? projector;

  /// Disk the files take together.
  int get totalBytes => file.bytes + (projector?.bytes ?? 0);

  /// The entry [json] describes, or null when it is not valid: a missing or
  /// mistyped field, an unknown format or capability, a url that is not
  /// https, a sha256 that is not 64 hex digits.
  static ModelEntry? tryFromJson(Object? json) =>
      json is Map<String, Object?> ? _entryFromJson(json) : null;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'family': family,
    'format': format.name,
    ..._fileToJson(file),
    'minMemoryBytes': minMemoryBytes,
    'capabilities': [for (final c in capabilities) c.name],
    'licence': licence,
    if (projector != null) 'projector': _fileToJson(projector!),
  };

  @override
  List<Object?> get props => [
    id,
    name,
    family,
    format,
    file,
    minMemoryBytes,
    capabilities,
    licence,
    projector,
  ];
}

Map<String, Object?> _fileToJson(ModelFile f) => {
  'url': f.url,
  'sha256': f.sha256,
  'bytes': f.bytes,
};

ModelEntry? _entryFromJson(Map<String, Object?> j) {
  final id = j['id'];
  final name = j['name'];
  final family = j['family'];
  final licence = j['licence'];
  final minMemory = j['minMemoryBytes'];
  final capabilities = j['capabilities'];
  final file = _fileOrNull(j);
  final projectorJson = j['projector'];
  final projector = projectorJson is Map<String, Object?>
      ? _fileOrNull(projectorJson)
      : null;
  final format = ModelFormat.values.asNameMap()[j['format']];
  if (id is! String || !_idPattern.hasMatch(id)) return null;
  if (name is! String || name.isEmpty) return null;
  if (family is! String || family.isEmpty) return null;
  if (licence is! String || licence.isEmpty) return null;
  if (minMemory is! int || minMemory <= 0) return null;
  if (format == null || file == null) return null;
  if (projectorJson != null && projector == null) return null;
  if (capabilities is! List || capabilities.isEmpty) return null;
  final parsed = <ModelCapability>{};
  for (final c in capabilities) {
    final capability = ModelCapability.values.asNameMap()[c];
    if (capability == null) return null;
    parsed.add(capability);
  }
  return ModelEntry(
    id: id,
    name: name,
    family: family,
    format: format,
    file: file,
    minMemoryBytes: minMemory,
    capabilities: parsed,
    licence: licence,
    projector: projector,
  );
}

ModelFile? _fileOrNull(Map<String, Object?> j) {
  final url = j['url'];
  final sha256 = j['sha256'];
  final bytes = j['bytes'];
  if (url is! String || Uri.tryParse(url)?.scheme != 'https') return null;
  if (sha256 is! String || !_sha256Pattern.hasMatch(sha256)) return null;
  if (bytes is! int || bytes <= 0) return null;
  return ModelFile(url: url, sha256: sha256, bytes: bytes);
}
