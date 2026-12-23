// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// Version gate (2.1.1, owner: «деактивация версии: пока версия деактивирована, у всех, кто её использует, мод
// перестаёт работать целиком… сам TikTok работает как обычный и не вылетает»).
//
// The beta token owner marks a mod version as revoked on the server (SkyStore → «Деактивировать версию»);
// GET https://skytok.site/versions/status.json → {"revoked": {"2.0": {...}, …}}. This file:
//   • reads the last known status at load (NSUserDefaults, one bool per version) — CLDModDisabled() is what
//     every constructor and CLDSettings ask, so a revoked build installs no feature hooks on the next launch
//     and reads every feature switch as off right away;
//   • asks the server ~6 s after launch and again when the app comes back after 6 h or more (no timers);
//     a network / parse error keeps the last known status — never blocks on a failure;
//   • when revoked: a full-screen card in the mod's style («Эта версия больше не поддерживается»), «Обновить»
//     opens the one patcher link, «Закрыть» leaves plain TikTok. Un-revoking works without a new IPA.
// TikTok's own compatibility layer (bundle identity / keychain fix for re-signed installs) is NOT a feature and
// stays on, so TikTok keeps logging in as before.
#import <UIKit/UIKit.h>
#import <objc/message.h>
#import "CLDVersion.h"
#import "CLDRes.h"
#import "CLDLogger.h"

BOOL CLDModDisabled(void);
BOOL CLDSafeStart(void);        // CLDCrashCatch.m
BOOL CLDSafeOnly(void);
void CLDCrashQueueShow(void);   // CLDAutoReport.m: the card that says why
void CLDVersionGateStart(void);
void CLDVersionGateShow(void);

static NSString * const kStatusURL = @"https://skytok.site/versions/status.json";
static NSString * const kUpdateURL = @"https://skytok.site/patcher.ipa";
static NSString * const kLastCheck = @"cld.versionGate.lastCheck";

static NSString *CLDGateKey(void) { return [@"cld.versionGate.revoked." stringByAppendingString:CLDVersionString()]; }

static int gState = -1;   // -1 unread, 0 active, 1 revoked

// 2.1.46 (owner via SkyStore, 27.11: «бета по значку саппорта; кинут IPA тому, у кого нет саппорта — ничего не
// заработает»). The beta is for accounts with the supporter badge (or developer / the creator), verified by a comment.
// Tester tokens are gone (the patcher no longer writes SkyTokBetaTicket). A build is a beta when no release of the public
// feed is it (GET /releases.json: its mod_build, or its mod_version for the old ones); the build number lives in __TEXT,
// which the build's signature covers, so no Info.plist key can make a beta public. A beta asks
// POST /account/beta-check {uid} with x-skytok-verify at launch and every 6 h: 200 lets it run; 403 no_support or 401
// verify_required turns the mod off (screen «Бета только для поддержавших», with verification for the second). Anything
// else (404 while the server has no such check, 5xx) changes nothing. Without the network a beta runs on for 72 h after
// its last good answer, then it is off until one comes.
static NSString *CLDBetaKey(NSString *what) { return [NSString stringWithFormat:@"cld.betaGate.%@.%d", what, CLD_BUILD]; }
static const double kBetaGrace = 72 * 3600;
static int gBetaState = -1;   // -1 unread, 0 runs, 1 off
static NSString *CLDBetaDenied(void) {
    id v = [NSUserDefaults.standardUserDefaults objectForKey:CLDBetaKey(@"denied")];
    return [v isKindOfClass:NSString.class] && [(NSString *)v length] ? v : nil;
}
static BOOL CLDBetaRevoked(void) {
    if (gBetaState < 0) gBetaState = CLDBetaDenied() ? 1 : 0;
    return gBetaState == 1;
}

