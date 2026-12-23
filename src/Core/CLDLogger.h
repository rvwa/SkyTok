// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// CLDLogger — single logging entry point for the whole mod.
// Lines also go to an in-memory ring (last 500) so the user can copy them
// from the mod menu during development (Дополнительно → Логи).
#import <Foundation/Foundation.h>

#define CLDLog(fmt, ...)  [CLDLogger log:(fmt), ##__VA_ARGS__]

@interface CLDLogger : NSObject
+ (void)log:(NSString *)format, ... NS_FORMAT_FUNCTION(1,2);
+ (NSString *)dump;   // ring contents, oldest first, one line per entry
+ (NSString *)tail:(NSUInteger)lines;   // this launch's last lines only: cheap, for whoever writes them often
+ (void)clear;
@end
