// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// Ghost mode (feature.ghost) and kept deleted messages (feature.keepDeleted).
//
// Ghost — others do not see that you read their messages, watched their story, opened
// their profile, are typing or are online. Each is TikTok's own report call, switched
// off at the call (signatures from the 47.5.0 class-dump; nothing is faked):
//   read        -[TIMMessageMarkAsReadOperator …sendToServer:] → NO: the chat is read here
//               (badge clears), the server — and so the sender's «Просмотрено» — is not told;
//               p_sendBatchMarkReadRequestWithUpdate:… skipped.
//   typing      -[TIM(O)InputStatusManager sendInputStatusWithConversationID:inputStatus:]
//   online      -[AWEIMActivityStatusReportManager] report* / p_enableReportOnlineStatus
//   story       +[TTKStoryNetworkService reportStoryViewedWithStoryID:…] (viewer list)
//   profile     -[TTKProfileViewsVisitor reportProfileView] + its "should report" gates
// Read live: switching it off lets the next read / typing / visit through as usual.
// Trade-off: with ghost on, other devices of this account keep chats unread.
//
// Deleted messages — a message the sender took back ("unsent") stays in the chat, drawn
// at 45 % opacity. TikTok builds a recalled message as a placeholder:
//   +[AWEIMMessageConvertor p_createIMMessageFromContentDict:…isRecalled:YES] (from storage),
//   -[AWEIMMessage setRecalled:YES] (live, while the chat is open).
// Both keep the real message when it still has its content and was not sent by you; its
// id goes into a small persisted set so it stays marked after a relaunch.
//
// VERIFY ON DEVICE: whether the server keeps the content of a recalled message (the log
// says "deleted: kept" / "deleted: no content").
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <os/lock.h>
#import "CLDSafeKV.h"
#import "CLDSettings.h"
#import "CLDAvatarHook.h"
#import "CLDLogger.h"
#import "CLDRegistry.h"

// «Прочитать всё» (CLDReadAll) is an explicit request to read on the server: the ghost mode
// stands aside for a few seconds while it runs.
static CFAbsoluteTime gGhostPausedUntil = 0;
void CLDGhostPause(double seconds) { gGhostPausedUntil = CFAbsoluteTimeGetCurrent() + seconds; }

static BOOL CLDGhostOn(void) {
    if (CFAbsoluteTimeGetCurrent() < gGhostPausedUntil) return NO;
    return [CLDSettings.shared boolForKey:@"feature.ghost"];
}
// 0.83 (owner: «сделай режим призрака более расширенным — выбирать, на что он действует»): every
// kind has its own switch, ghost.<kind>; never set = on (the ghost as it always was).
static BOOL CLDGhostFor(NSString *kind) {
    if (!CLDGhostOn()) return NO;
    id v = [CLDSettings.shared objectForKey:[@"ghost." stringByAppendingString:kind]];
    // 2.1.54 (owner: «не сохраняются просмотренные видео в недавно просмотренных»): hiding video views drops the play's
    // stats request, and TikTok's watch history is written from that very request. It is off unless switched on itself.
    if (!v && [kind isEqualToString:@"views"]) return NO;
    return !v || [v boolValue];
}

// The IM SDK's read operator, as last seen at work (weak) — CLDReadAll asks it to mark every
// conversation read (-clientMarkAllConversationsAsReadWithSendToServer:).
static __weak id gReadOperator;
id CLDGhostReadOperator(void) { return gReadOperator; }
static BOOL CLDKeepDeleted(void) { return [CLDSettings.shared boolForKey:@"feature.keepDeleted"]; }

static void CLDGhostNote(NSString *what) {
    static NSMutableSet *seen;   // the IM SDK calls from its own queues too
    static os_unfair_lock lock = OS_UNFAIR_LOCK_INIT;
    os_unfair_lock_lock(&lock);
    if (!seen) seen = [NSMutableSet set];
    BOOL known = [seen containsObject:what];
    if (!known) [seen addObject:what];
    os_unfair_lock_unlock(&lock);
    if (known) return;   // once per kind per launch
    CLDLog(@"ghost: %@ not sent", what);
}

