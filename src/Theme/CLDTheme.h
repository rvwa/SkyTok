// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// CLDTheme — the single source of design tokens for the UIKit side.
// Mirrors design/styleguide.html and docs/02-design-system.md.
// Colours derive from the current accent (CLDSettings); surfaces derive
// from the current mode (Material You / Liquid Blur).
#import <UIKit/UIKit.h>
#import "CLDSettings.h"

// 0.85 design systems (design.style, owner: «две альтернативы Material 3»). Only the LOOK changes: every
// control keeps its frame, hit area and action whatever the style.
typedef NS_ENUM(NSInteger, CLDDesign) {
    CLDDesignMaterial = 0,   // Material 3 — tonal accent surfaces (the look up to 0.84)
    CLDDesignGlass    = 1,   // Liquid Glass — Apple's glass (UIGlassEffect on iOS 26+, a live material before)
    CLDDesignNothing  = 2,   // Nothing UI — monochrome, dot-matrix type, hairlines, crisp motion
};
FOUNDATION_EXPORT NSString * const CLDDesignDidChangeNotification;

typedef NS_ENUM(NSInteger, CLDRole) {
    CLDRoleSurface, CLDRoleContainer, CLDRoleContainerHigh, CLDRolePrimary, CLDRoleOnPrimary, CLDRoleOnSurface, CLDRoleOnSurfaceVariant,
    CLDRolePrimaryContainer, CLDRoleOnContainer, CLDRoleSelection, CLDRoleSelectionInk, CLDRoleSecondaryText, CLDRoleControlFill,
    CLDRoleControlHigh, CLDRoleOutline, CLDRolePreviewStart, CLDRolePreviewEnd, CLDRoleSheet, CLDRoleSlider, CLDRoleWave,
    CLDRoleFooterInk,
    CLDRoleSheetRow,   // a row on a panel: the sheet with 6 % of the words' colour
    CLDRoleCount
};

// 23.12: what the Liquid Glass menu is painted with, tones of one hue.
typedef NS_ENUM(NSInteger, CLDGlassPaint) {
    CLDPaintSkyTop = 0, CLDPaintSkyEnd, CLDPaintShape, CLDPaintCapsule,      // the banner, its shapes, the capsules on it
    CLDPaintOn, CLDPaintOff,                                                 // the quick switches
    CLDPaintLinkDeep, CLDPaintLinkMid, CLDPaintLinkPale,                     // the three links
    CLDPaintCard, CLDPaintDeep, CLDPaintMid, CLDPaintPale,                   // the look card, the sections' tiles
    CLDPaintButton, CLDPaintFloat,                                           // a filled button; a button floating over TikTok
};

@interface CLDTheme : NSObject

+ (instancetype)shared;          // follows CLDSettings.mode / .accent

@property (nonatomic, readonly) CLDMode   mode;
@property (nonatomic, readonly) CLDAccent accent;

// Colours (recomputed from the current accent/mode)
@property (nonatomic, readonly) UIColor *bg;            // deepest background
@property (nonatomic, readonly) UIColor *glow;          // accent glow over bg
@property (nonatomic, readonly) UIColor *surface;       // card (Material) fill
@property (nonatomic, readonly) UIColor *surface2;      // row fill
@property (nonatomic, readonly) UIColor *accentBright;  // selection, progress, active icon
@property (nonatomic, readonly) UIColor *accentPillBg;  // pale pill fill
@property (nonatomic, readonly) UIColor *accentPillFg;  // text on pale pill / icon glyph
// 19.12 (owner, Saved 332369: «почти в каждой теме, кроме синей, плохо видно текст в настройках»): words on a fill take their
// colour from the fill itself, as the reference (md3TileInk): a near-black over a light fill, a near-white over a dark one.
- (UIColor *)inkOn:(UIColor *)fill;
@property (nonatomic, readonly) UIColor *textPrimary;
@property (nonatomic, readonly) UIColor *textMuted;
@property (nonatomic, readonly) UIColor *hairline;
// 23.12: Liquid Glass — a list on a section's page, as SwiftUI draws an inset grouped List: an opaque card and thin lines in it
@property (nonatomic, readonly) UIColor *listFill, *listLine, *listTint;

