// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
import SwiftUI

/// "Собрать IPA": the IPA comes out unsigned (ad-hoc) and is signed later by another tool. Whether TikTok's
/// widgets and share extension can stay depends on that tool, so ask first; "Узнать, какой у вас способ"
/// maps the tool the user has to one of the two answers.
struct ExportMethodSheet: View {
    @EnvironmentObject var model: PatcherModel
    @Environment(\.dismiss) private var dismiss
    @State private var helping = false
    @State private var picked: InstallTool?

    var body: some View {
        ZStack {
            Palette.bg.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text(helping ? T("Как вы будете ставить IPA?") : T("Для чего этот IPA?"))
                            .font(Font2.rounded(22, .bold)).foregroundColor(Palette.text)
                        Spacer()
                        Button { dismiss() } label: {
                            Image(systemName: "xmark.circle.fill").font(.system(size: 26)).foregroundColor(Palette.muted)
                        }
                    }
                    .padding(.top, 20)
                    if helping { helper } else { choices }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 32)
                .animation(.spring(response: 0.4, dampingFraction: 0.85), value: helping)
                .animation(.spring(response: 0.4, dampingFraction: 0.85), value: picked)
            }
        }
        .preferredColorScheme(.dark)
    }

    private var choices: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(T("IPA соберётся без подписи — подпишет его ваш способ установки. От способа зависит, оставить ли виджеты и share-extension TikTok."))
                .font(Font2.rounded(14)).foregroundColor(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
            option(icon: "rectangle.stack.badge.plus",
                   title: T("С виджетами и share-extension"),
                   detail: T("Платный сертификат разработчика или enterprise (eSign, Feather, KSign, Scarlet, Sideloadly с платным аккаунтом), TrollStore — любой способ, который подписывает расширения."),
                   recommended: picked?.keepsExtensions == true) {
                model.confirmExport(keepExtensions: true)
            }
            option(icon: "app",
                   title: T("Без виджетов и share-extension"),
                   detail: T("AltStore, SideStore, Sideloadly с бесплатным Apple ID — бесплатный аккаунт не подпишет расширения, и установка сорвётся. Мод работает так же, нет только виджетов TikTok и «Поделиться → TikTok»."),
                   recommended: picked?.keepsExtensions == false) {
                model.confirmExport(keepExtensions: false)
            }
            Button {
                Haptics.selection()
                helping = true
            } label: {
                Label(T("Узнать, какой у вас способ"), systemImage: "questionmark.circle")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(SecondaryButtonStyle())
        }
    }

    private func option(icon: String, title: String, detail: String, recommended: Bool,
                        action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            HStack(alignment: .top, spacing: 12) {
                SparkIcon(systemName: icon, size: 38)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(title).font(Font2.rounded(16, .semibold)).foregroundColor(Palette.text)
                        if recommended { Pill(text: T("Ваш вариант"), icon: "checkmark") }
                    }
                    Text(detail).font(Font2.rounded(13)).foregroundColor(Palette.muted)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").foregroundColor(Palette.sky).padding(.top, 10)
            }
            .card(padding: 14, fill: recommended ? Palette.accent.opacity(0.22) : Palette.surface)
            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(recommended ? Palette.sky : .clear, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }

    private var helper: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(T("Выбери, чем будешь устанавливать или подписывать IPA:"))
                .font(Font2.rounded(14)).foregroundColor(Palette.muted)
            ForEach(InstallTool.allCases) { tool in
                Button {
                    Haptics.selection()
                    picked = tool
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: picked == tool ? "largecircle.fill.circle" : "circle")
                            .font(.system(size: 20)).foregroundColor(picked == tool ? Palette.sky : Palette.muted)
                        Text(tool.title).font(Font2.rounded(15, .medium)).foregroundColor(Palette.text)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Palette.surface2))
                }
                .buttonStyle(.plain)
            }
            if let tool = picked {
                VStack(alignment: .leading, spacing: 10) {
                    Label(tool.keepsExtensions ? T("Выбирай «С виджетами и share-extension»")
                                               : T("Выбирай «Без виджетов и share-extension»"),
                          systemImage: "hand.point.right.fill")
                        .font(Font2.rounded(16, .semibold)).foregroundColor(Palette.text)
                    Text(tool.reason).font(Font2.rounded(13)).foregroundColor(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    Button {
                        model.confirmExport(keepExtensions: tool.keepsExtensions)
                    } label: {
                        Label(T("Собрать этот вариант"), systemImage: "hammer.fill")
                    }
                    .buttonStyle(PrimaryButtonStyle(enabled: true))
                    Button(T("Назад")) { helping = false }
                        .buttonStyle(SecondaryButtonStyle(tint: Palette.muted))
                }
                .card(fill: Palette.accent.opacity(0.18))
                .transition(.opacity)
            } else {
                Button(T("Назад")) { helping = false }
                    .buttonStyle(SecondaryButtonStyle(tint: Palette.muted))
            }
        }
    }
}

/// Install/sign tools people use with an unsigned IPA, and which variant each one can handle.
enum InstallTool: String, CaseIterable, Identifiable {
    case altStore, sideloadlyFree, esign, sideloadlyPaid, trollStore, unknown

    var id: String { rawValue }

    var title: String {
        switch self {
        case .altStore: return T("AltStore или SideStore")
        case .sideloadlyFree: return T("Sideloadly или другой установщик с компьютера — бесплатный Apple ID")
        case .esign: return T("eSign, Feather, KSign, Scarlet, GBox — со своим сертификатом (.p12)")
        case .sideloadlyPaid: return T("Sideloadly, Xcode — платный аккаунт разработчика")
        case .trollStore: return T("TrollStore")
        case .unknown: return T("Не знаю")
        }
    }

    var keepsExtensions: Bool {
        switch self {
        case .esign, .sideloadlyPaid, .trollStore: return true
        case .altStore, .sideloadlyFree, .unknown: return false
        }
    }

    var reason: String {
        switch self {
        case .altStore:
            return T("AltStore и SideStore подписывают бесплатным Apple ID: не больше 10 App ID в неделю, и каждое расширение TikTok занимает свой. С расширениями установка сорвётся или съест лимит.")
        case .sideloadlyFree:
            return T("Бесплатный Apple ID не подписывает расширения TikTok (лимит App ID и нет нужных прав) — без них установка пройдёт.")
        case .esign:
            return T("Платный или enterprise-сертификат подписывает и расширения: виджеты и «Поделиться → TikTok» будут работать. Если сертификат бесплатный и установка сорвётся — собери вариант без расширений.")
        case .sideloadlyPaid:
            return T("Платный аккаунт разработчика подписывает расширения — их можно оставить.")
        case .trollStore:
            return T("TrollStore ставит без подписи Apple, расширения работают — их можно оставить.")
        case .unknown:
            return T("Вариант без расширений ставится любым способом. Не будет только виджетов TikTok и «Поделиться → TikTok» — сам мод работает так же.")
        }
    }
}
