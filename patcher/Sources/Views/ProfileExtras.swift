// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
import AVFoundation
import SwiftUI
import UIKit

// 1.4.6 (owner 06.12): the profile's music and stickers, as SkyTok shows them (server 2.1.64, profile.mjs). SkyStore
// only shows them: they are changed in SkyTok, which holds the account's verification token.
//   GET /music/<uid>.json      {tracks: [{id, title, url, cover, speed, dur}]}
//   GET /cosmetics/<uid>.json  {items, layout: [{id, x, y, scale, rot}]}
//   GET /cosmetics.json        [{id, name, img}]

struct ProfileTrack: Decodable, Identifiable, Equatable {
    let id: String
    let title: String
    /// The MP3 on skytok.site; nil for a SoundCloud link (1.4.10, server 2.1.67), which carries `sc` instead.
    let url: String?
    var sc: String? = nil
    let cover: String?
    let speed: Double?
    let dur: Double?
}

struct PlacedSticker: Decodable, Equatable {
    let id: String
    let x: Double
    let y: Double
    let scale: Double
    let rot: Double
}

struct StickerItem: Decodable, Equatable {
    let id: String
    let name: String
    let img: String?
}

@MainActor
final class ProfileExtras: ObservableObject {
    @Published var tracks: [ProfileTrack] = []
    @Published var stickers: [(PlacedSticker, URL)] = []
    private static var catalog: [String: StickerItem] = [:]
    private static var catalogAt = Date.distantPast

    func load(_ uid: String) async {
        struct Music: Decodable { let tracks: [ProfileTrack] }
        struct Cos: Decodable { let layout: [PlacedSticker] }
        async let m = try? AccountAPI.call("GET", "/music/\(uid).json")
        async let c = try? AccountAPI.call("GET", "/cosmetics/\(uid).json")
        if let (d, code) = await m, code == 200, let music = try? AccountAPI.decode(Music.self, d) { tracks = music.tracks }
        guard let (d, code) = await c, code == 200, let cos = try? AccountAPI.decode(Cos.self, d), !cos.layout.isEmpty else { return }
        if Date().timeIntervalSince(Self.catalogAt) > 300,
           let (cd, cc) = try? await AccountAPI.call("GET", "/cosmetics.json"), cc == 200,
           let list = try? AccountAPI.decode([StickerItem].self, cd) {
            Self.catalog = Dictionary(list.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            Self.catalogAt = Date()
        }
        stickers = cos.layout.compactMap { s in
            guard let img = Self.catalog[s.id]?.img, let url = URL(string: img) else { return nil }
            return (s, url)
        }
    }
}

/// Stickers laid over a profile header: x, y are shares of its width and height (the sticker's centre).
struct StickerLayer: View {
    let stickers: [(PlacedSticker, URL)]
    var base: CGFloat = 56

    var body: some View {
        GeometryReader { geo in
            ForEach(Array(stickers.enumerated()), id: \.offset) { _, item in
                let (s, url) = item
                AsyncImage(url: url) { phase in
                    if let img = phase.image { img.resizable().scaledToFit() } else { Color.clear }
                }
                .frame(width: base * s.scale, height: base * s.scale)
                .rotationEffect(.degrees(s.rot))
                .position(x: geo.size.width * s.x, y: geo.size.height * s.y)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// One player for every profile: a new track stops the one before.
@MainActor
final class ProfilePlayer: ObservableObject {
    static let shared = ProfilePlayer()
    @Published private(set) var playing: String?
    private var player: AVPlayer?
    private var end: NSObjectProtocol?

    func toggle(_ t: ProfileTrack) {
        if playing == t.id { stop(); return }
        stop()
        // a SoundCloud track plays in SoundCloud's own player (the server never has its sound)
        if let sc = t.sc, let open = URL(string: "https://w.soundcloud.com/player/?url=https%3A%2F%2Fapi.soundcloud.com%2Ftracks%2F\(sc)&auto_play=true") {
            UIApplication.shared.open(open)
            return
        }
        guard let link = t.url, let url = URL(string: link) else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        try? AVAudioSession.sharedInstance().setActive(true)
        let item = AVPlayerItem(url: url)
        item.audioTimePitchAlgorithm = .timeDomain
        let p = AVPlayer(playerItem: item)
        end = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.stop() }
        }
        player = p
        playing = t.id
        p.playImmediately(atRate: Float(min(2, max(0.5, t.speed ?? 1))))
    }

    func stop() {
        player?.pause()
        player = nil
        if let end { NotificationCenter.default.removeObserver(end) }
        end = nil
        playing = nil
    }
}

/// The profile's playlist; nothing when it is empty.
struct MusicCard: View {
    let tracks: [ProfileTrack]
    @ObservedObject private var player = ProfilePlayer.shared

    var body: some View {
        if !tracks.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(T("Музыка")).font(Font2.rounded(17, .semibold)).foregroundColor(Palette.text)
                ForEach(tracks) { t in
                    Button { Haptics.tap(); player.toggle(t) } label: {
                        HStack(spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 10).fill(Palette.surface2)
                                if let c = t.cover, let url = URL(string: c) {
                                    AsyncImage(url: url) { phase in
                                        if let img = phase.image { img.resizable().scaledToFill() } else { Color.clear }
                                    }
                                } else {
                                    Image(systemName: "music.note").foregroundColor(Palette.muted)
                                }
                            }
                            .frame(width: 44, height: 44)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(t.title).font(Font2.rounded(15, .semibold)).foregroundColor(Palette.text).lineLimit(1)
                                Text(detail(t)).font(Font2.rounded(13)).foregroundColor(Palette.muted)
                            }
                            Spacer()
                            Image(systemName: t.sc != nil ? "arrow.up.right.circle.fill" : player.playing == t.id ? "pause.fill" : "play.fill")
                                .font(.system(size: 18, weight: .semibold)).foregroundColor(Palette.sky)
                                .frame(width: 44, height: 44)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(player.playing == t.id ? T("Пауза: %@", t.title) : T("Слушать: %@", t.title))
                }
            }
            .card(padding: 14)
            .onDisappear { player.stop() }
        }
    }

    private func detail(_ t: ProfileTrack) -> String {
        var parts: [String] = []
        if t.sc != nil { parts.append("SoundCloud") }
        if let d = t.dur { parts.append(String(format: "%d:%02d", Int(d) / 60, Int(d) % 60)) }
        if let s = t.speed, abs(s - 1) > 0.01 { parts.append("×" + String(format: s.truncatingRemainder(dividingBy: 0.5) == 0 ? "%.1f" : "%.2f", s)) }
        return parts.joined(separator: " · ")
    }
}
