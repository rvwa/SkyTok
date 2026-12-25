// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// 25.12 (owner, Saved 338252: «добавь также анимацию открытия мода меню»). The old one ran from -viewWillAppear: of a menu that
// was presented without animation, before its view was in the window, where UIKit ends an animation at once. This one is a
// transition of the presentation itself.
// Material 3 (Google's transition patterns): a row that opens a page is a container that grows into it («container
// transform»); a page called by a gesture comes along the y axis («enter and exit»); with Reduce Motion both are a fade.
// Glass and Nothing keep the way they had: out of the middle of the screen.
#import "CLDMenuTurn.h"
#import "CLDM3Motion.h"
#import "CLDTheme.h"
#import <objc/runtime.h>

CGFloat CLDScreenCornerRadius(void) {
    CGFloat r = -1;
    @try { id v = [UIScreen.mainScreen valueForKey:@"_displayCornerRadius"]; if ([v respondsToSelector:@selector(doubleValue)]) r = [v doubleValue]; }
    @catch (__unused NSException *e) {}
    if (r >= 0) return r;
    UIWindow *w = UIApplication.sharedApplication.windows.firstObject;
    return w.safeAreaInsets.bottom > 0 ? 39 : 0;
}

@interface CLDMenuWay : NSObject <UIViewControllerAnimatedTransitioning>
@property (nonatomic) BOOL closing;
@property (nonatomic, weak) UIView *source;
@end

@implementation CLDMenuTurn {
    __weak UIView *_source;
}
static char kTurn;
static BOOL Seen(UIView *v) {
    UIWindow *w = v.window;
    if (!w || v.hidden || v.bounds.size.width < 40 || v.bounds.size.height < 20) return NO;
    return CGRectContainsRect(CGRectInset(w.bounds, -1, -1), [v convertRect:v.bounds toView:w]);
}
+ (void)on:(UIViewController *)menu from:(UIView *)source {
    CLDMenuTurn *t = [CLDMenuTurn new];
    t->_source = source;
    objc_setAssociatedObject(menu, &kTurn, t, OBJC_ASSOCIATION_RETAIN_NONATOMIC);   // UIKit holds its delegate weakly
    menu.transitioningDelegate = t;
}
+ (BOOL)growsOutOfRow:(UIViewController *)menu {
    CLDMenuTurn *t = objc_getAssociatedObject(menu, &kTurn);
    return CLDTheme.shared.design == CLDDesignMaterial && !CLDMenuCalm() && Seen(t->_source);
}
- (id<UIViewControllerAnimatedTransitioning>)way:(BOOL)closing {
    CLDMenuWay *w = [CLDMenuWay new];
    w.closing = closing;
    w.source = _source;
    return w;
}
- (id<UIViewControllerAnimatedTransitioning>)animationControllerForPresentedController:(__unused UIViewController *)a presentingController:(__unused UIViewController *)b
                                                                      sourceController:(__unused UIViewController *)c { return [self way:NO]; }
- (id<UIViewControllerAnimatedTransitioning>)animationControllerForDismissedController:(__unused UIViewController *)a { return [self way:YES]; }
@end

@implementation CLDMenuWay
- (NSTimeInterval)transitionDuration:(__unused id<UIViewControllerContextTransitioning>)c { return 0.3; }

static UIViewPropertyAnimator *Run(id<UITimingCurveProvider> curve, NSTimeInterval seconds, NSTimeInterval wait, void (^set)(void), void (^done)(void)) {
    UIViewPropertyAnimator *a = [[UIViewPropertyAnimator alloc] initWithDuration:seconds timingParameters:curve];
    a.interruptible = NO;
    [a addAnimations:set];
    if (done) [a addCompletion:^(__unused UIViewAnimatingPosition p) { done(); }];
    if (wait > 0) [a startAnimationAfterDelay:wait]; else [a startAnimation];
    return a;
}

