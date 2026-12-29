import Foundation

public struct Preset: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let rawDomains: [String]

    public var domains: [Domain] { rawDomains.compactMap { try? Domain(parsing: $0) } }

    public func isEnabled(in state: GatewayState) -> Bool {
        let set = Set(state.always)
        return domains.allSatisfy(set.contains)
    }
}

public enum Presets {
    public static let all: [Preset] = [
        Preset(id: "gov", title: "Госуслуги и госсайты", rawDomains: [
            "gosuslugi.ru", "gov.ru", "mos.ru", "cbr.ru", "надальнийвосток.рф", "дом.рф", "domrf.ru",
        ]),
        Preset(id: "banks", title: "Банки", rawDomains: [
            "sberbank.ru", "sber.ru", "tbank.ru", "tinkoff.ru", "vtb.ru", "alfabank.ru",
            "gazprombank.ru", "raiffeisen.ru",
        ]),
        Preset(id: "shops", title: "Магазины", rawDomains: [
            "lemanapro.ru", "ozon.ru", "wildberries.ru", "market.yandex.ru", "avito.ru", "cian.ru",
            "dns-shop.ru",
        ]),
    ]
}
