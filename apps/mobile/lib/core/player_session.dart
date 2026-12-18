import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

/// App-level playback session that owns [VideoPlayerController]s and preload
/// futures so page rebuilds / route transitions do not destroy playback state.
/// On detach the active controller is paused and controllers are kept warm for
/// [idleReleaseDelay] before being released.
class PlayerSession extends ChangeNotifier {
  PlayerSession._();

  static final PlayerSession instance = PlayerSession._();
  static const Duration idleReleaseDelay = Duration(minutes: 5);

  final Map<int, VideoPlayerController> controllers = {};
  final Map<int, Future<void>> preparingFutures = {};
  String? seriesId;
  List<Map<String, dynamic>> episodes = [];
  int currentIndex = 0;
  bool _attached = false;
  Timer? _idleTimer;

  bool get isAttached => _attached;

  void bindSeries(String id) {
    if (seriesId != null && seriesId != id) {
      _disposeControllers();
      episodes = [];
      currentIndex = 0;
    }
    seriesId = id;
    _cancelIdleTimer();
  }

  void attach() {
    _attached = true;
    _cancelIdleTimer();
  }

  void updateEpisodes(List<Map<String, dynamic>> list) {
    episodes = list.map((e) => Map<String, dynamic>.from(e)).toList(growable: false);
  }

  void setCurrent(int index) {
    if (currentIndex == index) return;
    currentIndex = index;
  }

  /// Keep controllers warm after the player page leaves, pausing playback and
  /// releasing them after [idleReleaseDelay] if nobody re-attaches.
  void detach({int? currentIndex, String? seriesId}) {
    _attached = false;
    if (currentIndex != null) this.currentIndex = currentIndex;
    if (seriesId != null) this.seriesId = seriesId;
    final active = controllers[this.currentIndex];
    if (active != null && active.value.isInitialized && active.value.isPlaying) {
      unawaited(active.pause());
    }
    _cancelIdleTimer();
    _idleTimer = Timer(idleReleaseDelay, () {
      if (!_attached) {
        preparingFutures.clear();
        _disposeControllers();
        notifyListeners();
      }
    });
  }

  void _cancelIdleTimer() {
    _idleTimer?.cancel();
    _idleTimer = null;
  }

  void _disposeControllers() {
    for (final c in controllers.values) {
      try {
        unawaited(c.dispose());
      } catch (_) {}
    }
    controllers.clear();
  }

  Future<void> disposeAll() async {
    _attached = false;
    _cancelIdleTimer();
    preparingFutures.clear();
    _disposeControllers();
    notifyListeners();
  }
}

/// Lightweight persisted snapshot of the last playback session (survives
/// process death; can be used to restore / resume on cold start).
class PlayerSessionState {
  static const _key = 'lvguo_player_session';

  final String seriesId;
  final int episodeIndex;
  final String vid;
  final int positionMs;
  final String title;
  final String cover;
  final int updatedAtMs;

  const PlayerSessionState({
    required this.seriesId,
    required this.episodeIndex,
    required this.vid,
    required this.positionMs,
    this.title = '',
    this.cover = '',
    required this.updatedAtMs,
  });

  Map<String, dynamic> toJson() => {
        'seriesId': seriesId,
        'episodeIndex': episodeIndex,
        'vid': vid,
        'positionMs': positionMs,
        'title': title,
        'cover': cover,
        'updatedAtMs': updatedAtMs,
      };

  static PlayerSessionState? fromJson(Map<String, dynamic> j) {
    final seriesId = (j['seriesId'] ?? '').toString();
    if (seriesId.isEmpty) return null;
    return PlayerSessionState(
      seriesId: seriesId,
      episodeIndex: (j['episodeIndex'] is num) ? (j['episodeIndex'] as num).toInt() : 0,
      vid: (j['vid'] ?? '').toString(),
      positionMs: (j['positionMs'] is num) ? (j['positionMs'] as num).toInt() : 0,
      title: (j['title'] ?? '').toString(),
      cover: (j['cover'] ?? '').toString(),
      updatedAtMs: (j['updatedAtMs'] is num) ? (j['updatedAtMs'] as num).toInt() : 0,
    );
  }

  static Future<PlayerSessionState?> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {}
    return null;
  }

  static Future<void> save({
    required String seriesId,
    required int episodeIndex,
    required String vid,
    required int positionMs,
    String title = '',
    String cover = '',
  }) async {
    if (seriesId.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final state = PlayerSessionState(
        seriesId: seriesId,
        episodeIndex: episodeIndex,
        vid: vid,
        positionMs: positionMs,
        title: title,
        cover: cover,
        updatedAtMs: DateTime.now().millisecondsSinceEpoch,
      );
      await prefs.setString(_key, jsonEncode(state.toJson()));
    } catch (_) {}
  }

  static Future<void> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_key);
    } catch (_) {}
  }
}
