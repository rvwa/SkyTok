// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
import SwiftUI

/// Step 3: bundle ID, name, icon, extensions.
struct OptionsCard: View {
    @EnvironmentObject var model: PatcherModel
    /// Opens the photo picker (PatchView owns it — PHPicker, so the patcher runs on iOS 15).
    var pickPhoto: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                SparkIcon(systemName: "slider.horizontal.3", size: 34)
                Text("3 · " + T("Параметры")).font(Font2.rounded(17, .semibold)).foregroundColor(Palette.text)
                Spacer()
            }
            field(T("Название"), text: $model.options.displayName, placeholder: "Skytok")
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    field("Bundle ID", text: $model.options.bundleID, placeholder: tiktokBundleID)
                    if !model.keepsTikTokID {
                        Button {
                            Haptics.selection()
                            model.options.bundleID = tiktokBundleID
                        } label: {
                            Image(systemName: "arrow.uturn.backward.circle.fill").font(.system(size: 22))
                        }
                        .foregroundColor(Palette.sky)
                    }
                }
                if !model.keepsTikTokID {
                    Label(T("Со своим bundle ID приложение встанет рядом с TikTok, но вход в аккаунт не сохранится (Keychain TikTok привязан к его ID)."),
                          systemImage: "exclamationmark.triangle.fill")
                        .font(Font2.rounded(12)).foregroundColor(Palette.warning)
                        .fixedSize(horizontal: false, vertical: true)
                        .transition(.opacity)
                }
            }
            iconPicker
            Toggle(isOn: $model.options.removeExtensions) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(T("Убрать расширения")).font(Font2.rounded(15)).foregroundColor(Palette.text)
                    Text(T("Для «Собрать и установить»: виджеты и share-extension, бесплатный сертификат их не подпишет. «Собрать IPA» спросит отдельно."))
                        .font(Font2.rounded(12)).foregroundColor(Palette.muted)
                }
            }
            .tint(Palette.accent)
        }
        .disabled(model.phase.isBusy)
        .animation(.spring(), value: model.keepsTikTokID)
        .card()
    }

    private func field(_ title: String, text: Binding<String>, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(Font2.rounded(12, .semibold)).foregroundColor(Palette.muted)
            TextField(placeholder, text: text)
                .font(Font2.rounded(16))
                .foregroundColor(Palette.text)
                .textInputAutocapitalization(.never)
                .disableAutocorrection(true)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Palette.surface2))
        }
    }

    private var iconPicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(T("Иконка")).font(Font2.rounded(12, .semibold)).foregroundColor(Palette.muted)
            HStack(spacing: 10) {
                iconOption("Skytok", selected: model.options.icon == .skytok) {
                    Brand.logo.resizable().scaledToFill()
                } action: { model.options.icon = .skytok }
                iconOption("TikTok", selected: model.options.icon == .tiktok) {
                    ZStack {
                        Color.black
                        Image(systemName: "music.note").font(.system(size: 22, weight: .bold)).foregroundColor(.white)
                    }
                } action: { model.options.icon = .tiktok }
                Button(action: pickPhoto) {
                    VStack(spacing: 6) {
                        ZStack {
                            if case .custom(let url) = model.options.icon, let img = UIImage(contentsOfFile: url.path) {
                                Image(uiImage: img).resizable().scaledToFill()
                            } else {
                                Palette.surface2
                                Image(systemName: "photo.badge.plus").font(.system(size: 20)).foregroundColor(Palette.sky)
                            }
                        }
                        .frame(width: 58, height: 58)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(selectionRing(isCustom))
                        Text(T("Своя")).font(Font2.rounded(12)).foregroundColor(isCustom ? Palette.text : Palette.muted)
                    }
                }
                .buttonStyle(.plain)
                Spacer()
            }
        }
    }

    private var isCustom: Bool {
        if case .custom = model.options.icon { return true }
        return false
    }

    private func selectionRing(_ on: Bool) -> some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .strokeBorder(on ? Palette.sky : Color.clear, lineWidth: 2.5)
    }

    private func iconOption<V: View>(_ title: String, selected: Bool, @ViewBuilder image: () -> V,
                                     action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            withAnimation(.spring(response: 0.3)) { action() }
        } label: {
            VStack(spacing: 6) {
                image()
                    .frame(width: 58, height: 58)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(selectionRing(selected))
                    .scaleEffect(selected ? 1.04 : 1)
                Text(title).font(Font2.rounded(12)).foregroundColor(selected ? Palette.text : Palette.muted)
            }
        }
        .buttonStyle(.plain)
    }
}
