// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import <UIKit/UIKit.h>
// Ad hiding — filters paid ads («Реклама» / «Sponsored») out of the feed before
// they are shown. Gated by feature.hideAds.
//
// Feed pages arrive as `awemeList` (array of AWEAwemeModel) on three response
// models in 47.5.0: AWEAwemeResponseModel (classic), TTKFeedBaseResponseModel and
// TTKFeedDataResponseResult (the newer For-You pipeline). Mantle fills them via
// KVC, which goes through -setAwemeList:, so filtering the setter covers both
// parsing and later reassignment.
//
// An entry is an ad if isAds, isAdsOrPseudoAds, or its promote tag says it is an
// ad label. Soft/organic promotions (isSoftAds) are left alone.
//
// The Following feed (and client-side inserted ads) do not all go through these setters,
// so the model itself is also dropped when TikTok builds it from JSON:
// -[AWEAwemeModel initWithDictionary:error:] returns nil for an ad (the approach other
// TikTok tweaks use). The same filter hides LIVE entries (feature.hideLive: isLive /
// awemeType 101) and AI-labelled videos (feature.hideAI: aigcInfoModel.createByAI or an
// AIGC label).
//
// VERIFY ON DEVICE: that the For-You feed goes through one of these models, and that a
// nil model is skipped (not an empty page) by the Following feed's parser.
#import "Claudetok.h"
#import "CLDSettings.h"
#import "CLDLogger.h"
#import "CLDRegistry.h"
#import <objc/runtime.h>
#import <objc/message.h>

static BOOL CLDIsAd(id a) {
    @try {
        if (((AWEAwemeModel *)a).isAds) return YES;
        SEL pseudo = sel_registerName("isAdsOrPseudoAds");
        if ([a respondsToSelector:pseudo] && ((BOOL (*)(id, SEL))objc_msgSend)(a, pseudo)) return YES;
        id tag = ((AWEAwemeModel *)a).promoteTagInfo;
        SEL label = sel_registerName("isPromoteAdLabel");
        if ([tag respondsToSelector:label] && ((BOOL (*)(id, SEL))objc_msgSend)(tag, label)) return YES;
    } @catch (__unused NSException *e) {}
    return NO;
}

static BOOL CLDIsLive(id a) {
    @try {
        if ([a respondsToSelector:@selector(isLive)] && ((BOOL (*)(id, SEL))objc_msgSend)(a, @selector(isLive))) return YES;
        id t = [a valueForKey:@"awemeType"];
        if ([t respondsToSelector:@selector(integerValue)] && [t integerValue] == 101) return YES;
        id room = [a respondsToSelector:NSSelectorFromString(@"liveId")] ? [a valueForKey:@"liveId"] : nil;   // the reference's second sign
        return [room respondsToSelector:@selector(longLongValue)] && [room longLongValue] != 0;
    } @catch (__unused NSException *e) { return NO; }
}

static BOOL CLDIsAI(id a) {
    @try {
        id info = [a valueForKey:@"aigcInfoModel"];
        if (!info) return NO;
        return [[info valueForKey:@"createByAI"] boolValue] || [[info valueForKey:@"aigcLabelType"] integerValue] > 0;
    } @catch (__unused NSException *e) { return NO; }
}

// «Фильтр по хэштегам» (feature.hashtagFilter, list feed.hashtags — lowercase, no «#»; owner
// 0.42): a recommended video carrying any of them is left out of the feed lists. The tags
// come from the caption text and TikTok's own hashtag entries (textExtra → hashtagName).
static NSArray<NSString *> *CLDBlockedTags(void) {
    if (![CLDSettings.shared boolForKey:@"feature.hashtagFilter"]) return nil;
    id v = [CLDSettings.shared objectForKey:@"feed.hashtags"];
    return [v isKindOfClass:NSArray.class] && [v count] ? v : nil;
}

