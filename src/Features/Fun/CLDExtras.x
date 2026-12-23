// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// 0.45 batch (owner's list 0.42):
//  • «Офлайн-видео» (offline.count: 0 = TikTok's own choice, else 1000 / 2500 / 5000 / 100000):
//    TikTok's offline mode keeps its target in +[AWEOfflineVideoConfigUtils shouldDownloadCount]
//    and clamps through +getFinalCountWithCount:; with our count set both answer it. How many
//    videos really arrive is still up to TikTok's downloader and server.
//  • PiP that survives scrolling (pip.keep): TikTok enters picture-in-picture through
//    +[AWEAwemeInteractionManager pictureInPicture:enterFrom:enterMethod:panelSource:completion:]
//    and stops it when the next video plays. When PiP was on and TikTok itself stopped it
//    (-[AVPictureInPictureController stopPictureInPicture]), the next video shown in the feed
//    re-enters PiP with the same parameters. Closing PiP with its own ✕ (not a programmatic
//    stop) ends it for good.
//  • «Удалить все репосты» (Развлечения, double confirmation, cancellable): on the own
//    profile's «Репосты» tab the loaded videos go one by one to TikTok's own
//    -[TTKRepostDeleter deleteWithModel:], scrolling the list to make TikTok load more.
#import "../../UI/Components/CLDGlyph.h"
#import "CLDWavyRing.h"
#import <UIKit/UIKit.h>
#import <AVKit/AVKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDSafeKV.h"
#import "CLDSettings.h"
#import "CLDLogger.h"
#import "CLDLoc.h"
#import "CLDSheet.h"
#import "CLDPanel.h"
#import "CLDDownloadHUD.h"
#import "CLDDownloader.h"
#import "CLDTheme.h"
#import "CLDRegistry.h"

static id CLDKV(id o, NSString *k) {
    if (!o) return nil;
    return CLDSafeKV(o, k);
}

#pragma mark - offline count

static long long CLDOfflineCount(void) {
    long long n = [[CLDSettings.shared objectForKey:@"offline.count"] longLongValue];
    return n >= 1000 ? n : 0;
}

%hook AWEOfflineVideoConfigUtils
+ (long long)shouldDownloadCount {
    long long n = CLDOfflineCount();
    return n ?: %orig;
}
+ (int)getFinalCountWithCount:(int)count {
    long long n = CLDOfflineCount();
    return n ? (int)MIN(n, (long long)INT_MAX) : %orig;
}
%end

void CLDOfflineApply(long long n) {
    [CLDSettings.shared setQuietObject:@(n) forKey:@"offline.count"];
    Class c = NSClassFromString(@"AWEOfflineVideoConfigUtils");
    SEL s = NSSelectorFromString(@"setShouldDownloadCount:");
    if (n && [c respondsToSelector:s]) ((void (*)(id, SEL, long long))objc_msgSend)(c, s, n);
    CLDLog(@"offline: target %lld videos", n);
}

#pragma mark - PiP that keeps going

static BOOL gPipWanted = NO;
static CFAbsoluteTime gPipStoppedByApp = 0;
static id gPipFrom, gPipMethod, gPipSource;
static __weak id gPipAweme;

%hook AWEAwemeInteractionManager
+ (void)pictureInPicture:(id)aweme enterFrom:(id)from enterMethod:(id)method panelSource:(id)source completion:(id)completion {
    %orig;
    if (![CLDSettings.shared boolForKey:@"pip.keep"]) return;
    gPipWanted = YES;
    gPipAweme = aweme;
    gPipFrom = from; gPipMethod = method; gPipSource = source;
}
%end

%hook AVPictureInPictureController
- (void)stopPictureInPicture {
    if (gPipWanted) gPipStoppedByApp = CFAbsoluteTimeGetCurrent();
    %orig;
}
- (void)startPictureInPicture {
    gPipStoppedByApp = 0;
    %orig;
}
%end

static void CLDPipFollow(id aweme) {
    if (!gPipWanted || !aweme || aweme == gPipAweme || ![CLDSettings.shared boolForKey:@"pip.keep"]) return;
    // Only after TikTok closed PiP itself (the scroll) — not after the user's ✕.
    if (gPipStoppedByApp == 0 || CFAbsoluteTimeGetCurrent() - gPipStoppedByApp > 4.0) {
        if (gPipStoppedByApp == 0) return;
        gPipWanted = NO;
        return;
    }
    gPipAweme = aweme;
    __weak id wa = aweme;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        id a = wa;
        Class c = NSClassFromString(@"AWEAwemeInteractionManager");
        SEL s = NSSelectorFromString(@"pictureInPicture:enterFrom:enterMethod:panelSource:completion:");
        if (!a || ![c respondsToSelector:s]) return;
        @try { ((void (*)(id, SEL, id, id, id, id, id))objc_msgSend)(c, s, a, gPipFrom, gPipMethod, gPipSource, nil); }
        @catch (NSException *e) { CLDLog(@"pip: re-enter failed %@", e.reason); }
        CLDLog(@"pip: followed to the next video");
    });
}

%hook AWEPlayInteractionAuthorElement
- (void)containerWillDisplay {
    %orig;
    @try { CLDPipFollow(CLDKV(CLDKV(self, @"viewModel"), @"model")); } @catch (__unused NSException *e) {}
}
%end

#pragma mark - delete all reposts

static BOOL gDeleting = NO, gCancel = NO;   // gCancel stays set until the next run starts
static NSString *CLDRepostAwemeID(id a);

static UICollectionView *CLDFindRepostList(UIView *root, int depth) {
    if ([root isKindOfClass:UICollectionView.class] && root.window) {
        for (UIView *c in ((UICollectionView *)root).visibleCells) {
            NSString *n = NSStringFromClass(c.class);
            if ([n containsString:@"Repost"] || [n containsString:@"UserWork"]) return (UICollectionView *)root;
        }
    }
    if (depth <= 0) return nil;
    for (UIView *s in root.subviews) { UICollectionView *cv = CLDFindRepostList(s, depth - 1); if (cv) return cv; }
    return nil;
}

