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

enum Font2 {
    static func rounded(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .rounded)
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
                    .overlay(
                        RoundedRectangle(cornerRadius: Shape3.large, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.06), lineWidth: 1)
                    )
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
            Palette.bg
            RadialGradient(colors: [Palette.accent.opacity(0.28), .clear],
                           center: .init(x: 0.5, y: -0.05), startRadius: 10, endRadius: 420)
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
