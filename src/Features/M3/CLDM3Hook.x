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
#import "CLDFront.h"
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <CoreImage/CoreImage.h>
#import <AVFoundation/AVFoundation.h>
#import "CLDSafeKV.h"
#import "CLDSettings.h"
#import "CLDLoc.h"
#import "CLDTheme.h"
#import "CLDShapes.h"
#import "CLDRegistry.h"
#import "CLDLogger.h"
#import "CLDFontHook.h"
#import "CLDM3Motion.h"

static BOOL gTabBar = NO, gProfile = NO;
UIColor *CLDAdaptiveColor(void);
UIColor *CLDRoleColor(NSString *role, BOOL dark);   // CLDAccentTint.x: the interface colour picked for a role (19.12)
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
BOOL CLDInboxLeftOut(id chat);   // CLDHideUI.x: a chat the mod leaves out of the inbox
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
            if (n > 0 && n < 100000 && !muted && !CLDInboxLeftOut(c)) sum += n;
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
            if (objc_getAssociatedObject(v, kGhostKey) || CLDClassHas(v.class, @"Plus")) continue;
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
    return CLDClassHas(btn.class, @"Plus") || (!title.length && CLDKV(btn, @"type") && [CLDKV(btn, @"type") integerValue] == 2);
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
#import "CLDMetalGlass.h"
// 2.1.24: an SVG path (the commands Material Symbols use: M L H V C S Q T Z, either case) traced into a template picture.
static UIImage *CLDSVGImage(const char *d, CGFloat size) {
    static NSCache<NSString *, UIImage *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = CLDCacheOf(40); });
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
static const NSInteger kTabMusicRole = 100;
// 25.12 (server, 2.1.198: «main thread blocked 18.3 s», sync: → fill: → -setImage: → CoreUI → a lock of Core Image): the bar is
// read anew many times a minute and gave every icon and title again each time, the same ones too. Only what differs is given.
static void CLDShowGlyph(UIImageView *v, UIImage *img) { if (v.image != img) v.image = img; }
static void CLDShowWords(UILabel *l, NSString *s) { if (l.text != s && ![l.text isEqualToString:s]) l.text = s; }
static UIImage *CLDTabGlyph(NSInteger role, BOOL on, CGFloat size) {
    if (role == kTabMusicRole) return CLDSVGImage(on ? kTabMusicOn : kTabMusicOff, size);
    const char *on4[4] = { kTabHomeOn, kTabFriendsOn, kTabInboxOn, kTabProfileOn };
    const char *off4[4] = { kTabHomeOff, kTabFriendsOff, kTabInboxOff, kTabProfileOff };
    if (role < 0 || role > 3) return nil;
    return CLDSVGImage(on ? on4[role] : off4[role], size);
}

static NSInteger CLDTabRole(NSString *t) {
    NSString *s = t.lowercaseString;
    NSArray *keys = @[@[@"глав", @"home", @"голов", @"галоў"], @[@"друз", @"friend", @"подпис", @"follow", @"друж", @"сябр"], @[@"вход", @"inbox", @"вхід", @"уваход"],
                      @[@"проф", @"profile", @"я"], @[@"магаз", @"shop"], @[@"интерес", @"explore", @"обзор"]];
    for (NSUInteger i = 0; i < keys.count; i++)
        for (NSString *k in keys[i])
            if ([s isEqualToString:k] || ([k length] > 1 && [s hasPrefix:k])) return (NSInteger)i;
    return -1;
}

// 24.12 (Saved 337252: «на иконках таббара почему-то кружки иногда», «Головна» and the inbox as empty rings): a tab was
// known by its Russian or English title alone. In another language, or while TikTok blanks the title to refresh, there was
// no name to go by and the icon was a ring. TikTok keeps the tabs in one order, so the place tells the rest.
static const void *kTabRoleKey = &kTabRoleKey;
static NSInteger CLDRoleOfScreen(UIViewController *vc);
static UIView *CLDBarOf(UIView *v);
static NSInteger CLDTabRoleOf(UIView *btn) {
    if (!btn) return -1;
    NSString *title = CLDTabTitle(btn);
    NSInteger role = CLDTabRole(title);
    if (role >= 0) { objc_setAssociatedObject(btn, kTabRoleKey, @(role), OBJC_ASSOCIATION_RETAIN_NONATOMIC); return role; }
    NSNumber *was = objc_getAssociatedObject(btn, kTabRoleKey);
    if (was) return was.integerValue;
    if (CLDIsPlus(btn, title)) return -1;
    NSMutableArray<UIView *> *tabs = [NSMutableArray array];
    for (UIView *b in CLDTabButtons(CLDBarOf(btn))) if (!CLDIsPlus(b, CLDTabTitle(b))) [tabs addObject:b];
    NSUInteger at = [tabs indexOfObjectIdenticalTo:btn], n = tabs.count;
    if (at == NSNotFound || n < 3) return -1;
    if (at == 0) return 0;
    if (at == n - 1) return 3;
    if (at == n - 2) return 2;
    NSInteger seen = CLDRoleOfScreen(CLDKV(btn, @"viewController"));
    return seen == 4 ? 4 : 1;
}
NSInteger CLDTabRoleOfButton(UIView *btn) { return CLDTabRoleOf(btn); }   // CLDReadAll.x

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
static NSString *gAvatarURL;   // 2.1.69 (owner: «переключаешься на другой акк — в таббаре аватарка старого»): whose it is
static NSString *CLDMyAvatarAddress(void) {
    id user = [CLDRegistry.shared currentUserModel];
    NSArray *urls = CLDKV(CLDKV(user, @"avatarThumb"), @"originURLList");
    NSString *u = [urls isKindOfClass:NSArray.class] ? urls.firstObject : nil;
    return [u isKindOfClass:NSString.class] ? u : nil;
}
// The picture in the bar belongs to the account signed in now (another account, or a new photo: fetched again).
// 2.1.82 (owner: «на таббаре иногда пропадает аватарка»): TikTok's picture addresses carry a signature that expires and
// changes by itself, so the same photo looked new and the bar's picture was dropped — and stayed empty. The photo is known
// by its address without the query now, and the old picture stays in the bar until the new one is here.
static BOOL gAvatarStale;
static NSString *gAvatarUID;   // 2.1.91: whose account the picture is (the address alone could still be the old one's)
static NSString *CLDAvatarKey(NSString *u) {
    NSURL *url = u ? [NSURL URLWithString:u] : nil;
    return url.path.length ? url.path : u;
}
static void CLDForgetStaleAvatar(void) {
    if (!gAvatar) return;
    NSString *u = CLDMyAvatarAddress();
    if (u && ![CLDAvatarKey(u) isEqualToString:CLDAvatarKey(gAvatarURL) ?: @""]) gAvatarStale = YES;
    NSString *uid = CLDRegistry.shared.currentUID;
    // 2.1.148 (предложка 323468, 324915/324916: «после смены аккаунта в таббаре остаётся аватарка предыдущего»): another
    // account's face is never kept while the new one loads (that waiting is for the same account's changed address only):
    // the bar shows the plain glyph at once and the new picture comes in.
    if (uid.length && gAvatarUID.length && ![uid isEqualToString:gAvatarUID]) {
        CLDLog(@"tab avatar: the account changed, dropping the old picture");
        gAvatar = nil; gAvatarURL = nil; gAvatarUID = nil;
        gAvatarStale = YES;
    }
}
static void CLDLoadAvatar(void (^done)(void)) {
    static BOOL loading;
    CLDForgetStaleAvatar();
    if ((gAvatar && !gAvatarStale) || loading) return;
    NSString *u = CLDMyAvatarAddress(), *uid = CLDRegistry.shared.currentUID;
    if (!u) return;
    loading = YES;
    [[NSURLSession.sharedSession dataTaskWithURL:[NSURL URLWithString:u] completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        UIImage *img = d ? [UIImage imageWithData:d] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            loading = NO;
            if (img) { gAvatar = img; gAvatarURL = u; gAvatarUID = uid; gAvatarStale = NO; if (done) done(); }
        });
    }] resume];
}

// 15.12: the menu's home header shows the account's picture too
UIImage *CLDMyAvatarNow(void (^ready)(UIImage *img)) {
    CLDForgetStaleAvatar();
    if (gAvatar && !gAvatarStale) return gAvatar;
    CLDLoadAvatar(^{ if (ready) ready(gAvatar); });
    return gAvatar;
}

static BOOL CLDNeedsAvatar(NSArray<UIView *> *btns) {
    CLDForgetStaleAvatar();
    if (gAvatar && !gAvatarStale) return NO;
    for (UIView *b in btns) if (CLDTabRoleOf(b) == 3) return YES;
    return NO;
}

#pragma mark - tab bar: our capsule

@interface CLDM3Item : UIControl
@property (nonatomic, strong) UIView *pill;
@property (nonatomic, strong) UIImageView *icon;
@property (nonatomic, strong) UILabel *label;
@property (nonatomic, strong) UILabel *badge;
@property (nonatomic, weak) UIView *source;    // TikTok's button
@property (nonatomic) BOOL plus, avatar, music;   // 2.1.74: «Друзья» replaced by the music button
@property (nonatomic, strong) CAShapeLayer *ring;  // 2.1.95: the profile tab's avatar ring (selected)
// 23.12, the Material 3 bar (NavBar.Tab): how far open the tab is (0…1, a little over while the spring settles) and where it goes
@property (nonatomic) CGFloat open, goal;
@property (nonatomic) CFTimeInterval rideAt;               // Core Animation is taking it over since then (0: it stands): the views already are at the end
@property (nonatomic) CGFloat rideFrom;
@property (nonatomic, strong) UIImage *flatOff, *flatOn;   // its icon, outlined and filled
@property (nonatomic) UIEdgeInsets reach;                  // where it is touched beyond its sides (negative: outwards)
@end
@implementation CLDM3Item
- (BOOL)pointInside:(CGPoint)p withEvent:(__unused UIEvent *)e { return CGRectContainsPoint(UIEdgeInsetsInsetRect(self.bounds, self.reach), p); }
@end

@interface CLDM3TabBar : UIView <UIGestureRecognizerDelegate, UITabBarDelegate>
@property (nonatomic, weak) UIView *tabBar;
@property (nonatomic, strong) UIControl *topPlus;   // «+» moved to the top of the home screen (drawing only)
- (void)placeUnderNow;                              // the strip under the bar, should TikTok's page end above it
- (void)sync:(BOOL)animated;
- (CLDM3Item *)plusItem;
- (CGRect)plusTargetInBar;
- (void)placeNativeIn:(UIView *)bar;   // 16.12: the system's own glass bar (iOS 26)
- (UIView *)lensView;   // 2.1.15: the glass drop (in the tab bar, over the capsule)
- (CGRect)inboxRectIn:(UIView *)v;   // 23.12: where the Inbox tab is drawn, in any of the bars (empty: nowhere)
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
// 22.12 (owner's video Recording_2026-12-22-143926: «сделай мне такой же md3 таббар, он в мд3 дизайне по умолчанию, старый можно
// вернуть отдельным переключателем, когда врублен этот таббар, не пропадает подложка под ним»): the reference's Material 3
// navigation bar. It takes the screen's whole width down to the screen's foot on a ground of its own (the strip stays under it
// on every tab), each tab an icon in a 56 × 32 indicator with its title under it, «+» a filled key in the middle.
// «tabbar.m3Capsule» brings the floating capsule back.
BOOL CLDM3FlatBar(void) {   // also CLDAmbient.x
    return CLDBarDesign() == 0 && ![CLDSettings.shared boolForKey:@"tabbar.m3Capsule"];
}
// 23.12 (owner: «она слишком жирная в высоту»): the reference's bar is 50 in all; ours stood on TikTok's 49 + 34. The row stays
// 49, under it 15 are left (the home indicator starts 13 above the screen's edge): 64, Google's short navigation bar.
static const CGFloat kFlatRow = 49, kFlatTall = 64;
static const CGFloat kWideBar = 440;   // 24.12: how wide a floating capsule gets on an iPad
static BOOL CLDFlatIsPad(void) { return UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad; }
// a phone with a home indicator, told by its screen: at the first layout no window says it yet
static BOOL CLDFlatIsTall(void) {
    static BOOL tall;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        CGSize s = UIScreen.mainScreen.bounds.size;
        tall = !CLDFlatIsPad() && MAX(s.width, s.height) > 2 * MIN(s.width, s.height);
    });
    return tall;
}
// 16.12 (owner: «ликвид глас таббар должен быть сделан нативным 26+ айос стеклом, то есть его айос рисует, прямо переходы и
// это все, каплю»): with Liquid Glass on iOS 26+ the bar is a real UITabBar. TikTok 48 is built with the iOS 27.1 SDK and
// does not ask for the old design (UIDesignRequiresCompatibility = NO), so iOS draws that bar in its own glass: the
// platter, the drop that can be held and dragged, the morph between tabs. The capsule stays as the bar's brain (tabs,
// «+», badges, the avatar, the music tab) and stops drawing. «tabbar.nativeGlass» = NO gives the mod's own glass back.
static BOOL gNativeBroken;   // 18.12: iOS drew no glass in the system's bar this run — the mod's glass is back
// 22.12 (owner: «при включении Liquid Glass нижняя панель просто полностью исчезает», «нативный Liquid Glass как в Telegram
// iOS»). The cause: with this path the capsule stopped drawing (no glass of its own, its tabs hidden once the system bar was
// in a window with items) and everything on screen hung on a standalone UITabBar that iOS draws its floating platter for
// only under its own tab controller. The 3 s look (CLDNativeCheck) counted any view named …Glass…/…Platter… or any
// UIVisualEffectView inside the bar as «glass», whether or not anything showed, so it could pass over an empty bar, and it
// looked once: after that nothing brought the capsule back. Telegram iOS does not use a UITabBar either: its tab bar is its
// own view on UIGlassEffect with its own lens (TabBarComponent, GlassBackgroundView). So now the capsule always draws its
// own tabs and lens, and on iOS 26+ its glass IS the system's (CLDSystemGlass); the standalone bar stays only behind
// «tabbar.systemBar».
static BOOL CLDSystemGlass(void) {
    if (CLDBarDesign() != 1) return NO;
    static int has = -1;
    if (has < 0) has = [NSProcessInfo.processInfo isOperatingSystemAtLeastVersion:(NSOperatingSystemVersion){26, 0, 0}]
                       && NSClassFromString(@"UIGlassEffect") ? 1 : 0;
    if (!has) return NO;
    id v = [CLDSettings.shared objectForKey:@"tabbar.nativeGlass"];
    return !v || [v boolValue];
}
static BOOL CLDNativeGlass(void) {
    if (CLDBarDesign() != 1) return NO;
    if (![CLDSettings.shared boolForKey:@"tabbar.systemBar"]) return NO;
    static int ios26 = -1;
    if (ios26 < 0) ios26 = [NSProcessInfo.processInfo isOperatingSystemAtLeastVersion:(NSOperatingSystemVersion){26, 0, 0}] ? 1 : 0;
    if (!ios26 || gNativeBroken) return NO;
    id v = [CLDSettings.shared objectForKey:@"tabbar.nativeGlass"];
    return !v || [v boolValue];
}

#pragma mark - 2.1.131: the drop's physics (Telegram-iOS LiquidLensFlex / LiquidLensMotionPlan, written anew)

typedef struct { CGFloat from, to, carried; double start, dur, decay; BOOL on; } CLDLensSeg;
typedef struct { CGFloat pos, vel, acc; double t; BOOL hasPos, hasVel, hasAcc; } CLDLensMotion;
typedef struct { CGFloat sx, sy, dx; } CLDLensFlex;

static CGFloat CLDLerp(CGFloat t, CGFloat a, CGFloat b) { return (1 - t) * a + t * b; }
// the progress of a cubic bezier timing curve at a fraction of its time, as Core Animation solves it
static CGFloat CLDBezier(double x1, double y1, double x2, double y2, double f) {
    if (f <= 0) return 0;
    if (f >= 1) return 1;
    double s = f;
    for (int i = 0; i < 8; i++) {
        double u = 1 - s, x = 3 * u * u * s * x1 + 3 * u * s * s * x2 + s * s * s - f;
        if (fabs(x) < 1e-7) break;
        double d = 3 * u * u * x1 + 6 * u * s * (x2 - x1) + 3 * s * s * (1 - x2);
        if (fabs(d) < 1e-6) break;
        s -= x / d;
    }
    s = MIN(1, MAX(0, s));
    double u = 1 - s;
    return (CGFloat)(3 * u * u * s * y1 + 3 * u * s * s * y2 + s * s * s);
}
static CGFloat CLDLensCurve(double f) { return CLDBezier(0.380, 0.700, 0.125, 1.000, f); }
// a move that starts while the drop moves keeps that speed: the difference to the curve's own fades like a critically
// damped spring that is gone exactly at the end of the move
static CLDLensSeg CLDLensSegMake(CGFloat from, CGFloat to, double start, double dur, CGFloat v0) {
    CLDLensSeg g = { from, to, 0, start, MAX(0, dur), 0, YES };
    if (g.dur > 0) {
        double fr = 1e-4, slope = (CLDLensCurve(fr) - CLDLensCurve(0)) / fr / g.dur;
        g.carried = v0 - (to - from) * (CGFloat)slope;
        g.decay = 7.0 / g.dur;
    }
    return g;
}
static double CLDLensCarried(const CLDLensSeg *g, double e) {
    if (g->carried == 0 || g->dur <= 0) return 0;
    double D = g->dur, w = g->decay, ev = D * exp(-w * D), es = exp(-w * D) * (1 - w * D);
    double a = (3 * ev - es * D) / (D * D), b = (es - 2 * ev / D) / (D * D);
    return e * exp(-w * e) - (a * e * e + b * e * e * e);
}
static CGFloat CLDLensSegAt(const CLDLensSeg *g, double t) {
    if (!g->on || g->dur <= 0 || t >= g->start + g->dur) return g->to;
    if (t <= g->start) return g->from;
    double e = t - g->start;
    return g->from + (g->to - g->from) * CLDLensCurve(e / g->dur) + g->carried * (CGFloat)CLDLensCarried(g, e);
}
static CGFloat CLDLensSegVel(const CLDLensSeg *g, double t) {
    if (!g->on || g->dur <= 0 || t < g->start || t >= g->start + g->dur) return 0;
    double st = MIN(1e-4, g->dur * 0.25), lo = MAX(g->start, t - st), hi = MIN(g->start + g->dur, t + st);
    return hi > lo ? (CLDLensSegAt(g, hi) - CLDLensSegAt(g, lo)) / (CGFloat)(hi - lo) : 0;
}
// speed and the directionless speeding up, an exponential average of 0.3 per 1/120 s (UIKit's velocity integrator)
static void CLDLensMotionAdd(CLDLensMotion *m, CGFloat x, double t) {
    if (!m->hasPos) { m->pos = x; m->t = t; m->hasPos = YES; return; }
    double dt = t - m->t;
    if (dt <= 0) return;
    CGFloat w = 1 - (CGFloat)pow(0.7, dt * 120);
    CGFloat fp = CLDLerp(w, m->pos, x), sv = (fp - m->pos) / (CGFloat)dt;
    CGFloat v = m->hasVel ? CLDLerp(w, m->vel, sv) : sv;
    CGFloat sa = (fabs(v) - fabs(m->vel)) / (CGFloat)dt;
    CGFloat a = m->hasAcc ? CLDLerp(w, m->acc, sa) : sa;
    m->pos = fp; m->t = t; m->vel = v; m->acc = a; m->hasVel = m->hasAcc = YES;
}
typedef struct { CGFloat pts, minS, maxS, norm, resp, damp, tResp, tDamp; } CLDLensSpec;
static CLDLensSpec CLDLensSpecFor(CGSize sz) {
    CGFloat f = (MIN(sz.width, sz.height) - 37) / (70 - 37);
    if (!isfinite(f) || f < 0) f = 0;
    f = MIN(f, 1);
    return (CLDLensSpec){ CLDLerp(f, 10, 100), CLDLerp(f, 0.9, 0.75), CLDLerp(f, 1.1, 1.15), CLDLerp(f, 2000, 2500),
                          CLDLerp(f, 0.444, 0.5), CLDLerp(f, 0.56, 1.0), CLDLerp(f, 0.444, 0.5), CLDLerp(f, 0.56, 0.9) };
}
static void CLDLensRange(CLDLensSpec s, CGFloat d, CGFloat *lo, CGFloat *hi) {
    if (d <= 0) { *lo = *hi = 1; return; }
    *lo = MAX(s.minS, (d - s.pts) / d); *hi = MIN((d + s.pts) / d, s.maxS);
}
static CGFloat CLDSoftClamp(CGFloat v, CGFloat lo, CGFloat hi) {
    CGFloat reach = (hi - lo) / 3;
    if (reach <= 0) return MIN(MAX(v, lo), hi);
    if (v < lo) return lo + reach * (CGFloat)tanh(0.55 * (v - lo) / reach);
    if (v > hi) return hi + reach * (CGFloat)tanh(0.55 * (v - hi) / reach);
    return v;
}
// speeding up along the bar stretches the drop along it and squashes it across; the leading edge stays with the drop
static CLDLensFlex CLDLensFlexTarget(CGSize sz, CGFloat vel, CGFloat acc) {
    CLDLensFlex r = { 1, 1, 0 };
    CLDLensSpec s = CLDLensSpecFor(sz);
    CGFloat xlo, xhi, ylo, yhi;
    CLDLensRange(s, sz.width, &xlo, &xhi);
    CLDLensRange(s, sz.height, &ylo, &yhi);
    CGFloat n = acc / s.norm;
    if (n != 0 && !isnan(n)) {
        CGFloat st = CLDSoftClamp(CLDLerp(n, 1, xhi), xlo, xhi);
        r.sx += st - 1;
        r.dx += (1 - st) * 0.5 * sz.width * (vel > 0 ? 1 : vel < 0 ? -1 : 0);
        r.sy += CLDSoftClamp(CLDLerp(n, 1, ylo), ylo, yhi) - 1;
    }
    return r;
}
static void CLDSpringStep(CGFloat *v, CGFloat *vel, CGFloat target, CGFloat k, CGFloat c, CGFloat dt) {
    CGFloat force = -k * (*v - target) - c * *vel;
    *vel += force * dt;
    *v += *vel * dt;
}
static void CLDLensFlexStep(CLDLensFlex *f, CLDLensFlex *fv, CLDLensFlex target, CGSize sz, BOOL tracking, double dt) {
    CLDLensSpec s = CLDLensSpecFor(sz);
    CGFloat resp = tracking ? s.tResp : s.resp, damp = tracking ? s.tDamp : s.damp;
    CGFloat k = (CGFloat)pow(2 * M_PI / resp, 2), c = (CGFloat)(4 * M_PI * damp / resp);
    double left = MAX(0, MIN(dt, 0.1));
    while (left > 0) {
        double st = MIN(left, 1.0 / 480);
        left -= st;
        CLDSpringStep(&f->sx, &fv->sx, target.sx, k, c, (CGFloat)st);
        CLDSpringStep(&f->sy, &fv->sy, target.sy, k, c, (CGFloat)st);
        CLDSpringStep(&f->dx, &fv->dx, target.dx, k, c, (CGFloat)st);
    }
}
static BOOL CLDLensFlexSettled(CLDLensFlex f, CLDLensFlex v) {
    return fabs(f.sx - 1) < 0.0005 && fabs(f.sy - 1) < 0.0005 && fabs(f.dx) < 0.01 && fabs(v.sx) < 0.005 && fabs(v.sy) < 0.005;
}
// a rect under the flex: scaled about its middle, then the drift (in the scaled layer's own points)
static CGRect CLDLensFlexRect(CGRect r, CLDLensFlex f) {
    if (f.sx == 1 && f.sy == 1 && f.dx == 0) return r;
    CGFloat w = r.size.width * f.sx, h = r.size.height * f.sy;
    return CGRectMake(CGRectGetMidX(r) + f.dx * f.sx - w / 2, CGRectGetMidY(r) - h / 2, w, h);
}

#pragma mark - Liquid Glass: the drop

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

                // 2.1.13 (owner: «материал стекла как у эталон, 1 в 1»): its live glass blurs only lightly (≈3 dp), the
                // colours as they are; the edge band bends what is under it (CLDBarRefraction).
                // 2.1.37: under Apple's glass (iOS 26+) the blur is a frosted one, as Telegram's glass bar
                // 2.1.39: the reference's blur exactly: a radius of 1.45 × 2.2 = 3.2 dp, which the GPU takes as a deviation of
                // 0.577 × 3.2 + 0.5 ≈ 2.3 pt (Android's radius-to-sigma), captured at half resolution (a small blur at a
                // quarter of it came out blocky)
                [blur setValue:@2.3 forKey:@"inputRadius"];
                [blur setValue:@YES forKey:@"inputNormalizeEdges"];
                if (blur) {
                    // 2.1.44: one pass (the saturation filter at 1.0 changed nothing and cost a pass), the backdrop taken
                    // at a quarter of the screen's resolution, as the system's own materials do
                    self.layer.filters = @[blur];
                    @try { [self.layer setValue:@0.25 forKey:@"scale"]; } @catch (__unused NSException *e) {}
                    _live = YES;
                }
            } @catch (__unused NSException *e) { _live = NO; }
        }
    }
    return self;
}
@end

// The bar's own bevel (2.1.13): an 11 pt band along the rim where the page behind the bar is bent, the reference's bar shader
// (Telegram's liquid glass: bevel min(11, a fifth of the bar), index 1.5, intensity 0.75) worked out on a mesh the render
// server warps the page's live mirror along (see CLDBubbleMesh). Without the mesh the band is the page drawn 1.08× larger.
// 2.1.39: the band lies UNDER the bar's live blur, as in the reference (what is under the glass is blurred and bent, then
// tinted): one blur for the whole bar instead of a second one over the band. The lit rim is the bar's own (CLDBarRim).
static id CLDBubbleMesh(CGSize s, CGFloat strength);
static id CLDBarMesh(CGSize s);
@interface CLDBarEdge : UIView
- (void)updateForBar:(UIView *)bar page:(UIView *)page;
@end
@implementation CLDBarEdge {
    UIView *_band, *_warp, *_portal;
    __weak UIView *_src;
    CAShapeLayer *_bandMask;
    BOOL _meshTried, _mesh;
    CGSize _meshSize, _pathSize;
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
        // 2.1.39: a warped layer is drawn off screen first, at the size of all it holds — here a mirror of the whole page,
        // every frame of a playing video. The mesh takes nothing from outside the bar, so it is cut to the bar.
        _warp.clipsToBounds = YES;
        [_band addSubview:_warp];
    }
    return self;
}
- (void)updateForBar:(UIView *)bar page:(UIView *)page {
    CGRect b = self.bounds;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (!CGSizeEqualToSize(_pathSize, b.size)) {   // the masks are made again only for a new size
        _pathSize = b.size;
        CGFloat rad = b.size.height / 2, t = MIN(11, MIN(b.size.width, b.size.height) / 5);
        _band.frame = b; _bandMask.frame = b;
        _warp.frame = b;
        UIBezierPath *ring = [UIBezierPath bezierPathWithRoundedRect:b cornerRadius:rad];
        [ring appendPath:[UIBezierPath bezierPathWithRoundedRect:CGRectInset(b, t, t) cornerRadius:MAX(0, rad - t)]];
        _bandMask.path = ring.CGPath;
    }
    if (!_meshTried || (_mesh && (fabs(_meshSize.width - b.size.width) > 0.5 || fabs(_meshSize.height - b.size.height) > 0.5))) {
        id mesh = b.size.width > 20 && b.size.height > 20 ? CLDBarMesh(b.size) : nil;
        if (mesh || b.size.width > 20) _meshTried = YES;
        _mesh = mesh != nil;
        if (mesh) @try { [_warp.layer setValue:mesh forKey:@"meshTransform"]; } @catch (__unused NSException *e) { _mesh = NO; }
        _meshSize = b.size;
    }
    // 2.1.40 «Режим производительности»: no bent rim (a live mirror of the page bent on a mesh, every frame)
    // 2.1.55 (owner: «стекло просто со странными острыми рамками»): on iOS 26+ the system glass bends its own edge; our
    // ring of the bent page on top of it read as a second, hard frame. It is drawn only where the system glass is not.
    _band.hidden = CLDPerfMode() || CLDTheme.hasNativeGlass;
    if (_band.hidden) { [_portal removeFromSuperview]; _portal = nil; _src = nil; [CATransaction commit]; return; }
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
            CGRect pb = CGRectMake(0, 0, page.bounds.size.width, page.bounds.size.height);
            CGPoint pc = CGPointMake(c.x + (CGRectGetMidX(pr) - c.x) * m, c.y + (CGRectGetMidY(pr) - c.y) * m);
            if (!CGRectEqualToRect(_portal.bounds, pb)) _portal.bounds = pb;
            if (!CGAffineTransformEqualToTransform(_portal.transform, CGAffineTransformMakeScale(m, m))) _portal.transform = CGAffineTransformMakeScale(m, m);
            if (!CGPointEqualToPoint(_portal.center, pc)) _portal.center = pc;
            _portal.hidden = NO;
        }
    } else _portal.hidden = YES;
    [CATransaction commit];
}
@end

