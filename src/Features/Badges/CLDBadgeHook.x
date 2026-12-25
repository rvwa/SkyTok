// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// Badges + coloured nicknames: comment rows, feed author line, profile header.
//
// Surfaces (class-dump 47.5.0):
//   Comments  _TtC17TikTokCommentImpl18TTKCommentItemView (Swift)
//               -layoutSubviews → comment.author; usernameView.exposedUserNameLabel is
//               recoloured and the badge row goes right after it. AWECommentPanelCell
//               (older cell, nameLabel) is kept for reply/other lists that still use it.
//   Feed      AWEPlayInteractionAuthorElement → viewModel.model.author, style stashed on
//               authorButton (AWEPlayInteractionAuthorUserNameButton). The badge row sits
//               after authorLabel and the element's timeStampLabel ("· 18h ago") is
//               shifted right by the row's width, so the line reads name · badges · date.
//   Profile   TTKProfileHomeViewController / TTKProfileOtherViewController
//               -viewDidLayoutSubviews → `user`; the nickname label (text == nickname,
//               also as a button title) is recoloured, the badge row goes after the
//               "@handle" label, and the header avatar gets the avatar shape.
//   Anywhere else (likes / followers / following / friends lists, reposts, search…):
//             any single-line UILabel whose text is a styled user's display name gets the
//             nick gradient and a badge row after its text (CLDRegistry learns the names,
//             also from every AWEUserModel TikTok fills in, so renames are picked up).
// 24.12 (owner: «возьми то, где и как отображаются бейджи, с эталона… полностью возьми этот механизм»): the badges are part of
// the name everywhere, the profile included (after the nickname, not after the @handle): CLDNameTail.h. The name's label is
// wider by them, so TikTok measures and moves them with the name. Only where a label gets no such room (a fixed frame) does
// the row stand beside the text, as before (CLDPlaceBesideIn). Gated by feature.badges. Styles come from CLDRegistry.
//
// VERIFY ON DEVICE: the feed date shift assumes the date label sits on the name's line.
#import "CLDFront.h"
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDSafeKV.h"
#include <malloc/malloc.h>
#import "CLDSettings.h"
#import "CLDLogger.h"
#import "CLDRegistry.h"
#import "CLDBadgeView.h"
#import "CLDLeash.h"
#import "CLDTheme.h"
#import "CLDAvatarHook.h"
#import "CLDLoc.h"
#import "CLDWhose.h"
#import "CLDNameTail.h"

static const void *kStyleKey = &kStyleKey;
static const void *kBadgeKey = &kBadgeKey;
static const void *kOrigColorKey = &kOrigColorKey;
static const void *kTimeKey = &kTimeKey;
static const void *kScanKey = &kScanKey;
static const void *kHandledKey = &kHandledKey;   // label decorated by a surface-specific hook
static const void *kNickStyleKey = &kNickStyleKey; // style whose nick colour the label wears
static const void *kNickSizeKey = &kNickSizeKey;   // label size the gradient was drawn for
// 2.1.61 (owner: «градиент юзернейма не меняется до перезагрузки приложения»): a label kept the style it was given and
// wore that copy on every later layout. Each change of names, colours or gradients makes a new generation; a label of an
// older one asks the registry again.
static const void *kNickGenKey = &kNickGenKey;
static NSUInteger gStyleGen = 1;
static const void *kNickTextKey = &kNickTextKey;   // the text it had then (a reused cell shows someone else)
static const void *kNameUIDKey = &kNameUIDKey;     // generic path: the uid this label's text names
static NSString * const kNobodyYet = @"?";         // a styled name whose row has not said whose it is
static const void *kNameSeenKey = &kNameSeenKey;   // the text that answer was given for
static const void *kNickWaitKey = &kNickWaitKey;   // the label is dressed for a name TikTok has still to write
static const void *kAuthorNickKey = &kAuthorNickKey; // feed author button: the nickname its style was made for
static const CGFloat kBadgeH = 20.0;   // 0.45: bigger glyph badges (owner, photo 14)
static const CGFloat kBadgeGap = 6.0;   // 19.12: a thin space and 3 pt after the name, as the reference (331892)

static id CLDValue(id obj, NSString *key) {
    if (!obj) return nil;
    return CLDSafeKV(obj, key);
}

static CLDUserStyle *CLDStyleFor(id user) {
    if (!user || ![CLDSettings.shared boolForKey:@"feature.badges"]) return nil;
    return [CLDRegistry.shared styleForUser:user];
}

// Every nick colour we hand out is tagged, so it is never taken for a label's own colour.
// 0.13 saved a colour TikTok re-applied from the label (our gradient) as "the original";
// restoring it then painted the gradient on whoever the reused cell showed next — the
// "every second nick in the feed is coloured" bug.
static const void *kOurColorKey = &kOurColorKey;
static UIColor *CLDMarkOurs(UIColor *c) {
    if (c) objc_setAssociatedObject(c, kOurColorKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return c;
}
static BOOL CLDIsOurs(UIColor *c) {
    if (![c isKindOfClass:UIColor.class]) return NO;
    return objc_getAssociatedObject(c, kOurColorKey) || CGColorGetPattern(c.CGColor) != NULL;
}

// A label's place in the UI (its class and the two above): the colour TikTok gives such
// labels, for when a label's own original is not known.
static NSMutableDictionary<NSString *, UIColor *> *gOrigByKind;
static NSString *CLDKindOf(UIView *l) {
    return [NSString stringWithFormat:@"%@/%@/%@", NSStringFromClass(l.class), NSStringFromClass(l.superview.class),
            NSStringFromClass(l.superview.superview.class)];
}
static void CLDNoteOrig(UIView *l, UIColor *c) {
    if (!c || CLDIsOurs(c)) return;
    if (!gOrigByKind) gOrigByKind = [NSMutableDictionary dictionary];
    gOrigByKind[CLDKindOf(l)] = c;
}

// Display names compared the way the profile header is matched: case, spacing, the
// account-switch arrow and invisible marks do not count.
static NSString *CLDLoose(NSString *s);

// 2.1.23 (owner: «сделай градиент ника более насыщенным»): every nick colour is painted a little richer — saturation up
// by about a quarter, greys and near-whites left alone (they have no hue to lift). Plain maths, no UIColor (UIColor
// factories go through the accent tint).
// 2.1.31 (owner: «цвета ников верни на прошлую версию, их расцветку и оттенок»): the colours are painted as they are again,
// as up to 2.1.22; the richer paint is kept below, unused.
static uint32_t CLDRich(uint32_t c) { return c & 0xFFFFFF; }
__attribute__((unused)) static uint32_t CLDRicher(uint32_t c) {
    CGFloat r = ((c >> 16) & 0xFF) / 255.0, g = ((c >> 8) & 0xFF) / 255.0, b = (c & 0xFF) / 255.0;
    CGFloat mx = MAX(r, MAX(g, b)), mn = MIN(r, MIN(g, b)), d = mx - mn;
    if (mx <= 0 || d < 0.04) return c & 0xFFFFFF;
    CGFloat s = d / mx, h;
    if (mx == r) h = fmod((g - b) / d, 6.0);
    else if (mx == g) h = (b - r) / d + 2.0;
    else h = (r - g) / d + 4.0;
    if (h < 0) h += 6.0;
    s = MIN(1.0, s * 1.28 + 0.04);
    CGFloat v = MIN(1.0, mx * 1.03), C = v * s, X = C * (1 - fabs(fmod(h, 2.0) - 1)), m = v - C, R = 0, G = 0, B = 0;
    switch ((int)floor(h) % 6) {
        case 0: R = C; G = X; break;
        case 1: R = X; G = C; break;
        case 2: G = C; B = X; break;
        case 3: G = X; B = C; break;
        case 4: R = X; B = C; break;
        default: R = C; B = X; break;
    }
    return ((uint32_t)lround((R + m) * 255) << 16) | ((uint32_t)lround((G + m) * 255) << 8) | (uint32_t)lround((B + m) * 255);
}
static NSArray<NSNumber *> *CLDRichStops(NSArray<NSNumber *> *stops) {
    NSMutableArray *out = [NSMutableArray arrayWithCapacity:stops.count];
    for (NSNumber *n in stops) [out addObject:@(CLDRich(n.unsignedIntValue))];
    return out;
}

// 2.1.7: the reference's nicks with three to five colours — every stop evenly across the text, the last one held to the end
// (22.12: two colours too, the colours exact and the paint straight across, as the reference draws it).
// 15.12 (owner, Saved 324993: «уменьши потребление памяти»): the nick's gradient pictures are drawn at 1x. A smooth gradient
// looks the same (its colour steps are as wide on screen either way), and the two caches (up to 160 pictures, each the
// text's width + 600 pt) took up to ~80 MB at 3x, ~9 MB now.
static UIGraphicsImageRendererFormat *CLDGradFormat(void) {
    static UIGraphicsImageRendererFormat *f;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        f = [UIGraphicsImageRendererFormat preferredFormat];
        f.scale = 1; f.opaque = NO;
        f.preferredRange = UIGraphicsImageRendererFormatRangeStandard;   // 8-bit colour: wide-range pixels take twice the room
    });
    return f;
}
// 24.12: `from`: where the text starts in its label (a centred name in a wide label began in the middle of its colours).
static UIColor *CLDGradientStopsColor(CGSize size, CGFloat from, NSArray<NSNumber *> *stops) {
    if (size.width < 2 || size.height < 2 || stops.count < 2) return nil;
    static NSCache<NSString *, UIColor *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; cache.countLimit = 64; });
    size = CGSizeMake(ceil(size.width), ceil(size.height));
    from = MAX(0, round(from));
    NSString *key = [NSString stringWithFormat:@"%.0f+%.0fx%.0f|%@", from, size.width, size.height, [stops componentsJoinedByString:@","]];
    UIColor *hit = [cache objectForKey:key];
    if (hit) return hit;
    size_t n = MIN(stops.count, (NSUInteger)8);
    CGFloat comps[32], locs[8];
    for (size_t i = 0; i < n; i++) {
        uint32_t c = stops[i].unsignedIntValue;
        comps[i * 4] = ((c >> 16) & 0xFF) / 255.0; comps[i * 4 + 1] = ((c >> 8) & 0xFF) / 255.0;
        comps[i * 4 + 2] = (c & 0xFF) / 255.0; comps[i * 4 + 3] = 1;
        locs[i] = n > 1 ? (CGFloat)i / (CGFloat)(n - 1) : 0;
    }
    CGFloat textW = size.width;
    CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
    CGGradientRef g = CGGradientCreateWithColorComponents(sp, comps, locs, n);
    CGColorSpaceRelease(sp);
    if (!g) return nil;
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(from + size.width + 600, size.height) format:CLDGradFormat()];
    UIImage *img = [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGContextDrawLinearGradient(ctx.CGContext, g, CGPointMake(from, 0), CGPointMake(from + textW, 0),
                                    kCGGradientDrawsBeforeStartLocation | kCGGradientDrawsAfterEndLocation);
    }];
    CGGradientRelease(g);
    UIColor *col = img ? CLDMarkOurs([UIColor colorWithPatternImage:img]) : nil;
    if (col) [cache setObject:col forKey:key];
    return col;
}

// Horizontal gradient as a pattern-image colour sized to the label (nil if size unknown).
// 22.12 (owner: «градиент… отображаться как там»): the reference's paint — the colours exactly as chosen, straight from the
// first letter to the last, the last colour held to the end. Gone: the colour boost (saturation ×1.28), the lighter band
// between two colours and the slant (2.1.5–2.1.31), and the glow round the nick (CLDNickGlow): the reference has none.
// 0.73 (owner: «в комментах градиент багается»): a pattern colour repeats its picture, so the picture reaches far past the
// text with the last colour held, and a label wider than its text never shows the gradient twice.
static UIColor *CLDGradientColor(CGSize size, CGFloat from, uint32_t c1, uint32_t c2) {
    if (size.width < 2 || size.height < 2) return nil;
    if (c1 != c2) return CLDGradientStopsColor(size, from, @[@(c1), @(c2)]);
    static NSCache<NSNumber *, UIColor *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; cache.countLimit = 32; });
    UIColor *hit = [cache objectForKey:@(c1)];
    if (hit) return hit;
    // 0.69 (owner: «добавь красный цвет ника»): plain CoreGraphics colours — UIColor factories go through the accent tint,
    // which turned TikTok's reds (and the nick's red with them) into the accent. A solid nick is a one-colour picture.
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(4, 4) format:CLDGradFormat()];
    UIImage *img = [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
        CGFloat comps[4] = { ((c1 >> 16) & 0xFF) / 255.0, ((c1 >> 8) & 0xFF) / 255.0, (c1 & 0xFF) / 255.0, 1 };
        CGColorRef col = CGColorCreate(sp, comps);
        CGContextSetFillColorWithColor(ctx.CGContext, col);
        CGContextFillRect(ctx.CGContext, CGRectMake(0, 0, 4, 4));
        CGColorRelease(col);
        CGColorSpaceRelease(sp);
    }];
    UIColor *c = CLDMarkOurs([UIColor colorWithPatternImage:img]);
    [cache setObject:c forKey:@(c1)];
    return c;
}

// A button's title label is recoloured by the button on every state change, so the
// colour goes through -setTitleColor:forState: there.
// Labels here may be UILabel, TUXLabel or YYLabel (a UIView with the same text API),
// so they are typed as UIView and talked to through respondsToSelector.
static BOOL gOurColor;   // CLDSetTextColor is running: not TikTok's own colour change
// Our UILabel hooks are running. -[UIButton titleLabel] builds the title label on first use
// and sets its text/colour from inside that getter — our hook asking the button for its
// titleLabel there recursed until the stack ran out (crash log 0.14, «Репосты» sheet:
// titleLabel → _updateTitleView → hook → titleLabel …). Nested calls do nothing.
static int gLabelHookDepth;
#define CLD_LABEL_HOOK_BEGIN if (gLabelHookDepth || gOurColor) return; gLabelHookDepth++;
#define CLD_LABEL_HOOK_END gLabelHookDepth--;

static void CLDSetTextColor(UIView *label, UIColor *c) {
    if (!c) return;
    gOurColor = YES;   // also keeps our label hooks out while the button builds its title
    UIButton *btn = [label.superview isKindOfClass:UIButton.class] ? (UIButton *)label.superview : nil;
    if (btn && btn.titleLabel == (id)label) {
        if (![[btn titleColorForState:UIControlStateNormal] isEqual:c] || ![[(id)label textColor] isEqual:c]) [btn setTitleColor:c forState:UIControlStateNormal];
    } else {
        // 0.94 (owner: «в комментариях у ников шрифт иногда ломается и тонкий»): TikTok's labels (TUXLabel) keep
        // the nick as attributed text with its own bold face; setting textColor makes them rebuild the text in
        // their default (regular) font. Only the colour attribute is changed now, every font stays TikTok's.
        NSAttributedString *at = nil;
        @try { at = [label respondsToSelector:@selector(attributedText)] ? [(id)label attributedText] : nil; } @catch (__unused NSException *e) {}
        NSRange whole = NSMakeRange(0, 0);
        // 23.12 (owner: «ники часто дёргаются, везде»): the plain effectiveRange ends with the first run, and a nick with an
        // emoji has several (the emoji's own font): the text was set anew at every drawing, which asked for the next one.
        id have = [at isKindOfClass:NSAttributedString.class] && at.length
            ? [at attribute:NSForegroundColorAttributeName atIndex:0 longestEffectiveRange:&whole inRange:NSMakeRange(0, at.length)] : nil;
        if (have && [have isEqual:c] && whole.length == at.length) { gOurColor = NO; return; }   // already ours: no redraw loop
        if ([at isKindOfClass:NSAttributedString.class] && at.length && [label respondsToSelector:@selector(setAttributedText:)]) {
            NSMutableAttributedString *m = [at mutableCopy];
            [m addAttribute:NSForegroundColorAttributeName value:c range:NSMakeRange(0, m.length)];
            @try { [(id)label setAttributedText:m]; } @catch (__unused NSException *e) {}
            // (textColor is NOT set: on TUXLabel that is exactly what rebuilds the text in the default font; a later
            // plain setText goes through our label hooks, which put the colour back.)
        } else if ([label respondsToSelector:@selector(setTextColor:)]) [(id)label setTextColor:c];
    }
    gOurColor = NO;
}

static NSString *CLDTextOf(UIView *v) {
    if (![v respondsToSelector:@selector(text)] || ![v respondsToSelector:@selector(setTextColor:)]) return nil;
    id t = nil;
    @try { t = [(id)v text]; } @catch (__unused NSException *e) {}
    if ([t isKindOfClass:NSAttributedString.class]) t = [(NSAttributedString *)t string];
    return [t isKindOfClass:NSString.class] ? t : nil;
}

// What a style paints on a nick, in words: the registry makes a new object at every question, so objects tell nothing.
static BOOL CLDDressesNick(CLDUserStyle *s) { return s.hasNickColor || s.nickFont.length; }
static NSString *CLDNickSig(CLDUserStyle *s) {
    if (!CLDDressesNick(s)) return @"-";
    return [NSString stringWithFormat:@"%@|%d|%x|%x|%d|%@|%@", s.uid ?: @"", s.hasNickColor, s.nickHex, s.nickHex2, s.nickGradient,
            [s.nickStops componentsJoinedByString:@","] ?: @"", s.nickFont ?: @""];
}

