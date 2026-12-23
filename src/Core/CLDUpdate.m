// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDUpdate.h"
#import "CLDLoc.h"
#import "CLDVersion.h"
#import "CLDSettings.h"
#import "CLDLogger.h"
#import "CLDSheet.h"
#import "CLDDownloader.h"

static NSString * const kFeed = @"https://skytok.site/releases.json";   // 0.91: own server (Cloudflare KV hit its daily limit)
static NSString * const kLatestKey = @"update.latest";       // newest version seen on the feed
static NSString * const kNotifiedKey = @"update.notified";   // version already announced
// 2.1.19: the release's build number (releases.json «mod_build», SkyStore 1.2.5+). The owner numbers the public
// releases on their own (after 3.0 and betas up to 3.4 the release may be 3.1), so the names cannot be compared: the
// builds can. Without the field the names are compared as before.
static NSString * const kLatestBuildKey = @"update.latestBuild";

// "v0.8.0-202611010105" → "0.8.0".
static NSString *CLDCleanVersion(NSString *tag) {
    if (![tag isKindOfClass:NSString.class]) return nil;
    if ([tag hasPrefix:@"v"]) tag = [tag substringFromIndex:1];
    return [tag componentsSeparatedByString:@"-"].firstObject;
}

NSString *CLDUpdateAvailable(void) {
    NSString *latest = [CLDSettings.shared objectForKey:kLatestKey];
    if (![latest isKindOfClass:NSString.class] || !latest.length) return nil;
    id build = [CLDSettings.shared objectForKey:kLatestBuildKey];
    if ([build respondsToSelector:@selector(integerValue)] && [build integerValue] > 0) return [build integerValue] > CLD_BUILD ? latest : nil;
    return [latest compare:CLDVersionString() options:NSNumericSearch] == NSOrderedDescending ? latest : nil;
}

static void CLDAnnounce(void) {
    NSString *v = CLDUpdateAvailable();
    if (!v || [[CLDSettings.shared objectForKey:kNotifiedKey] isEqual:v]) return;
    // 0.66: «Сообщать о новых версиях» off → no pop-up (the menu still shows the update row).
    id on = [CLDSettings.shared objectForKey:@"update.notify"];
    if (on && ![on boolValue]) return;
    UIViewController *top = [CLDDownloader topViewController];
    if (!top) return;
    [CLDSettings.shared setObject:v forKey:kNotifiedKey];
    NSString *ln = [NSUserDefaults.standardUserDefaults stringForKey:@"skytok.latestUpdateName"];
    NSString *shown = ln.length ? [NSString stringWithFormat:@"%@ · %@", v, ln] : v;   // 18.12: with the name the owner gave it
    [CLDSheet showActionsFrom:top title:[NSString stringWithFormat:CLDL(@"Вышла skytok %@"), shown]
                     subtitle:[NSString stringWithFormat:CLDL(@"У тебя %@. Обнови через SkyStore."), CLDUpdateLabel()]
                      actions:@[CLDL(@"Понятно")] symbols:@[@"arrow.down.circle"] destructive:-1 onPick:^(__unused NSInteger i) {}];
}

static void CLDUpdateCheckThen(void (^done)(BOOL, NSString *));
static void CLDUpdateCheck(void) { CLDUpdateCheckThen(nil); }
void CLDUpdateCheckNow(void (^done)(BOOL read, NSString *newer)) { CLDUpdateCheckThen(done); }
static void CLDUpdateCheckThen(void (^done)(BOOL, NSString *)) {
    NSURLRequest *req = [NSURLRequest requestWithURL:[NSURL URLWithString:kFeed]
                                         cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:15];
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        id json = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        NSDictionary *first = [json isKindOfClass:NSArray.class] ? [(NSArray *)json firstObject] : nil;
        NSString *v = [first isKindOfClass:NSDictionary.class] ? CLDCleanVersion(first[@"tag_name"]) : nil;
        if (!v.length) {
            CLDLog(@"update: feed not read (%@)", e);
            if (done) dispatch_async(dispatch_get_main_queue(), ^{ done(NO, nil); });
            return;
        }
        id mb = first[@"mod_build"];
        NSNumber *build = [mb respondsToSelector:@selector(integerValue)] && [mb integerValue] > 0 ? @([mb integerValue]) : nil;
        // 18.12: the name the owner gave this very build on promote (mod_build matches), for CLDUpdateName()
        NSString *myName = nil, *myVersion = nil;
        for (NSDictionary *x in (NSArray *)json) {
            if (![x isKindOfClass:NSDictionary.class]) continue;
            id xb = x[@"mod_build"];
            if (![xb respondsToSelector:@selector(integerValue)] || [xb integerValue] != CLD_BUILD) continue;
            if ([x[@"update_name"] isKindOfClass:NSString.class]) myName = x[@"update_name"];
            myVersion = CLDCleanVersion(x[@"tag_name"]);   // the version it was released under
            break;
        }
        NSString *latestName = [first[@"update_name"] isKindOfClass:NSString.class] ? first[@"update_name"] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
            if (myName.length) { [ud setObject:myName forKey:@"skytok.feedUpdateName"]; [ud setObject:@(CLD_BUILD) forKey:@"skytok.feedUpdateBuild"]; }
            if (myVersion.length) {
                BOOL known = [CLDReleaseVersion() isEqualToString:myVersion];
                [ud setObject:myVersion forKey:@"skytok.feedVersion"];
                [ud setObject:@(CLD_BUILD) forKey:@"skytok.feedVersionBuild"];
                if (!known) [NSNotificationCenter.defaultCenter postNotificationName:@"CLDReleaseVersionKnown" object:nil];
            }
            if (latestName.length) [ud setObject:latestName forKey:@"skytok.latestUpdateName"]; else [ud removeObjectForKey:@"skytok.latestUpdateName"];
            if (![[CLDSettings.shared objectForKey:kLatestKey] isEqual:v]) [CLDSettings.shared setObject:v forKey:kLatestKey];
            [CLDSettings.shared setObject:build forKey:kLatestBuildKey];
            CLDLog(@"update: feed %@, this build %@%@", v, CLDVersionString(), CLDUpdateAvailable() ? @" → update available" : @"");
            CLDAnnounce();
            if (done) done(YES, CLDUpdateAvailable());
        });
    }] resume];
}

void CLDUpdateStart(void) {
    static dispatch_source_t timer;
    if (timer) return;
    timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
    dispatch_source_set_timer(timer, dispatch_time(DISPATCH_TIME_NOW, 6 * NSEC_PER_SEC), 6 * 3600 * NSEC_PER_SEC, 60 * NSEC_PER_SEC);
    dispatch_source_set_event_handler(timer, ^{ CLDUpdateCheck(); });
    dispatch_resume(timer);
}
