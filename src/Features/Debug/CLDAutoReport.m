#import <os/lock.h>
#import <zlib.h>
// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// «Отчёты о сбоях» (privacy.autoReports, on by default; 2.1.48, owner: «если есть сильные просадки, лаги, краши, мемори
// лики, лог автоматически присылается на сервер без нагрузки, потом ты их читаешь и чинишь; отправка тихая и почти не
// снижает ресурсы; можно вырубить в приватности; когда пофиксим все краши, удалим функцию полностью»).
//   • crash: a crash file CLDCrashCatch wrote is sent on the next launch, tried again until the server has it (the queue below);
//   • hang: a watchdog thread asks the main thread to answer twice a second; no answer for 1.5 s is a hang;
//   • lag: eight answers late by more than 0.25 s within 30 s;
//   • memory: the system's memory warning, with the app's footprint.
// A report is the kind, versions, device, the screen on top, the footprint and the last 150 log lines, as JSON, sent in
// the background at utility priority. At most 12 a day leave the phone, crashes aside; only crashes are retried. Server: POST /logs (side
// notes, api-contract-2026-12-02). REMOVE this file once the crashes are gone (owner).
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <mach/mach.h>
#import <os/proc.h>
#import <sys/utsname.h>
#import <dlfcn.h>
#import <pthread.h>
#import <signal.h>
#import <mach-o/dyld.h>
#import <mach-o/loader.h>
#import <MetricKit/MetricKit.h>
#import "CLDSettings.h"
#import "CLDLayoutGuard.h"
#import "CLDLogger.h"
#import "CLDVersion.h"
#import "CLDRegistry.h"
#import "CLDLoc.h"
#import "CLDRun.h"
#import "CLDCrashPrompt.h"

NSString *CLDSocialServerBase(void);
BOOL CLDModDisabled(void);
BOOL CLDSafeStart(void);   // CLDCrashCatch.m
BOOL CLDSafeOnly(void);    // CLDVersionGate.m

static BOOL CLDAutoReportsOn(void) {
    // 2.1.58 (owner: «сделай нормальный детектор зависаний, который сам на сервер мгновенно всё отправляет»): on until the
    // user says «Не отправлять» (the first-start question, or the switch in «Диагностика»).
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
    if (n >= 12) return NO;   // 2.1.126: was 6
    [CLDSettings.shared setQuietObject:@{ @"day": day, @"n": @(n + 1) } forKey:@"reports.count"];
    return YES;
}

// 2.1.61: what the last report got back from the server, shown under «Отчёты о сбоях» («Диагностика»): the owner can see
// whether reports leave the phone at all.
static void CLDNoteSent(NSString *kind, NSInteger code) {
    NSString *t = [NSDateFormatter localizedStringFromDate:NSDate.date dateStyle:NSDateFormatterNoStyle timeStyle:NSDateFormatterShortStyle];
    [CLDSettings.shared setQuietObject:[NSString stringWithFormat:@"%@ · %@ · %@", t, kind, code == 204 ? @"ok" : code ? @(code).stringValue : @"нет сети"]
                                forKey:@"reports.last"];
}
// The server reads the first 32 000 characters and takes 64 KiB. What happened stands at the beginning of the text and is
// never what gives way: the log after it is cut, from its older end. (Until 2.1.186 the cut took the text's beginning, and
// with it a crash's reason.)
static NSMutableURLRequest *CLDReportRequest(NSString *kind, NSString *text, NSString *log) {
    NSString *base = CLDSocialServerBase();
    if (!base) return nil;
    NSMutableDictionary *b = [@{
        @"install": CLDInstallID(), @"ver": CLDVersionString(), @"build": @(CLD_BUILD),
        @"tiktok": [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"?",
        @"ios": UIDevice.currentDevice.systemVersion ?: @"?", @"device": CLDDeviceModel(), @"kind": kind,
        @"at": @((long long)NSDate.date.timeIntervalSince1970), @"mb": @(round(CLDFootprintMB())),
    } mutableCopy];
    NSString *uid = [CLDRegistry.shared currentUID];
    if (uid.length) b[@"uid"] = uid;
    text = text ?: @"";
    NSUInteger most = log.length ? 22000 : 31000;
    NSData *body = nil;
    for (int tries = 0; tries < 8; tries++) {
        if (text.length > most) text = [text substringToIndex:[text rangeOfComposedCharacterSequenceAtIndex:most].location];
        NSString *tail = @"";
        if (log.length) {
            NSUInteger room = MIN(log.length, MAX((NSUInteger)1000, most * 31 / 22 - MIN(most * 31 / 22, text.length)));
            tail = [log substringFromIndex:[log rangeOfComposedCharacterSequenceAtIndex:log.length - room].location];
            NSArray *lines = [tail componentsSeparatedByString:@"\n"];
            if (lines.count > 150) tail = [[lines subarrayWithRange:NSMakeRange(lines.count - 150, 150)] componentsJoinedByString:@"\n"];
        }
        b[@"text"] = tail.length ? [NSString stringWithFormat:@"%@\n\n-- log --\n%@", text, tail] : text;
        body = [NSJSONSerialization dataWithJSONObject:b options:0 error:nil];
        if (body.length <= 62 * 1024) break;
        most = most * 3 / 4;   // counted in bytes there, and a letter is one to four of them
    }
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:[base stringByAppendingString:@"/logs"]]];
    req.HTTPMethod = @"POST";
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    req.HTTPBody = body;
    return req;
}

static BOOL gSendAsked;   // 2.1.130: the user said «Отправить отчёт» for this one report (the crash card)
static void CLDSendReport(NSString *kind, NSString *text) {
    // 2.1.61: freezes go always (the server keeps 20 a day per phone); the 6 a day are for the rest, so a run of
    // «feature» lines can no longer use up the day before a freeze comes.
    BOOL urgent = [kind isEqualToString:@"hang"] || [text hasPrefix:@"ui "] || gSendAsked;   // 2.1.62: interface reports have their own cap
    if ((!CLDAutoReportsOn() && !gSendAsked) || (!urgent && !CLDTakeSlot())) return;
    NSMutableURLRequest *req = CLDReportRequest(kind, text, [CLDLogger dump] ?: @"");
    if (!req) return;
    req.timeoutInterval = 30;
    req.networkServiceType = NSURLNetworkServiceTypeBackground;
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(__unused NSData *d, NSURLResponse *r, __unused NSError *e) {
        NSInteger code = [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 0;
        CLDLog(@"reports: %@ sent → %ld", kind, (long)code);
        CLDNoteSent(kind, code);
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
    // 2.1.77 (server logs 06.12): what the person already sees, or what is no fault of the mod, is not a report — the
    // app icon iOS refused, no network, an account not confirmed yet, a list with nothing failed
    for (NSString *w in @[@"app icon:", @"verify_required", @"pin_required", @"failed 0", @"timed out", @"network connection", @"сетевое соединение",
                          @"превышен лимит времени", @"не удалось установить безопасное", @"offline", @"не подключен"])
        if ([l containsString:w]) return;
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

#pragma mark - crashes: sent until the server has them

// 2.1.186 (owner 23.12: «все краши … вызывало тот самый экран с предложением отправить их, если автоотправка не сработала»).
// Until now a crash was marked as sent before it was, tried once, and with no connection at that moment it was lost without a
// word. Now what has become of a crash is written in its file's own name, so nothing is forgotten when the app ends halfway:
//   crash-<time>-<kind>.txt        nobody has dealt with it yet
//   crash-<time>-<kind>.yes.txt    it may go, and the person has seen the card: tried again quietly at every start
//   crash-<time>-<kind>.sent.txt   the server has it
//   crash-<time>-<kind>.skip.txt   «Не сейчас» with automatic reports off
// Automatic reports on: it goes at once, three tries; if none gets through, the card says so and offers another. Off: the card
// asks first (15.12, owner, Saved 324994: with them on, no card for a report that goes by itself).
static NSString *CLDCrashQueueDir(void) {
    return [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"skytok-crashes"];
}
static NSString *CLDCrashMark(NSString *name) {   // "", "yes", "sent", "skip"
    NSArray *w = [name componentsSeparatedByString:@"."];
    return w.count > 2 ? w[w.count - 2] : @"";
}
static NSArray<NSString *> *CLDCrashNames(NSString *mark) {   // newest first
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *n in [NSFileManager.defaultManager contentsOfDirectoryAtPath:CLDCrashQueueDir() error:nil])
        if ([n hasPrefix:@"crash-"] && [n hasSuffix:@".txt"] && [CLDCrashMark(n) isEqualToString:mark]) [out addObject:n];
    [out sortUsingComparator:^NSComparisonResult(NSString *a, NSString *b) { return [b compare:a options:NSNumericSearch]; }];
    return out;
}
static NSString *CLDCrashPath(NSString *name) { return [CLDCrashQueueDir() stringByAppendingPathComponent:name]; }
static void CLDCrashSetMark(NSArray<NSString *> *names, NSString *mark) {
    for (NSString *n in names) {
        NSString *stem = [n componentsSeparatedByString:@"."].firstObject;
        NSString *to = CLDCrashPath([NSString stringWithFormat:@"%@.%@.txt", stem, mark]);
        for (NSString *from in @[[stem stringByAppendingString:@".txt"], [stem stringByAppendingString:@".yes.txt"]]) {
            if ([from isEqualToString:to.lastPathComponent] || ![NSFileManager.defaultManager fileExistsAtPath:CLDCrashPath(from)]) continue;
            [NSFileManager.defaultManager removeItemAtPath:to error:nil];
            [NSFileManager.defaultManager moveItemAtPath:CLDCrashPath(from) toPath:to error:nil];
        }
    }
}
static NSString *CLDCrashRead(NSString *name) {
    NSData *d = [NSData dataWithContentsOfFile:CLDCrashPath(name)];
    if (!d.length) return nil;
    return [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] ?: [[NSString alloc] initWithData:d encoding:NSISOLatin1StringEncoding];
}
// The newest one whole, the beginnings of the others after it.
static NSString *CLDCrashReport(NSArray<NSString *> *names, NSString *how) {
    if (!names.count) return nil;
    NSMutableString *t = [NSMutableString stringWithFormat:@"%@ (%lu crash file(s) since the last report, %@)\n", names.firstObject, (unsigned long)names.count, how];
    NSString *first = CLDCrashRead(names.firstObject) ?: @"(the file could not be read)";
    NSUInteger room = names.count > 1 ? 20000 : 30000;
    [t appendString:first.length > room ? [first substringToIndex:room] : first];
    for (NSUInteger i = 1; i < names.count && i < 5; i++) {
        NSString *more = CLDCrashRead(names[i]) ?: @"";
        [t appendFormat:@"\n== %@ ==\n%@\n", names[i], more.length > 2400 ? [more substringToIndex:2400] : more];
    }
    return t;
}
// done, on the main queue: the server's code, 0 when there was no connection.
static void CLDPostCrash(NSString *text, int tries, void (^done)(NSInteger code)) {
    NSMutableURLRequest *req = CLDReportRequest(@"crash", text, nil);
    if (!req) { dispatch_async(dispatch_get_main_queue(), ^{ done(0); }); return; }
    req.timeoutInterval = 12;
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(__unused NSData *d, NSURLResponse *r, __unused NSError *e) {
        NSInteger code = [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 0;
        dispatch_async(dispatch_get_main_queue(), ^{
            CLDLog(@"reports: crash → %ld%@", (long)code, e ? [@" " stringByAppendingString:e.localizedDescription ?: @""] : @"");
            CLDNoteSent(@"crash", code);
            if ((code == 0 || code >= 500) && tries > 1) {   // the network of a launch is often a few seconds late
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((tries == 3 ? 2 : 8) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ CLDPostCrash(text, tries - 1, done); });
                return;
            }
            done(code);
        });
    }] resume];
}
static BOOL CLDTaken(NSInteger code) { return code >= 200 && code < 300; }

