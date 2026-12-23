// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// CLDAdminSkyID — the admin finds a person by SkyID, @username or TikTok UID, and gives badges to a whole SkyID.
// 22.12 (owner, Saved 335645: «сделай что бейджи я могу выдавать по айди из «пожертвования», вообще по сути это и есть главный
// айди, короче интегрируй там все, сделай как в маргите все системы айди»): the SkyID (the number on «Пожертвования») is the
// person's one ID, as the reference's own ID is. A SkyID opens as one sheet: the person (picture, name, @username, ID), the
// TikToks linked to it, and the badges as ticks — a tick gives the badge to every one of those TikToks (badges stay kept
// per TikTok UID in the shared list, so everything already given keeps working). The server tells the admin which TikTok
// UIDs a SkyID has (POST /mod/admin/skyid/lookup, api-contract-admin-skyid-lookup.md: only an approved admin phone's
// signature opens it — 404 without one, 403 {"error":"device"} when the approval is gone); without it the public card's
// TikToks are matched by @username with the accounts the mod already knows. A TikTok linked later gets the badges the
// owner gave its SkyID's other TikToks from the server itself.
#import <UIKit/UIKit.h>
#import "CLDPanel.h"
#import "Components/CLDM3Table.h"
#import "CLDRegistry.h"
#import "CLDLoc.h"
#import "CLDTheme.h"
#import "CLDHostTheme.h"
#import "CLDSheet.h"
#import "CLDAdminDevice.h"
#import "CLDLogger.h"

void CLDAdminSheetOpen(NSString *uid, NSString *name, UIViewController *host, void (^changed)(void));
void CLDAdminSkySheet(NSDictionary *card, UIViewController *host, void (^changed)(void));

static NSString * const kSkyBase = @"https://skytok.site";
static NSString *CLDSkyStr(id v) {
    if ([v isKindOfClass:NSString.class] && [v length]) return v;
    if ([v isKindOfClass:NSNumber.class]) return [v stringValue];
    return nil;
}

