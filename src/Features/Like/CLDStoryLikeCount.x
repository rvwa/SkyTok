// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// «Счётчик лайков истории» (story.likeCount, on by default; 2.1.4). 2.1.54 (owner: «в историях должно не количество
// нажатий на лайк показываться, а сколько людей поставило лайк, и с отправкой то же самое»): under the story's heart
// stands how many people liked it, under its share button how many shared it (the story's own statistics, refreshed
// with the model and after a tap). Nothing shows while TikTok gives no number.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDSettings.h"
#import "CLDTheme.h"
#import "CLDSafeKV.h"

static const void *kLabelKey = &kLabelKey;

static BOOL CLDStoryCountOn(void) {
    id v = [CLDSettings.shared objectForKey:@"story.likeCount"];
    return !v || [v boolValue];
}

static NSString *CLDShortCount(long long n) {
    if (n >= 1000000) return [NSString stringWithFormat:@"%.1fM", n / 1e6];
    if (n >= 10000) return [NSString stringWithFormat:@"%.0fK", n / 1e3];
    if (n >= 1000) return [NSString stringWithFormat:@"%.1fK", n / 1e3];
    return [NSString stringWithFormat:@"%lld", n];
}
static long long CLDStat(id model, NSString *key) {
    @try {
        id st = [model respondsToSelector:@selector(statistics)] ? [model valueForKey:@"statistics"] : nil;
        id v = [st respondsToSelector:NSSelectorFromString(key)] ? [st valueForKey:key] : nil;
        return [v respondsToSelector:@selector(longLongValue)] ? [v longLongValue] : -1;
    } @catch (__unused NSException *e) { return -1; }
}
// A small number under a control, in the same host; hidden without a number.
static void CLDCountUnder(UIView *ctl, long long n) {
    UIView *host = ctl.superview;
    UILabel *l = objc_getAssociatedObject(ctl, kLabelKey);
    if (n <= 0 || !host || !ctl.window || ctl.hidden || ctl.alpha < 0.05) { l.hidden = YES; return; }
    if (!l || l.superview != host) {
        [l removeFromSuperview];
        l = [UILabel new];
        l.userInteractionEnabled = NO;
        l.textAlignment = NSTextAlignmentCenter;
        l.font = [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
        l.textColor = UIColor.whiteColor;
        l.layer.shadowColor = UIColor.blackColor.CGColor;
        l.layer.shadowOpacity = 0.4;
        l.layer.shadowRadius = 2;
        l.layer.shadowOffset = CGSizeMake(0, 1);
        [host addSubview:l];
        objc_setAssociatedObject(ctl, kLabelKey, l, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    NSString *t = CLDShortCount(n);
    if (![l.text isEqualToString:t]) { l.text = t; [l sizeToFit]; }
    l.hidden = NO;
    CGRect b = ctl.frame;
    CGPoint c = CGPointMake(round(CGRectGetMidX(b)), round(CGRectGetMaxY(b) + l.bounds.size.height / 2.0));
    if (!CGPointEqualToPoint(l.center, c)) l.center = c;
}
static BOOL CLDLooksLikeShare(UIView *v) {
    NSString *a = [v.accessibilityLabel lowercaseString] ?: @"", *i = [v.accessibilityIdentifier lowercaseString] ?: @"";
    for (NSString *w in @[@"share", @"поделит", @"отправ", @"send", @"поділ", @"падзял"]) if ([a containsString:w] || [i containsString:w]) return YES;
    return NO;
}
static void CLDStoryCounts(UIView *likeBtn) {
    if (!CLDStoryCountOn()) { CLDCountUnder(likeBtn, 0); return; }
    id model = CLDSafeKV(likeBtn, @"model");
    CLDCountUnder(likeBtn, CLDStat(model, @"diggCount"));
    long long shares = CLDStat(model, @"shareCount");
    for (UIView *v in likeBtn.superview.subviews) {
        if (v == likeBtn || ![v isKindOfClass:UIControl.class] || !CLDLooksLikeShare(v)) continue;
        CLDCountUnder(v, shares);
        break;
    }
}

%hook TTKStoryLikeButton
- (void)updateWithModel:(id)model {
    %orig;
    UIView *me = (UIView *)self;
    dispatch_async(dispatch_get_main_queue(), ^{ @try { CLDStoryCounts(me); } @catch (__unused NSException *e) {} });
}
- (void)layoutSubviews {
    %orig;
    @try { CLDStoryCounts((UIView *)self); } @catch (__unused NSException *e) {}
}
- (void)buttonClicked:(id)sender {
    %orig;
    UIView *me = (UIView *)self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        @try { CLDStoryCounts(me); } @catch (__unused NSException *e) {}
    });
}
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    if (objc_getClass("TTKStoryLikeButton")) %init;
}
