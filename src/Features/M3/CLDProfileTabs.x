// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// Profile tabs with «Новый вид профиля» (feature.m3Profile; owner 0.42, photo 1): TikTok's row
// of tab icons sits on one rounded capsule, and the selected tab gets a tonal pill behind it
// that flows to the next tab with a spring when you switch. TikTok's 2 pt underline is hidden;
// its position still tells which tab is selected (TikTok moves it), so nothing of TikTok's
// tab logic is touched.
// Layout from the owner's dump (0.41): TTKProfileTabBarView → UIScrollView → tab buttons
// (TTKProfileTab*Button, 58–64 × 40) + the underline UIView (48 × 2).
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDSettings.h"
#import "CLDM3Motion.h"
#import "CLDTheme.h"
#import "CLDRegistry.h"
#import "CLDLoc.h"
UIColor *CLDRoleColor(NSString *role, BOOL dark);   // CLDAccentTint.x
// 21.12 («Небо 02», 3.5 Д): «Акцент профиля» (ui.colors role profile) leads the profile's accent while set
static UIColor *CLDProfileAccentNow(void) {
    BOOL dark = UIScreen.mainScreen.traitCollection.userInterfaceStyle != UIUserInterfaceStyleLight;
    return CLDRoleColor(@"profile", dark) ?: CLDTheme.shared.accentBright;
}

static const void *kCapsuleKey = &kCapsuleKey;
static const void *kPillKey = &kPillKey;

static BOOL CLDProfileTabsOn(void) { return [CLDSettings.shared boolForKey:@"feature.m3Profile"]; }

static UIColor *CLDTabTone(CGFloat alpha) {
    return [CLDProfileAccentNow() colorWithAlphaComponent:alpha];
}

