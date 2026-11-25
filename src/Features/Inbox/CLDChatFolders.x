// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// Chat folders (2.1.11, owner's photo: «ПАПКИ ЧАТОВ СДЕЛАЙ ТОЖЕ, прям такой же интерфейс делай»; ТЗ 6.7).
// In the Inbox's filter row (TikTokIMImplSwift.DMInboxFilterBarCell) the folders come after TikTok's own filters as
// chips of the same look, the open one in the accent, then «+» for a new folder. An open folder shows TikTok's own chat
// list with only its chats: every other chat gets no height from -[AWEIMInboxDMSectionController
// sizeForItemAtIndex:model:collectionViewSize:], so the rows, avatars, last messages and unread counts are TikTok's.
// A tap on the open folder (or holding any folder) gives its sheet: «Переименовать», «Состав папки», «Удалить папку»
// (the chats stay where they are). «Состав папки» lists the chats TikTok has loaded, a switch each. A tap on one of
// TikTok's filters closes the folder. Folders live in the mod's settings (chat.folders).
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDSafeKV.h"
#import "CLDSettings.h"
#import "CLDTheme.h"
#import "CLDLoc.h"
#import "CLDSheet.h"
#import "CLDLogger.h"
#import "CLDDownloadHUD.h"

BOOL CLDModDisabled(void);
void CLDBadgeImage(NSString *url, void (^cb)(UIImage *img));

static NSString * const kFoldersKey = @"chat.folders";
static NSString *gOpenFolder;                                     // the open folder's id, nil = TikTok's list as is
static NSMutableDictionary<NSString *, NSDictionary *> *gChats;   // key → {name, avatar} of every chat TikTok sized
static NSMutableArray<NSString *> *gChatOrder;                    // in TikTok's order
static __weak id gDMSection;                                      // TikTok's chat list section
static __weak UIView *gBar;                                       // the filter row

#pragma mark - data

static NSArray<NSDictionary *> *CLDFolders(void) {
    id v = [CLDSettings.shared objectForKey:kFoldersKey];
    return [v isKindOfClass:NSArray.class] ? v : @[];
}
static void CLDSaveFolders(NSArray *f) { [CLDSettings.shared setObject:f forKey:kFoldersKey]; }
static NSDictionary *CLDFolder(NSString *fid) {
    for (NSDictionary *f in CLDFolders()) if ([f[@"id"] isEqual:fid]) return f;
    return nil;
}
static void CLDUpdateFolder(NSString *fid, NSDictionary *(^change)(NSDictionary *f)) {
    NSMutableArray *all = [CLDFolders() mutableCopy];
    for (NSUInteger i = 0; i < all.count; i++) {
        if (![all[i][@"id"] isEqual:fid]) continue;
        NSDictionary *n = change(all[i]);
        if (n) all[i] = n; else [all removeObjectAtIndex:i];
        break;
    }
    CLDSaveFolders(all);
}
static NSArray<NSString *> *CLDMembers(NSString *fid) {
    id m = CLDFolder(fid)[@"members"];
    return [m isKindOfClass:NSArray.class] ? m : @[];
}

// A chat's key: the other person's id (a one-to-one chat), else the conversation's id (a group).
static NSString *CLDChatKey(id model) {
    id p = CLDSafeKV(model, @"peerID");
    if ([p isKindOfClass:NSString.class] && [p length]) return p;
    id conv = CLDSafeKV(model, @"conversation");
    for (NSString *k in @[@"conversationID", @"conversationId", @"identifier"]) {
        id c = CLDSafeKV(conv, k);
        if ([c isKindOfClass:NSString.class] && [c length]) return [@"c:" stringByAppendingString:c];
    }
    return nil;
}
static void CLDNoteChat(id model, NSString *key) {
    if (!key) return;
    if (!gChats) { gChats = [NSMutableDictionary dictionary]; gChatOrder = [NSMutableArray array]; }
    if (gChats[key]) return;
    id user = CLDSafeKV(model, @"peerUser");
    NSString *name = nil;
    for (NSString *k in @[@"customName", @"imDisplayName", @"nickname", @"contactName"]) {
        id n = CLDSafeKV(user, k);
        if ([n isKindOfClass:NSString.class] && [n length]) { name = n; break; }
    }
    if (!name) {
        id conv = CLDSafeKV(model, @"conversation");
        for (NSString *k in @[@"name", @"title", @"displayName"]) {
            id n = CLDSafeKV(conv, k);
            if ([n isKindOfClass:NSString.class] && [n length]) { name = n; break; }
        }
    }
    id list = CLDSafeKV(user, @"avatarURLList");
    NSString *avatar = [list isKindOfClass:NSArray.class] && [[list firstObject] isKindOfClass:NSString.class] ? [list firstObject] : nil;
    gChats[key] = @{ @"name": name ?: CLDL(@"Чат"), @"avatar": avatar ?: @"" };
    [gChatOrder addObject:key];
}

