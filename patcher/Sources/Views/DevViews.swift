// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
import SwiftUI
import UIKit

// 1.4.23 (owner 19.12: «заявки … с таким же интерфейсом и функциями, как в эталонном сторе … галочка … перед
// подтверждением заявки я могу скачать приложение»). Account → «Мои приложения»: the author's apps and «Предложить»;
// an app's page in the editor (pictures, texts in several languages, buttons) and its releases (IPA). Account →
// «Модерация» for the owner and developers: requests, releases waiting (the IPA can be downloaded first), all apps.
// The server (store.mjs) decides who may do what.

enum MediaPick: String, Identifiable { case icon, banner; var id: String { rawValue } }

/// A picture from the server by its path; a tonal block while it loads or when there is none.
struct RemoteImage: View {
    let path: String?

    var body: some View {
        if let url = AccountAPI.absolute(path) {
            AsyncImage(url: url) { phase in
                if let img = phase.image { img.resizable().scaledToFill() } else { Palette.surface2 }
            }
        } else {
            Palette.surface2
        }
    }
}

/// An app's icon from a request, or its first letter while it has none.
struct StoreAppIcon: View {
    let path: String?
    let name: String
    var size: CGFloat = 48

    var body: some View {
        Group {
            if path != nil { RemoteImage(path: path) } else {
                ZStack {
                    Palette.surface2
                    Text(String(name.prefix(1)).uppercased()).font(Font2.rounded(size * 0.42, .bold)).foregroundColor(Palette.sky)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// A small coloured label: a status, «beta».
struct StatusPill: View {
    let text: String
    var tint: Color = Palette.sky

    var body: some View {
        Text(text).font(Font2.rounded(13, .semibold)).foregroundColor(tint).lineLimit(1)
            .padding(.horizontal, 10).frame(height: 26)
            .background(Capsule().fill(tint.opacity(0.16)))
    }
}

/// A text field with its label above and a note under it.
struct FormField: View {
    let title: String
    @Binding var text: String
    var note: String? = nil
    var limit = 300
    var lines = 1
    var keyboard: UIKeyboardType = .default

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(Font2.rounded(14, .semibold)).foregroundColor(Palette.muted)
            Group {
                if lines > 1 {
                    TextEditor(text: $text).frame(minHeight: CGFloat(lines) * 24).padding(8)
                } else {
                    TextField("", text: $text).padding(.horizontal, 14).frame(minHeight: 50)
                }
            }
            .font(Font2.rounded(16)).foregroundColor(Palette.text)
            .keyboardType(keyboard)
            .textInputAutocapitalization(keyboard == .URL || keyboard == .asciiCapable ? .never : .sentences)
            .disableAutocorrection(keyboard == .URL || keyboard == .asciiCapable)
            .background(RoundedRectangle(cornerRadius: Shape3.medium, style: .continuous).fill(Palette.surface))
            .onChange(of: text) { t in if t.count > limit { text = String(t.prefix(limit)) } }
            if let note { Text(note).font(Font2.rounded(13)).foregroundColor(Palette.muted).fixedSize(horizontal: false, vertical: true) }
        }
    }
}

/// Which language a text is being written in: as written first («Основной»), or a translation.
struct LanguageChips: View {
    @Binding var chosen: String

    var body: some View {
        HStack(spacing: 6) {
            ForEach([("main", T("Основной")), ("ru", "RU"), ("uk", "UK"), ("en", "EN"), ("be", "BE")], id: \.0) { key, title in
                FilterChip(title: title, on: chosen == key) { withAnimation(Motion.spatialFast) { chosen = key } }
            }
        }
    }
}

/// The floating «+ Предложить» at the bottom right.
struct ExtendedFAB: View {
    let title: String
    let icon: String
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            Label(title, systemImage: icon).font(Font2.rounded(16, .semibold)).foregroundColor(Palette.onSky)
                .padding(.horizontal, 20).frame(height: 56)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Palette.sky))
                .ripple(cornerRadius: 16, color: Palette.onSky)
                .shadow(color: .black.opacity(0.35), radius: 8, y: 3)
        }
        .buttonStyle(.plain)
    }
}

/// The icon and the cover side by side, as in the reference's editor: a tap replaces one. Local data (a new request)
/// or the server's pictures (the editor).
struct MediaPickers: View {
    var icon: Data? = nil
    var banner: Data? = nil
    var iconPath: String? = nil
    var bannerPath: String? = nil
    let name: String
    let pick: (MediaPick) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                Button { pick(.icon) } label: {
                    Group {
                        if let icon, let img = UIImage(data: icon) { Image(uiImage: img).resizable().scaledToFill() }
                        else if iconPath != nil { RemoteImage(path: iconPath) }
                        else { ZStack { Palette.surface2; Image(systemName: "photo.badge.plus").font(.system(size: 24)).foregroundColor(Palette.sky) } }
                    }
                    .frame(width: 88, height: 88)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .ripple(cornerRadius: 24)
                }
                .buttonStyle(.plain).accessibilityLabel(T("Иконка"))
                Button { pick(.banner) } label: {
                    Group {
                        if let banner, let img = UIImage(data: banner) { Image(uiImage: img).resizable().scaledToFill() }
                        else if bannerPath != nil { RemoteImage(path: bannerPath) }
                        else { ZStack { Palette.surface2; Image(systemName: "photo").font(.system(size: 22)).foregroundColor(Palette.sky) } }
                    }
                    .frame(maxWidth: .infinity).aspectRatio(16 / 9, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .ripple(cornerRadius: 20)
                }
                .buttonStyle(.plain).accessibilityLabel(T("Обложка"))
            }
            Text(T("Нажми на иконку или обложку, чтобы заменить. Обложка 16:9, до 600 КБ."))
                .font(Font2.rounded(13)).foregroundColor(Palette.muted).fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - My apps

struct MyAppsView: View {
    @EnvironmentObject var account: AccountStore
    @State private var page: MyApps?
    @State private var error: String?
    @State private var proposing = false
    @State private var editing: String?

