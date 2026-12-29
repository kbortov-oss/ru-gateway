import Foundation

/// RFC 3492 Punycode, нужен для кириллических доменов (.рф): PAC-файл и браузеры работают с xn--формой.
public enum Punycode {
    private static let base = 36, tMin = 1, tMax = 26, skew = 38, damp = 700
    private static let initialBias = 72, initialN = 128, maxInputLength = 253

    private static func adapt(_ delta: Int, _ numPoints: Int, _ firstTime: Bool) -> Int {
        var d = firstTime ? delta / damp : delta / 2
        d += d / numPoints
        var k = 0
        while d > ((base - tMin) * tMax) / 2 {
            d /= base - tMin
            k += base
        }
        return k + (base - tMin + 1) * d / (d + skew)
    }

    private static func threshold(_ k: Int, _ bias: Int) -> Int {
        if k <= bias { return tMin }
        if k >= bias + tMax { return tMax }
        return k - bias
    }

    private static func digit(_ d: Int) -> Character {
        Character(UnicodeScalar(UInt8(d < 26 ? d + 97 : d + 22)))
    }

    private static func value(_ c: Character) -> Int? {
        guard let a = c.asciiValue else { return nil }
        switch a {
        case 48...57: return Int(a) - 22
        case 65...90: return Int(a) - 65
        case 97...122: return Int(a) - 97
        default: return nil
        }
    }

    public static func encode(_ input: String) -> String? {
        guard input.count <= maxInputLength else { return nil }
        let points = input.unicodeScalars.map { Int($0.value) }
        var output = points.filter { $0 < 0x80 }.map { Character(UnicodeScalar(UInt8($0))) }
        let basicCount = output.count
        var handled = basicCount
        if basicCount > 0 { output.append("-") }
        var n = initialN, delta = 0, bias = initialBias
        while handled < points.count {
            guard let m = points.filter({ $0 >= n }).min() else { return nil }
            delta += (m - n) * (handled + 1)
            n = m
            for c in points {
                if c < n { delta += 1 }
                guard c == n else { continue }
                var q = delta, k = base
                while true {
                    let t = threshold(k, bias)
                    if q < t { break }
                    output.append(digit(t + (q - t) % (base - t)))
                    q = (q - t) / (base - t)
                    k += base
                }
                output.append(digit(q))
                bias = adapt(delta, handled + 1, handled == basicCount)
                delta = 0
                handled += 1
            }
            delta += 1
            n += 1
        }
        return String(output)
    }

    public static func decode(_ input: String) -> String? {
        guard input.count <= maxInputLength else { return nil }
        let chars = Array(input)
        var output: [Int] = []
        var pos = 0
        if let dash = chars.lastIndex(of: "-") {
            for c in chars[..<dash] {
                guard let a = c.asciiValue else { return nil }
                output.append(Int(a))
            }
            pos = dash + 1
        }
        var n = initialN, i = 0, bias = initialBias
        while pos < chars.count {
            let oldI = i
            var w = 1, k = base
            while true {
                guard pos < chars.count, let d = value(chars[pos]) else { return nil }
                pos += 1
                i += d * w
                let t = threshold(k, bias)
                if d < t { break }
                w *= base - t
                k += base
            }
            bias = adapt(i - oldI, output.count + 1, oldI == 0)
            n += i / (output.count + 1)
            i %= output.count + 1
            output.insert(n, at: i)
            i += 1
        }
        let scalars = output.compactMap { UInt32(exactly: $0).flatMap(UnicodeScalar.init) }
        guard scalars.count == output.count else { return nil }
        return String(String.UnicodeScalarView(scalars))
    }
}

/// Перевод домена целиком (по меткам) между юникодом и xn--формой.
public enum IDNA {
    private static let prefix = "xn--"

    public static func toASCII(_ host: String) -> String? {
        let labels = host.lowercased().split(separator: ".", omittingEmptySubsequences: false)
        var result: [String] = []
        for label in labels {
            if label.allSatisfy(\.isASCII) {
                result.append(String(label))
            } else {
                guard let encoded = Punycode.encode(String(label)) else { return nil }
                result.append(prefix + encoded)
            }
        }
        return result.joined(separator: ".")
    }

    public static func toUnicode(_ host: String) -> String {
        host.split(separator: ".", omittingEmptySubsequences: false).map { label -> String in
            guard label.hasPrefix(prefix),
                  let decoded = Punycode.decode(String(label.dropFirst(prefix.count))) else {
                return String(label)
            }
            return decoded
        }.joined(separator: ".")
    }
}
