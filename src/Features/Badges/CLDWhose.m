// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// Whose name is written here?
//
// 24.12 (Saved 337738: «шрифты у них появляются, градиент у них появляется не их… сделай более безошибочное обнаружение того,
// кому надо ставить»). Three guesses put a style on the wrong person:
//  - a name counted as the same with up to two characters more («Аня» and «Аня12») and in any case;
//  - the account was looked for up to the page itself, so the owner of a profile answered for a namesake in a list there;
//  - a notice's sentence was matched by its first words alone («Аня Иванова …» took the style of «Аня»).
// The row's own account decides now: the nearest view that knows any, never past the row, and two namesakes in one row mean
// nobody.
#import "CLDWhose.h"
#import "CLDRegistry.h"
#import "CLDSafeKV.h"

static NSString *CLDNameBare(NSString *s) {
    static NSCharacterSet *drop, *tail;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableCharacterSet *m = [NSMutableCharacterSet characterSetWithCharactersInString:@"\uFFFC\uFFFD\uFE0E\uFE0F"];
        [m formUnionWithCharacterSet:NSCharacterSet.controlCharacterSet];   // zero-width and direction marks
        drop = [m copy];
        NSMutableCharacterSet *t = [NSMutableCharacterSet characterSetWithCharactersInString:@"▼▾▿⌄˅"];
        [t formUnionWithCharacterSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        tail = [t copy];
    });
    if (![s isKindOfClass:NSString.class] || !s.length) return @"";
    if ([s rangeOfCharacterFromSet:drop].location != NSNotFound) s = [[s componentsSeparatedByCharactersInSet:drop] componentsJoinedByString:@""];
    return [s stringByTrimmingCharactersInSet:tail].precomposedStringWithCanonicalMapping;
}

BOOL CLDNameIs(NSString *shown, NSString *name) {
    if (![shown isKindOfClass:NSString.class] || ![name isKindOfClass:NSString.class]) return NO;
    if (shown.length && [shown isEqualToString:name]) return YES;
    NSString *a = CLDNameBare(shown);
    return a.length && [a isEqualToString:CLDNameBare(name)];
}

static id CLDGet(id o, NSString *key) {
    if (!o || ![o respondsToSelector:NSSelectorFromString(key)]) return nil;   // no KVC exceptions
    return CLDSafeKV(o, key);
}
static BOOL CLDIsUser(id o) {
    return o && [o respondsToSelector:@selector(nickname)] &&
           ([o respondsToSelector:NSSelectorFromString(@"userID")] || [o respondsToSelector:NSSelectorFromString(@"uid")]);
}
static void CLDAddUsers(id v, NSMutableArray *out) {
    if ([v isKindOfClass:NSArray.class]) {
        NSUInteger n = 0;
        for (id u in [(NSArray *)v copy]) { if (n++ >= 12) break; if (CLDIsUser(u)) [out addObject:u]; }
    } else if (CLDIsUser(v)) [out addObject:v];
}
// The accounts `o` is or holds itself.
static void CLDUsersIn(id o, NSMutableArray *out) {
    if (!o) return;
    if (CLDIsUser(o)) { [out addObject:o]; return; }
    static NSArray *keys;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ keys = @[@"user", @"userModel", @"author", @"fromUser", @"peerUser", @"userInfo", @"repostUser", @"fromUsers", @"userList", @"repostedUsers"]; });
    for (NSString *k in keys) CLDAddUsers(CLDGet(o, k), out);
}
// The names a list may show for an account: its own, the one the viewer gave it, the one of the chats.
static NSArray<NSString *> *CLDNamesOf(id u) {
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *k in @[@"nickname", @"imDisplayName", @"alias", @"socialName", @"customName"]) {
        NSString *n = CLDGet(u, k);
        if ([n isKindOfClass:NSString.class] && n.length && ![out containsObject:n]) [out addObject:n];
    }
    return out;
}
static BOOL CLDCalled(id u, NSString *text) {
    for (NSString *n in CLDNamesOf(u)) if (CLDNameIs(text, n)) return YES;
    NSString *bare = CLDNameBare(text);   // lists that show the @handle
    if ([bare hasPrefix:@"@"]) bare = [bare substringFromIndex:1];
    if (!bare.length) return NO;
    for (NSString *k in @[@"uniqueID", @"uniqueId"]) {
        NSString *h = CLDGet(u, k);
        if ([h isKindOfClass:NSString.class] && h.length && [h caseInsensitiveCompare:bare] == NSOrderedSame) return YES;
    }
    return NO;
}
static BOOL CLDIsRow(UIResponder *r) { return [r isKindOfClass:UICollectionViewCell.class] || [r isKindOfClass:UITableViewCell.class]; }

