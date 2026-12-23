// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// «Музыка в профиле» (2.1.74; owner: «добавь в мод полноценный плеер: название, аватарка, скорость, свой mp3 до 2 минут, все
// пользователи мода видят и могут послушать; в зависимости от бита аватарка будет пульсировать»; photos 3 and 4 — the
// small player and the whole-screen one). A profile's playlist lives on the server (GET /music/<uid>.json, contract
// 06.12); a capsule on the profile opens the small player, which opens the big one. The tracks play from a file kept on
// the phone (AVAudioPlayer: its speed and its loudness meter), and while one plays the profile's picture beats with it.
#import "CLDPicture.h"
#import <UIKit/UIKit.h>
#import "CLDPickerHost.h"
#import <Accelerate/Accelerate.h>
#import <AVFoundation/AVFoundation.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDTheme.h"
#import "CLDFontHook.h"
#import "CLDLoc.h"
#import "CLDLogger.h"
#import "CLDRegistry.h"
#import "CLDSheet.h"
#import "CLDPanel.h"
#import "CLDSafeKV.h"
#import "CLDSettings.h"
#import "CLDVersion.h"
#import "CLDM3Motion.h"
#import "CLDPlayMorph.h"

NSString *CLDVerifyToken(NSString *uid);
void CLDVerifyPresent(UIViewController *from, void (^done)(BOOL verified));
void CLDPickPhoto(UIViewController *host, void (^done)(UIImage *img));
static NSString * const kMusicBase = @"https://skytok.site";

#pragma mark - the playlists

NSString *CLDMusicTrackKey(NSDictionary *t);                             // CLDMusicHub.m (2.1.78)
NSURL *CLDMusicOfflineFile(NSDictionary *t);
void CLDMusicFetch(NSDictionary *t, NSURL *dest, void (^done)(BOOL ok));
void CLDMusicTell(UIViewController *host, NSString *text);   // CLDMusicHub.m: a short line at the top

static NSMutableDictionary<NSString *, NSArray<NSDictionary *> *> *gLists;
static NSMutableDictionary<NSString *, NSNumber *> *gListsAt;
static NSMapTable<NSString *, UIView *> *gListHeaders;
static NSCache<NSString *, UIImage *> *gCovers;

static NSArray<NSDictionary *> *CLDTracksOf(id j) {
    NSArray *t = [j isKindOfClass:NSDictionary.class] ? j[@"tracks"] : nil;
    NSMutableArray *ok = [NSMutableArray array];
    for (id x in [t isKindOfClass:NSArray.class] ? t : @[]) {
        if (![x isKindOfClass:NSDictionary.class]) continue;
        // 2.1.78: a SoundCloud track is kept as its number (the phone that plays it fetches the sound from SoundCloud)
        if ([x[@"sc"] isKindOfClass:NSString.class] && [x[@"sc"] length] && [x[@"sc"] rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location == NSNotFound) {
            NSMutableDictionary *t = [x mutableCopy];
            t[@"id"] = [@"sc:" stringByAppendingString:x[@"sc"]];
            t[@"src"] = @"sc";
            [ok addObject:t];
            continue;
        }
        if (![x[@"url"] isKindOfClass:NSString.class]) continue;
        NSString *u = x[@"url"];
        if (![u hasPrefix:@"https://skytok.site/"]) continue;   // only the server's own files
        [ok addObject:x];
    }
    return ok;
}
NSArray<NSDictionary *> *CLDMusicFor(NSString *uid, UIView *header) {
    if (!uid.length) return nil;
    if (!gLists) { gLists = [NSMutableDictionary dictionary]; gListsAt = [NSMutableDictionary dictionary];
                   gListHeaders = [NSMapTable strongToWeakObjectsMapTable]; }
    if (header) [gListHeaders setObject:header forKey:uid];
    double now = CFAbsoluteTimeGetCurrent();
    if (now - gListsAt[uid].doubleValue > 45) {
        gListsAt[uid] = @(now);
        NSURL *u = [NSURL URLWithString:[NSString stringWithFormat:@"%@/music/%@.json", kMusicBase, uid]];
        [[NSURLSession.sharedSession dataTaskWithURL:u completionHandler:^(NSData *d, NSURLResponse *r, __unused NSError *e) {
            NSInteger code = [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 0;
            id j = d && code == 200 ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
            if (!j) return;
            NSArray *tracks = CLDTracksOf(j);
            dispatch_async(dispatch_get_main_queue(), ^{
                BOOL changed = ![gLists[uid] isEqualToArray:tracks];
                gLists[uid] = tracks;
                if (changed) [[gListHeaders objectForKey:uid] setNeedsLayout];
            });
        }] resume];
    }
    return gLists[uid];
}
UIImage *CLDMusicLocalCover(NSString *ref);   // CLDMusicHub.m (2.1.134: own files)
// Covers on the disk, the 200 used last.
static NSString *CLDCoverFile(NSString *url) {
    static NSString *dir;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        dir = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"skytok-covers"];
        NSFileManager *fm = NSFileManager.defaultManager;
        [fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
        NSString *where = dir;
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_BACKGROUND, 0), ^{
            NSMutableArray<NSArray *> *all = [NSMutableArray array];
            for (NSString *n in [fm contentsOfDirectoryAtPath:where error:nil]) {
                NSString *f = [where stringByAppendingPathComponent:n];
                [all addObject:@[[fm attributesOfItemAtPath:f error:nil].fileModificationDate ?: NSDate.distantPast, f]];
            }
            if (all.count <= 200) return;
            [all sortUsingComparator:^NSComparisonResult(NSArray *a, NSArray *b) { return [b[0] compare:a[0]]; }];
            for (NSUInteger i = 200; i < all.count; i++) [fm removeItemAtPath:all[i][1] error:nil];
        });
    });
    uint64_t h = 1469598103934665603ULL;   // FNV-1a: the same name at every start
    for (const char *c = url.UTF8String; c && *c; c++) { h ^= (uint8_t)*c; h *= 1099511628211ULL; }
    return [dir stringByAppendingPathComponent:[NSString stringWithFormat:@"%016llx", h]];
}
// TikTok's own picture loader reads every format its pictures come in and goes its own way through the network.
static void CLDCoverByTikTok(NSURL *link, void (^done)(UIImage *img)) {
    dispatch_async(dispatch_get_main_queue(), ^{
        Class c = NSClassFromString(@"BDWebImageManager");
        SEL shared = NSSelectorFromString(@"sharedManager"), ask = NSSelectorFromString(@"requestImage:alternativeURLs:options:cacheName:progress:complete:");
        id m = [c respondsToSelector:shared] ? ((id (*)(id, SEL))objc_msgSend)(c, shared) : nil;
        if (![m respondsToSelector:ask]) { done(nil); return; }
        void (^answer)(id, UIImage *, NSData *, NSError *, NSInteger) = ^(__unused id request, UIImage *img, __unused NSData *data, __unused NSError *e, __unused NSInteger from) {
            done([img isKindOfClass:UIImage.class] ? img : nil);
        };
        @try { ((id (*)(id, SEL, id, id, NSUInteger, id, id, id))objc_msgSend)(m, ask, link, nil, 0, nil, nil, answer); }
        @catch (__unused NSException *e) { done(nil); }
    });
}
static void CLDMusicCover(NSString *url, void (^done)(UIImage *img)) {
    // 24.12: the cache was made only with the first profile opened; until then no cover was kept at all
    static dispatch_once_t made;
    dispatch_once(&made, ^{ gCovers = CLDPictureCache(16); });
    if ([url isKindOfClass:NSString.class] && [url hasPrefix:@"skyfile:"]) {
        UIImage *hit = [gCovers objectForKey:url];
        if (hit) { done(hit); return; }
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            UIImage *img = CLDMusicLocalCover(url);
            dispatch_async(dispatch_get_main_queue(), ^{ CLDPictureKeep(gCovers, img, url); done(img); });
        });
        return;
    }
    if ([url isKindOfClass:NSString.class] && [url hasPrefix:@"http://"]) url = [@"https://" stringByAppendingString:[url substringFromIndex:7]];
    NSURL *link = [url isKindOfClass:NSString.class] && [url hasPrefix:@"https://"] ? [NSURL URLWithString:url] : nil;
    if (!link) { done(nil); return; }
    UIImage *hit = [gCovers objectForKey:url];
    if (hit) { done(hit); return; }
    // 24.12 (Saved 337206: every cover of the music tab stayed a note): each repaint of the list asked for the same picture
    // again, a refused one was never told about, and TikTok's own covers may come in a format iOS does not read. One request
    // per picture now, what was read stays on the disk, and what the plain way does not give is asked of TikTok's own loader.
    static NSMutableDictionary<NSString *, NSMutableArray *> *waiting;
    if (!waiting) waiting = [NSMutableDictionary dictionary];
    if (waiting[url]) { [waiting[url] addObject:[done copy]]; return; }
    waiting[url] = [NSMutableArray arrayWithObject:[done copy]];
    void (^give)(UIImage *) = ^(UIImage *img) {
        dispatch_async(dispatch_get_main_queue(), ^{
            CLDPictureKeep(gCovers, img, url);
            NSArray *all = waiting[url];
            [waiting removeObjectForKey:url];
            for (void (^one)(UIImage *) in all) one(img);
        });
    };
    NSString *file = CLDCoverFile(url);
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        UIImage *disk = [NSFileManager.defaultManager fileExistsAtPath:file] ? CLDPictureFile(file, 1000) : nil;
        if (disk) { give(disk); return; }
        NSMutableURLRequest *rq = [NSMutableURLRequest requestWithURL:link cachePolicy:NSURLRequestReturnCacheDataElseLoad timeoutInterval:12];
        [[NSURLSession.sharedSession dataTaskWithRequest:rq completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
            NSInteger code = [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 0;
            UIImage *img = !e && code < 400 && d.length && d.length < 8 * 1024 * 1024 ? CLDPictureData(d, 1000) : nil;
            if (img) { [d writeToFile:file atomically:YES]; give(img); return; }
            static int told;
            if (told++ < 8) CLDLog(@"cover: %@ gave no picture (%ld, %lu bytes %@, %@), asking TikTok's loader", link.host, (long)code, (unsigned long)d.length,
                                   d.length >= 12 ? [d subdataWithRange:NSMakeRange(0, 12)] : @"", e.localizedDescription ?: @"no error");
            CLDCoverByTikTok(link, ^(UIImage *theirs) {
                if (!theirs && told < 8) CLDLog(@"cover: nor did TikTok's loader");
                NSData *keep = theirs ? UIImageJPEGRepresentation(theirs, 0.9) : nil;
                if (keep) [keep writeToFile:file atomically:YES];
                give(theirs);
            });
        }] resume];
    });
}
void CLDMusicCoverFor(NSDictionary *track, void (^done)(UIImage *img)) { CLDMusicCover(track[@"cover"], done); }

#pragma mark - the player

@interface CLDMusicEngine : NSObject <AVAudioPlayerDelegate>
@property (nonatomic, copy) NSArray<NSDictionary *> *tracks;
@property (nonatomic, copy) NSString *uid, *nick;
@property (nonatomic) NSInteger index;
@property (nonatomic, strong) AVAudioPlayer *player;
@property (nonatomic, weak) UIView *pulseView;   // the profile's picture, beating with the sound
@property (nonatomic) BOOL repeat, shuffle, loading;
@property (nonatomic, strong) CADisplayLink *link;
@property (nonatomic, copy) void (^more)(void (^add)(NSArray *tracks));   // 2.1.78: «Моя волна» brings more at the end
@property (nonatomic) BOOL fading;
@property (nonatomic, copy) NSString *trouble;   // 22.12 (Saved 335952, the reference's TunePlayer.trouble): why the track does not play
+ (instancetype)shared;
- (void)playTracks:(NSArray *)tracks uid:(NSString *)uid nick:(NSString *)nick index:(NSInteger)i;
- (void)start;
- (void)toggle;
- (void)step:(NSInteger)by;
- (void)seekBy:(double)secs;
- (void)seekTo:(double)fraction;
- (void)seekToTime:(double)t;
- (void)restart;
- (BOOL)hasNext;
- (NSDictionary *)current;
@end
static NSString * const CLDMusicChanged = @"CLDMusicChanged";

// 23.12: covers on the profiles that beat with the track of their account while it plays (held weakly)
static NSHashTable<UIView *> *gBeating;
static const char kBeatUID;
void CLDMusicBeat(UIView *cover, NSString *uid) {
    if (!gBeating) gBeating = [NSHashTable weakObjectsHashTable];
    if (uid.length) { objc_setAssociatedObject(cover, &kBeatUID, uid, OBJC_ASSOCIATION_COPY_NONATOMIC); [gBeating addObject:cover]; }
    else { [gBeating removeObject:cover]; cover.transform = CGAffineTransformIdentity; }
}

// 2.1.126 (owner 10.12: «сделай также прослушивание музыки в фоне»): TikTok has the audio background mode, but on leaving the
// app (and when its own players stop) it turns the shared audio session off or to «ambient», which silenced the music. While
// the user's music is meant to play, those calls from TikTok are let pass without effect, and the music goes on after the
// app goes to the background or an interruption (a call, Siri) ends.
static BOOL gMusicWants;   // the music should be playing (play pressed, not paused by the user or a video)
// 21.12 (Saved 332854: «работу плеера, музыки в профиле, то как она приглушается на фоне других — возьми с эталона»): the
// reference pauses the music for a video and plays it on by itself once that video is left (TunePlayer.videoStarted /
// videoLeft); here it stayed paused for good. gMusicByVideo: paused by a video, not by the user. gLoudVideos: TikTok's
// players that started with sound while the music was on or held by a video — when none of them plays any more, the
// music comes back with a soft fade.
static BOOL gMusicByVideo;
static NSHashTable *gLoudVideos;
static void CLDMusicVideoQuiet(void);
static BOOL CLDMusicHoldsSession(void);
// 2.1.127: TikTok's video players (TTVideoEngine) tell when they start
static void CLDWatchVideoPlay(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        Class c = objc_getClass("TTVideoEngine");
        SEL sel = @selector(play);
        Method m = c ? class_getInstanceMethod(c, sel) : NULL;
        if (!m) return;
        void (*orig)(id, SEL) = (void (*)(id, SEL))method_getImplementation(m);
        method_setImplementation(m, imp_implementationWithBlock(^(id me) {
            orig(me, sel);
            if (!gMusicWants && !gMusicByVideo) return;
            __weak id w = me;
            dispatch_async(dispatch_get_main_queue(), ^{
                id e = w;
                if (e) [NSNotificationCenter.defaultCenter postNotificationName:@"CLDVideoPlayStarted" object:e];
            });
        }));
        // 21.12: a player that pauses, stops or closes may be the last one with sound — then the music comes back
        for (NSString *name in @[@"pause", @"pause:", @"stop", @"close"]) {
            SEL s2 = NSSelectorFromString(name);
            Method m2 = class_getInstanceMethod(c, s2);
            if (!m2) continue;
            if ([name hasSuffix:@":"]) {
                void (*o2)(id, SEL, BOOL) = (void (*)(id, SEL, BOOL))method_getImplementation(m2);
                method_setImplementation(m2, imp_implementationWithBlock(^(id me, BOOL async) {
                    o2(me, s2, async);
                    if (gMusicByVideo) dispatch_async(dispatch_get_main_queue(), ^{ CLDMusicVideoQuiet(); });
                }));
            } else {
                void (*o2)(id, SEL) = (void (*)(id, SEL))method_getImplementation(m2);
                method_setImplementation(m2, imp_implementationWithBlock(^(id me) {
                    o2(me, s2);
                    if (gMusicByVideo) dispatch_async(dispatch_get_main_queue(), ^{ CLDMusicVideoQuiet(); });
                }));
            }
        }
    });
}
// TTVideoEngine's volume is a double (property Td in 48.2); it was read as a float, which on arm64 takes the low half of the
// register — a meaningless number, so «sound off» was not told apart reliably
static BOOL CLDVideoHasSound(id eng) {
    @try {
        if ([eng respondsToSelector:@selector(muted)] && ((BOOL (*)(id, SEL))objc_msgSend)(eng, @selector(muted))) return NO;
        if ([eng respondsToSelector:@selector(volume)] && ((double (*)(id, SEL))objc_msgSend)(eng, @selector(volume)) < 0.05) return NO;
    } @catch (__unused NSException *e) {}
    return YES;
}
static BOOL CLDVideoPlaying(id eng) {
    @try {
        if ([eng respondsToSelector:@selector(playbackState)]) return ((long long (*)(id, SEL))objc_msgSend)(eng, @selector(playbackState)) == 1;   // TTVideoEnginePlaybackStatePlaying
    } @catch (__unused NSException *e) {}
    return NO;
}
static void CLDMusicSessionGuard(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        Class c = AVAudioSession.class;
        SEL s1 = @selector(setActive:error:);
        Method m1 = class_getInstanceMethod(c, s1);
        if (m1) {
            BOOL (*o1)(id, SEL, BOOL, NSError **) = (BOOL (*)(id, SEL, BOOL, NSError **))method_getImplementation(m1);
            method_setImplementation(m1, imp_implementationWithBlock(^BOOL(id me, BOOL on, NSError **e) {
                if (!on && CLDMusicHoldsSession()) return YES;
                return o1(me, s1, on, e);
            }));
        }
        SEL s2 = @selector(setActive:withOptions:error:);
        Method m2 = class_getInstanceMethod(c, s2);
        if (m2) {
            BOOL (*o2)(id, SEL, BOOL, AVAudioSessionSetActiveOptions, NSError **) = (BOOL (*)(id, SEL, BOOL, AVAudioSessionSetActiveOptions, NSError **))method_getImplementation(m2);
            method_setImplementation(m2, imp_implementationWithBlock(^BOOL(id me, BOOL on, AVAudioSessionSetActiveOptions o, NSError **e) {
                if (!on && CLDMusicHoldsSession()) return YES;
                return o2(me, s2, on, o, e);
            }));
        }
        // a category that cannot play in the background (ambient, solo ambient) is left for later while the music plays
        BOOL (^quiet)(NSString *) = ^BOOL(NSString *cat) {
            return CLDMusicHoldsSession() && ([cat isEqualToString:AVAudioSessionCategoryAmbient] || [cat isEqualToString:AVAudioSessionCategorySoloAmbient]);
        };
        SEL s3 = @selector(setCategory:error:);
        Method m3 = class_getInstanceMethod(c, s3);
        if (m3) {
            BOOL (*o3)(id, SEL, NSString *, NSError **) = (BOOL (*)(id, SEL, NSString *, NSError **))method_getImplementation(m3);
            method_setImplementation(m3, imp_implementationWithBlock(^BOOL(id me, NSString *cat, NSError **e) { return quiet(cat) ? YES : o3(me, s3, cat, e); }));
        }
        SEL s4 = @selector(setCategory:withOptions:error:);
        Method m4 = class_getInstanceMethod(c, s4);
        if (m4) {
            BOOL (*o4)(id, SEL, NSString *, AVAudioSessionCategoryOptions, NSError **) = (BOOL (*)(id, SEL, NSString *, AVAudioSessionCategoryOptions, NSError **))method_getImplementation(m4);
            method_setImplementation(m4, imp_implementationWithBlock(^BOOL(id me, NSString *cat, AVAudioSessionCategoryOptions o, NSError **e) { return quiet(cat) ? YES : o4(me, s4, cat, o, e); }));
        }
        SEL s5 = @selector(setCategory:mode:options:error:);
        Method m5 = class_getInstanceMethod(c, s5);
        if (m5) {
            BOOL (*o5)(id, SEL, NSString *, NSString *, AVAudioSessionCategoryOptions, NSError **) = (BOOL (*)(id, SEL, NSString *, NSString *, AVAudioSessionCategoryOptions, NSError **))method_getImplementation(m5);
            method_setImplementation(m5, imp_implementationWithBlock(^BOOL(id me, NSString *cat, NSString *mode, AVAudioSessionCategoryOptions o, NSError **e) {
                return quiet(cat) ? YES : o5(me, s5, cat, mode, o, e);
            }));
        }
    });
}

static BOOL CLDMusicHoldsSession(void) { return gMusicWants && CLDMusicEngine.shared.player != nil; }

@implementation CLDMusicEngine
+ (instancetype)shared {
    static CLDMusicEngine *e; static dispatch_once_t o;
    dispatch_once(&o, ^{
        e = [CLDMusicEngine new];
        [NSNotificationCenter.defaultCenter addObserver:e selector:@selector(videoOnScreen) name:@"CLDFeedVideoOnScreen" object:nil];
        // 2.1.126: background play
        CLDMusicSessionGuard();
        CLDWatchVideoPlay();
        [NSNotificationCenter.defaultCenter addObserver:e selector:@selector(videoStarted:) name:@"CLDVideoPlayStarted" object:nil];
        [NSNotificationCenter.defaultCenter addObserver:e selector:@selector(keepPlayingSoon) name:UIApplicationDidEnterBackgroundNotification object:nil];
        [NSNotificationCenter.defaultCenter addObserver:e selector:@selector(interrupted:) name:AVAudioSessionInterruptionNotification object:nil];
    });
    return e;
}
// 2.1.79 (owner: «если видео смотришь, музыка должна плавно выключиться»): a video resting in the feed with none of the mod's
// music screens over it: the music fades out in 1.5 s and pauses (play goes on from the same place)
BOOL CLDMusicTabOpen(void);   // CLDMusicHub.m (2.1.87)
// 2.1.127 (owner 10.12: «если врублен плеер, но ты выходишь из него и врубаешь видео — плавно заглушится песня»): the feed's
// resting video was the only signal, so a video opened elsewhere (a profile's grid, a link, a chat) played over the music.
// Any TikTok player that starts with its sound on now asks the music to step aside, the same soft 1.5 s fade.
- (void)videoStarted:(NSNotification *)n {
    id eng = n.object;
    if (!CLDVideoHasSound(eng)) return;
    if (!gLoudVideos) gLoudVideos = [NSHashTable weakObjectsHashTable];
    [gLoudVideos addObject:eng];
    [self videoOnScreen];
}
static void CLDMusicVideoQuiet(void) {
    static BOOL queued;
    if (queued) return;
    queued = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        queued = NO;
        [CLDMusicEngine.shared videoQuiet];
    });
}
// no TikTok player with sound plays any more (checked 0.7 s later, so the next video of the feed is not taken for silence):
// the music paused by a video plays on, rising from silence in 1 s
- (void)videoQuiet {
    if (!gMusicByVideo || self.fading) return;
    for (id eng in gLoudVideos.allObjects) if (CLDVideoPlaying(eng) && CLDVideoHasSound(eng)) return;
    AVAudioPlayer *p = self.player;
    if (!p || p.playing) { gMusicByVideo = NO; return; }
    gMusicByVideo = NO;
    [gLoudVideos removeAllObjects];
    float want = p.volume > 0.05 ? p.volume : 1;
    p.volume = 0;
    gMusicWants = [p play];
    if (gMusicWants) [p setVolume:want fadeDuration:1.0]; else p.volume = want;
    CLDLog(@"music: back after the video (%@)", gMusicWants ? @"plays" : @"did not start");
    [self startLink];
    [self changed];
}
- (void)videoOnScreen {
    if (!self.player.playing || self.fading || CLDMusicTabOpen()) return;
    UIWindow *key = nil;
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes)
        if ([sc isKindOfClass:UIWindowScene.class]) for (UIWindow *w in ((UIWindowScene *)sc).windows) if (w.isKeyWindow) key = w;
    UIViewController *top = key.rootViewController;
    while (top.presentedViewController) top = top.presentedViewController;
    if ([top isKindOfClass:UINavigationController.class]) top = ((UINavigationController *)top).topViewController ?: top;
    if ([NSStringFromClass(top.class) hasPrefix:@"CLDMusic"]) return;
    self.fading = YES;
    AVAudioPlayer *p = self.player;
    float was = p.volume;
    [p setVolume:0 fadeDuration:1.5];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (!self.fading || p != self.player) return;   // the user pressed play / pause or took another track: theirs wins
        [p pause];
        gMusicWants = NO;
        gMusicByVideo = YES;
        p.volume = was;
        self.fading = NO;
        [self stopPulse];
        [self changed];
    });
}
- (void)keepPlayingSoon {
    for (NSNumber *d in @[@0.3, @1.2])
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(d.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [self keepPlaying]; });
}
- (void)interrupted:(NSNotification *)n {
    NSUInteger type = [n.userInfo[AVAudioSessionInterruptionTypeKey] unsignedIntegerValue];
    if (type == AVAudioSessionInterruptionTypeEnded) [self keepPlayingSoon];
}
- (void)keepPlaying {
    AVAudioPlayer *p = self.player;
    if (!gMusicWants || !p || p.playing || self.fading) return;
    NSError *se = nil;
    if (![AVAudioSession.sharedInstance.category isEqualToString:AVAudioSessionCategoryPlayback])
        [AVAudioSession.sharedInstance setCategory:AVAudioSessionCategoryPlayback mode:AVAudioSessionModeDefault options:0 error:&se];
    [AVAudioSession.sharedInstance setActive:YES error:&se];
    BOOL ok = [p play];
    static int told;
    if (told++ < 4) CLDLog(@"music: went on in the background (%@%@)", ok ? @"plays" : @"did not start", se ? [@", " stringByAppendingString:se.localizedDescription] : @"");
}
- (NSDictionary *)current { return self.index >= 0 && self.index < (NSInteger)self.tracks.count ? self.tracks[(NSUInteger)self.index] : nil; }
- (void)changed { [NSNotificationCenter.defaultCenter postNotificationName:CLDMusicChanged object:self]; }
static NSURL *CLDMusicFile(NSString *url) {
    NSURL *dir = [[NSFileManager.defaultManager URLsForDirectory:NSCachesDirectory inDomains:NSUserDomainMask].firstObject URLByAppendingPathComponent:@"skytok-music"];
    [NSFileManager.defaultManager createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return [dir URLByAppendingPathComponent:[NSString stringWithFormat:@"%lx.mp3", (unsigned long)url.hash]];
}
// 24.12 (reports of 2.4, one phone many times in a row): a block that called itself was let go in the middle of its own call.
// The presets are now walked by a plain function, one step per answer.
static void CLDMusicExport(AVURLAsset *a, NSArray<NSString *> *presets, NSUInteger i, NSString *out, void (^finish)(BOOL ok)) {
    AVAssetExportSession *ex = nil;
    for (; i < presets.count && !ex; i++) ex = [AVAssetExportSession exportSessionWithAsset:a presetName:presets[i]];
    if (!ex) { finish(NO); return; }
    [NSFileManager.defaultManager removeItemAtPath:out error:nil];
    ex.outputURL = [NSURL fileURLWithPath:out];
    ex.outputFileType = AVFileTypeAppleM4A;
    [ex exportAsynchronouslyWithCompletionHandler:^{
        BOOL ok = ex.status == AVAssetExportSessionStatusCompleted;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (ok) finish(YES); else CLDMusicExport(a, presets, i, out, finish);
        });
    }];
}
// a fragmented MP4 (or any file this player refuses) rewritten as a plain M4A in place: the tracks first, no re-encoding;
// re-encoded to AAC when that does not go
static void CLDMusicRemux(NSURL *file, void (^done)(BOOL ok)) {
    NSString *in = [file.path stringByAppendingString:@".in.m4a"], *out = [file.path stringByAppendingString:@".out.m4a"];
    NSFileManager *fm = NSFileManager.defaultManager;
    [fm removeItemAtPath:in error:nil];
    [fm removeItemAtPath:out error:nil];
    if (![fm copyItemAtPath:file.path toPath:in error:nil]) { done(NO); return; }
    AVURLAsset *a = [AVURLAsset URLAssetWithURL:[NSURL fileURLWithPath:in] options:nil];
    void (^finish)(BOOL) = ^(BOOL ok) {
        [fm removeItemAtPath:in error:nil];
        if (ok) {
            [fm removeItemAtPath:file.path error:nil];
            ok = [fm moveItemAtPath:out toPath:file.path error:nil];
        }
        [fm removeItemAtPath:out error:nil];
        CLDLog(@"music: the file was rewritten as a plain M4A — %@", ok ? @"done" : @"failed");
        dispatch_async(dispatch_get_main_queue(), ^{ done(ok); });
    };
    CLDMusicExport(a, @[AVAssetExportPresetPassthrough, AVAssetExportPresetAppleM4A], 0, out, finish);
}

