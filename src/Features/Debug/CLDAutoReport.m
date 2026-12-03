// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// «Отчёты о сбоях» (privacy.autoReports, on by default; 2.1.48, owner: «если есть сильные просадки, лаги, краши, мемори
// лики, лог автоматически присылается на сервер без нагрузки, потом ты их читаешь и чинишь; отправка тихая и почти не
// снижает ресурсы; можно вырубить в приватности; когда пофиксим все краши, удалим функцию полностью»).
//   • crash: a crash file CLDCrashCatch wrote in an earlier run is sent once on the next launch;
//   • hang: a watchdog thread asks the main thread to answer twice a second; no answer for 1.5 s is a hang;
//   • lag: eight answers late by more than 0.25 s within 30 s;
//   • memory: the system's memory warning, with the app's footprint.
// A report is the kind, versions, device, the screen on top, the footprint and the last 150 log lines, as JSON, sent in
// the background at utility priority. At most 6 a day leave the phone; nothing is retried. Server: POST /logs (side
// notes, api-contract-2026-12-02). REMOVE this file once the crashes are gone (owner).
#import <UIKit/UIKit.h>
#import <mach/mach.h>
#import <sys/utsname.h>
#import "CLDSettings.h"
#import "CLDLogger.h"
#import "CLDVersion.h"
#import "CLDRegistry.h"

NSString *CLDSocialServerBase(void);
BOOL CLDModDisabled(void);

static BOOL CLDAutoReportsOn(void) {
    id v = [CLDSettings.shared objectForKey:@"privacy.autoReports"];
    return !v || [v boolValue];
}
static NSString *CLDInstallID(void) {
    NSString *i = [CLDSettings.shared objectForKey:@"reports.install"];
    if (![i isKindOfClass:NSString.class] || i.length < 8) {
        i = NSUUID.UUID.UUIDString;
        [CLDSettings.shared setQuietObject:i forKey:@"reports.install"];
    }
    return i;
}
static double CLDFootprintMB(void) {
    task_vm_info_data_t info;
    mach_msg_type_number_t n = TASK_VM_INFO_COUNT;
    if (task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&info, &n) != KERN_SUCCESS) return 0;
    return info.phys_footprint / 1048576.0;
}
static NSString *CLDTopScreen(void) {
    UIViewController *top = nil;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if (![s isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)s).windows) if (w.isKeyWindow) top = w.rootViewController;
    }
    while (top.presentedViewController) top = top.presentedViewController;
    for (int i = 0; i < 6; i++) {
        if ([top isKindOfClass:UINavigationController.class]) top = ((UINavigationController *)top).topViewController;
        else if ([top isKindOfClass:UITabBarController.class]) top = ((UITabBarController *)top).selectedViewController;
        else break;
    }
    return top ? NSStringFromClass(top.class) : @"?";
}
static NSString *CLDDeviceModel(void) {
    struct utsname u;
    uname(&u);
    return @(u.machine);
}
// 6 a day at most, counted on the phone
static BOOL CLDTakeSlot(void) {
    NSString *day = [NSDateFormatter localizedStringFromDate:NSDate.date dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterNoStyle];
    NSDictionary *c = [CLDSettings.shared objectForKey:@"reports.count"];
    NSInteger n = [c isKindOfClass:NSDictionary.class] && [c[@"day"] isEqual:day] ? [c[@"n"] integerValue] : 0;
    if (n >= 6) return NO;
    [CLDSettings.shared setQuietObject:@{ @"day": day, @"n": @(n + 1) } forKey:@"reports.count"];
    return YES;
}

static void CLDSendReport(NSString *kind, NSString *text) {
    if (!CLDAutoReportsOn() || !CLDTakeSlot()) return;
    NSString *base = CLDSocialServerBase();
    if (!base) return;
    NSString *log = [CLDLogger dump] ?: @"";
    NSArray *lines = [log componentsSeparatedByString:@"\n"];
    if (lines.count > 150) log = [[lines subarrayWithRange:NSMakeRange(lines.count - 150, 150)] componentsJoinedByString:@"\n"];
    NSMutableDictionary *b = [@{
        @"install": CLDInstallID(), @"ver": CLD_VERSION, @"build": @(CLD_BUILD),
        @"tiktok": [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"?",
        @"ios": UIDevice.currentDevice.systemVersion ?: @"?", @"device": CLDDeviceModel(), @"kind": kind,
        @"at": @((long long)NSDate.date.timeIntervalSince1970), @"mb": @(round(CLDFootprintMB())),
        @"text": [NSString stringWithFormat:@"%@\n\n-- log --\n%@", text ?: @"", log],
    } mutableCopy];
    NSString *uid = [CLDRegistry.shared currentUID];
    if (uid.length) b[@"uid"] = uid;
    NSData *body = [NSJSONSerialization dataWithJSONObject:b options:0 error:nil];
    if (body.length > 64 * 1024) {
        b[@"text"] = [b[@"text"] substringFromIndex:[b[@"text"] length] - 40000];
        body = [NSJSONSerialization dataWithJSONObject:b options:0 error:nil];
    }
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:[base stringByAppendingString:@"/logs"]]];
    req.HTTPMethod = @"POST";
    req.timeoutInterval = 30;
    req.networkServiceType = NSURLNetworkServiceTypeBackground;
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    req.HTTPBody = body;
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(__unused NSData *d, NSURLResponse *r, __unused NSError *e) {
        NSInteger code = [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 0;
        CLDLog(@"reports: %@ sent → %ld", kind, (long)code);
    }] resume];
}

