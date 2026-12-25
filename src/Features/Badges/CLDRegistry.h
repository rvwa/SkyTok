// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// CLDRegistry — skytok cosmetic identity: which TikTok account has which badges.
//
// Keyed by the TikTok account uid (AWEUserModel.userID) — a username can change, the
// uid cannot. Sources, merged (local wins): the panel's map on a granting device, and
// the shared list every skytok install downloads from CLDBadgesFeedURL (badges.json in
// a Cloudflare Worker, server/badges-worker). With a server token saved in the panel, every change is
// published to that file automatically; the token lives only on that device.
//
// Every badge carries its own nickname gradient. A user may show the gradient of any
// badge they have (default: the badge granted most recently) or none at all.
//
// Roles. owner (@nebeesny) may grant everything and create custom badges; a holder of
// the `developer` badge may grant every ordinary badge but not owner / developer /
// custom ones. The rule is enforced when ANY device reads the list, not only in the
// panel: a privileged grant (owner, developer, custom) counts only when its recorded
// granter is the owner uid published in the file ("_owner"); anything else is dropped.
// shortcut: the granter field is as trustworthy as the server write token — anyone who
// holds that token can forge it; upgrade to owner-signed grants (P-256, key in the
// owner's keychain, public key baked into the build) if tokens are handed to others.
//
// File format (per uid):
//   {"badges":[ids], "name":"handle", "nick":"display name",
//    "grants":{bid:{"by":uid,"byName":"handle","at":unix}},
//    "custom":{cid:{"title":…, "desc":…}}}
// plus top-level "_owner": uid. Old files (beta/early ids, "nicks" colours) migrate on read.
#import <UIKit/UIKit.h>

// 0.98: posted (coalesced) when the name index learned someone or the badge list changed.
extern NSString * const CLDRegistryNamesChangedNotification;

@interface CLDBadgeDef : NSObject
@property (nonatomic, copy) NSString *bid;      // "owner" / "developer" / "c1730…" (custom)
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *desc;
@property (nonatomic, copy) NSString *symbol;   // SF Symbol name
@property (nonatomic) uint32_t c1, c2;          // chip + nickname gradient
@property (nonatomic) BOOL custom;
@property (nonatomic, copy) NSString *grantedBy;   // @handle of the granter, when known
@property (nonatomic, strong) NSDate *grantedAt;   // nil for legacy grants
@property (nonatomic, copy) NSString *imageURL;    // custom badge picture (https), nil → the symbol
@property (nonatomic) BOOL hasTint;                // 0.98: the picture is painted with tintHex (the reference «colour»)
@property (nonatomic) uint32_t tintHex;
@property (nonatomic) BOOL external;               // 0.98: another mod's badge (the reference) — never colours the nick
@end

// 0.98: badges another TikTok mod (the reference, margy.narez.xyz) gives an account — read from its public list at
// runtime, shown beside SkyTok's (CLDPeerBadges.m). Nothing of the reference is bundled.
NSArray<CLDBadgeDef *> *CLDPeerDefs(NSString *uid);
BOOL CLDPeerHas(NSString *uid);
NSArray<NSNumber *> *CLDPeerGradient(NSString *uid);   // 2.1.7: the reference's nick colours (RRGGBB numbers), nil if none

@interface CLDUserStyle : NSObject
@property (nonatomic, copy) NSArray<CLDBadgeDef *> *badges;   // the ones to draw, catalog order
@property (nonatomic, copy) NSArray<NSString *> *badgeIDs;
@property (nonatomic) BOOL hasNickColor;
@property (nonatomic) uint32_t nickHex;
@property (nonatomic) uint32_t nickHex2;      // second gradient stop
@property (nonatomic) BOOL nickGradient;      // YES → horizontal nickHex→nickHex2 gradient
@property (nonatomic, copy) NSArray<NSNumber *> *nickStops;   // 2.1.7: 3+ stops (the reference), nickHex/nickHex2 = first/last
@property (nonatomic) double nickFlow;
@property (nonatomic, copy) NSString *nickFont;   // 2.1.78: me.json "font" (supporters), CLDNickFont.m        // 2.1.54: seconds of one colour pass; 0 = still, <0 = the default
@property (nonatomic, copy) NSString *uid;
@end

