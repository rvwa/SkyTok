// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// Accent tint — TikTok's own UI follows the mod's accent.
//
// TikTok's identity is a two-colour pair: brand red (#FE2C55: like heart, double-tap
// heart, follow "+", record, badges) and brand cyan (#25F4EE / #20D5EC: secondary
// highlights). Only those two hue bands are remapped, everything neutral stays as it is:
//   red  → the accent itself; its neighbours (pressed, dimmed, pastel) keep their distance from it
//   cyan → the accent too (23.12, as in the reference; it was a neighbour hue, +40°), and so is the online green
//
// Where colours come from, and where they are caught:
//   TUX colour tokens     +[UIColor tux_colorName:theme:(p3:)], hex helpers — wrapped (dynamic
//                         colours stay dynamic: the remap runs per trait collection)
//   code-built colours    +[UIColor colorWithRed:green:blue:alpha:]
//   Lottie (Swift engine) / shapes   -[CAShapeLayer setFillColor:/setStrokeColor:],
//                         -[CALayer setBackgroundColor:], colour animations in -addAnimation:forKey:
//   PNG icons             -[UIImageView setImage:] for small single-colour asset icons in a
//                         brand band (the like heart, "+" badges): shown as a TEMPLATE image
//                         with the mapped tintColor — UIKit's own tinting, crisp edges, no
//                         per-pixel recolouring (the old chroma-key gave the hearts fringes).
//                         Multi-colour artwork is never touched.
//   story ring            -[TTKAvatarRingView setBorderColors:forBorderView:] — the unviewed
//                         ring becomes an accent → neighbour-hue gradient.
// Gated by feature.accentTint (ON by default). An accent change re-resolves visible
// dynamic colours at once (trait flip); a relaunch repaints everything.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <os/lock.h>
#import <dlfcn.h>
#import <mach-o/getsect.h>
#import "CLDSettings.h"
#import "CLDTheme.h"
#import "CLDAvatarHook.h"
#import "CLDLogger.h"

static void CLDFindModRange(void);
static volatile BOOL gTint = NO;
static volatile BOOL gSurf = NO;   // feature.accentSurfaces: neutral plates / chips in accent tones too
static volatile BOOL gText = NO;
// 23.12 (owner, Saved 336676: «полностью повтори то, где и как применяются цвета темы»): the reference's theme. It is a ground
// and a colour of words, each theme (light, dark) its own; every neutral colour TikTok's theme owns lands between the two, as
// far along as it was bright. Where they come from, the first that is there: AMOLED (dark only), the Material seed's
// neutrals, a ready theme (theme.ground), a background picked by hand. With none of them the neutrals are the accent's tones
// (feature.accentSurfaces) or TikTok's own.
// A colour that came out of here carries a mark: its 0–255 steps end in a quarter (nothing the eye sees; TikTok's constants
// are whole steps). The same colour passes several of the hooks below on its way to the screen, and a marked one is left
// as it is: otherwise a picked red would turn into the accent and a plate would go a step darker each time.
static inline CGFloat CLDMark(CGFloat v) {
    CGFloat q = round(MIN(1, MAX(0, v)) * 255);
    return q <= 0 ? 0 : (q >= 255 ? q - 0.25 : q + 0.25) / 255;
}
static BOOL CLDMarked(CGFloat r, CGFloat g, CGFloat b) {
    CGFloat c[3] = {r, g, b};
    int marks = 0;
    for (int i = 0; i < 3; i++) {
        if (c[i] == 0) continue;
        CGFloat f = c[i] * 255 - floor(c[i] * 255);
        if (fabs(f - 0.25) > 0.02 && fabs(f - 0.75) > 0.02) return NO;
        marks++;
    }
    return marks > 0;
}
static inline void CLDMarkRGB(CGFloat *r, CGFloat *g, CGFloat *b) { *r = CLDMark(*r); *g = CLDMark(*g); *b = CLDMark(*b); }
typedef struct { int kind; BOOL amoled; CGFloat g[3], t[3]; } CLDNeut;   // kind: 0 TikTok's, 1 the accent's tones, 2 a theme
static CLDNeut gNeutRing[32];                       // a change takes the next one: a reader on another thread never sees half of it
static const CLDNeut *volatile gNL = &gNeutRing[0], *volatile gND = &gNeutRing[0];
static inline BOOL CLDNeutOn(void) { return gNL->kind || gND->kind; }
static void CLDThemeStep(const CLDNeut *n, BOOL dark, CGFloat lum, CGFloat *r, CGFloat *g, CGFloat *b) {
    CGFloat k = MIN(1, MAX(0, dark ? lum : 1 - lum));
    if (dark) k = n->amoled ? (k <= 0.16 ? 0 : (k - 0.16) / 0.84) : pow(k, 1.5);
    *r = n->g[0] + (n->t[0] - n->g[0]) * k;
    *g = n->g[1] + (n->t[1] - n->g[1]) * k;
    *b = n->g[2] + (n->t[2] - n->g[2]) * k;
    CLDMarkRGB(r, g, b);
}
static inline CGFloat CLDLum(CGFloat r, CGFloat g, CGFloat b) { return 0.2126 * r + 0.7152 * g + 0.0722 * b; }
// 19.12 (owner: «сделай все по цветам и тем как их можно настроить, больше как у маргит, 1в1, те же их применения»): the
// reference's interface colours. A colour per role, the light and the dark theme each their own
// (ui.colors = {dark: {role: "RRGGBB"}, light: {…}}), AMOLED (pure black backgrounds in the dark theme, theme.amoled) and
// ready themes (theme.preset). A role takes only TikTok's colour tokens whose NAME says what they are (tux_colorName:
// BGPrimary, TextSecondary, LinePrimary …), never a colour guessed from its value — as the reference takes only views
// whose resource name is clear.
static os_unfair_lock gRoleLock = OS_UNFAIR_LOCK_INIT;
static NSDictionary *gRoles;            // @{@"dark": @{role: UIColor}, @"light": @{…}}; replaced whole, read under the lock
static volatile BOOL gAmoled = NO;
static NSString *gRoleSig;              // what the roles were at the last refresh (a change repaints the screen)
UIColor *CLDRoleColor(NSString *role, BOOL dark) {
    if (!role) return nil;
    os_unfair_lock_lock(&gRoleLock);
    UIColor *c = gRoles[dark ? @"dark" : @"light"][role];
    os_unfair_lock_unlock(&gRoleLock);
    if (!c && dark && gAmoled && ([role isEqualToString:@"background"] || [role isEqualToString:@"secondary_background"]))
        c = [UIColor colorWithRed:0 green:0 blue:0 alpha:1];
    return c;
}
BOOL CLDRoleColorsOn(void) {
    os_unfair_lock_lock(&gRoleLock);
    BOOL any = [gRoles[@"dark"] count] || [gRoles[@"light"] count];
    os_unfair_lock_unlock(&gRoleLock);
    return any || gAmoled;
}
static void CLDRolesReload(void) {
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    id all = [CLDSettings.shared objectForKey:@"ui.colors"];
    for (NSString *mode in @[@"dark", @"light"]) {
        id m = [all isKindOfClass:NSDictionary.class] ? ((NSDictionary *)all)[mode] : nil;
        NSMutableDictionary *d = [NSMutableDictionary dictionary];
        if ([m isKindOfClass:NSDictionary.class])
            for (id k in (NSDictionary *)m) {
                id v = ((NSDictionary *)m)[k];
                unsigned hex = 0;
                if ([k isKindOfClass:NSString.class] && [v isKindOfClass:NSString.class] && [v length] == 6 && [[NSScanner scannerWithString:v] scanHexInt:&hex])
                    d[k] = [UIColor colorWithRed:CLDMark(((hex >> 16) & 0xFF) / 255.0) green:CLDMark(((hex >> 8) & 0xFF) / 255.0) blue:CLDMark((hex & 0xFF) / 255.0) alpha:1];
            }
        out[mode] = d;
    }
    os_unfair_lock_lock(&gRoleLock);
    gRoles = out;
    os_unfair_lock_unlock(&gRoleLock);
    gAmoled = [[CLDSettings.shared objectForKey:@"theme.amoled"] boolValue];
    CLDSettings *st = CLDSettings.shared;
    gRoleSig = [NSString stringWithFormat:@"%@|%d|%@|%d|%@|%d", [all isKindOfClass:NSDictionary.class] ? [all description] : @"", gAmoled,
                [[st objectForKey:@"theme.ground"] description] ?: @"", [st boolForKey:@"theme.material"], [st objectForKey:@"md3.seed"] ?: @"", [st boolForKey:@"theme.tiktok"]];
}
// The role a TikTok colour token plays, by its name.
static NSString *CLDRoleForToken(NSString *n) {
    if (![n isKindOfClass:NSString.class] || n.length < 4) return nil;
    if ([n hasPrefix:@"BGPrimary"] || [n hasPrefix:@"BGBase"] || [n hasPrefix:@"BGView"]) return @"background";
    if ([n hasPrefix:@"BGSecondary"] || [n hasPrefix:@"BGTertiary"]) return @"secondary_background";
    if ([n hasPrefix:@"BGLevitation"] || [n hasPrefix:@"BGInput"] || [n hasPrefix:@"BGElevat"] || [n hasPrefix:@"UIShapeNeutral"]) return @"surface";
    if ([n hasPrefix:@"TextPrimary"]) return @"text";
    if ([n hasPrefix:@"TextSecondary"] || [n hasPrefix:@"TextTertiary"] || [n hasPrefix:@"TextQuaternary"] || [n hasPrefix:@"TextPlaceholder"]) return @"secondary_text";
    if ([n hasPrefix:@"LinePrimary"] || [n hasPrefix:@"LineSecondary"] || [n hasPrefix:@"LineTertiary"]) return @"divider";
    if ([n isEqualToString:@"Primary"] || [n hasPrefix:@"BGBrand"] || [n hasPrefix:@"TextBrand"] || [n hasPrefix:@"PrimaryAlt"]) return @"control";
    return nil;
}   // feature.accentText: dark / grey text and glyph tints in accent tones
static UIColor *CLDTextToneAny(UIColor *c);
static UIColor *gWhiteSurface;     // opaque white layer backgrounds → this (see CLDTintSurfaceCG)
static NSMutableDictionary<NSNumber *, UIColor *> *gWhiteAlpha;   // see-through whites → the same at their opacity
static volatile CGFloat gHue1 = 0.38, gHue2 = 0.49, gSat = 0.7;   // primary / secondary hue, accent saturation
// 2.1.89 (owner: «все также меняется цвет лайка с одного на другой»): TikTok's bright red becomes exactly the accent
// the mod's own liked heart is drawn in (CLDLikeColors) — mapped by its own saturation it came out a shade off, and
// the heart changed colour whenever TikTok's heart and ours took turns.
static volatile CGFloat gRedR = 0, gRedG = 0, gRedB = 0;
static volatile CGFloat gAccS = 0.7, gAccV = 1;   // the accent's own saturation and brightness
static __thread BOOL gInTint = NO;

