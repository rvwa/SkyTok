// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// Avatar shapes — a device-local look: EVERY avatar the app shows (yours and
// everyone else's) is masked into the chosen shape (circle / squircle / cookie /
// hexagon / rounded square) with an optional stroke (avatar.border, colour
// avatar.borderColor, black by default). Nothing is sent anywhere.
//
// Gated by feature.avatarShape. Hooked avatar classes are always avatars; a bare
// UIImageView counts as one when its loaded URL is on TikTok's avatar CDN
// ("-avt-" buckets). The mask goes on the image view itself,
// plus any same-size ancestor up to the host, and their cornerRadius is zeroed
// (restored on removal) — an inner circular clip would otherwise hide the shape.
//
// Surfaces (class-dump 47.5.0):
//   TTKAvatarAvatarView              props.uid      — unified avatar: profile, lists, inbox
//   TTKCommentAvatarView             URL            — comments
//   AWEPlayInteractionUserAvatarView model.author   — feed side bar
//   AWEProfileShareAvatarHeaderView  user           — profile share / edit header
//   GBLSocialAvatarView              URL            — social / suggested cards
//   AWEIMAvatarView                  model uid      — DMs
//   TTKAvatar (NSObject)             avatarImageView — inbox / chat list, story items
//
// VERIFY ON DEVICE: the URL fallback assumes TikTok's ".../<hash>~tplv-…" avatar
// URLs; a story ring or border drawn on the image layer itself gets clipped
// to the shape too.
#import "CLDPicture.h"
#import "CLDLeash.h"
#import "CLDFront.h"
#import "CLDRes.h"
#import "CLDRate.h"
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <Photos/Photos.h>
#import "CLDSafeKV.h"
#import "CLDAngelArt.h"
#import "CLDSettings.h"
#import "CLDLogger.h"
#import "CLDShapes.h"
#import "CLDRegistry.h"
#import "CLDAvatarHook.h"
#import "CLDTheme.h"
#import "CLDFrameAssets.h"
#import "CLDBadgeView.h"
#import "CLDLoc.h"
NSDictionary *CLDSocialMe(NSString *uid);

static BOOL      gEnabled = NO;
static NSInteger gShape   = 0;              // 0 circle, 1 squircle, 2 cookie, 3 hexagon, 4 rounded
static BOOL      gBorder  = YES;
static BOOL      gBanners = NO;             // avatar.banners (removed 18.12): always off — a profile banner keeps its own shape
static UIColor  *gBorderColor;
static BOOL      gSpin    = NO;             // avatar.spin: the shape (mask, ring, border) turns
static double    gSpinSecs = 8;             // avatar.spinSpeed: seconds per turn
static const void *kBorderKey = &kBorderKey; // our stroke CAShapeLayer, on the picture only
static const void *kMaskKey   = &kMaskKey;   // our CAShapeLayer, per view
static const void *kRadiusKey = &kRadiusKey; // the view's cornerRadius before we zeroed it

// «Вращение формы» (owner 0.42): only the shape turns — our mask, ring and border layers —
// never the picture. Circle has nothing to show turning.
static void CLDSpinOn(CALayer *l, CALayer *base) {
    [CLDShapes spinLayer:l seconds:gSpinSecs on:gSpin && gEnabled && gShape != 0 base:base];
}
static void CLDSpin(CALayer *l) { CLDSpinOn(l, nil); }
// The avatar's shape path; a smaller one while it spins, so no corner is cut (0.46).
static UIBezierPath *CLDAvatarPath(CGRect r) {
    return gSpin && gEnabled && gShape != 0 ? [CLDShapes spinPathForShape:gShape inRect:r] : [CLDShapes avatarPathForShape:gShape inRect:r];
}
static const void *kRetryKey  = &kRetryKey;  // late-image retries used on this host
// Every view we masked or stroked (weak). A settings change re-shapes them directly:
// views off screen (other tabs, reusable cells) get no layout pass until they are
// resized, so a relayout alone left the old shape there until a relaunch.
static NSHashTable<UIView *> *gTouched;

static void CLDTouch(UIView *v) {
    if (!NSThread.isMainThread) return;
    if (!gTouched) gTouched = [NSHashTable weakObjectsHashTable];
    [gTouched addObject:v];
}

static id CLDKV(id obj, NSString *key) {
    if (!obj) return nil;
    return CLDSafeKV(obj, key);
}

// 18.12 (owner, Saved 326716: «рамки какого-то хуя даже у группы есть»): a group without its own photo shows a member's, and the
// member's frame came with it (in «Отправить» and the chat list). The row's model tells a group: several avatar addresses
// (AWEIMCommonShareCellViewModel -getAvatarURLs) or a conversation whose type is a group (-chatTypeForET / -groupType).
static BOOL CLDGroupConv(id c) {
    if (!c) return NO;
    id t = [c respondsToSelector:NSSelectorFromString(@"chatTypeForET")] ? CLDKV(c, @"chatTypeForET") : nil;
    if ([t isKindOfClass:NSString.class] && [[(NSString *)t lowercaseString] containsString:@"group"]) return YES;
    id g = [c respondsToSelector:NSSelectorFromString(@"groupType")] ? CLDKV(c, @"groupType") : nil;
    return [g respondsToSelector:@selector(integerValue)] && [g integerValue] > 0 && CLDClassHas([c class], @"Conversation");
}
static BOOL CLDInGroupRow(UIView *v) {
    for (int n = 0; v && n < 14; n++, v = v.superview) {
        if (![v isKindOfClass:UICollectionViewCell.class] && ![v isKindOfClass:UITableViewCell.class]) continue;
        for (NSString *k in @[@"viewModel", @"cellViewModel", @"model", @"cellModel", @"conversation", @"chat"]) {
            if (![v respondsToSelector:NSSelectorFromString(k)]) continue;
            id m = CLDKV(v, k);
            if (!m) continue;
            if ([m respondsToSelector:NSSelectorFromString(@"getAvatarURLs")]) {
                id a = CLDKV(m, @"getAvatarURLs");
                if ([a isKindOfClass:NSArray.class] && [(NSArray *)a count] > 1) return YES;
            }
            if (CLDGroupConv(m)) return YES;
            for (NSString *ck in @[@"conversation", @"chat", @"shareModel"])
                if ([m respondsToSelector:NSSelectorFromString(ck)] && CLDGroupConv(CLDKV(m, ck))) return YES;
        }
        return NO;   // the first cell up decides
    }
    return NO;
}

// The avatar picture: the host itself when it is an image view, else the LARGEST image
// view inside it — the first one found is often the small verified / live / badge icon.
static UIImageView *CLDFindImageView(UIView *v, int depth) {
    if ([v isKindOfClass:UIImageView.class]) return (UIImageView *)v;
    UIImageView *best = nil;
    CGFloat bestArea = 0;
    NSMutableArray<UIView *> *level = [v.subviews mutableCopy];
    for (int d = 0; d < depth && level.count; d++) {
        NSMutableArray<UIView *> *next = [NSMutableArray array];
        for (UIView *s in level) {
            if (s.hidden) continue;
            CGFloat area = s.bounds.size.width * s.bounds.size.height;
            if ([s isKindOfClass:UIImageView.class] && area > bestArea) { best = (UIImageView *)s; bestArea = area; }
            [next addObjectsFromArray:s.subviews];
        }
        level = next;
    }
    return best;
}

static BOOL CLDActive(void) { return gEnabled && (gShape != 0 || gBorder); }

// Inside a profile banner? Its picture sits on the avatar CDN too, so the URL check alone
// shaped it (class-dump 47.5.0: TikTokProfilePlatformImpl.TTKProfileBackgroundView).
static BOOL CLDInBanner(UIView *v) {
    static Class banner, video;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        banner = objc_getClass("_TtC25TikTokProfilePlatformImpl24TTKProfileBackgroundView");
        video = objc_getClass("_TtC21TikTokUserProfileImpl43TTKProfileBackgroundVideoPreviewContentView");
    });
    for (int i = 0; v && i < 10; i++, v = v.superview)
        if ((banner && [v isKindOfClass:banner]) || (video && [v isKindOfClass:video])) return YES;
    return NO;
}

// 1 an avatar picture (TikTok avatar CDN), 0 something else, -1 not loaded yet.
static int CLDURLIsAvatar(UIImageView *iv) {
    if (![iv respondsToSelector:sel_registerName("bd_imageURL")]) return 0;
    NSURL *url = CLDImageURLOf(iv);   // 2.1.38: never retains what is not a live object
    if (!url) return -1;
    NSString *path = ((NSURL *)url).path.lowercaseString;
    return [path containsString:@"-avt-"] || [path containsString:@"/avatar"];
}