static BOOL CLDHasBlockedTag(id a, NSArray<NSString *> *tags) {
    NSMutableSet<NSString *> *have = [NSMutableSet set];
    @try {
        for (NSString *k in @[@"textExtras", @"textExtra"]) {
            id list = [a respondsToSelector:NSSelectorFromString(k)] ? [a valueForKey:k] : nil;
            if (![list isKindOfClass:NSArray.class]) continue;
            for (id e in (NSArray *)list) {
                id n = [e respondsToSelector:NSSelectorFromString(@"hashtagName")] ? [e valueForKey:@"hashtagName"] : nil;
                if ([n isKindOfClass:NSString.class] && [n length]) [have addObject:[n lowercaseString]];
            }
        }
        for (NSString *k in @[@"descriptionString", @"desc", @"itemTitle"]) {
            id t = [a respondsToSelector:NSSelectorFromString(k)] ? [a valueForKey:k] : nil;
            if (![t isKindOfClass:NSString.class]) continue;
            for (NSString *w in [[t lowercaseString] componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet])
                if ([w hasPrefix:@"#"] && w.length > 1) [have addObject:[w substringFromIndex:1]];
        }
    } @catch (__unused NSException *e) {}
    for (NSString *t in tags) if ([have containsObject:t]) return YES;
    return NO;
}

// 0.90 (owner: «функция, которая скрывает рекламу, пусть скрывает и официальную рекламу ИИ-сериалов от
// TikTok»): TikTok's own promos of its short-drama / series products (PineDrama, TikTok Minis, «сериалы») are
// not flagged isAds — they come as ordinary posts whose anchor points into the drama product, often posted
// by TikTok's official accounts and AI-labelled. Detected by those markers (a creator's own «series» video
// without such an anchor is left alone). Under «Скрывать рекламу».
static BOOL CLDHasDramaWord(NSString *t) {
    if (![t isKindOfClass:NSString.class] || !t.length) return NO;
    NSString *l = t.lowercaseString;
    for (NSString *w in @[@"drama", @"playlet", @"pinedrama", @"tiktokminis", @"tiktok minis", @"minis://",
                          @"shortseries", @"short_series", @"сериал", @"мини-сериал"])
        if ([l containsString:w]) return YES;
    return NO;
}
static BOOL CLDAnchorsSayDrama(id anchors) {
    NSArray *list = [anchors isKindOfClass:NSArray.class] ? anchors : (anchors ? @[anchors] : @[]);
    for (id an in list) {
        for (NSString *k in @[@"keyword", @"title", @"schema", @"url", @"extra", @"type", @"anchorType", @"component_key", @"componentKey", @"id"]) {
            id v = nil;
            @try {
                if ([an isKindOfClass:NSDictionary.class]) v = ((NSDictionary *)an)[k];
                else if ([an respondsToSelector:NSSelectorFromString(k)]) v = [an valueForKey:k];
            } @catch (__unused NSException *e) {}
            if ([v isKindOfClass:NSNumber.class]) v = [v stringValue];
            if (CLDHasDramaWord(v)) return YES;
        }
    }
    return NO;
}
static NSSet<NSString *> *CLDOfficialAccounts(void) {
    static NSSet *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [NSSet setWithArray:@[@"tiktok", @"pinedrama", @"pinedrama_official", @"tiktokminis",
                                                       @"tiktok_minis", @"tiktokseries", @"tiktok_series", @"tiktokdrama"]]; });
    return s;
}
// From the feed JSON (initWithDictionary:) — the most reliable place.
static BOOL CLDIsSeriesPromoDict(NSDictionary *d) {
    if (![d isKindOfClass:NSDictionary.class]) return NO;
    for (NSString *k in @[@"short_drama_info", @"shortDramaInfo", @"playlet_info", @"drama_info", @"pine_drama_info", @"minis_info"]) {
        id v = d[k];
        if (v && v != NSNull.null && !([v isKindOfClass:NSDictionary.class] && [(NSDictionary *)v count] == 0)) return YES;
    }
    if (CLDAnchorsSayDrama(d[@"anchors"]) || CLDAnchorsSayDrama(d[@"anchor_info"])) return YES;
    id author = d[@"author"];
    NSString *uid = [author isKindOfClass:NSDictionary.class] ? author[@"unique_id"] : nil;
    if ([uid isKindOfClass:NSString.class] && [CLDOfficialAccounts() containsObject:uid.lowercaseString]) return YES;
    return NO;
}
// From the model (the setAwemeList: path).
static BOOL CLDIsSeriesPromo(id a) {
    @try {
        for (NSString *k in @[@"i18nAnchors", @"anchorInfo", @"anchorModel"])
            if ([a respondsToSelector:NSSelectorFromString(k)] && CLDAnchorsSayDrama([a valueForKey:k])) return YES;
        id author = [a respondsToSelector:@selector(author)] ? [a valueForKey:@"author"] : nil;
        id uid = author && [author respondsToSelector:NSSelectorFromString(@"uniqueID")] ? [author valueForKey:@"uniqueID"] : nil;
        if ([uid isKindOfClass:NSString.class] && [CLDOfficialAccounts() containsObject:[uid lowercaseString]]) return YES;
    } @catch (__unused NSException *e) {}
    return NO;
}