static BOOL gCrashSent;       // this run has sent a crash (the safe start's card says so)
static NSInteger gCrashCode;
static void CLDCrashCard(CLDCrashCardKind kind, NSArray<NSString *> *names) {
    BOOL on = CLDAutoReportsOn();
    CLDShowCrashCard(kind, names.count ? ^(void (^answer)(NSInteger)) {
        CLDPostCrash(CLDCrashReport(names, @"sent from the card"), 1, ^(NSInteger code) {
            if (CLDTaken(code)) { CLDCrashSetMark(names, @"sent"); gCrashSent = YES; }
            answer(code);
        });
    } : nil, ^(BOOL agreed) {
        CLDCrashSetMark(names, on || agreed ? @"yes" : @"skip");
        CLDLog(@"crash card: closed (%@)", on || agreed ? @"tried again at the next start" : @"not to be sent");
    }, names.count ? ^NSURL *{
        NSString *text = CLDCrashReport(names, @"shared as a file");
        NSURL *u = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"skytok-crash.txt"]];
        return [text writeToURL:u atomically:YES encoding:NSUTF8StringEncoding error:nil] ? u : nil;
    } : nil);
}
// A safe start always has its card: TikTok without the mod must not be a riddle.
void CLDCrashQueueShow(void) {
    NSMutableArray *left = [CLDCrashNames(@"") mutableCopy];
    [left addObjectsFromArray:CLDCrashNames(@"yes")];
    CLDCrashCard(left.count ? CLDCrashCardSafe : gCrashSent ? CLDCrashCardSafeSent : CLDCrashCardSafeBare, left);
}
static void CLDCrashQueueRun(void) {
    static BOOL running;
    if (running) return;
    // what versions before 2.1.186 had remembered as done
    NSArray *old = [CLDSettings.shared objectForKey:@"reports.sentCrashes"];
    if ([old isKindOfClass:NSArray.class] && old.count) {
        NSMutableArray *was = [NSMutableArray array];
        for (NSString *n in CLDCrashNames(@"")) if ([old containsObject:n]) [was addObject:n];
        CLDCrashSetMark(was, @"sent");
        [CLDSettings.shared setQuietObject:@[] forKey:@"reports.sentCrashes"];
    }
    BOOL on = CLDAutoReportsOn(), safe = CLDSafeOnly();
    NSArray<NSString *> *fresh = CLDCrashNames(@""), *agreed = CLDCrashNames(@"yes");
    NSArray<NSString *> *go = on ? [fresh arrayByAddingObjectsFromArray:agreed] : agreed;
    go = [go sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) { return [b compare:a options:NSNumericSearch]; }];
    // The same crash is asked about twice at most: a card the person left with the app does not come back for ever.
    BOOL (^mayAsk)(NSArray<NSString *> *) = ^BOOL(NSArray<NSString *> *about) {
        NSDictionary *seen = [CLDSettings.shared objectForKey:@"reports.asked"];
        NSInteger n = [seen isKindOfClass:NSDictionary.class] && [seen[@"name"] isEqual:about.firstObject] ? [seen[@"n"] integerValue] : 0;
        if (n >= 2) { CLDCrashSetMark(about, on ? @"yes" : @"skip"); return NO; }
        [CLDSettings.shared setQuietObject:@{ @"name": about.firstObject, @"n": @(n + 1) } forKey:@"reports.asked"];
        return YES;
    };
    void (^after)(void) = ^{
        running = NO;
        if (safe) { CLDCrashQueueShow(); return; }
        NSArray<NSString *> *left = CLDCrashNames(@"");
        // one that came while the others were on their way (the system's report) has not been tried yet
        if (on) for (NSString *n in left) if (![go containsObject:n]) { CLDCrashQueueRun(); return; }
        if (left.count && mayAsk(left)) CLDCrashCard(!on ? CLDCrashCardAsk : gCrashCode ? CLDCrashCardRefused : CLDCrashCardOffline, left);
    };
    running = YES;
    if (!go.count) { dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), after); return; }
    CLDPostCrash(CLDCrashReport(go, @"sent by itself"), safe ? 1 : 3, ^(NSInteger code) {   // a safe start's card does not wait
        gCrashCode = code;
        if (CLDTaken(code)) { CLDCrashSetMark(go, @"sent"); gCrashSent = YES; }
        after();
    });
}
// The app was closed while frozen: the watchdog's stacks go once (a run whose end the journal explains has them in its crash file).
static void CLDSendOldHangs(void) {
    for (NSString *n in [NSFileManager.defaultManager contentsOfDirectoryAtPath:CLDCrashQueueDir() error:nil]) {
        if (![n hasPrefix:@"hang-"]) continue;
        NSString *t = CLDCrashRead(n);
        [NSFileManager.defaultManager removeItemAtPath:CLDCrashPath(n) error:nil];
        if (t.length) CLDSendReport(@"hang", [NSString stringWithFormat:@"%@\n%@", n, t]);
    }
}

