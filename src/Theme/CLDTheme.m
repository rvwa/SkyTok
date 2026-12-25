// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDTheme.h"
#import "CLDHostTheme.h"
#import "CLDMenuFont.h"
#import "CLDDotFont.h"
#import <objc/message.h>
#import "CLDFontHook.h"
#import <os/lock.h>

// Per-accent token table — identical values to the HTML styleguide.
typedef struct {
    uint32_t accentBright, pillBg, pillFg, bg0, surface, surface2;
} CLDAccentTokens;

static uint32_t CLDHexHSB(CGFloat h, CGFloat s, CGFloat b) {
    CGFloat r = 0, g = 0, bl = 0, al = 1;
    [[UIColor colorWithHue:h saturation:MIN(MAX(s, 0), 1) brightness:MIN(MAX(b, 0), 1) alpha:1] getRed:&r green:&g blue:&bl alpha:&al];
    return ((uint32_t)lround(r * 255) << 16) | ((uint32_t)lround(g * 255) << 8) | (uint32_t)lround(bl * 255);
}

// A full token set grown from one colour: same hue everywhere, tones like the presets.
static CLDAccentTokens TokensFromColor(UIColor *c) {
    CGFloat h = 0, s = 0, b = 0, a = 1;
    [c getHue:&h saturation:&s brightness:&b alpha:&a];
    // A grey pick stays grey: forcing a minimum saturation onto its (meaningless) hue
    // turned the top-row greys of the picker purple.
    BOOL grey = s < 0.08;
    if (grey) s = 0;
    // 2.1.16 (owner: «добавь нормальный чёрный цвет акцента, а то серый всегда»): every colour was lifted to at least 60 %
    // brightness, so a black pick came out grey. A black pick is black now (buttons black with white words, pages black).
    if (grey && b < 0.15) return (CLDAccentTokens){ 0x000000, 0x2A2A2A, 0xFFFFFF, 0x000000, 0x0E0E0E, 0x161616 };
    return (CLDAccentTokens){ CLDHexHSB(h, grey ? 0 : MAX(s, 0.25), MAX(b, 0.6)), CLDHexHSB(h, s * 0.32, 0.95), CLDHexHSB(h, MIN(1, s + 0.2), 0.24),
                              CLDHexHSB(h, s * 0.45, 0.07), CLDHexHSB(h, s * 0.38, 0.13), CLDHexHSB(h, s * 0.34, 0.17) };
}

static CLDAccentTokens CustomTokens(void) {
    unsigned hex = 0x6F9FF4;
    id v = [CLDSettings.shared objectForKey:@"accent.custom"];
    if ([v isKindOfClass:NSString.class]) [[NSScanner scannerWithString:v] scanHexInt:&hex];
    return TokensFromColor([CLDTheme colorFromHex:hex]);
}

// 0.84: a LIVE accent (adaptive interface: the colour on screen; mood mode: the chosen vibe) wins
// over the chosen one while it is set. Set from the main thread only.
static UIColor *gLiveAccent;
static CLDAccentTokens gLiveTokens;
void CLDThemeSetLiveAccent(UIColor *c) {
    gLiveAccent = c;
    if (c) gLiveTokens = TokensFromColor(c);
}
UIColor *CLDThemeLiveAccent(void) { return gLiveAccent; }

static CLDAccentTokens ThemeTokens(void);

static CLDAccentTokens TokensFor(CLDAccent a) {
    if (gLiveAccent) return gLiveTokens;
    switch (a) {
        case CLDAccentTheme:  return ThemeTokens();
        case CLDAccentCustom: return CustomTokens();
        case CLDAccentPurple: return (CLDAccentTokens){0xD9C2F0,0xE3D2F3,0x2C1C40,0x110C18,0x1D1626,0x241C2F};
        case CLDAccentBlue:   return (CLDAccentTokens){0xA9D7F0,0xCBE6F6,0x103142,0x09121A,0x13212B,0x182A35};
        case CLDAccentAmber:  return (CLDAccentTokens){0xE8CE9A,0xEBD9AF,0x3A2C12,0x140F07,0x211A0F,0x2A2214};
        // Brand: cloud #6F9FF4 on sky #B6E4FC (from the mod logo), deep navy surfaces.
        case CLDAccentCloud:  return (CLDAccentTokens){0x6F9FF4,0xB6E4FC,0x0F2A4D,0x080E18,0x111B2A,0x172336};
        // 2.1.4: graphite — a near-black grey; light enough to read as an accent on dark pages, no hue.
        case CLDAccentGraphite: return (CLDAccentTokens){0x8B8F96,0xC9CCD1,0x1C1E22,0x0A0A0B,0x151618,0x1D1E21};
        case CLDAccentGreen:
        default:              return (CLDAccentTokens){0xA7E8B0,0xC7E8B6,0x15331C,0x0A140D,0x16241B,0x1C2D22};
    }
}


#pragma mark - Custom Material 3 theme (0.70)

// «Своя тема (M3)» (accent = CLDAccentTheme): a theme file the user imports — docs/custom-theme.md.
// Kept in settings as theme.custom, already normalised to these keys (all "#RRGGBB", outline
// "#RRGGBBAA"): name, primary, primaryContainer, onPrimaryContainer, background, surface,
// surfaceVariant, onSurface, onSurfaceVariant, outline, card, group.
static NSDictionary *CLDThemeDict(void) {
    id v = [CLDSettings.shared objectForKey:@"theme.custom"];
    return [v isKindOfClass:NSDictionary.class] ? v : nil;
}

// "#RGB" / "#RRGGBB" / "#RRGGBBAA" (or without «#») → rgb + alpha. NO for anything else.
static BOOL CLDParseHex(id v, uint32_t *rgb, CGFloat *alpha) {
    if (![v isKindOfClass:NSString.class]) return NO;
    NSString *s = [[(NSString *)v stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet] uppercaseString];
    if ([s hasPrefix:@"#"]) s = [s substringFromIndex:1];
    if ([s hasPrefix:@"0X"]) s = [s substringFromIndex:2];
    NSCharacterSet *bad = [[NSCharacterSet characterSetWithCharactersInString:@"0123456789ABCDEF"] invertedSet];
    if (!s.length || [s rangeOfCharacterFromSet:bad].location != NSNotFound) return NO;
    if (s.length == 3) s = [NSString stringWithFormat:@"%C%C%C%C%C%C", [s characterAtIndex:0], [s characterAtIndex:0],
                            [s characterAtIndex:1], [s characterAtIndex:1], [s characterAtIndex:2], [s characterAtIndex:2]];
    if (s.length != 6 && s.length != 8) return NO;
    unsigned long long x = 0;
    [[NSScanner scannerWithString:s] scanHexLongLong:&x];
    if (s.length == 8) { if (rgb) *rgb = (uint32_t)(x >> 8); if (alpha) *alpha = (x & 0xFF) / 255.0; }
    else { if (rgb) *rgb = (uint32_t)x; if (alpha) *alpha = 1; }
    return YES;
}

static uint32_t CLDThemeRGB(NSString *key, uint32_t fallback) {
    uint32_t c = fallback;
    return CLDParseHex(CLDThemeDict()[key], &c, NULL) ? c : fallback;
}

static CLDAccentTokens ThemeTokens(void) {
    CLDAccentTokens d = TokensFor(CLDAccentCloud);
    return (CLDAccentTokens){ CLDThemeRGB(@"primary", d.accentBright), CLDThemeRGB(@"primaryContainer", d.pillBg),
                              CLDThemeRGB(@"onPrimaryContainer", d.pillFg), CLDThemeRGB(@"background", d.bg0),
                              CLDThemeRGB(@"surface", d.surface), CLDThemeRGB(@"surfaceVariant", d.surface2) };
}

