// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
import SwiftUI

// 1.4.22 (owner 18.12: the store «1:1 или очень близко» to the reference screens, on MD3 components): the segmented
// button, the snackbar and the tonal chip used by the store, the product page and Settings.

/// M3 segmented button: an outlined pill split into segments; the selected one is tonal with a check mark.
struct SegmentedButtons<Value: Hashable>: View {
    struct Item { let value: Value; let title: String }
    let items: [Item]
    @Binding var selection: Value

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                let on = item.value == selection
                Button {
                    guard !on else { return }
                    Haptics.selection()
                    withAnimation(Motion.spatialFast) { selection = item.value }
                } label: {
                    HStack(spacing: 6) {
                        if on {
                            Image(systemName: "checkmark").font(.system(size: 13, weight: .bold))
                                .transition(.scale.combined(with: .opacity))
                        }
                        Text(item.title).font(Font2.rounded(15, .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .foregroundColor(on ? Palette.onSky : Palette.text)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(segment(i).fill(on ? Palette.sky : Color.clear))
                    .ripple(segment(i), color: on ? Palette.onSky : Palette.text)
                    .contentShape(segment(i))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
                if i < items.count - 1 { Rectangle().fill(Palette.muted.opacity(0.5)).frame(width: 1) }
            }
        }
        .frame(height: 44)
        .overlay(Capsule().strokeBorder(Palette.muted.opacity(0.5), lineWidth: 1))
        .clipShape(Capsule())
    }

    private func segment(_ i: Int) -> SegmentShape {
        SegmentShape(leading: i == 0, trailing: i == items.count - 1)
    }
}

/// A segment's outline: round on the outer ends only.
struct SegmentShape: Shape {
    let leading: Bool
    let trailing: Bool

    func path(in r: CGRect) -> Path {
        let rad = r.height / 2
        var p = Path()
        p.move(to: CGPoint(x: r.minX + (leading ? rad : 0), y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - (trailing ? rad : 0), y: r.minY))
        if trailing {
            p.addArc(center: CGPoint(x: r.maxX - rad, y: r.midY), radius: rad, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
        } else {
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        }
        p.addLine(to: CGPoint(x: r.minX + (leading ? rad : 0), y: r.maxY))
        if leading {
            p.addArc(center: CGPoint(x: r.minX + rad, y: r.midY), radius: rad, startAngle: .degrees(90), endAngle: .degrees(270), clockwise: false)
        } else {
            p.addLine(to: CGPoint(x: r.minX, y: r.minY))
        }
        p.closeSubpath()
        return p
    }
}

/// M3 snackbar: a short line at the bottom, an optional action, gone by itself after a few seconds.
struct Snackbar: View {
    let text: String
    var action: (title: String, run: () -> Void)? = nil

    var body: some View {
        HStack(spacing: 12) {
            Text(text).font(Font2.rounded(15, .medium)).foregroundColor(Palette.bg)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            if let action {
                Button(action.title, action: action.run)
                    .font(Font2.rounded(15, .bold)).foregroundColor(Palette.onSky)
                    .padding(.horizontal, 14).frame(minHeight: 36)
                    .background(Capsule().fill(Palette.sky))
                    .buttonStyle(.plain)
            }
        }
        .padding(.leading, 16).padding(.trailing, 10).padding(.vertical, 10)
        .frame(minHeight: 52)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Palette.text))
        .padding(.horizontal, 16)
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .accessibilityElement(children: .combine)
    }
}

extension View {
    /// Shows `text` as a snackbar while it is non-nil; clears it after `seconds`.
    func snackbar(_ text: Binding<String?>, seconds: Double = 4) -> some View {
        overlay(alignment: .bottom) {
            if let t = text.wrappedValue {
                Snackbar(text: t)
                    .padding(.bottom, 12)
                    .task(id: t) {
                        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                        withAnimation(Motion.effects) { text.wrappedValue = nil }
                    }
            }
        }
        .animation(Motion.spatial, value: text.wrappedValue)
    }
}

/// A small tonal chip (version, licence, «установлено»).
struct TonalChip: View {
    let text: String
    var icon: String? = nil
    var tint: Color = Palette.sky

    var body: some View {
        HStack(spacing: 5) {
            if let icon { Image(systemName: icon).font(.system(size: 12, weight: .bold)) }
            Text(text).font(Font2.rounded(14, .semibold)).lineLimit(1)
        }
        .foregroundColor(tint)
        .padding(.horizontal, 12).frame(minHeight: 30)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(tint.opacity(0.16)))
    }
}

/// An outlined M3 chip that opens a link (source code, Telegram, site).
struct LinkChip: View {
    let title: String
    let icon: String
    let url: URL

    var body: some View {
        Link(destination: url) {
            Label(title, systemImage: icon)
                .font(Font2.rounded(15, .semibold)).foregroundColor(Palette.text)
                .padding(.horizontal, 14).frame(minHeight: 40)
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Palette.muted.opacity(0.55), lineWidth: 1))
                .ripple(cornerRadius: 10)
        }
    }
}
