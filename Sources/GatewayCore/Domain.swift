import Foundation

public enum DomainError: Error, Equatable, LocalizedError {
    case empty
    case invalid(String)

    public var errorDescription: String? {
        switch self {
        case .empty: return "Пустая ссылка"
        case .invalid(let input): return "Не похоже на адрес сайта: \(input)"
        }
    }
}

/// Домен сайта в xn--форме. Создаётся только через проверку, поэтому безопасен для вставки в PAC.
public struct Domain: Hashable, Comparable, Codable, Sendable {
    public let ascii: String

    private static let maxLength = 253
    private static let labelLength = 1...63

    public var display: String { IDNA.toUnicode(ascii) }

    public init(parsing input: String) throws {
        let host = Domain.extractHost(from: input)
        guard !host.isEmpty else { throw DomainError.empty }
        guard let ascii = IDNA.toASCII(host), Domain.isValid(ascii) else {
            throw DomainError.invalid(input.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        self.ascii = ascii
    }

    /// Сайт идёт через шлюз, если хост совпадает с доменом или является его поддоменом.
    public func covers(host: String) -> Bool {
        let h = host.lowercased()
        return h == ascii || h.hasSuffix("." + ascii)
    }

    static func extractHost(from input: String) -> String {
        var s = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if let schemeEnd = s.range(of: "://") { s = String(s[schemeEnd.upperBound...]) }
        s = String(s.prefix { !"/?#".contains($0) })
        if let at = s.lastIndex(of: "@") { s = String(s[s.index(after: at)...]) }
        if let colon = s.firstIndex(of: ":") { s = String(s[..<colon]) }
        while s.hasSuffix(".") { s.removeLast() }
        s = s.lowercased()
        if s.hasPrefix("www.") { s.removeFirst(4) }
        return s
    }

    static func isValid(_ ascii: String) -> Bool {
        guard ascii.count <= maxLength else { return false }
        let labels = ascii.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2, let tld = labels.last, tld.contains(where: \.isLetter) else { return false }
        return labels.allSatisfy(isValidLabel)
    }

    private static func isValidLabel(_ label: Substring) -> Bool {
        guard labelLength.contains(label.count), label.first != "-", label.last != "-" else { return false }
        return label.allSatisfy { ("a"..."z").contains($0) || ("0"..."9").contains($0) || $0 == "-" }
    }

    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        try self.init(parsing: raw)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(ascii)
    }

    public static func < (lhs: Domain, rhs: Domain) -> Bool { lhs.display < rhs.display }
}
