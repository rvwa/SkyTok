// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
import SwiftUI
import UIKit

/// Tokens of the mod's «Облако» accent (src/Theme/CLDTheme.m): cloud #6F9FF4 on sky #B6E4FC, deep navy surfaces.
enum Palette {
    static let accent = Color(hex: 0x6F9FF4)
    static let sky = Color(hex: 0xB6E4FC)
    static let onSky = Color(hex: 0x0F2A4D)
    static let bg = Color(hex: 0x080E18)
    static let surface = Color(hex: 0x111B2A)
    static let surface2 = Color(hex: 0x172336)
    /// 1.4.27 (owner 22.12: no colour gradient on the background, colours laid out as in the reference store): a solid
    /// tonal container (M3 primaryContainer in our palette) instead of see-through accent tints, and the selected chip.
    static let container = Color(hex: 0x1C3150)
    static let containerHigh = Color(hex: 0x2A4670)
    static let text = Color(hex: 0xECF3F8)
    static let muted = Color(hex: 0x93A8BF)
    static let danger = Color(hex: 0xF2867D)
    static let success = Color(hex: 0x8FD9A8)
    static let warning = Color(hex: 0xE8CE9A)
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}

/// 1.4.22 (owner 18.12): the interface font. Nunito by default; a choice the user made in Settings is kept.
/// Nunito ships as one variable file (Resources/Nunito.ttf, wght 200–1000, OFL beside it), so every weight is a real
/// instance of the font, not a synthesized one. A glyph Nunito lacks comes from SF Rounded (the cascade list), then
/// from the system's own fallback (emoji, CJK).
enum Typeface: String, CaseIterable, Identifiable {
    case nunito, system
    var id: String { rawValue }

    static let key = "ui.font"
    /// The user's choice as saved (Settings shows this one).
    static var chosen: Typeface {
        get { Typeface(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .nunito }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: key) }
    }
    /// The font of this launch: a new choice applies after SkyStore is opened again (the snackbar in Settings says so),
    /// so one screen never mixes two fonts.
    static let current: Typeface = chosen

    var title: String { self == .nunito ? "Nunito" : T("Системный") }

    /// The font file's descriptor, registered once for this process (no Info.plist entry needed).
    fileprivate static let nunitoFile: UIFontDescriptor? = {
        guard let url = Bundle.main.url(forResource: "Nunito", withExtension: "ttf") else { return nil }
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        guard let list = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor], let d = list.first
        else { return nil }
        return d as UIFontDescriptor
    }()
}

enum Font2 {
    private static var cache: [String: Font] = [:]

    static func rounded(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        guard Typeface.current == .nunito, let base = Typeface.nunitoFile else {
            return .system(size: size, weight: weight, design: .rounded)
        }
        let wght = wghtValue(weight)
        let key = "\(size)|\(wght)"
        if let hit = cache[key] { return hit }
        let fallback = UIFont.systemFont(ofSize: size, weight: uiWeight(weight)).fontDescriptor
            .withDesign(.rounded) ?? UIFont.systemFont(ofSize: size).fontDescriptor
        let d = base.addingAttributes([
            UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): [0x7767_6874: wght],   // 'wght'
            UIFontDescriptor.AttributeName(rawValue: kCTFontCascadeListAttribute as String): [fallback],
        ])
        let ui = UIFont(descriptor: d, size: size)
        let f = Font(ui as CTFont)
        cache[key] = f
        return f
    }

    /// Nunito looks a step lighter than SF at the same nominal weight; the hierarchy keeps the same order.
    private static func wghtValue(_ w: Font.Weight) -> Int {
        switch w {
        case .ultraLight: return 200
        case .thin: return 250
        case .light: return 300
        case .medium: return 560
        case .semibold: return 680
        case .bold: return 780
        case .heavy: return 880
        case .black: return 980
        default: return 450
        }
    }

    private static func uiWeight(_ w: Font.Weight) -> UIFont.Weight {
        switch w {
        case .ultraLight: return .ultraLight
        case .thin: return .thin
        case .light: return .light
        case .medium: return .medium
        case .semibold: return .semibold
        case .bold: return .bold
        case .heavy: return .heavy
        case .black: return .black
        default: return .regular
        }
    }

}