// The lit rim of the bar (the reference's rim: 0.8 pt, a diagonal of white 0x8C → 0x14 → 0x50, inset 0.4 pt). Over the tint.
// 2.1.41: over a page with nothing to bend (no video, no picture under the bar) the reference draws its plain glass, whose
// rim is 0.65 pt of 0x90 → 0x08 → 0x65.
@interface CLDBarRim : UIView
@property (nonatomic) BOOL plain;
@end
@implementation CLDBarRim {
    CAGradientLayer *_rim;
    CAShapeLayer *_mask;
    CGSize _size;
}
- (void)setPlain:(BOOL)plain {
    if (_plain == plain && _rim.colors) return;
    _plain = plain;
    CGFloat a[3] = { plain ? 0x90 : 0x8C, plain ? 0x08 : 0x14, plain ? 0x65 : 0x50 };
    _rim.colors = @[(id)[UIColor colorWithWhite:1 alpha:a[0] / 255.0].CGColor, (id)[UIColor colorWithWhite:1 alpha:a[1] / 255.0].CGColor,
                    (id)[UIColor colorWithWhite:1 alpha:a[2] / 255.0].CGColor];
    _mask.lineWidth = plain ? 0.65 : 0.8;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.userInteractionEnabled = NO;
        _rim = [CAGradientLayer layer];
        _rim.startPoint = CGPointMake(0, 0);
        _rim.endPoint = CGPointMake(1, 1);
        _rim.colors = @[(id)[UIColor colorWithWhite:1 alpha:0x8C / 255.0].CGColor, (id)[UIColor colorWithWhite:1 alpha:0x14 / 255.0].CGColor,
                        (id)[UIColor colorWithWhite:1 alpha:0x50 / 255.0].CGColor];
        _mask = [CAShapeLayer layer];
        _mask.fillColor = UIColor.clearColor.CGColor;
        _mask.strokeColor = UIColor.blackColor.CGColor;
        _mask.lineWidth = 0.8;
        _rim.mask = _mask;
        [self.layer addSublayer:_rim];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    // 2.1.55: the system glass (iOS 26+) lights its own edge; the extra bright hairline made the frame look sharp
    _rim.hidden = CLDTheme.hasNativeGlass;
    CGRect b = self.bounds;
    if (CGSizeEqualToSize(b.size, _size)) return;
    _size = b.size;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _rim.frame = b; _mask.frame = b;
    CGFloat rad = b.size.height / 2;
    _mask.path = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(b, 0.4, 0.4) cornerRadius:MAX(0, rad - 0.4)].CGPath;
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
__attribute__((unused)) static Class gBarPortalCls;   // 2.1.38–2.1.43 (the lens mirrored the bar)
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
@property (nonatomic, readonly) UIView *twinHost;   // the bar's icons, laid out by the bar in its own coordinates
@property (nonatomic) BOOL systemGlass;   // 22.12: the lens's body is the system's clear glass (iOS 26+)
- (void)placeOverBar:(UIView *)bar rect:(CGRect)r magnify:(CGFloat)m strength:(CGFloat)st;
@end
// 2.1.44 (owner, with the reference's video: «сделай каплю прям как на видео; она бешено меняет прозрачность и цвет, мигает;
// картинка под ней теряет качество и трясётся; добавь очень незаметную бликовую обводку»). In the video the held drop is
// clear glass over the bar: the bar's own glass shows through it unchanged, its icons and names come out larger in the
// middle (about 1.15×) and bent hard at the rim, and a faint light line runs round it.
// The lens is built so now: no live mirror of the page any more (a mirror of a playing video draws unreliably on iOS: the
// drop flickered and changed its see-through; and the mirror, its blur and the bend were three passes off screen, which
// cost the picture its sharpness). Under the lens the bar's own glass is left as it is; the bar's icons under it are cut
// out (CLDM3TabBar), and the lens draws its own copy of them (the same pictures, names, colours, the «+» key), larger about
// its middle and bent along the bubble's mesh. Only that copy goes off screen, and it is small.
@implementation CLDBarLens {
    UIVisualEffectView *_body;   // 22.12: the system's clear glass under the copy (CLDSystemGlass)
    BOOL _bodyOn;
    NSUInteger _bodyTurn;
    UIView *_clip, *_veil, *_warp;
    UIView *_twin;
    CAShapeLayer *_veilMask, *_shineMask, *_lineMask;
    CAGradientLayer *_shine, *_line;
    BOOL _meshTried, _mesh;
    CGSize _meshSize, _pathSize;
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
        // above and below the bar the bubble holds nothing: a breath of white there (the reference: max(alpha, 0.035))
        _veil = [UIView new];
        _veil.backgroundColor = [UIColor colorWithWhite:1 alpha:0.035];
        _veilMask = [CAShapeLayer layer];
        _veilMask.fillRule = kCAFillRuleEvenOdd;
        _veil.layer.mask = _veilMask;
        [_clip addSubview:_veil];
        _warp = [UIView new];
        _warp.userInteractionEnabled = NO;
        _warp.clipsToBounds = YES;
        [_clip addSubview:_warp];
        _twin = [UIView new];
        _twin.userInteractionEnabled = NO;
        [_warp addSubview:_twin];
        // the light in the bevel: from nothing inside it to 0.035 at the edge
        _shine = [CAGradientLayer layer];
        _shine.type = kCAGradientLayerRadial;
        _shine.startPoint = CGPointMake(0.5, 0.5);
        _shine.endPoint = CGPointMake(1, 1);
        _shineMask = [CAShapeLayer layer];
        _shineMask.fillRule = kCAFillRuleEvenOdd;
        _shine.mask = _shineMask;
        [_clip.layer addSublayer:_shine];
        // the faint light line round it (the video): 0.75 pt, brighter where the light falls (top left) and leaves
        _line = [CAGradientLayer layer];
        _line.startPoint = CGPointMake(0, 0);
        _line.endPoint = CGPointMake(1, 1);
        _line.colors = @[(id)[UIColor colorWithWhite:1 alpha:0.20].CGColor, (id)[UIColor colorWithWhite:1 alpha:0.05].CGColor,
                         (id)[UIColor colorWithWhite:1 alpha:0.14].CGColor];
        _lineMask = [CAShapeLayer layer];
        _lineMask.fillColor = UIColor.clearColor.CGColor;
        _lineMask.strokeColor = UIColor.blackColor.CGColor;
        _lineMask.lineWidth = 0.75;
        _line.mask = _lineMask;
        [self.layer addSublayer:_line];
    }
    return self;
}
- (UIView *)twinHost { return _twin; }
- (void)dropBody:(NSUInteger)turn { if (turn == _bodyTurn && !_bodyOn) _body.effect = nil; }
static CGFloat CLDPixel(CGFloat v) { CGFloat s = UIScreen.mainScreen.scale; return round(v * s) / s; }
- (void)placeOverBar:(UIView *)bar rect:(CGRect)r magnify:(CGFloat)m strength:(CGFloat)st {
    UIView *host = bar.superview;
    if (!host) return;
    // 2.1.15: added once and otherwise moved in place (taken out and put back, it made TikTok lay its bar out again)
    if (self.superview != host) { [self removeFromSuperview]; [host insertSubview:self aboveSubview:bar]; }
    else if ([host.subviews indexOfObject:self] < [host.subviews indexOfObject:bar]) [host insertSubview:self aboveSubview:bar];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    CGRect f = [host convertRect:r fromView:bar];
    f = CGRectMake(CLDPixel(f.origin.x), CLDPixel(f.origin.y), CLDPixel(f.size.width), CLDPixel(f.size.height));   // no shimmer
    self.frame = f;
    CGRect b = self.bounds;
    CGFloat rad = b.size.height / 2, t = MAX(2, MIN(b.size.height / 5, 8));
    if (!CGSizeEqualToSize(_pathSize, b.size)) {   // only for a new size (it grows only while it is taken or let go)
        _pathSize = b.size;
        _clip.frame = b; _clip.layer.cornerRadius = rad;
        _veil.frame = b; _veilMask.frame = b;
        _warp.frame = b;
        UIBezierPath *ring = [UIBezierPath bezierPathWithRoundedRect:b cornerRadius:rad];
        [ring appendPath:[UIBezierPath bezierPathWithRoundedRect:CGRectInset(b, t, t) cornerRadius:MAX(0, rad - t)]];
        _shine.frame = b;
        _shineMask.frame = b; _shineMask.path = ring.CGPath;
        CGFloat in = MAX(0, MIN(1, 1 - t / MAX(1, rad)));
        _shine.locations = @[@0, @(in), @1];
        _shine.colors = @[(id)UIColor.clearColor.CGColor, (id)UIColor.clearColor.CGColor, (id)[UIColor colorWithWhite:1 alpha:0.035].CGColor];
        _line.frame = b; _lineMask.frame = b;
        _lineMask.path = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(b, 0.375, 0.375) cornerRadius:MAX(0, rad - 0.375)].CGPath;
    }
    // the bar's icons, larger about the lens' middle: the copy lies in the bar's own coordinates
    CGPoint c = CGPointMake(b.size.width / 2, b.size.height / 2);
    CGRect bar0 = [bar convertRect:bar.bounds toView:self];
    _twin.bounds = CGRectMake(0, 0, bar.bounds.size.width, bar.bounds.size.height);
    _twin.transform = CGAffineTransformMakeScale(m, m);
    _twin.center = CGPointMake(CLDPixel(c.x + m * (CGRectGetMidX(bar0) - c.x)), CLDPixel(c.y + m * (CGRectGetMidY(bar0) - c.y)));
    UIBezierPath *outside = [UIBezierPath bezierPathWithRect:b];
    [outside appendPath:[UIBezierPath bezierPathWithRoundedRect:bar0 cornerRadius:bar0.size.height / 2]];
    _veilMask.path = outside.CGPath;
    // the bubble's mesh: one for each size of the lens (the bend scales with it; worked out again only for a new size)
    BOOL light = CLDPerfMode();   // 2.1.40: in «Режим производительности» the lens only magnifies
    if (light && _mesh) { @try { [_warp.layer setValue:nil forKey:@"meshTransform"]; } @catch (__unused NSException *e) {} _mesh = NO; _meshTried = NO; }
    CGSize held = CGSizeMake(round(b.size.width / 4) * 4, round(b.size.height / 4) * 4);   // steps of 4 pt: few meshes while it grows
    if (!light && (!_meshTried || (_mesh && !CGSizeEqualToSize(_meshSize, held)))) {
        id mesh = CLDBubbleMesh(held, 1);
        if (!_meshTried) CLDLog(@"lg lens: %@", mesh ? @"mesh (bubble)" : @"no mesh, magnified only");
        _meshTried = YES;
        _mesh = mesh != nil;
        if (mesh) @try { [_warp.layer setValue:mesh forKey:@"meshTransform"]; } @catch (__unused NSException *e) { _mesh = NO; }
        _meshSize = held;
    }
    _shine.opacity = MIN(1, st * 3);
    _line.opacity = MIN(1, st * 2);
    // 22.12 (Telegram's lifted lens is glass of its own over the bar's glass): on iOS 26+ the body is the system's clear
    // glass — it bends and lights the bar under it by itself, so the drawn veil, bevel light and line come off. It
    // materialises with the lift (UIKit animates a glass effect set inside an animation) and goes when the lens is down.
    if (_systemGlass) {
        if (!_body) {
            _body = [[UIVisualEffectView alloc] initWithEffect:nil];
            _body.userInteractionEnabled = NO;
            _body.clipsToBounds = YES;
            _body.layer.cornerCurve = kCACornerCurveContinuous;
            [self insertSubview:_body atIndex:0];
        }
        _body.hidden = NO;
        _body.frame = b;
        _body.layer.cornerRadius = rad;
        _veil.hidden = YES;
        _shine.hidden = YES;
        _line.hidden = YES;
        BOOL want = st > 0.02 && _fade > 0.01;
        if (want != _bodyOn) {
            _bodyOn = want;
            // 24.12 (bug report 23.12: «ликвид гласс, если переключать вкладки быстро, телефон люто начинает лагать»): every
            // tap built the system's glass anew and took it down 0.3 s later. Between quick switches it stays (the lens itself
            // is hidden) and goes a second and a half after the last one.
            if (want && !_body.effect) {
                UIVisualEffect *glass = [CLDTheme glassEffectTint:nil clear:YES interactive:NO];
                if (!UIAccessibilityIsReduceMotionEnabled())
                    [UIView animateWithDuration:0.22 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                                     animations:^{ self->_body.effect = glass; } completion:nil];
                else _body.effect = glass;
            }
            NSUInteger mine = ++_bodyTurn;
            __weak typeof(self) ws = self;
            if (!want) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [ws dropBody:mine]; });
        }
    } else if (_body) {
        _body.hidden = YES;
        _body.effect = nil;
        _bodyOn = NO;
        _veil.hidden = NO;
        _shine.hidden = NO;
        _line.hidden = NO;
    }
    self.alpha = _fade;
    self.hidden = _fade < 0.01;
    [CATransaction commit];
}
@end

BOOL CLDFullFeedOn(void);   // CLDTikTokGlass.x (2.1.84)
// 16.12: the system's bar, except that a touch on its empty parts (around and under the glass) goes to what is under it,
// as it did with the capsule
@interface CLDNativeTabBar : UITabBar
@end
// 18.12: what iOS put in the system's bar 3 s after it was made. With no glass view (class names with Glass/Platter/
// Effect) in it, or the bar not on screen, the run goes back to the mod's own glass and says so in the log.
static void CLDNativeLook(UIView *v, int depth, NSMutableArray<NSString *> *seen, BOOL *glass) {
    if (!v || depth > 6 || seen.count > 40) return;
    NSString *n = NSStringFromClass(v.class);
    if (depth > 0) [seen addObject:n];
    if (!v.hidden && v.alpha > 0.01 && ([n containsString:@"Glass"] || [n containsString:@"Platter"] || [v isKindOfClass:UIVisualEffectView.class])) *glass = YES;
    for (UIView *c in v.subviews) CLDNativeLook(c, depth + 1, seen, glass);
}
static void CLDNativeCheck(UITabBar *tb) {
    if (!tb) return;
    NSMutableArray<NSString *> *seen = [NSMutableArray array];
    BOOL glass = NO;
    @try { CLDNativeLook(tb, 0, seen, &glass); } @catch (__unused NSException *e) {}
    CGRect inWin = tb.window ? [tb convertRect:tb.bounds toView:nil] : CGRectZero;
    // 21.12: what really shows — the bar and every view above it visible, inside the window, with tabs that are drawn
    CGFloat shown = tb.hidden ? 0 : tb.alpha;
    for (UIView *p = tb.superview; p && shown > 0.01; p = p.superview) if (p.hidden) shown = 0; else shown *= p.alpha;
    NSUInteger drawn = 0;
    for (UITabBarItem *it in tb.items) {
        UIView *iv = CLDKV(it, @"view");
        if (![iv isKindOfClass:UIView.class] || !iv.window || iv.bounds.size.width < 4) continue;
        CGFloat a = 1;
        for (UIView *p = iv; p && p != tb && a > 0.01; p = p.superview) if (p.hidden) a = 0; else a *= p.alpha;
        if (a > 0.01) drawn++;
    }
    BOOL inside = tb.window && CGRectIntersectsRect(inWin, tb.window.bounds);
    CLDLog(@"m3 tabbar: system bar %@ %@ hidden %d alpha %.2f shown %.2f, %lu/%lu tabs drawn, glass %d, inside: %@",
           tb.window ? @"on screen" : @"off screen", NSStringFromCGRect(inWin), tb.hidden, tb.alpha, shown,
           (unsigned long)drawn, (unsigned long)tb.items.count, glass, [seen componentsJoinedByString:@" "]);
    // the bar meant to be up (the capsule it stands for is up) and iOS shows nothing of it: the mod's glass for the run
    UIView *capsule = tb.superview ? objc_getAssociatedObject(tb.superview, kBarKey) : nil;
    BOOL meant = capsule && !capsule.hidden && capsule.alpha > 0.01 && capsule.window;
    if (tb.window && meant && (!glass || !inside || shown < 0.05 || (tb.items.count && !drawn))) {
        gNativeBroken = YES;
        CLDLog(@"m3 tabbar: the system bar does not show (glass %d, shown %.2f, tabs %lu) — the mod's glass instead", glass, shown, (unsigned long)drawn);
        [NSNotificationCenter.defaultCenter postNotificationName:CLDSettingsDidChangeNotification object:nil];
        [tb.superview setNeedsLayout];
    }
}
@implementation CLDNativeTabBar
- (UIView *)hitTest:(CGPoint)p withEvent:(UIEvent *)e {
    UIView *v = [super hitTest:p withEvent:e];
    return v == self ? nil : v;
}
@end

static const CFTimeInterval kFlatOpening = 0.35;   // the reference's opening of a tab
@implementation CLDM3TabBar {
    UIView *_foot;                     // 2.1.117: the shade under the capsule on the video feeds
    NSMutableArray<CLDM3Item *> *_items;
    NSInteger _selected;
    UIVisualEffectView *_glassBG;      // Liquid Glass: the capsule itself (the system's material, when there is no live blur)
    CLDLiveBlur *_liveBG;              // 2.1.12: the live, see-through blur of what is behind the bar
    UIView *_liveTint;                 // its faint tint
    CLDBarEdge *_edge;                 // 2.1.13: the bent edge band (under the blur since 2.1.39)
    CLDBarRim *_rim;                   // 2.1.39: the lit rim, over the tint
    CLDMetalGlass *_metal;             // 2.1.114: the glass drawn with Metal (blur, the bent rim band, the tint); the live blur
                                       // and its tint stand in for it while it has no picture of what is under the bar
    CLDBarLens *_barLens;              // 2.1.12: the held lens (a mirror of the bar)
    UILongPressGestureRecognizer *_press;
    // 2.1.41 (owner: «каплю, её анимации при смене вкладки, её размытие, прозрачность, всё полностью перенеси из эталона»):
    // the reference's drop (NavBar.Capsule): where it is along the bar, how far it has grown into the held lens.
    CGFloat _mx;                       // NAN = not placed yet
    CGFloat _mHold;                    // 0 the resting drop … 1 the held lens
    BOOL _mHeld, _mMoved;
    CGFloat _mDragX, _mDownX;
    __weak CLDM3Item *_mFrom;
    CFTimeInterval _mTickAt, _mTouchedAt;
    UIColor *_quietC, *_litC;         // the tabs' glyphs: away from the drop, and on it
    UIColor *_ringC;                  // 2.1.95: the selected profile tab's avatar ring
    UIView *_selPill;                  // Liquid Glass: the resting drop (white 34/255 on dark glass, black 20/255 on light)
    CADisplayLink *_dropLink;
    BOOL _fromDrop;                    // the tap comes from a released drop
    BOOL _glassLight;                  // light glass and dark glyphs (light theme outside the feeds)
    BOOL _flatLight;                   // 22.12: the Material 3 bar's light ground (light theme outside the feeds)
    BOOL _flatToned, _flatToneDue;     // it has been told once; a change of it waits for the tabs to arrive
    CFTimeInterval _flatRideEnd;       // until when the tabs are on their way
    UIColor *_flatQuiet, *_flatInk, *_flatWord;   // 23.12: a closed tab; an open one's icon; its title
    CGFloat _flatPillW, _flatPillH;    // the indicator when the tab is open
    NSInteger _styleBuilt;
    BOOL _sysBuilt;                    // 22.12: the glass style was built on the system's glass (CLDSystemGlass)
    BOOL _switchPending;     // a tab switch animation is scheduled for the next run-loop turn
    CFTimeInterval _freezeUntil;   // 2.1.1: re-tap of the open tab — titles hold still until then
    NSString *_sig, *_lastSig;
    CGRect _lastBounds;
    BOOL _animating;         // a tab switch is mid-animation; layout must not snap it
    CGRect _lastShadowBounds;      // 2.1.9: the shadow path is made again only when these change
    CGFloat _lastShadowRadius;
    BOOL _worth, _worthKnown;      // 2.1.41: something to see through the glass under the bar (the reference's live glass)
    NSInteger _worthMisses;        // 2.1.43: plain only after 6 looks in a row found nothing (3 s), as the reference
    NSTimer *_worthTimer;
    UIView *_content;              // 2.1.43: the resting drop and the tabs, apart from the glass
    CAShapeLayer *_cut;            // 2.1.44: the tabs under the lens are cut out (the lens draws its own copy of them)
    NSMutableArray<UIView *> *_twins;   // 2.1.44: that copy, one view per tab, in the lens
    UIView *_twinPill;             // and of the resting drop
    CFTimeInterval _twinAt;        // when the copy was last made whole
    NSInteger _twinSel;
    BOOL _tActive;                 // 2.1.44: a tap's trip: the drop rises into the lens, goes over, settles into the tab
    CFTimeInterval _pickedAt;      // 2.1.45: when a tab was tapped (TikTok's report of the old one is not believed just then)
    CFTimeInterval _tStart;
    CGFloat _tFrom, _tHold0;
    // 2.1.131 (owner 11.12: «ликвид глас таббар не всегда работает … переработай его и его каплю полностью», the physics from
    // Telegram-iOS): the lens's lift spring, its move along a curve that keeps the finger's speed, and its flex
    CLDLensSeg _seg;                   // the drop's move when no finger holds it
    CLDLensMotion _motion;             // the drop's speed and speeding up, for the flex
    CLDLensFlex _flex, _flexV;         // the flex and its spring's velocity
    BOOL _flexOn;                      // from the lift until the drop is down again
    BOOL _lifted;                      // the drop is (to be) up
    CGFloat _liftV;                    // the lift spring's velocity
    CFTimeInterval _liftAt;            // when it went up (it stays up at least kLensHang)
    CGFloat _mStartMid;                // the touched tab's middle at the touch
    CGFloat _segGoal;                  // where the current move goes
    CFTimeInterval _fingerT[8];        // the finger's last places, for its speed
    CGFloat _fingerX[8];
    int _fingerN;
    UITabBar *_native;                 // 16.12: the system's glass bar (CLDNativeGlass)
    NSArray<NSNumber *> *_nativeMap;   // its items → our items
    NSString *_nativeSig;
    // 24.12 (Saved 338145: «не работает пузырь таббар при теме nothing»): Nothing's ink tile goes with the finger, too
    UIPanGestureRecognizer *_carry;
    UIView *_carryTile;                // the tile while it is off its tab
    BOOL _carryUp, _carrying, _carryLanding, _carryCaught;   // it shows; a finger has it; it is on its way to a tab; it reached the finger
    CGFloat _carryX, _carryMid, _carryW;                     // the finger; the tile's middle and width
    NSUInteger _carryTurn;             // a landing that was taken over by a new touch must not finish the new one
    __weak CLDM3Item *_carryOver;
    CADisplayLink *_carryLink;
    CFTimeInterval _carryAt;
    UIColor *_carryQuiet, *_carryLit;  // an icon off the tile, and on it
    UISelectionFeedbackGenerator *_carryTick;
}

- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        _items = [NSMutableArray array];
        _selected = -1;
        _styleBuilt = -1;
        _mx = NAN;
        _flex = (CLDLensFlex){ 1, 1, 0 };
        _content = [[UIView alloc] initWithFrame:self.bounds];
        _content.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self addSubview:_content];
        // The reference: the drop on the OPEN tab is taken at the touch itself (no wait) and slid along the bar; let go over
        // another tab, that one opens; a touch that did not move is the open tab's own tap. Other tabs are TikTok's own.
        _press = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(pressed:)];
        _press.minimumPressDuration = 0;
        _press.allowableMovement = CGFLOAT_MAX;
        _press.cancelsTouchesInView = YES;
        _press.delaysTouchesBegan = NO;
        _press.delaysTouchesEnded = NO;
        _press.delegate = self;
        [self addGestureRecognizer:_press];
        _carry = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(carried:)];
        _carry.maximumNumberOfTouches = 1;
        _carry.delegate = self;
        [self addGestureRecognizer:_carry];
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

// 2.1.48 (owner: «когда ликвид глас таббар двигаешь, вместе с этим и видео перематывается»): the drop ran together with
// every gesture under the bar, TikTok's seek drag of the video included. Gestures outside the bar now wait for the drop
// (it fails at once when the touch is not on the open tab), and never run together with it.
static BOOL CLDGestureOutside(UIGestureRecognizer *o, UIView *bar) { return !o.view || ![o.view isDescendantOfView:bar]; }
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)o {
    return !((g == _press || g == _carry) && CLDGestureOutside(o, self));
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)o {
    return (g == _press || g == _carry) && CLDGestureOutside(o, self);
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldReceiveTouch:(UITouch *)t {
    if (g != _carry) return YES;
    if (CLDBarDesign() != 2 || ![self selectedItem]) return NO;
    CLDM3Item *it = [self itemAtX:[t locationInView:self].x];
    return it && !it.plus;
}
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    if (g == _carry) {
        CGPoint v = [_carry velocityInView:self];
        CGFloat from = [_carry locationInView:self].x - [_carry translationInView:self].x;
        for (UIGestureRecognizer *held in [self itemAtX:from].gestureRecognizers)   // «Прочитать всё» has opened from this very touch
            if (held.state == UIGestureRecognizerStateBegan || held.state == UIGestureRecognizerStateChanged) return NO;
        return CLDBarDesign() == 2 && [self selectedItem] && fabs(v.x) > fabs(v.y);
    }
    if (g != _press) return YES;
    // 2.1.131 (Telegram's tab bar): the drop is taken from ANY tab — the touch lifts it and brings it there; let go, that
    // tab opens. Only the bar is taken (the gestures under it wait, 2.1.48); «+» stays TikTok's own button.
    if (CLDBarDesign() != 1 || CLDNativeGlass() || ![self selectedItem]) return NO;
    CGPoint p = [g locationInView:self];
    CLDM3Item *it = [self itemAtX:p.x];
    return it && !it.plus && p.y >= -8 && p.y <= self.bounds.size.height + 8;
}

- (void)buildStyle {
    NSInteger d = CLDBarDesign();
    if (d == 1 && CLDNativeGlass()) d = 3;   // 16.12: iOS draws the glass; the mod's own glass comes off
    if (d == 1 && CLDSystemGlass()) d = 4;   // 22.12: the capsule on the system's glass
    if (d == 0 && CLDM3FlatBar()) d = 5;     // 22.12: the Material 3 navigation bar (no shadow, no corners)
    if (d == _styleBuilt) return;
    if (d != 2) [self carryDown];
    if (_styleBuilt == 5) for (CLDM3Item *it in _items) {   // the other designs lay their tabs out by frames
        [self flatHalt:it];
        it.open = it.goal = 0;
        it.clipsToBounds = YES;
        it.icon.transform = CGAffineTransformIdentity;
        it.ring.transform = CATransform3DIdentity;
        it.pill.layer.cornerCurve = kCACornerCurveContinuous;
        it.reach = UIEdgeInsetsZero;
    }
    _styleBuilt = d;
    if (d == 1 || d == 4) {
        BOOL sys = d == 4;
        if (_selPill && _sysBuilt != sys) {   // built on the other material: taken down and made again
            for (UIView *v in @[_liveBG ?: NSNull.null, _liveTint ?: NSNull.null, _edge ?: NSNull.null, _rim ?: NSNull.null,
                                _glassBG ?: NSNull.null, _metal ?: NSNull.null, _selPill ?: NSNull.null])
                if ([v isKindOfClass:UIView.class]) [v removeFromSuperview];
            _liveBG = nil; _liveTint = nil; _rim = nil; _glassBG = nil; _metal = nil; _selPill = nil;
        }
        _sysBuilt = sys;
        if (!_selPill && sys) {
            // 22.12 (Telegram GlassBackgroundView on iOS 26: UIVisualEffectView(UIGlassEffect(style: .regular)), untinted, not
            // interactive): the capsule is the system's Liquid Glass — it bends and lights what is under it by itself, so
            // nothing is drawn over it (no blur, tint, rim or Metal band of the mod's own)
            _glassBG = [[UIVisualEffectView alloc] initWithEffect:[CLDTheme glassEffectTint:nil clear:NO interactive:NO]];
            _glassBG.userInteractionEnabled = NO;
            _glassBG.clipsToBounds = YES;
            _glassBG.layer.cornerCurve = kCACornerCurveContinuous;
            _selPill = [UIView new];
            _selPill.userInteractionEnabled = NO;
            _selPill.layer.cornerCurve = kCACornerCurveContinuous;
            CLDLog(@"m3 tabbar: the capsule on the system's glass (UIGlassEffect)");
        }
        if (!_selPill) {
            // 2.1.38 (owner: «понижение прозрачности не должно влиять; прозрачнее, как у эталона»): iOS makes every system
            // material (Apple's glass too) opaque with «Понижение прозрачности». The bar is the mod's own glass, with the
            // reference's numbers (UiStyle LIQUID): the page bent at the rim (CLDBarEdge) and blurred lightly (CLDLiveBlur),
            // the surface's colour at 0x2E over it, the lit rim (CLDBarRim). The system's material only without a live blur.
            _liveBG = [[CLDLiveBlur alloc] initWithFrame:CGRectZero];
            _liveBG.clipsToBounds = YES;
            _liveBG.layer.cornerCurve = kCACornerCurveContinuous;
            _liveTint = [UIView new];
            _liveTint.userInteractionEnabled = NO;
            _liveTint.layer.cornerCurve = kCACornerCurveContinuous;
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
            // 2.1.44 (owner: «очень сильно оптимизируй всё стекло, оно очень лагает»): the bar's bent rim was a live mirror of
            // the whole page (a playing video) bent on a mesh and drawn off screen on every frame: the heaviest thing on
            // screen, for an 11 pt band. It is gone; the glass is the one light blur, its tint and its lit rim.
            _rim = [[CLDBarRim alloc] initWithFrame:CGRectZero];
        }
        // 2.1.114 (owner: «таббар 1 в 1 с эталоном, у него даже эффект размытия другой»): the reference's glass bends what is
        // under it in a band along the rim; since 2.1.44 the bar had only the light blur. Metal draws it all now (CLDMetalGlass).
        if (!sys && !_metal && !CLDPerfMode() && CLDMetalGlass.available) {
            _metal = [[CLDMetalGlass alloc] initWithFrame:CGRectZero];
            __weak typeof(self) ws = self;
            _metal.onLive = ^(__unused BOOL live) { [ws applyMaterial]; };
        }
        // bottom to top: the bent band, the blur (of the page and the band), the tint, the rim, the resting drop, the tabs
        UIView *bg = _liveBG ?: _glassBG;
        NSMutableArray<UIView *> *stack = [NSMutableArray array];
        UIView *order[] = { _metal, _edge, bg, _liveTint, _rim, _content };
        for (size_t i = 0; i < sizeof order / sizeof order[0]; i++) if (order[i]) [stack addObject:order[i]];
        for (NSUInteger i = 0; i < stack.count; i++)
            if (i >= self.subviews.count || self.subviews[i] != stack[i]) [self insertSubview:stack[i] atIndex:(NSInteger)i];
        if (_selPill.superview != _content || _content.subviews.firstObject != _selPill) [_content insertSubview:_selPill atIndex:0];
        [self didMoveToWindowForWorth];
    } else {
        [self endDrop];
        [_metal removeFromSuperview];
        _metal = nil;
        for (UIView *v in @[_liveBG ?: NSNull.null, _liveTint ?: NSNull.null, _edge ?: NSNull.null, _rim ?: NSNull.null,
                            _glassBG ?: NSNull.null, _selPill ?: NSNull.null, _barLens ?: NSNull.null])
            if ([v isKindOfClass:UIView.class]) [v removeFromSuperview];
    }
    self.layer.shadowOpacity = d == 1 || d == 3 || d == 4 || d == 5 ? 0 : d == 2 ? 0.10 : 0.25;
    self.layer.shadowRadius = d == 1 || d == 3 || d == 4 || d == 5 ? 0 : d == 2 ? 6 : 12;
    if (d == 5) { self.layer.cornerRadius = 0; self.layer.borderWidth = 0; }
}

- (CLDM3Item *)selectedItem {
    return _selected >= 0 && _selected < (NSInteger)_items.count && !_items[_selected].plus ? _items[_selected] : nil;
}

// 2.1.41 (owner: «материал стекла, прозрачность и размытие, как в исходниках эталона»). The reference makes its glass live
// (the page blurred and bent under it, the surface's colour at 0x2E) only where there is something to see through it: a
// video, or a picture that is not one colour, under the glass (LiveGlass.worthIt, asked twice a second). Over a plain page
// it is its plain glass: the surface's colour at 0x18, no blur, the thinner rim.
static BOOL CLDHasPictureUnder(UIView *root, CGRect area, NSInteger budget) {
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:root];
    Class avl = AVPlayerLayer.class;
    for (NSUInteger i = 0; i < q.count && (NSInteger)i < budget; i++) {
        UIView *v = q[i];
        if (v.hidden || v.alpha < 0.01) continue;
        CGRect f = [v convertRect:v.bounds toView:nil];
        BOOL meets = CGRectIntersectsRect(f, area);
        if (!meets && i > 0) continue;   // 2.1.44: only what reaches the bar is looked into
        if (meets && f.size.width >= 40 && f.size.height >= 40) {
            if ([v.layer isKindOfClass:avl]) return YES;
            for (CALayer *l in v.layer.sublayers) if ([l isKindOfClass:avl]) return YES;
            if ([v isKindOfClass:UIImageView.class] && ((UIImageView *)v).image) return YES;
            NSString *n = NSStringFromClass(v.class);
            if ([n containsString:@"Player"] || [n containsString:@"VideoView"] || [n containsString:@"RenderView"]) return YES;
        }
        [q addObjectsFromArray:v.subviews];
    }
    return NO;
}
- (void)checkWorth {
    if (CLDBarDesign() != 1 || CLDNativeGlass() || CLDSystemGlass() || !self.window || self.hidden || self.alpha < 0.01) return;
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    UIView *page = CLDTabController(self.tabBar).selectedViewController.view;
    CGRect area = CGRectInset([self convertRect:self.bounds toView:nil], -8, -8);
    BOOL worth = YES;
    if (page.window) {
        NSInteger role = _selected >= 0 && _selected < (NSInteger)_items.count ? CLDTabRoleOf(_items[_selected].source) : -1;
        worth = role == 0 || role == 1 || CLDHasPictureUnder(page, area, 700);   // the feeds are video
    }
    // the reference: live once is live until it has been plain six looks in a row (one look that missed the video used to
    // drop the glass to a tint and back: the see-through flickered)
    [self placeFoot];   // 2.1.117: a tab chosen (the shade is only for the feeds)
    if (worth) _worthMisses = 0;
    else if (++_worthMisses < 3 && _worthKnown) return;   // 3 looks a second apart: the reference's 3 s
    if (worth == _worth && _worthKnown) return;
    _worth = worth; _worthKnown = YES;
    [self applyMaterial];
}
- (void)applyMaterial {
    BOOL live = !_worthKnown || _worth;
    BOOL metal = _metal.live;   // 2.1.114: Metal draws the blur, the bent band and the tint itself
    UIColor *surface = _glassLight ? [UIColor colorWithWhite:0.93 alpha:1] : [UIColor colorWithWhite:0.07 alpha:1];
    _metal.surface = surface;
    _metal.wanted = live;
    _liveBG.hidden = !live || metal;
    _glassBG.hidden = metal;
    _liveTint.hidden = metal;
    _edge.hidden = !live;
    // 2.1.121 (owner 10.12: «блики у стекла пропадают в таббаре»): the rim went plain whenever the bar decided nothing was
    // worth bending under it (every few seconds over a still page) or the live picture paused: its light stays now
    _rim.plain = NO;
    _liveTint.backgroundColor = [surface colorWithAlphaComponent:(live ? 0x2E : 0x18) / 255.0];
}
- (void)worthTick:(NSTimer *)t {
    if (!self.window) { [t invalidate]; _worthTimer = nil; return; }
    @try { [self checkWorth]; } @catch (__unused NSException *e) {}
}
- (void)didMoveToWindowForWorth {
    [_worthTimer invalidate];
    _worthTimer = nil;
    if (!self.window || CLDBarDesign() != 1 || CLDNativeGlass() || CLDSystemGlass()) return;
    __weak typeof(self) ws = self;
    _worthTimer = [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *t) { [ws worthTick:t]; }];
    _worthTimer.tolerance = 0.3;
}

