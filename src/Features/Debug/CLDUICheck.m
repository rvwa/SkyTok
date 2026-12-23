// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// 2.1.62 (owner: «добавь детект логов странного отображения интерфейса»): every 20 s while the app is in front, the screen
// on top is looked over for what a person would call «drawn wrong», and what is found goes to the server as a report
// (once per screen and kind in a run, through CLDAutoReport.m):
//   • overlap: a view of the mod lying over a piece of TikTok's text or a button (more than a third of the smaller one);
//   • bad frame: a view of the mod with a NaN, endless or huge frame;
//   • dead cover: a visible view nearly the size of the window, in front of the screen, that takes no touch and is not
//     see-through (the «nothing can be pressed» case).
// Cheap: one walk of at most 2500 views, only of the key window, only while the app is active.
#import <UIKit/UIKit.h>
#import "CLDLogger.h"
#import "CLDSettings.h"

void CLDAutoReportUI(NSString *kind, NSString *text);   // CLDAutoReport.m
BOOL CLDModDisabled(void);

static BOOL CLDUIOurs(UIView *v) {
    for (UIView *x = v; x; x = x.superview) if ([NSStringFromClass(x.class) hasPrefix:@"CLD"]) return YES;
    return NO;
}
static BOOL CLDUIShown(UIView *v, UIWindow *w) {
    for (UIView *x = v; x && x != w; x = x.superview) if (x.hidden || x.alpha < 0.05) return NO;
    return YES;
}
static NSString *CLDUIDesc(UIView *v, UIWindow *w) {
    CGRect r = [v convertRect:v.bounds toView:w];
    NSString *text = [v isKindOfClass:UILabel.class] ? ((UILabel *)v).text : [v isKindOfClass:UIButton.class] ? [(UIButton *)v titleForState:UIControlStateNormal] : nil;
    return [NSString stringWithFormat:@"%@ %@%@ in %@", NSStringFromClass(v.class), NSStringFromCGRect(r),
            text.length ? [NSString stringWithFormat:@" «%@»", text.length > 30 ? [text substringToIndex:30] : text] : @"",
            v.superview ? NSStringFromClass(v.superview.class) : @"-"];
}

// 22.12 (server, 2.1.171: «CLDSoundBlock over «73» in AWEFeedVideoButton» on the music sheet): TikTok's label lies under a
// sheet of TikTok's that ours sits in — the sheet covers it, not ours. A view of TikTok's between ours and the common
// ancestor that is opaque (or blurred) and covers the place says so.
static BOOL CLDUIUnderTheirSheet(UIView *m, UIView *t, CGRect x, UIWindow *w) {
    for (UIView *p = m.superview; p && p != w; p = p.superview) {
        if ([t isDescendantOfView:p]) return NO;   // the common ancestor: nothing of TikTok's in between
        if (CLDUIOurs(p)) continue;
        UIColor *c = p.backgroundColor;
        BOOL solid = [p isKindOfClass:UIVisualEffectView.class] || (c && CGColorGetAlpha(c.CGColor) > 0.9);
        if (solid && !p.hidden && p.alpha > 0.9 && CGRectContainsRect([p convertRect:p.bounds toView:w], x)) return YES;
    }
    return NO;
}

