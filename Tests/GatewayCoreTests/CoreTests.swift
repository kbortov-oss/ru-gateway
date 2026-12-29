import Testing
@testable import GatewayCore

@Suite struct PunycodeTests {
    @Test func encodesCyrillicDomain() {
        #expect(IDNA.toASCII("надальнийвосток.рф") == "xn--80aaggvgieoeoa2bo7l.xn--p1ai")
        #expect(IDNA.toASCII("дом.рф") == "xn--d1aqf.xn--p1ai")
    }

    @Test func decodesBackToUnicode() {
        #expect(IDNA.toUnicode("xn--80aaggvgieoeoa2bo7l.xn--p1ai") == "надальнийвосток.рф")
        #expect(IDNA.toUnicode("gosuslugi.ru") == "gosuslugi.ru")
    }

    @Test func roundTripsMixedLabel() {
        let encoded = Punycode.encode("bücher")
        #expect(encoded == "bcher-kva")
        #expect(Punycode.decode("bcher-kva") == "bücher")
    }

    @Test func rejectsGarbagePunycode() {
        #expect(Punycode.decode("!!!") == nil)
        #expect(IDNA.toUnicode("xn--!!!.ru") == "xn--!!!.ru")
    }
}

@Suite struct DomainTests {
    @Test func parsesFullURLsAndStripsWww() throws {
        #expect(try Domain(parsing: "https://www.gosuslugi.ru/help?x=1").ascii == "gosuslugi.ru")
        #expect(try Domain(parsing: " https://надальнийвосток.рф/ ").ascii == "xn--80aaggvgieoeoa2bo7l.xn--p1ai")
        #expect(try Domain(parsing: "user@Shop.Example.RU:8080/path").ascii == "shop.example.ru")
        #expect(try Domain(parsing: "lemanapro.ru.").ascii == "lemanapro.ru")
    }

    @Test func rejectsNonDomains() {
        #expect(throws: DomainError.empty) { try Domain(parsing: "   ") }
        #expect(throws: DomainError.self) { try Domain(parsing: "localhost") }
        #expect(throws: DomainError.self) { try Domain(parsing: "192.168.0.1") }
        #expect(throws: DomainError.self) { try Domain(parsing: "evil\".ru") }
        #expect(throws: DomainError.self) { try Domain(parsing: "-bad.ru") }
    }

    @Test func coversSubdomainsOnly() throws {
        let d = try Domain(parsing: "sberbank.ru")
        #expect(d.covers(host: "sberbank.ru"))
        #expect(d.covers(host: "online.SBERBANK.ru"))
        #expect(!d.covers(host: "notsberbank.ru"))
    }

    @Test func codableRoundTrip() throws {
        let d = try Domain(parsing: "дом.рф")
        let data = try JSONEncoder().encode([d])
        #expect(String(decoding: data, as: UTF8.self) == "[\"xn--d1aqf.xn--p1ai\"]")
        #expect(try JSONDecoder().decode([Domain].self, from: data) == [d])
    }
}

@Suite struct StateTests {
    let a = try! Domain(parsing: "a.ru")
    let b = try! Domain(parsing: "b.ru")

    @Test func addingDedupesAndSorts() {
        let s = GatewayState().adding([b, a, b])
        #expect(s.always == [a, b])
    }

    @Test func addingDoesNotMutateOriginal() {
        let original = GatewayState(always: [a])
        _ = original.adding([b])
        #expect(original.always == [a])
    }

    @Test func removingAndRouting() {
        let s = GatewayState(always: [a, b]).removing([a])
        #expect(s.always == [b])
        #expect(s.routes(host: "www.b.ru"))
        #expect(!s.routes(host: "a.ru"))
        #expect(s.covering(host: "x.b.ru") == [b])
    }

    @Test func recentKeepsLatestUniqueAndLimited() {
        var s = GatewayState()
        for i in 0..<15 {
            let d = try! Domain(parsing: "s\(i).ru")
            s = s.recording(url: "https://s\(i).ru/", domain: d, at: Date(timeIntervalSince1970: Double(i)))
        }
        s = s.recording(url: "https://s3.ru/new", domain: try! Domain(parsing: "s3.ru"), at: Date())
        #expect(s.recent.count == GatewayState.recentLimit)
        #expect(s.recent.first?.url == "https://s3.ru/new")
        #expect(s.recent.filter { $0.domain.ascii == "s3.ru" }.count == 1)
    }
}

@Suite struct PACTests {
    @Test func routesListedDomainsThroughSocks() throws {
        let pac = PAC.script(for: [try Domain(parsing: "надальнийвосток.рф")], socksPort: 1088)
        #expect(pac.contains("\"xn--80aaggvgieoeoa2bo7l.xn--p1ai\""))
        #expect(pac.contains("SOCKS5 127.0.0.1:1088"))
        #expect(pac.contains("return \"DIRECT\""))
    }

    @Test func emptyListIsValid() {
        let pac = PAC.script(for: [], socksPort: 1088)
        #expect(pac.contains("var ROUTED = ["))
    }
}

@Suite struct StatusTests {
    @Test func failuresEscalateToDown() {
        var m = StatusMachine(status: .ok(latencyMs: 50))
        m = m.next(isOn: true, latencyMs: nil)
        #expect(m.status == .reconnecting)
        m = m.next(isOn: true, latencyMs: nil).next(isOn: true, latencyMs: nil)
        #expect(m.status == .down)
        m = m.next(isOn: true, latencyMs: 40)
        #expect(m == StatusMachine(status: .ok(latencyMs: 40)))
        #expect(StatusMachine(status: .down, failures: 9).next(isOn: false, latencyMs: nil).status == .off)
    }

