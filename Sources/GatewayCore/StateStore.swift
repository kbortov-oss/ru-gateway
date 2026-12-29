import Foundation

/// Хранит состояние в JSON и сразу пересобирает PAC-файл, чтобы они не расходились.
public struct StateStore: Sendable {
    public let paths: AppPaths

    public init(paths: AppPaths) { self.paths = paths }

    public func load() throws -> GatewayState {
        guard FileManager.default.fileExists(atPath: paths.stateFile.path) else { return GatewayState() }
        let data = try Data(contentsOf: paths.stateFile)
        do {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode(GatewayState.self, from: data)
        } catch {
            throw StoreError.corrupted(paths.stateFile.path, error.localizedDescription)
        }
    }

    public func save(_ state: GatewayState) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: paths.pacDir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(state).write(to: paths.stateFile, options: .atomic)
        let pac = PAC.script(for: state.always, socksPort: Config.socksPort)
        try Data(pac.utf8).write(to: paths.pacFile, options: .atomic)
    }
}

public enum StoreError: Error, LocalizedError {
    case corrupted(String, String)

    public var errorDescription: String? {
        switch self {
        case .corrupted(let path, let why): return "Файл настроек повреждён (\(path)): \(why)"
        }
    }
}
