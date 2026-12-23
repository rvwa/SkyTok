// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// 2.1.48 (owner: «вкладкам ликвид глас в меню мода добавь тоже эффект стекла, как на таббаре, пооптимизируй хорошо»;
// «новый вид чатов сделай и под ликвид глас»): the tab bar's glass as a plate for any surface — a light live blur of what
// is behind it, a thin tint and the bright rim. Plates of one `group` share one capture of the screen (CABackdropLayer's
// group name): ten cards cost about as much as one.
#import <UIKit/UIKit.h>

@interface CLDGlassPlate : UIView
- (instancetype)initWithGroup:(NSString *)group;
@property (nonatomic) CGFloat radius;          // corner radius of the plate (continuous)
@property (nonatomic) CGFloat tintAlpha;       // 0x2E / 255 by default, as the tab bar
@property (nonatomic) BOOL lightUI;            // light appearance: a white tint, else a black one
@property (nonatomic) BOOL rimOff;             // no bright edge
@property (nonatomic, copy) UIBezierPath *shape;   // an outline of its own (in the plate's bounds) instead of the radius
@property (nonatomic, strong) UIColor *tone;      // 18.12: a colour mixed into the tint (the accent, M3's tonal surface)
@property (nonatomic) CGFloat toneMix;            // how much of it, 0…1
@property (nonatomic) BOOL sheen;
// 21.12 (photo 8): the menu's matte glass — a heavier blur (fine detail gone, only colour), and a rim lit from the top left
@property (nonatomic) BOOL matte;                 // 18.12: glass highlights — light from the top left, a soft bounce bottom right
// 22.12 (owner: «стекло кнопок в ликвид гласе … как на примере 1в1»): on iOS 26+ the plate is the example's SwiftUI glass
// (SkyGlass.dylib) while «Понижение прозрачности» is off; with it on, the plate's own glass as before (the owner: the menu's
// glass must not turn frosted with that setting).
@property (nonatomic, strong) UIColor *ink;       // the example's tint colour; nil — the plate's own tint (tone over the base)
@property (nonatomic) CGFloat depth;              // how much of the ink lies on the glass (the example's 0.65…0.95); 0 — 0.76
@property (nonatomic) CGFloat coat;         // 23.12: matte coloured glass — the opacity of `ink` on it; 0: only a thin veil
@property (nonatomic) BOOL glassShadow;           // the example's short soft shadow (the host then drops its own)
@property (nonatomic, readonly) BOOL swiftGlass;  // the SwiftUI glass is showing
@end