BOOL CLDModDisabled(void) {
    if (CLDResSpareCopy()) return YES;
    if (gState < 0) gState = [NSUserDefaults.standardUserDefaults boolForKey:CLDGateKey()] ? 1 : 0;
    return gState == 1 || CLDBetaRevoked() || CLDSafeStart();
}
// Off for this run alone: the version is good, the mod crashed twice in a row at the start (CLDCrashCatch.m, 2.1.186).
BOOL CLDSafeOnly(void) {
    return !CLDResSpareCopy() && CLDModDisabled() && gState != 1 && !CLDBetaRevoked();
}

static UIWindow *gGateWindow;

static UIButton *CLDGateButton(NSString *title, BOOL filled) {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.translatesAutoresizingMaskIntoConstraints = NO;
    [b setTitle:title forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    UIColor *accent = [UIColor colorWithRed:0x6F / 255.0 green:0x9F / 255.0 blue:0xF4 / 255.0 alpha:1];
    b.backgroundColor = filled ? accent : [UIColor colorWithWhite:1 alpha:0.10];
    [b setTitleColor:filled ? [UIColor colorWithRed:0.04 green:0.09 blue:0.2 alpha:1] : UIColor.whiteColor forState:UIControlStateNormal];
    b.layer.cornerRadius = 26;
    b.layer.cornerCurve = kCACornerCurveContinuous;
    [b.heightAnchor constraintEqualToConstant:52].active = YES;
    return b;
}

@interface CLDGateTarget : NSObject
@end
void CLDVerifyPresent(UIViewController *from, void (^done)(BOOL verified));   // CLDVerify.x
static void CLDBetaGateCheck(void);
@implementation CLDGateTarget
+ (void)verify {
    UIWindow *w = gGateWindow;
    w.hidden = YES;   // the verification window lies in TikTok's own window
    CLDVerifyPresent(nil, ^(BOOL verified) {
        w.hidden = NO;
        if (verified) CLDBetaGateCheck();
    });
}
+ (void)update {
    [UIApplication.sharedApplication openURL:[NSURL URLWithString:kUpdateURL] options:@{} completionHandler:nil];
}
+ (void)close {
    UIWindow *w = gGateWindow;
    [UIView animateWithDuration:0.25 animations:^{ w.alpha = 0; } completion:^(__unused BOOL f) {
        w.hidden = YES;
        if (gGateWindow == w) gGateWindow = nil;
    }];
}
@end

void CLDVersionGateShow(void) {
    if (gGateWindow || !CLDModDisabled() || CLDResSpareCopy()) return;
    if (CLDSafeOnly()) { CLDCrashQueueShow(); return; }
    UIWindowScene *scene = nil;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes)
        if ([s isKindOfClass:UIWindowScene.class]) { scene = (UIWindowScene *)s; if (s.activationState == UISceneActivationStateForegroundActive) break; }
    if (!scene) return;
    UIWindow *w = [[UIWindow alloc] initWithWindowScene:scene];
    w.windowLevel = UIWindowLevelAlert + 900;
    w.backgroundColor = UIColor.clearColor;
    UIViewController *vc = [UIViewController new];
    vc.view.backgroundColor = [UIColor colorWithRed:0.04 green:0.06 blue:0.12 alpha:0.97];
    w.rootViewController = vc;

    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"cloud.bolt.fill"
        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:54 weight:UIImageSymbolWeightSemibold]]];
    icon.tintColor = [UIColor colorWithRed:0x6F / 255.0 green:0x9F / 255.0 blue:0xF4 / 255.0 alpha:1];
    icon.translatesAutoresizingMaskIntoConstraints = NO;

    BOOL beta = CLDBetaRevoked();
    NSString *why = beta ? CLDBetaDenied() : nil;
    BOOL needsVerify = [why isEqualToString:@"verify_required"];
    UILabel *title = [UILabel new];
    title.translatesAutoresizingMaskIntoConstraints = NO;
    title.text = beta ? @"Бета только для поддержавших" : @"Эта версия больше не поддерживается";
    title.textColor = UIColor.whiteColor;
    title.font = [UIFont systemFontOfSize:24 weight:UIFontWeightBold];
    title.textAlignment = NSTextAlignmentCenter;
    title.numberOfLines = 0;

    UILabel *body = [UILabel new];
    body.translatesAutoresizingMaskIntoConstraints = NO;
    NSString *betaText = needsVerify
        ? @"Бета SkyTok работает у тех, у кого есть значок саппортера, и только на подтверждённом аккаунте. Подтверди аккаунт, это займёт несколько секунд."
        : [why isEqualToString:@"offline"]
        ? @"Бета SkyTok давно не могла проверить доступ: нет связи с сервером. Подключись к интернету и открой TikTok снова."
        : @"Бета SkyTok работает только у тех, у кого есть значок саппортера. Поставь открытую версию из SkyStore или поддержи SkyTok.";
    body.text = beta ? [NSString stringWithFormat:@"%@\n\nУ тебя бета SkyTok %@. Пока что работает обычный TikTok без мода.", betaText, CLDVersionString()]
                     : [NSString stringWithFormat:@"Обновите SkyTok до последней версии, чтобы продолжить пользоваться модом.\n\nУ вас SkyTok %@. Пока что работает обычный TikTok без мода.", CLDVersionString()];
    body.textColor = [UIColor colorWithWhite:0.82 alpha:1];
    body.font = [UIFont systemFontOfSize:16];
    body.textAlignment = NSTextAlignmentCenter;
    body.numberOfLines = 0;

    UIButton *upd = CLDGateButton(needsVerify ? @"Подтвердить аккаунт" : @"Обновить", YES);
    [upd addTarget:CLDGateTarget.class action:needsVerify ? @selector(verify) : @selector(update) forControlEvents:UIControlEventTouchUpInside];
    UIButton *close = CLDGateButton(@"Закрыть", NO);
    [close addTarget:CLDGateTarget.class action:@selector(close) forControlEvents:UIControlEventTouchUpInside];

    UIView *v = vc.view;
    for (UIView *x in @[icon, title, body, upd, close]) [v addSubview:x];
    UILayoutGuide *g = v.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [icon.centerXAnchor constraintEqualToAnchor:v.centerXAnchor],
        [icon.bottomAnchor constraintEqualToAnchor:title.topAnchor constant:-22],
        [title.centerYAnchor constraintEqualToAnchor:v.centerYAnchor constant:-50],
        [title.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:28],
        [title.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-28],
        [body.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:14],
        [body.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:28],
        [body.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-28],
        [close.bottomAnchor constraintEqualToAnchor:g.bottomAnchor constant:-20],
        [close.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:24],
        [close.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-24],
        [upd.bottomAnchor constraintEqualToAnchor:close.topAnchor constant:-12],
        [upd.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:24],
        [upd.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-24],
    ]];
    w.alpha = 0;
    w.hidden = NO;
    gGateWindow = w;
    [UIView animateWithDuration:0.3 animations:^{ w.alpha = 1; }];
}

