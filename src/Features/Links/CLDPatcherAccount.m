// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// SkyStore accounts (2.1.21, owner 24.11: «вход в патчер через TikTok-аккаунт в SkyTok, привязка Telegram через бота,
// кнопка Telegram в TikTok-профиле, скрываемая в моде и в патчере»). The server and SkyStore 1.3.0 hold the other
// halves (server/vps/accounts.mjs).
//
// Login: SkyStore opens skytok://patcher-login?code=<16 a-z0-9>. The mod asks «Войти в SkyStore как @handle?»; on
// «Войти» it sends the logged-in account (uid, @handle, nickname, a small avatar) with the code to
// POST https://skytok.site/account/login/confirm and opens skytokpatcher://login?code=…; on «Отмена» it tells the server
// (POST /account/login/cancel) and opens skytokpatcher://login?code=…&cancel=1. Not logged in to TikTok: it says so and
// sends SkyStore back the same way, cancelled.
// Profile: once an account has logged in, the mod sends its current @handle, nickname and avatar at launch
// (POST /account/refresh); a 404 means it never logged in (or the account is gone): it stops until the next login.
// Telegram: GET https://skytok.site/tg.json → {uid: tg username} of everyone who linked and did not hide it (kept 60 s);
// the profile of such an account gets a Telegram capsule (CLDRecPlaque.x). «Кнопка Telegram в профиле» in the mod's
// menu sends POST /account/tg/visibility {uid, hidden}.
// Trust is the one of me.json: the server believes the uid the mod sends.
#import <UIKit/UIKit.h>
#import "CLDM3Table.h"
#import "CLDRegistry.h"
#import <QuartzCore/QuartzCore.h>
#import "CLDSettings.h"
#import "CLDSheet.h"
#import "CLDLoc.h"
#import "CLDLogger.h"
#import "CLDDownloadHUD.h"
NSString *CLDVerifyToken(NSString *uid);   // CLDVerify.x (2.1.40)

static NSString * const kAccountBase = @"https://skytok.site";

static UIViewController *CLDAccTop(void) {
    UIWindow *w = nil;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes)
        if ([s isKindOfClass:UIWindowScene.class]) for (UIWindow *x in ((UIWindowScene *)s).windows) if (x.isKeyWindow) w = x;
    UIViewController *top = w.rootViewController;
    while (top.presentedViewController && !top.presentedViewController.isBeingDismissed) top = top.presentedViewController;
    return top;
}

// When SkyTok last came to the front (or started): a sign-in link is taken only right after that.
static CFTimeInterval gFrontSince;
static CFTimeInterval CLDAccFrontSince(void) { return gFrontSince; }
__attribute__((constructor)) static void CLDAccFrontWatch(void) {
    gFrontSince = CACurrentMediaTime();   // a launch by the link counts as coming to the front
    dispatch_async(dispatch_get_main_queue(), ^{
        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationWillEnterForegroundNotification object:nil queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(__unused NSNotification *n) { gFrontSince = CACurrentMediaTime(); }];
    });
}

static void CLDAccPost(NSString *path, NSDictionary *body, void (^done)(NSInteger code, NSDictionary *json)) {
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:[kAccountBase stringByAppendingString:path]]];
    r.HTTPMethod = @"POST";
    r.timeoutInterval = 20;
    [r setValue:@"application/json" forHTTPHeaderField:@"content-type"];
    // 2.1.70 (server contract 05.12): calls about an account carry the proof that this phone holds it
    NSString *proofUID = [body[@"uid"] isKindOfClass:NSString.class] ? body[@"uid"] : CLDRegistry.shared.currentUID;
    NSString *proof = proofUID.length ? CLDVerifyToken(proofUID) : nil;
    if (proof.length) [r setValue:proof forHTTPHeaderField:@"x-skytok-verify"];
    r.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:nil];
    [[NSURLSession.sharedSession dataTaskWithRequest:r completionHandler:^(NSData *d, NSURLResponse *resp, NSError *err) {
        NSInteger code = [resp isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        id json = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        if (err) CLDLog(@"patcher account: %@ failed (%@)", path, err.localizedDescription);
        dispatch_async(dispatch_get_main_queue(), ^{ if (done) done(code, [json isKindOfClass:NSDictionary.class] ? json : nil); });
    }] resume];
}