// 2.1.52: a log line that says a function failed goes as a «feature» report: the module (the words before the first
// «:»), at most once in 12 hours each, within the 6 a day. Cheap: a few substring looks per line, the sending on the main
// queue a moment later.
void CLDAutoReportLogLine(NSString *msg) {
    if (msg.length < 8 || msg.length > 600) return;
    NSString *l = msg.lowercaseString;
    if ([l hasPrefix:@"reports:"] || [l hasPrefix:@"ambient:"]) return;
    BOOL bad = NO;
    for (NSString *w in @[@"failed", @"error", @"не удалось", @"refused", @"not there", @"unexpected", @"exception"])
        if ([l containsString:w]) { bad = YES; break; }
    if (!bad) return;
    NSRange colon = [msg rangeOfString:@":"];
    NSString *module = colon.location != NSNotFound && colon.location < 40 ? [msg substringToIndex:colon.location] : @"?";
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!CLDAutoReportsOn()) return;
        static NSMutableDictionary<NSString *, NSNumber *> *last;
        if (!last) last = [NSMutableDictionary dictionary];
        double now = NSDate.date.timeIntervalSince1970;
        if (now - last[module].doubleValue < 12 * 3600) return;
        last[module] = @(now);
        CLDSendReport(@"feature", [NSString stringWithFormat:@"%@ did not work: %@ (screen %@)", module, msg, CLDTopScreen()]);
    });
}

// Crash files of earlier runs, each sent once (their names are remembered).
NSString *CLDCrashReportText(NSUInteger maxFiles);
static void CLDSendOldCrashes(void) {
    NSString *caches = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject;
    NSString *dir = [caches stringByAppendingPathComponent:@"skytok-crashes"];
    NSArray *names = [NSFileManager.defaultManager contentsOfDirectoryAtPath:dir error:nil];
    NSArray *sent = [CLDSettings.shared objectForKey:@"reports.sentCrashes"];
    NSMutableArray *done = [sent isKindOfClass:NSArray.class] ? [sent mutableCopy] : [NSMutableArray array];
    for (NSString *n in names) {
        if (![n hasPrefix:@"crash-"] || [done containsObject:n]) continue;
        NSString *t = [NSString stringWithContentsOfFile:[dir stringByAppendingPathComponent:n] encoding:NSUTF8StringEncoding error:nil];
        if (!t.length) continue;
        [done addObject:n];
        CLDSendReport(@"crash", [NSString stringWithFormat:@"%@\n%@", n, t]);
    }
    while (done.count > 30) [done removeObjectAtIndex:0];
    [CLDSettings.shared setQuietObject:done forKey:@"reports.sentCrashes"];
}

// The watchdog: a utility thread pings the main thread every 0.5 s.
static volatile double gPingAt, gPongAt;
static void CLDWatchdog(void) {
    dispatch_queue_t q = dispatch_queue_create("skytok.reports", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_UTILITY, 0));
    dispatch_source_t t = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, q);
    dispatch_source_set_timer(t, dispatch_time(DISPATCH_TIME_NOW, 20 * NSEC_PER_SEC), NSEC_PER_SEC / 2, NSEC_PER_SEC / 10);
    static NSMutableArray<NSNumber *> *late;
    static double hangSince, lastReport;
    late = [NSMutableArray array];
    dispatch_source_set_event_handler(t, ^{
        double now = CACurrentMediaTime();
        if (gPingAt > gPongAt) {   // the last ping has no answer yet
            double wait = now - gPingAt;
            if (wait > 1.5 && !hangSince) {
                hangSince = gPingAt;
                double since = hangSince;
                dispatch_async(dispatch_get_main_queue(), ^{   // reported once the main thread is back
                    double took = CACurrentMediaTime() - since;
                    if (CACurrentMediaTime() - lastReport > 300) {
                        lastReport = CACurrentMediaTime();
                        CLDSendReport(@"hang", [NSString stringWithFormat:@"main thread blocked %.1f s on %@", took, CLDTopScreen()]);
                    }
                });
            }
            return;
        }
        hangSince = 0;
        double sent = now;
        gPingAt = sent;
        dispatch_async(dispatch_get_main_queue(), ^{
            double back = CACurrentMediaTime();
            gPongAt = back;
            if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
            if (back - sent > 0.25) [late addObject:@(back)];
            while (late.count && back - late.firstObject.doubleValue > 30) [late removeObjectAtIndex:0];
            if (late.count >= 8 && back - lastReport > 300) {
                lastReport = back;
                [late removeAllObjects];
                CLDSendReport(@"lag", [NSString stringWithFormat:@"8 late frames of the main thread (>0.25 s) in 30 s on %@", CLDTopScreen()]);
            }
        });
    });
    dispatch_resume(t);
}

__attribute__((constructor)) static void CLDAutoReportInit(void) {
    if (CLDModDisabled()) return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(12 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (!CLDAutoReportsOn()) return;
        CLDSendOldCrashes();
        CLDWatchdog();
        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidReceiveMemoryWarningNotification object:nil
                                                         queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) {
            static double last;
            if (CACurrentMediaTime() - last < 600) return;
            last = CACurrentMediaTime();
            CLDSendReport(@"memory", [NSString stringWithFormat:@"memory warning at %.0f MB on %@", CLDFootprintMB(), CLDTopScreen()]);
        }];
    });
}
