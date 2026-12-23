// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDM3Table.h"
#import "CLDAdminDevice.h"
#import "CLDPanel.h"
#import <Security/Security.h>
#import <CommonCrypto/CommonDigest.h>
#import <sys/utsname.h>
#import "CLDSettings.h"
#import "CLDRegistry.h"
#import "CLDLogger.h"
#import "CLDLoc.h"

NSString * const CLDAdminSignedToken = @"skytok-admin-device";
NSString *CLDVerifyToken(NSString *uid);   // CLDVerify.x
static NSString * const kTag = @"site.skytok.admin";
static NSString * const kBase = @"https://skytok.site";

static NSString *CLDHex(NSData *d) {
    NSMutableString *s = [NSMutableString stringWithCapacity:d.length * 2];
    const uint8_t *b = d.bytes;
    for (NSUInteger i = 0; i < d.length; i++) [s appendFormat:@"%02x", b[i]];
    return s;
}
static NSData *CLDSHA(NSData *d) {
    uint8_t out[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(d.bytes, (CC_LONG)d.length, out);
    return [NSData dataWithBytes:out length:sizeof out];
}
// The key of this phone: found by its tag, made once in the Secure Enclave (a software key only where there is none).
static SecKeyRef CLDAdminKey(void) {
    static SecKeyRef key;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSData *tag = [kTag dataUsingEncoding:NSUTF8StringEncoding];
        NSDictionary *q = @{ (id)kSecClass: (id)kSecClassKey, (id)kSecAttrApplicationTag: tag,
                             (id)kSecAttrKeyType: (id)kSecAttrKeyTypeECSECPrimeRandom, (id)kSecReturnRef: @YES };
        CFTypeRef found = NULL;
        if (SecItemCopyMatching((CFDictionaryRef)q, &found) == errSecSuccess && found) { key = (SecKeyRef)found; return; }
        SecAccessControlRef ac = SecAccessControlCreateWithFlags(NULL, kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly, kSecAccessControlPrivateKeyUsage, NULL);
        NSMutableDictionary *a = [@{ (id)kSecAttrKeyType: (id)kSecAttrKeyTypeECSECPrimeRandom, (id)kSecAttrKeySizeInBits: @256,
                                     (id)kSecAttrTokenID: (id)kSecAttrTokenIDSecureEnclave,
                                     (id)kSecPrivateKeyAttrs: @{ (id)kSecAttrIsPermanent: @YES, (id)kSecAttrApplicationTag: tag,
                                                                 (id)kSecAttrAccessControl: (__bridge id)ac } } mutableCopy];
        CFErrorRef err = NULL;
        key = SecKeyCreateRandomKey((CFDictionaryRef)a, &err);
        if (!key) {   // no Secure Enclave: a key kept in the keychain of this device only
            CLDLog(@"admin device: no Secure Enclave key (%@), a keychain key instead", err ? (__bridge NSError *)err : nil);
            if (err) { CFRelease(err); err = NULL; }
            [a removeObjectForKey:(id)kSecAttrTokenID];
            a[(id)kSecPrivateKeyAttrs] = @{ (id)kSecAttrIsPermanent: @YES, (id)kSecAttrApplicationTag: tag,
                                            (id)kSecAttrAccessible: (id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly };
            key = SecKeyCreateRandomKey((CFDictionaryRef)a, &err);
            if (err) CFRelease(err);
        }
        if (ac) CFRelease(ac);
    });
    return key;
}
static NSData *CLDAdminPublic(void) {
    SecKeyRef k = CLDAdminKey();
    SecKeyRef pub = k ? SecKeyCopyPublicKey(k) : NULL;
    if (!pub) return nil;
    NSData *raw = (__bridge_transfer NSData *)SecKeyCopyExternalRepresentation(pub, NULL);   // 04 || X || Y
    CFRelease(pub);
    return raw.length == 65 ? raw : nil;
}
static NSString *CLDAdminID(void) {
    static NSString *kept;   // the key does not change while the app runs
    if (kept) return kept;
    NSData *p = CLDAdminPublic();
    return kept = p ? [CLDHex(CLDSHA(p)) substringToIndex:24] : nil;
}
static NSString *CLDApprovedKey(NSString *uid) { return [@"admin.device.ok." stringByAppendingString:uid ?: @""]; }
BOOL CLDAdminDeviceReady(void) {
    NSString *uid = [CLDRegistry.shared currentUID];
    if (!uid.length) return NO;
    id v = [CLDSettings.shared objectForKey:CLDApprovedKey(uid)];
    return [v isKindOfClass:NSString.class] && [v isEqualToString:CLDAdminID() ?: @"-"];
}
NSString *CLDAdminDeviceName(void) { return CLDAdminDeviceReady() ? CLDL(@"одобрено") : CLDL(@"не одобрено"); }
NSString *CLDAdminTokenNow(NSString *stored) {
    // 24.12 (owner, Saved 337333: «через админ панель почему-то не выдаются бейджи»): the server takes changes from an approved
    // phone only, and a token once pasted here went first, so an approved phone was refused with its old token.
    if (CLDAdminDeviceReady()) return CLDAdminSignedToken;
    return [stored isKindOfClass:NSString.class] && stored.length ? stored : nil;
}