NSString * const CLDDesignDidChangeNotification = @"CLDDesignDidChangeNotification";

static CLDDesign CLDDesignNow(void) {
    NSInteger v = [CLDSettings.shared integerForKey:@"design.style"];
    return v >= 0 && v <= 2 ? (CLDDesign)v : CLDDesignMaterial;
}

// Nothing UI: light or dark, as TikTok / iOS show it now.
static BOOL CLDAppearanceLight(void) {
    if (CLDDesignNow() == CLDDesignMaterial) return CLDHostThemeLight();   // 22.12: Material 3 follows the theme TikTok shows, not the phone's
    UIUserInterfaceStyle st = UIUserInterfaceStyleUnspecified;
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
        if (![sc isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)sc).windows) if (w.isKeyWindow) st = w.traitCollection.userInterfaceStyle;
    }
    if (st == UIUserInterfaceStyleUnspecified) st = UIScreen.mainScreen.traitCollection.userInterfaceStyle;
    return st == UIUserInterfaceStyleLight;
}

// 2.1.94: Material 3's light scheme, made from the accent as the dark one is: near-white surfaces with a breath of it.
static UIColor *CLDLightMix(UIColor *a, CGFloat towardWhite) {
    CGFloat r = 0, g = 0, b = 0, al = 1;
    [a getRed:&r green:&g blue:&b alpha:&al];
    return [UIColor colorWithRed:r + (1 - r) * towardWhite green:g + (1 - g) * towardWhite blue:b + (1 - b) * towardWhite alpha:1];
}

@interface CLDTheme ()
@property (nonatomic, readonly) BOOL m3;   // the Material 3 menu: colours come from the roles
@end
@implementation CLDTheme

+ (instancetype)shared {
    static CLDTheme *t;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ t = [CLDTheme new]; });
    return t;
}

- (CLDMode)mode     { return CLDSettings.shared.mode; }
- (CLDAccent)accent { return CLDSettings.shared.accent; }
// Style (app.style, owner 0.42): 0 Material 3 (default), 1 Liquid Glass — iOS 26 only, where
// UIGlassEffect exists; older systems stay Material 3 whatever the setting says.
- (BOOL)usesBlur    { return CLDDesignNow() == CLDDesignGlass; }
- (CLDDesign)design { return CLDDesignNow(); }
- (NSString *)designName {
    switch (CLDDesignNow()) {
        case CLDDesignGlass: return @"Liquid Glass";
        case CLDDesignNothing: return @"Nothing UI";
        default: return @"Material 3";
    }
}
- (BOOL)nothingLight { return CLDDesignNow() == CLDDesignNothing && CLDAppearanceLight(); }
// 21.12 («Небо 02», photo 8 / PNG 07, 12): Liquid Glass follows the light appearance too — milky glass, dark words
- (BOOL)menuLight { return (CLDDesignNow() == CLDDesignMaterial || CLDDesignNow() == CLDDesignGlass) && !self.themed && CLDAppearanceLight(); }
- (BOOL)glassLight { return CLDDesignNow() == CLDDesignGlass && self.menuLight; }
- (UIColor *)menuAccent {
    if (self.m3) return [self role:CLDRolePrimary];
    UIColor *a = self.accentBright;
    if (self.sky && self.menuLight) return [CLDTheme colorFromHex:0x25589A];
    if (self.menuLight) {
        CGFloat r = 0, g = 0, b = 0, al = 1;
        [a getRed:&r green:&g blue:&b alpha:&al];
        a = [UIColor colorWithRed:r * 0.58 green:g * 0.58 blue:b * 0.58 alpha:1];   // the pastel accent, deep enough for white
    }
    if (CLDDesignNow() == CLDDesignGlass) return [CLDTheme readable:a on:self.bg min:3.0];   // 23.12: a black accent's icons on the black page
    return [CLDTheme readable:a on:self.surface min:3.0];   // a switch, a chip, a link stays visible on its card
}
- (UIColor *)veil:(CGFloat)alpha {
    return self.menuLight || self.nothingLight ? [UIColor colorWithWhite:0 alpha:alpha * 0.8] : [UIColor colorWithWhite:1 alpha:alpha];
}
- (UIColor *)nothingRed { return [CLDTheme colorFromHex:0xD71921]; }
- (UIColor *)controlOn {
    if (CLDDesignNow() == CLDDesignNothing) return self.textPrimary;   // monochrome: ink on paper
    return self.menuAccent;
}
- (UIColor *)controlOnFg {
    if (self.m3) return [self role:CLDRoleOnPrimary];
    UIColor *f = nil;
    if (CLDDesignNow() == CLDDesignNothing) f = self.bg;
    else if (CLDDesignNow() == CLDDesignGlass || self.menuLight) f = UIColor.whiteColor;
    else f = self.bg;
    return [CLDTheme readable:f on:self.controlOn min:4.5];   // the check on a switch, a chip's word
}

+ (BOOL)hasNativeGlass { return NSClassFromString(@"UIGlassEffect") != nil; }

+ (UIVisualEffect *)glassEffectTint:(UIColor *)tint clear:(BOOL)clear interactive:(BOOL)interactive {
    Class g = NSClassFromString(@"UIGlassEffect");
    if (g) {
        UIVisualEffect *e = nil;
        SEL withStyle = NSSelectorFromString(@"effectWithStyle:");
        if ([g respondsToSelector:withStyle]) e = ((UIVisualEffect *(*)(id, SEL, NSInteger))objc_msgSend)(g, withStyle, clear ? 1 : 0);
        if (!e) e = [g new];
        SEL setInteractive = NSSelectorFromString(@"setInteractive:"), setTint = NSSelectorFromString(@"setTintColor:");
        if ([e respondsToSelector:setInteractive]) ((void (*)(id, SEL, BOOL))objc_msgSend)(e, setInteractive, interactive);
        if (tint && [e respondsToSelector:setTint]) ((void (*)(id, SEL, id))objc_msgSend)(e, setTint, tint);
        if (e) return e;
    }
    return [UIBlurEffect effectWithStyle:clear ? UIBlurEffectStyleSystemUltraThinMaterialDark : UIBlurEffectStyleSystemThinMaterialDark];
}

