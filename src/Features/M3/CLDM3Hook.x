// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// Material 3 look for TikTok's own chrome (both toggles in «Оформление», read at launch).
//
// Tab bar (feature.m3TabBar): drawn by the mod over TikTok's TTKTabBar, after the
// reference design — a floating capsule; the selected tab grows into a tonal pill with
// its icon and title, the others are icons only; "+" sits in its own light rounded
// square; the profile tab shows the account's avatar in the chosen avatar shape. Colours
// are tonal shades of the accent. TikTok's buttons stay in place (only made invisible):
// a tap on ours runs TikTok's own button action, titles and unread counts are read from
// them, and the bar's visibility (hidden in comments, full screen…) is TikTok's, since
// the capsule lives inside TTKTabBar.
//
// Profile (feature.m3Profile): the following / followers / likes counters sit on one
// rounded accent-tinted plate.
//
// VERIFY ON DEVICE: TTKTabBarButton.onTouchUpInside: as the tap entry point; tab roles are
// recognised from TikTok's (localised) titles.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <CoreImage/CoreImage.h>
#import "CLDSafeKV.h"
#import "CLDSettings.h"
#import "CLDTheme.h"
#import "CLDShapes.h"
#import "CLDRegistry.h"
#import "CLDLogger.h"

static BOOL gTabBar = NO, gProfile = NO;
UIColor *CLDAdaptiveColor(void);
extern NSString * const CLDAdaptiveDidChangeNotification;
extern const NSTimeInterval CLDAdaptiveFlowDuration;
// «Адаптивный интерфейс» (0.83): the capsule in the resting video's colour, deep and readable.
static UIColor *CLDAdaptiveTone(CGFloat bright, CGFloat alpha) {
    UIColor *c = CLDAdaptiveColor();
    if (!c) return nil;
    CGFloat h = 0, s = 0, b = 0, a = 1;
    [c getHue:&h saturation:&s brightness:&b alpha:&a];
    return [UIColor colorWithHue:h saturation:MIN(1, s * 0.85) brightness:bright alpha:alpha];
}


static id CLDKV(id o, NSString *k) {
    if (!o) return nil;
    return CLDSafeKV(o, k);
}

#pragma mark - tab bar: colours

static CGFloat CLDAccentHue(void) {
    CGFloat h = 0, s = 0, b = 0, a = 1;
    [CLDTheme.shared.accentBright getHue:&h saturation:&s brightness:&b alpha:&a];
    return h;
}
// A grey accent gives grey tones (its hue means nothing).
static UIColor *CLDTone(CGFloat s, CGFloat b) {
    CGFloat h = 0, sat = 0, br = 0, a = 1;
    [CLDTheme.shared.accentBright getHue:&h saturation:&sat brightness:&br alpha:&a];
    return [UIColor colorWithHue:h saturation:sat < 0.08 ? 0 : s brightness:b alpha:1];
}

#pragma mark - tab bar: TikTok's side

static const void *kUnreadKey = &kUnreadKey;   // on a TikTok tab button: @[show, count]

// 2.1.8: unread messages over all chats (TikTok's inbox data manager), at most once a second.
static NSInteger CLDInboxUnreadCount(void) {
    static NSInteger cached; static CFTimeInterval at;
    CFTimeInterval now = CACurrentMediaTime();
    if (now - at < 1.0) return cached;
    at = now;
    NSInteger sum = 0;
    @try {
        Class m = NSClassFromString(@"AWEIMInboxDataManager");
        SEL shared = NSSelectorFromString(@"sharedInstance");
        id inbox = [m respondsToSelector:shared] ? ((id (*)(id, SEL))objc_msgSend)(m, shared) : nil;
        SEL all = NSSelectorFromString(@"getAllChatModels");
        NSArray *chats = [inbox respondsToSelector:all] ? ((id (*)(id, SEL))objc_msgSend)(inbox, all) : nil;
        if ([chats isKindOfClass:NSArray.class]) for (id c in chats) {
            NSInteger n = 0;
            for (NSString *k in @[@"unreadCount", @"unreadMessageCount", @"badgeCount"]) {
                if (![c respondsToSelector:NSSelectorFromString(k)]) continue;
                id v = [c valueForKey:k];
                if ([v respondsToSelector:@selector(integerValue)]) { n = [v integerValue]; break; }
            }
            if (n <= 0) {
                id conv = [c respondsToSelector:NSSelectorFromString(@"conversation")] ? [c valueForKey:@"conversation"] : nil;
                id v = [conv respondsToSelector:NSSelectorFromString(@"unreadCount")] ? [conv valueForKey:@"unreadCount"] : nil;
                if ([v respondsToSelector:@selector(integerValue)]) n = [v integerValue];
            }
            BOOL muted = [c respondsToSelector:NSSelectorFromString(@"mute")] && [[c valueForKey:@"mute"] boolValue];
            if (n > 0 && n < 100000 && !muted) sum += n;
        }
    } @catch (__unused NSException *e) {}
    cached = sum;
    return sum;
}
static const void *kBarKey = &kBarKey;         // on TTKTabBar: our capsule
static const void *kGhostKey = &kGhostKey;     // on TikTok's "+": kept tappable, drawn by us
static const void *kGhostXKey = &kGhostXKey;   // its x in TikTok's own layout (0.73)
static const void *kGhostSetKey = &kGhostSetKey; // the frame the mod gave it last

// 0.73 (owner's video: with «+» hidden the bar jumped — «+» popped up, «Друзья» vanished): the bar's
// buttons are matched to the capsule's items by x, and the hidden «+» sat at x 0 — first in line,
// every tab one slot off. Its x is TikTok's own one (remembered before the mod moves it).
static void CLDMoveGhost(UIView *b, CGRect r) {
    NSValue *set = objc_getAssociatedObject(b, kGhostSetKey);
    if (!set || !CGRectEqualToRect(set.CGRectValue, b.frame))   // TikTok laid it out since: that is its place
        objc_setAssociatedObject(b, kGhostXKey, @(b.frame.origin.x), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (!CGRectEqualToRect(b.frame, r)) b.frame = r;
    objc_setAssociatedObject(b, kGhostSetKey, [NSValue valueWithCGRect:r], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static CGFloat CLDTikTokX(UIView *v) {
    NSNumber *x = objc_getAssociatedObject(v, kGhostXKey);
    return x ? x.doubleValue : v.frame.origin.x;
}

static NSArray<UIView *> *CLDTabButtons(UIView *bar) {
    NSArray *b = CLDKV(bar, @"buttons");
    NSMutableArray<UIView *> *out = [NSMutableArray array];
    if ([b isKindOfClass:NSArray.class]) for (id v in b) if ([v isKindOfClass:UIView.class]) [out addObject:v];
    // 2.1.6 (owner: «иногда в нижнем таббаре плюс меняется местами с «Входящие»»): the «+» is moved by the mod, and the
    // x remembered for it could go stale — sorted by x it then landed after Inbox. TikTok's own list is in tab order:
    // it is taken as it is whenever the tabs other than «+» agree with it on screen.
    if (out.count >= 3) {
        BOOL ordered = YES;
        CGFloat lastX = -CGFLOAT_MAX;
        for (UIView *v in out) {
            if (objc_getAssociatedObject(v, kGhostKey) || [NSStringFromClass(v.class) containsString:@"Plus"]) continue;
            if (v.frame.origin.x < lastX - 0.5) { ordered = NO; break; }
            lastX = v.frame.origin.x;
        }
        if (ordered) return out;
    }
    if (!out.count) {
        for (UIView *v in bar.subviews) {
            NSString *n = NSStringFromClass(v.class);
            if ([n containsString:@"TabBarButton"] || [n containsString:@"TabBarPlusButton"]) [out addObject:v];
        }
    }
    [out sortUsingComparator:^NSComparisonResult(UIView *a, UIView *c) {
        CGFloat ax = CLDTikTokX(a), cx = CLDTikTokX(c);
        return ax < cx ? NSOrderedAscending : ax > cx ? NSOrderedDescending : NSOrderedSame;
    }];
    return out;
}

static NSString *CLDTabTitle(UIView *btn) {
    id l = CLDKV(CLDKV(btn, @"contentView"), @"textLabel");
    NSString *t = [l isKindOfClass:UILabel.class] ? ((UILabel *)l).text : nil;
    if (!t.length && [btn isKindOfClass:UIButton.class]) t = ((UIButton *)btn).titleLabel.text;
    return [t stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"";
}

static BOOL CLDIsPlus(UIView *btn, NSString *title) {
    return [NSStringFromClass(btn.class) containsString:@"Plus"] || (!title.length && CLDKV(btn, @"type") && [CLDKV(btn, @"type") integerValue] == 2);
}

static UITabBarController *CLDTabController(UIView *bar) {
    id d = [bar isKindOfClass:UITabBar.class] ? ((UITabBar *)bar).delegate : nil;
    if ([d isKindOfClass:UITabBarController.class]) return d;
    for (UIResponder *r = bar.nextResponder; r; r = r.nextResponder)
        if ([r isKindOfClass:UITabBarController.class]) return (UITabBarController *)r;
    UIViewController *root = bar.window.rootViewController;
    return [root isKindOfClass:UITabBarController.class] ? (UITabBarController *)root : nil;
}

// 0 home, 1 friends / following, 2 inbox, 3 profile, 4 shop, 5 explore, -1 unknown.
#import "CLDTabGlyphs.h"
// 2.1.24: an SVG path (the commands Material Symbols use: M L H V C S Q T Z, either case) traced into a template picture.
static UIImage *CLDSVGImage(const char *d, CGFloat size) {
    static NSCache<NSString *, UIImage *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; });
    NSString *key = [NSString stringWithFormat:@"%p|%.1f", d, size];
    UIImage *hit = [cache objectForKey:key];
    if (hit) return hit;
    UIBezierPath *p = [UIBezierPath bezierPath];
    p.usesEvenOddFillRule = NO;
    __block const char *c = d;
    char cmd = 0, last = 0;
    CGFloat x = 0, y = 0, sx = 0, sy = 0, qx = 0, qy = 0, cx2 = 0, cy2 = 0, k = size / 960.0;
    CGPoint (^pt)(CGFloat, CGFloat) = ^CGPoint(CGFloat px, CGFloat py) { return CGPointMake(px * k, (py + 960) * k); };
    BOOL (^num)(CGFloat *) = ^BOOL(CGFloat *out) {
        while (*c == ' ' || *c == ',') c++;
        if (!(*c == '-' || *c == '+' || *c == '.' || (*c >= '0' && *c <= '9'))) return NO;
        char *end = NULL;
        // a second dot starts the next number («5.5.5» is 5.5 and .5): strtod stops there by itself
        double v = strtod(c, &end);
        if (end == c) return NO;
        c = end; *out = (CGFloat)v;
        return YES;
    };
    while (*c) {
        while (*c == ' ' || *c == ',') c++;
        if (!*c) break;
        if ((*c >= 'A' && *c <= 'Z') || (*c >= 'a' && *c <= 'z')) { cmd = *c++; }
        else if (!cmd) break;
        BOOL rel = cmd >= 'a';
        char C = rel ? cmd - 32 : cmd;
        CGFloat a1, a2, a3, a4, a5, a6;
        if (C == 'Z') { [p closePath]; x = sx; y = sy; last = 'Z'; continue; }
        if (C == 'M' || C == 'L' || C == 'T') {
            if (!num(&a1) || !num(&a2)) break;
            if (rel) { a1 += x; a2 += y; }
            if (C == 'M') { [p moveToPoint:pt(a1, a2)]; sx = a1; sy = a2; cmd = rel ? 'l' : 'L'; }
            else if (C == 'L') [p addLineToPoint:pt(a1, a2)];
            else {
                if (last == 'Q' || last == 'T') { qx = 2 * x - qx; qy = 2 * y - qy; } else { qx = x; qy = y; }
                [p addQuadCurveToPoint:pt(a1, a2) controlPoint:pt(qx, qy)];
            }
            x = a1; y = a2; last = C == 'M' ? 'L' : C;
        } else if (C == 'H' || C == 'V') {
            if (!num(&a1)) break;
            if (C == 'H') x = rel ? x + a1 : a1; else y = rel ? y + a1 : a1;
            [p addLineToPoint:pt(x, y)];
            last = C;
        } else if (C == 'Q') {
            if (!num(&a1) || !num(&a2) || !num(&a3) || !num(&a4)) break;
            if (rel) { a1 += x; a2 += y; a3 += x; a4 += y; }
            [p addQuadCurveToPoint:pt(a3, a4) controlPoint:pt(a1, a2)];
            qx = a1; qy = a2; x = a3; y = a4; last = 'Q';
        } else if (C == 'C' || C == 'S') {
            if (C == 'C') { if (!num(&a1) || !num(&a2)) break; }
            if (!num(&a3) || !num(&a4) || !num(&a5) || !num(&a6)) break;
            if (C == 'S') {
                if (last == 'C' || last == 'S') { a1 = 2 * x - cx2; a2 = 2 * y - cy2; } else { a1 = x; a2 = y; }
                if (rel) { a3 += x; a4 += y; a5 += x; a6 += y; }
            } else if (rel) { a1 += x; a2 += y; a3 += x; a4 += y; a5 += x; a6 += y; }
            [p addCurveToPoint:pt(a5, a6) controlPoint1:pt(a1, a2) controlPoint2:pt(a3, a4)];
            cx2 = a3; cy2 = a4; x = a5; y = a6; last = C;
        } else { c++; }   // a command these icons never use
    }
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.opaque = NO;
    UIImage *img = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(size, size) format:fmt] imageWithActions:^(__unused UIGraphicsImageRendererContext *rc) {
        [UIColor.blackColor setFill];
        [p fill];
    }];
    img = [img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    if (img) [cache setObject:img forKey:key];
    return img;
}
// The reference's tab icons for home / friends / inbox / profile (filled when the tab is open); nil for the others.
static UIImage *CLDTabGlyph(NSInteger role, BOOL on, CGFloat size) {
    const char *on4[4] = { kTabHomeOn, kTabFriendsOn, kTabInboxOn, kTabProfileOn };
    const char *off4[4] = { kTabHomeOff, kTabFriendsOff, kTabInboxOff, kTabProfileOff };
    if (role < 0 || role > 3) return nil;
    return CLDSVGImage(on ? on4[role] : off4[role], size);
}

static NSInteger CLDTabRole(NSString *t) {
    NSString *s = t.lowercaseString;
    NSArray *keys = @[@[@"глав", @"home"], @[@"друз", @"friend", @"подпис", @"follow"], @[@"вход", @"inbox"],
                      @[@"проф", @"profile", @"я"], @[@"магаз", @"shop"], @[@"интерес", @"explore", @"обзор"]];
    for (NSUInteger i = 0; i < keys.count; i++)
        for (NSString *k in keys[i])
            if ([s isEqualToString:k] || ([k length] > 1 && [s hasPrefix:k])) return (NSInteger)i;
    return -1;
}

// "+" (AWETabBarPlusButton) is wired by target–action from outside, not through its own
// onTouchUpInside:, which does nothing for it — so its control actions are sent first.
static void CLDPlusTap(UIView *btn) {
    UIControl *c = [btn isKindOfClass:UIControl.class] ? (UIControl *)btn : nil;
    static int logged = 0;
    if (logged++ < 3) {
        NSMutableArray *acts = [NSMutableArray array];
        for (id t in c.allTargets)
            [acts addObject:[NSString stringWithFormat:@"%@:%@", NSStringFromClass([t class]),
                             [[c actionsForTarget:t forControlEvent:UIControlEventTouchUpInside] componentsJoinedByString:@","]]];
        CLDLog(@"m3 tabbar: plus tap %@ actions=%@ gestures=%lu", NSStringFromClass(btn.class), acts, (unsigned long)btn.gestureRecognizers.count);
    }
    if (c.allTargets.count) { [c sendActionsForControlEvents:UIControlEventTouchUpInside]; return; }
    SEL special = NSSelectorFromString(@"specialPlusButtonClicked"), isSpecial = NSSelectorFromString(@"isSpecialPlusBtn");
    if ([btn respondsToSelector:isSpecial] && ((BOOL (*)(id, SEL))objc_msgSend)(btn, isSpecial) && [btn respondsToSelector:special]) {
        ((void (*)(id, SEL))objc_msgSend)(btn, special);
        return;
    }
    SEL s = NSSelectorFromString(@"onTouchUpInside:");
    if ([btn respondsToSelector:s]) ((void (*)(id, SEL, id))objc_msgSend)(btn, s, btn);
}

static void CLDTabTap(UIView *btn) {
    SEL s = NSSelectorFromString(@"onTouchUpInside:");
    if ([btn respondsToSelector:s]) ((void (*)(id, SEL, id))objc_msgSend)(btn, s, btn);
    else if ([btn isKindOfClass:UIControl.class]) [(UIControl *)btn sendActionsForControlEvents:UIControlEventTouchUpInside];
}

#pragma mark - tab bar: avatar

static UIImage *gAvatar;
static void CLDLoadAvatar(void (^done)(void)) {
    static BOOL loading;
    if (gAvatar || loading) return;
    id user = [CLDRegistry.shared currentUserModel];
    NSArray *urls = CLDKV(CLDKV(user, @"avatarThumb"), @"originURLList");
    NSString *u = [urls isKindOfClass:NSArray.class] ? urls.firstObject : nil;
    if (![u isKindOfClass:NSString.class]) return;
    loading = YES;
    [[NSURLSession.sharedSession dataTaskWithURL:[NSURL URLWithString:u] completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        UIImage *img = d ? [UIImage imageWithData:d] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            loading = NO;
            if (img) { gAvatar = img; if (done) done(); }
        });
    }] resume];
}

static BOOL CLDNeedsAvatar(NSArray<UIView *> *btns) {
    if (gAvatar) return NO;
    for (UIView *b in btns) if (CLDTabRole(CLDTabTitle(b)) == 3) return YES;
    return NO;
}

#pragma mark - tab bar: our capsule

@interface CLDM3Item : UIControl
@property (nonatomic, strong) UIView *pill;
@property (nonatomic, strong) UIImageView *icon;
@property (nonatomic, strong) UILabel *label;
@property (nonatomic, strong) UILabel *badge;
@property (nonatomic, weak) UIView *source;    // TikTok's button
@property (nonatomic) BOOL plus, avatar;
@end
@implementation CLDM3Item
@end

@interface CLDM3TabBar : UIView <UIGestureRecognizerDelegate>
@property (nonatomic, weak) UIView *tabBar;
@property (nonatomic, strong) UIControl *topPlus;   // «+» moved to the top of the home screen (drawing only)
- (void)sync:(BOOL)animated;
- (CLDM3Item *)plusItem;
- (CGRect)plusTargetInBar;
- (UIView *)lensView;   // 2.1.15: the glass drop (in the tab bar, over the capsule)
@end

// 0.70 (owner: «скрывать кнопку «+» и перераспределять вкладки; при желании переносить «+» в другое
// место, например в верхнюю панель»): tabbar.plus — 0 in the bar (TikTok's place), 1 hidden (the
// other tabs share its room), 2 top left / 3 top right of the HOME screen, under TikTok's LIVE /
// search icons (the top row itself is TikTok's). Only with «Новый таббар» (the capsule draws the bar).
// The «+» that opens the camera stays TikTok's own AWETabBarPlusButton (it reacts to real touches
// only), moved to wherever ours is drawn; TTKTabBar -pointInside: lets touches reach it up there.
static NSInteger CLDPlusMode(void) {
    NSInteger m = [CLDSettings.shared integerForKey:@"tabbar.plus"];
    return m >= 0 && m <= 3 ? m : 0;
}
static CGRect gPlusTopRect;   // in TTKTabBar coordinates; empty when «+» is not up there
static __weak UIView *gPlusButton;   // 0.84: the stock plus button while it sits up top

static NSInteger gLastSelected = -1;   // survives a re-created bar (TikTok may build a new one)

// 0.85 design systems for the bar (design.style). The items' frames — what a finger hits — are the same
// in every style (layoutItems); a style only changes how the capsule, the selection and the icons look:
//  Material 3   — the tonal capsule, the selected tab a tonal pill with its title (as before);
//  Liquid Glass — a floating glass capsule (UIGlassEffect on iOS 26+; the system's live material before)
//                 that shows the video through it; the selection is a separate glass LENS that flows
//                 from tab to tab on a spring, squashing as it travels; held, the lens swells and follows
//                 the finger, and lifting over another tab opens it — through the same tap as a touch;
//  Nothing UI   — a flat monochrome bar with a hairline and strict corners; the selected tab an ink
//                 rounded rectangle with the paper-coloured icon and title and Nothing's red dot.
static NSInteger CLDBarDesign(void) {
    NSInteger v = [CLDSettings.shared integerForKey:@"design.style"];
    return v >= 0 && v <= 2 ? v : 0;
}

#pragma mark - Liquid Glass: the drop (2.1.6)