// MARK: - Ripple (1.4.22, owner 18.12: «рипл из точки касания внутри формы»)

/// An M3 state layer for a pressed surface: a circle grows from the finger inside the shape and fades out.
/// It sits over the content, takes no touches and never changes the size of what it covers. The finger is seen by a
/// passive recognizer on the window (TouchSpot): a SwiftUI drag gesture here would hold up the scroll view (iOS 18).
struct Ripple<S: Shape>: ViewModifier {
    let shape: S
    var color: Color = .white
    @State private var waves: [Wave] = []
    @State private var pressed = false

    struct Wave: Identifiable { let id = UUID(); let at: CGPoint; var grown = false; var gone = false }

    func body(content: Content) -> some View {
        content
            .overlay(
                GeometryReader { geo in
                    let r = hypot(geo.size.width, geo.size.height)
                    ZStack {
                        shape.fill(color.opacity(pressed ? 0.06 : 0))
                        ForEach(waves) { w in
                            Circle().fill(color.opacity(w.gone ? 0 : 0.12))
                                .frame(width: r * 2, height: r * 2)
                                .scaleEffect(w.grown ? 1 : 0.05)
                                .position(w.at)
                        }
                    }
                    .clipShape(shape)
                }
                .allowsHitTesting(false)
            )
            .background(TouchSpot(began: start, ended: fadeAll))
    }

    private func start(at p: CGPoint) {
        withAnimation(Motion.effects) { pressed = true }
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        let w = Wave(at: p)
        waves.append(w)
        if waves.count > 3 { waves.removeFirst(waves.count - 3) }
        withAnimation(.easeOut(duration: 0.45)) {
            if let i = waves.firstIndex(where: { $0.id == w.id }) { waves[i].grown = true }
        }
    }

    private func fadeAll() {
        withAnimation(Motion.effects) { pressed = false }
        withAnimation(.easeOut(duration: 0.3)) {
            for i in waves.indices { waves[i].gone = true }
        }
        let ids = Set(waves.map(\.id))
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { waves.removeAll { ids.contains($0.id) } }
    }
}

/// Reports where a finger went down inside this view's frame, and when it lifted or moved away (a scroll began).
/// The recognizer never recognizes, cancels or delays anything: buttons and scroll views behave as without it.
struct TouchSpot: UIViewRepresentable {
    let began: (CGPoint) -> Void
    let ended: () -> Void

    func makeUIView(context: Context) -> Marker {
        let v = Marker()
        v.isUserInteractionEnabled = false
        v.backgroundColor = .clear
        return v
    }

    func updateUIView(_ v: Marker, context: Context) {
        v.began = began
        v.ended = ended
    }

    static func dismantleUIView(_ v: Marker, coordinator: ()) { v.detach() }

    final class Marker: UIView {
        var began: ((CGPoint) -> Void)?
        var ended: (() -> Void)?
        private var watcher: Watcher?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            detach()
            guard let window else { return }
            let w = Watcher(marker: self)
            window.addGestureRecognizer(w)
            watcher = w
        }

        func detach() {
            if let w = watcher { w.view?.removeGestureRecognizer(w) }
            watcher = nil
        }
    }

    final class Watcher: UIGestureRecognizer, UIGestureRecognizerDelegate {
        weak var marker: Marker?
        private var start: CGPoint?
        private var live = false

        init(marker: Marker) {
            self.marker = marker
            super.init(target: nil, action: nil)
            cancelsTouchesInView = false
            delaysTouchesBegan = false
            delaysTouchesEnded = false
            delegate = self
        }

        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            // the finger must be on the same screen as this view: a sheet over it lives in another branch of the window
            guard !live, touches.count == 1, let t = touches.first, let m = marker, let root = m.rootUnderWindow,
                  !m.isHiddenInTree, let hit = t.view, hit.isDescendant(of: root) else { return }
            let p = t.location(in: m)
            guard m.bounds.contains(p) else { return }
            start = t.location(in: nil)
            live = true
            m.began?(p)
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
            guard live, let s = start, let t = touches.first else { return }
            let q = t.location(in: nil)
            if hypot(q.x - s.x, q.y - s.y) > 10 { finish() }
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { finish(); state = .failed }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { finish(); state = .failed }
        override func reset() { super.reset(); if live { finish() } }

        private func finish() {
            guard live else { return }
            live = false
            marker?.ended?()
        }
    }
}

