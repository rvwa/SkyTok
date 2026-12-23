// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// «Спонсор-блок» (22.12, owner: «функцию спонсор блок полностью переделай, удали текущий, и возьми его, и его настройки с
// маргита полностью»): the reference's SponsorBlock. The earlier one (the owner's three built-in clips, the captions, the
// phrases and the speech recogniser) is gone. Now, as there:
//   • the owner marks the part of a video where its author reads an advert (CLDSponsorMark, «Скачать» → «Отметить
//     рекламу», the owner's alone, as the reference; the server takes marks only from the owner);
//   • while a video plays its parts are asked for (GET /sb), drawn red on the bar and jumped over when the video reaches
//     them, with «Вернуть» for a moment;
//   • the same advert is put into many videos: a marked part's sound print goes to the server with the mark, and the
//     prints of the parts taken come back (GET /sb/prints). With «Искать рекламу по звуку» the playing video is fetched
//     once more in its smallest size, on Wi-Fi (or mobile data when that is on), and listened to (CLDHear.m) — an advert
//     heard there is skipped even if nobody marked it in this video.
// The settings are the reference's five: sponsor.skip (sb_on, on unless off), sponsor.autoSkip (sb_skip), sponsor.sound
// (sb_sound, off by default on a weak phone), sponsor.mobile (sb_mobile, off) and sponsor.marks (sb_marks).
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <Network/Network.h>
#import "CLDSettings.h"
#import "CLDTheme.h"
#import "CLDLogger.h"
#import "CLDLoc.h"
#import "CLDPanel.h"
#import "CLDRegistry.h"
#import "Features/Video/CLDSponsorEditor.h"
#import "Features/Video/CLDHear.h"

static BOOL CLDFlag(NSString *k, BOOL otherwise) { id v = [CLDSettings.shared objectForKey:k]; return v ? [v boolValue] : otherwise; }
static BOOL CLDSponsorOn(void) { return CLDFlag(@"sponsor.skip", YES); }
static BOOL CLDSkipOn(void) { return CLDFlag(@"sponsor.autoSkip", YES); }
static BOOL CLDMarksOn(void) { return CLDFlag(@"sponsor.marks", YES); }
// listening is the heaviest thing it does: off by default on a weak phone (the reference: DevicePerformance.limited)
BOOL CLDSponsorWeakPhone(void) { return NSProcessInfo.processInfo.physicalMemory < 3.5 * 1024 * 1024 * 1024ULL; }
static BOOL CLDSoundOn(void) { return CLDFlag(@"sponsor.sound", !CLDSponsorWeakPhone()); }
static BOOL CLDMobileOn(void) { return CLDFlag(@"sponsor.mobile", NO); }
static BOOL CLDCrowdOn(void) { return CLDSponsorOn(); }
static NSMutableDictionary<NSString *, NSArray *> *gCrowd;   // video id → [[start s, stop s, @"sb", part id]]
static NSMutableSet<NSString *> *gCrowdAsked;
static NSArray *CLDPartsOf(NSString *aid);
static void CLDCrowdChanged(void);
static void CLDCrowdTake(NSString *aid, id j) {
    NSArray *parts = [j isKindOfClass:NSDictionary.class] && [j[@"segments"] isKindOfClass:NSDictionary.class] ? j[@"segments"][aid] : nil;
    NSMutableArray *out = [NSMutableArray array];
    for (id x in [parts isKindOfClass:NSArray.class] ? parts : @[]) {
        if (![x isKindOfClass:NSArray.class] || [x count] < 2) continue;
        double a = [x[0] doubleValue] / 1000.0, b = [x[1] doubleValue] / 1000.0;
        if (b - a >= 1) [out addObject:@[@(a), @(b), @"sb", [x count] > 2 ? x[2] : @0]];
    }
    gCrowd[aid] = out;
    if (out.count) CLDLog(@"sponsor: %lu part(s) marked by people in %@", (unsigned long)out.count, aid);
    CLDCrowdChanged();
}
static void CLDCrowdFetch(NSString *aid, BOOL again) {
    if (!aid.length || !CLDCrowdOn()) return;
    if (!gCrowd) { gCrowd = [NSMutableDictionary dictionary]; gCrowdAsked = [NSMutableSet set]; }
    if (!again && [gCrowdAsked containsObject:aid]) return;
    [gCrowdAsked addObject:aid];
    if (gCrowdAsked.count > 300) [gCrowdAsked removeAllObjects];
    NSURL *u = [NSURL URLWithString:[@"https://skytok.site/sb?ids=" stringByAppendingString:aid]];
    [[NSURLSession.sharedSession dataTaskWithURL:u completionHandler:^(NSData *d, NSURLResponse *r, __unused NSError *e) {
        NSInteger code = [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 0;
        id j = code == 200 && d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{ if (j) CLDCrowdTake(aid, j); });
    }] resume];
}