// 2.1.6 (owner, video 1: «зажимают одну вкладку и просто по таббару эту каплю переносят … что бы эта капля идеально
// работала»; «к нему не должен применяться акцент, он должен быть стеклянным и прозрачным»). Held, the selection lifts
// into a clear drop that is larger than the bar. What lies under it (the tabs' icons and titles) is drawn magnified in
// its middle and squeezed towards its rim, as through water: Core Image's bump distortion over a snapshot of the tabs,
// taken once when the drop lifts. The tabs' own glyphs under the drop are cut out, so nothing shows twice. A bright rim,
// a darker band inside it and a soft shadow give the drop its volume; its speed stretches it along the bar.
typedef struct { CGFloat x, v; } CLDSpring;
__attribute__((unused)) static void CLDSpringStep(CLDSpring *s, CGFloat target, CGFloat k, CGFloat zeta, CGFloat dt) {
    CGFloat c = 2 * sqrt(k) * zeta, h = dt / 4;
    for (int i = 0; i < 4; i++) { CGFloat a = k * (target - s->x) - c * s->v; s->v += a * h; s->x += s->v * h; }
}

__attribute__((unused)) static CIContext *CLDDropContext(void) {
    static CIContext *ctx;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ ctx = [CIContext contextWithOptions:@{ kCIContextCacheIntermediates: @NO }]; });
    return ctx;
}

@interface CLDGlassDrop : UIView
@property (nonatomic) BOOL light;   // light glass: a softer rim and shade
@property (nonatomic) CGFloat lens; // 2.1.10: 0 the resting pill under the open tab … 1 the held, clear lens
// 2.1.11 (owner's video): the lens shows what lies under it — the page, live (a video keeps playing in it) — magnified
// `zoom` times about its centre. `src` is the page under the bar; nil hides it.
- (void)showPage:(UIView *)src zoom:(CGFloat)zoom;
- (void)snapshotViews:(NSArray<UIView *> *)views inView:(UIView *)host rect:(CGRect)r;
- (void)refractAt:(CGPoint)c;
@end

static Class gLensPortalCls;
@implementation CLDGlassDrop {
    UIView *_portal;
    __weak UIView *_portalSrc;
    UIView *_clip;
    CALayer *_content;
    CAGradientLayer *_shade, *_rim;
    CAShapeLayer *_rimMask;
    CGImageRef _snap;
    CIImage *_snapCI;
    CGRect _snapRect;
    CGFloat _scale;
    BOOL _slow;   // the GPU took too long once: plain magnification from then on
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.userInteractionEnabled = NO;
        self.layer.shadowColor = UIColor.blackColor.CGColor;
        self.layer.shadowOpacity = 0.26;
        self.layer.shadowRadius = 12;
        self.layer.shadowOffset = CGSizeMake(0, 5);
        _clip = [UIView new];
        _clip.userInteractionEnabled = NO;
        _clip.clipsToBounds = YES;
        _clip.layer.cornerCurve = kCACornerCurveContinuous;
        [self addSubview:_clip];
        _content = [CALayer layer];
        _content.contentsGravity = kCAGravityResize;
        [_clip.layer addSublayer:_content];
        // The band of a lens' edge: clear in the middle, a little darker towards the rim, bright at the very edge.
        _shade = [CAGradientLayer layer];
        _shade.type = kCAGradientLayerRadial;
        _shade.startPoint = CGPointMake(0.5, 0.5);
        _shade.endPoint = CGPointMake(1, 1);
        _shade.locations = @[ @0, @0.6, @0.86, @1 ];
        [_clip.layer addSublayer:_shade];
        // Light falls from the top left: the rim shines there and, fainter, where it leaves at the bottom right.
        _rim = [CAGradientLayer layer];
        _rim.startPoint = CGPointMake(0.15, 0);
        _rim.endPoint = CGPointMake(0.85, 1);
        _rim.locations = @[ @0, @0.35, @0.65, @1 ];
        _rimMask = [CAShapeLayer layer];
        _rimMask.fillColor = UIColor.clearColor.CGColor;
        _rimMask.strokeColor = UIColor.blackColor.CGColor;
        _rimMask.lineWidth = 1.4;
        _rim.mask = _rimMask;
        [self.layer addSublayer:_rim];
        self.light = NO;
    }
    return self;
}
- (void)dealloc { if (_snap) CGImageRelease(_snap); }
- (void)setLight:(BOOL)light {
    _light = light;
    _clip.backgroundColor = [UIColor colorWithWhite:1 alpha:light ? 0.10 : 0.04];
    _shade.colors = @[ (id)[UIColor colorWithWhite:0 alpha:0].CGColor, (id)[UIColor colorWithWhite:0 alpha:0].CGColor,
                       (id)[UIColor colorWithWhite:0 alpha:light ? 0.06 : 0.16].CGColor, (id)[UIColor colorWithWhite:1 alpha:light ? 0.5 : 0.18].CGColor ];
    _rim.colors = @[ (id)[UIColor colorWithWhite:1 alpha:0.95].CGColor, (id)[UIColor colorWithWhite:1 alpha:light ? 0.35 : 0.1].CGColor,
                     (id)[UIColor colorWithWhite:1 alpha:light ? 0.35 : 0.1].CGColor, (id)[UIColor colorWithWhite:1 alpha:0.6].CGColor ];
    self.lens = _lens;
}
// At rest a pill a little lighter than the bar with a thin light rim; held, clearer (like water), its rim brighter, its
// edge band and shadow give it volume.
- (void)showPage:(UIView *)src zoom:(CGFloat)zoom {
    if (!src || !src.window || [self isDescendantOfView:src] || _lens < 0.02) { _portal.hidden = YES; return; }
    if (!gLensPortalCls) gLensPortalCls = NSClassFromString(@"_UIPortalView");
    if (!_portal || _portalSrc != src) {
        [_portal removeFromSuperview];
        _portal = nil;
        SEL init = NSSelectorFromString(@"initWithSourceView:");
        if (!gLensPortalCls || ![gLensPortalCls instancesRespondToSelector:init]) return;
        @try {
            _portal = ((id (*)(id, SEL, id))objc_msgSend)([gLensPortalCls alloc], init, src);
            for (NSString *k in @[@"hidesSourceView", @"matchesPosition", @"matchesTransform", @"matchesAlpha"])
                @try { [_portal setValue:@NO forKey:k]; } @catch (__unused NSException *e) {}
            @try { [_portal setValue:@NO forKey:@"allowsHitTesting"]; } @catch (__unused NSException *e) {}
        } @catch (__unused NSException *e) { _portal = nil; }
        if (!_portal) return;
        _portal.userInteractionEnabled = NO;
        _portalSrc = src;
        [_clip insertSubview:_portal atIndex:0];
    }
    // The page's rect on screen, blown up about the lens' centre, expressed in the lens' own (transformed) space.
    CGRect r = [src convertRect:src.bounds toView:nil];
    CGPoint c = [self convertPoint:CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds)) toView:nil];
    CGRect z = CGRectMake(c.x + (r.origin.x - c.x) * zoom, c.y + (r.origin.y - c.y) * zoom, r.size.width * zoom, r.size.height * zoom);
    CGRect loc = [_clip convertRect:z fromView:nil];
    CGSize sb = src.bounds.size;
    if (sb.width < 1 || sb.height < 1) return;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _portal.hidden = NO;
    _portal.bounds = CGRectMake(0, 0, sb.width, sb.height);
    _portal.center = CGPointMake(CGRectGetMidX(loc), CGRectGetMidY(loc));
    _portal.transform = CGAffineTransformMakeScale(loc.size.width / sb.width, loc.size.height / sb.height);
    _portal.alpha = _lens;
    [CATransaction commit];
}
- (void)setLens:(CGFloat)l {
    l = MAX(0, MIN(1, l));
    _lens = l;
    if (l < 0.02) _portal.hidden = YES;
    // 2.1.11 (owner's video): at rest a soft grey pill; as a lens perfectly clear (what is under it shows through it).
    CGFloat restFill = _light ? 0.55 : 0.13, lensFill = 0.0;
    _clip.backgroundColor = [UIColor colorWithWhite:1 alpha:restFill + (lensFill - restFill) * l];
    _rim.opacity = 0.5 + 0.5 * l;
    _shade.opacity = l;
    self.layer.shadowOpacity = (_light ? 0.10 : 0.06) + (_light ? 0.10 : 0.22) * l;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect b = self.bounds;
    CGFloat r = b.size.height / 2.0;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _clip.frame = b;
    _clip.layer.cornerRadius = r;
    _content.frame = b;
    _shade.frame = b;
    _rim.frame = b;
    _rimMask.frame = b;
    _rimMask.path = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(b, 0.7, 0.7) cornerRadius:r - 0.7].CGPath;
    self.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:b cornerRadius:r].CGPath;
    [CATransaction commit];
}
- (void)snapshotViews:(NSArray<UIView *> *)views inView:(UIView *)host rect:(CGRect)r {
    if (_snap) { CGImageRelease(_snap); _snap = NULL; }
    _snapCI = nil;
    _scale = host.window.screen.scale ?: UIScreen.mainScreen.scale;
    _snapRect = r;
    if (r.size.width < 1 || r.size.height < 1) return;
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.scale = _scale;
    fmt.opaque = NO;
    UIImage *img = [[[UIGraphicsImageRenderer alloc] initWithSize:r.size format:fmt] imageWithActions:^(UIGraphicsImageRendererContext *c) {
        for (UIView *v in views) {
            if (v.hidden || v.alpha < 0.01) continue;
            CGContextSaveGState(c.CGContext);
            CGContextTranslateCTM(c.CGContext, v.center.x - v.bounds.size.width / 2 - r.origin.x, v.center.y - v.bounds.size.height / 2 - r.origin.y);
            [v.layer renderInContext:c.CGContext];
            CGContextRestoreGState(c.CGContext);
        }
    }];
    if (img.CGImage) {
        _snap = CGImageRetain(img.CGImage);
        _snapCI = nil;   // 2.1.8: the lens is GPU-only (refractAt:)
    }
}
// c: the drop's centre in the snapshot host's coordinates (the drop's own, untransformed size is the lens).
// 2.1.8 (owner: «ликвид глас очень лагает»): every frame used to run a CoreImage bump distortion over the snapshot and
// make a new bitmap of it (≈5–14 ms of main thread per frame while dragging). Now the snapshot is the lens layer's
// contents once, and a frame only moves which part of it shows (contentsRect: the middle 2/3 of the lens blown up to its
// full size, ×1.5), all on the GPU.
- (void)refractAt:(CGPoint)c {
    if (!_snap) return;
    CGSize s = self.bounds.size;
    CGFloat W = _snapRect.size.width, H = _snapRect.size.height;
    if (W < 1 || H < 1) return;
    CGRect lens = CGRectMake(c.x - s.width / 2 - _snapRect.origin.x, c.y - s.height / 2 - _snapRect.origin.y, s.width, s.height);
    CGRect mid = CGRectInset(lens, s.width / 6, s.height / 6);
    CGRect unit = CGRectMake(mid.origin.x / W, mid.origin.y / H, mid.size.width / W, mid.size.height / H);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (_content.contents != (__bridge id)_snap) {
        _content.contents = (__bridge id)_snap;
        _content.contentsGravity = kCAGravityResize;
        _content.minificationFilter = kCAFilterLinear;
        _content.magnificationFilter = kCAFilterLinear;
    }
    if (!CGRectEqualToRect(_content.contentsRect, unit)) _content.contentsRect = unit;
    [CATransaction commit];
}
@end

// 2.1.12 (owner: «ЛИКВИД ГЛАС ВООБЩЕ НЕ КАК НА ВИДЕО, ОН НЕ ПРОЗРАЧНЫЙ», with the reference's Android bar as the model of what
// is wanted; its behaviour is followed here, the code is SkyTok's own).
// The bar's glass: what is behind the bar, live (a playing video too), blurred by the render server and a little more
// saturated, with a faint tint on top — see-through, unlike the system's frosted material.
@interface CLDLiveBlur : UIView
@property (nonatomic, readonly) BOOL live;   // the backdrop layer is there (else the caller uses the system's material)
@end
@implementation CLDLiveBlur
+ (Class)layerClass {
    Class c = NSClassFromString(@"CABackdropLayer");
    return c ?: CALayer.class;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.userInteractionEnabled = NO;
        Class bd = NSClassFromString(@"CABackdropLayer"), F = NSClassFromString(@"CAFilter");
        SEL make = NSSelectorFromString(@"filterWithType:");
        if (bd && F && [self.layer isKindOfClass:bd] && [F respondsToSelector:make]) {
            @try {
                id blur = ((id (*)(id, SEL, id))objc_msgSend)(F, make, @"gaussianBlur");
                id sat = ((id (*)(id, SEL, id))objc_msgSend)(F, make, @"colorSaturate");
                // 2.1.13 (owner: «материал стекла как у эталон, 1 в 1»): its live glass blurs only lightly (≈3 dp), the
                // colours as they are; the edge band bends what is under it (CLDBarRefraction).
                // 2.1.37: under Apple's glass (iOS 26+) the blur is a frosted one, as Telegram's glass bar
                [blur setValue:@4 forKey:@"inputRadius"];   // 2.1.38: the reference's light blur (≈3 dp) again
                [blur setValue:@YES forKey:@"inputNormalizeEdges"];
                [sat setValue:@1.0 forKey:@"inputAmount"];
                if (blur && sat) {
                    self.layer.filters = @[sat, blur];
                    @try { [self.layer setValue:@0.25 forKey:@"scale"]; } @catch (__unused NSException *e) {}
                    _live = YES;
                }
            } @catch (__unused NSException *e) { _live = NO; }
        }
    }
    return self;
}
@end

// The bar's own edge (2.1.13): an 11 pt band along the rim where the page behind the bar is bent — the glass's bevel —
// and the lit rim, brighter at the top left (0.55 → 0.08 → 0.31 white, 0.8 pt).
// 2.1.14 (owner: «таббар стеклянный, такие же эффекты бликов, прозрачности, 1 в 1 как у эталон»): the bend is the reference's
// bar shader now (Telegram's liquid glass: bevel min(11, a fifth of the bar), index 1.5, intensity 0.75), worked out on a
// mesh the render server warps the page's live mirror along (see CLDBubbleMesh), with the bar's light blur over the band.
// Without the mesh the band is the page drawn 1.08× larger, as before.
static id CLDBubbleMesh(CGSize s, CGFloat strength);
static id CLDBarMesh(CGSize s);
@interface CLDBarEdge : UIView
- (void)updateForBar:(UIView *)bar page:(UIView *)page;
@end
@implementation CLDBarEdge {
    UIView *_band, *_warp, *_portal;
    CLDLiveBlur *_bandBlur;
    __weak UIView *_src;
    CAShapeLayer *_bandMask, *_blurMask, *_rimMask;
    CAGradientLayer *_rim;
    BOOL _meshTried, _mesh;
    CGSize _meshSize;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.userInteractionEnabled = NO;
        _band = [UIView new];
        _band.userInteractionEnabled = NO;
        _band.clipsToBounds = YES;
        _bandMask = [CAShapeLayer layer];
        _bandMask.fillRule = kCAFillRuleEvenOdd;
        _band.layer.mask = _bandMask;
        [self addSubview:_band];
        _warp = [UIView new];
        _warp.userInteractionEnabled = NO;
        [_band addSubview:_warp];
        _rim = [CAGradientLayer layer];
        _rim.startPoint = CGPointMake(0, 0);
        _rim.endPoint = CGPointMake(1, 1);
        _rim.colors = @[(id)[UIColor colorWithWhite:1 alpha:0.55].CGColor, (id)[UIColor colorWithWhite:1 alpha:0.08].CGColor,
                        (id)[UIColor colorWithWhite:1 alpha:0.31].CGColor];
        _rimMask = [CAShapeLayer layer];
        _rimMask.fillColor = UIColor.clearColor.CGColor;
        _rimMask.strokeColor = UIColor.blackColor.CGColor;
        _rimMask.lineWidth = 0.8;
        _rim.mask = _rimMask;
        [self.layer addSublayer:_rim];
    }
    return self;
}
- (void)updateForBar:(UIView *)bar page:(UIView *)page {
    CGRect b = self.bounds;
    CGFloat rad = b.size.height / 2, t = MIN(11, MIN(b.size.width, b.size.height) / 5);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _rim.frame = b; _rimMask.frame = b;
    _rimMask.path = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(b, 0.4, 0.4) cornerRadius:MAX(0, rad - 0.4)].CGPath;
    _band.frame = b; _bandMask.frame = b;
    _warp.frame = b;
    UIBezierPath *ring = [UIBezierPath bezierPathWithRoundedRect:b cornerRadius:rad];
    [ring appendPath:[UIBezierPath bezierPathWithRoundedRect:CGRectInset(b, t, t) cornerRadius:MAX(0, rad - t)]];
    _bandMask.path = ring.CGPath;
    if (!_meshTried || (_mesh && (fabs(_meshSize.width - b.size.width) > 0.5 || fabs(_meshSize.height - b.size.height) > 0.5))) {
        id mesh = b.size.width > 20 && b.size.height > 20 ? CLDBarMesh(b.size) : nil;
        if (mesh || b.size.width > 20) _meshTried = YES;
        _mesh = mesh != nil;
        if (mesh) @try { [_warp.layer setValue:mesh forKey:@"meshTransform"]; } @catch (__unused NSException *e) { _mesh = NO; }
        _meshSize = b.size;
    }
    if (_mesh && !_bandBlur) {
        // the reference blurs what is under the glass before bending it: the band's bend gets the bar's own light blur
        _bandBlur = [[CLDLiveBlur alloc] initWithFrame:CGRectZero];
        if (_bandBlur.live) {
            _blurMask = [CAShapeLayer layer];
            _blurMask.fillRule = kCAFillRuleEvenOdd;
            _bandBlur.layer.mask = _blurMask;
            [self insertSubview:_bandBlur aboveSubview:_band];
        } else _bandBlur = nil;
    }
    _bandBlur.frame = b; _blurMask.frame = b; _blurMask.path = ring.CGPath;
    _bandBlur.hidden = !_mesh;
    if (page && page.window && ![self isDescendantOfView:page]) {
        if (_src != page) {
            [_portal removeFromSuperview];
            _portal = nil;
            Class pc = NSClassFromString(@"_UIPortalView");
            SEL init = NSSelectorFromString(@"initWithSourceView:");
            if (pc && [pc instancesRespondToSelector:init]) {
                @try {
                    _portal = ((id (*)(id, SEL, id))objc_msgSend)([pc alloc], init, page);
                    for (NSString *k in @[@"hidesSourceView", @"matchesPosition", @"matchesTransform", @"matchesAlpha"])
                        @try { [_portal setValue:@NO forKey:k]; } @catch (__unused NSException *e) {}
                    @try { [_portal setValue:@NO forKey:@"allowsHitTesting"]; } @catch (__unused NSException *e) {}
                } @catch (__unused NSException *e) { _portal = nil; }
                _portal.userInteractionEnabled = NO;
                if (_portal) [_warp addSubview:_portal];
            }
            _src = page;
        }
        if (_portal) {
            // the page as it lies under the bar (the mesh bends it); without the mesh 1.08× about the bar's middle
            const CGFloat m = _mesh ? 1 : 1.08;
            CGRect pr = [page convertRect:page.bounds toView:self];
            CGPoint c = CGPointMake(CGRectGetMidX(b), CGRectGetMidY(b));
            _portal.bounds = CGRectMake(0, 0, page.bounds.size.width, page.bounds.size.height);
            _portal.transform = CGAffineTransformMakeScale(m, m);
            _portal.center = CGPointMake(c.x + (CGRectGetMidX(pr) - c.x) * m, c.y + (CGRectGetMidY(pr) - c.y) * m);
            _portal.hidden = NO;
        }
    } else _portal.hidden = YES;
    [CATransaction commit];
}
@end

