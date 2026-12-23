// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// 2.1.134 (owner 11.12, Saved 320559: «проигрывание в фоне должно только для музыки быть»): on leaving the app, TikTok's
// videos that are still playing (TikTok's own background play, or the playback session the mod's music keeps) are paused;
// the mod's music goes on. Back in the app, the videos paused here play again.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDLogger.h"

BOOL CLDModDisabled(void);

static NSHashTable *CLDVideoEngines(void) {
    static NSHashTable *t;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ t = [NSHashTable weakObjectsHashTable]; });
    return t;
}
// TTVideoEngine's playback state: 0 stopped, 1 playing, 2 paused, 3 error
static NSInteger CLDEngineState(id e) {
    @try {
        if ([e respondsToSelector:@selector(playbackState)]) return ((NSInteger (*)(id, SEL))objc_msgSend)(e, @selector(playbackState));
    } @catch (__unused NSException *x) {}
    return -1;
}

%group BackgroundVideo
%hook TTVideoEngine
- (void)play {
    %orig;
    NSHashTable *t = CLDVideoEngines();
    @synchronized (t) { [t addObject:self]; }
}
%end
%end

%ctor {
    if (CLDModDisabled() || !objc_getClass("TTVideoEngine")) return;
    %init(BackgroundVideo);
    static NSHashTable *pausedHere;
    pausedHere = [NSHashTable weakObjectsHashTable];
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) {
        NSHashTable *t = CLDVideoEngines();
        NSArray *all;
        @synchronized (t) { all = t.allObjects; }
        for (id e in all) {
            if (CLDEngineState(e) != 1 || ![e respondsToSelector:@selector(pause)]) continue;
            @try { ((void (*)(id, SEL))objc_msgSend)(e, @selector(pause)); [pausedHere addObject:e]; } @catch (__unused NSException *x) {}
        }
        if (pausedHere.count) CLDLog(@"background: %lu video(s) paused, only the music plays", (unsigned long)pausedHere.count);
    }];
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationWillEnterForegroundNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) {
        for (id e in pausedHere.allObjects) {
            if (CLDEngineState(e) != 2) continue;
            @try { ((void (*)(id, SEL))objc_msgSend)(e, @selector(play)); } @catch (__unused NSException *x) {}
        }
        [pausedHere removeAllObjects];
    }];
}
