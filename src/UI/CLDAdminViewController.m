// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "Components/CLDTouch.h"
#import "Components/CLDGlyph.h"
#import "Components/CLDRowView.h"
#import "CLDAdminViewController.h"
#import "CLDRegistry.h"
#import "CLDBadgeView.h"
#import "CLDTheme.h"
#import "CLDMenuFont.h"
#import "CLDSheet.h"
#import "CLDLoc.h"
#import "CLDSettings.h"

NSDictionary *CLDSocialRec(NSString *uid);
NSArray<NSString *> *CLDSocialRecUIDs(void);
void CLDSocialSetRec(NSString *uid, BOOL on, NSString *reason, void (^done)(BOOL ok, NSString *msg));
void CLDPickPhoto(UIViewController *host, void (^done)(UIImage *img));
void CLDAdminFind(UIViewController *host, void (^changed)(void));   // CLDAdminSkyID.m

static NSString * const kRecFilter = @"_rec";

typedef NS_ENUM(NSInteger, CLDAdminSort) { CLDAdminSortRecent = 0, CLDAdminSortName, CLDAdminSortBadges };

// «3 дн.» / «5 мин.» — how long ago.
static NSString *CLDAgo(NSDate *d) {
    if (!d) return nil;
    NSTimeInterval s = MAX(0, -d.timeIntervalSinceNow);
    if (s < 3600) return [NSString stringWithFormat:CLDL(@"%ld мин."), (long)MAX(1, s / 60)];
    if (s < 86400) return [NSString stringWithFormat:CLDL(@"%ld ч."), (long)(s / 3600)];
    if (s < 86400 * 60) return [NSString stringWithFormat:CLDL(@"%ld дн."), (long)(s / 86400)];
    return [NSString stringWithFormat:CLDL(@"%ld мес."), (long)(s / (86400 * 30))];
}

// A round picture with the person's first letter, coloured from the uid.
static UIImage *CLDInitialImage(NSString *text, NSString *uid) {
    static NSCache *cache;
    if (!cache) cache = CLDCacheOf(120);
    NSString *key = [NSString stringWithFormat:@"%@|%@", text, uid];
    UIImage *hit = [cache objectForKey:key];
    if (hit) return hit;
    NSUInteger h = uid.hash;
    UIColor *c = [UIColor colorWithHue:(h % 360) / 360.0 saturation:0.45 brightness:0.85 alpha:1];
    NSString *letter = text.length ? [[text substringToIndex:[text rangeOfComposedCharacterSequenceAtIndex:0].length] uppercaseString] : @"?";
    CGFloat side = 40;
    UIImage *img = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(side, side)] imageWithActions:^(UIGraphicsImageRendererContext *rc) {
        [c setFill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(0, 0, side, side)] fill];
        NSDictionary *a = @{ NSFontAttributeName: [UIFont systemFontOfSize:18 weight:UIFontWeightBold], NSForegroundColorAttributeName: UIColor.whiteColor };
        CGSize s = [letter sizeWithAttributes:a];
        [letter drawAtPoint:CGPointMake((side - s.width) / 2, (side - s.height) / 2) withAttributes:a];
    }];
    [cache setObject:img forKey:key];
    return img;
}

#pragma mark - A person's page

void CLDSocialAdminEditCustom(NSString *uid, NSString *cid, NSString *title, NSString *desc, NSData *png, void (^done)(BOOL ok, NSString *msg));
void CLDSocialResetBinding(NSString *uid, void (^done)(BOOL ok, NSString *msg));

@interface CLDAdminUserViewController : CLDM3List
@property (nonatomic, copy) NSString *uid;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) void (^changed)(void);
@end

BOOL CLDSocialRecIsBad(NSDictionary *rec);
void CLDSocialSetRecKind(NSString *uid, BOOL on, NSString *reason, BOOL bad, void (^done)(BOOL ok, NSString *msg));
@implementation CLDAdminUserViewController {
    NSArray<NSString *> *_grantable;   // catalog badges this account may toggle (2.1.54: the held ones first, filtered)
    NSArray<CLDBadgeDef *> *_customs;
    NSString *_filter;
}
// 2.1.54 (owner: «админ-панель сделай удобнее, рассчитанную на большое количество бейджей»): the held badges come first, a
// search over the badges at the top, and the frames and the own-gradient right as switches (section 4).
static NSArray<NSArray<NSString *> *> *CLDAdminExtras(void) {
    return @[@[@"frame:catears", CLDL(@"Рамка «Кошачьи ушки»")], @[@"frame:catears2", CLDL(@"Рамка «Кошачьи ушки · тёмные»")],
             @[@"frame:tilkayo", CLDL(@"Рамка «Тилькайо-коната»")],
             @[@"frame:lace", CLDL(@"Рамка «Кружево»")], @[@"frame:patpat", CLDL(@"Рамка «Pat-Pat»")], @[@"nickgrad", CLDL(@"Свой градиент ника без значка")]];
}
- (void)searchBar:(UISearchBar *)sb textDidChange:(NSString *)text { _filter = text; [self reload]; }

- (void)viewDidLoad {
    [super viewDidLoad];
    CLDTheme *t = CLDTheme.shared;
    self.title = self.name ? [@"@" stringByAppendingString:self.name] : self.uid;
    if (self.m3) { [self reload]; return; }
    self.tableView.backgroundColor = t.bg;
    self.tableView.separatorColor = t.hairline;
    UISearchBar *sb = [[UISearchBar alloc] initWithFrame:CGRectMake(0, 0, 320, 52)];
    sb.placeholder = CLDL(@"Найти бейдж");
    sb.searchBarStyle = UISearchBarStyleMinimal;
    sb.delegate = (id<UISearchBarDelegate>)self;
    self.tableView.tableHeaderView = sb;
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    [self reload];
}

- (NSString *)pageCaption {
    NSString *nick = [CLDRegistry.shared nickForUID:self.uid];
    return nick.length ? nick : CLDL(@"Значки, рамки и права");
}
- (UIView *)pageTop {
    UIView *box = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 360, 50)];
    CLDM3Search *s = [[CLDM3Search alloc] initWithPlaceholder:CLDL(@"Найти бейдж")];
    __weak typeof(self) ws = self;
    s.onText = ^(NSString *text) { CLDAdminUserViewController *me = ws; if (me) { me->_filter = text; [me reload]; } };
    box.frame = CGRectMake(0, 0, 360, s.bounds.size.height);
    s.frame = CGRectInset(box.bounds, 15, 0);
    s.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [box addSubview:s];
    return box;
}

- (void)reload {
    NSMutableArray *held = [NSMutableArray array], *rest = [NSMutableArray array];
    NSMutableSet *has = [NSMutableSet set];
    for (CLDBadgeDef *d in [CLDRegistry.shared badgeDefsForUID:self.uid]) [has addObject:d.bid];
    NSString *q = [_filter stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet].lowercaseString;
    for (NSString *bid in CLDRegistry.shared.catalogIDs) {
        if (![CLDRegistry.shared canGrant:bid]) continue;
        CLDBadgeDef *d = [CLDRegistry.shared badgeForID:bid];
        if (q.length && ![bid.lowercaseString containsString:q] && ![d.title.lowercaseString containsString:q]) continue;
        [([has containsObject:bid] ? held : rest) addObject:bid];
    }
    _grantable = [held arrayByAddingObjectsFromArray:rest];
    NSMutableArray *cs = [NSMutableArray array];
    for (CLDBadgeDef *d in [CLDRegistry.shared badgeDefsForUID:self.uid]) if (d.custom) [cs addObject:d];
    _customs = cs;
    [self.tableView reloadData];
}

