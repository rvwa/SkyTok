// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import <CommonCrypto/CommonDigest.h>
#import "CLDSafeKV.h"
#import "CLDRegistry.h"
#import <os/lock.h>
#import "CLDLoc.h"
#import "CLDAdminDevice.h"
#import "CLDTheme.h"
NSDictionary *CLDSocialMe(NSString *uid);
NSDictionary *CLDSocialRec(NSString *uid);
BOOL CLDSocialKnows(NSString *uid);
NSString *CLDSocialImageURL(NSString *path);
void CLDSocialRefresh(void);
#import "CLDLoc.h"
#import "CLDSettings.h"
#import "CLDLogger.h"
#import <objc/message.h>

NSString * const CLDOwnerUsername = @"nebeesny";
// Default server: the Cloudflare Worker from server/badges-worker (GET = list, PUT with Bearer token = publish).
// Empty → local only until a URL is set in the admin panel («Сервер значков»).
NSString * const CLDBadgesFeedURL = @"https://skytok.site/badges.json";   // 0.91: own server (was skytok-badges…workers.dev)
static NSString * const kServerURL = @"badges.serverURL";

static NSString * const kSuite     = @"com.claudetok.ios.settings";   // kept: existing installs' data
static NSString * const kUIDMap    = @"badges.byUID";        // uid -> entry (see header)
static NSString * const kOldMap    = @"badges.byUsername";   // pre-uid format, dropped on load
static NSString * const kBaseMap   = @"badges.base";         // uid -> the server's entry each unpublished edit started from
static NSString * const kSharedMap = @"badges.shared";       // last downloaded CLDBadgesFeedURL (uid entries)
static NSString * const kSharedOwner = @"badges.sharedOwner"; // "_owner" of that file
static NSString * const kOwnerUID  = @"badges.ownerUID";     // the owner's uid, once seen logged in
static NSString * const kToken     = @"badges.ghToken";      // server write token (granting device only)
static NSString * const kHidden    = @"badges.hidden";       // [bid] the current user hides on themself
static NSString * const kGradPick  = @"badges.gradPick";     // bid whose gradient the current user shows
static NSString * const kGradPickAt = @"badges.gradPickAt";  // when it was picked (a newer grant wins)
static NSString * const kGradOn    = @"badges.gradOn";       // NO → no nick gradient at all
static NSString * const kNames     = @"badges.displayNames"; // display name -> uid (styled users)
// 2.1.48 (owner: «если у человека такой же ник, как у меня, например «небесный», то иногда у него отображается мой градиент и мои
// значки»): a display name is not unique. A name met on two different accounts goes here and is never matched again
// (the @handle, which is unique, still is).
static NSString * const kAmbiguous = @"badges.ambiguousNames";
static NSSet<NSString *> *gNameKeys;      // snapshot of the display-name keys, read from any thread
static os_unfair_lock gNameKeysLock = OS_UNFAIR_LOCK_INIT;
BOOL CLDRegistryKnowsName(NSString *nick) {
    NSString *k = [nick stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (k.length < 3) return NO;
    os_unfair_lock_lock(&gNameKeysLock);
    BOOL has = [gNameKeys containsObject:k];
    os_unfair_lock_unlock(&gNameKeysLock);
    return has;
}
static NSString * const kLocalFormat = @"badges.localFormat"; // 2: kUIDMap holds only unpublished edits
static NSString * const kDeleted   = @"_deleted";            // local tombstone: the uid was removed here

@implementation CLDBadgeDef @end
@implementation CLDUserStyle @end

BOOL CLDNickFontKnown(NSString *fid);   // CLDNickFont.m
extern NSString *(^CLDSettingsAccountUID)(void);   // CLDSettings.m (2.1.79: streak settings per account)
__attribute__((constructor)) static void CLDRegistryTellsSettings(void) {
    CLDSettingsAccountUID = ^NSString *{ return [CLDRegistry.shared currentUID]; };
}
@implementation CLDRegistry {
    NSUserDefaults *_db;
    NSDictionary<NSString *, CLDBadgeDef *> *_catalog;
    NSString *_publishStatus;
    BOOL _publishQueued;
    NSMutableDictionary<NSString *, NSString *> *_names;
    NSSet<NSString *> *_styledUIDs;   // uids in the downloaded list; read from any thread
    void (^_published)(void);         // told once when the next publish got through
    NSData *_lastFeed;                // last downloaded list: an unchanged one is not re-applied
    NSUInteger _localGen;             // bumped on every local edit (a publish clears only what it sent)
    dispatch_source_t _poll;
    NSMutableDictionary<NSString *, NSString *> *_seenPictures;   // 19.12: uid → picture address of profiles opened this launch
}

+ (instancetype)shared {
    static CLDRegistry *s; static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [CLDRegistry new]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) {
        _db = [[NSUserDefaults alloc] initWithSuiteName:kSuite] ?: NSUserDefaults.standardUserDefaults;
        _catalog = [self buildCatalog];
        if ([_db objectForKey:kOldMap]) [_db removeObjectForKey:kOldMap];
        // Up to 0.13 every grant stored a full copy of the whole list here, and that copy
        // hid every later change from the server for good (a developer badge granted or taken
        // by the owner never reached the developer's phone, his admin panel vanished).
        // Published edits are on the server: the old copy goes.
        if ([_db integerForKey:kLocalFormat] < 2) {
            [_db removeObjectForKey:kUIDMap];
            [_db setInteger:2 forKey:kLocalFormat];
        }
        id n = [_db dictionaryForKey:kNames];
        _names = [n isKindOfClass:NSDictionary.class] ? [n mutableCopy] : [NSMutableDictionary dictionary];
        for (id a in [_db arrayForKey:kAmbiguous] ?: @[]) if ([a isKindOfClass:NSString.class]) [_names removeObjectForKey:a];
        [self snapshotNames];
        _styledUIDs = [NSSet setWithArray:[_db dictionaryForKey:kSharedMap].allKeys ?: @[]];
        [self refreshShared];
        // Real time: a new grant shows up within ~30 s. Only while the app is in front (the
        // timer does not fire in the background); unchanged data costs one small GET.
        _poll = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
        dispatch_source_set_timer(_poll, dispatch_time(DISPATCH_TIME_NOW, 30 * NSEC_PER_SEC), 30 * NSEC_PER_SEC, 3 * NSEC_PER_SEC);
        __weak typeof(self) ws = self;
        dispatch_source_set_event_handler(_poll, ^{
            if (UIApplication.sharedApplication.applicationState == UIApplicationStateActive) [ws refreshShared];
        });
        dispatch_resume(_poll);
        // back in the app: what was granted meanwhile shows at once, not at the next tick
        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(__unused NSNotification *n) {
            static CFTimeInterval last;
            CFTimeInterval now = CACurrentMediaTime();
            if (now - last < 8) return;
            last = now;
            [ws refreshShared];
        }];
    }
    return self;
}

- (NSDictionary<NSString *, CLDBadgeDef *> *)buildCatalog {
    CLDBadgeDef *(^mk)(NSString *, NSString *, NSString *, NSString *, uint32_t, uint32_t) =
    ^CLDBadgeDef *(NSString *bid, NSString *title, NSString *desc, NSString *sym, uint32_t c1, uint32_t c2) {
        CLDBadgeDef *d = [CLDBadgeDef new];
        d.bid = bid; d.title = title; d.desc = desc; d.symbol = sym; d.c1 = c1; d.c2 = c2;
        return d;
    };
    NSString *bug = @"cld:net";   // 2.1.45 (owner): a butterfly net, drawn (CLDBadgeView.m); 2.1.74 redrawn, the 2.1.72 bug undone
    NSString *cake = [UIImage systemImageNamed:@"birthday.cake.fill"] ? @"birthday.cake.fill" : @"gift.fill";
    return @{
        // 2.1.48 (owner: «чуток переделай бейджи, а также описания, сделай более подходящими под бейдж»): shorter, about
        // the holder, in the badge's own voice.
        @"owner"     : mk(@"owner",     @"Owner",      CLDL(@"Создатель SkyTok."),                          @"crown.fill",  0xFFD65A, 0xF0932B),
        @"developer" : mk(@"developer", @"Developer",  CLDL(@"Пишет код SkyTok и может выдавать значки."), @"chevron.left.forwardslash.chevron.right", 0x34D399, 0x0EA5E9),
        @"supporter" : mk(@"supporter", @"Supporter",  CLDL(@"Поддержал SkyTok донатом."),                  @"heart.fill",  0xFF7EB3, 0xC084FC),
        @"old"       : mk(@"old",       CLDL(@"Олд"),        CLDL(@"С SkyTok с самых первых версий."),            @"hourglass",   0x60A5FA, 0x6366F1),
        // 2.1.48 (owner: «переделай бейдж баг-хантера, сделай ему уровни: 1 — зелёный …, 2 — золотой», photo 4): level 1 here,
        // level 2 from grants.bughunter.lvl (-defFor:entry:).
        @"bughunter" : mk(@"bughunter", @"Bug Hunter", CLDL(@"Охотник за багами! Сообщил о лёгком баге."),  bug,            0x6EE7B7, 0x059669),
        @"promocoder": mk(@"promocoder", CLDL(@"Промокодер"), CLDL(@"Активировал промокод SkyTok."), @"ticket.fill", 0x93C5FD, 0x6366F1),
        @"promocoder_secret": mk(@"promocoder_secret", CLDL(@"Секретный промокодер"), CLDL(@"Нашёл и активировал секретный промокод."), @"key.fill", 0xC4B5FD, 0x7C3AED),
        @"dolbaeb"   : mk(@"dolbaeb",   @"dolbaeb", CLDL(@"Выдаётся за всякое: за промокоды, по просьбе или по приколу друзьям и знакомым небесного. Без обид."), @"cld:poop", 0xC2895B, 0x7C4A21),
        @"artist"    : mk(@"artist",    CLDL(@"Рисовальщик"), CLDL(@"Иконка этого человека добавлена в SkyTok!"), @"paintbrush.pointed.fill", 0xF9A8D4, 0xA855F7),
        @"burgerking": mk(@"burgerking", CLDL(@"Бургер Кинг"), CLDL(@"Начальник отдела KFC."), @"takeoutbag.and.cup.and.straw.fill", 0xFBBF24, 0xDC2626),
        // 0.69 (owner): «Тестер» — the owner's flask icon (built in), pink → cyan like the picture.
        @"tester"    : mk(@"tester",    CLDL(@"Тестер"), CLDL(@"Один из первых тестеров skytok: присылает много багов и помогает разработке."), @"cld:tester", 0xF29AF7, 0x1BC8FA),
        // 0.84 (owner): «Менеджер» — следит за ТГК и модерирует чат (a shield with a check: the
        // moderator); «Помощь в разработке» — the owner's design: a gear with a four-point star inside,
        // pale lavender on deep violet; «Фишка-дел» — given for an idea that made it into SkyTok.
        @"manager"   : mk(@"manager",   CLDL(@"Менеджер"), CLDL(@"Ведёт телеграм-канал и следит за порядком в чате SkyTok."), @"checkmark.shield.fill", 0x5EEAD4, 0x3B82F6),
        @"helper"    : mk(@"helper",    CLDL(@"Помощь в разработке"), CLDL(@"Помог с разработкой мода."), @"cld:helper", 0xD6DEFF, 0x7C83E8),
        @"idea"      : mk(@"idea",      CLDL(@"Фишка-дел"), CLDL(@"Придумал фишку, которая вошла в SkyTok."), @"lightbulb.fill", 0xFDE68A, 0xF59E0B),
        // 0.101 (owner): «Друг» — друг создателя SkyTok; «Сладость» — любимчик небесного. Only the owner gives them.
        @"friend"    : mk(@"friend",    CLDL(@"Друг"), CLDL(@"Друг создателя SkyTok."), @"person.2.fill", 0x86EFAC, 0x22C55E),
        @"sweet"     : mk(@"sweet",     CLDL(@"Сладость"), CLDL(@"Любимчик небесного."), cake, 0xFBCFE8, 0xF472B6),
        // 2.1.4 (owner: «новый бейдж «Жырный СкайТокер» — шуточный, выдаю вручную кому захочу»). Only the owner gives it.
        @"zhyrny"    : mk(@"zhyrny",    CLDL(@"Жырный СкайТокер"), CLDL(@"Самый жырный SkyTok-ер. Шуточный значок от небесного."), @"fork.knife.circle.fill", 0xFFD166, 0xF97316),
        // 2.1.7 (owner: «добавь бейдж «Медийка»: реклама, видео про мод»). Any admin gives it, the bot too.
        @"media"     : mk(@"media",     CLDL(@"Медийка"), CLDL(@"Рассказывает о SkyTok: видео, посты и реклама мода."), @"megaphone.fill", 0xFF6A88, 0xFFB45E),
    };
}

