// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// «Статистика видео» (video.stats, 2.1.18, owner: «добавь функцию «статистика» рядом с «поделиться»», the behaviour after
// MargyT's VideoStats, written for SkyTok). A round button beside the feed's share button opens everything the post
// itself says about it — no request of ours: views, likes (and their share of the views), comments, shares, saves,
// reposts, engagement, when it was posted, its link — with «Скопировать», which puts it all on the clipboard as text.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDSettings.h"
#import "CLDSafeKV.h"
#import "CLDTheme.h"
#import "CLDLoc.h"
#import "CLDSheet.h"
#import "CLDDownloader.h"
#import "CLDDownloadHUD.h"

static BOOL CLDStatsOn(void) { return [CLDSettings.shared boolForKey:@"video.stats"]; }
static const void *kStatsBtnKey = &kStatsBtnKey;

static long long CLDNum(id o, NSString *k) {
    id v = CLDSafeKV(o, k);
    return [v respondsToSelector:@selector(longLongValue)] ? [v longLongValue] : 0;
}
static NSString *CLDWhole(long long n) {
    NSNumberFormatter *f = [NSNumberFormatter new];
    f.numberStyle = NSNumberFormatterDecimalStyle;
    f.groupingSeparator = @" ";
    return [f stringFromNumber:@(n)] ?: [NSString stringWithFormat:@"%lld", n];
}
static NSString *CLDShare(long long part, long long whole) {
    if (whole <= 0) return @"—";
    double p = 100.0 * (double)part / (double)whole;
    return [[NSString stringWithFormat:p < 10 ? @"%.2f %%" : @"%.1f %%", p] stringByReplacingOccurrencesOfString:@"." withString:@","];
}

static NSString *CLDStatsText(AWEAwemeModel *aweme, NSString **titleOut) {
    id st = CLDSafeKV(aweme, @"statistics");
    long long views = CLDNum(st, @"playCount"), likes = CLDNum(st, @"diggCount"), comments = CLDNum(st, @"commentCount");
    long long shares = CLDNum(st, @"shareCount"), saves = CLDNum(st, @"collectCount") ?: CLDNum(st, @"favoriteCount");
    long long reposts = CLDNum(st, @"repostCount") ?: CLDNum(st, @"upvoteCount");
    id author = CLDSafeKV(aweme, @"author");
    NSString *handle = [CLDSafeKV(author, @"uniqueID") description] ?: @"";
    NSString *aid = [CLDSafeKV(aweme, @"awemeId") description] ?: [CLDSafeKV(aweme, @"awemeID") description] ?: @"";
    NSMutableArray *lines = [NSMutableArray array];
    [lines addObject:[NSString stringWithFormat:@"%@: %@", CLDL(@"Просмотры"), CLDWhole(views)]];
    [lines addObject:[NSString stringWithFormat:@"%@: %@ (%@)", CLDL(@"Лайки"), CLDWhole(likes), CLDShare(likes, views)]];
    [lines addObject:[NSString stringWithFormat:@"%@: %@", CLDL(@"Комментарии"), CLDWhole(comments)]];
    [lines addObject:[NSString stringWithFormat:@"%@: %@", CLDL(@"Поделились"), CLDWhole(shares)]];
    [lines addObject:[NSString stringWithFormat:@"%@: %@", CLDL(@"Сохранили"), CLDWhole(saves)]];
    if (reposts > 0) [lines addObject:[NSString stringWithFormat:@"%@: %@", CLDL(@"Репосты"), CLDWhole(reposts)]];
    [lines addObject:[NSString stringWithFormat:@"%@: %@", CLDL(@"Вовлечённость"), CLDShare(likes + comments + shares + saves, views)]];
    double created = (double)CLDNum(aweme, @"createTime");
    if (created > 1e9) {
        NSDateFormatter *f = [NSDateFormatter new];
        f.dateStyle = NSDateFormatterLongStyle;
        f.timeStyle = NSDateFormatterShortStyle;
        [lines addObject:[NSString stringWithFormat:@"%@: %@", CLDL(@"Опубликовано"), [f stringFromDate:[NSDate dateWithTimeIntervalSince1970:created]]]];
    }
    if (aid.length) [lines addObject:[NSString stringWithFormat:@"https://www.tiktok.com/@%@/video/%@", handle.length ? handle : @"_", aid]];
    if (titleOut) *titleOut = handle.length ? [NSString stringWithFormat:@"%@ @%@", CLDL(@"Статистика видео"), handle] : CLDL(@"Статистика видео");
    return [lines componentsJoinedByString:@"\n"];
}