    var body: some View {
        Pushed(title: T("Мои приложения")) {
            ZStack(alignment: .bottomTrailing) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(T("Публиковать можно приложения и моды для iPhone. Заявку проверяют, потом у приложения появляется страница, и выпуски можно загружать самому."))
                            .font(Font2.rounded(15)).foregroundColor(Palette.muted).fixedSize(horizontal: false, vertical: true)
                        if let error {
                            Label(error, systemImage: "exclamationmark.triangle.fill").font(Font2.rounded(14)).foregroundColor(Palette.warning)
                        }
                        if let page {
                            if page.apps.isEmpty {
                                Text(T("Пока ничего нет")).font(Font2.rounded(15)).foregroundColor(Palette.muted).padding(.top, 8)
                            }
                            ForEach(page.apps) { a in
                                NavigationLink(tag: a.id, selection: $editing) { EditAppView(id: a.id) } label: { row(a) }
                                    .buttonStyle(.plain)
                            }
                        } else if error == nil {
                            ProgressView(value: nil as Double?).progressViewStyle(.linear).tint(Palette.sky)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 100)
                }
                .refreshable { await load() }
                ExtendedFAB(title: T("Предложить"), icon: "plus") { proposing = true }
                    .padding(16)
                NavigationLink(isActive: $proposing) {
                    ProposeView(moderator: page?.moderator != nil) { id in
                        proposing = false
                        Task {
                            await load()
                            try? await Task.sleep(nanoseconds: 450_000_000)
                            editing = id
                        }
                    }
                } label: { EmptyView() }.hidden()
            }
        }
        .task { await load() }
        .onAppear { if page != nil { Task { await load() } } }
    }

    private func load() async {
        do { page = try await StoreAPI.mine(); error = nil } catch { self.error = StoreAPI.message(error) }
    }

    private func row(_ a: StoreApp) -> some View {
        HStack(spacing: 14) {
            StoreAppIcon(path: a.icon, name: a.name, size: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(a.name).font(Font2.rounded(17, .semibold)).foregroundColor(Palette.text).lineLimit(1)
                Text(a.bundle?.isEmpty == false ? a.bundle! : a.id).font(Font2.rounded(13)).foregroundColor(Palette.muted).lineLimit(1)
            }
            Spacer(minLength: 8)
            StatusPill(text: a.needsVersion ? T("нужна версия") : StoreStatus.word(a.status), tint: StoreStatus.tint(a.status))
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Palette.surface))
        .ripple(cornerRadius: 24)
    }
}

// MARK: - A request

struct ProposeView: View {
    let moderator: Bool
    let sent: (String) -> Void
    @State private var name = ""
    @State private var bundle = ""
    @State private var source = ""
    @State private var license = ""
    @State private var summary = ""
    @State private var description = ""
    @State private var open = false
    @State private var test = false
    @State private var icon: Data?
    @State private var banner: Data?
    @State private var picking: MediaPick?
    @State private var busy = false
    @State private var error: String?

    private var ready: Bool {
        !busy && open && icon != nil && name.trimmingCharacters(in: .whitespaces).count >= 2 && bundle.contains(".") && source.hasPrefix("https://")
    }

    var body: some View {
        Pushed(title: T("Заявка на публикацию")) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    MediaPickers(icon: icon, banner: banner, name: name) { picking = $0 }
                    Group {
                    FormField(title: T("Название"), text: $name, limit: 40)
                    FormField(title: "Bundle ID", text: $bundle, note: "com.example.app", limit: 120, keyboard: .asciiCapable)
                    FormField(title: T("Исходный код"), text: $source, note: T("ссылка на GitHub, Forgejo или другой открытый git"), keyboard: .URL)
                    FormField(title: T("Лицензия"), text: $license, note: "GPL-3.0, MIT, Apache-2.0…", limit: 60)
                    FormField(title: T("Кратко"), text: $summary, limit: 140)
                    FormField(title: T("Описание"), text: $description, limit: 6000, lines: 5)
                    }
                    checkRow(T("Весь исходный код открыт, и IPA собирается из него"), on: $open)
                    if moderator { checkRow(T("Тестовая заявка: проходит те же шаги, но в каталог не попадает"), on: $test) }
                    if let error {
                        Label(error, systemImage: "exclamationmark.triangle.fill").font(Font2.rounded(14)).foregroundColor(Palette.warning)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Button { Task { await send() } } label: {
                        if busy { ProgressView().tint(Palette.onSky) } else { Text(T("Отправить")) }
                    }
                    .buttonStyle(PrimaryButtonStyle(enabled: ready))
                    .disabled(!ready)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
            }
        }
        .sheet(item: $picking) { which in
            PhotoPicker { data in
                picking = nil
                guard let data else { return }
                let cfg = StoreSettings.shared.config.submit
                if which == .icon {
                    if let d = PictureFit.icon(data, maxKB: cfg.icon_max_kb) { icon = d } else { error = T("Эту картинку не получилось прочитать.") }
                } else if let d = PictureFit.banner(data, maxKB: cfg.banner_max_kb) { banner = d } else { error = T("Эту картинку не получилось прочитать.") }
            }
        }
    }

    private func checkRow(_ title: String, on: Binding<Bool>) -> some View {
        Button {
            Haptics.selection()
            on.wrappedValue.toggle()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: on.wrappedValue ? "checkmark.square.fill" : "square").font(.system(size: 22))
                    .foregroundColor(on.wrappedValue ? Palette.sky : Palette.muted)
                Text(title).font(Font2.rounded(15)).foregroundColor(Palette.text).multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 6).padding(.horizontal, 4)
            .contentShape(Rectangle())
            .ripple(cornerRadius: 12)
        }
        .buttonStyle(.plain)
    }

    private func send() async {
        busy = true
        defer { busy = false }
        do {
            let id = try await StoreAPI.propose(name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                                                bundle: bundle.trimmingCharacters(in: .whitespaces),
                                                source: source.trimmingCharacters(in: .whitespaces),
                                                license: license.trimmingCharacters(in: .whitespacesAndNewlines),
                                                summary: summary.trimmingCharacters(in: .whitespacesAndNewlines),
                                                description: description.trimmingCharacters(in: .whitespacesAndNewlines),
                                                icon: icon ?? Data(), banner: banner, test: test)
            Haptics.success()
            sent(id)
        } catch {
            self.error = StoreAPI.message(error)
            Haptics.error()
        }
    }
}

