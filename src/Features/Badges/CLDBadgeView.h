// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// CLDBadgeView — a row of badge pictures, each as tall as the row and as wide as its drawing, one
// per CLDBadgeDef, drawn next to a nickname. When the room is limited it shows as many
// chips as fit and ends with a "+N" chip. Tapping a chip opens the badge card.
#import <UIKit/UIKit.h>
@class CLDBadgeDef;

@interface CLDBadgeView : UIView
@property (nonatomic, copy) NSString *ownerUID;   // 2.1.85: whose badges (one row per person on a line)
- (void)applyBadges:(NSArray<CLDBadgeDef *> *)defs;
// Width of the row at `height` that fits in `maxWidth` (CGFLOAT_MAX = all chips); the
// row lays out exactly what that width allows. 0 when not even one chip fits.
- (CGFloat)widthForHeight:(CGFloat)height maxWidth:(CGFloat)maxWidth;
- (CGFloat)widthForHeight:(CGFloat)height;
@end

// A badge's glyph as a template image: its SF Symbol, or a picture built into skytok ("cld:<name>",
// 0.69: «Тестер»). nil when neither exists.
UIImage *CLDBadgeSymbol(CLDBadgeDef *def, CGFloat pointSize);
UIImage *CLDBadgeIcon(CLDBadgeDef *def, CGFloat side);   // the profile's picture of the badge, in a side × side box
UIImage *CLDBadgeFit(UIImage *pic, CGFloat side);
// 23.12: the badge as it stands beside a name `h` tall — no margin, its own proportions, drawn at the screen's pixels.
// waiting: its own picture is still loading and this is its sign; CLDBadgeWhenHere calls back once it is here.
UIImage *CLDBadgeShot(CLDBadgeDef *def, CGFloat h, BOOL *waiting);
CGFloat CLDBadgeWidth(CLDBadgeDef *def, CGFloat h);
void CLDBadgeWhenHere(CLDBadgeDef *def, void (^then)(void));
// A custom badge's picture (memory → Caches → network); the callback runs on the main queue,
// right away when it is cached.
void CLDBadgeImage(NSString *url, void (^cb)(UIImage *img));

// The card shown for a badge: name, description, who granted it and when.
@interface CLDBadgeCard : NSObject
+ (void)showBadges:(NSArray<CLDBadgeDef *> *)defs startingAt:(NSUInteger)index;
+ (void)showList:(NSArray<CLDBadgeDef *> *)defs;   // 2.1.48: all of them, five a page (photo 25)
@end
