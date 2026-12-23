// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
import SwiftUI
import UIKit

/// 1.3.0 (owner 26.11, the reference store's settings): groups of rows with a round icon, a title, a line under it and a
/// switch or an arrow. Language, the certificate, updates, storage, the account, the beta channel, the log, about.
struct SettingsView: View {
    @EnvironmentObject var model: PatcherModel
    @EnvironmentObject var account: AccountStore
    @State private var sharingLog = false
    @State private var notify = UpdateNotifier.enabled
    @State private var used: Int64 = 0
    @State private var confirmClear = false
    @State private var open: Tab?
    @State private var languageOpen = false
    @State private var font = Typeface.chosen
    @State private var snack: String?

    var body: some View {
        Pushed(title: T("Настройки")) {
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    Group {
                    SettingsSection(T("Внешний вид"))
                    SettingsRow(icon: "character.bubble", title: T("Язык"), subtitle: model.language.nativeName, first: true) {
                        languageOpen = true
                    }
                    // 1.4.22 (owner 18.12): Nunito by default, the user's choice kept; it applies on the next launch
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 14) {
                            RowIcon(name: "textformat")
                            VStack(alignment: .leading, spacing: 2) {
                                Text(T("Шрифт")).font(Font2.rounded(17, .semibold)).foregroundColor(Palette.text)
                                Text(T("Nunito или системный SF Rounded")).font(Font2.rounded(14)).foregroundColor(Palette.muted)
                            }
                        }
                        SegmentedButtons(items: Typeface.allCases.map { .init(value: $0, title: $0.title) }, selection: $font)
                    }
                    .settingsRowBackground(first: false, last: true)
                    .onChange(of: font) { f in
                        Typeface.chosen = f
                        snack = f == Typeface.current ? nil : T("Шрифт сменится, когда SkyStore откроется снова.")
                    }

                    SettingsSection(T("Подпись"))
                    SettingsRow(icon: "checkmark.seal", title: T("Сертификат"),
                                subtitle: model.identity.map { $0.provision.teamName } ?? T("Не добавлен"), first: true, last: true) {
                        open = .signing
                    }

                    SettingsSection(T("Обновления"))
                    SettingsToggleRow(icon: "bell", title: T("Уведомлять о новых версиях"),
                                      subtitle: T("SkyStore иногда проверяет, не вышла ли новая версия"), isOn: $notify, first: true)
                        .onChange(of: notify) { UpdateNotifier.enabled = $0 }
                    SettingsRow(icon: "arrow.clockwise", title: model.isLoadingFeed ? T("Ищу…") : T("Проверить сейчас"),
                                subtitle: model.updateCheckResult, last: true, chevron: false) {
                        Task { await model.checkForUpdates() }
                    }
                    SelfUpdateSection()

                    Group {
                    SettingsSection(T("Бета"))
                    SettingsRow(icon: "flask", title: T("Бета-версии"),
                                subtitle: model.betaRole != nil ? T("Сборки до выхода в открытый доступ") : T("Закрыта"), first: true, last: true) {
                        open = .beta
                    }
                    }

                    }
                    Group {
                    SettingsSection(T("Хранилище"))
                    SettingsToggleRow(icon: "archivebox", title: T("Хранить скачанный TikTok"),
                                      subtitle: T("Тогда следующая сборка не будет качать его заново"), isOn: $model.keepTikTok, first: true)
                    SettingsRow(icon: "trash", title: T("Очистить скачанное"), subtitle: T("Занято %@", Format.bytes(used)),
                                last: true, chevron: false) {
                        if used > 0 && !model.phase.isBusy { confirmClear = true }
                    }

                    SettingsSection(T("Аккаунт"))
                    if let u = account.user {
                        Button { open = .account } label: {
                            HStack(spacing: 14) {
                                AvatarView(path: u.avatar, size: 44, fallback: u.handle)
                                VStack(alignment: .leading, spacing: 2) {
                                    NickText(text: u.nick, style: u.style, size: 17)
                                    Text("@\(u.handle)").font(Font2.rounded(14)).foregroundColor(Palette.muted)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundColor(Palette.muted)
                            }
                            .settingsRowBackground(first: true, last: true)
                        }
                        .buttonStyle(.plain)
                    } else {
                        SettingsRow(icon: "person.crop.circle", title: T("Войти через TikTok"), first: true, last: true) { open = .account }
                    }

                    }
                    Group {
                    SettingsSection(T("Помощь"))
                    SettingsRow(icon: "doc.text.magnifyingglass", title: T("Журнал сборки"),
                                subtitle: T("Пришли его, если сборка зависла или упала."), first: true, last: true, chevron: false) {
                        if FileManager.default.fileExists(atPath: BuildLog.url.path) { sharingLog = true }
                    }

                    if let d = StoreSettings.shared.config.donate?.url, let url = URL(string: d), url.scheme == "https" {
                        SettingsSection(T("Поддержка"))
                        SettingsRow(icon: "heart", title: T("Поддержать проект"), subtitle: T("Сбор на ЮMoney"), first: true, last: true) {
                            UIApplication.shared.open(url)
                        }
                    }

                    SettingsSection(T("О приложении"))
                    HStack(spacing: 14) {
                        RowIcon(name: "info.circle")
                        VStack(alignment: .leading, spacing: 2) {
                            Text("SkyStore \(Self.appVersion)").font(Font2.rounded(17, .semibold)).foregroundColor(Palette.text)
                            Text("@nebeesny · \(ReleaseSource.slug)").font(Font2.rounded(14)).foregroundColor(Palette.muted)
                        }
                        Spacer()
                    }
                    .settingsRowBackground(first: true, last: true)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
            }
        }
        .background(
            ZStack {
                NavigationLink(isActive: $languageOpen) { LanguageView() } label: { EmptyView() }
                NavigationLink(tag: Tab.beta, selection: $open) { Pushed(title: T("Бета")) { BetaHomeView(route: $open) } } label: { EmptyView() }
                NavigationLink(tag: Tab.signing, selection: $open) { Pushed(title: T("Сертификат")) { SigningView() } } label: { EmptyView() }
                NavigationLink(tag: Tab.account, selection: $open) { AccountView() } label: { EmptyView() }
            }
            .hidden()
        )
        .onAppear { used = model.downloadedSize() }
        .onChange(of: model.phase.kind) { _ in used = model.downloadedSize() }
        .snackbar($snack)
        .sheet(isPresented: $sharingLog) { ShareSheet(items: [BuildLog.url]) }
        .confirmationDialog(T("Удалить скачанный TikTok и мод?"), isPresented: $confirmClear, titleVisibility: .visible) {
            Button(T("Очистить"), role: .destructive) {
                model.clearDownloads()
                used = model.downloadedSize()
            }
        }
    }

    static var appVersion: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "\(v) (\(b))"
    }
}

