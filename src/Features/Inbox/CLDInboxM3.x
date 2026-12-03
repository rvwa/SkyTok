// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// «Входящие в Material 3» (inbox.m3, on by default; 2.1.57, owner: «добавь все функции интерфейса Material 3 из эталона, прям
// из исходников, например вкладка «Входящие»»). The reference's inbox, on TikTok's own rows (nothing is rebuilt, taps and
// swipes stay TikTok's):
//   • a chat row: the name 16.5 pt in the page's ink, the last message 14 pt muted, the time 12 pt muted, on the name's
//     line at the right edge (16 pt in);
//   • «Новый чат»: an extended floating button (56 pt, corners 18, the page mixed with the accent: 48 % on a dark page,
//     22 % on a light one) at the bottom right, over the tab bar; a tap is a tap on TikTok's own «new message» button.
// What a label is, is read from what it shows: the boldest is the name, a short time-like text is the time, the rest the
// message. Restyled only when the row's texts change (the reference's «only when something changed»).
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDSettings.h"
#import "CLDTheme.h"
#import "CLDLogger.h"
#import "CLDLoc.h"

static BOOL CLDInboxM3On(void) {
    id v = [CLDSettings.shared objectForKey:@"inbox.m3"];
    return !v || [v boolValue];
}
static const void *kSigKey = &kSigKey;

static BOOL CLDLooksLikeTime(NSString *t) {
    if (t.length == 0 || t.length > 12) return NO;
    static NSRegularExpression *re;
    if (!re) re = [NSRegularExpression regularExpressionWithPattern:@"^(\\d{1,2}[:.]\\d{2}|\\d{1,2}[./-]\\d{1,2}([./-]\\d{2,4})?|\\d+\\s?(мин|ч|д|дн|нед|н|м|г|s|m|h|d|w|y)\\.?|вчера|yesterday|сейчас|now|пн|вт|ср|чт|пт|сб|вс|mon|tue|wed|thu|fri|sat|sun)$"
                                                    options:NSRegularExpressionCaseInsensitive error:nil];
    return [re firstMatchInString:t options:0 range:NSMakeRange(0, t.length)] != nil;
}
static NSString *CLDTextOfLabel(UIView *v) {
    if ([v isKindOfClass:UILabel.class]) return ((UILabel *)v).text ?: ((UILabel *)v).attributedText.string;
    if ([v respondsToSelector:@selector(attributedText)]) { id a = [v valueForKey:@"attributedText"]; if ([a isKindOfClass:NSAttributedString.class]) return [a string]; }
    if ([v respondsToSelector:@selector(text)]) { id t = [v valueForKey:@"text"]; if ([t isKindOfClass:NSString.class]) return t; }
    return nil;
}