+ (UIImage *)dotMatrixText:(NSString *)text height:(CGFloat)height color:(UIColor *)color {
    if (!text.length || height < 4) return nil;
    // 21.12: the hand-drawn 5 × 7 matrix (Latin and Cyrillic) when it has every letter; the raster below otherwise
    if (CLDDotCovers(text)) return CLDDotText(text, height, color, NO);
    static NSCache<NSString *, UIImage *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; cache.countLimit = 120; });
    CGFloat r = 0, g = 0, b = 0, a = 1;
    [color getRed:&r green:&g blue:&b alpha:&a];
    NSString *key = [NSString stringWithFormat:@"%@|%.1f|%.2f%.2f%.2f%.2f", text, height, r, g, b, a];
    UIImage *hit = [cache objectForKey:key];
    if (hit) return hit;
    // The text at 11 px cap height in a small bitmap; every lit cell becomes one round dot.
    const int rows = 13;
    UIFont *f = [UIFont systemFontOfSize:12.5 weight:UIFontWeightBold];
    NSDictionary *at = @{ NSFontAttributeName: f, NSForegroundColorAttributeName: UIColor.whiteColor, NSKernAttributeName: @1.2 };
    CGSize ts = [text sizeWithAttributes:at];
    int cols = (int)ceil(ts.width) + 2;
    if (cols < 2 || cols > 1200) return nil;
    uint8_t *px = calloc((size_t)cols * rows, 1);
    CGColorSpaceRef sp = CGColorSpaceCreateDeviceGray();
    CGContextRef cx = CGBitmapContextCreate(px, cols, rows, 8, cols, sp, kCGImageAlphaNone);
    CGColorSpaceRelease(sp);
    if (!cx) { free(px); return nil; }
    UIGraphicsPushContext(cx);
    CGContextTranslateCTM(cx, 0, rows);
    CGContextScaleCTM(cx, 1, -1);
    CGContextSetShouldAntialias(cx, YES);
    [text drawAtPoint:CGPointMake(1, (rows - f.lineHeight) / 2.0 + 0.5) withAttributes:at];
    UIGraphicsPopContext();
    CGContextRelease(cx);
    CGFloat cell = height / rows;
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.opaque = NO;
    UIImage *img = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(cols * cell, height) format:fmt] imageWithActions:^(__unused UIGraphicsImageRendererContext *c) {
        [color setFill];
        for (int y = 0; y < rows; y++) for (int x = 0; x < cols; x++) {
            uint8_t v = px[y * cols + x];
            if (v < 110) continue;
            CGFloat d = cell * (v > 200 ? 0.82 : 0.62);
            [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(x * cell + (cell - d) / 2, y * cell + (cell - d) / 2, d, d)] fill];
        }
    }];
    free(px);
    if (img) [cache setObject:img forKey:key];
    return img;
}

+ (NSString *)styled:(NSString *)text {
    if (![text isKindOfClass:NSString.class] || CLDDesignNow() == CLDDesignMaterial) return text;
    NSString *name = CLDTheme.shared.designName;
    for (NSString *m in @[@"Material 3", @"Material You", @"Material", @"M3"])
        text = [text stringByReplacingOccurrencesOfString:m withString:name];
    return text;
}

#pragma mark - Colours

// accent.saturation (0.0…2.0, default 1.0): a slider that scales the chroma of the accent
// colour. 1.0 keeps the preset exactly; below desaturates toward grey, above boosts.
+ (CGFloat)accentSaturation {
    id v = [CLDSettings.shared objectForKey:@"accent.saturation"];
    if (![v respondsToSelector:@selector(doubleValue)]) return 1.0;
    CGFloat f = [v doubleValue];
    return MIN(2.0, MAX(0.0, f));
}

UIColor *CLDAdaptiveColor(void);   // CLDAdaptiveUI.x: the scene's colour while the adaptive interface is on, else nil
static UIColor *CLDAdaptiveColorOrNil(void) { return CLDAdaptiveColor(); }
static double CLDLabF(double t) { return t > 216.0 / 24389.0 ? cbrt(t) : (24389.0 / 27.0 * t + 16) / 116; }
static double CLDLabFInv(double t) { double c = t * t * t; return c > 216.0 / 24389.0 ? c : (116 * t - 16) / (24389.0 / 27.0); }
static double CLDLinear(double v) { return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4); }
static double CLDGamma(double l) { l = MAX(0, MIN(1, l)); return l <= 0.0031308 ? 12.92 * l : 1.055 * pow(l, 1 / 2.4) - 0.055; }
static BOOL CLDLabToRGB(double L, double A, double B, double out[3]) {
    double fy = (L + 16) / 116, fx = fy + A / 500, fz = fy - B / 200;
    double x = 0.95047 * CLDLabFInv(fx), y = CLDLabFInv(fy), z = 1.08883 * CLDLabFInv(fz);
    double r = x * 3.2406 + y * -1.5372 + z * -0.4986, g = x * -0.9689 + y * 1.8758 + z * 0.0415, b = x * 0.0557 + y * -0.2040 + z * 1.0570;
    const double e = 0.002;
    out[0] = round(CLDGamma(r) * 255) / 255; out[1] = round(CLDGamma(g) * 255) / 255; out[2] = round(CLDGamma(b) * 255) / 255;
    return r >= -e && r <= 1 + e && g >= -e && g <= 1 + e && b >= -e && b <= 1 + e;
}
// 25.12: a tone is searched for by trying one chroma after another, and a screen asks for the same dozen of them over and over
// (the tab bar for eight with every look at it): each is worked out once.
typedef struct { CGFloat r, g, b, chroma, turn, tone; } CLDToneAsk;
static UIColor *CLDToneOf(CLDToneAsk q);
+ (UIColor *)m3Tone:(UIColor *)seed chroma:(CGFloat)chroma turn:(CGFloat)turn tone:(CGFloat)tone {
    CGFloat r = 0.5, g = 0.5, b = 0.5, a = 1;
    if (![seed getRed:&r green:&g blue:&b alpha:&a]) { CGFloat w = 0.5; [seed getWhite:&w alpha:&a]; r = g = b = w; }
    CLDToneAsk q = { r, g, b, chroma, turn, tone };
    enum { kSlots = 512 };
    static CLDToneAsk asked[kSlots];
    static UIColor *given[kSlots];
    static os_unfair_lock lock = OS_UNFAIR_LOCK_INIT;
    uint64_t h = 1469598103934665603ull;
    const uint64_t *w = (const uint64_t *)&q;
    for (size_t i = 0; i < sizeof q / 8; i++) h = (h ^ w[i]) * 0x9E3779B97F4A7C15ull, h ^= h >> 32;
    NSUInteger at = h % kSlots;
    os_unfair_lock_lock(&lock);
    UIColor *c = given[at] && !memcmp(&asked[at], &q, sizeof q) ? given[at] : nil;
    os_unfair_lock_unlock(&lock);
    if (c) return c;
    c = CLDToneOf(q);
    os_unfair_lock_lock(&lock);
    UIColor *old = given[at];   // let go outside the lock
    asked[at] = q; given[at] = c;
    os_unfair_lock_unlock(&lock);
    (void)old;
    return c;
}
static UIColor *CLDToneOf(CLDToneAsk q) {
    CGFloat r = q.r, g = q.g, b = q.b, chroma = q.chroma, turn = q.turn, tone = q.tone;
    double lr = CLDLinear(MAX(0, MIN(1, r))), lg = CLDLinear(MAX(0, MIN(1, g))), lb = CLDLinear(MAX(0, MIN(1, b)));
    double x = (lr * 0.4124 + lg * 0.3576 + lb * 0.1805) / 0.95047, y = lr * 0.2126 + lg * 0.7152 + lb * 0.0722, z = (lr * 0.0193 + lg * 0.1192 + lb * 0.9505) / 1.08883;
    double fx = CLDLabF(x), fy = CLDLabF(y), fz = CLDLabF(z);
    double A = 500 * (fx - fy), B = 200 * (fy - fz), own = sqrt(A * A + B * B);
    double hue = atan2(B, A) + turn * M_PI / 180;
    // 23.12 (Saved 336996: a pink «Новый чат» under a black accent): a black, white or grey seed has no hue, its angle of 0 is
    // pink. Its tones stay grey; a faint colour gives as much of its hue as it has.
    double most = own < 1.5 ? 0 : own <= 6 ? own * 1.5 : 9 + (own - 6) * 12;
    double out[3] = {0, 0, 0}, c = MIN(chroma, most);
    while (c > 0 && !CLDLabToRGB(tone, c * cos(hue), c * sin(hue), out)) c -= 1;
    if (c <= 0) CLDLabToRGB(tone, 0, 0, out);
    return [UIColor colorWithRed:out[0] green:out[1] blue:out[2] alpha:1];
}
+ (UIColor *)m3Seed {
    UIColor *ad = CLDAdaptiveColorOrNil();
    return ad ?: CLDTheme.shared.accentBright;
}