struct SettingsSection: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title).font(Font2.rounded(15, .semibold)).foregroundColor(Palette.sky)
            .padding(.horizontal, 8).padding(.top, 18).padding(.bottom, 4)
            .accessibilityAddTraits(.isHeader)
    }
}

struct RowIcon: View {
    let name: String

    var body: some View {
        Image(systemName: name).font(.system(size: 18, weight: .semibold)).foregroundColor(Palette.text)
            .frame(width: 44, height: 44)
            .background(Circle().fill(Palette.surface2))
            .accessibilityHidden(true)
    }
}

extension View {
    /// Rows of one group sit 3 pt apart; the group's outer corners are rounder than the inner ones.
    func settingsRowBackground(first: Bool, last: Bool) -> some View {
        padding(.horizontal, 16).padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
            .background(
                UnevenRect(top: first ? 26 : 8, bottom: last ? 26 : 8).fill(Palette.surface)
            )
            .padding(.bottom, last ? 0 : -3)
    }
}

/// Rounded rectangle with its own top and bottom radius (iOS 15 has no UnevenRoundedRectangle).
struct UnevenRect: Shape {
    let top: CGFloat
    let bottom: CGFloat

    func path(in r: CGRect) -> Path {
        let t = min(top, r.height / 2), b = min(bottom, r.height / 2)
        var p = Path()
        p.move(to: CGPoint(x: r.minX + t, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - t, y: r.minY))
        p.addArc(center: CGPoint(x: r.maxX - t, y: r.minY + t), radius: t, startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - b))
        p.addArc(center: CGPoint(x: r.maxX - b, y: r.maxY - b), radius: b, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
        p.addLine(to: CGPoint(x: r.minX + b, y: r.maxY))
        p.addArc(center: CGPoint(x: r.minX + b, y: r.maxY - b), radius: b, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + t))
        p.addArc(center: CGPoint(x: r.minX + t, y: r.minY + t), radius: t, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        p.closeSubpath()
        return p
    }
}