extern NSString * const CLDOwnerUsername;       // "nebeesny" (владелец @nebeesny «небесный»)
extern NSString * const CLDBadgesFeedURL;       // default badges server URL; empty → local only

@interface CLDRegistry : NSObject
+ (instancetype)shared;

- (CLDBadgeDef *)badgeForID:(NSString *)bid;    // catalog badges only
- (NSArray<NSString *> *)catalogIDs;            // display order
- (BOOL)isPrivileged:(NSString *)bid;           // owner / developer / custom
- (CLDUserStyle *)styleForUser:(id)userModel;   // nil when the user has no skytok style
- (CLDUserStyle *)styleForUID:(NSString *)uid;  // same, when only the uid is known

- (NSString *)usernameFromUser:(id)user;        // lowercased @handle without "@"; nil if unknown
- (NSString *)uidFromUser:(id)user;             // AWEUserModel.userID as a string; nil if unknown
- (id)currentUserModel;                         // logged-in AWEUserModel, nil if logged out
- (NSString *)currentUsername;                  // logged-in account's @handle
- (NSString *)currentUID;
- (BOOL)isOwnerCurrent;
- (BOOL)isDeveloperCurrent;                     // logged-in account holds a valid developer badge
- (BOOL)canGrant:(NSString *)bid;               // for the logged-in account
- (BOOL)canCreateCustom;                        // owner only

// Granted to a uid (validated, migrated), catalog order then custom ones.
- (NSArray<CLDBadgeDef *> *)badgeDefsForUID:(NSString *)uid;
- (NSArray<NSString *> *)badgesForUID:(NSString *)uid;
// 2.1.4: frames given through the bot / admin panel (badges.json entry "frame", e.g. "rays").
- (NSArray<NSString *> *)framesForUID:(NSString *)uid;   // 2.1.48: frames the account holds ("rays", "catears", "catears2")
- (NSString *)frameIDForUID:(NSString *)uid;               // the one it wears
- (NSArray<NSString *> *)fontsForUID:(NSString *)uid;      // 2.1.79: nick fonts given by a promo code
- (NSDictionary *)frameInfoForUID:(NSString *)uid;   // {frame, at?, by?}
- (BOOL)anyFrames;
- (NSString *)framesSignature;   // 19.12: who holds which frame, as one string (a changed list redraws the avatars)
- (BOOL)setFrame:(NSString *)frameID forUID:(NSString *)uid name:(NSString *)name;   // nil = take it away
- (NSString *)nameForUID:(NSString *)uid;       // last known @handle, for display
- (NSString *)nickForUID:(NSString *)uid;
- (NSString *)uidForUsername:(NSString *)handle;
- (BOOL)setCustomBadge:(NSString *)cid title:(NSString *)title desc:(NSString *)desc forUID:(NSString *)uid;   // 0.84   // 0.84: from fresh server names / the list / people seen
- (BOOL)setBadge:(NSString *)bid granted:(BOOL)on forUID:(NSString *)uid name:(NSString *)name nick:(NSString *)nick note:(NSString *)note;       // last known display name (admin panel search)
- (NSDate *)lastGrantForUID:(NSString *)uid;    // the newest grant, nil if unknown
- (NSString *)granterSummaryForUID:(NSString *)uid;   // "выдал @x" (most recent grant), nil if unknown

// Panel (owner / developer)
- (NSArray<NSString *> *)allUIDs;               // every uid with an entry (local ∪ shared)
- (BOOL)setBadge:(NSString *)bid granted:(BOOL)on forUID:(NSString *)uid name:(NSString *)name nick:(NSString *)nick;
- (BOOL)setFrame:(NSString *)fid granted:(BOOL)on forUID:(NSString *)uid name:(NSString *)name;   // 2.1.54: badges.json entry "frames"
- (NSString *)createCustomBadgeTitled:(NSString *)title desc:(NSString *)desc forUID:(NSString *)uid
                                 name:(NSString *)name nick:(NSString *)nick;   // nil if not allowed
