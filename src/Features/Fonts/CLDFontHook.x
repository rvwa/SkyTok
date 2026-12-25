// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// Global font — scales text fonts and optionally restyles them (rounded / serif /
// mono via UIFontDescriptorSystemDesign, or a font the user imported).
//
// Gated by feature.globalFont, OFF by default: a global font change is
// invasive and can shift TikTok's own layout, so the user opts in.
// Settings are cached in statics and refreshed on CLDSettingsDidChange,
// so the hot path (every font creation) never touches NSUserDefaults.
//
// TikTok builds most text through its TUX category (UIFont+DanceUI), which ends in
// fontWithName:size: / fontWithDescriptor:size: on the bundled TikTok Sans/Display/Text
// faces — so those are hooked next to the system-font constructors. Every hook takes
// the font UIKit would have returned and adjusts it in one place (CLDAdjust).
// Only text faces are touched; icon fonts (icomoon, iconfont, emoji…) keep their size.
//
// Scaled sizes carry a +0.003 pt marker: a font whose size ends in it is already ours,
// so re-creating it from its own size (the common "bold variant of this font" pattern)
// doesn't scale it twice.
//
// Settings are read ONCE at launch. Flipping fonts mid-session made TikTok hang:
// its cached text layouts and the fonts its views re-apply in layoutSubviews
// disagreed, so views kept invalidating each other. A change asks for a restart
// (Settings → «Перезагрузить»).
//
// Text that never passes a font constructor (comments: pre-measured YYTextLayouts,
// attributed strings built off-thread) is re-fonted where it is consumed:
// YYTextLayout creation and UILabel / UITextView / UITextField setters.
#import <UIKit/UIKit.h>
#import <CoreText/CoreText.h>
#import <os/lock.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDFiles.h"
#import "CLDRes.h"
#import "CLDRebind.h"
#import "CLDSettings.h"
#import "CLDLogger.h"
#import "CLDFontHook.h"
#import "CLDLabelFit.h"

static BOOL    gEnabled = NO;
static CGFloat gScale   = 1.0;
static int     gFamily  = 0;          // 0 system, 1 rounded, 2 serif, 3 mono, 4 imported
static __thread BOOL gReentrant = NO; // our own font calls below must not be adjusted again
// Imported font's PostScript name. Read from any thread, so the string is owned by
// gRegistered (which never drops entries) and this pointer never dangles.
static __unsafe_unretained NSString *gCustomName;
static __unsafe_unretained NSString *gCustomFamily;               // its family (owned by gFamilies)
static NSMutableDictionary<NSString *, NSString *> *gRegistered; // file → PostScript name
static NSMutableDictionary<NSString *, NSString *> *gFamilies;   // file → family name

static BOOL CLDIsScaled(CGFloat size) { return lround(size * 1000.0) % 10 == 3; }
CGFloat CLDFontPlainSize(CGFloat size) {
    return gEnabled && gScale > 0 && gScale != 1.0 && CLDIsScaled(size) ? (size - 0.003) / gScale : size;
}

NSString *CLDEmojiFontNameIfLoaded(void);

BOOL CLDNickFontIs(NSString *fontName);   // CLDNickFont.m
static BOOL CLDIsTextFont(UIFont *f) {
    // Denylist, not allowlist: adjust every face EXCEPT glyph/icon fonts, so text the
    // app renders with a differently-named font (e.g. comments) is covered too.
    // Scaling an icon font would resize the app's own icons, so those are skipped.
    static NSArray<NSString *> *iconMarks;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        // 0.74 (owner's log: «emoji font: blobmoji → EuclidCircularA-Medium … made EuclidCircularA-Medium
        // instead of Blobmoji — not used»): «Blobmoji» has no «emoji» in it, so the global font took it
        // for text and swapped it for the imported face. «moji» covers Blob/Tw/Open/Noto…moji.
        iconMarks = @[@"icon", @"icomoon", @"iconfont", @"emoji", @"moji", @"glyph",
                      @"material", @"awesome", @"symbol", @"webfont"];
    });
    NSString *name = f.fontName.lowercaseString;
    if (!name.length) return NO;
    if ([name hasPrefix:@"skytokmenu"]) return NO;   // 22.12: the Material 3 settings' own face (CLDMenuFont)
    // 23.12: a nick font is the holder's choice; it was swapped for the app-wide face, and that face was then taken for the nick's
    if (CLDNickFontIs(f.fontName) && !(gCustomFamily && [f.familyName isEqualToString:gCustomFamily])) return NO;
    NSString *emoji = CLDEmojiFontNameIfLoaded();
    if (emoji && [f.fontName isEqualToString:emoji]) return NO;   // the chosen emoji font, whatever its name
    for (NSString *m in iconMarks) if ([name containsString:m]) return NO;
    return YES;
}

// 2.1.10 (owner: «тонкий шрифт ника в комментариях»): TikTok's comment faces are variable fonts («TikTok…VF-SemiBold»);
// their weight trait reads as the default instance (regular), so the nickname came out in the regular, thin face of
// the chosen font. The weight is the strongest of: the trait, the font's «wght» axis, the face's name.
static CGFloat CLDWeightOf(UIFont *f) {
    NSDictionary *traits = CFBridgingRelease(CTFontCopyTraits((__bridge CTFontRef)f));
    NSNumber *w = traits[(__bridge NSString *)kCTFontWeightTrait];
    CGFloat weight = w ? w.doubleValue : UIFontWeightRegular;
    NSDictionary *var = CFBridgingRelease(CTFontCopyVariation((__bridge CTFontRef)f));
    for (id k in var) {
        if (![k respondsToSelector:@selector(unsignedIntValue)] || [k unsignedIntValue] != 0x77676874) continue;   // 'wght'
        double v = [var[k] doubleValue];
        CGFloat m = v >= 850 ? UIFontWeightBlack : v >= 750 ? UIFontWeightHeavy : v >= 650 ? UIFontWeightBold
                  : v >= 550 ? UIFontWeightSemibold : v >= 450 ? UIFontWeightMedium : v >= 350 ? UIFontWeightRegular : UIFontWeightLight;
        weight = MAX(weight, m);
    }
    NSString *n = f.fontName.lowercaseString;
    if ([n containsString:@"black"] || [n containsString:@"heavy"]) weight = MAX(weight, UIFontWeightHeavy);
    else if ([n containsString:@"semibold"] || [n containsString:@"demibold"]) weight = MAX(weight, UIFontWeightSemibold);
    else if ([n containsString:@"bold"]) weight = MAX(weight, UIFontWeightBold);
    else if ([n containsString:@"medium"]) weight = MAX(weight, UIFontWeightMedium);
    return weight;
}

