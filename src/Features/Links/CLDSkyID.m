// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// SkyID in the mod (owner, Saved 332519–332540 «SkyID · Claude», 20.12; server contract api-contract-skyid.md of the
// «Sky Patcher» session; owner 20.12: «интерфейс SkyID 1в1, но с нашей палитрой»). As in the reference the mod does not
// sign in to SkyID and does not manage it: one row at the head of «Профиль» opens the SkyID site (cabinet, unlinking,
// the TikTok accounts) in Safari in the mod's light or dark, and comes back to a fresh status and badges. Besides it:
//   • linking — a one-time request whose page opens in Safari, then a look every 2.5 s while the mod is on the screen;
//   • a donation by SkyID — to oneself or, as a gift, to an exact SkyID after its public card is seen; the price and the
//     set come from the server's catalogue; the payment page opens in Safari and the badge comes only once ЮMoney confirms;
//   • «Мои донаты» — the rights with their terms, then the orders and their states.
// Until the server answers /skyid/mod/status (it is not on the live server before the owner's word) none of it is shown.
#import <UIKit/UIKit.h>
#import "CLDRegistry.h"
#import "CLDSettings.h"
#import "CLDPanel.h"
#import "CLDTheme.h"
#import "CLDLoc.h"
#import "CLDLogger.h"
NSString *CLDVerifyToken(NSString *uid);   // CLDVerify.x

static NSString * const kSkyBase = @"https://skytok.site";
static NSString * const kSkySite = @"https://id.skytok.site/";   // 20.12 (owner): its own address; skytok.site/id leads there
static NSString * const kStatusKey = @"skyid.status";   // the last status (public fields only), shown before the server answers

static BOOL gSupported;            // the server knows SkyID (it answered the status)
static NSDictionary *gStatus;      // {linked, sky_id, username, name, avatar, status}
static CFTimeInterval gAskedAt;

#pragma mark - requests

static void CLDSkyCall(NSString *method, NSString *path, NSDictionary *body, void (^done)(NSInteger code, NSDictionary *json)) {
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:[kSkyBase stringByAppendingString:path]]];
    r.HTTPMethod = method;
    r.timeoutInterval = 20;
    NSString *uid = [body[@"uid"] isKindOfClass:NSString.class] ? body[@"uid"] : nil;
    NSString *proof = uid.length ? CLDVerifyToken(uid) : nil;
    if (proof.length) [r setValue:proof forHTTPHeaderField:@"x-skytok-verify"];
    if (body) {
        [r setValue:@"application/json" forHTTPHeaderField:@"content-type"];
        r.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:nil];
    }
    [[NSURLSession.sharedSession dataTaskWithRequest:r completionHandler:^(NSData *d, NSURLResponse *resp, NSError *err) {
        NSInteger code = [resp isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        id json = d.length ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        if (err || code >= 500) {   // the route only, never an id
            NSArray *parts = [path componentsSeparatedByString:@"/"];
            CLDLog(@"skyid: %@ → %ld%@", parts.count > 3 ? [[parts subarrayWithRange:NSMakeRange(0, 3)] componentsJoinedByString:@"/"] : path,
                   (long)code, err ? @" (no answer)" : @"");
        }
        dispatch_async(dispatch_get_main_queue(), ^{ if (done) done(code, [json isKindOfClass:NSDictionary.class] ? json : nil); });
    }] resume];
}
// The server's own words when it gives them; its known refusals in ours (contract additions 20.12), never «no answer».
static NSString *CLDSkyMsg(NSDictionary *j, NSString *fallback) {
    NSString *m = [j[@"message"] isKindOfClass:NSString.class] ? j[@"message"] : nil;
    if (m.length) return m;
    NSString *e = [j[@"error"] isKindOfClass:NSString.class] ? j[@"error"] : nil;
    if ([e isEqualToString:@"auto_off"]) return CLDL(@"Приём донатов сейчас выключен. Попробуй позже.");
    if ([e isEqualToString:@"bad_item"]) return CLDL(@"Этого значка сейчас нет в каталоге. Открой оплату заново.");
    if ([e isEqualToString:@"too_many_orders"] || [e isEqualToString:@"rate_limited"]) return CLDL(@"Слишком много заявок подряд. Подожди минуту.");
    if ([e isEqualToString:@"bad_verify"]) return CLDL(@"Сначала подтверди аккаунт в настройках значков.");
    if ([e isEqualToString:@"not_linked"]) return CLDL(@"Этот TikTok не привязан к SkyID.");
    return fallback;
}
static NSString *CLDStr(id v) { return [v isKindOfClass:NSString.class] && [v length] ? v : ([v isKindOfClass:NSNumber.class] ? [v stringValue] : nil); }
static void CLDSkyOpen(NSString *url) {
    NSURL *u = url.length ? [NSURL URLWithString:url] : nil;
    if (u) [UIApplication.sharedApplication openURL:u options:@{} completionHandler:nil];   // Safari, never an in-app window
}
static void CLDSkyFailed(NSString *msg) {
    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeError];
    [[[[CLDPanel withTitle:CLDL(@"Не получилось")] text:msg.length ? msg : CLDL(@"Сервер не ответил. Попробуй ещё раз.")]
        quiet:CLDL(@"Закрыть") tap:nil] show];
}

