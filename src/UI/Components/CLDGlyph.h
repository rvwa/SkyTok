// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// CLDGlyph — the menu's Material 3 icons: Material Symbols Rounded (Google, Apache 2.0), drawn from outlines
// (CLDGlyphData.h, written by tools/gen-glyphs.py). Names are the SF Symbols ones the code already uses.
#import <UIKit/UIKit.h>

@interface UIImage (CLDGlyph)
// The icon of the design chosen now: Material 3 takes the Material picture, Liquid Glass and Nothing the system's.
// A check («checkmark», «checkmark.circle…») is the Material one in every design (owner, 22.12).
// `pt` is the system symbol's point size; the Material picture comes in a square of about 1.26 of it.
+ (UIImage *)cld_symbol:(NSString *)name size:(CGFloat)pt weight:(UIImageSymbolWeight)weight;
+ (UIImage *)cld_symbol:(NSString *)name;
// The Material picture itself in a square of `side` pt, whatever the design; nil when there is none by that name.
+ (UIImage *)cld_glyph:(NSString *)name box:(CGFloat)side;
// The whole 40 pt block of an admin row: the picture 30 in its middle and a small sign cut into its corner (frame 31)
+ (UIImage *)cld_block:(NSString *)name corner:(NSString *)corner;
// The same with a top-to-bottom fade of its own (the reference's watermarks).
+ (UIImage *)cld_glyph:(NSString *)name box:(CGFloat)side top:(UIColor *)top bottom:(UIColor *)bottom;
@end