static id CLDAwemeOfCell(UIView *cell) {
    for (NSString *k in @[@"aweme", @"awemeModel", @"model", @"viewModel"]) {
        id v = CLDKV(cell, k);
        if ([v isKindOfClass:NSClassFromString(@"AWEAwemeModel")]) return v;
        id inner = CLDKV(v, @"aweme") ?: CLDKV(v, @"model");
        if ([inner isKindOfClass:NSClassFromString(@"AWEAwemeModel")]) return inner;
    }
    return nil;
}

// 22.12 (owner: «проверь удаление репостов, оно должно быть 1в1 как в эталоне»). The reference's order: a page of the menu's
// colour with the wavy ring, «Считаем ваши репосты...» and the number under it; the page goes and a window asks; the page again,
// «Удаляем ваши репосты...»; at the end the page goes and a window says how many of how many went. One repost at a time through
// TikTok's own undo, 1.5 s between two, a stop after three refusals in a row.
// TikTok's deleter (-[TTKRepostDeleter deleteWithModel:]) takes a TTKUpvoteDataControllerDeleteModel {upvote, awemeModel}.
// Leaving the app pauses the run (iOS stops the app), coming back goes on.
@interface CLDRepostWindow : UIWindow
@property (nonatomic, strong) UILabel *words;
@property (nonatomic, strong) UIButton *cancel;
@end
@implementation CLDRepostWindow
@end
@interface CLDRepostPage : UIViewController
@end
@implementation CLDRepostPage
- (UIStatusBarStyle)preferredStatusBarStyle {
    CGFloat lum = 0;
    [CLDTheme.shared.bg getWhite:&lum alpha:NULL];
    return lum < 0.5 ? UIStatusBarStyleLightContent : UIStatusBarStyleDarkContent;
}
@end

static CLDRepostWindow *gRepostWin;
static NSUInteger gRepostOK = 0, gRepostFail = 0;
static BOOL gPaused = NO;
static BOOL gCounting = NO;
static NSMutableArray *gRepostAll;   // the counted reposts (the videos), in the list's order
static NSMutableSet *gRepostSeen;
// The words under the ring. While it deletes, the second line says how far it is, as the count's second line does.
static void CLDRepostUI(void) {
    if (gCancel) return;   // «Останавливаем...» stays
    NSUInteger total = gRepostAll.count;
    NSString *second = gCounting ? (total ? [NSString stringWithFormat:@"%lu", (unsigned long)total] : nil)
                     : total ? [NSString stringWithFormat:CLDL(@"%lu из %lu"), (unsigned long)gRepostOK, (unsigned long)total]
                     : [NSString stringWithFormat:@"%lu", (unsigned long)gRepostOK];
    NSString *first = gCounting ? CLDL(@"Считаем ваши репосты...") : CLDL(@"Удаляем ваши репосты...");
    gRepostWin.words.text = second ? [NSString stringWithFormat:@"%@\n%@", first, second] : first;
}
static void CLDRepostClose(void) {
    UIWindow *w = gRepostWin;
    if (!w) return;
    gRepostWin = nil;
    [UIView animateWithDuration:0.2 animations:^{ w.alpha = 0; } completion:^(__unused BOOL f) { w.hidden = YES; }];
}
static void CLDRepostSay(NSString *message) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [[[[CLDPanel withTitle:CLDL(@"Репосты")] text:message] primary:CLDL(@"Понятно") keepOpen:NO tap:nil] show];
    });
}
// The end of a run that deleted: how many of how many, and why it stopped, if it did.
static void CLDRepostFinish(NSString *why) {
    gDeleting = NO;
    gCounting = NO;
    NSUInteger total = gRepostAll.count ?: gRepostOK + gRepostFail;
    CLDLog(@"reposts: deleted %lu of %lu, refused %lu%@%@", (unsigned long)gRepostOK, (unsigned long)total, (unsigned long)gRepostFail, why ? @": " : @"", why ?: @"");
    CLDRepostClose();
    NSString *line = [NSString stringWithFormat:CLDL(@"Удалено репостов: %lu / %lu"), (unsigned long)gRepostOK, (unsigned long)total];
    CLDRepostSay(why.length ? [NSString stringWithFormat:@"%@\n%@", line, why] : line);
}
// Waits, but not past a cancel and not while the app is away.
static void CLDRepostWait(double seconds, void (^then)(void)) {
    if (gCancel || (seconds <= 0 && !gPaused)) { then(); return; }
    double step = MIN(0.1, MAX(0.05, seconds));
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(step * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ CLDRepostWait(gPaused ? seconds : seconds - step, then); });
}

static id CLDRepostDeleter(void) {
    Class svc = NSClassFromString(@"TTKUpvoteService");
    id service = [svc respondsToSelector:@selector(sharedService)] ? ((id (*)(id, SEL))objc_msgSend)(svc, @selector(sharedService)) : nil;
    id d = [service respondsToSelector:@selector(repostDeleter)] ? ((id (*)(id, SEL))objc_msgSend)(service, @selector(repostDeleter)) : nil;
    if (!d) {
        Class dc = NSClassFromString(@"TTKRepostDeleter");
        if ([dc respondsToSelector:@selector(shared)]) d = ((id (*)(id, SEL))objc_msgSend)(dc, @selector(shared));
    }
    return [d respondsToSelector:NSSelectorFromString(@"deleteWithModel:")] ? d : nil;
}

static id CLDUpvoteFromManager(NSString *aid);
static BOOL CLDHasRepostID(id upvote) {
    id u = CLDKV(upvote, @"upvoteID");
    return [u isKindOfClass:NSString.class] && [(NSString *)u length] > 0;
}