#pragma mark - status

BOOL CLDSkyIDSupported(void) { return gSupported || [CLDSettings.shared objectForKey:kStatusKey] != nil; }
NSDictionary *CLDSkyIDState(void) {
    if (gStatus) return gStatus;
    id kept = [CLDSettings.shared objectForKey:kStatusKey];
    return [kept isKindOfClass:NSDictionary.class] ? kept : nil;
}
BOOL CLDSkyIDLinked(void) { return [CLDSkyIDState()[@"linked"] boolValue] && CLDStr(CLDSkyIDState()[@"sky_id"]); }

void CLDSkyIDRefresh(BOOL force, void (^changed)(void)) {
    NSString *uid = CLDRegistry.shared.currentUID;
    if (!uid.length) return;
    if (!force && CACurrentMediaTime() - gAskedAt < 30) return;
    gAskedAt = CACurrentMediaTime();
    CLDSkyCall(@"POST", @"/skyid/mod/status", @{ @"uid": uid }, ^(NSInteger code, NSDictionary *j) {
        if (code == 404 || code == 405) {   // the server has no SkyID yet: nothing of it is shown
            BOOL had = CLDSkyIDSupported();
            gSupported = NO; gStatus = nil;
            [CLDSettings.shared setObject:nil forKey:kStatusKey];
            if (had && changed) changed();
            return;
        }
        if (code == 401) {   // the account is not proved yet: SkyID is there, linking asks to prove it first (the reference)
            BOOL same = CLDSkyIDSupported() && CLDSkyIDState() && ![CLDSkyIDState()[@"linked"] boolValue];
            gSupported = YES; gStatus = @{ @"linked": @NO };
            if (!same && changed) changed();
            return;
        }
        if (code != 200 || !j) return;
        NSMutableDictionary *st = [NSMutableDictionary dictionaryWithObject:@([j[@"linked"] boolValue]) forKey:@"linked"];
        for (NSString *k in @[@"sky_id", @"username", @"name", @"avatar", @"status"]) if (CLDStr(j[k])) st[k] = CLDStr(j[k]);
        // 22.12: against what the menu shows — the kept status. Against gStatus, empty until the first answer of a launch, every
        // first opening of the menu was built twice in a row.
        BOOL same = CLDSkyIDSupported() && [CLDSkyIDState() isEqualToDictionary:st];
        gSupported = YES; gStatus = st;
        [CLDSettings.shared setObject:st forKey:kStatusKey];
        if (!same && changed) changed();
    });
}

