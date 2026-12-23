// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// «Верификация аккаунта» (2.1.40, owner). An account's id is public: every profile a phone loads carries it, so «I am
// <id>, let me change its badges» proves nothing. The badges server (server/badges-worker/verify.js) gives this phone a
// code nobody else has, together with a secret («holder») that never leaves the phone. The account writes the code in a
// comment under one of the author's videos; the server reads that video's public comments, sees the code written by this
// very account and answers with a token. Only the account itself can comment as itself.
//
// 2.1.45 (owner: «сделай, что сообщение для верификации само отправляется модом от твоего аккаунта и после быстрой
// верификации само удаляется; окно верификации красивее, с процессом в реальном времени; защиту от бана»):
//   • on «Подтвердить» the mod posts the comment itself, through TikTok's own comment service (the same request the app's
//     comment field sends), under one of the author's videos picked at random;
//   • the window shows each step as it happens: the code, the comment, the server finding it, the comment deleted;
//   • against TikTok's spam filters: only on the person's own tap, one wording of several, a random video of the list, at
//     most one comment a minute and five a day, the comment deleted as soon as the server has seen it.
// A code written by hand (the «Вручную» way) is noticed as it is posted and checked the same way.
#import "../../UI/Components/CLDGlyph.h"
#import <UIKit/UIKit.h>
#import <Security/Security.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <malloc/malloc.h>
#import "CLDSafeKV.h"
#import "CLDSettings.h"
#import "CLDLogger.h"
#import "CLDRegistry.h"
#import "CLDLoc.h"
#import "CLDTheme.h"
#import "CLDDownloadHUD.h"

NSString *CLDSocialServerBase(void);   // CLDSocial.m
NSString * const CLDVerifyChangedNotification = @"CLDVerifyChanged";

// the author's videos a code may go under (the owner's list, 27.11); the server knows them too and takes any other of his
static NSArray<NSString *> *CLDVerifyVideos(void) {
    id v = [CLDSettings.shared objectForKey:@"verify.videos"];
    if ([v isKindOfClass:NSArray.class] && [(NSArray *)v count]) return v;
    return @[@"7711112281345543446", @"7710678832746974486", @"7709641738192751894",
             @"7708852990991453462", @"7708323326476782870", @"7707294608442526998", @"7706118036377341206",
             @"7704749705783168278", @"7704718717166325014", @"7704361408892472598", @"7703566683591462166"];
}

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

BOOL CLDResponseSigned(NSData *body, NSURLResponse *resp);   // CLDResponseSig.m (2.1.71)
// 2.1.78: a video of the list for the code, not the one used last time
static NSString *CLDVerifyPickVideo(void) {
    NSMutableArray<NSString *> *all = [NSMutableArray array];
    for (id v in CLDVerifyVideos()) if ([v isKindOfClass:NSString.class] && [v length]) [all addObject:v];
    NSString *named = [CLDSettings.shared objectForKey:@"verify.aweme"];
    if ([named isKindOfClass:NSString.class] && named.length && ![all containsObject:named]) [all addObject:named];
    NSString *last = [CLDSettings.shared objectForKey:@"verify.lastAweme"];
    if (all.count > 1 && [last isKindOfClass:NSString.class]) [all removeObject:last];
    NSString *pick = all.count ? all[arc4random_uniform((uint32_t)all.count)] : named;
    if (pick) [CLDSettings.shared setQuietObject:pick forKey:@"verify.lastAweme"];
    return pick;
}

// Whether the badges server verifies accounts at all (GET /verify.json).
static int gAvail = -1;
BOOL CLDVerifyAvailable(void) { return gAvail == 1; }
// 2.1.70 (security audit): a video id from the server is only ever a TikTok id (digits), so it cannot steer the app's link
// (snssdk1233://aweme/detail/<id>) or the comment anywhere else.
static BOOL CLDVAwemeOK(id v) {
    return [v isKindOfClass:NSString.class] && [(NSString *)v length] >= 15 && [(NSString *)v length] <= 22 &&
           [(NSString *)v rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location == NSNotFound;
}
static void CLDVerifyTakeConfig(NSDictionary *j) {
    if (CLDVAwemeOK(j[@"aweme"])) [CLDSettings.shared setQuietObject:j[@"aweme"] forKey:@"verify.aweme"];
    if ([j[@"author"] isKindOfClass:NSString.class]) [CLDSettings.shared setQuietObject:j[@"author"] forKey:@"verify.author"];
    NSArray *vids = j[@"videos"];
    if ([vids isKindOfClass:NSArray.class] && vids.count) {
        NSMutableArray *ok = [NSMutableArray array];
        for (id v in vids) if (CLDVAwemeOK(v)) [ok addObject:v];
        if (ok.count) [CLDSettings.shared setQuietObject:ok forKey:@"verify.videos"];
    }
}
void CLDVerifyProbe(void (^done)(BOOL available)) {
    NSString *base = CLDSocialServerBase();
    if (!base) { if (done) done(NO); return; }
    NSURLRequest *req = [NSURLRequest requestWithURL:[NSURL URLWithString:[base stringByAppendingString:@"/verify.json"]]
                                         cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:10];
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *d, NSURLResponse *r, __unused NSError *e) {
        NSInteger code = [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 0;
        id j = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        BOOL signedOK = CLDResponseSigned(d, r);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (code == 200 && [j isKindOfClass:NSDictionary.class] && [j[@"aweme"] isKindOfClass:NSString.class]) {
                gAvail = 1;
                if (signedOK) CLDVerifyTakeConfig(j);   // 2.1.71: which videos to comment under — only from the signed setup
            } else if (code) gAvail = 0;
            if (done) done(gAvail == 1);
        });
    }] resume];
}

#pragma mark - the code this phone holds