// 2.1.54 (owner: «мод в рандом момент зависает»; the server got no hang at all): a hang the user ends by closing the app
// never reached the «main thread is back» report. Now the watchdog samples the main thread's stack itself at 2.5 s and
// 6 s of silence and writes it to a file at once; the file goes as a «hang» report when the thread comes back, or on the
// next launch. While the thread is suspended only its registers and frames are copied (no allocation, no locks).
static thread_t gMainThread;
static NSString *CLDHangDir(void) {
    NSString *caches = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject;
    return [caches stringByAppendingPathComponent:@"skytok-crashes"];
}
static void CLDTrimHangFiles(void) {   // the newest 5 stay
    NSArray *names = [[NSFileManager.defaultManager contentsOfDirectoryAtPath:CLDHangDir() error:nil] filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"SELF BEGINSWITH 'hang-'"]];
    names = [names sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) { return [b compare:a options:NSNumericSearch]; }];
    for (NSUInteger i = 5; i < names.count; i++) [NSFileManager.defaultManager removeItemAtPath:[CLDHangDir() stringByAppendingPathComponent:names[i]] error:nil];
}
// 19.12, 2.1.164: a frozen main thread is described with no lock of the loader (dladdr waits for it): images are looked up in
// our own table, made while the main thread answers, and named as image + offset. 22.12: this was not why no stack ever came:
// the watchdog's timer was held by a local variable only and died right after its first resume.
typedef struct { uintptr_t lo, hi; const char *name; } CLDImg;
static CLDImg *gImgs;
static uint32_t gImgCount, gImgSeen;
static void CLDImgRefresh(void) {   // on the watchdog's queue, only while the main thread answers
    uint32_t n = _dyld_image_count();
    if (n == gImgSeen || n > 4000) return;
    CLDImg *t = calloc(n, sizeof *t);
    if (!t) return;
    uint32_t k = 0;
    for (uint32_t i = 0; i < n; i++) {
        const struct mach_header_64 *mh = (const struct mach_header_64 *)_dyld_get_image_header(i);
        const char *path = _dyld_get_image_name(i);
        if (!mh || !path || mh->magic != MH_MAGIC_64) continue;
        uintptr_t slide = (uintptr_t)_dyld_get_image_vmaddr_slide(i), lo = (uintptr_t)mh, hi = lo;
        const uint8_t *lc = (const uint8_t *)(mh + 1);
        for (uint32_t c = 0; c < mh->ncmds; c++) {
            const struct load_command *l = (const struct load_command *)lc;
            if (l->cmd == LC_SEGMENT_64 && !strcmp(((const struct segment_command_64 *)l)->segname, "__TEXT")) {
                const struct segment_command_64 *sg = (const struct segment_command_64 *)l;
                hi = (uintptr_t)(sg->vmaddr + slide + sg->vmsize);
            }
            lc += l->cmdsize;
        }
        const char *slash = strrchr(path, '/');
        t[k++] = (CLDImg){ lo, hi, strdup(slash ? slash + 1 : path) };
    }
    gImgs = t;          // the old table is left as it is: nothing else reads it on another thread
    gImgCount = k;
    gImgSeen = n;
}
static BOOL CLDImgFind(uintptr_t pc, const char **name, uintptr_t *off) {
    for (uint32_t i = 0; i < gImgCount; i++)
        if (pc >= gImgs[i].lo && pc < gImgs[i].hi) { *name = gImgs[i].name; *off = pc - gImgs[i].lo; return YES; }
    return NO;
}
static NSString *CLDPlaceName(uintptr_t pc) {   // image + offset, as in the stacks
    const char *img = NULL;
    uintptr_t off = 0;
    return CLDImgFind(pc, &img, &off) ? [NSString stringWithFormat:@"%s +0x%lx", img, (unsigned long)off] : [NSString stringWithFormat:@"0x%lx", (unsigned long)pc];
}
static NSString *CLDSampleMain(void) {
#if defined(__arm64__)
    if (!gMainThread) return nil;
    uintptr_t pcs[96];   // 22.12: was 48; the stack of the chat's freeze is 86 frames deep, its start is what tells the action
    int n = 0;
    if (thread_suspend(gMainThread) != KERN_SUCCESS) return nil;
    arm_thread_state64_t st;
    mach_msg_type_number_t cnt = ARM_THREAD_STATE64_COUNT;
    if (thread_get_state(gMainThread, ARM_THREAD_STATE64, (thread_state_t)&st, &cnt) == KERN_SUCCESS) {
        const uintptr_t mask = 0x0000000FFFFFFFFFULL;
        pcs[n++] = (uintptr_t)arm_thread_state64_get_pc(st) & mask;
        pcs[n++] = (uintptr_t)arm_thread_state64_get_lr(st) & mask;
        uintptr_t fp = (uintptr_t)arm_thread_state64_get_fp(st) & mask;
        while (fp && n < 96) {
            uintptr_t frame[2];
            vm_size_t got = 0;
            if (vm_read_overwrite(mach_task_self(), fp, sizeof frame, (vm_address_t)frame, &got) != KERN_SUCCESS || got != sizeof frame) break;
            uintptr_t next = frame[0] & mask, ret = frame[1] & mask;
            if (!ret) break;
            pcs[n++] = ret;
            if (next <= fp) break;
            fp = next;
        }
    }
    thread_resume(gMainThread);
    NSMutableString *out = [NSMutableString string];
    for (int i = 0; i < n; i++) {
        const char *img = NULL;
        uintptr_t off = 0;
        if (CLDImgFind(pcs[i], &img, &off)) [out appendFormat:@"%2d %s +0x%lx\n", i, img, (unsigned long)off];
        else [out appendFormat:@"%2d 0x%lx\n", i, (unsigned long)pcs[i]];
    }
    return out;
#else
    return nil;
#endif
}

// 19.12 (owner: «исправь зависания в ЛС»; the server's reports from the chat: frames at 28–30 fps, the main thread answers,
// TikTok's own tap recogniser ends (state 3), and still nothing happens): the work a tap starts waits on another thread —
// a lock or a queue someone holds. Every thread sitting in a lock / semaphore wait is sampled now: each one is suspended
// only while its registers and frame chain are copied into a C buffer (nothing allocated or locked meanwhile), resumed,
// and only then named and symbolised. The main thread is always listed.
static NSString *CLDSampleWaiting(void) {
#if defined(__arm64__)
    thread_act_array_t list = NULL;
    mach_msg_type_number_t count = 0;
    if (task_threads(mach_task_self(), &list, &count) != KERN_SUCCESS || !list) return nil;
    thread_t me = mach_thread_self();
    NSMutableString *out = [NSMutableString stringWithCapacity:4096];
    int shown = 0;
    const uintptr_t mask = 0x0000000FFFFFFFFFULL;
    for (mach_msg_type_number_t i = 0; i < count && shown < 16; i++) {
        thread_t t = list[i];
        if (t == me) continue;
        uintptr_t pcs[20];
        int n = 0;
        if (thread_suspend(t) != KERN_SUCCESS) continue;
        arm_thread_state64_t st;
        mach_msg_type_number_t cnt = ARM_THREAD_STATE64_COUNT;
        if (thread_get_state(t, ARM_THREAD_STATE64, (thread_state_t)&st, &cnt) == KERN_SUCCESS) {
            pcs[n++] = (uintptr_t)arm_thread_state64_get_pc(st) & mask;
            pcs[n++] = (uintptr_t)arm_thread_state64_get_lr(st) & mask;
            uintptr_t fp = (uintptr_t)arm_thread_state64_get_fp(st) & mask;
            while (fp && n < 20) {
                uintptr_t frame[2];
                vm_size_t got = 0;
                if (vm_read_overwrite(mach_task_self(), fp, sizeof frame, (vm_address_t)frame, &got) != KERN_SUCCESS || got != sizeof frame) break;
                uintptr_t next = frame[0] & mask, ret = frame[1] & mask;
                if (!ret) break;
                pcs[n++] = ret;
                if (next <= fp) break;
                fp = next;
            }
        }
        thread_resume(t);
        if (!n) continue;
        Dl_info d0;
        const char *top = dladdr((void *)pcs[0], &d0) ? d0.dli_sname : NULL;
        BOOL waits = top && (strstr(top, "mutexwait") || strstr(top, "cvwait") || strstr(top, "semaphore_wait") || strstr(top, "ulock_wait") ||
                             strstr(top, "rdlock") || strstr(top, "wrlock") || strstr(top, "dispatch_sync"));
        if (!waits && t != gMainThread) continue;
        char name[64] = {0};
        pthread_t pt = pthread_from_mach_thread_np(t);
        if (pt) pthread_getname_np(pt, name, sizeof name);
        [out appendFormat:@"-- thread %u%@ %s --\n", (unsigned)i, t == gMainThread ? @" main" : @"", name[0] ? name : (top ?: "?")];
        for (int k = 0; k < n; k++) {
            Dl_info d;
            if (dladdr((void *)pcs[k], &d) && d.dli_fname) {
                const char *img = strrchr(d.dli_fname, '/');
                [out appendFormat:@"%2d %s +0x%lx %s\n", k, img ? img + 1 : d.dli_fname, (unsigned long)(pcs[k] - (uintptr_t)d.dli_fbase), d.dli_sname ?: ""];
            } else [out appendFormat:@"%2d 0x%lx\n", k, (unsigned long)pcs[k]];
        }
        shown++;
    }
    for (mach_msg_type_number_t i = 0; i < count; i++) mach_port_deallocate(mach_task_self(), list[i]);
    vm_deallocate(mach_task_self(), (vm_address_t)list, count * sizeof(thread_t));
    mach_port_deallocate(mach_task_self(), me);
    return out.length ? out : @"(no thread waits on a lock)\n";
#else
    return nil;
#endif
}

// 19.12, 2.1.164: with the main thread silent, every thread of the app — the one holding what the main thread waits for is
// among them — each suspended only while its registers and frames are copied, then named from our image table (no loader
// lock, no symbol names: image + offset).
static NSString *CLDSampleAllRaw(void) {
#if defined(__arm64__)
    thread_act_array_t list = NULL;
    mach_msg_type_number_t count = 0;
    if (task_threads(mach_task_self(), &list, &count) != KERN_SUCCESS || !list) return nil;
    thread_t me = mach_thread_self();
    NSMutableString *out = [NSMutableString stringWithCapacity:8192];
    const uintptr_t mask = 0x0000000FFFFFFFFFULL;
    int shown = 0;
    for (mach_msg_type_number_t i = 0; i < count && shown < 40; i++) {
        thread_t t = list[i];
        if (t == me) continue;
        uintptr_t pcs[14];
        int n = 0;
        if (thread_suspend(t) != KERN_SUCCESS) continue;
        arm_thread_state64_t st;
        mach_msg_type_number_t cnt = ARM_THREAD_STATE64_COUNT;
        if (thread_get_state(t, ARM_THREAD_STATE64, (thread_state_t)&st, &cnt) == KERN_SUCCESS) {
            pcs[n++] = (uintptr_t)arm_thread_state64_get_pc(st) & mask;
            pcs[n++] = (uintptr_t)arm_thread_state64_get_lr(st) & mask;
            uintptr_t fp = (uintptr_t)arm_thread_state64_get_fp(st) & mask;
            while (fp && n < 14) {
                uintptr_t frame[2];
                vm_size_t got = 0;
                if (vm_read_overwrite(mach_task_self(), fp, sizeof frame, (vm_address_t)frame, &got) != KERN_SUCCESS || got != sizeof frame) break;
                uintptr_t next = frame[0] & mask, ret = frame[1] & mask;
                if (!ret) break;
                pcs[n++] = ret;
                if (next <= fp) break;
                fp = next;
            }
        }
        thread_resume(t);
        [out appendFormat:@"-- thread %u%@ --\n", (unsigned)i, t == gMainThread ? @" main" : @""];
        for (int k = 0; k < n; k++) {
            const char *img = NULL;
            uintptr_t off = 0;
            if (CLDImgFind(pcs[k], &img, &off)) [out appendFormat:@"%2d %s +0x%lx\n", k, img, (unsigned long)off];
            else [out appendFormat:@"%2d 0x%lx\n", k, (unsigned long)pcs[k]];
        }
        shown++;
    }
    for (mach_msg_type_number_t i = 0; i < count; i++) mach_port_deallocate(mach_task_self(), list[i]);
    vm_deallocate(mach_task_self(), (vm_address_t)list, count * sizeof(thread_t));
    mach_port_deallocate(mach_task_self(), me);
    return out;
#else
    return nil;
#endif
}