// Neutral chrome in the accent's tones (owner 0.33: profile header, comment panel and the rest
// of the UI stayed TikTok grey). Only plates and chips, never text or white backgrounds:
//   light grey fills  F1F1F1 / F8F8F8 / EAEAEA (v .86–.985)  → pale accent tone
//   faint black chips 000000/0.03–0.12 (inactive filter pills, placeholders) → faint accent
//   dark-mode plates  v .10–.24, mostly opaque                → deep accent tone
// Pure white / black, mid greys (text, glyphs) and anything chromatic stay as they are.
// Applied to colours (UIColor factories, layer fills), never to icon images.
static void CLDRGBtoHSB(CGFloat r, CGFloat g, CGFloat b, CGFloat *h, CGFloat *s, CGFloat *v);
// 2.1.98 (owner: «белые квадраты — сделай, что на белой теме акцент к фону всегда применяется, из эталона возьми, как акцент к
// фону применяется»): the reference's light theme. A light neutral grey is put as far from the accent's pale ground (the
// page's own tone, gWhiteSurface) towards the ink as it was from white — the level is 1 − its luminance — so every step
// keeps its contrast with the page and all of them (plates, near-white boxes behind avatars, dividers) wear one hue.
static void CLDHSBtoRGB(CGFloat h, CGFloat s, CGFloat v, CGFloat *r, CGFloat *g, CGFloat *b) {
    h = fmod(h, 1.0) * 6.0;
    int i = (int)floor(h);
    CGFloat f = h - i, p = v * (1 - s), q = v * (1 - s * f), t = v * (1 - s * (1 - f));
    switch (i % 6) {
        case 0: *r = v; *g = t; *b = p; break;
        case 1: *r = q; *g = v; *b = p; break;
        case 2: *r = p; *g = v; *b = t; break;
        case 3: *r = p; *g = q; *b = v; break;
        case 4: *r = t; *g = p; *b = v; break;
        default: *r = v; *g = p; *b = q; break;
    }
}
static void CLDLightGround(CGFloat lum, CGFloat *r, CGFloat *g, CGFloat *b) {
    const CLDNeut *n = gNL;
    if (n->kind == 2) { CLDThemeStep(n, NO, lum, r, g, b); return; }
    CGFloat gr, gg, gb, ir, ig, ib, k = MIN(1, MAX(0, 1 - lum));
    CLDHSBtoRGB(gHue1, 0.07, 1.0, &gr, &gg, &gb);
    CLDHSBtoRGB(gHue1, 0.25, 0.12, &ir, &ig, &ib);
    *r = gr + (ir - gr) * k; *g = gg + (ig - gg) * k; *b = gb + (ib - gb) * k;
    CLDMarkRGB(r, g, b);
}
static BOOL CLDMapNeutral(CGFloat *r, CGFloat *g, CGFloat *b, CGFloat *a) {
    const CLDNeut *light = gNL, *dark = gND;
    if (!light->kind && !dark->kind) return NO;
    CGFloat h, s, v;
    CLDRGBtoHSB(*r, *g, *b, &h, &s, &v);
    // TikTok's dark plates are faintly blue (#16191E, #161823 — s ≈ 0.2): neutral for us too
    // (0.57, owner: «цвета акцента на чёрной теме не работают»).
    if (s > (v <= 0.30 ? (dark->kind == 2 ? 0.42 : 0.30) : 0.07)) return NO;
    CGFloat ns, nv = v;
    if (v >= 0.86 && v <= 0.985 && *a > 0.3) {
        if (!light->kind) return NO;   // 2.1.98: the reference's light ground (was a fixed 13 % tone)
        CLDLightGround(0.2126 * *r + 0.7152 * *g + 0.0722 * *b, r, g, b);
        return YES;
    }
    else if (v <= 0.03 && *a >= 0.03 && *a <= 0.12) {
        if (!light->kind) return NO;
        if (light->kind == 2) { *r = light->t[0]; *g = light->t[1]; *b = light->t[2]; return YES; }   // the words' colour, as faint
        ns = MIN(0.85, MAX(0.5, gSat)); nv = 0.6; *a = MIN(0.2, *a * 2.2); }
    else if (v >= 0.07 && v <= 0.30 && *a > 0.5) {
        if (!dark->kind) return NO;
        if (dark->kind == 2) { CLDThemeStep(dark, YES, CLDLum(*r, *g, *b), r, g, b); return YES; }
        ns = 0.26;
    }
    else return NO;
    UIColor *c = [UIColor colorWithHue:gHue1 saturation:ns brightness:nv alpha:1];
    CGFloat al = 1;
    [c getRed:r green:g blue:b alpha:&al];
    CLDMarkRGB(r, g, b);
    return YES;
}

typedef enum { CLDBandNone = 0, CLDBandRed, CLDBandCyan, CLDBandPurple, CLDBandPink } CLDBand;

static void CLDRGBtoHSB(CGFloat r, CGFloat g, CGFloat b, CGFloat *h, CGFloat *s, CGFloat *v) {
    CGFloat mx = MAX(r, MAX(g, b)), mn = MIN(r, MIN(g, b)), d = mx - mn;
    *v = mx; *s = mx > 0 ? d / mx : 0;
    if (d <= 0) { *h = 0; return; }
    CGFloat hh = mx == r ? fmod((g - b) / d, 6.0) : mx == g ? (b - r) / d + 2.0 : (r - g) / d + 4.0;
    hh /= 6.0;
    *h = hh < 0 ? hh + 1.0 : hh;
}

static CLDBand CLDBandOf(CGFloat h, CGFloat s, CGFloat v) {
    if (s >= 0.55 && v >= 0.45 && (h >= 0.935 || h <= 0.025)) return CLDBandRed;   // #FE2C55 family
    if (s >= 0.50 && v >= 0.50 && h >= 0.47 && h <= 0.55) return CLDBandCyan;       // #25F4EE / #20D5EC
    // 0.61 (owner: a blue accent, yet the dark inbox / activity stayed violet): TikTok's purple
    // (#7439F9, #7642EC, #692CF4, #6A35E5 — unread rows, filter pills, IM badges) is brand colour
    // too: it follows the accent like the red does.
    if (s >= 0.45 && v >= 0.35 && h >= 0.68 && h <= 0.80) return CLDBandPurple;
    return CLDBandNone;
}

// The same for a colour (icons are told by CLDBandOf alone): the online green counts as the cyan, and the neighbours of
// TikTok's pink (within 20° of it, and its pastels) move with it, as in the reference.
static volatile BOOL gBrand = YES;   // NO after «Сбросить к теме TikTok»: its pink and cyan stay its own
static CLDBand CLDColourBand(CGFloat h, CGFloat s, CGFloat v) {
    if (!gBrand) return CLDBandNone;
    CLDBand band = CLDBandOf(h, s, v);
    if (band != CLDBandNone) return band;
    CGFloat deg = h * 360, off = fabs(deg - 348);
    if (deg >= 136 && deg <= 150 && s >= 0.78 && v >= 0.72 && v <= 0.92) return CLDBandCyan;
    if (off > 180) off = 360 - off;
    if ((off <= 20 && s >= 0.35 && v >= 0.35) || ((deg >= 300 || deg <= 10) && s >= 0.06 && v >= 0.25)) return CLDBandPink;
    return CLDBandNone;
}

static void CLDMapRGB(CGFloat *r, CGFloat *g, CGFloat *b, CLDBand band, CGFloat s, CGFloat v) {
    if (band == CLDBandCyan && gSat != 0 && s >= 0.6) { *r = gRedR; *g = gRedG; *b = gRedB; return; }
    if (band == CLDBandPink) {
        CGFloat h0, s0, v0;
        CLDRGBtoHSB(*r, *g, *b, &h0, &s0, &v0);
        CLDHSBtoRGB(fmod(gHue1 + h0 - 348.0 / 360.0 + 2.0, 1.0), gSat == 0 ? 0 : MIN(1, s / 0.827 * gAccS), MIN(1, v / 0.996 * gAccV), r, g, b);
        CLDMarkRGB(r, g, b);
        return;
    }
    if (band == CLDBandRed && gSat != 0 && s >= 0.6 && v >= 0.85) { *r = gRedR; *g = gRedG; *b = gRedB; return; }
    CGFloat h = band == CLDBandCyan ? gHue2 : gHue1;
    // Grey accent: grey, and a mid-dark one for the red band (follow buttons, "+" badges carry
    // white text / glyphs — a light grey made them vanish).
    CGFloat ns = gSat == 0 ? 0 : MIN(0.9, MAX(0.45, s * 0.6 + gSat * 0.4));
    CGFloat nv = gSat == 0 && band == CLDBandRed ? MIN(v, 0.42) : MAX(0.5, v);
    UIColor *c = [UIColor colorWithHue:h saturation:ns brightness:nv alpha:1];
    CGFloat a = 1;
    [c getRed:r green:g blue:b alpha:&a];
    CLDMarkRGB(r, g, b);
}
// What a repainted plain colour was: views keep the colour they were given, so when another theme is chosen the resync walk
// gives them TikTok's own again and it is mapped anew (one 0xRRGGBB → another; a colour TikTok's theme owns needs none).
static os_unfair_lock gOriginLock = OS_UNFAIR_LOCK_INIT;
static NSMutableDictionary<NSNumber *, NSNumber *> *gOrigin;
static inline uint32_t CLDHex24(CGFloat r, CGFloat g, CGFloat b) {
    return ((uint32_t)lround(r * 255) << 16) | ((uint32_t)lround(g * 255) << 8) | (uint32_t)lround(b * 255);
}
static void CLDOriginKeep(uint32_t from, CGFloat r, CGFloat g, CGFloat b) {
    uint32_t to = CLDHex24(r, g, b);
    os_unfair_lock_lock(&gOriginLock);
    if (!gOrigin) gOrigin = [NSMutableDictionary dictionary];
    if (gOrigin.count > 2048) [gOrigin removeAllObjects];
    gOrigin[@(to)] = @(from);
    os_unfair_lock_unlock(&gOriginLock);
}
// TikTok's own colour behind a mapped one; nil when it is not one of ours.
static UIColor *CLDOriginOf(UIColor *c) {
    CGFloat r, g, b, a;
    if (![c getRed:&r green:&g blue:&b alpha:&a] || !CLDMarked(r, g, b)) return nil;
    os_unfair_lock_lock(&gOriginLock);
    NSNumber *from = gOrigin[@(CLDHex24(r, g, b))];
    os_unfair_lock_unlock(&gOriginLock);
    if (!from) return nil;
    uint32_t h = from.unsignedIntValue;
    return [UIColor colorWithRed:((h >> 16) & 0xFF) / 255.0 green:((h >> 8) & 0xFF) / 255.0 blue:(h & 0xFF) / 255.0 alpha:a];
}

static UIColor *CLDTintColor(UIColor *c) {
    if (!gTint || gInTint || !c) return c;
    CGFloat r, g, b, a, h, s, v;
    if (![c getRed:&r green:&g blue:&b alpha:&a] || CLDMarked(r, g, b)) return c;
    uint32_t from = CLDHex24(r, g, b);
    CLDRGBtoHSB(r, g, b, &h, &s, &v);
    CLDBand band = CLDColourBand(h, s, v);
    gInTint = YES;
    BOOL mapped = YES;
    if (band != CLDBandNone) CLDMapRGB(&r, &g, &b, band, s, v);
    else mapped = CLDMapNeutral(&r, &g, &b, &a);
    UIColor *out = mapped ? [UIColor colorWithRed:r green:g blue:b alpha:a] : c;
    gInTint = NO;
    if (mapped) CLDOriginKeep(from, r, g, b);
    return out;
}

static UIColor *CLDTintAny(UIColor *c) {
    if (!gTint || ![c isKindOfClass:UIColor.class]) return c;
    if (CLDClassHas(c.class, @"Dynamic")) {
        return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
            return CLDTintColor([c resolvedColorWithTraitCollection:tc]);
        }];
    }
    return CLDTintColor(c);
}

// CGColor variant for layer setters; mapped colours are kept alive in a small cache.
static os_unfair_lock gCacheLock = OS_UNFAIR_LOCK_INIT;
static NSMutableDictionary<NSNumber *, UIColor *> *gCGCache;
static CGColorRef CLDTintCG(CGColorRef cg) {
    if (!gTint || gInTint || !cg) return cg;
    if (CGColorSpaceGetModel(CGColorGetColorSpace(cg)) != kCGColorSpaceModelRGB || CGColorGetNumberOfComponents(cg) < 4) return cg;
    const CGFloat *p = CGColorGetComponents(cg);
    CGFloat r = p[0], g = p[1], b = p[2], a = p[3], h, s, v;
    if (CLDMarked(r, g, b)) return cg;
    CLDRGBtoHSB(r, g, b, &h, &s, &v);
    CLDBand band = CLDColourBand(h, s, v);
    if (band == CLDBandNone && (!CLDNeutOn() || s > (v <= 0.30 ? 0.42 : 0.07))) return cg;
    uint32_t key = ((uint32_t)(r * 255) << 24) | ((uint32_t)(g * 255) << 16) | ((uint32_t)(b * 255) << 8) | (uint32_t)(a * 255);
    os_unfair_lock_lock(&gCacheLock);
    UIColor *m = gCGCache[@(key)];
    os_unfair_lock_unlock(&gCacheLock);
    if (!m) {
        gInTint = YES;
        BOOL mapped = YES;
        if (band != CLDBandNone) CLDMapRGB(&r, &g, &b, band, s, v);
        else mapped = CLDMapNeutral(&r, &g, &b, &a);
        m = mapped ? [UIColor colorWithRed:r green:g blue:b alpha:a] : [UIColor colorWithCGColor:cg];
        gInTint = NO;
        os_unfair_lock_lock(&gCacheLock);
        if (gCGCache.count > 512) [gCGCache removeAllObjects];
        gCGCache[@(key)] = m;
        os_unfair_lock_unlock(&gCacheLock);
    }
    return m.CGColor;
}

