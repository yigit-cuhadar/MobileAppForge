import 'package:forge_core/forge_core.dart';

/// Where a model stands on this device.
sealed class ModelState extends Equatable {
  const ModelState();

  @override
  List<Object?> get props => const [];
}

final class NotInstalled extends ModelState {
  const NotInstalled();
}

final class Downloading extends ModelState {
  const Downloading(this.received, this.total);

  final int received;
  final int total;

  double get fraction => total == 0 ? 0 : received / total;

  @override
  List<Object?> get props => [received, total];
}

final class Paused extends ModelState {
  const Paused(this.received, this.total);

  final int received;
  final int total;

  double get fraction => total == 0 ? 0 : received / total;

  @override
  List<Object?> get props => [received, total];
}

/// Downloaded; the checksum is being checked.
final class Verifying extends ModelState {
  const Verifying();
}

final class Installed extends ModelState {
  const Installed(this.path, this.bytes, {this.projectorPath});

  final String path;

  /// Of all files.
  final int bytes;
  final String? projectorPath;

  @override
  List<Object?> get props => [path, bytes, projectorPath];
}

/// The last attempt failed; its files are gone. [ChecksumFailure] when a
/// file did not match its sha256.
final class Failed extends ModelState {
  const Failed(this.failure);

  final Failure failure;

  @override
  List<Object?> get props => [failure.runtimeType, failure.message];
}

final class ChecksumFailure extends Failure {
  const ChecksumFailure(super.message);
}

extension ModelStates on Map<String, ModelState> {
  /// An id the store does not list is not installed.
  ModelState of(String id) => this[id] ?? const NotInstalled();
}