static void CLDRGBA(UIColor *c, CGFloat v[4]) {
    v[0] = v[1] = v[2] = 0.5; v[3] = 1;
    if (!c) return;
    if (![c getRed:&v[0] green:&v[1] blue:&v[2] alpha:&v[3]]) { CGFloat w = 0.5; [c getWhite:&w alpha:&v[3]]; v[0] = v[1] = v[2] = w; }
    for (int i = 0; i < 3; i++) v[i] = MAX(0, MIN(1, v[i]));
}
static void CLDLabOf(UIColor *c, double *L, double *A, double *B);
static UIColor *CLDMixRGB(UIColor *a, UIColor *b, CGFloat k) {
    CGFloat p[4], q[4];
    CLDRGBA(a, p); CLDRGBA(b, q);
    return [UIColor colorWithRed:p[0] + (q[0] - p[0]) * k green:p[1] + (q[1] - p[1]) * k blue:p[2] + (q[2] - p[2]) * k alpha:1];
}
static double CLDLuminance(const CGFloat v[4]) { return 0.2126 * CLDLinear(v[0]) + 0.7152 * CLDLinear(v[1]) + 0.0722 * CLDLinear(v[2]); }
// a translucent ground is judged over what usually lies under the mod's screens: the dark page or the light one
static void CLDOpaque(UIColor *c, CGFloat v[4], BOOL lightBelow) {
    CLDRGBA(c, v);
    if (v[3] >= 0.999) return;
    CGFloat under = lightBelow ? 1 : 0.04;
    for (int i = 0; i < 3; i++) v[i] = v[i] * v[3] + under * (1 - v[3]);
    v[3] = 1;
}
+ (CGFloat)contrastOf:(UIColor *)ink on:(UIColor *)ground {
    CGFloat g[4], k[4];
    CLDOpaque(ground, g, CLDAppearanceLight());
    CLDRGBA(ink, k);
    if (k[3] < 0.999) for (int i = 0; i < 3; i++) { k[i] = k[i] * k[3] + g[i] * (1 - k[3]); }
    double a = CLDLuminance(k), b = CLDLuminance(g);
    return (MAX(a, b) + 0.05) / (MIN(a, b) + 0.05);
}
+ (UIColor *)readable:(UIColor *)ink on:(UIColor *)ground min:(CGFloat)ratio {
    if (!ink || !ground) return ink;
    if ([self contrastOf:ink on:ground] >= ratio) return ink;
    CGFloat g[4], k[4];
    CLDOpaque(ground, g, CLDAppearanceLight());
    CLDRGBA(ink, k);
    BOOL groundLight = CLDLuminance(g) > 0.18;
    UIColor *opaque = [UIColor colorWithRed:k[0] green:k[1] blue:k[2] alpha:1];
    // walk the lightness away from the ground, the hue and a little chroma kept (m3Tone lowers chroma to fit sRGB)
    double lr = CLDLinear(k[0]), lg = CLDLinear(k[1]), lb = CLDLinear(k[2]);
    double x = (lr * 0.4124 + lg * 0.3576 + lb * 0.1805) / 0.95047, y = lr * 0.2126 + lg * 0.7152 + lb * 0.0722, z = (lr * 0.0193 + lg * 0.1192 + lb * 0.9505) / 1.08883;
    double fx = CLDLabF(x), fy = CLDLabF(y), fz = CLDLabF(z);
    double L = 116 * fy - 16, A = 500 * (fx - fy), B = 200 * (fy - fz), C = sqrt(A * A + B * B);
    for (double t = L; groundLight ? t >= 0 : t <= 100; t += groundLight ? -2 : 2) {
        UIColor *c = [self m3Tone:opaque chroma:C turn:0 tone:t];
        if ([self contrastOf:c on:ground] >= ratio) return k[3] < 0.999 ? c : c;
    }
    UIColor *black = [UIColor colorWithWhite:0.04 alpha:1], *white = UIColor.whiteColor;
    return [self contrastOf:black on:ground] >= [self contrastOf:white on:ground] ? black : white;
}

+ (NSArray<NSNumber *> *)materialSeeds {
    return @[@0, @0x8DD1B0, @0x6750A4, @0x4285F4, @0x00897B, @0x43A047, @0xFBC02D, @0xFB8C00, @0xE53935, @0xD81B60,
             @0x8E24AA, @0x6D4C41, @0x546E7A];
}
+ (NSArray<UIColor *> *)materialSwatch:(uint32_t)seed dark:(BOOL)dark {
    UIColor *s = [self colorFromHex:seed ?: 0x6F9FF4];   // 0: «Небо»
    return @[[self m3Tone:s chroma:40 turn:0 tone:dark ? 80 : 40], [self m3Tone:s chroma:16 turn:0 tone:dark ? 70 : 80],
             [self m3Tone:s chroma:26 turn:60 tone:dark ? 70 : 60]];
}
+ (NSInteger)materialSeedIndex {
    if (![CLDSettings.shared boolForKey:@"theme.material"]) return -1;
    id v = [CLDSettings.shared objectForKey:@"md3.seed"];
    if (![v isKindOfClass:NSString.class]) return 0;
    unsigned hex = 0;
    if (![[NSScanner scannerWithString:v] scanHexInt:&hex]) return 0;
    NSUInteger i = [[self materialSeeds] indexOfObject:@(hex)];
    return i == NSNotFound ? 0 : (NSInteger)i;
}
static NSString *CLDHex6(UIColor *c) {
    CGFloat r = 0, g = 0, b = 0, a = 1;
    [c getRed:&r green:&g blue:&b alpha:&a];
    return [NSString stringWithFormat:@"%02X%02X%02X", (int)lround(r * 255), (int)lround(g * 255), (int)lround(b * 255)];
}
+ (void)applyMaterialSeed:(NSInteger)index {
    NSArray *seeds = [self materialSeeds];
    if (index < 0 || index >= (NSInteger)seeds.count) return;
    uint32_t seed = [seeds[(NSUInteger)index] unsignedIntValue];
    CLDSettings *s = CLDSettings.shared;
    if ([s boolForKey:@"feature.mood"]) { [s setBool:NO forKey:@"feature.mood"]; CLDThemeSetLiveAccent(nil); }
    [s setBool:YES forKey:@"theme.material"];
    [s setObject:nil forKey:@"theme.preset"];   // a seed is not one of the ready themes
    [s setObject:nil forKey:@"theme.ground"];   // its ground and words are the seed's now (CLDAccentTint.x)
    if (seed) {
        [s setObject:[NSString stringWithFormat:@"%06X", seed] forKey:@"md3.seed"];
        [s setObject:CLDHex6([self m3Tone:[self colorFromHex:seed] chroma:48 turn:0 tone:60]) forKey:@"accent.custom"];
        s.accent = CLDAccentCustom;
    } else {
        [s setObject:nil forKey:@"md3.seed"];
        s.accent = CLDAccentCloud;   // the system source on iOS: SkyTok's own start
    }
    [s flush];
}
+ (void)setMaterialColours:(BOOL)on {
    if (on) { [self applyMaterialSeed:MAX(0, [self materialSeedIndex])]; return; }
    [CLDSettings.shared setBool:NO forKey:@"theme.material"];
    [CLDSettings.shared flush];
}
+ (UIColor *)m3Base {   // the seed picked on the home card, else the accent
    NSInteger i = [self materialSeedIndex];
    return i > 0 ? [self colorFromHex:[[self materialSeeds][(NSUInteger)i] unsignedIntValue]] : [self m3Seed];
}
+ (UIColor *)harmonicTurn:(CGFloat)turn chroma:(CGFloat)chroma darkTone:(CGFloat)tone {
    // 24.12: a middle tone stays as it is on the light page too. The reference lifts it by 6 and keeps its words white, which
    // is under 4.5 : 1; at its own tone the words can stay white (inkOn: chose the dark ones for the lifted one).
    if (CLDAppearanceLight()) { chroma *= 0.85; tone = tone < 38 ? tone + 8 : tone < 60 ? tone : MIN(92, tone + 5); }
    UIColor *base = [self m3Base];
    // 24.12: the turns were found for a green or a warm seed. From a blue one (SkyTok's own) they end in pink, so its pale
    // tiles turn the other way, to ice, and the deep ones stop at indigo.
    double L, A, B;
    CLDLabOf(base, &L, &A, &B);
    double hue = atan2(B, A) * 180 / M_PI;
    if (hue < 0) hue += 360;
    if (hue > 235 && hue < 335) turn = turn > 0 ? -turn : -turn * 0.6;
    return [self m3Tone:base chroma:chroma turn:turn tone:tone];
}
// 24.12: the home's banner. One tone in both themes, low enough for white words (4.5 : 1 and more whatever the hue).
+ (UIColor *)heroGround { return [self m3Tone:[self m3Base] chroma:46 turn:0 tone:48]; }
+ (UIColor *)heroPill { return CLDMixRGB([self colorFromHex:0x0A1018], [self m3Base], 0.15); }
+ (UIColor *)heroPillInk { return CLDMixRGB([self m3Tone:[self m3Base] chroma:40 turn:0 tone:84], UIColor.whiteColor, 0.25); }

