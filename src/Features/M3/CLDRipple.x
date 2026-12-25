// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// CLDRipple.x — Material 3's press wave on TikTok's own buttons (2.1.96).
//
// Owner (09.12): «например, когда нажимаешь какую-то кнопку TikTok в MD3, от места нажатия по этой кнопке такая волна
// должна быть, как в эталоне». On Android every TikTok button has the system's ripple, and the reference keeps it under its
// Material shapes; iOS has none. With the Material 3 design, a filled button of TikTok (one with a fill of its own:
// «Подписаться», «Изменить», «Поделиться», «Сообщение», chips) gets a wave from the finger: a disc that grows from the
// touch until it covers the button and fades, clipped to the button's own corners, in the button's ink at 16 %. It lies on
// the fill, under the title and the icon. Glyph-only buttons (the feed's like / comment / share) are left alone.
//
// VERIFY ON DEVICE: the wave on «Подписаться» / «Изменить профиль», none on the feed's side buttons.

#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDTheme.h"

BOOL CLDModDisabled(void);

static BOOL CLDHasFill(UIView *v) {
    CGFloat a = 0;
    UIColor *bg = v.backgroundColor;
    if (bg && [bg getRed:NULL green:NULL blue:NULL alpha:&a] && a >= 0.04) return YES;
    CGColorRef lc = v.layer.backgroundColor;
    return lc && CGColorGetAlpha(lc) >= 0.04;
}
static BOOL CLDRippleWanted(UIButton *b) {
    if (CLDTheme.shared.design != CLDDesignMaterial || !b.window || !b.enabled) return NO;
    CGSize s = b.bounds.size;
    if (s.width < 28 || s.height < 22 || s.width > 700 || s.height > 120) return NO;
    if (CLDHasFill(b)) return YES;
    for (UIView *v in b.subviews)   // a fill drawn by a view of its own as large as the button
        if (!v.hidden && v.alpha > 0.05 && CLDHasFill(v) && v.bounds.size.width >= s.width - 2 && v.bounds.size.height >= s.height - 2) return YES;
    return NO;
}
static void CLDRippleAt(UIControl *b, CGPoint p) {
    CGFloat W = b.bounds.size.width, H = b.bounds.size.height;
    CALayer *clip = [CALayer layer];
    clip.frame = b.bounds;
    clip.cornerRadius = b.layer.cornerRadius > 0 ? b.layer.cornerRadius : MIN(H / 2.0, 12);
    clip.cornerCurve = b.layer.cornerCurve;
    clip.masksToBounds = YES;
    clip.name = @"cld.ripple";
    // Over a plate of the control's own (a full-size filled subview drawn under its content), not under it.
    CALayer *plate = nil;
    if (!CLDHasFill(b))
        for (UIView *v in b.subviews) {
            if (v.hidden || v.alpha < 0.05 || !CLDHasFill(v)) continue;
            if (v.bounds.size.width >= W * 0.95 && v.bounds.size.height >= H * 0.95) {
                plate = v.layer;
                if (v.layer.cornerRadius > 0) { clip.cornerRadius = v.layer.cornerRadius; clip.cornerCurve = v.layer.cornerCurve; }
                clip.frame = v.frame;
            }
            break;   // only the bottom-most subview can be a plate
        }
    if (plate) [b.layer insertSublayer:clip above:plate];
    else [b.layer insertSublayer:clip atIndex:0];
    if (plate) p = CGPointMake(p.x - clip.frame.origin.x, p.y - clip.frame.origin.y);
    CGFloat R = hypot(MAX(p.x, W - p.x), MAX(p.y, H - p.y));
    CAShapeLayer *disc = [CAShapeLayer layer];
    disc.frame = CGRectMake(p.x - R, p.y - R, 2 * R, 2 * R);
    disc.path = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(0, 0, 2 * R, 2 * R)].CGPath;
    UIColor *ink = [b isKindOfClass:UIButton.class] ? ([(UIButton *)b titleColorForState:UIControlStateNormal] ?: b.tintColor) : UIColor.labelColor;
    ink = [ink ?: UIColor.labelColor resolvedColorWithTraitCollection:b.traitCollection];
    disc.fillColor = [ink colorWithAlphaComponent:0.16].CGColor;
    [clip addSublayer:disc];
    CAMediaTimingFunction *emphasized = [CAMediaTimingFunction functionWithControlPoints:0.2 :0 :0 :1];
    CABasicAnimation *grow = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
    grow.fromValue = @0.08; grow.toValue = @1; grow.duration = 0.45; grow.timingFunction = emphasized;
    CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
    fade.fromValue = @1; fade.toValue = @0; fade.beginTime = 0.3; fade.duration = 0.35;
    fade.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    CAAnimationGroup *g = [CAAnimationGroup animation];
    g.animations = @[grow, fade]; g.duration = 0.65;
    g.fillMode = kCAFillModeForwards; g.removedOnCompletion = NO;
    [CATransaction begin];
    [CATransaction setCompletionBlock:^{ [clip removeFromSuperlayer]; }];
    [disc addAnimation:g forKey:@"cld.ripple"];
    [CATransaction commit];
}
static void CLDRippleTouch(UIButton *b, NSSet<UITouch *> *touches) {
    @try {
        UITouch *t = touches.anyObject;
        if (t && CLDRippleWanted(b)) CLDRippleAt(b, [t locationInView:b]);
    } @catch (__unused NSException *e) {}
}