static void CLDOpenPatcher(NSString *code, BOOL cancel) {
    NSString *u = [NSString stringWithFormat:@"skytokpatcher://login?code=%@%@", code, cancel ? @"&cancel=1" : @""];
    [UIApplication.sharedApplication openURL:[NSURL URLWithString:u] options:@{} completionHandler:^(BOOL ok) {
        if (!ok) CLDLog(@"patcher account: SkyStore did not open");
    }];
}

// The logged-in account as the server wants it; the avatar is fetched (≈160 px JPEG, ≤ 120 KB, base64).
static void CLDAccProfile(void (^done)(NSDictionary *profile)) {
    CLDRegistry *reg = CLDRegistry.shared;
    NSString *uid = reg.currentUID, *handle = reg.currentUsername;
    if (!uid.length || !handle.length) { done(nil); return; }
    id user = reg.currentUserModel;
    NSString *nick = nil;
    NSArray *urls = nil;
    @try {
        id n = [user valueForKey:@"nickname"];
        if ([n isKindOfClass:NSString.class]) nick = n;
        urls = [[user valueForKey:@"avatarThumb"] valueForKey:@"originURLList"];
    } @catch (__unused NSException *e) {}
    NSMutableDictionary *p = [@{ @"uid": uid, @"handle": handle, @"nick": nick ?: handle } mutableCopy];
    NSString *au = [urls isKindOfClass:NSArray.class] && [urls.firstObject isKindOfClass:NSString.class] ? urls.firstObject : nil;
    if (!au.length) { done(p); return; }
    [[NSURLSession.sharedSession dataTaskWithURL:[NSURL URLWithString:au] completionHandler:^(NSData *d, __unused NSURLResponse *r, __unused NSError *e) {
        UIImage *img = d ? [UIImage imageWithData:d] : nil;
        NSString *b64 = nil;
        if (img.size.width > 1) {
            CGFloat side = 160;
            UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
            fmt.scale = 1;
            UIImage *small = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(side, side) format:fmt] imageWithActions:^(__unused UIGraphicsImageRendererContext *c) {
                [img drawInRect:CGRectMake(0, 0, side, side)];
            }];
            NSData *jpg = nil;
            for (CGFloat q = 0.8; q >= 0.3; q -= 0.1) { jpg = UIImageJPEGRepresentation(small, q); if (jpg.length <= 120 * 1024) break; }
            if (jpg.length <= 120 * 1024) b64 = [jpg base64EncodedStringWithOptions:0];
        }
        dispatch_async(dispatch_get_main_queue(), ^{ if (b64) p[@"avatar"] = b64; done(p); });
    }] resume];
}