private extension UIView {
    /// The ancestor right under the window: one per presented screen (the app's root, each sheet).
    var rootUnderWindow: UIView? {
        var v: UIView = self
        while let up = v.superview { if up is UIWindow { return v }; v = up }
        return nil
    }

    /// Hidden or fully transparent somewhere up the tree (a screen under another one).
    var isHiddenInTree: Bool {
        var v: UIView? = self
        while let x = v { if x.isHidden || x.alpha < 0.01 { return true }; v = x.superview }
        return false
    }
}

extension View {
    func ripple<S: Shape>(_ shape: S, color: Color = .white) -> some View { modifier(Ripple(shape: shape, color: color)) }
    func ripple(cornerRadius: CGFloat, color: Color = .white) -> some View {
        modifier(Ripple(shape: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous), color: color))
    }
}

/// 1.4.0 (owner 04.12: «слегка переработать по Material 3 Expressive»). A small shape scale by role and two springs;
/// values are ours (SwiftUI has no Material tokens), chosen to read as M3 Expressive: rounder containers, bouncier
/// spatial motion, no bounce on colour and opacity.
enum Shape3 {
    static let small: CGFloat = 12      // chips inside cards, rows in a list
    static let medium: CGFloat = 18     // rows that act as one control
    static let large: CGFloat = 28      // cards
    static let extraLarge: CGFloat = 36 // the floating toolbar, hero surfaces
}

enum Motion {
    private static var reduced: Bool { UIAccessibility.isReduceMotionEnabled }
    /// Position, size, shape (expressive: a visible, short overshoot); a plain short fade-like ease with Reduce Motion.
    static var spatial: Animation { reduced ? .easeInOut(duration: 0.18) : .spring(response: 0.42, dampingFraction: 0.72) }
    static var spatialFast: Animation { reduced ? .easeInOut(duration: 0.12) : .spring(response: 0.28, dampingFraction: 0.68) }
    /// Colour and opacity: no overshoot.
    static var effects: Animation { reduced ? .easeInOut(duration: 0.15) : .spring(response: 0.3, dampingFraction: 1) }
}

enum Haptics {
    static func tap() { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }
    static func selection() { UISelectionFeedbackGenerator().selectionChanged() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func error() { UINotificationFeedbackGenerator().notificationOccurred(.error) }
    static func warning() { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
}

/// The mod's scalloped «spark» chip outline (CLDShapes.m), as a SwiftUI shape.
struct Spark: Shape {
    var lobes = 9
    var depth: CGFloat = 0.07

    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) / 2
        var p = Path()
        let steps = 180
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps) * 2 * .pi
            let rr = r * (1 - depth + depth * cos(CGFloat(lobes) * t))
            let pt = CGPoint(x: c.x + rr * cos(t - .pi / 2), y: c.y + rr * sin(t - .pi / 2))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }
}

struct Card: ViewModifier {
    var padding: CGFloat = 18
    var fill: Color = Palette.surface

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Shape3.large, style: .continuous)
                    .fill(fill)
            )
    }
}

