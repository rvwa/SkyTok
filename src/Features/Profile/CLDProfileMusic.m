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
#import "CLDPlayerKit.h"
#import "CLDTune.h"
#import "CLDGlyph.h"
#import "CLDSoundTurn.h"
#import "CLDTouch.h"
#import "CLDHomeParts.h"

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
// 25.12 (owner: the card and the chips move when the profile opens): the music and the stickers of an account came from the
// server a moment after TikTok had measured the header, and it was measured again on the screen. What the server said last is
// kept on the disk (60 accounts of a kind), so the first measure has their room already; the answer still comes and corrects it.
static NSString *CLDKeptFile(NSString *kind) {
    return [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject
            stringByAppendingPathComponent:[NSString stringWithFormat:@"skytok-%@.json", kind]];
}
static NSMutableDictionary<NSString *, NSMutableDictionary<NSString *, NSArray *> *> *gKept;   // kind → uid → [when, what]
static NSMutableDictionary<NSString *, NSArray *> *CLDKeptAll(NSString *kind) {
    if (!gKept) gKept = [NSMutableDictionary dictionary];
    if (!gKept[kind]) {
        NSData *d = [NSData dataWithContentsOfFile:CLDKeptFile(kind)];
        id j = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        NSMutableDictionary *m = [NSMutableDictionary dictionary];
        for (NSString *k in [j isKindOfClass:NSDictionary.class] ? j : @{})
            if ([j[k] isKindOfClass:NSArray.class] && [j[k] count] == 2 && [j[k][0] isKindOfClass:NSNumber.class]) m[k] = j[k];
        gKept[kind] = m;
    }
    return gKept[kind];
}
id CLDKeptFor(NSString *kind, NSString *uid) { return uid.length ? CLDKeptAll(kind)[uid].lastObject : nil; }
void CLDKeepFor(NSString *kind, NSString *uid, id what) {
    if (!uid.length || !what || ![NSJSONSerialization isValidJSONObject:@[what]]) return;
    NSMutableDictionary<NSString *, NSArray *> *all = CLDKeptAll(kind);
    BOOL same = [all[uid].lastObject isEqual:what];
    all[uid] = @[@(floor(NSDate.date.timeIntervalSince1970)), what];
    if (same) return;
    if (all.count > 60) {
        NSArray *old = [all keysSortedByValueUsingComparator:^NSComparisonResult(NSArray *a, NSArray *b) { return [a[0] compare:b[0]]; }];
        [all removeObjectsForKeys:[old subarrayWithRange:NSMakeRange(0, old.count - 60)]];
    }
    NSDictionary *copy = [all copy];
    NSString *file = CLDKeptFile(kind);
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        [[NSJSONSerialization dataWithJSONObject:copy options:0 error:nil] writeToFile:file atomically:YES];
    });
}
NSArray<NSDictionary *> *CLDMusicFor(NSString *uid, UIView *header) {
    if (!uid.length) return nil;
    if (!gLists) { gLists = [NSMutableDictionary dictionary]; gListsAt = [NSMutableDictionary dictionary];
                   gListHeaders = [NSMapTable strongToWeakObjectsMapTable]; }
    if (header) [gListHeaders setObject:header forKey:uid];
    if (!gLists[uid] && !gListsAt[uid]) {
        id kept = CLDKeptFor(@"music", uid);
        if ([kept isKindOfClass:NSArray.class] && [kept count]) gLists[uid] = CLDTracksOf(@{ @"tracks": kept });
    }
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
                CLDKeepFor(@"music", uid, tracks);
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

@interface CLDMusicEngine : NSObject <AVAudioPlayerDelegate, CLDSoundTurnDelegate>
@property (nonatomic, copy) NSArray<NSDictionary *> *tracks;
@property (nonatomic, copy) NSString *uid, *nick;
@property (nonatomic) NSInteger index;
@property (nonatomic, strong) AVAudioPlayer *player;
@property (nonatomic, weak) UIView *pulseView;   // the profile's picture, beating with the sound
@property (nonatomic) BOOL repeat, shuffle, loading;
@property (nonatomic, strong) CADisplayLink *link;
@property (nonatomic, copy) void (^more)(void (^add)(NSArray *tracks));   // 2.1.78: «Моя волна» brings more at the end
@property (nonatomic) BOOL fading;
@property (nonatomic) BOOL waits;                // the track that loads is not to play when it is ready (paused, or held by a video)
@property (nonatomic, strong) NSTimer *leaving;  // looks whether the video that paused the music is still there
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
- (BOOL)busy;   // loading what is to play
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
// Paused by a video, not by the user: it goes on by itself once that video is left (the rules are in CLDSoundTurn.m).
static BOOL gMusicByVideo;
static BOOL CLDMusicHoldsSession(void);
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
        // 2.1.126: background play
        CLDMusicSessionGuard();
        CLDSoundWatch(e);
        [NSNotificationCenter.defaultCenter addObserver:e selector:@selector(keepPlayingSoon) name:UIApplicationDidEnterBackgroundNotification object:nil];
        [NSNotificationCenter.defaultCenter addObserver:e selector:@selector(interrupted:) name:AVAudioSessionInterruptionNotification object:nil];
    });
    return e;
}
BOOL CLDMusicTabOpen(void);   // CLDMusicHub.m (2.1.87)
// One of the mod's music screens is in front: the sound is the music's, whatever TikTok begins under it.
static BOOL CLDMusicInFront(void) {
    if (CLDMusicTabOpen()) return YES;
    UIWindow *key = nil;
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes)
        if ([sc isKindOfClass:UIWindowScene.class]) for (UIWindow *w in ((UIWindowScene *)sc).windows) if (w.isKeyWindow) key = w;
    for (UIViewController *vc = key.rootViewController; vc; vc = vc.presentedViewController) {
        UIViewController *top = [vc isKindOfClass:UINavigationController.class] ? ((UINavigationController *)vc).topViewController ?: vc : vc;
        if ([NSStringFromClass(top.class) hasPrefix:@"CLDMusic"]) return YES;
    }
    return NO;
}
// 2.1.79, 2.1.127 (owner: «если видео смотришь, музыка должна плавно выключиться»; «врубаешь видео — плавно заглушится
// песня»): a short fade (no click), then a pause; play goes on from the same place. A track still loading is made ready and
// waits (337371).
- (void)soundBeganElsewhere {
    BOOL loads = self.loading && !self.waits;
    if ((!self.player.playing && !loads) || self.fading) return;
    if (CLDMusicInFront()) { CLDSoundTake(); return; }
    if (loads) { self.waits = YES; [self heldByVideo]; return; }
    self.fading = YES;
    AVAudioPlayer *p = self.player;
    float was = p.volume;
    [p setVolume:0 fadeDuration:0.2];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.22 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (!self.fading || p != self.player) return;   // the user pressed play / pause or took another track: theirs wins
        [p pause];
        gMusicWants = NO;
        p.volume = was;
        self.fading = NO;
        [self stopPulse];
        [self heldByVideo];
        [self changed];
    });
}
// The video is looked at until it is left: another page, another tab, the app's music screens. A video paused by hand is
// still there, and the music stays quiet (the reference's rule; it used to come back over a paused video).
- (void)heldByVideo {
    gMusicByVideo = YES;
    [self.leaving invalidate];
    __weak CLDMusicEngine *ws = self;
    __block int gone = 0;
    self.leaving = [NSTimer scheduledTimerWithTimeInterval:0.4 repeats:YES block:^(NSTimer *t) {
        CLDMusicEngine *me = ws;
        if (!me || !gMusicByVideo) { [t invalidate]; return; }
        if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
        gone = CLDMusicInFront() || !CLDSoundStillThere() ? gone + 1 : 0;   // twice in a row: the next video of the feed is on its way for a moment
        if (gone < 2) return;
        [t invalidate];
        [me videoLeft];
    }];
    self.leaving.tolerance = 0.1;
}
- (void)videoLeft {
    if (!gMusicByVideo) return;
    gMusicByVideo = NO;
    self.waits = NO;
    AVAudioPlayer *p = self.player;
    if (!p || p.playing) return;   // still loading: it plays when it is ready
    CLDSoundTake();
    float want = p.volume > 0.05 ? p.volume : 1;
    p.volume = 0;
    gMusicWants = [p play];
    if (gMusicWants) [p setVolume:want fadeDuration:0.6]; else p.volume = want;
    CLDLog(@"music: back after the video (%@)", gMusicWants ? @"plays" : @"did not start");
    [self startLink];
    [self changed];
}
- (void)userDecides {
    gMusicByVideo = NO;
    [self.leaving invalidate];
    self.leaving = nil;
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
    [self userDecides];
    self.waits = NO;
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
    BOOL held = self.waits;   // paused while it loaded, by the user or by a video
    self.waits = NO;
    if (!held) CLDSoundTake();
    BOOL played = held ? NO : [p play];
    gMusicWants = played;
    CLDLog(@"music: «%@» %@ (%llu bytes, %.0f s, %@)", t[@"title"] ?: @"", held ? @"is ready and waits" : played ? @"plays" : @"did not start", bytes, p.duration, AVAudioSession.sharedInstance.category);
    self.player = p;
    self.loading = NO;
    if (!held) [self startLink];
    [self changed];
}
- (BOOL)busy { return self.loading && !self.waits && !self.player.playing; }
- (void)toggle {
    [self userDecides];   // 21.12: the user's own play / pause: a video no longer decides
    if (self.loading) { self.waits = !self.waits; [self changed]; return; }   // 25.12: pause while it loads
    if (self.fading) { self.fading = NO; [self.player setVolume:1 fadeDuration:0]; }
    if (!self.player) { [self start]; return; }
    if (self.player.playing) { [self.player pause]; gMusicWants = NO; } else { CLDSoundTake(); gMusicWants = [self.player play]; [self startLink]; }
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

static NSString *CLDTime(double s) { if (!isfinite(s) || s < 0) s = 0; return [NSString stringWithFormat:@"%d:%02d", (int)s / 60, (int)s % 60]; }
UIBezierPath *CLDCoverShape(NSString *bid, CGRect r);   // CLDBadgeView.m: the badge shapes, for the cover

#pragma mark - Material 3 Expressive pieces of the players (2.1.123)

// The buttons are CLDSpringButton's kinds, the parts every player shares are in CLDPlayerKit.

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

// 22.12 (the reference's TuneScreen.soften): the cover's colour made calm enough to be a page
static UIColor *CLDSoften(UIColor *c, UIColor *base, BOOL dark) {
    CGFloat h = 0, s = 0, b = 0, a = 1;
    [c getHue:&h saturation:&s brightness:&b alpha:&a];
    UIColor *strong = dark ? CLDHSL(h, MIN(s, 0.65), 0.3) : CLDHSL(h, MIN(s, 0.6), 0.8);
    return CLDBlend(base, strong, dark ? 0.85 : 0.75);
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

// 22.12, 25.12 (the reference's TuneParts.Scheme and TuneScreen.soften): the full player's colours, dark (base #121212) or light
// (#FAFAFA) as TikTok is. The roles come from the seed's hue (its saturation at most 0.8); the background runs from the
// softened cover colour into the base.
static UIColor *CLDHexColor(uint32_t v) { return [UIColor colorWithRed:((v >> 16) & 0xFF) / 255.0 green:((v >> 8) & 0xFF) / 255.0 blue:(v & 0xFF) / 255.0 alpha:1]; }
@interface CLDPlayerTones : NSObject {
@public
    UIColor *base, *bg, *text, *gray, *primary, *onPrimary, *container, *onContainer, *track;
}
@end
@implementation CLDPlayerTones
+ (instancetype)seed:(UIColor *)seed bg:(UIColor *)bg base:(UIColor *)base dark:(BOOL)dark {
    CGFloat h = 0, sv = 0, bv = 0, a = 1;
    if (![seed getHue:&h saturation:&sv brightness:&bv alpha:&a]) sv = 0;
    CGFloat s = MIN(sv, 0.8);
    CLDPlayerTones *t = [self new];
    t->base = base; t->bg = bg;
    t->text = CLDHexColor(dark ? 0xF1F1F1 : 0x161616);
    t->gray = CLDHexColor(dark ? 0xB5B5B5 : 0x5A5A5A);
    t->primary = CLDHSL(h, s, dark ? 0.78 : 0.38);
    t->onPrimary = dark ? CLDHSL(h, s * 0.9, 0.16) : UIColor.whiteColor;
    t->container = dark ? CLDHSL(h, s * 0.55, 0.28) : CLDHSL(h, s * 0.6, 0.86);
    t->onContainer = dark ? CLDHSL(h, s * 0.5, 0.9) : CLDHSL(h, s * 0.6, 0.14);
    t->track = CLDBlend(bg, t->primary, dark ? 0.26 : 0.22);
    return t;
}
- (CLDPlayerTones *)to:(CLDPlayerTones *)o at:(CGFloat)x {
    if (x >= 1) return o;
    CLDPlayerTones *t = [CLDPlayerTones new];
    t->base = o->base; t->text = o->text; t->gray = o->gray;
    t->bg = CLDBlend(bg, o->bg, x);
    t->primary = CLDBlend(primary, o->primary, x); t->onPrimary = CLDTuneMix(onPrimary, o->onPrimary, x);
    t->container = CLDBlend(container, o->container, x); t->onContainer = CLDBlend(onContainer, o->onContainer, x);
    t->track = CLDBlend(track, o->track, x);
    return t;
}
@end

// a row of the queue: 8/6 inside, the cover 48 with corners 10, two lines; only the one that plays has a ground
@interface CLDQueueRow : UITableViewCell
@end
@implementation CLDQueueRow {
@public
    CLDTuneTile *_plate;
    UIImageView *_art;
    UILabel *_title, *_sub;
    NSString *_shown;
}
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)rid {
    if (!(self = [super initWithStyle:style reuseIdentifier:rid])) return nil;
    self.backgroundColor = UIColor.clearColor;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    _plate = [CLDTuneTile new];
    _plate.corners = (CLDTuneCorners){ 16, 16, 16, 16 };
    _art = [UIImageView new];
    _art.clipsToBounds = YES;
    _art.contentMode = UIViewContentModeScaleAspectFill;
    _art.layer.cornerRadius = 10;
    _title = [UILabel new]; _title.font = CLDTTFont(15, UIFontWeightMedium);
    _sub = [UILabel new]; _sub.font = CLDTTFont(13, UIFontWeightRegular);
    for (UIView *v in @[_plate, _art, _title, _sub]) [self.contentView addSubview:v];
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.contentView.bounds.size.width;
    _plate.frame = CGRectMake(0, 0, W, 60);
    _art.frame = CGRectMake(8, 6, 48, 48);
    _title.frame = CGRectMake(68, 11, MAX(0, W - 76), 20);
    _sub.frame = CGRectMake(68, 31, MAX(0, W - 76), 18);
}
- (void)wear:(CLDPlayerTones *)k now:(BOOL)now {
    _plate.fill = now ? k->container : nil;
    _plate.ripple = [k->text colorWithAlphaComponent:0.12];
    _art.backgroundColor = [k->text colorWithAlphaComponent:0.08];
    _title.textColor = k->text;
    _sub.textColor = k->gray;
    self.accessibilityTraits = now ? UIAccessibilityTraitButton | UIAccessibilityTraitSelected : UIAccessibilityTraitButton;
}
- (void)show:(NSDictionary *)t {
    _title.text = [t[@"title"] isKindOfClass:NSString.class] ? t[@"title"] : @"";
    _sub.text = CLDMusicAuthor(t ?: @{}) ?: @"";
    NSString *key = CLDMusicTrackKey(t);
    if ([key isEqualToString:_shown ?: @"-"]) return;
    _shown = key;
    _art.image = nil;
    __weak CLDQueueRow *ws = self;
    if (t) CLDMusicCoverFor(t, ^(UIImage *img) { CLDQueueRow *s = ws; if (s && img && [s->_shown isEqualToString:key]) s->_art.image = img; });
}
- (void)touchesBegan:(NSSet<UITouch *> *)t withEvent:(UIEvent *)e { [_plate press:YES at:[t.anyObject locationInView:_plate]]; [super touchesBegan:t withEvent:e]; }
- (void)touchesEnded:(NSSet<UITouch *> *)t withEvent:(UIEvent *)e { [_plate press:NO at:CGPointZero]; [super touchesEnded:t withEvent:e]; }
- (void)touchesCancelled:(NSSet<UITouch *> *)t withEvent:(UIEvent *)e { [_plate press:NO at:CGPointZero]; [super touchesCancelled:t withEvent:e]; }
@end

// 25.12 (owner: «весь вид музыки и плееров должен выглядеть как в…», after 2.1.201 had given it the sound page's look): the
// reference's TuneScreen — sizes, colours, times and curves its own. A sheet over the app: the top row, the middle (the cover,
// the words or the queue), what plays, the wave, five buttons, the bottom row.
typedef NS_ENUM(NSInteger, CLDFullMode) { CLDFullCover, CLDFullWords, CLDFullQueue };
@interface CLDMusicFullVC : UIViewController <UITableViewDataSource, UITableViewDelegate, UIGestureRecognizerDelegate>
@end
@implementation CLDMusicFullVC {
    BOOL _dark, _appeared, _closing;
    CLDPlayerTones *_tones;
    CAGradientLayer *_bg;
    UIView *_glowLevel, *_glowBreath;   // the cover's glow: how strong it is, and its breathing (7 s) round the screen's middle
    UIImageView *_glow;
    BOOL _breathing;
    CLDTuneIcon *_close, *_ambient, *_like, *_profile, *_share;
    UILabel *_caption, *_source, *_artist;
    CLDRunLabel *_title;
    UIView *_cover, *_coverClip;
    UIImageView *_note, *_art;
    CLDTuneWave *_wave;
    CLDTuneButton *_shuffle, *_prev, *_play, *_next, *_repeat, *_romaji, *_translate;
    CLDTuneSegment *_wordsSeg, *_queueSeg;
    UIView *_wordsPage, *_queuePage;
    UILabel *_wordsTitle, *_queueTitle, *_info, *_status;
    CLDShapeSpinner *_spin;
    UITableView *_words, *_queue;
    CLDFullMode _mode;
    NSString *_trackKey, *_coverKey, *_lyricsKey, *_queueSig;
    UIPanGestureRecognizer *_pan;
    // the words
    NSArray<NSDictionary *> *_lines, *_rows;   // the timed lines; the rows drawn: line / gap / label / credit
    NSString *_plain;
    NSArray<NSString *> *_texts, *_latin, *_translated;
    NSInteger _lineNow;
    CFTimeInterval _touchedAt;
    BOOL _lyricsDone, _romajiOn, _translateOn, _translating, _needsLatin, _otherLang;
}
- (UIStatusBarStyle)preferredStatusBarStyle { return _dark ? UIStatusBarStyleLightContent : UIStatusBarStyleDarkContent; }
- (BOOL)ambientOn { id v = [CLDSettings.shared objectForKey:@"music.ambient"]; return !v || [v boolValue]; }
- (UILabel *)text:(CGFloat)size weight:(UIFontWeight)w in:(UIView *)v {
    UILabel *l = [UILabel new];
    l.font = CLDTTFont(size, w);
    [v addSubview:l];
    return l;
}
- (UITableView *)listIn:(UIView *)v {
    UITableView *t = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    t.backgroundColor = UIColor.clearColor;
    t.separatorStyle = UITableViewCellSeparatorStyleNone;
    t.showsVerticalScrollIndicator = NO;
    t.delaysContentTouches = NO;
    t.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    t.dataSource = self; t.delegate = self;
    if (@available(iOS 15.0, *)) t.sectionHeaderTopPadding = 0;
    [v addSubview:t];
    return t;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    _dark = CLDThemeTextIsLight();
    self.overrideUserInterfaceStyle = _dark ? UIUserInterfaceStyleDark : UIUserInterfaceStyleLight;
    id ro = [CLDSettings.shared objectForKey:@"music.romaji"];
    _romajiOn = !ro || [ro boolValue];
    _translateOn = [CLDSettings.shared boolForKey:@"music.translate"];
    _lineNow = -1;
    __weak CLDMusicFullVC *ws = self;
    UIView *v = self.view;
    _bg = [CAGradientLayer layer];
    _bg.locations = @[@0, @0.55, @1];
    [v.layer addSublayer:_bg];
    _glowLevel = [UIView new]; _glowBreath = [UIView new]; _glow = [UIImageView new];
    _glowLevel.userInteractionEnabled = NO;
    _glowLevel.alpha = _dark ? 0.9 : 0.6;
    _glowLevel.hidden = !self.ambientOn;
    _glowBreath.alpha = 0.86;                                         // halfway through a breath
    _glowBreath.transform = CGAffineTransformMakeScale(1.03, 1.03);
    [v addSubview:_glowLevel]; [_glowLevel addSubview:_glowBreath]; [_glowBreath addSubview:_glow];

    // the top row
    _close = [[CLDTuneIcon alloc] initWithIcon:30 glyph:@"keyboard_arrow_down" label:CLDL(@"Свернуть")];
    _close.onTap = ^{ [ws close]; };
    _ambient = [[CLDTuneIcon alloc] initWithIcon:24 glyph:@"flare" label:CLDL(@"Фон из обложки")];
    _ambient.alpha = self.ambientOn ? 1 : 0.5;
    _ambient.onTap = ^{ [ws ambientTap]; };
    _caption = [self text:12 weight:UIFontWeightMedium in:v];
    _caption.attributedText = [[NSAttributedString alloc] initWithString:CLDL(@"Сейчас играет") attributes:@{ NSKernAttributeName: @(12 * 0.04) }];
    _source = [self text:14 weight:UIFontWeightMedium in:v];
    _caption.textAlignment = _source.textAlignment = NSTextAlignmentCenter;

    // the middle: the cover
    _cover = [UIView new];
    _cover.layer.shadowColor = UIColor.blackColor.CGColor;
    CGFloat up = self.ambientOn ? 4 : 10;
    _cover.layer.shadowOpacity = 0.28; _cover.layer.shadowRadius = up * 0.8; _cover.layer.shadowOffset = CGSizeMake(0, up / 2);
    _coverClip = [UIView new];
    _coverClip.clipsToBounds = YES;
    _coverClip.layer.cornerRadius = 28;
    _note = [[UIImageView alloc] initWithImage:[UIImage cld_glyph:@"music_note" box:96]];
    _art = [UIImageView new];
    _art.contentMode = UIViewContentModeScaleAspectFill;
    [v addSubview:_cover]; [_cover addSubview:_coverClip]; [_coverClip addSubview:_note]; [_coverClip addSubview:_art];

    // the words: their title with the source under it, Latin letters and translation at the right
    _wordsPage = [UIView new]; _queuePage = [UIView new];
    for (UIView *p in @[_wordsPage, _queuePage]) { p.hidden = YES; [v addSubview:p]; }
    _wordsTitle = [self text:22 weight:UIFontWeightMedium in:_wordsPage]; _wordsTitle.text = CLDL(@"Текст");
    _queueTitle = [self text:22 weight:UIFontWeightMedium in:_queuePage]; _queueTitle.text = CLDL(@"Очередь");
    _wordsTitle.accessibilityTraits = _queueTitle.accessibilityTraits = UIAccessibilityTraitHeader;
    _info = [self text:12 weight:UIFontWeightRegular in:_wordsPage];
    _romaji = [[CLDTuneButton alloc] initWithIcon:22 glyph:nil label:CLDL(@"Латиницей")];
    _romaji.letter = @"ツ";
    _romaji.onTap = ^{ [ws romajiTap]; };
    _translate = [[CLDTuneButton alloc] initWithIcon:22 glyph:@"translate" label:CLDL(@"Перевод текста")];
    _translate.onTap = ^{ [ws translateTap]; };
    for (UIView *x in @[_romaji, _translate]) [_wordsPage addSubview:x];
    _words = [self listIn:_wordsPage];
    _words.contentInset = UIEdgeInsetsMake(16, 0, 160, 0);
    _spin = [CLDShapeSpinner new];
    [_wordsPage addSubview:_spin];
    _status = [self text:16 weight:UIFontWeightRegular in:_wordsPage];
    _status.text = CLDL(@"Текст не нашёлся");
    _status.textAlignment = NSTextAlignmentCenter;
    _queue = [self listIn:_queuePage];
    [_queue registerClass:CLDQueueRow.class forCellReuseIdentifier:@"q"];

    // what plays, the heart, the wave
    _title = [CLDRunLabel new];
    _title.atOnce = YES;
    _title.font = CLDTTFont(24, UIFontWeightMedium);
    _title.accessibilityTraits = UIAccessibilityTraitHeader;
    [v addSubview:_title];
    _artist = [self text:16 weight:UIFontWeightRegular in:v];
    _like = [[CLDTuneIcon alloc] initWithIcon:26 glyph:@"favorite" label:CLDL(@"Нравится")];
    _like.onTap = ^{ [ws likeTap]; };
    _wave = [CLDTuneWave new];
    _wave.onSeek = ^(double f) { CLDMusicFullVC *s = ws; if (s) s->_touchedAt = 0; [CLDMusicEngine.shared seekTo:f]; };

    // five buttons
    _shuffle = [[CLDTuneButton alloc] initWithIcon:24 glyph:@"swap_horiz" label:CLDL(@"Перемешать")];
    _shuffle.onTap = ^{ CLDHapticSelect(); CLDMusicEngine.shared.shuffle = !CLDMusicEngine.shared.shuffle; [ws paintToggles]; };
    _prev = [[CLDTuneButton alloc] initWithIcon:30 glyph:@"skip_previous_fill" label:CLDL(@"Предыдущий")];
    _prev.onTap = ^{ CLDHapticLight(); [CLDMusicEngine.shared step:-1]; };
    _play = [[CLDTuneButton alloc] initWithIcon:36 glyph:@"play_arrow_fill" label:CLDL(@"Играть")];
    _play.pressScale = 0.9;
    _play.onTap = ^{ CLDHapticLight(); [CLDMusicEngine.shared toggle]; };
    _next = [[CLDTuneButton alloc] initWithIcon:30 glyph:@"skip_next_fill" label:CLDL(@"Следующий")];
    _next.onTap = ^{ CLDHapticLight(); [CLDMusicEngine.shared step:1]; };
    _repeat = [[CLDTuneButton alloc] initWithIcon:24 glyph:@"repeat" label:CLDL(@"Повтор")];
    _repeat.onTap = ^{ CLDHapticSelect(); CLDMusicEngine.shared.repeat = !CLDMusicEngine.shared.repeat; [ws refresh]; };
    for (CLDTuneButton *b in @[_prev, _next]) [b setRest:0.5 pressed:0.25 animated:NO];

    // the bottom row
    _profile = [[CLDTuneIcon alloc] initWithIcon:24 glyph:@"account_circle" label:CLDL(@"В профиль")];
    _profile.onTap = ^{ NSDictionary *t = [CLDMusicEngine.shared current]; if (t && ws) CLDMusicPutOnProfile(ws, t); };
    _share = [[CLDTuneIcon alloc] initWithIcon:22 glyph:@"share" label:CLDL(@"Поделиться")];
    _share.onTap = ^{ [ws shareTap]; };
    _wordsSeg = [[CLDTuneSegment alloc] initWithTitle:CLDL(@"Текст") glyph:@"lyrics"];
    _wordsSeg.onTap = ^{ [ws flip:CLDFullWords]; };
    _queueSeg = [[CLDTuneSegment alloc] initWithTitle:CLDL(@"Очередь") glyph:@"queue_music"];
    _queueSeg.onTap = ^{ [ws flip:CLDFullQueue]; };
    for (UIView *x in @[_close, _ambient, _like, _wave, _shuffle, _prev, _play, _next, _repeat, _profile, _share, _wordsSeg, _queueSeg]) [v addSubview:x];

    _pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(pull:)];
    _pan.delegate = self;
    [v addGestureRecognizer:_pan];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:CLDMusicChanged object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(paintLike) name:@"CLDMusicLibChanged" object:nil];
    UIColor *base = CLDHexColor(_dark ? 0x121212 : 0xFAFAFA);
    [self wear:[CLDPlayerTones seed:CLDTheme.shared.accentBright bg:base base:base dark:_dark]];
    [self refresh];
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }

