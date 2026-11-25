// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// «Против укачивания» (fun.motionCues, owner 0.84: «как на айфонах — появляются точки, двигаются в
// зависимости от движения, подстраивают цвет под то, где они»).
//
// Like iOS 18's Vehicle Motion Cues: two columns of dots along the left and right edges. The phone's
// accelerometer (CoreMotion userAcceleration: the push of the car, gravity removed) moves them the way
// the body feels it — braking slides them forward, a turn slides them sideways — on a damped spring,
// so they glide and settle. Each dot is drawn in DIFFERENCE blend: light over dark parts of the
// screen, dark over light ones, always visible. They sit in their own window that takes no touches.
#import <UIKit/UIKit.h>
#import <CoreMotion/CoreMotion.h>
#import "CLDSettings.h"

@interface CLDCuesWindow : UIWindow
@end
@implementation CLDCuesWindow
- (UIView *)hitTest:(CGPoint)p withEvent:(UIEvent *)e { return nil; }   // never takes a touch
@end

@interface CLDMotionCues : NSObject
+ (instancetype)shared;
- (void)sync;
@end

@implementation CLDMotionCues {
    CLDCuesWindow *_win;
    NSMutableArray<CALayer *> *_dots;
    NSMutableArray<NSValue *> *_home;
    CMMotionManager *_mm;
    CADisplayLink *_link;
    CGPoint _off, _vel;
    CGPoint _push;   // low-passed felt push: x sideways, y forward (g)
    CFTimeInterval _last;
}
+ (instancetype)shared { static CLDMotionCues *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [self new]; }); return s; }

- (UIWindowScene *)scene {
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes)
        if ([sc isKindOfClass:UIWindowScene.class] && sc.activationState == UISceneActivationStateForegroundActive) return (UIWindowScene *)sc;
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) if ([sc isKindOfClass:UIWindowScene.class]) return (UIWindowScene *)sc;
    return nil;
}

- (void)start {
    if (_win) return;
    UIWindowScene *sc = [self scene];
    if (!sc) return;
    _win = [[CLDCuesWindow alloc] initWithWindowScene:sc];
    _win.windowLevel = UIWindowLevelAlert + 5;
    _win.userInteractionEnabled = NO;
    _win.backgroundColor = UIColor.clearColor;
    _win.rootViewController = [UIViewController new];
    _win.rootViewController.view.backgroundColor = UIColor.clearColor;
    _win.rootViewController.view.userInteractionEnabled = NO;
    _win.hidden = NO;
    CGSize S = _win.bounds.size;
    _dots = [NSMutableArray array];
    _home = [NSMutableArray array];
    // Two columns per side, staggered, 9 rows from 18 % to 82 % of the height.
    for (int side = 0; side < 2; side++) for (int col = 0; col < 2; col++) for (int row = 0; row < 9; row++) {
        CGFloat x = side == 0 ? 14 + col * 18 : S.width - 14 - col * 18;
        CGFloat y = S.height * (0.18 + 0.08 * row) + (col ? S.height * 0.04 : 0);
        if (y > S.height * 0.86) continue;
        CALayer *d = [CALayer layer];
        d.bounds = CGRectMake(0, 0, 9, 9);
        d.cornerRadius = 4.5;
        d.backgroundColor = UIColor.whiteColor.CGColor;
        d.compositingFilter = @"differenceBlendMode";   // light on dark, dark on light
        d.opacity = 0.9;
        d.position = CGPointMake(x, y);
        [_win.rootViewController.view.layer addSublayer:d];
        [_dots addObject:d];
        [_home addObject:[NSValue valueWithCGPoint:CGPointMake(x, y)]];
    }
    if (!_mm) _mm = [CMMotionManager new];
    if (_mm.deviceMotionAvailable) { _mm.deviceMotionUpdateInterval = 1.0 / 60; [_mm startDeviceMotionUpdates]; }
    _off = _vel = _push = CGPointZero;
    _last = 0;
    _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(step:)];
    if (@available(iOS 15.0, *)) _link.preferredFrameRateRange = CAFrameRateRangeMake(30, 60, 60);
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

- (void)stop {
    [_link invalidate]; _link = nil;
    [_mm stopDeviceMotionUpdates];
    _win.hidden = YES; _win = nil;
    _dots = nil; _home = nil;
}