static void CLDSignInto(NSMutableURLRequest *r, NSString *uid) {
    NSString *proof = CLDVerifyToken(uid), *dev = CLDAdminID();
    SecKeyRef k = CLDAdminKey();
    if (!dev || !k) return;
    NSString *at = [NSString stringWithFormat:@"%lld", (long long)NSDate.date.timeIntervalSince1970];
    uint8_t rnd[18];
    if (SecRandomCopyBytes(kSecRandomDefault, sizeof rnd, rnd) != errSecSuccess) arc4random_buf(rnd, sizeof rnd);
    NSString *nonce = [[[[NSData dataWithBytes:rnd length:sizeof rnd] base64EncodedStringWithOptions:0]
                        stringByReplacingOccurrencesOfString:@"+" withString:@"-"] stringByReplacingOccurrencesOfString:@"/" withString:@"_"];
    NSString *path = r.URL.path.length ? r.URL.path : @"/";
    if (r.URL.query.length) path = [path stringByAppendingFormat:@"?%@", r.URL.query];
    // the path exactly as sent: NSURL.path decodes percent escapes, so take it from the string itself
    NSString *abs = r.URL.absoluteString;
    NSRange host = [abs rangeOfString:@"://"];
    if (host.location != NSNotFound) {
        NSRange slash = [abs rangeOfString:@"/" options:0 range:NSMakeRange(host.location + 3, abs.length - host.location - 3)];
        if (slash.location != NSNotFound) {
            path = [abs substringFromIndex:slash.location];
            NSRange frag = [path rangeOfString:@"#"];
            if (frag.location != NSNotFound) path = [path substringToIndex:frag.location];
        }
    }
    NSString *text = [NSString stringWithFormat:@"skytok-admin\n%@\n%@\n%@\n%@\n%@\n%@", r.HTTPMethod ?: @"GET", path, uid, at, nonce,
                      CLDHex(CLDSHA(r.HTTPBody ?: [NSData data]))];
    CFErrorRef err = NULL;
    NSData *sig = (__bridge_transfer NSData *)SecKeyCreateSignature(k, kSecKeyAlgorithmECDSASignatureMessageX962SHA256,
                                                                   (__bridge CFDataRef)[text dataUsingEncoding:NSUTF8StringEncoding], &err);
    if (err) { CLDLog(@"admin device: signing failed %@", (__bridge NSError *)err); CFRelease(err); return; }
    [r setValue:dev forHTTPHeaderField:@"x-skytok-admin-device"];
    [r setValue:uid forHTTPHeaderField:@"x-skytok-admin-uid"];
    if (proof) [r setValue:proof forHTTPHeaderField:@"x-skytok-verify"];
    [r setValue:at forHTTPHeaderField:@"x-skytok-admin-at"];
    [r setValue:nonce forHTTPHeaderField:@"x-skytok-admin-nonce"];
    [r setValue:[sig base64EncodedStringWithOptions:0] forHTTPHeaderField:@"x-skytok-admin-sig"];
}
void CLDAdminSign(NSURLRequest *req) {
    if (![req isKindOfClass:NSMutableURLRequest.class]) return;
    NSMutableURLRequest *r = (NSMutableURLRequest *)req;
    NSString *auth = [r valueForHTTPHeaderField:@"Authorization"];
    if (![auth isEqualToString:[@"Bearer " stringByAppendingString:CLDAdminSignedToken]]) return;
    [r setValue:nil forHTTPHeaderField:@"Authorization"];   // the stand-in never leaves the phone
    NSString *uid = [CLDRegistry.shared currentUID];
    if (uid.length) CLDSignInto(r, uid);
}
void CLDAdminNoteRefusal(NSInteger code, id json) {
    if (code != 403 || ![json isKindOfClass:NSDictionary.class] || ![json[@"error"] isEqual:@"device"]) return;
    NSString *uid = [CLDRegistry.shared currentUID];
    if (uid.length) [CLDSettings.shared setObject:nil forKey:CLDApprovedKey(uid)];
    CLDLog(@"admin device: the server no longer knows this phone — approve it again");
}