static NSString *CLDVKey(NSString *what, NSString *uid) { return [NSString stringWithFormat:@"verify.%@.%@", what, uid]; }
static NSString *CLDVGet(NSString *what, NSString *uid) {
    id v = uid ? [CLDSettings.shared objectForKey:CLDVKey(what, uid)] : nil;
    return [v isKindOfClass:NSString.class] ? v : nil;
}
static void CLDVSet(NSString *what, NSString *uid, NSString *v) { if (uid) [CLDSettings.shared setObject:v forKey:CLDVKey(what, uid)]; }
static NSString *CLDVLiveCode(NSString *uid) {
    NSString *c = CLDVGet(@"code", uid);
    return c.length && [CLDVGet(@"until", uid) doubleValue] > NSDate.date.timeIntervalSince1970 + 60 ? c : nil;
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
        if (status == 429) {   // 2.1.70: five phones are checking this account at once (server contract 05.12)
            done(nil, CLDL(@"Этот аккаунт сейчас подтверждают с нескольких телефонов. Подожди пару минут и попробуй снова."));
            return;
        }
        // 2.1.70 (security audit, «враждебный хост»): the code goes into a comment posted from this account, so it may only be
        // a short code — letters, digits and a dash — never text of the server's choosing.
        BOOL codeOK = [code isKindOfClass:NSString.class] && code.length >= 4 && code.length <= 16 &&
                      [code rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-"].invertedSet].location == NSNotFound;
        if (status != 200 || !codeOK || ![j[@"holder"] isKindOfClass:NSString.class]) {
            done(nil, CLDL(@"Не получилось получить код, проверь интернет и попробуй ещё раз."));
            return;
        }
        CLDVSet(@"holder", uid, j[@"holder"]);
        CLDVSet(@"code", uid, code);
        CLDVSet(@"until", uid, [NSString stringWithFormat:@"%.0f", [j[@"until"] doubleValue]]);
        // 2.1.71: this answer is not signed, so it does not choose the videos (only /verify.json, signed, does)
        done(code, nil);
    });
}

#pragma mark - the comment

static NSString *gCodeCid, *gCodeAweme;   // the comment with the code, once it is known

// A pointer TikTok handed a block: an object only if it is one (a tagged pointer, or a live block of the heap).
static id CLDObjectOrNil(void *p) {
    if (!p || (uintptr_t)p < 0x100000) return nil;
    if ((intptr_t)p >= 0 && malloc_zone_from_ptr(p) == NULL) return nil;
    id o = (__bridge id)p;
    return [o isKindOfClass:NSObject.class] ? o : nil;
}
static NSString *CLDCommentIDIn(id o) {
    Class cm = objc_getClass("AWECommentModel");
    if (cm && [o isKindOfClass:cm]) { id c = CLDSafeKV(o, @"commentID"); return [c isKindOfClass:NSString.class] ? c : nil; }
    for (NSString *k in @[@"comment", @"commentModel", @"data"]) {
        id in = CLDSafeKV(o, k);
        if (cm && [in isKindOfClass:cm]) { id c = CLDSafeKV(in, @"commentID"); return [c isKindOfClass:NSString.class] ? c : nil; }
    }
    return nil;
}

// against TikTok's spam filters: a few wordings, at most one a minute and five a day, only on the person's own tap
static NSString *CLDVerifyWording(NSString *code) {
    NSArray *forms = @[@"Подтверждаю аккаунт в SkyTok: %@", @"SkyTok, это я: %@", @"Мой код для SkyTok: %@",
                       @"Верификация SkyTok %@", @"Код SkyTok %@", @"%@ для SkyTok"];
    return [NSString stringWithFormat:forms[arc4random_uniform((uint32_t)forms.count)], code];
}
static NSString *CLDVerifyPostAllowed(void) {
    NSTimeInterval now = NSDate.date.timeIntervalSince1970;
    NSArray *was = [CLDSettings.shared objectForKey:@"verify.posts"];
    NSMutableArray *recent = [NSMutableArray array];
    for (id t in [was isKindOfClass:NSArray.class] ? was : @[]) if ([t respondsToSelector:@selector(doubleValue)] && now - [t doubleValue] < 86400) [recent addObject:t];
    // 2.1.62 (owner: «убери ограничение на одно сообщение в день»): no daily cap; only two posts are kept 10 s apart
    if (recent.count && now - [recent.lastObject doubleValue] < 10) return CLDL(@"Комментарий с кодом только что отправлен. Подожди пару секунд.");
    return nil;
}
static void CLDVerifyNotePost(void) {
    NSTimeInterval now = NSDate.date.timeIntervalSince1970;
    NSArray *was = [CLDSettings.shared objectForKey:@"verify.posts"];
    NSMutableArray *recent = [NSMutableArray array];
    for (id t in [was isKindOfClass:NSArray.class] ? was : @[]) if ([t respondsToSelector:@selector(doubleValue)] && now - [t doubleValue] < 86400) [recent addObject:t];
    [recent addObject:@(now)];
    [CLDSettings.shared setQuietObject:recent forKey:@"verify.posts"];
}