- (CLDBadgeDef *)badgeForID:(NSString *)bid { return bid ? _catalog[bid] : nil; }
// 2.1.4 (owner: «убери бейдж тестера»): «tester» is no longer shown anywhere (old grants stay in the data, unseen).
- (NSArray<NSString *> *)catalogIDs { return @[@"owner", @"developer", @"supporter", @"old", @"bughunter", @"manager", @"helper", @"idea", @"media", @"friend", @"sweet", @"zhyrny", @"promocoder", @"promocoder_secret", @"artist", @"dolbaeb", @"burgerking"]; }
- (BOOL)isCustomID:(NSString *)bid { return [bid hasPrefix:@"c"] && !_catalog[bid]; }
- (BOOL)isPrivileged:(NSString *)bid {
    return [bid isEqualToString:@"owner"] || [bid isEqualToString:@"developer"] || [bid isEqualToString:@"friend"] ||
           [bid isEqualToString:@"sweet"] || [bid isEqualToString:@"zhyrny"] || [bid isEqualToString:@"dolbaeb"] ||
           [bid isEqualToString:@"burgerking"] || [bid isEqualToString:@"artist"] || [bid isEqualToString:@"promocoder"] ||
           [bid isEqualToString:@"promocoder_secret"] || [bid isEqualToString:@"nickgrad"] || [self isCustomID:bid];
}

// Ids renamed in 0.3.
static NSString *CLDMigrateID(NSString *bid) {
    if ([bid isEqualToString:@"beta"]) return @"developer";
    if ([bid isEqualToString:@"early"]) return @"old";
    return bid;
}

#pragma mark - identity

+ (NSString *)normalizeUsername:(NSString *)raw {
    if (![raw isKindOfClass:NSString.class]) return nil;
    NSString *u = [raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    while ([u hasPrefix:@"@"]) u = [u substringFromIndex:1];
    u = u.lowercaseString;
    return u.length ? u : nil;
}

+ (NSString *)normalizeUID:(NSString *)raw {
    if ([raw isKindOfClass:NSNumber.class]) raw = [(NSNumber *)raw stringValue];
    if (![raw isKindOfClass:NSString.class]) return nil;
    NSString *d = [[raw componentsSeparatedByCharactersInSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet]
                   componentsJoinedByString:@""];
    return d.length ? d : nil;
}

static id CLDKVC(id o, NSString *k) {
    if (!o) return nil;
    return CLDSafeKV(o, k);
}

- (NSString *)usernameFromUser:(id)user {
    // 47.5.0 keeps the @handle in AWEUserModel.customID (there is no uniqueId ivar);
    // the others cover IM/contact models.
    for (NSString *k in @[@"customID", @"uniqueIDForShow", @"uniqueId", @"uniqueID", @"unique_id"]) {
        NSString *u = [CLDRegistry normalizeUsername:CLDKVC(user, k)];
        if (u) return u;
    }
    return nil;
}

- (NSString *)uidFromUser:(id)user {
    for (NSString *k in @[@"userID", @"uid", @"userId"]) {
        NSString *u = [CLDRegistry normalizeUID:CLDKVC(user, k)];
        if (u) return u;
    }
    return nil;
}

- (id)currentUserModel {
    id cur = nil;
    @try {
        Class cls = objc_getClass("AWEUser");
        SEL sel = sel_registerName("currentUser");
        if (cls && [cls respondsToSelector:sel]) cur = ((id (*)(Class, SEL))objc_msgSend)(cls, sel);
        if (!cur) {
            // Fallback: -[[AWEUserService sharedService] currentLoginUser]
            Class svc = objc_getClass("AWEUserService");
            SEL shared = sel_registerName("sharedService"), login = sel_registerName("currentLoginUser");
            id s = (svc && [svc respondsToSelector:shared]) ? ((id (*)(Class, SEL))objc_msgSend)(svc, shared) : nil;
            if ([s respondsToSelector:login]) cur = ((id (*)(id, SEL))objc_msgSend)(s, login);
        }
    } @catch (__unused NSException *e) { cur = nil; }
    return cur;
}

- (NSString *)currentUsername { return [self usernameFromUser:[self currentUserModel]]; }
- (NSString *)currentUID      { return [self uidFromUser:[self currentUserModel]]; }

- (BOOL)isOwnerCurrent {
    id me = [self currentUserModel];
    if (![[self usernameFromUser:me] isEqualToString:CLDOwnerUsername]) return NO;
    NSString *uid = [self uidFromUser:me];
    if (uid && ![[_db stringForKey:kOwnerUID] isEqualToString:uid]) [_db setObject:uid forKey:kOwnerUID];
    return YES;
}

- (BOOL)isDeveloperCurrent {
    NSString *me = [self currentUID];
    return me && [[self badgesForUID:me] containsObject:@"developer"];
}

// 21.12 (owner: «убери доступ разработчику»): only the owner grants; the developer badge is a badge, not admin rights
- (BOOL)canGrant:(NSString *)bid { (void)bid; return [self isOwnerCurrent]; }

- (BOOL)canCreateCustom { return [self isOwnerCurrent]; }

#pragma mark - maps

static NSDictionary *CLDDict(id m) { return [m isKindOfClass:NSDictionary.class] ? m : @{}; }

- (NSDictionary *)localMap  { return CLDDict([_db objectForKey:kUIDMap]); }
- (NSDictionary *)sharedMap { return CLDDict([_db objectForKey:kSharedMap]); }

// The owner's uid as everyone sees it: this device's own record, else the file's "_owner".
- (NSString *)ownerUID {
    NSString *o = [_db stringForKey:kOwnerUID];
    if (o.length) return o;
    o = [_db stringForKey:kSharedOwner];
    return o.length ? o : nil;
}

// What a granting device edits and publishes: the shared list with this device's
// unpublished edits on top (only the uids edited here; removals are tombstones).
- (NSDictionary *)mergedMap {
    NSMutableDictionary *m = [self.sharedMap mutableCopy];
    [self.localMap enumerateKeysAndObjectsUsingBlock:^(id uid, id e, __unused BOOL *stop) {
        if ([CLDDict(e)[kDeleted] boolValue]) [m removeObjectForKey:uid]; else m[uid] = e;
    }];
    return m;
}

- (BOOL)isOwnerUID:(NSString *)uid {
    NSString *o = [self ownerUID];
    return uid && o && [uid isEqualToString:o];
}

// Local entry, else the shared one, else the built-in owner default.
- (NSDictionary *)entryForUID:(NSString *)uid handle:(NSString *)handle {
    uid = [CLDRegistry normalizeUID:uid];
    id e = uid ? (self.localMap[uid] ?: self.sharedMap[uid]) : nil;
    if ([e isKindOfClass:NSDictionary.class] && ![e[kDeleted] boolValue]) return e;
    if ([self isOwnerUID:uid] || [handle isEqualToString:CLDOwnerUsername])
        return @{ @"badges": @[@"owner"], @"name": CLDOwnerUsername };
    return nil;
}

// Badge ids of an entry: migrated, de-duplicated, and validated — a privileged badge
// counts only when the owner granted it (legacy entries without "grants" predate
// developers, so everything in them came from the owner).
- (NSArray<NSString *> *)validIDsIn:(NSDictionary *)e uid:(NSString *)uid {
    id raw = e[@"badges"];
    if (![raw isKindOfClass:NSArray.class]) return @[];
    NSDictionary *grants = CLDDict(e[@"grants"]);
    BOOL legacy = ![e[@"grants"] isKindOfClass:NSDictionary.class];
    NSString *owner = [self ownerUID];
    NSMutableOrderedSet *ids = [NSMutableOrderedSet orderedSet];
    for (id b in raw) if ([b isKindOfClass:NSString.class]) [ids addObject:CLDMigrateID(b)];
    NSMutableArray *out = [NSMutableArray array];
    NSMutableArray *custom = [NSMutableArray array];
    for (NSString *bid in ids) {
        BOOL known = (_catalog[bid] && ![bid isEqualToString:@"tester"]) || ([self isCustomID:bid] && [CLDDict(e[@"custom"])[bid] isKindOfClass:NSDictionary.class]);
        if (!known) continue;
        if ([self isPrivileged:bid] && !legacy) {
            NSString *by = [CLDRegistry normalizeUID:CLDDict(grants[bid])[@"by"]];
            BOOL ownerSelf = [bid isEqualToString:@"owner"] && [self isOwnerUID:uid];
            if (!ownerSelf && !(by && owner && [by isEqualToString:owner])) continue;
        }
        [([self isCustomID:bid] ? custom : out) addObject:bid];
    }
    NSMutableArray *sorted = [NSMutableArray array];
    for (NSString *bid in self.catalogIDs) if ([out containsObject:bid]) [sorted addObject:bid];
    [sorted addObjectsFromArray:custom];
    return sorted;
}

- (CLDBadgeDef *)defFor:(NSString *)bid entry:(NSDictionary *)e {
    CLDBadgeDef *base = _catalog[bid];
    CLDBadgeDef *d = [CLDBadgeDef new];
    if (base) {
        d.bid = bid; d.title = base.title; d.desc = base.desc; d.symbol = base.symbol; d.c1 = base.c1; d.c2 = base.c2;
    } else {
        NSDictionary *c = CLDDict(CLDDict(e[@"custom"])[bid]);
        d.bid = bid; d.custom = YES; d.symbol = @"cld:custom"; d.c1 = 0xA78BFA; d.c2 = 0xF472B6;   // 0.84: a «your own» mark
        d.title = [c[@"title"] isKindOfClass:NSString.class] ? c[@"title"] : CLDL(@"Бейдж");
        d.desc = [c[@"desc"] isKindOfClass:NSString.class] ? c[@"desc"] : @"";
        if ([c[@"img"] isKindOfClass:NSString.class] && [c[@"img"] hasPrefix:@"https://"]) d.imageURL = c[@"img"];
    }
    NSDictionary *g = CLDDict(CLDDict(e[@"grants"])[bid]);
    if ([bid isEqualToString:@"bughunter"] && [g[@"lvl"] respondsToSelector:@selector(integerValue)] && [g[@"lvl"] integerValue] >= 2) {
        d.title = @"Bug Hunter II";
        d.desc = CLDL(@"Охотник за багами. Сообщил о серьёзном баге или о многих небольших.");
        d.symbol = @"cld:net2"; d.c1 = 0xFDE68A; d.c2 = 0xF59E0B;
    }
    // 0.84: «Фишка-дел» names its feature (the note written when it was granted).
    NSString *note = [g[@"note"] isKindOfClass:NSString.class] ? g[@"note"] : nil;
    if ([bid isEqualToString:@"idea"] && note.length)
        d.desc = [NSString stringWithFormat:CLDL(@"Выдаётся за идею фишки «%@», которая была реализована в SkyTok."), note];
    NSString *byName = [g[@"byName"] isKindOfClass:NSString.class] ? g[@"byName"] : nil;
    if (!byName.length && [self isOwnerUID:[CLDRegistry normalizeUID:g[@"by"]]]) byName = CLDOwnerUsername;
    if (!byName.length && ![e[@"grants"] isKindOfClass:NSDictionary.class]) byName = CLDOwnerUsername;   // legacy
    d.grantedBy = byName;
    double at = [g[@"at"] respondsToSelector:@selector(doubleValue)] ? [g[@"at"] doubleValue] : 0;
    d.grantedAt = at > 0 ? [NSDate dateWithTimeIntervalSince1970:at] : nil;
    return d;
}

- (NSArray<CLDBadgeDef *> *)badgeDefsForUID:(NSString *)uid {
    NSDictionary *e = [self entryForUID:uid handle:[self isOwnerUID:uid] ? CLDOwnerUsername : nil];
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *bid in [self validIDsIn:e uid:[CLDRegistry normalizeUID:uid]]) [out addObject:[self defFor:bid entry:e]];
    return out;
}