- (void)playTracks:(NSArray *)tracks uid:(NSString *)uid nick:(NSString *)nick index:(NSInteger)i {
    self.tracks = tracks; self.uid = uid; self.nick = nick; self.index = i;
    self.more = nil;
    [self start];
}
- (void)start {
    NSDictionary *t = [self current];
    self.fading = NO;          // 21.12: a new track ends a fade of the old one and what a video decided
    gMusicByVideo = NO;
    self.trouble = nil;
    [self.player stop];
    self.player = nil;
    if (!t) { [self changed]; return; }
    // 2.1.78: a track of the library may be on the phone already (offline), or come from SoundCloud / TikTok (CLDMusicHub.m)
    NSString *key = CLDMusicTrackKey(t);
    NSURL *off = CLDMusicOfflineFile(t);
    NSURL *file = off ?: CLDMusicFile(key);
    if ([NSFileManager.defaultManager fileExistsAtPath:file.path]) { [self playFile:file track:t key:key again:NO]; return; }
    self.loading = YES;
    [self changed];
    CLDMusicFetch(t, file, ^(BOOL ok) {
        if (![CLDMusicTrackKey([self current]) isEqualToString:key]) return;
        if (ok) { [self playFile:file track:t key:key again:NO]; return; }
        CLDLog(@"music: the sound of «%@» did not come", t[@"title"] ?: @"");
        self.trouble = CLDL(@"Не получилось загрузить трек");
        self.loading = NO;
        [self changed];
    });
}
// `again`: the file has been rewritten once already
- (void)playFile:(NSURL *)file track:(NSDictionary *)t key:(NSString *)key again:(BOOL)again {
    NSError *err = nil;
    // TikTok's own session is already for playback; it is set only when it is not (no change under TikTok's player)
    // 2.1.80 (owner: «музыка просто не включается»): the category is set to playback every time (the silent switch and
    // an «ambient» session from TikTok kept it mute), and the log says what happened
    NSError *se = nil;
    if (![AVAudioSession.sharedInstance.category isEqualToString:AVAudioSessionCategoryPlayback] ||
        (AVAudioSession.sharedInstance.categoryOptions & AVAudioSessionCategoryOptionMixWithOthers))
        [AVAudioSession.sharedInstance setCategory:AVAudioSessionCategoryPlayback mode:AVAudioSessionModeDefault options:0 error:&se];
    [AVAudioSession.sharedInstance setActive:YES error:&se];
    if (se) CLDLog(@"music: audio session %@", se.localizedDescription);
    unsigned long long bytes = [[NSFileManager.defaultManager attributesOfItemAtPath:file.path error:nil] fileSize];
    AVAudioPlayer *p = [[AVAudioPlayer alloc] initWithContentsOfURL:file error:&err];
    // 2.1.88: the files keep an .mp3 name whatever is inside (YouTube and SoundCloud give M4A too)
    if (!p) p = [[AVAudioPlayer alloc] initWithContentsOfURL:file fileTypeHint:AVFileTypeAppleM4A error:&err];
    if (!p) p = [[AVAudioPlayer alloc] initWithContentsOfURL:file fileTypeHint:AVFileTypeMPEGLayer3 error:&err];
    // 2.1.127 (supporters' chat 10.12: «не играет музыка в ютуб мюзик», 6 logs «cannot play … OSStatus 1685348671»): the
    // music API gives YouTube's sound as fragmented MP4 («ftypdash»), which this player does not open. It is written once
    // into a plain M4A without re-encoding (the offline copy too), then played.
    if (!p && !again) {
        self.loading = YES;
        [self changed];
        __weak typeof(self) ws = self;
        CLDMusicRemux(file, ^(BOOL ok) {
            typeof(self) me = ws;
            if (!me || ![CLDMusicTrackKey([me current]) isEqualToString:key]) return;
            if (ok) { [me playFile:file track:t key:key again:YES]; return; }
            CLDLog(@"music: cannot play %llu bytes (%@), and it could not be rewritten", bytes, err.localizedDescription);
            me.trouble = CLDL(@"Не получилось включить трек");
            me.loading = NO;
            [me changed];
        });
        return;
    }
    if (!p) {
        CLDLog(@"music: cannot play %llu bytes (%@)", bytes, err.localizedDescription);
        self.trouble = CLDL(@"Не получилось включить трек");
        self.loading = NO; [self changed]; return;
    }
    p.delegate = self;
    p.enableRate = YES;
    double sp = [t[@"speed"] respondsToSelector:@selector(doubleValue)] ? [t[@"speed"] doubleValue] : 1;
    p.rate = MAX(0.5, MIN(2.0, sp > 0 ? sp : 1));
    p.meteringEnabled = YES;
    [p prepareToPlay];
    BOOL played = [p play];
    gMusicWants = played;
    gMusicByVideo = NO;
    CLDLog(@"music: «%@» %@ (%llu bytes, %.0f s, %@)", t[@"title"] ?: @"", played ? @"plays" : @"did not start", bytes, p.duration, AVAudioSession.sharedInstance.category);
    self.player = p;
    self.loading = NO;
    [self startLink];
    [self changed];
}
- (void)toggle {
    gMusicByVideo = NO;   // 21.12: the user's own play / pause — a video no longer decides
    if (self.fading) { self.fading = NO; [self.player setVolume:1 fadeDuration:0]; }
    if (!self.player) { [self start]; return; }
    if (self.player.playing) { [self.player pause]; gMusicWants = NO; } else { gMusicWants = [self.player play]; [self startLink]; }
    [self changed];
}
// 22.12 (Saved 335952: «и то, как и когда это работает» — the reference's TunePlayer): «next» goes on along the queue and
// stops at its end (no wrap; «Моя волна» brings more there); «back» past the first 4 s starts the track again, else the one
// before; shuffle mixes what comes after the current track once, when it is turned on; repeat plays one track again; at the
// end of the queue the music stops at the start of the last track.
- (BOOL)hasNext { return self.index + 1 < (NSInteger)self.tracks.count || self.more != nil; }
- (void)setShuffle:(BOOL)shuffle {
    _shuffle = shuffle;
    NSInteger from = self.index + 1;
    if (shuffle && from > 0 && from < (NSInteger)self.tracks.count - 1) {
        NSMutableArray *rest = [[self.tracks subarrayWithRange:NSMakeRange((NSUInteger)from, self.tracks.count - (NSUInteger)from)] mutableCopy];
        for (NSUInteger i = rest.count - 1; i > 0; i--) [rest exchangeObjectAtIndex:i withObjectAtIndex:arc4random_uniform((uint32_t)i + 1)];
        self.tracks = [[self.tracks subarrayWithRange:NSMakeRange(0, (NSUInteger)from)] arrayByAddingObjectsFromArray:rest];
    }
    [self changed];
}
- (void)restart {
    if (!self.player) { [self start]; return; }
    self.player.currentTime = 0;
    if (!self.player.playing) [self toggle]; else [self changed];
}
- (void)moreThen:(void (^)(BOOL got))then {
    __weak CLDMusicEngine *ws = self;
    self.more(^(NSArray *add) {
        CLDMusicEngine *s = ws;
        if (!s) return;
        if (add.count) { s.tracks = [s.tracks arrayByAddingObjectsFromArray:add]; s.index++; [s start]; }
        if (then) then(add.count > 0);
    });
}
- (void)step:(NSInteger)by {
    if (!self.tracks.count) return;
    if (by < 0) {
        if (self.player.currentTime > 4 || self.index <= 0) { [self restart]; return; }
        self.index--;
        [self start];
        return;
    }
    if (self.index + 1 < (NSInteger)self.tracks.count) { self.index++; [self start]; return; }
    if (self.more) [self moreThen:nil];
}
- (void)seekBy:(double)secs { if (self.player) [self seekToTime:self.player.currentTime + secs]; }
- (void)seekTo:(double)f { if (self.player) [self seekToTime:MAX(0, MIN(1, f)) * self.player.duration]; }
- (void)seekToTime:(double)t {
    AVAudioPlayer *p = self.player;
    if (!p) return;
    double end = p.duration;
    p.currentTime = MAX(0, end > 1 ? MIN(end - 0.5, t) : t);
    [self changed];
}
- (void)audioPlayerDidFinishPlaying:(__unused AVAudioPlayer *)p successfully:(__unused BOOL)ok {
    if (self.repeat) { [self start]; return; }
    if (self.index + 1 < (NSInteger)self.tracks.count) { [self step:1]; return; }
    __weak CLDMusicEngine *ws = self;
    void (^stop)(void) = ^{
        CLDMusicEngine *s = ws;
        if (!s) return;
        gMusicWants = NO;
        s.player.currentTime = 0;
        [s stopPulse];
        [s changed];
    };
    if (self.more) [self moreThen:^(BOOL got) { if (!got) stop(); }];
    else stop();
}
- (void)startLink {
    if (self.link) return;
    self.link = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick)];
    if (@available(iOS 15.0, *)) self.link.preferredFrameRateRange = CAFrameRateRangeMake(60, 60, 60);
    [self.link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}
- (void)stopPulse {
    [self.link invalidate];
    self.link = nil;
    UIView *v = self.pulseView;
    NSArray<UIView *> *covers = gBeating.allObjects;
    [UIView animateWithDuration:0.2 animations:^{
        v.transform = CGAffineTransformIdentity;
        for (UIView *c in covers) c.transform = CGAffineTransformIdentity;
    }];
}
// The beat: the loudness of this moment against the average of the last second, in the picture's size.
- (void)tick {
    AVAudioPlayer *p = self.player;
    if (!p.playing) { [self stopPulse]; return; }
    [p updateMeters];
    double db = MAX([p averagePowerForChannel:0], p.numberOfChannels > 1 ? [p averagePowerForChannel:1] : -160);
    double lin = pow(10, db / 20);   // 0…1
    static double avg;
    avg = avg * 0.97 + lin * 0.03;   // about a second at 60 a second
    double kick = MAX(0, lin - avg * 1.05);
    // 23.12 (owner: «обложка песни должна биться под бит»): up with the hit at once, back down smoothly (the bare loudness
    // of each moment shook the picture)
    static double hit;
    hit = MAX(hit * 0.86, MIN(1, kick / 0.15));
    BOOL still = UIAccessibilityIsReduceMotionEnabled();
    UIView *v = self.pulseView;
    if (v.window) { double s = still ? 1 : 1 + 0.09 * hit; v.transform = CGAffineTransformMakeScale(s, s); }
    for (UIView *c in gBeating.allObjects) {
        BOOL mine = c.window && [objc_getAssociatedObject(c, &kBeatUID) isEqualToString:self.uid ?: @""];
        double s = mine && !still ? 1 + 0.14 * hit : 1;
        if (mine || !CGAffineTransformIsIdentity(c.transform)) c.transform = CGAffineTransformMakeScale(s, s);
    }
    static int n;
    if (++n % 30 == 0) [self changed];   // the progress twice a second
}
@end

#pragma mark - pieces of the players

// A wavy line up to where the track is, straight after it, a round handle; dragged to seek.
@interface CLDWaveBar : UIView
@property (nonatomic) double progress;
@property (nonatomic, copy) void (^onSeek)(double f);
@property (nonatomic, strong) UIColor *ink;
@property (nonatomic, strong) UIColor *restInk;   // 22.12: the part still to play (nil: the ink at 0.3)
@property (nonatomic) BOOL playing;   // 18.12: only the played part of a playing track waves
@end
@implementation CLDWaveBar {
    CAShapeLayer *_wave, *_rest;
    UIView *_knob, *_dot;
    CGFloat _knobScale;
    CFTimeInterval _t0, _seekAt;
    CADisplayLink *_link;
    BOOL _dragging;
    double _shown, _seekTo, _amp;
    CFTimeInterval _ampAt;
}
// 2.1.80 (owner: «ползунок песни часто дёргается»): while a finger is on it, the player's own reports do not move it; after a
// seek the old position still coming in is not taken for 0.8 s; otherwise the knob glides to where the player is.
- (void)setProgress:(double)p {
    if (_dragging) return;
    if (CACurrentMediaTime() - _seekAt < 0.8 && fabs(p - _seekTo) > 0.02) return;
    _progress = p;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        _wave = [CAShapeLayer layer]; _rest = [CAShapeLayer layer];
        for (CAShapeLayer *l in @[_wave, _rest]) { l.fillColor = nil; l.lineCap = kCALineCapRound; [self.layer addSublayer:l]; }
        _wave.lineWidth = 4; _rest.lineWidth = 4;
        _knob = [UIView new];
        _knob.userInteractionEnabled = NO;
        [self addSubview:_knob];
        _dot = [UIView new];
        _dot.userInteractionEnabled = NO;
        [self addSubview:_dot];
        _knobScale = 1;
        [self addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(drag:)]];
        [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(drag:)]];
        _t0 = CACurrentMediaTime();
    }
    return self;
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    [_link invalidate]; _link = nil;
    if (self.window) {
        _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(setNeedsLayout)];
        if (@available(iOS 15.0, *)) _link.preferredFrameRateRange = CAFrameRateRangeMake(30, 30, 30);
        [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    }
}
- (void)drag:(UIGestureRecognizer *)g {
    CGFloat x = [g locationInView:self].x;
    double f = MAX(0, MIN(1, x / MAX(1, self.bounds.size.width)));
    BOOL end = g.state == UIGestureRecognizerStateEnded || g.state == UIGestureRecognizerStateCancelled || [g isKindOfClass:UITapGestureRecognizer.class];
    _dragging = NO;
    _progress = f;
    _shown = f;
    _dragging = !end;
    CGFloat want = end ? 1 : 1.35;   // 18.12: the knob grows ×1.35 under the finger in 150 ms
    if (fabs(want - _knobScale) > 0.01) {
        _knobScale = want;
        [UIView animateWithDuration:0.15 animations:^{ self->_knob.transform = CGAffineTransformMakeScale(want, want); }];
    }
    [self setNeedsLayout];
    if (end) { _seekAt = CACurrentMediaTime(); _seekTo = f; if (self.onSeek) self.onSeek(f); }
}
- (void)layoutSubviews {
    [super layoutSubviews];
    double target = MAX(0, MIN(1, self.progress));
    _shown = fabs(target - _shown) > 0.08 || _dragging ? target : _shown + (target - _shown) * 0.25;
    // 18.12 (the reference's Wave, photos 04–06): 10 pt in from each side, the line's middle on the bar's middle, both parts
    // 4 thick with round ends, a round knob r7 with 4 pt of air to each line, a dot r2 at the far end that fades as the knob
    // comes near. Only the played part waves, and only while it plays: wavelength 36, height 3.2, one cycle in 1.3 s, the
    // wave easing to nothing over 18 pt at both of its ends; paused or held it straightens in 0.35 s.
    CGFloat W = self.bounds.size.width, H = self.bounds.size.height, mid = H / 2, x0 = 10, x1 = MAX(x0 + 1, W - 10);
    // 24.12 (Saved 337259, the reference's TuneParts.Wave): the held knob pushes both lines away with it, the rest runs to the end
    // and into its dot
    CALayer *held = _knob.layer.presentationLayer ?: _knob.layer;
    CGFloat x = x0 + (x1 - x0) * _shown, kr = 7 * MAX(1, MIN(1.35, held.transform.m11)), air = 4;
    UIColor *ink = self.ink ?: CLDTheme.shared.accentBright;
    CFTimeInterval now = CACurrentMediaTime(), dt = _ampAt > 0 ? MIN(0.2, now - _ampAt) : 1;
    _ampAt = now;
    double want = self.playing && !_dragging ? 1 : 0;
    _amp = _amp + (want - _amp) * (1 - exp(-dt / (0.35 / 3)));
    if (fabs(_amp - want) < 0.002) _amp = want;
    double phase = fmod((now - _t0) / 1.3, 1.0);
    CGFloat waveEnd = x - kr - air;
    CGFloat (^wave)(CGFloat) = ^CGFloat(CGFloat px) {
        CGFloat env = MAX(0, MIN(1, MIN((px - x0) / 18.0, (waveEnd - px) / 18.0)));
        return mid + sin(((px - x0) / 36.0 - phase) * M_PI * 2) * 3.2 * self->_amp * env;
    };
    UIBezierPath *w = [UIBezierPath bezierPath];
    if (waveEnd > x0 + 0.5) {
        [w moveToPoint:CGPointMake(x0, wave(x0))];
        for (CGFloat px = x0 + 1.5; px < waveEnd; px += 1.5) [w addLineToPoint:CGPointMake(px, wave(px))];
        [w addLineToPoint:CGPointMake(waveEnd, wave(waveEnd))];
    }
    UIBezierPath *r = [UIBezierPath bezierPath];
    CGFloat restFrom = x + kr + air, restTo = x1;
    if (restTo > restFrom + 0.5) { [r moveToPoint:CGPointMake(restFrom, mid)]; [r addLineToPoint:CGPointMake(restTo, mid)]; }
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    _wave.path = w.CGPath; _wave.strokeColor = ink.CGColor;
    _rest.path = r.CGPath; _rest.strokeColor = (self.restInk ?: [ink colorWithAlphaComponent:0.3]).CGColor;
    [CATransaction commit];
    _knob.backgroundColor = ink;
    _knob.bounds = CGRectMake(0, 0, 14, 14);
    _knob.center = CGPointMake(x, mid);
    _knob.layer.cornerRadius = 7;
    _dot.backgroundColor = ink;
    _dot.frame = CGRectMake(x1 - 2, mid - 2, 4, 4);
    _dot.layer.cornerRadius = 2;
    _dot.alpha = x1 - x > kr + 6 ? 1 : 0;
}
@end

static NSString *CLDTime(double s) { if (!isfinite(s) || s < 0) s = 0; return [NSString stringWithFormat:@"%d:%02d", (int)s / 60, (int)s % 60]; }
UIBezierPath *CLDCoverShape(NSString *bid, CGRect r);   // CLDBadgeView.m: the badge shapes, for the cover

#pragma mark - Material 3 Expressive pieces of the players (2.1.123)

// 2.1.123 (owner 10.12: «полностью переделай плеер по гайдлайнам»): the players are built from M3 Expressive's parts —
// the standard slider (a 16 pt track, a 4×44 pt handle with a 6 pt gap on each side, a stop dot at the end), icon buttons
// whose shape tells their state (round when off, a rounded square when on, tighter corners while pressed), a standard
// button group (the pressed button grows by 15 %, its neighbours make room) and the colour roles of a dark scheme taken
// from the cover. Motion is the expressive scheme's springs; with «Reduce Motion» everything changes at once.
static const CGFloat kSpringFast = 1400, kSpringDefault = 700;
// 2.1.139 (owner 12.12, Saved 322721: «более красивые анимации кнопок, а не резкое изменение при нажатии»): a press goes in on a
// softer spring and comes back with a little give
static void CLDSpringRatio(CGFloat stiffness, CGFloat ratio, void (^changes)(void)) {
    if (UIAccessibilityIsReduceMotionEnabled()) { [UIView performWithoutAnimation:changes]; return; }
    UISpringTimingParameters *p = [[UISpringTimingParameters alloc] initWithMass:1 stiffness:stiffness damping:2 * ratio * sqrt(stiffness)
                                                                 initialVelocity:CGVectorMake(0, 0)];
    UIViewPropertyAnimator *a = [[UIViewPropertyAnimator alloc] initWithDuration:0.6 timingParameters:p];
    a.userInteractionEnabled = YES;
    [a addAnimations:changes];
    [a startAnimation];
}
static void CLDSpring(CGFloat stiffness, void (^changes)(void)) {
    if (UIAccessibilityIsReduceMotionEnabled()) { [UIView performWithoutAnimation:changes]; return; }
    UISpringTimingParameters *p = [[UISpringTimingParameters alloc] initWithMass:1 stiffness:stiffness damping:2 * 0.9 * sqrt(stiffness)
                                                                 initialVelocity:CGVectorMake(0, 0)];
    UIViewPropertyAnimator *a = [[UIViewPropertyAnimator alloc] initWithDuration:0.5 timingParameters:p];
    a.userInteractionEnabled = YES;
    [a addAnimations:changes];
    [a startAnimation];
}

// The colour roles of an M3 dark scheme from one seed: the seed's hue at each role's tone and colourfulness (HSB stands in
// for HCT). A grey seed gives grey roles.
@interface CLDPlayerTones : NSObject
@property (nonatomic, strong) UIColor *surface, *surfaceHigh, *primary, *onPrimary, *primaryContainer, *onPrimaryContainer,
    *secondaryContainer, *onSecondaryContainer, *onSurface, *onSurfaceVariant;
