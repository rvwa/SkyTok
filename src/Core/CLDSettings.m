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

// 2.1.79 (owner: «на одном аккаунте огоньки продлеваются, а на другом нет… и стикер на одном огонёк, на другом сердечко —
// настройки на весь TikTok»): the streak settings («feature.streak», «streak.*») belong to the TikTok account logged in.
// Each account keeps its own copy («acct.<uid>.<key>»); one it has not changed yet reads the shared value.
NSString *(^CLDSettingsAccountUID)(void);   // set by CLDRegistry
static NSString *gAcctUID;
static CFAbsoluteTime gAcctAt;
static NSString *CLDAcctKey(NSString *key) {
    if (!key || !([key hasPrefix:@"streak."] || [key isEqualToString:@"feature.streak"])) return key;
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (NSThread.isMainThread && CLDSettingsAccountUID && now - gAcctAt > 3) {
        gAcctAt = now;
        NSString *u = nil;
        @try { u = CLDSettingsAccountUID(); } @catch (__unused NSException *e) {}
        if (u.length) gAcctUID = u;
    }
    return gAcctUID.length ? [NSString stringWithFormat:@"acct.%@.%@", gAcctUID, key] : key;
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

// 2.1.40 «Режим производительности» (perf.mode; owner: «мод вырубает тяжёлые анимации и всё, что сильно влияет на
// производительность, при этом остаются лёгкие и красивые анимации»). While it is on, the heavy effects read as off, and
// what the user chose for them stays stored (the menu shows it, and it is back as soon as the mode is off):
// motion blur, motion cues, zero gravity, fake lags, Konata, the adaptive interface, the ambient glow, the flowing nicks
// and their particles, the feed's scroll effects. The glass bar drops its bent rim and the bent lens (CLDM3Hook.x).
static volatile int gPerf = -1;   // -1: not read since the last change
// 2.1.48 (owner: «у некоторых ни одна функция из «Смифно» не работает … режим производительности не должен вырубать функции,
// он должен оптимизировать их и уменьшать тяжёлые эффекты»): nothing reads as off any more. Each heavy module asks
// -perfMode itself and runs lighter (motion blur weaker at 30 Hz, ambient read once a second, konatas and zero gravity
// at 60 Hz, half the particles, the nick colour flow at 30 Hz).
static BOOL CLDHeavyBool(NSString *k) {
    return NO;
    static NSSet<NSString *> *keys;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        keys = [NSSet setWithArray:@[@"fun.motionBlur", @"fun.motionCues", @"fun.zeroG", @"fun.lags", @"feature.konata",
                                     @"feature.adaptiveUI", @"video.ambient", @"nick.shimmer", @"nick.particles"]];
    });
    return k && [keys containsObject:k];
}
static BOOL CLDHeavyInt(__unused NSString *k) { return NO; }

- (void)notifyChanged {
    gPerf = -1;
    CLDCacheClear();
    [NSNotificationCenter.defaultCenter postNotificationName:CLDSettingsDidChangeNotification object:self];
}

#pragma mark - Appearance

- (CLDMode)mode     { return (CLDMode)[_db integerForKey:kMode]; }
- (CLDAccent)accent {
    // Unset key → brand palette; an explicit Green (0) choice is kept.
    // 24.12: from the same memory as every other setting (this one is read for each tinted label; UserDefaults was asked twice)
    id v = [self cachedObjectForKeyRaw:kAccent];
    return [v respondsToSelector:@selector(integerValue)] ? (CLDAccent)[v integerValue] : CLDAccentCloud;
}

- (void)setMode:(CLDMode)mode {
    [_db setInteger:mode forKey:kMode];
    [self notifyChanged];
}
- (void)setAccent:(CLDAccent)accent {
    [_db setInteger:accent forKey:kAccent];
    if ([self boolForKey:@"theme.tiktok"]) [self setObject:nil forKey:@"theme.tiktok"];   // 23.12: an accent was chosen: TikTok's own pink is over
    [self notifyChanged];
}

#pragma mark - Generic flags

