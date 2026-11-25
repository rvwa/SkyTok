// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// Version gate (2.1.1, owner: «деактивация версии: пока версия деактивирована, у всех, кто её использует, мод
// перестаёт работать целиком… сам TikTok работает как обычный и не вылетает»).
//
// The beta token owner marks a mod version as revoked on the server (Sky Patcher → «Деактивировать версию»);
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
#import "CLDVersion.h"
#import "CLDLogger.h"

BOOL CLDModDisabled(void);
void CLDVersionGateStart(void);
void CLDVersionGateShow(void);

static NSString * const kStatusURL = @"https://skytok.site/versions/status.json";
static NSString * const kUpdateURL = @"https://skytok.site/patcher.ipa";
static NSString * const kLastCheck = @"cld.versionGate.lastCheck";

static NSString *CLDGateKey(void) { return [@"cld.versionGate.revoked." stringByAppendingString:CLDVersionString()]; }

static int gState = -1;   // -1 unread, 0 active, 1 revoked

// 2.1.19 (owner: «сделай, что если человеку отзываю токен беты, то скачанная бета у него перестаёт работать»): Sky Patcher
// writes SkyTokBetaTicket (the SHA-256 of the beta token, hex; never the token) into a build it makes from the beta
// channel. Such a build asks GET https://skytok.site/beta/ticket/<hex> with the version check: 410 or {"revoked":true}
// turns the mod off like a revoked version (screen «Бета-доступ отозван»), 200 turns it back on. A network error keeps
// the last answer. A build without the key (a public release) is not asked.
static NSString *CLDBetaTicket(void) {
    id t = [NSBundle.mainBundle objectForInfoDictionaryKey:@"SkyTokBetaTicket"];
    if (![t isKindOfClass:NSString.class] || [(NSString *)t length] != 64) return nil;
    NSCharacterSet *hex = [NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdefABCDEF"];
    return [[(NSString *)t stringByTrimmingCharactersInSet:hex] length] ? nil : [(NSString *)t lowercaseString];
}
static NSString *CLDBetaKey(void) { NSString *t = CLDBetaTicket(); return t ? [@"cld.betaGate.revoked." stringByAppendingString:[t substringToIndex:16]] : nil; }
static int gBetaState = -1;
static BOOL CLDBetaRevoked(void) {
    if (gBetaState < 0) { NSString *k = CLDBetaKey(); gBetaState = k && [NSUserDefaults.standardUserDefaults boolForKey:k] ? 1 : 0; }
    return gBetaState == 1;
}

BOOL CLDModDisabled(void) {
    if (gState < 0) gState = [NSUserDefaults.standardUserDefaults boolForKey:CLDGateKey()] ? 1 : 0;
    return gState == 1 || CLDBetaRevoked();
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
@implementation CLDGateTarget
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
    if (gGateWindow || !CLDModDisabled()) return;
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
    UILabel *title = [UILabel new];
    title.translatesAutoresizingMaskIntoConstraints = NO;
    title.text = beta ? @"Бета-доступ отозван" : @"Эта версия больше не поддерживается";
    title.textColor = UIColor.whiteColor;
    title.font = [UIFont systemFontOfSize:24 weight:UIFontWeightBold];
    title.textAlignment = NSTextAlignmentCenter;
    title.numberOfLines = 0;

    UILabel *body = [UILabel new];
    body.translatesAutoresizingMaskIntoConstraints = NO;
    body.text = beta ? [NSString stringWithFormat:@"Доступ к бете SkyTok у этой установки отозван. Поставьте открытую версию из Sky Patcher.\n\nУ вас бета SkyTok %@. Пока что работает обычный TikTok без мода.", CLDVersionString()]
                     : [NSString stringWithFormat:@"Обновите SkyTok до последней версии, чтобы продолжить пользоваться модом.\n\nУ вас SkyTok %@. Пока что работает обычный TikTok без мода.", CLDVersionString()];
    body.textColor = [UIColor colorWithWhite:0.82 alpha:1];
    body.font = [UIFont systemFontOfSize:16];
    body.textAlignment = NSTextAlignmentCenter;
    body.numberOfLines = 0;

    UIButton *upd = CLDGateButton(@"Обновить", YES);
    [upd addTarget:CLDGateTarget.class action:@selector(update) forControlEvents:UIControlEventTouchUpInside];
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

static void CLDBetaGateApply(BOOL revoked) {
    NSString *k = CLDBetaKey();
    if (!k) return;
    BOOL was = CLDBetaRevoked();
    if (revoked == was) return;
    [NSUserDefaults.standardUserDefaults setBool:revoked forKey:k];
    gBetaState = revoked ? 1 : 0;
    CLDLog(@"beta gate: %@", revoked ? @"ticket REVOKED — mod off" : @"ticket active again (features back after relaunch)");
    [NSNotificationCenter.defaultCenter postNotificationName:@"CLDSettingsDidChangeNotification" object:nil];
    if (revoked) CLDVersionGateShow();
}
static void CLDBetaGateCheck(void) {
    NSString *t = CLDBetaTicket();
    if (!t) return;
    NSURL *u = [NSURL URLWithString:[@"https://skytok.site/beta/ticket/" stringByAppendingString:t]];
    NSURLRequest *req = [NSURLRequest requestWithURL:u cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:15];
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        NSInteger code = [resp isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        id json = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        BOOL saysRevoked = [json isKindOfClass:NSDictionary.class] && [json[@"revoked"] respondsToSelector:@selector(boolValue)] && [json[@"revoked"] boolValue];
        if (code == 410 || (code == 200 && saysRevoked)) dispatch_async(dispatch_get_main_queue(), ^{ CLDBetaGateApply(YES); });
        else if (code == 200) dispatch_async(dispatch_get_main_queue(), ^{ CLDBetaGateApply(NO); });
        else CLDLog(@"beta gate: not read (%ld %@), keeping last known", (long)code, err.localizedDescription ?: @"");
    }] resume];
}

void CLDVersionGateStart(void) {
    static BOOL started;
    if (started) return;
    started = YES;
    if (CLDModDisabled()) CLDVersionGateShow();
    CLDVersionGateCheck();
    CLDBetaGateCheck();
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