- (void)notify {
    if (self.changed) self.changed();
    if (!self.m3) { [self reload]; return; }
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(reload) object:nil];
    [self performSelector:@selector(reload) withObject:nil afterDelay:0.4];   // the switch finishes its move first
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return CLDRegistry.shared.canCreateCustom ? 5 : 4; }

- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s {
    return @[CLDL(@"Аккаунт"), CLDL(@"Бейджи"), CLDL(@"Кастомные бейджи"), CLDL(@"Действия"), CLDL(@"Рамки и права")][(NSUInteger)s];
}

- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    if (s == 1) return CLDRegistry.shared.canCreateCustom ? CLDL(@"Градиент ника приходит вместе с бейджем. Изменения сразу публикуются, если задан токен сервера.")
                                                          : CLDL(@"Developer не выдаёт Owner, Developer и кастомные бейджи.");
    return nil;
}

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    BOOL owner = CLDRegistry.shared.canCreateCustom;
    switch (s) {
        case 0: return 3;
        case 1: return (NSInteger)_grantable.count;
        case 2: return owner ? (NSInteger)_customs.count + 1 : (NSInteger)_customs.count;
        case 4: return (NSInteger)CLDAdminExtras().count;
        default: return owner ? 5 : 2;   // 2.1.17: row 4 «не рекомендовано» (the frame comes with the Supporter badge now)
    }
}

- (UITableViewCell *)cell:(UITableView *)tv style:(UITableViewCellStyle)style {
    UITableViewCell *c = CLDListCell(tv, style, @"c");
    c.accessoryView = nil;
    return c;
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    CLDTheme *t = CLDTheme.shared;
    if (ip.section == 0) {
        UITableViewCell *c = [self cell:tv style:UITableViewCellStyleValue1];
        NSString *nick = [CLDRegistry.shared nickForUID:self.uid];
        NSArray *titles = @[@"@", CLDL(@"Ник"), @"UID"];
        NSArray *vals = @[self.name ?: [CLDRegistry.shared nameForUID:self.uid] ?: @"—", nick ?: @"—", self.uid];
        c.textLabel.text = self.m3 && ip.row == 0 ? CLDL(@"Юзернейм") : titles[(NSUInteger)ip.row];
        if (self.m3) ((CLDM3Cell *)c).value = vals[(NSUInteger)ip.row];
        else c.detailTextLabel.text = vals[(NSUInteger)ip.row];
        c.detailTextLabel.numberOfLines = 1;
        CLDListSymbol(c, @[@"at", @"textformat", @"number"][(NSUInteger)ip.row]);
        return c;
    }
    if (ip.section == 1) {
        UITableViewCell *c = [self cell:tv style:UITableViewCellStyleSubtitle];
        NSString *bid = _grantable[(NSUInteger)ip.row];
        CLDBadgeDef *d = [CLDRegistry.shared badgeForID:bid];
        CLDBadgeDef *held = nil;
        for (CLDBadgeDef *x in [CLDRegistry.shared badgeDefsForUID:self.uid]) if ([x.bid isEqualToString:bid]) held = x;
        c.textLabel.text = d.title ?: bid;
        if (held.grantedBy) c.detailTextLabel.text = [NSString stringWithFormat:CLDL(@"выдал @%@ %@"), held.grantedBy, held.grantedAt ? [CLDAgo(held.grantedAt) stringByAppendingString:CLDL(@" назад")] : @""];
        else c.detailTextLabel.text = d.desc;
        c.imageView.image = CLDBadgeIcon(d, 28) ?: CLDBadgeSymbol(d, 20);   // 2.1.106: as the profile shows it
        c.imageView.tintColor = [CLDTheme colorFromHex:d.c1];
        CLDSwitch *sw = [CLDSwitch new];
        sw.on = held != nil;
        sw.tag = ip.row;
        [sw addTarget:self action:@selector(badgeSwitched:) forControlEvents:UIControlEventValueChanged];
        c.accessoryView = sw;
        c.selectionStyle = UITableViewCellSelectionStyleNone;
        return c;
    }
    if (ip.section == 2) {
        UITableViewCell *c = [self cell:tv style:UITableViewCellStyleSubtitle];
        if (ip.row < (NSInteger)_customs.count) {
            CLDBadgeDef *d = _customs[(NSUInteger)ip.row];
            c.textLabel.text = d.title;
            c.detailTextLabel.text = d.desc.length ? d.desc : CLDL(@"без описания");
            c.imageView.image = CLDBadgeIcon(d, 28) ?: [UIImage cld_symbol:d.imageURL ? @"photo.fill" : @"seal.fill"];
            c.accessibilityIdentifier = d.imageURL;
            if (d.imageURL) {   // the custom badge's own picture once it is loaded
                NSString *want = d.imageURL;
                __weak UITableViewCell *wc = c;
                CLDBadgeImage(want, ^(UIImage *img) {
                    UITableViewCell *cc = wc;
                    if (!cc || !img || ![cc.accessibilityIdentifier isEqualToString:want]) return;
                    cc.imageView.image = CLDBadgeFit(img, 28);
                    [cc setNeedsLayout];
                });
            }
            c.accessoryType = CLDRegistry.shared.canCreateCustom ? UITableViewCellAccessoryDisclosureIndicator : UITableViewCellAccessoryNone;
        } else {
            c.textLabel.text = CLDL(@"Создать кастомный бейдж");
            CLDListSymbol(c, @"plus.circle.fill");
            if (self.m3) ((CLDM3Cell *)c).strong = YES; else c.textLabel.textColor = t.accentBright;
        }
        return c;
    }
    if (ip.section == 4) {
        UITableViewCell *c = [self cell:tv style:UITableViewCellStyleSubtitle];
        NSArray *x = CLDAdminExtras()[(NSUInteger)ip.row];
        NSString *key = x[0];
        BOOL on;
        NSDictionary *e = [CLDRegistry.shared entryForUID:self.uid handle:nil];
        if ([key hasPrefix:@"frame:"]) on = [[CLDRegistry.shared framesForUID:self.uid] containsObject:[key substringFromIndex:6]];
        else on = [e[@"badges"] isKindOfClass:NSArray.class] && [e[@"badges"] containsObject:key];
        // 2.1.58 (owner: «если из-за бейджа возможность уже есть — сделай, что она уже включена»)
        BOOL viaBadge = [key isEqualToString:@"nickgrad"] && !on && [CLDRegistry.shared mayGradientUID:self.uid];
        if (viaBadge) { on = YES; c.detailTextLabel.text = CLDL(@"уже есть из-за значка"); }
        c.textLabel.text = x[1];
        CLDListSymbol(c, [key hasPrefix:@"frame:"] ? @"person.crop.circle.badge" : @"paintpalette");
        CLDSwitch *sw = [CLDSwitch new];
        sw.on = on;
        sw.enabled = !viaBadge;
        sw.tag = 1000 + ip.row;
        [sw addTarget:self action:@selector(extraSwitched:) forControlEvents:UIControlEventValueChanged];
        c.accessoryView = sw;
        c.selectionStyle = UITableViewCellSelectionStyleNone;
        return c;
    }
    UITableViewCell *c = [self cell:tv style:UITableViewCellStyleDefault];
    if (ip.row == 4) {
        BOOL bad = CLDSocialRecIsBad(CLDSocialRec(self.uid));
        c.textLabel.text = bad ? CLDL(@"Снять «Не рекомендовано»") : CLDL(@"Не рекомендовать");
        CLDListSymbol(c, bad ? @"minus.circle.fill" : @"minus.circle");
        if (self.m3) CLDListDanger(c); else c.imageView.tintColor = UIColor.systemRedColor;
        return c;
    }
    BOOL rec = CLDSocialRec(self.uid) != nil && !CLDSocialRecIsBad(CLDSocialRec(self.uid));
    NSArray *titles = @[rec ? CLDL(@"Убрать рекомендацию") : CLDL(@"Рекомендовать"), CLDL(@"Скопировать UID"), CLDL(@"Сбросить привязку устройства"), CLDL(@"Удалить всё")];
    NSArray *syms = @[rec ? @"checkmark.seal.fill" : @"checkmark.seal", @"doc.on.doc", @"iphone.slash", @"trash"];
    c.textLabel.text = titles[(NSUInteger)ip.row];
    CLDListSymbol(c, syms[(NSUInteger)ip.row]);
    if (ip.row == 3) CLDListDanger(c);
    return c;
}

