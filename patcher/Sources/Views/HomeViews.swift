// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
import SwiftUI
import UIKit
import UniformTypeIdentifiers

// 1.4.0 (owner 04.12): SkyStore's home is two sections — «Магазин» and «Бета» — switched by a floating toolbar
// (Material 3 Expressive): the selected item grows into a filled pill with its label, the other stays an icon.

struct FloatingToolbar: View {
    @Binding var section: HomeSection
    @EnvironmentObject var model: PatcherModel

    var body: some View {
        HStack(spacing: 6) {
            item(.store, icon: "bag.fill", title: T("Магазин"))
            item(.beta, icon: "flask.fill", title: T("Бета"), locked: model.betaRole == nil)
        }
        .padding(6)
        .background(
            RoundedRectangle(cornerRadius: Shape3.extraLarge, style: .continuous)
                .fill(Palette.surface2)
                .shadow(color: .black.opacity(0.35), radius: 18, y: 8)   // it floats over the list: one elevation step
        )
    }

    private func item(_ s: HomeSection, icon: String, title: String, locked: Bool = false) -> some View {
        let on = section == s
        return Button {
            guard !on else { return }
            Haptics.selection()
            withAnimation(Motion.spatial) { section = s }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 18, weight: .semibold))
                if on { Text(title).font(Font2.rounded(16, .bold)).fixedSize() }
                if locked && !on { Image(systemName: "lock.fill").font(.system(size: 10, weight: .bold)).foregroundColor(Palette.muted) }
            }
            .foregroundColor(on ? Palette.onSky : Palette.text)
            .padding(.horizontal, on ? 20 : 16)
            .frame(minWidth: 56, minHeight: 52)
            .background(
                RoundedRectangle(cornerRadius: on ? 26 : 18, style: .continuous)
                    .fill(on ? Palette.sky : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(locked ? T("%@, закрыта", title) : title)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// M3 Expressive connected button group: segments that share one outline, the selected one filled and rounder.
struct ConnectedButtons<ID: Hashable>: View {
    let items: [(id: ID, title: String)]
    @Binding var selection: ID

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                let on = item.id == selection
                Button {
                    guard !on else { return }
                    Haptics.selection()
                    withAnimation(Motion.spatial) { selection = item.id }
                } label: {
                    HStack(spacing: 6) {
                        if on { Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)) }
                        Text(item.title).font(Font2.rounded(15, .semibold)).lineLimit(1)
                    }
                    .foregroundColor(on ? Palette.onSky : Palette.text)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(segment(i, on: on).fill(on ? Palette.sky : Palette.surface2))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    /// Outer ends round, inner joins nearly square; the selected one is fully round.
    private func segment(_ i: Int, on: Bool) -> UnevenCorners {
        if on { return UnevenCorners(tl: 24, tr: 24, bl: 24, br: 24) }
        let first = i == 0, last = i == items.count - 1
        return UnevenCorners(tl: first ? 24 : 8, tr: last ? 24 : 8, bl: first ? 24 : 8, br: last ? 24 : 8)
    }
}

/// Rounded rectangle with its own radius per corner (SwiftUI's UnevenRoundedRectangle needs iOS 17).
struct UnevenCorners: Shape {
    var tl: CGFloat, tr: CGFloat, bl: CGFloat, br: CGFloat

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>> {
        get { .init(.init(tl, tr), .init(bl, br)) }
        set { tl = newValue.first.first; tr = newValue.first.second; bl = newValue.second.first; br = newValue.second.second }
    }

    func path(in r: CGRect) -> Path {
        let m = min(r.width, r.height) / 2
        let (a, b, c, d) = (min(tl, m), min(tr, m), min(br, m), min(bl, m))
        var p = Path()
        p.move(to: CGPoint(x: r.minX + a, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - b, y: r.minY))
        p.addArc(center: CGPoint(x: r.maxX - b, y: r.minY + b), radius: b, startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - c))
        p.addArc(center: CGPoint(x: r.maxX - c, y: r.maxY - c), radius: c, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
        p.addLine(to: CGPoint(x: r.minX + d, y: r.maxY))
        p.addArc(center: CGPoint(x: r.minX + d, y: r.maxY - d), radius: d, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + a))
        p.addArc(center: CGPoint(x: r.minX + a, y: r.minY + a), radius: a, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        p.closeSubpath()
        return p
    }
}

// MARK: - The beta section

struct BetaHomeView: View {
    @EnvironmentObject var model: PatcherModel
    @EnvironmentObject var account: AccountStore
    @EnvironmentObject var catalog: AppCatalog
    @Binding var route: Tab?
    @State private var product = "skytok"
    @State private var checking = false

    private var products: [Product] {
        [account.products.first { $0.id == "skytok" } ?? .skytok] + account.products.filter { $0.kind == "app" }
    }

    var body: some View {
        if model.betaRole == nil {
            BetaLockedView(route: $route)
        } else {
            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    if products.count > 1 {
                        ConnectedButtons(items: products.map { (id: $0.id, title: $0.name) }, selection: $product)
                    } else {
                        Text(T("Бета SkyTok")).font(Font2.rounded(17, .semibold)).foregroundColor(Palette.text)
                        Spacer()
                    }
                    checkButton
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                if product == "skytok" {
                    BetaView()
                } else if let p = products.first(where: { $0.id == product }) {
                    AppBetaView(product: p, installer: catalog.installer(for: p))
                }
            }
        }
    }

    /// Owner: «в бета версиях добавь кнопку «проверить», чтобы новые беты найти, если вышли».
    private var checkButton: some View {
        Button {
            Haptics.tap()
            checking = true
            Task {
                await model.refreshBeta()
                for p in products where p.kind == "app" { await catalog.installer(for: p).refresh(beta: true) }
                checking = false
            }
        } label: {
            Group {
                if checking { ProgressView().tint(Palette.sky) } else { Image(systemName: "arrow.clockwise").font(.system(size: 18, weight: .semibold)) }
            }
            .foregroundColor(Palette.sky)
            .frame(width: 48, height: 48)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Palette.surface2))
        }
        .buttonStyle(.plain)
        .disabled(checking)
        .accessibilityLabel(T("Проверить новые беты"))
    }
}

