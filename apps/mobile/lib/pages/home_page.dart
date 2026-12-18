import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import '../core/adaptive/perf_tier.dart';
import '../core/app_state.dart';
import '../core/format.dart';
import '../core/lvguo_core.dart';
import '../core/theme.dart';
import '../widgets/glass.dart';
import 'player_page.dart';
import 'search_page.dart';

class HomePage extends StatefulWidget {
  final ValueChanged<int>? onSwitchTab;
  const HomePage({super.key, this.onSwitchTab});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final ScrollController _scroll = ScrollController();
  final PageController _heroCtrl = PageController(viewportFraction: 0.92);

  List<Map<String, dynamic>> _continueItems = [];
  List<Map<String, dynamic>> _heroItems = [];
  List<Map<String, dynamic>> _feedItems = [];
  final Set<String> _seenIds = {};

  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  int _offset = 0;
  String _session = '';
  String _cell = '';
  int _heroPage = 0;
  String? _error;
  int _lastHistSeq = -1;

  /// home.channels 返回的频道（16 推荐 / 可选 36 漫剧 / 39 真人剧），无 36/39 时隐藏 Tab
  List<({String id, String label})> _channels = [];
  String _channelId = '16';

  List<({String id, String label})> _parseChannels(dynamic raw) {
    if (raw is! List) return [];
    final out = <({String id, String label})>[];
    final seen = <String>{};
    for (final e in raw) {
      if (e is! Map) continue;
      final id = (e['id'] ?? '').toString().trim();
      if (id.isEmpty || !seen.add(id)) continue;
      final label = (e['label'] ?? e['name'] ?? '').toString().trim();
      out.add((id: id, label: label.isEmpty ? id : label));
    }
    return out;
  }

  bool get _showChannelTabs => _channels.any((c) => c.id == '36' || c.id == '39');

