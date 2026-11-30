import 'package:intl/intl.dart';

import '../announcements_setup.dart';
import '../domain/announcement.dart';
import 'announcement_opens.dart';

/// "Everyone", "Free", "Premium".
String audienceLabel(AnnouncementAudience audience) => switch (audience) {
  AnnouncementAudience.everyone => 'Everyone',
  AnnouncementAudience.free => 'Free',
  AnnouncementAudience.premium => 'Premium',
};

/// Who an audience is in a sentence: "every user", "free users", "Premium
/// users".
String audiencePhrase(AnnouncementAudience audience) => switch (audience) {
  AnnouncementAudience.everyone => 'every user',
  AnnouncementAudience.free => 'free users',
  AnnouncementAudience.premium => 'Premium users',
};

/// "on Wed, Nov 25 at 09:00 (GMT+3)", in the admin's own time.
String scheduleLabel(DateTime at) {
  final local = at.toLocal();
  return 'on ${DateFormat('EEE, MMM d').format(local)} at '
      '${DateFormat('HH:mm').format(local)} (${local.timeZoneName})';
}

/// Where [opens] leads, as the form and its confirmation name it: the
/// default screen, a destination, its item ("Exercise: Bench Press") or the
/// typed path.
String opensLabel(AnnouncementOpens opens, AnnouncementsSetup setup) =>
    switch (opens) {
      OpensDefault() => setup.opens,
      OpensDestination(:final destination, item: final item?) =>
        '${destination.itemLabel}: ${item.label}',
      OpensDestination(:final destination) => destination.label,
      OpensPath(:final link) => link,
    };

/// Where a recorded [link] leads, as the history names it: the default
/// screen without one, a fixed destination's label, else the path.
String linkLabel(String? link, AnnouncementsSetup setup) {
  if (link == null) return setup.opens;
  for (final destination in setup.destinations) {
    if (!destination.needsItem && destination.linkTo() == link) {
      return destination.label;
    }
  }
  return link;
}