#pragma mark - read

%hook TIMMessageMarkAsReadOperator
- (void)clientMarkConversationAsRead:(id)c sendToServer:(BOOL)server {
    gReadOperator = self;
    if (server && CLDGhostFor(@"read")) { CLDGhostNote(@"read"); server = NO; }
    %orig(c, server);
}
- (void)clientMarkConversationAsRead:(id)c tillMessagePullIndex:(long long)idx serverMessageID:(long long)mid sendToServer:(BOOL)server {
    gReadOperator = self;
    if (server && CLDGhostFor(@"read")) { CLDGhostNote(@"read"); server = NO; }
    %orig(c, idx, mid, server);
}
- (long long)clientMarkAllConversationsAsReadWithSendToServer:(BOOL)server {
    gReadOperator = self;
    if (server && CLDGhostFor(@"read")) { CLDGhostNote(@"read all"); server = NO; }
    return %orig(server);
}
- (void)clientBatchMarkConversationsAsRead:(id)c sendToServer:(BOOL)server {
    gReadOperator = self;
    if (server && CLDGhostFor(@"read")) { CLDGhostNote(@"read"); server = NO; }
    %orig(c, server);
}
- (void)p_clientUpdateReadIndexWithEntry:(id)e context:(id)ctx currentReadIndex:(long long)ri currentContentReadIndex:(long long)cri oldFakeUnreadCount:(long long)n sendToServer:(BOOL)server {
    gReadOperator = self;
    if (server && CLDGhostFor(@"read")) { CLDGhostNote(@"read"); server = NO; }
    %orig(e, ctx, ri, cri, n, server);
}
- (void)p_clientBatchUpdateReadIndexWithUpdate:(id)u context:(id)ctx cidToOldFakeUnreadCountMap:(id)map sendToServer:(BOOL)server {
    gReadOperator = self;
    if (server && CLDGhostFor(@"read")) { CLDGhostNote(@"read"); server = NO; }
    %orig(u, ctx, map, server);
}
- (void)p_sendBatchMarkReadRequestWithUpdate:(id)u context:(id)ctx cidToOldFakeUnreadCountMap:(id)map {
    if (CLDGhostFor(@"read")) { CLDGhostNote(@"read batch"); return; }
    %orig;
}
%end

#pragma mark - typing

%hook TIMInputStatusManager
- (void)sendInputStatusWithConversationID:(id)cid inputStatus:(int)status {
    if (CLDGhostFor(@"typing")) { CLDGhostNote(@"typing"); return; }
    %orig;
}
%end

%hook TIMOInputStatusManager
- (void)sendInputStatusWithConversationID:(id)cid inputStatus:(int)status {
    if (CLDGhostFor(@"typing")) { CLDGhostNote(@"typing"); return; }
    %orig;
}
%end

#pragma mark - the last gate before the network (read, typing)

// 22.12 (owner: «призрак — 1в1 как в эталоне»): the reference stops these two where every message request leaves the phone,
// whatever part of the app asked for it (requests from strangers go a way of their own, past the hooks above). Here HTTP and
// WebSocket share one way out, -[TIMPBAutoFallbackRequest send]; the kind is read from the request's body, never its text.
// A stopped request ends as TikTok's own cancelled one, so whoever waits for it goes on.
static NSString *CLDOutgoingKind(id request) {
    static NSArray<NSString *> *reads;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        reads = @[@"hasMarkConversationReadBody", @"hasBatchMarkReadBody", @"hasMarkStrangerConversationReadBody",
                  @"hasMarkStrangerAllConversationReadBody", @"hasMarkMultiStrangerConversationReadBody"];
    });
    BOOL (^flag)(id, NSString *) = ^BOOL(id o, NSString *k) {
        SEL sel = NSSelectorFromString(k);
        return [o respondsToSelector:sel] && ((BOOL (*)(id, SEL))objc_msgSend)(o, sel);
    };
    SEL ro = @selector(requestObject), bo = @selector(body);
    id obj = [request respondsToSelector:ro] ? ((id (*)(id, SEL))objc_msgSend)(request, ro) : nil;
    if (!flag(obj, @"hasBody") || ![obj respondsToSelector:bo]) return nil;
    id body = ((id (*)(id, SEL))objc_msgSend)(obj, bo);
    if (flag(body, @"hasSendInputStatusBody")) return @"typing";
    for (NSString *k in reads) if (flag(body, k)) return @"read";
    return nil;
}