// Should this feed entry go? (ads / LIVE / AI, each by its own switch)
static BOOL CLDDrop(id a) {
    CLDSettings *s = CLDSettings.shared;
    return ([s boolForKey:@"feature.hideAds"] && (CLDIsAd(a) || CLDIsSeriesPromo(a))) || ([s boolForKey:@"feature.hideLive"] && CLDIsLive(a))
        || ([s boolForKey:@"feature.hideAI"] && CLDIsAI(a));
}

// 2.1.4 (owner: «чёрный список и фильтры: скрытие авторов, подборок или хештегов в ленте»; «без повторов в ленте:
// уже просмотренные видео не возвращаются в «Рекомендации»»). Only the feeds (TTKFeed… responses), never profiles
// or search, so a blocked author's own page and an already-watched video in a profile stay reachable.
//   feed.blockedAuthors  @handles (lowercase, no «@»)        feed.hideMixes  videos that belong to a «подборка»
//   feed.noRepeats       a video shown in the feed before is not served again (last 5000, kept across launches)
static NSString *CLDAuthorHandle(id a) {
    id u = nil;
    @try { u = [a valueForKey:@"author"]; } @catch (__unused NSException *e) {}
    for (NSString *k in @[@"uniqueID", @"customID", @"uniqueId"]) {
        id v = nil;
        @try { if ([u respondsToSelector:NSSelectorFromString(k)]) v = [u valueForKey:k]; } @catch (__unused NSException *e) {}
        if ([v isKindOfClass:NSString.class] && [v length]) return [(NSString *)v lowercaseString];
    }
    return nil;
}
static NSString *CLDAwemeID(id a) {
    id v = nil;
    @try { v = [a valueForKey:@"awemeId"]; } @catch (__unused NSException *e) {}
    if (!v) @try { v = [a valueForKey:@"awemeID"]; } @catch (__unused NSException *e) {}
    return [v isKindOfClass:NSString.class] ? v : [v respondsToSelector:@selector(stringValue)] ? [v stringValue] : nil;
}
static BOOL CLDInMix(id a) {
    for (NSString *k in @[@"mixInfo", @"playlistInfo"]) {
        id v = nil;
        @try { if ([a respondsToSelector:NSSelectorFromString(k)]) v = [a valueForKey:k]; } @catch (__unused NSException *e) {}
        if (v && v != NSNull.null) return YES;
    }
    return NO;
}

static NSMutableOrderedSet<NSString *> *gSeen;
// 2.1.48 (owner: «при заходе именно в первом видео багается звук: листаю самое первое видео, его звук накладывается на
// звук следующего, а потом пропадает»): TikTok plays its cached first video at once (marked seen as it shows), then the
// fresh feed page arrives with that same video first — and it was filtered out as «already seen» while it played: its
// player lost its cell and went on under the next video. The last few videos shown are never filtered.
static NSMutableArray<NSString *> *gRecentShown;
static void CLDSeenLoad(void) {
    if (gSeen) return;
    NSArray *a = [NSUserDefaults.standardUserDefaults arrayForKey:@"cld.feed.seen"];
    gSeen = [NSMutableOrderedSet orderedSetWithArray:[a isKindOfClass:NSArray.class] ? a : @[]];
}
void CLDFeedMarkSeen(id aweme) {
    if (![CLDSettings.shared boolForKey:@"feed.noRepeats"]) return;
    NSString *aid = CLDAwemeID(aweme);
    if (!aid.length) return;
    if (!gRecentShown) gRecentShown = [NSMutableArray array];
    [gRecentShown removeObject:aid];
    [gRecentShown addObject:aid];
    if (gRecentShown.count > 4) [gRecentShown removeObjectAtIndex:0];
    CLDSeenLoad();
    if ([gSeen containsObject:aid]) return;
    [gSeen addObject:aid];
    if (gSeen.count > 5000) [gSeen removeObjectsInRange:NSMakeRange(0, gSeen.count - 5000)];
}
static void CLDSeenSave(void) {
    if (gSeen) [NSUserDefaults.standardUserDefaults setObject:gSeen.array forKey:@"cld.feed.seen"];
}

