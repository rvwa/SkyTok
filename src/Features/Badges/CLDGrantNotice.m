// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// 2.1.19 (owner: «сделай, что когда тебе выдают рекомендовано, не рекомендовано или значок, тебе приходит уведомление»).
// The logged-in account's badges and its «рекомендовано» / «не рекомендовано» are compared with what this phone saw last
// (kept in the settings, per account). Something new: a card in the mod's style while TikTok is open, and a notification. The first look at an account only remembers what it has, so nobody gets a
// pile of notices for badges they already had. Checked every 30 s while TikTok is open (dictionary lookups only).
#import "../../UI/Components/CLDGlyph.h"
#import <UIKit/UIKit.h>
#import <UserNotifications/UserNotifications.h>
#import <objc/runtime.h>
#import "CLDRegistry.h"
#import "CLDSettings.h"
#import "CLDInfoCard.h"
#import "CLDTheme.h"
#import "CLDLoc.h"
#import "CLDLogger.h"

NSDictionary *CLDSocialRec(NSString *uid);
BOOL CLDSocialRecIsBad(NSDictionary *rec);
BOOL CLDModDisabled(void);

static NSString *CLDRecState(NSDictionary *rec) {
    if (![rec isKindOfClass:NSDictionary.class]) return @"none";
    return CLDSocialRecIsBad(rec) ? @"bad" : @"good";
}

// 24.12 (owner, Saved 337326: «в системные уведомления приходит, какой бейдж выдали, когда выдали, кто выдал и что бейдж
// означает»): the notice goes to the phone's own notifications too. With TikTok open iOS asks TikTok's delegate whether to
// show it and TikTok knows nothing of ours, so for ours alone the answer is «into the list, no banner»: the card is on screen.
static NSString * const kGrantPrefix = @"skytok.grant.";
static BOOL gMayNotify;
static void CLDAskMayNotify(void) {
    [UNUserNotificationCenter.currentNotificationCenter getNotificationSettingsWithCompletionHandler:^(UNNotificationSettings *st) {
        BOOL ok = st.authorizationStatus == UNAuthorizationStatusAuthorized || st.authorizationStatus == UNAuthorizationStatusProvisional;
        dispatch_async(dispatch_get_main_queue(), ^{ gMayNotify = ok; });
    }];
}
static void CLDLetOursIn(void) {
    static NSMutableSet *done;
    id del = UNUserNotificationCenter.currentNotificationCenter.delegate;
    Class c = object_getClass(del);
    if (!c) return;
    if (!done) done = [NSMutableSet set];
    if ([done containsObject:c]) return;
    [done addObject:c];
    SEL sel = @selector(userNotificationCenter:willPresentNotification:withCompletionHandler:);
    typedef void (*Ask)(id, SEL, UNUserNotificationCenter *, UNNotification *, void (^)(UNNotificationPresentationOptions));
    Method m = class_getInstanceMethod(c, sel);
    Ask usual = m ? (Ask)method_getImplementation(m) : NULL;
    IMP ours = imp_implementationWithBlock(^(id me, UNUserNotificationCenter *nc, UNNotification *n, void (^say)(UNNotificationPresentationOptions)) {
        if ([n.request.identifier hasPrefix:kGrantPrefix]) { say(UNNotificationPresentationOptionList); return; }
        if (usual) usual(me, sel, nc, n, say); else say(UNNotificationPresentationOptionNone);
    });
    if (!class_addMethod(c, sel, ours, m ? method_getTypeEncoding(m) : "v@:@@@?")) method_setImplementation(m, ours);
}
static void CLDTellUser(NSString *title, NSString *body, NSArray<NSString *> *details, NSString *symbol, UIColor *tint) {
    BOOL open = UIApplication.sharedApplication.applicationState == UIApplicationStateActive;
    if (open) [CLDInfoCard showWithIcon:[UIImage cld_symbol:symbol size:64 weight:UIImageSymbolWeightSemibold] tint:tint title:title body:body details:details];
    if (!gMayNotify) return;
    if (open) CLDLetOursIn();
    UNMutableNotificationContent *c = [UNMutableNotificationContent new];
    c.title = title;
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    if (body.length) [lines addObject:body];
    [lines addObjectsFromArray:details ?: @[]];
    c.body = [lines componentsJoinedByString:@"\n"];
    if (!open) c.sound = UNNotificationSound.defaultSound;
    UNNotificationRequest *r = [UNNotificationRequest requestWithIdentifier:[kGrantPrefix stringByAppendingString:NSUUID.UUID.UUIDString] content:c trigger:nil];
    [UNUserNotificationCenter.currentNotificationCenter addNotificationRequest:r withCompletionHandler:^(NSError *e) {
        if (e) CLDLog(@"grant notice: not taken by iOS (%@)", e.localizedDescription);
    }];
}
// who gave it and when, as the server's list has it
static NSArray<NSString *> *CLDGrantFacts(CLDBadgeDef *d) {
    NSMutableArray<NSString *> *out = [NSMutableArray array];
    NSString *by = d.grantedBy;
    if (by.length) {
        BOOL handle = [by rangeOfCharacterFromSet:NSCharacterSet.uppercaseLetterCharacterSet].location == NSNotFound && ![by containsString:@" "];
        [out addObject:[NSString stringWithFormat:CLDL(@"Выдал: %@"), handle && ![by hasPrefix:@"@"] ? [@"@" stringByAppendingString:by] : by]];
    }
    if (d.grantedAt && d.grantedAt.timeIntervalSince1970 > 1e9)
        [out addObject:[NSString stringWithFormat:CLDL(@"Когда: %@"), [NSDateFormatter localizedStringFromDate:d.grantedAt dateStyle:NSDateFormatterLongStyle
                                                                                                timeStyle:NSDateFormatterShortStyle]]];
    return out;
}

