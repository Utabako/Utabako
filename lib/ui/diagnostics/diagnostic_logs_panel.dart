import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/model/diagnostics.dart';
import '../theme/app_theme.dart';
import 'diagnostic_widgets.dart';

class DiagnosticLogsPanel extends StatefulWidget {
  const DiagnosticLogsPanel({
    super.key,
    required this.logs,
    this.connectionQuery,
  });

  final List<DiagnosticLog> logs;

  /// A connection's domain (or IP), matched against event messages.
  final String? connectionQuery;

  @override
  State<DiagnosticLogsPanel> createState() => _DiagnosticLogsPanelState();
}

class _DiagnosticLogsPanelState extends State<DiagnosticLogsPanel> {
  final _scroll = ScrollController();
  final _contextKey = GlobalKey();
  final _keyword = TextEditingController();
  final _filters = _LogFilters();
  String _lastQuery = '';
  bool _following = true;
  DiagnosticLog? _contextLog;

  @override
  void initState() {
    super.initState();
    _keyword.addListener(_refreshQuery);
    _scrollToLatest();
  }

  @override
  void didUpdateWidget(DiagnosticLogsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_following && oldWidget.logs != widget.logs) {
      _scrollToLatest();
    }
  }

  @override
  void dispose() {
    _keyword.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _refreshQuery() {
    final text = _keyword.text;
    if (_lastQuery == text) return;
    _lastQuery = text;
    _updateFilters();
  }

  void _toggleContext(DiagnosticLog log) {
    setState(() {
      _contextLog = _contextLog == log ? null : log;
      _following = false;
    });
    if (_contextLog == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = _contextKey.currentContext;
      if (context != null && _contextLog == log) {
        Scrollable.ensureVisible(
          context,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        );
      }
    });
  }

  void _updateFilters([VoidCallback? update]) {
    setState(() {
      update?.call();
      _contextLog = null;
    });
    if (_following) _scrollToLatest();
  }

  void _toggleFollowing() {
    setState(() {
      _following = !_following;
      if (_following) _contextLog = null;
    });
    if (_following) _scrollToLatest();
  }

  void _scrollToLatest() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _jumpToLatest());
  }

  void _jumpToLatest() {
    if (!mounted || !_following || !_scroll.hasClients) return;
    final position = _scroll.position;
    if (position.hasContentDimensions && position.extentAfter > 1) {
      position.jumpTo(position.maxScrollExtent);
    }
  }

  Future<void> _copy(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('已复制日志')));
    }
  }

  Color _severityColor(DiagnosticLogLevel level, NexColors colors) =>
      switch (level) {
        DiagnosticLogLevel.trace || DiagnosticLogLevel.debug => colors.muted,
        DiagnosticLogLevel.info => colors.down,
        DiagnosticLogLevel.warn => colors.warn,
        DiagnosticLogLevel.error ||
        DiagnosticLogLevel.fatal ||
        DiagnosticLogLevel.panic => colors.bad,
      };

  Widget _logRow(
    DiagnosticLog log,
    NexColors colors, {
    required bool wide,
    required bool showDivider,
    required List<DiagnosticLog> nearby,
  }) {
    final expanded = nearby.isNotEmpty;
    final severity = _severityColor(log.level, colors);
    final isError = log.level.index >= DiagnosticLogLevel.error.index;
    final time = Text(
      log.timeLabel,
      style: TextStyle(
        color: colors.faint,
        fontSize: 11.5,
        fontFamily: 'monospace',
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    final level = DiagnosticBadge(
      log.level.name.toUpperCase(),
      color: severity,
    );
    final source = log.source.isEmpty
        ? null
        : Text(
            log.source,
            style: TextStyle(
              color: colors.muted,
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          );
    final message = Text(
      log.message,
      style: const TextStyle(fontSize: 13, height: 1.4),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showDivider)
          Divider(
            height: 1,
            indent: wide ? 14 : 16,
            endIndent: wide ? 14 : 16,
            color: colors.border.withValues(alpha: .6),
          ),
        Material(
          color: expanded
              ? colors.accentSoft
              : isError
              ? colors.badSoft
              : Colors.transparent,
          child: InkWell(
            onTap: () => _toggleContext(log),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                wide ? 14 : 16,
                wide ? 8 : 10,
                8,
                wide ? 8 : 10,
              ),
              child: Row(
                crossAxisAlignment: wide
                    ? CrossAxisAlignment.center
                    : CrossAxisAlignment.start,
                children: [
                  if (wide) ...[
                    SizedBox(width: 78, child: time),
                    SizedBox(
                      width: 72,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: level,
                      ),
                    ),
                    SizedBox(
                      width: 124,
                      child: source ?? const SizedBox.shrink(),
                    ),
                    Expanded(child: message),
                  ] else
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              level,
                              const SizedBox(width: 8),
                              time,
                              if (source != null) ...[
                                const SizedBox(width: 8),
                                Expanded(child: source),
                              ],
                            ],
                          ),
                          const SizedBox(height: 6),
                          message,
                        ],
                      ),
                    ),
                  const SizedBox(width: 4),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Tooltip(
                        message: expanded ? '收起前后文' : '查看前后文',
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(
                            expanded
                                ? Icons.expand_less_rounded
                                : Icons.expand_more_rounded,
                            color: colors.faint,
                            size: 18,
                          ),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: '复制此行',
                        onPressed: () => _copy(log.line),
                        icon: Icon(
                          Icons.content_copy_rounded,
                          size: 15,
                          color: colors.muted,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        if (expanded) _logContext(log, nearby, colors),
      ],
    );
  }

  Widget _logContext(
    DiagnosticLog selected,
    List<DiagnosticLog> nearby,
    NexColors colors,
  ) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      key: _contextKey,
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.background,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 8, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.subject_rounded, size: 14, color: colors.muted),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '前后文 · 不受筛选限制',
                      style: TextStyle(
                        color: colors.muted,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: '复制前后文',
                    onPressed: () =>
                        _copy(nearby.map((log) => log.line).join('\n')),
                    icon: Icon(
                      Icons.copy_all_rounded,
                      size: 16,
                      color: colors.muted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              SelectionArea(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final log in nearby)
                      Container(
                        margin: const EdgeInsets.symmetric(vertical: 1.5),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: log == selected
                            ? BoxDecoration(
                                color: colors.accentSoft,
                                borderRadius: BorderRadius.circular(8),
                              )
                            : null,
                        child: Text(
                          log.line,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontFamily: 'monospace',
                            height: 1.35,
                            color: log == selected
                                ? scheme.primary
                                : colors.muted,
                            fontWeight: log == selected
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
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

  @override
  Widget build(BuildContext context) {
    final query = _keyword.text.trim().toLowerCase();
    final connectionQuery = widget.connectionQuery?.trim() ?? '';
    final domain = connectionQuery.toLowerCase();
    final filters = _filters;
    final logs = widget.logs;
    final sources = {
      for (final log in logs)
        if (log.source.isNotEmpty) log.source,
      ?filters.source,
    }.toList()..sort();
    final visible = logs.where((log) {
      return (filters.level == null || log.level == filters.level) &&
          (filters.source == null || log.source == filters.source) &&
          (domain.isEmpty || log.message.toLowerCase().contains(domain)) &&
          (query.isEmpty || log.line.toLowerCase().contains(query));
    }).toList();
    final contextIndex = _contextLog == null ? -1 : logs.indexOf(_contextLog!);
    final nearby = contextIndex < 0
        ? const <DiagnosticLog>[]
        : logs.sublist(
            math.max(0, contextIndex - 2),
            math.min(logs.length, contextIndex + 3),
          );
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = NexColors.of(context);
    final headingStyle = TextStyle(
      color: colors.muted,
      fontSize: 12,
      fontWeight: FontWeight.w600,
    );

    final search = DiagnosticSearchField(
      controller: _keyword,
      hintText: '搜索日志关键词',
      clearTooltip: '清除搜索',
    );

    final copyButton = Tooltip(
      message: '复制筛选结果',
      child: Material(
        color: scheme.surface,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: visible.isEmpty
              ? null
              : () => _copy(visible.map((log) => log.line).join('\n')),
          child: SizedBox(
            width: 42,
            height: 42,
            child: Icon(
              Icons.copy_all_rounded,
              size: 19,
              color: visible.isEmpty ? colors.faint : colors.muted,
            ),
          ),
        ),
      ),
    );

    final followPill = DiagnosticPill(
      label: _following ? '暂停跟随' : '回到实时',
      selected: true,
      leading: Icon(
        _following ? Icons.pause_rounded : Icons.vertical_align_bottom_rounded,
        size: 15,
        color: _following ? colors.good : colors.warn,
      ),
      foregroundColor: _following ? colors.good : colors.warn,
      backgroundColor: _following
          ? colors.goodSoft
          : colors.warn.withValues(alpha: .14),
      onTap: _toggleFollowing,
    );

    final levelColor = filters.level == null
        ? null
        : _severityColor(filters.level!, colors);
    final levelFilter = PopupMenuButton<({DiagnosticLogLevel? value})>(
      tooltip: '筛选日志级别',
      initialValue: (value: filters.level),
      position: PopupMenuPosition.under,
      onSelected: (selection) =>
          _updateFilters(() => filters.level = selection.value),
      itemBuilder: (context) => [
        CheckedPopupMenuItem(
          value: (value: null),
          checked: filters.level == null,
          child: const Text('全部级别'),
        ),
        for (final level in DiagnosticLogLevel.values)
          CheckedPopupMenuItem(
            value: (value: level),
            checked: filters.level == level,
            child: Text(level.name.toUpperCase()),
          ),
      ],
      child: DiagnosticPill(
        label: filters.level?.name.toUpperCase() ?? '全部级别',
        selected: filters.level != null,
        foregroundColor: levelColor,
        backgroundColor: levelColor?.withValues(alpha: .12),
        trailing: Icon(
          Icons.expand_more_rounded,
          size: 16,
          color: levelColor ?? colors.muted,
        ),
      ),
    );

    final sourceFilter = PopupMenuButton<({String? value})>(
      tooltip: '筛选日志来源',
      initialValue: (value: filters.source),
      position: PopupMenuPosition.under,
      onSelected: (selection) =>
          _updateFilters(() => filters.source = selection.value),
      itemBuilder: (context) => [
        CheckedPopupMenuItem(
          value: (value: null),
          checked: filters.source == null,
          child: const Text('全部来源'),
        ),
        for (final source in sources)
          CheckedPopupMenuItem(
            value: (value: source),
            checked: filters.source == source,
            child: Text(source, overflow: TextOverflow.ellipsis),
          ),
      ],
      child: DiagnosticPill(
        label: filters.source ?? '全部来源',
        selected: filters.source != null,
        trailing: Icon(
          Icons.expand_more_rounded,
          size: 16,
          color: filters.source != null ? scheme.primary : colors.muted,
        ),
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 740;
        final horizontalPadding = wide ? 20.0 : 16.0;
        return Padding(
          padding: EdgeInsets.fromLTRB(
            horizontalPadding,
            6,
            horizontalPadding,
            16,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (connectionQuery.isNotEmpty) ...[
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.accentSoft,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 9,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.filter_alt_rounded,
                          size: 15,
                          color: scheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '按目标搜索：$connectionQuery',
                            style: TextStyle(
                              color: scheme.primary,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              Row(
                children: [
                  Expanded(child: search),
                  const SizedBox(width: 8),
                  copyButton,
                ],
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    followPill,
                    const SizedBox(width: 8),
                    levelFilter,
                    const SizedBox(width: 8),
                    sourceFilter,
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: Card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (wide)
                        ColoredBox(
                          color: colors.surface2,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                            child: DefaultTextStyle(
                              style: headingStyle,
                              child: const Row(
                                children: [
                                  SizedBox(width: 78, child: Text('时间')),
                                  SizedBox(width: 72, child: Text('级别')),
                                  SizedBox(width: 124, child: Text('来源')),
                                  Expanded(child: Text('事件')),
                                ],
                              ),
                            ),
                          ),
                        ),
                      Expanded(
                        child: visible.isEmpty
                            ? const DiagnosticEmptyState(
                                icon: Icons.article_outlined,
                                message: '没有匹配的日志',
                              )
                            : NotificationListener<ScrollMetricsNotification>(
                                // A lazy list may refine its extent after a jump.
                                onNotification: (event) {
                                  if (event.depth == 0) _jumpToLatest();
                                  return false;
                                },
                                child:
                                    NotificationListener<
                                      ScrollUpdateNotification
                                    >(
                                      onNotification: (event) {
                                        if (event.depth == 0 &&
                                            _following &&
                                            event.metrics.extentAfter > 1 &&
                                            (event.scrollDelta ?? 0) < 0) {
                                          setState(() => _following = false);
                                        }
                                        return false;
                                      },
                                      child: ListView.builder(
                                        controller: _scroll,
                                        itemCount: visible.length,
                                        itemBuilder: (context, index) {
                                          final log = visible[index];
                                          return _logRow(
                                            log,
                                            colors,
                                            wide: wide,
                                            showDivider: index > 0,
                                            nearby: log == _contextLog
                                                ? nearby
                                                : const [],
                                          );
                                        },
                                      ),
                                    ),
                              ),
                      ),
                      Divider(
                        height: 1,
                        color: colors.border.withValues(alpha: .7),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 9,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${visible.length} / ${logs.length} 条',
                                style: TextStyle(
                                  color: colors.muted,
                                  fontSize: 12,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                            Icon(
                              Icons.circle,
                              size: 7,
                              color: _following ? colors.good : colors.warn,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                _following ? '实时跟随' : '已暂停跟随 · 继续接收',
                                style: TextStyle(
                                  color: colors.muted,
                                  fontSize: 12,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _LogFilters {
  DiagnosticLogLevel? level;
  String? source;
}
