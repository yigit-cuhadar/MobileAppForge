import 'package:forge_core/forge_core.dart';

/// What the announcements page needs of the app.
class AnnouncementsSetup {
  const AnnouncementsSetup({
    required this.functionsRegion,
    required this.sendFunction,
    required this.cancelFunction,
    required this.languages,
    required this.opens,
    this.destinations = const [],
  });

  /// Where the callables are deployed.
  final String functionsRegion;

  /// The callable that sends, tests and schedules an announcement.
  final String sendFunction;

  /// The callable that cancels a scheduled one.
  final String cancelFunction;

  /// The app languages an announcement can go to; the first is the
  /// form's start.
  final Set<String> languages;

  /// The screen tapping an announcement without a link opens, as the form
  /// names it: the form's first and default choice. The app also opens it
  /// for a link it does not know.
  final String opens;

  /// The other screens an announcement can open, after [opens]; the form
  /// adds a custom path last.
  final List<AnnouncementDestination> destinations;
}

/// Something an [AnnouncementDestination] opens, such as one exercise: its
/// [id] in the link, its [label] (and a [detail]) in the form.
class AnnouncementItem extends Equatable {
  const AnnouncementItem({required this.id, required this.label, this.detail});

  final String id;
  final String label;
  final String? detail;

  @override
  List<Object?> get props => [id, label, detail];
}

/// The items whose name matches [query] (all of them, or the first ones,
/// for an empty one), as the app's content holds them now.
typedef AnnouncementItemSearch =
    Future<Result<List<AnnouncementItem>>> Function(String query);

/// A screen of the app an announcement opens, as the form's choice
/// [label]: a fixed path, or the path of one item the admin searches for.
class AnnouncementDestination {
  /// The screen at [path].
  const AnnouncementDestination(this.label, String path)
    : _path = path,
      _itemPath = null,
      search = null,
      itemLabel = null;

  /// The screen of one item: [search] finds it, [path] makes its link from
  /// its id, and [itemLabel] names it in the form.
  const AnnouncementDestination.item(
    this.label, {
    required String this.itemLabel,
    required AnnouncementItemSearch this.search,
    required String Function(String id) path,
  }) : _path = null,
       _itemPath = path;

  final String label;

  /// What the item picker is called, such as "Exercise"; null for a fixed
  /// screen.
  final String? itemLabel;

  /// Finds the items; null for a fixed screen.
  final AnnouncementItemSearch? search;

  final String? _path;
  final String Function(String id)? _itemPath;

  bool get needsItem => search != null;

  /// The link to this screen, or to the item [itemId] of one that needs an
  /// item.
  String linkTo([String? itemId]) => switch ((_path, _itemPath, itemId)) {
    (final String path, _, _) => path,
    (_, final itemPath?, final String id) => itemPath(id),
    _ => throw ArgumentError.value(itemId, 'itemId', '$label needs an item'),
  };
}
