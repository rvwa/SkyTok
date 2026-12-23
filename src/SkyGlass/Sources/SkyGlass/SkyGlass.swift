// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// 22.12 (owner: «стекло кнопок в ликвид гласе сделаешь как скачаю, ну там оно как на примере 1в1 должно быть»; the example is
// the kit's SkyTokGlass.swift): the example's optical surface, as a view the mod's CLDGlassPlate puts under a button, a tile or
// a card. One surface per shape: the system glass (.glassEffect, iOS 26) tinted by the plate's colour at the example's depth,
// the example's light rim (a 0.65 pt gradient stroke, bright at the top left and the bottom right) and its short soft shadow.
// The mod loads this library only on iOS 26+ and only while «Понижение прозрачности» is off: by the owner's word the menu's
// glass must not change with that setting, and the system glass does (it turns frosted), so there the mod keeps its own glass.
import UIKit
import SwiftUI

private extension Color {
    init(sky value: Int) {
        self.init(.sRGB, red: Double((value >> 16) & 255) / 255,
                  green: Double((value >> 8) & 255) / 255,
                  blue: Double(value & 255) / 255, opacity: 1)
    }
}

final class SkyGlassModel: ObservableObject {
    @Published var ink = Color.clear
    @Published var depth = 0.76
    @Published var radius: CGFloat = 24
    @Published var outline: CGPath?
    @Published var shadow = false
}

// The plate's outline: its rounded rectangle (continuous corners) or the mod's own path, in the plate's bounds.
struct SkyOutline: InsettableShape {
    var radius: CGFloat
    var outline: CGPath?
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        if let o = outline {
            guard inset > 0, rect.width > 2 * inset, rect.height > 2 * inset else { return Path(o) }
            let t = CGAffineTransform(translationX: rect.midX, y: rect.midY)
                .scaledBy(x: (rect.width - 2 * inset) / rect.width, y: (rect.height - 2 * inset) / rect.height)
                .translatedBy(x: -rect.midX, y: -rect.midY)
            return Path(o).applying(t)
        }
        let r = max(0, min(radius, min(rect.width, rect.height) / 2) - inset)
        return Path(roundedRect: rect.insetBy(dx: inset, dy: inset), cornerRadius: r, style: .continuous)
    }

    func inset(by amount: CGFloat) -> SkyOutline {
        var s = self
        s.inset += amount
        return s
    }
}

// The example's SkySurface, without its «solid» branch (see the top).
private struct SkySurface<S: InsettableShape>: ViewModifier {
    var shape: S
    var ink: Color
    var depth: Double
    var shadow: Bool

    // 22.12 (owner, 335745/333806: «нативный ликвид глас, должен выглядеть именно так, во всем интерфейсе»; the example is
    // the reference's tab bar — clear glass, what is behind it shows through, the bright rim): on the cards the plate's colour
    // is only a thin veil, the rest is the system's own glass.
    // 23.12 (owner, 336272: the coloured glass matte, not so transparent): how much of the colour lies on the glass is the
    // plate's to say (CLDGlassPlate -pushSwift: a thin veil, or the coat of a coloured tile).
    private var veil: Double { min(0.9, max(0, depth)) }

    @ViewBuilder private func lens(_ content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular.tint(ink.opacity(veil)), in: shape)
        } else {
            content.background {
                shape.fill(.ultraThinMaterial)
                    .overlay(shape.fill(ink.opacity(veil)))
                    .allowsHitTesting(false)
            }
        }
    }

    func body(content: Content) -> some View {
        lens(content)
            .overlay {
                shape.strokeBorder(LinearGradient(stops: [
                    .init(color: .white.opacity(0.78), location: 0),
                    .init(color: .white.opacity(0.16), location: 0.30),
                    .init(color: .white.opacity(0.03), location: 0.59),
                    .init(color: .white.opacity(0.58), location: 1)
                ], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.65)
                .allowsHitTesting(false)
            }
            .shadow(color: Color(sky: 0x263958).opacity(shadow ? 0.11 : 0), radius: 12, y: 6)
    }
}

struct SkyGlassPlate: View {
    @ObservedObject var model: SkyGlassModel

    var body: some View {
        Color.clear
            .modifier(SkySurface(shape: SkyOutline(radius: model.radius, outline: model.outline),
                                 ink: model.ink, depth: model.depth, shadow: model.shadow))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea()
    }
}

// What the mod creates (NSClassFromString(@"CLDSwiftGlassView")): a plain view that hosts the surface and takes no touches.
@objc(CLDSwiftGlassView)
public final class SkyGlassHostView: UIView {
    private let model = SkyGlassModel()
    private var host: UIHostingController<SkyGlassPlate>?

    public override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        let h = UIHostingController(rootView: SkyGlassPlate(model: model))
        h.view.backgroundColor = .clear
        h.view.isUserInteractionEnabled = false
        h.view.frame = bounds
        h.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        if #available(iOS 16.4, *) { h.safeAreaRegions = [] }
        addSubview(h.view)
        host = h
    }

    required init?(coder: NSCoder) { return nil }

    // ink: the plate's colour; depth: its opacity on the glass (0…0.9); outline: nil for the radius.
    @objc(setInk:depth:radius:outline:shadow:)
    public func set(ink: UIColor, depth: Double, radius: CGFloat, outline: UIBezierPath?, shadow: Bool) {
        let c = Color(uiColor: ink)
        if model.ink != c { model.ink = c }
        if model.depth != depth { model.depth = depth }
        if model.radius != radius { model.radius = radius }
        let p = outline?.cgPath
        if p != nil || model.outline != nil { model.outline = p }
        if model.shadow != shadow { model.shadow = shadow }
    }
}