// MARK: - images

static const void *kBandKey = &kBandKey;   // on a UIImage: @(CLDBand) of a single-colour icon

// The band a small asset icon is drawn in, when ALL its opaque pixels are in one brand
// band (sampled on a 12×12 thumbnail); CLDBandNone for photos and multi-colour art.
static CLDBand CLDIconBand(UIImage *img) {
    if (!img || img.renderingMode == UIImageRenderingModeAlwaysTemplate || img.images.count) return CLDBandNone;
    if (!img.imageAsset || img.isSymbolImage) return CLDBandNone;   // downloaded pictures have no asset
    NSNumber *cached = objc_getAssociatedObject(img, kBandKey);
    if (cached) return (CLDBand)cached.intValue;
    CLDBand band = CLDBandNone;
    // 24.12 (a crash report, «scale must be > 0»): an icon of the catalog with no scale is drawn by CoreUI on the first look at its
    // pixels, and that throws
    CGImageRef cg = NULL;
    if (img.scale > 0 && img.size.width > 0 && img.size.height > 0) @try { cg = img.CGImage; } @catch (__unused NSException *e) { cg = NULL; }
    size_t w = cg ? CGImageGetWidth(cg) : 0, hgt = cg ? CGImageGetHeight(cg) : 0;
    if (cg && w && hgt && w <= 320 && hgt <= 320) {
        enum { N = 12 };
        uint8_t px[N * N * 4] = {0};
        CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
        CGContextRef ctx = CGBitmapContextCreate(px, N, N, 8, N * 4, sp, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
        CGColorSpaceRelease(sp);
        if (ctx) {
            CGContextDrawImage(ctx, CGRectMake(0, 0, N, N), cg);
            CGContextRelease(ctx);
            int seen = 0, other = 0;
            for (int i = 0; i < N * N; i++) {
                CGFloat a = px[i * 4 + 3] / 255.0;
                if (a < 0.6) continue;   // edges blend with transparency
                CGFloat h, sat, v;
                CLDRGBtoHSB(MIN(px[i * 4] / 255.0 / a, 1), MIN(px[i * 4 + 1] / 255.0 / a, 1), MIN(px[i * 4 + 2] / 255.0 / a, 1), &h, &sat, &v);
                CLDBand b = CLDBandOf(h, sat, v);
                if (b == CLDBandNone || (band != CLDBandNone && b != band)) other++;
                else band = b;
                seen++;
            }
            if (!seen || other * 10 > seen) band = CLDBandNone;   // ≥90% one band = a mono icon
        }
    }
    objc_setAssociatedObject(img, kBandKey, @(band), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return band;
}

static UIColor *CLDBandColor(CLDBand band) {
    // 2.1.89: a red mono icon (the liked heart among them) in exactly the like's accent
    if (band == CLDBandRed && gSat != 0) return [UIColor colorWithRed:gRedR green:gRedG blue:gRedB alpha:1];
    return [UIColor colorWithHue:band == CLDBandCyan ? gHue2 : gHue1 saturation:gSat == 0 ? 0 : MIN(0.9, MAX(0.55, gSat))
                      brightness:gSat == 0 && band == CLDBandRed ? 0.42 : 0.95 alpha:1];
}

// MARK: - TikTok colour factories (any signature, see CLDFontHook for the technique)

// A dark neutral background (black … #3a3a3a, opaque) → the accent's deep tone at least as
// bright as #181f18; plates a little lighter keep their steps.
static UIColor *CLDDarkSurface(UIColor *c) {
    CGFloat r, g, b, a, h, s, v;
    if (gInTint || ![c getRed:&r green:&g blue:&b alpha:&a] || a < 0.5) return c;
    CLDRGBtoHSB(r, g, b, &h, &s, &v);
    const CLDNeut *n = gND;
    if (!n->kind || s > (n->kind == 2 ? 0.42 : 0.30) || v > 0.30) return c;
    if (n->kind == 2) {
        CLDThemeStep(n, YES, CLDLum(r, g, b), &r, &g, &b);
        return [UIColor colorWithRed:r green:g blue:b alpha:a];
    }
    gInTint = YES;
    UIColor *out = [UIColor colorWithHue:gHue1 saturation:0.34 brightness:MAX(0.12, v + 0.05)   /* 2.1.4: «акценты на фонах выраженнее» */ alpha:a];
    gInTint = NO;
    return out;
}

#define CLD_TINT_MAX 16
static SEL gTintSel[CLD_TINT_MAX];
static IMP gTintImp[CLD_TINT_MAX];
static BOOL gTintNamed[CLD_TINT_MAX];   // its first argument is a colour's name, an object (told by the method's own types)
static unsigned gTintCount = 0;
typedef id (*CLDRegFn)(id, SEL, long, long, long, long, long, long,
                       double, double, double, double, double, double, double, double);

static id CLDTintWrap(id self, SEL _cmd, long a, long b, long c, long d, long e, long f,
                      double d0, double d1, double d2, double d3, double d4, double d5, double d6, double d7) {
    CLDRegFn orig = NULL;
    BOOL named = NO;
    for (unsigned i = 0; i < gTintCount; i++) if (gTintSel[i] == _cmd) { orig = (CLDRegFn)gTintImp[i]; named = gTintNamed[i]; break; }
    if (!orig) return nil;
    id raw = orig(self, _cmd, a, b, c, d, e, f, d0, d1, d2, d3, d4, d5, d6, d7);
    // 2.1.185: `a` of colorWithHex: is a number. Taken for an object it was retained before any check, and the app fell at
    // launch (0x1D60BF, a blue of TikTok's). Only a factory known to take a name has its argument looked at.
    if (!named || ![raw isKindOfClass:UIColor.class]) return CLDTintAny(raw);
    id name = (__bridge id)(void *)a;
    if (![name isKindOfClass:NSString.class]) return CLDTintAny(raw);
    // 24.12 (Saved 337739: the play counts on the covers «не видно»): TikTok names the colours that lie on a picture (white
    // words, black shades: TUXColorUIImageOverlay…, the older Const…) and gives them alike in both themes. A theme took them
    // for a page's words and ground: white came out as its own ink, a black shade as its lighter ground.
    if ([(NSString *)name containsString:@"ImageOverlay"] || [(NSString *)name hasPrefix:@"Const"]) return raw;
    // A colour of TikTok's theme, by its name. Always wrapped, so what is chosen later reaches the views TikTok already holds.
    // In turn: the colour picked for its role; a theme's step between the ground and the words; the accent's tones.
    // Dark theme (owner 0.42, photo 3 — profile on black with a green accent): TikTok's background tokens (BGPrimary #121212,
    // BGBase #000, BGLevitation #191919 …) take a deep accent tone. Only the BG* tokens: the feed's video black is a plain
    // constant, never one of these, so it stays black.
    UIColor *base = raw;
    BOOL ground = [(NSString *)name hasPrefix:@"BG"];
    NSString *role = CLDRoleForToken(name);
    // A token TikTok asked for in a fixed theme (white words over a video) is a plain colour: which theme it belongs to is told
    // by the colour itself — a dark ground or light words are the dark theme's — not by the screen's. No theme moves it.
    BOOL follows = CLDClassHas(base.class, @"Dynamic");
    BOOL words = [role hasSuffix:@"text"];
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        UIColor *own = [base resolvedColorWithTraitCollection:tc];
        BOOL dark = tc.userInterfaceStyle == UIUserInterfaceStyleDark;
        CGFloat r = 0, g = 0, bl = 0, al = 1;
        BOOL plain = [own getRed:&r green:&g blue:&bl alpha:&al];
        if (role) {   // its own colour, whatever the theme
            BOOL d1 = dark;
            if (!follows && plain) { CGFloat lum = CLDLum(r, g, bl); d1 = words ? lum > 0.5 : lum < 0.5; }
            UIColor *o = CLDRoleColor(role, d1);
            if (o) return al < 0.999 ? [o colorWithAlphaComponent:al] : o;
        }
        const CLDNeut *n = dark ? gND : gNL;
        if (n->kind == 2 && follows && plain && MAX(r, MAX(g, bl)) - MIN(r, MIN(g, bl)) <= 0.07) {
            CLDThemeStep(n, dark, CLDLum(r, g, bl), &r, &g, &bl);
            return [UIColor colorWithRed:r green:g blue:bl alpha:al];
        }
        UIColor *b = CLDTintColor(own);
        return ground && dark && n->kind == 1 ? CLDDarkSurface(b) : b;
    }];
}

static BOOL CLDForwardable(Method m) {
    char ret[64] = {0};
    method_getReturnType(m, ret, sizeof ret);
    if (ret[0] != '@') return NO;
    unsigned n = method_getNumberOfArguments(m), ints = 0, fps = 0;
    for (unsigned i = 2; i < n; i++) {
        char t[64] = {0};
        method_getArgumentType(m, i, t, sizeof t);
        const char *p = t;
        while (*p == 'r' || *p == 'n' || *p == 'N' || *p == 'o' || *p == 'O' || *p == 'R' || *p == 'V') p++;
        switch (*p) {
            case 'd': case 'f': fps++; break;
            case '@': case '#': case ':': case '*': case '^': case 'q': case 'Q': case 'l': case 'L':
            case 'i': case 'I': case 's': case 'S': case 'c': case 'C': case 'B': ints++; break;
            default: return NO;
        }
    }
    return ints <= 6 && fps <= 8;
}

static void CLDInstallColorFactories(void) {
#if defined(__arm64__)
    Class meta = object_getClass(UIColor.class);
    for (NSString *name in @[@"tux_colorName:theme:", @"tux_colorName:theme:p3:", @"colorWithHex:", @"colorWithHex:andAlpha:",
                             @"tux_experiment_acc_colorWithColorName:", @"tux_experiment_acc_dynamicColorWithColorName:"]) {
        Method m = class_getClassMethod(UIColor.class, NSSelectorFromString(name));
        if (!m || !CLDForwardable(m) || gTintCount >= CLD_TINT_MAX) continue;
        // Only methods UIColor's metaclass itself defines (categories); never a superclass's.
        unsigned cnt = 0; BOOL own = NO;
        Method *list = class_copyMethodList(meta, &cnt);
        for (unsigned i = 0; i < cnt; i++) if (list[i] == m) { own = YES; break; }
        free(list);
        if (!own) continue;
        gTintSel[gTintCount] = method_getName(m);
        gTintImp[gTintCount] = method_getImplementation(m);
        char kind[64] = {0};
        method_getArgumentType(m, 2, kind, sizeof kind);
        gTintNamed[gTintCount] = [name containsString:@"olorName"] && kind[0] == '@';
        gTintCount++;
        method_setImplementation(m, (IMP)CLDTintWrap);
    }
    CLDLog(@"Accent tint: wrapped %u TikTok colour factories", gTintCount);
#endif
}

// Visible views re-resolve their dynamic colours (the wrapped TUX tokens) right away.
static void CLDRepaintVisible(void) {
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
        if (![sc isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)sc).windows) {
            UIUserInterfaceStyle was = w.overrideUserInterfaceStyle;
            UIUserInterfaceStyle cur = w.traitCollection.userInterfaceStyle;
            w.overrideUserInterfaceStyle = cur == UIUserInterfaceStyleDark ? UIUserInterfaceStyleLight : UIUserInterfaceStyleDark;
            [w layoutIfNeeded];
            w.overrideUserInterfaceStyle = was;
        }
    }
}

// Re-sync every view's background with its CURRENT appearance (0.55, owner's photo 3 + dump:
// after leaving the app and coming back in the dark theme, half the inbox was the light accent
// surface #E8F0FF next to black rows). iOS snapshots a backgrounded app in both appearances; the
// light pass went through our white → pale-accent mapping, and views whose colour TikTok had
// set once were never re-resolved for dark. Each view with a dynamic background is resolved
// again for its own traits and goes back through the layer hook (so the mapping matches the
// theme now on screen). Also run on a theme switch and after the accent settings change, so
// they apply without a relaunch.
static BOOL CLDIsDynamicColor(UIColor *c) {
    NSString *n = NSStringFromClass(c.class);
    return [n containsString:@"Dynamic"] || [n containsString:@"Provider"];
}

