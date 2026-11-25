// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// Badges of MargyT (another TikTok mod, by narezany — https://git.narez.xyz/narezany/MargyT) shown in SkyTok.
//
// 0.98 (owner: «добавь отображение бейджей с другого тик ток мода … чтобы он оттуда смотрел, у кого какие значки, и
// отображал их у них в профиле»). MargyT keeps who has which badge on its own server:
//   GET https://margy.narez.xyz/api/badges  → {"badges": [{id, users:[uid…], image:"x.png?v=…", colour:"RRGGBB",
//                                                         title, title_ru, title_uk, text, text_ru, text_uk}, …], …}
//   GET https://margy.narez.xyz/api/icon/<image>  → the badge picture (PNG)
// The list is read at launch and every 10 minutes and cached on disk, so the badges are there offline too. Pictures
// go through SkyTok's own badge picture cache (CLDBadgeImage). A badge with a «colour» has its picture painted in
// that colour, the way MargyT draws it. Nothing of MargyT (code, pictures) is copied into SkyTok — everything is
// loaded from MargyT's server at runtime, and the badge says it is MargyT's.
#import <UIKit/UIKit.h>
#import "CLDRegistry.h"
#import "CLDSettings.h"
#import "CLDLogger.h"
#import "CLDLoc.h"

static NSString * const kMargyList = @"https://margy.narez.xyz/api/badges";
static NSString * const kMargyIcon = @"https://margy.narez.xyz/api/icon/";
static NSDictionary<NSString *, NSArray<NSDictionary *> *> *gByUID;   // uid → MargyT badge entries
// 2.1.7 (owner: «отображение бейджей и градиентов ника по правилам, как у MargyT»): the list also carries
// "gradients": {uid: ["RRGGBB", …]} — MargyT's nick colours, two to five stops. They colour the nick of a person who
// has no colour of their own in SkyTok (SkyTok's own colour always wins), drawn the way SkyTok draws gradients.
static NSDictionary<NSString *, NSArray<NSNumber *> *> *gGradByUID;
static NSData *gLastData;

static NSString *CLDMargyCacheFile(void) {
    NSString *dir = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject
                     stringByAppendingPathComponent:@"skytok-badges"];
    [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return [dir stringByAppendingPathComponent:@"margyt-badges.json"];
}

// 2.1.6 (owner: «убери переключатель «значки МаргиТ», он должен быть всегда включён»).
static BOOL CLDMargyOn(void) { return YES; }

// The list → uid index. NO when the data is not MargyT's list.
static BOOL CLDMargyIndex(NSData *data) {
    id j = data.length ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    NSArray *list = [j isKindOfClass:NSDictionary.class] ? j[@"badges"] : nil;
    if (![list isKindOfClass:NSArray.class]) return NO;
    NSMutableDictionary<NSString *, NSMutableArray *> *by = [NSMutableDictionary dictionary];
    for (NSDictionary *b in list) {
        if (![b isKindOfClass:NSDictionary.class] || ![b[@"id"] isKindOfClass:NSString.class]) continue;
        NSArray *users = [b[@"users"] isKindOfClass:NSArray.class] ? b[@"users"] : @[];
        for (id u in users) {
            NSString *uid = [u isKindOfClass:NSString.class] ? u : [u isKindOfClass:NSNumber.class] ? [u stringValue] : nil;
            if (uid.length < 5 || uid.length > 25) continue;
            if (!by[uid]) by[uid] = [NSMutableArray array];
            [by[uid] addObject:b];
        }
    }
    gByUID = by;
    NSMutableDictionary<NSString *, NSArray<NSNumber *> *> *grads = [NSMutableDictionary dictionary];
    NSDictionary *gj = [j[@"gradients"] isKindOfClass:NSDictionary.class] ? j[@"gradients"] : nil;
    for (id k in gj) {
        NSString *uid = [k isKindOfClass:NSString.class] ? k : nil;
        NSArray *stops = [gj[k] isKindOfClass:NSArray.class] ? gj[k] : nil;
        if (uid.length < 5 || uid.length > 25 || stops.count < 1 || stops.count > 8) continue;
        NSMutableArray<NSNumber *> *hex = [NSMutableArray array];
        for (id c in stops) {
            if (![c isKindOfClass:NSString.class]) continue;
            NSString *h = [(NSString *)c stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"# "]];
            unsigned x = 0;
            if (h.length == 6 && [[NSScanner scannerWithString:h] scanHexInt:&x]) [hex addObject:@(x)];
        }
        if (hex.count) grads[uid] = hex;
    }
    gGradByUID = grads;
    return YES;
}

static void CLDMargyLoadCache(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSData *d = [NSData dataWithContentsOfFile:CLDMargyCacheFile()];
        if (d && CLDMargyIndex(d)) gLastData = d;
    });
}