static void CLDSetBorder(UIView *v, BOOL on) {
    CAShapeLayer *line = objc_getAssociatedObject(v, kBorderKey);
    if (on && (v.bounds.size.width > 220 || v.bounds.size.height > 220)) on = NO;   // stray layout pass
    if (!on || !gBorder) { [line removeFromSuperlayer]; objc_setAssociatedObject(v, kBorderKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); return; }
    if (!line) {
        line = [CAShapeLayer layer];
        line.name = @"cld.border";
        line.fillColor = UIColor.clearColor.CGColor;
        objc_setAssociatedObject(v, kBorderKey, line, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (line.superlayer != v.layer) [v.layer addSublayer:line];
    CLDTouch(v);
    CGRect b = v.bounds;
    CGFloat w = MAX(1.0, MIN(3.0, b.size.width * 0.035));
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    line.frame = b;
    line.path = CLDAvatarPath(b).CGPath;
    line.lineWidth = w * 2;   // the mask hides the outer half of the stroke
    line.strokeColor = (gBorderColor ?: UIColor.blackColor).CGColor;
    line.zPosition = 1000;
    [CATransaction commit];
    CLDSpin(line);
}

static void CLDReshapeFramesUnder(UIView *v);
static void CLDSetMask(UIView *v, BOOL on) {
    CAShapeLayer *mask = objc_getAssociatedObject(v, kMaskKey);
    if (!on) {
        if (!mask) return;
        // 2.1.43: the record goes first, so the guard in -[CALayer setMask:] lets our own removal through
        objc_setAssociatedObject(v, kMaskKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (v.layer.mask == mask) v.layer.mask = nil;
        NSNumber *r = objc_getAssociatedObject(v, kRadiusKey);
        if (r) { v.layer.cornerRadius = r.doubleValue; v.layer.masksToBounds = r.doubleValue > 0; }
        objc_setAssociatedObject(v, kRadiusKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    CGRect b = v.bounds;
    if (b.size.width < 4 || b.size.height < 4) return;
    if (!mask) {
        mask = [CAShapeLayer layer];
        mask.name = @"cld.mask";
        objc_setAssociatedObject(v, kMaskKey, mask, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(v, kRadiusKey, @(v.layer.cornerRadius), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CLDTouch(v);
        // 19.12, 2.1.164 (owner: «рамки иногда не сразу принимают форму аватара»): a frame drawn round the picture before
        // its shape came (the lace follows the outline) is drawn again for the shape now
        __weak UIView *wv = v;
        dispatch_async(dispatch_get_main_queue(), ^{ if (wv) CLDReshapeFramesUnder(wv); });
    }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    mask.frame = b;
    mask.path = CLDAvatarPath(b).CGPath;
    // TikTok re-applies its round clip on later layouts; with masksToBounds off that
    // corner radius no longer clips, so the shape stays visible (a squircle inside a
    // circle clip would still look round).
    // 2.1.7 (owner: «при выходе из историй аватарка на пол секунды становится квадратной»): the radius itself stays.
    // TikTok's story transitions read the avatar's cornerRadius for the shape the flying picture lands in; at 0 it
    // landed square. Without masksToBounds the radius clips nothing, so our mask alone still gives the shape. A layer
    // with its own border keeps the old behaviour (a round border would show inside a shape bigger than the circle).
    if (v.layer.borderWidth > 0) v.layer.cornerRadius = 0;
    v.layer.masksToBounds = NO;
    v.layer.mask = mask;
    [CATransaction commit];
    CLDSpinOn(mask, v.layer);   // a mask runs on the masked layer's clock
}

// For a wrapper that also holds other things (the profile "+" story button, a live
// badge): only switch its round clip off instead of masking it, so those stay whole.
static const void *kClipKey = &kClipKey;   // the wrapper's masksToBounds before we turned it off
// 2.1.66 (owner's photo: a dark square behind a shaped avatar on a profile): such a wrapper often has a fill of its own
// (TikTok's placeholder behind the picture) that its round clip used to cut to a circle; with the clip off it showed as a
// square. While the clip is off the fill is off too (given back with the clip).
static const void *kClipFillKey = &kClipFillKey;
// 2.1.98 (owner: «на светлой теме во входящих аватарки с белыми квадратами»): a wrapper with a square light fill of its own
// (the page's white behind the picture) showed round a shaped avatar as a square; it is let go too, round or not.
static BOOL CLDLightPlateFill(CGColorRef c) {
    if (!c || CGColorGetAlpha(c) < 0.3) return NO;
    UIColor *u = [UIColor colorWithCGColor:c];
    CGFloat r = 0, g = 0, b = 0, a = 0;
    if (![u getRed:&r green:&g blue:&b alpha:&a]) { CGFloat w = 0; if (![u getWhite:&w alpha:&a]) return NO; r = g = b = w; }
    CGFloat mx = MAX(r, MAX(g, b)), mn = MIN(r, MIN(g, b));
    // 18.12 (owner, Saved 326716: black corners round the framed avatars in «Отправить»): a near-black neutral plate is
    // let go as well — on the dark theme TikTok fills the square behind the picture with it
    if (mx < 0.16 && mx - mn < 0.05) return YES;
    return mx > 0.85 && (mx - mn) / MAX(mx, 0.01) < 0.15;
}
// 2.1.112 (owner: «сверху, где истории, вокруг аватарок белые квадраты»): in the story row the white is drawn by a view INSIDE
// the wrapper whose round clip is let go (a square light plate as big as it), so it is let go too, and given back with the clip.
static const void *kClipKidsKey = &kClipKidsKey;
static void CLDUnfillKids(UIView *v) {
    NSMutableArray<UIView *> *kids = objc_getAssociatedObject(v, kClipKidsKey);
    CGFloat W = v.bounds.size.width;
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithArray:v.subviews];
    for (int n = 0; q.count && n < 24; n++) {
        UIView *k = q.firstObject; [q removeObjectAtIndex:0];
        if ([k isKindOfClass:UIImageView.class] || objc_getAssociatedObject(k, kClipFillKey)) continue;
        CGSize ks = k.bounds.size;
        BOOL plate = ks.width >= W * 0.8 && fabs(ks.width - ks.height) <= 4 && k.layer.cornerRadius < ks.width * 0.3
                  && CLDLightPlateFill(k.layer.backgroundColor);
        if (plate) {
            objc_setAssociatedObject(k, kClipFillKey, (__bridge id)k.layer.backgroundColor, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            k.layer.backgroundColor = NULL;
            if (!kids) { kids = [NSMutableArray array]; objc_setAssociatedObject(v, kClipKidsKey, kids, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
            [kids addObject:k];
        }
        if (ks.width >= W * 0.8) [q addObjectsFromArray:k.subviews];   // one level more inside a full-size child
    }
}
static void CLDRefillKids(UIView *v) {
    NSMutableArray<UIView *> *kids = objc_getAssociatedObject(v, kClipKidsKey);
    for (UIView *k in kids) {
        id fill = objc_getAssociatedObject(k, kClipFillKey);
        if (fill) { k.layer.backgroundColor = (__bridge CGColorRef)fill; objc_setAssociatedObject(k, kClipFillKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    }
    objc_setAssociatedObject(v, kClipKidsKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static void CLDSetUnclip(UIView *v, BOOL on) {
    NSNumber *was = objc_getAssociatedObject(v, kClipKey);
    if (on) {
        if (!was) objc_setAssociatedObject(v, kClipKey, @(v.layer.masksToBounds), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        v.layer.masksToBounds = NO;
        BOOL squareish = v.bounds.size.width >= 16 && fabs(v.bounds.size.width - v.bounds.size.height) <= 4;
        if (squareish && (v.layer.cornerRadius >= v.bounds.size.width * 0.3 || CLDLightPlateFill(v.layer.backgroundColor))
            && !objc_getAssociatedObject(v, kClipFillKey)) {
            CGColorRef bg = v.layer.backgroundColor;
            if (bg && CGColorGetAlpha(bg) > 0.02) {
                objc_setAssociatedObject(v, kClipFillKey, (__bridge id)bg, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                v.layer.backgroundColor = NULL;
            }
        }
        if (squareish && [objc_getAssociatedObject(v, kClipKey) boolValue]) CLDUnfillKids(v);   // it used to clip: what it hid inside comes out now
    } else if (was) {
        CLDRefillKids(v);
        v.layer.masksToBounds = was.boolValue;
        objc_setAssociatedObject(v, kClipKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        id fill = objc_getAssociatedObject(v, kClipFillKey);
        if (fill) { v.layer.backgroundColor = (__bridge CGColorRef)fill; objc_setAssociatedObject(v, kClipFillKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    }
}

// A corner badge / online dot: a small view (named *Badge* / *Online* / *Active*, or a small
// saturated round view) that sits near the avatar's edge, so a shape mask on an ancestor cuts it.
static BOOL CLDIsCornerBadge(UIView *v) {
    CGSize s = v.bounds.size;
    if (s.width < 6 || s.width > 24 || fabs(s.width - s.height) > 3 || v.hidden || v.alpha < 0.05) return NO;
    NSString *n = NSStringFromClass(v.class);
    if ([n containsString:@"Badge"] || [n containsString:@"Online"] || [n containsString:@"Active"] || [n containsString:@"Dot"] ||
        [n containsString:@"Mark"] || [n containsString:@"Tag"]) return YES;
    CGFloat h = 0, sat = 0, b = 0, a = 0;
    UIColor *c = v.backgroundColor;
    if (!c && [v.layer isKindOfClass:CAShapeLayer.class]) c = [UIColor colorWithCGColor:((CAShapeLayer *)v.layer).fillColor];
    return [c getHue:&h saturation:&sat brightness:&b alpha:&a] && a > 0.6 && sat > 0.3 && b > 0.4;
}

// Does `v` show anything besides `child` (the branch that leads to the picture)?
static BOOL CLDHasOtherContent(UIView *v, UIView *child) {
    for (UIView *s in v.subviews)
        if (s != child && !s.hidden && s.alpha > 0.01 && s.bounds.size.width > 1 && ![s.layer.name isEqualToString:@"cld.frame"]) return YES;
    return NO;
}

// 0.56 (owner: «при форме аватара обрезается точка статуса онлайн»): the online dot / verified
// badge is a sibling of the picture and loads after the shape mask is applied, so a masked
// ancestor clips it. Any corner badge that sticks out of a masked ancestor frees that ancestor's
// clip (its pictures keep their own shape). Runs on every avatar layout.
// A visible corner badge anywhere inside `v` (a wrapper holding one is never shape-masked).
static BOOL CLDHasBadgeIn(UIView *v, int depth) {
    for (UIView *s in v.subviews) {
        if (CLDIsCornerBadge(s)) return YES;
        if (depth > 0 && !s.hidden && CLDHasBadgeIn(s, depth - 1)) return YES;
    }
    return NO;
}

// 0.58 (owner's inbox dump: the dot TTKAvatarCommonBadgeView sits INSIDE the 56 pt wrapper, at
// its corner — 0.56 only freed it when it stuck out of the rectangle, but the shape cuts the
// corner even inside it). A badge's ancestors lose OUR shape mask (cld.mask) whatever the
// geometry — the picture's own view keeps its shape — and round clips it sticks out of open.
static void CLDFreeBadgeUp(UIView *badge) {
    if (!badge.superview) return;
    int i = 0;
    for (UIView *up = badge.superview; up && i < 4; up = up.superview, i++) {
        if ([up isKindOfClass:UIImageView.class]) continue;
        if ([up.layer.mask.name isEqualToString:@"cld.mask"]) {
            CLDSetMask(up, NO);
            CLDSetUnclip(up, YES);
            continue;
        }
        CGRect r = [badge convertRect:badge.bounds toView:up];
        BOOL clips = up.layer.masksToBounds || up.clipsToBounds;
        if (clips && !CGRectContainsRect(up.bounds, r)) {
            CGFloat radius = up.layer.cornerRadius;
            up.clipsToBounds = NO; up.layer.masksToBounds = NO;
            for (UIView *sv in up.subviews)
                if ([sv isKindOfClass:UIImageView.class] && sv != badge) { sv.layer.cornerRadius = radius > 0 ? radius : sv.bounds.size.width / 2; sv.layer.masksToBounds = YES; }
        }
        if (up.bounds.size.width > 120) break;   // past the avatar block
    }
}

static void CLDFreeAvatarBadges(UIView *root, int depth) {
    for (UIView *v in root.subviews) {
        if (CLDIsCornerBadge(v)) { CLDFreeBadgeUp(v); continue; }
        if (depth > 0) CLDFreeAvatarBadges(v, depth - 1);
    }
}

// host: the hooked view. inner: where the picture is (nil → search). uid: the
// user the host shows, when the class knows it (nil → match by image URL).
// host: a view known to show an avatar. byURL: only the picture's URL says it is one.

#pragma mark - Avatar frames («Рамки аватаров», avatar.frame, 0.60)

// One universal overlay for every avatar the mod already recognises (the same entry point as the
// shapes — CLDShapeAvatarEx — so profile, feed, comments, chats, lists, stories, reposts all get
// it with no per-screen code). Only the decorative picture is drawn (backdrop / ring cut out
// offline, CLDFrameAssets.h); each asset knows where the AVATAR circle sits in its own pixels, so
// the picture is scaled by the avatar's radius and centred on it — any size, any shape (the
// shapes are inscribed in the same square). It lives in the nearest ancestor that does NOT clip,
// above the avatar's whole block: shape masks, round clips and story rings never cut it, and the
// online dot / badges stay under it untouched. One overlay per avatar picture, never two.
static NSInteger gFrame = 0;                   // avatar.frame: 0 off, 1… = cld_frames[n-1], 101… badge frames
static BOOL gSocialFrames = NO;                // 0.84: anyone on the badges server wears a frame
static const void *kDecoKey = &kDecoKey;       // on the avatar picture: its overlay
static const void *kWantDecoKey = &kWantDecoKey; // on the avatar picture: it had a frame and only left the window (0.74)
static NSHashTable *gDecos;                    // every overlay alive (weak), for the sweep

// 0.64 (owner: «рамки иногда берут форму аватара»): a plain UIView drawing through its layer, NOT a
// UIImageView — the avatar search (largest image view in the block) and every UIImageView hook
// (shape mask, accent tint, share-sheet avatars) no longer see it.
@interface CLDFrameDeco : UIView
@property (nonatomic, weak) UIView *picture;
@property (nonatomic) NSInteger kind;
@property (nonatomic) BOOL covered;              // 0.71: last occlusion answer (see CLDDecoAlpha)
@property (nonatomic) CFTimeInterval coveredAt;  // when it was asked
@property (nonatomic, weak) UIView *cover;       // 0.75: a bar of the screen above the avatar (see CLDLayoutDeco)
@end
@implementation CLDFrameDeco
@end

// 0.84 (owner: «рамки за бейдж — каждый бейдж своя рамка»): kinds 101… are BADGE frames — a ring in
// the badge's own gradient around the avatar with the badge's emblem at the bottom. Kind 100 + i is
// the i-th catalog badge; only someone holding that badge can wear it.
static const CGFloat kBadgeFrameSide = 240, kBadgeFrameR = 86;   // the picture, and the avatar circle in it
static NSString *CLDBadgeFrameBID(NSInteger kind) {
    NSArray *ids = CLDRegistry.shared.catalogIDs;
    return kind > 100 && kind - 101 < (NSInteger)ids.count ? ids[(NSUInteger)(kind - 101)] : nil;
}
NSInteger CLDBadgeFrameKind(NSString *bid) {
    NSUInteger i = [CLDRegistry.shared.catalogIDs indexOfObject:bid ?: @""];
    return i == NSNotFound ? 0 : 101 + (NSInteger)i;
}
// 2.1.4 (owner: «ПОЛНОСТЬЮ удали все существующие рамки и обводку; рамки выдаются только через бота и админ-панель;
// пока одна рамка (фото 8): лучи — подстраивается под форму аватара и вращается вместе с ней»). Kind 200 = «Лучи»,
// the only frame left; the picture frames (1…) and badge rings (101…) are no longer worn.
static const NSInteger kRaysKind = 200;
static const CGFloat kRaysSide = 360, kRaysR = 90;   // the picture, and the avatar circle in it
static BOOL CLDFrameKindValid(NSInteger k) { return k == kRaysKind; }

// 0.100 (owner: «перепиши рамки за бейджи — они круглые в отличие от обычных, у них должна быть своя логика;
// чтобы не пропадали от каждого действия; в профиле перекрывает плюсик»). A badge frame is no longer an overlay
// picture floating above the screen (the picture frames' machinery: screen-root host, display link, occlusion
// tests — any of which hid it on a scroll / sheet / tab switch, and it stuck out over the «+»). It is a ring
// INSIDE the avatar's own edge, drawn by layers on the avatar picture itself: it moves, fades and is clipped
// exactly with the picture, nothing else is ever tested, and the «+» / online dot (siblings above the
// picture) stay on top. It follows the avatar's shape (circle, squircle, …).
static UIImage *CLDBadgeEmblemImage(NSInteger kind) {
    static NSMutableDictionary<NSNumber *, UIImage *> *cache;
    if (!cache) cache = [NSMutableDictionary dictionary];
    UIImage *hit = cache[@(kind)];
    if (hit) return hit;
    CLDBadgeDef *d = [CLDRegistry.shared badgeForID:CLDBadgeFrameBID(kind)];
    if (!d) return nil;
    UIColor *c1 = [CLDTheme colorFromHex:d.c1], *c2 = [CLDTheme colorFromHex:d.c2];
    const CGFloat S = 60, er = 26;
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.opaque = NO;
    fmt.scale = 3;
    UIImage *img = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(S, S) format:fmt] imageWithActions:^(UIGraphicsImageRendererContext *rc) {
        CGContextRef cx = rc.CGContext;
        CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
        CGGradientRef g = CGGradientCreateWithColors(sp, (__bridge CFArrayRef)@[(id)c1.CGColor, (id)c2.CGColor], NULL);
        CGPoint ec = CGPointMake(S / 2, S / 2);
        UIBezierPath *disc = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(ec.x - er, ec.y - er, er * 2, er * 2)];
        CGContextSaveGState(cx);
        [disc addClip];
        CGContextDrawLinearGradient(cx, g, CGPointMake(ec.x - er, ec.y - er), CGPointMake(ec.x + er, ec.y + er), 0);
        CGContextRestoreGState(cx);
        [[UIColor colorWithWhite:1 alpha:0.9] setStroke];
        disc.lineWidth = 3;
        [disc stroke];
        UIImage *sym = [CLDBadgeSymbol(d, 30) imageWithTintColor:UIColor.whiteColor renderingMode:UIImageRenderingModeAlwaysOriginal];
        if (sym) {
            CGSize ss = sym.size;
            CGFloat k = MIN(30 / MAX(ss.width, 1), 30 / MAX(ss.height, 1));
            CGSize ds = CGSizeMake(ss.width * k, ss.height * k);
            [sym drawInRect:CGRectMake(ec.x - ds.width / 2, ec.y - ds.height / 2, ds.width, ds.height)];
        }
        CGGradientRelease(g);
        CGColorSpaceRelease(sp);
    }];
    if (img) cache[@(kind)] = img;
    return img;
}

// The ring's geometry for an avatar of bounds `b` (shared by the live layers and the menu preview).
static CGFloat CLDBadgeRingWidth(CGRect b) { return MAX(2.0, MIN(b.size.width, b.size.height) * 0.075); }
static CGRect CLDBadgeEmblemRect(CGRect b) {
    CGFloat D = MIN(b.size.width, b.size.height), es = MIN(30, D * 0.30);
    return CGRectMake(CGRectGetMidX(b) - es / 2, CGRectGetMaxY(b) - es - D * 0.015, es, es);
}

// Menu preview: the ring and emblem over a plain avatar disc.
UIImage *CLDBadgeFrameImage(NSInteger kind) {
    static NSMutableDictionary<NSNumber *, UIImage *> *cache;
    if (!cache) cache = [NSMutableDictionary dictionary];
    UIImage *hit = cache[@(kind)];
    if (hit) return hit;
    CLDBadgeDef *d = [CLDRegistry.shared badgeForID:CLDBadgeFrameBID(kind)];
    if (!d) return nil;
    UIColor *c1 = [CLDTheme colorFromHex:d.c1], *c2 = [CLDTheme colorFromHex:d.c2];
    const CGFloat S = 120;
    CGRect b = CGRectMake(0, 0, S, S);
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.opaque = NO;
    fmt.scale = 3;
    UIImage *emblem = CLDBadgeEmblemImage(kind);
    UIImage *img = [[[UIGraphicsImageRenderer alloc] initWithSize:b.size format:fmt] imageWithActions:^(UIGraphicsImageRendererContext *rc) {
        CGContextRef cx = rc.CGContext;
        CGFloat bw = CLDBadgeRingWidth(b);
        [[UIColor colorWithWhite:0.5 alpha:0.35] setFill];
        [[UIBezierPath bezierPathWithOvalInRect:b] fill];
        CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
        CGGradientRef g = CGGradientCreateWithColors(sp, (__bridge CFArrayRef)@[(id)c1.CGColor, (id)c2.CGColor], NULL);
        UIBezierPath *band = [UIBezierPath bezierPathWithOvalInRect:CGRectInset(b, bw / 2, bw / 2)];
        CGContextSaveGState(cx);
        CGContextAddPath(cx, band.CGPath);
        CGContextSetLineWidth(cx, bw);
        CGContextReplacePathWithStrokedPath(cx);
        CGContextClip(cx);
        CGContextDrawLinearGradient(cx, g, CGPointZero, CGPointMake(S, S), 0);
        CGContextRestoreGState(cx);
        UIBezierPath *line = [UIBezierPath bezierPathWithOvalInRect:CGRectInset(b, bw + 0.8, bw + 0.8)];
        line.lineWidth = 1.4;
        [[UIColor colorWithWhite:1 alpha:0.55] setStroke];
        [line stroke];
        if (emblem) [emblem drawInRect:CLDBadgeEmblemRect(b)];
        CGGradientRelease(g);
        CGColorSpaceRelease(sp);
    }];
    if (img) cache[@(kind)] = img;
    return img;
}

@interface CLDBadgeRing : CALayer
@property (nonatomic) NSInteger kind;
@property (nonatomic) CGRect laidOut;
@property (nonatomic) NSInteger shapeSig;
@property (nonatomic, strong) CAGradientLayer *grad;
@property (nonatomic, strong) CAShapeLayer *band, *line;
@property (nonatomic, strong) CALayer *emblem;
@end
@implementation CLDBadgeRing
@end
static const void *kBRingKey = &kBRingKey;   // on the avatar picture: its badge ring
static NSHashTable *gBRings;                  // every ring alive (weak), for a settings change

static void CLDSetBadgeRing(UIView *pic, NSInteger kind) {
    CLDBadgeRing *r = objc_getAssociatedObject(pic, kBRingKey);
    CGRect b = pic.bounds;
    BOOL on = kind > 100 && CLDBadgeFrameBID(kind) && b.size.width >= 18 && b.size.width <= 260 && fabs(b.size.width - b.size.height) < 3;
    if (!on) {
        if (r) { [r removeFromSuperlayer]; objc_setAssociatedObject(pic, kBRingKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        return;
    }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (!r) {
        r = [CLDBadgeRing layer];
        r.name = @"cld.bring";
        r.grad = [CAGradientLayer layer];
        r.grad.startPoint = CGPointMake(0, 0);
        r.grad.endPoint = CGPointMake(1, 1);
        r.band = [CAShapeLayer layer];
        r.band.fillColor = UIColor.clearColor.CGColor;
        r.band.strokeColor = UIColor.blackColor.CGColor;
        r.grad.mask = r.band;
        r.line = [CAShapeLayer layer];
        r.line.fillColor = UIColor.clearColor.CGColor;
        r.line.strokeColor = [UIColor colorWithWhite:1 alpha:0.55].CGColor;
        r.emblem = [CALayer layer];
        r.emblem.contentsGravity = kCAGravityResizeAspect;
        [r addSublayer:r.grad];
        [r addSublayer:r.line];
        [r addSublayer:r.emblem];
        objc_setAssociatedObject(pic, kBRingKey, r, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (!gBRings) gBRings = [NSHashTable weakObjectsHashTable];
        [gBRings addObject:r];
    }
    // Above whatever TikTok draws in the picture (zPosition), under our outline (1000).
    if (r.superlayer != pic.layer) [pic.layer addSublayer:r];
    r.zPosition = 900;
    if (r.kind != kind) {
        CLDBadgeDef *d = [CLDRegistry.shared badgeForID:CLDBadgeFrameBID(kind)];
        r.grad.colors = @[(id)[CLDTheme colorFromHex:d.c1].CGColor, (id)[CLDTheme colorFromHex:d.c2].CGColor];
        UIImage *e = CLDBadgeEmblemImage(kind);
        r.emblem.contents = (__bridge id)e.CGImage;
        r.emblem.contentsScale = e.scale ?: 3;
        r.kind = kind;
    }
    NSInteger sig = (gEnabled ? 1 : 0) | (gShape << 1) | ((gSpin ? 1 : 0) << 8);
    if (!CGRectEqualToRect(r.laidOut, b) || r.shapeSig != sig) {
        CGFloat bw = CLDBadgeRingWidth(b);
        CGRect L = CGRectMake(0, 0, b.size.width, b.size.height);
        NSInteger shape = gEnabled ? gShape : 0;
        UIBezierPath *(^path)(CGRect) = ^UIBezierPath *(CGRect rr) {
            return shape ? CLDAvatarPath(rr) : [UIBezierPath bezierPathWithOvalInRect:rr];
        };
        r.frame = b;
        r.grad.frame = r.bounds;
        r.band.frame = r.bounds;
        r.band.path = path(CGRectInset(L, bw / 2, bw / 2)).CGPath;
        r.band.lineWidth = bw;
        r.line.frame = r.bounds;
        r.line.path = path(CGRectInset(L, bw + 0.6, bw + 0.6)).CGPath;
        r.line.lineWidth = MAX(0.6, b.size.width * 0.011);
        r.emblem.hidden = b.size.width < 34;   // a tiny avatar (lists, the tab bar): ring only
        r.emblem.frame = CLDBadgeEmblemRect(L);
        r.laidOut = b;
        r.shapeSig = sig;
    }
    [CATransaction commit];
}

// «Лучи», drawn once: a warm glow, ~34 golden rays of uneven length out of the avatar's edge, a bright white rim and
// a few sparks — transparent inside the avatar (the hole itself follows the avatar's shape: CLDRaysLayout).
static UIImage *CLDRaysImage(void) {
    static UIImage *img;
    if (img) return img;
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.opaque = NO;
    fmt.scale = 2;
    const CGFloat S = kRaysSide, R = kRaysR, c = S / 2;
    img = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(S, S) format:fmt] imageWithActions:^(UIGraphicsImageRendererContext *rc) {
        CGContextRef cx = rc.CGContext;
        CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
        // glow
        CGFloat gc[] = { 1.0, 0.86, 0.52, 0.75,   1.0, 0.80, 0.40, 0.0 };
        CGFloat gl[] = { 0, 1 };
        CGGradientRef g = CGGradientCreateWithColorComponents(sp, gc, gl, 2);
        CGContextDrawRadialGradient(cx, g, CGPointMake(c, c), R * 0.96, CGPointMake(c, c), R * 1.62, 0);
        CGGradientRelease(g);
        // rays
        __block uint32_t seed = 0x5EED1234;
        CGFloat (^rnd)(void) = ^CGFloat { seed = seed * 1664525u + 1013904223u; return (seed >> 8) / (CGFloat)(1 << 24); };
        CGContextSaveGState(cx);
        CGContextSetShadowWithColor(cx, CGSizeZero, 6, [UIColor colorWithRed:1 green:0.85 blue:0.45 alpha:0.9].CGColor);
        const int n = 34;
        for (int i = 0; i < n; i++) {
            CGFloat a = (CGFloat)i / n * 2 * M_PI + rnd() * 0.08;
            CGFloat len = R * (1.38 + rnd() * 0.42), w = 0.045 + rnd() * 0.035;
            CGPoint p0 = CGPointMake(c + cos(a - w) * R * 0.98, c + sin(a - w) * R * 0.98);
            CGPoint p1 = CGPointMake(c + cos(a + w) * R * 0.98, c + sin(a + w) * R * 0.98);
            CGPoint tip = CGPointMake(c + cos(a) * len, c + sin(a) * len);
            CGContextBeginPath(cx);
            CGContextMoveToPoint(cx, p0.x, p0.y);
            CGContextAddLineToPoint(cx, tip.x, tip.y);
            CGContextAddLineToPoint(cx, p1.x, p1.y);
            CGContextClosePath(cx);
            CGContextSaveGState(cx);
            CGContextClip(cx);
            CGFloat rc2[] = { 1.0, 0.97, 0.85, 0.95,   1.0, 0.82, 0.38, 0.0 };
            CGGradientRef rg = CGGradientCreateWithColorComponents(sp, rc2, gl, 2);
            CGContextDrawLinearGradient(cx, rg, CGPointMake(c + cos(a) * R, c + sin(a) * R), tip, 0);
            CGGradientRelease(rg);
            CGContextRestoreGState(cx);
        }
        CGContextRestoreGState(cx);
        // white rim
        CGContextSaveGState(cx);
        CGContextSetShadowWithColor(cx, CGSizeZero, 8, [UIColor colorWithWhite:1 alpha:0.95].CGColor);
        CGContextSetStrokeColorWithColor(cx, [UIColor colorWithWhite:1 alpha:0.95].CGColor);
        CGContextSetLineWidth(cx, 3.2);
        CGContextStrokeEllipseInRect(cx, CGRectMake(c - R * 1.0, c - R * 1.0, R * 2.0, R * 2.0));
        CGContextRestoreGState(cx);
        // sparks
        for (int i = 0; i < 16; i++) {
            CGFloat a = rnd() * 2 * M_PI, d = R * (1.35 + rnd() * 0.55), rr = 1.2 + rnd() * 1.8;
            CGContextSetFillColorWithColor(cx, [UIColor colorWithRed:1 green:0.9 blue:0.6 alpha:0.6 + rnd() * 0.4].CGColor);
            CGContextFillEllipseInRect(cx, CGRectMake(c + cos(a) * d - rr, c + sin(a) * d - rr, rr * 2, rr * 2));
        }
        CGColorSpaceRelease(sp);
    }];
    return img;
}

static UIImage *CLDFrameImage(NSInteger kind) {
    if (kind == kRaysKind) return CLDRaysImage();
    if (kind > 100) return CLDBadgeFrameImage(kind);
    static UIImage *cache[8];
    if (kind < 1 || kind > CLD_FRAME_COUNT || kind > 8) return nil;
    if (!cache[kind - 1]) {
        const CLDFrameAsset *a = &cld_frames[kind - 1];
        cache[kind - 1] = [UIImage imageWithData:[NSData dataWithBytesNoCopy:(void *)a->png length:a->len freeWhenDone:NO]];
    }
    return cache[kind - 1];
}

@interface CLDAvatarWeakBox : NSObject
@property (nonatomic, weak) id obj;
@end
@implementation CLDAvatarWeakBox
@end
static CLDAvatarWeakBox *CLDWeakBoxOf(id o) { CLDAvatarWeakBox *b = [CLDAvatarWeakBox new]; b.obj = o; return b; }

static BOOL CLDClips(UIView *v) { return v.clipsToBounds || v.layer.masksToBounds || v.layer.mask != nil; }

// 0.63 (owner's photos: «рамки слишком огромные»): the decoration is drawn at 60 % of the asset's own
// fit, shrunk towards the avatar's TOP edge — the hands / paws stay on the rim, much less sticks out.
// 0.69 (owner: «в некоторых местах рамки мельче»): the same 60 % everywhere, never shrunk further.
static const CGFloat kDecoScale = 0.60;

// 0.75 (owner: «рамки часто отстают от аватарок»): where the picture really is on screen. With no
// animation between it and the host, the model rect — written before the frame is committed
// (the run-loop observer in CLDDecoClockStart), so the overlay and the list move in the same frame.
// While something between them animates (a cell sliding in, a panel easing), the model already
// holds the END of the move: the on-screen (presentation) position is followed instead.
// 2.1.47 (owner: «мод нагревает телефон»): the frames' display link ran at up to 120 Hz for as long as any framed
// avatar existed, so the screen never dropped to the video's rate. Now it sleeps once nothing has moved for half a
// second, and the run-loop observer (any touch, scroll, layout or new animation) wakes it.
static BOOL gDecoMoved;
static CGRect CLDPicRect(UIView *pic, UIView *host) {
    BOOL animating = NO;
    for (UIView *v = pic; v && v != host; v = v.superview) if (v.layer.animationKeys.count) { animating = YES; break; }
    if (animating) gDecoMoved = YES;
    if (animating) {
        CALayer *pl = pic.layer.presentationLayer, *hl = host.layer.presentationLayer;
        if (pl && hl) {
            CGRect r = [pl convertRect:pl.bounds toLayer:hl];
            if (!CGRectIsNull(r) && isfinite(r.origin.x) && isfinite(r.origin.y)) return r;
        }
    }
    return [pic convertRect:pic.bounds toView:host];
}

// Where the decoration goes, in `host` coordinates.
static CGRect CLDDecoRectFor(CGRect pr, NSInteger kind, CGFloat scale) {
    if (kind == kRaysKind) {   // centred on the avatar, its circle = the avatar's
        CGFloat k = (pr.size.width / 2.0) / kRaysR;
        return CGRectMake(CGRectGetMidX(pr) - kRaysSide / 2 * k, CGRectGetMidY(pr) - kRaysSide / 2 * k, kRaysSide * k, kRaysSide * k);
    }
    if (kind > 100) {   // a badge frame: drawn around the avatar at its own size
        CGFloat k = (pr.size.width / 2.0) / kBadgeFrameR;
        return CGRectMake(CGRectGetMidX(pr) - kBadgeFrameSide / 2 * k, CGRectGetMidY(pr) - kBadgeFrameSide / 2 * k, kBadgeFrameSide * k, kBadgeFrameSide * k);
    }
    if (kind < 1 || kind > CLD_FRAME_COUNT) return CGRectZero;
    const CLDFrameAsset *a = &cld_frames[kind - 1];
    CGFloat k = (pr.size.width / 2.0) / a->r;
    CGRect f = CGRectMake(CGRectGetMidX(pr) - a->cx * k, CGRectGetMidY(pr) - a->cy * k, a->w * k, a->h * k);
    CGPoint p = CGPointMake(CGRectGetMidX(pr), CGRectGetMinY(pr));   // scale about the top-centre of the avatar
    return CGRectMake(p.x + (f.origin.x - p.x) * scale, p.y + (f.origin.y - p.y) * scale,
                      f.size.width * scale, f.size.height * scale);
}
static CGRect CLDDecoRect(UIView *pic, UIView *host, NSInteger kind) {
    return CLDDecoRectFor([pic convertRect:pic.bounds toView:host], kind, kDecoScale);
}

// 2.1.78 (owner: «рамки прыгают… возьми логику рамок с маргиТ полностью»): the frame hangs on the avatar's own block, as the
// reference does with a view's overlay: it moves and recycles with the avatar, so it can never lag behind or jump. The
// parents let it stick out, only as far up as it takes, and never past a list (its rows don't overlap). The block that
// rounds the picture itself (a radius or a mask that clips) keeps its clip: the frame goes one level above it.
// (Before: the topmost screen view, followed every frame by a display link — a beat behind on every move.)
static BOOL CLDShapeClipper(UIView *v) {
    return v.layer.mask != nil || ((v.clipsToBounds || v.layer.masksToBounds) && v.layer.cornerRadius > 1);
}
static UIView *CLDDecoHost(UIView *pic, NSInteger kind) {
    UIView *host = pic.superview;
    CGFloat w = pic.bounds.size.width;
    for (int i = 0; host && i < 3 && (CLDShapeClipper(host) || host.bounds.size.width < w * 0.9); i++) host = host.superview;
    if (!host || [host isKindOfClass:UIWindow.class]) return nil;
    for (UIView *a = host; a && ![a isKindOfClass:UIWindow.class]; a = a.superview) {
        if ([a isKindOfClass:UIScrollView.class]) break;
        CGRect r = CLDDecoRect(pic, a, kind);
        if (CGRectContainsRect(CGRectInset(a.bounds, -0.5, -0.5), r)) break;   // it fits from here up
        if (!(a.clipsToBounds || a.layer.masksToBounds)) continue;
        if (a != host && CLDShapeClipper(a)) break;   // a rounded card keeps its corners
        a.clipsToBounds = NO;
        a.layer.masksToBounds = NO;
    }
    return host;
}

// 0.70 (owner: «рамки перекрывают «мысли» в профиле»): the thought / note bubble over an avatar
// (TTKThoughtBubbleBackgroundView in the profile, the notes over the inbox's story avatars) stays on
// top — its shape is cut out of the frame. Found once per placement near the avatar.
static BOOL CLDIsNoteBubble(UIView *v) {
    NSString *n = NSStringFromClass(v.class);
    return [n containsString:@"ThoughtBubble"] || [n containsString:@"NoteBubble"] || [n containsString:@"StoryNote"] ||
           [n containsString:@"ThoughtContent"] || [n containsString:@"ThoughtEntrance"];
}
static UIView *CLDFindNoteBubble(UIView *root, int depth) {
    for (UIView *s in root.subviews) {
        if (s.hidden || s.alpha < 0.05 || [s isKindOfClass:CLDFrameDeco.class]) continue;
        if (CLDIsNoteBubble(s)) return s;
        if (depth > 0) { UIView *f = CLDFindNoteBubble(s, depth - 1); if (f) return f; }
    }
    return nil;
}
static UIView *CLDNoteBubbleNear(UIView *pic) {
    // 0.71 (owner: «сделай, чтобы рамки снова перекрывали «мысли», только нормально»): the frame is
    // whole again, drawn over the bubble — no hole cut out of it.
    if (YES) return nil;
    UIView *up = pic.superview;
    for (int i = 0; up && i < 4; i++, up = up.superview) {
        UIView *b = CLDFindNoteBubble(up, 3);
        if (b) return b;
        if (up.bounds.size.width > pic.bounds.size.width * 3) break;   // past the avatar's block
    }
    return nil;
}
static const void *kNoteKey = &kNoteKey;   // on a deco: the note bubble it leaves visible (weak box)

// 0.73 (owner: «скрытие мыслей не работает»): the bubbles are not only the profile's
// TTKThoughtBubbleBackgroundView — the inbox's notes over story avatars are TTKStoryNoteBubbleView,
// the «add a thought» entry ThoughtEntranceTriggerView (TikTokSocialImplSwift)… Every avatar's
// layout looks around it and hides any such bubble while avatar.hideThoughts is on.
static NSHashTable<UIView *> *gHiddenNotes;
static void CLDHideNotesIn(UIView *root, int depth, BOOL hide) {
    for (UIView *s in root.subviews) {
        if (CLDIsNoteBubble(s)) {
            if (hide && !s.hidden) {
                if (!gHiddenNotes) gHiddenNotes = [NSHashTable weakObjectsHashTable];
                [gHiddenNotes addObject:s];
                s.hidden = YES;
            }
            continue;
        }
        if (depth > 0) CLDHideNotesIn(s, depth - 1, hide);
    }
}
static void CLDHideNotesNear(UIView *pic) {
    if (![CLDSettings.shared boolForKey:@"avatar.hideThoughts"]) return;
    UIView *up = pic.superview;
    for (int i = 0; up && i < 4; i++, up = up.superview) {
        CLDHideNotesIn(up, 3, YES);
        if (up.bounds.size.width > pic.bounds.size.width * 3) break;   // past the avatar's block
    }
}
void CLDShowHiddenNotes(void) {   // the switch went off: TikTok's bubbles back
    for (UIView *v in gHiddenNotes.allObjects) v.hidden = NO;
    [gHiddenNotes removeAllObjects];
}

// Shown only while the picture really is: hidden / faded anywhere between it and the host hides it,
// and so does a picture scrolled (or clipped) out of a list or container between them.
static CGFloat CLDDecoAlpha(UIView *pic, UIView *host, CLDFrameDeco *d) {
    CGFloat a = 1;
    CGPoint c = CGPointMake(CGRectGetMidX(pic.bounds), CGRectGetMidY(pic.bounds));
    for (UIView *v = pic; v && v != host; v = v.superview) {
        if (v.hidden) return 0;
        a *= v.alpha;
        if (v != pic && CLDClips(v) && ![v.layer.mask.name isEqualToString:@"cld.mask"] &&
            !CGRectContainsPoint(v.bounds, [pic convertPoint:c toView:v])) return 0;
    }
    // Under the status bar / a screen's top bar area of the host: gone with the avatar.
    CGPoint ch = [pic convertPoint:c toView:host];
    if (ch.y < host.safeAreaInsets.top) return 0;
    // 0.70 (owner: «когда печатаешь комментарий, рамки под плашкой комментов не скрываются»): the
    // avatar is under something else of the screen — the comment field, a panel, a bar: what a touch
    // at the avatar's centre would reach is neither inside its list nor around it → hidden.
    // 0.71 optimisation: the hit test runs at most every 0.12 s per overlay (a scroll frame reuses it).
    CFTimeInterval now = CACurrentMediaTime();
    if (!d || now - d.coveredAt > 0.12) {
        UIView *container = pic.superview;
        for (UIView *v = pic.superview; v && v != host; v = v.superview) if ([v isKindOfClass:UIScrollView.class]) { container = v; break; }
        UIView *hit = [host hitTest:ch withEvent:nil];
        BOOL covered = hit && container && ![hit isDescendantOfView:container] && ![container isDescendantOfView:hit];
        // 2.1.10 (owner: «частая пропажа рамки аватара»): TikTok's profile header hands touches in its empty parts to
        // the grid under it (its own -hitTest:), so the grid «covered» the avatar and the frame went. Only something
        // that is really drawn over the avatar counts: on the way from the hit view up to the host, a view with an
        // opaque fill or a blur that contains the avatar's centre.
        if (covered) {
            BOOL drawn = NO;
            for (UIView *v = hit; v && v != host && !drawn; v = v.superview) {
                if ([pic isDescendantOfView:v]) break;   // an ancestor of the avatar itself is not over it
                CGFloat a = v.backgroundColor ? CGColorGetAlpha(v.backgroundColor.CGColor) : 0;
                BOOL fill = (a >= 0.5 && v.alpha >= 0.5) || [v isKindOfClass:UIVisualEffectView.class];
                if (fill && CGRectContainsPoint(v.bounds, [host convertPoint:ch toView:v])) drawn = YES;
            }
            covered = drawn;
        }
        if (d) { d.covered = covered; d.coveredAt = now; }
        // 0.75 (owner: «в профиле, когда аватарка уходит вниз при свайпе вверх, рамку ещё чуть-чуть видно»):
        // what is drawn at the TOP of the frame — a bar of the screen (the profile's top bar, the
        // comment panel's header) that is not the avatar's list — is remembered; CLDLayoutDeco cuts
        // the frame along its lower edge once the avatar slides under it.
        if (d && !CGRectIsEmpty(d.frame)) {
            CGPoint tp = CGPointMake(CGRectGetMidX(d.frame), CGRectGetMinY(d.frame) + 2);
            UIView *top = CGRectContainsPoint(host.bounds, tp) ? [host hitTest:tp withEvent:nil] : nil;
            if (top && container && ![top isDescendantOfView:container] && ![container isDescendantOfView:top]) {
                UIView *bar = top;
                while (bar.superview && bar.superview != host && ![container isDescendantOfView:bar.superview]) bar = bar.superview;
                if (![pic isDescendantOfView:bar] && bar.bounds.size.width >= pic.bounds.size.width * 2) d.cover = bar;
            }
        }
        if (covered) return 0;
    } else if (d.covered) return 0;
    return a;
}

static void CLDDropDeco(CLDFrameDeco *d) {
    UIView *pic = d.picture;
    if (pic && objc_getAssociatedObject(pic, kDecoKey) == d) objc_setAssociatedObject(pic, kDecoKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [d removeFromSuperview];
    [gDecos removeObject:d];
}

// The rays fill the overlay; the avatar itself shows through a hole of ITS shape (the user's own shaped avatar:
// that shape; anyone else: a circle), and with «Вращение формы» the rays turn with it. A story ring stays visible
// through the rays' soft inner edge (they are 90 % opaque).
static void CLDRaysLayout(CLDFrameDeco *d, UIView *pic, CGSize size) {
    CALayer *rays = nil;
    for (CALayer *l in d.layer.sublayers) if ([l.name isEqualToString:@"cld.rays"]) { rays = l; break; }
    if (!rays) return;
    CGRect b = CGRectMake(0, 0, size.width, size.height);
    BOOL shaped = pic.layer.mask != nil && gShape != 0;
    NSInteger sig = ((NSInteger)lround(size.width) << 8) | (shaped ? gShape : 0) | ((gSpin && shaped) ? 64 : 0);
    if ([[rays valueForKey:@"cldSig"] integerValue] == sig && sig) return;
    [rays setValue:@(sig) forKey:@"cldSig"];
    rays.frame = b;
    rays.opacity = 0.9;
    CGFloat k = size.width / kRaysSide, r = kRaysR * k;
    CGRect hole = CGRectMake(size.width / 2 - r, size.height / 2 - r, r * 2, r * 2);
    UIBezierPath *p = [UIBezierPath bezierPathWithRect:CGRectInset(b, -2, -2)];
    [p appendPath:shaped ? CLDAvatarPath(hole) : [UIBezierPath bezierPathWithOvalInRect:hole]];
    p.usesEvenOddFillRule = YES;
    CAShapeLayer *m = [rays.mask isKindOfClass:CAShapeLayer.class] ? (CAShapeLayer *)rays.mask : [CAShapeLayer layer];
    m.frame = b;
    m.fillRule = kCAFillRuleEvenOdd;
    m.path = p.CGPath;
    rays.mask = m;
    [CLDShapes spinLayer:rays seconds:gSpinSecs on:gSpin && shaped];
}

static void CLDLayoutDeco(CLDFrameDeco *d) {
    UIView *pic = d.picture, *host = d.superview;
    if (!pic || !host || !pic.window || pic.window != host.window || ![pic isDescendantOfView:host] || !CLDFrameKindValid(d.kind)) { CLDDropDeco(d); return; }
    CGRect pr = CLDPicRect(pic, host);
    // 0.84 (owner's photo 7: a frame across the whole screen): an avatar blown up by a transition
    // (opening a story / the avatar viewer) is no avatar any more — the frame hides until it is back.
    if (pr.size.width > 200 || pr.size.height > 200) {
        if (d.alpha > 0) { [CATransaction begin]; [CATransaction setDisableActions:YES]; d.alpha = 0; [CATransaction commit]; }
        return;
    }
    CGRect f = CLDDecoRectFor(pr, d.kind, kDecoScale);
    CGFloat alpha = CLDDecoAlpha(pic, host, d);
    // 0.75: the bar above (CLDDecoAlpha) hides the frame's top as the avatar slides under it. At rest
    // the frame may reach over the bar (as before); from the moment the avatar's top meets the bar's
    // edge the visible part shrinks continuously, and once the avatar is under it nothing pokes out.
    CGFloat cut = 0;
    UIView *cv = d.cover;
    if (cv && alpha > 0) {
        if (!cv.window || cv.window != host.window || cv.hidden || cv.alpha < 0.05 || ![cv isDescendantOfView:host]) d.cover = nil;
        else {
            CGRect br = [cv convertRect:cv.bounds toView:host];
            if (CGRectGetMaxX(br) > CGRectGetMinX(f) && CGRectGetMinX(br) < CGRectGetMaxX(f) && CGRectGetMinY(br) <= CGRectGetMinY(pr)) {
                CGFloat gap = CGRectGetMinY(pr) - CGRectGetMaxY(br), over = MAX(0, CGRectGetMinY(pr) - CGRectGetMinY(f));
                if (gap < 0) cut = CGRectGetMaxY(br) - MAX(0, over + gap) - CGRectGetMinY(f);
            }
        }
    }
    if (cut >= f.size.height - 1) alpha = 0;
    CGRect cur = d.frame;
    BOOL moved = fabs(cur.origin.x - f.origin.x) > 0.2 || fabs(cur.origin.y - f.origin.y) > 0.2 ||
                 fabs(cur.size.width - f.size.width) > 0.2 || fabs(cur.size.height - f.size.height) > 0.2;
    if (!moved && fabs(d.alpha - alpha) <= 0.01 && !d.layer.mask && cut <= 0.5) return;   // nothing to write this frame
    gDecoMoved = YES;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (moved) d.frame = f;
    if (fabs(d.alpha - alpha) > 0.01) d.alpha = alpha;
    if (cut <= 0.5) {
        if (d.layer.mask) d.layer.mask = nil;
    } else {
        static CGColorRef black;
        if (!black) { CGFloat c[4] = {0, 0, 0, 1}; CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB(); black = CGColorCreate(sp, c); CGColorSpaceRelease(sp); }
        CALayer *m = [d.layer.mask.name isEqualToString:@"cld.barcut"] ? d.layer.mask : [CALayer layer];
        m.name = @"cld.barcut";
        m.backgroundColor = black;
        m.frame = CGRectMake(0, cut, f.size.width, MAX(0, f.size.height - cut));
        d.layer.mask = m;
    }
    if (d.kind == kRaysKind) CLDRaysLayout(d, pic, f.size);
    [CATransaction commit];
}

// 0.73 (owner: «рамки должны быть привязаны к аватаркам, чтобы никогда не отставали — в комментах при
// листании отстают»): the comment list moves its avatars by more than its scroll offset (the panel
// itself slides, cells settle), so a scroll hook alone left them a beat behind. While overlays exist
// a display link (the screen's own rate, up to 120 Hz) puts each one on its avatar every frame; only
// a frame that really changed is written, the occlusion test stays throttled (CLDDecoAlpha).
@interface CLDDecoClock : NSObject
@end
static CADisplayLink *gDecoLink;
static CFTimeInterval gDecoSheetCheckAt, gDecoBusyUntil;
static BOOL gDecoSheetUp;
static void CLDDecoWake(void) {
    gDecoBusyUntil = CACurrentMediaTime() + 0.5;
    if (gDecoLink.paused) gDecoLink.paused = NO;
}
static void CLDDecoSweep(void) {
    for (CLDFrameDeco *d in gDecos.allObjects) { d.coveredAt = 0; CLDLayoutDeco(d); }   // a fresh occlusion answer
    if (!gDecos.count) { [gDecoLink invalidate]; gDecoLink = nil; }
}
@implementation CLDDecoClock
- (void)tick:(CADisplayLink *)link {
    CFTimeInterval now = CACurrentMediaTime();
    if (now - gDecoSheetCheckAt > 0.5) {   // 0.68: nothing moves under Files / share (asked twice a second)
        extern BOOL CLDSystemSheetUp(void);
        gDecoSheetCheckAt = now;
        gDecoSheetUp = CLDSystemSheetUp();
    }
    if (gDecoSheetUp) return;
    if (!gDecos.count) { [gDecoLink invalidate]; gDecoLink = nil; return; }
    gDecoMoved = NO;
    for (CLDFrameDeco *d in gDecos.allObjects) CLDLayoutDeco(d);
    if (gDecoMoved) gDecoBusyUntil = now + 0.5;
    else if (now > gDecoBusyUntil) link.paused = YES;   // at rest: no frames until something happens
}
@end
static void CLDDecoClockStart(void) {
    // 0.75: also right before every commit (Core Animation's own observer runs at order 2000000): a
    // list moved by a touch this run-loop pass and its frames go to the screen in the same frame.
    static CFRunLoopObserverRef obs;
    if (!obs) {
        obs = CFRunLoopObserverCreateWithHandler(NULL, kCFRunLoopBeforeWaiting, true, 1999000,
                                                 ^(__unused CFRunLoopObserverRef o, __unused CFRunLoopActivity a) {
            if (!gDecos.count || gDecoSheetUp) return;
            gDecoMoved = NO;
            @try { for (CLDFrameDeco *d in gDecos.allObjects) CLDLayoutDeco(d); } @catch (__unused NSException *e) {}
            if (gDecoMoved) CLDDecoWake();
        });
        CFRunLoopAddObserver(CFRunLoopGetMain(), obs, kCFRunLoopCommonModes);
    }
    if (gDecoLink) { CLDDecoWake(); return; }
    gDecoBusyUntil = CACurrentMediaTime() + 0.5;
    static CLDDecoClock *clock;
    if (!clock) clock = [CLDDecoClock new];
    gDecoLink = [CADisplayLink displayLinkWithTarget:clock selector:@selector(tick:)];
    if (@available(iOS 15.0, *)) gDecoLink.preferredFrameRateRange = CAFrameRateRangeMake(30, 120, 120);
    [gDecoLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

// Lists between an avatar and its overlay: each knows the overlays to move when it scrolls.
static const void *kScrollDecosKey = &kScrollDecosKey;
static void CLDFollowScrolls(CLDFrameDeco *d, UIView *pic, UIView *host) {
    for (UIView *v = pic.superview; v && v != host; v = v.superview) {
        if (![v isKindOfClass:UIScrollView.class]) continue;
        NSHashTable *t = objc_getAssociatedObject(v, kScrollDecosKey);
        if (!t) { t = [NSHashTable weakObjectsHashTable]; objc_setAssociatedObject(v, kScrollDecosKey, t, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        if (![t containsObject:d]) [t addObject:d];
    }
}

static void CLDPlaceDecoKind(UIView *pic, NSInteger kind) {
    if (kind > 100 && kind != kRaysKind) kind = 0;   // badge frames are rings on the picture (CLDSetBadgeRing), never an overlay
    BOOL on = kind > 0;
    if (!NSThread.isMainThread) return;
    CLDFrameDeco *d = objc_getAssociatedObject(pic, kDecoKey);
    CGFloat w = pic.bounds.size.width, h = pic.bounds.size.height;
    // 0.74 (owner: «если закрыть комменты и открыть их заново — пропадают рамки»): the comment panel
    // keeps its cells while closed; they leave the window (the frame is dropped then) and come back
    // without a new layout, so nothing put the frame back. A picture that had one keeps this mark,
    // and coming back into a window (UIImageView didMoveToWindow below) places it again.
    if (!on) objc_setAssociatedObject(pic, kWantDecoKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    else if (pic.window) objc_setAssociatedObject(pic, kWantDecoKey, @(kind), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    // 19.12, 2.1.164 (owner: «при нажатии на аватар в профиле рамка не отображается»): up to 440 pt, the enlarged avatar too
    if (on && (!CLDFrameKindValid(kind) || w < 22 || w > 440 || fabs(w - h) > 3 || !pic.window)) on = NO;
    UIView *host = on ? CLDDecoHost(pic, kind) : nil;
    if (!host) { if (d) CLDDropDeco(d); return; }
    if (!d) {
        d = [CLDFrameDeco new];
        d.userInteractionEnabled = NO;
        d.layer.contentsGravity = kCAGravityResize;
        d.layer.name = @"cld.frame";
        d.picture = pic;
        objc_setAssociatedObject(pic, kDecoKey, d, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (!gDecos) gDecos = [NSHashTable weakObjectsHashTable];
        [gDecos addObject:d];
    }
    if (d.kind != kind) {
        UIImage *img = CLDFrameImage(kind);
        if (kind == kRaysKind) {   // in a sublayer: it carries the avatar-shaped hole and turns with the shape
            d.layer.contents = nil;
            CALayer *rays = [CALayer layer];
            rays.name = @"cld.rays";
            rays.contents = (__bridge id)img.CGImage;
            rays.contentsScale = img.scale ?: 1;
            rays.contentsGravity = kCAGravityResize;
            for (CALayer *old in [d.layer.sublayers copy]) if ([old.name isEqualToString:@"cld.rays"]) [old removeFromSuperlayer];
            [d.layer addSublayer:rays];
        } else {
            d.layer.contents = (__bridge id)img.CGImage;
            d.layer.contentsScale = img.scale ?: 1;
        }
        d.kind = kind;
    }
    if (d.layer.mask && ![d.layer.mask.name isEqualToString:@"cld.barcut"]) d.layer.mask = nil;   // never an avatar shape on it
    {
        UIView *note = CLDNoteBubbleNear(pic);
        CLDAvatarWeakBox *nb = objc_getAssociatedObject(d, kNoteKey);
        if (!nb) { nb = [CLDAvatarWeakBox new]; objc_setAssociatedObject(d, kNoteKey, nb, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        nb.obj = note;
    }
    if (d.superview != host) [host addSubview:d];
    d.layer.zPosition = 50;   // above everything the screen shows (0.69)
    CLDFollowScrolls(d, pic, host);
    CLDLayoutDeco(d);
    CLDDecoClockStart();
    // Stack views place the block after this layout pass: follow it once more right away.
    __weak CLDFrameDeco *wd = d;
    dispatch_async(dispatch_get_main_queue(), ^{ CLDFrameDeco *s = wd; if (s) CLDLayoutDeco(s); });
}

// Hooks run for shapes OR frames.
static BOOL CLDHooksOn(void) {
    if (CLDActive() || gFrame > 0 || gSocialFrames) return YES;
    // 2.1.6: the badges list (who wears a glow) may arrive after the settings were read at launch: asked again
    // every few seconds until it says so (this runs on every image set, so never more often).
    static CFTimeInterval last;
    CFTimeInterval now = CACurrentMediaTime();
    if (now - last > 3) { last = now; @try { gSocialFrames = [CLDRegistry.shared anyFrames]; } @catch (__unused NSException *e) {} }
    return gSocialFrames;
}

// Menu preview of a frame (decorative picture only); nil for «no frame».
UIImage *CLDAvatarFramePreview(NSInteger kind) { return CLDFrameImage(kind); }
NSInteger CLDAvatarFrameCount(void) { return CLD_FRAME_COUNT; }

static const void *kTargetKey = &kTargetKey;   // on a hooked view: the picture it shaped last (weak box)
// Any other view under the avatar's host still carrying our outline (see above) loses it.
static void CLDDropStaleBorders(UIView *root, UIView *target, int depth) {
    for (UIView *s in root.subviews) {
        if (s != target && objc_getAssociatedObject(s, kBorderKey)) CLDSetBorder(s, NO);
        if (depth > 0 && s != target) CLDDropStaleBorders(s, target, depth - 1);
    }
}

// 0.84 (owner: «рамки аватаров не ко всему интерфейсу, а серверно, как бейджи / цвет ника: надел рамку —
// её видят все, у тебя и у всех; список рамок обновляется раз в полторы минуты»): each avatar wears the
// frame ITS user chose — yours from your settings at once, everyone else's from the badges server
// (me.json «frame», refreshed every 90 s). A badge frame shows only while its wearer holds the badge.
static __thread __unsafe_unretained id gShapeUID;   // the user of the avatar being shaped (CLDShapeAvatar)

static NSString *CLDUIDString(id u) {
    if ([u isKindOfClass:NSString.class]) return [(NSString *)u length] ? u : nil;
    if ([u respondsToSelector:@selector(stringValue)]) return [u stringValue];
    return nil;
}
// 2.1.124 (owner 10.12: «правила и принцип отображения рамок — как в эталоне, 1 в 1»): a picture is named by what lies
// between the last «/» and the first «~» or «.» (the size and the format come after), at least 8 letters, the query left
// out; TikTok's «no photo» picture names nobody. Before, only «~» was cut, so the same photo seen once as «….jpeg» and once
// as «…~tplv-…» counted as two pictures and its frame was not found.
static NSString *CLDPictureKey(NSString *address) {
    if (![address isKindOfClass:NSString.class]) return nil;
    NSRange q = [address rangeOfString:@"?"];
    NSString *f = (q.location == NSNotFound ? address : [address substringToIndex:q.location]).lastPathComponent;
    NSRange cut = [f rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"~."]];
    if (cut.location != NSNotFound) f = [f substringToIndex:cut.location];
    return f.length >= 8 && ![f isEqualToString:@"1594805258216454"] ? f : nil;
}
static NSString *CLDAvatarFile(UIImageView *iv) {
    if (![iv isKindOfClass:UIImageView.class]) return nil;
    NSURL *url = CLDImageURLOf(iv);   // 2.1.38
    return url ? CLDPictureKey(url.absoluteString) : nil;
}
static NSInteger CLDFrameKindForUID(NSString *uid) {
    // 2.1.4: only a frame given through the bot / admin panel (badges.json «frame»).
    if (!uid.length) return 0;
    NSString *fid = [CLDRegistry.shared frameIDForUID:uid];
    return [fid isEqualToString:@"rays"] ? kRaysKind : [fid isEqualToString:@"catears"] ? 201 : [fid isEqualToString:@"catears2"] ? 202 : [fid isEqualToString:@"tilkayo"] ? 203 : [fid isEqualToString:@"lace"] ? 204 : [fid isEqualToString:@"patpat"] ? 205 : 0;
}
__attribute__((unused)) static NSInteger CLDFrameKindForUIDOld(NSString *uid) {
    NSString *me = CLDRegistry.shared.currentUID;
    if (uid.length && me.length && [uid isEqualToString:me]) {
        // 0.100: the badge is checked when the avatar is drawn (cached 3 s). At launch the badge list may
        // not be loaded yet — checking it once then switched the frame off until the setting changed.
        if (gFrame <= 100) return gFrame;
        static CFTimeInterval at; static BOOL held; static NSInteger heldKind;
        CFTimeInterval now = CACurrentMediaTime();
        if (heldKind != gFrame || now - at > 3) {
            NSArray *mine = [CLDRegistry.shared badgesForUID:me];
            held = !mine.count || [mine containsObject:CLDBadgeFrameBID(gFrame)];   // nothing loaded yet → keep it
            heldKind = gFrame; at = now;
        }
        return held ? gFrame : 0;
    }
    if (!uid.length) return 0;
    id f = CLDSocialMe(uid)[@"frame"];
    NSInteger k = [f respondsToSelector:@selector(integerValue)] ? [f integerValue] : 0;
    if (!CLDFrameKindValid(k)) return 0;
    if (k > 100 && ![[CLDRegistry.shared badgesForUID:uid] containsObject:CLDBadgeFrameBID(k)]) return 0;   // no longer holds it
    return k;
}

// 0.99 (owner: «рамки за бейджи работают багганно — пусть во всём интерфейсе привязываются к твоей аватарке»).
// Most avatar views are shaped without knowing whose they are and are recognised by their picture file — and the
// logged-in account's own file was only learned once its avatar had been met somewhere WITH a uid, so the frame on
// your avatar came and went. Now the files come straight from the logged-in account (every size TikTok has for it:
// thumb / medium / larger, each URL of each list), refreshed every 10 s and kept across launches.
static NSString *CLDFileOfURL(NSString *u) { return CLDPictureKey(u); }   // 2.1.124
static NSSet<NSString *> *CLDMyAvatarFiles(void) {
    static NSSet *files;
    static CFTimeInterval at;
    CFTimeInterval now = CACurrentMediaTime();
    if (files && now - at < 10) return files;
    at = now;
    NSMutableSet *set = [NSMutableSet set];
    @try {
        id me = [CLDRegistry.shared currentUserModel];
        for (NSString *k in @[@"avatarThumb", @"avatarMedium", @"avatarLarger", @"avatar168x168", @"avatar300x300"]) {
            id m = [me respondsToSelector:NSSelectorFromString(k)] ? [me valueForKey:k] : nil;
            for (NSString *lk in @[@"originURLList", @"URLList", @"urlList"]) {
                id list = [m respondsToSelector:NSSelectorFromString(lk)] ? [m valueForKey:lk] : nil;
                if (![list isKindOfClass:NSArray.class]) continue;
                for (id u in list) { NSString *f = [u isKindOfClass:NSString.class] ? CLDFileOfURL(u) : nil; if (f) [set addObject:f]; }
            }
        }
    } @catch (__unused NSException *e) {}
    if (set.count) {
        NSArray *sorted = [set.allObjects sortedArrayUsingSelector:@selector(compare:)];
        if (![[CLDSettings.shared objectForKey:@"avatar.myFiles"] isEqual:sorted]) [CLDSettings.shared setObject:sorted forKey:@"avatar.myFiles"];
        files = set;
    } else if (!files) {
        id saved = [CLDSettings.shared objectForKey:@"avatar.myFiles"];   // before TikTok has the account ready
        files = [saved isKindOfClass:NSArray.class] ? [NSSet setWithArray:saved] : [NSSet set];
    }
    return files;
}

// 0.105 (owner: «рамки аватаров всё так же очень баганные и часто не отображаются»). Most avatar views are recognised
// only by their picture FILE, and file → user was learned only in memory, only from an avatar met somewhere WITH its
// uid — after each launch, and for everyone not yet met that way, the frame was simply missing. Now:
//  • the map is kept on disk (Caches, up to 4000 files) — frames are there from the first screen after a launch;
//  • every user model SkyTok sees (CLDRegistry learnUser:, i.e. feed authors, comments, profiles, lists) teaches the
//    files of all its avatar sizes at once;
//  • when a newly learned user wears a frame, the visible avatars look again (no need to scroll away and back).
// 2.1.124 (owner: «как в эталоне, 1 в 1»): which account a picture is, learned from the accounts' own models — only for
// those who wear a frame and for yourself (you may put one on in a moment), kept in memory (up to 2000 pictures, then
// begun again), the last account seen with a picture taking it. The list on disk of 0.105 (every account, kept across
// launches) is gone: pairs from earlier launches and from accounts without a frame put frames on the wrong people.
static NSMutableDictionary<NSString *, NSString *> *gFileUIDStore;
static void CLDFileUIDLoad(void) {
    if (gFileUIDStore) return;
    gFileUIDStore = [NSMutableDictionary dictionary];
    NSString *dir = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{   // the old list on disk
        for (NSString *n in @[@"skytok-avatar-uids-3.plist", @"skytok-avatar-uids-2.plist", @"skytok-avatar-uids.plist"])
            [NSFileManager.defaultManager removeItemAtPath:[dir stringByAppendingPathComponent:n] error:nil];
    });
}
// 2.1.48 (owner: «у рандом людей, у которых мода даже нет, есть рамка ангельское свечение»; «иногда даже у групп рамка
// есть»): every account without its own photo shows the same default picture file, and a group shows a member's picture.
// One file seen on two different accounts was handed to whoever was learned last, so the last frame wearer with the
// default picture lent the frame to everyone with it. Such a file is now marked shared ("*") and names nobody.
static NSString * const kSharedFile = @"*";
// 2.1.95 (owner: «проблема с рамками не исправлена»; #баг «рамки отображаются у людей, у которых даже мода нет»): when the
// wearer (or you) had no photo of their own, TikTok's «no photo» picture still counted as theirs — through the list of YOUR
// avatar files, which skipped this check — and everyone without a photo wore the frame. Such a picture names nobody, anywhere.
static BOOL CLDNobodysFile(NSString *file) {
    return !file.length || [file hasPrefix:@"1594805258216454"] || [file.lowercaseString containsString:@"default"];
}
static NSString *CLDFileUIDGet(NSString *file) {
    if (!file || !NSThread.isMainThread) return nil;
    if (CLDNobodysFile(file)) return nil;   // 2.1.65: TikTok's picture for «no photo» — shared by everybody
    CLDFileUIDLoad();
    NSString *uid = gFileUIDStore[file];
    return [uid isEqualToString:kSharedFile] ? nil : uid;
}
// YES when this file was new.
static BOOL CLDFileUIDSet(NSString *file, NSString *uid) {
    if (!file || !uid.length || !NSThread.isMainThread || CLDNobodysFile(file)) return NO;
    CLDFileUIDLoad();
    if ([gFileUIDStore[file] isEqualToString:uid]) return NO;
    if (gFileUIDStore.count >= 2000) [gFileUIDStore removeAllObjects];
    gFileUIDStore[file] = uid;
    return YES;
}
static void CLDRelayout(UIView *v);
static void CLDRelayoutAllSoon(void) {
    static BOOL queued;
    if (queued) return;
    queued = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        queued = NO;
        for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
            if (![sc isKindOfClass:UIWindowScene.class]) continue;
            for (UIWindow *w in ((UIWindowScene *)sc).windows) CLDRelayout(w);
        }
    });
}
// 16.12 (owner: «рамки всё так же часто пропадают»): users met before the frame list arrived (at launch, or before the wearer
// got a frame) were never learned, and their pictures stayed frameless until TikTok happened to hand the model over again.
// They are kept (weakly) and learned when the frame list changes (CLDSocialChanged below).
static NSMapTable<NSString *, id> *gUnlearned;
// CLDRegistry -learnUser: hands over every user model it sees.
void CLDAvatarLearnUser(id user, NSString *uid) {
    if (!user || !uid.length || !NSThread.isMainThread) return;
    if (CLDFrameKindForUID(uid) == 0 && ![uid isEqualToString:CLDRegistry.shared.currentUID ?: @""]) {   // 2.1.124
        if (!gUnlearned) gUnlearned = [NSMapTable strongToWeakObjectsMapTable];
        if (gUnlearned.count >= 800) [gUnlearned removeAllObjects];
        [gUnlearned setObject:user forKey:uid];
        return;
    }
    [gUnlearned removeObjectForKey:uid];
    BOOL learned = NO;
    @try {
        for (NSString *k in @[@"avatarThumb", @"avatarMedium", @"avatarLarger", @"avatar168x168", @"avatar300x300"]) {
            id m = [user respondsToSelector:NSSelectorFromString(k)] ? [user valueForKey:k] : nil;
            for (NSString *lk in @[@"originURLList", @"URLList", @"urlList"]) {
                id list = [m respondsToSelector:NSSelectorFromString(lk)] ? [m valueForKey:lk] : nil;
                if (![list isKindOfClass:NSArray.class]) continue;
                for (id u in list) { NSString *f = [u isKindOfClass:NSString.class] ? CLDFileOfURL(u) : nil; if (f && CLDFileUIDSet(f, uid)) learned = YES; }
            }
        }
        // 24.12 (Saved 337125: «в списке чатов не отображены рамки»): a chat's person is another model of TikTok's
        // (TTKIMContactUser), with plain lists of addresses; none of the names above exist there, so nobody met only in
        // messages was ever known by their picture.
        for (NSString *k in @[@"avatarURLList", @"avatarURLListMedium", @"avatarURL"]) {
            id v = [user respondsToSelector:NSSelectorFromString(k)] ? [user valueForKey:k] : nil;
            for (id u in [v isKindOfClass:NSArray.class] ? v : v ? @[v] : @[]) {
                NSString *s = [u isKindOfClass:NSURL.class] ? [(NSURL *)u absoluteString] : [u isKindOfClass:NSString.class] ? u : nil;
                NSString *f = s ? CLDFileOfURL(s) : nil;
                if (f && CLDFileUIDSet(f, uid)) learned = YES;
            }
        }
    } @catch (__unused NSException *e) {}
    if (learned && (gFrame > 0 || gSocialFrames) && CLDFrameKindForUID(uid) > 0) CLDRelayoutAllSoon();
}

// 2.1.65: the image loader (BDWebImage) is handed an avatar's address: whose picture it is is decided now, for this view.
// A picture that names nobody takes a frame off at once (before the new picture has even arrived); one that names a
// frame's wearer asks for the frame on the next layout. Main thread only (the loader is called from the UI).
static const void *kLoadUIDKey = &kLoadUIDKey;   // on an image view: the uid its last load named, @"" = nobody
static void CLDAngelSet(UIView *pic, BOOL on);
static void CLDEarsOff(UIView *pic);
static void CLDFrameAtLoad(UIImageView *iv, NSURL *url, NSArray *alts) {
    if (!NSThread.isMainThread || ![iv isKindOfClass:UIImageView.class]) return;
    NSMutableArray *all = [NSMutableArray array];
    if ([url isKindOfClass:NSURL.class]) [all addObject:url];
    if ([alts isKindOfClass:NSArray.class]) [all addObjectsFromArray:alts];
    BOOL known = NO;
    NSString *uid = nil;
    for (id u in all) {
        NSString *s = [u isKindOfClass:NSURL.class] ? [(NSURL *)u absoluteString] : [u isKindOfClass:NSString.class] ? u : nil;
        NSString *f = s ? CLDFileOfURL(s) : nil;
        if (!f) continue;
        known = YES;
        uid = CLDFileUIDGet(f);
        if (!uid && !CLDNobodysFile(f) && [CLDMyAvatarFiles() containsObject:f]) uid = CLDRegistry.shared.currentUID;
        if (uid) break;
    }
    if (!known) return;
    NSString *was = objc_getAssociatedObject(iv, kLoadUIDKey);
    objc_setAssociatedObject(iv, kLoadUIDKey, uid ?: @"", OBJC_ASSOCIATION_COPY_NONATOMIC);
    if (!uid || CLDFrameKindForUID(uid) == 0) {
        CLDAngelSet(iv, NO);
        CLDEarsOff(iv);
    } else if (![was isEqualToString:uid]) [iv.superview setNeedsLayout];
}

#pragma mark - «Ангельское свечение» (2.1.6)

// 2.1.6 (owner: «РАМКА ЛУЧЕЙ НЕ ОТОБРАЖАЕТСЯ», «переименуй рамку лучи в ангельское свечение», «рамка крутилась вместе
// с формой», «кольцо историй просто поверх рамки с небольшой прозрачностью», «везде отображается корректно»; photo 8).
// The rays were an overlay above the whole screen that had to chase its avatar and pass occlusion tests, and the
// avatar code only ever placed frames numbered up to 100 (this one is 200), so it was never shown at all. The glow is
// now a layer of the avatar's own block, BEHIND the picture and its story ring: it scrolls, fades and is covered
// exactly with them, and a story ring stays on top of it. A bright rim hugs the avatar's own shape; the rim, the rays
// and the sparks turn with the shape when it spins (one clock for all, CLDShapes).
static const void *kAngelKey = &kAngelKey;      // on the picture: its glow (CALayer)
static const CGFloat kAngelSpan = 1.55;         // the glow's side, in avatar diameters (2.1.129: the reference's 1.55; 2.1.48: 1.5, before 1.9)
static CADisplayLink *gAngelLink;

// 2.1.129 (owner 10.12: «рамку «Ангельское свечение» полностью возьми у эталона»; «рамка сначала не появляется, на полсекунды
// что-то не так»): the reference's picture. A warm halo hugging the avatar's edge with a bright thin line on it, 64 rays
// fanning out — three families, long and short in turn, narrowing outwards — and 26 sparks, white where the light is
// strongest and gold where it thins; still, the avatar 1/1.55 of the side. For a round avatar it is that very picture
// (CLDAngelArt.h, tools/angel-glow.py); for a shaped one the same recipe is worked out here, along our shape, once, off the
// main thread, and kept on disk. The old glow was drawn on the main thread the first time it was needed (36 rays with
// shadows): that pass is what held the screen and showed the frame late. The round picture is decoded at launch, off it.
static UIImage *CLDAngelDecoded(UIImage *img) {
    if (!img.CGImage) return img;
    size_t W = CGImageGetWidth(img.CGImage), H = CGImageGetHeight(img.CGImage);
    CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
    CGContextRef cx = CGBitmapContextCreate(NULL, W, H, 8, W * 4, sp, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(sp);
    if (!cx) return img;
    CGContextDrawImage(cx, CGRectMake(0, 0, W, H), img.CGImage);
    CGImageRef out = CGBitmapContextCreateImage(cx);
    CGContextRelease(cx);
    UIImage *done = out ? [UIImage imageWithCGImage:out scale:1 orientation:UIImageOrientationUp] : img;
    if (out) CGImageRelease(out);
    return done;
}
static UIImage *CLDAngelRound(void) {
    static UIImage *img;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        UIImage *png = [UIImage imageWithData:[NSData dataWithBytesNoCopy:(void *)kCLDAngelPNG length:kCLDAngelPNGLen freeWhenDone:NO] scale:1];
        img = CLDAngelDecoded(png);
    });
    return img;
}
// 23.12 (owner: «сделай отображение рамок более чётким и безошибочным»). A frame's file is several times bigger than the
// avatar in a list, and the layer shrank it on the go: thin lines broke up and shimmered while scrolling. Each picture is
// drawn once for the very pixels it takes (kept with the picture), its sides on whole pixels round the avatar. `cols`: a
// strip of so many pictures side by side (the patting hand).
static CGFloat CLDFrameSide(CGFloat D, CGFloat span) {   // whole pixels on each side of the avatar
    CGFloat k = UIScreen.mainScreen.scale ?: 3;
    return D + 2 * round(D * (span - 1) / 2 * k) / k;
}
static UIImage *CLDFrameShrunk(UIImage *img, int w, int h, int cols) {
    size_t W = CGImageGetWidth(img.CGImage) / (size_t)cols, H = CGImageGetHeight(img.CGImage);
    if (!W || !H) return nil;
    CGFloat f = MIN(w / (CGFloat)W, h / (CGFloat)H), dw = W * f, dh = H * f;
    CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
    CGContextRef cx = CGBitmapContextCreate(NULL, (size_t)(w * cols), (size_t)h, 8, 0, sp, kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    CGColorSpaceRelease(sp);
    if (!cx) return nil;
    CGContextSetInterpolationQuality(cx, kCGInterpolationHigh);
    for (int i = 0; i < cols; i++) {
        CGImageRef one = cols == 1 ? CGImageRetain(img.CGImage) : CGImageCreateWithImageInRect(img.CGImage, CGRectMake(W * (size_t)i, 0, W, H));
        if (one) CGContextDrawImage(cx, CGRectMake(i * w + (w - dw) / 2, (h - dh) / 2, dw, dh), one);
        CGImageRelease(one);
    }
    CGImageRef out = CGBitmapContextCreateImage(cx);
    CGContextRelease(cx);
    UIImage *done = out ? [UIImage imageWithCGImage:out scale:UIScreen.mainScreen.scale ?: 3 orientation:UIImageOrientationUp] : nil;
    if (out) CGImageRelease(out);
    return done;
}
static void CLDFramePut(CALayer *l, UIImage *img, CGSize box, int cols) {
    static const void *kFitsKey = &kFitsKey;   // on a picture: its sizes made so far
    CGFloat k = UIScreen.mainScreen.scale ?: 3;
    int w = (int)lround(box.width * k), h = (int)lround(box.height * k);
    NSString *want = [NSString stringWithFormat:@"%p|%d|%d", img, w, h];
    if ([[l valueForKey:@"cldFit"] isEqual:want]) return;
    [l setValue:want forKey:@"cldFit"];
    void (^show)(UIImage *) = ^(UIImage *i) {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        l.contents = (__bridge id)i.CGImage;
        l.contentsScale = i ? i.scale : 1;
        [CATransaction commit];
    };
    if (!img.CGImage || w < 1 || h < 1) { show(nil); return; }
    NSMutableDictionary<NSString *, UIImage *> *made = objc_getAssociatedObject(img, kFitsKey);
    if (made[want]) { show(made[want]); return; }
    l.minificationFilter = kCAFilterTrilinear;
    show(img);
    if (CGImageGetWidth(img.CGImage) <= (size_t)(w * cols) + 1) return;   // nothing to shrink
    __weak CALayer *wl = l;
    // once the size has settled: an avatar growing under the finger asks for a new one every frame
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.12 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (![[wl valueForKey:@"cldFit"] isEqual:want]) return;
        void (^put)(UIImage *) = ^(UIImage *i) {
            CALayer *me = wl;
            if (!i || ![[me valueForKey:@"cldFit"] isEqual:want]) return;
            [CATransaction begin];
            [CATransaction setDisableActions:YES];
            me.contents = (__bridge id)i.CGImage;
            me.contentsScale = i.scale;
            [CATransaction commit];
        };
        UIImage *hit = ((NSDictionary *)objc_getAssociatedObject(img, kFitsKey))[want];
        if (hit) { put(hit); return; }
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            UIImage *fit = CLDFrameShrunk(img, w, h, cols);
            dispatch_async(dispatch_get_main_queue(), ^{
                if (!fit) return;
                NSMutableDictionary *all = objc_getAssociatedObject(img, kFitsKey);
                if (!all) { all = [NSMutableDictionary dictionary]; objc_setAssociatedObject(img, kFitsKey, all, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
                if (all.count >= 12) [all removeAllObjects];
                all[want] = fit;
                put(fit);
            });
        });
    });
}
static float CLDAngelSm(float a, float b, float x) { float t = (x - a) / (b - a); t = t < 0 ? 0 : t > 1 ? 1 : t; return t * t * (3 - 2 * t); }
// the recipe, along a shape: how far it reaches in each of 720 directions (from its path), the edge's distance taken along
// the ray from the centre
// 19.12, 2.1.168 (owner: «осталась чёрная копия формы аватара… это только у тех, у кого рамка есть», photo 331981): a turning
// shape masks the avatar with its smaller turning outline (CLDShapes spinPathForShape: it fits the circle at every angle),
// and the glow's hole was cut by the full outline — the page showed between the two as a dark copy of the shape. The hole
// is cut by the very outline of the mask now: the key is the shape, plus 1000 while it turns.
static NSInteger CLDAngelKey(void) { return gShape == 0 ? 0 : gShape + (gSpin && gEnabled ? 1000 : 0); }
static UIImage *CLDAngelMakeAt(NSInteger key, const int N) {
    const int bins = 720;
    const float k = N / 1024.0f;   // the recipe's sizes in pixels are for a 1024 picture
    float *reach = calloc(bins, sizeof(float));
    NSInteger shape = key % 1000;
    UIBezierPath *path = key >= 1000 ? [CLDShapes spinPathForShape:shape inRect:CGRectMake(-1, -1, 2, 2)]
                                     : [CLDShapes avatarPathForShape:shape inRect:CGRectMake(-1, -1, 2, 2)];
    __block CGPoint start = CGPointZero, last = CGPointZero;
    void (^put)(CGPoint) = ^(CGPoint q) {
        float r = hypotf((float)q.x, (float)q.y), a = atan2f((float)q.y, (float)q.x);
        int i = (int)floorf((a + (float)M_PI) / (2 * (float)M_PI) * bins);
        i = ((i % bins) + bins) % bins;
        if (r > reach[i]) reach[i] = r;
    };
    void (^line)(CGPoint, CGPoint) = ^(CGPoint p0, CGPoint p1) {
        for (int j = 1; j <= 24; j++) { CGFloat t = j / 24.0; put(CGPointMake(p0.x + (p1.x - p0.x) * t, p0.y + (p1.y - p0.y) * t)); }
    };
    CGPathApplyWithBlock(path.CGPath, ^(const CGPathElement *e) {
        CGPoint *q = e->points;
        switch (e->type) {
            case kCGPathElementMoveToPoint: start = last = q[0]; put(q[0]); break;
            case kCGPathElementAddLineToPoint: line(last, q[0]); last = q[0]; break;
            case kCGPathElementAddQuadCurveToPoint:
                for (int j = 1; j <= 24; j++) { CGFloat t = j / 24.0, u = 1 - t;
                    put(CGPointMake(u * u * last.x + 2 * u * t * q[0].x + t * t * q[1].x, u * u * last.y + 2 * u * t * q[0].y + t * t * q[1].y)); }
                last = q[1]; break;
            case kCGPathElementAddCurveToPoint:
                for (int j = 1; j <= 24; j++) { CGFloat t = j / 24.0, u = 1 - t;
                    put(CGPointMake(u * u * u * last.x + 3 * u * u * t * q[0].x + 3 * u * t * t * q[1].x + t * t * t * q[2].x,
                                    u * u * u * last.y + 3 * u * u * t * q[0].y + 3 * u * t * t * q[1].y + t * t * t * q[2].y)); }
                last = q[2]; break;
            case kCGPathElementCloseSubpath: line(last, start); last = start; break;
        }
    });
    int have = 0;
    for (int i = 0; i < bins; i++) if (reach[i] > 0) have++;
    if (have < bins / 8) { free(reach); return nil; }
    for (int i = 0; i < bins; i++) {   // a direction no point fell in: its neighbours'
        if (reach[i] > 0) continue;
        int l = 1, r = 1;
        while (reach[((i - l) % bins + bins) % bins] <= 0 && l < bins) l++;
        while (reach[(i + r) % bins] <= 0 && r < bins) r++;
        float a = reach[((i - l) % bins + bins) % bins], b = reach[(i + r) % bins];
        reach[i] = a + (b - a) * l / (float)(l + r);
    }
    const float c = N / 2.0f, radius = N / 1.55f / 2, room = c - radius;
    size_t n = (size_t)N * N;
    float *d = malloc(n * sizeof(float)), *th = malloc(n * sizeof(float)), *rays = calloc(n, sizeof(float)), *tmp = calloc(n, sizeof(float)),
          *spark = calloc(n, sizeof(float));
    for (int y = 0; y < N; y++) for (int x = 0; x < N; x++) {
        float X = x + 0.5f - c, Y = y + 0.5f - c, a = atan2f(Y, X);
        int i = (int)floorf((a + (float)M_PI) / (2 * (float)M_PI) * bins);
        i = ((i % bins) + bins) % bins;
        th[y * N + x] = a;
        d[y * N + x] = hypotf(X, Y) - radius * reach[i];
    }
    free(reach);
    __block uint32_t seed = 7;
    float (^U)(float, float) = ^float(float lo, float hi) { seed = seed * 1664525u + 1013904223u; return lo + (hi - lo) * ((seed >> 8) / 16777216.0f); };
    const struct { int count; float width, reach, strength, turn; } fam[3] = {
        { 16, 0.050f, 0.98f, 1.00f, 0 }, { 16, 0.030f, 0.62f, 0.75f, (float)M_PI / 16 }, { 32, 0.012f, 0.42f, 0.45f, (float)M_PI / 32 } };
    for (int f = 0; f < 3; f++) for (int r = 0; r < fam[f].count; r++) {
        float angle = fam[f].turn + r * 2 * (float)M_PI / fam[f].count + U(-0.03f, 0.03f);
        float L = fam[f].reach * U(0.82f, 1.0f) * room;
        for (size_t j = 0; j < n; j++) {
            float dj = d[j];
            if (dj <= 0 || dj >= L) continue;
            float w = fam[f].width * (1 - 0.45f * fminf(dj / L, 1));
            float gap = remainderf(th[j] - angle, 2 * (float)M_PI);
            if (fabsf(gap) > 3.5f * w) continue;
            float v = expf(-(gap / w) * (gap / w)) * fam[f].strength * CLDAngelSm(0, 0.08f * room, dj) * (1 - CLDAngelSm(0.25f * L, L, dj));
            if (v > rays[j]) rays[j] = v;
        }
    }
    // a slight blur (σ 1.6 of 1024), across and down
    const float kw[3] = { 0.21f, 0.58f, 0.21f };
    for (int y = 0; y < N; y++) for (int x = 1; x < N - 1; x++) tmp[y * N + x] = kw[0] * rays[y * N + x - 1] + kw[1] * rays[y * N + x] + kw[2] * rays[y * N + x + 1];
    for (int y = 1; y < N - 1; y++) for (int x = 0; x < N; x++) rays[y * N + x] = kw[0] * tmp[(y - 1) * N + x] + kw[1] * tmp[y * N + x] + kw[2] * tmp[(y + 1) * N + x];
    for (int s = 0; s < 26; s++) {
        float a = U(0, 2 * (float)M_PI), dist = radius + U(0.15f, 0.8f) * room, size = U(2.5f, 5.5f) * k, amp = U(0.5f, 1.0f);
        float sx = c + cosf(a) * dist, sy = c + sinf(a) * dist;
        int x0 = MAX(0, (int)(sx - 4 * size)), x1 = MIN(N - 1, (int)(sx + 4 * size)), y0 = MAX(0, (int)(sy - 4 * size)), y1 = MIN(N - 1, (int)(sy + 4 * size));
        for (int y = y0; y <= y1; y++) for (int x = x0; x <= x1; x++) {
            float dx = x + 0.5f - sx, dy = y + 0.5f - sy, v = expf(-(dx * dx + dy * dy) / (2 * size * size)) * amp;
            if (v > spark[y * N + x]) spark[y * N + x] = v;
        }
    }
    uint8_t *px = calloc(n * 4, 1);
    for (int y = 0; y < N; y++) for (int x = 0; x < N; x++) {
        size_t j = (size_t)y * N + x;
        float dj = d[j], R = hypotf(x + 0.5f - c, y + 0.5f - c);
        float halo = expf(-fmaxf(dj, 0) / (0.16f * room)) * CLDAngelSm(-6 * k, 4 * k, dj);
        float rim = expf(-(dj / (7 * k)) * (dj / (7 * k))) * 0.9f;
        float light = fmaxf(halo * 1.05f + rays[j] * 0.8f + rim + spark[j], 0);
        float alpha = fminf(fmaxf(1 - expf(-light * 1.6f), 0), 1) * CLDAngelSm(-3 * k, 1.5f * k, dj) * (1 - CLDAngelSm(0.92f * c, c, R));
        float t = fminf(light / 1.4f, 1);
        float cr = 250 * (1 - t) + 255 * t, cg = 178 * (1 - t) + 251 * t, cb = 54 * (1 - t) + 236 * t;
        px[j * 4 + 0] = (uint8_t)lroundf(cr * alpha);
        px[j * 4 + 1] = (uint8_t)lroundf(cg * alpha);
        px[j * 4 + 2] = (uint8_t)lroundf(cb * alpha);
        px[j * 4 + 3] = (uint8_t)lroundf(255 * alpha);
    }
    free(d); free(th); free(rays); free(tmp); free(spark);
    CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
    CGContextRef cx = CGBitmapContextCreate(px, N, N, 8, N * 4, sp, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(sp);
    CGImageRef out = cx ? CGBitmapContextCreateImage(cx) : NULL;
    if (cx) CGContextRelease(cx);
    free(px);
    if (!out) return nil;
    UIImage *img = [UIImage imageWithCGImage:out scale:1 orientation:UIImageOrientationUp];
    CGImageRelease(out);
    return img;
}
static UIImage *CLDAngelMake(NSInteger key) { return CLDAngelMakeAt(key, 448); }
static UIImage *gAngelShaped;
static NSInteger gAngelShapedFor = -1, gAngelMakingFor = -1;
static NSHashTable<UIView *> *gAngelPics;
static void CLDAngelFollow(UIView *pic);
static NSURL *CLDAngelFile(NSInteger shape) {
    NSURL *dir = [NSFileManager.defaultManager URLsForDirectory:NSCachesDirectory inDomains:NSUserDomainMask].firstObject;
    return [dir URLByAppendingPathComponent:[NSString stringWithFormat:@"skytok-angel-v2-%ld.png", (long)shape]];
}
// the shaped picture, made (or read from disk) off the main thread; the glows already shown take it when it comes
static void CLDAngelMakeShaped(NSInteger shape) {
    if (shape == 0 || gAngelShapedFor == shape || gAngelMakingFor == shape) return;
    gAngelMakingFor = shape;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        CFTimeInterval t0 = CACurrentMediaTime();
        NSURL *f = CLDAngelFile(shape);
        UIImage *img = nil;
        NSData *saved = [NSData dataWithContentsOfURL:f];
        if (saved) img = CLDAngelDecoded([UIImage imageWithData:saved scale:1]);
        BOOL made = NO;
        if (!img) { @autoreleasepool { img = CLDAngelMake(shape); } made = img != nil; }
        if (made) [UIImagePNGRepresentation(img) writeToURL:f atomically:YES];
        CFTimeInterval took = CACurrentMediaTime() - t0;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (gAngelMakingFor == shape) gAngelMakingFor = -1;
            if (!img) { CLDLog(@"frame: glow for shape %ld could not be made", (long)shape); return; }
            gAngelShaped = img;
            gAngelShapedFor = shape;
            CLDLog(@"frame: glow for shape %ld %@ in %.0f ms", (long)shape, made ? @"made" : @"read", took * 1000);
            for (UIView *p in gAngelPics.allObjects) {
                CALayer *g = objc_getAssociatedObject(p, kAngelKey);
                [g setValue:@(-1) forKey:@"cldSig"];
                CLDAngelFollow(p);
            }
        });
    });
}
// 19.12, 2.1.168 (owner: «просто найди причину черноты», photo 331981): as in the reference (Frames.Frame.picture: the
// picture for the shape chosen in the settings; Hung.draw: nothing is drawn until that picture is there) — never the round
// glow under a shaped avatar: its round hole left the page showing between the shape's bumps, the black copy.
static UIImage *CLDAngelImageFor(BOOL shaped) {
    if (shaped && gShape != 0) {
        if (gAngelShaped && gAngelShapedFor == CLDAngelKey()) return gAngelShaped;
        CLDAngelMakeShaped(CLDAngelKey());
        return nil;
    }
    return CLDAngelRound();
}
// 23.12: the enlarged avatar's glow. The usual picture is 448 px and was stretched over the whole screen there; a 1024 px
// one is made off the main thread the first time it is asked for, the glows shown take it when it comes.
static UIImage *CLDAngelBig(NSInteger key) {
    static NSCache<NSNumber *, UIImage *> *cache;
    static NSMutableSet<NSNumber *> *making;
    if (!cache) { cache = [NSCache new]; cache.countLimit = 1; making = [NSMutableSet set]; }
    UIImage *hit = [cache objectForKey:@(key)];
    if (hit || [making containsObject:@(key)]) return hit;
    [making addObject:@(key)];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        UIImage *img;
        @autoreleasepool { img = CLDAngelMakeAt(key, 1024); }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!img) return;   // stays in `making`: not tried again
            [making removeObject:@(key)];
            [cache setObject:img forKey:@(key)];
            for (UIView *p in gAngelPics.allObjects) {
                if (p.bounds.size.width < 120) continue;
                [(CALayer *)objc_getAssociatedObject(p, kAngelKey) setValue:@(-1) forKey:@"cldSig"];
                CLDAngelFollow(p);
            }
        });
    });
    return nil;
}
// The shape the glow follows: the one chosen in the settings (the reference's AvatarShape.chosen()), whatever view of the
// avatar our mask happens to sit on. Going by the mask on this very view (or a same-size wrapper) left the glow round
// wherever TikTok keeps the picture one level deeper — the cause of the black copy.
static BOOL CLDAngelShaped(void) { return gEnabled && gShape != 0; }
// at launch and on a settings change: the round picture decoded and the shaped one made before any avatar asks
static void CLDAngelWarm(void) {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{ (void)CLDAngelRound(); });
    if (gEnabled && gShape != 0) dispatch_async(dispatch_get_main_queue(), ^{ CLDAngelMakeShaped(CLDAngelKey()); });
}

// Where the glow lives: the first ancestor clearly bigger than the picture (outside every same-size wrapper and its
// shape mask), preferring one that does not clip; `block` is the child of it that holds the picture.
// 2.1.45 (owner's photo of the inbox's story row: «рамки обрезаются, сделай, чтобы они просто налезали друг на друга»):
// a list's cell (and its content) clipped the rays at its own edges, where the next cell begins. Such a cell is no longer a
// limit for the glow: it stops clipping, and the glows of neighbours simply lie over each other.
static BOOL CLDIsListCell(UIView *v) {
    if ([v isKindOfClass:UICollectionViewCell.class] || [v isKindOfClass:UITableViewCell.class]) return YES;
    UIView *up = v.superview;
    return ([up isKindOfClass:UICollectionViewCell.class] && ((UICollectionViewCell *)up).contentView == v)
        || ([up isKindOfClass:UITableViewCell.class] && ((UITableViewCell *)up).contentView == v);
}
static UIView *CLDAngelHost(UIView *pic, UIView **blockOut) {
    CGFloat D = pic.bounds.size.width;
    UIView *block = pic, *host = pic.superview, *firstBig = nil, *firstBlock = nil;
    for (int i = 0; host && i < 7; i++, block = host, host = host.superview) {
        if ([host isKindOfClass:UIWindow.class]) break;
        BOOL big = host.bounds.size.width >= D * 1.08 && host.bounds.size.height >= D * 1.08;
        if (!big) continue;
        if (CLDClips(host) && !host.layer.mask && CLDIsListCell(host) && host.bounds.size.width < D * 3) {
            CLDSetUnclip(host, YES);   // a cell of a row of avatars: the rays may leave it
            continue;
        }
        if (!firstBig) { firstBig = host; firstBlock = block; }
        if (!CLDClips(host) || [host isKindOfClass:UIScrollView.class]) { *blockOut = block; return host; }
        if (host.bounds.size.width > D * 4) break;   // past the avatar's block: a clipping card / cell is the limit
    }
    *blockOut = firstBlock;
    return firstBig;
}

// Visible as much as the picture is (TikTok hides / fades the picture itself while it loads or opens a viewer).
static CGFloat CLDAngelAlpha(UIView *pic, UIView *host) {
    CGFloat a = 1;
    for (UIView *v = pic; v && v != host; v = v.superview) {
        if (v.hidden) return 0;
        a *= v.alpha;
    }
    return a;
}

static void CLDAngelFollow(UIView *pic);
static void CLDEarsFollow(UIView *pic);
static const void *kEnlargeKey = &kEnlargeKey;   // 2.1.48: a picture in TikTok's avatar viewer (2.1.124: no frame there when over 240 pt)
static void CLDAngelEnsureClock(void);
static BOOL gAngelMoved;
static CFTimeInterval gAngelBusyUntil;
@interface CLDAngelClock : NSObject
@end
@implementation CLDAngelClock
- (void)tick:(CADisplayLink *)l {
    NSArray *pics = gAngelPics.allObjects;
    if (!pics.count) { [gAngelLink invalidate]; gAngelLink = nil; return; }
    gAngelMoved = NO;
    for (UIView *p in pics) CLDAngelFollow(p);
    // 2.1.47: asleep once no glow has moved for half a second (the run-loop observer wakes it), like the frames
    CFTimeInterval now = CACurrentMediaTime();
    if (gAngelMoved) gAngelBusyUntil = now + 0.5;
    else if (now > gAngelBusyUntil) l.paused = YES;
}
@end
static void CLDAngelWake(void) {
    gAngelBusyUntil = CACurrentMediaTime() + 0.5;
    if (gAngelLink.paused) gAngelLink.paused = NO;
}

static void CLDAngelOff(UIView *pic) {
    CALayer *g = objc_getAssociatedObject(pic, kAngelKey);
    if (!g) return;
    [g removeFromSuperlayer];
    objc_setAssociatedObject(pic, kAngelKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [gAngelPics removeObject:pic];
}

// Puts the glow under the picture's block, on its centre, sized to it; a story ring drawn beside the picture (a
// sibling around the same centre) stays above it.
// 19.12 (owner, Saved 332003: «тут ники не отображаются» — the share sheet's row of people): the glow (1.55 avatar diameters) went
// right under the avatar's block, and where TikTok adds the name before the avatar the glow lay over the name's first line
// and hid it. Text near the avatar stays above the glow: the lowest sibling before the block that shows text and reaches
// into the glow's square.
static BOOL CLDHoldsText(UIView *v, int depth) {
    if (v.hidden || v.alpha < 0.01) return NO;
    if ([v isKindOfClass:UILabel.class] || [v isKindOfClass:UITextView.class] || [NSStringFromClass(v.class) hasSuffix:@"Label"]) return YES;
    if (depth <= 0) return NO;
    for (UIView *k in v.subviews) if (CLDHoldsText(k, depth - 1)) return YES;
    return NO;
}
static UIView *CLDTextUnderGlow(UIView *host, UIView *block, CGRect glow) {
    for (UIView *s in host.subviews) {
        if (s == block) return nil;
        if (s.hidden || !CGRectIntersectsRect(s.frame, glow)) continue;
        if (s.frame.size.width >= host.bounds.size.width * 0.9 && s.frame.size.height >= host.bounds.size.height * 0.9) continue;   // a backdrop
        if (CLDHoldsText(s, 3)) return s;
    }
    return nil;
}
static void CLDAngelFollow(UIView *pic) {
    CLDEarsFollow(pic);
    CALayer *g = objc_getAssociatedObject(pic, kAngelKey);
    if (!g) return;
    if (!pic.window) { if (g.opacity != 0) { [CATransaction begin]; [CATransaction setDisableActions:YES]; g.opacity = 0; [CATransaction commit]; } return; }
    UIView *block = nil, *host = CLDAngelHost(pic, &block);
    // 16.12 (owner: «рамки всё так же часто пропадают»): a picture between two places (a header rebuilt, a row in a
    // transition) has no block for a moment; the glow used to be thrown away then and nothing put it back. It waits unseen.
    if (!host || !block) { if (g.opacity != 0) { [CATransaction begin]; [CATransaction setDisableActions:YES]; g.opacity = 0; [CATransaction commit]; } return; }
    CGFloat D = pic.bounds.size.width;
    CGPoint c = [pic convertPoint:CGPointMake(CGRectGetMidX(pic.bounds), CGRectGetMidY(pic.bounds)) toView:host];
    CGRect onScreen = [pic convertRect:pic.bounds toView:nil];
    // 2.1.124: as the reference — no frame on an avatar bigger than 240 pt or smaller than 16 pt (the viewer's too)
    CGFloat side = MIN(MIN(pic.bounds.size.width, pic.bounds.size.height), MIN(onScreen.size.width, onScreen.size.height));
    CGFloat alpha = side > 440 || side < 16 ? 0 : CLDAngelAlpha(pic, host);   // 2.1.164: the enlarged avatar too (owner)
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (g.superlayer != host.layer || ![[g valueForKey:@"cldBlock"] isEqual:[NSValue valueWithNonretainedObject:block]]) {
        CALayer *below = block.layer;
        for (UIView *s in host.subviews) {
            if (s == block) break;
            CGRect f = s.frame;
            if (!s.hidden && fabs(CGRectGetMidX(f) - c.x) < 3 && fabs(CGRectGetMidY(f) - c.y) < 3 && f.size.width > D * 0.9 && f.size.width < D * 1.7) { below = s.layer; break; }
        }
        [g removeFromSuperlayer];
        [host.layer insertSublayer:g below:below];
        [g setValue:[NSValue valueWithNonretainedObject:block] forKey:@"cldBlock"];
    }
    {
        CGFloat S = D * kAngelSpan;
        UIView *text = CLDTextUnderGlow(host, block, CGRectMake(c.x - S / 2, c.y - S / 2, S, S));
        NSArray *subs = host.layer.sublayers;
        if (text && [subs indexOfObject:g] != NSNotFound && [subs indexOfObject:g] > [subs indexOfObject:text.layer]) {
            [g removeFromSuperlayer];
            [host.layer insertSublayer:g below:text.layer];
            static int told;
            if (told++ < 3) CLDLog(@"frame: glow put under the text beside the avatar (%@)", NSStringFromClass(text.class));
        }
    }
    // 2.1.66 (owner's photo: a dark square over the glow, round the shaped avatar): the glow lies under the avatar's block;
    // a box in that block painted with a fill of its own (TikTok's dark placeholder), square and not much bigger than the
    // picture, covered the glow as a square. Such fills are taken off (kept, and given back when the glow goes).
    for (UIView *v = pic.superview; v && v != host; v = v.superview) {
        CGSize vs = v.bounds.size;
        if (vs.width > D * 1.7 || vs.height > D * 1.7 || objc_getAssociatedObject(v, kMaskKey)) continue;
        CGColorRef bg = v.layer.backgroundColor;
        if (!bg || CGColorGetAlpha(bg) < 0.3 || objc_getAssociatedObject(v, kClipFillKey)) continue;
        objc_setAssociatedObject(v, kClipFillKey, (__bridge id)bg, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        v.layer.backgroundColor = NULL;
    }
    BOOL shaped = CLDAngelShaped(), spin = shaped && gSpin && gEnabled;
    BOOL artShaped = shaped && gAngelShaped && gAngelShapedFor == CLDAngelKey();
    // 19.12 (owner: «осталась чёрная копия формы аватара … это только у тех, у кого рамка есть», photo 331981): the glow has a
    // hole and lies under the avatar; with a round hole under a shaped avatar the page showed between the shape's bumps — the
    // black copy. The glow now always takes the chosen shape's picture (CLDAngelShaped), as the reference does. A turning
    // glow is pinned to the same clock as the turning mask at every pass (CLDShapes keeps it when nothing moved).
    if (fabs(g.position.x - c.x) > 0.1 || fabs(g.position.y - c.y) > 0.1) { g.position = c; gAngelMoved = YES; }
    if (fabs(g.opacity - alpha) > 0.01) { g.opacity = alpha; gAngelMoved = YES; }
    for (UIView *v = pic; v && v != host; v = v.superview) if (v.layer.animationKeys.count) { gAngelMoved = YES; break; }
    NSInteger sig = ((NSInteger)lround(D * 4) << 9) | (shaped ? gShape : 0) | (spin ? 64 : 0) | (artShaped ? 256 : 0);
    if ([[g valueForKey:@"cldSig"] integerValue] != sig) {
        [g setValue:@(sig) forKey:@"cldSig"];
        CGFloat S = CLDFrameSide(D, kAngelSpan);
        g.bounds = CGRectMake(0, 0, S, S);
        CALayer *rays = g.sublayers.count > 0 ? g.sublayers[0] : nil;
        UIImage *img = CLDAngelImageFor(shaped);   // the shape's own picture once made (it is asked for here)
        if (img && S * (UIScreen.mainScreen.scale ?: 3) > CGImageGetWidth(img.CGImage) * 1.25) img = CLDAngelBig(shaped ? CLDAngelKey() : 0) ?: img;
        CLDFramePut(rays, img, g.bounds.size, 1);
        if (!CGRectEqualToRect(rays.bounds, g.bounds)) rays.bounds = g.bounds;
        rays.position = CGPointMake(S / 2, S / 2);
        // a glow layer from before 2.1.129 kept its rim: gone
        while (g.sublayers.count > 1) [g.sublayers.lastObject removeFromSuperlayer];
        [rays removeAnimationForKey:@"cld.breathe"];
        [CLDShapes spinLayer:rays seconds:gSpinSecs on:spin];
    } else if (spin && g.sublayers.count) {
        [CLDShapes spinLayer:g.sublayers[0] seconds:gSpinSecs on:YES];   // re-pinned if its clock was shifted
    }
    [CATransaction commit];
}

static void CLDAngelSet(UIView *pic, BOOL on) {
    CALayer *g = objc_getAssociatedObject(pic, kAngelKey);
    if (!on || pic.bounds.size.width < 16 || fabs(pic.bounds.size.width - pic.bounds.size.height) > 3) { CLDAngelOff(pic); return; }
    if (!g) {
        g = [CALayer layer];
        g.name = @"cld.angel";
        // 2.1.129: the reference's still picture, its own bright edge in it (no breathing, no separate rim)
        CALayer *rays = [CALayer layer];   // its picture and size: CLDAngelFollow
        rays.contentsGravity = kCAGravityResize;
        [g addSublayer:rays];
        objc_setAssociatedObject(pic, kAngelKey, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CLDLeash(pic, g);
        if (!gAngelPics) gAngelPics = [NSHashTable weakObjectsHashTable];
        [gAngelPics addObject:pic];
    }
    CLDAngelFollow(pic);
    CLDAngelEnsureClock();
}

static void CLDAngelEnsureClock(void) {
    // The avatar's block can move without the picture's own layout (a header that slides, a ring that appears):
    // while glows exist, each is put back on its picture every frame (a position write only when it moved).
    if (gAngelLink) CLDAngelWake();
    if (!gAngelLink) {
        static CLDAngelClock *clock;
        if (!clock) clock = [CLDAngelClock new];
        static CFRunLoopObserverRef obs;
        if (!obs) {
            obs = CFRunLoopObserverCreateWithHandler(NULL, kCFRunLoopBeforeWaiting, true, 1999100,
                                                     ^(__unused CFRunLoopObserverRef o, __unused CFRunLoopActivity a) {
                if (!gAngelLink || !gAngelLink.paused) return;
                gAngelMoved = NO;
                @try { for (UIView *p in gAngelPics.allObjects) CLDAngelFollow(p); } @catch (__unused NSException *e) {}
                if (gAngelMoved) CLDAngelWake();
            });
            CFRunLoopAddObserver(CFRunLoopGetMain(), obs, kCFRunLoopCommonModes);
        }
        gAngelBusyUntil = CACurrentMediaTime() + 0.5;
        gAngelLink = [CADisplayLink displayLinkWithTarget:clock selector:@selector(tick:)];
        if (@available(iOS 15.0, *)) gAngelLink.preferredFrameRateRange = CAFrameRateRangeMake(30, 120, 120);
        [gAngelLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    }
}

// 2.1.48: «Кошачьи ушки» (photos 13/14): a picture over the avatar, 1.2 × its size, centred, above the picture and its
// ring. It does not turn with a spinning shape (owner: «под форму аватара она не крутится, но подстраивается»).
static const void *kEarsKey = &kEarsKey;
static const NSInteger kEarsKind = 201, kEars2Kind = 202, kTilkayoKind = 203, kLaceKind = 204;
// 2.1.137 «Pat-Pat» (owner 13.12, Saved 322802: «анимированная рамка, она не крутится под форму аватара, просто наверху, и как
// бы гладит аватарку… фон белый удалить качественно»): his clip of a patting hand, seven frames cut out of the white
// (cld_frame_patpat.png: one strip, 256 × 264 each). It stands on the avatar's top edge like the walker and never turns.
static const NSInteger kPatKind = 205, kPatFrames = 7;
UIImage *CLDFramePictureFor(NSString *fid);
static void CLDPatAnimate(CALayer *hand) {
    if ([hand animationForKey:@"cld.pat"]) return;
    NSMutableArray *rects = [NSMutableArray array];
    for (NSInteger i = 0; i < kPatFrames; i++) [rects addObject:[NSValue valueWithCGRect:CGRectMake((CGFloat)i / kPatFrames, 0, 1.0 / kPatFrames, 1)]];
    CAKeyframeAnimation *a = [CAKeyframeAnimation animationWithKeyPath:@"contentsRect"];
    a.values = rects;
    a.calculationMode = kCAAnimationDiscrete;
    a.duration = 0.42;   // the clip's 20 frames a second, a touch slower
    a.repeatCount = HUGE_VALF;
    a.removedOnCompletion = NO;
    [hand addAnimation:a forKey:@"cld.pat"];
}
// 2.1.52 (owner: «рамка «тилькайо-коната»: зверёк сверху аватарки, прыгает как мультяшная ходьба, при кручении формы аватара
// крутится вместе с ней», photo 11 / IMG_7067): the creature sits on the avatar's top edge and walks there and back in little
// hops, turning round at each end; its holder layer turns with the avatar's spinning shape.
// 2.1.54 (owner: «у рамки тилькайо убери переход с зада на перед, просто прыгает по кругу»): no walk back and forth and no
// turning round any more. The whole frame layer turns slowly (one round in 9 s), so the walker, standing on the avatar's
// top edge with its feet towards the middle, hops all the way round; it squashes on each landing.
static void CLDTilkayoAnimate(CALayer *walker, CGFloat D) {
    if (!walker || D <= 0) return;
    [walker removeAllAnimations];
    CGFloat y = walker.position.y;
    CAKeyframeAnimation *hop = [CAKeyframeAnimation animationWithKeyPath:@"position.y"];
    hop.values = @[@(y), @(y - D * 0.08), @(y)];
    hop.keyTimes = @[@0, @0.45, @1];
    hop.timingFunctions = @[[CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut], [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseIn]];
    hop.duration = 0.5;
    hop.repeatCount = HUGE_VALF;
    hop.removedOnCompletion = NO;
    CAKeyframeAnimation *squash = [CAKeyframeAnimation animationWithKeyPath:@"transform.scale.y"];
    squash.values = @[@0.9, @1.06, @0.9];
    squash.keyTimes = @[@0, @0.45, @1];
    squash.duration = 0.5;
    squash.repeatCount = HUGE_VALF;
    squash.removedOnCompletion = NO;
    for (CAAnimation *a in @[hop, squash]) CLDCapRate(a, 60);
    [walker addAnimation:hop forKey:@"cld.hop"];
    [walker addAnimation:squash forKey:@"cld.squash"];
}
static void CLDTilkayoOrbit(CALayer *e, BOOL on) {
    if (!on) { [e removeAnimationForKey:@"cld.orbit"]; return; }
    if ([e animationForKey:@"cld.orbit"]) return;
    CABasicAnimation *r = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
    r.fromValue = @0;
    r.toValue = @(2 * M_PI);
    r.duration = 9;
    r.repeatCount = HUGE_VALF;
    r.removedOnCompletion = NO;
    CLDCapRate(r, 60);
    [e addAnimation:r forKey:@"cld.orbit"];
}
static UIImage *CLDEarsImage(NSInteger kind) {
    static NSMutableDictionary<NSNumber *, UIImage *> *cache;
    if (!cache) cache = [NSMutableDictionary dictionary];
    UIImage *hit = cache[@(kind)];
    if (hit) return hit;
    NSString *path = [CLDResBundle() pathForResource:kind == kPatKind ? @"cld_frame_patpat" : kind == kTilkayoKind ? @"cld_frame_tilkayo" : kind == kEars2Kind ? @"cld_frame_catears2" : @"cld_frame_catears" ofType:@"png"];
    UIImage *img = path ? [UIImage imageWithContentsOfFile:path] : nil;
    if (img) cache[@(kind)] = img;
    return img;
}
// 2.1.61 «Кружево» (owner: «рамка аватара «кружево», пусть подстраивается под форму аватара; кружево из под трусов
// небесного»): a band of lace laid along the avatar's own outline — circle, squircle, spark, hexagon, rounded square —
// and turning with a spinning shape. The lace is a strip (cld_frame_lace_strip.png: the owner's ring unrolled, scallops
// on top), stamped slice by slice along the outline, each slice turned to the outline's direction, its inner edge on the
// outline. One picture per shape and theme (drawn once at 120 pt, then only scaled); white lace on a dark screen, black
// on a light one.
static const CGFloat kLaceBand = 0.15;   // the band's width, × the avatar's size
static const CGFloat kLaceSpan = 1 + 2 * (kLaceBand + 0.02);   // the layer's side, × the avatar's size
typedef struct { CGPoint *p; NSUInteger n, cap; CGPoint cur, start; } CLDLacePts;
static void CLDLaceAdd(CLDLacePts *b, CGPoint q) {
    if (b->n == b->cap) { b->cap = b->cap ? b->cap * 2 : 256; b->p = realloc(b->p, b->cap * sizeof(CGPoint)); }
    b->p[b->n++] = q;
}
static void CLDLaceFlatten(void *info, const CGPathElement *el) {
    CLDLacePts *b = info;
    CGPoint c = b->cur;
    switch (el->type) {
        case kCGPathElementMoveToPoint: if (b->n) return; b->start = b->cur = el->points[0]; CLDLaceAdd(b, b->cur); break;   // the first contour only
        case kCGPathElementAddLineToPoint: b->cur = el->points[0]; CLDLaceAdd(b, b->cur); break;
        case kCGPathElementAddQuadCurveToPoint:
            for (int i = 1; i <= 12; i++) {
                CGFloat t = i / 12.0, u = 1 - t;
                CLDLaceAdd(b, CGPointMake(u * u * c.x + 2 * u * t * el->points[0].x + t * t * el->points[1].x,
                                          u * u * c.y + 2 * u * t * el->points[0].y + t * t * el->points[1].y));
            }
            b->cur = el->points[1];
            break;
        case kCGPathElementAddCurveToPoint:
            for (int i = 1; i <= 16; i++) {
                CGFloat t = i / 16.0, u = 1 - t;
                CLDLaceAdd(b, CGPointMake(u * u * u * c.x + 3 * u * u * t * el->points[0].x + 3 * u * t * t * el->points[1].x + t * t * t * el->points[2].x,
                                          u * u * u * c.y + 3 * u * u * t * el->points[0].y + 3 * u * t * t * el->points[1].y + t * t * t * el->points[2].y));
            }
            b->cur = el->points[2];
            break;
        case kCGPathElementCloseSubpath: CLDLaceAdd(b, b->start); b->cur = b->start; break;
    }
}
static UIImage *CLDLaceImage(NSInteger shape, BOOL spin, BOOL dark, CGFloat D) {   // D: the avatar it is drawn for
    static NSCache<NSString *, UIImage *> *cache;   // one for each size an avatar is seen at: held to 8 MB (2.1.186)
    if (!cache) cache = CLDPictureCache(8);
    NSString *key = [NSString stringWithFormat:@"%ld/%d/%d/%.0f", (long)shape, spin, dark, D];
    UIImage *had = [cache objectForKey:key];
    if (had) return had;
    static UIImage *strip;
    if (!strip) {
        NSString *path = [CLDResBundle() pathForResource:@"cld_frame_lace_strip" ofType:@"png"];
        strip = path ? [UIImage imageWithContentsOfFile:path] : nil;
    }
    if (!strip.CGImage) return nil;
    const CGFloat side = D * kLaceSpan, band = D * kLaceBand, o = (side - D) / 2;
    CGRect pr = CGRectInset(CGRectMake(o, o, D, D), -D * 0.01, -D * 0.01);   // just outside the picture
    UIBezierPath *outline = shape == 0 ? [UIBezierPath bezierPathWithOvalInRect:pr]
                          : spin ? [CLDShapes spinPathForShape:shape inRect:pr] : [CLDShapes avatarPathForShape:shape inRect:pr];
    CLDLacePts b = {0};
    CGPathApply(outline.CGPath, &b, CLDLaceFlatten);
    if (b.n < 8) { free(b.p); return nil; }
    double area = 0, L = 0;
    double *acc = malloc(b.n * sizeof(double));
    acc[0] = 0;
    for (NSUInteger i = 1; i < b.n; i++) {
        area += b.p[i - 1].x * b.p[i].y - b.p[i].x * b.p[i - 1].y;
        L += hypot(b.p[i].x - b.p[i - 1].x, b.p[i].y - b.p[i - 1].y);
        acc[i] = L;
    }
    CGImageRef sc = strip.CGImage;
    size_t SW = CGImageGetWidth(sc), SH = CGImageGetHeight(sc);
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.scale = 3;
    fmt.opaque = NO;
    UIImage *out = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(side, side) format:fmt] imageWithActions:^(UIGraphicsImageRendererContext *r) {
        CGContextRef cx = r.CGContext;
        const double ds = 0.5;   // pt along the outline per slice
        NSUInteger seg = 1;
        for (double s = 0; s < L; s += ds) {
            while (seg < b.n - 1 && acc[seg] < s) seg++;
            double l0 = acc[seg - 1], l1 = acc[seg], f = l1 > l0 ? (s - l0) / (l1 - l0) : 0;
            CGPoint a = b.p[seg - 1], c = b.p[seg];
            CGPoint q = CGPointMake(a.x + (c.x - a.x) * f, a.y + (c.y - a.y) * f);
            double ang = atan2(c.y - a.y, c.x - a.x);
            size_t x0 = (size_t)floor(s / L * SW), x1 = MIN(SW, (size_t)ceil((s + ds) / L * SW) + 1);
            if (x1 <= x0) continue;
            CGImageRef col = CGImageCreateWithImageInRect(sc, CGRectMake(x0, 0, x1 - x0, SH));
            if (!col) continue;
            CGContextSaveGState(cx);
            CGContextTranslateCTM(cx, q.x, q.y);
            CGContextRotateCTM(cx, ang);
            if (area < 0) CGContextScaleCTM(cx, 1, -1);   // the outline runs the other way round: outwards is local +y
            [[UIImage imageWithCGImage:col scale:1 orientation:UIImageOrientationUp] drawInRect:CGRectMake(-ds * 0.8, -band, ds * 1.6, band)];
            CGContextRestoreGState(cx);
            CGImageRelease(col);
        }
        CGContextSetBlendMode(cx, kCGBlendModeSourceIn);
        [(dark ? [UIColor colorWithWhite:0.96 alpha:1] : [UIColor colorWithWhite:0.08 alpha:1]) setFill];
        CGContextFillRect(cx, CGRectMake(0, 0, side, side));
    }];
    free(acc);
    free(b.p);
    CLDPictureKeep(cache, out, key);
    return out;
}
// 2.1.62 (owner: «новые рамки не отображаются в предпросмотре», «подгони все рамки под форму аватарки»): the menu's avatar
// preview shows the frame worn, whatever it is, in the avatar's shape: the picture and its side in avatar diameters.
UIImage *CLDFramePreviewImage(NSString *fid, NSInteger shape, BOOL spin, BOOL dark, CGFloat *span) {
    if (span) *span = 1;
    if (!fid.length || [fid isEqualToString:@"none"]) return nil;
    if ([fid isEqualToString:@"rays"]) { if (span) *span = 2; return CLDAvatarFramePreview(200); }
    if ([fid isEqualToString:@"lace"]) { if (span) *span = kLaceSpan; return CLDLaceImage(shape, spin, dark, 120); }
    NSInteger kind = [fid isEqualToString:@"catears"] ? kEarsKind : [fid isEqualToString:@"catears2"] ? kEars2Kind : [fid isEqualToString:@"tilkayo"] ? kTilkayoKind
                   : [fid isEqualToString:@"patpat"] ? kPatKind : 0;
    UIImage *img = kind == kPatKind ? CLDFramePictureFor(@"patpat") : kind ? CLDEarsImage(kind) : nil;
    if (!img) return nil;
    if (kind != kTilkayoKind && kind != kPatKind) { if (span) *span = 1.2; return img; }
    // the walker stands on the avatar's top edge: drawn into a square 1.6 diameters wide
    const CGFloat D = 100, side = D * 1.6;
    CGFloat h = D * 0.62 * 0.97, w = h / 0.97;
    if (span) *span = 1.6;
    return [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(side, side)] imageWithActions:^(__unused UIGraphicsImageRendererContext *c) {
        [img drawInRect:CGRectMake((side - w) / 2, (side - D) / 2 + D * 0.16 - h, w, h)];
    }];
}
UIImage *CLDFramePictureFor(NSString *fid) {   // menu / profile capsule previews
    if ([fid isEqualToString:@"catears"]) return CLDEarsImage(kEarsKind);
    if ([fid isEqualToString:@"catears2"]) return CLDEarsImage(kEars2Kind);
    if ([fid isEqualToString:@"tilkayo"]) return CLDEarsImage(kTilkayoKind);
    if ([fid isEqualToString:@"patpat"]) {   // its first frame
        static UIImage *first;
        UIImage *strip = first ? nil : CLDEarsImage(kPatKind);
        if (strip.CGImage) {
            size_t w = CGImageGetWidth(strip.CGImage) / kPatFrames, h = CGImageGetHeight(strip.CGImage);
            CGImageRef one = CGImageCreateWithImageInRect(strip.CGImage, CGRectMake(0, 0, w, h));
            if (one) { first = [UIImage imageWithCGImage:one scale:strip.scale orientation:UIImageOrientationUp]; CGImageRelease(one); }
        }
        return first;
    }
    if ([fid isEqualToString:@"lace"]) return CLDLaceImage(0, NO, UIScreen.mainScreen.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark, 120);
    return nil;
}
// The names lifted above the frame (CLDEarsFollow) go back to their place once they are clear of it or the frame is gone.
static void CLDEarsLower(CALayer *e, NSHashTable<UIView *> *still) {
    static const void *kUpKey = &kUpKey;   // on the frame: the views it lifted
    NSHashTable<UIView *> *up = objc_getAssociatedObject(e, kUpKey);
    for (UIView *v in up.allObjects) if (![still containsObject:v] && v.layer.zPosition == 901) v.layer.zPosition = 0;
    objc_setAssociatedObject(e, kUpKey, still.count ? still : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static void CLDEarsOff(UIView *pic) {
    CALayer *e = objc_getAssociatedObject(pic, kEarsKey);
    if (!e) return;
    CLDEarsLower(e, nil);
    [e removeFromSuperlayer];
    objc_setAssociatedObject(pic, kEarsKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (!objc_getAssociatedObject(pic, kAngelKey)) [gAngelPics removeObject:pic];
}
static void CLDEarsSet(UIView *pic, NSInteger kind) {
    BOOL on = (kind == kEarsKind || kind == kEars2Kind || kind == kTilkayoKind || kind == kLaceKind || kind == kPatKind) && pic.bounds.size.width >= 16 && fabs(pic.bounds.size.width - pic.bounds.size.height) <= 3;
    BOOL laceSpin = NO;
    UIImage *img = !on ? nil : kind != kLaceKind ? CLDEarsImage(kind)
                 : CLDLaceImage(CLDAngelShaped() ? gShape : 0, (laceSpin = CLDAngelShaped() && gSpin && gEnabled),   // 19.12: the chosen shape, as the glow
                                pic.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark, pic.bounds.size.width > 130 ? 230 : 120);
    if (!img) { CLDEarsOff(pic); return; }
    CALayer *e = objc_getAssociatedObject(pic, kEarsKey);
    if (!e) {
        e = [CALayer layer];
        e.name = @"cld.ears";
        e.contentsGravity = kCAGravityResizeAspect;
        objc_setAssociatedObject(pic, kEarsKey, e, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CLDLeash(pic, e);
        if (!gAngelPics) gAngelPics = [NSHashTable weakObjectsHashTable];
        [gAngelPics addObject:pic];
    }
    if (kind == kTilkayoKind || kind == kPatKind) {
        if (e.contents) { e.contents = nil; [e setValue:nil forKey:@"cldFit"]; [e setValue:nil forKey:@"cldPut"]; }
        CALayer *walker = e.sublayers.firstObject;
        if (!walker) { walker = [CALayer layer]; walker.contentsGravity = kCAGravityResizeAspect; [e addSublayer:walker]; }
        if ([e valueForKey:@"cldImg"] != img) [e setValue:@0 forKey:@"cldD"];   // laid out again with this picture
        if (kind == kPatKind) {
            [walker removeAnimationForKey:@"cld.hop"];
            [walker removeAnimationForKey:@"cld.squash"];
            walker.contentsRect = CGRectMake(0, 0, 1.0 / kPatFrames, 1);
            CLDPatAnimate(walker);
        } else {
            [walker removeAnimationForKey:@"cld.pat"];
            walker.contentsRect = CGRectMake(0, 0, 1, 1);
        }
    } else {
        [e.sublayers.firstObject removeFromSuperlayer];
    }
    [e setValue:img forKey:@"cldImg"];
    [e setValue:@(kind) forKey:@"cldKind"];
    if (kind == kLaceKind) [e setValue:@(laceSpin) forKey:@"cldLaceSpin"];
    CLDAngelFollow(pic);
    CLDAngelEnsureClock();
}
// The frames on `v` and its same-size wrapped pictures drawn again for the shape they have now (2.1.164).
static void CLDReshapeFramesUnder(UIView *v) {
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:v];
    CGSize s = v.bounds.size;
    for (int n = 0; q.count && n < 12; n++) {
        UIView *pic = q.firstObject; [q removeObjectAtIndex:0];
        CALayer *e = objc_getAssociatedObject(pic, kEarsKey);
        NSInteger kind = [[e valueForKey:@"cldKind"] integerValue];
        if (e && kind == kLaceKind) CLDEarsSet(pic, kind);
        for (UIView *c in pic.subviews)
            if (fabs(c.bounds.size.width - s.width) <= 1.5 && fabs(c.bounds.size.height - s.height) <= 1.5) [q addObject:c];
    }
}
static void CLDEarsSize(CALayer *e, CGFloat side) {
    UIImage *img = [e valueForKey:@"cldImg"];
    if (fabs(e.bounds.size.width - side) < 0.1 && [e valueForKey:@"cldPut"] == img) return;
    e.bounds = CGRectMake(0, 0, side, side);
    [e setValue:img forKey:@"cldPut"];
    CLDFramePut(e, img, e.bounds.size, 1);
}
static void CLDEarsFollow(UIView *pic) {
    CALayer *e = objc_getAssociatedObject(pic, kEarsKey);
    if (!e) return;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (!pic.window) { e.opacity = 0; [CATransaction commit]; return; }
    UIView *block = nil, *host = CLDAngelHost(pic, &block);
    // 2.1.64 (owner's photo: in the inbox's row of stories the walker was cut where the next story begins): in a narrow cell
    // of a row of avatars the frame lies in the row itself, over every cell (zPosition 900), not in its own cell, which the
    // next cell is drawn over.
    BOOL inRow = NO;
    for (UIView *v = pic.superview; v; v = v.superview) {
        if (![v isKindOfClass:UICollectionViewCell.class] && ![v isKindOfClass:UITableViewCell.class]) continue;
        if (v.bounds.size.width < pic.bounds.size.width * 3 && [v.superview isKindOfClass:UIScrollView.class]) { block = v; host = v.superview; inRow = YES; }
        break;
    }
    // 2.1.69 (owner: «рамка тилькайо в профиле залазит под кнопку «Поделиться», а должна поверх»): a big avatar (a
    // profile's) keeps its walker in the header itself — the highest view up the chain that does not clip, below the page's
    // list — so the header's buttons, drawn after the avatar's block, are under it, not over it.
    if (!inRow && host && pic.bounds.size.width >= 56) {
        UIView *h = host;
        for (int i = 0; i < 8 && h.superview; i++) {
            UIView *up = h.superview;
            if ([up isKindOfClass:UIWindow.class] || [up isKindOfClass:UIScrollView.class] || CLDClips(up)) break;
            h = up;
            if ([h isKindOfClass:UICollectionViewCell.class] || [h isKindOfClass:UITableViewCell.class]) break;
        }
        host = h;
    }
    if (!host || !block) { e.opacity = 0; [CATransaction commit]; return; }   // 16.12: waits unseen, as the glow
    CGFloat D = pic.bounds.size.width;
    CGPoint c = [pic convertPoint:CGPointMake(CGRectGetMidX(pic.bounds), CGRectGetMidY(pic.bounds)) toView:host];
    CGRect onScreen = [pic convertRect:pic.bounds toView:nil];
    // 2.1.124: as the reference — no frame on an avatar bigger than 240 pt or smaller than 16 pt (the viewer's too)
    CGFloat side = MIN(MIN(pic.bounds.size.width, pic.bounds.size.height), MIN(onScreen.size.width, onScreen.size.height));
    CGFloat alpha = side > 440 || side < 16 ? 0 : CLDAngelAlpha(pic, host);   // 2.1.164: the enlarged avatar too (owner)
    // 2.1.54 (owner: «мод в рандом момент зависает»): the picture used to be moved to the END of the host's sublayers on
    // every pass; each move marks the host for layout again, and two framed avatars in one list (or TikTok bringing its
    // own view up) moved each other forever — the list relaid out without end. A high zPosition keeps it on top instead.
    if (e.superlayer != host.layer) { [e removeFromSuperlayer]; [host.layer addSublayer:e]; gAngelMoved = YES; }
    if (e.zPosition != 900) e.zPosition = 900;
    NSInteger eKind = [[e valueForKey:@"cldKind"] integerValue];
    if (eKind == kTilkayoKind || eKind == kPatKind) {
        // 2.1.54 (owner: «рамки в списке чатов обрезаются чуть-чуть и накладываются на рандом людей»): in a list row the
        // walker stays inside the row (it went up to half the avatar past its edge, over the row above, and the row cut it)
        CGFloat lim = D * 0.6;
        for (UIView *v = pic.superview; v; v = v.superview) {
            if (![v isKindOfClass:UITableViewCell.class] && ![v isKindOfClass:UICollectionViewCell.class]) continue;
            CGRect r = [pic convertRect:pic.bounds toView:v];
            CGFloat room = MIN(MIN(CGRectGetMinY(r), v.bounds.size.height - CGRectGetMaxY(r)), MIN(CGRectGetMinX(r), v.bounds.size.width - CGRectGetMaxX(r)));
            if (r.size.width < v.bounds.size.width * 0.6) lim = MAX(D * 0.3, MIN(lim, room + D * 0.16 - 1));
            break;
        }
        if (fabs([[e valueForKey:@"cldD"] doubleValue] - D) > 0.3 || fabs([[e valueForKey:@"cldLim"] doubleValue] - lim) > 0.5) {
            [e setValue:@(D) forKey:@"cldD"];
            [e setValue:@(lim) forKey:@"cldLim"];
            e.bounds = CGRectMake(0, 0, D, D);
            CALayer *walker = e.sublayers.firstObject;
            CGFloat h = MIN(D * 0.62 * 0.97, lim), px = UIScreen.mainScreen.scale ?: 3, w = round(h / 0.97 * px) / px;
            h = round(h * px) / px;
            walker.anchorPoint = CGPointMake(0.5, 1.0);   // squash from the feet
            walker.bounds = CGRectMake(0, 0, w, h);
            CLDFramePut(walker, [e valueForKey:@"cldImg"], walker.bounds.size, eKind == kPatKind ? (int)kPatFrames : 1);
            walker.position = CGPointMake(D * 0.5, D * 0.16);   // its feet a little inside the avatar's top edge
            if (eKind == kTilkayoKind) CLDTilkayoAnimate(walker, D);
        }
        if (eKind == kPatKind) CLDPatAnimate(e.sublayers.firstObject);   // the hand pats in place, never round
        CLDTilkayoOrbit(e, eKind == kTilkayoKind);
    } else if ([[e valueForKey:@"cldKind"] integerValue] == kLaceKind) {
        CLDEarsSize(e, CLDFrameSide(D, kLaceSpan));
        CLDTilkayoOrbit(e, NO);
    } else {
        CLDEarsSize(e, CLDFrameSide(D, 1.2));
        CLDTilkayoOrbit(e, NO);
    }
    // 2.1.54 (owner: «иногда и рамка кошачьих ушей крутится с формой»): a layer that had turned with a spinning shape
    // (the walker's old spin, or a reused picture) stops; no frame of this kind turns with the shape. 2.1.61: the lace
    // follows the outline, so it turns with a spinning shape (the same clock as the picture's mask).
    BOOL laceTurn = [[e valueForKey:@"cldKind"] integerValue] == kLaceKind && [[e valueForKey:@"cldLaceSpin"] boolValue];
    if (laceTurn) { [e setValue:@YES forKey:@"cldSpin"]; [CLDShapes spinLayer:e seconds:gSpinSecs on:YES]; }
    else if ([[e valueForKey:@"cldSpin"] boolValue]) { [e setValue:@NO forKey:@"cldSpin"]; [CLDShapes spinLayer:e seconds:gSpinSecs on:NO]; }
    if (fabs(e.position.x - c.x) > 0.1 || fabs(e.position.y - c.y) > 0.1) { e.position = c; gAngelMoved = YES; }
    if (fabs(e.opacity - alpha) > 0.01) { e.opacity = alpha; gAngelMoved = YES; }
    // 19.12 (owner, Saved 332003): the frame lies over the avatar, on top of its host — and over a name right under the avatar
    // (the share sheet's row of people). A name that reaches into the frame is drawn above it.
    NSHashTable<UIView *> *lifted = nil;
    for (UIView *s in host.subviews) {
        if (s == block || s.hidden || (s.layer.zPosition > e.zPosition && s.layer.zPosition != 901) || !CGRectIntersectsRect(s.frame, e.frame)) continue;
        if ([pic isDescendantOfView:s] || !CLDHoldsText(s, 3)) continue;
        if (s.frame.size.width >= host.bounds.size.width * 0.9 && s.frame.size.height >= host.bounds.size.height * 0.9) continue;
        if (s.layer.zPosition != 901) s.layer.zPosition = 901;
        if (!lifted) lifted = [NSHashTable weakObjectsHashTable];
        [lifted addObject:s];
    }
    CLDEarsLower(e, lifted);
    [CATransaction commit];
}

static void CLDShapeAvatarEx(UIView *host, UIView *inner, BOOL byURL) {
    @try {
        UIImageView *iv = CLDFindImageView(inner ?: host, 3);
        UIView *target = iv ?: inner ?: host;
        CLDHideNotesNear(target);   // 0.73: «Скрывать «мысли»»
        // 0.69 (owner's photo: two outlines around one avatar, one bigger and shifted): the LARGEST
        // picture inside can change (a story / live ring image appears or goes), and the picture
        // that was the avatar before kept our outline, mask and frame. They come off it now.
        CLDAvatarWeakBox *box = objc_getAssociatedObject(host, kTargetKey);
        UIView *prev = box.obj;
        if (prev && prev != target) {
            CLDSetBorder(prev, NO);
            if (objc_getAssociatedObject(prev, kMaskKey) && ![target isDescendantOfView:prev]) CLDSetMask(prev, NO);
            CLDFrameDeco *old = objc_getAssociatedObject(prev, kDecoKey);
            if (old) CLDDropDeco(old);
            CLDSetBadgeRing(prev, 0);
        }
        if (!box) { box = [CLDAvatarWeakBox new]; objc_setAssociatedObject(host, kTargetKey, box, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        box.obj = target;
        CLDDropStaleBorders(inner ?: host, target, 4);
        int mine = CLDActive() ? 1 : 0;
        if (mine && !gBanners && CLDInBanner(target)) mine = 0;   // also takes an old shape off
        if (mine && byURL) mine = CLDURLIsAvatar(iv);
        // Frames: their own switch, same avatar test (banners never get one).
        {
            NSString *uid = CLDUIDString(gShapeUID), *file = CLDAvatarFile(iv);
            // 2.1.54 (owner: «рамки накладываются на рандом людей»): a reused row could pair its new picture with the
            // previous user's id, and that pair was kept for good. Pairs now come only from the user models themselves
            // (CLDAvatarLearnUser); a view only reads them.
            // 2.1.58 (owner: «рамки в списке чатов накладываются на людей, у которых их нет, а у кого есть — нет; возьми
            // правило из эталона»): the reference decides by the PICTURE: whose picture this is, learned from the users'
            // models only (CLDAvatarLearnUser), never from which row a view sits in. The id a hook passes counts only on a
            // profile's header, where the page itself is that person's.
            NSString *passed = uid;
            uid = file ? CLDFileUIDGet(file) : nil;
            // 2.1.65 (owner: «рамки путаются, накладываются на других, пропадают; посмотри, как в эталоне»): the reference
            // decides when the image loader is handed a picture for a view, with that very address. Here too: what the
            // last load into this view named (CLDFrameAtLoad, below) wins over the address read now, which may still be
            // the previous person's while a reused row loads its new picture.
            NSString *atLoad = objc_getAssociatedObject(target, kLoadUIDKey);
            // a load that named nobody is not final: the picture's owner may be learned a moment later (then the address
            // read now finds them)
            if (atLoad.length) uid = atLoad;
            // 19.12 (owner, Saved 332356/332357: «рамки отображаются у всех, если быстро переключаться между вкладками профиля и
            // сообщений» — your glow on every chat row): 16.12 let a picture OBJECT keep the id it was shown with. TikTok's
            // loading placeholder is one picture for every row; shown in your header while it reloaded, it took your id and
            // handed your frame to each row it stood in, and the glow then stayed with the row's file. As in the reference, a
            // picture's owner comes from its address only (the map learned from the users' models, and what the load named);
            // the same picture shown again keeps its glow through kAngelPicKey below.
            BOOL onProfile = NO;
            for (UIView *v = target; v; v = v.superview) if (CLDClassHas(v.class, @"ProfileHeader")) { onProfile = YES; break; }
            if (onProfile && passed.length) uid = passed;   // 2.1.124: the page's own account, whatever the picture says
            // Your own avatar, wherever it is shown (0.99). 2.1.6: no longer behind the old self-picked frame switch
            // (always off since 2.1.4), which kept your own glow from ever being found.
            if (!uid && file && !CLDNobodysFile(file) && [CLDMyAvatarFiles() containsObject:file]) uid = CLDRegistry.shared.currentUID;
            if (uid && !onProfile && CLDInGroupRow(target)) {   // 18.12: a group wears nobody's frame, yours neither
                static int told;
                if (told++ < 3) CLDLog(@"frames: a group's row — the member's frame left off");
                uid = nil;
                CLDAngelSet(target, NO);
                CLDEarsOff(target);
            }
            // a picture known to be nobody's with a frame: whatever was on the view goes
            if (!uid && file && (objc_getAssociatedObject(target, kAngelKey) || objc_getAssociatedObject(target, kEarsKey))) {
                CLDAngelSet(target, NO);
                CLDEarsOff(target);
            }
            NSInteger kind = CLDFrameKindForUID(uid);
            BOOL ok = kind == kRaysKind && !CLDInBanner(target) && (!byURL || CLDURLIsAvatar(iv) == 1);
            // 2.1.19 (owner: «рамка в профиле всё так же не стабильна, после перезагрузки профиля или почти каждого
            // действия она пропадает»): a layout pass that cannot tell whose picture this is (the picture still loading,
            // a placeholder) no longer takes the glow off. It goes only when the user is known and has none, or when
            // the picture is a different one than the glow was put on.
            // 2.1.22 (owner: «рамка иногда отображается даже у того, у кого её нет»): a reused avatar view got someone else's
            // picture before its user was known, and the glow stayed. It now stays only while the very same picture is
            // shown (or the same file): any other picture with no known user takes it off.
            // 2.1.31 (owner: «во входящих вообще перестали показываться рамки, и много где ещё»): the picture often arrives
            // AFTER the pass that knew the user (a placeholder first, then the photo), and that new picture took the glow
            // off for good: later passes there do not know the user. A picture that comes within 2.5 s of the glow is
            // the same avatar loading, and the glow moves to it; a file that names another user still takes it off.
            static const void *kAngelFileKey = &kAngelFileKey;
            static const void *kAngelPicKey = &kAngelPicKey;
            static const void *kAngelAtKey = &kAngelAtKey;
            UIImage *shown = [iv isKindOfClass:UIImageView.class] ? iv.image : nil;
            if (uid) {
                BOOL had = objc_getAssociatedObject(target, kAngelKey) != nil;
                CLDAngelSet(target, ok);
                BOOL ears = (kind == kEarsKind || kind == kEars2Kind || kind == kTilkayoKind || kind == kLaceKind || kind == kPatKind) && !CLDInBanner(target) && (!byURL || CLDURLIsAvatar(iv) == 1);
                CLDEarsSet(target, ears ? kind : 0);
                BOOL any = ok || ears;
                objc_setAssociatedObject(target, kAngelFileKey, any ? file : nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
                objc_setAssociatedObject(target, kAngelPicKey, any && shown ? CLDWeakBoxOf(shown) : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                if (any && !had) objc_setAssociatedObject(target, kAngelAtKey, @(CACurrentMediaTime()), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                if (ok != had) {
                    static int said;
                    if (said++ < 40) CLDLog(@"frame: glow %@ %@ in %@", ok ? @"on" : @"off", uid, NSStringFromClass(host.class));
                }
            } else if (objc_getAssociatedObject(target, kAngelKey) || objc_getAssociatedObject(target, kEarsKey)) {
                NSString *had = objc_getAssociatedObject(target, kAngelFileKey);
                // 2.1.48 (owner's crash report of 27.11, 2.1.44: objc_retain on a freed object in a layout pass): the picture
                // was kept as a non-retained NSValue, and reading it back retained a picture already freed. A weak box now.
                CLDAvatarWeakBox *pic = objc_getAssociatedObject(target, kAngelPicKey);
                BOOL samePicture = (file && had && [file isEqualToString:had]) || (shown && [pic isKindOfClass:CLDAvatarWeakBox.class] && pic.obj == shown);
                // 19.12 (owner, Saved 331892: «рамка иногда другая отображается вместо той, которая есть»): a picture that came
                // within 2.5 s of the glow, its owner unknown, kept the glow as «the same avatar loading» — in a reused row that
                // was the previous person's frame on the next one. As in the reference, a frame belongs to the picture it was
                // put on; another picture whose owner is not known yet shows none until the load names its owner
                // (kLoadUIDKey), and then gets that person's frame.
                if (!samePicture) {
                    CLDAngelSet(target, NO);
                    CLDEarsOff(target);
                    objc_setAssociatedObject(target, kAngelPicKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                    static int said;
                    if (said++ < 40) CLDLog(@"frame: glow off in %@ (another picture, user unknown)", NSStringFromClass(host.class));
                } else CLDAngelFollow(target);
            }
            // The overlays and badge rings of older versions come off.
            if (objc_getAssociatedObject(target, kDecoKey)) CLDPlaceDecoKind(target, 0);
            if (objc_getAssociatedObject(target, kBRingKey)) CLDSetBadgeRing(target, 0);
        }
        if (mine < 0) {
            // Image URL not set yet (plain UIImageView loads late): look again shortly, 3 tries.
            NSInteger n = [objc_getAssociatedObject(host, kRetryKey) integerValue];
            if (n < 3) {
                objc_setAssociatedObject(host, kRetryKey, @(n + 1), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                __weak UIView *wh = host;
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{ [wh setNeedsLayout]; });
            }
            return;
        }
        objc_setAssociatedObject(host, kRetryKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CGSize s = target.bounds.size;
        // A same-size wrapper ABOVE the host often holds the round clip (cornerRadius +
        // masksToBounds); a squircle/rounded square inside a circle clip still looks round,
        // so those wrappers get the shape too. Bigger views (the "+" / live badge holders) stop the walk.
        int above = 0;
        UIView *child = nil, *v = target;
        for (; v && above <= 3; child = v, v = v.superview) {
            BOOL sameSize = fabs(v.bounds.size.width - s.width) < 1.5 && fabs(v.bounds.size.height - s.height) < 1.5;
            if (v != target && !sameSize) break;
            if (v != target && (CLDHasOtherContent(v, child) || CLDHasBadgeIn(v, 3))) { CLDSetMask(v, NO); CLDSetUnclip(v, mine == 1); }
            else CLDSetMask(v, mine == 1);
            if (v == host || above) above++;
        }
        // Wrappers further up that were the picture's size in an EARLIER layout still carry our
        // shape mask. Owner's inbox dump 0.32: a reused chat row now showing a story (picture
        // 56 → 52 pt, ring 64 pt) kept the 56 pt mask from its no-story state, so our ring was
        // drawn (cld.ring present) and cut away — "the ring sometimes isn't there". Take them off.
        for (int up = 0; v && up < 3; up++, v = v.superview)
            if (objc_getAssociatedObject(v, kMaskKey)) CLDSetMask(v, NO);
        CLDSetBorder(target, mine == 1);
        if (mine == 1) {   // keep online dots / badges out of the shape clip (owner 0.56)
            UIView *scope = host;
            for (int i = 0; i < 2 && scope.superview && scope.bounds.size.width < 120; i++) scope = scope.superview;
            CLDFreeAvatarBadges(scope, 5);
        }
    } @catch (__unused NSException *e) {}
}

static void CLDShapeAvatar(UIView *host, UIView *inner, id uid) {
    gShapeUID = uid;
    CLDShapeAvatarEx(host, inner, NO);
    gShapeUID = nil;
}

static void CLDRelayout(UIView *v) {
    [v setNeedsLayout];   // every hooked avatar re-decides in its own layout pass
    for (UIView *sub in v.subviews) CLDRelayout(sub);
}

static void CLDReadSettings(void) {
    gEnabled = [CLDSettings.shared boolForKey:@"feature.avatarShape"];
    gShape   = [CLDSettings.shared integerForKey:@"avatar.shape"];
    gBorder  = NO;   // 2.1.4 (owner): the avatar outline is removed
    gBanners = NO;   // 18.12 (owner: «удали функцию баннера под форму аватара»): the profile banner is never cut to the shape
    gSpin    = [CLDSettings.shared boolForKey:@"avatar.spin"];
    CLDAngelWarm();   // 2.1.129: the glow's pictures ready before an avatar asks
    gFrame   = 0;    // 2.1.4: no self-picked frames any more — only the ones given on the server (gSocialFrames)
    @try { gSocialFrames = [CLDRegistry.shared anyFrames]; } @catch (__unused NSException *e) {}
    // A badge frame shows only while the badge is held: checked when drawn (CLDFrameKindForUID).
    double secs = [[CLDSettings.shared objectForKey:@"avatar.spinSpeed"] doubleValue];
    gSpinSecs = secs >= 1 && secs <= 30 ? secs : 8;
    unsigned hex = 0;
    NSString *h = [CLDSettings.shared objectForKey:@"avatar.borderColor"];
    if (![h isKindOfClass:NSString.class]) h = nil;
    if (h.length == 6 && [[NSScanner scannerWithString:h] scanHexInt:&hex])
        gBorderColor = [UIColor colorWithRed:((hex >> 16) & 0xFF) / 255.0 green:((hex >> 8) & 0xFF) / 255.0 blue:(hex & 0xFF) / 255.0 alpha:1];
    else gBorderColor = UIColor.blackColor;
}

void CLDAvatarRefresh(void) {
    BOOL e = gEnabled, b = gBorder, bn = gBanners, sp = gSpin, sf = gSocialFrames; NSInteger sh = gShape, fr = gFrame; UIColor *c = gBorderColor; double ss = gSpinSecs;
    CLDReadSettings();
    // 19.12 (owner: «рамка иногда другая отображается вместо той которая есть»): your own worn frame (avatar.frameID) and
    // the list of who holds which frame were not compared here, so a change left the old frame on every avatar shown.
    static NSString *lastFrames;
    id pick = [CLDSettings.shared objectForKey:@"avatar.frameID"];
    NSString *frames = [NSString stringWithFormat:@"%@#%@", [pick isKindOfClass:NSString.class] ? pick : @"",
                        [CLDRegistry.shared framesSignature] ?: @""];
    BOOL framesChanged = lastFrames && ![frames isEqualToString:lastFrames];
    lastFrames = frames;
    if (framesChanged) dispatch_async(dispatch_get_main_queue(), ^{ CLDDecoSweep(); });
    if (!framesChanged && e == gEnabled && sh == gShape && b == gBorder && bn == gBanners && [c isEqual:gBorderColor] && sp == gSpin && ss == gSpinSecs && fr == gFrame && sf == gSocialFrames) return;
    if (fr != gFrame) dispatch_async(dispatch_get_main_queue(), ^{
        CLDDecoSweep();   // off / another frame: old overlays go
        for (CALayer *r in gBRings.allObjects) [r removeFromSuperlayer];   // rings come back on the next layout
    });
    // Everything already shaped is re-shaped in place (on screen or not); visible avatars
    // also re-run their hooked layout, which covers ones that had no shape yet.
    dispatch_async(dispatch_get_main_queue(), ^{
        for (UIView *v in gTouched.allObjects) {
            BOOL masked = objc_getAssociatedObject(v, kMaskKey) != nil, stroked = objc_getAssociatedObject(v, kBorderKey) != nil;
            BOOL on = CLDActive() && (gBanners || !CLDInBanner(v));
            if (masked) CLDSetMask(v, on);
            if (stroked || (masked && [v isKindOfClass:UIImageView.class])) CLDSetBorder(v, on);
        }
        for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
            if (![s isKindOfClass:UIWindowScene.class]) continue;
            for (UIWindow *w in ((UIWindowScene *)s).windows) CLDRelayout(w);
        }
    });
}

void CLDAvatarInit(void) {
    CLDReadSettings();
    [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *x) {
        if (![CLDSettings.shared boolForKey:@"avatar.hideThoughts"]) CLDShowHiddenNotes();
    }];
    // The comment field rides up with the keyboard over the list: overlays look again (0.70).
    for (NSString *n in @[UIKeyboardDidShowNotification, UIKeyboardDidHideNotification, UIKeyboardDidChangeFrameNotification])
        [NSNotificationCenter.defaultCenter addObserverForName:n object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *x) {
            if (gFrame > 0 || gSocialFrames) CLDDecoSweep();
        }];
    // The server's frames (everyone's): every 90 s CLDSocial fetches me.json and says so; visible
    // avatars decide again when someone's frame changed.
    [NSNotificationCenter.defaultCenter addObserverForName:@"CLDSocialChanged" object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *x) {
        static NSString *lastSig;
        NSMutableArray *parts = [NSMutableArray array];
        id meAll = [CLDSettings.shared objectForKey:@"social.meCache"];
        if ([meAll isKindOfClass:NSDictionary.class])
            for (NSString *u in [[(NSDictionary *)meAll allKeys] sortedArrayUsingSelector:@selector(compare:)]) {
                id e = ((NSDictionary *)meAll)[u];
                id f = [e isKindOfClass:NSDictionary.class] ? e[@"frame"] : nil;
                if ([f respondsToSelector:@selector(integerValue)] && [f integerValue] > 0) [parts addObject:[NSString stringWithFormat:@"%@=%@", u, f]];
                // 19.12 (owner: «рамка иногда другая отображается вместо той которая есть»): the frame someone WEARS
                // (me.json «fr», CLDRegistry frameIDForUID) was not in this signature, so a changed pick never redrew the
                // avatars already shown: they kept the old frame (or the first one owned, drawn before the pick was known).
                id fr = [e isKindOfClass:NSDictionary.class] ? e[@"fr"] : nil;
                if ([fr isKindOfClass:NSString.class] && [fr length]) [parts addObject:[NSString stringWithFormat:@"%@:%@", u, fr]];
            }
        gSocialFrames = [CLDRegistry.shared anyFrames];   // 2.1.4: frames come from badges.json now
        [parts addObject:gSocialFrames ? @"frames" : @"none"];
        NSString *sig = [parts componentsJoinedByString:@","];
        if ([sig isEqualToString:lastSig ?: @""]) return;
        lastSig = sig;
        for (NSString *u in gUnlearned.keyEnumerator.allObjects) {   // 16.12: met before their frame was known
            id user = [gUnlearned objectForKey:u];
            if (user && CLDFrameKindForUID(u) > 0) CLDAvatarLearnUser(user, u);
        }
        CLDDecoSweep();
        for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
            if (![sc isKindOfClass:UIWindowScene.class]) continue;
            for (UIWindow *w in ((UIWindowScene *)sc).windows) CLDRelayout(w);
        }
    }];
    [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification
                                                    object:nil queue:nil
                                                usingBlock:^(__unused NSNotification *n) {
        CLDAvatarRefresh();
    }];
}

// 0.72 (owner: «функция скрытия «мыслей», которая включается при включении рамок»):
// avatar.hideThoughts — the thought bubble over the profile avatar (TTKThoughtBubbleBackgroundView,
// with its TTKThoughtContentView) is kept hidden; switching it off gives TikTok's state back.
static BOOL CLDHideThoughts(void) { return [CLDSettings.shared boolForKey:@"avatar.hideThoughts"]; }
static const void *kThoughtWasKey = &kThoughtWasKey;   // TikTok's own hidden state while we hide it
%hook TTKStoryNoteBubbleView
- (void)setHidden:(BOOL)hidden {
    %orig(CLDHideThoughts() ? YES : hidden);
}
- (void)didMoveToWindow {
    %orig;
    if (CLDHideThoughts() && ((UIView *)self).window) ((UIView *)self).hidden = YES;
}
%end

%hook TTKThoughtBubbleBackgroundView
- (void)setHidden:(BOOL)hidden {
    if (CLDHideThoughts()) {
        objc_setAssociatedObject(self, kThoughtWasKey, @(hidden), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        hidden = YES;
    }
    %orig(hidden);
}
- (void)didMoveToWindow {
    %orig;
    UIView *v = (UIView *)self;
    if (v.window && CLDHideThoughts() && !v.hidden) {
        objc_setAssociatedObject(self, kThoughtWasKey, @NO, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        v.hidden = YES;
    } else if (v.window && !CLDHideThoughts()) {
        NSNumber *was = objc_getAssociatedObject(self, kThoughtWasKey);
        if (was) { objc_setAssociatedObject(self, kThoughtWasKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); v.hidden = was.boolValue; }
    }
}
- (void)layoutSubviews {
    %orig;
    UIView *v = (UIView *)self;
    if (CLDHideThoughts() && !v.hidden) v.hidden = YES;
}
%end

// 0.69: overlays sit above the screen, so a list that scrolls moves its avatars' overlays itself.
%hook UIScrollView
- (void)setContentOffset:(CGPoint)offset {
    %orig;
    if (gFrame <= 0 && !gSocialFrames) return;
    NSHashTable *t = objc_getAssociatedObject(self, kScrollDecosKey);
    if (!t.count) return;
    @try { for (CLDFrameDeco *d in t.allObjects) CLDLayoutDeco(d); } @catch (__unused NSException *e) {}
}
%end

%hook TTKAvatarAvatarView
- (void)layoutSubviews {
    %orig;
    CLDShapeAvatar((UIView *)self, nil, CLDKV(CLDKV(self, @"props"), @"uid"));
}
// Reused for another user → new image; re-decide.
- (void)setImage:(UIImage *)image {
    %orig;
    CLDShapeAvatar((UIView *)self, nil, CLDKV(CLDKV(self, @"props"), @"uid"));
}
%end

%hook TTKCommentAvatarView
- (void)layoutSublayersOfLayer:(CALayer *)layer {
    %orig;
    if (layer == ((UIView *)self).layer) CLDShapeAvatar((UIView *)self, nil, nil);
}
- (void)setImage:(UIImage *)image {
    %orig;
    CLDShapeAvatar((UIView *)self, nil, nil);
}
%end

%hook AWEPlayInteractionUserAvatarView
- (void)layoutSubviews {
    %orig;
    UIView *inner = CLDKV(self, @"userAvatarView");
    CLDShapeAvatar((UIView *)self, [inner isKindOfClass:UIView.class] ? inner : nil,
                   CLDKV(CLDKV(CLDKV(self, @"model"), @"author"), @"userID"));
}
- (void)setModel:(id)model {
    %orig;
    [(UIView *)self setNeedsLayout];
}
%end

%hook AWEProfileShareAvatarHeaderView
- (void)layoutSubviews {
    %orig;
    UIView *inner = CLDKV(self, @"avatarView");
    CLDShapeAvatar((UIView *)self, [inner isKindOfClass:UIView.class] ? inner : nil,
                   CLDKV(CLDKV(self, @"user"), @"userID"));
}
%end

%hook GBLSocialAvatarView
- (void)layoutSubviews {
    %orig;
    UIView *inner = CLDKV(self, @"avatarImageView");
    CLDShapeAvatar((UIView *)self, [inner isKindOfClass:UIView.class] ? inner : nil, nil);
}
%end

// The online dot / badge appears later than the shaped avatar (presence loads after): free it then.
%hook TTKAvatarCommonBadgeView
- (void)layoutSubviews {
    %orig;
    @try { if (CLDActive() && !((UIView *)self).hidden) CLDFreeBadgeUp((UIView *)self); } @catch (__unused NSException *e) {}
}
- (void)setHidden:(BOOL)hidden {
    %orig;
    @try { if (CLDActive() && !hidden) CLDFreeBadgeUp((UIView *)self); } @catch (__unused NSException *e) {}
}
- (void)didMoveToWindow {
    %orig;
    @try { if (CLDActive() && ((UIView *)self).window) CLDFreeBadgeUp((UIView *)self); } @catch (__unused NSException *e) {}
}
%end

// 0.73 (owner's chat photo: the small avatars by the messages kept the circle): the message cell
// (AWEIMUserMessageCellView) draws its avatar in avatarContainerView (baseAvatarImageViewV0 /
// rectangularAvatarImageView / a TTKAvatar) — the container is shaped like any avatar.
%hook AWEIMUserMessageCellView
- (void)layoutSubviews {
    %orig;
    @try {
        UIView *c = CLDKV(self, @"avatarContainerView");
        if (![c isKindOfClass:UIView.class] || c.hidden || c.bounds.size.width < 16) return;
        if (!CLDHooksOn() && !objc_getAssociatedObject(c, kMaskKey)) return;
        CLDShapeAvatarEx(c, nil, NO);
    } @catch (__unused NSException *e) {}
}
%end

%hook AWEIMAvatarView
- (void)layoutSubviews {
    %orig;
    UIView *inner = CLDKV(self, @"imageView");
    CLDShapeAvatar((UIView *)self, [inner isKindOfClass:UIView.class] ? inner : nil,
                   CLDKV(CLDKV(self, @"model"), @"ttkAvatarUserID"));
}
%end

void CLDAvatarShapeHost(UIView *host, NSString *uid) {
    if (host) CLDShapeAvatar(host, nil, uid);
}

// 47.5.0 comments (Swift TikTokCommentImpl): the avatar wrapper carries the author uid.
%hook _TtC17TikTokCommentImpl23TTKCommentNewAvatarView
- (void)layoutSubviews {
    %orig;
    CLDShapeAvatar((UIView *)self, nil, CLDKV(self, @"userID"));
}
%end

// Everywhere else (comment input bar, replies, DMs, reposts, share sheets…): any image
// view whose loaded picture is the account's avatar (BDWebImage URL hash match) gets
// the shape. Decided when the image lands, re-applied when the view is resized.
static const void *kMineImgKey = &kMineImgKey;

// The «Отправить» sheet (owner 0.61: shapes / spin missing there): its recipient avatars are plain
// round image views loaded past the CDN check. A round-clipped square photo 36–90 pt inside a
// share / send / forward panel counts as an avatar — decided once per view (cheap). App icons
// (rounded squares) and glyph buttons (template / symbol images) never pass.
static const void *kShareCheckedKey = &kShareCheckedKey;
static const void *kShareAvatarKey = &kShareAvatarKey;   // a share-sheet recipient avatar
static BOOL CLDShareSheetAvatar(UIImageView *iv) {
    if (objc_getAssociatedObject(iv, kShareCheckedKey)) return objc_getAssociatedObject(iv, kShareAvatarKey) != nil;
    CGSize sz = iv.bounds.size;
    UIImage *img = iv.image;
    if (sz.width < 36 || sz.width > 90 || fabs(sz.width - sz.height) > 2 || !img || !iv.window) return NO;   // not decided yet
    objc_setAssociatedObject(iv, kShareCheckedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (img.renderingMode == UIImageRenderingModeAlwaysTemplate || img.isSymbolImage || img.size.width * img.scale < 40) return NO;
    BOOL round = NO;
    UIView *v = iv;
    for (int i = 0; v && i < 3 && !round; i++, v = v.superview) {
        CGFloat w = v.bounds.size.width;
        if (fabs(w - sz.width) > 6) break;
        round = (v.layer.cornerRadius >= w * 0.45 && (v.layer.masksToBounds || v.clipsToBounds)) || v.layer.mask != nil;
    }
    if (!round) return NO;
    BOOL share = NO;
    v = iv.superview;
    for (int i = 0; v && i < 14 && !share; i++, v = v.superview) {
        NSString *n = NSStringFromClass(v.class);
        share = [n containsString:@"Share"] || [n containsString:@"Transmit"] || [n containsString:@"Forward"] || [n containsString:@"SendTo"];
    }
    if (share) objc_setAssociatedObject(iv, kShareAvatarKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return share;
}

// 2.1.77 (owner's video: after a story in «Входящие» the avatar stays a square): TikTok gives the picture back to the story
// row's avatar without its address, and a picture with no address counted as «not an avatar» (the rule for stickers in
// comments) — the shape came off for good. Inside TikTok's own avatar views a picture without an address keeps the shape.
static BOOL CLDInAvatarHolder(UIView *v) {
    for (int i = 0; v && i < 6; i++, v = v.superview) {
        NSString *n = NSStringFromClass(v.class);
        if ([n containsString:@"Avatar"] || [n containsString:@"SkylightStory"]) return YES;
    }
    return NO;
}
// An avatar the mod shaped is in this picture's block: an ancestor holds the shape, or a picture beside it was shaped.
static BOOL CLDNearShaped(UIImageView *iv) {
    UIView *v = iv.superview;
    for (int up = 0; v && up < 4; up++, v = v.superview) {
        if (objc_getAssociatedObject(v, kMaskKey) || objc_getAssociatedObject(v, kMineImgKey)) return YES;
        if (up < 2) for (UIView *s in v.subviews)
            if (s != iv && [s isKindOfClass:UIImageView.class] && objc_getAssociatedObject(s, kMineImgKey)) return YES;
    }
    return NO;
}
%hook UIImageView
- (void)setImage:(UIImage *)image {
    %orig;
    if (!CLDHooksOn()) return;
    @try {
        UIImageView *iv = (UIImageView *)self;
        CGSize sz = iv.bounds.size;   // zero before first layout: decide by URL, layout applies it
        if (sz.width >= 1 && (sz.width < 16 || fabs(sz.width - sz.height) > 2)) return;   // avatars are square
        int avatar = CLDURLIsAvatar(iv);
        // 2.1.65: whose picture is being shown is decided now, from the address the loader is showing (see CLDFrameAtLoad)
        if (avatar == 1 && (gFrame > 0 || gSocialFrames)) CLDFrameAtLoad(iv, CLDImageURLOf(iv), nil);
        BOOL was = objc_getAssociatedObject(iv, kMineImgKey) != nil;
        // 2.1.54 (owner: «стикеры в комментах обрезаются под округлые маски иногда»): a reused picture that showed an avatar
        // and now shows something else (a sticker, whose address is not known yet or never is) kept the avatar's shape
        // until its address said otherwise. Any picture that is not an avatar's loses the shape at once.
        // 2.1.78 (owner: «не пофикшена квадратная аватарка после выхода с истории», «в профилях… квадратные аватарки иногда»):
        // a picture with no known address yet (0: the cached one TikTok puts back after a story, a placeholder) took the shape
        // off as well, and nothing gave it back. Inside an avatar's block the shape now stays whatever comes in.
        if (was && avatar != 1 && CLDInAvatarHolder(iv)) { if (image) CLDShapeAvatarEx(iv, nil, NO); return; }
        // 2.1.111 (owner, again: «не исправлена штука с квадратным аватаром после истории»): after a story TikTok can put a NEW
        // picture view into the avatar's block, with the cached picture and no address — the mod had never shaped it, so it
        // stayed a square where the block's own round clip was taken off for the shape. A picture without an address that
        // lands next to (or inside) an avatar the mod shaped takes the same shape.
        if (!was && avatar != 1 && image && CLDInAvatarHolder(iv) && CLDNearShaped(iv)) {
            objc_setAssociatedObject(iv, kMineImgKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            CLDShapeAvatarEx(iv, nil, NO);
            static int told;
            if (told++ < 3) CLDLog(@"avatar: shape put on a new picture in %@ (after a story)", NSStringFromClass(iv.superview.class));
            return;
        }
        if (was && avatar != 1) {
            objc_setAssociatedObject(iv, kMineImgKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            UIView *v = iv;
            for (int up = 0; v && up < 3; up++, v = v.superview)
                if (objc_getAssociatedObject(v, kMaskKey) && fabs(v.bounds.size.width - iv.bounds.size.width) < 3) CLDSetMask(v, NO);
            CLDSetBorder(iv, NO);
            return;
        }
        if (avatar == 1) {
            objc_setAssociatedObject(iv, kMineImgKey, avatar == 1 ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            CLDShapeAvatarEx(iv, nil, YES);
        }
    } @catch (__unused NSException *e) {}
}
- (void)didMoveToWindow {
    %orig;
    // 0.74: back in a window (comments reopened) — the frame it had comes back, after this layout pass.
    UIView *v = (UIView *)self;
    if (!v.window || (gFrame <= 0 && !gSocialFrames) || !objc_getAssociatedObject(v, kWantDecoKey) || objc_getAssociatedObject(v, kDecoKey)) return;
    __weak UIView *wv = v;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIView *s = wv;
        NSNumber *want = objc_getAssociatedObject(s, kWantDecoKey);
        if (!s.window || !want || objc_getAssociatedObject(s, kDecoKey)) return;
        @try { CLDPlaceDecoKind(s, [want respondsToSelector:@selector(integerValue)] ? want.integerValue : gFrame); } @catch (__unused NSException *e) {}
    });
}
- (void)layoutSubviews {
    %orig;
    if (!CLDHooksOn()) return;
    if (objc_getAssociatedObject(self, kMineImgKey)) { CLDShapeAvatarEx((UIView *)self, nil, YES); return; }
    @try { if (CLDShareSheetAvatar((UIImageView *)self)) CLDShapeAvatarEx((UIView *)self, nil, NO); } @catch (__unused NSException *e) {}
}
%end

// The comment input bar always shows the logged-in account: its avatar is the
// leftmost square picture in the bar.
%hook _TtC17TikTokCommentImpl19TTKCommentInputView
- (void)layoutSubviews {
    %orig;
    if (!CLDHooksOn()) return;
    @try {
        UIImageView *best = nil;
        NSMutableArray<UIView *> *level = [((UIView *)self).subviews mutableCopy];
        for (int d = 0; d < 5 && level.count; d++) {
            NSMutableArray *next = [NSMutableArray array];
            for (UIView *s in level) {
                if (s.hidden) continue;
                CGRect f = [s convertRect:s.bounds toView:(UIView *)self];
                BOOL square = f.size.width >= 20 && f.size.width <= 64 && fabs(f.size.width - f.size.height) < 2;
                if ([s isKindOfClass:UIImageView.class] && square && (!best || CGRectGetMinX(f) <
                        CGRectGetMinX([best convertRect:best.bounds toView:(UIView *)self]))) best = (UIImageView *)s;
                [next addObjectsFromArray:s.subviews];
            }
            level = next;
        }
        // Only a real avatar picture (by its URL): while typing TikTok puts its round video-reply
        // camera button there, and it took the avatar shape (owner 0.46, photo).
        if (best) CLDShapeAvatarEx(best, nil, YES);
    } @catch (__unused NSException *e) {}
}
%end

// «Изменить профиль»: the avatar cell and the grey camera overlay on top of it.
%hook TIKTOKProfileEditAvatarCell
- (void)layoutSubviews {
    %orig;
    CLDShapeAvatar((UIView *)self, nil, nil);
}
%end

%hook TIKTOKProfileAvatarEditView
- (void)layoutSubviews {
    %orig;
    UIView *bg = CLDKV(self, @"backgroundView");
    if ([bg isKindOfClass:UIView.class]) CLDSetMask(bg, CLDActive());
}
%end

// Story avatars (new-style profile header, lists, inbox stories).
%hook TTKStoryAvatarView
- (void)layoutSubviews {
    %orig;
    UIView *c = CLDKV(self, @"contentView");
    CLDShapeAvatar((UIView *)self, [c isKindOfClass:UIView.class] ? c : nil, nil);
}
// 0.88 (owner: «когда смахиваешь историю, аватарка на долю секунды становится квадратной»): the next
// story's avatar enters the window before its first layout pass, so for a frame TikTok's round clip is
// off (we clear it) and our shape mask is not placed yet → a bare square. Shaping it the moment it
// joins the window, and once more next runloop, closes that gap.
- (void)didMoveToWindow {
    %orig;
    if (!((UIView *)self).window) return;
    UIView *c = CLDKV(self, @"contentView");
    UIView *inner = [c isKindOfClass:UIView.class] ? c : nil;
    CLDShapeAvatar((UIView *)self, inner, nil);
    __weak UIView *ws = (UIView *)self, *wi = inner;
    dispatch_async(dispatch_get_main_queue(), ^{ UIView *s = ws; if (s.window) CLDShapeAvatar(s, wi, nil); });
}
%end

// Inbox / chats (TikTokIMImplSwift) build avatars through TTKAvatar, an NSObject that owns
// the picture view; its image and node setup can land without another layout pass of
// the picture, so the shape is applied when it renders and when its image arrives.
static void CLDShapeTTKAvatar(id avatar) {
    UIView *iv = CLDKV(avatar, @"avatarImageView");
    if (![iv isKindOfClass:UIView.class]) return;
    CLDShapeAvatar(iv, nil, nil);
    __weak UIView *w = iv;
    dispatch_async(dispatch_get_main_queue(), ^{ UIView *s = w; if (s) CLDShapeAvatar(s, nil, nil); });
}

%hook TTKAvatar
- (void)render {
    %orig;
    CLDShapeTTKAvatar(self);
}
- (void)refreshWithNodeType:(NSInteger)type {   // 2.1.77: a story turned «viewed» redraws the avatar's nodes
    %orig;
    @try { CLDShapeTTKAvatar(self); } @catch (__unused NSException *e) {}
}
- (void)imageDidLoadWithImage:(id)image error:(id)error {
    %orig;
    CLDShapeTTKAvatar(self);
}
%end

// 2.1.7: the inbox's story row (TTKInboxSkylightStoryCell) hands its avatar to TikTok's story transition and takes it
// back; on the way TikTok can drop the layer mask, and the picture showed as a bare square until the next layout. The
// shape goes back on at both ends of the transition and a few times while it settles.
// 2.1.77: the row's other avatar pictures too (the one TikTok shows after a story may not be TTKAvatar's own), and later
// passes: a story turns «viewed» a second or more after the way back, and the row is drawn again then.
static void CLDShapeLooseAvatars(UIView *root, int depth) {
    if (!root || depth < 0) return;
    for (UIView *v in root.subviews) {
        if ([v isKindOfClass:UIImageView.class] && ((UIImageView *)v).image && !v.hidden) {
            CGSize s = v.bounds.size;
            if (s.width >= 32 && s.width <= 96 && fabs(s.width - s.height) < 2) CLDShapeAvatarEx(v, nil, YES);
        }
        CLDShapeLooseAvatars(v, depth - 1);
    }
}
static void CLDReshapeSkylight(id cell) {
    id avatar = CLDKV(cell, @"avatar");
    if (!avatar) return;
    CLDShapeTTKAvatar(avatar);
    __weak id wa = avatar, wc = cell;
    for (NSNumber *t in @[@0.08, @0.2, @0.4, @0.7, @1.2, @2.0, @3.2]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(t.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            id a = wa; if (a) CLDShapeTTKAvatar(a);
            UIView *c = [wc isKindOfClass:UIView.class] ? wc : nil;
            if (c.window) @try { CLDShapeLooseAvatars(c, 6); } @catch (__unused NSException *e) {}
        });
    }
}

// 24.12 (Saved 337125: «сверху в историях рамки не видно»): whose story it is, told by the cell's own model.
static void CLDLearnSkylight(id model) {
    if (!model || !NSThread.isMainThread) return;
    @try {
        id user = CLDKV(model, @"user") ?: CLDKV(model, @"author") ?: CLDKV(CLDKV(model, @"aweme"), @"author");
        NSString *uid = user ? [CLDRegistry.shared uidFromUser:user] : nil;
        if (uid.length) CLDAvatarLearnUser(user, uid);
    } @catch (__unused NSException *e) {}
}
%hook TTKInboxSkylightStoryCell
- (void)setInboxModel:(id)model { CLDLearnSkylight(model); %orig; }
- (void)setModel:(id)model { CLDLearnSkylight(model); %orig; }
- (void)setTtk_isTransiting:(BOOL)on {
    %orig;
    @try { CLDReshapeSkylight(self); } @catch (__unused NSException *e) {}
}
- (void)didMoveToWindow {
    %orig;
    if (!((UIView *)self).window) return;
    @try { CLDReshapeSkylight(self); } @catch (__unused NSException *e) {}
}
%end

%hook TTKAvatarSocialAvatarView
- (void)layoutSubviews {
    %orig;
    CLDShapeAvatar((UIView *)self, nil, nil);
}
%end

#pragma mark - story upload ring in the avatar shape (2.1.5)

// Owner: «при загрузке истории круг истории не под форму аватара». While a story uploads TikTok draws its own ring
// around the avatar — TTKAvatarStoryRingAnimationView (the turning ring) and a TUXCircularProgressView (the progress)
// inside TTKStoryPublishProgressView or next to an avatar. Their circle paths (CAShapeLayers) are swapped for the avatar
// shape in the same square; the layers are marked, so TikTok setting a circle again later is shaped as it comes in.
// Strokes, colours and strokeEnd (the progress) stay TikTok's.
static BOOL CLDNearAvatar(UIView *v) {
    int n = 0;
    for (UIView *x = v.superview; x && n < 6; x = x.superview, n++) {
        NSString *c = NSStringFromClass(x.class);
        if ([c containsString:@"Avatar"] || [c containsString:@"StoryPublishProgress"]) return YES;
        for (UIView *s in x.subviews) if (s != v && CLDClassHas(s.class, @"Avatar")) return YES;
    }
    return NO;
}
static BOOL CLDIsCirclePath(CGPathRef p) {
    if (!p) return NO;
    CGRect b = CGPathGetBoundingBox(p);
    return b.size.width > 12 && fabs(b.size.width - b.size.height) < 1.5;
}
static void CLDShapeRingMask(CALayer *l) {
    // 2.1.72 (owner: «при загрузке истории круг истории не подстраивается под аватар»; TikTok 48: GBLAvatarRingAnimationView):
    // the new ring is a gradient layer cut by a circle in its MASK (AvatarRingGradientRingLayer.ringMask), not a sublayer
    CAShapeLayer *m = [l.mask isKindOfClass:CAShapeLayer.class] ? (CAShapeLayer *)l.mask : nil;
    if (!m || !CLDIsCirclePath(m.path)) return;
    m.name = m.name.length ? m.name : @"cld.uploadRing";
    if (![m.name isEqualToString:@"cld.uploadRing"]) return;
    m.path = CLDAvatarPath(CGPathGetBoundingBox(m.path)).CGPath;
}
static void CLDShapeRingLayers(CALayer *root, int depth) {
    CLDShapeRingMask(root);
    for (CALayer *l in root.sublayers) {
        CLDShapeRingMask(l);
        if ([l isKindOfClass:CAShapeLayer.class]) {
            CAShapeLayer *sl = (CAShapeLayer *)l;
            if (CLDIsCirclePath(sl.path)) {
                sl.name = sl.name.length ? sl.name : @"cld.uploadRing";
                if (![sl.name isEqualToString:@"cld.uploadRing"]) continue;
                CGRect b = CGPathGetBoundingBox(sl.path);
                sl.path = CLDAvatarPath(b).CGPath;
            }
        }
        if (depth > 0) CLDShapeRingLayers(l, depth - 1);
    }
}
static void CLDShapeUploadRing(UIView *v) {
    if (!gEnabled || gShape == 0 || !v.window) return;
    CGSize s = v.bounds.size;
    if (s.width < 24 || s.width > 260 || fabs(s.width - s.height) > 3) return;
    CLDShapeRingLayers(v.layer, 3);
}

%hook TTKAvatarStoryRingAnimationView
- (void)layoutSubviews {
    %orig;
    @try { CLDShapeUploadRing((UIView *)self); } @catch (__unused NSException *e) {}
}
%end

// 2.1.130 (owner, Saved 319243: «не подстраивается обводка трансляции под форму аватарки»): the LIVE ring is TikTok's
// breathing lamp (TTKAvatarLiveBreathLampRingView: a gradient seen through a round shape-layer mask) and, in places, a
// rotating dashed circle (IESLiveAvatarRotatingCircleView). Their round paths — the mask too, which is not a sublayer —
// take the avatar's shape, the same way the upload ring does; the setPath hook below keeps them shaped.
static void CLDShapeLiveMask(CALayer *l, int depth) {
    for (CALayer *x in @[l.mask ?: NSNull.null]) {
        if (![x isKindOfClass:CAShapeLayer.class]) continue;
        CAShapeLayer *sl = (CAShapeLayer *)x;
        if (sl.path && CLDIsCirclePath(sl.path) && (!sl.name.length || [sl.name isEqualToString:@"cld.uploadRing"])) {
            sl.name = @"cld.uploadRing";
            sl.path = CLDAvatarPath(CGPathGetBoundingBox(sl.path)).CGPath;
        }
    }
    if (depth > 0) for (CALayer *x in l.sublayers) CLDShapeLiveMask(x, depth - 1);
}
static void CLDShapeLiveRing(UIView *v) {
    if (!gEnabled || gShape == 0 || !v.window) return;
    CLDShapeUploadRing(v);
    CLDShapeLiveMask(v.layer, 3);
    id m = nil;
    @try { m = [v valueForKey:@"markClipLayerForAniamtion"]; } @catch (__unused NSException *e) {}
    if ([m isKindOfClass:CAShapeLayer.class]) {
        CAShapeLayer *sl = m;
        if (sl.path && CLDIsCirclePath(sl.path)) { sl.name = @"cld.uploadRing"; sl.path = CLDAvatarPath(CGPathGetBoundingBox(sl.path)).CGPath; }
    }
    static int told;
    if (told++ < 3) CLDLog(@"live ring: shaped (%@ %.0f pt)", NSStringFromClass(v.class), v.bounds.size.width);
}

%hook TTKAvatarLiveBreathLampRingView
- (void)layoutSubviews {
    %orig;
    @try { CLDShapeLiveRing((UIView *)self); } @catch (__unused NSException *e) {}
}
%end

%hook IESLiveAvatarRotatingCircleView
- (void)layoutSubviews {
    %orig;
    @try { CLDShapeLiveRing((UIView *)self); } @catch (__unused NSException *e) {}
}
%end

%group GBLRing
%hook _TtC13GBLFoundation26GBLAvatarRingAnimationView
- (void)layoutSubviews {
    %orig;
    @try {
        CLDShapeUploadRing((UIView *)self);
        UIView *pic = nil;
        for (UIView *x in ((UIView *)self).subviews) if ([x isKindOfClass:UIImageView.class]) { pic = x; break; }
        if (pic && gEnabled && gShape != 0) CLDSetMask(pic, YES);
    } @catch (__unused NSException *e) {}
}
%end
%end

%hook TUXCircularProgressView
- (void)layoutSubviews {
    %orig;
    @try { if (CLDNearAvatar((UIView *)self)) CLDShapeUploadRing((UIView *)self); } @catch (__unused NSException *e) {}
}
%end

%hook CAShapeLayer
- (void)setPath:(CGPathRef)path {
    if (gEnabled && gShape != 0 && [((CAShapeLayer *)self).name isEqualToString:@"cld.uploadRing"] && CLDIsCirclePath(path)) {
        %orig(CLDAvatarPath(CGPathGetBoundingBox(path)).CGPath);
        return;
    }
    %orig;
}
%end

#pragma mark - story ring in the avatar shape

// TikTok's story rings are circles, drawn by several views: TTKAvatarRingView
// (commonColorBorder / backgroundColorBorder) in lists and the inbox, TTKStoryBorderView
// (AWEGradientBorderView + TTKStoryGradientBorderView) on the feed's side bar (UI dump
// 47.5.0). With a non-circle avatar shape, each such ring view is blanked out with an empty
// mask (its own mask / sublayers / border untouched underneath, so it comes back exactly
// on "circle") and ONE ring is drawn beside it: a gradient stroke along the avatar shape,
// in TikTok's own colours and width, following the ring view's frame and alpha.
static const void *kRingColorsKey = &kRingColorsKey;   // CGColors TikTok gave this border (ring view path)
static const void *kRingWidthKey = &kRingWidthKey;
static const void *kRingLayerKey = &kRingLayerKey;     // our gradient stroke (a sibling layer)
static const void *kRingBlankKey = &kRingBlankKey;     // our empty mask
static const void *kRingSavedKey = &kRingSavedKey;     // TikTok's mask before ours (NSNull = none)
static const void *kRingOrigKey = &kRingOrigKey;       // TikTok's own ring colours, before the accent tint

// UIColors / CGColors → CGColors (nil when none).
static NSArray *CLDCGColors(id colors) {
    NSMutableArray *cg = [NSMutableArray array];
    for (id c in [colors isKindOfClass:NSArray.class] ? colors : @[]) {
        if ([c isKindOfClass:UIColor.class]) [cg addObject:(__bridge id)((UIColor *)c).CGColor];
        else if (c && CFGetTypeID((__bridge CFTypeRef)c) == CGColorGetTypeID()) [cg addObject:c];
    }
    return cg.count ? cg : nil;
}

// TikTok's ring colours as drawn: AWEGradientBorderView / TTKStoryGradientBorderView paint
// their `colors` in drawRect (no layer to read — 0.11 found nothing there and left the
// circle), else a gradient layer's colours, a stroke, a border, a fill.
static NSArray *CLDRingColorsOf(UIView *border) {
    NSArray *stored = objc_getAssociatedObject(border, kRingColorsKey);
    if (stored.count) return stored;
    if ([border respondsToSelector:@selector(colors)]) {
        NSArray *own = CLDCGColors(((id (*)(id, SEL))objc_msgSend)(border, @selector(colors)));
        if (own) return own;
    }
    NSMutableArray<CALayer *> *level = [NSMutableArray arrayWithObject:border.layer];
    for (int d = 0; d < 4 && level.count; d++) {
        NSMutableArray *next = [NSMutableArray array];
        for (CALayer *l in level) {
            if ([l isKindOfClass:CAGradientLayer.class] && ((CAGradientLayer *)l).colors.count) return ((CAGradientLayer *)l).colors;
            if ([l isKindOfClass:CAShapeLayer.class] && ((CAShapeLayer *)l).strokeColor) return @[ (__bridge id)((CAShapeLayer *)l).strokeColor ];
            if (l.borderWidth > 0 && l.borderColor) return @[ (__bridge id)l.borderColor ];
            [next addObjectsFromArray:l.sublayers ?: @[]];
        }
        level = next;
    }
    CGColorRef bg = border.layer.backgroundColor;   // a clear fill would draw an invisible ring
    return bg && CGColorGetAlpha(bg) > 0.05 ? @[ (__bridge id)bg ] : nil;
}

static CGFloat CLDRingWidthOf(UIView *border) {
    CGFloat w = [objc_getAssociatedObject(border, kRingWidthKey) doubleValue];
    if (w > 0) return w;
    if ([border respondsToSelector:@selector(borderWidth)]) {
        w = ((CGFloat (*)(id, SEL))objc_msgSend)(border, @selector(borderWidth));
        if (w > 0 && w < border.bounds.size.width / 3) return w;
    }
    if (border.layer.borderWidth > 0) return border.layer.borderWidth;
    for (CALayer *l in border.layer.sublayers) {
        if ([l isKindOfClass:CAShapeLayer.class] && ((CAShapeLayer *)l).lineWidth > 0) return ((CAShapeLayer *)l).lineWidth;
        if ([l.mask isKindOfClass:CAShapeLayer.class] && ((CAShapeLayer *)l.mask).lineWidth > 0) return ((CAShapeLayer *)l.mask).lineWidth;
    }
    return MAX(2, round(border.bounds.size.width * 0.045 * 2) / 2);
}

// On a blanked border's layer: our empty mask, kept there while it is wanted. TikTok
// re-masks TTKStoryGradientBorderView itself when a story turns "viewed" (owner's dumps
// 0.13, profile + inbox stories: the grey circle unmasked next to our shaped ring) — the
// new mask is taken as TikTok's own (restored on "circle"), ours stays on.
static const void *kWantBlankKey = &kWantBlankKey;

%hook CALayer
- (void)setMask:(CALayer *)mask {
    // 2.1.43 (owner: «когда выходишь из истории во вкладке «Входящие», на секунду форма аватара квадратная»): TikTok's story
    // transitions take the masks off the avatars they fly; with our shape (TikTok's round clip off) the picture was a
    // bare square until its next layout. Our shape is not taken off by anyone but us: a nil mask on an avatar wearing it
    // puts the shape back, fitted to the picture's size now.
    if (!mask) {
        id d = self.delegate;
        CAShapeLayer *ours = [d isKindOfClass:UIView.class] ? objc_getAssociatedObject(d, kMaskKey) : nil;
        if (ours && CLDActive() && gShape != 0) {
            CGRect b = self.bounds;
            if (b.size.width >= 4 && b.size.height >= 4 && !CGRectEqualToRect(ours.frame, b)) {
                [CATransaction begin];
                [CATransaction setDisableActions:YES];
                ours.frame = b;
                ours.path = CLDAvatarPath(b).CGPath;
                [CATransaction commit];
            }
            mask = ours;
        }
    }
    CALayer *blank = objc_getAssociatedObject(self, kWantBlankKey);
    if (blank && mask != blank) {
        UIView *owner = [self.delegate isKindOfClass:UIView.class] ? (UIView *)self.delegate : nil;
        if (owner) objc_setAssociatedObject(owner, kRingSavedKey, mask ?: NSNull.null, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        mask = blank;
    }
    %orig(mask);
}
%end

// Blank one TikTok border view (empty mask), remembering its own mask so "circle" restores it.
static void CLDBlankBorder(UIView *border, BOOL blankOn) {
    CALayer *blank = objc_getAssociatedObject(border, kRingBlankKey);
    if (!blankOn) {
        objc_setAssociatedObject(border.layer, kWantBlankKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (blank && border.layer.mask == blank) {
            id saved = objc_getAssociatedObject(border, kRingSavedKey);
            border.layer.mask = saved == NSNull.null ? nil : saved;
        }
        objc_setAssociatedObject(border, kRingSavedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    if (!blank) {
        blank = [CALayer layer];   // no contents: everything under it is masked out
        blank.name = @"cld.blank";
        objc_setAssociatedObject(border, kRingBlankKey, blank, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (border.layer.mask != blank) {
        objc_setAssociatedObject(border, kRingSavedKey, border.layer.mask ?: NSNull.null, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        border.layer.mask = blank;
    }
    objc_setAssociatedObject(border.layer, kWantBlankKey, blank, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

// Every ring border view under a story-ring container: the gradient border views
// (AWEGradientBorderView, TTKStoryGradientBorderView, feed + skylight), and the plain-UIView
// commonColorBorder / any view we were handed ring colours for (lists / followers).
static NSArray<UIView *> *CLDRingBorders(UIView *container) {
    NSMutableArray<UIView *> *out = [NSMutableArray array];
    for (UIView *v in container.subviews)
        if (CLDClassHas(v.class, @"GradientBorderView") || objc_getAssociatedObject(v, kRingColorsKey))
            [out addObject:v];
    return out;
}

// The feed / comment story ring container of a user who still has stories (all watched when
// TikTok hides both ring views): TTKStoryBorderView → TTKStoryAvatarView.user →
// userAllStoryMetadata.storyLiteMetaData (the user's live stories).
// Users whose story ring was seen in colour lately (uid → time): a story lives 24 h, so a
// ring TikTok hides within that time is a WATCHED story, not "no story" — by account, not
// by guess about TikTok's state enum.
static id CLDStoryUser(UIView *container) {
    static Class borderCls, avatarCls;
    if (!borderCls) borderCls = NSClassFromString(@"TTKStoryBorderView");
    if (!avatarCls) avatarCls = NSClassFromString(@"TTKStoryAvatarView");
    if (!borderCls || ![container isKindOfClass:borderCls] || ![container.superview isKindOfClass:avatarCls]) return nil;
    return CLDKV(container.superview, @"user");
}

static __attribute__((unused)) NSString *CLDStoryUID(id user) {
    id uid = CLDKV(user, @"userID");
    return [uid isKindOfClass:NSString.class] && [(NSString *)uid length] ? uid : nil;
}

// Stories the owner really opened (uid → time, 24 h, persisted as "story.watched"), fed by
// +[TTKStoryNetworkService reportStoryViewedWithStoryID:uid:…] (CLDGhostHook). 0.22–0.26 took
// "a colour ring we saw, now hidden" for watched — but TikTok flashes a colour ring on every
// feed author for ~1 s while a cell loads (report 0.26: four "акцент" in one millisecond,
// hidden a second later), so nearly everyone got a grey ring.
static NSMutableDictionary<NSString *, NSNumber *> *gStoryWatched;

static NSUserDefaults *CLDStoryStore(void) {
    return [[NSUserDefaults alloc] initWithSuiteName:@"com.claudetok.ios.settings"];   // no change notification
}

static void CLDLoadWatched(void) {
    if (gStoryWatched) return;
    gStoryWatched = [NSMutableDictionary dictionary];
    NSUserDefaults *db = CLDStoryStore();
    [db removeObjectForKey:@"story.seen"];   // 0.22–0.26 list, polluted by the loading flash
    NSDictionary *saved = [db objectForKey:@"story.watched"];
    double now = CFAbsoluteTimeGetCurrent();
    if ([saved isKindOfClass:NSDictionary.class])
        for (NSString *k in saved) if (now - [saved[k] doubleValue] < 24 * 3600) gStoryWatched[k] = saved[k];
}

static void CLDRefreshStoryRings(void);

void CLDStoryNoteWatched(id uidObj) {
    NSString *uid = [uidObj isKindOfClass:NSString.class] ? uidObj : [uidObj respondsToSelector:@selector(stringValue)] ? [uidObj stringValue] : nil;
    if (!uid.length) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        BOOL me = [uid isEqualToString:[CLDRegistry.shared currentUID] ?: @""];
        static int logged;
        if (logged++ < 6) CLDLog(@"story ring: story viewed, uid %@%@", uid, me ? @" (это ты — не автор, пропуск)" : @"");
        if (me) return;
        CLDLoadWatched();
        gStoryWatched[uid] = @(CFAbsoluteTimeGetCurrent());
        [CLDStoryStore() setObject:[gStoryWatched copy] forKey:@"story.watched"];
        CLDRefreshStoryRings();
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ CLDRefreshStoryRings(); });
    });
}

static __attribute__((unused)) BOOL CLDStoryWasWatched(NSString *uid) {
    if (!uid) return NO;
    CLDLoadWatched();
    double t = [gStoryWatched[uid] doubleValue];
    return t > 0 && CFAbsoluteTimeGetCurrent() - t < 24 * 3600;
}

static void CLDShapeContainerRing(UIView *container);

// Would TikTok's own mask let this border view show anything? (owner 0.22: comment / feed
// border views of users WITHOUT stories are visible, unhidden, with colours — and stock draws
// nothing there, so TikTok cuts the ring with its mask.) The mask TikTok set (ours replaced it,
// it is kept in kRingSavedKey) is rendered small and checked for any opaque pixel.
// -1: no mask of TikTok's (nothing to tell), 0: masked away, 1: shows.
static __attribute__((unused)) int CLDStockMaskShows(UIView *b) {
    CALayer *m = b.layer.mask;
    CALayer *blank = objc_getAssociatedObject(b, kRingBlankKey);
    if (blank && m == blank) { id saved = objc_getAssociatedObject(b, kRingSavedKey); m = saved == NSNull.null ? nil : saved; }
    if (![m isKindOfClass:CALayer.class]) return -1;
    if (m.hidden || m.opacity < 0.01) return 0;
    CGSize sz = b.bounds.size;
    if (sz.width < 2 || sz.height < 2) return 0;
    CGFloat k = MIN(1.0, 40.0 / MAX(sz.width, sz.height));
    size_t w = (size_t)ceil(sz.width * k), h = (size_t)ceil(sz.height * k);
    uint8_t *px = calloc(w * h, 1);
    if (!px) return -1;
    CGContextRef ctx = CGBitmapContextCreate(px, w, h, 8, w, NULL, (CGBitmapInfo)kCGImageAlphaOnly);
    int shows = -1;
    if (ctx) {
        CGContextTranslateCTM(ctx, 0, h);   // UIKit orientation; irrelevant for "any pixel" but keeps it sane
        CGContextScaleCTM(ctx, k, -k);
        CGContextTranslateCTM(ctx, m.frame.origin.x, m.frame.origin.y);
        [m renderInContext:ctx];
        shows = 0;
        for (size_t i = 0; i < w * h; i++) if (px[i] > 40) { shows = 1; break; }
        CGContextRelease(ctx);
    }
    free(px);
    return shows;
}

// The user a ring belongs to, for any ring container: the feed / comment TTKStoryAvatarView,
// else a user model held by the container or a view above it (lists, the inbox row's chat).
static __attribute__((unused)) id CLDRingUser(UIView *container) {
    id u = CLDStoryUser(container);
    if (u) return u;
    UIView *v = container;
    for (int up = 0; v && up < 8; up++, v = v.superview) {
        for (NSString *k in @[@"user", @"userModel", @"author", @"model", @"chat"]) {
            id o = CLDKV(v, k);
            if ([k isEqualToString:@"chat"] || [k isEqualToString:@"model"]) { id inner = CLDKV(o, @"peerUser") ?: CLDKV(o, @"user") ?: CLDKV(o, @"author"); if (inner) o = inner; }
            if (o && [o respondsToSelector:NSSelectorFromString(@"storyState")]) return o;
        }
    }
    return nil;
}

// AWEUserModel.storyState — TikTok's own answer (owner 0.20: rings on users with no story, as
// colours / visibility of the ring views did not tell "none" from "watched"). -1: unknown.
// 0 = no story; any other value = has stories (which one is watched is told by TikTok showing
// its colour ring). VERIFY ON DEVICE: the values, logged below.
static __attribute__((unused)) NSInteger CLDStoryStateOf(id user) {
    if (!user || ![user respondsToSelector:NSSelectorFromString(@"storyState")]) return -1;
    id v = CLDKV(user, @"storyState");
    return [v respondsToSelector:@selector(integerValue)] ? [v integerValue] : -1;
}

// A ring someone can see: at least one colour at 40 % opacity. Report 0.25: comment avatars
// carry a faint outline in 000000/0.17 for EVERY user — 0.20–0.24 took it for a watched
// story's grey ring and drew grey around everyone.
static __attribute__((unused)) BOOL CLDColorsVisible(NSArray *cgColors) {
    for (id c in cgColors) if (CFGetTypeID((__bridge CFTypeRef)c) == CGColorGetTypeID() && CGColorGetAlpha((__bridge CGColorRef)c) >= 0.4) return YES;
    return NO;
}

// TikTok paints a watched story's ring grey (profile, inbox) and an unwatched one in colour.
static BOOL CLDColorsAreGrey(NSArray *cgColors) {
    for (id c in cgColors) {
        CGFloat h = 0, sat = 0, b = 0, a = 0;
        if ([[UIColor colorWithCGColor:(__bridge CGColorRef)c] getHue:&h saturation:&sat brightness:&b alpha:&a] && sat > 0.18 && a > 0.05) return NO;
    }
    return YES;
}

// One ring for a whole container: EVERY TikTok border view inside is blanked (so none is
// left as a circle — the 0.12 double-ring), and a single gradient stroke in the avatar
// shape is kept on the container, in the colours and width of whichever border is the live
// ring (visible + has colours). 0.12 drew/erased each border on its own, so one lacking
// readable colours stayed a circle next to the shaped one.
static void CLDShapeContainerRing(UIView *container) {
    if (![container isKindOfClass:UIView.class]) return;
    NSArray<UIView *> *borders = CLDRingBorders(container);
    if (!borders.count) return;
    CAGradientLayer *g = objc_getAssociatedObject(container, kRingLayerKey);
    CGSize sz = container.bounds.size;
    // The live ring: a visible border with colours (prefer the last — the gradient draws over
    // the pure-colour one); fall back to any border with colours.
    // Only with a shape picked (owner, 0.20): every stock ring is replaced by ours, accent for an
    // unwatched story, grey for a watched one; on "circle" TikTok's own rings stay untouched.
    UIView *lead = nil;
    NSArray *cols = nil;
    BOOL usable = gEnabled && gShape != 0 && sz.width > 8 && sz.width < 240 && fabs(sz.width - sz.height) < 2 && container.superview;

    // Trust TikTok's own ring visibility (owner 0.27, five layer dumps). A story ring is showing
    // exactly when TikTok keeps a gradient-border VIEW not hidden and is drawing in it (it has
    // ring colours, or its layer has contents / a border); no story → TikTok hides the border.
    // 0.19–0.27 instead guessed from storyState, a 1.2 s flash timer, a 24 h "watched" list and
    // by sampling TikTok's mask — each guess hid real rings (profile / chat / repost / scroll in
    // the five dumps) or drew phantom grey. The shape now only re-strokes what TikTok itself
    // shows, in the avatar's shape: an unviewed (coloured) border in the accent, a viewed (grey)
    // one in grey. The stock border is blanked ONLY when our own ring replaces it.
    BOOL anyRing = NO, anyColour = NO;
    if (usable) {
        for (UIView *b in borders) {
            if (b.hidden || b.alpha < 0.5) continue;
            NSArray *orig = objc_getAssociatedObject(b, kRingOrigKey);
            NSArray *src = orig.count ? orig : CLDRingColorsOf(b);
            BOOL draws = src.count > 0 || b.layer.contents != nil || b.layer.borderWidth > 0.1;
            if (!draws) continue;                       // a border view TikTok is not drawing in
            lead = b;
            anyRing = YES;
            if (src.count && !CLDColorsAreGrey(src)) anyColour = YES;
        }
    }
    // Feed / comments: once you watch a story TikTok hides BOTH border views (owner 0.28: "the
    // ring disappears instead of turning grey"). A hidden ring of an author whose story you
    // opened within 24 h (the view event, CLDStoryNoteWatched) is drawn grey. Nobody else's:
    // the 0.22–0.26 phantoms came from guessing "watched" without a real view.
    static Class borderCls;
    if (!borderCls) borderCls = NSClassFromString(@"TTKStoryBorderView");
    if (usable && !anyRing && borderCls && [container isKindOfClass:borderCls] &&
        CLDStoryWasWatched(CLDStoryUID(CLDStoryUser(container)))) {
        anyRing = YES;   // grey, no stock lead
    }
    BOOL colour = anyRing && anyColour;     // unviewed story → accent-tone ring
    BOOL watched = anyRing && !anyColour;   // a visible but grey / plain ring, or a story you opened → grey
    if (usable) {
        // Separate budgets: in 0.32 the feed used up all 40 lines and the inbox logged nothing.
        static int loggedFeed, loggedList;
        BOOL feed = [container isKindOfClass:NSClassFromString(@"TTKStoryBorderView")];
        int *logged = feed ? &loggedFeed : &loggedList;
        if (anyRing && *logged < 20) {
            (*logged)++;
            CLDLog(@"story ring: %@ ring=%d colour=%d → %@", feed ? @"feed" : @"list",
                   anyRing, anyColour, watched ? @"серое" : colour ? @"акцент" : @"нет");
        }
    }
    if (watched) {
        id grey = (__bridge id)[UIColor colorWithWhite:0.62 alpha:0.9].CGColor;
        cols = @[ grey, grey ];
    } else if (colour) {
        UIColor *acc = CLDTheme.shared.accentBright;
        CGFloat h = 0, sat = 0, br = 0, a = 1;
        [acc getHue:&h saturation:&sat brightness:&br alpha:&a];
        UIColor *acc2 = [UIColor colorWithHue:fmod(h + 0.08, 1.0) saturation:sat brightness:MIN(1, br * 1.1) alpha:a];
        cols = @[ (__bridge id)acc.CGColor, (__bridge id)acc2.CGColor ];
    }
    BOOL on = anyRing && cols.count > 0;
    // 0.84 (owner's photo 7: a grey ring across the whole video): TikTok blows the story avatar up
    // into the story while opening it, and the ring followed that container. No ring on anything
    // bigger than an avatar.
    if (sz.width > 170 || sz.height > 170 || [container convertRect:container.bounds toView:nil].size.width > 170) on = NO;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    for (UIView *b in borders) CLDBlankBorder(b, on);
    if (!on) {
        [g removeFromSuperlayer];
        objc_setAssociatedObject(container, kRingLayerKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [CATransaction commit];
        return;
    }
    if (!g) {
        g = [CAGradientLayer layer];
        g.name = @"cld.ring";
        g.startPoint = CGPointMake(0, 0);
        g.endPoint = CGPointMake(1, 1);
        CAShapeLayer *m = [CAShapeLayer layer];
        m.fillColor = UIColor.clearColor.CGColor;
        m.strokeColor = UIColor.blackColor.CGColor;
        g.mask = m;
        objc_setAssociatedObject(container, kRingLayerKey, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [container.layer addSublayer:g];   // (re)attach on top of the now-blank border views
    CGFloat wdt = 0;
    if (watched && !lead) wdt = [CLDKV(container, @"inactiveBorderWidth") doubleValue] ?: [CLDKV(container, @"borderWidth") doubleValue];
    if (wdt <= 0 || wdt > sz.width / 4) wdt = lead ? CLDRingWidthOf(lead) : MAX(1.5, round(sz.width * 0.03 * 2) / 2);
    // Where TikTok actually draws its ring (0.42, owner's photo 11: on the own profile the ring
    // container is bigger than the avatar and the ring, drawn over the container's bounds, came
    // out oversized and off to the top-left). The live border's own rect, when it is a square.
    CGRect rf = container.bounds;
    if (lead) {
        CGRect lr = [lead convertRect:lead.bounds toView:container];
        if (lr.size.width > 8 && fabs(lr.size.width - lr.size.height) < 2) rf = lr;
    }
    if (wdt > rf.size.width / 4) wdt = MAX(1.5, round(rf.size.width * 0.03 * 2) / 2);
    // 0.55 (owner's photo, feed side bar): the ring came out huge — the width read from TikTok's
    // border view (its ring plus the gap, up to a third of the avatar) was taken as the stroke.
    // A story ring is thin: at most 6 % of the avatar, never under 1.5 pt.
    wdt = MIN(wdt, MAX(1.5, round(rf.size.width * 0.06 * 2) / 2));
    g.frame = rf;
    g.opacity = lead ? lead.alpha : 1;
    g.colors = cols.count == 1 ? @[cols[0], cols[0]] : cols;
    CAShapeLayer *m = (CAShapeLayer *)g.mask;
    m.frame = g.bounds;
    m.lineWidth = wdt;
    CGRect ringRect = CGRectInset(CGRectMake(0, 0, rf.size.width, rf.size.height), wdt / 2, wdt / 2);
    m.path = (gEnabled && gShape != 0 ? CLDAvatarPath(ringRect) : [UIBezierPath bezierPathWithOvalInRect:ringRect]).CGPath;
    [CATransaction commit];
    CLDSpinOn(m, g);   // the ring's mask: on the ring layer's clock (TikTok shifts its ring view's time)
    CLDTouch(container);
    // The ring is wider than the picture: no shape mask of ours on a view above may cut it
    // (a stale one from a reused row's earlier layout, see CLDShapeAvatarEx).
    UIView *up = container.superview;
    for (int i = 0; up && i < 4; i++, up = up.superview) {
        if (!objc_getAssociatedObject(up, kMaskKey)) continue;
        CGRect r = [container convertRect:container.bounds toView:up];
        if (!CGRectContainsRect(CGRectInset(up.bounds, -0.5, -0.5), r)) {
            CLDSetMask(up, NO);
            static int logged;
            if (logged++ < 6) CLDLog(@"story ring: removed a stale shape mask above the ring (%@ %.0fx%.0f)",
                                     NSStringFromClass(up.class), up.bounds.size.width, up.bounds.size.height);
        }
    }
}

// Every feed / comment story ring on screen re-decides (after a story view).
static void CLDRefreshStoryRings(void) {
    Class borderCls = NSClassFromString(@"TTKStoryBorderView");
    if (!borderCls) return;
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
        if (![sc isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)sc).windows) {
            NSMutableArray<UIView *> *level = [NSMutableArray arrayWithObject:w];
            for (int d = 0; d < 40 && level.count; d++) {
                NSMutableArray *next = [NSMutableArray array];
                for (UIView *v in level) {
                    if ([v isKindOfClass:borderCls]) { @try { CLDShapeContainerRing(v); } @catch (__unused NSException *e) {} continue; }
                    if (!v.hidden) [next addObjectsFromArray:v.subviews];
                }
                level = next;
            }
        }
    }
}

// A border view asks its container to re-shape (colours / visibility just changed).
static void CLDShapeRingBorder(UIView *borderOrContainer) {
    if (![borderOrContainer isKindOfClass:UIView.class]) return;
    UIView *container = CLDRingBorders(borderOrContainer).count ? borderOrContainer : borderOrContainer.superview;
    if (container) CLDShapeContainerRing(container);
}


void CLDRingNoteOriginal(UIView *border, NSArray *colors) {
    if ([border isKindOfClass:UIView.class]) objc_setAssociatedObject(border, kRingOrigKey, CLDCGColors(colors), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

void CLDRingNoteColors(UIView *border, NSArray *colors) {
    if (![border isKindOfClass:UIView.class]) return;
    objc_setAssociatedObject(border, kRingColorsKey, CLDCGColors(colors), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    @try { if (border.superview) CLDShapeContainerRing(border.superview); } @catch (__unused NSException *e) {}
}

%hook TTKAvatarRingView
- (void)setHidden:(BOOL)hidden {
    %orig;
    if (hidden) return;
    @try { CLDShapeContainerRing((UIView *)self); } @catch (__unused NSException *e) {}
}
- (void)didMoveToWindow {
    %orig;
    @try { if (((UIView *)self).window) CLDShapeContainerRing((UIView *)self); } @catch (__unused NSException *e) {}
}
- (void)setBorderWidth:(CGFloat)w forBorderView:(id)view {
    %orig;
    if ([view isKindOfClass:UIView.class]) objc_setAssociatedObject(view, kRingWidthKey, @(w), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
- (void)layoutSubviews {
    %orig;
    @try {
        // Lists / inbox use commonColorBorder + backgroundColorBorder; the skylight stories
        // put the gradient border views directly on the ring view — both are this container.
        CLDShapeContainerRing((UIView *)self);
        for (NSString *k in @[@"commonColorBorder", @"backgroundColorBorder"]) CLDShapeRingBorder(CLDKV(self, k));
    } @catch (__unused NSException *e) {}
}
%end

// The feed side bar's story ring.
// Story state changed (watched, new story): the ring is re-decided, grey ring included.
%hook TTKStoryAvatarView
- (void)p_refreshUIForStateChange {
    %orig;
    @try { CLDShapeContainerRing(CLDKV(self, @"border")); } @catch (__unused NSException *e) {}
}
%end

%hook TTKStoryBorderView
- (void)layoutSubviews {
    %orig;
    @try { CLDShapeContainerRing((UIView *)self); } @catch (__unused NSException *e) {}
}
%end

// A ring view of a story avatar (feed side bar, inbox, lists), not some other gradient frame.
static BOOL CLDIsStoryRing(UIView *v) {
    static Class storyBorder, avatarRing;
    if (!storyBorder) storyBorder = NSClassFromString(@"TTKStoryBorderView");
    if (!avatarRing) avatarRing = NSClassFromString(@"TTKAvatarRingView");
    UIView *s = v.superview;
    return objc_getAssociatedObject(s, kRingLayerKey) || (storyBorder && [s isKindOfClass:storyBorder]) ||
           (avatarRing && [s isKindOfClass:avatarRing]);
}

// Its gradient views re-colour / show / hide on their own (viewed state, loading). The
// colours arrive through -setColors: with no layout pass after it (the stored stale ones
// are dropped then), so each of these re-draws our ring.
%hook AWEGradientBorderView
- (void)layoutSubviews {
    %orig;
    @try { if (CLDIsStoryRing((UIView *)self)) CLDShapeRingBorder((UIView *)self); } @catch (__unused NSException *e) {}
}
- (void)setHidden:(BOOL)hidden {
    %orig;
    @try { if (objc_getAssociatedObject(self, kRingLayerKey) || (hidden == NO && CLDIsStoryRing((UIView *)self))) CLDShapeRingBorder((UIView *)self); } @catch (__unused NSException *e) {}
}
- (void)setColors:(NSArray *)colors {
    %orig;
    @try {
        objc_setAssociatedObject(self, kRingColorsKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (CLDIsStoryRing((UIView *)self)) CLDShapeRingBorder((UIView *)self);
    } @catch (__unused NSException *e) {}
}
%end

// The story gradient (unwatched: colourful, watched: grey) — the circle 0.11 left standing
// beside the shaped ring in the inbox, and the only ring of the feed's side bar.
%hook TTKStoryGradientBorderView
- (void)layoutSubviews {
    %orig;
    @try { CLDShapeRingBorder((UIView *)self); } @catch (__unused NSException *e) {}
}
- (void)setHidden:(BOOL)hidden {
    %orig;
    @try { CLDShapeRingBorder((UIView *)self); } @catch (__unused NSException *e) {}
}
- (void)setColors:(NSArray *)colors {
    %orig;
    @try {
        objc_setAssociatedObject(self, kRingColorsKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CLDShapeRingBorder((UIView *)self);
    } @catch (__unused NSException *e) {}
}
- (void)setAlpha:(CGFloat)alpha {
    %orig;
    @try { if (objc_getAssociatedObject(self, kRingLayerKey)) CLDShapeRingBorder((UIView *)self); } @catch (__unused NSException *e) {}
}
%end

// The repost bubble's avatars ("Скажите что-нибудь" / "Репост подписчикам", owner 0.20): each
// picture sits in a same-size masking wrapper of the stack.
%hook _TtC16TikTokRepostImpl24RepostStackedAvatarsView
- (void)layoutSubviews {
    %orig;
    @try {
        for (UIView *wrap in ((UIView *)self).subviews) {
            UIImageView *iv = CLDFindImageView(wrap, 2);
            if (iv && iv.bounds.size.width >= 12) CLDShapeAvatar(wrap, iv, nil);
        }
    } @catch (__unused NSException *e) {}
}
%end

// 2.1.1 version gate: a revoked version installs none of these hooks (explicit %ctor instead of Logos auto-init).

// 2.1.52 (owner's video 2: «после выхода из истории аватарка становится квадратной»): the story viewer's closing transition
// puts the profile's avatar back without its mask. When a profile comes back on screen its avatars are shaped again
// (right away and once the transition has settled).
static void CLDReshapeSoon(UIView *root) {
    if (!gEnabled || !root) return;
    __weak UIView *wr = root;
    for (NSNumber *d in @[@0.05, @0.45])
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(d.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ if (wr.window) CLDRelayout(wr); });
}
%hook TTKProfileHomeViewController
- (void)viewDidAppear:(BOOL)a { %orig; @try { CLDReshapeSoon(((UIViewController *)self).view); } @catch (__unused NSException *e) {} }
%end
%hook TTKProfileOtherViewController
- (void)viewDidAppear:(BOOL)a { %orig; @try { CLDReshapeSoon(((UIViewController *)self).view); } @catch (__unused NSException *e) {} }
%end
// 2.1.85 (owner: «так и не пофикшено, что после выхода с истории аватарка квадратная»): a story viewer shown OVER the profile
// leaves without the profile ever «appearing» again, so the step above never ran. The viewer's own leaving now shapes every
// avatar in the window again, a few times while the closing animation lands.
%hook UIViewController
- (void)viewDidDisappear:(BOOL)a {
    %orig;
    @try {
        NSString *n = NSStringFromClass(((UIViewController *)self).class);
        if (!gEnabled || [n rangeOfString:@"Story" options:NSCaseInsensitiveSearch].location == NSNotFound) return;
        UIWindow *key = nil;
        for (UIScene *sc in UIApplication.sharedApplication.connectedScenes)
            if ([sc isKindOfClass:UIWindowScene.class]) for (UIWindow *w in ((UIWindowScene *)sc).windows) if (w.isKeyWindow) key = w;
        __weak UIWindow *wk = key;
        for (NSNumber *d in @[@0.05, @0.3, @0.6, @1.0, @1.8])
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(d.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                UIWindow *w = wk;
                if (!w) return;
                @try { CLDRelayout(w); CLDShapeLooseAvatars(w, 14); } @catch (__unused NSException *e) {}
            });
    } @catch (__unused NSException *e) {}
}
%end

// 2.1.48 (owner: «в «Активность», если написано, что несколько человек лайкнуло, форма аватара не применяется на них»): the
// notices' stacked avatars (TikTokNoticeImpl.MultipleAvatarView) are plain image views; each gets the shape.
%hook _TtC16TikTokNoticeImpl18MultipleAvatarView
- (void)layoutSubviews {
    %orig;
    @try {
        NSMutableArray<UIView *> *q = [NSMutableArray arrayWithArray:((UIView *)self).subviews];
        for (int n = 0; q.count && n < 40; n++) {
            UIView *v = q.firstObject; [q removeObjectAtIndex:0];
            CGSize b = v.bounds.size;
            if ([v isKindOfClass:UIImageView.class] && b.width >= 14 && fabs(b.width - b.height) < 2) CLDShapeAvatar(v.superview ?: v, v, nil);
            else [q addObjectsFromArray:v.subviews];
        }
    } @catch (__unused NSException *e) {}
}
%end

// 2.1.48 (owner: «после нажатия на аватарку в своём профиле там не отображается рамка, а также она становится квадратной»;
// «когда зажимаешь в профиле аватарку, там должна быть кнопка «Скачать», по ней скачивается фото аватара»). TikTok's own
// avatar viewer (TTKEnlargeAvatarViewController): the picture gets the mod's shape and frame like any avatar, the frame is
// kept although the picture is big, and a «Скачать фото» pill under it saves the largest avatar picture to Photos.
static NSString *CLDLargestAvatarURL(id user) {
    for (NSString *k in @[@"avatarLarger", @"avatar1080x1080", @"avatar720x720", @"avatarMedium", @"avatarThumb"]) {
        id m = CLDKV(user, k);
        for (NSString *lk in @[@"originURLList", @"URLList", @"urlList"]) {
            id list = CLDKV(m, lk);
            if ([list isKindOfClass:NSArray.class]) for (id u in list) if ([u isKindOfClass:NSString.class] && [u hasPrefix:@"http"]) return u;
        }
    }
    return nil;
}
@interface CLDAvatarSaver : NSObject
@end
@implementation CLDAvatarSaver
+ (void)save:(UIButton *)b {
    UIViewController *vc = (UIViewController *)objc_getAssociatedObject(b, @selector(save:));
    id user = CLDKV(vc, @"user");
    NSString *url = user ? CLDLargestAvatarURL(user) : nil;
    UIImageView *iv = CLDKV(vc, @"avatarImageView");
    // 2.1.69 (owner: «аватарки не скачиваются»): the picture went to Photos without asking for access and without an
    // answer, and the button said «Сохранено» either way. Now access is asked for (adding only), the picture goes in as a
    // JPEG (TikTok's are WebP / HEIC), and the button says what really happened.
    void (^store)(UIImage *) = ^(UIImage *img) {
        NSData *jpg = img ? UIImageJPEGRepresentation(img, 0.95) : nil;
        if (!jpg) { [b setTitle:CLDL(@"Не получилось") forState:UIControlStateNormal]; return; }
        void (^write)(void) = ^{
            [PHPhotoLibrary.sharedPhotoLibrary performChanges:^{
                [[PHAssetCreationRequest creationRequestForAsset] addResourceWithType:PHAssetResourceTypePhoto data:jpg options:nil];
            } completionHandler:^(BOOL ok, NSError *err) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    [[UINotificationFeedbackGenerator new] notificationOccurred:ok ? UINotificationFeedbackTypeSuccess : UINotificationFeedbackTypeError];
                    [b setTitle:ok ? CLDL(@"Сохранено в «Фото»") : CLDL(@"Не получилось") forState:UIControlStateNormal];
                    if (!ok) CLDLog(@"avatar save: %@", err.localizedDescription ?: @"?");
                });
            }];
        };
        PHAuthorizationStatus st = [PHPhotoLibrary authorizationStatusForAccessLevel:PHAccessLevelAddOnly];
        if (st == PHAuthorizationStatusAuthorized || st == PHAuthorizationStatusLimited) { write(); return; }
        if (st != PHAuthorizationStatusNotDetermined) { [b setTitle:CLDL(@"Нет доступа к «Фото»") forState:UIControlStateNormal]; return; }
        [PHPhotoLibrary requestAuthorizationForAccessLevel:PHAccessLevelAddOnly handler:^(PHAuthorizationStatus now) {
            if (now == PHAuthorizationStatusAuthorized || now == PHAuthorizationStatusLimited) write();
            else dispatch_async(dispatch_get_main_queue(), ^{ [b setTitle:CLDL(@"Нет доступа к «Фото»") forState:UIControlStateNormal]; });
        }];
    };
    [b setTitle:CLDL(@"Сохраняю…") forState:UIControlStateNormal];
    if (!url) { store([iv isKindOfClass:UIImageView.class] ? iv.image : nil); return; }
    [[NSURLSession.sharedSession dataTaskWithURL:[NSURL URLWithString:url] completionHandler:^(NSData *d, __unused NSURLResponse *r, __unused NSError *e) {
        UIImage *img = d ? [UIImage imageWithData:d] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{ store(img ?: ([iv isKindOfClass:UIImageView.class] ? iv.image : nil)); });
    }] resume];
}
@end
static const void *kSaveBtnKey = &kSaveBtnKey;
%hook TTKEnlargeAvatarViewController
- (void)viewDidLayoutSubviews {
    %orig;
    @try {
        UIViewController *vc = (UIViewController *)self;
        UIView *iv = CLDKV(self, @"avatarImageView");
        if (![iv isKindOfClass:UIView.class]) return;
        objc_setAssociatedObject(iv, kEnlargeKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        id user = CLDKV(self, @"user");
        NSString *uid = user ? [CLDRegistry.shared uidFromUser:user] : nil;
        UIView *container = CLDKV(self, @"avatarContainerView");
        CLDShapeAvatar([container isKindOfClass:UIView.class] ? container : iv.superview, iv, uid);
        UIButton *b = objc_getAssociatedObject(self, kSaveBtnKey);
        if (!b) {
            b = [UIButton buttonWithType:UIButtonTypeSystem];
            [b setTitle:CLDL(@"Скачать фото") forState:UIControlStateNormal];
            [b setImage:[UIImage systemImageNamed:@"arrow.down.to.line"] forState:UIControlStateNormal];
            b.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
            b.tintColor = UIColor.whiteColor;
            b.backgroundColor = [UIColor colorWithWhite:1 alpha:0.16];
            b.layer.cornerRadius = 20;
            b.layer.cornerCurve = kCACornerCurveContinuous;
            b.contentEdgeInsets = UIEdgeInsetsMake(0, 18, 0, 18);
            b.titleEdgeInsets = UIEdgeInsetsMake(0, 6, 0, -6);
            objc_setAssociatedObject(b, @selector(save:), vc, OBJC_ASSOCIATION_ASSIGN);
            [b addTarget:CLDAvatarSaver.class action:@selector(save:) forControlEvents:UIControlEventTouchUpInside];
            objc_setAssociatedObject(self, kSaveBtnKey, b, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [vc.view addSubview:b];
        }
        // 2.1.69 (owner: «положение кнопки скачать аватарку сделай более нормальное, удобное»): on your own picture TikTok
        // shows its row of buttons under it («Сменить фото», «Рамка»); the pill lay over that row. «Скачать» is one more
        // button of that row now, in its look; with no such row (somebody else's picture) it stays under the picture, below
        // anything TikTok put there.
        UIStackView *row = CLDKV(self, @"photoButtonsStackView");
        UIButton *like = nil;
        if ([row isKindOfClass:UIStackView.class] && !row.hidden && row.window)
            for (UIView *x in row.arrangedSubviews) if ([x isKindOfClass:UIButton.class] && !x.hidden && x != b) { like = (UIButton *)x; break; }
        if (like) {
            if (b.superview != row) {
                [b removeFromSuperview];
                b.translatesAutoresizingMaskIntoConstraints = NO;
                b.backgroundColor = like.backgroundColor;
                b.layer.cornerRadius = like.layer.cornerRadius;
                b.tintColor = like.currentTitleColor ?: UIColor.whiteColor;
                [b setTitleColor:like.currentTitleColor ?: UIColor.whiteColor forState:UIControlStateNormal];
                b.titleLabel.font = like.titleLabel.font ?: b.titleLabel.font;
                [row addArrangedSubview:b];
            }
        } else {
            if (b.superview != vc.view) { [b removeFromSuperview]; b.translatesAutoresizingMaskIntoConstraints = YES; [vc.view addSubview:b]; }
            CGRect a = [iv convertRect:iv.bounds toView:vc.view];
            CGFloat top = CGRectGetMaxY(a) + 28;
            for (UIView *x in vc.view.subviews) {   // TikTok's own controls under the picture come first
                if (x == b || x.hidden || x.alpha < 0.05 || x == iv || [iv isDescendantOfView:x]) continue;
                CGRect f = x.frame;
                if (CGRectGetMinY(f) < top + 40 && CGRectGetMaxY(f) > top && f.size.height < 120 && CGRectGetMinY(f) > CGRectGetMaxY(a)) top = CGRectGetMaxY(f) + 16;
            }
            [b sizeToFit];
            CGFloat w = MAX(180, b.bounds.size.width + 16);
            b.frame = CGRectMake((vc.view.bounds.size.width - w) / 2, top, w, 44);
            b.layer.cornerRadius = 22;
            CLDFront(vc.view, b);
        }
    } @catch (__unused NSException *e) {}
}
%end

BOOL CLDModDisabled(void);
// 2.1.63 (owner, video: «при выходе из истории аватарки становятся квадратные, несмотря на форму, а потом обратно — после
// анимации выхода, где аватарка обратно летит в человека»): the flight is not the avatar itself but copies TikTok makes
// for it — the avatar's snapshot, an offscreen snapshot of the ring-only badge, the inner border placeholder. Our avatar
// has TikTok's round clip off (the mask gives the shape), and a copy without that mask is a bare square. Each copy gets
// the avatar's shape as it is made, and the real avatars get their mask again when the flight ends.
static void CLDShapeFlying(id x) {
    if (![x isKindOfClass:UIView.class] || !CLDActive() || gShape == 0) return;
    UIView *v = x;
    CGSize s = v.bounds.size;
    if (s.width < 12 || fabs(s.width - s.height) > 3) return;
    CLDSetMask(v, YES);
}
static void CLDReshapeUnder(id x) {
    if (![x isKindOfClass:UIView.class] || !CLDActive() || gShape == 0) return;
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:x];
    for (int n = 0; q.count && n < 200; n++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        if (objc_getAssociatedObject(v, kMaskKey)) CLDSetMask(v, YES);
        [q addObjectsFromArray:v.subviews];
    }
}
// 2.1.69 (owner: «рамки теперь вообще не отображаются часто, возьми полностью из эталона, как они отображаются»): the
// reference learns whose picture is whose at the one place every avatar's address passes — its read off the account's
// model — and hangs the frame when the loader shows that picture. Here the files were learned only from the models the
// badge registry happened to be handed, so many framed avatars loaded with a picture nobody was known for, and 2.1.65
// took the frame off them. Now every read of an account's avatar address teaches it (once per address model), for the
// wearers of a frame and for yourself, as in the reference.
static BOOL gLearningPic;
static const void *kPicLearnedKey = &kPicLearnedKey;
static void CLDLearnAvatarRead(id user, id urlModel) {
    if (gLearningPic || !urlModel || !NSThread.isMainThread || !(gFrame > 0 || gSocialFrames)) return;
    if (objc_getAssociatedObject(urlModel, kPicLearnedKey)) return;
    gLearningPic = YES;
    @try {
        NSString *uid = [user respondsToSelector:@selector(userID)] ? ((id (*)(id, SEL))objc_msgSend)(user, @selector(userID)) : nil;
        if ([uid isKindOfClass:NSString.class] && uid.length) {
            NSString *me = CLDRegistry.shared.currentUID;
            if (CLDFrameKindForUID(uid) > 0 || [uid isEqualToString:me ?: @""]) {
                objc_setAssociatedObject(urlModel, kPicLearnedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                BOOL learned = NO;
                for (NSString *lk in @[@"originURLList", @"URLList", @"urlList"]) {
                    id list = [urlModel respondsToSelector:NSSelectorFromString(lk)] ? [urlModel valueForKey:lk] : nil;
                    if (![list isKindOfClass:NSArray.class]) continue;
                    for (id u in list) { NSString *f = [u isKindOfClass:NSString.class] ? CLDFileOfURL(u) : nil; if (f && CLDFileUIDSet(f, uid)) learned = YES; }
                }
                if (learned) CLDRelayoutAllSoon();
            }
        }
    } @catch (__unused NSException *e) {}
    gLearningPic = NO;
}

%hook AWEUserModel
- (id)avatarThumb { id r = %orig; CLDLearnAvatarRead(self, r); return r; }
- (id)avatarMedium { id r = %orig; CLDLearnAvatarRead(self, r); return r; }
- (id)avatarLarger { id r = %orig; CLDLearnAvatarRead(self, r); return r; }
%end

// 22.12 (owner, Saved 335599: «баг остался, после выхода с истории аватарка на малое время квадратная»): TikTok 48's
// story transitions are new (TikTokSocialImplSwift AvatarStoryEntry/ExitTransition). They fly a copy of the avatar and
// clip that copy themselves: to the avatar's TTKStoryAvatarTransitionContext.customClipPath when it has one, else as a
// plain avatar. The mod's shape is a mask on the picture with TikTok's round clip off, and the copy does not carry that
// mask, so the copy landed square; the re-shaping of the real picture after the flight (0.88 … 2.1.111) could not reach
// it. The context each avatar hands to the transition now carries the mod's shape as its clip path, in the context's own
// view's coordinates, so TikTok's transition draws the shape there and back.
static UIView *CLDShapedUnder(UIView *root) {
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:root];
    for (int n = 0; q.count && n < 80; n++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        if (objc_getAssociatedObject(v, kMaskKey)) return v;
        [q addObjectsFromArray:v.subviews];
    }
    return nil;
}
static id CLDShapeStoryContext(id ctx) {
    if (!ctx || !CLDActive() || gShape == 0) return ctx;
    SEL pvSel = @selector(primaryView), clipSel = NSSelectorFromString(@"setCustomClipPath:"),
        refSel = NSSelectorFromString(@"setCustomClipReferenceBoundsValue:");
    if (![ctx respondsToSelector:pvSel] || ![ctx respondsToSelector:clipSel] || ![ctx respondsToSelector:refSel]) return ctx;
    UIView *pv = ((id (*)(id, SEL))objc_msgSend)(ctx, pvSel);
    if (![pv isKindOfClass:UIView.class] || pv.bounds.size.width < 8 || pv.bounds.size.height < 8) return ctx;
    UIView *shaped = CLDShapedUnder(pv);
    if (!shaped) return ctx;   // an avatar the mod left round: TikTok's own clip is right
    CGRect r = shaped == pv ? pv.bounds : [shaped convertRect:shaped.bounds toView:pv];
    ((void (*)(id, SEL, id))objc_msgSend)(ctx, clipSel, CLDAvatarPath(r));
    ((void (*)(id, SEL, id))objc_msgSend)(ctx, refSel, [NSValue valueWithCGRect:pv.bounds]);
    static int told;
    if (told++ < 3) CLDLog(@"avatar: story flight clipped to the shape (%@)", NSStringFromClass(pv.class));
    return ctx;
}
%group StoryCtxInbox
%hook TTKInboxSkylightStoryComponent
- (id)avatarTransitionContextFromTransitionView:(id)v {
    id r = %orig;
    @try { CLDShapeStoryContext(r); } @catch (__unused NSException *e) {}
    return r;
}
%end
%end
%group StoryCtxFeed
%hook AWEPlayInteractionUserAvatarElement
- (id)p_avatarTransitionContext {
    id r = %orig;
    @try { CLDShapeStoryContext(r); } @catch (__unused NSException *e) {}
    return r;
}
%end
%end
%group StoryCtxProfile
%hook TTKProfileAvatarNormalComponent
- (id)p_avatarTransitionContext {
    id r = %orig;
    @try { CLDShapeStoryContext(r); } @catch (__unused NSException *e) {}
    return r;
}
%end
%end

%group StoryFly
%hook AWEStoryEntranceInteractiveShrinkTransition
- (void)setAvatarStartSnapShot:(UIView *)v { %orig; @try { CLDShapeFlying(v); } @catch (__unused NSException *e) {} }
- (void)installRingOnlyAvatarInnerBorderPlaceholderForView:(UIView *)v {
    %orig;
    @try { CLDShapeFlying(CLDSafeKV(self, @"ringOnlyAvatarBorderPlaceholder")); } @catch (__unused NSException *e) {}
}
- (void)finishAnimationWithCompletionBlock:(id)block {
    %orig;
    @try { CLDReshapeUnder(CLDSafeKV(self, @"avatarTargetView")); } @catch (__unused NSException *e) {}
}
- (void)cancelAnimationWithCompletionBlock:(id)block {
    %orig;
    @try { CLDReshapeUnder(CLDSafeKV(self, @"avatarTargetView")); } @catch (__unused NSException *e) {}
}
%end
%end
%group StoryFlyOffscreen
%hook AWEStoryEntranceShrinkTransition
- (id)ringOnlyOffscreenSnapshotForView:(UIView *)v {
    id r = %orig;
    @try { CLDShapeFlying(r); } @catch (__unused NSException *e) {}
    return r;
}
%end
%end
%group StoryFlySkylight
%hook TTKStorySkylightInteractiveShrinkTransition
- (void)setAvatarSnapshot:(UIView *)v { %orig; @try { CLDShapeFlying(v); } @catch (__unused NSException *e) {} }
%end
%end

%ctor {
    if (CLDModDisabled()) return;
    %init;
    if (objc_getClass("_TtC13GBLFoundation26GBLAvatarRingAnimationView")) %init(GBLRing);
    if (objc_getClass("AWEStoryEntranceInteractiveShrinkTransition")) %init(StoryFly);
    if (objc_getClass("AWEStoryEntranceShrinkTransition")) %init(StoryFlyOffscreen);
    if (objc_getClass("TTKStorySkylightInteractiveShrinkTransition")) %init(StoryFlySkylight);
    if (objc_getClass("TTKInboxSkylightStoryComponent")) %init(StoryCtxInbox);
    if (objc_getClass("AWEPlayInteractionUserAvatarElement")) %init(StoryCtxFeed);
    if (objc_getClass("TTKProfileAvatarNormalComponent")) %init(StoryCtxProfile);
}
