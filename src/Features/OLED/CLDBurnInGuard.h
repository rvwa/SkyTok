// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// CLDBurnInGuard — OLED anti burn-in (feature.oledShift): the static elements over the video (feed buttons and caption,
// tab bar) drift a couple of points every 20 s. Brightness and windows are never touched.
#import <Foundation/Foundation.h>

@interface CLDBurnInGuard : NSObject
+ (instancetype)shared;
- (void)refresh;   // start or stop based on current settings
- (void)holdForSheet;   // kept for callers; nothing to hold since 2.1.48 (windows are not moved)
@end
