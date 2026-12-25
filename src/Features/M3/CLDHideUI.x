// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// «Скрытие интерфейса» (0.93, owner: «скрыть tako, скрывать разделы в верхнем таббаре, не ломая интерфейс;
// в настройках — минималистичное превью с анимацией, как будет выглядеть»).
//
//  hide.tako        TikTok's Tako (AI assistant): TikTok's own «show Tako?» questions are answered no while on.
//  hide.topTabs     titles (lowercased) of the top feed tabs to hide, plus "live" / "search" for the corner icons.
//  hide.topTabs.known  every title TikTok has shown (for the list in the menu).
//
// The top bar (0.97): a hidden tab is taken out of TikTok's own final tab list, so the bar, the pages and
// the indicator are TikTok's layout of the remaining tabs (see below). «Рекомендации» / «For You» can never
// be hidden, so the feed always has a tab.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <os/lock.h>
#import <objc/message.h>
#import "CLDSettings.h"
#import "CLDTheme.h"
#import "CLDLogger.h"

static NSString * const kHideTako = @"hide.tako";
static NSString * const kHideTabs = @"hide.topTabs";
static NSString * const kKnownTabs = @"hide.topTabs.known";

static BOOL CLDHideTakoOn(void) { return [CLDSettings.shared boolForKey:kHideTako]; }

// 19.12, 2.1.168 (owner, Saved 332048: «я в ленте вверху убирал «подписки, магазин», и при смене языка они появляются»):
// a hidden tab was remembered by its title in the language of the day, and a tab TikTok gives no key matched by that
// title only. The same tab's titles in the languages of the mod and TikTok's English one now count as one tab.
NSString *CLDTopTabCanon(NSString *title) {
    NSString *t = [title.lowercaseString stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    if (!t.length) return @"";
    static NSDictionary<NSString *, NSArray<NSString *> *> *same;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        same = @{
            @"following": @[@"подписки", @"following", @"підписки", @"падпіскі", @"abonnements", @"siguiendo"],
            @"shop": @[@"магазин", @"shop", @"крамниця", @"крама", @"tienda", @"boutique"],
            @"friends": @[@"друзья", @"friends", @"друзі", @"сябры", @"amigos", @"amis"],
            @"explore": @[@"интересное", @"explore", @"огляд", @"агляд", @"обзор", @"explorar"],
            @"community": @[@"сообщество", @"community", @"спільнота", @"супольнасць", @"комьюнити"],
            @"nearby": @[@"рядом", @"nearby", @"поруч", @"побач", @"поблизости"],
            @"stem": @[@"stem", @"наука"],
            @"live": @[@"live", @"эфиры", @"прямые эфиры", @"наживо", @"трансляции"],
        };
    });
    for (NSString *k in same) for (NSString *w in same[k]) if ([t isEqualToString:w]) return k;
    return t;
}
static NSSet<NSString *> *CLDHiddenTabs(void) {
    id a = [CLDSettings.shared objectForKey:kHideTabs];
    NSMutableSet *out = [NSMutableSet set];
    for (id t in [a isKindOfClass:NSArray.class] ? a : @[]) if ([t isKindOfClass:NSString.class]) [out addObject:CLDTopTabCanon(t)];
    return out;
}

NSString *CLDTopTabCanon(NSString *title);
static BOOL CLDIsHomeTab(NSString *t) {
    t = t.lowercaseString;
    return [t hasPrefix:@"рекоменд"] || [t isEqualToString:@"for you"] || [t hasPrefix:@"для вас"] || [t hasPrefix:@"рэкамендацыі"] || [t hasPrefix:@"рекомендац"];
}

static NSString *CLDItemTitle(UIView *item) {
    NSMutableArray *q = [NSMutableArray arrayWithObject:item];
    for (int n = 0; q.count && n < 40; n++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        if ([v isKindOfClass:UILabel.class] && ((UILabel *)v).text.length) return ((UILabel *)v).text;
        [q addObjectsFromArray:v.subviews];
    }
    return item.accessibilityLabel;
}

static void CLDRememberTab(NSString *title) {
    if (!title.length || CLDIsHomeTab(title)) return;
    NSString *t = title.lowercaseString;
    NSArray *known = [CLDSettings.shared objectForKey:kKnownTabs];
    if (![known isKindOfClass:NSArray.class]) known = @[];
    if ([known containsObject:t]) return;
    [CLDSettings.shared setObject:[known arrayByAddingObject:t] forKey:kKnownTabs];
}

// Titles for the menu: the tabs TikTok has shown (first letter capitalised), then the two corner icons.
NSArray<NSString *> *CLDTopTabsKnown(void) {
    NSArray *known = [CLDSettings.shared objectForKey:kKnownTabs];
    NSMutableArray *out = [NSMutableArray array];
    // one line per tab: the title it was last seen with (the current language)
    NSMutableDictionary<NSString *, NSNumber *> *at = [NSMutableDictionary dictionary];
    for (NSString *t in [known isKindOfClass:NSArray.class] ? known : @[]) {
        NSNumber *i = at[CLDTopTabCanon(t)];
        if (i) { out[i.unsignedIntegerValue] = t; continue; }
        at[CLDTopTabCanon(t)] = @(out.count);
        [out addObject:t];
    }
    if (![out containsObject:@"live"]) [out insertObject:@"live" atIndex:0];
    if (![out containsObject:@"search"]) [out addObject:@"search"];
    return out;
}

static NSArray<UIView *> *CLDTabItems(UIView *control) {
    id list = nil;
    @try { list = [control valueForKey:@"itemList"]; } @catch (__unused NSException *e) {}
    NSMutableArray<UIView *> *items = [NSMutableArray array];
    if ([list isKindOfClass:NSArray.class])
        for (id v in list) if ([v isKindOfClass:UIView.class]) [items addObject:v];
    return items;
}

#pragma mark - top bar: hidden tabs leave TikTok's own tab list

// 0.97 (owner: «верхний таббар съезжает, капсула неправильная — просто убирать скрытый раздел, таббар сам
// подстраивается»). Before, the items were moved by hand after TikTok's layout and the indicator was dragged
// after them — that drifted. Now a hidden tab is dropped from TikTok's final tab list
// (TTKMultiTabChannelManager), so TikTok builds the bar, the pages and the indicator for the remaining tabs
// itself. Both final lists (tab IDs and their entrance results) lose the same positions; when the two lists
// do not line up one-to-one nothing is dropped (the tab simply stays), never a mismatch between them.
// Tabs are known by title in the menu; the title → tab ID map is learned from the bar (item i ↔ ID i).

static NSString * const kTabKeys = @"hide.topTabs.keys";   // { lowercased title : TikTok tab ID }

@interface TTKMultiTabChannelManager : NSObject
- (id)p_finalTabsArrayAfterTabEnable;
- (id)p_finalTabsEntranceResultArrayAfterTabEnable;
- (id)finalTabsArray;
- (BOOL)refreshFinalTabs;
- (id)feedContainerDelegate;
@end