static NSUInteger gRefusedInRow = 0;   // 2.1.12: three answers missing in a row → TikTok has stopped taking them
static NSUInteger gSkipped = 0;        // reposts TikTok gave no repost id for
// 2.1.16 (owner: «удаление репостов должно работать всегда, принцип работы из эталон бери»). the reference takes each repost's
// own id from the list (item, repost id, carrier) and takes them back one by one. Here a video whose repost model TikTok
// had not loaded yet was skipped. Now its repost data is loaded first — TikTok's own data controller of the video
// (+[TTKUpvoteDataController dataControllerWithAwemeId:], -refreshWithInsertId:completion:) — and your repost read from it.
static void CLDFetchMyUpvote(NSString *aid, void (^done)(id up)) {
    id up = CLDUpvoteFromManager(aid);
    if (up && CLDHasRepostID(up)) { done(up); return; }
    Class dcc = NSClassFromString(@"TTKUpvoteDataController");
    SEL mk = NSSelectorFromString(@"dataControllerWithAwemeId:");
    id dc = nil;
    @try { dc = [dcc respondsToSelector:mk] ? ((id (*)(id, SEL, id))objc_msgSend)(dcc, mk, aid) : nil; } @catch (__unused NSException *e) {}
    id mine = CLDKV(dc, @"myUpvote");
    if (mine && CLDHasRepostID(mine)) { done(mine); return; }
    SEL rf = NSSelectorFromString(@"refreshWithInsertId:completion:");
    if (![dc respondsToSelector:rf]) { done(nil); return; }
    __block BOOL answered = NO;
    void (^fin)(void) = ^{
        if (answered) return;
        answered = YES;
        id m = CLDKV(dc, @"myUpvote");
        done(CLDHasRepostID(m) ? m : nil);
    };
    void (^cb)(void) = ^{ dispatch_async(dispatch_get_main_queue(), fin); };   // its arguments are not needed
    @try { ((void (*)(id, SEL, id, id))objc_msgSend)(dc, rf, nil, cb); } @catch (__unused NSException *e) { fin(); return; }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(6 * NSEC_PER_SEC)), dispatch_get_main_queue(), fin);
}
static void CLDDeleteWith(id deleter, id aweme, NSString *aid, id up, void (^then)(void)) {
    __block BOOL finished = NO;
    void (^settle)(BOOL, NSString *) = ^(BOOL deleted, NSString *why) {
        if (finished) return;
        finished = YES;
        if (deleted) { gRepostOK++; gRefusedInRow = 0; }
        else {
            gRepostFail++; gRefusedInRow++;
            if (gRepostFail <= 5) CLDLog(@"reposts: %@ refused, %@", aid, why);
        }
        CLDRepostUI();
        then();
    };
    @try {
        id m = [NSClassFromString(@"TTKUpvoteDataControllerDeleteModel") new];
        [m setValue:up forKey:@"upvote"];
        [m setValue:aweme forKey:@"awemeModel"];
        [m setValue:@YES forKey:@"notShowToast"];
        // 22.12: the kind is 1 for a repost made from a comment and 0 for every other carrier, as TikTok's own menu sets it
        // (it sent the carrier's number itself).
        NSInteger carrier = [CLDKV(up, @"carrierType") integerValue];
        @try { [m setValue:@(carrier == 1 ? 1 : 0) forKey:@"upvoteType"]; } @catch (__unused NSException *e) {}
        Class tc = NSClassFromString(@"TTKUpvoteTrackContext");
        if (tc) @try { [m setValue:[tc new] forKey:@"trackerContext"]; } @catch (__unused NSException *e) {}
        // 22.12: TikTok calls it with the error of its request, nil when the server took the repost back
        // (-[TTKUpvoteDataController deleteWithModel:], which puts the repost back on the video when there is one). Any call
        // used to count as deleted, so a server that refused still gave «удалено».
        void (^done)(NSError *) = ^(NSError *error) {
            NSString *why = error ? [NSString stringWithFormat:@"%@ %ld", error.domain, (long)error.code] : nil;
            dispatch_async(dispatch_get_main_queue(), ^{ settle(why == nil, why); });
        };
        [m setValue:done forKey:@"completion"];
        ((void (*)(id, SEL, id))objc_msgSend)(deleter, NSSelectorFromString(@"deleteWithModel:"), m);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(20 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ settle(NO, @"no answer in 20 s"); });
    } @catch (NSException *e) { settle(NO, e.reason); }
}

static void CLDRepostDeleteBatch(NSArray *awemes, NSUInteger i, NSMutableSet *done, void (^next)(void));
static double gRepostPause;
// TikTok without a list manager: the videos of the «Репосты» tab on the screen, a screenful after a screenful.
static void CLDDeleteStep(UICollectionView *cv, NSMutableSet *done, int idle) {
    if (gCancel) { CLDRepostFinish(CLDL(@"Остановлено")); return; }
    if (!cv.window) { CLDRepostFinish(CLDL(@"Список репостов закрыт — остановлено")); return; }
    NSMutableArray *fresh = [NSMutableArray array];
    for (UIView *c in cv.visibleCells) {
        id a = CLDAwemeOfCell(c);
        NSString *aid = CLDRepostAwemeID(a);
        if (aid.length && ![done containsObject:aid]) [fresh addObject:a];
    }
    if (fresh.count) { CLDRepostDeleteBatch(fresh, 0, done, ^{ CLDDeleteStep(cv, done, 0); }); return; }
    if (idle >= 4) { CLDRepostFinish(nil); return; }
    // Scroll on: TikTok loads the next page of the list.
    CGFloat maxY = MAX(0, cv.contentSize.height - cv.bounds.size.height);
    [cv setContentOffset:CGPointMake(0, MIN(maxY, cv.contentOffset.y + cv.bounds.size.height)) animated:NO];
    CLDRepostWait(1, ^{ CLDDeleteStep(cv, done, idle + 1); });
}

