import Foundation

public struct RecentEntry: Codable, Hashable, Sendable {
    public let url: String
    public let domain: Domain
    public let date: Date
}

/// Список «всегда через шлюз» и недавние сайты. Неизменяемое: каждое действие возвращает новую копию.
public struct GatewayState: Codable, Equatable, Sendable {
    public static let recentLimit = 10

    public let always: [Domain]
    public let recent: [RecentEntry]

    public init(always: [Domain] = [], recent: [RecentEntry] = []) {
        self.always = Array(Set(always)).sorted()
        self.recent = Array(recent.prefix(Self.recentLimit))
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            always: try c.decodeIfPresent([Domain].self, forKey: .always) ?? [],
            recent: try c.decodeIfPresent([RecentEntry].self, forKey: .recent) ?? []
        )
    }

    public func routes(host: String) -> Bool { always.contains { $0.covers(host: host) } }

    public func covering(host: String) -> [Domain] { always.filter { $0.covers(host: host) } }

    public func adding(_ domains: [Domain]) -> GatewayState {
        GatewayState(always: always + domains, recent: recent)
    }

    public func removing(_ domains: [Domain]) -> GatewayState {
        let drop = Set(domains)
        return GatewayState(always: always.filter { !drop.contains($0) }, recent: recent)
    }

    public func recording(url: String, domain: Domain, at date: Date) -> GatewayState {
        let others = recent.filter { $0.domain != domain }
        return GatewayState(always: always, recent: [RecentEntry(url: url, domain: domain, date: date)] + others)
    }
}