// The same variable face at a weight (nil: it has no weight axis).
static UIFont *CLDFaceAtWeight(UIFont *f, CGFloat weight) {
    static NSMutableDictionary<NSString *, id> *axes;   // face → @[min, max], or NSNull; read once
    static os_unfair_lock lock = OS_UNFAIR_LOCK_INIT;
    os_unfair_lock_lock(&lock);
    if (!axes) axes = [NSMutableDictionary dictionary];
    id span = axes[f.fontName];
    os_unfair_lock_unlock(&lock);
    if (!span) {
        span = NSNull.null;
        NSArray *all = CFBridgingRelease(CTFontCopyVariationAxes((__bridge CTFontRef)f));
        for (NSDictionary *a in all) {
            if ([a[(__bridge NSString *)kCTFontVariationAxisIdentifierKey] unsignedIntValue] != 0x77676874) continue;   // 'wght'
            NSNumber *lo = a[(__bridge NSString *)kCTFontVariationAxisMinimumValueKey], *hi = a[(__bridge NSString *)kCTFontVariationAxisMaximumValueKey];
            if (lo && hi && hi.doubleValue > lo.doubleValue + 100) span = @[lo, hi];
        }
        os_unfair_lock_lock(&lock);
        axes[f.fontName] = span;
        os_unfair_lock_unlock(&lock);
    }
    if (![span isKindOfClass:NSArray.class]) return nil;
    double w = weight >= UIFontWeightBlack - 0.01 ? 900 : weight >= UIFontWeightHeavy - 0.01 ? 800 : weight >= UIFontWeightBold - 0.01 ? 700
             : weight >= UIFontWeightSemibold - 0.01 ? 600 : weight >= UIFontWeightMedium - 0.01 ? 500 : weight >= UIFontWeightRegular - 0.01 ? 400 : 300;
    w = MAX([span[0] doubleValue], MIN([span[1] doubleValue], w));
    NSDictionary *attrs = @{ (__bridge NSString *)kCTFontVariationAttribute: @{ @(0x77676874): @(w) } };
    UIFontDescriptor *d = [f.fontDescriptor fontDescriptorByAddingAttributes:attrs];
    return d ? [UIFont fontWithDescriptor:d size:f.pointSize] : nil;
}

static UIFont *CLDRestyle(UIFont *f, CGFloat size) {
    if (gFamily == 0) return f;
    CGFloat weight = CLDWeightOf(f);
    if (gFamily == 4) {
        UIFont *c = gCustomName ? [UIFont fontWithName:gCustomName size:size] : nil;
        // 24.12 (Saved 337125, 337291: one nick bold and small, the next one thin and big): a variable face («Nunito») starts
        // at its lightest weight and was used at that; its own weight axis is set to what was asked for. «Semibold» read back
        // from a system font is a hair under the constant, so names in it came out regular.
        UIFont *vf = c ? CLDFaceAtWeight(c, weight) : nil;
        if (vf) return vf;
        if (c && weight >= UIFontWeightSemibold - 0.01) {
            UIFontDescriptor *bd = [c.fontDescriptor fontDescriptorWithSymbolicTraits:UIFontDescriptorTraitBold];
            UIFont *b = bd ? [UIFont fontWithDescriptor:bd size:size] : nil;
            if ([b.familyName isEqualToString:c.familyName]) c = b;   // a single-face file stays regular
        }
        return c ?: f;
    }
    UIFontDescriptorSystemDesign design = gFamily == 1 ? UIFontDescriptorSystemDesignRounded
                                        : gFamily == 2 ? UIFontDescriptorSystemDesignSerif
                                                       : UIFontDescriptorSystemDesignMonospaced;
    UIFontDescriptor *d = [[UIFont systemFontOfSize:size weight:weight].fontDescriptor fontDescriptorWithDesign:design];
    UIFont *out = d ? [UIFont fontWithDescriptor:d size:size] : nil;
    return out ?: f;
}

// Already in the chosen family (so only the size may still need scaling).
static BOOL CLDIsOurFace(UIFont *f) {
    if (gFamily == 0) return YES;
    if (gFamily == 4) return gCustomFamily && [f.familyName isEqualToString:gCustomFamily];
    return [f.fontName hasPrefix:@"."];   // rounded / serif / mono: system faces
}

// 2.1.85 (owner: «баг с «ещё» даже в мелких комментах, и они до конца даже так невозможно развернуть»): the text of a comment
// keeps TikTok's own size (the family still changes) — TikTok measured its rows and its height at that size, and a bigger
// face spilled past both: «… ещё» under two short lines, and an opened comment cut again. A size the mod already scaled
// goes back to TikTok's.
static __thread BOOL gNoScaleNow;
static UIFont *CLDAdjust(UIFont *f) {
    if (!gEnabled || gReentrant || ![f isKindOfClass:UIFont.class]) return f;
    CGFloat size = f.pointSize;
    if (gNoScaleNow && gScale != 1.0 && CLDIsScaled(size)) {
        CGFloat orig = round((size - 0.003) / gScale * 2.0) / 2.0;
        if (orig > 4) { gReentrant = YES; f = [f fontWithSize:orig] ?: f; gReentrant = NO; size = orig; }
    }
    // A scaled size is ours — but TikTok builds its comment face (TikTok…VF-SemiBold) AT the
    // size of a font we already scaled, so that face still gets the family (not the scale).
    BOOL scaled = CLDIsScaled(size);
    if (size <= 0 || (scaled && CLDIsOurFace(f))) return f;
    // Every font creation and every text set lands here: the result per (face, size) is
    // cached (settings are fixed for the session, so an entry never goes stale).
    static NSCache<NSString *, UIFont *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; cache.countLimit = 512; });
    NSString *key = [NSString stringWithFormat:@"%@|%.3f%@", f.fontName, size, gNoScaleNow ? @"|ns" : @""];
    // A variable face has one name for all its weights: the weight is part of the key, or a regular comment font cached
    // first gave every nickname of that face its thin result.
    if ([f.fontName rangeOfString:@"VF"].location != NSNotFound || [f.fontName.lowercaseString containsString:@"variable"])
        key = [key stringByAppendingFormat:@"|%.2f", CLDWeightOf(f)];
    UIFont *hit = [cache objectForKey:key];
    if (hit) return hit;
    if (!CLDIsTextFont(f)) return f;
    gReentrant = YES;
    if (gScale != 1.0 && !scaled && !gNoScaleNow) {
        size = round(size * gScale * 100.0) / 100.0 + 0.003;
        f = [f fontWithSize:size] ?: f;
    }
    UIFont *out = CLDRestyle(f, size);
    gReentrant = NO;
    if (out) [cache setObject:out forKey:key];
    return out;
}

// A font made exactly as asked, past the app-wide face and its size (the nick fonts).
UIFont *CLDFontAsIs(UIFont *(^make)(void)) {
    BOOL was = gReentrant;
    gReentrant = YES;
    UIFont *f = make();
    gReentrant = was;
    return f;
}

// 0.84: the global font for any face (the typing animation copies letters before a label hook ran).
UIFont *CLDFontAdjusted(UIFont *f) { return CLDAdjust(f); }

UIFont *CLDModFont(CGFloat size, UIFontWeight weight) {
    if (!gEnabled) return nil;
    BOOL was = gReentrant;
    gReentrant = YES;   // build from the plain system font, then adjust exactly once
    UIFont *base = [UIFont systemFontOfSize:size weight:weight];
    gReentrant = was;
    return CLDAdjust(base);
}

