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
#import "CLDHostTheme.h"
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

NSString *CLDNickFontName(NSString *fid);   // CLDNickFont.m
static NSArray<NSArray<NSString *> *> *CLDPromoFrames(void) {
    return @[@[@"catears", CLDL(@"Кошачьи ушки")], @[@"catears2", CLDL(@"Кошачьи ушки · тёмные")],
             @[@"tilkayo", CLDL(@"Тилькайо-коната")], @[@"lace", CLDL(@"Кружево")], @[@"patpat", @"Pat-Pat"]];
}

// The two round buttons of a code's card (25.12, the owner's picture 338229): copy, on or off.
@interface CLDPromoKeys : UIView
@property (nonatomic, copy) void (^onCopy)(void), (^onSwitch)(void);
- (void)setWorks:(BOOL)on;
@end
@implementation CLDPromoKeys {
    CLDM3Round *_copy, *_power;
    NSInteger _told;
}
- (instancetype)init {
    if (!(self = [super initWithFrame:CGRectMake(0, 0, 44 * 2 + 7, 44)])) return nil;
    __weak CLDPromoKeys *ws = self;
    _copy = [CLDM3Round glyph:@"doc.on.doc" label:CLDL(@"Скопировать") tap:^{ if (ws.onCopy) ws.onCopy(); [ws copied]; }];
    _power = [CLDM3Round glyph:@"switch.2" label:nil tap:^{ if (ws.onSwitch) ws.onSwitch(); }];
    for (CLDM3Round *b in @[_copy, _power]) {
        b.side = 44;
        b.reach = UIEdgeInsetsMake(6, 3, 6, 3);
        b.onCard = YES;
        [self addSubview:b];
    }
    _copy.center = CGPointMake(22, 22);
    _power.center = CGPointMake(44 + 7 + 22, 22);
    return self;
}
- (void)copied {
    NSInteger n = ++_told;
    [_copy setPicture:[UIImage cld_glyph:@"checkmark" box:24] label:CLDL(@"Скопировано")];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, CLDL(@"Скопировано"));
    __weak CLDPromoKeys *ws = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        CLDPromoKeys *me = ws;
        if (me && me->_told == n) [me->_copy setPicture:[UIImage cld_glyph:@"doc.on.doc" box:24] label:CLDL(@"Скопировать")];
    });
}
- (void)setWorks:(BOOL)on {
    static UIImage *yes, *no;
    if (!yes) { yes = [UIImage cld_glyph:@"switch.2" box:24]; no = [yes imageWithHorizontallyFlippedOrientation]; }
    [_power setPicture:on ? yes : no label:on ? CLDL(@"Выключить") : CLDL(@"Включить")];
}
@end

@interface CLDPromoAdminViewController : CLDM3List
@end

@implementation CLDPromoAdminViewController {
    NSArray<NSString *> *_codes;
    NSMutableDictionary *_all;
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
    return @[[CLDM3Round glyph:@"arrow.clockwise" label:CLDL(@"Обновить") tap:^{ [ws load]; }]];
}
- (BOOL)pageLoudHeads { return YES; }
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
    if (!_codes.count) {
        _status = CLDL(@"загружаю…");
        [self.tableView reloadData];
    }
    __weak typeof(self) ws = self;
    CLDSocialAdmin(@"GET", @"/promo.json", nil, ^(NSInteger code, id json) {
        typeof(self) me = ws;
        if (!me) return;
        [me.refreshControl endRefreshing];
        if (code != 200 || ![json isKindOfClass:NSDictionary.class]) {
            me->_status = code == 401 || code == 403 ? CLDL(@"нет прав: задай токен админа в «Мои бейджи»") : [NSString stringWithFormat:CLDL(@"не загрузилось (%ld)"), (long)code];
            me->_codes = @[]; me->_all = [NSMutableDictionary dictionary];
        } else {
            me->_all = [json mutableCopy];
            me->_codes = [[(NSDictionary *)json allKeys] sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
                return [@([json[b][@"created"] doubleValue]) compare:@([json[a][@"created"] doubleValue])];
            }];
            me->_status = me->_codes.count ? nil : CLDL(@"кодов пока нет");
        }
        [me.tableView reloadData];
    });
}

