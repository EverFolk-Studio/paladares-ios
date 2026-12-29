import Foundation
import MetricKit
import OSLog

private let diagnosticsLogger = Logger(
    subsystem: "es.everfolkstudio.paladares",
    category: "Diagnostics"
)

/// Subscribes to MetricKit metric and diagnostic payloads and records privacy-safe,
/// structured summaries in OSLog. No user identifiers or payload contents are logged.
final class DiagnosticsMonitor: NSObject, MXMetricManagerSubscriber, @unchecked Sendable {
    static let shared = DiagnosticsMonitor()

    private let lock = NSLock()
    private var isStarted = false

    private override init() {
        super.init()
    }

    /// Registers the monitor with `MXMetricManager`. Safe to call multiple times.
    func start() {
        lock.lock()
        defer { lock.unlock() }
        guard !isStarted else { return }
        isStarted = true
        MXMetricManager.shared.add(self)
    }

    nonisolated func didReceive(_ payloads: [MXMetricPayload]) {
        diagnosticsLogger.info(
            "MetricKit metric payloads received count=\(payloads.count, privacy: .public)"
        )
    }

    nonisolated func didReceive(_ payloads: [MXDiagnosticPayload]) {
        var crashCount = 0
        var hangCount = 0
        var cpuExceptionCount = 0
        var diskWriteExceptionCount = 0

        for payload in payloads {
            crashCount += payload.crashDiagnostics?.count ?? 0
            hangCount += payload.hangDiagnostics?.count ?? 0
            cpuExceptionCount += payload.cpuExceptionDiagnostics?.count ?? 0
            diskWriteExceptionCount += payload.diskWriteExceptionDiagnostics?.count ?? 0
        }

        diagnosticsLogger.info(
            "MetricKit diagnostic payloads received payloads=\(payloads.count, privacy: .public) crashes=\(crashCount, privacy: .public) hangs=\(hangCount, privacy: .public) cpuExceptions=\(cpuExceptionCount, privacy: .public) diskWriteExceptions=\(diskWriteExceptionCount, privacy: .public)"
        )
    }
}