%group GhostGate
%hook TIMPBAutoFallbackRequest
- (void)send {
    NSString *kind = nil;
    if (CLDGhostOn()) @try { kind = CLDOutgoingKind(self); } @catch (__unused NSException *e) {}
    if (!kind || !CLDGhostFor(kind)) { %orig; return; }
    CLDGhostNote([kind stringByAppendingString:@" (request)"]);
    id me = self;
    NSError *cancelled = [NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorCancelled userInfo:nil];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        ((void (*)(id, SEL, id, id))objc_msgSend)(me, @selector(callFailureBlockWithError:errorObj:), cancelled, nil);
    });
}
%end
%end

// a «read» stopped here is not put aside to be sent later (the reference denies its retries as well)
%group GhostRetry
%hook TIMAutoRetryMarkReadHandler
- (void)saveFailedRequest:(id)request {
    if (CLDGhostFor(@"read")) return;
    %orig;
}
%end
%end

#pragma mark - online

%hook AWEIMActivityStatusReportManager
- (BOOL)p_enableReportOnlineStatus {
    return CLDGhostFor(@"online") ? NO : %orig;
}
- (void)p_reportOnlineIfNeededWithScene:(unsigned long long)scene {
    if (CLDGhostFor(@"online")) { CLDGhostNote(@"online"); return; }
    %orig;
}
- (void)p_reportActivityStatusIfNeededWithParams:(id)params {
    if (CLDGhostFor(@"online")) { CLDGhostNote(@"online"); return; }
    %orig;
}
- (void)p_reportActivityStatusWithParams:(id)params {
    if (CLDGhostFor(@"online")) { CLDGhostNote(@"online"); return; }
    %orig;
}
- (void)reportActivityStatusForRegularIfNeeded {
    if (CLDGhostFor(@"online")) return;
    %orig;
}
- (void)reportActivityStatusForColdLaunchIfNeeded {
    if (CLDGhostFor(@"online")) return;
    %orig;
}
- (void)reportActivityStatusForSwitchAccountIfNeeded {
    if (CLDGhostFor(@"online")) return;
    %orig;
}
%end

// The request itself (0.42 check): any caller that skips the manager above still stops here.
%hook AWEIMActivityStatusReportNetworkService
+ (void)requestReportCurrentUserActivityStatusWithType:(unsigned long long)type sceneType:(unsigned long long)scene onCompletion:(id)completion {
    if (CLDGhostFor(@"online")) { CLDGhostNote(@"online (request)"); return; }
    %orig;
}
%end

#pragma mark - story views

%hook TTKStoryNetworkService
+ (void)reportStoryViewedWithStoryID:(id)sid uid:(id)uid completion:(id)completion {
    @try { CLDStoryNoteWatched(uid); } @catch (__unused NSException *e) {}   // grey ring in the avatar shape
    if (CLDGhostFor(@"story")) { CLDGhostNote(@"story view"); return; }
    %orig;
}
+ (void)reportStoryViewedWithStoryID:(id)sid uid:(id)uid unlocked:(id)unlocked completion:(id)completion {
    @try { CLDStoryNoteWatched(uid); } @catch (__unused NSException *e) {}   // grey ring in the avatar shape
    if (CLDGhostFor(@"story")) { CLDGhostNote(@"story view"); return; }
    %orig;
}
%end

#pragma mark - profile visits

%hook TTKProfileViewsVisitor
- (BOOL)p_shouldReportProfileView {
    return CLDGhostFor(@"profile") ? NO : %orig;
}
- (BOOL)p_shouldReportHasVeiwedProfileForUser:(id)user {
    return CLDGhostFor(@"profile") ? NO : %orig;
}
- (void)reportProfileView {
    if (CLDGhostFor(@"profile")) { CLDGhostNote(@"profile visit"); return; }
    %orig;
}
%end

