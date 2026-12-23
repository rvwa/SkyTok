// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// 2.1.114 (owner: «таббар стеклянный 1 в 1 с эталоном, у него даже эффект размытия другой»): the glass of the tab bar drawn
// with Metal — what lies under the bar, blurred a little, bent hard in a band along the rim (a rounded bevel: a lens edge),
// a breath of the surface's colour over it. Our own code after the reference's look and numbers (owner 09.12: no
// line-by-line port). See CLDMetalGlass.m.
#import <UIKit/UIKit.h>

@interface CLDMetalGlass : UIView
@property (nonatomic, weak) UIView *page;           // TikTok's page under the bar (the selected tab's screen)
@property (nonatomic) CGFloat radius;               // the bar's corners, pt
@property (nonatomic, strong) UIColor *surface;     // the surface colour; drawn at 0x2E over the glass
@property (nonatomic) BOOL wanted;                  // something to see through (a picture under the bar): take snapshots
@property (nonatomic, copy) void (^onLive)(BOOL live);
@property (nonatomic, readonly) BOOL live;          // the last frame was drawn from what is under the bar
+ (BOOL)available;
@end
