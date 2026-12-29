import Foundation
import GatewayCore

/// Команда rugw: то же, что в меню, только из терминала, Raycast и ярлыков.
enum CLI {
    private static let commands: Set<String> = ["open", "add", "remove", "list", "status", "on", "off", "server", "help", "--help"]

    private static let usage = """
    rugw — шлюз: сайты из списка идут через ваш SSH-сервер
      rugw server user@host[:порт] [название]   задать сервер (без аргументов — показать)
      rugw open <ссылка>     открыть: сайт из списка — в обычном браузере, иначе в отдельном окне через шлюз
      rugw add <ссылка…>     всегда через шлюз
      rugw remove <домен…>   убрать из списка
      rugw list              список «всегда через шлюз»
      rugw status            работает ли туннель
      rugw on | off          включить или выключить шлюз
    """

    static func runIfCommand(_ args: [String]) -> Int32? {
        guard let command = args.first, commands.contains(command) else { return nil }
        do {
            try run(command, Array(args.dropFirst()))
            return 0
        } catch {
            FileHandle.standardError.write(Data("Ошибка: \(error.localizedDescription)\n".utf8))
            return 1
        }
    }

    private static func run(_ command: String, _ args: [String]) throws {
        let gateway = Gateway.standard
        switch command {
        case "open":
            let mode = try gateway.open(try requireArg(args))
            print(mode == .routed ? "Открыл в браузере: сайт в списке, идёт через шлюз" : "Открыл в отдельном окне через шлюз")
        case "add":
            let domains = try requireArgs(args).map { try Domain(parsing: $0) }
            try gateway.update { $0.adding(domains) }
            print("Всегда через шлюз: " + domains.map(\.display).joined(separator: ", "))
        case "remove":
            let domains = try requireArgs(args).map { try Domain(parsing: $0) }
            try gateway.update { $0.removing(domains) }
            print("Убрал: " + domains.map(\.display).joined(separator: ", "))
        case "list":
            try gateway.load().always.forEach { print($0.display) }
        case "status":
            printStatus(gateway)
        case "server":
            try runServer(gateway, args)
        case "on":
            try gateway.turnOn()
            print("Шлюз включён")
        case "off":
            try gateway.turnOff()
            print("Шлюз выключен")
        default:
            print(usage)
        }
    }

    private static func runServer(_ gateway: Gateway, _ args: [String]) throws {
        guard let spec = args.first else {
            guard let server = try gateway.server() else { return print("Сервер не настроен") }
            return print("\(server.title): \(server.destination), порт \(server.port)")
        }
        let title = args.dropFirst().joined(separator: " ")
        let config = try ServerConfig(parsing: spec, title: title)
        try gateway.setServer(config)
        print("Сервер: \(config.title) (\(config.destination):\(config.port))")
    }

    private static func printStatus(_ gateway: Gateway) {
        guard gateway.isOn() else { return print("Шлюз выключен") }
        if let ms = Probe.latencyMs() {
            print("Шлюз работает, отклик \(ms) мс")
        } else {
            print("Туннель запущен, но сервер не отвечает")
        }
    }

    private static func requireArg(_ args: [String]) throws -> String {
        guard let first = args.first else { throw DomainError.empty }
        return first
    }

    private static func requireArgs(_ args: [String]) throws -> [String] {
        guard !args.isEmpty else { throw DomainError.empty }
        return args
    }
}
