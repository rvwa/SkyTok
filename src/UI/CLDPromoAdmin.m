// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// «Промокоды» in the admin panel (2.1.59, owner: «сделай, что я там могу создавать промокоды; фейк-промокоды: скример
// конаты на весь экран, очень громкий, либо любой текст и картинка на весь экран»). The codes the server knows (GET
// /promo.json), a new one (POST /promo) — real (badges, the own-gradient right, how many times, how many days) or a joke
// (the screamer, or words and a picture) — and a code taken back (POST /promo/<code>/revoke). Server: badges-worker/promo.js.
#import "Components/CLDGlyph.h"
#import <UIKit/UIKit.h>
#import "CLDTheme.h"
#import "Components/CLDM3Table.h"
#import "CLDLoc.h"
#import "CLDRegistry.h"
#import "CLDSheet.h"
#import "CLDLogger.h"

void CLDSocialAdmin(NSString *method, NSString *path, NSDictionary *body, void (^done)(NSInteger code, id json));
void CLDSocialUploadPromoImage(UIImage *img, void (^done)(NSString *url, NSString *err));
void CLDPickPhoto(UIViewController *host, void (^done)(UIImage *img));
// 2.1.62: the server's refusals in words
static NSString *CLDPromoError(NSInteger code, id json) {
    NSString *err = [json isKindOfClass:NSDictionary.class] ? json[@"error"] : nil;
    if ([err isEqualToString:@"owner_only"]) return CLDL(@"Этот значок выдаёт только владелец. Возьми токен в боте («токен админки») и вставь его в «Токен сервера».");
    if ([err isEqualToString:@"no admin token"]) return CLDL(@"Нет токена сервера");
    if (code == 0) return CLDL(@"Нет связи с сервером");
    return [NSString stringWithFormat:@"%ld %@", (long)code, err ?: @""];
}

@interface CLDPromoAdminViewController : CLDM3List
@end

@implementation CLDPromoAdminViewController {
    NSArray<NSString *> *_codes;
    NSDictionary *_all;
    NSString *_status;
    NSSet *_picked;   // Material 3: what the new code gives, chosen, not yet confirmed
}

- (void)viewDidLoad {
    [super viewDidLoad];
    CLDTheme *t = CLDTheme.shared;
    self.title = CLDL(@"Промокоды");
    if (!self.m3) {
        self.tableView.backgroundColor = t.bg;
        self.tableView.separatorColor = t.hairline;
    }
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithImage:[UIImage cld_symbol:@"plus.circle.fill"]
                                                                              style:UIBarButtonItemStylePlain target:self action:@selector(create)];
    self.refreshControl = [UIRefreshControl new];
    if (self.m3) self.refreshControl.tintColor = [CLDTheme.shared role:CLDRolePrimary];
    [self.refreshControl addTarget:self action:@selector(load) forControlEvents:UIControlEventValueChanged];
    [self load];
}

// 23.12 (frame 31): the page of the admin's lists
- (NSString *)pageCaption { return CLDL(@"Код на бейдж или рамку"); }
- (NSArray<CLDM3Round *> *)pageButtons {
    __weak typeof(self) ws = self;
    CLDM3Round *add = [CLDM3Round glyph:@"plus" label:CLDL(@"Новый промокод") tap:^{ [ws create]; }];
    add.filled = YES;
    return @[add];
}
- (UIView *)pageBar {
    if (!_picked.count) return nil;
    __weak typeof(self) ws = self;
    return CLDM3PickBar([NSString stringWithFormat:CLDL(@"Выбрано: %lu"), (unsigned long)_picked.count],
                        CLDL(@"Отмена"), ^{ [ws picked:nil]; }, CLDL(@"Готово"), ^{ [ws pickedDone]; });
}
- (void)picked:(NSSet *)what { _picked = [what copy]; [self pageChanged]; }
- (void)pickedDone {
    NSArray *what = _picked.allObjects;
    [self picked:nil];
    if (what.count) [self askUses:@{ @"badges": what }];
}