// Looks that follow the items' (unchanged) frames: the glass, the drop, Nothing's corners.
- (void)styleLayout {
    NSInteger d = CLDBarDesign();
    CGRect b = self.bounds;
    if (d == 2) self.layer.cornerRadius = MIN(b.size.height / 2.0, 20);
    if (d != 1) return;
    UIView *layers[] = { _liveBG ?: (UIView *)_glassBG, _liveTint, _edge, _rim, _metal };
    for (size_t i = 0; i < sizeof layers / sizeof layers[0]; i++) {
        UIView *v = layers[i];
        if (!v) continue;
        if (!CGRectEqualToRect(v.frame, b)) v.frame = b;
        if (v.layer.cornerRadius != self.layer.cornerRadius && v != _edge && v != _rim) v.layer.cornerRadius = self.layer.cornerRadius;
    }
    [_edge updateForBar:self page:CLDTabController(self.tabBar).selectedViewController.view];
    if (_metal) {
        _metal.page = CLDTabController(self.tabBar).selectedViewController.view;
        _metal.radius = self.layer.cornerRadius;
    }
    if (_dropLink) return;   // in motion: the drop's own tick places it
    CLDM3Item *sel = [self selectedItem];
    _selPill.hidden = sel == nil;
    if (!sel) return;
    // a drop resting elsewhere slides to the open tab (also when TikTok switched the tab itself)
    if (!isnan(_mx) && fabs(_mx - CGRectGetMidX(sel.frame)) > 0.5 && self.window && !self.hidden) {
        if (!_mHeld && !_tActive && fabs(_mx - CGRectGetMidX(sel.frame)) > [self slotWidth] * 0.5) [self startTrip];
        else [self kickDrop];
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
// The tab whose middle is nearest (Telegram: findNearestVisibleChildByX), «+» left out.
- (CLDM3Item *)tabNearX:(CGFloat)x {
    CLDM3Item *best = nil;
    CGFloat bd = CGFLOAT_MAX;
    for (CLDM3Item *it in _items) {
        if (it.hidden || it.plus) continue;
        CGFloat d = fabs(CGRectGetMidX(it.frame) - x);
        if (d < bd) { bd = d; best = it; }
    }
    return best;
}
// Telegram's clampXToChildrenCenters: the held drop goes no further than the first and the last tab's middle.
- (CGFloat)clampToTabs:(CGFloat)x {
    CGFloat lo = CGFLOAT_MAX, hi = -CGFLOAT_MAX;
    for (CLDM3Item *it in _items) {
        if (it.hidden || it.plus) continue;
        lo = MIN(lo, CGRectGetMidX(it.frame)); hi = MAX(hi, CGRectGetMidX(it.frame));
    }
    return lo > hi ? x : MIN(MAX(x, lo), hi);
}

// The reference's drop and lens sizes: at rest a tab's slot less 2 pt each side and the bar less 4 pt top and bottom; held,
// 12 / 16 pt wider / taller each side than that, as far as it is held, what is under it 6 % larger.
// Its motion (settleDrop): soft exponential easing, no spring and no overshoot: it follows a finger closely (40 ms) and slides
// to a newly opened tab softly (90 ms); it grows into the lens and back in 70 ms.
// (2.1.41–2.1.130: the reference's easing 40 / 90 / 70 ms, replaced in 2.1.131 by the lens physics below)
// 2.1.131 (Telegram-iOS, LiquidLensView / TabBarComponent): at rest the drop is the tab less 4 pt each side, held it is the
// tab and 4 pt more — 8 pt wider and taller each side than at rest; the open tab's icon on it ×1.15.
static const CGFloat kLensWider = 8, kLensTaller = 8;
// 2.1.117 (owner 09.12: «капля вообще никак в маргит»): the reference's own number (bubble: 1 + 0.06 × hold), not the 1.15
// read off its video in 2.1.44
static const CGFloat kLensMagnify = 0.15;   // 2.1.131: Telegram's lifted icon scale (was the reference's 0.06)
static const double kLensHang = 0.22, kLensLiftResponse = 0.25, kLensMove = 0.4;   // _UILiquidLensViewLargeVariantSpec, spring(0.4)

- (CGFloat)slotWidth {
    NSUInteger n = 0;
    for (CLDM3Item *it in _items) if (!it.hidden) n++;
    return n ? (self.bounds.size.width - 8) / n : self.bounds.size.width;
}
- (CGRect)restRectAt:(CGFloat)x {
    CGFloat w = MAX(20, [self slotWidth] - 4), h = MAX(20, self.bounds.size.height - 8);
    return CGRectMake(x - w / 2, CGRectGetMidY(self.bounds) - h / 2, w, h);
}
- (void)placeRestDrop {
    if (isnan(_mx)) return;
    CGRect r = CLDLensFlexRect([self restRectAt:_mx], _flex);   // 2.1.131: the flex
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _selPill.frame = r;
    _selPill.layer.cornerRadius = r.size.height / 2;
    _selPill.alpha = 1 - _mHold;   // the resting drop fades as it grows into the lens
    _selPill.hidden = NO;
    [CATransaction commit];
    [self placeLens];
}
// The lens over the bar (CLDBarLens), only while the drop is held or still shrinking back.
- (void)placeLens {
    if (CLDBarDesign() != 1 || CLDNativeGlass() || isnan(_mx) || !self.window || !self.superview || ![self selectedItem] || _mHold < 0.01) {
        _barLens.hidden = YES;
        [self cutLens:CGRectNull];
        return;
    }
    if (!_barLens) _barLens = [[CLDBarLens alloc] initWithFrame:CGRectZero];
    CGRect r = CLDLensFlexRect(CGRectInset([self restRectAt:_mx], -kLensWider * _mHold, -kLensTaller * _mHold), _flex);
    for (UIView *up = self.superview; up && up != self.window; up = up.superview) {   // it rises above the bar
        if (up.clipsToBounds) up.clipsToBounds = NO;
        if (up == self.tabBar) break;
    }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _barLens.fade = self.hidden ? 0 : self.alpha;
    _barLens.systemGlass = CLDSystemGlass();
    [self syncTwin];
    [_barLens placeOverBar:self rect:r magnify:1 + kLensMagnify * _mHold strength:_mHold];
    // 2.1.59 (owner: «после перехода на вкладку со стеклянным таббаром её иконка на чуть-чуть пропадает»): while the lens is
    // still the size of the resting drop (the start and the end of a switch) the bar's own icons are not cut out — the
    // lens's copy of a just-changed icon could lag a frame behind, and the tab showed nothing.
    [self cutLens:_barLens.hidden || _mHold < 0.25 ? CGRectNull : r];
    [CATransaction commit];
}
// The tabs (and the resting drop) under the lens are cut out of the bar: the lens shows its own copy, larger.
- (void)cutLens:(CGRect)r {
    if (CGRectIsNull(r)) { if (_content.layer.mask) _content.layer.mask = nil; return; }
    if (!_cut) { _cut = [CAShapeLayer layer]; _cut.fillRule = kCAFillRuleEvenOdd; }
    _cut.frame = _content.bounds;
    UIBezierPath *path = [UIBezierPath bezierPathWithRect:CGRectInset(_content.bounds, -200, -200)];
    [path appendPath:[UIBezierPath bezierPathWithRoundedRect:r cornerRadius:r.size.height / 2]];
    _cut.path = path.CGPath;
    if (_content.layer.mask != _cut) _content.layer.mask = _cut;
}
// The lens' copy of the tabs: the same pictures, names, colours, badges and «+» key, in the bar's own coordinates.
static void CLDCopyLabel(UILabel *to, UILabel *from) {
    if (!from) { to.hidden = YES; return; }
    if (!CGRectEqualToRect(to.frame, from.frame)) to.frame = from.frame;
    if (to.text != from.text && ![to.text isEqualToString:from.text]) to.text = from.text;
    if (![to.font isEqual:from.font]) to.font = from.font;
    if (![to.textColor isEqual:from.textColor]) to.textColor = from.textColor;
    if (to.backgroundColor != from.backgroundColor && ![to.backgroundColor isEqual:from.backgroundColor]) to.backgroundColor = from.backgroundColor;
    to.textAlignment = from.textAlignment;
    to.adjustsFontSizeToFitWidth = from.adjustsFontSizeToFitWidth;
    to.minimumScaleFactor = from.minimumScaleFactor;
    to.layer.cornerRadius = from.layer.cornerRadius;
    to.clipsToBounds = from.clipsToBounds;
    to.alpha = from.alpha;
    to.hidden = from.hidden;
}
- (void)syncTwin {
    UIView *host = _barLens.twinHost;
    if (!host) return;
    if (!_twins) _twins = [NSMutableArray array];
    if (!_twinPill) { _twinPill = [UIView new]; _twinPill.layer.cornerCurve = kCACornerCurveContinuous; }
    if (_twinPill.superview != host) [host insertSubview:_twinPill atIndex:0];
    _twinPill.frame = _selPill.frame;
    _twinPill.layer.cornerRadius = _selPill.layer.cornerRadius;
    _twinPill.backgroundColor = _selPill.backgroundColor;
    _twinPill.alpha = _selPill.alpha;
    _twinPill.hidden = _selPill.hidden;
    // 24.12 (the same report): the whole copy, every name, font, badge and mask of five tabs, was gone through on each of the
    // screen's 120 frames. While the lens moves only the tints and the tabs' places change; the rest is looked at ten times a
    // second and whenever another tab is open.
    CFTimeInterval now = CACurrentMediaTime();
    if (_twins.count == _items.count && _twinSel == _selected && now - _twinAt < 0.1) {
        for (NSUInteger i = 0; i < _items.count; i++) {
            CLDM3Item *it = _items[i];
            UIView *tw = _twins[i];
            if (it.hidden || tw.hidden != it.hidden) continue;
            if (!CGPointEqualToPoint(tw.center, it.center)) tw.center = it.center;
            UIImageView *icon = (UIImageView *)tw.subviews[1];
            UILabel *label = (UILabel *)tw.subviews[2];
            if (![icon.tintColor isEqual:it.icon.tintColor]) icon.tintColor = it.icon.tintColor;
            if (![label.textColor isEqual:it.label.textColor]) label.textColor = it.label.textColor;
        }
        return;
    }
    _twinAt = now;
    _twinSel = _selected;
    while (_twins.count < _items.count) {
        UIView *tw = [UIView new];
        tw.userInteractionEnabled = NO;
        UIView *pill = [UIView new];
        pill.layer.cornerCurve = kCACornerCurveContinuous;
        UIImageView *icon = [UIImageView new];
        UILabel *label = [UILabel new], *badge = [UILabel new];
        for (UIView *v in @[pill, icon, label, badge]) [tw addSubview:v];
        [host addSubview:tw];
        [_twins addObject:tw];
    }
    while (_twins.count > _items.count) { [_twins.lastObject removeFromSuperview]; [_twins removeLastObject]; }
    for (NSUInteger i = 0; i < _items.count; i++) {
        CLDM3Item *it = _items[i];
        UIView *tw = _twins[i];
        if (tw.superview != host) [host addSubview:tw];
        tw.hidden = it.hidden;
        if (it.hidden) continue;
        tw.bounds = it.bounds; tw.center = it.center; tw.transform = it.transform; tw.alpha = it.alpha;
        UIView *pill = tw.subviews[0];
        UIImageView *icon = (UIImageView *)tw.subviews[1];
        UILabel *label = (UILabel *)tw.subviews[2], *badge = (UILabel *)tw.subviews[3];
        // the «+» key and its accent edge
        pill.frame = it.pill.frame;
        pill.backgroundColor = it.pill.backgroundColor;
        pill.layer.cornerRadius = it.pill.layer.cornerRadius;
        pill.alpha = it.pill.alpha;
        pill.hidden = it.pill.hidden;
        CALayer *edge = nil, *myEdge = pill.layer.sublayers.firstObject;
        for (CALayer *l in it.pill.layer.sublayers) if ([l.name isEqualToString:@"cld.plusEdge"]) edge = l;
        if (edge) {
            if (!myEdge) { myEdge = [CALayer layer]; [pill.layer insertSublayer:myEdge atIndex:0]; }
            myEdge.frame = edge.frame; myEdge.cornerRadius = edge.cornerRadius; myEdge.backgroundColor = edge.backgroundColor;
            myEdge.zPosition = edge.zPosition; myEdge.hidden = edge.hidden;
        } else myEdge.hidden = YES;
        // the icon (the profile's picture in its shape)
        if (!CGRectEqualToRect(icon.frame, it.icon.frame)) icon.frame = it.icon.frame;
        if (icon.image != it.icon.image) icon.image = it.icon.image;
        if (![icon.tintColor isEqual:it.icon.tintColor]) icon.tintColor = it.icon.tintColor;
        icon.contentMode = it.icon.contentMode;
        icon.alpha = it.icon.alpha;
        icon.hidden = it.icon.hidden;
        CAShapeLayer *shape = [it.icon.layer.mask isKindOfClass:CAShapeLayer.class] ? (CAShapeLayer *)it.icon.layer.mask : nil;
        if (shape) {
            CAShapeLayer *mine = [icon.layer.mask isKindOfClass:CAShapeLayer.class] ? (CAShapeLayer *)icon.layer.mask : nil;
            if (!mine) { mine = [CAShapeLayer layer]; icon.layer.mask = mine; }
            mine.frame = shape.frame;
            if (mine.path != shape.path) mine.path = shape.path;
        } else if (icon.layer.mask) icon.layer.mask = nil;
        CLDCopyLabel(label, it.label);
        CLDCopyLabel(badge, it.badge);
        if (it.badge.superview && it.badge.superview != it) {   // 15.12: the badge lives on the bar, the twin is laid out as the tab
            badge.bounds = it.badge.bounds;
            badge.center = [it.badge.superview convertPoint:it.badge.center toView:it];
        }
    }
}
- (UIView *)lensView { return _barLens; }
// 2.1.117 (owner 09.12: «в месте где фон под таббаром убрали, более затемнение сделай, как и сверху там, чтобы всё красиво
// было, а не более светлая часть»): with the bar's backing gone the video runs to the screen's foot, and TikTok's shade at
// the top had nothing to answer it below. On the two video feeds (Главная, Друзья) a shade lies under the capsule: from
// 70 pt above it, clear, to half black at the foot — under the capsule, over the page.
// 2.1.127 (owner 10.12: «во «Входящих» подложка под таббаром есть почему-то»): a page TikTok ends above its bar (the inbox)
// left the strip under the bar showing the tab controller's own colour once the bar's backing was gone. That strip takes the
// page's colour; a page that runs under the bar (the feeds, the profile) needs none.
static const void *kUnderFillKey = &kUnderFillKey;
- (void)placeUnder {
    UITabBarController *tbc = CLDTabController(self.tabBar);
    UIView *host = tbc.view, *page = tbc.selectedViewController.view;
    UIView *fill = host ? objc_getAssociatedObject(host, kUnderFillKey) : nil;
    // 24.12: not without TikTok's own bar either: hidden by it, it left the strip on the page pushed over the tab
    BOOL want = host && page.window && self.window && !self.hidden && self.alpha > 0.01 && !self.tabBar.hidden && self.tabBar.alpha > 0.01;
    CGRect pf = want ? [page convertRect:page.bounds toView:host] : CGRectZero;
    CGFloat H = host.bounds.size.height;
    want = want && CGRectGetMaxY(pf) < H - 20 && CGRectGetMaxY(pf) > H * 0.5;
    UIColor *c = nil;
    for (UIView *v = page; want && v && !c; ) {
        CGFloat a = 0;
        if (v.backgroundColor && [v.backgroundColor getRed:NULL green:NULL blue:NULL alpha:&a] && a > 0.9) { c = v.backgroundColor; break; }
        UIView *big = nil;
        for (UIView *k in v.subviews) if (!k.hidden && k.bounds.size.width >= v.bounds.size.width * 0.9 && k.bounds.size.height > (big ? big.bounds.size.height : v.bounds.size.height * 0.5)) big = k;
        v = big;
    }
    UIView *barInHost = self.tabBar;
    while (barInHost.superview && barInHost.superview != host) barInHost = barInHost.superview;
    if (!want || !c || barInHost.superview != host) { fill.hidden = YES; return; }
    if (!fill) {
        fill = [UIView new];
        fill.userInteractionEnabled = NO;
        objc_setAssociatedObject(host, kUnderFillKey, fill, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        static int told;
        if (told++ < 2) CLDLog(@"m3 tabbar: the strip under the bar takes the page's colour (%@ ends %.0f pt above the foot)", NSStringFromClass(tbc.selectedViewController.class), H - CGRectGetMaxY(pf));
    }
    if (fill.superview != host || [host.subviews indexOfObject:fill] > [host.subviews indexOfObject:barInHost]) { [fill removeFromSuperview]; [host insertSubview:fill belowSubview:barInHost]; }
    CGRect f = CGRectMake(0, CGRectGetMaxY(pf), host.bounds.size.width, H - CGRectGetMaxY(pf));
    if (!CGRectEqualToRect(fill.frame, f)) fill.frame = f;
    if (![fill.backgroundColor isEqual:c]) fill.backgroundColor = c;
    fill.hidden = NO;
}
- (void)placeUnderNow { @try { [self placeUnder]; } @catch (__unused NSException *e) {} }
- (void)placeFoot {
    [self placeUnderNow];
    UIView *host = self.superview;
    NSInteger role = _selected >= 0 && _selected < (NSInteger)_items.count ? CLDTabRoleOf(_items[_selected].source) : -1;
    BOOL want = host && self.window && CLDFullFeedOn() && !self.hidden && self.alpha > 0.01 && (role == 0 || role == 1) && !CLDM3FlatBar();
    if (!want) { _foot.hidden = YES; return; }
    if (!_foot) {
        _foot = [UIView new];
        _foot.userInteractionEnabled = NO;
        CAGradientLayer *g = [CAGradientLayer layer];
        // 2.1.127: one shade under the capsule, as deep as TikTok's own (was half black, and 2.1.126 laid a second one)
        g.colors = @[(id)[UIColor colorWithWhite:0 alpha:0].CGColor, (id)[UIColor colorWithWhite:0 alpha:0.12].CGColor,
                     (id)[UIColor colorWithWhite:0 alpha:0.28].CGColor];
        g.locations = @[@0, @0.45, @1];
        [_foot.layer addSublayer:g];
    }
    NSUInteger mine = [host.subviews indexOfObject:self], its = [host.subviews indexOfObject:_foot];
    if (_foot.superview != host || its == NSNotFound || its > mine) { [_foot removeFromSuperview]; [host insertSubview:_foot belowSubview:self]; }
    CGFloat top = MAX(0, CGRectGetMinY(self.frame) - 70);
    CGRect f = CGRectMake(0, top, host.bounds.size.width, MAX(0, host.bounds.size.height - top));
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (!CGRectEqualToRect(_foot.frame, f)) { _foot.frame = f; _foot.layer.sublayers.firstObject.frame = _foot.bounds; }
    [CATransaction commit];
    _foot.hidden = NO;
    _foot.alpha = self.alpha;
}
- (void)setHidden:(BOOL)hidden {
    [super setHidden:hidden];
    _native.hidden = hidden;
    if (hidden) _barLens.hidden = YES; else [self placeLens];
    [self placeFoot];
}
- (void)setAlpha:(CGFloat)alpha {
    [super setAlpha:alpha];
    _native.alpha = alpha;
    [self placeFoot];
    // 2.1.16: the lens comes back with the bar's own alpha
    if (_barLens) { _barLens.fade = self.hidden ? 0 : alpha; if (alpha > 0.01) [self placeLens]; else _barLens.hidden = YES; }
}
- (void)removeFromSuperview {
    [_native removeFromSuperview];
    [_barLens removeFromSuperview];
    [_foot removeFromSuperview];
    [super removeFromSuperview];
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (!self.window) {
        // off screen mid-trip or mid-hold: it comes back resting, never as a lens left hanging
        _barLens.hidden = YES; [_dropLink invalidate]; _dropLink = nil;
        _mHeld = NO; _tActive = NO; _mHold = 0;
        [self cutLens:CGRectNull];
        [self carryDown];
    } else [self placeLens];
    [self didMoveToWindowForWorth];
}
// The tab under the drop is lit; the colour follows the drop as it slides (the reference's «lift»).
- (void)paintGlyphs {
    if (!_quietC || !_litC || CLDNativeGlass()) return;
    CGFloat slot = MAX(1, [self slotWidth]);
    for (CLDM3Item *it in _items) {
        if (it.hidden || it.plus) continue;
        CGFloat lift = isnan(_mx) ? 0 : MAX(0, 1 - fabs(CGRectGetMidX(it.frame) - _mx) / slot);
        lift = round(lift * 20) / 20;
        UIColor *c = CLDBlendColor(_quietC, _litC, lift);
        if (!it.avatar && ![it.icon.tintColor isEqual:c]) it.icon.tintColor = c;
        if (![it.label.textColor isEqual:c]) it.label.textColor = c;
    }
}

static UIColor *CLDBlendColor(UIColor *a, UIColor *b, CGFloat t) {
    if (t <= 0) return a;
    if (t >= 1) return b;
    CGFloat r1 = 0, g1 = 0, b1 = 0, a1 = 1, r2 = 0, g2 = 0, b2 = 0, a2 = 1;
    if (![a getRed:&r1 green:&g1 blue:&b1 alpha:&a1] || ![b getRed:&r2 green:&g2 blue:&b2 alpha:&a2]) return t < 0.5 ? a : b;
    return [UIColor colorWithRed:r1 + (r2 - r1) * t green:g1 + (g2 - g1) * t blue:b1 + (b2 - b1) * t alpha:a1 + (a2 - a1) * t];
}

- (void)startTrip {
    if (CLDNativeGlass()) return;
    // 2.1.117 (owner 09.12: «капля вообще никак в маргит»): the reference's drop does not grow into the lens on a tap — only a
    // finger holds it up; a tapped tab gets the resting drop sliding over (settleDrop: 90 ms easing, no clock, no lens). The
    // trip of 2.1.44 (lens up, a timed slide, down) is gone; the drop eases as in dropTick.
    if (CLDBarDesign() == 1) { [self kickDrop]; return; }
    if (CLDBarDesign() != 1 || isnan(_mx) || _mHeld || !self.window) return;
    _tActive = YES;
    _tStart = CACurrentMediaTime();
    _tFrom = _mx;
    _tHold0 = _mHold;
    [self kickDrop];
}
- (void)kickDrop {
    if (CLDBarDesign() != 1 || CLDNativeGlass() || !self.window) return;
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
    _mHeld = NO;
    _mHold = 0;
    _tActive = NO;
    _lifted = NO; _liftV = 0; _flexOn = NO; _seg.on = NO;
    _flex = (CLDLensFlex){ 1, 1, 0 }; _flexV = (CLDLensFlex){ 0, 0, 0 };
    _motion = (CLDLensMotion){ 0 };
    if (CLDBarDesign() != 1) { _barLens.hidden = YES; [self cutLens:CGRectNull]; }
    [self styleLayout];
}

// 2.1.131 (owner 11.12, Telegram-iOS's lens): frame by frame — the drop follows a held finger at once, otherwise it moves
// to the open tab along Telegram's curve (0.4 s, keeping the speed it had); it lifts on a critically damped spring of
// 0.25 s and stays up at least 0.22 s; from the lift until it is down again it squashes and stretches with its speeding
// up (the flex), then settles back.
- (CGFloat)fingerSpeed:(CFTimeInterval)now {
    if (_fingerN < 2) return 0;
    int last = (_fingerN - 1) % 8, first = last;
    for (int i = 1; i < MIN(_fingerN, 8); i++) {
        int k = (_fingerN - 1 - i) % 8;
        if (now - _fingerT[k] > 0.1) break;
        first = k;
    }
    double span = _fingerT[last] - _fingerT[first];
    if (now - _fingerT[last] > 0.05 || span < 0.03) return 0;
    return (_fingerX[last] - _fingerX[first]) / (CGFloat)span;
}
- (void)noteFinger:(CGFloat)x at:(CFTimeInterval)t {
    int k = _fingerN % 8;
    _fingerT[k] = t; _fingerX[k] = x;
    _fingerN++;
}
- (void)dropTick:(CADisplayLink *)l {
    if (!self.window || CLDBarDesign() != 1) { [self endDrop]; return; }
    CFTimeInterval now = CACurrentMediaTime();
    double dt = _mTickAt > 0 ? MIN(0.064, MAX(0.001, now - _mTickAt)) : 1.0 / 120;
    _mTickAt = now;
    // a drag whose finger went away without an end or a cancel does not stay held (4 s)
    if (_mHeld && now - _mTouchedAt > 4.0) _mHeld = NO;
    CLDM3Item *sel = [self selectedItem];
    if (_mHeld && _mMoved) {
        _mx = [self clampToTabs:_mStartMid + (_mDragX - _mDownX)];
        _seg.on = NO;
    } else {
        CGFloat goal = _mHeld ? _mStartMid : sel ? CGRectGetMidX(sel.frame) : _mx;
        if (isnan(_mx)) _mx = goal;
        if (isnan(goal)) { [self endDrop]; return; }
        if (!_seg.on || fabs(_segGoal - goal) > 0.5) {
            CGFloat v0 = _seg.on ? CLDLensSegVel(&_seg, now) : [self fingerSpeed:now];
            v0 = MAX(-3000, MIN(3000, v0));
            _seg = CLDLensSegMake(_mx, goal, now, fabs(goal - _mx) > 0.5 ? kLensMove : 0, v0);
            _segGoal = goal;
        }
        _mx = CLDLensSegAt(&_seg, now);
    }
    if (!_mHeld && _lifted && now - _liftAt >= kLensHang) _lifted = NO;
    {   // the lift: a spring of response 0.25 s, damping 1
        CGFloat target = (_mHeld || _lifted) ? 1 : 0;
        CGFloat k = (CGFloat)pow(2 * M_PI / kLensLiftResponse, 2), c = (CGFloat)(4 * M_PI / kLensLiftResponse);
        double left = dt;
        while (left > 0) { double st = MIN(left, 1.0 / 480); left -= st; CLDSpringStep(&_mHold, &_liftV, target, k, c, (CGFloat)st); }
        _mHold = MIN(1, MAX(0, _mHold));
    }
    CGRect lens = CGRectInset([self restRectAt:_mx], -kLensWider * _mHold, -kLensTaller * _mHold);
    if (_flexOn) CLDLensMotionAdd(&_motion, _mx, now);
    CLDLensFlex goalFlex = _flexOn ? CLDLensFlexTarget(lens.size, _motion.vel, _motion.acc) : (CLDLensFlex){ 1, 1, 0 };
    CLDLensFlexStep(&_flex, &_flexV, goalFlex, lens.size, _flexOn, dt);
    if (_flexOn && !_mHeld && !_lifted && _mHold < 0.005) { _flexOn = NO; _motion = (CLDLensMotion){ 0 }; }   // down: the flex settles
    BOOL moving = _mHeld || _lifted || _mHold > 0.002 || (_seg.on && now < _seg.start + _seg.dur) || _flexOn || !CLDLensFlexSettled(_flex, _flexV);
    if (!moving) {
        _mHold = 0; _liftV = 0;
        _flex = (CLDLensFlex){ 1, 1, 0 }; _flexV = (CLDLensFlex){ 0, 0, 0 };
        if (sel) _mx = CGRectGetMidX(sel.frame);
    }
    [self placeRestDrop];   // and the lens over it
    [self paintGlyphs];
    if (!moving) { [_dropLink invalidate]; _dropLink = nil; }
}

- (void)pressed:(UILongPressGestureRecognizer *)g {
    if (CLDBarDesign() != 1) return;
    CGPoint p = [g locationInView:self];
    CGRect b = self.bounds;
    CFTimeInterval now = CACurrentMediaTime();
    _mTouchedAt = now;
    switch (g.state) {
        case UIGestureRecognizerStateBegan: {
            CLDM3Item *it = [self itemAtX:p.x];
            if (!it || it.plus) return;
            _mFrom = it;
            _tActive = NO;
            _mHeld = YES; _mMoved = NO;
            _mDragX = _mDownX = p.x;
            _mStartMid = CGRectGetMidX(it.frame);
            if (isnan(_mx)) { CLDM3Item *sel = [self selectedItem]; _mx = sel ? CGRectGetMidX(sel.frame) : _mStartMid; }
            _lifted = YES; _liftAt = now;
            if (!_flexOn) { _flexOn = YES; _motion = (CLDLensMotion){ 0 }; }
            _fingerN = 0;
            [self noteFinger:p.x at:now];
            _seg.on = NO;   // the drop sets off to the touched tab from where it is (the tick plans the move)
            [self kickDrop];
            {   // once a minute at most, for the developer report
                static CFTimeInterval said;
                if (now - said > 60) { said = now; CLDLog(@"lg drop: lifted on tab %ld (open %ld)", (long)[_items indexOfObject:it], (long)_selected); }
            }
            break;
        }
        case UIGestureRecognizerStateChanged:
            if (!_mHeld) return;
            if (!_mMoved && fabs(p.x - _mDownX) > 8) {   // the system's touch slop: from here the drop is under the finger
                _mMoved = YES;
                _mStartMid = _mx - (p.x - _mDownX);
            }
            _mDragX = MAX(CGRectGetMinX(b), MIN(CGRectGetMaxX(b), p.x));   // to the bar's very ends
            [self noteFinger:p.x at:now];
            [self kickDrop];
            break;
        case UIGestureRecognizerStateEnded: {
            if (!_mHeld) return;
            _mHeld = NO;
            CLDM3Item *over = _mMoved ? ([self itemAtX:_mDragX] ?: [self tabNearX:_mx]) : _mFrom, *from = _mFrom;
            _seg.on = NO;
            [self kickDrop];
            if (!over || over.plus) over = nil;
            if (over) { _fromDrop = YES; [self tapped:over]; _fromDrop = NO; }
            else if (!_mMoved && from) [self tapped:from];
            break;
        }
        default:
            _mHeld = NO;
            _seg.on = NO;
            [self kickDrop];
            break;
    }
}

#pragma mark Nothing: the tile under the finger

// 24.12 (Saved 338145). Liquid Glass's drop could be taken and slid along the bar; in Nothing a finger moving over the tabs did
// nothing at all. Now the ink tile leaves its tab, narrows to one place and goes under the finger; the titles are away
// meanwhile, so all tabs are equally wide and nothing moves under the hand. Let go, the tab under it opens; over «+», or
// when the touch is taken away, the tile goes home. A plain tap is as before. No glass, no swell: Nothing's tile is flat.
- (void)carried:(UIPanGestureRecognizer *)g {
    CGFloat x = MIN(CGRectGetMaxX(self.bounds), MAX(0, [g locationInView:self].x));
    switch (g.state) {
        case UIGestureRecognizerStateBegan: {
            CLDM3Item *sel = [self selectedItem];
            if (!sel || CLDBarDesign() != 2) return;
            if (!_carryTile) {
                _carryTile = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 100, 40)];
                _carryTile.userInteractionEnabled = NO;
                _carryTile.layer.cornerCurve = kCACornerCurveContinuous;
                UIView *dot = [[UIView alloc] initWithFrame:CGRectMake(88, 6, 5, 5)];   // Nothing's red dot, 12 from the tile's end
                dot.layer.cornerRadius = 2.5;
                dot.tag = 4242;
                dot.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
                [_carryTile addSubview:dot];
            }
            UIView *from = _carryUp ? _carryTile : sel;   // one still on its way is taken where it is
            CGRect at = (from.layer.presentationLayer ?: from.layer).frame;
            _carryTurn++;
            [_carryTile.layer removeAllAnimations];
            if (_carryTile.superview != _content) [_content insertSubview:_carryTile atIndex:0];
            [UIView performWithoutAnimation:^{
                self->_carryTile.frame = at;
                self->_carryTile.backgroundColor = sel.pill.backgroundColor;
                self->_carryTile.layer.cornerRadius = MIN(14, at.size.height / 2);
                [self->_carryTile viewWithTag:4242].backgroundColor = CLDTheme.shared.nothingRed;
                self->_carryTile.hidden = NO;
            }];
            [sel.pill.layer removeAllAnimations];
            sel.pill.alpha = 0;
            _carryUp = _carrying = YES;
            _carryLanding = _carryCaught = NO;
            _carryMid = CGRectGetMidX(at);
            _carryW = at.size.width;
            _carryX = x;
            _carryOver = sel;
            _carryTick = [UISelectionFeedbackGenerator new];
            [_carryTick prepare];
            [UIView animateWithDuration:UIAccessibilityIsReduceMotionEnabled() ? 0 : 0.25 delay:0
                                options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                             animations:^{ [self layoutItems]; sel.label.alpha = 0; } completion:nil];
            if (!_carryLink) {
                _carryAt = 0;
                _carryLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(carryStep:)];
                if (@available(iOS 15.0, *)) _carryLink.preferredFrameRateRange = CAFrameRateRangeMake(60, 120, 120);
                [_carryLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
            }
            break;
        }
        case UIGestureRecognizerStateChanged:
            _carryX = x;
            break;
        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled:
        case UIGestureRecognizerStateFailed: {
            if (!_carrying) return;
            CLDM3Item *over = g.state == UIGestureRecognizerStateEnded ? ([self itemAtX:x] ?: [self tabNearX:x]) : nil;
            _carrying = NO;
            _carryTick = nil;
            if (over && !over.plus && over != [self selectedItem]) { _fromDrop = YES; [self tapped:over]; _fromDrop = NO; }
            if (_carryUp && !_carryLanding) [self carryHome];   // its own tab, «+», or a tab that did not open
            break;
        }
        default: break;
    }
}
- (void)carryStep:(CADisplayLink *)l {
    if (!_carryUp || !self.window || CLDBarDesign() != 2) { [self carryDown]; return; }
    CFTimeInterval now = CACurrentMediaTime();
    double dt = _carryAt > 0 ? MIN(0.064, MAX(0.001, now - _carryAt)) : 1.0 / 120;
    _carryAt = now;
    if (_carrying) {
        CGFloat to = [self clampToTabs:_carryX], w = MAX(20, [self slotWidth] - 4);
        if (fabs(to - _carryMid) < 4) _carryCaught = YES;   // from another tab it comes over softly, then stays with the finger
        _carryMid += (to - _carryMid) * (CGFloat)(1 - exp(-dt / (_carryCaught ? 0.03 : 0.08)));
        _carryW += (w - _carryW) * (CGFloat)(1 - exp(-dt / 0.08));
        [UIView performWithoutAnimation:^{
            CGFloat h = MAX(20, self.bounds.size.height - 8);
            self->_carryTile.frame = CGRectMake(self->_carryMid - self->_carryW / 2, CGRectGetMidY(self.bounds) - h / 2, self->_carryW, h);
        }];
        CLDM3Item *over = [self tabNearX:_carryMid];
        if (over && over != _carryOver) {
            if (_carryCaught) { [_carryTick selectionChanged]; [_carryTick prepare]; }
            _carryOver = over;
        }
    }
    [self paintCarry];
}
// An icon turns to the paper's colour as the tile's edge passes over it.
- (void)paintCarry {
    if (!_carryQuiet || !_carryLit) return;
    CGRect tile = (_carryTile.layer.presentationLayer ?: _carryTile.layer).frame;
    for (CLDM3Item *it in _items) {
        if (it.hidden || it.plus || it.avatar) continue;
        CGFloat mid = (it.layer.presentationLayer ?: it.layer).frame.origin.x + CGRectGetMidX((it.icon.layer.presentationLayer ?: it.icon.layer).frame);
        CGFloat on = _carryUp ? (tile.size.width / 2 - fabs(mid - CGRectGetMidX(tile))) / 20 + 0.5 : it == [self selectedItem] ? 1 : 0;
        on = round(MIN(1, MAX(0, on)) * 20) / 20;
        UIColor *c = CLDBlendColor(_carryQuiet, _carryLit, on);
        if (![it.icon.tintColor isEqual:c]) it.icon.tintColor = c;
    }
}
- (UIViewPropertyAnimator *)carryRide {   // the bar's own way of opening a tab: 350 ms on (0.2, 0, 0, 1)
    UICubicTimingParameters *ease = [[UICubicTimingParameters alloc] initWithControlPoint1:CGPointMake(0.2, 0) controlPoint2:CGPointMake(0, 1)];
    UIViewPropertyAnimator *a = [[UIViewPropertyAnimator alloc] initWithDuration:UIAccessibilityIsReduceMotionEnabled() ? 0.01 : 0.35 timingParameters:ease];
    a.userInteractionEnabled = YES;
    return a;
}
- (void)carryHome {
    CLDM3Item *sel = [self selectedItem];
    if (!sel) { [self carryDown]; return; }
    _carryLanding = YES;
    NSUInteger turn = ++_carryTurn;
    UIViewPropertyAnimator *move = [self carryRide];
    [move addAnimations:^{ [self layoutItems]; self->_carryTile.frame = sel.frame; sel.label.alpha = 1; }];
    [move addCompletion:^(__unused UIViewAnimatingPosition p) { if (turn == self->_carryTurn) [self carryDown]; }];
    [move startAnimation];
}
- (void)carryDown {   // the tab has its own tile again
    if (!_carryUp) return;
    _carryUp = _carrying = _carryLanding = NO;
    _carryTurn++;
    [_carryLink invalidate];
    _carryLink = nil;
    [_carryTile.layer removeAllAnimations];
    _carryTile.hidden = YES;
    if (CLDBarDesign() != 2) return;
    [UIView performWithoutAnimation:^{ [self showSelection]; }];
    [self paintCarry];
    [self setNeedsLayout];
}

// 24.12 (Saved 337741: «убери эффект волны при нажатии, сделай пружинный эффект, если включена эта функция»): with «Желейные
// кнопки» on, a tab of the Material 3 bar gives under the finger and springs back, as TikTok's own buttons do (CLDMotionFX.x)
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
    it.badge.userInteractionEnabled = NO;
    it.badge.layer.zPosition = 10;
    it.clipsToBounds = YES;   // a shrinking tab cuts its title off, as in the reference
    // 15.12 (owner, Saved 324997: «при открытой вкладке профиля обрезается количество сообщений в таббаре»): the unread
    // badge sat inside the tab, so a tab squeezed by the wide profile tab cut the count off with its title. It lives on the
    // bar now (sync adds it beside its tab) and is placed over the icon's corner from the tab's frame.
    for (UIView *v in @[it.pill, it.icon, it.label]) [it addSubview:v];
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
    return v == self || v == _content ? nil : v;
}

