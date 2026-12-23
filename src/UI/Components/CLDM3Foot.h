// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// CLDM3Foot — the Material 3 panel at the screen's foot by the owner's design package (23.12, frames 07 and 20): its ground,
// grabber and scrim, how it rises, leaves and follows the finger, and the tiles one chooses in it.
#pragma once
#import "CLDBento.h"
#import "CLDTheme.h"

// The sheet's ground under everything in the card: round at the top only, down to the screen's edge, with the grabber.
void CLDM3Ground(UIView *card);
// The words of a panel: 23 / 740 for its name, 14.5 for what stands under it.
void CLDM3HeadWords(UILabel *title, UILabel *sub);
void CLDM3DressButton(UIButton *b, BOOL primary);     // 50 high, round
void CLDM3DressField(UIView *field, CGFloat height);  // the outlined field: 18 round, the outline 2 in the primary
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

@interface CLDM3Choice : CLDPressControl
// lead: a picture before the name (its size is its own constraints). Without one the name stands in the middle.
- (instancetype)initWithTitle:(NSString *)title detail:(NSString *)detail lead:(UIView *)lead;
@property (nonatomic, readonly) UILabel *name;
@property (nonatomic) CGFloat size;                   // of the name: 16, the times 18
@property (nonatomic) BOOL danger;
@property (nonatomic) BOOL chosen;
- (void)setChosen:(BOOL)chosen animated:(BOOL)animated;
@property (nonatomic, copy) void (^onTap)(void);
@end
