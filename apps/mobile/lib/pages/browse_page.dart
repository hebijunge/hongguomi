import 'package:flutter/material.dart';
import '../core/format.dart';
import '../core/lvguo_core.dart';
import '../core/theme.dart';
import '../widgets/glass.dart';
import 'player_page.dart';

class BrowsePage extends StatefulWidget {
  const BrowsePage({super.key});

  @override
  State<BrowsePage> createState() => _BrowsePageState();
}

class _BrowsePageState extends State<BrowsePage> {
  String _typeId = 'all';
  String _boardId = '';
  List<Map<String, dynamic>> _groups = [];
  final Map<String, String> _selected = {};
  final List<Map<String, dynamic>> _items = [];

  bool _loadingOpts = true;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  int _offset = 0;
  String _session = '';
  int _reqSeq = 0;
  final ScrollController _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    final hydrated = _hydrateFromCache();
    if (!hydrated) {
      _loadOptions(type: _typeId);
    }
  }

  bool _hydrateFromCache() {
    final opt = LvguoCore.instance.peekCache('category.options', {'type': _typeId});
    if (opt is! Map) return false;
    final boards = (opt['boards'] is List)
        ? (opt['boards'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
        : <Map<String, dynamic>>[];
    Map<String, dynamic>? picked;
    for (final b in boards) {
      if (_extractGroups(b).isNotEmpty) {
        picked = b;
        break;
      }
    }
    picked ??= boards.isNotEmpty ? boards.first : null;
    _boardId = (picked?['id'] ?? 'ranklist_hot_sc').toString();
    _groups = picked != null ? _extractGroups(picked) : [];
    _loadingOpts = false;

    final cached = LvguoCore.instance.peekCache('category.list', {
      'type': _typeId,
      'board': _boardId,
      'selected': <String, String>{},
      'offset': 0,
      'session': '',
    });
    if (cached is Map && cached['items'] is List) {
      final list = (cached['items'] as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      if (list.isNotEmpty) {
        _items
          ..clear()
          ..addAll(list);
        _hasMore = pickHasMore(Map<String, dynamic>.from(cached)) && list.isNotEmpty;
        _offset = pickNextOffset(Map<String, dynamic>.from(cached), list.length);
        _session = (cached['session'] ?? '').toString();
        _loading = false;
        return true;
      }
    }
    // 筛选选项已有缓存，仅拉取首屏列表（命中预载缓存）
    _loadList(reset: true);
    return true;
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 420) {
      if (!_loading && !_loadingMore && _hasMore) {
        _loadList(reset: false);
      }
    }
  }

  List<Map<String, dynamic>> _extractGroups(Map<String, dynamic> board) {
    final raw = board['groups'] ?? board['filters'] ?? board['dimensions'];
    if (raw is List) {
      return raw
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .where((g) {
            final opts = g['options'] ?? g['items'];
            return opts is List && opts.isNotEmpty;
          })
          .toList();
    }
    return [];
  }

  String _shortRowTitle(String raw, int fallbackIdx) {
    final clean = raw.trim().replaceAll(RegExp(r'[:：]'), '');
    if (clean.length >= 2) return clean.substring(0, 2);
    if (clean.isNotEmpty) return clean;
    const defaults = ['题材', '频道', '状态', '排序', '地区'];
    return defaults[fallbackIdx % defaults.length];
  }

  Future<void> _loadOptions({required String type}) async {
    setState(() {
      _typeId = type;
      _loadingOpts = true;
      _selected.clear();
    });
    try {
      final opt = await LvguoCore.instance.categoryOptions(type: type);
      final boards = (opt['boards'] is List)
          ? (opt['boards'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
          : <Map<String, dynamic>>[];

      Map<String, dynamic>? picked;
      for (final b in boards) {
        if (_extractGroups(b).isNotEmpty) {
          picked = b;
          break;
        }
      }
      picked ??= boards.isNotEmpty ? boards.first : null;

      if (!mounted) return;
      setState(() {
        _boardId = (picked?['id'] ?? 'ranklist_hot_sc').toString();
        _groups = picked != null ? _extractGroups(picked) : [];
        _loadingOpts = false;
      });
      await _loadList(reset: true);
    } catch (_) {
      if (mounted) {
        setState(() {
          _loadingOpts = false;
          _loading = false;
        });
      }
    }
  }

  Future<void> _loadList({bool reset = false, bool forceRefresh = false, bool showLoading = false}) async {
    final seq = ++_reqSeq;
    if (reset) {
      setState(() {
        _loading = _items.isEmpty || forceRefresh || showLoading;
        _offset = 0;
        _session = '';
        _hasMore = true;
      });
    } else {
      setState(() => _loadingMore = true);
    }
    try {
      final res = await LvguoCore.instance.categoryList(
        type: _typeId,
        board: _boardId,
        selected: Map<String, String>.from(_selected),
        offset: reset ? 0 : _offset,
        session: reset ? '' : _session,
        noCache: forceRefresh,
      );
      if (!mounted || seq != _reqSeq) return;
      final list = (res['items'] is List)
          ? (res['items'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
          : <Map<String, dynamic>>[];
      setState(() {
        if (reset) _items.clear();
        _items.addAll(list);
        _hasMore = pickHasMore(res) && list.isNotEmpty;
        _offset = pickNextOffset(res, _items.length);
        _session = (res['session'] ?? _session).toString();
        _loading = false;
        _loadingMore = false;
      });
    } catch (_) {
      if (mounted && seq == _reqSeq) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
      }
    }
  }

  /// TV/PC 风格纯文字筛选行：左侧固定两字标题 + 默认「全部」起头 + 选中文字高亮（无气泡）
  Widget _buildFilterRow({
    required LvguoColors c,
    required double pad,
    required String rowTitle,
    required List<({String id, String label})> options,
    required String activeId,
    required bool prependAll,
    required ValueChanged<({String id, bool isAll})> onSelect,
  }) {
    final normalized = <({String id, String label, bool isAll})>[];
    final hasAllFirst = options.isNotEmpty &&
        (options.first.label.trim() == '全部' || options.first.id == 'all' || options.first.id.isEmpty);
    if (prependAll && !hasAllFirst) {
      normalized.add((id: '', label: '全部', isAll: true));
    }
    for (int i = 0; i < options.length; i++) {
      final o = options[i];
      final isAll = (i == 0 && hasAllFirst);
      normalized.add((id: o.id, label: isAll ? '全部' : o.label, isAll: isAll));
    }

    return SizedBox(
      height: 30,
      child: Row(
        children: [
          Padding(
            padding: EdgeInsets.only(left: pad, right: 8),
            child: SizedBox(
              width: 30,
              child: Text(
                rowTitle,
                maxLines: 1,
                style: TextStyle(
                  color: c.t3,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          Container(
            width: 0.7,
            height: 12,
            color: c.sep.withValues(alpha: 0.7),
          ),
          Expanded(
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.fromLTRB(10, 0, pad, 0),
              itemCount: normalized.length,
              separatorBuilder: (_, __) => const SizedBox(width: 14),
              itemBuilder: (_, i) {
                final o = normalized[i];
                final on = o.isAll
                    ? (activeId.isEmpty || activeId == o.id)
                    : (activeId == o.id);
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onSelect((id: o.id, isAll: o.isAll)),
                  child: Center(
                    child: Text(
                      o.label,
                      style: TextStyle(
                        color: on ? c.accentText : c.t2,
                        fontSize: 13,
                        fontWeight: on ? FontWeight.w800 : FontWeight.w500,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _applyFilterSelect(String gKey, ({String id, bool isAll}) sel, {VoidCallback? after}) {
    setState(() {
      if (sel.isAll) {
        _selected.remove(gKey);
      } else {
        _selected[gKey] = sel.id;
      }
    });
    _loadList(reset: true, showLoading: true);
    after?.call();
  }

  void _resetFilters({VoidCallback? after}) {
    setState(() => _selected.clear());
    _loadList(reset: true, showLoading: true);
    after?.call();
  }

  List<Widget> _buildFilterWidgets(LvguoColors c, double pad, {VoidCallback? after}) {
    final widgets = <Widget>[];
    for (int gi = 0; gi < _groups.length; gi++) {
      final g = _groups[gi];
      final gKey = (g['key'] ?? g['id'] ?? g['name'] ?? '').toString();
      final rawTitle = (g['name'] ?? g['title'] ?? '').toString();
      final rawOpts = (g['options'] ?? g['items'] ?? []) as List;
      final opts = rawOpts.map((o) {
        final id = (o is Map ? (o['id'] ?? o['value'] ?? o['name'] ?? '') : o).toString();
        final label = (o is Map ? (o['name'] ?? o['label'] ?? id) : o).toString();
        return (id: id, label: label);
      }).toList();
      widgets.add(_buildFilterRow(
        c: c,
        pad: pad,
        rowTitle: _shortRowTitle(rawTitle, gi),
        options: opts,
        activeId: _selected[gKey] ?? '',
        prependAll: true,
        onSelect: (sel) => _applyFilterSelect(gKey, sel, after: after),
      ));
      widgets.add(const SizedBox(height: 4));
    }
    return widgets;
  }

  Future<void> _openFilterSheet() async {
    final c = LvguoColors.of(context);
    final window = LvguoAdaptive.windowOf(context);
    final sheetHeight = (window.h * 0.72).clamp(260.0, 620.0);
    await showGlassSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          return LiquidSheet(
            height: sheetHeight,
            padding: EdgeInsets.fromLTRB(4, 12, 4, 12 + MediaQuery.paddingOf(ctx).bottom),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                  child: Row(
                    children: [
                      Text('筛选', style: TextStyle(color: c.t1, fontSize: 17, fontWeight: FontWeight.w800)),
                      const Spacer(),
                      if (_selected.isNotEmpty)
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _resetFilters(after: () {
                            if (ctx.mounted) setS(() {});
                          }),
                          child: Text(
                            '重置 (${_selected.length})',
                            style: TextStyle(color: c.accentText, fontSize: 12.5, fontWeight: FontWeight.w600),
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: _groups.isEmpty
                      ? Center(child: Text('暂无筛选条件', style: TextStyle(color: c.t3, fontSize: 13)))
                      : ListView(
                          padding: EdgeInsets.zero,
                          children: _buildFilterWidgets(c, 10, after: () {
                            if (ctx.mounted) setS(() {});
                          }),
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  child: SizedBox(
                    height: 42,
                    child: FilledButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: FilledButton.styleFrom(
                        backgroundColor: c.accent,
                        foregroundColor: c.accentInk,
                        shape: const StadiumBorder(),
                      ),
                      child: Text(
                        '完成（${_items.length} 部）',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildExpandedFilterPanel(LvguoColors c, double topPad) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(12, topPad + 14, 12, 8),
          child: Row(
            children: [
              Text(
                '分类',
                style: TextStyle(
                  color: c.t1,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                ),
              ),
              const Spacer(),
              if (_selected.isNotEmpty)
                GestureDetector(
                  onTap: _resetFilters,
                  child: Text(
                    '重置 (${_selected.length})',
                    style: TextStyle(color: c.accentText, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: _buildFilterWidgets(c, 10),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = LvguoColors.of(context);
    final window = LvguoAdaptive.windowOf(context);
    final compact = window.isCompact;
    final expanded = window.isExpandedOrMore;
    final pad = LvguoAdaptive.pagePad(window);
    final topPad = MediaQuery.paddingOf(context).top;
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    final bottomInset = compact ? (104.0 + safeBottom) : (24.0 + safeBottom);
    final fabBottom = compact ? (102.0 + safeBottom) : (26.0 + safeBottom);
    final visibleGroups = _loadingOpts ? const <Map<String, dynamic>>[] : _groups;

    final content = RefreshIndicator(
      edgeOffset: topPad + 8,
      onRefresh: () => _loadList(reset: true),
      child: CustomScrollView(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          // compact：筛选折叠为标题右侧底部按钮；medium：内联横滑筛选行；expanded+：固定左栏
          if (compact)
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(pad, topPad + 10, pad, 8),
                child: Row(
                  children: [
                    Text(
                      '分类',
                      style: TextStyle(
                        color: c.t1,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const Spacer(),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _openFilterSheet,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(
                          color: c.accentSoft,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: c.accent.withValues(alpha: 0.35), width: 0.7),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.tune_rounded, size: 14, color: c.accentText),
                            const SizedBox(width: 5),
                            Text(
                              _selected.isEmpty ? '筛选' : '筛选 (${_selected.length})',
                              style: TextStyle(color: c.accentText, fontSize: 12.5, fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else if (!expanded)
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.only(top: topPad + 10, bottom: 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: EdgeInsets.fromLTRB(pad, 0, pad, 10),
                      child: SizedBox(
                        height: 30,
                        child: Row(
                          children: [
                            Text(
                              '分类',
                              style: TextStyle(
                                color: c.t1,
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                              ),
                            ),
                            const Spacer(),
                            if (_selected.isNotEmpty)
                              GestureDetector(
                                onTap: _resetFilters,
                                child: Text(
                                  '重置 (${_selected.length})',
                                  style: TextStyle(
                                    color: c.accentText,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    if (visibleGroups.isNotEmpty) ..._buildFilterWidgets(c, pad),
                  ],
                ),
              ),
            ),


          if (_loading)
            SliverPadding(
              padding: EdgeInsets.fromLTRB(pad, 2, pad, bottomInset),
              sliver: SliverGrid(
                gridDelegate: LvguoAdaptive.posterGridDelegate(window),
                delegate: SliverChildBuilderDelegate(
                  (_, __) => _buildSkeletonCard(c),
                  childCount: window.gridColumns * 3,
                ),
              ),
            )
          else if (_items.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: EmptyState(
                icon: Icons.category_outlined,
                title: '暂无符合条件的剧集',
                actionText: '重置筛选',
                onAction: _resetFilters,
              ),
            )
          else
            SliverPadding(
              padding: EdgeInsets.fromLTRB(pad, 2, pad, bottomInset),
              sliver: SliverGrid(
                gridDelegate: LvguoAdaptive.posterGridDelegate(window),
                delegate: SliverChildBuilderDelegate(
                  (_, i) {
                    if (i == _items.length) {
                      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
                    }
                    final it = _items[i];
                    return PosterCard(
                      item: it,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => PlayerPage(
                            seriesId: pickId(it),
                            titleHint: pickTitle(it),
                            preview: it,
                          ),
                        ),
                      ),
                    );
                  },
                  childCount: _items.length + (_loadingMore ? 1 : 0),
                ),
              ),
            ),
        ],
      ),
    );

    final Widget bodyContent;
    if (expanded) {
      bodyContent = Row(
        children: [
          SizedBox(width: 244, child: _buildExpandedFilterPanel(c, topPad)),
          VerticalDivider(width: 0.6, thickness: 0.6, color: c.sep),
          Expanded(child: content),
        ],
      );
    } else {
      bodyContent = content;
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: LiquidBackground(
        child: Stack(
          children: [
            bodyContent,
            // 列表向下滚动时在状态栏区域叠加纯色渐变（无模糊滤镜）
            Positioned(
              top: 0,
              left: expanded ? 244 : 0,
              right: 0,
              height: topPad + 36,
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: _scroll,
                  builder: (_, __) {
                    final offset = _scroll.hasClients ? _scroll.offset : 0.0;
                    final t = (offset / 32.0).clamp(0.0, 1.0);
                    if (t <= 0.01) return const SizedBox.shrink();
                    return DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [c.bg.withValues(alpha: 0.96 * t), c.bg.withValues(alpha: 0.0)],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),

            ScrollToTopButton(controller: _scroll, bottom: fabBottom),
          ],
        ),
      ),
    );
  }

  Widget _buildSkeletonCard(LvguoColors c) {
    final base = c.isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.06);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: base,
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        const SizedBox(height: 7),
        Container(
          height: 12,
          width: double.infinity,
          decoration: BoxDecoration(
            color: base,
            borderRadius: BorderRadius.circular(6),
          ),
        ),
        const SizedBox(height: 5),
        FractionallySizedBox(
          widthFactor: 0.62,
          child: Container(
            height: 10,
            decoration: BoxDecoration(
              color: base,
              borderRadius: BorderRadius.circular(5),
            ),
          ),
        ),
      ],
    );
  }
}