static NSString *CLDLoginCode(NSURL *url) {
    NSURLComponents *c = [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO];
    for (NSURLQueryItem *q in c.queryItems) {
        if (![q.name isEqualToString:@"code"]) continue;
        NSString *v = q.value.lowercaseString ?: @"";
        NSCharacterSet *bad = [NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyz0123456789"].invertedSet;
        if (v.length == 16 && [v rangeOfCharacterFromSet:bad].location == NSNotFound) return v;
    }
    return nil;
}


// 2.1.70 (server contract 05.12, BUG #1 / #3): the server signs in only an account that proved itself (the verify token),
// and asks for the 6-digit PIN SkyStore shows when the confirming phone is not on the network the sign-in began from.
void CLDVerifyPresent(UIViewController *from, void (^done)(BOOL verified));
static void CLDAccConfirm(NSString *code, NSDictionary *body, NSString *pin);
static void CLDAccDigits(UITextField *f) {
    f.keyboardType = UIKeyboardTypeNumberPad;
    f.textContentType = UITextContentTypeOneTimeCode;
}
static void CLDAccAskPin(NSString *code, NSDictionary *body, NSInteger left, BOOL wrong) {
    UIViewController *top = CLDAccTop();
    if (!top) return;
    NSString *msg = wrong ? [NSString stringWithFormat:CLDL(@"Код не подошёл. Осталось попыток: %ld."), (long)left]
                          : CLDL(@"Вход начат из другой сети. Введи 6 цифр, которые сейчас показывает SkyStore.");
    if (CLDM3Ask(CLDL(@"Код из SkyStore"), msg, @"000000", nil, ^(UITextField *f) { CLDAccDigits(f); }, CLDL(@"Войти"), CLDL(@"Отмена"), ^(NSString *pin) {
            if (pin) CLDAccConfirm(code, body, pin); else CLDOpenPatcher(code, YES);
        })) return;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:CLDL(@"Код из SkyStore") message:msg preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *f) {
        f.keyboardType = UIKeyboardTypeNumberPad;
        f.textContentType = UITextContentTypeOneTimeCode;
        f.placeholder = @"000000";
    }];
    [a addAction:[UIAlertAction actionWithTitle:CLDL(@"Отмена") style:UIAlertActionStyleCancel handler:^(__unused UIAlertAction *x) { CLDOpenPatcher(code, YES); }]];
    __weak UIAlertController *wa = a;
    [a addAction:[UIAlertAction actionWithTitle:CLDL(@"Войти") style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *x) {
        NSString *pinText = [wa.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet] ?: @"";
        CLDAccConfirm(code, body, pinText);
    }]];
    [top presentViewController:a animated:YES completion:nil];
}
static void CLDAccConfirm(NSString *code, NSDictionary *body, NSString *pin) {
    NSMutableDictionary *b = [body mutableCopy];
    if (pin.length) b[@"pin"] = pin;
    NSString *uid = [body[@"uid"] isKindOfClass:NSString.class] ? body[@"uid"] : nil;
    NSString *proof = uid ? CLDVerifyToken(uid) : nil;
    if (proof) b[@"verify"] = proof;
    CLDAccPost(@"/account/login/confirm", b, ^(NSInteger http, NSDictionary *json) {
        NSString *err = [json[@"error"] isKindOfClass:NSString.class] ? json[@"error"] : @"";
        if (http == 200 && [json[@"ok"] boolValue]) {
            [CLDSettings.shared setObject:uid forKey:@"patcher.accountUID"];
            CLDLog(@"patcher account: logged in as @%@", body[@"handle"]);
            CLDOpenPatcher(code, NO);
            return;
        }
        CLDLog(@"patcher account: login refused (%ld %@)", (long)http, err);
        NSInteger left = [json[@"left"] respondsToSelector:@selector(integerValue)] ? [json[@"left"] integerValue] : 0;
        if (http == 428) { CLDAccAskPin(code, body, left, [err isEqualToString:@"bad_pin"]); return; }
        UIViewController *t2 = CLDAccTop();
        if (http == 403 && [err isEqualToString:@"verify_required"]) {
            [CLDSheet showActionsFrom:t2 title:CLDL(@"Сначала подтверди аккаунт")
                             subtitle:CLDL(@"SkyStore пускает только подтверждённый аккаунт TikTok: так никто не войдёт под твоим именем. Это займёт минуту.")
                              actions:@[CLDL(@"Подтвердить"), CLDL(@"Отмена")] symbols:@[@"checkmark.seal", @"xmark"] destructive:-1 onPick:^(NSInteger k) {
                if (k != 0) { CLDOpenPatcher(code, YES); return; }
                CLDVerifyPresent(t2, ^(BOOL verified) { if (verified) CLDAccConfirm(code, body, pin); else CLDOpenPatcher(code, YES); });
            }];
            return;
        }
        NSString *why = http == 410 ? CLDL(@"Код входа устарел. Начни вход в SkyStore заново.")
                      : http == 409 ? CLDL(@"Этот код входа уже использован. Начни вход в SkyStore заново.")
                      : http == 400 ? CLDL(@"Профиль не прочитался. Открой свой профиль в TikTok и попробуй снова.")
                                    : CLDL(@"Сервер не ответил. Проверь интернет и попробуй снова.");
        [CLDSheet showActionsFrom:t2 title:CLDL(@"Не получилось войти") subtitle:why actions:@[CLDL(@"Понятно")] symbols:@[@"exclamationmark.triangle"]
                      destructive:-1 onPick:^(__unused NSInteger k) { CLDOpenPatcher(code, YES); }];
    });
}