// Posts `text` under `aweme` from the logged-in account with TikTok's own comment service. done: the comment's id when
// TikTok's answer carries it (nil otherwise, the server finds it anyway), or an error for the person.
static void CLDVerifyPostComment(NSString *aweme, NSString *text, void (^done)(BOOL sent, NSString *cid, NSString *err)) {
    Class M = objc_getClass("AWESendCommentRequestModel"), S = objc_getClass("TTKCommentNetworkService");
    SEL post = NSSelectorFromString(@"commentItemWithModel:completion:");
    Method m = S ? class_getClassMethod(S, post) : NULL;
    if (!M || !m || method_getNumberOfArguments(m) != 4 || ![M instancesRespondToSelector:@selector(setContent:)]
        || ![M instancesRespondToSelector:NSSelectorFromString(@"setAwemeID:")]) {
        done(NO, nil, CLDL(@"В этой версии TikTok мод не умеет отправлять комментарии сам. Напиши код вручную."));
        return;
    }
    id req = [M new];
    @try {
        ((void (*)(id, SEL, id))objc_msgSend)(req, NSSelectorFromString(@"setAwemeID:"), aweme);
        ((void (*)(id, SEL, id))objc_msgSend)(req, @selector(setContent:), text);
    } @catch (__unused NSException *e) { done(NO, nil, CLDL(@"TikTok не принял комментарий.")); return; }
    __block BOOL answered = NO;
    void (^back)(void *, void *) = ^(void *a, void *b) {
        id oa = CLDObjectOrNil(a), ob = CLDObjectOrNil(b);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (answered) return;
            answered = YES;
            NSError *err = [oa isKindOfClass:NSError.class] ? oa : [ob isKindOfClass:NSError.class] ? ob : nil;
            NSString *cid = CLDCommentIDIn(oa) ?: CLDCommentIDIn(ob);
            CLDLog(@"verify: comment posted under %@ (%@%@)", aweme, cid ? @"id " : @"no id", err ? [@", error " stringByAppendingString:err.localizedDescription ?: @""] : cid ?: @"");
            if (err && !cid) { done(NO, nil, CLDL(@"TikTok не дал отправить комментарий. Попробуй позже или напиши код вручную.")); return; }
            done(YES, cid, nil);
        });
    };
    CLDVerifyNotePost();
    @try { ((void (*)(id, SEL, id, id))objc_msgSend)(S, post, req, back); }
    @catch (__unused NSException *e) { answered = YES; done(NO, nil, CLDL(@"TikTok не принял комментарий.")); return; }
    // no answer at all in 15 s: the server is asked anyway
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (answered) return;
        answered = YES;
        done(YES, nil, nil);
    });
}