#pragma mark - deleted messages

static NSString * const kKeptKey = @"deleted.kept";   // [serverMessageID] kept after the sender took them back
static const void *kKeptMsgKey = &kKeptMsgKey;
static const void *kDimmedKey = &kDimmedKey;

static id CLDKV(id o, NSString *k) {
    if (!o) return nil;
    return CLDSafeKV(o, k);
}

static NSString *CLDMsgID(id msg) {
    id sid = CLDKV(msg, @"serverMessageID");
    if ([sid respondsToSelector:@selector(longLongValue)] && [sid longLongValue] > 0) return [sid description];
    id mid = CLDKV(msg, @"messageID");
    return [mid isKindOfClass:NSString.class] && [(NSString *)mid length] ? mid : nil;
}

static NSMutableOrderedSet<NSString *> *CLDKeptIDs(void) {
    static NSMutableOrderedSet *set;
    if (!set) {
        NSArray *a = [CLDSettings.shared objectForKey:kKeptKey];
        set = [NSMutableOrderedSet orderedSetWithArray:[a isKindOfClass:NSArray.class] ? a : @[]];
    }
    return set;
}

static void CLDRememberKeptID(NSString *mid);
static void CLDRememberKept(id msg) {
    if (!msg) return;
    objc_setAssociatedObject(msg, kKeptMsgKey, @YES, OBJC_ASSOCIATION_RETAIN);   // messages are often built on IM queues
    CLDRememberKeptID(CLDMsgID(msg));
}

static BOOL CLDIsKept(id msg) {   // main thread (cell layout)
    if (!msg) return NO;
    if (objc_getAssociatedObject(msg, kKeptMsgKey)) return YES;
    NSMutableOrderedSet *set = CLDKeptIDs();
    if (!set.count) return NO;
    NSString *mid = CLDMsgID(msg);
    if (mid && [set containsObject:mid]) return YES;
    // 2.1.12: a recall that was never marked is remembered by the id the recall command carried (either of the two).
    id cm = CLDKV(msg, @"messageID");
    return [cm isKindOfClass:NSString.class] && [set containsObject:cm];
}
// The chat's rows now on screen (weak): a message taken back while you look at it fades at that moment, as in the reference.
static NSHashTable<UIView *> *gRows;
static void CLDDimKept(UIView *cell);
static void CLDRememberKeptID(NSString *mid) {
    if (!mid.length) return;
    dispatch_async(dispatch_get_main_queue(), ^{   // the set lives on the main thread
        NSMutableOrderedSet *set = CLDKeptIDs();
        if (![set containsObject:mid]) {
            [set addObject:mid];
            while (set.count > 4000) [set removeObjectAtIndex:0];   // the reference's 4000
            [CLDSettings.shared setQuietObject:set.array forKey:kKeptKey];
        }
        for (UIView *row in gRows.allObjects) if (row.window) @try { CLDDimKept(row); } @catch (__unused NSException *e) {}
    });
}

// Not yours: the sender is someone else (your own unsend stays unsent).
static BOOL CLDFromOther(id msg) {
    NSString *me = [CLDRegistry.shared currentUID];
    id s = CLDKV(msg, @"senderUid");
    NSString *sender = [s respondsToSelector:@selector(stringValue)] ? [s stringValue] : ([s isKindOfClass:NSString.class] ? s : nil);
    return me.length && sender.length && ![sender isEqualToString:me];
}

// Taken back by you (your own message, or someone's in a group you run): TikTok's own way, nothing is kept.
static BOOL CLDTakenBackByMe(id msg) {
    if ([CLDKV(msg, @"recalledByMe") respondsToSelector:@selector(boolValue)] && [CLDKV(msg, @"recalledByMe") boolValue]) return YES;
    NSString *me = [CLDRegistry.shared currentUID];
    id by = CLDKV(msg, @"recallUID");
    return me.length && by && [[by description] isEqualToString:me];
}

