// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// Entry point for downloads: Share → «Скачать».
//
// TikTok's share panel runs AWEDownloadShareChannel -shareWithCompletion: when
// the Download tile is tapped. With feature.downloads on we close the panel and
// show our own sheet instead: video without watermark / sound / TikTok's own
// download. The shared aweme comes from the channel's context.target, falling
// back to its prepared downloadOptions.awemeModel (both from the 47.5.0 class-dump).
//
// VERIFY ON DEVICE: that the Download tile routes through -shareWithCompletion:
// (and not only -startDownloadingWithCompletion:), and that context.target is the
// AWEAwemeModel for feed / profile videos.
#import "../UI/Components/CLDGlyph.h"
#import "Claudetok.h"
#import "CLDLoc.h"
#import "CLDLogger.h"
#import "CLDSettings.h"
#import "CLDDownloader.h"
#import "CLDDownloadHUD.h"
#import "CLDSheet.h"
#import "CLDTheme.h"
#import "CLDPanel.h"
#import "CLDRegistry.h"
#import <objc/runtime.h>
#import "CLDSafeKV.h"
#import <objc/message.h>
#import <Photos/Photos.h>
#import <AVFoundation/AVFoundation.h>

static const void *kCLDPassThroughKey = &kCLDPassThroughKey;

static AWEAwemeModel *CLDSharedAweme(id ch) {
    Class awemeCls = objc_getClass("AWEAwemeModel");
    if (!awemeCls) return nil;
    @try {
        id t = CLDSafeKV(CLDSafeKV(ch, @"context"), @"target");
        if ([t isKindOfClass:awemeCls]) return t;
    } @catch (__unused NSException *e) {}
    @try {
        id a = CLDSafeKV(CLDSafeKV(ch, @"downloadOptions"), @"awemeModel");
        if ([a isKindOfClass:awemeCls]) return a;
    } @catch (__unused NSException *e) {}
    return nil;
}

// Our «Скачать» sheet for one post.
// 2.1.135 (owner 10.12, Saved 320333: «меню скачивания любых фото/видео/историй сделай как у эталона»): the reference's chooser,
// kept short. A video post lists the sizes it is really published in: the tallest alone, filled with the accent and marked
// «Лучшее», the others under it, the smallest marked «Худшее». A photo post saves its one photo at once, or all of its photos,
// or opens the grid to tick some. The sound is always the last row; TikTok's own save stays below it.
static UIView *CLDDownloadHero(NSString *symbol, NSString *title, NSString *chip, void (^tap)(void)) {
    CLDTheme *t = CLDTheme.shared;
    UIColor *accent = t.accentBright;
    CGFloat r = 0, g = 0, b = 0, al = 1;
    [accent getRed:&r green:&g blue:&b alpha:&al];
    UIColor *on = 0.2126 * r + 0.7152 * g + 0.0722 * b > 0.6 ? [UIColor colorWithWhite:0.08 alpha:1] : UIColor.whiteColor;
    UIControl *box = [[UIControl alloc] initWithFrame:CGRectMake(0, 0, 320, 64)];
    box.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    UIView *fill = [[UIView alloc] initWithFrame:CGRectInset(box.bounds, 0, 4)];
    fill.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    fill.backgroundColor = accent;
    fill.layer.cornerRadius = 20;
    fill.layer.cornerCurve = kCACornerCurveContinuous;
    fill.userInteractionEnabled = NO;
    [box addSubview:fill];
    UIImageConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:19 weight:UIImageSymbolWeightSemibold];
    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage cld_symbol:symbol size:19 weight:UIImageSymbolWeightSemibold]];
    icon.tintColor = on;
    icon.contentMode = UIViewContentModeCenter;
    icon.frame = CGRectMake(14, 16, 24, 24);
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(50, 10, 180, 36)];
    l.text = title;
    l.font = [t bodyFontOfSize:17 weight:UIFontWeightSemibold];
    l.textColor = on;
    UIImageView *go = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"arrow.down" withConfiguration:cfg]];
    go.tintColor = on;
    go.contentMode = UIViewContentModeCenter;
    go.frame = CGRectMake(fill.bounds.size.width - 42, 16, 24, 24);
    go.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    for (UIView *v in @[icon, l, go]) { v.userInteractionEnabled = NO; [fill addSubview:v]; }
    if (chip.length) {
        UILabel *c = [UILabel new];
        c.text = chip;
        c.font = [t bodyFontOfSize:12 weight:UIFontWeightSemibold];
        c.textColor = accent;
        c.backgroundColor = on;
        c.textAlignment = NSTextAlignmentCenter;
        c.layer.cornerRadius = 10;
        c.clipsToBounds = YES;
        CGFloat cw = ceil([c sizeThatFits:CGSizeMake(200, 20)].width) + 16;
        CGFloat lx = 50 + ceil([l sizeThatFits:CGSizeMake(220, 36)].width) + 8;
        c.frame = CGRectMake(lx, 18, cw, 20);
        c.userInteractionEnabled = NO;
        [fill addSubview:c];
    }
    box.accessibilityLabel = chip.length ? [NSString stringWithFormat:@"%@, %@", title, chip] : title;
    box.isAccessibilityElement = YES;
    box.accessibilityTraits = UIAccessibilityTraitButton;
    [box addAction:[UIAction actionWithHandler:^(__unused UIAction *a) {
        [UIView animateWithDuration:0.12 animations:^{ fill.transform = CGAffineTransformMakeScale(0.97, 0.97); }
                         completion:^(__unused BOOL f) { [UIView animateWithDuration:0.12 animations:^{ fill.transform = CGAffineTransformIdentity; }]; }];
        if (tap) tap();
    }] forControlEvents:UIControlEventTouchUpInside];
    return box;
}
void CLDSponsorMark(id aweme, UIViewController *host);   // CLDSponsorSkip.x
static void CLDShowDownloadMenu(AWEAwemeModel *aweme, void (^orig)(void)) {
    NSArray<NSArray<NSString *> *> *photos = [CLDDownloader photoURLsForAweme:aweme];
    UIViewController *top = [CLDDownloader topViewController];
    if (!top) return;
    void (^pickPhotos)(void) = ^{
        UIViewController *host = [CLDDownloader topViewController];
        if (!host) return;
        // Each entry lists the clean picture first and TikTok's thumbnail last — the preview.
        NSMutableArray<NSString *> *thumbs = [NSMutableArray array];
        for (NSArray<NSString *> *urls in photos) [thumbs addObject:urls.lastObject ?: @""];
        [CLDSheet showPhotoPickerFrom:host title:CLDL(@"Какие фото скачать") subtitle:[NSString stringWithFormat:CLDL(@"в посте %lu фото · нажмите на нужные"), (unsigned long)photos.count]
                            thumbURLs:thumbs doneTitle:CLDL(@"Скачать") onDone:^(NSIndexSet *picked) {
            NSMutableArray *chosen = [NSMutableArray array];
            [picked enumerateIndexesUsingBlock:^(NSUInteger k, __unused BOOL *stop) { if (k < photos.count) [chosen addObject:photos[k]]; }];
            if (chosen.count) [CLDDownloader.shared downloadPhotos:chosen];
        }];
    };
    CLDPanel *p = [CLDPanel withTitle:photos.count ? CLDL(@"Скачать пост") : CLDL(@"Выбери качество")];
    __weak CLDPanel *wp = p;
    void (^then)(void (^)(void)) = ^(void (^act)(void)) {
        [wp close];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), act);
    };
    if (photos.count == 1) {
        [p view:CLDDownloadHero(@"photo", CLDL(@"Сохранить фото"), nil, ^{ then(^{ [CLDDownloader.shared downloadPhotos:photos]; }); }) height:64];
    } else if (photos.count > 1) {
        NSString *all = [NSString stringWithFormat:@"%@ (%lu)", CLDL(@"Все фото"), (unsigned long)photos.count];
        [p view:CLDDownloadHero(@"photo.on.rectangle", all, nil, ^{ then(^{ [CLDDownloader.shared downloadPhotos:photos]; }); }) height:64];
        [p item:@"checkmark.circle" title:CLDL(@"Выбрать фото") detail:nil tap:^{ dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), pickPhotos); }];
    } else {
        NSArray<NSDictionary *> *qs = [CLDDownloader videoQualitiesForAweme:aweme];
        if (!qs.count) {
            [p view:CLDDownloadHero(@"film", CLDL(@"Видео"), CLDL(@"Лучшее"), ^{ then(^{ [CLDDownloader.shared downloadVideoFromAweme:aweme]; }); }) height:64];
        } else {
            [qs enumerateObjectsUsingBlock:^(NSDictionary *q, NSUInteger i, __unused BOOL *stop) {
                NSInteger h = [q[@"h"] integerValue];
                NSString *title = h > 0 ? [NSString stringWithFormat:@"%ldp", (long)h] : CLDL(@"Лучшее");
                NSString *chip = qs.count < 2 ? nil : i == 0 ? CLDL(@"Лучшее") : i + 1 == qs.count ? CLDL(@"Худшее") : nil;
                NSString *url = q[@"u"];
                void (^go)(void) = ^{ [CLDDownloader.shared downloadVideoFromAweme:aweme preferring:url]; };
                if (i == 0) [p view:CLDDownloadHero(@"film.fill", title, chip, ^{ then(go); }) height:64];
                else [p item:h >= 720 ? @"film" : @"film.stack" title:title detail:chip tap:go];
            }];
            CLDLog(@"download: %lu sizes offered (%@)", (unsigned long)qs.count, [[qs valueForKey:@"h"] componentsJoinedByString:@"/"]);
        }
    }
    [p item:@"music.note" title:CLDL(@"Аудио") detail:nil tap:^{ [CLDDownloader.shared downloadAudioFromAweme:aweme]; }];
    if (orig) [p item:@"arrow.down.circle" title:CLDL(@"Как в TikTok") detail:CLDL(@"с водяным знаком") tap:^{
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), orig);
    }];
    // 22.12 (owner: the sponsor block «полностью» as the reference): there the owner alone marks the adverts, from the video's
    // actions, and the server takes marks only from the owner — so only the owner sees this (not on a photo post).
    if (!photos.count && [CLDRegistry.shared isOwnerCurrent]) {
        __weak AWEAwemeModel *wa = aweme;
        [p item:@"forward.fill" title:CLDL(@"Отметить рекламу") detail:CLDL(@"Где автор рекламирует что-то в видео") tap:^{
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                AWEAwemeModel *a = wa;
                UIViewController *host = [CLDDownloader topViewController];
                if (a && host) CLDSponsorMark(a, host);
            });
        }];
    }
    [p quiet:CLDL(@"Закрыть") tap:nil];
    [p show];
}