// The built-in sponsors: id → the ways captions write it.
static NSString *gAweme;                 // id of the video on screen
static double gDuration = 0;
static NSMutableSet<NSNumber *> *gLetPlay;   // block starts the user chose to watch («Вернуться»)
static __weak UIViewController *gFeedVC;
static CFTimeInterval gSkipAt = 0;

static void CLDListen(NSString *aid, id aweme);
static void CLDSponsorPrepare(id aweme) {
    if (!CLDSponsorOn() || !aweme) return;
    NSString *aid = nil;
    @try { id v = [aweme valueForKey:@"awemeId"]; aid = [v isKindOfClass:NSString.class] ? v : [v description]; } @catch (__unused NSException *e) {}
    if (!aid.length) return;
    if (![gAweme isEqualToString:aid]) gLetPlay = [NSMutableSet set];
    gAweme = aid;
    @try { gDuration = [[[aweme valueForKey:@"video"] valueForKey:@"duration"] doubleValue] / 1000.0; } @catch (__unused NSException *e) { gDuration = 0; }
    CLDCrowdFetch(aid, NO);
    CLDListen(aid, aweme);
}

#pragma mark - the pill

@interface CLDSkipPill : UIView
@property (nonatomic) double backTo;
@end
static CLDSkipPill *gPill;

static void CLDSeek(double t);

@implementation CLDSkipPill
- (void)back {
    if (!gLetPlay) gLetPlay = [NSMutableSet set];
    [gLetPlay addObject:@(self.backTo)];
    CLDSeek(self.backTo);
    [self hideNow];
}
- (void)hideNow {
    [UIView animateWithDuration:0.25 animations:^{ self.alpha = 0; } completion:^(__unused BOOL f) { [self removeFromSuperview]; if (gPill == self) gPill = nil; }];
}
@end

static void CLDShowPill(UIView *anchor, double backTo, NSString *sid) {
    UIWindow *w = anchor.window;
    if (!w) return;
    [gPill removeFromSuperview];
    CLDSkipPill *p = [CLDSkipPill new];
    p.backTo = backTo;
    p.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.82];
    p.layer.cornerRadius = 18;
    p.layer.cornerCurve = kCACornerCurveContinuous;
    UILabel *l = [UILabel new];
    l.text = CLDL(@"Реклама пропущена");
    l.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    l.textColor = UIColor.whiteColor;
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:CLDL(@"Вернуть") forState:UIControlStateNormal];   // 21.12 («Небо 02»: «Реклама пропущена · Вернуть»)
    b.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightBold];
    [b setTitleColor:CLDTheme.shared.accentBright forState:UIControlStateNormal];
    [b addTarget:p action:@selector(back) forControlEvents:UIControlEventTouchUpInside];
    [l sizeToFit]; [b sizeToFit];
    CGFloat W = l.bounds.size.width + b.bounds.size.width + 40, H = 36;
    p.frame = CGRectMake((w.bounds.size.width - W) / 2, w.bounds.size.height - w.safeAreaInsets.bottom - 120, W, H);
    l.frame = CGRectMake(14, 0, l.bounds.size.width, H);
    b.frame = CGRectMake(CGRectGetMaxX(l.frame) + 10, 0, b.bounds.size.width, H);
    [p addSubview:l]; [p addSubview:b];
    p.alpha = 0;
    p.transform = CGAffineTransformMakeTranslation(0, 12);
    [w addSubview:p];
    gPill = p;
    [UIView animateWithDuration:0.3 delay:0 usingSpringWithDamping:0.85 initialSpringVelocity:0 options:0 animations:^{ p.alpha = 1; p.transform = CGAffineTransformIdentity; } completion:nil];
    __weak CLDSkipPill *wp = p;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [wp hideNow]; });
}

