// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// CLDRuntimeScanner — read-only runtime inspection of TikTok's IM, chat, sticker,
// account, and streak classes (properties, methods, protocols, type encodings).
// Output: NSLog lines prefixed [TT_SCANNER] and a detailed report file in tmp/.
#import <Foundation/Foundation.h>

#ifdef __cplusplus
extern "C" {
#endif

// Runs on a background utility queue; `done` receives the report file URL (or nil) on main queue.
void CLDRuntimeScan(void (^done)(NSURL *file));

// Synchronous quick check returning a dictionary of verified runtime capabilities for UI diagnostics.
NSDictionary<NSString *, NSNumber *> *CLDRuntimeVerifyCapabilities(void);

#ifdef __cplusplus
}
#endif
