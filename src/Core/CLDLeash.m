// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDLeash.h"
#import <objc/runtime.h>

@interface CLDLeashEnd : NSObject
@property (nonatomic, weak) id thing;
@end
@implementation CLDLeashEnd
- (void)dealloc {
    id t = _thing;
    if (!t) return;
    void (^off)(void) = ^{
        if ([t isKindOfClass:UIView.class]) [(UIView *)t removeFromSuperview];
        else if ([t isKindOfClass:CALayer.class]) [(CALayer *)t removeFromSuperlayer];
    };
    if (NSThread.isMainThread) off();
    else dispatch_async(dispatch_get_main_queue(), off);
}
@end

void CLDLeash(id owner, id thing) {
    if (!owner || !thing) return;
    static const void *kKey = &kKey;
    NSMutableArray<CLDLeashEnd *> *ends = objc_getAssociatedObject(owner, kKey);
    if (!ends) {
        ends = [NSMutableArray array];
        objc_setAssociatedObject(owner, kKey, ends, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    for (NSUInteger i = ends.count; i-- > 0;) {
        id was = ends[i].thing;
        if (was == thing) return;
        if (!was) [ends removeObjectAtIndex:i];
    }
    CLDLeashEnd *end = [CLDLeashEnd new];
    end.thing = thing;
    [ends addObject:end];
}
