// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// The head of TikTok's sound page by the owner's drawing (24.12): the cover as a banner, how many posts, the name and the author
// on it with the play button at the right, and a card with the wave and «Сохранить» / «В любимое». TikTok's own head keeps
// working under it: every button here presses TikTok's.
#pragma once
#import <UIKit/UIKit.h>
#import "CLDPlayerKit.h"

@interface CLDSoundHero : UIView
+ (CGFloat)height;                                   // on this phone
@property (nonatomic, weak) UIView *page;            // TikTok's head
@property (nonatomic, strong) id model;              // TikTok's sound
@property (nonatomic, readonly) CLDCoverBanner *banner;   // lies behind the page's list, not in here
@property (nonatomic, readonly) CLDPlayerLook *look;
@property (nonatomic, readonly) CGFloat foot;        // where the banner ends, from the top of this view
@property (nonatomic, readonly) BOOL ours;           // the mod's player has this sound and plays or loads it
- (void)refresh;
- (void)handOver;                                    // it pauses: TikTok's own player was started by hand
@end
