// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// «Редактор флагов TikTok» (2.1.4): the experiment keys TikTok asked for in this session (CLDFlagsSeen, filled by the
// BDABTestManager hook in CLDNoticeNames.x) with their values; a search on top. A tap: «Включить» (1), «Выключить» (0),
// «Своё значение…» (a number or text), «Как в TikTok» (the override goes). Changed keys are listed first with a dot;
// most flags are read once at launch, so the change works after a relaunch. «Сбросить всё» drops every override.
#import <UIKit/UIKit.h>
#import "CLDSettings.h"
#import "CLDTheme.h"
#import "CLDPanel.h"
#import "Components/CLDM3Table.h"
#import "CLDLoc.h"
#import "CLDSheet.h"

NSDictionary<NSString *, id> *CLDFlagsSeen(void);
BOOL CLDFlagFresh(NSString *key);

@interface CLDFlagsEditor : CLDM3List <UISearchResultsUpdating>
@property (nonatomic, copy) NSArray<NSString *> *keys, *shown;
@property (nonatomic, strong) UISearchController *search;
@property (nonatomic, strong) CLDM3Search *find;   // Material 3
@end

@implementation CLDFlagsEditor
static NSDictionary *CLDOverrides(void) {
    id o = [CLDSettings.shared objectForKey:@"flags.overrides"];
    return [o isKindOfClass:NSDictionary.class] ? o : @{};
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = CLDL(@"Флаги TikTok");
    if (self.m3) { [self reload]; return; }
    self.tableView.backgroundColor = CLDTheme.shared.bg;
    self.search = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.search.searchResultsUpdater = self;
    self.search.obscuresBackgroundDuringPresentation = NO;
    self.search.searchBar.placeholder = CLDL(@"ключ флага");
    self.navigationItem.searchController = self.search;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    // 2.1.7: «＋» adds an override for a key that is not in the list yet (TikTok reads it later).
    self.navigationItem.rightBarButtonItems = @[
        [[UIBarButtonItem alloc] initWithTitle:CLDL(@"Сбросить всё") style:UIBarButtonItemStylePlain target:self action:@selector(resetAll)],
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self action:@selector(addKey)],
    ];
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose target:self action:@selector(close)];
    [self reload];
}
// 23.12 (frame 31): the page of the menu's long lists
- (NSString *)pageCaption {
    NSUInteger n = CLDOverrides().count;
    return n ? [NSString stringWithFormat:CLDL(@"Изменено: %lu"), (unsigned long)n] : CLDL(@"Как в TikTok");
}
- (NSArray<CLDM3Round *> *)pageButtons {
    __weak typeof(self) ws = self;
    CLDM3Round *add = [CLDM3Round glyph:@"plus" label:CLDL(@"Новый флаг") tap:^{ [ws addKey]; }];
    if (!CLDOverrides().count) return @[add];
    return @[[CLDM3Round glyph:@"arrow.counterclockwise" label:CLDL(@"Сбросить всё") tap:^{ [ws resetAll]; }], add];
}
- (UIView *)pageTop {
    __weak typeof(self) ws = self;
    self.find = [[CLDM3Search alloc] initWithPlaceholder:CLDL(@"Ключ флага")];
    self.find.onText = ^(__unused NSString *t) { [ws filter]; };
    UIView *box = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 360, self.find.bounds.size.height)];
    self.find.frame = CGRectInset(box.bounds, 15, 0);
    self.find.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [box addSubview:self.find];
    return box;
}
- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)reload {
    NSMutableSet *all = [NSMutableSet setWithArray:CLDFlagsSeen().allKeys];
    [all addObjectsFromArray:CLDOverrides().allKeys];
    NSDictionary *ov = CLDOverrides();
    self.keys = [all.allObjects sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        BOOL oa = ov[a] != nil, ob = ov[b] != nil;
        if (oa != ob) return oa ? NSOrderedAscending : NSOrderedDescending;
        return [a compare:b];
    }];
    [self filter];
    [self pageChanged];
}
- (void)updateSearchResultsForSearchController:(__unused UISearchController *)sc { [self filter]; }
- (void)filter {
    NSString *q = (self.m3 ? self.find.field.text : self.search.searchBar.text).lowercaseString;
    self.shown = q.length ? [self.keys filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"SELF CONTAINS[c] %@", q]] : self.keys;
    [self.tableView reloadData];
}
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return (NSInteger)self.shown.count; }
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    return self.keys.count ? CLDL(@"Ключи, которые TikTok запрашивал: «·» значит в этом запуске, остальные из прошлых. Большинство флагов применяется после перезапуска. Неосторожное значение может сломать часть TikTok, «Как в TikTok» возвращает всё.")
                           : CLDL(@"Пока пусто: полистай TikTok и открой этот экран снова.");
}
- (UITextField *)valueField:(UITextField *)f {
    f.autocapitalizationType = UITextAutocapitalizationTypeNone;
    f.autocorrectionType = UITextAutocorrectionTypeNo;
    return f;
}
- (void)addKey {
    __weak typeof(self) ws = self;
    if (self.m3) {
        CLDPanel *p = [[CLDPanel withTitle:CLDL(@"Новый флаг")] subtitle:CLDL(@"ключ и значение: число, текст или JSON")];
        UITextField *key = [self valueField:[p field:CLDL(@"ключ") text:nil]], *val = [self valueField:[p field:CLDL(@"значение") text:nil]];
        __weak CLDPanel *wp = p;
        [p primary:CLDL(@"Сохранить") keepOpen:YES tap:^{
            NSCharacterSet *blank = NSCharacterSet.whitespaceAndNewlineCharacterSet;
            NSString *k = [key.text stringByTrimmingCharactersInSet:blank], *v = [val.text stringByTrimmingCharactersInSet:blank];
            if (!k.length || !v.length) { [wp setError:CLDL(@"Нужны и ключ, и значение.")]; return; }
            [ws setOverride:CLDParseValue(v) forKey:k];
            [wp close];
        }];
        [p quiet:CLDL(@"Отмена") tap:nil];
        [p show];
        return;
    }
    UIAlertController *in = [UIAlertController alertControllerWithTitle:CLDL(@"Новый флаг") message:CLDL(@"ключ и значение: число, текст или JSON") preferredStyle:UIAlertControllerStyleAlert];
    [in addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.placeholder = CLDL(@"ключ"); tf.autocapitalizationType = UITextAutocapitalizationTypeNone; tf.autocorrectionType = UITextAutocorrectionTypeNo; }];
    [in addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.placeholder = CLDL(@"значение"); tf.autocapitalizationType = UITextAutocapitalizationTypeNone; tf.autocorrectionType = UITextAutocorrectionTypeNo; }];
    [in addAction:[UIAlertAction actionWithTitle:CLDL(@"Отмена") style:UIAlertActionStyleCancel handler:nil]];
    [in addAction:[UIAlertAction actionWithTitle:CLDL(@"Сохранить") style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *b) {
        NSString *k = [in.textFields[0].text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        NSString *t = [in.textFields[1].text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!k.length || !t.length) return;
        [ws setOverride:CLDParseValue(t) forKey:k];
    }]];
    [self presentViewController:in animated:YES completion:nil];
}
// A typed value: a number, true / false, JSON (an object or a list), else the text itself.
static id CLDParseValue(NSString *t) {
    NSScanner *sc = [NSScanner scannerWithString:t];
    double d = 0;
    if ([sc scanDouble:&d] && sc.isAtEnd) return @(d);
    if ([t.lowercaseString isEqualToString:@"true"]) return @YES;
    if ([t.lowercaseString isEqualToString:@"false"]) return @NO;
    if ([t hasPrefix:@"{"] || [t hasPrefix:@"["]) {
        id j = [NSJSONSerialization JSONObjectWithData:[t dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
        if (j) return j;
    }
    return t;
}
// A value to start typing from (JSON for objects and lists).
static NSString *CLDText(id v) {
    if ([v isKindOfClass:NSString.class]) return v;
    if ([v isKindOfClass:NSNumber.class]) return [v stringValue];
    if (!v || v == NSNull.null || ![NSJSONSerialization isValidJSONObject:v]) return nil;
    return [[NSString alloc] initWithData:[NSJSONSerialization dataWithJSONObject:v options:0 error:nil] encoding:NSUTF8StringEncoding];
}
static NSString *CLDShow(id v) {
    if (!v || v == NSNull.null) return @"—";
    if ([v isKindOfClass:NSString.class]) return v;
    if ([v isKindOfClass:NSNumber.class]) return [v stringValue];
    NSData *d = [NSJSONSerialization isValidJSONObject:v] ? [NSJSONSerialization dataWithJSONObject:v options:0 error:nil] : nil;
    NSString *s = d ? [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] : [v description];
    return s.length > 80 ? [[s substringToIndex:80] stringByAppendingString:@"…"] : s;
}
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = CLDListCell(tv, UITableViewCellStyleSubtitle, @"f");
    NSString *k = self.shown[(NSUInteger)ip.row];
    id o = CLDOverrides()[k], v = CLDFlagsSeen()[k];
    if (self.m3) {   // a changed one is marked by its picture and the colour of its name
        c.textLabel.text = k;
        c.textLabel.font = [CLDTheme.shared m3FontOfSize:14 wght:600];
        c.textLabel.lineBreakMode = NSLineBreakByCharWrapping;
        c.detailTextLabel.text = o ? [NSString stringWithFormat:CLDL(@"SkyTok: %@ · TikTok: %@"), CLDShow(o), CLDShow(v)] : CLDShow(v);
        ((CLDM3Cell *)c).strong = o != nil;
        CLDListSymbol(c, o ? @"pencil" : CLDFlagFresh(k) ? @"flag.2.crossed" : @"clock");
        c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return c;
    }
    c.backgroundColor = CLDTheme.shared.surface;
    c.textLabel.text = o ? [@"● " stringByAppendingString:k] : CLDFlagFresh(k) ? [@"· " stringByAppendingString:k] : k;
    c.textLabel.textColor = o ? CLDTheme.shared.accentBright : CLDTheme.shared.textPrimary;
    c.textLabel.font = [UIFont monospacedSystemFontOfSize:13 weight:UIFontWeightMedium];
    c.textLabel.numberOfLines = 2;
    c.detailTextLabel.text = o ? [NSString stringWithFormat:CLDL(@"SkyTok: %@ · TikTok: %@"), CLDShow(o), CLDShow(v)] : CLDShow(v);
    c.detailTextLabel.textColor = CLDTheme.shared.textMuted;
    return c;
}
- (void)setOverride:(id)v forKey:(NSString *)k {
    NSMutableDictionary *m = [CLDOverrides() mutableCopy];
    if (v) m[k] = v; else [m removeObjectForKey:k];
    [CLDSettings.shared setObject:m forKey:@"flags.overrides"];
    [self reload];
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    NSString *k = self.shown[(NSUInteger)ip.row];
    __weak typeof(self) ws = self;
    if (self.m3) {
        CLDPanel *p = [[CLDPanel withTitle:k] subtitle:[CLDL(@"Сейчас: ") stringByAppendingString:CLDShow(CLDOverrides()[k] ?: CLDFlagsSeen()[k])]];
        [p item:@"checkmark.circle" title:CLDL(@"Включить (1)") detail:nil tap:^{ [ws setOverride:@1 forKey:k]; }];
        [p item:@"xmark.circle" title:CLDL(@"Выключить (0)") detail:nil tap:^{ [ws setOverride:@0 forKey:k]; }];
        [p item:@"pencil" title:CLDL(@"Своё значение…") detail:nil tap:^{
            CLDM3Ask(k, CLDL(@"число, текст или JSON"), CLDL(@"значение"), CLDText(CLDOverrides()[k] ?: CLDFlagsSeen()[k]), ^(UITextField *f) { [ws valueField:f]; },
                     CLDL(@"Сохранить"), CLDL(@"Отмена"), ^(NSString *t) { if (t.length) [ws setOverride:CLDParseValue(t) forKey:k]; });
        }];
        if (CLDOverrides()[k]) [p danger:@"arrow.uturn.backward" title:CLDL(@"Как в TikTok") detail:nil tap:^{ [ws setOverride:nil forKey:k]; }];
        [p quiet:CLDL(@"Отмена") tap:nil];
        [p show];
        return;
    }
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:k message:[CLDL(@"Сейчас: ") stringByAppendingString:CLDShow(CLDFlagsSeen()[k])]
                                                         preferredStyle:UIAlertControllerStyleActionSheet];
    [ac addAction:[UIAlertAction actionWithTitle:CLDL(@"Включить (1)") style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) { [ws setOverride:@1 forKey:k]; }]];
    [ac addAction:[UIAlertAction actionWithTitle:CLDL(@"Выключить (0)") style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) { [ws setOverride:@0 forKey:k]; }]];
    [ac addAction:[UIAlertAction actionWithTitle:CLDL(@"Своё значение…") style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        UIAlertController *in = [UIAlertController alertControllerWithTitle:k message:CLDL(@"число, текст или JSON") preferredStyle:UIAlertControllerStyleAlert];
        // 2.1.7: the current value is in the field to start from (JSON for objects and lists).
        id cur = CLDOverrides()[k] ?: CLDFlagsSeen()[k];
        NSString *curText = CLDText(cur);
        [in addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.text = curText; tf.autocapitalizationType = UITextAutocapitalizationTypeNone; tf.autocorrectionType = UITextAutocorrectionTypeNo; }];
        [in addAction:[UIAlertAction actionWithTitle:CLDL(@"Отмена") style:UIAlertActionStyleCancel handler:nil]];
        [in addAction:[UIAlertAction actionWithTitle:CLDL(@"Сохранить") style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *b) {
            NSString *t = [in.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
            if (!t.length) return;
            [ws setOverride:CLDParseValue(t) forKey:k];
        }]];
        [ws presentViewController:in animated:YES completion:nil];
    }]];
    if (CLDOverrides()[k])
        [ac addAction:[UIAlertAction actionWithTitle:CLDL(@"Как в TikTok") style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *a) { [ws setOverride:nil forKey:k]; }]];
    [ac addAction:[UIAlertAction actionWithTitle:CLDL(@"Отмена") style:UIAlertActionStyleCancel handler:nil]];
    ac.popoverPresentationController.sourceView = [tv cellForRowAtIndexPath:ip];
    [self presentViewController:ac animated:YES completion:nil];
}
- (void)resetAll {
    [CLDSettings.shared setObject:nil forKey:@"flags.overrides"];
    [self reload];
}
@end

void CLDShowFlagsEditor(UIViewController *from) {
    CLDFlagsEditor *e = [CLDFlagsEditor new];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:CLDM3Paged(e)];
    if (e.m3) nav.navigationBarHidden = YES;
    [from presentViewController:nav animated:YES completion:nil];
}
