import AppKit
import SwiftUI

/// Окно настроек вручную: штатный SettingsLink у приложений без Dock часто не открывает окно.
@MainActor
enum SettingsWindow {
    private static var window: NSWindow?

    static func show(model: GatewayModel) {
        let window = self.window ?? make(model: model)
        self.window = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    private static func make(model: GatewayModel) -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(model: model)))
        window.title = "Шлюз — настройки"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.setContentSize(window.contentViewController?.view.fittingSize ?? .zero)
        window.center()
        return window
    }
}