static BOOL CLDCGRGBA(CGColorRef c, CGFloat out[4]);
static UIColor *CLDDarkChrome(CGColorRef color, id delegate);

static NSArray *CLDDarkGradientColors(NSArray *colors, CALayer *layer);
static CFAbsoluteTime gSwapUntil;       // another theme or accent was chosen a moment ago: plain colours are mapped anew too
static __thread BOOL gReplay;           // set by the walk below: this colour is TikTok's, given back
static UIColor *CLDTextToneAny(UIColor *c);
static NSUInteger CLDSwapPlain(UIView *v) {
    if (CFAbsoluteTimeGetCurrent() > gSwapUntil || [NSStringFromClass(v.class) hasPrefix:@"CLD"]) return 0;
    NSUInteger n = 0;
    CGFloat c[4];
    UIColor *bg = v.backgroundColor;
    if (bg && !CLDIsDynamicColor(bg) && CLDCGRGBA(v.layer.backgroundColor, c) && CLDMarked(c[0], c[1], c[2])) {
        gReplay = YES;
        v.backgroundColor = CLDTintColor(CLDOriginOf(bg) ?: bg);
        gReplay = NO;
        n++;
    }
    if ([v isKindOfClass:UILabel.class]) {
        UIColor *ink = ((UILabel *)v).textColor;
        UIColor *own = ink && !CLDIsDynamicColor(ink) ? CLDOriginOf(ink) : nil;
        if (own) { ((UILabel *)v).textColor = CLDTextToneAny(CLDTintColor(own)); n++; }
    }
    return n;
}
// 24.12 (Saved 337448: «вырисовывается квадрат, если менять оформление» — «Ваша история» kept the old accent's page tone): a
// black page surface takes the accent's deep tone in the layer hook, and nothing told it later that the tone was ours: the
// walk below knew only marked colours, and only for 2 s after the change, when the inbox may not be on screen at all.
// The view keeps what TikTok gave it next to what it was shown with; any later walk brings the tone up to date.
static const void *kPlainKey = &kPlainKey;
static void CLDPlainKeep(UIView *v, CGColorRef was, UIColor *shown) {
    objc_setAssociatedObject(v, kPlainKey, @[[UIColor colorWithCGColor:was], shown], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static BOOL CLDPlainRemap(UIView *v) {
    NSArray<UIColor *> *kept = objc_getAssociatedObject(v, kPlainKey);
    if (!kept || v.traitCollection.userInterfaceStyle != UIUserInterfaceStyleDark) return NO;
    CGColorRef cur = v.layer.backgroundColor;
    if (!cur || !CGColorEqualToColor(cur, kept[1].CGColor)) {   // TikTok has given it another colour since
        objc_setAssociatedObject(v, kPlainKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return NO;
    }
    UIColor *now = CLDDarkChrome(kept[0].CGColor, v);
    if (CGColorEqualToColor(cur, (now ?: kept[0]).CGColor)) return NO;
    v.layer.backgroundColor = (now ?: kept[0]).CGColor;
    if (now) CLDPlainKeep(v, kept[0].CGColor, now);
    else objc_setAssociatedObject(v, kPlainKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return YES;
}
static NSUInteger CLDResyncTree(UIView *v, int depth) {
    // 24.12 (Saved 337316: «Смифняфки» dark words on a dark tile): the walk took the menu's wide lilac tile for a page left
    // light in the dark theme and painted it deep. The mod's own views have the colours they were given.
    if ([NSStringFromClass(v.class) hasPrefix:@"CLD"]) return 0;
    // 25.12 (Saved 338630: the menu's cards were lost on its page): the root view of a screen of the mod is a plain UIView, so
    // the walk went into the menu and laid TikTok's page tone over the menu's own, a hair away from its cards
    UIResponder *of = v.nextResponder;
    if ([of isKindOfClass:UIViewController.class] && [NSStringFromClass(of.class) hasPrefix:@"CLD"]) return 0;
    NSUInteger fixed = CLDSwapPlain(v);
    if (CLDPlainRemap(v)) fixed++;
    UIColor *bg = v.backgroundColor;
    if (bg && CLDIsDynamicColor(bg)) {
        UIColor *r = [bg resolvedColorWithTraitCollection:v.traitCollection];
        CGColorRef cur = v.layer.backgroundColor;
        v.layer.backgroundColor = r.CGColor;   // through the hook: mapped for this appearance
        if (!cur || !CGColorEqualToColor(cur, v.layer.backgroundColor)) fixed++;
    }
    // A page-sized light background left from a light pass (iOS snapshots a backgrounded app in
    // both appearances; TikTok then set it as a static colour) inside a DARK view: deep accent
    // tone (or black with «Фоны под акцент» off). Only big views — pages, lists, headers.
    // Gradients (fades) set before their layer was on screen: once more, now that it can be told.
    if (v.window && v.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark) {
        NSMutableArray<CALayer *> *gl = [NSMutableArray arrayWithObject:v.layer];   // AWEGradientView: the view's own layer
        if (v.layer.sublayers.count) [gl addObjectsFromArray:v.layer.sublayers];
        for (CALayer *l in gl) {
            if (![l isKindOfClass:CAGradientLayer.class] || [l.name hasPrefix:@"cld."]) continue;
            NSArray *cols = ((CAGradientLayer *)l).colors;
            NSArray *dark = CLDDarkGradientColors(cols, l);
            if (dark) { ((CAGradientLayer *)l).colors = dark; fixed++; }
        }
    }
    // Dark chrome painted before the hook could tell (view not in a window yet): once more.
    if (v.window && v.layer.backgroundColor && v.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark) {
        CGFloat c[4];
        if (CLDCGRGBA(v.layer.backgroundColor, c) && ((c[3] > 0.99 && c[0] < 0.04 && c[1] < 0.04 && c[2] < 0.04) ||
                                                       (c[3] >= 0.05 && c[3] <= 0.30 && c[0] > 0.95 && c[1] > 0.95 && c[2] > 0.95))) {
            UIColor *dark = CLDDarkChrome(v.layer.backgroundColor, v);
            if (dark) { CLDPlainKeep(v, v.layer.backgroundColor, dark); v.layer.backgroundColor = dark.CGColor; fixed++; }
        }
    }
    if (v.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark && v.layer.backgroundColor &&
        v.bounds.size.width >= UIScreen.mainScreen.bounds.size.width * 0.85 && v.bounds.size.height >= 60) {
        CGColorRef cg = v.layer.backgroundColor;
        if (CGColorSpaceGetModel(CGColorGetColorSpace(cg)) == kCGColorSpaceModelRGB && CGColorGetNumberOfComponents(cg) >= 4) {
            const CGFloat *p = CGColorGetComponents(cg);
            CGFloat h, sat, val;
            CLDRGBtoHSB(p[0], p[1], p[2], &h, &sat, &val);
            if (val >= 0.85 && sat <= 0.2 && p[3] > 0.9) {
                UIColor *dark = gND->kind ? CLDDarkSurface([UIColor colorWithRed:0 green:0 blue:0 alpha:1]) : UIColor.blackColor;
                v.layer.backgroundColor = dark.CGColor;
                fixed++;
            }
        }
    }
    if (depth > 0) for (UIView *s in v.subviews) fixed += CLDResyncTree(s, depth - 1);
    return fixed;
}

extern BOOL CLDSystemSheetUp(void);
static void CLDResyncBackgrounds(NSString *why, BOOL force) {
    if (CLDSystemSheetUp()) return;   // never walk the whole UI while Files / share is opening
    if ((!gTint && !force) || UIApplication.sharedApplication.applicationState == UIApplicationStateBackground) return;
    NSUInteger fixed = 0;
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
        if (![sc isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)sc).windows) {
            if (w.hidden || CLDClassHas(w.class, @"Keyboard") || CLDClassHas(w.class, @"TextEffects")) continue;
            @try { fixed += CLDResyncTree(w, 60); } @catch (__unused NSException *e) {}
        }
    }
    static int logged;
    if (fixed && logged++ < 6) CLDLog(@"accent: re-synced %lu backgrounds (%@)", (unsigned long)fixed, why);
}

// 2.1.126 (owner's photo 318813: «когда из папки в папку переходишь такие полоски появляются» — the inbox header, the stories
// row and the filter row stood plain white between strips of the page's pale accent): after the folder change rebuilt the
// list, opaque white page surfaces under `root` take the page's tone again (light theme; the dark theme has its own pass).
static BOOL CLDIsPageChrome(UIView *v);
static CGColorRef CLDTintSurfaceCG(CGColorRef cg);
void CLDAccentWhiteSweep(UIView *root) {
    if (!root || !gTint || !gNL->kind || root.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark) return;
    NSUInteger fixed = 0;
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:root];
    for (int n = 0; q.count && n < 1500; n++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        if (v.hidden) continue;
        CGFloat c[4];
        if (v.layer.backgroundColor && ![v.layer.name hasPrefix:@"cld."] && CLDCGRGBA(v.layer.backgroundColor, c) && c[0] > 0.985 && c[1] > 0.985 && c[2] > 0.985 &&
            c[3] > 0.3 && v.bounds.size.width >= 120 && CLDIsPageChrome(v)) {
            CGColorRef want = CLDTintSurfaceCG(v.layer.backgroundColor);
            if (want && !CGColorEqualToColor(want, v.layer.backgroundColor)) { v.layer.backgroundColor = want; fixed++; }
        }
        [q addObjectsFromArray:v.subviews];
    }
    static int told;
    if (fixed && told++ < 4) CLDLog(@"accent: %lu white surfaces took the page tone after a list rebuild", (unsigned long)fixed);
}

static void CLDResyncSoon(NSString *why) {
    // Debounced: a burst of triggers (screens appearing, trait passes) gives ONE walk now-ish and
    // ONE a moment later (TikTok re-lays out its lists after the app is back).
    static BOOL pendingSoon, pendingLate;
    if (!pendingSoon) {
        pendingSoon = YES;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            pendingSoon = NO;
            CLDResyncBackgrounds(why, NO);
        });
    }
    if (!pendingLate) {
        pendingLate = YES;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            pendingLate = NO;
            CLDResyncBackgrounds(why, NO);
        });
    }
}

