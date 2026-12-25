// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// 2.1.7: the sound of the video for «Пропуск спонсоров» and «Вибрация в такт», read from TikTok's player itself
// (CLDSponsorAudio.m, «TikTok's player audio processor»). When TikTok gives an engine its own audio processor (its
// loudness meter), the mod's goes in front of it; an engine TikTok gives none gets the mod's alone before it plays,
// while one of those two features is on. The sound is only read.
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDLogger.h"

void *CLDSponsorEngineWrap(void *inner);
BOOL CLDSponsorAudioWanted(void);
BOOL CLDSponsorEngineIsOurs(void *wrapper);
static const void *kTapKey = &kTapKey;

// The engines that have a player: TikTok keeps a few and plays one video after another in them.
static NSHashTable *gEngines;   // weak; under @synchronized(gEngines)
static void CLDKnowEngine(id engine) { @synchronized (gEngines) { [gEngines addObject:engine]; } }

// Whose processor the engine has: TikTok's (@YES), the mod's alone (@NO).
static void CLDTapEngine(id engine) {
    objc_setAssociatedObject(engine, kTapKey, @NO, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    void *mine = CLDSponsorEngineWrap(NULL);
    if (mine) ((void (*)(id, SEL, void *))objc_msgSend)(engine, NSSelectorFromString(@"setAudioProcessor:"), mine);
}

%hook TTVideoEngine
- (void)setAudioProcessor:(void *)wrapper {
    // 25.12 (owner: «для функции с вибрацией перезагрузка нужна»): TikTok's processor went through untouched while no listener ran
    // (2.1.9), and its engines live as long as the app: a function turned on later never heard them. The mod's stands in
    // front of it from the start; with no listener it only passes the sound on.
    if (CLDSponsorEngineIsOurs(wrapper)) { %orig; return; }
    BOOL alone = !wrapper && CLDSponsorAudioWanted();   // TikTok takes its own away while the mod listens
    objc_setAssociatedObject(self, kTapKey, wrapper ? @YES : alone ? @NO : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (!wrapper && !alone) { %orig; return; }
    static int n;
    if (n++ < 3) CLDLog(@"sponsor sound: player audio processor in front of TikTok's");
    %orig(CLDSponsorEngineWrap(wrapper));
}
- (void)play {
    CLDKnowEngine(self);
    if (CLDSponsorAudioWanted() && !objc_getAssociatedObject(self, kTapKey)) CLDTapEngine(self);
    %orig;
}
// 25.12 (owner, Saved 338318: «вибрация под звук не работает»): the engine hands the processor straight to its player and
// keeps no copy. A player made later (inside -play, or anew for the next video) had none, and its sound was never heard.
- (void)playerDidCreateKernelPlayer {
    %orig;
    CLDKnowEngine(self);
    NSNumber *whose = objc_getAssociatedObject(self, kTapKey);
    if (CLDSponsorAudioWanted() && !whose.boolValue) CLDTapEngine(self);
}
%end

// A listener has just been turned on: the players that are there already get the mod's processor now.
void CLDSponsorEnginesTap(void) {
    NSArray *all;
    @synchronized (gEngines) { all = gEngines.allObjects; }
    NSUInteger given = 0, had = 0;
    for (id e in all) {
        if (objc_getAssociatedObject(e, kTapKey)) { had++; continue; }
        @try { CLDTapEngine(e); given++; } @catch (__unused NSException *x) {}
    }
    CLDLog(@"sponsor sound: a listener turned on, %lu players had the processor, %lu got it now", (unsigned long)had, (unsigned long)given);
}

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    Class e = objc_getClass("TTVideoEngine");
    Method m = e ? class_getInstanceMethod(e, NSSelectorFromString(@"setAudioProcessor:")) : NULL;
    if (!m || !class_getInstanceMethod(e, NSSelectorFromString(@"play"))) return;
    // Only the build whose processor is known: one pointer argument (^{EngineAudioWrapper=^?^?^?^?^v}).
    const char *types = method_getTypeEncoding(m);
    if (!types || !strstr(types, "EngineAudioWrapper=^?^?^?^?^v")) { CLDLog(@"sponsor sound: unknown player processor %s, not used", types ?: "?"); return; }
    gEngines = [NSHashTable weakObjectsHashTable];
    %init;
}
