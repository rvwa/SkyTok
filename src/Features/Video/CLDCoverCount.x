// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// The play count at the foot of a profile's covers (24.12, Saved 337739: «текст не видно»).
//
// Two reasons it could not be read. TikTok asks for «white over a picture» by name, and the mod's theme gave it the theme's own
// ink (CLDAccentTint.x: such colours are left alone now). And nothing dark was seen under it on a light cover, whatever TikTok
// draws there. A fade of the mod's lies under the count, only while the count shows: white on it reads at 4.5 : 1 even on
// a white cover.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDSafeKV.h"

static const void *kFadeKey = &kFadeKey;
static const CGFloat kFadeH = 72;

static UIView *CLDPart(id cell, NSString *key) {
    id v = CLDSafeKV(cell, key);
    return [v isKindOfClass:UIView.class] ? v : nil;
}

static void CLDCountFade(UICollectionViewCell *cell) {
    UIView *cv = cell.contentView;
    CAGradientLayer *fade = objc_getAssociatedObject(cell, kFadeKey);
    UILabel *count = (UILabel *)CLDPart(cell, @"countLabel");
    BOOL seen = [count isKindOfClass:UILabel.class] && count.superview && !count.hidden && count.alpha > 0.05
             && (count.text.length || count.attributedText.length) && cv.bounds.size.width >= 60 && cv.bounds.size.height > kFadeH;
    // the count sits at the cover's foot; where TikTok puts it elsewhere there is nothing to darken
    if (seen) seen = [count isDescendantOfView:cv] && CGRectGetMidY([count convertRect:count.bounds toView:cv]) > cv.bounds.size.height - 34;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (!seen) { fade.hidden = YES; [CATransaction commit]; return; }
    if (!fade) {
        fade = [CAGradientLayer layer];
        fade.name = @"cld.countFade";
        NSMutableArray *c = [NSMutableArray array];
        for (NSNumber *a in @[@0, @0.12, @0.34, @0.58, @0.68]) [c addObject:(id)[UIColor colorWithWhite:0 alpha:a.doubleValue].CGColor];
        fade.colors = c;
        fade.locations = @[@0, @0.25, @0.48, @0.7, @1];
        objc_setAssociatedObject(cell, kFadeKey, fade, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    CALayer *top = count.layer;   // the count's own layer or the box it is in, whichever lies in the content view
    while (top.superlayer && top.superlayer != cv.layer) top = top.superlayer;
    UIView *icon = CLDPart(cell, @"iconView");
    CALayer *il = icon.superview == cv ? icon.layer : nil;
    NSArray<CALayer *> *all = cv.layer.sublayers;
    if (il && [all indexOfObjectIdenticalTo:il] < [all indexOfObjectIdenticalTo:top]) top = il;
    if (top.superlayer == cv.layer) {
        NSUInteger at = [all indexOfObjectIdenticalTo:top], mine = [all indexOfObjectIdenticalTo:fade];
        if (fade.superlayer != cv.layer || mine > at) [cv.layer insertSublayer:fade below:top];
    }
    CGRect f = CGRectMake(0, cv.bounds.size.height - kFadeH, cv.bounds.size.width, kFadeH);
    if (!CGRectEqualToRect(fade.frame, f)) fade.frame = f;
    fade.hidden = NO;
    [CATransaction commit];
}

%hook AWEUserWorkCollectionViewCell
- (void)layoutSubviews {
    %orig;
    @try { CLDCountFade((UICollectionViewCell *)self); } @catch (__unused NSException *e) {}
}
- (void)showIconAndCount {
    %orig;
    @try { CLDCountFade((UICollectionViewCell *)self); } @catch (__unused NSException *e) {}
}
- (void)hideIconAndCount {
    %orig;
    @try { CLDCountFade((UICollectionViewCell *)self); } @catch (__unused NSException *e) {}
}
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    %init;
}