#pragma mark - the list

static void CLDRefreshInbox(void) {
    id sc = gDMSection;
    SEL rel = NSSelectorFromString(@"reloadAnimated:completion:");
    if (sc && [sc respondsToSelector:rel]) {
        @try { ((void (*)(id, SEL, BOOL, id))objc_msgSend)(sc, rel, YES, nil); } @catch (__unused NSException *e) {}
    }
    UIView *bar = gBar;
    for (UIView *v = bar.superview; v; v = v.superview) {
        if ([v isKindOfClass:UICollectionView.class]) { [((UICollectionView *)v).collectionViewLayout invalidateLayout]; break; }
    }
    [bar setNeedsLayout];
}

%group Folders
%hook AWEIMInboxDMSectionController
- (CGSize)sizeForItemAtIndex:(NSInteger)i model:(id)model collectionViewSize:(CGSize)size {
    CGSize r = %orig;
    @try {
        gDMSection = self;
        NSString *key = CLDChatKey(model);
        CLDNoteChat(model, key);
        if (gOpenFolder && (!key || ![CLDMembers(gOpenFolder) containsObject:key])) r.height = 0.01;   // not in the open folder
    } @catch (__unused NSException *e) {}
    return r;
}
%end

%hook AWEIMInboxChatCollectionViewCell
- (void)layoutSubviews {
    %orig;
    UIView *me = (UIView *)self;
    static const void *kHidKey = &kHidKey;
    BOOL tiny = me.bounds.size.height < 2;
    BOOL was = [objc_getAssociatedObject(me, kHidKey) boolValue];
    if (tiny == was) return;
    objc_setAssociatedObject(me, kHidKey, tiny ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    me.alpha = tiny ? 0 : 1;
    me.userInteractionEnabled = !tiny;
}
%end
%end

#pragma mark - chips

@interface CLDFolderChip : UIButton
@property (nonatomic, copy) NSString *folderID;   // nil = «+»
@end
@implementation CLDFolderChip @end

static const void *kChipsKey = &kChipsKey;        // on the filter row's list: NSMutableArray<CLDFolderChip *>
static const void *kInsetKey = &kInsetKey;        // the right inset we added

static UIViewController *CLDHostVC(UIView *v) {
    for (UIResponder *r = v; r; r = r.nextResponder) if ([r isKindOfClass:UIViewController.class]) return (UIViewController *)r;
    return nil;
}

static void CLDFolderSheet(NSString *fid, UIView *from);
static void CLDCompose(NSString *fid, UIView *from);

// 2.1.17 (owner: «полностью скопируй папки у эталон»): at most 12 folders, as there; a folder made from a chat's menu
// starts with that chat.
static void CLDNewFolderWith(UIView *from, UIViewController *host, NSString *firstKey, NSString *firstName) {
    UIViewController *vc = host ?: CLDHostVC(from);
    if (!vc) return;
    if (CLDFolders().count >= 12) { [[CLDDownloadHUD showInKeyWindow] failWithTitle:CLDL(@"Папок может быть не больше 12")]; return; }
    [CLDSheet showTextFieldFrom:vc title:CLDL(@"Новая папка") placeholder:CLDL(@"Название папки") text:nil onDone:^(NSString *text) {
        NSString *name = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!name.length) return;
        NSString *fid = NSUUID.UUID.UUIDString;
        NSMutableArray *all = [CLDFolders() mutableCopy];
        [all addObject:@{ @"id": fid, @"name": name, @"members": firstKey ? @[firstKey] : @[], @"names": firstKey ? @{ firstKey: firstName ?: @"" } : @{} }];
        CLDSaveFolders(all);
        if (firstKey) {
            [[CLDDownloadHUD showInKeyWindow] finishWithTitle:[CLDL(@"Папка создана: ") stringByAppendingString:name] subtitle:nil];
            CLDRefreshInbox();
            return;
        }
        gOpenFolder = fid;
        CLDRefreshInbox();
        // A new, empty folder: «add people» right away.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ CLDCompose(fid, gBar ?: from); });
    }];
}
static void CLDNewFolder(UIView *from) { CLDNewFolderWith(from, nil, nil, nil); }
// 2.1.20: from the mod's menu too (Функции → Входящие), for when the chat menu's row is not there. The new folder is
// filled from «Состав папки» the next time the Inbox is open.
void CLDChatFolderCreate(UIViewController *host) {
    if (CLDFolders().count >= 12) { [[CLDDownloadHUD showInKeyWindow] failWithTitle:CLDL(@"Папок может быть не больше 12")]; return; }
    [CLDSheet showTextFieldFrom:host title:CLDL(@"Новая папка") placeholder:CLDL(@"Название папки") text:nil onDone:^(NSString *text) {
        NSString *name = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!name.length) return;
        if (name.length > 24) name = [name substringToIndex:24];
        NSMutableArray *all = [CLDFolders() mutableCopy];
        [all addObject:@{ @"id": NSUUID.UUID.UUIDString, @"name": name, @"members": @[], @"names": @{} }];
        CLDSaveFolders(all);
        [[CLDDownloadHUD showInKeyWindow] finishWithTitle:[CLDL(@"Папка создана: ") stringByAppendingString:name] subtitle:CLDL(@"чипом во «Входящих», чаты в неё добавляются долгим нажатием")];
        CLDRefreshInbox();
    }];
}