// Registers Documents/skytok/fonts/<file> for this process; returns its PostScript name.
static NSString *CLDRegisterCustomFont(NSString *file) {
    if (![file isKindOfClass:NSString.class] || !file.length) return nil;
    if (!gRegistered) gRegistered = [NSMutableDictionary dictionary];
    NSString *name = gRegistered[file];
    if (name) return name;
    NSString *path = [CLDFilesDir(@"fonts").path stringByAppendingPathComponent:file.lastPathComponent];
    NSURL *url = [NSURL fileURLWithPath:path];
    NSArray *descs = CFBridgingRelease(CTFontManagerCreateFontDescriptorsFromURL((__bridge CFURLRef)url));
    if (descs.count)
        name = CFBridgingRelease(CTFontDescriptorCopyAttribute((__bridge CTFontDescriptorRef)descs.firstObject, kCTFontNameAttribute));
    if (!name) { CLDLog(@"Font: can't read %@", file); return nil; }
    // A face without Cyrillic only changes Latin text: iOS draws Russian text with the
    // system fallback font — which looks exactly like "the font doesn't apply" (comments).
    NSCharacterSet *cs = CFBridgingRelease(CTFontDescriptorCopyAttribute((__bridge CTFontDescriptorRef)descs.firstObject,
                                                                         kCTFontCharacterSetAttribute));
    BOOL cyr = [cs isKindOfClass:NSCharacterSet.class] && [cs characterIsMember:0x0430] && [cs characterIsMember:0x044F];
    CLDLog(@"Font: %@ has Cyrillic: %@", name, cyr ? @"yes" : @"NO — Russian text falls back to the system font");
    if ([CLDSettings.shared boolForKey:@"font.customCyrillic"] != cyr) [CLDSettings.shared setBool:cyr forKey:@"font.customCyrillic"];
    CFErrorRef err = NULL;
    if (!CTFontManagerRegisterFontsForURL((__bridge CFURLRef)url, kCTFontManagerScopeProcess, &err)) {
        NSError *e = CFBridgingRelease(err);
        if (e.code != kCTFontManagerErrorAlreadyRegistered) {
            CLDLog(@"Font: register %@ failed: %@", file, e);
            return nil;
        }
    }
    gRegistered[file] = name;
    NSString *fam = CFBridgingRelease(CTFontDescriptorCopyAttribute((__bridge CTFontDescriptorRef)descs.firstObject, kCTFontFamilyNameAttribute));
    if (!gFamilies) gFamilies = [NSMutableDictionary dictionary];
    if ([fam isKindOfClass:NSString.class]) gFamilies[file] = fam;
    CLDLog(@"Font: imported %@ (%@)", name, file);
    return name;
}