void CLDFXLetGo(UIControl *c);                           // CLDMotionFX.x
BOOL CLDMusicTabOpen(void);                              // CLDMusicHub.m (2.1.87)
void CLDMusicHubOpen(UIViewController *host);
void CLDMusicTabShow(UIView *bar, UIView *capsule);
void CLDMusicTabHide(void);
void CLDMusicTabKeep(void);
static CFTimeInterval gMusicOpenedAt;
// the tab TikTok shows under the music page: its last one (the profile; never a feed, so no video plays under it); signed
// out, the music tab's own (TikTok would ask to sign in on the profile)
// 24.12 (Saved 337160, 337162: «при нажатии на кнопку музыка иногда в друзья кидает»): in the first seconds after the start the
// account is not known yet. The page was then laid over «Друзья», and when the account came the bar took that tab for a move of
// TikTok's own and closed the page. An account that was there at the last start counts, and the tab chosen at the opening stays
// the one under the page until it closes.
static NSInteger gMusicOver = -1;
- (NSInteger)musicUnder {
    static NSString *const kHad = @"skytok.hadAccount";
    static int had = -1;
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    if (had < 0) had = [d boolForKey:kHad];
    if (CLDRegistry.shared.currentUID.length) { if (!had) { had = 1; [d setBool:YES forKey:kHad]; } }
    else if (!had) return [self musicIndex];
    for (NSInteger i = (NSInteger)_items.count - 1; i >= 0; i--) if (!_items[(NSUInteger)i].plus && !_items[(NSUInteger)i].music) return i;
    return -1;
}
- (NSInteger)musicIndex {
    for (NSUInteger i = 0; i < _items.count; i++) if (_items[i].music) return (NSInteger)i;
    return -1;
}
- (void)tapped:(CLDM3Item *)it {
    UIView *src = it.source;
    if (!src) return;
    if (CLDM3FlatBar()) CLDFXLetGo(it);   // 24.12: springs back now, not after TikTok has built the next tab
    // 2.1.87 (owner: «вкладка музыки… повтори все 1 в 1», the reference's): the music page is a tab of its own — TikTok goes to
    // its last tab, the page lies over it under the bar, the bar shows «Музыка» chosen
    NSArray<UIView *> *btnsNow = self.tabBar ? CLDTabButtons(self.tabBar) : nil;
    if (it.music) {
        [[UISelectionFeedbackGenerator new] selectionChanged];
        if (CLDMusicTabOpen()) { CLDMusicTabShow(self.tabBar, self); return; }   // again: back to its top
        NSInteger under = [self musicUnder], cur = btnsNow.count ? [self selectionIn:btnsNow] : -1;
        if (under >= 0 && cur != under && _items[(NSUInteger)under].source) CLDTabTap(_items[(NSUInteger)under].source);
        gMusicOpenedAt = CACurrentMediaTime();
        gMusicOver = under;
        CLDMusicTabShow(self.tabBar, self);
        if (!CLDMusicTabOpen()) {   // no place under the bar: over whatever is open, as before
            UIViewController *top = self.window.rootViewController;
            while (top.presentedViewController) top = top.presentedViewController;
            CLDMusicHubOpen(top);
            return;
        }
        NSInteger m = (NSInteger)[_items indexOfObject:it];
        if (CLDMusicTabOpen() && m != NSNotFound && m != _selected && _selected >= 0) {
            NSInteger old = _selected;
            _pickedAt = CACurrentMediaTime();
            _flatRideEnd = _pickedAt + kFlatOpening;
            _selected = m;
            if (btnsNow.count == _items.count) [self fill:btnsNow];
            [self switchFrom:old];
        }
        return;
    }
    if (CLDMusicTabOpen() && !it.plus) {
        CLDMusicTabHide();
        NSInteger at = (NSInteger)[_items indexOfObject:it], cur = btnsNow.count ? [self selectionIn:btnsNow] : -1;
        if (at != NSNotFound && at == cur) {   // the tab already under the page: only the bar moves
            [[UISelectionFeedbackGenerator new] selectionChanged];
            NSInteger old = _selected;
            _pickedAt = CACurrentMediaTime();
            _flatRideEnd = _pickedAt + kFlatOpening;
            _selected = at;
            if (btnsNow.count == _items.count) [self fill:btnsNow];
            [self switchFrom:old];
            return;
        }
    }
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
        if (CLDM3FlatBar()) { CLDTabTap(src); return; }   // 23.12: the reference's Material 3 bar does not move on a second tap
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
        _pickedAt = CACurrentMediaTime();
        _flatRideEnd = _pickedAt + kFlatOpening;
        _selected = idx;   // gLastSelected stays: a bar TikTok re-creates now still animates old → new
        NSArray<UIView *> *btns = self.tabBar ? CLDTabButtons(self.tabBar) : nil;
        if (btns.count == _items.count) [self fill:btns];
        [self switchFrom:old];
    }
    NSInteger dsn = CLDBarDesign();
    // 2.1.39 (owner: «при переходе между вкладками текст и картинки на таббаре трясутся»): with Liquid Glass the tapped tab
    // shrank to 0.9 and came back on a bouncy spring (damping 0.5) while TikTok laid the bar out under it. Neither Telegram
    // nor the reference moves a tab on a tap: only the drop goes over.
    // 23.12: nor does the reference's Material 3 bar: only its indicator opens
    if (CLDM3FlatBar() || _carryLanding) [CATransaction flush];   // 23.12: the indicator sets off now, not after TikTok has built the next tab
    if (dsn == 1 || CLDM3FlatBar() || _fromDrop) { if (it.plus) CLDPlusTap(src); else CLDTabTap(src);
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
    while (_items.count < btns.count) { CLDM3Item *it = [self makeItem]; [_content addSubview:it]; [_content addSubview:it.badge]; [_items addObject:it]; }
    while (_items.count > btns.count) { [_items.lastObject.badge removeFromSuperview]; [_items.lastObject removeFromSuperview]; [_items removeLastObject]; }

    NSInteger sel = [self selectionIn:btns];
    if (sel < 0) for (NSUInteger i = 0; i < btns.count; i++)
        if ([btns[i] isKindOfClass:UIControl.class] && ((UIControl *)btns[i]).isSelected) sel = (NSInteger)i;
    if (sel < 0) sel = _selected >= 0 ? _selected : 0;
    // 2.1.87: while the music page is open the bar keeps «Музыка»; TikTok going to another tab by itself closes the page
    if (CLDMusicTabOpen()) {
        NSInteger m = [self musicIndex];
        if (m >= 0 && (sel == gMusicOver || sel == [self musicUnder] || CACurrentMediaTime() - gMusicOpenedAt < 2)) { sel = m; CLDMusicTabKeep(); }
        else CLDMusicTabHide();
    }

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
            // 2.1.45 (owner: «при переключении вкладок на стеклянном таббаре на секунду пропадает иконка выбранной вкладки»):
            // right after a tap TikTok still reports the tab it is leaving; the bar went back to it and over again (the open
            // tab's icon blinked, the drop made a second trip). Its report is believed again 0.8 s after the tap.
            if (CACurrentMediaTime() - s->_pickedAt < 0.8) {
                __weak CLDM3TabBar *again = s;
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.85 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [again sync:YES]; });
                return;
            }
            NSInteger old = s->_selected;
            s->_selected = cur;
            gLastSelected = cur;
            s->_flatRideEnd = CACurrentMediaTime() + kFlatOpening;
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
        if (first || resized || CLDM3FlatBar()) {   // the Material 3 bar's tabs keep their places: an eased relayout only ran under the opening pill
            [UIView performWithoutAnimation:^{ [self layoutItems]; [self showSelection]; }];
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
        if (CLDM3FlatBar()) {   // 23.12: at once; one on its way there is left to arrive
            if (it.goal != (on ? 1 : 0)) { [self flatHalt:it]; it.open = it.goal = on ? 1 : 0; }
            it.label.alpha = 1;
            [self flatOpen:it];
            continue;
        }
        BOOL glass = CLDBarDesign() == 1;   // Liquid Glass: every title shows, the pill is the bar's own (_selPill)
        it.pill.alpha = on && !glass && !_carryUp ? 1 : 0;   // 24.12: Nothing's tile is under the finger
        it.label.alpha = (on && !_carrying) || glass ? 1 : 0;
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
    for (NSUInteger i = 0; i < btns.count; i++) if (CLDTabRoleOf(btns[i]) == role) return (NSInteger)i;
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

- (void)flatToneIn:(CFTimeInterval)wait {
    if (_flatToneDue) return;
    _flatToneDue = YES;
    __weak typeof(self) ws = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((wait + 0.02) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        CLDM3TabBar *s = ws;
        if (!s) return;
        s->_flatToneDue = NO;
        NSArray<UIView *> *btns = s.tabBar ? CLDTabButtons(s.tabBar) : nil;
        if (CLDM3FlatBar() && btns.count == s->_items.count) [s fill:btns];
    });
}
// Contents of every item for the current selection; _sig sums up what was drawn, so a
// layout pass with nothing new skips the relayout.
- (void)fill:(NSArray<UIView *> *)btns {
    NSInteger sel = _selected;
    NSInteger design = CLDBarDesign();
    [self buildStyle];
    CLDTheme *th = CLDTheme.shared;
    UIColor *iconC = CLDTone(0.06, 0.82), *labelC = CLDTone(0.05, 0.95), *selIconC = labelC, *pillC = CLDTone(0.22, 0.32);
    BOOL flat = design == 0 && CLDM3FlatBar();
    UIColor *flatSel = nil;   // 22.12: the Material 3 bar's open title (onSurface)
    if (design == 1) {
        // Liquid Glass (2.1.6, owner: «к нему не должен применяться акцент», «в светлой теме в профиле просто не видно
        // текст»): no accent anywhere. Over the video feeds the glass is dark with white glyphs; on the other tabs it
        // follows TikTok's theme, so a light profile gets light glass with dark glyphs.
        NSInteger selRole = sel >= 0 && sel < (NSInteger)btns.count ? CLDTabRoleOf(btns[sel]) : 0;
        BOOL light = selRole != 0 && selRole != 1 && self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleLight;
        if (light != _glassLight || !_selPill.backgroundColor) {
            _glassLight = light;
            _glassBG.overrideUserInterfaceStyle = light ? UIUserInterfaceStyleLight : UIUserInterfaceStyleDark;
            if (_glassBG && !CLDTheme.hasNativeGlass)
                _glassBG.effect = [UIBlurEffect effectWithStyle:light ? UIBlurEffectStyleSystemUltraThinMaterialLight : UIBlurEffectStyleSystemUltraThinMaterialDark];
            // 2.1.12 (the reference's look): a faint tint over the live blur, the resting drop a little lighter (darker on light).
            // 2.1.37: Telegram tints its glass with the page's colour; lighter here, so the blur under it shows
            // 2.1.38: the reference's tint — the surface's colour (the page mixed 7 % toward the ink) at 0x2E (18 %)
            // 2.1.39: exactly the reference's surface (the page 7 % toward the ink: white 0.93 on light, 0.07 on dark) at 0x2E
            // live, 0x18 plain (2.1.41)
            [self applyMaterial];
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
        // 22.12 (~/Загрузки … таббары/nt.png): the page's black (white on light) in a 1.6 pt rim of the ink, the icons in the
        // ink itself, not greyed
        self.backgroundColor = light ? [UIColor colorWithWhite:0.98 alpha:0.97] : [UIColor colorWithWhite:0 alpha:0.96];
        self.layer.borderWidth = 1.6;
        self.layer.borderColor = th.textPrimary.CGColor;
        UIColor *ink = th.textPrimary;
        iconC = [ink colorWithAlphaComponent:0.92]; labelC = th.bg; selIconC = th.bg; pillC = ink;
    } else if (flat) {
        // 23.12 (owner: «новый мд3 таббар с эталона … 1в1»): the reference's own tones (Design.m3SurfaceContainer,
        // m3TonalContainer, m3OnTonalContainer, m3OnSurface, m3OnSurfaceVariant), not the ones read off a video. Dark over the
        // video feeds; elsewhere TikTok's own theme.
        NSInteger selRole = sel >= 0 && sel < (NSInteger)btns.count ? CLDTabRoleOf(btns[sel]) : 0;
        if (sel >= 0 && sel < (NSInteger)_items.count && _items[sel].music) selRole = 1;
        BOOL light = selRole != 0 && selRole != 1 && self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleLight;
        // 24.12 (the owner's recording, frame by frame): over a switch the bar keeps the tones of the page being left; the new
        // page's come when the tabs have arrived, and fade in. Both at once made every colour jump under the opening pill.
        CFTimeInterval left = _flatRideEnd - CACurrentMediaTime();
        if (_flatToned && light != _flatLight && left > 0) {
            light = _flatLight;
            [self flatToneIn:left];
        } else if (light != _flatLight) {
            if (_flatToned && self.window && !UIAccessibilityIsReduceMotionEnabled()) {
                CATransition *fade = [CATransition animation];
                fade.type = kCATransitionFade;
                fade.duration = 0.2;
                fade.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
                [self.layer addAnimation:fade forKey:@"cld.flatTone"];
            }
            _flatLight = light;
        }
        _flatToned = YES;
        UIColor *seed = CLDTheme.m3Seed;
        self.layer.borderWidth = 0;
        self.backgroundColor = [CLDTheme m3Tone:seed chroma:light ? 5 : 7 turn:0 tone:light ? 94 : 14];
        pillC = [CLDTheme m3Tone:seed chroma:18 turn:0 tone:light ? 88 : 28];
        selIconC = [CLDTheme m3Tone:seed chroma:light ? 24 : 16 turn:0 tone:light ? 18 : 90];
        iconC = [CLDTheme m3Tone:seed chroma:10 turn:0 tone:light ? 34 : 74];
        labelC = iconC;
        flatSel = [CLDTheme m3Tone:seed chroma:6 turn:0 tone:light ? 12 : 90];
    } else {
        // 24.12 (Saved 337357: «убери обводку в табаре … больше дизайна material 3»): a Material 3 container is told apart by its
        // tone and its shadow, it has no outline
        self.layer.borderWidth = 0;
        self.backgroundColor = CLDAdaptiveTone(0.2, 0.92) ?: CLDTone(0.20, 0.17);
    }
    // 19.12: the reference's «Выбранная вкладка» / «Значки навигации» colours, when picked for this theme
    {
        BOOL darkNow = self.traitCollection.userInterfaceStyle != UIUserInterfaceStyleLight;
        UIColor *roleSel = CLDRoleColor(@"selected_tab", darkNow), *roleNav = CLDRoleColor(@"nav_icon", darkNow);
        if (roleSel) { selIconC = roleSel; _litC = roleSel; }
        if (roleNav) { iconC = roleNav; labelC = roleNav; _quietC = roleNav; }
        if (roleSel && flat) flatSel = roleSel;
    }
    if (flat) { _flatQuiet = iconC; _flatInk = selIconC; _flatWord = flatSel; }
    if (design == 2) { _carryQuiet = iconC; _carryLit = selIconC; }
    NSArray *outline = @[@"house", @"person.2", @"envelope", @"person", @"bag", @"magnifyingglass"];
    NSArray *filled = @[@"house.fill", @"person.2.fill", @"envelope.fill", @"person.fill", @"bag.fill", @"magnifyingglass"];
    NSMutableString *sig = [NSMutableString stringWithFormat:@"%ld|%p|%.3f|%@|d%ld%d%d%d%d|%@%@", (long)sel, (__bridge void *)gAvatar, CLDAccentHue(), CLDAdaptiveColor(), (long)design, th.nothingLight, _glassLight, flat, _flatLight,
                            CLDRoleColor(@"selected_tab", self.traitCollection.userInterfaceStyle != UIUserInterfaceStyleLight), CLDRoleColor(@"nav_icon", self.traitCollection.userInterfaceStyle != UIUserInterfaceStyleLight)];
    // 2.1.95 (owner: «если вкладка профиль выбрана, у аватарки обводка цвета акцента, из эталона»): the reference rings the
    // avatar in the selected glyphs' colour — the accent on the glass bar; on Material 3 the accent itself (the pill is its container)
    _ringC = design == 0 ? CLDTheme.shared.accentBright : selIconC;
    for (NSUInteger i = 0; i < btns.count && i < _items.count; i++) {
        CLDM3Item *it = _items[i];
        UIView *b = btns[i];
        it.source = b;
        NSString *title = CLDTabTitle(b);
        it.plus = CLDIsPlus(b, title);
        it.userInteractionEnabled = !it.plus;   // TikTok's own "+" lies on top of it (see the bar hook)
        NSInteger role = CLDTabRoleOf(b);
        it.avatar = role == 3 && gAvatar;
        // 2.1.74 (owner: «заменить кнопку «Друзья» в таббаре на кнопку музыки», photo 1): the friends tab opens the player
        // 2.1.78 (owner: «принудительно вместо второй кнопки в таббаре ставь музыку»): always the second tab, whatever it is
        // 24.12 (the chat, three times: «как вместо музыки обратно вернуть кнопку друзья»): a switch, on as it was
        it.music = i == 1 && !it.plus && [CLDSettings.shared boolForKey:@"tabbar.musicSecond"];
        BOOL on = (NSInteger)i == sel && !it.plus;
        // Kept on every tab (a closing one fades it out); TikTok blanks the home title while
        // it refreshes — the last real title stays.
        // 2.1.1: while a re-tap settles, TikTok's momentary title («Обновить» / a spinner state) is not taken.
        if (CACurrentMediaTime() < _freezeUntil && it.label.text.length) title = it.label.text;
        CLDShowWords(it.label, it.plus ? nil : it.music ? CLDL(@"Музыка") : (title.length ? title : it.label.text));
        if (!it.plus) it.pill.backgroundColor = pillC;
        it.label.textColor = design == 1 ? (on ? selIconC : iconC) : flat ? (on ? flatSel : iconC) : labelC;
        // Liquid Glass: every tab keeps a small title under its icon (iOS 26 / the owner's video 1).
        // 2.1.39: one weight for every title (the reference): the open tab's title turning semibold changed its width and
        // the letters shifted at every switch
        UIFont *tf = design == 1 ? [UIFont systemFontOfSize:10.5 weight:UIFontWeightMedium] : [UIFont systemFontOfSize:13.5 weight:UIFontWeightSemibold];   // 2.1.89: 17 → the reference's 13
        // 22.12 (owner's video): 12 pt under the icon, the open tab's title bold, the others medium
        // 23.12: 11 while the row is lower than 54 (every iPhone's is 49), else 12
        if (flat) tf = CLDFlatFont([self flatRow] < 54 ? 11 : 12, it.open > 0.5 ? UIFontWeightBold : UIFontWeightMedium);
        if (![it.label.font isEqual:tf]) it.label.font = tf;
        it.label.adjustsFontSizeToFitWidth = !flat;   // the reference cuts a long title with «…», one size for the whole bar
        it.label.textAlignment = design == 1 || flat ? NSTextAlignmentCenter : NSTextAlignmentNatural;
        // 2.1.44: no shadows on the glass bar's glyphs (the reference has none; each shadow was drawn off screen again with
        // every change of the glyph's colour while the drop moved)
        BOOL glyphShadow = NO;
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
            CLDShowGlyph(it.icon, flat ? CLDFlatPlus() : CLDSymbol(@"plus", 22, UIImageSymbolWeightSemibold));
            // Liquid Glass: «+» is a solid key in the ink of the glyphs (white on dark glass, black on light).
            // 22.12 (lg.png): the glass bar's key is blue-grey #2E3B57 with a white plus, on light and dark glass alike
            it.icon.tintColor = design == 1 ? UIColor.whiteColor : design == 2 ? th.bg : CLDTone(0.60, 0.16);
            it.pill.backgroundColor = design == 1 ? [UIColor colorWithRed:0x2E / 255.0 green:0x3B / 255.0 blue:0x57 / 255.0 alpha:1]
                                    : design == 2 ? th.textPrimary : CLDTone(0.12, 0.94);
            if (flat) {   // 22.12 (owner's video): the key in the primary tone (dark 75, light 40), its plus on it
                UIColor *seed = CLDTheme.m3Seed;
                it.pill.backgroundColor = [CLDTheme m3Tone:seed chroma:_flatLight ? 46 : 42 turn:0 tone:_flatLight ? 38 : 80];   // m3Primary
                it.icon.tintColor = _flatLight ? UIColor.whiteColor : [CLDTheme m3Tone:seed chroma:32 turn:0 tone:14];           // m3OnPrimary
            }
            // 2.1.24: Liquid Glass — the reference's «+»: the key in the glyphs' ink with the accent showing at its two sides
            CALayer *edge = nil;
            for (CALayer *l in it.pill.layer.sublayers) if ([l.name isEqualToString:@"cld.plusEdge"]) edge = l;
            // 2.1.89: every design has the reference's key now (the accent at its two sides)
            if (YES) {
                if (!edge) { edge = [CALayer layer]; edge.name = @"cld.plusEdge"; [it.pill.layer insertSublayer:edge atIndex:0]; }
                CGFloat r = 0, g = 0, bl = 0, a = 1, ik = design == 1 ? (_glassLight ? 0 : 1) : th.nothingLight ? 0 : 1;
                [th.accentBright getRed:&r green:&g blue:&bl alpha:&a];
                edge.backgroundColor = [UIColor colorWithRed:r + (ik - r) * 0.4 green:g + (ik - g) * 0.4 blue:bl + (ik - bl) * 0.4 alpha:1].CGColor;
            } else [edge removeFromSuperlayer];
        } else if (it.avatar) {
            CLDShowGlyph(it.icon, gAvatar);
        } else if (it.music) {
            if (!flat) CLDShowGlyph(it.icon, CLDSymbol(@"music.note.list", 21, UIImageSymbolWeightRegular));   // flat: flatOpen: picks it
            it.icon.tintColor = design == 2 && on ? selIconC : iconC;   // 24.12: ink on Nothing's ink tile could not be seen
            if (flat) {   // 23.12: the reference's own glyph, filled while open
                it.flatOff = CLDTabGlyph(kTabMusicRole, NO, 24);
                it.flatOn = CLDTabGlyph(kTabMusicRole, YES, 24);
            }
        } else {
            // 2.1.24: Material 3 and Liquid Glass draw the reference's own tab icons (Material Symbols); Nothing keeps its own
            UIImage *g = design != 2 ? CLDTabGlyph(role, design == 1 ? NO : on, 24) : nil;   // 22.12: lg.png — outline on glass
            if (!flat) CLDShowGlyph(it.icon, g ?: CLDSymbol(role >= 0 ? (on ? filled : outline)[role] : @"circle", 22, UIImageSymbolWeightRegular));
            it.icon.tintColor = on ? selIconC : iconC;
            if (flat) {
                it.flatOff = CLDTabGlyph(role, NO, 24) ?: CLDSymbol(role >= 0 ? outline[role] : @"circle", 22, UIImageSymbolWeightRegular);
                it.flatOn = CLDTabGlyph(role, YES, 24) ?: CLDSymbol(role >= 0 ? filled[role] : @"circle", 22, UIImageSymbolWeightRegular);
            }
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
        CLDShowWords(it.badge, count > 0 ? (count > 99 ? @"99+" : [NSString stringWithFormat:@"%ld", (long)count]) : nil);
        it.badge.backgroundColor = design == 2 ? th.nothingRed : design == 1 ? UIColor.systemRedColor : CLDTheme.shared.accentBright;
        it.badge.textColor = UIColor.whiteColor;
        if (flat) {   // 23.12: Design.m3Error / m3OnError — #FFB4AB with #690005 on dark, #BA1A1A with white on light
            it.badge.backgroundColor = [CLDTheme colorFromHex:_flatLight ? 0xBA1A1A : 0xFFB4AB];
            it.badge.textColor = _flatLight ? UIColor.whiteColor : [CLDTheme colorFromHex:0x690005];
        }
        UIFont *bf = flat ? CLDFlatFont(11, UIFontWeightMedium) : [UIFont systemFontOfSize:11 weight:UIFontWeightBold];
        if (![it.badge.font isEqual:bf]) it.badge.font = bf;
        if (flat) [self flatOpen:it];   // as open as it is; switchFrom: takes it on from here
        // Nothing UI's signature: a small red dot on the selected tab's ink pill.
        UIView *dot = [it.pill viewWithTag:4242];
        if (design == 2 && !it.plus && !flat) {
            if (!dot) { dot = [UIView new]; dot.tag = 4242; dot.userInteractionEnabled = NO; [it.pill addSubview:dot]; }
            dot.backgroundColor = th.nothingRed;
            dot.hidden = NO;
        } else dot.hidden = YES;
        [sig appendFormat:@"|%@%d%d%ld", title, it.plus, show, (long)count];
    }
    _sig = sig;
    // 2.1.121 (owner 10.12: «дёргаются иконки в таббаре вечно при смене вкладок»): with Liquid Glass the sync gave the new tab
    // its lit colour at once and the drop then took it back and brought it up again as it slid over: the colours follow
    // the drop only (the reference: mix(quiet, lit, lift))
    if (design == 1) [self paintGlyphs];
    if (_carryUp) [self paintCarry];
    if (CLDNativeGlass()) [self nativeFill];
    if (CLDNeedsAvatar(btns)) CLDLoadAvatar(^{ [self sync:NO]; });
}

#pragma mark 16.12: the system's glass bar (iOS 26)

static const void *kNativeAvatarKey = &kNativeAvatarKey;
// the profile tab's picture: a round avatar, ringed in the selected colour when that tab is open (as on the mod's bar)
static UIImage *CLDNativeAvatar(UIImage *img, UIColor *ring) {
    const CGFloat S = 28;
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(S, S)];
    UIImage *out = [r imageWithActions:^(UIGraphicsImageRendererContext *c) {
        CGRect all = CGRectMake(0, 0, S, S), pic = CGRectInset(all, ring ? 3 : 1, ring ? 3 : 1);
        CGContextSaveGState(c.CGContext);
        [[UIBezierPath bezierPathWithOvalInRect:pic] addClip];
        CGSize is = img.size;
        CGFloat k = MAX(pic.size.width / MAX(1, is.width), pic.size.height / MAX(1, is.height));
        CGSize d = CGSizeMake(is.width * k, is.height * k);
        [img drawInRect:CGRectMake(CGRectGetMidX(pic) - d.width / 2, CGRectGetMidY(pic) - d.height / 2, d.width, d.height)];
        CGContextRestoreGState(c.CGContext);
        if (ring) {
            UIBezierPath *o = [UIBezierPath bezierPathWithOvalInRect:CGRectInset(all, 0.9, 0.9)];
            o.lineWidth = 1.8;
            [ring setStroke];
            [o stroke];
        }
    }];
    return [out imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
}
static UIImage *CLDNativeGlyph(NSString *name) {
    UIImage *i = [UIImage systemImageNamed:name];
    return i ?: [UIImage systemImageNamed:@"circle"];
}

- (void)nativeSelect {
    if (!_native) return;
    NSUInteger at = [_nativeMap indexOfObject:@(_selected)];
    UITabBarItem *want = at != NSNotFound && at < _native.items.count ? _native.items[at] : nil;
    if (want && _native.selectedItem != want) _native.selectedItem = want;
}

- (void)nativeFill {
    if (!_native) {
        _native = [[CLDNativeTabBar alloc] initWithFrame:CGRectZero];
        _native.delegate = self;
        _native.accessibilityIdentifier = @"cld.nativeTabBar";
        // 18.12 (owner, Saved 326639: «таббар стеклянный просто не отображается, будто его нету»): TikTok sets UITabBar's
        // appearance proxy app-wide (a clear background, no shadow), which a new bar takes too — and iOS then has no
        // platter to draw. The bar gets its own appearance with the system's default background.
        if (@available(iOS 13.0, *)) {
            UITabBarAppearance *ap = [UITabBarAppearance new];
            [ap configureWithDefaultBackground];
            _native.standardAppearance = ap;
            if (@available(iOS 15.0, *)) _native.scrollEdgeAppearance = ap;
        }
        _native.backgroundImage = nil;
        _native.shadowImage = nil;
        _native.translucent = YES;
        CLDLog(@"m3 tabbar: the system's glass bar (iOS 26)");
        __weak UITabBar *wn = _native;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ CLDNativeCheck(wn); });
    }
    // 21.12: the mod's tabs give way only once the system bar is in a window with its tabs (placeNativeIn:) — never
    // before its replacement is up
    NSInteger mode = CLDPlusMode();
    NSMutableArray<NSNumber *> *map = [NSMutableArray array];
    NSMutableString *sig = [NSMutableString string];
    for (NSUInteger i = 0; i < _items.count; i++) {
        CLDM3Item *it = _items[i];
        if (!it.source || (it.plus && mode != 0)) continue;   // «+» hidden or up top: not in the bar
        [map addObject:@(i)];
        [sig appendFormat:@"%d%d%d%@|", it.plus, it.music, it.avatar, it.plus ? @"" : (it.label.text ?: @"")];
    }
    NSArray *outline = @[@"house", @"person.2", @"envelope", @"person", @"bag", @"magnifyingglass"];
    NSArray *filled = @[@"house.fill", @"person.2.fill", @"envelope.fill", @"person.fill", @"bag.fill", @"magnifyingglass"];
    if (![sig isEqualToString:_nativeSig ?: @""] || _native.items.count != map.count) {
        NSMutableArray<UITabBarItem *> *items = [NSMutableArray array];
        for (NSNumber *n in map) {
            CLDM3Item *it = _items[n.unsignedIntegerValue];
            NSInteger role = CLDTabRoleOf(it.source);
            NSString *o = it.plus ? @"plus.app" : it.music ? @"music.note.list" : role >= 0 && role < (NSInteger)outline.count ? outline[role] : @"circle";
            NSString *f = it.plus ? @"plus.app.fill" : it.music ? @"music.note.list" : role >= 0 && role < (NSInteger)filled.count ? filled[role] : @"circle.fill";
            UITabBarItem *ti = [[UITabBarItem alloc] initWithTitle:it.plus ? nil : it.label.text image:CLDNativeGlyph(o) selectedImage:CLDNativeGlyph(f)];
            ti.accessibilityLabel = it.accessibilityLabel;
            [items addObject:ti];
        }
        [_native setItems:items animated:NO];
        _nativeMap = map;
        _nativeSig = sig;
    }
    for (NSUInteger k = 0; k < _native.items.count && k < _nativeMap.count; k++) {
        UITabBarItem *ti = _native.items[k];
        CLDM3Item *it = _items[_nativeMap[k].unsignedIntegerValue];
        NSString *badge = it.badge.hidden ? nil : (it.badge.text.length ? it.badge.text : @"");
        if (!(badge == ti.badgeValue || [badge isEqualToString:ti.badgeValue])) ti.badgeValue = badge;
        if (it.avatar && gAvatar) {
            NSString *ak = [NSString stringWithFormat:@"%p|%@", (__bridge void *)gAvatar, _ringC];
            if (![objc_getAssociatedObject(ti, kNativeAvatarKey) isEqual:ak]) {
                ti.image = CLDNativeAvatar(gAvatar, nil);
                ti.selectedImage = CLDNativeAvatar(gAvatar, _ringC ?: UIColor.whiteColor);
                objc_setAssociatedObject(ti, kNativeAvatarKey, ak, OBJC_ASSOCIATION_COPY_NONATOMIC);
            }
        }
    }
    // dark glass with light glyphs over the video feeds, the theme's elsewhere (as the mod's glass); the open tab in the accent
    UIUserInterfaceStyle st = _glassLight ? UIUserInterfaceStyleLight : UIUserInterfaceStyleDark;
    if (_native.overrideUserInterfaceStyle != st) _native.overrideUserInterfaceStyle = st;
    if (_litC && ![_native.tintColor isEqual:_litC]) _native.tintColor = _litC;
    [self nativeSelect];
}

