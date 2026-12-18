import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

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
