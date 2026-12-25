// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDM3Motion.h"
#import <objc/runtime.h>
#import "CLDTheme.h"

CGFloat CLDCurveAt(CGFloat x1, CGFloat y1, CGFloat x2, CGFloat y2, CGFloat x) {
    if (x <= 0) return 0;
    if (x >= 1) return 1;
    CGFloat lo = 0, hi = 1, s = x;
    for (int i = 0; i < 22; i++) {   // x(s) only grows
        CGFloat u = 1 - s, at = 3 * u * u * s * x1 + 3 * u * s * s * x2 + s * s * s;
        if (fabs(at - x) < 0.0002) break;
        if (at < x) lo = s; else hi = s;
        s = (lo + hi) / 2;
    }
    CGFloat u = 1 - s;
    return 3 * u * u * s * y1 + 3 * u * s * s * y2 + s * s * s;
}
static const CGFloat kCurves[][4] = {
    { .25, 1, .5, 1 }, { .3, 0, .8, .15 }, { .4, 0, .2, 1 }, { .05, .7, .1, 1 }, { .2, 0, 0, 1 }, { .4, 0, 1, 1 },
};
CGFloat CLDCurveValue(CLDCurve c, CGFloat x) { const CGFloat *k = kCurves[c]; return CLDCurveAt(k[0], k[1], k[2], k[3], x); }
UICubicTimingParameters *CLDCurveTiming(CLDCurve c) {
    const CGFloat *k = kCurves[c];
    return [[UICubicTimingParameters alloc] initWithControlPoint1:CGPointMake(k[0], k[1]) controlPoint2:CGPointMake(k[2], k[3])];
}
CAMediaTimingFunction *CLDCurveFunction(CLDCurve c) {
    const CGFloat *k = kCurves[c];
    return [CAMediaTimingFunction functionWithControlPoints:k[0] :k[1] :k[2] :k[3]];
}
CGFloat CLDOver(CGFloat s, CGFloat t) { CGFloat u = t - 1; return t <= 0 ? 0 : t >= 1 ? 1 : 1 + u * u * ((s + 1) * u + s); }
CGFloat CLDSpatial(CGFloat t) {
    if (t <= 0) return 0;
    if (t >= 1) return 1;
    return 1 - exp(-6.2 * t) * (cos(8.8 * t) + 0.7045 * sin(8.8 * t));
}
BOOL CLDMenuCalm(void) {
    return CLDTheme.shared.design == CLDDesignMaterial && UIAccessibilityIsReduceMotionEnabled();
}

UISpringTimingParameters *CLDSpringTiming(CLDSpringKind spring, CGVector speed) {
    static const CGFloat k[][2] = { { 0.6, 800 }, { 0.8, 380 }, { 0.8, 200 }, { 1, 3800 }, { 1, 1600 }, { 1, 800 } };
    return [[UISpringTimingParameters alloc] initWithMass:1 stiffness:k[spring][1] damping:2 * k[spring][0] * sqrt(k[spring][1]) initialVelocity:speed];
}
UIViewPropertyAnimator *CLDSpringRun(CLDSpringKind spring, void (^set)(void), void (^done)(void)) {
    if (UIAccessibilityIsReduceMotionEnabled()) { set(); if (done) done(); return nil; }
    // the seconds are the spring's own: UIKit takes them from its mass, stiffness and damping
    UIViewPropertyAnimator *r = [[UIViewPropertyAnimator alloc] initWithDuration:0 timingParameters:CLDSpringTiming(spring, CGVectorMake(0, 0))];
    r.userInteractionEnabled = YES;
    [r addAnimations:set];
    if (done) [r addCompletion:^(__unused UIViewAnimatingPosition p) { done(); }];
    [r startAnimation];
    return r;
}

void CLDMove(CLDSpringKind spring, CFTimeInterval seconds, CGFloat damping, void (^set)(void), void (^done)(void)) {
    if (CLDTheme.shared.design == CLDDesignMaterial) { CLDSpringRun(spring, set, done); return; }
    UIViewAnimationOptions o = UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction;
    void (^end)(BOOL) = done ? ^(__unused BOOL f) { done(); } : nil;
    if (damping < 1) [UIView animateWithDuration:seconds delay:0 usingSpringWithDamping:damping initialSpringVelocity:0 options:o animations:set completion:end];
    else [UIView animateWithDuration:seconds delay:0 options:o animations:set completion:end];
}

@interface CLDMenuClock : NSObject
@end
@implementation CLDMenuClock {
    @public
    __weak NSObject *_owner;
    NSString *_key;
    CFTimeInterval _start, _seconds;
    void (^_step)(CGFloat);
    void (^_done)(void);
    CADisplayLink *_link;
}
- (void)tick:(CADisplayLink *)l {
    if (!_owner) { [self stop]; return; }
    CGFloat x = _seconds <= 0 ? 1 : (l.targetTimestamp - _start) / _seconds;
    x = MAX(0, MIN(1, x));
    void (^step)(CGFloat) = _step;
    void (^done)(void) = _done;
    if (x >= 1) {
        NSObject *o = _owner;
        NSMutableDictionary *all = objc_getAssociatedObject(o, &kCurves);
        if (all[_key] == self) [all removeObjectForKey:_key];
        [self stop];
        if (step) step(1);
        if (done) done();
        return;
    }
    if (step) step(x);
}
- (void)stop { [_link invalidate]; _link = nil; _step = nil; _done = nil; }
@end