// 2.1.48 (owner: «сообщение для верификации само не удаляется»): -deleteCommentsWithCids:itemID: is the creator's removal of
// comments under their OWN video; the code is under someone else's video, so the server left it. A comment of one's own is
// taken back the way its long-press «Удалить» does it (+deleteCommentItemWithID:shouldUnfavorite:referString:
// requestPosition:completion:), every argument passed by the type TikTok declares; the creator's call stays as a backup.
static void CLDVerifyDeleteOne(NSString *cid, NSString *aweme) {
    Class svc = objc_getClass("TTKCommentNetworkService");
    SEL one = NSSelectorFromString(@"deleteCommentItemWithID:shouldUnfavorite:referString:requestPosition:completion:");
    Method m = svc ? class_getClassMethod(svc, one) : NULL;
    if (m && method_getNumberOfArguments(m) == 7) {
        @try {
            NSMethodSignature *sig = [NSMethodSignature signatureWithObjCTypes:method_getTypeEncoding(m)];
            NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
            inv.target = svc;
            inv.selector = one;
            void (^answered)(void *, void *) = ^(void *a, __unused void *b) {
                CLDLog(@"verify: TikTok answered the removal of the code's comment (%ld)", (long)((intptr_t)a & 0xff));
            };
            id idArg = cid, refer = @"comment_panel", block = answered;
            long long zero = 0;
            BOOL ok = YES;
            for (NSUInteger i = 2; i < 7 && ok; i++) {
                const char *t = [sig getArgumentTypeAtIndex:i];
                if (t[0] == '@') {
                    id v = i == 2 ? idArg : i == 4 ? refer : i == 6 ? block : nil;
                    [inv setArgument:&v atIndex:(NSInteger)i];
                } else if (strchr("cCiIsSlLqQB", t[0])) [inv setArgument:&zero atIndex:(NSInteger)i];
                else ok = NO;
            }
            if (ok) {
                [inv retainArguments];
                [inv invoke];
                CLDLog(@"verify: asked TikTok to remove the code's comment %@", cid);
            } else CLDLog(@"verify: the removal call has another shape here");
        } @catch (NSException *e) { CLDLog(@"verify: removal call failed %@", e.reason); }
    }
    SEL del = NSSelectorFromString(@"deleteCommentsWithCids:itemID:completion:");
    Method bm = svc && aweme.length ? class_getClassMethod(svc, del) : NULL;
    if (bm && method_getNumberOfArguments(bm) == 5) {
        void (^after)(void) = ^{};
        @try { ((void (*)(id, SEL, id, id, id))objc_msgSend)(svc, del, @[cid], aweme, after); } @catch (__unused NSException *e) {}
    }
}
// 22.12 (owner: «проверь, работает ли удаление, как в эталоне»; 212 comments with codes were still under the author's videos,
// 142 of them from 18–22.12): the comment was taken back only after a verification that went through, so every attempt that
// ended otherwise (the checks ran out, the window was closed while it waited, «Повторить» posted a second one, a code
// written by hand that was never seen) left its code under the video. Every comment with a live code this phone posts or
// sees posted is now on a list kept on disk, and the whole list is taken back when the attempt ends, whatever the end:
// verified, given up, or the app killed half way (looked at again on the next launch).
static NSString * const kPostedKey = @"verify.posted";
static BOOL CLDVerifyDigits(NSString *s) {
    return [s isKindOfClass:NSString.class] && s.length >= 5
        && [s rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location == NSNotFound;
}
static NSArray<NSDictionary *> *CLDVerifyPosted(void) {
    id v = [CLDSettings.shared objectForKey:kPostedKey];
    return [v isKindOfClass:NSArray.class] ? v : @[];
}
// TikTok first hands over a placeholder id (12380.578924) and the real one after: only a real id is kept
static void CLDVerifyRemember(NSString *cid, NSString *aweme) {
    NSString *uid = [CLDRegistry.shared currentUID];
    if (!CLDVerifyDigits(cid) || !uid.length) return;
    NSMutableArray *all = [CLDVerifyPosted() mutableCopy];
    for (NSDictionary *p in all) if ([p[@"cid"] isEqual:cid]) return;
    [all addObject:@{ @"cid": cid, @"aweme": CLDVerifyDigits(aweme) ? aweme : @"", @"uid": uid }];
    [CLDSettings.shared setQuietObject:all forKey:kPostedKey];
}
// Only the account that wrote a comment can take it back: entries of another account wait until it is the current one.
static void CLDVerifyTakeBackAll(NSString *why) {
    NSString *uid = [CLDRegistry.shared currentUID];
    NSMutableArray *left = [NSMutableArray array];
    NSUInteger gone = 0;
    for (NSDictionary *p in CLDVerifyPosted()) {
        if (![p isKindOfClass:NSDictionary.class] || !CLDVerifyDigits(p[@"cid"])) continue;
        if (![p[@"uid"] isEqual:uid]) { [left addObject:p]; continue; }
        CLDVerifyDeleteOne(p[@"cid"], [p[@"aweme"] length] ? p[@"aweme"] : nil);
        gone++;
    }
    [CLDSettings.shared setQuietObject:left forKey:kPostedKey];
    if (gone) CLDLog(@"verify: %lu comment(s) with the code taken back (%@)", (unsigned long)gone, why);
}

// Ask the server to look. done: 1 verified, 0 not there (yet), -1 failed (message for the person).
static BOOL gChecking;
static void CLDVerifyCheck(void (^done)(NSInteger result, NSString *msg)) {
    NSString *uid = [CLDRegistry.shared currentUID], *holder = CLDVGet(@"holder", uid);
    if (!uid.length || !holder.length) { done(-1, CLDL(@"Сначала возьми код.")); return; }
    if (gChecking) { done(0, nil); return; }
    gChecking = YES;
    NSMutableDictionary *body = [NSMutableDictionary dictionaryWithObject:holder forKey:@"holder"];
    if (gCodeAweme.length) body[@"aweme"] = gCodeAweme;
    // 2.1.79 (owner: «твой комментарий должен искать сам скайток… всё мгновенно верифицируется»): the comment's own id, so the
    // server reads that one comment at once instead of waiting for its scan of the video
    if (gCodeCid.length) body[@"cid"] = gCodeCid;
    CLDVPost([NSString stringWithFormat:@"/verify/%@/check", uid], body, ^(NSInteger status, NSDictionary *j) {
        gChecking = NO;
        NSString *token = j[@"token"];
        if (status == 200 && [token isKindOfClass:NSString.class] && token.length == 64) {
            CLDVerifyStore(uid, token);
            CLDVSet(@"code", uid, nil);
            CLDVSet(@"until", uid, nil);
            NSString *cid = [j[@"cid"] isKindOfClass:NSString.class] ? j[@"cid"] : gCodeCid;
            NSString *aweme = [j[@"aweme"] isKindOfClass:NSString.class] ? j[@"aweme"] : gCodeAweme;
            CLDVerifyRemember(cid, aweme);
            CLDVerifyTakeBackAll(@"verified");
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
        if (status == 503) { done(0, nil); return; }   // the server reads TikTok for everyone: a moment later
        done(-1, CLDL(@"TikTok не ответил серверу, попробуй ещё раз."));
    });
}

static void CLDVerifyAutoCheck(int attempt);   // below: checks that go on without the window

#pragma mark - the window: each step as it happens

typedef NS_ENUM(NSInteger, CLDStepState) { CLDStepWaiting, CLDStepRunning, CLDStepDone, CLDStepFailed };

@interface CLDVerifyStep : UIView
@property (nonatomic, strong) UILabel *title, *detail;
@property (nonatomic, strong) UIImageView *mark;
@property (nonatomic, strong) UIActivityIndicatorView *spin;
@property (nonatomic) CLDStepState state;
@end
@implementation CLDVerifyStep
- (instancetype)initWithTitle:(NSString *)title {
    if ((self = [super initWithFrame:CGRectZero])) {
        CLDTheme *t = CLDTheme.shared;
        _mark = [UIImageView new];
        _mark.contentMode = UIViewContentModeScaleAspectFit;
        _spin = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
        _spin.color = t.accentBright;
        _spin.hidesWhenStopped = YES;
        _title = [UILabel new];
        _title.text = title;
        _title.font = [t bodyFontOfSize:16 weight:UIFontWeightSemibold];
        _title.textColor = t.textPrimary;
        _detail = [UILabel new];
        _detail.font = [t bodyFontOfSize:13 weight:UIFontWeightRegular];
        _detail.textColor = t.textMuted;
        _detail.numberOfLines = 2;
        for (UIView *v in @[_mark, _spin, _title, _detail]) [self addSubview:v];
        self.state = CLDStepWaiting;
    }
    return self;
}
- (void)setState:(CLDStepState)state {
    _state = state;
    CLDTheme *t = CLDTheme.shared;
    NSString *sym = state == CLDStepDone ? @"checkmark.circle.fill" : state == CLDStepFailed ? @"xmark.circle.fill" : @"circle";
    _mark.image = [UIImage cld_symbol:sym size:20 weight:UIImageSymbolWeightSemibold];
    _mark.tintColor = state == CLDStepDone ? t.accentBright : state == CLDStepFailed ? UIColor.systemRedColor : [t.textMuted colorWithAlphaComponent:0.5];
    _mark.hidden = state == CLDStepRunning;
    if (state == CLDStepRunning) [_spin startAnimating]; else [_spin stopAnimating];
    _title.alpha = state == CLDStepWaiting ? 0.5 : 1;
    if (state == CLDStepDone) {   // a small swell, as a step lands
        _mark.transform = CGAffineTransformMakeScale(0.6, 0.6);
        [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.55 initialSpringVelocity:0.8 options:0
                         animations:^{ self->_mark.transform = CGAffineTransformIdentity; } completion:nil];
    }
}
- (CGSize)sizeThatFits:(CGSize)size {
    CGFloat w = size.width - 40;
    CGFloat dh = _detail.text.length ? [_detail sizeThatFits:CGSizeMake(w, 60)].height : 0;
    return CGSizeMake(size.width, MAX(44, 22 + dh + 12));
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width;
    _mark.frame = CGRectMake(0, 6, 24, 24);
    _spin.center = _mark.center;
    _title.frame = CGRectMake(36, 4, W - 36, 22);
    CGFloat dh = _detail.text.length ? [_detail sizeThatFits:CGSizeMake(W - 36, 60)].height : 0;
    _detail.frame = CGRectMake(36, 26, W - 36, dh);
}
@end

@interface CLDVerifyWindow : UIView
@property (nonatomic, copy) void (^done)(BOOL verified);
+ (instancetype)shown;
- (void)present;
@end
@implementation CLDVerifyWindow {
    UIView *_dim, *_card, *_grip, *_bar;
    UILabel *_titleL, *_subL, *_codeL;
    CLDVerifyStep *_sCode, *_sPost, *_sSeen, *_sGone;
    UIButton *_primary, *_manual, *_tg, *_close;
    BOOL _running, _verified;
    NSInteger _gen;   // 2.1.68: a «Проверить сейчас» starts a new round of checks; the old one stops
    int _tries;
}
static __weak CLDVerifyWindow *gShown;
+ (instancetype)shown { return gShown; }
static UIButton *CLDVButton(NSString *title, BOOL filled) {
    CLDTheme *t = CLDTheme.shared;
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:title forState:UIControlStateNormal];
    b.titleLabel.font = [t bodyFontOfSize:16 weight:UIFontWeightSemibold];
    b.layer.cornerRadius = 20;
    b.layer.cornerCurve = kCACornerCurveContinuous;
    if (filled) {
        b.backgroundColor = t.accentBright;
        [b setTitleColor:t.controlOnFg ?: UIColor.whiteColor forState:UIControlStateNormal];
    } else [b setTitleColor:t.accentBright forState:UIControlStateNormal];
    return b;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        CLDTheme *t = CLDTheme.shared;
        BOOL dark = CLDThemeTextIsLight();
        _dim = [UIView new];
        _dim.backgroundColor = [UIColor colorWithWhite:0 alpha:0.45];
        [_dim addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dismiss)]];
        [self addSubview:_dim];
        _card = [UIView new];
        _card.backgroundColor = dark ? [UIColor colorWithRed:0.17 green:0.16 blue:0.19 alpha:1] : [UIColor colorWithRed:0.97 green:0.96 blue:0.98 alpha:1];
        _card.layer.cornerRadius = 28;
        _card.layer.cornerCurve = kCACornerCurveContinuous;
        _card.clipsToBounds = YES;
        [self addSubview:_card];
        _grip = [UIView new];
        _grip.backgroundColor = [t.textMuted colorWithAlphaComponent:0.4];
        _grip.layer.cornerRadius = 2;
        _bar = [UIView new];   // the progress along the top of the card
        _bar.backgroundColor = t.accentBright;
        _titleL = [UILabel new];
        _titleL.font = [t displayFontOfSize:24 weight:UIFontWeightRegular];
        _titleL.textColor = t.textPrimary;
        _titleL.text = CLDL(@"Подтверждение аккаунта");
        _subL = [UILabel new];
        _subL.font = [t bodyFontOfSize:14 weight:UIFontWeightRegular];
        _subL.textColor = t.textMuted;
        _subL.numberOfLines = 0;
        _subL.text = CLDL(@"ID аккаунта видят все, а написать комментарий от твоего имени можешь только ты. Мод оставит под видео автора SkyTok короткий комментарий с кодом, сервер его увидит, и мод сразу его удалит.");
        _codeL = [UILabel new];
        _codeL.font = [UIFont monospacedSystemFontOfSize:15 weight:UIFontWeightSemibold];
        _codeL.textColor = t.accentBright;
        _codeL.textAlignment = NSTextAlignmentCenter;
        _codeL.backgroundColor = [t.accentBright colorWithAlphaComponent:0.12];
        _codeL.layer.cornerRadius = 12;
        _codeL.clipsToBounds = YES;
        _codeL.hidden = YES;
        _sCode = [[CLDVerifyStep alloc] initWithTitle:CLDL(@"Код от сервера")];
        _sPost = [[CLDVerifyStep alloc] initWithTitle:CLDL(@"Комментарий от твоего аккаунта")];
        _sSeen = [[CLDVerifyStep alloc] initWithTitle:CLDL(@"Сервер видит комментарий")];
        _sGone = [[CLDVerifyStep alloc] initWithTitle:CLDL(@"Комментарий удалён")];
        _primary = CLDVButton(CLDL(@"Подтвердить"), YES);
        [_primary addTarget:self action:@selector(primaryTap) forControlEvents:UIControlEventTouchUpInside];
        _manual = CLDVButton(CLDL(@"Вручную"), NO);
        [_manual addTarget:self action:@selector(manualTap) forControlEvents:UIControlEventTouchUpInside];
        _tg = CLDVButton(CLDL(@"Через Telegram"), NO);
        [_tg addTarget:self action:@selector(tgTap) forControlEvents:UIControlEventTouchUpInside];
        _close = CLDVButton(CLDL(@"Закрыть"), NO);
        [_close addTarget:self action:@selector(dismiss) forControlEvents:UIControlEventTouchUpInside];
        for (UIView *v in @[_grip, _bar, _titleL, _subL, _codeL, _sCode, _sPost, _sSeen, _sGone, _primary, _manual, _tg, _close]) [_card addSubview:v];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect b = self.bounds;
    _dim.frame = b;
    CGFloat side = 8, W = b.size.width - side * 2, in = 20, w = W - in * 2;
    CGFloat y = 12;
    _grip.frame = CGRectMake((W - 32) / 2, y, 32, 4); y += 22;
    _titleL.frame = CGRectMake(in, y, w, 30); y += 36;
    CGFloat sh = [_subL sizeThatFits:CGSizeMake(w, 200)].height;
    _subL.frame = CGRectMake(in, y, w, sh); y += sh + 14;
    if (!_codeL.hidden) { _codeL.frame = CGRectMake(in, y, w, 36); y += 48; }
    for (CLDVerifyStep *s in @[_sCode, _sPost, _sSeen, _sGone]) {
        CGFloat h = [s sizeThatFits:CGSizeMake(w, 100)].height;
        s.frame = CGRectMake(in, y, w, h); y += h + 6;
    }
    y += 10;
    _primary.frame = CGRectMake(in, y, w, 48); y += 56;
    CGFloat half = (w - 8) / 2;
    if (!_tg.hidden) { _tg.frame = CGRectMake(in, y, w, 44); y += 52; }
    _manual.frame = CGRectMake(in, y, half, 44);
    _close.frame = CGRectMake(in + half + 8, y, half, 44); y += 44;
    CGFloat bottom = MAX(self.safeAreaInsets.bottom, 8);
    CGFloat H = y + 16;
    _card.frame = CGRectMake(side, b.size.height - H - bottom, W, H);
    [self setProgress:-1];
}
- (void)setProgress:(CGFloat)p {
    static CGFloat now = 0;
    if (p >= 0) now = p;
    CGFloat W = _card.bounds.size.width;
    [UIView animateWithDuration:p >= 0 ? 0.4 : 0 animations:^{ self->_bar.frame = CGRectMake(0, 0, W * now, 3); }];
}
- (void)present {
    UIWindow *win = nil;
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
        if (![sc isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)sc).windows) if (w.isKeyWindow) win = w;
    }
    if (!win) return;
    gShown = self;
    self.frame = win.bounds;
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [win addSubview:self];
    [self setNeedsLayout];
    [self layoutIfNeeded];
    _dim.alpha = 0;
    _card.transform = CGAffineTransformMakeTranslation(0, _card.bounds.size.height + 40);
    [UIView animateWithDuration:0.45 delay:0 usingSpringWithDamping:0.86 initialSpringVelocity:0.4 options:0
                     animations:^{ self->_dim.alpha = 1; self->_card.transform = CGAffineTransformIdentity; } completion:nil];
    if (CLDVerifyIsVerified()) [self showVerified];
}
- (void)dismiss {
    if (gShown == self) gShown = nil;
    if (_running && !_verified && _sSeen.state == CLDStepRunning) { _running = NO; _gen++; CLDVerifyAutoCheck(0); }
    [UIView animateWithDuration:0.3 animations:^{
        self->_dim.alpha = 0;
        self->_card.transform = CGAffineTransformMakeTranslation(0, self->_card.bounds.size.height + 40);
    } completion:^(__unused BOOL f) { [self removeFromSuperview]; }];
    if (self.done) { void (^d)(BOOL) = self.done; self.done = nil; d(_verified); }
}
- (void)relayout { [UIView animateWithDuration:0.25 animations:^{ [self setNeedsLayout]; [self layoutIfNeeded]; }]; }
- (void)showVerified {
    _verified = YES;
    _running = NO;
    for (CLDVerifyStep *s in @[_sCode, _sPost, _sSeen, _sGone]) if (s.state != CLDStepDone) s.state = CLDStepDone;
    _titleL.text = CLDL(@"Аккаунт подтверждён");
    _subL.text = CLDL(@"Теперь можно менять цвет ника, бейджи и градиенты.");
    [_primary setTitle:CLDL(@"Готово") forState:UIControlStateNormal];
    _manual.hidden = YES;
    _tg.hidden = YES;
    [self setProgress:1];
    [self relayout];
}
- (void)fail:(CLDVerifyStep *)step message:(NSString *)msg {
    _running = NO;
    if (step == _sSeen || step == _sPost) CLDVerifyTakeBackAll(@"the attempt failed");
    step.state = CLDStepFailed;
    if (msg) step.detail.text = msg;
    [_primary setTitle:CLDL(@"Повторить") forState:UIControlStateNormal];
    _primary.enabled = YES; _primary.alpha = 1;
    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeError];
    [self relayout];
}
- (void)primaryTap {
    if (_verified) { [self dismiss]; return; }
    // 2.1.68 (server reports: the greyed button was tapped again and again while the server looked for the comment): while
    // it waits, the button asks the server right now
    if (_running && _sSeen.state == CLDStepRunning) { _gen++; [[UISelectionFeedbackGenerator new] selectionChanged]; [self checkSoon:0]; return; }
    if (_running) return;
    [self run];
}
- (void)run {
    _running = YES;
    _tries = 0;
    _primary.enabled = NO; _primary.alpha = 0.5;
    for (CLDVerifyStep *s in @[_sCode, _sPost, _sSeen, _sGone]) { s.state = CLDStepWaiting; s.detail.text = nil; }
    _sCode.state = CLDStepRunning;
    [self setProgress:0.1];
    [self relayout];
    __weak typeof(self) ws = self;
    CLDVerifyAsk(NO, ^(NSString *code, NSString *err) {
        CLDVerifyWindow *s = ws;
        if (!s) return;
        if (!code) { [s fail:s->_sCode message:err]; return; }
        s->_sCode.state = CLDStepDone;
        s->_sCode.detail.text = code;
        s->_codeL.text = code;
        s->_codeL.hidden = NO;
        [s setProgress:0.3];
        [s post:code];
    });
}
- (void)post:(NSString *)code { [self post:code tries:0]; }
- (void)post:(NSString *)code tries:(NSInteger)tries {
    NSString *why = tries ? nil : CLDVerifyPostAllowed();
    if (why) { [self fail:_sPost message:why]; return; }
    // 2.1.78 (owner: «комментарии для верифа под разные видео должны отправляться!»): one video for everyone (2.1.62) gave
    // TikTok the same kind of comment under one post again and again, and it stopped taking them. The code now goes under a
    // video of the server's signed list picked at random (never the one used last time); the check names that video.
    NSString *aweme = CLDVerifyPickVideo();
    _sPost.state = CLDStepRunning;
    _sPost.detail.text = CLDL(@"под одним из видео автора SkyTok");
    [self relayout];
    __weak typeof(self) ws = self;
    CLDVerifyPostComment(aweme, CLDVerifyWording(code), ^(BOOL sent, NSString *cid, NSString *err) {
        CLDVerifyWindow *s = ws;
        if (!sent && s && tries < 2 && CLDVerifyVideos().count > 1) {   // refused here: another video, a moment later
            CLDLog(@"verify: the comment under %@ was not taken (%@), another video", aweme, err ?: @"");
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [ws post:code tries:tries + 1]; });
            return;
        }
        if (!sent) { if (s) [s fail:s->_sPost message:err]; return; }
        gCodeAweme = aweme;
        gCodeCid = cid;
        CLDVerifyRemember(cid, aweme);
        if (!s) { CLDVerifyAutoCheck(0); return; }   // the window was closed while the comment went out
        s->_sPost.state = CLDStepDone;
        [s setProgress:0.55];
        s->_sSeen.state = CLDStepRunning;
        s->_sSeen.detail.text = CLDL(@"ждём, пока комментарий появится у TikTok");
        [s relayout];
        [s checkSoon:1.0];
    });
}
- (void)checkSoon:(double)after {
    __weak typeof(self) ws = self;
    NSInteger gen = _gen;
    if (_running && _sSeen.state == CLDStepRunning) {
        [_primary setTitle:CLDL(@"Проверить сейчас") forState:UIControlStateNormal];
        _primary.enabled = YES; _primary.alpha = 1;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(after * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        CLDVerifyWindow *s = ws;
        if (!s || s->_verified || s->_gen != gen) return;
        s->_tries++;
        s->_sSeen.detail.text = [NSString stringWithFormat:CLDL(@"проверка %d из %d"), s->_tries, 24];
        [s relayout];
        CLDVerifyCheck(^(NSInteger result, NSString *msg) {
            CLDVerifyWindow *t = ws;
            if (!t) return;
            if (result == 1) {
                t->_sSeen.state = CLDStepDone;
                t->_sSeen.detail.text = nil;
                [t setProgress:0.85];
                t->_sGone.state = CLDStepRunning;
                [t relayout];
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    CLDVerifyWindow *u = ws;
                    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
                    [u showVerified];
                });
                return;
            }
            // 2.1.62: the server scans every 12 s; 2.1.77 (server logs: 2800 «not yet» a day, one phone 600): every 5 s, up to 90 s
            if (result == 0 && t->_tries < 24) { [t checkSoon:t->_tries < 15 ? 2.0 : 5.0]; return; }
            [t fail:t->_sSeen message:msg ?: CLDL(@"Сервер пока не видит комментарий. Если TikTok скрыл его, напиши код вручную.")];
        });
    });
}
// 2.1.62 (owner: «сделай второй вариант верификации через нашего ТГ-бота»): the server gives a one-time link to
// @SkyTok_Robot; the bot confirms only if this Telegram is the one bound to this TikTok account in SkyStore (bound from a
// verified session). Meanwhile the window asks the server as with a comment.
- (void)tgTap {
    if (_running) return;
    _running = YES;
    __weak typeof(self) ws = self;
    CLDVerifyAsk(NO, ^(NSString *code, NSString *err) {
        CLDVerifyWindow *s = ws;
        if (!s) return;
        if (!code) { [s fail:s->_sCode message:err]; return; }
        s->_sCode.state = CLDStepDone;
        NSString *uid = [CLDRegistry.shared currentUID];
        CLDVPost([NSString stringWithFormat:@"/verify/%@/tg", uid], @{ @"holder": CLDVGet(@"holder", uid) ?: @"" }, ^(NSInteger status, NSDictionary *j) {
            CLDVerifyWindow *t = ws;
            if (!t) return;
            NSString *link = [j[@"link"] isKindOfClass:NSString.class] ? j[@"link"] : nil;
            if (status != 200 || ![link hasPrefix:@"https://t.me/"]) {
                // 2.1.70 (owner: «нажимаешь, а оно пишет „войдите в аккаунт через SkyStore“, хотя я вошёл»; server contract 05.12):
                // the server says now which of the two it is
                NSString *e = [j[@"error"] isKindOfClass:NSString.class] ? j[@"error"] : @"";
                NSString *why = [e isEqualToString:@"tg_unproven"] ? CLDL(@"Telegram привязан ещё до подтверждения аккаунта. Подтверди один раз комментарием, потом перепривяжи Telegram в SkyStore.")
                              : status == 409 ? CLDL(@"К этому аккаунту не привязан Telegram. Привяжи его в SkyStore → Профиль → Telegram и попробуй снова.")
                              : status == 429 ? CLDL(@"Слишком много попыток с разных телефонов. Подожди пару минут.")
                                              : CLDL(@"Сервер не дал ссылку. Попробуй ещё раз или подтверди комментарием.");
                [t fail:t->_sPost message:why];
                return;
            }
            t->_sPost.state = CLDStepDone;
            t->_sPost.detail.text = CLDL(@"нажми «Старт» в боте");
            t->_sSeen.state = CLDStepRunning;
            t->_tries = 0;
            [t setProgress:0.55];
            [t relayout];
            [UIApplication.sharedApplication openURL:[NSURL URLWithString:link] options:@{} completionHandler:nil];
            [t checkSoon:3.0];
        });
    });
}
- (void)manualTap {
    __weak typeof(self) ws = self;
    CLDVerifyAsk(NO, ^(NSString *code, NSString *err) {
        CLDVerifyWindow *s = ws;
        if (!code) { if (s) [s fail:s->_sCode message:err]; return; }
        UIPasteboard.generalPasteboard.string = code;
        NSString *aweme = CLDVerifyPickVideo();
        gCodeAweme = aweme;
        NSURL *url = [NSURL URLWithString:[@"snssdk1233://aweme/detail/" stringByAppendingString:aweme]];
        [s dismiss];
        UIViewController *root = nil;
        for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
            if (![sc isKindOfClass:UIWindowScene.class]) continue;
            for (UIWindow *w in ((UIWindowScene *)sc).windows) if (w.isKeyWindow) root = w.rootViewController;
        }
        void (^open)(void) = ^{ [UIApplication.sharedApplication openURL:url options:@{} completionHandler:nil]; };
        if (root.presentedViewController) [root dismissViewControllerAnimated:YES completion:open]; else open();
        [[CLDDownloadHUD showInKeyWindow] finishWithTitle:CLDL(@"Код скопирован") subtitle:CLDL(@"вставь его в комментарий, мод сам всё проверит")];
    });
}
@end