- (void)load {
    _status = CLDL(@"загружаю…");
    [self.tableView reloadData];
    __weak typeof(self) ws = self;
    CLDSocialAdmin(@"GET", @"/promo.json", nil, ^(NSInteger code, id json) {
        typeof(self) me = ws;
        if (!me) return;
        [me.refreshControl endRefreshing];
        if (code != 200 || ![json isKindOfClass:NSDictionary.class]) {
            me->_status = code == 401 || code == 403 ? CLDL(@"нет прав: задай токен админа в «Мои бейджи»") : [NSString stringWithFormat:CLDL(@"не загрузилось (%ld)"), (long)code];
            me->_codes = @[]; me->_all = @{};
        } else {
            me->_all = json;
            me->_codes = [[(NSDictionary *)json allKeys] sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
                return [@([json[b][@"created"] doubleValue]) compare:@([json[a][@"created"] doubleValue])];
            }];
            me->_status = me->_codes.count ? nil : CLDL(@"кодов пока нет");
        }
        [me.tableView reloadData];
    });
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return 1; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return _status ? 1 : (NSInteger)_codes.count; }
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    return CLDL(@"Нажми на код — скопировать или отозвать. «+» сверху — новый код.");
}

- (NSString *)describe:(NSDictionary *)p {
    NSMutableArray *parts = [NSMutableArray array];
    NSDictionary *fake = [p[@"fake"] isKindOfClass:NSDictionary.class] ? p[@"fake"] : nil;
    if (fake) [parts addObject:[fake[@"kind"] isEqual:@"screamer"] ? CLDL(@"фейк: скример") : CLDL(@"фейк: текст")];
    else {
        NSMutableArray *names = [NSMutableArray array];
        for (NSString *b in [p[@"badges"] isKindOfClass:NSArray.class] ? p[@"badges"] : @[])
            [names addObject:[b isEqualToString:@"nickgrad"] ? CLDL(@"свой градиент") : [b hasPrefix:@"frame:"] ? [CLDL(@"рамка ") stringByAppendingString:[b substringFromIndex:6]] : ([CLDRegistry.shared badgeForID:b].title ?: b)];
        [parts addObject:names.count ? [names componentsJoinedByString:@", "] : CLDL(@"без значков")];
    }
    NSInteger uses = [p[@"uses"] integerValue], used = [p[@"used"] integerValue];
    [parts addObject:uses ? [NSString stringWithFormat:CLDL(@"%ld из %ld"), (long)used, (long)uses] : [NSString stringWithFormat:CLDL(@"%ld раз"), (long)used]];
    if ([p[@"revoked"] boolValue]) [parts addObject:CLDL(@"отозван")];
    return [parts componentsJoinedByString:@" · "];
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    CLDTheme *t = CLDTheme.shared;
    UITableViewCell *c = CLDListCell(tv, UITableViewCellStyleSubtitle, @"p");
    if (_status) {
        c.textLabel.text = _status;
        if (self.m3) ((CLDM3Cell *)c).quiet = YES; else c.textLabel.font = [t menuFontOfSize:15 weight:UIFontWeightRegular];
        c.detailTextLabel.text = nil;
        c.selectionStyle = UITableViewCellSelectionStyleNone;
        return c;
    }
    NSString *code = _codes[(NSUInteger)ip.row];
    NSDictionary *p = _all[code];
    c.textLabel.text = code;
    if (self.m3) {
        BOOL fake = [p[@"fake"] isKindOfClass:NSDictionary.class];
        CLDListSymbol(c, [p[@"revoked"] boolValue] ? @"xmark.circle" : fake ? @"exclamationmark.triangle" : @"ticket");
        c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    } else c.textLabel.font = [UIFont monospacedSystemFontOfSize:16 weight:UIFontWeightSemibold];
    c.textLabel.alpha = [p[@"revoked"] boolValue] ? 0.45 : 1;
    c.detailTextLabel.text = [self describe:p];
    c.selectionStyle = UITableViewCellSelectionStyleDefault;
    return c;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if (_status) return;
    NSString *code = _codes[(NSUInteger)ip.row];
    __weak typeof(self) ws = self;
    [CLDSheet showActionsFrom:self title:code subtitle:[self describe:_all[code]]
                      actions:@[CLDL(@"Скопировать"), CLDL(@"Отозвать"), CLDL(@"Отозвать и забрать выданное")]
                      symbols:@[@"doc.on.doc", @"xmark.circle", @"arrow.uturn.backward.circle"] destructive:2 onPick:^(NSInteger i) {
        if (i == 0) { UIPasteboard.generalPasteboard.string = code; [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess]; return; }
        CLDSocialAdmin(@"POST", [NSString stringWithFormat:@"/promo/%@/revoke", code], @{ @"takeBack": @(i == 2) }, ^(NSInteger c2, __unused id j) {
            [[UINotificationFeedbackGenerator new] notificationOccurred:c2 == 200 ? UINotificationFeedbackTypeSuccess : UINotificationFeedbackTypeError];
            [ws load];
        });
    }];
}

