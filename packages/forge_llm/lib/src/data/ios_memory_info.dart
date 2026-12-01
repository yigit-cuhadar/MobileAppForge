import 'dart:ffi';
import 'dart:io';

import '../domain/memory_info.dart';

/// `os_proc_available_memory`: the bytes this process may allocate before
/// iOS terminates it. Null on other platforms.
class PlatformMemoryInfo implements MemoryInfo {
  const PlatformMemoryInfo();

  @override
  Future<int?> availableMemoryBytes() async {
    if (!Platform.isIOS) return null;
    final available = DynamicLibrary.process()
        .lookupFunction<IntPtr Function(), int Function()>(
          'os_proc_available_memory',
        );
    return available();
  }
}
