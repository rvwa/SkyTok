// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// Badges of another TikTok mod shown in SkyTok (its public badge list, read at runtime).
//
// 0.98 (owner: «добавь отображение бейджей с другого тик ток мода … чтобы он оттуда смотрел, у кого какие значки, и
// отображал их у них в профиле»). the reference keeps who has which badge on its own server:
//   GET https://margy.narez.xyz/api/badges  → {"badges": [{id, users:[uid…], image:"x.png?v=…", colour:"RRGGBB",
//                                                         title, title_ru, title_uk, text, text_ru, text_uk}, …], …}
//   GET https://margy.narez.xyz/api/icon/<image>  → the badge picture (PNG)
// The list is read at launch and every 10 minutes and cached on disk, so the badges are there offline too.
// 23.12: 562 of 753 phones got the answer's head and not its end: the list is 975 KB and its server hands it out at a few
// KB a second. SkyTok's server keeps a whole copy, only what is read here, packed (server/vps/peer-badges.mjs); the
// phone asks for that one first, with the SHA-256 of the list it has (the copy's ETag), so an unchanged list costs one
// empty 304. While that server could not read the worn gifts whole (764 KB of the list), its copy has the badges alone and
// says so ("missing": ["gifts"]): the gifts this phone read before stay, and the list's own server is asked as well.
// Pictures go through SkyTok's own badge picture cache (CLDBadgeImage). A badge with a «colour» has its picture painted in
// that colour, the way the reference draws it. Nothing of the reference (code, pictures) is copied into SkyTok — everything is
// loaded from the reference's server at runtime, and the badge says it is the reference's.
#import <UIKit/UIKit.h>
#import <CommonCrypto/CommonDigest.h>
#import "CLDRegistry.h"
#import "CLDSettings.h"
#import "CLDLogger.h"
#import "CLDLoc.h"

static NSString * const kPeerCopy = @"https://skytok.site/peer-badges.json?some=1";
static NSString * const kPeerList = @"https://margy.narez.xyz/api/badges";
static NSString * const kPeerIcon = @"https://margy.narez.xyz/api/icon/";
static NSDictionary<NSString *, NSArray<NSDictionary *> *> *gByUID;   // uid → the reference badge entries
// 2.1.7 (owner: «отображение бейджей и градиентов ника по правилам, как у эталон»): the list also carries
// "gradients": {uid: ["RRGGBB", …]} — the reference's nick colours, two to five stops. They colour the nick of a person who
// has no colour of their own in SkyTok (SkyTok's own colour always wins), drawn the way SkyTok draws gradients.
static NSDictionary<NSString *, NSArray<NSNumber *> *> *gGradByUID;
static NSData *gLastData;

static NSString *CLDPeerCacheFile(void) {
    NSString *dir = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject
                     stringByAppendingPathComponent:@"skytok-badges"];
    [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return [dir stringByAppendingPathComponent:@"peer-badges.json"];
}

// 2.1.6 (owner: «убери переключатель «значки эталон», он должен быть всегда включён»).
static BOOL CLDPeerOn(void) { return YES; }

// The list → uid index. NO when the data is not the reference's list.
static BOOL CLDPeerIndex(NSData *data) {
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

static void CLDPeerLoadCache(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSData *d = [NSData dataWithContentsOfFile:CLDPeerCacheFile()];
        if (d && CLDPeerIndex(d)) gLastData = d;
    });
}

static NSString *CLDPeerTag(NSData *d) {
    unsigned char h[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(d.bytes, (CC_LONG)d.length, h);
    NSMutableString *t = [NSMutableString stringWithString:@"\""];
    for (int i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) [t appendFormat:@"%02x", h[i]];
    [t appendString:@"\""];
    return t;
}

// The copy without the gifts → a whole list with the gifts of the last one (ids «gift_…»).
static NSData *CLDPeerWithGifts(NSDictionary *part) {
    NSDictionary *last = gLastData.length ? [NSJSONSerialization JSONObjectWithData:gLastData options:0 error:nil] : nil;
    NSArray *old = [last isKindOfClass:NSDictionary.class] && [last[@"badges"] isKindOfClass:NSArray.class] ? last[@"badges"] : @[];
    NSMutableArray *all = [part[@"badges"] mutableCopy];
    for (NSDictionary *b in old)
        if ([b isKindOfClass:NSDictionary.class] && [b[@"id"] isKindOfClass:NSString.class] && [b[@"id"] hasPrefix:@"gift_"]) [all addObject:b];
    NSDictionary *grads = [part[@"gradients"] isKindOfClass:NSDictionary.class] ? part[@"gradients"] : @{};
    return [NSJSONSerialization dataWithJSONObject:@{ @"badges": all, @"gradients": grads } options:0 error:nil];
}

static NSString *gCopyTag;      // the ETag of the copy this phone has; nil: the SHA-256 of what is on the disk
static BOOL gCopyNoGifts;       // that copy had no gifts
static CFAbsoluteTime gOwnAt;   // when the list's own server was last asked because of that: once an hour is enough
static BOOL gPeerBusy;   // main thread: one reading at a time, the list's own server can take minutes

static void CLDPeerFetch(BOOL copy) {
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:copy ? kPeerCopy : kPeerList]
                                                       cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:20];
    if (copy && gLastData.length) [req setValue:gCopyTag ?: CLDPeerTag(gLastData) forHTTPHeaderField:@"If-None-Match"];
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        NSInteger code = [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 0;
        dispatch_async(dispatch_get_main_queue(), ^{
            BOOL whole = !e && code == 200 && d.length && d.length <= 4 * 1024 * 1024;
            // done with this address; for the gifts the list's own server is asked too
            void (^end)(void) = ^{
                CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
                if (copy && gCopyNoGifts && (!gOwnAt || now - gOwnAt > 3600)) { gOwnAt = now; CLDPeerFetch(NO); }
                else gPeerBusy = NO;
            };
            if (copy && !e && code == 304) { end(); return; }
            NSData *list = d;
            if (copy && whole) {
                id j = [NSJSONSerialization JSONObjectWithData:d options:0 error:nil];
                BOOL good = [j isKindOfClass:NSDictionary.class] && [j[@"badges"] isKindOfClass:NSArray.class];
                NSArray *missing = good ? j[@"missing"] : nil;
                BOOL noGifts = [missing isKindOfClass:NSArray.class] && missing.count;
                if (noGifts) list = CLDPeerWithGifts(j);
                if (good) { gCopyNoGifts = noGifts; gCopyTag = [(NSHTTPURLResponse *)r valueForHTTPHeaderField:@"ETag"]; }
            }
            if (whole && [list isEqualToData:gLastData]) { end(); return; }   // nothing new
            if (whole && CLDPeerIndex(list)) {
                gLastData = list;
                [list writeToFile:CLDPeerCacheFile() atomically:YES];
                CLDLog(@"peer badges: %lu accounts with badges%@", (unsigned long)gByUID.count,
                       !copy ? @" (from the list's own server)" : gCopyNoGifts ? @" (our copy, no new gifts in it)" : @"");
                // Names on screen and badge rows look again (CLDBadgeHook sweeps on this).
                [NSNotificationCenter.defaultCenter postNotificationName:CLDRegistryNamesChangedNotification object:nil];
                end();
                return;
            }
            static int logged;
            if (logged++ < 6) CLDLog(@"peer badges: %@ not loaded (%ld %@)", copy ? @"our copy" : @"list", (long)code,
                                     e.localizedDescription ?: (whole ? @"unexpected answer" : @""));
            if (copy) CLDPeerFetch(NO);
            else gPeerBusy = NO;
        });
    }] resume];
}

