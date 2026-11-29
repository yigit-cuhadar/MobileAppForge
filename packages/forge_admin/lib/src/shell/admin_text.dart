import 'package:forge_core/forge_core.dart';
import 'package:intl/intl.dart';

final _dateTime = DateFormat('yyyy-MM-dd HH:mm');

String dateTimeLabel(DateTime? value) =>
    value == null ? 'pending' : _dateTime.format(value.toLocal());

/// What the panel says about a failed load or save.
String adminFailureMessage(Failure failure) => switch (failure) {
  PermissionFailure() =>
    'You are not allowed to edit: this account has no current admin claim.',
  NetworkFailure() => 'No connection to Firebase. Try again.',
  NotFoundFailure() => 'This does not exist.',
  AuthFailure(:final code) => switch (code) {
    'invalid-credential' ||
    'wrong-password' ||
    'user-not-found' => 'Wrong email or password.',
    'too-many-requests' => 'Too many attempts. Try again later.',
    'invalid-email' => 'That email address is not valid.',
    _ => 'Sign-in failed: ${failure.message}',
  },
  _ => 'Something went wrong: ${failure.message}',
};