// «Добавить в папку» from a chat's long-press menu: the folders, each ticked when the chat is in it, and «Новая папка».
static UIViewController *CLDTopVC(void) {
    UIViewController *top = nil;
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
        if (![sc isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)sc).windows) if (w.isKeyWindow) top = w.rootViewController;
    }
    while (top.presentedViewController) top = top.presentedViewController;
    return top;
}
static void CLDFolderPick(NSString *key, NSString *name) {
    UIViewController *vc = CLDTopVC();
    if (!vc || !key) return;
    NSArray<NSDictionary *> *all = CLDFolders();
    if (!all.count) { CLDNewFolderWith(nil, vc, key, name); return; }
    NSMutableArray *titles = [NSMutableArray array], *syms = [NSMutableArray array];
    for (NSDictionary *f in all) {
        BOOL in = [CLDMembers(f[@"id"]) containsObject:key];
        [titles addObject:f[@"name"] ?: CLDL(@"Папка")];
        [syms addObject:in ? @"checkmark.circle.fill" : @"circle"];
    }
    [titles addObject:CLDL(@"Новая папка")];
    [syms addObject:@"folder.badge.plus"];
    [CLDSheet showActionsFrom:vc title:CLDL(@"Добавить в папку") subtitle:name actions:titles symbols:syms destructive:-1 onPick:^(NSInteger i) {
        if (i < 0) return;
        if (i >= (NSInteger)all.count) { CLDNewFolderWith(nil, vc, key, name); return; }
        NSDictionary *f = all[(NSUInteger)i];
        __block BOOL added = NO;
        CLDUpdateFolder(f[@"id"], ^NSDictionary *(NSDictionary *o) {
            NSMutableDictionary *m = [o mutableCopy];
            NSMutableArray *mem = [([o[@"members"] isKindOfClass:NSArray.class] ? o[@"members"] : @[]) mutableCopy];
            NSMutableDictionary *nn = [([o[@"names"] isKindOfClass:NSDictionary.class] ? o[@"names"] : @{}) mutableCopy];
            if ([mem containsObject:key]) { [mem removeObject:key]; [nn removeObjectForKey:key]; }
            else { [mem addObject:key]; nn[key] = name ?: @""; added = YES; }
            m[@"members"] = mem; m[@"names"] = nn;
            return m;
        });
        NSString *t = [NSString stringWithFormat:@"%@%@»", added ? CLDL(@"Добавлено в папку «") : CLDL(@"Убрано из папки «"), f[@"name"] ?: @""];
        [[CLDDownloadHUD showInKeyWindow] finishWithTitle:t subtitle:nil];
        CLDRefreshInbox();
    }];
}

