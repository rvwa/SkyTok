// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// «Верификация аккаунта» (2.1.40, owner). An account's id is public: every profile a phone loads carries it, so «I am
// <id>, let me change its badges» proves nothing, and anybody could change someone else's nick colour, badges and
// gradients. The badges server (server/badges-worker/verify.js) gives this phone a code nobody else has, together with a
// secret («holder») that never leaves the phone. The account writes the code in a comment under one of the author's
// videos; the server reads that video's public comments, sees the code written by this very account, and answers with a
// token. Only the account itself can comment as itself, so the phone that holds the code holds the account.
//
// The comment is noticed as it is posted (TikTok's comment sync service), checked at once and, once the account is
// verified, deleted by the mod (it is the account's own comment). Every change of the user's own entry (nick colour,
// gradient, badges, frame, custom badge) goes with the token (CLDSocial.m); without one the mod asks to verify first.
#import <UIKit/UIKit.h>
#import <Security/Security.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDSafeKV.h"
#import "CLDSettings.h"
#import "CLDLogger.h"
#import "CLDRegistry.h"
#import "CLDLoc.h"
#import "CLDSheet.h"
#import "CLDDownloadHUD.h"

NSString *CLDSocialServerBase(void);   // CLDSocial.m
NSString * const CLDVerifyChangedNotification = @"CLDVerifyChanged";

#pragma mark - the token (Keychain only: it never goes into a settings export)

static NSMutableDictionary<NSString *, NSString *> *gTokens;
static NSDictionary *CLDVQuery(NSString *uid) {
    return @{ (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
              (__bridge id)kSecAttrService: @"skytok.verify",
              (__bridge id)kSecAttrAccount: uid };
}
NSString *CLDVerifyToken(NSString *uid) {
    if (!uid.length) return nil;
    if (!gTokens) gTokens = [NSMutableDictionary dictionary];
    NSString *t = gTokens[uid];
    if (t) return t.length ? t : nil;
    NSMutableDictionary *q = [CLDVQuery(uid) mutableCopy];
    q[(__bridge id)kSecReturnData] = @YES;
    q[(__bridge id)kSecMatchLimit] = (__bridge id)kSecMatchLimitOne;
    CFTypeRef out = NULL;
    if (SecItemCopyMatching((__bridge CFDictionaryRef)q, &out) == errSecSuccess && out) {
        NSData *d = (__bridge_transfer NSData *)out;
        t = [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding];
    }
    gTokens[uid] = t.length == 64 ? t : @"";
    return t.length == 64 ? t : nil;
}
static void CLDVerifyStore(NSString *uid, NSString *token) {
    if (!uid.length) return;
    SecItemDelete((__bridge CFDictionaryRef)CLDVQuery(uid));
    if (token.length) {
        NSMutableDictionary *q = [CLDVQuery(uid) mutableCopy];
        q[(__bridge id)kSecValueData] = [token dataUsingEncoding:NSUTF8StringEncoding];
        q[(__bridge id)kSecAttrAccessible] = (__bridge id)kSecAttrAccessibleAfterFirstUnlock;
        SecItemAdd((__bridge CFDictionaryRef)q, NULL);
    }
    if (!gTokens) gTokens = [NSMutableDictionary dictionary];
    gTokens[uid] = token ?: @"";
}
void CLDVerifyForget(NSString *uid) {
    CLDVerifyStore(uid, nil);
    [NSNotificationCenter.defaultCenter postNotificationName:CLDVerifyChangedNotification object:nil];
}
BOOL CLDVerifyIsVerified(void) { return CLDVerifyToken([CLDRegistry.shared currentUID]) != nil; }

// Whether the badges server verifies accounts at all (GET /verify.json). Until it does, nothing is asked: the mod works
// as before with a server that has not been updated, and the server's own answer (428) still asks for it when it must.
static int gAvail = -1;
BOOL CLDVerifyAvailable(void) { return gAvail == 1; }
void CLDVerifyProbe(void (^done)(BOOL available)) {
    NSString *base = CLDSocialServerBase();
    if (!base) { if (done) done(NO); return; }
    NSURLRequest *req = [NSURLRequest requestWithURL:[NSURL URLWithString:[base stringByAppendingString:@"/verify.json"]]
                                         cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:10];
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *d, NSURLResponse *r, __unused NSError *e) {
        NSInteger code = [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 0;
        id j = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (code == 200 && [j isKindOfClass:NSDictionary.class] && [j[@"aweme"] isKindOfClass:NSString.class]) {
                gAvail = 1;
                [CLDSettings.shared setObject:j[@"aweme"] forKey:@"verify.aweme"];
                if ([j[@"author"] isKindOfClass:NSString.class]) [CLDSettings.shared setObject:j[@"author"] forKey:@"verify.author"];
            } else if (code) gAvail = 0;   // no answer at all: as it was
            if (done) done(gAvail == 1);
        });
    }] resume];
}

