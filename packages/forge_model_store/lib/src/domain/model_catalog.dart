import 'package:forge_core/forge_core.dart';

import 'model_entry.dart';

/// The entries of a catalog that parsed, and the ids of those that did not
/// (`#<index>` for an entry without a usable id).
class ParsedCatalog extends Equatable {
  const ParsedCatalog(this.entries, this.rejected);

  final List<ModelEntry> entries;
  final List<String> rejected;

  @override
  List<Object?> get props => [entries, rejected];
}

/// Parses a decoded JSON list, rejecting bad entries one by one: a missing or
/// mistyped field, an unknown format or capability, a url that is not https,
/// a sha256 that is not 64 hex digits, a duplicate id.
ParsedCatalog parseCatalog(Object? json) {
  if (json is! List) return const ParsedCatalog([], ['#catalog']);
  final entries = <ModelEntry>[];
  final rejected = <String>[];
  final seen = <String>{};
  for (var i = 0; i < json.length; i++) {
    final item = json[i];
    final entry = ModelEntry.tryFromJson(item);
    if (entry != null && seen.add(entry.id)) {
      entries.add(entry);
    } else {
      final id = item is Map ? item['id'] : null;
      rejected.add(id is String && id.isNotEmpty ? id : '#$i');
    }
  }
  return ParsedCatalog(entries, rejected);
}