// 2.1.58: a freeze is sent from the watchdog's own thread while the main thread is still stuck (a frozen app is
// usually closed by the user or killed by iOS before it comes back). Everything it needs is read on the main thread
// beforehand (gHangInfo, refreshed every minute); the log's last lines are taken only if they come within 0.3 s.
static NSDictionary *gHangInfo;
static os_unfair_lock gHangInfoLock = OS_UNFAIR_LOCK_INIT;   // written on the main thread, read on the watchdog's queue
static void CLDRefreshHangInfo(void) {
    NSMutableDictionary *d = [@{
        @"install": CLDInstallID(), @"ver": CLDVersionString(), @"build": @(CLD_BUILD),
        @"tiktok": [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"?",
        @"ios": UIDevice.currentDevice.systemVersion ?: @"?", @"device": CLDDeviceModel(),
        @"screen": CLDTopScreen(), @"on": @(CLDAutoReportsOn()),
    } mutableCopy];
    NSString *base = CLDSocialServerBase();
    if (base) d[@"base"] = base;
    NSString *uid = [CLDRegistry.shared currentUID];
    if (uid.length) d[@"uid"] = uid;
    os_unfair_lock_lock(&gHangInfoLock);
    gHangInfo = d;
    os_unfair_lock_unlock(&gHangInfoLock);
}
static NSString *gHangTrail;   // 22.12: the trail's last rows (taps, field, keyboard) for a freeze's report; under gHangInfoLock
static NSString *gHangHeadline;   // 2.1.64: set by the busy detector for its own words (watchdog queue only)
static void CLDSendHangNow(NSString *stacks, double wait, BOOL still) {
    os_unfair_lock_lock(&gHangInfoLock);
    NSDictionary *info = gHangInfo;
    NSString *trail = gHangTrail;
    os_unfair_lock_unlock(&gHangInfoLock);
    if (![info[@"on"] boolValue] || !info[@"base"]) return;
    static int sentThisRun;
    if (sentThisRun >= 6) return;
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;   // thread-safe, no lock of ours
    NSString *day = [NSString stringWithFormat:@"%ld", (long)(NSDate.date.timeIntervalSince1970 / 86400)];
    NSInteger n = [[ud stringForKey:@"skytok.hangDay"] isEqualToString:day] ? [ud integerForKey:@"skytok.hangCount"] : 0;
    if (n >= 12) return;
    [ud setObject:day forKey:@"skytok.hangDay"];
    [ud setInteger:n + 1 forKey:@"skytok.hangCount"];
    sentThisRun++;
    __block NSString *log = @"";
    dispatch_semaphore_t sem = dispatch_semaphore_create(0);
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        log = [CLDLogger tail:120];
        dispatch_semaphore_signal(sem);
    });
    dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)));
    NSMutableDictionary *b = [info mutableCopy];
    [b removeObjectForKey:@"base"]; [b removeObjectForKey:@"on"]; [b removeObjectForKey:@"screen"];
    b[@"kind"] = @"hang";
    b[@"at"] = @((long long)NSDate.date.timeIntervalSince1970);
    b[@"mb"] = @(round(CLDFootprintMB()));
    NSString *head = gHangHeadline ?: [NSString stringWithFormat:@"main thread silent %.1f s%@", wait, still ? @", still frozen" : @""];
    b[@"text"] = [NSString stringWithFormat:@"%@ on %@ (sent from the watchdog)\n%@\n-- trail --\n%@\n-- log --\n%@",
                  head, info[@"screen"] ?: @"?", stacks ?: @"", trail ?: @"", log];
    NSData *body = [NSJSONSerialization dataWithJSONObject:b options:0 error:nil];
    if (body.length > 60000) {
        b[@"text"] = [b[@"text"] substringToIndex:MIN([b[@"text"] length], (NSUInteger)50000)];
        body = [NSJSONSerialization dataWithJSONObject:b options:0 error:nil];
    }
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:[info[@"base"] stringByAppendingString:@"/logs"]]];
    req.HTTPMethod = @"POST";
    req.timeoutInterval = 20;
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    req.HTTPBody = body;
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(__unused NSData *d, NSURLResponse *r, __unused NSError *e) {
        CLDNoteSent(@"hang", [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 0);
    }] resume];
}

// 2.1.61 (owner: «ты просто не можешь нажимать ничего, те же частицы дождя идут»): a screen that takes no touch while the
// main thread still answers is not a freeze for the watchdog. CLDTouchWatch.x sends what it found here.
// 2.1.62 (owner: «сделай возможность в моде прямо баг отправлять, с фото, на сервер»): POST /bug — the words, the
// photo as JPEG (≤ 1.5 MB), the versions; the server keeps it and the bot hands it to the owner. 5 a day per install.
static NSData *CLDGzip(NSData *in) {
    z_stream z = {0};
    if (deflateInit2(&z, Z_BEST_COMPRESSION, Z_DEFLATED, 15 + 16, 8, Z_DEFAULT_STRATEGY) != Z_OK) return nil;   // +16: gzip
    NSMutableData *out = [NSMutableData dataWithLength:deflateBound(&z, (uLong)in.length) + 64];
    z.next_in = (Bytef *)in.bytes; z.avail_in = (uInt)in.length;
    z.next_out = out.mutableBytes; z.avail_out = (uInt)out.length;
    int r = deflate(&z, Z_FINISH);
    out.length = z.total_out;
    deflateEnd(&z);
    return r == Z_STREAM_END ? out : nil;
}
NSString *CLDTrailPrevious(void);   // below (2.1.127)
void CLDSendBugReport(NSString *text, UIImage *photo, void (^done)(BOOL ok, NSString *msg)) {
    NSString *base = CLDSocialServerBase();
    if (!base) { done(NO, @"no server"); return; }
    NSMutableDictionary *b = [@{ @"install": CLDInstallID(), @"ver": CLDVersionString(), @"build": @(CLD_BUILD),
                                 @"text": [NSString stringWithFormat:@"%@\n\n— iOS %@, %@, TikTok %@, screen %@", text.length > 1800 ? [text substringToIndex:1800] : text,
                                           UIDevice.currentDevice.systemVersion ?: @"?", CLDDeviceModel(),
                                           [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"?", CLDTopScreen()] } mutableCopy];
    NSString *uid = [CLDRegistry.shared currentUID];
    if (uid.length) b[@"uid"] = uid;
    // 2.1.79 (owner: «после баг-репорта вместе с ним уходят автоматически на сервер все логи»): the whole journal goes along
    NSString *journal = [CLDLogger dump] ?: @"";
    NSString *prev = CLDTrailPrevious();   // 2.1.127: what the run before this one did in its last minute
    if (prev.length) journal = [journal stringByAppendingFormat:@"\n\n==== previous run (its last seconds) ====\n%@", prev];
    NSData *raw = [journal dataUsingEncoding:NSUTF8StringEncoding allowLossyConversion:YES];
    NSData *gz = raw.length ? CLDGzip(raw) : nil;
    if (gz.length && gz.length < 1900000) b[@"log"] = [gz base64EncodedStringWithOptions:0];   // the server takes gzip in base64
    if (photo) {
        CGFloat k = MIN(1.0, 1400 / MAX(photo.size.width, photo.size.height));
        UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat preferredFormat];
        f.scale = 1; f.opaque = YES;
        UIImage *small = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(photo.size.width * k, photo.size.height * k) format:f]
                          imageWithActions:^(__unused UIGraphicsImageRendererContext *c) { [photo drawInRect:CGRectMake(0, 0, photo.size.width * k, photo.size.height * k)]; }];
        NSData *jpg = UIImageJPEGRepresentation(small, 0.75);
        for (CGFloat q = 0.6; jpg.length > 1400000 && q > 0.2; q -= 0.15) jpg = UIImageJPEGRepresentation(small, q);
        if (jpg.length) b[@"photo"] = [jpg base64EncodedStringWithOptions:0];
    }
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:[base stringByAppendingString:@"/bug"]]];
    req.HTTPMethod = @"POST";
    req.timeoutInterval = 40;
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    req.HTTPBody = [NSJSONSerialization dataWithJSONObject:b options:0 error:nil];
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(__unused NSData *d, NSURLResponse *r, NSError *e) {
        NSInteger code = [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 0;
        CLDLog(@"reports: bug report → %ld", (long)code);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (code == 204 || code == 200) done(YES, nil);
            else done(NO, code == 429 ? CLDL(@"Сегодня уже отправлено пять отчётов. Завтра можно ещё.") : code == 413 ? CLDL(@"Фото слишком большое")
                         : (e.localizedDescription ?: [NSString stringWithFormat:@"%ld", (long)code]));
        });
    }] resume];
}

// 2.1.62: what CLDUICheck.m found drawn wrong (4 a run)
void CLDAutoReportUI(NSString *kind, NSString *text) {
    static int sent;
    CLDLog(@"ui check: %@ — %@", kind, [text componentsSeparatedByString:@"\n"].firstObject);
    if (sent >= 4) return;
    sent++;
    CLDSendReport(@"feature", [NSString stringWithFormat:@"ui %@: %@", kind, text]);
}
void CLDAutoReportTouches(NSString *text) {
    static int sent;
    if (sent >= 3) return;
    sent++;
    NSString *waits = nil;
    @try { waits = CLDSampleWaiting(); } @catch (__unused NSException *e) {}
    CLDSendReport(@"hang", waits.length ? [text stringByAppendingFormat:@"\n-- threads waiting --\n%@", waits] : text);
}

