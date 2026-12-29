import AppKit
import Carbon
import GatewayCore
import UserNotifications

/// Какой сайт открыт в Safari или Chrome и как его перезагрузить (через AppleScript).
@MainActor
final class BrowserBridge {
    enum Browser: String {
        case safari = "com.apple.Safari"
        case chrome = "com.google.Chrome"

        var urlScript: String {
            switch self {
            case .safari: return "tell application \"Safari\" to get URL of front document"
            case .chrome: return "tell application \"Google Chrome\" to get URL of active tab of front window"
            }
        }

        var reloadScript: String {
            switch self {
            case .safari: return "tell application \"Safari\" to set URL of front document to (URL of front document)"
            case .chrome: return "tell application \"Google Chrome\" to reload active tab of front window"
            }
        }
    }

    private(set) var last: Browser?
    private var observer: NSObjectProtocol?

    init() {
        last = NSWorkspace.shared.frontmostApplication?.bundleIdentifier.flatMap(Browser.init(rawValue:))
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let id = app?.bundleIdentifier
            MainActor.assumeIsolated { self?.activated(id) }
        }
    }

    /// Наше меню не считается: запоминаем последнее приложение до него.
    private func activated(_ bundleID: String?) {
        guard bundleID != Bundle.main.bundleIdentifier else { return }
        last = bundleID.flatMap(Browser.init(rawValue:))
    }

    func currentURL() -> String? { last.flatMap { run($0.urlScript) } }

    func reload() {
        if let last { _ = run(last.reloadScript) }
    }

    private func run(_ source: String) -> String? {
        var error: NSDictionary?
        let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
        if let error {
            NSLog("RuGateway AppleScript: %@", error)
            return nil
        }
        return result?.stringValue
    }
}

/// Глобальная горячая клавиша через Carbon: не требует разрешения «Универсальный доступ».
final class HotKey {
    private static let signature: OSType = 0x5255_4757 // "RUGW"
    private var ref: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let action: () -> Void

    init?(keyCode: UInt32, modifiers: UInt32, action: @escaping () -> Void) {
        self.action = action
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let context = Unmanaged.passUnretained(self).toOpaque()
        let installed = InstallEventHandler(GetApplicationEventTarget(), { _, _, userData in
            guard let userData else { return noErr }
            let hotKey = Unmanaged<HotKey>.fromOpaque(userData).takeUnretainedValue()
            DispatchQueue.main.async { hotKey.action() }
            return noErr
        }, 1, &spec, context, &handler)
        guard installed == noErr else { return nil }
        let id = EventHotKeyID(signature: Self.signature, id: 1)
        guard RegisterEventHotKey(keyCode, modifiers, id, GetApplicationEventTarget(), 0, &ref) == noErr else {
            return nil
        }
    }

    deinit {
        if let ref { UnregisterEventHotKey(ref) }
        if let handler { RemoveEventHandler(handler) }
    }
}

enum Notifier {
    static func requestAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert]) { granted, error in
            if let error { NSLog("RuGateway уведомления: %@", error.localizedDescription) }
            if !granted { NSLog("RuGateway: уведомления не разрешены") }
        }
    }

    static func post(_ text: String) {
        let content = UNMutableNotificationContent()
        content.title = "Шлюз"
        content.body = text
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request) { error in
            if let error { NSLog("RuGateway уведомление не ушло: %@", error.localizedDescription) }
        }
    }
}

enum StatusIcon {
    private static let symbol = "globe.europe.africa.fill"
    private static let pointSize: CGFloat = 15

    static func color(for status: GatewayStatus) -> NSColor {
        switch status {
        case .off: return .secondaryLabelColor
        case .ok: return .systemGreen
        case .reconnecting: return .systemYellow
        case .down: return .systemRed
        }
    }

    static func image(for status: GatewayStatus) -> NSImage {
        let size = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .regular)
        guard let base = NSImage(systemSymbolName: symbol, accessibilityDescription: "Шлюз") else {
            return NSImage()
        }
        if status == .off {
            let image = base.withSymbolConfiguration(size) ?? base
            image.isTemplate = true
            return image
        }
        let config = size.applying(NSImage.SymbolConfiguration(paletteColors: [color(for: status)]))
        let image = base.withSymbolConfiguration(config) ?? base
        image.isTemplate = false
        return image
    }
}