// One more entry in TikTok's own long-press menu of a chat, made of the same kind as TikTok's entries: a UIAction, or
// TikTok's own entry class with its words and its handler block set by key. Unknown kinds: nothing added (logged once).
static id CLDFolderMenuEntry(id sample, NSString *key, NSString *name) {
    void (^run)(void) = ^{ dispatch_async(dispatch_get_main_queue(), ^{ CLDFolderPick(key, name); }); };
    if ([sample isKindOfClass:UIAction.class])
        return [UIAction actionWithTitle:CLDL(@"Добавить в папку") image:[UIImage systemImageNamed:@"folder.badge.plus"] identifier:nil
                                 handler:^(__unused UIAction *a) { run(); }];
    Class cls = [sample class];
    if (!cls || ![cls isSubclassOfClass:NSObject.class]) return nil;
    NSString *titleKey = nil, *blockKey = nil, *imageKey = nil;
    for (Class c = cls; c && c != NSObject.class; c = class_getSuperclass(c)) {
        unsigned n = 0;
        objc_property_t *pl = class_copyPropertyList(c, &n);
        for (unsigned i = 0; i < n; i++) {
            NSString *pn = @(property_getName(pl[i])), *lo = pn.lowercaseString;
            const char *at = property_getAttributes(pl[i]);
            if (!at || strstr(at, ",R")) continue;   // read-only: cannot be set
            if (!titleKey && strncmp(at, "T@\"NSString\"", 12) == 0 && ([lo containsString:@"title"] || [lo isEqualToString:@"text"])) titleKey = pn;
            else if (!blockKey && strncmp(at, "T@?", 3) == 0 && ([lo containsString:@"action"] || [lo containsString:@"handler"] || [lo containsString:@"block"] || [lo containsString:@"click"] || [lo containsString:@"tap"])) blockKey = pn;
            else if (!imageKey && strncmp(at, "T@\"UIImage\"", 11) == 0) imageKey = pn;
        }
        free(pl);
    }
    static BOOL said;
    if (!titleKey || !blockKey) { if (!said) { said = YES; CLDLog(@"chat folders: menu entry %@ not understood", NSStringFromClass(cls)); } return nil; }
    id e = nil;
    @try {
        e = [cls new];
        [e setValue:CLDL(@"Добавить в папку") forKey:titleKey];
        [e setValue:[^(void) { run(); } copy] forKey:blockKey];
        if (imageKey) [e setValue:[UIImage systemImageNamed:@"folder.badge.plus"] forKey:imageKey];
    } @catch (__unused NSException *x) { e = nil; }
    return e;
}

@interface CLDChipTarget : NSObject
@end
@implementation CLDChipTarget
+ (void)tap:(CLDFolderChip *)c {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    if (!c.folderID) { CLDNewFolder(c); return; }
    // 2.1.20 (as in the reference): a tap on the chosen folder goes back to TikTok's list; the long press manages it
    if ([gOpenFolder isEqual:c.folderID]) { gOpenFolder = nil; CLDRefreshInbox(); [gBar setNeedsLayout]; return; }
    gOpenFolder = c.folderID;
    CLDRefreshInbox();
    [gBar setNeedsLayout];
    if (!CLDMembers(c.folderID).count) CLDCompose(c.folderID, c);
}
+ (void)hold:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    CLDFolderChip *c = (CLDFolderChip *)g.view;
    if (!c.folderID) return;
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    CLDFolderSheet(c.folderID, c);
}
@end

