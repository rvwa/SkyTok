// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// «Описание по кнопке ⓘ» (feature.descInfo, owner 0.42): on every video the caption is hidden
// and a small ⓘ sits where it starts; a tap shows the caption (and hides the button). The
// next video — another caption text in the reused label — starts hidden again.
// TikTok's label keeps its place in the layout (alpha only). 23.12 (supporters' chat 3919: «когда включаешь — большой отступ»):
// the room of the closed caption stayed empty between the ⓘ and the line under it. The ⓘ stands on the caption's last line
// now, and what TikTok puts above the caption (the name, the marks) comes down to it — moved by a transform, TikTok's own
// layout is not touched; opening the caption puts everything back.
#import "CLDFront.h"
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDSettings.h"

static const void *kInfoBtnKey = &kInfoBtnKey;   // on the label: our button
static const void *kShownKey = &kShownKey;       // on the label: the caption the user opened

static BOOL CLDDescInfoOn(void) { return [CLDSettings.shared boolForKey:@"feature.descInfo"]; }

static NSString *CLDCaptionOf(UIView *l) {
    id t = nil;
    @try { t = [l valueForKey:@"text"]; } @catch (__unused NSException *e) {}
    if ([t isKindOfClass:NSAttributedString.class]) t = [(NSAttributedString *)t string];
    return [t isKindOfClass:NSString.class] ? t : @"";
}