static void CLDVersionGateApply(BOOL revoked) {
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    (void)CLDModDisabled();   // reads gState
    BOOL was = gState == 1;   // the version's own state (the beta ticket has its own)
    [d setObject:@(NSDate.date.timeIntervalSince1970) forKey:kLastCheck];
    if (revoked == was) return;
    [d setBool:revoked forKey:CLDGateKey()];
    gState = revoked ? 1 : 0;
    CLDLog(@"version gate: %@ %@", CLDVersionString(), revoked ? @"REVOKED — mod off" : @"active again (features back after relaunch)");
    // Feature switches read the gate: tell every module to re-read them now.
    [NSNotificationCenter.defaultCenter postNotificationName:@"CLDSettingsDidChangeNotification" object:nil];
    if (revoked) CLDVersionGateShow();
}

static void CLDVersionGateCheck(void) {
    NSURLRequest *req = [NSURLRequest requestWithURL:[NSURL URLWithString:kStatusURL]
                                         cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:15];
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        NSInteger code = [resp isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        id json = (data && code == 200) ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        if (![json isKindOfClass:NSDictionary.class]) {
            if (code != 404) CLDLog(@"version gate: status not read (%ld %@) — keeping last known", (long)code, err.localizedDescription ?: @"");
            return;   // 404 = the server has no list yet: nothing is revoked, nothing to change
        }
        id list = json[@"revoked"];
        BOOL revoked = NO;
        // The release's own version (as the owner named it) or the one it was built as — either revokes it.
        if ([list isKindOfClass:NSDictionary.class]) revoked = list[CLDVersionString()] != nil || list[CLD_VERSION] != nil;
        else if ([list isKindOfClass:NSArray.class]) revoked = [list containsObject:CLDVersionString()] || [list containsObject:CLD_VERSION];
        dispatch_async(dispatch_get_main_queue(), ^{ CLDVersionGateApply(revoked); });
    }] resume];
}