#pragma mark - seeking

id CLDPlayingEngine(void);
static void CLDSeek(double t) {
    UIViewController *vc = gFeedVC;
    SEL sel = @selector(seekToTime:completion:);
    if (![vc respondsToSelector:sel] || !vc.view.window) {
        // 2.1.6: no feed on screen (a profile's video, search): the playing engine itself.
        id e = CLDPlayingEngine();
        SEL es = NSSelectorFromString(@"setCurrentPlaybackTime:complete:");
        if ([e respondsToSelector:es]) { @try { ((void (*)(id, SEL, double, id))objc_msgSend)(e, es, t, nil); } @catch (__unused NSException *x) {} return; }
        CLDLog(@"sponsor: no feed controller to seek");
        return;
    }
    Method m = class_getInstanceMethod(object_getClass(vc), sel);
    char ty[8] = {0};
    if (m) method_getArgumentType(m, 2, ty, sizeof ty);
    @try {
        if (ty[0] == 'f') ((void (*)(id, SEL, float, id))objc_msgSend)(vc, sel, (float)t, nil);
        else if (ty[0] == 'd') ((void (*)(id, SEL, double, id))objc_msgSend)(vc, sel, t, nil);
        else CLDLog(@"sponsor: seekToTime takes '%s' — skipped", ty);
    } @catch (__unused NSException *e) {}
}

static double gNowT;   // where the video on screen is (s)
static __weak UISlider *gBar;
static void CLDCrowdPaint(UISlider *s);
static void CLDSponsorTick(UISlider *s) {
    if (gDuration <= 0 || !s.window) return;
    float span = s.maximumValue - s.minimumValue;
    if (span <= 0) return;
    double t = (s.value - s.minimumValue) / span * gDuration;
    gNowT = t;
    gBar = s;
    NSArray *crowd = CLDCrowdOn() && gAweme ? CLDPartsOf(gAweme) : nil;
    CLDCrowdPaint(s);
    NSArray *all = crowd ?: @[];
    if (!all.count || s.isTracking || !CLDSponsorOn() || !CLDSkipOn()) return;
    if (CACurrentMediaTime() - gSkipAt < 1.5) return;   // the seek is still landing
    for (NSArray *b in all) {
        double st = [b[0] doubleValue], en = [b[1] doubleValue];
        if (t >= st - 0.25 && t < en - 0.6 && ![gLetPlay containsObject:@(st)]) {
            gSkipAt = CACurrentMediaTime();
            CLDSeek(MIN(en + 0.1, gDuration - 0.2));
            CLDShowPill(s, st, b[2]);
            static int n; if (n++ < 6) CLDLog(@"sponsor: skipped %.1f–%.1f s (%@)", st, en, b[2]);
            return;
        }
    }
}

#pragma mark - by sound (the reference's prints)

// On Wi-Fi, or on mobile data when that is switched on: an expensive path (cellular, a hotspot) is metered.
static nw_path_monitor_t gNet;
static volatile BOOL gMetered = YES;
static void CLDNetWatch(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        gNet = nw_path_monitor_create();
        nw_path_monitor_set_queue(gNet, dispatch_get_global_queue(QOS_CLASS_UTILITY, 0));
        nw_path_monitor_set_update_handler(gNet, ^(nw_path_t path) {
            gMetered = nw_path_get_status(path) != nw_path_status_satisfied || nw_path_is_expensive(path) || nw_path_is_constrained(path);
        });
        nw_path_monitor_start(gNet);
    });
}