@property (nonatomic, strong) UIColor *track, *bgTop, *segment;   // 22.12: the full player's (the reference's Scheme)
@end
@implementation CLDPlayerTones
@end
static CLDPlayerTones *CLDTonesFrom(UIColor *seed) {
    CGFloat h = 0, s = 0, b = 0, a = 1;
    if (!seed || ![seed getHue:&h saturation:&s brightness:&b alpha:&a]) s = 0;
    CGFloat c = MIN(1, s / 0.35);   // how colourful the seed is, 0…1
    UIColor *(^tone)(CGFloat, CGFloat) = ^UIColor *(CGFloat sat, CGFloat bri) { return [UIColor colorWithHue:h saturation:sat * c brightness:bri alpha:1]; };
    CLDPlayerTones *t = [CLDPlayerTones new];
    t.surface = tone(0.30, 0.075);
    t.surfaceHigh = tone(0.28, 0.17);
    t.primary = tone(0.36, 0.93);
    t.onPrimary = tone(0.70, 0.22);
    t.primaryContainer = tone(0.60, 0.36);
    t.onPrimaryContainer = tone(0.20, 0.97);
    t.secondaryContainer = tone(0.22, 0.27);
    t.onSecondaryContainer = tone(0.10, 0.94);
    t.onSurface = tone(0.04, 0.95);
    t.onSurfaceVariant = tone(0.10, 0.78);
    return t;
}
// the cover's own average colour: the seed of the player's colours
static UIColor *CLDCoverSeed(UIImage *img) {
    if (!img.CGImage) return nil;
    unsigned char px[4] = {0};
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef c = CGBitmapContextCreate(px, 1, 1, 8, 4, cs, kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(cs);
    if (!c) return nil;
    CGContextSetInterpolationQuality(c, kCGInterpolationMedium);
    CGContextDrawImage(c, CGRectMake(0, 0, 1, 1), img.CGImage);
    CGContextRelease(c);
    return [UIColor colorWithRed:px[0] / 255.0 green:px[1] / 255.0 blue:px[2] / 255.0 alpha:1];
}

// 2.1.134 (owner 11.12: «перелив градиента под обложку возьми с эталона»): the full player's colours made the way the
// reference makes them. The seed is the cover's strongest hue: 36 bins of 10°, each pixel adding saturation × brightness
// (grey and dark pixels skipped); that hue at 70 % / 80 %, or the average colour when no bin holds 2 % of the picture. The
// background runs from the hue, deep (HSL lightness 0.3, at most 0.65 saturation, 85 % over the base), down into the dark
// base #121212 (stops 0 / 0.55 / 1). Behind the cover lies its own picture, 34 of 64 px with a third more saturation,
// blurred by three box passes (7, 7, 6 px) and spread 0.62 of the cover's side past each edge; it breathes while music plays
// (7 s: opacity 0.72–1, size +6 %) and dims to 0.4 while the words or the queue are open.
static UIColor *CLDHSL(CGFloat h, CGFloat sat, CGFloat l) {
    sat = MAX(0, MIN(1, sat)); l = MAX(0, MIN(1, l));
    CGFloat H = fmod(h * 360, 360), c = (1 - fabs(2 * l - 1)) * sat, x = c * (1 - fabs(fmod(H / 60, 2) - 1)), m = l - c / 2, r, g, b;
    if (H < 60) { r = c; g = x; b = 0; } else if (H < 120) { r = x; g = c; b = 0; } else if (H < 180) { r = 0; g = c; b = x; }
    else if (H < 240) { r = 0; g = x; b = c; } else if (H < 300) { r = x; g = 0; b = c; } else { r = c; g = 0; b = x; }
    return [UIColor colorWithRed:r + m green:g + m blue:b + m alpha:1];
}
static UIColor *CLDBlend(UIColor *a, UIColor *b, CGFloat t) {
    CGFloat r1 = 0, g1 = 0, b1 = 0, a1 = 1, r2 = 0, g2 = 0, b2 = 0, a2 = 1;
    [a getRed:&r1 green:&g1 blue:&b1 alpha:&a1]; [b getRed:&r2 green:&g2 blue:&b2 alpha:&a2];
    return [UIColor colorWithRed:r1 + (r2 - r1) * t green:g1 + (g2 - g1) * t blue:b1 + (b2 - b1) * t alpha:a1 + (a2 - a1) * t];
}
// the picture in 64 × 64 RGBA (premultiplied), drawn into the given square
static unsigned char *CLDPixels64(UIImage *img, CGRect into) {
    if (!img.CGImage) return NULL;
    unsigned char *px = calloc(64 * 64 * 4, 1);
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef c = CGBitmapContextCreate(px, 64, 64, 8, 64 * 4, cs, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(cs);
    if (!c) { free(px); return NULL; }
    CGContextSetInterpolationQuality(c, kCGInterpolationMedium);
    CGContextDrawImage(c, into, img.CGImage);
    CGContextRelease(c);
    return px;
}
static UIColor *CLDCoverPick(UIImage *img) {
    unsigned char *px = CLDPixels64(img, CGRectMake(0, 0, 64, 64));
    if (!px) return nil;
    double bins[36] = {0}, R = 0, G = 0, B = 0;
    const int n = 64 * 64;
    for (int i = 0; i < n; i++) {
        double r = px[i * 4], g = px[i * 4 + 1], b = px[i * 4 + 2];
        R += r; G += g; B += b;
        double mx = MAX(r, MAX(g, b)), mn = MIN(r, MIN(g, b)), v = mx / 255, sat = mx > 0 ? (mx - mn) / mx : 0;
        if (sat < 0.18 || v < 0.15) continue;
        double h = 0, d = mx - mn;
        if (d > 0) {
            if (mx == r) h = fmod((g - b) / d, 6); else if (mx == g) h = (b - r) / d + 2; else h = (r - g) / d + 4;
            h *= 60; if (h < 0) h += 360;
        }
        bins[(int)(h / 10) % 36] += sat * v;
    }
    free(px);
    int best = 0;
    for (int i = 1; i < 36; i++) if (bins[i] > bins[best]) best = i;
    if (bins[best] > n * 0.02) return [UIColor colorWithHue:(best * 10 + 5) / 360.0 saturation:0.7 brightness:0.8 alpha:1];
    return [UIColor colorWithRed:R / n / 255 green:G / n / 255 blue:B / n / 255 alpha:1];
}
static UIImage *CLDCoverGlow(UIImage *img) {
    unsigned char *px = CLDPixels64(img, CGRectMake(15, 15, 34, 34));
    if (!px) return nil;
    for (int i = 0; i < 64 * 64; i++) {   // a third more saturation (the luminance weights of the usual saturation matrix)
        unsigned char *q = px + i * 4;
        double a = q[3], l = 0.213 * q[0] + 0.715 * q[1] + 0.072 * q[2];
        for (int k = 0; k < 3; k++) q[k] = (unsigned char)MAX(0, MIN(a, l + 1.35 * (q[k] - l)));
    }
    unsigned char *tmp = calloc(64 * 64 * 4, 1);
    vImage_Buffer a = { px, 64, 64, 64 * 4 }, b = { tmp, 64, 64, 64 * 4 };
    const Pixel_8888 clear = {0, 0, 0, 0};
    vImageBoxConvolve_ARGB8888(&a, &b, NULL, 0, 0, 15, 15, clear, kvImageBackgroundColorFill);
    vImageBoxConvolve_ARGB8888(&b, &a, NULL, 0, 0, 15, 15, clear, kvImageBackgroundColorFill);
    vImageBoxConvolve_ARGB8888(&a, &b, NULL, 0, 0, 13, 13, clear, kvImageBackgroundColorFill);
    free(px);
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef c = CGBitmapContextCreate(tmp, 64, 64, 8, 64 * 4, cs, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(cs);
    CGImageRef ref = c ? CGBitmapContextCreateImage(c) : NULL;
    if (c) CGContextRelease(c);
    free(tmp);
    if (!ref) return nil;
    UIImage *out = [UIImage imageWithCGImage:ref];
    CGImageRelease(ref);
    return out;
}

// The standard slider of M3 Expressive, for the place in the track. While a finger is on it the player's own reports do
// not move it, and for 0.8 s after a seek the old place still coming in is not taken (2.1.80: «ползунок дёргается»).
@interface CLDExpSlider : UIControl
@property (nonatomic) double progress;
@property (nonatomic, copy) void (^onSeek)(double f);
@property (nonatomic, copy) NSString *(^valueText)(double f);
@property (nonatomic, strong) UIColor *active, *inactive;
@end
@implementation CLDExpSlider {
    CAShapeLayer *_on, *_off, *_stop;
    UIView *_handle;
    BOOL _dragging;
    double _shown, _seekTo;
    CFTimeInterval _seekAt, _stepAt;
    CADisplayLink *_link;
}
static UIBezierPath *CLDTrackPath(CGRect r, CGFloat left, CGFloat right) {
    CGFloat m = MIN(r.size.height, r.size.width) / 2;
    left = MAX(0, MIN(left, m)); right = MAX(0, MIN(right, m));
    CGFloat x0 = CGRectGetMinX(r), x1 = CGRectGetMaxX(r), y0 = CGRectGetMinY(r), y1 = CGRectGetMaxY(r);
    UIBezierPath *p = [UIBezierPath bezierPath];
    [p moveToPoint:CGPointMake(x0 + left, y0)];
    [p addLineToPoint:CGPointMake(x1 - right, y0)];
    if (right > 0) [p addArcWithCenter:CGPointMake(x1 - right, y0 + right) radius:right startAngle:-M_PI_2 endAngle:0 clockwise:YES];
    [p addLineToPoint:CGPointMake(x1, y1 - right)];
    if (right > 0) [p addArcWithCenter:CGPointMake(x1 - right, y1 - right) radius:right startAngle:0 endAngle:M_PI_2 clockwise:YES];
    [p addLineToPoint:CGPointMake(x0 + left, y1)];
    if (left > 0) [p addArcWithCenter:CGPointMake(x0 + left, y1 - left) radius:left startAngle:M_PI_2 endAngle:M_PI clockwise:YES];
    [p addLineToPoint:CGPointMake(x0, y0 + left)];
    if (left > 0) [p addArcWithCenter:CGPointMake(x0 + left, y0 + left) radius:left startAngle:M_PI endAngle:1.5 * M_PI clockwise:YES];
    [p closePath];
    return p;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        _off = [CAShapeLayer layer]; _on = [CAShapeLayer layer]; _stop = [CAShapeLayer layer];
        for (CAShapeLayer *l in @[_off, _on, _stop]) [self.layer addSublayer:l];
        _handle = [UIView new];
        _handle.userInteractionEnabled = NO;
        [self addSubview:_handle];
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitAdjustable;
        self.accessibilityLabel = CLDL(@"Перемотка");
    }
    return self;
}
- (void)setProgress:(double)p {
    if (!isfinite(p)) p = 0;
    p = MAX(0, MIN(1, p));
    if (_dragging) return;
    if (CACurrentMediaTime() - _seekAt < 0.8 && fabs(p - _seekTo) > 0.02) return;
    _progress = p;
    if (fabs(_shown - p) > 0.0004) [self glide];
}
- (void)glide {
    if (_link || !self.window) { if (!self.window) { _shown = _progress; [self setNeedsLayout]; } return; }
    _stepAt = 0;
    _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(step:)];
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}
// the handle eases to where the player is (0.12 s); a jump (another track, a seek) is taken at once
- (void)step:(CADisplayLink *)l {
    CFTimeInterval now = l.timestamp, dt = _stepAt > 0 ? MIN(0.1, now - _stepAt) : 1.0 / 60;
    _stepAt = now;
    double d = _progress - _shown;
    _shown = fabs(d) > 0.08 || _dragging ? _progress : _shown + d * (1 - exp(-dt / 0.12));
    if (fabs(_progress - _shown) < 0.0004) { _shown = _progress; [_link invalidate]; _link = nil; }
    [self setNeedsLayout];
}
- (void)didMoveToWindow { [super didMoveToWindow]; if (!self.window) { [_link invalidate]; _link = nil; } }
- (double)fractionAt:(CGPoint)p { return MAX(0, MIN(1, (p.x - 2) / MAX(1, self.bounds.size.width - 4))); }
- (BOOL)beginTrackingWithTouch:(UITouch *)t withEvent:(UIEvent *)e {
    _dragging = YES;
    _progress = _shown = [self fractionAt:[t locationInView:self]];
    [[UISelectionFeedbackGenerator new] selectionChanged];
    CLDSpring(kSpringFast, ^{ [self setNeedsLayout]; [self layoutIfNeeded]; });
    return YES;
}
- (BOOL)continueTrackingWithTouch:(UITouch *)t withEvent:(UIEvent *)e {
    _progress = _shown = [self fractionAt:[t locationInView:self]];
    [self setNeedsLayout];
    return YES;
}
- (void)finish {
    _dragging = NO;
    _seekAt = CACurrentMediaTime(); _seekTo = _progress;
    if (self.onSeek) self.onSeek(_progress);
    CLDSpring(kSpringFast, ^{ [self setNeedsLayout]; [self layoutIfNeeded]; });
}
- (void)endTrackingWithTouch:(UITouch *)t withEvent:(UIEvent *)e { if (t) _progress = _shown = [self fractionAt:[t locationInView:self]]; [self finish]; }
- (void)cancelTrackingWithEvent:(UIEvent *)e { [self finish]; }
- (NSString *)accessibilityValue { return self.valueText ? self.valueText(_progress) : [NSString stringWithFormat:@"%d%%", (int)round(_progress * 100)]; }
- (void)nudge:(double)by {
    _seekAt = CACurrentMediaTime(); _progress = _shown = _seekTo = MAX(0, MIN(1, _progress + by));
    if (self.onSeek) self.onSeek(_progress);
    [self setNeedsLayout];
}
- (void)accessibilityIncrement { [self nudge:0.05]; }
- (void)accessibilityDecrement { [self nudge:-0.05]; }
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width, mid = self.bounds.size.height / 2, th = 16, hw = _dragging ? 2 : 4, gap = 6;
    CGFloat hx = 2 + (W - 4) * _shown;
    UIColor *on = self.active ?: CLDTheme.shared.accentBright, *off = self.inactive ?: [on colorWithAlphaComponent:0.25];
    CGRect onR = CGRectMake(0, mid - th / 2, MAX(0, hx - hw / 2 - gap), th);
    CGRect offR = CGRectMake(hx + hw / 2 + gap, mid - th / 2, MAX(0, W - (hx + hw / 2 + gap)), th);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _on.path = onR.size.width >= 2 ? CLDTrackPath(onR, 8, 2).CGPath : nil;
    _off.path = offR.size.width >= 2 ? CLDTrackPath(offR, 2, 8).CGPath : nil;
    _stop.path = offR.size.width >= 14 ? [UIBezierPath bezierPathWithOvalInRect:CGRectMake(W - 8 - 2, mid - 2, 4, 4)].CGPath : nil;
    _on.fillColor = on.CGColor; _off.fillColor = off.CGColor; _stop.fillColor = on.CGColor;
    [CATransaction commit];
    _handle.backgroundColor = on;
    _handle.frame = CGRectMake(hx - hw / 2, mid - 22, hw, 44);
    _handle.layer.cornerRadius = hw / 2;
}
@end

// An M3 Expressive button: an icon (and maybe a word) on a shape that tells its state. Radii below 0 mean «fully round».
@interface CLDExpButton : UIControl
@property (nonatomic) CGFloat roundRadius, squareRadius, pressedRadius;
@property (nonatomic) BOOL on;                 // a toggle that is on: the square shape and the «on» colours
@property (nonatomic) CGFloat innerLeft, innerRight;   // 18.12: a segment's inner corners (0 = as the others); fully round when on
@property (nonatomic, strong) UIColor *fill, *ink, *onFill, *onInk;
@property (nonatomic, strong, readonly) UIImageView *icon;
@property (nonatomic, strong, readonly) UILabel *word;
@property (nonatomic, copy) void (^onPress)(CLDExpButton *b, BOOL down);
@property (nonatomic) BOOL busy;   // an indicator stands in the icon's place
- (void)setSymbol:(NSString *)name size:(CGFloat)size;
- (void)setOn:(BOOL)on animated:(BOOL)animated;
- (void)paint;
@end
@implementation CLDExpButton {
    UIView *_state;
    NSString *_symbol;
    CLDPlayMorph *_sign;   // 23.12: play and pause are one shape that turns into the other
    CGFloat _signSize;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        _roundRadius = -1; _squareRadius = 12; _pressedRadius = 8;
        self.clipsToBounds = YES;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        _state = [UIView new];
        _state.userInteractionEnabled = NO;
        _state.alpha = 0;
        [self addSubview:_state];
        _icon = [UIImageView new];
        _icon.contentMode = UIViewContentModeCenter;
        _icon.userInteractionEnabled = NO;
        [self addSubview:_icon];
        _word = [UILabel new];
        _word.font = [CLDTheme.shared bodyFontOfSize:15 weight:UIFontWeightSemibold];
        _word.userInteractionEnabled = NO;
        [self addSubview:_word];
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton;
    }
    return self;
}
- (void)setSymbol:(NSString *)name size:(CGFloat)size {
    if ([name isEqualToString:_symbol ?: @""] && _icon.image) return;
    _symbol = name;
    BOOL pause = [name isEqualToString:@"pause.fill"], play = [name isEqualToString:@"play.fill"];
    if (play || pause) {
        if (!_sign) { _sign = [CLDPlayMorph new]; _sign.color = _icon.tintColor; _sign.alpha = _busy ? 0 : 1; [self addSubview:_sign]; }
        _signSize = round(size * 1.45);
        [_sign setPlaying:pause animated:!_sign.hidden];
    }
    _sign.hidden = !(play || pause);
    _icon.hidden = play || pause;
    _icon.image = [UIImage systemImageNamed:name withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:size weight:UIImageSymbolWeightSemibold]];
    [self setNeedsLayout];
}
- (void)setBusy:(BOOL)busy { _busy = busy; _icon.alpha = _sign.alpha = busy ? 0 : 1; }
- (CGFloat)radiusNow {
    CGFloat r = self.highlighted ? _pressedRadius : _on ? _squareRadius : _roundRadius;
    return r < 0 ? self.bounds.size.height / 2 : MIN(r, self.bounds.size.height / 2);
}
- (void)paint {
    UIColor *ink = _on && _onInk ? _onInk : _ink ?: UIColor.whiteColor;
    self.backgroundColor = _on && _onFill ? _onFill : _fill ?: UIColor.clearColor;
    _icon.tintColor = ink;
    _sign.color = ink;
    _word.textColor = ink;
    _state.backgroundColor = [ink colorWithAlphaComponent:0.12];
    _state.alpha = self.highlighted ? 1 : 0;
    [self shapeCorners];
    if (_onFill) self.accessibilityTraits = UIAccessibilityTraitButton | (_on ? UIAccessibilityTraitSelected : 0);   // a toggle
}
// 18.12 (the reference's segments, photos 04–06): outer corners 20, the inner ones 6, the chosen segment round all over
- (void)shapeCorners {
    CGFloat r = [self radiusNow];
    if ((_innerLeft <= 0 && _innerRight <= 0) || _on || self.bounds.size.width < 1) {
        self.layer.mask = nil;
        self.layer.cornerRadius = r;
        return;
    }
    self.layer.cornerRadius = 0;
    CGRect b = self.bounds;
    CGFloat tl = _innerLeft > 0 ? _innerLeft : r, bl = tl, tr = _innerRight > 0 ? _innerRight : r, br = tr;
    UIBezierPath *pth = [UIBezierPath bezierPath];
    [pth moveToPoint:CGPointMake(tl, 0)];
    [pth addLineToPoint:CGPointMake(b.size.width - tr, 0)];
    [pth addArcWithCenter:CGPointMake(b.size.width - tr, tr) radius:tr startAngle:-M_PI_2 endAngle:0 clockwise:YES];
    [pth addLineToPoint:CGPointMake(b.size.width, b.size.height - br)];
    [pth addArcWithCenter:CGPointMake(b.size.width - br, b.size.height - br) radius:br startAngle:0 endAngle:M_PI_2 clockwise:YES];
    [pth addLineToPoint:CGPointMake(bl, b.size.height)];
    [pth addArcWithCenter:CGPointMake(bl, b.size.height - bl) radius:bl startAngle:M_PI_2 endAngle:M_PI clockwise:YES];
    [pth addLineToPoint:CGPointMake(0, tl)];
    [pth addArcWithCenter:CGPointMake(tl, tl) radius:tl startAngle:M_PI endAngle:M_PI * 1.5 clockwise:YES];
    CAShapeLayer *m = [self.layer.mask isKindOfClass:CAShapeLayer.class] ? (CAShapeLayer *)self.layer.mask : [CAShapeLayer layer];
    m.frame = b;
    m.path = pth.CGPath;
    self.layer.mask = m;
}
- (void)setOn:(BOOL)on { [self setOn:on animated:NO]; }
- (void)setOn:(BOOL)on animated:(BOOL)animated {
    if (on == _on && self.backgroundColor) return;
    _on = on;
    if (animated && self.window) CLDSpring(kSpringDefault, ^{ [self paint]; });
    else [self paint];
}
- (void)setHighlighted:(BOOL)h {
    BOOL was = self.highlighted;
    [super setHighlighted:h];
    if (was == h) return;
    CLDSpringRatio(h ? 520 : 380, h ? 0.85 : 0.6, ^{ [self paint]; });
    if (self.onPress) self.onPress(self, h);
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect b = self.bounds;
    _state.frame = b;
    [self shapeCorners];
    if (_word.text.length) {
        CGSize is = _icon.image ? _icon.image.size : CGSizeZero, ws = [_word sizeThatFits:CGSizeMake(b.size.width, b.size.height)];
        CGFloat g = is.width > 0 ? 8 : 0, w = MIN(b.size.width - 16, is.width + g + ws.width), x = (b.size.width - w) / 2;
        _icon.frame = CGRectMake(x, 0, is.width, b.size.height);
        _word.frame = CGRectMake(x + is.width + g, 0, MAX(0, w - is.width - g), b.size.height);
    } else _icon.frame = b;
    _sign.bounds = CGRectMake(0, 0, _signSize, _signSize);
    _sign.center = CGPointMake(CGRectGetMidX(_icon.frame), CGRectGetMidY(_icon.frame));
}
@end

// M3 Expressive's standard button group: the buttons side by side, the pressed one 15 % wider, the room taken from its
// neighbours, on the fast spatial spring.
@interface CLDButtonGroup : NSObject
@property (nonatomic, copy) NSArray<CLDExpButton *> *items;
@property (nonatomic, copy) NSArray<NSNumber *> *weights;
@property (nonatomic) CGFloat space;
@property (nonatomic) CGRect frame;
@property (nonatomic) NSInteger pressed;
- (void)layoutAnimated:(BOOL)animated;
@end
@implementation CLDButtonGroup
- (instancetype)init { if ((self = [super init])) { _pressed = -1; _space = 8; } return self; }
- (void)setItems:(NSArray<CLDExpButton *> *)items {
    _items = [items copy];
    __weak CLDButtonGroup *ws = self;
    for (CLDExpButton *b in _items) b.onPress = ^(CLDExpButton *btn, BOOL down) {
        CLDButtonGroup *s = ws;
        if (!s) return;
        NSInteger i = (NSInteger)[s.items indexOfObject:btn];
        if (down) s.pressed = i; else if (s.pressed == i) s.pressed = -1;
        [s layoutAnimated:YES];
    };
}
- (void)layoutAnimated:(BOOL)animated {
    NSUInteger n = _items.count;
    if (!n || _frame.size.width < 10) return;
    CGFloat total = _frame.size.width - _space * (n - 1), sum = 0;
    for (NSUInteger i = 0; i < n; i++) sum += i < _weights.count ? _weights[i].doubleValue : 1;
    struct { CGFloat v[8]; } ws = {{0}};   // a block cannot take a C array, but it can take a struct holding one
    CGFloat *w = ws.v;
    for (NSUInteger i = 0; i < n && i < 8; i++) w[i] = total * (i < _weights.count ? _weights[i].doubleValue : 1) / MAX(0.001, sum);
    if (_pressed >= 0 && _pressed < (NSInteger)n && n > 1) {
        CGFloat grow = w[_pressed] * 0.15;
        int nb = (_pressed > 0) + (_pressed + 1 < (NSInteger)n);
        w[_pressed] += grow;
        if (_pressed > 0) w[_pressed - 1] -= grow / nb;
        if (_pressed + 1 < (NSInteger)n) w[_pressed + 1] -= grow / nb;
    }
    void (^place)(void) = ^{
        CGFloat x = CGRectGetMinX(self->_frame);
        for (NSUInteger i = 0; i < n && i < 8; i++) {
            self->_items[i].frame = CGRectMake(round(x), CGRectGetMinY(self->_frame), round(ws.v[i]), self->_frame.size.height);
            [self->_items[i] layoutIfNeeded];
            x += ws.v[i] + self->_space;
        }
    };
    if (animated) CLDSpringRatio(_pressed >= 0 ? 520 : 380, _pressed >= 0 ? 0.85 : 0.6, place); else [UIView performWithoutAnimation:place];
}
@end

#pragma mark - the whole-screen player (2.1.87: the reference's, owner's photo 6)

BOOL CLDMusicLiked(NSDictionary *t);                                    // CLDMusicHub.m
void CLDMusicToggleLike(NSDictionary *t, UIViewController *host);
void CLDMusicProfileTrackSheet(UIViewController *host, NSDictionary *track);
void CLDMusicPutOnProfile(UIViewController *host, NSDictionary *track);

// The words of a song from LRCLIB (lrclib.net, an open database of lyrics with a public API): timed lines when it has
// them, plain text otherwise. «original sound» and the like are not looked up.
static NSMutableDictionary<NSString *, id> *gLyrics;   // key → @{lines, plain} or NSNull (none)
static NSString *CLDLyricsEnc(NSString *s) { return [s stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLQueryAllowedCharacterSet.mutableCopy] ?: @""; }
static NSArray<NSDictionary *> *CLDLyricsLines(NSString *lrc) {
    NSMutableArray *out = [NSMutableArray array];
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"^\\[(\\d+):(\\d+(?:\\.\\d+)?)\\]\\s*(.*)$" options:0 error:nil];
    for (NSString *line in [lrc componentsSeparatedByString:@"\n"]) {
        NSTextCheckingResult *m = [re firstMatchInString:line options:0 range:NSMakeRange(0, line.length)];
        if (!m) continue;
        double t = [[line substringWithRange:[m rangeAtIndex:1]] doubleValue] * 60 + [[line substringWithRange:[m rangeAtIndex:2]] doubleValue];
        NSString *words = [[line substringWithRange:[m rangeAtIndex:3]] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        [out addObject:@{ @"t": @(t), @"w": words.length ? words : @"♪" }];
    }
    return out;
}
static void CLDLyricsFor(NSDictionary *track, double dur, void (^done)(NSArray<NSDictionary *> *lines, NSString *plain)) {
    NSString *title = [track[@"title"] isKindOfClass:NSString.class] ? track[@"title"] : @"";
    NSString *artist = [track[@"artist"] isKindOfClass:NSString.class] ? track[@"artist"] : @"";
    NSString *low = title.lowercaseString;
    if (!title.length || [low containsString:@"original sound"] || [low containsString:@"оригинальный звук"]) { done(nil, nil); return; }
    NSString *key = CLDMusicTrackKey(track);
    if (!gLyrics) gLyrics = [NSMutableDictionary dictionary];
    id had = gLyrics[key];
    if (had) { done([had isKindOfClass:NSDictionary.class] ? had[@"lines"] : nil, [had isKindOfClass:NSDictionary.class] ? had[@"plain"] : nil); return; }
    NSString *q = artist.length ? [NSString stringWithFormat:@"track_name=%@&artist_name=%@", CLDLyricsEnc(title), CLDLyricsEnc(artist)]
                                : [@"q=" stringByAppendingString:CLDLyricsEnc(title)];
    NSString *url = artist.length ? [NSString stringWithFormat:@"https://lrclib.net/api/get?%@%@", q, dur > 0 ? [NSString stringWithFormat:@"&duration=%d", (int)dur] : @""]
                                  : [@"https://lrclib.net/api/search?" stringByAppendingString:q];
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:url]];
    [r setValue:[NSString stringWithFormat:@"SkyTok/%@ (https://skytok.site)", CLDVersionString()] forHTTPHeaderField:@"User-Agent"];
    r.timeoutInterval = 15;
    void (^take)(id) = ^(id j) {
        NSDictionary *o = [j isKindOfClass:NSArray.class] ? [j firstObject] : j;
        NSString *synced = [o isKindOfClass:NSDictionary.class] && [o[@"syncedLyrics"] isKindOfClass:NSString.class] ? o[@"syncedLyrics"] : nil;
        NSString *plain = [o isKindOfClass:NSDictionary.class] && [o[@"plainLyrics"] isKindOfClass:NSString.class] ? o[@"plainLyrics"] : nil;
        NSArray *lines = synced.length ? CLDLyricsLines(synced) : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            gLyrics[key] = lines.count || plain.length ? @{ @"lines": lines ?: @[], @"plain": plain ?: @"" } : (id)NSNull.null;
            done(lines.count ? lines : nil, plain.length ? plain : nil);
        });
    };
    [[NSURLSession.sharedSession dataTaskWithRequest:r completionHandler:^(NSData *d, NSURLResponse *resp, __unused NSError *e) {
        NSInteger code = [resp isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        id j = d && code == 200 ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        if (j || !artist.length) { take(j); return; }
        // no exact match: the search by both names
        NSString *u2 = [NSString stringWithFormat:@"https://lrclib.net/api/search?q=%@", CLDLyricsEnc([NSString stringWithFormat:@"%@ %@", artist, title])];
        NSMutableURLRequest *r2 = [r mutableCopy];
        r2.URL = [NSURL URLWithString:u2];
        [[NSURLSession.sharedSession dataTaskWithRequest:r2 completionHandler:^(NSData *d2, NSURLResponse *resp2, __unused NSError *e2) {
            NSInteger c2 = [resp2 isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp2).statusCode : 0;
            take(d2 && c2 == 200 ? [NSJSONSerialization JSONObjectWithData:d2 options:0 error:nil] : nil);
        }] resume];
    }] resume];
}

