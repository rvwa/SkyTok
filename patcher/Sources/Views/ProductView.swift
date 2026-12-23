// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
import SwiftUI
import UIKit

struct ProductIcon: View {
    let product: Product
    var size: CGFloat = 64

    var body: some View {
        Group {
            if product.kind == "skytok" && !(product.icon ?? "").hasPrefix("/store/media/") {
                Brand.logo.resizable().scaledToFill()
            } else if let url = AccountAPI.absolute(product.icon) {
                AsyncImage(url: url) { phase in
                    if let img = phase.image { img.resizable().scaledToFill() } else { Palette.surface2 }
                }
            } else {
                Palette.surface2
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
        .accessibilityHidden(true)
    }
}

struct PatcherUpdateBanner: View {
    @EnvironmentObject var model: PatcherModel
    @ObservedObject private var updater = SelfUpdater.shared
    let release: GHRelease

    var body: some View {
        // 1.4.19: with a certificate of this SkyStore's team it updates itself; otherwise the IPA to re-sign by hand
        if SelfUpdater.blocker(model.identity) == nil, release.patcherIPA != nil {
            selfUpdate
        } else {
            Link(destination: release.patcherIPA?.browserDownloadUrl ?? release.htmlUrl) {
                HStack(spacing: 12) {
                    SparkIcon(systemName: "arrow.up.circle.fill", size: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(T("Новый SkyStore %@", release.patcherVersion ?? "")).font(Font2.rounded(16, .semibold)).foregroundColor(Palette.text)
                        Text(T("Скачай IPA и переподпиши")).font(Font2.rounded(13)).foregroundColor(Palette.muted)
                    }
                    Spacer()
                    Image(systemName: "arrow.up.right").foregroundColor(Palette.sky)
                }
                .card(padding: 14, fill: Palette.container)
            }
        }
    }

    private var selfUpdate: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                SparkIcon(systemName: "arrow.up.circle.fill", size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(T("Новый SkyStore %@", release.patcherVersion ?? "")).font(Font2.rounded(16, .semibold)).foregroundColor(Palette.text)
                    Text(status).font(Font2.rounded(13))
                        .foregroundColor(isFailed ? Palette.warning : Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                if updater.phase.isBusy { ProgressView().tint(Palette.sky) }
            }
            if !updater.phase.isBusy && updater.phase != .waitingForInstaller {
                Button {
                    updater.start(release)
                } label: {
                    Label(isFailed ? T("Повторить") : T("Обновить сейчас"), systemImage: "arrow.down.circle.fill")
                }
                .buttonStyle(PrimaryButtonStyle())
            }
        }
        .card(padding: 14, fill: Palette.container)
    }

    private var isFailed: Bool { if case .failed = updater.phase { return true } else { return false } }

    private var status: String {
        switch updater.phase {
        case .idle: return T("Обновится сам и подпишется твоим сертификатом. Данные и вход останутся.")
        case .downloading(let got, let total):
            return total > 0 ? T("Загрузка %@ из %@", Format.bytes(got), Format.bytes(total)) : T("Загрузка…")
        case .signing: return T("Подписываю сертификатом…")
        case .waitingForInstaller: return T("Подтверди установку в окне iOS. SkyStore закроется и обновится.")
        case .failed(let why): return why
        }
    }
}

// MARK: - Product page

struct ProductView: View {
    @EnvironmentObject var model: PatcherModel
    @EnvironmentObject var account: AccountStore
    @EnvironmentObject var catalog: AppCatalog
    let product: Product

    @State private var choosing = false
    @State private var chosen: BuildMode?
    @State private var notesExpanded = false
    @State private var showOptions = false
    @State private var pickingPhoto = false
    @State private var inputError: String?
    @State private var author: PublicUser?
    @State private var showAuthor = false
    @State private var aboutOpen = false
    @State private var snack: String?
    @State private var editing = false
    @State private var popup: PageButton?