// The held lens: a live mirror of the bar itself (its glass and its icons), a little larger about the lens' middle,
// bent at its rim. It lives next to the bar (in the bar's superview), so the mirror never contains itself.
//
// 2.1.14 (owner, with the reference's video: «капля… её перетаскивать, анимации такие же, как на видео»; «блики, прозрачность,
// когда каплю переносишь, 1 в 1 как у the reference»). In the video the held drop bends hard at its rim: what lies under the
// edge comes from further inside, the band next to it is blown up, the very edge turns it over. That is the reference's bubble
// shader (a rounded rectangle with an 8 pt bevel, refractive index 1.5, intensity 0.12 × how far it is held, light
// of 0.035 caught along the rim, no tint, no blur). Layers cannot run a shader, but the render server can warp a layer
// along a mesh: the same formula is worked out here for every point of a fine mesh over the lens (denser at the edges),
// which tells it where each point's picture comes from. The mirror stays live (a video under the bar keeps playing).
static Class gBarPortalCls;
typedef struct { CGFloat x, y, z; } CLDMeshPoint3D;
typedef struct { CGPoint from; CLDMeshPoint3D to; } CLDMeshVertex;
typedef struct { unsigned int indices[4]; float w[4]; } CLDMeshFace;
static CGFloat CLDSdfRound(CGFloat px, CGFloat py, CGFloat hw, CGFloat hh, CGFloat r) {
    CGFloat qx = fabs(px) - hw + r, qy = fabs(py) - hh + r;
    CGFloat ox = MAX(qx, 0), oy = MAX(qy, 0);
    return sqrt(ox * ox + oy * oy) + MIN(MAX(qx, qy), 0) - r;
}
// the reference's BUBBLE shader for one point (x, y) of a w × h lens: how far its picture is pulled (dx, dy).
static CGPoint CLDBubbleBend(CGFloat x, CGFloat y, CGFloat w, CGFloat h, CGFloat t, CGFloat intensity) {
    CGFloat hw = w / 2, hh = h / 2, rad = MIN(hw, hh);
    CGFloat px = x - hw, py = y - hh;
    CGFloat sd = CLDSdfRound(px, py, hw, hh, rad);
    if (sd >= 0) return CGPointZero;
    CGFloat sdX = CLDSdfRound(px + 1, py, hw, hh, rad), sdY = CLDSdfRound(px, py + 1, hw, hh, rad);
    CGFloat nc = MAX(t + sd, 0) / t, ns = sqrt(MAX(0, 1 - nc * nc));
    CGFloat nx = (sdX - sd) * nc, ny = (sdY - sd) * nc, nz = ns;
    CGFloat nl = sqrt(nx * nx + ny * ny + nz * nz);
    if (nl < 1e-6) return CGPointZero;
    nx /= nl; ny /= nl; nz /= nl;
    // refract((0, 0, −1), n, 1 / 1.5)
    const CGFloat eta = 1 / 1.5;
    CGFloat k = 1 - eta * eta * (1 - nz * nz);
    if (k < 0) return CGPointZero;
    CGFloat coef = -eta * nz + sqrt(k);
    CGFloat rx = -coef * nx, ry = -coef * ny, rz = -eta - coef * nz;
    CGFloat depth = sd < -t ? t : sqrt(MAX(0, sd * (-2 * t - sd)));
    CGFloat len = (depth + 8 * t) / MAX(1e-4, -rz);
    return CGPointMake(rx * len * intensity, ry * len * intensity);
}
static CGFloat CLDMeshStep(int i, int n) { return 0.5 - 0.5 * cos(M_PI * i / n); }   // finer towards both edges
static id CLDBubbleMesh(CGSize s, CGFloat strength) {
    static Class mt;
    static SEL make;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        mt = NSClassFromString(@"CAMeshTransform");
        make = NSSelectorFromString(@"meshTransformWithVertexCount:vertices:faceCount:faces:depthNormalization:");
        if (mt && ![mt respondsToSelector:make]) mt = nil;
    });
    if (!mt || s.width < 8 || s.height < 8) return nil;
    const int N = 26, M = 22;
    CGFloat t = MAX(2, MIN(s.height / 5, 8)), inten = 0.12 * strength;
    CLDMeshVertex *v = calloc((N + 1) * (M + 1), sizeof *v);
    CLDMeshFace *f = calloc(N * M, sizeof *f);
    if (!v || !f) { free(v); free(f); return nil; }
    for (int r = 0; r <= M; r++)
        for (int c = 0; c <= N; c++) {
            CGFloat u = CLDMeshStep(c, N), w = CLDMeshStep(r, M);
            CGPoint d = CLDBubbleBend(u * s.width, w * s.height, s.width, s.height, t, inten);
            CLDMeshVertex *x = &v[r * (N + 1) + c];
            x->to = (CLDMeshPoint3D){ u, w, 0 };
            x->from = CGPointMake(u + d.x / s.width, w + d.y / s.height);
        }
    for (int r = 0; r < M; r++)
        for (int c = 0; c < N; c++) {
            unsigned a = (unsigned)(r * (N + 1) + c);
            f[r * N + c] = (CLDMeshFace){ { a, a + 1, a + (unsigned)N + 2, a + (unsigned)N + 1 }, { 0, 0, 0, 0 } };
        }
    id mesh = nil;
    @try {
        mesh = ((id (*)(id, SEL, NSUInteger, const void *, NSUInteger, const void *, NSString *))objc_msgSend)(
            mt, make, (NSUInteger)((N + 1) * (M + 1)), v, (NSUInteger)(N * M), f, @"none");
    } @catch (__unused NSException *e) { mesh = nil; }
    free(v); free(f);
    return mesh;
}
// The bar's own glass (the reference's LiveGlass shader: bevel min(11, a fifth of the bar), index 1.5, intensity 0.75): the same
// optics, much stronger, on a mesh over the whole bar. Where it would reach past the bar it takes the bar's own edge.
static id CLDBarMesh(CGSize s) {
    Class mt = NSClassFromString(@"CAMeshTransform");
    SEL make = NSSelectorFromString(@"meshTransformWithVertexCount:vertices:faceCount:faces:depthNormalization:");
    if (!mt || ![mt respondsToSelector:make] || s.width < 20 || s.height < 20) return nil;
    const int N = 44, M = 18;
    CGFloat t = MAX(1, MIN(11, MIN(s.width, s.height) / 5));
    CLDMeshVertex *v = calloc((N + 1) * (M + 1), sizeof *v);
    CLDMeshFace *f = calloc(N * M, sizeof *f);
    if (!v || !f) { free(v); free(f); return nil; }
    for (int r = 0; r <= M; r++)
        for (int c = 0; c <= N; c++) {
            CGFloat u = CLDMeshStep(c, N), w = CLDMeshStep(r, M);
            CGPoint d = CLDBubbleBend(u * s.width, w * s.height, s.width, s.height, t, 0.75);
            CLDMeshVertex *x = &v[r * (N + 1) + c];
            x->to = (CLDMeshPoint3D){ u, w, 0 };
            x->from = CGPointMake(MIN(1, MAX(0, u + d.x / s.width)), MIN(1, MAX(0, w + d.y / s.height)));
        }
    for (int r = 0; r < M; r++)
        for (int c = 0; c < N; c++) {
            unsigned a = (unsigned)(r * (N + 1) + c);
            f[r * N + c] = (CLDMeshFace){ { a, a + 1, a + (unsigned)N + 2, a + (unsigned)N + 1 }, { 0, 0, 0, 0 } };
        }
    id mesh = nil;
    @try {
        mesh = ((id (*)(id, SEL, NSUInteger, const void *, NSUInteger, const void *, NSString *))objc_msgSend)(
            mt, make, (NSUInteger)((N + 1) * (M + 1)), v, (NSUInteger)(N * M), f, @"none");
    } @catch (__unused NSException *e) { mesh = nil; }
    free(v); free(f);
    if (mesh) CLDLog(@"lg bar: edge on a mesh (lens glass)");
    return mesh;
}

@interface CLDBarLens : UIView
@property (nonatomic) CGFloat fade;   // the bar's own see-through (it fades out with TikTok's bar)
- (void)showBar:(UIView *)bar rect:(CGRect)r magnify:(CGFloat)m strength:(CGFloat)s;
@end
@implementation CLDBarLens {
    UIView *_clip, *_warp, *_ringClip, *_portal, *_ringPortal;
    CAShapeLayer *_ringMask, *_rimMask, *_shineMask;
    CAGradientLayer *_rim, *_rainbow;
    CAShapeLayer *_rainbowMask;
    CALayer *_shine;
    __weak UIView *_src;
    BOOL _meshTried, _mesh;   // the render server warps the mirror (the reference's lens); else the stepped rim below
    CGSize _meshSize;
    CGFloat _meshStrength;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.userInteractionEnabled = NO;
        _fade = 1;
        _clip = [UIView new];
        _clip.clipsToBounds = YES;
        _clip.layer.cornerCurve = kCACornerCurveContinuous;
        _clip.userInteractionEnabled = NO;
        [self addSubview:_clip];
        _warp = [UIView new];
        _warp.userInteractionEnabled = NO;
        [_clip addSubview:_warp];
        _ringClip = [UIView new];
        _ringClip.clipsToBounds = YES;
        _ringClip.userInteractionEnabled = NO;
        _ringMask = [CAShapeLayer layer];
        _ringMask.fillRule = kCAFillRuleEvenOdd;
        _ringClip.layer.mask = _ringMask;
        [_clip addSubview:_ringClip];
        // a little light caught in the bevel (the reference: + 0.035 towards the rim)
        _shine = [CALayer layer];
        _shineMask = [CAShapeLayer layer];
        _shineMask.fillRule = kCAFillRuleEvenOdd;
        _shine.mask = _shineMask;
        [_clip.layer addSublayer:_shine];
        _rim = [CAGradientLayer layer];
        _rim.startPoint = CGPointMake(0.1, 0);
        _rim.endPoint = CGPointMake(0.9, 1);
        _rim.colors = @[(id)[UIColor colorWithWhite:1 alpha:0.95].CGColor, (id)[UIColor colorWithWhite:1 alpha:0.25].CGColor,
                        (id)[UIColor colorWithWhite:1 alpha:0.2].CGColor, (id)[UIColor colorWithWhite:1 alpha:0.7].CGColor];
        _rim.locations = @[@0, @0.35, @0.7, @1];
        _rimMask = [CAShapeLayer layer];
        _rimMask.fillColor = UIColor.clearColor.CGColor;
        _rimMask.strokeColor = UIColor.blackColor.CGColor;
        _rimMask.lineWidth = 1.3;
        _rim.mask = _rimMask;
        [self.layer addSublayer:_rim];
        // 2.1.16 (owner: «сделай блики радужные, как на видео, один в один»): in the video the drop's edge parts the colours
        // (the reference's lens: red and blue bent 6 % apart) — a thin band of the spectrum round the rim, brightest where the
        // light falls (top left) and where it leaves (bottom right), laid over in «screen» so it only adds light.
        _rainbow = [CAGradientLayer layer];
        if (@available(iOS 12.0, *)) _rainbow.type = kCAGradientLayerConic;
        _rainbow.startPoint = CGPointMake(0.5, 0.5);
        _rainbow.endPoint = CGPointMake(0.5, 0);
        NSMutableArray *cols = [NSMutableArray array];
        for (int i = 0; i <= 12; i++) {
            CGFloat hue = fmod(0.62 + i / 12.0, 1.0);
            // the spectrum is strongest on the diagonal the light runs along, faint across it
            CGFloat lit = 0.35 + 0.65 * pow(fabs(cos((i / 12.0) * 2 * M_PI + M_PI_4)), 3);
            [cols addObject:(id)[UIColor colorWithHue:hue saturation:0.85 brightness:1 alpha:lit].CGColor];
        }
        _rainbow.colors = cols;
        _rainbowMask = [CAShapeLayer layer];
        _rainbowMask.fillRule = kCAFillRuleEvenOdd;
        _rainbow.mask = _rainbowMask;
        @try { _rainbow.compositingFilter = @"screenBlendMode"; } @catch (__unused NSException *e) {}
        [self.layer addSublayer:_rainbow];
    }
    return self;
}
- (UIView *)portalOf:(UIView *)src {
    if (!gBarPortalCls) gBarPortalCls = NSClassFromString(@"_UIPortalView");
    SEL init = NSSelectorFromString(@"initWithSourceView:");
    if (!gBarPortalCls || ![gBarPortalCls instancesRespondToSelector:init]) return nil;
    UIView *p = nil;
    @try {
        p = ((id (*)(id, SEL, id))objc_msgSend)([gBarPortalCls alloc], init, src);
        for (NSString *k in @[@"hidesSourceView", @"matchesPosition", @"matchesTransform", @"matchesAlpha"])
            @try { [p setValue:@NO forKey:k]; } @catch (__unused NSException *e) {}
        @try { [p setValue:@NO forKey:@"allowsHitTesting"]; } @catch (__unused NSException *e) {}
    } @catch (__unused NSException *e) { p = nil; }
    p.userInteractionEnabled = NO;
    return p;
}
static void CLDPlaceMirror(UIView *portal, UIView *bar, CGPoint c, CGSize s, CGFloat m) {
    CGSize bs = bar.bounds.size;
    portal.bounds = CGRectMake(0, 0, bs.width, bs.height);
    portal.transform = CGAffineTransformMakeScale(m, m);
    portal.center = CGPointMake(s.width / 2 - m * (c.x - bs.width / 2), s.height / 2 - m * (c.y - bs.height / 2));
}
- (void)showBar:(UIView *)bar rect:(CGRect)r magnify:(CGFloat)m strength:(CGFloat)st {
    UIView *host = bar.superview;
    if (!host) return;
    // 2.1.15: the drop is there at rest too, on every layout pass of TikTok's bar — taken out and put back it made TikTok
    // lay the bar out again (and again). Now it is only added once and otherwise moved in place.
    if (self.superview != host) { [self removeFromSuperview]; [host insertSubview:self aboveSubview:bar]; }
    else if ([host.subviews indexOfObject:self] < [host.subviews indexOfObject:bar]) [host insertSubview:self aboveSubview:bar];
    if (_src != bar) {
        [_portal removeFromSuperview]; [_ringPortal removeFromSuperview];
        _portal = [self portalOf:bar];
        _ringPortal = [self portalOf:bar];
        if (_portal) [_warp addSubview:_portal];
        if (_ringPortal) [_ringClip addSubview:_ringPortal];
        _src = bar;
    }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.frame = [host convertRect:r fromView:bar];
    CGRect b = self.bounds;
    CGFloat rad = b.size.height / 2, t = MAX(2, MIN(b.size.height / 5, 8));
    _clip.frame = b; _clip.layer.cornerRadius = rad;
    _warp.frame = b;
    _ringClip.frame = b;
    UIBezierPath *ring = [UIBezierPath bezierPathWithRoundedRect:b cornerRadius:rad];
    [ring appendPath:[UIBezierPath bezierPathWithRoundedRect:CGRectInset(b, t, t) cornerRadius:MAX(0, rad - t)]];
    _ringMask.frame = b; _ringMask.path = ring.CGPath;
    CGPoint c = CGPointMake(CGRectGetMidX(r), CGRectGetMidY(r));
    if (_portal) CLDPlaceMirror(_portal, bar, c, b.size, m);
    // The mesh: worked out again only when the lens' size or how far it is held changes (not while it slides).
    CGFloat sq = round(st * 50) / 50;
    if (!_meshTried || (_mesh && (fabs(_meshSize.width - b.size.width) > 0.5 || fabs(_meshSize.height - b.size.height) > 0.5 || fabs(_meshStrength - sq) > 0.001))) {
        id mesh = CLDBubbleMesh(b.size, sq);
        if (!_meshTried) CLDLog(@"lg lens: %@", mesh ? @"mesh (bubble)" : @"stepped rim");
        _meshTried = YES;
        _mesh = mesh != nil;
        if (mesh) @try { [_warp.layer setValue:mesh forKey:@"meshTransform"]; } @catch (__unused NSException *e) { _mesh = NO; }
        _meshSize = b.size;
        _meshStrength = sq;
    }
    // Without the mesh the rim is drawn in a step: what is under the edge band, larger still.
    _ringClip.hidden = _mesh;
    if (!_mesh && _ringPortal) CLDPlaceMirror(_ringPortal, bar, c, b.size, m * (1 + 0.06 * st));
    _shine.frame = b;
    _shineMask.frame = b; _shineMask.path = ring.CGPath;
    _shine.backgroundColor = [UIColor colorWithWhite:1 alpha:0.035 * st].CGColor;
    _rim.frame = b; _rimMask.frame = b;
    _rimMask.path = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(b, 0.65, 0.65) cornerRadius:MAX(0, rad - 0.65)].CGPath;
    // the reference's bubble has no drawn edge (its bend is the edge): with the mesh only a faint one is kept, so the drop
    // still reads where the render server would not warp a portal
    _rim.opacity = _mesh ? 0.45 * st : 0.35 + 0.65 * st;
    // the spectrum's band: 2.5 pt just inside the rim, as bright as the lens is bent
    _rainbow.frame = b; _rainbowMask.frame = b;
    UIBezierPath *band = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(b, 0.5, 0.5) cornerRadius:MAX(0, rad - 0.5)];
    [band appendPath:[UIBezierPath bezierPathWithRoundedRect:CGRectInset(b, 3, 3) cornerRadius:MAX(0, rad - 3)]];
    _rainbowMask.path = band.CGPath;
    _rainbow.opacity = 0.16 + 0.34 * st;
    self.alpha = _fade * (_mesh ? 1 : MIN(1, st * 1.6));
    self.hidden = _fade < 0.01;
    [CATransaction commit];
}
@end

@implementation CLDM3TabBar {
    NSMutableArray<CLDM3Item *> *_items;
    NSInteger _selected;
    UIVisualEffectView *_glassBG;      // Liquid Glass: the capsule itself (the system's material, when there is no live blur)
    CLDLiveBlur *_liveBG;              // 2.1.12: the live, see-through blur of what is behind the bar
    UIView *_liveTint;                 // its faint tint
    CLDBarEdge *_edge;                 // 2.1.13: the bent edge band and the lit rim
    CLDBarLens *_barLens;              // 2.1.12: the held lens (a mirror of the bar)
    UILongPressGestureRecognizer *_press;
    CGFloat _mx, _mHold;               // where the drop is along the bar (NAN = not placed yet), how far it is a lens (0…1)
    BOOL _mDragging, _mMoved;
    BOOL _mHopping;                    // 2.1.38: travelling to a newly opened tab (the drop flows over, half a lens)
    CGFloat _mDragX, _mDownX;
    __weak CLDM3Item *_mFrom;
    CFTimeInterval _mTickAt, _mTouchedAt;
    UIColor *_quietC, *_litC;         // the tabs' glyphs: away from the drop, and on it
    UIView *_selPill;                  // Liquid Glass: the resting selection (a soft grey pill, no accent)
    CLDGlassDrop *_drop;               // Liquid Glass: the held selection
    UIVisualEffectView *_appleLens;    // 2.1.36: the held drop as Apple's glass (iOS 26+)
    CADisplayLink *_dropLink;
    CLDSpring _dx, _da, _st;           // the drop's x, its size (pill → drop) and its stretch
    CLDSpring _dl;                     // 2.1.10: how much of a lens it is (0 pill … 1 held)
    CGFloat _dropTargetL;
    NSInteger _dropPhase;              // 0 at rest, 1 flowing after a tap, 2 held, 3 landing after a hold
    CGFloat _flowDist;                 // a tap's flight: how far it had to go
    UIColor *_inkC, *_blueC;           // the tabs' glyphs: plain, and the open (or lens-covered) tab's blue
    BOOL _fromDrop;                    // the tap comes from a released drop
    CGFloat _dropTargetX, _dropTargetA, _dropY;
    BOOL _dropReleasing;
    CLDM3Item *_dropTo;
    BOOL _glassLight;                  // light glass and dark glyphs (light theme outside the feeds)
    UILongPressGestureRecognizer *_hold;
    UIPanGestureRecognizer *_drag;
    BOOL _holding;
    CLDM3Item *_holdStart;
    NSInteger _styleBuilt;
    BOOL _switchPending;     // a tab switch animation is scheduled for the next run-loop turn
    CFTimeInterval _freezeUntil;   // 2.1.1: re-tap of the open tab — titles hold still until then
    NSString *_sig, *_lastSig;
    CGRect _lastBounds;
    BOOL _animating;         // a tab switch is mid-animation; layout must not snap it
    CGRect _lastShadowBounds;      // 2.1.9: the shadow path is made again only when these change
    CGFloat _lastShadowRadius;
}

- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        _items = [NSMutableArray array];
        _selected = -1;
        _styleBuilt = -1;
        // Liquid Glass (2.1.12, as in the reference): the drop on the OPEN tab is taken at the touch itself (no wait) and can be slid
        // along the bar; letting go over another tab opens it, a touch that did not move is the open tab's re-tap. A touch on
        // any other tab stays that tab's own.
        _mx = NAN;
        _press = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(pressed:)];
        _press.minimumPressDuration = 0;
        _press.allowableMovement = CGFLOAT_MAX;
        _press.cancelsTouchesInView = YES;
        _press.delaysTouchesBegan = NO;
        _press.delaysTouchesEnded = NO;
        _press.delegate = self;
        [self addGestureRecognizer:_press];
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.layer.borderWidth = 1;
        self.layer.shadowColor = UIColor.blackColor.CGColor;
        self.layer.shadowOpacity = 0.25;
        self.layer.shadowRadius = 12;
        self.layer.shadowOffset = CGSizeMake(0, 4);
    }
    return self;
}

#pragma mark design systems (0.85)

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)o { return YES; }
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    if (g != _press) return YES;
    // 2.1.14: as in the reference, the drop is held and dragged whatever the motion setting («Уменьшение движения» used to
    // switch the drag off altogether).
    if (CLDBarDesign() != 1) return NO;
    CLDM3Item *sel = [self selectedItem];
    return sel && CGRectContainsPoint(CGRectInset(sel.frame, -2, -8), [g locationInView:self]);
}

