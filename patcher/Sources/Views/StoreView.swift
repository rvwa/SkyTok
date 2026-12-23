// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
import SwiftUI
import UIKit

// 1.3.0 (owner 26.11, screenshots of the reference store): the patcher opens on a store. A top bar with the name, search,
// account and settings; product cards (icon, name, author, two lines of description, rating, version, «установлено»);
// 1.4.23: two tabs (Sky, Другие приложения), no channel card. Every other screen is pushed over it with a «←» header.

/// «← Title» like the reference; the swipe from the left edge still goes back (see the extension below).
struct ScreenHeader<Trailing: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 6) {
            Button { dismiss() } label: {
                Image(systemName: "arrow.left").font(.system(size: 20, weight: .semibold)).foregroundColor(Palette.text)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel(T("Назад"))
            Text(title).font(Font2.rounded(24, .bold)).foregroundColor(Palette.text).lineLimit(1)
            Spacer()
            trailing()
        }
        .padding(.horizontal, 8)
        .padding(.top, 4)
    }
}

extension ScreenHeader where Trailing == EmptyView {
    init(title: String) { self.init(title: title, trailing: { EmptyView() }) }
}

/// A pushed screen: our own header, no system bar, the page background.
struct Pushed<Content: View>: View {
    let title: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: title)
            content()
        }
        .background(Backdrop())
        .navigationBarHidden(true)
    }
}

/// With the bar hidden UIKit turns the back swipe off; keep it on whenever there is somewhere to go back to.
extension UINavigationController: UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }

    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        viewControllers.count > 1
    }
}

/// 1.4.23 (owner 19.12: «все анимации … как в эталонном сторе»): a screen comes in from a sixth of the width while it fades
/// in, the one under it fades out; back is the same the other way. The swipe from the edge stays the system's own.
final class ScreenTransition: NSObject, UIViewControllerAnimatedTransitioning {
    private let push: Bool
    init(push: Bool) { self.push = push }

    func transitionDuration(using ctx: UIViewControllerContextTransitioning?) -> TimeInterval {
        UIAccessibility.isReduceMotionEnabled ? 0.2 : 0.32
    }

    func animateTransition(using ctx: UIViewControllerContextTransitioning) {
        guard let toVC = ctx.viewController(forKey: .to), let from = ctx.view(forKey: .from), let to = ctx.view(forKey: .to) else {
            ctx.completeTransition(!ctx.transitionWasCancelled)
            return
        }
        let box = ctx.containerView
        let shift = UIAccessibility.isReduceMotionEnabled ? 0 : box.bounds.width / 6
        to.frame = ctx.finalFrame(for: toVC)
        if push { box.addSubview(to) } else { box.insertSubview(to, belowSubview: from) }
        to.alpha = 0
        if push { to.transform = CGAffineTransform(translationX: shift, y: 0) }
        UIView.animate(withDuration: transitionDuration(using: ctx), delay: 0, options: [.curveEaseOut]) {
            to.alpha = 1
            to.transform = .identity
            from.alpha = 0
            if !self.push { from.transform = CGAffineTransform(translationX: shift, y: 0) }
        } completion: { _ in
            from.alpha = 1
            from.transform = .identity
            to.alpha = 1
            to.transform = .identity
            ctx.completeTransition(!ctx.transitionWasCancelled)
        }
    }
}

/// Puts ScreenTransition in front of SwiftUI's own delegate of the navigation controller; everything else goes on to it.
final class ScreenTransitionDelegate: NSObject, UINavigationControllerDelegate {
    weak var inner: UINavigationControllerDelegate?
    private static var key = 0

    static func install(_ nav: UINavigationController) {
        if nav.delegate is ScreenTransitionDelegate { return }
        let proxy = ScreenTransitionDelegate()
        proxy.inner = nav.delegate
        objc_setAssociatedObject(nav, &key, proxy, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        nav.delegate = proxy
    }

    override func responds(to sel: Selector!) -> Bool { super.responds(to: sel) || (inner?.responds(to: sel) ?? false) }
    override func forwardingTarget(for sel: Selector!) -> Any? { inner?.responds(to: sel) == true ? inner : nil }

    func navigationController(_ nav: UINavigationController, animationControllerFor op: UINavigationController.Operation,
                              from: UIViewController, to: UIViewController) -> UIViewControllerAnimatedTransitioning? {
        let swipe = nav.interactivePopGestureRecognizer?.state
        if swipe == .began || swipe == .changed {
            return inner?.navigationController?(nav, animationControllerFor: op, from: from, to: to)
        }
        switch op {
        case .push: return ScreenTransition(push: true)
        case .pop: return ScreenTransition(push: false)
        default: return nil
        }
    }
}

/// Sits in every screen's background (Backdrop) and installs the transition on the navigation controller it is in.
struct ScreenTransitionHook: UIViewRepresentable {
    func makeUIView(context: Context) -> Hook { Hook() }
    func updateUIView(_ view: Hook, context: Context) { view.install() }