#pragma mark colours

// the cover's colours come over the old ones in 450 ms, all of them together
- (void)turnTo:(CLDPlayerTones *)to {
    if (!self.view.window || UIAccessibilityIsReduceMotionEnabled()) { [self wear:to]; [_words reloadData]; return; }
    CLDPlayerTones *from = _tones;
    __weak CLDMusicFullVC *ws = self;
    CLDTuneEase ease = CLDTuneUsual();
    CLDMotionRun(self, @"cld.tones", 0.45, ^(CGFloat x) { [ws wear:[from to:to at:ease(x)]]; }, ^{
        CLDMusicFullVC *s = ws;
        [s wear:to];
        if (s) [s->_words reloadData];
    });
}
- (void)wear:(CLDPlayerTones *)k {
    _tones = k;
    self.view.backgroundColor = k->base;
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    _bg.colors = @[(id)k->bg.CGColor, (id)CLDBlend(k->bg, k->base, 0.55).CGColor, (id)k->base.CGColor];
    [CATransaction commit];
    for (UILabel *l in @[_caption, _artist, _info, _status]) l.textColor = k->gray;
    for (UILabel *l in @[_source, _wordsTitle, _queueTitle]) l.textColor = k->text;
    _title.color = k->text;
    for (CLDTuneIcon *i in @[_close, _ambient, _profile, _share]) i.ink = k->text;
    _coverClip.backgroundColor = [k->text colorWithAlphaComponent:0.08];
    _note.tintColor = [k->text colorWithAlphaComponent:0.35];
    _spin.color = k->primary;
    [_wave setOn:k->primary off:k->track text:k->gray];
    [_play setFill:k->primary ink:k->onPrimary];
    for (CLDTuneButton *b in @[_prev, _next]) [b setFill:k->container ink:k->onContainer];
    [self paintToggles];
    [self paintLike];
    [self markQueue];
}
- (void)toggle:(CLDTuneButton *)b on:(BOOL)on {
    [b setFill:on ? _tones->container : nil ink:on ? _tones->onContainer : _tones->gray];
    [b setRest:on ? 0.3 : 0.5 pressed:0.2 animated:YES];
    b.accessibilityTraits = on ? UIAccessibilityTraitButton | UIAccessibilityTraitSelected : UIAccessibilityTraitButton;
}
- (void)paintToggles {
    CLDMusicEngine *e = CLDMusicEngine.shared;
    [self toggle:_shuffle on:e.shuffle];
    _repeat.glyph = e.repeat ? @"repeat_one" : @"repeat";
    [self toggle:_repeat on:e.repeat];
    [self toggle:_romaji on:_romajiOn];
    [self toggle:_translate on:_translateOn];
    BOOL alone = _wordsSeg.hidden;
    [self segment:_wordsSeg on:_mode == CLDFullWords corners:(CLDTuneCorners){ 20, 6, 6, 20 }];
    [self segment:_queueSeg on:_mode == CLDFullQueue corners:alone ? (CLDTuneCorners){ 20, 20, 20, 20 } : (CLDTuneCorners){ 6, 20, 20, 6 }];
}
- (void)segment:(CLDTuneSegment *)s on:(BOOL)on corners:(CLDTuneCorners)c {
    [s setCorners:on ? (CLDTuneCorners){ 20, 20, 20, 20 } : c fill:on ? _tones->container : [_tones->text colorWithAlphaComponent:_dark ? 0.1 : 0.07]
              ink:on ? _tones->onContainer : _tones->text];
    s.accessibilityTraits = on ? UIAccessibilityTraitButton | UIAccessibilityTraitSelected : UIAccessibilityTraitButton;
}
- (void)paintLike {
    NSDictionary *t = [CLDMusicEngine.shared current];
    BOOL liked = t && CLDMusicLiked(t);
    _like.glyph = liked ? @"favorite_fill" : @"favorite";
    _like.ink = liked ? _tones->primary : _tones->text;
    _like.accessibilityTraits = liked ? UIAccessibilityTraitButton | UIAccessibilityTraitSelected : UIAccessibilityTraitButton;
}