// The watchdog: a utility thread pings the main thread every 0.5 s.
static volatile double gPingAt, gPongAt;
static volatile BOOL gAppActive = YES;
// 2.1.120 (report 10.12 12:39, 2.1.118: the trail stopped right after a chat opened, the app was closed 9 s later, and the
// watchdog said nothing — the main thread answered every ping): the main thread was alive but its run loop never came back
// to its default mode (where the trail's second and most of TikTok's timers run) — held in a scroll's tracking mode or a
// nested run loop. A heartbeat in the default mode alone; the watchdog sees it stop while pings still come back.
static volatile double gDefBeat;
static NSString *CLDRunLoopModeName(void) {
    CFRunLoopMode m = CFRunLoopCopyCurrentMode(CFRunLoopGetMain());
    NSString *name = m ? (__bridge_transfer NSString *)m : @"-";
    if ([name isEqualToString:(__bridge NSString *)kCFRunLoopDefaultMode]) return @"default";
    if ([name isEqualToString:UITrackingRunLoopMode]) return @"tracking";
    return name;
}   // 2.1.64: read by the watchdog thread (UIApplication may not be asked there)
// 2.1.89 (owner: «если после захода в тт быстро зайти в профиль тт все зависает»): the watchdog starts with the app's first
// run-loop turn (it began ~6 s after launch, so a freeze right after the start was never seen). Short freezes (< 2.5 s)
// in the first 8 s are TikTok's own start-up and are not sent; longer ones are.
static double gWatchStart;
// 22.12: until 2.1.181 this watchdog never ran. Its timer was held by a local variable alone, so ARC released it at the end
// of this function and libdispatch stopped it before the first tick: of 21 400 reports on the server not one was written
// here. The timer is static now, which also makes the rest of the function live for the first time:
//  • the main thread never waits for the watchdog's queue (it may be sampling for a second);
//  • a gap in the watchdog's own ticks (iOS suspended the app) is not the main thread's silence;
//  • in the background, where iOS slows the main thread down itself, only 6 s and more count.
static void CLDWatchdog(void) {
    gWatchStart = CACurrentMediaTime();
    dispatch_queue_t q = dispatch_queue_create("skytok.reports", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_UTILITY, 0));
    static dispatch_source_t t;
    t = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, q);
    dispatch_source_set_timer(t, dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), NSEC_PER_SEC / 2, NSEC_PER_SEC / 10);
    static NSMutableArray<NSNumber *> *late;
    static double hangSince, lastReport;
    late = [NSMutableArray array];
    dispatch_source_set_event_handler(t, ^{
        double now = CACurrentMediaTime();
        static double lastTick;
        BOOL slept = lastTick > 0 && now - lastTick > 4;
        lastTick = now;
        if (slept && gPingAt > gPongAt) { gPingAt = now; return; }
        if (gPingAt > gPongAt) {   // the last ping has no answer yet
            double wait = now - gPingAt;
            BOOL front = gAppActive;
            static int samples;
            static NSString *hangFile;
            static NSMutableString *stacks;
            // 2.1.64 (owner: «сделай прям очень сильный автодетект зависаний»): a stack at 1 s too — a short freeze that ends
            // before 2.5 s goes with it once the thread is back (see below); 2.5 s and 6 s go at once as before.
            static BOOL sentNow;
            // 15.12 (owner, Saved 324993: «когда заходишь в мод или переходишь с другой вкладки, он дико лагает»): the trail
            // shows the main thread stuck 0.5–0.9 s on a tab switch, under the 1 s of the first stack. Such a stall now leaves
            // one log line with where the main thread was (our frames, else TikTok's top ones), at most one in 3 s, 60 a run.
            static double shortFor, shortLast;
            static int shortCount;
            if (front && wait > 0.45 && shortFor != gPingAt && now - shortLast > 3 && shortCount < 60 && now - gWatchStart > 2) {
                shortFor = gPingAt; shortLast = now; shortCount++;
                NSString *st = CLDSampleMain();
                NSMutableArray *ours = [NSMutableArray array], *top = [NSMutableArray array];
                for (NSString *l in [st componentsSeparatedByString:@"\n"]) {
                    NSString *t = [l stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
                    if (!t.length) continue;
                    if ([t containsString:@"SkyTok"]) [ours addObject:t];
                    else if (top.count < 6) [top addObject:t];
                }
                // 2.1.165: written from another thread — the watchdog never waits on the log's lock while the main thread is silent
                NSString *line = [NSString stringWithFormat:@"stall %.1f s: %@", wait, [(ours.count ? ours : top) componentsJoinedByString:@" | "]];
                dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{ CLDLog(@"%@", line); });
            }
            if ((wait > (front ? 1.0 : 6) && samples == 0) || (wait > (front ? 2.5 : 7) && samples == 1) || (wait > (front ? 6 : 8.5) && samples == 2)) {
                samples++;
                NSString *st = CLDSampleMain();
                // 2.1.61: a freeze goes even when its stack could not be read
                if (!st.length) st = [NSString stringWithFormat:@"(main thread stack not readable at %.1f s)\n", wait];
                {
                    if (!stacks) stacks = [NSMutableString string];
                    [stacks appendFormat:@"-- main thread at %.1f s --\n%@", wait, st];
                    // 22.12: a layout that never settles is cut, and who keeps it going is written down (CLDLayoutGuard.m). Put in
                    // from a queue of its own: were the main thread stuck inside the runtime, only that queue would wait for it.
                    if (samples == 1 && front) dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
                        CLDLayoutGuardArm();
                        dispatch_async(dispatch_get_main_queue(), ^{ CLDLayoutGuardSettle(); });
                    });
                    if (samples >= 2) {
                        NSString *loop = CLDLayoutGuardText(CLDPlaceName);
                        if (loop.length) [stacks appendFormat:@"-- layout at %.1f s --\n%@", wait, loop];
                    }
                    if (samples == 2) {   // 2.5 s: every thread once (2.1.164)
                        NSString *all = CLDSampleAllRaw();
                        if (all.length) [stacks appendFormat:@"-- all threads at %.1f s --\n%@", wait, all];
                    }
                    if (!hangFile) hangFile = [CLDHangDir() stringByAppendingPathComponent:[NSString stringWithFormat:@"hang-%lld.txt", (long long)NSDate.date.timeIntervalSince1970]];
                    [NSFileManager.defaultManager createDirectoryAtPath:CLDHangDir() withIntermediateDirectories:YES attributes:nil error:nil];
                    [[NSString stringWithFormat:@"%@ (%d) main thread silent %.1f s\n%@", CLDVersionString(), CLD_BUILD, wait, stacks]
                        writeToFile:hangFile atomically:YES encoding:NSUTF8StringEncoding error:nil];
                    if (samples >= 2) { CLDSendHangNow(stacks, wait, samples == 3); sentNow = YES; }   // at once, without waiting for the main thread
                }
            }
            if (wait > (front ? 1.5 : 6) && !hangSince) {
                hangSince = gPingAt;
                double since = hangSince;
                dispatch_async(dispatch_get_main_queue(), ^{   // reported once the main thread is back
                    double took = CACurrentMediaTime() - since;
                    dispatch_async(q, ^{
                    NSString *file = hangFile, *text = [stacks copy];
                    BOOL wentAlready = sentNow;
                    hangFile = nil; stacks = nil; samples = 0; sentNow = NO;
                    dispatch_async(dispatch_get_main_queue(), ^{
                    CLDLog(@"reports: main thread blocked %.1f s on %@%@", took, CLDTopScreen(), file ? @" (stack kept)" : @"");
                    if (!CLDAutoReportsOn()) { CLDTrimHangFiles(); return; }   // kept on the phone for the report
                    if (file) [NSFileManager.defaultManager removeItemAtPath:file error:nil];
                    if (text.length && wentAlready) return;   // its stack already went from the watchdog (CLDSendHangNow)
                    if (took < 2.5 && since - gWatchStart < 8) return;   // 2.1.89: TikTok's own start-up
                    if (text.length) {   // 2.1.64: a short freeze (1–2.5 s) with its 1 s stack, at most one in two minutes
                        static double lastShort;
                        static int shortSent;
                        if (CACurrentMediaTime() - lastShort < 120 || shortSent >= 4) return;
                        lastShort = CACurrentMediaTime();
                        shortSent++;
                        CLDSendReport(@"hang", [NSString stringWithFormat:@"main thread blocked %.1f s on %@\n%@", took, CLDTopScreen(), text]);
                        return;
                    }
                    if (took > 2.5 || CACurrentMediaTime() - lastReport > 300) {
                        lastReport = CACurrentMediaTime();
                        CLDSendReport(@"hang", [NSString stringWithFormat:@"main thread blocked %.1f s on %@\n%@", took, CLDTopScreen(), text ?: @""]);
                    }
                    });
                    });
                });
            }
            return;
        }
        hangSince = 0;
        // 2.1.120: answering, yet its default mode silent for 5 s while the app is in front: four stacks 0.3 s apart and the
        // mode it is held in go at once (once in 10 minutes)
        {
            static double lastHeld;
            double beat = gDefBeat;
            NSString *mode = gAppActive && beat > 0 && now - gWatchStart > 8 && now - beat > 5 && now - lastHeld > 600 ? CLDRunLoopModeName() : nil;
            // 2.1.186 (reports of 2.1.185): five seconds of a list held under the finger are that very mode and no freeze
            if (mode && (![mode isEqualToString:@"tracking"] || now - beat > 20)) {
                lastHeld = now;
                NSMutableString *st = [NSMutableString string];
                for (int i = 0; i < 4; i++) {
                    NSString *one = CLDSampleMain();
                    [st appendFormat:@"-- main thread, sample %d --\n%@", i + 1, one.length ? one : @"(not readable)\n"];
                    usleep(300000);
                }
                gHangHeadline = [NSString stringWithFormat:@"run loop held in «%@» for %.1f s while the main thread answers", mode, now - beat];
                CLDSendHangNow(st, now - beat, gDefBeat == beat);
                gHangHeadline = nil;
            }
        }
        // 2.1.64: the main thread answering yet busy — a layout that never settles, a heavy timer — freezes every touch
        // without ever being «silent». Its CPU is read every half second; 85 % or more for 6 s in a row while the app is in
        // front: four stacks a quarter of a second apart go at once (once in 10 minutes).
