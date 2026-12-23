// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
import UIKit
import UniformTypeIdentifiers

/// Plain UIKit document picker, presented on top of whatever is on screen.
/// SwiftUI's .fileImporter dropped the selection on device (tapping a file did nothing), so the patcher
/// uses UIDocumentPickerViewController directly. `asCopy: true` hands back a private copy inside the
/// app's tmp folder: no security-scoped access to keep alive and the file can simply be moved.
final class DocumentPicker: NSObject, UIDocumentPickerDelegate {
    /// 1.4.23: one kept alive for pickers opened from SwiftUI views (the IPA of a release).
    static let shared = DocumentPicker()
    private var onPick: ((URL) -> Void)?
    private var onCancel: (() -> Void)?

    func present(onPick: @escaping (URL) -> Void, onCancel: @escaping () -> Void) {
        self.onPick = onPick
        self.onCancel = onCancel
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.item], asCopy: true)
        picker.allowsMultipleSelection = false
        picker.delegate = self
        guard let top = Self.topViewController() else { return }
        top.present(picker, animated: true)
    }

    /// "Сохранить в…": the user picks a folder (Files, iCloud Drive, another app's folder) and iOS copies the
    /// file there; `onPick` gets the destination URL.
    func export(_ file: URL, onPick: @escaping (URL) -> Void, onCancel: @escaping () -> Void) {
        self.onPick = onPick
        self.onCancel = onCancel
        let picker = UIDocumentPickerViewController(forExporting: [file], asCopy: true)
        picker.delegate = self
        guard let top = Self.topViewController() else { return }
        top.present(picker, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        let pick = onPick
        clear()
        if let url = urls.first { pick?(url) }
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        let cancel = onCancel
        clear()
        cancel?()
    }

    private func clear() {
        onPick = nil
        onCancel = nil
    }

    private static func topViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive } ?? UIApplication.shared.connectedScenes.first as? UIWindowScene
        var top = scene?.windows.first { $0.isKeyWindow }?.rootViewController ?? scene?.windows.first?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}