#pragma mark the glow

- (void)breathe:(BOOL)on {
    on = on && !UIAccessibilityIsReduceMotionEnabled() && self.view.window != nil;
    if (on == _breathing) return;
    _breathing = on;
    CALayer *l = _glowBreath.layer;
    if (!on) {   // it stops where it is
        CALayer *seen = l.presentationLayer;
        CGFloat a = seen ? seen.opacity : 0.86;
        [l removeAnimationForKey:@"cld.breathe"];
        _glowBreath.alpha = a;
        CGFloat z = 1 + 0.06 * (a - 0.72) / 0.28;
        _glowBreath.transform = CGAffineTransformMakeScale(z, z);
        return;
    }
    // a sine of 7 s, from the point of the breath it stopped at
    CGFloat from = asin(MAX(-1, MIN(1, (_glowBreath.alpha - 0.72) / 0.28 * 2 - 1)));
    NSMutableArray *o = [NSMutableArray array], *z = [NSMutableArray array];
    for (int i = 0; i <= 70; i++) {
        CGFloat t = (sin(from + 2 * M_PI * i / 70) + 1) / 2;
        [o addObject:@(0.72 + 0.28 * t)]; [z addObject:@(1 + 0.06 * t)];
    }
    CAKeyframeAnimation *a = [CAKeyframeAnimation animationWithKeyPath:@"opacity"], *b = [CAKeyframeAnimation animationWithKeyPath:@"transform.scale"];
    a.values = o; b.values = z;
    CAAnimationGroup *g = [CAAnimationGroup animation];
    g.animations = @[a, b];
    g.duration = 7;
    g.repeatCount = HUGE_VALF;
    g.removedOnCompletion = NO;
    [l addAnimation:g forKey:@"cld.breathe"];
}
- (void)setGlowPicture:(UIImage *)pic {   // over the old one in 0.7 s
    if (self.view.window && !UIAccessibilityIsReduceMotionEnabled()) {
        CATransition *f = [CATransition animation];
        f.type = kCATransitionFade; f.duration = 0.7;
        [_glow.layer addAnimation:f forKey:@"cld.swapGlow"];
    }
    _glow.image = pic;
}
- (void)ambientTap {
    BOOL on = !self.ambientOn;
    CLDHapticSelect();
    [CLDSettings.shared setBool:on forKey:@"music.ambient"];
    _ambient.alpha = on ? 1 : 0.5;
    _glowLevel.hidden = !on;
    [self breathe:on && CLDMusicEngine.shared.player.playing];
}

