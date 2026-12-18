import 'dart:async';

import 'lvguo_core.dart';
import 'native_bridge.dart';

/// Enforces the persisted `wifiOnly` download setting using native network
/// events: pauses all tasks when leaving Wi-Fi (only once), resumes them when
/// Wi-Fi returns. User-paused tasks may be resumed as well; acceptable default.
class DownloadPolicy {
  DownloadPolicy._();

  static final DownloadPolicy instance = DownloadPolicy._();

  StreamSubscription<Map<String, dynamic>>? _sub;
  bool _started = false;
  bool _pausedByNetwork = false;

  void start() {
    if (_started) return;
    _started = true;
    _sub = NativeBridge.playerEvents.listen(_onEvent, onError: (_) {});
  }

  Future<void> _onEvent(Map<String, dynamic> ev) async {
    if ((ev['type'] ?? '').toString() != 'network') return;
    final wifi = ev['wifi'] == true;
    try {
      final settings = await LvguoCore.instance.downloadSettingsGet();
      if (settings['wifiOnly'] != true) return;
      if (!wifi && !_pausedByNetwork) {
        _pausedByNetwork = true;
        await LvguoCore.instance.downloadAction('', 'pause_all');
      } else if (wifi && _pausedByNetwork) {
        _pausedByNetwork = false;
        await LvguoCore.instance.downloadAction('', 'resume_all');
      }
    } catch (_) {}
  }

  void dispose() {
    _sub?.cancel();
    _started = false;
  }
}