- (void)report:(BOOL)ok msg:(NSString *)msg {
    [[UINotificationFeedbackGenerator new] notificationOccurred:ok ? UINotificationFeedbackTypeSuccess : UINotificationFeedbackTypeError];
    [CLDSheet showActionsFrom:self title:(ok ? CLDL(@"Готово") : CLDL(@"Не получилось")) subtitle:ok ? nil : msg actions:@[CLDL(@"Ок")]
                      symbols:@[ok ? @"checkmark" : @"xmark"] destructive:-1 onPick:^(__unused NSInteger i) {}];
    [self notify];
}

- (void)extraSwitched:(CLDSwitch *)sw {
    NSString *key = CLDAdminExtras()[(NSUInteger)(sw.tag - 1000)][0];
    CLDHapticSelect();
    BOOL ok = [key hasPrefix:@"frame:"] ? [CLDRegistry.shared setFrame:[key substringFromIndex:6] granted:sw.on forUID:self.uid name:self.name]
                                        : [CLDRegistry.shared setBadge:key granted:sw.on forUID:self.uid name:self.name nick:nil];
    if (!ok) sw.on = !sw.on;
    [self notify];
}
- (void)badgeSwitched:(CLDSwitch *)sw {
    NSString *bid = _grantable[(NSUInteger)sw.tag];
    CLDHapticSelect();
    // 0.84 (owner): «Фишка-дел» is granted like the recommendation — with the feature's name; the
    // description becomes «Выдаётся за идею фишки «…», которая была реализована в SkyTok.»
    if ([bid isEqualToString:@"idea"] && sw.on) {
        sw.on = NO;
        __weak typeof(self) ws = self;
        [CLDSheet showTextFieldFrom:self title:CLDL(@"Название фишки") placeholder:CLDL(@"например: Папки чатов") text:nil onDone:^(NSString *text) {
            NSString *t = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            if (!t.length || !ws) return;
            [CLDRegistry.shared setBadge:@"idea" granted:YES forUID:ws.uid name:ws.name nick:nil note:t];
            [ws notify];
        }];
        return;
    }
    if (![CLDRegistry.shared setBadge:bid granted:sw.on forUID:self.uid name:self.name nick:nil]) sw.on = !sw.on;
    [self notify];
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if (self.m3 && (ip.section == 1 || ip.section == 4)) { [(CLDM3Cell *)[tv cellForRowAtIndexPath:ip] flip]; return; }
    __weak typeof(self) ws = self;
    if (ip.section == 0) {
        UIPasteboard.generalPasteboard.string = ip.row == 2 ? self.uid : [tv cellForRowAtIndexPath:ip].detailTextLabel.text;
        [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
        return;
    }
    if (ip.section == 2) {
        if (!CLDRegistry.shared.canCreateCustom) return;
        if (ip.row < (NSInteger)_customs.count) {
            CLDBadgeDef *d = _customs[(NSUInteger)ip.row];
            // 0.84 (owner: «через админ-панель полностью менять кастом бейдж людям: картинку / описание / название»).
            [CLDSheet showActionsFrom:self title:d.title subtitle:d.desc
                              actions:@[CLDL(@"Название"), CLDL(@"Описание"), CLDL(@"Картинка бейджа"), CLDL(@"Забрать бейдж")]
                              symbols:@[@"textformat", @"text.alignleft", @"photo", @"trash"] destructive:3 onPick:^(NSInteger i) {
                if (i == 0 || i == 1) [ws editCustom:d field:i];
                else if (i == 2) [ws pickPictureFor:d.bid];
                else if (i == 3) { [CLDRegistry.shared setBadge:d.bid granted:NO forUID:ws.uid name:ws.name nick:nil]; [ws notify]; }
            }];
        } else [self createCustom];
        return;
    }
    if (ip.section == 3) {
        if (ip.row == 4) { [self toggleRecBad:YES]; return; }
        if (ip.row == 0) [self toggleRec];
        else if (ip.row == 1) { UIPasteboard.generalPasteboard.string = self.uid; [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess]; }
        else if (ip.row == 2) {
            // 0.84 (owner: «uid owned by another device»): the next device that writes for this account owns it.
            [CLDSheet showConfirmFrom:self title:CLDL(@"Сбросить привязку устройства?") message:CLDL(@"Человек сможет снова менять свой цвет ника, рамку и кастомный бейдж с любого устройства — первое, с которого он это сделает, станет новым.") confirmTitle:CLDL(@"Сбросить") cancelTitle:CLDL(@"Отмена") onConfirm:^{
                CLDSocialResetBinding(ws.uid, ^(BOOL ok, NSString *msg) { [ws report:ok msg:msg]; });
            }];
        }
        else {
            [CLDSheet showConfirmFrom:self title:CLDL(@"Удалить все бейджи этого человека?") message:nil confirmTitle:CLDL(@"Удалить") cancelTitle:CLDL(@"Отмена") onConfirm:^{
                [CLDRegistry.shared removeUID:ws.uid];
                if (ws.changed) ws.changed();
                [ws.navigationController popViewControllerAnimated:YES];
            }];
        }
    }
}

- (void)toggleRec { [self toggleRecBad:NO]; }
- (void)toggleRecBad:(BOOL)bad {
    __weak typeof(self) ws = self;
    void (^done)(BOOL, NSString *) = ^(BOOL ok, NSString *msg) {
        [[UINotificationFeedbackGenerator new] notificationOccurred:ok ? UINotificationFeedbackTypeSuccess : UINotificationFeedbackTypeError];
        if (!ok) [CLDSheet showActionsFrom:ws title:CLDL(@"Не получилось") subtitle:msg actions:@[CLDL(@"Ок")] symbols:@[@"xmark"] destructive:-1 onPick:^(__unused NSInteger i) {}];
        [ws notify];
    };
    NSDictionary *cur = CLDSocialRec(self.uid);
    if (cur && CLDSocialRecIsBad(cur) == bad) { CLDSocialSetRec(self.uid, NO, nil, done); return; }   // the same mark: taken off
    [CLDSheet showTextFieldFrom:self title:bad ? CLDL(@"Причина «не рекомендовано»") : CLDL(@"Причина рекомендации")
                    placeholder:bad ? CLDL(@"например: спамит, обманывает") : CLDL(@"например: делает классные видео") text:nil onDone:^(NSString *reason) {
        CLDSocialSetRecKind(ws.uid, YES, reason, bad, done);
    }];
}

- (void)editCustom:(CLDBadgeDef *)d field:(NSInteger)field {
    __weak typeof(self) ws = self;
    [CLDSheet showTextFieldFrom:self title:field == 0 ? CLDL(@"Название бейджа") : CLDL(@"Описание")
                    placeholder:field == 0 ? CLDL(@"до 32 символов") : CLDL(@"за что выдан") text:field == 0 ? d.title : d.desc onDone:^(NSString *text) {
        NSString *t = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!ws || (field == 0 && !t.length)) return;
        NSString *title = field == 0 ? t : d.title, *desc = field == 1 ? t : (d.desc ?: @"");
        [CLDRegistry.shared setCustomBadge:d.bid title:title desc:desc forUID:ws.uid];
        // The holder's own words (me.json) win on screen, so they are rewritten too.
        CLDSocialAdminEditCustom(ws.uid, d.bid, title, desc, nil, ^(BOOL ok, NSString *msg) { [ws report:ok msg:msg]; });
    }];
}

