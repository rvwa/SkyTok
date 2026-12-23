// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDField.h"

@implementation CLDField
- (void)willMoveToWindow:(UIWindow *)window {
    if (!window && self.window) {
        for (UIGestureRecognizer *g in self.gestureRecognizers.copy)
            if (g.enabled) { g.enabled = NO; g.enabled = YES; }   // a gesture under way ends as cancelled
        if (self.isFirstResponder) [self resignFirstResponder];
    }
    [super willMoveToWindow:window];
}
@end