// 23.12 (owner: «баннер сверху слишком странные цвета, плашки снизу чёрные, должны быть цветным стеклом»): every coloured glass
// of the menu is one hue — the accent's own; a black or grey accent has none, so its glass takes the brand's sky.
+ (UIColor *)glassTone:(CGFloat)tone chroma:(CGFloat)chroma {
    UIColor *seed = [self m3Seed];
    double L, A, B;
    CLDLabOf(seed, &L, &A, &B);
    if (sqrt(A * A + B * B) < 8) seed = [self colorFromHex:0x6F9FF4];
    return [self m3Tone:seed chroma:chroma turn:0 tone:tone];
}
+ (UIColor *)glassPaint:(CLDGlassPaint)part light:(BOOL)light {
    static const struct { CGFloat tone, chroma; } dark[] = {
        [CLDPaintSkyTop] = { 44, 40 }, [CLDPaintSkyEnd] = { 37, 38 }, [CLDPaintShape] = { 58, 42 }, [CLDPaintCapsule] = { 24, 22 },
        [CLDPaintOn] = { 68, 42 }, [CLDPaintOff] = { 30, 20 }, [CLDPaintLinkDeep] = { 34, 36 }, [CLDPaintLinkMid] = { 46, 40 },
        [CLDPaintLinkPale] = { 78, 30 }, [CLDPaintCard] = { 36, 28 }, [CLDPaintDeep] = { 46, 42 }, [CLDPaintMid] = { 54, 38 },
        [CLDPaintPale] = { 64, 40 }, [CLDPaintButton] = { 76, 38 }, [CLDPaintFloat] = { 44, 42 },
    }, bright[] = {
        [CLDPaintSkyTop] = { 47, 42 }, [CLDPaintSkyEnd] = { 54, 40 }, [CLDPaintShape] = { 72, 34 }, [CLDPaintCapsule] = { 26, 24 },
        [CLDPaintOn] = { 87, 20 }, [CLDPaintOff] = { 91, 9 }, [CLDPaintLinkDeep] = { 29, 38 }, [CLDPaintLinkMid] = { 36, 42 },
        [CLDPaintLinkPale] = { 86, 22 }, [CLDPaintCard] = { 86, 14 }, [CLDPaintDeep] = { 72, 32 }, [CLDPaintMid] = { 77, 28 },
        [CLDPaintPale] = { 82, 24 }, [CLDPaintButton] = { 36, 44 }, [CLDPaintFloat] = { 84, 26 },
    };
    return light ? [self glassTone:bright[part].tone chroma:bright[part].chroma] : [self glassTone:dark[part].tone chroma:dark[part].chroma];
}

+ (UIColor *)adjustSaturation:(UIColor *)c by:(CGFloat)factor {
    if (factor == 1.0 || !c) return c;
    CGFloat h = 0, s = 0, b = 0, a = 1;
    if (![c getHue:&h saturation:&s brightness:&b alpha:&a]) return c;
    return [UIColor colorWithHue:h saturation:MIN(1.0, MAX(0.0, s * factor)) brightness:b alpha:a];
}

