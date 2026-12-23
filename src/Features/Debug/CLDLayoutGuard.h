// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import <Foundation/Foundation.h>

// The way out of a layout that never ends, and the witness of who keeps it going (CLDLayoutGuard.m).
void CLDLayoutGuardPrepare(void);                                  // main thread, once
void CLDLayoutGuardArm(void);                                      // the watchdog's thread, while the main thread is silent
void CLDLayoutGuardSettle(void);                                   // main thread, once it answers again
NSString *CLDLayoutGuardText(NSString *(*name)(uintptr_t pc));     // any thread; nil when nothing was seen
extern void (*CLDLayoutGuardOnCut)(int passes, double seconds);    // main thread, the run-loop turn after a cut