// The views above the caption in TikTok's column (a vertical stack), brought down by `d`; 0 puts them back.
static const void *kMovedKey = &kMovedKey;       // on the label: the views moved
static const void *kDownKey = &kDownKey;         // on a moved view: by how much
static void CLDDescInfoDrop(UIView *l, CGFloat d) {
    NSHashTable<UIView *> *old = objc_getAssociatedObject(l, kMovedKey), *now = nil;
    if (d > 0) {
        UIView *own = l;
        for (int i = 0; i < 4 && own.superview && ![own.superview isKindOfClass:UIStackView.class]; i++) own = own.superview;
        if (![own.superview isKindOfClass:UIStackView.class]) own = nil;
        UIStackView *col = (UIStackView *)own.superview;
        NSUInteger at = col.axis == UILayoutConstraintAxisVertical ? [col.arrangedSubviews indexOfObject:own] : NSNotFound;
        if (col && at != NSNotFound && at > 0) {
            now = [NSHashTable weakObjectsHashTable];
            for (UIView *v in [col.arrangedSubviews subarrayWithRange:NSMakeRange(0, at)]) [now addObject:v];
        }
    }
    void (^put)(UIView *, CGFloat) = ^(UIView *v, CGFloat to) {
        CGFloat was = [objc_getAssociatedObject(v, kDownKey) doubleValue];
        if (CGAffineTransformIsIdentity(v.transform)) was = 0;   // TikTok put it back itself (a reused page)
        if (fabs(was - to) < 0.5) { if (to <= 0) objc_setAssociatedObject(v, kDownKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); return; }
        v.transform = CGAffineTransformTranslate(v.transform, 0, to - was);
        objc_setAssociatedObject(v, kDownKey, to > 0 ? @(to) : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    };
    for (UIView *v in old.allObjects) if (![now containsObject:v]) put(v, 0);
    for (UIView *v in now.allObjects) put(v, d);
    objc_setAssociatedObject(l, kMovedKey, now, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

@interface CLDDescInfoButton : UIButton
@property (nonatomic, weak) UIView *label;
@end
@implementation CLDDescInfoButton
- (void)tapped {
    UIView *l = self.label;
    if (!l) return;
    objc_setAssociatedObject(l, kShownKey, CLDCaptionOf(l), OBJC_ASSOCIATION_COPY_NONATOMIC);
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
    [UIView animateWithDuration:0.25 animations:^{ l.alpha = 1; self.alpha = 0; CLDDescInfoDrop(l, 0); } completion:^(__unused BOOL f) { self.hidden = YES; }];
}
@end

static void CLDDescInfoApply(UIView *l) {
    CLDDescInfoButton *b = objc_getAssociatedObject(l, kInfoBtnKey);
    NSString *text = CLDCaptionOf(l);
    NSString *shown = objc_getAssociatedObject(l, kShownKey);
    // Another video in the reused label — not the same caption opened with «…ещё» (owner 0.46:
    // expanding it hid the caption again): the same video shares the caption's start.
    NSString *head = shown.length > 24 ? [shown substringToIndex:24] : shown;
    NSString *head2 = text.length > 24 ? [text substringToIndex:24] : text;
    if (shown && ![text hasPrefix:head] && ![shown hasPrefix:head2]) {
        shown = nil;
        objc_setAssociatedObject(l, kShownKey, nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
    }
    BOOL hide = CLDDescInfoOn() && text.length && l.superview && l.window && !shown;
    if (!hide) {
        if (objc_getAssociatedObject(l, kMovedKey)) CLDDescInfoDrop(l, 0);
        if (b && !b.hidden) { b.hidden = YES; if (l.alpha < 0.99) l.alpha = 1; }
        return;
    }
    if (!b) {
        b = [CLDDescInfoButton buttonWithType:UIButtonTypeSystem];
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightSemibold];
        [b setImage:[UIImage systemImageNamed:@"info.circle.fill" withConfiguration:cfg] forState:UIControlStateNormal];
        b.tintColor = [UIColor colorWithWhite:1 alpha:0.92];
        b.layer.shadowColor = UIColor.blackColor.CGColor;
        b.layer.shadowOpacity = 0.35;
        b.layer.shadowRadius = 3;
        b.layer.shadowOffset = CGSizeMake(0, 1);
        b.label = l;
        [b addTarget:b action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
        objc_setAssociatedObject(l, kInfoBtnKey, b, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (b.superview != l.superview) [l.superview addSubview:b];
    CLDFront(l.superview, b);
    b.hidden = NO;
    b.alpha = 1;
    CGFloat room = MAX(0, l.bounds.size.height - 20);   // all but the last line, where the ⓘ stands
    b.frame = CGRectMake(CGRectGetMinX(l.frame) - 4, CGRectGetMinY(l.frame) + room - 3, 26, 26);
    CLDDescInfoDrop(l, room);
    l.alpha = 0;
}

id CLDFitOriginal(id layout);

%hook AWEPlayInteractionDescriptionLabel
// 2.1.130 (owner, Saved 320338: «описание тоже мелкое оченб исправь»): the caption is folded by TikTok on purpose (two
// lines, then «ещё»); the font fit against «…» (CLDFontHook.x) drew a long caption at down to 75 %. The caption takes
// TikTok's own layout back, at full size.
- (void)setTextLayout:(id)layout {
    id orig = nil;
    @try { orig = CLDFitOriginal(layout); } @catch (__unused NSException *e) {}
    %orig(orig ?: layout);
}
- (void)layoutSubviews {
    %orig;
    @try { CLDDescInfoApply((UIView *)self); } @catch (__unused NSException *e) {}
}
- (void)didMoveToWindow {
    %orig;
    @try { CLDDescInfoApply((UIView *)self); } @catch (__unused NSException *e) {}
}
- (void)setAlpha:(CGFloat)alpha {
    // TikTok fades its caption in on its own; while ours is closed it stays hidden.
    UIView *btn = objc_getAssociatedObject(self, kInfoBtnKey);
    NSString *shown = objc_getAssociatedObject(self, kShownKey);
    NSString *cap = CLDCaptionOf((UIView *)self);
    BOOL same = shown.length && ([cap hasPrefix:shown.length > 24 ? [shown substringToIndex:24] : shown] ||
                                 [shown hasPrefix:cap.length > 24 ? [cap substringToIndex:24] : cap]);
    if (CLDDescInfoOn() && alpha > 0 && btn && !btn.hidden && !same) alpha = 0;
    %orig(alpha);
}
%end

// 2.1.1 version gate: a revoked version installs none of these hooks (explicit %ctor instead of Logos auto-init).
BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    %init;
}
