// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
import SwiftUI
import UIKit

extension Color {
    /// "#RRGGBB" from the server.
    init?(hexString s: String) {
        guard s.count == 7, s.hasPrefix("#"), let v = UInt32(s.dropFirst(), radix: 16) else { return nil }
        self.init(hex: v)
    }
}

struct AvatarView: View {
    let path: String?
    var size: CGFloat = 44
    var fallback: String = ""

    var body: some View {
        ZStack {
            Circle().fill(Palette.surface2)
            if let url = AccountAPI.absolute(path) {
                AsyncImage(url: url) { phase in
                    if let img = phase.image { img.resizable().scaledToFill() } else { initials }
                }
            } else {
                initials
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }

    private var initials: some View {
        Text(String(fallback.prefix(1)).uppercased())
            .font(Font2.rounded(size * 0.42, .bold)).foregroundColor(Palette.muted)
    }
}

/// The nickname in the colours SkyTok gives it (the gradient of the newest badge, or the user's own colour).
struct NickText: View {
    let text: String
    let style: UserStyle?
    var size: CGFloat = 17

    var body: some View {
        let label = Text(text).font(Font2.rounded(size, .bold))
        if let n = style?.nick, n.count == 2, let a = Color(hexString: n[0]), let b = Color(hexString: n[1]) {
            label.foregroundColor(.clear)
                .overlay(LinearGradient(colors: [a, b], startPoint: .leading, endPoint: .trailing).mask(label))
                .lineLimit(1)
        } else {
            label.foregroundColor(Palette.text).lineLimit(1)
        }
    }
}

struct BadgeChip: View {
    let badge: BadgeInfo
    var size: CGFloat = 22

    var body: some View {
        let a = Color(hexString: badge.c.first ?? "") ?? Palette.sky
        let b = Color(hexString: badge.c.last ?? "") ?? Palette.accent
        if let art = Self.art(for: badge) {
            // 1.4.20 (owner 16.12: «в скайсторе отображаются старые виды бейджей»): the mod draws each built-in badge as the
            // owner's picture since 2.1.97 (CLDBadgeView CLDBadgeArt) — no shape, gradient or tint; inset 6 of 96 as there.
            Image(uiImage: art).resizable().interpolation(.high).scaledToFit()
                .padding(size * 6 / 96)
                .frame(width: size, height: size)
                .accessibilityLabel(BadgeNames.title(badge.title))
        } else if badge.id == "beta" {
            DeveloperGlyph(colors: [a, b])
                .frame(width: size, height: size)
                .accessibilityLabel(BadgeNames.title(badge.title))
        } else {
            chip(a, b)
        }
    }

    /// The mod's picture of a built-in badge (Resources/badge-<id>.png): by id, «cld:net2» is Bug Hunter II. A badge with its
    /// own picture from the server (custom ones, another mod's) keeps the chip.
    private static var artCache: [String: UIImage] = [:]
    static func art(for badge: BadgeInfo) -> UIImage? {
        guard badge.img == nil else { return nil }
        let key = badge.symbol == "cld:net2" ? "bughunter2" : badge.id
        guard key.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }) else { return nil }
        if let hit = artCache[key] { return hit }
        guard let img = UIImage(named: "badge-\(key)") else { return nil }
        artCache[key] = img
        return img
    }