- (void)createCustom {
    __weak typeof(self) ws = self;
    // 0.84 (owner: «при выдаче кастом бейджа выдать его пустым, чтобы его сами настроили»).
    [CLDSheet showActionsFrom:self title:CLDL(@"Кастомный бейдж") subtitle:nil
                      actions:@[CLDL(@"Пустой — человек настроит сам"), CLDL(@"Настроить сейчас")]
                      symbols:@[@"wand.and.stars", @"pencil"] destructive:-1 onPick:^(NSInteger i) {
        if (!ws) return;
        if (i == 0) {
            NSString *cid = [CLDRegistry.shared createCustomBadgeTitled:CLDL(@"Свой бейдж") desc:@"" forUID:ws.uid name:ws.name nick:nil];
            [ws report:cid != nil msg:CLDL(@"Не удалось выдать бейдж")];
            return;
        }
        [ws createCustomFilled];
    }];
}

- (void)createCustomFilled {
    __weak typeof(self) ws = self;
    [CLDSheet showTextFieldFrom:self title:CLDL(@"Название бейджа") placeholder:CLDL(@"до 32 символов") text:nil onDone:^(NSString *title) {
        NSString *tt = [title stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!tt.length || !ws) return;
        [CLDSheet showTextFieldFrom:ws title:CLDL(@"Описание") placeholder:CLDL(@"за что выдан") text:nil onDone:^(NSString *desc) {
            NSString *cid = [CLDRegistry.shared createCustomBadgeTitled:tt desc:desc forUID:ws.uid name:ws.name nick:nil];
            [ws notify];
            if (cid) [ws pickPictureFor:cid];
        }];
    }];
}

- (void)pickPictureFor:(NSString *)cid {
    __weak typeof(self) ws = self;
    CLDPickPhoto(self, ^(UIImage *img) {
        if (!img || !ws) return;
        [CLDRegistry.shared setImage:img forCustomBadge:cid uid:ws.uid done:^(BOOL ok, NSString *msg) {
            if (ok) {
                CLDBadgeDef *d = nil;
                for (CLDBadgeDef *x in [CLDRegistry.shared customDefsForUID:ws.uid]) if ([x.bid isEqualToString:cid]) d = x;
                UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(96, 96) format:[UIGraphicsImageRendererFormat preferredFormat]];
                NSData *png = [r PNGDataWithActions:^(__unused UIGraphicsImageRendererContext *x) { [img drawInRect:CGRectMake(0, 0, 96, 96)]; }];
                CLDSocialAdminEditCustom(ws.uid, cid, d.title ?: CLDL(@"Свой бейдж"), d.desc ?: @"", png, nil);
            }
            [[UINotificationFeedbackGenerator new] notificationOccurred:ok ? UINotificationFeedbackTypeSuccess : UINotificationFeedbackTypeError];
            [CLDSheet showActionsFrom:ws title:(ok ? CLDL(@"Готово") : CLDL(@"Не получилось")) subtitle:msg actions:@[CLDL(@"Ок")] symbols:@[@"checkmark"] destructive:-1 onPick:^(__unused NSInteger i) {}];
            [ws notify];
        }];
    });
}

@end

#pragma mark - The list

@interface CLDAdminViewController () <UISearchResultsUpdating>
@end

@implementation CLDAdminViewController {
    UISearchController *_search;
    NSArray<NSString *> *_all;        // every uid with badges
    NSArray<NSString *> *_shown;      // after search / filter / sort
    NSString *_filter;                // badge id, kRecFilter, or nil = everyone
    CLDAdminSort _sort;
    UIScrollView *_chips;
    NSDictionary<NSString *, NSNumber *> *_counts;
    CLDM3Search *_find;               // Material 3: its own search, chips and choosing
    CLDM3Chips *_row;
    BOOL _picking;
    NSMutableOrderedSet<NSString *> *_picked;
}

- (NSString *)query { return self.m3 ? _find.field.text : _search.searchBar.text; }
- (BOOL)searching { return [self query].length > 0; }

#pragma mark the page (Material 3)

