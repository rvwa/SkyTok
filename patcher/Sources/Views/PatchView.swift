// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct PatchView: View {
    @EnvironmentObject var model: PatcherModel
    @Binding var tab: Tab
    @State private var inputError: String?
    @State private var pickingPhoto = false
    @State private var notesExpanded = false
    @State private var showVersions = false
    @State private var expandedTags: Set<String> = []

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 16) {
                    header.id("top")
                    if let upd = model.patcherUpdate { patcherUpdateBanner(upd) }
                    if model.updateAvailable, let latest = model.latest, model.phase == .idle { modUpdateBanner(latest) }
                    if model.phase != .idle {
                        ProgressCard()
                            .transition(.scale(scale: 0.96).combined(with: .opacity))
                    }
                    modCard
                    tiktokCard
                    OptionsCard(pickPhoto: { pickingPhoto = true })
                        .sheet(isPresented: $pickingPhoto) {
                            PhotoPicker { data in
                                pickingPhoto = false
                                guard let data else { return }
                                do {
                                    try model.setCustomIcon(data)
                                    Haptics.success()
                                } catch {
                                    inputError = error.localizedDescription
                                }
                            }
                        }
                    actions
                    limitsCard
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 96)
                // 1.2.2: only a change of step animates. Keyed on the whole phase, every byte of progress started a spring
                // over the whole screen (and the switch to the result card hung on iOS 27).
                .animation(.spring(response: 0.45, dampingFraction: 0.85), value: model.phase.kind)
                .animation(.spring(response: 0.45, dampingFraction: 0.85), value: model.tiktok)
                .animation(.spring(response: 0.45, dampingFraction: 0.85), value: model.versionStatus)
            }
            .refreshable { await model.refresh() }
            // Build started / next step / done / failed: jump to the very top, where the progress card is.
            .onChange(of: model.phase.kind) { kind in
                guard kind != -1 else { return }
                withAnimation(.spring(response: 0.5, dampingFraction: 0.9)) { proxy.scrollTo("top", anchor: .top) }
            }
        }
        .sheet(isPresented: Binding(get: { model.pendingExport != nil }, set: { if !$0 { model.pendingExport = nil } })) {
            ExportMethodSheet()
                .environmentObject(model)
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            Brand.logo
                .resizable()
                .scaledToFill()
                .frame(width: 52, height: 52)
                .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text("Skytok").font(Font2.rounded(28, .bold)).foregroundColor(Palette.text)
                Text("Patcher").font(Font2.rounded(15, .medium)).foregroundColor(Palette.muted)
            }
            Spacer()
            if model.isLoadingFeed { ProgressView().tint(Palette.sky) }
        }
        .padding(.top, 12)
        .padding(.horizontal, 4)
    }

    private func patcherUpdateBanner(_ r: GHRelease) -> some View {
        // Straight to the IPA file when the release has one; the server root is only a text page.
        Link(destination: r.patcherIPA?.browserDownloadUrl ?? r.htmlUrl) {
            HStack(spacing: 12) {
                SparkIcon(systemName: "arrow.up.circle.fill", size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(T("Новый Sky Patcher %@", r.patcherVersion ?? "")).font(Font2.rounded(16, .semibold)).foregroundColor(Palette.text)
                    Text(T("Скачай IPA из релиза и переподпиши")).font(Font2.rounded(13)).foregroundColor(Palette.muted)
                }
                Spacer()
                Image(systemName: "arrow.up.right").foregroundColor(Palette.sky)
            }
            .card(padding: 14, fill: Palette.accent.opacity(0.18))
        }
    }

    private func modUpdateBanner(_ r: GHRelease) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                SparkIcon(systemName: "sparkles", size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(T("Вышла %@ — обнови", r.title)).font(Font2.rounded(16, .semibold)).foregroundColor(Palette.text)
                    Text(T("Установлена %@", model.lastInstall?.tag ?? "?")).font(Font2.rounded(13)).foregroundColor(Palette.muted)
                }
                Spacer()
            }
            Button {
                model.selectedTag = nil
                model.requestBuild(.install)
            } label: {
                Label(T("Обновить"), systemImage: "arrow.down.app.fill")
            }
            .buttonStyle(PrimaryButtonStyle(enabled: model.installBlocker == nil))
            .disabled(model.installBlocker != nil)
            if let why = model.installBlocker {
                Text(why).font(Font2.rounded(12)).foregroundColor(Palette.muted)
            }
        }
        .card(padding: 14, fill: Palette.accent.opacity(0.18))
        .transition(.scale(scale: 0.96).combined(with: .opacity))
    }

    private func stepHeader(_ n: Int, _ title: String, icon: String, done: Bool) -> some View {
        HStack(spacing: 12) {
            SparkIcon(systemName: done ? "checkmark" : icon, size: 34)
            Text("\(n) · \(title)").font(Font2.rounded(17, .semibold)).foregroundColor(Palette.text)
            Spacer()
        }
    }

    private var target: String { model.modTarget }

    /// 1.2.0 (owner: «убери возможность ставить свой файл оригинального TikTok; только тот, что скачивается с моих
    /// серверов; убери плашку "Оригинальный TikTok"; файл скачивается после нажатия "Скачать", процесс виден;
    /// при обновлении мода просто скачивается новый файл»).
    private var tiktokCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            stepHeader(2, "TikTok", icon: "arrow.down.circle", done: model.hasTikTokForSelected)
            if let a = model.tiktokAsset {
                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("TikTok \(target)").font(Font2.rounded(15, .medium)).foregroundColor(Palette.text)
                        Text(T("С сервера SkyTok · %@", Format.bytes(a.size)))
                            .font(Font2.rounded(13)).foregroundColor(Palette.muted)
                    }
                    Spacer()
                    if model.hasTikTokForSelected {
                        Pill(text: T("Скачан"), icon: "checkmark", tint: Palette.success)
                    }
                }
                if !model.hasTikTokForSelected {
                    if model.tiktokOnly && model.phase.isBusy {
                        Text(T("Скачиваю — прогресс в карточке вверху."))
                            .font(Font2.rounded(12)).foregroundColor(Palette.muted)
                    } else {
                        Button { model.downloadTikTokOnly() } label: {
                            Label(T("Скачать"), systemImage: "arrow.down.circle.fill")
                        }
                        .buttonStyle(SecondaryButtonStyle())
                        .disabled(model.phase.isBusy)
                        Text(model.tiktok == nil
                             ? T("Можно не скачивать заранее: при сборке TikTok скачается сам.")
                             : T("Для этой версии мода нужен другой TikTok — новый файл скачается и заменит старый."))
                            .font(Font2.rounded(12)).foregroundColor(Palette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            } else if model.selectedRelease != nil {
                Label(T("На сервере пока нет TikTok для этой версии мода."), systemImage: "exclamationmark.icloud")
                    .font(Font2.rounded(13)).foregroundColor(Palette.warning)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(T("Появится, когда загрузится список версий мода."))
                    .font(Font2.rounded(13)).foregroundColor(Palette.muted)
            }
            if let inputError {
                Label(inputError, systemImage: "exclamationmark.triangle.fill")
                    .font(Font2.rounded(13)).foregroundColor(Palette.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .card()
    }

    private var updateButton: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                Task { await model.checkForUpdates() }
            } label: {
                HStack(spacing: 8) {
                    if model.isLoadingFeed {
                        ProgressView().tint(Palette.sky).scaleEffect(0.8)
                    } else {
                        Image(systemName: "arrow.triangle.2.circlepath")
                    }
                    Text(model.isLoadingFeed ? T("Ищу…") : T("Найти новую версию"))
                }
            }
            .buttonStyle(SecondaryButtonStyle())
            .disabled(model.isLoadingFeed || model.phase.isBusy)
            if let result = model.updateCheckResult {
                Text(result).font(Font2.rounded(12)).foregroundColor(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .transition(.opacity)
            }
        }
        .animation(.spring(), value: model.updateCheckResult)
    }

    private func pill(for r: GHRelease) -> Pill? {
        if model.isRevoked(r) { return Pill(text: T("Отключена"), icon: "nosign", tint: Palette.danger) }
        if model.betaPick?.tagName == r.tagName { return Pill(text: T("Бета"), icon: "flask.fill", tint: Palette.warning) }
        if model.isInstalled(r) { return Pill(text: T("Установлен"), icon: "checkmark", tint: Palette.success) }
        if r.tagName == model.latest?.tagName {
            return model.updateAvailable ? Pill(text: T("Обновление"), icon: "sparkles") : Pill(text: T("Последний"), icon: "star.fill")
        }
        if r.tagName == model.selectedRelease?.tagName { return Pill(text: T("Откат"), icon: "clock.arrow.circlepath", tint: Palette.warning) }
        return nil
    }

    private var modCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            stepHeader(1, T("Версия мода"), icon: "shippingbox.fill", done: model.selectedRelease != nil)
            if let r = model.selectedRelease {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(r.title).font(Font2.rounded(15, .medium)).foregroundColor(Palette.text)
                        Text([Format.date(r.publishedAt), r.modPackage.map { Format.bytes($0.size) }]
                            .compactMap { $0 }.joined(separator: " · "))
                            .font(Font2.rounded(13)).foregroundColor(Palette.muted)
                    }
                    Spacer()
                    pill(for: r)
                }
                if model.isRevoked(r) {
                    Label(T("Эта версия отключена: мод в ней не работает. Выбери другую версию."),
                          systemImage: "nosign")
                        .font(Font2.rounded(12, .medium)).foregroundColor(Palette.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !r.localizedNotes.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(r.localizedNotes).font(Font2.rounded(13)).foregroundColor(Palette.muted)
                            .lineLimit(notesExpanded ? nil : 3).fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                        HStack(spacing: 16) {
                            Button {
                                Haptics.selection()
                                withAnimation(.spring()) { notesExpanded.toggle() }
                            } label: {
                                Label(notesExpanded ? T("Свернуть") : T("Что нового"),
                                      systemImage: notesExpanded ? "chevron.up" : "chevron.down")
                            }
                            CopyNotesButton(text: r.localizedNotes)
                        }
                        .font(Font2.rounded(13, .semibold)).foregroundColor(Palette.sky)
                        .buttonStyle(.plain)
                    }
                }
                if model.betaPick != nil {
                    HStack(spacing: 8) {
                        Label(T("Выбрана бета-версия."), systemImage: "flask.fill")
                            .font(Font2.rounded(12)).foregroundColor(Palette.warning)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 4)
                        Button(T("Обычная версия")) { model.clearBetaPick() }
                            .buttonStyle(SecondaryButtonStyle())
                            .disabled(model.phase.isBusy)
                    }
                }
                if model.isRollback, let latest = model.latest {
                    HStack(spacing: 8) {
                        Label(T("Выбрана старая версия — будет откат."), systemImage: "clock.arrow.circlepath")
                            .font(Font2.rounded(12)).foregroundColor(Palette.warning)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 4)
                        Button(T("Вернуть %@", latest.baseVersion)) { model.select(latest) }
                            .buttonStyle(SecondaryButtonStyle())
                            .disabled(model.phase.isBusy)
                    }
                }
                HStack(spacing: 8) {
                    updateButton
                    Spacer(minLength: 0)
                }
                versionsSection
            } else if let err = model.feedError {
                Label(err, systemImage: "exclamationmark.icloud")
                    .font(Font2.rounded(13)).foregroundColor(Palette.warning)
                    .fixedSize(horizontal: false, vertical: true)
                Button(T("Проверить ещё раз")) { Task { await model.refresh() } }
                    .buttonStyle(SecondaryButtonStyle())
            } else {
                HStack { ProgressView().tint(Palette.sky); Text(T("Ищу последний релиз…")).foregroundColor(Palette.muted) }
            }
        }
        .animation(.spring(), value: model.selectedTag)
        .card()
    }

    /// Rollback: the newest release and the five versions before it, each with its own changelog.
    @ViewBuilder private var versionsSection: some View {
        let window = model.rollbackWindow
        if window.count > 1 {
            VStack(alignment: .leading, spacing: 10) {
                Button {
                    Haptics.selection()
                    withAnimation(.spring()) { showVersions.toggle() }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "clock.arrow.circlepath")
                        Text(T("Другие версии"))
                        Spacer()
                        Image(systemName: showVersions ? "chevron.up" : "chevron.down")
                    }
                    .font(Font2.rounded(15, .semibold)).foregroundColor(Palette.sky)
                    .padding(.vertical, 4)
                }
                .buttonStyle(.plain)
                .disabled(model.phase.isBusy)
                if showVersions {
                    ForEach(window) { r in versionRow(r) }
                    Text(T("Откат — до %@ версий назад. Более старые версии недоступны.", String(PatcherModel.rollbackDepth)))
                        .font(Font2.rounded(12)).foregroundColor(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.top, 2)
        }
    }

    private func versionRow(_ r: GHRelease) -> some View {
        let selected = r.tagName == model.selectedRelease?.tagName
        let expanded = expandedTags.contains(r.tagName)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(r.title).font(Font2.rounded(15, .semibold)).foregroundColor(Palette.text)
                        if r.tagName == model.latest?.tagName {
                            Image(systemName: "star.fill").font(.system(size: 10)).foregroundColor(Palette.sky)
                        }
                        if model.isInstalled(r) {
                            Image(systemName: "checkmark.circle.fill").font(.system(size: 12)).foregroundColor(Palette.success)
                        }
                        if model.isRevoked(r) {
                            Image(systemName: "nosign").font(.system(size: 12, weight: .bold)).foregroundColor(Palette.danger)
                        }
                    }
                    Text(Format.date(r.publishedAt)).font(Font2.rounded(12)).foregroundColor(Palette.muted)
                }
                Spacer()
                if selected {
                    Pill(text: T("Выбрана"), icon: "checkmark")
                } else {
                    Button(T("Выбрать")) { model.select(r) }
                        .buttonStyle(SecondaryButtonStyle())
                }
            }
            if !r.localizedNotes.isEmpty {
                HStack(spacing: 16) {
                    Button {
                        Haptics.selection()
                        withAnimation(.spring()) {
                            if expanded { expandedTags.remove(r.tagName) } else { expandedTags.insert(r.tagName) }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(T("Список изменений"))
                            Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        }
                    }
                    if expanded { CopyNotesButton(text: r.localizedNotes) }
                }
                .font(Font2.rounded(13, .semibold)).foregroundColor(Palette.sky)
                .buttonStyle(.plain)
                if expanded {
                    Text(r.localizedNotes).font(Font2.rounded(13)).foregroundColor(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                        .transition(.opacity)
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Palette.surface2)
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(selected ? Palette.sky.opacity(0.7) : .clear, lineWidth: 1.5))
        )
    }

    /// Step 4 (1.2.0: «сделай интерфейс патчера понятнее»): the three ways to build, each with one line on when to take it.
    private var actions: some View {
        VStack(alignment: .leading, spacing: 14) {
            stepHeader(4, T("Сборка"), icon: "hammer.fill", done: false)
            if let r = model.selectedRelease, model.isRevoked(r) {
                Label(T("Выбранная версия отключена — собрать её можно, но мод в ней работать не будет."),
                      systemImage: "nosign")
                    .font(Font2.rounded(12, .medium)).foregroundColor(Palette.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
            buildOption(
                note: model.installBlocker ?? T("Есть свой сертификат (.p12 + профиль) — патчер подпишет и сразу установит. Данные TikTok сохранятся."),
                blocked: model.installBlocker != nil
            ) {
                Button { model.requestBuild(.install) } label: {
                    Label(model.isRollback
                          ? T("Собрать и установить %@", model.selectedRelease?.baseVersion ?? "")
                          : T("Собрать и установить"), systemImage: "arrow.down.app.fill")
                }
                .buttonStyle(PrimaryButtonStyle(enabled: model.installBlocker == nil && !model.phase.isBusy))
                .disabled(model.installBlocker != nil || model.phase.isBusy)
            }
            Divider().overlay(Color.white.opacity(0.06))
            buildOption(
                note: model.exportBlocker ?? T("Готовый файл для AltStore, SideStore, eSign, Feather или TrollStore: подпишет ваш способ установки. Потом нажми «Сохранить» и выбери место."),
                blocked: model.exportBlocker != nil
            ) {
                Button { model.requestBuild(.export) } label: {
                    Label(T("Собрать IPA без подписи"), systemImage: "doc.zipper").frame(maxWidth: .infinity)
                }
                .buttonStyle(SecondaryButtonStyle())
                .disabled(model.exportBlocker != nil || model.phase.isBusy)
                .opacity(model.exportBlocker != nil || model.phase.isBusy ? 0.5 : 1)
            }
            Divider().overlay(Color.white.opacity(0.06))
            buildOption(
                note: model.jailbreakBlocker ?? T("Джейлбрейк (Dopamine): каждый файл подписан отдельно, как скриптом fakesign. Ставится через TrollStore (без переподписи — без ошибки 175) или AppSync."),
                blocked: model.jailbreakBlocker != nil
            ) {
                Button { model.requestJailbreak() } label: {
                    Label(T("Собрать для джейлбрейка"), systemImage: "terminal.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(SecondaryButtonStyle())
                .disabled(model.jailbreakBlocker != nil || model.phase.isBusy)
                .opacity(model.jailbreakBlocker != nil || model.phase.isBusy ? 0.5 : 1)
            }
        }
        .card()
    }

    private func buildOption<B: View>(note: String, blocked: Bool, @ViewBuilder button: () -> B) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            button()
            Text(note).font(Font2.rounded(12)).foregroundColor(blocked ? Palette.warning : Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var limitsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(T("Как это работает"), systemImage: "info.circle")
                .font(Font2.rounded(15, .semibold)).foregroundColor(Palette.text)
            Text(T("Патчер скачивает TikTok и мод с %@, вшивает мод и подписывает всё прямо на iPhone — сертификат и ключ не покидают телефон. Данные TikTok сохраняются, если bundle ID тот же и подпись той же командой.", ReleaseSource.slug))
                .font(Font2.rounded(13)).foregroundColor(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .card(fill: Palette.surface.opacity(0.6))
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