#pragma mark - the code this phone holds

// kept per account across launches: a code already in a comment stays the one this phone may spend
static NSString *CLDVKey(NSString *what, NSString *uid) { return [NSString stringWithFormat:@"verify.%@.%@", what, uid]; }
static NSString *CLDVGet(NSString *what, NSString *uid) {
    id v = uid ? [CLDSettings.shared objectForKey:CLDVKey(what, uid)] : nil;
    return [v isKindOfClass:NSString.class] ? v : nil;
}
static void CLDVSet(NSString *what, NSString *uid, NSString *v) { if (uid) [CLDSettings.shared setObject:v forKey:CLDVKey(what, uid)]; }
static NSString *CLDVLiveCode(NSString *uid) {
    NSString *c = CLDVGet(@"code", uid);
    return c.length && [CLDVGet(@"until", uid) doubleValue] > NSDate.date.timeIntervalSince1970 ? c : nil;
}

static void CLDVPost(NSString *path, NSDictionary *body, void (^done)(NSInteger status, NSDictionary *j)) {
    NSString *base = CLDSocialServerBase();
    if (!base) { done(0, nil); return; }
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:[base stringByAppendingString:path]]];
    req.HTTPMethod = @"POST";
    req.timeoutInterval = 60;   // a check reads TikTok first
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    req.HTTPBody = [NSJSONSerialization dataWithJSONObject:body ?: @{} options:0 error:nil];
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        NSInteger code = [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 0;
        id j = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        CLDLog(@"verify: POST %@ → %ld %@", path, (long)code, [j isKindOfClass:NSDictionary.class] ? (j[@"error"] ?: @"") : @"");
        dispatch_async(dispatch_get_main_queue(), ^{ done(code, [j isKindOfClass:NSDictionary.class] ? j : nil); });
    }] resume];
}

// A code for the logged-in account (the one this phone holds while it lives, a new one with `fresh`).
static void CLDVerifyAsk(BOOL fresh, void (^done)(NSString *code, NSString *err)) {
    NSString *uid = [CLDRegistry.shared currentUID];
    if (!uid.length) { done(nil, CLDL(@"Сначала войди в аккаунт TikTok.")); return; }
    NSString *live = fresh ? nil : CLDVLiveCode(uid);
    if (live && CLDVGet(@"holder", uid).length) { done(live, nil); return; }
    NSMutableDictionary *body = [NSMutableDictionary dictionary];
    NSString *holder = CLDVGet(@"holder", uid);
    if (holder.length) body[@"holder"] = holder;
    if (fresh) body[@"fresh"] = @YES;
    CLDVPost([@"/verify/" stringByAppendingString:uid], body, ^(NSInteger status, NSDictionary *j) {
        NSString *code = j[@"code"];
        if (status != 200 || ![code isKindOfClass:NSString.class] || ![j[@"holder"] isKindOfClass:NSString.class]) {
            done(nil, CLDL(@"Не получилось получить код, проверь интернет и попробуй ещё раз."));
            return;
        }
        CLDVSet(@"holder", uid, j[@"holder"]);
        CLDVSet(@"code", uid, code);
        CLDVSet(@"until", uid, [NSString stringWithFormat:@"%.0f", [j[@"until"] doubleValue]]);
        if ([j[@"aweme"] isKindOfClass:NSString.class]) [CLDSettings.shared setObject:j[@"aweme"] forKey:@"verify.aweme"];
        if ([j[@"author"] isKindOfClass:NSString.class]) [CLDSettings.shared setObject:j[@"author"] forKey:@"verify.author"];
        done(code, nil);
    });
}

