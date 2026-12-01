/// What the OS says about memory, to decide whether a model fits.
abstract interface class MemoryInfo {
  /// Bytes this app may still allocate, or null when the platform cannot say.
  Future<int?> availableMemoryBytes();
}