// Share → «Скачать» (video posts: AWEDownloadShareChannel; photo posts:
// AWEDownloadPhotoAlbumShareChannel — 0.14–0.19 hooked only the first, so photos from the
// feed went through TikTok's own watermarked download, report 0.19). NO = TikTok handles it.
static BOOL CLDInterceptShare(id ch, id completion) {
    if (objc_getAssociatedObject(ch, kCLDPassThroughKey)) {
        objc_setAssociatedObject(ch, kCLDPassThroughKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return NO;
    }
    if (![CLDSettings.shared boolForKey:@"feature.downloads"]) return NO;
    AWEAwemeModel *aweme = CLDSharedAweme(ch);
    if (!aweme) { CLDLog(@"download: no aweme in %@ context, TikTok handles it", NSStringFromClass([ch class])); return NO; }
    CLDLog(@"download: %@ → our sheet (%lu photos)", NSStringFromClass([ch class]), (unsigned long)[CLDDownloader photoURLsForAweme:aweme].count);
    __weak id weakCh = ch;
    id copied = [completion copy];
    void (^orig)(void) = ^{
        // TikTok's own path; its options are untouched (may add a watermark).
        id c = weakCh;
        if (!c) return;
        objc_setAssociatedObject(c, kCLDPassThroughKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        ((void (*)(id, SEL, id))objc_msgSend)(c, @selector(shareWithCompletion:), copied);
    };
    id panel = nil;
    @try { panel = CLDSafeKV(ch, @"shareView"); } @catch (__unused NSException *e) {}
    SEL dismiss = sel_registerName("dismissAnimated:completion:");
    void (^show)(void) = ^{ CLDShowDownloadMenu(aweme, orig); };
    if ([panel respondsToSelector:dismiss]) ((void (*)(id, SEL, BOOL, void (^)(void)))objc_msgSend)(panel, dismiss, YES, show);
    else show();
    return YES;
}

%hook AWEDownloadShareChannel
- (void)shareWithCompletion:(id)completion {
    BOOL mine = NO;
    @try { mine = CLDInterceptShare(self, completion); } @catch (__unused NSException *e) {}
    if (!mine) %orig;
}
%end

%hook AWEDownloadPhotoAlbumShareChannel
- (void)shareWithCompletion:(id)completion {
    BOOL mine = NO;
    @try { mine = CLDInterceptShare(self, completion); } @catch (__unused NSException *e) {}
    if (!mine) %orig;
}
%end

// 2.1.19 (owner: «видео скачиваются все равно с водяным знаком»): TikTok's second download tile («Скачать сейчас»,
// TTKDownloadNowShareChannel, there since 47.8) went past the mod and saved TikTok's watermarked file.
%hook TTKDownloadNowShareChannel
- (void)shareWithCompletion:(id)completion {
    BOOL mine = NO;
    @try { mine = CLDInterceptShare(self, completion); } @catch (__unused NSException *e) {}
    if (!mine) %orig;
}
%end

#pragma mark - Story share panel: «Скачать»

// A story's share panel has no download tile (report 0.19: rows «Отправить» / apps / «Жалоба»,
// «Отключить уведомления»). Ours goes right after the last tile of the bottom row, in the
// look of TikTok's own tiles. Only over a story (TTKStory2FeedCollectionView under the panel).
static const void *kStoryTileKey = &kStoryTileKey;

__unused static BOOL CLDHasViewOfClass(UIView *root, Class cls, int budget) {
    NSMutableArray<UIView *> *level = [NSMutableArray arrayWithObject:root];
    while (level.count && budget > 0) {
        NSMutableArray *next = [NSMutableArray array];
        for (UIView *v in level) {
            if ([v isKindOfClass:cls]) return YES;
            if (--budget <= 0) break;
            [next addObjectsFromArray:v.subviews];
        }
        level = next;
    }
    return NO;
}

static NSArray<UIView *> *CLDShareRows(UIView *root) {
    Class rowCls = objc_getClass("AWENShareRowView");
    NSMutableArray *out = [NSMutableArray array], *level = [NSMutableArray arrayWithObject:root];
    for (int d = 0; d < 12 && level.count; d++) {
        NSMutableArray *next = [NSMutableArray array];
        for (UIView *v in level) {
            if (rowCls && [v isKindOfClass:rowCls]) { [out addObject:v]; continue; }
            [next addObjectsFromArray:v.subviews];
        }
        level = next;
    }
    return out;
}

// The post behind the panel: the target of any of its channels (item.delegate is the channel).
static AWEAwemeModel *CLDPanelAweme(NSArray<UIView *> *rows) {
    for (UIView *row in rows) {
        NSArray *items = nil;
        @try { items = CLDSafeKV(row, @"items"); } @catch (__unused NSException *e) {}
        for (id item in [items isKindOfClass:NSArray.class] ? items : @[]) {
            id ch = nil;
            @try { ch = CLDSafeKV(item, @"delegate"); } @catch (__unused NSException *e) {}
            AWEAwemeModel *a = ch ? CLDSharedAweme(ch) : nil;
            if (a) return a;
        }
    }
    return nil;
}

// Does the panel already offer TikTok's own download? 0.70 (owner: «кнопка «Скачать» появляется даже
// там, где скачивание разрешено, и налезает на другую»): its channel may be named …Save… rather than
// …Download…, so the item titles are looked at too — any row, also cells not on screen (items).
static BOOL CLDIsDownloadTitle(NSString *t) {
    NSString *s = t.lowercaseString;
    for (NSString *w in @[@"скачать", @"сохранить видео", @"сохранить", @"download", @"save video", @"завантажити", @"зберегти відео", @"спампаваць", @"захаваць відэа"])
        if ([s hasPrefix:w]) return YES;
    return NO;
}
static BOOL CLDPanelHasDownload(NSArray<UIView *> *rows) {
    for (UIView *row in rows) {
        NSArray *items = nil;
        @try { items = CLDSafeKV(row, @"items"); } @catch (__unused NSException *e) {}
        for (id item in [items isKindOfClass:NSArray.class] ? items : @[]) {
            id ch = nil;
            @try { ch = CLDSafeKV(item, @"delegate"); } @catch (__unused NSException *e) {}
            NSString *cn = ch ? NSStringFromClass([ch class]) : @"";
            if ([cn containsString:@"Download"] || [cn containsString:@"SaveVideo"] || [cn containsString:@"SaveAlbum"] || [cn containsString:@"SaveLocal"]) return YES;
            for (NSString *k in @[@"title", @"name", @"text"]) {
                id tt = nil;
                @try { tt = CLDSafeKV(item, k); } @catch (__unused NSException *e) {}
                if ([tt isKindOfClass:NSString.class] && CLDIsDownloadTitle(tt)) return YES;
            }
        }
        for (UIView *c in row.subviews) {   // what is on screen
            UILabel *l = nil;
            @try { l = CLDSafeKV(c, @"titleLabel"); } @catch (__unused NSException *e) {}
            if ([l isKindOfClass:UILabel.class] && CLDIsDownloadTitle(l.text) && ![c isKindOfClass:objc_getClass("CLDStoryTile")]) return YES;
        }
    }
    return NO;
}

@interface CLDStoryTile : UIControl
@property (nonatomic, strong) AWEAwemeModel *aweme;
@property (nonatomic, weak) UIViewController *panel;
@end
@implementation CLDStoryTile
- (void)tapped {
    AWEAwemeModel *a = self.aweme;
    UIViewController *p = self.panel;
    void (^go)(void) = ^{ CLDShowDownloadMenu(a, nil); };
    if (p.presentingViewController) [p dismissViewControllerAnimated:YES completion:go];
    else go();
}
@end

// 0.69 (owner: «на видео, где нет кнопки «Скачать», мод сам её добавляет»): not only stories — any
// share panel for a post that came without TikTok's own download tile (the author switched
// downloads off) gets ours; tapping it opens the same «Скачать» sheet (video / photos / audio).
static void CLDAddStoryTile(UIViewController *vc) {
    if (![CLDSettings.shared boolForKey:@"feature.downloads"] || !vc.view.window) return;
    NSArray<UIView *> *rows = CLDShareRows(vc.view);
    if (CLDPanelHasDownload(rows)) {   // TikTok's own is there: ours never stays next to it
        UIView *mine = objc_getAssociatedObject(vc, kStoryTileKey);
        [mine removeFromSuperview];
        objc_setAssociatedObject(vc, kStoryTileKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    UIView *row = nil;
    for (UIView *r in rows) {
        if (!r.window || r.hidden) continue;
        if (!row || [r convertRect:r.bounds toView:nil].origin.y > [row convertRect:row.bounds toView:nil].origin.y) row = r;
    }
    if (!row) return;
    UICollectionViewCell *last = nil;
    for (UIView *c in row.subviews)
        if ([c isKindOfClass:UICollectionViewCell.class] && !c.hidden && (!last || CGRectGetMaxX(c.frame) > CGRectGetMaxX(last.frame))) last = (UICollectionViewCell *)c;
    if (!last) return;
    CLDStoryTile *tile = objc_getAssociatedObject(vc, kStoryTileKey);
    if (!tile) {
        AWEAwemeModel *aweme = CLDPanelAweme(rows);
        if (!aweme) { CLDLog(@"story download: no post behind the share panel"); return; }
        tile = [CLDStoryTile new];
        tile.aweme = aweme;
        tile.panel = vc;
        [tile addTarget:tile action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
        UIImageView *ownIcon = nil;
        UILabel *ownTitle = nil;
        @try { ownIcon = CLDSafeKV(last, @"imageView"); ownTitle = CLDSafeKV(last, @"titleLabel"); } @catch (__unused NSException *e) {}
        CGRect iconF = [ownIcon isKindOfClass:UIView.class] ? [ownIcon convertRect:ownIcon.bounds toView:last] : CGRectMake(6, 6, 52, 52);
        UIView *circle = [[UIView alloc] initWithFrame:iconF];
        circle.layer.cornerRadius = iconF.size.width / 2;
        circle.backgroundColor = [UIColor colorWithWhite:0.5 alpha:0.22];
        circle.userInteractionEnabled = NO;
        UIImageView *glyph = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"arrow.down.to.line"
                                                                          withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:iconF.size.width * 0.42 weight:UIImageSymbolWeightSemibold]]];
        glyph.tintColor = [ownTitle isKindOfClass:UILabel.class] && ownTitle.textColor ? ownTitle.textColor : UIColor.labelColor;
        glyph.center = CGPointMake(iconF.size.width / 2, iconF.size.height / 2);
        [circle addSubview:glyph];
        [tile addSubview:circle];
        UILabel *title = [UILabel new];
        title.text = CLDL(@"Скачать");
        title.textAlignment = NSTextAlignmentCenter;
        if ([ownTitle isKindOfClass:UILabel.class]) { title.font = ownTitle.font; title.textColor = ownTitle.textColor; }
        CGRect tf = [ownTitle isKindOfClass:UIView.class] ? [ownTitle convertRect:ownTitle.bounds toView:last] : CGRectMake(0, CGRectGetMaxY(iconF) + 4, last.bounds.size.width, 17);
        title.frame = CGRectMake(0, tf.origin.y, last.bounds.size.width, MAX(17, title.font.lineHeight + 2));
        [tile addSubview:title];
        objc_setAssociatedObject(vc, kStoryTileKey, tile, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CLDLog(@"story download: tile added");
    }
    if ((UIView *)tile == (UIView *)last) return;
    CGFloat gap = 4;
    for (UIView *c in row.subviews) if ([c isKindOfClass:UICollectionViewCell.class] && c != last && fabs(CGRectGetMaxX(c.frame) + 4 - last.frame.origin.x) < 12) gap = last.frame.origin.x - CGRectGetMaxX(c.frame);
    // The REAL end of the row (0.70): the last item's frame from the layout — the last cell on
    // screen is not the last item in a long row, and the tile landed on another button.
    CGRect end = last.frame;
    if ([row isKindOfClass:UICollectionView.class]) {
        UICollectionView *cv = (UICollectionView *)row;
        NSInteger sec = cv.numberOfSections - 1;
        NSInteger n = sec >= 0 ? [cv numberOfItemsInSection:sec] : 0;
        UICollectionViewLayoutAttributes *la = n > 0 ? [cv.collectionViewLayout layoutAttributesForItemAtIndexPath:[NSIndexPath indexPathForItem:n - 1 inSection:sec]] : nil;
        if (la) end = la.frame;
    }
    if (tile.superview != row) [row addSubview:tile];
    // 2.1.16 (owner: «когда у видео отключено скачивание, надо сильно листать вбок, чтобы кнопка мода появилась»): the
    // tile is the row's FIRST item now — the row's list is moved right by its room (its left inset) and the tile sits in
    // front of TikTok's first item, where it is seen at once.
    if ([row isKindOfClass:UICollectionView.class]) {
        UICollectionView *cv = (UICollectionView *)row;
        CGRect first = end;
        NSInteger sec0 = cv.numberOfSections > 0 && [cv numberOfItemsInSection:0] > 0 ? 0 : -1;
        UICollectionViewLayoutAttributes *fa = sec0 == 0 ? [cv.collectionViewLayout layoutAttributesForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]] : nil;
        if (fa) first = fa.frame;
        static const void *kTileRoomKey = &kTileRoomKey;
        CGFloat w = last.bounds.size.width, room = w + gap;
        CGFloat had = [objc_getAssociatedObject(cv, kTileRoomKey) doubleValue];
        if (fabs(had - room) > 0.5) {
            UIEdgeInsets in = cv.contentInset;
            in.left += room - had;
            cv.contentInset = in;
            if (cv.contentOffset.x <= -in.left + room + 1) cv.contentOffset = CGPointMake(-in.left, cv.contentOffset.y);
            objc_setAssociatedObject(cv, kTileRoomKey, @(room), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        tile.frame = CGRectMake(CGRectGetMinX(first) - room, first.origin.y, w, last.bounds.size.height);
        return;
    }
    tile.frame = CGRectMake(CGRectGetMaxX(end) + gap, end.origin.y, last.bounds.size.width, last.bounds.size.height);
    // A long row scrolls: make room for the tile at its end so it can be reached.
    if ([row isKindOfClass:UIScrollView.class]) {
        UIScrollView *sv = (UIScrollView *)row;
        CGFloat need = CGRectGetMaxX(tile.frame) + gap;
        if (sv.contentSize.width < need) sv.contentSize = CGSizeMake(need, sv.contentSize.height);
    }
}

#ifndef CLD_DOWNLOADS_ON
#define CLD_DOWNLOADS_ON ([CLDSettings.shared boolForKey:@"feature.downloads"])
#endif
// 2.1.6 (owner: «когда зажимаешь экран и через меню зажатия скачиваешь видео, где выключены скачивания, кнопка «Скачать»
// прячется за интерфейсом — надо тянуть меню с действиями влево»): for such a video TikTok adds its download action last,
// past the edge of the row. With «Загрузки» on it goes first, where it is seen at once.
static BOOL CLDIsDownloadItem(id it) {
    NSMutableArray *names = [NSMutableArray arrayWithObject:NSStringFromClass([it class])];
    for (NSString *k in @[@"channel", @"shareChannel", @"item", @"model"]) {
        @try { id v = CLDSafeKV(it, k); if (v) [names addObject:NSStringFromClass([v class])]; } @catch (__unused NSException *e) {}
    }
    for (NSString *n in names) if ([n containsString:@"Download"] || [n containsString:@"SaveVideo"] || [n containsString:@"SaveLocal"]) return YES;
    return NO;
}

// 19.12 (owner, kit №22): «Моя рамка» from the share panel — no button of its own (there is none on the photo): a long
// press on the panel's title («Отправить») and a VoiceOver action on it open the choice of one's own frame (№13). The panel,
// its post, folder, chosen people and draft stay as they were under the sheet; choosing sends nothing.
void CLDPickMyFrame(UIViewController *host, void (^done)(void));
static const void *kTitleFrameKey = &kTitleFrameKey;
@interface CLDShareTitleTarget : NSObject
@property (nonatomic, weak) UIViewController *panel;
@end
@implementation CLDShareTitleTarget
- (void)held:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan || !self.panel) return;
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    CLDPickMyFrame(self.panel, nil);
}
@end
static void CLDShareTitleFrame(UIViewController *vc) {
    UIView *root = vc.view;
    if (!root.window || objc_getAssociatedObject(vc, kTitleFrameKey)) return;
    // the title: the highest one-line label near the middle of the panel's top
    UILabel *best = nil;
    CGFloat bestY = CGFLOAT_MAX, midX = CGRectGetMidX(root.bounds);
    NSMutableArray *q = [NSMutableArray arrayWithObject:root];
    NSMutableOrderedSet<NSString *> *cells = [NSMutableOrderedSet orderedSet];
    for (NSUInteger n = 0; q.count && n < 1500; n++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        if ([v isKindOfClass:UILabel.class] && !v.hidden && v.alpha > 0.1) {
            UILabel *l = (UILabel *)v;
            CGRect f = [l convertRect:l.bounds toView:root];
            if (l.text.length >= 3 && l.text.length <= 24 && l.font.pointSize >= 15 && fabs(CGRectGetMidX(f) - midX) < 40 && f.origin.y < bestY && f.size.height < 40) {
                best = l; bestY = f.origin.y;
            }
        }
        if ([v isKindOfClass:UICollectionViewCell.class] && cells.count < 16) [cells addObject:NSStringFromClass(v.class)];
        [q addObjectsFromArray:v.subviews];
    }
    // once per launch: which cells the panel's lists are made of (for the folder chips of №22, which need the people's cells)
    static BOOL logged;
    if (!logged && cells.count) { logged = YES; CLDLog(@"share panel cells: %@", [cells.array componentsJoinedByString:@", "]); }
    if (!best) return;
    CLDShareTitleTarget *t = [CLDShareTitleTarget new];
    t.panel = vc;
    objc_setAssociatedObject(vc, kTitleFrameKey, t, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    UILongPressGestureRecognizer *g = [[UILongPressGestureRecognizer alloc] initWithTarget:t action:@selector(held:)];
    g.minimumPressDuration = 0.45;
    [best addGestureRecognizer:g];
    best.userInteractionEnabled = YES;
    __weak UIViewController *wvc = vc;
    UIAccessibilityCustomAction *a = [[UIAccessibilityCustomAction alloc] initWithName:CLDL(@"Моя рамка") actionHandler:^BOOL(__unused UIAccessibilityCustomAction *x) {
        if (!wvc) return NO;
        CLDPickMyFrame(wvc, nil);
        return YES;
    }];
    best.accessibilityCustomActions = [(best.accessibilityCustomActions ?: @[]) arrayByAddingObject:a];
    CLDLog(@"share panel: «Моя рамка» on the title «%@»", best.text);
}

%hook TTKNSharePanelViewController
// 2.1.138 (outside report on 2.3.1, Saved 321538 №5): TikTok returns a BOOL here and its caller reads it; the hook kept
// it void and the caller got whatever was left in the register. The original's answer is handed back now.
- (BOOL)applyActionRowItems:(NSArray *)items {
    if (CLD_DOWNLOADS_ON && [items isKindOfClass:NSArray.class] && items.count > 1) {
        @try {
            NSUInteger at = [items indexOfObjectPassingTest:^BOOL(id it, __unused NSUInteger i, __unused BOOL *stop) { return CLDIsDownloadItem(it); }];
            if (at != NSNotFound && at > 0) {
                NSMutableArray *m = [items mutableCopy];
                id it = m[at];
                [m removeObjectAtIndex:at];
                [m insertObject:it atIndex:0];
                items = m;
                static int n; if (n++ < 2) CLDLog(@"share panel: download moved to the front (was %lu)", (unsigned long)at);
            }
        } @catch (__unused NSException *e) {}
    }
    return %orig(items);
}
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    @try { CLDAddStoryTile((UIViewController *)self); } @catch (__unused NSException *e) {}
    @try { CLDShareTitleFrame((UIViewController *)self); } @catch (__unused NSException *e) {}
}
- (void)viewDidLayoutSubviews {
    %orig;
    @try { if (objc_getAssociatedObject(self, kStoryTileKey)) CLDAddStoryTile((UIViewController *)self); } @catch (__unused NSException *e) {}
}
%end

// Native-button unlock. Lets TikTok's own Share/Download buttons light up for
// videos the app would otherwise block (download-disabled, geo-blocked, flagged
// "prohibited"/"classified"). Same feature.downloads toggle as the sheet above, so
// it stays off by default. When off we fall through to %orig and change nothing.
//
// Selectors are from the 47.4.0 class-dump used by the source we ported from;
// VERIFY ON DEVICE for 47.5.0 — if a getter was renamed the hook is simply a no-op,
// it can't crash. 47.5.0 uses the AWE* classes (AWEAwemeModel is what CLDDownloader
// already resolves), so we hook those only.
#ifndef CLD_DOWNLOADS_ON
#define CLD_DOWNLOADS_ON ([CLDSettings.shared boolForKey:@"feature.downloads"])
#endif

// Logos drops the closing brace of one-line methods — keep each body multi-line.
%hook AWEAwemeModel
- (BOOL)isGeoBlock {
    return CLD_DOWNLOADS_ON ? NO : %orig;
}
- (BOOL)isProhibited {
    return CLD_DOWNLOADS_ON ? NO : %orig;
}
- (BOOL)isContentClassified {
    return CLD_DOWNLOADS_ON ? NO : %orig;
}
- (NSInteger)preventDownloadType {
    return CLD_DOWNLOADS_ON ? 0 : %orig;
}
// 47.5.0: the author's "downloads off" also comes through these (the Share panel then
// leaves out its Download tile) — reported as allowed, so the tile and our sheet show.
- (BOOL)disableDownload {
    return CLD_DOWNLOADS_ON ? NO : %orig;
}
- (BOOL)preventDownload {
    return CLD_DOWNLOADS_ON ? NO : %orig;
}
%end

%hook AWELongVideoControlModel
- (BOOL)allowDownload {
    return CLD_DOWNLOADS_ON ? YES : %orig;
}
- (NSInteger)preventDownloadType {
    return CLD_DOWNLOADS_ON ? 0 : %orig;
}
%end

%hook AWEUserModel
- (BOOL)preventDownload {
    return CLD_DOWNLOADS_ON ? NO : %orig;
}
%end

%hook AWEAwemeStatusModel
- (BOOL)allowShare {
    return CLD_DOWNLOADS_ON ? YES : %orig;
}
- (BOOL)allowDownload {
    return CLD_DOWNLOADS_ON ? YES : %orig;
}
%end

#pragma mark - comment photos: no watermark, our wave HUD

// Saving a photo from comments runs TikTok's own media download with an
// AWEMediaDownloadConfigCommentImage (class-dump 47.5.0). With feature.downloads on: no
// client / server watermark, never "download forbidden", and TikTok's loading view is
// replaced by the mod's wave HUD, driven by TikTok's own start / success / failure events
// (TTKDownloadTracker). No progress is reported, so the wave eases towards 90 % meanwhile.
static BOOL CLDIsCommentImageConfig(id cfg) {
    static Class c;
    if (!c) c = NSClassFromString(@"AWEMediaDownloadConfigCommentImage");
    return c && [cfg isKindOfClass:c];
}

static CLDDownloadHUD *gPhotoHUD;
static NSTimer *gPhotoTick;

static void CLDPhotoHUDEnd(BOOL ok) {
    [gPhotoTick invalidate];
    gPhotoTick = nil;
    if (ok) [gPhotoHUD finishWithTitle:CLDL(@"Фото сохранено") subtitle:CLDL(@"без водяного знака")];
    else [gPhotoHUD failWithTitle:CLDL(@"Не удалось сохранить фото")];
    gPhotoHUD = nil;
}

%hook AWEMediaDownloadConfigCommentImage
- (BOOL)needClientWaterMark {
    return CLD_DOWNLOADS_ON ? NO : %orig;
}
- (BOOL)isForbidDownload {
    return CLD_DOWNLOADS_ON ? NO : %orig;
}
%end

// 2.1.48 (owner: «когда фото из комментов качаешь, тупо ТТ вылетает»): the watermarked address was answered with nil, and
// TikTok passes it on without a check (into a request / a dictionary), which ends the app. The address without the mark
// stands in for it now, and is the download address too; nil is never handed back.
static id CLDNoMarkURL(id cfg) {
    SEL s = NSSelectorFromString(@"p_clientOrNoWatermarkDownloadURL");
    if (![cfg respondsToSelector:s]) return nil;
    id u = ((id (*)(id, SEL))objc_msgSend)(cfg, s);
    return [u isKindOfClass:NSURL.class] || ([u isKindOfClass:NSString.class] && [u length]) ? u : nil;
}
%hook AWEMediaDownloadConfigCommon
- (id)serverWaterMarkURL {
    id u = %orig;
    if (!CLD_DOWNLOADS_ON || !CLDIsCommentImageConfig(self)) return u;
    @try { id nm = CLDNoMarkURL(self); if (nm) return nm; } @catch (__unused NSException *e) {}
    return u;
}
- (id)downloadURL {
    id u = %orig;
    if (!CLD_DOWNLOADS_ON || !CLDIsCommentImageConfig(self)) return u;
    @try { id nm = CLDNoMarkURL(self); if (nm) return nm; } @catch (__unused NSException *e) {}
    return u;
}
%end

%hook AWEMediaDownloadLoadingView
- (void)show {
    id cfg = nil;
    @try { cfg = [(id)self valueForKey:@"config"]; } @catch (__unused NSException *e) {}
    if (CLD_DOWNLOADS_ON && CLDIsCommentImageConfig(cfg)) return;   // our HUD instead
    %orig;
}
%end

%hook TTKDownloadTracker
+ (void)trackerDownloadStartWithConfig:(id)config item:(id)item {
    %orig;
    if (!CLD_DOWNLOADS_ON || !CLDIsCommentImageConfig(config)) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        [gPhotoTick invalidate];
        gPhotoHUD = [CLDDownloadHUD showInKeyWindow];
        [gPhotoHUD setTitle:CLDL(@"Сохраняю фото") subtitle:CLDL(@"из комментария")];
        __block double p = 0.05;
        gPhotoTick = [NSTimer scheduledTimerWithTimeInterval:0.1 repeats:YES block:^(__unused NSTimer *t) {
            p += (0.9 - p) * 0.08;
            [gPhotoHUD setProgress:p];
        }];
    });
}
+ (void)trackerDownloadFinishSuccessWithConfig:(id)config item:(id)item status:(unsigned long long)status {
    %orig;
    if (CLDIsCommentImageConfig(config)) dispatch_async(dispatch_get_main_queue(), ^{ if (gPhotoHUD) CLDPhotoHUDEnd(YES); });
}
+ (void)trackerDownloadFinishFailedWithConfig:(id)config item:(id)item status:(unsigned long long)status errorDesc:(id)desc error:(id)error {
    %orig;
    if (CLDIsCommentImageConfig(config)) dispatch_async(dispatch_get_main_queue(), ^{ if (gPhotoHUD) CLDPhotoHUDEnd(NO); });
}
+ (void)trackerDownloadCancelWithConfig:(id)config downloadPhotoCount:(long long)count isDownloading:(BOOL)downloading {
    %orig;
    if (CLDIsCommentImageConfig(config)) dispatch_async(dispatch_get_main_queue(), ^{ if (gPhotoHUD) CLDPhotoHUDEnd(NO); });
}
%end