// The raw stored object (NSNull = unset), through the cache.
// 2.1.52: the server's config (CLDRemoteConfig.m): «off:<key>» switches a feature off for everyone, «default:<key>» is
// the value while the user has not chosen one. Looked at only when the config has flags at all.
BOOL CLDRemoteHasFlags(void);
id CLDRemoteFlag(NSString *name);
static BOOL CLDRemoteOff(NSString *key) {
    if (!CLDRemoteHasFlags() || !key) return NO;
    id v = CLDRemoteFlag([@"off:" stringByAppendingString:key]);
    return [v respondsToSelector:@selector(boolValue)] && [v boolValue];
}
- (id)cachedObjectForKey:(NSString *)key {
    if (!key) return nil;
    if (CLDRemoteHasFlags()) {
        id v = [self cachedObjectForKeyRaw:key];
        if (v) return v;
        // 2.1.69 (security audit, BUG #5): a remote default may only touch looks and switches, never where the mod sends
        // its account data or with what (server addresses, tokens, secrets, proofs): a changed config must not redirect
        // the badge token, the account secret or the verify proof to another server.
        NSString *lk = key.lowercaseString;
        if ([lk containsString:@"url"] || [lk containsString:@"server"] || [lk containsString:@"host"] || [lk containsString:@"token"] ||
            [lk containsString:@"secret"] || [lk containsString:@"key"] || [lk containsString:@"proof"] || [lk containsString:@"verify"] ||
            [lk hasPrefix:@"social."] || [lk hasPrefix:@"badges.gh"] || [lk hasPrefix:@"patcher."]) return nil;
        id d = CLDRemoteFlag([@"default:" stringByAppendingString:key]);
        return [d isKindOfClass:NSNull.class] ? nil : d;
    }
    return [self cachedObjectForKeyRaw:key];
}
- (id)cachedObjectForKeyRaw:(NSString *)key {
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
                                     @"feature.readAll", @"story.likeCount", @"nick.shimmer", @"nick.particles",
                                     // 2.1.127 (owner 10.12: «убери по всему меню лишние настройки, подумай, какие функции лучше
                                     // врубать всегда»): no window asking to turn notifications on, comments whole (no «…ещё»),
                                     // the chosen speed kept
                                     @"notify.noPrompts", @"comments.expandAll", @"speed.remember"]];
    });
    return key && [keys containsObject:key];
}
- (BOOL)perfMode {
    int p = gPerf;
    if (p < 0) {
        id v = [self cachedObjectForKey:@"perf.mode"];
        p = [v respondsToSelector:@selector(boolValue)] && [v boolValue] ? 1 : 0;
        gPerf = p;
    }
    return p == 1;
}
- (BOOL)storedBoolForKey:(NSString *)key {
    if (CLDFeatureKey(key) && !CLDGuardOK()) return NO;
    if (CLDRemoteOff(key)) return NO;
    if (CLDAlwaysOn(key)) return YES;
    NSString *ak = CLDAcctKey(key);
    id v = ak != key ? ([self cachedObjectForKeyRaw:ak] ?: [self cachedObjectForKey:key]) : [self cachedObjectForKey:key];
    // 24.12: the seek bar's wave belongs to Material 3 (on there, off elsewhere) until the switch is touched
    if (!v && [key isEqualToString:@"feature.seekWave"]) return [self integerForKey:@"design.style"] == 0;
    return [v respondsToSelector:@selector(boolValue)] ? [v boolValue] : NO;
}
- (BOOL)boolForKey:(NSString *)key {
    if (gPerf != 0 && [self perfMode] && CLDHeavyBool(key)) return NO;
    return [self storedBoolForKey:key];
}
- (NSInteger)integerForKey:(NSString *)key {
    if (CLDRemoteOff(key)) return 0;
    if (gPerf != 0 && [self perfMode] && CLDHeavyInt(key)) return 0;
    NSString *ak = CLDAcctKey(key);
    id v = ak != key ? ([self cachedObjectForKeyRaw:ak] ?: [self cachedObjectForKey:key]) : [self cachedObjectForKey:key];
    return [v respondsToSelector:@selector(integerValue)] ? [v integerValue] : 0;
}