#pragma mark what plays

- (void)refresh {
    CLDMusicEngine *e = CLDMusicEngine.shared;
    NSDictionary *t = [e current];
    if (!t) { if (_appeared) [self close]; return; }
    NSString *key = CLDMusicTrackKey(t);
    double d = e.player.duration, c = e.player.currentTime;
    if (![key isEqualToString:_trackKey ?: @"-"]) {
        _trackKey = key;
        _title.text = [t[@"title"] isKindOfClass:NSString.class] && [t[@"title"] length] ? t[@"title"] : CLDL(@"Без названия");
        _artist.text = CLDMusicAuthor(t) ?: @"";
        _source.text = CLDMusicSourceName(t) ?: (e.uid.length ? [@"@" stringByAppendingString:e.nick ?: @""] : e.nick ?: @"");
        [self paintLike];
        [self showCover:t];
        [self.view setNeedsLayout];
    }
    // the words' button is there for every track but TikTok's short sounds (under a minute)
    BOOL shortOne = [CLDMusicSourceName(t) isEqualToString:@"TikTok"] && d > 0 && d < 60;
    if (shortOne != _wordsSeg.hidden) {
        _wordsSeg.hidden = shortOne;
        [self.view setNeedsLayout];
        if (shortOne && _mode == CLDFullWords) [self setMode:CLDFullCover];
    }
    [self findWords:t key:key length:d];
    BOOL playing = e.player.playing, waiting = [e busy];
    _play.glyph = playing || waiting ? @"pause_fill" : @"play_arrow_fill";
    _play.accessibilityLabel = playing || waiting ? CLDL(@"Пауза") : CLDL(@"Играть");
    _play.loading = waiting;
    [_play setRest:playing ? 0.3 : 0.5 pressed:0.2 animated:YES];
    _next.alpha = [e hasNext] ? 1 : 0.4;
    _wave.playing = playing;
    _wave.duration = d;
    if (!_wave.dragging) _wave.progress = d > 0 ? c / d : 0;
    [self breathe:self.ambientOn && playing];
    if (_mode == CLDFullWords) [self follow:c];
    [self paintToggles];
    // the queue: filled anew when its tracks change, else only the one that plays is marked
    NSString *sig = [NSString stringWithFormat:@"%p %lu", e.tracks, (unsigned long)e.tracks.count];
    if (![sig isEqualToString:_queueSig ?: @""]) { _queueSig = sig; [_queue reloadData]; } else [self markQueue];
}
- (void)showCover:(NSDictionary *)t {
    NSString *cover = [t[@"cover"] isKindOfClass:NSString.class] ? t[@"cover"] : @"";
    if ([cover isEqualToString:_coverKey ?: @"-"]) return;
    _coverKey = cover;
    __weak CLDMusicFullVC *ws = self;
    void (^none)(void) = ^{ CLDMusicFullVC *s = ws; if (!s) return; s->_art.image = nil; s->_note.hidden = NO; [s setGlowPicture:nil]; };
    if (!cover.length) { none(); return; }
    BOOL dark = _dark;
    CLDMusicCoverFor(t, ^(UIImage *img) {
        CLDMusicFullVC *s = ws;
        if (!s || s->_closing || ![s->_coverKey isEqualToString:cover]) return;
        if (!img) { none(); return; }
        s->_note.hidden = YES;
        s->_art.image = img;
        if (s.view.window) { [s->_art.layer removeAllAnimations]; s->_art.alpha = 0; CLDTuneRun(s->_art.layer, @"opacity", 1, 0.25, CLDTuneUsual()); }
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            UIColor *seed = CLDCoverPick(img), *base = CLDHexColor(dark ? 0x121212 : 0xFAFAFA);
            UIImage *glow = CLDCoverGlow(img);
            CLDPlayerTones *k = seed ? [CLDPlayerTones seed:seed bg:CLDSoften(seed, base, dark) base:base dark:dark] : nil;
            dispatch_async(dispatch_get_main_queue(), ^{
                CLDMusicFullVC *s2 = ws;
                if (!s2 || s2->_closing || ![s2->_coverKey isEqualToString:cover]) return;
                [s2 setGlowPicture:glow];
                if (k) [s2 turnTo:k];
            });
        });
    });
}
- (void)likeTap {
    NSDictionary *t = [CLDMusicEngine.shared current];
    if (!t) return;
    CLDHapticLight();
    CLDMusicToggleLike(t, self);
    [self paintLike];
    CLDTunePop(_like);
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

#pragma mark the sheet

- (void)viewWillAppear:(BOOL)a {
    [super viewWillAppear:a];
    if (_appeared) return;
    if (UIAccessibilityIsReduceMotionEnabled()) self.view.alpha = 0;
    else self.view.transform = CGAffineTransformMakeTranslation(0, MAX(self.view.bounds.size.height, UIScreen.mainScreen.bounds.size.height));
}
- (void)viewDidAppear:(BOOL)a {
    [super viewDidAppear:a];
    if (!_appeared) {
        _appeared = YES;
        if (UIAccessibilityIsReduceMotionEnabled()) [UIView animateWithDuration:0.2 animations:^{ self.view.alpha = 1; }];
        else [self slideTo:0 secs:0.32 ease:CLDTuneSlow(2.4) then:nil];
    }
    [self breathe:self.ambientOn && CLDMusicEngine.shared.player.playing];
}
- (void)viewDidDisappear:(BOOL)a { [super viewDidDisappear:a]; [self breathe:NO]; }
- (void)roundTop:(BOOL)on {   // corners 28 while it is not all the way up
    CALayer *l = self.view.layer;
    l.cornerRadius = on ? 28 : 0;
    l.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;
    l.masksToBounds = on;
}
- (void)slideTo:(CGFloat)y secs:(CFTimeInterval)secs ease:(CLDTuneEase)ease then:(void (^)(void))then {
    [self roundTop:YES];
    __weak CLDMusicFullVC *ws = self;
    [CATransaction begin];
    [CATransaction setCompletionBlock:^{
        CLDMusicFullVC *s = ws;
        if (s && y <= 0 && s->_pan.state != UIGestureRecognizerStateChanged && !s->_closing) [s roundTop:NO];
        if (then) then();
    }];
    CLDTuneRun(self.view.layer, @"transform.translation.y", y, secs, ease);
    [CATransaction commit];
}
- (void)close {
    if (_closing) return;
    _closing = YES;
    void (^gone)(void) = ^{ [self dismissViewControllerAnimated:NO completion:nil]; };
    if (!self.view.window) gone();
    else if (UIAccessibilityIsReduceMotionEnabled()) [UIView animateWithDuration:0.2 animations:^{ self.view.alpha = 0; } completion:^(__unused BOOL f) { gone(); }];
    else [self slideTo:self.view.bounds.size.height secs:0.24 ease:CLDTuneSlow(1) then:gone];
}
- (BOOL)accessibilityPerformEscape { if (_mode != CLDFullCover) [self setMode:CLDFullCover]; else [self close]; return YES; }
- (UITableView *)list { return _mode == CLDFullWords ? _words : _mode == CLDFullQueue ? _queue : nil; }
// Pulled down it follows the finger; past a quarter of its height or faster than 900 pt/s it closes, else it goes back in
// 220 ms. Not from a list that can still scroll up, nor from the wave.
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    if (g != _pan) return YES;
    CGPoint v = [_pan velocityInView:self.view], at = [_pan locationInView:self.view];
    if (v.y <= 0 || v.y < fabs(v.x) * 1.5) return NO;
    if (at.y >= CGRectGetMinY(_wave.frame) && at.y <= CGRectGetMaxY(_wave.frame)) return NO;
    UITableView *l = self.list;
    return !(l && CGRectContainsPoint(l.bounds, [_pan locationInView:l]) && l.contentOffset.y > -l.contentInset.top + 0.5);
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)o {
    return g == _pan && o == self.list.panGestureRecognizer;
}
- (void)pull:(UIPanGestureRecognizer *)g {
    if (_closing) return;
    CGFloat y = MAX(0, [g translationInView:self.view.superview ?: self.view].y);
    if (g.state == UIGestureRecognizerStateBegan) {
        UIPanGestureRecognizer *theirs = self.list.panGestureRecognizer;
        theirs.enabled = NO; theirs.enabled = YES;
        [self.view.layer removeAnimationForKey:@"cld.tune.transform.translation.y"];
        [self roundTop:YES];
    }
    if (g.state == UIGestureRecognizerStateBegan || g.state == UIGestureRecognizerStateChanged) { self.view.transform = CGAffineTransformMakeTranslation(0, y); return; }
    if (g.state != UIGestureRecognizerStateEnded && g.state != UIGestureRecognizerStateCancelled) return;
    CGFloat speed = [g velocityInView:self.view.superview ?: self.view].y;
    if (g.state == UIGestureRecognizerStateEnded && (y > self.view.bounds.size.height * 0.25 || speed > 900)) [self close];
    else [self slideTo:0 secs:0.22 ease:CLDTuneSlow(1) then:nil];
}