// 2.1.6 (owner: «удалить репосты не работает, вылезает ошибка «открой …» (не видно, что открыть)»). It needed the
// profile's «Репосты» tab to be on screen under the mod's menu, and said so in a one-line toast that was cut off. Now
// the list is loaded by TikTok's own repost list data manager (TTKUserProfileUpvoteItemListDataManager for your uid,
// the same one the tab uses), page by page, wherever you start it; each video's own upvote data controller gives the
// delete model. The visible list is only a fallback, and every message is shown in full in the progress window.
// 2.1.47 (owner: «удаления репостов должно работать даже без захода во вкладку»): the manager was never made, because
// +[AWEUserModel currentUser] is not in TikTok 47.9, so every run fell back to the list on screen. The uid now comes
// from the registry (the logged-in account), and a new manager is made after an account switch.
static id gRepostMgr;   // 2.1.55: dropped before each first page, so a run starts from TikTok's first fetch again
static id CLDRepostManager(void) {
    static NSString *mgrUID;
    id mgr = gRepostMgr;
    NSString *uid = [CLDRegistry.shared currentUID];
    if (mgr && (!uid.length || [uid isEqualToString:mgrUID])) return mgr;
    Class c = NSClassFromString(@"TTKUserProfileUpvoteItemListDataManager");
    SEL init = NSSelectorFromString(@"initWithUserID:");
    if (!c || !uid.length || ![c instancesRespondToSelector:init]) {
        CLDLog(@"reposts: no list manager (class %d, uid %d)", c != nil, uid.length > 0);
        return nil;
    }
    mgr = ((id (*)(id, SEL, id))objc_msgSend)([c alloc], init, uid);
    gRepostMgr = mgr;
    mgrUID = uid;
    @try {
        [mgr setValue:@YES forKey:@"isCurrentUser"];
        [mgr setValue:@YES forKey:@"isProfile"];
        [mgr setValue:@50 forKey:@"pageSize"];   // as many as the reference asks for
    } @catch (__unused NSException *e) {}
    return mgr;
}

// 2.1.62 (the server's reports: «refresh gave 0 videos (9 items)»): TikTok 48 wraps each repost in a model of another
// shape, and none of the four names held the video. The video is now looked for in every object field of the item, two
// levels deep (its Objective-C object fields), whatever the wrapper is called.
static id CLDAwemeIn(id obj, int depth) {
    Class am = NSClassFromString(@"AWEAwemeModel");
    if (!obj || !am) return nil;
    if ([obj isKindOfClass:am]) return obj;
    for (NSString *k in @[@"aweme", @"awemeModel", @"item", @"model", @"feedItem", @"originAweme", @"upvoteAweme"]) {
        id v = CLDKV(obj, k);
        if ([v isKindOfClass:am]) return v;
    }
    if (depth <= 0 || [obj isKindOfClass:NSString.class] || [obj isKindOfClass:NSNumber.class]) return nil;
    for (Class c = object_getClass(obj); c && c != NSObject.class; c = class_getSuperclass(c)) {
        unsigned n = 0;
        Ivar *ivs = class_copyIvarList(c, &n);
        for (unsigned i = 0; i < n; i++) {
            const char *t = ivar_getTypeEncoding(ivs[i]);
            id v = nil;
            if (t && t[0] == '@') v = object_getIvar(obj, ivs[i]);   // Objective-C object fields only (never a raw pointer)
            if (!v || v == obj || ![v isKindOfClass:NSObject.class] || [v isKindOfClass:NSArray.class] || [v isKindOfClass:NSDictionary.class]) continue;
            id found = CLDAwemeIn(v, depth - 1);
            if (found) { free(ivs); return found; }
        }
        free(ivs);
    }
    return nil;
}
static id CLDAwemeOfItem(id item) { return CLDAwemeIn(item, 2); }
// 2.1.79 (reports: «items are AWEAwemeModel — no video found in them»): the repost list's videos come without awemeId; their
// number is itemID / groupID there
static NSString *CLDRepostAwemeID(id a) {
    for (NSString *k in @[@"awemeId", @"awemeID", @"itemID", @"groupID"]) {
        id v = CLDKV(a, k);
        NSString *s = [v isKindOfClass:NSString.class] ? v : [v respondsToSelector:@selector(stringValue)] ? [v stringValue] : nil;
        if (s.length && ![s isEqualToString:@"0"]) return s;
    }
    return nil;
}

// One page from the manager: refresh (the first, or again once a page is through: the deleted ones are gone from it),
// or the next page. `done` gets the videos the manager now holds, or nil when it never answered.
// 2.1.55 (owner: «не работает удаление репостов, возьми механизм из эталона»; a report: «Репостов нет — deleted 0»): the
// list stayed empty — the repost tab starts with -initFetchWithCompletion:, and -refreshWithCompletion: on a manager that
// never fetched gave nothing. Like the reference (TikTok's own list call, page by page, then one take-back at a time with
// a pause and a stop after three refusals): a fresh manager, its first fetch, then -loadMoreWithCompletion:. The videos
// are read from every place the manager keeps them (its data source, its data controllers).
static void CLDRepostLoad(BOOL more, void (^done)(NSArray *awemes)) {
    if (!more) gRepostMgr = nil;
    id mgr = CLDRepostManager();
    SEL sel = NSSelectorFromString(more ? @"loadMoreWithCompletion:" : @"initFetchWithCompletion:");
    if (!more && ![mgr respondsToSelector:sel]) sel = NSSelectorFromString(@"refreshWithCompletion:");
    if (![mgr respondsToSelector:sel]) { done(nil); return; }
    __block BOOL answered = NO;
    void (^finish)(void) = ^{
        if (answered) return;
        answered = YES;
        NSMutableArray *out = [NSMutableArray array];
        NSMutableSet *seen = [NSMutableSet set];
        void (^add)(id) = ^(id it) {
            id a = CLDAwemeOfItem(it);
            NSString *aid = a ? CLDRepostAwemeID(a) : nil;
            if (a && aid.length && ![seen containsObject:aid]) { [seen addObject:aid]; [out addObject:a]; }
        };
        // 24.12 (reports: 1675 and 5751 reposts, the screen stood 0.6–2.4 s on every page): a page after the first reads only what
        // came with it, and the controllers are looked through only when the list itself gave nothing
        static NSUInteger readTo;
        id src = CLDKV(mgr, @"dataSource");
        if ([src isKindOfClass:NSArray.class]) {
            NSArray *items = src;
            NSUInteger from = more && readTo <= items.count ? readTo : 0;
            for (NSUInteger i = from; i < items.count; i++) add(items[i]);
            readTo = items.count;
            if (out.count || from) {
                CLDLog(@"reposts: %@, %lu new (%lu in the list)", more ? @"next page" : @"first page", (unsigned long)out.count, (unsigned long)items.count);
                done(out);
                return;
            }
        } else readTo = 0;
        id dcs = CLDKV(mgr, @"dataControllers");
        if ([dcs isKindOfClass:NSSet.class] || [dcs isKindOfClass:NSArray.class]) for (id dc in dcs) add(dc);
        id map = CLDKV(mgr, @"dataControllerMap");
        if ([map isKindOfClass:NSDictionary.class]) for (id dc in [(NSDictionary *)map allValues]) add(dc);
        // 2.1.62: by id, through the manager's own data controllers (the map's keys are the videos' ids)
        if (!out.count && [map isKindOfClass:NSDictionary.class] && [mgr respondsToSelector:NSSelectorFromString(@"dataControllerWithAwemeID:")])
            for (id key in [(NSDictionary *)map allKeys]) {
                if (![key isKindOfClass:NSString.class]) continue;
                id dc = ((id (*)(id, SEL, id))objc_msgSend)(mgr, NSSelectorFromString(@"dataControllerWithAwemeID:"), key);
                add(dc);
            }
        if (!out.count && [src isKindOfClass:NSArray.class] && [(NSArray *)src count]) {
            static int told;
            if (told++ < 2) CLDLog(@"reposts: items are %@ — no video found in them", NSStringFromClass([[(NSArray *)src firstObject] class]));
        }
        CLDLog(@"reposts: %@ gave %lu videos (%lu items)", more ? @"next page" : @"refresh", (unsigned long)out.count,
               (unsigned long)([src isKindOfClass:NSArray.class] ? [(NSArray *)src count] : 0));
        done(out);
    };
    // The completion's arguments differ between builds: the block takes none (extra ones are ignored by the calling
    // convention) and reads the manager's own state afterwards.
    void (^cb)(void) = ^{ dispatch_async(dispatch_get_main_queue(), finish); };
    @try { ((void (*)(id, SEL, id))objc_msgSend)(mgr, sel, cb); } @catch (NSException *e) { CLDLog(@"reposts: load failed %@", e.reason); }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(10 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (answered) return;
        answered = YES;
        done(nil);
    });
}

