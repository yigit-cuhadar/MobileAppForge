import 'dart:ffi';
import 'dart:io';

import '../domain/memory_info.dart';

/// `os_proc_available_memory`: the bytes this process may allocate before
/// iOS terminates it. Null on other platforms, and when iOS reports 0 (the
/// call is not supported for the process).
class PlatformMemoryInfo implements MemoryInfo {
  late final int Function() _available = DynamicLibrary.process()
      .lookupFunction<Size Function(), int Function()>(
        'os_proc_available_memory',
      );

  @override
  Future<int?> availableMemoryBytes() async {
    if (!Platform.isIOS) return null;
    final bytes = _available();
    return bytes == 0 ? null : bytes;
  }
}