static void CLDUICheckNow(void) {
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    UIWindow *w = nil;
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
        if (![sc isKindOfClass:UIWindowScene.class] || sc.activationState != UISceneActivationStateForegroundActive) continue;
        for (UIWindow *x in ((UIWindowScene *)sc).windows) if (x.isKeyWindow) w = x;
    }
    if (!w) return;
    UIViewController *top = w.rootViewController;
    while (top.presentedViewController) top = top.presentedViewController;
    NSString *screen = top ? NSStringFromClass(top.class) : @"?";
    static NSMutableSet<NSString *> *told;
    if (!told) told = [NSMutableSet set];

    NSMutableArray<UIView *> *ours = [NSMutableArray array], *theirs = [NSMutableArray array];
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:w];
    NSUInteger seen = 0;
    CGRect wb = w.bounds;
    UIView *cover = nil;
    while (q.count && seen < 2500) {
        UIView *v = q.lastObject; [q removeLastObject];
        seen++;
        if (v.hidden || v.alpha < 0.05) continue;
        CGRect f = v.frame;
        BOOL mine = [NSStringFromClass(v.class) hasPrefix:@"CLD"];
        if (mine && (isnan(f.origin.x) || isnan(f.origin.y) || isnan(f.size.width) || isnan(f.size.height) || isinf(f.size.width) ||
                     f.size.width > 20000 || f.size.height > 20000)) {
            NSString *k = [@"frame|" stringByAppendingString:NSStringFromClass(v.class)];
            if (![told containsObject:k]) { [told addObject:k]; CLDAutoReportUI(@"bad frame", [NSString stringWithFormat:@"%@ on %@", CLDUIDesc(v, w), screen]); }
            continue;
        }
        if (mine && (v.bounds.size.width >= 12 && v.bounds.size.height >= 12)) [ours addObject:v];
        else if (!CLDUIOurs(v) && ([v isKindOfClass:UILabel.class] || [v isKindOfClass:UIButton.class]) && v.bounds.size.width >= 16 && v.bounds.size.height >= 10) [theirs addObject:v];
        // a big, opaque, touch-less view in front of everything that came before it
        if (v != w && !v.userInteractionEnabled && v.backgroundColor && CGColorGetAlpha(v.backgroundColor.CGColor) > 0.9) {
            CGRect r = [v convertRect:v.bounds toView:w];
            if (r.size.width >= wb.size.width * 0.95 && r.size.height >= wb.size.height * 0.9 && CLDUIShown(v, w)) cover = v;
        }
        [q addObjectsFromArray:v.subviews];
    }
    // 2.1.78 (reports: «ui dead cover: TTKMediaBusinessCoverImageView…»): TikTok's own full-screen covers (a video's
    // picture before it plays, a live preview) are not the mod's doing; only a cover of ours is reported
    // 2.1.137: the video's ambient glow lies over the player on purpose, takes no touch and lets the picture show through
    // (~100 reports a day from 2.1.136 said only that)
    if (cover && [NSStringFromClass(cover.class) isEqualToString:@"CLDAmbientGlow"]) cover = nil;
    if (cover && CLDUIOurs(cover)) {
        NSString *k = [@"cover|" stringByAppendingString:screen];
        if (![told containsObject:k]) { [told addObject:k]; CLDAutoReportUI(@"dead cover", [NSString stringWithFormat:@"%@ on %@", CLDUIDesc(cover, w), screen]); }
    }
    // overlaps: a piece of the mod over TikTok's text or buttons
    // 2.1.69 (1500 reports a day from 2.1.67, nearly all of them by design): the mod's own screens and sheets (the menu,
    // the check window, any sheet), what replaces TikTok's own piece on purpose (the tab bar, the glass, the veil of the
    // motion blur, the loader, the banner player, the konatas) and anything a tap at TikTok's piece would not reach are
    // not an overlap.
    static NSSet<NSString *> *meant;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        // 2.1.77 (server logs 06.12: 3000 «overlap» reports a day, the tab bar's among them): the names were wrong
        // (CLDMNTabBar for CLDM3TabBar), so the mod's own tab bar was reported on every screen; the menu's rows and
        // surfaces sit in the mod's own sheets.
        meant = [NSSet setWithArray:@[@"CLDM3TabBar", @"CLDM3Item", @"CLDSurfaceView", @"CLDRowView", @"CLDBarRim", @"CLDLiveBlur", @"CLDKonataView", @"CLDKonataStage",
                                      @"CLDMotionVeil", @"CLDMorphLoader", @"CLDGlassBackdrop", @"CLDGlassPlate", @"CLDBannerPlayerView",
                                      @"CLDSeekWaveView", @"CLDParticleView", @"CLDOwnButton", @"CLDTranslateButton", @"CLDEntryRow",
                                      @"CLDComposeFAB"]];   // 22.12: Material's floating button lies over the list on purpose
    });
    for (UIView *m in ours) {
        if (!CLDUIShown(m, w) || m.bounds.size.width * m.bounds.size.height > wb.size.width * wb.size.height * 0.3) continue;   // full-screen layers of ours are meant to cover
        BOOL skip = NO;
        UIView *root = m;
        for (UIView *x = m; x && x != w; x = x.superview) {
            if ([meant containsObject:NSStringFromClass(x.class)]) { skip = YES; break; }
            if ([NSStringFromClass(x.class) hasPrefix:@"CLD"]) root = x;
        }
        if (skip) continue;
        CGRect rr = [root convertRect:root.bounds toView:w];
        if (rr.size.width * rr.size.height >= wb.size.width * wb.size.height * 0.6) continue;   // inside a screen / sheet of ours
        for (UIResponder *r = m.nextResponder; r; r = r.nextResponder)
            if ([r isKindOfClass:UIViewController.class]) { if ([NSStringFromClass(r.class) hasPrefix:@"CLD"]) skip = YES; break; }
        if (skip) continue;
        CGRect a = [m convertRect:m.bounds toView:w];
        for (UIView *t in theirs) {
            if ([t isDescendantOfView:m] || [m isDescendantOfView:t] || !CLDUIShown(t, w)) continue;
            CGRect b = [t convertRect:t.bounds toView:w];
            CGRect x = CGRectIntersection(a, b);
            if (CGRectIsNull(x)) continue;
            if (CLDUIUnderTheirSheet(m, t, x, w)) continue;
            CGFloat small = MIN(a.size.width * a.size.height, b.size.width * b.size.height);
            if (small <= 0 || x.size.width * x.size.height < small / 3) continue;
            UIView *hit = [w hitTest:CGPointMake(CGRectGetMidX(x), CGRectGetMidY(x)) withEvent:nil];
            BOOL solid = m.backgroundColor && CGColorGetAlpha(m.backgroundColor.CGColor) > 0.5;
            if (!solid && (!hit || !([hit isDescendantOfView:m] || hit == m))) continue;   // see-through and not in the way of a tap
            NSString *k = [NSString stringWithFormat:@"overlap|%@|%@|%@", screen, NSStringFromClass(m.class), NSStringFromClass(t.class)];
            if ([told containsObject:k]) continue;
            [told addObject:k];
            CLDAutoReportUI(@"overlap", [NSString stringWithFormat:@"%@\n  over %@\n  on %@", CLDUIDesc(m, w), CLDUIDesc(t, w), screen]);
        }
    }
}

__attribute__((constructor)) static void CLDUICheckStart(void) {
    if (CLDModDisabled()) return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        NSTimer *t = [NSTimer scheduledTimerWithTimeInterval:45 repeats:YES block:^(__unused NSTimer *x) {
            @try { CLDUICheckNow(); } @catch (__unused NSException *e) {}
        }];
        t.tolerance = 10;
    });
}