    /// 1.4.22 (server 19.12): the author of a product (and the owner) changes its icon and banner; the server checks it.
    private var canDecorate: Bool { account.user != nil && (account.user?.uid == product.author.uid || account.isOwner) }

    private var isSkyTok: Bool { product.kind == "skytok" }

    var body: some View {
        VStack(spacing: 0) {
        ScreenHeader(title: product.name) {
            if model.isLoadingFeed { ProgressView().tint(Palette.sky).padding(.trailing, 12) }
            // 1.4.23: as in the reference, the author (and the owner) edit an app from a request with the pencil
            if canDecorate && product.community == true {
                Button { editing = true } label: {
                    Image(systemName: "pencil").font(.system(size: 20, weight: .semibold)).foregroundColor(Palette.text).frame(width: 44, height: 44)
                }
                .accessibilityLabel(T("Изменить"))
            }
        }
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 16) {
                    Color.clear.frame(height: 0).id("top")
                    Group {
                    if let upd = model.patcherUpdate { PatcherUpdateBanner(release: upd) }
                    if product.banner != nil {
                        RemoteImage(path: product.banner)
                            .frame(maxWidth: .infinity).aspectRatio(16 / 9, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: Shape3.large, style: .continuous))
                            .accessibilityHidden(true)
                            .transition(.opacity)
                    }
                    hero
                    if product.unreviewed == true { UnreviewedNotice() }
                    }
                    if isSkyTok {
                        if model.phase != .idle {
                            ProgressCard().transition(.scale(scale: 0.96).combined(with: .opacity))
                        }
                        // 1.4.22: the install action in its own container, like the reference product page
                        VStack(alignment: .leading, spacing: 12) {
                            downloadButton
                            notices
                        }
                        .card(padding: 14)
                    }
                    if product.kind == "app" { appSection }
                    aboutCard
                    links
                    if isSkyTok {
                        whatsNew
                        optionsCard
                    }
                    ReviewsSection(product: product)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 40)
                .animation(.spring(response: 0.45, dampingFraction: 0.85), value: model.phase.kind)
                .animation(.spring(response: 0.45, dampingFraction: 0.85), value: model.versionStatus)
            }
            .refreshable {
                await model.refresh()
                await account.loadReviews(product.id)
            }
            .onChange(of: model.phase.kind) { kind in
                guard kind != -1 else { return }
                withAnimation(.spring(response: 0.5, dampingFraction: 0.9)) { proxy.scrollTo("top", anchor: .top) }
            }
        }
        }
        .background(Backdrop())
        .snackbar($snack)
        .task {
            await account.loadReviews(product.id)
            if let uid = product.author.uid { author = await account.person(uid) }
        }
        .sheet(isPresented: $choosing, onDismiss: {
            // The next sheet (the export question) can open only after this one is gone.
            guard let m = chosen else { return }
            chosen = nil
            if m == .jailbreak { model.requestJailbreak() } else { model.requestBuild(m) }
        }) {
            DownloadSheet(chosen: $chosen).environmentObject(model)
        }
        .sheet(isPresented: Binding(get: { model.pendingExport != nil }, set: { if !$0 { model.pendingExport = nil } })) {
            ExportMethodSheet().environmentObject(model)
        }
        .sheet(isPresented: $showAuthor) { if let author { ProfileSheet(user: author) } }
        .sheet(item: Binding(get: { popup.map { Popup(button: $0) } }, set: { if $0 == nil { popup = nil } })) { p in TextPopup(button: p.button) }
        .background(NavigationLink(isActive: $editing) { EditAppView(id: product.id) } label: { EmptyView() }.hidden())
        .sheet(isPresented: $pickingPhoto) {
            PhotoPicker { data in
                pickingPhoto = false
                guard let data else { return }
                do { try model.setCustomIcon(data); Haptics.success() } catch { inputError = error.localizedDescription }
            }
        }
    }

    private var hero: some View {
        HStack(alignment: .top, spacing: 16) {
            ProductIcon(product: product, size: 96)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(product.name).font(Font2.rounded(28, .bold)).foregroundColor(Palette.text)
                    if product.verified == true { VerifiedMark(size: 20) }
                }
                Button {
                    if author != nil { Haptics.selection(); showAuthor = true }
                } label: {
                    HStack(spacing: 6) {
                        AvatarView(path: author?.avatar, size: 22, fallback: product.author.name)
                        if let a = author {
                            NickText(text: a.nick, style: a.style, size: 15)
                        } else {
                            Text(product.author.name).font(Font2.rounded(15, .semibold)).foregroundColor(Palette.text)
                        }
                        if let b = author?.style?.badges, !b.isEmpty { BadgeRow(badges: b, size: 16, limit: 4) }
                    }
                    .frame(minHeight: 32)
                }
                .buttonStyle(.plain)
                HStack(spacing: 6) {
                    let r = account.reviews[product.id]?.summary ?? product.rating ?? .empty
                    if r.count > 0 {
                        Image(systemName: "star.fill").font(.system(size: 12)).foregroundColor(Palette.warning)
                        Text("\(Format.rating(r.avg)) · \(r.count)").font(Font2.rounded(14, .medium)).foregroundColor(Palette.muted)
                    }
                }
                HStack(spacing: 6) {
                    if isSkyTok, let v = model.selectedRelease?.baseVersion { TonalChip(text: v) }
                    if let l = product.license, !l.isEmpty { TonalChip(text: l, tint: Palette.muted) }
                }
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: Download

    /// 1.3.2 (owner: «если у тебя и так скачана и выбрана последняя версия, вместо «Скачать» написано «Переустановить»»).
    private var downloadTitle: String {
        guard let r = model.selectedRelease else { return T("Скачать") }
        if model.isInstalled(r) { return T("Переустановить") }
        if model.betaPick != nil { return T("Скачать %@", r.baseVersion) }
        if model.updateAvailable { return T("Обновить") }
        return T("Скачать")
    }

    private var downloadIcon: String {
        guard let r = model.selectedRelease else { return "arrow.down.circle.fill" }
        if model.isInstalled(r) { return "arrow.clockwise.circle.fill" }
        return model.updateAvailable ? "arrow.down.app.fill" : "arrow.down.circle.fill"
    }

    @ViewBuilder private var downloadButton: some View {
        if model.selectedRelease == nil {
            if let err = model.feedError {
                VStack(alignment: .leading, spacing: 10) {
                    Label(err, systemImage: "exclamationmark.icloud")
                        .font(Font2.rounded(13)).foregroundColor(Palette.warning)
                        .fixedSize(horizontal: false, vertical: true)
                    Button(T("Проверить ещё раз")) { Task { await model.refresh() } }
                        .buttonStyle(SecondaryButtonStyle())
                }
                .card()
            } else {
                HStack(spacing: 10) {
                    ProgressView().tint(Palette.sky)
                    Text(T("Загружаю версии…")).font(Font2.rounded(15)).foregroundColor(Palette.muted)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
            }
        } else {
            Button {
                Haptics.tap()
                choosing = true
            } label: {
                Label(downloadTitle, systemImage: downloadIcon)
            }
            .buttonStyle(PrimaryButtonStyle(enabled: !model.phase.isBusy))
            .disabled(model.phase.isBusy)
        }
    }

    @ViewBuilder private var notices: some View {
        if let r = model.selectedRelease, model.isRevoked(r) {
            Label(T("Эта версия отключена: мод в ней не работает."), systemImage: "nosign")
                .font(Font2.rounded(13, .medium)).foregroundColor(Palette.danger)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        if model.betaPick != nil {
            notice(T("Выбрана бета-версия."), icon: "flask.fill", button: T("Обычная версия")) { model.clearBetaPick() }
        }
    }

    private func notice(_ text: String, icon: String, button: String, action: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            Label(text, systemImage: icon).font(Font2.rounded(13)).foregroundColor(Palette.warning)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button(button, action: action).buttonStyle(SecondaryButtonStyle()).disabled(model.phase.isBusy)
        }
    }

    // MARK: An app (1.4.0, SkyClient)

    @ViewBuilder private var appSection: some View {
        let installer = catalog.installer(for: product)
        AppReleaseSection(product: product, installer: installer)
    }

    // MARK: About

    private var aboutCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(T("Описание")).font(Font2.rounded(17, .semibold)).foregroundColor(Palette.text)
            Text(product.localizedDescription).font(Font2.rounded(15)).foregroundColor(Palette.muted)
                .lineLimit(aboutOpen ? nil : 4)
                .fixedSize(horizontal: false, vertical: true)
            if product.localizedDescription.count > 180 {
                Button(aboutOpen ? T("Свернуть") : T("Подробнее")) {
                    Haptics.selection()
                    withAnimation(Motion.spatial) { aboutOpen.toggle() }
                }
                .font(Font2.rounded(15, .semibold)).foregroundColor(Palette.sky)
                .frame(minHeight: 36)
                .buttonStyle(.plain)
            }
        }
        .card()
    }

    private var links: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if let s = product.source, let url = URL(string: s) { LinkChip(title: T("Исходный код"), icon: "chevron.left.forwardslash.chevron.right", url: url) }
                if let s = product.telegram, let url = URL(string: s) { LinkChip(title: "Telegram", icon: "paperplane", url: url) }
                if let s = product.site, let url = URL(string: s) { LinkChip(title: T("Сайт"), icon: "globe", url: url) }
                ForEach(product.buttons ?? [], id: \.self) { b in
                    if let s = b.url, let url = URL(string: s), url.scheme == "https" {
                        LinkChip(title: b.title, icon: "arrow.up.right", url: url)
                    } else if b.text != nil {
                        Button { popup = b } label: {
                            Label(b.title, systemImage: "text.alignleft").font(Font2.rounded(15, .semibold)).foregroundColor(Palette.text)
                                .padding(.horizontal, 14).frame(height: 40)
                                .background(Capsule().fill(Palette.surface2))
                                .ripple(cornerRadius: 20)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    // MARK: What's new / versions

    /// Owner 26.11: «чендж лог по кнопке раскрывается» — the whole list is hidden until the header is tapped.
    @ViewBuilder private var whatsNew: some View {
        if let r = model.selectedRelease, !r.localizedNotes.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Button {
                    Haptics.selection()
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.86)) { notesExpanded.toggle() }
                } label: {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(T("Что нового")).font(Font2.rounded(17, .semibold)).foregroundColor(Palette.text)
                            Text([r.title, Format.date(r.publishedAt)].joined(separator: " · "))
                                .font(Font2.rounded(13)).foregroundColor(Palette.muted).lineLimit(1)
                        }
                        Spacer()
                        Image(systemName: "chevron.down")
                            .font(.system(size: 14, weight: .semibold)).foregroundColor(Palette.sky)
                            .rotationEffect(.degrees(notesExpanded ? 180 : 0))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if notesExpanded {
                    Text(r.localizedNotes).font(Font2.rounded(14)).foregroundColor(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                        .transition(.opacity)
                    CopyNotesButton(text: r.localizedNotes)
                        .font(Font2.rounded(13, .semibold)).foregroundColor(Palette.sky)
                        .buttonStyle(.plain)
                }
            }
            .card()
        }
    }

    private var optionsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            disclosure(T("Параметры установки"), icon: "slider.horizontal.3", open: $showOptions)
            if showOptions {
                OptionsCard(pickPhoto: { pickingPhoto = true })
                if let inputError {
                    Label(inputError, systemImage: "exclamationmark.triangle.fill")
                        .font(Font2.rounded(13)).foregroundColor(Palette.danger)
                }
            }
        }
        .card()
    }

    private func disclosure(_ title: String, icon: String, open: Binding<Bool>) -> some View {
        Button {
            Haptics.selection()
            withAnimation(.spring()) { open.wrappedValue.toggle() }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: icon).foregroundColor(Palette.sky)
                Text(title).font(Font2.rounded(17, .semibold)).foregroundColor(Palette.text)
                Spacer()
                Image(systemName: "chevron.down").rotationEffect(.degrees(open.wrappedValue ? 180 : 0)).foregroundColor(Palette.muted)
            }
            .frame(minHeight: 32)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Download: the way to install