static void CLDMargyRefresh(void) {
    if (!CLDMargyOn()) return;
    NSURLRequest *req = [NSURLRequest requestWithURL:[NSURL URLWithString:kMargyList]
                                         cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:20];
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        NSInteger code = [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 0;
        if (code != 200 || !d.length || d.length > 4 * 1024 * 1024) {
            static int logged;
            if (logged++ < 3) CLDLog(@"margyt: list not loaded (%ld %@)", (long)code, e.localizedDescription ?: @"");
            return;
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if ([d isEqualToData:gLastData]) return;   // nothing new
            if (!CLDMargyIndex(d)) { CLDLog(@"margyt: unexpected answer, ignored"); return; }
            gLastData = d;
            [d writeToFile:CLDMargyCacheFile() atomically:YES];
            CLDLog(@"margyt: %lu accounts with badges", (unsigned long)gByUID.count);
            // Names on screen and badge rows look again (CLDBadgeHook sweeps on this).
            [NSNotificationCenter.defaultCenter postNotificationName:CLDRegistryNamesChangedNotification object:nil];
        });
    }] resume];
}

// A field in the phone's language: title_ru / title_uk, else the plain one.
static NSString *CLDMargyText(NSDictionary *b, NSString *field) {
    NSString *lang = [NSLocale.preferredLanguages.firstObject.lowercaseString substringToIndex:MIN((NSUInteger)2, NSLocale.preferredLanguages.firstObject.length)];
    for (NSString *k in @[[NSString stringWithFormat:@"%@_%@", field, lang ?: @""], field]) {
        id v = b[k];
        if ([v isKindOfClass:NSString.class] && [v length]) return v;
    }
    return nil;
}

static BOOL CLDMargyHex(id v, uint32_t *out) {
    if (![v isKindOfClass:NSString.class]) return NO;
    NSString *s = [(NSString *)v stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"# "]];
    if (s.length != 6) return NO;
    unsigned x = 0;
    if (![[NSScanner scannerWithString:s] scanHexInt:&x]) return NO;
    *out = x;
    return YES;
}

BOOL CLDMargyHas(NSString *uid) {
    if (!uid.length || !CLDMargyOn()) return NO;
    CLDMargyLoadCache();
    return gByUID[uid].count > 0 || gGradByUID[uid].count > 0;
}

NSArray<NSNumber *> *CLDMargyGradient(NSString *uid) {
    if (!uid.length || !CLDMargyOn()) return nil;
    CLDMargyLoadCache();
    return gGradByUID[uid];
}

NSArray<CLDBadgeDef *> *CLDMargyDefs(NSString *uid) {
    if (!CLDMargyHas(uid) || !gByUID[uid].count) return @[];
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *b in gByUID[uid]) {
        CLDBadgeDef *d = [CLDBadgeDef new];
        d.bid = [@"mg:" stringByAppendingString:b[@"id"]];
        d.title = CLDMargyText(b, @"title") ?: @"MargyT";
        NSString *text = CLDMargyText(b, @"text");
        d.desc = text.length ? text : CLDL(@"Значок мода MargyT — показывается из его списка.");
        d.symbol = @"seal.fill";
        d.external = YES;
        uint32_t hex = 0;
        if (CLDMargyHex(b[@"colour"], &hex)) { d.hasTint = YES; d.tintHex = hex; d.c1 = hex; d.c2 = hex; }
        else { d.c1 = 0x8DD1B0; d.c2 = 0x5FA88A; }   // MargyT's own green when a badge has no colour
        NSString *img = [b[@"image"] isKindOfClass:NSString.class] ? b[@"image"] : nil;
        // Paths only (no «..», no scheme): what MargyT's list names, under its icon address.
        if (img.length && img.length < 120 && ![img containsString:@".."] && ![img containsString:@"://"])
            d.imageURL = [kMargyIcon stringByAppendingString:[img stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLQueryAllowedCharacterSet] ?: img];
        [out addObject:d];
    }
    return out;
}

BOOL CLDModDisabled(void);
__attribute__((constructor)) static void CLDMargyInit(void) {
    if (CLDModDisabled()) return;   // 2.1.1 version gate
    dispatch_async(dispatch_get_main_queue(), ^{
        CLDMargyLoadCache();
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ CLDMargyRefresh(); });
        [NSTimer scheduledTimerWithTimeInterval:600 repeats:YES block:^(__unused NSTimer *t) {
            if (UIApplication.sharedApplication.applicationState == UIApplicationStateActive) CLDMargyRefresh();
        }];
        [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(__unused NSNotification *n) {
            static BOOL was = YES;
            BOOL on = CLDMargyOn();
            if (on && !was) CLDMargyRefresh();
            was = on;
        }];
    });
}