  String get _activeChannelLabel {
    for (final c in _channels) {
      if (c.id == _channelId) return c.label;
    }
    return '推荐';
  }

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    AppState.instance.addListener(_onState);
    _hydrateFromCache();
    _load(refresh: false);
  }

  void _hydrateFromCache() {
    final home = LvguoCore.instance.peekCache('home', {});
    final hotRank = LvguoCore.instance.peekCache('rank', {
      'board': 'ranklist_hot_sc',
      'offset': 0,
      'session': '',
    });
    final histRaw = LvguoCore.instance.peekCache('history.list', {'limit': 60});
    if (home == null && hotRank == null) return;
    final homeMap = home is Map ? Map<String, dynamic>.from(home) : <String, dynamic>{};
    final rankMap = hotRank is Map ? Map<String, dynamic>.from(hotRank) : <String, dynamic>{};
    final hist = (histRaw is Map && histRaw['items'] is List)
        ? (histRaw['items'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
        : <Map<String, dynamic>>[];

    final forYouItems = _parseList(homeMap['forYou'] ?? homeMap['foryou'] ?? homeMap['feed'] ?? homeMap['items']);
    final hotItems = _parseList(rankMap['items']);
    final continueFromHome = _parseList(homeMap['continueWatching'] ?? homeMap['continue']);
    final seen = <String>{};
    final merged = <Map<String, dynamic>>[];
    for (final it in [...forYouItems, ...hotItems]) {
      final id = pickId(it);
      if (id.isNotEmpty && seen.add(id)) merged.add(it);
    }
    if (merged.isEmpty) return;
    final parsedChannels = _parseChannels(homeMap['channels']);
    if (parsedChannels.isNotEmpty) {
      _channels = parsedChannels;
      if (!_channels.any((c) => c.id == _channelId)) _channelId = _channels.first.id;
    }
    _continueItems = _filterUnfinished(hist.isNotEmpty ? hist : continueFromHome);
    _heroItems = hotItems.take(5).toList();
    _seenIds
      ..clear()
      ..addAll(seen);
    _feedItems = merged;
    _offset = pickNextOffset(rankMap, hotItems.length);
    _session = (rankMap['session'] ?? '').toString();
    _hasMore = pickHasMore(rankMap) || hotItems.isNotEmpty;
    _loading = false;
  }

  @override
  void dispose() {
    _scroll.dispose();
    _heroCtrl.dispose();
    AppState.instance.removeListener(_onState);
    super.dispose();
  }

  void _onScroll() {
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 380) {
      if (!_loading && !_loadingMore && _hasMore) {
        _loadMore();
      }
    }
  }

  void _onState() {
    final seq = AppState.instance.historySeq + AppState.instance.authSeq;
    if (seq != _lastHistSeq) {
      _lastHistSeq = seq;
      _refreshHistoryOnly();
    }
  }

  final Set<String> _preloadedContinueIds = {};

  /// 过滤掉已经看完的剧（已看集数 >= 总集数 或 标记为已完成）
  List<Map<String, dynamic>> _filterUnfinished(List<Map<String, dynamic>> list) {
    return list.where((it) {
      if (it['finished'] == true || it['isFinished'] == true || it['completed'] == true) {
        return false;
      }
      final ep = int.tryParse('${it['episodeIndex'] ?? it['lastEpisode'] ?? it['index'] ?? 0}') ?? 0;
      final total = int.tryParse(
            '${it['episodeCount'] ?? it['totalEpisodes'] ?? it['total'] ?? it['serialCount'] ?? 0}',
          ) ??
          0;
      if (total > 0 && ep >= total) return false;
      return true;
    }).toList();
  }

  /// 后台独立通道静默预载「继续观看」前 3 部剧的详情 + 季信息 + 当前续播集播放地址，做到点击即播且绝不阻塞前台
  Future<void> _preloadContinueItems(List<Map<String, dynamic>> items) async {
    final targets = items.take(3).toList();
    final q = AppState.instance.preferredQuality;
    for (final it in targets) {
      if (!mounted) return;
      final sid = pickId(it);
      if (sid.isEmpty || !_preloadedContinueIds.add(sid)) continue;
      try {
        final raw = await LvguoCore.instance.call('detail', {'id': sid, 'lite': false}, false, true);
        LvguoCore.instance.call('seasons', {'id': sid, 'quick': true}, false, true).catchError((_) => null);
        Map<String, dynamic> detail = {};
        if (raw is Map) {
          final m = Map<String, dynamic>.from(raw);
          detail = (m['detail'] is Map) ? Map<String, dynamic>.from(m['detail'] as Map) : m;
        }
        final eps = (detail['episodes'] is List)
            ? (detail['episodes'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
            : <Map<String, dynamic>>[];
        if (eps.isEmpty) continue;
        final epNum = int.tryParse('${it['episodeIndex'] ?? it['lastEpisode'] ?? it['index'] ?? 1}') ?? 1;
        final epIdx = (epNum > 0 ? epNum - 1 : 0).clamp(0, eps.length - 1);
        final epMap = eps[epIdx];
        final vid = (epMap['vid'] ?? epMap['videoId'] ?? epMap['itemId'] ?? epMap['id'] ?? '').toString().trim();
        if (vid.isNotEmpty) {
          await LvguoCore.instance.call(
            'play',
            {'vid': vid, 'q': q, 'fresh': false, 'prefetch': false},
            false,
            true,
          ).catchError((_) => null);
        }
      } catch (_) {}
      await Future.delayed(const Duration(milliseconds: 120));
    }
  }

  Future<void> _refreshHistoryOnly() async {
    try {
      final hist = await LvguoCore.instance.historyList(limit: 60, noCache: false);
      final filtered = _filterUnfinished(hist);
      if (mounted) {
        setState(() => _continueItems = filtered);
        _preloadContinueItems(filtered);
      }
    } catch (_) {}
  }

  List<Map<String, dynamic>> _parseList(dynamic raw) {
    if (raw is List) {
      return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    }
    if (raw is Map && raw['items'] is List) {
      return (raw['items'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    }
    return [];
  }

  Future<void> _load({bool refresh = false}) async {
    if (!refresh && _feedItems.isEmpty) setState(() => _loading = true);
    try {
      final results = await Future.wait([
        LvguoCore.instance.home(noCache: refresh).catchError((_) => <String, dynamic>{}),
        LvguoCore.instance.rank(board: 'ranklist_hot_sc', offset: 0, noCache: refresh).catchError((_) => <String, dynamic>{}),
        LvguoCore.instance.historyList(limit: 60, noCache: refresh).catchError((_) => <Map<String, dynamic>>[]),
      ]);
      final home = results[0] as Map<String, dynamic>;
      final hotRank = results[1] as Map<String, dynamic>;
      final hist = results[2] as List<Map<String, dynamic>>;

      final forYouItems = _parseList(home['forYou'] ?? home['foryou'] ?? home['feed'] ?? home['items']);
      final hotItems = _parseList(hotRank['items']);
      final continueFromHome = _parseList(home['continueWatching'] ?? home['continue']);

      final parsedChannels = _parseChannels(home['channels']);
      if (parsedChannels.isNotEmpty) {
        _channels = parsedChannels;
        if (!_channels.any((c) => c.id == _channelId)) _channelId = _channels.first.id;
      }

      // 非默认频道（36 漫剧 / 39 真人剧）：按频道拉取 foryou，替换主列表并隐藏热榜横幅
      dynamic channelResult;
      if (_channelId != '16') {
        try {
          channelResult = await LvguoCore.instance.foryou(
            channel: _channelId,
            offset: 0,
            noCache: refresh,
          );
        } catch (_) {
          channelResult = null;
        }
      }

      List<Map<String, dynamic>> channelItems = [];
      if (channelResult is Map) {
        final page = channelResult['page'];
        final rawList = (channelResult['items'] is List)
            ? channelResult['items']
            : (page is Map && page['items'] is List ? page['items'] : null);
        if (rawList is List) {
          channelItems = rawList.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        }
      }

      final hero = _channelId == '16' ? hotItems.take(5).toList() : <Map<String, dynamic>>[];
      final seen = <String>{};
      final merged = <Map<String, dynamic>>[];
      final source = _channelId == '16' ? [...forYouItems, ...hotItems] : channelItems;
      for (final it in source) {
        final id = pickId(it);
        if (id.isNotEmpty && seen.add(id)) {
          merged.add(it);
        }
      }

      if (!mounted) return;
      final filteredContinue = _filterUnfinished(hist.isNotEmpty ? hist : continueFromHome);
      final channelPage = (channelResult is Map && channelResult['page'] is Map)
          ? Map<String, dynamic>.from(channelResult['page'] as Map)
          : <String, dynamic>{};
      final channelMeta = <String, dynamic>{
        ...channelPage,
        if (channelResult is Map && channelResult['session'] != null) 'session': channelResult['session'],
        if (channelResult is Map && channelResult['cell'] != null) 'cell': channelResult['cell'],
      };
      if (channelResult is Map && channelResult['session'] == null && channelResult['page'] is Map) {
        final p = Map<String, dynamic>.from(channelResult['page'] as Map);
        if (p['session'] != null) channelMeta['session'] = p['session'];
      }
      setState(() {
        if (_channelId == '16') {
          _continueItems = filteredContinue;
        }
        _heroItems = hero;
        _seenIds
          ..clear()
          ..addAll(seen);
        _feedItems = merged;
        if (_channelId == '16') {
          _offset = pickNextOffset(hotRank, hotItems.length);
          _session = (hotRank['session'] ?? '').toString();
          _cell = '';
          _hasMore = (pickHasMore(hotRank) || hotItems.isNotEmpty);
        } else {
          _offset = pickNextOffset(channelMeta, merged.length);
          _session = (channelMeta['session'] ?? '').toString();
          _cell = (channelMeta['cell'] ?? '').toString();
          _hasMore = pickHasMore(channelMeta) && merged.isNotEmpty;
        }
        _loading = false;
        _error = null;
      });
      if (_channelId == '16') {
        _preloadContinueItems(filteredContinue);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    try {
      if (_channelId != '16') {
        final res = await LvguoCore.instance.foryou(
          channel: _channelId,
          offset: _offset,
          cell: _cell,
          session: _session,
        );
        final page = res['page'];
        final rawList = (res['items'] is List) ? res['items'] : (page is Map ? page['items'] : null);
        final list = (rawList is List)
            ? rawList.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
            : <Map<String, dynamic>>[];
        final meta = <String, dynamic>{
          if (page is Map) ...Map<String, dynamic>.from(page),
          if (res['session'] != null) 'session': res['session'],
          if (res['cell'] != null) 'cell': res['cell'],
        };
        final added = <Map<String, dynamic>>[];
        for (final it in list) {
          final id = pickId(it);
          if (id.isNotEmpty && _seenIds.add(id)) added.add(it);
        }
        if (!mounted) return;
        setState(() {
          _feedItems.addAll(added);
          _offset = pickNextOffset(meta, _offset + list.length);
          _session = (meta['session'] ?? _session).toString();
          _cell = (meta['cell'] ?? _cell).toString();
          _hasMore = pickHasMore(meta) && added.isNotEmpty;
          _loadingMore = false;
        });
        return;
      }
      final res = await LvguoCore.instance.rank(
        board: 'ranklist_hot_sc',
        offset: _offset,
        session: _session,
      );
      final list = _parseList(res['items']);
      final added = <Map<String, dynamic>>[];
      for (final it in list) {
        final id = pickId(it);
        if (id.isNotEmpty && _seenIds.add(id)) {
          added.add(it);
        }
      }
      if (!mounted) return;
      setState(() {
        _feedItems.addAll(added);
        _offset = pickNextOffset(res, _offset + list.length);
        _session = (res['session'] ?? _session).toString();
        _hasMore = pickHasMore(res) && list.isNotEmpty;
        _loadingMore = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _selectChannel(String id) {
    if (id == _channelId) return;
    setState(() {
      _channelId = id;
      _feedItems = [];
      _heroItems = [];
      _offset = 0;
      _session = '';
      _cell = '';
      _hasMore = true;
      _loading = true;
      _error = null;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _load(refresh: false);
  }

  void _openPlay(Map<String, dynamic> it) {
    final id = pickId(it);
    if (id.isEmpty) return;
    final ep = int.tryParse((it['episodeIndex'] ?? it['index'] ?? '1').toString()) ?? 1;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PlayerPage(
          seriesId: id,
          initialEpisodeIndex: ep > 0 ? ep - 1 : 0,
          titleHint: pickTitle(it),
          preview: it,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = LvguoColors.of(context);
    final window = LvguoAdaptive.windowOf(context);
    final compact = window.isCompact;
    final isShort = window.isShort;
    final pad = LvguoAdaptive.pagePad(window);
    final topPad = MediaQuery.paddingOf(context).top;
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    final bottomInset = compact ? (96.0 + safeBottom) : (24.0 + safeBottom);
    final fabBottom = compact ? (102.0 + safeBottom) : (26.0 + safeBottom);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: LiquidBackground(
        child: Stack(
          children: [
            _loading
                ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                : _error != null && _feedItems.isEmpty
                    ? EmptyState(
                        icon: Icons.wifi_off_rounded,
                        title: '加载失败',
                        subtitle: _error,
                        actionText: '重试',
                        onAction: () => _load(refresh: true),
                      )
                    : RefreshIndicator(
                        edgeOffset: topPad + 56,
                        onRefresh: () => _load(refresh: true),
                        child: CustomScrollView(
                          controller: _scroll,
                          physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                          slivers: [
                            SliverToBoxAdapter(child: SizedBox(height: topPad + 56)),

                            // home.channels 暴露 36 漫剧 / 39 真人剧时展示频道切换 Tab；无则隐藏
                            if (_showChannelTabs)
                              SliverToBoxAdapter(
                                child: SizedBox(
                                  height: 42,
                                  child: ListView.separated(
                                    scrollDirection: Axis.horizontal,
                                    padding: EdgeInsets.fromLTRB(pad, 2, pad, 8),
                                    itemCount: _channels.length,
                                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                                    itemBuilder: (_, i) {
                                      final ch = _channels[i];
                                      final on = ch.id == _channelId;
                                      return GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onTap: () => _selectChannel(ch.id),
                                        child: AnimatedContainer(
                                          duration: LvguoAdaptive.motion(context, 180),
                                          curve: Curves.easeOutCubic,
                                          padding: const EdgeInsets.symmetric(horizontal: 14),
                                          alignment: Alignment.center,
                                          decoration: BoxDecoration(
                                            color: on
                                                ? c.accent
                                                : (c.isDark
                                                    ? Colors.white.withValues(alpha: 0.12)
                                                    : Colors.white.withValues(alpha: 0.82)),
                                            borderRadius: BorderRadius.circular(16),
                                            border: on
                                                ? null
                                                : Border.all(
                                                    color: c.isDark
                                                        ? Colors.white.withValues(alpha: 0.12)
                                                        : Colors.black.withValues(alpha: 0.05),
                                                    width: 0.6,
                                                  ),
                                          ),
                                          child: Text(
                                            ch.label,
                                            style: TextStyle(
                                              color: on ? c.accentInk : c.t1.withValues(alpha: 0.88),
                                              fontSize: 13,
                                              fontWeight: on ? FontWeight.w700 : FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ),

                            // 电影感全幅精选大卡（short 高度隐藏；非默认频道不展示热榜横幅）
                            if (_heroItems.isNotEmpty && !isShort && _channelId == '16')
                              SliverToBoxAdapter(
                                child: Column(
                                  children: [
                                    SizedBox(
                                      height: compact ? 200 : (window.isExpandedOrMore ? 248 : 232),
                                      child: PageView.builder(
                                        controller: _heroCtrl,
                                        itemCount: _heroItems.length,
                                        onPageChanged: (i) => setState(() => _heroPage = i),
                                        itemBuilder: (_, i) => Padding(
                                          padding: const EdgeInsets.symmetric(horizontal: 5),
                                          child: _heroSpotlightCard(c, _heroItems[i], i),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: List.generate(_heroItems.length, (i) {
                                        final on = i == _heroPage;
                                        return AnimatedContainer(
                                          duration: const Duration(milliseconds: 220),
                                          margin: const EdgeInsets.symmetric(horizontal: 3),
                                          width: on ? 16 : 5,
                                          height: 4.5,
                                          decoration: BoxDecoration(
                                            color: on ? c.accent : c.t3.withValues(alpha: 0.30),
                                            borderRadius: BorderRadius.circular(3),
                                          ),
                                        );
                                      }),
                                    ),
                                    const SizedBox(height: 14),
                                  ],
                                ),
                              ),

                            // 继续观看横向快进轨道（最多展示 6 部最近观看，一键续播）
                            if (_continueItems.isNotEmpty)
                              SliverToBoxAdapter(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Padding(
                                      padding: EdgeInsets.fromLTRB(pad + 2, 0, pad + 2, 8),
                                      child: Text(
                                        '继续观看',
                                        style: TextStyle(
                                          color: c.t1,
                                          fontSize: 15.5,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: -0.2,
                                        ),
                                      ),
                                    ),
                                    SizedBox(
                                      height: 186,
                                      child: ListView.separated(
                                        scrollDirection: Axis.horizontal,
                                        padding: EdgeInsets.symmetric(horizontal: pad),
                                        itemCount: _continueItems.length.clamp(0, 8),
                                        separatorBuilder: (_, __) => const SizedBox(width: 10),
                                        itemBuilder: (_, i) => _continueWatchCard(c, _continueItems[i]),
                                      ),
                                    ),
                                    const SizedBox(height: 18),
                                  ],
                                ),
                              ),

                            // 热播剧场标题栏
                            SliverToBoxAdapter(
                              child: Padding(
                                padding: EdgeInsets.fromLTRB(pad + 2, 0, pad + 2, 10),
                                child: Row(
                                  children: [
                                    Text(
                                      _channelId == '16' ? '热播剧场' : _activeChannelLabel,
                                      style: TextStyle(
                                        color: c.t1,
                                        fontSize: 16.5,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -0.25,
                                      ),
                                    ),
                                    const Spacer(),
                                    GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () => widget.onSwitchTab?.call(2),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: c.fill2,
                                          borderRadius: BorderRadius.circular(12),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text('榜单', style: TextStyle(color: c.t2, fontSize: 11.5, fontWeight: FontWeight.w600)),
                                            const SizedBox(width: 1),
                                            Icon(CupertinoIcons.chevron_right, size: 11, color: c.t3),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () => widget.onSwitchTab?.call(3),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: c.fill2,
                                          borderRadius: BorderRadius.circular(12),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text('分类', style: TextStyle(color: c.t2, fontSize: 11.5, fontWeight: FontWeight.w600)),
                                            const SizedBox(width: 1),
                                            Icon(CupertinoIcons.chevron_right, size: 11, color: c.t3),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),

                            // 自适应海报流 + 下滑自动加载更多（列数由可用宽度计算）
                            SliverPadding(
                              padding: EdgeInsets.fromLTRB(pad, 0, pad, 12),
                              sliver: SliverGrid(
                                gridDelegate: LvguoAdaptive.posterGridDelegate(window),
                                delegate: SliverChildBuilderDelegate(
                                  (ctx, i) => PosterCard(
                                    item: _feedItems[i],
                                    rankIndex: i < 3 ? i : null,
                                    onTap: () => _openPlay(_feedItems[i]),
                                  ),
                                  childCount: _feedItems.length,
                                ),
                              ),
                            ),

                            // 底部自动加载更多状态
                            SliverToBoxAdapter(
                              child: Padding(
                                padding: EdgeInsets.only(top: 6, bottom: bottomInset),
                                child: Center(
                                  child: _loadingMore
                                      ? SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(strokeWidth: 2, color: c.accent),
                                        )
                                      : !_hasMore && _feedItems.isNotEmpty
                                          ? Text('已经到底了', style: TextStyle(color: c.t3, fontSize: 11))
                                          : const SizedBox(height: 12),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

            // 极简旗舰顶栏：左侧品牌 Logo + 红果迷标题，右侧液态玻璃圆形搜索图标（去掉厚重固定搜索框）
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: TopProgressiveHeader(
                fadeTail: 32,
                maxSigma: 22,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(pad + 2, 8, pad + 2, 8),
                  child: Row(
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(9),
                          boxShadow: [
                            BoxShadow(
                              color: c.accent.withValues(alpha: 0.22),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(9),
                          child: Image.asset('assets/images/logo.png', width: 28, height: 28),
                        ),
                      ),
                      const SizedBox(width: 9),
                      Text(
                        '红果迷',
                        style: TextStyle(
                          color: c.t1,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                        ),
                      ),
                      const Spacer(),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const SearchPage()),
                        ),
                        child: LiquidGlass(
                          borderRadius: BorderRadius.circular(18),
                          child: SizedBox(
                            width: 36,
                            height: 36,
                            child: Icon(CupertinoIcons.search, size: 18, color: c.t1),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            ScrollToTopButton(
              controller: _scroll,
              bottom: fabBottom,
            ),
          ],
        ),
      ),
    );
  }

  Widget _heroSpotlightCard(LvguoColors c, Map<String, dynamic> it, int rank) {
    final lowTier = LvguoAdaptive.perfTierOf(context) == PerfTier.low;
    final cover = pickCover(it);
    final title = pickTitle(it);
    final ep = pickEpisodeCount(it);
    final intro = (it['intro'] ?? it['abstract'] ?? it['description'] ?? '').toString().trim();
    final tags = it['tags'] is List ? (it['tags'] as List).take(2).join(' · ') : '';
    final sub = tags.isNotEmpty ? tags : (intro.isNotEmpty ? intro : '正在热播中，点击立即开播');

    return GestureDetector(
      onTap: () => _openPlay(it),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: c.isDark ? 0.42 : 0.16),
              blurRadius: 20,
              spreadRadius: -4,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (cover.isNotEmpty)
                CachedNetworkImage(
                  imageUrl: cover,
                  memCacheWidth: lowTier ? 640 : null,
                  fit: BoxFit.cover,
                  alignment: const Alignment(0, -0.25),
                )
              else
                Container(color: c.fill),
              // 电影感自底向上暗角渐变：上半保留海报清透质感，下半确保白字高对比
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.14),
                      Colors.black.withValues(alpha: 0.18),
                      Colors.black.withValues(alpha: 0.62),
                      Colors.black.withValues(alpha: 0.88),
                    ],
                    stops: const [0.0, 0.36, 0.72, 1.0],
                  ),
                ),
              ),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.24),
                      width: 0.8,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(colors: [Color(0xFFFF7A3D), Color(0xFFE63E6D)]),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '今日热播 TOP${rank + 1}',
                            style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800),
                          ),
                        ),
                        if (ep > 0) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.42),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: Colors.white.withValues(alpha: 0.18), width: 0.6),
                            ),
                            child: Text(
                              '全$ep集',
                              style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const Spacer(),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.2,
                                  shadows: [Shadow(color: Colors.black54, blurRadius: 8)],
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                sub,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.80),
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                          decoration: BoxDecoration(
                            color: c.accent,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(CupertinoIcons.play_fill, size: 12, color: c.accentInk),
                              const SizedBox(width: 4),
                              Text(
                                '立即播放',
                                style: TextStyle(color: c.accentInk, fontSize: 12, fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _continueWatchCard(LvguoColors c, Map<String, dynamic> it) {
    final lowTier = LvguoAdaptive.perfTierOf(context) == PerfTier.low;
    final cover = pickCover(it);
    final title = pickTitle(it);
    final ep = int.tryParse((it['episodeIndex'] ?? it['lastEpisode'] ?? it['index'] ?? '1').toString()) ?? 1;
    final total = pickEpisodeCount(it);
    final ratio = total > 0 ? (ep / total).clamp(0.08, 1.0) : 0.35;
    final progText = total > 0 ? '第$ep/$total集' : '看到第$ep集';

    return GestureDetector(
      onTap: () => _openPlay(it),
      child: SizedBox(
        width: 106,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 142,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: c.isDark ? 0.36 : 0.12),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Container(color: c.fill),
                    if (cover.isNotEmpty)
                      CachedNetworkImage(
                        imageUrl: cover,
                        memCacheWidth: lowTier ? 180 : null,
                        fit: BoxFit.cover,
                      )
                    else
                      Center(child: Icon(CupertinoIcons.film, size: 22, color: c.t3)),
                    // 底部暗角渐变 + 续播徽标 + 进度条
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: 54,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.transparent,
                              Colors.black.withValues(alpha: 0.78),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 6,
                      bottom: 10,
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: c.accent,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.25),
                              blurRadius: 4,
                            ),
                          ],
                        ),
                        child: Icon(CupertinoIcons.play_fill, size: 11, color: c.accentInk),
                      ),
                    ),
                    Positioned(
                      left: 7,
                      right: 34,
                      bottom: 12,
                      child: Text(
                        progText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Container(
                        height: 3,
                        color: Colors.white.withValues(alpha: 0.22),
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor: ratio,
                          child: Container(color: c.accent),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: c.t1,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 1),
            Text(
              '继续观看',
              style: TextStyle(color: c.t3, fontSize: 10.5),
            ),
          ],
        ),
      ),
    );
  }
}