- (void)buildStyle {
    NSInteger d = CLDBarDesign();
    if (d == _styleBuilt) return;
    _styleBuilt = d;
    if (d == 1) {
        if (!_selPill) {
            // 2.1.36 (owner: «ликвид глас ужасен, сделай, чтобы невозможно было отличить от маргиТ»): the reference draws
            // Telegram's glass shader, which copies Apple's liquid glass; on iOS 26+ the bar IS Apple's glass (no home-made
            // live blur, no drawn rim). Older iOS keeps the 2.1.12 path.
            // 2.1.37 (owner: «формы норм, но это просто чёрная штука, а должно быть размытие, стекло, рассеивание»): Apple's
            // glass alone over a dark video showed almost nothing of it. As Telegram's glass bar (blur3): what is under the
            // bar blurred live, a tint over it, and the glass itself (Apple's, clear: its lensing and lit rim) on top.
            _liveBG = [[CLDLiveBlur alloc] initWithFrame:CGRectZero];
            _liveBG.clipsToBounds = YES;
            _liveBG.layer.cornerCurve = kCACornerCurveContinuous;
            _liveTint = [UIView new];
            _liveTint.userInteractionEnabled = NO;
            _liveTint.layer.cornerCurve = kCACornerCurveContinuous;
            // 2.1.38 (owner: «сделай, чтобы понижение прозрачности на него не влияло; более прозрачным, прям как у маргиТ»):
            // iOS turns every system material (Apple's glass included) opaque with «Понижение прозрачности» — that was the
            // black bar. The bar is the mod's own glass again for everyone, with the reference's numbers (UiStyle LIQUID:
            // a light blur, the surface's colour at 0x2E, the bevel and lit rim of CLDBarEdge); the system's material only
            // where no live blur exists.
            if (!_liveBG.live) {
                _liveBG = nil;
                _glassBG = [[UIVisualEffectView alloc] initWithEffect:[CLDTheme glassEffectTint:nil clear:YES interactive:NO]];
                _glassBG.userInteractionEnabled = NO;
                _glassBG.clipsToBounds = YES;
                _glassBG.layer.cornerCurve = kCACornerCurveContinuous;
            }
            _selPill = [UIView new];
            _selPill.userInteractionEnabled = NO;
            _selPill.layer.cornerCurve = kCACornerCurveContinuous;
        }
        UIView *bg = _liveBG ?: _glassBG;
        if (!_edge) _edge = [[CLDBarEdge alloc] initWithFrame:CGRectZero];
        if (bg.superview != self) [self insertSubview:bg atIndex:0];
        if (_liveTint.superview != self) [self insertSubview:_liveTint aboveSubview:bg];
        if (_liveBG && _glassBG && _glassBG.superview != self) [self insertSubview:_glassBG aboveSubview:_liveTint];
        if (_edge && _edge.superview != self) [self insertSubview:_edge aboveSubview:_liveTint];
        if (_selPill.superview != self) [self insertSubview:_selPill aboveSubview:_edge ?: (_liveBG && _glassBG ? (UIView *)_glassBG : _liveTint)];
    } else {
        [self endDrop];
        [_liveBG removeFromSuperview];
        [_liveTint removeFromSuperview];
        [_edge removeFromSuperview];
        [_glassBG removeFromSuperview];
        [_selPill removeFromSuperview];
        [_barLens removeFromSuperview];
    }
    self.layer.shadowOpacity = d == 1 ? 0 : d == 2 ? 0.10 : 0.25;
    self.layer.shadowRadius = d == 1 ? 0 : d == 2 ? 6 : 12;
}

- (CLDM3Item *)selectedItem {
    return _selected >= 0 && _selected < (NSInteger)_items.count && !_items[_selected].plus ? _items[_selected] : nil;
}

// The resting selection: a pill inside the tab's slot, as tall as the icon with its title.
- (CGRect)pillRectFor:(CLDM3Item *)it {
    CGRect f = it.frame;
    CGFloat w = MIN(f.size.width - 6, 78), h = MIN(f.size.height - 10, 46);
    return CGRectMake(CGRectGetMidX(f) - w / 2, CGRectGetMidY(f) - h / 2, w, h);
}

// Looks that follow the items' (unchanged) frames: the glass, the pill, Nothing's corners.
- (void)styleLayout {
    NSInteger d = CLDBarDesign();
    CGRect b = self.bounds;
    if (d == 2) self.layer.cornerRadius = MIN(b.size.height / 2.0, 20);
    if (d != 1) return;
    for (UIView *v in @[_liveBG ?: (UIView *)_glassBG, _liveTint]) {
        if (!v) continue;
        v.frame = b;
        v.layer.cornerRadius = self.layer.cornerRadius;
    }
    if (_liveBG && _glassBG) { _glassBG.frame = b; _glassBG.layer.cornerRadius = self.layer.cornerRadius; }
    _edge.frame = b;
    [_edge updateForBar:self page:CLDTabController(self.tabBar).selectedViewController.view];
    if (_dropLink) return;   // in motion: the drop's own tick places it
    CLDM3Item *sel = [self selectedItem];
    _selPill.hidden = sel == nil;
    if (!sel) return;
    // 2.1.38: a drop resting elsewhere travels to the open tab (it used to jump there when TikTok switched the tab itself)
    if (!isnan(_mx) && fabs(_mx - CGRectGetMidX(sel.frame)) > 1 && self.window && !self.hidden) {
        if (fabs(_mx - CGRectGetMidX(sel.frame)) > [self slotWidth] * 0.5) _mHopping = YES;
        [self kickDrop];
        return;
    }
    _mx = CGRectGetMidX(sel.frame);
    [self placeRestDrop];
    [self paintGlyphs];
}

- (CLDM3Item *)itemAtX:(CGFloat)x {
    for (CLDM3Item *it in _items) if (!it.hidden && x >= CGRectGetMinX(it.frame) && x <= CGRectGetMaxX(it.frame)) return it;
    return nil;
}

// The tabs' own glyphs under the drop are cut out of them (the drop shows them magnified instead).
- (void)cutHolesFor:(CGRect)hole {
    for (CLDM3Item *it in _items) {
        if (CGRectIsNull(hole) || CGRectIsEmpty(hole) || !CGRectIntersectsRect(it.frame, hole)) {
            if (it.layer.mask) it.layer.mask = nil;
            continue;
        }
        CAShapeLayer *m = [it.layer.mask isKindOfClass:CAShapeLayer.class] ? (CAShapeLayer *)it.layer.mask : nil;
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        if (!m) { m = [CAShapeLayer layer]; m.fillRule = kCAFillRuleEvenOdd; it.layer.mask = m; }
        m.frame = it.bounds;
        CGRect h = CGRectInset([self convertRect:hole toView:it], 2, 2);
        UIBezierPath *p = [UIBezierPath bezierPathWithRect:CGRectInset(it.bounds, -60, -60)];
        [p appendPath:[UIBezierPath bezierPathWithRoundedRect:h cornerRadius:h.size.height / 2.0]];
        m.path = p.CGPath;
        [CATransaction commit];
    }
}

- (CGFloat)clampDropX:(CGFloat)x {
    CGFloat w = _drop.bounds.size.width, W = self.bounds.size.width;
    return MIN(MAX(x, w / 2 - 4), W - w / 2 + 4);
}

// 2.1.12 (owner: the reference's bar as the model). The drop slides on soft exponential easing, no spring and no overshoot: it
// follows a finger closely and moves between tabs softly; it grows into the lens while held. The knobs:
static const double kDropFollow = 0.040;   // s: how closely the drop follows the finger
static const double kDropSlide = 0.090;    // s: how softly it slides to a newly opened tab
static const double kDropGrow = 0.070;     // s: how fast it grows into the lens and back
static const CGFloat kLensWider = 12, kLensTaller = 16;   // pt per side past the resting drop's size when fully held
static const CGFloat kLensMagnify = 0.06;  // the bar under the lens is drawn this much larger
// 2.1.15 (owner: «каплю сделай тоже стеклянной, и такой же эффект у неё при перетаскивании, как на видео»): the drop is the
// lens at rest too — the resting drop's size, its rim bent half as hard; held, it grows and bends fully.
__attribute__((unused)) static const CGFloat kRestBend = 0.5;   // 2.1.15–2.1.20 only

- (CGFloat)slotWidth {
    NSUInteger n = 0;
    for (CLDM3Item *it in _items) if (!it.hidden) n++;
    return n ? (self.bounds.size.width - 12) / n : self.bounds.size.width;
}
// The resting drop: as wide as a tab, a few points short of the bar's height.
- (CGRect)restRectAt:(CGFloat)x {
    CGFloat w = MAX(20, [self slotWidth] - 4), h = MAX(20, self.bounds.size.height - 8);
    return CGRectMake(x - w / 2, CGRectGetMidY(self.bounds) - h / 2, w, h);
}
- (void)placeRestDrop {
    if (isnan(_mx)) return;
    CGRect r = [self restRectAt:_mx];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _selPill.frame = r;
    _selPill.layer.cornerRadius = r.size.height / 2;
    _selPill.alpha = 1 - _mHold;
    _selPill.hidden = NO;
    [CATransaction commit];
    [self placeLens];
}
// 2.1.36: on iOS 26+ the held drop is Apple's clear, interactive glass — the reference's lens (Telegram's shader) is a copy
// of it. Its size and timing are the reference's (rest → held: 12 / 16 pt wider / taller each side, as far as it is held,
// the lens 6 % larger), it lies over the tabs and refracts them, and it fades in as it grows out of the resting drop.
- (void)placeAppleLens {
    BOOL show = CLDBarDesign() == 1 && !isnan(_mx) && self.window && self.superview && [self selectedItem] && _mHold > 0.01 && !self.hidden && self.alpha > 0.01;
    if (!show) { _appleLens.hidden = YES; return; }
    if (!_appleLens) {
        _appleLens = [[UIVisualEffectView alloc] initWithEffect:[CLDTheme glassEffectTint:nil clear:YES interactive:YES]];
        _appleLens.userInteractionEnabled = NO;
        _appleLens.clipsToBounds = YES;
        _appleLens.layer.cornerCurve = kCACornerCurveContinuous;
        _appleLens.layer.shadowColor = UIColor.blackColor.CGColor;
        _appleLens.layer.shadowOpacity = 0.18;
        _appleLens.layer.shadowRadius = 10;
        _appleLens.layer.shadowOffset = CGSizeMake(0, 3);
    }
    if (_appleLens.superview != self) [self addSubview:_appleLens];
    [self bringSubviewToFront:_appleLens];
    for (UIView *up = self.superview; up && up != self.window; up = up.superview) {   // it rises above the bar
        if (up.clipsToBounds) up.clipsToBounds = NO;
        if (up == self.tabBar) break;
    }
    CGRect rest = [self restRectAt:_mx];
    CGRect r = CGRectInset(rest, -kLensWider * _mHold, -kLensTaller * _mHold);
    CGFloat m = 1 + kLensMagnify * _mHold;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _appleLens.hidden = NO;
    _appleLens.bounds = CGRectMake(0, 0, r.size.width, r.size.height);
    _appleLens.center = CGPointMake(CGRectGetMidX(r), CGRectGetMidY(r));
    _appleLens.transform = CGAffineTransformMakeScale(m, m);
    _appleLens.layer.cornerRadius = r.size.height / 2;
    _appleLens.alpha = MIN(1, _mHold * 1.6);
    [CATransaction commit];
}

// The glass drop over the open tab (CLDBarLens): grown and bent harder as far as it is held.
// 2.1.21 (owner: «полностью замени на прямой порт… максимально точный перенос 1:1»): as in the reference, the drop at
// rest is the flat pill (white 13 % on a dark bar, black 8 % on a light one); the glass lens exists only while the drop
// is held, grows out of it and bends as hard as it is held (0.12 × hold). This takes back the 2.1.15 glass drop at rest.
- (void)placeLens {
    _appleLens.hidden = YES;   // 2.1.38: Apple's glass is not used for the drop (opaque with «Понижение прозрачности»)
    if (CLDBarDesign() != 1 || isnan(_mx) || !self.window || !self.superview || ![self selectedItem] || _mHold < 0.01) { _barLens.hidden = YES; return; }
    if (!_barLens) _barLens = [[CLDBarLens alloc] initWithFrame:CGRectZero];
    CGRect r = CGRectInset([self restRectAt:_mx], -kLensWider * _mHold, -kLensTaller * _mHold);
    if (_mHold > 0.01)   // the lens rises above the bar: what holds the bar must not cut it off
        for (UIView *up = self.superview; up && up != self.window; up = up.superview) {
            if (up.clipsToBounds) up.clipsToBounds = NO;
            if (up == self.tabBar) break;
        }
    _barLens.fade = self.hidden ? 0 : self.alpha;
    [_barLens showBar:self rect:r magnify:1 + kLensMagnify * _mHold strength:_mHold];
}
- (UIView *)lensView { return _barLens; }
- (void)setHidden:(BOOL)hidden {
    [super setHidden:hidden];
    if (hidden) { _barLens.hidden = YES; _appleLens.hidden = YES; } else [self placeLens];
}
- (void)setAlpha:(CGFloat)alpha {
    [super setAlpha:alpha];
    // 2.1.16 (owner: «капля часто не отображается»): after the bar faded out and back in, the drop stayed hidden until the
    // next layout of the bar. It comes back with the bar's own alpha now.
    if (_barLens) { _barLens.fade = self.hidden ? 0 : alpha; if (alpha > 0.01) [self placeLens]; else _barLens.hidden = YES; }
    if (_appleLens) { if (alpha > 0.01) [self placeLens]; else _appleLens.hidden = YES; }
}
- (void)removeFromSuperview {
    [_barLens removeFromSuperview];
    [_appleLens removeFromSuperview];
    [super removeFromSuperview];
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (!self.window) { _barLens.hidden = YES; _appleLens.hidden = YES; } else [self placeLens];
}
- (void)paintGlyphs {
    if (!_quietC || !_litC) return;
    CGFloat slot = MAX(1, [self slotWidth]);
    for (CLDM3Item *it in _items) {
        if (it.hidden || it.plus) continue;
        it.icon.transform = CGAffineTransformIdentity;
        it.label.transform = CGAffineTransformIdentity;
        // The tab under the drop is lit; the colour follows the drop as it slides (the reference's «lift»).
        CGFloat lift = isnan(_mx) ? 0 : MAX(0, 1 - fabs(CGRectGetMidX(it.frame) - _mx) / slot);
        lift = round(lift * 20) / 20;
        UIColor *c = CLDBlendColor(_quietC, _litC, lift);
        if (!it.avatar && ![it.icon.tintColor isEqual:c]) it.icon.tintColor = c;
        if (![it.label.textColor isEqual:c]) it.label.textColor = c;
    }
}

static UIColor *CLDBlendColor(UIColor *a, UIColor *b, CGFloat t) {
    CGFloat r1 = 0, g1 = 0, b1 = 0, a1 = 1, r2 = 0, g2 = 0, b2 = 0, a2 = 1;
    if (![a getRed:&r1 green:&g1 blue:&b1 alpha:&a1] || ![b getRed:&r2 green:&g2 blue:&b2 alpha:&a2]) return t < 0.5 ? a : b;
    return [UIColor colorWithRed:r1 + (r2 - r1) * t green:g1 + (g2 - g1) * t blue:b1 + (b2 - b1) * t alpha:a1 + (a2 - a1) * t];
}

- (void)kickDrop {
    if (CLDBarDesign() != 1 || !self.window) return;
    if (!_dropLink) {
        _mTickAt = 0;
        _dropLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(dropTick:)];
        if (@available(iOS 15.0, *)) _dropLink.preferredFrameRateRange = CAFrameRateRangeMake(60, 120, 120);
        [_dropLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    }
}

- (void)endDrop {
    [_dropLink invalidate];
    _dropLink = nil;
    _mDragging = NO;
    _mHold = 0;
    if (CLDBarDesign() != 1) { _barLens.hidden = YES; _appleLens.hidden = YES; }
    [self styleLayout];
}

- (void)dropTick:(CADisplayLink *)l {
    if (!self.window || CLDBarDesign() != 1) { [self endDrop]; return; }
    CFTimeInterval now = CACurrentMediaTime();
    double dt = _mTickAt > 0 ? MIN(0.064, MAX(0.001, now - _mTickAt)) : 1.0 / 60;
    _mTickAt = now;
    // a finger that went away without an end or a cancel does not keep the drop held (the reference: 4 s)
    if (_mDragging && now - _mTouchedAt > 4.0) _mDragging = NO;
    CLDM3Item *sel = [self selectedItem];
    CGFloat goal = _mDragging ? _mDragX : sel ? CGRectGetMidX(sel.frame) : _mx;
    if (isnan(_mx)) _mx = goal;
    if (isnan(goal)) { [self endDrop]; return; }
    _mx += (goal - _mx) * (1 - exp(-dt / (_mDragging ? kDropFollow : kDropSlide)));
    // 2.1.38 (owner: «анимация перехода между вкладками: капля перелазить должна, в маргиТ / ТГ это есть»): on its way to
    // a tab opened with a tap the drop rises into a part of the lens and settles back as it arrives.
    BOOL travelling = _mHopping && !_mDragging && fabs(goal - _mx) > [self slotWidth] * 0.18;
    CGFloat want = _mDragging ? 1 : travelling ? 0.45 : 0;
    _mHold += (want - _mHold) * (1 - exp(-dt / kDropGrow));
    BOOL moving = fabs(goal - _mx) > 0.5 || fabs(want - _mHold) > 0.01;
    if (!moving) { _mx = goal; _mHold = want; _mHopping = NO; }
    [self placeRestDrop];   // and the glass drop over it
    [self paintGlyphs];
    if (!moving && !_mDragging) { [_dropLink invalidate]; _dropLink = nil; }
}

- (void)pressed:(UILongPressGestureRecognizer *)g {
    if (CLDBarDesign() != 1) return;
    CGPoint p = [g locationInView:self];
    CGRect b = self.bounds;
    _mTouchedAt = CACurrentMediaTime();
    switch (g.state) {
        case UIGestureRecognizerStateBegan:
            _mFrom = [self selectedItem];
            if (!_mFrom) return;
            _mDragging = YES; _mMoved = NO;
            _mDragX = _mDownX = p.x;
            [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleSoft] impactOccurred];
            [self kickDrop];
            {   // once a minute at most: whether the drop was taken and how its lens is drawn (the developer report)
                static CFTimeInterval said;
                if (_mTouchedAt - said > 60) { said = _mTouchedAt; CLDLog(@"lg drop: held on tab %ld", (long)_selected); }
            }
            break;
        case UIGestureRecognizerStateChanged: {
            if (!_mDragging) return;
            if (fabs(p.x - _mDownX) > 8) _mMoved = YES;
            // the reference: the drop follows the finger to the bar's very ends
            CGFloat lo = CGRectGetMinX(b), hi = CGRectGetMaxX(b);
            CGFloat old = _mDragX;
            _mDragX = MAX(lo, MIN(hi, p.x));
            CLDM3Item *a = [self itemAtX:old], *c = [self itemAtX:_mDragX];
            if (c && a != c && !c.plus) [[UISelectionFeedbackGenerator new] selectionChanged];
            [self kickDrop];
            break;
        }
        case UIGestureRecognizerStateEnded: {
            if (!_mDragging) return;
            _mDragging = NO;
            CLDM3Item *over = [self itemAtX:_mDragX], *from = _mFrom;
            [self kickDrop];
            if (!_mMoved || !over || over == from) { if (from) [self tapped:from]; }   // not moved: the open tab's re-tap
            else if (!over.plus) {
                [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
                _fromDrop = YES;
                [self tapped:over];
                _fromDrop = NO;
            }
            break;
        }
        default:
            _mDragging = NO;
            [self kickDrop];
            break;
    }
}

- (CLDM3Item *)makeItem {
    CLDM3Item *it = [CLDM3Item new];
    it.pill = [UIView new];
    it.pill.userInteractionEnabled = NO;
    it.pill.layer.cornerCurve = kCACornerCurveContinuous;
    it.icon = [UIImageView new];
    it.icon.contentMode = UIViewContentModeScaleAspectFit;
    it.label = [UILabel new];
    it.label.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    it.label.adjustsFontSizeToFitWidth = YES;
    it.label.minimumScaleFactor = 0.75;
    it.badge = [UILabel new];
    it.badge.font = [UIFont systemFontOfSize:11 weight:UIFontWeightBold];
    it.badge.textColor = UIColor.whiteColor;
    it.badge.textAlignment = NSTextAlignmentCenter;
    it.badge.clipsToBounds = YES;
    it.clipsToBounds = YES;   // a shrinking tab cuts its title off, as in the reference
    for (UIView *v in @[it.pill, it.icon, it.label, it.badge]) [it addSubview:v];
    [it addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
    return it;
}

- (CLDM3Item *)plusItem {
    for (CLDM3Item *it in _items) if (it.plus) return it;
    return nil;
}

// Touches on the capsule's background fall through (TikTok's "+" sits above it).
- (UIView *)hitTest:(CGPoint)p withEvent:(UIEvent *)e {
    UIView *v = [super hitTest:p withEvent:e];
    return v == self ? nil : v;
}

- (void)tapped:(CLDM3Item *)it {
    UIView *src = it.source;
    if (!src) return;
    // The switch animation starts from the tap itself, before TikTok is told: waiting for
    // TikTok to report the new tab left the animation inside its own (animation-less)
    // transition code, or on a fresh bar — it never played. TikTok's later report then
    // matches and changes nothing; if TikTok refuses the tab, its report moves us back.
    NSInteger idx = (NSInteger)[_items indexOfObject:it];
    // 2.1.1 (owner: «тап на уже активную вкладку: текст дёргается; должно быть только тактильное нажатие + небольшое
    // увеличение и плавное возвращение»): the open tab answers with a light tap of the Taptic Engine and a short
    // swell; its title holds still while TikTok refreshes behind it.
    if (!it.plus && idx != NSNotFound && idx == _selected) {
        _freezeUntil = CACurrentMediaTime() + 1.4;
        [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
        [it.layer removeAllAnimations];
        [UIView animateWithDuration:0.11 delay:0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction
                         animations:^{ it.transform = CGAffineTransformMakeScale(1.07, 1.07); }
                         completion:^(__unused BOOL f) {
            [UIView animateWithDuration:0.32 delay:0 usingSpringWithDamping:0.9 initialSpringVelocity:0
                                options:UIViewAnimationOptionAllowUserInteraction animations:^{ it.transform = CGAffineTransformIdentity; } completion:nil];
        }];
        CLDTabTap(src);
        return;
    }
    [[UISelectionFeedbackGenerator new] selectionChanged];
    if (!it.plus && idx != NSNotFound && idx != _selected && _selected >= 0) {
        NSInteger old = _selected;
        _selected = idx;   // gLastSelected stays: a bar TikTok re-creates now still animates old → new
        NSArray<UIView *> *btns = self.tabBar ? CLDTabButtons(self.tabBar) : nil;
        if (btns.count == _items.count) [self fill:btns];
        [self switchFrom:old];
    }
    NSInteger dsn = CLDBarDesign();
    if (dsn == 1 && _fromDrop) { if (it.plus) CLDPlusTap(src); else CLDTabTap(src);
        __weak typeof(self) wd = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [wd sync:YES]; });
        return; }
    CGFloat squeeze = dsn == 2 ? 0.95 : dsn == 1 ? 0.9 : 0.92;
    [UIView animateWithDuration:dsn == 2 ? 0.08 : 0.12 animations:^{ it.transform = CGAffineTransformMakeScale(squeeze, squeeze); }
                     completion:^(__unused BOOL f) {
        if (dsn == 2) {
            [UIView animateWithDuration:0.18 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{ it.transform = CGAffineTransformIdentity; } completion:nil];
            return;
        }
        [UIView animateWithDuration:dsn == 1 ? 0.45 : 0.3 delay:0 usingSpringWithDamping:dsn == 1 ? 0.5 : 0.55 initialSpringVelocity:0.6 options:0
                         animations:^{ it.transform = CGAffineTransformIdentity; } completion:nil];
    }];
    if (it.plus) CLDPlusTap(src); else CLDTabTap(src);
    __weak typeof(self) ws = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [ws sync:YES]; });
}

