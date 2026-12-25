// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// 25.12 (Saved 338283: «когда врубаешь музыку через плеер, она накладывается на музыку с видео, а должна приглушиться»;
// 338460: «то, по каким правилам работает плеер, полностью возьми с эталона»). The reference asks Android for the audio focus
// when its music begins, and TikTok pauses the video; a video that begins pauses the music, which goes on once that video is
// left, not when it is merely paused. iOS has no focus inside one app, so both halves are done here:
//   • music begins → TikTok's video is paused the way a tap on it does (its own pause sign shows, a tap plays it on), its
//     other players through TikTok's own AWEAudioFocusManager;
//   • TikTok begins (a video, a live, a sound on a page) → the music hears of it.
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDSoundTurn.h"
#import "CLDLogger.h"

NSArray *CLDPlayingEngines(void);   // CLDAmbient.x: every TTVideoEngine that has played

static __weak id<CLDSoundTurnDelegate> gMusic;
static NSHashTable *gBegan;          // players that began with sound while the music was on or held (weak)
static BOOL gTaking;                 // the pauses made here are not news

static BOOL Asks(id o, NSString *name) { return [o respondsToSelector:NSSelectorFromString(name)]; }
static BOOL Yes(id o, NSString *name) { return ((BOOL (*)(id, SEL))objc_msgSend)(o, NSSelectorFromString(name)); }

static BOOL Plays(id p) {
    @try {
        if (Asks(p, @"audioIsPlaying")) return Yes(p, @"audioIsPlaying");
        if ([p isKindOfClass:objc_getClass("TTVideoEngine")]) return ((NSInteger (*)(id, SEL))objc_msgSend)(p, @selector(playbackState)) == 1;   // TTVideoEnginePlaybackStatePlaying
        if (Asks(p, @"isPlaying")) return Yes(p, @"isPlaying");
    } @catch (__unused NSException *e) {}
    return NO;
}
// TTVideoEngine's volume is a double, the live player's a float
static BOOL Sounds(id p) {
    @try {
        if ([p isKindOfClass:objc_getClass("TTVideoEngine")]) {
            if (Asks(p, @"muted") && Yes(p, @"muted")) return NO;
            return !Asks(p, @"volume") || ((double (*)(id, SEL))objc_msgSend)(p, @selector(volume)) >= 0.05;
        }
        if ([p isKindOfClass:objc_getClass("TVLManager")] && Asks(p, @"volume")) return ((float (*)(id, SEL))objc_msgSend)(p, @selector(volume)) >= 0.05f;
    } @catch (__unused NSException *e) {}
    return YES;
}
static UIView *Picture(id p) {
    @try {
        if (!Asks(p, @"playerView")) return nil;
        UIView *v = ((id (*)(id, SEL))objc_msgSend)(p, NSSelectorFromString(@"playerView"));
        return [v isKindOfClass:UIView.class] ? v : nil;
    } @catch (__unused NSException *e) { return nil; }
}
// a third of it at least lies on the screen, and nothing above it is hidden
static BOOL Seen(UIView *v) {
    UIWindow *w = v.window;
    if (!w || v.bounds.size.width < 1 || v.bounds.size.height < 1) return NO;
    int n = 0;
    for (UIView *u = v; u && n < 60; u = u.superview, n++) if (u.hidden || u.alpha < 0.02) return NO;
    CGRect all = [v convertRect:v.bounds toView:nil], in = CGRectIntersection(all, w.bounds);
    return !CGRectIsNull(in) && in.size.width * in.size.height > all.size.width * all.size.height / 3;
}

BOOL CLDSoundElsewhere(void) {
    for (id p in CLDPlayingEngines()) if (Plays(p) && Sounds(p)) return YES;
    for (id p in gBegan.allObjects) if (Plays(p) && Sounds(p)) return YES;
    return NO;
}
BOOL CLDSoundStillThere(void) {
    if (CLDSoundElsewhere()) return YES;
    for (id p in gBegan.allObjects) if (Seen(Picture(p))) return YES;
    return NO;
}

