// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
import SwiftUI

/// App settings: the interface language (English by default) and what this build is.
struct SettingsView: View {
    @EnvironmentObject var model: PatcherModel
    @State private var versionTaps: [Date] = []
    @State private var betaLogin = false

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                HStack {
                    Text(T("Настройки")).font(Font2.rounded(28, .bold)).foregroundColor(Palette.text)
                    Spacer()
                }
                .padding(.top, 20)
                .padding(.horizontal, 4)

                languageCard
                logCard
                aboutCard
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 96)
        }
    }

    private var languageCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                SparkIcon(systemName: "globe", size: 34)
                Text(T("Язык приложения")).font(Font2.rounded(17, .semibold)).foregroundColor(Palette.text)
                Spacer()
            }
            VStack(spacing: 0) {
                ForEach(AppLanguage.allCases) { lang in
                    Button {
                        guard lang != model.language else { return }
                        Haptics.selection()
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { model.language = lang }
                    } label: {
                        HStack {
                            Text(lang.nativeName).font(Font2.rounded(16)).foregroundColor(Palette.text)
                            Spacer()
                            if lang == model.language {
                                Image(systemName: "checkmark").font(.system(size: 15, weight: .bold)).foregroundColor(Palette.sky)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 13)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if lang != AppLanguage.allCases.last {
                        Divider().overlay(Color.white.opacity(0.06)).padding(.leading, 14)
                    }
                }
            }
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Palette.surface2))
            Text(T("Списки изменений мода показываются на этом языке, если у версии есть перевод; иначе — по-русски."))
                .font(Font2.rounded(12)).foregroundColor(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .card()
    }

    @State private var sharingLog = false

    /// 1.2.2: the build log is no longer in «Файлы» (the patcher has no visible folder now): it is sent from here.
    private var logCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                SparkIcon(systemName: "doc.text.magnifyingglass", size: 34)
                Text(T("Журнал сборки")).font(Font2.rounded(17, .semibold)).foregroundColor(Palette.text)
                Spacer()
            }
            Text(T("Время каждого шага последних сборок. Пришли его, если сборка зависла или упала."))
                .font(Font2.rounded(12)).foregroundColor(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
            if FileManager.default.fileExists(atPath: BuildLog.url.path) {
                Button { sharingLog = true } label: { Label(T("Поделиться"), systemImage: "square.and.arrow.up") }
                    .buttonStyle(SecondaryButtonStyle())
                    .sheet(isPresented: $sharingLog) { ShareSheet(items: [BuildLog.url]) }
            } else {
                Text(T("Пока пусто: журнал появится после первой сборки."))
                    .font(Font2.rounded(12)).foregroundColor(Palette.muted)
            }
        }
        .card()
    }

    private var aboutCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Hidden door to the beta channel: 7 taps on the version within 3 seconds.
            row(T("Версия Sky Patcher"), Self.appVersion)
                .contentShape(Rectangle())
                .onTapGesture {
                    let now = Date()
                    versionTaps = versionTaps.filter { now.timeIntervalSince($0) < 3 } + [now]
                    if versionTaps.count >= 7 {
                        versionTaps = []
                        Haptics.success()
                        betaLogin = true
                    }
                }
            row(T("Сервер обновлений"), ReleaseSource.slug)
        }
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Palette.surface2))
        .card()
        .sheet(isPresented: $betaLogin) { BetaLoginSheet().environmentObject(model) }
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack {
            Text(k).font(Font2.rounded(14)).foregroundColor(Palette.muted)
            Spacer()
            Text(v).font(Font2.rounded(14, .medium)).foregroundColor(Palette.text)
                .lineLimit(1).truncationMode(.middle)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }

    static var appVersion: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "\(v) (\(b))"
    }
}