#pragma mark - the comment: noticed, and deleted once it has done its job

static __weak id gCodeComment;          // the comment with the code, as TikTok inserted it (to take it out of the list too)
static NSString *gCodeCid, *gCodeAweme;

static void CLDVerifyDeleteComment(NSString *cid, NSString *aweme) {
    if (!cid.length || !aweme.length) return;
    Class svc = objc_getClass("TTKCommentNetworkService");
    SEL del = NSSelectorFromString(@"deleteCommentsWithCids:itemID:completion:");
    Method m = svc ? class_getClassMethod(svc, del) : NULL;
    if (!m || method_getNumberOfArguments(m) != 5) { CLDLog(@"verify: no way to delete the comment here"); return; }
    void (^after)(void) = ^{ CLDLog(@"verify: the comment with the code was deleted"); };
    @try { ((void (*)(id, SEL, id, id, id))objc_msgSend)(svc, del, @[cid], aweme, after); } @catch (__unused NSException *e) {}
    // and out of the list on screen, as TikTok does after its own delete
    id comment = gCodeComment;
    Class sync = objc_getClass("TTKCommentDataSyncService");
    SEL shared = NSSelectorFromString(@"sharedServiceForAwemeId:"), note = NSSelectorFromString(@"notifyDeleteComment:error:");
    if (comment && [CLDSafeKV(comment, @"commentID") isEqual:cid] && [sync respondsToSelector:shared]) {
        @try {
            id s = ((id (*)(id, SEL, id))objc_msgSend)(sync, shared, aweme);
            if ([s respondsToSelector:note]) ((void (*)(id, SEL, id, id))objc_msgSend)(s, note, comment, nil);
        } @catch (__unused NSException *e) {}
    }
}

// Ask the server to look. done: 1 verified, 0 not there (yet), -1 failed (message for the person).
static BOOL gChecking;
static void CLDVerifyCheck(void (^done)(NSInteger result, NSString *msg)) {
    NSString *uid = [CLDRegistry.shared currentUID], *holder = CLDVGet(@"holder", uid);
    if (!uid.length || !holder.length) { done(-1, CLDL(@"Сначала возьми код.")); return; }
    if (gChecking) { done(-1, nil); return; }
    gChecking = YES;
    NSMutableDictionary *body = [NSMutableDictionary dictionaryWithObject:holder forKey:@"holder"];
    if (gCodeAweme.length) body[@"aweme"] = gCodeAweme;
    CLDVPost([NSString stringWithFormat:@"/verify/%@/check", uid], body, ^(NSInteger status, NSDictionary *j) {
        gChecking = NO;
        NSString *token = j[@"token"];
        if (status == 200 && [token isKindOfClass:NSString.class] && token.length == 64) {
            CLDVerifyStore(uid, token);
            CLDVSet(@"code", uid, nil);
            CLDVSet(@"until", uid, nil);
            NSString *cid = [j[@"cid"] isKindOfClass:NSString.class] ? j[@"cid"] : gCodeCid;
            NSString *aweme = [j[@"aweme"] isKindOfClass:NSString.class] ? j[@"aweme"] : gCodeAweme;
            CLDVerifyDeleteComment(cid, aweme);
            gCodeCid = gCodeAweme = nil;
            CLDLog(@"verify: account verified");
            [NSNotificationCenter.defaultCenter postNotificationName:CLDVerifyChangedNotification object:nil];
            done(1, nil);
            return;
        }
        NSString *err = j[@"error"];
        if (status == 404) { done(0, nil); return; }
        if (status == 410) { CLDVSet(@"code", uid, nil); done(-1, CLDL(@"Код устарел, возьми новый.")); return; }
        if (status == 429 && [err isEqual:@"too often"]) { done(0, nil); return; }
        if (status == 429) { done(-1, CLDL(@"Слишком много проверок этого кода, возьми новый.")); return; }
        if (status == 503) { done(-1, CLDL(@"Сервер сейчас занят, попробуй через минуту.")); return; }
        done(-1, CLDL(@"TikTok не ответил серверу, попробуй ещё раз."));
    });
}