NSString *CLDMusicSourceName(NSDictionary *t) {
    NSString *src = [t[@"src"] isKindOfClass:NSString.class] ? t[@"src"] : @"";
    if ([src isEqualToString:@"sc"] || [t[@"sc"] isKindOfClass:NSString.class]) return @"SoundCloud";
    if ([src isEqualToString:@"tt"]) return @"TikTok";
    if ([src isEqualToString:@"yt"] || [t[@"yt"] isKindOfClass:NSString.class]) return @"YouTube Music";
    if ([src isEqualToString:@"file"]) return CLDL(@"Файл");
    return nil;
}

// 2.1.127 (owner 10.12: «в плеере должно быть имя автора, в авторстве»): the author of a track — its artist, or the account
// it came from — on the player, the lock screen and the Dynamic Island (they said «SkyTok» or nothing when a track had no
// artist written)
NSString *CLDMusicAuthor(NSDictionary *t) {
    for (NSString *k in @[@"artist", @"author", @"authorName", @"user", @"username", @"uploader", @"channel", @"owner"]) {
        NSString *v = [t[k] isKindOfClass:NSString.class] ? [t[k] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet] : nil;
        if (v.length) return v;
    }
    // 18.12 (owner, Saved 326216: «вместо моего ника должен стоять автор песни»): a track with no artist written showed the
    // profile's nick. Its title's «Artist - Title» gives the author, else the place it came from; the nick only for a file.
    NSString *title = [t[@"title"] isKindOfClass:NSString.class] ? t[@"title"] : @"";
    for (NSString *sep in @[@" - ", @" — ", @" – "]) {
        NSRange r = [title rangeOfString:sep];
        if (r.location != NSNotFound && r.location > 0 && r.location < 60) return [title substringToIndex:r.location];
    }
    NSString *src = CLDMusicSourceName(t);
    if (src.length && ![src isEqualToString:CLDL(@"Файл")]) return src;
    NSString *nick = CLDMusicEngine.shared.nick;
    return nick.length ? [@"@" stringByAppendingString:nick] : nil;
}
// 2.1.127 (owner 10.12: «шрифт должен быть тот, который в TikTok стоит»): the player's text in the face TikTok draws with —
// the mod's chosen font when there is one, otherwise TikTok's own family, not the menu's rounded system face
static UIFont *CLDTTFont(CGFloat size, UIFontWeight weight) {
    UIFont *mod = CLDModFont(size, weight);
    if (mod) return mod;
    static NSString *family;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSArray *names = UIFont.familyNames;
        for (NSString *want in @[@"TikTok Sans", @"TikTokSans", @"TikTok Display", @"TikTokDisplay", @"TikTok Text", @"TikTokText"])
            for (NSString *f in names) if (!family && [f.lowercaseString isEqualToString:want.lowercaseString]) family = f;
        if (!family) for (NSString *f in names) if (!family && [f.lowercaseString containsString:@"tiktok"]) family = f;
        CLDLog(@"music player: font family %@", family ?: @"system (TikTok's not found)");
    });
    if (family) {
        UIFontDescriptor *d = [UIFontDescriptor fontDescriptorWithFontAttributes:@{
            UIFontDescriptorFamilyAttribute: family, UIFontDescriptorTraitsAttribute: @{ UIFontWeightTrait: @(weight) } }];
        UIFont *f = [UIFont fontWithDescriptor:d size:size];
        if ([f.familyName isEqualToString:family]) return f;
    }
    return [UIFont systemFontOfSize:size weight:weight];
}

UIFont *CLDMusicFont(CGFloat size, UIFontWeight weight) { return CLDTTFont(size, weight); }

// CLDShapeSpinner: the interface is in CLDPlayMorph.h, the profile's capsule shows it too
static CGFloat CLDSpinRadius(int k, double a) {
    switch (k) {
        case 0: return 0.78 + 0.22 * pow(fabs(cos(a * 4)), 3);
        case 1: return 0.86 + 0.14 * cos(a * 6);
        case 2: return 0.84 + 0.16 * cos(a * 4);
        case 3: return 0.82 + 0.18 * cos(a * 8);
        case 4: return 0.9 + 0.1 * cos(a * 3);
        case 5: return 0.8 + 0.2 * pow(fabs(sin(a * 5)), 2);
        default: return 0.88 + 0.12 * cos(a * 10);
    }
}
@implementation CLDShapeSpinner {
    CAShapeLayer *_shape;
    CADisplayLink *_link;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        _shape = [CAShapeLayer layer];
        [self.layer addSublayer:_shape];
        self.userInteractionEnabled = NO;
    }
    return self;
}
- (void)didMoveToWindow { [super didMoveToWindow]; [self run]; }
- (void)setHidden:(BOOL)hidden { [super setHidden:hidden]; [self run]; }
- (void)layoutSubviews { [super layoutSubviews]; [self tick]; }
- (void)run {
    BOOL want = self.window && !self.hidden;
    if (want && !_link) {
        _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick)];
        [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    } else if (!want && _link) { [_link invalidate]; _link = nil; }
}
- (void)tick {
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    if (w <= 0 || h <= 0) return;
    double now = CACurrentMediaTime() * 1000, along = fmod(now, 650.0 * 7) / 650.0;
    int from = (int)along, to = (from + 1) % 7;
    double t = along - from;
    double eased = t <= 0 ? 0 : t >= 1 ? 1 : 1 - pow(1 - t, 3) * cos(t * M_PI * 1.5);
    double turn = (fmod(floor(now / 650.0), 360) + eased) * 50 * M_PI / 180;
    CGFloat size = MIN(w, h) * 0.46;
    UIBezierPath *p = [UIBezierPath bezierPath];
    for (int i = 0; i < 96; i++) {
        double a = 2 * M_PI * i / 96;
        CGFloat one = CLDSpinRadius(from, a), r = (one + (CLDSpinRadius(to, a) - one) * eased) * size;
        CGPoint pt = CGPointMake(w / 2 + r * cos(a + turn), h / 2 + r * sin(a + turn));
        if (i == 0) [p moveToPoint:pt]; else [p addLineToPoint:pt];
    }
    [p closePath];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _shape.frame = self.bounds;
    _shape.path = p.CGPath;
    _shape.fillColor = (self.color ?: UIColor.whiteColor).CGColor;
    [CATransaction commit];
}
- (void)dealloc { [_link invalidate]; }
@end

// 22.12 (the reference's TuneParts.Scheme and TuneScreen.soften): the full player's colours, dark (base #121212) or light
// (#FAFAFA) as TikTok is. The roles come from the seed's hue (its saturation at most 0.8); the background runs from the
// softened cover colour into the base.
static UIColor *CLDHexColor(uint32_t v) { return [UIColor colorWithRed:((v >> 16) & 0xFF) / 255.0 green:((v >> 8) & 0xFF) / 255.0 blue:(v & 0xFF) / 255.0 alpha:1]; }
static UIColor *CLDSoften(UIColor *c, UIColor *base, BOOL dark) {
    CGFloat h = 0, s = 0, b = 0, a = 1;
    [c getHue:&h saturation:&s brightness:&b alpha:&a];
    UIColor *strong = dark ? CLDHSL(h, MIN(s, 0.65), 0.3) : CLDHSL(h, MIN(s, 0.6), 0.8);
    return CLDBlend(base, strong, dark ? 0.85 : 0.75);
}
static CLDPlayerTones *CLDSchemeOf(UIColor *seed, UIColor *bg, UIColor *base, BOOL dark) {
    CGFloat h = 0, sv = 0, bv = 0, a = 1;
    if (![seed getHue:&h saturation:&sv brightness:&bv alpha:&a]) sv = 0;
    CGFloat s = MIN(sv, 0.8);
    CLDPlayerTones *t = [CLDPlayerTones new];
    UIColor *text = CLDHexColor(dark ? 0xF1F1F1 : 0x161616), *container, *onContainer;
    if (dark) {
        t.primary = CLDHSL(h, s, 0.78); t.onPrimary = CLDHSL(h, s * 0.9, 0.16);
        container = CLDHSL(h, s * 0.55, 0.28); onContainer = CLDHSL(h, s * 0.5, 0.9);
    } else {
        t.primary = CLDHSL(h, s, 0.38); t.onPrimary = UIColor.whiteColor;
        container = CLDHSL(h, s * 0.6, 0.86); onContainer = CLDHSL(h, s * 0.6, 0.14);
    }
    t.surface = base;
    t.bgTop = bg;
    t.onSurface = text;
    t.onSurfaceVariant = CLDHexColor(dark ? 0xB5B5B5 : 0x5A5A5A);
    t.primaryContainer = t.secondaryContainer = container;
    t.onPrimaryContainer = t.onSecondaryContainer = onContainer;
    t.surfaceHigh = [text colorWithAlphaComponent:0.08];
    t.segment = [text colorWithAlphaComponent:dark ? 0.1 : 0.07];
    t.track = CLDBlend(bg, t.primary, dark ? 0.26 : 0.22);
    return t;
}

// 22.12 (the reference's TuneLyrics.romanize): the words in Latin letters — Japanese by its readings (the system's Japanese
// word tokenizer), Korean and Chinese by the system transliteration; empty for a line that needs none
static BOOL CLDNeedsLatin(NSString *s) {
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        if ((c >= 0x3040 && c <= 0x30FF) || (c >= 0x4E00 && c <= 0x9FFF) || (c >= 0xAC00 && c <= 0xD7AF) || (c >= 0x1100 && c <= 0x11FF) ||
            (c >= 0x3130 && c <= 0x318F)) return YES;
    }
    return NO;
}
static BOOL CLDHasKana(NSString *s) {
    for (NSUInteger i = 0; i < s.length; i++) { unichar c = [s characterAtIndex:i]; if (c >= 0x3040 && c <= 0x30FF) return YES; }
    return NO;
}
static NSString *CLDLatinLine(NSString *s, BOOL japanese) {
    if (!CLDNeedsLatin(s)) return @"";
    NSMutableString *m;
    if (japanese) {
        CFLocaleRef loc = CFLocaleCreate(NULL, CFSTR("ja"));
        CFStringTokenizerRef tok = CFStringTokenizerCreate(NULL, (__bridge CFStringRef)s, CFRangeMake(0, (CFIndex)s.length), kCFStringTokenizerUnitWordBoundary, loc);
        NSMutableArray *parts = [NSMutableArray array];
        while (CFStringTokenizerAdvanceToNextToken(tok) != kCFStringTokenizerTokenNone) {
            CFRange r = CFStringTokenizerGetCurrentTokenRange(tok);
            NSString *piece = [s substringWithRange:NSMakeRange((NSUInteger)r.location, (NSUInteger)r.length)];
            CFTypeRef lat = CFStringTokenizerCopyCurrentTokenAttribute(tok, kCFStringTokenizerAttributeLatinTranscription);
            NSString *one = lat ? (__bridge_transfer NSString *)lat : piece;
            one = [one stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
            if (one.length) [parts addObject:one];
        }
        CFRelease(tok);
        if (loc) CFRelease(loc);
        m = [[parts componentsJoinedByString:@" "] mutableCopy];
    } else {
        m = [s mutableCopy];
        CFStringTransform((__bridge CFMutableStringRef)m, NULL, kCFStringTransformToLatin, false);
    }
    CFStringTransform((__bridge CFMutableStringRef)m, NULL, kCFStringTransformStripCombiningMarks, false);
    return [m isEqualToString:s] ? @"" : m;
}
static NSArray<NSString *> *CLDLatinLines(NSArray<NSString *> *lines) {
    BOOL japanese = NO;
    for (NSString *l in lines) if (CLDHasKana(l)) { japanese = YES; break; }
    NSMutableArray *out = [NSMutableArray arrayWithCapacity:lines.count];
    for (NSString *l in lines) [out addObject:CLDLatinLine(l, japanese)];
    return out;
}

// 22.12 (the reference's TuneLyrics.translate): the words in the mod's language, line by line, through Google's public
// translation endpoint — the same lines once, in batches of up to 25 lines / 1200 characters
static NSMutableDictionary<NSString *, NSArray<NSString *> *> *gLyricsTr;
static NSString *CLDQueryEnc(NSString *s) {
    NSMutableCharacterSet *ok = [NSMutableCharacterSet alphanumericCharacterSet];
    [ok addCharactersInString:@"-._~"];
    return [s stringByAddingPercentEncodingWithAllowedCharacters:ok] ?: @"";
}
static NSArray<NSString *> *CLDTranslateBatch(NSArray<NSString *> *part, NSString *to) {
    NSString *url = [NSString stringWithFormat:@"https://translate.googleapis.com/translate_a/single?client=gtx&sl=auto&tl=%@&dt=t&q=%@",
                     CLDQueryEnc(to), CLDQueryEnc([part componentsJoinedByString:@"\n"])];
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:url]];
    r.timeoutInterval = 20;
    __block NSData *data = nil;
    __block NSInteger code = 0;
    dispatch_semaphore_t sem = dispatch_semaphore_create(0);
    [[NSURLSession.sharedSession dataTaskWithRequest:r completionHandler:^(NSData *d, NSURLResponse *resp, __unused NSError *e) {
        data = d;
        code = [resp isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        dispatch_semaphore_signal(sem);
    }] resume];
    if (dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(25 * NSEC_PER_SEC))) != 0 || code != 200 || !data) return nil;
    id j = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![j isKindOfClass:NSArray.class] || ![[j firstObject] isKindOfClass:NSArray.class]) return nil;
    NSMutableString *all = [NSMutableString string];
    for (id seg in [j firstObject]) if ([seg isKindOfClass:NSArray.class] && [seg count] && [seg[0] isKindOfClass:NSString.class]) [all appendString:seg[0]];
    NSMutableArray *out = [[all componentsSeparatedByString:@"\n"] mutableCopy];
    while (out.count > part.count && ![[out.lastObject stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet] length]) [out removeLastObject];
    return out.count == part.count ? out : nil;
}
static void CLDLyricsTranslate(NSString *key, NSArray<NSString *> *lines, NSString *to, void (^done)(NSArray<NSString *> *out)) {
    if (!gLyricsTr) gLyricsTr = [NSMutableDictionary dictionary];
    NSString *ck = [NSString stringWithFormat:@"%@|%@", key ?: @"", to];
    if (gLyricsTr[ck]) { done(gLyricsTr[ck]); return; }
    NSMutableArray<NSString *> *src = [NSMutableArray array];
    NSMutableDictionary<NSString *, NSNumber *> *at = [NSMutableDictionary dictionary];
    for (NSString *l in lines) {
        NSString *x = [l stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (!x.length || at[x] || [x rangeOfCharacterFromSet:NSCharacterSet.letterCharacterSet].location == NSNotFound) continue;
        at[x] = @(src.count);
        [src addObject:x];
    }
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSMutableArray<NSString *> *got = [NSMutableArray arrayWithCapacity:src.count];
        NSUInteger from = 0;
        BOOL ok = YES;
        while (ok && from < src.count) {
            NSUInteger end = from, chars = 0;
            while (end < src.count && end - from < 25 && (end == from || chars + src[end].length <= 1200)) { chars += src[end].length; end++; }
            NSArray *part = CLDTranslateBatch([src subarrayWithRange:NSMakeRange(from, end - from)], to);
            if (!part) ok = NO; else [got addObjectsFromArray:part];
            from = end;
        }
        NSMutableArray *result = nil;
        if (ok) {
            result = [NSMutableArray arrayWithCapacity:lines.count];
            for (NSString *l in lines) {
                NSString *x = [l stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
                NSNumber *n = at[x];
                NSString *one = n && n.unsignedIntegerValue < got.count ? [got[n.unsignedIntegerValue] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet] : @"";
                if ([one caseInsensitiveCompare:x] == NSOrderedSame) one = @"";
                [result addObject:one];
            }
        } else CLDLog(@"music: the words were not translated to %@", to);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (result) gLyricsTr[ck] = result;
            done(result);
        });
    });
}
static CGFloat CLDTextHeight(NSString *text, UIFont *font, CGFloat width, CGFloat spacing) {
    if (!text.length) return 0;
    NSMutableParagraphStyle *ps = [NSMutableParagraphStyle new];
    ps.lineSpacing = spacing;
    CGRect r = [text boundingRectWithSize:CGSizeMake(MAX(10, width), 2000) options:NSStringDrawingUsesLineFragmentOrigin
                               attributes:@{ NSFontAttributeName: font, NSParagraphStyleAttributeName: ps } context:nil];
    return ceil(r.size.height);
}

