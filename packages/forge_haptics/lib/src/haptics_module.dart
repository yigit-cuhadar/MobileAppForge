import 'package:forge_core/forge_core.dart';
import 'package:get_it/get_it.dart';

import 'haptic_player.dart';
import 'kit_haptic_player.dart';

/// Registers [HapticPlayer] as one [KitHapticPlayer].
class HapticsModule implements FeatureModule {
  const HapticsModule();

  @override
  void register(GetIt sl) =>
      sl.registerLazySingleton<HapticPlayer>(KitHapticPlayer.new);
}