// Posted: looked for a few times while the comment reaches TikTok's public list.
static void CLDVerifyAutoCheck(int attempt) {
    static const double waits[] = { 2, 4, 6, 10, 15 };
    if (attempt >= (int)(sizeof waits / sizeof waits[0]) || CLDVerifyIsVerified()) return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(waits[attempt] * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (CLDVerifyIsVerified()) return;
        CLDVerifyCheck(^(NSInteger result, NSString *msg) {
            if (result == 1) {
                [[CLDDownloadHUD showInKeyWindow] finishWithTitle:CLDL(@"Аккаунт подтверждён") subtitle:CLDL(@"комментарий с кодом удалён")];
                return;
            }
            if (result == 0 || !msg) { CLDVerifyAutoCheck(attempt + 1); return; }
            [[CLDDownloadHUD showInKeyWindow] failWithTitle:msg];
        });
    });
}

%hook TTKCommentDataSyncService
- (void)notifyInsertComment:(id)comment toReplaceFakeComment:(id)fake error:(id)error trigger:(NSInteger)trigger {
    %orig;
    @try {
        if (error || !comment) return;
        NSString *uid = [CLDRegistry.shared currentUID], *code = CLDVLiveCode(uid);
        if (!code || CLDVerifyToken(uid)) return;
        id text = CLDSafeKV(comment, @"content");
        if (![text isKindOfClass:NSString.class] || [(NSString *)text rangeOfString:code options:NSCaseInsensitiveSearch].location == NSNotFound) return;
        id cid = CLDSafeKV(comment, @"commentID"), aweme = CLDSafeKV(comment, @"awemeID") ?: CLDSafeKV(self, @"awemeId");
        gCodeComment = comment;
        gCodeCid = [cid isKindOfClass:NSString.class] ? cid : nil;
        gCodeAweme = [aweme isKindOfClass:NSString.class] ? aweme : nil;
        CLDLog(@"verify: the code was posted (comment %@ under %@), checking", gCodeCid ?: @"?", gCodeAweme ?: @"?");
        CLDVerifyAutoCheck(0);
    } @catch (__unused NSException *e) {}
}
%end

#pragma mark - the sheet

static void CLDVerifyOpenVideo(void) {
    NSString *aweme = [CLDSettings.shared objectForKey:@"verify.aweme"];
    if (![aweme isKindOfClass:NSString.class] || !aweme.length) aweme = @"7712247526111317270";
    NSURL *url = [NSURL URLWithString:[@"snssdk1233://aweme/detail/" stringByAppendingString:aweme]];
    UIViewController *root = nil;
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
        if (![sc isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)sc).windows) if (w.isKeyWindow) root = w.rootViewController;
    }
    // the mod's menu goes first, so the video opens in TikTok itself and not under it
    void (^open)(void) = ^{ [UIApplication.sharedApplication openURL:url options:@{} completionHandler:nil]; };
    if (root.presentedViewController) [root dismissViewControllerAnimated:YES completion:open]; else open();
}

