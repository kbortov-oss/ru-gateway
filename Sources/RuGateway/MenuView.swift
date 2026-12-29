import AppKit
import GatewayCore
import SwiftUI

struct MenuView: View {
    @ObservedObject var model: GatewayModel
    @State private var input = ""
    @FocusState private var inputFocused: Bool

    private static let width: CGFloat = 340
    private static let listMaxHeight: CGFloat = 168

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            StatusHeader(status: model.status, server: model.server, isBusy: model.isBusy)
            Divider()
            linkInput
            if let host = model.currentHost {
                Divider()
                currentTab(host)
            }
            Divider()
            lists
            Divider()
            footer
        }
        .frame(width: Self.width)
        .onAppear(perform: opened)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in opened() }
    }

    // MARK: ссылка

    private var linkInput: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("вставь ссылку…", text: $input)
                .textFieldStyle(.plain)
                .font(.system(size: 14))
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.06)))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(
                    inputFocused ? Color.accentColor.opacity(0.7) : Color.primary.opacity(0.1)
                ))
                .focused($inputFocused)
                .onSubmit(openOnce)
            HStack(spacing: 8) {
                Button(action: openOnce) { Label("Открыть", systemImage: "arrow.up.right.square") }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                Button(action: addAlways) { Label("Всегда через шлюз", systemImage: "pin") }
                    .buttonStyle(.bordered)
                    .keyboardShortcut(.return, modifiers: .command)
                Spacer()
            }
            .controlSize(.small)
            .disabled(input.trimmingCharacters(in: .whitespaces).isEmpty || model.isBusy)
            Text("⏎ один раз  ·  ⌘⏎ всегда")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
            if let message = model.message {
                Text(message)
                    .font(.system(size: 11))
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
    }

    private func currentTab(_ host: String) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                SectionLabel("Текущая вкладка")
                Text(IDNA.toUnicode(host)).font(.system(size: 13, weight: .medium)).lineLimit(1)
            }
            Spacer()
            Toggle("Через шлюз", isOn: Binding(
                get: { model.currentRouted },
                set: { _ in model.toggleCurrentTab() }
            ))
            .toggleStyle(.switch)
            .controlSize(.small)
            .disabled(model.isBusy)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    // MARK: списки

    private var lists: some View {
        VStack(alignment: .leading, spacing: 4) {
            DisclosureGroup {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(model.state.always, id: \.self) { domain in
                            HoverRow(title: domain.display, trailingIcon: "xmark", help: "Убрать из списка") {
                                model.remove(domain)
                            }
                        }
                    }
                }
                .frame(maxHeight: Self.listMaxHeight)
            } label: {
                SectionLabel("Всегда через шлюз (\(model.state.always.count))")
            }
            DisclosureGroup {
                VStack(spacing: 0) {
                    ForEach(model.state.recent, id: \.self) { entry in
                        HoverRow(title: entry.domain.display, trailingIcon: "arrow.up.right", help: entry.url) {
                            model.open(entry.url)
                        }
                    }
                }
            } label: {
                SectionLabel("Недавние")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var footer: some View {
        HStack(spacing: 12) {
            Button {
                model.setOn(!model.isOn)
            } label: {
                Label(model.isOn ? "Выключить шлюз" : "Включить шлюз", systemImage: "power")
            }
            .disabled(model.isBusy)
            Spacer()
            Button("Настройки…") { SettingsWindow.show(model: model) }
            Button("Выйти") { NSApp.terminate(nil) }
        }
        .buttonStyle(.borderless)
        .font(.system(size: 12))
        .padding(12)
    }

    // MARK: действия

    private func opened() {
        model.menuOpened()
        if input.isEmpty, let clip = Self.linkFromClipboard() { input = clip }
        inputFocused = true
    }

    /// Подставляем буфер, только если там одна ссылка без пробелов, а не произвольный текст.
    private static func linkFromClipboard() -> String? {
        guard let raw = NSPasteboard.general.string(forType: .string) else { return nil }
        let clip = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let looksLikeLink = clip.count < 2048 && clip.contains(".")
            && !clip.contains(where: { $0.isWhitespace || $0.isNewline })
        guard looksLikeLink, (try? Domain(parsing: clip)) != nil else { return nil }
        return clip
    }

    private func openOnce() {
        guard !input.isEmpty else { return }
        model.open(input) { input = "" }
    }

    private func addAlways() {
        guard !input.isEmpty else { return }
        model.addAlways(input) { input = "" }
    }
}

// MARK: детали

private struct StatusHeader: View {
    let status: GatewayStatus
    let server: ServerConfig?
    let isBusy: Bool

    private var title: String { server.map { "Шлюз · \($0.title)" } ?? "Шлюз" }
    private var subtitle: String { server == nil ? "сервер не настроен — открой настройки" : status.title }

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(Color(nsColor: StatusIcon.color(for: status)).opacity(0.25)).frame(width: 18, height: 18)
                Circle().fill(Color(nsColor: StatusIcon.color(for: status))).frame(width: 8, height: 8)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 14, weight: .semibold))
                Text(subtitle).font(.system(size: 11).monospacedDigit()).foregroundStyle(.secondary)
            }
            Spacer()
            if isBusy { ProgressView().controlSize(.small) }
        }
        .padding(12)
        .animation(.easeInOut(duration: 0.25), value: status)
    }
}

private struct SectionLabel: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 10, weight: .semibold))
            .tracking(0.6)
            .foregroundStyle(.secondary)
    }
}

private struct HoverRow: View {
    let title: String
    let trailingIcon: String
    let help: String
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            HStack {
                Text(title).font(.system(size: 12)).lineLimit(1)
                Spacer()
                Image(systemName: trailingIcon)
                    .font(.system(size: 10, weight: .semibold))
                    .opacity(hovered ? 1 : 0.35)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(hovered ? 0.08 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
        .onHover { hovered = $0 }
    }
}