@interface CLDMusicFullVC : UIViewController <UITableViewDataSource, UITableViewDelegate>
@end
@implementation CLDMusicFullVC {
    CAGradientLayer *_bg;
    UIImageView *_cover;
    UILabel *_caption, *_source, *_title, *_artist, *_t1, *_t2, *_note;
    CLDExpButton *_close, *_ambient, *_share, *_like, *_profile, *_shuffle, *_repeat, *_prev, *_play, *_next, *_lyricsSeg, *_queueSeg;
    CLDButtonGroup *_controls, *_tabs;
    CLDWaveBar *_bar;             // 2.1.134: the wavy bar (photo 320563; was the standard slider of 2.1.123)
    UIView *_titleClip, *_marquee;   // 2.1.134: a long title runs along
    UILabel *_title2;
    UILabel *_modeTitle;          // 18.12: «Текст» / «Очередь» over the middle (photos 05, 06)
    UIActivityIndicatorView *_spin;   // 18.12: the words being looked for
    BOOL _lyricsDone;
    CFTimeInterval _userScrollAt;
    NSString *_marqueeSig, *_glowSig;
    UIView *_glowHolder;          // 2.1.134: the cover's glow (its level: on/off and the words/queue dimming)
    NSInteger _shownIndex;        // 21.12 (Saved 332853): the queue place last drawn — which side a new track comes from
    UIImageView *_glow;           // the breathing picture inside
    UITableView *_list;           // the queue or the words, in the cover's place
    NSInteger _mode;              // 0 cover · 1 words · 2 queue
    NSString *_coverKey, *_lyricsKey, *_queueShown;
    NSArray<NSDictionary *> *_lines;
    NSString *_plain;
    NSInteger _lineNow;
    UIColor *_seed;
    CLDPlayerTones *_tones;
    int _coverPlaying;            // -1 not known yet
    // 22.12 (Saved 335952: the player «прямо по сурсам» of the reference's TuneScreen)
    BOOL _dark, _appeared, _closing;
    UIPanGestureRecognizer *_pan;   // the sheet follows a finger pulling it down
    CLDShapeSpinner *_playSpin;      // in the play button while the track loads
    UILabel *_lyricsInfo;            // «LRCLIB» / «LRCLIB · без синхронизации» under «Текст»
    CLDExpButton *_romaji, *_translate;
    NSArray<NSDictionary *> *_rows;  // the words' rows: line / gap / label / credit
    NSArray<NSString *> *_words, *_romajiLines, *_trLines;
    BOOL _romajiOn, _translateOn, _translating, _needsLatin, _otherLang;
}
- (UIStatusBarStyle)preferredStatusBarStyle { return _dark ? UIStatusBarStyleLightContent : UIStatusBarStyleDarkContent; }
- (BOOL)ambientOn { id v = [CLDSettings.shared objectForKey:@"music.ambient"]; return !v || [v boolValue]; }
- (CLDExpButton *)button:(NSString *)sym size:(CGFloat)size label:(NSString *)label action:(SEL)a {
    CLDExpButton *b = [CLDExpButton new];
    [b setSymbol:sym size:size];
    b.accessibilityLabel = label;
    [b addTarget:self action:a forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:b];
    return b;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    __unused CLDTheme *t = CLDTheme.shared;
    // 22.12: dark or light as TikTok is (the reference follows the app's skin; it was always dark here)
    _dark = CLDThemeTextIsLight();
    self.overrideUserInterfaceStyle = _dark ? UIUserInterfaceStyleDark : UIUserInterfaceStyleLight;
    id ro = [CLDSettings.shared objectForKey:@"music.romaji"];
    _romajiOn = !ro || [ro boolValue];
    _translateOn = [CLDSettings.shared boolForKey:@"music.translate"];
    _bg = [CAGradientLayer layer];
    [self.view.layer addSublayer:_bg];
    _glowHolder = [UIView new];
    _glowHolder.userInteractionEnabled = NO;
    _glowHolder.alpha = 0;
    [self.view addSubview:_glowHolder];
    _glow = [UIImageView new];
    _glow.contentMode = UIViewContentModeScaleToFill;
    [_glowHolder addSubview:_glow];
    _coverPlaying = -1;
    _shownIndex = NSNotFound;
    // the top bar: close, what plays, the cover's colours, share
    _close = [self button:@"chevron.down" size:20 label:CLDL(@"Свернуть") action:@selector(closeTap)];
    _ambient = [self button:@"sun.max" size:18 label:CLDL(@"Фон из обложки") action:@selector(ambientTap)];
    _share = [self button:@"square.and.arrow.up" size:18 label:CLDL(@"Поделиться") action:@selector(shareTap)];
    _caption = [UILabel new]; _caption.font = CLDTTFont(12, UIFontWeightMedium);
    _source = [UILabel new]; _source.font = CLDTTFont(15, UIFontWeightSemibold);
    for (UILabel *l in @[_caption, _source]) { l.textAlignment = NSTextAlignmentCenter; [self.view addSubview:l]; }
    _caption.text = CLDL(@"Сейчас играет");
    // the cover (extra-large corners); it steps back a little while paused
    _cover = [UIImageView new]; _cover.contentMode = UIViewContentModeScaleAspectFill; _cover.clipsToBounds = YES;
    _cover.layer.cornerRadius = 28; _cover.layer.cornerCurve = kCACornerCurveContinuous;
    [self.view addSubview:_cover];
    _pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(pull:)];
    _pan.delegate = (id<UIGestureRecognizerDelegate>)self;
    [self.view addGestureRecognizer:_pan];
    _list = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _list.backgroundColor = UIColor.clearColor; _list.separatorStyle = UITableViewCellSeparatorStyleNone; _list.dataSource = self; _list.delegate = self;
    _list.showsVerticalScrollIndicator = NO; _list.hidden = YES;
    [self.view addSubview:_list];
    _note = [UILabel new]; _note.font = CLDTTFont(16, UIFontWeightRegular); _note.textAlignment = NSTextAlignmentCenter;
    _note.numberOfLines = 0; _note.hidden = YES;
    [self.view addSubview:_note];
    _modeTitle = [UILabel new]; _modeTitle.font = CLDTTFont(22, UIFontWeightBold); _modeTitle.hidden = YES;
    [self.view addSubview:_modeTitle];
    _lyricsInfo = [UILabel new]; _lyricsInfo.font = CLDTTFont(12, UIFontWeightRegular); _lyricsInfo.hidden = YES;
    [self.view addSubview:_lyricsInfo];
    _spin = [UIActivityIndicatorView new]; _spin.activityIndicatorViewStyle = UIActivityIndicatorViewStyleLarge;
    _spin.hidesWhenStopped = YES;
    [self.view addSubview:_spin];
    // what plays (headline, emphasized) and who, with «to the profile» and the like toggle
    _title = [UILabel new]; _title.font = CLDTTFont(24, UIFontWeightMedium);   // 18.12: 24 medium (photo 04)
    _artist = [UILabel new]; _artist.font = CLDTTFont(16, UIFontWeightMedium);
    _titleClip = [UIView new];
    _titleClip.clipsToBounds = YES;
    _titleClip.userInteractionEnabled = NO;
    [self.view addSubview:_titleClip];
    _marquee = [UIView new];
    [_titleClip addSubview:_marquee];
    _title2 = [UILabel new]; _title2.font = _title.font;
    [_marquee addSubview:_title];
    [_marquee addSubview:_title2];
    [self.view addSubview:_artist];
    _profile = [self button:@"person.crop.circle" size:20 label:CLDL(@"В профиль") action:@selector(profileTap)];
    _like = [self button:@"heart" size:22 label:CLDL(@"Нравится") action:@selector(likeTap)];   // 26 in a 48 zone, no plate
    _bar = [CLDWaveBar new];
    _bar.onSeek = ^(double f) { [CLDMusicEngine.shared seekTo:f]; };
    [self.view addSubview:_bar];
    _t1 = [UILabel new]; _t2 = [UILabel new];
    for (UILabel *l in @[_t1, _t2]) { l.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightMedium]; [self.view addSubview:l]; }
    _t2.textAlignment = NSTextAlignmentRight;
    // 18.12 (photo 04, owner Saved 326216: «исправь иконки перемотки»): five buttons of their own, not one group — previous
    // and next round 60 on a dark tone, play 80: a rounded square (30 %) while it plays, round when paused, 20 % pressed
    _prev = [self button:@"backward.end.fill" size:21 label:CLDL(@"Предыдущий") action:@selector(prev)];
    _play = [self button:@"play.fill" size:27 label:CLDL(@"Играть") action:@selector(toggle)];
    _next = [self button:@"forward.end.fill" size:21 label:CLDL(@"Следующий") action:@selector(next)];
    _play.squareRadius = 24; _play.pressedRadius = 16;
    _playSpin = [CLDShapeSpinner new];
    _playSpin.hidden = YES;
    [_play addSubview:_playSpin];
    _prev.pressedRadius = _next.pressedRadius = 12;
    for (CLDExpButton *x in @[_prev, _play, _next]) x.onPress = ^(CLDExpButton *btn, BOOL down) {   // pressed: down to 0.9
        CLDSpringRatio(down ? 520 : 380, down ? 0.85 : 0.6, ^{ btn.transform = down ? CGAffineTransformMakeScale(0.9, 0.9) : CGAffineTransformIdentity; });
    };
    // the bottom row: shuffle, words / queue, repeat
    _shuffle = [self button:@"arrow.left.arrow.right" size:18 label:CLDL(@"Перемешать") action:@selector(shuffleTap)];
    _repeat = [self button:@"repeat" size:18 label:CLDL(@"Повтор") action:@selector(repeatTap)];
    _lyricsSeg = [self button:@"text.quote" size:15 label:CLDL(@"Текст") action:@selector(lyricsTap)];
    _queueSeg = [self button:@"music.note.list" size:15 label:CLDL(@"Очередь") action:@selector(queueTap)];
    _lyricsSeg.word.text = CLDL(@"Текст"); _queueSeg.word.text = CLDL(@"Очередь");
    _lyricsSeg.hidden = YES;
    _tabs = [CLDButtonGroup new];
    _tabs.space = 2;
    _tabs.items = @[_lyricsSeg, _queueSeg];
    _lyricsSeg.innerRight = 6; _queueSeg.innerLeft = 6;
    // the words' own toggles, at the right of «Текст»: Latin letters and the translation
    _romaji = [self button:@"textformat.abc" size:18 label:CLDL(@"Латиницей") action:@selector(romajiTap)];
    _translate = [self button:@"translate" size:18 label:CLDL(@"Перевод текста") action:@selector(translateTap)];
    _romaji.hidden = _translate.hidden = YES;
    for (CLDExpButton *b in @[_ambient, _like, _shuffle, _repeat]) { b.squareRadius = 14; b.pressedRadius = 10; }
    for (CLDExpButton *b in @[_romaji, _translate]) { b.squareRadius = 12; b.pressedRadius = 8; }
    for (CLDExpButton *b in @[_lyricsSeg, _queueSeg]) { b.roundRadius = 20; b.squareRadius = 20; b.pressedRadius = 14; }
    for (CLDExpButton *b in @[_close, _share, _profile]) b.pressedRadius = 12;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:CLDMusicChanged object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:@"CLDMusicLibChanged" object:nil];
    _lineNow = -1;
    [self applyTones:NO];
    [self refresh];
}
// 22.12 (the reference's TuneScreen.applyScheme): every colour from the cover (the accent until it comes), whether or not its
// glow is on; «Фон из обложки» only shows or hides the glow
- (void)applyTones:(BOOL)animated {
    UIColor *base = CLDHexColor(_dark ? 0x121212 : 0xFAFAFA);
    UIColor *seed = _seed ?: CLDTheme.shared.accentBright;
    _tones = CLDSchemeOf(seed, _seed ? CLDSoften(_seed, base, _dark) : base, base, _dark);
    CLDPlayerTones *k = _tones;
    void (^paint)(void) = ^{
        self.view.backgroundColor = k.surface;
        self->_caption.textColor = k.onSurfaceVariant; self->_source.textColor = k.onSurface;
        self->_title.textColor = k.onSurface; self->_title2.textColor = k.onSurface; self->_artist.textColor = k.onSurfaceVariant;
        self->_t1.textColor = k.onSurfaceVariant; self->_t2.textColor = k.onSurfaceVariant;
        self->_note.textColor = k.onSurfaceVariant; self->_lyricsInfo.textColor = k.onSurfaceVariant;
        self->_cover.backgroundColor = k.surfaceHigh; self->_cover.tintColor = [k.onSurface colorWithAlphaComponent:0.35];
        self->_bar.ink = k.primary; self->_bar.restInk = k.track;
        [self->_bar setNeedsLayout];
        for (CLDExpButton *b in @[self->_close, self->_share, self->_profile, self->_ambient]) { b.fill = UIColor.clearColor; b.ink = k.onSurface; }
        for (CLDExpButton *b in @[self->_shuffle, self->_repeat, self->_romaji, self->_translate]) {
            b.fill = UIColor.clearColor; b.ink = k.onSurfaceVariant; b.onFill = k.secondaryContainer; b.onInk = k.onSecondaryContainer;
        }
        self->_like.fill = UIColor.clearColor; self->_like.ink = k.onSurface; self->_like.onFill = UIColor.clearColor; self->_like.onInk = k.primary;
        self->_modeTitle.textColor = k.onSurface; self->_spin.color = k.primary;
        for (CLDExpButton *b in @[self->_prev, self->_next]) { b.fill = k.secondaryContainer; b.ink = k.onSecondaryContainer; }
        self->_play.fill = k.primary; self->_play.ink = k.onPrimary; self->_playSpin.color = k.onPrimary;
        for (CLDExpButton *b in @[self->_lyricsSeg, self->_queueSeg]) { b.fill = k.segment; b.ink = k.onSurface; b.onFill = k.secondaryContainer; b.onInk = k.onSecondaryContainer; }
        for (CLDExpButton *b in @[self->_close, self->_share, self->_profile, self->_ambient, self->_shuffle, self->_repeat, self->_like,
                                  self->_prev, self->_next, self->_play, self->_lyricsSeg, self->_queueSeg, self->_romaji, self->_translate]) [b paint];
    };
    if (animated && !UIAccessibilityIsReduceMotionEnabled()) [UIView animateWithDuration:0.45 animations:paint]; else paint();
    [CATransaction begin];
    [CATransaction setAnimationDuration:animated ? 0.45 : 0];
    [CATransaction setDisableActions:!animated];
    _bg.colors = @[(id)k.bgTop.CGColor, (id)CLDBlend(k.bgTop, base, 0.55).CGColor, (id)base.CGColor];
    _bg.locations = @[@0, @0.55, @1];
    [CATransaction commit];
    [self glowLevel:animated];
    [_list reloadData];
}
// the glow's level: 0.9 with the cover in view, 0.36 under the words or the queue, none without «Фон из обложки»
- (void)glowLevel:(BOOL)animated {
    CGFloat want = self.ambientOn && _glow.image ? (_dark ? 0.9 : 0.6) * (_mode == 0 ? 1 : 0.4) : 0;
    if (fabs(_glowHolder.alpha - want) < 0.001) return;
    if (animated && self.view.window) [UIView animateWithDuration:0.3 animations:^{ self->_glowHolder.alpha = want; }];
    else _glowHolder.alpha = want;
}
// while music plays it breathes in 7 s (opacity 0.72–1, size +6 %); paused it rests halfway
- (void)glowBreathe {
    BOOL breathing = self.ambientOn && _glow.image && CLDMusicEngine.shared.player.playing && !UIAccessibilityIsReduceMotionEnabled();
    NSString *sig = breathing ? @"b" : @"r";
    if ([sig isEqualToString:_glowSig ?: @""]) return;
    _glowSig = sig;
    CALayer *l = _glow.layer;
    [l removeAnimationForKey:@"cld.breathe"];
    if (!breathing) {
        [UIView animateWithDuration:0.4 animations:^{ self->_glow.alpha = 0.86; self->_glow.transform = CGAffineTransformMakeScale(1.03, 1.03); }];
        return;
    }
    _glow.alpha = 0.72; _glow.transform = CGAffineTransformIdentity;
    CABasicAnimation *o = [CABasicAnimation animationWithKeyPath:@"opacity"];
    o.fromValue = @0.72; o.toValue = @1;
    CABasicAnimation *z = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
    z.fromValue = @1; z.toValue = @1.06;
    CAAnimationGroup *g = [CAAnimationGroup animation];
    g.animations = @[o, z];
    g.duration = 3.5;
    g.autoreverses = YES;
    g.repeatCount = HUGE_VALF;
    g.removedOnCompletion = NO;
    g.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    [l addAnimation:g forKey:@"cld.breathe"];
}
// a new cover's glow fades in over the old one in 0.7 s
- (void)setGlowPicture:(UIImage *)pic {
    if (_glow.image && pic && self.view.window) {
        CATransition *f = [CATransition animation];
        f.type = kCATransitionFade; f.duration = 0.7;
        [_glow.layer addAnimation:f forKey:@"cld.swapGlow"];
    }
    _glow.image = pic;
    _glowSig = nil;
    [self glowBreathe];
    [self glowLevel:YES];
}
// 22.12 (the reference's TuneScreen): the sheet rises from below in 320 ms, decelerating (Android's DecelerateInterpolator 2.4,
// 1 − (1 − t)^4.8), its top corners 28 while it is not all the way up
- (void)roundTop:(BOOL)on {
    CALayer *l = self.view.layer;
    l.cornerRadius = on ? 28 : 0;
    l.cornerCurve = kCACornerCurveContinuous;
    l.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;
    l.masksToBounds = on;
}
- (void)viewDidAppear:(BOOL)a {
    [super viewDidAppear:a];
    if (!_appeared) {
        _appeared = YES;
        if (!CGAffineTransformIsIdentity(self.view.transform)) {
            [self roundTop:YES];
            UIViewPropertyAnimator *up = [[UIViewPropertyAnimator alloc] initWithDuration:0.32
                timingParameters:[[UICubicTimingParameters alloc] initWithControlPoint1:CGPointMake(0.15, 0.72) controlPoint2:CGPointMake(0.2, 1)]];
            [up addAnimations:^{ self.view.transform = CGAffineTransformIdentity; }];
            [up addCompletion:^(__unused UIViewAnimatingPosition pos) { if (!self->_closing) [self roundTop:NO]; }];
            [up startAnimation];
        }
    }
    _glowSig = nil;
    [self glowBreathe];
    _marqueeSig = nil;
    [self layoutMarquee];
}
// 2.1.134 (photo 320563): a title longer than its place runs along — it waits 2 s, goes by at 32 pt/s, the edges fade
- (void)setTitleText:(NSString *)text {
    if ([_title.text isEqualToString:text]) return;
    _title.text = text;
    _title2.text = text;
    [self.view setNeedsLayout];
}
- (void)layoutMarquee {
    CGRect b = _titleClip.bounds;
    if (b.size.width < 10) return;
    CGFloat tw = ceil([_title sizeThatFits:CGSizeMake(CGFLOAT_MAX, b.size.height)].width), gap = 48;
    BOOL run = tw > b.size.width + 1 && !UIAccessibilityIsReduceMotionEnabled();
    _title.frame = CGRectMake(0, 0, run ? tw : b.size.width, b.size.height);
    _title2.frame = CGRectMake(tw + gap, 0, tw, b.size.height);
    _title2.hidden = !run;
    _marquee.frame = CGRectMake(0, 0, run ? tw * 2 + gap : b.size.width, b.size.height);
    if (run) {
        CAGradientLayer *m = [_titleClip.layer.mask isKindOfClass:CAGradientLayer.class] ? (CAGradientLayer *)_titleClip.layer.mask : [CAGradientLayer layer];
        m.startPoint = CGPointMake(0, 0.5); m.endPoint = CGPointMake(1, 0.5);
        m.colors = @[(id)UIColor.clearColor.CGColor, (id)UIColor.blackColor.CGColor, (id)UIColor.blackColor.CGColor, (id)UIColor.clearColor.CGColor];
        m.locations = @[@0, @0.05, @0.95, @1];
        m.frame = _titleClip.bounds;
        _titleClip.layer.mask = m;
    } else _titleClip.layer.mask = nil;
    NSString *sig = [NSString stringWithFormat:@"%.0f|%.0f|%@", tw, b.size.width, _title.text ?: @""];
    if ([sig isEqualToString:_marqueeSig ?: @""]) return;
    _marqueeSig = sig;
    [_marquee.layer removeAnimationForKey:@"cld.marquee"];
    if (!run) return;
    CGFloat dist = tw + gap;
    double travel = dist / 32.0, hold = 2.0, total = travel + hold;
    CAKeyframeAnimation *k = [CAKeyframeAnimation animationWithKeyPath:@"transform.translation.x"];
    k.values = @[@0, @0, @(-dist)];
    k.keyTimes = @[@0, @(hold / total), @1];
    k.duration = total;
    k.repeatCount = HUGE_VALF;
    k.removedOnCompletion = NO;
    [_marquee.layer addAnimation:k forKey:@"cld.marquee"];
}
// 18.12 (photo 04 and the reference's TuneScreen): fields 24, the top row 52 at the safe area + 4 (its end zones 48, 12 out
// past the fields), the bottom row 48 at the safe area + 12. The fixed blocks — title 32 + 2 + artist 22, 6, the wave 54, 8,
// the five buttons 80 — are taken off the height; what is left (free) holds the cover and three equal gaps:
// side = max(120, min(w, free − 36)), gap = (free − side) / 3; the middle is side + 2 gaps, one more gap above the bottom row.
// The words and the queue take the middle only: nothing else moves between the three.
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect b = self.view.bounds; UIEdgeInsets s = self.view.safeAreaInsets;
    CGFloat W = b.size.width, H = b.size.height, top = s.top + 4, F = W > 640 ? floor((W - 560) / 2) : 24;   // 24.12: a column of 560 on an iPad
    [CATransaction begin]; [CATransaction setDisableActions:YES]; _bg.frame = b; [CATransaction commit];
    _close.frame = CGRectMake(F - 12, top + 2, 48, 48);
    _ambient.frame = CGRectMake(W - F + 12 - 48, top + 2, 48, 48);
    _caption.frame = CGRectMake(64, top + 7, W - 128, 16);
    _source.frame = CGRectMake(64, top + 24, W - 128, 20);
    CGFloat rowB = H - s.bottom - 12 - 48;
    CGFloat middleTop = top + 52;
    CGFloat fixed = 32 + 2 + 22 + 6 + 54 + 8 + 80;
    CGFloat free = MAX(0, rowB - middleTop - fixed), w = W - F * 2 - 24;
    CGFloat side = MAX(120, MIN(w, free - 36)), gap = MAX(0, (free - side) / 3);
    CGFloat middleH = side + gap * 2;
    CGFloat info = middleTop + middleH, wave = info + 32 + 2 + 22 + 6, ctl = wave + 54 + 8;
    // the bottom: to the profile · words / queue · share
    _profile.frame = CGRectMake(F - 12, rowB, 48, 48);
    _share.frame = CGRectMake(W - F + 12 - 48, rowB, 48, 48);
    CGFloat segW = 0;
    for (CLDExpButton *x in @[_lyricsSeg, _queueSeg]) if (!x.hidden) segW += 16 + ceil(x.icon.image.size.width) + 8 + ceil([x.word sizeThatFits:CGSizeMake(200, 40)].width) + 16;
    segW = MIN(W - 2 * (F - 12 + 48 + 8), segW + (_lyricsSeg.hidden ? 0 : 2));
    _tabs.items = _lyricsSeg.hidden ? @[_queueSeg] : @[_lyricsSeg, _queueSeg];
    _tabs.weights = nil;
    _tabs.frame = CGRectMake(round((W - segW) / 2), rowB + 4, segW, 40);
    [_tabs layoutAnimated:NO];
    // five buttons, four equal gaps across the fields: 48 · 60 · 80 · 60 · 48
    NSArray<CLDExpButton *> *five = @[_shuffle, _prev, _play, _next, _repeat];
    CGFloat sizes[5] = { 48, 60, 80, 60, 48 }, sum = 296, g5 = MAX(4, (W - F * 2 - sum) / 4), x = F;
    for (NSUInteger i = 0; i < 5; i++) {
        CGAffineTransform keep = five[i].transform;
        five[i].transform = CGAffineTransformIdentity;
        five[i].frame = CGRectMake(round(x), round(ctl + (80 - sizes[i]) / 2), sizes[i], sizes[i]);
        five[i].transform = keep;
        x += sizes[i] + g5;
    }
    // the wave 54: its line 16 from the top, the times at the foot (12, tabular)
    _bar.frame = CGRectMake(F - 10, wave, W - (F - 10) * 2, 32);
    _t1.frame = CGRectMake(F, wave + 36, 90, 16); _t2.frame = CGRectMake(W - F - 90, wave + 36, 90, 16);
    // the title (one line, running along when long) and the artist; the heart 26 in a 48 zone on the right, 8 from the words
    _like.frame = CGRectMake(W - F + 12 - 48, info + 4, 48, 48);
    CGFloat lw = CGRectGetMinX(_like.frame) - 8 - F + 12;
    _titleClip.frame = CGRectMake(F, info, lw, 32);
    [self layoutMarquee];
    _artist.frame = CGRectMake(F, info + 34, lw, 22);
    // the middle: the cover square centred in it (corners 28), or the words / the queue under their title 22
    CGFloat cs = MIN(W - F * 2, middleH) - gap * 2;
    cs = MAX(80, MIN(side, cs));
    CGRect cf = CGRectMake(round((W - cs) / 2), round(middleTop + (middleH - cs) / 2), cs, cs);
    CGAffineTransform keep = _cover.transform;
    _cover.transform = CGAffineTransformIdentity;
    _cover.frame = cf;
    _cover.transform = keep;
    _glowHolder.frame = CGRectInset(cf, -cs * 0.62, -cs * 0.62);
    _glow.bounds = _glowHolder.bounds;
    _glow.center = CGPointMake(CGRectGetMidX(_glowHolder.bounds), CGRectGetMidY(_glowHolder.bounds));
    // 22.12 (the reference's words header): «Текст» 22 with its source under it (12), the two toggles 40 at the right
    CGFloat tw = W - F * 2 - (_translate.hidden ? 0 : 44) - (_romaji.hidden ? 0 : 44);
    _modeTitle.frame = CGRectMake(F, middleTop + 4, tw, 30);
    _translate.frame = CGRectMake(W - F - 40, middleTop + 4, 40, 40);
    _romaji.frame = CGRectMake(W - F - 40 - (_translate.hidden ? 0 : 44), middleTop + 4, 40, 40);
    _lyricsInfo.frame = CGRectMake(F, CGRectGetMaxY(_modeTitle.frame), tw, 16);
    CGFloat listTop = (_lyricsInfo.hidden ? CGRectGetMaxY(_modeTitle.frame) + 8 : CGRectGetMaxY(_lyricsInfo.frame) + 4);
    _list.frame = CGRectMake(F - 8, listTop, W - (F - 8) * 2, MAX(40, info - 12 - listTop));
    _note.frame = CGRectMake(F, listTop, W - F * 2, CGRectGetHeight(_list.frame));
    _spin.center = CGPointMake(W / 2, CGRectGetMidY(_list.frame));
    _playSpin.frame = CGRectMake(20, 20, 40, 40);
    [self fadeList];
}
// 22.12 (the reference: the words' list fades 40 pt at its edges): the top edge only once it is scrolled
- (void)fadeList {
    if (_mode != 1 || _list.hidden || _list.bounds.size.height < 100) { _list.layer.mask = nil; return; }
    CAGradientLayer *m = [_list.layer.mask isKindOfClass:CAGradientLayer.class] ? (CAGradientLayer *)_list.layer.mask : [CAGradientLayer layer];
    CGFloat h = _list.bounds.size.height, f = 40 / h;
    BOOL scrolled = _list.contentOffset.y > -_list.contentInset.top + 1;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    m.frame = _list.bounds;
    m.colors = @[(id)(scrolled ? UIColor.clearColor : UIColor.blackColor).CGColor, (id)UIColor.blackColor.CGColor, (id)UIColor.blackColor.CGColor, (id)UIColor.clearColor.CGColor];
    m.locations = @[@0, @(f), @(1 - f), @1];
    [CATransaction commit];
    _list.layer.mask = m;
}
- (void)scrollViewDidScroll:(UIScrollView *)sv { if (sv == _list) [self fadeList]; }
- (void)refresh {
    CLDMusicEngine *e = CLDMusicEngine.shared;
    NSDictionary *t = [e current];
    NSString *key = CLDMusicTrackKey(t);
    _source.text = CLDMusicSourceName(t) ?: (e.uid.length ? [@"@" stringByAppendingString:e.nick ?: @""] : e.nick ?: @"");
    NSString *newTitle = [t[@"title"] isKindOfClass:NSString.class] ? t[@"title"] : CLDL(@"Без названия");
    _shownIndex = e.index;
    [self setTitleText:newTitle];
    _artist.text = CLDMusicAuthor(t) ?: @"";
    double d = e.player.duration, c = e.player.currentTime;
    _bar.progress = d > 0 ? c / d : 0;
    _bar.playing = e.player.playing;
    _t1.text = CLDTime(c); _t2.text = [@"-" stringByAppendingString:CLDTime(d - c)];
    BOOL busy = e.loading && !e.player.playing, playing = e.player.playing || busy;
    [_play setSymbol:playing ? @"pause.fill" : @"play.fill" size:27];
    _playSpin.hidden = !busy;   // 22.12: the loading indicator in place of the icon
    _play.busy = busy;
    // 18.12: no next track (end of the list, no repeat) — the button at 0.4; «to the profile» only for TikTok's sounds
    BOOL hasNext = [e hasNext];
    _next.alpha = hasNext ? 1 : 0.4;
    // 24.12 (Saved 337166: a track from the phone, «я нажимаю, ничего не происходит»): the button was off for everything but
    // TikTok's sounds, though a file and a SoundCloud track go to the profile just as well
    _profile.enabled = t != nil; _profile.alpha = t ? 1 : 0.35;
    _play.accessibilityLabel = playing ? CLDL(@"Пауза") : CLDL(@"Играть");
    [_play setOn:playing animated:YES];   // playing: the rounded square; paused: round
    [self glowBreathe];
    [_shuffle setOn:e.shuffle animated:YES];
    [_repeat setSymbol:e.repeat ? @"repeat.1" : @"repeat" size:18];   // 22.12: one track again
    [_repeat setOn:e.repeat animated:YES];
    _ambient.alpha = self.ambientOn ? 1 : 0.5;   // 22.12: the reference's «flare» is on at full strength, off at half
    BOOL liked = t && CLDMusicLiked(t);
    BOOL likeWas = _like.on;
    [_like setSymbol:liked ? @"heart.fill" : @"heart" size:22];
    [_like setOn:liked animated:YES];
    if (liked != likeWas && self.view.window && !UIAccessibilityIsReduceMotionEnabled()) {   // 18.12: a spring 0.7 → 1 in 380 ms
        _like.icon.transform = CGAffineTransformMakeScale(0.7, 0.7);
        [UIView animateWithDuration:0.38 delay:0 usingSpringWithDamping:0.5 initialSpringVelocity:0.6 options:UIViewAnimationOptionAllowUserInteraction
                         animations:^{ self->_like.icon.transform = CGAffineTransformIdentity; } completion:nil];
    }
    _like.hidden = !t;
    if (![key isEqualToString:_coverKey ?: @""]) {
        _coverKey = key;
        _cover.image = [UIImage systemImageNamed:@"music.note" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:64 weight:UIImageSymbolWeightMedium]];
        _cover.contentMode = UIViewContentModeCenter;
        if (_seed) { _seed = nil; [self applyTones:YES]; }
        __weak CLDMusicFullVC *ws = self;
        CLDMusicCoverFor(t, ^(UIImage *img) {
            CLDMusicFullVC *s = ws;
            if (!s || !img || ![s->_coverKey isEqualToString:key]) return;
            // 21.12 (332853): the picture comes over the note glyph in a soft fade, not at once
            if (s.view.window && !UIAccessibilityIsReduceMotionEnabled()) {
                CATransition *f = [CATransition animation];
                f.type = kCATransitionFade; f.duration = 0.25;
                [s->_cover.layer addAnimation:f forKey:@"cld.coverFade"];
            }
            s->_cover.contentMode = UIViewContentModeScaleAspectFill;
            s->_cover.image = img;
            dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
                UIColor *seed = CLDCoverPick(img) ?: CLDCoverSeed(img);
                UIImage *glow = CLDCoverGlow(img);
                dispatch_async(dispatch_get_main_queue(), ^{
                    CLDMusicFullVC *s2 = ws;
                    if (!s2 || ![s2->_coverKey isEqualToString:key]) return;
                    s2->_seed = seed;
                    [s2 setGlowPicture:glow];
                    [s2 applyTones:YES];
                });
            });
        });
    }
    if (![key isEqualToString:_lyricsKey ?: @""] && (d > 0 || !e.loading)) {
        _lyricsKey = key;
        _lines = nil; _plain = nil; _lineNow = -1; _lyricsDone = NO;
        _rows = nil; _words = nil; _romajiLines = nil; _trLines = nil; _translating = NO; _needsLatin = _otherLang = NO;
        [self pulseTranslate:NO];
        // 18.12 (photo 05): the words button is there for every track but TikTok's short sounds (under 60 s); when nothing is
        // found the middle says so, while it looks a spinner turns
        BOOL shortTT = [CLDMusicSourceName(t) isEqualToString:@"TikTok"] && d > 0 && d < 60;
        _lyricsSeg.hidden = shortTT;
        if (_mode == 1 && shortTT) [self setMode:0];
        [self.view setNeedsLayout];
        [self lyricsState];
        __weak CLDMusicFullVC *ws = self;
        CLDLyricsFor(t, d, ^(NSArray<NSDictionary *> *lines, NSString *plain) {
            CLDMusicFullVC *s = ws;
            if (!s || ![s->_lyricsKey isEqualToString:key]) return;
            s->_lines = lines; s->_plain = plain; s->_lyricsDone = YES;
            [s buildWords];
            [s lyricsState];
            if (s->_mode == 1) [s->_list reloadData];
        });
    }
    if (_mode == 1 && _lines.count) {
        NSInteger now = -1;
        for (NSUInteger i = 0; i < _lines.count; i++) if ([_lines[i][@"t"] doubleValue] <= c + 0.25) now = (NSInteger)i;
        if (now != _lineNow) {
            NSInteger was = _lineNow;
            _lineNow = now;
            // 18.12: the lines fade (250 ms) rather than the list being reloaded; the current line is led in the top third,
            // except for 3 s after the user scrolled it
            [UIView animateWithDuration:0.25 animations:^{
                for (UITableViewCell *cell in self->_list.visibleCells) {
                    NSIndexPath *ip = [self->_list indexPathForCell:cell];
                    if (ip.row < (NSInteger)self->_lines.count) cell.contentView.alpha = ip.row == now ? 1 : 0.4;
                }
            }];
            (void)was;
            if (now >= 0 && CACurrentMediaTime() - _userScrollAt > 3 && now < [_list numberOfRowsInSection:0]) {
                CGRect r = [_list rectForRowAtIndexPath:[NSIndexPath indexPathForRow:now inSection:0]];
                CGFloat minY = -_list.contentInset.top, maxY = MAX(minY, _list.contentSize.height + _list.contentInset.bottom - _list.bounds.size.height);
                [_list setContentOffset:CGPointMake(0, MAX(minY, MIN(maxY, CGRectGetMinY(r) - _list.bounds.size.height / 3))) animated:YES];
            }
        }
    }
    if (_mode == 2 && ![_queueShown ?: @"" isEqualToString:key]) { _queueShown = key; [_list reloadData]; }
}
// 18.12: what the words' middle shows — the spinner while they are looked for, «Текст не найден» when there are none
- (void)lyricsState {
    BOOL words = _mode == 1;
    BOOL none = _lyricsDone && !_rows.count;
    _note.text = CLDL(@"Текст не найден");
    _note.hidden = !(words && none);
    _list.hidden = _mode == 0 || (words && (none || !_lyricsDone));
    if (words && !_lyricsDone) [_spin startAnimating]; else [_spin stopAnimating];
    // 22.12: the header's source line and toggles only with words found; the toggles only when they have something to do
    BOOL head = words && _rows.count > 0;
    BOOL i0 = _lyricsInfo.hidden, r0 = _romaji.hidden, t0 = _translate.hidden;
    _lyricsInfo.hidden = !head;
    _romaji.hidden = !(head && _needsLatin);
    _translate.hidden = !(head && _otherLang);
    [_romaji setOn:_romajiOn animated:YES];
    [_translate setOn:_translateOn animated:YES];
    if (i0 != _lyricsInfo.hidden || r0 != _romaji.hidden || t0 != _translate.hidden) [self.view setNeedsLayout];
    [self fadeList];
}
// 22.12 (the reference's TuneScreen.showLyrics): timed lines one row each; untimed words line by line, an empty line a gap of
// 18, «[Припев]» a small label in capitals; «Текст: LRCLIB» at the end. Then the Latin letters (CJK) and whether the words are
// in another language than the mod's (the translation's toggle).
- (void)buildWords {
    NSMutableArray *rows = [NSMutableArray array];
    NSMutableArray<NSString *> *words = [NSMutableArray array];
    if (_lines.count) {
        for (NSDictionary *l in _lines) {
            [rows addObject:@{ @"k": @"line", @"w": l[@"w"] ?: @"♪", @"t": l[@"t"] ?: @0, @"i": @(words.count) }];
            [words addObject:l[@"w"] ?: @""];
        }
    } else if (_plain.length) {
        for (NSString *raw in [_plain componentsSeparatedByString:@"\n"]) {
            NSString *line = [raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            if (!line.length) [rows addObject:@{ @"k": @"gap" }];
            else if (line.length > 2 && [line hasPrefix:@"["] && [line hasSuffix:@"]"])
                [rows addObject:@{ @"k": @"label", @"w": [[line substringWithRange:NSMakeRange(1, line.length - 2)] uppercaseString] }];
            else { [rows addObject:@{ @"k": @"line", @"w": line, @"i": @(words.count) }]; [words addObject:line]; }
        }
    }
    if (rows.count) [rows addObject:@{ @"k": @"credit", @"w": [NSString stringWithFormat:CLDL(@"Текст: %@"), @"LRCLIB"] }];
    _rows = rows;
    _words = words;
    _lyricsInfo.text = _lines.count ? @"LRCLIB" : [NSString stringWithFormat:@"LRCLIB · %@", CLDL(@"без синхронизации")];
    _needsLatin = NO;
    for (NSString *w in words) if (CLDNeedsLatin(w)) { _needsLatin = YES; break; }
    NSString *key = _lyricsKey;
    __weak CLDMusicFullVC *ws = self;
    if (_needsLatin) dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSArray *lat = CLDLatinLines(words);
        dispatch_async(dispatch_get_main_queue(), ^{
            CLDMusicFullVC *s2 = ws;
            if (!s2 || ![s2->_lyricsKey isEqualToString:key]) return;
            s2->_romajiLines = lat;
            if (s2->_mode == 1) [s2->_list reloadData];
        });
    });
    NSString *lang = words.count ? [NSLinguisticTagger dominantLanguageForString:[words componentsJoinedByString:@"\n"]] : nil;
    if (lang.length > 2) lang = [lang substringToIndex:2];   // «zh-Hans» → «zh»
    _otherLang = lang.length == 2 && ![lang isEqualToString:CLDLang()];
    if (_otherLang && _translateOn) [self startTranslation];
}
- (NSString *)latinFor:(NSDictionary *)row {
    NSUInteger i = [row[@"i"] unsignedIntegerValue];
    return _romajiOn && _needsLatin && row[@"i"] && i < _romajiLines.count ? _romajiLines[i] : nil;
}
- (NSString *)translationFor:(NSDictionary *)row {
    NSUInteger i = [row[@"i"] unsignedIntegerValue];
    return _translateOn && _otherLang && row[@"i"] && i < _trLines.count ? _trLines[i] : nil;
}
- (CGFloat)wordsHeight:(NSDictionary *)row width:(CGFloat)w {
    NSString *kind = row[@"k"];
    if ([kind isEqualToString:@"gap"]) return 18;
    if ([kind isEqualToString:@"label"]) return 6 + ceil(CLDTTFont(13, UIFontWeightBold).lineHeight) + 4;
    if ([kind isEqualToString:@"credit"]) return 24 + ceil(CLDTTFont(12, UIFontWeightRegular).lineHeight) + 8;
    if (!row) return 0;
    BOOL timed = _lines.count > 0;
    CGFloat h = timed ? 16 : 8;
    NSString *ru = [self latinFor:row], *tr = [self translationFor:row];
    if (ru.length) h += CLDTextHeight(ru, CLDTTFont(timed ? 14 : 13, UIFontWeightSemibold), w, 0) + 1;
    h += CLDTextHeight(row[@"w"], CLDTTFont(timed ? 24 : 20, UIFontWeightBold), w, timed ? 2 : 3);
    if (tr.length) h += 2 + CLDTextHeight(tr, CLDTTFont(14, UIFontWeightRegular), w, 0);
    return h;
}
- (void)pulseTranslate:(BOOL)on {
    CALayer *l = _translate.icon.layer;
    [l removeAnimationForKey:@"cld.pulse"];
    if (!on || UIAccessibilityIsReduceMotionEnabled()) return;
    CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"opacity"];
    a.fromValue = @1; a.toValue = @0.35; a.duration = 0.6;
    a.autoreverses = YES; a.repeatCount = HUGE_VALF;
    [l addAnimation:a forKey:@"cld.pulse"];
}
- (void)startTranslation {
    if (_translating || _trLines || !_words.count || !_otherLang) return;
    _translating = YES;
    [self pulseTranslate:YES];
    NSString *key = _lyricsKey;
    __weak CLDMusicFullVC *ws = self;
    CLDLyricsTranslate(key, _words, CLDLang(), ^(NSArray<NSString *> *out) {
        CLDMusicFullVC *s = ws;
        if (!s || ![s->_lyricsKey isEqualToString:key]) return;
        s->_translating = NO;
        [s pulseTranslate:NO];
        if (!out) {
            s->_translateOn = NO;
            [CLDSettings.shared setBool:NO forKey:@"music.translate"];
            [s->_translate setOn:NO animated:YES];
            s->_lyricsInfo.text = CLDL(@"Не получилось перевести текст");
            return;
        }
        s->_trLines = out;
        if (s->_mode == 1) [s->_list reloadData];
    });
}
- (void)romajiTap {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    _romajiOn = !_romajiOn;
    [CLDSettings.shared setBool:_romajiOn forKey:@"music.romaji"];
    [_romaji setOn:_romajiOn animated:YES];
    [_list reloadData];
}
- (void)translateTap {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    _translateOn = !_translateOn;
    [CLDSettings.shared setBool:_translateOn forKey:@"music.translate"];
    [_translate setOn:_translateOn animated:YES];
    if (_translateOn) [self startTranslation];
    [_list reloadData];
}
- (void)scrollViewWillBeginDragging:(__unused UIScrollView *)sv { _userScrollAt = CACurrentMediaTime(); }
- (void)scrollViewDidEndDragging:(__unused UIScrollView *)sv willDecelerate:(__unused BOOL)d { _userScrollAt = CACurrentMediaTime(); }
- (void)setMode:(NSInteger)m {
    NSInteger was = _mode;
    _mode = m;
    [self glowLevel:YES];
    // 18.12: the middle cross-fades (in 200 ms, out 150 ms); everything around it stays put
    UIView *from = was == 0 ? _cover : _list, *to = m == 0 ? _cover : _list;
    if (was != m && self.view.window && !UIAccessibilityIsReduceMotionEnabled()) {
        to.alpha = 0;
        [UIView animateWithDuration:0.15 animations:^{ from.alpha = 0; } completion:^(__unused BOOL f) {
            from.alpha = 1;
            [UIView animateWithDuration:0.2 animations:^{ to.alpha = 1; self->_modeTitle.alpha = m == 0 ? 0 : 1; }];
        }];
    }
    _cover.hidden = m != 0;
    _list.hidden = m == 0;
    _list.contentInset = m == 1 ? UIEdgeInsetsMake(16, 0, 160, 0) : UIEdgeInsetsZero;   // 22.12: the reference's 16 / 160
    if (m == 1) _list.contentOffset = CGPointMake(0, -16);
    _note.hidden = YES;
    _modeTitle.hidden = m == 0;
    _modeTitle.text = m == 1 ? CLDL(@"Текст") : CLDL(@"Очередь");
    [self lyricsState];
    [_lyricsSeg setOn:m == 1 animated:YES];
    [_queueSeg setOn:m == 2 animated:YES];
    _lineNow = -1;
    _queueShown = nil;
    [_list reloadData];
    if (m == 2) {   // to the current row, 8 pt of room above it
        NSInteger i = CLDMusicEngine.shared.index;
        if (i >= 0 && i < (NSInteger)CLDMusicEngine.shared.tracks.count) {
            [_list layoutIfNeeded];
            CGRect r = [_list rectForRowAtIndexPath:[NSIndexPath indexPathForRow:i inSection:0]];
            CGFloat maxY = MAX(0, _list.contentSize.height - _list.bounds.size.height);
            _list.contentOffset = CGPointMake(0, MAX(0, MIN(maxY, CGRectGetMinY(r) - 8)));
        }
    }
    [self refresh];
}
- (void)viewWillAppear:(BOOL)a {
    [super viewWillAppear:a];
    [self setMode:0];
    if (!_appeared && !UIAccessibilityIsReduceMotionEnabled())
        self.view.transform = CGAffineTransformMakeTranslation(0, MAX(self.view.bounds.size.height, UIScreen.mainScreen.bounds.size.height));
}
// down in 240 ms (decelerating, 1 − (1 − t)²), then gone; a pull past a quarter of the height or faster than 900 pt/s closes,
// a shorter one springs back in 220 ms. Not from the words or the queue while they can still scroll up, nor from the wave.
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    if (g != _pan) return YES;
    CGPoint v = [_pan velocityInView:self.view], at = [_pan locationInView:self.view];
    if (v.y <= 0 || v.y < fabs(v.x) * 1.5) return NO;
    if (CGRectContainsPoint(CGRectInset(_bar.frame, 0, -10), at)) return NO;
    if (!_list.hidden && CGRectContainsPoint(_list.frame, at) && _list.contentOffset.y > -_list.contentInset.top + 0.5) return NO;
    return YES;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)o {
    return g == _pan && o == _list.panGestureRecognizer;
}
- (void)pull:(UIPanGestureRecognizer *)g {
    UIView *ref = self.view.superview ?: self.view;
    CGFloat H = self.view.bounds.size.height, ty = MAX(0, [g translationInView:ref].y);
    if (_closing) return;
    if (g.state == UIGestureRecognizerStateBegan) {
        if (!_list.hidden) { _list.panGestureRecognizer.enabled = NO; _list.panGestureRecognizer.enabled = YES; }
        [self roundTop:YES];
    }
    if (g.state == UIGestureRecognizerStateBegan || g.state == UIGestureRecognizerStateChanged) {
        self.view.transform = CGAffineTransformMakeTranslation(0, ty);
        return;
    }
    if (g.state != UIGestureRecognizerStateEnded && g.state != UIGestureRecognizerStateCancelled) return;
    CGFloat speed = [g velocityInView:ref].y;
    if (g.state == UIGestureRecognizerStateEnded && (ty > H * 0.25 || speed > 900)) { [self closeTap]; return; }
    UIViewPropertyAnimator *back = [[UIViewPropertyAnimator alloc] initWithDuration:0.22
        timingParameters:[[UICubicTimingParameters alloc] initWithControlPoint1:CGPointMake(0.33, 0.66) controlPoint2:CGPointMake(0.66, 1)]];
    [back addAnimations:^{ self.view.transform = CGAffineTransformIdentity; }];
    [back addCompletion:^(__unused UIViewAnimatingPosition pos) { if (!self->_closing) [self roundTop:NO]; }];
    [back startAnimation];
}
- (NSInteger)tableView:(__unused UITableView *)tv numberOfRowsInSection:(__unused NSInteger)s {
    if (_mode == 2) return (NSInteger)CLDMusicEngine.shared.tracks.count;
    if (_mode == 1) return (NSInteger)_rows.count;
    return 0;
}
- (CGFloat)tableView:(__unused UITableView *)tv heightForRowAtIndexPath:(NSIndexPath *)ip {
    if (_mode == 2) return 60;   // 18.12: 6 + art 48 + 6
    return [self wordsHeight:(NSUInteger)ip.row < _rows.count ? _rows[(NSUInteger)ip.row] : nil width:tv.bounds.size.width - 16];
}
// 18.12 (photo 06): a queue row — 8/6 inside, the cover 48 with corners 10, 12 to two lines 15 / 13; only the current row
// on the container tone with corners 16
static const NSInteger kQArt = 701, kQTitle = 702, kQSub = 703, kQBack = 704;
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    CLDPlayerTones *k = _tones;
    if (_mode == 2) {
        UITableViewCell *c = [tv dequeueReusableCellWithIdentifier:@"q"];
        if (!c) {
            c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"q"];
            c.backgroundColor = UIColor.clearColor;
            c.selectionStyle = UITableViewCellSelectionStyleNone;
            UIView *back = [UIView new]; back.tag = kQBack; back.layer.cornerRadius = 16; back.layer.cornerCurve = kCACornerCurveContinuous;
            UIImageView *art = [UIImageView new]; art.tag = kQArt; art.layer.cornerRadius = 10; art.layer.cornerCurve = kCACornerCurveContinuous;
            art.clipsToBounds = YES; art.contentMode = UIViewContentModeScaleAspectFill;
            UILabel *t1 = [UILabel new]; t1.tag = kQTitle; t1.font = CLDTTFont(15, UIFontWeightMedium);
            UILabel *t2 = [UILabel new]; t2.tag = kQSub; t2.font = CLDTTFont(13, UIFontWeightRegular);
            for (UIView *v in @[back, art, t1, t2]) [c.contentView addSubview:v];
        }
        CLDMusicEngine *e = CLDMusicEngine.shared;
        NSDictionary *tr = (NSUInteger)ip.row < e.tracks.count ? e.tracks[(NSUInteger)ip.row] : nil;
        BOOL now = ip.row == e.index;
        CGFloat W = tv.bounds.size.width;
        UIView *back = [c.contentView viewWithTag:kQBack];
        UIImageView *art = (UIImageView *)[c.contentView viewWithTag:kQArt];
        UILabel *t1 = (UILabel *)[c.contentView viewWithTag:kQTitle], *t2 = (UILabel *)[c.contentView viewWithTag:kQSub];
        back.frame = CGRectMake(0, 0, W, 60);
        back.backgroundColor = now ? k.secondaryContainer : UIColor.clearColor;
        art.frame = CGRectMake(8, 6, 48, 48);
        t1.frame = CGRectMake(68, 10, W - 76, 20);
        t2.frame = CGRectMake(68, 31, W - 76, 18);
        t1.text = [tr[@"title"] isKindOfClass:NSString.class] ? tr[@"title"] : @"—";
        t2.text = CLDMusicAuthor(tr ?: @{}) ?: @"";
        t1.textColor = now ? k.onSecondaryContainer : k.onSurface;
        t2.textColor = k.onSurfaceVariant;
        art.backgroundColor = k.surfaceHigh;
        art.tintColor = k.onSurfaceVariant;
        art.contentMode = UIViewContentModeCenter;
        art.image = [UIImage systemImageNamed:@"music.note"];
        NSString *want = CLDMusicTrackKey(tr);
        art.accessibilityIdentifier = want;
        if (tr) CLDMusicCoverFor(tr, ^(UIImage *img) {
            if (!img || ![art.accessibilityIdentifier isEqualToString:want]) return;
            art.contentMode = UIViewContentModeScaleAspectFill;
            art.image = img;
        });
        return c;
    }
    // 22.12 (the reference's lyricRow): timed lines 24 bold (8 above and below), untimed 20 (4); their Latin letters above in
    // 14 / 13 and the translation under in 14, both at 0.7; a timed line at 0.4 until it is sung
    UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    c.backgroundColor = UIColor.clearColor;
    c.selectionStyle = UITableViewCellSelectionStyleNone;
    NSDictionary *row = (NSUInteger)ip.row < _rows.count ? _rows[(NSUInteger)ip.row] : nil;
    NSString *kind = row[@"k"];
    CGFloat w = tv.bounds.size.width - 16;
    if ([kind isEqualToString:@"label"] || [kind isEqualToString:@"credit"]) {
        BOOL label = [kind isEqualToString:@"label"];
        UILabel *l = [UILabel new];
        UIFont *f = CLDTTFont(label ? 13 : 12, label ? UIFontWeightBold : UIFontWeightRegular);
        l.attributedText = [[NSAttributedString alloc] initWithString:row[@"w"] ?: @"" attributes:@{
            NSFontAttributeName: f, NSKernAttributeName: @(label ? 13 * 0.06 : 0),
            NSForegroundColorAttributeName: label ? k.primary : k.onSurfaceVariant }];
        l.frame = CGRectMake(8, label ? 6 : 24, w, ceil(f.lineHeight));
        [c.contentView addSubview:l];
        return c;
    }
    if (![kind isEqualToString:@"line"]) return c;   // a gap
    BOOL timed = _lines.count > 0;
    NSString *ru = [self latinFor:row], *tr = [self translationFor:row];
    CGFloat y = timed ? 8 : 4;
    UIColor *soft = [k.onSurface colorWithAlphaComponent:0.7];
    if (ru.length) {
        UILabel *r = [UILabel new];
        r.numberOfLines = 0; r.font = CLDTTFont(timed ? 14 : 13, UIFontWeightSemibold); r.textColor = soft; r.text = ru;
        CGFloat h = CLDTextHeight(ru, r.font, w, 0);
        r.frame = CGRectMake(8, y, w, h);
        y += h + 1;
        [c.contentView addSubview:r];
    }
    UILabel *m = [UILabel new];
    m.numberOfLines = 0;
    UIFont *mf = CLDTTFont(timed ? 24 : 20, UIFontWeightBold);
    NSMutableParagraphStyle *ps = [NSMutableParagraphStyle new];
    ps.lineSpacing = timed ? 2 : 3;
    m.attributedText = [[NSAttributedString alloc] initWithString:row[@"w"] ?: @"" attributes:@{
        NSFontAttributeName: mf, NSParagraphStyleAttributeName: ps, NSForegroundColorAttributeName: k.onSurface }];
    CGFloat mh = CLDTextHeight(row[@"w"], mf, w, ps.lineSpacing);
    m.frame = CGRectMake(8, y, w, mh);
    y += mh;
    [c.contentView addSubview:m];
    if (tr.length) {
        UILabel *t2 = [UILabel new];
        t2.numberOfLines = 0; t2.font = CLDTTFont(14, UIFontWeightRegular); t2.textColor = soft; t2.text = tr;
        t2.frame = CGRectMake(8, y + 2, w, CLDTextHeight(tr, t2.font, w, 0));
        [c.contentView addSubview:t2];
    }
    if (timed) c.contentView.alpha = ip.row == _lineNow ? 1 : 0.4;
    return c;
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    CLDMusicEngine *e = CLDMusicEngine.shared;
    if (_mode == 2) { e.index = ip.row; [e start]; [tv reloadData]; return; }
    // 22.12 (the reference): a timed line plays from its moment, and the music goes on if it was paused
    NSDictionary *row = _mode == 1 && (NSUInteger)ip.row < _rows.count ? _rows[(NSUInteger)ip.row] : nil;
    if ([row[@"t"] respondsToSelector:@selector(doubleValue)] && e.player) {
        _userScrollAt = 0;
        [e seekToTime:[row[@"t"] doubleValue]];
        if (!e.player.playing) [e toggle];
    }
}
- (void)toggle { [[UIImpactFeedbackGenerator new] impactOccurred]; [CLDMusicEngine.shared toggle]; }
- (void)prev { [CLDMusicEngine.shared step:-1]; }
- (void)next { [CLDMusicEngine.shared step:1]; }
- (void)shuffleTap { [[UISelectionFeedbackGenerator new] selectionChanged]; CLDMusicEngine.shared.shuffle = !CLDMusicEngine.shared.shuffle; [self refresh]; }
- (void)repeatTap { [[UISelectionFeedbackGenerator new] selectionChanged]; CLDMusicEngine.shared.repeat = !CLDMusicEngine.shared.repeat; [self refresh]; }
- (void)closeTap {
    if (_closing) return;
    _closing = YES;
    if (UIAccessibilityIsReduceMotionEnabled() || !self.view.window) { [self dismissViewControllerAnimated:NO completion:nil]; return; }
    [self roundTop:YES];
    CGFloat H = self.view.bounds.size.height;
    UIViewPropertyAnimator *down = [[UIViewPropertyAnimator alloc] initWithDuration:0.24
        timingParameters:[[UICubicTimingParameters alloc] initWithControlPoint1:CGPointMake(0.33, 0.66) controlPoint2:CGPointMake(0.66, 1)]];
    [down addAnimations:^{ self.view.transform = CGAffineTransformMakeTranslation(0, H); }];
    [down addCompletion:^(__unused UIViewAnimatingPosition pos) { [self dismissViewControllerAnimated:NO completion:nil]; }];
    [down startAnimation];
}
- (void)ambientTap { [CLDSettings.shared setBool:!self.ambientOn forKey:@"music.ambient"]; [self applyTones:YES]; [self refresh]; }
- (void)likeTap {
    NSDictionary *t = [CLDMusicEngine.shared current];
    if (!t) return;
    [[UIImpactFeedbackGenerator new] impactOccurred];
    CLDMusicToggleLike(t, self);
    [self refresh];
}
- (void)lyricsTap { [self setMode:_mode == 1 ? 0 : 1]; }
- (void)queueTap { [self setMode:_mode == 2 ? 0 : 2]; }
- (void)profileTap {
    NSDictionary *t = [CLDMusicEngine.shared current];
    if (t) CLDMusicPutOnProfile(self, t);
}
- (void)shareTap {
    NSDictionary *t = [CLDMusicEngine.shared current];
    if (!t) return;
    NSString *a = [t[@"artist"] isKindOfClass:NSString.class] ? t[@"artist"] : @"";
    NSString *title = [t[@"title"] isKindOfClass:NSString.class] ? t[@"title"] : @"";
    // 22.12 (the reference's TuneScreen.share): «Название - Исполнитель» and the track's link where it came from
    NSString *yt = [t[@"yt"] isKindOfClass:NSString.class] ? t[@"yt"] : nil, *sc = [t[@"sc"] isKindOfClass:NSString.class] ? t[@"sc"] : nil;
    NSString *tid = [t[@"id"] isKindOfClass:NSString.class] && [t[@"id"] hasPrefix:@"tt:"] ? [t[@"id"] substringFromIndex:3] : nil;
    NSString *link = yt.length ? [@"https://music.youtube.com/watch?v=" stringByAppendingString:yt]
                   : sc.length ? [@"https://api.soundcloud.com/tracks/" stringByAppendingString:sc]
                   : tid.length && [tid rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location == NSNotFound
                     ? [@"https://www.tiktok.com/music/-" stringByAppendingString:tid] : nil;
    NSString *text = [NSString stringWithFormat:@"%@%@%@", title, a.length ? [@" - " stringByAppendingString:a] : @"", link ? [@"\n" stringByAppendingString:link] : @""];
    UIActivityViewController *vc = [[UIActivityViewController alloc] initWithActivityItems:@[text] applicationActivities:nil];
    vc.popoverPresentationController.sourceView = _share;
    [self presentViewController:vc animated:YES completion:nil];
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
@end
// 22.12 (the reference's TuneScreen: a dialog over the app): the player is shown over what is open, and comes up by itself
static void CLDMusicPresentFull(UIViewController *host) {
    while (host.presentedViewController && !host.presentedViewController.isBeingDismissed) host = host.presentedViewController;
    if (!host) return;
    CLDMusicFullVC *vc = [CLDMusicFullVC new];
    vc.modalPresentationStyle = UIModalPresentationOverFullScreen;
    vc.modalPresentationCapturesStatusBarAppearance = YES;
    [host presentViewController:vc animated:NO completion:nil];
}

#pragma mark - the small player (photo 4)

@interface CLDMusicSheet : UIView
@end
@implementation CLDMusicSheet {
    UIView *_dim, *_card, *_ring, *_grip;
    UIImageView *_cover;
    CAGradientLayer *_ringGrad;
    UILabel *_title, *_artist, *_t1, *_t2;
    CLDExpSlider *_bar;
    CLDExpButton *_play, *_back, *_fwd;
    CLDButtonGroup *_group;
    UIButton *_full, *_edit;
    BOOL _mine;
    CGFloat _dragY;
}
// 2.1.123: an M3 bottom sheet (extra-large top corners, the drag handle, a pull down closes it) with the same parts as the
// whole-screen player: the expressive slider and a standard button group whose play button changes shape with the state.
- (CLDExpButton *)button:(NSString *)sym size:(CGFloat)size label:(NSString *)label action:(SEL)a {
    CLDExpButton *b = [CLDExpButton new];
    [b setSymbol:sym size:size];
    b.accessibilityLabel = label;
    b.pressedRadius = 14;
    [b addTarget:self action:a forControlEvents:UIControlEventTouchUpInside];
    [_card addSubview:b];
    return b;
}
- (instancetype)initWithFrame:(CGRect)f mine:(BOOL)mine {
    if ((self = [super initWithFrame:f])) {
        _mine = mine;
        __unused CLDTheme *t = CLDTheme.shared;
        _dim = [[UIView alloc] initWithFrame:self.bounds];
        _dim.backgroundColor = [UIColor colorWithWhite:0 alpha:0.4];
        [_dim addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(close)]];
        [self addSubview:_dim];
        _card = [UIView new];
        _card.backgroundColor = t.surface;
        _card.layer.cornerRadius = 28;
        _card.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;
        _card.layer.cornerCurve = kCACornerCurveContinuous;
        [_card addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(pull:)]];
        [self addSubview:_card];
        _grip = [UIView new];
        _grip.backgroundColor = [t.textMuted colorWithAlphaComponent:0.4];
        _grip.layer.cornerRadius = 2;
        _grip.isAccessibilityElement = YES;
        _grip.accessibilityLabel = CLDL(@"Свернуть");
        _grip.accessibilityTraits = UIAccessibilityTraitButton;
        [_card addSubview:_grip];
        _ring = [UIView new];
        _ringGrad = [CAGradientLayer layer];
        _ringGrad.type = kCAGradientLayerConic;
        _ringGrad.startPoint = CGPointMake(0.5, 0.5); _ringGrad.endPoint = CGPointMake(1, 0.5);
        _ringGrad.colors = @[(id)t.accentBright.CGColor, (id)[t.accentBright colorWithAlphaComponent:0.25].CGColor, (id)t.accentBright.CGColor];
        [_ring.layer addSublayer:_ringGrad];
        if (!UIAccessibilityIsReduceMotionEnabled()) {
            CABasicAnimation *spin = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
            spin.toValue = @(2 * M_PI); spin.duration = 6; spin.repeatCount = HUGE_VALF;
            [_ringGrad addAnimation:spin forKey:@"spin"];
        }
        _cover = [UIImageView new]; _cover.contentMode = UIViewContentModeScaleAspectFill; _cover.clipsToBounds = YES;
        _cover.backgroundColor = [t.textPrimary colorWithAlphaComponent:0.08];
        _title = [UILabel new]; _title.font = CLDTTFont(22, UIFontWeightBold); _title.textColor = t.textPrimary; _title.numberOfLines = 2;
        _artist = [UILabel new]; _artist.font = CLDTTFont(15, UIFontWeightMedium); _artist.textColor = t.textMuted;
        _bar = [CLDExpSlider new];
        _bar.active = t.accentBright;
        _bar.inactive = [t.accentBright colorWithAlphaComponent:0.22];
        _bar.onSeek = ^(double fr) { [CLDMusicEngine.shared seekTo:fr]; };
        _bar.valueText = ^NSString *(double fr) {
            double d = CLDMusicEngine.shared.player.duration;
            return [NSString stringWithFormat:@"%@ / %@", CLDTime(d * fr), CLDTime(d)];
        };
        _t1 = [UILabel new]; _t2 = [UILabel new];
        for (UILabel *l in @[_t1, _t2]) { l.font = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightMedium]; l.textColor = t.textMuted; }
        _t2.textAlignment = NSTextAlignmentRight;
        for (UIView *v in @[_ring, _cover, _title, _artist, _bar, _t1, _t2]) [_card addSubview:v];
        _back = [self button:@"gobackward.10" size:22 label:CLDL(@"Назад на 10 секунд") action:@selector(back10)];
        _play = [self button:@"play.fill" size:26 label:CLDL(@"Играть") action:@selector(toggle)];
        _fwd = [self button:@"goforward.10" size:22 label:CLDL(@"Вперёд на 10 секунд") action:@selector(fwd10)];
        _play.squareRadius = 20;
        CGFloat lum = 0; [t.accentBright getWhite:&lum alpha:NULL];
        UIColor *ink = lum > 0.55 ? UIColor.blackColor : UIColor.whiteColor;
        for (CLDExpButton *b in @[_back, _fwd]) { b.fill = t.accentPillBg; b.ink = t.accentPillFg; [b paint]; }
        _play.fill = t.accentBright; _play.ink = ink; [_play paint];
        _group = [CLDButtonGroup new];
        _group.items = @[_back, _play, _fwd];
        _group.weights = @[@1, @1.7, @1];
        _full = [self pill:CLDL(@"Весь плеер") symbol:@"arrow.up.left.and.arrow.down.right" action:@selector(openFull)];
        _edit = [self pill:mine ? CLDL(@"Изменить") : CLDL(@"Следующий") symbol:mine ? @"slider.horizontal.3" : @"forward.end" action:@selector(second)];
        for (UIView *v in @[_full, _edit]) [_card addSubview:v];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:CLDMusicChanged object:nil];
        [self refresh];
    }
    return self;
}
- (BOOL)accessibilityPerformEscape { [self close]; return YES; }
- (UIButton *)pill:(NSString *)title symbol:(NSString *)sym action:(SEL)a {
    __unused CLDTheme *t = CLDTheme.shared;
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    UIButtonConfiguration *c = [UIButtonConfiguration filledButtonConfiguration];
    c.baseBackgroundColor = t.accentPillBg; c.baseForegroundColor = t.accentPillFg;
    c.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    c.image = [UIImage systemImageNamed:sym withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIImageSymbolWeightSemibold]];
    c.imagePadding = 8;
    c.attributedTitle = [[NSAttributedString alloc] initWithString:title attributes:@{NSFontAttributeName: CLDTTFont(15, UIFontWeightSemibold)}];
    b.configuration = c;
    [b addTarget:self action:a forControlEvents:UIControlEventTouchUpInside];
    return b;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    _dim.frame = self.bounds;
    CGFloat W = self.bounds.size.width, pad = 24, y = 36;
    _grip.frame = CGRectMake((W - 32) / 2, 14, 32, 4);
    CGFloat side = 104;
    _ring.frame = CGRectMake(pad, y, side, side);
    _ringGrad.frame = CGRectInset(_ring.bounds, -side * 0.25, -side * 0.25);
    CAShapeLayer *rm = [CAShapeLayer layer];
    UIBezierPath *outer = CLDCoverShape(@"helper", _ring.bounds) ?: [UIBezierPath bezierPathWithOvalInRect:_ring.bounds];
    rm.path = outer.CGPath;
    _ring.layer.mask = rm;
    CGRect inner = CGRectInset(_ring.frame, 6, 6);
    _cover.frame = inner;
    CAShapeLayer *cm = [CAShapeLayer layer];
    cm.path = (CLDCoverShape(@"helper", _cover.bounds) ?: [UIBezierPath bezierPathWithOvalInRect:_cover.bounds]).CGPath;
    _cover.layer.mask = cm;
    CGFloat tx = pad + side + 16;
    _title.frame = CGRectMake(tx, y + 12, W - tx - pad, 56);
    _artist.frame = CGRectMake(tx, y + 72, W - tx - pad, 20);
    y += side + 16;
    _bar.frame = CGRectMake(pad - 2, y, W - pad * 2 + 4, 44); y += 46;
    _t1.frame = CGRectMake(pad, y, 80, 16); _t2.frame = CGRectMake(W - pad - 80, y, 80, 16); y += 28;
    CGFloat gw = MIN(W - pad * 2, 300);
    _group.frame = CGRectMake((W - gw) / 2, y, gw, 64);
    [_group layoutAnimated:NO];
    y += 64 + 20;
    CGFloat bw = (W - pad * 2 - 10) / 2;
    _full.frame = CGRectMake(pad, y, bw, 48);
    _edit.frame = CGRectMake(pad + bw + 10, y, bw, 48);
    y += 48 + 16;
    CGFloat bottom = MAX(self.safeAreaInsets.bottom, 8);
    _card.frame = CGRectMake(0, self.bounds.size.height - y - bottom + MAX(0, _dragY), W, y + bottom);
}
// a pull down moves the sheet with the finger; far or fast enough closes it, otherwise it springs back
- (void)pull:(UIPanGestureRecognizer *)g {
    CGFloat dy = [g translationInView:self].y;
    if (g.state == UIGestureRecognizerStateChanged) { _dragY = MAX(0, dy); [self setNeedsLayout]; [self layoutIfNeeded]; return; }
    if (g.state != UIGestureRecognizerStateEnded && g.state != UIGestureRecognizerStateCancelled) return;
    if (g.state == UIGestureRecognizerStateEnded && (dy > _card.bounds.size.height * 0.3 || [g velocityInView:self].y > 900)) { [self close]; return; }
    _dragY = 0;
    CLDSpring(kSpringDefault, ^{ [self setNeedsLayout]; [self layoutIfNeeded]; });
}
- (void)refresh {
    CLDMusicEngine *e = CLDMusicEngine.shared;
    NSDictionary *t = [e current];
    _title.text = t[@"title"] ?: @"";
    _artist.text = CLDMusicAuthor(t) ?: @"";
    double d = e.player.duration, c = e.player.currentTime;
    _bar.progress = d > 0 ? c / d : 0;
    _t1.text = CLDTime(c); _t2.text = [@"-" stringByAppendingString:CLDTime(d - c)];
    BOOL playing = e.player.playing;
    [_play setSymbol:e.loading && !playing ? @"hourglass" : playing ? @"pause.fill" : @"play.fill" size:26];
    _play.accessibilityLabel = playing ? CLDL(@"Пауза") : CLDL(@"Играть");
    [_play setOn:playing || e.loading animated:YES];
    __weak UIImageView *wc = _cover;
    CLDMusicCoverFor(t, ^(UIImage *img) { wc.image = img; });
}
- (void)toggle { [[UIImpactFeedbackGenerator new] impactOccurred]; [CLDMusicEngine.shared toggle]; }
- (void)back10 { [CLDMusicEngine.shared seekBy:-10]; }
- (void)fwd10 { [CLDMusicEngine.shared seekBy:10]; }
- (UIViewController *)top {
    UIViewController *top = self.window.rootViewController;
    while (top.presentedViewController) top = top.presentedViewController;
    return top;
}
- (void)openFull {
    UIViewController *top = [self top];
    [self close];
    CLDMusicPresentFull(top);
}
void CLDMusicEdit(UIViewController *host);
- (void)second {
    if (_mine) { UIViewController *top = [self top]; [self close]; CLDMusicEdit(top); }
    else [CLDMusicEngine.shared step:1];
}
- (void)close {
    [UIView animateWithDuration:0.22 animations:^{
        self.alpha = 0;
        self->_card.transform = CGAffineTransformMakeTranslation(0, MIN(120, self->_card.bounds.size.height / 3));
    } completion:^(__unused BOOL f) { [self removeFromSuperview]; }];
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
@end

// The profile's picture: the biggest square picture in the top of the header.
static UIView *CLDHeaderPicture(UIView *header) {
    UIView *best = nil;
    CGFloat most = 0;
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:header];
    for (NSUInteger n = 0; n < q.count && n < 300; n++) {
        UIView *v = q[n];
        CGSize s = v.bounds.size;
        if ([v isKindOfClass:UIImageView.class] && s.width >= 56 && s.width <= 200 && fabs(s.width - s.height) < 2 && s.width > most) { most = s.width; best = v; }
        [q addObjectsFromArray:v.subviews];
    }
    return best.superview ?: best;
}

