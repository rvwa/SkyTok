// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
import SwiftUI
import UniformTypeIdentifiers

@main
struct PatcherApp: App {
    @StateObject private var model = PatcherModel()
    @Environment(\.scenePhase) private var scenePhase

    init() { UpdateNotifier.register() }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .preferredColorScheme(.dark)
                .tint(Palette.sky)
        }
        .onChange(of: scenePhase) { phase in
            if phase == .background { UpdateNotifier.schedule() }
            // 1.2.0: iOS freezes a build ~30 s after the app leaves the screen; the log shows such a pause.
            if model.phase.isBusy { BuildLog.add("app \(phase == .active ? "active" : phase == .background ? "background" : "inactive")") }
        }
    }
}

enum Tab: Int, CaseIterable {
    case patch, beta, signing, settings

    var title: String {
        switch self {
        case .patch: return T("Патч")
        case .beta: return T("Бета")
        case .signing: return T("Подпись")
        case .settings: return T("Настройки")
        }
    }

    var icon: String {
        switch self {
        case .patch: return "wand.and.stars"
        case .beta: return "flask.fill"
        case .signing: return "signature"
        case .settings: return "gearshape.fill"
        }
    }
}

struct RootView: View {
    @EnvironmentObject var model: PatcherModel
    @State private var tab: Tab = .patch
    @Namespace private var tabNS

    var body: some View {
        ZStack(alignment: .bottom) {
            Backdrop()
            Group {
                switch tab {
                case .patch: PatchView(tab: $tab)
                case .beta: BetaView()
                case .signing: SigningView()
                case .settings: SettingsView()
                }
            }
            .transition(.opacity.combined(with: .move(edge: .bottom)).animation(.spring(response: 0.4, dampingFraction: 0.85)))
            tabBar
        }
        .task {
            async let feed: Void = model.refresh()
            async let beta: Void = model.checkBeta()
            _ = await (feed, beta)
            await UpdateNotifier.requestPermission()
            UpdateNotifier.schedule()
        }
        // In-app picking goes through DocumentPicker (UIKit); this handles Share / "Open in" from other apps.
        .onOpenURL { url in
            if url.isFileURL { model.handleIncoming(url, expected: nil) }
        }
        .onChange(of: model.openTab) { t in
            guard let t else { return }
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { tab = t }
            model.openTab = nil
        }
        .onChange(of: model.betaRole) { role in
            if role == nil && tab == .beta { withAnimation(.spring()) { tab = .patch } }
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
                   Text(T("Прошлую версию подписывала команда %@, сейчас — %@. iOS не обновит приложение поверх: установка сорвётся, пока не удалишь старое приложение (данные TikTok на телефоне пропадут). Чтобы сохранить данные, подпиши прежним сертификатом.", model.lastInstall?.teamID ?? "?", model.identity?.provision.teamID ?? "?"))
               })
    }

    private var tabBar: some View {
        HStack(spacing: 4) {
            ForEach(model.visibleTabs, id: \.self) { t in
                Button {
                    guard t != tab else { return }
                    Haptics.selection()
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { tab = t }
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: t.icon).font(.system(size: 15, weight: .semibold))
                        if t == tab { Text(t.title).font(Font2.rounded(14, .semibold)) }
                    }
                    .foregroundColor(t == tab ? Palette.onSky : Palette.muted)
                    .padding(.horizontal, t == tab ? 16 : 14)
                    .padding(.vertical, 12)
                    .background {
                        if t == tab {
                            Capsule().fill(Palette.sky).matchedGeometryEffect(id: "tab", in: tabNS)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(6)
        .background(Capsule().fill(.ultraThinMaterial))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.08)))
        .padding(.bottom, 8)
    }
}