// 2.1.20 (owner: «папки полностью переделай, скопируй с маргиТ всё, визуал, работу»), the reference's way: a folder is
// one more chip in TikTok's own look, right after TikTok's FIRST chip (the strip runs past the screen's edge, and what
// is put at its end would have to be looked for); TikTok's other chips move along to make room. What a chosen chip and a
// plain one look like is learnt from TikTok's chips themselves (the chosen one is the one whose words have another
// colour); while a folder is open, TikTok's chosen chip wears the plain look and the folder the chosen one. A tap on any
// of TikTok's chips leaves the folder; a tap on the open folder too. Folders are made from a chat's long-press menu
// («Добавить в папку» → «Новая папка»).
typedef struct { UIColor *bg, *fg; } CLDChipPaint;
static UIView *CLDChipBox(UICollectionViewCell *cell, UILabel **label) {
    UIView *box = nil; UILabel *t = nil;
    NSMutableArray *q = [NSMutableArray arrayWithObject:cell.contentView];
    for (int n = 0; q.count && n < 40; n++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        if (!box && v.backgroundColor && CGColorGetAlpha(v.backgroundColor.CGColor) > 0.02 && v.bounds.size.height >= 20) box = v;
        if (!t && [v isKindOfClass:UILabel.class] && ((UILabel *)v).text.length) t = (UILabel *)v;
        [q addObjectsFromArray:v.subviews];
    }
    if (label) *label = t;
    return box;
}
static const void *kPaintSavedKey = &kPaintSavedKey;   // on a TikTok chip we dressed down: its own colours