- (NSString *)pageCaption { return [NSString stringWithFormat:CLDL(@"Показано: %lu из %lu"), (unsigned long)_shown.count, (unsigned long)_all.count]; }
- (NSString *)pageBackGlyph { return _picking ? @"xmark" : [super pageBackGlyph]; }
- (void)pageBack { if (_picking) [self toggleSelect]; else [super pageBack]; }
- (NSArray<CLDM3Round *> *)pageButtons {
    if (_picking) return @[];
    __weak typeof(self) ws = self;
    return @[[CLDM3Round glyph:@"arrow.up.arrow.down" label:CLDL(@"Сортировка") tap:^{ [ws pickSort]; }],
             [CLDM3Round glyph:@"checkmark.circle" label:CLDL(@"Выбрать") tap:^{ [ws toggleSelect]; }]];
}
- (UIView *)pageTop {
    __weak typeof(self) ws = self;
    _find = [[CLDM3Search alloc] initWithPlaceholder:CLDL(@"@ник, имя, UID или бейдж")];
    _find.onText = ^(__unused NSString *text) { [ws applyFilter]; };
    CGFloat h = _find.bounds.size.height, ch = MAX(48, round(32 * CLDMenuTextScale()) + 16);
    UIView *box = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 360, h + 6 + ch)];
    _find.frame = CGRectMake(15, 0, 330, h);
    _find.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    _row = [[CLDM3Chips alloc] initWithFrame:CGRectMake(0, h + 6, 360, ch)];
    _row.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    _row.onPick = ^(NSString *key) { CLDAdminViewController *me = ws; if (!me) return; me->_filter = key.length ? key : nil; [me applyFilter]; };
    [box addSubview:_find];
    [box addSubview:_row];
    [self fillChips];
    return box;
}
- (UIView *)pageBar {
    if (!_picking) return nil;
    __weak typeof(self) ws = self;
    return CLDM3PickBar(_picked.count ? [NSString stringWithFormat:CLDL(@"Выбрано: %lu"), (unsigned long)_picked.count] : CLDL(@"Отметь людей в списке"),
                        CLDL(@"Забрать бейдж"), ^{ [ws bulkTake]; }, CLDL(@"Выдать бейдж"), ^{ [ws bulkGrant]; });
}
- (void)fillChips { if (_row) [_row setItems:[self chipItems] chosen:_filter ?: @""]; }
- (NSArray<NSString *> *)sortNames { return @[CLDL(@"Сначала новые"), CLDL(@"По имени"), CLDL(@"По числу бейджей")]; }
- (void)pickSort {
    __weak typeof(self) ws = self;
    [CLDSheet showOptionsFrom:self title:CLDL(@"Сортировка") options:[self sortNames] swatches:nil selected:_sort onPick:^(NSInteger i) {
        CLDAdminViewController *me = ws;
        if (!me || i < 0) return;
        me->_sort = (CLDAdminSort)i;
        [CLDSettings.shared setObject:@(i) forKey:@"admin.sort"];
        [me reload];
    }];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    CLDTheme *t = CLDTheme.shared;
    self.title = self.m3 ? CLDL(@"Все с бейджами") : CLDL(@"Админ-панель");
    if (self.m3) {   // 23.12 (frame 31): the quick rows and the server's are on the admin page itself; here are the people
        _sort = (CLDAdminSort)[CLDSettings.shared integerForKey:@"admin.sort"];
        self.refreshControl = [UIRefreshControl new];
        self.refreshControl.tintColor = [CLDTheme.shared role:CLDRolePrimary];
        [self.refreshControl addTarget:self action:@selector(pullRefresh) forControlEvents:UIControlEventValueChanged];
        [self reload];
        return;
    }
    self.tableView.backgroundColor = t.bg;
    self.tableView.separatorColor = t.hairline;
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    self.tableView.allowsMultipleSelectionDuringEditing = YES;
    self.tableView.estimatedRowHeight = 64;
    _search = [[UISearchController alloc] initWithSearchResultsController:nil];
    _search.searchResultsUpdater = self;
    _search.obscuresBackgroundDuringPresentation = NO;
    _search.searchBar.placeholder = CLDL(@"@ник, имя, UID или бейдж");
    _search.searchBar.autocapitalizationType = UITextAutocapitalizationTypeNone;
    _search.searchBar.autocorrectionType = UITextAutocorrectionTypeNo;
    self.navigationItem.searchController = _search;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    self.definesPresentationContext = YES;
    _sort = (CLDAdminSort)[CLDSettings.shared integerForKey:@"admin.sort"];
    [self updateBarButtons];
    self.refreshControl = [UIRefreshControl new];
    if (self.m3) self.refreshControl.tintColor = [CLDTheme.shared role:CLDRolePrimary];
    [self.refreshControl addTarget:self action:@selector(pullRefresh) forControlEvents:UIControlEventValueChanged];
    [self reload];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reload];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    if (self.m3) return;
    if (self.editing) [self setEditing:NO animated:NO];
    [self.navigationController setToolbarHidden:YES animated:animated];
}

- (void)pullRefresh {
    [CLDRegistry.shared refreshShared];
    __weak typeof(self) ws = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [ws.refreshControl endRefreshing];
        [ws reload];
    });
}

- (void)updateBarButtons {
    NSArray *sortNames = [self sortNames];
    NSMutableArray *acts = [NSMutableArray array];
    __weak typeof(self) ws = self;
    for (NSUInteger i = 0; i < sortNames.count; i++) {
        UIAction *a = [UIAction actionWithTitle:sortNames[i] image:nil identifier:nil handler:^(__unused UIAction *x) {
            CLDAdminViewController *s = ws;
            if (!s) return;
            s->_sort = (CLDAdminSort)i;
            [CLDSettings.shared setObject:@(i) forKey:@"admin.sort"];
            [s updateBarButtons];
            [s reload];
        }];
        a.state = (NSInteger)i == _sort ? UIMenuElementStateOn : UIMenuElementStateOff;
        [acts addObject:a];
    }
    UIBarButtonItem *sort = [[UIBarButtonItem alloc] initWithImage:[UIImage cld_symbol:@"arrow.up.arrow.down"] menu:[UIMenu menuWithTitle:CLDL(@"Сортировка") children:acts]];
    UIBarButtonItem *sel = [[UIBarButtonItem alloc] initWithTitle:self.editing ? CLDL(@"Готово") : CLDL(@"Выбрать")
                                                            style:self.editing ? UIBarButtonItemStyleDone : UIBarButtonItemStylePlain
                                                           target:self action:@selector(toggleSelect)];
    // 2.1.59 (owner: «в админ-меню могу создавать промокоды»): the owner's codes
    UIBarButtonItem *promo = [[UIBarButtonItem alloc] initWithImage:[UIImage cld_symbol:@"ticket"] style:UIBarButtonItemStylePlain
                                                             target:self action:@selector(openPromos)];
    promo.accessibilityLabel = CLDL(@"Промокоды");
    self.navigationItem.rightBarButtonItems = CLDRegistry.shared.canCreateCustom ? @[sel, sort, promo] : @[sel, sort];
}
- (void)openPromos {
    UIViewController *CLDPromoAdminController(void);
    [self.navigationController pushViewController:CLDPromoAdminController() animated:YES];
}

- (void)toggleSelect {
    if (self.m3) {   // the rows themselves are chosen: a check in place of the picture, the bar at the foot acts on them
        _picking = !_picking;
        _picked = [NSMutableOrderedSet orderedSet];
        for (CLDM3Cell *c in self.tableView.visibleCells) if ([c isKindOfClass:CLDM3Cell.class] && c.face) {
            [c setPicked:NO animated:YES];
            if (!c.accessoryView) c.accessoryType = _picking ? UITableViewCellAccessoryNone : UITableViewCellAccessoryDisclosureIndicator;
        }
        [self pageChanged];
        return;
    }
    BOOL on = !self.editing;
    [self setEditing:on animated:YES];
    [self updateBarButtons];
    if (on) {
        UIBarButtonItem *grant = [[UIBarButtonItem alloc] initWithTitle:CLDL(@"Выдать бейдж") style:UIBarButtonItemStylePlain target:self action:@selector(bulkGrant)];
        UIBarButtonItem *take = [[UIBarButtonItem alloc] initWithTitle:CLDL(@"Забрать бейдж") style:UIBarButtonItemStylePlain target:self action:@selector(bulkTake)];
        UIBarButtonItem *flex = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil];
        self.toolbarItems = @[grant, flex, take];
    }
    [self.navigationController setToolbarHidden:!on animated:YES];
    [self.tableView reloadData];
}

#pragma mark Data

