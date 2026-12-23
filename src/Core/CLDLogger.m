// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDLogger.h"
#import <os/log.h>
#include <unistd.h>

static const NSUInteger kRingCap = 500, kRingCapDev = 3000;

// 22.12 (owner: «посмотри какие в маргите инструменты отладки есть»; the reference's Diary): what the mod saw is kept in a
// file too, so it survives the app being killed — reaching the mod's report can mean leaving TikTok first, and a log that
// lives only in memory is empty by then. Each launch moves the last one's file aside (skytok-diary-prev.txt); the report
// shows both. With the developer mode (five taps on the heading) the log keeps six times more lines, as there.
static NSString *CLDDiaryPath(BOOL previous) {
    NSString *dir = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject ?: NSTemporaryDirectory();
    return [dir stringByAppendingPathComponent:previous ? @"skytok-diary-prev.txt" : @"skytok-diary.txt"];
}
static dispatch_queue_t CLDDiaryQueue(void) {
    static dispatch_queue_t q;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ q = dispatch_queue_create("skytok.diary", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_UTILITY, 0)); });
    return q;
}
static NSFileHandle *gDiary;
static unsigned long long gDiarySize;
static void CLDDiaryWrite(NSString *line) {
    dispatch_async(CLDDiaryQueue(), ^{
        @try {
            NSFileManager *fm = NSFileManager.defaultManager;
            if (!gDiary) {
                [fm removeItemAtPath:CLDDiaryPath(YES) error:nil];
                [fm moveItemAtPath:CLDDiaryPath(NO) toPath:CLDDiaryPath(YES) error:nil];
                [fm createFileAtPath:CLDDiaryPath(NO) contents:nil attributes:@{ NSFileProtectionKey: NSFileProtectionCompleteUntilFirstUserAuthentication }];
                gDiary = [NSFileHandle fileHandleForWritingAtPath:CLDDiaryPath(NO)];
                gDiarySize = 0;
                if (!gDiary) return;
            }
            NSData *d = [[line stringByAppendingString:@"\n"] dataUsingEncoding:NSUTF8StringEncoding];
            if (gDiarySize > 2 * 1024 * 1024) {   // a long session: the file starts again rather than growing for ever
                [gDiary truncateFileAtOffset:0];
                gDiarySize = 0;
            }
            [gDiary writeData:d];
            gDiarySize += d.length;
        } @catch (__unused NSException *e) { gDiary = nil; }
    });
}
static BOOL CLDDevModeNow(void) {   // read again now and then: the log is written very often
    static int n;
    static BOOL on;
    if (n++ % 200 == 0) on = [[[NSUserDefaults alloc] initWithSuiteName:@"com.claudetok.ios.settings"] boolForKey:@"developer.mode"];
    return on;
}

// 2.1.30: the last lines also go to a plain byte ring, so the crash catcher (CLDCrashCatch.m) can write them out from a
// signal handler, where no Objective-C may run.
static char gTail[12288];
static size_t gTailPos;
static int gTailFull;
static void CLDTailPut(const char *s, size_t n) {
    const size_t cap = sizeof gTail;
    if (n >= cap) { s += n - (cap - 1); n = cap - 1; }
    size_t first = n < cap - gTailPos ? n : cap - gTailPos;
    memcpy(gTail + gTailPos, s, first);
    memcpy(gTail, s + first, n - first);
    if (gTailPos + n >= cap) gTailFull = 1;
    gTailPos = (gTailPos + n) % cap;
}
void CLDLogTailWrite(int fd) {
    if (gTailFull) write(fd, gTail + gTailPos, sizeof gTail - gTailPos);
    write(fd, gTail, gTailPos);
}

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
        NSString *line = [NSString stringWithFormat:@"%@ %@", [self.stamp_ stringFromDate:NSDate.date], msg];
        [ring addObject:line];
        const char *c = line.UTF8String;
        if (c) { CLDTailPut(c, strlen(c)); CLDTailPut("\n", 1); }
        NSUInteger cap = CLDDevModeNow() ? kRingCapDev : kRingCap;
        if (ring.count > cap) [ring removeObjectsInRange:NSMakeRange(0, ring.count - cap)];
        CLDDiaryWrite(line);
    }
    // 2.1.52 (owner: «лог отправляется на сервер, если функция не сработала или сработала неправильно»)
    extern void CLDAutoReportLogLine(NSString *msg);
    CLDAutoReportLogLine(msg);
}

+ (NSString *)dump {
    NSMutableArray *ring = self.ring_;
    NSString *now;
    @synchronized (ring) { now = [ring componentsJoinedByString:@"\n"]; }
    // the last launch's lines (its end matters most: what happened before it was closed or fell)
    NSString *prev = [NSString stringWithContentsOfFile:CLDDiaryPath(YES) encoding:NSUTF8StringEncoding error:nil];
    if (!prev.length) return now;
    NSArray *lines = [prev componentsSeparatedByString:@"\n"];
    NSUInteger keep = CLDDevModeNow() ? 1500 : 300;
    if (lines.count > keep) lines = [lines subarrayWithRange:NSMakeRange(lines.count - keep, keep)];
    return [NSString stringWithFormat:@"==== previous launch ====\n%@\n==== this launch ====\n%@", [lines componentsJoinedByString:@"\n"], now];
}

+ (NSString *)tail:(NSUInteger)lines {
    NSMutableArray *ring = self.ring_;
    NSArray *last;
    @synchronized (ring) {
        NSUInteger n = MIN(lines, ring.count);
        last = [ring subarrayWithRange:NSMakeRange(ring.count - n, n)];
    }
    return [last componentsJoinedByString:@"\n"];
}

+ (void)clear {
    NSMutableArray *ring = self.ring_;
    @synchronized (ring) { [ring removeAllObjects]; }
    dispatch_async(CLDDiaryQueue(), ^{
        [gDiary truncateFileAtOffset:0];
        gDiarySize = 0;
        [NSFileManager.defaultManager removeItemAtPath:CLDDiaryPath(YES) error:nil];
    });
}

@end
