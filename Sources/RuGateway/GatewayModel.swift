import AppKit
import GatewayCore

/// Состояние значка и все действия меню. Тяжёлая работа (launchctl, networksetup, curl) — в фоне.
@MainActor
final class GatewayModel: ObservableObject {
    static let shared = GatewayModel()

    private static let reloadDelay: Duration = .milliseconds(700)

    @Published private(set) var state = GatewayState()
    @Published private(set) var machine = StatusMachine()
    @Published private(set) var currentHost: String?
    @Published private(set) var launchAtLogin = false
    @Published private(set) var server: ServerConfig?
    @Published private(set) var isBusy = false
    @Published var message: String?

    let gateway = Gateway.standard
    let browser = BrowserBridge()
    private var timer: Timer?
    private var isProbing = false

    var status: GatewayStatus { machine.status }
    var isOn: Bool { status != .off }
    var currentRouted: Bool { currentHost.map { state.routes(host: $0) } ?? false }

    func start() {
        reload()
        launchAtLogin = gateway.isLaunchAtLogin()
        Notifier.requestAuthorization()
        if server == nil {
            SettingsWindow.show(model: self)
        } else if gateway.isInstalled() {
            Task { await probe() }
        } else {
            run({ try $0.turnOn(); try $0.setLaunchAtLogin(true) })
        }
        timer = Timer.scheduledTimer(withTimeInterval: Config.probeIntervalSeconds, repeats: true) { _ in
            Task { @MainActor in await GatewayModel.shared.probe() }
        }
    }

    func menuOpened() {
        reload()
        launchAtLogin = gateway.isLaunchAtLogin()
        refreshCurrentTab()
        Task { await probe() }
    }

    // MARK: действия меню

    func open(_ input: String, onSuccess: (() -> Void)? = nil) {
        run({ _ = try $0.open(input) }, onSuccess: onSuccess)
    }

    func addAlways(_ input: String, onSuccess: (() -> Void)? = nil) {
        guard let domain = parse(input) else { return }
        run({ gateway in
            try gateway.update { $0.adding([domain]) }
            _ = try gateway.open(input)
        }, onSuccess: onSuccess)
    }

    func remove(_ domain: Domain) {
        run({ try $0.update { $0.removing([domain]) } })
    }

    func setOn(_ on: Bool) {
        run({ on ? try $0.turnOn() : try $0.turnOff() })
    }

    func setPreset(_ preset: Preset, enabled: Bool) {
        let domains = preset.domains
        run({ try $0.update { enabled ? $0.adding(domains) : $0.removing(domains) } })
    }

    /// Сохранить сервер; при первой настройке сразу включить шлюз и автозапуск.
    func saveServer(spec: String, title: String, onSuccess: (() -> Void)? = nil) {
        let config: ServerConfig
        do {
            config = try ServerConfig(parsing: spec, title: title)
        } catch {
            message = error.localizedDescription
            return
        }
        let firstSetup = !gateway.isInstalled()
        run({ gateway in
            try gateway.setServer(config)
            if firstSetup {
                try gateway.turnOn()
                try gateway.setLaunchAtLogin(true)
            }
        }, onSuccess: { [weak self] in
            self?.launchAtLogin = self?.gateway.isLaunchAtLogin() ?? false
            onSuccess?()
        })
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        run({ try $0.setLaunchAtLogin(enabled) }, onSuccess: { [weak self] in self?.launchAtLogin = enabled })
    }

    /// Галочка «Через шлюз» для открытой вкладки (и горячая клавиша ⌥⌘M).
    func toggleCurrentTab(announce: Bool = false) {
        refreshCurrentTab()
        guard let host = currentHost, let domain = parse(host) else {
            if announce { Notifier.post("Открой сайт в Safari или Chrome, потом нажми ⌥⌘M") }
            return
        }
        let routed = currentRouted
        let covering = state.covering(host: host)
        run({ gateway in
            try gateway.update { routed ? $0.removing(covering) : $0.adding([domain]) }
        }, onSuccess: { [weak self] in
            if announce {
                Notifier.post(routed ? "\(domain.display) теперь напрямую" : "\(domain.display) теперь через шлюз")
            }
            Task {
                try? await Task.sleep(for: Self.reloadDelay)
                self?.browser.reload()
            }
        })
    }

    // MARK: служебное

    func probe() async {
        guard !isProbing else { return }
        isProbing = true
        defer { isProbing = false }
        let gateway = self.gateway
        let (on, latency) = await Task.detached { () -> (Bool, Int?) in
            let on = gateway.isOn()
            return (on, on ? Probe.latencyMs() : nil)
        }.value
        let old = machine.status
        machine = machine.next(isOn: on, latencyMs: latency)
        if let text = StatusMachine.notification(from: old, to: machine.status) { Notifier.post(text) }
    }

    private func reload() {
        do {
            state = try gateway.load()
            server = try gateway.server()
        } catch {
            message = error.localizedDescription
        }
    }

    private func refreshCurrentTab() {
        currentHost = browser.currentURL().flatMap { try? Domain(parsing: $0) }?.ascii
    }

    private func parse(_ input: String) -> Domain? {
        do {
            return try Domain(parsing: input)
        } catch {
            message = error.localizedDescription
            return nil
        }
    }

    private func run(_ work: @escaping @Sendable (Gateway) throws -> Void, onSuccess: (() -> Void)? = nil) {
        isBusy = true
        message = nil
        let gateway = self.gateway
        Task {
            let failure = await Task.detached { () -> String? in
                do {
                    try work(gateway)
                    return nil
                } catch {
                    NSLog("RuGateway: %@", String(describing: error))
                    return error.localizedDescription
                }
            }.value
            isBusy = false
            reload()
            if let failure { message = failure } else { onSuccess?() }
            await probe()
        }
    }
}