#pragma mark - stickers: «Скачать» in the sticker panel

// Tapping a sticker opens TikTok's sticker panel (chats: IMStickerDetailPanelViewController
// / AWEIMStickerPreviewPanelViewController, comments: CommentStickerPreviewPanelView). A
// «Скачать» pill is added to it: it saves the sticker the panel shows (its largest
// picture) to the photo library — an animated one as its GIF / WebP data, a still one as PNG.
static const void *kStickerBtnKey = &kStickerBtnKey;

static UIImageView *CLDLargestImageView(UIView *root) {
    UIImageView *best = nil;
    CGFloat bestArea = 0;
    NSMutableArray<UIView *> *level = [NSMutableArray arrayWithObject:root];
    for (int d = 0; d < 14 && level.count; d++) {
        NSMutableArray *next = [NSMutableArray array];
        for (UIView *v in level) {
            if (v.hidden || v.alpha < 0.01) continue;
            CGFloat area = v.bounds.size.width * v.bounds.size.height;
            if ([v isKindOfClass:UIImageView.class] && ((UIImageView *)v).image && area > bestArea) { best = (UIImageView *)v; bestArea = area; }
            [next addObjectsFromArray:v.subviews];
        }
        level = next;
    }
    return best;
}

// 2.1.8 (owner: «вместо видео-стикера при скачивании видео-стикера скачивается фото»): the largest picture of the panel
// is only the video sticker's still. The sticker's own file is looked for first: an http(s) address in the panel's
// controllers and their models (a few levels of their object properties), a video-looking one preferred; it is saved
// by the comment stickers' saver, which tells a video from an animated picture by the data itself.
extern void CLDStickerSave(NSURL *url, BOOL asVideo, void (^done)(BOOL ok));
// 2.1.16 (owner's crash log 23.11 21:30: «когда пытаешься скачать стикер, TikTok крашится»): -valueForKey: was sent to
// TikTok's objects found on the way, some of them pure Swift objects. Those do not know KVC at all, and Swift ends the
// app on an unknown message (no exception @try could catch). Only getters an object really has are called now
// (CLDSafeKV, here and everywhere in this file), and the walk remembers objects by address, neither retaining them
// nor taking weak references to them.
// 2.1.48 (owner's crash 28.11: a tap on «Скачать», then an endless array): the walk called every object property it met,
// system ones included — NSSet's `ef_subsets` (a category of EmailFoundation) builds every subset of the set. And walking
// the whole screen's models picked up other stickers' addresses («сохраняются вообще не те стикеры»). Now only the app's own
// model classes are walked (no system class, no lists of other items), and the shown sticker's own model comes first.
static BOOL CLDSystemObject(id obj) {
    const char *n = object_getClassName(obj);
    if (n && !strncmp(n, "_Tt", 3)) return NO;   // TikTok's Swift classes
    return !n || !strncmp(n, "NS", 2) || !strncmp(n, "__NS", 4) || !strncmp(n, "UI", 2) || !strncmp(n, "CA", 2) || n[0] == '_'
        || !strncmp(n, "AV", 2) || !strncmp(n, "OS_", 3) || !strncmp(n, "CF", 2) || !strncmp(n, "Swift.", 6);
}
static BOOL CLDSkipProperty(NSString *name) {
    NSString *l = name.lowercaseString;
    for (NSString *bad in @[@"delegate", @"parent", @"view", @"controller", @"superclass", @"list", @"array", @"datasource",
                            @"items", @"models", @"recommend", @"related", @"history", @"cache", @"manager", @"service"])
        if ([l containsString:bad]) return YES;
    return NO;
}
static void CLDCollectURLs(id obj, int depth, NSMutableOrderedSet<NSString *> *out, NSHashTable *seen) {
    if (!obj || depth > 3 || out.count > 40 || [seen containsObject:obj]) return;
    [seen addObject:obj];
    if ([obj isKindOfClass:NSURL.class]) obj = [(NSURL *)obj absoluteString];
    if ([obj isKindOfClass:NSString.class]) { if ([obj hasPrefix:@"http"]) [out addObject:obj]; return; }
    if ([obj isKindOfClass:NSArray.class]) {   // a model's own url list (the same picture at several sizes)
        NSArray *a = obj;
        for (NSUInteger i = 0; i < MIN((NSUInteger)8, a.count); i++) CLDCollectURLs(a[i], depth + 1, out, seen);
        return;
    }
    if ([obj isKindOfClass:NSDictionary.class]) {
        NSUInteger k = 0;
        for (id key in (NSDictionary *)obj) { if (k++ > 16) break; CLDCollectURLs(((NSDictionary *)obj)[key], depth + 1, out, seen); }
        return;
    }
    if (CLDSystemObject(obj)) return;
    for (Class c = [obj class]; c && c != NSObject.class; c = class_getSuperclass(c)) {
        const char *cn = class_getName(c);
        if (!strncmp(cn, "NS", 2) || !strncmp(cn, "UI", 2)) break;
        unsigned n = 0;
        objc_property_t *pl = class_copyPropertyList(c, &n);
        for (unsigned i = 0; i < n && out.count <= 40; i++) {
            const char *attr = property_getAttributes(pl[i]);
            if (!attr || strncmp(attr, "T@", 2) != 0) continue;   // objects only
            NSString *name = @(property_getName(pl[i]));
            if (CLDSkipProperty(name)) continue;
            const char *g = strstr(attr, ",G");   // a custom getter name
            NSString *getter = name;
            if (g) { g += 2; const char *e = strchr(g, ','); getter = e ? [[NSString alloc] initWithBytes:g length:(NSUInteger)(e - g) encoding:NSUTF8StringEncoding] : @(g); }
            id v = getter.length ? CLDSafeKV(obj, getter) : nil;
            CLDCollectURLs(v, depth + 1, out, seen);
        }
        free(pl);
    }
}
static NSURL *CLDStickerFileURL(UIView *panel) {
    NSMutableOrderedSet<NSString *> *urls = [NSMutableOrderedSet orderedSet];
    NSHashTable *seen = [NSHashTable hashTableWithOptions:NSPointerFunctionsOpaqueMemory | NSPointerFunctionsOpaquePersonality];
    for (UIResponder *r = panel; r && !urls.count; r = r.nextResponder) {
        if (![r isKindOfClass:UIViewController.class]) continue;
        // the shown sticker's own model first: the controller's properties named after it
        for (NSString *k in @[@"sticker", @"stickerModel", @"stickerItem", @"emoji", @"emojiModel", @"model", @"item", @"viewModel"]) {
            id m = CLDSafeKV(r, k);
            if (m) CLDCollectURLs(m, 0, urls, seen);
            if (urls.count) break;
        }
        if (!urls.count) CLDCollectURLs(r, 0, urls, seen);
    }
    NSString *video = nil, *any = nil;
    for (NSString *u in urls) {
        NSString *l = u.lowercaseString;
        if ([l containsString:@"avatar"] || [l containsString:@"profile"]) continue;
        if (!video && ([l containsString:@".mp4"] || [l containsString:@"video"] || [l containsString:@"mime_type=video"])) video = u;
        // the reference: the same picture comes at several sizes, and the longest address is the largest one
        if (([l containsString:@"sticker"] || [l containsString:@"emoji"] || [l containsString:@"tos-"]) && u.length > any.length) any = u;
    }
    NSString *pick = video ?: any;
    return pick ? [NSURL URLWithString:pick] : nil;
}

