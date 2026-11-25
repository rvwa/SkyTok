// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDSettings.h"
#import "CLDLogger.h"
#import <os/lock.h>
#import "CLDBrandLock.h"

// Build-integrity lock (CLDIntegrity.m): features are off on a modified / unsigned build too.
BOOL CLDIntegrityOK(void);
BOOL CLDModDisabled(void);   // 2.1.1 version gate (CLDVersionGate.m): a revoked version reads every switch as off
static inline BOOL CLDGuardOK(void) { return CLDBrandOK() && CLDIntegrityOK() && !CLDModDisabled(); }

// A feature's master switch. When the brand lock is tripped (the mod was rebranded) these
// all read as off, so every cosmetic feature quietly stops. Appearance / per-device keys
// (accent, region, konata files, …) are left alone — they do nothing on their own.
static BOOL CLDFeatureKey(NSString *k) {
    return [k hasPrefix:@"feature."] || [k hasPrefix:@"fun."];
}

NSString * const CLDSettingsDidChangeNotification = @"CLDSettingsDidChangeNotification";

static NSString * const kSuite  = @"com.claudetok.ios.settings";
static NSString * const kMode   = @"cld.mode";
static NSString * const kAccent = @"cld.accent";

// Read cache (0.57 optimisation): the hooks ask for flags on every label / layer / image change,
// and each NSUserDefaults read takes a lock and searches its domains. Values are kept in memory
// and dropped on ANY defaults change in the process (our setters, other modules writing the suite
// directly, registerDefaults) — so a read never returns something stale.
static os_unfair_lock gCacheLock = OS_UNFAIR_LOCK_INIT;
static NSMutableDictionary *gCache;
static void CLDCacheClear(void) {
    os_unfair_lock_lock(&gCacheLock);
    [gCache removeAllObjects];
    os_unfair_lock_unlock(&gCacheLock);
}

@implementation CLDSettings {
    NSUserDefaults *_db;
}

+ (instancetype)shared {
    static CLDSettings *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [CLDSettings new]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) {
        _db = [[NSUserDefaults alloc] initWithSuiteName:kSuite] ?: NSUserDefaults.standardUserDefaults;
        gCache = [NSMutableDictionary dictionary];
        [NSNotificationCenter.defaultCenter addObserverForName:NSUserDefaultsDidChangeNotification object:nil queue:nil
                                                    usingBlock:^(__unused NSNotification *n) { CLDCacheClear(); }];
        NSUserDefaults *db = _db;
        for (NSString *n in @[@"UIApplicationDidEnterBackgroundNotification", @"UIApplicationWillTerminateNotification", @"UIApplicationWillResignActiveNotification"])
            [NSNotificationCenter.defaultCenter addObserverForName:n object:nil queue:nil usingBlock:^(__unused NSNotification *x) { [db synchronize]; }];
    }
    return self;
}

- (void)notifyChanged {
    CLDCacheClear();
    [NSNotificationCenter.defaultCenter postNotificationName:CLDSettingsDidChangeNotification object:self];
}

#pragma mark - Appearance

- (CLDMode)mode     { return (CLDMode)[_db integerForKey:kMode]; }
- (CLDAccent)accent {
    // Unset key → brand palette; an explicit Green (0) choice is kept.
    return [_db objectForKey:kAccent] ? (CLDAccent)[_db integerForKey:kAccent] : CLDAccentCloud;
}

- (void)setMode:(CLDMode)mode {
    [_db setInteger:mode forKey:kMode];
    [self notifyChanged];
}
- (void)setAccent:(CLDAccent)accent {
    [_db setInteger:accent forKey:kAccent];
    [self notifyChanged];
}

#pragma mark - Generic flags

// The raw stored object (NSNull = unset), through the cache.
- (id)cachedObjectForKey:(NSString *)key {
    if (!key) return nil;
    os_unfair_lock_lock(&gCacheLock);
    id v = gCache[key];
    os_unfair_lock_unlock(&gCacheLock);
    if (v) return v == NSNull.null ? nil : v;
    v = [_db objectForKey:key];
    os_unfair_lock_lock(&gCacheLock);
    if (gCache.count > 600) [gCache removeAllObjects];
    gCache[key] = v ?: NSNull.null;
    os_unfair_lock_unlock(&gCacheLock);
    return v;
}

