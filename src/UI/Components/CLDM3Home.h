// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// CLDM3Home — the Material 3 home's tiles by the owner's design package (23.12, frame 30): the links under the sky, the four
// quick switches, the doors to the sections and «Другое». Only Material 3 uses them.
#pragma once
#import "CLDBento.h"
#import "CLDTheme.h"

UIBezierPath *CLDCookiePath(CGFloat side, NSInteger lobes);              // the package's cookie: 46.25 / 41.75 of a 100 box
UIView *CLDCookieLine(CGFloat side, NSInteger lobes, UIColor *line);     // its outline, 3.5 of 100

@interface CLDM3Tile : CLDPressControl
// corners: top left, top right, bottom right, bottom left
- (instancetype)initWithFill:(UIColor *)fill corners:(const CGFloat[4])corners;
@property (nonatomic, strong) UIColor *fill;
@property (nonatomic, copy) void (^onTap)(void);
// The words stand at the foot: `side` from the edges, `foot` from the bottom, the lines `gap` apart.
@property (nonatomic) CGFloat side, foot, gap;
@property (nonatomic) NSTextAlignment align;
- (UILabel *)say:(NSString *)text size:(CGFloat)size wght:(CGFloat)wght ink:(UIColor *)ink lines:(NSInteger)lines;
- (void)addSwitchOn:(BOOL)on changed:(void (^)(BOOL on))changed;   // in the top corner, apart from the tile's own tap
- (void)flip;   // as if the switch were tapped
- (void)mark:(UIView *)view turn:(CGFloat)degrees where:(CGRect (^)(CGSize tile))where;   // a picture, cut by the tile
@end

// A switch of the home: the whole tile answers, the control on it shows the stored value.
@interface CLDM3Quick : CLDM3Tile
- (instancetype)initWithTitle:(NSString *)title sub:(NSString *)sub key:(NSString *)key glyph:(NSString *)glyph turn:(CGFloat)turn;
@property (nonatomic, copy) NSString *(^subNow)(BOOL on);   // the line under the name follows the switch
@property (nonatomic, copy) BOOL (^may)(void);              // NO: the switch stays as it is (the block says why)
@property (nonatomic, copy) void (^onHold)(void);           // held: the section with its settings
@end

CLDM3Tile *CLDM3Link(NSInteger which, NSString *title, void (^go)(void));   // 0 the channel, 1 the chat, 2 the sources
typedef NS_ENUM(NSInteger, CLDM3Door) { CLDM3DoorProfile, CLDM3DoorFeed, CLDM3DoorChats, CLDM3DoorFun, CLDM3DoorPrivacy, CLDM3DoorBadges, CLDM3DoorPlain };
// Plain: a door in the look of «Приватность» with a glyph of its own, for the mod's sections the package has no tile for.
CLDM3Tile *CLDM3Section(CLDM3Door kind, NSString *title, NSString *sub, NSString *glyph, void (^go)(void));
CLDM3Tile *CLDM3Other(NSString *title, NSString *glyph, CGFloat turn, BOOL wordsRight, const CGFloat corners[4], void (^go)(void));
