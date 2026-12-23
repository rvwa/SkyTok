// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// CLDLeash: what the mod puts beside a view of TikTok's (a frame round an avatar, badges after a name) often lives in a
// bigger parent. When TikTok throws the view away, that parent keeps our piece on the screen with nothing to follow. A
// leash takes it off together with its owner.
#import <UIKit/UIKit.h>

// thing: a UIView or a CALayer; held weakly. One leash per owner and thing.
void CLDLeash(id owner, id thing);
