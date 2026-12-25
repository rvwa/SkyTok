#import <objc/runtime.h>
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
void CLDAutoReportSOS(NSString *text);
NSString *CLDFontOdd(UIView *root);   // CLDFontHook.x
BOOL CLDModDisabled(void);

static NSString *CLDTWView(UIView *v) {
    return [NSString stringWithFormat:@"%@ %@ a%.2f%@%@%@", NSStringFromClass(v.class), NSStringFromCGRect(v.frame), v.alpha,
            v.hidden ? @" hidden" : @"", v.userInteractionEnabled ? @"" : @" no-touch",
            v.gestureRecognizers.count ? [NSString stringWithFormat:@" g%lu", (unsigned long)v.gestureRecognizers.count] : @""];
}

static NSString *CLDTWReport(NSString *head, UIWindow *w, CGPoint p, UIView *hit) {
    NSMutableString *o = [NSMutableString stringWithFormat:@"%@ at %@ in %@\n", head, NSStringFromCGPoint(p), NSStringFromClass(w.class)];
    UIResponder *fr = nil;
    @try { fr = [w valueForKey:@"firstResponder"]; } @catch (__unused NSException *e) {}
    [o appendFormat:@"first responder: %@\n", fr ? NSStringFromClass(fr.class) : @"-"];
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
    // 2.1.137 (owner 15.12: «зависание не пофикшено»; reports of 2.1.136: the taps reach the right cell in a chat, and
    // nothing reacts): a gesture that never ended blocks every other one in its window. The report names the gestures on
    // the finger's path with their state, and any gesture in the window held in «began» / «changed».
    [o appendString:@"-- gestures on the path --\n"];
    NSUInteger gn = 0;
    for (UIView *v = hit; v && gn < 24; v = v.superview)
        for (UIGestureRecognizer *g in v.gestureRecognizers) {
            if (gn++ >= 24) break;
            [o appendFormat:@"%@ on %@ state %ld%@%@%@\n", NSStringFromClass(g.class), NSStringFromClass(v.class), (long)g.state,
                            g.enabled ? @"" : @" off", g.cancelsTouchesInView ? @"" : @" passes", g.delaysTouchesBegan ? @" delays" : @""];
        }
    [o appendString:@"-- gestures held in the window --\n"];
    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:w];
    NSUInteger walked = 0, held = 0;
    while (queue.count && walked < 6000 && held < 12) {
        UIView *v = queue.lastObject;
        [queue removeLastObject];
        walked++;
        for (UIGestureRecognizer *g in v.gestureRecognizers)
            if (g.state == UIGestureRecognizerStateBegan || g.state == UIGestureRecognizerStateChanged) {
                held++;
                [o appendFormat:@"%@ on %@ state %ld\n", NSStringFromClass(g.class), CLDTWView(v), (long)g.state];
            }
        [queue addObjectsFromArray:v.subviews];
    }
    if (!held) [o appendFormat:@"(none in %lu views)\n", (unsigned long)walked];
    [o appendString:@"-- screens --\n"];
    for (int i = 0; top && i < 8; i++) {
        [o appendFormat:@"%@%@\n", NSStringFromClass(top.class), top.isBeingPresented || top.isBeingDismissed ? @" (moving)" : @""];
        top = top.presentedViewController;
    }
    return o;
}

// 2.1.62 (the server got 844 «6 taps» reports in a day: double-tap likes, a photo album leafed through, taps on a live):
// only taps that NOTHING took count — no gesture recognised them and they did not land on an enabled control. Six of those
// within four seconds, anywhere, are a screen that does not answer.
static __weak UIWindow *gLastTapW;
static CGPoint gLastTapP;
static double gDeadAt[6];
static int gDeadN;
static double gLastReport;
// 2.1.117: a view of TikTok's that reads touches itself (TUXToggle: touchesEnded, no recogniser) takes the tap too
static BOOL CLDTWOwnTouches(UIView *v) {
    static IMP base;
    if (!base) base = class_getMethodImplementation(UIView.class, @selector(touchesEnded:withEvent:));
    NSString *cn = NSStringFromClass(v.class);
    if ([cn hasPrefix:@"UI"] || [cn hasPrefix:@"_UI"]) return NO;
    return class_getMethodImplementation(v.class, @selector(touchesEnded:withEvent:)) != base;
}
static BOOL CLDTWGestureTook(UITouch *t) {
    for (UIGestureRecognizer *g in t.gestureRecognizers)
        if (g.enabled && (g.state == UIGestureRecognizerStateBegan || g.state == UIGestureRecognizerStateChanged || g.state == UIGestureRecognizerStateEnded)) return YES;
    return NO;
}
// 22.12 (server, 43 «touches not handled» on 2.1.160–2.1.175, most on a cell of the share sheet's friends row, a story, a
// chat's video cell): the tap's own action reloads the cell or moves on to the next story, and the view the finger was on
// leaves the window — looked at after the tap, its chain no longer reached the cell. It is looked at before the tap now.
static BOOL CLDTWViewTakes(UITouch *t) {
    for (UIView *v = t.view; v; v = v.superview) {
        if (CLDTWOwnTouches(v)) return YES;
        if ([v isKindOfClass:UIControl.class]) return ((UIControl *)v).enabled;
        if ([v isKindOfClass:UITableViewCell.class] || [v isKindOfClass:UICollectionViewCell.class]) return YES;   // selection is not a gesture
        // 19.12, 2.1.168 (owner: the freeze in chats sends nothing): a tap on a text input counted as taken, and a chat is
        // mostly its input and its cells — the stuck screen never reached six. An input takes a tap only when it has the
        // focus (a working one gets it from the tap's own gesture, seen above).
        if ([v isKindOfClass:UITextView.class] || [v isKindOfClass:UITextField.class]) return v.isFirstResponder;
    }
    return NO;
}