void CLDMusicOpen(NSString *uid, NSString *nick, NSUInteger index, UIView *header) {
    NSArray *tracks = gLists[uid];
    UIWindow *win = header.window;
    if (!tracks.count || !win) return;
    CLDMusicEngine *e = CLDMusicEngine.shared;
    // 22.12: by the track itself — shuffle mixes the queue after the current one, so its place may differ from the profile's
    NSString *want = index < tracks.count ? CLDMusicTrackKey(tracks[index]) : @"";
    if (![e.uid isEqualToString:uid] || ![CLDMusicTrackKey([e current]) isEqualToString:want] || !e.player) [e playTracks:tracks uid:uid nick:nick index:(NSInteger)index];
    else if (!e.player.playing) [e toggle];
    e.pulseView = CLDHeaderPicture(header);
    BOOL mine = [uid isEqualToString:CLDRegistry.shared.currentUID ?: @""];
    CLDMusicSheet *s = [[CLDMusicSheet alloc] initWithFrame:win.bounds mine:mine];
    s.alpha = 0;
    [win addSubview:s];
    [UIView animateWithDuration:0.25 animations:^{ s.alpha = 1; }];
}
BOOL CLDMusicLoadingFor(NSString *uid) { CLDMusicEngine *e = CLDMusicEngine.shared; return [e.uid isEqualToString:uid ?: @""] && e.loading && !e.player.playing; }
BOOL CLDMusicPlayingFor(NSString *uid) { CLDMusicEngine *e = CLDMusicEngine.shared; return [e.uid isEqualToString:uid ?: @""] && e.player.playing; }

