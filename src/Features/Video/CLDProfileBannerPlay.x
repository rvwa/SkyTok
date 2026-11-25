// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// Video banners in profiles play at once (0.90, owner: «сделай, что видео-баннеры прямо в профиле сразу
// анимированные»). TikTok's profile background (TTKProfileBackGroundComponent, Swift on an ObjC base) keeps a
// video banner as a still until its render state says autoPlay; the video itself is a TTKMediaPlayerViewController
// in the component's `mediaPlayerVC`. Whenever the component updates or its player's load state changes, TikTok's
// own «play when ready» flag is raised and the player is started — muted, as a banner should be. Leaving the
// profile / the app pauses it through TikTok's own handlers (handleAppWillResignActive, componentUnmount).
#import "CLDSafeKV.h"
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <AVFoundation/AVFoundation.h>
#import "CLDLogger.h"
#import "CLDDownloader.h"

static id CLDIvarObject(id obj, const char *name) {
    Ivar iv = class_getInstanceVariable(object_getClass(obj), name);
    if (!iv) return nil;
    const char *type = ivar_getTypeEncoding(iv);
    if (type && type[0] != '@' && type[0] != '\0') {
        // Swift reference ivars often carry no ObjC type: read the pointer slot, keep it only if it is an object.
        void *p = *(void **)((uint8_t *)(__bridge void *)obj + ivar_getOffset(iv));
        if ((uintptr_t)p < 0x100000 || ((uintptr_t)p & 7)) return nil;   // empty / not-yet-built Swift storage
        return [(__bridge id)p isKindOfClass:NSObject.class] ? (__bridge id)p : nil;
    }
    return object_getIvar(obj, iv);
}

static void CLDIvarSetBool(id obj, const char *name, BOOL v) {
    Ivar iv = class_getInstanceVariable(object_getClass(obj), name);
    if (iv) *((uint8_t *)(__bridge void *)obj + ivar_getOffset(iv)) = v ? 1 : 0;
}

__attribute__((unused)) static void CLDBannerPlay(id comp) {
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    @try {
        CLDIvarSetBool(comp, "shouldPlayWhenVideoReady", YES);
        id vc = CLDIvarObject(comp, "mediaPlayerVC");
        if (!vc) return;
        UIView *v = [vc respondsToSelector:@selector(view)] ? [vc view] : nil;
        if (v && !v.window) return;   // not on screen: nothing to animate
        if ([vc respondsToSelector:@selector(setMuted:)]) ((void (*)(id, SEL, BOOL))objc_msgSend)(vc, @selector(setMuted:), YES);
        SEL play = @selector(play);
        if ([vc respondsToSelector:play]) {
            ((void (*)(id, SEL))objc_msgSend)(vc, play);
            static int n; if (n++ < 3) CLDLog(@"profile banner: video started");
        }
    } @catch (__unused NSException *e) {}
}

// 2.1.1 (owner: «в профиле при заходе не нажимается на баннер, а он прям в профиле проигрывается без звука»): in
// 47.8 TikTok often builds no player for the banner until it is tapped (mediaPlayerVC stays nil, the banner is a
// still) — then nothing above can start. Our own muted, looping player is laid over the still, inside TikTok's
// banner view: backgroundInfo.videoInfo.awemeInfo → the post's video URL. It takes no touches (a tap still opens
// TikTok's banner screen), pauses off screen / in the background, and goes away with the component.
@interface CLDBannerPlayerView : UIView
@property (nonatomic, strong) AVQueuePlayer *player;
@property (nonatomic, strong) AVPlayerLooper *looper;
@property (nonatomic, copy) NSString *url;
@end
@implementation CLDBannerPlayerView
+ (Class)layerClass { return AVPlayerLayer.class; }
- (void)playURL:(NSString *)u {
    if ([u isEqualToString:self.url] && self.player) { [self resume]; return; }
    self.url = u;
    // TikTok's CDN answers its own app: the same user agent as TikTok's player.
    NSString *ua = [NSString stringWithFormat:@"com.zhiliaoapp.musically/%@ (iPhone; iOS %@; Scale/3.00)",
                    NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"] ?: @"47.8.0", UIDevice.currentDevice.systemVersion];
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:[NSURL URLWithString:u] options:@{ @"AVURLAssetHTTPHeaderFieldsKey": @{ @"User-Agent": ua } }];
    AVPlayerItem *item = [AVPlayerItem playerItemWithAsset:asset];
    self.player = [AVQueuePlayer queuePlayerWithItems:@[]];
    self.player.muted = YES;
    self.player.preventsDisplaySleepDuringVideoPlayback = NO;
    self.looper = [AVPlayerLooper playerLooperWithPlayer:self.player templateItem:item];
    AVPlayerLayer *pl = (AVPlayerLayer *)self.layer;
    pl.videoGravity = AVLayerVideoGravityResizeAspectFill;
    pl.player = self.player;
    self.alpha = 0;
    [self.player play];
    // Shown once the first frame is there — never a black box over the still.
    __weak typeof(self) ws = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [ws revealWhenReady:0]; });
}
- (void)revealWhenReady:(int)n {
    AVPlayerLayer *pl = (AVPlayerLayer *)self.layer;
    if (pl.isReadyForDisplay) {
        [UIView animateWithDuration:0.3 animations:^{ self.alpha = 1; }];
        static int ok; if (ok++ < 3) CLDLog(@"profile banner: preview playing");
        return;
    }
    AVPlayerItem *it = self.player.currentItem;
    if (it.status == AVPlayerItemStatusFailed || n > 40) {
        static int bad; if (bad++ < 4) CLDLog(@"profile banner: preview failed (%@)", it.error.localizedDescription ?: @"timeout");
        return;
    }
    __weak typeof(self) ws = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [ws revealWhenReady:n + 1]; });
}
- (void)resume { if (self.window && UIApplication.sharedApplication.applicationState == UIApplicationStateActive) [self.player play]; }
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window) [self resume]; else [self.player pause];
}
- (void)stop {
    [self.player pause];
    [self.looper disableLooping];
    ((AVPlayerLayer *)self.layer).player = nil;
    self.player = nil;
    self.looper = nil;
    [self removeFromSuperview];
}
@end