static BOOL CLDHexInto(id v, CGFloat out[3]) {
    unsigned hex = 0;
    if (![v isKindOfClass:NSString.class] || [v length] != 6 || ![[NSScanner scannerWithString:v] scanHexInt:&hex]) return NO;
    out[0] = ((hex >> 16) & 0xFF) / 255.0; out[1] = ((hex >> 8) & 0xFF) / 255.0; out[2] = (hex & 0xFF) / 255.0;
    return YES;
}
static void CLDNeutReload(void) {
    CLDSettings *st = CLDSettings.shared;
    NSDictionary *grounds = [st objectForKey:@"theme.ground"], *picked = [st objectForKey:@"ui.colors"];
    NSInteger seed = [CLDTheme materialSeedIndex];
    for (int dark = 0; dark < 2; dark++) {
        CLDNeut n = {0};
        NSString *mode = dark ? @"dark" : @"light";
        CGFloat white[3] = {1, 1, 1}, ink[3] = {0x16 / 255.0, 0x18 / 255.0, 0x23 / 255.0};
        memcpy(n.t, dark ? white : ink, sizeof n.t);
        if (gTint) {
            NSDictionary *own = [grounds isKindOfClass:NSDictionary.class] ? grounds[mode] : nil, *hand = [picked isKindOfClass:NSDictionary.class] ? picked[mode] : nil;
            if (![own isKindOfClass:NSDictionary.class]) own = nil;
            if (![hand isKindOfClass:NSDictionary.class]) hand = nil;
            if (seed >= 0) {
                UIColor *s = [CLDTheme colorFromHex:[[CLDTheme materialSeeds][(NSUInteger)seed] unsignedIntValue] ?: 0x6F9FF4];
                CGFloat a = 1;
                gInTint = YES;
                [[CLDTheme m3Tone:s chroma:4 turn:0 tone:dark ? 10 : 95] getRed:&n.g[0] green:&n.g[1] blue:&n.g[2] alpha:&a];
                [[CLDTheme m3Tone:s chroma:4 turn:0 tone:dark ? 95 : 10] getRed:&n.t[0] green:&n.t[1] blue:&n.t[2] alpha:&a];
                gInTint = NO;
                n.kind = 2;
            } else if (own && CLDHexInto(own[@"background"], n.g)) {
                CLDHexInto(own[@"text"], n.t);
                n.kind = 2;
            }
            if (CLDHexInto(hand[@"background"], n.g)) { CLDHexInto(hand[@"text"], n.t); n.kind = 2; }   // picked by hand: the rest follows it
            if (dark && gAmoled) { memset(n.g, 0, sizeof n.g); n.amoled = YES; n.kind = 2; }
            if (!n.kind && gSurf && gSat != 0) n.kind = 1;
        }
        for (int i = 0; i < 3; i++) { n.g[i] = CLDMark(n.g[i]); n.t[i] = CLDMark(n.t[i]); }
        const CLDNeut *now = dark ? gND : gNL;
        if (now->kind == n.kind && now->amoled == n.amoled && !memcmp(now->g, n.g, sizeof n.g) && !memcmp(now->t, n.t, sizeof n.t)) continue;
        static unsigned at;
        CLDNeut *slot = &gNeutRing[1 + at++ % 31];
        *slot = n;
        if (dark) gND = slot; else gNL = slot;
    }
}
static void CLDAccentTintRefresh(void) {
    CLDRolesReload();
    // This %ctor may run before Tweak.x registers defaults: unset means ON.
    id on = [CLDSettings.shared objectForKey:@"feature.accentTint"];
    gTint = on ? [on boolValue] : YES;
    id surf = [CLDSettings.shared objectForKey:@"feature.accentSurfaces"];
    gSurf = gTint && (surf ? [surf boolValue] : YES);
    id txt = [CLDSettings.shared objectForKey:@"feature.accentText"];
    gBrand = ![CLDSettings.shared boolForKey:@"theme.tiktok"];
    gText = gTint && gBrand && (txt ? [txt boolValue] : YES);
    CGFloat h = 0, s = 0, b = 0, a = 0;
    gInTint = YES;
    [CLDTheme.shared.accentBright getHue:&h saturation:&s brightness:&b alpha:&a];
    gInTint = NO;
    gHue1 = h;
    gHue2 = h;
    gAccS = s; gAccV = b;
    gSat = s < 0.08 ? 0 : MAX(0.5, s);   // a grey accent recolours to grey, not to its hue
    {
        CGFloat rr = 0, gg = 0, bb = 0, aa = 1;
        gInTint = YES;
        [CLDTheme.shared.accentBright getRed:&rr green:&gg blue:&bb alpha:&aa];
        gInTint = NO;
        gRedR = CLDMark(rr); gRedG = CLDMark(gg); gRedB = CLDMark(bb);
    }
    CLDNeutReload();
    os_unfair_lock_lock(&gCacheLock);
    [gCGCache removeAllObjects];
    os_unfair_lock_unlock(&gCacheLock);
    gWhiteSurface = nil;
    os_unfair_lock_lock(&gCacheLock);
    gWhiteAlpha = nil;
    os_unfair_lock_unlock(&gCacheLock);
}

static void CLDAccentTintChanged(void) {
    CGFloat h1 = gHue1, s1 = gSat; BOOL t = gTint, sf = gSurf, tx = gText;
    NSString *roles = gRoleSig;
    CLDAccentTintRefresh();
    BOOL off = t && !gTint;
    BOOL rolesMoved = ![roles ?: @"" isEqualToString:gRoleSig ?: @""];
    if (rolesMoved) dispatch_async(dispatch_get_main_queue(), ^{ [NSNotificationCenter.defaultCenter postNotificationName:@"CLDRoleColorsChanged" object:nil]; });
    if (rolesMoved || fabs(h1 - gHue1) > 0.001 || fabs(s1 - gSat) > 0.001 || t != gTint || sf != gSurf || tx != gText) dispatch_async(dispatch_get_main_queue(), ^{
        gSwapUntil = CFAbsoluteTimeGetCurrent() + 2;   // both walks of the resync
        CLDRepaintVisible();
        if (off) CLDResyncBackgrounds(@"tint off", YES);   // TikTok's own colours back (the hooks pass them through now)
        else CLDResyncSoon(@"settings");
    });
}

// 19.12: «Включённые переключатели», «Ползунки и прогресс» — TikTok's own switches, sliders and progress bars (the mod's
// own screens keep theirs). Put on as they come on screen and again when the roles change.
static BOOL CLDInModScreen(UIView *v) {
    for (UIResponder *r = v; r; r = r.nextResponder)
        if ([r isKindOfClass:UIViewController.class]) return [NSStringFromClass(r.class) hasPrefix:@"CLD"];
    return NO;
}
static void CLDRoleControl(UIView *v) {
    if (!v.window || CLDInModScreen(v)) return;
    BOOL dark = v.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
    if ([v isKindOfClass:UISwitch.class]) {
        UIColor *c = CLDRoleColor(@"switch", dark);
        if (c && ![((UISwitch *)v).onTintColor isEqual:c]) ((UISwitch *)v).onTintColor = c;
    } else if ([v isKindOfClass:UISlider.class]) {
        UIColor *c = CLDRoleColor(@"progress", dark);
        if (c && ![((UISlider *)v).minimumTrackTintColor isEqual:c]) ((UISlider *)v).minimumTrackTintColor = c;
    } else if ([v isKindOfClass:UIProgressView.class]) {
        UIColor *c = CLDRoleColor(@"progress", dark);
        if (c && ![((UIProgressView *)v).progressTintColor isEqual:c]) ((UIProgressView *)v).progressTintColor = c;
    }
}
static NSHashTable *gRoleControls;
%hook UISwitch
- (void)didMoveToWindow { %orig; if (CLDRoleColorsOn()) { CLDRoleControl((UIView *)self); [gRoleControls addObject:self]; } }
%end
%hook UISlider
- (void)didMoveToWindow { %orig; if (CLDRoleColorsOn()) { CLDRoleControl((UIView *)self); [gRoleControls addObject:self]; } }
%end
%hook UIProgressView
- (void)didMoveToWindow { %orig; if (CLDRoleColorsOn()) { CLDRoleControl((UIView *)self); [gRoleControls addObject:self]; } }
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;   // 2.1.1 version gate: a revoked version installs nothing
    gRoleControls = [NSHashTable weakObjectsHashTable];
    [NSNotificationCenter.defaultCenter addObserverForName:@"CLDRoleColorsChanged" object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) {
        for (UIView *v in gRoleControls.allObjects) CLDRoleControl(v);
    }];
    gCGCache = [NSMutableDictionary dictionary];
    CLDFindModRange();
    CLDAccentTintRefresh();
    CLDInstallColorFactories();
    [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification object:nil queue:nil
                                                usingBlock:^(__unused NSNotification *n) { CLDAccentTintChanged(); }];
    // 0.84: the live accent (adaptive interface / mood) moved — TikTok's colours set from now on
    // take its hue (cheap: caches only; no repaint of the whole UI twice a second).
    [NSNotificationCenter.defaultCenter addObserverForName:@"CLDAdaptiveDidChangeNotification" object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) { CLDAccentTintRefresh(); }];
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) { CLDResyncSoon(@"back in the app"); }];
}

// A screen appears in the dark theme (owner 0.57, profile photo): stale light plates are fixed
// right away, not only after the app comes back.
%hook UIViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    @try {
        UIViewController *vc = (UIViewController *)self;
        if (gTint && vc.isViewLoaded && vc.view.window && vc.view.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark)
            CLDResyncSoon(@"screen");
    } @catch (__unused NSException *e) {}
}
%end

// A theme switch (TikTok's own appearance setting or the system's): the same re-sync.
%hook UIWindow
- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    %orig;
    @try {
        UIWindow *w = (UIWindow *)self;
        if (previous && previous.userInterfaceStyle != w.traitCollection.userInterfaceStyle &&
            UIApplication.sharedApplication.applicationState == UIApplicationStateActive) CLDResyncSoon(@"theme switch");
    } @catch (__unused NSException *e) {}
}
%end


// 0.69: the mod's own named layers («cld.…»: the konata wave, colour swatches, avatar outline)
// carry colours the user picked — a red wave or swatch must stay red.
// 2.1.54 (owner: «почему-то девелопер стал фиолетовым»): the badge gradients (green → sky blue) were not named and fell
// into the cyan band. Any colour set by the mod's own code (the caller's address lies in this library) stays as it is.
static uintptr_t gModLo, gModHi;
static void CLDFindModRange(void) {
    Dl_info d;
    if (!dladdr((const void *)&CLDFindModRange, &d) || !d.dli_fbase) return;
    unsigned long size = 0;
    uint8_t *text = getsegmentdata((const struct mach_header_64 *)d.dli_fbase, "__TEXT", &size);
    if (text && size) { gModLo = (uintptr_t)text; gModHi = (uintptr_t)text + size; }
}
static inline BOOL CLDFromMod(void *ra) {
    uintptr_t a = (uintptr_t)ra & 0x0000000FFFFFFFFFULL;
    return gModHi && a >= gModLo && a < gModHi;
}
static inline BOOL CLDOwnLayer(CALayer *l) { return [l.name hasPrefix:@"cld."]; }

// 0.84 (owner's photo 5: a heart in a chat painted in the accent): shapes drawn inside chats, emoji
// and stickers are artwork — their colours stay. Checked only when the layer already sits in a view.
static BOOL CLDInArtworkContext(UIView *v);
static UIView *CLDHostView(CALayer *l);
static BOOL CLDShapeIsArtwork(CALayer *l) {
    UIView *h = l.superlayer ? CLDHostView(l) : nil;
    return h && CLDInArtworkContext(h);
}
// 2.1.62 (owner's photo: in «Цвет ника» Red showed blue, Light blue showed violet): a colour the mod makes itself (the
// palette, a picked colour) is never moved into the accent's brand bands; only TikTok's own colours are.
%hook UIColor
+ (UIColor *)colorWithRed:(CGFloat)red green:(CGFloat)green blue:(CGFloat)blue alpha:(CGFloat)alpha {
    UIColor *c = %orig;
    return CLDFromMod(__builtin_return_address(0)) ? c : CLDTintColor(c);
}
%end

%hook CAShapeLayer
- (void)setFillColor:(CGColorRef)color {
    %orig(CLDFromMod(__builtin_return_address(0)) || CLDOwnLayer((CALayer *)self) || CLDShapeIsArtwork((CALayer *)self) ? color : CLDTintCG(color));
}
- (void)setStrokeColor:(CGColorRef)color {
    %orig(CLDFromMod(__builtin_return_address(0)) || CLDOwnLayer((CALayer *)self) || CLDShapeIsArtwork((CALayer *)self) ? color : CLDTintCG(color));
}
%end

static id CLDTintAnimValue(id v) {
    if (!v || CFGetTypeID((__bridge CFTypeRef)v) != CGColorGetTypeID()) return v;
    return (__bridge id)CLDTintCG((__bridge CGColorRef)v);
}

static BOOL CLDIsColorKey(NSString *k) {
    return [k isEqualToString:@"fillColor"] || [k isEqualToString:@"strokeColor"] || [k isEqualToString:@"backgroundColor"];
}

