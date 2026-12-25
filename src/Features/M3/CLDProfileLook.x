// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// «Новый вид профиля», 2.1.10 (owner, photo 2 of 23.11; ТЗ 7.3): on top of the counters plate (CLDM3Hook.x) and the tab
// capsule (CLDProfileTabs.x):
//  - the bio, its link and TikTok's row of pills sit on one rounded tonal plate;
//  - TikTok's buttons under the counters («Изменить», «Поделиться», «Подписаться»…) become capsules, the first one a
//    stronger tone;
//  - the avatar's side can be chosen (profile.avatarSide: 0 as in TikTok, 1 left, 2 right). TikTok 47.8 builds the
//    side-avatar header from two views of TTKProfileHeaderViewComponent, `sideView` (the avatar) and `mainView` (name,
//    handle, counters); the two swap places, so the whole header is mirrored while the text inside keeps its own
//    alignment. A header without a side avatar (the classic one, avatar on top) stays as it is.
// And always, as a fix (owner's photo 4: the video grid ran up over the bio): when the grid's first row starts above the
// bottom of the profile header while the page is at its top, the grid's top inset is raised by the difference. If
// TikTok moves the header along with it (then the inset was not the cause), the change is taken back and not repeated.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <CoreText/CoreText.h>
#import "CLDSafeKV.h"
#import "CLDSettings.h"
#import "CLDTheme.h"
#import "CLDLogger.h"
#import "CLDFontHook.h"
UIColor *CLDRoleColor(NSString *role, BOOL dark);   // CLDAccentTint.x
// 21.12 («Небо 02», 3.5 Д): «Акцент профиля» (ui.colors role profile) leads the profile's accent while set
static UIColor *CLDProfileAccentNow(void) {
    BOOL dark = UIScreen.mainScreen.traitCollection.userInterfaceStyle != UIUserInterfaceStyleLight;
    return CLDRoleColor(@"profile", dark) ?: CLDTheme.shared.accentBright;
}

BOOL CLDModDisabled(void);

static BOOL CLDLookOn(void) { return [CLDSettings.shared boolForKey:@"feature.m3Profile"]; }
// 22.12 (owner's photo, Saved 335914: «тут для текста и капсул сделай отступ от края небольшой»): the reference's card keeps
// 16 pt inside its sides for the bio and the chip row (ProfileMd3.card: 12 margin, 16 padding); TikTok put them 16 pt from
// the screen, 4 pt inside our card (12 pt from the screen). This much more on each side, in TikTok's own layout.
CGFloat CLDProfileSideExtra(void) { return CLDLookOn() ? 12 : 0; }
// 20.12 (owner, Saved 332786: «убери переключение, с какой стороны аватарка будет»): the reference's header only — the
// avatar on the left, beside the name; profile.avatarSide is no longer read.
static NSInteger CLDAvatarSide(void) { return 1; }

static UIView *CLDCompView(id comp) {
    SEL g = NSSelectorFromString(@"getView");
    if (!comp || ![comp respondsToSelector:g]) return nil;
    id v = nil;
    @try { v = ((id (*)(id, SEL))objc_msgSend)(comp, g); } @catch (__unused NSException *e) { v = nil; }
    return [v isKindOfClass:UIView.class] ? v : nil;
}

#pragma mark - avatar side

// The header component's views, kept weakly on the header view so its own layout passes can re-apply the side.
@interface CLDHeaderParts : NSObject
@property (nonatomic, weak) id comp;
@end
@implementation CLDHeaderParts @end
static const void *kPartsKey = &kPartsKey;
// 2.1.14: the header's TikTok component, for CLDRecPlaque.x to ask TikTok to measure the header again.
id CLDProfileHeaderComponent(UIView *header) {
    CLDHeaderParts *p = header ? objc_getAssociatedObject(header, kPartsKey) : nil;
    return p.comp;
}

