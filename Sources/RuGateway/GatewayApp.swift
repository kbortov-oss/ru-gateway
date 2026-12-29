import AppKit
import Carbon
import GatewayCore
import SwiftUI

struct GatewayApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var model = GatewayModel.shared

    var body: some Scene {
        MenuBarExtra {
            MenuView(model: model)
        } label: {
            Image(nsImage: StatusIcon.image(for: model.status))
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let keyM: UInt32 = 46
    private var hotKey: HotKey?

    func applicationDidFinishLaunching(_ notification: Notification) {
        GatewayModel.shared.start()
        hotKey = HotKey(keyCode: Self.keyM, modifiers: UInt32(cmdKey | optionKey)) {
            MainActor.assumeIsolated { GatewayModel.shared.toggleCurrentTab(announce: true) }
        }
        if hotKey == nil { NSLog("RuGateway: не удалось занять ⌥⌘M, клавиша уже используется") }
    }

    /// Ссылки вида rugw://open?url=… и rugw://add?url=… (из ярлыков и меню «Поделиться»).
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls { handle(url) }
    }

    private func handle(_ url: URL) {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        if url.scheme == "rugw", url.host == "settings" { return SettingsWindow.show(model: GatewayModel.shared) }
        guard url.scheme == "rugw", let target = items.first(where: { $0.name == "url" })?.value else { return }
        switch url.host {
        case "add": GatewayModel.shared.addAlways(target)
        default: GatewayModel.shared.open(target)
        }
    }
}
