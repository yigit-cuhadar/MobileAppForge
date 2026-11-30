import 'package:forge_core/forge_core.dart';

import '../announcements_setup.dart';

/// What the form's "Opens" fields hold: the app's default screen, one of
/// its destinations (with the item picked, for one that needs it) or a
/// typed path.
sealed class AnnouncementOpens extends Equatable {
  const AnnouncementOpens();

  /// The link the draft sends; null for the default screen, or a
  /// destination still without its item.
  String? get link;

  /// Why it cannot be sent yet; null when it can.
  String? get problem;
}

/// `AnnouncementsSetup.opens`: no link.
final class OpensDefault extends AnnouncementOpens {
  const OpensDefault();

  @override
  String? get link => null;

  @override
  String? get problem => null;

  @override
  List<Object?> get props => [];
}

/// One of `AnnouncementsSetup.destinations`, with its [item] once picked.
final class OpensDestination extends AnnouncementOpens {
  const OpensDestination(this.destination, {this.item});

  final AnnouncementDestination destination;
  final AnnouncementItem? item;

  @override
  String? get link => switch (item) {
    final item? => destination.linkTo(item.id),
    null when !destination.needsItem => destination.linkTo(),
    null => null,
  };

  @override
  String? get problem => destination.needsItem && item == null
      ? 'Pick the ${destination.itemLabel!.toLowerCase()}'
      : null;

  @override
  List<Object?> get props => [destination, item];
}

/// A path the admin types, sent trimmed.
final class OpensPath extends AnnouncementOpens {
  const OpensPath([this.path = '']);

  final String path;

  @override
  String get link => path.trim();

  @override
  String? get problem => isAppLink(link)
      ? null
      : 'A path in the app: one leading /, such as /programs';

  @override
  List<Object?> get props => [path];
}
