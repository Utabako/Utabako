enum DiagnosticLogLevel { trace, debug, info, warn, error, fatal, panic }

class DiagnosticConnection {
  const DiagnosticConnection({
    required this.id,
    required this.host,
    required this.destination,
    required this.source,
    required this.rule,
    required this.outbound,
    required this.chain,
    required this.protocol,
    required this.uploadBytes,
    required this.inbound,
    required this.startedAt,
    required this.uploadRate,
    required this.downloadBytes,
    required this.downloadRate,
    this.process,
    this.closedAt,
  });

  factory DiagnosticConnection.fromChannel(Map<Object?, Object?> row) =>
      DiagnosticConnection(
        id: row['id'] as String,
        host: row['host'] as String,
        destination: row['destination'] as String,
        source: row['source'] as String,
        rule: row['rule'] as String,
        outbound: row['outbound'] as String,
        chain: (row['chain'] as List<Object?>).cast<String>(),
        protocol: row['protocol'] as String,
        inbound: row['inbound'] as String,
        startedAt: DateTime.fromMillisecondsSinceEpoch(row['startedAt'] as int),
        closedAt: switch (row['closedAt'] as int?) {
          final millis? => DateTime.fromMillisecondsSinceEpoch(millis),
          null => null,
        },
        uploadRate: row['uploadRate'] as int,
        downloadRate: row['downloadRate'] as int,
        uploadBytes: row['uploadBytes'] as int,
        downloadBytes: row['downloadBytes'] as int,
        process: row['process'] as String?,
      );

  final String id;
  final String host;
  final String destination;
  final String source;
  final String? process;
  final String rule;
  final String outbound;
  final List<String> chain;
  final String protocol;
  final String inbound;
  final DateTime startedAt;
  final DateTime? closedAt;
  final int uploadRate;
  final int uploadBytes;
  final int downloadBytes;
  final int downloadRate;

  Duration durationAt(DateTime now) => (closedAt ?? now).difference(startedAt);
}

class DiagnosticLog {
  const DiagnosticLog(
    this.id,
    this.receivedAt,
    this.level,
    this.source,
    this.message,
  );

  static final _terminalColor = RegExp(r'\x1b\[[0-9;]*m');
  static final _corePrefix = RegExp(
    r'^(?:TRACE|DEBUG|INFO|WARN|ERROR|FATAL|PANIC)\[\d+\] ',
  );
  static final _sourcePrefix = RegExp(r'^(\[\d+ [^\]]+\] )?([^\s:]+): ');

  factory DiagnosticLog.fromChannel(Map<Object?, Object?> row) {
    final text = (row['message'] as String)
        .replaceAll(_terminalColor, '')
        .replaceFirst(_corePrefix, '');
    final prefix = _sourcePrefix.firstMatch(text);
    return DiagnosticLog(
      row['id'] as int,
      DateTime.fromMillisecondsSinceEpoch(row['time'] as int),
      // Libbox's wire order is PANIC through TRACE.
      DiagnosticLogLevel.values[6 - (row['level'] as int)],
      prefix?.group(2) ?? '',
      prefix == null
          ? text
          : '${prefix.group(1) ?? ''}${text.substring(prefix.end)}',
    );
  }

  final int id;
  final DateTime receivedAt;
  final DiagnosticLogLevel level;
  final String source;
  final String message;

  String get timeLabel => receivedAt.toIso8601String().substring(11, 19);
  String get line =>
      '$timeLabel ${level.name.toUpperCase()} '
      '${source.isEmpty ? '' : '[$source] '}$message';
}

class DiagnosticSnapshot {
  const DiagnosticSnapshot({
    this.active = const [],
    this.closed = const [],
    this.logs = const [],
    this.connectionsReady = false,
    this.error,
  });

  factory DiagnosticSnapshot.fromChannel(
    Map<Object?, Object?> data,
    List<DiagnosticLog> previousLogs,
  ) {
    final records = (data['logs'] as List<Object?>)
        .cast<Map<Object?, Object?>>();
    var logs = previousLogs;
    if (records.length != previousLogs.length ||
        (records.isNotEmpty && records.last['id'] != previousLogs.last.id)) {
      final known = {for (final log in previousLogs) log.id: log};
      logs = [
        for (final row in records)
          known[row['id']] ?? DiagnosticLog.fromChannel(row),
      ];
    }
    return DiagnosticSnapshot(
      active: _connections(data['active']),
      closed: _connections(data['closed']),
      logs: logs,
      connectionsReady: data['connectionsReady'] as bool,
      error: data['error'] as String?,
    );
  }

  static List<DiagnosticConnection> _connections(Object? value) =>
      (value as List<Object?>)
          .cast<Map<Object?, Object?>>()
          .map(DiagnosticConnection.fromChannel)
          .toList(growable: false);

  final List<DiagnosticConnection> active;
  final List<DiagnosticConnection> closed;
  final List<DiagnosticLog> logs;
  final bool connectionsReady;
  final String? error;
}