struct DownloadSheet: View {
    @EnvironmentObject var model: PatcherModel
    @Environment(\.dismiss) private var dismiss
    @Binding var chosen: BuildMode?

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
                        }
                        .accessibilityLabel(T("Закрыть"))
                    }
                    .padding(.top, 20)
                    if let r = model.selectedRelease {
                        Text(tiktokLine(r)).font(Font2.rounded(13)).foregroundColor(Palette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    method(.install, icon: "checkmark.seal.fill", title: T("С сертификатом"),
                           detail: T("Подпишет и сразу установит. Нужен свой .p12 и профиль."), blocker: model.installBlocker)
                    if model.identity == nil {
                        Button {
                            dismiss()
                            model.openTab = .signing
                        } label: { Label(T("Добавить сертификат"), systemImage: "plus.circle") }
                        .buttonStyle(SecondaryButtonStyle())
                    }
                    method(.export, icon: "doc.zipper", title: T("IPA без подписи"),
                           detail: T("Для AltStore, SideStore, eSign, Feather или TrollStore."), blocker: model.exportBlocker)
                    method(.jailbreak, icon: "terminal.fill", title: T("Джейлбрейк"),
                           detail: T("Для Dopamine: SkyStore ставит мод сам, без TrollStore и без ошибки 175."), blocker: model.jailbreakBlocker)
                    if let r = model.selectedRelease, let deb = r.debPackage { DebRow(release: r, asset: deb) }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 30)
            }
        }
        .preferredColorScheme(.dark)
    }

    private func tiktokLine(_ r: GHRelease) -> String {
        let base = r.title
        guard let a = r.tiktokIPA else { return base }
        return model.hasTikTokForSelected
            ? T("%@ · TikTok %@ уже скачан", base, model.modTarget)
            : T("%@ · TikTok %@ скачается при сборке (%@)", base, model.modTarget, Format.bytes(a.size))
    }

    private func method(_ m: BuildMode, icon: String, title: String, detail: String, blocker: String?) -> some View {
        let ok = blocker == nil && !model.phase.isBusy
        return Button {
            guard ok else { return }
            Haptics.tap()
            chosen = m
            dismiss()
        } label: {
            HStack(spacing: 14) {
                SparkIcon(systemName: icon, size: 40)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(Font2.rounded(17, .semibold)).foregroundColor(ok ? Palette.text : Palette.muted)
                    Text(blocker ?? detail).font(Font2.rounded(13)).foregroundColor(blocker == nil ? Palette.muted : Palette.warning)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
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

/// 1.4.29: «Файл .deb» — the same row as the install methods, but it only saves a file: the download, its error and the
/// result stay in the row, and the sheet stays open under the system picker.
struct DebRow: View {
    @StateObject private var deb = DebDownload()
    let release: GHRelease
    let asset: GHAsset

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button { deb.tap(release, asset) } label: {
                HStack(spacing: 14) {
                    SparkIcon(systemName: "shippingbox.fill", size: 40)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(T("Файл .deb")).font(Font2.rounded(17, .semibold)).foregroundColor(Palette.text)
                        Text(status).font(Font2.rounded(13)).foregroundColor(isFailed ? Palette.warning : Palette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                    if !deb.isBusy {
                        Image(systemName: trailingIcon).foregroundColor(isSaved ? Palette.success : Palette.muted)
                            .accessibilityHidden(true)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(deb.isBusy)
            .accessibilityHint(isFailed ? T("Повторить") : "")
            if deb.isBusy {
                HStack(spacing: 12) {
                    progress.tint(Palette.sky)
                    Button(T("Отмена")) { deb.cancel() }
                        .buttonStyle(SecondaryButtonStyle())
                }
                .transition(.opacity)
            }
        }
        .card(padding: 14)
        .animation(Motion.effects, value: deb.isBusy)
        .onDisappear { deb.cancel() }
    }

    @ViewBuilder private var progress: some View {
        if case .downloading(let got, let total) = deb.state, total > 0 {
            ProgressView(value: Double(min(got, total)), total: Double(total)).progressViewStyle(.linear)
        } else {
            ProgressView().frame(maxWidth: .infinity)
        }
    }

    private var isFailed: Bool { if case .failed = deb.state { return true } else { return false } }
    private var isSaved: Bool { if case .saved = deb.state { return true } else { return false } }

    private var trailingIcon: String {
        switch deb.state {
        case .failed: return "arrow.clockwise"
        case .saved: return "checkmark"
        case .ready: return "folder"
        default: return "arrow.down.to.line"
        }
    }

    private var status: String {
        switch deb.state {
        case .idle: return T("Для джейлбрейка, %@. Выбери, куда сохранить.", Format.bytes(asset.size))
        case .downloading(let got, let total): return T("Загрузка %@ из %@", Format.bytes(got), Format.bytes(total))
        case .verifying: return T("Проверяю SHA-256…")
        case .ready: return T("Скачан. Нажми, чтобы выбрать, куда сохранить.")
        case .saved(let folder): return T("Сохранено в «%@»", folder)
        case .failed(let why): return why
        }
    }
}

/// «Копировать чендж-лог» (1.2.0): the notes as shown (in the patcher's language) to the clipboard.
struct CopyNotesButton: View {
    let text: String
    @State private var copied = false

    var body: some View {
        Button {
            UIPasteboard.general.string = text
            Haptics.success()
            withAnimation(.spring()) { copied = true }
            Task {
                try? await Task.sleep(nanoseconds: 1_600_000_000)
                withAnimation(.spring()) { copied = false }
            }
        } label: {
            Label(copied ? T("Скопировано") : T("Копировать"), systemImage: copied ? "checkmark" : "doc.on.doc")
        }
    }
}

enum Markdown {
    /// **bold** in translated strings (a plain String passed to Text is shown verbatim).
    static func attributed(_ s: String) -> AttributedString {
        (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(s)
    }
}

private struct Popup: Identifiable { let button: PageButton; var id: String { button.title } }

/// The text behind a page button that is not a link.
struct TextPopup: View {
    @Environment(\.dismiss) private var dismiss
    let button: PageButton

    var body: some View {
        ZStack {
            Palette.bg.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text(button.title).font(Font2.rounded(22, .bold)).foregroundColor(Palette.text)
                        Spacer()
                        Button { dismiss() } label: {
                            Image(systemName: "xmark.circle.fill").font(.system(size: 26)).foregroundColor(Palette.muted).frame(width: 44, height: 44)
                        }
                        .accessibilityLabel(T("Закрыть"))
                    }
                    .padding(.top, 16)
                    Text(button.text ?? "").font(Font2.rounded(16)).foregroundColor(Palette.text).textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 16)
            }
        }
        .preferredColorScheme(.dark)
    }
}

/// The check mark of an app the owner vouches for: only the mark, as in the reference.
struct VerifiedMark: View {
    var size: CGFloat = 18
    var body: some View {
        Image(systemName: "checkmark.seal.fill").font(.system(size: size)).foregroundColor(Palette.sky)
            .accessibilityLabel(T("Проверено"))
    }
}

/// On the page of an app nobody has reviewed yet.
struct UnreviewedNotice: View {
    var body: some View {
        Text(T("Это приложение ещё никто не проверял. В нём может быть что угодно, вплоть до вирусов."))
            .font(Font2.rounded(15)).foregroundColor(Palette.text).fixedSize(horizontal: false, vertical: true)
            .padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Palette.danger.opacity(0.18)))
    }
}