#pragma mark the places

// Fields 24 (a column of 560 on an iPad), the top row 52 under the status bar + 4, the bottom row 48 over the foot + 12. What
// the blocks between them leave free holds the cover and three equal gaps: side = max(120, min(width, free − 36)), the middle
// is the side and two gaps, the third stands over the bottom row.
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect b = self.view.bounds;
    UIEdgeInsets s = self.view.safeAreaInsets;
    CGFloat W = b.size.width, H = b.size.height, F = W > 640 ? floor((W - 560) / 2) : 24, top = s.top + 4, foot = H - s.bottom - 12, w = W - F * 2;
    [CATransaction begin]; [CATransaction setDisableActions:YES]; _bg.frame = b; [CATransaction commit];
    _close.frame = CGRectMake(F - 12, top + 2, 48, 48);
    _ambient.frame = CGRectMake(W - F + 12 - 48, top + 2, 48, 48);
    _caption.frame = CGRectMake(F + 48, top + 8, w - 96, 16);
    _source.frame = CGRectMake(F + 48, top + 25, w - 96, 19);
    const CGFloat words = 32 + 2 + 22, wave = 54, keys = 80;
    CGFloat free = MAX(0, foot - top - 52 - words - 10 - wave - 8 - keys - 4 - 48);
    CGFloat side = MAX(120, MIN(w, free - 36)), gap = MAX(0, (free - side) / 3), y = top + 52, middle = side + gap * 2;
    CGFloat art = MIN(w, middle);
    CGRect cf = CGRectMake((W - art) / 2, y + (middle - art) / 2, art, art);
    _cover.frame = cf;
    _coverClip.frame = _art.frame = _cover.bounds;
    _cover.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:_cover.bounds cornerRadius:28].CGPath;
    _note.frame = CGRectMake((art - 96) / 2, (art - 96) / 2, 96, 96);
    _glowLevel.frame = b;
    _glowBreath.bounds = b;
    _glowBreath.center = CGPointMake(W / 2, H / 2);
    _glow.frame = CGRectInset(cf, -art * 0.62, -art * 0.62);
    _wordsPage.frame = _queuePage.frame = CGRectMake(F, y, w, middle);
    [self layoutWords];
    _queueTitle.frame = CGRectMake(0, 0, w, 30);
    _queue.frame = CGRectMake(0, 38, w, MAX(0, middle - 38));
    y += middle;
    _like.frame = CGRectMake(W - F + 12 - 48, y + 4, 48, 48);
    CGFloat tw = w - 8 - 48 + 12;
    _title.frame = CGRectMake(F, y, tw, 32);
    _artist.frame = CGRectMake(F, y + 34, tw, 22);
    y += words + 10;
    _wave.frame = CGRectMake(F - 6, y, w + 12, wave);
    y += wave + 8;
    CLDTuneButton *five[5] = { _shuffle, _prev, _play, _next, _repeat };
    CGFloat sizes[5] = { 48, 60, 80, 60, 48 }, x = F - 4, between = MAX(0, (w + 8 - 296) / 4);
    for (int i = 0; i < 5; i++) { five[i].frame = CGRectMake(x, y + (keys - sizes[i]) / 2, sizes[i], sizes[i]); x += sizes[i] + between; }
    y = foot - 48;
    _profile.frame = CGRectMake(F - 12, y, 48, 48);
    _share.frame = CGRectMake(W - F + 12 - 48, y, 48, 48);
    CGFloat a = _wordsSeg.hidden ? 0 : _wordsSeg.width, q = _queueSeg.width, both = a + (a > 0 ? 2 : 0) + q;
    x = (W - both) / 2;
    if (a > 0) { _wordsSeg.frame = CGRectMake(x, y + 4, a, 40); x += a + 2; }
    _queueSeg.frame = CGRectMake(x, y + 4, q, 40);
}
- (void)layoutWords {
    CGFloat w = _wordsPage.bounds.size.width, h = _wordsPage.bounds.size.height, head = _info.hidden ? 40 : 46, x = w, by = (head - 40) / 2;
    if (!_translate.hidden) { x -= 40; _translate.frame = CGRectMake(x, by, 40, 40); x -= 4; }
    if (!_romaji.hidden) { x -= 40; _romaji.frame = CGRectMake(x, by, 40, 40); }
    _wordsTitle.frame = CGRectMake(0, _info.hidden ? 5 : 0, x, 30);
    _info.frame = CGRectMake(0, 30, x, 16);
    _words.frame = CGRectMake(0, head + 4, w, MAX(0, h - head - 4));
    CGFloat mid = CGRectGetMidY(_words.frame);
    _spin.frame = CGRectMake((w - 44) / 2, mid - 22, 44, 44);
    _status.frame = CGRectMake(0, mid - 11, w, 22);
    [self fadeEdges];
}
// the words fade over 40 pt at an edge they go on past
- (void)fadeEdges {
    CGFloat h = _words.bounds.size.height;
    if (h < 100) { _words.layer.mask = nil; return; }
    CAGradientLayer *m = [_words.layer.mask isKindOfClass:CAGradientLayer.class] ? (CAGradientLayer *)_words.layer.mask : [CAGradientLayer layer];
    CGFloat above = _words.contentOffset.y + _words.contentInset.top, under = _words.contentSize.height + _words.contentInset.bottom - h - _words.contentOffset.y;
    CGFloat a = 40 * MAX(0, MIN(1, above / 40)) / h, u = 40 * MAX(0, MIN(1, under / 40)) / h;
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    m.frame = _words.bounds;
    m.colors = @[(id)UIColor.clearColor.CGColor, (id)UIColor.blackColor.CGColor, (id)UIColor.blackColor.CGColor, (id)UIColor.clearColor.CGColor];
    m.locations = @[@0, @(a), @(1 - u), @1];
    [CATransaction commit];
    _words.layer.mask = m;
}
- (void)flip:(CLDFullMode)m { CLDHapticSelect(); [self setMode:_mode == m ? CLDFullCover : m]; }
- (void)setMode:(CLDFullMode)m {
    if (m == _mode) return;
    CLDFullMode was = _mode;
    _mode = m;
    UIView *pages[3] = { _cover, _wordsPage, _queuePage };
    [self fade:pages[was] show:NO];
    [self fade:pages[m] show:YES];
    CLDTuneRun(_glowLevel.layer, @"opacity", (_dark ? 0.9 : 0.6) * (m == CLDFullCover ? 1 : 0.4), 0.3, CLDTuneUsual());
    [self paintToggles];
    if (m == CLDFullWords) {
        _lineNow = -1;
        [self wordsState];
        [_words reloadData];
        [self follow:CLDMusicEngine.shared.player.currentTime];
    }
    if (m != CLDFullQueue) return;
    [_queue reloadData];
    [_queue layoutIfNeeded];
    NSInteger i = CLDMusicEngine.shared.index;
    if (i >= 0 && i < [_queue numberOfRowsInSection:0])
        _queue.contentOffset = CGPointMake(0, MAX(0, MIN(MAX(0, _queue.contentSize.height - _queue.bounds.size.height), i * 60 - 8)));
}
// what goes is out in 150 ms while what comes is in in 200
- (void)fade:(UIView *)v show:(BOOL)on {
    if (on) { [v.layer removeAllAnimations]; v.hidden = NO; v.alpha = 0; }
    [CATransaction begin];
    if (!on) [CATransaction setCompletionBlock:^{ if (v.alpha < 0.01) v.hidden = YES; }];
    CLDTuneRun(v.layer, @"opacity", on ? 1 : 0, on ? 0.2 : 0.15, CLDTuneUsual());
    [CATransaction commit];
}