static void CLDSaveStickerImage(UIView *panel);
extern void CLDStickerSaveFrames(NSArray<UIImage *> *frames, NSArray<NSNumber *> *delays, BOOL asVideo, void (^done)(BOOL ok));
NSArray<UIImage *> *CLDFramesOfImage(id img, NSArray<NSNumber *> **delays);

// 2.1.30 (owner: «стикеры не скачиваются»): the panel itself is asked first, as the comments' saver does: a video
// sticker's player file, then the frames its largest animated view is playing (TikTok's decoder already read them),
// then the file found in the models, then the still picture. Each try is written to the log («sticker panel: …»).
static NSURL *CLDPanelPlayerURL(CALayer *l, int depth) {
    if ([l isKindOfClass:AVPlayerLayer.class]) {
        AVAsset *a = ((AVPlayerLayer *)l).player.currentItem.asset;
        if ([a isKindOfClass:AVURLAsset.class]) return ((AVURLAsset *)a).URL;
    }
    if (depth <= 0) return nil;
    for (CALayer *s in l.sublayers) { NSURL *u = CLDPanelPlayerURL(s, depth - 1); if (u) return u; }
    return nil;
}
static NSArray<UIImage *> *CLDPanelFrames(UIView *root, NSArray<NSNumber *> **delays, NSString **where) {
    NSArray *best = nil, *bestDelays = nil;
    CGFloat bestArea = 0;
    NSMutableArray<UIView *> *level = [NSMutableArray arrayWithObject:root];
    for (int d = 0; d < 14 && level.count; d++) {
        NSMutableArray *next = [NSMutableArray array];
        for (UIView *v in level) {
            if (v.hidden || v.alpha < 0.01) continue;
            [next addObjectsFromArray:v.subviews];
            CGFloat area = v.bounds.size.width * v.bounds.size.height;
            if (area < 40 * 40 || area <= bestArea) continue;
            for (NSString *k in @[@"animateImage", @"animatedImage", @"image"]) {
                SEL sel = NSSelectorFromString(k);
                if (![v respondsToSelector:sel]) continue;
                id img = ((id (*)(id, SEL))objc_msgSend)(v, sel);
                NSArray *ds = nil;
                NSArray *f = CLDFramesOfImage(img, &ds);
                if (f.count > 1) { best = f; bestDelays = ds; bestArea = area; if (where) *where = NSStringFromClass(v.class); break; }
            }
        }
        level = next;
    }
    if (delays) *delays = bestDelays;
    return best;
}