// White SURFACES too (owner 0.34: profile and comment panel stayed white): only through a
// layer's background — the panels, the nav bar, the profile header — never text, icons or
// shape fills, where white is content. A barely-there accent tone, like Material's surface.
static CGColorRef CLDTintSurfaceCG(CGColorRef cg) {
    const CLDNeut *n = gNL;
    if (!n->kind || gInTint || !cg) return CLDTintCG(cg);
    // 2.1.85 (owner: «на белой теме в профиле на фон не применяется акцент, как в чёрной»): TikTok's white is often a grey-space
    // colour (UIColor.whiteColor, a resolved systemBackground) — read the same way as in the dark theme (CLDCGRGBA), so the
    // light page takes the accent's pale tone as the dark page takes its deep one. The page is the palest step, plates
    // (CLDMapNeutral) a little deeper: one calm wash, no stripes.
    CGFloat p[4];
    if (CLDCGRGBA(cg, p) && p[0] > 0.985 && p[1] > 0.985 && p[2] > 0.985 && p[3] > 0.3 && !CLDMarked(p[0], p[1], p[2])) {
        if (!gWhiteSurface) {
            gInTint = YES;
            gWhiteSurface = n->kind == 2 ? [UIColor colorWithRed:n->g[0] green:n->g[1] blue:n->g[2] alpha:1]
                                         : [UIColor colorWithHue:gHue1 saturation:0.07 brightness:1.0 alpha:1];
            gInTint = NO;
        }
        if (p[3] > 0.999) return gWhiteSurface.CGColor;   // kept alive by the global
        // 2.1.98: a see-through white (a header over the page) is the ground at the same opacity, as in the reference
        NSNumber *key = @((int)lround(p[3] * 100));
        os_unfair_lock_lock(&gCacheLock);
        if (!gWhiteAlpha) gWhiteAlpha = [NSMutableDictionary dictionary];
        UIColor *w = gWhiteAlpha[key];
        if (!w) { w = [gWhiteSurface colorWithAlphaComponent:key.intValue / 100.0]; gWhiteAlpha[key] = w; }
        os_unfair_lock_unlock(&gCacheLock);
        return w.CGColor;   // kept alive by the dictionary
    }
    return CLDTintCG(cg);
}

// White fades (0.42, owner's photos 2 and 7): the profile header's banner fades into WHITE
// through a gradient layer (an abrupt white band down to y 238 over the tinted page), the
// Activity tab strip fades its edges to white. White stops of a gradient — any alpha — take
// the page's tone, so the fade ends in the colour actually underneath.
static BOOL CLDIsPageChrome(UIView *v);
static BOOL CLDCGRGBA(CGColorRef c, CGFloat out[4]);

// The view a (sub)layer is drawn in.
static UIView *CLDHostView(CALayer *l) {
    for (int i = 0; l && i < 8; i++, l = l.superlayer)
        if ([l.delegate isKindOfClass:UIView.class]) return (UIView *)l.delegate;
    return nil;
}

// 0.59 (owner's profile photo: a black band under the banner on the dark theme): the dark twin of
// the white fades below — black stops of a gradient on a dark TikTok page take the page's deep
// accent tone, same alpha, so the fade ends in the colour actually underneath.
// Inside the profile banner (TTKProfileBackgroundView)?
static BOOL CLDInBanner(UIView *v) {
    static Class banner;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ banner = objc_getClass("_TtC25TikTokProfilePlatformImpl24TTKProfileBackgroundView"); });
    for (int i = 0; v && i < 6; i++, v = v.superview) if (banner && [v isKindOfClass:banner]) return YES;
    return NO;
}

// The dark page itself: the theme's ground, or the accent's deep tone.
static UIColor *CLDDarkPage(const CLDNeut *n, CGFloat alpha) {
    return n->kind == 2 ? [UIColor colorWithRed:n->g[0] green:n->g[1] blue:n->g[2] alpha:alpha]
                        : [UIColor colorWithHue:gHue1 saturation:0.34 brightness:0.11 alpha:alpha];
}
static NSArray *CLDDarkGradientColors(NSArray *colors, CALayer *layer) {
    const CLDNeut *n = gND;
    if (!n->kind || gInTint || ![colors isKindOfClass:NSArray.class] || !layer) return nil;
    BOOL anyBlack = NO;
    for (id c in colors) {
        CGFloat k[4];
        if (CFGetTypeID((__bridge CFTypeRef)c) == CGColorGetTypeID() && CLDCGRGBA((__bridge CGColorRef)c, k) &&
            MAX(k[0], MAX(k[1], k[2])) <= 0.14 && MAX(k[0], MAX(k[1], k[2])) - MIN(k[0], MIN(k[1], k[2])) <= 0.05 && k[3] > 0.01) { anyBlack = YES; break; }
    }
    if (!anyBlack) return nil;
    UIView *v = CLDHostView(layer);
    if (!v || v.traitCollection.userInterfaceStyle != UIUserInterfaceStyleDark || !CLDIsPageChrome(v)) return nil;
    for (UIView *u = v; u; u = u.superview)   // 24.12: a shade over a cover in a grid is not a fade into the page
        if ([u isKindOfClass:UICollectionViewCell.class]) { if (CLDClassHas(u.class, @"UserWork") || CLDClassHas(u.class, @"Aweme")) return nil; break; }
    // 0.69 (owner's profile photo + dump: the banner still ran into a BLACK band before the page):
    // the profile banner's darkening layer (TUXDarkLayerView over the banner picture) is only partly
    // opaque, so even in the page's tone the picture showed through it almost black. There the fade
    // now ends fully in the page colour — the banner melts into the profile, like on the light theme.
    CGFloat boost = 1;
    if (CLDClassHas(v.class, @"DarkLayer") && CLDInBanner(v)) {
        CGFloat maxA = 0;
        for (id c in colors) {
            CGFloat k[4];
            if (CFGetTypeID((__bridge CFTypeRef)c) == CGColorGetTypeID() && CLDCGRGBA((__bridge CGColorRef)c, k)) maxA = MAX(maxA, k[3]);
        }
        if (maxA > 0.02 && maxA < 1) boost = 1 / maxA;
    }
    NSMutableArray *out = [colors mutableCopy];
    gInTint = YES;
    for (NSUInteger i = 0; i < out.count; i++) {
        CGFloat k[4];
        id c = out[i];
        if (CFGetTypeID((__bridge CFTypeRef)c) != CGColorGetTypeID() || !CLDCGRGBA((__bridge CGColorRef)c, k)) continue;
        if (MAX(k[0], MAX(k[1], k[2])) <= 0.14 && MAX(k[0], MAX(k[1], k[2])) - MIN(k[0], MIN(k[1], k[2])) <= 0.05)   // black / #121212
            out[i] = (__bridge id)CLDDarkPage(n, MIN(1, k[3] * boost)).CGColor;
    }
    gInTint = NO;
    return out;
}

static NSArray *CLDTintGradientColors(NSArray *colors) {
    const CLDNeut *n = gNL;
    if (!n->kind || gInTint || ![colors isKindOfClass:NSArray.class]) return colors;
    NSMutableArray *out = nil;
    for (NSUInteger i = 0; i < colors.count; i++) {
        id c = colors[i];
        if (CFGetTypeID((__bridge CFTypeRef)c) != CGColorGetTypeID()) continue;
        CGColorRef cg = (__bridge CGColorRef)c;
        if (CGColorSpaceGetModel(CGColorGetColorSpace(cg)) != kCGColorSpaceModelRGB || CGColorGetNumberOfComponents(cg) < 4) continue;
        const CGFloat *p = CGColorGetComponents(cg);
        if (!(p[0] > 0.985 && p[1] > 0.985 && p[2] > 0.985)) continue;
        if (!out) out = [colors mutableCopy];
        gInTint = YES;
        out[i] = (__bridge id)(n->kind == 2 ? [UIColor colorWithRed:n->g[0] green:n->g[1] blue:n->g[2] alpha:p[3]]
                                            : [UIColor colorWithHue:gHue1 saturation:0.14 brightness:1.0 alpha:p[3]]).CGColor;
        gInTint = NO;
    }
    return out ?: colors;
}

%hook CAGradientLayer
- (void)setColors:(NSArray *)colors {
    if (CLDFromMod(__builtin_return_address(0)) || CLDOwnLayer((CALayer *)self)) { %orig(colors); return; }
    NSArray *dark = nil;
    @try { dark = CLDDarkGradientColors(colors, (CALayer *)self); } @catch (__unused NSException *e) {}
    %orig(dark ?: CLDTintGradientColors(colors));
}
%end

// RGBA of a CGColor in an RGB or grey colour space (UIColor.blackColor is grey: 2 components).
static BOOL CLDCGRGBA(CGColorRef c, CGFloat out[4]) {
    if (!c) return NO;
    CGColorSpaceModel m = CGColorSpaceGetModel(CGColorGetColorSpace(c));
    size_t n = CGColorGetNumberOfComponents(c);
    const CGFloat *p = CGColorGetComponents(c);
    if (m == kCGColorSpaceModelRGB && n >= 4) { out[0] = p[0]; out[1] = p[1]; out[2] = p[2]; out[3] = p[3]; return YES; }
    if (m == kCGColorSpaceModelMonochrome && n >= 2) { out[0] = out[1] = out[2] = p[0]; out[3] = p[1]; return YES; }
    return NO;
}

// TikTok page chrome — inbox, profile, settings, lists — and NOT the feed / video / camera /
// stories / live, whose black is the picture's frame. Decided once per view (in a window).
static const void *kChromeKey = &kChromeKey;
static BOOL CLDIsPageChrome(UIView *v) {
    NSNumber *known = objc_getAssociatedObject(v, kChromeKey);
    if (known) return known.boolValue;
    static NSArray<NSString *> *media;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        media = @[@"Feed", @"Aweme", @"Play", @"Video", @"Live", @"Camera", @"Story", @"Photo", @"Media", @"Preview",
                  @"Record", @"Studio", @"Player", @"Splash", @"Keyboard", @"CLD", @"Konata", @"Effect", @"Album"];
    });
    // 0.59 (owner's inbox photo: the story cells stayed black squares — TTKInboxSkylightStoryCell
    // has «Story» in its name): a TikTok PAGE anywhere up the chain (inbox, profile, notices,
    // settings) makes it chrome whatever the cell is called; otherwise a media name excludes it.
    static NSArray<NSString *> *pages;
    static dispatch_once_t once2;
    dispatch_once(&once2, ^{ pages = @[@"Inbox", @"Skylight", @"Profile", @"Notice", @"Notification", @"Setting", @"IMImpl", @"AWEIM"]; });
    BOOL page = NO, isMedia = NO;
    for (UIView *u = v; u && !page; u = u.superview) {
        Class c = u.class;
        page = CLDClassHasAny(c, pages);
        if (!page && !isMedia) isMedia = CLDClassHasAny(c, media);
    }
    BOOL ok = page || !isMedia;
    if (v.window) objc_setAssociatedObject(v, kChromeKey, @(ok), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return ok;
}

// Dark theme, TikTok page chrome (0.58, owner: «в списке чатов фон акцента не отображается на
// тёмной теме»; «все функции акцента — и на чёрной, только тёмного оттенка»): the light theme's
// white page → pale accent has its dark twin — pure black page → the accent's deep tone, and the
// faint white chips (FFFFFF/0.13: inbox filter pills) → a faint accent. nil = leave it.
static UIColor *CLDDarkChrome(CGColorRef color, id delegate) {
    const CLDNeut *n = gND;
    if (!n->kind || ![delegate isKindOfClass:UIView.class]) return nil;
    CGFloat c[4];
    if (!CLDCGRGBA(color, c)) return nil;
    BOOL black = c[3] > 0.99 && c[0] < 0.04 && c[1] < 0.04 && c[2] < 0.04;
    BOOL faint = c[3] >= 0.05 && c[3] <= 0.30 && c[0] > 0.95 && c[1] > 0.95 && c[2] > 0.95;
    if (!black && !faint) return nil;
    UIView *v = (UIView *)delegate;
    if (v.traitCollection.userInterfaceStyle != UIUserInterfaceStyleDark || !CLDIsPageChrome(v)) return nil;
    gInTint = YES;
    UIColor *out = black ? CLDDarkPage(n, 1)
                         : n->kind == 2 ? [UIColor colorWithRed:n->t[0] green:n->t[1] blue:n->t[2] alpha:c[3]]
                         : [UIColor colorWithHue:gHue1 saturation:MIN(0.6, MAX(0.35, gSat)) brightness:0.95 alpha:MIN(0.32, c[3] * 1.5)];
    gInTint = NO;
    return out;
}

// 2.1.62: UIView's backgroundColor reaches the layer through UIKit, so the caller seen there is UIKit: a view painted by the
// mod is marked for the length of that call.
static __thread BOOL gModPaint;
%hook UIView
- (void)setBackgroundColor:(UIColor *)color {
    if (gReplay || !CLDFromMod(__builtin_return_address(0))) { %orig; return; }
    BOOL was = gModPaint;
    gModPaint = YES;
    %orig;
    gModPaint = was;
}
%end