- (void)sync:(BOOL)animated {
    UIView *bar = self.tabBar;
    if (!bar) return;
    NSArray<UIView *> *btns = CLDTabButtons(bar);
    if (!btns.count) return;
    while (_items.count < btns.count) { CLDM3Item *it = [self makeItem]; [self addSubview:it]; [_items addObject:it]; }
    while (_items.count > btns.count) { [_items.lastObject removeFromSuperview]; [_items removeLastObject]; }

    NSInteger sel = [self selectionIn:btns];
    if (sel < 0) for (NSUInteger i = 0; i < btns.count; i++)
        if ([btns[i] isKindOfClass:UIControl.class] && ((UIControl *)btns[i]).isSelected) sel = (NSInteger)i;
    if (sel < 0) sel = _selected >= 0 ? _selected : 0;

    // A tab switch: TikTok reports it from inside its own layout / transition code, often
    // under +[UIView performWithoutAnimation:] — an animation started there finishes
    // instantly (the pill just jumped). So the flow starts on the next run-loop turn,
    // outside TikTok's call; until then the bar keeps showing the old tab.
    if (_selected >= 0 && sel != _selected) {
        if (_switchPending) return;
        _switchPending = YES;
        __weak typeof(self) ws = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            CLDM3TabBar *s = ws;
            if (!s) return;
            s->_switchPending = NO;
            NSArray<UIView *> *now = CLDTabButtons(s.tabBar);
            NSInteger cur = [s selectionIn:now];
            if (cur < 0 || cur == s->_selected) return;
            NSInteger old = s->_selected;
            s->_selected = cur;
            gLastSelected = cur;
            [s fill:now];
            [s switchFrom:old];
        });
        return;
    }
    if (_selected < 0 && gLastSelected >= 0 && gLastSelected != sel && gLastSelected < (NSInteger)_items.count
        && !_items[gLastSelected].plus && !CGRectIsEmpty(self.bounds)) {
        // A new bar for the same app (TikTok re-creates it on some tab switches): play the
        // switch from the tab the old bar showed.
        _selected = gLastSelected;
        [self fill:btns];
        [self layoutItems];
        [self showSelection];
        NSInteger old = _selected;
        _selected = sel;
        gLastSelected = sel;
        [self fill:btns];
        [self switchFrom:old];
        return;
    }
    BOOL first = _selected < 0;
    _selected = sel;
    gLastSelected = sel;
    [self fill:btns];
    if (_animating) return;
    BOOL resized = !CGRectEqualToRect(_lastBounds, self.bounds);
    if (first || resized || !_lastSig || ![_lastSig isEqualToString:_sig]) {
        _lastBounds = self.bounds;
        _lastSig = _sig;
        if (first || resized) {
            [self layoutItems];
            [self showSelection];
            return;
        }
        // 2.1.1: during a re-tap's settle nothing moves at all (the owner saw the title jitter).
        if (CACurrentMediaTime() < _freezeUntil) return;
        // Same tab, new content (re-tapping «Главная» changes its title / status for a
        // moment): eased, never a jump.
        BOOL was = UIView.areAnimationsEnabled;
        [UIView setAnimationsEnabled:YES];
        [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.85 initialSpringVelocity:0
                            options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                         animations:^{ [self layoutItems]; [self showSelection]; } completion:nil];
        [UIView setAnimationsEnabled:was];
    }
}

// Pill and title on the selected tab only (no animation).
- (void)showSelection {
    for (NSUInteger i = 0; i < _items.count; i++) {
        CLDM3Item *it = _items[i];
        if (it.plus) continue;
        BOOL on = (NSInteger)i == _selected;
        BOOL glass = CLDBarDesign() == 1;   // Liquid Glass: every title shows, the pill is the bar's own (_selPill)
        it.pill.alpha = on && !glass ? 1 : 0;
        it.label.alpha = on || glass ? 1 : 0;
    }
}

// 2.1.19 (owner: «после того как приложение было в фоне… таббар на вкладке, в которой ты был перед выходом, а само
// приложение в рекомендациях»): TikTok's buttons often have no view controller of their own, and after TikTok puts its
// root back on Home by itself their «selected» flag stays on the old tab. The tab TikTok really shows is then told by
// the screen its tab controller has selected (its class: feed, friends, inbox, profile, shop).
static NSInteger CLDRoleOfScreen(UIViewController *vc) {
    for (int d = 0; vc && d < 3; d++) {
        NSString *n = NSStringFromClass(vc.class);
        if ([n containsString:@"Profile"]) return 3;
        if ([n containsString:@"Inbox"] || [n containsString:@"Notification"] || [n containsString:@"Message"]) return 2;
        if ([n containsString:@"Friend"] || [n containsString:@"Following"]) return 1;
        if ([n containsString:@"Shop"] || [n containsString:@"Mall"] || [n containsString:@"ECM"]) return 4;
        if ([n containsString:@"Feed"] || [n containsString:@"Home"]) return 0;
        vc = [vc isKindOfClass:UINavigationController.class] ? ((UINavigationController *)vc).viewControllers.firstObject
                                                              : vc.childViewControllers.firstObject;
    }
    return -1;
}
static NSInteger CLDShownTab(UITabBarController *tbc, NSArray<UIView *> *btns) {
    if (!tbc) return -1;
    for (NSUInteger i = 0; i < btns.count; i++) {
        id vc = CLDKV(btns[i], @"viewController");
        if (vc && vc == tbc.selectedViewController) return (NSInteger)i;
    }
    NSInteger role = CLDRoleOfScreen(tbc.selectedViewController);
    if (role < 0) return -1;
    for (NSUInteger i = 0; i < btns.count; i++) if (CLDTabRole(CLDTabTitle(btns[i])) == role) return (NSInteger)i;
    return -1;
}
- (NSInteger)selectionIn:(NSArray<UIView *> *)btns {
    NSInteger shown = CLDShownTab(CLDTabController(self.tabBar), btns);
    if (shown >= 0) return shown;
    for (NSUInteger i = 0; i < btns.count; i++)
        if ([btns[i] isKindOfClass:UIControl.class] && ((UIControl *)btns[i]).isSelected) return (NSInteger)i;
    return -1;
}

// SF Symbols are looked up once per name (sync runs on every tab bar layout).
static UIImage *CLDSymbol(NSString *name, CGFloat size, UIImageSymbolWeight w) {
    static NSMutableDictionary<NSString *, UIImage *> *cache;
    if (!cache) cache = [NSMutableDictionary dictionary];
    NSString *k = [NSString stringWithFormat:@"%@|%.0f|%ld", name, size, (long)w];
    UIImage *img = cache[k];
    if (!img) {
        img = [UIImage systemImageNamed:name withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:size weight:w]];
        if (img) cache[k] = img;
    }
    return img;
}

// Contents of every item for the current selection; _sig sums up what was drawn, so a
// layout pass with nothing new skips the relayout.
- (void)fill:(NSArray<UIView *> *)btns {
    NSInteger sel = _selected;
    NSInteger design = CLDBarDesign();
    [self buildStyle];
    CLDTheme *th = CLDTheme.shared;
    UIColor *iconC = CLDTone(0.06, 0.82), *labelC = CLDTone(0.05, 0.95), *selIconC = labelC, *pillC = CLDTone(0.22, 0.32);
    if (design == 1) {
        // Liquid Glass (2.1.6, owner: «к нему не должен применяться акцент», «в светлой теме в профиле просто не видно
        // текст»): no accent anywhere. Over the video feeds the glass is dark with white glyphs; on the other tabs it
        // follows TikTok's theme, so a light profile gets light glass with dark glyphs.
        NSInteger selRole = sel >= 0 && sel < (NSInteger)btns.count ? CLDTabRole(CLDTabTitle(btns[sel])) : 0;
        BOOL light = selRole != 0 && selRole != 1 && self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleLight;
        if (light != _glassLight || !_selPill.backgroundColor) {
            _glassLight = light;
            _glassBG.overrideUserInterfaceStyle = light ? UIUserInterfaceStyleLight : UIUserInterfaceStyleDark;
            if (_glassBG && !CLDTheme.hasNativeGlass)
                _glassBG.effect = [UIBlurEffect effectWithStyle:light ? UIBlurEffectStyleSystemUltraThinMaterialLight : UIBlurEffectStyleSystemUltraThinMaterialDark];
            // 2.1.12 (the reference's look): a faint tint over the live blur, the resting drop a little lighter (darker on light).
            // 2.1.37: Telegram tints its glass with the page's colour; lighter here, so the blur under it shows
            // 2.1.38: the reference's tint — the surface's colour (the page mixed 7 % toward the ink) at 0x2E (18 %)
            _liveTint.backgroundColor = light ? [UIColor colorWithWhite:0.93 alpha:46.0 / 255] : [UIColor colorWithWhite:0.12 alpha:46.0 / 255];
            _selPill.backgroundColor = light ? [UIColor colorWithWhite:0 alpha:20.0 / 255] : [UIColor colorWithWhite:1 alpha:34.0 / 255];
        }
        self.backgroundColor = UIColor.clearColor;
        self.layer.borderWidth = 0;   // the lit rim (CLDBarEdge) is the edge
        UIColor *ink = light ? [UIColor colorWithWhite:0.06 alpha:1] : UIColor.whiteColor;
        iconC = [ink colorWithAlphaComponent:0.86];
        labelC = iconC;
        // 2.1.10 (owner's description): the open tab's icon and title in the accent blue, lying on the drop.
        // 2.1.11 (owner's video): the open tab takes the mod's accent, kept bright enough to read on the glass.
        {
            CGFloat ah = 0, as = 0, ab = 0, aa = 1;
            [CLDTheme.shared.accentBright getHue:&ah saturation:&as brightness:&ab alpha:&aa];
            selIconC = as < 0.08 ? ink : [UIColor colorWithHue:ah saturation:MIN(1, MAX(0.45, as)) brightness:light ? MIN(0.75, MAX(0.45, ab)) : MAX(0.78, ab) alpha:1];
        }
        {   // the lit glyph: the accent taken 40 % towards the ink (the reference), so it reads on the glass
            CGFloat ar = 0, ag = 0, ab2 = 0, aa2 = 1, ir = 0, ig = 0, ib = 0, ia = 1;
            [CLDTheme.shared.accentBright getRed:&ar green:&ag blue:&ab2 alpha:&aa2];
            [ink getRed:&ir green:&ig blue:&ib alpha:&ia];
            selIconC = [UIColor colorWithRed:ar + (ir - ar) * 0.4 green:ag + (ig - ag) * 0.4 blue:ab2 + (ib - ab2) * 0.4 alpha:1];
        }
        _quietC = iconC;
        _litC = selIconC;
        pillC = UIColor.clearColor;
    } else if (design == 2) {   // Nothing UI: ink and paper
        BOOL light = th.nothingLight;
        self.backgroundColor = light ? [UIColor colorWithWhite:0.98 alpha:0.97] : [UIColor colorWithWhite:0.02 alpha:0.94];
        self.layer.borderWidth = 1;
        self.layer.borderColor = th.hairline.CGColor;
        UIColor *ink = th.textPrimary;
        iconC = [ink colorWithAlphaComponent:0.55]; labelC = th.bg; selIconC = th.bg; pillC = ink;
    } else {
        self.layer.borderWidth = 1;
        self.backgroundColor = CLDAdaptiveTone(0.2, 0.92) ?: CLDTone(0.20, 0.17);
        self.layer.borderColor = (CLDAdaptiveTone(0.38, 1) ?: CLDTone(0.16, 0.30)).CGColor;
    }
    NSArray *outline = @[@"house", @"person.2", @"envelope", @"person", @"bag", @"magnifyingglass"];
    NSArray *filled = @[@"house.fill", @"person.2.fill", @"envelope.fill", @"person.fill", @"bag.fill", @"magnifyingglass"];
    NSMutableString *sig = [NSMutableString stringWithFormat:@"%ld|%d|%.3f|%@|d%ld%d%d", (long)sel, gAvatar != nil, CLDAccentHue(), CLDAdaptiveColor(), (long)design, th.nothingLight, _glassLight];
    for (NSUInteger i = 0; i < btns.count && i < _items.count; i++) {
        CLDM3Item *it = _items[i];
        UIView *b = btns[i];
        it.source = b;
        NSString *title = CLDTabTitle(b);
        it.plus = CLDIsPlus(b, title);
        it.userInteractionEnabled = !it.plus;   // TikTok's own "+" lies on top of it (see the bar hook)
        NSInteger role = CLDTabRole(title);
        it.avatar = role == 3 && gAvatar;
        BOOL on = (NSInteger)i == sel && !it.plus;
        // Kept on every tab (a closing one fades it out); TikTok blanks the home title while
        // it refreshes — the last real title stays.
        // 2.1.1: while a re-tap settles, TikTok's momentary title («Обновить» / a spinner state) is not taken.
        if (CACurrentMediaTime() < _freezeUntil && it.label.text.length) title = it.label.text;
        it.label.text = it.plus ? nil : (title.length ? title : it.label.text);
        if (!it.plus) it.pill.backgroundColor = pillC;
        it.label.textColor = design == 1 ? (on ? selIconC : iconC) : labelC;
        // Liquid Glass: every tab keeps a small title under its icon (iOS 26 / the owner's video 1).
        it.label.font = design == 1 ? [UIFont systemFontOfSize:10.5 weight:on ? UIFontWeightSemibold : UIFontWeightMedium]
                                    : [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
        it.label.textAlignment = design == 1 ? NSTextAlignmentCenter : NSTextAlignmentNatural;
        BOOL glyphShadow = design == 1 && !_glassLight;   // dark glass: legible over bright video
        it.label.layer.shadowOpacity = glyphShadow ? 0.35 : 0;
        it.label.layer.shadowRadius = 3;
        it.label.layer.shadowOffset = CGSizeZero;
        it.icon.layer.shadowOpacity = glyphShadow ? 0.3 : 0;
        it.icon.layer.shadowRadius = 3;
        it.icon.layer.shadowOffset = CGSizeZero;
        // 2.1.9: a glyph with its soft shadow is drawn once and kept as a picture (it changes only with the tab).
        CGFloat scr = UIScreen.mainScreen.scale;
        it.label.layer.rasterizationScale = scr; it.label.layer.shouldRasterize = glyphShadow;
        it.icon.layer.rasterizationScale = scr; it.icon.layer.shouldRasterize = glyphShadow && !it.avatar;
        it.accessibilityLabel = title.length ? title : (it.plus ? @"Создать" : nil);
        it.accessibilityTraits = UIAccessibilityTraitButton | (on ? UIAccessibilityTraitSelected : 0);
        if (it.plus) {
            it.icon.image = CLDSymbol(@"plus", 22, UIImageSymbolWeightSemibold);
            // Liquid Glass: «+» is a solid key in the ink of the glyphs (white on dark glass, black on light).
            it.icon.tintColor = design == 1 ? (_glassLight ? UIColor.whiteColor : UIColor.blackColor) : design == 2 ? th.bg : CLDTone(0.60, 0.16);
            it.pill.backgroundColor = design == 1 ? (_glassLight ? [UIColor colorWithWhite:0.08 alpha:0.92] : [UIColor colorWithWhite:1 alpha:0.94])
                                    : design == 2 ? th.textPrimary : CLDTone(0.12, 0.94);
            // 2.1.24: Liquid Glass — the reference's «+»: the key in the glyphs' ink with the accent showing at its two sides
            CALayer *edge = nil;
            for (CALayer *l in it.pill.layer.sublayers) if ([l.name isEqualToString:@"cld.plusEdge"]) edge = l;
            if (design == 1) {
                if (!edge) { edge = [CALayer layer]; edge.name = @"cld.plusEdge"; [it.pill.layer insertSublayer:edge atIndex:0]; }
                CGFloat r = 0, g = 0, bl = 0, a = 1, ik = _glassLight ? 0 : 1;
                [th.accentBright getRed:&r green:&g blue:&bl alpha:&a];
                edge.backgroundColor = [UIColor colorWithRed:r + (ik - r) * 0.4 green:g + (ik - g) * 0.4 blue:bl + (ik - bl) * 0.4 alpha:1].CGColor;
            } else [edge removeFromSuperlayer];
        } else if (it.avatar) {
            it.icon.image = gAvatar;
        } else {
            // 2.1.24: Material 3 and Liquid Glass draw the reference's own tab icons (Material Symbols); Nothing keeps its own
            UIImage *g = design != 2 ? CLDTabGlyph(role, on, 24) : nil;
            it.icon.image = g ?: CLDSymbol(role >= 0 ? (on ? filled : outline)[role] : @"circle", 22, UIImageSymbolWeightRegular);
            it.icon.tintColor = on ? selIconC : iconC;
        }
        // Unread count from TikTok's own button.
        NSArray *ur = objc_getAssociatedObject(b, kUnreadKey);
        BOOL show = [ur.firstObject boolValue];
        NSInteger count = [ur.lastObject integerValue];
        if (count < 0 || count > 100000) count = 0;
        // 2.1.8 (owner: «на новом таббаре пусть вместо точки отображается количество сообщений во входящих»): TikTok
        // gives the Inbox tab only a dot; the number is the sum of the chats' unread messages.
        if (role == 2 && show && count == 0) count = CLDInboxUnreadCount();
        it.badge.hidden = !show;
        it.badge.text = count > 0 ? (count > 99 ? @"99+" : [NSString stringWithFormat:@"%ld", (long)count]) : nil;
        it.badge.backgroundColor = design == 2 ? th.nothingRed : design == 1 ? UIColor.systemRedColor : CLDTheme.shared.accentBright;
        // Nothing UI's signature: a small red dot on the selected tab's ink pill.
        UIView *dot = [it.pill viewWithTag:4242];
        if (design == 2 && !it.plus) {
            if (!dot) { dot = [UIView new]; dot.tag = 4242; dot.userInteractionEnabled = NO; [it.pill addSubview:dot]; }
            dot.backgroundColor = th.nothingRed;
            dot.hidden = NO;
        } else dot.hidden = YES;
        [sig appendFormat:@"|%@%d%d%ld", title, it.plus, show, (long)count];
    }
    _sig = sig;
    if (CLDNeedsAvatar(btns)) CLDLoadAvatar(^{ [self sync:NO]; });
}

// Tab switch, as in the reference video: the old tab's pill shrinks back to an icon (its
// title clipped off and fading), the new tab opens into a pill with its title, the others
// slide over, all in one spring. TikTok switches tabs with UIKit animations off, which
// made the old animation finish instantly: they are switched back on for this one.
- (void)switchFrom:(NSInteger)old {
    NSInteger sel = _selected;
    CLDM3Item *from = old >= 0 && old < (NSInteger)_items.count && !_items[old].plus ? _items[old] : nil;
    CLDM3Item *to = sel >= 0 && sel < (NSInteger)_items.count && !_items[sel].plus ? _items[sel] : nil;
    if (from == to) from = nil;
    if (CLDBarDesign() == 1) {
        // Liquid Glass (2.1.12): the tabs keep their places; the drop slides over to the open tab.
        [self layoutItems];
        [self showSelection];
        if (!_mDragging && !_fromDrop) _mHopping = YES;
        [self kickDrop];
        return;
    }
    to.pill.alpha = 1;
    to.label.alpha = 0;
    _animating = YES;
    BOOL was = UIView.areAnimationsEnabled;
    CLDLog(@"m3 tabbar: switch %ld -> %ld (animations were %d)", (long)old, (long)sel, was);
    [UIView setAnimationsEnabled:YES];
    [CATransaction begin];
    [CATransaction setDisableActions:NO];
    [UIView animateWithDuration:0.42 delay:0 usingSpringWithDamping:0.82 initialSpringVelocity:0
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:^{ [self layoutItems]; }
                     completion:^(__unused BOOL f) { self->_animating = NO; [self setNeedsLayout]; }];
    [UIView animateWithDuration:0.25 delay:0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{ from.pill.alpha = 0; from.label.alpha = 0; } completion:nil];
    [UIView animateWithDuration:0.2 delay:0.06 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{ to.label.alpha = 1; } completion:nil];
    [CATransaction commit];
    [UIView setAnimationsEnabled:was];
}

// The account's avatar in the chosen shape (turning with it), and the unread badge on the icon's corner.
- (void)finishItem:(CLDM3Item *)it {
    if (it.avatar) {
        CAShapeLayer *m = [CAShapeLayer layer];
        NSInteger shape = [CLDSettings.shared integerForKey:@"avatar.shape"];
        BOOL spin = [CLDSettings.shared boolForKey:@"avatar.spin"] && [CLDSettings.shared boolForKey:@"feature.avatarShape"] && shape != 0;
        m.frame = it.icon.bounds;
        m.path = (spin ? [CLDShapes spinPathForShape:shape inRect:it.icon.bounds] : [CLDShapes avatarPathForShape:shape inRect:it.icon.bounds]).CGPath;
        double secs = [[CLDSettings.shared objectForKey:@"avatar.spinSpeed"] doubleValue];
        [CLDShapes spinLayer:m seconds:secs >= 1 && secs <= 30 ? secs : 8 on:spin base:it.icon.layer];   // the tab's avatar turns too (0.46)
        it.icon.layer.mask = m;
        it.icon.contentMode = UIViewContentModeScaleAspectFill;
    } else {
        it.icon.layer.mask = nil;
        it.icon.contentMode = UIViewContentModeScaleAspectFit;
    }
    CGFloat bw = MAX(16, [it.badge sizeThatFits:CGSizeMake(60, 16)].width + 8);
    if (!it.badge.text) bw = 9;
    it.badge.frame = CGRectMake(CGRectGetMaxX(it.icon.frame) - bw / 2.0 - 2, CGRectGetMinY(it.icon.frame) - 4, bw, it.badge.text ? 16 : 9);
    it.badge.layer.cornerRadius = it.badge.bounds.size.height / 2.0;
}

// Liquid Glass (2.1.6, video 1): equal slots, each an icon with its title under it; «+» a key in the middle.
- (void)layoutGlassItems {
    // 2.1.38 (owner: «при переходе между вкладками текст и картинки на таббаре трясутся»): TikTok lays its bar out inside
    // its own tab-switch animation, and our frames went along with it, sliding from where they were. Laid out flat.
    [UIView performWithoutAnimation:^{
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        [self layoutGlassItemsNow];
        [CATransaction commit];
    }];
}
- (void)layoutGlassItemsNow {
    CGRect b = self.bounds;
    self.layer.cornerRadius = b.size.height / 2.0;
    NSInteger plusMode = CLDPlusMode();
    NSUInteger n = 0;
    for (CLDM3Item *it in _items) if (!it.plus || plusMode == 0) n++;
    if (!n) return;
    // 2.1.24 (the reference's glass bar): 4 pt inside the capsule, an icon of 24, 2 pt, the name in 10.5 pt
    CGFloat pad = 4, h = b.size.height, slot = (b.size.width - pad * 2) / n;
    CGFloat iconS = 24, gap = 2, labelH = 13, top = floor((h - (iconS + gap + labelH)) / 2.0);
    CGFloat x = pad;
    for (CLDM3Item *it in _items) {
        it.icon.transform = CGAffineTransformIdentity;   // frames are set on unscaled glyphs (the drop scales them again)
        it.label.transform = CGAffineTransformIdentity;
        BOOL gone = it.plus && plusMode != 0;
        it.hidden = gone;
        if (gone) { it.frame = CGRectMake(x, 0, 0, h); continue; }
        it.frame = CGRectMake(x, 0, slot, h);
        if (it.plus) {
            // 2.1.24: the reference's key — 40 × 30 in ink, radius 11, the accent 4 pt out at each side (48 wide in all)
            CGFloat pw = MIN(slot - 12, 40), ph = MIN(30, h - 18);
            it.pill.frame = CGRectMake((slot - pw) / 2.0, (h - ph) / 2.0, pw, ph);
            it.pill.layer.cornerRadius = 11;
            it.pill.clipsToBounds = NO;
            for (CALayer *l in it.pill.layer.sublayers) if ([l.name isEqualToString:@"cld.plusEdge"]) {
                l.frame = CGRectInset(it.pill.bounds, -4, 0);
                l.cornerRadius = 11;
                l.zPosition = -1;
            }
            it.pill.alpha = 1;
            it.icon.frame = CGRectMake((slot - 20) / 2.0, (h - 20) / 2.0, 20, 20);
            it.label.frame = CGRectZero;
        } else {
            it.pill.alpha = 0;
            CGFloat s = it.avatar ? 26 : iconS;
            it.icon.frame = CGRectMake((slot - s) / 2.0, top - (s - iconS) / 2.0, s, s);
            it.label.frame = CGRectMake(2, top + iconS + gap, slot - 4, labelH);
        }
        [self finishItem:it];
        x += slot;
    }
    [self styleLayout];
    CLDM3Item *plus = [self plusItem];
    UIView *src = plus.source;
    if (src && self.tabBar && objc_getAssociatedObject(src, kGhostKey)) CLDMoveGhost(src, [self plusTargetInBar]);
}

- (void)layoutItems {
    if (CLDBarDesign() == 1) { [self layoutGlassItems]; return; }
    CGRect b = self.bounds;
    self.layer.cornerRadius = b.size.height / 2.0;
    NSUInteger n = _items.count;
    if (!n) return;
    CGFloat pad = b.size.height >= 56 ? 7 : 4, h = b.size.height - pad * 2, plusW = 54, iconS = 26;
    CGFloat selW = 0;
    NSUInteger plain = 0;
    for (NSUInteger i = 0; i < n; i++) {
        CLDM3Item *it = _items[i];
        if (it.plus) continue;
        if ((NSInteger)i == _selected) {
            CGFloat lw = it.label.text.length ? ceil([it.label sizeThatFits:CGSizeMake(200, 30)].width) : 0;
            selW = 18 + iconS + (lw ? 10 + lw : 0) + 22;
        } else plain++;
    }
    BOOL hasPlus = NO;
    NSInteger plusMode = CLDPlusMode();
    for (CLDM3Item *it in _items) hasPlus |= it.plus;
    if (plusMode != 0) hasPlus = NO;   // hidden or moved: the tabs take its room
    CGFloat avail = b.size.width - pad * 2 - (hasPlus ? plusW : 0);
    CGFloat restW = plain ? (avail - selW) / plain : 0;
    if (restW < 40) {   // a long title: shrink the pill so every icon keeps a 40 pt slot
        restW = 40;
        selW = MAX(iconS + 30, avail - restW * plain);
    }
    CGFloat x = pad;
    for (NSUInteger i = 0; i < n; i++) {
        CLDM3Item *it = _items[i];
        BOOL on = (NSInteger)i == _selected && !it.plus;
        CGFloat w = it.plus ? (plusMode == 0 ? plusW : 0) : on ? selW : restW;
        it.hidden = it.plus && plusMode != 0;
        it.frame = CGRectMake(x, pad, w, h);
        CGRect ib = it.bounds;
        if (it.plus) {
            CGFloat ph = MIN(h - 2, 46);
            it.pill.frame = CGRectMake(2, (ib.size.height - ph) / 2.0, ib.size.width - 4, ph);
            it.pill.layer.cornerRadius = 14;
            it.pill.alpha = 1;
            it.icon.frame = CGRectMake((ib.size.width - iconS) / 2.0, (ib.size.height - iconS) / 2.0, iconS, iconS);
        } else {
            it.pill.frame = ib;
            NSInteger dsn = CLDBarDesign();
            it.pill.layer.cornerRadius = dsn == 2 ? MIN(14, ib.size.height / 2.0) : ib.size.height / 2.0;
            UIView *dot = [it.pill viewWithTag:4242];
            if (dot) dot.frame = CGRectMake(ib.size.width - 12, 6, 5, 5), dot.layer.cornerRadius = 2.5;
            CGFloat s = it.avatar ? 30 : iconS;
            CGFloat ix = on ? 18 : (ib.size.width - s) / 2.0;
            it.icon.frame = CGRectMake(ix, (ib.size.height - s) / 2.0, s, s);
            // Full title width on every tab, so a closing tab clips it instead of squeezing it.
            CGFloat lw = ceil([it.label sizeThatFits:CGSizeMake(200, 30)].width);
            if (on) lw = MIN(lw, MAX(0, ib.size.width - (ix + s + 10) - 18));
            it.label.frame = CGRectMake(ix + s + 10, 0, lw, ib.size.height);
        }
        [self finishItem:it];
        x += w;
    }
    [self styleLayout];   // 0.85: the style's looks follow (inside the same animation)
    // TikTok's "+" follows ours (also inside the flow animation, so it moves along).
    CLDM3Item *plus = [self plusItem];
    UIView *src = plus.source;
    if (src && self.tabBar && objc_getAssociatedObject(src, kGhostKey))
        CLDMoveGhost(src, [self plusTargetInBar]);
}

// Where TikTok's «+» goes (TTKTabBar coordinates); CGRectZero = nowhere (hidden, or not on Home).
- (CGRect)plusTargetInBar {
    CLDM3Item *plus = [self plusItem];
    UIView *bar = self.tabBar;
    NSInteger mode = CLDPlusMode();
    gPlusTopRect = CGRectZero;
    if (!plus || !bar) { self.topPlus.hidden = YES; return CGRectZero; }
    if (mode == 0) { self.topPlus.hidden = YES; return [self convertRect:plus.frame toView:bar]; }
    CLDM3Item *sel = _selected >= 0 && _selected < (NSInteger)_items.count ? _items[_selected] : nil;
    BOOL home = sel && CLDTabRole(sel.label.text) == 0;
    if (mode == 1 || !home || !bar.window) { self.topPlus.hidden = YES; return CGRectZero; }
    UIWindow *w = bar.window;
    CGFloat side = 40, top = w.safeAreaInsets.top + 52;
    CGRect wr = CGRectMake(mode == 2 ? 14 : w.bounds.size.width - 14 - side, top, side, side);
    CGRect r = [bar convertRect:wr fromView:nil];
    gPlusTopRect = r;
    if (!self.topPlus) {
        UIControl *c = [UIControl new];
        c.userInteractionEnabled = NO;   // TikTok's own «+» lies on it and takes the touch
        c.layer.cornerRadius = side / 2;
        c.layer.borderWidth = 1;
        UIImageView *iv = [[UIImageView alloc] initWithImage:CLDSymbol(@"plus", 20, UIImageSymbolWeightBold)];
        iv.tag = 7;
        [c addSubview:iv];
        c.layer.shadowColor = UIColor.blackColor.CGColor;
        c.layer.shadowOpacity = 0.3;
        c.layer.shadowRadius = 6;
        c.layer.shadowOffset = CGSizeMake(0, 2);
        self.topPlus = c;
    }
    UIControl *c = self.topPlus;
    if (c.superview != bar) [bar addSubview:c];
    c.hidden = NO;
    c.frame = r;
    c.backgroundColor = CLDTone(0.30, 0.30);
    c.layer.borderColor = CLDTone(0.20, 0.45).CGColor;
    UIView *iv = [c viewWithTag:7];
    iv.tintColor = CLDTone(0.06, 0.95);
    iv.frame = CGRectMake((side - 22) / 2, (side - 22) / 2, 22, 22);
    return r;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (_animating) return;
    [self layoutItems];
    // 2.1.9 (owner: «очень хорошо оптимизируй жидкое стекло»): the bar's shadow from its outline. Without a path Core
    // Animation worked the shadow out from the glass and every glyph again on each frame of the video under it.
    CGRect b = self.bounds;
    if (!CGRectEqualToRect(b, _lastShadowBounds) || fabs(self.layer.cornerRadius - _lastShadowRadius) > 0.01) {
        _lastShadowBounds = b;
        _lastShadowRadius = self.layer.cornerRadius;
        self.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:b cornerRadius:self.layer.cornerRadius].CGPath;
    }
}
@end