static const void *kBannerPlayerKey = &kBannerPlayerKey;
static const void *kBannerCompKey = &kBannerCompKey;   // on TikTok's banner view: its component, weakly
@interface CLDBannerCompBox : NSObject
@property (nonatomic, weak) id comp;
+ (instancetype)boxWith:(id)comp;
@end
@implementation CLDBannerCompBox
+ (instancetype)boxWith:(id)comp { CLDBannerCompBox *b = [self new]; b.comp = comp; return b; }
@end

// 2.1.17 (owner: «видео-баннеры анимируются в профиле без нажатия на них, сразу после захода в профиль»): in TikTok 47.8
// the banner's video info often carries only the post's id (awemeId) and no post (awemeInfo) — TikTok loads the post
// when the banner is tapped, and so did nothing play before that. The post is now loaded by its id right away
// (+[AWEAwemeManager requestAwemeItemWithID:completion:]) and kept, and the muted preview starts as soon as it is here.
static NSMutableDictionary<NSString *, id> *gBannerPosts;
static NSMutableSet<NSString *> *gBannerAsked;
static void CLDBannerInline(id comp);
static id CLDBannerPostFor(NSString *aid, id comp) {
    if (!aid.length) return nil;
    id have = gBannerPosts[aid];
    if (have) return have;
    if (!gBannerAsked) gBannerAsked = [NSMutableSet set];
    if ([gBannerAsked containsObject:aid]) return nil;
    [gBannerAsked addObject:aid];
    Class mgr = NSClassFromString(@"AWEAwemeManager");
    SEL req = NSSelectorFromString(@"requestAwemeItemWithID:completion:");
    if (![mgr respondsToSelector:req]) return nil;
    __weak id wc = comp;
    void (^done)(id, id) = ^(id a, __unused id b) {
        // only an object pointer is looked at (the first argument is the post in this build)
        if (!a || ((uintptr_t)(__bridge void *)a >> 32) == 0) return;
        Class am = NSClassFromString(@"AWEAwemeModel");
        if (![a isKindOfClass:am]) return;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!gBannerPosts) gBannerPosts = [NSMutableDictionary dictionary];
            gBannerPosts[aid] = a;
            id c = wc;
            if (c) CLDBannerInline(c);
        });
    };
    @try { ((void (*)(id, SEL, id, id))objc_msgSend)(mgr, req, aid, done); } @catch (__unused NSException *e) {}
    return nil;
}

