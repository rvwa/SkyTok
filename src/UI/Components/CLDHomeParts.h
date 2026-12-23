// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// CLDHomeParts — the pieces of the designer's home screen (15.12, ~/Загрузки/Дизайн «главное меню»): the wavy header in
// the accent's colours with the account and the logo, and the big tiles with a picture cut by their edge (links, switches,
// sections). Material 3 only; the other design systems keep their home.
#import <UIKit/UIKit.h>
#import "CLDBento.h"

static const CGFloat kCLDHeroSlim = 153;   // 23.12: from the top row down to the hero's end (the links follow 4 under it)
@interface CLDHeroHeader : UIView
- (instancetype)initWithNick:(NSString *)nick status:(NSString *)status version:(NSString *)version;
@property (nonatomic, strong) UIImage *avatar;
@property (nonatomic, copy) void (^onClose)(void), (^onSearch)(void), (^onLogo)(void), (^onAccount)(void);
- (void)barShown:(CGFloat)k;   // 23.12: how much of the top row shows while the search field comes over it (Material 3)
@property (nonatomic) BOOL searchOpen;   // 19.12: the magnifier turns into × while the search is open
@property (nonatomic, strong) UIView *badges;   // 19.12 (owner, Saved 332171): the account's badges drawn under the nick, instead of the count
// 21.12 (the reference 2.5.2 heroCard): the sky ends in a 34 pt rounding instead of the wave, with the slow Expressive shapes
// (two COOKIE9, one BURST12, a dot); it reaches groundBelow points under the header (behind the link tiles)
@property (nonatomic) BOOL rounded;
@property (nonatomic) CGFloat groundBelow;
// 22.12 (owner: «верхняя панелька с формами чуть больше выезжает»): how far the list is pulled down. As the reference's hero:
// the brand, its buttons and the lane stay at the top, the sky grows down with the pull and its shapes spread over it.
@property (nonatomic) CGFloat pull;
// 22.12 (owner, the reference's search photo: the × in the top row, the sky with its shapes down to most of the screen): more sky
// under the hero, without moving it — the search bar sits on it; animated grows or shrinks it in 0.45 s.
@property (nonatomic, readonly) CGFloat extra;
- (void)setExtra:(CGFloat)extra animated:(BOOL)animated;
@end

// The tile's colours, all from the accent: a deep container, the accent's light tone, the same two turned a little along
// the colour wheel (the designer's lilac tiles), and the plain card.
typedef NS_ENUM(NSInteger, CLDArtTone) {
    CLDArtToneDeep = 0,
    CLDArtToneLight,
    CLDArtToneAltDeep,
    CLDArtToneAltLight,
    CLDArtToneCard,
};

@interface CLDArtTile : UIControl
- (instancetype)initWithTitle:(NSString *)title subtitle:(NSString *)subtitle symbol:(NSString *)symbol tone:(CLDArtTone)tone;
@property (nonatomic) BOOL nameOnRight;        // the name at the bottom right (the designer's right-hand tiles)
@property (nonatomic) BOOL switchOnLeft;       // the switch in the top left corner (the left one of a pair)
@property (nonatomic) CGFloat titleSize;       // 18 by default
@property (nonatomic, strong) UIView *art;     // a drawing of its own instead of the big glyph (it is laid out by the tile)
@property (nonatomic, copy) void (^onTap)(void);
// 21.12 (the reference headerLink): corners of their own — top left, top right, bottom right, bottom left
- (void)setCornersTL:(CGFloat)tl tr:(CGFloat)tr br:(CGFloat)br bl:(CGFloat)bl;
// A switch in the top corner; the tile is in its tone while on and a plain card while off.
- (void)addSwitchOn:(BOOL)on changed:(void (^)(BOOL on))changed;
@end

UIColor *CLDArtToneFill(CLDArtTone tone);
UIColor *CLDArtToneInk(CLDArtTone tone);