/// The beta tab without access: what opens it, and the one step that is missing for this person.
struct BetaLockedView: View {
    @EnvironmentObject var model: PatcherModel
    @EnvironmentObject var account: AccountStore
    @Binding var route: Tab?
    @State private var checking = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ZStack {
                    Spark().fill(Palette.sky)
                    Image(systemName: "lock.fill").font(.system(size: 30, weight: .semibold)).foregroundColor(Palette.onSky)
                }
                .frame(width: 76, height: 76)
                .accessibilityHidden(true)
                Text(T("Бета для поддержавших")).font(Font2.rounded(28, .heavy)).foregroundColor(Palette.text)
                Text(T("Бета открывается сама, если ты вошёл в SkyStore через SkyTok и у аккаунта есть значок саппорта, разработчика или овнера."))
                    .font(Font2.rounded(16)).foregroundColor(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                step
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 24)
        }
    }

    @ViewBuilder private var step: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch model.betaDenied {
            case .some(.verifyRequired):
                // 1.4.2 (owner 05.12: «не проверяет вериф аккаунта, хотя он сделан»): the SkyStore session was made before the
                // account was verified, and only a sign-in through SkyTok carries the verification. One tap below does it.
                Label(T("Аккаунт подтверждён позже, чем ты вошёл в SkyStore. Войди заново через SkyTok: вход передаст подтверждение. Если аккаунт ещё не подтверждён: SkyTok → «Мои значки» → «Подтвердить аккаунт»."),
                      systemImage: "checkmark.shield")
            case .some(.noSupport):
                Label(T("У этого аккаунта нет значка саппорта. Его выдают поддержавшим проект."), systemImage: "heart")
            default:
                if account.user == nil {
                    Label(T("Сначала войди в аккаунт через SkyTok."), systemImage: "person.crop.circle")
                } else {
                    Label(T("Проверяю доступ…"), systemImage: "hourglass")
                }
            }
        }
        .font(Font2.rounded(15, .medium)).foregroundColor(Palette.text)
        .fixedSize(horizontal: false, vertical: true)
        .card(padding: 16, fill: Palette.accent.opacity(0.18))

        if account.user == nil {
            Button { route = .account } label: { Label(T("Войти через SkyTok"), systemImage: "person.crop.circle.badge.checkmark") }
                .buttonStyle(PrimaryButtonStyle())
        } else if model.betaDenied == .verifyRequired {
            Button { Task { await account.login() } } label: {
                if account.loggingIn { ProgressView().tint(Palette.onSky) } else { Label(T("Войти заново через SkyTok"), systemImage: "arrow.triangle.2.circlepath") }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(account.loggingIn)
        } else {
            Button {
                Haptics.tap()
                checking = true
                Task { await model.checkBeta(); checking = false }
            } label: {
                if checking { ProgressView().tint(Palette.onSky) } else { Label(T("Проверить доступ"), systemImage: "arrow.clockwise") }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(checking)
        }
    }
}

