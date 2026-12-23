// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// «Подарочный код» (2.1.48, owner: «добавь в раздел мои значки «промокоды»: я через админ-панель и бота генерирую промокоды
// XXXX-XXXX-XXXX, к каждому привязываю бейджи … количество активаций … срок действия»; photo 5 for the window).
// The window: a centred Material 3 dialog (CLDPanel) with one outlined field that writes the code in groups of four as
// it is typed. Only a verified account redeems (the server checks the verification token, the account and the code's
// limits); the badges arrive with the next badge list, which is fetched right away. Server contract: side notes
// api-contract-2026-12-02 (POST /promo/redeem).
#import "../../UI/Components/CLDGlyph.h"
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDPanel.h"
#import "CLDLoc.h"
#import "CLDLogger.h"
#import "CLDRegistry.h"
#import "CLDBadgeView.h"
#import "CLDSheet.h"
#import "CLDSettings.h"
#import "CLDInfoCard.h"
#import "CLDTheme.h"

NSString *CLDSocialServerBase(void);
NSString *CLDVerifyToken(NSString *uid);
BOOL CLDVerifyIsVerified(void);
void CLDVerifyPresent(UIViewController *from, void (^done)(BOOL verified));

// The code as typed: letters and digits only, upper case, «-» after every four, twelve at most.
static NSString *CLDPromoFormat(NSString *raw) {
    NSMutableString *clean = [NSMutableString string];
    for (NSUInteger i = 0; i < raw.length && clean.length < 12; i++) {
        unichar c = [raw characterAtIndex:i];
        if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')) [clean appendFormat:@"%C", (unichar)toupper(c)];
    }
    NSMutableString *out = [NSMutableString string];
    for (NSUInteger i = 0; i < clean.length; i++) {
        if (i && i % 4 == 0) [out appendString:@"-"];
        [out appendFormat:@"%C", [clean characterAtIndex:i]];
    }
    return out;
}

@interface CLDPromoField : NSObject
@end
@implementation CLDPromoField
- (void)changed:(UITextField *)f {
    NSString *t = CLDPromoFormat(f.text ?: @"");
    if (![t isEqualToString:f.text]) f.text = t;
}
@end

BOOL CLDResponseSigned(NSData *body, NSURLResponse *resp);   // CLDResponseSig.m (2.1.71)
static NSString *CLDPromoError(NSInteger status, NSString *err) {
    if ([err isEqualToString:@"need_verify"] || status == 401) return CLDL(@"Сначала подтверди аккаунт в «Моих значках».");
    if ([err isEqualToString:@"not_found"] || status == 404) return CLDL(@"Такого кода нет. Проверь буквы и цифры.");
    if ([err isEqualToString:@"expired"]) return CLDL(@"Срок действия кода закончился.");
    if ([err isEqualToString:@"revoked"]) return CLDL(@"Этот код отозван.");
    if ([err isEqualToString:@"used_up"]) return CLDL(@"Код уже активировали все, для кого он был.");
    if ([err isEqualToString:@"already"]) return CLDL(@"Ты уже активировал этот код.");
    if ([err isEqualToString:@"slow_down"] || status == 429) return CLDL(@"Слишком много попыток. Подожди пару минут.");
    if (status == 0) return CLDL(@"Нет связи с сервером. Попробуй ещё раз.");
    if ([err isEqualToString:@"need_link"]) return CLDL(@"Этот код даёт стикер для профиля, а он хранится в аккаунте SkyStore. Открой SkyStore, нажми «Войти через SkyTok» и введи код снова.");
    if ([err isEqualToString:@"unsigned"]) return CLDL(@"Ответ сервера не прошёл проверку подлинности. Проверь, нет ли VPN или прокси, и попробуй снова.");
    return CLDL(@"Не получилось активировать код. Попробуй позже.");
}