// 2.1.4 (owner: «рамки выдаются только через Telegram-бота и админ-панель»): the frame an account was given —
// the entry's "frame" in badges.json ("rays" for now); nil = none. "frameAt" / "frameBy" say when / who.
// 2.1.17 (owner: «убери возможность отдельно выдавать рамку «Ангельское свечение», она идёт в комплект бейджу
// Саппортера»): the frame is the Supporter badge's — an account wears it exactly when it has that badge.
// 2.1.48 (owner: «рамки аватара «кошачьи уши» (фото 13/14), добавь возможность выдавать их через бота в ТГ и админ-панель»):
// frames are given in badges.json (an entry's "frames": ["catears", "catears2"]); the supporter badge brings «rays». The
// holder picks the one to wear (avatar.frameID, published as me.json "fr"; "none" = none); the others see that pick.
- (NSArray<NSString *> *)framesForUID:(NSString *)uid {
    if (!uid.length) return @[];
    NSMutableArray *out = [NSMutableArray array];
    if ([[self badgesForUID:uid] containsObject:@"supporter"]) [out addObject:@"rays"];
    NSDictionary *e = [self entryForUID:uid handle:nil];
    id fr = e[@"frames"];
    if ([fr isKindOfClass:NSArray.class])
        for (id f in fr) if ([f isKindOfClass:NSString.class] && [@[@"rays", @"catears", @"catears2", @"tilkayo", @"lace", @"patpat"] containsObject:f] && ![out containsObject:f]) [out addObject:f];
    return out;
}
// 2.1.79 (owner: «сделай, что шрифты ников за промо могут выдаваться»): fonts given by a promo code (badges.json "fonts")
- (NSArray<NSString *> *)fontsForUID:(NSString *)uid {
    if (!uid.length) return @[];
    id fs = [self entryForUID:uid handle:nil][@"fonts"];
    NSMutableArray *out = [NSMutableArray array];
    if ([fs isKindOfClass:NSArray.class]) for (id f in fs) if ([f isKindOfClass:NSString.class] && [f length] < 24 && ![out containsObject:f]) [out addObject:f];
    return out;
}
NSDictionary *CLDSocialMe(NSString *uid);
- (NSString *)frameIDForUID:(NSString *)uid {
    if (!uid.length) return nil;
    NSArray *have = [self framesForUID:uid];
    if (!have.count) return nil;
    id pick = [uid isEqualToString:[self currentUID]] ? [CLDSettings.shared objectForKey:@"avatar.frameID"] : CLDSocialMe(uid)[@"fr"];
    if ([pick isKindOfClass:NSString.class]) {
        if ([pick isEqualToString:@"none"]) return nil;
        if ([have containsObject:pick]) return pick;
    }
    return have.firstObject;
}
- (BOOL)anyFrames {
    for (NSDictionary *m in @[self.sharedMap ?: @{}, self.localMap ?: @{}])
        for (id e in m.allValues) {
            id b = [e isKindOfClass:NSDictionary.class] ? e[@"badges"] : nil;
            if ([b isKindOfClass:NSArray.class] && [b containsObject:@"supporter"]) return YES;
            id fr = [e isKindOfClass:NSDictionary.class] ? e[@"frames"] : nil;
            if ([fr isKindOfClass:NSArray.class] && [fr count]) return YES;
        }
    return NO;
}
- (NSString *)framesSignature {
    NSMutableArray *parts = [NSMutableArray array];
    for (NSDictionary *m in @[self.sharedMap ?: @{}, self.localMap ?: @{}]) {
        for (id u in [m.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
            id e = m[u];
            id fr = [e isKindOfClass:NSDictionary.class] ? e[@"frames"] : nil;
            if ([fr isKindOfClass:NSArray.class] && [fr count]) [parts addObject:[NSString stringWithFormat:@"%@=%@", u, [fr componentsJoinedByString:@"+"]]];
        }
        [parts addObject:@"|"];
    }
    return [parts componentsJoinedByString:@","];
}
- (NSDictionary *)frameInfoForUID:(NSString *)uid {
    NSDictionary *e = [self entryForUID:uid handle:nil];
    if (![self frameIDForUID:uid]) return nil;
    NSMutableDictionary *o = [NSMutableDictionary dictionaryWithObject:[self frameIDForUID:uid] forKey:@"frame"];
    if ([e[@"frameAt"] respondsToSelector:@selector(doubleValue)]) o[@"at"] = e[@"frameAt"];
    if ([e[@"frameBy"] isKindOfClass:NSString.class]) o[@"by"] = e[@"frameBy"];
    return o;
}

- (NSArray<NSString *> *)badgesForUID:(NSString *)uid {
    NSDictionary *e = [self entryForUID:uid handle:[self isOwnerUID:uid] ? CLDOwnerUsername : nil];
    return [self validIDsIn:e uid:[CLDRegistry normalizeUID:uid]];
}

- (NSString *)nameForUID:(NSString *)uid {
    // 0.84 (owner: «после смены юзера бейджи остаются, и в админ-панели он тоже меняется»): grants are
    // by uid; the handle shown is the one the user's own SkyTok last published (me.json «name»).
    NSString *fresh = CLDSocialMe([CLDRegistry normalizeUID:uid])[@"name"];
    if ([fresh isKindOfClass:NSString.class] && fresh.length) return fresh;
    NSString *n = [self entryForUID:uid handle:nil][@"name"];
    return [n isKindOfClass:NSString.class] && n.length ? n : nil;
}

- (NSString *)nickForUID:(NSString *)uid {
    NSString *n = [self entryForUID:uid handle:nil][@"nick"];
    return [n isKindOfClass:NSString.class] && n.length ? n : nil;
}

// 0.84: a @handle → uid, from every handle known here (the server's fresh names first, then
// the badge list, then people seen in the app). nil when nobody with SkyTok uses it.
- (NSString *)uidForUsername:(NSString *)raw {
    NSString *want = [CLDRegistry normalizeUsername:raw];
    if (!want) return nil;
    id meAll = [CLDSettings.shared objectForKey:@"social.meCache"];
    if ([meAll isKindOfClass:NSDictionary.class])
        for (NSString *u in (NSDictionary *)meAll) {
            id e = ((NSDictionary *)meAll)[u];
            if ([e isKindOfClass:NSDictionary.class] && [[e[@"name"] description].lowercaseString isEqualToString:want]) return u;
        }
    NSDictionary *m = self.mergedMap;
    for (NSString *u in m) if ([[CLDDict(m[u])[@"name"] description].lowercaseString isEqualToString:want]) return u;
    NSDictionary *seen = self.lastViewed;
    if ([[seen[@"name"] description].lowercaseString isEqualToString:want]) return seen[@"uid"];
    return nil;
}

- (NSDate *)lastGrantForUID:(NSString *)uid {
    double t = 0;
    for (id g in CLDDict([self entryForUID:uid handle:nil][@"grants"]).allValues) t = MAX(t, [CLDDict(g)[@"at"] doubleValue]);
    return t > 0 ? [NSDate dateWithTimeIntervalSince1970:t] : nil;
}

- (NSString *)granterSummaryForUID:(NSString *)uid {
    CLDBadgeDef *last = nil;
    for (CLDBadgeDef *d in [self badgeDefsForUID:uid])
        if (d.grantedBy && (!last || [d.grantedAt compare:last.grantedAt ?: NSDate.distantPast] == NSOrderedDescending)) last = d;
    return last ? [CLDL(@"выдал @") stringByAppendingString:last.grantedBy] : nil;
}

- (NSArray<NSString *> *)allUIDs {
    NSDictionary *m = self.mergedMap;
    // Newest grant first, so the latest people are on the first page.
    return [m.allKeys sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        double ta = 0, tb = 0;
        for (NSDictionary *g in CLDDict(CLDDict(m[a])[@"grants"]).allValues) ta = MAX(ta, [CLDDict(g)[@"at"] doubleValue]);
        for (NSDictionary *g in CLDDict(CLDDict(m[b])[@"grants"]).allValues) tb = MAX(tb, [CLDDict(g)[@"at"] doubleValue]);
        if (ta != tb) return ta > tb ? NSOrderedAscending : NSOrderedDescending;
        return [a compare:b];
    }];
}

