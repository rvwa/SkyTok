// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// Nick colours and badges inside «Активность» rows and the story viewers' list (owner 0.42,
// photos 7 and 15). There TikTok writes the name and the action in ONE label («ибупш понравился
// ваш комментарий.»), so the per-label styling (CLDBadgeHook) never matched. In rows of those
// screens (a cell / view whose class names Notice, Activity or Viewer), a label whose text
// starts with the name of a styled account that skytok has already met (CLDRegistry learns
// names only from real user models) gets that name coloured with its gradient and the badges
// as small pictures right after it. The rest of the text stays as TikTok wrote it.
#import <UIKit/UIKit.h>
#import <os/lock.h>
#import <objc/runtime.h>
#import "CLDSettings.h"
#import "CLDLogger.h"
#import "CLDRegistry.h"
#import "CLDWhose.h"
#import "CLDBadgeView.h"
#import "CLDTheme.h"

UIColor *CLDNickPaint(CGSize text, CGFloat from, CLDUserStyle *style);   // CLDBadgeHook.x
UIFont *CLDNickFont(NSString *fid, CGFloat size);                        // CLDNickFont.m
CGFloat CLDNickFontScale(NSString *fid);
BOOL CLDNickFontIs(NSString *fontName);
CGFloat CLDLettersSize(UIFont *f);

static __thread BOOL gInNotice = NO;

// Our badge pictures in a notice row (0.83): told apart from TikTok's own attachments, so a
// restyle (the picture arrived, a new colour) removes the old ones instead of adding a second row.
@interface CLDNoticeAttachment : NSTextAttachment
@end
@implementation CLDNoticeAttachment
@end

// The text without our badge pictures (and the space before each).
static NSMutableAttributedString *CLDWithoutOurBadges(NSAttributedString *a) {
    NSMutableAttributedString *m = [a mutableCopy];
    NSMutableArray<NSValue *> *cut = [NSMutableArray array];
    [m enumerateAttribute:NSAttachmentAttributeName inRange:NSMakeRange(0, m.length) options:NSAttributedStringEnumerationReverse
               usingBlock:^(id v, NSRange r, __unused BOOL *stop) {
        if (![v isKindOfClass:CLDNoticeAttachment.class]) return;
        NSRange rr = r;
        if (rr.location > 0 && [m.string characterAtIndex:rr.location - 1] == ' ') { rr.location--; rr.length++; }
        [cut addObject:[NSValue valueWithRange:rr]];
    }];
    for (NSValue *v in cut) [m deleteCharactersInRange:v.rangeValue];   // reverse order: ranges stay valid
    return m;
}
static const void *kNoticeDoneKey = &kNoticeDoneKey;   // the text we styled (do not redo it)
static const void *kNoticeNickKey = &kNoticeNickKey;   // @[range, pattern colour] of the styled name (0.83)
static void CLDStyleNoticeLabel(UIView *l);
static void CLDStyleNoticeLabelLater(UIView *l) {
    __weak UIView *wl = l;
    dispatch_async(dispatch_get_main_queue(), ^{ UIView *v = wl; if (v) { @try { CLDStyleNoticeLabel(v); } @catch (__unused NSException *e) {} } });
}

