// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// The theme TikTok shows now. TikTok keeps its own choice (light, dark, as on the phone) in TUXColor and overrides its windows
// with it, so the phone's style alone is wrong whenever the two differ. Unknown means light (owner, 22.12).
#import "CLDHostTheme.h"
#import "CLDTheme.h"
#import <objc/message.h>
#import <objc/runtime.h>

NSString * const CLDHostThemeDidChangeNotification = @"CLDHostThemeDidChangeNotification";

static UIWindow *CLDHostWindow(void) {
    UIWindow *any = nil;
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
        if (![sc isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)sc).windows) {
            if (w.isKeyWindow) return w;
            if (!any && !w.hidden) any = w;
        }
    }
    return any;
}

static BOOL CLDHostThemeRead(void) {
    Class tux = NSClassFromString(@"TUXColor");
    SEL style = NSSelectorFromString(@"appInterfaceStyle");
    if ([tux respondsToSelector:style]) {
        NSInteger v = ((NSInteger (*)(id, SEL))objc_msgSend)(tux, style);
        if (v == UIUserInterfaceStyleLight) return YES;
        if (v == UIUserInterfaceStyleDark) return NO;
        UIWindowScene *sc = CLDHostWindow().windowScene;   // «as on the phone»: the scene, below any window's override
        return (sc ? sc.traitCollection : UIScreen.mainScreen.traitCollection).userInterfaceStyle != UIUserInterfaceStyleDark;
    }
    return CLDHostWindow().traitCollection.userInterfaceStyle != UIUserInterfaceStyleDark;
}

// Every colour of the menu asks for the theme, some several times: the answer is read once per pass of the run loop.
static BOOL gLight = YES, gKnown, gFresh;
BOOL CLDHostThemeLight(void) {
    if (!NSThread.isMainThread) return gKnown ? gLight : YES;
    if (gFresh) return gLight;
    gLight = CLDHostThemeRead();
    gKnown = gFresh = YES;
    dispatch_async(dispatch_get_main_queue(), ^{ gFresh = NO; });
    return gLight;
}

#pragma mark - watching

BOOL CLDThemeStrongChanged(void);   // CLDTheme.m
static void CLDRepaintWith(UIView *root, NSDictionary *map);
static NSHashTable<UIView *> *gKept;
static int gTold = -1;   // the theme the open screens were painted in
static void CLDHostThemeCheck(void) {
    // the system flips the traits back and forth for its snapshots of an app in the background
    if (UIApplication.sharedApplication.applicationState == UIApplicationStateBackground) return;
    gFresh = NO;
    BOOL light = CLDHostThemeLight();
    if (gTold == light) return;
    BOOL first = gTold < 0;
    gTold = light;
    if (first || CLDTheme.shared.design != CLDDesignMaterial) return;
    [NSNotificationCenter.defaultCenter postNotificationName:CLDHostThemeDidChangeNotification object:nil userInfo:@{ @"wasLight": @(!light) }];
    for (UIView *v in gKept.allObjects) {
        v.overrideUserInterfaceStyle = light ? UIUserInterfaceStyleLight : UIUserInterfaceStyleDark;
        CLDRepaintRoles(v, !light);
    }
}
void CLDHostThemeKeep(UIView *root) {
    if (!root) return;
    if (!gKept) gKept = [NSHashTable weakObjectsHashTable];
    [gKept addObject:root];
    root.overrideUserInterfaceStyle = CLDTheme.shared.menuLight ? UIUserInterfaceStyleLight : UIUserInterfaceStyleDark;
    CLDHostThemeWatch();
}

@interface CLDThemeProbe : UIView
@end
@implementation CLDThemeProbe
- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    if (previous.userInterfaceStyle == self.traitCollection.userInterfaceStyle) return;
    dispatch_async(dispatch_get_main_queue(), ^{ CLDHostThemeCheck(); });   // TikTok sets its choice and its windows in one go
}
@end