#pragma mark - tab bar: TikTok's "💬1 ❤3" bubble over Inbox

// AWETabbarMessageBubbleView points its triangle at TikTok's own Inbox button, which sits
// hidden under the capsule at another x (owner's screenshot 0.13: the bubble hung between
// "+" and Inbox). After TikTok places it, the bubble is moved so the triangle points at
// our Inbox tab; what the screen edge does not allow, the triangle takes inside the bubble.
static __weak CLDM3TabBar *gCapsule;
static BOOL gBarSeeThrough = NO;   // TikTok's own bar is see-through (Friends): content runs under it
static void CLDRelayoutLifted(void);
static BOOL gBubbleMoving;

static UIView *CLDCapsuleInbox(void) {
    CLDM3TabBar *cap = gCapsule;
    if (!cap.window || cap.hidden || cap.alpha < 0.01) return nil;
    for (UIView *it in cap.subviews)
        if ([it isKindOfClass:CLDM3Item.class] && CLDTabRole(CLDTabTitle(((CLDM3Item *)it).source)) == 2) return it;
    return nil;
}

static void CLDBubbleFollowInbox(UIView *bubble) {
    UIView *sup = bubble.superview, *inbox = CLDCapsuleInbox();
    UIView *tri = CLDKV(bubble, @"bubbleSmallTriangleView");
    if (gBubbleMoving || !sup || !inbox || ![tri isKindOfClass:UIView.class] || ![tri isDescendantOfView:bubble]) return;
    CGFloat w = bubble.bounds.size.width;
    if (w < 8) return;
    // In the bubble's own (untransformed) space: its pop-in animation scales it.
    CGPoint t = [tri.superview convertPoint:tri.center toView:bubble];
    CGPoint pos = bubble.layer.position, anc = bubble.layer.anchorPoint;
    CGFloat left = pos.x - anc.x * w;
    CGFloat haveX = left + t.x;
    CGFloat wantX = [inbox convertPoint:CGPointMake(CGRectGetMidX(inbox.bounds), 0) toView:sup].x;
    CGFloat dx = wantX - haveX;
    if (fabs(dx) < 0.5) return;
    CGFloat newLeft = MIN(MAX(left + dx, 8), MAX(8, sup.bounds.size.width - 8 - w));
    CGFloat rest = left + dx - newLeft;
    gBubbleMoving = YES;
    bubble.center = CGPointMake(bubble.center.x + (newLeft - left), bubble.center.y);
    if (fabs(rest) >= 0.5) {
        CGFloat r = MIN(18, w / 2);
        CGPoint c = tri.center;
        c.x = MIN(MAX(c.x + rest, r), tri.superview.bounds.size.width - r);
        tri.center = c;
    }
    gBubbleMoving = NO;
}

static void CLDBubbleFollowSoon(UIView *bubble) {
    @try { CLDBubbleFollowInbox(bubble); } @catch (__unused NSException *e) {}
    __weak UIView *wb = bubble;
    dispatch_async(dispatch_get_main_queue(), ^{ @try { if (wb) CLDBubbleFollowInbox(wb); } @catch (__unused NSException *e) {} });
}