// `m` is the whole edited list; only what differs from the server's is kept here (as
// unpublished edits), so the rest keeps following the server.
- (void)storeLocal:(NSDictionary *)m {
    NSDictionary *shared = self.sharedMap;
    NSMutableDictionary *local = [NSMutableDictionary dictionary];
    [m enumerateKeysAndObjectsUsingBlock:^(id uid, id e, __unused BOOL *stop) {
        if (![e isEqual:shared[uid]]) local[uid] = e;
    }];
    for (id uid in shared) if (!m[uid]) local[uid] = @{ kDeleted: @YES };
    // 24.12: what each edit started from, so that publishing sends the edit alone and not the whole old entry over newer grants
    NSDictionary *was = self.localMap, *from = CLDDict([_db objectForKey:kBaseMap]);
    NSMutableDictionary *base = [NSMutableDictionary dictionary];
    for (id uid in local) {
        id b = from[uid] ?: (was[uid] ? nil : (shared[uid] ?: @{}));
        if (b) base[uid] = b;
    }
    [_db setObject:base forKey:kBaseMap];
    // Through CLDSettings so badge views get CLDSettingsDidChangeNotification and redraw.
    [CLDSettings.shared setObject:local forKey:kUIDMap];
    _localGen++;
}

- (void)saveMap:(NSDictionary *)m {
    [self storeLocal:m];
    [self schedulePublish];
}

- (NSMutableDictionary *)editableEntry:(NSString *)uid in:(NSDictionary *)m name:(NSString *)name nick:(NSString *)nick {
    NSMutableDictionary *e = [CLDDict(m[uid]) mutableCopy];
    if (![e[@"grants"] isKindOfClass:NSDictionary.class]) {
        // First edit of a legacy entry: its badges were the owner's grants.
        NSMutableDictionary *g = [NSMutableDictionary dictionary];
        NSString *owner = [self ownerUID];
        for (id b in CLDDict(e)[@"badges"] ?: @[]) if ([b isKindOfClass:NSString.class] && owner)
            g[CLDMigrateID(b)] = @{ @"by": owner, @"byName": CLDOwnerUsername, @"at": @0 };
        e[@"grants"] = g;
    }
    NSMutableArray *ids = [NSMutableArray array];
    for (id b in [e[@"badges"] isKindOfClass:NSArray.class] ? e[@"badges"] : @[])
        if ([b isKindOfClass:NSString.class] && ![ids containsObject:CLDMigrateID(b)]) [ids addObject:CLDMigrateID(b)];
    e[@"badges"] = ids;
    [e removeObjectForKey:@"nicks"]; [e removeObjectForKey:@"nick2"];   // colours now come from badges
    NSString *n = [CLDRegistry normalizeUsername:name] ?: [self nameForUID:uid];
    if (n) e[@"name"] = n;
    if ([nick isKindOfClass:NSString.class] && nick.length) e[@"nick"] = nick;
    return e;
}

- (BOOL)setBadge:(NSString *)bid granted:(BOOL)on forUID:(NSString *)uid name:(NSString *)name nick:(NSString *)nick {
    return [self setBadge:bid granted:on forUID:uid name:name nick:nick note:nil];
}

// 2.1.50: where a badge came from, for the admin panel only (server grantlog; the public list never shows it). A grant
// from the mod's own panel says "panel"; taking it off clears the mark. Fire and forget, with the publish token.
NSString *CLDSocialServerBase(void);
static void CLDGrantLog(NSString *uid, NSString *bid, BOOL on, NSString *token) {
    NSString *base = CLDSocialServerBase();
    if (!base || !token.length || !uid.length || !bid.length) return;
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:[base stringByAppendingFormat:@"/grantlog/%@", uid]]];
    r.HTTPMethod = @"PUT";
    r.timeoutInterval = 20;
    [r setValue:[@"Bearer " stringByAppendingString:token] forHTTPHeaderField:@"Authorization"];
    [r setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    r.HTTPBody = [NSJSONSerialization dataWithJSONObject:@{ @"bid": bid, @"src": on ? @"panel" : NSNull.null } options:0 error:nil];
    CLDAdminSign(r);
    [[NSURLSession.sharedSession dataTaskWithRequest:r completionHandler:^(__unused NSData *d, NSURLResponse *resp, __unused NSError *e) {
        CLDLog(@"registry: grantlog %@ %@ → %ld", uid, bid, (long)([resp isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp).statusCode : 0));
    }] resume];
}

// 2.1.54 (owner: «рамки через админ-панель»): a frame given or taken like a badge, in the entry's "frames"; the owner only.
- (BOOL)setFrame:(NSString *)fid granted:(BOOL)on forUID:(NSString *)uid name:(NSString *)name {
    uid = [CLDRegistry normalizeUID:uid];
    if (!uid || !fid.length || ![self isOwnerCurrent]) { CLDLog(@"registry: frame %@ refused", fid); return NO; }
    NSMutableDictionary *m = [self.mergedMap mutableCopy];
    NSMutableDictionary *e = [self editableEntry:uid in:m name:name nick:nil];
    NSMutableArray *fr = [e[@"frames"] isKindOfClass:NSArray.class] ? [e[@"frames"] mutableCopy] : [NSMutableArray array];
    if (on && ![fr containsObject:fid]) [fr addObject:fid];
    if (!on) [fr removeObject:fid];
    e[@"frames"] = fr;
    m[uid] = e;
    [self saveMap:m];
    CLDLog(@"registry: uid %@ frame %@ %@ by @%@", uid, on ? @"+" : @"-", fid, [self currentUsername]);
    return YES;
}

- (BOOL)setBadge:(NSString *)bid granted:(BOOL)on forUID:(NSString *)uid name:(NSString *)name nick:(NSString *)nick note:(NSString *)note {
    uid = [CLDRegistry normalizeUID:uid];
    if (!uid || !bid || ![self canGrant:bid]) { CLDLog(@"registry: grant of %@ refused", bid); return NO; }
    NSMutableDictionary *m = [self.mergedMap mutableCopy];
    NSMutableDictionary *e = [self editableEntry:uid in:m name:name nick:nick];
    NSMutableArray *ids = e[@"badges"];
    NSMutableDictionary *grants = [CLDDict(e[@"grants"]) mutableCopy];
    if (on && ![ids containsObject:bid]) {
        [ids addObject:bid];
        NSMutableDictionary *g = [@{ @"by": [self currentUID] ?: @"", @"byName": [self currentUsername] ?: @"",
                                     @"at": @((long long)NSDate.date.timeIntervalSince1970) } mutableCopy];
        if (note.length) g[@"note"] = [note substringToIndex:MIN(note.length, (NSUInteger)60)];
        grants[bid] = g;
    } else if (!on) {
        [ids removeObject:bid];
        [grants removeObjectForKey:bid];
        if ([self isCustomID:bid]) { NSMutableDictionary *c = [CLDDict(e[@"custom"]) mutableCopy]; [c removeObjectForKey:bid]; e[@"custom"] = c; }
    }
    e[@"grants"] = grants;
    m[uid] = e;
    [self saveMap:m];
    CLDLog(@"registry: uid %@ %@ %@ by @%@", uid, on ? @"+" : @"-", bid, [self currentUsername]);
    CLDGrantLog(uid, bid, on, CLDAdminTokenNow([_db stringForKey:kToken]));
    return YES;
}

// 2.1.4: give / take the avatar frame (admins who may create custom badges — the owner and developers).
- (BOOL)setFrame:(NSString *)frameID forUID:(NSString *)uid name:(NSString *)name {
    uid = [CLDRegistry normalizeUID:uid];
    if (!uid || ![self canCreateCustom]) { CLDLog(@"registry: frame change refused"); return NO; }
    NSMutableDictionary *m = [self.mergedMap mutableCopy];
    NSMutableDictionary *e = [self editableEntry:uid in:m name:name nick:nil];
    if (frameID.length) {
        e[@"frame"] = frameID;
        e[@"frameAt"] = @((long long)NSDate.date.timeIntervalSince1970);
        e[@"frameBy"] = [self currentUsername] ?: @"";
    } else {
        [e removeObjectsForKeys:@[@"frame", @"frameAt", @"frameBy"]];
    }
    m[uid] = e;
    [self saveMap:m];
    CLDLog(@"registry: uid %@ frame %@", uid, frameID ?: @"-");
    return YES;
}

- (NSString *)createCustomBadgeTitled:(NSString *)title desc:(NSString *)desc forUID:(NSString *)uid
                                 name:(NSString *)name nick:(NSString *)nick {
    uid = [CLDRegistry normalizeUID:uid];
    title = [title stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!uid || !title.length || ![self canCreateCustom]) return nil;
    NSString *cid = [NSString stringWithFormat:@"c%lld", (long long)(NSDate.date.timeIntervalSince1970 * 1000)];
    NSMutableDictionary *m = [self.mergedMap mutableCopy];
    NSMutableDictionary *e = [self editableEntry:uid in:m name:name nick:nick];
    NSMutableDictionary *c = [CLDDict(e[@"custom"]) mutableCopy];
    c[cid] = @{ @"title": [title substringToIndex:MIN(title.length, 32)], @"desc": desc ?: @"" };
    e[@"custom"] = c;
    m[uid] = e;
    [self storeLocal:m];   // definition first, then the grant (which publishes)
    return [self setBadge:cid granted:YES forUID:uid name:name nick:nick] ? cid : nil;
}

