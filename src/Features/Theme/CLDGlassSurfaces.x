// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// Liquid Glass on TikTok's own panels (0.85, design.style = 1).
//
// The comment panel (TTKCommentPanelViewController) becomes a glass sheet over the video: a glass
// material fills the panel from behind, and the panel's own opaque page-sized backgrounds (the panel
// root, its lists, their cells' plain fills) turn clear so the video shows through the glass. Only
// colours change — every view keeps its frame, gestures and actions; text, avatars, stickers and
// pictures are never touched. A light tint keeps TikTok's text readable (dark on the light theme,
// light on the dark one). Switching the style back restores each colour that was changed.
//
// 0.86 (owner: «в комментах под адаптивный интерфейс фон не красится»): with the adaptive interface on,
// the same sheet gets a plain fill in the playing video's colour instead (deep on the dark theme, pale
// on the light one) — the panel's own fills turn clear the same reversible way — and it flows with the
// colour while the panel is open. With Liquid Glass the glass takes the video's tint.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDSettings.h"
#import "CLDTheme.h"

static const void *kGlassBGKey = &kGlassBGKey;      // on the panel's view: our glass view
static const void *kWasColorKey = &kWasColorKey;    // on a view we cleared: its colour before

static BOOL CLDGlassOn(void) { return CLDTheme.shared.design == CLDDesignGlass; }

UIColor *CLDAdaptiveColor(void);
extern NSString * const CLDAdaptiveDidChangeNotification;
extern const NSTimeInterval CLDAdaptiveFlowDuration;
static NSHashTable<UIViewController *> *gPanels;   // comment panels we painted (weak)

typedef NS_ENUM(NSInteger, CLDPanelMode) { CLDPanelNone = 0, CLDPanelGlass, CLDPanelAdaptive, CLDPanelM3 };
// 19.12 (owner's photo of the reference, Saved 331892: «красивый фон под акцент»): under Material 3 the sheet is the
// reference's surface — surfaceContainerLow toned from the accent (dark: tone 12, chroma 6; light: tone 96, chroma 5),
// replies get a thread line. «comments.m3Sheet» = NO keeps TikTok's own sheet.
static BOOL CLDM3SheetOn(void) {
    id v = [CLDSettings.shared objectForKey:@"comments.m3Sheet"];
    return CLDTheme.shared.design == CLDDesignMaterial && (!v || [v boolValue]);
}
static CLDPanelMode CLDPanelModeNow(void) {
    if (CLDGlassOn()) return CLDPanelGlass;
    if (CLDAdaptiveColor()) return CLDPanelAdaptive;
    if (CLDM3SheetOn()) return CLDPanelM3;
    return CLDPanelNone;
}

// The sheet's colour under the adaptive interface: TikTok's text stays readable on it.
static UIColor *CLDPanelTone(BOOL light) {
    UIColor *ad = CLDAdaptiveColor();
    if (!ad) return nil;
    CGFloat h = 0, sat = 0, b = 0, a = 1;
    [ad getHue:&h saturation:&sat brightness:&b alpha:&a];
    return light ? [UIColor colorWithHue:h saturation:MIN(0.16, sat * 0.3) brightness:0.98 alpha:1]
                 : [UIColor colorWithHue:h saturation:MIN(0.6, sat * 0.75) brightness:0.15 alpha:1];
}

// 24.12 (Saved 337317, 337320: «как убрать тёмные комменты», the light theme's black words on a dark grey sheet): the glass
// takes the brightness of what is behind it, and over a black video the light sheet came out at 28 % white; in the dark theme a
// white video did the opposite. A veil of the theme's own colour now lies in the glass: black words stand on at least 86 %
// white, white ones on at least 62 % black (9 : 1 over a white video), and the video still shows through.
static void CLDPanelVeil(UIVisualEffectView *g, BOOL light) {
    UIColor *tone = CLDPanelTone(light) ?: [UIColor colorWithWhite:light ? 1 : 0 alpha:1];
    UIColor *want = [tone colorWithAlphaComponent:light ? 0.86 : 0.62];
    g.contentView.layer.name = @"cld.commentTint";
    if (![g.contentView.backgroundColor isEqual:want]) g.contentView.backgroundColor = want;
}
static const void *kGlassLightKey = &kGlassLightKey;   // on the glass: the theme its tint was made for

