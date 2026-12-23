// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
import SwiftUI
import UniformTypeIdentifiers

@main
struct PatcherApp: App {
    @StateObject private var model = PatcherModel()
    @StateObject private var account = AccountStore()
    @StateObject private var catalog = AppCatalog()
    @Environment(\.scenePhase) private var scenePhase

    init() { UpdateNotifier.register() }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .environmentObject(account)
                .environmentObject(catalog)
                .preferredColorScheme(.dark)
                .tint(Palette.sky)
        }
        .onChange(of: scenePhase) { phase in
            if phase == .background { UpdateNotifier.schedule() }
            if phase == .active { account.resumed() }
            // 1.2.0: iOS freezes a build ~30 s after the app leaves the screen; the log shows such a pause.
            if model.phase.isBusy { BuildLog.add("app \(phase == .active ? "active" : phase == .background ? "background" : "inactive")") }
        }
    }
}

/// 1.3.0: screens pushed from the store's top bar (there is no tab bar any more, owner 26.11: «как в эталонном сторе»).
enum Tab: Int, Hashable {
    case patch      // SkyTok's product page
    case beta
    case signing    // the certificate
    case settings
    case account
}

struct RootView: View {
    @EnvironmentObject var model: PatcherModel
    @EnvironmentObject var account: AccountStore
    @EnvironmentObject var catalog: AppCatalog
    /// The screen pushed over the store (nil = the store itself).
    @State private var route: Tab?

    var body: some View {
        NavigationView {
            StoreView(route: $route)
        }
        .navigationViewStyle(.stack)
        .task {
            account.onAccountChange = { [weak m = model] in await m?.checkBeta() }
            catalog.claimPort = { [weak model] in model?.freeLocalPort() ?? true }
            async let feed: Void = model.refresh()
            async let beta: Void = model.checkBeta()
            async let products: Void = account.loadProducts()
            async let me: Void = account.refresh()
            async let store: Void = StoreSettings.shared.refresh()   // 1.4.22: the store's data from the server
            _ = await (feed, beta, products, me, store)
            for p in account.products where p.kind == "app" { await catalog.installer(for: p).refresh(beta: false) }
            await UpdateNotifier.requestPermission()
            UpdateNotifier.schedule()
        }
        // In-app picking goes through DocumentPicker (UIKit); this handles Share / "Open in" from other apps.
        .onOpenURL { url in
            if url.isFileURL { model.handleIncoming(url, expected: nil); return }
            if account.handle(url) { route = .account; return }
            // skytokpatcher:// or (1.4.0) skystore://update from the mod's «Вышла версия»: straight to SkyTok's page.
            if url.scheme == "skytokpatcher" || url.scheme == "skystore" { model.openTab = .patch }
        }
        .onChange(of: model.openTab) { t in
            guard let t else { return }
            route = t
            model.openTab = nil
        }

        .alert(T("Бета-доступ закрыт"),
               isPresented: Binding(get: { model.betaNotice != nil }, set: { if !$0 { model.betaNotice = nil } }),
               actions: { Button("OK", role: .cancel) {} },
               message: { Text(model.betaNotice ?? "") })
        .alert(T("Файл не импортирован"),
               isPresented: Binding(get: { model.importError != nil }, set: { if !$0 { model.importError = nil } }),
               actions: { Button("OK", role: .cancel) {} },
               message: { Text(model.importError ?? "") })
        .alert(T("Другая команда подписи"),
               isPresented: Binding(get: { model.pendingTeamWarning != nil },
                                    set: { if !$0 { model.pendingTeamWarning = nil } }),
               actions: {
                   Button(T("Отмена"), role: .cancel) { model.pendingTeamWarning = nil }
                   Button(T("Всё равно установить")) { model.confirmTeamChange() }
               },
               message: {
                   Text(T("Прошлую версию подписывала команда %@, сейчас %@. Поверх она не встанет: придётся удалить старое приложение, и данные TikTok пропадут. Чтобы их сохранить, подпиши прежним сертификатом.", model.lastInstall?.teamID ?? "?", model.identity?.provision.teamID ?? "?"))
               })
    }
}