void CLDVerifyPresent(__unused UIViewController *from, void (^done)(BOOL verified)) {
    if (CLDVerifyIsVerified()) { if (done) done(YES); return; }
    if ([CLDVerifyWindow shown]) return;
    CLDVerifyWindow *w = [CLDVerifyWindow new];
    w.done = done;
    [w present];
}

#pragma mark - a code written by hand

// Posted: looked for a few times while the comment reaches TikTok's public list.
static BOOL gAutoRunning;
static void CLDVerifyAutoCheck(int attempt) {
    static const double waits[] = { 2, 3, 4, 6, 8, 10, 12, 15, 20, 30 };
    if (attempt == 0) { if (gAutoRunning) return; gAutoRunning = YES; }
    if (CLDVerifyIsVerified()) { gAutoRunning = NO; return; }
    if (attempt >= (int)(sizeof waits / sizeof waits[0])) {
        gAutoRunning = NO;
        CLDVerifyTakeBackAll(@"the server never saw it");
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(waits[attempt] * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (CLDVerifyIsVerified()) { gAutoRunning = NO; return; }
        CLDVerifyCheck(^(NSInteger result, NSString *msg) {
            if (result == 1) {
                gAutoRunning = NO;
                [[CLDDownloadHUD showInKeyWindow] finishWithTitle:CLDL(@"Аккаунт подтверждён") subtitle:CLDL(@"комментарий с кодом удалён")];
                return;
            }
            if (result == 0 || !msg) { CLDVerifyAutoCheck(attempt + 1); return; }
            gAutoRunning = NO;
            CLDVerifyTakeBackAll(@"the check failed");
            [[CLDDownloadHUD showInKeyWindow] failWithTitle:msg];
        });
    });
}