void CLDSkyIDCopyID(void) {
    NSString *sid = CLDStr(CLDSkyIDState()[@"sky_id"]);
    if (!sid) return;
    UIPasteboard.generalPasteboard.string = sid;   // the digits only
    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
}
BOOL CLDThemeTextIsLight(void);   // CLDTheme.m
static BOOL gSiteOpened;
void CLDSkyIDLink(UIViewController *host, void (^changed)(void));
// The reference's row: linked — the cabinet; not linked — the link request. The site takes the mod's light or dark.
void CLDSkyIDOpen(UIViewController *host, void (^changed)(void)) {
    if (!CLDSkyIDLinked()) { CLDSkyIDLink(host, changed); return; }
    gSiteOpened = YES;
    CLDSkyOpen([kSkySite stringByAppendingFormat:@"?theme=%@", CLDThemeTextIsLight() ? @"dark" : @"light"]);
}
static void (^gSiteChanged)(void);
void CLDSkyIDOnReturn(void (^changed)(void)) { gSiteChanged = [changed copy]; }

// A SkyID's card: picture (or its first letter), name, @username, «ID 100001».
UIView *CLDSkyIDHead(NSDictionary *who) {
    CLDTheme *t = CLDTheme.shared;
    UIView *v = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 64)];
    v.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    UIImageView *pic = [[UIImageView alloc] initWithFrame:CGRectMake(0, 8, 48, 48)];
    pic.layer.cornerRadius = 24;
    pic.clipsToBounds = YES;
    pic.contentMode = UIViewContentModeScaleAspectFill;
    pic.backgroundColor = t.accentPillBg;
    NSString *name = CLDStr(who[@"name"]), *user = CLDStr(who[@"username"]), *sid = CLDStr(who[@"sky_id"]);
    UILabel *letter = [[UILabel alloc] initWithFrame:pic.bounds];
    NSString *first = name ?: user ?: @"S";
    letter.text = [[first substringToIndex:[first rangeOfComposedCharacterSequenceAtIndex:0].length] uppercaseString];
    letter.textAlignment = NSTextAlignmentCenter;
    letter.font = [UIFont systemFontOfSize:20 weight:UIFontWeightBold];
    letter.textColor = [t inkOn:t.accentPillBg];
    [pic addSubview:letter];
    [v addSubview:pic];
    NSString *au = CLDStr(who[@"avatar"]);
    NSURL *url = [au hasPrefix:@"https://"] ? [NSURL URLWithString:au] : nil;
    if (url) {
        __weak UIImageView *wp = pic; __weak UILabel *wl = letter;
        [[NSURLSession.sharedSession dataTaskWithURL:url completionHandler:^(NSData *d, __unused NSURLResponse *r, __unused NSError *e) {
            UIImage *img = d.length ? [UIImage imageWithData:d] : nil;
            if (img) dispatch_async(dispatch_get_main_queue(), ^{ wp.image = img; wl.hidden = YES; });
        }] resume];
    }
    UIStackView *words = [[UIStackView alloc] initWithFrame:CGRectMake(60, 6, 260, 52)];
    words.axis = UILayoutConstraintAxisVertical;
    words.spacing = 1;
    words.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    UILabel *(^line)(NSString *, UIFont *, UIColor *) = ^UILabel *(NSString *s, UIFont *f, UIColor *c) {
        UILabel *l = [UILabel new];
        l.text = s; l.font = f; l.textColor = c;
        l.lineBreakMode = NSLineBreakByTruncatingTail;
        return l;
    };
    [words addArrangedSubview:line(name ?: (user ? [@"@" stringByAppendingString:user] : @"SkyID"), [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold], t.textPrimary)];
    if (name && user) [words addArrangedSubview:line([@"@" stringByAppendingString:user], [UIFont systemFontOfSize:14], t.textMuted)];
    if (sid) [words addArrangedSubview:line([@"ID " stringByAppendingString:sid], [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightRegular], t.textMuted)];
    [v addSubview:words];
    return v;
}

#pragma mark - linking

static NSTimer *gLinkPoll;
static NSString *gLinkRequest;
static CFTimeInterval gLinkUntil;
static void (^gLinkChanged)(void);

static void CLDSkyLinkStop(void) { [gLinkPoll invalidate]; gLinkPoll = nil; gLinkRequest = nil; }