static void CLDBannerInline(id comp) {
    @try {
        UIView *bg = CLDIvarObject(comp, "backgroundView");
        if (![bg isKindOfClass:UIView.class] || !bg.window) return;
        CLDBannerPlayerView *mine = objc_getAssociatedObject(comp, kBannerPlayerKey);
        id info = CLDIvarObject(comp, "backgroundInfo");
        id vinfo = info ? CLDIvarObject(info, "videoInfo") : nil;
        id aweme = vinfo ? CLDIvarObject(vinfo, "awemeInfo") : nil;
        if (!aweme && vinfo) {
            id aid = CLDSafeKV(vinfo, @"awemeId");   // a Swift String: only through a real getter, never as an ivar
            if ([aid isKindOfClass:NSString.class]) aweme = CLDBannerPostFor(aid, comp);
            if (!aweme) return;   // a video banner whose post is on its way: it plays once it is here
        }
        Class awemeCls = NSClassFromString(@"AWEAwemeModel");
        if (!aweme || !awemeCls || ![aweme isKindOfClass:awemeCls]) {   // a photo banner, or none: nothing of ours
            if (mine) { [mine stop]; objc_setAssociatedObject(comp, kBannerPlayerKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
            return;
        }
        // 2.1.6 (owner: «анимированные баннеры… после обновления профиля баннер снова статичный»; the preview did not
        // show): the stream TikTok itself plays (video.playURL / its bit-rate list), the download address only after it.
        NSString *u = nil;
        @try {
            id video = [aweme valueForKey:@"video"];
            for (NSString *k in @[@"playURL", @"h264URL", @"playLowBitURL"]) {
                id m = [video respondsToSelector:NSSelectorFromString(k)] ? [video valueForKey:k] : nil;
                for (NSString *lk in @[@"originURLList", @"URLList"]) {
                    id l = [m respondsToSelector:NSSelectorFromString(lk)] ? [m valueForKey:lk] : nil;
                    if ([l isKindOfClass:NSArray.class]) for (id x in l) if ([x isKindOfClass:NSString.class] && [x hasPrefix:@"http"]) { u = x; break; }
                    if (u) break;
                }
                if (u) break;
            }
        } @catch (__unused NSException *e) {}
        if (!u) u = [CLDDownloader noWatermarkURLForAweme:aweme];
        if (![u hasPrefix:@"http"]) return;
        // TikTok's own animated banner is up (after its full-screen preview): ours is not needed then.
        Class tikTokVideo = NSClassFromString(@"_TtC21TikTokUserProfileImpl43TTKProfileBackgroundVideoPreviewContentView");
        for (UIView *sv in bg.subviews) {
            if (tikTokVideo && [sv isKindOfClass:tikTokVideo] && !sv.hidden && sv.alpha > 0.05) {
                if (mine) { [mine stop]; objc_setAssociatedObject(comp, kBannerPlayerKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
                return;
            }
        }
        if (!mine) {
            mine = [[CLDBannerPlayerView alloc] initWithFrame:bg.bounds];
            mine.userInteractionEnabled = NO;
            objc_setAssociatedObject(comp, kBannerPlayerKey, mine, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        // 2.1.7 (owner: «аним-баннеры по размеру должны быть как обычные, а не на всю верхнюю плашку»; «градиент перехода
        // к баннеру так и не пофикшен»): the preview takes the place of TikTok's banner picture, not the whole background.
        // It sits right above the still (TTKProfileBackgroundView.imageView), with its frame, so TikTok's dim layers, its
        // fade into the page and the mod's accent fade stay on top of the video exactly as over a photo banner.
        UIView *still = CLDIvarObject(bg, "$__lazy_storage_$_imageView");
        if (![still isKindOfClass:UIView.class] || still.superview == nil || still.bounds.size.width < 40 || still.bounds.size.height < 20) {
            still = nil;
            for (UIView *sv in bg.subviews)
                if ([sv isKindOfClass:UIImageView.class] && ((UIImageView *)sv).image && sv.bounds.size.width >= bg.bounds.size.width * 0.8) { still = sv; break; }
        }
        UIView *host = still.superview ?: bg;
        if (mine.superview != host) [host addSubview:mine];
        // 2.1.10 (owner: «баннер растягивается на весь экран»): TikTok's background view can be as tall as the screen
        // (it carries the whole header in the new layout); the preview never goes past the banner strip.
        CGFloat stripH = MIN(bg.bounds.size.height, round(bg.bounds.size.width * 0.62));
        if (still && still.superview == host && still.bounds.size.height <= stripH * 1.15) {
            if ([host.subviews indexOfObject:mine] != [host.subviews indexOfObject:still] + 1) [host insertSubview:mine aboveSubview:still];
            mine.frame = still.frame;
            mine.transform = still.transform;
            mine.layer.mask = nil;
            mine.layer.cornerRadius = still.layer.cornerRadius;
            mine.clipsToBounds = YES;
            mine.autoresizingMask = still.autoresizingMask;
        } else {
            if (mine.superview != bg) [bg addSubview:mine];
            mine.transform = CGAffineTransformIdentity;
            mine.frame = CGRectMake(0, 0, bg.bounds.size.width, stripH);
            mine.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleBottomMargin;
            mine.clipsToBounds = YES;
            if (still && still.superview == bg) [bg insertSubview:mine aboveSubview:still]; else [bg sendSubviewToBack:mine];
        }
        objc_setAssociatedObject(bg, kBannerCompKey, [CLDBannerCompBox boxWith:comp], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [mine playURL:u];
        static int n; if (n++ < 3) CLDLog(@"profile banner: inline muted player");
    } @catch (__unused NSException *e) {}
}

%group Banner
%hook TTKProfileBackGroundComponent
// 2.1.5 (owner: «не делай, чтобы они сразу нажимались при заходе; сделай, чтобы у видео-баннеров при заходе на
// профиль вместо фото-превью было видео-превью»): TikTok's own banner player is no longer started (that played the
// banner as if it had been tapped). The still is simply covered by our muted looping preview; a tap still opens
// TikTok's banner screen as usual.
- (void)updateUI {
    %orig;
    // 2.1.7 (owner: «сразу анимированные прям в профиле, но это не всегда работает»): the banner view is often not in
    // the window yet at the first try, and nothing asked again. Now: a few tries while the profile settles, and again
    // whenever the banner view itself joins a window or lays out with a new size (hooks below).
    __weak id ws = self;
    for (NSNumber *t in @[@0.15, @0.5, @1.2, @2.5]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(t.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ id s = ws; if (s) CLDBannerInline(s); });
    }
}
- (void)componentUnmount {
    CLDBannerPlayerView *mine = objc_getAssociatedObject(self, kBannerPlayerKey);
    [mine stop];
    objc_setAssociatedObject(self, kBannerPlayerKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    %orig;
}
- (void)handleAppWillResignActive {
    %orig;
    [((CLDBannerPlayerView *)objc_getAssociatedObject(self, kBannerPlayerKey)).player pause];
}
- (void)handleAppDidBecomeActive {
    %orig;
    [(CLDBannerPlayerView *)objc_getAssociatedObject(self, kBannerPlayerKey) resume];
}
%end

%hook TTKProfileBackgroundView
- (void)didMoveToWindow {
    %orig;
    UIView *v = (UIView *)self;
    if (!v.window) return;
    id comp = ((CLDBannerCompBox *)objc_getAssociatedObject(v, kBannerCompKey)).comp;
    if (!comp) return;
    __weak id wc = comp;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ id c = wc; if (c) CLDBannerInline(c); });
}
- (void)layoutSubviews {
    %orig;
    UIView *v = (UIView *)self;
    id comp = ((CLDBannerCompBox *)objc_getAssociatedObject(v, kBannerCompKey)).comp;
    CLDBannerPlayerView *mine = comp ? objc_getAssociatedObject(comp, kBannerPlayerKey) : nil;
    if (!mine) return;
    // 2.1.10 (owner: «анимированные баннеры иногда пропадают»): TikTok rebuilt its banner views and took ours out with
    // them; it is put back on the next pass.
    if (!mine.superview || ![mine isDescendantOfView:v]) {
        static CFTimeInterval lastRetry;
        CFTimeInterval now = CACurrentMediaTime();
        if (now - lastRetry < 1.0) return;   // once a second at most
        lastRetry = now;
        __weak id wc = comp;
        dispatch_async(dispatch_get_main_queue(), ^{ id c = wc; if (c) CLDBannerInline(c); });
        return;
    }
    UIView *still = CLDIvarObject(v, "$__lazy_storage_$_imageView");
    CGFloat stripH = MIN(v.bounds.size.height, round(v.bounds.size.width * 0.62));
    if ([still isKindOfClass:UIView.class] && still.superview == mine.superview && still.bounds.size.height <= stripH * 1.15 && !CGRectEqualToRect(still.frame, mine.frame)) {
        mine.frame = still.frame;
        mine.transform = still.transform;
    }
}
%end
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;   // 2.1.1 version gate: a revoked version installs nothing
    Class c = objc_getClass("TTKProfileBackGroundComponent") ?: objc_getClass("_TtC25TikTokProfilePlatformImpl29TTKProfileBackGroundComponent");
    Class v = objc_getClass("_TtC25TikTokProfilePlatformImpl24TTKProfileBackgroundView");
    if (c && v) %init(Banner, TTKProfileBackGroundComponent = c, TTKProfileBackgroundView = v);
}