// 2.1.59 (owner: «фейк-промокоды: либо на весь экран скример конаты, очень громкий, либо любой текст и картинка на весь
// экран»): the server answers such a code with {fake:{kind, text?, img?}} and grants nothing.
void CLDScreamerShowNow(void);   // CLDPranks.x
static void CLDPromoFake(NSDictionary *fake) {
    NSString *kind = [fake[@"kind"] isKindOfClass:NSString.class] ? fake[@"kind"] : @"";
    if ([kind isEqualToString:@"screamer"]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ CLDScreamerShowNow(); });
        return;
    }
    if (![kind isEqualToString:@"text"]) return;
    UIWindow *key = nil;
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes)
        if ([sc isKindOfClass:UIWindowScene.class]) for (UIWindow *w in ((UIWindowScene *)sc).windows) if (w.isKeyWindow) key = w;
    if (!key) return;
    UIView *v = [[UIView alloc] initWithFrame:key.bounds];
    v.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    v.backgroundColor = UIColor.blackColor;
    v.alpha = 0;
    UIImageView *iv = [[UIImageView alloc] initWithFrame:v.bounds];
    iv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    iv.contentMode = UIViewContentModeScaleAspectFill;
    iv.clipsToBounds = YES;
    iv.alpha = 0.55;
    [v addSubview:iv];
    UILabel *l = [UILabel new];
    // 2.1.70 (security audit, «враждебный хост»): a joke screen shows a short text without links or handles, and only a
    // picture from SkyTok's own server, so it cannot pose as a sign-in or payment screen.
    NSString *said = [fake[@"text"] isKindOfClass:NSString.class] ? fake[@"text"] : @"";
    if (said.length > 160) said = [said substringToIndex:160];
    NSString *low = said.lowercaseString;
    if ([low containsString:@"http"] || [low containsString:@"www."] || [low containsString:@"t.me"] || [low containsString:@".com"] ||
        [low containsString:@".ru"] || [low containsString:@"@"] || [low containsString:@"пароль"] || [low containsString:@"password"]) said = @"";
    l.text = said;
    l.textColor = UIColor.whiteColor;
    l.font = [UIFont systemFontOfSize:34 weight:UIFontWeightHeavy];
    l.numberOfLines = 0;
    l.textAlignment = NSTextAlignmentCenter;
    l.adjustsFontSizeToFitWidth = YES;
    l.minimumScaleFactor = 0.4;
    l.layer.shadowColor = UIColor.blackColor.CGColor;
    l.layer.shadowOpacity = 0.8;
    l.layer.shadowRadius = 6;
    l.frame = CGRectInset(v.bounds, 24, 120);
    l.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [v addSubview:l];
    [v addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:v action:@selector(removeFromSuperview)]];
    [key addSubview:v];
    [UIView animateWithDuration:0.25 animations:^{ v.alpha = 1; }];
    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeWarning];
    NSString *img = [fake[@"img"] isKindOfClass:NSString.class] ? fake[@"img"] : nil;
    NSURL *imgURL = [img hasPrefix:@"https://"] ? [NSURL URLWithString:img] : nil;
    NSString *imgHost = imgURL.host.lowercaseString ?: @"";
    if (imgURL && ([imgHost isEqualToString:@"skytok.site"] || [imgHost hasSuffix:@".skytok.site"])) {
        __weak UIImageView *wiv = iv;
        [[NSURLSession.sharedSession dataTaskWithURL:[NSURL URLWithString:img] completionHandler:^(NSData *d, __unused NSURLResponse *r, __unused NSError *e) {
            UIImage *im = d.length < 15 * 1024 * 1024 ? [UIImage imageWithData:d] : nil;
            if (im) dispatch_async(dispatch_get_main_queue(), ^{ wiv.image = im; });
        }] resume];
    }
    __weak UIView *wv = v;   // gone by itself after 8 s, or on a tap
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [UIView animateWithDuration:0.3 animations:^{ wv.alpha = 0; } completion:^(__unused BOOL f) { [wv removeFromSuperview]; }];
    });
}

static void CLDPromoRedeem(NSString *code, void (^done)(NSArray<NSString *> *badges, NSString *error)) {
    NSString *uid = [CLDRegistry.shared currentUID], *base = CLDSocialServerBase(), *token = CLDVerifyToken(uid);
    if (!uid.length) { done(nil, CLDL(@"Сначала войди в аккаунт TikTok.")); return; }
    if (!token.length) { done(nil, CLDPromoError(401, @"need_verify")); return; }
    if (!base) { done(nil, CLDPromoError(0, nil)); return; }
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:[base stringByAppendingString:@"/promo/redeem"]]];
    req.HTTPMethod = @"POST";
    req.timeoutInterval = 20;
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [req setValue:token forHTTPHeaderField:@"x-skytok-verify"];
    req.HTTPBody = [NSJSONSerialization dataWithJSONObject:@{ @"uid": uid, @"code": code } options:0 error:nil];
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        NSInteger status = [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 0;
        id j = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        NSDictionary *jd = [j isKindOfClass:NSDictionary.class] ? j : nil;
        __block NSString *err = [jd[@"error"] isKindOfClass:NSString.class] ? jd[@"error"] : nil;
        CLDLog(@"promo: redeem → %ld %@", (long)status, err ?: @"");
        // 2.1.71: what a code gives (badges, a joke screen) is believed only when the server signed the answer
        BOOL signedOK = CLDResponseSigned(d, r);
        if (status == 200 && !signedOK) { status = -1; err = @"unsigned"; }
        NSArray *badges = status == 200 && [jd[@"badges"] isKindOfClass:NSArray.class] ? jd[@"badges"] : nil;
        NSDictionary *fake = status == 200 && [jd[@"fake"] isKindOfClass:NSDictionary.class] ? jd[@"fake"] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (fake) { done(@[], nil); CLDPromoFake(fake); return; }   // 2.1.59: a joke code
            if (status == 200) done(badges ?: @[], nil);
            else done(nil, CLDPromoError(status, err));
        });
    }] resume];
}

void CLDSocialSyncSoon(void);
static NSString *CLDPromoFrameTitle(NSString *fid) {
    if ([fid isEqualToString:@"catears"] || [fid isEqualToString:@"catears2"]) return CLDL(@"Кошачьи ушки");
    if ([fid isEqualToString:@"tilkayo"]) return CLDL(@"Тилькайо-коната");
    if ([fid isEqualToString:@"lace"]) return CLDL(@"Кружево");
    if ([fid isEqualToString:@"patpat"]) return @"Pat-Pat";
    if ([fid isEqualToString:@"rays"]) return CLDL(@"Ангельское свечение");
    return fid;
}