static void CLDSkyLinkLook(void);
void CLDSkyIDLink(UIViewController *host, void (^changed)(void));
static void CLDSkyLinkPoll(void) {
    if (gLinkPoll) return;
    gLinkPoll = [NSTimer scheduledTimerWithTimeInterval:2.5 repeats:YES block:^(__unused NSTimer *t) { CLDSkyLinkLook(); }];
    gLinkPoll.tolerance = 0.3;
}
static void CLDSkyLinkLook(void) {
    if (!gLinkRequest || CACurrentMediaTime() > gLinkUntil) { CLDSkyLinkStop(); return; }
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;   // only while the mod is on the screen
    NSString *uid = CLDRegistry.shared.currentUID, *req = gLinkRequest;
    if (!uid.length) return;
    NSString *path = [@"/skyid/mod/link/" stringByAppendingString:[req stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLPathAllowedCharacterSet]];
    CLDSkyCall(@"POST", path, @{ @"uid": uid }, ^(NSInteger code, NSDictionary *j) {
        if (code != 200 || ![req isEqualToString:gLinkRequest]) return;
        NSString *state = CLDStr(j[@"state"]);
        if ([state isEqualToString:@"pending"] || !state) return;
        CLDSkyLinkStop();
        void (^changed)(void) = gLinkChanged;
        if ([state isEqualToString:@"done"]) {
            [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
            NSString *user = CLDStr(j[@"username"]), *sid = CLDStr(j[@"sky_id"]);
            NSString *who = [NSString stringWithFormat:CLDL(@"Привязано к @%@ · ID %@"), user ?: @"—", sid ?: @"—"];
            [[[[CLDPanel withTitle:CLDL(@"SkyID")] text:who] quiet:CLDL(@"Готово") tap:nil] show];
            CLDSkyIDRefresh(YES, changed);
            [CLDRegistry.shared refreshShared];   // the SkyID badge comes with the badges
            CLDLog(@"skyid: linked");
            return;
        }
        if ([state isEqualToString:@"conflict"]) {
            CLDSkyFailed(CLDL(@"Этот TikTok уже привязан к другому SkyID. Сначала отвяжите его там."));
            return;
        }
        CLDPanel *p = [[CLDPanel withTitle:CLDL(@"Заявка устарела")] text:CLDL(@"Создай новую и подтверди её на сайте SkyID.")];
        [p primary:CLDL(@"Ещё раз") keepOpen:NO tap:^{ CLDSkyIDLink(nil, changed); }];
        [p quiet:CLDL(@"Закрыть") tap:nil];
        [p show];
    });
}

void CLDSkyIDLink(UIViewController *host, void (^changed)(void)) {
    (void)host;
    CLDRegistry *reg = CLDRegistry.shared;
    NSString *uid = reg.currentUID;
    if (!uid.length) { CLDSkyFailed(CLDL(@"Войди в аккаунт TikTok, чтобы привязать его к SkyID.")); return; }
    NSMutableDictionary *body = [NSMutableDictionary dictionaryWithObject:uid forKey:@"uid"];
    NSString *handle = reg.currentUsername;
    if (handle.length) body[@"handle"] = handle;
    id me = reg.currentUserModel;
    @try {
        id nick = [me valueForKey:@"nickname"];
        if ([nick isKindOfClass:NSString.class]) body[@"nick"] = nick;
        id urls = [[me valueForKey:@"avatarThumb"] valueForKey:@"originURLList"];
        id a = [urls isKindOfClass:NSArray.class] ? [(NSArray *)urls firstObject] : nil;
        if ([a isKindOfClass:NSString.class] && [a hasPrefix:@"https://"]) body[@"avatar"] = a;
    } @catch (__unused NSException *e) {}
    CLDSkyCall(@"POST", @"/skyid/mod/link", body, ^(NSInteger code, NSDictionary *j) {
        if (code == 409) {   // already linked: the status, no request
            CLDSkyIDRefresh(YES, changed);
            [[[[CLDPanel withTitle:CLDL(@"SkyID")] text:CLDL(@"Этот TikTok уже привязан к SkyID.")] quiet:CLDL(@"Закрыть") tap:nil] show];
            return;
        }
        NSString *req = CLDStr(j[@"request"]), *url = CLDStr(j[@"url"]);
        // the SkyID site: id.skytok.site (20.12, owner), or skytok.site/id that leads there
        if (code != 200 || !req || !([url hasPrefix:@"https://id.skytok.site/"] || [url hasPrefix:@"https://skytok.site/"])) {
            CLDSkyFailed(code == 401 ? CLDL(@"Сначала подтверди аккаунт в настройках значков.") : CLDSkyMsg(j, nil));
            return;
        }
        gLinkRequest = req;
        gLinkUntil = CACurrentMediaTime() + 15 * 60;   // the request lives 15 minutes
        gLinkChanged = changed;
        CLDSkyLinkPoll();
        CLDSkyOpen([url stringByAppendingFormat:@"%@theme=%@", [url containsString:@"?"] ? @"&" : @"?", CLDThemeTextIsLight() ? @"dark" : @"light"]);
        CLDLog(@"skyid: link request opened in Safari");
    });
}

#pragma mark - donations

static NSString *CLDSkyDate(id iso) {
    NSString *s = CLDStr(iso);
    if (!s) return nil;
    NSISO8601DateFormatter *in = [NSISO8601DateFormatter new];
    in.formatOptions = NSISO8601DateFormatWithInternetDateTime | NSISO8601DateFormatWithFractionalSeconds;
    NSDate *d = [in dateFromString:s];
    if (!d) { in.formatOptions = NSISO8601DateFormatWithInternetDateTime; d = [in dateFromString:s]; }
    if (!d) return nil;
    return [NSDateFormatter localizedStringFromDate:d dateStyle:NSDateFormatterMediumStyle timeStyle:NSDateFormatterNoStyle];
}
static NSString *CLDSkyOrderState(NSString *st) {
    NSDictionary *m = @{ @"awaiting_payment": CLDL(@"ждём оплату"), @"processing": CLDL(@"выдаём"), @"granted": CLDL(@"выдано"),
                         @"cancelled": CLDL(@"отменён"), @"failed": CLDL(@"ошибка, на сверке"), @"refunded": CLDL(@"возврат") };
    return m[st ?: @""] ?: st ?: @"—";
}

void CLDSkyIDShowDonations(UIViewController *host) {
    (void)host;
    NSString *uid = CLDRegistry.shared.currentUID;
    if (!uid.length) return;
    CLDSkyCall(@"POST", @"/skyid/mod/donations", @{ @"uid": uid }, ^(NSInteger code, NSDictionary *j) {
        if (code == 404) { CLDSkyFailed(CLDL(@"Этот TikTok не привязан к SkyID.")); return; }
        if (code != 200 || !j) { CLDSkyFailed(CLDSkyMsg(j, nil)); return; }
        CLDPanel *p = [CLDPanel withTitle:CLDL(@"Мои донаты")];
        if (CLDStr(j[@"sky_id"])) [p subtitle:[@"SkyID " stringByAppendingString:CLDStr(j[@"sky_id"])]];
        NSArray *rights = [j[@"rights"] isKindOfClass:NSArray.class] ? j[@"rights"] : @[];
        NSArray *orders = [j[@"orders"] isKindOfClass:NSArray.class] ? j[@"orders"] : @[];
        [p section:CLDL(@"Права")];
        int shown = 0;
        for (NSDictionary *r in rights) {
            if (![r isKindOfClass:NSDictionary.class] || ![r[@"active"] boolValue]) continue;
            NSString *until = CLDSkyDate(r[@"until"]);
            [p item:@"checkmark.seal.fill" title:CLDStr(r[@"title"]) ?: CLDStr(r[@"id"]) ?: @"—"
             detail:until ? [NSString stringWithFormat:CLDL(@"до %@"), until] : CLDL(@"навсегда") tap:nil];
            shown++;
        }
        if (!shown) [p text:CLDL(@"Активных прав пока нет.")];
        [p section:CLDL(@"История")];
        if (!orders.count) [p text:CLDL(@"Заказов пока нет.")];
        for (NSDictionary *o in orders) {
            if (![o isKindOfClass:NSDictionary.class]) continue;
            NSString *title = CLDStr(o[@"title"]) ?: CLDStr(o[@"item"]) ?: @"—";
            NSMutableArray *bits = [NSMutableArray array];
            if (CLDStr(o[@"amount_rub"])) [bits addObject:[NSString stringWithFormat:@"%@ ₽", CLDStr(o[@"amount_rub"])]];
            [bits addObject:CLDSkyOrderState(CLDStr(o[@"status"]))];
            if (CLDSkyDate(o[@"created"])) [bits addObject:CLDSkyDate(o[@"created"])];
            NSDictionary *to = [o[@"recipient"] isKindOfClass:NSDictionary.class] ? o[@"recipient"] : nil;
            if (o[@"mine"] && ![o[@"mine"] boolValue] && to) [bits addObject:[NSString stringWithFormat:CLDL(@"подарок @%@"), CLDStr(to[@"username"]) ?: CLDStr(to[@"sky_id"]) ?: @"—"]];
            [p item:@"doc.text" title:title detail:[bits componentsJoinedByString:@" · "] tap:nil];
        }
        [p quiet:CLDL(@"Закрыть") tap:nil];
        [p show];
    });
}

static NSString *gOrder;   // the order being paid, looked at when the mod comes back to the front
static void CLDSkyOrderLook(int tries) {
    NSString *order = gOrder;
    if (!order) return;
    NSString *path = [@"/skyid/donate/order/" stringByAppendingString:[order stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLPathAllowedCharacterSet]];
    CLDSkyCall(@"GET", path, nil, ^(NSInteger code, NSDictionary *j) {
        if (code != 200 || ![order isEqualToString:gOrder]) return;
        NSString *st = CLDStr(j[@"status"]);
        if ([st isEqualToString:@"awaiting_payment"] || [st isEqualToString:@"processing"]) {
            if (tries < 40) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                if (UIApplication.sharedApplication.applicationState == UIApplicationStateActive) CLDSkyOrderLook(tries + 1);
            });
            return;
        }
        gOrder = nil;
        if ([st isEqualToString:@"granted"]) {
            [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
            [[[[CLDPanel withTitle:CLDL(@"Спасибо!")] text:CLDL(@"Значок выдан. Он появится у ника на всех TikTok этого SkyID.")] quiet:CLDL(@"Готово") tap:nil] show];
            [CLDRegistry.shared refreshShared];
            return;
        }
        [[[[CLDPanel withTitle:CLDL(@"Заказ")] text:[NSString stringWithFormat:CLDL(@"Состояние: %@."), CLDSkyOrderState(st)]] quiet:CLDL(@"Закрыть") tap:nil] show];
    });
}
__attribute__((constructor)) static void CLDSkyOrderWatch(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(__unused NSNotification *n) {
            if (gOrder) CLDSkyOrderLook(0);
            if (gLinkRequest) CLDSkyLinkLook();
            if (gSiteOpened) {
                gSiteOpened = NO;
                CLDSkyIDRefresh(YES, gSiteChanged);
                [CLDRegistry.shared refreshShared];
            }
        }];
    });
}