struct SettingsRow: View {
    let icon: String
    let title: String
    var subtitle: String? = nil
    var first = false
    var last = false
    var chevron = true
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            HStack(spacing: 14) {
                RowIcon(name: icon)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(Font2.rounded(17, .semibold)).foregroundColor(Palette.text)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle).font(Font2.rounded(14)).foregroundColor(Palette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 8)
                if chevron {
                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundColor(Palette.muted)
                }
            }
            .settingsRowBackground(first: first, last: last)
            .ripple(UnevenRect(top: first ? 26 : 8, bottom: last ? 26 : 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct SettingsToggleRow: View {
    let icon: String
    let title: String
    var subtitle: String? = nil
    @Binding var isOn: Bool
    var first = false
    var last = false

    var body: some View {
        Toggle(isOn: $isOn) {
            HStack(spacing: 14) {
                RowIcon(name: icon)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(Font2.rounded(17, .semibold)).foregroundColor(Palette.text)
                    if let subtitle {
                        Text(subtitle).font(Font2.rounded(14)).foregroundColor(Palette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .tint(Palette.accent)
        .settingsRowBackground(first: first, last: last)
    }
}

struct LanguageView: View {
    @EnvironmentObject var model: PatcherModel

    var body: some View {
        Pushed(title: T("Язык")) {
            ScrollView {
                VStack(spacing: 6) {
                    ForEach(Array(AppLanguage.allCases.enumerated()), id: \.element) { i, lang in
                        Button {
                            guard lang != model.language else { return }
                            Haptics.selection()
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { model.language = lang }
                        } label: {
                            HStack {
                                Text(lang.nativeName).font(Font2.rounded(17, .semibold)).foregroundColor(Palette.text)
                                Spacer()
                                if lang == model.language {
                                    Image(systemName: "checkmark").font(.system(size: 16, weight: .bold)).foregroundColor(Palette.sky)
                                }
                            }
                            .settingsRowBackground(first: i == 0, last: i == AppLanguage.allCases.count - 1)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(lang == model.language ? .isSelected : [])
                    }
                }
                .padding(16)
            }
        }
    }
}

/// The account page (owner 26.11, the reference store's «Аккаунт»): signed out, what it is for and «Войти через TikTok»;
/// signed in, the profile, Telegram and «Выйти».
struct AccountView: View {
    @EnvironmentObject var account: AccountStore
    @EnvironmentObject var model: PatcherModel
    @State private var confirmLogout = false
    @State private var confirmUnlink = false
    @StateObject private var extras = ProfileExtras()   // 1.4.6: music and stickers, changed in SkyTok
    @State private var appsOpen = false
    @State private var moderationOpen = false
    @State private var moderator: String?
    @State private var waiting = 0

    var body: some View {
        Pushed(title: T("Аккаунт")) {
            ScrollView {
                if let u = account.user { signedIn(u) } else { signedOut }
            }
        }
        .task {
            await account.refresh()
            if let uid = account.user?.uid { await extras.load(uid) }
            if account.user != nil, let m = try? await StoreAPI.mine() { moderator = m.moderator; waiting = m.waiting ?? 0 }
        }
    }

    private var signedOut: some View {
        VStack(spacing: 14) {
            Brand.logo.resizable().scaledToFill()
                .frame(width: 112, height: 112)
                .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
                .padding(.top, 36)
                .accessibilityHidden(true)
            Text(T("Аккаунт SkyStore")).font(Font2.rounded(28, .bold)).foregroundColor(Palette.text)
                .multilineTextAlignment(.center)
            Text(T("Оценки, отзывы и Telegram в профиле."))
                .font(Font2.rounded(16)).foregroundColor(Palette.muted).multilineTextAlignment(.center)
            LoginButton().padding(.top, 10)
            Text(T("Вход через аккаунт TikTok в SkyTok. Аккаунт создаётся при первом входе."))
                .font(Font2.rounded(13)).foregroundColor(Palette.muted).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 20)
    }

    private func signedIn(_ u: AccountUser) -> some View {
        VStack(spacing: 12) {
            VStack(spacing: 12) {
                AvatarView(path: u.avatar, size: 104, fallback: u.handle)
                NickText(text: u.nick, style: u.style, size: 26)
                Text("@\(u.handle)").font(Font2.rounded(16)).foregroundColor(Palette.muted)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 24).padding(.bottom, 6)
            .overlay(StickerLayer(stickers: extras.stickers))
            if let b = u.style?.badges, !b.isEmpty { BadgeRow(badges: b, size: 26) }
            // 1.3.4: the beta opens by itself for a supporter / developer / the owner (a verified account).
            if model.betaRole != nil {
                Label(T("Бета-доступ открыт"), systemImage: "flask.fill")
                    .font(Font2.rounded(14, .semibold)).foregroundColor(Palette.success)
            } else if let hint = model.betaHint {
                Label(hint, systemImage: "checkmark.shield")
                    .font(Font2.rounded(13)).foregroundColor(Palette.warning)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }

            BioEditor(current: u.bio ?? "")
            MusicCard(tracks: extras.tracks)
            if extras.tracks.isEmpty && extras.stickers.isEmpty {
                Text(T("Музыку и стикеры профиля меняют в SkyTok. Стикеры выдаются промокодами."))
                    .font(Font2.rounded(13)).foregroundColor(Palette.muted)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 6) {
                SettingsSection("Telegram")
                if let tg = u.tg {
                    HStack(spacing: 14) {
                        RowIcon(name: "paperplane")
                        Text(tg.username.map { "@\($0)" } ?? tg.name ?? "Telegram")
                            .font(Font2.rounded(17, .semibold)).foregroundColor(Palette.text)
                        Spacer()
                        Button(T("Отвязать")) { confirmUnlink = true }
                            .buttonStyle(SecondaryButtonStyle(tint: Palette.danger))
                    }
                    .settingsRowBackground(first: true, last: false)
                    SettingsToggleRow(icon: "eye", title: T("Кнопка Telegram в профиле"),
                                      subtitle: u.hideTg ? T("Скрыта у всех: в SkyStore и в SkyTok.") : T("Видна всем в SkyStore и в твоём профиле в SkyTok."),
                                      isOn: Binding(get: { !u.hideTg }, set: { v in Task { await account.setHideTelegram(!v) } }),
                                      last: true)
                } else if account.linkingTelegram {
                    HStack(spacing: 14) {
                        ProgressView().tint(Palette.sky).frame(width: 44, height: 44)
                        Text(T("Подтверди привязку в боте")).font(Font2.rounded(16)).foregroundColor(Palette.muted)
                        Spacer()
                    }
                    .settingsRowBackground(first: true, last: true)
                } else {
                    SettingsRow(icon: "paperplane", title: T("Привязать Telegram"),
                                subtitle: T("Откроется @SkyTok_Robot"), first: true, last: true) {
                        Task { await account.linkTelegram() }
                    }
                }
                if let e = account.error {
                    Text(e).font(Font2.rounded(13)).foregroundColor(Palette.warning).padding(.horizontal, 8)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            // 1.4.23: the apps of this account, and for the owner and developers the moderation (as in the reference)
            Group {
            VStack(alignment: .leading, spacing: 6) {
                SettingsSection(T("Приложения"))
                SettingsRow(icon: "square.grid.2x2", title: T("Мои приложения"), subtitle: T("опубликовать своё приложение или мод"),
                            first: true, last: moderator == nil) { appsOpen = true }
                if moderator != nil {
                    SettingsRow(icon: "checkmark.shield", title: T("Модерация"),
                                subtitle: waiting > 0 ? T("ждут проверки: %@", String(waiting)) : T("заявки, выпуски, приложения"),
                                last: true) { moderationOpen = true }
                }
            }
            NavigationLink(isActive: $appsOpen) { MyAppsView() } label: { EmptyView() }.hidden()
            NavigationLink(isActive: $moderationOpen) { ModerationView() } label: { EmptyView() }.hidden()
            }
            Button(T("Выйти")) { confirmLogout = true }
                .buttonStyle(SecondaryButtonStyle(tint: Palette.muted))
                .padding(.top, 16)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 40)
        .confirmationDialog(T("Выйти из аккаунта?"), isPresented: $confirmLogout, titleVisibility: .visible) {
            Button(T("Выйти"), role: .destructive) { account.logout() }
        }
        .confirmationDialog(T("Отвязать Telegram?"), isPresented: $confirmUnlink, titleVisibility: .visible) {
            Button(T("Отвязать"), role: .destructive) { Task { await account.unlinkTelegram() } }
        }
    }
}

/// 1.4.2 (owner: «кастомить профиль в патчере, добавлять описания»): a short description everyone sees on the profile.
struct BioEditor: View {
    @EnvironmentObject var account: AccountStore
    let current: String
    @State private var text = ""
    @State private var saving = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SettingsSection(T("Описание профиля"))
            TextField(T("Пара слов о себе"), text: $text)
                .font(Font2.rounded(16)).foregroundColor(Palette.text)
                .padding(.horizontal, 14).frame(minHeight: 48)
                .background(RoundedRectangle(cornerRadius: Shape3.medium, style: .continuous).fill(Palette.surface))
                .onChange(of: text) { t in if t.count > 160 { text = String(t.prefix(160)) } }
            HStack {
                Text("\(text.count)/160").font(Font2.rounded(12)).foregroundColor(Palette.muted)
                Spacer()
                if text != current {
                    Button {
                        saving = true
                        Task { _ = await account.setBio(text.trimmingCharacters(in: .whitespacesAndNewlines)); saving = false }
                    } label: {
                        if saving { ProgressView().tint(Palette.sky) } else { Text(T("Сохранить")) }
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    .disabled(saving)
                }
            }
        }
        .onAppear { text = current }
    }
}

/// 1.4.22 (owner 18.12: «самообновление SkyStore в настройках»): the installed and the available version, the download
/// with progress, cancel and retry. The file is checked against the SHA-256 of the signed feed before anything else.
/// It installs over itself only with a certificate of the team that signed this SkyStore (iOS allows nothing else);
/// otherwise it says why and links the IPA for the usual way.
struct SelfUpdateSection: View {
    @EnvironmentObject var model: PatcherModel
    @ObservedObject private var updater = SelfUpdater.shared

    var body: some View {
        SettingsSection("SkyStore")
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                RowIcon(name: "arrow.down.app")
                VStack(alignment: .leading, spacing: 2) {
                    Text(T("Установлена %@", SettingsView.appVersion)).font(Font2.rounded(17, .semibold)).foregroundColor(Palette.text)
                    Text(model.patcherUpdate.map { T("Доступна %@", $0.patcherVersion ?? "") } ?? T("Это последняя версия"))
                        .font(Font2.rounded(14)).foregroundColor(model.patcherUpdate == nil ? Palette.muted : Palette.sky)
                }
                Spacer(minLength: 0)
            }
            if let upd = model.patcherUpdate { update(upd) }
        }
        .settingsRowBackground(first: true, last: true)
        .animation(Motion.effects, value: updater.phase)
    }

    @ViewBuilder private func update(_ upd: GHRelease) -> some View {
        let blocker = SelfUpdater.blocker(model.identity)
        switch updater.phase {
        case .downloading(let got, let total):
            ProgressView(value: Double(got), total: Double(max(total, 1))).tint(Palette.sky)
            HStack {
                Text(total > 0 ? T("Загрузка %@ из %@", Format.bytes(got), Format.bytes(total)) : T("Загрузка…"))
                    .font(Font2.rounded(14)).foregroundColor(Palette.muted)
                Spacer()
                Button(T("Отменить")) { updater.cancel() }.buttonStyle(SecondaryButtonStyle(tint: Palette.danger))
            }
        case .signing:
            HStack {
                ProgressView().tint(Palette.sky)
                Text(T("Подписываю сертификатом…")).font(Font2.rounded(14)).foregroundColor(Palette.muted)
                Spacer()
                Button(T("Отменить")) { updater.cancel() }.buttonStyle(SecondaryButtonStyle(tint: Palette.danger))
            }
        case .waitingForInstaller:
            Text(T("Подтверди установку в окне iOS. SkyStore закроется и обновится.")).font(Font2.rounded(14)).foregroundColor(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
            Button(T("Отменить")) { updater.cancel() }.buttonStyle(SecondaryButtonStyle(tint: Palette.muted))
        case .idle, .failed:
            if case .failed(let why) = updater.phase {
                Label(why, systemImage: "exclamationmark.triangle.fill").font(Font2.rounded(14)).foregroundColor(Palette.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let blocker {
                Text(T("Поверх себя SkyStore ставится только сертификатом той команды, что его подписала. %@ Скачай файл и поставь его так же, как ставил SkyStore.", blocker))
                    .font(Font2.rounded(14)).foregroundColor(Palette.muted).fixedSize(horizontal: false, vertical: true)
                if let url = upd.patcherIPA?.browserDownloadUrl {
                    Link(destination: url) { Label(T("Скачать IPA"), systemImage: "arrow.down.circle") }
                        .buttonStyle(SecondaryButtonStyle())
                }
            } else if upd.patcherIPA != nil {
                Text(T("Скачается, сверится с подписанной лентой (SHA-256), подпишется твоим сертификатом. Данные и вход останутся."))
                    .font(Font2.rounded(14)).foregroundColor(Palette.muted).fixedSize(horizontal: false, vertical: true)
                Button {
                    updater.start(upd)
                } label: {
                    Label(updater.phase == .idle ? T("Обновить сейчас") : T("Повторить"), systemImage: "arrow.down.circle.fill")
                }
                .buttonStyle(PrimaryButtonStyle())
            }
        }
    }
}