static void CLDStyleChatRow(UIView *cell) {
    if (!CLDInboxM3On() || !cell.window || cell.bounds.size.height < 40) return;
    NSMutableArray<UILabel *> *labels = [NSMutableArray array];
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:cell];
    for (int n = 0; q.count && n < 160; n++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        if (v.hidden || v.alpha < 0.05) continue;
        if ([v isKindOfClass:UILabel.class]) { if (CLDTextOfLabel(v).length) [labels addObject:(UILabel *)v]; continue; }
        [q addObjectsFromArray:v.subviews];
    }
    if (labels.count < 2) return;
    NSMutableString *sig = [NSMutableString string];
    for (UILabel *l in labels) [sig appendFormat:@"%@|%.0f|", CLDTextOfLabel(l), l.font.pointSize];
    [sig appendFormat:@"%.0f|%@", cell.bounds.size.width, CLDTheme.shared.textPrimary];
    if ([objc_getAssociatedObject(cell, kSigKey) isEqualToString:sig]) return;
    UILabel *name = nil, *time = nil;
    CGFloat best = -1;
    for (UILabel *l in labels) {
        CGRect f = [l convertRect:l.bounds toView:cell];
        if (CGRectGetMinX(f) > cell.bounds.size.width * 0.6 && CLDLooksLikeTime(CLDTextOfLabel(l))) { time = l; continue; }
        CGFloat w = 0;
        id traits = [l.font.fontDescriptor objectForKey:UIFontDescriptorTraitsAttribute];
        if ([traits isKindOfClass:NSDictionary.class]) w = [traits[UIFontWeightTrait] doubleValue];
        CGFloat score = l.font.pointSize * 10 + w * 20 - CGRectGetMinY(f) * 0.05;
        if (score > best) { best = score; name = l; }
    }
    if (!name) return;
    CLDTheme *t = CLDTheme.shared;
    UIColor *muted = [t.textPrimary colorWithAlphaComponent:0.62];
    for (UILabel *l in labels) {
        if (l == name) {
            if (fabs(l.font.pointSize - 16.5) > 0.1) l.font = [UIFont systemFontOfSize:16.5 weight:UIFontWeightSemibold];
        } else if (l == time) {
            if (fabs(l.font.pointSize - 12) > 0.1) l.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightRegular];
            l.textColor = muted;
        } else if (l.font.pointSize <= 16) {
            if (fabs(l.font.pointSize - 14) > 0.1) l.font = [UIFont systemFontOfSize:14 weight:UIFontWeightRegular];
            if (![l.textColor isEqual:t.accentBright]) l.textColor = muted;   // an unread line keeps TikTok's own colour
        }
    }
    objc_setAssociatedObject(cell, kSigKey, [sig copy], OBJC_ASSOCIATION_COPY_NONATOMIC);
}


#pragma mark - «Новый чат»

@interface CLDComposeFAB : UIButton
@property (nonatomic, weak) UIControl *target;   // TikTok's own button
@end
@implementation CLDComposeFAB
- (void)setHighlighted:(BOOL)h {
    [super setHighlighted:h];
    [UIView animateWithDuration:0.15 animations:^{ self.transform = h ? CGAffineTransformMakeScale(0.95, 0.95) : CGAffineTransformIdentity; }];
}
@end

static UIControl *CLDFindCompose(UIView *root) {
    NSArray *words = @[@"новое сообщение", @"новый чат", @"написать", @"создать чат", @"new message", @"new chat", @"compose", @"нове повідомлення", @"новае паведамленне"];
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:root];
    CGFloat top = root.window ? 160 : 0;
    for (int n = 0; q.count && n < 600; n++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        if (v.hidden || v.alpha < 0.05 || [v isKindOfClass:CLDComposeFAB.class]) continue;
        if ([v isKindOfClass:UIControl.class]) {
            NSString *a = [(v.accessibilityLabel ?: @"") lowercaseString], *i = [(v.accessibilityIdentifier ?: @"") lowercaseString];
            CGRect f = [v convertRect:v.bounds toView:nil];
            if (CGRectGetMinY(f) < top) for (NSString *w in words) if ([a containsString:w] || [i containsString:w]) return (UIControl *)v;
        }
        [q addObjectsFromArray:v.subviews];
    }
    return nil;
}