// MARK: - Apps (SkyClient)

struct AppChips: View {
    @ObservedObject var installer: AppInstaller

    var body: some View {
        if let r = installer.latest { Chip(text: r.version) }
        if installer.updateAvailable() {
            Chip(text: T("обновление"), filled: true)
        } else if installer.installed != nil {
            Chip(text: T("установлено"), filled: true)
        }
    }
}

/// The beta of one app: its newest beta build with the changelog and the install button.
struct AppBetaView: View {
    @EnvironmentObject var model: PatcherModel
    let product: Product
    @ObservedObject var installer: AppInstaller

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if model.betaRole == .admin { AppAdminCard(product: product, installer: installer) }
                if let err = installer.feedError {
                    Label(err, systemImage: "exclamationmark.icloud").font(Font2.rounded(13)).foregroundColor(Palette.warning)
                        .fixedSize(horizontal: false, vertical: true).card(padding: 14)
                }
                if let r = installer.betaReleases.first {
                    AppInstallCard(product: product, installer: installer, release: r, beta: true)
                    if !r.localizedNotes.isEmpty { NotesCard(title: T("Что нового в бете"), text: r.localizedNotes) }
                } else if installer.loading {
                    ProgressView().tint(Palette.sky).padding(.top, 30)
                } else {
                    Text(T("Бета-сборок %@ пока нет.", product.name)).font(Font2.rounded(15)).foregroundColor(Palette.muted)
                        .frame(maxWidth: .infinity).padding(.top, 30)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .refreshable { await installer.refresh(beta: true) }
        .task { if installer.betaReleases.isEmpty { await installer.refresh(beta: true) } }
    }
}

struct NotesCard: View {
    let title: String
    let text: String
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                Haptics.selection()
                withAnimation(Motion.spatial) { open.toggle() }
            } label: {
                HStack {
                    Text(title).font(Font2.rounded(17, .semibold)).foregroundColor(Palette.text)
                    Spacer()
                    Image(systemName: "chevron.down").font(.system(size: 14, weight: .semibold)).foregroundColor(Palette.sky)
                        .rotationEffect(.degrees(open ? 180 : 0))
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open {
                Text(text).font(Font2.rounded(14)).foregroundColor(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                    .transition(.opacity)
            }
        }
        .card()
    }
}

/// Install / update / reinstall one app build, with its progress and result.
struct AppInstallCard: View {
    @EnvironmentObject var model: PatcherModel
    let product: Product
    @ObservedObject var installer: AppInstaller
    let release: AppRelease
    let beta: Bool
    @State private var choosing = false
    @State private var sharing: URL?