// 0.84: the owner rewrites a custom badge (title / description) in the shared list.
- (BOOL)setCustomBadge:(NSString *)cid title:(NSString *)title desc:(NSString *)desc forUID:(NSString *)uid {
    uid = [CLDRegistry normalizeUID:uid];
    if (!uid || !cid || ![self canCreateCustom]) return NO;
    NSMutableDictionary *m = [self.mergedMap mutableCopy];
    NSMutableDictionary *e = [self editableEntry:uid in:m name:nil nick:nil];
    NSMutableDictionary *c = [CLDDict(e[@"custom"]) mutableCopy];
    NSMutableDictionary *one = [CLDDict(c[cid]) mutableCopy];
    if (title) one[@"title"] = [title substringToIndex:MIN(title.length, (NSUInteger)32)];
    if (desc) one[@"desc"] = desc;
    c[cid] = one;
    e[@"custom"] = c;
    m[uid] = e;
    [self saveMap:m];
    return YES;
}

- (NSArray<CLDBadgeDef *> *)customDefsForUID:(NSString *)uid {
    NSMutableArray *out = [NSMutableArray array];
    for (CLDBadgeDef *d in [self badgeDefsForUID:uid]) if (d.custom) [out addObject:d];
    return out;
}

// Centre square, 96×96 px, PNG — small enough for KV and for every install to fetch.
static NSData *CLDBadgePNG(UIImage *img) {
    CGSize s = img.size;
    CGFloat side = MIN(s.width, s.height);
    if (side < 1) return nil;
    UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat defaultFormat];
    f.scale = 1;
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(96, 96) format:f];
    return [r PNGDataWithActions:^(__unused UIGraphicsImageRendererContext *c) {
        CGFloat k = 96.0 / side;
        [img drawInRect:CGRectMake(-(s.width - side) / 2.0 * k, -(s.height - side) / 2.0 * k, s.width * k, s.height * k)];
    }];
}

- (void)setImage:(UIImage *)image forCustomBadge:(NSString *)cid uid:(NSString *)uid done:(void (^)(BOOL, NSString *))done {
    void (^finish)(BOOL, NSString *) = ^(BOOL ok, NSString *msg) {
        dispatch_async(dispatch_get_main_queue(), ^{ if (done) done(ok, msg); });
    };
    uid = [CLDRegistry normalizeUID:uid];
    NSString *token = CLDAdminTokenNow([_db stringForKey:kToken]), *feed = [self serverURL];
    if (!uid || ![self isCustomID:cid] || ![self canCreateCustom]) { finish(NO, CLDL(@"только владелец, только кастомный бейдж")); return; }
    if (!token.length || ![feed hasSuffix:@"/badges.json"]) { finish(NO, @"нужны «Сервер значков» и «Токен сервера»"); return; }
    NSData *png = image ? CLDBadgePNG(image) : nil;
    if (!png) { finish(NO, CLDL(@"не удалось прочитать картинку")); return; }
    // Versioned name: a new picture is a new URL, so every cache picks it up.
    NSString *name = [NSString stringWithFormat:@"%@-%lld.png", cid, (long long)NSDate.date.timeIntervalSince1970];
    NSString *url = [[feed substringToIndex:feed.length - @"badges.json".length] stringByAppendingFormat:@"img/%@", name];
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:url]];
    r.HTTPMethod = @"PUT";
    r.HTTPBody = png;
    [r setValue:@"image/png" forHTTPHeaderField:@"Content-Type"];
    [r setValue:[@"Bearer " stringByAppendingString:token] forHTTPHeaderField:@"Authorization"];
    __weak typeof(self) ws = self;
    CLDAdminSign(r);
    [[NSURLSession.sharedSession dataTaskWithRequest:r completionHandler:^(NSData *d, NSURLResponse *resp, NSError *err) {
        NSInteger code = [resp isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        if (code != 200) { finish(NO, code == 401 ? CLDL(@"токен не подходит") : [NSString stringWithFormat:CLDL(@"сервер ответил %ld"), (long)code]); return; }
        dispatch_async(dispatch_get_main_queue(), ^{
            CLDRegistry *s = ws;
            if (!s) return;
            NSMutableDictionary *m = [s.mergedMap mutableCopy];
            NSMutableDictionary *e = [CLDDict(m[uid]) mutableCopy];
            NSMutableDictionary *c = [CLDDict(e[@"custom"]) mutableCopy];
            NSMutableDictionary *def = [CLDDict(c[cid]) mutableCopy];
            if (!def.count) { finish(NO, CLDL(@"бейдж не найден")); return; }
            def[@"img"] = url;
            c[cid] = def; e[@"custom"] = c; m[uid] = e;
            [s saveMap:m];
            finish(YES, CLDL(@"картинка сохранена"));
        });
    }] resume];
}

- (void)removeUID:(NSString *)uid {
    uid = [CLDRegistry normalizeUID:uid];
    if (!uid || ![self isOwnerCurrent]) return;
    NSMutableDictionary *m = [self.mergedMap mutableCopy];
    [m removeObjectForKey:uid];
    [self saveMap:m];
}

- (NSString *)exportJSON {
    NSMutableDictionary *m = [self.mergedMap mutableCopy];
    NSString *o = [self ownerUID];
    if (o && !m[o]) m[o] = @{ @"badges": @[@"owner"], @"name": CLDOwnerUsername,
                               @"grants": @{ @"owner": @{ @"by": o, @"byName": CLDOwnerUsername, @"at": @0 } } };
    if (o) m[@"_owner"] = o;
    NSData *d = [NSJSONSerialization dataWithJSONObject:m options:NSJSONWritingPrettyPrinted | NSJSONWritingSortedKeys error:nil];
    return d ? [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] : @"{}";
}

- (NSString *)serverURL {
    id o = [_db objectForKey:kServerURL];
    // 0.91: an override saved for the old Cloudflare address follows the move to the own server.
    if ([o isKindOfClass:NSString.class] && [(NSString *)o containsString:@".workers.dev"]) return CLDBadgesFeedURL;
    return [o isKindOfClass:NSString.class] && [(NSString *)o length] ? o : CLDBadgesFeedURL;
}

- (void)setServerURL:(NSString *)url {
    NSString *t = [url stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (t.length && ![t hasPrefix:@"https://"]) return;   // the token travels with every publish
    [CLDSettings.shared setObject:(t.length ? t : nil) forKey:kServerURL];
    [self refreshShared];
}

- (void)refreshShared {
    // Later, not here: refreshShared also runs inside +shared's own dispatch_once, and the social
    // lists ask +shared for the server URL — a recursive dispatch_once killed TikTok at launch (0.45).
    dispatch_async(dispatch_get_main_queue(), ^{ CLDSocialRefresh(); });
    NSString *su = [self serverURL];
    // 2.1.69 (owner: «сделай более быстрое получение рамок, бейджей и т. д.»): the feed sat in Cloudflare's cache for up to a
    // minute on top of the 30 s poll. The address carries a 15-second stamp now: everyone shares one fresh copy per 15 s.
    if (su.length) su = [su stringByAppendingFormat:@"%@t=%ld", [su containsString:@"?"] ? @"&" : @"?", (long)(NSDate.date.timeIntervalSince1970 / 15)];
    NSURL *url = su.length ? [NSURL URLWithString:su] : nil;
    if (!url) return;
    NSURLRequest *req = [NSURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                     timeoutInterval:15];
    CLDAdminSign(req);
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        NSInteger code = [resp isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        if (data && code == 200) {
            @synchronized (self) {
                if ([data isEqualToData:self->_lastFeed]) return;   // nothing new granted
                self->_lastFeed = data;
            }
        }
        id json = (data && code == 200) ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        if (![json isKindOfClass:NSDictionary.class]) { CLDLog(@"registry: shared list not loaded (%ld %@)", (long)code, err); return; }
        NSMutableDictionary *clean = [NSMutableDictionary dictionary];
        [(NSDictionary *)json enumerateKeysAndObjectsUsingBlock:^(id k, id v, __unused BOOL *stop) {
            if (![k isKindOfClass:NSString.class] || [k hasPrefix:@"_"]) return;
            NSString *uid = [CLDRegistry normalizeUID:k];   // non-uid keys (old username format) are ignored
            if (uid && [v isKindOfClass:NSDictionary.class]) clean[uid] = v;
        }];
        NSString *owner = [CLDRegistry normalizeUID:((NSDictionary *)json)[@"_owner"]];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (owner) [self->_db setObject:owner forKey:kSharedOwner];
            [CLDSettings.shared setObject:clean forKey:kSharedMap];
            [self indexNamesFrom:clean];
            CLDLog(@"registry: shared list %lu users", (unsigned long)clean.count);
            // 24.12 (337333): edits a refused publish left on this phone go out once per launch
            static BOOL tried;
            if (!tried && self.localMap.count && CLDAdminDeviceReady()) { tried = YES; [self publishNow]; }
        });
    }] resume];
}

- (void)noteViewedUser:(id)user {
    [self learnUser:user];
    NSString *uid = [self uidFromUser:user];
    if (!uid || [uid isEqualToString:[self currentUID]]) return;
    NSMutableDictionary *d = [NSMutableDictionary dictionaryWithObject:uid forKey:@"uid"];
    NSString *name = [self usernameFromUser:user];
    if (name) d[@"name"] = name;
    id nick = CLDKVC(user, @"nickname");
    if ([nick isKindOfClass:NSString.class]) d[@"nick"] = nick;
    // 19.12 (owner, Saved 332512: «в админ меню вместо айди должен показываться аккаунт, ник… айди тоже, снизу»): its picture
    for (NSString *k in @[@"avatarThumb", @"avatarMedium"]) {
        id urls = CLDKVC(CLDKVC(user, k), @"originURLList") ?: CLDKVC(CLDKVC(user, k), @"URLList");
        id u = [urls isKindOfClass:NSArray.class] ? [(NSArray *)urls firstObject] : nil;
        if ([u isKindOfClass:NSString.class] && [u hasPrefix:@"http"]) { d[@"avatar"] = u; break; }
    }
    if (d[@"avatar"]) {
        if (!_seenPictures || _seenPictures.count > 300) _seenPictures = [NSMutableDictionary dictionary];
        _seenPictures[uid] = d[@"avatar"];
    }
    _lastViewed = d;
}
- (NSString *)avatarURLForUID:(NSString *)uid { return uid ? _seenPictures[uid] : nil; }

#pragma mark - display names