extension View {
    func card(padding: CGFloat = 18, fill: Color = Palette.surface) -> some View {
        modifier(Card(padding: padding, fill: fill))
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var enabled = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Font2.rounded(17, .semibold))
            .foregroundColor(enabled ? Palette.onSky : Palette.muted)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(RoundedRectangle(cornerRadius: configuration.isPressed ? Shape3.small : 30, style: .continuous)
                .fill(enabled ? Palette.sky : Palette.surface2))
            .ripple(RoundedRectangle(cornerRadius: configuration.isPressed ? Shape3.small : 30, style: .continuous), color: Palette.onSky)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(Motion.spatialFast, value: configuration.isPressed)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    var tint: Color = Palette.sky

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Font2.rounded(15, .semibold))
            .foregroundColor(tint)
            .padding(.vertical, 11)
            .padding(.horizontal, 16)
            .background(RoundedRectangle(cornerRadius: configuration.isPressed ? 10 : 22, style: .continuous)
                .fill(tint.opacity(configuration.isPressed ? 0.2 : 0.12)))
            .ripple(RoundedRectangle(cornerRadius: configuration.isPressed ? 10 : 22, style: .continuous), color: tint)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(Motion.spatialFast, value: configuration.isPressed)
    }
}

struct Pill: View {
    let text: String
    var icon: String? = nil
    var tint: Color = Palette.sky

    var body: some View {
        HStack(spacing: 5) {
            if let icon { Image(systemName: icon).font(.system(size: 11, weight: .bold)) }
            Text(text).font(Font2.rounded(12, .semibold))
        }
        .foregroundColor(tint)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Capsule().fill(tint.opacity(0.14)))
    }
}

/// Icon in a spark chip, like the rows of the mod's settings screen.
struct SparkIcon: View {
    let systemName: String
    var size: CGFloat = 38

    var body: some View {
        ZStack {
            Spark().fill(Palette.sky)
            Image(systemName: systemName)
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundColor(Palette.onSky)
        }
        .frame(width: size, height: size)
    }
}

struct Backdrop: View {
    var body: some View {
        ZStack {
            Palette.bg   // 1.4.27: one flat colour, as in the reference store (no glow at the top)
            ScreenTransitionHook().frame(width: 0, height: 0).accessibilityHidden(true)
        }
        .ignoresSafeArea()
    }
}

struct SectionTitle: View {
    let text: String

    var body: some View {
        Text(text)
            .font(Font2.rounded(13, .semibold))
            .foregroundColor(Palette.muted)
            .textCase(.uppercase)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

enum Format {
    /// Decimal units like ByteCountFormatter's .file style, but in the app language, not the system one.
    static func bytes(_ n: Int64) -> String {
        let units = L10n.language == .en ? ["bytes", "KB", "MB", "GB"] : ["Б", "КБ", "МБ", "ГБ"]
        var v = Double(n)
        var i = 0
        while v >= 1000, i < units.count - 1 { v /= 1000; i += 1 }
        let f = NumberFormatter()
        f.locale = L10n.language.locale
        f.maximumFractionDigits = i < 2 ? 0 : 1
        return "\(f.string(from: NSNumber(value: v)) ?? String(Int(v))) \(units[i])"
    }

    static func date(_ d: Date?) -> String {
        guard let d else { return "—" }
        let f = DateFormatter()
        f.locale = L10n.language.locale
        f.dateStyle = .medium
        f.timeStyle = .none
        return f.string(from: d)
    }

    /// 1.3.0: an average rating, «4,5» / «4.5» by the patcher's language.
    static func rating(_ v: Double) -> String {
        let f = NumberFormatter()
        f.locale = L10n.language.locale
        f.minimumFractionDigits = 1
        f.maximumFractionDigits = 1
        return f.string(from: NSNumber(value: v)) ?? String(format: "%.1f", v)
    }

    /// 1.2.5: date and time of a scheduled release, in the patcher's language.
    static func dateTime(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = L10n.language.locale
        f.dateStyle = .medium
        f.timeStyle = .short
        return f.string(from: d)
    }
}

enum Brand {
    /// The logo ships as loose Logo@2x/@3x.png (no asset catalog: actool doesn't run on Linux).
    /// SwiftUI's Image("Logo") only searches asset catalogs and rendered nothing; UIImage(named:) finds loose files.
    static var logo: Image { Image(uiImage: UIImage(named: "Logo") ?? UIImage()) }
    /// 1.4.0: SkyStore's own mark (the bag with a star), for the top bar.
    static var storeMark: Image { Image(uiImage: UIImage(named: "StoreMark") ?? UIImage()) }
}
