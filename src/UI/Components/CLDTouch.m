// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDTouch.h"

@implementation CLDReachButton
- (BOOL)pointInside:(CGPoint)p withEvent:(__unused UIEvent *)e {
    UIEdgeInsets r = self.reach;
    return CGRectContainsPoint(UIEdgeInsetsInsetRect(self.bounds, UIEdgeInsetsMake(-r.top, -r.left, -r.bottom, -r.right)), p);
}
@end

@implementation CLDTouchScroll
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) self.delaysContentTouches = NO;
    return self;
}
- (BOOL)touchesShouldCancelInContentView:(UIView *)view {
    static Class segments;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ segments = NSClassFromString(@"CLDSegments"); });
    // these follow the finger sideways themselves
    if ([view isKindOfClass:UISlider.class] || (segments && [view isKindOfClass:segments])) return [super touchesShouldCancelInContentView:view];
    return YES;
}
@end

static UISelectionFeedbackGenerator *CLDSelectGen(void) {
    static UISelectionFeedbackGenerator *g;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ g = [UISelectionFeedbackGenerator new]; });
    return g;
}
static UIImpactFeedbackGenerator *CLDLightGen(void) {
    static UIImpactFeedbackGenerator *g;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ g = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight]; });
    return g;
}
void CLDHapticReady(void) { [CLDSelectGen() prepare]; [CLDLightGen() prepare]; }
void CLDHapticSelect(void) { [CLDSelectGen() selectionChanged]; }
void CLDHapticLight(void) { [CLDLightGen() impactOccurred]; }
