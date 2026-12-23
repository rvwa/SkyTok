// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// CLDTouch — how the mod's own screens answer a finger (22.12, owner: «ускорь отклик кнопок»).
#import <UIKit/UIKit.h>

// A list whose rows react the moment they are touched: a plain UIScrollView holds the touch back for about 150 ms, so every
// press showed late and a quick tap showed nothing. Moving the finger still scrolls, on a button too.
// A button that takes touches past its edges.
@interface CLDReachButton : UIButton
@property (nonatomic) UIEdgeInsets reach;
@end

@interface CLDTouchScroll : UIScrollView
@end

// One generator each, made once and woken by CLDHapticReady() as the finger comes down: a new one per tap woke the haptic
// engine on the main thread at the very moment the button had to answer.
void CLDHapticReady(void);
void CLDHapticSelect(void);
void CLDHapticLight(void);
