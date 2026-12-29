import 'dart:ffi';

import 'package:ffi/ffi.dart';

/// Hides the app's window on Windows. The real app does this in its window code (task 7.2b).
void hideAppWindow() {
  final user32 = DynamicLibrary.open('user32.dll');
  final findWindow = user32
      .lookupFunction<
        IntPtr Function(Pointer<Utf16>, Pointer<Utf16>),
        int Function(Pointer<Utf16>, Pointer<Utf16>)
      >('FindWindowW');
  final showWindow = user32
      .lookupFunction<Int32 Function(IntPtr, Int32), int Function(int, int)>(
        'ShowWindow',
      );
  using((arena) {
    final window = findWindow(
      'FLUTTER_RUNNER_WIN32_WINDOW'.toNativeUtf16(allocator: arena),
      'Family ToDo'.toNativeUtf16(allocator: arena),
    );
    const hide = 0; // SW_HIDE
    if (window != 0) showWindow(window, hide);
  });
}
