// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDNeeds.h"
#import "CLDM3Motion.h"
#import "CLDSettings.h"

const CGFloat CLDOffInk = 0.48;

@implementation CLDNeeds {
    NSString *_key;
    BOOL (^_on)(void);
    NSMapTable<UIView *, void (^)(CGFloat)> *_who;
    CGFloat _p, _to;
    BOOL _moving;
}
static NSMutableDictionary<NSString *, CLDNeeds *> *gAll;

+ (void)tie:(UIView *)owner to:(NSString *)key when:(BOOL (^)(void))on step:(void (^)(CGFloat))step {
    if (!owner || !key.length || !step) return;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        gAll = [NSMutableDictionary dictionary];
        [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification object:nil queue:nil usingBlock:^(__unused NSNotification *n) {
            if (NSThread.isMainThread) [CLDNeeds look];
            else dispatch_async(dispatch_get_main_queue(), ^{ [CLDNeeds look]; });
        }];
    });
    CLDNeeds *me = gAll[key];
    if (!me) {
        me = gAll[key] = [CLDNeeds new];
        me->_key = [key copy];
        me->_who = [NSMapTable weakToStrongObjectsMapTable];
    }
    me->_on = [on copy];
    if (!me->_moving) me->_p = me->_to = [me target];
    [me->_who setObject:[step copy] forKey:owner];
    step(me->_p);
}
+ (void)look {
    for (NSString *key in gAll.allKeys) {
        CLDNeeds *me = gAll[key];
        if (!me->_who.keyEnumerator.allObjects.count) { CLDMotionStop(me, @"off"); [gAll removeObjectForKey:key]; continue; }
        [me go];
    }
}
- (CGFloat)target {
    if (_on) return _on() ? 0 : 1;
    CLDSettings *s = CLDSettings.shared;
    if ([_key hasSuffix:@">0"]) return [s integerForKey:[_key substringToIndex:_key.length - 2]] > 0 ? 0 : 1;
    return [s storedBoolForKey:_key] ? 0 : 1;
}
- (void)go {
    CGFloat to = [self target];
    if (to == _to) return;
    _to = to;
    _moving = YES;
    __weak CLDNeeds *ws = self;
    CLDSpringTo(self, @"off", CLDSpringSlowEffect, _p, to, ^(CGFloat p) { [ws put:p]; }, ^{
        CLDNeeds *me = ws;
        if (!me) return;
        me->_moving = NO;
        [me put:me->_to];
    });
}
- (void)put:(CGFloat)p {
    _p = MAX(0, MIN(1, p));
    for (UIView *v in _who.keyEnumerator.allObjects) {
        void (^step)(CGFloat) = [_who objectForKey:v];
        if (step) step(_p);
    }
}
@end

void CLDStandBack(UIView *v, NSString *key) {
    __weak UIView *wv = v;
    [CLDNeeds tie:v to:key when:nil step:^(CGFloat off) { wv.alpha = 1 - (1 - CLDOffInk) * off; }];
}
