// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
import UIKit

// 1.4.9 (owner 07.12: «в SkyStore старый значок багхантера»): the mod's drawn badge glyphs ("cld:*" symbols from the server,
// accounts.mjs CATALOG), ported from its CLDBadgeView so both draw the same picture. Template images: the chip tints them.
enum BadgeGlyphs {
    private static let cache = NSCache<NSString, UIImage>()

    static func image(_ name: String, side: CGFloat) -> UIImage? {
        guard ["cld:net", "cld:net2", "cld:helper", "cld:poop"].contains(name) else { return nil }
        let key = "\(name)|\(Int(side))" as NSString
        if let hit = cache.object(forKey: key) { return hit }
        let S = side
        let fmt = UIGraphicsImageRendererFormat.preferred()
        fmt.opaque = false
        let img = UIGraphicsImageRenderer(size: CGSize(width: S, height: S), format: fmt).image { rc in
            let cx = rc.cgContext
            UIColor.black.setFill()
            UIColor.black.setStroke()
            switch name {
            case "cld:poop": poop(S, cx)
            case "cld:helper": helper(S)
            default: net(S, cx, level2: name == "cld:net2")
            }
        }.withRenderingMode(.alwaysTemplate)
        cache.setObject(img, forKey: key)
        return img
    }

    private static func poop(_ S: CGFloat, _ cx: CGContext) {
        let p = UIBezierPath(roundedRect: CGRect(x: S * 0.06, y: S * 0.62, width: S * 0.88, height: S * 0.30), cornerRadius: S * 0.15)
        p.append(UIBezierPath(roundedRect: CGRect(x: S * 0.16, y: S * 0.40, width: S * 0.68, height: S * 0.27), cornerRadius: S * 0.135))
        p.append(UIBezierPath(roundedRect: CGRect(x: S * 0.27, y: S * 0.21, width: S * 0.46, height: S * 0.23), cornerRadius: S * 0.115))
        let tip = UIBezierPath()
        tip.move(to: CGPoint(x: S * 0.36, y: S * 0.24))
        tip.addQuadCurve(to: CGPoint(x: S * 0.58, y: S * 0.04), controlPoint: CGPoint(x: S * 0.40, y: S * 0.06))
        tip.addQuadCurve(to: CGPoint(x: S * 0.62, y: S * 0.24), controlPoint: CGPoint(x: S * 0.56, y: S * 0.16))
        tip.close()
        p.append(tip)
        p.fill()
        cx.setBlendMode(.clear)
        let er = S * 0.065
        UIBezierPath(ovalIn: CGRect(x: S * 0.33 - er, y: S * 0.52 - er, width: er * 2, height: er * 2)).fill()
        UIBezierPath(ovalIn: CGRect(x: S * 0.67 - er, y: S * 0.52 - er, width: er * 2, height: er * 2)).fill()
        let smile = UIBezierPath()
        smile.move(to: CGPoint(x: S * 0.34, y: S * 0.72))
        smile.addQuadCurve(to: CGPoint(x: S * 0.66, y: S * 0.72), controlPoint: CGPoint(x: S * 0.5, y: S * 0.86))
        smile.lineWidth = max(1, S * 0.06)
        smile.lineCapStyle = .round
        smile.stroke()
        cx.setBlendMode(.normal)
    }

