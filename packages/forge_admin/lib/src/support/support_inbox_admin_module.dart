import 'package:forge_core/forge_core.dart';
import 'package:forge_support/forge_support.dart';
import 'package:get_it/get_it.dart';

import 'support_inbox_setup.dart';

/// Registers the panel's Support inbox as [setup] says: forge_support's
/// `SupportInboxModule` over the users' feedback, with the menu's count of
/// New threads.
class SupportInboxAdminModule implements FeatureModule {
  const SupportInboxAdminModule(this.setup);

  final SupportInboxSetup setup;

  @override
  void register(GetIt sl) {
    sl.registerSingleton(setup);
    SupportInboxModule(
      feedback: setup.feedback,
      replyFunction: setup.replyFunction,
      functionsRegion: setup.functionsRegion,
    ).register(sl);
  }
}
