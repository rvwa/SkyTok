// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// 2.1.130 (owner, Saved 320337: «убрать тик токовскую фигню при паузе "найти по изображению, поиск изображения" … просто
// оно не отображается»): TikTok's visual search over a paused video (TTKVisualSearchFullSizeElement: its tags and the
// «search the image» entry; the tips over photos) is not shown. Nothing else of TikTok's search is touched.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDLogger.h"

BOOL CLDModDisabled(void);

static void CLDVSOnce(void) {
    static BOOL told;
    if (!told) { told = YES; CLDLog(@"visual search: the pause entry kept hidden"); }
}

%hook TTKVisualSearchFullSizeElement
- (BOOL)needShow { CLDVSOnce(); return NO; }
- (void)checkIfNeedShow {}
- (void)checkIfNeedShow:(__unused BOOL)a {}
- (void)showTags:(__unused BOOL)a { CLDVSOnce(); }
- (void)fetchTags {}
- (void)preFetchTagsIfNeeded {}
%end

%hook TTKVisualSearchTipsContainerView
- (void)didMoveToWindow { %orig; ((UIView *)self).hidden = YES; }
- (void)setHidden:(BOOL)h { %orig(YES); }
%end

%hook TTKVisualSearchPhotoSearchTipsView
- (void)didMoveToWindow { %orig; ((UIView *)self).hidden = YES; }
- (void)setHidden:(BOOL)h { %orig(YES); }
%end

%ctor {
    if (CLDModDisabled()) return;
    if (objc_getClass("TTKVisualSearchFullSizeElement") || objc_getClass("TTKVisualSearchTipsContainerView")) %init;
}