static UIViewController *CLDStatsHost(UIView *v) {
    for (UIResponder *r = v; r; r = r.nextResponder) if ([r isKindOfClass:UIViewController.class]) return (UIViewController *)r;
    return nil;
}

@interface CLDStatsButton : UIButton
@end
@implementation CLDStatsButton
+ (void)tapped:(UIButton *)b {
    AWEAwemeModel *aweme = [CLDDownloader findAwemeFromView:b];
    UIViewController *vc = CLDStatsHost(b);
    if (!aweme || !vc) return;
    NSString *title = nil, *text = CLDStatsText(aweme, &title);
    [[UISelectionFeedbackGenerator new] selectionChanged];
    [CLDSheet showActionsFrom:vc title:title subtitle:text actions:@[CLDL(@"Скопировать"), CLDL(@"Закрыть")]
                      symbols:@[@"doc.on.doc", @"xmark"] destructive:-1 onPick:^(NSInteger i) {
        if (i != 0) return;
        UIPasteboard.generalPasteboard.string = [NSString stringWithFormat:@"%@\n%@", title, text];
        [[CLDDownloadHUD showInKeyWindow] finishWithTitle:CLDL(@"Скопировано") subtitle:nil];
    }];
}
@end

// The button: round, the size of TikTok's own side buttons' icons, just left of the share button.
static void CLDPlaceStats(UIView *share) {
    UIView *host = share.superview;
    if (!host) return;
    UIButton *b = objc_getAssociatedObject(share, kStatsBtnKey);
    if (!CLDStatsOn() || share.hidden || share.alpha < 0.05) { b.hidden = YES; return; }
    if (!b) {
        b = [CLDStatsButton buttonWithType:UIButtonTypeCustom];
        [b setImage:[UIImage systemImageNamed:@"chart.bar.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
        b.tintColor = UIColor.whiteColor;
        b.backgroundColor = [UIColor colorWithWhite:0 alpha:0.32];
        b.layer.cornerRadius = 17;
        b.accessibilityLabel = CLDL(@"Статистика видео");
        [b addTarget:CLDStatsButton.class action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
        objc_setAssociatedObject(share, kStatsBtnKey, b, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (b.superview != host) [host addSubview:b];
    b.hidden = NO;
    CGRect f = share.frame;
    b.frame = CGRectMake(CGRectGetMinX(f) - 34 - 8, CGRectGetMidY(f) - 17 - 10, 34, 34);
    [host bringSubviewToFront:b];
}

%hook AWEFeedVideoButton
- (void)layoutSubviews {
    %orig;
    @try {
        UIView *me = (UIView *)self;
        // only the share button of the feed's side column: by its label or identifier, or a «Share» view around it
        NSString *say = [[NSString stringWithFormat:@"%@ %@", me.accessibilityLabel ?: @"", me.accessibilityIdentifier ?: @""] lowercaseString];
        BOOL share = [say containsString:@"share"] || [say containsString:@"подел"] || [say containsString:@"поділ"];
        UIView *v = me.superview;
        for (int i = 0; !share && v && i < 3; i++, v = v.superview) share = [NSStringFromClass(v.class) containsString:@"Share"];
        if (share && me.window && me.bounds.size.width >= 30 && me.bounds.size.width <= 90) CLDPlaceStats(me);
    } @catch (__unused NSException *e) {}
}
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    if (objc_getClass("AWEFeedVideoButton")) %init;
}