// MARK: - The editor of an app

struct EditAppView: View {
    @EnvironmentObject var account: AccountStore
    let id: String
    @State private var app: StoreApp?
    @State private var moderator: String?
    @State private var mine = false
    @State private var name = ""
    @State private var summaries: Texts = [:]
    @State private var descriptions: Texts = [:]
    @State private var lang = "main"
    @State private var source = ""
    @State private var license = ""
    @State private var buttons: [PageButton] = []
    @State private var addingButton = false
    @State private var picking: MediaPick?
    @State private var busy = false
    @State private var snack: String?
    @State private var refusing: Refusal?
    // a new release
    @State private var version = ""
    @State private var notes: Texts = [:]
    @State private var notesLang = "main"
    @State private var beta = false
    @State private var ipa: URL?
    @State private var sending: Double?
    @StateObject private var transfer = TransferBox()

    struct Refusal: Identifiable { let id: String; let title: String; let release: Bool }

    var body: some View {
        Pushed(title: app?.name ?? "") {
            ScrollView {
                if let a = app { content(a).padding(.horizontal, 16).padding(.bottom, 40) } else {
                    ProgressView(value: nil as Double?).progressViewStyle(.linear).tint(Palette.sky).padding(16)
                }
            }
        }
        .task { await load() }
        .snackbar($snack)
        .sheet(item: $picking) { which in
            PhotoPicker { data in
                picking = nil
                guard let data else { return }
                Task { await setMedia(which, data) }
            }
        }
        .sheet(isPresented: $addingButton) { ButtonSheet { buttons.append($0) } }
        .sheet(item: $refusing) { r in
            ReasonSheet(title: r.title) { note in
                Task { r.release ? await judgeRelease(r.id, "reject", note) : await judge("reject", note) }
            }
        }
        .sheet(item: $transfer.shared) { f in ShareSheet(items: [f.url]) }
    }

