// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// The author's line and the words under a video (24.12, Saved 337740: «слишком большой отступ, текст не видно»).
//
// TikTok's column at the left foot is a stack: the author's line, then the title or the caption. What stands between them may
// be there and show nothing (an element with no words, a box taller than its text), and its room stays: 44 pt from line to line
// in a photo post against the usual 28. The room is measured by what is really drawn; when more than 14 pt of it is empty, the
// author's line and what is above it come down to 8 pt over the words. Moved by a transform: TikTok's own layout is not
// touched, and anything that does show between them stops it. In a photo post both lines get a soft shadow: it has almost no
// dark fade behind them, and white words on a light picture could not be read. Videos keep TikTok's look (and pay nothing).
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDSafeKV.h"
#import "CLDSettings.h"
#import "CLDLogger.h"

static const CGFloat kEmptyFrom = 14, kKeep = 8, kMost = 60;

static BOOL CLDDraws(UIView *v) {   // a view that paints itself
    static IMP plain;
    if (!plain) plain = [UIView instanceMethodForSelector:@selector(drawRect:)];
    if (v.layer.contents) return YES;
    if (v.layer.backgroundColor && CGColorGetAlpha(v.layer.backgroundColor) > 0.02) return YES;
    if (v.layer.borderWidth > 0 && v.layer.borderColor && CGColorGetAlpha(v.layer.borderColor) > 0.02) return YES;
    if ([v isKindOfClass:UIVisualEffectView.class]) return YES;
    for (CALayer *l in v.layer.sublayers) {
        if ([l.delegate isKindOfClass:UIView.class] || l.hidden || l.opacity < 0.05) continue;
        if (l.contents || l.backgroundColor || [l isKindOfClass:CAShapeLayer.class] || [l isKindOfClass:CAGradientLayer.class] || l.sublayers.count) return YES;
    }
    return !v.subviews.count && [v.class instanceMethodForSelector:@selector(drawRect:)] != plain;
}

// What is drawn in `v`, in the coordinates of `to`; CGRectNull when nothing is. `words`: a text of TikTok's rich label was met.
static CGRect CLDInk(UIView *v, UIView *to, int depth, BOOL *words) {
    if (v.hidden || v.alpha < 0.05 || v.bounds.size.width < 1 || v.bounds.size.height < 1) return CGRectNull;
    static Class yy;
    if (!yy) yy = NSClassFromString(@"YYLabel");
    if ([v isKindOfClass:UILabel.class]) {
        UILabel *l = (UILabel *)v;
        if (!l.text.length && !l.attributedText.length) return CGRectNull;
        CGFloat h = MIN(l.bounds.size.height, ceil([l textRectForBounds:l.bounds limitedToNumberOfLines:l.numberOfLines].size.height));
        if (h < 1) return CGRectNull;
        return [l convertRect:CGRectInset(l.bounds, 0, (l.bounds.size.height - h) / 2) toView:to];
    }
    if (yy && [v isKindOfClass:yy]) {
        id layout = CLDSafeKV(v, @"textLayout");
        CGSize s = CGSizeZero;
        @try { s = [[layout valueForKey:@"textBoundingSize"] CGSizeValue]; } @catch (__unused NSException *e) {}
        if (!layout) return [v convertRect:v.bounds toView:to];   // not made yet: the whole box counts
        if (s.height < 1 || s.width < 1) return CGRectNull;
        CGFloat H = v.bounds.size.height, h = MIN(H, s.height);
        NSInteger how = [CLDSafeKV(v, @"textVerticalAlignment") respondsToSelector:@selector(integerValue)] ? [CLDSafeKV(v, @"textVerticalAlignment") integerValue] : 1;
        CGFloat y = how == 0 ? 0 : how == 2 ? H - h : (H - h) / 2;
        if (words) *words = YES;
        return [v convertRect:CGRectMake(0, y, v.bounds.size.width, h) toView:to];
    }
    if ([v isKindOfClass:UIImageView.class]) return ((UIImageView *)v).image || v.layer.contents ? [v convertRect:v.bounds toView:to] : CGRectNull;
    if (depth > 8 || CLDDraws(v)) return [v convertRect:v.bounds toView:to];
    CGRect u = CGRectNull;
    for (UIView *s in v.subviews) u = CGRectUnion(u, CLDInk(s, to, depth + 1, words));
    return u;
}