    private func chip(_ a: Color, _ b: Color) -> some View {
        ZStack {
            Spark().fill(LinearGradient(colors: [a, b], startPoint: .topLeading, endPoint: .bottomTrailing))
            if let url = AccountAPI.absolute(badge.img) {
                AsyncImage(url: url) { phase in
                    if let img = phase.image { img.resizable().scaledToFit().padding(size * 0.16) } else { symbol }
                }
            } else {
                symbol
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel(BadgeNames.title(badge.title))
    }

    @ViewBuilder private var symbol: some View {
        if let drawn = BadgeGlyphs.image(badge.symbol, side: size * 0.6) {
            Image(uiImage: drawn).renderingMode(.template).resizable().scaledToFit()
                .frame(width: size * 0.6, height: size * 0.6).foregroundColor(Color(hex: 0x0F1622).opacity(0.85))
        } else {
            Image(systemName: UIImage(systemName: badge.symbol) != nil ? badge.symbol : "seal.fill")
                .font(.system(size: size * 0.46, weight: .bold)).foregroundColor(Color(hex: 0x0F1622).opacity(0.85))
        }
    }
}

/// 1.4.15 (owner 09.12: «бейдж разраба сделай более красивым, минималистичным»; mod 2.1.106): only «</>», no backing —
/// round-capped strokes with a diagonal gradient, the mod's geometry on a 288 × 288 canvas with a 30-pt stroke.
struct DeveloperGlyph: View {
    let colors: [Color]

    var body: some View {
        GeometryReader { geo in
            let k = min(geo.size.width, geo.size.height) / 288
            let p = { (x: CGFloat, y: CGFloat) in CGPoint(x: x * k, y: y * k) }
            Path { path in
                path.move(to: p(96, 82)); path.addLine(to: p(38, 144)); path.addLine(to: p(96, 206))
                path.move(to: p(192, 82)); path.addLine(to: p(250, 144)); path.addLine(to: p(192, 206))
                path.move(to: p(166, 62)); path.addLine(to: p(122, 226))
            }
            .stroke(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing),
                    style: StrokeStyle(lineWidth: 30 * k, lineCap: .round, lineJoin: .round))
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

struct BadgeRow: View {
    let badges: [BadgeInfo]
    var size: CGFloat = 22
    var limit = 8

    var body: some View {
        HStack(spacing: 4) {
            ForEach(badges.prefix(limit)) { BadgeChip(badge: $0, size: size) }
            if badges.count > limit {
                Text("+\(badges.count - limit)").font(Font2.rounded(12, .semibold)).foregroundColor(Palette.muted)
            }
        }
    }
}

struct Stars: View {
    let value: Double
    var size: CGFloat = 13

    var body: some View {
        HStack(spacing: 2) {
            ForEach(1...5, id: \.self) { i in
                Image(systemName: value >= Double(i) - 0.25 ? "star.fill" : value >= Double(i) - 0.75 ? "star.leadinghalf.filled" : "star")
                    .font(.system(size: size, weight: .semibold))
                    .foregroundColor(Palette.warning)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(T("Оценка %@ из 5", Format.rating(value)))
    }
}

/// Someone's profile: from a review, or the author of a product.
struct ProfileSheet: View {
    @Environment(\.dismiss) private var dismiss
    let user: PublicUser
    /// 1.4.2: the full profile (description, reviews) is read when the sheet opens.
    @State private var full: PublicUser?
    private var shown: PublicUser { full ?? user }
    @StateObject private var extras = ProfileExtras()   // 1.4.6: music and stickers

    var body: some View {
        ZStack {
            Palette.bg.ignoresSafeArea()
            ScrollView {
            VStack(spacing: 14) {
                HStack {
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 28)).foregroundColor(Palette.muted)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(T("Закрыть"))
                }
                VStack(spacing: 8) {
                    AvatarView(path: user.avatar, size: 96, fallback: user.handle)
                    NickText(text: user.nick, style: user.style, size: 24)
                    Text("@\(user.handle)").font(Font2.rounded(15)).foregroundColor(Palette.muted)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .overlay(StickerLayer(stickers: extras.stickers))
                if let b = user.style?.badges, !b.isEmpty {
                    VStack(spacing: 8) {
                        ForEach(b) { badge in
                            HStack(spacing: 10) {
                                BadgeChip(badge: badge, size: 28)
                                Text(BadgeNames.title(badge.title)).font(Font2.rounded(15, .medium)).foregroundColor(Palette.text)
                                Spacer()
                            }
                        }
                    }
                    .card(padding: 14)
                }
                if let bio = shown.bio, !bio.isEmpty {
                    Text(bio).font(Font2.rounded(15)).foregroundColor(Palette.text)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }
                // 1.4.2 (owner: «при переходе на их профиль можешь перейти на соц.сети»)
                HStack(spacing: 10) {
                    if let url = URL(string: "https://www.tiktok.com/@\(user.handle)") {
                        Link(destination: url) { Label("TikTok", systemImage: "music.note") }.buttonStyle(SecondaryButtonStyle())
                    }
                    if let tg = shown.tg, let url = URL(string: "https://t.me/\(tg)") {
                        Link(destination: url) { Label("Telegram", systemImage: "paperplane.fill") }.buttonStyle(SecondaryButtonStyle())
                    }
                }
                MusicCard(tracks: extras.tracks)
                if let rs = full?.reviews, !rs.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(T("Отзывы")).font(Font2.rounded(17, .semibold)).foregroundColor(Palette.text)
                        ForEach(rs) { r in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 8) {
                                    Text(r.name).font(Font2.rounded(15, .semibold)).foregroundColor(Palette.text)
                                    Stars(value: Double(r.stars), size: 12)
                                }
                                if !r.text.isEmpty {
                                    Text(r.text).font(Font2.rounded(14)).foregroundColor(Palette.muted).fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .card(padding: 14)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 24)
            }
        }
        .preferredColorScheme(.dark)
        .task {
            async let x: Void = extras.load(user.uid)
            if let p = try? await AccountAPI.user(user.uid) { full = p }
            await x
        }
    }
}

/// Catalog badge titles come from the server in Russian (as in the mod); custom badges keep their own title.
enum BadgeNames {
    static func title(_ t: String) -> String {
        switch t {
        case "Олд": return T("Олд")
        case "Менеджер": return T("Менеджер")
        case "Помощь в разработке": return T("Помощь в разработке")
        case "Фишка-дел": return T("Фишка-дел")
        case "Медийка": return T("Медийка")
        case "Друг": return T("Друг")
        case "Сладость": return T("Сладость")
        case "Жырный СкайТокер": return T("Жырный СкайТокер")
        case "Промокодер": return T("Промокодер")
        case "Секретный промокодер": return T("Секретный промокодер")
        case "Рисовальщик": return T("Рисовальщик")
        case "Бургер Кинг": return T("Бургер Кинг")
        default: return t
        }
    }
}