// 2.1.75 (owner: «сделай возможность привязывать TikTok к SkyStore вручную, кодом: у кого LiveContainer, SkyTok не
// открывается сам»; server contract 06.12): SkyStore 1.4.7 shows a 6-digit code when SkyTok did not open; it is typed here.
static void CLDAccManualSend(NSString *pin, NSDictionary *profile, UIViewController *host);
void CLDAccLoginByCode(UIViewController *host) {
    NSString *uid = CLDRegistry.shared.currentUID;
    if (!uid.length) {
        [CLDSheet showActionsFrom:host title:CLDL(@"Войти по коду") subtitle:CLDL(@"Сначала войди в TikTok: SkyStore привязывается к твоему аккаунту.")
                          actions:@[CLDL(@"Понятно")] symbols:@[@"person.crop.circle.badge.exclamationmark"] destructive:-1 onPick:^(__unused NSInteger k) {}];
        return;
    }
    if (!CLDVerifyToken(uid)) { CLDVerifyPresent(host, ^(BOOL ok) { if (ok) CLDAccLoginByCode(host); }); return; }
    NSString *words = CLDL(@"Открой SkyStore и начни вход через SkyTok. Если SkyTok не открылся сам, SkyStore покажет 6 цифр: введи их здесь.");
    void (^send)(NSString *) = ^(NSString *pin) {
        NSCharacterSet *notDigit = NSCharacterSet.decimalDigitCharacterSet.invertedSet;
        if (pin.length != 6 || [pin rangeOfCharacterFromSet:notDigit].location != NSNotFound) {
            [CLDSheet showActionsFrom:CLDAccTop() title:CLDL(@"Нужно 6 цифр") subtitle:CLDL(@"Введи код из SkyStore целиком.")
                              actions:@[CLDL(@"Ещё раз"), CLDL(@"Отмена")] symbols:@[@"arrow.clockwise", @"xmark"] destructive:-1 onPick:^(NSInteger k) {
                if (k == 0) CLDAccLoginByCode(CLDAccTop());
            }];
            return;
        }
        CLDAccProfile(^(NSDictionary *profile) { CLDAccManualSend(pin, profile, CLDAccTop()); });
    };
    if (CLDM3Ask(CLDL(@"Войти по коду"), words, @"000000", nil, ^(UITextField *f) { CLDAccDigits(f); }, CLDL(@"Войти"), CLDL(@"Отмена"), ^(NSString *pin) { if (pin) send(pin); })) return;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:CLDL(@"Войти по коду") message:words
                                                        preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *f) {
        f.keyboardType = UIKeyboardTypeNumberPad;
        f.textContentType = UITextContentTypeOneTimeCode;
        f.placeholder = @"000000";
    }];
    [a addAction:[UIAlertAction actionWithTitle:CLDL(@"Отмена") style:UIAlertActionStyleCancel handler:nil]];
    __weak UIAlertController *wa = a;
    [a addAction:[UIAlertAction actionWithTitle:CLDL(@"Войти") style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *x) {
        NSString *pin = [wa.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet] ?: @"";
        send(pin);
    }]];
    [host presentViewController:a animated:YES completion:nil];
}
static void CLDAccManualSend(NSString *pin, NSDictionary *profile, UIViewController *host) {
    if (!profile[@"uid"]) {
        [CLDSheet showActionsFrom:host title:CLDL(@"Не получилось войти") subtitle:CLDL(@"Профиль не прочитался. Открой свой профиль в TikTok и попробуй снова.")
                          actions:@[CLDL(@"Понятно")] symbols:@[@"exclamationmark.triangle"] destructive:-1 onPick:^(__unused NSInteger k) {}];
        return;
    }
    NSMutableDictionary *b = [profile mutableCopy];
    b[@"pin"] = pin;
    NSString *proof = CLDVerifyToken(profile[@"uid"]);
    if (proof) b[@"verify"] = proof;
    CLDAccPost(@"/account/login/manual", b, ^(NSInteger http, NSDictionary *json) {
        NSString *err = [json[@"error"] isKindOfClass:NSString.class] ? json[@"error"] : @"";
        UIViewController *t = CLDAccTop() ?: host;
        if (http == 200 && [json[@"ok"] boolValue]) {
            [CLDSettings.shared setObject:profile[@"uid"] forKey:@"patcher.accountUID"];
            CLDLog(@"patcher account: logged in by code as @%@", profile[@"handle"]);
            [CLDSheet showActionsFrom:t title:CLDL(@"Готово") subtitle:CLDL(@"Вернись в SkyStore: вход завершится сам.")
                              actions:@[CLDL(@"Открыть SkyStore"), CLDL(@"Понятно")] symbols:@[@"arrow.up.forward.app", @"checkmark"] destructive:-1 onPick:^(NSInteger k) {
                if (k == 0) [UIApplication.sharedApplication openURL:[NSURL URLWithString:@"skytokpatcher://"] options:@{} completionHandler:nil];
            }];
            return;
        }
        CLDLog(@"patcher account: login by code refused (%ld %@)", (long)http, err);
        if (http == 401 || [err isEqualToString:@"verify_required"]) { CLDVerifyPresent(t, ^(BOOL ok) { if (ok) CLDAccManualSend(pin, profile, CLDAccTop()); }); return; }
        NSString *why = http == 403 ? CLDL(@"Код не подошёл. Проверь цифры в SkyStore.")
                      : http == 429 ? CLDL(@"Слишком много попыток. Подожди минуту.")
                      : http == 410 ? CLDL(@"Код устарел: он живёт 10 минут. Начни вход в SkyStore заново.")
                      : http == 409 ? CLDL(@"Этот код уже использован. Начни вход в SkyStore заново.")
                      : http == 400 ? CLDL(@"Профиль не прочитался. Открой свой профиль в TikTok и попробуй снова.")
                                    : CLDL(@"Сервер не ответил. Проверь интернет и попробуй снова.");
        [CLDSheet showActionsFrom:t title:CLDL(@"Не получилось войти") subtitle:why actions:@[CLDL(@"Ещё раз"), CLDL(@"Понятно")]
                          symbols:@[@"arrow.clockwise", @"checkmark"] destructive:-1 onPick:^(NSInteger k) { if (k == 0) CLDAccLoginByCode(CLDAccTop()); }];
    });
}