#pragma mark the words

- (void)findWords:(NSDictionary *)t key:(NSString *)key length:(double)d {
    if ([key isEqualToString:_lyricsKey ?: @"-"] || (d <= 0 && CLDMusicEngine.shared.loading)) return;
    _lyricsKey = key;
    _lines = _rows = nil; _plain = nil; _texts = _latin = _translated = nil;
    _lineNow = -1;
    _lyricsDone = _translating = _needsLatin = _otherLang = NO;
    [self pulse:NO];
    [_words reloadData];
    _words.contentOffset = CGPointMake(0, -_words.contentInset.top);
    [self wordsState];
    __weak CLDMusicFullVC *ws = self;
    CLDLyricsFor(t, d, ^(NSArray<NSDictionary *> *lines, NSString *plain) {
        CLDMusicFullVC *s = ws;
        if (!s || ![s->_lyricsKey isEqualToString:key]) return;
        s->_lines = lines; s->_plain = plain; s->_lyricsDone = YES;
        [s buildWords];
        [s wordsState];
        [s->_words reloadData];
        [s follow:CLDMusicEngine.shared.player.currentTime];
    });
}
// a turning shape while they are looked for, «Текст не нашёлся» when there are none, the header's parts only with something to do
- (void)wordsState {
    BOOL some = _rows.count > 0;
    _spin.hidden = _lyricsDone;
    _status.hidden = !_lyricsDone || some;
    _words.hidden = _info.hidden = !some;
    _romaji.hidden = !(some && _needsLatin);
    _translate.hidden = !(some && _otherLang);
    [self layoutWords];
}
// 22.12 (the reference's TuneScreen.showLyrics): timed lines one row each; untimed words line by line, an empty line a gap of
// 18, «[Припев]» a small label in capitals; «Текст: LRCLIB» at the end. Then the Latin letters (CJK) and whether the words are
// in another language than the mod's (the translation's toggle).
- (void)buildWords {
    NSMutableArray *rows = [NSMutableArray array];
    NSMutableArray<NSString *> *words = [NSMutableArray array];
    if (_lines.count) {
        for (NSDictionary *l in _lines) {
            [rows addObject:@{ @"k": @"line", @"w": [l[@"w"] length] ? l[@"w"] : @"♪", @"t": l[@"t"] ?: @0, @"i": @(words.count) }];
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
    _texts = words;
    _info.text = _lines.count ? @"LRCLIB" : [NSString stringWithFormat:@"LRCLIB · %@", CLDL(@"без синхронизации")];
    _needsLatin = NO;
    for (NSString *w in words) if (CLDNeedsLatin(w)) { _needsLatin = YES; break; }
    NSString *key = _lyricsKey;
    __weak CLDMusicFullVC *ws = self;
    if (_needsLatin) dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSArray *lat = CLDLatinLines(words);
        dispatch_async(dispatch_get_main_queue(), ^{
            CLDMusicFullVC *s2 = ws;
            if (!s2 || ![s2->_lyricsKey isEqualToString:key]) return;
            s2->_latin = lat;
            [s2->_words reloadData];
        });
    });
    NSString *lang = words.count ? [NSLinguisticTagger dominantLanguageForString:[words componentsJoinedByString:@"\n"]] : nil;
    if (lang.length > 2) lang = [lang substringToIndex:2];   // «zh-Hans» → «zh»
    _otherLang = lang.length == 2 && ![lang isEqualToString:CLDLang()];
    if (_otherLang && _translateOn) [self startTranslation];
}
- (NSString *)latinFor:(NSDictionary *)row {
    NSUInteger i = [row[@"i"] unsignedIntegerValue];
    return _romajiOn && _needsLatin && row[@"i"] && i < _latin.count ? _latin[i] : nil;
}
- (NSString *)translationFor:(NSDictionary *)row {
    NSUInteger i = [row[@"i"] unsignedIntegerValue];
    return _translateOn && _otherLang && row[@"i"] && i < _translated.count ? _translated[i] : nil;
}
- (void)pulse:(BOOL)on {
    CALayer *l = _translate.icon.layer;
    [l removeAnimationForKey:@"cld.pulse"];
    if (!on || UIAccessibilityIsReduceMotionEnabled()) return;
    CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"opacity"];
    a.fromValue = @1; a.toValue = @0.35; a.duration = 0.6;
    a.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    a.autoreverses = YES; a.repeatCount = HUGE_VALF;
    [l addAnimation:a forKey:@"cld.pulse"];
}
- (void)startTranslation {
    if (_translating || _translated || !_texts.count || !_otherLang) return;
    _translating = YES;
    [self pulse:YES];
    NSString *key = _lyricsKey;
    __weak CLDMusicFullVC *ws = self;
    CLDLyricsTranslate(key, _texts, CLDLang(), ^(NSArray<NSString *> *out) {
        CLDMusicFullVC *s = ws;
        if (!s || ![s->_lyricsKey isEqualToString:key]) return;
        s->_translating = NO;
        [s pulse:NO];
        if (!out) {
            s->_translateOn = NO;
            [CLDSettings.shared setBool:NO forKey:@"music.translate"];
            [s paintToggles];
            CLDMusicTell(s, CLDL(@"Не получилось перевести текст"));
            return;
        }
        s->_translated = out;
        [s->_words reloadData];
    });
}
- (void)romajiTap {
    CLDHapticSelect();
    _romajiOn = !_romajiOn;
    [CLDSettings.shared setBool:_romajiOn forKey:@"music.romaji"];
    [self paintToggles];
    [_words reloadData];
}
- (void)translateTap {
    CLDHapticSelect();
    _translateOn = !_translateOn;
    [CLDSettings.shared setBool:_translateOn forKey:@"music.translate"];
    if (_translateOn) [self startTranslation];
    [self paintToggles];
    [_words reloadData];
}
// the line that is sung comes up from 0.4 in 250 ms and is led at a third of the height, but not for 3 s after a touch
- (void)follow:(double)at {
    if (!_lines.count || _mode != CLDFullWords) return;
    NSInteger now = -1;
    for (NSUInteger i = 0; i < _lines.count; i++) if ([_lines[i][@"t"] doubleValue] <= at + 0.25) now = (NSInteger)i; else break;
    if (now == _lineNow) return;
    NSInteger was = _lineNow;
    _lineNow = now;
    for (NSNumber *n in @[@(was), @(now)]) {
        if (n.integerValue < 0) continue;
        UITableViewCell *c = [_words cellForRowAtIndexPath:[NSIndexPath indexPathForRow:n.integerValue inSection:0]];
        if (c) CLDTuneRun(c.contentView.layer, @"opacity", n.integerValue == now ? 1 : 0.4, 0.25, CLDTuneUsual());
    }
    if (now < 0 || CACurrentMediaTime() - _touchedAt <= 3 || now >= [_words numberOfRowsInSection:0]) return;
    CGRect r = [_words rectForRowAtIndexPath:[NSIndexPath indexPathForRow:now inSection:0]];
    CGFloat least = -_words.contentInset.top, most = MAX(least, _words.contentSize.height + _words.contentInset.bottom - _words.bounds.size.height);
    [_words setContentOffset:CGPointMake(0, MAX(least, MIN(most, CGRectGetMinY(r) - _words.bounds.size.height / 3))) animated:!UIAccessibilityIsReduceMotionEnabled()];
}
- (void)scrollViewDidScroll:(UIScrollView *)sv { if (sv == _words) [self fadeEdges]; }
- (void)scrollViewWillBeginDragging:(UIScrollView *)sv { if (sv == _words) _touchedAt = CACurrentMediaTime(); }
- (void)scrollViewDidEndDragging:(UIScrollView *)sv willDecelerate:(__unused BOOL)d { if (sv == _words) _touchedAt = CACurrentMediaTime(); }