// Metrics
@property (nonatomic, readonly) CGFloat cardRadius;     // 26
@property (nonatomic, readonly) CGFloat groupRadius;    // 18
@property (nonatomic, readonly) CGFloat rowHeight;      // 58
@property (nonatomic, readonly) CGFloat chipSize;       // 40

// Type (display = SF Pro Rounded, body = SF Pro Text)
- (UIFont *)displayFontOfSize:(CGFloat)size weight:(UIFontWeight)weight;
- (UIFont *)bodyFontOfSize:(CGFloat)size weight:(UIFontWeight)weight;
// 22.12: the settings' own screens. Material 3 draws them in Rubik and follows the system's text size (CLDMenuFont.h); in the
// other designs these answer exactly as the two above.
- (UIFont *)menuFontOfSize:(CGFloat)size weight:(UIFontWeight)weight;
- (UIFont *)menuTitleOfSize:(CGFloat)size weight:(UIFontWeight)weight;
// The same face `k` times its size. The app-wide font marks a size it has scaled (….003); without the mark a label scales it again.
+ (UIFont *)font:(UIFont *)f times:(CGFloat)k;
- (UIFont *)m3FontOfSize:(CGFloat)size wght:(CGFloat)wght;      // the package's exact weight, 300…900

// true when Liquid Blur is active (use UIVisualEffectView surfaces)
@property (nonatomic, readonly) BOOL usesBlur;

// Design system (0.85)
@property (nonatomic, readonly) CLDDesign design;
@property (nonatomic, readonly) NSString *designName;      // «Material 3» / «Liquid Glass» / «Nothing UI»
@property (nonatomic, readonly) BOOL nothingLight;         // Nothing UI follows the light / dark appearance
// 2.1.94 (owner: «подстраивай меню мода под светлую тему»): Material 3 follows TikTok's light theme too
@property (nonatomic, readonly) BOOL menuLight;
@property (nonatomic, readonly) BOOL glassLight;           // 21.12: Liquid Glass on the light appearance (milky glass, PNG 07)            // Material 3 (no theme of its own) on TikTok's light theme
@property (nonatomic, readonly) UIColor *menuAccent;       // the accent as the mod's own screens draw it (deeper on light)
- (UIColor *)veil:(CGFloat)alpha;                          // a faint film of ink: white on dark, black on light
@property (nonatomic, readonly) UIColor *controlOn;        // a filled control (switch on, chosen chip)
@property (nonatomic, readonly) UIColor *controlOnFg;      // its glyph / text
@property (nonatomic, readonly) UIColor *nothingRed;       // Nothing's single signal colour
+ (BOOL)hasNativeGlass;                                    // UIGlassEffect (iOS 26+)
// A glass material: Apple's own Liquid Glass where the system has it (regular or clear, tinted,
// interactive), the system's thinnest live material elsewhere. Never an opaque fill.
+ (UIVisualEffect *)glassEffectTint:(UIColor *)tint clear:(BOOL)clear interactive:(BOOL)interactive;
// Dot-matrix lettering (Nothing UI): the text rasterised on a dot grid, `rows` dots tall.
+ (UIImage *)dotMatrixText:(NSString *)text height:(CGFloat)height color:(UIColor *)color;
// Text written for Material 3 («капсула Material 3…») in the style now chosen.
+ (NSString *)styled:(NSString *)text;

// Hex helper (e.g. 0xA7E8B0)
+ (UIColor *)colorFromHex:(uint32_t)hex;
+ (UIColor *)colorFromHex:(uint32_t)hex alpha:(CGFloat)alpha;

// accent.saturation slider (0.0…2.0, default 1.0) and the helper that applies it.
+ (CGFloat)accentSaturation;
+ (UIColor *)adjustSaturation:(UIColor *)c by:(CGFloat)factor;
// 19.12: a Material 3 tone of a seed colour (CIELAB: the seed's hue turned by `turn` degrees, `chroma`, lightness `tone`
// 0…100; the chroma is lowered until the colour fits sRGB). The comment sheet and the menu's surfaces use it.
+ (UIColor *)m3Tone:(UIColor *)seed chroma:(CGFloat)chroma turn:(CGFloat)turn tone:(CGFloat)tone;
+ (UIColor *)glassTone:(CGFloat)tone chroma:(CGFloat)chroma;                 // the accent's hue (a grey accent: the sky's)
+ (UIColor *)glassPaint:(CLDGlassPaint)part light:(BOOL)light;               // the coloured glass of the menu, part by part
+ (UIColor *)m3Seed;   // the accent the mod's surfaces are toned from (the adaptive colour while it is on)