    @Test func notifiesOnlyOnMeaningfulTransitions() {
        #expect(StatusMachine.notification(from: .reconnecting, to: .down) != nil)
        #expect(StatusMachine.notification(from: .down, to: .down) == nil)
        #expect(StatusMachine.notification(from: .down, to: .ok(latencyMs: 1)) == "Туннель восстановлен")
        #expect(StatusMachine.notification(from: .reconnecting, to: .ok(latencyMs: 1)) == nil)
    }
}

@Suite struct MiscTests {
    @Test func presetsAllParse() {
        for preset in Presets.all { #expect(preset.domains.count == preset.rawDomains.count, "\(preset.id)") }
    }

    @Test func presetEnabledWhenAllDomainsPresent() {
        let p = Presets.all[0]
        #expect(!p.isEnabled(in: GatewayState()))
        #expect(p.isEnabled(in: GatewayState(always: p.domains)))
    }

    @Test func parsesNetworkServices() {
        let out = "An asterisk (*) denotes that a network service is disabled.\nWi-Fi\n*USB LAN\niPhone USB\n"
        #expect(SystemProxy.parseServices(out) == ["Wi-Fi", "iPhone USB"])
    }

    @Test func normalizesURLs() throws {
        #expect(try Gateway.normalizedURL("gosuslugi.ru") == "https://gosuslugi.ru")
        #expect(try Gateway.normalizedURL("http://a.ru/x") == "http://a.ru/x")
        #expect(throws: GatewayError.self) { try Gateway.normalizedURL("ftp://a.ru") }
    }

    @Test func storeSavesStateAndPac() throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: tmp) }
        let paths = AppPaths(support: tmp, launchAgents: tmp, logs: tmp, appBundle: tmp)
        let store = StateStore(paths: paths)
        #expect(try store.load() == GatewayState())
        let state = GatewayState(always: [try Domain(parsing: "a.ru")])
        try store.save(state)
        #expect(try store.load() == state)
        #expect(try readText(paths.pacFile).contains("\"a.ru\""))
    }

    @Test func storeReportsCorruptedFile() throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: tmp) }
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        let paths = AppPaths(support: tmp, launchAgents: tmp, logs: tmp, appBundle: tmp)
        try Data("{oops".utf8).write(to: paths.stateFile)
        #expect(throws: StoreError.self) { try StateStore(paths: paths).load() }
    }

    @Test func tunnelAgentUsesConfiguredServer() throws {
        let server = try ServerConfig(parsing: "deploy@vpn.example.org:2222")
        let plist = Agents.tunnel(server: server).plist(logsDir: URL(fileURLWithPath: "/tmp"))
        let args = plist["ProgramArguments"] as? [String] ?? []
        #expect(plist["KeepAlive"] as? Bool == true)
        #expect(args.contains("127.0.0.1:1088"))
        #expect(Array(args.suffix(2)) == ["--", "deploy@vpn.example.org"])
        #expect(args.contains("2222"))
    }
}

@Suite struct ServerConfigTests {
    @Test func parsesSpecWithAndWithoutPort() throws {
        let a = try ServerConfig(parsing: "root@Example.org")
        #expect(a.host == "example.org" && a.port == 22 && a.user == "root" && a.title == "Москва")
        let b = try ServerConfig(parsing: " ops@10.0.0.5:47000 ", title: "Питер")
        #expect(b.port == 47000 && b.title == "Питер" && b.destination == "ops@10.0.0.5")
    }

    @Test func rejectsInjectionAndGarbage() {
        #expect(throws: ServerConfigError.self) { try ServerConfig(parsing: "root@-oProxyCommand=evil") }
        #expect(throws: ServerConfigError.self) { try ServerConfig(parsing: "-oX@host.ru") }
        #expect(throws: ServerConfigError.self) { try ServerConfig(parsing: "root@host ru") }
        #expect(throws: ServerConfigError.self) { try ServerConfig(parsing: "host.ru") }
        #expect(throws: ServerConfigError.self) { try ServerConfig(parsing: "root@host.ru:0") }
        #expect(throws: ServerConfigError.self) { try ServerConfig(parsing: "root@host.ru:abc") }
        #expect(throws: ServerConfigError.self) { try ServerConfig(host: "a.ru", user: "рут") }
    }

    @Test func emptyTitleFallsBackToDefault() throws {
        #expect(try ServerConfig(host: "a.ru", user: "u", title: "  ").title == ServerConfig.defaultTitle)
    }

    @Test func storeRoundTripAndMissingFile() throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: tmp) }
        let store = ServerStore(paths: AppPaths(support: tmp, launchAgents: tmp, logs: tmp, appBundle: tmp))
        #expect(try store.load() == nil)
        let config = try ServerConfig(parsing: "u@a.ru:2200", title: "Тест")
        try store.save(config)
        #expect(try store.load() == config)
    }

    @Test func storeRejectsTamperedFile() throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: tmp) }
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        let paths = AppPaths(support: tmp, launchAgents: tmp, logs: tmp, appBundle: tmp)
        try Data(#"{"host":"-oProxyCommand=x","user":"root"}"#.utf8).write(to: paths.serverFile)
        #expect(throws: StoreError.self) { try ServerStore(paths: paths).load() }
    }
}