- (void)removeUID:(NSString *)uid;              // owner only
- (NSString *)exportJSON;                       // the shared-list file
- (void)refreshShared;                          // re-download CLDBadgesFeedURL
- (void)noteViewedUser:(id)user;                // remembers the last opened profile (for granting)
@property (nonatomic, readonly) NSDictionary *lastViewed;   // {"uid","name","nick","avatar"} or nil
// 19.12: the picture of a profile opened in this launch (its TikTok address), for the admin's sheet; nil if not seen
- (NSString *)avatarURLForUID:(NSString *)uid;

// Display-name → uid for styled users, so any label showing a styled user's name
// (likes list, followers, reposts…) can be decorated. Learned as users are seen.
- (NSString *)uidForDisplayName:(NSString *)text;
- (BOOL)knowsDisplayName:(NSString *)text;               // 24.12: some styled account has this name (others may share it)
- (NSString *)uidForNickname:(NSString *)text;           // 24.12: by the nickname alone, never by a handle that reads the same
- (void)learnUser:(id)user;
- (void)snapshotNames;                                   // 2.1.48: display-name keys for CLDRegistryKnowsName
- (void)noteNickname:(NSString *)nick ofUser:(id)user;  // 2.1.48: the same display name on another account → ambiguous
- (void)indexHandlesFrom:(NSDictionary *)map;   // 0.98: me.json names/handles → uid (styled set untouched)
// Any thread, cheap: is this uid in the downloaded badge list (worth learning its name)?
- (BOOL)mayBeStyledUID:(NSString *)uid;

// Auto-publish (granting device only)
- (BOOL)hasPublishToken;
- (NSString *)adminTokenNow;                    // 22.12: the write token for admin calls (the stand-in while this phone is approved)
- (void)setPublishToken:(NSString *)token;      // empty → forget
- (NSString *)publishStatus;                    // last result, for the panel
- (void)publishNow;
- (void)publishNowThen:(void (^)(void))done;   // told when it got through; a refusal shows its own card
// Owner: give custom badge `cid` of `uid` a picture (square-cropped to 96 px PNG, uploaded to
// the badges server next to badges.json). done(ok, message) on the main queue.
- (void)setImage:(UIImage *)image forCustomBadge:(NSString *)cid uid:(NSString *)uid done:(void (^)(BOOL ok, NSString *msg))done;
- (NSArray<CLDBadgeDef *> *)customDefsForUID:(NSString *)uid;
- (NSString *)serverURL;                         // override (badges.serverURL) or CLDBadgesFeedURL
- (void)setServerURL:(NSString *)url;           // https only; empty → default

// The logged-in user's own display choice.
- (BOOL)isBadgeHidden:(NSString *)bid;
- (void)setBadge:(NSString *)bid hidden:(BOOL)hidden;
- (NSString *)pickedGradient;                   // bid whose gradient the nick uses; nil → default
- (void)setPickedGradient:(NSString *)bid;
- (BOOL)nickGradientOn;
// 2.1.54 (owner): a gradient of one's own (2–3 colours and the flow speed) — supporter, developer, owner, a custom badge,
// or the «nickgrad» grant. No other badge colours the nickname.
- (BOOL)mayGradientUID:(NSString *)uid;
- (NSDictionary *)entryForUID:(NSString *)uid handle:(NSString *)handle;   // the raw badges.json entry (local first)
- (NSDictionary *)myOwnGradient;                // {"c": ["#RRGGBB"…], "s": seconds} or nil
- (void)setMyOwnGradient:(NSDictionary *)g;     // nil clears it
- (void)setNickGradientOn:(BOOL)on;

+ (NSString *)normalizeUsername:(NSString *)raw;  // trims, strips "@", lowercases; nil if empty
+ (NSString *)normalizeUID:(NSString *)raw;       // digits only; nil if none
@end

BOOL CLDRegistryKnowsName(NSString *nick);   // 2.1.48: any thread; a display name the registry decorates by name