// 21.12 («Небо 02», раздел «ОБЯЗАТЕЛЬНО · Читаемость при любом цвете»): WCAG contrast of a colour over a ground (both are
// first laid over the ground below them when translucent) and the guard: the ink keeps its hue and only moves its CIELAB
// lightness — away from the ground — until the ratio is met (4.5 for text, 3 for large text and controls); when even
// black or white falls short, the better of the two. The user's chosen colour is not changed, only what is drawn.
+ (CGFloat)contrastOf:(UIColor *)ink on:(UIColor *)ground;
+ (UIColor *)readable:(UIColor *)ink on:(UIColor *)ground min:(CGFloat)ratio;
// «Небо» (CLDAccentCloud) — the brand's start; light Material 3 takes the owner's values (#F3F6FB ground, #0F2A4D words…)
@property (nonatomic, readonly) BOOL sky;
@property (nonatomic, readonly) BOOL themed;      // an imported theme (CLDAccentTheme) leads
@property (nonatomic, readonly) UIColor *tonal;      // a secondary (tonal) button's fill
@property (nonatomic, readonly) UIColor *sheetFill;  // a bottom sheet's ground

// 22.12 (the owner's design package, design/tokens.json): the roles of the Material 3 menu. «Небо» takes the package's own
// values, light and dark; any other accent keeps each role's tone and its turn from the sky's hue, so its contrasts hold;
// an imported theme answers with its own surfaces and words. Only for design == CLDDesignMaterial.
- (UIColor *)role:(CLDRole)role;
- (UIColor *)packageLight:(uint32_t)light dark:(uint32_t)dark;   // a colour of a drawing, carried to the accent the same way
- (NSDictionary<NSNumber *, UIColor *> *)rolesFromLight:(BOOL)wasLight strong:(BOOL)wasStrong;   // the same after «Increase Contrast»
- (NSDictionary<NSNumber *, UIColor *> *)rolesFromLight:(BOOL)wasLight;   // #RRGGBB of a role in that theme → the role now

// 21.12 («Небо 02», 3.5 Г): the reference's Material seeds (MaterialSeeds.SEEDS) — 0 is the system source; iOS gives a
// tweak no system palette, so 0 is SkyTok's «Небо» (the brand start). A seed's swatch: primary (40, 0, 40/80), secondary
// (16, 0, 80/70), tertiary (26, 60, 60/70); its accent is tone(seed, 48, 0, 60).
+ (NSArray<NSNumber *> *)materialSeeds;
+ (NSArray<UIColor *> *)materialSwatch:(uint32_t)seed dark:(BOOL)dark;
+ (NSInteger)materialSeedIndex;                 // the chosen one while Material colours are on, else -1
+ (void)applyMaterialSeed:(NSInteger)index;     // turns Material colours on, stores md3.seed, sets the accent
+ (void)setMaterialColours:(BOOL)on;            // the «Цвета Material» switch
// md3Harmonic of the home tiles: the seed's hue turned, its chroma (×0.85 on light), the dark tone lifted on light
+ (UIColor *)harmonicTurn:(CGFloat)turn chroma:(CGFloat)chroma darkTone:(CGFloat)tone;
+ (UIColor *)heroGround;    // 24.12: Material 3's home banner, the dark pills on it and their words
+ (UIColor *)heroPill;
+ (UIColor *)heroPillInk;

@end

// 2.1.78 (owner: «если у тебя ликвид глас, то все диалог. окна с нечитаемым текстом и белые все»): a dialog's card is
// dark when the mod's text is light (Liquid Glass, Material You) and light when it is dark — never by iOS's own setting.
BOOL CLDThemeTextIsLight(void);
BOOL CLDThemeLightNow(void);   // the menu follows the light appearance now (TikTok's light theme)


// 0.84: a live accent (adaptive interface / mood mode) overrides the chosen one while set; nil clears.
FOUNDATION_EXPORT void CLDThemeSetLiveAccent(UIColor *c);
FOUNDATION_EXPORT UIColor *CLDThemeLiveAccent(void);