// The bar sits where iOS puts a tab bar: the whole width, its foot at the screen's foot, as tall as it asks to be; iOS
// floats its glass in it above the home indicator. It lies in TikTok's bar over the capsule; TikTok's «+» over its «+».
- (void)placeNativeIn:(UIView *)bar {
    if (!CLDNativeGlass()) {
        if (_native) { [_native removeFromSuperview]; _native = nil; _nativeSig = nil; _content.hidden = NO; }
        return;
    }
    if (!_native) [self nativeFill];
    if (_native.superview != bar) [bar addSubview:_native];
    [bar insertSubview:_native aboveSubview:self];
    CGFloat W = bar.bounds.size.width, foot = bar.bounds.size.height;
    if (bar.window) {
        CGRect inWin = [bar convertRect:bar.bounds toView:nil];
        if (fabs(CGRectGetMaxY(inWin) - bar.window.bounds.size.height) < 40) foot = bar.window.bounds.size.height - CGRectGetMinY(inWin);
    }
    CGFloat H = [_native sizeThatFits:CGSizeMake(W, CGFLOAT_MAX)].height;
    if (H < 40 || H > 160) H = MAX(49, foot - self.frame.origin.y + 8);
    CGRect f = CGRectMake(0, foot - H, W, H);
    if (!CGRectEqualToRect(_native.frame, f)) [UIView performWithoutAnimation:^{ self->_native.frame = f; }];
    _native.hidden = self.hidden;
    _native.alpha = self.alpha;
    BOOL ready = _native.window && _native.items.count > 0 && f.size.height >= 40;
    if (_content.hidden != ready) {
        _content.hidden = ready;   // one bar on screen: iOS's when it is ready, the mod's until then
        CLDLog(@"m3 tabbar: %@", ready ? @"the system bar is up, the capsule's tabs give way" : @"the system bar is not ready, the capsule's tabs show");
        if (ready) {   // and a look at what iOS really drew, once it has drawn
            __weak UITabBar *wn = _native;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ CLDNativeCheck(wn); });
        }
    }
}

// where iOS drew the «+» tab, in the bar's coordinates (TikTok's own «+» goes over it and opens the camera)
- (CGRect)inboxRectIn:(UIView *)v {
    for (NSUInteger i = 0; i < _items.count; i++) {
        CLDM3Item *it = _items[i];
        if (it.plus || CLDTabRoleOf(it.source) != 2) continue;
        if (CLDNativeGlass() && _native.window) {
            NSUInteger k = [_nativeMap indexOfObject:@(i)];
            UIView *b = k != NSNotFound && k < _native.items.count ? CLDKV(_native.items[k], @"view") : nil;
            return [b isKindOfClass:UIView.class] && b.window && b.bounds.size.width > 8 ? [b convertRect:b.bounds toView:v] : CGRectZero;
        }
        return it.window && it.bounds.size.width > 8 ? [it convertRect:it.bounds toView:v] : CGRectZero;
    }
    return CGRectZero;
}
- (CGRect)nativePlusRectIn:(UIView *)bar {
    if (!_native.window) return CGRectZero;
    for (NSUInteger k = 0; k < _nativeMap.count && k < _native.items.count; k++) {
        if (!_items[_nativeMap[k].unsignedIntegerValue].plus) continue;
        UIView *v = CLDKV(_native.items[k], @"view");
        if ([v isKindOfClass:UIView.class] && v.window && v.bounds.size.width > 8) return [v convertRect:v.bounds toView:bar];
    }
    return CGRectZero;
}

- (void)tabBar:(UITabBar *)tb didSelectItem:(UITabBarItem *)item {
    NSUInteger k = [tb.items indexOfObject:item];
    if (k == NSNotFound || k >= _nativeMap.count) return;
    NSUInteger i = _nativeMap[k].unsignedIntegerValue;
    if (i >= _items.count) return;
    CLDM3Item *it = _items[i];
    if (it.plus) {   // the camera is not a tab: the open tab stays chosen
        [self nativeSelect];
        __weak typeof(self) ws = self;
        dispatch_async(dispatch_get_main_queue(), ^{ [ws nativeSelect]; });
    }
    [self tapped:it];
}

// Tab switch, as in the reference video: the old tab's pill shrinks back to an icon (its
// title clipped off and fading), the new tab opens into a pill with its title, the others
// slide over, all in one spring. TikTok switches tabs with UIKit animations off, which
// made the old animation finish instantly: they are switched back on for this one.
- (void)switchFrom:(NSInteger)old {
    if (CLDNativeGlass()) { [self nativeSelect]; return; }   // 16.12: iOS moves its own drop
    NSInteger sel = _selected;
    CLDM3Item *from = old >= 0 && old < (NSInteger)_items.count && !_items[old].plus ? _items[old] : nil;
    CLDM3Item *to = sel >= 0 && sel < (NSInteger)_items.count && !_items[sel].plus ? _items[sel] : nil;
    if (from == to) from = nil;
    if (CLDBarDesign() == 1) {
        // Liquid Glass: the tabs keep their places; the drop slides over to the open tab (the reference: 90 ms easing).
        [self layoutItems];
        [self showSelection];
        if (!_mHeld && !_fromDrop) [self startTrip]; else [self kickDrop];
        [self checkWorth];
        return;
    }
    if (CLDM3FlatBar()) {
        // 23.12 (owner: «1в1 возьми, анимации, вид, размер»; NavBar.settle): every tab goes to its own end from wherever it is
        // now, 350 ms on the reference's spatial spring (flatRide:)
        [self layoutItems];
        for (CLDM3Item *it in _items) {
            if (it.plus) continue;
            CGFloat end = it == to ? 1 : 0, start = [self flatNow:it];
            it.label.alpha = 1;
            if (it.goal == end && it.open == end) continue;   // it stands there, or is on its way there
            [self flatHalt:it];
            it.goal = it.open = end;
            if (self.window && fabs(start - end) > 0.001) [self flatRide:it from:start to:end];
            [self flatOpen:it];
        }
        [self flatWatch];
        static int told;
        if (told++ < 6) CLDLog(@"m3 flat: %ld -> %ld, panel %.0f in TikTok's bar of %.0f, calm %d", (long)old, (long)sel,
                               self.bounds.size.height, self.tabBar.bounds.size.height, UIAccessibilityIsReduceMotionEnabled());
        return;
    }
    to.label.alpha = 0;
    _animating = YES;
    // 24.12: Nothing's tile let go over this tab: it goes on into its place, the tab's own one is not faded in
    BOOL carried = _carryUp && !_carrying && to;
    NSUInteger turn = carried ? ++_carryTurn : 0;
    if (carried) _carryLanding = YES;
    BOOL was = UIView.areAnimationsEnabled;
    CLDLog(@"m3 tabbar: switch %ld -> %ld (animations were %d)", (long)old, (long)sel, was);
    [UIView setAnimationsEnabled:YES];
    [CATransaction begin];
    [CATransaction setDisableActions:NO];
    // 2.1.89 (owner: «таббар … анимации как в маргите»): the reference opens a tab in 350 ms on the curve (0.2, 0, 0, 1);
    // its pill comes in by 2/3 of the way, the title fades with it.
    UICubicTimingParameters *ease = [[UICubicTimingParameters alloc] initWithControlPoint1:CGPointMake(0.2, 0) controlPoint2:CGPointMake(0, 1)];
    UIViewPropertyAnimator *move = [[UIViewPropertyAnimator alloc] initWithDuration:0.35 timingParameters:ease];
    [move addAnimations:^{ [self layoutItems]; if (carried) self->_carryTile.frame = to.frame; }];
    [move addCompletion:^(__unused UIViewAnimatingPosition pos) {
        self->_animating = NO;
        if (carried && turn == self->_carryTurn) [self carryDown];
        [self setNeedsLayout];
    }];
    move.userInteractionEnabled = YES;
    [move startAnimation];
    to.pill.alpha = 0;
    [UIView animateWithDuration:0.23 delay:0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{ from.pill.alpha = 0; from.label.alpha = 0; if (!self->_carryUp) to.pill.alpha = 1; } completion:nil];
    [UIView animateWithDuration:0.3 delay:0.05 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{ if (!self->_carrying) to.label.alpha = 1; } completion:nil];
    [CATransaction commit];
    [UIView setAnimationsEnabled:was];
}

// The badge's place, given in the tab's own coordinates, on the view that holds it (the bar's content, beside the tab).
static CGRect CLDBadgeRectOnBar(CLDM3Item *it, CGRect r) {
    UIView *host = it.badge.superview;
    if (!host || host == it) return r;
    CGPoint c = [it convertPoint:CGPointMake(CGRectGetMidX(r), CGRectGetMidY(r)) toView:host];
    it.badge.hidden = it.badge.hidden || it.hidden;
    return CGRectMake(c.x - r.size.width / 2.0, c.y - r.size.height / 2.0, r.size.width, r.size.height);
}

// The account's avatar in the chosen shape (turning with it), and the unread badge on the icon's corner.
- (void)finishItem:(CLDM3Item *)it {
    if (it.avatar) {
        NSInteger shape = [CLDSettings.shared integerForKey:@"avatar.shape"];
        BOOL spin = [CLDSettings.shared boolForKey:@"avatar.spin"] && [CLDSettings.shared boolForKey:@"feature.avatarShape"] && shape != 0;
        // 2.1.121: a new mask on every layout started its turn over (the tab's avatar jumped on each switch)
        NSString *key = [NSString stringWithFormat:@"%ld-%d-%.0fx%.0f", (long)shape, spin, it.icon.bounds.size.width, it.icon.bounds.size.height];
        CAShapeLayer *old = [it.icon.layer.mask isKindOfClass:CAShapeLayer.class] ? (CAShapeLayer *)it.icon.layer.mask : nil;
        BOOL same = old && [old.name isEqualToString:key] && it.ring.superlayer == it.layer;
        if (same) {
            CGRect rr = CGRectInset(it.icon.frame, -2, -2);
            [CATransaction begin];
            [CATransaction setDisableActions:YES];
            if (!CGPointEqualToPoint(it.ring.position, CGPointMake(CGRectGetMidX(rr), CGRectGetMidY(rr)))) it.ring.frame = rr;
            it.ring.fillColor = (_ringC ?: CLDTheme.shared.accentBright).CGColor;
            [CATransaction commit];
            BOOL chosen = (NSInteger)[_items indexOfObject:it] == _selected && gAvatar;
            if (it.ring.opacity != (chosen ? 1 : 0)) it.ring.opacity = chosen ? 1 : 0;
            it.icon.contentMode = UIViewContentModeScaleAspectFill;
            CGFloat bw0 = MAX(16, [it.badge sizeThatFits:CGSizeMake(60, 16)].width + 8);
            if (!it.badge.text) bw0 = 9;
            it.badge.frame = CLDBadgeRectOnBar(it, CGRectMake(CGRectGetMaxX(it.icon.frame) - bw0 / 2.0 - 2, CGRectGetMinY(it.icon.frame) - 4, bw0, it.badge.text ? 16 : 9));
            it.badge.layer.cornerRadius = it.badge.bounds.size.height / 2.0;
            return;
        }
        CAShapeLayer *m = [CAShapeLayer layer];
        m.name = key;
        m.frame = it.icon.bounds;
        m.path = (spin ? [CLDShapes spinPathForShape:shape inRect:it.icon.bounds] : [CLDShapes avatarPathForShape:shape inRect:it.icon.bounds]).CGPath;
        double secs = [[CLDSettings.shared objectForKey:@"avatar.spinSpeed"] doubleValue];
        [CLDShapes spinLayer:m seconds:secs >= 1 && secs <= 30 ? secs : 8 on:spin base:it.icon.layer];   // the tab's avatar turns too (0.46)
        it.icon.layer.mask = m;
        it.icon.contentMode = UIViewContentModeScaleAspectFill;
        // 2.1.95: the reference's ring — the same shape 2 pt larger behind the avatar, while the tab is the chosen one
        if (!it.ring) { it.ring = [CAShapeLayer layer]; it.ring.name = @"cld.avatarRing"; }
        if (it.ring.superlayer != it.layer) [it.layer insertSublayer:it.ring below:it.icon.layer];
        CGRect rr = CGRectInset(it.icon.frame, -2, -2), rb = CGRectMake(0, 0, rr.size.width, rr.size.height);
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        it.ring.frame = rr;
        it.ring.path = (spin ? [CLDShapes spinPathForShape:shape inRect:rb] : [CLDShapes avatarPathForShape:shape inRect:rb]).CGPath;
        it.ring.fillColor = (_ringC ?: CLDTheme.shared.accentBright).CGColor;
        [CATransaction commit];
        [CLDShapes spinLayer:it.ring seconds:secs >= 1 && secs <= 30 ? secs : 8 on:spin base:it.icon.layer];
        BOOL chosen = (NSInteger)[_items indexOfObject:it] == _selected && gAvatar;
        if (it.ring.opacity != (chosen ? 1 : 0)) it.ring.opacity = chosen ? 1 : 0;   // fades (the layer's own animation)
    } else {
        if (it.ring) it.ring.opacity = 0;
        it.icon.layer.mask = nil;
        it.icon.contentMode = UIViewContentModeScaleAspectFit;
    }
    CGFloat bw = MAX(16, [it.badge sizeThatFits:CGSizeMake(60, 16)].width + 8);
    if (!it.badge.text) bw = 9;
    it.badge.frame = CLDBadgeRectOnBar(it, CGRectMake(CGRectGetMaxX(it.icon.frame) - bw / 2.0 - 2, CGRectGetMinY(it.icon.frame) - 4, bw, it.badge.text ? 16 : 9));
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
    // 2.1.97 (owner: «текст обрезается в таббаре»): the title's line was 13 pt whatever the font — the mod's own fonts (Nunito
    // and others) stand taller and lost the foot of their letters; the line is now as tall as the font in use
    // 2.1.131 (owner, Saved 320336: «иконки в таббаре сделай прям чуть-чуть побольше»): 26 (was 24), the avatar 28 (was 26)
    CGFloat iconS = 26, gap = 2, labelH = 13;
    for (CLDM3Item *it in _items) if (!it.plus && it.label.font) { labelH = MAX(13, ceil(it.label.font.lineHeight) + 1); break; }
    CGFloat top = floor((h - (iconS + gap + labelH)) / 2.0);
    // 22.12 (~/Загрузки … таббары/lg.png, 700 × 94: five places, outline icons ~45 px with no titles, «+» a key 80 × 60 px in
    // #2E3B57, the avatar 60 px): measured against the capsule's real width, not taken as points
    CGFloat k = b.size.width / 700.0;
    BOOL lg = YES;
    if (lg) { iconS = MAX(24, round(45 * k)); top = floor((h - iconS) / 2.0); }
    CGFloat x = pad;
    for (CLDM3Item *it in _items) {
        it.icon.transform = CGAffineTransformIdentity;   // frames are set on unscaled glyphs (the drop scales them again)
        it.label.transform = CGAffineTransformIdentity;
        BOOL gone = it.plus && plusMode != 0;
        it.hidden = gone;
        if (gone) { it.bounds = CGRectMake(0, 0, 0, h); it.center = CGPointMake(x, h / 2); continue; }
        // bounds and centre, not the frame: a re-tapped tab may be mid-swell (a transform) when TikTok lays the bar out
        it.bounds = CGRectMake(0, 0, slot, h);
        it.center = CGPointMake(x + slot / 2, h / 2);
        if (it.plus) {
            // 2.1.24: the reference's key — 40 × 30 in ink, radius 11, the accent 4 pt out at each side (48 wide in all)
            // 22.12 (lg.png): 80 × 60 px of the 700 px bar, round 16 px
            CGFloat pw = MIN(slot - 12, lg ? round(80 * k) : 40), ph = MIN(lg ? round(60 * k) : 30, h - 12);
            it.pill.frame = CGRectMake((slot - pw) / 2.0, (h - ph) / 2.0, pw, ph);
            it.pill.layer.cornerRadius = lg ? round(ph * 16 / 60) : 11;
            it.pill.clipsToBounds = NO;
            for (CALayer *l in it.pill.layer.sublayers) if ([l.name isEqualToString:@"cld.plusEdge"]) {
                l.frame = CGRectInset(it.pill.bounds, -4, 0);
                l.cornerRadius = it.pill.layer.cornerRadius;
                l.zPosition = -1;
                l.hidden = lg;   // lg.png: the key alone, no accent at its sides
            }
            it.pill.alpha = 1;
            it.icon.frame = CGRectMake((slot - 20) / 2.0, (h - 20) / 2.0, 20, 20);
            it.label.frame = CGRectZero;
        } else {
            it.pill.alpha = 0;
            CGFloat s = it.avatar ? (lg ? MAX(28, round(60 * k)) : 28) : iconS;
            it.icon.frame = CGRectMake((slot - s) / 2.0, top - (s - iconS) / 2.0, s, s);
            it.label.frame = lg ? CGRectZero : CGRectMake(2, top + iconS + gap, slot - 4, labelH);
            it.label.hidden = lg;   // lg.png: icons only (the name stays the tab's accessibility label)
        }
        [self finishItem:it];
        x += slot;
    }
    [self styleLayout];
    CLDM3Item *plus = [self plusItem];
    UIView *src = plus.source;
    if (src && self.tabBar && objc_getAssociatedObject(src, kGhostKey)) CLDMoveGhost(src, [self plusTargetInBar]);
}

// 22.12 (owner's video, 770 × 94 px of a 411 dp screen): equal places over the whole width; the indicator 56 × 32 near the
// bar's top with the icon (24) in it, the title (12 pt) right under it, «+» a key of 48 × 34 (round 12) centred on the two.
// Laid out flat, as the glass bar: TikTok lays its bar out inside its own tab-switch animation.
- (void)layoutFlatItems {
    [UIView performWithoutAnimation:^{
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        [self layoutFlatItemsNow];
        [CATransaction commit];
    }];
}
// The row of tabs, from the bar's top. 23.12 (owner: «когда только заходишь, иконки обрезаны»): it was the bar less the home
// indicator's inset, and at the first layout that inset is still 0 or the bar still low: the tabs were laid out for a row of 83
// (or squeezed into a few points) and, the bar's size not changing after that, stayed so until a tab was chosen. On a phone the
// row is 49 whatever the bar says at that moment.
- (CGFloat)flatRow {
    if (!CLDFlatIsPad()) return kFlatRow;
    CGFloat row = self.bounds.size.height - self.tabBar.safeAreaInsets.bottom;
    return row < 44 || row > 72 ? kFlatRow : row;
}
// 23.12: a title or a number of the Material 3 bar — the app-wide face, at the reference's size whatever the app-wide scale is
// (the row is as high as TikTok made it; at 120 % the titles ran under its foot)
static UIFont *CLDFlatFont(CGFloat size, UIFontWeight weight) {
    UIFont *f = CLDFontAdjusted([UIFont systemFontOfSize:size weight:weight]);
    return CLDFontAsIs(^UIFont *{ return [f fontWithSize:size + 0.003]; }) ?: f;   // .003: CLDFontHook takes it for already scaled
}
// NavBar.m3Create: two arms of 6.5, 2.2 thick, round ends
static UIImage *CLDFlatPlus(void) {
    static UIImage *img;
    if (img) return img;
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.opaque = NO;
    img = [[[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(22, 22) format:fmt] imageWithActions:^(__unused UIGraphicsImageRendererContext *c) {
        UIBezierPath *p = [UIBezierPath bezierPath];
        [p moveToPoint:CGPointMake(4.5, 11)]; [p addLineToPoint:CGPointMake(17.5, 11)];
        [p moveToPoint:CGPointMake(11, 4.5)]; [p addLineToPoint:CGPointMake(11, 17.5)];
        p.lineWidth = 2.2;
        p.lineCapStyle = kCGLineCapRound;
        [UIColor.blackColor setStroke];
        [p stroke];
    }] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    return img;
}
// 23.12: one tab as far open as it is now (NavBar.draw): the indicator from a quarter of its width as it opens and to a half as
// it closes, the icon and the title between their two colours, the icon filled and the title bold past the middle, the icon
// swelling by 12 % on the way in; the profile's ring grows with it
static NSString * const kFlatRide = @"cld.flatOpen";
// how wide and how solid the indicator is, and how far the icon has swollen, with the tab `o` open
// 24.12 (Saved 337741: the bar and its animations one to one with the reference; its recording of 22.12 measured frame by
// frame): every tab has its own indicator again. The old one shrinks to a half where it is and fades, the new one grows from a
// quarter, 4 pt past its width and back. The one that slid from tab to tab (2.1.194) is not the reference's.
static void CLDFlatPose(CGFloat o, BOOL in, CGFloat *wide, CGFloat *solid, CGFloat *pop) {
    CGFloat c = MAX(0, MIN(1, o));
    *wide = in ? MAX(0.25, 0.25 + 0.75 * o) : MAX(0.5, 0.5 + 0.5 * o);
    *solid = o > 0.01 ? (in ? MIN(1, c * 2.2) : c) : 0;
    *pop = in && c > 0.01 && c < 0.99 ? 1 + 0.12 * sin(c * M_PI) : 1;
}
// how far open it looks at this moment
- (CGFloat)flatNow:(CLDM3Item *)it {
    CGFloat t = it.rideAt > 0 ? (CACurrentMediaTime() - it.rideAt) / kFlatOpening : 1;
    return t >= 1 ? it.open : it.rideFrom + (it.open - it.rideFrom) * CLDSpatial(t);
}
// 23.12 (owner: «анимации тоже должны»): a tab chosen, TikTok builds the page on the main thread for a third of a second, as long
// as the whole opening: whatever is drawn from that thread simply jumps. 25.12 (Saved 338252: «не добавил анимации как в … при
// переключении»): the glyph, its colour and the title were still drawn from there, frame by frame, and stood in the old tab until
// the page was built. Everything is given to Core Animation now, which goes on by itself: the indicator's width and fade, the
// icon's swell, the avatar's ring, and the outline, quiet glyph and title melting into the filled, lit ones. With Reduce Motion
// nothing grows or swells: the same things fade (it used to be a jump).
- (void)flatRide:(CLDM3Item *)it from:(CGFloat)a to:(CGFloat)b {
    if (_flatPillW < 1) return;
    BOOL in = b > 0.5, calm = UIAccessibilityIsReduceMotionEnabled();
    CGFloat h = _flatPillH, half = it.icon.bounds.size.width / 2;
    NSMutableArray *ws = [NSMutableArray array], *rs = [NSMutableArray array], *as = [NSMutableArray array];
    NSMutableArray *ps = [NSMutableArray array], *gs = [NSMutableArray array], *seen = [NSMutableArray array];
    for (int i = 0; i <= 30; i++) {
        CGFloat o = a + (b - a) * (calm ? i / 30.0 : CLDSpatial(i / 30.0)), k, solid, pop;
        CLDFlatPose(o, in, &k, &solid, &pop);
        if (calm) { k = pop = 1; solid = MAX(0, MIN(1, o)); }
        [ws addObject:@(_flatPillW * k)];
        [rs addObject:@(MIN(_flatPillW * k, h) / 2)];
        [as addObject:@(solid)];
        [ps addObject:@(pop)];
        [gs addObject:@(calm ? 1 : pop * (half + 2 * o) / (half + 2))];
        [seen addObject:@(o > 0.01 ? (calm ? solid : 1) : 0)];
    }
    CAAnimationGroup *(^group)(NSArray *) = ^(NSArray *tracks) {   // path, values, path, values …
        NSMutableArray *all = [NSMutableArray array];
        for (NSUInteger i = 0; i + 1 < tracks.count; i += 2) {
            CAKeyframeAnimation *t = [CAKeyframeAnimation animationWithKeyPath:tracks[i]];
            t.values = tracks[i + 1];
            t.duration = kFlatOpening;
            [all addObject:t];
        }
        CAAnimationGroup *g = [CAAnimationGroup animation];
        g.animations = all;
        g.duration = kFlatOpening;
        return g;
    };
    [it.pill.layer addAnimation:group(@[@"bounds.size.width", ws, @"cornerRadius", rs, @"opacity", as]) forKey:kFlatRide];
    if (!calm) [it.icon.layer addAnimation:group(@[@"transform.scale", ps]) forKey:kFlatRide];
    if (it.avatar && it.ring) [it.ring addAnimation:group(@[@"transform.scale", gs, @"opacity", seen]) forKey:kFlatRide];
    // the spring is at its end in colour after two fifths of the way
    for (UIView *v in it.avatar ? @[it.label] : @[it.icon, it.label]) {
        CATransition *melt = [CATransition animation];
        melt.type = kCATransitionFade;
        melt.duration = kFlatOpening * 0.55;
        melt.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
        [v.layer addAnimation:melt forKey:kCATransition];
    }
    it.rideFrom = a;
    it.rideAt = CACurrentMediaTime();
}
- (void)flatHalt:(CLDM3Item *)it {
    if (!it.rideAt) return;
    it.rideAt = 0;
    for (CALayer *l in @[it.pill.layer, it.icon.layer, it.label.layer]) { [l removeAnimationForKey:kFlatRide]; [l removeAnimationForKey:kCATransition]; }
    [it.ring removeAnimationForKey:kFlatRide];
}
// A bar taken off the screen and put back loses what Core Animation was doing in it: the opening goes on from where it would be.
- (void)flatWatch {
    __weak CLDM3TabBar *ws = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.06 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        CLDM3TabBar *s = ws;
        if (!s.window || !CLDM3FlatBar()) return;
        for (CLDM3Item *it in s->_items) {
            CFTimeInterval gone = CACurrentMediaTime() - it.rideAt;
            if (!it.rideAt || gone >= kFlatOpening || [it.pill.layer animationForKey:kFlatRide]) continue;
            static int lost;
            if (lost++ < 4) CLDLog(@"m3 flat: the opening was lost %.0f ms on, taken up again", gone * 1000);
            [s flatRide:it from:[s flatNow:it] to:it.open];
        }
    });
}
- (void)flatOpen:(CLDM3Item *)it {
    if (!it || it.plus || !_flatQuiet || !CLDM3FlatBar()) return;
    CGFloat o = it.open, c = MAX(0, MIN(1, o));
    BOOL in = it.goal > 0.5;
    [UIView performWithoutAnimation:^{
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        CGFloat k, solid, pop;
        CLDFlatPose(o, in, &k, &solid, &pop);
        CGFloat w = self->_flatPillW * k, h = self->_flatPillH;
        it.pill.bounds = CGRectMake(0, 0, w, h);
        it.pill.layer.cornerRadius = MIN(w, h) / 2;
        it.pill.alpha = solid;
        UIColor *ink = CLDBlendColor(self->_flatQuiet, self->_flatInk, c);
        if (!it.avatar) {
            UIImage *g = o > 0.5 ? it.flatOn : it.flatOff;
            if (g && it.icon.image != g) it.icon.image = g;
            it.icon.tintColor = ink;
        }
        it.icon.transform = CGAffineTransformMakeScale(pop, pop);
        if (it.avatar && it.ring) {
            CGFloat half = it.icon.bounds.size.width / 2, r = pop * (half + 2 * o) / (half + 2);
            it.ring.fillColor = ink.CGColor;
            it.ring.opacity = o > 0.01 ? 1 : 0;
            it.ring.transform = CATransform3DMakeScale(r, r, 1);
        }
        it.label.textColor = CLDBlendColor(self->_flatQuiet, self->_flatWord, c);
        UIFont *f = CLDFlatFont([self flatRow] < 54 ? 11 : 12, c > 0.5 ? UIFontWeightBold : UIFontWeightMedium);
        if (![it.label.font isEqual:f]) it.label.font = f;
        [CATransaction commit];
    }];
}
- (void)layoutFlatItemsNow {
    CGRect b = self.bounds;
    self.layer.cornerRadius = 0;
    NSInteger plusMode = CLDPlusMode();
    NSUInteger n = 0;
    for (CLDM3Item *it in _items) if (!it.plus || plusMode == 0) n++;
    if (!n) return;
    // 23.12 (NavBar.arrange / draw): 8 at the sides, equal slots; the icon 22 and the title 11 in a row lower than 54 (24 and
    // 12 in a taller one); the indicator, 2 or 3 pt and the title in the middle of the row, the title never under its foot
    // 24.12 (iPad): on a wide screen the tabs stand together in the middle of the strip, 120 apart at most
    CGFloat row = [self flatRow], side = MAX(8, floor((b.size.width - 120 * n) / 2)), slot = (b.size.width - side * 2) / n;
    BOOL low = row < 54;
    CGFloat icon = low ? 22 : 24, words = low ? 11 : 12, gap = low ? 2 : 3;
    _flatPillW = MIN(56, MAX(40, slot - 12));
    _flatPillH = MIN(32, MAX(26, row - 18));
    CGFloat top = MAX(3, row / 2 - (_flatPillH + gap + words) / 2), mid = top + _flatPillH / 2;
    CGFloat lh = ceil(CLDFlatFont(words, UIFontWeightBold).lineHeight), labelY = MIN(top + _flatPillH + gap, (b.size.height > row + 8 ? row + 1 : row - 1) - lh);
    CGFloat x = side;
    NSUInteger i = 0, last = _items.count - 1;
    for (CLDM3Item *it in _items) {
        it.icon.transform = CGAffineTransformIdentity;
        it.label.transform = CGAffineTransformIdentity;
        it.ring.transform = CATransform3DIdentity;
        BOOL gone = it.plus && plusMode != 0;
        it.hidden = gone;
        it.clipsToBounds = NO;   // 23.12: nothing in this bar is squeezed (the long title ends in «…»), so nothing is cut either
        it.reach = UIEdgeInsetsMake(0, i == 0 ? -MIN(side, 24) : 0, 0, i == last ? -MIN(side, 24) : 0);   // the margins belong to the tabs at the ends
        i++;
        if (gone) { it.bounds = CGRectMake(0, 0, 0, row); it.center = CGPointMake(x, row / 2); continue; }
        it.bounds = CGRectMake(0, 0, slot, row);
        it.center = CGPointMake(x + slot / 2, row / 2);
        it.pill.transform = CGAffineTransformIdentity;
        it.pill.clipsToBounds = YES;
        if (it.plus) {
            it.pill.frame = CGRectMake(slot / 2 - 24, row / 2 - 17, 48, 34);
            it.pill.layer.cornerRadius = 12;
            it.pill.layer.cornerCurve = kCACornerCurveCircular;
            for (CALayer *l in it.pill.layer.sublayers) if ([l.name isEqualToString:@"cld.plusEdge"]) l.hidden = YES;
            it.pill.alpha = 1;
            it.icon.frame = CGRectMake(slot / 2 - 11, row / 2 - 11, 22, 22);
            it.label.frame = CGRectZero;
            [self finishItem:it];
        } else {
            it.pill.center = CGPointMake(slot / 2, mid);
            it.pill.layer.cornerCurve = kCACornerCurveCircular;
            [it.pill viewWithTag:4242].hidden = YES;
            CGFloat s = it.avatar ? icon * 1.12 : icon;   // the avatar's half is 0.56 of the icon
            it.icon.frame = CGRectMake((slot - s) / 2, mid - s / 2, s, s);
            it.label.hidden = NO;
            it.label.lineBreakMode = NSLineBreakByTruncatingTail;
            it.label.frame = CGRectMake(3, labelY, slot - 6, lh);
            [self finishItem:it];
            // the number: 16 high over the icon's right half; the dot: 6 across at its corner. No cut-out round either.
            it.badge.font = CLDFlatFont(11, UIFontWeightMedium);
            CGFloat iconTop = mid - icon / 2;
            CGRect br;
            if (it.badge.text.length) {
                CGFloat bw = MAX(16, ceil([it.badge.text sizeWithAttributes:@{NSFontAttributeName: it.badge.font}].width) + 8);
                br = CGRectMake(MIN(slot - bw - 2, slot / 2 + 4), MAX(1, iconTop - 3), bw, 16);
            } else {
                CGPoint d = CGPointMake(MIN(slot - 4, slot / 2 + icon / 2 - 1), MAX(4, iconTop + 3));
                br = CGRectMake(d.x - 3, d.y - 3, 6, 6);
            }
            it.badge.frame = CLDBadgeRectOnBar(it, br);
            it.badge.layer.cornerRadius = br.size.height / 2;
            [self flatOpen:it];
        }
        x += slot;
    }
    [self styleLayout];
    CLDM3Item *plus = [self plusItem];
    UIView *src = plus.source;
    if (src && self.tabBar && objc_getAssociatedObject(src, kGhostKey)) CLDMoveGhost(src, [self plusTargetInBar]);
}

