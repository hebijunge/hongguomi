import 'package:flutter_test/flutter_test.dart';
import 'package:lvguo_mobile/core/player_session.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('save / load / clear playback session state', () async {
    await PlayerSessionState.save(
      seriesId: 's1',
      episodeIndex: 11,
      vid: 'v12',
      positionMs: 68000,
      title: '测试剧',
      cover: 'https://example.com/c.jpg',
    );
    final s = await PlayerSessionState.load();
    expect(s, isNotNull);
    expect(s!.seriesId, 's1');
    expect(s.episodeIndex, 11);
    expect(s.vid, 'v12');
    expect(s.positionMs, 68000);
    expect(s.title, '测试剧');
    expect(s.updatedAtMs, greaterThan(0));

    await PlayerSessionState.clear();
    expect(await PlayerSessionState.load(), isNull);
  });

  test('empty series id is ignored', () async {
    await PlayerSessionState.save(seriesId: '', episodeIndex: 0, vid: 'v', positionMs: 0);
    expect(await PlayerSessionState.load(), isNull);
  });
}