// YES when the URL was the patcher's login (taken here, not given to TikTok).
BOOL CLDPatcherLoginURL(NSURL *url, double delay) {
    if (![url.scheme.lowercaseString isEqualToString:@"skytok"] || ![url.host.lowercaseString isEqualToString:@"patcher-login"]) return NO;
    NSString *code = CLDLoginCode(url);
    if (!code) { CLDLog(@"patcher account: login link without a valid code"); return YES; }
    // 2.1.70 (security audit, BUG #3): a sign-in link counts only when it is what brought SkyTok to the front (SkyStore
    // opens it). One tapped inside TikTok — in a chat, a comment — while SkyTok has been open for a while is somebody
    // else's and is dropped.
    if (CACurrentMediaTime() - CLDAccFrontSince() > 60) {
        CLDLog(@"patcher account: a sign-in link while SkyTok was already open, dropped");
        dispatch_async(dispatch_get_main_queue(), ^{
            UIViewController *top = CLDAccTop();
            if (top) [CLDSheet showActionsFrom:top title:CLDL(@"Ссылка входа не принята")
                                     subtitle:CLDL(@"Входить в SkyStore можно только из самого SkyStore на этом телефоне. Чужие ссылки на вход не открывай.")
                                      actions:@[CLDL(@"Понятно")] symbols:@[@"hand.raised"] destructive:-1 onPick:^(__unused NSInteger k) {}];
        });
        return YES;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIViewController *top = CLDAccTop();
        NSString *handle = CLDRegistry.shared.currentUsername;
        if (!top) return;
        if (!CLDRegistry.shared.currentUID.length || !handle.length) {
            [CLDSheet showActionsFrom:top title:CLDL(@"Сначала войди в TikTok") subtitle:CLDL(@"В SkyStore входят через аккаунт TikTok, открытый в SkyTok.")
                              actions:@[CLDL(@"Понятно")] symbols:@[@"person.crop.circle.badge.exclamationmark"] destructive:-1 onPick:^(__unused NSInteger i) {
                CLDOpenPatcher(code, YES);
            }];
            return;
        }
        [CLDSheet showActionsFrom:top title:[NSString stringWithFormat:CLDL(@"Войти в SkyStore как @%@?"), handle]
                         subtitle:CLDL(@"Нажимай «Войти», только если сам начал вход в SkyStore на этом телефоне. SkyStore получит твой @юзернейм, ник и аватарку; пароль и вход TikTok остаются в TikTok.")
                          actions:@[CLDL(@"Войти"), CLDL(@"Отмена")] symbols:@[@"checkmark.circle", @"xmark"] destructive:-1 onPick:^(NSInteger i) {
            if (i != 0) {
                CLDAccPost(@"/account/login/cancel", @{ @"code": code }, nil);
                CLDOpenPatcher(code, YES);
                return;
            }
            CLDAccProfile(^(NSDictionary *profile) {
                if (!profile) { CLDOpenPatcher(code, YES); return; }
                NSMutableDictionary *body = [profile mutableCopy];
                body[@"code"] = code;
                // 2.1.46 (owner via SkyStore: «бета по значку саппорта, только для подтверждённого аккаунта»): the token
                // that proved this account (the one every change of its badges carries); without it the patcher logs in,
                // but shows no beta
                NSString *proof = [profile[@"uid"] isKindOfClass:NSString.class] ? CLDVerifyToken(profile[@"uid"]) : nil;
                if (proof) body[@"verify"] = proof;
                CLDAccConfirm(code, body, nil);
            });
        }];
    });
    return YES;
}