// The second step: who gets it (seen), what, and the payment.
static void CLDSkyPay(NSDictionary *who, NSDictionary *catalog, BOOL gift) {
    NSArray *items = [catalog[@"items"] isKindOfClass:NSArray.class] ? catalog[@"items"] : @[];
    NSDictionary *item = nil;
    for (NSDictionary *i in items) if ([i isKindOfClass:NSDictionary.class] && CLDStr(i[@"id"])) { item = i; break; }
    if (!item) { CLDSkyFailed(CLDL(@"Сейчас нечего оформить. Попробуй позже.")); return; }
    NSString *price = CLDStr(item[@"price_rub"]) ?: CLDStr(item[@"min_rub"]);
    NSString *term = CLDStr(item[@"term_days"]);
    CLDPanel *p = [CLDPanel withTitle:gift ? CLDL(@"Подарок по SkyID") : CLDL(@"Поддержка по SkyID")];
    [p view:CLDSkyIDHead(who) height:64];
    // 21.12 (owner, Saved 334038: «при вводе айди при донате показывается твой аккаунт в TikTok, аватарка и ник, и если всё
    // корректно — открывается кнопка задонатить»): the public card carries the TikToks of that SkyID (handle, nick, picture);
    // each is shown as a head, and with none linked there is nothing to pay for — the badge lives on a TikTok. A server
    // that does not send the list yet (no «tiktok» key) keeps the old way.
    NSArray *tts = [who[@"tiktok"] isKindOfClass:NSArray.class] ? who[@"tiktok"] : nil;
    if (tts) {
        [p section:CLDL(@"TikTok")];
        NSUInteger shown = 0;
        for (NSDictionary *tt in tts) {
            if (![tt isKindOfClass:NSDictionary.class] || shown >= 4) continue;
            NSString *handle = CLDStr(tt[@"handle"]), *nick = CLDStr(tt[@"nick"]);
            if (!handle && !nick) continue;
            NSMutableDictionary *h = [NSMutableDictionary dictionary];
            if (nick) h[@"name"] = nick;
            if (handle) h[@"username"] = handle;
            if (CLDStr(tt[@"avatar"])) h[@"avatar"] = CLDStr(tt[@"avatar"]);
            [p view:CLDSkyIDHead(h) height:64];
            shown++;
        }
        if (!shown) {
            [p text:CLDL(@"К этому SkyID не привязан ни один TikTok — значку негде появиться. Пусть получатель привяжет TikTok в SkyTok: Профиль → «Привязать к SkyID».")];
            [p quiet:CLDL(@"Закрыть") tap:nil];
            [p show];
            return;
        }
    }
    [p section:CLDL(@"Значок")];
    NSString *what = [NSString stringWithFormat:@"%@%@", CLDStr(item[@"title"]) ?: CLDStr(item[@"id"]),
                      term ? [NSString stringWithFormat:CLDL(@" · %@ дн."), term] : [@" · " stringByAppendingString:CLDL(@"навсегда")]];
    [p item:@"checkmark.seal.fill" title:what detail:price ? [NSString stringWithFormat:@"%@ ₽", price] : nil tap:nil];
    [p text:CLDL(@"Значок придёт только после подтверждения оплаты от ЮMoney. Страница «успешно» сама ничего не выдаёт.")];
    NSString *rid = CLDStr(who[@"sky_id"]), *itemID = CLDStr(item[@"id"]);
    [p primary:price ? [NSString stringWithFormat:CLDL(@"Оплатить %@ ₽"), price] : CLDL(@"Оплатить") keepOpen:NO tap:^{
        NSMutableDictionary *body = [@{ @"recipient_sky_id": rid, @"item": itemID } mutableCopy];
        NSString *uid = CLDRegistry.shared.currentUID;
        if (uid.length) body[@"uid"] = uid;   // the payer, for the history only
        CLDSkyCall(@"POST", @"/skyid/donate/order", body, ^(NSInteger code, NSDictionary *j) {
            NSString *pay = CLDStr(j[@"pay_url"]), *order = CLDStr(j[@"order"]);
            if (code == 200 && order && [pay hasPrefix:@"https://yoomoney.ru/"]) { gOrder = order; CLDSkyOpen(pay); return; }
            if (code == 404 || code == 410) { CLDSkyFailed(CLDL(@"Этот SkyID недоступен. Проверь номер.")); return; }
            CLDSkyFailed(CLDSkyMsg(j, nil));
        });
    }];
    [p quiet:CLDL(@"Отмена") tap:nil];
    [p show];
}