void CLDTrailTap(void);
%hook UIApplication
- (void)sendEvent:(UIEvent *)event {
    BOOL viewTook = NO;
    if (event.type == UIEventTypeTouches) {
        UITouch *t0 = event.allTouches.anyObject;
        if (t0.phase == UITouchPhaseEnded && event.allTouches.count == 1 && t0.tapCount == 1)
            @try { viewTook = CLDTWViewTakes(t0); } @catch (__unused NSException *e) {}
    }
    %orig;
    if (event.type != UIEventTypeTouches) return;
    UITouch *t = event.allTouches.anyObject;
    if (t.phase == UITouchPhaseEnded) CLDTrailTap();   // 2.1.117: the freeze trail (CLDAutoReport.m)
    // 2.1.117 (server 10.12: every «6 taps» report of 2.1.116 was a screen that answered): a double tap is a like, not a
    // knock on a dead screen
    if (t.phase != UITouchPhaseEnded || event.allTouches.count != 1 || t.tapCount != 1) return;
    UIWindow *w = t.window;
    NSString *wc = w ? NSStringFromClass(w.class) : @"";
    if (!w || [wc containsString:@"Keyboard"] || [wc containsString:@"TextEffects"]) return;
    gLastTapW = w;
    gLastTapP = [t locationInView:w];
    if (w.windowLevel >= UIWindowLevelAlert + 900) return;   // the mod's own cards that wait on purpose (the alarm joke: 5 s)
    if (viewTook || CLDTWGestureTook(t) || CLDTWViewTakes(t)) { gDeadN = 0; return; }
    double now = CACurrentMediaTime();
    gDeadAt[gDeadN % 6] = now;
    gDeadN++;
    if (gDeadN < 6 || now - gDeadAt[(gDeadN - 6) % 6] > 4 || now - gLastReport < 600) return;
    gDeadN = 0;
    gLastReport = now;
    @try {
        CGPoint p = [t locationInView:w];
        UIView *hit = [w hitTest:p withEvent:nil];
        NSString *r = CLDTWReport(@"touches not handled: 6 taps nothing took in 4 s", w, p, hit);
        CLDLog(@"touch watch: 6 taps nothing took, report sent (hit %@)", hit ? NSStringFromClass(hit.class) : @"nothing");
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

// 2.1.168: two screenshots within 12 s are the user's own «send a freeze report» that needs no touch (CLDAutoReport.m).
static void CLDTWScreenshot(void) {
    static double lastShot;
    double now = CACurrentMediaTime();
    BOOL sos = lastShot > 0 && now - lastShot < 12;
    lastShot = sos ? 0 : now;
    if (!sos) return;
    @try {
        UIWindow *w = gLastTapW;
        if (!w) for (UIWindow *x in UIApplication.sharedApplication.windows) if (x.isKeyWindow) { w = x; break; }
        CGPoint p = gLastTapW ? gLastTapP : CGPointMake(CGRectGetMidX(w.bounds), CGRectGetMidY(w.bounds));
        UIView *hit = w ? [w hitTest:p withEvent:nil] : nil;
        NSString *body = CLDTWReport(@"SOS: two screenshots in 12 s (the user's freeze report), last tap", w, p, hit), *odd = CLDFontOdd(w);
        CLDAutoReportSOS(odd ? [body stringByAppendingFormat:@"-- texts not in the chosen font --\n%@", odd] : body);
        [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
    } @catch (__unused NSException *e) {}
}

%ctor {
    if (CLDModDisabled()) return;
    %init;
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationUserDidTakeScreenshotNotification object:nil
                                                     queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) { CLDTWScreenshot(); }];
}