// 19.12 (owner, Saved 331599, 331614: «ВЕСЬ ИНТЕРФЕЙС ДОЛЖЕН БЫТЬ ПО ГАЙДЛАЙНАМ И МД3»): the mod's own tappable controls —
// tiles, chips, sheet rows, the profile's capsules and buttons, the music mini player, the compose button — get the same
// wave in every design, from the finger, inside their own shape. CLDRowView draws its own (with the hold morph);
// switches, sliders and segmented controls keep the system's feedback. Decided once per class.
// 24.12 (Saved 337741: «таббар мд3: убери эффект волны при нажатии»): not the tabs of the bar either: the reference's have none.
static BOOL CLDOwnRippleClass(Class c) {
    static CFMutableDictionaryRef seen;
    if (!seen) seen = CFDictionaryCreateMutable(NULL, 0, NULL, NULL);
    const void *v = CFDictionaryGetValue(seen, (__bridge const void *)c);
    if (v) return v == (const void *)2;
    NSString *n = NSStringFromClass(c);
    BOOL want = [n hasPrefix:@"CLD"] && ![n isEqualToString:@"CLDRowView"] && ![n isEqualToString:@"CLDM3Item"] && ![n containsString:@"Slider"] &&
                ![n containsString:@"Toggle"] && ![n containsString:@"Segment"] && ![n containsString:@"Switch"];
    CFDictionarySetValue(seen, (__bridge const void *)c, want ? (const void *)2 : (const void *)1);
    return want;
}
static BOOL CLDOwnRippleWanted(UIControl *b) {
    if (!b.window || !b.enabled || b.hidden || b.alpha < 0.05) return NO;
    CGSize s = b.bounds.size;
    return s.width >= 24 && s.height >= 20 && s.width <= 900 && s.height <= 400 && CLDOwnRippleClass(object_getClass(b));
}
%hook UIControl
- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    %orig;
    @try {
        UITouch *t = touches.anyObject;
        if (t && CLDOwnRippleWanted((UIControl *)self)) CLDRippleAt((UIControl *)self, [t locationInView:(UIView *)self]);
    } @catch (__unused NSException *e) {}
}
%end

%group TikTokButtons
%hook TUXButton
- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event { %orig; CLDRippleTouch((UIButton *)self, touches); }
%end
%hook AWEButton
- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event { %orig; CLDRippleTouch((UIButton *)self, touches); }
%end
%end

%ctor {
    if (CLDModDisabled()) return;
    %init;
    if (objc_getClass("TUXButton") && objc_getClass("AWEButton")) %init(TikTokButtons);
}