- (void)layoutItems {
    if (CLDBarDesign() == 1) { [self layoutGlassItems]; return; }
    if (CLDM3FlatBar()) { [self layoutFlatItems]; return; }
    CGRect b = self.bounds;
    self.layer.cornerRadius = b.size.height / 2.0;
    NSUInteger n = _items.count;
    if (!n) return;
    // 2.1.89 (owner: «таббар сделай более формы/размера/анимации как в маргите»): the reference's arithmetic. Every tab
    // has the same width; the open one is wider by its title + 8 pt, taken from the tabs on its own side of «+», which
    // stays in the middle; no tab is narrower than 36 pt. Icons 24 pt, 6 pt to the title, the key 40 × 30.
    CGFloat pad = 4, h = b.size.height - pad * 2, iconS = 24, gapIL = 6;
    NSInteger plusMode = CLDPlusMode();
    NSInteger plusAt = -1;
    for (NSUInteger i = 0; i < n; i++) if (_items[i].plus && plusMode == 0) plusAt = (NSInteger)i;
    CGFloat *xs = calloc(n, sizeof(CGFloat)), *ws = calloc(n, sizeof(CGFloat));
    NSInteger sel = _carrying ? -1 : _selected;   // 24.12: every tab is shut while Nothing's tile is under the finger
    CGFloat (^extraOf)(NSUInteger) = ^CGFloat(NSUInteger i) {
        CLDM3Item *it = self->_items[i];
        if ((NSInteger)i != sel || it.plus || !it.label.text.length) return 0;
        return ceil([it.label sizeThatFits:CGSizeMake(200, 30)].width) + gapIL + 8;
    };
    void (^share)(NSUInteger, NSUInteger, CGFloat, CGFloat) = ^(NSUInteger from, NSUInteger to, CGFloat l, CGFloat r) {
        NSUInteger cnt = 0;
        CGFloat wanted = 0;
        for (NSUInteger i = from; i < to; i++) {
            if (self->_items[i].plus && plusMode != 0) continue;   // hidden or moved: the tabs take its room
            cnt++;
            wanted += extraOf(i);
        }
        if (!cnt) return;
        CGFloat room = r - l, each = (room - wanted) / cnt, part = 1;
        // 2.1.104 (owner: «сделай, чтобы текст в таббаре на выбранной вкладке не обрезался»): a shut tab gives way down to its
        // icon and 4 pt each side (was 36 pt), so the open one has room for its whole title
        if (each < 32 && wanted > 0) { each = MIN(32, room / cnt); part = MIN(1, MAX(0, (room - each * cnt) / wanted)); }
        CGFloat x = l;
        for (NSUInteger i = from; i < to; i++) {
            CGFloat w = self->_items[i].plus && plusMode != 0 ? 0 : each + extraOf(i) * part;
            xs[i] = x; ws[i] = w; x += w;
        }
    };
    CGFloat left = pad, right = b.size.width - pad;
    if (plusAt >= 0 && n % 2 == 1 && plusAt == (NSInteger)(n / 2)) {
        CGFloat half = MIN(32, (right - left) / n / 2.0), cx = b.size.width / 2.0;
        xs[plusAt] = cx - half; ws[plusAt] = half * 2;
        share(0, (NSUInteger)plusAt, left, cx - half);
        share((NSUInteger)plusAt + 1, n, cx + half, right);
    } else share(0, n, left, right);
    for (NSUInteger i = 0; i < n; i++) {
        CLDM3Item *it = _items[i];
        BOOL on = (NSInteger)i == sel && !it.plus;
        CGFloat w = ws[i];
        it.hidden = it.plus && plusMode != 0;
        it.frame = CGRectMake(xs[i], pad, w, h);
        CGRect ib = it.bounds;
        if (it.plus) {
            // the reference's key: 40 × 30 in the glyphs' ink, the accent 4 pt out at each side, radius 11
            CGFloat pw = MIN(ib.size.width - 12, 40), ph = MIN(30, h - 8);
            it.pill.frame = CGRectMake((ib.size.width - pw) / 2.0, (ib.size.height - ph) / 2.0, pw, ph);
            it.pill.layer.cornerRadius = 11;
            it.pill.clipsToBounds = NO;
            for (CALayer *l in it.pill.layer.sublayers) if ([l.name isEqualToString:@"cld.plusEdge"]) {
                l.frame = CGRectInset(it.pill.bounds, -4, 0);
                l.cornerRadius = 11;
                l.zPosition = -1;
                l.hidden = NO;
            }
            it.pill.alpha = 1;
            it.icon.frame = CGRectMake((ib.size.width - 20) / 2.0, (ib.size.height - 20) / 2.0, 20, 20);
        } else {
            it.pill.frame = ib;
            NSInteger dsn = CLDBarDesign();
            it.pill.layer.cornerRadius = dsn == 2 ? MIN(14, ib.size.height / 2.0) : ib.size.height / 2.0;
            UIView *dot = [it.pill viewWithTag:4242];
            if (dot) dot.frame = CGRectMake(ib.size.width - 12, 6, 5, 5), dot.layer.cornerRadius = 2.5;
            CGFloat s = it.avatar ? 28 : iconS;
            // Full title width on every tab, so a closing tab clips it instead of squeezing it.
            CGFloat lw = ceil([it.label sizeThatFits:CGSizeMake(200, 30)].width);
            CGFloat shown = on ? MIN(lw, MAX(0, ib.size.width - s - gapIL - 12)) : 0;   // what is left is shrunk (to 75 %), not cut
            CGFloat ix = (ib.size.width - (s + (shown > 0 ? gapIL + shown : 0))) / 2.0;   // icon and title centred together
            it.icon.frame = CGRectMake(ix, (ib.size.height - s) / 2.0, s, s);
            it.label.hidden = NO;   // 22.12: the glass bar hides the titles (lg.png)
            it.label.frame = CGRectMake(ix + s + gapIL, 0, on ? shown : lw, ib.size.height);
        }
        [self finishItem:it];
    }
    free(xs); free(ws);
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
    if (mode == 0) {
        self.topPlus.hidden = YES;
        CGRect nr = CLDNativeGlass() ? [self nativePlusRectIn:bar] : CGRectZero;
        return CGRectIsEmpty(nr) ? [self convertRect:plus.frame toView:bar] : nr;
    }
    CLDM3Item *sel = _selected >= 0 && _selected < (NSInteger)_items.count ? _items[_selected] : nil;
    BOOL home = sel && CLDTabRoleOf(sel.source) == 0;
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
    c.layer.borderWidth = CLDTheme.shared.design == CLDDesignMaterial ? 0 : 1;   // 24.12: Material's small button has no outline
    c.layer.borderColor = CLDTone(0.20, 0.45).CGColor;
    UIView *iv = [c viewWithTag:7];
    iv.tintColor = CLDTone(0.06, 0.95);
    iv.frame = CGRectMake((side - 22) / 2, (side - 22) / 2, 22, 22);
    return r;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (!CGRectEqualToRect(_content.frame, self.bounds)) _content.frame = self.bounds;
    [self placeFoot];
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
// 24.12: what springs for a touched control of the Material 3 bar (CLDMotionFX.x): a tab itself; for TikTok's own «+», which is
// unseen there, the key drawn in its place. nil: not of this bar.
UIView *CLDBarKeyOver(UIView *stock) {
    if (![stock isKindOfClass:CLDM3Item.class] && !objc_getAssociatedObject(stock, kGhostKey)) return nil;
    if (!CLDM3FlatBar()) return nil;
    if ([stock isKindOfClass:CLDM3Item.class]) return stock;
    CLDM3TabBar *bar = gCapsule;
    return CLDPlusMode() == 0 ? [bar plusItem] : bar.topPlus;
}
// 2.1.91 (#баг «switch acc 1 → acc 2, reload, switch back — acc 2's picture stays in the bar»): after a switch TikTok rebuilds
// the bar while the old account is still the current one, and nothing redrew the bar once the new one was. Every 2 s the
// bar's picture is checked against the account signed in now (one read, nothing drawn when it matches).
static void CLDAvatarWatch(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSTimer *t = [NSTimer timerWithTimeInterval:2 repeats:YES block:^(__unused NSTimer *x) {
            if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
            @try {
                if (!gAvatar) {   // the old account's picture was dropped: one redraw asks for the new one (not every tick)
                    CLDM3TabBar *cap = gCapsule;
                    if (gAvatarStale && cap.window) { gAvatarStale = NO; [cap sync:NO]; }
                    return;
                }
                CLDForgetStaleAvatar();
                if (gAvatarStale) { CLDM3TabBar *cap = gCapsule; if (cap.window) [cap sync:NO]; }
            } @catch (__unused NSException *e) {}
        }];
        t.tolerance = 0.5;
        [NSRunLoop.mainRunLoop addTimer:t forMode:NSRunLoopCommonModes];
    });
}
static BOOL gBarSeeThrough = NO;   // TikTok's own bar is see-through (Friends): content runs under it
static void CLDRelayoutLifted(void);
static BOOL gBubbleMoving;


