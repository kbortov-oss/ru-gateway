import Foundation

public enum GatewayStatus: Equatable, Sendable {
    case off
    case ok(latencyMs: Int)
    case reconnecting
    case down

    public var title: String {
        switch self {
        case .off: return "выключен"
        case .ok(let ms): return "работает · \(ms) мс"
        case .reconnecting: return "переподключается…"
        case .down: return "сервер не отвечает"
        }
    }
}

/// Правила смены состояния значка. Несколько неудач подряд дают «жёлтый», потом «красный».
public struct StatusMachine: Equatable, Sendable {
    public let status: GatewayStatus
    public let failures: Int

    public init(status: GatewayStatus = .off, failures: Int = 0) {
        self.status = status
        self.failures = failures
    }

    public func next(isOn: Bool, latencyMs: Int?) -> StatusMachine {
        guard isOn else { return StatusMachine(status: .off) }
        if let latencyMs { return StatusMachine(status: .ok(latencyMs: latencyMs)) }
        let failed = failures + 1
        let status: GatewayStatus = failed >= Config.failuresBeforeDown ? .down : .reconnecting
        return StatusMachine(status: status, failures: failed)
    }

    /// Текст уведомления, если переход стоит того, чтобы о нём сказать.
    public static func notification(from old: GatewayStatus, to new: GatewayStatus) -> String? {
        switch (old, new) {
        case (.down, .down): return nil
        case (_, .down): return "Сервер не отвечает, сайты из списка сейчас не откроются"
        case (.down, .ok): return "Туннель восстановлен"
        default: return nil
        }
    }
}

public enum Probe {
    /// Время установки защищённого соединения с сайтом через туннель, в миллисекундах; nil — не прошло.
    public static func latencyMs() -> Int? {
        let args = [
            "-s", "-o", "/dev/null", "-w", "%{time_appconnect}",
            "--max-time", "\(Config.probeTimeoutSeconds)",
            "--socks5-hostname", "127.0.0.1:\(Config.socksPort)", Config.probeURL,
        ]
        guard let result = try? Shell.run("/usr/bin/curl", args), result.ok,
              let seconds = Double(result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)),
              seconds > 0 else { return nil }
        return Int((seconds * 1000).rounded())
    }
}
