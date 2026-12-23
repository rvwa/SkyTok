// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// 22.12 (owner: «найди причину зависаний в ЛС, самая главная задача»): a chat with a wallpaper froze for good while typing.
//
// The owner's crash 324952 (TikTok 48.0, 0x8BADF00D, the main thread 10 s at full load as the keyboard came up), named with
// the 48.0 binary: the input bar's layout → its KVO on bounds → -chatInputViewController:frameDidChange: →
// -p_updateMessageListLayoutWithReason: → -p_updateWallpaperScrimLayout → -wallpaperBottomScrimAnchorOffset, which calls
// -layoutIfNeeded on the input's view — from inside that view's own layout. The layout starts over and never settles.
//
// TikTok 48.2 has a repair of its own: with the experiment im_wallpaper_scrim_layout_crash_fix the scrim takes the bar's
// remembered bottom (-inputBarContentBottomInSuperview) and lays nothing out. It is an experiment, so not everyone has it.
// Here it is on for everyone; what TikTok had answered goes to the log once.
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import "CLDLogger.h"

BOOL CLDModDisabled(void);

%group ScrimFix
%hook TTKABTest
+ (BOOL)imWallpaperScrimLayoutCrashFix {
    BOOL theirs = %orig;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ CLDLog(@"chat scrim: TikTok's layout repair was %@", theirs ? @"on" : @"off → on"); });
    return YES;
}
%end
%end

%ctor {
    if (CLDModDisabled()) return;
    Class c = objc_getClass("TTKABTest");
    if (c && class_getClassMethod(c, sel_registerName("imWallpaperScrimLayoutCrashFix"))) %init(ScrimFix);
}
