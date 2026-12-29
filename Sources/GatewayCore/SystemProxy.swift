import Foundation

/// Включает и выключает автонастройку прокси (PAC) во всех сетевых подключениях мака.
public enum SystemProxy {
    private static let tool = "/usr/sbin/networksetup"

    /// Включённые подключения. Первая строка вывода — пояснение, звёздочка — выключенное подключение.
    public static func parseServices(_ output: String) -> [String] {
        output.split(separator: "\n")
            .dropFirst()
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("*") }
    }

    public static func services() throws -> [String] {
        parseServices(try Shell.check(tool, ["-listallnetworkservices"]).stdout)
    }

    public static func enable(pacURL: String) throws {
        try applyToAll { try Shell.check(tool, ["-setautoproxyurl", $0, pacURL]) }
    }

    public static func disable() throws {
        try applyToAll { try Shell.check(tool, ["-setautoproxystate", $0, "off"]) }
    }

    /// Ошибка только если не получилось ни в одном подключении: отдельные VPN-подключения могут отказать.
    private static func applyToAll(_ action: (String) throws -> Void) throws {
        let all = try services()
        var errors: [String] = []
        for service in all {
            do { try action(service) } catch { errors.append("\(service): \(error.localizedDescription)") }
        }
        if errors.count == all.count, !all.isEmpty {
            throw ShellError.failed("networksetup", errors.joined(separator: "; "))
        }
    }
}