    private var title: String {
        if installer.isInstalled(release) { return T("Переустановить") }
        if installer.installed != nil && (installer.installed?.build ?? 0) < release.build { return T("Обновить") }
        return T("Установить")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(product.name) \(release.version)").font(Font2.rounded(20, .bold)).foregroundColor(Palette.text)
                if beta { Pill(text: T("бета"), icon: "flask.fill") }
                Spacer()
                Text(Format.date(release.publishedAt)).font(Font2.rounded(13)).foregroundColor(Palette.muted)
            }
            switch installer.phase {
            case .idle, .failed:
                if case .failed(let why) = installer.phase {
                    Label(why, systemImage: "exclamationmark.triangle.fill").font(Font2.rounded(13)).foregroundColor(Palette.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button { Haptics.tap(); choosing = true } label: {
                    VStack(spacing: 2) {
                        Label(title, systemImage: installer.isInstalled(release) ? "arrow.clockwise.circle.fill" : "arrow.down.circle.fill")
                        Text(sizeLine).font(Font2.rounded(13, .medium)).opacity(0.8)
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
            case .installing:
                Label(T("Подтверди установку на главном экране."), systemImage: "checkmark.circle.fill")
                    .font(Font2.rounded(15, .semibold)).foregroundColor(Palette.success)
                Button(T("Готово")) { installer.dismissResult() }.buttonStyle(SecondaryButtonStyle())
            case .exported(let url):
                Label(T("IPA готов."), systemImage: "doc.zipper").font(Font2.rounded(15, .semibold)).foregroundColor(Palette.success)
                HStack(spacing: 10) {
                    Button { sharing = url } label: { Label(T("Поделиться"), systemImage: "square.and.arrow.up") }
                        .buttonStyle(SecondaryButtonStyle())
                    Button(T("Готово")) { installer.dismissResult() }.buttonStyle(SecondaryButtonStyle(tint: Palette.muted))
                }
            default:
                progress
            }
            if installer.fellBackToFull && !installer.phase.isBusy {
                Text(T("Обновление скачалось целиком: сохранённая копия не подошла.")).font(Font2.rounded(12)).foregroundColor(Palette.muted)
            }
        }
        .card()
        .animation(Motion.spatial, value: installer.phase)
        .sheet(isPresented: $choosing) {
            AppMethodSheet(product: product, release: release) { mode in
                installer.start(release, beta: beta, mode: mode, identity: model.identity)
            }
            .environmentObject(model)
        }
        .sheet(item: Binding(get: { sharing.map(SharedFile.init) }, set: { sharing = $0?.url })) { f in
            ShareSheet(items: [f.url])
        }
    }

    private var sizeLine: String {
        let s = installer.downloadSize(release)
        return s.delta ? T("Только изменения: %@", Format.bytes(s.bytes)) : Format.bytes(s.bytes)
    }

    @ViewBuilder private var progress: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(phaseTitle).font(Font2.rounded(15, .semibold)).foregroundColor(Palette.text)
                Spacer()
                Button(T("Отмена")) { installer.cancel() }.buttonStyle(SecondaryButtonStyle(tint: Palette.muted))
            }
            if let f = fraction {
                ProgressView(value: f).tint(Palette.sky)
            } else {
                ProgressView().tint(Palette.sky).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var phaseTitle: String {
        switch installer.phase {
        case .downloading(let got, let total, let delta):
            return delta ? T("Скачиваю изменения: %@ из %@", Format.bytes(got), Format.bytes(total))
                         : T("Скачиваю: %@ из %@", Format.bytes(got), Format.bytes(total))
        case .assembling: return T("Собираю и проверяю файлы")
        case .signing: return T("Подпись")
        case .packing: return T("Упаковка IPA")
        case .waitingForInstaller: return T("Жду установщик iOS")
        case .transferring: return T("Передаю iOS")
        default: return ""
        }
    }

    private var fraction: Double? {
        switch installer.phase {
        case .downloading(let got, let total, _): return total > 0 ? min(1, Double(got) / Double(total)) : nil
        case .packing(let f): return f
        case .transferring(let sent, let total): return total > 0 ? min(1, Double(sent) / Double(total)) : nil
        default: return nil
        }
    }
}

struct SharedFile: Identifiable {
    let url: URL
    var id: String { url.path }
}

/// The way to install an app: with the user's certificate, or an unsigned IPA for their own installer.
struct AppMethodSheet: View {
    @EnvironmentObject var model: PatcherModel
    @Environment(\.dismiss) private var dismiss
    let product: Product
    let release: AppRelease
    let pick: (AppInstallMode) -> Void

    private var certBlocker: String? {
        guard let id = model.identity else { return T("Сертификат не добавлен.") }
        if id.isExpired { return T("Сертификат истёк.") }
        if !id.provision.allows(bundleID: release.bundleId) { return T("Профиль не подходит к %@.", release.bundleId) }
        return nil
    }

    var body: some View {
        ZStack {
            Palette.bg.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text(T("Как установить")).font(Font2.rounded(22, .bold)).foregroundColor(Palette.text)
                        Spacer()
                        Button { dismiss() } label: {
                            Image(systemName: "xmark.circle.fill").font(.system(size: 26)).foregroundColor(Palette.muted)
                                .frame(width: 44, height: 44)
                        }
                        .accessibilityLabel(T("Закрыть"))
                    }
                    .padding(.top, 16)
                    Text("\(product.name) \(release.version) · \(release.bundleId)").font(Font2.rounded(13)).foregroundColor(Palette.muted)
                    method(.install, icon: "checkmark.seal.fill", title: T("С сертификатом"),
                           detail: T("Подпишет и сразу установит. Нужен свой .p12 и профиль."), blocker: certBlocker)
                    if model.identity == nil {
                        Button {
                            dismiss()
                            model.openTab = .signing
                        } label: { Label(T("Добавить сертификат"), systemImage: "plus.circle") }
                        .buttonStyle(SecondaryButtonStyle())
                    }
                    method(.export, icon: "doc.zipper", title: T("IPA без подписи"),
                           detail: T("Для AltStore, SideStore, eSign, Feather или TrollStore."), blocker: nil)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 30)
            }
        }
        .preferredColorScheme(.dark)
    }

    private func method(_ m: AppInstallMode, icon: String, title: String, detail: String, blocker: String?) -> some View {
        let ok = blocker == nil
        return Button {
            guard ok else { return }
            dismiss()
            pick(m)
        } label: {
            HStack(spacing: 14) {
                SparkIcon(systemName: icon, size: 40)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(Font2.rounded(17, .semibold)).foregroundColor(ok ? Palette.text : Palette.muted)
                    Text(blocker ?? detail).font(Font2.rounded(13)).foregroundColor(ok ? Palette.muted : Palette.warning)
                        .fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").foregroundColor(Palette.muted)
            }
            .card(padding: 14)
            .opacity(ok ? 1 : 0.6)
        }
        .buttonStyle(.plain)
        .disabled(!ok)
    }
}