    @ViewBuilder private func content(_ a: StoreApp) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Group {
                if a.needsVersion {
                    Text(T("Загрузи версию в «Новый выпуск»: без неё заявка не уходит на проверку."))
                        .font(Font2.rounded(15, .semibold)).foregroundColor(StoreStatus.tint(a.status)).fixedSize(horizontal: false, vertical: true)
                } else if a.status != "approved" {
                    Text(StoreStatus.word(a.status) + ((a.note ?? "").isEmpty ? "" : ": " + (a.note ?? "")))
                        .font(Font2.rounded(15, .semibold)).foregroundColor(StoreStatus.tint(a.status))
                } else if let p = account.products.first(where: { $0.id == a.id }) {
                    NavigationLink { ProductView(product: p).navigationBarHidden(true) } label: {
                        Text(T("Открыть страницу")).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }
                pictures(a)
                FormField(title: T("Название"), text: $name, limit: 40)
                LanguageChips(chosen: $lang)
                FormField(title: T("Кратко"), text: binding($summaries, lang), limit: 140)
                FormField(title: T("Описание"), text: binding($descriptions, lang), limit: 6000, lines: 5)
                FormField(title: T("Исходный код"), text: $source, keyboard: .URL)
                FormField(title: T("Лицензия"), text: $license, limit: 60)
            }
            Group {
                Text(T("Кнопки на странице")).font(Font2.rounded(17, .semibold)).foregroundColor(Palette.text).padding(.top, 4)
                ForEach(Array(buttons.enumerated()), id: \.offset) { i, b in
                    HStack(spacing: 12) {
                        Image(systemName: b.url != nil ? "link" : "text.alignleft").foregroundColor(Palette.sky)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(b.title).font(Font2.rounded(15, .semibold)).foregroundColor(Palette.text)
                            Text(b.url ?? T("окно с текстом")).font(Font2.rounded(13)).foregroundColor(Palette.muted).lineLimit(1)
                        }
                        Spacer()
                        Button { withAnimation(Motion.spatial) { _ = buttons.remove(at: i) } } label: {
                            Image(systemName: "trash").foregroundColor(Palette.muted).frame(width: 44, height: 44)
                        }
                        .accessibilityLabel(T("Удалить"))
                    }
                }
                if buttons.count < 8 {
                    Button { addingButton = true } label: { Label(T("Добавить кнопку"), systemImage: "plus") }
                        .font(Font2.rounded(15, .semibold)).foregroundColor(Palette.sky).frame(minHeight: 40)
                }
                Button { Task { await save() } } label: { Text(T("Сохранить")) }
                    .buttonStyle(PrimaryButtonStyle(enabled: !busy))
                    .disabled(busy)
            }
            if moderator != nil { moderation(a) }
            if mine { newRelease(a) }
            if let rels = a.releases, !rels.isEmpty {
                SettingsSection(T("Выпуски"))
                ForEach(rels) { r in releaseRow(r, a) }
            }
        }
    }

    private func binding(_ texts: Binding<Texts>, _ key: String) -> Binding<String> {
        Binding(get: { texts.wrappedValue[key] ?? "" }, set: { texts.wrappedValue[key] = $0 })
    }

    private func pictures(_ a: StoreApp) -> some View {
        MediaPickers(iconPath: a.icon, bannerPath: a.banner, name: a.name) { picking = $0 }
    }

    /// For the owner and developers: decide here. «Sky» and the check mark are the owner's.
    private func moderation(_ a: StoreApp) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(T("Модерация") + " · " + StoreStatus.word(a.status) + ((a.note ?? "").isEmpty ? "" : ": " + (a.note ?? "")))
                .font(Font2.rounded(15, .semibold)).foregroundColor(Palette.text)
            FlowButtons {
                if a.status != "approved" && moderator == "owner" && !a.needsVersion {
                    Button(T("Одобрить")) { Task { await judge("approve") } }.buttonStyle(PrimaryButtonStyle(enabled: !busy))
                }
                if a.status == "pending" {
                    Button(T("Отклонить")) { refusing = Refusal(id: a.id, title: T("Отклонить «%@»", a.name), release: false) }
                        .buttonStyle(SecondaryButtonStyle(tint: Palette.danger))
                }
                if a.status == "approved" {
                    Button(T("Скрыть")) { Task { await judge("hide") } }.buttonStyle(SecondaryButtonStyle(tint: Palette.danger))
                }
                if moderator == "owner" {
                    Button(a.official == true ? T("Убрать из Sky") : T("В Sky")) { Task { await judge(a.official == true ? "unofficial" : "official") } }
                        .buttonStyle(SecondaryButtonStyle())
                    Button(a.verified == true ? T("Убрать галочку") : T("Поставить галочку")) {
                        Task { await judge(a.verified == true ? "unverify" : "verify") }
                    }
                    .buttonStyle(SecondaryButtonStyle(tint: Palette.success))
                }
            }
            .disabled(busy)
        }
        .card(padding: 16, fill: Palette.container)
    }

    @ViewBuilder private func newRelease(_ a: StoreApp) -> some View {
        Text(T("Новый выпуск")).font(Font2.rounded(22, .bold)).foregroundColor(Palette.text).padding(.top, 12)
        if a.status == "rejected" || a.status == "hidden" {
            Text(T("Заявка отклонена, загружать выпуски нельзя.")).font(Font2.rounded(15)).foregroundColor(Palette.muted)
        } else {
            FormField(title: T("Версия"), text: $version, note: T("как CFBundleShortVersionString в IPA"), limit: 40, keyboard: .asciiCapable)
            LanguageChips(chosen: $notesLang)
            FormField(title: T("Что нового"), text: binding($notes, notesLang), limit: 3000, lines: 3)
            Toggle(isOn: $beta) {
                Text(T("Бета (только тестерам)")).font(Font2.rounded(16)).foregroundColor(Palette.text)
            }
            .tint(Palette.accent)
            Button {
                DocumentPicker.shared.present(onPick: { url in
                    if url.pathExtension.lowercased() == "ipa" { ipa = url } else { snack = T("Нужен файл .ipa") }
                }, onCancel: {})
            } label: {
                Label(ipa?.lastPathComponent ?? T("Выбрать IPA"), systemImage: "square.and.arrow.up").lineLimit(1)
            }
            .buttonStyle(SecondaryButtonStyle())
            if let s = sending {
                ProgressView(value: s).tint(Palette.sky)
                Button(T("Отменить")) { transfer.cancel() }.buttonStyle(SecondaryButtonStyle(tint: Palette.danger))
            }
            Button { Task { await upload() } } label: { Text(T("Загрузить")) }
                .buttonStyle(PrimaryButtonStyle(enabled: sending == nil && !version.isEmpty && ipa != nil))
                .disabled(sending != nil || version.isEmpty || ipa == nil)
        }
    }

    private func releaseRow(_ r: StoreRelease, _ a: StoreApp) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(r.version).font(Font2.rounded(17, .semibold)).foregroundColor(Palette.text)
                if r.beta == true { StatusPill(text: "beta", tint: Palette.warning) }
                Spacer()
                StatusPill(text: StoreStatus.word(r.status), tint: StoreStatus.tint(r.status))
            }
            if let n = r.note, !n.isEmpty { Text(n).font(Font2.rounded(14)).foregroundColor(Palette.danger) }
            if let size = r.size {
                Text([Format.bytes(size), r.ipa_version.map { "IPA \($0) (\(r.ipa_build ?? 0))" }].compactMap { $0 }.joined(separator: " · "))
                    .font(Font2.rounded(13)).foregroundColor(Palette.muted)
            }
            if r.status == "pending" {
                HStack(spacing: 8) {
                    IPAButton(release: r.id, name: "\(a.id)-\(r.version).ipa", box: transfer)
                    if moderator != nil && (!mine || moderator == "owner") {
                        // the first version goes out with the app itself
                        if a.status == "approved" {
                            Button(T("Выпустить")) { Task { await judgeRelease(r.id, "approve") } }.buttonStyle(PrimaryButtonStyle(enabled: !busy))
                        }
                        Button(T("Отклонить")) { refusing = Refusal(id: r.id, title: T("Отклонить %@", r.version), release: true) }
                            .buttonStyle(SecondaryButtonStyle(tint: Palette.danger))
                    }
                }
                .disabled(busy)
            }
        }
        .card(padding: 14)
    }

    // MARK: actions

    private func load() async {
        do {
            let a = try await StoreAPI.app(id)
            let m = try? await StoreAPI.mine()
            moderator = m?.moderator
            mine = a.uid == account.user?.uid
            fill(a)
        } catch { snack = StoreAPI.message(error) }
    }

    private func fill(_ a: StoreApp) {
        app = a
        name = a.name
        summaries = a.summary ?? [:]
        descriptions = a.description ?? [:]
        source = a.source ?? ""
        license = a.license ?? ""
        buttons = a.buttons ?? []
    }

    private func clean(_ t: Texts) -> Texts { t.mapValues { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.value.isEmpty } }

    private func save() async {
        busy = true
        defer { busy = false }
        let fields: [String: Any] = [
            "name": name.trimmingCharacters(in: .whitespacesAndNewlines), "summary": clean(summaries), "description": clean(descriptions),
            "source": source.trimmingCharacters(in: .whitespaces), "license": license.trimmingCharacters(in: .whitespacesAndNewlines),
            "buttons": buttons.map { b -> [String: String] in b.url != nil ? ["title": b.title, "url": b.url!] : ["title": b.title, "text": b.text ?? ""] },
        ]
        do {
            fill(try await StoreAPI.save(id, fields))
            await account.loadProducts()
            Haptics.success()
            snack = T("Сохранено.")
        } catch { snack = StoreAPI.message(error); Haptics.error() }
    }

    private func judge(_ action: String, _ note: String = "") async {
        busy = true
        defer { busy = false }
        do {
            fill(try await StoreAPI.judgeApp(id, action, note: note))
            await account.loadProducts()
            Haptics.success()
        } catch { snack = StoreAPI.message(error); Haptics.error() }
    }

    private func judgeRelease(_ rid: String, _ action: String, _ note: String = "") async {
        busy = true
        defer { busy = false }
        do {
            try await StoreAPI.judgeRelease(rid, action, note: note)
            Haptics.success()
            snack = action == "approve" ? T("Выпуск опубликован") : T("Выпуск отклонён")
            await load()
        } catch { snack = StoreAPI.message(error); Haptics.error() }
    }

    private func setMedia(_ which: MediaPick, _ data: Data) async {
        let cfg = StoreSettings.shared.config.submit
        guard let d = which == .icon ? PictureFit.icon(data, maxKB: cfg.icon_max_kb) : PictureFit.banner(data, maxKB: cfg.banner_max_kb) else {
            snack = T("Эту картинку не получилось прочитать.")
            return
        }
        do {
            try await StoreAPI.setMedia(id, icon: which == .icon ? d : nil, banner: which == .banner ? d : nil)
            await load()
            await account.loadProducts()
            Haptics.success()
        } catch { snack = StoreAPI.message(error); Haptics.error() }
    }

    private func upload() async {
        guard let file = ipa else { return }
        sending = 0
        defer { sending = nil }
        do {
            let rid = try await StoreAPI.newRelease(id, version: version.trimmingCharacters(in: .whitespaces), notes: clean(notes), beta: beta)
            let status = try await transfer.transfer.upload(file, release: rid) { p in sending = p }
            Haptics.success()
            snack = status == "approved" ? T("Выпуск опубликован") : T("Выпуск отправлен на проверку")
            version = ""; notes = [:]; ipa = nil
            await load()
        } catch is CancellationError {
            snack = T("Загрузка отменена.")
        } catch {
            snack = (error as? URLError)?.code == .cancelled ? T("Загрузка отменена.") : StoreAPI.message(error)
            Haptics.error()
        }
    }
}