- (void)setBool:(BOOL)value forKey:(NSString *)key {
    key = CLDAcctKey(key);
    id cur = [_db objectForKey:key];
    if ([cur isKindOfClass:NSNumber.class] && [cur boolValue] == value && [cur integerValue] == (value ? 1 : 0)) return;
    [_db setBool:value forKey:key];
    [self notifyChanged];
}
// 22.12 (owner: «ускорь отклик кнопок»): a switch of the menu. The value is stored and read back at once; the module that has
// to repaint for it (some walk every window) hears of it after the switch has started to move, not before.
- (void)setBoolFromTouch:(BOOL)value forKey:(NSString *)key {
    if (!NSThread.isMainThread) { [self setBool:value forKey:key]; return; }
    NSString *k = CLDAcctKey(key);
    id cur = [_db objectForKey:k];
    if ([cur isKindOfClass:NSNumber.class] && [cur boolValue] == value && [cur integerValue] == (value ? 1 : 0)) return;
    [_db setBool:value forKey:k];
    gPerf = -1;
    CLDCacheClear();
    static BOOL soon;
    if (soon) return;
    soon = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.12 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        soon = NO;
        [self notifyChanged];
    });
}
- (void)setInteger:(NSInteger)value forKey:(NSString *)key {
    key = CLDAcctKey(key);
    id cur = [_db objectForKey:key];
    if ([cur isKindOfClass:NSNumber.class] && [cur integerValue] == value) return;
    [_db setInteger:value forKey:key];
    [self notifyChanged];
}

- (id)objectForKey:(NSString *)key {
    // «unset = on» features read the raw object; hand them an explicit off when locked.
    if (CLDFeatureKey(key) && !CLDGuardOK()) return @NO;
    if (CLDRemoteOff(key)) return @NO;
    if (gPerf != 0 && [self perfMode] && (CLDHeavyBool(key) || CLDHeavyInt(key))) return @NO;
    NSString *ak = CLDAcctKey(key);
    if (ak != key) return [self cachedObjectForKeyRaw:ak] ?: [self cachedObjectForKey:key];
    return [self cachedObjectForKey:key];
}
- (void)setObject:(id)value forKey:(NSString *)key {
    key = CLDAcctKey(key);
    if (value) [_db setObject:value forKey:key]; else [_db removeObjectForKey:key];
    [self notifyChanged];
}
// 2.1.47 (owner: «мод нагревает телефон»): a data cache (the badge server's lists, a count, what was seen last) is
// written without telling the whole app that its settings changed: every listener re-styled its screens for it,
// every 30-90 s. An unchanged value is not written at all.
- (void)setQuietObject:(id)value forKey:(NSString *)key {
    if (!key) return;
    key = CLDAcctKey(key);
    id cur = [_db objectForKey:key];
    if (cur == value || (value && [cur isEqual:value])) return;
    if (value) [_db setObject:value forKey:key]; else [_db removeObjectForKey:key];
    os_unfair_lock_lock(&gCacheLock);
    [gCache removeObjectForKey:key];
    os_unfair_lock_unlock(&gCacheLock);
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
                     @"oled.", @"motionBlur.", @"streak.", @"fun.", @"appIcon.", @"covers.", @"konata.", @"theme.", @"tabbar.", @"menu.",
                     // 2.1.104 (owner: «экспорт настроек не всё сохраняет»): the groups added since the list was written
                     @"profile.", @"design.", @"like.", @"mood.", @"autoScroll.", @"ghost.", @"music.", @"nick.", @"camera.", @"download.",
                     @"fx.", @"hide.", @"home.", @"notify.", @"perf.", @"repost.", @"topTabs.", @"loader.", @"particles.", @"screamer.",
                     @"badges.fold", @"brand."];
        // konata.sound / konata.image name files that live only on this device.
        // 2.1.70 (security pass): the app lock (its passcode hash and salt) never leaves the phone in a settings file, and a
        // file can never set it — an imported lock with somebody else's code would shut the owner out of TikTok. Nor the
        // per-device beta gate, nor the emoji-font address map (a file must not point downloads elsewhere).
        skip = @[@"streak.journal", @"streak.lastCheck", @"streak.state", @"streak.sent", @"streak.consent", @"streak.known",
                 @"streak.contacts", @"streak.convSent", @"streak.lastSent", @"konata.sound", @"konata.image",
                 @"cld.lock.", @"cld.betaGate", @"cld.emoji.urlMap", @"cld.crash", @"streak.stickerURL", @"streak.lvl.",
                 @"music.scClient",   // a service key fetched on this phone
                 // 15.12 (security pass): the music API's key and address (fetched from the server) never go into a shared
                 // file, and a file cannot point the music calls at another host
                 @"music.vmConfig"];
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

BOOL CLDPerfMode(void) { return [CLDSettings.shared perfMode]; }
