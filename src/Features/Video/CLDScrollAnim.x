// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// «Анимация листания» (feed.scrollAnim, 2.1.6, owner: «анимация скролла видео: стопка (след. видео ложится сверху), куб
// (видео поворачиваются гранями) — как твик на iOS для перелистывания рабочих столов»). The feed (AWENewFeedTableView,
// one video per page) keeps scrolling exactly as TikTok scrolls it; only how its pages LOOK on the way changes, from each
// page's place relative to the screen (p: 0 on screen, −1 one page up, +1 one page down):
//   • Стопка — the page being left stays where it is, sinks a little and dims, and the next one slides over it;
//   • Куб — the two pages are faces of a cube turning about their shared edge, the face turning away in shade.
// Only layer transforms of the cells: TikTok's layout, touches and playback are untouched; at rest every page is flat.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDSettings.h"

static NSInteger CLDScrollMode(void) {
    NSInteger m = [CLDSettings.shared integerForKey:@"feed.scrollAnim"];
    return m >= 0 && m <= 2 ? m : 0;
}

static const void *kShadeKey = &kShadeKey;   // on a cell: our dimming layer
static CALayer *CLDShade(UIView *cell) {
    CALayer *s = objc_getAssociatedObject(cell, kShadeKey);
    if (!s) {
        s = [CALayer layer];
        s.backgroundColor = UIColor.blackColor.CGColor;
        s.opacity = 0;
        s.name = @"cld.scrollShade";
        s.zPosition = 1000;
        objc_setAssociatedObject(cell, kShadeKey, s, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (s.superlayer != cell.layer) [cell.layer addSublayer:s];
    s.frame = cell.layer.bounds;
    return s;
}

static void CLDFlat(UIView *cell) {
    if (!CATransform3DIsIdentity(cell.layer.transform)) cell.layer.transform = CATransform3DIdentity;
    if (cell.layer.zPosition != 0) cell.layer.zPosition = 0;
    CALayer *s = objc_getAssociatedObject(cell, kShadeKey);
    if (s && s.opacity != 0) s.opacity = 0;
}

static void CLDScrollApply(UITableView *tv) {
    NSInteger mode = CLDScrollMode();
    CGFloat H = tv.bounds.size.height;
    if (H < 100) return;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    for (UITableViewCell *cell in tv.visibleCells) {
        if (mode == 0 || UIAccessibilityIsReduceMotionEnabled()) { CLDFlat(cell); continue; }
        CGFloat p = (cell.frame.origin.y - tv.contentOffset.y) / H;
        if (fabs(p) < 0.001 || fabs(p) >= 1) { CLDFlat(cell); continue; }
        if (mode == 1) {
            // Stack: the page above (p < 0) is the one being covered — held in place, sinking and dimming.
            if (p < 0) {
                CGFloat k = -p;
                CATransform3D t = CATransform3DMakeTranslation(0, k * H, 0);
                t = CATransform3DScale(t, 1 - 0.08 * k, 1 - 0.08 * k, 1);
                cell.layer.transform = t;
                cell.layer.zPosition = -1;
                CLDShade(cell).opacity = 0.55 * k;
            } else {
                cell.layer.transform = CATransform3DIdentity;
                cell.layer.zPosition = 1;
                CLDShade(cell).opacity = 0;
            }
        } else {
            // Cube: each page turns about the edge it shares with its neighbour; the turning-away face darkens.
            CGFloat pivot = p < 0 ? H / 2 : -H / 2;
            CATransform3D t = CATransform3DIdentity;
            t.m34 = -1.0 / (H * 2.2);
            t = CATransform3DTranslate(t, 0, pivot, 0);
            t = CATransform3DRotate(t, -p * M_PI_2, 1, 0, 0);
            t = CATransform3DTranslate(t, 0, -pivot, 0);
            cell.layer.transform = t;
            cell.layer.zPosition = 0;
            CLDShade(cell).opacity = 0.6 * fabs(p);
        }
    }
    [CATransaction commit];
}

%hook AWENewFeedTableView
- (void)setContentOffset:(CGPoint)o {
    %orig;
    @try { CLDScrollApply((UITableView *)self); } @catch (__unused NSException *e) {}
}
- (void)layoutSubviews {
    %orig;
    @try { CLDScrollApply((UITableView *)self); } @catch (__unused NSException *e) {}
}
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    if (objc_getClass("AWENewFeedTableView")) %init;
}