static void CLDBubbleFollowInbox(UIView *bubble) {
    // 23.12 (owner, Saved 336307: «должна отображаться над вкладкой входящие, в любом таббаре»): the tabs moved into the bar's
    // content view in 2.1.43 and were looked for beside it, so since then the bubble stayed where TikTok put it. The bar is
    // asked itself now, the system's glass one too; the bubble is drawn over the bar, whichever of the two is on top.
    CLDM3TabBar *cap = gCapsule;
    UIView *sup = bubble.superview;
    CGRect inbox = sup && cap.window && cap.window == sup.window && !cap.hidden && cap.alpha > 0.01 ? [cap inboxRectIn:sup] : CGRectZero;
    UIView *tri = CLDKV(bubble, @"bubbleSmallTriangleView");
    if (gBubbleMoving || CGRectIsEmpty(inbox) || ![tri isKindOfClass:UIView.class] || ![tri isDescendantOfView:bubble]) return;
    CGFloat w = bubble.bounds.size.width;
    if (w < 8) return;
    // In the bubble's own (untransformed) space: its pop-in animation scales it.
    CGPoint t = [tri.superview convertPoint:tri.center toView:bubble];
    CGPoint pos = bubble.layer.position, anc = bubble.layer.anchorPoint;
    CGFloat left = pos.x - anc.x * w;
    CGFloat haveX = left + t.x;
    CGFloat wantX = CGRectGetMidX(inbox);
    if (sup == cap.superview && bubble.layer.zPosition < 30) bubble.layer.zPosition = 30;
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

// 21.12 (owner: «при выборе дизайна Liquid Glass просто исчезает таббар»): the cause. Since 2.1.152 the system's glass
// bar (CLDNativeTabBar) lies in TikTok's bar beside the capsule, and this walk went into it as into TikTok's own: its
// platter holds tab buttons, so the platter's glass (UIVisualEffectView) lost its effect, and every other view taller than
// 20 pt without «TabBarButton» in its class name — the selection lens, and on iOS 26+ the tab views themselves, named
// otherwise — was hidden. The capsule's own tabs were already hidden for the system bar (_content) and TikTok's buttons
// at alpha 0: nothing was left. The mod's own views (CLD…) and everything in them are never touched now.
// 23.12 (supporters' chat 3905, photo: a second, narrower capsule behind ours): TikTok gives its capsule the glass back on its
// own (a change of theme, its compact look on a scroll), and nothing lays the bar out again then, so what was switched off
// here came up until the next layout. Its containers are now drawn through an empty mask as well: whatever TikTok puts back
// in them stays unseen, and its buttons in them take touches as before (a mask does not count for touches).
static const void *kUnseenKey = &kUnseenKey;
static void CLDUnseen(UIView *v, BOOL on) {
    CALayer *mine = objc_getAssociatedObject(v, kUnseenKey);
    if (on && (!mine || v.layer.mask != mine)) {
        mine = [CALayer layer];
        v.layer.mask = mine;
        objc_setAssociatedObject(v, kUnseenKey, mine, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else if (!on && mine) {
        if (v.layer.mask == mine) v.layer.mask = nil;
        objc_setAssociatedObject(v, kUnseenKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}
static void CLDUnseeStockCapsule(UIView *bar, BOOL on) {
    for (UIView *v in bar.subviews) {
        if (!on) { CLDUnseen(v, NO); continue; }
        NSString *n = NSStringFromClass(v.class);
        if ([n hasPrefix:@"CLD"] || [n containsString:@"TabBarButton"] || [n containsString:@"PlusButton"]) continue;
        BOOL glass = [v isKindOfClass:UIVisualEffectView.class];
        if (!glass && !CLDHoldsTabButton(v)) continue;
        if (objc_getAssociatedObject(v, kUnseenKey) == nil) {
            static int told;
            if (told++ < 3) CLDLog(@"m3 tabbar: TikTok's own capsule under ours kept unseen (%@ %@)", n, NSStringFromCGRect(v.frame));
        }
        CLDUnseen(v, YES);
    }
}
static void CLDQuietStockCapsule(UIView *bar, UIView *cap) {
    NSMutableArray<UIView *> *level = [bar.subviews mutableCopy];
    for (int d = 0; d < 7 && level.count; d++) {
        NSMutableArray<UIView *> *next = [NSMutableArray array];
        for (UIView *v in level) {
            if (v == cap) continue;
            NSString *n = NSStringFromClass(v.class);
            if ([n hasPrefix:@"CLD"]) continue;   // ours: the capsule, the system bar, the drop, the «+» up top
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
    // 2.1.85 (owner: «сверху тонкая полосочка осталась»): any hairline across the bar's top (TikTok's border / shadow line)
    for (UIView *v in bar.subviews) {
        if ([v isKindOfClass:CLDM3TabBar.class]) continue;
        BOOL hair = v.bounds.size.height <= 1.5 && v.bounds.size.width >= bar.bounds.size.width * 0.8 && v.frame.origin.y <= 2;
        if (hair && bare && !v.hidden) v.hidden = YES;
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
    CLDUnseeStockCapsule(bar, NO);
    for (UIView *b in CLDTabButtons(bar)) {
        objc_setAssociatedObject(b, kGhostKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        b.alpha = 1;
        b.transform = CGAffineTransformIdentity;
        for (UIView *sv in b.subviews) sv.alpha = 1;
    }
    [bar setNeedsLayout];
    CLDLog(@"m3 tabbar: TikTok's Liquid Glass bar is up — capsule removed");
}

// 23.12: the height TikTok gives its bar and its pages. One function of its own answers for the bar (heightForTabBar), the feed's
// caption and video, the profile's lists and some 190 places more: 49 and the inset, or, where AWETabBarHeightConfig names another
// height (its folding phones), that one. The Material 3 panel's height is named there, so everything ends on it by TikTok itself.
static BOOL CLDFlatNamesHeight(void) { return CLDFlatIsTall() && CLDM3FlatBar(); }
static double CLDFlatBarHeight(double h) {   // an account whose bar has a height of its own in TikTok's configuration
    return CLDFlatNamesHeight() && h > kFlatTall + 5 && h < 95 ? kFlatTall : h;
}
// the design changed, or the bar was laid out before the settings were read: the controller is asked to lay it out once more
static const void *kFitAskedKey = &kFitAskedKey;
static void CLDFitBar(UIView *bar) {
    UITabBarController *tbc = CLDTabController(bar);
    SEL s = @selector(heightForTabBar);
    if (!bar.window || ![tbc respondsToSelector:s]) return;
    double want = ((double (*)(id, SEL))objc_msgSend)(tbc, s), is = bar.bounds.size.height;
    if (want < 40 || want > 110 || fabs(want - is) < 1) return;
    NSString *ask = [NSString stringWithFormat:@"%.0f>%.0f", is, want];
    if ([objc_getAssociatedObject(bar, kFitAskedKey) isEqual:ask]) return;
    objc_setAssociatedObject(bar, kFitAskedKey, ask, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CLDLog(@"m3 tabbar: TikTok's bar is %.0f, asked for %.0f", is, want);
    dispatch_async(dispatch_get_main_queue(), ^{ [bar setNeedsLayout]; [bar.superview setNeedsLayout]; [tbc.view setNeedsLayout]; });
}

// 24.12 (Saved 337767: «на эфирах таббара не должно быть видно»). A screen pushed without a tab bar takes TikTok's bar away to
// the side with the page it belongs to. The bar on top of it is kept to the WINDOW's edges (18.12: against a shift of a few
// points), and it was brought back onto the screen by the very width TikTok's bar had left. Only a small shift is made up for.
static BOOL CLDBarHome(CGRect inWin) { return fabs(CGRectGetMinX(inWin)) < 40; }

// A room open over the whole screen while TikTok's own bar is still up (seen by it and every view above it): the bar goes out
// and takes no touches, the room's own line for a comment is under it. Where TikTok lays the room out above its bar (its LIVE
// tab) the bar stays: there is no other way out of there.
static NSHashTable<UIViewController *> *gRooms;   // the LIVE rooms on screen
static BOOL gRoomOver;
static BOOL CLDViewOnScreen(UIView *v, UIWindow *w);
static BOOL CLDRoomCovers(UIView *bar) {
    UIWindow *w = bar.window;
    if (!w || !gRooms.count) return NO;
    CGFloat W = w.bounds.size.width, H = w.bounds.size.height;
    for (UIViewController *vc in gRooms.allObjects) {
        UIView *v = vc.isViewLoaded ? vc.view : nil;
        if (!v || v.window != w) continue;
        CGRect r = [v convertRect:v.bounds toView:nil];
        if (r.size.width > W * 0.6 && r.size.height > H * 0.6 && CGRectGetMaxY(r) > H - 6 && fabs(CGRectGetMinX(r)) < W * 0.4) return YES;
    }
    return NO;
}
static void CLDRoomKeep(UIView *bar) {
    CLDM3TabBar *cap = objc_getAssociatedObject(bar, kBarKey);
    if (!cap) return;
    BOOL over = CLDRoomCovers(bar) && (gRoomOver || CLDViewOnScreen(bar, bar.window));
    CGFloat to = over ? 0 : 1;
    if (over == gRoomOver && fabs(cap.alpha - to) < 0.01) return;
    if (over && !gRoomOver) {
        static int told;
        if (told++ < 5) CLDLog(@"tab bar: out of a LIVE room (TikTok's own is up: %@, alpha %.2f)", NSStringFromCGRect([bar convertRect:bar.bounds toView:nil]), bar.alpha);
    }
    gRoomOver = over;
    [UIView animateWithDuration:0.16 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionCurveEaseOut
                     animations:^{ cap.alpha = to; cap.topPlus.alpha = to; } completion:nil];
}
void CLDRoomNote(UIViewController *room, BOOL up) {   // CLDBarLive.x
    if (!gRooms) gRooms = [NSHashTable weakObjectsHashTable];
    if (up) [gRooms addObject:room]; else [gRooms removeObject:room];
    UIView *bar = gCapsule.tabBar;
    if (bar) CLDRoomKeep(bar);
}
void CLDRoomAgain(void) {   // CLDBarLive.x: the rooms on screen have not changed, TikTok's bar may have
    UIView *bar = gRooms.count ? gCapsule.tabBar : nil;
    if (bar) CLDRoomKeep(bar);
}

%group M3TabBar
%hook AWETabBarHeightConfig
+ (BOOL)foldScreenUIEnabled { return CLDFlatNamesHeight() ? YES : %orig; }
+ (double)foldScreenTabBarHeight { return CLDFlatNamesHeight() ? kFlatTall : %orig; }
%end
%hook TTKTabBarController
- (double)heightForTabBar { return CLDFlatBarHeight(%orig); }
%end
%hook TTKTabBar
// Liquid Glass: TikTok repaints its bar (theme, Friends' see-through) — the colour is kept for another design.
- (void)setBackgroundColor:(UIColor *)c {
    UIView *bar = (UIView *)self;
    if (objc_getAssociatedObject(bar, kBarKey) && objc_getAssociatedObject(bar, kBareKey)) {
        if (c && ![c isEqual:UIColor.clearColor]) objc_setAssociatedObject(bar, kBareKey, c, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        %orig(UIColor.clearColor);
        return;
    }
    %orig;
}
- (void)setHidden:(BOOL)hidden {
    BOOL was = ((UIView *)self).hidden;
    %orig;
    if (was != ((UIView *)self).hidden) [(CLDM3TabBar *)objc_getAssociatedObject(self, kBarKey) placeUnderNow];
}
- (void)setAlpha:(CGFloat)alpha {
    BOOL was = ((UIView *)self).alpha > 0.01;
    %orig;
    if (was != (((UIView *)self).alpha > 0.01)) [(CLDM3TabBar *)objc_getAssociatedObject(self, kBarKey) placeUnderNow];
}
// «+» up top (tabbar.plus 2 / 3) sits outside the bar's bounds: touches there are the bar's too.
- (BOOL)pointInside:(CGPoint)p withEvent:(UIEvent *)e {
    if (gRoomOver && gCapsule.tabBar == (UIView *)self) return NO;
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
        if (bar.window) { gCapsule = cap; CLDAvatarWatch(); }
        if (cap.superview != bar) [bar addSubview:cap];
        CLDFront(bar, cap);
        [cap placeNativeIn:bar];   // 16.12: iOS 26 glass over the capsule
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
        // 2.1.89: 52 tall, 8 pt from the edges (the reference)
        // 2.1.24 (owner: «LG таббар как у эталона 1:1»): Liquid Glass floats as the reference's — 18 pt from the edges
        BOOL glassBar = CLDBarDesign() == 1;
        // 2.1.99 (owner: «таббар … сделай прям 1в1, и положение таббара тоже»): the reference's rule — the capsule is centred on
        // the row of tabs (the bar less the home indicator's inset), 6 pt shorter than that row, at most 52 (glass 58)
        CGFloat tabRow = bb.size.height - (indicator ? bar.safeAreaInsets.bottom : 0);
        if (tabRow < 36 || tabRow > bb.size.height) tabRow = MIN(bb.size.height, 49);
        CGFloat capH = MIN(tabRow - 6, glassBar ? 58 : 52);
        // 2.1.117 (owner 09.12: «таббар сделай более побольше в высоту, и сделай пониже по позиции», «иконки на стеклянном таббаре
        // обрезаются сверху»): on a home-indicator phone the glass capsule was the row less 6 — 43 pt, and an icon of 24 with
        // its title (Nunito: 15) had 1 pt above it, cut by the round corner. It is 60 pt now, its foot 18 pt above the
        // screen's edge (was 37), its top where it was.
        // 2.1.121 (owner 10.12: «таббар ещё пошире в высоту и чуть ниже по положению»): 64 pt, its foot 12 pt above the edge
        // 2.1.126 (owner 10.12: «сделай ещё потолще в высоту таббар»; his dump: the Material capsule was 43 pt, the row less 6):
        // on home-indicator phones both designs are tall now — glass 68, Material 60 — the foot 12 pt above the screen's edge
        // 2.1.127 (owner 10.12: «сделай таббар чуть меньше в высоту, что-то среднее между этой версией и прошлой»): glass 66
        // (was 64, then 68), Material 52 (was 43, then 60)
        // 2.1.131 (owner, Saved 320334: «чуть ещё меньше в высоту таббар сделай»): glass 62 (was 66)
        BOOL tallGlass = indicator;
        if (tallGlass) capH = glassBar ? 62 : 52;
        // 22.12 (lg.png 700 × 94, «пересчитывай относительно реальной ширины»): the glass capsule is 94/700 of its width (no
        // titles under the icons now), at least 48 so a finger still has room
        if (glassBar) {
            CGFloat winW = MIN(bar.window ? bar.window.bounds.size.width : bb.size.width, kWideBar + 36);
            capH = MAX(48, round((winW - 36) * 94.0 / 700.0));
            if (!tallGlass) capH = MIN(capH, tabRow - 2);
        }
        // «Друзья» (owner 0.42, photo 6): there TikTok makes its bar see-through and lays the
        // video's caption down into the bar's lower part — a full capsule covered it. With the
        // bar's own background gone the capsule is slimmer and hugs the top edge.
        BOOL seeThrough = NO;
        for (UIView *v in bar.subviews) {
            if (!CLDClassHas(v.class, @"BackgroundView")) continue;
            seeThrough = v.hidden || v.alpha < 0.1;
            break;
        }
        // The Friends feed (and with «Liquid Glass» the home feed too, full-screen since 0.105) is lifted above the capsule.
        // 2.1.31 (owner: «в «Друзьях» описание и видео иногда съезжают под таббар»): the feed was measured before the bar
        // knew it was see-through, and nothing measured it again. A change here lays the visible feeds out anew.
        if (gBarSeeThrough != seeThrough) { gBarSeeThrough = seeThrough; CLDRelayoutLifted(); }
        CGFloat capSide = glassBar ? 18 : 8;
        // 2.1.39: placed flat, as the tabs inside it are: TikTok lays its bar out inside its own tab-switch animation, and a
        // capsule sliding there under tabs that were already in place shook
        // 2.1.95 (owner: «чуть вниз таббар опусти»): 6 pt lower on home-indicator phones (11 / 8 from the bar's top)
        CGFloat capY = tallGlass ? MAX(0, bb.size.height - capH - 12) : round((tabRow - capH) / 2.0);
        // 2.1.131 (owner, Saved 320336: «таббар иногда на пару пикселей двигается»): TikTok's bar is not always the same
        // height (a point or two between screens and during its own animations), and the capsule kept a fixed distance from
        // the bar's foot. While the bar sits at the screen's foot the capsule keeps it from the SCREEN's foot instead, on
        // whole pixels.
        if (tallGlass && bar.window) {
            CGRect inWin = [bar convertRect:bb toView:nil];
            CGFloat winH = bar.window.bounds.size.height, scale = bar.window.screen.scale ?: 3;
            // 18.12 (owner, Saved 328091: «таббар подними ещё чуть-чуть выше»): the foot 16 pt above the screen's edge (was 12)
            if (fabs(CGRectGetMaxY(inWin) - winH) < 6) capY = round((winH - 16 - capH - CGRectGetMinY(inWin)) * scale) / scale;
        }
        CGRect capF = CGRectMake(capSide, capY, bb.size.width - capSide * 2, capH);
        // 18.12 (owner, Saved 328095: «он иногда на пару пикселей за экран заходит с одной стороны»): TikTok's bar is at times
        // a little wider than the screen or shifted during its own animations, and the capsule kept its side gaps from the
        // bar. Its sides are kept capSide from the WINDOW's edges.
        if (bar.window) {
            CGRect inWin = [bar convertRect:bb toView:nil];
            CGFloat winW = bar.window.bounds.size.width;
            if (winW > 200 && fabs(inWin.size.width - winW) < 80 && CLDBarHome(inWin)) {
                capF.origin.x = capSide - CGRectGetMinX(inWin);
                capF.size.width = winW - capSide * 2;
            }
        }
        // 24.12 (owner, iPad photo 337210: «таббар на айпад, что за ужас»): the capsule ran along the whole iPad, and as its
        // height and icons are parts of its width it grew to 150 pt. On a wide screen it keeps a large phone's width, in the middle.
        if (capF.size.width > kWideBar + 60) {
            capF.origin.x += round((capF.size.width - kWideBar) / 2);
            capF.size.width = kWideBar;
        }
        if (CLDM3FlatBar()) {
            // 22.12 (owner's video: «не пропадает подложка под ним»): the Material 3 bar is the strip itself — the screen's whole
            // width from the bar's top down to the screen's foot, on its own ground, on every tab
            capF = CGRectMake(0, 0, bb.size.width, bb.size.height);
            if (bar.window) {
                CGRect inWin = [bar convertRect:bb toView:nil];
                CGFloat winW = bar.window.bounds.size.width, winH = bar.window.bounds.size.height;
                if (winW > 200 && fabs(inWin.size.width - winW) < 80 && CLDBarHome(inWin)) { capF.origin.x = -CGRectGetMinX(inWin); capF.size.width = winW; }
                if (CGRectGetMaxY(inWin) < winH && winH - CGRectGetMaxY(inWin) < 40) capF.size.height = winH - CGRectGetMinY(inWin);
            }
            // 23.12: 64 in all, at the screen's foot. TikTok's own bar is made that high (AWETabBarHeightConfig above), so the pages end
            // on it; should TikTok keep its bar taller, the strip above the panel takes the page's colour (placeUnder)
            if (CLDFlatIsTall() && capF.size.height > kFlatTall + 0.5 && capF.size.height < 100) {
                capF.origin.y += capF.size.height - kFlatTall;
                capF.size.height = kFlatTall;
            }
        }
        CLDFitBar(bar);
        if (!CGRectEqualToRect(cap.frame, capF)) [UIView performWithoutAnimation:^{ cap.frame = capF; }];
        CLDQuietStockCapsule(bar, cap);
        CLDUnseeStockCapsule(bar, YES);
        // 2.1.82 (owner: «у эталона нет подложки под таббаром нигде, ни в профиле, ни в рекомендациях»): no strip under the
        // capsule in any design (it was only gone with Liquid Glass)
        CLDBareBar(bar, YES);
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
                CLDFrontAll(bar, cap.topPlus && cap.topPlus.superview == bar && !cap.topPlus.hidden ? @[cap.topPlus, b] : @[b]);
            } else {
                b.alpha = 0;
            }
        }
        if (gRooms.count || gRoomOver) CLDRoomKeep(bar);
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

// 2.1.138 (outside report on 2.3.1, Saved 321538 №5): in TikTok 48 the count is an object (a number), and the hook read it as
// an integer — the address went into the mod's counter. Read by the argument's real type; passed on to TikTok untouched.
static NSInteger CLDDotCount(id me, SEL sel, void *raw) {
    Method m = class_getInstanceMethod(object_getClass(me), sel);
    char t[8] = {0};
    if (m) method_getArgumentType(m, 3, t, sizeof t);
    if (t[0] == '@') {
        id o = (__bridge id)raw;
        return [o respondsToSelector:@selector(integerValue)] ? [o integerValue] : 0;
    }
    return (NSInteger)(intptr_t)raw;
}
%hook TTKTabBarButton
- (void)layoutSubviews {
    %orig;
    if (objc_getAssociatedObject(self, kGhostKey)) for (UIView *sv in ((UIView *)self).subviews) sv.alpha = 0;
}
- (void)setShowsUnreadDot:(BOOL)show withCount:(void *)count {
    %orig;
    objc_setAssociatedObject(self, kUnreadKey, @[@(show), @(CLDDotCount(self, _cmd, count))], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CLDScheduleSync(CLDBarOf((UIView *)self));
}
- (void)setShowsUnreadDot:(BOOL)show withCount:(void *)count maxShowCount:(void *)max {
    %orig;
    objc_setAssociatedObject(self, kUnreadKey, @[@(show), @(CLDDotCount(self, _cmd, count))], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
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

static BOOL CLDHoldsControl(UIView *v) {
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:v];
    for (int n = 0; q.count && n < 200; n++) {
        UIView *x = q.firstObject; [q removeObjectAtIndex:0];
        if ([x isKindOfClass:UIControl.class] || x.gestureRecognizers.count) return YES;
        [q addObjectsFromArray:x.subviews];
    }
    return NO;
}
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
    // 2.1.48 (owner: «баннер дёргается, когда свайпаешь профиль вниз»): pulling the profile down moved the banner down and
    // the scale was worked out again on every frame, a frame late. The gap of the resting profile is kept; a bigger one
    // (a pull) changes nothing.
    static const void *kRestGapKey = &kRestGapKey;
    NSNumber *rest = objc_getAssociatedObject(banner, kRestGapKey);
    if (rest && gap > rest.doubleValue + 1) return;
    objc_setAssociatedObject(banner, kRestGapKey, @(gap), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CGFloat sc = (h + gap) / h;
    banner.transform = CGAffineTransformConcat(CGAffineTransformMakeScale(sc, sc), CGAffineTransformMakeTranslation(0, -gap / 2));

    NSHashTable *hid = objc_getAssociatedObject(banner, kBannerStripsKey);
    if (!hid) { hid = [NSHashTable weakObjectsHashTable]; objc_setAssociatedObject(banner, kBannerStripsKey, hid, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    for (UIView *v in hid.allObjects) if (CLDHoldsControl(v)) { v.alpha = 1; [hid removeObject:v]; }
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
            // 2.1.48 (owner: «кнопка назад в профиле не работает»): a strip that holds controls (the bar with «‹») is never
            // hidden: at alpha 0 its buttons took no touches.
            if (![banner isDescendantOfView:v] && CGRectGetMinY(r) <= 1 && CGRectGetMaxY(r) <= gap + 2 && r.size.height >= 10
                && r.size.width >= win.bounds.size.width * 0.9 && a >= 0.9 && v.alpha > 0.01 && ![hid containsObject:v] && !CLDHoldsControl(v)) {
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
// 2.1.91 (owner's photo 09.12: a black band under the banner in the light theme): the first opaque view above the banner can
// be one of TikTok's black containers. A page colour against the theme (dark on the light one, near white on the dark one)
// is never the page: the theme's own background is used then.
static UIColor *CLDThemeGround(UIView *banner) {
    UIColor *c = [CLDProfileGround(banner) resolvedColorWithTraitCollection:banner.traitCollection];
    CGFloat r = 0, g = 0, b = 0;
    [c getRed:&r green:&g blue:&b alpha:NULL];
    CGFloat lum = 0.299 * r + 0.587 * g + 0.114 * b;
    BOOL dark = banner.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
    if ((!dark && lum < 0.35) || (dark && lum > 0.75)) return [UIColor.systemBackgroundColor resolvedColorWithTraitCollection:banner.traitCollection];
    return c;
}
// 2.1.40 (owner: «вместо плавного градиента перехода к баннеру просто чёрная полоска, и не совпадает с цветом профиля»):
// the first opaque view above the banner is not always what shows under it (a black container, while the page under the
// banner is accent-tinted grey). The colour is now taken from the screen itself: three points a little under the
// picture (its left edge, middle and right edge), the median by brightness, worked out again only when the picture,
// the theme or the accent changes.
static const void *kBannerGroundKey = &kBannerGroundKey;
static UIColor *CLDScreenColorAt(UIWindow *win, CGPoint p) {
    unsigned char px[4] = {0};
    CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(px, 1, 1, 8, 4, sp, kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(sp);
    if (!ctx) return nil;
    CGContextTranslateCTM(ctx, -p.x, -p.y);
    [win.layer renderInContext:ctx];
    CGContextRelease(ctx);
    if (px[3] < 200) return nil;
    return [UIColor colorWithRed:px[0] / 255.0 green:px[1] / 255.0 blue:px[2] / 255.0 alpha:1];
}
// 2.1.47 (owner: «не пофикшен, что вместо перехода к баннеру плавного просто полоска чёрная»): the colour was read 3 pt
// under the picture, and there TikTok often has a dark band (the banner view's own lower part, or a container showing
// through) before the page starts: the fade went to black and the band stayed. Now two columns of the screen are read
// under the banner (one render each), down to 56 pt: the page's colour is where both settle, the band above it is the
// strip, and the strip is filled with the page's colour (a layer right above the banner, under the header's content).
static const void *kBannerStripFillKey = &kBannerStripFillKey;
@interface CLDWeakView : NSObject
@property (nonatomic, weak) UIView *view;
@end
@implementation CLDWeakView
@end
static BOOL CLDScreenColumn(UIWindow *win, CGFloat x, CGFloat y0, int n, uint8_t *out) {
    CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(out, 1, (size_t)n, 8, 4, sp, kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(sp);
    if (!ctx) return NO;
    CGContextTranslateCTM(ctx, 0, n);
    CGContextScaleCTM(ctx, 1, -1);
    CGContextTranslateCTM(ctx, -x, -y0);
    [win.layer renderInContext:ctx];
    CGContextRelease(ctx);
    return YES;
}
static CGFloat CLDPxDist(const uint8_t *a, const uint8_t *b) {
    return (fabs((double)a[0] - b[0]) + fabs((double)a[1] - b[1]) + fabs((double)a[2] - b[2])) / (3 * 255.0);
}
// The page's colour under the banner and how tall the band between them is (0: none).
// 2.1.48 (owner's photo 4: the band still there): the right-hand column ran through the avatar and its glow (the side-avatar
// header), the two columns never agreed and the old 3 pt sample (the band itself) was used. Two columns close to one edge
// are read now, the left edge first, then the right one; the page is where the pair settles in its lower half.
// 24.12 (Saved 337110: a header the colour of a video's cover; 337213: «почему баннер не сливается с фоном», a black foot over a
// blue-grey page): the rows read from the screen were a cover's in a short header, and a page read before its tint had landed
// stayed for good. The page is asked first: the topmost full-width opaque ground there. That costs a look at a few views, not
// a picture of the window, so it is looked at every time.
static BOOL CLDAgainstTheme(UIColor *c, BOOL dark) {
    CGFloat r = 0, g = 0, b = 0;
    if (![c getRed:&r green:&g blue:&b alpha:NULL]) return YES;
    CGFloat lum = 0.299 * r + 0.587 * g + 0.114 * b, span = MAX(r, MAX(g, b)) - MIN(r, MIN(g, b));
    return (dark ? lum > 0.40 : lum < 0.60) || span > 0.35;
}
static void CLDPageGroundAt(UIView *v, UIView *banner, CGPoint p, CGFloat least, UIColor *__strong *found, int depth) {
    if (v == banner || v.hidden || v.alpha < 0.05 || depth > 40) return;
    CGRect r = [v convertRect:v.bounds toView:nil];
    BOOL holds = CGRectContainsPoint(r, p);
    if (!holds && v.clipsToBounds) return;
    if (r.size.width < least && r.size.width > 0) return;
    CGColorRef bg = v.layer.backgroundColor;
    if (holds && v.alpha > 0.98 && bg && CGColorGetAlpha(bg) > 0.98 && ![v isKindOfClass:UIImageView.class] && ![v isKindOfClass:UIWindow.class]) *found = [UIColor colorWithCGColor:bg];
    for (UIView *s in v.subviews) CLDPageGroundAt(s, banner, p, least, found, depth + 1);
}
static UIColor *CLDPageByViews(UIView *banner, CGRect pic) {
    UIWindow *win = banner.window;
    CGFloat y = CGRectGetMaxY(pic) + 96;
    if (!win || y < 0 || y > win.bounds.size.height - 60) return nil;
    UIColor *c = nil;
    CLDPageGroundAt(win, banner, CGPointMake(CGRectGetMinX(pic) + 2, y), win.bounds.size.width * 0.9, &c, 0);
    return c && !CLDAgainstTheme(c, banner.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark) ? c : nil;
}
static BOOL CLDSameGround(UIColor *a, UIColor *b) {
    CGFloat x[3] = {0}, y[3] = {0};
    if (!a || !b || ![a getRed:&x[0] green:&x[1] blue:&x[2] alpha:NULL] || ![b getRed:&y[0] green:&y[1] blue:&y[2] alpha:NULL]) return NO;
    return fabs(x[0] - y[0]) + fabs(x[1] - y[1]) + fabs(x[2] - y[2]) < 0.02;
}
static UIColor *CLDBannerPageUnder(UIWindow *win, CGRect pic, CGFloat bottom, UIColor *known, CGFloat *strip) {
    enum { N = 110 };   // 2.1.65 (owner's photo: the fade went into a dark band, the page was the colour below it): deeper
    uint8_t A[N * 4], B[N * 4];
    if (bottom + N > win.bounds.size.height - 2) return nil;
    const CGFloat sides[2][2] = { { 0.010, 0.026 }, { 0.990, 0.974 } };   // inside the 15 pt margin TikTok keeps its text in
    for (int side = 0; side < 2; side++) {
        memset(A, 0, sizeof A); memset(B, 0, sizeof B);
        if (!CLDScreenColumn(win, CGRectGetMinX(pic) + pic.size.width * sides[side][0], bottom, N, A)) continue;
        if (!CLDScreenColumn(win, CGRectGetMinX(pic) + pic.size.width * sides[side][1], bottom, N, B)) continue;
        // the page: the deepest rows where both columns agree, are opaque and stay the same for 4 rows
        const uint8_t *g = NULL;
        uint8_t kn[4] = {0, 0, 0, 255};
        if (known) {
            CGFloat kr = 0, kg = 0, kb = 0;
            [known getRed:&kr green:&kg blue:&kb alpha:NULL];
            kn[0] = (uint8_t)lround(MAX(0, MIN(1, kr)) * 255); kn[1] = (uint8_t)lround(MAX(0, MIN(1, kg)) * 255); kn[2] = (uint8_t)lround(MAX(0, MIN(1, kb)) * 255);
            for (int i = 0; i < N && !g; i++) if (CLDPxDist(A + i * 4, kn) < 0.03) g = kn;   // the page is there to be reached
        }
        for (int i = N - 1; i >= N / 2 && !g; i--) {
            if (A[i * 4 + 3] < 200 || B[i * 4 + 3] < 200 || CLDPxDist(A + i * 4, B + i * 4) > 0.05) continue;
            BOOL steady = YES;
            for (int k = 1; k <= 5 && steady; k++) steady = CLDPxDist(A + i * 4, A + (i - k) * 4) < 0.04;
            if (steady) g = A + i * 4;
        }
        if (!g) continue;
        int band = 0;
        while (band < N / 2 && (CLDPxDist(A + band * 4, g) > 0.06 || CLDPxDist(B + band * 4, g) > 0.06)) band++;
        if (strip) *strip = band;
        static int told;
        if (told++ < 2) CLDLog(@"banner: page colour read at the %@ edge, band %d pt", side ? @"right" : @"left", band);
        return [UIColor colorWithRed:g[0] / 255.0 green:g[1] / 255.0 blue:g[2] / 255.0 alpha:1];
    }
    return nil;
}
static UIColor *CLDBannerGround(UIView *banner, UIImageView *pic, CGFloat *stripOut) {
    UIWindow *win = banner.window;
    // 2.1.48 (owner: «свайпы в профиле не работают, всё дёргается»; «баннер дёргается, когда свайпаешь профиль вниз»): the
    // key held the picture's width on screen, which changes on every frame of a pull (the banner stretches), so each frame
    // rendered the whole window two or three times. The key is the picture and the theme only; a look is at most twice a
    // second, and never while the profile moves.
    NSString *sig = [NSString stringWithFormat:@"%p|%ld|%.3f", pic.image, (long)banner.traitCollection.userInterfaceStyle, CLDAccentHue()];
    NSArray *have = objc_getAssociatedObject(banner, kBannerGroundKey);
    CFTimeInterval now = CACurrentMediaTime();
    if (have.count >= 5 && now - [have[3] doubleValue] < 0.5) { if (stripOut) *stripOut = [have[4] doubleValue]; return have[1]; }
    for (UIView *v = banner.superview; v; v = v.superview) {
        if (![v isKindOfClass:UIScrollView.class]) continue;
        UIScrollView *sv = (UIScrollView *)v;
        if ((sv.isTracking || sv.isDragging || sv.isDecelerating) && have.count >= 5) { if (stripOut) *stripOut = [have[4] doubleValue]; return have[1]; }
    }
    // the same picture and theme: kept, but looked at again twice in the first seconds (the accent tint of the page may
    // land after the picture)
    CGRect picNow = [pic convertRect:pic.bounds toView:nil];
    UIColor *known = CLDPageByViews(banner, picNow);
    BOOL moved = known && have.count >= 5 && !CLDSameGround(known, have[1]);
    if (!moved && [have.firstObject isEqual:sig] && ([have[2] integerValue] >= 3 || now - [have[3] doubleValue] < 0.6)) {
        if (stripOut) *stripOut = [have[4] doubleValue];
        return have[1];
    }
    NSInteger tries = !moved && [have.firstObject isEqual:sig] ? [have[2] integerValue] + 1 : 1;
    UIColor *out = nil;
    CGFloat strip = 0;
    // 2.1.89 (owner's photo: on the light theme the header under the banner black, the counts unreadable): the screen
    // was read with our own fade and strip fill on it — once a dark moment was read (the page not drawn yet), the fill
    // went dark and every later look read that fill back. They are left out of the picture now.
    CALayer *ownFade = objc_getAssociatedObject(banner, kBannerFadeKey), *ownFill = objc_getAssociatedObject(banner, kBannerStripFillKey);
    BOOL fadeWas = ownFade.hidden, fillWas = ownFill.hidden;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    ownFade.hidden = YES; ownFill.hidden = YES;
    if (win) {
        CGRect r = [pic convertRect:pic.bounds toView:nil];
        CGRect br = [banner convertRect:banner.bounds toView:nil];
        CGFloat bottom = MAX(CGRectGetMaxY(r), MIN(CGRectGetMaxY(br), CGRectGetMaxY(r) + 80));
        out = CLDBannerPageUnder(win, r, bottom, known, &strip);
        if (out) strip += bottom - CGRectGetMaxY(r);   // the banner's own part under the picture is band too
        if (known) out = known;
        CGFloat y = CGRectGetMaxY(r) + 3;
        if (!out && y > 0 && y < win.bounds.size.height - 2) {
            NSMutableArray<UIColor *> *got = [NSMutableArray array];
            for (NSNumber *fx in @[@0.02, @0.5, @0.98]) {
                UIColor *c = CLDScreenColorAt(win, CGPointMake(CGRectGetMinX(r) + r.size.width * fx.doubleValue, y));
                if (c) [got addObject:c];
            }
            [got sortUsingComparator:^NSComparisonResult(UIColor *a, UIColor *b) {
                CGFloat ra = 0, ga = 0, ba = 0, rb = 0, gb = 0, bb = 0;
                [a getRed:&ra green:&ga blue:&ba alpha:NULL]; [b getRed:&rb green:&gb blue:&bb alpha:NULL];
                CGFloat la = 0.299 * ra + 0.587 * ga + 0.114 * ba, lb = 0.299 * rb + 0.587 * gb + 0.114 * bb;
                return la < lb ? NSOrderedAscending : la > lb ? NSOrderedDescending : NSOrderedSame;
            }];
            if (got.count) out = got[got.count / 2];
        }
    }
    ownFade.hidden = fadeWas; ownFill.hidden = fillWas;
    [CATransaction commit];
    // A page colour that is against the theme (near black on the light one, near white on the dark one) is not the page.
    if (out) {
        CGFloat rr = 0, gg = 0, bb = 0;
        [out getRed:&rr green:&gg blue:&bb alpha:NULL];
        CGFloat lum = 0.299 * rr + 0.587 * gg + 0.114 * bb;
        BOOL dark = banner.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
        if (CLDAgainstTheme(out, dark)) {
            static int told;
            if (told++ < 3) CLDLog(@"banner: page colour %.2f is against the %@ theme — the theme's page colour instead", lum, dark ? @"dark" : @"light");
            out = CLDThemeGround(banner);   // kept, so TikTok's fade takes it too
            strip = 0;
        }
    }
    if (!out) return CLDThemeGround(banner);
    objc_setAssociatedObject(banner, kBannerGroundKey, @[sig, out, @(tries), @(now), @(strip)], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    static int told;
    if (strip > 0.5 && told++ < 3) CLDLog(@"banner: %.0f pt band under the banner filled with the page colour", strip);
    if (stripOut) *stripOut = strip;
    return out;
}
// The page colour found under this banner (nil: not looked at yet); TikTok's own fades take it too (CLDAccentTint.x).
UIColor *CLDBannerPageColor(UIView *banner) {
    NSArray *have = objc_getAssociatedObject(banner, kBannerGroundKey);
    return have.count > 1 && [have[1] isKindOfClass:UIColor.class] ? have[1] : nil;
}
// 24.12 (report E957A895: in a scrolled profile the videos' covers showed through the header, under the clock and «‹»). TikTok lays
// a frosted veil over the whole header and paints no bar of its own in a profile with a background. The mod takes that veil
// away so the banner shows, and below the picture nothing solid was left between the header and the list that goes under it.
// The page's colour lies there now, from the picture's foot to the header's, while the header is scrolled up; at rest the
// page itself is behind it and nothing changes.
static const void *kBannerBaseKey = &kBannerBaseKey;
static void CLDBannerBaseShow(UIView *header) {
    CALayer *base = objc_getAssociatedObject(header, kBannerBaseKey);
    if (!base || !header.window) return;
    UIView *sup = (UIView *)base.superlayer.delegate;
    BOOL up = [sup isKindOfClass:UIView.class] && [header convertPoint:header.bounds.origin toView:nil].y < -1;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (up) {
        CGRect f = base.frame;
        CGFloat foot = CGRectGetMaxY([header convertRect:header.bounds toView:sup]), h = MAX(0, foot - f.origin.y);
        if (fabs(h - f.size.height) > 0.5) { f.size.height = h; base.frame = f; }
    }
    if (base.hidden == up) base.hidden = !up;
    [CATransaction commit];
}
static UIView *CLDProfileHeaderOf(UIView *v) {
    static Class c;
    if (!c) c = NSClassFromString(@"TTKProfileHeaderTopContainerView");
    for (UIView *p = v.superview; p && c; p = p.superview) if ([p isKindOfClass:c]) return p;
    return nil;
}
static void CLDBannerBase(UIView *banner, UIImageView *pic, UIColor *ground) {
    UIView *header = CLDProfileHeaderOf(banner), *sup = banner.superview;
    CALayer *base = objc_getAssociatedObject(banner, kBannerBaseKey);
    if (!pic || !header || sup.subviews.firstObject != banner) {   // the header's own content must lie over it
        [base removeFromSuperlayer];
        objc_setAssociatedObject(banner, kBannerBaseKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (header && objc_getAssociatedObject(header, kBannerBaseKey) == base) objc_setAssociatedObject(header, kBannerBaseKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    if (!base) {
        base = [CALayer layer];
        base.name = @"cld.bannerBase";
        base.hidden = YES;
        objc_setAssociatedObject(banner, kBannerBaseKey, base, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    CGRect all = [header convertRect:header.bounds toView:sup];
    CGFloat from = CGRectGetMaxY([banner convertRect:pic.frame toView:sup]) - 1;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    base.frame = CGRectMake(all.origin.x, from, all.size.width, MAX(0, CGRectGetMaxY(all) - from));
    base.backgroundColor = ground.CGColor;
    if (base.superlayer != sup.layer) { [base removeFromSuperlayer]; [sup.layer insertSublayer:base above:banner.layer]; }
    [CATransaction commit];
    if (objc_getAssociatedObject(header, kBannerBaseKey) != base) {
        objc_setAssociatedObject(header, kBannerBaseKey, base, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        static int told;
        if (told++ < 3) CLDLog(@"banner: a base under the scrolled header, %.0f pt from %.0f", base.frame.size.height, from);
    }
    CLDBannerBaseShow(header);
}
static void CLDBannerFade(UIView *banner, UIImageView *pic) {
    CAGradientLayer *g = objc_getAssociatedObject(banner, kBannerFadeKey);
    CALayer *fill = objc_getAssociatedObject(banner, kBannerStripFillKey);
    if (!pic) {
        [g removeFromSuperlayer]; objc_setAssociatedObject(banner, kBannerFadeKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [fill removeFromSuperlayer]; objc_setAssociatedObject(banner, kBannerStripFillKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CLDBannerBase(banner, nil, nil);
        return;
    }
    if (!g) {
        g = [CAGradientLayer layer];
        g.name = @"cld.bannerFade";
        objc_setAssociatedObject(banner, kBannerFadeKey, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    // the fade and the fill are left out of the sample (their own colour must not count)
    CALayer *base = objc_getAssociatedObject(banner, kBannerBaseKey);
    BOOL was = g.hidden, fillWas = fill.hidden, baseWas = base.hidden;
    g.hidden = YES;
    fill.hidden = YES;
    base.hidden = YES;
    CGFloat strip = 0;
    UIColor *ground = CLDBannerGround(banner, pic, &strip);
    g.hidden = was;
    fill.hidden = fillWas;
    base.hidden = baseWas;
    CLDBannerBase(banner, pic, ground);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    CGRect b = pic.frame;
    // over the picture's lower 55 %, and on down over the banner's own part under it (solid there)
    CGFloat top = CGRectGetMaxY(b) - b.size.height * 0.55, low = MAX(CGRectGetMaxY(b), MIN(CGRectGetMaxY(banner.bounds), CGRectGetMaxY(b) + 80));
    CGFloat H = MAX(1, low - top + 1), k = (CGRectGetMaxY(b) - top) / H;
    g.colors = @[(id)[ground colorWithAlphaComponent:0].CGColor, (id)[ground colorWithAlphaComponent:0.62].CGColor, (id)ground.CGColor, (id)ground.CGColor];
    g.locations = @[@0, @(0.55 * k), @(k), @1];
    g.frame = CGRectMake(b.origin.x, top, b.size.width, H);
    if (g.superlayer != banner.layer) [banner.layer addSublayer:g];   // 2.1.54: kept on top by zPosition, no reordering loop
    if (g.zPosition != 800) g.zPosition = 800;
    // 2.1.48: the band may be a dark plate of TikTok's lying OVER the banner (then a fill under it does not show): the
    // topmost opaque full-width view of the band's colour at the band takes the page's colour (its own is kept)
    static const void *kBandViewKey = &kBandViewKey, *kBandSigKey = &kBandSigKey, *kBandOrigKey = &kBandOrigKey;
    UIWindow *win = banner.window;
    CGRect picOnScreen = [pic convertRect:pic.bounds toView:nil];
    NSString *bandSig = [NSString stringWithFormat:@"%.0f|%@", strip, ground];
    if (win && strip > 0.5 && ![objc_getAssociatedObject(banner, kBandSigKey) isEqual:bandSig]) {
        objc_setAssociatedObject(banner, kBandSigKey, bandSig, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CGPoint p = CGPointMake(CGRectGetMinX(picOnScreen) + 3, CGRectGetMaxY(picOnScreen) + MIN(strip / 2, 6));
        BOOL fh = fill.hidden;
        fill.hidden = YES;
        UIColor *bandColor = CLDScreenColorAt(win, p);
        fill.hidden = fh;
        CGFloat br = 0, bg = 0, bb = 0;
        [bandColor getRed:&br green:&bg blue:&bb alpha:NULL];
        __block UIView *top = nil;
        __block int seen = 0;
        __block void (^walk)(UIView *);
        void (^visit)(UIView *) = ^(UIView *v) {
            if (seen++ > 1500 || v.hidden || v.alpha < 0.05) return;
            CGRect r = [v convertRect:v.bounds toView:nil];
            if (!CGRectContainsPoint(r, p)) { if (v.clipsToBounds) return; }
            else if (v != banner && ![v isDescendantOfView:banner] && r.size.height <= 80 && r.size.width >= win.bounds.size.width * 0.9) {
                CGFloat r2 = 0, g2 = 0, b2 = 0, a2 = 0;
                if ([v.backgroundColor getRed:&r2 green:&g2 blue:&b2 alpha:&a2] && a2 > 0.9 && fabs(r2 - br) + fabs(g2 - bg) + fabs(b2 - bb) < 0.18) top = v;
            }
            for (UIView *c in v.subviews) walk(c);
        };
        walk = visit;
        if (bandColor) visit(win);
        walk = nil;
        UIView *old = ((CLDWeakView *)objc_getAssociatedObject(banner, kBandViewKey)).view;
        if (old && old != top) {
            id orig = objc_getAssociatedObject(old, kBandOrigKey);
            old.backgroundColor = orig == NSNull.null ? nil : orig;
            objc_setAssociatedObject(old, kBandOrigKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        CLDWeakView *box = [CLDWeakView new];
        box.view = top;
        objc_setAssociatedObject(banner, kBandViewKey, top ? box : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (top) CLDLog(@"banner: band is %@ %@, given the page colour", NSStringFromClass(top.class), NSStringFromCGRect([top convertRect:top.bounds toView:nil]));
    }
    UIView *bandView = ((CLDWeakView *)objc_getAssociatedObject(banner, kBandViewKey)).view;
    if (bandView) {
        if (!objc_getAssociatedObject(bandView, kBandOrigKey))
            objc_setAssociatedObject(bandView, kBandOrigKey, bandView.backgroundColor ?: (id)NSNull.null, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (![bandView.backgroundColor isEqual:ground]) bandView.backgroundColor = ground;
    }
    // the band below the banner: a fill right above the banner in its superview (the header's content stays on top)
    CGFloat below = strip - (low - CGRectGetMaxY(b));
    UIView *sup = banner.superview;
    if (below > 0.5 && below <= 96 && sup) {
        if (!fill) {
            fill = [CALayer layer];
            fill.name = @"cld.bannerStrip";
            objc_setAssociatedObject(banner, kBannerStripFillKey, fill, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        CGRect inSup = [banner convertRect:CGRectMake(b.origin.x, low - 1, b.size.width, below + 2) toView:sup];
        fill.frame = inSup;
        fill.backgroundColor = ground.CGColor;
        fill.hidden = NO;
        if (fill.superlayer != sup.layer) { [fill removeFromSuperlayer]; [sup.layer insertSublayer:fill above:banner.layer]; }
    } else if (fill) {
        [fill removeFromSuperlayer];
        objc_setAssociatedObject(banner, kBannerStripFillKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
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
%hook TTKProfileHeaderTopContainerView
- (void)onDidScrollVertical:(id)scroll {
    %orig;
    @try { CLDBannerBaseShow((UIView *)self); } @catch (__unused NSException *e) {}
}
- (void)updateFrame:(CGRect)frame isForce:(BOOL)force {
    %orig;
    @try { CLDBannerBaseShow((UIView *)self); } @catch (__unused NSException *e) {}
}
%end
%hook _TtC25TikTokProfilePlatformImpl24TTKProfileBackgroundView
- (void)layoutSubviews {
    %orig;
    UIView *b = (UIView *)self;
    @try { CLDBannerToTop(b); } @catch (__unused NSException *e) {}   // 2.1.48: in the same pass, not a frame late
    dispatch_async(dispatch_get_main_queue(), ^{
        @try { CLDBannerRevealImage(b); } @catch (__unused NSException *e) {}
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
BOOL CLDFullFeedOn(void);   // CLDTikTokGlass.x (2.1.84)
static void CLDRelayoutLifted(void) {
    dispatch_async(dispatch_get_main_queue(), ^{ for (UIView *v in gLifted.allObjects) if (v.window) [v setNeedsLayout]; });
}

// 2.1.93 (owner: «не пофикшено, что съезжает снизу всё, под таббар описание и т. д.»): the lowest thing was looked for only
// among the layer's own children, and TikTok keeps the caption, the music row and the seek line inside tall containers
// (skipped as «too tall»), so nothing was found and nothing moved; and it was measured only when TikTok laid the layer out,
// not when a caption opened. Now the layer is searched through for what is drawn — text, buttons, pictures, the seek line —
// in its lower part, backgrounds and shades left out; and the visible pages are measured again about twice a second.
static CGFloat CLDLowestContent(UIView *main) {
    CGFloat H = main.bounds.size.height, W = main.bounds.size.width, bottom = 0;
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithArray:main.subviews];
    for (int n = 0; q.count && n < 500; n++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        if (v.hidden || v.alpha < 0.05 || [v isKindOfClass:CLDM3TabBar.class]) continue;
        NSString *cn = NSStringFromClass(v.class);
        if ([cn containsString:@"Gradient"] || [cn containsString:@"Shadow"] || [cn containsString:@"Mask"] || [cn containsString:@"Background"]) continue;
        if ([cn containsString:@"ProgressBar"] || [cn containsString:@"Slider"]) continue;   // 2.1.101: the seek bar is placed on its own
        CGRect r = [v convertRect:v.bounds toView:main];
        if (CGRectGetMaxX(r) < 4 || CGRectGetMinX(r) > W - 4 || r.size.width < 2 || CGRectGetMinY(r) >= H - 1) continue;   // off the page
        BOOL content = ([v isKindOfClass:UILabel.class] && ((UILabel *)v).text.length) || [v isKindOfClass:UIControl.class]
                    || ([v isKindOfClass:UIImageView.class] && ((UIImageView *)v).image) || [v isKindOfClass:UITextView.class];
        if (content && r.size.height < H * 0.5) {
            if (CGRectGetMinY(r) > H * 0.35 && r.size.height >= 2) bottom = MAX(bottom, MIN(H, CGRectGetMaxY(r)));
            continue;
        }
        if (v.subviews.count) [q addObjectsFromArray:v.subviews];
    }
    return bottom;
}
// 2.1.95 (owner: «при перелистывании видео интерфейс чуть дёргается»): the lift was put on a video only once it stood still,
// so each new video came in low and jumped up. Now the capsule's top is taken on the PAGE — where it will be when the page
// stands still (the list's visible top, less where this layer starts on its page) — so a video sliding in already has its
// lift and nothing moves when it stops; a change on a standing video (a caption opened) moves softly.
static UIScrollView *CLDFeedListOf(UIView *v, UIView **cellOut) {
    UIView *cell = v;
    for (UIView *s = v.superview; s; cell = s, s = s.superview)
        if ([s isKindOfClass:UITableView.class] || [s isKindOfClass:UICollectionView.class]) { if (cellOut) *cellOut = cell; return (UIScrollView *)s; }
    return nil;
}
// 2.1.101 (owner's photo 318056: «полоска перемотки вообще вниз за экран ушла, а также странный эффект»): moving the whole
// layer up left TikTok's shade behind the caption ending in a hard line above the capsule, and the seek bar, which is not
// in that layer, stayed at the screen's foot. TikTok has its own way to keep the caption off the foot (the layer's bottom
// offset, used for its see-through bar): the mod adds the capsule's room to it, TikTok lays the caption and the buttons
// out above it and its shade stays whole. Only what is still too low half a second later is lifted the old way.
static const void *kTTOffKey = &kTTOffKey;    // TikTok's own bottom offset of the layer
static const void *kOurOffKey = &kOurOffKey;  // what the mod adds to it
static const void *kOffAtKey = &kOffAtKey;    // when the mod last changed it
static void (*gOrigUpdateOff)(id, SEL, CGFloat);
static void cld_updateBottomOffset(id self, SEL _cmd, CGFloat o) {
    objc_setAssociatedObject(self, kTTOffKey, @(o), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    gOrigUpdateOff(self, _cmd, o + [objc_getAssociatedObject(self, kOurOffKey) doubleValue]);
}
// installed by hand, only when TikTok has both methods with a double (another TikTok: the old lift alone)
static BOOL gCanOffset = NO;
static void CLDHookOffset(void) {
    Class c = objc_getClass("TTKFeedInteractionMainView");
    Method up = c ? class_getInstanceMethod(c, NSSelectorFromString(@"updateBottomOffset:")) : NULL;
    Method cur = c ? class_getInstanceMethod(c, NSSelectorFromString(@"currBottomOffset")) : NULL;
    if (!up || !cur) { CLDLog(@"m3 lift: no bottom offset in this TikTok"); return; }
    char arg[8] = {0}, ret[8] = {0};
    method_getArgumentType(up, 2, arg, sizeof arg);
    method_getReturnType(cur, ret, sizeof ret);
    if (strcmp(arg, "d") || strcmp(ret, "d")) { CLDLog(@"m3 lift: bottom offset is %s / %s, not used", arg, ret); return; }
    gOrigUpdateOff = (void (*)(id, SEL, CGFloat))method_setImplementation(up, (IMP)cld_updateBottomOffset);
    gCanOffset = gOrigUpdateOff != NULL;
}
static BOOL CLDCanOffset(UIView *main) { return gCanOffset && [main isKindOfClass:objc_getClass("TTKFeedInteractionMainView")]; }
static CGFloat CLDTikTokOffset(UIView *main) {
    NSNumber *tt = objc_getAssociatedObject(main, kTTOffKey);
    if (tt) return tt.doubleValue;
    CGFloat cur = ((CGFloat (*)(id, SEL))objc_msgSend)(main, NSSelectorFromString(@"currBottomOffset"));
    CGFloat base = MAX(0, cur - [objc_getAssociatedObject(main, kOurOffKey) doubleValue]);
    objc_setAssociatedObject(main, kTTOffKey, @(base), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return base;
}
static void CLDSetExtraOffset(UIView *main, CGFloat extra) {
    if (fabs([objc_getAssociatedObject(main, kOurOffKey) doubleValue] - extra) < 1) return;
    CGFloat base = CLDTikTokOffset(main);
    objc_setAssociatedObject(main, kOurOffKey, @(extra), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(main, kOffAtKey, @(CACurrentMediaTime()), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    ((void (*)(id, SEL, CGFloat))objc_msgSend)(main, NSSelectorFromString(@"updateBottomOffset:"), base);   // the hook adds `extra`
    static int told;
    if (told++ < 4) CLDLog(@"m3 lift: bottom offset %.0f + %.0f", base, extra);
}
// 2.1.120 (owner 10.12: «перемотка снизу под экраном не пофикшено»): while the seek bar is dragged TikTok shows its scrub
// screen (TTKFeedDragCleanModeView: the time, the frame preview, the caption) placed from the bar's top (`sliderTop`) as
// TikTok laid the bar out — without the lift, so all of it sat at the screen's foot under the capsule. The bars lifted
// here are kept, and the scrub screen gets its slider top less the lift of the bar on screen.
static NSHashTable<UIView *> *gSeekBars;
// 2.1.126 (owner 10.12 + UI dump 318784: «полоса перемотки всё также под экраном»; the bar stood at y 849 though the log said
// «lifted 82 pt»): TikTok sets the bar's transform itself (its thick look while scrubbing) and shows one of its three bars only
// when the finger is already on it — either way the lift was gone. The lift is kept apart from TikTok's own transform and put
// on top of whatever TikTok sets; a bar shown, or a lift lost, is placed again (and every 0.4 s by the lift watch).
// 2.1.127 (owner 10.12 on 2.1.126: «не пофикшено, что перемотка под экраном … только когда под таббаром нет подложки», the
// same from supporters with photos; his log said «lifted 82 pt» again): TikTok also sets the bar's layer transform, past the
// view's setter, and the lift went with it. The lift is now in the bar's place, not its transform: TikTok's own centre is
// kept, and the bar stands `want` higher than that whatever TikTok sets (its centre, its frame, a read-and-set of the lifted
// place counts as no change); TikTok's transform (its thick look while scrubbing) is left alone.
static const void *kSeekWantKey = &kSeekWantKey;     // the lift the mod wants on this bar
static const void *kSeekBaseKey = &kSeekBaseKey;     // TikTok's own centre of it
static BOOL gSeekSetting;
static CGFloat CLDSeekWant(UIView *bar) { return [objc_getAssociatedObject(bar, kSeekWantKey) doubleValue]; }
static CGPoint CLDSeekBase(UIView *bar) {
    NSValue *v = objc_getAssociatedObject(bar, kSeekBaseKey);
    if (v) return v.CGPointValue;
    CGPoint c = bar.center;
    c.y += CLDSeekWant(bar);
    return c;
}
static BOOL CLDSeekHeld(UIView *bar, CGFloat want) {   // the bar stands exactly `want` above TikTok's place
    return fabs(CLDSeekWant(bar) - want) < 1 && fabs(bar.center.y - (CLDSeekBase(bar).y - want)) < 0.5;
}
static void CLDSetSeekLift(UIView *bar, CGFloat want) {
    CGPoint base = CLDSeekBase(bar);
    objc_setAssociatedObject(bar, kSeekBaseKey, [NSValue valueWithCGPoint:base], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(bar, kSeekWantKey, want > 0 ? @(want) : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    gSeekSetting = YES;
    bar.center = CGPointMake(base.x, base.y - MAX(0, want));
    gSeekSetting = NO;
}
// what TikTok asks for → where the bar goes (TikTok's centre is remembered unless it only set the lifted place again)
static CGPoint CLDSeekTake(UIView *bar, CGPoint asked) {
    CGFloat want = CLDSeekWant(bar);
    if (want < 0.5) { objc_setAssociatedObject(bar, kSeekBaseKey, [NSValue valueWithCGPoint:asked], OBJC_ASSOCIATION_RETAIN_NONATOMIC); return asked; }
    CGPoint base = CLDSeekBase(bar);
    if (fabs(asked.y - (base.y - want)) < 0.5 && fabs(asked.x - base.x) < 0.5) return asked;   // the lifted place, set again
    objc_setAssociatedObject(bar, kSeekBaseKey, [NSValue valueWithCGPoint:asked], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return CGPointMake(asked.x, asked.y - want);
}
// 2.1.121 (owner 10.12: «иногда полоска перемотки на своём месте, но обрезанная»): a bar lifted out of its holder's top was
// cut by the holder's clipping. Up to two holders (never a scrolling list) let it show past their edge.
static void CLDKeepSeekBar(UIView *bar) {
    if (!gSeekBars) gSeekBars = [NSHashTable weakObjectsHashTable];
    [gSeekBars addObject:bar];
    if (CLDSeekWant(bar) < 0.5) return;
    UIView *v = bar.superview;
    for (int i = 0; i < 2 && v; i++, v = v.superview) {
        if ([v isKindOfClass:UIScrollView.class] || [v isKindOfClass:UICollectionViewCell.class] || [v isKindOfClass:UITableViewCell.class]) break;
        if (!v.clipsToBounds) continue;
        CGRect r = [bar convertRect:bar.bounds toView:v];
        if (CGRectGetMinY(r) < -0.5 || CGRectGetMaxY(r) > v.bounds.size.height + 0.5) {
            v.clipsToBounds = NO;
            static int told;
            if (told++ < 3) CLDLog(@"m3 lift: seek bar holder %@ no longer cuts it", NSStringFromClass(v.class));
        }
    }
}
static CGFloat CLDSeekLiftOnScreen(UIView *near) {
    CGFloat best = 0;
    for (UIView *bar in gSeekBars.allObjects) {
        if (!bar.window || bar.hidden || (near.window && bar.window != near.window)) continue;
        CGRect r = [bar convertRect:bar.bounds toView:nil];
        // 19.12 (owner, Saved 332573: «этот баг не пофикшен, тут нету текста от тик тока» — no time over the seek bar while it
        // is dragged): every report said «scrub screen slider top … - 0» with the bar lifted 78 pt. A dragged bar is TikTok's
        // thick one, inset from the screen's edges, and «starts at the screen's left edge» (meant to skip the pages beside)
        // threw it out. A bar of this page is told by its middle being on the screen.
        CGFloat midX = CGRectGetMidX(r), W = bar.window.bounds.size.width;
        if (midX < 0 || midX > W || CGRectGetMaxY(r) < 0 || CGRectGetMinY(r) > bar.window.bounds.size.height) continue;
        best = MAX(best, CLDSeekWant(bar));
    }
    return best;
}
// TikTok's seek bar (AWEFeedPlayerBottomProgressBar) lies on the page, outside the layer: its foot goes just above the capsule
static const void *kSeekBarsKey = &kSeekBarsKey;
CGFloat CLDSeekReach(UIView *bar);   // CLDSeekWave.x
// 24.12 (Saved 337942: «таббар перекрывает полоску перемотки снизу»): the bar was placed by TikTok's 2 pt line, and the wave
// drawn over it, 24 pt with its handle, went under the flat bar. `mid`: the bar's middle, `top`: the tab bar's top.
static CGFloat CLDSeekOver(UIView *bar, CGFloat mid, CGFloat top, CGFloat above) {
    return MAX(mid + bar.bounds.size.height / 2 - (top - above), mid + CLDSeekReach(bar) - top);
}
static void CLDLiftSeekBars(UIView *cell, CGFloat capTopCell, CGFloat above) {
    if (!cell) return;
    NSHashTable *bars = objc_getAssociatedObject(cell, kSeekBarsKey);
    if (!bars.allObjects.count) {
        bars = [NSHashTable weakObjectsHashTable];
        Class pb = NSClassFromString(@"AWEFeedPlayerBottomProgressBar");
        NSMutableArray<UIView *> *q = [NSMutableArray arrayWithArray:cell.subviews];
        for (int n = 0; pb && q.count && n < 700; n++) {
            UIView *v = q.firstObject; [q removeObjectAtIndex:0];
            if ([v isKindOfClass:pb]) { [bars addObject:v]; continue; }
            [q addObjectsFromArray:v.subviews];
        }
        objc_setAssociatedObject(cell, kSeekBarsKey, bars, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    for (UIView *bar in bars.allObjects) {
        if (!bar.superview || ([bar isKindOfClass:UIControl.class] && ((UIControl *)bar).isTracking)) continue;
        CGPoint c = [bar.superview convertPoint:CLDSeekBase(bar) toView:cell];   // TikTok's centre (2.1.127: the lift is in the place)
        CGFloat want = MAX(0, MIN(160, CLDSeekOver(bar, c.y, capTopCell, above)));
        CLDKeepSeekBar(bar);
        if (CLDSeekHeld(bar, want)) continue;
        CLDSetSeekLift(bar, want);
        CLDKeepSeekBar(bar);   // 2.1.121: its holder is told at once
    }
}
static void CLDStretchShade(UIView *main);
static const void *CLDCapSeenKey(void) { static char k; return &k; }   // 2.1.122: when the capsule was last over this page
static const void *CLDLastLiftKey(void) { static char k; return &k; }   // 2.1.122: the lift last given to this page
// a page TikTok put back while it was shrunk (or the capsule hidden) gets its last lift again at once, without the slide
static void CLDRestoreLift(UIView *main) {
    CGFloat last = [objc_getAssociatedObject(main, CLDLastLiftKey()) doubleValue];
    CGAffineTransform t = main.transform;
    if (last <= 0 || t.a != 1 || t.d != 1 || t.b != 0 || t.c != 0 || fabs(-t.ty - last) < 3) return;
    [UIView performWithoutAnimation:^{ main.transform = CGAffineTransformMakeTranslation(0, -last); }];
    static int told;
    if (told++ < 3) CLDLog(@"m3 lift: %.0f pt put back on a page TikTok had reset", last);
}
// 23.12 (supporters' chat 3345, 3899: «всё ещё осталось», the caption and the buttons stood a bar's height too high): how far
// above the layer's foot TikTok already keeps them. With its own glass bar (a server experiment, some accounts only) it runs
// the page under the bar and moves the layer's bottom guide up by the bar's height: -currBottomOffset, below zero is up.
// The mod's lift was added to that. Read only; 0 when this TikTok has no such method, and never more than the guide the
// caption hangs on really stands above the foot, so a page TikTok does not raise keeps the lift it had.
static CGFloat CLDTikTokKeeps(UIView *main) {
    static SEL sel;
    static Class cls;
    static Ivar guide;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        sel = NSSelectorFromString(@"currBottomOffset");
        Class c = objc_getClass("TTKFeedInteractionMainView");
        Method m = c ? class_getInstanceMethod(c, sel) : NULL;
        char ret[8] = {0};
        if (m) method_getReturnType(m, ret, sizeof ret);
        guide = c ? class_getInstanceVariable(c, "_bottomLayoutGuide") : NULL;
        if (strcmp(ret, "d") == 0 && guide) cls = c;
        else CLDLog(@"m3 lift: TikTok's bottom offset is not read (%s)", ret);
    });
    if (!cls || ![main isKindOfClass:cls]) return 0;
    double o = ((double (*)(id, SEL))objc_msgSend)(main, sel);
    if (!isfinite(o) || o >= 0) return 0;
    UILayoutGuide *g = object_getIvar(main, guide);
    if (![g isKindOfClass:UILayoutGuide.class] || g.owningView != main) return 0;
    CGFloat stands = CGRectGetMaxY(main.bounds) - CGRectGetMaxY(g.layoutFrame);
    return MAX(0, MIN(160, MIN(-o, stands)));
}
static void CLDApplyLift(UIView *main) {
    CLDM3TabBar *cap = gCapsule;
    if (!main.window) return;
    CGFloat lift = 0, H = main.bounds.size.height;
    CGRect onScreen = [main convertRect:main.bounds toView:nil];
    BOOL settled = fabs(onScreen.origin.y - main.transform.ty) < 2 && H > 300;
    BOOL capUp = cap.window == main.window && !cap.hidden && cap.superview && !cap.superview.hidden && cap.superview.alpha > 0.05;
    if (capUp) {
        objc_setAssociatedObject(main, CLDCapSeenKey(), @(CACurrentMediaTime()), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CGFloat capTop = NAN;
        UIView *cell = nil;
        UIScrollView *list = CLDFeedListOf(main, &cell);
        // 2.1.99 (owner: «то, как убирается подложка под ним в тт, сделай прям 1в1»): the reference only takes the bar's
        // background away and moves nothing — TikTok keeps its caption and buttons above its own bar. Here the page runs under
        // the bar, so the layer's foot (not the lowest thing found in it, which missed TikTok's own text views) is put where
        // TikTok's bar starts: just above the capsule. The same lift for every page, so nothing jumps between videos.
        CGFloat foot = H, capCell = NAN;   // capCell: the capsule's top on the page (when it stands still)
        // 2.1.117 (owner 09.12: «после выхода из комментов чуть-чуть съехавшее описание под таббар»): while TikTok still shrinks
        // the page for the comments (a transform between the layer and its cell), the capsule's top came out wrong and the
        // lift stayed a few points short. Nothing is measured until every view on the way is back to its own size.
        for (UIView *v = main.superview; v && v != cell && cell; v = v.superview)
            if (v.transform.a < 0.995 || v.transform.d < 0.995) { CLDRestoreLift(main); return; }
        if (list && cell && H > 300 && fabs(cell.bounds.size.height - list.bounds.size.height) < 2 && main.superview) {
            CGFloat capVisible = [cap convertPoint:CGPointZero toView:list].y - list.bounds.origin.y;
            capCell = capVisible;
            CGPoint top = [main.superview convertPoint:CGPointMake(main.center.x, main.center.y - H * main.layer.anchorPoint.y) toView:cell];
            capTop = capVisible - (top.y - cell.bounds.origin.y);
            foot = MIN(H, cell.bounds.size.height - (top.y - cell.bounds.origin.y));   // a layer taller than its page: the page's foot
        } else if (settled) capTop = [cap convertPoint:CGPointZero toView:main].y + main.transform.ty;
        if (isnan(capTop)) return;   // nothing to go by while it moves: left as it is
        CGFloat above = MAX(3, CGRectGetMinY(cap.frame));   // as far above the capsule as the capsule is below the bar's top
        CGFloat seekAbove = MAX(2, above - 4);
        // the flat bar starts where TikTok's does: the wave stands between it and the words, as it does over the capsule
        if (CLDM3FlatBar() && CLDSeekReach(nil) > 4) above = MAX(above, 14);
        CGFloat keeps = CLDTikTokKeeps(main);
        CGFloat low = MIN(foot, H - keeps);   // where the caption and the buttons end by TikTok itself
        CGFloat need = low > capTop - above ? MIN(160, low - (capTop - above)) : 0;
        static int toldKeeps;
        if (keeps > 0 && toldKeeps++ < 3) CLDLog(@"m3 lift: TikTok keeps %.0f pt itself, ours %.0f (foot %.0f, capsule top %.0f, page %.0f)", keeps, need, foot, capTop, H);
        // 2.1.131 (owner, Saved 320334: «отступ для полоски перемотки чуть меньше тоже»): the seek bar 4 pt closer to the capsule
        if (!isnan(capCell)) CLDLiftSeekBars(cell, capCell, seekAbove);
        if (CLDCanOffset(main)) {
            CLDSetExtraOffset(main, MAX(0, need - CLDTikTokOffset(main)));
            // what TikTok still keeps too low, once it has laid the layer out again with the new offset
            double at = [objc_getAssociatedObject(main, kOffAtKey) doubleValue];
            if (!settled || CACurrentMediaTime() - at < 0.5) return;
            CGFloat bottom = CLDLowestContent(main);
            lift = bottom > capTop - above + 4 ? MIN(160, bottom - (capTop - above)) : 0;
        } else lift = need;
        static int told;
        if (lift > 0 && told++ < 4) CLDLog(@"m3 lift: %.0f pt (foot %.0f, capsule top %.0f, page %.0f)", lift, foot, capTop, H);
    } else {
        // 2.1.122 (owner 10.12: «после выхода с комментариев описание и весь интерфейс под таббаром, а потом подтягиваются»):
        // the comments hide the capsule and shrink the page; the lift was taken back then and came again only once the page
        // was whole and the capsule up — late. It is kept while the page is shrunk (any scale on its way to the window) and
        // for 0.6 s after the capsule was last seen; only a page without a capsule for good (a video opened full screen) drops it.
        if (!settled) return;
        if (CACurrentMediaTime() - [objc_getAssociatedObject(main, CLDCapSeenKey()) doubleValue] < 0.6) { CLDRestoreLift(main); return; }
        // 2.1.126 (owner 10.12: «остался баг со съезжанием интерфейса после комментов, если в комментах секунды 3 побыть»): after
        // 0.6 s under the comments the lift was dropped and came back only once the capsule was up again — the slide. A page that
        // has had the capsule over it keeps its lift while it stays upright; only a page turned to landscape (full screen) drops it.
        if (objc_getAssociatedObject(main, CLDCapSeenKey()) && main.bounds.size.width < main.bounds.size.height) { CLDRestoreLift(main); return; }
        int d = 0;
        for (UIView *v = main.superview; v && v != main.window && d < 14; v = v.superview, d++)
            if (fabs(v.transform.a) < 0.995 || fabs(v.transform.d) < 0.995) { CLDRestoreLift(main); return; }
        if (CLDCanOffset(main)) CLDSetExtraOffset(main, 0);   // no capsule over it (a video opened full screen)
    }
    // Small changes in what is lowest (a line of the caption scrolling) do not shake the page: a new lift within 3 pt is ignored.
    CGFloat now = -main.transform.ty;
    if (fabs(now - lift) < 3 && lift > 0) return;
    CGAffineTransform t = lift > 0 ? CGAffineTransformMakeTranslation(0, -lift) : CGAffineTransformIdentity;
    objc_setAssociatedObject(main, CLDLastLiftKey(), @(lift), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (CGAffineTransformEqualToTransform(main.transform, t)) return;
    if (settled && fabs(now - lift) >= 3)
        [UIView animateWithDuration:0.22 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseOut
                         animations:^{ main.transform = t; } completion:nil];
    else [UIView performWithoutAnimation:^{ main.transform = t; }];
    CLDStretchShade(main);
}
// 2.1.122 (owner's photo 318448: a dark band with a hard edge under the author's name): lifting the layer over the capsule
// took TikTok's shade behind the caption up with it, so the shade ended in a straight line above the capsule and the video
// below was bare. Its layers (and the expanded caption's mask) are made taller so they still reach the screen's foot; what
// TikTok gave them is kept and given back once the layer is down again.
static const void *kShadeFrameKey = &kShadeFrameKey;   // [TikTok's frame, the frame the mod set] (NSValue ×2)
static void CLDStretchShade(UIView *main) {
    if (!main.window) return;
    CGFloat H = main.bounds.size.height, L = MAX(0, -main.transform.ty);
    if (H < 300) return;
    // 24.12 (Saved 337969: an opened caption's dark ended in a line over the capsule): that shade is a gradient of its own inside
    // the view, and only the view was made taller
    NSArray *keys = @[@"bottomLayer", @"midLayer", @"fullScreenLayer", @"clearModeBottomLayer", @"fullscreenNewView", @"fullScreenNewViewLayer"];
    for (NSString *k in keys) {
        id o = CLDSafeKV(main, k);
        CALayer *l = [o isKindOfClass:UIView.class] ? ((UIView *)o).layer : ([o isKindOfClass:CALayer.class] ? o : nil);
        if (!l.superlayer || l.hidden) continue;
        NSArray *kept = objc_getAssociatedObject(l, kShadeFrameKey);
        CGRect cur = l.frame, theirs = cur;
        if (kept.count == 2 && CGRectEqualToRect(cur, [kept[1] CGRectValue])) theirs = [kept[0] CGRectValue];   // still the mod's
        CGFloat bottom = [l.superlayer convertPoint:CGPointMake(0, CGRectGetMaxY(theirs)) toLayer:main.layer].y;
        CGFloat add = (H + L) - bottom;
        CGRect want = theirs;
        // 19.12 (owner, Saved 331870: «еле заметная полоска, затемняющая видео, её мод рисует»): only a shade that TikTok ran to
        // the page's foot is lengthened. midLayer ends mid-page by design (logs: +121…+251 pt asked for it) and, made taller, laid
        // a dim band with a hard top over the picture; it keeps TikTok's own frame now.
        if (L >= 1 && fabs(bottom - H) <= 2 && add >= 1 && add < 500) want.size.height += add;
        if (CGRectEqualToRect(want, cur)) continue;
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        if ([o isKindOfClass:UIView.class]) ((UIView *)o).frame = want; else l.frame = want;
        [CATransaction commit];
        objc_setAssociatedObject(l, kShadeFrameKey, CGRectEqualToRect(want, theirs) ? nil : @[[NSValue valueWithCGRect:theirs], [NSValue valueWithCGRect:want]],
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        static int told;
        if (told++ < 3) CLDLog(@"m3 lift: shade %@ reaches the screen's foot again (+%.0f pt)", k, want.size.height - theirs.size.height);
    }
}
// 2.1.117 (owner 09.12: «перемотка видео всё также внизу экрана, а не где надо»): the seek bar was looked for only inside
// the feed's cells; a bar TikTok keeps outside them (on the page or the player's own container) stayed at the screen's
// foot. Such a bar goes just above the capsule by its place on the screen, once its page stands still.
static void CLDPlaceLooseSeekBar(UIView *bar) {
    if (!bar.window || !bar.superview || CLDFeedListOf(bar, NULL)) return;   // in a cell: CLDLiftSeekBars
    // 2.1.126: a bar first shown under the finger is placed even while it is being dragged
    if ([bar isKindOfClass:UIControl.class] && ((UIControl *)bar).isTracking && CLDSeekWant(bar) > 0.5) return;
    CLDM3TabBar *cap = gCapsule;
    BOOL capUp = cap.window == bar.window && !cap.hidden && cap.superview && !cap.superview.hidden && cap.superview.alpha > 0.05;
    CGFloat want = 0;
    if (capUp) {
        CGRect page = [bar.superview convertRect:bar.superview.bounds toView:nil];
        if (fabs(CGRectGetMinX(page)) > 2) return;   // its page is sliding: wait
        CGFloat capTop = [cap convertPoint:CGPointZero toView:nil].y, above = MAX(2, CGRectGetMinY(cap.frame) - 4);   // 2.1.131: 4 pt closer (320334)
        CGPoint c = [bar.superview convertPoint:CLDSeekBase(bar) toView:nil];   // 2.1.127: TikTok's place, not the lifted one
        CGFloat bottom = c.y + bar.bounds.size.height / 2;
        if (bottom > bar.window.bounds.size.height + 4) return;   // below the screen: not this page's bar
        want = MAX(0, MIN(200, CLDSeekOver(bar, c.y, capTop, above)));
    }
    CLDKeepSeekBar(bar);
    if (CLDSeekHeld(bar, want)) return;
    CLDSetSeekLift(bar, want);
    CLDKeepSeekBar(bar);   // 2.1.121: its holder is told at once
    static int told;
    if (told++ < 3) CLDLog(@"m3 lift: seek bar outside the feed's cells (in %@) lifted %.0f pt", NSStringFromClass(bar.superview.class), want);
}
// 2.1.126 (owner 10.12: «затемнение снизу — на месте, где внизу его нет (где убрали подложку таббара), пусть просто будет,
// не больше, чем в оригинальном TikTok»): a soft fade under the capsule, in the page (not in the lifted layer), as tall as the
// lift plus 60 pt, from clear to black at 30 % — TikTok's own bar background was solid, its caption shade about that deep.
static const void *kFootShadeKey = &kFootShadeKey;
static void CLDFootShade(UIView *main) {
    UIView *root = main.superview;
    if (!root || !main.window) return;
    CAGradientLayer *g = objc_getAssociatedObject(root, kFootShadeKey);
    CGFloat L = MAX(0, -main.transform.ty), W = root.bounds.size.width, H = root.bounds.size.height;
    BOOL want = NO;   // 2.1.127: the capsule's own foot shade (placeFoot) is the one shade now
    (void)L; (void)W; (void)H;
    if (!want) { if (g && !g.hidden) { [CATransaction begin]; [CATransaction setDisableActions:YES]; g.hidden = YES; [CATransaction commit]; } return; }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (!g) {
        g = [CAGradientLayer layer];
        g.name = @"cld.footShade";   // the accent tint leaves it alone
        g.colors = @[(id)[UIColor colorWithWhite:0 alpha:0].CGColor, (id)[UIColor colorWithWhite:0 alpha:0.14].CGColor, (id)[UIColor colorWithWhite:0 alpha:0.3].CGColor];
        g.locations = @[@0, @0.45, @1];
        g.startPoint = CGPointMake(0.5, 0); g.endPoint = CGPointMake(0.5, 1);
        objc_setAssociatedObject(root, kFootShadeKey, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (g.superlayer != root.layer || [root.layer.sublayers indexOfObject:g] > [root.layer.sublayers indexOfObject:main.layer])
        [root.layer insertSublayer:g below:main.layer];
    g.hidden = NO;
    CGFloat h = MIN(H * 0.4, L + 60);
    CGRect f = CGRectMake(0, H - h, W, h);
    if (!CGRectEqualToRect(g.frame, f)) g.frame = f;
    [CATransaction commit];
}

static void CLDLiftWatch(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        // 2.1.104 (owner: «теперь интерфейс всего видео лезет вниз, хотя на версии, где только полоска перемотки внизу была, всё норм»):
        // TikTok took the bottom offset (log: «bottom offset 0 + 83») and moved the caption down, not up. The offset is not used;
        // the layer is lifted as in 2.1.100, the seek bar on its own. CLDHookOffset stays for a later look.
        (void)CLDHookOffset;
        NSTimer *t = [NSTimer timerWithTimeInterval:0.4 repeats:YES block:^(__unused NSTimer *x) {
            if (!gLifted.count || UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
            @try { for (UIView *v in gLifted.allObjects) if (v.window) { CLDApplyLift(v); CLDFootShade(v); } } @catch (__unused NSException *e) {}
            // 2.1.126: the seek bars outside the cells keep their place too
            @try { for (UIView *b in gSeekBars.allObjects) if (b.window && !b.hidden) CLDPlaceLooseSeekBar(b); } @catch (__unused NSException *e) {}
        }];
        t.tolerance = 0.05;
        [NSRunLoop.mainRunLoop addTimer:t forMode:NSRunLoopCommonModes];
    });
}

// «Друзья» (owner 0.46, dump): TikTok makes its bar see-through there and puts the video's caption and right-hand buttons
// down to the screen's bottom. The capsule covered them; the interaction layer is lifted just above the capsule instead.
static BOOL gInScrubSet;
%group M3Scrub
%hook TTKFeedDragCleanModeView
- (void)setModel:(id)model player:(id)player sliderTop:(double)top {
    CGFloat lift = 0;
    @try { lift = CLDSeekLiftOnScreen((UIView *)self); } @catch (__unused NSException *e) {}
    static int told;
    if (told++ < 3) {
        UIView *me = (UIView *)self;
        CLDLog(@"m3 lift: scrub screen slider top %.0f - %.0f (view %.0fx%.0f at y %.0f, capsule top %.0f)", top, lift,
               me.bounds.size.width, me.bounds.size.height, [me convertPoint:CGPointZero toView:nil].y,
               gCapsule.window ? [gCapsule convertPoint:CGPointZero toView:nil].y : -1);
    }
    gInScrubSet = YES;
    %orig(model, player, top - lift);
    gInScrubSet = NO;
    // where TikTok's time ended up on the screen, and what cuts it (technical, no text): for the next report
    static int toldLabel;
    if (toldLabel < 3) @try {
        UIView *me = (UIView *)self;
        id pl = [me respondsToSelector:@selector(progressLabelView)] ? ((id (*)(id, SEL))objc_msgSend)(me, @selector(progressLabelView)) : nil;
        if ([pl isKindOfClass:UIView.class] && ((UIView *)pl).window) {
            toldLabel++;
            UIView *lv = pl;
            [me layoutIfNeeded];
            CGRect on = [lv convertRect:lv.bounds toView:nil];
            NSString *cut = @"none";
            for (UIView *v = lv.superview; v; v = v.superview)
                if (v.clipsToBounds && !CGRectContainsRect([v convertRect:v.bounds toView:nil], on)) { cut = NSStringFromClass(v.class); break; }
            CLDLog(@"m3 lift: scrub time at %@ hidden %d alpha %.2f, cut by %@", NSStringFromCGRect(on), lv.hidden, lv.alpha, cut);
        }
    } @catch (__unused NSException *e) {}
}
- (void)setSliderTop:(double)top {
    if (gInScrubSet) { %orig; return; }
    CGFloat lift = 0;
    @try { lift = CLDSeekLiftOnScreen((UIView *)self); } @catch (__unused NSException *e) {}
    %orig(top - lift);
}
%end
%end

%group M3LiftDesc
%hook TTKFeedBackgroundDescNewMaskView
// a caption opened or closed: TikTok sizes its shade here, without laying the page out
- (void)setFrame:(CGRect)f leftContainerTop:(double)top {
    %orig;
    @try {
        UIView *main = ((UIView *)self).superview;
        while (main && ![gLifted containsObject:main]) main = main.superview;
        if (main) CLDStretchShade(main);
    } @catch (__unused NSException *e) {}
}
%end
%end

%group M3Lift
%hook AWEFeedPlayerBottomProgressBar
- (void)layoutSubviews {
    %orig;
    @try { CLDPlaceLooseSeekBar((UIView *)self); } @catch (__unused NSException *e) {}
}
// 2.1.127: the lift lives in the bar's place; TikTok's centre and frame keep it
- (void)setCenter:(CGPoint)c {
    if (gSeekSetting) { %orig; return; }
    CGPoint to = c;
    @try { to = CLDSeekTake((UIView *)self, c); } @catch (__unused NSException *e) {}
    %orig(to);
}
- (void)setFrame:(CGRect)f {
    if (gSeekSetting || CGRectIsNull(f)) { %orig; return; }
    CGRect to = f;
    @try {
        CGPoint c = CLDSeekTake((UIView *)self, CGPointMake(CGRectGetMidX(f), CGRectGetMidY(f)));
        to = CGRectOffset(f, 0, c.y - CGRectGetMidY(f));
    } @catch (__unused NSException *e) {}
    %orig(to);
}
- (void)setHidden:(BOOL)hidden {
    %orig;
    if (!hidden) @try { CLDPlaceLooseSeekBar((UIView *)self); } @catch (__unused NSException *e) {}
}
- (void)setAlpha:(CGFloat)alpha {
    %orig;
    if (alpha > 0.01) @try { CLDPlaceLooseSeekBar((UIView *)self); } @catch (__unused NSException *e) {}
}
%end
%hook TTKFeedInteractionMainView
- (void)layoutSubviews {
    %orig;
    @try {
        UIView *main = (UIView *)self;
        if (!gLifted) gLifted = [NSHashTable weakObjectsHashTable];
        [gLifted addObject:main];
        CLDLiftWatch();
        // 2.1.31: a video still sliding in is looked at again once it has stopped (TikTok may not lay it out again) — now
        // the watch does that
        CLDApplyLift(main);
        CLDStretchShade(main);   // 2.1.122: TikTok lays its shade out again here
        CLDFootShade(main);      // 2.1.126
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
        if ([fx respondsToSelector:@selector(setHidden:)] && ![[fx valueForKey:@"hidden"] boolValue]) [fx setValue:@YES forKey:@"hidden"];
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
    // 2.1.186 (bug report 23.12: «нету панелей кастомных»): the bar kept its own count of launches that did not get through
    // and sat one out after three, so 2.1.184's crash at the start, not the bar's, took the bar away from the version that
    // cured it. A crash loop is the whole mod's matter now (CLDSafeStart, CLDCrashCatch.m) and starts afresh with each version.
    if (gTabBar) {
        NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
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
        extern void CLDBarStillInit(void);
        CLDBarStillInit();
        extern void CLDBarLiveInit(void);
        CLDBarLiveInit();
        %init(M3Lift);
        Class shade = objc_getClass("TTKFeedBackgroundDescNewMaskView");
        if (shade && class_getInstanceMethod(shade, NSSelectorFromString(@"setFrame:leftContainerTop:"))) %init(M3LiftDesc);
        if (objc_getClass("TTKFeedDragCleanModeView")) %init(M3Scrub);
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