    final class Hook: UIView {
        override func didMoveToWindow() { super.didMoveToWindow(); install() }
        override func layoutSubviews() { super.layoutSubviews(); install() }

        func install() {
            var r: UIResponder? = self
            while let n = r {
                if let vc = n as? UIViewController, let nav = vc.navigationController {
                    if NSStringFromClass(type(of: nav)).contains("SwiftUI") { ScreenTransitionDelegate.install(nav) }
                    return
                }
                r = n.next
            }
        }
    }
}

struct StoreView: View {
    @EnvironmentObject var model: PatcherModel
    @EnvironmentObject var account: AccountStore
    @EnvironmentObject var catalog: AppCatalog
    @Binding var route: Tab?
    @State private var product: String?
    @State private var searching = false
    @State private var query = ""
    @AppStorage("store.scope") private var scope: Scope = .sky
    @FocusState private var searchFocused: Bool
    @ObservedObject private var settings = StoreSettings.shared

    /// 1.4.23 (owner 19.12, as in the reference): «Sky» — our own and what the owner put there; «Все» — every reviewed
    /// app, Sky first, then by reviews; «Непроверенные» — apps waiting for review, loaded page by page as the list scrolls.
    enum Scope: String, Hashable { case sky, all, unreviewed }
    @StateObject private var unreviewed = UnreviewedList()
    @State private var deleting: Product?

    private var shown: [Product] {
        // the server's order first (store/config.json), the rest as the catalog lists them
        let order = settings.config.order ?? []
        var list = account.products.enumerated().sorted { a, b in
            (order.firstIndex(of: a.element.id) ?? order.count + a.offset, a.offset) < (order.firstIndex(of: b.element.id) ?? order.count + b.offset, b.offset)
        }.map(\.element)
        switch scope {
        case .sky: list = list.filter(\.isSky)
        case .all:
            list = list.enumerated().sorted { a, b in
                let x = a.element, y = b.element
                if x.isSky != y.isSky { return x.isSky }
                if x.isSky { return a.offset < b.offset }
                if x.reviewScore != y.reviewScore { return x.reviewScore > y.reviewScore }
                return a.offset < b.offset
            }.map(\.element)
        case .unreviewed: list = unreviewed.items
        }
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return list }
        return list.filter {
            $0.name.lowercased().contains(q) || $0.author.name.lowercased().contains(q) || $0.localizedDescription.lowercased().contains(q)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            storeList.frame(maxWidth: .infinity, maxHeight: .infinity)
            links
        }
        .background(Backdrop())
        .navigationBarHidden(true)
        .onChange(of: route) { r in
            // «Обновить» from a notification, a beta build picked: SkyTok's page.
            if r == .patch { product = "skytok"; route = nil }
        }
    }

