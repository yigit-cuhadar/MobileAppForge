import 'package:flutter/widgets.dart';

/// A page whose unsaved changes a navigation could drop.
abstract interface class UnsavedPage {
  /// The page's path.
  String get location;

  bool get hasUnsavedChanges;

  /// Shows the page and asks whether to discard its changes; true when the
  /// user agreed, after which it has none.
  Future<bool> confirmDiscard();
}

/// The open pages with unsaved changes, so that a navigation which would
/// drop one asks first: the app's router asks [droppedBy] before it goes
/// somewhere. Pages join through [UnsavedChangesGuard], below an
/// [UnsavedChangesScope].
class UnsavedChanges {
  UnsavedChanges({required this.locationOf, required this.reveal});

  /// The path of the page around a context, read once as it joins.
  final String Function(BuildContext context) locationOf;

  /// Brings the page around a context on screen (its tab up, anything above
  /// it put away) before it asks, so the user sees what they are asked
  /// about.
  final Future<void> Function(BuildContext context) reveal;

  final _pages = <UnsavedPage>{};

  void add(UnsavedPage page) => _pages.add(page);

  void remove(UnsavedPage page) => _pages.remove(page);

  /// The first page with unsaved changes that going to [location] would drop.
  UnsavedPage? droppedBy(String location) => _pages
      .where((page) => page.hasUnsavedChanges && drops(location, page.location))
      .firstOrNull;

  /// Whether going to [target] drops the page at [page]. Each tab keeps its
  /// own stack under its first path segment; going into a tab replaces its
  /// stack with [target]'s pages, keeping those on the way to it.
  bool drops(String target, String page) {
    String tab(String path) =>
        '/${Uri.parse(path).pathSegments.firstOrNull ?? ''}';

    return tab(target) == tab(page) &&
        target != page &&
        !target.startsWith('$page/');
  }
}

/// Gives the [UnsavedChangesGuard]s below it their [UnsavedChanges].
class UnsavedChangesScope extends InheritedWidget {
  const UnsavedChangesScope({
    super.key,
    required this.unsavedChanges,
    required super.child,
  });

  final UnsavedChanges unsavedChanges;

  @override
  bool updateShouldNotify(UnsavedChangesScope oldWidget) =>
      unsavedChanges != oldWidget.unsavedChanges;
}

/// Registers its page with the [UnsavedChanges] above it while mounted. Its
/// back behaviour stays with the page's own `PopScope`.
class UnsavedChangesGuard extends StatefulWidget {
  const UnsavedChangesGuard({
    super.key,
    required this.hasChanges,
    required this.confirmDiscard,
    required this.child,
  });

  /// Read at each navigation.
  final bool Function() hasChanges;

  /// The page's own discard prompt; true to discard. The page asks on back
  /// through [ask], never directly.
  final Future<bool> Function() confirmDiscard;
  final Widget child;

  /// Asks with the prompt of the page around [context], or, while it is
  /// open (also for a navigation), waits for its answer: never two at once.
  static Future<bool> ask(BuildContext context) =>
      context.findAncestorStateOfType<_UnsavedChangesGuardState>()!._ask();

  @override
  State<UnsavedChangesGuard> createState() => _UnsavedChangesGuardState();
}

class _UnsavedChangesGuardState extends State<UnsavedChangesGuard>
    implements UnsavedPage {
  late final UnsavedChanges _registry = context
      .getInheritedWidgetOfExactType<UnsavedChangesScope>()!
      .unsavedChanges;
  String? _location;
  bool _discarded = false;

  /// The prompt on screen; asking meanwhile waits for its answer.
  Future<bool>? _asking;

  @override
  String get location => _location!;

  @override
  bool get hasUnsavedChanges => !_discarded && widget.hasChanges();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_location == null) {
      _location = _registry.locationOf(context);
      _registry.add(this);
    }
  }

  @override
  void dispose() {
    _registry.remove(this);
    super.dispose();
  }

  @override
  Future<bool> confirmDiscard() async {
    await _registry.reveal(context);
    if (!mounted) return true;
    return _ask();
  }

  Future<bool> _ask() => _asking ??= widget
      .confirmDiscard()
      .then((discard) => _discarded = discard)
      .whenComplete(() => _asking = null);

  @override
  Widget build(BuildContext context) => widget.child;
}