static NSString *CLDPanelName(UIView *panel) {
    id owner = [panel.nextResponder isKindOfClass:UIViewController.class] ? panel.nextResponder : panel;
    return NSStringFromClass([owner class]);
}
void CLDSaveSticker(UIView *panel) {
    NSURL *player = nil, *file = nil;
    NSArray<UIImage *> *frames = nil;
    NSArray<NSNumber *> *delays = nil;
    NSString *where = nil;
    @try { player = CLDPanelPlayerURL(panel.layer, 14); } @catch (__unused NSException *e) {}
    if (!(player.isFileURL || [player.scheme hasPrefix:@"http"])) player = nil;
    @try { if (!player) frames = CLDPanelFrames(panel, &delays, &where); } @catch (__unused NSException *e) {}
    @try { if (!player) file = CLDStickerFileURL(panel); } @catch (__unused NSException *e) {}
    if (frames && file) {   // an animated view: its own file first when that is a video, else the frames it plays
        NSString *l = file.absoluteString.lowercaseString;
        if (![l containsString:@".mp4"] && ![l containsString:@"video"]) file = nil;
    }
    UIImageView *iv = CLDLargestImageView(panel);
    CLDLog(@"sticker panel: %@, player %@, %lu frames (%@), file %@%@, picture %@ %.0fx%.0f",
           CLDPanelName(panel), player.lastPathComponent ?: @"-", (unsigned long)frames.count, where ?: @"-",
           file.host ?: @"-", file ? [@"/…" stringByAppendingString:file.lastPathComponent ?: @""] : @"",
           iv ? NSStringFromClass(iv.class) : @"-", iv.bounds.size.width, iv.bounds.size.height);
    __weak UIView *wp = panel;
    void (^still)(void) = ^{ UIView *p = wp; if (p) CLDSaveStickerImage(p); else CLDLog(@"sticker panel: closed before the picture was saved"); };
    if (!player && !frames && !file) { still(); return; }
    CLDDownloadHUD *hud = [CLDDownloadHUD showInKeyWindow];
    [hud setTitle:CLDL(@"Сохраняю стикер") subtitle:nil];
    [hud setProgress:0.3];
    void (^done)(BOOL) = ^(BOOL ok) {
        if (ok) { [hud finishWithTitle:CLDL(@"Стикер сохранён") subtitle:CLDL(@"в галерее")]; return; }
        // Not a moving sticker after all (or its file did not open): the picture, as before.
        CLDLog(@"sticker panel: the animated sticker did not save, saving its picture");
        [hud failWithTitle:CLDL(@"Сохраняю картинку стикера")];
        still();
    };
    if (frames && !file) CLDStickerSaveFrames(frames, delays, YES, done);
    else CLDStickerSave(player ?: file, YES, done);
}

