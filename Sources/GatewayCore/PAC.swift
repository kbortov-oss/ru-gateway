import Foundation

/// PAC-файл: домены из списка идут через SOCKS-туннель, всё остальное напрямую.
public enum PAC {
    public static func script(for domains: [Domain], socksPort: Int) -> String {
        let list = domains.map { "\"\($0.ascii)\"" }.joined(separator: ",\n    ")
        let proxy = "SOCKS5 127.0.0.1:\(socksPort); SOCKS 127.0.0.1:\(socksPort)"
        return """
        // Шлюз: файл собирается автоматически, руками не править.
        var ROUTED = [
            \(list)
        ];
        function FindProxyForURL(url, host) {
          host = host.toLowerCase();
          for (var i = 0; i < ROUTED.length; i++) {
            var d = ROUTED[i];
            if (host === d || dnsDomainIs(host, "." + d)) return "\(proxy)";
          }
          return "DIRECT";
        }

        """
    }
}