    private var storeList: some View {
            ScrollView {
                VStack(spacing: 12) {
                    if let upd = model.patcherUpdate { PatcherUpdateBanner(release: upd) }
                    SegmentedButtons(items: [.init(value: Scope.sky, title: "Sky"), .init(value: Scope.all, title: T("Все")),
                                             .init(value: Scope.unreviewed, title: T("Непроверенные"))], selection: $scope)
                    if scope == .unreviewed { UnreviewedWarning().transition(.opacity) }
                    if scope == .unreviewed && unreviewed.items.isEmpty && unreviewed.loading {
                        ProgressView(value: nil as Double?).progressViewStyle(.linear).tint(Palette.sky)
                    }
                    ForEach(shown) { p in
                        NavigationLink(tag: p.id, selection: $product) {
                            ProductView(product: p).navigationBarHidden(true)
                        } label: { ProductCard(product: p) }
                        .buttonStyle(.plain)
                        .contextMenu {
                            if scope == .unreviewed && unreviewed.moderator {
                                Button(role: .destructive) { deleting = p } label: { Label(T("Удалить"), systemImage: "trash") }
                            }
                        }
                        .onAppear { if scope == .unreviewed && p.id == shown.last?.id { Task { await unreviewed.more() } } }
                    }
                    if shown.isEmpty && !(scope == .unreviewed && unreviewed.loading) {
                        Text(unreviewed.failed.flatMap { scope == .unreviewed ? $0 : nil } ?? (query.isEmpty ? T("Пока ничего нет") : T("Ничего не нашлось.")))
                            .font(Font2.rounded(15)).foregroundColor(Palette.muted).padding(.vertical, 40)
                    }
                    if scope == .unreviewed && !unreviewed.items.isEmpty && unreviewed.loading {
                        ProgressView().tint(Palette.sky).padding(.vertical, 12)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .animation(Motion.spatial, value: scope)
            .task(id: scope) { if scope == .unreviewed && unreviewed.items.isEmpty { await unreviewed.reload() } }
            .confirmationDialog(T("Удалить «%@»?", deleting?.name ?? ""), isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                                titleVisibility: .visible) {
                Button(T("Удалить"), role: .destructive) {
                    if let p = deleting { Task { await unreviewed.delete(p.id) } }
                }
            } message: { Text(T("Приложение, его выпуски и файлы удалятся с сервера.")) }
            .refreshable {
                if scope == .unreviewed { await unreviewed.reload() }
                await model.refresh()
                await settings.refresh()
                await account.loadProducts()
                for p in account.products where p.kind == "app" { await catalog.installer(for: p).refresh(beta: false) }
            }
    }

    private var topBar: some View {
        HStack(spacing: 4) {
            if searching {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundColor(Palette.muted)
                    TextField(T("Поиск"), text: $query)
                        .font(Font2.rounded(17)).foregroundColor(Palette.text)
                        .focused($searchFocused)
                        .disableAutocorrection(true)
                    Button {
                        query = ""
                        withAnimation(.spring(response: 0.3)) { searching = false }
                    } label: {
                        Image(systemName: "xmark").font(.system(size: 16, weight: .semibold)).foregroundColor(Palette.muted)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(T("Закрыть поиск"))
                }
                .padding(.leading, 14)
                .background(Capsule().fill(Palette.surface2))
                .transition(.opacity)
            } else {
                Text("SkyStore").font(Font2.rounded(26, .bold)).foregroundColor(Palette.text)
                    .padding(.leading, 4)
                Spacer()
                if model.isLoadingFeed { ProgressView().tint(Palette.sky).padding(.trailing, 4) }
                barButton("magnifyingglass", T("Поиск")) {
                    withAnimation(Motion.spatialFast) { searching = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { searchFocused = true }
                }
                Button { route = .account } label: {
                    Group {
                        if let u = account.user {
                            AvatarView(path: u.avatar, size: 30, fallback: u.handle)
                        } else {
                            Image(systemName: "person.crop.circle.fill").font(.system(size: 24)).foregroundColor(Palette.text)
                        }
                    }
                    .frame(width: 46, height: 46)
                }
                .accessibilityLabel(T("Аккаунт"))
                Button { route = .settings } label: {
                    Image(systemName: "gearshape.fill").font(.system(size: 20, weight: .semibold)).foregroundColor(Palette.text)
                        .frame(width: 46, height: 46)
                        .background(Circle().fill(Palette.surface2))
                }
                .accessibilityLabel(T("Настройки"))
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 6)
        .frame(minHeight: 58)
    }

    private func barButton(_ icon: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 20, weight: .semibold)).foregroundColor(Palette.text)
                .frame(width: 46, height: 46)
        }
        .accessibilityLabel(label)
    }

    /// The screens of the top bar (and of openTab): pushed from here.
    private var links: some View {
        ZStack {
            NavigationLink(tag: Tab.settings, selection: $route) { SettingsView() } label: { EmptyView() }
            NavigationLink(tag: Tab.account, selection: $route) { AccountView() } label: { EmptyView() }
            NavigationLink(tag: Tab.signing, selection: $route) { Pushed(title: T("Сертификат")) { SigningView() } } label: { EmptyView() }
            // 1.4.24 (owner 19.12: «панель бета в настройках оставь только»): the beta is a screen of its own
            NavigationLink(tag: Tab.beta, selection: $route) { Pushed(title: T("Бета")) { BetaHomeView(route: $route) } } label: { EmptyView() }
        }
        .frame(width: 0, height: 0)
        .hidden()
    }
}

struct Chip: View {
    let text: String
    var filled = false

    var body: some View {
        Text(text).font(Font2.rounded(14, .medium))
            .foregroundColor(filled ? Palette.text : Palette.text.opacity(0.85))
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(Capsule().fill(filled ? Palette.containerHigh : Palette.surface2))
    }
}

struct ProductCard: View {
    @EnvironmentObject var model: PatcherModel
    @EnvironmentObject var catalog: AppCatalog
    let product: Product

    private var isSkyTok: Bool { product.kind == "skytok" }

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            ProductIcon(product: product, size: 64)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(product.name).font(Font2.rounded(22, .bold)).foregroundColor(Palette.text).lineLimit(1)
                    if product.verified == true { VerifiedMark(size: 17) }
                }
                Text(product.author.name).font(Font2.rounded(15)).foregroundColor(Palette.muted).lineLimit(1)
                Text(product.localizedSummary).font(Font2.rounded(15)).foregroundColor(Palette.text.opacity(0.9))
                    .lineLimit(2)
                HStack(spacing: 8) {
                    if let r = product.rating, r.count > 0 {
                        HStack(spacing: 3) {
                            Image(systemName: "star.fill").font(.system(size: 13)).foregroundColor(Palette.warning)
                            Text(Format.rating(r.avg)).font(Font2.rounded(15, .medium)).foregroundColor(Palette.text)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(T("Оценка %@ из 5", Format.rating(r.avg)))
                    }
                    if isSkyTok, let v = model.latest?.baseVersion { Chip(text: v) }
                    if product.kind == "app" { AppChips(installer: catalog.installer(for: product)) }
                    if isSkyTok && model.updateAvailable {
                        Chip(text: T("обновление"), filled: true)
                    } else if isSkyTok && model.lastInstall != nil {
                        Chip(text: T("установлено"), filled: true)
                    }
                }
                .padding(.top, 4)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Shape3.large, style: .continuous).fill(Palette.surface))
        .ripple(cornerRadius: Shape3.large)
        .contentShape(Rectangle())
    }
}