static NSHashTable *gManagers;      // weak: every live channel manager
static __thread int gBypass;        // >0: the hooks return TikTok's list untouched (used for the cross-check)

static NSString *CLDTabKey(id e) {
    if ([e isKindOfClass:NSString.class]) return e;
    if ([e isKindOfClass:NSNumber.class]) return [e stringValue];
    for (NSString *sel in @[@"topTabKey", @"itemKey", @"identifier", @"tabID", @"channelID"]) {
        if (![e respondsToSelector:NSSelectorFromString(sel)]) continue;
        id v = nil;
        @try { v = [e valueForKey:sel]; } @catch (__unused NSException *x) {}
        if ([v isKindOfClass:NSString.class] && [v length]) return v;
        if ([v isKindOfClass:NSNumber.class]) return [v stringValue];
    }
    return nil;
}

static NSSet<NSString *> *CLDHiddenKeys(void) {
    NSSet *titles = CLDHiddenTabs();
    if (!titles.count) return nil;
    NSDictionary *map = [CLDSettings.shared objectForKey:kTabKeys];
    if (![map isKindOfClass:NSDictionary.class]) return nil;
    NSMutableSet *keys = [NSMutableSet set];
    for (NSString *t in map) {   // every title the tab has had, in any language
        if (CLDIsHomeTab(t) || ![titles containsObject:CLDTopTabCanon(t)]) continue;
        id k = map[t];
        if ([k isKindOfClass:NSString.class] && [k length]) [keys addObject:k];
    }
    return keys.count ? keys : nil;
}

// Positions of hidden tabs in TikTok's (unfiltered) ID list.
static NSIndexSet *CLDDropIndexes(NSArray *ids, NSSet *hidden) {
    NSMutableIndexSet *drop = [NSMutableIndexSet indexSet];
    [ids enumerateObjectsUsingBlock:^(id e, NSUInteger i, __unused BOOL *stop) {
        NSString *k = CLDTabKey(e);
        if (k && [hidden containsObject:k]) [drop addIndex:i];
    }];
    if (drop.count >= ids.count) return nil;   // never an empty bar
    return drop.count ? drop : nil;
}

static void CLDLogOnce(NSString *what) {
    static NSMutableSet *said;
    if (!said) said = [NSMutableSet set];
    if ([said containsObject:what]) return;
    [said addObject:what];
    CLDLog(@"[hideui] %@", what);
}

// The tab item's own title / key (TikTokFeedTabItemControl.title / .tabKey), falling back to its label.
static NSString *CLDItemKey(UIView *item) {
    id k = nil;
    @try { k = [item valueForKey:@"tabKey"]; } @catch (__unused NSException *e) {}
    return [k isKindOfClass:NSString.class] && [k length] ? k : nil;
}
static NSString *CLDItemName(UIView *item) {
    id t = nil;
    @try { t = [item valueForKey:@"title"]; } @catch (__unused NSException *e) {}
    return [t isKindOfClass:NSString.class] && [t length] ? t : CLDItemTitle(item);
}
static BOOL CLDItemIsHidden(UIView *item, NSSet *hidden) {
    if (!hidden.count) return NO;
    NSString *t = CLDItemName(item).lowercaseString;
    return t.length && !CLDIsHomeTab(t) && [hidden containsObject:CLDTopTabCanon(t)];
}

// 0.98: title → key comes straight from every item (TikTokFeedTabItemControl.tabKey); 0.97 matched item i with
// final-list entry i, which never happened when TikTok served the bar from its cache (the map stayed empty and
// nothing was hidden — owner: «скрытие интерфейса не работает»).
static void CLDLearnTabKeys(NSArray<UIView *> *items) {
    NSDictionary *old = [CLDSettings.shared objectForKey:kTabKeys];
    NSMutableDictionary *map = [old isKindOfClass:NSDictionary.class] ? [old mutableCopy] : [NSMutableDictionary dictionary];
    BOOL changed = NO;
    for (UIView *it in items) {
        NSString *t = CLDItemName(it).lowercaseString, *k = CLDItemKey(it);
        if (!t.length || !k.length || [map[t] isEqual:k]) continue;
        map[t] = k; changed = YES;
    }
    if (changed) {
        [CLDSettings.shared setObject:map forKey:kTabKeys];
        CLDLog(@"[hideui] tab keys %@", map);
    }
}

// What the bar looks like vs. what is hidden — once per change, so a log shows exactly why a tab stayed.
static void CLDLogBar(NSArray<UIView *> *items, NSSet *hidden) {
    static NSString *last;
    NSMutableArray *parts = [NSMutableArray array];
    for (UIView *it in items) [parts addObject:[NSString stringWithFormat:@"%@=%@%@", CLDItemName(it), CLDItemKey(it) ?: @"?", CLDItemIsHidden(it, hidden) ? @"(hidden)" : @""]];
    NSString *line = [NSString stringWithFormat:@"bar [%@] hide %@", [parts componentsJoinedByString:@", "], hidden.allObjects];
    if ([line isEqualToString:last]) return;
    last = line;
    CLDLog(@"[hideui] %@", line);
}

// A swipe that lands on a hidden tab's page goes on to the next visible tab the same way (only needed when the
// tab could not be taken out of TikTok's list and is merely collapsed in the bar).
static NSInteger gLastIndex = -1;
static void CLDSkipHidden(UIView *control, NSInteger index) {
    NSArray<UIView *> *items = CLDTabItems(control);
    NSSet *hidden = CLDHiddenTabs();
    if (index < 0 || index >= (NSInteger)items.count || !hidden.count) { gLastIndex = index; return; }
    NSInteger from = gLastIndex;
    gLastIndex = index;
    if (!CLDItemIsHidden(items[(NSUInteger)index], hidden)) return;
    NSInteger dir = from >= 0 && from > index ? -1 : 1;
    NSInteger j = index + dir;
    while (j >= 0 && j < (NSInteger)items.count && CLDItemIsHidden(items[(NSUInteger)j], hidden)) j += dir;
    if (j < 0 || j >= (NSInteger)items.count) {
        j = index - dir;
        while (j >= 0 && j < (NSInteger)items.count && CLDItemIsHidden(items[(NSUInteger)j], hidden)) j -= dir;
    }
    if (j < 0 || j >= (NSInteger)items.count) return;
    UIView *target = items[(NSUInteger)j];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.08 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if ([target isKindOfClass:UIControl.class]) [(UIControl *)target sendActionsForControlEvents:UIControlEventTouchUpInside];
    });
}

static const void *kCollapsedKey = &kCollapsedKey;

