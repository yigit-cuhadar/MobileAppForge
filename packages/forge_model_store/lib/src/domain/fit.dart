import 'model_entry.dart';

enum FitVerdict {
  /// Memory and disk suffice with room to spare.
  fits,

  /// Memory suffices by less than 15%: the model may run out of memory when
  /// other apps hold much.
  tight,

  /// The device has less memory than the model needs.
  tooLarge,

  /// The files do not fit the free disk.
  noSpace,

  /// The device's memory is unknown.
  unknown,
}

/// Whether [entry] suits a device with [availableMemoryBytes] for the model
/// and [freeDiskBytes] free; null is unknown. An unknown disk never blocks.
/// A model too large for the memory wins over one with no space, as only
/// the second can be fixed.
FitVerdict fitOf(
  ModelEntry entry, {
  required int? availableMemoryBytes,
  required int? freeDiskBytes,
}) {
  final memory = availableMemoryBytes;
  if (memory != null && memory < entry.minMemoryBytes) {
    return FitVerdict.tooLarge;
  }
  if (freeDiskBytes != null && freeDiskBytes < entry.totalBytes) {
    return FitVerdict.noSpace;
  }
  if (memory == null) return FitVerdict.unknown;
  if (memory < entry.minMemoryBytes * 1.15) return FitVerdict.tight;
  return FitVerdict.fits;
}