// 2.1.16 (owner: «сделай по умолчанию в приложении во всём шрифт Nunito»): Nunito (SIL OFL 1.1, its licence lies next to
// it in the app) ships with the mod. Once per install it becomes the app-wide font, as an imported font would; any
// other font can be chosen afterwards as before.
static void CLDNunitoByDefault(CLDSettings *s) {
    if ([s boolForKey:@"font.nunitoDefault"]) return;
    NSString *src = [CLDResBundle() pathForResource:@"cld_nunito" ofType:@"ttf"];
    if (!src) return;
    [s setBool:YES forKey:@"font.nunitoDefault"];   // first: the setters below call back into this refresh
    NSString *dst = [CLDFilesDir(@"fonts").path stringByAppendingPathComponent:@"Nunito.ttf"];
    NSFileManager *fm = NSFileManager.defaultManager;
    if (![fm fileExistsAtPath:dst]) {
        [fm createDirectoryAtPath:dst.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
        if (![fm copyItemAtPath:src toPath:dst error:nil]) return;
    }
    [s setObject:@"Nunito.ttf" forKey:@"font.custom"];
    [s setInteger:4 forKey:@"font.family"];
    [s setBool:YES forKey:@"feature.globalFont"];
    CLDLog(@"Font: Nunito set as the app-wide font");
}

void CLDFontHookRefresh(void) {
    CLDSettings *s = CLDSettings.shared;
    CLDNunitoByDefault(s);
    NSInteger pct = [s integerForKey:@"font.scalePct"];
    if (pct < 50 || pct > 200) pct = 100;   // clamp to a sane range
    int family = (int)[s integerForKey:@"font.family"];
    if (family < 0 || family > 4) family = 0;
    if (family == 4) {
        gCustomName = CLDRegisterCustomFont([s objectForKey:@"font.custom"]);
        gCustomFamily = gCustomName ? gFamilies[[s objectForKey:@"font.custom"]] : nil;
        if (!gCustomName) family = 0;
    }
    gScale   = pct / 100.0;
    gFamily  = family;
    gEnabled = [s boolForKey:@"feature.globalFont"];
}

// MARK: - TikTok's own UIFont factories (+tux_…, +_tux_…, +tuxui_…, +Ugen_…)
//
// Comments and other TUX text get their fonts from these class methods, some of
// which build variable-font copies through CoreText and never pass the hooked UIKit
// constructors. Every such method that returns an object is wrapped and its result
// goes through CLDAdjust (non-fonts pass through untouched).
//
// One wrapper serves all signatures: on arm64 integer/pointer args travel in x2…x7
// and floating args in d0…d7 independently of their order, so taking 6 integer and
// 8 floating slots and handing them back unchanged forwards any method whose args
// fit in registers. Methods with struct / stack args are not wrapped (checked from
// the type encoding). shortcut: arm64-only register forwarding; on another ABI skip.
// SEL → original IMP. Filled once at load, then only read (from any thread).
#define CLD_TUX_MAX 96
static SEL gTuxSel[CLD_TUX_MAX];
static IMP gTuxImp[CLD_TUX_MAX];
static unsigned gTuxCount = 0;
typedef id (*CLDRegFn)(id, SEL, long, long, long, long, long, long,
                       double, double, double, double, double, double, double, double);

static id CLDTuxWrap(id self, SEL _cmd, long a, long b, long c, long d, long e, long f,
                     double d0, double d1, double d2, double d3, double d4, double d5, double d6, double d7) {
    CLDRegFn orig = NULL;
    for (unsigned i = 0; i < gTuxCount; i++) if (gTuxSel[i] == _cmd) { orig = (CLDRegFn)gTuxImp[i]; break; }
    if (!orig) return nil;
    id r = orig(self, _cmd, a, b, c, d, e, f, d0, d1, d2, d3, d4, d5, d6, d7);
    return CLDAdjust(r);
}

// YES when every argument fits the register forwarding above.
static BOOL CLDRegisterForwardable(Method m) {
    char ret[64] = {0};
    method_getReturnType(m, ret, sizeof ret);
    if (ret[0] != '@') return NO;
    unsigned n = method_getNumberOfArguments(m), ints = 0, fps = 0;
    for (unsigned i = 2; i < n; i++) {
        char t[64] = {0};
        method_getArgumentType(m, i, t, sizeof t);
        const char *p = t;
        while (*p == 'r' || *p == 'n' || *p == 'N' || *p == 'o' || *p == 'O' || *p == 'R' || *p == 'V') p++;   // qualifiers
        switch (*p) {
            case 'd': case 'f': fps++; break;
            case '@': case '#': case ':': case '*': case '^':
            case 'q': case 'Q': case 'l': case 'L': case 'i': case 'I':
            case 's': case 'S': case 'c': case 'C': case 'B': ints++; break;
            default: return NO;   // struct, union, array, block-by-value…
        }
    }
    return ints <= 6 && fps <= 8;
}

static void CLDInstallTuxHooks(void) {
#if defined(__arm64__)
    Class meta = object_getClass(UIFont.class);
    unsigned count = 0;
    Method *list = class_copyMethodList(meta, &count);
    unsigned wrapped = 0;
    for (unsigned i = 0; i < count; i++) {
        NSString *name = NSStringFromSelector(method_getName(list[i]));
        if (!([name hasPrefix:@"tux_"] || [name hasPrefix:@"_tux_"] || [name hasPrefix:@"tuxui_"] || [name hasPrefix:@"Ugen_"])) continue;
        if ([name containsString:@"Attributes"] || [name containsString:@"configurationFrom"]) continue;   // dicts / configs
        if (!CLDRegisterForwardable(list[i]) || gTuxCount >= CLD_TUX_MAX) continue;
        // Record the original BEFORE swapping, so a call racing the install finds it.
        gTuxSel[gTuxCount] = method_getName(list[i]);
        gTuxImp[gTuxCount] = method_getImplementation(list[i]);
        gTuxCount++;
        method_setImplementation(list[i], (IMP)CLDTuxWrap);
        wrapped++;
    }
    free(list);
    CLDLog(@"Font: wrapped %u TikTok font factories", wrapped);
#endif
}

// MARK: - CoreText fonts created by TikTok's own code
//
// Comment text (YYLabel + Swift text measuring) builds CTFonts directly, which no UIFont
// hook sees. The CTFontCreate* calls made FROM TikTok's binaries are re-pointed at the
// wrappers below (CLDRebind: their import slots only, nothing in the shared cache),
// and each result goes through CLDAdjust — UIFont and CTFont are toll-free bridged.
// Installed only when the global font is on at launch (a change applies after a
// relaunch anyway), so the default configuration never touches these pointers.
static CTFontRef (*gCTWithName)(CFStringRef, CGFloat, const CGAffineTransform *);
static CTFontRef (*gCTWithNameOpt)(CFStringRef, CGFloat, const CGAffineTransform *, CTFontOptions);
static CTFontRef (*gCTWithDesc)(CTFontDescriptorRef, CGFloat, const CGAffineTransform *);
static CTFontRef (*gCTWithDescOpt)(CTFontDescriptorRef, CGFloat, const CGAffineTransform *, CTFontOptions);
static CTFontRef (*gCTCopyAttrs)(CTFontRef, CGFloat, const CGAffineTransform *, CTFontDescriptorRef);

UIFont *CLDEmojiApply(UIFont *f);
BOOL CLDEmojiActive(void);

// Takes ownership of `f` (+1) and returns a +1 font. The global font (when on) and the emoji
// font (0.61: when chosen — every CoreText font TikTok makes gets it too).
static CTFontRef CLDAdjustCT(CTFontRef f) {
    if (!f || gReentrant) return f;
    UIFont *in = (__bridge UIFont *)f;
    UIFont *out = gEnabled ? CLDAdjust(in) : in;
    out = CLDEmojiApply(out);
    if (!out || out == in) return f;
    CTFontRef r = (CTFontRef)CFBridgingRetain(out);
    CFRelease(f);
    return r;
}

static CTFontRef cld_CTFontCreateWithName(CFStringRef n, CGFloat s, const CGAffineTransform *m) {
    return CLDAdjustCT(gCTWithName(n, s, m));
}
static CTFontRef cld_CTFontCreateWithNameAndOptions(CFStringRef n, CGFloat s, const CGAffineTransform *m, CTFontOptions o) {
    return CLDAdjustCT(gCTWithNameOpt(n, s, m, o));
}
static CTFontRef cld_CTFontCreateWithFontDescriptor(CTFontDescriptorRef d, CGFloat s, const CGAffineTransform *m) {
    return CLDAdjustCT(gCTWithDesc(d, s, m));
}
static CTFontRef cld_CTFontCreateWithFontDescriptorAndOptions(CTFontDescriptorRef d, CGFloat s, const CGAffineTransform *m, CTFontOptions o) {
    return CLDAdjustCT(gCTWithDescOpt(d, s, m, o));
}
static CTFontRef cld_CTFontCreateCopyWithAttributes(CTFontRef f, CGFloat s, const CGAffineTransform *m, CTFontDescriptorRef a) {
    return CLDAdjustCT(gCTCopyAttrs(f, s, m, a));
}

static void CLDInstallCoreTextRebinds(void) {
    if (!gEnabled && !CLDEmojiActive()) return;
    // Originals come straight from CoreText, so a slot we fail to rewrite still works.
    gCTWithName    = CTFontCreateWithName;
    gCTWithNameOpt = CTFontCreateWithNameAndOptions;
    gCTWithDesc    = CTFontCreateWithFontDescriptor;
    gCTWithDescOpt = CTFontCreateWithFontDescriptorAndOptions;
    gCTCopyAttrs   = CTFontCreateCopyWithAttributes;
    CLDRebinding rb[] = {
        { "CTFontCreateWithName",                    (void *)cld_CTFontCreateWithName,                    NULL },
        { "CTFontCreateWithNameAndOptions",          (void *)cld_CTFontCreateWithNameAndOptions,          NULL },
        { "CTFontCreateWithFontDescriptor",          (void *)cld_CTFontCreateWithFontDescriptor,          NULL },
        { "CTFontCreateWithFontDescriptorAndOptions",(void *)cld_CTFontCreateWithFontDescriptorAndOptions,NULL },
        { "CTFontCreateCopyWithAttributes",          (void *)cld_CTFontCreateCopyWithAttributes,          NULL },
    };
    const char *app = NSBundle.mainBundle.bundlePath.fileSystemRepresentation;
    int n = CLDRebindSymbols(rb, sizeof rb / sizeof rb[0], app, "SkyTok.dylib");
    CLDLog(@"Font: CoreText rebinds in TikTok images: %d", n);
}

void CLDFontHookInit(void) {
    CLDFontHookRefresh();
    CLDInstallTuxHooks();
    CLDInstallCoreTextRebinds();
}

// Same string with every text font run passed through CLDAdjust; the input itself
// when nothing changes (emoji / icon runs keep their font).
static NSAttributedString *CLDRefont(NSAttributedString *s) {
    if (!gEnabled || gReentrant || ![s isKindOfClass:NSAttributedString.class] || !s.length) return s;
    __block NSMutableAttributedString *m = nil;
    [s enumerateAttribute:NSFontAttributeName inRange:NSMakeRange(0, s.length) options:0
               usingBlock:^(id value, NSRange range, __unused BOOL *stop) {
        if (![value isKindOfClass:UIFont.class]) return;
        UIFont *f = CLDAdjust(value);
        if (f == value || ([f.fontName isEqualToString:((UIFont *)value).fontName] && fabs(f.pointSize - ((UIFont *)value).pointSize) < 0.01)) return;
        if (!m) m = [s mutableCopy];
        [m addAttribute:NSFontAttributeName value:f range:range];
    }];
    return m ?: s;
}

%hook UIFont

+ (UIFont *)systemFontOfSize:(CGFloat)fontSize {
    return CLDAdjust(%orig(fontSize));
}

+ (UIFont *)systemFontOfSize:(CGFloat)fontSize weight:(UIFontWeight)weight {
    return CLDAdjust(%orig(fontSize, weight));
}

+ (UIFont *)boldSystemFontOfSize:(CGFloat)fontSize {
    return CLDAdjust(%orig(fontSize));
}

+ (UIFont *)fontWithName:(NSString *)fontName size:(CGFloat)fontSize {
    return CLDAdjust(%orig(fontName, fontSize));
}

+ (UIFont *)fontWithDescriptor:(UIFontDescriptor *)descriptor size:(CGFloat)pointSize {
    return CLDAdjust(%orig(descriptor, pointSize));
}

%end

// 2.1.139 (owner 13.12, Saved 322757: «когда ники жирным выделяются они обрезаются в конце даже если место ещё есть», his
// photo: an unread chat's nick «barmaley_1…» in the inbox): TikTok sizes a one-line label for its own face and turns an
// unread nick bold after the row is laid out; the wider chosen face lost the end to «…». A short bold one-line text now
// shrinks a little (to 80 %) to fit rather than lose its end; a long one is cut as before, and TikTok's own fitting is kept.
static const void *kCLDFitBoldKey = &kCLDFitBoldKey;
static BOOL CLDFontIsBold(UIFont *f) {
    if (!f) return NO;
    if (f.fontDescriptor.symbolicTraits & UIFontDescriptorTraitBold) return YES;
    NSNumber *w = [f.fontDescriptor objectForKey:UIFontDescriptorTraitsAttribute][UIFontWeightTrait];
    if ([w isKindOfClass:NSNumber.class] && w.doubleValue >= UIFontWeightSemibold - 0.01) return YES;
    NSString *n = f.fontName.lowercaseString;
    return [n containsString:@"bold"] || [n containsString:@"black"] || [n containsString:@"heavy"] || [n containsString:@"semi"];
}
// 2.1.147 (owner 15.12, Saved 325741 + two crash logs of 2.1.141: «приложение вылетает при каждом действии вообще,
// пролистывания видео, заход в комментарии»): a TikTok label sets its text anew when its fitting changes; the new text came
// back here through the setAttributedText: hooks before the mark was set, changed the fitting again, and so on until the
// stack ran out (EXC_BAD_ACCESS in the stack guard). The mark is now set first, and a label being fitted is not fitted
// again from inside.
static _Thread_local BOOL gFitting;
static void CLDFitBoldLine(UILabel *l) {
    if (!gEnabled || gFitting || l.numberOfLines != 1) return;
    BOOL ours = objc_getAssociatedObject(l, kCLDFitBoldKey) != nil;
    if (!ours && l.adjustsFontSizeToFitWidth) return;   // TikTok's own
    NSUInteger len = l.text.length;
    BOOL want = len > 0 && len <= 40 && CLDFontIsBold(l.font);
    if (want == ours) return;
    gFitting = YES;
    objc_setAssociatedObject(l, kCLDFitBoldKey, want ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CLDLabelFit(l, want, want ? 0.8 : 0);   // 22.12: never through TUXLabel's own setter, it wipes the text (CLDLabelFit.h)
    gFitting = NO;
}
// 22.12 (owner, Saved 335604 / 336027: the 2x capsule «Потяните вниз для фиксации скорости 2x» came out thin and without its
// text; his log: the label had its text and width but no height). TikTok 48 makes that label two-line and measures it with
// its own balanced-width function (MusicallyCore 0x21cb74f8), which answers −1 for a label with adjustsFontSizeToFitWidth —
// and the fitting above, put on while the label still had one line, stayed. It goes as soon as a label may wrap.
static void CLDUnfitBoldLine(UILabel *l) {
    if (gFitting || !objc_getAssociatedObject(l, kCLDFitBoldKey)) return;
    gFitting = YES;
    objc_setAssociatedObject(l, kCLDFitBoldKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CLDLabelFit(l, NO, 0);
    gFitting = NO;
}

%hook UILabel
- (void)setFont:(UIFont *)font {
    %orig(CLDAdjust(font));
    CLDFitBoldLine(self);
}
- (void)setNumberOfLines:(NSInteger)lines {
    if (lines != 1) CLDUnfitBoldLine(self);
    %orig;
    if (lines == 1) CLDFitBoldLine(self);
}
- (void)setText:(NSString *)text {
    %orig;
    CLDFitBoldLine(self);
}
- (void)setAttributedText:(NSAttributedString *)text {
    %orig(CLDRefont(text));
    CLDFitBoldLine(self);
}
%end

// 25.12 (Saved 338252: «текст в меню печати не применяется»): a field was given the chosen face only through -setFont:. TikTok
// gives it as the attributes of the text to come and as ready attributed text, too, and what was typed then stood in
// TikTok's face.
BOOL CLDInVideoEditor(UIView *v);   // CLDTypingAnim.m: words on a video keep the face picked there
static NSDictionary *CLDTypedFace(UIView *field, NSDictionary *attrs) {
    UIFont *f = [attrs isKindOfClass:NSDictionary.class] ? attrs[NSFontAttributeName] : nil;
    if (!gEnabled || ![f isKindOfClass:UIFont.class] || CLDInVideoEditor(field)) return attrs;
    UIFont *ours = CLDAdjust(f);
    if (ours == f) return attrs;
    NSMutableDictionary *m = [attrs mutableCopy];
    m[NSFontAttributeName] = ours;
    return m;
}
%hook UITextView
- (void)setFont:(UIFont *)font {
    %orig(CLDAdjust(font));
}
- (void)setAttributedText:(NSAttributedString *)text {
    %orig(gEnabled && !CLDInVideoEditor((UIView *)self) ? CLDRefont(text) : text);
}
- (void)setTypingAttributes:(NSDictionary *)attrs {
    %orig(CLDTypedFace((UIView *)self, attrs));
}
%end

%hook UITextField
- (void)setFont:(UIFont *)font {
    %orig(CLDAdjust(font));
}
- (void)setAttributedText:(NSAttributedString *)text {
    %orig(gEnabled && !CLDInVideoEditor((UIView *)self) ? CLDRefont(text) : text);
}
- (void)setDefaultTextAttributes:(NSDictionary *)attrs {
    %orig(CLDTypedFace((UIView *)self, attrs));
}
%end

// Comments and other rich text: layouts are built (often off the main thread) from an
// attributed string and handed to YYLabel ready-made, so the string is re-fonted here,
// BEFORE measuring — heights stay consistent with what gets drawn.
// 2.1.61 (owner: «многие комментарии не раскрыты, и нужно нажать «ещё», хотя они короткие, а при нажатии оно ещё сильнее
// сокращается»): TikTok sizes a comment for its own face and gives its layout a row limit; a wider or bigger chosen font
// (SF Expanded Black at 120 %) needs more rows for the same words, so a short comment hit the limit and got «ещё», and
// an opened one was taller than the cell TikTok had measured and was cut. A re-fonted layout that comes out worse than
// TikTok's (more rows, cut where TikTok's is not, taller) is made again with the chosen face a little smaller, step by
// step; if even the smallest step does not fit, the comment keeps TikTok's face.
static NSAttributedString *CLDShrinkFonts(NSAttributedString *s, CGFloat k) {
    NSMutableAttributedString *m = [s mutableCopy];
    BOOL was = gReentrant;
    gReentrant = YES;   // fontWithSize: must not be adjusted (and scaled) again
    [s enumerateAttribute:NSFontAttributeName inRange:NSMakeRange(0, s.length) options:0 usingBlock:^(id v, NSRange r, __unused BOOL *stop) {
        if (![v isKindOfClass:UIFont.class]) return;
        CGFloat size = round(((UIFont *)v).pointSize * k * 100.0) / 100.0 + 0.003;   // .003: «already ours»
        UIFont *f = [(UIFont *)v fontWithSize:size];
        if (f) [m addAttribute:NSFontAttributeName value:f range:r];
    }];
    gReentrant = was;
    return m;
}
static BOOL CLDLayoutWorse(id fresh, id orig) {
    if (!fresh || !orig) return NO;
    @try {
        NSUInteger rf = [[fresh valueForKey:@"rowCount"] unsignedIntegerValue], ro = [[orig valueForKey:@"rowCount"] unsignedIntegerValue];
        BOOL tf = [fresh valueForKey:@"truncatedLine"] != nil, to = [orig valueForKey:@"truncatedLine"] != nil;
        CGFloat hf = [[fresh valueForKey:@"textBoundingSize"] CGSizeValue].height, ho = [[orig valueForKey:@"textBoundingSize"] CGSizeValue].height;
        if (tf && !to) return YES;
        if (rf > ro) return YES;
        if (!to && hf > ho + 2) return YES;
    } @catch (__unused NSException *e) {}
    return NO;
}
// 2.1.99 (owner: «текст в комментариях слишком маленький»): the steps went down to 70 %; now at most 10 % smaller, and a
// text that still does not fit keeps TikTok's face at its own size
// 24.12 (Saved 337804: «шрифт не везде применяется теперь»): since the face is drawn at its real weight (2.1.195) its words are
// 4 % wider, and more comments failed both steps and fell back to TikTok's face. A line of Nunito at 86 % is no taller than
// TikTok's and its words no wider, so the third step fits every one of them (480 real texts, three widths: 2 % left before, 0 now).
static const CGFloat kCLDShrinkSteps[] = { 0.95, 0.9, 0.86 };
// 2.1.98 (owner: «не пофикшено, что комментарии обрезаются иногда, их даже не раскрыть, они обрезаны «…»»): a comment whose
// text TikTok already built in the mod's face (its fonts were re-fonted at creation) skipped every check above, yet
// TikTok sized its box in its own face's lines; the mod's taller lines lost the last one to «…» with no «ещё» to open it.
// Such a layout, when cut, is compared with the same text in the system face (TikTok's measure): worse → smaller steps of
// the mod's face, and TikTok's face when none fits. Built with gReentrant set, so the inner calls leave the text as it is.
static NSAttributedString *CLDTikTokFace(NSAttributedString *s) {
    __block NSMutableAttributedString *m = nil;
    BOOL was = gReentrant;
    gReentrant = YES;
    [s enumerateAttribute:NSFontAttributeName inRange:NSMakeRange(0, s.length) options:0 usingBlock:^(id v, NSRange r, __unused BOOL *stop) {
        if (![v isKindOfClass:UIFont.class] || !CLDIsOurFace(v)) return;
        UIFont *f = [UIFont systemFontOfSize:((UIFont *)v).pointSize weight:CLDWeightOf(v)];
        if (!f) return;
        if (!m) m = [s mutableCopy];
        [m addAttribute:NSFontAttributeName value:f range:r];
    }];
    gReentrant = was;
    return m ?: s;
}

// 2.1.127 (owner 10.12: «ВАЖНЫЙ БАГ: даже в ЛС всё сокращается «…»», «не пофикшены обрезанные сообщения в комментариях — один
// из главных багов»; his DM dump: a 120 pt box measured for «🔥 тест огонька» in TikTok's face, drawn in Nunito at 120 % with
// Twemoji): whatever path the box was measured on, a layout that comes out cut is made again a step smaller (to 75 %), and
// the first that fits is drawn — a short text a little smaller rather than «…». A long text TikTok folds on purpose («ещё»)
// does not fit even at 75 % and stays as it was.
static __thread BOOL gFitting;
static const CGFloat kCLDFitSteps[] = { 0.92, 0.85, 0.8, 0.75 };
// 2.1.141 (owner 15.12: «мод почему то на каждой секунде крашится или зависает»; his crash 324952: killed by the watchdog,
// the main thread 10 s in TikTok's layout of a chat while the keyboard came up; his hangs on 2.1.140: the inbox at 3–11
// frames a second): every text cut with «…» — each inbox preview, each long message — was built again 2 to 10 times on
// every layout (TikTok's face to compare, smaller steps of ours, then the fit steps), and a chat lays its rows out many times
// while the keyboard moves. What was decided for a text in a box is now remembered (the same text, box, rows and size), and a
// text far too long for its box (less than 55 % of it shown) is not tried smaller at all.
static NSCache *CLDFitMemo(void) {
    static NSCache *c;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ c = [NSCache new]; c.countLimit = 800; });
    return c;
}
static NSString *CLDFitKey(id container, NSAttributedString *text, char tag) {
    if (!container || ![text isKindOfClass:NSAttributedString.class] || !text.length || text.length > 400) return nil;
    CGSize s = CGSizeZero;
    NSUInteger rows = 0;
    @try {
        s = [[container valueForKey:@"size"] CGSizeValue];
        rows = [[container valueForKey:@"maximumNumberOfRows"] unsignedIntegerValue];
    } @catch (__unused NSException *e) { return nil; }
    UIFont *f = [text attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL];
    return [NSString stringWithFormat:@"%c%.1f|%.1f|%lu|%.2f|%@|%@", tag, s.width, s.height, (unsigned long)rows,
            [f isKindOfClass:UIFont.class] ? f.pointSize : 0, [f isKindOfClass:UIFont.class] ? f.fontName : @"", text.string];
}
static BOOL CLDFarTooLong(id layout, NSAttributedString *text) {
    @try {
        NSValue *vis = [layout valueForKey:@"visibleRange"];
        // 24.12 (Saved 337806: «даже смайлики обрезаются с …»): two big emoji of which one is shown are «50 %», yet they fit at 85 %
        if (![vis isKindOfClass:NSValue.class] || text.length <= 24) return NO;
        return (double)vis.rangeValue.length / text.length < 0.55;
    } @catch (__unused NSException *e) {}
    return NO;
}
// 2.1.130 (owner, Saved 320338: «описание тоже мелкое очень»): a fitted layout remembers the one TikTok made, so a
// surface that folds on purpose (the caption under a video, CLDDescInfo.x) can put TikTok's own size back.
static const void *kCLDFitOrigKey = &kCLDFitOrigKey;
id CLDFitOriginal(id layout) { return layout ? objc_getAssociatedObject(layout, kCLDFitOrigKey) : nil; }
static id CLDFitCut(id layout, id container, NSRange range) {
    if (!gEnabled || !layout || !container) return layout;
    @try {
        if (![layout valueForKey:@"truncatedLine"]) return layout;
        // a fold TikTok makes on purpose carries its own token («…ещё», «more»): left as it is
        id tok = [container respondsToSelector:NSSelectorFromString(@"truncationToken")] ? [container valueForKey:@"truncationToken"] : nil;
        if ([tok isKindOfClass:NSAttributedString.class] && ((NSAttributedString *)tok).length > 1) return layout;
        NSAttributedString *text = [layout valueForKey:@"text"];
        if (![text isKindOfClass:NSAttributedString.class] || !text.length || text.length > 400) return layout;
        NSRange r = NSMaxRange(range) <= text.length ? range : NSMakeRange(0, text.length);
        SEL make = NSSelectorFromString(@"layoutWithContainer:text:range:");
        Class yy = [layout class];
        if (![yy respondsToSelector:make]) return layout;
        if (CLDFarTooLong(layout, text)) return layout;
        NSString *mk = CLDFitKey(container, text, 'f');
        NSNumber *known = mk ? [CLDFitMemo() objectForKey:mk] : nil;
        if (known && known.integerValue < 0) return layout;
        size_t n = sizeof kCLDFitSteps / sizeof *kCLDFitSteps;
        for (size_t i = known ? (size_t)known.integerValue : 0; i < n; i++) {
            NSAttributedString *small = CLDShrinkFonts(text, kCLDFitSteps[i]);
            BOOL was = gReentrant;
            gReentrant = YES;
            id f = ((id (*)(id, SEL, id, id, NSRange))objc_msgSend)(yy, make, container, small, r);
            gReentrant = was;
            if (f && ![f valueForKey:@"truncatedLine"]) {
                if (mk) [CLDFitMemo() setObject:@(i) forKey:mk];
                objc_setAssociatedObject(f, kCLDFitOrigKey, layout, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                static int told;
                if (told++ < 6) CLDLog(@"Font: «…» avoided — the text drawn at %.0f%% to fit the box TikTok measured", kCLDFitSteps[i] * 100);
                return f;
            }
            if (known) break;   // the remembered step no longer fits: decide again next time
        }
        if (mk) { if (known) [CLDFitMemo() removeObjectForKey:mk]; else [CLDFitMemo() setObject:@(-1) forKey:mk]; }
    } @catch (__unused NSException *e) {}
    return layout;
}

%hook YYTextLayout
+ (id)layoutWithContainer:(id)container text:(NSAttributedString *)text range:(NSRange)range {
    if (gReentrant) return %orig;
    if (!gFitting) {
        gFitting = YES;
        id made = nil;
        @try { made = ((id (*)(id, SEL, id, id, NSRange))objc_msgSend)(self, @selector(layoutWithContainer:text:range:), container, text, range); } @catch (__unused NSException *e) {}
        gFitting = NO;
        if (!made) return %orig;
        return CLDFitCut(made, container, range);
    }
    gNoScaleNow = YES;
    NSAttributedString *re = CLDRefont(text);
    gNoScaleNow = NO;
    if (re == text) {
        id plain = %orig;
        @try {
            if (!gEnabled || ![text isKindOfClass:NSAttributedString.class] || ![plain valueForKey:@"truncatedLine"]) return plain;
            NSString *mk = CLDFitKey(container, text, 'p');
            if (mk && [CLDFitMemo() objectForKey:mk]) return plain;   // 2.1.141: decided before — no worse than TikTok's face
            NSAttributedString *tt = CLDTikTokFace(text);
            if (tt == text) return plain;
            gReentrant = YES;
            id orig = %orig(container, tt, range);
            gReentrant = NO;
            if (!CLDLayoutWorse(plain, orig)) { if (mk) [CLDFitMemo() setObject:@YES forKey:mk]; return plain; }
            for (size_t i = 0; i < sizeof kCLDShrinkSteps / sizeof *kCLDShrinkSteps; i++) {
                NSAttributedString *small = CLDShrinkFonts(text, kCLDShrinkSteps[i]);
                gReentrant = YES;
                id f2 = %orig(container, small, range);
                gReentrant = NO;
                if (!CLDLayoutWorse(f2, orig)) return f2;
            }
            return orig ?: plain;
        } @catch (__unused NSException *e) { gReentrant = NO; return plain; }
    }
    id fresh = %orig(container, re, range);
    id orig = nil;
    @try {
        if (![fresh valueForKey:@"truncatedLine"]) return fresh;   // nothing cut: as TikTok measures it, it fits
        NSString *mk = CLDFitKey(container, text, 'w');
        if (mk && [CLDFitMemo() objectForKey:mk]) return fresh;   // 2.1.141: decided before — no worse than TikTok's
        orig = %orig(container, text, range);
        if (!CLDLayoutWorse(fresh, orig)) { if (mk) [CLDFitMemo() setObject:@YES forKey:mk]; return fresh; }
        for (size_t i = 0; i < sizeof kCLDShrinkSteps / sizeof *kCLDShrinkSteps; i++) {
            id f2 = %orig(container, CLDShrinkFonts(re, kCLDShrinkSteps[i]), range);
            if (!CLDLayoutWorse(f2, orig)) return f2;
        }
    } @catch (__unused NSException *e) { return fresh; }
    return orig ?: fresh;
}
+ (id)layoutWithContainer:(id)container text:(NSAttributedString *)text {
    if (gReentrant) return %orig;
    if (!gFitting) {
        gFitting = YES;
        id made = nil;
        @try { made = ((id (*)(id, SEL, id, id))objc_msgSend)(self, @selector(layoutWithContainer:text:), container, text); } @catch (__unused NSException *e) {}
        gFitting = NO;
        if (!made) return %orig;
        return CLDFitCut(made, container, NSMakeRange(0, text.length));
    }
    gNoScaleNow = YES;
    NSAttributedString *re = CLDRefont(text);
    gNoScaleNow = NO;
    if (re == text) {
        id plain = %orig;
        @try {
            if (!gEnabled || ![text isKindOfClass:NSAttributedString.class] || ![plain valueForKey:@"truncatedLine"]) return plain;
            NSString *mk = CLDFitKey(container, text, 'p');
            if (mk && [CLDFitMemo() objectForKey:mk]) return plain;   // 2.1.141: decided before — no worse than TikTok's face
            NSAttributedString *tt = CLDTikTokFace(text);
            if (tt == text) return plain;
            gReentrant = YES;
            id orig = %orig(container, tt);
            gReentrant = NO;
            if (!CLDLayoutWorse(plain, orig)) { if (mk) [CLDFitMemo() setObject:@YES forKey:mk]; return plain; }
            for (size_t i = 0; i < sizeof kCLDShrinkSteps / sizeof *kCLDShrinkSteps; i++) {
                NSAttributedString *small = CLDShrinkFonts(text, kCLDShrinkSteps[i]);
                gReentrant = YES;
                id f2 = %orig(container, small);
                gReentrant = NO;
                if (!CLDLayoutWorse(f2, orig)) return f2;
            }
            return orig ?: plain;
        } @catch (__unused NSException *e) { gReentrant = NO; return plain; }
    }
    id fresh = %orig(container, re);
    id orig = nil;
    @try {
        if (![fresh valueForKey:@"truncatedLine"]) return fresh;
        NSString *mk = CLDFitKey(container, text, 'w');
        if (mk && [CLDFitMemo() objectForKey:mk]) return fresh;   // 2.1.141: decided before
        orig = %orig(container, text);
        if (!CLDLayoutWorse(fresh, orig)) { if (mk) [CLDFitMemo() setObject:@YES forKey:mk]; return fresh; }
        for (size_t i = 0; i < sizeof kCLDShrinkSteps / sizeof *kCLDShrinkSteps; i++) {
            id f2 = %orig(container, CLDShrinkFonts(re, kCLDShrinkSteps[i]));
            if (!CLDLayoutWorse(f2, orig)) return f2;
        }
    } @catch (__unused NSException *e) { return fresh; }
    return orig ?: fresh;
}
%end

// Comment text: the cells (AWECommentPanelCell on 47.5 / iOS 27, the Swift
// TTKCommentContentView elsewhere) hand their YYLabel a layout TikTok measured ahead —
// built where the factory hook above evidently does not catch it (no comment ever came
// out re-fonted). So any ready-made layout a YYLabel is given is checked here: if its
// text still carries a font we would change, the layout is rebuilt from the same
// container with the re-fonted text. Cost: one scan of the string's font runs.
static id CLDRefontLayout(id layout) {
    if (!gEnabled || !layout) return layout;
    NSAttributedString *text = nil;
    id container = nil;
    @try { text = [layout valueForKey:@"text"]; container = [layout valueForKey:@"container"]; } @catch (__unused NSException *e) { return layout; }
    if (![text isKindOfClass:NSAttributedString.class] || !container) return layout;
    gNoScaleNow = YES;
    NSAttributedString *re = CLDRefont(text);
    gNoScaleNow = NO;
    static int seen = 0;   // what comment text really carries (diagnostics, first few)
    if (seen++ < 3 && text.length)
        CLDLog(@"Font: YYLabel text font=%@ %@", [[text attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL] fontName],
               re == text ? @"(already ours or untouched)" : @"(re-fonting)");
    if (re == text) return layout;
    SEL make = NSSelectorFromString(@"layoutWithContainer:text:");
    Class yy = [layout class];
    if (![yy respondsToSelector:make]) return layout;
    id fresh = ((id (*)(id, SEL, id, id))objc_msgSend)(yy, make, container, re);
    // 2.1.61: TikTok measured the cell for `layout`; the re-fonted one may not exceed it (see CLDLayoutWorse)
    if (fresh && CLDLayoutWorse(fresh, layout)) {
        id fit = nil;
        for (size_t i = 0; i < sizeof kCLDShrinkSteps / sizeof *kCLDShrinkSteps && !fit; i++) {
            id f2 = ((id (*)(id, SEL, id, id))objc_msgSend)(yy, make, container, CLDShrinkFonts(re, kCLDShrinkSteps[i]));
            if (f2 && !CLDLayoutWorse(f2, layout)) fit = f2;
        }
        static int said;
        if (said++ < 5) CLDLog(@"Font: comment layout %@ to fit TikTok's size", fit ? @"made smaller" : @"left in TikTok's face");
        return fit ?: layout;
    }
    static int logged = 0;
    if (fresh && logged++ < 3)
        CLDLog(@"Font: YYLabel layout re-fonted (%@)", [[text attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL] fontName]);
    return fresh ?: layout;
}

%hook YYLabel
- (void)setTextLayout:(id)layout {
    id use = layout;
    @try { use = CLDRefontLayout(layout); } @catch (__unused NSException *e) {}
    @try { if (use && !gFitting) use = CLDFitCut(use, [use valueForKey:@"container"], NSMakeRange(0, [[use valueForKey:@"text"] length])); } @catch (__unused NSException *e) {}
    %orig(use);
}
- (void)setFont:(UIFont *)font {
    %orig(CLDAdjust(font));
}
- (void)setAttributedText:(NSAttributedString *)text {
    %orig(CLDRefont(text));
}
%end

// 2.1.62 (owner: «так и не пропала штука, что комментарии просто обрезаются, при нажатии «ещё» коммент ещё меньше, при
// повторном раскрывается, но обрезан»): comment text is in the chosen face from its fonts on (the logs: «already ours»), so
// TikTok measures it in that face, but its fold («ещё» after a few lines) counts lines a wider face fills sooner, and the
// opened state is measured again on a path that does not always agree. With the mod's font every comment is shown open
// from the start: TikTok measures the whole text once, in the face it is drawn in, and there is nothing to fold or cut.
// 2.1.74 (owner's video: a comment stays one line with «…ещё», then «…показать все», then «…» after the taps): in TikTok 48
// these two flags no longer mean «laid out whole» — forcing them made TikTok fold every comment to a line and cycle its
// buttons. TikTok's own folding is left alone; «Длинные комментарии» (ui_hasUnFold, CLDCommentTools.x) still opens them.
%hook AWECommentModel
- (BOOL)isDefaultExpandComment { return %orig; }
%end

// 2.1.1 version gate: a revoked version installs none of these hooks (explicit %ctor instead of Logos auto-init).
BOOL CLDModDisabled(void);
// For a report the user sends: the texts on screen that are not in the chosen face (class, place, font; never the words).
NSString *CLDFontOdd(UIView *root) {
    if (!gEnabled || !gFamily || !root) return nil;
    NSMutableDictionary<NSString *, NSNumber *> *odd = [NSMutableDictionary dictionary];
    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:root];
    NSUInteger texts = 0;
    for (NSUInteger i = 0; i < queue.count && i < 4000; i++) {
        UIView *v = queue[i];
        if (v.hidden || v.alpha < 0.01) continue;
        [queue addObjectsFromArray:v.subviews];
        if (![v respondsToSelector:@selector(font)] || ![v respondsToSelector:@selector(text)]) continue;
        @try {
            id words = [(id)v text];
            if (![words isKindOfClass:NSString.class] || ![words length]) continue;
            NSAttributedString *at = [v respondsToSelector:@selector(attributedText)] ? [(id)v attributedText] : nil;
            UIFont *f = [at isKindOfClass:NSAttributedString.class] && at.length ? [at attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL] : nil;
            if (![f isKindOfClass:UIFont.class]) f = [(id)v font];
            if (![f isKindOfClass:UIFont.class]) continue;
            texts++;
            if (!CLDIsTextFont(f) || CLDIsOurFace(f)) continue;
            NSString *k = [NSString stringWithFormat:@"%@ in %@: %@ %.1f", NSStringFromClass(v.class), NSStringFromClass(v.superview.class), f.fontName, f.pointSize];
            odd[k] = @(odd[k].integerValue + 1);
        } @catch (__unused NSException *e) {}
    }
    NSMutableString *o = [NSMutableString stringWithFormat:@"%lu text(s), chosen %@, ×%.2f\n", (unsigned long)texts, gFamily == 4 ? gCustomFamily : @(gFamily), gScale];
    NSUInteger n = 0;
    for (NSString *k in odd) { if (n++ >= 14) break; [o appendFormat:@"%@ ×%@\n", k, odd[k]]; }
    return o;
}
// 2.1.104 (owner: «шрифт в комментариях мелкий слишком!!!», twice): since 2.1.85 a comment keeps TikTok's size, so with
// the mod's text at 120 % the comments were the smallest text in the app. The size is now raised where TikTok takes it
// itself (+[AWECommentPanelBaseCellConfiguration commentFontSize] / commentTextFont): TikTok measures the rows, the fold
// and the cell at that size, so a bigger comment is not cut.
static double (*gOrigCommentSize)(id, SEL);
static id (*gOrigCommentFont)(id, SEL);
// 24.12 (bug report 23.12: «размер текста в комментах не меняется», the chat: «сделай чтобы шрифт можно было в комах менять»):
// the comments never went under 112 %, whatever size was chosen. They follow the app-wide size now, and have a size of
// their own («Размер в комментариях») for whoever sets one.
static CGFloat CLDCommentK(void) {
    NSInteger own = [CLDSettings.shared integerForKey:@"comments.scalePct"];
    if (own >= 70 && own <= 160) return own / 100.0;
    return gEnabled ? MIN(1.4, MAX(0.8, gScale)) : 1.0;
}
static double cld_commentFontSize(id self, SEL _cmd) {
    double v = gOrigCommentSize(self, _cmd);
    return v > 4 && v < 40 ? round(v * CLDCommentK() * 2.0) / 2.0 : v;
}
static id cld_commentTextFont(id self, SEL _cmd) {
    id f = gOrigCommentFont(self, _cmd);
    if (![f isKindOfClass:UIFont.class] || !gOrigCommentSize || CLDCommentK() == 1.0) return f;
    double base = gOrigCommentSize(self, NSSelectorFromString(@"commentFontSize"));
    if (fabs([(UIFont *)f pointSize] - base) > 0.3) return f;   // TikTok already built it from the raised size
    return [(UIFont *)f fontWithSize:round(base * CLDCommentK() * 2.0) / 2.0] ?: f;
}
static void CLDInstallCommentSize(void) {
    Class c = objc_getClass("AWECommentPanelBaseCellConfiguration");
    Method ms = c ? class_getClassMethod(c, NSSelectorFromString(@"commentFontSize")) : NULL;
    Method mf = c ? class_getClassMethod(c, NSSelectorFromString(@"commentTextFont")) : NULL;
    char rs[8] = {0};
    if (ms) method_getReturnType(ms, rs, sizeof rs);
    if (!ms || strcmp(rs, "d")) { CLDLog(@"Font: comment size not raised (%s)", ms ? rs : "no method"); return; }
    gOrigCommentSize = (double (*)(id, SEL))method_setImplementation(ms, (IMP)cld_commentFontSize);
    if (mf) gOrigCommentFont = (id (*)(id, SEL))method_setImplementation(mf, (IMP)cld_commentTextFont);
    CLDLog(@"Font: comment size ×%.2f", CLDCommentK());
}

%ctor {
    if (CLDModDisabled()) return;
    %init;
    CLDInstallCommentSize();
}