static void CLDLayoutChips(UIView *bar) {
    if (!bar.window) return;
    gBar = bar;
    UICollectionView *cv = nil;
    UIView *content = [bar isKindOfClass:UICollectionViewCell.class] ? ((UICollectionViewCell *)bar).contentView : bar;
    for (UIView *v in content.subviews) if ([v isKindOfClass:UICollectionView.class]) { cv = (UICollectionView *)v; break; }
    if (!cv) for (UIView *v in bar.subviews) if ([v isKindOfClass:UICollectionView.class]) { cv = (UICollectionView *)v; break; }
    if (!cv || cv.bounds.size.height < 20) return;
    NSArray<NSDictionary *> *folders = CLDFolders();
    if (gOpenFolder && !CLDFolder(gOpenFolder)) gOpenFolder = nil;
    // TikTok's chips, left to right (by their item, not by where a shift put them)
    Class tab = NSClassFromString(@"_TtC17TikTokIMImplSwift20DMInboxFilterTabCell");
    NSMutableArray<UICollectionViewCell *> *theirs = [NSMutableArray array];
    for (UICollectionViewCell *cell in cv.visibleCells) if (!tab || [cell isKindOfClass:tab]) [theirs addObject:cell];
    [theirs sortUsingComparator:^NSComparisonResult(UICollectionViewCell *x, UICollectionViewCell *y) {
        NSInteger a1 = [cv indexPathForCell:x].item, b1 = [cv indexPathForCell:y].item;
        return a1 < b1 ? NSOrderedAscending : a1 > b1 ? NSOrderedDescending : NSOrderedSame;
    }];
    if (!theirs.count) return;
    UICollectionViewCell *first = theirs.firstObject;
    NSInteger firstItem = [cv indexPathForCell:first].item;
    // the looks: the chosen chip is the one whose words are not the colour of the others'
    static CLDChipPaint chosenLook, plainLook;
    UIFont *font = nil; CGFloat radius = 0;
    NSMutableArray<UIColor *> *inks = [NSMutableArray array];
    for (UICollectionViewCell *cell in theirs) {
        UILabel *t = nil; UIView *box = CLDChipBox(cell, &t);
        NSArray *saved = objc_getAssociatedObject(cell, kPaintSavedKey);
        UIColor *ink = saved ? saved[1] : t.textColor;
        [inks addObject:ink ?: UIColor.clearColor];
        if (t && !font) font = t.font;
        if (box && !radius) radius = box.layer.cornerRadius;
    }
    if (!gOpenFolder && theirs.count >= 2) {
        NSInteger odd = -1, oddCount = 0;
        for (NSUInteger i = 0; i < inks.count; i++) {
            NSUInteger same = 0;
            for (UIColor *c in inks) if ([c isEqual:inks[i]]) same++;
            if (same == 1) { odd = (NSInteger)i; oddCount++; }
        }
        for (NSUInteger i = 0; i < theirs.count; i++) {
            UILabel *t = nil; UIView *box = CLDChipBox(theirs[i], &t);
            if ((NSInteger)i == odd && oddCount == 1) { chosenLook.bg = box.backgroundColor; chosenLook.fg = t.textColor; }
            else if (!plainLook.fg || (NSInteger)i != odd) { plainLook.bg = box.backgroundColor; plainLook.fg = t.textColor; }
        }
    }
    // TikTok's chosen chip, dressed down while a folder is open (its own colours back when it is not)
    for (UICollectionViewCell *cell in theirs) {
        UILabel *t = nil; UIView *box = CLDChipBox(cell, &t);
        NSArray *saved = objc_getAssociatedObject(cell, kPaintSavedKey);
        BOOL chosen = chosenLook.fg && [(saved ? saved[1] : t.textColor) isEqual:chosenLook.fg];
        if (gOpenFolder && chosen && plainLook.fg) {
            if (!saved) objc_setAssociatedObject(cell, kPaintSavedKey, @[box.backgroundColor ?: (id)NSNull.null, t.textColor ?: (id)NSNull.null], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            box.backgroundColor = plainLook.bg;
            t.textColor = plainLook.fg;
        } else if (saved && !gOpenFolder) {
            box.backgroundColor = saved[0] == NSNull.null ? nil : saved[0];
            t.textColor = saved[1] == NSNull.null ? nil : saved[1];
            objc_setAssociatedObject(cell, kPaintSavedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
    NSMutableArray<CLDFolderChip *> *chips = objc_getAssociatedObject(cv, kChipsKey);
    if (!chips) { chips = [NSMutableArray array]; objc_setAssociatedObject(cv, kChipsKey, chips, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    while (chips.count > folders.count) { [chips.lastObject removeFromSuperview]; [chips removeLastObject]; }
    while (chips.count < folders.count) {
        CLDFolderChip *c = [CLDFolderChip buttonWithType:UIButtonTypeCustom];
        c.layer.cornerCurve = kCACornerCurveContinuous;
        c.contentEdgeInsets = UIEdgeInsetsMake(0, 14, 0, 14);
        [c addTarget:CLDChipTarget.class action:@selector(tap:) forControlEvents:UIControlEventTouchUpInside];
        [c addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:CLDChipTarget.class action:@selector(hold:)]];
        [chips addObject:c];
    }
    // where they go: right after TikTok's first chip, with TikTok's own spacing
    CGRect firstFrame = CGRectMake(first.center.x - first.bounds.size.width / 2 - first.transform.tx, first.center.y - first.bounds.size.height / 2,
                                   first.bounds.size.width, first.bounds.size.height);
    CGFloat gap = 8;
    if (theirs.count >= 2) {
        UICollectionViewCell *second = theirs[1];
        CGFloat sx = second.center.x - second.bounds.size.width / 2 - second.transform.tx;
        CGFloat g = sx - CGRectGetMaxX(firstFrame);
        if (g >= 0 && g <= 24) gap = g;
    }
    UIColor *acc = CLDTheme.shared.accentBright;
    CGFloat h = firstFrame.size.height ?: 32, y = firstFrame.origin.y, x = CGRectGetMaxX(firstFrame) + gap;
    if (!font) font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    for (NSUInteger i = 0; i < chips.count; i++) {
        CLDFolderChip *c = chips[i];
        c.folderID = folders[i][@"id"];
        BOOL on = [gOpenFolder isEqual:c.folderID];
        [c setImage:nil forState:UIControlStateNormal];
        [c setTitle:folders[i][@"name"] forState:UIControlStateNormal];
        c.accessibilityLabel = folders[i][@"name"];
        c.titleLabel.font = font;
        CLDChipPaint look = on ? chosenLook : plainLook;
        UIColor *fg = look.fg ?: (on ? acc : UIColor.labelColor), *bg = look.bg ?: (on ? [acc colorWithAlphaComponent:0.2] : [UIColor colorWithWhite:0.5 alpha:0.12]);
        [c setTitleColor:fg forState:UIControlStateNormal];
        c.backgroundColor = bg;
        c.layer.cornerRadius = radius > 0 ? radius : h / 2;
        CGFloat w = MIN(180, ceil([c sizeThatFits:CGSizeMake(400, h)].width));
        if (c.superview != cv) [cv addSubview:c];
        c.frame = CGRectMake(x, y, w, h);
        x += w + gap;
    }
    CGFloat shift = chips.count ? x - (CGRectGetMaxX(firstFrame) + gap) : 0;
    for (UICollectionViewCell *cell in cv.visibleCells) {
        NSInteger item = [cv indexPathForCell:cell].item;
        CGAffineTransform t = item > firstItem && shift > 0 ? CGAffineTransformMakeTranslation(shift, 0) : CGAffineTransformIdentity;
        if (!CGAffineTransformEqualToTransform(cell.transform, t)) cell.transform = t;
    }
    for (CLDFolderChip *c in chips) [cv bringSubviewToFront:c];
    CGFloat ours = [objc_getAssociatedObject(cv, kInsetKey) doubleValue];
    UIEdgeInsets in = cv.contentInset;
    if (fabs(ours - shift) > 0.5) {
        in.right += shift - ours;
        cv.contentInset = in;
        objc_setAssociatedObject(cv, kInsetKey, @(shift), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

%group Bar
%hook DMInboxFilterBarCell
- (void)layoutSubviews {
    %orig;
    @try { CLDLayoutChips((UIView *)self); } @catch (__unused NSException *e) {}
}
%end
%end

%group BarSelect
%hook DMInboxFilterBarCell
// A tap on one of TikTok's filters closes the open folder.
- (void)collectionView:(UICollectionView *)cv didSelectItemAtIndexPath:(NSIndexPath *)ip {
    if (gOpenFolder) { gOpenFolder = nil; dispatch_async(dispatch_get_main_queue(), ^{ CLDRefreshInbox(); }); }
    %orig;
}
%end
%end

#pragma mark - sheets

static void CLDFolderSheet(NSString *fid, UIView *from) {
    NSDictionary *f = CLDFolder(fid);
    UIViewController *vc = CLDHostVC(from);
    if (!f || !vc) return;
    NSString *sub = [NSString stringWithFormat:CLDL(@"Чатов в папке: %lu"), (unsigned long)CLDMembers(fid).count];
    [CLDSheet showActionsFrom:vc title:f[@"name"] subtitle:sub
                      actions:@[CLDL(@"Переименовать"), CLDL(@"Состав папки"), CLDL(@"Удалить папку")]
                      symbols:@[@"pencil", @"person.2", @"nosign"] destructive:2 onPick:^(NSInteger i) {
        if (i == 0) {
            [CLDSheet showTextFieldFrom:vc title:CLDL(@"Переименовать") placeholder:CLDL(@"Название папки") text:f[@"name"] onDone:^(NSString *text) {
                NSString *name = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
                if (!name.length) return;
                CLDUpdateFolder(fid, ^NSDictionary *(NSDictionary *o) { NSMutableDictionary *m = [o mutableCopy]; m[@"name"] = name; return m; });
                [gBar setNeedsLayout];
            }];
        } else if (i == 1) {
            CLDCompose(fid, from);
        } else if (i == 2) {
            [CLDSheet showConfirmFrom:vc title:[NSString stringWithFormat:CLDL(@"Удалить папку «%@»?"), f[@"name"]]
                              message:CLDL(@"Чаты останутся на месте") confirmTitle:CLDL(@"Удалить папку") cancelTitle:CLDL(@"Отмена") onConfirm:^{
                CLDUpdateFolder(fid, ^NSDictionary *(__unused NSDictionary *o) { return nil; });
                if ([gOpenFolder isEqual:fid]) gOpenFolder = nil;
                CLDRefreshInbox();
            }];
        }
    }];
}

// «Состав папки»: every chat TikTok has shown in the Inbox (and the folder's own, if TikTok has not loaded them yet),
// a switch each.
static void CLDCompose(NSString *fid, UIView *from) {
    NSDictionary *f = CLDFolder(fid);
    UIViewController *vc = CLDHostVC(from);
    if (!f || !vc) return;
    NSMutableArray<NSString *> *keys = [NSMutableArray arrayWithArray:gChatOrder ?: @[]];
    NSDictionary *names = [f[@"names"] isKindOfClass:NSDictionary.class] ? f[@"names"] : @{};
    for (NSString *k in CLDMembers(fid)) if (![keys containsObject:k]) [keys addObject:k];
    NSMutableArray *items = [NSMutableArray array], *states = [NSMutableArray array], *leads = [NSMutableArray array];
    NSArray *members = CLDMembers(fid);
    for (NSString *k in keys) {
        NSDictionary *c = gChats[k];
        [items addObject:c[@"name"] ?: names[k] ?: CLDL(@"Чат")];
        [states addObject:@([members containsObject:k])];
        UIImageView *av = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, 32, 32)];
        av.layer.cornerRadius = 16;
        av.clipsToBounds = YES;
        av.contentMode = UIViewContentModeScaleAspectFill;
        av.backgroundColor = [UIColor colorWithWhite:0.5 alpha:0.25];
        NSString *url = c[@"avatar"];
        if (url.length) { __weak UIImageView *w = av; CLDBadgeImage(url, ^(UIImage *img) { w.image = img; }); }
        [leads addObject:av];
    }
    [CLDSheet showSwitchListFrom:vc title:CLDL(@"Состав папки") subtitle:f[@"name"] items:items leads:leads states:states
                       emptyText:CLDL(@"Открой «Входящие» и пролистай чаты, они появятся здесь.") onToggle:^(NSInteger i, BOOL on) {
        if (i < 0 || i >= (NSInteger)keys.count) return;
        NSString *k = keys[(NSUInteger)i];
        NSString *nm = items[(NSUInteger)i];
        CLDUpdateFolder(fid, ^NSDictionary *(NSDictionary *o) {
            NSMutableDictionary *m = [o mutableCopy];
            NSMutableArray *mem = [([o[@"members"] isKindOfClass:NSArray.class] ? o[@"members"] : @[]) mutableCopy];
            NSMutableDictionary *nn = [([o[@"names"] isKindOfClass:NSDictionary.class] ? o[@"names"] : @{}) mutableCopy];
            if (on && ![mem containsObject:k]) { [mem addObject:k]; nn[k] = nm; }
            if (!on) { [mem removeObject:k]; [nn removeObjectForKey:k]; }
            m[@"members"] = mem; m[@"names"] = nn;
            return m;
        });
        CLDRefreshInbox();
    }];
}

%group FolderMenu
%hook AWEIMInboxDMSectionController
- (id)menuActionsFor:(id)chat {
    id orig = %orig;
    @try {
        NSString *key = CLDChatKey(chat);
        if (![orig isKindOfClass:NSArray.class] || ![(NSArray *)orig count] || !key) return orig;
        id u = CLDSafeKV(chat, @"peerUser");
        NSString *name = [CLDSafeKV(u, @"nickname") description] ?: gChats[key][@"name"];
        id mine = CLDFolderMenuEntry([(NSArray *)orig firstObject], key, name);
        if (mine) {   // 2.1.20: the fourth row, as in the reference (the end of a long menu was out of sight)
            NSMutableArray *m = [(NSArray *)orig mutableCopy];
            [m insertObject:mine atIndex:MIN((NSUInteger)3, m.count)];
            return m;
        }
    } @catch (__unused NSException *e) {}
    return orig;
}
%end
%end

%ctor {
    if (CLDModDisabled()) return;
    Class dm = NSClassFromString(@"AWEIMInboxDMSectionController");
    Method size = dm ? class_getInstanceMethod(dm, NSSelectorFromString(@"sizeForItemAtIndex:model:collectionViewSize:")) : NULL;
    const char *enc = size ? method_getTypeEncoding(size) : NULL;
    Class cell = NSClassFromString(@"AWEIMInboxChatCollectionViewCell");
    Class bar = NSClassFromString(@"_TtC17TikTokIMImplSwift20DMInboxFilterBarCell");
    BOOL sizeOK = enc && strncmp(enc, "{CGSize", 7) == 0;
    if (!sizeOK || !cell || !bar) { CLDLog(@"chat folders: off (TikTok's inbox differs: size %d cell %d bar %d)", sizeOK, cell != nil, bar != nil); return; }
    %init(Folders);
    Method mm = class_getInstanceMethod(dm, NSSelectorFromString(@"menuActionsFor:"));
    char mrt[4] = {0};
    if (mm) method_getReturnType(mm, mrt, sizeof mrt);
    if (mm && mrt[0] == '@' && method_getNumberOfArguments(mm) == 3) %init(FolderMenu);
    %init(Bar, DMInboxFilterBarCell = bar);
    if (class_getInstanceMethod(bar, @selector(collectionView:didSelectItemAtIndexPath:))) %init(BarSelect, DMInboxFilterBarCell = bar);
    CLDLog(@"chat folders: on");
}