- (void)animateTransition:(id<UIViewControllerContextTransitioning>)c {
    UIView *room = c.containerView;
    UIView *menu = [c viewForKey:self.closing ? UITransitionContextFromViewKey : UITransitionContextToViewKey];
    UIViewController *vc = [c viewControllerForKey:self.closing ? UITransitionContextFromViewControllerKey : UITransitionContextToViewControllerKey];
    if (!menu) menu = vc.view;
    if (!self.closing) {
        menu.frame = [c finalFrameForViewController:vc];
        [room addSubview:menu];
        [menu layoutIfNeeded];   // its cost before the first frame, not in the middle of the way
    }
    BOOL closing = self.closing, material = CLDTheme.shared.design == CLDDesignMaterial;
    __block BOOL told = NO;
    void (^end)(void) = ^{
        if (told) return;
        told = YES;
        [c completeTransition:!c.transitionWasCancelled];
    };
    UISpringTimingParameters *move = CLDSpringTiming(CLDSpringDefault, CGVectorMake(0, 0));
    if (material && UIAccessibilityIsReduceMotionEnabled()) {
        if (!closing) menu.alpha = 0;
        Run(CLDCurveTiming(CLDCurveBoth), 0.2, 0, ^{ menu.alpha = closing ? 0 : 1; }, end);
        return;
    }
    if (!material) {
        CGFloat r = CLDScreenCornerRadius();
        menu.layer.cornerCurve = kCACornerCurveContinuous;
        menu.layer.masksToBounds = YES;
        menu.layer.cornerRadius = MAX(r, 34);
        if (closing) {
            [UIView animateWithDuration:0.28 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
                menu.alpha = 0;
                menu.transform = CGAffineTransformMakeScale(0.88, 0.88);
            } completion:^(__unused BOOL f) { end(); }];
            return;
        }
        menu.alpha = 0;
        menu.transform = CGAffineTransformMakeScale(0.86, 0.86);
        [CATransaction flush];
        // 2.1.4: the corners reach the screen's own with the growth, not after it (a square screen showed them round)
        [UIView animateWithDuration:0.32 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{ menu.layer.cornerRadius = r; } completion:nil];
        [UIView animateWithDuration:0.55 delay:0 usingSpringWithDamping:0.78 initialSpringVelocity:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{
            menu.alpha = 1;
            menu.transform = CGAffineTransformIdentity;
        } completion:^(__unused BOOL f) { menu.layer.cornerRadius = 0; menu.layer.masksToBounds = NO; end(); }];
        [self soon:end];
        return;
    }

    UIView *dim = [[UIView alloc] initWithFrame:room.bounds];
    dim.backgroundColor = UIColor.blackColor;
    dim.userInteractionEnabled = NO;
    dim.alpha = closing ? 0.32 : 0;
    [room insertSubview:dim belowSubview:menu];
    UIView *row = Seen(self.source) ? self.source : nil;
    CGFloat W = menu.bounds.size.width, H = menu.bounds.size.height, screen = CLDScreenCornerRadius();
    if (!row) {
        CGAffineTransform low = CGAffineTransformMakeTranslation(0, closing ? 48 : 72);
        if (closing) {
            Run(CLDCurveTiming(CLDCurveIn), 0.2, 0, ^{ menu.transform = low; menu.alpha = 0; dim.alpha = 0; }, ^{ [dim removeFromSuperview]; end(); });
            return;
        }
        menu.transform = low;
        menu.alpha = 0;
        [CATransaction flush];
        Run(CLDSpringTiming(CLDSpringSlowEffect, CGVectorMake(0, 0)), 0, 0, ^{ menu.alpha = 1; dim.alpha = 0.32; }, nil);
        Run(move, 0, 0, ^{ menu.transform = CGAffineTransformIdentity; }, ^{ [dim removeFromSuperview]; end(); });
        [self soon:end];
        return;
    }

    // the menu at the row's width, seen through a window of the row's size and corners
    CGRect at = [row convertRect:row.bounds toView:room];
    CGFloat s = at.size.width / MAX(1, W);
    CGAffineTransform small = CGAffineTransformMake(s, 0, 0, s, CGRectGetMinX(at) + s * W / 2 - menu.center.x, CGRectGetMinY(at) + s * H / 2 - menu.center.y);
    CGRect slit = CGRectMake(0, 0, W, at.size.height / s), whole = CGRectMake(0, 0, W, H);
    CGFloat round = MAX(4, row.layer.cornerRadius) / s;
    UIView *hole = [[UIView alloc] initWithFrame:closing ? whole : slit];
    hole.backgroundColor = UIColor.blackColor;
    hole.layer.cornerCurve = kCACornerCurveContinuous;
    hole.layer.cornerRadius = closing ? screen : round;
    menu.maskView = hole;
    if (closing) {
        Run(CLDCurveTiming(CLDCurveE), 0.32, 0, ^{
            menu.transform = small;
            hole.frame = slit;
            hole.layer.cornerRadius = round;
            dim.alpha = 0;
        }, ^{ [dim removeFromSuperview]; end(); });
        Run(CLDCurveTiming(CLDCurveBoth), 0.12, 0.13, ^{ menu.alpha = 0; }, nil);
        return;
    }
    menu.transform = small;
    menu.alpha = 0;
    [CATransaction flush];
    Run(CLDCurveTiming(CLDCurveBoth), 0.12, 0, ^{ menu.alpha = 1; }, nil);
    Run(CLDCurveTiming(CLDCurveBoth), 0.25, 0, ^{ dim.alpha = 0.32; }, nil);
    Run(move, 0, 0, ^{
        menu.transform = CGAffineTransformIdentity;
        hole.frame = whole;
        hole.layer.cornerRadius = screen;
    }, ^{ if (menu.maskView == hole) menu.maskView = nil; [dim removeFromSuperview]; end(); });
    [self soon:end];
}
// The menu takes touches while the spring still settles.
- (void)soon:(void (^)(void))end {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.28 * NSEC_PER_SEC)), dispatch_get_main_queue(), end);
}
@end