// Nothing UI: black / white and greys only (the accent still colours TikTok — «Цвета TikTok под акцент»).
// Liquid Glass: translucent whites over the page; the glass itself is a material (CLDSurfaceView).
- (BOOL)m3 { return CLDDesignNow() == CLDDesignMaterial; }
- (UIColor *)bg {
    if (self.m3) return [self role:CLDRoleSurface];
    if (CLDDesignNow() == CLDDesignNothing) return [CLDTheme colorFromHex:CLDAppearanceLight() ? 0xF2F2F2 : 0x000000];
    // 21.12 (the calibrated Liquid Glass photo): the page #EAF3FA with the brand's sky
    if (self.glassLight) return self.sky ? [CLDTheme colorFromHex:0xEAF3FA] : CLDLightMix(self.accentBright, 0.90);   // the milky page of PNG 07
    if (self.sky && self.menuLight) return [CLDTheme colorFromHex:0xF3F6FB];   // «Небо 02»: light Material 3
    if (self.menuLight) return CLDLightMix(self.accentBright, 0.94);
    return [CLDTheme colorFromHex:TokensFor(self.accent).bg0];
}
- (UIColor *)surface {
    if (self.m3) return [self role:CLDRoleContainer];
    if (CLDDesignNow() == CLDDesignNothing) return [CLDTheme colorFromHex:CLDAppearanceLight() ? 0xFFFFFF : 0x0F0F0F];
    if (CLDDesignNow() == CLDDesignGlass) return [UIColor colorWithWhite:1 alpha:self.glassLight ? 0.50 : 0.07];
    if (self.sky && self.menuLight) return [CLDTheme colorFromHex:0xE6EBF3];
    if (self.menuLight) return CLDLightMix(self.accentBright, 0.985);
    return [CLDTheme colorFromHex:TokensFor(self.accent).surface];
}
- (UIColor *)surface2 {
    if (self.m3) return [self role:CLDRoleContainerHigh];
    if (CLDDesignNow() == CLDDesignNothing) return [CLDTheme colorFromHex:CLDAppearanceLight() ? 0xE8E8E8 : 0x1C1C1C];
    if (CLDDesignNow() == CLDDesignGlass) return [UIColor colorWithWhite:1 alpha:self.glassLight ? 0.36 : 0.11];
    if (self.sky && self.menuLight) return [CLDTheme colorFromHex:0xDCE6F3];
    if (self.menuLight) return CLDLightMix(self.accentBright, 0.86);
    return [CLDTheme colorFromHex:TokensFor(self.accent).surface2];
}
- (UIColor *)accentBright { return [CLDTheme adjustSaturation:[CLDTheme colorFromHex:TokensFor(self.accent).accentBright] by:[CLDTheme accentSaturation]]; }
- (UIColor *)accentPillBg { if (self.m3) return [self role:CLDRolePrimaryContainer]; return [CLDTheme adjustSaturation:[CLDTheme colorFromHex:TokensFor(self.accent).pillBg] by:[CLDTheme accentSaturation]]; }
- (UIColor *)inkOn:(UIColor *)fill {
    CGFloat r = 0, g = 0, b = 0, a = 1;
    if (![fill getRed:&r green:&g blue:&b alpha:&a]) return self.textPrimary;
    // 21.12: chosen by contrast (WCAG), not by a luma threshold — mid-tone fills (#4285F4, #43A047) took the wrong side
    UIColor *dark = [UIColor colorWithRed:0x0A / 255.0 * 0.85 + r * 0.15 green:0x11 / 255.0 * 0.85 + g * 0.15 blue:0x0C / 255.0 * 0.85 + b * 0.15 alpha:1];
    UIColor *light = [UIColor colorWithRed:0.9 + r * 0.1 green:0.9 + g * 0.1 blue:0.9 + b * 0.1 alpha:1];
    CGFloat cd = [CLDTheme contrastOf:dark on:fill], cl = [CLDTheme contrastOf:light on:fill];
    UIColor *ink = cd >= cl ? dark : light;
    return [CLDTheme readable:ink on:fill min:4.5];
}
- (UIColor *)accentPillFg { if (self.m3) return [self role:CLDRoleOnContainer]; return [CLDTheme adjustSaturation:[CLDTheme colorFromHex:TokensFor(self.accent).pillFg] by:[CLDTheme accentSaturation]]; }
- (UIColor *)glow {
    if (CLDDesignNow() == CLDDesignNothing) return UIColor.clearColor;
    if (self.glassLight) return [self.accentBright colorWithAlphaComponent:0.40];
    if (self.menuLight) return [self.accentBright colorWithAlphaComponent:0.16];
    return [[CLDTheme colorFromHex:TokensFor(self.accent).accentBright] colorWithAlphaComponent:CLDDesignNow() == CLDDesignGlass ? 0.45 : 0.20];
}
- (BOOL)themed            { return self.accent == CLDAccentTheme && CLDThemeDict() != nil; }
- (BOOL)sky { return self.accent == CLDAccentCloud && !gLiveAccent && CLDDesignNow() != CLDDesignNothing; }
- (UIColor *)tonal {
    if (self.m3) return [self role:CLDRoleControlFill];
    if (self.sky) return [CLDTheme colorFromHex:self.menuLight ? 0xCDE4FF : 0x1E3A5F];
    return self.menuLight ? CLDLightMix(self.accentBright, 0.80) : [self.accentBright colorWithAlphaComponent:0.22];
}
- (UIColor *)sheetFill {
    if (self.m3) return [self role:CLDRoleSheet];
    if (self.sky) return [CLDTheme colorFromHex:self.menuLight ? 0xE6F1FF : 0x111B2A];
    return self.surface;
}
- (UIColor *)textPrimary {
    if (self.m3) return [self role:CLDRoleOnSurface];
    UIColor *t = [self rawTextPrimary];
    if (CLDDesignNow() == CLDDesignGlass) return [CLDTheme readable:t on:self.bg min:4.5];   // glass: over its own page
    t = [CLDTheme readable:t on:self.surface min:4.5];
    return [CLDTheme readable:t on:self.bg min:4.5];
}
- (UIColor *)textMuted {
    if (self.m3) return [self role:CLDRoleOnSurfaceVariant];
    UIColor *t = [self rawTextMuted];
    if (CLDDesignNow() == CLDDesignGlass) return [CLDTheme readable:t on:self.bg min:4.5];
    t = [CLDTheme readable:t on:self.surface2 min:4.5];
    return [CLDTheme readable:t on:self.surface min:4.5];
}
- (UIColor *)rawTextPrimary {
    if (CLDDesignNow() == CLDDesignNothing) return [CLDTheme colorFromHex:CLDAppearanceLight() ? 0x0A0A0A : 0xF5F5F5];
    if (CLDDesignNow() == CLDDesignGlass) return [CLDTheme colorFromHex:self.glassLight ? (self.sky ? 0x0F2A4D : 0x14213A) : 0xFFFFFF];
    if (self.sky && self.menuLight) return [CLDTheme colorFromHex:0x0F2A4D];
    if (self.menuLight) return [CLDTheme colorFromHex:0x1C1B1F];
    return [CLDTheme colorFromHex:self.themed ? CLDThemeRGB(@"onSurface", 0xECF3EE) : 0xECF3EE];
}
- (UIColor *)rawTextMuted {
    if (CLDDesignNow() == CLDDesignNothing) return [CLDTheme colorFromHex:CLDAppearanceLight() ? 0x6E6E6E : 0x8E8E8E];
    if (CLDDesignNow() == CLDDesignGlass) return self.glassLight ? [CLDTheme colorFromHex:0x47586E] : [UIColor colorWithWhite:1 alpha:0.62];
    if (self.sky && self.menuLight) return [CLDTheme colorFromHex:0x47586E];
    if (self.menuLight) return [CLDTheme colorFromHex:0x5A5B63];
    return [CLDTheme colorFromHex:self.themed ? CLDThemeRGB(@"onSurfaceVariant", 0x9FB2A6) : 0x9FB2A6];
}
// 23.12 (owner: «ликвид глас в меню странно выглядит, лучше с кнопок его убери, в разделах, сделай там SwiftUI стиль»)
- (UIColor *)listFill {
    if (self.glassLight) return UIColor.whiteColor;
    CGFloat r = 0, g = 0, b = 0, a = 1;
    [self.bg getRed:&r green:&g blue:&b alpha:&a];
    const CGFloat k = 0.10;   // the page's colour a step up, as systemGroupedBackground → secondary
    return [UIColor colorWithRed:r + (1 - r) * k green:g + (1 - g) * k blue:b + (1 - b) * k alpha:1];
}
- (UIColor *)listLine { return self.glassLight ? [UIColor colorWithRed:0.235 green:0.235 blue:0.263 alpha:0.22] : [UIColor colorWithWhite:1 alpha:0.13]; }
- (UIColor *)listTint { return [CLDTheme readable:self.menuAccent on:self.listFill min:4.5]; }
- (UIColor *)hairline {
    if (CLDDesignNow() == CLDDesignNothing) return CLDAppearanceLight() ? [UIColor colorWithWhite:0 alpha:0.14] : [UIColor colorWithWhite:1 alpha:0.16];
    if (CLDDesignNow() == CLDDesignGlass) return [UIColor colorWithWhite:1 alpha:self.glassLight ? 0.80 : 0.22];
    uint32_t c = 0xFFFFFF; CGFloat a = 0.07;
    if (self.themed && CLDParseHex(CLDThemeDict()[@"outline"], &c, &a)) return [CLDTheme colorFromHex:c alpha:a];
    if (self.menuLight) return [UIColor colorWithWhite:0 alpha:0.09];
    return [UIColor colorWithWhite:1 alpha:0.07];
}

#pragma mark - Material 3 roles