// Something to show: text, or any non-empty content the placeholder would have replaced.
static BOOL CLDHasContent(id msg) {
    for (NSString *k in @[@"text", @"content", @"contentDict"]) {
        id v = CLDKV(msg, k);
        if ([v isKindOfClass:NSString.class] && [(NSString *)v length]) return YES;
        if ([v isKindOfClass:NSDictionary.class] && [(NSDictionary *)v count]) return YES;
    }
    return NO;
}

%hook AWEIMMessageConvertor
+ (id)p_createIMMessageFromContentDict:(id)dict msgType:(long long)type contentPb:(id)pb scene:(id)scene isViolatedMessage:(BOOL)violated isRecalled:(BOOL)recalled {
    if (!recalled || violated || !CLDKeepDeleted()) return %orig;
    BOOL notRecalled = NO;
    id real = %orig(dict, type, pb, scene, violated, notRecalled);
    BOOL content = [dict isKindOfClass:NSDictionary.class] && [(NSDictionary *)dict count] > 0 && CLDHasContent(real);
    if (real && content && CLDFromOther(real) && !CLDTakenBackByMe(real)) {
        static int n = 0;
        if (n++ < 5) CLDLog(@"deleted: kept a message the sender took back (type %lld)", type);
        CLDRememberKept(real);
        return real;
    }
    static int m = 0;
    if (m++ < 5) CLDLog(@"deleted: no content to keep (type %lld, dict keys %lu)", type,
                        (unsigned long)([dict isKindOfClass:NSDictionary.class] ? [(NSDictionary *)dict count] : 0));
    return %orig;
}
%end

%hook AWEIMMessage
- (void)setRecalled:(BOOL)recalled {
    if (recalled && CLDKeepDeleted() && CLDFromOther(self) && !CLDTakenBackByMe(self) && CLDHasContent(self)) {
        CLDLog(@"deleted: kept a message unsent while the chat was open");
        CLDRememberKept(self);
        %orig(NO);
        return;
    }
    %orig;
}
%end

// 2.1.1 (owner: «сообщения, у которых отменили отправку, не отображаются»): when a recall arrives the IM SDK
// itself wipes the message in its local store (TIMMessageUpdater -localMarkMessageAsRecalledWith…), so the hooks
// above mostly saw an empty placeholder («deleted: no content»). The SDK has a twin that marks the recall but KEEPS
// the content (…RecalledKeepContentWith…, its own path for other cases): a recall by someone else goes there, so
// the text / picture survive in the chat and are drawn see-through. The ids are passed as they came (raw 64-bit
// values: number or object, whatever this build uses); the recaller is read by the argument's real type.
static NSString *CLDRawUID(id selfObj, SEL sel, NSUInteger argIndex, void *raw) {
    Method m = class_getInstanceMethod(object_getClass(selfObj), sel);
    char t[16] = {0};
    if (m) method_getArgumentType(m, (unsigned)argIndex, t, sizeof t);
    if (t[0] == '@') {
        id o = (__bridge id)raw;
        return [o isKindOfClass:NSString.class] ? o : [o respondsToSelector:@selector(stringValue)] ? [o stringValue] : nil;
    }
    if (t[0] == 'q' || t[0] == 'Q' || t[0] == 'l' || t[0] == 'L') return [NSString stringWithFormat:@"%lld", (long long)(intptr_t)raw];
    return nil;
}