static void CLDScheduleSync(UIView *bar) {
    CLDM3TabBar *cap = objc_getAssociatedObject(bar, kBarKey);
    if (!cap) return;
    static const void *kPending = &kPending;
    if (objc_getAssociatedObject(cap, kPending)) return;
    objc_setAssociatedObject(cap, kPending, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak CLDM3TabBar *w = cap;
    dispatch_async(dispatch_get_main_queue(), ^{
        CLDM3TabBar *c = w;
        if (!c) return;
        objc_setAssociatedObject(c, kPending, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [c sync:YES];
    });
}

static UIView *CLDBarOf(UIView *v) {
    static Class barCls;
    if (!barCls) barCls = NSClassFromString(@"TTKTabBar");
    for (int i = 0; v && i < 6; i++, v = v.superview) if (barCls && [v isKindOfClass:barCls]) return v;
    return nil;
}

// TikTok's newer tab bar (server experiment, owner's dump 0.34) is its own floating glass
// capsule inside TTKTabBar: containers 361×60 with UIVisualEffectViews and a selection pill,
// TikTok's buttons inside them. Our capsule (54 pt since 0.33) left 6 pt of it showing below
// — the "double tab bar". Its look is switched off; the containers stay (TikTok's buttons and
// its "+" ghost live in them), only their fills, borders, shadows and the glass go.
static BOOL CLDHoldsTabButton(UIView *v) {
    for (UIView *s in v.subviews) {
        NSString *n = NSStringFromClass(s.class);
        if ([n containsString:@"TabBarButton"] || [n containsString:@"PlusButton"] || CLDHoldsTabButton(s)) return YES;
    }
    return NO;
}

static void CLDQuietStockCapsule(UIView *bar, UIView *cap) {
    NSMutableArray<UIView *> *level = [bar.subviews mutableCopy];
    for (int d = 0; d < 7 && level.count; d++) {
        NSMutableArray<UIView *> *next = [NSMutableArray array];
        for (UIView *v in level) {
            if (v == cap) continue;
            NSString *n = NSStringFromClass(v.class);
            if ([n containsString:@"TabBarButton"] || [n containsString:@"PlusButton"]) continue;
            // The classic bar's own full-width background stays as it always was.
            if ([n containsString:@"TabBarBackgroundView"] || [n containsString:@"TabBarBlurView"]) continue;
            if ([v isKindOfClass:UIVisualEffectView.class]) {
                UIVisualEffectView *fx = (UIVisualEffectView *)v;
                if (fx.effect) fx.effect = nil;
                fx.backgroundColor = UIColor.clearColor;
                fx.layer.borderWidth = 0;
                fx.layer.shadowOpacity = 0;
                [next addObject:fx.contentView];
                continue;
            }
            if (CLDHoldsTabButton(v)) {
                v.backgroundColor = UIColor.clearColor;
                v.layer.borderWidth = 0;
                v.layer.shadowOpacity = 0;
                [next addObjectsFromArray:v.subviews];
            } else if (!v.hidden && CGRectGetHeight(v.bounds) > 20) {
                v.hidden = YES;   // the selection pill / glass decoration
            }
        }
        level = next;
    }
}

// 2.1.6 (owner: «в профиле подложки под таббаром не было, вместо неё под таббаром должно быть профиль видно»): with
// «Liquid Glass» TikTok's own strip under the bar is not drawn, so the profile (it already runs the full screen height
// under the bar) shows through the glass. The strip is masked by an empty layer instead of being hidden: TikTok's own
// hidden / alpha (read for the Friends feed above) stay its own, and another design gets the strip back as it was.
static const void *kBareKey = &kBareKey;
static void CLDBareBar(UIView *bar, BOOL bare) {
    NSMutableArray<UIView *> *views = [NSMutableArray array];
    for (NSString *k in @[@"backgroundView", @"blurView"]) {
        id v = CLDKV(bar, k);
        if ([v isKindOfClass:UIView.class] && ![views containsObject:v]) [views addObject:v];
    }
    for (UIView *v in bar.subviews) {
        NSString *n = NSStringFromClass(v.class);
        if (([n containsString:@"BackgroundView"] || [n containsString:@"BlurView"] || [n isEqualToString:@"_UIBarBackground"]) && ![views containsObject:v])
            [views addObject:v];
    }
    for (UIView *v in views) {
        CALayer *mine = objc_getAssociatedObject(v, kBareKey);
        if (bare && (!mine || v.layer.mask != mine)) {
            mine = [CALayer layer];
            v.layer.mask = mine;
            objc_setAssociatedObject(v, kBareKey, mine, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        } else if (!bare && mine) {
            if (v.layer.mask == mine) v.layer.mask = nil;
            objc_setAssociatedObject(v, kBareKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
    CALayer *own = objc_getAssociatedObject(bar, kBareKey);
    if (bare) {
        if (!own) objc_setAssociatedObject(bar, kBareKey, bar.backgroundColor ?: (id)NSNull.null, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (bar.backgroundColor && ![bar.backgroundColor isEqual:UIColor.clearColor]) bar.backgroundColor = UIColor.clearColor;
    } else if (own) {
        id saved = (id)own;
        bar.backgroundColor = saved == NSNull.null ? nil : saved;
        objc_setAssociatedObject(bar, kBareKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

BOOL CLDTikTokGlassBarUp(UIView *bar);
static void CLDStepAside(UIView *bar) {
    CLDM3TabBar *cap = objc_getAssociatedObject(bar, kBarKey);
    if (!cap) return;
    [cap removeFromSuperview];
    objc_setAssociatedObject(bar, kBarKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (gCapsule == cap) gCapsule = nil;
    gPlusButton = nil;
    gPlusTopRect = CGRectZero;
    for (UIView *b in CLDTabButtons(bar)) {
        objc_setAssociatedObject(b, kGhostKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        b.alpha = 1;
        b.transform = CGAffineTransformIdentity;
        for (UIView *sv in b.subviews) sv.alpha = 1;
    }
    [bar setNeedsLayout];
    CLDLog(@"m3 tabbar: TikTok's Liquid Glass bar is up — capsule removed");
}

%group M3TabBar
%hook TTKTabBar
// Liquid Glass: TikTok repaints its bar (theme, Friends' see-through) — the colour is kept for another design.
- (void)setBackgroundColor:(UIColor *)c {
    UIView *bar = (UIView *)self;
    if (CLDBarDesign() == 1 && objc_getAssociatedObject(bar, kBarKey) && objc_getAssociatedObject(bar, kBareKey)) {
        if (c && ![c isEqual:UIColor.clearColor]) objc_setAssociatedObject(bar, kBareKey, c, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        %orig(UIColor.clearColor);
        return;
    }
    %orig;
}
// «+» up top (tabbar.plus 2 / 3) sits outside the bar's bounds: touches there are the bar's too.
- (BOOL)pointInside:(CGPoint)p withEvent:(UIEvent *)e {
    BOOL inside = %orig;
    if (inside) return YES;
    return !CGRectIsEmpty(gPlusTopRect) && CGRectContainsPoint(gPlusTopRect, p);
}
- (void)layoutSubviews {
    %orig;
    @try {
        UIView *bar = (UIView *)self;
        // 0.102: with the «Liquid Glass» design TikTok's own glass bar is switched on (CLDTikTokGlass.x) — our capsule
        // steps aside and TikTok's buttons are given back while it is up.
        if (CLDTikTokGlassBarUp(bar)) { CLDStepAside(bar); return; }
        CLDM3TabBar *cap = objc_getAssociatedObject(bar, kBarKey);
        if (!cap) {
            cap = [[CLDM3TabBar alloc] initWithFrame:CGRectZero];
            cap.tabBar = bar;
            objc_setAssociatedObject(bar, kBarKey, cap, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            CLDLog(@"m3 tabbar: capsule added (%lu tabs)", (unsigned long)CLDTabButtons(bar).count);
        }
        if (bar.window) gCapsule = cap;
        if (cap.superview != bar) [bar addSubview:cap];
        [bar bringSubviewToFront:cap];
        UIView *lens = [cap lensView];   // the glass drop stays over the capsule
        if (lens.superview == bar) [bar insertSubview:lens aboveSubview:cap];
        UIView *sep = CLDKV(bar, @"separatorLine");
        if ([sep isKindOfClass:UIView.class]) sep.hidden = YES;
        CGRect bb = bar.bounds;
        // Home-indicator phones: the capsule floats 5 pt below the bar's top, clear of the
        // indicator. Home-button phones (SE: a 49 pt bar, no inset) had it cut off at the
        // screen's bottom edge: there it fits inside the bar, slimmer.
        BOOL indicator = bar.safeAreaInsets.bottom > 0;
        // Capsule height trimmed 60 → 54 (owner, 0.33: "a bit shorter"); pad/icon/pill below
        // scale off capH, so the proportions hold and nothing clips.
        CGFloat capH = indicator ? 54 : MIN(54, bb.size.height - 6);
        // 2.1.24 (owner: «LG таббар как у эталона 1:1»): Liquid Glass floats as the reference's — 58 tall, 18 pt from the edges
        BOOL glassBar = CLDBarDesign() == 1;
        if (glassBar) capH = indicator ? 58 : MIN(58, bb.size.height - 6);
        // «Друзья» (owner 0.42, photo 6): there TikTok makes its bar see-through and lays the
        // video's caption down into the bar's lower part — a full capsule covered it. With the
        // bar's own background gone the capsule is slimmer and hugs the top edge.
        BOOL seeThrough = NO;
        for (UIView *v in bar.subviews) {
            if (![NSStringFromClass(v.class) containsString:@"BackgroundView"]) continue;
            seeThrough = v.hidden || v.alpha < 0.1;
            break;
        }
        // The Friends feed (and with «Liquid Glass» the home feed too, full-screen since 0.105) is lifted above the capsule.
        // 2.1.31 (owner: «в «Друзьях» описание и видео иногда съезжают под таббар»): the feed was measured before the bar
        // knew it was see-through, and nothing measured it again. A change here lays the visible feeds out anew.
        if (gBarSeeThrough != seeThrough) { gBarSeeThrough = seeThrough; CLDRelayoutLifted(); }
        CGFloat capSide = glassBar ? 18 : 12;
        cap.frame = CGRectMake(capSide, indicator ? (glassBar ? 3 : 5) : (bb.size.height - capH) / 2.0, bb.size.width - capSide * 2, capH);
        CLDQuietStockCapsule(bar, cap);
        CLDBareBar(bar, CLDBarDesign() == 1);
        [cap sync:NO];
        // TikTok's buttons keep working, unseen. The tabs are driven from our items; "+"
        // only opens the camera on a real touch, so TikTok's own "+" is moved exactly over
        // ours, kept hit-testable (alpha 1) with its drawing switched off, and takes it.
        CLDM3Item *plus = [cap plusItem];
        for (UIView *b in CLDTabButtons(bar)) {
            if (plus && b == plus.source) {
                objc_setAssociatedObject(b, kGhostKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                b.alpha = 1;
                b.backgroundColor = UIColor.clearColor;
                for (UIView *sv in b.subviews) sv.alpha = 0;
                b.transform = CGAffineTransformIdentity;
                CLDMoveGhost(b, [cap plusTargetInBar]);   // in the capsule, hidden, or up top (0.70 / 0.73)
                gPlusButton = CGRectIsEmpty(gPlusTopRect) ? nil : b;
                if (cap.topPlus.superview == bar && !cap.topPlus.hidden) [bar bringSubviewToFront:cap.topPlus];
                [bar bringSubviewToFront:b];
            } else {
                b.alpha = 0;
            }
        }
    } @catch (__unused NSException *e) {}
}
%end

// TikTok redraws its "+" (theme, light progress, activity icon) from its own layout.
// 0.84 (owner: «при переносе «+» из таббара он не нажимается»): up top the button is far outside the
// views the tab bar sits in, and hit-testing stops at the first ancestor that does not contain the
// point. The window itself hands such a touch to the button (only when nothing is presented on top).
// 2.1.1 (owner: «кнопка поиска иногда не нажимается», «нельзя подписаться (иногда)»): the rect stayed armed on
// screens pushed over Home (a profile, search) where the bar is off-screen or hidden, and it won over real
// buttons there. Now the «+» takes the touch only while it is really on screen (it and every ancestor
// visible, inside the window) and only where nothing tappable of TikTok's own would get it.
static BOOL CLDViewOnScreen(UIView *v, UIWindow *w) {
    for (UIView *x = v; x; x = x.superview) {
        if (x.hidden || x.alpha < 0.01) return NO;
        if (x == (UIView *)w) return CGRectIntersectsRect([v convertRect:v.bounds toView:nil], w.bounds);
    }
    return NO;
}
static BOOL CLDHitIsControl(UIView *v, UIView *plus) {
    int n = 0;
    for (UIView *x = v; x && n < 5; x = x.superview, n++) {
        if (x == plus) return NO;
        if ([x isKindOfClass:UIControl.class] && x.userInteractionEnabled) return YES;
        if ([x isKindOfClass:UIScrollView.class] || [x isKindOfClass:UIWindow.class]) return NO;
    }
    return NO;
}
%hook UIWindow
- (UIView *)hitTest:(CGPoint)p withEvent:(UIEvent *)e {
    UIView *b = gPlusButton;
    if (b && b.window == (UIWindow *)self && !CGRectIsEmpty(gPlusTopRect) && b.superview) {
        CGRect r = [b.superview convertRect:gPlusTopRect toView:nil];
        UIViewController *root = ((UIWindow *)self).rootViewController;
        if (CGRectContainsPoint(r, p) && !root.presentedViewController && CLDViewOnScreen(b.superview, (UIWindow *)self)) {
            UIView *o = %orig;
            return CLDHitIsControl(o, b) ? o : b;
        }
    }
    return %orig;
}
%end

// 2.1.5 (owner: «когда из профиля выкладываешь историю, тебя перекидывает во «Входящие», а новый таббар всё ещё в
// профиле»): TikTok switches the tab itself (setSelectedIndex / setSelectedViewController), without a tap and without
// a layout of the bar. Any such switch now re-reads the selection on the next run-loop turn — animated, as a tap would.
// TikTok's own tab controller overrides the switch (TTKTabBarController -setSelectedIndex: & co., never reaching
// UITabBarController's): each of its own entry points re-syncs the bar too. Arguments are passed through untouched.
static void CLDResyncSoon(id tbc) {
    UIView *bar = [tbc respondsToSelector:@selector(tabBar)] ? [tbc tabBar] : nil;
    if (bar) CLDScheduleSync(bar);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        @try { [gCapsule sync:YES]; } @catch (__unused NSException *e) {}
    });
}
%hook TTKTabBarController
- (void)setSelectedIndex:(NSUInteger)index { %orig; CLDResyncSoon(self); }
- (void)setSelectedButtonType:(NSInteger)type { %orig; CLDResyncSoon(self); }
- (void)updateSelectedButtonType:(NSInteger)type { %orig; CLDResyncSoon(self); }
- (void)updateTabStatusWithSelectedTab:(void *)tab allowsRepeatSelect:(BOOL)repeat { %orig; CLDResyncSoon(self); }
%end

%hook AWETabBarPlusButton
- (void)layoutSubviews {
    %orig;
    if (objc_getAssociatedObject(self, kGhostKey)) for (UIView *sv in ((UIView *)self).subviews) sv.alpha = 0;
}
%end

%hook TTKTabBarButton
- (void)layoutSubviews {
    %orig;
    if (objc_getAssociatedObject(self, kGhostKey)) for (UIView *sv in ((UIView *)self).subviews) sv.alpha = 0;
}
- (void)setShowsUnreadDot:(BOOL)show withCount:(NSInteger)count {
    %orig;
    objc_setAssociatedObject(self, kUnreadKey, @[@(show), @(count)], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CLDScheduleSync(CLDBarOf((UIView *)self));
}
- (void)setShowsUnreadDot:(BOOL)show withCount:(NSInteger)count maxShowCount:(NSInteger)max {
    %orig;
    objc_setAssociatedObject(self, kUnreadKey, @[@(show), @(count)], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CLDScheduleSync(CLDBarOf((UIView *)self));
}
- (void)setStatus:(NSInteger)status {
    %orig;
    CLDScheduleSync(CLDBarOf((UIView *)self));
}
%end

%hook AWETabbarMessageBubbleView
- (void)didMoveToSuperview {
    %orig;
    CLDBubbleFollowSoon((UIView *)self);
}
- (void)setFrame:(CGRect)f {
    %orig;
    if (!gBubbleMoving) CLDBubbleFollowSoon((UIView *)self);
}
- (void)setCenter:(CGPoint)c {
    %orig;
    if (!gBubbleMoving) CLDBubbleFollowSoon((UIView *)self);
}
- (void)layoutSubviews {
    %orig;
    CLDBubbleFollowSoon((UIView *)self);
}
%end

%hook UITabBarController
- (void)setSelectedViewController:(UIViewController *)vc {
    %orig;
    @try { CLDScheduleSync(self.tabBar); } @catch (__unused NSException *e) {}
}
- (void)setSelectedIndex:(NSUInteger)i {
    %orig;
    @try { CLDScheduleSync(self.tabBar); } @catch (__unused NSException *e) {}
}
%end
%end

#pragma mark - profile counters plate

static const void *kPlateKey = &kPlateKey;

static NSSet<NSString *> *CLDCounterWords(void) {
    static NSSet *set;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        set = [NSSet setWithArray:@[@"подписки", @"подписчиков", @"подписчика", @"подписчик", @"лайки", @"лайк", @"лайков", @"лайка",
                                   @"following", @"followers", @"follower", @"likes", @"like"]];
    });
    return set;
}

static void CLDFindCounters(UIView *v, CGFloat maxY, int depth, NSMutableArray<UIView *> *out) {
    if (depth < 0 || v.hidden || v.alpha < 0.01) return;
    if ([v isKindOfClass:UILabel.class]) {
        NSString *t = [((UILabel *)v).text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].lowercaseString;
        if (t && [CLDCounterWords() containsObject:t] && CGRectGetMinY([v convertRect:v.bounds toView:nil]) < maxY) [out addObject:v];
        return;
    }
    for (UIView *s in v.subviews) CLDFindCounters(s, maxY, depth - 1, out);
}

static UIView *CLDCommonAncestor(NSArray<UIView *> *views) {
    for (UIView *a = views.firstObject.superview; a; a = a.superview) {
        BOOL all = YES;
        for (UIView *v in views) if (![v isDescendantOfView:a]) { all = NO; break; }
        if (all) return a;
    }
    return nil;
}

static const void *kPlateShrunkKey = &kPlateShrunkKey;
static void CLDProfilePlate(UIViewController *vc) {
    if (!vc.isViewLoaded || !vc.view.window) return;
    UIView *plate = objc_getAssociatedObject(vc, kPlateKey);
    // 0.93: counters this plate shrank last time are measured at their natural size again (no feedback loop).
    NSHashTable *shrunk = objc_getAssociatedObject(vc, kPlateShrunkKey);
    for (UIView *b in shrunk.allObjects) b.transform = CGAffineTransformIdentity;
    [shrunk removeAllObjects];
    // Live since 0.55 (owner: «больше функций сразу после включения»): hooks always in, the
    // switch is read here — off hides the plate on the next layout, on draws it.
    // 2.1.13 (owner: «новый вид профиля как у эталон»): its look has no plate under the counters; they stand on the page.
    if (!gProfile || YES) { plate.hidden = YES; return; }
    NSMutableArray<UIView *> *labels = [NSMutableArray array];
    CLDFindCounters(vc.view, UIScreen.mainScreen.bounds.size.height * 0.6, 30, labels);
    // Only the counters row: a caption inside a button ("Подписки ▾" on another user's
    // profile) is not a counter, and the plate grew over the buttons. Then the topmost
    // row the remaining captions share.
    [labels filterUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(UIView *l, __unused id b) {
        for (UIView *v = l.superview; v && v != vc.view; v = v.superview) if ([v isKindOfClass:UIControl.class]) return NO;
        return YES;
    }]];
    if (labels.count > 3) {
        UIView *top = nil;
        for (UIView *l in labels)
            if (!top || CGRectGetMinY([l convertRect:l.bounds toView:nil]) < CGRectGetMinY([top convertRect:top.bounds toView:nil])) top = l;
        CGFloat y = CGRectGetMidY([top convertRect:top.bounds toView:nil]);
        [labels filterUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(UIView *l, __unused id b) {
            return fabs(CGRectGetMidY([l convertRect:l.bounds toView:nil]) - y) <= 6;
        }]];
    }
    if (labels.count < 3) { plate.hidden = YES; return; }
    UIView *host = CLDCommonAncestor(labels);
    if (!host) { plate.hidden = YES; return; }
    // The three captions plus their numbers: the real number label right above each caption
    // when found (the old estimate made the plate too tall, up into the badges), else a
    // tight guess.
    CGRect u = CGRectNull;
    for (UIView *l in labels) {
        CGRect f = [l convertRect:l.bounds toView:host];
        CGRect num = CGRectNull;
        for (UIView *scope = l.superview; scope && scope != host.superview && CGRectIsNull(num); scope = scope.superview) {
            for (UIView *v in scope.subviews) {
                if (v == l || v.hidden || ![v isKindOfClass:UILabel.class]) continue;
                NSString *t = ((UILabel *)v).text;
                if ([t rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet].location == NSNotFound) continue;
                CGRect g = [v convertRect:v.bounds toView:host];
                if (CGRectGetMaxY(g) <= CGRectGetMinY(f) + 2 && CGRectGetMinY(f) - CGRectGetMaxY(g) < f.size.height * 1.5
                    && CGRectGetMaxX(g) > CGRectGetMinX(f) && CGRectGetMinX(g) < CGRectGetMaxX(f)) num = CGRectUnion(num, g);
            }
            if (scope == host) break;
        }
        u = CGRectUnion(u, CGRectIsNull(num) ? CGRectMake(f.origin.x, f.origin.y - f.size.height * 1.2, f.size.width, f.size.height * 2.2)
                                             : CGRectUnion(f, num));
    }
    if (CGRectIsNull(u) || u.size.width < 60) { plate.hidden = YES; return; }
    BOOL fresh = !plate;
    if (!plate) {
        plate = [UIView new];
        plate.userInteractionEnabled = NO;
        plate.layer.cornerCurve = kCACornerCurveContinuous;
        objc_setAssociatedObject(vc, kPlateKey, plate, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    // Just below the lowest branch holding a counter (index 0 could be under the
    // header's own opaque background).
    NSUInteger below = host.subviews.count;
    for (UIView *l in labels) {
        UIView *branch = l;
        while (branch.superview && branch.superview != host) branch = branch.superview;
        NSUInteger i = [host.subviews indexOfObject:branch];
        if (i != NSNotFound) below = MIN(below, i);
    }
    if (plate.superview != host || [host.subviews indexOfObject:plate] > below) {
        [plate removeFromSuperview];
        [host insertSubview:plate atIndex:MIN(below, host.subviews.count)];
    }
    CGRect f = CGRectInset(u, -14, -8);   // 2.1.12 (owner: «раздвинь чуток»): the numbers get room inside the card
    // 0.84 (owner's photo 8: with a huge likes count the plate's right end was cut square): the numbers
    // ran past the row TikTok gives them, the plate followed and was clipped there. It now stays
    // inside every clipping view above it, so both rounded ends are always seen.
    CGRect room = CGRectInfinite;
    for (UIView *a = host; a && a != vc.view.superview; a = a.superview) {
        if (!(a.clipsToBounds || a.layer.masksToBounds)) continue;
        CGRect clip = CGRectInset([a convertRect:a.bounds toView:host], 2, 0);
        room = CGRectIntersection(room, clip);
    }
    // 0.101 (owner's photo + dump: «подложку в профиле закрывает аватарка — сделай статистику компактнее»): the new
    // profile puts the avatar (TTKProfileAvatarContainerView, not a sibling of the counters) on the right, level with
    // them; TikTok's counters row runs under it. The room ends just before the avatar, so the row is scaled down to
    // fit beside it (the same scaling as for a too-long likes count below).
    BOOL besideAvatar = NO;
    {
        UIView *av = nil;
        NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:vc.view];
        for (int n = 0; q.count && n < 600 && !av; n++) {
            UIView *v = q.firstObject; [q removeObjectAtIndex:0];
            if (v.hidden || v.alpha < 0.05) continue;
            NSString *cn = NSStringFromClass(v.class);
            if ([cn containsString:@"ProfileAvatarContainerView"] || [cn containsString:@"ProfileAvatarSectionView"]) { av = v; break; }
            [q addObjectsFromArray:v.subviews];
        }
        if (av) {
            CGRect ar = [av convertRect:av.bounds toView:host];
            BOOL level = CGRectGetMinY(ar) < CGRectGetMaxY(f) && CGRectGetMaxY(ar) > CGRectGetMinY(f);
            if (level && CGRectGetMinX(ar) > CGRectGetMidX(f) && CGRectGetMinX(ar) - 8 < CGRectGetMaxX(f)) {
                CGFloat left = CGRectIsInfinite(room) ? CGRectGetMinX(f) : MAX(CGRectGetMinX(room), CGRectGetMinX(f));
                CGRect side = CGRectMake(left, -10000, CGRectGetMinX(ar) - 8 - left, 20000);
                room = CGRectIsInfinite(room) ? side : CGRectIntersection(room, side);
                besideAvatar = YES;
            }
        }
    }
    // 0.93 (owner: «если у человека слишком много лайков, подложка обрезается — не вмещается»): when the
    // counters are wider than the room they have, the whole row is scaled down (to 70% at most) about its middle,
    // so every number AND both rounded ends of the plate fit; otherwise the plate stays inside the room as before.
    if (!CGRectIsNull(room) && !CGRectIsInfinite(room) && f.size.width > room.size.width && room.size.width > 60) {
        CGFloat k = MAX(0.7, room.size.width / f.size.width);
        // Beside the avatar the row shrinks toward its own left edge (stays in line with the name); otherwise about
        // the middle of the room.
        CGFloat cx = besideAvatar ? CGRectGetMinX(f) : CGRectGetMidX(room);
        if (!shrunk) { shrunk = [NSHashTable weakObjectsHashTable]; objc_setAssociatedObject(vc, kPlateShrunkKey, shrunk, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        NSMutableSet *branches = [NSMutableSet set];
        for (UIView *l in labels) {
            UIView *br = l;
            while (br.superview && br.superview != host) br = br.superview;
            // Only a branch that is the counters themselves (not a block that also holds the name / buttons).
            if (br.superview == host && br.frame.size.height <= u.size.height * 2.5) [branches addObject:br];
        }
        for (UIView *br in branches) {
            CGFloat bx = br.center.x;
            br.transform = CGAffineTransformScale(CGAffineTransformMakeTranslation((cx + (bx - cx) * k) - bx, 0), k, k);
            [shrunk addObject:br];
        }
        CGFloat w = f.size.width * k, h = f.size.height * (0.5 + k / 2);
        f = CGRectMake(besideAvatar ? cx : cx - w / 2, CGRectGetMidY(f) - h / 2, w, h);
        static int logged;
        if (logged++ < 2) CLDLog(@"m3 profile: counters too wide, row scaled to %.2f", k);
    }
    if (!CGRectIsNull(room) && !CGRectIsInfinite(room)) {
        CGRect cut = CGRectIntersection(f, room);
        if (!CGRectIsNull(cut) && cut.size.width > 60) f = CGRectMake(cut.origin.x, f.origin.y, cut.size.width, f.size.height);
    }
    // Never under the avatar beside the counters (the new profile layout puts it on the right).
    for (UIView *s in host.subviews) {
        if (s == plate || s.hidden || s.alpha < 0.05) continue;
        NSString *n = NSStringFromClass(s.class);
        if (![n containsString:@"Avatar"]) continue;
        CGRect ar = [s convertRect:s.bounds toView:host];
        if (CGRectIntersectsRect(ar, f) && CGRectGetMinX(ar) > CGRectGetMidX(f)) f.size.width = MAX(60, CGRectGetMinX(ar) - 6 - f.origin.x);
    }
    plate.frame = f;
    plate.layer.cornerRadius = MIN(16, f.size.height / 2.0);   // 2.1.12: a Material 3 card, not a pill
    plate.backgroundColor = [CLDTheme.shared.accentBright colorWithAlphaComponent:0.12];
    plate.hidden = NO;
    if (fresh) CLDLog(@"m3 profile: plate in %@ %@", NSStringFromClass(host.class), NSStringFromCGRect(f));
}

%group M3Profile
%hook TTKProfileHomeViewController
- (void)viewDidLayoutSubviews {
    %orig;
    @try { CLDProfilePlate((UIViewController *)self); } @catch (__unused NSException *e) {}
}
%end
%hook TTKProfileOtherViewController
- (void)viewDidLayoutSubviews {
    %orig;
    @try { CLDProfilePlate((UIViewController *)self); } @catch (__unused NSException *e) {}
}
%end
%end

#pragma mark - profile banner: up to the top edge

// TikTok's profile banner (TTKProfileBackgroundView, see feature.profileBanner) is laid out
// below the status bar, and a white strip filled the space above it. While the profile is
// at the top: the banner is scaled up from its bottom edge (aspect kept, sides go off
// screen) until it reaches the top, and opaque full-width strips above it are hidden.
static const void *kBannerStripsKey = &kBannerStripsKey;

static void CLDBannerToTop(UIView *banner) {
    UIWindow *win = banner.window;
    CGFloat w = banner.bounds.size.width, h = banner.bounds.size.height;
    if (!win || banner.hidden || h < 60 || w < win.bounds.size.width * 0.8) return;
    // 0.91 (owner's photo: the profile «сползает» — avatar, buttons and the top bar went up under the status
    // bar, the right edge cut off): when TikTok's background view also carries header content (text, buttons)
    // or is taller than a banner, scaling it moved the whole header. Only a pure banner is stretched;
    // otherwise any earlier transform is undone.
    BOOL pure = h <= win.bounds.size.height * 0.42;
    if (pure) {
        NSMutableArray<UIView *> *q = [NSMutableArray arrayWithArray:banner.subviews];
        for (int n = 0; q.count && n < 300 && pure; n++) {
            UIView *v = q.firstObject; [q removeObjectAtIndex:0];
            if (v.hidden || v.alpha < 0.05) continue;
            if (([v isKindOfClass:UILabel.class] && ((UILabel *)v).text.length) || [v isKindOfClass:UIButton.class]) pure = NO;
            [q addObjectsFromArray:v.subviews];
        }
    }
    if (!pure) {
        if (!CGAffineTransformIsIdentity(banner.transform)) {
            banner.transform = CGAffineTransformIdentity;
            CLDLog(@"banner: not a pure banner (%@, h=%.0f) — left as TikTok laid it out", NSStringFromClass(banner.class), h);
        }
        return;
    }
    // Untransformed frame (center + bounds ignore the transform).
    CGRect f = [banner.superview convertRect:CGRectMake(banner.center.x - w / 2, banner.center.y - h / 2, w, h) toView:nil];
    CGFloat gap = CGRectGetMinY(f);
    if (gap <= 0.5 || gap > 100) return;   // scrolled (the last transform stays) or not a top banner
    CGFloat sc = (h + gap) / h;
    banner.transform = CGAffineTransformConcat(CGAffineTransformMakeScale(sc, sc), CGAffineTransformMakeTranslation(0, -gap / 2));

    NSHashTable *hid = objc_getAssociatedObject(banner, kBannerStripsKey);
    if (!hid) { hid = [NSHashTable weakObjectsHashTable]; objc_setAssociatedObject(banner, kBannerStripsKey, hid, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    UIView *root = win.rootViewController.view ?: win;
    NSMutableArray<UIView *> *level = [NSMutableArray arrayWithObject:root];
    NSUInteger seen = 0;
    for (int d = 0; d < 14 && level.count && seen < 1500; d++) {
        NSMutableArray *next = [NSMutableArray array];
        for (UIView *v in level) {
            seen++;
            if (v.hidden || v == banner || [v isDescendantOfView:banner]) continue;
            CGRect r = [v convertRect:v.bounds toView:nil];
            CGFloat a = 0;
            [v.backgroundColor getWhite:NULL alpha:&a];
            if (![banner isDescendantOfView:v] && CGRectGetMinY(r) <= 1 && CGRectGetMaxY(r) <= gap + 2 && r.size.height >= 10
                && r.size.width >= win.bounds.size.width * 0.9 && a >= 0.9 && v.alpha > 0.01 && ![hid containsObject:v]) {
                v.alpha = 0;
                [hid addObject:v];
                CLDLog(@"banner: hid %@ %@ over the banner", NSStringFromClass(v.class), NSStringFromCGRect(r));
            }
            if (CGRectGetMinY(r) <= gap) [next addObjectsFromArray:v.subviews];
        }
        level = next;
    }
}

// The banner image sits behind a full-size frosted overlay (UIVisualEffectView, white in the
// owner's profile dump) that covered it. When a banner picture is actually loaded, that
// overlay is dimmed so the banner shows; its alpha is remembered, so an empty profile (no
// banner → nothing to reveal) and "circle"/off restore it.
static const void *kBannerOverlayKey = &kBannerOverlayKey;
// 2.1.31 (owner, two photos: «к баннеру должен быть плавный градиент, цвета как фон профиля, учитывая акцент; такое есть
// и в оригинальном TikTok, но ты переход вырезал»): the banner's lower part melts into the profile's own background —
// the colour of the first opaque view behind it (the accent-tinted one with «Цвет акцента на все фоны»), never plain
// black or white — over 55 % of its height, eased (0 → 0.55 → 1).
static const void *kBannerFadeKey = &kBannerFadeKey;
static UIColor *CLDProfileGround(UIView *banner) {
    for (UIView *v = banner.superview; v; v = v.superview) {
        CGFloat a = 0;
        UIColor *c = v.backgroundColor;
        if (c && [c getRed:NULL green:NULL blue:NULL alpha:&a] && a > 0.9) return c;
        if ([v isKindOfClass:UIWindow.class]) break;
    }
    return UIColor.systemBackgroundColor;
}
static void CLDBannerFade(UIView *banner, UIImageView *pic) {
    CAGradientLayer *g = objc_getAssociatedObject(banner, kBannerFadeKey);
    if (!pic) { [g removeFromSuperlayer]; objc_setAssociatedObject(banner, kBannerFadeKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); return; }
    if (!g) {
        g = [CAGradientLayer layer];
        g.name = @"cld.bannerFade";
        g.locations = @[@0, @0.55, @1];
        objc_setAssociatedObject(banner, kBannerFadeKey, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    UIColor *ground = [CLDProfileGround(banner) resolvedColorWithTraitCollection:banner.traitCollection];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    g.colors = @[(id)[ground colorWithAlphaComponent:0].CGColor, (id)[ground colorWithAlphaComponent:0.62].CGColor, (id)ground.CGColor];
    CGRect b = pic.frame;
    g.frame = CGRectMake(b.origin.x, CGRectGetMaxY(b) - b.size.height * 0.55, b.size.width, b.size.height * 0.55 + 1);
    if (g.superlayer != banner.layer) [banner.layer addSublayer:g];
    else if (banner.layer.sublayers.lastObject != g) { [g removeFromSuperlayer]; [banner.layer addSublayer:g]; }
    [CATransaction commit];
}
static void CLDBannerRevealImage(UIView *banner) {
    UIImageView *pic = nil;
    UIView *overlay = nil;
    for (UIView *v in banner.subviews) {
        if ([v isKindOfClass:UIImageView.class] && ((UIImageView *)v).image && v.bounds.size.width >= banner.bounds.size.width * 0.8)
            pic = (UIImageView *)v;
        if ([v isKindOfClass:UIVisualEffectView.class] && v.bounds.size.width >= banner.bounds.size.width * 0.8 && !v.hidden)
            overlay = v;
    }
    // iOS 26+ fades the top of every scroll view under the status bar into the system
    // background (UIKit.ScrollEdgeEffectView, 393x99 in the owner's profile dump): over a
    // banner that is the white band at the top. Off for the profile's scroll views when a
    // banner picture is shown.
    if (pic) {
        UIView *sv = banner.superview;
        for (int up = 0; sv && up < 8; up++, sv = sv.superview) {
            if (![sv isKindOfClass:UIScrollView.class] || ![sv respondsToSelector:NSSelectorFromString(@"topEdgeEffect")]) continue;
            @try {
                id fx = [sv valueForKey:@"topEdgeEffect"];
                if ([fx respondsToSelector:@selector(setHidden:)]) [fx setValue:@YES forKey:@"hidden"];
            } @catch (__unused NSException *e) {}
        }
    }
    CLDBannerFade(banner, pic);
    if (!overlay) return;
    NSNumber *saved = objc_getAssociatedObject(overlay, kBannerOverlayKey);
    if (pic) {
        if (!saved) objc_setAssociatedObject(overlay, kBannerOverlayKey, @(overlay.alpha), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (overlay.alpha > 0.25) overlay.alpha = 0.2;   // show the banner through the frosted overlay
    } else if (saved) {
        overlay.alpha = saved.floatValue;
        objc_setAssociatedObject(overlay, kBannerOverlayKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

// A video banner plays only after a tap on it. The decision (BackgroundBizData.autoPlay) is
// made inside Swift and the banner's video is not reachable from ObjC, so the mod taps it
// itself, once, when the profile shows: the banner's own tap recognizer fires. If that tap
// tries to open a full-screen picture / preview instead (a photo banner), the presentation
// is dropped and that profile is not auto-tapped again.
static const void *kBannerTappedKey = &kBannerTappedKey;
static CFAbsoluteTime gBannerAutoTapAt;
static NSString *gBannerAutoTapUID;
static NSString * const kNoAutoTapKey = @"banner.noAutoTap";   // [uid] whose banner tap opens a screen

static NSString *CLDBannerOwnerUID(UIView *banner) {
    for (UIResponder *r = banner.nextResponder; r; r = r.nextResponder) {
        if (![r isKindOfClass:UIViewController.class]) continue;
        id user = CLDKV(r, @"user");
        id uid = CLDKV(user, @"userID");
        if ([uid isKindOfClass:NSString.class] && [(NSString *)uid length]) return uid;
    }
    return nil;
}

__attribute__((unused)) static void CLDBannerAutoPlay(UIView *banner) {
    if (!banner.window || objc_getAssociatedObject(banner, kBannerTappedKey)) return;
    BOOL pic = NO;
    for (UIView *v in banner.subviews)
        if ([v isKindOfClass:UIImageView.class] && ((UIImageView *)v).image && v.bounds.size.width >= banner.bounds.size.width * 0.8) pic = YES;
    if (!pic) return;   // no banner (yet)
    objc_setAssociatedObject(banner, kBannerTappedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSString *uid = CLDBannerOwnerUID(banner);
    NSArray *skip = [CLDSettings.shared objectForKey:kNoAutoTapKey];
    if (uid && [skip isKindOfClass:NSArray.class] && [skip containsObject:uid]) return;
    NSMutableArray<UIGestureRecognizer *> *taps = [NSMutableArray array];
    NSMutableArray<UIView *> *views = [NSMutableArray arrayWithObject:banner];
    [views addObjectsFromArray:banner.subviews];
    for (UIView *v in views)
        for (UIGestureRecognizer *g in v.gestureRecognizers)
            if ([g isKindOfClass:UITapGestureRecognizer.class] && ((UITapGestureRecognizer *)g).numberOfTapsRequired == 1 && g.enabled)
                [taps addObject:g];
    if (!taps.count) { CLDLog(@"banner: no tap on the banner to start its video"); return; }
    gBannerAutoTapAt = CFAbsoluteTimeGetCurrent();
    gBannerAutoTapUID = uid;
    for (UIGestureRecognizer *g in taps) {
        // The recognizer's own targets get the "recognized" call, as after a real tap.
        @try { [g setValue:@(UIGestureRecognizerStateRecognized) forKey:@"state"]; } @catch (__unused NSException *e) {}
    }
    CLDLog(@"banner: auto-tap sent (%lu recognizers)", (unsigned long)taps.count);
}

%group ProfileBanner
%hook _TtC25TikTokProfilePlatformImpl24TTKProfileBackgroundView
- (void)layoutSubviews {
    %orig;
    UIView *b = (UIView *)self;
    dispatch_async(dispatch_get_main_queue(), ^{
        @try { CLDBannerRevealImage(b); CLDBannerToTop(b); } @catch (__unused NSException *e) {}
    });
    // 2.1.7 (owner: «видео-баннеры не должны нажиматься при заходе на профиль»): no auto-tap any more. The tap
    // started TikTok's own banner player as if the user had pressed the banner; the muted preview of
    // CLDProfileBannerPlay.x plays inside the banner instead.
}
%end

// Right after our auto-tap: a full-screen banner picture / preview is not wanted.
%hook UIViewController
- (void)presentViewController:(UIViewController *)vc animated:(BOOL)animated completion:(id)completion {
    if (CFAbsoluteTimeGetCurrent() - gBannerAutoTapAt < 1.5) {
        NSString *n = NSStringFromClass(vc.class);
        if ([n containsString:@"Background"] || [n containsString:@"Preview"] || [n containsString:@"Photo"] ||
            [n containsString:@"Browser"] || [n containsString:@"Viewer"]) {
            gBannerAutoTapAt = 0;
            CLDLog(@"banner: auto-tap would open %@ — dropped, this profile is not tapped again", n);
            if (gBannerAutoTapUID) {
                NSMutableArray *skip = [[CLDSettings.shared objectForKey:kNoAutoTapKey] isKindOfClass:NSArray.class]
                    ? [[CLDSettings.shared objectForKey:kNoAutoTapKey] mutableCopy] : [NSMutableArray array];
                if (![skip containsObject:gBannerAutoTapUID]) [skip addObject:gBannerAutoTapUID];
                while (skip.count > 500) [skip removeObjectAtIndex:0];
                [CLDSettings.shared setObject:skip forKey:kNoAutoTapKey];
            }
            return;
        }
    }
    %orig;
}
%end
%end

static NSHashTable<UIView *> *gLifted;   // the feeds' interaction layers seen (weak)
static void CLDRelayoutLifted(void) {
    dispatch_async(dispatch_get_main_queue(), ^{ for (UIView *v in gLifted.allObjects) if (v.window) [v setNeedsLayout]; });
}

// «Друзья» (owner 0.46, dump): TikTok makes its bar see-through there and puts the video's
// caption and right-hand buttons down to the screen's bottom (stack 723…850 under a bar at 769).
// The capsule covered them; the interaction layer is lifted just above the capsule instead.
%group M3Lift
%hook TTKFeedInteractionMainView
- (void)layoutSubviews {
    %orig;
    @try {
        UIView *main = (UIView *)self;
        CLDM3TabBar *cap = gCapsule;
        CGFloat lift = 0;
        // Only for a video that stands still on screen (0.50, owner: while scrolling the feed the
        // likes / caption vanished — a cell half off screen gave a huge «overlap» and the whole
        // interface was lifted away). Measured in the cell's own coordinates, at most 120 pt.
        if (!gLifted) gLifted = [NSHashTable weakObjectsHashTable];
        [gLifted addObject:main];
        CGRect onScreen = [main convertRect:main.bounds toView:nil];
        BOOL settled = main.window && fabs(onScreen.origin.y - main.transform.ty) < 2 && onScreen.size.height > 300;
        // 2.1.31: a video still sliding in is looked at again once it has stopped (TikTok may not lay it out again)
        static const void *kLiftRetryKey = &kLiftRetryKey;
        NSInteger tries = [objc_getAssociatedObject(main, kLiftRetryKey) integerValue];
        if (!settled && main.window && tries < 4) {
            objc_setAssociatedObject(main, kLiftRetryKey, @(tries + 1), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            __weak UIView *wm = main;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [wm setNeedsLayout]; });
        } else if (settled) objc_setAssociatedObject(main, kLiftRetryKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (settled && gBarSeeThrough && cap.window == main.window && !cap.hidden && cap.superview && !cap.superview.hidden && cap.superview.alpha > 0.05) {
            CGFloat capTop = [cap convertPoint:CGPointZero toView:main].y + main.transform.ty;
            CGFloat bottom = 0;
            for (UIView *v in main.subviews) {
                if (v.hidden || v.alpha < 0.05 || v.frame.size.height >= main.bounds.size.height * 0.9) continue;
                bottom = MAX(bottom, CGRectGetMaxY(v.frame));
            }
            if (bottom > capTop - 6) lift = MIN(120, bottom - (capTop - 6));
        }
        CGAffineTransform t = lift > 0 ? CGAffineTransformMakeTranslation(0, -lift) : CGAffineTransformIdentity;
        if (!CGAffineTransformEqualToTransform(main.transform, t)) main.transform = t;
    } @catch (__unused NSException *e) {}
}
%end
%end

// iOS 26 softens every scroll view's bottom edge under a tab bar (ScrollEdgeEffectView): with the
// capsule floating over the content that left a grey band and a line across the screen (owner
// 0.47, profile and inbox). Off for scroll views while the capsule is on.
%group M3Edge
%hook UIScrollView
- (void)didMoveToWindow {
    %orig;
    @try {
        SEL bottom = NSSelectorFromString(@"bottomEdgeEffect");
        if (!((UIView *)self).window || ![self respondsToSelector:bottom]) return;
        id fx = ((id (*)(id, SEL))objc_msgSend)(self, bottom);
        if ([fx respondsToSelector:@selector(setHidden:)]) [fx setValue:@YES forKey:@"hidden"];
    } @catch (__unused NSException *e) {}
}
%end
%end


BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;   // 2.1.1 version gate: a revoked version installs nothing
    id banner = [CLDSettings.shared objectForKey:@"feature.profileBanner"];
    if (!banner || [banner boolValue]) %init(ProfileBanner);   // never set = on (defaults may not be registered yet)
    gTabBar = [CLDSettings.shared boolForKey:@"feature.m3TabBar"];
    gProfile = [CLDSettings.shared boolForKey:@"feature.m3Profile"];
    // Crash guard, so a crash loop can't lock the user out of the menu.
    // 0.69 (owner: «у людей вырубается «новый таббар», приходится заново врубать»): the old guard
    // switched the SETTING off whenever a launch was not 10 s old when it ended — swiping TikTok away
    // or iOS ending it in the background counted as a crash. Now a launch counts as fine once the app
    // was active for 3 s or went to the background on its own; only after TWO launches in a row that
    // never got there, the tab bar sits out ONE launch — the setting itself is never touched.
    NSInteger fails = [CLDSettings.shared integerForKey:@"m3.tabbarFails"];
    if (gTabBar && [CLDSettings.shared boolForKey:@"m3.tabbarLaunching"]) fails++;
    else fails = 0;
    if (gTabBar && fails >= 2) {
        CLDLog(@"m3 tabbar: %ld launches did not get through — skipped this launch only", (long)fails);
        gTabBar = NO;
        fails = 0;
    }
    [CLDSettings.shared setInteger:fails forKey:@"m3.tabbarFails"];
    [CLDSettings.shared setBool:gTabBar forKey:@"m3.tabbarLaunching"];
    if (gTabBar) {
        __block BOOL cleared = NO;
        void (^gotThrough)(void) = ^{
            if (cleared) return;
            cleared = YES;
            [CLDSettings.shared setBool:NO forKey:@"m3.tabbarLaunching"];
            [CLDSettings.shared setInteger:0 forKey:@"m3.tabbarFails"];
        };
        NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
        [nc addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3 * NSEC_PER_SEC)), dispatch_get_main_queue(), gotThrough);
        }];
        [nc addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) {
            gotThrough();
        }];
        // 2.1.1 (owner: «надолго вышел и вернулся — таббар на «Входящих», а TikTok в рекомендациях»): after a long
        // background TikTok puts its root back on Home itself (no tap, none of the paths that re-sync us). Back in
        // the app the bar is read again from TikTok's real selection — once at once, once after TikTok's restore.
        void (^resync)(NSNotification *) = ^(__unused NSNotification *n) {
            for (NSNumber *d in @[@0.15, @0.9, @2.0]) {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(d.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    @try { [gCapsule sync:NO]; } @catch (__unused NSException *e) {}
                });
            }
        };
        [nc addObserverForName:UIApplicationWillEnterForegroundNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:resync];
        [nc addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:resync];
        %init(M3TabBar);
        %init(M3Lift);
        %init(M3Edge);
        [NSNotificationCenter.defaultCenter addObserverForName:CLDAdaptiveDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(__unused NSNotification *n) {
            CLDM3TabBar *cap = gCapsule;
            if (!cap) return;
            // 0.86: a flow from the colour on screen now (BeginFromCurrentState), not a 0.5 s step
            // restarted from the old colour every sample.
            [UIView animateWithDuration:CLDAdaptiveFlowDuration delay:0
                                options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseOut
                             animations:^{ [cap sync:NO]; } completion:nil];
        }];
    }
    %init(M3Profile);
    [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) {
        gProfile = [CLDSettings.shared boolForKey:@"feature.m3Profile"];
        // 0.85: a new design system shows on the bar at once (no relaunch).
        CLDM3TabBar *cap = gCapsule;
        if (cap) [UIView animateWithDuration:0.35 animations:^{ [cap sync:NO]; [cap setNeedsLayout]; [cap layoutIfNeeded]; }];
    }];
}
