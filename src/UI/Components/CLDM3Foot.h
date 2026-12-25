// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// CLDM3Foot — the Material 3 panel at the screen's foot (24.12: the owner's NodeRaft drawing, the reference's measures): its
// ground, handle and scrim, how it rises, leaves and follows the finger, and the rows one chooses in it.
#pragma once
#import "CLDBento.h"
#import "CLDTheme.h"

// The sheet's ground under everything in the card: round at the top only, down to the screen's edge, with the grabber.
void CLDM3Ground(UIView *card);
// The words of a panel: headline small (24) for its name, body medium (14, quiet) for what stands under it.
void CLDM3HeadWords(UILabel *title, UILabel *sub);
void CLDM3DressButton(UIButton *b, BOOL primary);     // a panel's own: Google's medium, 56 high, round; its corners go to 12 while held
void CLDM3DressSmall(UIButton *b, BOOL primary);      // one among other things: the small, 40 high, 8 while held
CGFloat CLDM3ButtonHigh(void);                        // the medium one's height with the system's text size
void CLDM3DressField(UIView *field, CGFloat height);  // the outlined field: 12 round, the outline 1, in the primary and 2 while one types
void CLDM3FieldWrong(UIView *field, BOOL wrong);      // the outline in the error's colour
UIColor *CLDM3Danger(void);
UISlider *CLDM3SheetSlider(void);                     // the menu's slider on the sheet's ground

@interface CLDM3Foot : NSObject <UIGestureRecognizerDelegate>
// close: what a drag down far or fast enough does (nothing typed is kept). The scrim is painted by this.
- (instancetype)initWithDim:(UIView *)dim card:(UIView *)card scroll:(UIScrollView *)scroll close:(void (^)(void))close;
- (void)hide;                          // before the first frame
- (void)rise:(void (^)(void))done;
- (void)leave:(void (^)(void))done;
@end

// The dialog in the middle of the screen: 0.9 → 1, out to 0.94.
void CLDM3DialogIn(UIView *dim, UIView *card);
void CLDM3DialogOut(UIView *dim, UIView *card, void (^done)(void));

// 25.12 (owner, Saved 338322: «верни старые, которые были вот давно»): the badge windows move as they did in 2.1.12: the card
// springs up from 0.86, its pictures pop out of 0.4 a moment later, and a turned page goes 24 pt aside and comes in from the
// other side. With Reduce Motion each of them is a plain fade.
void CLDCardOpen(UIView *dim, UIView *card, NSArray<UIView *> *pictures);
void CLDCardClose(UIView *dim, UIView *card, void (^done)(void));
void CLDCardTurn(UIView *page, BOOL forward, void (^fill)(void));

@interface CLDM3Choice : CLDPressControl
// lead: a picture before the name (its size is its own constraints). The check of the chosen one stands at the end.
- (instancetype)initWithTitle:(NSString *)title detail:(NSString *)detail lead:(UIView *)lead;
- (instancetype)initInMiddle:(NSString *)title;       // a tile of a grid: the name in the middle
@property (nonatomic) BOOL first, last;               // where it stands in its list: 20 at the list's ends, 4 between; the chosen one 28
@property (nonatomic, readonly) UILabel *name;
@property (nonatomic) CGFloat size;                   // of the name: 16, the times 18
@property (nonatomic) BOOL danger;
@property (nonatomic) BOOL chosen;
- (void)setChosen:(BOOL)chosen animated:(BOOL)animated;
@property (nonatomic, copy) void (^onTap)(void);
@end