static NSString *CLDNameKey(NSString *s) {
    s = [s stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return s.length >= 3 ? s : nil;   // very short names would match unrelated labels
}

- (BOOL)mayBeStyledUID:(NSString *)uid {
    NSSet *s;
    @synchronized (self) { s = _styledUIDs; }
    return uid && ([s containsObject:uid] || CLDSocialKnows(uid) || CLDPeerHas(uid));
}

// 0.98: visible names are checked again whenever the index learns someone (owner: «бейджи показываются когда
// сами захотят» — a name drawn before its account was known stayed plain until TikTok happened to redraw it).
NSString * const CLDRegistryNamesChangedNotification = @"CLDRegistryNamesChanged";
static void CLDAnnounceNames(void) {
    static BOOL queued;
    if (queued) return;
    queued = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        queued = NO;
        [CLDRegistry.shared snapshotNames];
        [NSNotificationCenter.defaultCenter postNotificationName:CLDRegistryNamesChangedNotification object:nil];
    });
}

- (void)snapshotNames {
    NSMutableSet *keys = [NSMutableSet set];
    for (NSString *k in _names) if (![k hasPrefix:@"@"]) [keys addObject:k];
    NSString *mine = CLDNameKey([CLDKVC([self currentUserModel], @"nickname") isKindOfClass:NSString.class] ? CLDKVC([self currentUserModel], @"nickname") : nil);
    if (mine) [keys addObject:mine];
    os_unfair_lock_lock(&gNameKeysLock);
    gNameKeys = keys;
    os_unfair_lock_unlock(&gNameKeysLock);
}
static NSSet<NSString *> *gAmbiguous;   // main thread only
- (BOOL)nameIsAmbiguous:(NSString *)k {
    if (!k) return NO;
    if (!gAmbiguous) gAmbiguous = [NSSet setWithArray:[_db arrayForKey:kAmbiguous] ?: @[]];
    return [gAmbiguous containsObject:k];
}
// A user model with a display name we decorate by name: another account wearing it makes the name ambiguous.
- (void)noteNickname:(NSString *)nick ofUser:(id)user {
    NSString *k = CLDNameKey(nick), *uid = [self uidFromUser:user];
    if (!k || !uid || [self nameIsAmbiguous:k]) return;
    NSString *known = _names[k];
    if (!known) {
        NSString *mine = CLDNameKey([CLDKVC([self currentUserModel], @"nickname") isKindOfClass:NSString.class] ? CLDKVC([self currentUserModel], @"nickname") : nil);
        if ([mine isEqualToString:k] && ![uid isEqualToString:[self currentUID]]) known = [self currentUID];
    }
    if (!known || [known isEqualToString:uid]) return;
    NSMutableArray *amb = [[_db arrayForKey:kAmbiguous] ?: @[] mutableCopy];
    [amb addObject:k];
    while (amb.count > 400) [amb removeObjectAtIndex:0];
    [_db setObject:amb forKey:kAmbiguous];
    gAmbiguous = [NSSet setWithArray:amb];
    [_names removeObjectForKey:k];
    [_db setObject:_names forKey:kNames];
    CLDLog(@"registry: display name shared by %@ and %@, matched by @handle only now", known, uid);
    CLDAnnounceNames();
}

// nick → uid and, 0.98, "@handle" → uid for every entry of `map` (the list's "name" field is the handle: lists
// such as reposts show only the @handle, and 0.94 learned it only from a user model met somewhere else first).
- (BOOL)addNamesFrom:(NSDictionary *)map {
    BOOL changed = NO;
    NSDictionary *before = [_names copy];
    for (NSString *uid in map) {
        NSDictionary *e = CLDDict(map[uid]);
        NSString *k = CLDNameKey([e[@"nick"] isKindOfClass:NSString.class] ? e[@"nick"] : nil);
        if (k && ![_names[k] isEqualToString:uid] && ![self nameIsAmbiguous:k]) { _names[k] = uid; changed = YES; }
        NSString *h = [e[@"name"] isKindOfClass:NSString.class] && [e[@"name"] length] ? e[@"name"] : nil;
        NSString *hk = h ? CLDNameKey([@"@" stringByAppendingString:h]) : nil;
        if (hk && ![_names[hk] isEqualToString:uid]) { _names[hk] = uid; changed = YES; }
    }
    // 23.12: two accounts of one list with the same name each took it from the other, so every reading of the list counted
    // as news and every name on screen was gone over again
    changed = changed && ![before isEqualToDictionary:_names];
    if (changed) { [_db setObject:_names forKey:kNames]; CLDAnnounceNames(); }
    return changed;
}

- (void)indexNamesFrom:(NSDictionary *)map {
    @synchronized (self) { _styledUIDs = [NSSet setWithArray:map.allKeys]; }
    [self addNamesFrom:map];
    CLDAnnounceNames();   // the list itself changed: styles of names already known may have too
}

// me.json (nick colours / frames without badges): only names, the styled set is the badge list's.
- (void)indexHandlesFrom:(NSDictionary *)map {
    if (!NSThread.isMainThread) { dispatch_async(dispatch_get_main_queue(), ^{ [self indexHandlesFrom:map]; }); return; }
    [self addNamesFrom:map];
}

void CLDAvatarLearnUser(id user, NSString *uid);   // CLDAvatarHook.x (0.105): avatar files → this user, for frames
- (void)learnUser:(id)user {
    if (!user || !NSThread.isMainThread) return;
    NSString *uid = [self uidFromUser:user];
    CLDAvatarLearnUser(user, uid);
    NSString *k = CLDNameKey([CLDKVC(user, @"nickname") isKindOfClass:NSString.class] ? CLDKVC(user, @"nickname") : nil);
    // 0.94 (owner: «в репостах не видно цвета ника и бейджей»): lists such as reposts show the @handle, not
    // the nickname — the handle is remembered too.
    id h = CLDKVC(user, @"uniqueID") ?: CLDKVC(user, @"uniqueId");
    NSString *hk = CLDNameKey([h isKindOfClass:NSString.class] ? [@"@" stringByAppendingString:h] : nil);
    if (uid && hk && ![_names[hk] isEqualToString:uid] && ([self badgesForUID:uid].count || CLDPeerHas(uid))) {
        [_names removeObjectsForKeys:[[_names allKeysForObject:uid] filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"SELF BEGINSWITH '@'"]]];
        _names[hk] = uid;
        [_db setObject:_names forKey:kNames];
        CLDAnnounceNames();
    }
    if (!uid || !k || [_names[k] isEqualToString:uid] || [self nameIsAmbiguous:k]) return;
    if (![self badgesForUID:uid].count && !CLDPeerHas(uid)) return;   // only styled users are worth remembering
    // A renamed user: the old nickname would now decorate whoever else carries it (the handle stays).
    [_names removeObjectsForKeys:[[_names allKeysForObject:uid] filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"NOT (SELF BEGINSWITH '@')"]]];
    _names[k] = uid;
    [_db setObject:_names forKey:kNames];
    CLDAnnounceNames();
}

- (BOOL)knowsDisplayName:(NSString *)text {
    return [self uidForDisplayName:text] != nil || [self nameIsAmbiguous:CLDNameKey(text)];
}
- (NSString *)uidForNickname:(NSString *)text {
    NSString *k = CLDNameKey(text);
    return k && ![self nameIsAmbiguous:k] ? _names[k] : nil;
}
- (NSString *)uidForDisplayName:(NSString *)text {
    NSString *k = CLDNameKey(text);
    if (!k || [self nameIsAmbiguous:k]) return nil;
    NSString *uid = _names[k];
    if (uid) return uid;
    if (![k hasPrefix:@"@"] && k.length <= 24 && [k rangeOfString:@" "].location == NSNotFound) {
        uid = _names[[@"@" stringByAppendingString:k]];   // a handle shown without its «@»
        if (uid) return uid;
    }
    // The logged-in account is always known, styled or not yet learned (re-read every 10 s:
    // this runs for every label text set, so it must stay cheap).
    static NSString *myNick, *myUID;
    static CFAbsoluteTime at;
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (now - at > 10) {
        at = now;
        id me = [self currentUserModel];
        id n = CLDKVC(me, @"nickname");
        myNick = CLDNameKey([n isKindOfClass:NSString.class] ? n : nil);
        myUID = [self uidFromUser:me];
    }
    return myNick && [myNick isEqualToString:k] ? myUID : nil;
}

#pragma mark - auto-publish

- (BOOL)hasPublishToken { return CLDAdminTokenNow([_db stringForKey:kToken]).length > 0; }
- (NSString *)adminTokenNow { return CLDAdminTokenNow([_db stringForKey:kToken]); }

- (void)setPublishToken:(NSString *)token {
    NSString *t = [token stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (t.length) [_db setObject:t forKey:kToken]; else [_db removeObjectForKey:kToken];
    _publishStatus = t.length ? CLDL(@"токен сохранён") : nil;
    if (t.length) [self publishNow];
}

- (NSString *)publishStatus { return _publishStatus; }

// Grants usually come in bursts; publish once, shortly after the last one.
- (void)schedulePublish {
    if (![self hasPublishToken] || _publishQueued) return;
    _publishQueued = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        self->_publishQueued = NO;
        [self publishNow];
    });
}

// One person's entry as the server has it now, with this phone's edit put in: `mine` against `base`, the entry the edit
// started from. An edit from before 24.12 has no base: then it only adds.
static NSDictionary *CLDMergeEntry(NSDictionary *fresh, NSDictionary *base, NSDictionary *mine) {
    NSMutableDictionary *out = [fresh mutableCopy] ?: [NSMutableDictionary dictionary];
    NSArray *lists = @[@"badges", @"frames", @"fonts", @"perms"], *dicts = @[@"grants", @"custom"];
    NSArray *(^list)(id) = ^NSArray *(id v) { return [v isKindOfClass:NSArray.class] ? v : @[]; };
    for (NSString *k in lists) {
        NSArray *b = list(base[k]), *m = list(mine[k]);
        NSMutableArray *f = [list(fresh[k]) mutableCopy];
        for (id x in m) if (![b containsObject:x] && ![f containsObject:x]) [f addObject:x];
        for (id x in b) if (![m containsObject:x]) [f removeObject:x];
        if (f.count || fresh[k] || mine[k]) out[k] = f;
    }
    for (NSString *k in dicts) {
        NSDictionary *b = CLDDict(base[k]), *m = CLDDict(mine[k]);
        NSMutableDictionary *f = [CLDDict(fresh[k]) mutableCopy];
        for (id x in m) if (base ? ![m[x] isEqual:b[x]] : !f[x]) f[x] = m[x];
        for (id x in b) if (!m[x]) [f removeObjectForKey:x];
        if (f.count || fresh[k] || mine[k]) out[k] = f;
    }
    NSMutableSet *rest = [NSMutableSet setWithArray:mine.allKeys];
    [rest addObjectsFromArray:base.allKeys ?: @[]];
    for (id k in rest) {
        if ([lists containsObject:k] || [dicts containsObject:k]) continue;
        if (base ? ![mine[k] isEqual:base[k]] && mine[k] != base[k] : !out[k]) out[k] = mine[k];
    }
    return out;
}

