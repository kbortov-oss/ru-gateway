import Foundation

public enum GatewayError: Error, LocalizedError, Equatable {
    case off
    case notConfigured
    case badURL(String)
    case noChrome

    public var errorDescription: String? {
        switch self {
        case .off: return "Шлюз выключен. Включи его в меню."
        case .notConfigured: return "Сервер не настроен: укажи его в настройках или командой rugw server user@host"
        case .badURL(let s): return "Не получилось открыть ссылку: \(s)"
        case .noChrome: return "Для разового открытия нужен Google Chrome"
        }
    }
}

public enum OpenMode: Sendable {
    /// Домен в списке: открыт в обычном браузере, маршрут через шлюз даёт PAC.
    case routed
    /// Разовое открытие: отдельное окно Chrome, весь трафик окна через шлюз.
    case isolatedWindow
}

/// Всё, что умеет шлюз. Этим пользуются и значок в строке меню, и команда rugw.
public struct Gateway: Sendable {
    public let paths: AppPaths
    public static let standard = Gateway(paths: .standard)

    public init(paths: AppPaths) { self.paths = paths }

    private var store: StateStore { StateStore(paths: paths) }
    private var serverStore: ServerStore { ServerStore(paths: paths) }

    public func server() throws -> ServerConfig? { try serverStore.load() }

    /// Новый сервер применяется сразу, если шлюз включён.
    public func setServer(_ config: ServerConfig) throws {
        try serverStore.save(config)
        if isOn() { try Launchd.start(Agents.tunnel(server: config), paths: paths) }
    }

    public func load() throws -> GatewayState { try store.load() }

    @discardableResult
    public func update(_ transform: (GatewayState) -> GatewayState) throws -> GatewayState {
        let next = transform(try load())
        try store.save(next)
        if isOn() { try SystemProxy.enable(pacURL: currentPacURL()) }
        return next
    }

    public func isOn() -> Bool { Launchd.isLoaded(label: Agents.tunnelLabel) }

    public func isInstalled() -> Bool {
        let file = paths.launchAgents.appendingPathComponent("\(Agents.tunnelLabel).plist")
        return FileManager.default.fileExists(atPath: file.path)
    }

    public func turnOn() throws {
        guard let server = try server() else { throw GatewayError.notConfigured }
        try store.save(try load())
        try Launchd.start(Agents.pacServer(paths: paths), paths: paths)
        try Launchd.start(Agents.tunnel(server: server), paths: paths)
        try SystemProxy.enable(pacURL: currentPacURL())
    }

    public func turnOff() throws {
        try SystemProxy.disable()
        try Launchd.stop(label: Agents.tunnelLabel)
        try Launchd.stop(Agents.pacServer(paths: paths))
    }

    public func isLaunchAtLogin() -> Bool {
        FileManager.default.fileExists(atPath: Agents.login(paths: paths).file(in: paths.launchAgents).path)
    }

    /// Автозапуск: файл службы кладём, но не загружаем сейчас, чтобы не открыть второе окно приложения.
    public func setLaunchAtLogin(_ enabled: Bool) throws {
        let agent = Agents.login(paths: paths)
        if enabled {
            try Launchd.install(agent, paths: paths)
        } else {
            try Launchd.remove(agent, paths: paths)
        }
    }

    @discardableResult
    public func open(_ input: String, at date: Date = Date()) throws -> OpenMode {
        let domain = try Domain(parsing: input)
        let url = try Self.normalizedURL(input)
        let state = try update { $0.recording(url: url, domain: domain, at: date) }
        guard isOn() else { throw GatewayError.off }
        if state.routes(host: domain.ascii) {
            try Shell.check("/usr/bin/open", [url])
            return .routed
        }
        try openIsolated(url)
        return .isolatedWindow
    }

    public func openIsolated(_ url: String) throws {
        guard FileManager.default.fileExists(atPath: Config.chromeApp) else { throw GatewayError.noChrome }
        try FileManager.default.createDirectory(at: paths.chromeProfile, withIntermediateDirectories: true)
        try Shell.check("/usr/bin/open", [
            "-na", Config.chromeApp, "--args",
            "--user-data-dir=\(paths.chromeProfile.path)",
            "--proxy-server=socks5://127.0.0.1:\(Config.socksPort)",
            "--host-resolver-rules=MAP * ~NOTFOUND , EXCLUDE 127.0.0.1",
            "--no-first-run", "--no-default-browser-check",
            url,
        ])
    }

    public static func normalizedURL(_ input: String) throws -> String {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let withScheme = trimmed.contains("://") ? trimmed : "https://" + trimmed
        guard let url = URL(string: withScheme), let scheme = url.scheme?.lowercased(),
              ["http", "https"].contains(scheme), url.host != nil else {
            throw GatewayError.badURL(trimmed)
        }
        return url.absoluteString
    }

    private func currentPacURL() -> String {
        paths.pacURL(version: Int(Date().timeIntervalSince1970))
    }
}
