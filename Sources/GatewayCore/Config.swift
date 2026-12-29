import Foundation

/// Постоянные настройки приложения. Адрес сервера сюда не входит: он в server.json у пользователя.
public enum Config {
    public static let socksPort = 1088
    public static let pacPort = 1089
    public static let probeURL = "https://ya.ru/"
    public static let probeTimeoutSeconds = 6
    public static let probeIntervalSeconds: TimeInterval = 30
    public static let failuresBeforeDown = 3
    public static let bundleID = "local.rugateway"
    public static let chromeApp = "/Applications/Google Chrome.app"
}

public struct AppPaths: Sendable {
    public let support: URL
    public let launchAgents: URL
    public let logs: URL
    public let appBundle: URL

    public static let standard: AppPaths = {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return AppPaths(
            support: home.appendingPathComponent("Library/Application Support/RuGateway"),
            launchAgents: home.appendingPathComponent("Library/LaunchAgents"),
            logs: home.appendingPathComponent("Library/Logs/RuGateway"),
            appBundle: home.appendingPathComponent("Applications/RuGateway.app")
        )
    }()

    public var stateFile: URL { support.appendingPathComponent("state.json") }
    public var serverFile: URL { support.appendingPathComponent("server.json") }
    public var pacDir: URL { support.appendingPathComponent("pac") }
    public var pacFile: URL { pacDir.appendingPathComponent("proxy.pac") }
    public var chromeProfile: URL { support.appendingPathComponent("chrome-profile") }

    /// Метка времени в адресе заставляет систему и браузеры перечитать PAC после правки списка.
    public func pacURL(version: Int) -> String {
        "http://127.0.0.1:\(Config.pacPort)/proxy.pac?v=\(version)"
    }
}