#pragma mark - profile refresh

static void CLDAccRefresh(void) {
    NSString *acc = [CLDSettings.shared objectForKey:@"patcher.accountUID"];
    NSString *uid = CLDRegistry.shared.currentUID;
    if (![acc isKindOfClass:NSString.class] || !acc.length || ![acc isEqualToString:uid]) return;
    if (!CLDVerifyToken(uid)) return;   // 2.1.77 (server logs: 900 refusals a day): the server takes it only with the proof
    CLDAccProfile(^(NSDictionary *profile) {
        if (!profile) return;
        CLDAccPost(@"/account/refresh", profile, ^(NSInteger http, __unused NSDictionary *json) {
            if (http == 404) { [CLDSettings.shared setObject:nil forKey:@"patcher.accountUID"]; CLDLog(@"patcher account: no account on the server, refresh off"); }
        });
    });
}

#pragma mark - Telegram

static NSDictionary *gTG;
static CFAbsoluteTime gTGAt;
static BOOL gTGLoading;

static void CLDTGLoad(void) {
    if (gTGLoading || (gTG && CFAbsoluteTimeGetCurrent() - gTGAt < 60)) return;
    gTGLoading = YES;
    NSURLRequest *r = [NSURLRequest requestWithURL:[NSURL URLWithString:[kAccountBase stringByAppendingString:@"/tg.json"]]
                                       cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:15];
    [[NSURLSession.sharedSession dataTaskWithRequest:r completionHandler:^(NSData *d, NSURLResponse *resp, __unused NSError *e) {
        NSInteger code = [resp isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        id json = d && code == 200 ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            gTGLoading = NO;
            gTGAt = CFAbsoluteTimeGetCurrent();
            if ([json isKindOfClass:NSDictionary.class]) gTG = json;
            else if (!gTG) gTG = @{};
        });
    }] resume];
}

// The Telegram username an account shows on its profile, nil for none (the list is refreshed every 60 s).
NSString *CLDTelegramFor(NSString *uid) {
    CLDTGLoad();
    id u = uid ? gTG[uid] : nil;
    if (![u isKindOfClass:NSString.class]) return nil;
    NSString *name = [(NSString *)u stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"@ "]];
    NSCharacterSet *bad = [NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_"].invertedSet;
    return name.length >= 4 && name.length <= 40 && [name rangeOfCharacterFromSet:bad].location == NSNotFound ? name : nil;
}

void CLDTelegramOpen(NSString *username) {
    if (!username.length) return;
    NSURL *u = [NSURL URLWithString:[@"https://t.me/" stringByAppendingString:username]];
    if (u) [UIApplication.sharedApplication openURL:u options:@{} completionHandler:nil];
}

// «Кнопка Telegram в профиле»: shown (NO) or hidden (YES) for everyone, kept on the server.
void CLDTelegramSetHidden(BOOL hidden, void (^done)(BOOL ok, NSString *msg)) {
    NSString *uid = CLDRegistry.shared.currentUID;
    if (!uid.length) { if (done) done(NO, CLDL(@"Сначала войди в TikTok.")); return; }
    CLDAccPost(@"/account/tg/visibility", @{ @"uid": uid, @"hidden": @(hidden) }, ^(NSInteger http, NSDictionary *json) {
        if (http == 200 && [json[@"ok"] boolValue]) {
            [CLDSettings.shared setBool:hidden forKey:@"tg.hidden"];
            gTGAt = 0;   // the list again on the next look
            if (done) done(YES, nil);
        } else if (done) done(NO, http == 404 ? CLDL(@"Сначала войди в SkyStore через этот аккаунт и привяжи Telegram в @SkyTok_Robot.")
                                         : CLDL(@"Сервер не ответил. Проверь интернет и попробуй снова."));
    });
}

BOOL CLDModDisabled(void);
__attribute__((constructor)) static void CLDPatcherAccountInit(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (CLDModDisabled()) return;
        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(__unused NSNotification *n) {
            static BOOL once;
            CLDTGLoad();
            if (once) return;
            once = YES;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(10 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ CLDAccRefresh(); });
        }];
    });
}
