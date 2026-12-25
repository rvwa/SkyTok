// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// «Скрывать «мысли»» (avatar.hideThoughts): the clouds with a few words over the avatars.
//
// 24.12 (Saved 337738: «функция скрытия мыслей не ворк»). The clouds were hidden one by one when TikTok showed them, so the
// switch did nothing to those already on the screen; the profile went on keeping room for its cloud; and the words are a view
// of their own (TTKThoughtContentView), which nobody hid. Now the profile is told it has no cloud (TikTok's own questions
// below, it lays itself out without one), everywhere else the cloud and its words are hidden together, and the switch goes
// over everything on the screen at once, both ways.
// The screens where a thought is written or read keep theirs: without the cloud there is nothing to write in.
//
// VERIFY ON DEVICE: own profile with and without a thought, somebody else's, the avatars over «Входящие», a chat's header; the
// switch turned on and off with the profile open under the menu.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDSettings.h"
#import "CLDSafeKV.h"
#import "CLDLogger.h"

static BOOL gHide;
static NSHashTable<UIView *> *gClouds;             // clouds and their words, met on the screen
static NSHashTable *gProfiles;                     // the profile headers that draw one
static const void *kWasKey = &kWasKey;             // what TikTok last asked of a view kept hidden
static const void *kMineKey = &kMineKey;           // hidden by the mod
static BOOL gPutting;

static BOOL CLDInThoughtScreen(UIView *v) {
    for (UIResponder *r = v; r; r = r.nextResponder) {
        if (![r isKindOfClass:UIViewController.class]) continue;
        NSString *n = NSStringFromClass(r.class);
        if ([n containsString:@"Thought"] || [n containsString:@"StoryNote"] || [n containsString:@"NoteSheet"]) return YES;
    }
    return NO;
}
static void CLDCloudPut(UIView *v) {
    if (!v) return;
    BOOL mine = [objc_getAssociatedObject(v, kMineKey) boolValue], want = gHide && v.window && !CLDInThoughtScreen(v);
    if (want == mine) {
        if (want && !v.hidden) { gPutting = YES; v.hidden = YES; gPutting = NO; }
        return;
    }
    if (want) objc_setAssociatedObject(v, kWasKey, @(v.hidden), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(v, kMineKey, want ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    BOOL to = want ? YES : [objc_getAssociatedObject(v, kWasKey) boolValue];
    if (!want) objc_setAssociatedObject(v, kWasKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    gPutting = YES;
    v.hidden = to;
    gPutting = NO;
}
static void CLDCloudMet(UIView *v) {
    if (!gClouds) gClouds = [NSHashTable weakObjectsHashTable];
    if (v.window) [gClouds addObject:v];
    if (gHide || objc_getAssociatedObject(v, kMineKey)) CLDCloudPut(v);
}
// what TikTok asks of a cloud while it is hidden is remembered for the moment the switch goes off
static BOOL CLDCloudAsked(UIView *v, BOOL hidden) {
    if (gPutting || !objc_getAssociatedObject(v, kMineKey)) return hidden;
    objc_setAssociatedObject(v, kWasKey, @(hidden), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return YES;
}

%group Thoughts
%hook TTKThoughtBubbleBackgroundView
- (void)didMoveToWindow { %orig; CLDCloudMet((UIView *)self); }
- (void)layoutSubviews { %orig; if (gHide) CLDCloudPut((UIView *)self); }
- (void)setHidden:(BOOL)hidden { %orig(CLDCloudAsked((UIView *)self, hidden)); }
%end
%hook TTKThoughtContentView
- (void)didMoveToWindow { %orig; CLDCloudMet((UIView *)self); }
- (void)layoutSubviews { %orig; if (gHide) CLDCloudPut((UIView *)self); }
- (void)setHidden:(BOOL)hidden { %orig(CLDCloudAsked((UIView *)self, hidden)); }
%end
%hook TTKStoryNoteBubbleView
- (void)didMoveToWindow { %orig; CLDCloudMet((UIView *)self); }
- (void)layoutSubviews { %orig; if (gHide) CLDCloudPut((UIView *)self); }
- (void)setHidden:(BOOL)hidden { %orig(CLDCloudAsked((UIView *)self, hidden)); }
%end
%end

%group ThoughtsProfile
%hook TTKProfileAvatarNormalComponent
- (BOOL)isDisplayThoughtBubble { return gHide ? NO : %orig; }
- (BOOL)isDisplayStoryNoteBubble { return gHide ? NO : %orig; }
- (BOOL)hasBubble { return gHide ? NO : %orig; }
- (void)p_setupThoughtBubbleViewIfNeeded {
    %orig;
    if (!gProfiles) gProfiles = [NSHashTable weakObjectsHashTable];
    [gProfiles addObject:self];
}
%end
%end

static void CLDThoughtsRead(BOOL first) {
    BOOL hide = [CLDSettings.shared boolForKey:@"avatar.hideThoughts"];
    if (hide == gHide) return;
    gHide = hide;
    if (first) return;
    NSUInteger n = 0;
    for (UIView *v in gClouds.allObjects) { CLDCloudPut(v); n++; }
    // the profile under the menu asks its questions again
    SEL again = NSSelectorFromString(@"p_setupThoughtBubbleViewIfNeeded");
    for (id c in gProfiles.allObjects) {
        UIView *v = CLDSafeKV(c, @"view");
        if ([v isKindOfClass:UIView.class] && v.window && [c respondsToSelector:again])
            @try { ((void (*)(id, SEL))objc_msgSend)(c, again); } @catch (__unused NSException *e) {}
    }
    CLDLog(@"thoughts: %@, %lu clouds met, %lu profiles", hide ? @"hidden" : @"shown", (unsigned long)n, (unsigned long)gProfiles.count);
}

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    CLDThoughtsRead(YES);
    if (objc_getClass("TTKThoughtBubbleBackgroundView") && objc_getClass("TTKThoughtContentView") && objc_getClass("TTKStoryNoteBubbleView")) %init(Thoughts);
    if (objc_getClass("TTKProfileAvatarNormalComponent")) %init(ThoughtsProfile);
    [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) { CLDThoughtsRead(NO); }];
}