#pragma mark - a new code

- (void)create {
    __weak typeof(self) ws = self;
    [CLDSheet showActionsFrom:self title:CLDL(@"Новый промокод") subtitle:nil
                      actions:@[CLDL(@"Значки"), CLDL(@"Фейк: скример конаты"), CLDL(@"Фейк: текст и картинка")]
                      symbols:@[@"seal", @"exclamationmark.triangle", @"text.bubble"] destructive:-1 onPick:^(NSInteger i) {
        if (i == 0) [ws pickBadges];
        else if (i == 1) [ws askUses:@{ @"fake": @{ @"kind": @"screamer" } }];
        else [ws askText];
    }];
}

- (void)pickBadges {
    NSMutableArray<NSString *> *ids = [NSMutableArray array], *names = [NSMutableArray array];
    for (NSString *b in CLDRegistry.shared.catalogIDs) {
        if ([b isEqualToString:@"owner"]) continue;
        [ids addObject:b];
        [names addObject:[CLDRegistry.shared badgeForID:b].title ?: b];
    }
    [ids addObject:@"nickgrad"];
    [names addObject:CLDL(@"Свой градиент ника (право)")];
    // 2.1.61: a code can give a frame too (the server puts it in the entry's "frames")
    for (NSArray *f in @[@[@"catears", CLDL(@"Кошачьи ушки")], @[@"catears2", CLDL(@"Кошачьи ушки · тёмные")],
                         @[@"tilkayo", CLDL(@"Тилькайо-коната")], @[@"lace", CLDL(@"Кружево")], @[@"patpat", @"Pat-Pat"]]) {
        [ids addObject:[@"frame:" stringByAppendingString:f[0]]];
        [names addObject:[NSString stringWithFormat:CLDL(@"Рамка «%@»"), f[1]]];
    }
    NSMutableArray *states = [NSMutableArray array];
    for (NSUInteger i = 0; i < ids.count; i++) [states addObject:@NO];
    NSMutableSet *picked = [NSMutableSet set];
    __weak typeof(self) ws = self;
    [CLDSheet showSwitchListFrom:self title:CLDL(@"Что даёт код") subtitle:CLDL(@"отметь значки, потом «Готово»")
                           items:names states:states emptyText:nil onToggle:^(NSInteger i, BOOL on) {
        if (on) [picked addObject:ids[(NSUInteger)i]]; else [picked removeObject:ids[(NSUInteger)i]];
        if (ws.m3) [ws picked:picked];   // «Готово» is on the bar at the page's foot
    }];
    if (self.m3) return;
    // the switch list closes by itself; the next step asks once it is gone
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        ws.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:CLDL(@"Готово") style:UIBarButtonItemStyleDone target:nil action:nil];
        ws.navigationItem.leftBarButtonItem.primaryAction = [UIAction actionWithTitle:CLDL(@"Готово") image:nil identifier:nil handler:^(__unused UIAction *a) {
            ws.navigationItem.leftBarButtonItem = nil;
            if (!picked.count) return;
            [ws askUses:@{ @"badges": picked.allObjects }];
        }];
    });
}

