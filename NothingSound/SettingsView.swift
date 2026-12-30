import SwiftUI

struct SettingsView: View {
    @Binding var darkTheme: Bool
    @Environment(\.nTheme) private var theme
    @EnvironmentObject private var api: SoundCloudAPI
    @State private var clientID = ""
    @State private var clientSecret = ""
    @State private var testing = false
    @State private var status: String?
    @State private var statusIsError = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                AppHeader(theme: theme)
                    .padding(.top, 8)
                MonoLabel(text: "Настройки", size: 13, color: theme.muted)

                appearanceCard
                aboutCard
                apiCard
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 120)
        }
        .background(theme.bg)
        .onAppear {
            clientID = api.savedClientID
        }
    }

    private var apiCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                SectionLabel(text: "SoundCloud API · необязательно", theme: theme)
                Spacer()
                HStack(spacing: 6) {
                    Circle()
                        .fill(api.hasCredentials ? Color.green : theme.muted)
                        .frame(width: 8, height: 8)
                    MonoLabel(text: api.hasCredentials ? "ключи сохранены" : "без ключей всё работает",
                              size: 10, color: theme.muted)
                }
            }
            Text("Приложение работает без ключей: каталог полных треков и хиты-превью уже на главной. Ключи нужны только для поиска внутри SoundCloud через его официальный API. Если захочешь: soundcloud.com/you/apps — зарегистрируй приложение (сейчас это доступно на тарифе Artist Pro), скопируй Client ID и Client Secret сюда. Ключи хранятся только в Keychain на этом телефоне.")
                .font(.system(size: 13))
                .foregroundStyle(theme.muted)
            if let url = URL(string: "https://soundcloud.com/you/apps") {
                Link(destination: url) {
                    HStack(spacing: 6) {
                        MonoLabel(text: "soundcloud.com/you/apps", color: theme.red)
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(theme.red)
                    }
                }
            }

            field(title: "Client ID", text: $clientID, secure: false)
            field(title: "Client Secret", text: $clientSecret, secure: true,
                  hint: api.hasCredentials && clientSecret.isEmpty
                      ? "Секрет уже сохранён — оставь пустым, чтобы не менять" : nil)

            PillButton(title: testing ? "Проверяю…" : "Сохранить и проверить",
                       icon: "checkmark", filled: true, red: true, theme: theme) {
                saveAndTest()
            }
            .disabled(testing)
            .opacity(testing ? 0.6 : 1)

            if let status {
                Text(status)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(statusIsError ? theme.red : Color.green)
            }

            if api.hasCredentials {
                Button(role: .destructive) {
                    api.deleteCredentials()
                    clientID = ""
                    clientSecret = ""
                    status = "Ключи удалены с устройства."
                    statusIsError = false
                } label: {
                    MonoLabel(text: "Удалить ключи", color: theme.red)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(theme.surface))
    }

    private func field(title: String, text: Binding<String>, secure: Bool, hint: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            MonoLabel(text: title, size: 10, color: theme.muted)
            Group {
                if secure {
                    SecureField(title, text: text)
                } else {
                    TextField(title, text: text)
                }
            }
            .font(.system(size: 14, design: .monospaced))
            .foregroundStyle(theme.text)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .padding(.horizontal, 16)
            .frame(height: 50)
            .background(Capsule().fill(theme.surface2))
            if let hint {
                Text(hint)
                    .font(.system(size: 11))
                    .foregroundStyle(theme.muted)
            }
        }
    }

    private func saveAndTest() {
        let id = clientID.trimmingCharacters(in: .whitespacesAndNewlines)
        var secret = clientSecret.trimmingCharacters(in: .whitespacesAndNewlines)
        if secret.isEmpty, api.hasCredentials {
            secret = Keychain.get("client_secret") ?? ""
        }
        guard !id.isEmpty, !secret.isEmpty else {
            status = "Введи оба ключа: Client ID и Client Secret."
            statusIsError = true
            return
        }
        api.saveCredentials(clientID: id, clientSecret: secret)
        testing = true
        status = nil
        Task {
            do {
                try await api.testConnection()
                status = "Подключено. Поиск внутри SoundCloud работает."
                statusIsError = false
                clientSecret = ""
                hapticSuccess()
            } catch {
                status = (error as? LocalizedError)?.errorDescription
                    ?? "Не удалось подключиться."
                statusIsError = true
            }
            testing = false
        }
    }

    private var appearanceCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionLabel(text: "Внешний вид", theme: theme)
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Тёмная тема")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(theme.text)
                    MonoLabel(text: darkTheme ? "чёрный · Nothing" : "белый · Nothing",
                              size: 10, color: theme.muted)
                }
                Spacer()
                NToggle(isOn: $darkTheme, theme: theme)
            }
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(theme.surface))
    }

    private var aboutCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(text: "О приложении", theme: theme)
            Text("Nothing Sound 1.1.0 — музыкальный сервис в стиле Nothing UI, работает без ключей: каталог полных треков Audius, хиты-превью Deezer по 30 секунд и ссылки SoundCloud через официальный плеер. Необязательно: свои ключи SoundCloud API добавляют поиск внутри SoundCloud. Избранное, история и плейлисты хранятся локально, музыка играет в фоне.")
                .font(.system(size: 13))
                .foregroundStyle(theme.muted)
            MonoLabel(text: "com.tima.nothingsound", size: 10, color: theme.faint)
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(theme.surface))
    }
}