// 24.12 (owner: colours as the reference has them): the page, its cards and the words are neutral — the card is the page with
// 4.5 % of black (white in the dark), the words TikTok's own ink; only what is chosen, pressed or drawn carries the accent.
// 25.12 (Saved 338630: «ещё более контраст»): in the dark the card stands at tone 14.5 over a page of 5.5, as the reference's
// surfaces do (container 14, a switch's empty track 24), and what lies on a card goes up with it.
static const struct { uint32_t light, dark; } kRoles[CLDRoleCount] = {
    [CLDRoleSurface]            = { 0xF2F3F6, 0x111215 },
    [CLDRoleContainer]          = { 0xE7E8EB, 0x23252A },
    [CLDRoleContainerHigh]      = { 0xD5DAE9, 0x32394B },
    [CLDRolePrimary]            = { 0x25589A, 0xA7C7FF },
    [CLDRoleOnPrimary]          = { 0xFFFFFF, 0x132C50 },
    [CLDRoleOnSurface]          = { 0x161823, 0xFAFBFF },
    [CLDRoleOnSurfaceVariant]   = { 0x565A65, 0xC8CBD4 },
    [CLDRolePrimaryContainer]   = { 0xCDE4FF, 0x203A6A },
    [CLDRoleOnContainer]        = { 0x183F73, 0xD9E8FF },
    [CLDRoleSelection]          = { 0xA5CDFF, 0xA7C7FF },
    [CLDRoleSelectionInk]       = { 0x123564, 0x132C50 },
    [CLDRoleSecondaryText]      = { 0x5B5F6B, 0xB2B5C0 },
    [CLDRoleControlFill]        = { 0xD6E6FB, 0x333D55 },
    [CLDRoleControlHigh]        = { 0xCFDCF0, 0x394052 },
    [CLDRoleOutline]            = { 0x667285, 0x7F8796 },
    [CLDRolePreviewStart]       = { 0xD7EBFF, 0x324E81 },
    [CLDRolePreviewEnd]         = { 0xBDD9FA, 0x202E4C },
    [CLDRoleSheet]              = { 0xF2F3F6, 0x222328 },
    [CLDRoleSlider]             = { 0xB6C9E1, 0x425479 },
    [CLDRoleWave]               = { 0x3564A7, 0x699FF6 },
    [CLDRoleFooterInk]          = { 0x50545F, 0xB6B9C3 },
    [CLDRoleSheetRow]           = { 0xE7E8EB, 0x2E3036 },
};
static void CLDLabOf(UIColor *c, double *L, double *A, double *B) {
    CGFloat v[4];
    CLDRGBA(c, v);
    double lr = CLDLinear(v[0]), lg = CLDLinear(v[1]), lb = CLDLinear(v[2]);
    double fx = CLDLabF((lr * 0.4124 + lg * 0.3576 + lb * 0.1805) / 0.95047), fy = CLDLabF(lr * 0.2126 + lg * 0.7152 + lb * 0.0722),
           fz = CLDLabF((lr * 0.0193 + lg * 0.1192 + lb * 0.9505) / 1.08883);
    *L = 116 * fy - 16; *A = 500 * (fx - fy); *B = 200 * (fy - fz);
}
- (UIColor *)carried:(UIColor *)own {
    // any other accent: the role's tone stays, so do its contrasts; its hue keeps the turn it has from the sky's own blue
    static double skyHue, skyC;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ double L, A, B; CLDLabOf([CLDTheme colorFromHex:0x6F9FF4], &L, &A, &B); skyHue = atan2(B, A); skyC = sqrt(A * A + B * B); });
    UIColor *seed = self.accentBright;
    double L, A, B, sL, sA, sB;
    CLDLabOf(own, &L, &A, &B);
    CLDLabOf(seed, &sL, &sA, &sB);
    double k = MIN(1.2, sqrt(sA * sA + sB * sB) / skyC), c = sqrt(A * A + B * B);
    return [CLDTheme m3Tone:seed chroma:c * k turn:c < 1 ? 0 : (atan2(B, A) - skyHue) * 180 / M_PI tone:L];
}
- (UIColor *)packageLight:(uint32_t)light dark:(uint32_t)dark {
    UIColor *own = [CLDTheme colorFromHex:!self.themed && CLDAppearanceLight() ? light : dark];
    return self.sky && [CLDTheme accentSaturation] == 1.0 ? own : [self carried:own];
}
// 24.12: iOS «Increase Contrast» in Material 3: the quiet words move towards the main ones and the outlines darken, as the
// Material high contrast schemes do. They stay a step apart, so an open screen can be repainted from one set to the other.
static BOOL gStrong, gStrongKnown;
static BOOL CLDStrongNow(void) {
    if (!gStrongKnown) { gStrong = UIAccessibilityDarkerSystemColorsEnabled(); gStrongKnown = YES; }
    return gStrong;
}
BOOL CLDThemeStrongChanged(void) {   // YES once after the switch was turned
    BOOL was = CLDStrongNow();
    gStrong = UIAccessibilityDarkerSystemColorsEnabled();
    return was != gStrong;
}
- (UIColor *)role:(CLDRole)role light:(BOOL)light { return [self role:role light:light strong:CLDStrongNow()]; }
- (UIColor *)role:(CLDRole)role light:(BOOL)light strong:(BOOL)strong {
    UIColor *c = [self plainRole:role light:light];
    if (!strong) return c;
    CGFloat k = 0;
    switch (role) {
        case CLDRoleOnSurfaceVariant: k = 0.75; break;
        case CLDRoleSecondaryText:    k = 0.70; break;
        case CLDRoleFooterInk:        k = 0.65; break;
        case CLDRoleOutline:          k = 0.60; break;
        default: return c;
    }
    CGFloat a[4], b[4];
    CLDRGBA(c, a);
    CLDRGBA([self plainRole:CLDRoleOnSurface light:light], b);
    return [UIColor colorWithRed:a[0] + (b[0] - a[0]) * k green:a[1] + (b[1] - a[1]) * k blue:a[2] + (b[2] - a[2]) * k alpha:1];
}
- (UIColor *)plainRole:(CLDRole)role light:(BOOL)light {
    if (role < 0 || role >= CLDRoleCount) return self.textPrimary;
    UIColor *own = [CLDTheme colorFromHex:light ? kRoles[role].light : kRoles[role].dark];
    if (self.sky && [CLDTheme accentSaturation] == 1.0) return own;
    if (self.themed) switch (role) {   // the file's own words and surfaces
        case CLDRoleSurface:          return [CLDTheme colorFromHex:TokensFor(self.accent).bg0];
        case CLDRoleContainer:        return [CLDTheme colorFromHex:TokensFor(self.accent).surface];
        case CLDRoleSheet:
        case CLDRoleContainerHigh:    return [CLDTheme colorFromHex:TokensFor(self.accent).surface2];
        case CLDRoleSheetRow:         return CLDMixRGB([CLDTheme colorFromHex:TokensFor(self.accent).surface2], [self rawTextPrimary], 0.06);
        case CLDRolePrimaryContainer: return [CLDTheme colorFromHex:TokensFor(self.accent).pillBg];
        case CLDRoleOnContainer:      return [CLDTheme readable:[CLDTheme colorFromHex:TokensFor(self.accent).pillFg] on:[self role:CLDRolePrimaryContainer light:light] min:4.5];
        case CLDRolePrimary:          return [CLDTheme readable:self.accentBright on:[self role:CLDRoleContainer light:light] min:4.5];
        case CLDRoleOnPrimary:        return [self inkOn:[self role:CLDRolePrimary light:light]];
        case CLDRoleOnSurface:        return [CLDTheme readable:[self rawTextPrimary] on:[self role:CLDRoleContainer light:light] min:4.5];
        case CLDRoleOnSurfaceVariant: return [CLDTheme readable:[self rawTextMuted] on:[self role:CLDRoleContainerHigh light:light] min:4.5];
        default: break;
    }
    return [self carried:own];
}
- (UIColor *)role:(CLDRole)role {
    if (self.themed) return [self role:role light:NO];
    BOOL light = CLDAppearanceLight();
    if (role < 0 || role >= CLDRoleCount) return UIColor.labelColor;
    // a derived role costs a search for the chroma that fits the screen: kept until the accent changes
    static NSMutableDictionary<NSNumber *, UIColor *> *kept;
    static uint32_t keptFor;
    CGFloat v[4];
    CLDRGBA(self.accentBright, v);
    uint32_t key = ((uint32_t)lround(v[0] * 255) << 16 | (uint32_t)lround(v[1] * 255) << 8 | (uint32_t)lround(v[2] * 255)) | (self.sky ? 0x01000000u : 0x02000000u) | (CLDStrongNow() ? 0x04000000u : 0);
    @synchronized (CLDTheme.class) {
        if (!kept || keptFor != key) { kept = [NSMutableDictionary dictionary]; keptFor = key; }
        NSNumber *slot = @(role * 2 + (light ? 1 : 0));
        UIColor *c = kept[slot];
        if (!c) kept[slot] = c = [self role:role light:light];
        return c;
    }
}
- (NSDictionary<NSNumber *, UIColor *> *)rolesFromLight:(BOOL)wasLight { return [self rolesFromLight:wasLight strong:CLDStrongNow()]; }
- (NSDictionary<NSNumber *, UIColor *> *)rolesFromLight:(BOOL)wasLight strong:(BOOL)wasStrong {
    NSMutableDictionary *m = [NSMutableDictionary dictionary];
    if (self.themed) return m;   // an imported theme is the same in both
    for (NSInteger r = 0; r < CLDRoleCount; r++) {
        CGFloat v[4];
        CLDRGBA([self role:r light:wasLight strong:wasStrong], v);
        NSNumber *k = @((uint32_t)lround(v[0] * 255) << 16 | (uint32_t)lround(v[1] * 255) << 8 | (uint32_t)lround(v[2] * 255));
        if (!m[k]) m[k] = [self role:r];   // the first role named by a colour wins: surfaces and words come first
    }
    return m;
}