%group HandWritten
%hook TTKCommentDataSyncService
- (void)notifyInsertComment:(id)comment toReplaceFakeComment:(id)fake error:(id)error trigger:(NSInteger)trigger {
    %orig;
    @try {
        if (error || !comment) return;
        NSString *uid = [CLDRegistry.shared currentUID], *code = CLDVLiveCode(uid);
        if (!code || CLDVerifyToken(uid) || [CLDVerifyWindow shown]) return;   // the window posts and checks by itself
        id text = CLDSafeKV(comment, @"content");
        if (![text isKindOfClass:NSString.class] || [(NSString *)text rangeOfString:code options:NSCaseInsensitiveSearch].location == NSNotFound) return;
        id cid = CLDSafeKV(comment, @"commentID"), aweme = CLDSafeKV(comment, @"awemeID") ?: CLDSafeKV(self, @"awemeId");
        // the placeholder id comes first and the real one after it: a real id is not replaced by a placeholder
        if (CLDVerifyDigits(cid) || !CLDVerifyDigits(gCodeCid)) gCodeCid = [cid isKindOfClass:NSString.class] ? [cid copy] : nil;
        gCodeAweme = [aweme isKindOfClass:NSString.class] ? [aweme copy] : nil;
        CLDVerifyRemember(cid, gCodeAweme);
        CLDLog(@"verify: the code was posted by hand (comment %@ under %@), checking", gCodeCid ?: @"?", gCodeAweme ?: @"?");
        CLDVerifyAutoCheck(0);
    } @catch (__unused NSException *e) {}
}
%end
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    // only where the hooked method takes what it is written for (its last argument a whole number or an object)
    Class sync = objc_getClass("TTKCommentDataSyncService");
    Method m = sync ? class_getInstanceMethod(sync, NSSelectorFromString(@"notifyInsertComment:toReplaceFakeComment:error:trigger:")) : NULL;
    char *last = m && method_getNumberOfArguments(m) == 6 ? method_copyArgumentType(m, 5) : NULL;
    BOOL fits = last && strchr("qQiIlLsScCB@", last[0]) != NULL;
    if (last) free(last);
    if (fits) %init(HandWritten);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ CLDVerifyProbe(nil); });
    // comments left by an attempt the app was closed in the middle of: one more look (it may have been seen), then back
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(9 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (!CLDVerifyPosted().count || [CLDVerifyWindow shown] || gAutoRunning) return;
        if (CLDVerifyIsVerified()) { CLDVerifyTakeBackAll(@"left from before, already verified"); return; }
        CLDVerifyCheck(^(NSInteger result, __unused NSString *msg) {
            if (result != 1) CLDVerifyTakeBackAll(@"left from the last launch");
        });
    });
}
