// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDLogger.h"
#import <os/log.h>

static const NSUInteger kRingCap = 500;

@implementation CLDLogger

+ (os_log_t)log_ {
    static os_log_t l;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ l = os_log_create("com.claudetok.ios", "mod"); });
    return l;
}

+ (NSMutableArray<NSString *> *)ring_ {
    static NSMutableArray *r;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ r = [NSMutableArray arrayWithCapacity:kRingCap]; });
    return r;
}

+ (NSDateFormatter *)stamp_ {
    static NSDateFormatter *f;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ f = [NSDateFormatter new]; f.dateFormat = @"HH:mm:ss.SSS"; });
    return f;
}

+ (void)log:(NSString *)format, ... {
    va_list args;
    va_start(args, format);
    NSString *msg = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    os_log(self.log_, "[skytok] %{public}@", msg);

    NSMutableArray *ring = self.ring_;
    @synchronized (ring) {
        // NSDateFormatter is thread-safe on iOS 7+; the lock only guards the array.
        [ring addObject:[NSString stringWithFormat:@"%@ %@", [self.stamp_ stringFromDate:NSDate.date], msg]];
        if (ring.count > kRingCap) [ring removeObjectsInRange:NSMakeRange(0, ring.count - kRingCap)];
    }
}

+ (NSString *)dump {
    NSMutableArray *ring = self.ring_;
    @synchronized (ring) { return [ring componentsJoinedByString:@"\n"]; }
}

+ (void)clear {
    NSMutableArray *ring = self.ring_;
    @synchronized (ring) { [ring removeAllObjects]; }
}

@end
