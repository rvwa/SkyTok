// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// CLDBadgeView — a row of round badge chips (gradient circle + white SF Symbol), one
// per CLDBadgeDef, drawn next to a nickname. When the room is limited it shows as many
// chips as fit and ends with a "+N" chip. Tapping a chip opens the badge card.
#import <UIKit/UIKit.h>
@class CLDBadgeDef;

@interface CLDBadgeView : UIView
- (void)applyBadges:(NSArray<CLDBadgeDef *> *)defs;
// Width of the row at `height` that fits in `maxWidth` (CGFLOAT_MAX = all chips); the
// row lays out exactly what that width allows. 0 when not even one chip fits.
- (CGFloat)widthForHeight:(CGFloat)height maxWidth:(CGFloat)maxWidth;
- (CGFloat)widthForHeight:(CGFloat)height;
@end

// A badge's glyph as a template image: its SF Symbol, or a picture built into skytok ("cld:<name>",
// 0.69: «Тестер»). nil when neither exists.
UIImage *CLDBadgeSymbol(CLDBadgeDef *def, CGFloat pointSize);
// A custom badge's picture (memory → Caches → network); the callback runs on the main queue,
// right away when it is cached.
void CLDBadgeImage(NSString *url, void (^cb)(UIImage *img));

// The card shown for a badge: name, description, who granted it and when.
@interface CLDBadgeCard : NSObject
+ (void)showBadges:(NSArray<CLDBadgeDef *> *)defs startingAt:(NSUInteger)index;
+ (void)showList:(NSArray<CLDBadgeDef *> *)defs;   // 2.1.48: all of them, five a page (photo 25)
@end