#if defined(__arm64__)
        {
            static int busy;
            static double lastBusy;
            thread_basic_info_data_t bi;
            mach_msg_type_number_t bc = THREAD_BASIC_INFO_COUNT;
            if (gMainThread && gAppActive && now - gWatchStart > 8 && thread_info(gMainThread, THREAD_BASIC_INFO, (thread_info_t)&bi, &bc) == KERN_SUCCESS) {
                busy = bi.cpu_usage >= TH_USAGE_SCALE * 85 / 100 ? busy + 1 : 0;
                if (busy >= 12 && now - lastBusy > 600) {
                    busy = 0;
                    lastBusy = now;
                    NSMutableString *st = [NSMutableString string];
                    for (int i = 0; i < 4; i++) {
                        NSString *one = CLDSampleMain();
                        [st appendFormat:@"-- main thread, sample %d --\n%@", i + 1, one.length ? one : @"(not readable)\n"];
                        usleep(250000);
                    }
                    gHangHeadline = [NSString stringWithFormat:@"main thread busy (CPU %d%%) for 6 s while answering", bi.cpu_usage * 100 / TH_USAGE_SCALE];
                    CLDSendHangNow(st, 6, NO);
                    gHangHeadline = nil;
                }
            } else busy = 0;
        }
#endif
        CLDImgRefresh();   // the main thread answered: the loader is free
        double sent = now;
        gPingAt = sent;
        dispatch_async(dispatch_get_main_queue(), ^{
            double back = CACurrentMediaTime();
            gPongAt = back;
            if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
            if (back - sent > 0.25 && back - gWatchStart > 8) [late addObject:@(back)];   // 2.1.89: not the start-up
            while (late.count && back - late.firstObject.doubleValue > 30) [late removeObjectAtIndex:0];
            if (late.count >= 8 && back - lastReport > 300) {
                lastReport = back;
                [late removeAllObjects];
                // 19.12 (owner, «Диагностика» as the reference's): «Записывать подвисания» — off, a stutter is neither
                // written nor sent
                id rec = [CLDSettings.shared objectForKey:@"reports.stutters"];
                if (rec && ![rec boolValue]) return;
                static int lagSent;
                NSString *what = [NSString stringWithFormat:@"8 late frames of the main thread (>0.25 s) in 30 s on %@", CLDTopScreen()];
                CLDLog(@"stutter: %@", what);
                if (lagSent++ < 2) CLDSendReport(@"lag", what);
            }
        });
    });
    dispatch_resume(t);
}