void CLDVerifyPresent(UIViewController *from, void (^done)(BOOL verified));
static void CLDVerifyShowCode(UIViewController *from, NSString *code, void (^done)(BOOL verified)) {
    NSString *author = [CLDSettings.shared objectForKey:@"verify.author"];
    if (![author isKindOfClass:NSString.class] || !author.length) author = @"nebeesny";
    NSString *sub = [NSString stringWithFormat:CLDL(@"Чтобы менять цвет ника, бейджи и градиенты, серверу нужно убедиться, что аккаунт твой: ID аккаунта видят все, а комментарий от твоего имени можешь написать только ты.\n\nНапиши под видео @%@ комментарий с этим кодом:\n\n%@\n\nМод сам заметит его, проверит и удалит. Код действует 30 минут."), author, code];
    __weak UIViewController *wf = from;
    [CLDSheet showActionsFrom:from title:CLDL(@"Подтверди аккаунт") subtitle:sub
                      actions:@[CLDL(@"Скопировать код и открыть видео"), CLDL(@"Проверить"), CLDL(@"Новый код"), CLDL(@"Закрыть")]
                      symbols:@[@"doc.on.doc", @"checkmark.seal", @"arrow.clockwise", @"xmark"] destructive:-1 onPick:^(NSInteger i) {
        UIViewController *f = wf;
        if (i == 0) {
            UIPasteboard.generalPasteboard.string = code;
            CLDVerifyOpenVideo();
            if (done) done(NO);
            return;
        }
        if (i == 1) {
            CLDVerifyCheck(^(NSInteger result, NSString *msg) {
                if (result == 1) {
                    [CLDSheet showActionsFrom:f title:CLDL(@"Аккаунт подтверждён") subtitle:CLDL(@"Теперь можно менять цвет ника, бейджи и градиенты. Комментарий с кодом удалён.")
                                      actions:@[CLDL(@"Понятно")] symbols:@[@"checkmark.seal.fill"] destructive:-1 onPick:^(__unused NSInteger k) { if (done) done(YES); }];
                    return;
                }
                NSString *why = result == 0 ? CLDL(@"Комментария с кодом пока нет. Если ты только что его написал, подожди несколько секунд и проверь снова. Комментарий должен быть открытым, от этого аккаунта.") : msg;
                [CLDSheet showActionsFrom:f title:result == 0 ? CLDL(@"Пока не видно") : CLDL(@"Не получилось") subtitle:why
                                  actions:@[CLDL(@"Назад к коду"), CLDL(@"Закрыть")] symbols:@[@"arrow.uturn.backward", @"xmark"] destructive:-1 onPick:^(NSInteger k) {
                    if (k == 0) CLDVerifyPresent(f, done); else if (done) done(NO);
                }];
            });
            return;
        }
        if (i == 2) {
            CLDVerifyAsk(YES, ^(NSString *c, NSString *err) {
                if (c) CLDVerifyShowCode(f, c, done);
                else [CLDSheet showActionsFrom:f title:CLDL(@"Не получилось") subtitle:err actions:@[CLDL(@"Ок")] symbols:@[@"exclamationmark.triangle"] destructive:-1 onPick:^(__unused NSInteger k) { if (done) done(NO); }];
            });
            return;
        }
        if (done) done(NO);
    }];
}

void CLDVerifyPresent(UIViewController *from, void (^done)(BOOL verified)) {
    if (CLDVerifyIsVerified()) { if (done) done(YES); return; }
    CLDVerifyAsk(NO, ^(NSString *code, NSString *err) {
        if (!code) {
            [CLDSheet showActionsFrom:from title:CLDL(@"Не получилось") subtitle:err actions:@[CLDL(@"Ок")] symbols:@[@"exclamationmark.triangle"]
                          destructive:-1 onPick:^(__unused NSInteger k) { if (done) done(NO); }];
            return;
        }
        CLDVerifyShowCode(from, code, done);
    });
}

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    if (objc_getClass("TTKCommentDataSyncService")) %init;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ CLDVerifyProbe(nil); });
}
