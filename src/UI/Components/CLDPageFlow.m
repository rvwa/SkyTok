// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDPageFlow.h"
#import "CLDM3Motion.h"
#import "CLDRowView.h"
#import "CLDSurfaceView.h"

@interface CLDFlowOne : NSObject {
@public
    UIView *view;
    CGRect at;
}
@end
@implementation CLDFlowOne
@end

static CASpringAnimation *CLDFlowSpring(NSString *path, CGFloat stiffness, CGFloat ratio, CGFloat from, CGFloat to) {
    CASpringAnimation *a = [CASpringAnimation animationWithKeyPath:path];
    a.stiffness = stiffness;
    a.damping = 2 * ratio * sqrt(stiffness);
    a.fromValue = @(from);
    a.toValue = @(to);
    a.duration = a.settlingDuration;
    return a;
}
static NSString *CLDFlowName(UIView *v) {
    if ([v isKindOfClass:CLDRowView.class]) {
        CLDRowView *r = (CLDRowView *)v;
        return r.titleText.length ? r.titleText : [@"picture " stringByAppendingString:NSStringFromClass(r.below.class) ?: @""];
    }
    for (UIView *s in v.subviews) if ([s isKindOfClass:UILabel.class]) return [@"words " stringByAppendingString:((UILabel *)s).text ?: @""];
    return [@"view " stringByAppendingString:NSStringFromClass(v.class) ?: @""];
}
// every row of the page's cards and whatever stands between the cards, from the top
static void CLDFlowEach(UIStackView *stack, void (^each)(UIView *v)) {
    for (UIView *v in stack.arrangedSubviews) {
        if (v.hidden) continue;
        UIStackView *rows = nil;
        if ([v isKindOfClass:CLDSurfaceView.class])
            for (UIView *s in ((CLDSurfaceView *)v).contentView.subviews) if ([s isKindOfClass:UIStackView.class]) { rows = (UIStackView *)s; break; }
        if (!rows.arrangedSubviews.count) { each(v); continue; }
        for (UIView *r in rows.arrangedSubviews) if (!r.hidden) each(r);
    }
}
static CGRect CLDFlowPlace(UIView *v, UIView *stack) {
    CGSize s = v.bounds.size;
    CGRect r = [v.superview convertRect:CGRectMake(v.center.x - s.width / 2, v.center.y - s.height / 2, s.width, s.height) toView:stack];
    CALayer *now = v.layer.presentationLayer;   // still on its way from the time before
    if (now) r.origin.y += now.position.y - v.layer.position.y;
    return r;
}

@implementation CLDPageFlow {
    __weak UIStackView *_stack;
    NSArray<NSString *> *_order;
    NSDictionary<NSString *, CLDFlowOne *> *_was;
}
+ (NSDictionary<NSString *, CLDFlowOne *> *)read:(UIStackView *)stack order:(NSArray<NSString *> **)order {
    NSMutableDictionary<NSString *, CLDFlowOne *> *all = [NSMutableDictionary dictionary];
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    CLDFlowEach(stack, ^(UIView *v) {
        NSString *base = CLDFlowName(v), *name = base;
        for (int n = 2; all[name]; n++) name = [NSString stringWithFormat:@"%@ #%d", base, n];
        CLDFlowOne *o = [CLDFlowOne new];
        o->view = v;
        o->at = CLDFlowPlace(v, stack);
        all[name] = o;
        [names addObject:name];
    });
    *order = names;
    return all;
}
+ (instancetype)of:(UIStackView *)stack {
    if (!stack.window) return nil;
    CLDPageFlow *f = [self new];
    f->_stack = stack;
    NSArray *order = nil;
    f->_was = [self read:stack order:&order];
    f->_order = order;
    return f;
}
- (BOOL)run {
    UIStackView *stack = _stack;
    if (!stack.window) return NO;
    NSArray<NSString *> *order = nil;
    NSDictionary<NSString *, CLDFlowOne *> *is = [CLDPageFlow read:stack order:&order];
    NSUInteger same = 0, came = 0, gone = 0;
    BOOL moved = NO;
    for (NSString *name in order) {
        CLDFlowOne *old = _was[name], *one = is[name];
        if (!old) { came++; continue; }
        same++;
        if (fabs(old->at.origin.y - one->at.origin.y) > 0.5) moved = YES;
        if ([one->view isKindOfClass:CLDRowView.class] && [old->view isKindOfClass:CLDRowView.class]) [(CLDRowView *)one->view cornersFrom:(CLDRowView *)old->view];
    }
    for (NSString *name in _order) if (!is[name]) gone++;
    if ((!came && !gone && !moved) || same < came + gone) return NO;
    CGRect seen = CGRectInset([stack.window convertRect:stack.window.bounds toView:stack], 0, -40);
    for (NSString *name in order) {
        CLDFlowOne *old = _was[name], *one = is[name];
        CALayer *l = one->view.layer;
        if (old) {
            CGFloat from = old->at.origin.y - one->at.origin.y;
            if (fabs(from) < 0.5 || !(CGRectIntersectsRect(seen, one->at) || CGRectIntersectsRect(seen, old->at))) continue;
            CASpringAnimation *a = CLDFlowSpring(@"position.y", 380, 0.8, from, 0);
            a.additive = YES;
            [l addAnimation:a forKey:@"cld.flow"];
        } else if (CGRectIntersectsRect(seen, one->at)) {
            CASpringAnimation *a = CLDFlowSpring(@"position.y", 380, 0.8, -12, 0);
            a.additive = YES;
            [l addAnimation:a forKey:@"cld.flow"];
            [l addAnimation:CLDFlowSpring(@"transform.scale", 380, 0.8, 0.92, 1) forKey:@"cld.flowSize"];
            [l addAnimation:CLDFlowSpring(@"opacity", 800, 1, 0, 1) forKey:@"cld.flowInk"];
        }
    }
    for (NSString *name in _order) {
        CLDFlowOne *old = _was[name];
        UIView *v = old->view;
        if (is[name] || v.window || !CGRectIntersectsRect(seen, old->at)) continue;
        [v removeFromSuperview];
        v.transform = CGAffineTransformIdentity;
        v.translatesAutoresizingMaskIntoConstraints = YES;
        v.userInteractionEnabled = NO;
        v.accessibilityElementsHidden = YES;
        [stack insertSubview:v atIndex:0];   // under the rows that close up over it
        v.frame = old->at;
        CLDSpringRun(CLDSpringEffect, ^{ v.alpha = 0; v.transform = CGAffineTransformMakeScale(0.94, 0.94); }, ^{ [v removeFromSuperview]; });
    }
    return YES;
}
+ (void)trail:(UIStackView *)stack by:(CGFloat)side {
    if (!stack.window) return;
    CGRect seen = [stack.window convertRect:stack.window.bounds toView:stack];
    __block NSInteger n = 0;
    CLDFlowEach(stack, ^(UIView *v) {
        if (!CGRectIntersectsRect(seen, CLDFlowPlace(v, stack))) return;
        CGFloat far = 5 * MIN(n, 9);
        n++;
        if (far < 1) return;
        CASpringAnimation *a = CLDFlowSpring(@"position.x", 380, 0.8, far * side, 0);
        a.additive = YES;
        [v.layer addAnimation:a forKey:@"cld.trail"];
    });
}
@end