%hook CALayer
- (void)setBackgroundColor:(CGColorRef)color {
    if (gModPaint || CLDFromMod(__builtin_return_address(0)) || CLDOwnLayer((CALayer *)self)) {
        %orig(color);
        return;
    }
    if (CLDNeutOn() && color) {
        id d = ((CALayer *)self).delegate;
        CGFloat c[4];
        if (CLDCGRGBA(color, c)) {
            // Dark theme chrome: deep accent for black, faint accent for faint white chips.
            UIColor *dark = (c[0] < 0.04 || c[0] > 0.95) ? CLDDarkChrome(color, d) : nil;
            if (dark) {
                CLDPlainKeep((UIView *)d, color, dark);
                CGColorRef use = dark.CGColor;
                %orig(use);
                return;
            }
            // In the dark theme a white page never becomes the PALE accent tone (owner 0.57).
            if (c[3] > 0.999 && c[0] > 0.985 && c[1] > 0.985 && c[2] > 0.985 && [d isKindOfClass:UIView.class] &&
                ((UIView *)d).traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark) {
                %orig(CLDTintCG(color));
                return;
            }
        }
    }
    %orig(CLDTintSurfaceCG(color));
}
// Lottie's Core Animation engine plays colours as keyframe animations.
// 2.1.1 (owner: «сердечко в чате при зажатии становится цвета акцента»): the press animation of a heart in a
// chat is such a keyframe animation — artwork, like the shape fills above, so it keeps its own colours.
- (void)addAnimation:(CAAnimation *)anim forKey:(NSString *)key {
    if (gTint && [anim isKindOfClass:CAPropertyAnimation.class] && CLDIsColorKey(((CAPropertyAnimation *)anim).keyPath) &&
        !CLDOwnLayer((CALayer *)self) && !CLDShapeIsArtwork((CALayer *)self)) {
        @try {
            CAPropertyAnimation *a = [anim copy];
            if ([a isKindOfClass:CAKeyframeAnimation.class]) {
                NSMutableArray *vals = [NSMutableArray array];
                for (id v in ((CAKeyframeAnimation *)a).values) [vals addObject:CLDTintAnimValue(v) ?: v];
                ((CAKeyframeAnimation *)a).values = vals;
            } else if ([a isKindOfClass:CABasicAnimation.class]) {
                CABasicAnimation *ba = (CABasicAnimation *)a;
                ba.fromValue = CLDTintAnimValue(ba.fromValue);
                ba.toValue = CLDTintAnimValue(ba.toValue);
                ba.byValue = CLDTintAnimValue(ba.byValue);
            }
            anim = a;
        } @catch (__unused NSException *e) {}
    }
    %orig(anim, key);
}
%end

// Emoji, reactions and stickers are artwork, not TikTok chrome: a red heart emoji or a
// heart reaction in a chat passed the "small single-colour red icon" test and turned
// accent. An image view that turns out (once on screen) to sit in such a place gets its
// original picture back and is never tinted again. A cell configured off screen is only
// known by its context on -didMoveToWindow, hence the two steps.
static const void *kOrigImgKey = &kOrigImgKey;   // the picture before we made it a template
static const void *kNoTintKey = &kNoTintKey;     // this view shows artwork: leave it alone

static BOOL CLDInArtworkContext(UIView *v) {
    static NSArray<NSString *> *marks;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        marks = @[@"Emoji", @"Emoticon", @"Reaction", @"Sticker", @"AWEIM", @"TTKIM", @"TikTokIMImpl", @"IESIM",
                  @"ChatRoom", @"Message"];
    });
    for (int i = 0; v && i < 14; i++, v = v.superview) if (CLDClassHasAny(v.class, marks)) return YES;
    return NO;
}