// 2.1.117 (owner 09.12: «ЗАВИСАНИЕ ОСТАЛОСЬ ПРИ ПОПЫТКЕ ПЕЧАТИ В ЛС … СДЕЛАЙ НОРМ ДЕТЕКТОР КОТОРЫЙ ЗАДЕТЕКТИТ ЭТО»): the
// watchdog above sees a silent or busy main thread, the touch watch a screen that takes no tap; the freeze in chats sent
// neither, so the main thread answered all along (the keyboard, a text view, the render side). The trail: once a second
// one line of what the app looked like — frames drawn (a 30 Hz display link on the main thread), the longest gap between
// them, taps that reached the app, what has the keyboard focus, whether the keyboard is up, the screen, the footprint —
// the last 60 lines and the last 80 log lines in a file (every 3 s, off the main thread). Going to the background marks
// the run «closed properly». A run that ended any other way (closed from the app switcher while open, killed) with signs
// of trouble at its end — a text input in focus, frames missing, a gap over 0.7 s, many taps — goes as a «hang» report
// on the next launch, 3 a day.
static NSMutableArray<NSString *> *gTrail;
static int gTrailResumed;   // 22.12: the first two rows after a return: the time away is not a gap, the first frames are not lost ones
static int gTrailFrames, gTrailTaps;
static double gTrailLastFrame, gTrailMaxGap;
static BOOL gTrailKeyboard;
static CGFloat gTrailKeyboardH;
static NSString *gTrailState = @"open";
static __weak UIResponder *gTrailFR;
void CLDTrailTap(void) { gTrailTaps++; }
@interface UIResponder (CLDTrail)
- (void)cld_trailFocus:(id)sender;
@end
@implementation UIResponder (CLDTrail)
- (void)cld_trailFocus:(__unused id)sender { gTrailFR = self; }
@end
@interface CLDTrailTicker : NSObject
@end
@implementation CLDTrailTicker
- (void)tick:(CADisplayLink *)l {
    double now = l.timestamp;
    if (gTrailLastFrame > 0 && now - gTrailLastFrame > gTrailMaxGap) gTrailMaxGap = now - gTrailLastFrame;
    gTrailLastFrame = now;
    gTrailFrames++;
}
@end
static NSString *CLDTrailPath(void) { return [CLDHangDir() stringByAppendingPathComponent:@"trail.txt"]; }
static void CLDTrailWrite(void) {
    NSString *state = gTrailState;
    NSString *lines = [gTrail componentsJoinedByString:@"\n"];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSString *log = [CLDLogger tail:80];   // 22.12: not the whole journal with the last launch's file, every 3 seconds
        [NSFileManager.defaultManager createDirectoryAtPath:CLDHangDir() withIntermediateDirectories:YES attributes:nil error:nil];
        [[NSString stringWithFormat:@"state: %@\nversion: %@ (%d)\n-- trail --\n%@\n-- log --\n%@", state, CLDVersionString(), CLD_BUILD, lines, log]
            writeToFile:CLDTrailPath() atomically:YES encoding:NSUTF8StringEncoding error:nil];
    });
}
// 2.1.130 (report 11.12 09:19, 2.1.128: «closed while open (frames)» — the run had ended through «Перезапустить» in the
// settings, which leaves 0.6 s later; the background write had not landed): the restart marks the trail itself, at once,
// and a marked trail is kept for «Сообщить о баге» but never sent as a freeze.
void CLDTrailRelaunch(void) {
    gTrailState = @"relaunch";
    CLDRunEnds(CLDRunEndRelaunch);
    NSString *lines = [gTrail componentsJoinedByString:@"\n"] ?: @"";
    NSString *log = [CLDLogger tail:80];
    [NSFileManager.defaultManager createDirectoryAtPath:CLDHangDir() withIntermediateDirectories:YES attributes:nil error:nil];
    [[NSString stringWithFormat:@"state: relaunch\nversion: %@ (%d)\n-- trail --\n%@\n-- log --\n%@", CLDVersionString(), CLD_BUILD, lines, log]
        writeToFile:CLDTrailPath() atomically:YES encoding:NSUTF8StringEncoding error:nil];
}
static BOOL CLDTrailTextInput(NSString *cls) {
    return [cls containsString:@"TextView"] || [cls containsString:@"TextField"] || [cls containsString:@"Input"] || [cls containsString:@"Editor"];
}
// what the previous run left: sent when it did not end in the background and its end looks wrong
// 2.1.127 (owner 10.12: «опять словил зависание при печати, кинул баг со словами (зависание)» — the report carried only the
// new run's log: the frozen run had gone to the background when he swiped it away, so its trail counted as «closed properly»
// and was deleted): the previous run's trail is kept beside (trail-prev.txt) and goes with every «Сообщить о баге»; a run that
// went to the background is looked at too, by its frames and gaps while it was still open.
static NSString *CLDTrailPrevPath(void) { return [CLDHangDir() stringByAppendingPathComponent:@"trail-prev.txt"]; }
NSString *CLDTrailPrevious(void) {
    NSString *t = [NSString stringWithContentsOfFile:CLDTrailPrevPath() encoding:NSUTF8StringEncoding error:nil];
    return t.length ? (t.length > 60000 ? [t substringFromIndex:t.length - 60000] : t) : nil;
}
static void CLDTrailCheckPrevious(void) {
    NSString *t = [NSString stringWithContentsOfFile:CLDTrailPath() encoding:NSUTF8StringEncoding error:nil];
    if (t.length) {
        [NSFileManager.defaultManager removeItemAtPath:CLDTrailPrevPath() error:nil];
        [NSFileManager.defaultManager moveItemAtPath:CLDTrailPath() toPath:CLDTrailPrevPath() error:nil];
    }
    [NSFileManager.defaultManager removeItemAtPath:CLDTrailPath() error:nil];
    if (!t.length || [t hasPrefix:@"state: relaunch"]) return;
    if (CLDRunDeath() != CLDDeathNone) return;   // 2.1.186: that run's end is in a crash file, the trail with it
    BOOL wentBack = [t hasPrefix:@"state: background"];
    NSRange a = [t rangeOfString:@"-- trail --\n"], b = [t rangeOfString:@"\n-- log --"];
    if (a.location == NSNotFound || b.location == NSNotFound || b.location < NSMaxRange(a)) return;
    NSArray<NSString *> *rows = [[t substringWithRange:NSMakeRange(NSMaxRange(a), b.location - NSMaxRange(a))] componentsSeparatedByString:@"\n"];
    NSArray<NSString *> *end = rows.count > 15 ? [rows subarrayWithRange:NSMakeRange(rows.count - 15, 15)] : rows;
    NSMutableArray *why = [NSMutableArray array];
    int taps = 0, typing = 0;
    for (NSString *r in end) {
        NSArray *w = [r componentsSeparatedByString:@" "];
        // «12:00:01 active fps 30 gap 40 taps 0 focus X kb 0 screen Y mb 300»
        NSUInteger i = [w indexOfObject:@"fps"], g = [w indexOfObject:@"gap"], k = [w indexOfObject:@"taps"], f = [w indexOfObject:@"focus"];
        BOOL active = w.count > 1 && [w[1] isEqualToString:@"active"];
        if (i != NSNotFound && i + 1 < w.count && active && [w[i + 1] intValue] < 12 && ![why containsObject:@"frames"]) [why addObject:@"frames"];
        if (g != NSNotFound && g + 1 < w.count && active && [w[g + 1] intValue] > 700 && ![why containsObject:@"gap"]) [why addObject:@"gap"];
        if (k != NSNotFound && k + 1 < w.count) taps += [w[k + 1] intValue];
        if (f != NSNotFound && f + 1 < w.count && CLDTrailTextInput(w[f + 1])) typing++;
    }
    if (taps >= 8) [why addObject:@"taps"];
    if (typing >= 2) [why addObject:@"typing"];
    // a run that reached the background counts only by what the screen did while it was open
    if (wentBack && ![why containsObject:@"frames"] && ![why containsObject:@"gap"]) return;
    if (wentBack) [why addObject:@"then background"];
    if (!why.count) return;
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    NSString *day = [NSString stringWithFormat:@"%ld", (long)(NSDate.date.timeIntervalSince1970 / 86400)];
    NSInteger n = [[ud stringForKey:@"skytok.trailDay"] isEqualToString:day] ? [ud integerForKey:@"skytok.trailCount"] : 0;
    // 2.1.126 (owner 10.12: «зависание в ЛС не пофикшено»; nothing came from his 2.1.125: four reports of the morning had
    // used the day's three): 12 a day, and a full day says so in the log
    if (n >= 12) { CLDLog(@"reports: the last run was closed while open (%@), but 12 reports went today already", [why componentsJoinedByString:@", "]); return; }
    [ud setObject:day forKey:@"skytok.trailDay"];
    [ud setInteger:n + 1 forKey:@"skytok.trailCount"];
    CLDLog(@"reports: the last run was closed while open (%@) — its trail goes", [why componentsJoinedByString:@", "]);
    CLDSendReport(@"hang", [NSString stringWithFormat:@"previous run closed while open (%@) — its last seconds:\n%@",
                            [why componentsJoinedByString:@", "], t]);
}
static void CLDTrailStart(void) {
    gTrail = [NSMutableArray array];
    static CLDTrailTicker *ticker;
    ticker = [CLDTrailTicker new];
    CADisplayLink *dl = [CADisplayLink displayLinkWithTarget:ticker selector:@selector(tick:)];
    dl.preferredFramesPerSecond = 30;
    [dl addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    [nc addObserverForName:UIKeyboardDidShowNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *x) {
        gTrailKeyboard = YES; gTrailKeyboardH = [x.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue].size.height;
    }];
    [nc addObserverForName:UIKeyboardDidHideNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *x) {
        gTrailKeyboard = NO; gTrailKeyboardH = 0;
    }];
    [nc addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *x) {
        if (![gTrailState isEqualToString:@"relaunch"]) { gTrailState = @"background"; CLDTrailWrite(); }
    }];
    [nc addObserverForName:UIApplicationWillEnterForegroundNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *x) {
        gTrailState = @"open"; [gTrail removeAllObjects];
        gTrailLastFrame = 0; gTrailMaxGap = 0; gTrailFrames = 0; gTrailResumed = 2;
    }];
    static NSDateFormatter *clock;
    clock = [NSDateFormatter new];
    clock.dateFormat = @"HH:mm:ss";
    // 2.1.120: the trail's second runs in every common mode (it stopped with the freeze it was there to see) and says which
    // mode the run loop is in; the default mode's own heartbeat is beside it
    NSTimer *beat = [NSTimer timerWithTimeInterval:0.5 repeats:YES block:^(__unused NSTimer *x) { gDefBeat = CACurrentMediaTime(); }];
    beat.tolerance = 0.1;
    [NSRunLoop.mainRunLoop addTimer:beat forMode:NSDefaultRunLoopMode];
    gDefBeat = CACurrentMediaTime();
    NSTimer *ti = [NSTimer timerWithTimeInterval:1 repeats:YES block:^(__unused NSTimer *x) {
        UIApplication *app = UIApplication.sharedApplication;
        UIApplicationState st = app.applicationState;
        if (st == UIApplicationStateBackground) { gTrailFrames = 0; gTrailTaps = 0; gTrailMaxGap = 0; return; }
        gTrailFR = nil;
        [app sendAction:@selector(cld_trailFocus:) to:nil from:nil forEvent:nil];
        UIResponder *fr = gTrailFR;
        // 15.12 (owner: «крашится при перелистывании видео», no crash report): a run the system kills (memory or the
        // watchdog) leaves nothing a tweak can catch, so the trail says how far the memory limit was each second ("free"),
        // and how hot the phone is ("heat" 0–3): the last rows tell a memory kill from the others.
        // 18.12 (owner: «зависает в ЛС при попытке написать», frames stay at 30): the focused field's text length each
        // second — a trail where taps come and the length stays put means the letters never reach the field
        long txt = -1;
        @try {
            if ([fr isKindOfClass:UITextView.class]) txt = (long)((UITextView *)fr).text.length;
            else if ([fr isKindOfClass:UITextField.class]) txt = (long)((UITextField *)fr).text.length;
        } @catch (__unused NSException *e) {}
        NSString *screen = CLDTopScreen();
        CLDRunScreen(screen.UTF8String);
        NSString *row = [NSString stringWithFormat:@"%@ %@ fps %d gap %.0f taps %d focus %@ txt %ld kb %.0f screen %@ mb %.0f free %.0f heat %ld loop %@ beat %.1f",
                         [clock stringFromDate:NSDate.date], st != UIApplicationStateActive ? @"inactive" : gTrailResumed > 0 ? @"resumed" : @"active",
                         gTrailFrames, gTrailMaxGap * 1000, gTrailTaps, fr ? NSStringFromClass(fr.class) : @"-", txt,
                         gTrailKeyboard ? gTrailKeyboardH : 0, screen, CLDFootprintMB(),
                         (double)os_proc_available_memory() / 1048576.0, (long)NSProcessInfo.processInfo.thermalState,
                         CLDRunLoopModeName(), CACurrentMediaTime() - gDefBeat];
        gTrailFrames = 0; gTrailTaps = 0; gTrailMaxGap = 0;
        [gTrail addObject:row];
        if (gTrail.count > 60) [gTrail removeObjectsInRange:NSMakeRange(0, gTrail.count - 60)];
        if (gTrailResumed > 0 && st == UIApplicationStateActive) gTrailResumed--;
        NSString *ends = [(gTrail.count > 12 ? [gTrail subarrayWithRange:NSMakeRange(gTrail.count - 12, 12)] : gTrail) componentsJoinedByString:@"\n"];
        os_unfair_lock_lock(&gHangInfoLock);
        gHangTrail = ends;
        os_unfair_lock_unlock(&gHangInfoLock);
        static int n;
        // 22.12 (server, 2.1.175 «closed while open (frames, gap, taps)» whose log ends «relaunch: leaving to the Home
        // screen, then exit»): the tick turned the restart's mark back into «inactive» and the restart went as a freeze
        if ([gTrailState isEqualToString:@"relaunch"]) return;
        if (++n % 3 == 0) { gTrailState = st == UIApplicationStateActive ? @"open" : @"inactive"; CLDTrailWrite(); }
    }];
    ti.tolerance = 0.2;
    [NSRunLoop.mainRunLoop addTimer:ti forMode:NSRunLoopCommonModes];
}