#pragma mark the lists

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(__unused NSInteger)s {
    return (NSInteger)(tv == _queue ? CLDMusicEngine.shared.tracks.count : _rows.count);
}
- (CGFloat)tableView:(UITableView *)tv heightForRowAtIndexPath:(NSIndexPath *)ip {
    if (tv == _queue) return 60;
    NSDictionary *row = (NSUInteger)ip.row < _rows.count ? _rows[(NSUInteger)ip.row] : nil;
    NSString *kind = row[@"k"];
    if ([kind isEqualToString:@"gap"]) return 18;
    if ([kind isEqualToString:@"label"]) return 6 + ceil(CLDTTFont(13, UIFontWeightMedium).lineHeight) + 4;
    if ([kind isEqualToString:@"credit"]) return 24 + ceil(CLDTTFont(12, UIFontWeightRegular).lineHeight);
    BOOL timed = _lines.count > 0;
    CGFloat w = tv.bounds.size.width, h = timed ? 16 : 8;
    NSString *ru = [self latinFor:row], *tr = [self translationFor:row];
    if (ru.length) h += CLDTextHeight(ru, CLDTTFont(timed ? 14 : 13, UIFontWeightMedium), w, 0) + 1;
    h += CLDTextHeight(row[@"w"], CLDTTFont(timed ? 24 : 20, UIFontWeightMedium), w, timed ? 2 : 3);
    if (tr.length) h += 2 + CLDTextHeight(tr, CLDTTFont(14, UIFontWeightRegular), w, 0);
    return h;
}
- (void)markQueue {
    if (_mode != CLDFullQueue) return;
    for (NSIndexPath *ip in _queue.indexPathsForVisibleRows)
        [(CLDQueueRow *)[_queue cellForRowAtIndexPath:ip] wear:_tones now:ip.row == CLDMusicEngine.shared.index];
}
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    CLDPlayerTones *k = _tones;
    if (tv == _queue) {
        CLDQueueRow *c = [tv dequeueReusableCellWithIdentifier:@"q" forIndexPath:ip];
        NSArray *all = CLDMusicEngine.shared.tracks;
        [c show:(NSUInteger)ip.row < all.count ? all[(NSUInteger)ip.row] : nil];
        [c wear:k now:ip.row == CLDMusicEngine.shared.index];
        return c;
    }
    // timed lines 24 (8 above and below), untimed 20 (4); their Latin letters above in 14 / 13 and the translation under in 14,
    // both at 0.7; a timed line at 0.4 until it is sung
    UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    c.backgroundColor = UIColor.clearColor;
    c.selectionStyle = UITableViewCellSelectionStyleNone;
    NSDictionary *row = (NSUInteger)ip.row < _rows.count ? _rows[(NSUInteger)ip.row] : nil;
    NSString *kind = row[@"k"];
    CGFloat w = tv.bounds.size.width;
    if ([kind isEqualToString:@"label"] || [kind isEqualToString:@"credit"]) {
        BOOL label = [kind isEqualToString:@"label"];
        UILabel *l = [UILabel new];
        UIFont *f = CLDTTFont(label ? 13 : 12, label ? UIFontWeightMedium : UIFontWeightRegular);
        l.attributedText = [[NSAttributedString alloc] initWithString:row[@"w"] ?: @"" attributes:@{
            NSFontAttributeName: f, NSKernAttributeName: @(label ? 13 * 0.06 : 0), NSForegroundColorAttributeName: label ? k->primary : k->gray }];
        l.frame = CGRectMake(0, label ? 6 : 24, w, ceil(f.lineHeight));
        [c.contentView addSubview:l];
        return c;
    }
    if (![kind isEqualToString:@"line"]) return c;   // a gap
    BOOL timed = _lines.count > 0;
    NSString *ru = [self latinFor:row], *tr = [self translationFor:row];
    __block CGFloat y = timed ? 8 : 4;
    void (^put)(NSString *, UIFont *, CGFloat, CGFloat) = ^(NSString *text, UIFont *f, CGFloat alpha, CGFloat spacing) {
        NSMutableParagraphStyle *ps = [NSMutableParagraphStyle new];
        ps.lineSpacing = spacing;
        UILabel *l = [UILabel new];
        l.numberOfLines = 0;
        l.attributedText = [[NSAttributedString alloc] initWithString:text attributes:@{
            NSFontAttributeName: f, NSParagraphStyleAttributeName: ps, NSForegroundColorAttributeName: [k->text colorWithAlphaComponent:alpha] }];
        CGFloat h = CLDTextHeight(text, f, w, spacing);
        l.frame = CGRectMake(0, y, w, h);
        y += h;
        [c.contentView addSubview:l];
    };
    if (ru.length) { put(ru, CLDTTFont(timed ? 14 : 13, UIFontWeightMedium), 0.7, 0); y += 1; }
    put(row[@"w"] ?: @"", CLDTTFont(timed ? 24 : 20, UIFontWeightMedium), 1, timed ? 2 : 3);
    if (tr.length) { y += 2; put(tr, CLDTTFont(14, UIFontWeightRegular), 0.7, 0); }
    if (timed) c.contentView.alpha = ip.row == _lineNow ? 1 : 0.4;
    return c;
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    CLDMusicEngine *e = CLDMusicEngine.shared;
    if (tv == _queue) {
        if ((NSUInteger)ip.row >= e.tracks.count) return;
        CLDHapticSelect();
        e.index = ip.row;
        [e start];
        return;
    }
    // a timed line plays from its moment, and the music goes on if it was paused
    NSDictionary *row = (NSUInteger)ip.row < _rows.count ? _rows[(NSUInteger)ip.row] : nil;
    if (![row[@"t"] respondsToSelector:@selector(doubleValue)] || !e.player) return;
    _touchedAt = 0;
    [e seekToTime:[row[@"t"] doubleValue]];
    if (!e.player.playing) [e toggle];
}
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