// Material 3 (25.12, owner, Saved 338250: «так примерно должен выглядеть интерфейс промокодов»): what a new code may be, then
// the codes there are. The other designs keep their list with «+» in the bar.
- (BOOL)making:(NSInteger)s { return self.m3 && s == 0; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return self.m3 ? 2 : 1; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    if ([self making:s]) return (NSInteger)[self kinds].count;
    return _status ? 1 : (NSInteger)_codes.count;
}
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s {
    return !self.m3 ? nil : s == 0 ? CLDL(@"Новый промокод") : CLDL(@"Твои коды");
}
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    if (!self.m3) return CLDL(@"Нажми на код — скопировать или отозвать. «+» сверху — новый код.");
    return s == 0 || _status ? nil : CLDL(@"Нажми на код, чтобы забрать всё, что он выдал.");
}

- (NSString *)nameOf:(NSString *)b {
    if ([b isEqualToString:@"nickgrad"]) return CLDL(@"свой градиент");
    if ([b hasPrefix:@"frame:"]) {
        NSString *f = [b substringFromIndex:6];
        for (NSArray *k in CLDPromoFrames()) if ([k[0] isEqualToString:f]) { f = k[1]; break; }
        return [CLDL(@"рамка ") stringByAppendingString:f];
    }
    if ([b isEqualToString:@"font:all"]) return CLDL(@"все шрифты ника");
    if ([b hasPrefix:@"font:"]) return [CLDL(@"шрифт ") stringByAppendingString:CLDNickFontName([b substringFromIndex:5]) ?: [b substringFromIndex:5]];
    return [CLDRegistry.shared badgeForID:b].title ?: b;
}
- (NSArray<NSString *> *)gives:(NSDictionary *)p {
    NSDictionary *fake = [p[@"fake"] isKindOfClass:NSDictionary.class] ? p[@"fake"] : nil;
    if (fake) return @[[fake[@"kind"] isEqual:@"screamer"] ? CLDL(@"фейк: скример") : CLDL(@"фейк: текст")];
    NSMutableOrderedSet<NSString *> *names = [NSMutableOrderedSet orderedSet];
    NSMutableArray<NSDictionary *> *steps = [NSMutableArray arrayWithObject:p];
    if ([p[@"plan"] isKindOfClass:NSArray.class]) [steps addObjectsFromArray:p[@"plan"]];   // a code that gives by turn
    for (NSDictionary *st in steps) {
        if (![st isKindOfClass:NSDictionary.class]) continue;
        for (NSString *b in [st[@"badges"] isKindOfClass:NSArray.class] ? st[@"badges"] : @[]) if ([b isKindOfClass:NSString.class]) [names addObject:[self nameOf:b]];
        if ([st[@"promoBadge"] isKindOfClass:NSString.class]) [names addObject:[self nameOf:st[@"promoBadge"]]];
    }
    return names.count ? names.array : @[CLDL(@"без значков")];
}
- (NSString *)used:(NSDictionary *)p {
    NSInteger uses = [p[@"uses"] integerValue], used = [p[@"used"] integerValue];
    return uses ? [NSString stringWithFormat:CLDL(@"%ld из %ld"), (long)used, (long)uses] : [NSString stringWithFormat:CLDL(@"%ld раз"), (long)used];
}
- (NSString *)until:(NSDictionary *)p {
    if (![p[@"until"] isKindOfClass:NSNumber.class]) return nil;
    NSString *day = [NSDateFormatter localizedStringFromDate:[NSDate dateWithTimeIntervalSince1970:[p[@"until"] doubleValue]]
                                                   dateStyle:NSDateFormatterMediumStyle timeStyle:NSDateFormatterNoStyle];
    return [NSString stringWithFormat:CLDL(@"до %@"), day];
}
- (NSString *)describe:(NSDictionary *)p {
    NSMutableArray *parts = [NSMutableArray arrayWithObjects:[[self gives:p] componentsJoinedByString:@", "], [self used:p], nil];
    NSString *until = [self until:p];
    if (until) [parts addObject:until];
    if ([p[@"revoked"] boolValue]) [parts addObject:CLDL(@"выключен")];
    return [parts componentsJoinedByString:@" · "];
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    CLDTheme *t = CLDTheme.shared;
    if ([self making:ip.section]) {
        NSArray *k = [self kinds][(NSUInteger)ip.row];
        UITableViewCell *c = CLDListCell(tv, UITableViewCellStyleSubtitle, @"new");
        c.textLabel.text = k[1];
        CLDListSymbol(c, k[0]);
        c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return c;
    }
    if (_status) {
        UITableViewCell *c = CLDListCell(tv, UITableViewCellStyleSubtitle, @"words");
        c.textLabel.text = _status;
        if (self.m3) ((CLDM3Cell *)c).quiet = YES; else c.textLabel.font = [t menuFontOfSize:15 weight:UIFontWeightRegular];
        c.detailTextLabel.text = nil;
        c.selectionStyle = UITableViewCellSelectionStyleNone;
        return c;
    }
    UITableViewCell *c = CLDListCell(tv, UITableViewCellStyleSubtitle, @"p");
    NSString *code = _codes[(NSUInteger)ip.row];
    NSDictionary *p = _all[code];
    if (self.m3) { [self dress:(CLDM3Cell *)c code:code]; return c; }
    c.textLabel.text = code;
    c.textLabel.font = [UIFont monospacedSystemFontOfSize:16 weight:UIFontWeightSemibold];
    c.textLabel.alpha = [p[@"revoked"] boolValue] ? 0.45 : 1;
    c.detailTextLabel.text = [self describe:p];
    c.selectionStyle = UITableViewCellSelectionStyleDefault;
    return c;
}
- (void)dress:(CLDM3Cell *)c code:(NSString *)code {
    NSDictionary *p = _all[code];
    BOOL off = [p[@"revoked"] boolValue];
    c.textLabel.text = code;
    c.textLabel.font = [CLDTheme.shared m3FontOfSize:17 wght:700];
    c.textLabel.numberOfLines = 1;
    c.textLabel.adjustsFontSizeToFitWidth = YES;
    c.textLabel.minimumScaleFactor = 0.7;
    c.textLabel.alpha = off ? 0.6 : 1;
    NSMutableArray *chips = [NSMutableArray array];
    for (NSString *g in [self gives:p]) [chips addObject:@[g, @NO]];
    [chips addObject:@[[self used:p], @(!off)]];
    NSString *until = [self until:p];
    if (until) [chips addObject:@[until, @NO]];
    if (off) [chips addObject:@[CLDL(@"выключен"), @NO]];
    c.chips = chips;
    CLDPromoKeys *keys = [c.accessoryView isKindOfClass:CLDPromoKeys.class] ? (CLDPromoKeys *)c.accessoryView : nil;
    if (!keys) c.accessoryView = keys = [CLDPromoKeys new];
    __weak typeof(self) ws = self;
    keys.onCopy = ^{ UIPasteboard.generalPasteboard.string = code; };
    keys.onSwitch = ^{ [ws turn:code]; };
    [keys setWorks:!off];
    // the card is one element for VoiceOver; its buttons are its actions
    c.accessibilityCustomActions = @[
        [[UIAccessibilityCustomAction alloc] initWithName:CLDL(@"Скопировать") actionHandler:^BOOL(__unused UIAccessibilityCustomAction *a) {
            UIPasteboard.generalPasteboard.string = code; return YES; }],
        [[UIAccessibilityCustomAction alloc] initWithName:off ? CLDL(@"Включить") : CLDL(@"Выключить") actionHandler:^BOOL(__unused UIAccessibilityCustomAction *a) {
            [ws turn:code]; return YES; }]];
    [(id<CLDRethemed>)c cldRetheme];
}