#pragma mark - Metrics

- (CGFloat)cardRadius  {
    if (CLDDesignNow() == CLDDesignNothing) return 18;
    if (CLDDesignNow() == CLDDesignGlass) return 30;
    id v = self.themed ? CLDThemeDict()[@"card"] : nil; return [v respondsToSelector:@selector(doubleValue)] ? [v doubleValue] : 26; }
- (CGFloat)groupRadius {
    if (CLDDesignNow() == CLDDesignNothing) return 12;
    if (CLDDesignNow() == CLDDesignGlass) return 22;
    id v = self.themed ? CLDThemeDict()[@"group"] : nil; return [v respondsToSelector:@selector(doubleValue)] ? [v doubleValue] : 18; }
- (CGFloat)rowHeight   { return 58; }
- (CGFloat)chipSize    { return 40; }

#pragma mark - Type

- (UIFont *)displayFontOfSize:(CGFloat)size weight:(UIFontWeight)weight {
    UIFont *mod = CLDModFont(size, weight);   // the global font wins everywhere in the mod
    if (mod) return mod;
    UIFont *base = [UIFont systemFontOfSize:size weight:weight];
    // Nothing UI: the mono grotesk of its system texts; Liquid Glass: SF Pro, as iOS 26 itself.
    if (CLDDesignNow() == CLDDesignNothing) return [UIFont monospacedSystemFontOfSize:size weight:MIN(weight, UIFontWeightSemibold)];
    if (CLDDesignNow() == CLDDesignGlass) return base;
    UIFontDescriptor *d = [base.fontDescriptor fontDescriptorWithDesign:UIFontDescriptorSystemDesignRounded];
    return d ? [UIFont fontWithDescriptor:d size:size] : base;
}

- (UIFont *)bodyFontOfSize:(CGFloat)size weight:(UIFontWeight)weight {
    return CLDModFont(size, weight) ?: [UIFont systemFontOfSize:size weight:weight];
}

static CGFloat CLDWghtOf(UIFontWeight w) {
    if (w >= UIFontWeightBlack - 0.01) return 860;
    if (w >= UIFontWeightHeavy - 0.01) return 800;
    if (w >= UIFontWeightBold - 0.01) return 720;
    if (w >= UIFontWeightSemibold - 0.01) return 660;
    if (w >= UIFontWeightMedium - 0.01) return 540;
    return w >= UIFontWeightRegular - 0.01 ? 400 : 320;
}
static UIFontWeight CLDWeightFor(CGFloat wght) {
    return wght >= 850 ? UIFontWeightBlack : wght >= 760 ? UIFontWeightHeavy : wght >= 690 ? UIFontWeightBold : wght >= 600 ? UIFontWeightSemibold
         : wght >= 480 ? UIFontWeightMedium : UIFontWeightRegular;
}
- (UIFont *)menuFontOfSize:(CGFloat)size weight:(UIFontWeight)weight {
    return CLDMenuFont(size, CLDWghtOf(weight)) ?: [self bodyFontOfSize:size * CLDMenuTextScale() weight:weight];
}
- (UIFont *)menuTitleOfSize:(CGFloat)size weight:(UIFontWeight)weight {
    return CLDMenuFont(size, CLDWghtOf(weight)) ?: [self displayFontOfSize:size * CLDMenuTextScale() weight:weight];
}
+ (UIFont *)font:(UIFont *)f times:(CGFloat)k {
    CGFloat size = floor(f.pointSize * k * 100) / 100;
    if (lround(f.pointSize * 1000) % 10 == 3) size += 0.003;
    return [f fontWithSize:size] ?: f;
}
- (UIFont *)m3FontOfSize:(CGFloat)size wght:(CGFloat)wght {
    return CLDMenuFont(size, wght) ?: [self bodyFontOfSize:size * CLDMenuTextScale() weight:CLDWeightFor(wght)];
}

#pragma mark - Hex

+ (UIColor *)colorFromHex:(uint32_t)hex { return [self colorFromHex:hex alpha:1]; }
+ (UIColor *)colorFromHex:(uint32_t)hex alpha:(CGFloat)alpha {
    // -init…, not +colorWithRed… (0.69): the accent tint wraps the factory, and the mod's own exact
    // colours (badge gradients, the red nick colour, swatches) must stay what they are.
    return [[UIColor alloc] initWithRed:((hex >> 16) & 0xFF) / 255.0
                                  green:((hex >>  8) & 0xFF) / 255.0
                                   blue:( hex        & 0xFF) / 255.0
                                  alpha:alpha];
}

@end

BOOL CLDThemeTextIsLight(void) {
    CGFloat r = 1, g = 1, b = 1, a = 1;
    if (![CLDTheme.shared.textPrimary getRed:&r green:&g blue:&b alpha:&a]) return YES;
    return r * 0.299 + g * 0.587 + b * 0.114 > 0.5;
}
BOOL CLDThemeLightNow(void) { return CLDAppearanceLight(); }