// A gift: an exact SkyID (digits only), its public card first; the payment stays off until it is seen.
static void CLDSkyGift(NSDictionary *catalog) {
    CLDPanel *p = [[CLDPanel withTitle:CLDL(@"Подарок по SkyID")] text:CLDL(@"Введи SkyID получателя — только цифры. Перед оплатой покажем, кто это.")];
    UITextField *f = [p field:CLDL(@"SkyID получателя") text:nil];
    f.keyboardType = UIKeyboardTypeNumberPad;
    __weak CLDPanel *wp = p;
    [p primary:CLDL(@"Проверить") keepOpen:YES tap:^{
        NSString *digits = [[f.text componentsSeparatedByCharactersInSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet] componentsJoinedByString:@""];
        if (digits.length < 6 || digits.length > 12) { [wp setError:CLDL(@"Нужен номер SkyID из цифр, например 100001.")]; return; }
        CLDSkyCall(@"GET", [NSString stringWithFormat:@"/skyid/public/%@.json", digits], nil, ^(NSInteger code, NSDictionary *j) {
            if (code == 200 && CLDStr(j[@"sky_id"])) {
                [wp close];
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ CLDSkyPay(j, catalog, YES); });
                return;
            }
            [wp setError:code == 404 ? CLDL(@"Такого SkyID нет.") : code == 410 ? CLDL(@"Этот SkyID недоступен.") : CLDL(@"Сервер не ответил. Попробуй ещё раз.")];
        });
    }];
    [p quiet:CLDL(@"Отмена") tap:nil];
    [p show];
}

