// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// The tab bar and LIVE rooms (24.12, Saved 337767: «на эфирах таббара не должно быть видно»).
// Tells the bar (CLDM3Hook.x, CLDRoomNote) which rooms are on screen. A room is IESLiveRoomSlideViewController, the pager of
// rooms a viewer is in; the cards of the feed that play a broadcast are other classes and are not told.
//
// VERIFY ON DEVICE: a room from the feed, from an avatar and from «Подписки»; back out of it by a swipe, half way too.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

void CLDRoomNote(UIViewController *room, BOOL up);   // CLDM3Hook.x
void CLDRoomAgain(void);

%group BarLive
%hook IESLiveRoomSlideViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    CLDRoomNote((UIViewController *)self, YES);
    // TikTok may put its bar back at the end of the transition that brought the room in
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ CLDRoomAgain(); });
}
- (void)viewWillDisappear:(BOOL)animated {   // before the pop takes its picture of the bar
    CLDRoomNote((UIViewController *)self, NO);
    %orig;
}
%end
%end

void CLDBarLiveInit(void) {
    if (!objc_getClass("IESLiveRoomSlideViewController")) return;
    %init(BarLive);
}
