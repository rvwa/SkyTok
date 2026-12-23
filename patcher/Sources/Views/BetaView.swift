// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
import SwiftUI
import UIKit

/// The beta channel tab: shown only while the server accepts this device's token (checked on every launch).
/// Testers see and build beta releases; the owner also moves a beta into the public patcher and manages tokens.
struct BetaView: View {
    @EnvironmentObject var model: PatcherModel
    @EnvironmentObject var account: AccountStore
    @State private var expanded: Set<String> = []
    @State private var promoting: GHRelease?
    /// 1.2.0: the version the owner is about to switch off / on (confirmation first).
    @State private var switching: (version: String, revoke: Bool)?
    @State private var showLog = false
    /// 1.3.0: the owner's three parts are separate pages instead of one long list.
    enum Section: Int { case builds, versions }
    @State private var section: Section = .builds

    private var isAdmin: Bool { model.betaRole == .admin }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                HStack {
                    Text(isAdmin ? T("Владелец") : T("Тестер: %@", model.betaName ?? "—"))
                        .font(Font2.rounded(15, .medium)).foregroundColor(Palette.muted)
                    Spacer()
                    if model.betaLoading { ProgressView().tint(Palette.sky) }
                }
                .padding(.top, 8)
                .padding(.horizontal, 4)

