import GatewayCore
import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: GatewayModel

    private static let width: CGFloat = 480
    private static let height: CGFloat = 780

    var body: some View {
        Form {
            ServerSection(model: model)
            Section {
                Toggle("Запускать при входе в систему", isOn: Binding(
                    get: { model.launchAtLogin },
                    set: { model.setLaunchAtLogin($0) }
                ))
            }
            Section("Готовые наборы") {
                ForEach(Presets.all) { preset in
                    Toggle(isOn: Binding(
                        get: { preset.isEnabled(in: model.state) },
                        set: { model.setPreset(preset, enabled: $0) }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(preset.title)
                            Text(preset.domains.map(\.display).joined(separator: ", "))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            Section("Как ещё открыть через шлюз") {
                Text("⌥⌘M — текущая вкладка Safari или Chrome через шлюз и обратно")
                Text("Raycast: «Через шлюз» и ссылка")
                Text("Терминал: rugw open <ссылка>, rugw add <ссылка>")
            }
            Section("Сертификаты госсайтов") {
                Text("""
                У части государственных сайтов сертификат российского центра Минцифры. \
                Браузер покажет предупреждение: «Дополнительные» → «Перейти на сайт». \
                Ставить этот сертификат в систему не стоит: он дал бы возможность подменять любой трафик.
                """)
                .font(.callout)
                .foregroundStyle(.secondary)
            }
            if let message = model.message {
                Text(message).foregroundStyle(.red)
            }
        }
        .formStyle(.grouped)
        .frame(width: Self.width, height: Self.height)
    }
}

/// Свой SSH-сервер: адрес вводит пользователь, вход только по ключу.
private struct ServerSection: View {
    @ObservedObject var model: GatewayModel
    @State private var spec = ""
    @State private var title = ""
    @State private var saved = false

    var body: some View {
        Section {
            TextField("Сервер", text: $spec, prompt: Text("user@host или user@host:порт"))
            TextField("Название", text: $title, prompt: Text(ServerConfig.defaultTitle))
            HStack {
                Text(model.server == nil ? "Не настроен" : model.status.title)
                    .foregroundStyle(.secondary)
                Spacer()
                if saved { Text("Сохранено").foregroundStyle(.green) }
                Button("Сохранить и подключить") {
                    model.saveServer(spec: spec, title: title) { saved = true }
                }
                .buttonStyle(.borderedProminent)
                .disabled(spec.trimmingCharacters(in: .whitespaces).isEmpty || model.isBusy)
            }
        } header: {
            Text("Сервер")
        } footer: {
            Text("Подойдёт любой сервер с SSH в нужной стране. Вход должен работать по ключу без пароля: проверь в Терминале «ssh user@host».")
                .foregroundStyle(.secondary)
        }
        .onAppear(perform: fill)
    }

    private func fill() {
        guard let server = model.server, spec.isEmpty else { return }
        spec = server.port == ServerConfig.defaultPort ? server.destination : "\(server.destination):\(server.port)"
        title = server.title
    }
}
