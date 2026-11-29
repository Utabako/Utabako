package io.github.utabako

import libbox.Connection
import libbox.ConnectionEvents
import libbox.Libbox
import libbox.LogIterator

internal const val DIAGNOSTIC_LOG_LIMIT = 500

internal class VpnDiagnostics {
    private data class LogLine(val id: Long, val time: Long, val level: Int, val message: String) {
        fun toChannel() = mapOf("id" to id, "time" to time, "level" to level, "message" to message)
    }
    private var connections: libbox.Connections? = null
    private var error: String? = null
    private val logs = ArrayDeque<LogLine>()
    private var logId = 0L

    @Synchronized
    fun resetConnections(message: String? = null) {
        connections = null
        error = message
    }

    @Synchronized
    fun updateConnections(events: ConnectionEvents) {
        val state = connections ?: Libbox.newConnections().also { connections = it }
        state.applyEvents(events)
    }

    @Synchronized
    fun appendLogs(entries: LogIterator) {
        val receivedAt = System.currentTimeMillis()
        while (entries.hasNext()) {
            val entry = entries.next()
            if (logs.size == DIAGNOSTIC_LOG_LIMIT) logs.removeFirst()
            logs.addLast(LogLine(++logId, receivedAt, entry.level, entry.message))
        }
    }

    @Synchronized
    fun clearLogs() = logs.clear()

    @Synchronized
    fun snapshot(): Map<String, Any?> {
        val iterator = connections?.iterator()
        val (active, closed) = buildList {
            if (iterator != null) {
                while (iterator.hasNext()) add(iterator.next())
            }
        }.partition { it.closedAt == 0L }
        val cutoff = System.currentTimeMillis() - 5 * 60 * 1000L
        return mapOf(
            "connectionsReady" to (connections != null),
            "active" to active.map(::encodeConnection),
            "closed" to closed.asSequence().filter { it.closedAt >= cutoff }
                .sortedByDescending { it.closedAt }.take(200).map(::encodeConnection).toList(),
            "logs" to logs.map(LogLine::toChannel),
            "error" to error
        )
    }

    private fun encodeConnection(connection: Connection): Map<String, Any?> {
        val chain = connection.chain()
        val process = connection.processInfo?.let {
            it.processPath.takeIf(String::isNotBlank) ?: it.packageNames().let { names ->
                if (names.hasNext()) names.next() else null
            }
        }
        return mapOf(
            "id" to connection.id,
            "host" to connection.domain.ifBlank { connection.destination },
            "destination" to connection.destination,
            "source" to connection.source,
            "rule" to connection.rule,
            "outbound" to connection.outbound,
            "chain" to buildList { while (chain.hasNext()) add(chain.next()) },
            "protocol" to connection.protocol.ifBlank { connection.network },
            "inbound" to connection.inbound.ifBlank { connection.inboundType },
            "process" to process,
            "startedAt" to connection.createdAt,
            "closedAt" to connection.closedAt.takeIf { it != 0L },
            "uploadRate" to connection.uplink,
            "downloadRate" to connection.downlink,
            "uploadBytes" to connection.uplinkTotal,
            "downloadBytes" to connection.downlinkTotal
        )
    }
}