/// An app's public release on its product page: install card and changelog.
struct AppReleaseSection: View {
    let product: Product
    @ObservedObject var installer: AppInstaller

    var body: some View {
        // 1.4.2: the load hangs on this container, which stays on screen (it used to hang on the «no versions» text, which
        // the loading spinner replaced at once, and SwiftUI cancelled the load with it: «Не удалось загрузить версии: отменено»).
        VStack(spacing: 16) { content }
            .task { if installer.releases.isEmpty { await installer.refresh(beta: false) } }
    }

    @ViewBuilder private var content: some View {
        if let r = installer.latest {
            AppInstallCard(product: product, installer: installer, release: r, beta: false)
            if !r.localizedNotes.isEmpty { NotesCard(title: T("Что нового"), text: r.localizedNotes) }
        } else if let err = installer.feedError {
            VStack(alignment: .leading, spacing: 10) {
                Label(err, systemImage: "exclamationmark.icloud").font(Font2.rounded(13)).foregroundColor(Palette.warning)
                    .fixedSize(horizontal: false, vertical: true)
                Button(T("Проверить ещё раз")) { Task { await installer.refresh(beta: false) } }.buttonStyle(SecondaryButtonStyle())
            }
            .card()
        } else if installer.loading {
            ProgressView().tint(Palette.sky).frame(maxWidth: .infinity).padding(.vertical, 16)
        } else {
            Text(T("Версий пока нет.")).font(Font2.rounded(15)).foregroundColor(Palette.muted).frame(maxWidth: .infinity)
                .padding(.vertical, 16)
        }
    }
}