// Fills the background view for the mode (no animation here; the flow is added by the caller).
static void CLDPanelPaint(UIView *bg, CLDPanelMode mode, BOOL light) {
    if (mode == CLDPanelAdaptive) {
        UIColor *c = CLDPanelTone(light);
        if (c) bg.backgroundColor = c;
    } else if (mode == CLDPanelM3) {
        UIColor *seed = [CLDTheme m3Seed];
        bg.backgroundColor = light ? [CLDTheme m3Tone:seed chroma:5 turn:0 tone:96] : [CLDTheme m3Tone:seed chroma:6 turn:0 tone:12];
    } else if (mode == CLDPanelGlass && [bg isKindOfClass:UIVisualEffectView.class]) {
        UIColor *ad = CLDAdaptiveColor();
        UIColor *tint = ad ? [ad colorWithAlphaComponent:light ? 0.22 : 0.3] : [UIColor colorWithWhite:light ? 1 : 0 alpha:light ? 0.35 : 0.28];
        UIVisualEffectView *g = (UIVisualEffectView *)bg;
        if (CLDTheme.hasNativeGlass) g.effect = [CLDTheme glassEffectTint:tint clear:NO interactive:NO];
        else g.backgroundColor = ad ? [ad colorWithAlphaComponent:light ? 0.3 : 0.38] : [UIColor colorWithWhite:light ? 1 : 0 alpha:light ? 0.45 : 0.35];
        CLDPanelVeil(g, light);
        objc_setAssociatedObject(g, kGlassLightKey, @(light), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

// A plain fill of the panel: opaque and big (a page, a list, a row's plain background).
static BOOL CLDIsPanelFill(UIView *v, CGSize panel) {
    if (objc_getAssociatedObject(v, kGlassBGKey)) return NO;   // our own glass / tint view
    if ([v isKindOfClass:UILabel.class] || [v isKindOfClass:UIImageView.class] || [v isKindOfClass:UIControl.class] ||
        [v isKindOfClass:UIVisualEffectView.class] || [v isKindOfClass:UITextView.class]) return NO;
    UIColor *c = v.backgroundColor;
    if (!c) return NO;
    CGFloat a = CGColorGetAlpha(c.CGColor);
    if (a < 0.9) return NO;
    CGSize s = v.bounds.size;
    return s.width >= panel.width * 0.9 && s.height >= 40;
}

static void CLDClearFills(UIView *v, CGSize panel, int depth, BOOL on) {
    if (!v || depth < 0) return;
    UIColor *was = objc_getAssociatedObject(v, kWasColorKey);
    if (on) {
        if (CLDIsPanelFill(v, panel)) {
            if (!was) objc_setAssociatedObject(v, kWasColorKey, v.backgroundColor, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            v.backgroundColor = UIColor.clearColor;
        }
    } else if (was) {
        v.backgroundColor = was;
        objc_setAssociatedObject(v, kWasColorKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    for (UIView *s in v.subviews) {
        if ([s isKindOfClass:UIVisualEffectView.class] && objc_getAssociatedObject(s, kGlassBGKey)) continue;
        CLDClearFills(s, panel, depth - 1, on);
    }
}

// The sheet itself: the first opaque, panel-wide view from the top (the panel's view may also cover
// the video above the sheet — that part is never glassed).
static UIView *CLDPanelSheet(UIView *root) {
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:root];
    for (int n = 0; q.count && n < 80; n++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        if (CLDIsPanelFill(v, root.bounds.size)) return v;
        [q addObjectsFromArray:v.subviews];
    }
    return nil;
}

static void CLDSheetHandle(UIView *g, UIView *sheet, BOOL on, BOOL light);
static void CLDGlassPanel(UIViewController *vc) {
    if (!vc.isViewLoaded) return;
    UIView *root = vc.view;
    CLDPanelMode mode = root.window ? CLDPanelModeNow() : CLDPanelNone;
    UIView *g = objc_getAssociatedObject(root, kGlassBGKey);
    // The background view must match the mode (glass: a material; adaptive: a plain fill).
    if (g && (mode == CLDPanelNone || (mode == CLDPanelGlass) != [g isKindOfClass:UIVisualEffectView.class])) {
        [g removeFromSuperview];
        objc_setAssociatedObject(root, kGlassBGKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        g = nil;
    }
    if (mode == CLDPanelNone) {
        CLDClearFills(root, root.bounds.size, 9, NO);
        [gPanels removeObject:vc];
        return;
    }
    UIView *sheet = g ? g.superview : CLDPanelSheet(root);
    if (!sheet) return;
    BOOL light = root.traitCollection.userInterfaceStyle == UIUserInterfaceStyleLight;
    if (!g) {
        if (mode == CLDPanelGlass) {
            g = [[UIVisualEffectView alloc] initWithEffect:[CLDTheme glassEffectTint:[UIColor colorWithWhite:light ? 1 : 0 alpha:light ? 0.35 : 0.28]
                                                                              clear:NO interactive:NO]];
        } else {
            g = [UIView new];
            g.layer.name = @"cld.commentTint";   // «cld.»: the accent tint leaves its colour alone
        }
        g.userInteractionEnabled = NO;
        g.clipsToBounds = YES;
        objc_setAssociatedObject(g, kGlassBGKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(root, kGlassBGKey, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CLDPanelPaint(g, mode, light);
    } else if (mode != CLDPanelGlass || [objc_getAssociatedObject(g, kGlassLightKey) boolValue] != light) {
        CLDPanelPaint(g, mode, light);   // the theme may have changed; same colour = no change
    }
    if (g.superview != sheet) [sheet insertSubview:g atIndex:0];
    else if (sheet.subviews.firstObject != g) [sheet sendSubviewToBack:g];
    g.frame = sheet.bounds;
    g.layer.cornerRadius = mode == CLDPanelM3 ? 28 : MAX(sheet.layer.cornerRadius, 14);
    g.layer.cornerCurve = kCACornerCurveContinuous;
    g.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;
    CLDClearFills(sheet, root.bounds.size, 9, YES);
    CLDSheetHandle(g, sheet, mode == CLDPanelM3, light);
    if (!gPanels) gPanels = [NSHashTable weakObjectsHashTable];
    [gPanels addObject:vc];
}

%hook TTKCommentPanelViewController
- (void)viewDidLayoutSubviews {
    %orig;
    @try { CLDGlassPanel((UIViewController *)self); } @catch (__unused NSException *e) {}
}
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    @try { CLDGlassPanel((UIViewController *)self); } @catch (__unused NSException *e) {}
}
%end

// 23.12 (owner, Saved 336668: «комментарии … по гайдлайнам Google»): the rest of the reference's sheet. The top corners are
// 28 pt; a 32 × 4 handle 8 pt below the top edge, in onSurfaceVariant at 40 %, unless TikTok shows a handle of its own.
// «Посмотреть ответы» and «Скрыть» stay plain words: the owner does not want a capsule there.
static UIView *CLDCommentHeader(UIView *root) {
    static Class cls;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cls = NSClassFromString(@"AWECommentListHeaderView"); });
    if (!cls) return nil;
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:root];
    for (int n = 0; q.count && n < 120; n++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        if ([v isKindOfClass:cls]) return v;
        if (![v isKindOfClass:UITableView.class]) [q addObjectsFromArray:v.subviews];
    }
    return nil;
}
static BOOL CLDSheetHasHandle(UIView *sheet) {
    UIView *head = CLDCommentHeader(sheet);
    Ivar iv = head ? class_getInstanceVariable(head.class, "_grabber") : NULL;   // the getter would make one
    UIView *own = iv ? object_getIvar(head, iv) : nil;
    if (![own isKindOfClass:UIView.class] || own.bounds.size.width < 8) return NO;
    for (UIView *v = own; v; v = v.superview) {
        if (v.hidden || v.alpha < 0.05) return NO;
        if (v == sheet) return YES;
    }
    return NO;
}
static void CLDSheetHandle(UIView *g, UIView *sheet, BOOL on, BOOL light) {
    CALayer *h = nil;
    for (CALayer *l in g.layer.sublayers) if ([l.name isEqualToString:@"cld.sheetHandle"]) { h = l; break; }
    if (!on || CLDSheetHasHandle(sheet)) { [h removeFromSuperlayer]; return; }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (!h) {
        h = [CALayer layer];
        h.name = @"cld.sheetHandle";
        h.cornerRadius = 2;
        [g.layer addSublayer:h];
    }
    h.backgroundColor = [[CLDTheme m3Tone:[CLDTheme m3Seed] chroma:10 turn:0 tone:light ? 34 : 74] colorWithAlphaComponent:0.4].CGColor;
    h.frame = CGRectMake(round(g.bounds.size.width / 2 - 16), 8, 32, 4);
    [CATransaction commit];
}

// The field a comment is written in: surfaceContainerHighest, round to 24 pt. TikTok's own colour and corner are kept and
// come back with another design or with «comments.m3Sheet» off.
static const void *kFieldWasKey = &kFieldWasKey;   // {colour, corner} before ours
static BOOL gFieldPaint = NO;
static void CLDCommentField(UIView *field) {
    if (![field isKindOfClass:UIView.class]) return;
    NSArray *was = objc_getAssociatedObject(field, kFieldWasKey);
    BOOL on = CLDPanelModeNow() == CLDPanelM3;
    if (!on && !was) return;
    gFieldPaint = YES;
    if (!on) {
        field.backgroundColor = was[0] == NSNull.null ? nil : was[0];
        field.layer.cornerRadius = [was[1] doubleValue];
        objc_setAssociatedObject(field, kFieldWasKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else {
        if (!was) objc_setAssociatedObject(field, kFieldWasKey, @[field.backgroundColor ?: NSNull.null, @(field.layer.cornerRadius)], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        BOOL light = field.traitCollection.userInterfaceStyle == UIUserInterfaceStyleLight;
        field.backgroundColor = [CLDTheme m3Tone:[CLDTheme m3Seed] chroma:light ? 7 : 9 turn:0 tone:light ? 87 : 24];
        field.layer.cornerCurve = kCACornerCurveContinuous;
        if (field.bounds.size.height > 8) field.layer.cornerRadius = MIN(24, field.bounds.size.height / 2);
    }
    gFieldPaint = NO;
}

%hook _TtC17TikTokCommentImpl10TextBgView
- (void)layoutSubviews {
    %orig;
    CLDCommentField((UIView *)self);
}
- (void)setBackgroundColor:(UIColor *)color {
    NSArray *was = gFieldPaint ? nil : objc_getAssociatedObject(self, kFieldWasKey);
    if (was) {   // TikTok paints it again (a new theme, a new state): remembered, ours stays
        objc_setAssociatedObject(self, kFieldWasKey, @[color ?: (id)NSNull.null, was[1]], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CLDCommentField((UIView *)self);
        return;
    }
    %orig;
}
- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    %orig;
    CLDCommentField((UIView *)self);
}
%end

%hook TTKCommentPanelFakeInputBarView
- (void)layoutSubviews {
    %orig;
    Ivar iv = class_getInstanceVariable(object_getClass(self), "_textBgView");
    if (iv) CLDCommentField(object_getIvar(self, iv));
}
- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    %orig;
    [(UIView *)self setNeedsLayout];
}
%end

// The reference's thread line: a reply row (its avatar indented) gets a 1 pt line 42 pt from the sheet's left edge, the
// row's height less 2 pt at each end, in outlineVariant (dark: tone 30, light: tone 80, chroma 8).
static void CLDThreadLine(UIView *item) {
    UIView *cell = item;
    while (cell && ![cell isKindOfClass:UITableViewCell.class] && ![cell isKindOfClass:UICollectionViewCell.class]) cell = cell.superview;
    if (!cell) return;
    CALayer *line = nil;
    for (CALayer *l in cell.layer.sublayers) if ([l.name isEqualToString:@"cld.thread"]) { line = l; break; }
    UIView *avatar = nil;
    @try { id a = [item valueForKey:@"avatarView"]; if ([a isKindOfClass:UIView.class]) avatar = a; } @catch (__unused NSException *e) {}
    CGRect af = avatar && avatar.window ? [avatar convertRect:avatar.bounds toView:cell] : CGRectNull;
    BOOL reply = !CGRectIsNull(af) && CGRectGetMinX(af) >= 44 && af.size.width > 4 && CLDPanelModeNow() == CLDPanelM3;
    if (!reply) { [line removeFromSuperlayer]; return; }
    if (!line) { line = [CALayer layer]; line.name = @"cld.thread"; [cell.layer addSublayer:line]; }
    BOOL light = cell.traitCollection.userInterfaceStyle == UIUserInterfaceStyleLight;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    line.backgroundColor = [CLDTheme m3Tone:[CLDTheme m3Seed] chroma:8 turn:0 tone:light ? 80 : 30].CGColor;
    CGFloat h = cell.bounds.size.height;
    line.frame = CGRectMake(42, 2, 1, MAX(2, h - 4));
    line.zPosition = 1;
    [CATransaction commit];
}

%hook _TtC17TikTokCommentImpl18TTKCommentItemView
- (void)layoutSubviews {
    %orig;
    @try { CLDThreadLine((UIView *)self); } @catch (__unused NSException *e) {}
}
%end

// Cells come and go while the list scrolls: a new one is cleared as it appears.
%hook UITableViewCell
- (void)didMoveToWindow {
    %orig;
    if (CLDPanelModeNow() == CLDPanelNone || !((UIView *)self).window) return;
    @try {
        for (UIResponder *r = ((UIView *)self).nextResponder; r; r = r.nextResponder) {
            if (![NSStringFromClass(r.class) isEqualToString:@"TTKCommentPanelViewController"]) continue;
            UIView *panel = ((UIViewController *)r).view;
            CLDClearFills((UIView *)self, panel.bounds.size, 4, YES);
            break;
        }
    } @catch (__unused NSException *e) {}
}
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;   // 2.1.1 version gate: a revoked version installs nothing
    %init;
    // The video's colour moved: open panels flow to it (from the colour on screen now). A panel
    // opened before the first colour, or after the feature was switched, gets it on its next layout.
    [NSNotificationCenter.defaultCenter addObserverForName:CLDAdaptiveDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) {
        for (UIViewController *vc in gPanels.allObjects) {
            if (!vc.isViewLoaded || !vc.view.window) continue;
            UIView *root = vc.view;
            UIView *g = objc_getAssociatedObject(root, kGlassBGKey);
            CLDPanelMode mode = CLDPanelModeNow();
            if (!g || mode == CLDPanelNone || (mode == CLDPanelGlass) != [g isKindOfClass:UIVisualEffectView.class]) {
                [root setNeedsLayout];   // the mode changed: rebuilt on the next layout
                continue;
            }
            BOOL light = root.traitCollection.userInterfaceStyle == UIUserInterfaceStyleLight;
            [UIView animateWithDuration:CLDAdaptiveFlowDuration delay:0
                                options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseOut
                             animations:^{ CLDPanelPaint(g, mode, light); } completion:nil];
        }
    }];
    // A style change reaches open panels at once.
    [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) {
        for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
            if (![sc isKindOfClass:UIWindowScene.class]) continue;
            for (UIWindow *w in ((UIWindowScene *)sc).windows) {
                UIViewController *top = w.rootViewController;
                while (top.presentedViewController) top = top.presentedViewController;
                NSMutableArray *q = [NSMutableArray arrayWithObject:top ?: [UIViewController new]];
                for (int i = 0; q.count && i < 60; i++) {
                    UIViewController *vc = q.firstObject; [q removeObjectAtIndex:0];
                    if ([NSStringFromClass(vc.class) isEqualToString:@"TTKCommentPanelViewController"]) [vc.view setNeedsLayout];
                    [q addObjectsFromArray:vc.childViewControllers];
                }
            }
        }
    }];
}