%hook UIImageView
- (void)setImage:(UIImage *)image {
    CLDBand band = gTint && gBrand && !objc_getAssociatedObject(self, kNoTintKey) ? CLDIconBand(image) : CLDBandNone;
    UIImage *img = image;
    if (band != CLDBandNone && ((UIView *)self).window && CLDInArtworkContext((UIView *)self)) {
        objc_setAssociatedObject(self, kNoTintKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        band = CLDBandNone;
    }
    objc_setAssociatedObject(self, kOrigImgKey, band != CLDBandNone ? image : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (band != CLDBandNone) {
        ((UIImageView *)self).tintColor = CLDBandColor(band);
        img = [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    }
    %orig(img);
}
- (void)didMoveToWindow {
    %orig;
    UIImage *orig = objc_getAssociatedObject(self, kOrigImgKey);
    if (!orig || !((UIView *)self).window) return;
    // 22.12 (bug report, photo: in the inbox a pin, a muted bell and an arrow where the avatars should be — «вместо фотки
    // кнопка стоп или назад»): the icon kept here was put back even when the view showed another picture by then (a reused
    // cell's avatar, set past this setter). Only our own tinted copy of it is replaced.
    UIImage *now = ((UIImageView *)self).image;
    if (!now || (now != orig && now.CGImage != orig.CGImage)) {
        objc_setAssociatedObject(self, kOrigImgKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    if (!CLDInArtworkContext((UIView *)self)) return;
    objc_setAssociatedObject(self, kNoTintKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(self, kOrigImgKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    ((UIImageView *)self).image = orig;   // back through the hook, now marked: untouched
}
- (void)setTintColor:(UIColor *)color {
    %orig(CLDTextToneAny(color));   // see «text and glyphs» below
}
%end

// Unviewed-story ring: TikTok's cyan→pink gradient becomes accent → neighbour hue.
// A grey accent: a bright white → silver ring (TikTok's watched ring is a dimmer grey).
static id CLDRingColor(id c, CGFloat hue, CGFloat t) {
    UIColor *u = gSat == 0 ? [UIColor colorWithWhite:0.97 - 0.2 * t alpha:1]
                           : [UIColor colorWithHue:hue saturation:MIN(0.85, MAX(0.5, gSat)) brightness:0.95 alpha:1];
    if (c && CFGetTypeID((__bridge CFTypeRef)c) == CGColorGetTypeID()) return (__bridge id)u.CGColor;
    return u;
}

static NSArray *CLDRemapRing(NSArray *colors) {
    // A watched story gets TikTok's grey ring: only a colourful (unwatched) ring is remapped.
    BOOL colourful = [colors isKindOfClass:NSArray.class] && colors.count >= 2;
    for (id c in colourful ? colors : @[]) {
        UIColor *u = CFGetTypeID((__bridge CFTypeRef)c) == CGColorGetTypeID() ? [UIColor colorWithCGColor:(__bridge CGColorRef)c]
                   : [c isKindOfClass:UIColor.class] ? c : nil;
        CGFloat h = 0, s = 0, v = 0, a = 0;
        if (![u getHue:&h saturation:&s brightness:&v alpha:&a] || s < 0.25 || a < 0.05) { colourful = NO; break; }
    }
    if (!gTint || !gBrand || !colourful) return colors;
    NSMutableArray *out = [NSMutableArray arrayWithCapacity:colors.count];
    for (NSUInteger i = 0; i < colors.count; i++) {
        CGFloat t = (CGFloat)i / (colors.count - 1);
        [out addObject:CLDRingColor(colors[i], fmod(gHue1 + t * 40.0 / 360.0, 1.0), t)];
    }
    return out;
}

%hook TTKAvatarRingView
- (void)setBorderColors:(NSArray *)colors forBorderView:(id)view {
    @try { CLDRingNoteOriginal(view, colors); } @catch (__unused NSException *e) {}
    NSArray *use = colors;
    @try { use = CLDRemapRing(colors); } @catch (__unused NSException *e) {}
    %orig(use, view);
    @try { CLDRingNoteColors(view, use); } @catch (__unused NSException *e) {}   // ring in the avatar shape
}
%end

// The feed side bar's ring gets its colours straight from TTKStoryBorderView, not through
// the ring view above.
%hook TTKStoryGradientBorderView
- (void)setColors:(NSArray *)colors {
    @try { CLDRingNoteOriginal((UIView *)self, colors); } @catch (__unused NSException *e) {}
    NSArray *use = colors;
    @try { use = CLDRemapRing(colors); } @catch (__unused NSException *e) {}
    %orig(use);
}
%end

// The profile header (owner 0.35, profile photo): the band under the banner around the name
// stayed near-white (#fdfafe vs the page's tinted #f7efff) — TikTok lays a white blur veil
// (UIVisualEffectView, bg white) over its background view, and a blur is no colour our layer
// hook can change. With «Фон и плашки под акцент» the veil becomes the page's own pale tone.
static const void *kProfileVeilKey = &kProfileVeilKey;
static void CLDHideVeil(UIVisualEffectView *fx) {
    if (fx.effect) fx.effect = nil;
    fx.alpha = 0;
    fx.hidden = YES;
}

// 0.83 (owner's profile photo: «чёрная фигня плавно переходит в баннер, а должна быть цвета
// профиля»): the banner's darkening fade (TUXDarkLayerView, a gradient layer) gets its colours before
// it is on screen, so the dark-theme fix in -setColors: (which needs the window's trait) never saw it
// and it stayed BLACK. Each layout of the banner now gives that fade the page's own colour (the first
// opaque background under the banner), stop by stop with TikTok's alphas — strongest stop fully opaque.
UIColor *CLDBannerPageColor(UIView *banner);   // CLDM3Hook.x: the page colour read from the screen under the banner
static BOOL CLDBannerFadeToPage(UIView *banner) {
    // 2.1.47: the colour the page really shows under the banner (read from the screen) when it is known: the first opaque
    // view above the banner is often a black container, and TikTok's fade went to that black
    UIColor *page = CLDBannerPageColor(banner);
    // 2.1.69 (owner's photo: the name and the counters under a pale wash over a light banner): the colour read from the
    // screen was the banner's own (a pale sky) rather than the page, and TikTok's dim over the header became an opaque
    // pale band. A page colour that does not match the theme (light in the dark, dark in the light) is not the page.
    {
        CGFloat h0 = 0, s0 = 0, v0 = 0, a0 = 1;
        BOOL darkUI = banner.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
        if (page && [page getHue:&h0 saturation:&s0 brightness:&v0 alpha:&a0] && (darkUI ? v0 > 0.42 : v0 < 0.62)) page = nil;
    }
    BOOL seen = page != nil;
    for (UIView *a = banner.superview; a && !page; a = a.superview) {
        UIColor *bg = a.backgroundColor;
        if (bg && CGColorGetAlpha(bg.CGColor) > 0.99) page = [bg resolvedColorWithTraitCollection:a.traitCollection];
    }
    // 0.84 (owner: «так и не пофиксил, что в профиле на чёрной теме градиент к баннеру не под цвет
    // акцента»): the first opaque ancestor is often TikTok's plain black — the page the user SEES is
    // our deep accent surface painted on a sibling. In the dark theme the fade takes that surface
    // tone (the same one big black pages get), and it is put back after TikTok's -updateLayer.
    BOOL dark = banner.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
    if (!seen && dark && gND->kind) {
        CGFloat h0 = 0, s0 = 0, v0 = 0, a0 = 1;
        if (!page || ([page getHue:&h0 saturation:&s0 brightness:&v0 alpha:&a0] && v0 < 0.2 && s0 < 0.3))
            page = CLDDarkSurface([UIColor colorWithRed:0 green:0 blue:0 alpha:1]);
    }
    // 2.1.72 (owner: «после выхода из истории переход становится фулл белым»): whatever was found must match the theme,
    // the fallback too (a white container behind a dark page while the story closes)
    {
        CGFloat h1 = 0, s1 = 0, v1 = 0, a1 = 1;
        BOOL darkUI = banner.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
        if (page && [page getHue:&h1 saturation:&s1 brightness:&v1 alpha:&a1] && (darkUI ? v1 > 0.42 : v1 < 0.62)) page = nil;
    }
    if (!page) return NO;
    CGFloat pr = 0, pg = 0, pb = 0, pa = 1;
    if (![page getRed:&pr green:&pg blue:&pb alpha:&pa]) return NO;
    NSMutableArray<UIView *> *fades = [NSMutableArray array];
    NSMutableArray<UIView *> *lvl = [NSMutableArray arrayWithArray:banner.subviews];
    for (int d = 0; d < 3 && lvl.count; d++) {
        NSMutableArray *nx = [NSMutableArray array];
        for (UIView *x in lvl) { if (CLDClassHas(x.class, @"DarkLayer")) [fades addObject:x]; else [nx addObjectsFromArray:x.subviews]; }
        lvl = nx;
    }
    for (UIView *v in fades) {
        if (!CLDClassHas(v.class, @"DarkLayer") || ![v.layer isKindOfClass:CAGradientLayer.class]) continue;
        CAGradientLayer *g = (CAGradientLayer *)v.layer;
        NSArray *cols = g.colors;
        if (cols.count < 2) continue;
        CGFloat maxA = 0;
        NSMutableArray<NSNumber *> *alphas = [NSMutableArray array];
        for (id c in cols) {
            CGFloat a = CFGetTypeID((__bridge CFTypeRef)c) == CGColorGetTypeID() ? CGColorGetAlpha((__bridge CGColorRef)c) : 0;
            [alphas addObject:@(a)];
            maxA = MAX(maxA, a);
        }
        if (maxA < 0.02) continue;
        NSMutableArray *out = [NSMutableArray array];
        CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
        for (NSNumber *a in alphas) {
            CGFloat comps[4] = { pr, pg, pb, MIN(1, a.doubleValue / maxA) };
            CGColorRef cg = CGColorCreate(sp, comps);
            [out addObject:(__bridge_transfer id)cg];
        }
        CGColorSpaceRelease(sp);
        // Already ours: nothing to do (layout runs often).
        BOOL same = YES;
        for (NSUInteger i = 0; i < out.count && same; i++) same = CGColorEqualToColor((__bridge CGColorRef)cols[i], (__bridge CGColorRef)out[i]);
        if (same) continue;
        gInTint = YES;
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        g.colors = out;
        [CATransaction commit];
        gInTint = NO;
    }
    // 2.1.7 (owner: «так и не пофикшен градиент перехода к баннеру, под цвет акцента»): in 47.8 the banner's fade
    // into the page is not only the dark band. Its dim layer (TTKProfileBackgroundView.dimGradientLayer) and any other
    // gradient drawn over the picture fade into TikTok's own black / white. Every such gradient whose most opaque end is
    // the bottom one (the edge that meets the page) takes the page colour too, its transparency steps kept. Masks
    // (layers with no superlayer) and top bands (most opaque at the top: status bar readability) are left alone.
    NSMutableArray<CALayer *> *todo = [NSMutableArray arrayWithObject:banner.layer];
    NSMutableArray<CAGradientLayer *> *grads = [NSMutableArray array];
    for (NSUInteger i = 0; i < todo.count && i < 200; i++) {
        CALayer *l = todo[i];
        if (l != banner.layer && [l isKindOfClass:CAGradientLayer.class] && l.superlayer) [grads addObject:(CAGradientLayer *)l];
        if (l.sublayers.count && todo.count < 200) [todo addObjectsFromArray:l.sublayers];
    }
    for (CAGradientLayer *g in grads) {
        if ([NSStringFromClass(g.delegate.class) containsString:@"DarkLayer"]) continue;   // done above
        NSArray *cols = g.colors;
        if (cols.count < 2 || fabs(g.endPoint.y - g.startPoint.y) < 0.3) continue;
        NSMutableArray<NSNumber *> *alphas = [NSMutableArray array];
        CGFloat maxA = 0;
        for (id c in cols) {
            CGFloat a = CFGetTypeID((__bridge CFTypeRef)c) == CGColorGetTypeID() ? CGColorGetAlpha((__bridge CGColorRef)c) : 0;
            [alphas addObject:@(a)];
            maxA = MAX(maxA, a);
        }
        if (maxA < 0.02) continue;
        BOOL down = g.endPoint.y > g.startPoint.y;
        CGFloat bottomA = down ? alphas.lastObject.doubleValue : alphas.firstObject.doubleValue;
        CGFloat topA = down ? alphas.firstObject.doubleValue : alphas.lastObject.doubleValue;
        if (bottomA < topA + 0.05 || bottomA < maxA * 0.6) continue;
        NSMutableArray *out = [NSMutableArray array];
        CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
        for (NSNumber *a in alphas) {
            CGFloat comps[4] = { pr, pg, pb, a.doubleValue };
            CGColorRef cg = CGColorCreate(sp, comps);
            [out addObject:(__bridge_transfer id)cg];
        }
        CGColorSpaceRelease(sp);
        BOOL same = YES;
        for (NSUInteger i = 0; i < out.count && same; i++) same = CGColorEqualToColor((__bridge CGColorRef)cols[i], (__bridge CGColorRef)out[i]);
        if (same) continue;
        gInTint = YES;
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        g.colors = out;
        [CATransaction commit];
        gInTint = NO;
        static int logged; if (logged++ < 3) CLDLog(@"banner: page fade recoloured (%lu stops)", (unsigned long)out.count);
    }
    return seen;
}

%hook _TtC25TikTokProfilePlatformImpl24TTKProfileBackgroundView
- (void)layoutSubviews {
    %orig;
    @try {
        // 2.1.72 (owner: «переход к баннеру не берёт цвет фона профиля, пока не свайпнешь вниз»): on the first layouts the page
        // under the banner is not drawn yet, so its colour cannot be read; a few more looks follow by themselves, not only
        // when a scroll lays the banner out again.
        UIView *me = (UIView *)self;
        if (!CLDBannerFadeToPage(me)) {
            static const void *kBannerRetryKey = &kBannerRetryKey;
            NSInteger n = [objc_getAssociatedObject(me, kBannerRetryKey) integerValue];
            if (n < 6) {
                objc_setAssociatedObject(me, kBannerRetryKey, @(n + 1), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                __weak UIView *wme = me;
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [wme setNeedsLayout]; });
            }
        }
    } @catch (__unused NSException *e) {}
    if (!CLDNeutOn()) return;
    @try {
        // 0.42 (owner's photo + dump, still #fbf8ff over a #f1e8fd page): TikTok gives the veil
        // its blur back after our layout pass (the dump showed effect nil, the screen a white
        // haze). The veil is now marked and kept out entirely — see UIVisualEffectView below.
        for (UIView *v in ((UIView *)self).subviews) {
            if (![v isKindOfClass:UIVisualEffectView.class]) continue;
            objc_setAssociatedObject(v, kProfileVeilKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            CLDHideVeil((UIVisualEffectView *)v);
        }
    } @catch (__unused NSException *e) {}
}
%end

// 24.12 (Saved 337150, 337214: some rows of the profile's side menu on a plate, others not): TikTok paints a row in the menu's
// own ground (UIPageGrouped2, white on white: nothing to see) and only some of them. In the accent's tones that ground is a
// shade off the page and showed as a plate. A row wears nothing until it is pressed or TikTok marks it (those are see-through
// or its own colours).
%hook TTKProfileMenuCell
- (void)setBackgroundColor:(UIColor *)color {
    @try {
        UIColor *c = [color resolvedColorWithTraitCollection:((UIView *)self).traitCollection];
        CGFloat h = 0, s = 0, b = 0, a = 0;
        BOOL light = ((UIView *)self).traitCollection.userInterfaceStyle != UIUserInterfaceStyleDark;
        if ([c getHue:&h saturation:&s brightness:&b alpha:&a] && a > 0.97 && s < 0.35 && (light ? b > 0.9 : b < 0.22)) color = UIColor.clearColor;
    } @catch (__unused NSException *e) {}
    %orig(color);
}
%end

%hook _TtC12TUXSwiftBase16TUXDarkLayerView
- (void)updateLayer {
    %orig;
    @try {
        UIView *v = (UIView *)self;
        for (UIView *a = v.superview; a && a.superview != a; a = a.superview) {
            if (CLDClassHas(a.class, @"ProfileBackgroundView")) { CLDBannerFadeToPage(a); break; }
            if (a == v.window) break;
        }
    } @catch (__unused NSException *e) {}
}
%end

%hook UIVisualEffectView
- (void)setEffect:(UIVisualEffect *)effect {
    %orig(CLDNeutOn() && objc_getAssociatedObject(self, kProfileVeilKey) ? nil : effect);
}
- (void)setAlpha:(CGFloat)alpha {
    %orig(CLDNeutOn() && objc_getAssociatedObject(self, kProfileVeilKey) ? 0 : alpha);
}
- (void)setHidden:(BOOL)hidden {
    %orig(CLDNeutOn() && objc_getAssociatedObject(self, kProfileVeilKey) ? YES : hidden);
}
%end

#pragma mark - text and glyphs (feature.accentText)

// Owner 0.38: «the whole interface» in the accent's tones, not only plates. Text and template
// glyphs that are dark or grey (no colour of their own) take the accent's hue: near-black →
// a deep accent (still dark, readable), mid greys → a muted accent at the same brightness.
// White text (video captions) and anything coloured is left alone. Only labels, buttons'
// titles and image-view tints — never backgrounds (the feed's black stays black).
static UIColor *CLDTextTone(UIColor *c) {
    const CLDNeut *n = gNL;
    if (gInTint || ![c isKindOfClass:UIColor.class] || (n->kind != 2 && (!gText || gSat == 0))) return c;
    CGFloat r, g, b, a, h, s, v;
    if (![c getRed:&r green:&g blue:&b alpha:&a] || CLDMarked(r, g, b)) return c;   // pattern colours (our gradients) stay
    uint32_t from = CLDHex24(r, g, b);
    CLDRGBtoHSB(r, g, b, &h, &s, &v);
    if (n->kind == 2) {   // a theme: dark words are its own words; greys may belong to either theme and stay
        if (v > 0.24 || s > 0.42 || a < 0.05) return c;
        CLDThemeStep(n, NO, CLDLum(r, g, b), &r, &g, &b);
        CLDOriginKeep(from, r, g, b);
        return [UIColor colorWithRed:r green:g blue:b alpha:a];
    }
    if (s > 0.12 || a < 0.05) return c;
    gInTint = YES;
    UIColor *out = c;
    if (v <= 0.24) out = [UIColor colorWithHue:gHue1 saturation:MIN(0.6, MAX(0.35, gSat * 0.7)) brightness:MAX(v, 0.17) alpha:a];
    else if (v >= 0.33 && v <= 0.78) out = [UIColor colorWithHue:gHue1 saturation:0.22 brightness:v alpha:a];
    if (out != c && [out getRed:&r green:&g blue:&b alpha:&a]) {
        CLDMarkRGB(&r, &g, &b);
        CLDOriginKeep(from, r, g, b);
        out = [UIColor colorWithRed:r green:g blue:b alpha:a];
    }
    gInTint = NO;
    return out;
}

static UIColor *CLDTextToneAny(UIColor *c) {
    if ((!gText && gNL->kind != 2) || ![c isKindOfClass:UIColor.class]) return c;
    // These setters also run in UIKit's document/share-service host. Preserve
    // system semantic colours instead of introducing provider blocks into XPC
    // or wrapping the same colour again when UIKit updates its traits.
    // TikTok-specific dynamic tokens are still tinted by CLDTintAny above.
    if (CLDClassHas(c.class, @"Dynamic")) return c;
    return CLDTextTone(c);
}

static NSAttributedString *CLDTextToneAttributed(NSAttributedString *s) {
    if ((!gText && gNL->kind != 2) || ![s isKindOfClass:NSAttributedString.class] || !s.length) return s;
    __block NSMutableAttributedString *m = nil;
    [s enumerateAttribute:NSForegroundColorAttributeName inRange:NSMakeRange(0, s.length) options:0
               usingBlock:^(id value, NSRange range, __unused BOOL *stop) {
        if (![value isKindOfClass:UIColor.class]) return;
        UIColor *mapped = CLDTextToneAny(value);
        if (mapped == value) return;
        if (!m) m = [s mutableCopy];
        [m addAttribute:NSForegroundColorAttributeName value:mapped range:range];
    }];
    return m ?: s;
}

// 2.1.55 (owner: «выбираешь цвет ника голубой, ставишь в угол — выбирается розовый»): a pure cyan nickname fell into
// TikTok's cyan band and was repainted. Text coloured by the mod's own code keeps its colour.
%hook UILabel
- (void)setTextColor:(UIColor *)color {
    %orig(CLDFromMod(__builtin_return_address(0)) ? color : CLDTextToneAny(color));
}
- (void)setAttributedText:(NSAttributedString *)text {
    %orig(CLDFromMod(__builtin_return_address(0)) ? text : CLDTextToneAttributed(text));
}
%end

%hook UIButton
- (void)setTitleColor:(UIColor *)color forState:(UIControlState)state {
    %orig(CLDFromMod(__builtin_return_address(0)) ? color : CLDTextToneAny(color), state);
}
%end