// 22.12 (owner: «все также зависает»): the system measures freezes itself and keeps their stacks even when the app had to be
// closed; it hands them over (MetricKit, iOS 15: soon after, at the latest on the next launches). They go the same way as ours,
// under the same switch: binary names and offsets, durations, versions.
static NSString *CLDSystemStack(MXCallStackTree *tree) {
    NSDictionary *j = tree ? [NSJSONSerialization JSONObjectWithData:[tree JSONRepresentation] options:0 error:nil] : nil;
    NSArray *stacks = [j isKindOfClass:NSDictionary.class] ? j[@"callStacks"] : nil;
    if (![stacks isKindOfClass:NSArray.class] || !stacks.count) return @"(no stack)";
    NSDictionary *pick = stacks.firstObject;
    for (NSDictionary *st in stacks) if ([st isKindOfClass:NSDictionary.class] && [st[@"threadAttributed"] boolValue]) { pick = st; break; }
    NSMutableString *out = [NSMutableString string];
    NSArray *level = [pick isKindOfClass:NSDictionary.class] ? pick[@"callStackRootFrames"] : nil;
    for (int n = 0; n < 90 && [level isKindOfClass:NSArray.class] && level.count; n++) {
        NSDictionary *f = nil;   // the branch seen in most samples
        for (NSDictionary *x in level)
            if ([x isKindOfClass:NSDictionary.class] && (!f || [x[@"sampleCount"] integerValue] > [f[@"sampleCount"] integerValue])) f = x;
        if (!f) break;
        [out appendFormat:@"%@ +0x%llx\n", f[@"binaryName"] ?: @"?", [f[@"offsetIntoBinaryTextSegment"] unsignedLongLongValue]];
        level = f[@"subFrames"];
    }
    return out;
}
// 24.12 (Saved 337250, 337251: the card «SkyTok закрылся из-за ошибки» came with no crash): the system hands the app the
// crashes of its extensions too. Half of the 2.4 reports were TikTok's notification service, a separate process the mod is
// not in (its download handler throws in a re-signed app). Such a report has the extension's own binary in the stack.
static NSString *CLDExtensionIn(NSString *stack) {
    static NSArray<NSString *> *names;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableSet *all = [NSMutableSet setWithObjects:@"AwemeNotificationService", @"AwemeShareExtension", @"AwemeBroadcastExtension", @"AWEVideoWidget", @"WalletAuthExtension", nil];
        for (NSString *dir in @[@"PlugIns", @"Extensions"])
            for (NSString *f in [NSFileManager.defaultManager contentsOfDirectoryAtPath:[NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:dir] error:nil])
                if ([f hasSuffix:@".appex"]) [all addObject:f.stringByDeletingPathExtension];
        names = all.allObjects;
    });
    for (NSString *n in names) if ([stack containsString:[n stringByAppendingString:@" +0x"]]) return n;
    return nil;
}
@interface CLDSystemReports : NSObject <MXMetricManagerSubscriber>
@end
@implementation CLDSystemReports
- (void)didReceiveMetricPayloads:(__unused NSArray<MXMetricPayload *> *)payloads {}
- (void)didReceiveDiagnosticPayloads:(NSArray<MXDiagnosticPayload *> *)payloads {
    NSMutableArray<MXHangDiagnostic *> *hangs = [NSMutableArray array];
    NSMutableArray<MXCrashDiagnostic *> *crashes = [NSMutableArray array];
    for (MXDiagnosticPayload *p in payloads) {
        if (p.hangDiagnostics) [hangs addObjectsFromArray:p.hangDiagnostics];
        if (p.crashDiagnostics) [crashes addObjectsFromArray:p.crashDiagnostics];
    }
    double (^secs)(MXHangDiagnostic *) = ^double(MXHangDiagnostic *h) { return [h.hangDuration measurementByConvertingToUnit:NSUnitDuration.seconds].doubleValue; };
    [hangs sortUsingComparator:^NSComparisonResult(MXHangDiagnostic *a, MXHangDiagnostic *b) { return [@(secs(b)) compare:@(secs(a))]; }];
    dispatch_async(dispatch_get_main_queue(), ^{
        CLDLog(@"reports: the system handed over %lu freeze(s), %lu crash(es)", (unsigned long)hangs.count, (unsigned long)crashes.count);
        NSUInteger n = 0;
        for (MXHangDiagnostic *h in hangs) {   // the longest first
            if (n++ >= 3 || secs(h) < 0.7) break;
            CLDSendReport(@"hang", [NSString stringWithFormat:@"system: %.1f s without an answer (TikTok %@, %@)\n%@", secs(h), h.applicationVersion,
                                    h.metaData.osVersion, CLDSystemStack(h.callStackTree)]);
        }
        n = 0;
        // 2.1.186: a crash the system saw and we did not is a crash like the others, its file goes into the queue (the signal 9
        // is a closing, by the system or by hand: told quietly). One we have written down ourselves is only a second look at it.
        NSString *mine = nil;
        for (NSString *m in @[@"", @"yes", @"sent", @"skip"])
            for (NSString *f in CLDCrashNames(m))
                if (![f containsString:@"-system"] && [f substringFromIndex:6].doubleValue > NSDate.date.timeIntervalSince1970 - 86400) mine = mine ?: f;
        const CLDRun *before = CLDRunBefore();
        BOOL sameBuild = before && before->build == CLD_BUILD;
        BOOL queued = NO;
        for (MXCrashDiagnostic *c in crashes) {
            NSString *stack = CLDSystemStack(c.callStackTree), *other = CLDExtensionIn(stack);
            if (other) { CLDLog(@"reports: a crash of %@, a process of its own, is not TikTok's", other); continue; }
            if (n++ >= 2) break;
            // 24.12: the addresses belong to the build that ran then. Reports from 2.4 carried the crashes of 2.4.1 and read as its own.
            NSString *t = [NSString stringWithFormat:@"system: signal %@, exception %@ code %@, %@ (TikTok %@, %@, the run before was build %d)\n%@", c.signal, c.exceptionType,
                           c.exceptionCode, c.terminationReason ?: @"no reason given", c.applicationVersion, c.metaData.osVersion, before ? (int)before->build : 0, stack];
            if (mine || !sameBuild || c.signal.intValue == SIGKILL) { CLDSendReport(@"crash", t); continue; }
            NSString *file = CLDCrashPath([NSString stringWithFormat:@"crash-%.0f-system%lu.txt", NSDate.date.timeIntervalSince1970, (unsigned long)n]);
            [NSFileManager.defaultManager createDirectoryAtPath:CLDCrashQueueDir() withIntermediateDirectories:YES attributes:nil error:nil];
            queued |= [t writeToFile:file atomically:YES encoding:NSUTF8StringEncoding error:nil];
        }
        if (queued) CLDCrashQueueRun();
    });
}
@end

// 22.12: a layout that never settled was cut (CLDLayoutGuard.m): the screen answers again, and what kept it going goes to the
// log and, with automatic reports on, to the server
static void CLDLayoutLoopCut(int passes, double seconds) {
    static int told, sent;
    if (told >= 4) return;
    told++;
    NSString *who = CLDLayoutGuardText(CLDPlaceName) ?: @"(nothing counted)";
    dispatch_async(dispatch_get_main_queue(), ^{
        NSString *head = [NSString stringWithFormat:@"layout loop cut after %d passes, %.1f s, on %@", passes, seconds, CLDTopScreen()];
        CLDLog(@"%@\n%@", head, who.length > 1500 ? [who substringToIndex:1500] : who);
        if (sent++ < 2 && CLDAutoReportsOn()) CLDSendReport(@"hang", [NSString stringWithFormat:@"%@\n%@", head, who]);
    });
}

static void CLDListenToSystem(void) {
    static CLDSystemReports *fromSystem;   // the manager keeps its subscribers weakly
    fromSystem = [CLDSystemReports new];
    [MXMetricManager.sharedManager addSubscriber:fromSystem];
}
__attribute__((constructor)) static void CLDAutoReportInit(void) {
    if (CLDModDisabled()) {
        // 2.1.186: a safe start does nothing of the mod but this: the crash leaves the phone and the card says what happened
        if (CLDSafeOnly()) dispatch_async(dispatch_get_main_queue(), ^{ CLDListenToSystem(); CLDCrashQueueRun(); });
        return;
    }
    if (NSThread.isMainThread) gMainThread = mach_thread_self();
    dispatch_async(dispatch_get_main_queue(), ^{   // 2.1.89: the first run-loop turn (was 3 s later)
        CLDRefreshHangInfo();
        NSTimer *ti = [NSTimer scheduledTimerWithTimeInterval:5 repeats:YES block:^(__unused NSTimer *x) { CLDRefreshHangInfo(); }];   // the screen on top stays fresh
        ti.tolerance = 1;
        // 2.1.55 (owner: «найди точную причину зависаний»): the watchdog runs always and keeps the frozen stacks on the
        // phone (they go into «Отчёт для разработчика»); only sending waits for the user's yes.
        CLDLayoutGuardOnCut = CLDLayoutLoopCut;
        CLDLayoutGuardPrepare();
        CLDWatchdog();
        if (CLDAutoReportsOn()) CLDTrailCheckPrevious();   // 2.1.117: before this run writes its own
        CLDTrailStart();
        CLDListenToSystem();
        for (NSString *n in @[UIApplicationDidBecomeActiveNotification, UIApplicationWillResignActiveNotification])
            [NSNotificationCenter.defaultCenter addObserverForName:n object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *x) {
                gAppActive = [x.name isEqualToString:UIApplicationDidBecomeActiveNotification];
                gDefBeat = CACurrentMediaTime();   // 2.1.120: time away is not a held run loop
            }];
        CLDCrashQueueRun();
        if (!CLDAutoReportsOn()) return;
        CLDSendOldHangs();
        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidReceiveMemoryWarningNotification object:nil
                                                         queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) {
            static double last;
            if (CACurrentMediaTime() - last < 600) return;
            last = CACurrentMediaTime();
            CLDSendReport(@"memory", [NSString stringWithFormat:@"memory warning at %.0f MB on %@", CLDFootprintMB(), CLDTopScreen()]);
        }];
    });
}

// 19.12, 2.1.168 (owner: «каким образом отчёт я отправлю, если всё зависает полностью, автоотправка не работает видимо»): a
// screen that takes no touch cannot reach «Сообщить о баге». Two screenshots within 12 s (CLDTouchWatch.x) send at once
// what is in front (windows, the views and gestures under the last tap), the last 20 seconds of the trail, the threads that
// wait and every thread's stack, then the log — as a freeze, even with automatic reports off (the user asked for it this
// way). Nothing of the screenshots themselves is read or sent. Once a minute at most.
void CLDAutoReportSOS(NSString *text) {
    static double last;
    double now = CACurrentMediaTime();
    if (now - last < 60) return;
    last = now;
    NSMutableString *t = [NSMutableString stringWithString:text ?: @""];
    NSArray *tr = gTrail.count > 20 ? [gTrail subarrayWithRange:NSMakeRange(gTrail.count - 20, 20)] : gTrail;
    if (tr.count) [t appendFormat:@"\n-- trail --\n%@", [tr componentsJoinedByString:@"\n"]];
    NSString *waits = nil, *all = nil;
    @try { waits = CLDSampleWaiting(); } @catch (__unused NSException *e) {}
    @try { all = CLDSampleAllRaw(); } @catch (__unused NSException *e) {}
    if (waits.length) [t appendFormat:@"\n-- threads waiting --\n%@", waits];
    if (all.length) [t appendFormat:@"\n-- all threads --\n%@", all.length > 18000 ? [all substringToIndex:18000] : all];
    BOOL was = gSendAsked;
    gSendAsked = YES;
    CLDSendReport(@"hang", t);
    gSendAsked = was;
    CLDLog(@"reports: SOS (two screenshots) — freeze report sent");
}
