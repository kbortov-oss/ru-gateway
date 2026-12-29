import Foundation

public enum ServerConfigError: Error, Equatable, LocalizedError {
    case badSpec(String)
    case badHost(String)
    case badUser(String)
    case badPort(String)

    public var errorDescription: String? {
        switch self {
        case .badSpec(let s): return "Ожидается user@host или user@host:порт, получено: \(s)"
        case .badHost(let s): return "Некорректный адрес сервера: \(s)"
        case .badUser(let s): return "Некорректное имя пользователя: \(s)"
        case .badPort(let s): return "Порт должен быть числом от 1 до 65535: \(s)"
        }
    }
}

/// SSH-сервер, через который идёт туннель. Задаётся пользователем, в коде адресов нет.
/// Проверка строгая: значения попадают в аргументы ssh, а строка с «-» в начале стала бы опцией.
public struct ServerConfig: Codable, Equatable, Sendable {
    public static let defaultPort = 22
    public static let defaultTitle = "Москва"
    private static let maxHostLength = 253
    private static let maxTitleLength = 40
    private static let ports = 1...65535

    public let host: String
    public let port: Int
    public let user: String
    public let title: String

    public var destination: String { "\(user)@\(host)" }

    public init(host: String, port: Int = defaultPort, user: String, title: String = defaultTitle) throws {
        let host = host.trimmingCharacters(in: .whitespaces).lowercased()
        let user = user.trimmingCharacters(in: .whitespaces)
        guard Self.isValidHost(host) else { throw ServerConfigError.badHost(host) }
        guard Self.isValidUser(user) else { throw ServerConfigError.badUser(user) }
        guard Self.ports.contains(port) else { throw ServerConfigError.badPort(String(port)) }
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        self.host = host
        self.port = port
        self.user = user
        self.title = cleanTitle.isEmpty ? Self.defaultTitle : String(cleanTitle.prefix(Self.maxTitleLength))
    }

    /// Разбор строки вида user@host или user@host:порт.
    public init(parsing spec: String, title: String? = nil) throws {
        let trimmed = spec.trimmingCharacters(in: .whitespaces)
        let parts = trimmed.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2 else { throw ServerConfigError.badSpec(trimmed) }
        let hostPort = parts[1].split(separator: ":", omittingEmptySubsequences: false)
        guard (1...2).contains(hostPort.count) else { throw ServerConfigError.badSpec(trimmed) }
        var port = Self.defaultPort
        if hostPort.count == 2 {
            guard let parsed = Int(hostPort[1]) else { throw ServerConfigError.badPort(String(hostPort[1])) }
            port = parsed
        }
        try self.init(host: String(hostPort[0]), port: port, user: String(parts[0]), title: title ?? Self.defaultTitle)
    }

    static func isValidHost(_ host: String) -> Bool {
        guard !host.isEmpty, host.count <= maxHostLength, host.first != "-", host.first != "." else { return false }
        return host.allSatisfy { ("a"..."z").contains($0) || ("0"..."9").contains($0) || $0 == "." || $0 == "-" }
    }

    static func isValidUser(_ user: String) -> Bool {
        guard let first = user.first, (1...32).contains(user.count) else { return false }
        guard first.isASCII, first.isLetter || first == "_" else { return false }
        return user.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "_.-".contains($0)) }
    }

    private enum CodingKeys: String, CodingKey { case host, port, user, title }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            host: try c.decode(String.self, forKey: .host),
            port: try c.decodeIfPresent(Int.self, forKey: .port) ?? Self.defaultPort,
            user: try c.decode(String.self, forKey: .user),
            title: try c.decodeIfPresent(String.self, forKey: .title) ?? Self.defaultTitle
        )
    }
}

/// Файл server.json рядом с остальными данными приложения.
public struct ServerStore: Sendable {
    public let paths: AppPaths

    public init(paths: AppPaths) { self.paths = paths }

    public func load() throws -> ServerConfig? {
        guard FileManager.default.fileExists(atPath: paths.serverFile.path) else { return nil }
        do {
            return try JSONDecoder().decode(ServerConfig.self, from: Data(contentsOf: paths.serverFile))
        } catch {
            throw StoreError.corrupted(paths.serverFile.path, error.localizedDescription)
        }
    }

    public func save(_ config: ServerConfig) throws {
        try FileManager.default.createDirectory(at: paths.support, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(config).write(to: paths.serverFile, options: .atomic)
    }
}