/// Buttons in rows that wrap when they do not fit (iOS 15 has no Layout: two rows at most).
struct FlowButtons<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        ViewThatFitsCompat { HStack(spacing: 8) { content() } } fallback: { VStack(alignment: .leading, spacing: 8) { content() } }
    }
}

/// HStack when it fits the width, otherwise VStack (ViewThatFits is iOS 16). The row's natural width is measured on a
/// hidden copy behind the view and compared with the width there is; both preferences are read on the view itself
/// (20.12, owner's photo 332424: read inside the background they never arrived, the row stayed one line wider than the
/// screen and pushed the whole editor off to the left).
struct ViewThatFitsCompat<A: View, B: View>: View {
    @ViewBuilder var first: () -> A
    @ViewBuilder var fallback: () -> B
    @State private var need: CGFloat = 0
    @State private var have: CGFloat = 0

    private var fits: Bool { have == 0 || need <= have + 1 }

    var body: some View {
        Group {
            if fits { first() } else { fallback() }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GeometryReader { g in Color.clear.preference(key: HaveWidthKey.self, value: g.size.width) })
        .background(
            first().fixedSize(horizontal: true, vertical: false)
                .background(GeometryReader { g in Color.clear.preference(key: NeedWidthKey.self, value: g.size.width) })
                .hidden()
                .accessibilityHidden(true)
                .allowsHitTesting(false),
            alignment: .leading
        )
        .onPreferenceChange(NeedWidthKey.self) { need = $0 }
        .onPreferenceChange(HaveWidthKey.self) { have = $0 }
    }
}

