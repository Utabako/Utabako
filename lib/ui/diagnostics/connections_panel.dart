import 'package:flutter/material.dart';

import '../../core/model/diagnostics.dart';
import '../theme/app_theme.dart';
import 'diagnostic_widgets.dart';

class ConnectionsPanel extends StatefulWidget {
  const ConnectionsPanel({
    super.key,
    required this.active,
    required this.closed,
    required this.onClose,
    required this.onSearchLogs,
    required this.showEmptyState,
  });

  final List<DiagnosticConnection> active;
  final List<DiagnosticConnection> closed;
  final ValueChanged<String> onClose;
  final ValueChanged<String> onSearchLogs;
  final bool showEmptyState;

  @override
  State<ConnectionsPanel> createState() => _ConnectionsPanelState();
}

class _ConnectionsPanelState extends State<ConnectionsPanel> {
  final _scroll = ScrollController();
  final _search = TextEditingController();
  bool _showClosed = false;
  String? _outbound;
  String? _protocol;
  _ConnectionSort _sort = _ConnectionSort.started;
  bool _ascending = false;
  DiagnosticConnection? _selection;
  List<DiagnosticConnection>? _heldOrder;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void didUpdateWidget(ConnectionsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_heldOrder == null && _selection == null) return;
    // Keep final counters and the end time even after the core drops the history entry.
    final closed = {for (final row in widget.closed) row.id: row};
    _heldOrder = _heldOrder?.map((row) => closed[row.id] ?? row).toList();
    if (_selection case final row?) _selection = closed[row.id] ?? row;
  }

  @override
  void dispose() {
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  List<DiagnosticConnection> _matchingRows() {
    final query = _search.text.trim().toLowerCase();
    final rows = (_showClosed ? widget.closed : widget.active).where((row) {
      return (_outbound == null || _outbound == row.outbound) &&
          (_protocol == null || _protocol == row.protocol) &&
          (query.isEmpty ||
              [
                row.host,
                row.destination,
                row.source,
                row.rule,
                row.process,
                row.outbound,
              ].any((value) => value?.toLowerCase().contains(query) ?? false));
    }).toList();
    final now = DateTime.now();
    return rows..sort((a, b) {
      final value = _sort.compare(a, b, now: now);
      if (value != 0) return _ascending ? value : -value;
      return b.startedAt.compareTo(a.startedAt);
    });
  }

  void _onScroll() {
    if (_scroll.offset > 0 && _heldOrder == null) {
      setState(() => _heldOrder = _matchingRows());
    }
  }

  void _changeView(VoidCallback change) {
    setState(() {
      change();
      _heldOrder = _selection == null ? null : _matchingRows();
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _sortBy(_ConnectionSort sort) => _changeView(() {
    _ascending = sort == _sort ? !_ascending : sort.alphabetic;
    _sort = sort;
  });

  void _select(DiagnosticConnection row) {
    setState(() {
      _heldOrder ??= _matchingRows();
      _selection = row;
    });
  }

  void _closeDetails() {
    setState(() {
      _selection = null;
      if (!_scroll.hasClients || _scroll.offset == 0) _heldOrder = null;
    });
  }

  void _disconnect(DiagnosticConnection row) => widget.onClose(row.id);

  void _switchClosed(bool closed) => _changeView(() {
    _showClosed = closed;
    _sort = switch (_sort) {
      _ConnectionSort.started when _showClosed => _ConnectionSort.closed,
      _ConnectionSort.downloadRate when _showClosed =>
        _ConnectionSort.downloadTotal,
      _ConnectionSort.uploadRate when _showClosed =>
        _ConnectionSort.uploadTotal,
      _ConnectionSort.closed when !_showClosed => _ConnectionSort.started,
      _ => _sort,
    };
    _selection = null;
  });

  Widget _disconnectButton(DiagnosticConnection row, {bool compact = false}) {
    final colors = NexColors.of(context);
    return Tooltip(
      message: '断开 ${row.host}',
      child: Material(
        color: compact ? colors.surface2 : Colors.transparent,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _disconnect(row),
          child: SizedBox(
            width: compact ? 34 : 36,
            height: compact ? 34 : 36,
            child: Icon(Icons.link_off_rounded, size: 18, color: colors.muted),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final colors = NexColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final active = {for (final row in widget.active) row.id: row};
    final known = {for (final row in widget.closed) row.id: row, ...active};
    final matches = _matchingRows();
    final held = _heldOrder;
    final rows = held == null
        ? matches
        : [for (final row in held) known[row.id] ?? row];
    final shown = rows.map((row) => row.id).toSet();
    final pending = held == null
        ? 0
        : matches.where((row) => !shown.contains(row.id)).length;
    final orderChanged =
        held != null &&
        (rows.length != matches.length ||
            rows.indexed.any((item) => item.$2.id != matches[item.$1].id));
    final filtered =
        _search.text.trim().isNotEmpty ||
        _outbound != null ||
        _protocol != null;
    final down = widget.active.fold(0, (sum, row) => sum + row.downloadRate);
    final up = widget.active.fold(0, (sum, row) => sum + row.uploadRate);
    final selection = _selection;
    final selected = selection == null
        ? null
        : known[selection.id] ?? selection;

    return LayoutBuilder(
      builder: (context, viewport) {
        const detailWidth = 300.0;
        final split = viewport.maxWidth >= 730 + detailWidth + 1;
        final table = viewport.maxWidth >= 650;
        final narrowDetail = selected != null && !split;
        final detail = selected == null
            ? null
            : _ConnectionDetails(
                key: ValueKey(selected.id),
                connection: selected,
                now: now,
                active: active.containsKey(selected.id),
                onBack: _closeDetails,
                onSearchLogs: () => widget.onSearchLogs(selected.host),
                onClose: () => _disconnect(selected),
                fullPage: !split,
              );

        final outboundOptions = {
          for (final row in known.values) row.outbound,
          ?_outbound,
        }.toList()..sort();
        final protocolOptions = {
          for (final row in known.values) row.protocol,
          ?_protocol,
        }.toList()..sort();

        final outboundFilter = _ConnectionFacet(
          label: '出站',
          value: _outbound,
          options: outboundOptions,
          onChanged: (value) => _changeView(() => _outbound = value),
          inHeader: table,
        );
        final protocolFilter = _ConnectionFacet(
          label: '协议',
          value: _protocol,
          options: protocolOptions,
          onChanged: (value) => _changeView(() => _protocol = value),
          inHeader: table,
        );

        Widget heading(
          String label,
          _ConnectionSort field, {
          Widget? facet,
          bool right = false,
        }) {
          final sorted = _sort == field;
          final direction = _ascending ? '升序' : '降序';
          final color = sorted ? scheme.primary : colors.muted;
          return Row(
            mainAxisAlignment: right
                ? MainAxisAlignment.end
                : MainAxisAlignment.start,
            children: [
              Flexible(
                child: Tooltip(
                  message: sorted ? '按$label排序 · $direction' : '按$label排序',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: () => _sortBy(field),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 10,
                        horizontal: 2,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: color,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (sorted) ...[
                            const SizedBox(width: 3),
                            Icon(
                              _ascending
                                  ? Icons.arrow_upward_rounded
                                  : Icons.arrow_downward_rounded,
                              size: 13,
                              color: color,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              ?facet,
            ],
          );
        }

        final summaryCard = Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Icon(Icons.circle, size: 8, color: colors.conn),
                const SizedBox(width: 7),
                Text(
                  '${active.length} 条活跃',
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const Spacer(),
                _RateChip(
                  prefix: '↓',
                  value: '${_traffic(down)}/s',
                  color: colors.down,
                ),
                const SizedBox(width: 12),
                _RateChip(
                  prefix: '↑',
                  value: '${_traffic(up)}/s',
                  color: colors.up,
                ),
              ],
            ),
          ),
        );

        final switcher = DiagnosticSegmentedPill<bool>(
          value: _showClosed,
          options: const [(false, '进行中'), (true, '最近关闭')],
          onChanged: _switchClosed,
        );

        final searchField = DiagnosticSearchField(
          controller: _search,
          hintText: '搜索目标、进程、规则或出站',
          clearTooltip: '清空搜索',
          onChanged: (_) => _changeView(() {}),
          onClear: () => _changeView(_search.clear),
        );

        final hasMetaBar =
            orderChanged ||
            filtered ||
            (table && (_outbound != null || _protocol != null));

        final list = Padding(
          padding: EdgeInsets.fromLTRB(table ? 20 : 16, 6, table ? 20 : 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              summaryCard,
              const SizedBox(height: 10),
              if (table)
                Row(
                  children: [
                    SizedBox(width: 184, child: switcher),
                    const SizedBox(width: 10),
                    Expanded(child: searchField),
                  ],
                )
              else ...[
                switcher,
                const SizedBox(height: 10),
                searchField,
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      outboundFilter,
                      const SizedBox(width: 8),
                      protocolFilter,
                      const SizedBox(width: 8),
                      PopupMenuButton<_ConnectionSort>(
                        tooltip: '选择排序字段',
                        initialValue: _sort,
                        position: PopupMenuPosition.under,
                        onSelected: _sortBy,
                        itemBuilder: (context) => [
                          for (final field in _ConnectionSort.values)
                            if (_showClosed
                                ? !field.isRate
                                : field != _ConnectionSort.closed)
                              CheckedPopupMenuItem(
                                value: field,
                                checked: field == _sort,
                                child: Text(field.label),
                              ),
                        ],
                        child: DiagnosticPill(
                          label: _sort.label,
                          selected: true,
                          leading: Icon(
                            Icons.sort_rounded,
                            size: 15,
                            color: scheme.primary,
                          ),
                          trailing: Icon(
                            Icons.expand_more_rounded,
                            size: 16,
                            color: scheme.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Tooltip(
                        message: _ascending ? '升序，切换为降序' : '降序，切换为升序',
                        child: Material(
                          color: colors.accentSoft,
                          shape: const CircleBorder(),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => _sortBy(_sort),
                            child: SizedBox(
                              width: 32,
                              height: 32,
                              child: Icon(
                                _ascending
                                    ? Icons.arrow_upward_rounded
                                    : Icons.arrow_downward_rounded,
                                size: 16,
                                color: scheme.primary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (hasMetaBar)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              if (table && _outbound != null) ...[
                                InputChip(
                                  label: Text('出站：$_outbound'),
                                  deleteButtonTooltipMessage: '清除出站筛选',
                                  onDeleted: () =>
                                      _changeView(() => _outbound = null),
                                  visualDensity: VisualDensity.compact,
                                ),
                                const SizedBox(width: 6),
                              ],
                              if (table && _protocol != null) ...[
                                InputChip(
                                  label: Text('协议：$_protocol'),
                                  deleteButtonTooltipMessage: '清除协议筛选',
                                  onDeleted: () =>
                                      _changeView(() => _protocol = null),
                                  visualDensity: VisualDensity.compact,
                                ),
                                const SizedBox(width: 6),
                              ],
                              if (filtered)
                                Text(
                                  '${matches.length} 条匹配',
                                  style: TextStyle(
                                    color: colors.muted,
                                    fontSize: 12,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      if (orderChanged)
                        DiagnosticPill(
                          label: pending > 0 && !_showClosed
                              ? '显示 $pending 条新连接 ↑'
                              : '更新列表',
                          selected: true,
                          onTap: () => _changeView(() {}),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 10),
              Expanded(
                child: rows.isEmpty
                    ? widget.showEmptyState
                          ? DiagnosticEmptyState(
                              icon: Icons.swap_horiz_rounded,
                              message: filtered ? '没有匹配的连接' : '暂无连接',
                            )
                          : const SizedBox.shrink()
                    : table
                    ? _buildTable(
                        rows: rows,
                        active: active,
                        selected: selected,
                        now: now,
                        colors: colors,
                        scheme: scheme,
                        heading: heading,
                        outboundFilter: outboundFilter,
                        protocolFilter: protocolFilter,
                      )
                    : ListView.separated(
                        controller: _scroll,
                        padding: const EdgeInsets.only(bottom: 20),
                        itemCount: rows.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 6),
                        itemBuilder: (context, index) {
                          final row = rows[index];
                          final running = active.containsKey(row.id);
                          final highlighted = selected?.id == row.id;
                          final dimmed = !running && !_showClosed;
                          return _ConnectionCard(
                            key: ValueKey(row.id),
                            row: row,
                            running: running,
                            dimmed: dimmed,
                            highlighted: highlighted,
                            elapsed: _durationLabel(row.durationAt(now)),
                            downloaded: _traffic(row.downloadBytes),
                            uploaded: _traffic(row.uploadBytes),
                            downRate: '${_traffic(row.downloadRate)}/s',
                            upRate: '${_traffic(row.uploadRate)}/s',
                            onTap: () => _select(row),
                            action: dimmed
                                ? DiagnosticBadge('已关闭', color: colors.muted)
                                : running
                                ? _disconnectButton(row, compact: true)
                                : null,
                          );
                        },
                      ),
              ),
            ],
          ),
        );

        return PopScope<Object?>(
          canPop: !narrowDetail,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && narrowDetail) _closeDetails();
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              Offstage(
                offstage: narrowDetail,
                child: ExcludeFocus(
                  excluding: narrowDetail,
                  child: Row(
                    children: [
                      Expanded(child: list),
                      if (split && detail != null) ...[
                        const VerticalDivider(width: 1),
                        SizedBox(width: detailWidth, child: detail),
                      ],
                    ],
                  ),
                ),
              ),
              if (narrowDetail) detail!,
            ],
          ),
        );
      },
    );
  }

  Widget _buildTable({
    required List<DiagnosticConnection> rows,
    required Map<String, DiagnosticConnection> active,
    required DiagnosticConnection? selected,
    required DateTime now,
    required NexColors colors,
    required ColorScheme scheme,
    required Widget Function(
      String label,
      _ConnectionSort field, {
      Widget? facet,
      bool right,
    })
    heading,
    required Widget outboundFilter,
    required Widget protocolFilter,
  }) {
    return LayoutBuilder(
      builder: (context, area) {
        final showStarted = area.maxWidth >= 1040;
        final compactColumns = area.maxWidth < 750;
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Card(
            child: Column(
              children: [
                ColoredBox(
                  color: colors.surface2,
                  child: _ConnectionColumns(
                    target: heading('目标', _ConnectionSort.host),
                    process: heading(
                      compactColumns ? '应用' : '应用 / 协议',
                      _ConnectionSort.process,
                      facet: protocolFilter,
                    ),
                    outbound: heading(
                      compactColumns ? '出站' : '出站 / 规则',
                      _ConnectionSort.outbound,
                      facet: outboundFilter,
                    ),
                    downRate: _showClosed
                        ? null
                        : heading(
                            '下载速率',
                            _ConnectionSort.downloadRate,
                            right: true,
                          ),
                    upRate: _showClosed
                        ? null
                        : heading(
                            '上传速率',
                            _ConnectionSort.uploadRate,
                            right: true,
                          ),
                    downTotal: heading(
                      '累计下载',
                      _ConnectionSort.downloadTotal,
                      right: true,
                    ),
                    upTotal: heading(
                      '累计上传',
                      _ConnectionSort.uploadTotal,
                      right: true,
                    ),
                    time: heading('时长', _ConnectionSort.duration, right: true),
                    started: showStarted
                        ? heading(
                            _showClosed ? '关闭时间' : '开始时间',
                            _showClosed
                                ? _ConnectionSort.closed
                                : _ConnectionSort.started,
                            right: true,
                          )
                        : null,
                    action: Text(
                      '操作',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: colors.muted,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    controller: _scroll,
                    itemCount: rows.length,
                    itemExtent: 54,
                    itemBuilder: (context, index) {
                      final row = rows[index];
                      final running = active.containsKey(row.id);
                      final highlighted = selected?.id == row.id;
                      final dimmed = !running && !_showClosed;
                      final elapsed = _durationLabel(row.durationAt(now));
                      final downloaded = _traffic(row.downloadBytes);
                      final uploaded = _traffic(row.uploadBytes);
                      final downRate = '${_traffic(row.downloadRate)}/s';
                      final upRate = '${_traffic(row.uploadRate)}/s';
                      final action = dimmed
                          ? Text(
                              '已关闭',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: colors.muted,
                                fontSize: 11,
                              ),
                            )
                          : running
                          ? _disconnectButton(row)
                          : null;
                      return Semantics(
                        key: ValueKey(row.id),
                        selected: highlighted,
                        child: Ink(
                          decoration: BoxDecoration(
                            color: highlighted ? colors.accentSoft : null,
                            border: Border(
                              bottom: BorderSide(
                                color: colors.border.withValues(alpha: .65),
                              ),
                              left: BorderSide(
                                width: 3,
                                color: highlighted
                                    ? scheme.primary
                                    : Colors.transparent,
                              ),
                            ),
                          ),
                          child: InkWell(
                            onTap: () => _select(row),
                            child: _ConnectionColumns(
                              target: _ConnectionCell(
                                row.host,
                                row.destination,
                                strong: true,
                              ),
                              process: _ConnectionCell(
                                row.process ?? '未知进程',
                                '${row.protocol} · ${row.inbound}',
                              ),
                              outbound: _ConnectionCell(
                                row.outbound,
                                row.rule,
                                accent: scheme.primary,
                              ),
                              downRate: _showClosed
                                  ? null
                                  : _TrafficText(
                                      running ? downRate : '—',
                                      color: colors.down,
                                    ),
                              upRate: _showClosed
                                  ? null
                                  : _TrafficText(
                                      running ? upRate : '—',
                                      color: colors.up,
                                    ),
                              downTotal: _TrafficText(downloaded),
                              upTotal: _TrafficText(uploaded),
                              time: _TrafficText(elapsed, color: colors.muted),
                              started: showStarted
                                  ? _TrafficText(
                                      (row.closedAt ?? row.startedAt)
                                          .toIso8601String()
                                          .substring(11, 19),
                                      color: colors.muted,
                                    )
                                  : null,
                              action: action,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _RateChip extends StatelessWidget {
  const _RateChip({
    required this.prefix,
    required this.value,
    required this.color,
  });

  final String prefix;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) => Text(
    '$prefix $value',
    style: TextStyle(
      color: color,
      fontSize: 12.5,
      fontWeight: FontWeight.w600,
      fontFeatures: const [FontFeature.tabularFigures()],
    ),
  );
}

class _ConnectionCard extends StatelessWidget {
  const _ConnectionCard({
    super.key,
    required this.row,
    required this.running,
    required this.dimmed,
    required this.highlighted,
    required this.elapsed,
    required this.downloaded,
    required this.uploaded,
    required this.downRate,
    required this.upRate,
    required this.onTap,
    required this.action,
  });

  final DiagnosticConnection row;
  final bool running;
  final bool dimmed;
  final bool highlighted;
  final String elapsed;
  final String downloaded;
  final String uploaded;
  final String downRate;
  final String upRate;
  final VoidCallback onTap;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final colors = NexColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      selected: highlighted,
      child: Opacity(
        opacity: dimmed ? .65 : 1,
        child: Card(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: highlighted
                ? BorderSide(color: scheme.primary, width: 1.5)
                : BorderSide.none,
          ),
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 12, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          row.host,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      DiagnosticBadge(row.outbound, color: scheme.primary),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          row.rule,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: colors.muted, fontSize: 12),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        elapsed,
                        semanticsLabel: '持续时间 $elapsed',
                        style: TextStyle(
                          color: colors.faint,
                          fontSize: 11.5,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: _CompactTraffic(
                          arrow: '↓',
                          primary: running ? downRate : downloaded,
                          secondary: running ? downloaded : null,
                          color: colors.down,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _CompactTraffic(
                          arrow: '↑',
                          primary: running ? upRate : uploaded,
                          secondary: running ? uploaded : null,
                          color: colors.up,
                        ),
                      ),
                      if (action != null) ...[
                        const SizedBox(width: 6),
                        action!,
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CompactTraffic extends StatelessWidget {
  const _CompactTraffic({
    required this.arrow,
    required this.primary,
    required this.color,
    this.secondary,
  });

  final String arrow;
  final String primary;
  final String? secondary;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final colors = NexColors.of(context);
    const numbers = [FontFeature.tabularFigures()];
    return Row(
      children: [
        Flexible(
          child: Text(
            '$arrow $primary',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              fontFeatures: numbers,
            ),
          ),
        ),
        if (secondary != null) ...[
          const SizedBox(width: 5),
          Text(
            secondary!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: colors.faint,
              fontSize: 11,
              fontFeatures: numbers,
            ),
          ),
        ],
      ],
    );
  }
}

class _ConnectionColumns extends StatelessWidget {
  const _ConnectionColumns({
    required this.target,
    required this.process,
    required this.outbound,
    required this.downRate,
    required this.upRate,
    required this.downTotal,
    required this.upTotal,
    required this.time,
    required this.started,
    required this.action,
  });

  final Widget target;
  final Widget process;
  final Widget outbound;
  final Widget? downRate;
  final Widget? upRate;
  final Widget downTotal;
  final Widget upTotal;
  final Widget time;
  final Widget? started;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 14, right: 8),
    child: Row(
      children: [
        Expanded(flex: 26, child: target),
        const SizedBox(width: 8),
        Expanded(flex: 19, child: process),
        const SizedBox(width: 8),
        Expanded(flex: 23, child: outbound),
        if (downRate case final cell?) ...[
          SizedBox(width: 67, child: cell),
          const SizedBox(width: 6),
        ],
        if (upRate case final cell?) ...[
          SizedBox(width: 67, child: cell),
          const SizedBox(width: 9),
        ],
        SizedBox(width: 67, child: downTotal),
        const SizedBox(width: 6),
        SizedBox(width: 67, child: upTotal),
        const SizedBox(width: 8),
        SizedBox(width: 64, child: time),
        if (started case final cell?) ...[
          const SizedBox(width: 8),
          SizedBox(width: 72, child: cell),
        ],
        const SizedBox(width: 4),
        SizedBox(width: 44, child: action),
      ],
    ),
  );
}

class _TrafficText extends StatelessWidget {
  const _TrafficText(this.text, {this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: TextAlign.end,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      color: color,
      fontSize: 12,
      fontFeatures: const [FontFeature.tabularFigures()],
    ),
  );
}

enum _ConnectionSort {
  started,
  closed,
  duration,
  host,
  process,
  outbound,
  downloadRate,
  uploadRate,
  downloadTotal,
  uploadTotal;

  bool get alphabetic => this == host || this == process || this == outbound;
  bool get isRate => this == downloadRate || this == uploadRate;

  String get label => switch (this) {
    host => '目标',
    process => '应用',
    outbound => '出站',
    downloadRate => '下载速率',
    uploadRate => '上传速率',
    downloadTotal => '累计下载',
    uploadTotal => '累计上传',
    started => '开始时间',
    closed => '关闭时间',
    duration => '持续时间',
  };

  int compare(
    DiagnosticConnection a,
    DiagnosticConnection b, {
    required DateTime now,
  }) => switch (this) {
    host => a.host.toLowerCase().compareTo(b.host.toLowerCase()),
    process => (a.process ?? '').toLowerCase().compareTo(
      (b.process ?? '').toLowerCase(),
    ),
    outbound => a.outbound.toLowerCase().compareTo(b.outbound.toLowerCase()),
    downloadRate => a.downloadRate.compareTo(b.downloadRate),
    uploadRate => a.uploadRate.compareTo(b.uploadRate),
    downloadTotal => a.downloadBytes.compareTo(b.downloadBytes),
    uploadTotal => a.uploadBytes.compareTo(b.uploadBytes),
    started => a.startedAt.compareTo(b.startedAt),
    closed => a.closedAt!.compareTo(b.closedAt!),
    duration => a.durationAt(now).compareTo(b.durationAt(now)),
  };
}

class _ConnectionFacet extends StatelessWidget {
  const _ConnectionFacet({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    required this.inHeader,
  });

  final String label;
  final String? value;
  final List<String> options;
  final ValueChanged<String?> onChanged;
  final bool inHeader;

  @override
  Widget build(BuildContext context) {
    final colors = NexColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final active = value != null;

    if (inHeader) {
      return PopupMenuButton<({String? filter})>(
        tooltip: active ? '筛选$label：$value' : '筛选$label',
        initialValue: (filter: value),
        position: PopupMenuPosition.under,
        onSelected: (selection) => onChanged(selection.filter),
        icon: Icon(
          active ? Icons.filter_alt_rounded : Icons.filter_alt_outlined,
          size: 16,
          color: active ? scheme.primary : colors.muted,
        ),
        padding: EdgeInsets.zero,
        style: IconButton.styleFrom(
          minimumSize: const Size(28, 30),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        itemBuilder: (context) => _items(),
      );
    }

    return PopupMenuButton<({String? filter})>(
      tooltip: active ? '筛选$label：$value' : '筛选$label',
      initialValue: (filter: value),
      position: PopupMenuPosition.under,
      onSelected: (selection) => onChanged(selection.filter),
      itemBuilder: (context) => _items(),
      child: DiagnosticPill(
        label: active ? '$label · $value' : '全部$label',
        selected: active,
        trailing: Icon(
          Icons.expand_more_rounded,
          size: 16,
          color: active ? scheme.primary : colors.muted,
        ),
      ),
    );
  }

  List<PopupMenuEntry<({String? filter})>> _items() => [
    CheckedPopupMenuItem(
      value: (filter: null),
      checked: value == null,
      child: Text('全部$label'),
    ),
    for (final option in options)
      CheckedPopupMenuItem(
        value: (filter: option),
        checked: value == option,
        child: Text(option),
      ),
  ];
}

class _ConnectionCell extends StatelessWidget {
  const _ConnectionCell(
    this.title,
    this.subtitle, {
    this.accent,
    this.strong = false,
  });

  final String title;
  final String subtitle;
  final Color? accent;
  final bool strong;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: accent,
          fontSize: 13,
          fontWeight: strong ? FontWeight.w600 : FontWeight.w500,
        ),
      ),
      const SizedBox(height: 2),
      Text(
        subtitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: NexColors.of(context).muted, fontSize: 11),
      ),
    ],
  );
}

class _ConnectionDetails extends StatelessWidget {
  const _ConnectionDetails({
    super.key,
    required this.connection,
    required this.now,
    required this.active,
    required this.onBack,
    required this.onSearchLogs,
    required this.onClose,
    required this.fullPage,
  });

  final DiagnosticConnection connection;
  final DateTime now;
  final bool active;
  final VoidCallback onBack;
  final VoidCallback onSearchLogs;
  final VoidCallback onClose;
  final bool fullPage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = NexColors.of(context);
    final meta = [?connection.process, connection.protocol].join(' · ');

    return ColoredBox(
      color: colors.background,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '连接详情',
                    style: TextStyle(
                      color: colors.muted,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (!fullPage)
                  IconButton(
                    onPressed: onBack,
                    tooltip: '收起连接详情',
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: SelectableText(
                                connection.host,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            DiagnosticBadge(
                              active ? '进行中' : '已关闭',
                              color: active ? colors.good : colors.muted,
                              backgroundColor: active
                                  ? colors.goodSoft
                                  : colors.surface2,
                            ),
                          ],
                        ),
                        if (meta.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            meta,
                            style: TextStyle(color: colors.muted, fontSize: 13),
                          ),
                        ],
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: _StatWell(
                                label: active ? '下载速率' : '累计下载',
                                value: active
                                    ? '${_traffic(connection.downloadRate)}/s'
                                    : _traffic(connection.downloadBytes),
                                sub: active
                                    ? '累计 ${_traffic(connection.downloadBytes)}'
                                    : null,
                                color: colors.down,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _StatWell(
                                label: active ? '上传速率' : '累计上传',
                                value: active
                                    ? '${_traffic(connection.uploadRate)}/s'
                                    : _traffic(connection.uploadBytes),
                                sub: active
                                    ? '累计 ${_traffic(connection.uploadBytes)}'
                                    : null,
                                color: colors.up,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '命中规则',
                          style: TextStyle(
                            color: colors.muted,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 6),
                        SelectableText(
                          connection.rule,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          '出站路径',
                          style: TextStyle(
                            color: colors.muted,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            DiagnosticBadge(
                              connection.inbound,
                              color: colors.conn,
                            ),
                            for (final hop in connection.chain) ...[
                              Icon(
                                Icons.arrow_forward_rounded,
                                size: 13,
                                color: colors.faint,
                              ),
                              DiagnosticBadge(hop, color: scheme.primary),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '连接信息',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 10),
                        for (final (label, value, mono) in [
                          ('来源', connection.source, true),
                          ('目标', connection.destination, true),
                          (
                            '开始时间',
                            connection.startedAt.toIso8601String().substring(
                              11,
                              19,
                            ),
                            true,
                          ),
                          (
                            '持续时间',
                            _durationLabel(connection.durationAt(now)),
                            false,
                          ),
                        ])
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 5),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                  width: 72,
                                  child: Text(
                                    label,
                                    style: TextStyle(
                                      color: colors.muted,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: SelectableText(
                                    value,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontFamily: mono ? 'monospace' : null,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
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
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FilledButton.tonalIcon(
                  onPressed: onSearchLogs,
                  icon: const Icon(Icons.search_rounded, size: 18),
                  label: const Text('查找相关日志'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(46),
                    backgroundColor: colors.accentSoft,
                    foregroundColor: scheme.primary,
                  ),
                ),
                if (active) ...[
                  const SizedBox(height: 8),
                  FilledButton.tonalIcon(
                    onPressed: onClose,
                    icon: const Icon(Icons.link_off_rounded, size: 18),
                    label: const Text('断开此连接'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(44),
                      backgroundColor: colors.badSoft,
                      foregroundColor: colors.bad,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatWell extends StatelessWidget {
  const _StatWell({
    required this.label,
    required this.value,
    required this.color,
    this.sub,
  });

  final String label;
  final String value;
  final String? sub;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final colors = NexColors.of(context);
    const numbers = [FontFeature.tabularFigures()];
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface2,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: TextStyle(color: colors.muted, fontSize: 11.5)),
            const SizedBox(height: 4),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 15,
                fontWeight: FontWeight.w700,
                fontFeatures: numbers,
              ),
            ),
            if (sub != null) ...[
              const SizedBox(height: 2),
              Text(
                sub!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: colors.muted,
                  fontSize: 11,
                  fontFeatures: numbers,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

String _durationLabel(Duration duration) {
  final seconds = duration.isNegative ? 0 : duration.inSeconds;
  final minutes = seconds ~/ 60;
  final hours = minutes ~/ 60;
  if (hours >= 24) return '${hours ~/ 24}天 ${hours % 24}小时';
  if (hours > 0) return '$hours小时 ${minutes % 60}分';
  if (minutes > 0) return '$minutes分 ${seconds % 60}秒';
  return '$seconds秒';
}

String _traffic(int bytes) {
  if (bytes >= 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MiB';
  }
  if (bytes >= 1024) return '${(bytes / 1024).toStringAsFixed(0)} KiB';
  return '$bytes B';
}