%group HideTabs
%hook TTKMultiTabChannelManager
- (id)p_finalTabsArrayAfterTabEnable {
    id ids = %orig;
    @try {
        if (!gManagers) gManagers = [NSHashTable weakObjectsHashTable];
        [gManagers addObject:self];
        if (gBypass || ![ids isKindOfClass:NSArray.class]) return ids;
        if ([ids count]) CLDLogOnce([NSString stringWithFormat:@"final tabs: %@ entries, first %@ → key %@", @([ids count]),
                                     NSStringFromClass([[ids firstObject] class]), CLDTabKey([ids firstObject]) ?: @"?"]);
        NSSet *hidden = CLDHiddenKeys();
        NSIndexSet *drop = hidden ? CLDDropIndexes(ids, hidden) : nil;
        if (!drop) return ids;
        gBypass++;
        id ent = nil;
        @try { ent = [self p_finalTabsEntranceResultArrayAfterTabEnable]; } @finally { gBypass--; }
        if (ent && !([ent isKindOfClass:NSArray.class] && [ent count] == [ids count])) {
            CLDLogOnce([NSString stringWithFormat:@"lists differ (%@ ids, %@) — collapsing in the bar instead", @([ids count]), NSStringFromClass([ent class])]);
            return ids;
        }
        CLDLogOnce([NSString stringWithFormat:@"dropping %@ of %@ tabs from TikTok's list", @(drop.count), @([ids count])]);
        NSMutableArray *out = [ids mutableCopy];
        [out removeObjectsAtIndexes:drop];
        return out;
    } @catch (__unused NSException *e) {}
    return ids;
}
- (id)p_finalTabsEntranceResultArrayAfterTabEnable {
    id ent = %orig;
    @try {
        if (gBypass || ![ent isKindOfClass:NSArray.class]) return ent;
        NSSet *hidden = CLDHiddenKeys();
        if (!hidden) return ent;
        gBypass++;
        id ids = nil;
        @try { ids = [self p_finalTabsArrayAfterTabEnable]; } @finally { gBypass--; }
        if (![ids isKindOfClass:NSArray.class] || [ids count] != [ent count]) return ent;
        NSIndexSet *drop = CLDDropIndexes(ids, hidden);
        if (!drop) return ent;
        NSMutableArray *out = [ent mutableCopy];
        [out removeObjectsAtIndexes:drop];
        return out;
    } @catch (__unused NSException *e) {}
    return ent;
}
%end