private struct NeedWidthKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}
private struct HaveWidthKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// A button on the app's page: a link, or a window of text.
struct ButtonSheet: View {
    @Environment(\.dismiss) private var dismiss
    let done: (PageButton) -> Void
    @State private var title = ""
    @State private var link = true
    @State private var url = "https://"
    @State private var text = ""

    private var ready: Bool {
        !title.trimmingCharacters(in: .whitespaces).isEmpty && (link ? url.hasPrefix("https://") && url.count > 8 : !text.trimmingCharacters(in: .whitespaces).isEmpty)
    }

    var body: some View {
        ZStack {
            Palette.bg.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(T("Новая кнопка")).font(Font2.rounded(22, .bold)).foregroundColor(Palette.text).padding(.top, 20)
                    FormField(title: T("Надпись"), text: $title, limit: 30)
                    HStack(spacing: 6) {
                        FilterChip(title: T("Ссылка"), on: link) { link = true }
                        FilterChip(title: T("Окно с текстом"), on: !link) { link = false }
                    }
                    if link { FormField(title: "https://t.me/…", text: $url, keyboard: .URL) }
                    else { FormField(title: T("Текст"), text: $text, limit: 4000, lines: 4) }
                    Button {
                        done(PageButton(title: title.trimmingCharacters(in: .whitespaces), url: link ? url.trimmingCharacters(in: .whitespaces) : nil,
                                        text: link ? nil : text))
                        dismiss()
                    } label: { Text("OK") }
                    .buttonStyle(PrimaryButtonStyle(enabled: ready))
                    .disabled(!ready)
                    Button(T("Отмена")) { dismiss() }.buttonStyle(SecondaryButtonStyle(tint: Palette.muted))
                }
                .padding(.horizontal, 16)
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - The IPA of a release, before it is published

/// Shared between the buttons of one screen: one transfer at a time, the file then goes to the share sheet
/// (save to Files, open in another installer).
final class TransferBox: ObservableObject {
    struct Shared: Identifiable { let url: URL; var id: String { url.path } }
    let transfer = IPATransfer()
    @Published var progress: [String: Double] = [:]
    @Published var shared: Shared?
    @Published var error: String?

    func cancel() { transfer.cancel() }

    @MainActor func download(_ rid: String, name: String) async {
        guard progress.isEmpty else { return }
        progress[rid] = 0
        defer { progress[rid] = nil }
        do {
            let file = try await transfer.download(release: rid, name: name) { [weak self] p in self?.progress[rid] = p }
            Haptics.success()
            shared = Shared(url: file)
        } catch is CancellationError {
        } catch {
            self.error = StoreAPI.message(error)
            Haptics.error()
        }
    }
}

struct IPAButton: View {
    let release: String
    let name: String
    @ObservedObject var box: TransferBox

    var body: some View {
        if let p = box.progress[release] {
            Button { box.cancel() } label: {
                HStack(spacing: 8) {
                    ProgressView(value: p).frame(width: 60).tint(Palette.sky)
                    Image(systemName: "xmark").font(.system(size: 13, weight: .bold))
                }
            }
            .buttonStyle(SecondaryButtonStyle())
            .accessibilityLabel(T("Отменить"))
        } else {
            Button { Task { await box.download(release, name: name) } } label: { Label("IPA", systemImage: "arrow.down.circle") }
                .buttonStyle(SecondaryButtonStyle())
                .accessibilityLabel(T("Скачать IPA"))
        }
    }
}

// MARK: - Moderation

struct ModerationView: View {
    @EnvironmentObject var account: AccountStore
    @State private var tab = 0
    @State private var queue: ModQueue?
    @State private var error: String?
    @State private var refusing: EditAppView.Refusal?
    @State private var opened: String?
    @State private var snack: String?
    @State private var busy = false
    @StateObject private var transfer = TransferBox()

    var body: some View {
        Pushed(title: T("Модерация")) {
            VStack(spacing: 0) {
                tabs
                ZStack {
                    switch tab {
                    case 0: requests.transition(.opacity)
                    case 1: releases.transition(.opacity)
                    default: AllAppsList(opened: $opened).transition(.opacity)
                    }
                }
                .animation(Motion.effects, value: tab)
                .frame(maxHeight: .infinity, alignment: .top)
                NavigationLink(isActive: Binding(get: { opened != nil }, set: { if !$0 { opened = nil } })) {
                    if let id = opened { EditAppView(id: id) }
                } label: { EmptyView() }.hidden()
            }
        }
        .task { await load() }
        .onChange(of: opened) { if $0 == nil { Task { await load() } } }
        .snackbar($snack)
        .onChange(of: transfer.error) { if let e = $0 { snack = e; transfer.error = nil } }
        .sheet(item: $transfer.shared) { f in ShareSheet(items: [f.url]) }
        .sheet(item: $refusing) { r in
            ReasonSheet(title: r.title) { note in Task { await judge(r.id, "reject", note: note, release: r.release) } }
        }
    }

    private var tabs: some View {
        HStack(spacing: 0) {
            ForEach(Array([(T("Заявки"), queue?.apps.count ?? 0), (T("Выпуски"), queue?.releases.count ?? 0), (T("Приложения"), 0)].enumerated()),
                    id: \.offset) { i, item in
                Button {
                    Haptics.selection()
                    withAnimation(Motion.spatialFast) { tab = i }
                } label: {
                    VStack(spacing: 8) {
                        HStack(spacing: 6) {
                            Text(item.0).font(Font2.rounded(15, .semibold)).foregroundColor(tab == i ? Palette.sky : Palette.muted)
                            if item.1 > 0 {
                                Text("\(item.1)").font(Font2.rounded(12, .bold)).foregroundColor(Palette.onSky)
                                    .padding(.horizontal, 6).frame(minWidth: 18, minHeight: 18)
                                    .background(Capsule().fill(Palette.danger))
                            }
                        }
                        Capsule().fill(tab == i ? Palette.sky : Color.clear).frame(height: 3).padding(.horizontal, 18)
                    }
                    .frame(maxWidth: .infinity).padding(.top, 8)
                    .contentShape(Rectangle())
                    .ripple(cornerRadius: 0)
                }
                .buttonStyle(.plain)
            }
        }
        .overlay(Rectangle().fill(Palette.surface2).frame(height: 1), alignment: .bottom)
    }

    private func empty(_ text: String) -> some View {
        Text(text).font(Font2.rounded(15)).foregroundColor(Palette.muted).padding(24).frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var requests: some View {
        if let q = queue {
            if q.apps.isEmpty { empty(T("Новых заявок нет")) } else {
                ScrollView {
                    VStack(spacing: 12) { ForEach(q.apps) { a in requestCard(a) } }.padding(16)
                }
                .refreshable { await load() }
            }
        } else if let error { empty(error) } else { ProgressView(value: nil as Double?).progressViewStyle(.linear).tint(Palette.sky).padding(16) }
    }

    private func requestCard(_ a: StoreApp) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                StoreAppIcon(path: a.icon, name: a.name, size: 56)
                VStack(alignment: .leading, spacing: 2) {
                    Text(a.name).font(Font2.rounded(17, .semibold)).foregroundColor(Palette.text)
                    Text(a.bundle ?? "").font(Font2.rounded(13)).foregroundColor(Palette.muted)
                }
                Spacer(minLength: 0)
                if a.test == true { StatusPill(text: T("тест"), tint: Palette.warning) }
            }
            if let n = a.author_name, !n.isEmpty { Label(n, systemImage: "person.crop.circle").font(Font2.rounded(14, .semibold)).foregroundColor(Palette.text) }
            let s = a.summary?["main"] ?? a.description?["main"] ?? ""
            if !s.isEmpty { Text(s).font(Font2.rounded(15)).foregroundColor(Palette.text.opacity(0.9)).lineLimit(4) }
            if let src = a.source, let url = URL(string: src) {
                Link(destination: url) {
                    Text(src + " · " + ((a.license ?? "").isEmpty ? "?" : a.license!)).font(Font2.rounded(13)).foregroundColor(Palette.sky).lineLimit(1)
                }
            }
            if let r = a.releases?.first(where: { $0.status == "pending" }) {
                HStack(spacing: 8) {
                    Text(T("Выпуск %@", r.version) + (r.size.map { " · " + Format.bytes($0) } ?? "")).font(Font2.rounded(13)).foregroundColor(Palette.muted)
                    Spacer()
                    IPAButton(release: r.id, name: "\(a.id)-\(r.version).ipa", box: transfer)
                }
            } else {
                Text(T("IPA ещё не загружен")).font(Font2.rounded(13)).foregroundColor(Palette.muted)
            }
            HStack(spacing: 8) {
                Button(T("Открыть")) { opened = a.id }.buttonStyle(SecondaryButtonStyle())
                if queue?.moderator == "owner" {
                    Button(T("Одобрить")) { Task { await judge(a.id, "approve", release: false) } }.buttonStyle(PrimaryButtonStyle(enabled: !busy))
                }
                Button(T("Отклонить")) { refusing = .init(id: a.id, title: T("Отклонить «%@»", a.name), release: false) }
                    .buttonStyle(SecondaryButtonStyle(tint: Palette.danger))
            }
            .disabled(busy)
        }
        .card(padding: 16)
    }