// 2.1.104 (owner: «аватарка с другой стороны не действует, первые пол секунды только, а потом как обычно»): TikTok places
// the two views with constraints, and the view holding them lays them out again on its own passes, which the mod did not
// see. That view now puts the avatar back after each of its own layout passes.
static void CLDApplySide(id comp);
static const void *kSideHostKey = &kSideHostKey;
@interface CLDSideHost : UIView @end
@implementation CLDSideHost
- (void)layoutSubviews {
    [super layoutSubviews];
    CLDHeaderParts *p = objc_getAssociatedObject(self, kSideHostKey);
    if (p.comp) CLDApplySide(p.comp);
}
@end
static void CLDWatchSideHost(UIView *host, id comp) {
    if (!host || !comp) return;
    CLDHeaderParts *p = objc_getAssociatedObject(host, kSideHostKey);
    if (!p) { p = [CLDHeaderParts new]; objc_setAssociatedObject(host, kSideHostKey, p, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    p.comp = comp;
    Class c = object_getClass(host);
    if (c == UIView.class) { object_setClass(host, CLDSideHost.class); return; }
    if ([c isSubclassOfClass:CLDSideHost.class]) return;
    NSString *n = NSStringFromClass(c);
    if ([n hasPrefix:@"UI"] || [n hasPrefix:@"_UI"] || [n hasPrefix:@"NSKVO"]) return;   // UIKit's own classes are left alone
    static NSMutableSet<NSString *> *done;
    if (!done) done = [NSMutableSet set];
    if ([done containsObject:n]) return;
    [done addObject:n];
    SEL sel = @selector(layoutSubviews);
    Method m = class_getInstanceMethod(c, sel);
    if (!m) return;
    IMP orig = method_getImplementation(m);
    IMP mine = imp_implementationWithBlock(^(UIView *v) {
        ((void (*)(id, SEL))orig)(v, sel);
        CLDHeaderParts *hp = objc_getAssociatedObject(v, kSideHostKey);
        if (hp.comp) CLDApplySide(hp.comp);
    });
    if (!class_addMethod(c, sel, mine, method_getTypeEncoding(m))) method_setImplementation(m, mine);
    CLDLog(@"profile look: avatar side kept on %@", n);
}

// 2.1.121 (owner 10.12: «не работает штука, которая меняет положение аватарки по умолчанию на другую сторону»): the two views
// were given new frames, and TikTok's constraints put them back on the next layout of a view the mod does not watch (a
// UIKit stack or container is never swizzled). They are moved by a translation now, which layout leaves alone: TikTok
// keeps placing them where it wants, the mod only adds the shift from there.
static void CLDApplySide(id comp) {
    UIView *side = CLDSafeKV(comp, @"sideView"), *main = CLDSafeKV(comp, @"mainView");
    static int toldNone, toldOff, toldDone;
    // 19.12, 2.1.164 (owner: «всё также не работает, что в новом виде профиля с другой стороны аватарка»; his 2.1.162 log:
    // no side / main view, and the header's parts): on the iPhone TikTok 48 puts the avatar (TTKProfileAvatarContainerView,
    // on the right) and the name with the counters (TTKProfileUserInfoView, on the left) side by side in one view of the
    // info component. Those two are the side and the main view there.
    if (![side isKindOfClass:UIView.class] || ![main isKindOfClass:UIView.class]) {
        UIView *hv = CLDCompView(comp), *a = nil, *u = nil;
        NSMutableArray<UIView *> *q = hv ? [NSMutableArray arrayWithObject:hv] : [NSMutableArray array];
        for (int n = 0; q.count && n < 200 && !(a && u); n++) {
            UIView *v = q.firstObject; [q removeObjectAtIndex:0];
            NSString *cn = NSStringFromClass(v.class);
            if (!a && [cn isEqualToString:@"TTKProfileAvatarContainerView"]) { a = v; continue; }
            if (!u && [cn isEqualToString:@"TTKProfileUserInfoView"]) { u = v; continue; }
            [q addObjectsFromArray:v.subviews];
        }
        if (a && u && a.superview == u.superview) { side = a; main = u; }
    }
    if (![side isKindOfClass:UIView.class] || ![main isKindOfClass:UIView.class]) {
        if (toldNone++ < 2) CLDLog(@"profile look: avatar side — no side / main view");
        // 18.12: TikTok 48 makes side / main only for the iPad header; on the iPhone one the mod needs to know its parts
        static BOOL dumped;
        UIView *hv = CLDCompView(comp);
        if (!dumped && hv.window && CLDLookOn() && CLDAvatarSide() != 0) {
            dumped = YES;
            NSMutableString *d = [NSMutableString string];
            for (NSString *k in @[@"avatarComponent", @"infoComponent", @"bioComponent", @"ctaComponent"]) {
                UIView *cv = CLDCompView(CLDSafeKV(comp, k));
                CGRect r = cv ? [cv convertRect:cv.bounds toView:hv] : CGRectZero;
                [d appendFormat:@" %@ %@ %@;", k, cv ? NSStringFromClass(cv.class) : @"-", NSStringFromCGRect(r)];
            }
            CLDLog(@"profile look: header parts%@", d);
            NSMutableArray *q = [NSMutableArray arrayWithObject:@[hv, @0]];
            int lines = 0;
            while (q.count && lines < 60) {
                NSArray *it = q.firstObject; [q removeObjectAtIndex:0];
                UIView *v = it[0]; int depth = [it[1] intValue];
                CGRect r = [v convertRect:v.bounds toView:hv];
                if (v != hv) { CLDLog(@"profile look: header %d %@ %@%@", depth, NSStringFromClass(v.class), NSStringFromCGRect(r), v.hidden ? @" hidden" : @""); lines++; }
                if (depth < 4) for (UIView *c in v.subviews) if (c.bounds.size.height >= 8) [q addObject:@[c, @(depth + 1)]];
            }
        }
        return;
    }
    // 2.1.130 (owner, Saved 320567: «всё также не работает, что аватарка с другой стороны»): the two views had to be
    // siblings, and the log said nothing after its first two lines (one counter for every case). They are compared in
    // the header's coordinates now, whoever holds them, and each one's own host keeps the shift on its layout passes.
    if (!side.window || !main.window || side.hidden || main.hidden || [side isDescendantOfView:main] || [main isDescendantOfView:side]) {
        if (toldOff++ < 3) CLDLog(@"profile look: avatar side — not both on screen (side %@ in %@, main %@ in %@)", NSStringFromClass(side.class),
                                  NSStringFromClass(side.superview.class), NSStringFromClass(main.class), NSStringFromClass(main.superview.class));
        return;
    }
    NSInteger want = CLDLookOn() ? CLDAvatarSide() : 0;
    if (want != 0) { CLDWatchSideHost(side.superview, comp); if (main.superview != side.superview) CLDWatchSideHost(main.superview, comp); }
    UIView *ref = CLDCompView(comp) ?: side.window;
    // where TikTok has them, without the mod's shift, in the header's coordinates.
    // 19.12, 2.1.168 (owner's photo 331985 «пропало всё вообще»: no avatar, name or counters; his 2.1.167 log: «side x 290 →
    // shift -274», then «x 564 → -656», «x 946 → -1420»): a view's centre never includes its transform, and the shift was
    // taken off it once more at every pass — each pass doubled it and the two views ran off the screen. The centre is
    // TikTok's own place as it is.
    CGRect s0 = CGRectMake(side.center.x - side.bounds.size.width / 2, side.center.y - side.bounds.size.height / 2, side.bounds.size.width, side.bounds.size.height);
    CGRect m0 = CGRectMake(main.center.x - main.bounds.size.width / 2, main.center.y - main.bounds.size.height / 2, main.bounds.size.width, main.bounds.size.height);
    CGRect s = [side.superview convertRect:s0 toView:ref], m = [main.superview convertRect:m0 toView:ref];
    CGFloat sdx = 0, mdx = 0;
    if (want != 0 && s.size.width >= 20 && m.size.width >= 40) {
        BOOL sideLeft = CGRectGetMidX(s) < CGRectGetMidX(m);
        if ((want == 1) != sideLeft) {
            CGFloat L = MIN(CGRectGetMinX(s), CGRectGetMinX(m)), R = MAX(CGRectGetMaxX(s), CGRectGetMaxX(m));
            CGFloat gap = MAX(0, sideLeft ? CGRectGetMinX(m) - CGRectGetMaxX(s) : CGRectGetMinX(s) - CGRectGetMaxX(m));
            CGFloat sx, mx;
            if (want == 1) { sx = L; mx = L + s.size.width + gap; }
            else           { mx = L; sx = R - s.size.width; }
            if (mx + m.size.width > R + 0.5) mx = R - m.size.width;
            sdx = sx - s.origin.x; mdx = mx - m.origin.x;
        }
    }
    if (fabs(side.transform.tx - sdx) > 0.5 || side.transform.ty != 0 || side.transform.a != 1) side.transform = CGAffineTransformMakeTranslation(sdx, 0);
    if (fabs(main.transform.tx - mdx) > 0.5 || main.transform.ty != 0 || main.transform.a != 1) main.transform = CGAffineTransformMakeTranslation(mdx, 0);
    if (toldDone++ < 3) CLDLog(@"profile look: avatar side %ld — side %@ x %.0f w %.0f, main %@ x %.0f w %.0f → shift %.0f / %.0f", (long)want,
                               NSStringFromClass(side.class), s.origin.x, s.size.width, NSStringFromClass(main.class), m.origin.x, m.size.width, sdx, mdx);
}

#pragma mark - bio plate and capsule buttons

static const void *kBioPlateKey = &kBioPlateKey;
static const void *kBtnBgKey = &kBtnBgKey;

static BOOL CLDNeutral(UIColor *c, CGFloat *alphaOut) {
    if (!c) return NO;
    CGFloat h = 0, s = 0, b = 0, a = 0;
    if (![c getHue:&h saturation:&s brightness:&b alpha:&a]) {
        CGFloat w = 0;
        if (![c getWhite:&w alpha:&a]) return NO;
        s = 0;
    }
    if (alphaOut) *alphaOut = a;
    return a > 0.04 && s < 0.18;
}

// The view that paints a button's fill: the button itself, else a full-size child with a colour.
static UIView *CLDFillView(UIView *b) {
    if (b.backgroundColor && CGColorGetAlpha(b.backgroundColor.CGColor) > 0.04) return b;
    for (UIView *v in b.subviews) {
        if (fabs(v.bounds.size.width - b.bounds.size.width) > 2 || fabs(v.bounds.size.height - b.bounds.size.height) > 2) continue;
        if (v.backgroundColor && CGColorGetAlpha(v.backgroundColor.CGColor) > 0.04) return v;
    }
    return nil;
}

// 18.12: a button's words and pictures in one colour (nil gives each its own back)
static const void *kInkKey = &kInkKey;
static void CLDInkButton(UIView *b, UIColor *ink) {
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithArray:b.subviews];
    for (int n = 0; q.count && n < 40; n++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        [q addObjectsFromArray:v.subviews];
        BOOL lab = [v isKindOfClass:UILabel.class], img = [v isKindOfClass:UIImageView.class];
        if (!lab && !img) continue;
        id was = objc_getAssociatedObject(v, kInkKey);
        if (!ink) {
            if (!was) continue;
            if (lab) ((UILabel *)v).textColor = was == NSNull.null ? nil : was; else v.tintColor = was == NSNull.null ? nil : was;
            objc_setAssociatedObject(v, kInkKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            continue;
        }
        if (!was) objc_setAssociatedObject(v, kInkKey, (lab ? ((UILabel *)v).textColor : v.tintColor) ?: (id)NSNull.null, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (lab) { if (![((UILabel *)v).textColor isEqual:ink]) ((UILabel *)v).textColor = ink; }
        else {
            UIImageView *iv = (UIImageView *)v;
            if (iv.bounds.size.width > 28 || iv.bounds.size.height > 28) continue;   // an icon, never a picture
            if (iv.image && iv.image.renderingMode != UIImageRenderingModeAlwaysTemplate) iv.image = [iv.image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
            if (![iv.tintColor isEqual:ink]) iv.tintColor = ink;
        }
    }
}
static void CLDStyleButtons(UIView *container) {
    if (!container.window) return;
    NSMutableArray<UIView *> *buttons = [NSMutableArray array];
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:container];
    for (int n = 0; q.count && n < 200; n++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        if (v.hidden || v.alpha < 0.05) continue;
        CGSize sz = v.bounds.size;
        if (v != container && [v isKindOfClass:UIControl.class] && sz.height >= 26 && sz.height <= 54 && sz.width >= 36) { [buttons addObject:v]; continue; }
        [q addObjectsFromArray:v.subviews];
    }
    if (!buttons.count) return;
    [buttons sortUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
        CGFloat xa = [a convertRect:a.bounds toView:nil].origin.x, xb = [b convertRect:b.bounds toView:nil].origin.x;
        return xa < xb ? NSOrderedAscending : xa > xb ? NSOrderedDescending : NSOrderedSame;
    }];
    BOOL on = CLDLookOn();
    UIColor *acc = CLDProfileAccentNow();
    BOOL first = YES;
    for (UIView *b in buttons) {
        UIView *fill = CLDFillView(b) ?: b;
        NSDictionary *saved = objc_getAssociatedObject(b, kBtnBgKey);
        if (!on) {
            if (saved) {
                CLDInkButton(b, nil);
                fill.backgroundColor = saved[@"c"] == NSNull.null ? nil : saved[@"c"];
                b.layer.cornerRadius = [saved[@"r"] doubleValue];
                objc_setAssociatedObject(b, kBtnBgKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            continue;
        }
        CGFloat h = b.bounds.size.height;
        UIColor *cur = fill.backgroundColor;
        // 18.12 (photo 01): the first button filled with the accent, its words and icon in white; the second a light tone
        UIColor *mine = first ? acc : [acc colorWithAlphaComponent:0.16];
        if (!saved) {
            // Only TikTok's grey buttons are recoloured; a coloured one («Подписаться» in red) keeps its colour.
            BOOL neutral = CLDNeutral(cur, NULL) || !cur;
            saved = @{ @"c": cur ?: (id)NSNull.null, @"r": @(b.layer.cornerRadius), @"n": @(neutral) };
            objc_setAssociatedObject(b, kBtnBgKey, saved, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        } else if (cur && ![cur isEqual:mine] && !CLDNeutral(cur, NULL)) {
            // TikTok changed the button's own colour since (followed → «Подписан»): take that as its colour now.
            saved = @{ @"c": cur, @"r": saved[@"r"], @"n": @NO };
            objc_setAssociatedObject(b, kBtnBgKey, saved, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if ([saved[@"n"] boolValue] && ![cur isEqual:mine]) fill.backgroundColor = mine;
        if ([saved[@"n"] boolValue]) CLDInkButton(b, first ? UIColor.whiteColor : nil);
        b.layer.cornerCurve = kCACornerCurveContinuous;
        b.layer.cornerRadius = h / 2;
        if (fill != b) { fill.layer.cornerCurve = kCACornerCurveContinuous; fill.layer.cornerRadius = h / 2; }
        first = NO;
    }
}

// 2.1.13 (owner: «новый вид профиля как у эталон, прям такой же»; the owner's dump: the card started 12 pt above the bio and
// covered the counters). One card holds the bio and TikTok's chip row under it: from the bio's first line (after the
// «Изменить» · «Поделиться» row on your own profile) to the chips' foot, 12 pt from the screen's edges, 14 pt of padding,
// 24 pt corners, and never above the header's top block.
static const CGFloat kCardSide = 12, kCardUnder = 10, kCardTop = 14, kCardGap = 6, kCardFoot = 14;   // the reference ProfileMd3.card
BOOL CLDCellBlank(UIView *cell);   // CLDRecPlaque.x (23.12): a cell of TikTok's row with nothing in it
const void *CLDFootUpKey(void);   // CLDRecPlaque.x (2.1.121): how far TikTok's chip row goes up, over the date and music room
// 24.12 (Saved 337323: «почему описание такое большое», 24 pt of nothing between «Add bio» and «Watch history»): the card
// measured whole views; TikTok's empty bio is a tall box with a low chip in it. A label counts by its words, a control or a
// cell by its plate, or, when it draws none itself, by what is drawn in it.
static CGRect CLDDrawnRect(UIView *v, UIView *to, int depth) {
    if (v.hidden || v.alpha < 0.05 || v.bounds.size.width < 4 || v.bounds.size.height < 4) return CGRectNull;
    if ([v isKindOfClass:UILabel.class]) {
        UILabel *l = (UILabel *)v;
        if (!l.text.length && !l.attributedText.length) return CGRectNull;
        CGFloat h = MIN(l.bounds.size.height, ceil([l textRectForBounds:l.bounds limitedToNumberOfLines:l.numberOfLines].size.height));
        if (h < 4) return CGRectNull;
        return [l convertRect:CGRectInset(l.bounds, 0, (l.bounds.size.height - h) / 2) toView:to];
    }
    BOOL holder = [v isKindOfClass:UIControl.class] || [v isKindOfClass:UICollectionViewCell.class] || depth > 0;
    BOOL plate = (v.layer.backgroundColor && CGColorGetAlpha(v.layer.backgroundColor) > 0.02) || (v.layer.borderWidth > 0 && v.layer.borderColor)
              || [v isKindOfClass:UIImageView.class];
    if (!holder || plate || depth > 5) return [v convertRect:v.bounds toView:to];
    CGRect u = CGRectNull;
    for (UIView *s in v.subviews) u = CGRectUnion(u, CLDDrawnRect(s, to, depth + 1));
    return CGRectIsNull(u) ? (depth ? CGRectNull : [v convertRect:v.bounds toView:to]) : CGRectIntersection(u, [v convertRect:v.bounds toView:to]);
}
static void CLDBioPlate(id comp, UIView *header) {
    UIView *plate = objc_getAssociatedObject(header, kBioPlateKey);
    UIView *bio = CLDCompView(CLDSafeKV(comp, @"bioComponent"));
    UIView *adv = CLDCompView(CLDSafeKV(comp, @"advancedComponent"));
    // 2.1.48 (owner's photo 3: «поднять вверх чуток панель с описанием»): measured where TikTok put it, then raised so the
    // card starts 8 pt under the buttons (at most 12 pt higher than TikTok's place)
    static const void *kLiftKey = &kLiftKey;
    // 19.12 (owner: «дёргается вкладка в профиле, где описание, и при заходе туда»): the lift was taken off at every pass and
    // put back only when this pass could measure the bio; a pass while the bio was still loading (no lines yet) left it 12 pt
    // lower, the next one raised it again. A pass that cannot measure now keeps the lift it had.
    CGAffineTransform keptBio = [bio isKindOfClass:UIView.class] ? bio.transform : CGAffineTransformIdentity;
    CGAffineTransform keptAdv = [adv isKindOfClass:UIView.class] ? adv.transform : CGAffineTransformIdentity;
    for (UIView *part in @[bio ?: (UIView *)NSNull.null, adv ?: (UIView *)NSNull.null])
        if ([part isKindOfClass:UIView.class] && objc_getAssociatedObject(part, kLiftKey)) part.transform = CGAffineTransformIdentity;
    void (^keepLift)(void) = ^{
        if ([bio isKindOfClass:UIView.class] && objc_getAssociatedObject(bio, kLiftKey)) bio.transform = keptBio;
        if ([adv isKindOfClass:UIView.class] && objc_getAssociatedObject(adv, kLiftKey)) adv.transform = keptAdv;
    };
    if (CLDLookOn() && !header.window) { keepLift(); return; }
    if (!CLDLookOn() || !header.window) {
        plate.hidden = YES;
        if ([adv isKindOfClass:UIView.class] && [adv.layer.mask.name isEqualToString:@"cld.chipsMask"]) adv.layer.mask = nil;
        return;
    }
    // 2.1.121: your own profile's chip row is a block under the bio one: it comes up over the room the bio keeps at its foot
    // for the date line and the music (they go under it — CLDRecPlaque.x)
    CGFloat footUp = [adv isKindOfClass:UIView.class] ? [objc_getAssociatedObject(adv, CLDFootUpKey()) doubleValue] : 0;
    // What the bio really shows: its visible content, not our buttons, not empty room.
    CGRect u = CGRectNull, words = CGRectNull, chips = CGRectNull;   // the two together, the bio's own part, the chip row
    UIView *joined = nil;
    CGFloat lowEnd = -CGFLOAT_MAX;
    BOOL lowText = NO;   // the lowest thing in the card is a line of text
    for (UIView *part in @[bio ?: (UIView *)NSNull.null, adv ?: (UIView *)NSNull.null]) {
        if (![part isKindOfClass:UIView.class] || part.hidden || part.alpha < 0.05 || ![part isDescendantOfView:header]) continue;
        NSMutableArray<UIView *> *q = [NSMutableArray arrayWithArray:part.subviews];
        for (int n = 0; q.count && n < 300; n++) {
            UIView *v = q.firstObject; [q removeObjectAtIndex:0];
            if (v.hidden || v.alpha < 0.05 || [NSStringFromClass(v.class) isEqualToString:@"CLDOwnButton"]) continue;
            if (part == adv && CLDCellBlank(v)) continue;
            if ([NSStringFromClass(v.class) isEqualToString:@"CLDJoinedLine"]) { joined = v; continue; }   // 2.1.107: not in the card
            if ([v.accessibilityIdentifier isEqualToString:@"cld.musicRow"]) continue;   // 2.1.110: the music row is under it
            BOOL leaf = [v isKindOfClass:UILabel.class] || [v isKindOfClass:UICollectionViewCell.class] || [v isKindOfClass:UIControl.class]
                     || [NSStringFromClass(v.class) hasPrefix:@"TTT"];
            if (leaf && v.bounds.size.width > 4 && v.bounds.size.height > 4) {
                CGRect r = CLDDrawnRect(v, header, 0);
                if (CGRectIsNull(r)) continue;
                if (part == adv) r.origin.y -= footUp;   // where it is about to be
                u = CGRectUnion(u, r);
                if (CGRectGetMaxY(r) >= lowEnd) { lowEnd = CGRectGetMaxY(r); lowText = [v isKindOfClass:UILabel.class]; }
                if (part == adv) chips = CGRectUnion(chips, r); else words = CGRectUnion(words, r);
                continue;
            }
            [q addObjectsFromArray:v.subviews];
        }
    }
    if (CGRectIsNull(u) || u.size.height < 12) { keepLift(); plate.hidden = YES; return; }
    UIView *cta = CLDCompView(CLDSafeKV(comp, @"ctaComponent"));
    UIView *box = CLDSafeKV(CLDSafeKV(comp, @"ctaComponent"), @"containerView");
    if ([box isKindOfClass:UIView.class]) cta = box;
    if (cta && !cta.hidden && [cta isDescendantOfView:header]) {
        CGRect cr = [cta convertRect:cta.bounds toView:header];
        // 23.12 (owner: «отступы в новом виде профиля у описания и капсул как в эталоне должны быть»): the reference's card by
        // its own numbers (ProfileMd3.card) — 10 under the buttons, 14 above the first line, the chip row 6 under the last
        // one, 14 under the row (12 and 16 at the sides: CLDProfileSideExtra). TikTok's places are kept, each part is only
        // moved from there: the bio by one shift, the chip row by its own (they went by one, so the gap between them stayed
        // TikTok's).
        if (cr.size.height > 10 && CGRectGetMaxY(cr) < CGRectGetMinY(u)) {
            CGFloat first = CGRectGetMaxY(cr) + kCardUnder + kCardTop;
            CGRect lead = CGRectIsNull(words) ? chips : words;
            CGFloat lift = MAX(-14, MIN(28, CGRectGetMinY(lead) - first)), rowLift = lift;
            if (!CGRectIsNull(words) && !CGRectIsNull(chips) && CGRectGetMinY(chips) > CGRectGetMinY(words) + 4)
                rowLift = MAX(lift - 12, MIN(lift + 40, CGRectGetMinY(chips) - (CGRectGetMaxY(words) - lift + kCardGap)));
            for (UIView *part in @[bio ?: (UIView *)NSNull.null, adv ?: (UIView *)NSNull.null]) {
                if (![part isKindOfClass:UIView.class] || ![part isDescendantOfView:header]) continue;
                part.transform = CGAffineTransformMakeTranslation(0, part == adv ? -rowLift - footUp : -lift);
                objc_setAssociatedObject(part, kLiftKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            u = CGRectNull;
            if (!CGRectIsNull(words)) u = CGRectUnion(u, CGRectOffset(words, 0, -lift));
            if (!CGRectIsNull(chips)) u = CGRectUnion(u, CGRectOffset(chips, 0, -rowLift));
        }
    } else {
        keepLift();   // the buttons are not laid out yet: the bio stays where the last pass put it
        if ([bio isKindOfClass:UIView.class] && objc_getAssociatedObject(bio, kLiftKey)) u.origin.y += keptBio.ty;   // the card goes with it
    }
    if (footUp > 0 && [adv isKindOfClass:UIView.class] && [adv isDescendantOfView:header] && CGAffineTransformIsIdentity(adv.transform)) {
        adv.transform = CGAffineTransformMakeTranslation(0, -footUp);
        objc_setAssociatedObject(adv, kLiftKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    CGFloat W = header.bounds.size.width;
    // 24.12 (Saved 338012: «отступ снизу большой, хотя там ничего нету»): under a line of text there is the room of its own
    // descenders as well, so with words at the bottom the foot is 2 pt less and looks the same as the top
    CGFloat foot = lowText ? kCardFoot - 2 : kCardFoot;
    CGRect f = CGRectMake(kCardSide, CGRectGetMinY(u) - kCardTop, W - kCardSide * 2, u.size.height + kCardTop + foot);
    // never over the block above it (name, counters, avatar — the header's first child)
    UIView *top = header.subviews.firstObject;
    for (UIView *s in header.subviews) if (!s.hidden && s != plate && s.bounds.size.height > 40) { top = s; break; }
    if (top && CGRectGetMaxY(top.frame) + 6 > CGRectGetMinY(f) && CGRectGetMinY(u) > CGRectGetMaxY(top.frame)) {
        CGFloat t = CGRectGetMaxY(top.frame) + 6;
        f.size.height -= t - f.origin.y; f.origin.y = t;
    }
    // 2.1.14 (owner's photo: the card ran over the row of profile tabs): it ends inside the header, above TikTok's tabs.
    CGFloat lowest = header.bounds.size.height - 4;
    if (CGRectGetMaxY(f) > lowest && lowest - f.origin.y > 24) f.size.height = lowest - f.origin.y;
    (void)joined;   // the line is placed by CLDRecPlaque.x, under this card
    if (!plate) {
        plate = [UIView new];
        plate.userInteractionEnabled = NO;
        plate.layer.cornerCurve = kCACornerCurveContinuous;
        objc_setAssociatedObject(header, kBioPlateKey, plate, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    UIView *under = bio && [bio isDescendantOfView:header] ? bio : adv;
    while (under && under.superview != header) under = under.superview;
    // 25.12 (Saved 338629: an empty strip in the card where TikTok's chips are): the chip row can stand before the bio in the
    // header (the bio came later), and a card right under the bio covered it
    UIView *row = adv && [adv isDescendantOfView:header] ? adv : nil;
    while (row && row.superview != header) row = row.superview;
    if (row && under && [header.subviews indexOfObject:row] < [header.subviews indexOfObject:under]) under = row;
    if (plate.superview != header || (under && [header.subviews indexOfObject:plate] > [header.subviews indexOfObject:under])) {
        [plate removeFromSuperview];
        if (under) [header insertSubview:plate belowSubview:under]; else [header insertSubview:plate atIndex:0];
    }
    BOOL dark = header.traitCollection.userInterfaceStyle != UIUserInterfaceStyleLight;
    plate.frame = f;
    plate.layer.cornerRadius = 24;
    // A Material 3 surface: a little lighter than the page (darker in the light theme), a breath of the accent.
    UIColor *acc = CLDProfileAccentNow();
    CGFloat r = 0, g = 0, b = 0, a = 1;
    [acc getRed:&r green:&g blue:&b alpha:&a];
    // 2.1.117 (owner 09.12: «сделай цвет плашки описания в профиле более под акцент, а не белым»): a tonal container of the
    // accent (Material 3: the surface mixed with the primary colour) — 18 % of it over the dark page, 16 % over the light
    // one (was 6 % and 3 %: the light card was all but white)
    CGFloat k = dark ? 0.18 : 0.16, base = dark ? 0.11 : 0.97;
    plate.backgroundColor = [UIColor colorWithRed:base + (r - base) * k green:base + (g - base) * k blue:base + (b - base) * k alpha:dark ? 0.92 : 1];
    plate.hidden = NO;
    // 2.1.62 (owner's photo: a black box behind «+ Добавить колледж»): a container of TikTok's in the card painted with the
    // page's own colour (opaque black / white) showed as a box on the card. Such page-coloured containers inside the card
    // become clear; their chips keep their own colour.
    {
        static const void *kClearedKey = &kClearedKey;
        NSMutableArray<UIView *> *q = [NSMutableArray array];
        for (UIView *part in @[bio ?: (UIView *)NSNull.null, adv ?: (UIView *)NSNull.null])
            if ([part isKindOfClass:UIView.class] && [part isDescendantOfView:header]) [q addObject:part];
        for (int n = 0; q.count && n < 400; n++) {
            UIView *v = q.firstObject; [q removeObjectAtIndex:0];
            if (v.hidden || [NSStringFromClass(v.class) hasPrefix:@"CLD"]) continue;
            [q addObjectsFromArray:v.subviews];
            UIColor *bg = v.backgroundColor ?: (v.layer.backgroundColor ? [UIColor colorWithCGColor:v.layer.backgroundColor] : nil);
            CGFloat w = 0, al = 0, cr = 0, cg = 0, cb = 0;
            if (!bg) continue;
            // 2.1.130 (owner's photo 320538: a dark band behind «↓ Приложение» in the card): TikTok's page colour is an RGB
            // one (#161823-like), which getWhite: did not read, and the band is a single view; RGB colours are read too, by
            // luminance, and a wide leaf band (most of the card's width, a line high) counts as well.
            if ([bg getWhite:&w alpha:&al]) {}
            else if ([bg getRed:&cr green:&cg blue:&cb alpha:&al]) w = 0.2126 * cr + 0.7152 * cg + 0.0722 * cb;
            else continue;
            if (al < 0.95) continue;
            if (!((dark && w < 0.13) || (!dark && w > 0.95))) continue;
            CGRect r = [v convertRect:v.bounds toView:header];
            if (!CGRectContainsRect(CGRectInset(f, -2, -2), r)) continue;
            if (!v.subviews.count && !(r.size.width > f.size.width * 0.7 && r.size.height < 60)) continue;
            v.backgroundColor = UIColor.clearColor;
            v.layer.backgroundColor = nil;
            objc_setAssociatedObject(v, kClearedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            static int told;
            if (told++ < 6) CLDLog(@"profile look: dark plate cleared in the card — %@ %.0fx%.0f", NSStringFromClass(v.class), r.size.width, r.size.height);
        }
    }
    // 2.1.58 (owner's photo 2: «капсулы с тг, рекомендовано и т. д. при листании не должны выходить за капсулу»): the row of
    // chips (TikTok's own list, wider than the card) is cut at the card's sides, 10 pt in, like icons scrolled under a
    // folder's edge. The mask is on the component's container, which does not scroll.
    // 25.12: a row that is not in the card (nothing of it to be seen yet) is not cut by it: the card's edge hid it whole
    if (CGRectIsNull(chips)) {
        if ([adv isKindOfClass:UIView.class] && [adv.layer.mask.name isEqualToString:@"cld.chipsMask"]) adv.layer.mask = nil;
    } else if ([adv isKindOfClass:UIView.class] && [adv isDescendantOfView:header]) {
        CGRect inAdv = [header convertRect:f toView:adv];
        CALayer *m = adv.layer.mask;
        if (![m.name isEqualToString:@"cld.chipsMask"]) {
            m = [CALayer layer];
            m.name = @"cld.chipsMask";
            m.backgroundColor = UIColor.blackColor.CGColor;
            m.cornerCurve = kCACornerCurveContinuous;
            adv.layer.mask = m;
        }
        // 2.1.61 (owner: «капсулы должны обрезаться чётко по капсуле описания, а не раньше»): exactly the card, its round
        // corners too (it was 10 pt inside its sides).
        CGRect mf = inAdv;
        if (!CGRectEqualToRect(m.frame, mf) || m.cornerRadius != plate.layer.cornerRadius) {
            [CATransaction begin]; [CATransaction setDisableActions:YES];
            m.frame = mf; m.cornerRadius = plate.layer.cornerRadius;
            [CATransaction commit];
        }
    }
}

static void CLDLookApply(id comp) {
    @try {
        CLDApplySide(comp);
        UIView *header = CLDCompView(comp);
        if (!header) return;
        CLDHeaderParts *p = objc_getAssociatedObject(header, kPartsKey);
        if (!p) { p = [CLDHeaderParts new]; objc_setAssociatedObject(header, kPartsKey, p, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        p.comp = comp;
        CLDBioPlate(comp, header);
        UIView *cta = CLDCompView(CLDSafeKV(comp, @"ctaComponent"));
        UIView *box = CLDSafeKV(CLDSafeKV(comp, @"ctaComponent"), @"containerView");
        if ([box isKindOfClass:UIView.class]) cta = box;
        if (cta) CLDStyleButtons(cta);
    } @catch (__unused NSException *e) {}
}

// the mod's chips have just been put into the bio (CLDRecPlaque.x): the card is measured again in the same pass
void CLDProfileLookAgain(UIView *header) {
    CLDHeaderParts *p = objc_getAssociatedObject(header, kPartsKey);
    if (p.comp) CLDLookApply(p.comp);
}

%group Look
%hook TTKProfileHeaderViewComponent
- (void)updateUI {
    %orig;
    id me = self;
    CLDLookApply(me);
    dispatch_async(dispatch_get_main_queue(), ^{ CLDLookApply(me); });
}
%end

%hook TTKProfileHeaderView
- (void)layoutSubviews {
    %orig;
    CLDHeaderParts *p = objc_getAssociatedObject(self, kPartsKey);
    if (p.comp) CLDLookApply(p.comp);
}
%end

%hook TTKProfileCTAComponent
- (void)p_relayoutItems {
    %orig;
    @try {
        UIView *box = CLDSafeKV(self, @"containerView");
        if ([box isKindOfClass:UIView.class]) CLDStyleButtons(box);
    } @catch (__unused NSException *e) {}
}
%end
%end

#pragma mark - the grid under the header (always on)

static const void *kGridFixKey = &kGridFixKey;   // NSMutableDictionary {added, tries, before, off}

static UIView *CLDFindClass(UIView *root, NSString *name, int depth) {
    Class c = NSClassFromString(name);
    if (!c) return nil;
    NSMutableArray<UIView *> *level = [NSMutableArray arrayWithObject:root];
    for (int d = 0; d < depth && level.count; d++) {
        NSMutableArray *next = [NSMutableArray array];
        for (UIView *v in level) { if ([v isKindOfClass:c]) return v; [next addObjectsFromArray:v.subviews]; }
        level = next;
    }
    return nil;
}

static UIScrollView *CLDTabScroll(UIViewController *tab) {
    if (!tab.isViewLoaded) return nil;
    UIScrollView *best = nil;
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:tab.view];
    for (int n = 0; q.count && n < 120; n++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        if (v.hidden) continue;
        if ([v isKindOfClass:UICollectionView.class] && v.bounds.size.height >= 300) {
            if (!best || v.bounds.size.height > best.bounds.size.height) best = (UIScrollView *)v;
            continue;
        }
        [q addObjectsFromArray:v.subviews];
    }
    return best;
}

static void CLDGridGuard(UIViewController *vc) {
    if (!vc.isViewLoaded || !vc.view.window) return;
    UIView *container = CLDFindClass(vc.view, @"TTKProfileHeaderTopContainerView", 9);
    if (!container || container.hidden) return;
    UIWindow *win = vc.view.window;
    if (container.bounds.size.height > win.bounds.size.height * 0.9) return;   // not a header-sized view
    id tab = CLDSafeKV(container, @"currentViewController");
    if (![tab isKindOfClass:UIViewController.class]) return;
    UIScrollView *sv = CLDTabScroll(tab);
    if (!sv || !sv.window || [container isDescendantOfView:sv]) return;
    NSMutableDictionary *st = objc_getAssociatedObject(sv, kGridFixKey);
    if ([st[@"off"] boolValue]) return;
    if (sv.isDragging || sv.isDecelerating || sv.isTracking) return;
    CGFloat top = -sv.adjustedContentInset.top;
    if (fabs(sv.contentOffset.y - top) > 1) return;   // only at rest at the top: then the header is in its own place
    CGFloat headerBottom = CGRectGetMaxY([container convertRect:container.bounds toView:nil]);
    CGFloat contentTop = [sv convertPoint:CGPointZero toView:nil].y;
    CGFloat diff = headerBottom - contentTop;
    if (!st) { st = [NSMutableDictionary dictionary]; objc_setAssociatedObject(sv, kGridFixKey, st, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    CGFloat added = [st[@"added"] doubleValue];
    NSInteger tries = [st[@"tries"] integerValue];
    if (st[@"before"] && diff > 12 && diff >= [st[@"before"] doubleValue] - 2) {
        // The last raise did not help (the header moved down with the grid): take it back, never again here.
        UIEdgeInsets in = sv.contentInset; in.top -= added; sv.contentInset = in;
        sv.contentOffset = CGPointMake(sv.contentOffset.x, -sv.adjustedContentInset.top);
        st[@"off"] = @YES; st[@"added"] = @0;
        CLDLog(@"profile grid: raising the inset did not help (%.0f pt), taken back", diff);
        return;
    }
    [st removeObjectForKey:@"before"];
    if (diff <= 12 || diff > 420 || tries >= 4) return;
    UIEdgeInsets in = sv.contentInset;
    in.top += diff;
    sv.contentInset = in;
    sv.contentOffset = CGPointMake(sv.contentOffset.x, -sv.adjustedContentInset.top);
    st[@"added"] = @(added + diff);
    st[@"tries"] = @(tries + 1);
    st[@"before"] = @(diff);
    CLDLog(@"profile grid: the first row was %.0f pt under the header, inset raised", diff);
}

static void CLDGridGuardSoon(UIViewController *vc) {
    __weak UIViewController *w = vc;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        @try { if (w) CLDGridGuard(w); } @catch (__unused NSException *e) {}
    });
}

%group Grid
%hook TTKProfileHomeViewController
- (void)viewDidLayoutSubviews { %orig; CLDGridGuardSoon((UIViewController *)self); }
%end
%hook TTKProfileOtherViewController
- (void)viewDidLayoutSubviews { %orig; CLDGridGuardSoon((UIViewController *)self); }
%end
%end

// 2.1.136 (owner, Saved 320567: «всё также не работает, что аватарка с другой стороны»; his log: «avatar side — no side /
// main view» while «ab force: … profileLeftAlign → on»): TikTok 48 decides the header once per profile page, in its page
// context (-cacheLeftAlignExp keeps isProfileLeftAlign / …Opt), from a reader the forced experiments do not reach; the
// header then stays centred and has no side and main view to swap. The context now answers «left-aligned» while the new
// look has a side chosen — TikTok builds its own header with the avatar beside the name, and the side code above moves it.
// TikTok's bio block pins each of its parts leftRightPadding in from both sides (-addComponentView:…, Masonry) and wraps
// the bio's text at the screen less 32 (-p_getContentMaxWidth, which its height and «ещё» fold come from); the chip row
// takes its sides from its list's section inset. All three move in by the same amount, so the text wraps inside the card
// and the row ends where the text does.
%group BioSides
%hook TTKProfileBIOComponent
- (double)leftRightPadding { return %orig + CLDProfileSideExtra(); }
%end
%hook TTKProfileBIOSignatureComponent
- (double)p_getContentMaxWidth {
    double w = %orig;
    CGFloat e = CLDProfileSideExtra();
    return w > 2 * e + 80 ? w - 2 * e : w;
}
%end
%hook TTKProfileAdvancedComponent
- (UIEdgeInsets)collectionView:(UICollectionView *)cv layout:(UICollectionViewLayout *)layout insetForSectionAtIndex:(NSInteger)section {
    UIEdgeInsets in = %orig;
    CGFloat e = CLDProfileSideExtra();
    in.left += e; in.right += e;
    return in;
}
%end
%end

// 23.12 (owner's photo, Saved 336680: the tops of the bio's first line cut off): TikTok holds the bio's lines at 17 pt (21 in
// its other layout) whatever the font; the app-wide font at the owner's size needs more, and what stood over the line fell
// outside the label. The line gets the font's own height. The same attributes measure the text, so the header grows with it.
// 24.12 (Saved 338011, 338012: the tops still cut): those attributes only measure. What is drawn gets its own paragraph style,
// with the same 17 pt, from TikTok's helper; both go through here now, and a line is as high as its tallest letter (a letter
// or an emoji from another face stands higher than the font itself).
static CGFloat CLDBioLineNeed(NSAttributedString *a, UIFont *f) {
    CGFloat need = MAX(f.lineHeight, CLDFontAdjusted(f).lineHeight);
    if (a.length) {
        CTLineRef line = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)a);
        if (line) {
            CGFloat up = 0, down = 0;
            CTLineGetTypographicBounds(line, &up, &down, NULL);
            CFRelease(line);
            if (up + down > need + 1.5) need = MIN(up + down, need * 1.8);
        }
    }
    return ceil(need);
}
static NSParagraphStyle *CLDBioRoomyStyle(NSParagraphStyle *p, CGFloat need) {
    if (![p isKindOfClass:NSParagraphStyle.class] || p.maximumLineHeight <= 0 || need <= p.maximumLineHeight + 0.5) return nil;
    NSMutableParagraphStyle *mine = [p mutableCopy];
    mine.maximumLineHeight = need;
    mine.minimumLineHeight = MAX(p.minimumLineHeight, need - 0.0001);
    return mine;
}
%group BioDrawn
%hook TTKProfileBioSignatureMentionHelper
+ (id)p_applyBasicAttributesTo:(id)text {
    id made = %orig;
    if (![made isKindOfClass:NSAttributedString.class] || ![(NSAttributedString *)made length]) return made;
    NSAttributedString *a = made;
    UIFont *f = [a attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL];
    if (![f isKindOfClass:UIFont.class]) return made;
    NSParagraphStyle *mine = CLDBioRoomyStyle([a attribute:NSParagraphStyleAttributeName atIndex:0 effectiveRange:NULL], CLDBioLineNeed(a, f));
    if (!mine) return made;
    NSMutableAttributedString *m = [a mutableCopy];
    [m addAttribute:NSParagraphStyleAttributeName value:mine range:NSMakeRange(0, m.length)];
    return m;
}
%end
%end
%group BioLines
%hook TTKProfileBIOSignatureComponent
- (id)p_getFontAttributes {
    NSDictionary *d = %orig;
    if (![d isKindOfClass:NSDictionary.class]) return d;
    UIFont *f = d[NSFontAttributeName];
    if (![f isKindOfClass:UIFont.class]) return d;
    NSParagraphStyle *mine = CLDBioRoomyStyle(d[NSParagraphStyleAttributeName], CLDBioLineNeed(nil, f));
    if (!mine) return d;
    NSMutableDictionary *m = [d mutableCopy];
    m[NSParagraphStyleAttributeName] = mine;
    return m;
}
%end
%end

%group LeftAlign
%hook TTKProfilePageContext
- (BOOL)isProfileLeftAlign {
    if (CLDLookOn() && CLDAvatarSide() != 0) { static int n; if (n++ < 2) CLDLog(@"profile look: page context left-aligned (was %d)", %orig); return YES; }
    // 24.12 (Saved 337338: «я выбрал, чтобы был старый вид профиля, что с ним»): with the look off TikTok's server answered for
    // itself and gave some accounts its own trial header (avatar on the right, counters run together). The old look is the
    // centred one: the flags had asked for it since 2.1.126, the page context did not.
    return NO;
}
- (BOOL)isProfileLeftAlignOpt {
    return CLDLookOn() && CLDAvatarSide() != 0;
}
%end
%end

%ctor {
    if (CLDModDisabled()) return;
    {
        Class pc = NSClassFromString(@"TTKProfilePageContext");
        BOOL ok = pc != Nil;
        for (NSString *sel in @[@"isProfileLeftAlign", @"isProfileLeftAlignOpt"]) {
            Method m = pc ? class_getInstanceMethod(pc, NSSelectorFromString(sel)) : NULL;
            const char *t = m ? method_getTypeEncoding(m) : NULL;
            if (!t || (t[0] != 'B' && t[0] != 'c')) ok = NO;
        }
        if (ok) %init(LeftAlign);
        else CLDLog(@"profile look: no page context to left-align in this TikTok");
    }
    if (NSClassFromString(@"TTKProfileHeaderViewComponent") && NSClassFromString(@"TTKProfileHeaderView") && NSClassFromString(@"TTKProfileCTAComponent")) {
        BOOL ok = class_getInstanceMethod(NSClassFromString(@"TTKProfileHeaderViewComponent"), @selector(updateUI))
               && class_getInstanceMethod(NSClassFromString(@"TTKProfileCTAComponent"), NSSelectorFromString(@"p_relayoutItems"));
        if (ok) %init(Look);
    }
    if (NSClassFromString(@"TTKProfileHomeViewController") && NSClassFromString(@"TTKProfileOtherViewController")) %init(Grid);
    {
        // each method as this TikTok has it: a double, a double, four doubles
        Method lr = class_getInstanceMethod(NSClassFromString(@"TTKProfileBIOComponent"), NSSelectorFromString(@"leftRightPadding"));
        Method mw = class_getInstanceMethod(NSClassFromString(@"TTKProfileBIOSignatureComponent"), NSSelectorFromString(@"p_getContentMaxWidth"));
        Method si = class_getInstanceMethod(NSClassFromString(@"TTKProfileAdvancedComponent"), @selector(collectionView:layout:insetForSectionAtIndex:));
        const char *a = lr ? method_getTypeEncoding(lr) : NULL, *b = mw ? method_getTypeEncoding(mw) : NULL, *c = si ? method_getTypeEncoding(si) : NULL;
        Method fa = class_getInstanceMethod(NSClassFromString(@"TTKProfileBIOSignatureComponent"), NSSelectorFromString(@"p_getFontAttributes"));
        const char *ft = fa ? method_getTypeEncoding(fa) : NULL;
        if (ft && ft[0] == '@') %init(BioLines);
        Method dr = class_getClassMethod(NSClassFromString(@"TTKProfileBioSignatureMentionHelper"), NSSelectorFromString(@"p_applyBasicAttributesTo:"));
        const char *dt = dr ? method_getTypeEncoding(dr) : NULL;
        if (dt && dt[0] == '@') %init(BioDrawn);
        if (a && b && c && a[0] == 'd' && b[0] == 'd' && strncmp(c, "{UIEdgeInsets=dddd}", 19) == 0) %init(BioSides);
        else CLDLog(@"profile look: bio side padding not found in this TikTok (%s / %s / %s)", a ?: "-", b ?: "-", c ?: "-");
    }
}