#pragma mark - your own playlist

static void CLDMusicCall(NSString *method, NSString *path, NSData *body, NSString *type, void (^done)(NSInteger code, NSDictionary *j)) {
    NSString *me = CLDRegistry.shared.currentUID, *proof = me.length ? CLDVerifyToken(me) : nil;
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:[kMusicBase stringByAppendingString:path]]];
    r.HTTPMethod = method;
    r.timeoutInterval = 60;
    if (type) [r setValue:type forHTTPHeaderField:@"content-type"];
    if (proof.length) [r setValue:proof forHTTPHeaderField:@"x-skytok-verify"];
    r.HTTPBody = body;
    [[NSURLSession.sharedSession dataTaskWithRequest:r completionHandler:^(NSData *d, NSURLResponse *resp, __unused NSError *e) {
        NSInteger code = [resp isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        id j = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{ done(code, [j isKindOfClass:NSDictionary.class] ? j : nil); });
    }] resume];
}
static NSString *CLDMusicError(NSInteger code, NSDictionary *j) {
    NSString *e = [j[@"error"] isKindOfClass:NSString.class] ? j[@"error"] : @"";
    if ([e isEqualToString:@"verify_required"] || code == 401) return CLDL(@"Сначала подтверди аккаунт в «Моих значках».");
    if ([e isEqualToString:@"no_account"]) return CLDL(@"Сначала войди в SkyStore через SkyTok: музыка хранится в аккаунте SkyStore.");
    if ([e isEqualToString:@"bad_mp3"]) return CLDL(@"Нужен файл MP3.");
    if ([e isEqualToString:@"bad_audio"]) return CLDL(@"Звук не читается. Нужен файл MP3 или M4A.");
    if (code == 503) return CLDL(@"Сервер сейчас занят другими треками. Попробуй через минуту.");
    if ([e isEqualToString:@"too_long"]) return CLDL(@"Трек длиннее 2 минут.");
    if (code == 413) return CLDL(@"Файл больше 15 МБ.");
    if (code == 429) return CLDL(@"На сегодня загрузок хватит, попробуй завтра.");
    if ([e isEqualToString:@"bad_image"]) return CLDL(@"Обложка должна быть картинкой JPEG или PNG.");
    if (code == 0) return CLDL(@"Нет связи с сервером. Попробуй ещё раз.");
    return CLDL(@"Не получилось сохранить. Попробуй позже.");
}
// 2.1.76 (server 06.12): M4A/AAC too, up to 15 MB; anything longer than 2 minutes the server cuts to its first 2 minutes as
// MP3. At most two recodings run at once: «503 busy {wait}» is waited out and tried again, a few times.
static void CLDMusicUpload(NSData *audio, NSString *mime, NSInteger tries, void (^done)(NSInteger code, NSDictionary *j)) {
    NSString *me = CLDRegistry.shared.currentUID;
    CLDMusicCall(@"POST", [NSString stringWithFormat:@"/music/%@/track", me], audio, mime, ^(NSInteger code, NSDictionary *j) {
        if (code == 503 && tries < 4) {
            double wait = [j[@"wait"] respondsToSelector:@selector(doubleValue)] ? [j[@"wait"] doubleValue] : 5;
            wait = MIN(30, MAX(2, wait));
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(wait * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ CLDMusicUpload(audio, mime, tries + 1, done); });
            return;
        }
        done(code, j);
    });
}
static NSString *CLDMusicMime(NSString *name) {
    return [name.pathExtension.lowercaseString isEqualToString:@"mp3"] ? @"audio/mpeg" : @"audio/mp4";
}
static void CLDMusicSay(UIViewController *host, NSString *title, NSString *msg) {
    // 2.1.129 (owner 10.12: «при добавлении трека в профиль убери значок предупреждения у «Понятно»»): a plain button
    [CLDSheet showActionsFrom:host title:title subtitle:msg actions:@[CLDL(@"Понятно")] symbols:@[@""] destructive:-1 onPick:^(__unused NSInteger i) {}];
}
// The whole list goes to the server at once; the screen follows what it answers.
static void CLDMusicSave(UIViewController *host, NSArray<NSDictionary *> *tracks, void (^then)(void)) {
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *t in tracks) {
        NSMutableDictionary *m = [NSMutableDictionary dictionaryWithDictionary:@{ @"title": t[@"title"] ?: @"", @"url": t[@"url"] ?: @"" }];
        // 2.1.87: a SoundCloud track goes as its number (2.1.78 sent it with an empty address)
        if ([t[@"sc"] isKindOfClass:NSString.class] && [t[@"sc"] length]) { m[@"sc"] = t[@"sc"]; [m removeObjectForKey:@"url"]; }
        if ([t[@"cover"] isKindOfClass:NSString.class]) m[@"cover"] = t[@"cover"];
        if ([t[@"speed"] respondsToSelector:@selector(doubleValue)]) m[@"speed"] = t[@"speed"];
        [out addObject:m];
    }
    NSString *me = CLDRegistry.shared.currentUID;
    NSData *body = [NSJSONSerialization dataWithJSONObject:@{ @"tracks": out } options:0 error:nil];
    CLDMusicCall(@"PUT", [NSString stringWithFormat:@"/music/%@", me], body, @"application/json", ^(NSInteger code, NSDictionary *j) {
        if (code != 200) { CLDMusicSay(host, CLDL(@"Не сохранилось"), CLDMusicError(code, j)); return; }
        gLists[me] = CLDTracksOf(j);
        gListsAt[me] = @(CFAbsoluteTimeGetCurrent());
        [[gListHeaders objectForKey:me] setNeedsLayout];
        if (then) then();
    });
}

@interface CLDMusicFilePicker : NSObject <UIDocumentPickerDelegate>
@property (nonatomic, copy) void (^done)(NSURL *file);
@end
@implementation CLDMusicFilePicker
- (void)documentPicker:(__unused UIDocumentPickerViewController *)c didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls { if (self.done) self.done(urls.firstObject); self.done = nil; }
- (void)documentPickerWasCancelled:(__unused UIDocumentPickerViewController *)c { self.done = nil; }
@end
static CLDMusicFilePicker *gMusicPicker;

static void CLDMusicAddTrack(UIViewController *host, void (^then)(void)) {
    if (!CLDVerifyToken(CLDRegistry.shared.currentUID)) { CLDVerifyPresent(host, ^(BOOL ok) { if (ok) CLDMusicAddTrack(host, then); }); return; }
    NSMutableArray<UTType *> *types = [NSMutableArray arrayWithObjects:UTTypeMP3, UTTypeMPEG4Audio, nil];
    for (NSString *ext in @[@"mp3", @"m4a", @"aac"]) { UTType *t = [UTType typeWithFilenameExtension:ext]; if (t && ![types containsObject:t]) [types addObject:t]; }
    UIDocumentPickerViewController *p = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:types asCopy:YES];
    gMusicPicker = [CLDMusicFilePicker new];
    p.delegate = gMusicPicker;
    gMusicPicker.done = ^(NSURL *file) {
        NSData *d = file ? [NSData dataWithContentsOfURL:file] : nil;
        if (!d.length) return;
        if (d.length > 15 * 1024 * 1024) { CLDMusicSay(host, CLDL(@"Не подходит"), CLDL(@"Файл больше 15 МБ.")); return; }
        NSString *me = CLDRegistry.shared.currentUID;
        CLDMusicUpload(d, CLDMusicMime(file.lastPathComponent), 0, ^(NSInteger code, NSDictionary *j) {
            NSString *url = [j[@"url"] isKindOfClass:NSString.class] ? j[@"url"] : nil;
            if (code != 200 || !url) { CLDMusicSay(host, CLDL(@"Трек не загрузился"), CLDMusicError(code, j)); return; }
            NSString *name = [file.lastPathComponent stringByDeletingPathExtension] ?: CLDL(@"Мой трек");
            if (name.length > 80) name = [name substringToIndex:80];
            NSMutableArray *list = [NSMutableArray arrayWithArray:gLists[me] ?: @[]];
            [list addObject:@{ @"title": name, @"url": url, @"speed": @1 }];
            CLDMusicSave(host, list, then);
        });
    };
    // 2.1.79 (owner: «не работает импорт музыки в MP3, просто не нажимается ничего»): shown from a panel that was still
    // closing, the system window never came up; it goes through the helper that waits for the scene to be free
    [CLDPickerHost present:p from:host];
}

static void CLDMusicTrackMenu(UIViewController *host, NSUInteger i);
void CLDMusicEdit(UIViewController *host) {
    NSString *me = CLDRegistry.shared.currentUID;
    if (!me.length || !host) return;
    CLDMusicFor(me, nil);
    NSArray<NSDictionary *> *list = gLists[me] ?: @[];
    CLDPanel *p = [[CLDPanel withTitle:CLDL(@"Музыка в профиле")] subtitle:CLDL(@"До 20 треков MP3, каждый до 2 минут. Слышат все с SkyTok, кто откроет твой профиль.")];
    [list enumerateObjectsUsingBlock:^(NSDictionary *t, NSUInteger i, __unused BOOL *stop) {
        double sp = [t[@"speed"] respondsToSelector:@selector(doubleValue)] ? [t[@"speed"] doubleValue] : 1;
        NSString *detail = [NSString stringWithFormat:@"%@ · ×%.2g", CLDTime([t[@"dur"] doubleValue]), sp];
        [p item:@"music.note" title:t[@"title"] ?: @"—" detail:detail tap:^{ CLDMusicTrackMenu(host, i); }];
    }];
    if (list.count < 20) [p item:@"plus" title:CLDL(@"Добавить трек") detail:CLDL(@"MP3 или M4A до 15 МБ, длиннее 2 минут обрежется") tap:^{ CLDMusicAddTrack(host, ^{ CLDMusicEdit(host); }); }];
    [p quiet:CLDL(@"Готово") tap:nil];
    [p show];
}
static void CLDMusicTrackMenu(UIViewController *host, NSUInteger i) {
    NSString *me = CLDRegistry.shared.currentUID;
    NSArray<NSDictionary *> *list = gLists[me];
    if (i >= list.count) return;
    NSDictionary *t = list[i];
    void (^put)(NSDictionary *) = ^(NSDictionary *nt) {
        NSMutableArray *m = [list mutableCopy];
        m[i] = nt;
        CLDMusicSave(host, m, ^{ CLDMusicEdit(host); });
    };
    CLDPanel *p = [CLDPanel withTitle:t[@"title"] ?: @"—"];
    [p item:@"pencil" title:CLDL(@"Название") detail:nil tap:^{
        CLDPanel *q = [CLDPanel withTitle:CLDL(@"Название трека")];
        UITextField *f = [q field:CLDL(@"Название") text:t[@"title"]];
        __weak UITextField *wf = f;
        [q primary:CLDL(@"Сохранить") keepOpen:NO tap:^{
            NSString *s = [wf.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            if (!s.length) return;
            NSMutableDictionary *nt = [t mutableCopy]; nt[@"title"] = s.length > 80 ? [s substringToIndex:80] : s; put(nt);
        }];
        [q quiet:CLDL(@"Отмена") tap:nil];
        [q show];
    }];
    [p item:@"photo" title:CLDL(@"Обложка") detail:nil tap:^{
        CLDPickPhoto(host, ^(UIImage *img) {
            if (!img) return;
            CGFloat side = MIN(img.size.width, img.size.height), k = 600 / MAX(side, 1);
            UIImage *sq = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(600, 600)] imageWithActions:^(__unused UIGraphicsImageRendererContext *c) {
                [img drawInRect:CGRectMake(-(img.size.width - side) / 2 * k, -(img.size.height - side) / 2 * k, img.size.width * k, img.size.height * k)];
            }];
            NSData *jpg = UIImageJPEGRepresentation(sq, 0.85);
            CLDMusicCall(@"POST", [NSString stringWithFormat:@"/music/%@/cover", me], jpg, @"image/jpeg", ^(NSInteger code, NSDictionary *j) {
                NSString *url = [j[@"url"] isKindOfClass:NSString.class] ? j[@"url"] : nil;
                if (code != 200 || !url) { CLDMusicSay(host, CLDL(@"Обложка не загрузилась"), CLDMusicError(code, j)); return; }
                NSMutableDictionary *nt = [t mutableCopy]; nt[@"cover"] = url; put(nt);
            });
        });
    }];
    [p item:@"speedometer" title:CLDL(@"Скорость") detail:[NSString stringWithFormat:@"×%.2g", [t[@"speed"] doubleValue] ?: 1] tap:^{
        CLDPanel *q = [CLDPanel withTitle:CLDL(@"Скорость")];
        for (NSNumber *v in @[@0.5, @0.75, @1, @1.25, @1.5, @2]) {
            [q option:[NSString stringWithFormat:@"×%.2g", v.doubleValue] chosen:fabs(([t[@"speed"] doubleValue] ?: 1) - v.doubleValue) < 0.01 stay:NO tap:^{
                NSMutableDictionary *nt = [t mutableCopy]; nt[@"speed"] = v; put(nt);
            }];
        }
        [q show];
    }];
    if (i > 0) [p item:@"arrow.up" title:CLDL(@"Выше") detail:nil tap:^{
        NSMutableArray *m = [list mutableCopy]; [m exchangeObjectAtIndex:i withObjectAtIndex:i - 1];
        CLDMusicSave(host, m, ^{ CLDMusicEdit(host); });
    }];
    [p danger:@"trash" title:CLDL(@"Удалить трек") detail:nil tap:^{
        NSMutableArray *m = [list mutableCopy]; [m removeObjectAtIndex:i];
        CLDMusicSave(host, m, ^{ CLDMusicEdit(host); });
    }];
    [p quiet:CLDL(@"Назад") tap:^{ CLDMusicEdit(host); }];
    [p show];
}

// 2.1.74 (owner: «где собственно плеер? сделай, что в него можно зайти через меню мода, и кнопку музыки вместо «Друзья»»):
// the big player for what plays now; with nothing playing, your own playlist from its start; with none, its editor.
void CLDMusicOpenPlayer(UIViewController *host) {
    if (!host) return;
    CLDMusicEngine *e = CLDMusicEngine.shared;
    if (!e.tracks.count) {
        NSString *me = CLDRegistry.shared.currentUID;
        NSArray *mine = CLDMusicFor(me, nil);
        if (!mine.count) { CLDMusicEdit(host); return; }
        [e playTracks:mine uid:me nick:[CLDRegistry.shared currentUsername] index:0];
    }
    CLDMusicPresentFull(host);
}

