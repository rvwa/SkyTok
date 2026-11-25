// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// «Новый вид чатов» (always on since 2.1.6, owner: «убери переключатель… он должен быть всегда включён»; 2.1.4, owner: «чаты должны выглядеть точно так же, как на фото 9» —
// Material You: a deep accent-toned page, the back button in a tonal circle, call / menu in tonal rounded squares,
// «Написать…» as a pill, round tonal buttons around it). TikTok's chat screen (AWEIMMessageListViewController) is
// restyled on its own layout passes, by what things ARE (a text input at the bottom, small buttons in the header,
// message bubbles) — TikTok's layout, hit areas and behaviour stay as they are. Switching it off gives every changed
// view its colour / corners back.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDSettings.h"
#import "CLDTheme.h"
#import "CLDLogger.h"

static BOOL CLDChatLookOn(void) { return YES; }
static const void *kSavedKey = &kSavedKey;
static const void *kMaskKey = &kMaskKey;   // our corner mask of a header button

static void CLDRestyle(UIView *v, UIColor *bg, CGFloat radius) {
    if (!objc_getAssociatedObject(v, kSavedKey))
        objc_setAssociatedObject(v, kSavedKey, @[v.backgroundColor ?: (id)NSNull.null, @(v.layer.cornerRadius), @(v.layer.masksToBounds)], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (bg && ![v.backgroundColor isEqual:bg]) v.backgroundColor = bg;
    if (fabs(v.layer.cornerRadius - radius) > 0.5) { v.layer.cornerRadius = radius; v.layer.cornerCurve = kCACornerCurveContinuous; }
}
static void CLDRestore(UIView *root) {
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:root];
    for (int k = 0; q.count && k < 600; k++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        NSArray *s = objc_getAssociatedObject(v, kSavedKey);
        if (s) {
            v.backgroundColor = s[0] == NSNull.null ? nil : s[0];
            v.layer.cornerRadius = [s[1] doubleValue];
            v.layer.masksToBounds = [s[2] boolValue];
            objc_setAssociatedObject(v, kSavedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            if (v.layer.mask && v.layer.mask == objc_getAssociatedObject(v, kMaskKey)) v.layer.mask = nil;
        }
        [q addObjectsFromArray:v.subviews];
    }
}

// 2.1.10 (owner, photo 3 of 23.11): call and menu in the header are one connected group (outer corners round, inner
// ones nearly square), the buttons round the input are tonal circles, TikTok's quick replies above the input are
// rounded tonal chips.
static UIBezierPath *CLDCornerPath(CGRect r, CGFloat tl, CGFloat tr, CGFloat br, CGFloat bl) {
    CGFloat m = MIN(r.size.width, r.size.height) / 2;
    tl = MIN(tl, m); tr = MIN(tr, m); br = MIN(br, m); bl = MIN(bl, m);
    UIBezierPath *p = [UIBezierPath bezierPath];
    [p moveToPoint:CGPointMake(CGRectGetMinX(r) + tl, CGRectGetMinY(r))];
    [p addLineToPoint:CGPointMake(CGRectGetMaxX(r) - tr, CGRectGetMinY(r))];
    [p addArcWithCenter:CGPointMake(CGRectGetMaxX(r) - tr, CGRectGetMinY(r) + tr) radius:tr startAngle:-M_PI_2 endAngle:0 clockwise:YES];
    [p addLineToPoint:CGPointMake(CGRectGetMaxX(r), CGRectGetMaxY(r) - br)];
    [p addArcWithCenter:CGPointMake(CGRectGetMaxX(r) - br, CGRectGetMaxY(r) - br) radius:br startAngle:0 endAngle:M_PI_2 clockwise:YES];
    [p addLineToPoint:CGPointMake(CGRectGetMinX(r) + bl, CGRectGetMaxY(r))];
    [p addArcWithCenter:CGPointMake(CGRectGetMinX(r) + bl, CGRectGetMaxY(r) - bl) radius:bl startAngle:M_PI_2 endAngle:M_PI clockwise:YES];
    [p addLineToPoint:CGPointMake(CGRectGetMinX(r), CGRectGetMinY(r) + tl)];
    [p addArcWithCenter:CGPointMake(CGRectGetMinX(r) + tl, CGRectGetMinY(r) + tl) radius:tl startAngle:M_PI endAngle:-M_PI_2 clockwise:YES];
    [p closePath];
    return p;
}
static void CLDGroupMask(UIView *v, CGFloat tl, CGFloat tr, CGFloat br, CGFloat bl) {
    CAShapeLayer *m = objc_getAssociatedObject(v, kMaskKey);
    if (v.layer.mask && v.layer.mask != m) return;   // TikTok's own mask stays
    if (!m) { m = [CAShapeLayer layer]; objc_setAssociatedObject(v, kMaskKey, m, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    m.frame = v.bounds;
    m.path = CLDCornerPath(v.bounds, tl, tr, br, bl).CGPath;
    if (v.layer.mask != m) v.layer.mask = m;
    [CATransaction commit];
}

// 2.1.14 (owner: «новый вид чатов не работает, кнопки интерфейса должны быть как на фото»; the photo is MargyT's chat).
// TikTok 47.8 draws its own round plate inside each header button (a view of the button's size, black at 50 %), over
// the button's own background: the mod's colour was under it. Such plates are cleared (and given back when the look
// goes) and the button wears the colour itself.
static void CLDClearPlates(UIView *b) {
    CGSize bs = b.bounds.size;
    for (UIView *s in b.subviews) {
        if ([s isKindOfClass:UIImageView.class] || [s isKindOfClass:UILabel.class] || s.hidden) continue;
        if (!s.backgroundColor || CGColorGetAlpha(s.backgroundColor.CGColor) < 0.05) continue;
        if (fabs(s.bounds.size.width - bs.width) > 6 || fabs(s.bounds.size.height - bs.height) > 6) continue;
        CLDRestyle(s, UIColor.clearColor, s.layer.cornerRadius);
    }
}

static void CLDChatLookApply(UIViewController *vc) {
    UIView *root = vc.view;
    if (!root.window) return;
    CLDTheme *t = CLDTheme.shared;
    BOOL dark = root.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
    UIColor *tonal = dark ? [t.accentBright colorWithAlphaComponent:0.30] : [t.accentBright colorWithAlphaComponent:0.20];
    // MargyT's chat: the back button, the input and the round buttons by it on a neutral surface, call · menu in the accent
    UIColor *plain = dark ? [UIColor colorWithWhite:1 alpha:0.10] : [UIColor colorWithWhite:0 alpha:0.06];
    // 2.1.6 (owner: «новый вид чатов делает обои в чатах чёрными, хотя должен менять только интерфейс»): the page itself
    // (and with it the chat's wallpaper) is left alone; only the input, the header's buttons and the bubbles change.
    CGFloat H = root.bounds.size.height, W = root.bounds.size.width;
    Class listCls = NSClassFromString(@"AWEIMMessageListCollectionView");
    NSMutableArray<UIView *> *headRight = [NSMutableArray array], *bottom = [NSMutableArray array], *chips = [NSMutableArray array];
    UIView *inputBox = nil;
    NSMutableArray<NSArray *> *q = [NSMutableArray array];
    for (UIView *v in root.subviews) [q addObject:@[v, @NO]];
    for (int k = 0; q.count && k < 900; k++) {
        NSArray *it = q.firstObject; [q removeObjectAtIndex:0];
        UIView *v = it[0];
        BOOL inList = [it[1] boolValue] || (listCls && [v isKindOfClass:listCls]);
        if (v.hidden || v.alpha < 0.01) continue;
        CGRect f = [v convertRect:v.bounds toView:root];
        NSString *cls = NSStringFromClass(v.class);
        // the text input's capsule at the bottom
        if (!inList && ([v isKindOfClass:UITextView.class] || [v isKindOfClass:UITextField.class]) && CGRectGetMinY(f) > H * 0.6) {
            UIView *box = v;
            for (int up = 0; up < 3 && box.superview && box.superview != root; up++) {
                CGRect bf = [box.superview convertRect:box.superview.bounds toView:root];
                if (bf.size.height <= 64 && bf.size.width > 140 && bf.size.width < W - 20) box = box.superview; else break;
            }
            CLDRestyle(box, plain, MIN(box.bounds.size.height / 2, 26));
            inputBox = box;
            continue;
        }
        // small buttons in the header: the back button a tonal circle, the ones on the right a connected group
        if (!inList && [v isKindOfClass:UIButton.class] && CGRectGetMaxY(f) < H * 0.16 && f.size.width >= 24 && f.size.width <= 56 && f.size.height >= 24 && f.size.height <= 56) {
            CLDClearPlates(v);
            if (CGRectGetMidX(f) < W * 0.25) CLDRestyle(v, plain, MIN(f.size.width, f.size.height) / 2);
            else if (CGRectGetMidX(f) > W * 0.5) [headRight addObject:v];
            else CLDRestyle(v, plain, 14);
            continue;
        }
        // the buttons round the input (camera, gallery, stickers, «+», the heart)
        if (!inList && [v isKindOfClass:UIButton.class] && CGRectGetMinY(f) > H * 0.72 && f.size.width >= 30 && f.size.width <= 52
            && f.size.height >= 30 && f.size.height <= 52) {
            [bottom addObject:v];
            continue;
        }
        // TikTok's quick replies above the input: cells of a sideways list
        if (!inList && [v isKindOfClass:UICollectionViewCell.class] && CGRectGetMinY(f) > H * 0.6 && f.size.height >= 28 && f.size.height <= 48
            && f.size.width >= 60 && f.size.width < W * 0.8) {
            UIView *sv = v.superview;
            UICollectionViewFlowLayout *fl = [sv isKindOfClass:UICollectionView.class] && [((UICollectionView *)sv).collectionViewLayout isKindOfClass:UICollectionViewFlowLayout.class]
                ? (UICollectionViewFlowLayout *)((UICollectionView *)sv).collectionViewLayout : nil;
            if (fl.scrollDirection == UICollectionViewScrollDirectionHorizontal) { [chips addObject:v]; continue; }
        }
        // message bubbles (inside a message cell, never the page-wide wallpaper / background views): rounder corners
        if ([cls containsString:@"Bubble"] && ![cls containsString:@"Background"] && ![cls containsString:@"Wallpaper"]
            && f.size.width > 40 && f.size.height > 24 && f.size.width < W * 0.9 && f.size.height < H * 0.6) {
            CLDRestyle(v, nil, MIN(22, f.size.height / 2));
            v.layer.masksToBounds = YES;
        }
        for (UIView *s in v.subviews) [q addObject:@[s, @(inList)]];
    }
    // The header's right buttons, left to right: neighbours (gap ≤ 12 pt) form one group.
    [headRight sortUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
        CGFloat xa = [a convertRect:a.bounds toView:root].origin.x, xb = [b convertRect:b.bounds toView:root].origin.x;
        return xa < xb ? NSOrderedAscending : xa > xb ? NSOrderedDescending : NSOrderedSame;
    }];
    for (NSUInteger i = 0; i < headRight.count; i++) {
        UIView *v = headRight[i];
        CGRect f = [v convertRect:v.bounds toView:root];
        CGRect pf = i > 0 ? [headRight[i - 1] convertRect:headRight[i - 1].bounds toView:root] : CGRectNull;
        CGRect nf = i + 1 < headRight.count ? [headRight[i + 1] convertRect:headRight[i + 1].bounds toView:root] : CGRectNull;
        BOOL joinL = !CGRectIsNull(pf) && CGRectGetMinX(f) - CGRectGetMaxX(pf) <= 12 && fabs(CGRectGetMidY(f) - CGRectGetMidY(pf)) < 6;
        BOOL joinR = !CGRectIsNull(nf) && CGRectGetMinX(nf) - CGRectGetMaxX(f) <= 12 && fabs(CGRectGetMidY(f) - CGRectGetMidY(nf)) < 6;
        CGFloat big = MIN(f.size.width, f.size.height) / 2, small = 5;
        CLDRestyle(v, tonal, 0);
        CLDGroupMask(v, joinL ? small : big, joinR ? small : big, joinR ? small : big, joinL ? small : big);
    }
    for (UIView *v in bottom) {
        if (inputBox && [v isDescendantOfView:inputBox]) continue;   // the mic inside the input stays plain
        CLDClearPlates(v);
        CLDRestyle(v, plain, MIN(v.bounds.size.width, v.bounds.size.height) / 2);
    }
    for (UIView *c in chips) {
        UIView *cv = ((UICollectionViewCell *)c).contentView;
        CLDRestyle(cv, plain, MIN(14, cv.bounds.size.height / 2));
        cv.layer.masksToBounds = YES;
    }
    {   // once a minute at most: what the look found on this chat screen (the developer report)
        static CFTimeInterval said;
        CFTimeInterval now = CACurrentMediaTime();
        if (now - said > 60) {
            said = now;
            CLDLog(@"chat look: input %@, header right %lu, round %lu, chips %lu", inputBox ? @"yes" : @"no",
                   (unsigned long)headRight.count, (unsigned long)bottom.count, (unsigned long)chips.count);
        }
    }
}

%hook AWEIMMessageListViewController
- (void)viewDidLayoutSubviews {
    %orig;
    @try {
        UIViewController *vc = (UIViewController *)self;
        if (!CLDChatLookOn()) {
            if (objc_getAssociatedObject(self, kSavedKey)) { CLDRestore(vc.view); objc_setAssociatedObject(self, kSavedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
            return;
        }
        static CFTimeInterval last;
        CFTimeInterval now = CACurrentMediaTime();
        if (now - last < 0.25) return;   // at most 4 passes a second
        last = now;
        objc_setAssociatedObject(self, kSavedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CLDChatLookApply(vc);
    } @catch (__unused NSException *e) {}
}
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    if (objc_getClass("AWEIMMessageListViewController")) %init;
}