// What was typed: a SkyID (up to 9 digits, from 100001 — the server's own rule), a TikTok UID (other digits) or an @username.
typedef NS_ENUM(NSInteger, CLDAdminQuery) { CLDAdminQuerySkyID, CLDAdminQueryUID, CLDAdminQueryHandle, CLDAdminQueryNone };
static CLDAdminQuery CLDAdminKind(NSString *text, NSString **clean) {
    NSString *s = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    for (NSString *pre in @[@"ID", @"id", @"#", @"№"]) if ([s hasPrefix:pre]) s = [[s substringFromIndex:pre.length] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    NSString *digits = [s stringByReplacingOccurrencesOfString:@" " withString:@""];
    if (digits.length && [digits rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location == NSNotFound) {
        if (clean) *clean = digits;
        return digits.length <= 9 && digits.longLongValue >= 100001 ? CLDAdminQuerySkyID : CLDAdminQueryUID;
    }
    NSString *h = [CLDRegistry normalizeUsername:s];
    if (clean) *clean = h;
    return h.length ? CLDAdminQueryHandle : CLDAdminQueryNone;
}

// POST /mod/admin/skyid/lookup {q}: code 0 when the server could not be reached; 404 with error «not_found» — nobody;
// 404 without it — the server has no such call yet.
static void CLDAdminLookup(NSString *q, void (^done)(NSInteger code, NSDictionary *json)) {
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:[kSkyBase stringByAppendingString:@"/mod/admin/skyid/lookup"]]];
    r.HTTPMethod = @"POST";
    r.timeoutInterval = 15;
    [r setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    r.HTTPBody = [NSJSONSerialization dataWithJSONObject:@{ @"q": q ?: @"" } options:0 error:nil];
    // the server opens this call to an approved phone's signature only: the stand-in token makes CLDAdminSign sign it
    NSString *token = CLDAdminDeviceReady() ? CLDAdminSignedToken : [CLDRegistry.shared adminTokenNow];
    if (token.length) [r setValue:[@"Bearer " stringByAppendingString:token] forHTTPHeaderField:@"Authorization"];
    CLDAdminSign(r);
    [[NSURLSession.sharedSession dataTaskWithRequest:r completionHandler:^(NSData *d, NSURLResponse *resp, __unused NSError *e) {
        NSInteger code = [resp isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        id j = d.length ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        CLDAdminNoteRefusal(code, j);
        dispatch_async(dispatch_get_main_queue(), ^{ done(code, [j isKindOfClass:NSDictionary.class] ? j : nil); });
    }] resume];
}
static void CLDSkyPublic(NSString *skyID, void (^done)(NSInteger code, NSDictionary *json)) {
    NSURL *u = [NSURL URLWithString:[NSString stringWithFormat:@"%@/skyid/public/%@.json", kSkyBase, skyID]];
    [[NSURLSession.sharedSession dataTaskWithURL:u completionHandler:^(NSData *d, NSURLResponse *resp, __unused NSError *e) {
        NSInteger code = [resp isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        id j = d.length ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{ done(code, [j isKindOfClass:NSDictionary.class] ? j : nil); });
    }] resume];
}

static void CLDAdminSay(NSString *title, NSString *text) {
    [[[[CLDPanel withTitle:title] text:text] quiet:CLDL(@"Закрыть") tap:nil] show];
}

// The public card's TikToks with the UIDs the mod knows for their @usernames (the server's own list has them all).
static NSDictionary *CLDCardFromPublic(NSDictionary *pub) {
    NSMutableDictionary *card = [pub mutableCopy];
    NSMutableArray *tts = [NSMutableArray array];
    for (NSDictionary *tt in ([pub[@"tiktok"] isKindOfClass:NSArray.class] ? pub[@"tiktok"] : @[])) {
        if (![tt isKindOfClass:NSDictionary.class]) continue;
        NSMutableDictionary *m = [tt mutableCopy];
        NSString *h = CLDSkyStr(tt[@"handle"]);
        NSString *uid = h ? [CLDRegistry.shared uidForUsername:h] : nil;
        if (uid) m[@"uid"] = uid;
        [tts addObject:m];
    }
    card[@"tiktoks"] = tts;
    card[@"cld_public"] = @YES;   // matched by @username: some UIDs may be unknown
    return card;
}

// by: "" — whatever was typed; "handle", "uid", "skyid" — the admin page's own rows (frame 31), read as that and nothing else.
void CLDAdminFindBy(NSString *by, UIViewController *host, void (^changed)(void)) {
    __weak UIViewController *wh = host;
    BOOL handle = [by isEqualToString:@"handle"], uid = [by isEqualToString:@"uid"], sky = [by isEqualToString:@"skyid"];
    void (^found)(NSString *) = ^(NSString *text) {
        UIViewController *h = wh;
        NSString *q = nil;
        CLDAdminQuery kind = CLDAdminKind(text, &q);
        if (handle) { q = [CLDRegistry normalizeUsername:text]; kind = q.length ? CLDAdminQueryHandle : CLDAdminQueryNone; }
        if (kind != CLDAdminQueryNone && ((uid && kind == CLDAdminQueryHandle) || (sky && kind != CLDAdminQuerySkyID))) {
            CLDAdminSay(CLDL(@"Не нашёл"), uid ? CLDL(@"UID состоит только из цифр.") : CLDL(@"SkyID состоит из цифр, их не больше девяти."));
            return;
        }
        if (uid && kind != CLDAdminQueryNone) kind = CLDAdminQueryUID;
        if (kind == CLDAdminQueryNone || !h) return;
        NSString *known = kind == CLDAdminQueryUID ? [CLDRegistry normalizeUID:q] : kind == CLDAdminQueryHandle ? [CLDRegistry.shared uidForUsername:q] : nil;
        CLDAdminLookup(kind == CLDAdminQueryHandle ? [@"@" stringByAppendingString:q] : q, ^(NSInteger code, NSDictionary *j) {
            UIViewController *host2 = wh;
            if (!host2) return;
            if (code == 200 && CLDSkyStr(j[@"sky_id"])) { CLDAdminSkySheet(j, host2, changed); return; }
            BOOL nobody = code == 404 && [j[@"error"] isEqual:@"not_found"];
            BOOL unapproved = !CLDAdminDeviceReady() || (code == 403 && [j[@"error"] isEqual:@"device"]);
            if (code > 0 && !nobody) CLDLog(@"admin find: lookup %ld %@", (long)code, j[@"error"] ?: @"");
            if (kind == CLDAdminQuerySkyID) {
                if (nobody) { CLDAdminSay(CLDL(@"Не нашёл"), [NSString stringWithFormat:CLDL(@"SkyID %@ нет."), q]); return; }
                CLDSkyPublic(q, ^(NSInteger pc, NSDictionary *pj) {
                    UIViewController *host3 = wh;
                    if (!host3) return;
                    if (pc == 200 && CLDSkyStr(pj[@"sky_id"])) { CLDAdminSkySheet(CLDCardFromPublic(pj), host3, changed); return; }
                    CLDAdminSay(CLDL(@"Не нашёл"), pc == 404 || pc == 410 ? [NSString stringWithFormat:CLDL(@"SkyID %@ нет или он отключён."), q]
                                                                       : CLDL(@"Сервер не ответил. Попробуй ещё раз."));
                });
                return;
            }
            if (known.length) {   // a TikTok with no SkyID (or the server cannot tell yet): its own sheet
                CLDAdminSheetOpen(known, kind == CLDAdminQueryHandle ? q : [CLDRegistry.shared nameForUID:known], host2, changed);
                return;
            }
            CLDAdminSay(CLDL(@"Не нашёл"), unapproved
                ? CLDL(@"Искать по SkyID и @нику на сервере может только одобренный телефон: Админ-панель → Сервер → «Это устройство». Пока что открой профиль человека в TikTok и вернись сюда — он будет в «Последний открытый».")
                : CLDL(@"Этого ника нет ни в SkyID, ни среди знакомых моду. Открой профиль человека в TikTok и вернись сюда — он будет в «Последний открытый». Или введи SkyID либо UID."));
        });
    };
    NSString *name = handle ? CLDL(@"Найти по @username") : uid ? CLDL(@"Найти или добавить по UID") : sky ? CLDL(@"Найти по SkyID") : CLDL(@"Найти человека");
    NSString *hint = handle ? CLDL(@"@ник") : uid ? CLDL(@"например 6912345678901234567") : sky ? @"100001" : CLDL(@"SkyID, @ник или UID");
    if (CLDM3Ask(name, nil, hint, nil, ^(UITextField *f) {
            f.autocapitalizationType = UITextAutocapitalizationTypeNone;
            f.autocorrectionType = UITextAutocorrectionTypeNo;
            if (uid || sky) f.keyboardType = UIKeyboardTypeNumberPad;
        }, CLDL(@"Найти"), CLDL(@"Отмена"), ^(NSString *text) { if (text.length) found(text); })) return;
    [CLDSheet showTextFieldFrom:host title:name placeholder:hint text:nil onDone:found];
}
void CLDAdminFind(UIViewController *host, void (^changed)(void)) { CLDAdminFindBy(@"", host, changed); }

// From a TikTok's own sheet: the SkyID it is linked to.
void CLDAdminSkyIDOfUID(NSString *uid, UIViewController *host, void (^changed)(void)) {
    __weak UIViewController *wh = host;
    CLDAdminLookup(uid, ^(NSInteger code, NSDictionary *j) {
        UIViewController *h = wh;
        if (!h) return;
        if (code == 200 && CLDSkyStr(j[@"sky_id"])) { CLDAdminSkySheet(j, h, changed); return; }
        if (code == 404 && [j[@"error"] isEqual:@"not_found"]) { CLDAdminSay(CLDL(@"SkyID"), CLDL(@"Этот TikTok не привязан к SkyID.")); return; }
        if (!CLDAdminDeviceReady() || code == 403 || code == 404) {   // 404 without "not_found": the call was not signed
            CLDAdminSay(CLDL(@"SkyID"), CLDL(@"SkyID по TikTok сервер показывает только одобренному телефону: Админ-панель → Сервер → «Это устройство»."));
            return;
        }
        CLDAdminSay(CLDL(@"SkyID"), CLDL(@"Сервер не ответил. Попробуй ещё раз."));
    });
}

// The person at the top: picture (or the first letter), name, @username, the SkyID.
static UIView *CLDAdminSkyHead(NSDictionary *card) {
    CLDTheme *t = CLDTheme.shared;
    NSString *name = CLDSkyStr(card[@"name"]), *user = CLDSkyStr(card[@"username"]), *sid = CLDSkyStr(card[@"sky_id"]);
    UIView *v = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 64)];
    UIImageView *pic = [[UIImageView alloc] initWithFrame:CGRectMake(0, 8, 48, 48)];
    pic.layer.cornerRadius = 14;   // the SkyID site's square picture
    pic.layer.cornerCurve = kCACornerCurveContinuous;
    pic.clipsToBounds = YES;
    pic.contentMode = UIViewContentModeScaleAspectFill;
    pic.backgroundColor = t.accentPillBg;
    UILabel *letter = [[UILabel alloc] initWithFrame:pic.bounds];
    NSString *first = name.length ? name : user.length ? user : @"S";
    letter.text = [[first substringToIndex:[first rangeOfComposedCharacterSequenceAtIndex:0].length] uppercaseString];
    letter.textAlignment = NSTextAlignmentCenter;
    letter.font = [UIFont systemFontOfSize:20 weight:UIFontWeightBold];
    letter.textColor = [t inkOn:t.accentPillBg];
    [pic addSubview:letter];
    [v addSubview:pic];
    NSURL *url = CLDSkyStr(card[@"avatar"]) ? [NSURL URLWithString:card[@"avatar"]] : nil;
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
    [words addArrangedSubview:line(name.length ? name : user.length ? [@"@" stringByAppendingString:user] : @"SkyID",
                                   [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold], t.textPrimary)];
    NSMutableArray *bits = [NSMutableArray array];
    if (name.length && user.length) [bits addObject:[@"@" stringByAppendingString:user]];
    if (sid) [bits addObject:[@"ID " stringByAppendingString:sid]];
    [words addArrangedSubview:line([bits componentsJoinedByString:@" · "], [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightRegular], t.textMuted)];
    if (t.design == CLDDesignMaterial) {   // 23.12 (frame 31): the menu's own font and roles, repainted with TikTok's theme
        CLDWear(pic, CLDRolePrimaryContainer, -1);
        CLDWear(letter, -1, CLDRoleOnContainer);
        letter.font = [t m3FontOfSize:20 wght:700];
        [words.arrangedSubviews enumerateObjectsUsingBlock:^(UIView *w, NSUInteger i, __unused BOOL *stop) {
            UILabel *l = (UILabel *)w;
            l.font = [t m3FontOfSize:i ? 13 : 17 wght:i ? 400 : 700];
            CLDWear(l, -1, i ? CLDRoleOnSurfaceVariant : CLDRoleOnSurface);
        }];
    }
    [v addSubview:words];
    v.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    return v;
}

