import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum InputMode { touch, pointer, remote, keyboardMouse }

/// Tracks the most recent input source so UI can adapt focus rings / hints.
class InputModeController extends ChangeNotifier {
  InputModeController._();

  static final InputModeController instance = InputModeController._();

  InputMode _mode = InputMode.touch;
  InputMode get mode => _mode;

  bool _keyboardAttached = false;

  void _set(InputMode next) {
    if (_mode == next) return;
    _mode = next;
    notifyListeners();
  }

  void reportPointer(PointerDeviceKind kind) {
    switch (kind) {
      case PointerDeviceKind.touch:
      case PointerDeviceKind.stylus:
      case PointerDeviceKind.invertedStylus:
        _set(InputMode.touch);
        break;
      case PointerDeviceKind.mouse:
      case PointerDeviceKind.trackpad:
        _set(InputMode.pointer);
        break;
      case PointerDeviceKind.unknown:
        break;
    }
  }

  void reportKeyEvent(KeyEvent event) {
    final key = event.logicalKey;
    final isRemoteKey = key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.select ||
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.gameButtonA ||
        key == LogicalKeyboardKey.goBack ||
        key == LogicalKeyboardKey.escape;
    _set(isRemoteKey ? InputMode.remote : InputMode.keyboardMouse);
  }

  void attachKeyboard() {
    if (_keyboardAttached) return;
    _keyboardAttached = true;
    HardwareKeyboard.instance.addHandler(_handleKey);
  }

  bool _handleKey(KeyEvent event) {
    reportKeyEvent(event);
    return false;
  }

  void detachKeyboard() {
    if (!_keyboardAttached) return;
    _keyboardAttached = false;
    HardwareKeyboard.instance.removeHandler(_handleKey);
  }
}