    @ViewBuilder private var releases: some View {
        if let q = queue {
            if q.releases.isEmpty { empty(T("Выпусков на проверке нет")) } else {
                ScrollView {
                    VStack(spacing: 12) { ForEach(q.releases) { r in releaseCard(r) } }.padding(16)
                }
                .refreshable { await load() }
            }
        } else { ProgressView(value: nil as Double?).progressViewStyle(.linear).tint(Palette.sky).padding(16) }
    }

    private func releaseCard(_ q: QueuedRelease) -> some View {
        let r = q.release
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                StoreAppIcon(path: q.app.icon, name: q.app.name, size: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text(q.app.name + " " + r.version + (r.beta == true ? " · beta" : "")).font(Font2.rounded(17, .semibold)).foregroundColor(Palette.text)
                    Text([r.size.map { Format.bytes($0) }, r.ipa_version.map { "IPA \($0) (\(r.ipa_build ?? 0))" }].compactMap { $0 }.joined(separator: " · "))
                        .font(Font2.rounded(13)).foregroundColor(Palette.muted)
                }
                Spacer(minLength: 0)
            }
            let n = r.notes?["main"] ?? r.notes?.values.first ?? ""
            if !n.isEmpty { Text(n).font(Font2.rounded(15)).foregroundColor(Palette.text.opacity(0.9)) }
            if let sha = r.sha256 { Text("sha256 " + sha).font(.system(size: 11, design: .monospaced)).foregroundColor(Palette.muted).lineLimit(2) }
            HStack(spacing: 8) {
                Button(T("Выпустить")) { Task { await judge(r.id, "approve", release: true) } }.buttonStyle(PrimaryButtonStyle(enabled: !busy))
                Button(T("Отклонить")) { refusing = .init(id: r.id, title: T("Отклонить %@", r.version), release: true) }
                    .buttonStyle(SecondaryButtonStyle(tint: Palette.danger))
                IPAButton(release: r.id, name: "\(q.app.id)-\(r.version).ipa", box: transfer)
            }
            .disabled(busy)
        }
        .card(padding: 16)
        .onTapGesture { opened = q.app.id }
    }

    private func load() async {
        do { queue = try await StoreAPI.queue(); error = nil } catch { self.error = StoreAPI.message(error) }
    }

    private func judge(_ id: String, _ action: String, note: String = "", release: Bool) async {
        busy = true
        defer { busy = false }
        do {
            if release { try await StoreAPI.judgeRelease(id, action, note: note) } else { _ = try await StoreAPI.judgeApp(id, action, note: note) }
            Haptics.success()
            await load()
            await account.loadProducts()
        } catch { snack = StoreAPI.message(error); Haptics.error() }
    }
}