static void CLDSaveStickerImage(UIView *panel) {
    UIImageView *iv = CLDLargestImageView(panel);
    UIImage *img = iv.image;
    CLDDownloadHUD *hud = [CLDDownloadHUD showInKeyWindow];
    [hud setTitle:CLDL(@"Сохраняю стикер") subtitle:nil];
    [hud setProgress:0.3];
    if (!img) { CLDLog(@"sticker panel: no picture found in %@", CLDPanelName(panel)); [hud failWithTitle:CLDL(@"Стикер не найден")]; return; }
    NSData *data = nil;
    SEL animated = NSSelectorFromString(@"animatedImageData");   // YYImage (animated stickers)
    if ([img respondsToSelector:animated]) data = ((id (*)(id, SEL))objc_msgSend)(img, animated);
    if (![data isKindOfClass:NSData.class] || !data.length) data = UIImagePNGRepresentation(img);
    if (!data.length) { [hud failWithTitle:CLDL(@"Не удалось сохранить стикер")]; return; }
    void (^save)(void) = ^{
        [PHPhotoLibrary.sharedPhotoLibrary performChanges:^{
            [[PHAssetCreationRequest creationRequestForAsset] addResourceWithType:PHAssetResourceTypePhoto data:data options:nil];
        } completionHandler:^(BOOL ok, NSError *err) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (ok) [hud finishWithTitle:CLDL(@"Стикер сохранён") subtitle:CLDL(@"в галерее")];
                else { CLDLog(@"sticker save failed: %@", err); [hud failWithTitle:@"Не удалось сохранить стикер"]; }
            });
        }];
    };
    [PHPhotoLibrary requestAuthorizationForAccessLevel:PHAccessLevelAddOnly handler:^(PHAuthorizationStatus st) {
        if (st == PHAuthorizationStatusAuthorized || st == PHAuthorizationStatusLimited) save();
        else dispatch_async(dispatch_get_main_queue(), ^{ [hud failWithTitle:CLDL(@"Нет доступа к галерее")]; });
    }];
}