// 22.12: a recall is held back exactly when the reference holds it: who took the message back is known and is not you, the
// message is not yours, and this phone has its content. Otherwise TikTok does what it always did (its «unsent a message»
// used to be lost for a message the phone never had). The stored message is asked for the way TikTok's own recall does it.
static id CLDStoredMessage(id actor, NSString *server, NSString *local, NSString *cid, BOOL *storeFound) {
    id page = CLDKV(CLDKV(actor, @"r"), @"singletonPage"), bridge = CLDKV(page, @"coreBridgeManager");
    Protocol *p = NSProtocolFromString(@"TIMMessageStoreProtocol");
    SEL get = NSSelectorFromString(@"getInstanceConformsToProtocol:");
    id store = p && [bridge respondsToSelector:get] ? ((id (*)(id, SEL, id))objc_msgSend)(bridge, get, p) : nil;
    *storeFound = store != nil;
    SEL byServer = NSSelectorFromString(@"messageWithServerMessageID:"), byLocal = NSSelectorFromString(@"messageWithIdentifier:inConversationWithIdentifier:");
    if (server.longLongValue > 0 && [store respondsToSelector:byServer])
        return ((id (*)(id, SEL, long long))objc_msgSend)(store, byServer, server.longLongValue);
    if (local.length && cid.length && [store respondsToSelector:byLocal])
        return ((id (*)(id, SEL, id, id))objc_msgSend)(store, byLocal, local, cid);
    *storeFound = NO;
    return nil;
}
static BOOL CLDHoldBack(id actor, NSString *by, NSString *server, NSString *local, NSString *cid) {
    NSString *me = [CLDRegistry.shared currentUID];
    if (!CLDKeepDeleted() || !me.length || !by.length || by.longLongValue == 0 || [by isEqualToString:me]) return NO;
    BOOL store = NO;
    id msg = CLDStoredMessage(actor, server, local, cid, &store);
    if (store) {
        id text = CLDKV(msg, @"content"), pb = CLDKV(msg, @"contentPb");
        BOOL content = ([text isKindOfClass:NSString.class] && [(NSString *)text length]) || ([pb isKindOfClass:NSData.class] && [(NSData *)pb length]);
        if (!content) {
            static int n; if (n++ < 5) CLDLog(@"deleted: nothing kept of %@ on this phone — left to TikTok", server ?: local ?: @"?");
            return NO;
        }
        if ([[CLDKV(msg, @"sender") description] isEqualToString:me]) return NO;
        CLDRememberKept(msg);
    }
    CLDRememberKeptID(server);
    CLDRememberKeptID(local);
    static int n; if (n++ < 5) CLDLog(@"deleted: taken back by someone else (%@) — kept as it was", server ?: local ?: @"?");
    return YES;
}

%hook TIMMessageUpdater
// 2.1.12 (owner: «удалённые сообщения — механизм как у эталон»): TikTok deletes nothing when a message is recalled — it
// only marks it, and every screen then shows «unsent a message». A recall by someone else is simply not marked any more:
// the message stays what it was, everywhere, and its id is remembered to draw it see-through. Your own unsend goes the
// usual way (so «Отменить отправку» and editing keep working).
- (void)localMarkMessageAsRecalledWithMessageID:(void *)mid conversationID:(void *)cid recallUID:(void *)uid completion:(id)completion {
    BOOL held = NO;
    @try {
        held = CLDHoldBack((id)self, CLDRawUID((id)self, _cmd, 4, uid), nil, CLDRawUID((id)self, _cmd, 2, mid), CLDRawUID((id)self, _cmd, 3, cid));
    } @catch (__unused NSException *e) {}
    if (!held) { %orig; return; }
    // 22.12: TikTok's own method ends every path with this block; held back, it was never called, and the IM queue behind the
    // recall went on waiting for it
    void (^done)(NSError *) = completion;
    if (done) done(nil);
}
%end

// 2.1.9 (owner: «не работает сохранение удаленных сообщений»): TikTok 47.8 keeps a recalled message's content for a
// while itself (the sender may undo the recall) and then wipes it for good: -permanentlyClearRecalledContentFor…,
// its write-queue twin, and -scanAndCleanupRecalledMessages when the app comes back. The content the mod kept went
// with it. While «Отменённые сообщения» is on, that cleanup does not run (only what is stored on this device stays).
%group RecallCleanup
%hook TIMMessageUpdater
- (void)permanentlyClearRecalledContentForMessageID:(void *)mid conversationID:(void *)cid {
    if (CLDKeepDeleted()) { static int n; if (n++ < 3) CLDLog(@"deleted: TikTok's wipe of a recalled message skipped"); return; }
    %orig;
}
- (void)p_permanentlyClearRecalledContentOnWriteQueue:(void *)mid conversationID:(void *)cid {
    if (CLDKeepDeleted()) return;
    %orig;
}
- (void)scanAndCleanupRecalledMessages {
    if (CLDKeepDeleted()) { static int n; if (n++ < 3) CLDLog(@"deleted: TikTok's recalled-message cleanup skipped"); return; }
    %orig;
}
%end
%end