// 2.1.16 (owner: «без рекламы, без повторов, копировать без @, репост комментариев, прочитать всё, счётчик лайков,
// переливание ников, частицы у бейджей работают всегда, убери переключатели»): these are always on, whatever was stored.
static BOOL CLDAlwaysOn(NSString *key) {
    static NSSet<NSString *> *keys;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        keys = [NSSet setWithArray:@[@"feature.hideAds", @"feed.noRepeats", @"comments.copyNoAt", @"comments.repost",
                                     @"feature.readAll", @"story.likeCount", @"nick.shimmer", @"nick.particles"]];
    });
    return key && [keys containsObject:key];
}
- (BOOL)boolForKey:(NSString *)key {
    if (CLDFeatureKey(key) && !CLDGuardOK()) return NO;
    if (CLDAlwaysOn(key)) return YES;
    id v = [self cachedObjectForKey:key];
    return [v respondsToSelector:@selector(boolValue)] ? [v boolValue] : NO;
}
- (NSInteger)integerForKey:(NSString *)key {
    id v = [self cachedObjectForKey:key];
    return [v respondsToSelector:@selector(integerValue)] ? [v integerValue] : 0;
}

- (void)setBool:(BOOL)value forKey:(NSString *)key {
    [_db setBool:value forKey:key];
    [self notifyChanged];
}
- (void)setInteger:(NSInteger)value forKey:(NSString *)key {
    [_db setInteger:value forKey:key];
    [self notifyChanged];
}

- (id)objectForKey:(NSString *)key {
    // «unset = on» features read the raw object; hand them an explicit off when locked.
    if (CLDFeatureKey(key) && !CLDGuardOK()) return @NO;
    return [self cachedObjectForKey:key];
}
- (void)setObject:(id)value forKey:(NSString *)key {
    if (value) [_db setObject:value forKey:key]; else [_db removeObjectForKey:key];
    [self notifyChanged];
}

// 2.1.6 (owner: «свой цвет интерфейса после перезапуска меняется на другой»): NSUserDefaults writes its file a little
// later; the mod's restart (exit right after a change) and a quick swipe-away could lose the last values. The suite
// is written out before every exit the mod makes and whenever TikTok leaves the screen.
- (void)flush { [_db synchronize]; }

- (void)registerDefaults:(NSDictionary<NSString *,id> *)defaults {
    [_db registerDefaults:defaults];
    CLDCacheClear();
}

#pragma mark - JSON export / import

// Ours by prefix; journals / caches / per-device state are not settings.
static BOOL CLDIsSettingKey(NSString *k) {
    static NSArray *prefixes, *skip;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        prefixes = @[@"cld.", @"app.", @"pip.", @"offline.", @"emoji.", @"links.", @"feature.", @"feed.", @"inbox.", @"stickers.", @"avatar.", @"font.", @"accent.", @"comments.", @"typing.", @"region.", @"videoMeta.", @"notices.", @"privacy.", @"flags.", @"sponsor.", @"chat.", @"video.", @"speed.", @"story.", @"vibe.",
                     @"oled.", @"motionBlur.", @"streak.", @"fun.", @"appIcon.", @"covers.", @"konata.", @"theme.", @"tabbar.", @"menu."];
        // konata.sound / konata.image name files that live only on this device.
        skip = @[@"streak.journal", @"streak.lastCheck", @"streak.state", @"streak.sent", @"streak.consent", @"streak.known",
                 @"streak.contacts", @"streak.convSent", @"streak.lastSent", @"konata.sound", @"konata.image"];
    });
    if (![k isKindOfClass:NSString.class]) return NO;
    for (NSString *s in skip) if ([k hasPrefix:s]) return NO;
    for (NSString *p in prefixes) if ([k hasPrefix:p]) return YES;
    return NO;
}

static BOOL CLDIsJSONValue(id v) {
    if ([v isKindOfClass:NSString.class] || [v isKindOfClass:NSNumber.class]) return YES;
    if ([v isKindOfClass:NSArray.class]) { for (id x in v) if (!CLDIsJSONValue(x)) return NO; return YES; }
    if ([v isKindOfClass:NSDictionary.class]) {
        for (id k in v) if (![k isKindOfClass:NSString.class] || !CLDIsJSONValue(v[k])) return NO;
        return YES;
    }
    return NO;
}

- (NSDictionary<NSString *, id> *)exportAll {
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    NSDictionary *reg = [_db volatileDomainForName:NSRegistrationDomain];
    for (NSString *k in reg) if (CLDIsSettingKey(k) && CLDIsJSONValue(reg[k])) out[k] = reg[k];
    NSDictionary *mine = [_db persistentDomainForName:kSuite];
    for (NSString *k in mine) if (CLDIsSettingKey(k) && CLDIsJSONValue(mine[k])) out[k] = mine[k];
    return out;
}

- (NSUInteger)importAll:(NSDictionary<NSString *, id> *)values {
    NSUInteger n = 0;
    for (NSString *k in values) {
        id v = values[k];
        if (!CLDIsSettingKey(k) || !CLDIsJSONValue(v)) continue;
        [_db setObject:v forKey:k];
        n++;
    }
    if (n) [self notifyChanged];
    return n;
}

@end