void CLDMusicEdit(UIViewController *host);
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

// 25.12 (the reference's ProfileTrack): the capsule in the profile starts the track, pauses it and goes on
void CLDMusicTapProfile(NSString *uid, NSString *nick, UIView *header) {
    NSArray *tracks = gLists[uid];
    if (!tracks.count) return;
    CLDMusicEngine *e = CLDMusicEngine.shared;
    if ([e.uid isEqualToString:uid] && [e current] && (e.player || e.loading)) [e toggle];
    else [e playTracks:tracks uid:uid nick:nick index:0];
    e.pulseView = CLDHeaderPicture(header);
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
    CLDMusicPresentFull(win.rootViewController);
}
BOOL CLDMusicLoadingFor(NSString *uid) { CLDMusicEngine *e = CLDMusicEngine.shared; return [e.uid isEqualToString:uid ?: @""] && [e busy]; }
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
        CLDKeepFor(@"music", me, gLists[me]);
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

void CLDMusicPlayList(NSArray<NSDictionary *> *tracks, NSInteger index, NSString *from) {
    if (!tracks.count) return;
    [CLDMusicEngine.shared playTracks:tracks uid:nil nick:from index:MAX(0, MIN(index, (NSInteger)tracks.count - 1))];
}
void CLDMusicSetMore(void (^more)(void (^add)(NSArray *tracks))) { CLDMusicEngine.shared.more = more; }
NSDictionary *CLDMusicNow(void) { return [CLDMusicEngine.shared current]; }
BOOL CLDMusicIsPlaying(void) { return CLDMusicEngine.shared.player.playing; }
BOOL CLDMusicIsLoading(void) { return CLDMusicEngine.shared.loading; }
BOOL CLDMusicIsBusy(void) { return [CLDMusicEngine.shared busy]; }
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
                CLDMusicTell(host, todo.count == 1 ? CLDL(@"Трек теперь в твоём профиле") : CLDL(@"Плейлист теперь в твоём профиле."));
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
                                          CLDMusicTell(host, CLDL(@"Название сохранено")); });
            return;
        }
        NSMutableDictionary *m = [track mutableCopy];
        m[@"profileTitle"] = n;
        CLDMusicPublish(host, @[m]);
    }];
    // 25.12: what the capsule's tap opened before is here now
    if (!track && mine) {
        [p item:@"play.circle" title:CLDL(@"Открыть плеер") detail:nil tap:^{
            CLDMusicEngine *e = CLDMusicEngine.shared;
            if (![e.uid isEqualToString:me] || !e.tracks.count) [e playTracks:CLDMusicFor(me, nil) uid:me nick:[CLDRegistry.shared currentUsername] index:0];
            CLDMusicPresentFull(host);
        }];
        [p item:@"music.note.list" title:CLDL(@"Все треки профиля") detail:CLDL(@"Порядок, обложки и скорость") tap:^{ CLDMusicEdit(host); }];
    }
    if (mine) [p quiet:CLDL(@"Убрать из профиля") tap:^{
        CLDMusicSave(host, @[], ^{ CLDMusicTell(host, CLDL(@"Трек убран из профиля")); });
    }];
    [p quiet:CLDL(@"Отмена") tap:nil];
    [p show];
}
// 22.12 (Saved 335952): why the track does not play, for the small player (the reference's TunePlayer.trouble)
NSString *CLDMusicTrouble(void) { return CLDMusicEngine.shared.trouble; }
