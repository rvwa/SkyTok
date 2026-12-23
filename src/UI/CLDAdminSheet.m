// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// CLDAdminSheet — the admin's sheet for one account (2.1.136, owner 11.12, Saved 320566: «интерфейс админ меню сделай
// как в эталоне, просмотр бейджей, промокоды создавать, всё 1в1»). Laid out like the reference's admin sheet: who it is
// under the title, every badge this admin may give as a choice with a tick (a tap gives or takes it and the sheet comes
// back with the new state), the mark with its reason, the nick gradient as an access, then copying the id. What the
// reference has no room for (frames, custom badges, the binding) stays on the full page, one row away; the promo codes
// are a row of their own for the owner.
#import <UIKit/UIKit.h>
#import "CLDPanel.h"
#import "CLDRegistry.h"
#import "CLDLoc.h"
#import "CLDTheme.h"
#import "CLDHostTheme.h"

NSDictionary *CLDSocialRec(NSString *uid);
BOOL CLDSocialRecIsBad(NSDictionary *rec);
void CLDSocialSetRec(NSString *uid, BOOL on, NSString *reason, void (^done)(BOOL ok, NSString *msg));
void CLDSocialSetRecKind(NSString *uid, BOOL on, NSString *reason, BOOL bad, void (^done)(BOOL ok, NSString *msg));
UIViewController *CLDPromoAdminController(void);
UIViewController *CLDAdminUserPage(NSString *uid, NSString *name, void (^changed)(void));
void CLDAdminSheetOpen(NSString *uid, NSString *name, UIViewController *host, void (^changed)(void));
void CLDAdminSkyIDOfUID(NSString *uid, UIViewController *host, void (^changed)(void));   // CLDAdminSkyID.m

// The sheet again once the last one has gone, with what changed.
static void CLDAdminAgain(NSString *uid, NSString *name, UIViewController *host, void (^changed)(void)) {
    if (changed) changed();
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        CLDAdminSheetOpen(uid, name, host, changed);
    });
}

static void CLDAdminFailed(NSString *msg) {
    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeError];
    [[[[CLDPanel withTitle:CLDL(@"Не получилось")] text:msg.length ? msg : CLDL(@"Сервер не ответил. Попробуй ещё раз.")]
        quiet:CLDL(@"Закрыть") tap:nil] show];
}

// A mark needs a reason: asked for, then set (as in the reference: one field and «Подтвердить»).
static void CLDAdminReason(NSString *uid, NSString *name, BOOL bad, UIViewController *host, void (^changed)(void)) {
    CLDPanel *p = [CLDPanel withTitle:bad ? CLDL(@"Не рекомендуемый") : CLDL(@"Рекомендуемый")];   // 19.12: the reference's words
    NSDictionary *cur = CLDSocialRec(uid);
    NSString *was = [cur[@"reason"] isKindOfClass:NSString.class] ? cur[@"reason"] : nil;
    UITextField *why = [p field:CLDL(@"Причина") text:was];
    [p primary:CLDL(@"Подтвердить") keepOpen:NO tap:^{
        NSString *reason = [why.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        CLDSocialSetRecKind(uid, YES, reason, bad, ^(BOOL ok, NSString *msg) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (!ok) { CLDAdminFailed(msg); return; }
                [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
                CLDAdminAgain(uid, name, host, changed);
            });
        });
    }];
    [p quiet:CLDL(@"Отмена") tap:nil];
    [p show];
}

// The account at the top of the sheet: picture (or its first letter), name, @handle, and the id in small type under them.
static UIView *CLDAdminAccountHead(NSString *uid, NSString *name) {
    CLDTheme *t = CLDTheme.shared;
    CLDRegistry *reg = CLDRegistry.shared;
    NSDictionary *seen = [reg.lastViewed[@"uid"] isEqual:uid] ? reg.lastViewed : nil;
    NSString *handle = name.length ? name : ([seen[@"name"] isKindOfClass:NSString.class] ? seen[@"name"] : [reg nameForUID:uid]);
    NSString *nick = [seen[@"nick"] isKindOfClass:NSString.class] ? seen[@"nick"] : [reg nickForUID:uid];
    UIView *v = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 64)];
    UIImageView *pic = [[UIImageView alloc] initWithFrame:CGRectMake(0, 8, 48, 48)];
    pic.layer.cornerRadius = 24;
    pic.layer.cornerCurve = kCACornerCurveContinuous;
    pic.clipsToBounds = YES;
    pic.contentMode = UIViewContentModeScaleAspectFill;
    pic.backgroundColor = t.accentPillBg;
    UILabel *letter = [[UILabel alloc] initWithFrame:pic.bounds];
    NSString *first = (nick.length ? nick : handle.length ? handle : @"?");
    letter.text = [[first substringToIndex:[first rangeOfComposedCharacterSequenceAtIndex:0].length] uppercaseString];
    letter.textAlignment = NSTextAlignmentCenter;
    letter.font = [UIFont systemFontOfSize:20 weight:UIFontWeightBold];
    letter.textColor = [t inkOn:t.accentPillBg];
    [pic addSubview:letter];
    [v addSubview:pic];
    NSString *au = [reg avatarURLForUID:uid];
    NSURL *url = au ? [NSURL URLWithString:au] : nil;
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
    NSString *top = nick.length ? nick : (handle.length ? [@"@" stringByAppendingString:handle] : CLDL(@"Аккаунт"));
    [words addArrangedSubview:line(top, [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold], t.textPrimary)];
    if (nick.length && handle.length) [words addArrangedSubview:line([@"@" stringByAppendingString:handle], [UIFont systemFontOfSize:14], t.textMuted)];
    [words addArrangedSubview:line([@"ID " stringByAppendingString:uid], [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightRegular], t.textMuted)];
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

