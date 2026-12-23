// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import <UIKit/UIKit.h>

// 22.12 (owner: «шрифты ника… все как в эталоне»): the reference's font picker — the name large in the font worn, then the
// fonts as a grid of two columns, each cell the name in that font with the font's name under it; the worn one tonal with a
// tick, the ones not held dimmed with a lock. `ids`: what to show; `held`: what may be worn; @"" = the usual font.
@interface CLDNickFontGrid : UIView
- (instancetype)initWithName:(NSString *)name ids:(NSArray<NSString *> *)ids held:(NSArray<NSString *> *)held worn:(NSString *)worn;
@property (nonatomic, copy) void (^onPick)(NSString *fid);      // a held font tapped (@"" — the usual font)
@property (nonatomic, copy) void (^onLocked)(NSString *fid);    // a font not held tapped
- (CGFloat)heightForWidth:(CGFloat)width;
- (void)wear:(NSString *)fid;                                    // Material 3: another font is worn now
@end