static id CLDUpvoteFromManager(NSString *aid) {
    id mgr = CLDRepostManager();
    SEL s = NSSelectorFromString(@"dataControllerWithAwemeID:");
    id dc = [mgr respondsToSelector:s] ? ((id (*)(id, SEL, id))objc_msgSend)(mgr, s, aid) : nil;
    return CLDKV(dc, @"myUpvote");
}

// 2.1.80 (owner: «удаление репостов не пофикшено»; the reference reads each repost's id from the same list call): the page's
// videos go to TikTok's own batch preload of reposts with your account as the one to include, so each video's data controller
// holds your repost (with its id) before the take-back — no request per video.
static void CLDRepostPreload(NSArray *awemes, void (^then)(void)) {
    Class svc = NSClassFromString(@"TTKUpvoteService");
    id service = nil;
    @try {
        for (NSString *k in @[@"sharedService", @"sharedInstance", @"shared"])
            if (!service && [svc respondsToSelector:NSSelectorFromString(k)]) service = ((id (*)(id, SEL))objc_msgSend)(svc, NSSelectorFromString(k));
    } @catch (__unused NSException *e) {}
    SEL pre = NSSelectorFromString(@"preloadUpvotes:isForced:bizExtra:insertUid:upvoteScene:completion:");
    NSString *me = [CLDRegistry.shared currentUID];
    if (![service respondsToSelector:pre] || !awemes.count || !me.length) { CLDLog(@"reposts: no batch preload (%d)", service != nil); then(); return; }
    __block BOOL went = NO;
    void (^go)(void) = ^{ if (went) return; went = YES; then(); };
    void (^cb)(void) = ^{ dispatch_async(dispatch_get_main_queue(), go); };
    @try {
        ((void (*)(id, SEL, id, BOOL, id, id, NSInteger, id))objc_msgSend)(service, pre, awemes, YES, nil, me, 0, cb);
        CLDLog(@"reposts: asked TikTok for your reposts of %lu videos at once", (unsigned long)awemes.count);
    } @catch (NSException *e) { CLDLog(@"reposts: batch preload failed %@", e.reason); go(); return; }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(6 * NSEC_PER_SEC)), dispatch_get_main_queue(), go);
}

static void CLDRepostDeleteBatch(NSArray *awemes, NSUInteger i, NSMutableSet *done, void (^next)(void)) {
    if (gCancel) { CLDRepostFinish(CLDL(@"Остановлено")); return; }
    if (gRefusedInRow >= 3) {
        CLDRepostFinish(CLDL(@"TikTok перестал отвечать на запросы. Подождите немного и запустите ещё раз."));
        return;
    }
    if (gPaused) { CLDRepostWait(0.1, ^{ CLDRepostDeleteBatch(awemes, i, done, next); }); return; }
    id deleter = CLDRepostDeleter();
    if (!deleter) { CLDRepostFinish(CLDL(@"В этой версии TikTok удаление репостов недоступно.")); return; }
    while (i < awemes.count) {
        NSString *aid = CLDRepostAwemeID(awemes[i]);
        if (aid.length && ![done containsObject:aid]) break;
        i++;
    }
    if (i >= awemes.count) { next(); return; }
    id a = awemes[i];
    NSString *aid = CLDRepostAwemeID(a);
    [done addObject:aid];
    CLDFetchMyUpvote(aid, ^(id up) {
        if (gCancel || !up) {
            if (!up) gSkipped++;
            CLDRepostDeleteBatch(awemes, i + 1, done, next);
            return;
        }
        // 2.1.132 (the designer's «Как удалять»): «Все сразу» starts with a short breath between two; 24.12: it grows as soon as
        // the server is seen to skip some (CLDRepostTake)
        CLDDeleteWith(deleter, a, aid, up, ^{ CLDRepostWait(gRepostPause, ^{ CLDRepostDeleteBatch(awemes, i + 1, done, next); }); });
    });
}