void CLDAdminSheetOpen(NSString *uid, NSString *name, UIViewController *host, void (^changed)(void)) {
    if (!uid.length) return;
    CLDRegistry *reg = CLDRegistry.shared;
    NSMutableSet<NSString *> *held = [NSMutableSet set];
    for (CLDBadgeDef *d in [reg badgeDefsForUID:uid]) if (d.bid) [held addObject:d.bid];

    CLDPanel *p = [CLDPanel withTitle:CLDL(@"Админка")];
    // 19.12 (owner, Saved 332512: «вместо айди должен показываться аккаунт, ник, и как обычно всё, но айди тоже, снизу»):
    // the account first — its picture, its name, @handle — and the id under them
    [p view:CLDAdminAccountHead(uid, name) height:64];

    // Badges: the ones the account has first, then the rest, each a choice with a tick.
    NSMutableArray<NSString *> *has = [NSMutableArray array], *rest = [NSMutableArray array];
    for (NSString *bid in reg.catalogIDs) {
        if (![reg canGrant:bid]) continue;
        [([held containsObject:bid] ? has : rest) addObject:bid];
    }
    [p section:CLDL(@"Значки")];
    for (NSString *bid in [has arrayByAddingObjectsFromArray:rest]) {
        CLDBadgeDef *d = [reg badgeForID:bid];
        BOOL on = [held containsObject:bid];
        NSString *title = d.title.length ? d.title : bid;
        [p option:title chosen:on stay:NO tap:^{
            if ([bid isEqualToString:@"idea"] && !on) {   // given with the feature's name, as on the full page
                CLDPanel *f = [CLDPanel withTitle:CLDL(@"Название фишки")];
                UITextField *t = [f field:CLDL(@"например: Папки чатов") text:nil];
                [f primary:CLDL(@"Выдать") keepOpen:NO tap:^{
                    NSString *n = [t.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
                    if (n.length) [reg setBadge:@"idea" granted:YES forUID:uid name:name nick:nil note:n];
                    CLDAdminAgain(uid, name, host, changed);
                }];
                [f quiet:CLDL(@"Отмена") tap:^{ CLDAdminAgain(uid, name, host, changed); }];
                [f show];
                return;
            }
            if (![reg setBadge:bid granted:!on forUID:uid name:name nick:nil]) { CLDAdminFailed(nil); return; }
            CLDAdminAgain(uid, name, host, changed);
        }];
    }

    // The mark.
    NSDictionary *rec = CLDSocialRec(uid);
    BOOL marked = rec != nil, bad = marked && CLDSocialRecIsBad(rec);
    [p section:CLDL(@"Пометка")];
    [p option:CLDL(@"Рекомендуемый") chosen:marked && !bad stay:NO tap:^{ CLDAdminReason(uid, name, NO, host, changed); }];
    [p option:CLDL(@"Не рекомендуемый") chosen:bad stay:NO tap:^{ CLDAdminReason(uid, name, YES, host, changed); }];
    [p option:CLDL(@"Без пометки") chosen:!marked stay:NO tap:^{
        if (!marked) { CLDAdminAgain(uid, name, host, nil); return; }
        CLDSocialSetRec(uid, NO, nil, ^(BOOL ok, NSString *msg) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (!ok) { CLDAdminFailed(msg); return; }
                CLDAdminAgain(uid, name, host, changed);
            });
        });
    }];

    // Accesses: the nick gradient without a badge.
    [p section:CLDL(@"Доступы")];
    BOOL grad = [held containsObject:@"nickgrad"];
    [p option:CLDL(@"Градиент ника") chosen:grad stay:NO tap:^{
        if (![reg setBadge:@"nickgrad" granted:!grad forUID:uid name:name nick:nil]) { CLDAdminFailed(nil); return; }
        CLDAdminAgain(uid, name, host, changed);
    }];

    [p section:nil];
    // 22.12 (owner, Saved 335645: the SkyID is the main ID): the SkyID this TikTok is linked to, with all its TikToks
    [p item:@"person.text.rectangle" title:CLDL(@"SkyID этого аккаунта") detail:nil tap:^{ CLDAdminSkyIDOfUID(uid, host, changed); }];
    [p item:@"doc.on.doc" title:CLDL(@"Скопировать ID") detail:uid tap:^{
        UIPasteboard.generalPasteboard.string = uid;
        [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
    }];
    UINavigationController *nav = host.navigationController ?: ([host isKindOfClass:UINavigationController.class] ? (id)host : nil);
    if (nav) {
        [p item:@"slider.horizontal.3" title:CLDL(@"Рамки и свои значки") detail:nil tap:^{
            [nav pushViewController:CLDAdminUserPage(uid, name, changed) animated:YES];
        }];
        if (reg.canCreateCustom)
            [p item:@"ticket" title:CLDL(@"Промокоды") detail:nil tap:^{ [nav pushViewController:CLDPromoAdminController() animated:YES]; }];
    }
    [p quiet:CLDL(@"Закрыть") tap:nil];
    [p show];
}