// The feed's page that shows the video: it pauses with TikTok's own sign over the picture.
static BOOL PauseAsTap(id engine) {
    SEL service = NSSelectorFromString(@"playControlService"), index = NSSelectorFromString(@"currentIndex"), pause = NSSelectorFromString(@"pauseWithPauseIconForIndex:");
    for (UIResponder *r = Picture(engine); r; r = r.nextResponder) {
        if (![r respondsToSelector:service] || ![r respondsToSelector:index]) continue;
        id s = ((id (*)(id, SEL))objc_msgSend)(r, service);
        if (![s respondsToSelector:pause]) return NO;
        ((void (*)(id, SEL, NSInteger))objc_msgSend)(s, pause, ((NSInteger (*)(id, SEL))objc_msgSend)(r, index));
        return YES;
    }
    return NO;
}
void CLDSoundTake(void) {
    if (!NSThread.isMainThread) { dispatch_async(dispatch_get_main_queue(), ^{ CLDSoundTake(); }); return; }
    NSMutableArray *loud = [NSMutableArray array];
    for (id p in CLDPlayingEngines()) if (Plays(p) && Sounds(p)) [loud addObject:p];
    for (id p in gBegan.allObjects) if (![loud containsObject:p] && Plays(p) && Sounds(p)) [loud addObject:p];
    gTaking = YES;
    int asTap = 0;
    for (id p in loud) {
        @try {
            if (PauseAsTap(p)) asTap++;
            if (Plays(p) && Asks(p, @"audioPause")) ((void (*)(id, SEL))objc_msgSend)(p, NSSelectorFromString(@"audioPause"));
            else if (Plays(p) && Asks(p, @"pause")) ((void (*)(id, SEL))objc_msgSend)(p, @selector(pause));
        } @catch (__unused NSException *e) {}
    }
    Class focus = objc_getClass("AWEAudioFocusManager");
    SEL all = NSSelectorFromString(@"pauseAll");
    if ([focus respondsToSelector:all]) @try { ((void (*)(id, SEL))objc_msgSend)(focus, all); } @catch (__unused NSException *e) {}
    gTaking = NO;
    [gBegan removeAllObjects];
    if (loud.count) CLDLog(@"music: begins, %lu of TikTok's players paused (%d as by a tap)", (unsigned long)loud.count, asTap);
}

static void Began(id player) {
    if (gTaking || !gMusic) return;
    __weak id w = player;
    dispatch_async(dispatch_get_main_queue(), ^{
        id p = w;
        if (!p || !Sounds(p)) return;
        if (!gBegan) gBegan = [NSHashTable weakObjectsHashTable];
        [gBegan addObject:p];
        [gMusic soundBeganElsewhere];
    });
}
void CLDSoundWatch(id<CLDSoundTurnDelegate> music) {
    gMusic = music;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        for (NSString *name in @[@"TTVideoEngine", @"TVLManager"]) {   // videos; lives
            Class c = NSClassFromString(name);
            SEL sel = @selector(play);
            Method m = c ? class_getInstanceMethod(c, sel) : NULL;
            if (!m) continue;
            void (*orig)(id, SEL) = (void (*)(id, SEL))method_getImplementation(m);
            method_setImplementation(m, imp_implementationWithBlock(^(id me) { orig(me, sel); Began(me); }));
        }
        Class focus = object_getClass(objc_getClass("AWEAudioFocusManager"));   // a sound's page, a voice message
        SEL start = NSSelectorFromString(@"startPlay:");
        Method m = focus ? class_getInstanceMethod(focus, start) : NULL;
        if (!m) return;
        void (*orig)(id, SEL, id) = (void (*)(id, SEL, id))method_getImplementation(m);
        method_setImplementation(m, imp_implementationWithBlock(^(id me, id player) { orig(me, start, player); if (player) Began(player); }));
    });
}