- (void)publishNow { [self publishTry:0]; }
- (void)publishNowThen:(void (^)(void))done { _published = [done copy]; [self publishTry:0]; }

- (void)publishFailed:(NSString *)status phone:(BOOL)phone {
    _publishStatus = status;
    _published = nil;
    CLDLog(@"registry: publish %@", status);
    [NSNotificationCenter.defaultCenter postNotificationName:CLDSettingsDidChangeNotification object:nil];
    if (!self.localMap.count) return;
    __weak typeof(self) ws = self;
    CLDAdminRefused(phone, status, ^{ [ws publishNow]; });
}

// 24.12 (337333): the list is read again right before it is written, only this phone's edits go into it, and the server is told
// which list they were put into (If-Match): what the bot or another admin gave meanwhile stays.
- (void)publishTry:(int)n {
    NSString *token = CLDAdminTokenNow([_db stringForKey:kToken]);
    NSString *su = [self serverURL];
    NSURL *api = su.length ? [NSURL URLWithString:su] : nil;
    if (!token.length) return;
    if (!api) { _publishStatus = CLDL(@"укажи «Сервер значков»"); return; }
    _publishStatus = CLDL(@"публикуется…");
    NSString *now = [su stringByAppendingFormat:@"%@t=%lld", [su containsString:@"?"] ? @"&" : @"?", (long long)(NSDate.date.timeIntervalSince1970 * 1000)];
    NSURLRequest *get = [NSURLRequest requestWithURL:[NSURL URLWithString:now] cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:20];
    __weak typeof(self) ws = self;
    [[NSURLSession.sharedSession dataTaskWithRequest:get completionHandler:^(NSData *data, NSURLResponse *resp, __unused NSError *err) {
        NSInteger code = [resp isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        id fresh = data && code == 200 ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            CLDRegistry *s = ws;
            if (!s) return;
            if (![fresh isKindOfClass:NSDictionary.class]) {
                [s publishFailed:code ? [NSString stringWithFormat:CLDL(@"ошибка %ld"), (long)code] : CLDL(@"Нет связи с сервером") phone:NO];
                return;
            }
            [s put:fresh read:data to:api token:token attempt:n];
        });
    }] resume];
}

