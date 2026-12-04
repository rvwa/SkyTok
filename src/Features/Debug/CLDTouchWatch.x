// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// 2.1.61 (owner: «зависание триггерится от каждого действия, ты просто не можешь нажимать ничего, те же частицы дождя
// идут»; the server got no freeze report at all): a screen that takes no touch while the main thread still answers is
// not seen by the watchdog (CLDAutoReport.m). Here every touch that begins is noted (where it landed, cheap); six taps
// within four seconds on the same spot of a window that is not the keyboard are a stuck screen, and what is in front
// goes to the server at once: every window (class, level, alpha, touches on?), the views under the finger up to their
// window, the screen on top and what it presents. At most 3 a run (CLDAutoReportTouches).
#import <UIKit/UIKit.h>
#import "CLDSettings.h"
#import "CLDLogger.h"

void CLDAutoReportTouches(NSString *text);
BOOL CLDModDisabled(void);

static NSString *CLDTWView(UIView *v) {
    return [NSString stringWithFormat:@"%@ %@ a%.2f%@%@%@", NSStringFromClass(v.class), NSStringFromCGRect(v.frame), v.alpha,
            v.hidden ? @" hidden" : @"", v.userInteractionEnabled ? @"" : @" no-touch",
            v.gestureRecognizers.count ? [NSString stringWithFormat:@" g%lu", (unsigned long)v.gestureRecognizers.count] : @""];
}

static NSString *CLDTWReport(UIWindow *w, CGPoint p, UIView *hit) {
    NSMutableString *o = [NSMutableString stringWithFormat:@"touches not handled: 6 taps in 4 s at %@ in %@\n",
                          NSStringFromCGPoint(p), NSStringFromClass(w.class)];
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    if (UIApplication.sharedApplication.isIgnoringInteractionEvents) [o appendString:@"app is IGNORING interaction events\n"];
#pragma clang diagnostic pop
    [o appendString:@"-- windows (back to front) --\n"];
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if (![s isKindOfClass:UIWindowScene.class]) continue;
        NSArray *ws = [((UIWindowScene *)s).windows sortedArrayUsingComparator:^NSComparisonResult(UIWindow *a, UIWindow *b) {
            return a.windowLevel < b.windowLevel ? NSOrderedAscending : a.windowLevel > b.windowLevel ? NSOrderedDescending : NSOrderedSame;
        }];
        for (UIWindow *x in ws)
            [o appendFormat:@"%.0f %@%@ root=%@\n", x.windowLevel, CLDTWView(x), x.isKeyWindow ? @" KEY" : @"",
                            x.rootViewController ? NSStringFromClass(x.rootViewController.class) : @"-"];
    }
    [o appendString:@"-- under the finger (hit → window) --\n"];
    int n = 0;
    for (UIView *v = hit; v && n < 40; v = v.superview, n++) [o appendFormat:@"%@\n", CLDTWView(v)];
    if (!hit) [o appendString:@"(nothing: the window gave no view)\n"];
    // what is drawn over the point in the key window, top first (a view that covers it without taking touches is a clue too)
    [o appendString:@"-- top views at the point in the window --\n"];
    NSMutableArray<UIView *> *stack = [NSMutableArray arrayWithObject:w];
    NSMutableArray<UIView *> *over = [NSMutableArray array];
    NSUInteger seen = 0;
    while (stack.count && seen < 6000) {
        UIView *v = stack.lastObject; [stack removeLastObject];
        seen++;
        if (v.hidden || v.alpha < 0.01) continue;
        CGPoint q = [w convertPoint:p toView:v];
        if (![v pointInside:q withEvent:nil] && v.clipsToBounds) continue;
        if (CGRectContainsPoint(v.bounds, q)) [over addObject:v];
        [stack addObjectsFromArray:v.subviews];
    }
    for (NSUInteger i = over.count; i > 0 && over.count - i < 12; i--) [o appendFormat:@"%@\n", CLDTWView(over[i - 1])];
    UIViewController *top = w.rootViewController;
    [o appendString:@"-- screens --\n"];
    for (int i = 0; top && i < 8; i++) {
        [o appendFormat:@"%@%@\n", NSStringFromClass(top.class), top.isBeingPresented || top.isBeingDismissed ? @" (moving)" : @""];
        top = top.presentedViewController;
    }
    return o;
}

static double gTapAt[6];
static CGPoint gTapPt[6];
static int gTapN;
static double gLastReport;

%hook UIApplication
- (void)sendEvent:(UIEvent *)event {
    %orig;
    if (event.type != UIEventTypeTouches) return;
    UITouch *t = event.allTouches.anyObject;
    if (t.phase != UITouchPhaseBegan || event.allTouches.count != 1) return;
    UIWindow *w = t.window;
    NSString *wc = w ? NSStringFromClass(w.class) : @"";
    if (!w || [wc containsString:@"Keyboard"] || [wc containsString:@"TextEffects"]) return;
    double now = CACurrentMediaTime();
    CGPoint p = [t locationInView:w];
    // the same spot (40 pt) again and again
    if (gTapN && hypot(p.x - gTapPt[(gTapN - 1) % 6].x, p.y - gTapPt[(gTapN - 1) % 6].y) > 40) gTapN = 0;
    gTapAt[gTapN % 6] = now;
    gTapPt[gTapN % 6] = p;
    gTapN++;
    if (gTapN < 6 || now - gTapAt[(gTapN - 6) % 6] > 4 || now - gLastReport < 600) return;
    gTapN = 0;
    gLastReport = now;
    @try {
        UIView *hit = [w hitTest:p withEvent:event];
        NSString *r = CLDTWReport(w, p, hit);
        CLDLog(@"touch watch: 6 taps in one spot, report sent (hit %@)", hit ? NSStringFromClass(hit.class) : @"nothing");
        CLDAutoReportTouches(r);
    } @catch (__unused NSException *e) {}
}
%end

// A window over the app that takes no touch (the mod's overlays, the download island, TikTok's toasts) never becomes the
// key one: on a key window TikTok puts its sheets and menus, and on this one they could not be pressed.
%hook UIWindow
- (BOOL)canBecomeKeyWindow {
    UIWindow *w = (UIWindow *)self;
    if (!w.userInteractionEnabled && w.windowLevel > UIWindowLevelNormal) return NO;
    return %orig;
}
%end

%ctor {
    if (CLDModDisabled()) return;
    %init;
}