// 2.1.74 (owner: «сделай возможность добавлять музыку напрямую из видео в TikTok себе в плейлист»): the video's sound (its
// music.playURL — an M4A or MP3), its name and its cover go to your playlist. The server cuts it to 2 minutes.
static NSString *CLDMusicURLOf(id model, NSString *key) {
    id m = nil;
    @try { m = [model respondsToSelector:NSSelectorFromString(key)] ? [model valueForKey:key] : nil; } @catch (__unused NSException *e) {}
    for (NSString *lk in @[@"originURLList", @"URLList", @"urlList"]) {
        id list = nil;
        @try { list = [m respondsToSelector:NSSelectorFromString(lk)] ? [m valueForKey:lk] : nil; } @catch (__unused NSException *e) {}
        if ([list isKindOfClass:NSArray.class]) for (id u in list) if ([u isKindOfClass:NSString.class] && [u hasPrefix:@"http"]) return u;
    }
    return nil;
}
void CLDMusicAddFromVideo(id aweme, UIViewController *host) {
    id music = nil;
    @try { music = [aweme valueForKey:@"music"]; } @catch (__unused NSException *e) {}
    NSString *audio = CLDMusicURLOf(music, @"playURL"), *cover = CLDMusicURLOf(music, @"coverMedium") ?: CLDMusicURLOf(music, @"coverThumb");
    NSString *title = nil, *author = nil;
    @try { title = [music valueForKey:@"musicName"]; author = [music valueForKey:@"authorName"]; } @catch (__unused NSException *e) {}
    if (![title isKindOfClass:NSString.class] || !title.length) title = CLDL(@"Звук из TikTok");
    if ([author isKindOfClass:NSString.class] && author.length) title = [NSString stringWithFormat:@"%@ — %@", title, author];
    if (title.length > 80) title = [title substringToIndex:80];
    if (!audio || !host) { CLDMusicSay(host, CLDL(@"Не получилось"), CLDL(@"У этого видео нет звука, который можно взять.")); return; }
    NSString *me = CLDRegistry.shared.currentUID;
    if (!CLDVerifyToken(me)) { CLDVerifyPresent(host, ^(BOOL ok) { if (ok) CLDMusicAddFromVideo(aweme, host); }); return; }
    [[NSURLSession.sharedSession dataTaskWithURL:[NSURL URLWithString:audio] completionHandler:^(NSData *d, NSURLResponse *r, __unused NSError *e) {
        NSString *mime = [r.MIMEType containsString:@"mpeg"] || [audio.lowercaseString containsString:@".mp3"] ? @"audio/mpeg" : @"audio/mp4";
        dispatch_async(dispatch_get_main_queue(), ^{
            if (d.length < 1000) { CLDMusicSay(host, CLDL(@"Не получилось"), CLDL(@"Звук не скачался. Попробуй ещё раз.")); return; }
            if (d.length > 15 * 1024 * 1024) { CLDMusicSay(host, CLDL(@"Не подходит"), CLDL(@"Звук этого видео больше 15 МБ.")); return; }
            CLDMusicUpload(d, mime, 0, ^(NSInteger code, NSDictionary *j) {
                NSString *url = [j[@"url"] isKindOfClass:NSString.class] ? j[@"url"] : nil;
                if (code != 200 || !url) { CLDMusicSay(host, CLDL(@"Трек не загрузился"), CLDMusicError(code, j)); return; }
                void (^finish)(NSString *) = ^(NSString *coverURL) {
                    NSMutableArray *list = [NSMutableArray arrayWithArray:gLists[me] ?: @[]];
                    NSMutableDictionary *t = [@{ @"title": title, @"url": url, @"speed": @1 } mutableCopy];
                    if (coverURL) t[@"cover"] = coverURL;
                    [list addObject:t];
                    CLDMusicSave(host, list, ^{
                        [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
                        [CLDSheet showActionsFrom:host title:CLDL(@"Добавлено в твою музыку") subtitle:title actions:@[CLDL(@"Открыть плеер"), CLDL(@"Понятно")]
                                          symbols:@[@"music.note.list", @"checkmark"] destructive:-1 onPick:^(NSInteger i) { if (i == 0) CLDMusicOpenPlayer(host); }];
                    });
                };
                if (!cover) { finish(nil); return; }
                [[NSURLSession.sharedSession dataTaskWithURL:[NSURL URLWithString:cover] completionHandler:^(NSData *cd, __unused NSURLResponse *cr, __unused NSError *ce) {
                    UIImage *img = cd.length ? [UIImage imageWithData:cd] : nil;
                    NSData *jpg = img ? UIImageJPEGRepresentation(img, 0.85) : nil;
                    dispatch_async(dispatch_get_main_queue(), ^{
                        if (!jpg) { finish(nil); return; }
                        CLDMusicCall(@"POST", [NSString stringWithFormat:@"/music/%@/cover", me], jpg, @"image/jpeg", ^(NSInteger c2, NSDictionary *j2) {
                            finish(c2 == 200 && [j2[@"url"] isKindOfClass:NSString.class] ? j2[@"url"] : nil);
                        });
                    });
                }] resume];
            });
        });
    }] resume];
}

#pragma mark - for the music tab (CLDMusicHub.m, 2.1.78)

void CLDMusicPlayList(NSArray<NSDictionary *> *tracks, NSInteger index, NSString *from);

#pragma mark - 2.1.133: the player on TikTok's sound page (CLDSoundPage.x)

// The reference's block under a sound page's header (owner 11.12, Saved 320560/320561): the wavy bar with the times, back
// 10 s · play · ahead 10 s (the play button a rounded square while it plays), «В мою музыку» and «В профиль»; the colours
// are the cover's, a dark or a light scheme as TikTok's page is. It plays TikTok's own file of the sound in the mod's
// player (the music tab, the lock screen) and follows it.
NSDictionary *CLDMusicTrackFromMusicModel(id music);   // CLDMusicHub.m
static const CGFloat kSoundBlockH = 190;

static CLDPlayerTones *CLDTonesLight(UIColor *seed) {
    CGFloat h = 0, s = 0, b = 0, a = 1;
    if (!seed || ![seed getHue:&h saturation:&s brightness:&b alpha:&a]) s = 0;
    CGFloat c = MIN(1, s / 0.35);
    UIColor *(^tone)(CGFloat, CGFloat) = ^UIColor *(CGFloat sat, CGFloat bri) { return [UIColor colorWithHue:h saturation:sat * c brightness:bri alpha:1]; };
    CLDPlayerTones *t = [CLDPlayerTones new];
    t.surface = tone(0.04, 0.99);
    t.surfaceHigh = tone(0.08, 0.94);
    t.primary = tone(0.75, 0.46);
    t.onPrimary = UIColor.whiteColor;
    t.primaryContainer = tone(0.30, 0.90);
    t.onPrimaryContainer = tone(0.85, 0.22);
    t.secondaryContainer = tone(0.16, 0.91);
    t.onSecondaryContainer = tone(0.55, 0.20);
    t.onSurface = tone(0.10, 0.11);
    t.onSurfaceVariant = tone(0.12, 0.36);
    return t;
}

@interface CLDSoundBlock : UIView
@property (nonatomic, copy) NSDictionary *track;
@property (nonatomic, weak) UIView *page;
- (void)setModel:(id)m;
@end
@implementation CLDSoundBlock {
    CLDWaveBar *_bar;
    UILabel *_t1, *_t2;
    CLDExpButton *_back, *_play, *_fwd, *_like, *_profile;
    CLDPlayerTones *_tones;
    UIColor *_seed;
    NSTimer *_timer;
    __weak id _modelSeen;
    int _playShown, _likeShown;    // -1: not drawn yet
    int _mineShown;                // 21.12: -1 not drawn; 1 — this sound is the player's
    BOOL _dark;
}
- (CLDExpButton *)button:(NSString *)sym size:(CGFloat)size label:(NSString *)label action:(SEL)a {
    CLDExpButton *b = [CLDExpButton new];
    [b setSymbol:sym size:size];
    b.accessibilityLabel = label;
    [b addTarget:self action:a forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:b];
    return b;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        _playShown = _likeShown = _mineShown = -1;
        _bar = [CLDWaveBar new];
        __weak typeof(self) ws = self;
        _bar.onSeek = ^(double fr) { [ws seek:fr]; };
        [self addSubview:_bar];
        _t1 = [UILabel new]; _t2 = [UILabel new];
        for (UILabel *l in @[_t1, _t2]) { l.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightMedium]; [self addSubview:l]; }
        _t2.textAlignment = NSTextAlignmentRight;
        _back = [self button:@"gobackward.10" size:22 label:CLDL(@"Назад на 10 секунд") action:@selector(back10)];
        _fwd = [self button:@"goforward.10" size:22 label:CLDL(@"Вперёд на 10 секунд") action:@selector(fwd10)];
        _play = [self button:@"play.fill" size:28 label:CLDL(@"Играть") action:@selector(playTap)];
        _play.squareRadius = 22;
        _like = [self button:@"heart" size:16 label:CLDL(@"В мою музыку") action:@selector(likeTap)];
        _like.word.text = CLDL(@"В мою музыку");
        _profile = [self button:@"person.crop.circle" size:16 label:CLDL(@"В профиль") action:@selector(profileTap)];
        _profile.word.text = CLDL(@"В профиль");
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:CLDMusicChanged object:nil];
    }
    return self;
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; [_timer invalidate]; }
- (void)didMoveToWindow {
    [super didMoveToWindow];
    [_timer invalidate]; _timer = nil;
    if (!self.window) return;
    __weak typeof(self) ws = self;
    _timer = [NSTimer scheduledTimerWithTimeInterval:0.5 repeats:YES block:^(NSTimer *t) { if (!ws) [t invalidate]; else [ws refresh]; }];
    [self paintTones];
    [self refresh];
}
- (void)traitCollectionDidChange:(UITraitCollection *)prev {
    [super traitCollectionDidChange:prev];
    [self paintTones];
}
- (void)setModel:(id)m {
    if (m == _modelSeen) return;
    _modelSeen = m;
    NSDictionary *t = CLDMusicTrackFromMusicModel(m);
    if (!t || [CLDMusicTrackKey(t) isEqualToString:CLDMusicTrackKey(self.track)]) return;
    self.track = t;
    _seed = nil;
    _playShown = _likeShown = _mineShown = -1;
    [self paintTones];
    [self refresh];
    __weak typeof(self) ws = self;
    NSString *key = CLDMusicTrackKey(t);
    CLDMusicCoverFor(t, ^(UIImage *img) {
        CLDSoundBlock *me = ws;
        if (!me || !img || ![CLDMusicTrackKey(me.track) isEqualToString:key]) return;
        me->_seed = CLDCoverSeed(img);
        [UIView animateWithDuration:0.35 animations:^{ [me paintTones]; }];
    });
}
- (void)paintTones {
    _dark = (self.page ?: self).traitCollection.userInterfaceStyle != UIUserInterfaceStyleLight;
    UIColor *seed = _seed ?: CLDTheme.shared.accentBright;
    CLDPlayerTones *k = _tones = _dark ? CLDTonesFrom(seed) : CLDTonesLight(seed);
    _bar.ink = k.primary;
    _t1.textColor = _t2.textColor = k.onSurfaceVariant;
    for (CLDExpButton *b in @[_back, _fwd]) { b.fill = UIColor.clearColor; b.ink = k.onSurface; }
    _play.fill = k.primary; _play.ink = k.onPrimary; _play.onFill = k.primary; _play.onInk = k.onPrimary;
    for (CLDExpButton *b in @[_like, _profile]) { b.fill = k.secondaryContainer; b.ink = k.onSecondaryContainer; b.onFill = k.primaryContainer; b.onInk = k.onPrimaryContainer; }
    for (CLDExpButton *b in @[_back, _fwd, _play, _like, _profile]) [b paint];
    [_bar setNeedsLayout];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width, mid = W / 2;
    _bar.frame = CGRectMake(0, 0, W, 28);
    _t1.frame = CGRectMake(6, 28, 90, 16);
    _t2.frame = CGRectMake(W - 96, 28, 90, 16);
    _play.frame = CGRectMake(mid - 36, 50, 72, 72);
    _back.frame = CGRectMake(mid - 36 - 26 - 52, 60, 52, 52);
    _fwd.frame = CGRectMake(mid + 36 + 26, 60, 52, 52);
    CGFloat pw = (W - 8) / 2;
    _like.frame = CGRectMake(0, 134, pw, 48);
    _profile.frame = CGRectMake(W - pw, 134, pw, 48);
}
- (BOOL)mine {
    NSString *k = CLDMusicTrackKey(self.track);
    return k.length && [CLDMusicTrackKey([CLDMusicEngine.shared current]) isEqualToString:k];
}
- (void)refresh {
    if (!self.track) return;
    CLDMusicEngine *e = CLDMusicEngine.shared;
    BOOL mine = [self mine];
    AVAudioPlayer *p = mine ? e.player : nil;
    double dur = p.duration > 0 ? p.duration : [self.track[@"dur"] doubleValue], cur = p ? p.currentTime : 0;
    _bar.progress = dur > 0 ? MAX(0, MIN(1, cur / dur)) : 0;
    _bar.playing = mine && p.playing;
    _t1.text = CLDTime(cur);
    _t2.text = [@"-" stringByAppendingString:CLDTime(MAX(0, dur - cur))];
    int playing = mine && p.playing ? 1 : 0;
    if (playing != _playShown) {
        _playShown = playing;
        [_play setSymbol:playing ? @"pause.fill" : @"play.fill" size:28];
        _play.accessibilityLabel = playing ? CLDL(@"Пауза") : CLDL(@"Играть");
        [_play setOn:playing animated:YES];   // a rounded square while it plays, round when not
    }
    // 21.12 (Saved 332854, the reference's sound page): back / ahead 10 s stand at 0.4 until this sound is the player's, the
    // way they cannot act; they come up softly when it starts
    if ((int)mine != _mineShown) {
        BOOL first = _mineShown < 0;
        _mineShown = mine;
        void (^a)(void) = ^{ self->_back.alpha = self->_fwd.alpha = mine ? 1 : 0.4; };
        if (first || !self.window || UIAccessibilityIsReduceMotionEnabled()) a(); else [UIView animateWithDuration:0.25 animations:a];
    }
    int liked = CLDMusicLiked(self.track) ? 1 : 0;
    if (liked != _likeShown) {
        BOOL first = _likeShown < 0;
        _likeShown = liked;
        [_like setSymbol:liked ? @"heart.fill" : @"heart" size:16];
        [_like setOn:liked animated:YES];
        // the reference: «В моей музыке» once it is there; the word changes in a short fade
        if (!first && self.window && !UIAccessibilityIsReduceMotionEnabled()) {
            CATransition *f = [CATransition animation];
            f.type = kCATransitionFade; f.duration = 0.2;
            [_like.word.layer addAnimation:f forKey:@"cld.word"];
        }
        _like.word.text = liked ? CLDL(@"В моей музыке") : CLDL(@"В мою музыку");
        _like.accessibilityLabel = _like.word.text;
    }
}
- (UIViewController *)host {
    UIViewController *top = self.window.rootViewController;
    while (top.presentedViewController) top = top.presentedViewController;
    return top;
}
- (void)startHere {
    // TikTok's own preview of the sound stops, the mod's player takes the sound
    @try {
        id tp = CLDSafeKV(self.page, @"audioPlayer");
        if ([tp respondsToSelector:@selector(pause)]) [tp pause];
    } @catch (__unused NSException *e) {}
    CLDMusicPlayList(@[self.track], 0, @"sound page");
    CLDLog(@"sound page: plays «%@»", self.track[@"title"] ?: @"");
}
- (void)playTap {
    [[UIImpactFeedbackGenerator new] impactOccurred];
    if ([self mine]) [CLDMusicEngine.shared toggle]; else [self startHere];
    [self refresh];
}
- (void)seek:(double)f { if ([self mine]) [CLDMusicEngine.shared seekTo:f]; else [self startHere]; }
- (void)back10 { if ([self mine]) [CLDMusicEngine.shared seekBy:-10]; [self refresh]; }
- (void)fwd10 { if ([self mine]) [CLDMusicEngine.shared seekBy:10]; [self refresh]; }
- (void)likeTap {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    // the reference: the pill squeezes to 0.9 and springs back with an overshoot (320 ms)
    if (!UIAccessibilityIsReduceMotionEnabled()) {
        _like.transform = CGAffineTransformMakeScale(0.9, 0.9);
        [UIView animateWithDuration:0.32 delay:0 usingSpringWithDamping:0.45 initialSpringVelocity:0.8 options:UIViewAnimationOptionAllowUserInteraction
                         animations:^{ self->_like.transform = CGAffineTransformIdentity; } completion:nil];
    }
    CLDMusicToggleLike(self.track, [self host]);
    _likeShown = -1;
    [self refresh];
}
- (void)profileTap { CLDMusicPutOnProfile([self host], self.track); }
@end

BOOL CLDSoundPagePlayable(id musicModel) { return CLDMusicTrackFromMusicModel(musicModel) != nil; }
CGFloat CLDSoundPageBlockHeight(void) { return kSoundBlockH; }
UIView *CLDSoundPageBlock(id musicModel, UIView *page) {
    if (!CLDMusicTrackFromMusicModel(musicModel)) return nil;
    CLDSoundBlock *b = [[CLDSoundBlock alloc] initWithFrame:CGRectMake(0, 0, 320, kSoundBlockH)];
    b.page = page;
    [b setModel:musicModel];
    return b;
}
void CLDSoundPageBlockSet(UIView *block, id musicModel) {
    if ([block isKindOfClass:CLDSoundBlock.class]) [(CLDSoundBlock *)block setModel:musicModel];
}
// 24.12 (Saved 337184, 337185: «звук двоится», his video: the player here plays, three seconds later TikTok's own disc starts
// too). TikTok's player was still loading when it was told to pause, and began by itself once the sound had come. Two players
// never sound together now: the page's own start waits while this sound is ours; a press on TikTok's disc hands the sound over.
BOOL CLDSoundPageOurs(UIView *block) {
    if (![block isKindOfClass:CLDSoundBlock.class] || ![(CLDSoundBlock *)block mine]) return NO;
    CLDMusicEngine *e = CLDMusicEngine.shared;
    return e.player.playing || e.loading;
}
void CLDSoundPageHandOver(void) {
    CLDMusicEngine *e = CLDMusicEngine.shared;
    if (e.player.playing) [e toggle];
}

void CLDMusicPlayList(NSArray<NSDictionary *> *tracks, NSInteger index, NSString *from) {
    if (!tracks.count) return;
    [CLDMusicEngine.shared playTracks:tracks uid:nil nick:from index:MAX(0, MIN(index, (NSInteger)tracks.count - 1))];
}
void CLDMusicSetMore(void (^more)(void (^add)(NSArray *tracks))) { CLDMusicEngine.shared.more = more; }
NSDictionary *CLDMusicNow(void) { return [CLDMusicEngine.shared current]; }
BOOL CLDMusicIsPlaying(void) { return CLDMusicEngine.shared.player.playing; }
BOOL CLDMusicIsLoading(void) { return CLDMusicEngine.shared.loading; }
void CLDMusicToggleNow(void) { [CLDMusicEngine.shared toggle]; }
void CLDMusicStepNow(NSInteger by) { [CLDMusicEngine.shared step:by]; }
void CLDMusicSeekNow(double fraction) { [CLDMusicEngine.shared seekTo:fraction]; }
void CLDMusicTimes(double *cur, double *dur) {
    AVAudioPlayer *p = CLDMusicEngine.shared.player;
    if (cur) *cur = p ? p.currentTime : 0;
    if (dur) *dur = p ? p.duration : 0;
}
void CLDMusicOpenFull(UIViewController *host) {
    if (!host || !CLDMusicEngine.shared.tracks.count) return;
    CLDMusicPresentFull(host);
}

// «В профиль»: a playlist of the music tab becomes the profile's (up to 20). SoundCloud tracks go as their numbers; a
// TikTok sound or a file is uploaded (the server keeps it, as «В мою музыку» always did).
void CLDMusicPublish(UIViewController *host, NSArray<NSDictionary *> *tracks) {
    NSString *me = CLDRegistry.shared.currentUID;
    if (!me.length) { CLDMusicSay(host, CLDL(@"Не получилось"), CLDL(@"Войди в аккаунт TikTok.")); return; }
    if (!CLDVerifyToken(me)) { CLDVerifyPresent(host, ^(BOOL ok) { if (ok) CLDMusicPublish(host, tracks); }); return; }
    NSArray *todo = tracks.count > 20 ? [tracks subarrayWithRange:NSMakeRange(0, 20)] : tracks;
    NSMutableArray *out = [NSMutableArray array];
    __block NSString *why = nil;   // what the last refusal said
    __block void (^next)(NSUInteger) = nil;
    __block __weak void (^wnext)(NSUInteger) = nil;
    next = ^(NSUInteger i) {
        if (i >= todo.count) {
            // 24.12: when nothing was accepted, an empty list went to the server: it took the tracks already on the profile
            // away and said «Готово»
            if (!out.count) {
                CLDMusicSay(host, CLDL(@"Трек не загрузился"), why ?: CLDL(@"Не получилось загрузить трек"));
                next = nil;
                return;
            }
            CLDMusicSave(host, out, ^{
                [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
                CLDMusicSay(host, CLDL(@"Готово"), todo.count == 1 ? CLDL(@"Трек теперь в твоём профиле") : CLDL(@"Плейлист теперь в твоём профиле."));
            });
            next = nil;
            return;
        }
        NSDictionary *t = todo[i];
        NSString *title = [t[@"title"] isKindOfClass:NSString.class] ? t[@"title"] : CLDL(@"Трек");
        NSString *artist = [t[@"artist"] isKindOfClass:NSString.class] ? t[@"artist"] : nil;
        NSString *full = artist.length && ![title containsString:artist] ? [NSString stringWithFormat:@"%@ — %@", title, artist] : title;
        if ([t[@"profileTitle"] isKindOfClass:NSString.class] && [t[@"profileTitle"] length]) full = t[@"profileTitle"];   // «Трек в профиле»
        if (full.length > 80) full = [full substringToIndex:80];
        void (^go)(NSUInteger) = wnext;
        if ([t[@"sc"] isKindOfClass:NSString.class]) {
            NSMutableDictionary *e = [@{ @"sc": t[@"sc"], @"title": full } mutableCopy];
            if ([t[@"cover"] isKindOfClass:NSString.class]) e[@"cover"] = t[@"cover"];
            [out addObject:e];
            go(i + 1);
            return;
        }
        if ([t[@"url"] isKindOfClass:NSString.class] && [t[@"url"] hasPrefix:@"https://skytok.site/"]) { [out addObject:@{ @"title": full, @"url": t[@"url"] }]; go(i + 1); return; }
        NSURL *file = CLDMusicOfflineFile(t) ?: CLDMusicFile(CLDMusicTrackKey(t));
        void (^upload)(void) = ^{
            NSData *d = [NSData dataWithContentsOfURL:file];
            if (d.length < 1000 || d.length > 15 * 1024 * 1024) { if (d.length > 1000) why = CLDL(@"Файл больше 15 МБ."); go(i + 1); return; }
            BOOL mp4 = d.length > 12 && memcmp((const char *)d.bytes + 4, "ftyp", 4) == 0;   // 2.1.88: M4A inside an .mp3 name
            NSString *mime = mp4 || [file.pathExtension.lowercaseString isEqualToString:@"m4a"] ? @"audio/mp4" : @"audio/mpeg";
            CLDMusicUpload(d, mime, 0, ^(NSInteger code, NSDictionary *j) {
                if (code == 200 && [j[@"url"] isKindOfClass:NSString.class]) [out addObject:@{ @"title": full, @"url": j[@"url"] }];
                else { why = CLDMusicError(code, j); CLDLog(@"music: «%@» not uploaded (%ld)", full, (long)code); }
                go(i + 1);
            });
        };
        if ([NSFileManager.defaultManager fileExistsAtPath:file.path]) { upload(); return; }
        CLDMusicFetch(t, file, ^(BOOL ok) { if (ok) upload(); else go(i + 1); });
    };
    wnext = next;
    CLDMusicTell(host, CLDL(@"Добавляю в профиль…"));   // the upload takes a few seconds, the press is answered at once
    next(0);
}

// 2.1.109 (owner: «музыка в профиле должна добавляться без изменения названия»): «В профиль» in the player puts the track on
// the profile at once, under its own name; renaming stays on the gear of your own profile (the sheet below, track nil).
void CLDMusicPutOnProfile(UIViewController *host, NSDictionary *track) {
    NSString *me = CLDRegistry.shared.currentUID;
    if (!me.length) { CLDMusicSay(host, CLDL(@"Не получилось"), CLDL(@"Войди в аккаунт TikTok.")); return; }
    if (!CLDVerifyToken(me)) { CLDVerifyPresent(host, ^(BOOL ok) { if (ok) CLDMusicPutOnProfile(host, track); }); return; }
    if (!track) return;
    NSMutableDictionary *m = [track mutableCopy];
    [m removeObjectForKey:@"profileTitle"];
    CLDMusicPublish(host, @[m]);
}

// 2.1.87 (owner's photo 4, the reference): «Трек в профиле» — the track's name as the profile shows it, «Сохранить»,
// «Убрать из профиля», «Отмена». From the player (a track to put on the profile) or from the gear on your own profile
// (track nil: the one already there, renamed or taken off).
void CLDMusicProfileTrackSheet(UIViewController *host, NSDictionary *track) {
    NSString *me = CLDRegistry.shared.currentUID;
    if (!me.length) { CLDMusicSay(host, CLDL(@"Не получилось"), CLDL(@"Войди в аккаунт TikTok.")); return; }
    if (!CLDVerifyToken(me)) { CLDVerifyPresent(host, ^(BOOL ok) { if (ok) CLDMusicProfileTrackSheet(host, track); }); return; }
    NSDictionary *mine = CLDMusicFor(me, nil).firstObject;
    NSDictionary *t = track ?: mine;
    if (!t) return;
    NSString *name = [t[@"title"] isKindOfClass:NSString.class] ? t[@"title"] : CLDL(@"Трек");
    CLDPanel *p = [CLDPanel withTitle:CLDL(@"Трек в профиле")];
    UITextField *f = [p field:CLDL(@"Название") text:name];
    __weak CLDPanel *wp = p;
    [p primary:CLDL(@"Сохранить") keepOpen:YES tap:^{
        NSString *n = [f.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!n.length) n = name;
        if (n.length > 80) n = [n substringToIndex:80];
        [wp close];
        if (!track) {
            NSMutableDictionary *e = [mine mutableCopy];
            e[@"title"] = n;
            CLDMusicSave(host, @[e], ^{ [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
                                          CLDMusicSay(host, CLDL(@"Готово"), CLDL(@"Название сохранено")); });
            return;
        }
        NSMutableDictionary *m = [track mutableCopy];
        m[@"profileTitle"] = n;
        CLDMusicPublish(host, @[m]);
    }];
    if (mine) [p quiet:CLDL(@"Убрать из профиля") tap:^{
        CLDMusicSave(host, @[], ^{ CLDMusicSay(host, CLDL(@"Готово"), CLDL(@"Трек убран из профиля")); });
    }];
    [p quiet:CLDL(@"Отмена") tap:nil];
    [p show];
}
// 22.12 (Saved 335952): why the track does not play, for the small player (the reference's TunePlayer.trouble)
NSString *CLDMusicTrouble(void) { return CLDMusicEngine.shared.trouble; }