// Kept messages are drawn see-through; a reused cell showing another message gets its
// opacity back.
static void CLDDimKept(UIView *cell) {
    BOOL kept = CLDKeepDeleted() && CLDIsKept(CLDKV(cell, @"message"));
    BOOL dimmed = objc_getAssociatedObject(cell, kDimmedKey) != nil;
    if (kept) {
        if (!dimmed) objc_setAssociatedObject(cell, kDimmedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (cell.alpha > 0.46) cell.alpha = 0.45;   // 2.1.136: the reference's 0.45 (was 0.55)
    } else if (dimmed) {
        objc_setAssociatedObject(cell, kDimmedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        cell.alpha = 1;
    }
}

%hook AWEIMMessageBaseCellView
- (void)configWithCellViewModel:(id)model {
    %orig;
    if (!gRows) gRows = [NSHashTable weakObjectsHashTable];
    [gRows addObject:(UIView *)self];
    @try { CLDDimKept((UIView *)self); } @catch (__unused NSException *e) {}
}
// The list animates its rows whenever something in it changes and ends each animation at full opacity: a faded row stays
// faded for as long as it shows this message (the reference looks at it before every frame).
- (void)setAlpha:(CGFloat)alpha {
    %orig(alpha > 0.45 && objc_getAssociatedObject(self, kDimmedKey) ? 0.45 : alpha);
}
- (void)layoutSubviews {
    %orig;
    @try { CLDDimKept((UIView *)self); } @catch (__unused NSException *e) {}
}
%end

// 2.1.4 «Просмотр видео» (ghost.views; owner ТЗ 6.6): TikTok counts a play with its stats request
// (/aweme/v1/aweme/stats/ — item id, play delta) through TTNet. While the ghost hides views, a TTNet request filter
// (-[TTNetworkManager addRequestFilterBlock:], TikTok's own hook point for every request) points that one request at a
// path that does not exist on the same host — it fails quietly and the play is not counted. Nothing else is touched.
static void CLDInstallViewGhost(void) {
    Class nmc = NSClassFromString(@"TTNetworkManager");
    id nm = [nmc respondsToSelector:@selector(shareInstance)] ? ((id (*)(id, SEL))objc_msgSend)(nmc, @selector(shareInstance)) : nil;
    SEL add = NSSelectorFromString(@"addRequestFilterBlock:");
    if (![nm respondsToSelector:add]) { CLDLog(@"ghost: no TTNet request filter — video views stay visible"); return; }
    void (^filter)(id) = ^(id req) {
        @try {
            if (!CLDGhostFor(@"views") || ![req respondsToSelector:@selector(URL)]) return;
            NSURL *u = [req URL];
            if (![u isKindOfClass:NSURL.class] || ![u.path containsString:@"/aweme/v1/aweme/stats"]) return;
            NSString *s2 = [u.absoluteString stringByReplacingOccurrencesOfString:@"/aweme/v1/aweme/stats" withString:@"/aweme/v1/aweme/cld_ghost_stats"];
            NSURL *nu = [NSURL URLWithString:s2];
            if (nu && [req respondsToSelector:@selector(setURL:)]) { [req setURL:nu]; CLDGhostNote(@"video view hidden (stats request dropped)"); }
        } @catch (__unused NSException *e) {}
    };
    ((void (*)(id, SEL, id))objc_msgSend)(nm, add, filter);
    CLDLog(@"ghost: video-view filter installed");
}

// 2.1.136 (owner 10.12, Saved 320410: «функцию удалённых сообщений фулл возьми с эталона»; the logs of 10–11.12: ~150
// «no content to keep», one live catch): the reference takes the server's recall command where it lands. Here that is
// TikTok's command actor for recalls (TIMCommandActorRecallMessage), which also runs for the recalls that come with a sync
// after the app was closed — the path that wiped the text before anything of the mod saw it. A recall by someone else is
// not carried out: the message stays as it was, its server id is remembered to draw it faded. Your own unsend goes the
// usual way. Installed only where the method returns nothing and takes ids as integers or objects.
static void CLDHookRecallCommand(void) {
    Class c = objc_getClass("TIMCommandActorRecallMessage");
    SEL sel = NSSelectorFromString(@"performRecallMessageWithServerMessageID:recallUID:context:");
    Method m = c ? class_getInstanceMethod(c, sel) : NULL;
    if (!m) { CLDLog(@"deleted: no recall command actor in this TikTok"); return; }
    char ret[8] = {0}, a2[8] = {0}, a3[8] = {0}, a4[8] = {0};
    method_getReturnType(m, ret, sizeof ret);
    method_getArgumentType(m, 2, a2, sizeof a2);
    method_getArgumentType(m, 3, a3, sizeof a3);
    method_getArgumentType(m, 4, a4, sizeof a4);
    BOOL (^word)(const char *) = ^BOOL(const char *t) { return t[0] && strchr("qQlL@", t[0]) != NULL; };
    if (ret[0] != 'v' || method_getNumberOfArguments(m) != 5 || !word(a2) || !word(a3) || a4[0] != '@') {
        CLDLog(@"deleted: the recall command is %s — left alone", method_getTypeEncoding(m) ?: "?");
        return;
    }
    void (*orig)(id, SEL, void *, void *, id) = (void (*)(id, SEL, void *, void *, id))method_getImplementation(m);
    method_setImplementation(m, imp_implementationWithBlock(^(id me, void *sid, void *uid, id ctx) {
        BOOL held = NO;
        @try { held = CLDHoldBack(me, CLDRawUID(me, sel, 3, uid), CLDRawUID(me, sel, 2, sid), nil, nil); } @catch (__unused NSException *e) {}
        if (!held) { orig(me, sel, sid, uid, ctx); return; }
        // the command is done (nothing went wrong): the commands that came after it are waiting for this
        id done = [ctx respondsToSelector:@selector(completion)] ? ((id (*)(id, SEL))objc_msgSend)(ctx, @selector(completion)) : nil;
        if (done) ((void (^)(id, NSError *))done)(ctx, nil);
    }));
}

// 2.1.1 version gate: a revoked version installs none of these hooks (explicit %ctor instead of Logos auto-init).
BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    %init;
    // Only where all three are plain void methods (an unknown return type is left alone).
    Class up = objc_getClass("TIMMessageUpdater");
    BOOL voidAll = up != Nil;
    for (NSString *sel in @[@"permanentlyClearRecalledContentForMessageID:conversationID:",
                            @"p_permanentlyClearRecalledContentOnWriteQueue:conversationID:", @"scanAndCleanupRecalledMessages"]) {
        Method m = up ? class_getInstanceMethod(up, NSSelectorFromString(sel)) : NULL;
        const char *t = m ? method_getTypeEncoding(m) : NULL;
        if (!t || t[0] != 'v') voidAll = NO;
    }
    if (voidAll) %init(RecallCleanup);
    else CLDLog(@"deleted: no recall cleanup to stop in this TikTok");
    @try { CLDHookRecallCommand(); } @catch (__unused NSException *e) {}
    BOOL (^plain)(NSString *, NSString *, unsigned) = ^BOOL(NSString *cls, NSString *name, unsigned args) {
        Class k = objc_getClass(cls.UTF8String);
        Method m = k ? class_getInstanceMethod(k, NSSelectorFromString(name)) : NULL;
        const char *t = m ? method_getTypeEncoding(m) : NULL;
        return t && t[0] == 'v' && method_getNumberOfArguments(m) == args;
    };
    if (plain(@"TIMPBAutoFallbackRequest", @"send", 2) && plain(@"TIMPBAutoFallbackRequest", @"callFailureBlockWithError:errorObj:", 4)) %init(GhostGate);
    else CLDLog(@"ghost: no common way out of the message requests in this TikTok");
    if (plain(@"TIMAutoRetryMarkReadHandler", @"saveFailedRequest:", 3)) %init(GhostRetry);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ CLDInstallViewGhost(); });
}