void CLDMotionStop(NSObject *owner, NSString *key) {
    NSMutableDictionary *all = objc_getAssociatedObject(owner, &kCurves);
    id c = all[key];
    [all removeObjectForKey:key];
    [c stop];
}
static NSMutableDictionary *CLDRunning(NSObject *owner) {
    NSMutableDictionary *all = objc_getAssociatedObject(owner, &kCurves);
    if (!all) {
        all = [NSMutableDictionary dictionary];
        objc_setAssociatedObject(owner, &kCurves, all, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return all;
}

const CGFloat CLDSpringOwnSpeed = CGFLOAT_MAX;
@interface CLDMenuSpring : NSObject
@end
@implementation CLDMenuSpring {
    @public
    __weak NSObject *_owner;
    NSString *_key;
    double _off, _speed, _to, _w, _z, _near;   // how far from the end, units a second, the end, √stiffness, the damping ratio
    CFTimeInterval _at;
    void (^_step)(CGFloat);
    void (^_done)(void);
    CADisplayLink *_link;
}
// the damped oscillator's own solution over the time since the last frame, so a dropped frame changes nothing
- (void)move:(double)t {
    double x = _off, v = _speed, e = exp(-_z * _w * t);
    if (_z < 1) {
        double d = _w * sqrt(1 - _z * _z), b = (v + _z * _w * x) / d, c = cos(d * t), s = sin(d * t);
        _off = e * (x * c + b * s);
        _speed = e * ((b * d - _z * _w * x) * c - (x * d + _z * _w * b) * s);
    } else {
        double b = v + _w * x;
        _off = e * (x + b * t);
        _speed = e * (b - _w * (x + b * t));
    }
}
- (void)tick:(CADisplayLink *)l {
    NSObject *o = _owner;
    if (!o) { [self stop]; return; }
    double t = l.targetTimestamp - _at;
    if (t > 0) { _at = l.targetTimestamp; [self move:MIN(t, 0.1)]; }
    void (^step)(CGFloat) = _step;
    if (fabs(_off) > _near || fabs(_speed) > _near * 60) { if (step) step(_to + _off); return; }
    void (^done)(void) = _done;
    double end = _to;
    NSMutableDictionary *all = objc_getAssociatedObject(o, &kCurves);
    if (all[_key] == self) [all removeObjectForKey:_key];
    [self stop];
    if (step) step(end);
    if (done) done();
}
- (void)stop { [_link invalidate]; _link = nil; _step = nil; _done = nil; }
@end

void CLDSpringTo(NSObject *owner, NSString *key, CLDSpringKind spring, CGFloat now, CGFloat to, void (^step)(CGFloat), void (^done)(void)) {
    CLDSpringToAt(owner, key, spring, now, to, CLDSpringOwnSpeed, step, done);
}
void CLDSpringToAt(NSObject *owner, NSString *key, CLDSpringKind spring, CGFloat now, CGFloat to, CGFloat speed, void (^step)(CGFloat), void (^done)(void)) {
    if (!owner) return;
    if (CLDMenuCalm() || UIAccessibilityIsReduceMotionEnabled()) {
        CLDMotionStop(owner, key);
        if (step) step(to);
        if (done) done();
        return;
    }
    id was = ((NSDictionary *)objc_getAssociatedObject(owner, &kCurves))[key];
    double from = now, v = speed == CLDSpringOwnSpeed ? 0 : speed;
    if ([was isKindOfClass:CLDMenuSpring.class]) {
        CLDMenuSpring *s = was;
        from = s->_to + s->_off;
        if (speed == CLDSpringOwnSpeed) v = s->_speed;
    }
    CLDMotionStop(owner, key);
    static const double K[6][2] = { { 0.6, 800 }, { 0.8, 380 }, { 0.8, 200 }, { 1, 3800 }, { 1, 1600 }, { 1, 800 } };
    CLDMenuSpring *s = [CLDMenuSpring new];
    s->_owner = owner;
    s->_key = [key copy];
    s->_to = to;
    s->_off = from - to;
    s->_speed = v;
    s->_z = K[spring][0];
    s->_w = sqrt(K[spring][1]);
    s->_near = MAX(1e-4, 0.0015 * MAX(fabs(from - to), fabs(v) / s->_w));
    s->_at = CACurrentMediaTime();
    s->_step = [step copy];
    s->_done = [done copy];
    s->_link = [CADisplayLink displayLinkWithTarget:s selector:@selector(tick:)];
    if (@available(iOS 15.0, *)) s->_link.preferredFrameRateRange = CAFrameRateRangeMake(60, 120, 120);
    CLDRunning(owner)[key] = s;
    [s->_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}
CGFloat CLDPageSide(CGFloat width, CGFloat usual) { return width > 640 + usual * 2 ? floor((width - 640) / 2) : usual; }
void CLDMotionRun(NSObject *owner, NSString *key, CFTimeInterval seconds, void (^step)(CGFloat), void (^done)(void)) {
    if (!owner) return;
    CLDMotionStop(owner, key);
    CLDMenuClock *c = [CLDMenuClock new];
    c->_owner = owner;
    c->_key = [key copy];
    c->_seconds = seconds;
    c->_start = CACurrentMediaTime();
    c->_step = [step copy];
    c->_done = [done copy];
    c->_link = [CADisplayLink displayLinkWithTarget:c selector:@selector(tick:)];
    if (@available(iOS 15.0, *)) c->_link.preferredFrameRateRange = CAFrameRateRangeMake(60, 120, 120);
    CLDRunning(owner)[key] = c;
    [c->_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}
