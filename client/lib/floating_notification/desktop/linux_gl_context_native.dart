import 'dart:ffi' as ffi;

@ffi.Native<ffi.Void Function()>(symbol: 'gdk_gl_context_clear_current')
external void clearCurrentGdkGlContext();

typedef _EglGetCurrentDisplayNative = ffi.Pointer<ffi.Void> Function();
typedef _EglGetCurrentDisplayDart = ffi.Pointer<ffi.Void> Function();
typedef _EglMakeCurrentNative = ffi.Uint32 Function(
  ffi.Pointer<ffi.Void>,
  ffi.Pointer<ffi.Void>,
  ffi.Pointer<ffi.Void>,
  ffi.Pointer<ffi.Void>,
);
typedef _EglMakeCurrentDart = int Function(
  ffi.Pointer<ffi.Void>,
  ffi.Pointer<ffi.Void>,
  ffi.Pointer<ffi.Void>,
  ffi.Pointer<ffi.Void>,
);

final _eglLibrary = ffi.DynamicLibrary.open('libEGL.so.1');
final _eglGetCurrentDisplay = _eglLibrary.lookupFunction<
    _EglGetCurrentDisplayNative,
    _EglGetCurrentDisplayDart>('eglGetCurrentDisplay');
final _eglMakeCurrent =
    _eglLibrary.lookupFunction<_EglMakeCurrentNative, _EglMakeCurrentDart>(
        'eglMakeCurrent');

void clearCurrentEglContext() {
  final display = _eglGetCurrentDisplay();
  if (display != ffi.nullptr &&
      _eglMakeCurrent(display, ffi.nullptr, ffi.nullptr, ffi.nullptr) == 0) {
    throw StateError(
        'Unable to release the current EGL context for the Linux floating window.');
  }
}