/// The third tab: nobody has reviewed these apps yet.
struct UnreviewedWarning: View {
    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: "exclamationmark.triangle").font(.system(size: 20, weight: .semibold)).foregroundColor(Palette.danger)
            Text(T("Эти приложения ещё никто не проверял. В них может быть что угодно, вплоть до вирусов: ставьте только то, чему доверяете."))
                .font(Font2.rounded(15)).foregroundColor(Palette.text).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Palette.danger.opacity(0.18)))
        .accessibilityElement(children: .combine)
    }
}

/// «Непроверенные»: /store/unreviewed.json, 20 at a time; the next page when the last card shows.
@MainActor final class UnreviewedList: ObservableObject {
    @Published private(set) var items: [Product] = []
    @Published private(set) var loading = false
    @Published private(set) var failed: String?
    @Published private(set) var moderator = false
    private var next: Int? = 0

    private struct Page: Decodable { let apps: [Product]; let next: Int? }

    func reload() async {
        next = 0
        items = []
        if AccountAPI.session != nil, let m = try? await StoreAPI.mine() { moderator = m.moderator != nil }
        await more()
    }

    func more() async {
        guard let from = next, !loading else { return }
        loading = true
        defer { loading = false }
        do {
            let (d, _) = try await AccountAPI.call("GET", "/store/unreviewed.json?offset=\(from)&limit=20")
            let page = try AccountAPI.decode(Page.self, d)
            let have = Set(items.map(\.id))
            items += page.apps.filter { !have.contains($0.id) }
            next = page.next
            failed = nil
        } catch {
            failed = StoreAPI.message(error)
        }
    }

    func delete(_ id: String) async {
        do {
            try await StoreAPI.delete(id)
            Haptics.success()
            withAnimation(Motion.spatial) { items.removeAll { $0.id == id } }
        } catch {
            failed = StoreAPI.message(error)
            Haptics.error()
        }
    }
}