static dispatch_queue_t CLDListener(void) {   // gives way to the screen: listening must never make scrolling stutter
    static dispatch_queue_t q;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ q = dispatch_queue_create("skytok.sponsor.hear", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_BACKGROUND, 0)); });
    return q;
}
static CLDHearIndex *gHeardIndex;
static long long gPrintsUntil;
static CFTimeInterval gPrintsAsked;
static BOOL gPrintsLoaded;
static NSMutableSet<NSString *> *gListened;
static NSMutableDictionary<NSString *, NSArray *> *gHeard;   // video id → [[start s, stop s, -print id]]

static NSString *CLDPrintsFile(void) {
    NSString *dir = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject ?: NSTemporaryDirectory();
    return [dir stringByAppendingPathComponent:@"skytok-sb-prints.json"];
}
// The prints of adverts the server has: kept on the phone, the new ones asked for once in half an hour.
static void CLDPrints(void) {
    CFTimeInterval now = CACurrentMediaTime();
    if (gPrintsLoaded && now - gPrintsAsked < 30 * 60) return;
    gPrintsAsked = now;
    dispatch_async(CLDListener(), ^{
        @try {
            NSData *had = [NSData dataWithContentsOfFile:CLDPrintsFile()];
            NSMutableDictionary *all = [(had ? [NSJSONSerialization JSONObjectWithData:had options:0 error:nil] : nil) mutableCopy];
            if (![all isKindOfClass:NSMutableDictionary.class]) all = [NSMutableDictionary dictionary];
            gPrintsUntil = [all[@"until"] longLongValue];
            NSURL *u = [NSURL URLWithString:[NSString stringWithFormat:@"https://skytok.site/sb/prints?since=%lld", gPrintsUntil]];
            NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:u cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:20];
            dispatch_semaphore_t done = dispatch_semaphore_create(0);
            __block NSData *said = nil;
            [[NSURLSession.sharedSession dataTaskWithRequest:r completionHandler:^(NSData *d, NSURLResponse *resp, __unused NSError *e) {
                if ([resp isKindOfClass:NSHTTPURLResponse.class] && ((NSHTTPURLResponse *)resp).statusCode == 200) said = d;
                dispatch_semaphore_signal(done);
            }] resume];
            dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 25 * NSEC_PER_SEC));
            id fresh = said ? [NSJSONSerialization JSONObjectWithData:said options:0 error:nil] : nil;
            if ([fresh isKindOfClass:NSDictionary.class] && [fresh[@"prints"] isKindOfClass:NSArray.class]) {
                NSMutableArray *list = [all[@"prints"] isKindOfClass:NSArray.class] ? [all[@"prints"] mutableCopy] : [NSMutableArray array];
                [list addObjectsFromArray:fresh[@"prints"]];
                all[@"prints"] = list;
                all[@"until"] = @(MAX(gPrintsUntil, [fresh[@"until"] longLongValue]));
                NSData *out = [NSJSONSerialization dataWithJSONObject:all options:0 error:nil];
                [out writeToFile:CLDPrintsFile() atomically:YES];
            }
            CLDHearIndex *index = [CLDHearIndex new];
            NSMutableSet *seen = [NSMutableSet set];
            for (id one in [all[@"prints"] isKindOfClass:NSArray.class] ? all[@"prints"] : @[]) {
                if (![one isKindOfClass:NSDictionary.class] || ![one[@"hashes"] isKindOfClass:NSArray.class]) continue;
                if (![one[@"id"] respondsToSelector:@selector(longLongValue)] || [seen containsObject:one[@"id"]]) continue;
                [seen addObject:one[@"id"]];
                [index addID:[one[@"id"] longLongValue] length:[one[@"length"] longLongValue] hashes:one[@"hashes"]];
            }
            gHeardIndex = index;
            gPrintsLoaded = YES;
        } @catch (NSException *e) { CLDLog(@"sponsor prints: %@", e.reason); }
    });
}