void CLDPromoPresent(UIViewController *host, void (^done)(void)) {
    if (!CLDVerifyIsVerified()) {
        CLDVerifyPresent(host, ^(BOOL verified) { if (verified) CLDPromoPresent(host, done); });
        return;
    }
    CLDPanel *p = [[CLDPanel withTitle:CLDL(@"Подарочный код")]
                   subtitle:CLDL(@"Введи код целиком, например ABCD-EFGH-JKLM. Один код можно активировать один раз.")];
    UITextField *f = [p field:@"XXXX-XXXX-XXXX" text:nil];
    f.autocapitalizationType = UITextAutocapitalizationTypeAllCharacters;
    f.autocorrectionType = UITextAutocorrectionTypeNo;
    f.spellCheckingType = UITextSpellCheckingTypeNo;
    f.keyboardType = UIKeyboardTypeASCIICapable;
    f.font = [UIFont monospacedSystemFontOfSize:18 weight:UIFontWeightMedium];
    CLDPromoField *fmt = [CLDPromoField new];
    objc_setAssociatedObject(f, @selector(changed:), fmt, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [f addTarget:fmt action:@selector(changed:) forControlEvents:UIControlEventEditingChanged];
    __weak CLDPanel *wp = p;
    __weak UITextField *wf = f;
    __block BOOL busy = NO;
    [p primary:CLDL(@"Активировать") keepOpen:YES tap:^{
        NSString *code = CLDPromoFormat(wf.text ?: @"");
        if (code.length != 14) { [wp setError:CLDL(@"В коде 12 букв и цифр: XXXX-XXXX-XXXX.")]; return; }
        if (busy) return;
        busy = YES;
        [wf resignFirstResponder];
        CLDPromoRedeem(code, ^(NSArray<NSString *> *badges, NSString *error) {
            busy = NO;
            if (error) { [wp setError:error]; return; }
            [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
            [CLDRegistry.shared refreshShared];
            [wp close];
            NSMutableArray<CLDBadgeDef *> *defs = [NSMutableArray array];
            for (id b in badges) { CLDBadgeDef *d = [b isKindOfClass:NSString.class] ? [CLDRegistry.shared badgeForID:b] : nil; if (d) [defs addObject:d]; }
            // 2.1.72 (owner: «при вводе промокода покажи, что ты получил, в окошке»): one card listing everything the code gave —
            // badges by name, frames, the rest as the server named it — then the badges' own cards
            NSMutableArray<NSString *> *got = [NSMutableArray array];
            for (id b in badges) {
                if (![b isKindOfClass:NSString.class]) continue;
                NSString *x = b;
                CLDBadgeDef *d = [CLDRegistry.shared badgeForID:x];
                if (d) [got addObject:[NSString stringWithFormat:CLDL(@"Значок «%@»"), d.title]];
                else if ([x hasPrefix:@"frame:"]) [got addObject:[NSString stringWithFormat:CLDL(@"Рамка «%@»"), CLDPromoFrameTitle([x substringFromIndex:6])]];
                else if ([x hasPrefix:@"cosmetic:"]) [got addObject:[NSString stringWithFormat:CLDL(@"Стикер для профиля «%@»"), [x substringFromIndex:9]]];
                else if ([x hasPrefix:@"grad"]) [got addObject:CLDL(@"Градиент ника")];
                else [got addObject:x];
            }
            if (got.count) {
                [CLDInfoCard showWithIcon:[UIImage cld_symbol:@"gift.fill" size:64 weight:UIImageSymbolWeightSemibold] tint:CLDTheme.shared.accentBright title:CLDL(@"Код активирован")
                                     body:got.count == 1 ? [NSString stringWithFormat:CLDL(@"Ты получил: %@."), got.firstObject] : CLDL(@"Ты получил:")
                                  details:got.count == 1 ? @[] : got];
            } else if (!defs.count) {
                [CLDInfoCard showWithIcon:[UIImage cld_symbol:@"checkmark.circle.fill" size:64 weight:UIImageSymbolWeightSemibold] tint:CLDTheme.shared.accentBright title:CLDL(@"Код активирован")
                                     body:CLDL(@"Всё, что к нему привязано, уже у тебя.") details:@[]];
            }
            if (defs.count && !got.count) [CLDBadgeCard showBadges:defs startingAt:0];
            // 2.1.61: a code that gives a frame puts it on at once and says so
            for (id b in badges) {
                if (![b isKindOfClass:NSString.class] || ![(NSString *)b hasPrefix:@"frame:"]) continue;
                NSString *fid = [(NSString *)b substringFromIndex:6];
                [CLDSettings.shared setObject:fid forKey:@"avatar.frameID"];
                CLDSocialSyncSoon();
                break;   // 2.1.72: said in the card above
            }
            if (done) done();
        });
    }];
    [p quiet:CLDL(@"Отмена") tap:nil];
    [p show];
}
