import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/model/diagnostics.dart';
import '../../core/service/vpn_service.dart';
import '../log/log_page.dart';
import 'connections_panel.dart';
import 'diagnostic_logs_panel.dart';

class DiagnosticsPage extends StatefulWidget {
  const DiagnosticsPage.connections({super.key})
    : _showLogs = false,
      connectionQuery = null;

  const DiagnosticsPage.logs({super.key, this.connectionQuery})
    : _showLogs = true;

  final bool _showLogs;
  final String? connectionQuery;

  @override
  State<DiagnosticsPage> createState() => _DiagnosticsPageState();
}

class _DiagnosticsPageState extends State<DiagnosticsPage>
    with WidgetsBindingObserver {
  late bool _resumed;
  var _routeVisible = false;
  var _reading = false;
  Timer? _timer;
  DiagnosticSnapshot _snapshot = const DiagnosticSnapshot();
  String? _readError;

  @override
  void initState() {
    super.initState();
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _resumed = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _routeVisible = ModalRoute.isCurrentOf(context) ?? true;
    _updateTimer();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
    _updateTimer();
  }

  void _updateTimer() {
    if (!_resumed || !_routeVisible) {
      _timer?.cancel();
      _timer = null;
    } else if (_timer == null) {
      unawaited(_refresh());
      _timer = Timer.periodic(const Duration(seconds: 1), (_) => _refresh());
    }
  }

  Future<void> _refresh() async {
    if (_reading || !_resumed || !_routeVisible) return;
    _reading = true;
    try {
      final snapshot = await context.read<VpnService>().readDiagnostics(
        _snapshot.logs,
      );
      if (!mounted) return;
      setState(() {
        _snapshot = snapshot;
        _readError = null;
      });
    } on PlatformException catch (error) {
      if (!mounted) return;
      setState(() => _readError = error.message ?? '诊断数据读取失败');
    } finally {
      _reading = false;
    }
  }

  void _searchConnectionLogs(String query) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => DiagnosticsPage.logs(connectionQuery: query),
      ),
    );
  }

  Future<void> _disconnect(String id) async {
    try {
      await context.read<VpnService>().closeConnection(id);
      if (mounted) await _refresh();
    } on PlatformException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('断开连接失败：${error.message ?? error.code}')),
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final showLogs = widget._showLogs;
    final running =
        !showLogs && context.select((VpnService vpn) => vpn.isRunning);
    final error = _readError ?? _snapshot.error;
    final ready = running && _snapshot.connectionsReady;
    final status = error ?? (running && !ready ? '正在读取内核连接…' : null);
    return Scaffold(
      appBar: AppBar(
        title: Text(showLogs ? '日志' : '连接'),
        actions: [
          if (showLogs)
            PopupMenuButton<void>(
              itemBuilder: (_) => [
                PopupMenuItem(
                  onTap: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(builder: (_) => const LogPage()),
                  ),
                  child: const Text('查看和导出原始日志'),
                ),
              ],
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            if (status != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Text(
                  status,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            Expanded(
              child: showLogs
                  ? DiagnosticLogsPanel(
                      logs: _snapshot.logs,
                      connectionQuery: widget.connectionQuery,
                    )
                  : ConnectionsPanel(
                      key: ValueKey(ready),
                      active: ready ? _snapshot.active : const [],
                      closed: ready ? _snapshot.closed : const [],
                      onClose: _disconnect,
                      onSearchLogs: _searchConnectionLogs,
                      showEmptyState: status == null,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