static void CLDGrantCheck(void) {
    CLDRegistry *reg = CLDRegistry.shared;
    NSString *uid = reg.currentUID;
    if (!uid.length) return;
    NSArray<NSString *> *now = [reg badgesForUID:uid] ?: @[];
    NSDictionary *rec = CLDSocialRec(uid);
    NSString *recNow = CLDRecState(rec);
    NSString *key = [@"notice.seen." stringByAppendingString:uid];
    NSDictionary *seen = [CLDSettings.shared objectForKey:key];
    if (![seen isKindOfClass:NSDictionary.class]) {
        // the first look at this account: remember only (the lists may still be loading: wait for some data)
        if (!now.count && !rec && CACurrentMediaTime() < 40) return;
        [CLDSettings.shared setQuietObject:@{ @"badges": now, @"rec": recNow } forKey:key];
        return;
    }
    // in the background without the right to notify nobody would learn of it: it waits for TikTok to be opened
    if (!gMayNotify && UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    NSArray *had = [seen[@"badges"] isKindOfClass:NSArray.class] ? seen[@"badges"] : @[];
    NSString *recHad = [seen[@"rec"] isKindOfClass:NSString.class] ? seen[@"rec"] : @"none";
    BOOL changed = NO;
    for (NSString *bid in now) {
        if ([had containsObject:bid]) continue;
        changed = YES;
        CLDBadgeDef *d = nil;
        for (CLDBadgeDef *x in [reg badgeDefsForUID:uid]) if ([x.bid isEqualToString:bid]) { d = x; break; }
        if (!d) d = [reg badgeForID:bid];
        NSString *name = d.title.length ? d.title : bid;
        CLDLog(@"grant notice: new badge %@", bid);
        CLDTellUser([NSString stringWithFormat:CLDL(@"Тебе выдали бейдж «%@»"), name],
                    d.desc.length ? [NSString stringWithFormat:CLDL(@"Что означает: %@"), d.desc] : nil, CLDGrantFacts(d),
                    d.symbol.length ? d.symbol : @"star.circle.fill", CLDTheme.shared.accentBright);
    }
    if (had.count != now.count) changed = YES;
    if (![recNow isEqualToString:recHad]) {
        changed = YES;
        NSString *reason = [rec[@"reason"] isKindOfClass:NSString.class] ? rec[@"reason"] : @"";
        if ([recNow isEqualToString:@"good"])
            CLDTellUser(CLDL(@"Тебе дали «Рекомендовано»"), reason.length ? [NSString stringWithFormat:CLDL(@"Причина: %@"), reason] : CLDL(@"Администрация SkyTok отметила этот аккаунт как хороший."),
                        nil, @"checkmark.seal.fill", CLDTheme.shared.accentBright);
        else if ([recNow isEqualToString:@"bad"])
            CLDTellUser(CLDL(@"Тебе поставили «Не рекомендовано»"), reason.length ? [NSString stringWithFormat:CLDL(@"Причина: %@"), reason] : CLDL(@"Администрация SkyTok отметила этот аккаунт как плохой."),
                        nil, @"minus.circle.fill", UIColor.systemRedColor);
        CLDLog(@"grant notice: rec %@ → %@", recHad, recNow);
    }
    if (changed) [CLDSettings.shared setQuietObject:@{ @"badges": now, @"rec": recNow } forKey:key];
}

@interface CLDGrantClock : NSObject
@end
@implementation CLDGrantClock
+ (void)tick:(__unused NSTimer *)t { CLDAskMayNotify(); @try { CLDGrantCheck(); } @catch (__unused NSException *e) {} }
@end

__attribute__((constructor)) static void CLDGrantNoticeInit(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (CLDModDisabled()) return;
        NSTimer *t = [NSTimer timerWithTimeInterval:30 target:CLDGrantClock.class selector:@selector(tick:) userInfo:nil repeats:YES];
        t.tolerance = 5;
        [NSRunLoop.mainRunLoop addTimer:t forMode:NSRunLoopCommonModes];
        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(__unused NSNotification *n) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [CLDGrantClock tick:nil]; });
        }];
    });
}
