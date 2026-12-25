// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// Who is heard: the mod's music or one of TikTok's players, never both (CLDSoundTurn.m).
#pragma once
#import <UIKit/UIKit.h>

// A TikTok player began to play with its sound on (main thread).
@protocol CLDSoundTurnDelegate <NSObject>
- (void)soundBeganElsewhere;
@end

void CLDSoundWatch(id<CLDSoundTurnDelegate> music);
// The music begins: whatever of TikTok's is heard is paused.
void CLDSoundTake(void);
// One of TikTok's players is heard now.
BOOL CLDSoundElsewhere(void);
// The video that made the music step aside is still in front of the user (playing or paused by hand).
BOOL CLDSoundStillThere(void);