// 2.1.48 (owner: «если в верхнем таббаре убрал вкладки, то вкладки, которые остались, должны быть посередине»): with tabs
// hidden, the row of the ones left (and TikTok's indicator with them: the whole holder of the items moves) is centred.
// Measured each layout without the shift, so it never adds up; nothing hidden: no shift.
// 23.12 (support chat: «почему отступ такой», only «Рекомендации» left and it stood at the right): the middle was the middle
// of TikTok's bar, not of the screen, and a bar as narrow as its only tab was left where TikTok puts it, beside the search.
// Now it is the screen's middle; a narrow bar is moved whole, so its touches go with it.
static const void *kCenterShiftKey = &kCenterShiftKey;
static CGFloat CLDShiftOf(UIView *v) { return objc_getAssociatedObject(v, kCenterShiftKey) ? v.transform.tx : 0; }
BOOL CLDTopRowShifted(UIView *row);   // CLDFeedTopTabs.x
void CLDTopRowLetGo(UIView *row);
static void CLDShift(UIView *v, CGFloat dx) {
    BOOL ours = objc_getAssociatedObject(v, kCenterShiftKey) != nil;
    if (!ours && dx != 0 && CLDTopRowShifted(v)) {   // moved by the tabs' own look, with every tab still there: one of the two keeps it
        dx += v.transform.tx;
        CLDTopRowLetGo(v);
        v.transform = CGAffineTransformIdentity;
    }
    if (!ours && (dx == 0 || !CGAffineTransformIsIdentity(v.transform))) return;   // TikTok's own transform: left alone
    if (ours && fabs(v.transform.tx - dx) < 0.5 && dx != 0) return;
    v.transform = dx != 0 ? CGAffineTransformMakeTranslation(dx, 0) : CGAffineTransformIdentity;
    objc_setAssociatedObject(v, kCenterShiftKey, dx != 0 ? @(dx) : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static void CLDCenterTabs(UIView *bar, NSArray<UIView *> *items, BOOL anyHidden) {
    UIView *holder = items.firstObject.superview;
    for (UIView *it in items) if (it.superview != holder) { holder = nil; break; }
    if (!holder || holder == bar || ![holder isDescendantOfView:bar]) return;
    if (!anyHidden) { CLDShift(holder, 0); CLDShift(bar, 0); return; }
    if (!bar.window) return;
    CGRect u = CGRectNull;
    for (UIView *it in items) if (it.alpha > 0.01 && !it.hidden && it.bounds.size.width > 1) u = CGRectUnion(u, [it convertRect:it.bounds toView:bar]);
    if (CGRectIsNull(u)) return;
    u.origin.x -= CLDShiftOf(holder);   // as TikTok put them
    CGFloat W = bar.window.bounds.size.width, room = bar.bounds.size.width;
    CGFloat dx = round(W / 2 - ([bar convertPoint:CGPointMake(CGRectGetMidX(u), 0) toView:nil].x - CLDShiftOf(bar)));
    if (fabs(dx) < 1) dx = 0;
    if (u.size.width <= room - 8) {   // there is room inside the bar: the titles move in it, never past its ends
        CLDShift(bar, 0);
        CLDShift(holder, MAX(4 - CGRectGetMinX(u), MIN(room - 4 - CGRectGetMaxX(u), dx)));
    } else {
        CLDShift(holder, 0);
        CLDShift(bar, room < W - 120 && u.size.width <= room + 8 ? dx : 0);   // else a row that scrolls: TikTok's place
    }
    static int told;
    if (told < 6 && dx != 0) { told++; CLDLog(@"[hideui] %@ tabs, titles %.0f wide in a bar of %.0f: off the middle by %.0f", @(items.count), u.size.width, room, dx); }
}
// TikTok may move the bar after it has laid it out (the LIVE corner comes or goes): looked at once more when that is done.
static void CLDCenterTabsSoon(UIView *bar) {
    static const void *kSoonKey = &kSoonKey;
    if (objc_getAssociatedObject(bar, kSoonKey)) return;
    objc_setAssociatedObject(bar, kSoonKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak UIView *wb = bar;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIView *b = wb;
        if (!b) return;
        objc_setAssociatedObject(b, kSoonKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        @try { CLDCenterTabs(b, CLDTabItems(b), CLDHiddenTabs().count > 0); } @catch (__unused NSException *e) {}
    });
}

// 24.12 (bug report 23.12, photo: «строка, где написано рекомендации и подписки, сдвинута вбок», the log measured the 29 pt each
// time and the row stayed): TikTok gives the row its frame again without a layout pass. UIKit reads a frame as what is seen,
// so on a shifted row it moved the centre back by the same 29 pt. The frame goes to the row as TikTok means it, unshifted.
%hook TikTokFeedFadeScrollView
- (void)setFrame:(CGRect)f {
    UIView *v = (UIView *)self;
    CGAffineTransform t = v.transform;
    BOOL ours = t.tx != 0 && t.a == 1 && t.d == 1 && (objc_getAssociatedObject(v, kCenterShiftKey) || CLDTopRowShifted(v));
    if (!ours) { %orig; return; }
    if (CGRectEqualToRect(f, v.frame)) return;   // its own frame, read a moment ago and given back
    v.transform = CGAffineTransformIdentity;
    %orig;
    v.transform = t;
}
%end

%hook TikTokFeedTabControl
// Fallback when the tab is still in TikTok's list: TikTok measures it as zero wide, so ITS layout closes the row
// and its indicator follows the real frames — nothing of ours moves items around (the 0.93 drift).
- (CGSize)p_tabItemSizeWithTabItem:(id)item fontSize:(unsigned long long)size contentEdgeInsets:(UIEdgeInsets)insets widthPercent:(double)percent {
    CGSize s = %orig;
    @try {
        if ([item isKindOfClass:UIView.class] && CLDItemIsHidden((UIView *)item, CLDHiddenTabs())) return CGSizeMake(0, s.height);
    } @catch (__unused NSException *e) {}
    return s;
}
- (void)layoutSubviews {
    %orig;
    @try {
        NSArray<UIView *> *items = CLDTabItems((UIView *)self);
        NSSet *hidden = CLDHiddenTabs();
        for (UIView *it in items) {
            CLDRememberTab(CLDItemName(it));
            BOOL hide = CLDItemIsHidden(it, hidden);
            BOOL was = [objc_getAssociatedObject(it, kCollapsedKey) boolValue];
            if (hide) {
                if (it.alpha != 0) it.alpha = 0;
                it.userInteractionEnabled = NO;
                if (!was) objc_setAssociatedObject(it, kCollapsedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            } else if (was) {
                it.alpha = 1;
                it.userInteractionEnabled = YES;
                objc_setAssociatedObject(it, kCollapsedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
        }
        CLDLearnTabKeys(items);
        if (hidden.count) CLDLogBar(items, hidden);
        CLDCenterTabs((UIView *)self, items, hidden.count > 0);
        if (hidden.count) CLDCenterTabsSoon((UIView *)self);
    } @catch (__unused NSException *e) {}
}
- (void)selectedItemAtIndex:(NSInteger)index transitionType:(NSInteger)type completion:(id)completion {
    %orig;
    @try { CLDSkipHidden((UIView *)self, index); } @catch (__unused NSException *e) {}
}
%end

// 0.106 (owner: «пофикси скрытие верхних вкладок»): a collapsed tab came back — TikTok's own selection / colour
// animations set the item's alpha again after our layout pass. A hidden tab's item stays at alpha 0, whoever asks.
%hook TikTokFeedTabItemControl
- (void)setAlpha:(CGFloat)a {
    @try { if (a > 0 && CLDItemIsHidden((UIView *)self, CLDHiddenTabs())) a = 0; } @catch (__unused NSException *e) {}
    %orig(a);
}
- (void)layoutSubviews {
    %orig;
    @try {
        UIView *me = (UIView *)self;
        if (CLDItemIsHidden(me, CLDHiddenTabs())) { if (me.alpha != 0) me.alpha = 0; me.userInteractionEnabled = NO; }
    } @catch (__unused NSException *e) {}
}
%end

// The corner icons (LIVE on the left, search on the right).
// 2.1.1 (owner: «эфиры в верхней строке при скрытии то появляются, то снова пропадают»): as with the tabs (0.106),
// TikTok's own fade animations set the corner's alpha back between our layout passes. The decision is kept on the
// view and every later alpha TikTok asks for is held at 0.
static const void *kCornerHiddenKey = &kCornerHiddenKey;
%hook TTKFeedTabCornerItemView
- (void)setAlpha:(CGFloat)a {
    if (a > 0 && [objc_getAssociatedObject(self, kCornerHiddenKey) boolValue]) a = 0;
    %orig(a);
}
- (void)setHidden:(BOOL)h {
    %orig(h || [objc_getAssociatedObject(self, kCornerHiddenKey) boolValue]);
}
- (void)layoutSubviews {
    %orig;
    @try {
        NSSet *h = CLDHiddenTabs();
        UIView *me = (UIView *)self;
        BOOL live = NO, search = NO, tako = NO;
        // 0.106 (owner: «пофикси скрытие Tako»): in 47.7 Tako also sits in a CORNER of the top bar (FeedTabCornerTakoItem,
        // beside LIVE / search) — only the old feed button was hidden. Any corner holding a Tako view goes with «Скрыть Tako».
        NSMutableArray<UIView *> *q = [NSMutableArray arrayWithArray:me.subviews];
        for (int k = 0; q.count && k < 60; k++) {
            UIView *s = q.firstObject; [q removeObjectAtIndex:0];
            NSString *n = NSStringFromClass(s.class);
            if ([n containsString:@"Live"]) live = YES;
            if ([n containsString:@"Search"]) search = YES;
            if ([n rangeOfString:@"Tako" options:NSCaseInsensitiveSearch].location != NSNotFound) tako = YES;
            [q addObjectsFromArray:s.subviews];
        }
        if (!tako) {
            NSString *ax = me.accessibilityLabel ?: me.accessibilityIdentifier;
            if (ax && [ax rangeOfString:@"tako" options:NSCaseInsensitiveSearch].location != NSNotFound) tako = YES;
        }
        BOOL hide = (live && [h containsObject:@"live"]) || (search && [h containsObject:@"search"]) || (tako && CLDHideTakoOn());
        BOOL was = [objc_getAssociatedObject(me, kCornerHiddenKey) boolValue];
        objc_setAssociatedObject(me, kCornerHiddenKey, hide ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (hide && me.alpha != 0) me.alpha = 0;
        else if (!hide && was) { me.alpha = 1; me.hidden = NO; }
        me.userInteractionEnabled = !hide;
    } @catch (__unused NSException *e) {}
}
%end
%end

#pragma mark - Tako

// 2.1.1 (owner: «скрытие тако не работает: должно скрывать его во всём TikTok»): every view whose class is Tako's
// (the TikTokTakoImpl module, or an entry point named …Tako… in another module: feed corner, right rail, search,
// comments) is hidden wherever it appears. The answer is cached per class — this runs on every view.
static BOOL CLDIsTakoClass(Class cls) {
    if (!cls) return NO;
    static NSMapTable<Class, NSNumber *> *cache;
    static os_unfair_lock lock = OS_UNFAIR_LOCK_INIT;
    os_unfair_lock_lock(&lock);
    if (!cache) cache = [NSMapTable mapTableWithKeyOptions:NSPointerFunctionsOpaqueMemory | NSPointerFunctionsOpaquePersonality valueOptions:NSPointerFunctionsStrongMemory];
    NSNumber *v = [cache objectForKey:cls];
    os_unfair_lock_unlock(&lock);
    if (v) return v.boolValue;
    const char *n = class_getName(cls);
    BOOL tako = n && (strcasestr(n, "tako") != NULL) && !strstr(n, "CLD");
    os_unfair_lock_lock(&lock);
    [cache setObject:@(tako) forKey:cls];
    os_unfair_lock_unlock(&lock);
    return tako;
}

// 23.12 (owner: «скрытие тако не работает»): hiding the finished views was not enough. TikTok 48.2 decides before it makes
// them, and draws Tako through views with no «Tako» in their names, so those stayed, and so did the room kept for the button.
// Every part of TikTok (feed, top tabs, search, inbox, comments, sharing, shop) asks its own plugin «is Tako shown here?»,
// the plugins ask TikTokTakoEntryInnerService, that one TikTokTakoService. With the switch on they all say no, and TikTok
// lays itself out as for an account without Tako. A method that is missing or answers with another type is left alone.
typedef struct { const char *cls; BOOL meta; const char *sel; } CLDTakoGate;
#define CLD_TAKO_GENERAL "shouldShowTakoEntranceForGeneralCondition"
#define CLD_TAKO_FEED "shouldShowTakoEntranceWithAwemeModel:referString:playlistPreviousPage:"
#define CLD_TAKO_FEED_DONE "shouldShowTakoEntranceWithAwemeModel:referString:playlistPreviousPage:completion:"
#define CLD_TAKO_COMMENT "shouldShowCommentTakoEntranceWithAwemeModel:referString:playlistPreviousPage:"
#define CLD_TAKO_TABS "shouldShowFYPTabOrSearchInflowTakoEntrance"
#define CLD_TAKO_INBOX "shouldShowTakoInboxEntrance"
#define CLD_TAKO_SEARCH "shouldShowTakoSmartSearchEntranceWith:"
#define CLD_TAKO_BUBBLE "shouldShowTakoPromptBubble"
#define CLD_TAKO_SHARE "shareTakoEntranceShouldShowWithContext:"
static const CLDTakoGate kTakoGates[] = {
    // Tako's own service
    {"TikTokTakoService", YES, CLD_TAKO_GENERAL}, {"TikTokTakoService", YES, CLD_TAKO_FEED}, {"TikTokTakoService", YES, CLD_TAKO_FEED_DONE},
    {"TikTokTakoService", YES, CLD_TAKO_COMMENT}, {"TikTokTakoService", YES, CLD_TAKO_TABS}, {"TikTokTakoService", YES, CLD_TAKO_INBOX},
    {"TikTokTakoService", YES, CLD_TAKO_SEARCH}, {"TikTokTakoService", YES, CLD_TAKO_BUBBLE},
    {"TikTokTakoEntryInnerService", NO, CLD_TAKO_GENERAL}, {"TikTokTakoEntryInnerService", NO, CLD_TAKO_FEED}, {"TikTokTakoEntryInnerService", NO, CLD_TAKO_FEED_DONE},
    {"TikTokTakoEntryInnerService", NO, CLD_TAKO_COMMENT}, {"TikTokTakoEntryInnerService", NO, CLD_TAKO_TABS}, {"TikTokTakoEntryInnerService", NO, CLD_TAKO_INBOX},
    {"TikTokTakoEntryInnerService", NO, CLD_TAKO_SEARCH}, {"TikTokTakoEntryInnerService", NO, CLD_TAKO_BUBBLE},
    {"TikTokTakoShareService", NO, CLD_TAKO_SHARE},
    // the feed and its tabs
    {"_TtC17TikTokFeedImplExt23FeedTakoEntryPluginImpl", NO, CLD_TAKO_TABS}, {"_TtC17TikTokFeedImplExt23FeedTakoEntryPluginImpl", NO, CLD_TAKO_FEED},
    {"_TtC26TikTokTabDataCenterImplExt32TabDataCenterTakoEntryPluginImpl", NO, CLD_TAKO_TABS},
    {"_TtC31TikTokFeedInteractionBizImplExt34FeedInteractionTakoEntryPluginImpl", NO, CLD_TAKO_FEED},
    {"_TtC31TikTokFeedInteractionBizImplExt34FeedInteractionTakoEntryPluginImpl", NO, CLD_TAKO_FEED_DONE},
    {"_TtC31TikTokFeedInteractionBizImplExt34FeedInteractionTakoEntryPluginImpl", NO, CLD_TAKO_BUBBLE},
    {"TTKFeedFYPBottomRightTakoEntranceComponent", NO, CLD_TAKO_FEED}, {"TTKFeedRightTakoElement", NO, CLD_TAKO_FEED},
    {"FeedTabCornerTakoItem", NO, "canShowWithPosition:"},
    {"TTKFeedBottomBarTakoManager", NO, "shouldShowWithData:"}, {"TTKFeedBottomBarTakoManager", NO, "shouldShowTakoBottomBarWith:"},
    {"TTKFeedBannerTakoAppearHandler", NO, "canDisplayBanner"},
    {"AWEAwemeModel", NO, "shouldShowTakoTag"},
    {"AWEPlayInteractionProgressManager", NO, "shouldShowTakoKeyPointDisplayMark"},
    {"AWEPlayInteractionProgressManager", NO, "shouldShowTakoKeyPointDisplayMarkWithCurrentModel"},
    {"TTKABTest", YES, "enableFeedShowTakoPromptBubble"}, {"TTKABTest", YES, "enableInflowAskTakoCard"},
    // search
    {"_TtC19TikTokSearchImplExt27SearchToTakoEntryPluginImpl", NO, CLD_TAKO_GENERAL}, {"_TtC19TikTokSearchImplExt27SearchToTakoEntryPluginImpl", NO, CLD_TAKO_INBOX},
    {"_TtC19TikTokSearchImplExt27SearchToTakoEntryPluginImpl", NO, CLD_TAKO_SEARCH}, {"_TtC19TikTokSearchImplExt27SearchToTakoEntryPluginImpl", NO, CLD_TAKO_BUBBLE},
    {"AWESearchViewController", NO, "shouldShowTakoButton"}, {"AWESearchSugManager", NO, "enableTakoSug"}, {"TTKSearchTabBar", NO, "canShowTakoEntrance"},
    {"TTKSearchVisualGeneralViewController", NO, "shouldShowTakoInputView"}, {"TTKSearchVisualTakoModel", NO, "canShowTakoCard"},
    {"TTKVisualSearchTagContainerView", NO, "shouldShowTakoBubbleFirstAtDefaultScene"},
    // the inbox
    {"_TtC19TikTokNoticeImplExt25NoticeTakoEntryPluginImpl", NO, CLD_TAKO_GENERAL}, {"_TtC19TikTokNoticeImplExt25NoticeTakoEntryPluginImpl", NO, CLD_TAKO_INBOX},
    {"AWENoticeModuleService", NO, CLD_TAKO_INBOX}, {"TikTokNoticeTemplateCellManager", NO, CLD_TAKO_GENERAL},
    // comments
    {"_TtC20TikTokCommentImplExt25CommentTakoGatePluginImpl", NO, CLD_TAKO_COMMENT}, {"_TtC20TikTokCommentImplExt25CommentTakoGatePluginImpl", NO, CLD_TAKO_GENERAL},
    {"_TtC24TikTokSocialImplSwiftExt25SocialTakoEntryPluginImpl", NO, "shouldShowTakoInCommentWithAweme:"},
    {"TTKCommentTakoGateHelper", YES, "shouldShowTakoInCommentWithAweme:"}, {"AWECommentListHeaderView", NO, "shouldShowTakoSuggestText"},
    {"TTKABTest", YES, "enableCommentTakoPrompt"}, {"TTKABTest", YES, "enableTakoQuickMention"},
    // sharing, the long press, the shop
    {"_TtC17TikTokShareBizExt29SharePanelTakoEntryPluginImpl", NO, "shouldShowSharePanelTakoEntry"},
    {"_TtC30TikTokCIShareCollectionImplExt36CIShareCollectionTakoSharePluginImpl", NO, CLD_TAKO_SHARE},
    {"_TtC26TikTokFeedLongPressImplExt32FeedLongPressTakoEntryPluginImpl", NO, CLD_TAKO_SHARE},
    {"_TtC29TikTokECommerceDependencyImpl28ECommerceTakoEntryPluginImpl", NO, CLD_TAKO_GENERAL},
    {"TTKECSaaSOnlyModuleService", NO, CLD_TAKO_GENERAL}, {"TikTokECPdpDataController", YES, "canShowTakoEntry"},
};
// The arguments go through as they came (raw registers: a method may have none, one or three of them).
static BOOL CLDCloseTakoGate(CLDTakoGate g) {
    Class c = objc_getClass(g.cls);
    if (c && g.meta) c = object_getClass(c);
    SEL sel = sel_registerName(g.sel);
    Method m = c ? class_getInstanceMethod(c, sel) : NULL;
    const char *types = m ? method_getTypeEncoding(m) : NULL;
    if (!types) return NO;
    IMP orig = method_getImplementation(m), mine = NULL;
    if (types[0] == 'B' || types[0] == 'q') {
        mine = imp_implementationWithBlock(^unsigned long(void *me, void *a, void *b, void *d) {
            if (CLDHideTakoOn()) return 0;
            return ((unsigned long (*)(void *, SEL, void *, void *, void *))orig)(me, sel, a, b, d);
        });
    } else if (types[0] == 'v' && strcmp(g.sel, CLD_TAKO_FEED_DONE) == 0 && strstr(types, "@?")) {
        mine = imp_implementationWithBlock(^void(void *me, void *a, void *b, void *d, void *done) {
            if (CLDHideTakoOn()) { if (done) ((__bridge void (^)(BOOL))done)(NO); return; }
            ((void (*)(void *, SEL, void *, void *, void *, void *))orig)(me, sel, a, b, d, done);
        });
    } else return NO;
    if (!class_addMethod(c, sel, mine, types)) method_setImplementation(m, mine);
    return YES;
}
static void CLDCloseTakoGates(void) {
    NSUInteger n = sizeof(kTakoGates) / sizeof(kTakoGates[0]), closed = 0;
    NSMutableArray<NSString *> *absent = [NSMutableArray array];
    for (NSUInteger i = 0; i < n; i++) {
        if (CLDCloseTakoGate(kTakoGates[i])) closed++;
        else [absent addObject:[NSString stringWithFormat:@"%s %s", kTakoGates[i].cls, kTakoGates[i].sel]];
    }
    CLDLog(@"[hideui] Tako: %lu of %lu questions answered by the switch%@", (unsigned long)closed, (unsigned long)n,
           absent.count ? [@", not found: " stringByAppendingString:[absent componentsJoinedByString:@"; "]] : @"");
}

// Tako's guide pop-ups and tips over the feed («спроси Tako») go with it.
static const void *kTakoWishKey = &kTakoWishKey;   // on a Tako view the mod hid: whether TikTok itself wanted it hidden
%group HideTakoTips
%hook UIView
- (void)didMoveToWindow {
    %orig;
    if (!CLDHideTakoOn() || !((UIView *)self).window) return;
    static Class a, b, c;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        a = objc_getClass("_TtC14TikTokTakoImpl22TakoEntranceGuidePopup");
        b = objc_getClass("_TtC14TikTokTakoImpl25TakoEntranceGuideTipsView");
        c = objc_getClass("_TtC14TikTokTakoImpl21TakoShortcutGuideView");
    });
    if ((a && [self isKindOfClass:a]) || (b && [self isKindOfClass:b]) || (c && [self isKindOfClass:c]) || CLDIsTakoClass(object_getClass(self))) {
        UIView *me = (UIView *)self;
        BOOL was = me.hidden;
        me.hidden = YES;
        if (!objc_getAssociatedObject(me, kTakoWishKey)) objc_setAssociatedObject(me, kTakoWishKey, @(was), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        me.userInteractionEnabled = NO;
    }
}
// TikTok shows its entry points again on its own (setHidden:NO): a Tako view stays hidden while the switch is on.
- (void)setHidden:(BOOL)h {
    if (!h && CLDHideTakoOn() && CLDIsTakoClass(object_getClass(self))) {
        h = YES;
        objc_setAssociatedObject(self, kTakoWishKey, @NO, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    %orig(h);
}
%end
%end

// 0.107 / 2.0 (owner: «чтобы скрытие тако также скрывало чат с ним в разделе входящие»): Tako's chat is a bot chat
// (AWEIMChatModel.isBotChat) named Tako. It is left out of the inbox lists TikTok draws (the page lists of
// AWEIMInboxDataManager); getAllChatModels — what the streak reads — stays untouched. A cell that still shows it
// (served from elsewhere) is emptied.
// 23.12: TikTok knows Tako's account by its id (AWEIMTikBotService, the name inside TikTok is «TikBot»); its shown name may be
// translated or empty until the account is loaded, and then the chat stayed. The name is only the fallback now.
static BOOL CLDIsTakoChat(id chat) {
    if (!chat) return NO;
    static Class bots;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ bots = objc_getClass("AWEIMTikBotService"); });
    SEL byUser = NSSelectorFromString(@"isTikBotUserWithUid:"), peer = NSSelectorFromString(@"peerID");
    if ([bots respondsToSelector:byUser] && [chat respondsToSelector:peer]) {
        @try {
            id uid = ((id (*)(id, SEL))objc_msgSend)(chat, peer);
            if ([uid isKindOfClass:NSString.class] && ((BOOL (*)(id, SEL, id))objc_msgSend)(bots, byUser, uid)) return YES;
        } @catch (__unused NSException *e) {}
    }
    BOOL bot = NO;
    @try { bot = [[chat valueForKey:@"isBotChat"] boolValue]; } @catch (__unused NSException *e) {}
    NSString *name = nil;
    @try { id n = [chat valueForKey:@"name"]; if ([n isKindOfClass:NSString.class]) name = n; } @catch (__unused NSException *e) {}
    if (!name) @try { id u = [chat valueForKey:@"peerUser"]; id n = [u valueForKey:@"nickname"]; if ([n isKindOfClass:NSString.class]) name = n; } @catch (__unused NSException *e) {}
    return bot && name && [name rangeOfString:@"tako" options:NSCaseInsensitiveSearch].location != NSNotFound;
}
// 2.1.4 (owner: «фильтры Входящих»): group chats can be left out of the inbox too (inbox.hideGroups).
static BOOL CLDIsGroupChat(id chat) {
    @try {
        for (NSString *k in @[@"isGroupChat", @"isGroup"]) if ([chat respondsToSelector:NSSelectorFromString(k)] && [[chat valueForKey:k] boolValue]) return YES;
    } @catch (__unused NSException *e) {}
    return NO;
}
static id CLDWithoutTako(id list) {
    BOOL groups = [CLDSettings.shared boolForKey:@"inbox.hideGroups"];
    if ((!CLDHideTakoOn() && !groups) || ![list isKindOfClass:NSArray.class]) return list;
    NSIndexSet *idx = [(NSArray *)list indexesOfObjectsPassingTest:^BOOL(id o, __unused NSUInteger i, __unused BOOL *st) {
        return (CLDHideTakoOn() && CLDIsTakoChat(o)) || (groups && CLDIsGroupChat(o));
    }];
    if (!idx.count) return list;
    NSMutableArray *m = [list mutableCopy];
    [m removeObjectsAtIndexes:idx];
    CLDLogOnce(@"Tako chat left out of the inbox");
    return m;
}
// 24.12 (Saved 337291: «посмотрел все уведомления, а всё равно остаётся 3 непрочитанных»): a chat the mod leaves out of the
// inbox (Tako's, groups) still counted on the inbox button, and there was no row to read it from. Its unread messages are
// taken off TikTok's own count.
BOOL CLDInboxLeftOut(id chat) {
    return (CLDHideTakoOn() && CLDIsTakoChat(chat)) || ([CLDSettings.shared boolForKey:@"inbox.hideGroups"] && CLDIsGroupChat(chat));
}
// 25.12: TikTok asks its count for several tabs and bubbles in a row, and each question went through all the chats: one answer
// serves the whole turn of the main loop (this runs on the main thread only).
static void CLDLeftOutUnread(NSInteger *messages, NSInteger *chats) {
    static NSInteger keptMessages, keptChats;
    static BOOL kept;
    if (kept) { *messages = keptMessages; *chats = keptChats; return; }
    *messages = *chats = 0;
    if (!CLDHideTakoOn() && ![CLDSettings.shared boolForKey:@"inbox.hideGroups"]) return;
    Class m = objc_getClass("AWEIMInboxDataManager");
    SEL shared = @selector(sharedInstance), all = NSSelectorFromString(@"getAllChatModels");
    id inbox = [m respondsToSelector:shared] ? ((id (*)(id, SEL))objc_msgSend)(m, shared) : nil;
    NSArray *list = [inbox respondsToSelector:all] ? ((id (*)(id, SEL))objc_msgSend)(inbox, all) : nil;
    if (![list isKindOfClass:NSArray.class]) return;
    for (id c in list) {
        @try {
            NSInteger n = [c respondsToSelector:NSSelectorFromString(@"unreadCount")] ? [[c valueForKey:@"unreadCount"] integerValue] : 0;
            if (n <= 0 || n > 100000 || !CLDInboxLeftOut(c)) continue;
            if ([c respondsToSelector:NSSelectorFromString(@"mute")] && [[c valueForKey:@"mute"] boolValue]) continue;   // TikTok does not count it
            *messages += n; (*chats)++;
        } @catch (__unused NSException *e) {}
    }
    keptMessages = *messages; keptChats = *chats; kept = YES;
    dispatch_async(dispatch_get_main_queue(), ^{ kept = NO; });
}
static NSInteger CLDCountShown(id me, NSInteger n) {
    if (n <= 0 || !NSThread.isMainThread) return n;
    NSInteger messages, chats;
    CLDLeftOutUnread(&messages, &chats);
    if (!messages) return n;
    // TikTok counts messages or chats, by its own switch: the one its number is nearer to is what is taken off
    SEL cm = NSSelectorFromString(@"inboxUnreadCount"), cc = NSSelectorFromString(@"inboxUnreadConversationCount");
    NSInteger am = [me respondsToSelector:cm] ? ((NSInteger (*)(id, SEL))objc_msgSend)(me, cm) : n;
    NSInteger ac = [me respondsToSelector:cc] ? ((NSInteger (*)(id, SEL))objc_msgSend)(me, cc) : am;
    NSInteger left = MAX(0, n - (labs(n - ac) < labs(n - am) ? chats : messages));
    static int told;
    if (told++ < 3) CLDLog(@"inbox count: %ld, of it in chats left out %ld in %ld → %ld", (long)n, (long)messages, (long)chats, (long)left);
    return left;
}
%group InboxCount
%hook CLDUnreadInfo
- (NSInteger)countForNumber:(id)item { return CLDCountShown(self, %orig); }
%end
%end

%group HideTakoInbox
%hook AWEIMInboxDataManager
- (id)getChatModelsWithPageID:(id)pid { return CLDWithoutTako(%orig); }
- (id)getGeneralPageChatModels { return CLDWithoutTako(%orig); }
- (id)getAllChatModelsWithType:(long long)type { return CLDWithoutTako(%orig); }
- (id)getRecentChatModelsWithLimitCount:(long long)count { return CLDWithoutTako(%orig); }
%end
%hook AWEIMInboxChatCollectionViewCell
- (void)layoutSubviews {
    %orig;
    @try {
        UIView *me = (UIView *)self;
        BOOL tako = CLDHideTakoOn() && CLDIsTakoChat([(id)self valueForKey:@"chat"]);
        if (me.hidden != tako) me.hidden = tako;
    } @catch (__unused NSException *e) {}
}
%end
%end

%group HideTako
%hook TTKFeedTakoEntranceButton
- (void)setHidden:(BOOL)hidden { %orig(CLDHideTakoOn() ? YES : hidden); }
- (void)didMoveToWindow { %orig; if (CLDHideTakoOn()) ((UIView *)self).hidden = YES; }
- (void)layoutSubviews { %orig; if (CLDHideTakoOn() && !((UIView *)self).hidden) ((UIView *)self).hidden = YES; }
%end
%end

#pragma mark - animated mini previews for the menu

// The top bar in miniature: a chip per visible tab, the selection pill flowing between them (hidden tabs
// fade out of the row, the rest close up).
UIView *CLDTopTabsPreview(void) {
    CLDTheme *t = CLDTheme.shared;
    UIView *v = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 62, 26)];
    v.userInteractionEnabled = NO;
    NSSet *hidden = CLDHiddenTabs();
    NSArray *known = CLDTopTabsKnown();
    NSInteger shown = 1;   // «Рекомендации» always
    for (NSString *k in known) if (![k isEqualToString:@"live"] && ![k isEqualToString:@"search"] && ![hidden containsObject:CLDTopTabCanon(k)]) shown++;
    shown = MAX(1, MIN(shown, 4));
    CGFloat w = 11, gap = 3, total = shown * w + (shown - 1) * gap, x0 = (62 - total) / 2;
    CALayer *pill = [CALayer layer];
    pill.backgroundColor = [t.accentBright colorWithAlphaComponent:0.35].CGColor;
    pill.cornerRadius = 4;
    pill.frame = CGRectMake(x0 - 2, 9, w + 4, 8);
    [v.layer addSublayer:pill];
    for (NSInteger i = 0; i < shown; i++) {
        CALayer *c = [CALayer layer];
        c.backgroundColor = [t.textMuted colorWithAlphaComponent:0.6].CGColor;
        c.cornerRadius = 1.5;
        c.frame = CGRectMake(x0 + i * (w + gap), 11.5, w, 3);
        [v.layer addSublayer:c];
    }
    BOOL liveOn = ![hidden containsObject:@"live"], searchOn = ![hidden containsObject:@"search"];
    for (int side = 0; side < 2; side++) {
        if ((side == 0 && !liveOn) || (side == 1 && !searchOn)) continue;
        CALayer *d = [CALayer layer];
        d.backgroundColor = [t.textMuted colorWithAlphaComponent:0.5].CGColor;
        d.cornerRadius = 2.5;
        d.frame = CGRectMake(side == 0 ? 1 : 56, 10.5, 5, 5);
        [v.layer addSublayer:d];
    }
    if (shown > 1) {
        CAKeyframeAnimation *a = [CAKeyframeAnimation animationWithKeyPath:@"position.x"];
        NSMutableArray *vals = [NSMutableArray array];
        for (NSInteger i = shown - 1; i >= 0; i--) [vals addObject:@(x0 + i * (w + gap) + w / 2)];
        for (NSInteger i = 1; i < shown; i++) [vals addObject:@(x0 + i * (w + gap) + w / 2)];
        a.values = vals;
        a.duration = 0.9 * vals.count;
        a.repeatCount = HUGE_VALF;
        a.calculationMode = kCAAnimationCubic;
        [pill addAnimation:a forKey:@"cld.flow"];
    }
    return v;
}

// The feed's right column in miniature; Tako (the lowest bubble) breathes when shown, is gone when hidden.
UIView *CLDTakoPreview(void) {
    CLDTheme *t = CLDTheme.shared;
    UIView *v = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 44, 26)];
    v.userInteractionEnabled = NO;
    for (int i = 0; i < 3; i++) {
        CALayer *c = [CALayer layer];
        c.backgroundColor = [t.textMuted colorWithAlphaComponent:0.55].CGColor;
        c.cornerRadius = 2.5;
        c.frame = CGRectMake(30, 2 + i * 6.5, 5, 5);
        [v.layer addSublayer:c];
    }
    CALayer *tako = [CALayer layer];
    tako.backgroundColor = t.accentBright.CGColor;
    tako.cornerRadius = 3.5;
    tako.frame = CGRectMake(29, 19, 7, 7);
    [v.layer addSublayer:tako];
    CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"opacity"];
    if (CLDHideTakoOn()) {
        a.fromValue = @0.9; a.toValue = @0; a.duration = 1.4; a.repeatCount = HUGE_VALF;
        tako.opacity = 0;
    } else {
        a.fromValue = @0.45; a.toValue = @1; a.duration = 0.9; a.autoreverses = YES; a.repeatCount = HUGE_VALF;
    }
    [tako addAnimation:a forKey:@"cld.tako"];
    return v;
}