                if let err = model.betaError {
                    Label(err, systemImage: "exclamationmark.icloud")
                        .font(Font2.rounded(13)).foregroundColor(Palette.warning)
                        .fixedSize(horizontal: false, vertical: true)
                        .card(padding: 14)
                }
                if isAdmin {
                    Picker("", selection: $section) {
                        Text(T("Сборки")).tag(Section.builds)
                        Text(T("Версии")).tag(Section.versions)
                    }
                    .pickerStyle(.segmented)
                }
                switch isAdmin ? section : .builds {
                case .builds: releasesCard
                case .versions: versionsCard
                }
                // 1.4.1 (owner 05.12): a one-time pass from the server opens the bot, which lets this person (and nobody else
                // with the link) into the supporters' chat. Only with a SkyStore account that has the beta.
                if account.user != nil { SupportChatButton() }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 40)
            .animation(.spring(response: 0.4, dampingFraction: 0.85), value: model.betaTokens)
            .animation(.spring(response: 0.4, dampingFraction: 0.85), value: model.versionStatus)
        }
        .refreshable {
            await model.refreshBeta()
            await model.refreshVersionStatus()
        }
        // 1.0.10: the release/token is handed to the buttons by `presenting:`. Before, the buttons read
        // `promoting`/`revoking`, which SwiftUI had already set to nil while closing the alert — so «Выложить»
        // and «Отозвать» did nothing at all.
        // 1.2.0: «В открытый патчер» opens an editor — public version and name, which betas the changelog covers.
        .sheet(item: $promoting) { r in PromoteSheet(release: r).environmentObject(model) }
        .alert(switching?.revoke == true ? T("Деактивировать версию?") : T("Активировать версию?"),
               isPresented: Binding(get: { switching != nil }, set: { if !$0 { switching = nil } }),
               presenting: switching,
               actions: { sw in
                   Button(T("Отмена"), role: .cancel) {}
                   Button(sw.revoke ? T("Деактивировать") : T("Активировать"), role: sw.revoke ? .destructive : nil) {
                       Task { await model.setRevoked(sw.version, sw.revoke) }
                   }
               },
               message: { sw in
                   Text(sw.revoke
                        ? T("У всех на SkyTok %@ мод перестанет работать и попросит обновиться. Вернуть можно кнопкой «Активировать».", sw.version)
                        : T("SkyTok %@ снова заработает у всех, без новой сборки.", sw.version))
               })
    }

    // MARK: Releases

    private var releasesCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                SparkIcon(systemName: "flask.fill", size: 34)
                Text(T("Сборки")).font(Font2.rounded(17, .semibold)).foregroundColor(Palette.text)
                Spacer()
            }
            if model.betaReleases.isEmpty {
                Text(model.betaLoading ? T("Загружаю…") : T("Бета-сборок пока нет."))
                    .font(Font2.rounded(13)).foregroundColor(Palette.muted)
            }
            // 1.4.0 (owner: «должна быть доступна только одна версия беты, последняя»): testers see the newest build only.
            ForEach(isAdmin ? model.betaReleases : Array(model.betaReleases.prefix(1))) { r in releaseRow(r) }
        }
        .card()
    }

    private func releaseRow(_ r: GHRelease) -> some View {
        let open = expanded.contains(r.tagName)
        let picked = model.betaPick?.tagName == r.tagName
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(r.title).font(Font2.rounded(15, .semibold)).foregroundColor(Palette.text)
                    Text([Format.date(r.publishedAt), r.patcherVersion.map { "SkyStore \($0)" }]
                        .compactMap { $0 }.joined(separator: " · "))
                        .font(Font2.rounded(12)).foregroundColor(Palette.muted)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    if model.isPublic(r) { Pill(text: T("В открытом"), icon: "checkmark", tint: Palette.success) }
                    if r.inCreatorBeta { Pill(text: T("Только у тебя"), icon: "lock.fill", tint: Palette.sky) }
                    if model.isRevoked(r) { Pill(text: T("Отключена"), icon: "nosign", tint: Palette.danger) }
                }
            }
            if !r.localizedNotes.isEmpty {
                HStack(spacing: 16) {
                    Button {
                        Haptics.selection()
                        withAnimation(.spring()) {
                            if open { expanded.remove(r.tagName) } else { expanded.insert(r.tagName) }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(T("Список изменений"))
                            Image(systemName: open ? "chevron.up" : "chevron.down")
                        }
                    }
                    if open { CopyNotesButton(text: r.localizedNotes) }
                }
                .font(Font2.rounded(13, .semibold)).foregroundColor(Palette.sky)
                .buttonStyle(.plain)
                if open {
                    Text(r.localizedNotes).font(Font2.rounded(13)).foregroundColor(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
            }
            HStack(spacing: 8) {
                if picked {
                    Pill(text: T("Выбрана"), icon: "checkmark")
                } else {
                    Button(T("Собрать эту")) { model.pickBeta(r) }
                        .buttonStyle(SecondaryButtonStyle())
                        .disabled(model.phase.isBusy)
                }
                if isAdmin && r.inCreatorBeta {
                    if model.promotingTag == r.tagName {
                        ProgressView().tint(Palette.sky).padding(.horizontal, 12)
                    } else {
                        Button(T("В бету саппортов")) { Task { await model.moveToBeta(r) } }
                            .buttonStyle(SecondaryButtonStyle(tint: Palette.sky))
                            .disabled(model.promotingTag != nil)
                    }
                } else if isAdmin && !model.isPublic(r) {
                    if model.promotingTag == r.tagName {
                        ProgressView().tint(Palette.success).padding(.horizontal, 12)
                    } else {
                        Button(T("В открытый доступ")) { promoting = r }
                            .buttonStyle(SecondaryButtonStyle(tint: Palette.success))
                            .disabled(model.promotingTag != nil)
                    }
                }
            }
            if isAdmin, let e = model.scheduled(r) {
                HStack(spacing: 8) {
                    Label(T("Выйдет в открытый доступ %@", e.date.map(Format.dateTime) ?? e.at), systemImage: "calendar.badge.clock")
                        .font(Font2.rounded(12, .medium)).foregroundColor(Palette.sky)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    Button(T("Отменить")) { Task { await model.cancelSchedule(e) } }
                        .buttonStyle(SecondaryButtonStyle(tint: Palette.muted))
                }
            }
            if isAdmin, let last = model.scheduleLog.first(where: { $0.tag == r.tagName }), !last.ok {
                Label(T("Отложенный выпуск не прошёл: %@", last.result ?? "?"), systemImage: "exclamationmark.triangle")
                    .font(Font2.rounded(12)).foregroundColor(Palette.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if isAdmin { switchButton(r.statusVersion) }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Palette.surface2))
    }

    // MARK: Versions on/off (owner, 1.2.0)

    @ViewBuilder private func switchButton(_ version: String) -> some View {
        let revoked = model.versionStatus.revoked[version] != nil
        if model.versionBusy == version {
            ProgressView().tint(revoked ? Palette.success : Palette.danger)
        } else {
            Button(revoked ? T("Активировать версию") : T("Деактивировать версию")) {
                switching = (version, !revoked)
            }
            .buttonStyle(SecondaryButtonStyle(tint: revoked ? Palette.success : Palette.danger))
            .disabled(model.versionBusy != nil)
        }
    }

    private var versionsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                SparkIcon(systemName: "power", size: 34)
                Text(T("Версии мода")).font(Font2.rounded(17, .semibold)).foregroundColor(Palette.text)
                Spacer()
            }
            Text(T("Отключённая версия работает как обычный TikTok и просит обновиться."))
                .font(Font2.rounded(12)).foregroundColor(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(model.switchableVersions, id: \.version) { item in
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("SkyTok \(item.version)").font(Font2.rounded(15, .semibold))
                            .foregroundColor(model.versionStatus.revoked[item.version] != nil ? Palette.muted : Palette.text)
                        Text(versionState(item.version)).font(Font2.rounded(12)).foregroundColor(Palette.muted)
                    }
                    Spacer()
                    switchButton(item.version)
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Palette.surface2))
            }
            Button {
                Haptics.selection()
                withAnimation(.spring()) { showLog.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Text(T("Журнал действий"))
                    Image(systemName: showLog ? "chevron.up" : "chevron.down")
                }
                .font(Font2.rounded(13, .semibold)).foregroundColor(Palette.sky)
            }
            .buttonStyle(.plain)
            if showLog {
                if model.versionLog.isEmpty {
                    Text(T("Пока пусто.")).font(Font2.rounded(12)).foregroundColor(Palette.muted)
                }
                ForEach(model.versionLog.prefix(30)) { e in
                    Text("\(Self.date(e.at)) · \(e.by ?? "owner") · \(e.action == "revoke" ? T("деактивировал") : T("активировал")) \(e.version)")
                        .font(Font2.rounded(12)).foregroundColor(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .card()
    }

    private func versionState(_ v: String) -> String {
        if let e = model.versionStatus.revoked[v] { return T("Деактивирована %@", Self.date(e.at)) }
        return T("Работает")
    }

    private static func date(_ iso: String?) -> String {
        guard let iso, let d = ISO8601DateFormatter.withFraction.date(from: iso) ?? ISO8601DateFormatter().date(from: iso)
        else { return "—" }
        return Format.date(d)
    }
}

private extension ISO8601DateFormatter {
    static let withFraction: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
}

struct SupportChatButton: View {
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                Haptics.tap()
                busy = true
                error = nil
                Task {
                    do {
                        struct Pass: Decodable { let url: String }
                        let (d, _) = try await AccountAPI.call("POST", "/account/support-chat", auth: true)
                        if let u = URL(string: try JSONDecoder().decode(Pass.self, from: d).url) { await UIApplication.shared.open(u) }
                    } catch {
                        self.error = (error as? AccountError).map { e -> String in
                            if case .server("no_beta") = e { return T("У аккаунта сейчас нет доступа к бете.") }
                            return e.localizedDescription
                        } ?? error.localizedDescription
                    }
                    busy = false
                }
            } label: {
                if busy { ProgressView().tint(Palette.onSky) } else { Label(T("Чат поддержавших"), systemImage: "paperplane.fill") }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(busy)
            if let error { Text(error).font(Font2.rounded(13)).foregroundColor(Palette.danger) }
        }
    }
}