- (void)reload {
    CLDRegistry *r = CLDRegistry.shared;
    NSMutableArray *all = [r.allUIDs mutableCopy];
    for (NSString *u in CLDSocialRecUIDs()) if (![all containsObject:u]) [all addObject:u];   // recommended, no badge
    _all = all;
    NSMutableDictionary *counts = [NSMutableDictionary dictionary];
    for (NSString *u in _all) for (NSString *b in [r badgesForUID:u]) counts[b] = @([counts[b] integerValue] + 1);
    counts[kRecFilter] = @(CLDSocialRecUIDs().count);
    _counts = counts;
    [self applyFilter];
}

- (void)applyFilter {
    CLDRegistry *r = CLDRegistry.shared;
    NSString *q = [[[self query] ?: @"" stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet] lowercaseString];
    while ([q hasPrefix:@"@"]) q = [q substringFromIndex:1];
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *u in _all) {
        NSArray<NSString *> *ids = [r badgesForUID:u];
        if (_filter) {
            if ([_filter isEqualToString:kRecFilter]) { if (!CLDSocialRec(u)) continue; }
            else if (![ids containsObject:_filter]) continue;
        }
        if (q.length) {
            NSMutableString *hay = [NSMutableString stringWithFormat:@"%@ %@ %@", u, [r nameForUID:u] ?: @"", [r nickForUID:u] ?: @""];
            for (CLDBadgeDef *d in [r badgeDefsForUID:u]) [hay appendFormat:@" %@ %@", d.title ?: @"", d.bid];
            if (CLDSocialRec(u)) [hay appendString:CLDL(@" рекомендуемый")];
            if ([hay.lowercaseString rangeOfString:q].location == NSNotFound) continue;
        }
        [out addObject:u];
    }
    if (_sort == CLDAdminSortName) {
        [out sortUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
            NSString *na = [r nameForUID:a] ?: a, *nb = [r nameForUID:b] ?: b;
            return [na localizedCaseInsensitiveCompare:nb];
        }];
    } else if (_sort == CLDAdminSortBadges) {
        [out sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSString *a, NSString *b) {
            NSUInteger ca = [r badgesForUID:a].count, cb = [r badgesForUID:b].count;
            return ca == cb ? NSOrderedSame : ca > cb ? NSOrderedAscending : NSOrderedDescending;
        }];
    }
    _shown = out;
    [self.tableView reloadData];
    if (!self.m3) return;
    [self fillChips];
    [self pageChanged];
}

- (void)updateSearchResultsForSearchController:(UISearchController *)sc { [self applyFilter]; }

#pragma mark Filter chips

- (NSArray<NSArray<NSString *> *> *)chipItems {
    NSMutableArray<NSArray *> *items = [NSMutableArray arrayWithObject:@[@"", [NSString stringWithFormat:CLDL(@"Все %lu"), (unsigned long)_all.count]]];
    for (NSString *bid in CLDRegistry.shared.catalogIDs) {
        NSInteger n = [_counts[bid] integerValue];
        if (!n && ![_filter isEqualToString:bid]) continue;
        [items addObject:@[bid, [NSString stringWithFormat:@"%@ %ld", [CLDRegistry.shared badgeForID:bid].title ?: bid, (long)n]]];
    }
    if ([_counts[kRecFilter] integerValue] || [_filter isEqualToString:kRecFilter])
        [items addObject:@[kRecFilter, [NSString stringWithFormat:CLDL(@"Рекомендованные %ld"), (long)[_counts[kRecFilter] integerValue]]]];
    return items;
}
- (UIView *)chipsView {
    CLDTheme *t = CLDTheme.shared;
    CGPoint keep = _chips ? _chips.contentOffset : CGPointZero;
    UIView *wrap = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.tableView.bounds.size.width, 52)];
    UIScrollView *sv = [[UIScrollView alloc] initWithFrame:wrap.bounds];
    sv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    sv.showsHorizontalScrollIndicator = NO;
    [wrap addSubview:sv];
    NSArray<NSArray<NSString *> *> *items = [self chipItems];
    CGFloat x = 16;
    for (NSArray *it in items) {
        BOOL on = ([it[0] length] == 0 && !_filter) || [_filter isEqualToString:it[0]];
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        [b setTitle:it[1] forState:UIControlStateNormal];
        b.titleLabel.font = [t menuFontOfSize:14 weight:UIFontWeightSemibold];
        [b setTitleColor:on ? t.accentPillFg : t.textPrimary forState:UIControlStateNormal];
        b.backgroundColor = on ? t.accentPillBg : t.surface2;
        b.contentEdgeInsets = UIEdgeInsetsMake(7, 14, 7, 14);
        b.accessibilityIdentifier = it[0];
        [b sizeToFit];
        b.frame = CGRectMake(x, 10, b.bounds.size.width, 32);
        b.layer.cornerRadius = 16;
        [b addTarget:self action:@selector(chipTapped:) forControlEvents:UIControlEventTouchUpInside];
        [sv addSubview:b];
        x += b.bounds.size.width + 8;
    }
    sv.contentSize = CGSizeMake(x + 8, 52);
    keep.x = MIN(keep.x, MAX(0, sv.contentSize.width - wrap.bounds.size.width));
    sv.contentOffset = keep;
    _chips = sv;
    return wrap;
}

- (void)chipTapped:(UIButton *)b {
    CLDHapticSelect();
    NSString *f = b.accessibilityIdentifier;
    _filter = f.length ? f : nil;
    CGPoint off = self.tableView.contentOffset;
    [self applyFilter];
    [self.tableView layoutIfNeeded];
    CGFloat maxY = MAX(-self.tableView.adjustedContentInset.top, self.tableView.contentSize.height - self.tableView.bounds.size.height + self.tableView.adjustedContentInset.bottom);
    off.y = MIN(off.y, maxY);
    [self.tableView setContentOffset:off animated:NO];
}

#pragma mark Table

// 0 quick actions, 1 server, 2 people (only the people while searching / selecting).
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return 3; }

- (BOOL)compact { return self.m3 || [self searching] || self.editing; }

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    if (s == 0) return [self compact] ? 0 : (NSInteger)[self quickRows].count;
    if (s == 1) return [self compact] ? 0 : 5;
    return MAX(1, (NSInteger)_shown.count);
}

- (NSArray<NSArray *> *)quickRows {
    NSMutableArray *rows = [NSMutableArray array];
    NSDictionary *seen = CLDRegistry.shared.lastViewed;
    if (seen[@"uid"]) {
        NSString *who = seen[@"name"] ? [@"@" stringByAppendingString:seen[@"name"]] : seen[@"uid"];
        [rows addObject:@[@"seen", [CLDL(@"Последний открытый: ") stringByAppendingString:who], @"person.crop.circle.badge.plus"]];
    }
    // 22.12 (owner, Saved 335645): one search — SkyID, @username or UID (CLDAdminSkyID.m)
    [rows addObject:@[@"find", CLDL(@"Найти: SkyID, @ник или UID"), @"magnifyingglass"]];
    NSString *me = CLDRegistry.shared.currentUID;
    if (me.length) [rows addObject:@[@"me", CLDL(@"Мой аккаунт"), @"person.crop.circle"]];
    return rows;
}

- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s {
    if (s == 0) return [self compact] ? nil : CLDL(@"Быстро");
    if (s == 1) return [self compact] ? nil : CLDL(@"Сервер");
    return nil;
}

- (UIView *)tableView:(UITableView *)tv viewForHeaderInSection:(NSInteger)s {
    if (self.m3) return [super tableView:tv viewForHeaderInSection:s];
    return s == 2 ? [self chipsView] : nil;
}

- (CGFloat)tableView:(UITableView *)tv heightForHeaderInSection:(NSInteger)s {
    if (self.m3) return CGFLOAT_MIN;
    if (s == 2) return 52;
    return [self compact] ? CGFLOAT_MIN : UITableViewAutomaticDimension;
}

- (CGFloat)tableView:(UITableView *)tv heightForFooterInSection:(NSInteger)s {
    if (self.m3) return CGFLOAT_MIN;   // how many are shown stands under the page's name
    return [self compact] && s < 2 ? CGFLOAT_MIN : UITableViewAutomaticDimension;
}

- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    if (self.m3) return nil;
    if (s == 2 && _shown.count) return [NSString stringWithFormat:CLDL(@"Показано: %lu из %lu"), (unsigned long)_shown.count, (unsigned long)_all.count];
    return nil;
}

- (UITableViewCell *)plainCell:(UITableView *)tv style:(UITableViewCellStyle)style {
    UITableViewCell *c = CLDListCell(tv, style, @"p");
    c.accessoryView = nil;
    return c;
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    CLDTheme *t = CLDTheme.shared;
    CLDRegistry *r = CLDRegistry.shared;
    if (ip.section == 0) {
        NSArray *row = [self quickRows][(NSUInteger)ip.row];
        UITableViewCell *c = [self plainCell:tv style:UITableViewCellStyleDefault];
        c.textLabel.text = row[1];
        c.imageView.image = [UIImage cld_symbol:row[2]];
        c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return c;
    }
    if (ip.section == 1) {
        UITableViewCell *c = [self plainCell:tv style:UITableViewCellStyleSubtitle];
        NSArray *titles = @[CLDL(@"Сервер значков"), CLDL(@"Токен сервера"), CLDL(@"Опубликовать сейчас"), CLDL(@"Обновить с сервера"), CLDL(@"Экспорт JSON")];
        NSArray *syms = @[@"server.rack", @"key", @"icloud.and.arrow.up", @"arrow.clockwise", @"square.and.arrow.up"];
        NSString *sub = nil;
        if (ip.row == 0) sub = r.serverURL.length ? r.serverURL : CLDL(@"не задан — значки только локально");
        if (ip.row == 1) sub = r.hasPublishToken ? [CLDL(@"автопубликация: ") stringByAppendingString:r.publishStatus ?: CLDL(@"включена")] : CLDL(@"без него изменения видны только тебе");
        if (ip.row == 4) sub = CLDL(@"общий список в буфер обмена");
        c.textLabel.text = titles[(NSUInteger)ip.row];
        c.detailTextLabel.text = sub;
        c.imageView.image = [UIImage cld_symbol:syms[(NSUInteger)ip.row]];
        return c;
    }
    if (!_shown.count) {
        UITableViewCell *c = [self plainCell:tv style:UITableViewCellStyleDefault];
        c.textLabel.text = [self searching] || _filter ? CLDL(@"Никого не нашлось.") : CLDL(@"Пока никому не выдано.");
        if (self.m3) ((CLDM3Cell *)c).quiet = YES; else c.textLabel.textColor = t.textMuted;
        c.selectionStyle = UITableViewCellSelectionStyleNone;
        return c;
    }
    NSString *u = _shown[(NSUInteger)ip.row];
    UITableViewCell *c = CLDListCell(tv, UITableViewCellStyleSubtitle, @"person");
    if (!self.m3) c.detailTextLabel.font = [t menuFontOfSize:12.5 weight:UIFontWeightRegular];
    NSString *name = [r nameForUID:u], *nick = [r nickForUID:u];
    c.textLabel.text = name ? [@"@" stringByAppendingString:name] : u;
    NSMutableArray *parts = [NSMutableArray array];
    if (nick.length && ![nick.lowercaseString isEqualToString:name.lowercaseString]) [parts addObject:nick];
    NSString *by = [r granterSummaryForUID:u];
    NSDate *at = [r lastGrantForUID:u];
    if (by) [parts addObject:at ? [NSString stringWithFormat:@"%@ · %@", by, CLDAgo(at)] : by];
    if (CLDSocialRec(u)) [parts addObject:CLDL(@"рекомендуемый")];
    if (!parts.count) [parts addObject:u];
    c.detailTextLabel.text = [parts componentsJoinedByString:@" · "];
    c.imageView.image = CLDInitialImage(name ?: nick ?: u, u);
    NSArray<CLDBadgeDef *> *defs = [r badgeDefsForUID:u];
    CLDBadgeView *bv = [c.accessoryView isKindOfClass:CLDBadgeView.class] ? (CLDBadgeView *)c.accessoryView : [CLDBadgeView new];
    [bv applyBadges:defs];
    CGFloat w = defs.count ? [bv widthForHeight:20 maxWidth:110] : 0;
    bv.frame = CGRectMake(0, 0, w, 20);
    bv.userInteractionEnabled = NO;
    c.accessoryView = defs.count ? bv : nil;
    c.accessoryType = defs.count || self.editing || _picking ? UITableViewCellAccessoryNone : UITableViewCellAccessoryDisclosureIndicator;
    if (self.m3) {
        ((CLDM3Cell *)c).face = YES;
        ((CLDM3Cell *)c).picked = _picking && [_picked containsObject:u];
    }
    return c;
}

- (BOOL)tableView:(UITableView *)tv canEditRowAtIndexPath:(NSIndexPath *)ip { return ip.section == 2 && _shown.count > 0 && !_picking; }

- (UISwipeActionsConfiguration *)tableView:(UITableView *)tv trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)ip {
    if (ip.section != 2 || !_shown.count || !CLDRegistry.shared.canCreateCustom) return nil;
    NSString *u = _shown[(NSUInteger)ip.row];
    __weak typeof(self) ws = self;
    UIContextualAction *del = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive title:CLDL(@"Удалить")
                                                                    handler:^(__unused UIContextualAction *a, __unused UIView *v, void (^done)(BOOL)) {
        [CLDRegistry.shared removeUID:u];
        [ws reload];
        done(YES);
    }];
    if (self.m3) { del.backgroundColor = [CLDTheme colorFromHex:0xBA1A1A]; del.image = [[UIImage cld_glyph:@"trash" box:24] imageWithTintColor:UIColor.whiteColor renderingMode:UIImageRenderingModeAlwaysOriginal]; }
    return [UISwipeActionsConfiguration configurationWithActions:@[del]];
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    if (self.editing) return;   // multi-select: the toolbar acts on the selection
    [tv deselectRowAtIndexPath:ip animated:YES];
    if (ip.section == 0) {
        NSString *what = [self quickRows][(NSUInteger)ip.row][0];
        if ([what isEqualToString:@"seen"]) { NSDictionary *s = CLDRegistry.shared.lastViewed; [self openUID:s[@"uid"] name:s[@"name"]]; }
        else if ([what isEqualToString:@"me"]) [self openUID:CLDRegistry.shared.currentUID name:CLDRegistry.shared.currentUsername];
        else if ([what isEqualToString:@"find"]) { __weak typeof(self) ws = self; CLDAdminFind(self, ^{ [ws reload]; }); }
        else if ([what isEqualToString:@"user"]) [self askUsername];
        else [self askUID];
        return;
    }
    if (ip.section == 1) { [self serverRow:ip.row]; return; }
    if (!_shown.count) return;
    NSString *u = _shown[(NSUInteger)ip.row];
    if (_picking) {
        CLDHapticSelect();
        BOOL on = ![_picked containsObject:u];
        if (on) [_picked addObject:u]; else [_picked removeObject:u];
        CLDM3Cell *c = (CLDM3Cell *)[tv cellForRowAtIndexPath:ip];
        [c setPicked:on animated:YES];
        [self pageChanged];
        return;
    }
    [self openUID:u name:[CLDRegistry.shared nameForUID:u]];
}