void CLDHostThemeWatch(void) {
    static __weak CLDThemeProbe *probe;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        // «Increase Contrast» turned while a screen of the mod is open
        CLDThemeStrongChanged();
        [NSNotificationCenter.defaultCenter addObserverForName:UIAccessibilityDarkerSystemColorsStatusDidChangeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *x) {
            if (!CLDThemeStrongChanged() || CLDTheme.shared.design != CLDDesignMaterial) return;
            BOOL light = CLDHostThemeLight(), strong = UIAccessibilityDarkerSystemColorsEnabled();
            [NSNotificationCenter.defaultCenter postNotificationName:CLDHostThemeDidChangeNotification object:nil userInfo:@{ @"wasLight": @(light) }];
            for (UIView *v in gKept.allObjects) CLDRepaintWith(v, [CLDTheme.shared rolesFromLight:light strong:!strong]);
        }];
        for (NSNotificationName n in @[UIApplicationDidBecomeActiveNotification, UIApplicationWillEnterForegroundNotification])
            [NSNotificationCenter.defaultCenter addObserverForName:n object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *x) {
                dispatch_async(dispatch_get_main_queue(), ^{ CLDHostThemeCheck(); });
            }];
    });
    CLDHostThemeCheck();
    UIWindow *w = CLDHostWindow();
    if (!w || probe.window == w) return;
    [probe removeFromSuperview];
    CLDThemeProbe *p = [[CLDThemeProbe alloc] initWithFrame:CGRectZero];   // straight in the window: a screen of the mod overrides its own style
    p.userInteractionEnabled = NO;
    p.isAccessibilityElement = NO;
    [w insertSubview:p atIndex:0];
    probe = p;
}

#pragma mark - repainting