// 18.12 (owner, Saved 326523: «кнопка скачать стикер должна быть как системная, тот же цвет, такая же форма и размер, и она в
// ряду системных, типо она их сдвигает чуть-чуть»): the panel's own row («Поделиться», «Сохранить») is found by its shape — two
// or more buttons side by side in the panel's lower part, one height. «Скачать» joins it at its end in the left button's colour,
// font and capsule: added to the row's stack view when it is one, otherwise the row is cut into equal parts again after every
// layout. With no such row the pill at the top stays as before.
static UIColor *CLDFillOf(UIView *v) {
    for (UIView *x = v; x; x = x.subviews.firstObject) {
        if (x.backgroundColor && CGColorGetAlpha(x.backgroundColor.CGColor) > 0.05) return x.backgroundColor;
        if (x.layer.backgroundColor && CGColorGetAlpha(x.layer.backgroundColor) > 0.05) return [UIColor colorWithCGColor:x.layer.backgroundColor];
        if (x != v && !CGSizeEqualToSize(x.bounds.size, v.bounds.size)) break;
    }
    return nil;
}
static UILabel *CLDFirstLabel(UIView *v, int depth) {
    if ([v isKindOfClass:UILabel.class] && [(UILabel *)v text].length) return (UILabel *)v;
    if (depth <= 0) return nil;
    for (UIView *s in v.subviews) { UILabel *l = CLDFirstLabel(s, depth - 1); if (l) return l; }
    return nil;
}
static const void *kStickerRowKey = &kStickerRowKey;
static NSArray<UIView *> *CLDStickerRow(UIView *panel) {
    CGFloat H = panel.bounds.size.height;
    NSMutableArray<UIView *> *found = [NSMutableArray array], *q = [NSMutableArray arrayWithObject:panel];
    for (int n = 0; q.count && n < 400; n++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        if (v.hidden || v.alpha < 0.05 || v == objc_getAssociatedObject(panel, kStickerBtnKey)) continue;
        CGRect f = [v convertRect:v.bounds toView:panel];
        BOOL shape = v != panel && f.size.height >= 34 && f.size.height <= 64 && f.size.width >= 70 && CGRectGetMidY(f) > H * 0.45;
        if (shape && ([v isKindOfClass:UIControl.class] || v.gestureRecognizers.count) && CLDFirstLabel(v, 3)) { [found addObject:v]; continue; }
        [q addObjectsFromArray:v.subviews];
    }
    for (UIView *a in found) {
        CGRect fa = [a convertRect:a.bounds toView:panel];
        NSMutableArray<UIView *> *row = [NSMutableArray arrayWithObject:a];
        for (UIView *b in found) {
            if (b == a || b.superview != a.superview) continue;
            CGRect fb = [b convertRect:b.bounds toView:panel];
            if (fabs(CGRectGetMidY(fa) - CGRectGetMidY(fb)) < 3 && fabs(fa.size.height - fb.size.height) < 3) [row addObject:b];
        }
        if (row.count >= 2) return [row sortedArrayUsingComparator:^NSComparisonResult(UIView *x, UIView *y) { return [@(x.frame.origin.x) compare:@(y.frame.origin.x)]; }];
    }
    return nil;
}
// The row cut into equal parts with «Скачать» last (a row that is not a stack view; again after each of TikTok's layouts).
static const void *kStickerGapKey = &kStickerGapKey;
static void CLDLayStickerRowNow(UIView *panel) {
    UIButton *b = objc_getAssociatedObject(panel, kStickerBtnKey);
    NSArray<UIView *> *row = objc_getAssociatedObject(panel, kStickerRowKey);
    if (!b || row.count < 2 || b.superview != row.firstObject.superview) return;
    CGFloat x0 = CGRectGetMinX(row.firstObject.frame), x1 = MAX(CGRectGetMaxX(row.lastObject.frame), CGRectGetMaxX(b.frame));
    NSNumber *g = objc_getAssociatedObject(panel, kStickerGapKey);
    if (!g) { g = @(MAX(8, CGRectGetMinX(row[1].frame) - CGRectGetMaxX(row[0].frame))); objc_setAssociatedObject(panel, kStickerGapKey, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    CGFloat gap = g.doubleValue;
    NSUInteger n = row.count + 1;
    CGFloat w = floor((x1 - x0 - gap * (n - 1)) / n), y = row.firstObject.frame.origin.y, h = row.firstObject.frame.size.height;
    if (w < 60) return;
    for (NSUInteger i = 0; i < row.count; i++) {
        CGRect f = CGRectMake(x0 + i * (w + gap), y, w, h);
        if (!CGRectEqualToRect(row[i].frame, f)) row[i].frame = f;
    }
    CGRect f = CGRectMake(x0 + row.count * (w + gap), y, x1 - (x0 + row.count * (w + gap)), h);
    if (!CGRectEqualToRect(b.frame, f)) b.frame = f;
}
// The row's own view may lay its buttons out after the panel: once now and once when this layout pass is over.
static void CLDLayStickerRow(UIView *panel) {
    if (!objc_getAssociatedObject(panel, kStickerRowKey)) return;
    CLDLayStickerRowNow(panel);
    __weak UIView *wp = panel;
    dispatch_async(dispatch_get_main_queue(), ^{ UIView *p = wp; if (p) CLDLayStickerRowNow(p); });
}
static BOOL CLDJoinStickerRow(UIView *panel) {
    NSArray<UIView *> *row = CLDStickerRow(panel);
    if (!row) return NO;
    UIView *src = row.firstObject;
    // 23.12 (support chat 3924): buttons that constraints hold cannot be moved by frames — the next layout puts them back under
    // ours. Such a row takes the round button (CLDStickerPanelDownload.x) or none.
    if (![src.superview isKindOfClass:UIStackView.class])
        for (UIView *v in row) if (!v.translatesAutoresizingMaskIntoConstraints) return NO;
    UILabel *sl = CLDFirstLabel(src, 3);
    CGFloat h = src.bounds.size.height;
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    [b setTitle:CLDL(@"Скачать") forState:UIControlStateNormal];
    b.titleLabel.font = sl.font ?: [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    b.titleLabel.adjustsFontSizeToFitWidth = YES;
    b.titleLabel.minimumScaleFactor = 0.75;
    [b setTitleColor:sl.textColor ?: UIColor.whiteColor forState:UIControlStateNormal];
    b.backgroundColor = CLDFillOf(src) ?: [UIColor colorWithWhite:0.22 alpha:1];
    b.layer.cornerRadius = src.layer.cornerRadius > 1 ? src.layer.cornerRadius : h / 2;
    b.layer.cornerCurve = kCACornerCurveContinuous;
    b.clipsToBounds = YES;
    b.contentEdgeInsets = UIEdgeInsetsMake(0, 8, 0, 8);
    __weak UIView *wp = panel;
    [b addAction:[UIAction actionWithHandler:^(__unused UIAction *a) { UIView *p = wp; if (p) CLDSaveSticker(p); }] forControlEvents:UIControlEventTouchUpInside];
    [b addAction:[UIAction actionWithHandler:^(UIAction *a) { [UIView animateWithDuration:0.12 animations:^{ ((UIView *)a.sender).alpha = 0.6; }]; }] forControlEvents:UIControlEventTouchDown];
    [b addAction:[UIAction actionWithHandler:^(UIAction *a) { [UIView animateWithDuration:0.2 animations:^{ ((UIView *)a.sender).alpha = 1; }]; }]
        forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    objc_setAssociatedObject(panel, kStickerBtnKey, b, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    UIView *holder = src.superview;
    if ([holder isKindOfClass:UIStackView.class] && ((UIStackView *)holder).axis == UILayoutConstraintAxisHorizontal) {
        UIStackView *st = (UIStackView *)holder;
        if (st.distribution != UIStackViewDistributionFillEqually) st.distribution = UIStackViewDistributionFillEqually;
        [st addArrangedSubview:b];
        CLDLog(@"sticker panel: «Скачать» joined TikTok's row (stack of %lu) in %@", (unsigned long)row.count, CLDPanelName(panel));
        return YES;
    }
    [holder addSubview:b];
    objc_setAssociatedObject(panel, kStickerRowKey, row, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CLDLayStickerRow(panel);
    CLDLog(@"sticker panel: «Скачать» joined TikTok's row (%lu buttons, %@) in %@", (unsigned long)row.count, NSStringFromClass(holder.class), CLDPanelName(panel));
    return YES;
}

// 23.12 (owner, Saved 336681: «эту кнопку то убери, оставь три эти только»): the round button of CLDStickerPanelDownload.x is the
// one button of the sheet. It is asked for first, on every kind of sheet; this one comes only where no row took it, and goes
// if the round one joins later.
BOOL CLDStickerRoundButton(UIView *panel);   // CLDStickerPanelDownload.x
void CLDStickerWordButtonGone(UIView *panel) {
    UIView *b = objc_getAssociatedObject(panel, kStickerBtnKey);
    if (!b) return;
    [b removeFromSuperview];
    objc_setAssociatedObject(panel, kStickerBtnKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(panel, kStickerRowKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static void CLDAddStickerButton(UIView *panel) {
    if (!CLD_DOWNLOADS_ON || !panel.window || objc_getAssociatedObject(panel, kStickerBtnKey)) return;
    if (CLDStickerRoundButton(panel)) return;
    @try { if (CLDJoinStickerRow(panel)) return; } @catch (NSException *e) { CLDLog(@"sticker panel: row join failed %@", e.reason); }
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    UIButtonConfiguration *c = [UIButtonConfiguration filledButtonConfiguration];
    c.title = CLDL(@"Скачать");
    c.image = [UIImage systemImageNamed:@"arrow.down.circle.fill"];
    c.imagePadding = 6;
    c.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    c.baseBackgroundColor = [UIColor colorWithWhite:0.12 alpha:0.85];
    c.baseForegroundColor = UIColor.whiteColor;
    b.configuration = c;
    __weak UIView *wp = panel;
    [b addAction:[UIAction actionWithHandler:^(__unused UIAction *a) { UIView *p = wp; if (p) CLDSaveSticker(p); }]
        forControlEvents:UIControlEventTouchUpInside];
    b.translatesAutoresizingMaskIntoConstraints = NO;
    [panel addSubview:b];
    // Top centre: the panel's report flag sits top-left (the pill used to cover it), × top-right.
    [NSLayoutConstraint activateConstraints:@[
        [b.centerXAnchor constraintEqualToAnchor:panel.centerXAnchor],
        [b.topAnchor constraintEqualToAnchor:panel.topAnchor constant:6],   // 2.1.48 (owner): «подними чуток вверх»
    ]];
    objc_setAssociatedObject(panel, kStickerBtnKey, b, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CLDLog(@"sticker panel: «Скачать» added to %@", CLDPanelName(panel));
}

%hook _TtC17TikTokIMImplSwift34IMStickerDetailPanelViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    @try { CLDAddStickerButton(((UIViewController *)self).view); } @catch (__unused NSException *e) {}
}
- (void)viewDidLayoutSubviews {
    %orig;
    @try { CLDLayStickerRow(((UIViewController *)self).view); } @catch (__unused NSException *e) {}
}
%end

%hook AWEIMStickerPreviewPanelViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    @try { CLDAddStickerButton(((UIViewController *)self).view); } @catch (__unused NSException *e) {}
}
- (void)viewDidLayoutSubviews {
    %orig;
    @try { CLDLayStickerRow(((UIViewController *)self).view); } @catch (__unused NSException *e) {}
}
%end

// 2.1.30: TikTok 47.9 opens the stickers people made with AI in a panel of its own.
%hook AWEIMImagineStickerDetailPanelViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    @try { CLDAddStickerButton(((UIViewController *)self).view); } @catch (__unused NSException *e) {}
}
- (void)viewDidLayoutSubviews {
    %orig;
    @try { CLDLayStickerRow(((UIViewController *)self).view); } @catch (__unused NSException *e) {}
}
%end

%hook _TtC17TikTokCommentImpl30CommentStickerPreviewPanelView
- (void)didMoveToWindow {
    %orig;
    // 18.12: a moment later, once the panel has laid out its buttons (the row is found by their places)
    __weak UIView *ws = (UIView *)self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        @try { if (ws) CLDAddStickerButton(ws); } @catch (__unused NSException *e) {}
    });
}
- (void)layoutSubviews {
    %orig;
    @try { CLDLayStickerRow((UIView *)self); } @catch (__unused NSException *e) {}
}
%end

// 18.12 (owner, Saved 327581: «при сохранении своего фото, когда сфоткался в TikTok по этой кнопке, оно без водянки сохраняется»):
// the editor's «Сохранять публикации с водяными знаками» (ACCVideoSaveLocalPopViewController) runs TTKImageAlbumWaterMarkTask
// on the photos; when it saves to the phone rather than publishing, TikTok's own mark (the logo and @name) is left off.
// The AI-content label, if the photo carries one, stays as TikTok puts it.
%hook TTKImageAlbumWaterMarkTask
- (id)watermarkImageForImage:(id)image containsCommonWaterMark:(BOOL)mark containsAIGCWatermark:(BOOL)aigc isManualLabelAIGC:(BOOL)manual containsVisualPoet:(BOOL)poet containsAIPortrait:(BOOL)portrait {
    BOOL publishing = YES;
    @try { publishing = [(id)self respondsToSelector:@selector(isPublishFlow)] ? ((BOOL (*)(id, SEL))objc_msgSend)(self, @selector(isPublishFlow)) : YES; } @catch (__unused NSException *e) {}
    if (mark && !publishing) {
        static int told;
        if (told++ < 3) CLDLog(@"save photo: TikTok's watermark left off (saved to the phone, not published)");
        mark = NO;
    }
    return %orig(image, mark, aigc, manual, poet, portrait);
}
%end

// 2.1.1 version gate: a revoked version installs none of these hooks (explicit %ctor instead of Logos auto-init).
BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    %init;
}