// The video's smallest file: the lowest bitrate TikTok offers, else the stream the editor plays.
static NSURL *CLDSmallestURL(id aweme) {
    NSURL *best = nil;
    double rate = DBL_MAX;
    @try {
        NSArray *models = [[aweme valueForKey:@"video"] valueForKey:@"bitrateModels"];
        for (id m in [models isKindOfClass:NSArray.class] ? models : @[]) {
            NSArray *list = [[m valueForKey:@"playAddr"] valueForKey:@"URLList"];
            NSString *u = [list isKindOfClass:NSArray.class] ? list.firstObject : nil;
            double r = [[m valueForKey:@"bitrate"] doubleValue];
            if ([u isKindOfClass:NSString.class] && [u hasPrefix:@"http"] && r > 0 && r < rate) { rate = r; best = [NSURL URLWithString:u]; }
        }
    } @catch (__unused NSException *e) {}
    return best ?: CLDSponsorStreamOf(aweme);
}
static BOOL CLDFetch(NSURL *u, NSString *into) {
    if (!u) return NO;
    if ([[NSFileManager.defaultManager attributesOfItemAtPath:into error:nil] fileSize] > 0) return YES;
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    __block BOOL ok = NO;
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:u cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:40];
    [[NSURLSession.sharedSession downloadTaskWithRequest:r completionHandler:^(NSURL *loc, NSURLResponse *resp, __unused NSError *e) {
        NSInteger code = [resp isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        if (loc && (code == 200 || code == 206)) {
            [NSFileManager.defaultManager removeItemAtPath:into error:nil];
            ok = [NSFileManager.defaultManager moveItemAtURL:loc toURL:[NSURL fileURLWithPath:into] error:nil];
        }
        dispatch_semaphore_signal(done);
    }] resume];
    dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 60 * NSEC_PER_SEC));
    return ok;
}

// The video playing is listened to for the adverts whose prints are known.
static void CLDListen(NSString *aid, id aweme) {
    if (!CLDSoundOn() || !aid.length) return;
    CLDNetWatch();
    CLDPrints();
    if (!gHeardIndex || gHeardIndex.empty || (gMetered && !CLDMobileOn())) return;
    if (!gListened) { gListened = [NSMutableSet set]; gHeard = [NSMutableDictionary dictionary]; }
    if ([gListened containsObject:aid]) return;
    [gListened addObject:aid];
    if (gListened.count > 400) [gListened removeAllObjects];
    double length = gDuration;
    if (length > 0 && (length < 8 || length > 600)) return;
    NSURL *src = CLDSmallestURL(aweme);
    CLDHearIndex *index = gHeardIndex;
    dispatch_async(CLDListener(), ^{
        NSString *file = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"skytok-sb-hear-%@.mp4", aid]];
        @try {
            __block BOOL still = NO;
            dispatch_sync(dispatch_get_main_queue(), ^{ still = [gAweme isEqualToString:aid]; });
            if (!still) { dispatch_async(dispatch_get_main_queue(), ^{ [gListened removeObject:aid]; }); return; }   // scrolled past
            if (!CLDFetch(src, file)) return;
            NSData *sound = CLDHearSound(file, 10 * 60 * 1000LL);
            NSArray *found = sound.length ? [index findIn:sound] : @[];
            if (!found.count) return;
            NSMutableArray *parts = [NSMutableArray array];
            for (NSArray<NSNumber *> *one in found) [parts addObject:@[@(one[0].doubleValue / 1000.0), @(one[1].doubleValue / 1000.0), @"sb", one[2]]];
            dispatch_async(dispatch_get_main_queue(), ^{
                gHeard[aid] = parts;
                CLDLog(@"sponsor: heard %lu advert(s) in %@", (unsigned long)parts.count, aid);
                CLDCrowdChanged();
            });
        } @catch (NSException *e) { CLDLog(@"sponsor listen: %@", e.reason); }
        @finally { [NSFileManager.defaultManager removeItemAtPath:file error:nil]; }
    });
}

