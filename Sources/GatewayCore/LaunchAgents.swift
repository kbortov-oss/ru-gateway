import Foundation

/// Описание фоновой службы launchd (туннель, раздача PAC, автозапуск приложения).
public struct LaunchAgent: Sendable, Equatable {
    public let label: String
    public let arguments: [String]
    public let keepAlive: Bool
    public let logName: String?

    public func plist(logsDir: URL) -> [String: Any] {
        var dict: [String: Any] = [
            "Label": label,
            "ProgramArguments": arguments,
            "RunAtLoad": true,
            "KeepAlive": keepAlive,
            "ThrottleInterval": 10,
            "ProcessType": "Background",
        ]
        let log = logName.map { logsDir.appendingPathComponent($0).path } ?? "/dev/null"
        dict["StandardOutPath"] = log
        dict["StandardErrorPath"] = log
        return dict
    }

    public func file(in dir: URL) -> URL { dir.appendingPathComponent("\(label).plist") }
}

public enum Agents {
    public static let tunnelLabel = "\(Config.bundleID).tunnel"

    public static func tunnel(server: ServerConfig) -> LaunchAgent {
        LaunchAgent(
            label: tunnelLabel,
            arguments: [
                "/usr/bin/ssh", "-N",
                "-D", "127.0.0.1:\(Config.socksPort)",
                "-p", "\(server.port)",
                "-o", "BatchMode=yes",
                "-o", "ExitOnForwardFailure=yes",
                "-o", "ServerAliveInterval=15",
                "-o", "ServerAliveCountMax=3",
                "-o", "ConnectTimeout=10",
                "--", server.destination,
            ],
            keepAlive: true,
            logName: "tunnel.log"
        )
    }

    public static func pacServer(paths: AppPaths) -> LaunchAgent {
        LaunchAgent(
            label: "\(Config.bundleID).pac",
            arguments: [
                "/usr/bin/python3", "-I", "-m", "http.server", "\(Config.pacPort)",
                "--bind", "127.0.0.1", "--directory", paths.pacDir.path,
            ],
            keepAlive: true,
            logName: nil
        )
    }

    public static func login(paths: AppPaths) -> LaunchAgent {
        LaunchAgent(
            label: "\(Config.bundleID).app",
            arguments: ["/usr/bin/open", "-a", paths.appBundle.path],
            keepAlive: false,
            logName: nil
        )
    }
}

public enum Launchd {
    private static var domain: String { "gui/\(getuid())" }

    public static func isLoaded(_ agent: LaunchAgent) -> Bool { isLoaded(label: agent.label) }

    public static func isLoaded(label: String) -> Bool {
        (try? Shell.run("/bin/launchctl", ["print", "\(domain)/\(label)"]).ok) ?? false
    }

    public static func install(_ agent: LaunchAgent, paths: AppPaths) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: paths.launchAgents, withIntermediateDirectories: true)
        try fm.createDirectory(at: paths.logs, withIntermediateDirectories: true)
        let data = try PropertyListSerialization.data(
            fromPropertyList: agent.plist(logsDir: paths.logs), format: .xml, options: 0
        )
        try data.write(to: agent.file(in: paths.launchAgents), options: .atomic)
    }

    /// Перезапуск через bootout/bootstrap, чтобы launchd перечитал файл (например, после смены сервера).
    public static func start(_ agent: LaunchAgent, paths: AppPaths) throws {
        try install(agent, paths: paths)
        try stop(agent)
        try Shell.check("/bin/launchctl", ["bootstrap", domain, agent.file(in: paths.launchAgents).path])
    }

    public static func stop(_ agent: LaunchAgent) throws { try stop(label: agent.label) }

    public static func stop(label: String) throws {
        guard isLoaded(label: label) else { return }
        try Shell.check("/bin/launchctl", ["bootout", "\(domain)/\(label)"])
    }

    /// Убрать службу совсем: выгрузить и удалить файл (так выключается автозапуск).
    public static func remove(_ agent: LaunchAgent, paths: AppPaths) throws {
        try stop(agent)
        let file = agent.file(in: paths.launchAgents)
        if FileManager.default.fileExists(atPath: file.path) { try FileManager.default.removeItem(at: file) }
    }
}