- (void)askText {
    __weak typeof(self) ws = self;
    [CLDSheet showTextFieldFrom:self title:CLDL(@"Текст на весь экран") placeholder:CLDL(@"до 300 символов") text:nil onDone:^(NSString *text) {
        NSString *tx = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!tx.length) return;
        if (tx.length > 300) tx = [tx substringToIndex:300];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            // 2.1.62: the picture from the gallery (uploaded), by a link, or none
            [CLDSheet showActionsFrom:ws title:CLDL(@"Картинка") subtitle:nil actions:@[CLDL(@"Из галереи"), CLDL(@"По ссылке"), CLDL(@"Без картинки")]
                              symbols:@[@"photo", @"link", @"text.alignleft"] destructive:-1 onPick:^(NSInteger k) {
                NSMutableDictionary *fake = [@{ @"kind": @"text", @"text": tx } mutableCopy];
                if (k == 0) {
                    CLDPickPhoto(ws, ^(UIImage *img) {
                        if (!img) return;
                        CLDSocialUploadPromoImage(img, ^(NSString *url, NSString *err) {
                            if (!url) { [CLDSheet showActionsFrom:ws title:CLDL(@"Не получилось") subtitle:err actions:@[CLDL(@"Ок")] symbols:@[@"xmark"] destructive:-1 onPick:^(__unused NSInteger q) {}]; return; }
                            fake[@"img"] = url;
                            [ws askUses:@{ @"fake": fake }];
                        });
                    });
                } else if (k == 1) {
                    [CLDSheet showTextFieldFrom:ws title:CLDL(@"Картинка (https-ссылка)") placeholder:@"https://…" text:nil onDone:^(NSString *img) {
                        NSString *u = [img stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
                        if ([u hasPrefix:@"https://"]) fake[@"img"] = u;
                        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [ws askUses:@{ @"fake": fake }]; });
                    }];
                } else [ws askUses:@{ @"fake": fake }];
            }];
        });
    }];
}

- (void)askUses:(NSDictionary *)what {
    __weak typeof(self) ws = self;
    if (what[@"_uses"]) {   // a number typed by hand: straight to the server
        NSMutableDictionary *body = [what mutableCopy];
        body[@"uses"] = what[@"_uses"];
        [body removeObjectForKey:@"_uses"];
        [self createCode:body];
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        // 2.1.62 (owner: «дай выставление кастом кол-во активаций»): any number, typed
        [CLDSheet showOptionsFrom:ws title:CLDL(@"Сколько активаций") options:@[@"1", @"5", @"10", @"50", @"100", CLDL(@"Своё число…"), CLDL(@"без ограничения")] swatches:nil selected:0 onPick:^(NSInteger i) {
            if (i == 5) {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    [CLDSheet showTextFieldFrom:ws title:CLDL(@"Сколько активаций") placeholder:CLDL(@"число, например 250") text:nil onDone:^(NSString *t) {
                        NSInteger n = [[t stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] integerValue];
                        if (n < 1 || n > 1000000) return;
                        NSMutableDictionary *w2 = [what mutableCopy];
                        w2[@"_uses"] = @(n);
                        [ws askUses:w2];
                    }];
                });
                return;
            }
            NSArray *n = @[@1, @5, @10, @50, @100, @0, @0];
            NSMutableDictionary *body = [what mutableCopy];
            body[@"uses"] = n[(NSUInteger)i];
            [ws createCode:body];
        }];
    });
}
- (void)createCode:(NSMutableDictionary *)body {
    __weak typeof(self) ws = self;
    {
        {
            if (!body[@"uses"]) body[@"uses"] = @1;
            body[@"promoBadge"] = NSNull.null;
            body[@"note"] = @"mod";
            CLDSocialAdmin(@"POST", @"/promo", body, ^(NSInteger code, id json) {
                NSString *c = [json isKindOfClass:NSDictionary.class] && [json[@"code"] isKindOfClass:NSString.class] ? json[@"code"] : nil;
                if (code == 200 && c) {
                    UIPasteboard.generalPasteboard.string = c;
                    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
                    [CLDSheet showActionsFrom:ws title:c subtitle:CLDL(@"Код создан и скопирован.") actions:@[CLDL(@"Понятно")] symbols:@[@"checkmark"] destructive:-1 onPick:^(__unused NSInteger k) {}];
                } else {
                    [CLDSheet showActionsFrom:ws title:CLDL(@"Не получилось") subtitle:CLDPromoError(code, json) actions:@[CLDL(@"Ок")] symbols:@[@"xmark"] destructive:-1 onPick:^(__unused NSInteger k) {}];
                }
                [ws load];
            });
        }
    }
}
@end

UIViewController *CLDPromoAdminController(void) { return CLDM3Paged([CLDPromoAdminViewController new]); }