- (void)put:(NSDictionary *)fresh read:(NSData *)read to:(NSURL *)api token:(NSString *)token attempt:(int)n {
    NSUInteger gen = _localGen;
    NSMutableDictionary *doc = [fresh mutableCopy];
    NSDictionary *base = CLDDict([_db objectForKey:kBaseMap]);
    [self.localMap enumerateKeysAndObjectsUsingBlock:^(id uid, id e, __unused BOOL *stop) {
        id from = base[uid];
        if ([CLDDict(e)[kDeleted] boolValue]) {
            // the person was taken off the list: what somebody gave them after that stays
            NSDictionary *left = [from isKindOfClass:NSDictionary.class] && [doc[uid] isKindOfClass:NSDictionary.class] ? CLDMergeEntry(doc[uid], from, @{}) : nil;
            if ([left[@"badges"] count] || [left[@"frames"] count]) doc[uid] = left; else [doc removeObjectForKey:uid];
            return;
        }
        doc[uid] = CLDMergeEntry([doc[uid] isKindOfClass:NSDictionary.class] ? doc[uid] : nil,
                                 [from isKindOfClass:NSDictionary.class] ? from : nil, CLDDict(e));
    }];
    NSString *o = [self ownerUID];
    if (o && !doc[o]) doc[o] = @{ @"badges": @[@"owner"], @"name": CLDOwnerUsername,
                                  @"grants": @{ @"owner": @{ @"by": o, @"byName": CLDOwnerUsername, @"at": @0 } } };
    if (o && !doc[@"_owner"]) doc[@"_owner"] = o;
    uint8_t sum[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(read.bytes, (CC_LONG)read.length, sum);
    NSMutableString *tag = [NSMutableString string];
    for (int i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) [tag appendFormat:@"%02x", sum[i]];
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:api cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:20];
    r.HTTPMethod = @"PUT";
    r.HTTPBody = [NSJSONSerialization dataWithJSONObject:doc options:NSJSONWritingSortedKeys error:nil];
    [r setValue:[@"Bearer " stringByAppendingString:token] forHTTPHeaderField:@"Authorization"];
    [r setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [r setValue:[NSString stringWithFormat:@"\"%@\"", tag] forHTTPHeaderField:@"If-Match"];
    __weak typeof(self) ws = self;
    CLDAdminSign(r);
    [[NSURLSession.sharedSession dataTaskWithRequest:r completionHandler:^(NSData *d, NSURLResponse *resp, __unused NSError *err) {
        NSInteger code = [resp isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        id ej = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        NSString *why = [ej isKindOfClass:NSDictionary.class] && [ej[@"error"] isKindOfClass:NSString.class] ? ej[@"error"] : @"";
        dispatch_async(dispatch_get_main_queue(), ^{
            CLDRegistry *s = ws;
            if (!s) return;
            if (code == 412 && n < 3) { [s publishTry:n + 1]; return; }   // someone wrote in between: read again
            CLDAdminNoteRefusal(code, ej);
            if (code != 200) {
                BOOL phone = code == 403 && ([why isEqual:@"device_required"] || [why isEqual:@"device"]);
                // 2.1.62: the badges that open the beta (and the own-gradient right, custom badges) take the owner's token only
                [s publishFailed:phone ? CLDL(@"нужно одобрить этот телефон")
                    : [why isEqual:@"owner_only"] ? CLDL(@"этот значок выдаёт только владелец: возьми токен в боте («токен админки»)")
                    : code == 401 ? CLDL(@"ошибка: токен не подходит")
                    : !code ? CLDL(@"Нет связи с сервером") : [NSString stringWithFormat:CLDL(@"ошибка %ld"), (long)code] phone:phone];
                return;
            }
            s->_publishStatus = CLDL(@"опубликовано");
            void (^told)(void) = s->_published;
            s->_published = nil;
            if (told) told();
            CLDLog(@"registry: published (%lu edits)", (unsigned long)s.localMap.count);
            // On the server now: it is the shared list, and nothing is left unpublished
            // (unless edited again meanwhile — that goes out with the next publish).
            if (s->_localGen == gen) {
                NSMutableDictionary *clean = [NSMutableDictionary dictionary];
                [doc enumerateKeysAndObjectsUsingBlock:^(id k, id v, __unused BOOL *stop) {
                    NSString *uid = [k isKindOfClass:NSString.class] && ![k hasPrefix:@"_"] ? [CLDRegistry normalizeUID:k] : nil;
                    if (uid && [v isKindOfClass:NSDictionary.class]) clean[uid] = v;
                }];
                [s->_db removeObjectForKey:kUIDMap];
                [s->_db removeObjectForKey:kBaseMap];
                [CLDSettings.shared setObject:clean forKey:kSharedMap];
                @synchronized (s) { s->_lastFeed = nil; }
            }
            [NSNotificationCenter.defaultCenter postNotificationName:CLDSettingsDidChangeNotification object:nil];
        });
    }] resume];
}

#pragma mark - own display choice

- (BOOL)isBadgeHidden:(NSString *)bid {
    NSArray *h = [_db arrayForKey:kHidden];
    return bid && [h containsObject:bid];
}

- (void)setBadge:(NSString *)bid hidden:(BOOL)hidden {
    if (!bid) return;
    NSMutableArray *h = [[_db arrayForKey:kHidden] ?: @[] mutableCopy];
    [h removeObject:bid];
    if (hidden) [h addObject:bid];
    [CLDSettings.shared setObject:h forKey:kHidden];
}

- (NSString *)pickedGradient {
    id n = [_db objectForKey:kGradPick];
    return [n isKindOfClass:NSString.class] && [(NSString *)n length] ? n : nil;
}

- (void)setPickedGradient:(NSString *)bid {
    [_db setObject:@(NSDate.date.timeIntervalSince1970) forKey:kGradPickAt];
    [CLDSettings.shared setObject:bid ?: @"" forKey:kGradPick];
}

- (BOOL)nickGradientOn { return [_db objectForKey:kGradOn] ? [_db boolForKey:kGradOn] : YES; }
- (BOOL)mayGradientUID:(NSString *)uid {
    uid = [CLDRegistry normalizeUID:uid];
    if (!uid) return NO;
    if ([self isOwnerUID:uid]) return YES;
    NSDictionary *e = [self entryForUID:uid handle:nil];
    id raw = e[@"badges"], perms = e[@"perms"];
    if ([raw isKindOfClass:NSArray.class] && [raw containsObject:@"nickgrad"]) return YES;
    if ([perms isKindOfClass:NSArray.class] && [perms containsObject:@"nickgrad"]) return YES;
    // 2.1.58 (owner: «кастомный [градиент] может только овнер и кастом-бейдж поставить, но оставь возможность отдельно выдавать»)
    // 15.12 (owner: «саппорты тоже могут ставить кастомный градиент»): the supporter badge gives it too
    for (NSString *b in [self validIDsIn:e uid:uid])
        if ([b isEqualToString:@"owner"] || [b isEqualToString:@"supporter"] || [self isCustomID:b]) return YES;
    return NO;
}
- (NSDictionary *)myOwnGradient {
    id g = [CLDSettings.shared objectForKey:@"nick.ownGrad"];
    return [g isKindOfClass:NSDictionary.class] ? g : nil;
}
- (void)setMyOwnGradient:(NSDictionary *)g {
    [CLDSettings.shared setObject:g forKey:@"nick.ownGrad"];   // a settings change repaints the nicknames
}
// {"c": ["#RRGGBB" ×2–5], "s": 0…20} → the stops, nil when it is not one
static NSArray<NSNumber *> *CLDOwnGradStops(id g, double *flow) {
    if (![g isKindOfClass:NSDictionary.class]) return nil;
    id c = g[@"c"];
    if (![c isKindOfClass:NSArray.class] || [c count] < 2 || [c count] > 5) return nil;
    NSMutableArray *out = [NSMutableArray array];
    for (id h in c) {
        if (![h isKindOfClass:NSString.class] || [h length] != 7 || ![h hasPrefix:@"#"]) return nil;
        unsigned v = 0;
        if (![[NSScanner scannerWithString:[h substringFromIndex:1]] scanHexInt:&v]) return nil;
        [out addObject:@(v)];
    }
    id sp = g[@"s"];
    double secs = [sp respondsToSelector:@selector(doubleValue)] ? [sp doubleValue] : 2.6;
    if (flow) *flow = secs < 0 ? 0 : MIN(secs, 20);
    return out;
}
- (void)setNickGradientOn:(BOOL)on { [CLDSettings.shared setBool:on forKey:kGradOn]; }

#pragma mark - styles

- (CLDUserStyle *)styleForUser:(id)user {
    NSString *uid = [self uidFromUser:user];
    CLDUserStyle *s = [self styleForUID:uid handle:[self usernameFromUser:user]];
    // 2.1.58: a frame alone (no badge, no colour) is learnt too — the frame is hung by its owner's picture (CLDAvatarHook)
    if (s || (uid && ![[self frameIDForUID:uid] isEqualToString:@"none"] && [self frameIDForUID:uid].length)) [self learnUser:user];
    return s;
}

- (CLDUserStyle *)styleForUID:(NSString *)uid {
    uid = [CLDRegistry normalizeUID:uid];
    // The logged-in owner is recognised by handle even before his uid was stored.
    NSString *handle = (uid && [uid isEqualToString:[self currentUID]]) ? [self currentUsername] : nil;
    return [self styleForUID:uid handle:handle];
}

- (CLDUserStyle *)styleForUID:(NSString *)uid handle:(NSString *)handle {
    uid = [CLDRegistry normalizeUID:uid];
    NSDictionary *e = [self entryForUID:uid handle:handle];
    NSDictionary *me = CLDSocialMe(uid), *rec = CLDSocialRec(uid);
    NSArray<CLDBadgeDef *> *peer = CLDPeerDefs(uid);   // 0.98: another mod's badges, after SkyTok's
    NSArray<NSNumber *> *mgGrad = CLDPeerGradient(uid);  // 2.1.7: the reference's nick colours
    if (!e && !me && !rec && !peer.count && !mgGrad.count) return nil;
    NSMutableArray<CLDBadgeDef *> *all = [NSMutableArray array];
    for (NSString *bid in e ? [self validIDsIn:e uid:uid] : @[]) [all addObject:[self defFor:bid entry:e]];
    // 0.45: the holder's own words for their custom badge (server-checked to be theirs).
    NSDictionary *own = [me[@"custom"] isKindOfClass:NSDictionary.class] ? me[@"custom"] : nil;
    for (CLDBadgeDef *d in all) {
        NSDictionary *c = d.custom ? own[d.bid] : nil;
        if (![c isKindOfClass:NSDictionary.class]) continue;
        if ([c[@"title"] length]) d.title = c[@"title"];
        if ([c[@"desc"] isKindOfClass:NSString.class]) d.desc = c[@"desc"];
        NSString *img = CLDSocialImageURL(c[@"img"]);
        if (img) d.imageURL = img;
        // 2.1.4: the holder's own two-colour gradient.
        NSArray *g = [c[@"grad"] isKindOfClass:NSArray.class] ? c[@"grad"] : nil;
        if (g.count == 2 && [g[0] isKindOfClass:NSString.class] && [g[1] isKindOfClass:NSString.class] && [g[0] length] == 7 && [g[1] length] == 7) {
            d.c1 = (uint32_t)strtoul([g[0] UTF8String] + 1, NULL, 16);
            d.c2 = (uint32_t)strtoul([g[1] UTF8String] + 1, NULL, 16);
        }
    }
    // 2.1.29: the creator badge in the two colours its holder chose (server-checked to be theirs)
    NSArray *og = [me[@"ownerGrad"] isKindOfClass:NSArray.class] ? me[@"ownerGrad"] : nil;
    if (og.count == 2 && [og[0] isKindOfClass:NSString.class] && [og[1] isKindOfClass:NSString.class] && [og[0] length] == 7 && [og[1] length] == 7)
        for (CLDBadgeDef *d in all) if ([d.bid isEqualToString:@"owner"] && !d.external) {
            d.c1 = (uint32_t)strtoul([og[0] UTF8String] + 1, NULL, 16);
            d.c2 = (uint32_t)strtoul([og[1] UTF8String] + 1, NULL, 16);
        }
    // 0.45: the order the user chose for their badges.
    NSArray *order = [me[@"order"] isKindOfClass:NSArray.class] ? me[@"order"] : nil;
    if (order.count) {
        [all sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(CLDBadgeDef *a, CLDBadgeDef *b) {
            NSUInteger ia = [order indexOfObject:a.bid], ib = [order indexOfObject:b.bid];
            return ia == ib ? NSOrderedSame : ia < ib ? NSOrderedAscending : NSOrderedDescending;
        }];
    }
    [all addObjectsFromArray:peer];
    NSString *colorHex = [me[@"color"] isKindOfClass:NSString.class] ? me[@"color"] : nil;
    if (!all.count && !colorHex && !rec && !mgGrad.count) return nil;

    BOOL mine = uid && [uid isEqualToString:[self currentUID]];
    CLDUserStyle *s = [CLDUserStyle new];
    s.uid = uid;
    if (CLDNickFontKnown(me[@"font"])) s.nickFont = me[@"font"];   // 2.1.78: the server takes it from supporters only
    NSMutableArray *shown = [NSMutableArray array], *ids = [NSMutableArray array];
    BOOL strict = [order containsObject:@"_v"];   // 0.73: the owner of the badges chose exactly these
    for (CLDBadgeDef *d in all) {
        if (mine && [self isBadgeHidden:d.bid]) continue;
        if (!mine && strict && !d.external && ![order containsObject:d.bid]) continue;
        [shown addObject:d]; [ids addObject:d.bid];
    }
    s.badges = shown;
    s.badgeIDs = ids;

    // Gradient: the badge granted most recently, unless this user picked another one
    // after that grant (a new badge's gradient takes over by default).
    // 2.1.54 (owner: «градиента нету ни у какого бейджа, кроме саппорта, девелопера, овнера, кастом»): only those badges
    // colour the nickname, and their holders (or a «nickgrad» grant) may set colours of their own instead.
    BOOL may = [self mayGradientUID:uid];
    // 2.1.58 (owner: «верни полностью: у каждого бейджа свой градиент»): every badge of the mod colours the nickname again
    BOOL (^gives)(CLDBadgeDef *) = ^BOOL(CLDBadgeDef *d) { return !d.external; };
    CLDBadgeDef *newest = nil;
    for (CLDBadgeDef *d in all)
        if (gives(d) && (!newest || [d.grantedAt ?: NSDate.distantPast compare:newest.grantedAt ?: NSDate.distantPast] != NSOrderedAscending)) newest = d;
    CLDBadgeDef *grad = newest;
    double ownFlow = 2.6;
    NSArray<NSNumber *> *ownStops = may ? CLDOwnGradStops(mine ? [self myOwnGradient] : me[@"ng"], &ownFlow) : nil;
    if (mine) {
        if (![self nickGradientOn]) grad = nil;
        else {
            NSString *pick = [self pickedGradient];
            double pickAt = [_db doubleForKey:kGradPickAt];
            // 18.12 (owner, Saved 326749; the kit 4/9: «устрани самопроизвольную замену выбранного градиента своего бейджа»):
            // the pick held only until a badge newer than it came (or the server wrote a grant's time again), and this phone
            // went back to the newest badge while every other phone kept the published pick («gp»). The pick holds now,
            // as everywhere else, while its badge is there.
            (void)pickAt;
            for (CLDBadgeDef *d in all) if (gives(d) && pick.length && [d.bid isEqualToString:pick]) { grad = d; break; }
        }
    } else {
        // 2.1.48 (owner: «с одного акка выбрал градиент саппорта, он показывает тот; с другого акка показывает не тот»): the
        // pick the holder published (me.json "gp", 2.1.42) was read by the patcher only; every other phone showed the newest
        // badge's gradient. Now it is the holder's pick everywhere.
        NSString *gp = [me[@"gp"] isKindOfClass:NSString.class] ? me[@"gp"] : nil;
        for (CLDBadgeDef *d in all) if (gives(d) && gp.length && [d.bid isEqualToString:gp]) { grad = d; break; }
    }
    s.nickFlow = -1;
    if (grad) { s.hasNickColor = YES; s.nickHex = grad.c1; s.nickHex2 = grad.c2; s.nickGradient = grad.c1 != grad.c2; }
    // 2.1.62 (owner: «цвет ника не меняется, если градиент уже есть, а он должен вырубать градиент»): a gradient its owner
    // turned off (by picking a colour) is off on every phone, the own gradient too.
    BOOL gradOff0 = mine ? ![self nickGradientOn] : [me[@"grad"] isKindOfClass:NSNumber.class] && ![me[@"grad"] boolValue];
    if (ownStops.count >= 2 && !gradOff0) {
        s.hasNickColor = YES;
        s.nickHex = ownStops.firstObject.unsignedIntValue;
        s.nickHex2 = ownStops.lastObject.unsignedIntValue;
        s.nickGradient = YES;
        s.nickStops = ownStops.count > 2 ? ownStops : nil;
        s.nickFlow = ownFlow;
        grad = grad ?: newest;   // «there is a gradient» for the plain-colour rule below
    }
    // A plain colour anyone may set for themselves (0.45); a badge gradient wins unless its owner
    // turned the gradient off ("grad": false).
    BOOL gradOff = mine ? ![self nickGradientOn] : [me[@"grad"] isKindOfClass:NSNumber.class] && ![me[@"grad"] boolValue];
    if (colorHex.length == 7 && (!grad || gradOff)) {
        unsigned hex = 0;
        [[NSScanner scannerWithString:[colorHex substringFromIndex:1]] scanHexInt:&hex];
        s.hasNickColor = YES; s.nickHex = hex; s.nickHex2 = hex; s.nickGradient = NO;
    }
    // 2.1.7: no colour of their own in SkyTok → the reference's (one stop: a plain colour; two: our «paint»; more: all stops).
    if (!s.hasNickColor && mgGrad.count && !(mine && ![self nickGradientOn] && mgGrad.count > 1)) {
        uint32_t first = mgGrad.firstObject.unsignedIntValue, last = mgGrad.lastObject.unsignedIntValue;
        s.hasNickColor = YES;
        s.nickHex = first;
        s.nickHex2 = mgGrad.count > 1 ? last : first;
        s.nickGradient = mgGrad.count > 1;
        s.nickStops = mgGrad.count > 2 ? mgGrad : nil;
    }
    // «Рекомендуемый» is a plate in the profile since 0.48 (CLDRecPlaque.x), not a badge.
    return s;
}

@end