// On or off: the card answers at once and goes back if the server refuses.
- (void)show:(NSString *)code off:(BOOL)off {
    if (![_all[code] isKindOfClass:NSDictionary.class]) return;
    NSMutableDictionary *p = [_all[code] mutableCopy];
    p[@"revoked"] = @(off);
    _all[code] = p;
    NSUInteger row = [_codes indexOfObject:code];
    if (row == NSNotFound || _status) return;
    NSIndexPath *ip = [NSIndexPath indexPathForRow:(NSInteger)row inSection:self.m3 ? 1 : 0];
    UITableViewCell *c = [self.tableView cellForRowAtIndexPath:ip];
    if (!self.m3) { if (c) [self.tableView reloadRowsAtIndexPaths:@[ip] withRowAnimation:UITableViewRowAnimationNone]; return; }
    if (![c isKindOfClass:CLDM3Cell.class]) return;
    [self dress:(CLDM3Cell *)c code:code];
    [self.tableView performBatchUpdates:nil completion:nil];   // a chip more may be a line more
}
- (void)turn:(NSString *)code {
    BOOL off = ![_all[code][@"revoked"] boolValue];
    [self show:code off:off];
    __weak typeof(self) ws = self;
    CLDSocialAdmin(@"POST", [NSString stringWithFormat:@"/promo/%@/%@", code, off ? @"revoke" : @"enable"], @{}, ^(NSInteger got, id json) {
        [[UINotificationFeedbackGenerator new] notificationOccurred:got == 200 ? UINotificationFeedbackTypeSuccess : UINotificationFeedbackTypeError];
        if (got == 200) return;
        [ws show:code off:!off];
        [CLDSheet showActionsFrom:ws title:CLDL(@"Не получилось") subtitle:CLDPromoError(got, json) actions:@[CLDL(@"Ок")] symbols:@[@"xmark"] destructive:-1
                           onPick:^(__unused NSInteger k) {}];
    });
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if ([self making:ip.section]) { [self make:ip.row]; return; }
    if (_status) return;
    NSString *code = _codes[(NSUInteger)ip.row];
    BOOL off = [_all[code][@"revoked"] boolValue];
    __weak typeof(self) ws = self;
    [CLDSheet showActionsFrom:self title:code subtitle:[self describe:_all[code]]
                      actions:@[CLDL(@"Скопировать"), off ? CLDL(@"Включить") : CLDL(@"Выключить"), CLDL(@"Отозвать и забрать выданное")]
                      symbols:@[@"doc.on.doc", @"switch.2", @"arrow.uturn.backward.circle"] destructive:2 onPick:^(NSInteger i) {
        if (i == 0) { UIPasteboard.generalPasteboard.string = code; [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess]; return; }
        if (i == 1) { [ws turn:code]; return; }
        CLDSocialAdmin(@"POST", [NSString stringWithFormat:@"/promo/%@/revoke", code], @{ @"takeBack": @YES }, ^(NSInteger c2, __unused id j) {
            [[UINotificationFeedbackGenerator new] notificationOccurred:c2 == 200 ? UINotificationFeedbackTypeSuccess : UINotificationFeedbackTypeError];
            [ws load];
        });
    }];
}

#pragma mark - a new code

- (NSArray<NSArray<NSString *> *> *)kinds {
    return @[@[@"seal", CLDL(@"Значки и рамки")], @[@"exclamationmark.triangle", CLDL(@"Фейк: скример конаты")], @[@"text.bubble", CLDL(@"Фейк: текст и картинка")]];
}
- (void)create {
    __weak typeof(self) ws = self;
    NSArray *kinds = [self kinds];
    [CLDSheet showActionsFrom:self title:CLDL(@"Новый промокод") subtitle:nil actions:[kinds valueForKey:@"lastObject"] symbols:[kinds valueForKey:@"firstObject"]
                  destructive:-1 onPick:^(NSInteger i) { [ws make:i]; }];
}
- (void)make:(NSInteger)kind {
    if (kind == 0) [self pickBadges];
    else if (kind == 1) [self askUses:@{ @"fake": @{ @"kind": @"screamer" } }];
    else [self askText];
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
    for (NSArray *f in CLDPromoFrames()) {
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