static char kWorn;
static void CLDWearAgain(UIView *v) {
    NSArray<NSNumber *> *w = objc_getAssociatedObject(v, &kWorn);
    if (!w) return;
    CLDTheme *t = CLDTheme.shared;
    if (w[0].integerValue >= 0) v.backgroundColor = [t role:w[0].integerValue];
    if (w[1].integerValue < 0) return;
    UIColor *ink = [t role:w[1].integerValue];
    if ([v isKindOfClass:UILabel.class]) ((UILabel *)v).textColor = ink;
    else if ([v isKindOfClass:UITextField.class]) ((UITextField *)v).textColor = ink;
    else if ([v isKindOfClass:UITextView.class]) ((UITextView *)v).textColor = ink;
    else if ([v isKindOfClass:UIButton.class]) { [(UIButton *)v setTitleColor:ink forState:UIControlStateNormal]; v.tintColor = ink; }
    else v.tintColor = ink;
}
void CLDWear(UIView *v, NSInteger ground, NSInteger ink) {
    if (!v) return;
    objc_setAssociatedObject(v, &kWorn, @[@(ground), @(ink)], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CLDWearAgain(v);
}

static uint32_t CLDKeyOf(UIColor *c, CGFloat *alpha) {
    CGFloat r = 0, g = 0, b = 0, a = 1;
    if (![c getRed:&r green:&g blue:&b alpha:&a]) { CGFloat w = 0; if (![c getWhite:&w alpha:&a]) return UINT32_MAX; r = g = b = w; }
    *alpha = a;
    return ((uint32_t)lround(MAX(0, MIN(1, r)) * 255) << 16) | ((uint32_t)lround(MAX(0, MIN(1, g)) * 255) << 8) | (uint32_t)lround(MAX(0, MIN(1, b)) * 255);
}
static UIColor *CLDTurned(UIColor *c, NSDictionary<NSNumber *, UIColor *> *map) {
    if (!c) return nil;
    CGFloat a = 1;
    uint32_t k = CLDKeyOf(c, &a);
    if (a <= 0.001) return nil;
    UIColor *n = map[@(k)];
    return !n ? nil : a < 0.999 ? [n colorWithAlphaComponent:a] : n;
}
static CGColorRef CLDTurnedCG(CGColorRef c, NSDictionary *map) {
    return c && CFGetTypeID(c) == CGColorGetTypeID() ? CLDTurned([UIColor colorWithCGColor:c], map).CGColor : NULL;
}
static void CLDRepaintLayer(CALayer *l, NSDictionary *map) {
    CGColorRef c;
    if ((c = CLDTurnedCG(l.borderColor, map))) l.borderColor = c;
    if ([l isKindOfClass:CAShapeLayer.class]) {
        CAShapeLayer *s = (CAShapeLayer *)l;
        if ((c = CLDTurnedCG(s.fillColor, map))) s.fillColor = c;
        if ((c = CLDTurnedCG(s.strokeColor, map))) s.strokeColor = c;
    } else if ([l isKindOfClass:CAGradientLayer.class]) {
        NSMutableArray *out = [NSMutableArray array];
        for (id x in ((CAGradientLayer *)l).colors) [out addObject:(__bridge id)CLDTurnedCG((__bridge CGColorRef)x, map) ?: x];
        if (out.count) ((CAGradientLayer *)l).colors = out;
    }
    for (CALayer *s in l.sublayers) {
        if ([s.delegate isKindOfClass:UIView.class]) continue;   // a view's own layer comes with its view
        if ((c = CLDTurnedCG(s.backgroundColor, map))) s.backgroundColor = c;
        CLDRepaintLayer(s, map);
    }
}
static NSAttributedString *CLDTurnedText(NSAttributedString *t, NSDictionary *map) {
    if (!t.length) return nil;
    NSMutableAttributedString *m = [t mutableCopy];
    __block BOOL any = NO;
    [t enumerateAttribute:NSForegroundColorAttributeName inRange:NSMakeRange(0, t.length) options:0 usingBlock:^(id v, NSRange r, __unused BOOL *stop) {
        UIColor *n = [v isKindOfClass:UIColor.class] ? CLDTurned(v, map) : nil;
        if (n) { [m addAttribute:NSForegroundColorAttributeName value:n range:r]; any = YES; }
    }];
    return any ? m : nil;
}
static void CLDRepaintView(UIView *v, NSDictionary *map) {
    UIColor *n;
    if ((n = CLDTurned(v.backgroundColor, map))) v.backgroundColor = n;
    if ((n = CLDTurned(v.tintColor, map))) v.tintColor = n;
    CLDRepaintLayer(v.layer, map);
    if ([v isKindOfClass:UILabel.class]) {
        UILabel *l = (UILabel *)v;
        NSAttributedString *t = CLDTurnedText(l.attributedText, map);
        if ((n = CLDTurned(l.textColor, map))) l.textColor = n;
        if (t) l.attributedText = t;
    } else if ([v isKindOfClass:UITextField.class]) {
        UITextField *f = (UITextField *)v;
        if ((n = CLDTurned(f.textColor, map))) f.textColor = n;
        NSAttributedString *p = CLDTurnedText(f.attributedPlaceholder, map);
        if (p) f.attributedPlaceholder = p;
        f.keyboardAppearance = CLDTheme.shared.menuLight ? UIKeyboardAppearanceLight : UIKeyboardAppearanceDark;
        if (f.isFirstResponder) [f reloadInputViews];
    } else if ([v isKindOfClass:UITextView.class]) {
        UITextView *f = (UITextView *)v;
        if ((n = CLDTurned(f.textColor, map))) f.textColor = n;
        f.keyboardAppearance = CLDTheme.shared.menuLight ? UIKeyboardAppearanceLight : UIKeyboardAppearanceDark;
        if (f.isFirstResponder) [f reloadInputViews];
    } else if ([v isKindOfClass:UIButton.class]) {
        UIButton *b = (UIButton *)v;
        if ((n = CLDTurned([b titleColorForState:UIControlStateNormal], map))) [b setTitleColor:n forState:UIControlStateNormal];
    }
    CLDWearAgain(v);
    if ([v respondsToSelector:@selector(cldRetheme)]) [(id<CLDRethemed>)v cldRetheme];
    else if ([v respondsToSelector:@selector(applyTheme)]) ((void (*)(id, SEL))objc_msgSend)(v, @selector(applyTheme));
    for (UIView *s in v.subviews) CLDRepaintView(s, map);
    [v setNeedsLayout];
    [v setNeedsDisplay];
}
static void CLDRepaintWith(UIView *root, NSDictionary *map) {
    if (!root || CLDTheme.shared.design != CLDDesignMaterial) return;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    CLDRepaintView(root, map);
    [CATransaction commit];
}
void CLDRepaintRoles(UIView *root, BOOL wasLight) { CLDRepaintWith(root, [CLDTheme.shared rolesFromLight:wasLight]); }