static const void *kNoticeRowKey = &kNoticeRowKey;   // 0.65: the answer, kept per label once it is on screen
static BOOL CLDInNoticeRowWalk(UIView *v);
static BOOL CLDInNoticeRow(UIView *v) {
    NSNumber *known = objc_getAssociatedObject(v, kNoticeRowKey);
    if (known) return known.boolValue;
    BOOL ok = CLDInNoticeRowWalk(v);
    if (v.window) objc_setAssociatedObject(v, kNoticeRowKey, @(ok), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return ok;
}
static BOOL CLDInNoticeRowWalk(UIView *v) {
    for (int i = 0; v && i < 8; i++, v = v.superview) {
        NSString *n = NSStringFromClass(v.class);
        // 2.1.78 (owner: «в просмотрах историй съезжают значки»): the story viewers' cell has its own badge row
        // (CLDBadgeHook.x); pictures put into the name as well pushed that row aside
        if ([n containsString:@"Story2ViewerListCell"]) return NO;
        // 0.61 (owner: badges also where someone REPOSTED the video — «X репостнул(а)» over the feed / video).
        if ([n containsString:@"Notice"] || [n containsString:@"Activity"] || [n containsString:@"Viewer"] ||
            [n containsString:@"Repost"]) return YES;
    }
    return NO;
}

// 23.12: a badge in a notice's text is the very picture that stands beside a name elsewhere (CLDBadgeShot): the text's size
// tall, its own proportions, its foot on the foot of the line. While its own picture loads its sign stands there; the row
// is styled again once the picture is here.
static UIImage *CLDNoticeBadge(CLDBadgeDef *d, CGFloat side, UIView *relayout) {
    BOOL waiting = NO;
    UIImage *img = CLDBadgeShot(d, side, &waiting);
    if (waiting) {
        __weak UIView *wl = relayout;
        CLDBadgeWhenHere(d, ^{
            UIView *l = wl;
            if (!l) return;
            objc_setAssociatedObject(l, kNoticeDoneKey, nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
            CLDStyleNoticeLabelLater(l);
        });
    }
    return img;
}

static NSString *CLDTextOfAny(UIView *l) {
    id t = nil;
    @try { t = [l valueForKey:@"attributedText"]; } @catch (__unused NSException *e) {}
    if ([t isKindOfClass:NSAttributedString.class]) return [(NSAttributedString *)t string];
    @try { t = [l valueForKey:@"text"]; } @catch (__unused NSException *e) {}
    return [t isKindOfClass:NSString.class] ? t : nil;
}

static void CLDStyleNoticeLabel(UIView *l) {
    if (gInNotice || !l.window || ![CLDSettings.shared boolForKey:@"feature.badges"]) return;
    if (!CLDInNoticeRow(l)) return;   // 0.65: the cheap (cached) place check first, name lookups after
    NSString *text = CLDTextOfAny(l);
    if (text.length < 2 || text.length > 200 || [objc_getAssociatedObject(l, kNoticeDoneKey) isEqualToString:text]) return;
    NSAttributedString *was = nil;
    @try { was = [l valueForKey:@"attributedText"]; } @catch (__unused NSException *e) {}
    NSMutableAttributedString *clean = [was isKindOfClass:NSAttributedString.class] ? CLDWithoutOurBadges(was) : nil;
    if (clean) text = clean.string;
    // 24.12 (Saved 337738: «градиент у них появляется не их»): the people of the notice itself say whose name the sentence
    // starts with. The first words alone, as before, gave «Аня Иванова …» the colours of a styled «Аня».
    NSString *name = nil, *uid = nil;
    NSRange nr = NSMakeRange(NSNotFound, 0);
    BOOL anyone = NO;
    uid = CLDWhoseSentence(l, text, &nr, &anyone);
    if (uid) name = [text substringWithRange:nr];
    else if (!anyone) {
        // Rows whose people cannot be read: the longest leading run of words (≤ 6) that is a styled account's own nickname and
        // that the next word does not go on with (a surname).
        NSArray *words = [text componentsSeparatedByString:@" "];
        for (NSUInteger n = MIN(words.count, (NSUInteger)6); !uid && n >= 1; n--) {
            NSString *cand = [[words subarrayWithRange:NSMakeRange(0, n)] componentsJoinedByString:@" "];
            NSString *next = n < words.count ? words[n] : nil;
            if (next.length && ![NSCharacterSet.lowercaseLetterCharacterSet characterIsMember:[next characterAtIndex:0]]) continue;
            if ((uid = [CLDRegistry.shared uidForNickname:cand])) { name = cand; nr = NSMakeRange(0, cand.length); }
        }
        static int told;
        if (uid && told++ < 4) CLDLog(@"notice names: no account to read in %@ / %@, taken by the nickname", NSStringFromClass(l.superview.class), NSStringFromClass(l.superview.superview.class));
    }
    if (!uid || !CLDInNoticeRow(l)) return;
    CLDUserStyle *style = uid ? [CLDRegistry.shared styleForUID:uid] : nil;
    if (!style || (!style.hasNickColor && !style.badges.count)) return;
    NSMutableAttributedString *out = clean ?: [[NSMutableAttributedString alloc] initWithString:text];
    UIFont *font = [out attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL];
    if (![font isKindOfClass:UIFont.class]) { @try { font = [l valueForKey:@"font"]; } @catch (__unused NSException *e) {} }
    if (![font isKindOfClass:UIFont.class]) font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    if (CLDNickFontIs(font.fontName)) font = [font fontWithSize:CLDLettersSize(font)];   // styled before: the sentence's own size
    CGFloat w = l.bounds.size.width;
    NSInteger lines = [l isKindOfClass:UILabel.class] ? ((UILabel *)l).numberOfLines : 0;
    CGFloat (^tall)(NSAttributedString *) = ^CGFloat(NSAttributedString *t) {
        return ceil([t boundingRectWithSize:CGSizeMake(w, CGFLOAT_MAX) options:NSStringDrawingUsesLineFragmentOrigin context:nil].size.height);
    };
    CGFloat plain = w > 20 ? tall(out) : 0;
    // 24.12: the name in its holder's font, as everywhere else, where the sentence keeps its lines with it
    if (style.nickFont.length && [l isKindOfClass:UILabel.class]) {
        NSMutableAttributedString *dressed = [out mutableCopy];
        __block BOOL any = NO;
        [out enumerateAttribute:NSFontAttributeName inRange:nr options:0 usingBlock:^(id v, NSRange r, __unused BOOL *stop) {
            UIFont *had = [v isKindOfClass:UIFont.class] ? v : font;
            if (CLDNickFontIs(had.fontName) || [had.fontName containsString:@"moji"]) return;   // on already; an emoji of the mod's emoji font
            UIFont *f = CLDNickFont(style.nickFont, had.pointSize * CLDNickFontScale(style.nickFont));
            if (!f) return;
            [dressed addAttribute:NSFontAttributeName value:f range:r];
            any = YES;
        }];
        if (any && (w <= 20 || lines == 0 || tall(dressed) <= plain + 4)) {
            out = dressed;
            plain = MAX(plain, w > 20 ? tall(out) : 0);
        }
    }
    UIColor *nick = nil;
    if (style.hasNickColor) {
        // From the name's first letter to its last, with all its colours (24.12: one of three and more was drawn by its ends
        // alone). The last colour is held after the name, so no other line or word shows the gradient starting over.
        CGSize sz = [out attributedSubstringFromRange:nr].size;
        CGFloat before = nr.location ? [out attributedSubstringFromRange:NSMakeRange(0, nr.location)].size.width : 0;
        if (w > 20 && before + sz.width > w) before = 0;   // the name is on a later line, which starts at the edge
        nick = CLDNickPaint(CGSizeMake(sz.width, MAX(font.lineHeight, l.bounds.size.height)), before, style);
        if (nick) [out addAttribute:NSForegroundColorAttributeName value:nick range:nr];
    }
    // Badges as pictures after the name (UILabel draws attachments).
    // 2.1.127 (owner 10.12, DM dump: «sěcreþ ￼ ￼ ￼ ￼ опубликовал(-а)» in a box TikTok measured without them — the action was cut
    // to «…»): only as many badges as fit without a new line; none when even one does not.
    if (style.badges.count && [l isKindOfClass:UILabel.class]) {
        CGFloat side = round(MAX(12, font.pointSize));
        NSMutableArray<NSAttributedString *> *pics = [NSMutableArray array];
        for (CLDBadgeDef *d in style.badges) {
            if (pics.count >= 4) break;
            UIImage *img = CLDNoticeBadge(d, side, l);
            if (!img) continue;
            NSTextAttachment *a = [CLDNoticeAttachment new];
            a.image = img;
            a.bounds = CGRectMake(0, MAX(font.descender, -side * 0.26), img.size.width, side);
            NSMutableAttributedString *one = [[NSMutableAttributedString alloc] initWithString:@" "];
            [one appendAttributedString:[NSAttributedString attributedStringWithAttachment:a]];
            [pics addObject:one];
        }
        for (NSUInteger take = pics.count; take > 0; take--) {
            NSMutableAttributedString *row = [NSMutableAttributedString new];
            for (NSUInteger i = 0; i < take; i++) [row appendAttributedString:pics[i]];
            NSMutableAttributedString *cand = [out mutableCopy];
            [cand insertAttributedString:row atIndex:NSMaxRange(nr)];
            if (w <= 20 || lines == 0 || tall(cand) <= plain + 1) { out = cand; break; }
        }
    }
    gInNotice = YES;
    @try { [l setValue:out forKey:@"attributedText"]; } @catch (__unused NSException *e) {}
    objc_setAssociatedObject(l, kNoticeDoneKey, CLDTextOfAny(l), OBJC_ASSOCIATION_COPY_NONATOMIC);
    objc_setAssociatedObject(l, kNoticeNickKey, nick ? @[[NSValue valueWithRange:nr], nick] : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    gInNotice = NO;
}

// 0.83 (owner's inbox photo: the badge stayed, the name's gradient was gone): TikTok sets the row's
// text colour AFTER the text — a label colour paints the whole string, our name colour included
// (the badge pictures survive). The name gets its gradient back right after.
static void CLDKeepNoticeNick(UILabel *l) {
    NSArray *nk = objc_getAssociatedObject(l, kNoticeNickKey);
    if (gInNotice || nk.count != 2) return;
    NSRange r = [nk[0] rangeValue];
    NSAttributedString *a = l.attributedText;
    if (NSMaxRange(r) > a.length) return;
    UIColor *now = [a attribute:NSForegroundColorAttributeName atIndex:r.location effectiveRange:NULL];
    if (now == nk[1]) return;
    NSMutableAttributedString *m = [a mutableCopy];
    [m addAttribute:NSForegroundColorAttributeName value:nk[1] range:r];
    gInNotice = YES;
    l.attributedText = m;
    gInNotice = NO;
}

// 24.12: TikTok wrote other words: what was done to the old ones is over. The old name's colours were kept with their place in
// the text and went onto whoever the reused row showed next, as soon as TikTok set a colour.
static void CLDForgetNotice(UIView *l) {
    if (objc_getAssociatedObject(l, kNoticeNickKey)) objc_setAssociatedObject(l, kNoticeNickKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (objc_getAssociatedObject(l, kNoticeDoneKey)) objc_setAssociatedObject(l, kNoticeDoneKey, nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
}

%hook UILabel
- (void)didMoveToWindow {
    %orig;
    @try { CLDStyleNoticeLabel((UIView *)self); } @catch (__unused NSException *e) {}
}
- (void)setTextColor:(UIColor *)color {
    %orig;
    if (gInNotice || !objc_getAssociatedObject(self, kNoticeNickKey)) return;
    @try { CLDKeepNoticeNick((UILabel *)self); } @catch (__unused NSException *e) {}
}
- (void)setText:(NSString *)t {
    %orig;
    if (gInNotice) return;
    CLDForgetNotice((UIView *)self);
    if (!((UIView *)self).window || t.length < 2) return;
    @try { CLDStyleNoticeLabel((UIView *)self); } @catch (__unused NSException *e) {}
}
- (void)setAttributedText:(NSAttributedString *)t {
    %orig;
    if (gInNotice) return;
    CLDForgetNotice((UIView *)self);
    if (!((UIView *)self).window) return;
    @try { CLDStyleNoticeLabel((UIView *)self); } @catch (__unused NSException *e) {}
}
%end

%hook YYLabel
- (void)didMoveToWindow {
    %orig;
    @try { CLDStyleNoticeLabel((UIView *)self); } @catch (__unused NSException *e) {}
}
- (void)setAttributedText:(NSAttributedString *)t {
    %orig;
    if (gInNotice) return;
    CLDForgetNotice((UIView *)self);
    if (!((UIView *)self).window) return;
    @try { CLDStyleNoticeLabel((UIView *)self); } @catch (__unused NSException *e) {}
}
%end

// «Репост комментария у всех» (comments.repost; owner 0.42 / 0.98: TikTok gives it only to some accounts).
// The «Репост» cell of a comment's long-press panel is gated (0x446e8b4, PROJECT_CONTEXT) by
//   (tt_comment_repost == 1 && repost_support_reply != 1) || (tt_comment_repost_interaction == 1 && repost_support_reply == 1)
// read from Swift globals that TTKLibraABTestService fills once — past these ObjC getters (device log 0.13).
// 0.98: the values are also answered where the experiment SDK hands them out by key,
// +[BDABTestManager getExperimentValueForKey:withExposure:], which a Swift filler reaches through objc_msgSend.
// Only the first branch is switched on (tt_comment_repost = 1, repost_support_reply = 0); the «interaction»
// flags stay TikTok's — forcing them was the prime suspect of the 0.14 reposts-sheet crash.
%hook TTKABTest
+ (long long)enableCommentRepost {
    return [CLDSettings.shared boolForKey:@"comments.repost"] ? 1 : %orig;
}
+ (BOOL)commentRepostEnabledAnyMode {
    return [CLDSettings.shared boolForKey:@"comments.repost"] ? YES : %orig;
}
%end

@interface BDABTestManager : NSObject
+ (id)getExperimentValueForKey:(id)key withExposure:(BOOL)exposure;
@end

// 2.1.4 «Редактор флагов TikTok» (owner: «включение скрытых функций TikTok через его флаги»): every key TikTok asks
// the experiment SDK for is remembered with its value (CLDFlagsSeen, for the editor), and an override the user set
// (flags.overrides {key: value}) is answered instead. Only keys TikTok really reads — nothing is invented.
static NSMutableDictionary<NSString *, id> *gFlagsSeen;
static NSMutableSet<NSString *> *gFlagsFresh;   // 2.1.7: asked in THIS run (the rest is remembered from earlier runs)
static os_unfair_lock gFlagsLock = OS_UNFAIR_LOCK_INIT;
// 2.1.7 (owner: «добавь встроенный редактор A/B-флагов»): the editor was empty until TikTok had been used for a while in
// this run. The keys and values are kept on disk now (Caches, written when TikTok goes to the background), so the list
// is there at once; keys TikTok asked for in this run are marked.
static NSString *CLDFlagsFile(void) {
    return [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"skytok-flags.plist"];
}
static void CLDFlagsLoad(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSDictionary *saved = [NSDictionary dictionaryWithContentsOfFile:CLDFlagsFile()];
        os_unfair_lock_lock(&gFlagsLock);
        if (!gFlagsSeen) gFlagsSeen = [NSMutableDictionary dictionary];
        if (!gFlagsFresh) gFlagsFresh = [NSMutableSet set];
        if ([saved isKindOfClass:NSDictionary.class])
            for (NSString *k in saved) if ([k isKindOfClass:NSString.class] && !gFlagsSeen[k]) gFlagsSeen[k] = saved[k];
        os_unfair_lock_unlock(&gFlagsLock);
    });
}
static void CLDFlagsSave(void) {
    os_unfair_lock_lock(&gFlagsLock);
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    for (NSString *k in gFlagsSeen) {
        id v = gFlagsSeen[k];
        // Only what a property list can hold (numbers, strings, plain arrays / dictionaries); NSNull → empty string.
        if (v == NSNull.null) v = @"";
        if ([NSPropertyListSerialization propertyList:v isValidForFormat:NSPropertyListBinaryFormat_v1_0]) out[k] = v;
    }
    os_unfair_lock_unlock(&gFlagsLock);
    [out writeToFile:CLDFlagsFile() atomically:YES];
}
NSDictionary<NSString *, id> *CLDFlagsSeen(void) {
    CLDFlagsLoad();
    os_unfair_lock_lock(&gFlagsLock);
    NSDictionary *d = [gFlagsSeen copy] ?: @{};
    os_unfair_lock_unlock(&gFlagsLock);
    return d;
}
BOOL CLDFlagFresh(NSString *key) {
    os_unfair_lock_lock(&gFlagsLock);
    BOOL f = [gFlagsFresh containsObject:key];
    os_unfair_lock_unlock(&gFlagsLock);
    return f;
}
static id CLDFlagOverride(NSString *key) {
    // 22.12: TikTok asks for its experiments from many threads at once; the snapshot was replaced here without a lock, so one
    // thread could release the dictionary another was reading (damaged memory: a crash or a hang somewhere else later).
    static NSDictionary *cache; static CFTimeInterval at;
    static os_unfair_lock lock = OS_UNFAIR_LOCK_INIT;
    CFTimeInterval now = CACurrentMediaTime();
    os_unfair_lock_lock(&lock);
    BOOL stale = !cache || now - at > 2;
    if (stale) at = now;
    NSDictionary *c = cache;
    os_unfair_lock_unlock(&lock);
    if (stale) {
        id o = [CLDSettings.shared objectForKey:@"flags.overrides"];   // its own lock: never taken inside ours
        c = [o isKindOfClass:NSDictionary.class] ? o : @{};
        os_unfair_lock_lock(&lock);
        cache = c;
        os_unfair_lock_unlock(&lock);
    }
    return c.count ? c[key] : nil;
}

%hook BDABTestManager
+ (id)getExperimentValueForKey:(id)key withExposure:(BOOL)exposure {
    id v = %orig;
    @try {
        if ([key isKindOfClass:NSString.class]) {
            os_unfair_lock_lock(&gFlagsLock);
            if (!gFlagsSeen) gFlagsSeen = [NSMutableDictionary dictionary];
            if (!gFlagsFresh) gFlagsFresh = [NSMutableSet set];
            if (gFlagsSeen.count < 8000 || gFlagsSeen[key]) { gFlagsSeen[key] = v ?: NSNull.null; [gFlagsFresh addObject:key]; }
            os_unfair_lock_unlock(&gFlagsLock);
            id o = CLDFlagOverride(key);
            if (o) return o;
            // 2.1.12 (the reference's way): two of the mod's functions are TikTok's own, switched on through its experiments.
            //  enable_self_repost — «Репост своих видео»: TikTok itself offers and makes the repost of your own video;
            //  profile_left_align — «Новый вид профиля»: TikTok's own left-aligned profile header (avatar on the left).
            if ([key isEqualToString:@"enable_self_repost"]) {
                id on = [CLDSettings.shared objectForKey:@"repost.own"];
                if (!on || [on boolValue]) return @1;
            } else if ([key isEqualToString:@"profile_left_align"]) {
                return [CLDSettings.shared boolForKey:@"feature.m3Profile"] ? @1 : @0;   // off: TikTok's centred header
            }
        }
        // 2.1.55 (owner: «через A/B-флаги принудительно вруби цветную вспышку»; the reference's value): TikTok's selfie fill
        // light with its colour and brightness choice.
        if ([key isEqualToString:@"studio_selfie_fill_light_config"]) {
            id on = [CLDSettings.shared objectForKey:@"camera.colorFlash"];
            if (!on || [on boolValue])
                return @"{\"support_selfie_light_adjust\":true,\"selfie_fill_light_persist_memory\":true,\"selfie_fill_light_tab_memory\":true,"
                       @"\"selfie_fill_light_shutter_ring_shadow_order_fix\":true,\"lazy_load_flash_front_scene\":true,\"auto_adjust_full_brightness\":true}";
        }
        // 2.1.55 (owner: «принудительно вруби функции репостов комментов, отправку комментов, как в эталоне»): the three
        // keys the reference answers — the repost entry under the older and the newer flag, and a voice comment's repost.
        // On unless switched off (comments.repost).
        id cr = [CLDSettings.shared objectForKey:@"comments.repost"];
        if (![key isKindOfClass:NSString.class] || (cr && ![cr boolValue])) return v;
        static int logged;
        if ([key isEqualToString:@"tt_comment_repost"] || [key isEqualToString:@"tt_comment_repost_interaction"] || [key isEqualToString:@"tt_audio_comment_repost"]) {
            if ([v respondsToSelector:@selector(integerValue)] && [v integerValue] == 1) return v;
            if (logged++ < 6) CLDLog(@"repost ab: %@ asked (TikTok: %@) → 1", key, v);
            return @1;
        }
    } @catch (__unused NSException *e) {}
    return v;
}
%end

// 2.1.1 version gate: a revoked version installs none of these hooks (explicit %ctor instead of Logos auto-init).
BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    %init;
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:nil
                                                usingBlock:^(__unused NSNotification *n) {
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{ CLDFlagsLoad(); CLDFlagsSave(); });
    }];
}