// 24.12 (Saved 338110: «пропала наша старая обводка-капсула тут»): the capsule and its pill are for every look again; the
// line Material 3 had here from 2.1.183 is gone.
static const void *kVeiledKey = &kVeiledKey;
static BOOL gInTabs = NO;   // our own moves come back through the frame hook below
static void CLDVeil(UIView *v, BOOL on) {
    if (!v || (!on && !objc_getAssociatedObject(v, kVeiledKey))) return;
    objc_setAssociatedObject(v, kVeiledKey, on ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CGFloat a = on ? 0 : 1;
    if (v.alpha != a) v.alpha = a;
}

static void CLDStyleProfileTabs(UIView *bar) {
    UIScrollView *sv = nil;
    for (UIView *v in bar.subviews) if ([v isKindOfClass:UIScrollView.class]) { sv = (UIScrollView *)v; break; }
    UIView *capsule = objc_getAssociatedObject(bar, kCapsuleKey), *pill = objc_getAssociatedObject(bar, kPillKey);
    // 0.61 (owner's photo: the tab capsule sat right on the grid): the whole bar a few points up.
    // 2.1.79 (owner: «таббар с вкладками в профиле сдвинь вниз чуть»): back to TikTok's own place (it was 4 pt up)
    CGAffineTransform lift = CGAffineTransformIdentity;
    if (!CGAffineTransformEqualToTransform(bar.transform, lift)) bar.transform = lift;
    if (!sv || !CLDProfileTabsOn()) {
        [capsule removeFromSuperview]; [pill removeFromSuperview];
        for (UIView *v in sv.subviews) CLDVeil(v, NO);   // TikTok's own line back
        return;
    }
    NSMutableArray<UIView *> *buttons = [NSMutableArray array];
    UIView *underline = nil;
    for (UIView *v in sv.subviews) {
        if (v == capsule || v == pill) continue;
        NSString *n = NSStringFromClass(v.class);
        if ([n hasPrefix:@"TTKProfileTab"] && [n hasSuffix:@"Button"]) [buttons addObject:v];
        else if (v.bounds.size.height <= 3 && v.bounds.size.width >= 20) underline = v;
    }
    if (buttons.count < 2) return;
    CGRect all = CGRectNull;
    for (UIView *b in buttons) all = CGRectUnion(all, b.frame);
    if (!capsule) {
        capsule = [UIView new];
        capsule.userInteractionEnabled = NO;
        capsule.layer.cornerCurve = kCACornerCurveContinuous;
        objc_setAssociatedObject(bar, kCapsuleKey, capsule, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        pill = [UIView new];
        pill.userInteractionEnabled = NO;
        pill.layer.cornerCurve = kCACornerCurveContinuous;
        objc_setAssociatedObject(bar, kPillKey, pill, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    CGFloat h = MIN(all.size.height, 40);
    if (capsule.superview != sv) [sv insertSubview:capsule atIndex:0];
    if (pill.superview != sv) [sv insertSubview:pill aboveSubview:capsule];
    capsule.frame = CGRectMake(CGRectGetMinX(all) - 6, CGRectGetMidY(all) - h / 2, all.size.width + 12, h);
    capsule.layer.cornerRadius = h / 2;
    capsule.backgroundColor = CLDTabTone(0.10);
    pill.backgroundColor = CLDTabTone(0.26);
    CLDVeil(underline, YES);
    // The selected tab: the button under TikTok's (now invisible) underline. 2.1.67 (owner: swipes on a profile jerk): while
    // a swipe drags the underline between two tabs, the pill follows it there, part way between the two buttons, instead
    // of starting a new 0.42 s flow each time the nearer button changed mid-swipe.
    [buttons sortUsingComparator:^NSComparisonResult(UIView *a, UIView *b) { return [@(CGRectGetMidX(a.frame)) compare:@(CGRectGetMidX(b.frame))]; }];
    CGRect selRect = buttons.firstObject.frame;
    if (underline) {
        CGFloat mx = CGRectGetMidX(underline.frame);
        UIView *left = buttons.firstObject, *right = buttons.lastObject;
        for (UIView *b in buttons) {
            if (CGRectGetMidX(b.frame) <= mx) left = b;
            if (CGRectGetMidX(b.frame) >= mx) { right = b; break; }
        }
        CGFloat a = CGRectGetMidX(left.frame), b = CGRectGetMidX(right.frame);
        CGFloat t = b - a > 1 ? MAX(0, MIN(1, (mx - a) / (b - a))) : 0;
        CGRect l = left.frame, r = right.frame;
        selRect = CGRectMake(l.origin.x + (r.origin.x - l.origin.x) * t, l.origin.y, l.size.width + (r.size.width - l.size.width) * t, l.size.height);
    }
    CGRect target = CGRectInset(CGRectMake(selRect.origin.x, CGRectGetMinY(capsule.frame), selRect.size.width, h), -2, 3);
    pill.layer.cornerRadius = target.size.height / 2;
    if (CGRectIsEmpty(pill.frame)) { pill.frame = target; return; }
    if (CGRectEqualToRect(pill.frame, target)) return;
    // A jump of a tab or more with no animation of TikTok's around it (a tap): the pill flows there by itself.
    // Anything else (a drag, or TikTok's own animated move, which the pill joins) follows the underline as it is.
    BOOL jump = fabs(CGRectGetMidX(pill.frame) - CGRectGetMidX(target)) > selRect.size.width * 0.6 && UIView.inheritedAnimationDuration <= 0;
    if (!jump || CLDMenuCalm()) { [pill.layer removeAllAnimations]; pill.frame = target; return; }
    CGRect from = pill.frame, span = CGRectUnion(from, target);
    [UIView animateKeyframesWithDuration:0.42 delay:0 options:UIViewKeyframeAnimationOptionBeginFromCurrentState animations:^{
        [UIView addKeyframeWithRelativeStartTime:0 relativeDuration:0.45 animations:^{ pill.frame = span; }];
        [UIView addKeyframeWithRelativeStartTime:0.45 relativeDuration:0.55 animations:^{ pill.frame = target; }];
    } completion:nil];
}

static void CLDProfileTabsLook(UIView *bar) {
    if (gInTabs) return;
    gInTabs = YES;
    @try { CLDStyleProfileTabs(bar); } @catch (__unused NSException *e) {}
    gInTabs = NO;
}

%hook TTKProfileTabBarView
- (void)layoutSubviews {
    %orig;
    CLDProfileTabsLook((UIView *)self);
}
- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    %orig;
    CLDProfileTabsLook((UIView *)self);
}
%end

// The underline moves on a tab switch without a layout pass of the bar: follow its moves.
%hook UIView
- (void)setFrame:(CGRect)frame {
    %orig;
    if (frame.size.height > 3 || frame.size.height <= 0) return;
    UIView *sv = ((UIView *)self).superview;
    UIView *bar = sv.superview;
    if (![sv isKindOfClass:UIScrollView.class] || !objc_getAssociatedObject(bar, kPillKey)) return;
    CLDProfileTabsLook(bar);
}
%end

// 2.1.1 version gate: a revoked version installs none of these hooks (explicit %ctor instead of Logos auto-init).
BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    %init;
}