// 2.1.6 (owner: «точки против укачивания должны повторять логику и физику как у айфонов»). As in iOS 18's Vehicle
// Motion Cues the dots show the push the body feels: the car speeds up — they slide back (down the screen); it brakes —
// forward (up); a turn — outward, away from its centre. CoreMotion's userAcceleration already points along that felt push
// (its sign is the reverse of the motion). The car's forward / sideways directions are found from gravity, whatever the
// phone's tilt: the screen's top and the phone's back, laid flat into the horizontal plane, are «forward», the screen's
// right edge is «sideways» (the old code read raw device axes, so a phone held upright saw braking as nothing, and both
// directions were reversed). A short low-pass keeps hand jitter out; a near-critically damped spring carries the dots,
// and a stronger push swells them a little.
typedef struct { double x, y, z; } CLDV3;
static CLDV3 CLDV(double x, double y, double z) { return (CLDV3){ x, y, z }; }
static double CLDDot(CLDV3 a, CLDV3 b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
static CLDV3 CLDFlat(CLDV3 v, CLDV3 g) { double k = CLDDot(v, g); return CLDV(v.x - k * g.x, v.y - k * g.y, v.z - k * g.z); }
static CLDV3 CLDNorm(CLDV3 v) { double n = sqrt(CLDDot(v, v)); return n > 1e-6 ? CLDV(v.x / n, v.y / n, v.z / n) : CLDV(0, 0, 0); }

- (void)step:(CADisplayLink *)l {
    CFTimeInterval now = l.timestamp, dt = _last ? MIN(now - _last, 1.0 / 20) : 1.0 / 60;
    _last = now;
    CMDeviceMotion *m = _mm.deviceMotion;
    double fwd = 0, side = 0;
    if (m) {
        CLDV3 g = CLDNorm(CLDV(m.gravity.x, m.gravity.y, m.gravity.z));
        CLDV3 u = CLDV(m.userAcceleration.x, m.userAcceleration.y, m.userAcceleration.z);
        CLDV3 top = CLDFlat(CLDV(0, 1, 0), g), back = CLDFlat(CLDV(0, 0, -1), g);
        CLDV3 F = CLDNorm(CLDV(top.x + back.x, top.y + back.y, top.z + back.z));
        CLDV3 R = CLDNorm(CLDFlat(CLDV(1, 0, 0), g));
        fwd = CLDDot(u, F);    // felt push towards the screen's top (forward), in g
        side = CLDDot(u, R);   // felt push towards the screen's right, in g
        if (fabs(fwd) < 0.012) fwd = 0;   // a still hand / a smooth road: the dots rest
        if (fabs(side) < 0.012) side = 0;
    }
    double lp = MIN(1.0, dt / 0.16);
    _push.x += (side - _push.x) * lp;
    _push.y += (fwd - _push.y) * lp;
    // Screen points: up for a forward push, outward (left / right) for a sideways one.
    CGPoint target = CGPointMake(MAX(-38, MIN(38, _push.x * 380)), MAX(-80, MIN(80, -_push.y * 560)));
    const CGFloat k = 34, c = 2 * sqrt(34) * 0.92;
    _vel.x += ((target.x - _off.x) * k - _vel.x * c) * dt;
    _vel.y += ((target.y - _off.y) * k - _vel.y * c) * dt;
    _off.x += _vel.x * dt;
    _off.y += _vel.y * dt;
    CGFloat swell = 1 + MIN(0.3, hypot(_off.x / 38, _off.y / 80) * 0.3);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    for (NSUInteger i = 0; i < _dots.count; i++) {
        CGPoint h = _home[i].CGPointValue;
        _dots[i].position = CGPointMake(h.x + _off.x, h.y + _off.y);
        _dots[i].transform = CATransform3DMakeScale(swell, swell, 1);
    }
    [CATransaction commit];
}

- (void)sync {
    BOOL on = [CLDSettings.shared boolForKey:@"fun.motionCues"] && UIApplication.sharedApplication.applicationState != UIApplicationStateBackground;
    if (on) [self start]; else [self stop];
}
@end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;   // 2.1.1 version gate: a revoked version installs nothing
    dispatch_async(dispatch_get_main_queue(), ^{
        [CLDMotionCues.shared sync];
        for (NSString *n in @[CLDSettingsDidChangeNotification, UIApplicationDidBecomeActiveNotification, UIApplicationDidEnterBackgroundNotification])
            [NSNotificationCenter.defaultCenter addObserverForName:n object:nil queue:NSOperationQueue.mainQueue
                                                        usingBlock:^(__unused NSNotification *x) { [CLDMotionCues.shared sync]; }];
    });
}