/// Every app, with a search and the status chips.
struct AllAppsList: View {
    @Binding var opened: String?
    @State private var query = ""
    @State private var status = "all"
    @State private var apps: [StoreApp]?
    @State private var removing: StoreApp?
    @State private var failure: String?

    private func load() async {
        apps = (try? await StoreAPI.all(status: status, query: query.trimmingCharacters(in: .whitespaces))) ?? []
    }

    private func remove(_ a: StoreApp) async {
        do {
            try await StoreAPI.delete(a.id)
            failure = nil
            Haptics.success()
            await load()
        } catch { failure = StoreAPI.message(error); Haptics.error() }
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundColor(Palette.muted)
                TextField(T("Название или Bundle ID"), text: $query).font(Font2.rounded(16)).foregroundColor(Palette.text)
                    .disableAutocorrection(true).textInputAutocapitalization(.never)
            }
            .padding(.horizontal, 16).frame(height: 50)
            .background(Capsule().fill(Palette.surface))
            .padding(.horizontal, 16).padding(.top, 10)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach([("all", T("Все")), ("pending", T("На проверке")), ("approved", T("Опубликованы")), ("rejected", T("Отклонены")),
                             ("hidden", T("Скрыты"))], id: \.0) { key, title in
                        FilterChip(title: title, on: status == key) { status = key }
                    }
                }
                .padding(.horizontal, 16)
            }
            if let failure {
                Text(failure).font(Font2.rounded(14)).foregroundColor(Palette.warning)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16)
            }
            if let apps {
                if apps.isEmpty { Text(T("Ничего")).font(Font2.rounded(15)).foregroundColor(Palette.muted).padding(24) }
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(apps) { a in
                            Button { opened = a.id } label: {
                                HStack(spacing: 12) {
                                    StoreAppIcon(path: a.icon, name: a.name, size: 44)
                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 4) {
                                            Text(a.name).font(Font2.rounded(16, .semibold)).foregroundColor(Palette.text).lineLimit(1)
                                            if a.verified == true { Image(systemName: "checkmark.seal.fill").font(.system(size: 13)).foregroundColor(Palette.sky) }
                                        }
                                        Text([a.bundle ?? a.id, a.author_name ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                                            .font(Font2.rounded(13)).foregroundColor(Palette.muted).lineLimit(1)
                                    }
                                    Spacer(minLength: 8)
                                    StatusPill(text: StoreStatus.word(a.status), tint: StoreStatus.tint(a.status))
                                }
                                .padding(.vertical, 8).padding(.horizontal, 16)
                                .contentShape(Rectangle())
                                .ripple(cornerRadius: 0)
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button(role: .destructive) { removing = a } label: { Label(T("Удалить"), systemImage: "trash") }
                            }
                        }
                    }
                }
            } else {
                ProgressView(value: nil as Double?).progressViewStyle(.linear).tint(Palette.sky).padding(16)
            }
        }
        .task(id: "\(status)|\(query)") {
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard !Task.isCancelled else { return }
            await load()
        }
        .confirmationDialog(T("Удалить «%@»?", removing?.name ?? ""), isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            titleVisibility: .visible, presenting: removing) { a in
            Button(T("Удалить"), role: .destructive) { Task { await remove(a) } }
        } message: { _ in Text(T("Приложение, его выпуски и файлы удалятся с сервера.")) }
    }
}

/// A short reason (rejecting); the author sees it.
struct ReasonSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let done: (String) -> Void
    @State private var text = ""

    var body: some View {
        ZStack {
            Palette.bg.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 14) {
                Text(title).font(Font2.rounded(22, .bold)).foregroundColor(Palette.text).padding(.top, 20)
                FormField(title: T("Причина"), text: $text, note: T("Автор увидит её у себя"), limit: 500, lines: 2)
                Button {
                    done(text.trimmingCharacters(in: .whitespacesAndNewlines))
                    dismiss()
                } label: { Text(T("Отклонить")) }
                .buttonStyle(PrimaryButtonStyle())
                Button(T("Отмена")) { dismiss() }.buttonStyle(SecondaryButtonStyle(tint: Palette.muted))
                Spacer()
            }
            .padding(.horizontal, 16)
        }
        .preferredColorScheme(.dark)
    }
}