    private static func net(_ S: CGFloat, _ cx: CGContext, level2: Bool) {
        let lw = max(1.2, S * 0.075)
        let hc = CGPoint(x: S * 0.60, y: S * 0.30)
        let ra = S * 0.30, rb = S * 0.14, tilt = -28 * CGFloat.pi / 180
        func on(_ deg: CGFloat) -> CGPoint {
            let t = deg * .pi / 180, x = ra * cos(t), y = rb * sin(t)
            return CGPoint(x: hc.x + x * cos(tilt) - y * sin(tilt), y: hc.y + x * sin(tilt) + y * cos(tilt))
        }
        let tip = CGPoint(x: S * 0.84, y: S * 0.90)
        let bag = UIBezierPath()
        bag.move(to: on(180))
        for d in stride(from: 180, through: 0, by: -10) { bag.addLine(to: on(CGFloat(d))) }
        bag.addQuadCurve(to: tip, controlPoint: CGPoint(x: S * 0.98, y: S * 0.52))
        bag.addQuadCurve(to: on(180), controlPoint: CGPoint(x: S * 0.50, y: S * 0.78))
        bag.close()
        UIColor(white: 0, alpha: 0.32).setFill()
        bag.fill()
        cx.saveGState()
        bag.addClip()
        let mesh = UIBezierPath()
        var k = -S
        while k < 2 * S {
            mesh.move(to: CGPoint(x: k, y: 0)); mesh.addLine(to: CGPoint(x: k + S, y: S))
            mesh.move(to: CGPoint(x: k, y: S)); mesh.addLine(to: CGPoint(x: k + S, y: 0))
            k += S * 0.16
        }
        mesh.lineWidth = max(0.6, S * 0.03)
        mesh.stroke()
        cx.restoreGState()
        bag.lineWidth = lw * 0.55
        bag.lineJoinStyle = .round
        bag.stroke()
        let hoop = UIBezierPath()
        for d in stride(from: 0, through: 360, by: 10) {
            if d == 0 { hoop.move(to: on(0)) } else { hoop.addLine(to: on(CGFloat(d))) }
        }
        hoop.close()
        hoop.lineWidth = lw
        hoop.lineJoinStyle = .round
        hoop.stroke()
        let h0 = CGPoint(x: S * 0.06, y: S * 0.95), h1 = on(200)
        let handle = UIBezierPath()
        handle.move(to: h0)
        handle.addLine(to: h1)
        handle.lineWidth = lw * 1.1
        handle.lineCapStyle = .round
        handle.stroke()
        guard level2 else { return }
        // level 2: two bands across the handle, cut out of it
        cx.setBlendMode(.clear)
        var ux = h1.x - h0.x, uy = h1.y - h0.y
        let len = hypot(ux, uy)
        ux /= len; uy /= len
        for i in 0..<2 {
            let t = len * (0.42 + 0.18 * CGFloat(i))
            let m = CGPoint(x: h0.x + ux * t, y: h0.y + uy * t)
            let band = UIBezierPath()
            band.move(to: CGPoint(x: m.x - uy * lw, y: m.y + ux * lw))
            band.addLine(to: CGPoint(x: m.x + uy * lw, y: m.y - ux * lw))
            band.lineWidth = max(0.8, lw * 0.35)
            band.stroke()
        }
        cx.setBlendMode(.normal)
    }

    private static func helper(_ S: CGFloat) {
        let c = S / 2
        func ring(_ r: (Double) -> Double) -> UIBezierPath {
            let p = UIBezierPath()
            let n = 160
            for i in 0...n {
                let t = Double(i) / Double(n) * 2 * .pi
                var k = 0.5 + 0.5 * cos(8 * t)
                k = k * k * (3 - 2 * k)
                let rr = CGFloat(r(k))
                let pt = CGPoint(x: c + CGFloat(cos(t)) * rr, y: c + CGFloat(sin(t)) * rr)
                if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
            p.close()
            return p
        }
        let gear = ring { k in Double(S * 0.40) + Double(S * 0.07) * k }
        gear.append(ring { k in Double(S * 0.27) + Double(S * 0.035) * k })
        gear.usesEvenOddFillRule = true
        gear.fill()
        let a = S * 0.2
        let star = UIBezierPath()
        star.move(to: CGPoint(x: c, y: c - a))
        star.addQuadCurve(to: CGPoint(x: c + a, y: c), controlPoint: CGPoint(x: c + a * 0.16, y: c - a * 0.16))
        star.addQuadCurve(to: CGPoint(x: c, y: c + a), controlPoint: CGPoint(x: c + a * 0.16, y: c + a * 0.16))
        star.addQuadCurve(to: CGPoint(x: c - a, y: c), controlPoint: CGPoint(x: c - a * 0.16, y: c + a * 0.16))
        star.addQuadCurve(to: CGPoint(x: c, y: c - a), controlPoint: CGPoint(x: c - a * 0.16, y: c - a * 0.16))
        star.fill()
    }
}