void CLDSkyIDDonate(UIViewController *host, void (^changed)(void)) {
    CLDSkyCall(@"GET", @"/skyid/donate/catalog.json", nil, ^(NSInteger code, NSDictionary *cat) {
        if (code != 200 || !cat) { CLDSkyFailed(CLDSkyMsg(cat, nil)); return; }
        NSDictionary *me = CLDSkyIDState();
        BOOL linked = CLDSkyIDLinked() && ![CLDStr(me[@"status"]) isEqualToString:@"deactivated"];
        NSString *any = CLDStr(cat[@"any_url"]);
        CLDPanel *p = [CLDPanel withTitle:CLDL(@"Поддержка по SkyID")];
        [p text:CLDL(@"Значок Supporter выдаётся на SkyID и виден у ника на всех привязанных к нему TikTok.")];
        [p section:CLDL(@"Кому")];
        if (linked) {
            NSString *who = [NSString stringWithFormat:@"%@ · ID %@", CLDStr(me[@"username"]) ? [@"@" stringByAppendingString:CLDStr(me[@"username"])] : CLDL(@"Мой SkyID"), CLDStr(me[@"sky_id"])];
            [p item:@"person.crop.circle.fill" title:CLDL(@"Себе") detail:who tap:^{
                // 21.12 (334038): own TikToks are shown too — the public card has them; without an answer, the saved status
                NSString *sid = CLDStr(me[@"sky_id"]);
                if (!sid) { CLDSkyPay(me, cat, NO); return; }
                CLDSkyCall(@"GET", [NSString stringWithFormat:@"/skyid/public/%@.json", sid], nil, ^(NSInteger code, NSDictionary *j) {
                    CLDSkyPay(code == 200 && CLDStr(j[@"sky_id"]) ? j : me, cat, NO);
                });
            }];
        } else {
            [p item:@"link" title:CLDL(@"Привяжите SkyID, чтобы получить значок") detail:CLDL(@"Профиль → «Привязать к SkyID»") tap:^{ CLDSkyIDLink(host, changed); }];
        }
        [p item:@"gift.fill" title:CLDL(@"Подарок по SkyID") detail:CLDL(@"по точному номеру получателя") tap:^{ CLDSkyGift(cat); }];
        if ([any hasPrefix:@"https://yoomoney.ru/"]) {
            [p section:nil];
            [p item:@"heart.circle.fill" title:CLDL(@"Пожертвовать любую сумму") detail:CLDL(@"без значка") tap:^{ CLDSkyOpen(any); }];
        }
        [p quiet:CLDL(@"Закрыть") tap:nil];
        [p show];
    });
}