static NSArray *CLDFilterFeedOnly(NSArray *list) {
    CLDSettings *st = CLDSettings.shared;
    id blockedObj = [st objectForKey:@"feed.blockedAuthors"];
    NSSet *blocked = [blockedObj isKindOfClass:NSArray.class] && [blockedObj count] ? [NSSet setWithArray:blockedObj] : nil;
    BOOL mixes = [st boolForKey:@"feed.hideMixes"], seen = [st boolForKey:@"feed.noRepeats"];
    // 2.1.93 (owner: «дата и регион с эталона полностью, и её переключатели»): the reference's «Фильтр по дате» — nothing older
    // than 6 h … a week, counted back from now. One's own posts, LIVE rooms and adverts are never left out.
    NSInteger maxAge = [st integerForKey:@"feed.maxAgeHours"];
    if (maxAge < 0 || maxAge > 24 * 365) maxAge = 0;
    if ((!blocked && !mixes && !seen && !maxAge) || ![list isKindOfClass:NSArray.class] || !list.count) return list;
    NSString *me = maxAge ? CLDRegistry.shared.currentUID : nil;
    double now = NSDate.date.timeIntervalSince1970;
    if (seen) CLDSeenLoad();
    static int pages; if (pages++ < 2) CLDLog(@"feed filter: a feed page of %lu, %lu videos remembered as seen", (unsigned long)list.count, (unsigned long)gSeen.count);
    Class awemeCls = objc_getClass("AWEAwemeModel");
    NSMutableArray *kept = [NSMutableArray arrayWithCapacity:list.count];
    NSUInteger byAuthor = 0, byMix = 0, bySeen = 0, byAge = 0;
    for (id a in list) {
        if ([a isKindOfClass:awemeCls]) {
            NSString *h = blocked ? CLDAuthorHandle(a) : nil;
            if (h && [blocked containsObject:h]) { byAuthor++; continue; }
            if (mixes && CLDInMix(a)) { byMix++; continue; }
            NSString *aid = seen ? CLDAwemeID(a) : nil;
            if (aid && [gSeen containsObject:aid] && ![gRecentShown containsObject:aid]) { bySeen++; continue; }
            if (maxAge && !CLDIsAd(a) && !CLDIsLive(a)) {
                id c = nil;
                @try { c = [a valueForKey:@"createTime"]; } @catch (__unused NSException *e) {}
                double t = [c respondsToSelector:@selector(doubleValue)] ? [c doubleValue] : 0;
                if (t > 1e11) t /= 1000;
                NSString *uid = nil;
                @try { id u = [a valueForKey:@"author"]; id v = [u valueForKey:@"uid"]; uid = [v isKindOfClass:NSString.class] ? v : [v respondsToSelector:@selector(stringValue)] ? [v stringValue] : nil; } @catch (__unused NSException *e) {}
                NSString *aid2 = CLDAwemeID(a);
                BOOL mine = me.length && [uid isEqualToString:me], playing = aid2 && [gRecentShown containsObject:aid2];
                if (t > 1e9 && now - t > maxAge * 3600.0 && !mine && !playing) { byAge++; continue; }
            }
        }
        [kept addObject:a];
    }
    if (kept.count == list.count) return list;
    if (kept.count == 0) return list;   // never an empty feed page (TikTok would stop loading)
    static int n; if (n++ < 8) CLDLog(@"feed filter: authors %lu, mixes %lu, already seen %lu, older than %ld h %lu", (unsigned long)byAuthor, (unsigned long)byMix, (unsigned long)bySeen, (long)maxAge, (unsigned long)byAge);
    return kept;
}

