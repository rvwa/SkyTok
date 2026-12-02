// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// «Подарочный код» (2.1.48, owner: «добавь в раздел мои значки «промокоды»: я через админ-панель и бота генерирую промокоды
// XXXX-XXXX-XXXX, к каждому привязываю бейджи … количество активаций … срок действия»; photo 5 for the window).
// The window: a centred Material 3 dialog (CLDPanel) with one outlined field that writes the code in groups of four as
// it is typed. Only a verified account redeems (the server checks the verification token, the account and the code's
// limits); the badges arrive with the next badge list, which is fetched right away. Server contract: side notes
// api-contract-2026-12-02 (POST /promo/redeem).
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDPanel.h"
#import "CLDLoc.h"
#import "CLDLogger.h"
#import "CLDRegistry.h"
#import "CLDBadgeView.h"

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

static NSString *CLDPromoError(NSInteger status, NSString *err) {
    if ([err isEqualToString:@"need_verify"] || status == 401) return CLDL(@"Сначала подтверди аккаунт в «Моих значках».");
    if ([err isEqualToString:@"not_found"] || status == 404) return CLDL(@"Такого кода нет. Проверь буквы и цифры.");
    if ([err isEqualToString:@"expired"]) return CLDL(@"Срок действия кода закончился.");
    if ([err isEqualToString:@"revoked"]) return CLDL(@"Этот код отозван.");
    if ([err isEqualToString:@"used_up"]) return CLDL(@"Код уже активировали все, для кого он был.");
    if ([err isEqualToString:@"already"]) return CLDL(@"Ты уже активировал этот код.");
    if ([err isEqualToString:@"slow_down"] || status == 429) return CLDL(@"Слишком много попыток. Подожди пару минут.");
    if (status == 0) return CLDL(@"Нет связи с сервером. Попробуй ещё раз.");
    return CLDL(@"Не получилось активировать код. Попробуй позже.");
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
        NSString *err = [jd[@"error"] isKindOfClass:NSString.class] ? jd[@"error"] : nil;
        CLDLog(@"promo: redeem → %ld %@", (long)status, err ?: @"");
        NSArray *badges = status == 200 && [jd[@"badges"] isKindOfClass:NSArray.class] ? jd[@"badges"] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (status == 200) done(badges ?: @[], nil);
            else done(nil, CLDPromoError(status, err));
        });
    }] resume];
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
            if (defs.count) [CLDBadgeCard showBadges:defs startingAt:0];
            if (done) done();
        });
    }];
    [p quiet:CLDL(@"Отмена") tap:nil];
    [p show];
}