/// 1.4.1 (owner 05.12: «нет возможности выставлять беты SkyClient и прочее — публиковать, продвигать, снимать»): the
/// owner's controls for an app's channels. A new build comes from Files; the server makes the delta itself.
struct AppAdminCard: View {
    let product: Product
    @ObservedObject var installer: AppInstaller
    @State private var picking = false
    @State private var channel = "beta"
    @State private var notes = ""
    @State private var busy: String?
    @State private var error: String?
    @State private var confirmRemove: (channel: String, release: AppRelease)?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                SparkIcon(systemName: "shippingbox.fill", size: 34)
                Text(T("Выпуск %@", product.name)).font(Font2.rounded(17, .semibold)).foregroundColor(Palette.text)
                Spacer()
                if busy != nil { ProgressView().tint(Palette.sky) }
            }
            ConnectedButtons(items: [(id: "beta", title: T("В бету")), (id: "public", title: T("В открытый"))], selection: $channel)
            TextField(T("Что нового (по-русски, строки «- …»)"), text: $notes)
                .font(Font2.rounded(15)).foregroundColor(Palette.text)
                .padding(.horizontal, 14).frame(minHeight: 48)
                .background(RoundedRectangle(cornerRadius: Shape3.medium, style: .continuous).fill(Palette.surface2))
            Button { picking = true } label: { Label(T("Выложить IPA"), systemImage: "square.and.arrow.up") }
                .buttonStyle(PrimaryButtonStyle(enabled: busy == nil))
                .disabled(busy != nil)
            if let b = installer.betaReleases.first {
                HStack(spacing: 8) {
                    Text(T("Бета %@ (%@)", b.version, String(b.build))).font(Font2.rounded(14, .medium)).foregroundColor(Palette.muted)
                    Spacer(minLength: 4)
                    Button(T("В открытый доступ")) { act(T("Продвигаю…")) { try await AppFeedAPI.promote(product.id, build: b.build) } }
                        .buttonStyle(SecondaryButtonStyle(tint: Palette.success)).disabled(busy != nil)
                    Button(T("Снять")) { confirmRemove = ("beta", b) }
                        .buttonStyle(SecondaryButtonStyle(tint: Palette.danger)).disabled(busy != nil)
                }
            }
            ForEach(installer.releases) { r in
                HStack(spacing: 8) {
                    Text(T("Открытая %@ (%@)", r.version, String(r.build))).font(Font2.rounded(14, .medium)).foregroundColor(Palette.muted)
                    Spacer(minLength: 4)
                    Button(T("Снять")) { confirmRemove = ("public", r) }
                        .buttonStyle(SecondaryButtonStyle(tint: Palette.danger)).disabled(busy != nil)
                }
            }
            if let busy { Text(busy).font(Font2.rounded(13)).foregroundColor(Palette.muted) }
            if let error {
                Label(error, systemImage: "exclamationmark.triangle.fill").font(Font2.rounded(13)).foregroundColor(Palette.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .card()
        .task { if installer.releases.isEmpty { await installer.refresh(beta: false) } }
        .fileImporter(isPresented: $picking, allowedContentTypes: [UTType(filenameExtension: "ipa") ?? .data]) { result in
            guard case .success(let url) = result else { return }
            let ch = channel, text = notes
            act(T("Загружаю IPA…")) {
                let ok = url.startAccessingSecurityScopedResource()
                defer { if ok { url.stopAccessingSecurityScopedResource() } }
                try await AppFeedAPI.upload(product.id, ipa: url, channel: ch, notes: text)
                notes = ""
            }
        }
        .alert(T("Снять версию?"), isPresented: Binding(get: { confirmRemove != nil }, set: { if !$0 { confirmRemove = nil } }),
               presenting: confirmRemove) { c in
            Button(T("Отмена"), role: .cancel) {}
            Button(T("Снять"), role: .destructive) {
                act(T("Снимаю…")) { try await AppFeedAPI.remove(product.id, channel: c.channel, build: c.release.build) }
            }
        } message: { c in
            Text(T("%@ %@ пропадёт из %@. Установленные копии продолжат работать.", product.name, c.release.version,
                   c.channel == "beta" ? T("беты") : T("открытого канала")))
        }
    }

    private func act(_ what: String, _ job: @escaping () async throws -> Void) {
        busy = what
        error = nil
        Task {
            do {
                try await job()
                Haptics.success()
                await installer.refresh(beta: true)
                await installer.refresh(beta: false)
            } catch {
                self.error = error.localizedDescription
                Haptics.error()
            }
            busy = nil
        }
    }
}
