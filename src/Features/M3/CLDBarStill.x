// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// The tab bar goes out where it stands. 23.12 (owner: «таббар иногда уезжает вниз вместо того, чтобы пропасть»).
//
// Opening a video from a grid, a story or an avatar, TikTok hides the real bar and shows a picture of it over the transition
// (TTKTransitionTabBarSnapshotHelper, one door for some thirty transitions). Unless a screen answers
// zoomTransitionWantsTabBarAnimation with NO, that picture is driven down past the screen's foot, and up again on the way
// back. The picture is handed over in a plate that keeps its height on the screen: how far down it was sent becomes how
// see-through it is. Sideways trips (a page sliding in) stay TikTok's.
//
// VERIFY ON DEVICE: a video opened from the profile's grid and closed by a swipe, a story, an enlarged avatar.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDLogger.h"

@interface CLDStillBar : UIView
@end

@implementation CLDStillBar {
    CGFloat _down;       // how far below its place the frame was asked to be
    CGFloat _downT;      // the same, asked for by a transform
    CGFloat _wanted;     // the alpha TikTok gave it
    BOOL _framing;       // a centre set on the way through setFrame: is not a move of its own
}
+ (instancetype)over:(UIView *)picture {
    CLDStillBar *s = [[self alloc] initWithFrame:picture.frame];
    s.userInteractionEnabled = NO;
    picture.frame = s.bounds;
    picture.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [s addSubview:picture];
    return s;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        _wanted = 1;
        [super setAlpha:1];   // the frame may have been set before there was an alpha to go by
    }
    return self;
}
- (CGFloat)rest:(CGFloat)h {
    UIView *in = self.superview;
    CGFloat foot = in.bounds.size.height > h * 2 ? in.bounds.size.height : UIScreen.mainScreen.bounds.size.height;
    return foot - h;
}
- (void)tone {
    CGFloat h = MAX(1, self.bounds.size.height), left = MAX(0, MIN(1, 1 - (_down + _downT) / h)), to = _wanted * left;
    if (fabs(super.alpha - to) < 0.004) return;
    // led by a finger: step by step with it. In a transition of its own: gone at once, not over the whole of it
    if (UIView.inheritedAnimationDuration > 0.16) {
        [UIView animateWithDuration:0.16 delay:0
                            options:UIViewAnimationOptionOverrideInheritedDuration | UIViewAnimationOptionOverrideInheritedCurve
                                  | UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionCurveEaseOut
                         animations:^{ [super setAlpha:to]; } completion:nil];
    } else [super setAlpha:to];
}
- (void)setFrame:(CGRect)f {
    CGFloat rest = [self rest:f.size.height];
    _down = f.size.height > 1 ? MAX(0, CGRectGetMinY(f) - rest) : 0;
    if (_down > 0.5) f.origin.y = rest; else _down = 0;
    _framing = YES;
    [super setFrame:f];
    _framing = NO;
    [self tone];
}
- (void)setCenter:(CGPoint)c {
    if (_framing) { [super setCenter:c]; return; }
    CGFloat h = self.bounds.size.height, rest = [self rest:h] + h / 2;
    _down = h > 1 ? MAX(0, c.y - rest) : 0;
    if (_down > 0.5) c.y = rest; else _down = 0;
    [super setCenter:c];
    [self tone];
}
- (void)setTransform:(CGAffineTransform)t {
    BOOL moved = t.a == 1 && t.b == 0 && t.c == 0 && t.d == 1 && t.ty > 0.5;
    _downT = moved ? t.ty : 0;
    if (moved) t.ty = 0;
    [super setTransform:t];
    [self tone];
}
- (void)setAlpha:(CGFloat)a { _wanted = a; [self tone]; }
- (CGFloat)alpha { return _wanted; }
@end

%group BarStill
%hook TTKTransitionTabBarSnapshotHelper
+ (id)snapshotVisibleTabBarFor:(id)bar {
    UIView *v = %orig;
    @try {
        if ([v isKindOfClass:UIView.class] && ![v isKindOfClass:CLDStillBar.class] && !v.superview && v.bounds.size.height > 1) return [CLDStillBar over:v];
    } @catch (__unused NSException *e) {}
    return v;
}
%end

// The real bar, should the system itself take it down past the screen's foot inside an animation: it leaves its place at once,
// and coming back it lights up where it stands.
%hook TTKTabBar
- (void)setFrame:(CGRect)f {
    UIView *bar = (UIView *)self;
    CGRect was = bar.frame;
    %orig;
    if (UIView.inheritedAnimationDuration <= 0 || !bar.window || !bar.superview) return;
    CGFloat foot = bar.superview.bounds.size.height, h = f.size.height;
    if (h < 20 || foot < h * 3 || fabs(f.origin.x - was.origin.x) > 1 || fabs(f.size.height - was.size.height) > 40) return;
    BOOL off = CGRectGetMinY(f) > foot - 4, wasOff = CGRectGetMinY(was) > foot - 4;
    if (off == wasOff) return;
    for (NSString *key in [bar.layer.animationKeys copy])
        if ([key hasPrefix:@"position"]) [bar.layer removeAnimationForKey:key];
    CLDLog(@"tab bar: the system slid it %@, stopped", off ? @"down" : @"up");
    if (off) return;
    CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"opacity"];
    a.fromValue = @0;
    a.duration = 0.16;
    a.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    [bar.layer addAnimation:a forKey:@"cld.barBack"];
}
%end
%end

void CLDBarStillInit(void) {
    if (!objc_getClass("TTKTabBar")) return;
    %init(BarStill);
}