static const void *kFabKey = &kFabKey;
static void CLDPlaceFAB(UIViewController *vc) {
    UIView *root = vc.view;
    CLDComposeFAB *fab = objc_getAssociatedObject(vc, kFabKey);
    if (!CLDInboxM3On() || !root.window) { fab.hidden = YES; return; }
    UIControl *native = CLDFindCompose(root);
    if (!native) { fab.hidden = YES; return; }
    CLDTheme *t = CLDTheme.shared;
    if (!fab) {
        fab = [CLDComposeFAB buttonWithType:UIButtonTypeCustom];
        fab.layer.cornerRadius = 18;
        fab.layer.cornerCurve = kCACornerCurveContinuous;
        fab.titleLabel.font = [t bodyFontOfSize:15 weight:UIFontWeightSemibold];
        [fab setTitle:CLDL(@"Новый чат") forState:UIControlStateNormal];
        [fab setImage:[UIImage systemImageNamed:@"square.and.pencil" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:18 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
        fab.imageEdgeInsets = UIEdgeInsetsMake(0, -6, 0, 6);
        fab.contentEdgeInsets = UIEdgeInsetsMake(0, 26, 0, 20);
        fab.accessibilityLabel = CLDL(@"Новый чат");
        fab.layer.shadowColor = UIColor.blackColor.CGColor;
        fab.layer.shadowOpacity = 0.18;
        fab.layer.shadowRadius = 8;
        fab.layer.shadowOffset = CGSizeMake(0, 3);
        [fab addAction:[UIAction actionWithHandler:^(UIAction *a) {
            CLDComposeFAB *b = (CLDComposeFAB *)a.sender;
            [[UIImpactFeedbackGenerator new] impactOccurred];
            [b.target sendActionsForControlEvents:UIControlEventTouchUpInside];
        }] forControlEvents:UIControlEventTouchUpInside];
        objc_setAssociatedObject(vc, kFabKey, fab, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    fab.target = native;
    CGFloat lum = 0; [t.bg getWhite:&lum alpha:NULL];
    UIColor *fill = [t.bg colorWithAlphaComponent:1];
    CGFloat r1, g1, b1, r2, g2, b2, k = lum < 0.5 ? 0.48 : 0.22;
    [fill getRed:&r1 green:&g1 blue:&b1 alpha:NULL];
    [t.accentBright getRed:&r2 green:&g2 blue:&b2 alpha:NULL];
    fill = [UIColor colorWithRed:r1 + (r2 - r1) * k green:g1 + (g2 - g1) * k blue:b1 + (b2 - b1) * k alpha:1];
    CGFloat fl = 0; [fill getWhite:&fl alpha:NULL];
    UIColor *ink = fl > 0.6 ? [UIColor colorWithWhite:0.08 alpha:1] : UIColor.whiteColor;
    fab.backgroundColor = fill;
    [fab setTitleColor:ink forState:UIControlStateNormal];
    fab.tintColor = ink;
    if (fab.superview != root) [root addSubview:fab];
    fab.hidden = NO;
    CGSize s = [fab sizeThatFits:CGSizeMake(260, 56)];
    CGFloat bottom = root.bounds.size.height - root.safeAreaInsets.bottom - 16;
    UITabBar *bar = vc.tabBarController.tabBar;
    if (bar && !bar.hidden && bar.window) bottom = MIN(bottom, [bar convertRect:bar.bounds toView:root].origin.y - 16);
    CGRect f = CGRectMake(root.bounds.size.width - 16 - s.width, bottom - 56, s.width, 56);
    if (!CGRectEqualToRect(fab.frame, f)) fab.frame = f;
    if (root.subviews.lastObject != fab) [root bringSubviewToFront:fab];   // one view of ours: no reorder fight
}

// The page is found from a chat row (its controller, up to the one under the navigation / tab bar); the button lives in
// that page's view, so it leaves with the page.
static void CLDPlaceFAB(UIViewController *vc);
%hook AWEIMInboxChatCollectionViewCell
- (void)layoutSubviews {
    %orig;
    @try {
        CLDStyleChatRow((UIView *)self);
        static CFTimeInterval last;
        CFTimeInterval now = CACurrentMediaTime();
        if (now - last > 1.0) {
            last = now;
            UIResponder *r = (UIView *)self;
            while (r && ![r isKindOfClass:UIViewController.class]) r = r.nextResponder;
            UIViewController *vc = (UIViewController *)r;
            while (vc.parentViewController && ![vc.parentViewController isKindOfClass:UINavigationController.class] && ![vc.parentViewController isKindOfClass:UITabBarController.class]) vc = vc.parentViewController;
            if (vc) CLDPlaceFAB(vc);
        }
    } @catch (__unused NSException *e) {}
}
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    if (objc_getClass("AWEIMInboxChatCollectionViewCell")) %init;
}