NSString *CLDVerifyToken(NSString *uid);   // CLDVerify.x
static void CLDBetaGateApply(NSString *denied) {
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    BOOL was = CLDBetaRevoked();
    if (denied) [d setObject:denied forKey:CLDBetaKey(@"denied")]; else [d removeObjectForKey:CLDBetaKey(@"denied")];
    gBetaState = denied ? 1 : 0;
    if ((denied != nil) == was) return;
    CLDLog(@"beta gate: %@", denied ? [@"OFF — " stringByAppendingString:denied] : @"allowed again (features back after relaunch)");
    [NSNotificationCenter.defaultCenter postNotificationName:@"CLDSettingsDidChangeNotification" object:nil];
    if (denied) CLDVersionGateShow();
    else if (gGateWindow) [CLDGateTarget close];
}
static NSString *CLDBetaUID(void) {
    Class reg = NSClassFromString(@"CLDRegistry");
    SEL sh = NSSelectorFromString(@"shared"), cu = NSSelectorFromString(@"currentUID");
    id shared = [reg respondsToSelector:sh] ? ((id (*)(id, SEL))objc_msgSend)(reg, sh) : nil;
    id uid = [shared respondsToSelector:cu] ? ((id (*)(id, SEL))objc_msgSend)(shared, cu) : nil;
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    if ([uid isKindOfClass:NSString.class] && [(NSString *)uid length]) { [d setObject:uid forKey:@"cld.betaGate.uid"]; return uid; }
    id last = [d objectForKey:@"cld.betaGate.uid"];
    return [last isKindOfClass:NSString.class] ? last : nil;
}
// Without an answer: the beta runs on for 72 h after its last good one (or after it was first seen), then it is off.
static void CLDBetaOffline(void) {
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    double now = NSDate.date.timeIntervalSince1970, ok = [d doubleForKey:CLDBetaKey(@"okAt")], seen = [d doubleForKey:CLDBetaKey(@"seen")];
    if (!seen) { [d setDouble:now forKey:CLDBetaKey(@"seen")]; seen = now; }
    if (now - MAX(ok, seen) > kBetaGrace && !CLDBetaRevoked()) CLDBetaGateApply(@"offline");
}
static void CLDBetaAsk(void) {
    NSString *uid = CLDBetaUID();
    if (!uid.length) { CLDLog(@"beta gate: no TikTok account yet, asked later"); return; }
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"https://skytok.site/account/beta-check"]];
    req.HTTPMethod = @"POST";
    req.timeoutInterval = 20;
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    NSString *token = CLDVerifyToken(uid);
    if (token) [req setValue:token forHTTPHeaderField:@"x-skytok-verify"];
    req.HTTPBody = [NSJSONSerialization dataWithJSONObject:@{ @"uid": uid } options:0 error:nil];
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        NSInteger code = [resp isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        id json = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        NSString *error = [json isKindOfClass:NSDictionary.class] && [json[@"error"] isKindOfClass:NSString.class] ? json[@"error"] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
            if (code == 200 && [json isKindOfClass:NSDictionary.class] && [json[@"ok"] boolValue]) {
                [d setDouble:NSDate.date.timeIntervalSince1970 forKey:CLDBetaKey(@"okAt")];
                CLDLog(@"beta gate: allowed (%@)", [json[@"role"] description] ?: @"?");
                CLDBetaGateApply(nil);
            } else if (code == 403 && [error isEqualToString:@"no_support"]) CLDBetaGateApply(@"no_support");
            else if (code == 401 && [error isEqualToString:@"verify_required"]) CLDBetaGateApply(@"verify_required");
            else if (code) {
                // the server answered, but not with a beta check of its own (404 before it is deployed, 5xx): as before
                [d setDouble:NSDate.date.timeIntervalSince1970 forKey:CLDBetaKey(@"okAt")];
                CLDLog(@"beta gate: no check on the server (%ld %@), runs on", (long)code, error ?: @"");
                if ([CLDBetaDenied() isEqualToString:@"offline"]) CLDBetaGateApply(nil);
            } else {
                CLDLog(@"beta gate: not read (%@)", err.localizedDescription ?: @"no answer");
                CLDBetaOffline();
            }
        });
    }] resume];
}
// Is this build one of the public feed's? Then there is nothing to ask.
static void CLDBetaGateCheck(void) {
    NSURLRequest *req = [NSURLRequest requestWithURL:[NSURL URLWithString:@"https://skytok.site/releases.json"]
                                         cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:20];
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *resp, __unused NSError *err) {
        NSInteger code = [resp isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        id json = data && code == 200 ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        NSArray *list = [json isKindOfClass:NSArray.class] ? json : [json isKindOfClass:NSDictionary.class] && [json[@"releases"] isKindOfClass:NSArray.class] ? json[@"releases"] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
            if (!list) {   // the feed not read: what was learnt before stands
                if ([d boolForKey:CLDBetaKey(@"beta")]) CLDBetaAsk();
                return;
            }
            BOOL public = NO;
            for (NSDictionary *r in list) {
                if (![r isKindOfClass:NSDictionary.class]) continue;
                id b = r[@"mod_build"], v = r[@"mod_version"];
                if (([b respondsToSelector:@selector(integerValue)] && [b integerValue] == CLD_BUILD) || ([v isKindOfClass:NSString.class] && [v isEqualToString:CLD_VERSION])) { public = YES; break; }
            }
            [d setBool:!public forKey:CLDBetaKey(@"beta")];
            if (public) { if (CLDBetaRevoked()) CLDBetaGateApply(nil); return; }
            CLDBetaAsk();
        });
    }] resume];
}

void CLDVersionGateStart(void) {
    static BOOL started;
    if (started || CLDResSpareCopy()) return;
    started = YES;
    if (CLDModDisabled() && !CLDSafeOnly()) CLDVersionGateShow();   // a safe start has its own card
    CLDVersionGateCheck();
    CLDBetaGateCheck();
    // The public number of a build whose Info.plist has none (a .deb, or a beta released later) comes with the feed
    // (CLDUpdate.m): versions are revoked by that number, so the list is read again with it.
    [NSNotificationCenter.defaultCenter addObserverForName:@"CLDReleaseVersionKnown" object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) { CLDVersionGateCheck(); }];
    // a beta account verified just now: asked again at once
    [NSNotificationCenter.defaultCenter addObserverForName:@"CLDVerifyChanged" object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) { CLDBetaGateCheck(); }];
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil
                                                     queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) {
        double last = [NSUserDefaults.standardUserDefaults doubleForKey:kLastCheck];
        if (NSDate.date.timeIntervalSince1970 - last > 6 * 3600) { CLDVersionGateCheck(); CLDBetaGateCheck(); }
    }];
}

__attribute__((constructor))
static void cld_version_gate_ctor(void) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(6.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{ CLDVersionGateStart(); });
}