// Every repost, a page after a page, before anything is taken back (the reference's count). A first page that fails is a
// failure; a later one ends the count with what is sure. It ends when TikTok says there is no more, or after six pages in a
// row that brought nothing new (the server leaves gone or private videos out of a page).
static void CLDRepostCount(int page, int barren, void (^done)(BOOL failed)) {
    if (gCancel) { done(NO); return; }
    CLDRepostLoad(page > 0, ^(NSArray *awemes) {
        if (gCancel) { done(NO); return; }
        if (!awemes) { done(page == 0); return; }
        NSUInteger before = gRepostAll.count;
        for (id a in awemes) {
            NSString *aid = CLDRepostAwemeID(a);
            if (aid.length && ![gRepostSeen containsObject:aid]) { [gRepostSeen addObject:aid]; [gRepostAll addObject:a]; }
        }
        int nowBarren = gRepostAll.count == before ? barren + 1 : 0;
        CLDRepostUI();
        id mgr = CLDRepostManager();
        BOOL more = [CLDKV(mgr, @"loadmoreHasMore") boolValue] || (page == 0 && [CLDKV(mgr, @"refreshHasMore") boolValue]);
        if (!more || nowBarren >= 6 || page >= 400) {
            CLDLog(@"reposts: %lu counted in %d pages", (unsigned long)gRepostAll.count, page + 1);
            done(NO);
            return;
        }
        CLDRepostCount(page + 1, nowBarren, done);
    });
}
// 24.12 (Saved 337289: «Удалено репостов: 1246 / 1246», and three were gone; the report says every request came back with no
// error, 0.6 s apiece): TikTok's server answers «fine» to requests that come too fast and does nothing. So after every twenty
// the server is asked for your reposts of the same videos again. One that is back was not deleted: it leaves the count, the
// pause grows, and it goes once more. Three parts in a row that stay whole end the run with the reason.
static double gRepostPause = 1.5;
static int gStuckParts = 0;
static BOOL CLDMyRepostStands(NSString *aid) {
    Class dcc = NSClassFromString(@"TTKUpvoteDataController");
    SEL mk = NSSelectorFromString(@"dataControllerWithAwemeId:");
    id dc = nil;
    @try { dc = [dcc respondsToSelector:mk] ? ((id (*)(id, SEL, id))objc_msgSend)(dcc, mk, aid) : nil; } @catch (__unused NSException *e) {}
    return CLDHasRepostID(CLDKV(dc, @"myUpvote")) || CLDHasRepostID(CLDUpvoteFromManager(aid));
}
static void CLDRepostTake(NSArray *part, int turn, void (^then)(void)) {
    NSUInteger before = gRepostOK;
    CLDRepostPreload(part, ^{ CLDRepostDeleteBatch(part, 0, [NSMutableSet set], ^{
        NSUInteger took = gRepostOK - before;
        if (!took || gCancel) { then(); return; }
        NSMutableArray *gone = [NSMutableArray array];   // TikTok's own copy says «no repost of yours» now
        for (id a in part) if (!CLDMyRepostStands(CLDRepostAwemeID(a))) [gone addObject:a];
        CLDRepostWait(2, ^{ CLDRepostPreload(gone, ^{
            NSMutableArray *back = [NSMutableArray array];
            for (id a in gone) if (CLDMyRepostStands(CLDRepostAwemeID(a))) [back addObject:a];
            if (!back.count) { gStuckParts = 0; then(); return; }
            gRepostOK -= MIN(gRepostOK, back.count);
            gRepostPause = MIN(8, MAX(1.5, gRepostPause) * 2);
            CLDLog(@"reposts: %lu of %lu came back from the server, the pause is %.1f s now", (unsigned long)back.count, (unsigned long)part.count, gRepostPause);
            CLDRepostUI();
            if (turn < 2) { CLDRepostWait(gRepostPause * 2, ^{ CLDRepostTake(back, turn + 1, then); }); return; }
            gRepostFail += back.count;
            if (back.count * 2 >= part.count) gStuckParts++;
            then();
        }); });
    }); });
}
// the counted list, twenty at a time: TikTok's batch preload of your reposts for them, then one take-back after another
static void CLDRepostPart(NSUInteger from) {
    if (gCancel) { CLDRepostFinish(CLDL(@"Остановлено")); return; }
    if (gStuckParts >= 3) { CLDRepostFinish(CLDL(@"TikTok перестал отвечать на запросы. Подождите немного и запустите ещё раз.")); return; }
    NSUInteger n = gRepostAll.count;
    if (from >= n) {
        CLDRepostFinish(gSkipped && !gRepostOK ? [NSString stringWithFormat:CLDL(@"TikTok не отдал номера репостов: %lu. Отправь баг-репорт сразу после этого — журнал уйдёт с ним."), (unsigned long)gSkipped] : nil);
        return;
    }
    NSArray *part = [gRepostAll subarrayWithRange:NSMakeRange(from, MIN((NSUInteger)20, n - from))];
    CLDRepostTake(part, 0, ^{ CLDRepostPart(from + part.count); });
}