static void CLDAdminSkyAgain(NSDictionary *card, UIViewController *host, void (^changed)(void)) {
    if (changed) changed();
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        CLDAdminSkySheet(card, host, changed);
    });
}

void CLDAdminSkySheet(NSDictionary *card, UIViewController *host, void (^changed)(void)) {
    CLDRegistry *reg = CLDRegistry.shared;
    NSString *sid = CLDSkyStr(card[@"sky_id"]);
    CLDPanel *p = [CLDPanel withTitle:@"SkyID"];
    [p view:CLDAdminSkyHead(card) height:64];
    if ([card[@"status"] isEqual:@"deactivated"]) [p text:CLDL(@"Аккаунт SkyID отключён.")];

    // its TikToks: the known UIDs take the badges
    NSMutableArray<NSDictionary *> *tts = [NSMutableArray array];
    for (NSDictionary *tt in ([card[@"tiktoks"] isKindOfClass:NSArray.class] ? card[@"tiktoks"] : @[]))
        if ([tt isKindOfClass:NSDictionary.class]) [tts addObject:tt];
    NSMutableArray<NSDictionary *> *known = [NSMutableArray array];
    for (NSDictionary *tt in tts) if ([CLDRegistry normalizeUID:CLDSkyStr(tt[@"uid"])]) [known addObject:tt];

    [p section:CLDL(@"TikTok")];
    if (!tts.count) [p text:CLDL(@"К этому SkyID не привязан ни один TikTok — значкам негде появиться. Привязка: SkyTok → Профиль → «Привязать к SkyID».")];
    for (NSDictionary *tt in tts) {
        NSString *uid = [CLDRegistry normalizeUID:CLDSkyStr(tt[@"uid"])], *handle = CLDSkyStr(tt[@"handle"]), *nick = CLDSkyStr(tt[@"nick"]);
        NSString *title = handle ? [@"@" stringByAppendingString:handle] : nick ?: uid ?: @"TikTok";
        NSString *detail = uid ? [NSString stringWithFormat:CLDL(@"%lu значк."), (unsigned long)[reg badgeDefsForUID:uid].count]
                               : CLDL(@"UID неизвестен");
        [p item:@"person.crop.circle" title:title detail:detail tap:^{
            if (uid) { CLDAdminSheetOpen(uid, handle, host, changed); return; }
            CLDAdminSay(title, CLDL(@"Мод не знает UID этого TikTok: сервер ещё не отдаёт его. Открой профиль в TikTok и вернись сюда — тогда значки дойдут и до него."));
        }];
    }

    if (known.count) {
        // a badge is ticked when every known TikTok of the SkyID has it
        NSMutableArray<NSSet *> *held = [NSMutableArray array];
        for (NSDictionary *tt in known) {
            NSMutableSet *s = [NSMutableSet set];
            for (CLDBadgeDef *d in [reg badgeDefsForUID:CLDSkyStr(tt[@"uid"])]) if (d.bid) [s addObject:d.bid];
            [held addObject:s];
        }
        BOOL (^all)(NSString *) = ^BOOL(NSString *bid) { for (NSSet *s in held) if (![s containsObject:bid]) return NO; return YES; };
        BOOL (^any)(NSString *) = ^BOOL(NSString *bid) { for (NSSet *s in held) if ([s containsObject:bid]) return YES; return NO; };
        void (^give)(NSString *, BOOL, NSString *) = ^(NSString *bid, BOOL on, NSString *note) {
            BOOL ok = YES;
            for (NSDictionary *tt in known) {
                NSString *uid = CLDSkyStr(tt[@"uid"]);
                BOOL r = note ? [reg setBadge:bid granted:on forUID:uid name:CLDSkyStr(tt[@"handle"]) nick:CLDSkyStr(tt[@"nick"]) note:note]
                              : [reg setBadge:bid granted:on forUID:uid name:CLDSkyStr(tt[@"handle"]) nick:CLDSkyStr(tt[@"nick"])];
                ok = ok && r;
            }
            CLDLog(@"admin: %@ %@ on SkyID %@ (%lu TikTok)", on ? @"gave" : @"took", bid, sid ?: @"?", (unsigned long)known.count);
            if (!ok) CLDAdminSay(CLDL(@"Не получилось"), CLDL(@"Часть TikTok не приняла значок. Открой их по одному."));
            CLDAdminSkyAgain(card, host, changed);
        };
        [p section:known.count > 1 ? [NSString stringWithFormat:CLDL(@"Значки на все %lu TikTok"), (unsigned long)known.count] : CLDL(@"Значки")];
        NSMutableArray<NSString *> *has = [NSMutableArray array], *rest = [NSMutableArray array];
        for (NSString *bid in reg.catalogIDs) if ([reg canGrant:bid]) [(any(bid) ? has : rest) addObject:bid];
        for (NSString *bid in [has arrayByAddingObjectsFromArray:rest]) {
            CLDBadgeDef *d = [reg badgeForID:bid];
            BOOL on = all(bid), part = !on && any(bid);
            NSString *title = d.title.length ? d.title : bid;
            if (part) title = [title stringByAppendingString:CLDL(@" · не на всех")];
            [p option:title chosen:on stay:NO tap:^{
                if ([bid isEqualToString:@"idea"] && !on) {   // given with the feature's name
                    CLDPanel *f = [CLDPanel withTitle:CLDL(@"Название фишки")];
                    UITextField *t = [f field:CLDL(@"например: Папки чатов") text:nil];
                    [f primary:CLDL(@"Выдать") keepOpen:NO tap:^{
                        NSString *n = [t.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
                        if (n.length) give(bid, YES, n); else CLDAdminSkyAgain(card, host, changed);
                    }];
                    [f quiet:CLDL(@"Отмена") tap:^{ CLDAdminSkyAgain(card, host, changed); }];
                    [f show];
                    return;
                }
                give(bid, !on, nil);
            }];
        }
        if (known.count < tts.count)
            [p text:[NSString stringWithFormat:CLDL(@"Значки получат %lu из %lu TikTok: UID остальных мод пока не знает."), (unsigned long)known.count, (unsigned long)tts.count]];
    }

    [p section:nil];
    if (sid) [p item:@"doc.on.doc" title:CLDL(@"Скопировать SkyID") detail:sid tap:^{
        UIPasteboard.generalPasteboard.string = sid;
        [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
    }];
    [p quiet:CLDL(@"Закрыть") tap:nil];
    [p show];
}