// The parts of a video: the ones people marked and the ones heard, a heard one only where no marked one is (2.5 s apart).
static NSArray *CLDPartsOf(NSString *aid) {
    if (!aid.length) return nil;
    NSArray *crowd = gCrowd[aid], *heard = gHeard[aid];
    if (!heard.count) return crowd;
    NSMutableArray *all = [NSMutableArray arrayWithArray:crowd ?: @[]];
    for (NSArray *h in heard) {
        BOOL same = NO;
        for (NSArray *c in crowd)
            if (fabs([c[0] doubleValue] - [h[0] doubleValue]) < 2.5 && fabs([c[1] doubleValue] - [h[1] doubleValue]) < 2.5) same = YES;
        if (!same) [all addObject:h];
    }
    return all;
}

%hook AWENewFeedTableViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    gFeedVC = (UIViewController *)self;
}
- (void)viewWillLayoutSubviews {
    %orig;
    if (!gFeedVC) gFeedVC = (UIViewController *)self;
}
%end

void CLDVStatsNote(id aweme);
%hook AWEPlayInteractionAuthorElement
- (void)containerWillDisplay {
    %orig;
    id model = nil;
    @try { model = [[(id)self valueForKey:@"viewModel"] valueForKey:@"model"]; } @catch (__unused NSException *e) {}
    @try { if (CLDSponsorOn()) CLDSponsorPrepare(model); } @catch (__unused NSException *e) {}
    CLDVStatsNote(model);   // 18.12: the post's public totals for the shared «Динамика» chart (CLDVideoStats.m)
}
%end

