import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:forge_auth/forge_auth.dart';
import 'package:forge_core/forge_core.dart';
import 'package:forge_device/forge_device.dart';
import 'package:get_it/get_it.dart';
import 'package:path_provider/path_provider.dart';

import 'data/firestore_device_repository.dart';
import 'domain/device_repository.dart';
import 'domain/devices_usecases.dart';
import 'presentation/device_session.dart';

/// Records the user's devices in [devices], with their push tokens, for an
/// admin panel, and clears the push token before every sign-out. Not for
/// the admin panel itself. Needs `AuthModule`, registered before it,
/// [DeviceDetailsSource] (forge_device's `DeviceModule`) and
/// `MessagingModule`'s `PushTokenSource`. The app creates [DeviceSession]
/// once at start.
class DevicesModule implements FeatureModule {
  const DevicesModule({required this.devices, required this.paused});

  /// The path of user `uid`'s devices collection, such as
  /// `users/{uid}/devices`; each install is a document by its install id.
  final String Function(String uid) devices;

  /// True while an account is being deleted (forge_account's
  /// `DeletionUnderway`), asked for once [DeviceSession] is created. No
  /// device is recorded then: that would bring the user's data back, and on
  /// iOS a call to Firestore while the app ends it crashes the app.
  final ValueListenable<bool> Function() paused;

  @override
  void register(GetIt sl) {
    sl
      ..registerLazySingleton<DeviceRepository>(
        () => FirestoreDeviceRepository(
          FirebaseFirestore.instance,
          sl(),
          getApplicationSupportDirectory,
          sl(),
          devices: devices,
        ),
      )
      ..registerFactory(
        () => RecordDevice(sl(), DateTime.now, paused: () => paused().value),
      )
      ..registerFactory(() => WatchPushTokenChanges(sl()))
      ..registerFactory(() => ForgetPushToken(sl(), DateTime.now))
      // forge_auth's SignOut, swapped before the auth cubits resolve it,
      // so every sign-out first clears this install's push token.
      ..unregister<SignOut>()
      ..registerFactory<SignOut>(
        () => SignOutForgettingPushToken(sl(), sl(), sl()),
      )
      ..registerLazySingleton(
        () => DeviceSession(
          watchAuthUser: sl(),
          recordDevice: sl(),
          watchPushTokenChanges: sl(),
          getCurrentUser: sl(),
          paused: paused(),
        ),
        dispose: (session) => session.cancel(),
      );
  }
}