static void CLDHideRefresh(UIView *v, int depth, BOOL tabsChanged) {
    NSString *n = NSStringFromClass(v.class);
    if (tabsChanged && [n isEqualToString:@"TikTokFeedTabControl"]) {
        // TikTok measures the items again (a hidden one comes out zero wide, a shown one gets its width back).
        if ([v respondsToSelector:NSSelectorFromString(@"forceUpdateLayout")]) ((void (*)(id, SEL))objc_msgSend)(v, NSSelectorFromString(@"forceUpdateLayout"));
        [v setNeedsLayout];
    }
    if ([n isEqualToString:@"TTKFeedTabCornerItemView"]) [v setNeedsLayout];   // LIVE / search / Tako corners
    if (CLDIsTakoClass(v.class)) {
        NSNumber *wish = objc_getAssociatedObject(v, kTakoWishKey);
        if (CLDHideTakoOn()) {
            if (!v.hidden) { objc_setAssociatedObject(v, kTakoWishKey, @NO, OBJC_ASSOCIATION_RETAIN_NONATOMIC); v.hidden = YES; }
        } else if (wish) {   // switched off: as TikTok had it
            objc_setAssociatedObject(v, kTakoWishKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            v.hidden = wish.boolValue;
            v.userInteractionEnabled = YES;
        }
    }
    if (depth > 0) for (UIView *s in v.subviews) CLDHideRefresh(s, depth - 1, tabsChanged);
}

// A change of the hidden tabs: TikTok rebuilds its final tab list (its own refresh, the same one it runs when
// the server changes the tabs). YES when the set changed since the last call.
static BOOL CLDRefreshTabsIfChanged(void) {
    static NSSet *last;
    NSSet *now = CLDHiddenTabs();
    if (!last) { last = now; return NO; }
    if ([now isEqualToSet:last]) return NO;
    last = now;
    for (TTKMultiTabChannelManager *m in gManagers.allObjects) {
        @try {
            if ([m respondsToSelector:@selector(refreshFinalTabs)]) {
                BOOL changed = [m refreshFinalTabs];
                CLDLog(@"[hideui] refreshFinalTabs -> %d", changed);
            }
        } @catch (NSException *e) { CLDLog(@"[hideui] refresh failed: %@", e.reason); }
    }
    return YES;
}

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;   // 2.1.1 version gate: a revoked version installs nothing
    // A change in the menu shows at once (the corner icons re-lay out; Tako comes back only when switched off).
    [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) {
        BOOL tabs = CLDRefreshTabsIfChanged();
        for (UIWindow *w in UIApplication.sharedApplication.windows) CLDHideRefresh(w, 22, tabs);
    }];
    dispatch_async(dispatch_get_main_queue(), ^{ (void)CLDRefreshTabsIfChanged(); });   // remember the starting set
    if (objc_getClass("TikTokFeedTabControl") && objc_getClass("TTKFeedTabCornerItemView") && objc_getClass("TTKMultiTabChannelManager") && objc_getClass("TikTokFeedFadeScrollView")) %init(HideTabs);
    Class tako = objc_getClass("TTKFeedTakoEntranceButton");
    if (tako) %init(HideTako);
    if (objc_getClass("AWEIMInboxDataManager") && objc_getClass("AWEIMInboxChatCollectionViewCell")) %init(HideTakoInbox);
    Class unread = objc_getClass("_TtC17TikTokIMImplSwift29UnreadConversationInfoManager");
    if (unread && [unread instancesRespondToSelector:@selector(countForNumber:)]) %init(InboxCount, CLDUnreadInfo = unread);
    CLDCloseTakoGates();
    %init(HideTakoTips);   // 2.1.1: every Tako view, not only the guides (they exist in every 47.x)
}