// The parts people marked, red on the bar (the reference draws them the same way)
static const void *kRedKey = &kRedKey;
static void CLDCrowdPaint(UISlider *s) {
    CAShapeLayer *red = objc_getAssociatedObject(s, kRedKey);
    NSArray *crowd = CLDCrowdOn() && gAweme ? CLDPartsOf(gAweme) : nil;
    if (!CLDSponsorOn() || !CLDMarksOn()) crowd = nil;   // the marks only show; the main switch off clears them
    NSString *key = [NSString stringWithFormat:@"%@|%lu|%.0f|%.0f", gAweme ?: @"", (unsigned long)crowd.count, s.bounds.size.width, gDuration];
    if ([red.name isEqualToString:key]) return;
    if (!red) {
        red = [CAShapeLayer layer];
        red.fillColor = [UIColor colorWithRed:1 green:0.23 blue:0.19 alpha:0.9].CGColor;
        red.zPosition = 5;
        objc_setAssociatedObject(s, kRedKey, red, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (red.superlayer != s.layer) [s.layer addSublayer:red];
    red.name = key;
    CGRect tr = [s trackRectForBounds:s.bounds];
    UIBezierPath *p = [UIBezierPath bezierPath];
    if (gDuration > 0) for (NSArray *b in crowd) {
        CGFloat x0 = CGRectGetMinX(tr) + tr.size.width * MAX(0, MIN(1, [b[0] doubleValue] / gDuration));
        CGFloat x1 = CGRectGetMinX(tr) + tr.size.width * MAX(0, MIN(1, [b[1] doubleValue] / gDuration));
        CGFloat h = MAX(2, tr.size.height);
        [p appendPath:[UIBezierPath bezierPathWithRoundedRect:CGRectMake(x0, CGRectGetMidY(tr) - h / 2, MAX(2, x1 - x0), h) cornerRadius:h / 2]];
    }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    red.frame = s.bounds;
    red.path = p.CGPath;
    [CATransaction commit];
}
static void CLDCrowdChanged(void) { UISlider *s = gBar; if (s) CLDCrowdPaint(s); }

// «Отметить рекламу» (from «Скачать» of a video): from which second to which the author reads an advert. A proved account
// marks; three marks of about the same part (or one of the owner) make it skipped for everyone.
NSString *CLDVerifyToken(NSString *uid);
void CLDVerifyPresent(UIViewController *from, void (^done)(BOOL verified));
static void CLDCrowdSend(UIViewController *host, NSString *aid, double a, double b, double len, BOOL wrong, void (^done)(NSString *msg));
static void CLDCrowdPost(NSURLRequest *r, NSString *aid, BOOL wrong, void (^done)(NSString *msg));
static NSURL *gMarkSource;   // the smallest file of the video being marked (its print is made from it)
void CLDSponsorMark(id aweme, UIViewController *host) {
    NSString *aid = nil;
    @try { id v = [aweme valueForKey:@"awemeId"]; aid = [v isKindOfClass:NSString.class] ? v : [v description]; } @catch (__unused NSException *e) {}
    double len = 0;
    @try { len = [[[aweme valueForKey:@"video"] valueForKey:@"duration"] doubleValue] / 1000.0; } @catch (__unused NSException *e) {}
    if (!aid.length || len < 3 || !host) return;
    NSString *uid = [CLDRegistry.shared currentUID];
    if (!CLDVerifyToken(uid)) { CLDVerifyPresent(host, ^(BOOL ok) { if (ok) CLDSponsorMark(aweme, host); }); return; }
    double now = [aid isEqualToString:gAweme ?: @""] ? gNowT : 0;
    // 21.12 («Небо 02»: «Отметить рекламу» → «Где реклама»): a strip of the video's frames with two red handles and the
    // chosen part to listen to, in place of typing m:ss. Nothing is sent without «Отправить»; the rights stay the server's
    // (a proved account; three marks or one of the owner make it everyone's).
    NSArray *have = CLDPartsOf(aid);
    NSArray *near = nil;
    for (NSArray *x in have) if (!near || fabs([x[0] doubleValue] - now) < fabs([near[0] doubleValue] - now)) near = x;
    double a0 = near ? [near[0] doubleValue] : now, b0 = near ? [near[1] doubleValue] : MIN(len, now + 15);
    gMarkSource = CLDSmallestURL(aweme);
    CLDSponsorEditor *ed = [[CLDSponsorEditor alloc] initWithStream:CLDSponsorStreamOf(aweme) length:len start:a0 stop:b0];
    CLDPanel *p = [[CLDPanel withTitle:CLDL(@"Где реклама")] text:CLDL(@"Отметь, где автор рекламирует. Когда так отметят трое, рекламу будут пропускать все.")];
    [p view:ed height:200];
    __weak CLDPanel *wp = p;
    __weak CLDSponsorEditor *wed = ed;
    __block BOOL sending = NO;
    ed.changed = ^(__unused CLDSponsorEditor *e) { [wp setError:nil]; };
    [p primary:CLDL(@"Отправить") keepOpen:YES tap:^{
        CLDSponsorEditor *e = wed;
        if (!e || sending) return;
        double a = e.start, b = e.stop;
        if (b - a > len / 2) { [wp setError:CLDL(@"Реклама не может быть дольше половины видео.")]; return; }
        sending = YES;
        [e stopListening];
        [wp close];
        CLDCrowdSend(host, aid, a, b, len, NO, nil);
    }];
    if (near) [p quiet:CLDL(@"Это не реклама") tap:^{
        if (sending) return;
        sending = YES;
        [wed stopListening];
        CLDCrowdSend(host, aid, [near[0] doubleValue], [near[1] doubleValue], len, YES, nil);
    }];
    [p quiet:CLDL(@"Отмена") tap:^{ [wed stopListening]; }];
    [p show];
}
static void CLDCrowdSend(UIViewController *host, NSString *aid, double a, double b, double len, BOOL wrong, void (^done)(NSString *msg)) {
    NSString *uid = [CLDRegistry.shared currentUID] ?: @"";
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"https://skytok.site/sb/report"]];
    r.HTTPMethod = @"POST";
    [r setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    NSString *tok = CLDVerifyToken(uid);
    if (tok) [r setValue:tok forHTTPHeaderField:@"x-skytok-verify"];
    NSMutableDictionary *body = [@{ @"uid": uid, @"aid": aid, @"start": @((long long)llround(a * 1000)), @"stop": @((long long)llround(b * 1000)),
                                    @"length": @((long long)llround(len * 1000)) } mutableCopy];
    if (wrong) body[@"wrong"] = @YES;
    // the marked part's sound print goes with it (the reference: Hear.print of the smallest file, at most 12000 numbers),
    // listened to away from the screen; a mark is sent without it when the file cannot be had
    NSURL *src = wrong ? nil : gMarkSource;
    dispatch_async(CLDListener(), ^{
        if (src) {
            NSString *file = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"skytok-sb-send-%@.mp4", aid]];
            @try {
                if (CLDFetch(src, file)) {
                    NSData *sound = CLDHearSound(file, (long long)(MIN(len, b + 1) * 1000) + 1000);
                    NSArray *print = sound.length ? CLDHearPrint(sound, llround(a * 1000), llround(b * 1000)) : @[];
                    if (print.count) body[@"print"] = print.count > 12000 ? [print subarrayWithRange:NSMakeRange(0, 12000)] : print;
                }
            } @catch (NSException *e) { CLDLog(@"sponsor print: %@", e.reason); }
            @finally { [NSFileManager.defaultManager removeItemAtPath:file error:nil]; }
        }
        r.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:nil];
        CLDCrowdPost(r, aid, wrong, done);
    });
}
static void CLDCrowdPost(NSURLRequest *r, NSString *aid, BOOL wrong, void (^done)(NSString *msg)) {
    [[NSURLSession.sharedSession dataTaskWithRequest:r completionHandler:^(NSData *d, NSURLResponse *resp, __unused NSError *e) {
        NSInteger code = [resp isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        id j = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            NSString *msg;
            if (code == 200) {
                BOOL taken = [j isKindOfClass:NSDictionary.class] && [j[@"taken"] boolValue];
                if ([j isKindOfClass:NSDictionary.class]) CLDCrowdTake(aid, @{ @"segments": @{ aid: j[@"segments"] ?: @[] } });
                msg = wrong ? CLDL(@"Спасибо: отметили, что это не реклама.") : taken ? CLDL(@"Готово: эту рекламу теперь пропускают все.") : CLDL(@"Спасибо! Когда так отметят ещё люди, рекламу будут пропускать все.");
            } else msg = code == 403 ? CLDL(@"Сначала подтверди аккаунт.") : code == 429 ? CLDL(@"Слишком много отметок, попробуй позже.")
                          : code == 404 ? CLDL(@"Сервер ещё не принимает отметки, попробуй позже.") : CLDL(@"Не отправилось, попробуй ещё раз.");
            [[[[CLDPanel withTitle:CLDL(@"Отметить рекламу")] text:msg] quiet:CLDL(@"Понятно") tap:nil] show];
            if (done) done(msg);
        });
    }] resume];
}

%hook AWEFeedPlayerBottomProgressBar
- (void)setValue:(float)value {
    %orig;
    CLDSponsorTick((UISlider *)self);
}
- (void)setValue:(float)value animated:(BOOL)animated {
    %orig;
    CLDSponsorTick((UISlider *)self);
}
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    // the reference: the whole of it on unless switched off; listening off by default on a weak phone
    [CLDSettings.shared registerDefaults:@{ @"sponsor.skip": @YES, @"sponsor.sound": @(!CLDSponsorWeakPhone()) }];
    %init;
}