static BOOL CLDHasName(UIView *root) {
    static Class name;
    if (!name) name = NSClassFromString(@"AWEUserNameLabel");
    if (!name) return NO;
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:root];
    for (int n = 0; q.count && n < 40; n++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        if ([v isKindOfClass:name]) return YES;
        [q addObjectsFromArray:v.subviews];
    }
    return NO;
}

static CGFloat CLDPlainTop(UIView *v) { return v.center.y - v.bounds.size.height * v.layer.anchorPoint.y; }   // without a transform

static const void *kDownKey = &kDownKey;   // on a view above the words: how far it was brought down
static void CLDDown(UIView *v, CGFloat to) {
    CGFloat was = CGAffineTransformIsIdentity(v.transform) ? 0 : [objc_getAssociatedObject(v, kDownKey) doubleValue];
    if (fabs(was - to) >= 0.5) v.transform = CGAffineTransformTranslate(v.transform, 0, to - was);
    else to = was;
    objc_setAssociatedObject(v, kDownKey, to > 0 ? @(to) : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void CLDShade(UIView *v, BOOL on) {
    static const void *kShadeKey = &kShadeKey;
    CALayer *l = v.layer;
    BOOL mine = objc_getAssociatedObject(v, kShadeKey) != nil;
    if (on == mine || (on && l.shadowOpacity > 0)) return;
    objc_setAssociatedObject(v, kShadeKey, on ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    l.shadowOpacity = on ? 0.45 : 0;
    if (!on) return;
    l.shadowColor = UIColor.blackColor.CGColor;
    l.shadowRadius = 2.5;
    l.shadowOffset = CGSizeMake(0, 0.5);
}

static void CLDColumn(UIStackView *col) {
    if (col.axis != UILayoutConstraintAxisVertical || !col.window) return;
    NSArray<UIView *> *all = col.arrangedSubviews;
    static const void *kAuthorKey = &kAuthorKey;
    UIView *author = [(NSHashTable *)objc_getAssociatedObject(col, kAuthorKey) anyObject];
    NSUInteger at = author ? [all indexOfObjectIdenticalTo:author] : NSNotFound;
    if (at == NSNotFound) {
        for (NSUInteger i = 0; i < all.count && at == NSNotFound; i++) if (CLDHasName(all[i])) at = i;
        if (at == NSNotFound) return;
        author = all[at];
        NSHashTable *box = [NSHashTable weakObjectsHashTable];
        [box addObject:author];
        objc_setAssociatedObject(col, kAuthorKey, box, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    CGFloat down = 0, gap = 0;
    // «Описание по кнопке ⓘ» brings the line down itself (CLDDescInfo.x)
    if (!author.hidden && author.alpha > 0.05 && ![CLDSettings.shared boolForKey:@"feature.descInfo"]) {
        [author layoutIfNeeded];
        CGRect a = CLDInk(author, author, 0, NULL);
        for (NSUInteger i = at + 1; i < all.count && !CGRectIsNull(a); i++) {
            UIView *v = all[i];
            if (v.hidden) continue;
            [v layoutIfNeeded];
            BOOL words = NO;
            CGRect w = CLDInk(v, v, 0, &words);
            if (CGRectIsNull(w)) continue;
            if (!words) break;   // something of TikTok's shows between them
            gap = CLDPlainTop(v) + CGRectGetMinY(w) - (CLDPlainTop(author) + CGRectGetMaxY(a));
            if (gap > kEmptyFrom) down = MIN(kMost, gap - kKeep);
            BOOL photos = CLDSafeKV(CLDSafeKV(col, @"model"), @"photoAlbum") != nil;
            CLDShade(author, photos);
            CLDShade(v, photos);
            if (down > 0) {
                static int told;
                if (told++ < 5) {
                    NSMutableString *s = [NSMutableString string];
                    for (NSUInteger k = at; k <= i; k++)
                        [s appendFormat:@" %@ %.0f%@+%.0f", NSStringFromClass(all[k].class), all[k].bounds.size.height, all[k].hidden ? @"h" : @"", [col customSpacingAfterView:all[k]]];
                    CLDLog(@"feed column: %.0f pt of nothing over the words (drawn %.0f of %.0f), closed:%@", gap, w.size.height, v.bounds.size.height, s);
                }
            }
            break;
        }
    }
    for (NSUInteger i = 0; i < all.count; i++) CLDDown(all[i], i <= at ? down : 0);
}

%hook TTKFeedInteractionStackView
- (void)layoutSubviews {
    %orig;
    @try { CLDColumn((UIStackView *)self); } @catch (__unused NSException *e) {}
}
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    %init;
}