static void CLDShowRepostWindow(void) {
    UIWindowScene *scene = nil;
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes)
        if ([sc isKindOfClass:UIWindowScene.class]) { scene = (UIWindowScene *)sc; if (sc.activationState == UISceneActivationStateForegroundActive) break; }
    if (!scene) return;
    CLDTheme *t = CLDTheme.shared;
    CLDRepostWindow *w = [[CLDRepostWindow alloc] initWithWindowScene:scene];
    w.windowLevel = UIWindowLevelAlert + 20;
    UIViewController *vc = [CLDRepostPage new];
    vc.view.backgroundColor = [t.bg colorWithAlphaComponent:1];
    w.rootViewController = vc;
    CLDWavyRing *ring = [CLDWavyRing new];
    ring.color = t.menuAccent;
    ring.accessibilityLabel = CLDL(@"Удаление репостов");
    [ring.widthAnchor constraintEqualToConstant:56].active = YES;
    [ring.heightAnchor constraintEqualToConstant:56].active = YES;
    w.words = [UILabel new];
    w.words.font = [t bodyFontOfSize:18 weight:UIFontWeightRegular];
    w.words.textColor = t.textPrimary;
    w.words.textAlignment = NSTextAlignmentCenter;
    w.words.numberOfLines = 0;
    UIButton *cancel = [UIButton buttonWithType:UIButtonTypeSystem];
    [cancel setTitle:CLDL(@"Отмена") forState:UIControlStateNormal];
    cancel.titleLabel.font = [t bodyFontOfSize:15 weight:UIFontWeightMedium];
    [cancel setTitleColor:t.menuAccent forState:UIControlStateNormal];
    cancel.contentEdgeInsets = UIEdgeInsetsMake(0, 24, 0, 24);
    cancel.layer.cornerRadius = 24;
    cancel.layer.borderWidth = 1;
    cancel.layer.borderColor = [t.textPrimary colorWithAlphaComponent:0.4].CGColor;
    [cancel.heightAnchor constraintEqualToConstant:48].active = YES;
    [cancel.widthAnchor constraintGreaterThanOrEqualToConstant:120].active = YES;
    [cancel addAction:[UIAction actionWithHandler:^(UIAction *a) {
        UIButton *b = (UIButton *)a.sender;
        gRepostWin.words.text = CLDL(@"Останавливаем...");
        gCancel = YES;
        b.enabled = NO;
        b.alpha = 0.5;
    }] forControlEvents:UIControlEventTouchUpInside];
    w.cancel = cancel;
    UIStackView *page = [[UIStackView alloc] initWithArrangedSubviews:@[ring, w.words, cancel]];
    page.axis = UILayoutConstraintAxisVertical;
    page.alignment = UIStackViewAlignmentCenter;
    [page setCustomSpacing:24 afterView:ring];
    [page setCustomSpacing:40 afterView:w.words];
    page.translatesAutoresizingMaskIntoConstraints = NO;
    [vc.view addSubview:page];
    [NSLayoutConstraint activateConstraints:@[
        [page.centerYAnchor constraintEqualToAnchor:vc.view.centerYAnchor],
        [page.leadingAnchor constraintEqualToAnchor:vc.view.leadingAnchor constant:32],
        [page.trailingAnchor constraintEqualToAnchor:vc.view.trailingAnchor constant:-32],
    ]];
    gRepostWin.hidden = YES;
    gRepostWin = w;
    CLDRepostUI();
    w.alpha = 0;
    w.hidden = NO;
    [UIView animateWithDuration:0.2 animations:^{ w.alpha = 1; }];
    static BOOL observing;
    if (!observing) {
        observing = YES;
        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationWillResignActiveNotification object:nil queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(__unused NSNotification *n) { gPaused = gDeleting; }];
        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(__unused NSNotification *n) { gPaused = NO; }];
    }
}

static void CLDStartRepostDeletion(void);
// 21.12 (owner: «удали двойное подтверждение»): one question
static void CLDRepostAsk(NSString *message, void (^yes)(void)) {
    CLDPanel *p = [CLDPanel withTitle:CLDL(@"Вы точно согласны на удаление всех репостов?")];
    if (message) [p text:message];
    [[[p primary:CLDL(@"Да") keepOpen:NO tap:yes] quiet:CLDL(@"Нет") tap:nil] show];
}
void CLDDeleteAllReposts(__unused UIViewController *host) {
    if (gDeleting || gCounting) return;   // its page is on the screen, with «Отмена» on it
    gCancel = NO;
    gRepostOK = gRepostFail = 0;
    gRefusedInRow = gSkipped = 0;
    gRepostAll = [NSMutableArray array];
    gRepostSeen = [NSMutableSet set];
    if (!CLDRepostManager()) {   // no list manager in this TikTok: the «Репосты» tab on the screen
        CLDRepostAsk(nil, ^{ CLDStartRepostDeletion(); });
        return;
    }
    gCounting = YES;
    CLDShowRepostWindow();
    CLDRepostCount(0, 0, ^(BOOL failed) {
        gCounting = NO;
        CLDRepostClose();
        if (gCancel) return;
        if (failed) { CLDRepostSay(CLDL(@"Не удалось получить список репостов. Откройте TikTok, зайдите в свой профиль и попробуйте ещё раз.")); return; }
        if (!gRepostAll.count) { CLDRepostSay(CLDL(@"У вас нет репостов")); return; }
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            CLDRepostAsk([NSString stringWithFormat:CLDL(@"У вас сейчас репостов: %lu"), (unsigned long)gRepostAll.count], ^{ CLDStartRepostDeletion(); });
        });
    });
}
static void CLDStartRepostDeletion(void) {
    if (gDeleting) return;
    gDeleting = YES;
    gCancel = NO;
    gPaused = NO;
    gRepostOK = gRepostFail = 0;
    gRefusedInRow = gSkipped = 0;
    CLDShowRepostWindow();
    gStuckParts = 0;
    gRepostPause = [CLDSettings.shared boolForKey:@"reposts.allAtOnce"] ? 0.6 : 1.5;
    if (gRepostAll.count) { CLDRepostPart(0); return; }
    UIViewController *top = [CLDDownloader topViewController];
    UICollectionView *cv = CLDFindRepostList(top.view.window ?: top.view, 30);
    if (!cv) { CLDRepostFinish(CLDL(@"Не нашёл список репостов. Открой свой профиль, вкладку «Репосты», и запусти удаление оттуда.")); return; }
    CLDDeleteStep(cv, [NSMutableSet set], 0);
}

// TikTok's own «Видео офлайн» screen (owner 0.47: «нету выбора в менюшке»; 0.54: сделать по
// дизайну как в оригинале — прокрути ниже вариантов TikTok, там карточка SkyTok, и убрать это из
// меню мода). We add a native-looking section as the table's footer, so it scrolls in right
// under TikTok's own rows.
#import "CLDTheme.h"

static NSString *CLDOfflineRowText(long long c) {
    if (!c) return CLDL(@"Как в TikTok");
    double mb = c * 10.0 / 3.0;
    NSString *size = mb >= 1000 ? [NSString stringWithFormat:CLDL(@"%.1f ГБ"), mb / 1000.0]
                                : [NSString stringWithFormat:CLDL(@"%.0f МБ"), mb];
    return [NSString stringWithFormat:CLDL(@"%lld видео · ~%@"), c, size];
}