// 2.1.136 (Saved 320566): a person opens as the reference's admin sheet; the full page is a row in it.
void CLDAdminSheetOpen(NSString *uid, NSString *name, UIViewController *host, void (^changed)(void));
- (void)openUID:(NSString *)uid name:(NSString *)name {
    if (!uid.length) return;
    __weak typeof(self) ws = self;
    CLDAdminSheetOpen(uid, name, self, ^{ [ws reload]; });
}

// 0.84 (owner: «выдача бейджей по юзернейму; после смены юзера они остаются, и в админ-панели он тоже
// меняется»): the handle leads to the uid (grants stay keyed by uid, so a rename keeps them).
- (void)askUsername {
    __weak typeof(self) ws = self;
    [CLDSheet showTextFieldFrom:self title:CLDL(@"@юзернейм") placeholder:CLDL(@"например @nebeesny") text:nil onDone:^(NSString *text) {
        NSString *uid = [CLDRegistry.shared uidForUsername:text];
        if (uid) { [ws openUID:uid name:[CLDRegistry.shared nameForUID:uid] ?: [CLDRegistry normalizeUsername:text]]; return; }
        [CLDSheet showActionsFrom:ws title:CLDL(@"Не нашёл такого юзернейма") subtitle:CLDL(@"Его знает только тот, у кого стоит SkyTok и кто открывал его недавно, или тот, чей профиль ты открыл в TikTok. Открой его профиль и вернись сюда — он будет в «Последний открытый». Или введи UID.")
                          actions:@[CLDL(@"Ввести UID"), CLDL(@"Ок")] symbols:@[@"number", @"checkmark"] destructive:-1 onPick:^(NSInteger i) {
            if (i == 0) [ws askUID];
        }];
    }];
}

- (void)askUID {
    __weak typeof(self) ws = self;
    [CLDSheet showTextFieldFrom:self title:CLDL(@"UID аккаунта TikTok") placeholder:CLDL(@"например 6912345678901234567") text:nil onDone:^(NSString *text) {
        NSString *uid = [CLDRegistry normalizeUID:text];
        if (uid) [ws openUID:uid name:[CLDRegistry.shared nameForUID:uid]];
    }];
}

- (void)serverRow:(NSInteger)row {
    __weak typeof(self) ws = self;
    CLDRegistry *r = CLDRegistry.shared;
    if (row == 0) {
        [CLDSheet showTextFieldFrom:self title:CLDL(@"Сервер значков") placeholder:@"https://skytok.site/badges.json" text:r.serverURL onDone:^(NSString *text) {
            [CLDRegistry.shared setServerURL:text];
            [ws reload];
        }];
    } else if (row == 1) {
        [CLDSheet showTextFieldFrom:self title:CLDL(@"Токен записи сервера") placeholder:CLDL(@"токен из WRITE_TOKENS — пусто, чтобы удалить") text:nil onDone:^(NSString *text) {
            [CLDRegistry.shared setPublishToken:text];
            [ws reload];
        }];
    } else if (row == 2) {
        [r publishNow];
        [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [ws reload]; });
    } else if (row == 3) {
        [self pullRefresh];
    } else {
        UIPasteboard.generalPasteboard.string = [r exportJSON];
        [CLDSheet showActionsFrom:self title:CLDL(@"Экспорт") subtitle:r.hasPublishToken
            ? CLDL(@"JSON скопирован. Автопубликация включена — вручную ничего делать не нужно.")
            : CLDL(@"JSON скопирован. Загрузи его на сервер значков — у всех обновится при следующем запуске.")
                          actions:@[CLDL(@"Готово")] symbols:@[@"checkmark"] destructive:-1 onPick:^(__unused NSInteger i) {}];
    }
}

#pragma mark Bulk

- (NSArray<NSString *> *)selectedUIDs {
    if (self.m3) return _picked.array ?: @[];
    NSMutableArray *out = [NSMutableArray array];
    for (NSIndexPath *ip in self.tableView.indexPathsForSelectedRows)
        if (ip.section == 2 && ip.row < (NSInteger)_shown.count) [out addObject:_shown[(NSUInteger)ip.row]];
    return out;
}

- (void)bulk:(BOOL)grant {
    NSArray<NSString *> *uids = [self selectedUIDs];
    if (!uids.count) {
        [CLDSheet showActionsFrom:self title:CLDL(@"Никто не выбран") subtitle:CLDL(@"Отметь людей в списке, потом выбери бейдж.") actions:@[CLDL(@"Понятно")]
                          symbols:@[@"checkmark"] destructive:-1 onPick:^(__unused NSInteger i) {}];
        return;
    }
    NSMutableArray<NSString *> *ids = [NSMutableArray array], *names = [NSMutableArray array];
    for (NSString *bid in CLDRegistry.shared.catalogIDs) {
        if (![CLDRegistry.shared canGrant:bid]) continue;
        [ids addObject:bid];
        [names addObject:[CLDRegistry.shared badgeForID:bid].title ?: bid];
    }
    __weak typeof(self) ws = self;
    NSString *title = [NSString stringWithFormat:grant ? CLDL(@"Выдать бейдж (%lu чел.)") : CLDL(@"Забрать бейдж (%lu чел.)"), (unsigned long)uids.count];
    [CLDSheet showOptionsFrom:self title:title options:names swatches:nil selected:-1 onPick:^(NSInteger i) {
        if (i < 0 || i >= (NSInteger)ids.count) return;
        for (NSString *u in uids)
            [CLDRegistry.shared setBadge:ids[(NSUInteger)i] granted:grant forUID:u name:[CLDRegistry.shared nameForUID:u] nick:nil];
        [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
        CLDAdminViewController *s = ws;
        if (!s) return;
        [s toggleSelect];
        [s reload];
    }];
}
- (void)bulkGrant { [self bulk:YES]; }
- (void)bulkTake { [self bulk:NO]; }

@end

// The full page of one account (frames, custom badges, the binding), from the admin sheet.
UIViewController *CLDAdminUserPage(NSString *uid, NSString *name, void (^changed)(void)) {
    CLDAdminUserViewController *p = [CLDAdminUserViewController new];
    p.uid = uid;
    p.name = name;
    p.changed = changed;
    return CLDM3Paged(p);
}