// Colour `label` for `style`; with no nick colour, put back the app's colour we replaced
// (feed/profile/comment views are reused for other users).
void CLDNickSheen(UIView *label, BOOL want, NSArray<NSNumber *> *stops);
void CLDNickSheenSpeed(UIView *label, BOOL want, NSArray<NSNumber *> *stops, double secs);
void CLDNickParticles(UIView *label, BOOL want, NSArray<NSNumber *> *stops);   // CLDNickFX.m (2.1.25)
void CLDApplyNickFont(UIView *label, NSString *fid);   // CLDNickFont.m (2.1.78)
void CLDApplyNickFontOnly(UIView *label, NSString *fid);
void CLDNickFontSweep(UIView *label);
UIFont *CLDNickFontInstead(UIView *label, UIFont *theirs, NSString *fid);
UIFont *CLDNickFont(NSString *fid, CGFloat size);
CGFloat CLDNickFontScale(NSString *fid);
// The paint of a name `text` big that starts `from` points into its label: the colours of its account exactly as chosen, from
// the first letter to the last (CLDNoticeNames.x writes names into sentences with it). nil: no colours of its own.
UIColor *CLDNickPaint(CGSize text, CGFloat from, CLDUserStyle *style) {
    if (!style.hasNickColor) return nil;
    UIColor *c = nil;
    CGSize sz = CGSizeMake(MAX(text.width, 2), MAX(text.height, 2));
    if (style.nickGradient)
        c = style.nickStops.count > 2 ? CLDGradientStopsColor(sz, from, style.nickStops) : CLDGradientColor(sz, from, style.nickHex, style.nickHex2);
    // One colour: the same pattern paint, never tinted (see above).
    if (!c) c = CLDGradientColor(CGSizeMake(4, 4), 0, style.nickHex, style.nickHex);
    return c ?: CLDMarkOurs([CLDTheme colorFromHex:style.nickHex]);
}
// What the colours were laid out for: the label's size and what its badges take of it.
static NSValue *CLDNickPlace(UIView *label) {
    CGRect r = { CGPointZero, label.bounds.size };
    if ([label isKindOfClass:UILabel.class]) r.origin.x = CLDTailTaken((UILabel *)label);
    return [NSValue valueWithCGRect:r];
}
static void CLDApplyNickTo(UIView *label, CLDUserStyle *style) {
    if (![label isKindOfClass:UIView.class] || ![label respondsToSelector:@selector(setTextColor:)]) return;
    if (!style && [label isKindOfClass:UILabel.class] && CLDTailWear((UILabel *)label, nil, nil, nil)) CLDTailMoved((UILabel *)label);   // nobody's name: no badges in it
    // 2.1.19: the nickname's own colours flow (no white band); a two-colour nick flows between its two colours.
    NSArray<NSNumber *> *flow = CLDRichStops(style.nickStops.count > 2 ? style.nickStops
                              : @[@(style.nickHex), @(style.nickHex2 ?: style.nickHex)]);
    // 2.1.69 (owner: «посмотри, как рисуется градиент ника в эталоне, сделай так же»; «эмодзи в нике при градиенте становятся
    // квадратом»): the reference paints the gradient into the text colour only, still. The flowing band over the label
    // (a mask made from a snapshot of the label, emoji boxes and all) is gone: the letters take the gradient, emoji keep
    // their own colours, and nothing redraws the nick every frame.
    @try { CLDNickSheenSpeed(label, NO, flow, style.nickFlow); } @catch (__unused NSException *e) {}
    @try { CLDNickParticles(label, style.hasNickColor && style.nickGradient, flow); } @catch (__unused NSException *e) {}
    UIColor *orig = objc_getAssociatedObject(label, kOrigColorKey);
    objc_setAssociatedObject(label, kNickStyleKey, CLDDressesNick(style) ? style : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(label, kNickGenKey, @(gStyleGen), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(label, kNickSizeKey, CLDNickPlace(label), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(label, kNickTextKey, CLDDressesNick(style) ? CLDTextOf(label) : nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
    objc_setAssociatedObject(label, kNickWaitKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    @try { CLDApplyNickFont(label, style.nickFont); } @catch (__unused NSException *e) {}
    UIColor *cur = [label respondsToSelector:@selector(textColor)] ? [(id)label textColor] : nil;
    if (CLDIsOurs(orig)) orig = nil;   // a poisoned record from 0.13
    if (!style.hasNickColor) {
        // Back to TikTok's colour: the one we replaced, else (wearing ours with no record)
        // what TikTok gives labels in this place.
        UIColor *back = orig ?: (CLDIsOurs(cur) ? gOrigByKind[CLDKindOf(label)] : nil);
        if (CLDIsOurs(cur) && !back) back = UIColor.labelColor;
        if (back) CLDSetTextColor(label, back);
        objc_setAssociatedObject(label, kOrigColorKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    if (!orig && [cur isKindOfClass:UIColor.class] && !CLDIsOurs(cur)) {
        objc_setAssociatedObject(label, kOrigColorKey, cur, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CLDNoteOrig(label, cur);
    }
    // Across the letters of the name, in its own font and from where they start: not the label, not its badges.
    CGFloat from = 0, to = 0;
    if (style.nickGradient) CLDNameSpan(label, &from, &to);
    UIColor *color = CLDNickPaint(CGSizeMake(to - from, label.bounds.size.height), from, style);
    CLDSetTextColor(label, color);
}

// 23.12: a nick is dressed before TikTok measures its row, so the row has the right width from its first frame. The style
// waits on the label for the name `name`; the text TikTok sets next puts its colours on (CLDKeepNick).
static void CLDExpectNick(UIView *label, CLDUserStyle *style, NSString *name) {
    if (![label isKindOfClass:UILabel.class]) return;
    if (!CLDDressesNick(style) || !name.length) {
        if (objc_getAssociatedObject(label, kNickStyleKey) && !CLDNameIs(CLDTextOf(label), name)) CLDApplyNickTo(label, nil);
        return;
    }
    if (CLDNameIs(CLDTextOf(label), name)) { CLDApplyNickTo(label, style); return; }
    objc_setAssociatedObject(label, kNickStyleKey, style, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(label, kNickGenKey, @(gStyleGen), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(label, kNickTextKey, name, OBJC_ASSOCIATION_COPY_NONATOMIC);
    objc_setAssociatedObject(label, kNickWaitKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(label, kNickSizeKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CLDApplyNickFontOnly(label, style.nickFont);
}
// The same with the badges: the name TikTok is about to write is measured with all it carries.
static void CLDExpectName(UILabel *l, CLDUserStyle *style, NSString *name) {
    CLDExpectNick(l, style, name);
    if (CLDTailWear(l, style.badges, style.uid, name)) CLDTailMoved(l);
}

// Where the visible text of `label` ends, in `host` coordinates (a label is often
// wider than its text, so its frame edge is not where the badges belong).
static CGFloat CLDTextMaxX(UIView *label, UIView *host) {
    CGFloat to = 0;
    CLDNameSpan(label, NULL, &to);
    return [label convertPoint:CGPointMake(to, 0) toView:host].x;
}

// AWEUserNameLabel is a UIView wrapping the real UILabel (nameLabel) + a verified icon.
static UILabel *CLDInnerLabel(id v) {
    if ([v isKindOfClass:UILabel.class]) return v;
    id n = CLDValue(v, @"nameLabel");
    return [n isKindOfClass:UILabel.class] ? n : nil;
}

// End of the name as drawn — text, then the verified tick if it is shown — in host coords.
static CGFloat CLDNameEnd(id nameView, UIView *host) {
    UILabel *l = CLDInnerLabel(nameView);
    CGFloat x = l ? CLDTextMaxX(l, host) : 0;
    UIView *icon = [nameView isKindOfClass:UILabel.class] ? nil : CLDValue(nameView, @"iconImageView");
    if ([icon isKindOfClass:UIView.class] && icon.superview && !icon.hidden && icon.alpha > 0.01)
        x = MAX(x, CGRectGetMaxX([icon convertRect:icon.bounds toView:host]));
    return x;
}

// Badge height for the text it follows. 23.12 (owner: «размер и положение бейджей возьми с эталона»): exactly the size of the
// text, whatever it is (it was held to 12…22 pt, so the big name of a profile had small badges); a name UILabel shrinks to
// fit takes its badges down with it.
static CGFloat CLDBadgeHeightFor(UIView *label) {
    UIFont *f = [label respondsToSelector:@selector(font)] ? [(id)label font] : nil;
    if (![f isKindOfClass:UIFont.class]) {   // not a label with a font to ask: from its line's height
        CGFloat line = label.bounds.size.height;
        return line > 8 && line < 40 ? CLDPx(MAX(10, line / 1.2)) : 14;
    }
    CGFloat size = CLDLettersSize(f);
    if ([label isKindOfClass:UILabel.class] && ((UILabel *)label).adjustsFontSizeToFitWidth && ((UILabel *)label).numberOfLines == 1 && label.bounds.size.width > 8) {
        CGFloat w = CLDNameSize(label, CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX)).width;
        if (w > label.bounds.size.width + 0.5) size *= MAX(((UILabel *)label).minimumScaleFactor, label.bounds.size.width / w);
    }
    return CLDPx(MIN(40, MAX(10, size)));
}

// The row BESIDE the text, for a label that gives the badges no room of its own (CLDPlaceBadgesIn).
// Show the badges of `style` in `host` starting at x, centred on midY (host coords).
// The row is cached on `owner`; hidden when there is nothing to show. Returns its maxX
// (or x when hidden).
// maxX: where the room on this line ends (host coords); CGFLOAT_MAX = the host's edge.
// label: the text the row follows (sizes the row; nil = default height).
static CGFloat CLDPlaceBesideIn(id owner, UIView *host, CGFloat x, CGFloat midY, CGFloat maxX, CLDUserStyle *style, UIView *label) {
    CLDBadgeView *row = objc_getAssociatedObject(owner, kBadgeKey);
    NSArray<CLDBadgeDef *> *defs = style.badges;
    if (!defs.count || ![host isKindOfClass:UIView.class] || midY <= 0 || x <= 0) { row.hidden = YES; return x; }
    if (!row) {
        row = [[CLDBadgeView alloc] initWithFrame:CGRectZero];
        objc_setAssociatedObject(owner, kBadgeKey, row, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CLDLeash(owner, row);   // 23.12: a name TikTok threw away left its badges in the line, and the new name got none
    }
    BOOL shown = row.superview == host && !row.hidden && [row.ownerUID ?: @"" isEqualToString:style.uid ?: @""];
    if (row.superview != host) [host addSubview:row];
    [row applyBadges:defs];
    row.ownerUID = style.uid;
    CGFloat h = CLDBadgeHeightFor(label);
    CGFloat lead = CLDBadgeLead(h), room = MIN(maxX, host.bounds.size.width - 4) - (x + lead);
    CGFloat w = [row widthForHeight:h maxWidth:room];
    if (w <= 0) { row.hidden = YES; return x; }
    CGRect f = CGRectMake(CLDPx(x + lead), CLDBadgeTop(label, midY, h), w, h);
    // 2.1.78 (owner's photo 1: «если у двоих людей есть бейджи, они накладываются» — a reply line with both names): another
    // person's badges already on this spot of the line: these go after them
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithArray:host.subviews];
    for (int n = 0; q.count && n < 200; n++) {
        UIView *o = q.firstObject; [q removeObjectAtIndex:0];
        if (o == row || o.hidden || o.alpha < 0.05) continue;
        if (![o isKindOfClass:CLDBadgeView.class]) { if (o.subviews.count < 12) [q addObjectsFromArray:o.subviews]; continue; }
        CGRect of = [o convertRect:o.bounds toView:host];
        // 2.1.85 (owner: «в комментах двоятся бейджи часто»): the same person's badges already on this line (the name was
        // decorated twice, by the row and by its label): this second row is not shown
        if (style.uid.length && [((CLDBadgeView *)o).ownerUID isEqualToString:style.uid] && fabs(CGRectGetMidY(of) - CGRectGetMidY(f)) < h) {
            row.hidden = YES;
            return x;
        }
        if (!CGRectIntersectsRect(CGRectInset(of, -2, 0), f)) continue;
        CGFloat nx = CLDPx(CGRectGetMaxX(of) + lead);
        CGFloat nw = [row widthForHeight:h maxWidth:MIN(maxX, host.bounds.size.width - 4) - nx];
        if (nw <= 0) { row.hidden = YES; return x; }
        f = CGRectMake(nx, f.origin.y, nw, h);
    }
    BOOL fresh = !shown || row.bounds.size.width < 1;
    void (^put)(void) = ^{
        row.frame = f;
        CLDFront(host, row);
        row.hidden = NO;
        if (fresh) [row layoutIfNeeded];
    };
    // 23.12: a row that was not there stands in its place at once; put down inside TikTok's animation it flew in from the corner
    if (fresh) [UIView performWithoutAnimation:put];
    else if (!CGRectEqualToRect(row.frame, f) || row.hidden || host.subviews.lastObject != row) put();
    return CGRectGetMaxX(f);
}

// The badges of `style` after the name `label` shows: in the name itself, and beside it only where its label has a size of its
// own that leaves less room than there is on the line. Where they end, in `host`.
static CGFloat CLDPlaceBadgesIn(id owner, UIView *host, CGFloat x, CGFloat midY, CGFloat maxX, CLDUserStyle *style, UIView *label) {
    UILabel *l = [label isKindOfClass:UILabel.class] ? (UILabel *)label : nil;
    if (l) {
        if (CLDTailWear(l, style.badges, style.uid, CLDTextOf(l))) CLDTailMoved(l);
        CGFloat end = CLDTailSettle(l);
        if (end > 0) {
            CGFloat h = CLDBadgeHeightFor(l), out = MIN(maxX, host.bounds.size.width - 4) - x;
            if (!CLDTailShort(l) || out < CLDTailWidth(style.badges, h)) {
                CLDBadgeView *beside = objc_getAssociatedObject(owner, kBadgeKey);
                beside.hidden = YES;
                return [l convertPoint:CGPointMake(end, 0) toView:host].x;
            }
            CLDTailStepOut(l);
        }
    }
    CGFloat end = CLDPlaceBesideIn(owner, host, x, midY, maxX, style, label);
    if (l) CLDTailInstead(l, objc_getAssociatedObject(owner, kBadgeKey));   // the label's next layout may have the room
    return end;
}

// The nearest thing to the right of `x` on the line around midY (host coords): the room
// a badge row may take without covering it.
// 2.1.1 (owner's inbox dump: CLDBadgeView over the streak flame, ExpandedHitTestStackView ‹ ExpandedHitTestStackView):
// the flame is not the host's direct child — it sits in a stack that ALSO holds the name, so that stack starts
// left of x and was skipped. Containers that hold the name, or that straddle x, are now looked into (4 levels).
static void CLDRoomEndIn(UIView *host, UIView *v, UIView *skip, CGFloat x, CGFloat midY, CGFloat half, int depth, CGFloat *end) {
    for (UIView *s in v.subviews) {
        if (s == skip || s.hidden || s.alpha < 0.01 || [s isKindOfClass:CLDBadgeView.class]) continue;
        CGRect f = [v convertRect:s.frame toView:host];
        if (fabs(CGRectGetMidY(f) - midY) > half + f.size.height / 2.0) continue;   // another line
        BOOL holdsName = skip && [skip isDescendantOfView:s];
        if (!holdsName && CGRectGetMinX(f) >= x + 1) { *end = MIN(*end, CGRectGetMinX(f) - 4); continue; }
        if (depth > 0 && s.subviews.count && (holdsName || CGRectGetMaxX(f) > x + 1))
            CLDRoomEndIn(host, s, skip, x, midY, half, depth - 1, end);
    }
}
static CGFloat CLDRoomEnd(UIView *host, UIView *skip, CGFloat x, CGFloat midY, CGFloat half) {
    CGFloat end = host.bounds.size.width;
    CLDRoomEndIn(host, host, skip, x, midY, half, 4, &end);
    return end;
}

// `label`'s nearest ancestor with at least `need` points free after its text (the
// handle / list name often sits in a wrapper exactly as wide as the text, where a badge
// row has no room — or gets clipped).
static UIView *CLDRoomyHost(UIView *label, CGFloat need) {
    UIView *host = label.superview;
    for (int up = 0; host && up < 4; up++) {
        if (host.bounds.size.width - CLDTextMaxX(label, host) >= need || !host.superview) return host;
        // 2.1.89 (owner: «когда свое видео смотришь и там комментарии летят, может надпись от бейджей «3+» застыть»):
        // the badges of a name in a flying comment bubble stay inside the bubble — placed on the view under it, the
        // row stayed behind when the bubble flew off.
        if (CLDClassHas(host.class, @"Bubble")) return host;
        host = host.superview;
    }
    return host ?: label.superview;
}

static void CLDHideBadges(id owner) {
    CLDBadgeView *row = objc_getAssociatedObject(owner, kBadgeKey);
    row.hidden = YES;
}

#pragma mark - Comments

// The style is decided on the comment item (it has the comment) and stashed on its
// username row; the row places the badges itself, after ITS layout and after the name
// label's layout — TikTok positions "· Creator" and the name inside the row late, so
// placing from the item alone left the badges on stale frames (over "Creator", or a line up).
static const void *kRowStyleKey = &kRowStyleKey;

@interface CLDRowStyle : NSObject
@property (nonatomic, strong) CLDUserStyle *style;   // nil = no Claudetok style
@property (nonatomic, weak) id comment;              // 24.12: the comment TikTok wrote the name with, when it said so
@property (nonatomic) BOOL sure;
@end
@implementation CLDRowStyle @end

// Where the name's line ends: name, verified tick, "· Creator", collab/relation tags,
// reply arrow + name — everything drawn on that line, so badges cover none of it.
// Text views count to where their TEXT ends (a label is often wider than its text, and
// the name may be drawn by a view inside AWEUserNameLabel other than nameLabel); plain
// containers are only looked into, never counted by their (often full-width) frame.
// Every such thing as (its left edge, where it ends) in `out`.
static void CLDRowCollect(UIView *v, UIView *row, CGFloat midY, CGFloat half, int depth, NSMutableArray<NSValue *> *out, NSMutableArray<UIView *> *views) {
    for (UIView *s in v.subviews) {
        if (s.hidden || s.alpha < 0.01 || [s isKindOfClass:CLDBadgeView.class]) continue;
        CGRect f = [s convertRect:s.bounds toView:row];
        if (f.size.width < 1 || CGRectGetMinX(f) > row.bounds.size.width * 0.7) continue;   // like column
        if (fabs(CGRectGetMidY(f) - midY) > half + f.size.height / 2.0) continue;          // another line
        CGFloat end = -1;
        if (CLDTextOf(s).length) {
            if (fabs(CGRectGetMidY(f) - midY) <= half) {
                end = CLDTextMaxX(s, row);
                CLDBadgeView *in = [s isKindOfClass:UILabel.class] ? CLDTailRow((UILabel *)s) : nil;   // badges of its own
                if (in) end = MAX(end, CGRectGetMaxX([in convertRect:in.bounds toView:row]));
            }
            if (end >= 0) { [out addObject:[NSValue valueWithCGPoint:CGPointMake(CGRectGetMinX(f), end)]]; [views addObject:s]; }
            continue;
        }
        // "· Автор" / "· Создатель" / collab / relation tags: TTKCommentTagLabel draws its own text
        // (no UILabel text API), so it was missed and the badges covered it.
        if (CLDClassHas(s.class, @"TagLabel")) {
            if (fabs(CGRectGetMidY(f) - midY) <= half + 4) end = CGRectGetMaxX(f);
        } else if ([s isKindOfClass:UIImageView.class] && s.subviews.count == 0) {   // verified tick, tag icons
            if (fabs(CGRectGetMidY(f) - midY) <= half && f.size.width < 40) end = CGRectGetMaxX(f);
        } else {
            // A drawn pill with no text API ("Креатор" in the own-video header): a small
            // leaf that paints something, on this line.
            CGColorRef bg = s.layer.backgroundColor;
            if (s.subviews.count == 0 && f.size.width < 160 && f.size.height <= half * 2 + 12 &&
                ((bg && CGColorGetAlpha(bg) > 0.01) || s.layer.contents || s.layer.sublayers.count)) {
                if (fabs(CGRectGetMidY(f) - midY) <= half + 4) end = CGRectGetMaxX(f);
            } else {
                if (depth > 0) CLDRowCollect(s, row, midY, half, depth - 1, out, views);
                continue;
            }
        }
        if (end >= 0) { [out addObject:[NSValue valueWithCGPoint:CGPointMake(CGRectGetMinX(f), end)]]; [views addObject:s]; }
    }
}

// x → the end of the chain of things on the line that follow it, each starting at most
// `maxGap` after the previous one ends (CGFLOAT_MAX: everything on the line counts).
static void CLDRowScanGap(UIView *v, UIView *row, CGFloat midY, CGFloat half, int depth, CGFloat *x, CGFloat maxGap) {
    NSMutableArray<NSValue *> *items = [NSMutableArray array];
    CLDRowCollect(v, row, midY, half, depth, items, nil);
    [items sortUsingComparator:^NSComparisonResult(NSValue *a, NSValue *b) {
        CGFloat ax = a.CGPointValue.x, bx = b.CGPointValue.x;
        return ax < bx ? NSOrderedAscending : ax > bx ? NSOrderedDescending : NSOrderedSame;
    }];
    for (NSValue *it in items) {
        CGPoint p = it.CGPointValue;
        if (maxGap < CGFLOAT_MAX && p.x > *x + maxGap) break;   // sorted: the rest is farther away
        *x = MAX(*x, p.y);
    }
}

static void CLDRowScan(UIView *v, UIView *row, CGFloat midY, CGFloat half, int depth, CGFloat *x) {
    CLDRowScanGap(v, row, midY, half, depth, x, CGFLOAT_MAX);
}

// Vertical centre of the FIRST text line of `v`, in `host` coords (a two-line or padded
// label's frame centre is not where its name is).
static CGFloat CLDLineMidY(UIView *v, UIView *host) {
    CGRect f = [v convertRect:v.bounds toView:host];
    UIFont *font = [v respondsToSelector:@selector(font)] ? [(id)v font] : nil;
    if (![v isKindOfClass:UILabel.class] || ![font isKindOfClass:UIFont.class]) return CGRectGetMidY(f);
    CGFloat th = MIN(f.size.height, [v sizeThatFits:CGSizeMake(MAX(v.bounds.size.width, 1), CGFLOAT_MAX)].height);
    if (th <= font.lineHeight * 1.4) return CGRectGetMidY(f);   // one line, centred by UILabel
    return CGRectGetMidY(f) - th / 2.0 + font.lineHeight / 2.0;
}

// What really shows the name in a comment row: TikTok's name label when it is visible and
// laid out, else the topmost visible text in the row (the badges used to anchor to a
// hidden / empty label and landed over the name, a line up).
static UIView *CLDRowAnchor(UIView *row, UILabel *label) {
    if (label && !label.hidden && label.alpha > 0.01 && label.window && label.bounds.size.width >= 1 && CLDTextOf(label).length)
        return label;
    UIView *best = nil;
    CGRect bestF = CGRectNull;
    NSMutableArray<UIView *> *level = [row.subviews mutableCopy];
    for (int d = 0; d < 5 && level.count; d++) {
        NSMutableArray *next = [NSMutableArray array];
        for (UIView *v in level) {
            if (v.hidden || v.alpha < 0.01 || [v isKindOfClass:CLDBadgeView.class]) continue;
            CGRect f = [v convertRect:v.bounds toView:row];
            if (f.size.width >= 1 && f.size.height >= 1 && CLDTextOf(v).length &&
                (!best || CGRectGetMinY(f) < CGRectGetMinY(bestF) - 1 ||
                 (fabs(CGRectGetMinY(f) - CGRectGetMinY(bestF)) <= 1 && CGRectGetMinX(f) < CGRectGetMinX(bestF)))) {
                best = v; bestF = f;
                continue;
            }
            [next addObjectsFromArray:v.subviews];
        }
        level = next;
    }
    return best;
}

static CGFloat CLDRowEnd(UIView *row, id nameView, UIView *label) {
    CGRect lf = [label convertRect:label.bounds toView:row];
    CGFloat x = label == (id)CLDInnerLabel(nameView) ? CLDNameEnd(nameView, row) : CLDTextMaxX(label, row);
    CGFloat midY = CLDLineMidY(label, row), half = MAX(MIN(lf.size.height / 2.0, 12.0), 6.0);
    CLDRowScan(row, row, midY, half, 4, &x);
    // "· Создатель" / "· Автор" can live outside the username row, in the comment item.
    static Class itemCls;
    if (!itemCls) itemCls = NSClassFromString(@"_TtC17TikTokCommentImpl18TTKCommentItemView");
    UIView *item = row.superview;
    for (int up = 0; item && up < 4 && !(itemCls && [item isKindOfClass:itemCls]); up++) item = item.superview;
    if (item && itemCls && [item isKindOfClass:itemCls]) CLDRowScan(item, row, midY, half, 5, &x);
    return x;
}

static const void *kSettleKey = &kSettleKey;       // a settle pass is queued for this row
static const void *kLabelRowKey = &kLabelRowKey;   // name label → its row (weak box)

@interface CLDWeakBox : NSObject
@property (nonatomic, weak) id obj;
@end
@implementation CLDWeakBox @end

static void CLDPlaceRowBadgesNow(UIView *row);

// Placed now, and once more after the current layout pass: TikTok moves the name and
// "· Автор" after our hooks ran, which left the badges on stale frames.
static void CLDPlaceRowBadges(UIView *row) {
    CLDPlaceRowBadgesNow(row);
    if (objc_getAssociatedObject(row, kSettleKey)) return;
    objc_setAssociatedObject(row, kSettleKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak UIView *wr = row;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIView *r = wr;
        if (!r) return;
        objc_setAssociatedObject(r, kSettleKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        @try { CLDPlaceRowBadgesNow(r); } @catch (__unused NSException *e) {}
    });
}

static const void *kShiftedKey = &kShiftedKey;   // comment row → views moved right to make room (0.69)

static const void *kMutedKey = &kMutedKey;   // 2.1.130: TikTok's «Подписаться» / suggestion views hidden on this row
static void CLDUnshiftRow(UIView *row) {
    NSHashTable *t = objc_getAssociatedObject(row, kShiftedKey);
    for (UIView *v in t.allObjects) if (!CGAffineTransformIsIdentity(v.transform)) v.transform = CGAffineTransformIdentity;
    [t removeAllObjects];
    NSHashTable *m = objc_getAssociatedObject(row, kMutedKey);
    for (UIView *v in m.allObjects) if (v.alpha < 0.01) v.alpha = 1;
    [m removeAllObjects];
}

// 2.1.130 (owner, Saved 319223: «в комментах если предлагают подписаться на кого-то, эта надпись перекрывает значки»): a
// comment's name line can carry TikTok's follow offer and the reason it is suggested (TTKCommentUsernameView's
// followTextView / suggestion labels). They were taken for the reply's other name: moved by a transform that TikTok's next
// layout undid, over the badges. A line is a reply only when its reply label is up; the offer on the line of someone
// with badges is hidden while the badges show (the profile and its button are a tap away).
static BOOL CLDPartUp(id x) {
    if (![x isKindOfClass:UIView.class]) return NO;
    UIView *v = x;
    return !v.hidden && v.alpha > 0.01 && v.window && v.bounds.size.width > 1;
}
static BOOL CLDRowIsReply(UIView *row) {
    id l = CLDValue(row, @"replyUserLabel"), a = CLDValue(row, @"replyImageView");
    if (![l isKindOfClass:UIView.class] && ![a isKindOfClass:UIView.class]) return YES;   // an older row: as before
    // 2.1.136: the arrow alone also says so (TUXLabel may keep its text where -text does not show it)
    return (CLDPartUp(l) && CLDTextOf(l).length) || CLDPartUp(a);
}
static void CLDMuteOffers(UIView *row, CGFloat nameEnd, CGFloat midY, CGFloat half) {
    NSHashTable *m = objc_getAssociatedObject(row, kMutedKey);
    for (NSString *k in @[@"followTextView", @"swiftSuggestionReasonLabel", @"legacySuggestionReasonLabel"]) {
        id x = CLDValue(row, k);
        if (![x isKindOfClass:UIView.class]) continue;
        UIView *v = x;
        if (v.hidden || !v.window) continue;
        CGRect f = [v convertRect:v.bounds toView:row];
        if (CGRectGetMaxX(f) < nameEnd || fabs(CGRectGetMidY(f) - midY) > half + 8) continue;
        if (!m) { m = [NSHashTable weakObjectsHashTable]; objc_setAssociatedObject(row, kMutedKey, m, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        v.alpha = 0;
        [m addObject:v];
        static int told;
        if (told++ < 4) CLDLog(@"badges: comment line — TikTok's %@ hidden under the badges", k);
    }
}

static BOOL CLDIsTagText(UIView *v) {
    if (CLDClassHas(v.class, @"TagLabel")) return YES;
    NSString *t = [CLDTextOf(v) stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    return [t hasPrefix:@"·"] || [t hasPrefix:@"•"];   // «· Автор», «· Создатель»
}

// 0.69 (owner's photo: in a reply «vityaru ▸ .#.Zamdi | Patchy's n1 fan 🧸 [badge]» the badge was
// vityaru's): in a reply line the badges go right after the REPLIER's name (and its tick / «· Автор»),
// and the reply arrow with the other person's name moves right to make room (a transform: TikTok's
// layout is untouched, and the next pass starts from it again). NO when the line is not a reply.
static BOOL CLDPlaceReplyBadges(UIView *row, UIView *anchor, CGFloat nameEnd, CGFloat midY, CGFloat half, CLDUserStyle *style) {
    NSMutableArray<NSValue *> *pts = [NSMutableArray array];
    NSMutableArray<UIView *> *views = [NSMutableArray array];
    CLDRowCollect(row, row, midY, half, 4, pts, views);
    // 2.1.136 (owner's photo, Saved 320548: «AGYZO ▸ DoKeNeRi [значок]» — the replier's badge after the other person's
    // name): TikTok 48 names the parts of a reply (replyImageView = the arrow, replyUserLabel = the other name). Where they
    // are up, the other person's part starts there, whatever the text scan made of the line; a part the scan missed is
    // added so it moves too, and the replier's name cannot reach past the arrow.
    CGFloat named = CGFLOAT_MAX;
    for (NSString *k in @[@"replyImageView", @"replyUserLabel"]) {
        id x = CLDValue(row, k);
        if (!CLDPartUp(x)) continue;
        UIView *v = x;
        CGRect f = [v convertRect:v.bounds toView:row];
        if (fabs(CGRectGetMidY(f) - midY) > half + f.size.height / 2.0 + 4) continue;   // another line
        named = MIN(named, CGRectGetMinX(f));
        BOOL seen = NO;
        for (UIView *w in views) if (w == v || [v isDescendantOfView:w] || [w isDescendantOfView:v]) { seen = YES; break; }
        if (!seen) {
            CGFloat end = CLDTextOf(v).length ? CLDTextMaxX(v, row) : CGRectGetMaxX(f);
            [pts addObject:[NSValue valueWithCGPoint:CGPointMake(CGRectGetMinX(f), MAX(end, CGRectGetMinX(f) + 1))]];
            [views addObject:v];
        }
    }
    if (named < CGFLOAT_MAX && nameEnd > named - 2) nameEnd = MAX(0, named - 4);
    NSMutableArray<NSNumber *> *order = [NSMutableArray array];
    for (NSUInteger i = 0; i < pts.count && i < views.count; i++) {
        UIView *v = views[i];
        if (pts[i].CGPointValue.x >= nameEnd - 2 && v != anchor && ![v isDescendantOfView:anchor] && ![anchor isDescendantOfView:v])
            [order addObject:@(i)];
    }
    [order sortUsingComparator:^NSComparisonResult(NSNumber *a, NSNumber *b) {
        CGFloat ax = pts[a.unsignedIntegerValue].CGPointValue.x, bx = pts[b.unsignedIntegerValue].CGPointValue.x;
        return ax < bx ? NSOrderedAscending : ax > bx ? NSOrderedDescending : NSOrderedSame;
    }];
    NSInteger tail = -1;
    UIView *target = nil;
    if (named < CGFLOAT_MAX) {
        for (NSUInteger k = 0; k < order.count; k++)
            if (pts[order[k].unsignedIntegerValue].CGPointValue.x >= named - 1) { tail = (NSInteger)k; break; }
        id other = CLDValue(row, @"replyUserLabel");
        target = CLDPartUp(other) ? other : nil;
    } else {
        for (NSUInteger k = 0; k < order.count; k++) {
            UIView *v = views[order[k].unsignedIntegerValue];
            if (CLDTextOf(v).length && !CLDIsTagText(v)) { tail = (NSInteger)k; break; }
        }
        if (tail >= 0) {
            target = views[order[(NSUInteger)tail].unsignedIntegerValue];
            if (tail > 0) {   // the reply arrow: a picture right before the other person's name
                UIView *prev = views[order[(NSUInteger)tail - 1].unsignedIntegerValue];
                if (!CLDTextOf(prev).length && !CLDIsTagText(prev)) tail--;
            }
        }
    }
    {
        static int told;
        if (told++ < 6) CLDLog(@"badges: reply line — name ends %.0f, other part at %.0f, %lu parts, tail %ld", nameEnd,
                               named < CGFLOAT_MAX ? named : -1, (unsigned long)order.count, (long)tail);
    }
    if (tail < 0) return NO;
    CGFloat headEnd = nameEnd;
    for (NSInteger k = 0; k < tail; k++) headEnd = MAX(headEnd, pts[order[(NSUInteger)k].unsignedIntegerValue].CGPointValue.y);
    CGFloat tailStart = pts[order[(NSUInteger)tail].unsignedIntegerValue].CGPointValue.x, tailEnd = tailStart;
    for (NSUInteger k = (NSUInteger)tail; k < order.count; k++) tailEnd = MAX(tailEnd, pts[order[k].unsignedIntegerValue].CGPointValue.y);
    CGFloat limit = row.bounds.size.width - 8;
    CGFloat room = MAX(0, tailStart - headEnd) + MAX(0, limit - tailEnd);
    // 19.12 (owner, Saved 331535, 331605: «ники нигде не обрезаются»): the badges get only the room the line has; they no
    // longer take one chip's width by force and cut the other person's name to make it
    CGFloat end = CLDPlaceBesideIn(row, row, headEnd, midY, headEnd + room, style, anchor);
    if (end <= headEnd) return YES;   // nothing to show: the line stays as TikTok drew it
    CGFloat shift = MAX(0, end + 5 - tailStart);
    if (shift <= 0) return YES;
    NSHashTable *t = objc_getAssociatedObject(row, kShiftedKey);
    if (!t) { t = [NSHashTable weakObjectsHashTable]; objc_setAssociatedObject(row, kShiftedKey, t, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    for (NSUInteger k = (NSUInteger)tail; k < order.count; k++) {
        UIView *v = views[order[k].unsignedIntegerValue];
        v.transform = CGAffineTransformMakeTranslation(shift, 0);
        [t addObject:v];
    }
    (void)target;   // 19.12: the other person's name is never shortened any more (see above)
    return YES;
}

// 19.12 (owner's photo of the reference, Saved 331892: «красиво расположены бейджи»): on a plain (not reply) line the
// badges stand right after the nickname (and its tick), BEFORE «· Автор» / «· Создатель», which moves right to make room
// (a transform, as for replies: TikTok's layout is untouched). NO when the line has no such tag: the old place stands.
static BOOL CLDPlaceBadgesBeforeTag(UIView *row, UIView *anchor, CGFloat nameEnd, CGFloat midY, CGFloat half, CLDUserStyle *style) {
    NSMutableArray<NSValue *> *pts = [NSMutableArray array];
    NSMutableArray<UIView *> *views = [NSMutableArray array];
    CLDRowCollect(row, row, midY, half, 4, pts, views);
    NSMutableArray<NSNumber *> *order = [NSMutableArray array];
    for (NSUInteger i = 0; i < pts.count && i < views.count; i++) {
        UIView *v = views[i];
        if (pts[i].CGPointValue.x >= nameEnd - 2 && v != anchor && ![v isDescendantOfView:anchor] && ![anchor isDescendantOfView:v])
            [order addObject:@(i)];
    }
    [order sortUsingComparator:^NSComparisonResult(NSNumber *a, NSNumber *b) {
        CGFloat ax = pts[a.unsignedIntegerValue].CGPointValue.x, bx = pts[b.unsignedIntegerValue].CGPointValue.x;
        return ax < bx ? NSOrderedAscending : ax > bx ? NSOrderedDescending : NSOrderedSame;
    }];
    NSInteger tail = -1;
    for (NSUInteger k = 0; k < order.count; k++)
        if (CLDIsTagText(views[order[k].unsignedIntegerValue])) { tail = (NSInteger)k; break; }
    if (tail < 0) return NO;
    CGFloat headEnd = nameEnd;
    for (NSInteger k = 0; k < tail; k++) headEnd = MAX(headEnd, pts[order[(NSUInteger)k].unsignedIntegerValue].CGPointValue.y);
    CGFloat tailStart = pts[order[(NSUInteger)tail].unsignedIntegerValue].CGPointValue.x, tailEnd = tailStart;
    for (NSUInteger k = (NSUInteger)tail; k < order.count; k++) tailEnd = MAX(tailEnd, pts[order[k].unsignedIntegerValue].CGPointValue.y);
    CGFloat limit = row.bounds.size.width - 8;
    CGFloat room = MAX(0, tailStart - headEnd) + MAX(0, limit - tailEnd);
    CGFloat end = CLDPlaceBesideIn(row, row, headEnd + 2, midY, headEnd + 2 + room, style, anchor);
    if (end <= headEnd + 2) return YES;
    CGFloat shift = MAX(0, end + 3 - tailStart);
    if (shift <= 0) return YES;
    NSHashTable *t = objc_getAssociatedObject(row, kShiftedKey);
    if (!t) { t = [NSHashTable weakObjectsHashTable]; objc_setAssociatedObject(row, kShiftedKey, t, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    for (NSUInteger k = (NSUInteger)tail; k < order.count; k++) {
        UIView *v = views[order[k].unsignedIntegerValue];
        v.transform = CGAffineTransformMakeTranslation(shift, 0);
        [t addObject:v];
    }
    static int told;
    if (told++ < 4) CLDLog(@"badges: comment line — badges before the tag, tag moved %.0f", shift);
    return YES;
}

static BOOL CLDMeasureNickAgain(UILabel *l, NSString *nick);
static void CLDReplyOther(UIView *row, id comment, BOOL shown);
static void CLDPlaceRowBadgesNow(UIView *row) {
    CLDRowStyle *rs = objc_getAssociatedObject(row, kRowStyleKey);
    CLDUnshiftRow(row);
    if (!rs) return;
    id name = CLDValue(row, @"exposedUserNameLabel");   // AWEUserNameLabel
    UILabel *label = CLDInnerLabel(name);
    if (!label) { CLDHideBadges(row); return; }
    CLDReplyOther(row, rs.comment, YES);
    objc_setAssociatedObject(label, kHandledKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CLDWeakBox *box = objc_getAssociatedObject(label, kLabelRowKey);
    if (box.obj != row) {
        box = [CLDWeakBox new];
        box.obj = row;
        objc_setAssociatedObject(label, kLabelRowKey, box, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    NSString *face = label.font.fontName;
    CLDApplyNickTo(label, rs.style);
    if (rs.style.nickFont.length && face && ![label.font.fontName isEqualToString:face])   // learned after the row was measured
        CLDMeasureNickAgain(label, [NSString stringWithFormat:@"%@|%@", rs.style.nickFont, CLDTextOf(label) ?: @""]);
    // The badges are in the name: TikTok measures the row with them and puts the tick, «· Автор» and the other name after them.
    // A style that came after the row was measured waits beside the name until the row has measured it again.
    if (CLDTailWear(label, rs.style.badges, rs.style.uid, CLDTextOf(label)))
        CLDMeasureNickAgain(label, [NSString stringWithFormat:@"%@+%.0f", CLDTextOf(label) ?: @"", CLDTailAsked(label)]);
    UIView *anchor = CLDRowAnchor(row, label);
    if (!anchor) { CLDHideBadges(row); return; }   // nothing laid out yet
    if (anchor == label && CLDTailSettle(label) > 0) { CLDHideBadges(row); return; }
    CGFloat midY = CLDLineMidY(anchor, row);
    if (rs.style.badges.count) {
        CGRect lf = [anchor convertRect:anchor.bounds toView:row];
        CGFloat half = MAX(MIN(lf.size.height / 2.0, 12.0), 6.0);
        CGFloat nameEnd = anchor == (id)CLDInnerLabel(name) ? CLDNameEnd(name, row) : CLDTextMaxX(anchor, row);
        CLDMuteOffers(row, nameEnd, midY, half);
        if (CLDRowIsReply(row) && CLDPlaceReplyBadges(row, anchor, nameEnd, midY, half, rs.style)) return;
        if (!CLDRowIsReply(row) && CLDPlaceBadgesBeforeTag(row, anchor, nameEnd, midY, half, rs.style)) return;
    }
    // Leave the like column on the right alone.
    CLDPlaceBesideIn(row, row, CLDRowEnd(row, name, anchor), midY, row.bounds.size.width - 8, rs.style, anchor);
}

static void CLDNoteMissingNick(UIView *label, id author, NSString *where);
static void CLDBadgeCommentItem(UIView *item) {
    UIView *row = CLDValue(item, @"usernameView");
    if (![row isKindOfClass:UIView.class]) return;
    id comment = CLDValue(item, @"comment"), author = CLDValue(comment, @"author");
    // 24.12: a reused item takes its new comment before the row writes the new name; the name still there took the new
    // person's style. The comment TikTok wrote the name with decides (CLDRowExpects).
    CLDRowStyle *paired = objc_getAssociatedObject(row, kRowStyleKey);
    if (paired.sure && paired.comment && paired.comment != comment) { CLDPlaceRowBadges(row); return; }
    CLDUserStyle *style = nil;
    if (author) style = CLDStyleFor(author);
    else if ([CLDSettings.shared boolForKey:@"feature.badges"])
        // Replies may come without an author model; the avatar always knows the uid.
        style = [CLDRegistry.shared styleForUID:[CLDValue(CLDValue(item, @"avatarView"), @"userID") description]];
    CLDRowStyle *rs = [CLDRowStyle new];
    rs.style = style;
    rs.comment = comment;
    rs.sure = paired.sure && paired.comment == comment;
    objc_setAssociatedObject(row, kRowStyleKey, rs, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CLDPlaceRowBadges(row);
    if (author) { @try { CLDNoteMissingNick(CLDInnerLabel(CLDValue(row, @"exposedUserNameLabel")), author, @"item"); } @catch (__unused NSException *e) {} }
}

// 24.12 (the reference: both names of a reply carry their owner's looks): the person replied to is known by the id in the
// comment, never by the name. `shown`: what the label says once it is laid out; nil: the row is about to be written.
static void CLDReplyOther(UIView *row, id comment, BOOL shown) {
    UILabel *other = CLDValue(row, @"replyUserLabel");
    if (!comment || ![other isKindOfClass:UILabel.class]) return;
    NSString *uid = [CLDValue(comment, @"replyUserId") description], *name = shown ? CLDTextOf(other) : CLDValue(comment, @"replySubCommentNickname");
    CLDUserStyle *st = uid.length > 1 && [CLDSettings.shared boolForKey:@"feature.badges"] ? [CLDRegistry.shared styleForUID:uid] : nil;
    if (![name isKindOfClass:NSString.class] || !name.length || (shown && !CLDPartUp(other))) return;
    if (!st && !objc_getAssociatedObject(other, kHandledKey)) return;   // never dressed, nothing to take off
    objc_setAssociatedObject(other, kHandledKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (!shown) { CLDExpectName(other, st, name); return; }
    UIFont *before = other.font;
    CLDApplyNickTo(other, st);
    BOOL wider = CLDTailWear(other, st.badges, st.uid, name);
    if (wider) CLDTailMoved(other);
    else if (![other.font isEqual:before]) [row setNeedsLayout];
}

// The row is about to show `name` by the comment's author: the nick's font is on before the row is measured.
static void CLDRowExpects(UIView *row, NSString *name, id comment) {
    id author = CLDValue(comment, @"author");
    UILabel *l = CLDInnerLabel(CLDValue(row, @"exposedUserNameLabel"));
    CLDRowStyle *rs = [CLDRowStyle new];
    rs.style = CLDStyleFor(author);
    rs.comment = comment;
    rs.sure = author != nil;
    objc_setAssociatedObject(row, kRowStyleKey, rs, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CLDReplyOther(row, comment, NO);
    if (!author || !l || ![name isKindOfClass:NSString.class]) return;   // no author model: the item asks its avatar
    objc_setAssociatedObject(l, kHandledKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CLDTailCap(l, CGFLOAT_MAX);   // another line: what the last one could not give does not count
    CLDExpectName(l, rs.style, name);
}

// 19.12 (owner: «ники нигде не обрезаются»): in a reply TikTok shortens the other person's name when the first one takes more
// room. The badges give that room back: as many of them as the line has place for. YES: the row has to be laid out again.
static BOOL CLDReplyGives(UIView *row) {
    UILabel *l = CLDInnerLabel(CLDValue(row, @"exposedUserNameLabel")), *other = CLDValue(row, @"replyUserLabel");
    CGFloat asked = CLDTailAsked(l);
    if (asked <= 0 || ![other isKindOfClass:UILabel.class] || other.hidden || other.alpha < 0.01 || !CLDTextOf(other).length) return NO;
    CGFloat missing = CLDNameSize(other, CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX)).width - other.bounds.size.width;
    if (missing < 0.7) return NO;
    // Less than one mark is left: none when the other name is whole without it, and that one mark when the name is cut anyway.
    CGFloat one = CLDTailLeast(l, CLDLettersSize(l.font)) + 0.1, left = asked - missing;
    if (left < one) left = missing > asked + 0.7 ? one : 0;
    if (left > asked - 0.3 || !CLDTailCap(l, left)) return NO;
    NSString *name = CLDValue(row, @"username");
    if (![name isKindOfClass:NSString.class] || !name.length || ![row respondsToSelector:@selector(setUsername:)]) return NO;
    // the row forgets the name's width only when its name changes (CLDMeasureNickAgain)
    CLDRowStyle *rs = objc_getAssociatedObject(row, kRowStyleKey);
    ((void (*)(id, SEL, id))objc_msgSend)(row, @selector(setUsername:), nil);
    CLDExpectName(l, rs.style, name);
    CLDTailCap(l, left);
    ((void (*)(id, SEL, id))objc_msgSend)(row, @selector(setUsername:), name);
    return YES;
}

// A tap on a badge in a name: TikTok gives the whole name to the profile.
static UIView *CLDTailHit(UIView *box, UILabel *l, CGPoint p) {
    CLDBadgeView *row = CLDTailRow(l);
    if (!row || box.hidden || box.alpha < 0.01 || ![l isDescendantOfView:box]) return nil;
    CGPoint q = [box convertPoint:p toView:row];
    return [row pointInside:q withEvent:nil] ? row : nil;
}

%hook _TtC17TikTokCommentImpl18TTKCommentItemView
- (void)layoutSubviews {
    %orig;
    @try { CLDBadgeCommentItem((UIView *)self); } @catch (__unused NSException *e) {}
}
%end

// 23.12 (owner: «ники часто дёргаются, везде»): TikTok lays this row out by frames. A frame given to a view that carries our
// shift puts it short of its place by that shift, so every second pass moved «· Автор» and the other person's name over the
// nick, and the next one moved them back. The shift goes before TikTok's pass now and is put on again after it.
%hook _TtC17TikTokCommentImpl22TTKCommentUsernameView
- (void)configureWithUsername:(NSString *)name showVerifiedIcon:(BOOL)tick comment:(id)comment shouldAdaptForNowMemories:(BOOL)now cellWidth:(double)width isSubComment:(BOOL)sub {
    @try { CLDRowExpects((UIView *)self, name, comment); } @catch (__unused NSException *e) {}
    %orig;
}
- (void)layoutSubviews {
    @try { CLDUnshiftRow((UIView *)self); } @catch (__unused NSException *e) {}
    %orig;
    BOOL again = NO;
    @try { again = CLDReplyGives((UIView *)self); } @catch (__unused NSException *e) {}
    if (again) %orig;
    @try { CLDPlaceRowBadges((UIView *)self); } @catch (__unused NSException *e) {}
}
- (UIView *)hitTest:(CGPoint)p withEvent:(UIEvent *)e {
    UIView *badge = nil;
    @try {
        badge = CLDTailHit((UIView *)self, CLDInnerLabel(CLDValue(self, @"exposedUserNameLabel")), p);
        if (!badge) badge = CLDTailHit((UIView *)self, CLDValue(self, @"replyUserLabel"), p);
    } @catch (__unused NSException *x) {}
    return badge ?: %orig;
}
%end

static void CLDBadgeLayoutAuthorButton(UIView *button);

// 22.12 (owner's photo, Saved 335951: «тут не отображаются ники, цвета ников и т. д.» — the «Отправить» row of the share
// sheet: no names under four of the avatars, only a streak flame and its count under two; a styled account's name in
// plain white). A cell there (AWEIMShareAvatarUserCell) shows its name in an AWEUserNameLabel (nameLabel + the streak's
// iconImageView / countLabel) from its view model, whose share model knows the account (-toUserID, none for a group). No
// path of ours styled it (the generic one needs a user model it could read). Now:
//  - the nick's colours and font come from that uid, as in the chat list;
//  - a name that is missing on screen (no text, no width, see-through) is looked at once: the developer log gets its sizes
//    and flags (never the name), an empty label gets the model's name back and one with no width is measured again.
static const void *kShareSigKey = &kShareSigKey;
static const void *kShareMeasuredKey = &kShareMeasuredKey;
static id CLDGet(id o, NSString *key);
static void CLDShareCellName(UIView *cell, UIView *nameView) {
    if (!cell.window || ![nameView isKindOfClass:UIView.class]) return;
    UILabel *l = CLDInnerLabel(nameView);
    if (![l isKindOfClass:UILabel.class]) return;
    id el = CLDGet(cell, @"userElement") ?: CLDValue(cell, @"element");
    id vm = CLDValue(el, @"viewModel");
    id share = CLDGet(vm, @"shareModel");
    NSString *name = CLDGet(share, @"name");
    if (![name isKindOfClass:NSString.class]) name = nil;
    id count = CLDGet(share, @"participantsCount");
    BOOL group = [count respondsToSelector:@selector(unsignedLongLongValue)] && [count unsignedLongLongValue] > 1;
    NSString *uid = group ? nil : [CLDGet(share, @"toUserID") description];
    NSUInteger len = l.attributedText.length ?: l.text.length;
    CGFloat a = 1;
    if ([l.textColor isKindOfClass:UIColor.class] && !CLDIsOurs(l.textColor)) [l.textColor getWhite:NULL alpha:&a];
    BOOL clear = a < 0.05;
    if (name.length && (!len || l.bounds.size.width < 4 || l.hidden || l.alpha < 0.05 || clear)) {
        static int told;
        if (told < 6) {
            told++;
            CLDLog(@"share sheet name missing: text %lu of %lu, label %.0fx%.0f in %.0fx%.0f, hidden %d, alpha %.2f, colour alpha %.2f ours %d, lines %ld, font %@ %.1f, group %d",
                   (unsigned long)len, (unsigned long)name.length, l.bounds.size.width, l.bounds.size.height, nameView.bounds.size.width,
                   nameView.bounds.size.height, l.hidden, l.alpha, a, CLDIsOurs(l.textColor), (long)l.numberOfLines, l.font.fontName, l.font.pointSize, group);
        }
        if (!len) l.text = name;
        if (clear) l.textColor = UIColor.labelColor;
        // once per name shown in this label, after this layout pass (never from inside it)
        if (l.bounds.size.width < 4 && ![objc_getAssociatedObject(l, kShareMeasuredKey) isEqual:name]) {
            objc_setAssociatedObject(l, kShareMeasuredKey, name, OBJC_ASSOCIATION_COPY_NONATOMIC);
            __weak UIView *wv = nameView;
            __weak UILabel *wl = l;
            dispatch_async(dispatch_get_main_queue(), ^{
                UIView *v = wv;
                if (!v.window) return;
                [v setNeedsLayout];
                [v layoutIfNeeded];
                static int again;
                if (again++ < 6) CLDLog(@"share sheet name measured again: %.0fx%.0f", wl.bounds.size.width, wl.bounds.size.height);
            });
        }
    }
    CLDUserStyle *style = uid.length && [CLDSettings.shared boolForKey:@"feature.badges"] ? [CLDRegistry.shared styleForUID:uid] : nil;
    NSString *sig = [NSString stringWithFormat:@"%@|%@|%.0fx%.0f|%lu", uid ?: @"", CLDTextOf(l) ?: @"", l.bounds.size.width, l.bounds.size.height, (unsigned long)gStyleGen];
    if ([objc_getAssociatedObject(l, kShareSigKey) isEqual:sig]) return;
    objc_setAssociatedObject(l, kShareSigKey, sig, OBJC_ASSOCIATION_COPY_NONATOMIC);
    UIFont *before = l.font;
    if (CLDDressesNick(style) || objc_getAssociatedObject(l, kNickStyleKey)) CLDApplyNickTo(l, style);
    BOOL wider = CLDTailWear(l, style.badges, style.uid, CLDTextOf(l));
    // a nick font and the badges measure differently: the name view lays its parts (name, flame, count) out again
    if (wider) CLDTailMoved(l);
    else if (l.font != before && ![l.font isEqual:before]) [nameView setNeedsLayout];
}

%hook AWEUserNameLabel
- (void)layoutSubviews {
    %orig;
    static Class rowCls, authorCls, shareCls;
    if (!rowCls) rowCls = NSClassFromString(@"_TtC17TikTokCommentImpl22TTKCommentUsernameView");
    if (!authorCls) authorCls = NSClassFromString(@"AWEPlayInteractionAuthorUserNameButton");
    if (!shareCls) shareCls = NSClassFromString(@"AWEIMShareAvatarUserCell");
    UIView *row = ((UIView *)self).superview;
    for (int up = 0; row && up < 3; up++, row = row.superview) {
        @try {
            if (rowCls && [row isKindOfClass:rowCls]) { CLDPlaceRowBadges(row); break; }
            if (authorCls && [row isKindOfClass:authorCls]) { CLDBadgeLayoutAuthorButton(row); break; }
            if (shareCls && [row isKindOfClass:shareCls]) { CLDShareCellName(row, (UIView *)self); break; }
        } @catch (__unused NSException *e) {}
    }
}
- (UIView *)hitTest:(CGPoint)p withEvent:(UIEvent *)e {
    UIView *badge = nil;
    @try { badge = CLDTailHit((UIView *)self, CLDInnerLabel(self), p); } @catch (__unused NSException *x) {}
    return badge ?: %orig;
}
%end

// 22.12: the cause (Saved 326635, 331605, 336275) was the mod's own «shrink to fit»: TUXLabel's setter wiped the nickname
// (CLDLabelFit.h), and the row (TTKCommentUsernameView) kept the size it measured for the empty text, so the name put back
// stayed 0 pt wide. The row forgets that size only when its username changes: TikTok's own way to measure it again.
static const void *kNickAgainKey = &kNickAgainKey;
static BOOL CLDMeasureNickAgain(UILabel *l, NSString *nick) {
    static Class rowCls;
    if (!rowCls) rowCls = NSClassFromString(@"_TtC17TikTokCommentImpl22TTKCommentUsernameView");
    UIView *row = l.superview;
    for (int up = 0; row && up < 3 && !(rowCls && [row isKindOfClass:rowCls]); up++) row = row.superview;
    if (!rowCls || ![row isKindOfClass:rowCls] || ![row respondsToSelector:@selector(setUsername:)]) return NO;
    if ([objc_getAssociatedObject(l, kNickAgainKey) isEqual:nick]) return NO;   // once per name in this label
    objc_setAssociatedObject(l, kNickAgainKey, nick, OBJC_ASSOCIATION_COPY_NONATOMIC);
    __weak UIView *wrow = row;
    __weak UILabel *wl = l;
    dispatch_async(dispatch_get_main_queue(), ^{   // never from inside the layout pass that found it
        UIView *r = wrow;
        NSString *name = r.window ? CLDValue(r, @"username") : nil;
        if (![name isKindOfClass:NSString.class] || !name.length) return;
        ((void (*)(id, SEL, id))objc_msgSend)(r, @selector(setUsername:), nil);
        CLDRowStyle *rs = objc_getAssociatedObject(r, kRowStyleKey);
        if (rs && wl) CLDExpectName(wl, rs.style, name);   // measured in the face it will be drawn in, with its badges
        ((void (*)(id, SEL, id))objc_msgSend)(r, @selector(setUsername:), name);
        [r setNeedsLayout];
        [r.superview setNeedsLayout];
        static int told;
        if (told++ < 5) CLDLog(@"comment nick measured again: text %lu", (unsigned long)(wl.attributedText.length ?: wl.text.length));
    });
    return YES;
}
// A comment whose author has a nickname but whose name label shows nothing (empty, no width, hidden, see-through or in a
// clear colour) is written to the developer log — sizes and flags only, never the name — five times per launch.
static void CLDNoteMissingNick(UIView *label, id author, NSString *where) {
    static int n;
    if (![label isKindOfClass:UILabel.class] || !label.window) return;
    NSString *nick = CLDValue(author, @"nickname");
    if (![nick isKindOfClass:NSString.class] || !nick.length) return;
    UILabel *l = (UILabel *)label;
    CGFloat a = 1;
    if ([l.textColor isKindOfClass:UIColor.class]) [l.textColor getWhite:NULL alpha:&a];
    NSUInteger len = (l.attributedText.length ?: l.text.length);
    BOOL clear = [l.textColor isKindOfClass:UIColor.class] && a < 0.05 && !CLDIsOurs(l.textColor);
    if (len && l.bounds.size.width >= 4 && !l.hidden && l.alpha > 0.05 && !clear) return;
    if (n < 5) {
        CLDLog(@"comment nick missing (%@): text %lu of %lu, %.0fx%.0f, hidden %d, alpha %.2f, colour alpha %.2f ours %d, superview %@", where,
               (unsigned long)len, (unsigned long)nick.length, l.bounds.size.width, l.bounds.size.height, l.hidden, l.alpha, a,
               CLDIsOurs(l.textColor), NSStringFromClass(l.superview.class));
        n++;
    }
    // 19.12, 2.1.164 (owner: «ники в комментах перестали показываться»): what can be put back from THIS comment's own author
    // is put back — an empty name gets the author's nickname, a see-through colour that is not the mod's gets the
    // secondary label colour. Hidden or faded labels are left to TikTok (it fades them on purpose in some states).
    if (!len) l.text = nick;   // before it is measured again: the row measures what the label holds
    if (clear) l.textColor = UIColor.secondaryLabelColor;
    if ((!len || l.bounds.size.width < 4) && !l.hidden && !CLDMeasureNickAgain(l, nick) && !len) [l.superview setNeedsLayout];
}

static void CLDBadgeLayoutCell(id cell) {
    id author = CLDValue(CLDValue(cell, @"commentModel"), @"author");
    CLDUserStyle *style = CLDStyleFor(author);
    id name = CLDValue(cell, @"nameLabel");   // AWEUserNameLabel
    UILabel *nameLabel = CLDInnerLabel(name);
    @try { CLDNoteMissingNick(nameLabel, author, @"cell"); } @catch (__unused NSException *e) {}
    UIView *content = CLDValue(cell, @"contentView");
    if (![content isKindOfClass:UIView.class] || !nameLabel) { CLDHideBadges(cell); return; }
    CLDApplyNickTo(nameLabel, style);
    CGRect nf = [nameLabel convertRect:nameLabel.bounds toView:content];
    // After everything on the name's line (tick, «Креатор»/«Автор», reply arrow + name), up
    // to the like column: badges used to start right after the name and cover the tag.
    CGFloat midY = CLDLineMidY(nameLabel, content), half = MAX(MIN(nf.size.height / 2.0, 12.0), 6.0);
    CGFloat x = CLDNameEnd(name, content);
    CLDRowScanGap(content, content, midY, half, 5, &x, 30);
    CGFloat room = MIN(CLDRoomEnd(content, nil, x, midY, half), content.bounds.size.width - 8);
    CLDPlaceBadgesIn(cell, content, x, midY, room, style, nameLabel);
}

// Now and once more after this layout pass (the tag and the reply name are placed late).
static void CLDBadgeLayoutCellSettled(id cell) {
    CLDBadgeLayoutCell(cell);
    if (objc_getAssociatedObject(cell, kSettleKey)) return;
    objc_setAssociatedObject(cell, kSettleKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak id wc = cell;
    dispatch_async(dispatch_get_main_queue(), ^{
        id c = wc;
        if (!c) return;
        objc_setAssociatedObject(c, kSettleKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        @try { CLDBadgeLayoutCell(c); } @catch (__unused NSException *e) {}
    });
}

%hook AWECommentPanelCell
- (void)layoutNameLabel {
    %orig;
    @try { CLDBadgeLayoutCellSettled(self); } @catch (__unused NSException *e) {}
}
- (void)layoutSubviews {
    %orig;
    @try { if (objc_getAssociatedObject(self, kBadgeKey)) CLDBadgeLayoutCellSettled(self); } @catch (__unused NSException *e) {}
}
%end

// Replies (0.42): the same row, its own class.
%hook AWECommentPanelSubCell
- (void)layoutNameLabel {
    %orig;
    @try { CLDBadgeLayoutCellSettled(self); } @catch (__unused NSException *e) {}
}
- (void)layoutSubviews {
    %orig;
    @try { if (objc_getAssociatedObject(self, kBadgeKey)) CLDBadgeLayoutCellSettled(self); } @catch (__unused NSException *e) {}
}
%end

#pragma mark - Account check

// Strictly by account (owner, 0.18: «у рандомных людей градиент ника»): a display name alone
// never styles a label — namesakes of a styled user got the gradient. The label must sit
// next to a user model (on its cell / view / controller, or the video's author) whose uid is
// the styled uid and whose nickname is the label's text.
static id CLDGet(id o, NSString *key) {
    if (!o || ![o respondsToSelector:NSSelectorFromString(key)]) return nil;   // no KVC exceptions
    return CLDSafeKV(o, key);
}

#pragma mark - Feed author line

static const void *kStyleGenKey = &kStyleGenKey;     // the generation the button's style was asked in
static const void *kAuthorUIDKey = &kAuthorUIDKey;   // and whose it is
static void CLDBadgeConfigureAuthor(id element) {
    UIView *button = CLDValue(element, @"authorButton");
    if (![button isKindOfClass:UIView.class]) return;
    id author = CLDValue(CLDValue(CLDValue(element, @"viewModel"), @"model"), @"author");
    CLDUserStyle *style = CLDStyleFor(author);
    objc_setAssociatedObject(button, kStyleKey, style, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(button, kStyleGenKey, @(gStyleGen), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(button, kAuthorUIDKey, author ? [CLDRegistry.shared uidFromUser:author] : nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
    id nick = CLDValue(author, @"nickname");
    UILabel *shown = CLDInnerLabel(CLDValue(button, @"authorLabel"));
    if (shown && [nick isKindOfClass:NSString.class] && CLDNameIs(CLDTextOf(shown), nick)) {   // dressed before the line is laid out
        objc_setAssociatedObject(shown, kHandledKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CLDApplyNickTo(shown, style);
    }
    if (shown && CLDTailWear(shown, style.badges, style.uid, [nick isKindOfClass:NSString.class] ? nick : nil)) CLDTailMoved(shown);
    objc_setAssociatedObject(button, kAuthorNickKey, [nick isKindOfClass:NSString.class] ? nick : nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
    UILabel *time = CLDValue(element, @"timeStampLabel");
    objc_setAssociatedObject(button, kTimeKey, [time isKindOfClass:UILabel.class] ? time : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [button setNeedsLayout];
}

static void CLDBadgeLayoutAuthorButton(UIView *button) {
    CLDUserStyle *style = objc_getAssociatedObject(button, kStyleKey);
    NSString *whose = objc_getAssociatedObject(button, kAuthorUIDKey);
    if (whose.length && [objc_getAssociatedObject(button, kStyleGenKey) unsignedIntegerValue] != gStyleGen) {
        // the lists changed since: today's style (it used to stay as it was until the video came round again)
        style = [CLDSettings.shared boolForKey:@"feature.badges"] ? [CLDRegistry.shared styleForUID:whose] : nil;
        objc_setAssociatedObject(button, kStyleKey, style, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(button, kStyleGenKey, @(gStyleGen), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    id name = CLDValue(button, @"authorLabel");   // AWEUserNameLabel
    UILabel *label = CLDInnerLabel(name);
    UILabel *time = objc_getAssociatedObject(button, kTimeKey);
    // The stashed style is only for the author it was made for: a feed cell / detail page
    // that shows another video without -updateWithModel: (or never ran it, e.g. a custom-
    // badged author opened from a link) is matched by the name it shows.
    NSString *nick = objc_getAssociatedObject(button, kAuthorNickKey), *shown = CLDTextOf(label);
    if (shown.length && (!nick || !CLDNameIs(shown, nick))) {
        NSString *uid = [CLDSettings.shared boolForKey:@"feature.badges"] ? CLDWhoseName(label ?: button, shown, NULL) : nil;
        style = uid ? [CLDRegistry.shared styleForUID:uid] : nil;
    }
    if (!label) style = nil;
    if (label) objc_setAssociatedObject(label, kHandledKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CLDApplyNickTo(label, style);
    // Before TikTok lays the name out its frame is empty: placing then put the row at the
    // button's top-left corner (above the name). The name label's own layout calls back here.
    BOOL laid = label.bounds.size.width >= 1;
    if (!laid) style = nil;

    CGRect lf = style ? [label convertRect:label.bounds toView:button] : CGRectZero;
    CGFloat x = style ? CLDNameEnd(name, button) : 0;
    UIView *streak = CLDValue(button, @"streakBadgeView");
    if (style && [streak isKindOfClass:UIView.class] && !streak.hidden && streak.superview)
        x = MAX(x, CGRectGetMaxX([streak convertRect:streak.bounds toView:button]));
    // The author line is shared with the date: keep the row to what is left of the line.
    UIView *line = button.superview ?: button;
    CGFloat lineEnd = [line convertPoint:CGPointMake(line.bounds.size.width - 70, 0) toView:button].x;
    CGFloat end = 0;
    if (laid || !label) end = CLDPlaceBadgesIn(button, button, x, CGRectGetMidY(lf), MAX(lineEnd, x + kBadgeGap + kBadgeH), style, label);
    else CLDHideBadges(button);

    // 22.12 (server, 2.1.175: «ui overlap: CLDBadgeView over TUXLabel «🇩🇪 07.12.2026»» on the feed): the date was pushed
    // past the badges by a transform the author stack knew nothing of — once the date grew (the flag and the full date) and
    // the stack laid out again, it came back under the badges. Where the line is a stack, the room the badges need after
    // the name is the stack's own spacing now: the name gives way, the date stays whole and after the badges.
    CLDBadgeView *row = objc_getAssociatedObject(button, kBadgeKey);
    UIStackView *st = [button.superview isKindOfClass:UIStackView.class] ? (UIStackView *)button.superview : nil;
    if (st && st.axis == UILayoutConstraintAxisHorizontal && [st.arrangedSubviews containsObject:button]) {
        static const void *kGapKey = &kGapKey;   // on the button: the spacing after it before us
        NSNumber *was = objc_getAssociatedObject(button, kGapKey);
        if (!was) { was = @([st customSpacingAfterView:button]); objc_setAssociatedObject(button, kGapKey, was, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        CGFloat want = was.doubleValue, over = end - button.bounds.size.width;
        if (style && row && !row.hidden && over > 0) want = MAX(st.spacing, over + 4.0);
        CGFloat now = [st customSpacingAfterView:button];
        if (fabs(now - want) > 0.5 && !(isnan(now) && isnan(want))) [st setCustomSpacing:want afterView:button];
        if (time && !CGAffineTransformIsIdentity(time.transform)) time.transform = CGAffineTransformIdentity;
        return;
    }
    // Push the "· 18h ago" label past the badges (transform, so TikTok's own
    // constraints/frames stay untouched; reset when there are no badges).
    if (!time.superview) return;
    CGFloat shift = 0;
    if (style && row && !row.hidden) {
        CGFloat badgeEnd = [button convertPoint:CGPointMake(end, 0) toView:time.superview].x;
        CGFloat timeMinX = time.center.x - time.bounds.size.width / 2.0;   // untransformed
        shift = MAX(0, badgeEnd + 4.0 - timeMinX);
    }
    time.transform = shift > 0 ? CGAffineTransformMakeTranslation(shift, 0) : CGAffineTransformIdentity;
}

// 0.73 (owner's chat photo: no nick gradient in a chat): the chat's title — AWEIMMessageTitleView
// (class-dump 47.6.0): titleLabel (UILabel), viewModel (AWEIMMessageTitleViewModel) → avatarUser
// (TTKIMContactUser, the other person). Only the colour; badges stay off the narrow title.
%hook AWEIMMessageTitleView
- (void)layoutSubviews {
    %orig;
    @try {
        UILabel *l = CLDValue(self, @"titleLabel");
        if (![l isKindOfClass:UILabel.class]) return;
        id user = CLDValue(CLDValue(self, @"viewModel"), @"avatarUser");
        NSString *uid = user ? [CLDRegistry.shared uidFromUser:user] : nil;
        CLDUserStyle *style = uid && [CLDSettings.shared boolForKey:@"feature.badges"] ? [CLDRegistry.shared styleForUID:uid] : nil;
        // 21.12 (Saved 332797, the DM hang while typing): the chat's title lays out with every letter; its nick is painted
        // again only when the person, the words, the size or the style changed
        static const void *kTitleSigKey = &kTitleSigKey;
        NSString *sig = [NSString stringWithFormat:@"%@|%@|%.0fx%.0f|%@", uid ?: @"", l.text ?: @"", l.bounds.size.width, l.bounds.size.height,
                         [CLDNickSig(style) stringByAppendingFormat:@"|%@", [style.badgeIDs componentsJoinedByString:@","] ?: @""]];
        if ([sig isEqualToString:objc_getAssociatedObject(l, kTitleSigKey)]) return;
        objc_setAssociatedObject(l, kTitleSigKey, sig, OBJC_ASSOCIATION_COPY_NONATOMIC);
        objc_setAssociatedObject(l, kHandledKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CLDApplyNickTo(l, style);
        // 24.12: the badges too, in the title itself: as many as it has room for, nothing beside it
        if (CLDTailWear(l, style.badges, style.uid, CLDTextOf(l))) CLDTailMoved(l);
    } @catch (__unused NSException *e) {}
}
%end

%hook AWEPlayInteractionAuthorElement
- (void)updateWithModel:(id)model {
    %orig;
    @try { CLDBadgeConfigureAuthor(self); } @catch (__unused NSException *e) {}
}
- (void)updateAuthorLabel {
    %orig;
    @try { CLDBadgeConfigureAuthor(self); } @catch (__unused NSException *e) {}
}
%end

%hook AWEPlayInteractionAuthorUserNameButton
- (void)layoutSubviews {
    %orig;
    @try { CLDBadgeLayoutAuthorButton((UIView *)self); } @catch (__unused NSException *e) {}
}
- (UIView *)hitTest:(CGPoint)p withEvent:(UIEvent *)e {
    UIView *badge = nil;
    @try { badge = CLDTailHit((UIView *)self, CLDInnerLabel(CLDValue(self, @"authorLabel")), p); } @catch (__unused NSException *x) {}
    return badge ?: %orig;
}
%end

#pragma mark - Profile header

// 0.71 (owner: «плашка рекомендаций плохо отображается, наезжает на бейджи»): «Рекомендуемый» is one
// more chip at the end of the profile's badge row — the row already makes room (or «+N») and a tap
// opens the card: why, and who recommended. Only in the profile header.
NSDictionary *CLDSocialRec(NSString *uid);
BOOL CLDSocialRecIsBad(NSDictionary *rec);
NSMutableSet<NSString *> *CLDPlatedUIDs(void);   // CLDRecPlaque.x
static CLDUserStyle *CLDStyleWithRec(CLDUserStyle *style, NSString *uid) {
    // 2.1.4 (owner: «рекомендованный аккаунт — не бейджем, а только в профиле, капсулой»): CLDRecPlaque.x.
    // 2.1.19 (owner: «если у человека нету нового вида профиля, то плашка рекомендовано и не рекомендовано должна
    // отображаться как бейдж»): without the new profile look it is a badge in the profile's badge row again.
    if ([CLDSettings.shared boolForKey:@"feature.m3Profile"]) return style;
    // 2.1.23: a profile with room for plates shows the recommendation as a plate under the bio (CLDRecPlaque.x)
    if (uid && [CLDPlatedUIDs() containsObject:uid]) return style;
    NSDictionary *rec = uid ? CLDSocialRec(uid) : nil;
    if (!rec) return style;
    BOOL bad = CLDSocialRecIsBad(rec);
    CLDBadgeDef *d = [CLDBadgeDef new];
    d.bid = bad ? @"_notrec" : @"_rec";
    d.title = bad ? CLDL(@"Не рекомендуемый") : CLDL(@"Рекомендуемый");
    NSString *reason = [rec[@"reason"] isKindOfClass:NSString.class] ? [rec[@"reason"] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] : @"";
    if (bad)
        d.desc = reason.length ? [NSString stringWithFormat:CLDL(@"Администрация SkyTok отметила этот аккаунт как плохой. Причина: «%@»."), reason]
                               : CLDL(@"Администрация SkyTok отметила этот аккаунт как плохой.");
    else
        d.desc = reason.length ? [NSString stringWithFormat:CLDL(@"Администрация SkyTok отметила этот аккаунт как хороший. Причина: «%@»."), reason]
                               : CLDL(@"Администрация SkyTok отметила этот аккаунт как хороший.");
    d.symbol = bad ? @"minus.circle.fill" : @"checkmark.seal.fill";
    if (bad) { d.c1 = 0xFF453A; d.c2 = 0xC81E1E; }
    else { d.c1 = 0x6F9FF4; d.c2 = 0x34D399; }
    d.grantedBy = [rec[@"byName"] isKindOfClass:NSString.class] && [rec[@"byName"] length] ? rec[@"byName"] : nil;
    double at = [rec[@"at"] respondsToSelector:@selector(doubleValue)] ? [rec[@"at"] doubleValue] : 0;
    if (at > 1e9) d.grantedAt = [NSDate dateWithTimeIntervalSince1970:at];
    CLDUserStyle *s = [CLDUserStyle new];
    s.uid = uid;
    s.badges = [(style.badges ?: @[]) arrayByAddingObject:d];
    s.badgeIDs = [(style.badgeIDs ?: @[]) arrayByAddingObject:d.bid];
    s.hasNickColor = style.hasNickColor;
    s.nickHex = style.nickHex;
    s.nickHex2 = style.nickHex2;
    s.nickGradient = style.nickGradient;
    s.nickStops = style.nickStops;
    s.nickFont = style.nickFont;
    return s;
}

// Breadth-first, top part of the screen only (the header), bounded by depth and count.
// Collects every view that has text (UILabel, TUXLabel, YYLabel…), and descends into
// them too (a button's title label sits inside it).
static void CLDCollectHeader(UIView *root, CGFloat maxY, NSMutableArray<UIView *> *labels, UIView **avatar) {
    Class avatarCls = NSClassFromString(@"TTKProfileAvatarContainerView");
    NSMutableArray<UIView *> *level = [NSMutableArray arrayWithObject:root];
    NSUInteger seen = 0;
    for (int d = 0; d < 40 && level.count && seen < 6000; d++) {
        NSMutableArray<UIView *> *next = [NSMutableArray array];
        for (UIView *v in level) {
            seen++;
            if (v.hidden || v.alpha < 0.01 || [v isKindOfClass:CLDBadgeView.class]) continue;
            CGRect w = [v convertRect:v.bounds toView:nil];
            if (CGRectGetMinY(w) > maxY) continue;
            if (CLDTextOf(v).length) [labels addObject:v];
            if (avatarCls && !*avatar && [v isKindOfClass:avatarCls]) *avatar = v;
            [next addObjectsFromArray:v.subviews];
        }
        level = next;
    }
}

// Nickname match, tolerant of the arrow/zero-width/odd spacing TikTok adds around it.
static NSString *CLDLoose(NSString *s) {
    NSMutableString *out = [NSMutableString string];
    [s enumerateSubstringsInRange:NSMakeRange(0, s.length) options:NSStringEnumerationByComposedCharacterSequences
                       usingBlock:^(NSString *ch, NSRange r, NSRange er, BOOL *stop) {
        if ([ch rangeOfCharacterFromSet:NSCharacterSet.alphanumericCharacterSet].location != NSNotFound ||
            [ch rangeOfCharacterFromSet:NSCharacterSet.symbolCharacterSet].location != NSNotFound ||
            [ch rangeOfCharacterFromSet:NSCharacterSet.punctuationCharacterSet].location != NSNotFound) [out appendString:ch];
    }];
    return out.lowercaseString;
}

static __weak UIViewController *gLastProfileVC;   // 2.1.22: the profile on screen, scanned again when the lists arrive
// Is this header text the account's «@handle»? 24.12 (owner, Saved 337724: «у меня теперь место бейджев какой-то кюаркод»):
// TikTok draws its QR icon, the verified tick and the pencil INTO the handle's text, as attachments after it (and may break
// a long handle in two lines or cut it with «…»). The text was then no longer equal to the handle, and the profile had no
// badges at all. Only the characters of the handle itself are compared.
static BOOL CLDIsHandle(NSString *text, NSString *handle) {
    if (![text hasPrefix:@"@"] || !handle.length) return NO;
    static NSCharacterSet *drop;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableCharacterSet *m = [NSMutableCharacterSet characterSetWithCharactersInString:@"\uFFFC\uFFFD"];
        [m formUnionWithCharacterSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        [m formUnionWithCharacterSet:NSCharacterSet.controlCharacterSet];   // zero-width and direction marks too
        drop = [m copy];
    });
    NSString *bare = [CLDRegistry normalizeUsername:[[text componentsSeparatedByCharactersInSet:drop] componentsJoinedByString:@""]];
    if ([bare isEqualToString:handle]) return YES;
    for (NSString *ell in @[@"…", @"..."])
        if ([bare hasSuffix:ell]) {
            NSString *cut = [bare substringToIndex:bare.length - ell.length];
            return cut.length >= MIN((NSUInteger)4, handle.length) && [handle hasPrefix:cut];
        }
    return NO;
}

static void CLDBadgeProfile(UIViewController *vc) {
    // Layout runs on every scroll frame; the header scan is throttled to ~4×/s — except in the profile's first 1.5 s,
    // when TikTok is still filling the header in (2.1.6, owner: «цвета ника первые полсекунды в профиле просто не
    // отображаются»): then every layout pass may look, at most 20 times a second.
    static const void *kBornKey = &kBornKey;
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    NSNumber *born = objc_getAssociatedObject(vc, kBornKey);
    if (!born) { born = @(now); objc_setAssociatedObject(vc, kBornKey, born, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    BOOL early = now - born.doubleValue < 1.5;
    NSNumber *last = objc_getAssociatedObject(vc, kScanKey);
    if (last && now - last.doubleValue < (early ? 0.05 : 0.25)) return;
    objc_setAssociatedObject(vc, kScanKey, @(now), OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    id user = CLDValue(vc, @"user");
    if (!user || !vc.isViewLoaded || !vc.view.window) return;
    gLastProfileVC = vc;
    [CLDRegistry.shared noteViewedUser:user];   // "grant to the profile I just opened" in the owner panel
    CLDUserStyle *style = CLDStyleFor(user);
    // 2.1.47 (owner: «из профиля иногда бейджи пропадают»): while the badge lists were being read again the style was
    // nil for a moment, the badges were taken off, and the retries (15 for the screen's whole life) ran out on a profile
    // that stays open (your own tab). A gap of a few seconds keeps the last style of the same account; the retries
    // start over once a style is found.
    static const void *kLastStyleKey = &kLastStyleKey, *kNoStyleTries = &kNoStyleTries, *kPlacedUIDKey = &kPlacedUIDKey;
    NSString *uidNow = [CLDValue(user, @"userID") description];
    if (style) {
        objc_setAssociatedObject(vc, kLastStyleKey, @[uidNow ?: @"", style, @(now)], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(vc, kNoStyleTries, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else if ([CLDSettings.shared boolForKey:@"feature.badges"]) {
        NSArray *last = objc_getAssociatedObject(vc, kLastStyleKey);
        if (last.count == 3 && [last[0] isEqual:uidNow ?: @""] && now - [last[2] doubleValue] < 8) style = last[1];
    }
    // 2.1.22 (owner's dump 26.11: own profile without its badges): the badge lists were not loaded yet when the profile
    // opened, there was no style, and with no layout pass after that the badges never came. A profile with no style yet
    // is looked at again for a while (every second, 15 times), and again whenever the lists arrive (observers below).
    if (!style) {
        NSInteger t = [objc_getAssociatedObject(vc, kNoStyleTries) integerValue];
        if (t < 15) {
            objc_setAssociatedObject(vc, kNoStyleTries, @(t + 1), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            __weak UIViewController *wvc = vc;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                UIViewController *s2 = wvc;
                if (!s2.view.window) return;
                objc_setAssociatedObject(s2, kScanKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                @try { CLDBadgeProfile(s2); } @catch (__unused NSException *e) {}
            });
        }
    }
    NSString *nick = CLDValue(user, @"nickname");
    NSString *handle = [CLDRegistry.shared usernameFromUser:user];

    NSMutableArray<UIView *> *labels = [NSMutableArray array];
    UIView *avatar = nil;
    CLDCollectHeader(vc.view, UIScreen.mainScreen.bounds.size.height * 0.6, labels, &avatar);
    CLDAvatarShapeHost(avatar, [CLDValue(user, @"userID") description]);

    NSString *nickKey = [nick isKindOfClass:NSString.class] ? CLDLoose(nick) : nil;
    NSMutableArray<UIView *> *nickLabels = [NSMutableArray array];   // header + nav-bar title
    UIView *handleLabel = nil;
    for (UIView *l in labels) {
        NSString *t = [CLDTextOf(l) stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!t.length) continue;
        // The header nickname may end with TikTok's account-switch arrow ("▼" / an attachment): CLDNameIs knows it.
        // 0.69 (owner: «если ник слишком большой, градиент ника не применяется»): a long nickname
        // comes cut by TikTok itself («Очень длинный ни…»), so the start of it counts too.
        NSString *cut = nil;
        for (NSString *ell in @[@"…", @"..."]) if ([t hasSuffix:ell]) cut = CLDLoose([t substringToIndex:t.length - ell.length]);
        if (nickKey.length && (CLDNameIs(t, nick) ||
                               (cut.length >= MIN((NSUInteger)4, nickKey.length) && [nickKey hasPrefix:cut])))
            [nickLabels addObject:l];
        else if (handle && CLDIsHandle(t, handle)) handleLabel = l;   // innermost wins
    }
    // 24.12 (the reference: the badges are part of the name): after the nickname, on its line and as tall as its letters. After the
    // @handle, where they stood before, only when no nickname on the page has room for them.
    CLDUserStyle *row = CLDStyleWithRec(style, uidNow);
    UILabel *big = nil;   // the nickname of the header itself, not the title of the bar over it
    for (UIView *l in nickLabels) {
        objc_setAssociatedObject(l, kHandledKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(l, kNameUIDKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CLDHideBadges(l);   // a row the name-matching path put here first
        CLDApplyNickTo(l, row);
        if (![l isKindOfClass:UILabel.class]) continue;
        BOOL bar = NO;
        for (UIView *v = l.superview; v && !bar && v != vc.view; v = v.superview) {
            NSString *n = NSStringFromClass(v.class);
            bar = [n containsString:@"NavigationBarTitle"] || [n containsString:@"NavBar"] || [v isKindOfClass:UINavigationBar.class];
        }
        if (bar) {
            if (CLDTailWear((UILabel *)l, row.badges, row.uid, CLDTextOf(l))) CLDTailMoved((UILabel *)l);
            CLDTailSettle((UILabel *)l);
        } else if (l.bounds.size.width >= 1 && (!big || ((UILabel *)l).font.pointSize > big.font.pointSize)) big = (UILabel *)l;
    }
    if (big && row.badges.count) {
        UIView *host = CLDRoomyHost(big, kBadgeGap + kBadgeH * 2);
        CGRect nf = [big convertRect:big.bounds toView:host];
        CGFloat x = CLDTextMaxX(big, host), midY = CLDLineMidY(big, host), half = MAX(MIN(nf.size.height / 2.0, 12.0), 6.0);
        CLDRowScanGap(host, host, midY, half, 4, &x, 12);   // the tick, the account arrow
        CLDPlaceBadgesIn(vc, host, x, midY, CLDRoomEnd(host, big, x, midY, half), row, big);
        CLDBadgeView *beside = objc_getAssociatedObject(vc, kBadgeKey);
        if (CLDTailRow(big) || (beside && !beside.hidden)) {
            objc_setAssociatedObject(vc, kPlacedUIDKey, uidNow ?: @"", OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            if (handleLabel) objc_setAssociatedObject(handleLabel, kHandledKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            return;
        }
    }
    if (style && (!handleLabel || !nickLabels.count)) {
        // The header fills in after the user loads, often with no further layout pass:
        // look again shortly (bounded); after the last try, log what the header had.
        static const void *kRetry = &kRetry;
        NSInteger n = [objc_getAssociatedObject(vc, kRetry) integerValue];
        if (n == 12) {
            NSMutableArray *seen = [NSMutableArray array];
            for (UIView *l in labels) if (seen.count < 24) [seen addObject:[NSString stringWithFormat:@"%@'%@'", NSStringFromClass(l.class), CLDTextOf(l)]];
            CLDLog(@"profile badges: nick=%lu handle=%d (@%@ / %@) texts=%@", (unsigned long)nickLabels.count, handleLabel != nil,
                   handle, nick, [seen componentsJoinedByString:@" | "]);
            objc_setAssociatedObject(vc, kRetry, @13, OBJC_ASSOCIATION_RETAIN_NONATOMIC);   // log once
        }
        if (n < 12) {
            objc_setAssociatedObject(vc, kRetry, @(n + 1), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            __weak UIViewController *wvc = vc;
            double after = n < 6 ? 0.08 : 0.5;   // quick looks while the header fills in, then patient ones
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(after * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                UIViewController *s = wvc;
                if (!s) return;
                objc_setAssociatedObject(s, kScanKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                @try { CLDBadgeProfile(s); } @catch (__unused NSException *e) {}
            });
        }
    }
    // the @handle not found in this pass (the header being filled in again, scrolled off): what is placed stays, unless
    // it was placed for another account
    if (!handleLabel) {
        NSString *placed = objc_getAssociatedObject(vc, kPlacedUIDKey);
        if (placed && ![placed isEqualToString:uidNow ?: @""]) { CLDHideBadges(vc); objc_setAssociatedObject(vc, kPlacedUIDKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        return;
    }
    objc_setAssociatedObject(vc, kPlacedUIDKey, uidNow ?: @"", OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(handleLabel, kHandledKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    UIView *host = CLDRoomyHost(handleLabel, kBadgeGap + kBadgeH * 2);
    CGRect hf = [handleLabel convertRect:handleLabel.bounds toView:host];
    // 20.12 (owner, Saved 332990: «местоимения в профиле перекрывают бейджи»): the left-aligned header (forced on with
    // profileLeftAlignPronouns) puts the pronouns — with their dot — right after the @handle, on its line; the badges go
    // after them, past whatever follows the handle closely, as after a comment's tags.
    CGFloat x = CLDTextMaxX(handleLabel, host), half = MAX(MIN(hf.size.height / 2.0, 12.0), 6.0);
    CLDRowScanGap(host, host, CGRectGetMidY(hf), half, 4, &x, 30);
    CLDPlaceBesideIn(vc, host, x, CGRectGetMidY(hf), CGFLOAT_MAX, row, handleLabel);
}

// The nickname of the header, before it is on screen. TikTok picks its size (and one line or two) by its width in TikTok's own
// face, without the badges: a wider face lost the last letter at the edge (Saved 338012), and the first frame was TikTok's.
static CLDUserStyle *CLDProfileNameStyle(id comp, NSString **whose) {
    if (![CLDSettings.shared boolForKey:@"feature.badges"]) return nil;
    NSString *uid = nil;
    SEL home = NSSelectorFromString(@"p_isFromHomePage"), common = NSSelectorFromString(@"p_getCommonModel");
    if ([comp respondsToSelector:home] && ((BOOL (*)(id, SEL))objc_msgSend)(comp, home)) uid = [CLDRegistry.shared currentUID];
    else if ([comp respondsToSelector:common])
        uid = [CLDGet(CLDGet(((id (*)(id, SEL))objc_msgSend)(comp, common), @"userProfileInfo"), @"userID") description];
    if (!uid.length) return nil;
    if (whose) *whose = uid;
    return CLDStyleWithRec([CLDRegistry.shared styleForUID:uid], uid);
}
UIFont *CLDFontAdjusted(UIFont *f);   // CLDFontHook.x: the face a label really gets for this font
%hook TTKProfileExternalInfoAccountNickNameComponent
- (double)p_nicknameWidthForText:(NSString *)text font:(UIFont *)font {
    double w = %orig;
    @try {
        if (![text isKindOfClass:NSString.class] || !text.length || ![font isKindOfClass:UIFont.class]) return w;
        CLDUserStyle *st = CLDProfileNameStyle(self, NULL);
        UIFont *face = st.nickFont.length ? CLDNickFont(st.nickFont, (CLDFontAdjusted(font) ?: font).pointSize * CLDNickFontScale(st.nickFont)) : nil;
        if (!face) face = CLDFontAdjusted(font) ?: font;
        if (![face isEqual:font]) w = MAX(1, ceil([text sizeWithAttributes:@{ NSFontAttributeName: face }].width));
        CGFloat badges = CLDTailWidth(st.badges, CLDLettersSize(face));
        if (badges > 0) {
            // only when a name of TikTok's smallest size has room for them: two lines of a name are not for their sake
            SEL small = NSSelectorFromString(@"p_floorNicknameFont"), wrap = NSSelectorFromString(@"p_nicknameWrapWidth");
            UIFont *least = [(NSObject *)self respondsToSelector:small] ? ((id (*)(id, SEL))objc_msgSend)(self, small) : nil;
            CGFloat room = [(NSObject *)self respondsToSelector:wrap] ? ((double (*)(id, SEL))objc_msgSend)(self, wrap) : 0;
            CGFloat k = [least isKindOfClass:UIFont.class] && font.pointSize > 0 ? MIN(1, least.pointSize / font.pointSize) : 1;
            if (room > 0 && (w + badges) * k <= room) w += badges;
        }
    } @catch (__unused NSException *e) {}
    return w;
}
- (void)p_applyNicknameDisplayText:(NSString *)text forceRelayout:(BOOL)force {
    @try {
        NSString *uid = nil;
        CLDUserStyle *st = [text isKindOfClass:NSString.class] && text.length ? CLDProfileNameStyle(self, &uid) : nil;
        BOOL own = uid.length && [uid isEqualToString:[CLDRegistry.shared currentUID]] &&
                   ((BOOL (*)(id, SEL))objc_msgSend)(self, NSSelectorFromString(@"p_isFromHomePage"));
        UILabel *l = own ? CLDGet(CLDGet(CLDGet(self, @"switchAccountViewController"), @"infoSwitchAccountTitleView"), @"nicknameTitleLabel")
                   : uid.length ? CLDGet(self, @"otherPageNameLabel") : nil;
        if ([l isKindOfClass:UILabel.class]) {
            objc_setAssociatedObject(l, kHandledKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            CLDExpectName(l, st, text);
        }
    } @catch (__unused NSException *e) {}
    %orig;
}
%end

%hook TTKProfileHomeViewController
- (void)viewDidLayoutSubviews {
    %orig;
    @try { CLDBadgeProfile((UIViewController *)self); } @catch (__unused NSException *e) {}
}
%end

%hook TTKProfileOtherViewController
- (void)viewDidLayoutSubviews {
    %orig;
    @try { CLDBadgeProfile((UIViewController *)self); } @catch (__unused NSException *e) {}
}
%end

#pragma mark - Any other place a styled name is shown

// Lists and sheets (likes, followers, following, friends, reposts, search results…)
// show names in plain labels with no user model at hand. A label whose whole text is
// a styled user's display name is decorated like the surfaces above.
// 0.94 (owner: «когда отмечаешь кого-то в комментах, у людей градиенты ника, хотя их нет»): the @-mention
// picker reuses its rows fast and shows namesakes — nothing is decorated in it, and what was is put back.
static BOOL CLDInMentionPicker(UIView *l) {
    int up = 0;
    for (UIView *v = l.superview; v && up < 14; v = v.superview, up++) {
        Class c = v.class;
        if (CLDClassHas(c, @"Mention") || CLDClassHas(c, @"AtUser") || CLDClassHas(c, @"AtFriend")) return YES;
        if ([v isKindOfClass:UIWindow.class]) break;
    }
    return NO;
}

// 16.12 (owner: «бейджи, градиент ника в предпросмотре профиля не должен отображаться»): the menu's pictures write a name
// as plain text; such a label is never matched to an account (it took the owner's badges and gradient by his name).
void CLDNickLeavePlain(UILabel *l) {
    if (l) objc_setAssociatedObject(l, kHandledKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static BOOL CLDGenericCandidate(UILabel *l) {
    if (objc_getAssociatedObject(l, kHandledKey) || l.numberOfLines > 2) return NO;
    if (CLDInMentionPicker(l)) return NO;
    // Text inputs / edit forms show the name as a value to change, not as an author line.
    int up = 0;
    for (UIView *v = l.superview; v && up < 10; v = v.superview, up++) {
        Class c = v.class;
        if ((CLDClassHas(c, @"Edit") && !CLDClassHas(c, @"EditLabel")) || [NSStringFromClass(c) hasPrefix:@"CLD"] || [v isKindOfClass:UITextField.class]) return NO;
        // 2.1.130 (owner's photo 320548: «AGYZO ▸ DoKeNeRi [badge]» — the badge after the person replied to was a
        // namesake's, matched by the display name alone): a comment's name line is decorated by its own hook, by the
        // author's uid; the other names on it (the one replied to, tags) are never matched by name.
        if (CLDClassHas(c, @"CommentUsernameView")) return NO;
    }
    return YES;
}

static BOOL CLDInRepostPanel(UIView *v) {
    for (int i = 0; v && i < 30; i++, v = v.superview)
        if (CLDClassHas(v.class, @"Repost")) return YES;
    return NO;
}
// 24.12, the reference's way (it writes the badges where TikTok reads a name from its account, so there is nothing to guess):
// a nickname taken from an account says whose it is. The string TikTok gets from the model carries the uid (CLDNameSaid), and
// the label it is written in hears it. Where TikTok builds another string of it, the row's own account decides, as below.
static const void *kSaidKey = &kSaidKey;     // on a nickname: whose it is
static const void *kHeardKey = &kHeardKey;   // on a label: @[the nickname, whose]
static _Atomic(BOOL) gSaid;
static NSString *CLDSaidUID(NSString *s) {
    if (!gSaid || ![s isKindOfClass:NSString.class] || (intptr_t)(__bridge void *)s <= 0) return nil;   // (tagged strings carry nothing)
    return objc_getAssociatedObject(s, kSaidKey);
}
// The same name as an object of its own that says `uid`; nil when it cannot (or does already).
static NSString *CLDNameSaid(NSString *nick, NSString *uid) {
    NSUInteger n = nick.length;
    if (!n || n > 200 || !uid.length || [CLDSaidUID(nick) isEqualToString:uid]) return nil;
    unichar *buf = malloc(n * sizeof(unichar));
    if (!buf) return nil;
    [nick getCharacters:buf range:NSMakeRange(0, n)];
    CFStringRef made = CFStringCreateWithCharactersNoCopy(NULL, buf, (CFIndex)n, kCFAllocatorMalloc);   // takes `buf` over
    if (!made) { free(buf); return nil; }
    NSString *s = (__bridge_transfer NSString *)made;
    if ((intptr_t)(__bridge void *)s <= 0) return nil;
    objc_setAssociatedObject(s, kSaidKey, [uid copy], OBJC_ASSOCIATION_RETAIN);
    gSaid = YES;
    return s;
}
static void CLDHearName(UILabel *l, NSString *text) {
    if (!gSaid || !NSThread.isMainThread) return;
    NSString *uid = CLDSaidUID(text);
    NSArray *had = objc_getAssociatedObject(l, kHeardKey);
    if (!uid && (!had || [had[0] isEqualToString:text ?: @""])) return;   // the same words written again by the label itself
    objc_setAssociatedObject(l, kHeardKey, uid ? @[text, uid] : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static NSString *CLDHeardUID(UILabel *l, NSString *text) {
    NSArray *h = gSaid ? objc_getAssociatedObject(l, kHeardKey) : nil;
    return h && CLDNameIs(text, h[0]) ? h[1] : nil;
}
%hook TUXLabel
- (void)setText:(NSString *)text {   // it goes on as another string from here
    @try { CLDHearName((UILabel *)self, text); } @catch (__unused NSException *e) {}
    %orig;
}
%end

// Whose name a label of a list shows. The row's own account decides; a row that has none anybody can read (0.99: the reposts
// sheet's Swift rows) is trusted by the nickname there, and by an @handle, which is unique, anywhere.
static NSString *CLDHeardUID(UILabel *l, NSString *text);
static NSString *CLDGenericWho(UILabel *l, NSString *text) {
    NSString *heard = CLDHeardUID(l, text);
    if (heard) return heard;
    BOOL anyone = NO;
    NSString *uid = CLDWhoseName(l, text, &anyone);
    if (uid || anyone) return uid;
    if ([text hasPrefix:@"@"]) return [CLDRegistry.shared uidForDisplayName:text];
    return CLDInRepostPanel(l) ? [CLDRegistry.shared uidForNickname:text] : nil;
}

// Any streak flame of TikTok's on the name's line, right of the name: x moves past it (host coords).
static void CLDSkipStreakIn(UIView *host, UIView *v, UIView *skip, CGFloat midY, CGFloat half, int depth, CGFloat *x) {
    for (UIView *s in v.subviews) {
        if (s == skip || s.hidden || s.alpha < 0.01 || [s isKindOfClass:CLDBadgeView.class]) continue;
        NSString *n = NSStringFromClass(s.class);
        BOOL streak = [n rangeOfString:@"Streak" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                      [n rangeOfString:@"Flame" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                      [s.accessibilityIdentifier rangeOfString:@"streak" options:NSCaseInsensitiveSearch].location != NSNotFound;
        CGRect f = [v convertRect:s.frame toView:host];
        if (streak) {
            if (fabs(CGRectGetMidY(f) - midY) <= half + f.size.height / 2.0 && CGRectGetMaxX(f) > *x && CGRectGetMinX(f) >= *x - 40)
                *x = CGRectGetMaxX(f);
            continue;
        }
        if (depth > 0 && s.subviews.count) CLDSkipStreakIn(host, s, skip, midY, half, depth - 1, x);
    }
}
static void CLDSkipStreak(UIView *host, UIView *label, CGFloat midY, CGFloat half, CGFloat *x) {
    UIView *root = host;
    for (int i = 0; i < 2 && root.superview; i++) root = root.superview;   // the flame may sit beside the host
    CLDSkipStreakIn(host, root, label, midY, half, 5, x);
}

static void CLDGenericPlace(UILabel *l) {
    NSString *uid = objc_getAssociatedObject(l, kNameUIDKey);
    CLDBadgeView *row = objc_getAssociatedObject(l, kBadgeKey);
    if (!uid || !l.superview || !l.window || objc_getAssociatedObject(l, kHandledKey)) {
        row.hidden = YES;
        if (uid && !l.window) CLDTailSettle(l);   // a row laid out before it is on screen has its badges in place already
        return;
    }
    // 23.12 (owner, photo 336511: the badges twice in the menu's header): a label gets its words before it has a parent, so
    // the places where a name stays plain (a form, the mod's own screens) were asked too early and never again.
    if (!CLDGenericCandidate(l)) {
        objc_setAssociatedObject(l, kNameUIDKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CLDApplyNickTo(l, nil);
        row.hidden = YES;
        return;
    }
    // The row may have been reused for someone else without a setter we hook. Its account may also come after the name: the
    // label is asked again at each layout until the row says whose name it is.
    NSString *who = CLDGenericWho(l, CLDTextOf(l));
    if (!who.length) {
        objc_setAssociatedObject(l, kNameUIDKey, kNobodyYet, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (objc_getAssociatedObject(l, kNickStyleKey)) CLDApplyNickTo(l, nil);
        if (CLDTailWear(l, nil, nil, nil)) CLDTailMoved(l);
        row.hidden = YES;
        return;
    }
    if (![who isEqualToString:uid]) { objc_setAssociatedObject(l, kNameUIDKey, who, OBJC_ASSOCIATION_RETAIN_NONATOMIC); uid = who; }
    CLDUserStyle *style = [CLDRegistry.shared styleForUID:uid];
    CLDApplyNickTo(l, style);
    if (!style || l.bounds.size.width < 1) { row.hidden = YES; return; }
    // 0.83 (owner's profile photo: the badges twice, over the buttons top right): the profile's nav
    // bar repeats the name as a title that fades in on scroll (AWESwitchAccountNavigationBarTitleView,
    // alpha 0 at rest) — the row placed for it sat in the nav bar, visible, over the buttons. The
    // badges are already under the name: none for a nav-bar title.
    for (UIView *v = l.superview; v; v = v.superview) {
        NSString *n = NSStringFromClass(v.class);
        if ([n containsString:@"NavigationBarTitle"] || [n containsString:@"NavBar"] || [v isKindOfClass:UINavigationBar.class]) {
            // 24.12: in the title itself, where they fade with it; never beside it
            if (CLDTailWear(l, style.badges, style.uid, CLDTextOf(l))) CLDTailMoved(l);
            CLDTailSettle(l);
            row.hidden = YES;
            return;
        }
        if ([v isKindOfClass:UIWindow.class]) break;
    }
    UIView *host = CLDRoomyHost(l, kBadgeGap + kBadgeH * 2);
    CGRect f = [l convertRect:l.bounds toView:host];
    CGFloat x = CLDTextMaxX(l, host), midY = CLDLineMidY(l, host), half = MAX(MIN(f.size.height / 2.0, 12.0), 6.0);
    // Past a tag / tick / pill right after the name (not over it), then up to the next thing.
    CLDRowScanGap(l.superview, host, midY, half, 2, &x, 30);
    // 2.1.1 (owner: «бейджи в списке чатов залезают на огонёк»): the streak flame + days right after the name
    // is drawn by TikTok's own view (often in a neighbouring stack); the badges go after it, never over it.
    CLDSkipStreak(host, l, midY, half, &x);
    CGFloat room = CLDRoomEnd(host, l, x, midY, half);
    CLDPlaceBadgesIn(l, host, x, midY, room, style, l);
}

// The font a label shows for `words` when it is given `theirs`: the holder's own where it wears one.
UIFont *CLDNickFontWorn(UILabel *l, NSString *words, UIFont *theirs) {
    CLDUserStyle *st = objc_getAssociatedObject(l, kNickStyleKey);
    UIFont *f = st.nickFont.length && CLDNameIs(words, objc_getAssociatedObject(l, kNickTextKey)) ? CLDNickFont(st.nickFont, theirs.pointSize * CLDNickFontScale(st.nickFont)) : nil;
    return f ?: theirs;
}

// TikTok re-sets the text (and with it the colour) of a decorated name without any
// layout of the surface we hooked: put the nick colour back right away.
static void CLDKeepNick(UILabel *l, BOOL sizeOnly, BOOL written) {
    CLDUserStyle *st = objc_getAssociatedObject(l, kNickStyleKey);
    if (!st) return;
    if (CLDInMentionPicker(l)) { CLDApplyNickTo(l, nil); CLDHideBadges(l); return; }
    // Only for the same name: a reused list cell gets new text through paths we don't
    // see, and the style must not follow it to someone else.
    // Loosely: the profile header re-sets the same nick with the account-switch arrow, and
    // an exact match dropped the gradient there until the next visit.
    NSString *was = objc_getAssociatedObject(l, kNickTextKey), *now = CLDTextOf(l);
    // 24.12: dressed ahead for a name that is not written yet (CLDExpectNick): a colour or a layout pass before the text took
    // the font off again, and the row was measured without it.
    if (objc_getAssociatedObject(l, kNickWaitKey) && !CLDNameIs(now, was) && (!written || !now.length)) return;
    if (!was || !CLDNameIs(now, was)) { CLDApplyNickTo(l, nil); return; }
    if (![now isEqualToString:was]) objc_setAssociatedObject(l, kNickTextKey, now, OBJC_ASSOCIATION_COPY_NONATOMIC);
    if ([objc_getAssociatedObject(l, kNickGenKey) unsignedIntegerValue] != gStyleGen && st.uid.length) {
        CLDUserStyle *today = [CLDRegistry.shared styleForUID:st.uid];
        if (![CLDNickSig(today) isEqualToString:CLDNickSig(st)]) { CLDApplyNickTo(l, today); return; }   // the colours changed since
        objc_setAssociatedObject(l, kNickGenKey, @(gStyleGen), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (sizeOnly) {
        NSValue *was = objc_getAssociatedObject(l, kNickSizeKey);
        if (was && [was isEqualToValue:CLDNickPlace(l)]) return;
    }
    CLDApplyNickTo(l, st);
}

static void CLDGenericNote(UILabel *l, NSString *text) {
    if (!NSThread.isMainThread || ![CLDSettings.shared boolForKey:@"feature.badges"]) return;
    NSString *heard = CLDHeardUID(l, text);
    BOOL known = ((heard && [CLDRegistry.shared mayBeStyledUID:heard]) ||
                  (text.length >= 3 && text.length <= 60 && [CLDRegistry.shared knowsDisplayName:text])) && CLDGenericCandidate(l);
    NSString *was = objc_getAssociatedObject(l, kNameUIDKey);
    if (!known && !was) return;
    if (!known) {   // reused for someone else (or now decorated by its own surface)
        objc_setAssociatedObject(l, kNameUIDKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (!objc_getAssociatedObject(l, kHandledKey)) CLDApplyNickTo(l, nil);
        CLDHideBadges(l);
        return;
    }
    // 23.12 (owner: «ники часто дёргаются, везде»): the nick was dressed a frame after its text, so every refresh of a list
    // showed it plain first and then coloured, with the badges gone and back. It is dressed with the text now, and the
    // badges are placed in the layout pass that shows it; the later look only finds what this pass could not know yet.
    // 24.12: a new row is asked before it is on screen, too: whose name it is stands in the row, not in the window
    NSString *who = l.superview ? CLDGenericWho(l, text) : nil;
    objc_setAssociatedObject(l, kNameUIDKey, who ?: kNobodyYet, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(l, kNameSeenKey, text, OBJC_ASSOCIATION_COPY_NONATOMIC);
    if (!objc_getAssociatedObject(l, kHandledKey)) {
        CLDUserStyle *st = who ? [CLDRegistry.shared styleForUID:who] : nil;
        if (who) CLDApplyNickTo(l, st);
        if (CLDTailWear(l, st.badges, st.uid, text)) CLDTailMoved(l);
    }
    [l setNeedsLayout];
    static const void *kLaterKey = &kLaterKey;
    if (objc_getAssociatedObject(l, kLaterKey)) return;
    objc_setAssociatedObject(l, kLaterKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak UILabel *wl = l;
    dispatch_async(dispatch_get_main_queue(), ^{
        UILabel *s = wl;
        if (!s) return;
        objc_setAssociatedObject(s, kLaterKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        @try { CLDGenericPlace(s); } @catch (__unused NSException *e) {}
    });
}

// A label that wears our colour but no longer carries a style (its cell was reused for
// someone else along a path we did not see): TikTok's colour goes back on.
static void CLDSweepNick(UILabel *l) {
    if (objc_getAssociatedObject(l, kNickStyleKey)) return;
    CLDNickFontSweep(l);
    if (objc_getAssociatedObject(l, kNameUIDKey)) return;
    if (!objc_getAssociatedObject(l, kOrigColorKey) && !CLDIsOurs(l.textColor)) return;
    CLDApplyNickTo(l, nil);
}

// CLDNameTail.m: a label with badges is wider by them, and draws its text in what they leave.
CGSize CLDTailSize(UILabel *l, CGSize s, CGFloat most, CGFloat add);
CGRect CLDTailDrawRect(UILabel *l, CGRect rect);
CGRect CLDTailTallRect(UILabel *l, CGRect r);
void CLDTailDrawn(UILabel *l);
void CLDTailBare(BOOL on);

%hook UILabel
- (CGSize)sizeThatFits:(CGSize)size {
    CGFloat add = CLDTailAsked((UILabel *)self);
    if (add <= 0) return %orig;
    CGSize s;
    CLDTailBare(YES);
    @try { s = %orig; }
    @finally { CLDTailBare(NO); }
    return CLDTailSize((UILabel *)self, s, size.width, add);
}
- (CGSize)intrinsicContentSize {
    CGFloat add = CLDTailAsked((UILabel *)self);
    if (add <= 0) return %orig;
    CGSize s;
    CLDTailBare(YES);
    @try { s = %orig; }
    @finally { CLDTailBare(NO); }
    return CLDTailSize((UILabel *)self, s, 0, add);
}
- (UIView *)hitTest:(CGPoint)p withEvent:(UIEvent *)e {
    return CLDTailHit((UIView *)self, (UILabel *)self, p) ?: %orig;
}
- (void)setText:(NSString *)text {
    %orig;
    CLDTailTouched((UILabel *)self);
    CLD_LABEL_HOOK_BEGIN
    @try {
        CLDHearName((UILabel *)self, text);
        CLDGenericNote((UILabel *)self, text);
        CLDKeepNick((UILabel *)self, NO, YES);
        CLDSweepNick((UILabel *)self);
    } @catch (__unused NSException *e) {}
    CLD_LABEL_HOOK_END
}
- (void)setAttributedText:(NSAttributedString *)text {
    %orig;
    CLDTailTouched((UILabel *)self);
    CLD_LABEL_HOOK_BEGIN
    @try {
        NSString *words = [text isKindOfClass:NSAttributedString.class] ? text.string : nil;
        CLDHearName((UILabel *)self, words);
        CLDGenericNote((UILabel *)self, words);
        CLDKeepNick((UILabel *)self, NO, YES);
        CLDSweepNick((UILabel *)self);
    } @catch (__unused NSException *e) {}
    CLD_LABEL_HOOK_END
}
- (void)setFont:(UIFont *)font {
    CLDUserStyle *st = font && NSThread.isMainThread ? objc_getAssociatedObject(self, kNickStyleKey) : nil;
    UIFont *nicks = nil;
    if (st.nickFont.length) @try { nicks = CLDNickFontInstead((UIView *)self, font, st.nickFont); } @catch (__unused NSException *e) {}
    %orig(nicks ?: font);
    CLDTailTouched((UILabel *)self);
}
- (void)drawTextInRect:(CGRect)rect {
    if (NSThread.isMainThread && !gOurColor && !gLabelHookDepth &&
        (objc_getAssociatedObject(self, kNickStyleKey) || objc_getAssociatedObject(self, kNameUIDKey))) {
        gLabelHookDepth++;
        @try {
            UILabel *l = (UILabel *)self;
            NSString *now = CLDTextOf(l);
            if (objc_getAssociatedObject(l, kNameUIDKey) && !CLDNameIs(now, objc_getAssociatedObject(l, kNameSeenKey))) CLDGenericNote(l, now);
            CLDKeepNick(l, NO, NO);
        } @catch (__unused NSException *e) {}
        gLabelHookDepth--;
    }
    rect = CLDTailDrawRect((UILabel *)self, rect);
    if (objc_getAssociatedObject(self, kNickStyleKey)) rect = CLDTailTallRect((UILabel *)self, rect);
    CLDTailBare(YES);
    @try { %orig(rect); }
    @finally { CLDTailBare(NO); }
    CLDTailDrawn((UILabel *)self);
}
- (void)layoutSubviews {
    %orig;
    CLD_LABEL_HOOK_BEGIN
    @try {
        BOOL named = objc_getAssociatedObject(self, kNameUIDKey) != nil;
        if (named) CLDGenericPlace((UILabel *)self);
        if (!named || objc_getAssociatedObject(self, kHandledKey)) CLDTailSettle((UILabel *)self);
        CLDKeepNick((UILabel *)self, YES, NO);
        UIView *row = ((CLDWeakBox *)objc_getAssociatedObject(self, kLabelRowKey)).obj;
        if (row) CLDPlaceRowBadges(row);
    } @catch (__unused NSException *e) {}
    CLD_LABEL_HOOK_END
}
// TikTok recolours a decorated name on cell refresh / theme change without new text — the
// gradient used to vanish then. Its colour becomes the one to restore, the nick goes back on.
- (void)setTextColor:(UIColor *)color {
    %orig;
    if (gOurColor || gLabelHookDepth || !NSThread.isMainThread || !objc_getAssociatedObject(self, kNickStyleKey)) return;
    UILabel *l = (UILabel *)self;
    UIButton *btn = [l.superview isKindOfClass:UIButton.class] ? (UIButton *)l.superview : nil;
    gLabelHookDepth++;
    BOOL title = btn && btn.titleLabel == l;   // the button applies our title colour itself
    gLabelHookDepth--;
    if (title) return;
    gLabelHookDepth++;
    @try {
        // TikTok re-applying OUR colour (a label keeps what it was given) is not its own.
        if (color && !CLDIsOurs(color)) {
            objc_setAssociatedObject(l, kOrigColorKey, color, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            CLDNoteOrig(l, color);
        }
        CLDKeepNick(l, NO, NO);
    } @catch (__unused NSException *e) {}
    gLabelHookDepth--;
}
- (void)didMoveToWindow {
    %orig;
    if (objc_getAssociatedObject(self, kNameUIDKey) && ((UILabel *)self).window) {
        @try { CLDGenericPlace((UILabel *)self); } @catch (__unused NSException *e) {}
    }
    // 2.1.89: the name left the screen (a flying comment removed) — its badge row, which may sit on a view higher up, goes too.
    if (!((UILabel *)self).window) CLDHideBadges(self);
}
%end

// Every user model TikTok fills in: a styled user's CURRENT nickname is learned (on main,
// once the model is complete), so lists with no model at hand find them by name even
// after a rename. Only uids in the downloaded badge list get past the cheap check.
void CLDAvatarLearnUser(id user, NSString *uid);   // CLDAvatarHook.x
// 24.12 (server, 2.4: a crash on the main thread in uidFromUser: called from setAvatarThumb:): TikTok fills a user on a thread of
// its own, and the main thread read `userID` while it was still being written: a string already let go. The id is read here, on
// the thread that writes it, and the main thread looks at the user only when the filling is long over.
static void CLDWhenFilled(id user, void (^then)(id user)) {
    __weak id wm = user;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        id m = wm;
        if (m) @try { then(m); } @catch (__unused NSException *e) {}
    });
}
static const void *kThumbTaughtKey = &kThumbTaughtKey;
static void CLDThumbLearn(id user) {   // on the thread that fills the user
    NSString *uid = nil;
    @try { uid = [CLDRegistry.shared uidFromUser:user]; } @catch (__unused NSException *e) {}
    if (!uid.length || ![CLDRegistry.shared mayBeStyledUID:uid] || objc_getAssociatedObject(user, kThumbTaughtKey)) return;
    objc_setAssociatedObject(user, kThumbTaughtKey, @YES, OBJC_ASSOCIATION_RETAIN);
    CLDWhenFilled(user, ^(id m) {
        objc_setAssociatedObject(m, kThumbTaughtKey, nil, OBJC_ASSOCIATION_RETAIN);
        if ([CLDRegistry.shared frameIDForUID:uid].length) CLDAvatarLearnUser(m, uid);
    });
}
%hook AWEUserModel
// 2.1.58 (the reference's rule for frames: «an account's avatar address was read» → its pictures are remembered as
// that account's, only for accounts with a frame): every user model TikTok fills, not only the ones whose names we decorate.
- (void)setAvatarThumb:(id)thumb {
    %orig;
    if (thumb) CLDThumbLearn(self);
}
// 2.1.48: someone else wearing a decorated display name makes that name ambiguous (CLDRegistry -noteNickname:ofUser:).
- (void)setNickname:(NSString *)nick {
    NSString *said = nil;
    @try {
        // the id is read on the thread that writes it (see CLDWhenFilled); namesakes of a styled account say who they are, too
        if ([nick isKindOfClass:NSString.class] && nick.length) {
            NSString *uid = [CLDRegistry.shared uidFromUser:self];
            if (uid.length && ([CLDRegistry.shared mayBeStyledUID:uid] || CLDRegistryKnowsName(nick))) said = CLDNameSaid(nick, uid);
        }
    } @catch (__unused NSException *e) {}
    %orig(said ?: nick);
    if (![nick isKindOfClass:NSString.class] || !CLDRegistryKnowsName(nick)) return;
    NSString *n = [nick copy];
    CLDWhenFilled(self, ^(id m) { [CLDRegistry.shared noteNickname:n ofUser:m]; });
}
- (void)setUserID:(NSString *)uid {
    %orig;
    if (![uid isKindOfClass:NSString.class]) return;
    BOOL styled = [CLDRegistry.shared mayBeStyledUID:uid];
    @try {   // the nickname came first: it is told now whose it is
        NSString *nick = [(NSObject *)self respondsToSelector:@selector(nickname)] ? ((id (*)(id, SEL))objc_msgSend)(self, @selector(nickname)) : nil;
        if ([nick isKindOfClass:NSString.class] && nick.length && (styled || CLDRegistryKnowsName(nick)) && !CLDSaidUID(nick))
            ((void (*)(id, SEL, id))objc_msgSend)(self, @selector(setNickname:), nick);
    } @catch (__unused NSException *e) {}
    if (!styled) return;
    CLDWhenFilled(self, ^(id m) { [CLDRegistry.shared learnUser:m]; });
    CLDThumbLearn(self);   // the picture may have been set before the id
}
%end

#pragma mark - Inbox rows: the style belongs to the row's peer only

// Owner 0.35 (inbox photo): «любимая» wore втотж's gradient now and then. The inbox name is
// re-set along paths our UILabel hooks don't see, so the row itself is checked: its peer
// (chat.peerUser) decides. A reused row starts clean; a row whose peer has no nick colour,
// or whose name label carries another account's style, gets TikTok's look back.
static NSString *CLDInboxPeerUID(UIView *cell) {
    id peer = CLDValue(CLDValue(cell, @"chat"), @"peerUser");
    if (!peer) return nil;
    NSString *uid = [CLDRegistry.shared uidFromUser:peer];
    if (!uid.length) {
        id raw = CLDValue(peer, @"userID") ?: CLDValue(peer, @"uid");
        uid = [raw isKindOfClass:NSString.class] ? raw : [raw respondsToSelector:@selector(stringValue)] ? [raw stringValue] : nil;
    }
    return uid.length ? uid : nil;
}

// The row's name is its peer's: dressed with colours, font and badges in the pass that shows it first, whatever the index of
// names knows (24.12, owner: «в списке чатов весь текст ещё секунду подстраивается»).
static void CLDInboxDress(UILabel *l, NSString *uid, CLDUserStyle *style) {
    NSString *shown = CLDTextOf(l);
    objc_setAssociatedObject(l, kNameUIDKey, uid, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(l, kNameSeenKey, shown, OBJC_ASSOCIATION_COPY_NONATOMIC);
    CLDApplyNickTo(l, style);
    if (CLDTailWear(l, style.badges, style.uid, shown)) CLDTailMoved(l);
    [l setNeedsLayout];
}
static void CLDInboxRowCheck(UIView *cell, BOOL reuse) {
    NSString *uid = reuse ? nil : CLDInboxPeerUID(cell);
    if (!reuse && !uid) return;   // group chat / not loaded yet: nothing to tell
    static const void *kTaughtKey = &kTaughtKey;   // on a row: whose pictures it has already named (frames go by the picture)
    if (reuse) objc_setAssociatedObject(cell, kTaughtKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    else if (![objc_getAssociatedObject(cell, kTaughtKey) isEqualToString:uid]) {
        objc_setAssociatedObject(cell, kTaughtKey, uid, OBJC_ASSOCIATION_COPY_NONATOMIC);
        CLDAvatarLearnUser(CLDValue(CLDValue(cell, @"chat"), @"peerUser"), uid);
    }
    CLDUserStyle *style = uid ? [CLDRegistry.shared styleForUID:uid] : nil;
    NSString *peerName = (style.badges.count || CLDDressesNick(style)) && [CLDSettings.shared boolForKey:@"feature.badges"]
        ? CLDValue(CLDValue(CLDValue(cell, @"chat"), @"peerUser"), @"nickname") : nil;
    NSMutableArray<UIView *> *level = [cell.subviews mutableCopy];
    for (int d = 0; d < 10 && level.count; d++) {
        NSMutableArray<UIView *> *next = [NSMutableArray array];
        for (UIView *v in level) {
            if ([v isKindOfClass:UILabel.class]) {
                UILabel *l = (UILabel *)v;
                CLDUserStyle *worn = objc_getAssociatedObject(l, kNickStyleKey);
                NSString *named = objc_getAssociatedObject(l, kNameUIDKey);
                if (peerName.length && ![named isEqualToString:uid] && CLDNameIs(CLDTextOf(l), peerName)) { CLDInboxDress(l, uid, style); continue; }
                if (!worn && !named) continue;
                if ([named isEqualToString:kNobodyYet] && !reuse) named = nil;
                if (!worn && !named) continue;
                BOOL wrong = reuse || !style || (named && ![named isEqualToString:uid]) || (worn.uid.length && ![worn.uid isEqualToString:style.uid]);
                if (!wrong) {
                    // The peer has badges but no nick colour: only the colour goes.
                    if (worn && !CLDDressesNick(style)) CLDApplyNickTo(l, style);
                    continue;
                }
                objc_setAssociatedObject(l, kNameUIDKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                CLDApplyNickTo(l, nil);
                CLDHideBadges(l);
                static int logged;
                if (!reuse && logged++ < 6) CLDLog(@"inbox: a name wore another account's style — cleared (peer %@)", uid);
                continue;
            }
            [next addObjectsFromArray:v.subviews];
        }
        level = next;
    }
}

%hook AWEIMInboxChatCollectionViewCell
- (void)prepareForReuse {
    %orig;
    @try { CLDInboxRowCheck((UIView *)self, YES); } @catch (__unused NSException *e) {}
}
- (void)willDisplayChat:(id)chat index:(NSInteger)index {
    %orig;
    __weak UIView *ws = (UIView *)self;
    dispatch_async(dispatch_get_main_queue(), ^{ UIView *s = ws; if (s) { @try { CLDInboxRowCheck(s, NO); } @catch (__unused NSException *e) {} } });
}
- (void)layoutSubviews {
    %orig;
    @try { CLDInboxRowCheck((UIView *)self, NO); } @catch (__unused NSException *e) {}
}
%end

#pragma mark - 0.98: names drawn before their account was known

// Owner: «бейджи показываются когда сами захотят». A nick is decorated when TikTok sets its text — if the mod did
// not know that name yet (the user model, the badge list or me.json arrived a moment later), it stayed plain until
// TikTok happened to set the text again. When the index learns names, the labels on screen are looked at again.
// 15.12 (owner, Saved 324993: «дико лагает при переходе с другой вкладки»): the sweep looks at up to 8000 views after every
// screen that appears; each one made a string of its class name and searched it six times. Decided once per class now.
typedef NS_ENUM(NSInteger, CLDRowKind) { CLDRowNone, CLDRowCommentItem, CLDRowFeedAuthor, CLDRowLayout };
static CLDRowKind CLDRowKindOf(Class c) {
    static CFMutableDictionaryRef memo;
    if (!memo) memo = CFDictionaryCreateMutable(NULL, 0, NULL, NULL);
    const void *had = CFDictionaryGetValue(memo, (__bridge const void *)c);
    if (had) return (CLDRowKind)((intptr_t)had - 1);
    NSString *cn = NSStringFromClass(c);
    CLDRowKind k = [cn containsString:@"CommentItemView"] ? CLDRowCommentItem : [cn containsString:@"AuthorUserNameButton"] ? CLDRowFeedAuthor
                 : [cn containsString:@"AWEIMMessageTitleView"] || [cn containsString:@"CommentPanelCell"] ? CLDRowLayout : CLDRowNone;
    CFDictionarySetValue(memo, (__bridge const void *)c, (const void *)(intptr_t)(k + 1));
    return k;
}
static void CLDSweepVisibleNames(void) {
    if (![CLDSettings.shared boolForKey:@"feature.badges"]) return;
    NSUInteger seen = 0, fixed = 0;
    for (UIWindow *w in UIApplication.sharedApplication.windows) {
        if (w.hidden || w.alpha < 0.01 || [NSStringFromClass(w.class) hasPrefix:@"CLD"]) continue;
        NSMutableArray<UIView *> *stack = [NSMutableArray arrayWithObject:w];
        while (stack.count && seen < 8000) {
            UIView *v = stack.lastObject; [stack removeLastObject];
            seen++;
            if (v.hidden || v.alpha < 0.01) continue;
            // 0.99: rows decorated by their own hooks (comments, the feed's author, chats) place badges on layout —
            // a list that arrived later (the reference, badges.json) shows once they lay out again.
            // 23.12: they are placed right here; making TikTok lay every row out anew moved the names at each name learned.
            CLDRowKind kind = CLDRowKindOf(object_getClass(v));
            if (kind) @try {
                if (kind == CLDRowCommentItem) CLDBadgeCommentItem(v);
                else if (kind == CLDRowFeedAuthor) CLDBadgeLayoutAuthorButton(v);
                else if (kind == CLDRowLayout) [v setNeedsLayout];
            } @catch (__unused NSException *e) {}
            if ([v isKindOfClass:UILabel.class]) {
                UILabel *l = (UILabel *)v;
                if (objc_getAssociatedObject(l, kNickStyleKey) && [objc_getAssociatedObject(l, kNickGenKey) unsignedIntegerValue] != gStyleGen)
                    CLDKeepNick(l, NO, NO);   // 2.1.61: a nick on screen takes a changed gradient at once
                NSString *t = CLDTextOf(l);
                if (objc_getAssociatedObject(l, kNameUIDKey)) { CLDGenericPlace(l); continue; }
                if (t.length >= 3 && t.length <= 60 && !objc_getAssociatedObject(l, kHandledKey) &&
                    [CLDRegistry.shared knowsDisplayName:t]) { CLDGenericNote(l, t); fixed++; }
                continue;
            }
            [stack addObjectsFromArray:v.subviews];
        }
    }
    static int logged;
    if (fixed && logged++ < 8) CLDLog(@"badges: %lu name(s) on screen decorated late (%lu views looked at)", (unsigned long)fixed, (unsigned long)seen);
}

// 2.1.78 (owner: «в истории должно быть видно бейдж, регион»): the story's top bar (name over the time): the author's nick
// colours and badges after the name, the country the story was posted from after the time.
extern NSString *CLDRegionRealAwemeRegion(id aweme);
static const void *kStorySubKey = &kStorySubKey;
static NSString *CLDStoryFlag(NSString *code) {
    if (![code isKindOfClass:NSString.class] || code.length != 2) return nil;
    NSString *up = code.uppercaseString;
    unichar a = [up characterAtIndex:0], b = [up characterAtIndex:1];
    if (a < 'A' || a > 'Z' || b < 'A' || b > 'Z') return nil;
    uint32_t cps[2] = { 0x1F1E6 + (a - 'A'), 0x1F1E6 + (b - 'A') };
    NSString *flag = [[NSString alloc] initWithBytes:cps length:sizeof cps encoding:NSUTF32LittleEndianStringEncoding];
    NSString *name = [NSLocale.currentLocale localizedStringForCountryCode:up];
    return name.length ? [NSString stringWithFormat:@"%@ %@", flag, name] : flag;
}
static void CLDStoryTopBarNow(id comp) {
    UILabel *title = CLDValue(comp, @"titleLabel"), *sub = CLDValue(comp, @"subTitleLabel");
    if (![title isKindOfClass:UILabel.class] || !title.window) return;
    id ds = CLDValue(comp, @"dataService");
    id aweme = [ds respondsToSelector:NSSelectorFromString(@"currentDisplayingAweme")] ? ((id (*)(id, SEL))objc_msgSend)(ds, NSSelectorFromString(@"currentDisplayingAweme")) : nil;
    // 2.1.135 (owner 11.12, Saved 320565: «бейджи в историях и у людей без мода»): the story found by the component's other
    // names too, and what was found said once in the log
    if (!aweme) for (NSString *k in @[@"aweme", @"awemeModel", @"model", @"currentAweme"]) {
        id a = CLDValue(comp, k);
        if ([a isKindOfClass:NSClassFromString(@"AWEAwemeModel")]) { aweme = a; break; }
    }
    id user = aweme ? CLDValue(aweme, @"author") : nil;
    NSString *uid = user ? [CLDRegistry.shared uidFromUser:user] : nil;
    CLDUserStyle *style = uid && [CLDSettings.shared boolForKey:@"feature.badges"] ? [CLDRegistry.shared styleForUID:uid] : nil;
    static int told;
    if (told++ < 4) CLDLog(@"story bar: %@, author %@, %lu badge(s)", aweme ? @"story found" : @"no story", uid.length ? @"known" : @"unknown", (unsigned long)style.badges.count);
    objc_setAssociatedObject(title, kHandledKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CLDApplyNickTo(title, style);
    UIView *host = title.superview;
    if (host) {
        CGFloat end = CLDTextMaxX(title, host);
        CGFloat limit = host.bounds.size.width - 4;
        UIView *more = CLDValue(comp, @"moreButton");
        if ([more isKindOfClass:UIView.class] && more.window) limit = MIN(limit, [more convertRect:more.bounds toView:host].origin.x - 4);
        CGRect tf = [title convertRect:title.bounds toView:host];
        CLDPlaceBadgesIn(title, host, end, CGRectGetMidY(tf), limit, style, title);
    }
    if ([sub isKindOfClass:UILabel.class] && [CLDSettings.shared boolForKey:@"feature.videoMeta"]) {
        NSString *region = CLDStoryFlag(CLDRegionRealAwemeRegion(aweme));
        NSString *have = sub.text ?: @"", *mine = objc_getAssociatedObject(sub, kStorySubKey);
        if (mine.length && [have hasSuffix:mine]) have = [have substringToIndex:have.length - mine.length];
        NSString *add = region.length ? [NSString stringWithFormat:@" · %@", region] : nil;
        objc_setAssociatedObject(sub, kStorySubKey, add, OBJC_ASSOCIATION_COPY_NONATOMIC);
        NSString *want = add ? [have stringByAppendingString:add] : have;
        if (![sub.text isEqualToString:want]) sub.text = want;
    }
}
static NSHashTable *gStoryBars;   // 2.1.135: drawn again when the badge lists change
static void CLDStoryTopBar(id comp) {
    if (!gStoryBars) gStoryBars = [NSHashTable weakObjectsHashTable];
    if (comp) [gStoryBars addObject:comp];
    @try { CLDStoryTopBarNow(comp); } @catch (__unused NSException *e) {}
    __weak id wc = comp;
    dispatch_async(dispatch_get_main_queue(), ^{ @try { CLDStoryTopBarNow(wc); } @catch (__unused NSException *e) {} });
}
%hook TTKStory2FeedTopBarViewComponent
- (void)updateTopBarInfo { %orig; CLDStoryTopBar(self); }
- (void)configTopBarUI { %orig; CLDStoryTopBar(self); }
%end

BOOL CLDModDisabled(void);
__attribute__((constructor)) static void CLDBadgeSweepInit(void) {
    if (CLDModDisabled()) return;   // 2.1.1 version gate
    static CFTimeInterval last;
    void (^sweep)(NSNotification *) = ^(__unused NSNotification *n) {
        gStyleGen++;
        // 2.1.22: the profile on screen gets its badges as soon as the lists are known (not only on its next layout)
        UIViewController *pvc = gLastProfileVC;
        if (pvc.view.window) {
            objc_setAssociatedObject(pvc, kScanKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            @try { CLDBadgeProfile(pvc); } @catch (__unused NSException *e) {}
        }
        CFTimeInterval now = CACurrentMediaTime();
        if (now - last < 0.6) return;   // at most every 0.6 s
        last = now;
        @try { CLDSweepVisibleNames(); } @catch (__unused NSException *e) {}
        for (id comp in gStoryBars.allObjects) @try { CLDStoryTopBarNow(comp); } @catch (__unused NSException *e) {}
    };
    [NSNotificationCenter.defaultCenter addObserverForName:CLDRegistryNamesChangedNotification object:nil
                                                     queue:NSOperationQueue.mainQueue usingBlock:sweep];
    // A screen just appeared (profile, repost list, comments): its names are looked at once it has settled.
    [NSNotificationCenter.defaultCenter addObserverForName:@"CLDSocialChanged" object:nil queue:NSOperationQueue.mainQueue usingBlock:sweep];
    // 2.1.61: the user's own gradient, its speed, the picked badge are settings: a change re-colours what is on screen
    [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) {
        static BOOL soon;
        gStyleGen++;
        if (soon) return;
        soon = YES;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            soon = NO;
            @try { CLDSweepVisibleNames(); } @catch (__unused NSException *e) {}
        });
    }];
}

// A screen that just opened (the repost list from a video, a profile, a sheet): its names are looked at again once
// its data has had a moment to arrive.
%hook UIViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    if (![CLDSettings.shared boolForKey:@"feature.badges"]) return;
    for (NSNumber *after in @[@0.5, @1.5]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(after.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            static CFTimeInterval last;
            CFTimeInterval now = CACurrentMediaTime();
            if (now - last < 0.4) return;
            last = now;
            @try { CLDSweepVisibleNames(); } @catch (__unused NSException *e) {}
        });
    }
}
%end

// 2.1.40 (owner: «когда смотришь просмотры своей истории, там не показываются градиенты, бейджи»): the story's viewers are
// a Swift cell (Story2ViewerListCell) whose name is a TUXLabel next to a user model the generic path cannot read, so it
// turned every name there down. The cell's own user (its Swift `user` → TTKStoryInteractionUser → AWEUserModel) and
// name label (lazy storage) are read directly, as the comment rows are.
static id CLDSwiftObject(id obj, const char *name) {
    Ivar iv = obj ? class_getInstanceVariable(object_getClass(obj), name) : NULL;
    if (!iv) return nil;
    const char *type = ivar_getTypeEncoding(iv);
    if (type && type[0] == '@') return object_getIvar(obj, iv);
    if (type && type[0] != '\0') return nil;
    void *p = *(void **)((uint8_t *)(__bridge void *)obj + ivar_getOffset(iv));
    if (!p || (uintptr_t)p < 0x100000 || ((uintptr_t)p & 7)) return nil;   // empty Swift storage
    if ((intptr_t)p >= 0 && malloc_zone_from_ptr(p) == NULL) return nil;   // not a live heap object
    id o = (__bridge id)p;
    return [o isKindOfClass:NSObject.class] ? o : nil;
}
static void CLDStoryViewerRow(UIView *cell) {
    UILabel *l = CLDSwiftObject(cell, "$__lazy_storage_$_nameLabel");
    if (![l isKindOfClass:UILabel.class]) return;
    id iu = CLDSwiftObject(cell, "user");
    id user = iu ? CLDValue(iu, @"user") : nil;
    CLDUserStyle *style = CLDStyleFor(user);
    objc_setAssociatedObject(l, kHandledKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CLDApplyNickTo(l, style);
    UIView *host = ((UICollectionViewCell *)cell).contentView;
    if (!style || !l.window) { CLDHideBadges(cell); return; }
    // 2.1.54 (owner: «в просмотрах истории неправильно отображаются бейджики, съезжают»): the name sits in a stack that
    // lays out AFTER the cell; the badges were placed by its old frame. The stack is laid out first now.
    for (UIView *v = l.superview; v && v != host; v = v.superview) [v layoutIfNeeded];
    if (l.bounds.size.width < 1) { CLDHideBadges(cell); return; }
    CGRect nf = [l convertRect:l.bounds toView:host];
    CGFloat midY = CLDLineMidY(l, host), half = MAX(MIN(nf.size.height / 2.0, 12.0), 6.0);
    CGFloat x = CLDTextMaxX(l, host);
    CLDRowScanGap(l.superview, host, midY, half, 2, &x, 30);
    CGFloat room = MIN(CLDRoomEnd(host, l, x, midY, half), host.bounds.size.width - 8);
    CLDPlaceBadgesIn(cell, host, x, midY, room, style, l);
}
%hook _TtC21TikTokSocialImplSwift20Story2ViewerListCell
- (void)layoutSubviews {
    %orig;
    @try { CLDStoryViewerRow((UIView *)self); } @catch (__unused NSException *e) {}
    __weak UIView *wc = (UIView *)self;   // the name's text often arrives a moment later
    dispatch_async(dispatch_get_main_queue(), ^{ UIView *c = wc; if (c.window) @try { CLDStoryViewerRow(c); } @catch (__unused NSException *e) {} });
}
%end

// 2.1.1 version gate: a revoked version installs none of these hooks (explicit %ctor instead of Logos auto-init).
BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    %init;
}