static NSArray *CLDFilterAds(NSArray *list) {
    CLDSettings *st = CLDSettings.shared;
    NSArray<NSString *> *tags = CLDBlockedTags();
    if (![st boolForKey:@"feature.hideAds"] && ![st boolForKey:@"feature.hideLive"] && ![st boolForKey:@"feature.hideAI"] && !tags) return list;
    if (![list isKindOfClass:NSArray.class] || list.count == 0) return list;

    Class awemeCls = objc_getClass("AWEAwemeModel");
    NSMutableArray *kept = [NSMutableArray arrayWithCapacity:list.count];
    NSUInteger removed = 0, rooms = 0;
    BOOL noLive = [st boolForKey:@"feature.hideLive"];
    for (id a in list) {
        if ([a isKindOfClass:awemeCls] && (CLDDrop(a) || (tags && CLDHasBlockedTag(a, tags)))) { removed++; if (noLive && CLDIsLive(a)) rooms++; continue; }
        [kept addObject:a];
    }
    if (!removed) return list;                 // nothing changed → hand back the original
    // never deliver an empty feed (stability), but for a page of nothing but LIVE rooms: «Подписки» opens with one, and
    // it came through whole (24.12, Saved 337275)
    if (kept.count == 0 && rooms < list.count) return list;
    CLDLog(@"hid %lu ad / LIVE / AI / hashtag item(s) from feed", (unsigned long)removed);
    return kept;
}

%hook AWEAwemeResponseModel
- (void)setAwemeList:(NSArray *)awemeList {
    %orig(CLDFilterAds(awemeList));
}
%end

%hook TTKFeedBaseResponseModel
- (void)setAwemeList:(NSArray *)awemeList {
    %orig(CLDFilterFeedOnly(CLDFilterAds(awemeList)));
}
%end

%hook TTKFeedDataResponseResult
- (void)setAwemeList:(NSArray *)awemeList {
    %orig(CLDFilterFeedOnly(CLDFilterAds(awemeList)));
}
%end

%hook AWEAwemeModel
- (id)initWithDictionary:(NSDictionary *)dict error:(NSError **)error {
    id m = %orig;
    @try {
        if (m && [CLDSettings.shared boolForKey:@"feature.hideAds"] && CLDIsSeriesPromoDict(dict)) {
            static int k; if (k++ < 5) CLDLog(@"dropped TikTok series/drama promo at parse (author %@)", [dict[@"author"] isKindOfClass:NSDictionary.class] ? dict[@"author"][@"unique_id"] : @"?");
            return nil;
        }
        if (m && CLDDrop(m)) { static int n; if (n++ < 5) CLDLog(@"dropped a feed item at parse (ad/LIVE/AI)"); return nil; }
    } @catch (__unused NSException *e) {}
    return m;
}
%end