@interface CLDOfflineFooter : UIView
@property (nonatomic) CGFloat w;
@end
@implementation CLDOfflineFooter {
    NSArray<NSNumber *> *_counts;
}
- (instancetype)initWithWidth:(CGFloat)w {
    if ((self = [super initWithFrame:CGRectMake(0, 0, w, 10)])) {
        _counts = @[@0, @1000, @2500, @5000, @100000];
        _w = w;
        [self build];
    }
    return self;
}
- (void)setWidth:(CGFloat)w { if (fabs(w - _w) < 0.5) return; _w = w; [self build]; }
- (void)build {
    for (UIView *v in self.subviews) [v removeFromSuperview];
    CGFloat w = _w, y = 22;
    UILabel *head = [UILabel new];
    head.text = CLDL(@"SKYTOK · БОЛЬШЕ ВИДЕО ОФЛАЙН");
    head.font = [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
    head.textColor = [UIColor.secondaryLabelColor colorWithAlphaComponent:0.9];
    head.frame = CGRectMake(20, y, w - 40, 16);
    [self addSubview:head];
    y += 24;
    UIView *card = [UIView new];
    card.backgroundColor = [UIColor colorWithWhite:1 alpha:0.06];
    card.layer.cornerRadius = 14;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    long long cur = CLDOfflineCount();
    CGFloat rh = 52, cw = w - 32;
    for (NSUInteger i = 0; i < _counts.count; i++) {
        long long c = _counts[i].longLongValue;
        UIButton *row = [UIButton buttonWithType:UIButtonTypeCustom];
        row.frame = CGRectMake(0, rh * i, cw, rh);
        row.tag = (NSInteger)i;
        [row addTarget:self action:@selector(tapRow:) forControlEvents:UIControlEventTouchUpInside];
        UILabel *t = [UILabel new];
        t.text = CLDOfflineRowText(c);
        t.font = [UIFont systemFontOfSize:16];
        t.textColor = UIColor.labelColor;
        t.frame = CGRectMake(16, 0, cw - 60, rh);
        [row addSubview:t];
        UIImageView *chk = [[UIImageView alloc] initWithImage:[UIImage cld_symbol:@"checkmark" size:17 weight:UIImageSymbolWeightBold]];
        chk.tintColor = CLDTheme.shared.accentBright;
        chk.contentMode = UIViewContentModeScaleAspectFit;
        chk.frame = CGRectMake(cw - 42, rh / 2 - 11, 22, 22);
        chk.hidden = (c != cur);
        [row addSubview:chk];
        if (i) {
            UIView *sep = [UIView new];
            sep.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
            sep.frame = CGRectMake(16, rh * i, cw - 16, 0.5);
            [card addSubview:sep];
        }
        [card addSubview:row];
    }
    card.frame = CGRectMake(16, y, cw, rh * _counts.count);
    [self addSubview:card];
    y += rh * _counts.count + 10;
    UILabel *note = [UILabel new];
    note.text = CLDL(@"Сколько видео реально скачается — решает TikTok и сеть.");
    note.font = [UIFont systemFontOfSize:12];
    note.textColor = UIColor.tertiaryLabelColor;
    note.numberOfLines = 0;
    note.frame = CGRectMake(20, y, w - 40, [note sizeThatFits:CGSizeMake(w - 40, 80)].height);
    [self addSubview:note];
    y += note.frame.size.height + 22;
    // Keep the position the table gave the footer (0.58, owner's photo: after a tap the card
    // jumped to the top of the list, over TikTok's own rows — build reset the origin to 0,0).
    CGRect fr = self.frame;
    BOOL grew = fabs(fr.size.height - y) > 0.5;
    fr.size = CGSizeMake(w, y);
    self.frame = fr;
    if (grew) {
        UIView *t = self.superview;
        while (t && ![t isKindOfClass:UITableView.class]) t = t.superview;
        if ([t isKindOfClass:UITableView.class] && ((UITableView *)t).tableFooterView == self) ((UITableView *)t).tableFooterView = self;
    }
}
- (void)tapRow:(UIButton *)b {
    CLDOfflineApply(_counts[(NSUInteger)b.tag].longLongValue);
    [[UISelectionFeedbackGenerator new] selectionChanged];
    [self build];   // refresh the checkmarks in place (same height)
}
@end

static const void *kOfflineFooterKey = &kOfflineFooterKey;

%hook AWEOfflineVideoSettingViewController
- (void)viewDidLayoutSubviews {
    %orig;
    @try {
        UITableView *tv = CLDKV(self, @"tableView");
        if (![tv isKindOfClass:UITableView.class]) return;
        CGFloat w = tv.bounds.size.width;
        if (w < 1) return;
        CLDOfflineFooter *f = objc_getAssociatedObject(self, kOfflineFooterKey);
        if (!f) {
            f = [[CLDOfflineFooter alloc] initWithWidth:w];
            objc_setAssociatedObject(self, kOfflineFooterKey, f, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            tv.tableFooterView = f;
        } else if (fabs(f.w - w) > 0.5) {
            [f setWidth:w];
            tv.tableFooterView = f;   // re-assign so the table re-measures its height
        } else if (tv.tableFooterView != f) {
            tv.tableFooterView = f;
        }
        // 0.57 (owner: «чтобы выбрать вариант, нужно пролистать вниз, а оно не листается»):
        // TikTok's table here fits its own few rows and does not scroll, so our card below them
        // was out of reach. Scrolling on, a bottom inset that clears the tab bar capsule, and the
        // table reaching the screen's bottom if TikTok made it only as tall as its rows.
        UIView *root = ((UIViewController *)self).view;
        if (!tv.scrollEnabled) tv.scrollEnabled = YES;
        tv.alwaysBounceVertical = YES;
        CGFloat bottom = root.safeAreaInsets.bottom + 96;
        if (tv.contentInset.bottom < bottom) {
            UIEdgeInsets in = tv.contentInset;
            in.bottom = bottom;
            tv.contentInset = in;
        }
        for (UIView *up = tv.superview; up && up != root; up = up.superview)
            if ([up isKindOfClass:UIScrollView.class] && !((UIScrollView *)up).scrollEnabled) ((UIScrollView *)up).scrollEnabled = YES;
    } @catch (__unused NSException *e) {}
}
%end

// 2.1.1 version gate: a revoked version installs none of these hooks (explicit %ctor instead of Logos auto-init).
BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    %init;
}