static void CLDPost(NSString *path, NSDictionary *body, BOOL sign, NSString *uid, void (^done)(NSInteger code, id json)) {
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:[kBase stringByAppendingString:path]]];
    r.HTTPMethod = @"POST";
    r.timeoutInterval = 20;
    [r setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    r.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:nil];
    if (sign) CLDSignInto(r, uid);
    else { NSString *proof = CLDVerifyToken(uid); if (proof) [r setValue:proof forHTTPHeaderField:@"x-skytok-verify"]; }
    [[NSURLSession.sharedSession dataTaskWithRequest:r completionHandler:^(NSData *d, NSURLResponse *resp, __unused NSError *e) {
        NSInteger code = [resp isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        id j = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        CLDLog(@"admin device: %@ → %ld %@", path, (long)code, [j isKindOfClass:NSDictionary.class] ? (j[@"state"] ?: j[@"error"]) : @"");
        dispatch_async(dispatch_get_main_queue(), ^{ done(code, j); });
    }] resume];
}
static NSString *CLDModel(void) {
    struct utsname u; uname(&u);
    NSString *m = [NSString stringWithUTF8String:u.machine] ?: @"iPhone";
    NSString *n = [NSString stringWithFormat:@"%@ (%@)", UIDevice.currentDevice.name ?: @"iPhone", m];
    return n.length > 60 ? [n substringToIndex:60] : n;
}
static void CLDSay(UIViewController *host, NSString *title, NSString *msg) {
    if (CLDM3Say(title, msg, CLDL(@"Понятно"))) return;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:msg preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:CLDL(@"Понятно") style:UIAlertActionStyleCancel handler:nil]];
    [host presentViewController:a animated:YES completion:nil];
}
static NSString *CLDWhy(id j, NSInteger code) {
    NSString *e = [j isKindOfClass:NSDictionary.class] ? j[@"error"] : nil;
    if ([e isEqual:@"prove"]) return CLDL(@"Сначала подтверди аккаунт TikTok в моде (верификация).");
    if ([e isEqual:@"owner_only"]) return CLDL(@"Одобрять устройства может только владелец.");
    if ([e isEqual:@"too_many"]) return CLDL(@"Слишком много устройств: отключи лишние в боте («устройства»).");
    if ([e isEqual:@"expired"]) return CLDL(@"Код устарел или попытки кончились. Попробуй снова.");
    return [NSString stringWithFormat:CLDL(@"сервер ответил %ld"), (long)code];
}
static void CLDAskCode(UIViewController *host, NSString *uid, NSString *dev, NSString *note, void (^done)(BOOL ok)) {
    NSString *words = note ?: CLDL(@"Бот SkyTok прислал владельцу 6 цифр. Введи их, чтобы одобрить это устройство.");
    void (^send)(NSString *) = ^(NSString *code) {
        CLDPost(@"/mod/admin/confirm", @{ @"code": code }, YES, uid, ^(NSInteger c, id j) {
            if (c == 200 && [j isKindOfClass:NSDictionary.class] && [j[@"state"] isEqual:@"approved"]) {
                [CLDSettings.shared setObject:dev forKey:CLDApprovedKey(uid)];
                [CLDSettings.shared flush];
                done(YES);
                return;
            }
            if ([j isKindOfClass:NSDictionary.class] && [j[@"error"] isEqual:@"wrong"]) {
                id left = j[@"left"];
                CLDAskCode(host, uid, dev, [NSString stringWithFormat:CLDL(@"Неверный код. Осталось попыток: %@"), left ?: @"?"], done);
                return;
            }
            CLDSay(host, CLDL(@"Не одобрено"), CLDWhy(j, c));
            done(NO);
        });
    };
    void (^dress)(UITextField *) = ^(UITextField *f) { f.keyboardType = UIKeyboardTypeNumberPad; f.textContentType = UITextContentTypeOneTimeCode; };
    if (CLDM3Ask(CLDL(@"Код из бота"), words, @"123456", nil, dress, CLDL(@"Одобрить"), CLDL(@"Отмена"), ^(NSString *code) { if (code) send(code); else done(NO); })) return;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:CLDL(@"Код из бота") message:words preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *f) { f.keyboardType = UIKeyboardTypeNumberPad; f.textContentType = UITextContentTypeOneTimeCode; f.placeholder = @"123456"; }];
    __weak UIAlertController *wa = a;
    [a addAction:[UIAlertAction actionWithTitle:CLDL(@"Отмена") style:UIAlertActionStyleCancel handler:^(__unused UIAlertAction *x) { done(NO); }]];
    [a addAction:[UIAlertAction actionWithTitle:CLDL(@"Одобрить") style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *x) {
        NSString *code = [wa.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet] ?: @"";
        send(code);
    }]];
    [host presentViewController:a animated:YES completion:nil];
}
// 24.12 (337333): the server refused a grant. Said at once and in words: it used to look given on the admin's own phone.
void CLDAdminRefused(BOOL needsPhone, NSString *why, void (^approved)(void)) {
    static BOOL open;
    if (open || UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    CLDPanel *p = [CLDPanel withTitle:CLDL(@"Изменения не ушли на сервер")];
    [p subtitle:needsPhone ? CLDL(@"Сервер принимает выдачу только с одобренного телефона. Одобри этот телефон кодом из бота, и изменения уйдут сами.")
                           : [NSString stringWithFormat:CLDL(@"Причина: %@"), why ?: @""]];
    open = YES;
    p.onClosed = ^{ open = NO; };
    __weak CLDPanel *wp = p;
    if (needsPhone) {
        [p primary:CLDL(@"Одобрить телефон") keepOpen:YES tap:^{
            [wp closeThen:^{
                UIViewController *top = nil;
                for (UIScene *sc in UIApplication.sharedApplication.connectedScenes)
                    if ([sc isKindOfClass:UIWindowScene.class]) for (UIWindow *w in ((UIWindowScene *)sc).windows) if (w.isKeyWindow) top = w.rootViewController;
                while (top.presentedViewController && !top.presentedViewController.isBeingDismissed) top = top.presentedViewController;
                CLDAdminDeviceEnroll(top, ^(BOOL ok) { if (ok && approved) approved(); });
            }];
        }];
        [p quiet:CLDL(@"Позже") tap:nil];
    } else [p primary:CLDL(@"Понятно") keepOpen:NO tap:nil];
    [p show];
}
void CLDAdminDeviceEnroll(UIViewController *host, void (^done)(BOOL ok)) {
    done = done ?: ^(__unused BOOL ok) {};
    NSString *uid = [CLDRegistry.shared currentUID];
    NSData *pub = CLDAdminPublic();
    NSString *dev = CLDAdminID();
    if (!uid.length || !pub || !dev) { CLDSay(host, CLDL(@"Не одобрено"), CLDL(@"Не удалось создать ключ устройства.")); done(NO); return; }
    CLDPost(@"/mod/admin/device", @{ @"uid": uid, @"key": [pub base64EncodedStringWithOptions:0], @"name": CLDModel() }, NO, uid, ^(NSInteger c, id j) {
        NSString *state = [j isKindOfClass:NSDictionary.class] ? j[@"state"] : nil;
        if (c == 200 && [state isEqual:@"approved"]) {
            [CLDSettings.shared setObject:dev forKey:CLDApprovedKey(uid)];
            [CLDSettings.shared flush];
            done(YES);
        } else if (c == 200 && [state isEqual:@"code"]) {
            id wait = j[@"retry_in"];
            CLDAskCode(host, uid, dev, wait ? [NSString stringWithFormat:CLDL(@"Код уже отправлен, новый — через %@ с. Введи код из бота."), wait] : nil, done);
        } else { CLDSay(host, CLDL(@"Не одобрено"), CLDWhy(j, c)); done(NO); }
    });
}