// From the label up: the accounts each step knows. Ends at the row that knows somebody; past a row that knows nobody only the
// rows around it are asked, never the page.
static void CLDClimb(UIView *label, void (^collect)(id step, NSMutableArray *users), BOOL (^look)(NSArray *users)) {
    BOOL met = NO, past = NO;
    UIResponder *r = label;
    for (int up = 0; r && up < 14; up++, r = r.nextResponder) {
        BOOL row = CLDIsRow(r);
        if (past && !row) { if ([r isKindOfClass:UIViewController.class]) return; continue; }
        NSMutableArray *users = [NSMutableArray array];
        collect(r, users);
        if (users.count) { met = YES; if (look(users)) return; }
        if (row) { if (met) return; past = YES; }
    }
}

NSString *CLDWhoseName(UIView *label, NSString *text, BOOL *anyone) {
    __block BOOL met = NO;
    __block NSString *found = nil;
    if (label && text.length) CLDClimb(label, ^(id step, NSMutableArray *users) {
        CLDUsersIn(step, users);
        static NSArray *keys;
        static dispatch_once_t once;
        // `chat`: the inbox row (AWEIMInboxChatCollectionViewCell.chat.peerUser); `upvoteModel`: the reposts list
        dispatch_once(&once, ^{ keys = @[@"model", @"viewModel", @"aweme", @"awemeModel", @"item", @"cellModel", @"data", @"comment", @"commentModel",
                                         @"chat", @"detailCell", @"repost", @"repostModel", @"upvoteModel", @"bubble"]; });
        for (NSString *k in keys) {
            id v = CLDGet(step, k);
            if (!v) continue;
            CLDUsersIn(v, users);
            CLDUsersIn(CLDGet(v, @"model"), users);
        }
    }, ^BOOL(NSArray *users) {
        met = YES;
        NSString *uid = nil;
        for (id u in users) {
            if (!CLDCalled(u, text)) continue;
            NSString *id_ = [CLDRegistry.shared uidFromUser:u];
            if (!id_.length) continue;
            if (uid && ![uid isEqualToString:id_]) return YES;   // two of that name here: nobody
            uid = id_;
        }
        found = uid;
        return uid != nil;
    });
    if (anyone) *anyone = met;
    return found;
}

// What a notice, an activity row or the «reposted» bubble keeps its people in.
static void CLDNoticePeople(id top, NSMutableArray *out) {
    if (!top) return;
    static NSArray *keys;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ keys = @[@"noticeModel", @"mNoticeModel", @"templateModel", @"templateNotice", @"templeteUI", @"titleTemplateModel", @"followNotice",
                                     @"diggNotice", @"commentNotice", @"atNotice", @"duetNotice", @"mobileFriendNotice", @"followRequestNotice",
                                     @"approveFollowRequestNotice", @"postMusicallyNotice", @"comment", @"bubble", @"upvote", @"upvoteModel",
                                     @"model", @"viewModel"]; });
    // models point at each other (a comment at its video, the video at its author's…): each is asked once, four steps deep
    NSMutableArray *level = [NSMutableArray arrayWithObject:top], *seen = [NSMutableArray array];
    for (int depth = 0; depth <= 4 && level.count; depth++) {
        NSMutableArray *next = [NSMutableArray array];
        for (id o in level) {
            if (seen.count >= 40) return;
            if ([seen indexOfObjectIdenticalTo:o] != NSNotFound) continue;
            [seen addObject:o];
            CLDUsersIn(o, out);
            if (depth < 4) for (NSString *k in keys) { id v = CLDGet(o, k); if (v) [next addObject:v]; }
        }
        level = next;
    }
}

NSString *CLDWhoseSentence(UIView *label, NSString *text, NSRange *where, BOOL *anyone) {
    __block BOOL met = NO;
    __block NSString *found = nil;
    __block NSRange at = NSMakeRange(NSNotFound, 0);
    // a name may be wrapped in direction marks
    NSUInteger from = 0;
    while (from < text.length && [NSCharacterSet.controlCharacterSet characterIsMember:[text characterAtIndex:from]]) from++;
    if (label && from < text.length) CLDClimb(label, ^(id step, NSMutableArray *users) {
        CLDNoticePeople(step, users);
    }, ^BOOL(NSArray *users) {
        met = YES;
        for (id u in users)
            for (NSString *n in CLDNamesOf(u)) {
                NSRange r = [text rangeOfString:n options:NSAnchoredSearch range:NSMakeRange(from, text.length - from)];
                if (r.location == NSNotFound || r.length <= at.length) continue;
                NSUInteger end = NSMaxRange(r);
                if (end < text.length && [NSCharacterSet.alphanumericCharacterSet characterIsMember:[text characterAtIndex:end]]) continue;
                NSString *id_ = [CLDRegistry.shared uidFromUser:u];
                if (!id_.length) continue;
                found = id_;
                at = r;
            }
        return found != nil;
    });
    if (anyone) *anyone = met;
    if (where) *where = at;
    return found;
}