static void CLDPeerRefresh(void) {   // main thread
    if (!CLDPeerOn() || gPeerBusy) return;
    gPeerBusy = YES;
    CLDPeerFetch(YES);
}

// A field in the phone's language: title_ru / title_uk, else the plain one.
static NSString *CLDPeerText(NSDictionary *b, NSString *field) {
    NSString *lang = [NSLocale.preferredLanguages.firstObject.lowercaseString substringToIndex:MIN((NSUInteger)2, NSLocale.preferredLanguages.firstObject.length)];
    for (NSString *k in @[[NSString stringWithFormat:@"%@_%@", field, lang ?: @""], field]) {
        id v = b[k];
        if ([v isKindOfClass:NSString.class] && [v length]) return v;
    }
    return nil;
}

static BOOL CLDPeerHex(id v, uint32_t *out) {
    if (![v isKindOfClass:NSString.class]) return NO;
    NSString *s = [(NSString *)v stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"# "]];
    if (s.length != 6) return NO;
    unsigned x = 0;
    if (![[NSScanner scannerWithString:s] scanHexInt:&x]) return NO;
    *out = x;
    return YES;
}

BOOL CLDPeerHas(NSString *uid) {
    if (!uid.length || !CLDPeerOn()) return NO;
    CLDPeerLoadCache();
    return gByUID[uid].count > 0 || gGradByUID[uid].count > 0;
}

NSArray<NSNumber *> *CLDPeerGradient(NSString *uid) {
    if (!uid.length || !CLDPeerOn()) return nil;
    CLDPeerLoadCache();
    return gGradByUID[uid];
}

NSArray<CLDBadgeDef *> *CLDPeerDefs(NSString *uid) {
    if (!CLDPeerHas(uid) || !gByUID[uid].count) return @[];
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *b in gByUID[uid]) {
        CLDBadgeDef *d = [CLDBadgeDef new];
        d.bid = [@"mg:" stringByAppendingString:b[@"id"]];
        d.title = CLDPeerText(b, @"title") ?: CLDL(@"Значок другого мода");
        NSString *text = CLDPeerText(b, @"text");
        d.desc = text.length ? text : CLDL(@"Значок другого мода — показывается из его списка.");
        d.symbol = @"seal.fill";
        d.external = YES;
        uint32_t hex = 0;
        if (CLDPeerHex(b[@"colour"], &hex)) { d.hasTint = YES; d.tintHex = hex; d.c1 = hex; d.c2 = hex; }
        else { d.c1 = 0x8DD1B0; d.c2 = 0x5FA88A; }   // the reference's own green when a badge has no colour
        NSString *img = [b[@"image"] isKindOfClass:NSString.class] ? b[@"image"] : nil;
        // Paths only (no «..», no scheme): what the reference's list names, under its icon address.
        if (img.length && img.length < 120 && ![img containsString:@".."] && ![img containsString:@"://"])
            d.imageURL = [kPeerIcon stringByAppendingString:[img stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLQueryAllowedCharacterSet] ?: img];
        [out addObject:d];
    }
    return out;
}

BOOL CLDModDisabled(void);
__attribute__((constructor)) static void CLDPeerInit(void) {
    if (CLDModDisabled()) return;   // 2.1.1 version gate
    dispatch_async(dispatch_get_main_queue(), ^{
        CLDPeerLoadCache();
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ CLDPeerRefresh(); });
        [NSTimer scheduledTimerWithTimeInterval:600 repeats:YES block:^(__unused NSTimer *t) {
            if (UIApplication.sharedApplication.applicationState == UIApplicationStateActive) CLDPeerRefresh();
        }];
        [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(__unused NSNotification *n) {
            static BOOL was = YES;
            BOOL on = CLDPeerOn();
            if (on && !was) CLDPeerRefresh();
            was = on;
        }];
    });
}
