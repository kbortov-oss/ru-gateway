import Foundation

public struct ShellResult: Sendable {
    public let status: Int32
    public let stdout: String
    public let stderr: String
    public var ok: Bool { status == 0 }
}

public enum ShellError: Error, LocalizedError {
    case launchFailed(String, String)
    case failed(String, String)

    public var errorDescription: String? {
        switch self {
        case .launchFailed(let cmd, let why): return "Не запустилось \(cmd): \(why)"
        case .failed(let cmd, let why): return "\(cmd) завершилась с ошибкой: \(why)"
        }
    }
}

public enum Shell {
    @discardableResult
    public static func run(_ path: String, _ args: [String]) throws -> ShellResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = args
        let out = Pipe(), err = Pipe()
        process.standardOutput = out
        process.standardError = err
        do {
            try process.run()
        } catch {
            throw ShellError.launchFailed(path, error.localizedDescription)
        }
        let outData = out.fileHandleForReading.readDataToEndOfFile()
        let errData = err.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return ShellResult(
            status: process.terminationStatus,
            stdout: String(decoding: outData, as: UTF8.self),
            stderr: String(decoding: errData, as: UTF8.self)
        )
    }

    /// То же, но ненулевой код выхода считается ошибкой.
    @discardableResult
    public static func check(_ path: String, _ args: [String]) throws -> ShellResult {
        let result = try run(path, args)
        guard result.ok else {
            let name = URL(fileURLWithPath: path).lastPathComponent
            let why = result.stderr.isEmpty ? result.stdout : result.stderr
            throw ShellError.failed(name, why.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return result
    }
}