// 24.12 (Saved 337275: «если включить не показывать эфиры и зайти в подписки, то там будут эфиры всё равно»): «Подписки» has
// two more doors of its own. The row of live accounts over the feed is filled from TKLiveSkylightLiveModel, and at the
// first visit after a launch TikTok puts a LIVE card on top of the feed from a cache that never passes the lists above.
static BOOL CLDNoLive(void) { return [CLDSettings.shared boolForKey:@"feature.hideLive"]; }
%hook TKLiveSkylightLiveModel
- (NSArray *)userList { return CLDNoLive() ? @[] : %orig; }
- (NSArray *)ecLiveEventList { return CLDNoLive() ? @[] : %orig; }
%end
// 24.12 (bug report: «при нажатии вкладки друзья приложение вылетает», two phones, 14 crashes): the row of stories over «Друзья»
// had an entry TikTok has no cell for (its author is missing), and its code answered with a bare cell, which UIKit takes for a
// fault and ends the app. TikTok keeps an empty cell of its own for such entries but asks for it only in one of the cases; here
// it is one in every case. The entry's kind goes to the log.
%hook TTKFeedSkylightComponent
- (id)collectionView:(UICollectionView *)cv cellForItemAtIndexPath:(NSIndexPath *)path {
    UICollectionViewCell *cell = %orig;
    if ([cell isKindOfClass:UICollectionViewCell.class] && cell.reuseIdentifier.length) return cell;
    static int told;
    if (told++ < 5) @try {
        id src = [(id)self respondsToSelector:NSSelectorFromString(@"skylightDataSource")] ? [(id)self valueForKey:@"skylightDataSource"] : nil;
        NSArray *all = [src respondsToSelector:NSSelectorFromString(@"dataSource")] ? [src valueForKey:@"dataSource"] : nil;
        id m = [all isKindOfClass:NSArray.class] && path.item < (NSInteger)all.count ? all[path.item] : nil;
        CLDLog(@"stories row: no cell for entry %ld of %lu (%@, author %@), an empty one put in", (long)path.item, (unsigned long)([all isKindOfClass:NSArray.class] ? all.count : 0),
               m ? NSStringFromClass([m class]) : @"-", [m respondsToSelector:NSSelectorFromString(@"author")] && [m valueForKey:@"author"] ? @"yes" : @"no");
    } @catch (__unused NSException *e) {}
    static const void *kBlank = &kBlank;
    if (!objc_getAssociatedObject(cv, kBlank)) {
        [cv registerClass:UICollectionViewCell.class forCellWithReuseIdentifier:@"cld.blank"];
        objc_setAssociatedObject(cv, kBlank, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return [cv dequeueReusableCellWithReuseIdentifier:@"cld.blank" forIndexPath:path];
}
%end
%hook TTKFollowingFeedLiveColdStartCache
- (BOOL)shouldSkipLiveConsume { return CLDNoLive() ? YES : %orig; }
%end

// 2.1.4 (owner: «фильтры уведомлений»): «Активность» leaves out the kinds switched off — likes, comments, new
// followers, mentions (AWENotificationModel.diggNotice / commentNotice / followNotice / atNotice).
static NSArray *CLDFilterNotices(NSArray *list) {
    CLDSettings *st = CLDSettings.shared;
    BOOL likes = [st boolForKey:@"notices.hideLikes"], comments = [st boolForKey:@"notices.hideComments"],
         follows = [st boolForKey:@"notices.hideFollows"], ats = [st boolForKey:@"notices.hideMentions"];
    if (!(likes || comments || follows || ats) || ![list isKindOfClass:NSArray.class] || !list.count) return list;
    NSIndexSet *drop = [list indexesOfObjectsPassingTest:^BOOL(id o, __unused NSUInteger i, __unused BOOL *stop) {
        @try {
            if (likes && [o respondsToSelector:NSSelectorFromString(@"diggNotice")] && [o valueForKey:@"diggNotice"]) return YES;
            if (comments && [o respondsToSelector:NSSelectorFromString(@"commentNotice")] && [o valueForKey:@"commentNotice"]) return YES;
            if (follows && [o respondsToSelector:NSSelectorFromString(@"followNotice")] && [o valueForKey:@"followNotice"]) return YES;
            if (ats && [o respondsToSelector:NSSelectorFromString(@"atNotice")] && [o valueForKey:@"atNotice"]) return YES;
        } @catch (__unused NSException *e) {}
        return NO;
    }];
    if (!drop.count) return list;
    NSMutableArray *m = [list mutableCopy];
    [m removeObjectsAtIndexes:drop];
    return m;
}
%hook TTKClassifiedNoticeListResponse
- (void)setNoticeList:(NSArray *)list { %orig(CLDFilterNotices(list)); }
%end

// The feed marks what it showed (for «без повторов»), saved when TikTok leaves the screen.
%hook AWEPlayInteractionAuthorElement
- (void)containerWillDisplay {
    %orig;
    @try { CLDFeedMarkSeen([[(id)self valueForKey:@"viewModel"] valueForKey:@"model"]); } @catch (__unused NSException *e) {}
}
%end

// 2.1.72 (owner, from the users: «у вас тоже видео, которые вы уже смотрели, в реках попадаются?»): the reports show the
// «already seen» filter never took a single video out: TikTok 48's feed no longer goes through the element above, so
// nothing was ever marked seen. Now the feed itself is looked at: every 1.5 s while TikTok is in front, the video resting
// on the screen (a page-sized cell of the feed list) is marked seen once it has stayed there for 2 s.
static __weak UIScrollView *gFeedList;
static id CLDAwemeOfFeedCell(UIView *cell) {
    Class aw = objc_getClass("AWEAwemeModel");
    for (NSString *k in @[@"aweme", @"awemeModel", @"model", @"viewModel", @"feedModel"]) {
        id v = nil;
        @try { if ([cell respondsToSelector:NSSelectorFromString(k)]) v = [cell valueForKey:k]; } @catch (__unused NSException *e) {}
        if ([v isKindOfClass:aw]) return v;
        for (NSString *k2 in @[@"aweme", @"model", @"awemeModel"]) {
            id in = nil;
            @try { if ([v respondsToSelector:NSSelectorFromString(k2)]) in = [v valueForKey:k2]; } @catch (__unused NSException *e) {}
            if ([in isKindOfClass:aw]) return in;
        }
    }
    return nil;
}
static UIScrollView *CLDFindFeedList(UIView *root, int depth) {
    if (depth > 14) return nil;
    if ([root isKindOfClass:UIScrollView.class]) {
        UIScrollView *sv = (UIScrollView *)root;
        NSString *n = NSStringFromClass(sv.class);
        CGSize w = UIScreen.mainScreen.bounds.size;
        if (([n containsString:@"Feed"] || sv.pagingEnabled) && sv.bounds.size.height >= w.height * 0.7 && sv.bounds.size.width >= w.width * 0.9 &&
            sv.contentSize.height > sv.bounds.size.height * 1.5 && ([sv isKindOfClass:UITableView.class] || [sv isKindOfClass:UICollectionView.class])) return sv;
    }
    for (UIView *c in root.subviews) {
        if (c.hidden || c.alpha < 0.05) continue;
        UIScrollView *f = CLDFindFeedList(c, depth + 1);
        if (f) return f;
    }
    return nil;
}
NSString *gCLDRestingAweme;          // the feed video resting on screen now
__weak id gCLDRestingAwemeModel;     // 2.1.78: its model (the music tab takes its sound)
static void CLDSeenTick(void) {
    static NSString *restingID;
    static CFTimeInterval restingSince;
    // 2.1.79: always looked at (the music tab takes the resting video's sound); gifts and quests are gone (owner 07.12)
    BOOL noRepeats = [CLDSettings.shared boolForKey:@"feed.noRepeats"];
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    UIScrollView *list = gFeedList;
    if (!list.window) {
        UIWindow *key = nil;
        for (UIScene *sc in UIApplication.sharedApplication.connectedScenes)
            if ([sc isKindOfClass:UIWindowScene.class]) for (UIWindow *w in ((UIWindowScene *)sc).windows) if (w.isKeyWindow) key = w;
        list = key ? CLDFindFeedList(key, 0) : nil;
        gFeedList = list;
        if (!list) return;
    }
    if (list.isDragging || list.isDecelerating) return;
    CGPoint mid = CGPointMake(CGRectGetMidX(list.bounds), CGRectGetMidY(list.bounds));
    NSArray<UIView *> *cells = [list isKindOfClass:UITableView.class] ? (NSArray<UIView *> *)((UITableView *)list).visibleCells : (NSArray<UIView *> *)((UICollectionView *)list).visibleCells;
    id aweme = nil;
    for (UIView *c in cells) if (CGRectContainsPoint(c.frame, mid)) { aweme = CLDAwemeOfFeedCell(c); break; }
    NSString *aid = aweme ? CLDAwemeID(aweme) : nil;
    if (!aid.length) return;
    CFTimeInterval now = CACurrentMediaTime();
    gCLDRestingAwemeModel = aweme;
    if (![aid isEqualToString:restingID]) { restingID = aid; restingSince = now; gCLDRestingAweme = aid; return; }
    if (now - restingSince >= 2) {
        if (noRepeats) {
            CLDFeedMarkSeen(aweme);
            static int logged; if (logged++ < 3) CLDLog(@"feed: marked a watched video seen (%lu remembered)", (unsigned long)gSeen.count);
        }
        restingSince = now + 1e9;   // once per stay
    }
}


// 2.1.1 version gate: a revoked version installs none of these hooks (explicit %ctor instead of Logos auto-init).
BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    %init;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        NSTimer *t = [NSTimer scheduledTimerWithTimeInterval:1.5 repeats:YES block:^(__unused NSTimer *x) { @try { CLDSeenTick(); } @catch (__unused NSException *e) {} }];
        t.tolerance = 0.5;
    });
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) { CLDSeenSave(); }];
}