// 21.12: a plate of the menu's glass under `v` (Liquid Glass only; nil otherwise). dark: the header's capsules.
UIView *CLDGlassUnderView(UIView *v, CGFloat radius, BOOL dark, UIColor *tone, CGFloat toneMix);
// 23.12: matte glass of a colour under a view; returned is the colour seen (the coat over the menu's page), for its words
UIColor *CLDGlassCoatOf(UIView *v, CGFloat radius, UIColor *fill, CGFloat coat);
UIColor *CLDGlassCardUnder(UIView *v, CGFloat radius);   // a card of the menu's home in that glass

// 21.12 (the reference 2.5.2 headerLink): a link tile of the hero's lane (86 pt high). Wide — the name 17.5 black on the left
// and a 72 pt picture at the right, turned -6°; narrow — a 54 pt picture at the top and the name 12.5 bold at the bottom.
// The corners are the reference's own per tile.
@interface CLDHeaderLink : CLDPressControl
- (instancetype)initWithTitle:(NSString *)title symbol:(NSString *)symbol fill:(UIColor *)fill wide:(BOOL)wide
                      corners:(const CGFloat[4])corners url:(NSString *)url;
@end

// 21.12 (the reference 2.5.2 quick chip; the Liquid Glass photo): a 2×2 quick switch — 96 pt high, 24 round; the picture 84 pt
// in the bottom right corner (4 out at the right, 12 under the bottom), an optional 30 pt gear at the top left, the
// switch at the top right 12 in, the name 13.5 bold at the bottom left. On: the accent's tone 83 (Glass #D0D8FF), off: the
// surface (Glass #E0E1F5). A tap anywhere flips it.
@interface CLDQuickChip : CLDPressControl
- (instancetype)initWithTitle:(NSString *)title symbol:(NSString *)symbol key:(NSString *)key gear:(void (^)(void))gear;
@end

// 21.12 (the reference footer pieces): a pressable box with its own four corners (top left, top right, bottom right, bottom
// left), the M3 press (0.985 in 110 ms, back in 140) and a ripple-like veil while held.
@interface CLDCornerBox : CLDPressControl
- (instancetype)initWithCorners:(const CGFloat[4])corners fill:(UIColor *)fill;
@property (nonatomic, copy) void (^onTap)(void);
@end

// 22.12 (~/Загрузки … nothing style/меню.png): a Nothing home tile. A white disc (black when the tile is lit) holds the
// picture in one corner, cut by the tile's edge; the name in dot-matrix capitals and a short line under it sit in the
// opposite corner. With a key it is a switch (Nothing's own, in the other top corner) and turns white when on; without one
// it is a door (onTap). big — the «Другое» tiles: no disc, a large faint line picture.
@interface CLDNtTile : UIControl
- (instancetype)initWithTitle:(NSString *)title subtitle:(NSString *)subtitle symbol:(NSString *)symbol key:(NSString *)key
                    discRight:(BOOL)discRight big:(BOOL)big;
@property (nonatomic, copy) void (^onTap)(void);
@end

// 22.12 (nothing style/меню.png): the Nothing home's brand card — a small line with the versions, «SKYTOK» in round dots,
// «Nothing Style» in a book face, a white disc with the cloud cut by the top right corner, three square links at the bottom
// left and a halftone of dots in the bottom right corner.
@interface CLDNtBrand : UIView
- (instancetype)initWithVersion:(NSString *)version;
@property (nonatomic, copy) void (^onLink)(NSInteger which);   // 0 the channel, 1 the chat, 2 the sources
@property (nonatomic, copy) void (^onCloud)(void);
@end

// 22.12 (nothing style/меню.png): the line over it — a round back button, the account capsule (avatar, @nick, a short line),
// a round search button.
@interface CLDNtTopLine : UIView
- (instancetype)initWithNick:(NSString *)nick status:(NSString *)status;
@property (nonatomic, strong) UIImage *avatar;
@property (nonatomic, copy) void (^onBack)(void);
@property (nonatomic, copy) void (^onAccount)(void);
@property (nonatomic, copy) void (^onSearch)(void);
@end

