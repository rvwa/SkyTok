// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// «Новый вид чатов» (always on since 2.1.6, owner: «убери переключатель… он должен быть всегда включён»; 2.1.4, owner: «чаты должны выглядеть точно так же, как на фото 9» —
// Material You: a deep accent-toned page, the back button in a tonal circle, call / menu in tonal rounded squares,
// «Написать…» as a pill, round tonal buttons around it). TikTok's chat screen (AWEIMMessageListViewController) is
// restyled on its own layout passes, by what things ARE (a text input at the bottom, small buttons in the header,
// message bubbles) — TikTok's layout, hit areas and behaviour stay as they are. Switching it off gives every changed
// view its colour / corners back.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDSettings.h"
#import "CLDTheme.h"
#import "CLDLogger.h"
#import "CLDGlassPlate.h"

static BOOL CLDChatLookOn(void) { return YES; }
static const void *kSavedKey = &kSavedKey;
static const void *kMaskKey = &kMaskKey;   // our corner mask of a header button
static const CGFloat kHeadPlate = 38;      // 2.1.48: the header buttons' plates, a little under TikTok's 44-46 pt buttons

static void CLDRestyle(UIView *v, UIColor *bg, CGFloat radius) {
    if (!objc_getAssociatedObject(v, kSavedKey))
        objc_setAssociatedObject(v, kSavedKey, @[v.backgroundColor ?: (id)NSNull.null, @(v.layer.cornerRadius), @(v.layer.masksToBounds)], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (bg && ![v.backgroundColor isEqual:bg]) v.backgroundColor = bg;
    if (fabs(v.layer.cornerRadius - radius) > 0.5) { v.layer.cornerRadius = radius; v.layer.cornerCurve = kCACornerCurveContinuous; }
}
static void CLDUnstyle(UIView *v) {   // one view gets TikTok's colour and corner back
    NSArray *s = objc_getAssociatedObject(v, kSavedKey);
    if (!s) return;
    v.backgroundColor = s[0] == NSNull.null ? nil : s[0];
    v.layer.cornerRadius = [s[1] doubleValue];
    v.layer.masksToBounds = [s[2] boolValue];
    objc_setAssociatedObject(v, kSavedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
__attribute__((unused)) static void CLDRestore(UIView *root) {   // the look is always on (2.1.6); kept for switching it off
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:root];
    for (int k = 0; q.count && k < 600; k++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        NSArray *s = objc_getAssociatedObject(v, kSavedKey);
        if (s) {
            v.backgroundColor = s[0] == NSNull.null ? nil : s[0];
            v.layer.cornerRadius = [s[1] doubleValue];
            v.layer.masksToBounds = [s[2] boolValue];
            objc_setAssociatedObject(v, kSavedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            if (v.layer.mask && v.layer.mask == objc_getAssociatedObject(v, kMaskKey)) v.layer.mask = nil;
        }
        [q addObjectsFromArray:v.subviews];
    }
}

// 2.1.10 (owner, photo 3 of 23.11): call and menu in the header are one connected group (outer corners round, inner
// ones nearly square), the buttons round the input are tonal circles, TikTok's quick replies above the input are
// rounded tonal chips.
static UIBezierPath *CLDCornerPath(CGRect r, CGFloat tl, CGFloat tr, CGFloat br, CGFloat bl) {
    CGFloat m = MIN(r.size.width, r.size.height) / 2;
    tl = MIN(tl, m); tr = MIN(tr, m); br = MIN(br, m); bl = MIN(bl, m);
    UIBezierPath *p = [UIBezierPath bezierPath];
    [p moveToPoint:CGPointMake(CGRectGetMinX(r) + tl, CGRectGetMinY(r))];
    [p addLineToPoint:CGPointMake(CGRectGetMaxX(r) - tr, CGRectGetMinY(r))];
    [p addArcWithCenter:CGPointMake(CGRectGetMaxX(r) - tr, CGRectGetMinY(r) + tr) radius:tr startAngle:-M_PI_2 endAngle:0 clockwise:YES];
    [p addLineToPoint:CGPointMake(CGRectGetMaxX(r), CGRectGetMaxY(r) - br)];
    [p addArcWithCenter:CGPointMake(CGRectGetMaxX(r) - br, CGRectGetMaxY(r) - br) radius:br startAngle:0 endAngle:M_PI_2 clockwise:YES];
    [p addLineToPoint:CGPointMake(CGRectGetMinX(r) + bl, CGRectGetMaxY(r))];
    [p addArcWithCenter:CGPointMake(CGRectGetMinX(r) + bl, CGRectGetMaxY(r) - bl) radius:bl startAngle:M_PI_2 endAngle:M_PI clockwise:YES];
    [p addLineToPoint:CGPointMake(CGRectGetMinX(r), CGRectGetMinY(r) + tl)];
    [p addArcWithCenter:CGPointMake(CGRectGetMinX(r) + tl, CGRectGetMinY(r) + tl) radius:tl startAngle:M_PI endAngle:-M_PI_2 clockwise:YES];
    [p closePath];
    return p;
}
// 2.1.48 (owner: «кнопки чуть меньше»): the plate is drawn inside the button (`r`), the button keeps its size and hit area.
static void CLDGroupMask(UIView *v, CGRect r, CGFloat tl, CGFloat tr, CGFloat br, CGFloat bl) {
    CAShapeLayer *m = objc_getAssociatedObject(v, kMaskKey);
    if (v.layer.mask && v.layer.mask != m) return;   // TikTok's own mask stays
    if (!m) { m = [CAShapeLayer layer]; objc_setAssociatedObject(v, kMaskKey, m, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    m.frame = v.bounds;
    m.path = CLDCornerPath(r, tl, tr, br, bl).CGPath;
    if (v.layer.mask != m) v.layer.mask = m;
    [CATransaction commit];
}

// 2.1.48 (owner: «новый вид чатов сделай и под ликвид глас»): with the Liquid Glass design every surface of the chat look is
// the tab bar's glass (CLDGlassPlate, one shared capture for the whole chat) instead of a tonal fill. `r` is in the host's
// bounds; `shape` (or a radius) is the plate's outline. Nil host / not glass: the plate goes.
static const void *kGlassPlateKey = &kGlassPlateKey;
static void CLDChatGlass(UIView *host, BOOL on, CGRect r, UIBezierPath *shape, CGFloat radius, BOOL lightUI) {
    CLDGlassPlate *g = objc_getAssociatedObject(host, kGlassPlateKey);
    if (!on) {
        if (g) { [g removeFromSuperview]; objc_setAssociatedObject(host, kGlassPlateKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        return;
    }
    if (!g) {
        g = [[CLDGlassPlate alloc] initWithGroup:@"cld.chat.glass"];
        objc_setAssociatedObject(host, kGlassPlateKey, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (g.superview != host) [host insertSubview:g atIndex:0];
    else if (host.subviews.firstObject != g) [host sendSubviewToBack:g];
    if (!CGRectEqualToRect(g.frame, r)) g.frame = r;
    g.lightUI = lightUI;
    if (shape) {
        UIBezierPath *p = [shape copy];
        [p applyTransform:CGAffineTransformMakeTranslation(-r.origin.x, -r.origin.y)];
        g.shape = p;
    } else { g.shape = nil; g.radius = radius; }
}

// 2.1.14 (owner: «новый вид чатов не работает, кнопки интерфейса должны быть как на фото»; the photo is the reference's chat).
// TikTok 47.8 draws its own round plate inside each header button (a view of the button's size, black at 50 %), over
// the button's own background: the mod's colour was under it. Such plates are cleared (and given back when the look
// goes) and the button wears the colour itself.
static void CLDClearPlates(UIView *b) {
    CGSize bs = b.bounds.size;
    for (UIView *s in b.subviews) {
        if ([s isKindOfClass:UIImageView.class] || [s isKindOfClass:UILabel.class] || s.hidden) continue;
        if (!s.backgroundColor || CGColorGetAlpha(s.backgroundColor.CGColor) < 0.05) continue;
        if (fabs(s.bounds.size.width - bs.width) > 6 || fabs(s.bounds.size.height - bs.height) > 6) continue;
        CLDRestyle(s, UIColor.clearColor, s.layer.cornerRadius);
    }
}

// A sticker or a picture message: an image view of 60 pt or more inside.
static BOOL CLDHoldsPicture(UIView *v, int depth) {
    for (UIView *c in v.subviews) {
        if ([c isKindOfClass:UIImageView.class] && c.bounds.size.width >= 60 && c.bounds.size.height >= 60) return YES;
        if (depth > 0 && CLDHoldsPicture(c, depth - 1)) return YES;
    }
    return NO;
}
// 19.12 (owner's photos of the new chat: the back arrow on a grey circle, the camera a tonal circle, the input one long
// pill with the mic, gallery, stickers and «+» inside it, the sticker button a filled accent square): plates of our own,
// laid BEHIND a view in its superview (a button smaller than its plate is not clipped), found again by key.
static CALayer *CLDPlateBehind(UIView *v, const void *key, CGRect frameInSuper, CGFloat radius, UIColor *color) {
    CALayer *pl = objc_getAssociatedObject(v, key);
    if (!v.superview || !color) {
        [pl removeFromSuperlayer];
        if (pl) objc_setAssociatedObject(v, key, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return nil;
    }
    if (!pl) {
        pl = [CALayer layer];
        pl.cornerCurve = kCACornerCurveContinuous;
        objc_setAssociatedObject(v, key, pl, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (pl.superlayer != v.superview.layer) [v.superview.layer insertSublayer:pl below:v.layer];
    pl.frame = frameInSuper;
    pl.cornerRadius = radius;
    pl.backgroundColor = color.CGColor;
    [CATransaction commit];
    return pl;
}
// What a control is for: the classes of the objects its actions go to (TikTok's input is built of «feature packs» —
// ChatInputCameraFeaturePack, ChatInputStickerFeaturePack…) and its accessibility label / identifier. Never its text.
static NSString *CLDControlOwner(UIView *v) {
    NSMutableString *o = [NSMutableString string];
    if ([v isKindOfClass:UIControl.class]) for (id t in ((UIControl *)v).allTargets) [o appendFormat:@"%@ ", NSStringFromClass([t class])];
    if (v.accessibilityIdentifier.length) [o appendFormat:@"#%@ ", v.accessibilityIdentifier];
    if (v.accessibilityLabel.length) [o appendFormat:@"%@", v.accessibilityLabel];
    return o;
}
static BOOL CLDIsStickerControl(UIView *v) {
    NSString *o = CLDControlOwner(v).lowercaseString;
    return [o containsString:@"sticker"] || [o containsString:@"стикер"] || [o containsString:@"emoji"] || [o containsString:@"эмодзи"];
}
static BOOL CLDIsCameraControl(UIView *v) {
    NSString *o = CLDControlOwner(v).lowercaseString;
    return [o containsString:@"camera"] || [o containsString:@"камер"];
}

static void CLDChatLookApply(UIViewController *vc) {
    UIView *root = vc.view;
    if (!root.window) return;
    CLDTheme *t = CLDTheme.shared;
    BOOL dark = root.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
    // 2.1.16 (owner: «новый вид чатов работает, но сделай элементы менее прозрачными»): solid surfaces, the accent mixed in
    CGFloat ar = 0, ag = 0, ab = 0, aa = 1;
    [t.accentBright getRed:&ar green:&ag blue:&ab alpha:&aa];
    CGFloat sv = dark ? 0.15 : 0.92, mixA = dark ? 0.32 : 0.24;
    UIColor *tonal = [UIColor colorWithRed:sv + (ar - sv) * mixA green:sv + (ag - sv) * mixA blue:sv + (ab - sv) * mixA alpha:0.97];
    // the reference's chat: the back button, the input and the round buttons by it on a neutral surface, call · menu in the accent
    UIColor *plain = dark ? [UIColor colorWithWhite:0.16 alpha:0.96] : [UIColor colorWithWhite:0.93 alpha:0.97];
    BOOL glass = t.design == CLDDesignGlass;
    // 2.1.6 (owner: «новый вид чатов делает обои в чатах чёрными, хотя должен менять только интерфейс»): the page itself
    // (and with it the chat's wallpaper) is left alone; only the input, the header's buttons and the bubbles change.
    CGFloat H = root.bounds.size.height, W = root.bounds.size.width;
    Class listCls = NSClassFromString(@"AWEIMMessageListCollectionView");
    NSMutableArray<UIView *> *headRight = [NSMutableArray array], *bottom = [NSMutableArray array], *chips = [NSMutableArray array];
    UIView *inputBox = nil, *backBtn = nil, *textIn = nil;
    NSMutableArray<UIView *> *ctrls = [NSMutableArray array], *cells = [NSMutableArray array];
    NSMutableArray<NSArray *> *q = [NSMutableArray array];
    for (UIView *v in root.subviews) [q addObject:@[v, @NO]];
    for (int k = 0; q.count && k < 900; k++) {
        NSArray *it = q.firstObject; [q removeObjectAtIndex:0];
        UIView *v = it[0];
        BOOL inList = [it[1] boolValue] || (listCls && [v isKindOfClass:listCls]);
        if (v.hidden || v.alpha < 0.01) continue;
        CGRect f = [v convertRect:v.bounds toView:root];
        NSString *cls = NSStringFromClass(v.class);
        // the text input's capsule at the bottom
        // 19.12: with the keyboard up the input stands near the middle of the screen (the server's reports: «input no» in
        // a tenth of the passes) — the lowest text input below the header is the chat's
        if (!inList && ([v isKindOfClass:UITextView.class] || [v isKindOfClass:UITextField.class]) && CGRectGetMinY(f) > H * 0.25
            && f.size.width > 100 && (!textIn || CGRectGetMinY(f) > CGRectGetMinY([textIn convertRect:textIn.bounds toView:root]))) {
            textIn = v;
            continue;
        }
        // small buttons in the header: the back button a tonal circle, the ones on the right a connected group
        if (!inList && [v isKindOfClass:UIButton.class] && CGRectGetMaxY(f) < H * 0.16 && f.size.width >= 24 && f.size.width <= 56 && f.size.height >= 24 && f.size.height <= 56) {
            CLDClearPlates(v);
            if (CGRectGetMidX(f) < W * 0.25) backBtn = v;
            else if (CGRectGetMidX(f) > W * 0.5) [headRight addObject:v];
            else { CLDRestyle(v, glass ? UIColor.clearColor : plain, 14); CLDChatGlass(v, glass, v.bounds, nil, 14, !dark); }
            continue;
        }
        // the buttons round the input (camera, gallery, stickers, «+», the heart): any control of an icon's size; which of
        // them stand in the input's row is decided once the input is known
        if (!inList && [v isKindOfClass:UIControl.class] && ![v isKindOfClass:UITextField.class] && CGRectGetMinY(f) > H * 0.25
            && f.size.width >= 20 && f.size.width <= 60 && f.size.height >= 20 && f.size.height <= 60) {
            [ctrls addObject:v];
            continue;
        }
        // TikTok's quick replies above the input: cells of a sideways list
        if (!inList && [v isKindOfClass:UICollectionViewCell.class] && CGRectGetMinY(f) > H * 0.25 && f.size.height >= 26 && f.size.height <= 48
            && f.size.width >= 36 && f.size.width < W * 0.8) {
            UIView *sv = v.superview;
            UICollectionViewFlowLayout *fl = [sv isKindOfClass:UICollectionView.class] && [((UICollectionView *)sv).collectionViewLayout isKindOfClass:UICollectionViewFlowLayout.class]
                ? (UICollectionViewFlowLayout *)((UICollectionView *)sv).collectionViewLayout : nil;
            // a sideways list, or any list of one row (the reference's chips are a plain row of three)
            if (fl.scrollDirection == UICollectionViewScrollDirectionHorizontal || sv.bounds.size.height <= 56) { [cells addObject:v]; continue; }
        }
        // message bubbles (inside a message cell, never the page-wide wallpaper / background views): rounder corners
        // 2.1.22 (owner: «стикеры закругляются, даже если функция вырублена»): a bubble that holds a sticker or a picture
        // keeps its corners unless «Круглые стикеры» is on.
        if ([cls containsString:@"Bubble"] && ![cls containsString:@"Background"] && ![cls containsString:@"Wallpaper"]
            && f.size.width > 40 && f.size.height > 24 && f.size.width < W * 0.9 && f.size.height < H * 0.6
            && ([CLDSettings.shared boolForKey:@"stickers.round"] || !CLDHoldsPicture(v, 4))) {
            CLDRestyle(v, nil, MIN(22, f.size.height / 2));
            v.layer.masksToBounds = YES;
        }
        for (UIView *s in v.subviews) [q addObject:@[s, @(inList)]];
    }
    UIColor *plainSolid = dark ? [UIColor colorWithWhite:0.16 alpha:1] : [UIColor colorWithWhite:0.93 alpha:1];
    if (textIn) {
        // 24.12 (Saved 337806: «каретка обрезано»): the pill is TikTok's box round the text, never the text field: a text field
        // clips what is in it, so painted and rounded itself it cut the caret (and the first letter) along its corner. The box
        // may stand a step further up, over a wrapper as wide as the screen. No box found: a plate behind the field.
        UIView *box = textIn;
        BOOL passed = NO;
        int up = 0;
        for (UIView *a = textIn.superview; a && a != root && up < 5; a = a.superview, up++) {
            CGRect bf = [a convertRect:a.bounds toView:root];
            BOOL fits = bf.size.height <= 64 && bf.size.width > 140 && bf.size.width < W - 20 && (box == textIn || up < 3);
            if (fits && passed)   // over a wrapper: only a box one can see, not the row that holds the camera as well
                fits = bf.size.width < W * 0.88 && (a.layer.cornerRadius > 4 || (a.backgroundColor && CGColorGetAlpha(a.backgroundColor.CGColor) > 0.05));
            if (fits) { box = a; passed = NO; }
            else if (box != textIn) break;
            else passed = YES;
        }
        CGFloat br = MIN(box.bounds.size.height / 2, 26);
        if (box != textIn) {
            CLDUnstyle(textIn);
            CLDChatGlass(textIn, NO, CGRectZero, nil, 0, NO);
            CLDRestyle(box, glass ? UIColor.clearColor : plainSolid, br);
            CLDChatGlass(box, glass, box.bounds, nil, br, !dark);
        } else {
            CLDUnstyle(textIn);
            if (glass) CLDChatGlass(textIn, YES, textIn.bounds, nil, br, !dark);
        }
        inputBox = box;
    }
    CGRect boxF = inputBox ? [inputBox convertRect:inputBox.bounds toView:root] : CGRectNull;
    for (UIView *v in ctrls) {
        if (!inputBox) break;
        CGRect f = [v convertRect:v.bounds toView:root];
        if (fabs(CGRectGetMidY(f) - CGRectGetMidY(boxF)) <= boxF.size.height / 2 + 10) [bottom addObject:v];
    }
    for (UIView *c in cells) {
        if (!inputBox) break;
        CGRect f = [c convertRect:c.bounds toView:root];
        if (CGRectGetMaxY(f) <= CGRectGetMinY(boxF) + 4 && CGRectGetMinY(f) > CGRectGetMinY(boxF) - 80) [chips addObject:c];
    }
    // The header's right buttons, left to right: neighbours (gap ≤ 12 pt) form one group.
    [headRight sortUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
        CGFloat xa = [a convertRect:a.bounds toView:root].origin.x, xb = [b convertRect:b.bounds toView:root].origin.x;
        return xa < xb ? NSOrderedAscending : xa > xb ? NSOrderedDescending : NSOrderedSame;
    }];
    for (NSUInteger i = 0; i < headRight.count; i++) {
        UIView *v = headRight[i];
        CGRect f = [v convertRect:v.bounds toView:root];
        CGRect pf = i > 0 ? [headRight[i - 1] convertRect:headRight[i - 1].bounds toView:root] : CGRectNull;
        CGRect nf = i + 1 < headRight.count ? [headRight[i + 1] convertRect:headRight[i + 1].bounds toView:root] : CGRectNull;
        BOOL joinL = !CGRectIsNull(pf) && CGRectGetMinX(f) - CGRectGetMaxX(pf) <= 12 && fabs(CGRectGetMidY(f) - CGRectGetMidY(pf)) < 6;
        BOOL joinR = !CGRectIsNull(nf) && CGRectGetMinX(nf) - CGRectGetMaxX(f) <= 12 && fabs(CGRectGetMidY(f) - CGRectGetMidY(nf)) < 6;
        CGFloat inV = MAX(0, (v.bounds.size.height - kHeadPlate) / 2), inH = MIN(2.5, inV);
        CGRect r = CGRectInset(v.bounds, inH, inV);
        CGFloat big = MIN(r.size.width, r.size.height) / 2, small = 5;
        CGFloat tl = joinL ? small : big, tr = joinR ? small : big;
        if (glass) {
            CLDRestyle(v, UIColor.clearColor, 0);
            CAShapeLayer *m = objc_getAssociatedObject(v, kMaskKey);
            if (m && v.layer.mask == m) v.layer.mask = nil;
            CLDChatGlass(v, YES, r, CLDCornerPath(r, tl, tr, tr, tl), 0, !dark);
        } else {
            CLDChatGlass(v, NO, CGRectZero, nil, 0, NO);
            CLDRestyle(v, tonal, 0);
            CLDGroupMask(v, r, tl, tr, tr, tl);
        }
    }
    // 2.1.47 (owner: «кружок для стрелочки назад чуть меньше»): the back button's circle was the button's own size, a
    // few points under the call · menu group beside it. The circle is now as tall as that group (a plate behind the
    // arrow, centred on it; the button and its hit area stay TikTok's).
    // 2.1.48: as tall as the group's plates (kHeadPlate), smaller than the button when the button is bigger
    // 2.1.62 (owner: «в новом виде чата убери подложку круглую под стрелочкой назад»): the arrow stands on its own — no
    // plate, no glass, and TikTok's own dark circle in the button is cleared too.
    // 19.12 (owner's new photo of the chat): the arrow on a neutral circle as tall as the call · menu group again.
    // 19.12, 2.1.164 (owner, Saved 331762: «в новом виде чатов убери фон у стрелочки, которая назад ведёт, она старая должна
    // остаться»): back to 2.1.62 — the arrow alone, no plate and no glass; TikTok's own circle in the button stays cleared.
    if (backBtn) {
        CGFloat own = MIN(backBtn.bounds.size.width, backBtn.bounds.size.height);
        static const void *kPlateKey = &kPlateKey;
        CALayer *plate = objc_getAssociatedObject(backBtn, kPlateKey);
        if (plate) { [plate removeFromSuperlayer]; objc_setAssociatedObject(backBtn, kPlateKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        CLDRestyle(backBtn, UIColor.clearColor, own / 2);
        CLDClearPlates(backBtn);
        static const void *kBackPlateKey = &kBackPlateKey;
        CLDPlateBehind(backBtn, kBackPlateKey, CGRectZero, 0, nil);   // a plate left by 2.1.162–2.1.163 goes
        CLDChatGlass(backBtn, NO, CGRectZero, nil, 0, NO);
    }
    static const void *kCamPlateKey = &kCamPlateKey, *kStickPlateKey = &kStickPlateKey, *kTintKey = &kTintKey, *kPillKey = &kPillKey;
    NSUInteger nCam = 0, nStick = 0;
    CGFloat pillMaxX = CGRectIsNull(boxF) ? 0 : CGRectGetMaxX(boxF);
    UIColor *accent = t.accentBright ?: UIColor.systemTealColor;
    for (UIView *v in bottom) {
        CGRect f = [v convertRect:v.bounds toView:root];
        CLDClearPlates(v);
        BOOL left = CGRectGetMaxX(f) <= CGRectGetMinX(boxF) + 4;
        BOOL cam = left || CLDIsCameraControl(v), stick = !cam && CLDIsStickerControl(v);
        if (!left && CGRectGetMinX(f) >= CGRectGetMaxX(boxF) - 4) pillMaxX = MAX(pillMaxX, CGRectGetMaxX(f) + 6);
        CGFloat side = MIN(MAX(MIN(f.size.width, f.size.height), 36), boxF.size.height + 4);
        CGRect pr = CGRectMake(CGRectGetMidX(v.bounds) - side / 2, CGRectGetMidY(v.bounds) - side / 2, side, side);
        if (![v isKindOfClass:UITextField.class] && !objc_getAssociatedObject(v, kTintKey))
            objc_setAssociatedObject(v, kTintKey, v.tintColor ?: (id)NSNull.null, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CLDRestyle(v, UIColor.clearColor, MIN(v.bounds.size.width, v.bounds.size.height) / 2);
        if (glass) {
            CLDPlateBehind(v, kCamPlateKey, CGRectZero, 0, nil);
            CLDPlateBehind(v, kStickPlateKey, CGRectZero, 0, nil);
            CLDChatGlass(v, cam, pr, nil, side / 2, !dark);
            continue;
        }
        CLDChatGlass(v, NO, CGRectZero, nil, 0, NO);
        CGRect inSuper = [v convertRect:pr toView:v.superview];
        CLDPlateBehind(v, kCamPlateKey, inSuper, side / 2, cam ? tonal : nil);
        CLDPlateBehind(v, kStickPlateKey, CGRectInset(inSuper, 0, 2), 12, stick ? accent : nil);
        if (stick) v.tintColor = UIColor.whiteColor;
        else {
            id was = objc_getAssociatedObject(v, kTintKey);
            if (was && was != NSNull.null && ![v.tintColor isEqual:was]) v.tintColor = was;
        }
        nCam += cam; nStick += stick;
    }
    // the input and the buttons right of it: one pill (a plate under both, the input's own colour, opaque — no seam)
    if (inputBox) {
        BOOL wide = !glass && (pillMaxX > CGRectGetMaxX(boxF) + 1 || inputBox == textIn);
        UIView *host = inputBox.superview;
        CGRect pill = CGRectMake(CGRectGetMinX(boxF), CGRectGetMinY(boxF), pillMaxX - CGRectGetMinX(boxF), boxF.size.height);
        CLDPlateBehind(inputBox, kPillKey, wide && host ? [root convertRect:pill toView:host] : CGRectZero, MIN(boxF.size.height / 2, 26),
                       wide && host ? plainSolid : nil);
    }
    // TikTok's quick replies above the input: whole pills (the photo's ❤️ · Share post · Saved replies)
    for (UIView *c in chips) {
        UIView *cv = ((UICollectionViewCell *)c).contentView;
        CGFloat cr = cv.bounds.size.height / 2;
        CLDRestyle(cv, glass ? UIColor.clearColor : plainSolid, cr);
        CLDChatGlass(cv, glass, cv.bounds, nil, cr, !dark);
        cv.layer.masksToBounds = YES;
    }
    {   // twice a session: what stands in the input's row (classes and sizes only — the developer report)
        static int told;
        if (bottom.count && told < 2) {
            told++;
            NSMutableString *o = [NSMutableString string];
            for (UIView *v in bottom) {
                CGRect f = [v convertRect:v.bounds toView:root];
                NSString *own = CLDControlOwner(v);
                [o appendFormat:@"%@ %.0fx%.0f %@ [%@]; ", NSStringFromClass(v.class), f.size.width, f.size.height,
                 CGRectGetMaxX(f) <= CGRectGetMinX(boxF) + 4 ? @"left" : CGRectGetMinX(f) >= CGRectGetMaxX(boxF) - 4 ? @"right" : @"in",
                 own.length > 80 ? [own substringToIndex:80] : own];
            }
            CLDLog(@"chat look controls (camera %lu, sticker %lu): %@", (unsigned long)nCam, (unsigned long)nStick, o);
        }
    }
    // 2.1.19 (owner's photo 5: «когда в чате нет обоев, то всё норм, а когда есть, появляется такая полоса»): with a
    // wallpaper TikTok leaves the strip under the input see-through, and the accent tint of TikTok's surfaces turned that
    // strip into a full-width band of the accent. On a chat with a wallpaper the full-width plates the input sits in
    // stay clear (their own colour comes back without a wallpaper).
    {
        BOOL wall = NO;
        NSMutableArray<UIView *> *wq = [NSMutableArray arrayWithObject:root];
        for (int k = 0; wq.count && k < 400 && !wall; k++) {
            UIView *v = wq.firstObject; [wq removeObjectAtIndex:0];
            if (v.hidden || v.alpha < 0.01) continue;
            NSString *cn = NSStringFromClass(v.class);
            if (([cn containsString:@"Wallpaper"] || [cn containsString:@"ChatBackground"]) && v.bounds.size.width >= W * 0.9) { wall = YES; break; }
            if (!listCls || ![v isKindOfClass:listCls]) [wq addObjectsFromArray:v.subviews];
        }
        static const void *kStripKey = &kStripKey;
        for (UIView *b = inputBox.superview; b && b != root; b = b.superview) {
            CGRect bf = [b convertRect:b.bounds toView:root];
            if (bf.size.width < W * 0.95 || CGRectGetMinY(bf) < H * 0.55) continue;
            id saved = objc_getAssociatedObject(b, kStripKey);
            if (wall) {
                if (!saved) objc_setAssociatedObject(b, kStripKey, b.backgroundColor ?: (id)NSNull.null, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                if (b.backgroundColor && CGColorGetAlpha(b.backgroundColor.CGColor) > 0.01) b.backgroundColor = UIColor.clearColor;
            } else if (saved) {
                b.backgroundColor = saved == NSNull.null ? nil : saved;
                objc_setAssociatedObject(b, kStripKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
        }
        static int toldWall;
        if (wall && toldWall++ < 2) CLDLog(@"chat look: wallpaper chat, strip under the input kept clear");
    }
    {   // once a minute at most: what the look found on this chat screen (the developer report)
        static CFTimeInterval said;
        CFTimeInterval now = CACurrentMediaTime();
        if (now - said > 60) {
            said = now;
            CLDLog(@"chat look: input %@, header right %lu, round %lu, chips %lu", inputBox ? (CGRectGetMaxY(boxF) < H * 0.7 ? @"yes (keyboard)" : @"yes") : @"no",
                   (unsigned long)headRight.count, (unsigned long)bottom.count, (unsigned long)chips.count);
        }
    }
}

// 2.1.15 (owner: «новый вид чата всё так же не отображается»): in TikTok 47.8 the chat is a container — the header is
// the container's, the list of messages (AWEIMMessageListViewController) and the input (TikTokIMImplSwift's
// ChatInputViewController) are children of it. The look only looked inside the list, where neither the header's buttons
// nor the input are. It now goes over the whole chat screen: the outermost view controller above the list or the input
// that is still the chat's own (the one a navigation or tab controller holds).
static UIViewController *CLDChatScreen(UIViewController *vc) {
    UIViewController *top = vc;
    while (top.parentViewController && ![top.parentViewController isKindOfClass:UINavigationController.class]
           && ![top.parentViewController isKindOfClass:UITabBarController.class]) top = top.parentViewController;
    return top;
}
static BOOL CLDHoldsMessageList(UIViewController *vc, int depth) {
    static Class list;
    if (!list) list = NSClassFromString(@"AWEIMMessageListViewController");
    if (!vc || depth > 4 || !list) return NO;
    if ([vc isKindOfClass:list]) return YES;
    for (UIViewController *c in vc.childViewControllers) if (CLDHoldsMessageList(c, depth + 1)) return YES;
    return NO;
}
// 2.1.47 (owner: «в новом виде чатов материал 3 появляется только после любого взаимодействия с чатом»): the first
// passes came while the chat was still sliding in (no window yet), and each one used up the half-second limit; the
// header and the input TikTok lays out right after were then left as they were until a touch laid the screen out again.
// A pass without a window does not count, a pass the limit holds back runs at the end of it, and the look is put on
// again a little after the chat has opened.
static void CLDChatLookPass(UIViewController *vc) {
    @try {
        UIViewController *screen = CLDChatScreen(vc);
        if (!screen.view.window) return;
        if (!CLDHoldsMessageList(screen, 0)) return;   // the input is a chat's only when a list of messages is beside it
        static CFTimeInterval last;
        static __weak UIViewController *lastScreen;
        static BOOL trailing;
        CFTimeInterval now = CACurrentMediaTime();
        if (now - last < 0.5 && lastScreen == screen) {   // at most 2 passes a second per screen; the held one comes after
            if (!trailing) {
                trailing = YES;
                __weak UIViewController *ws = screen;
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((0.5 - (now - last) + 0.02) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    trailing = NO;
                    if (ws) CLDChatLookPass(ws);
                });
            }
            return;
        }
        last = now;
        lastScreen = screen;
        objc_setAssociatedObject(screen, kSavedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CLDChatLookApply(screen);
    } @catch (__unused NSException *e) {}
}

// 21.12 (owner, Saved 332797: «ПОФИКСИ ЗАВИСАНИЯ», «пофикси зависание в лс при печати!!!»): the list lays out on every
// letter typed (the input beside it grows, the keyboard's accessory moves), and each layout asked for a pass over up to
// 900 views — twice a second, for as long as the chat was open, because a pass itself (masks, corners) lays the screen out
// again. A pass now goes only when what it styles can have changed: the list's frame (keyboard, a new line in the input),
// its content (a new message), which messages are on screen (scrolling), or the screen's size.
static const void *kListSigKey = &kListSigKey;
static UICollectionView *CLDMessageList(UIView *root) {
    static Class listCls;
    if (!listCls) listCls = NSClassFromString(@"AWEIMMessageListCollectionView");
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:root];
    for (int k = 0; q.count && k < 60; k++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        if ((listCls && [v isKindOfClass:listCls]) || (!listCls && [v isKindOfClass:UICollectionView.class])) return (UICollectionView *)v;
        [q addObjectsFromArray:v.subviews];
    }
    return nil;
}
static NSString *CLDListSignature(UIViewController *vc) {
    static const void *kListKey = &kListKey;
    // 22.12: held weakly (a table with one weak place). A bare ASSIGN pointed at freed memory once TikTok made the chat's list anew.
    NSPointerArray *box = objc_getAssociatedObject(vc, kListKey);
    UICollectionView *cv = box.count ? (__bridge UICollectionView *)[box pointerAtIndex:0] : nil;
    if (!cv || !cv.window) {
        cv = CLDMessageList(vc.view);
        if (cv) {
            box = [NSPointerArray weakObjectsPointerArray];
            [box addPointer:(__bridge void *)cv];
            objc_setAssociatedObject(vc, kListKey, box, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
    CGSize root = vc.view.bounds.size;
    if (!cv) return [NSString stringWithFormat:@"%.0fx%.0f", root.width, root.height];
    NSIndexPath *first = nil;
    for (NSIndexPath *ip in cv.indexPathsForVisibleItems) if (!first || [ip compare:first] == NSOrderedAscending) first = ip;
    CGRect f = cv.frame;
    return [NSString stringWithFormat:@"%.0fx%.0f|%.0f,%.0f,%.0f,%.0f|%.0f|%lu|%ld.%ld|%.0f", root.width, root.height,
            f.origin.x, f.origin.y, f.size.width, f.size.height, cv.contentSize.height,
            (unsigned long)cv.visibleCells.count, (long)first.section, (long)first.item, floor(cv.contentOffset.y / 40)];
}
// 22.12 (owner: «зависание в лс, при попытке ответить, напечатать, нажать на кнопку стикеров»): a pass ran inside the layout
// that asked for it, and TikTok lays the chat out from within the input's own layout: plates, masks and corners were put
// in while the views above were still being measured, which starts the measuring again. Layouts now only ask; the look at
// the list and the pass itself run on the next turn of the run loop, once for all the layouts of this one.
static void CLDChatLookSoon(UIViewController *vc, BOOL list) {
    static const void *kAskedKey = &kAskedKey;
    if (objc_getAssociatedObject(vc, kAskedKey)) return;
    objc_setAssociatedObject(vc, kAskedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak UIViewController *wvc = vc;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *c = wvc;
        if (!c) return;
        objc_setAssociatedObject(c, kAskedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (list) {
            @try {
                NSString *sig = CLDListSignature(c);
                if ([sig isEqualToString:objc_getAssociatedObject(c, kListSigKey)]) return;   // a letter typed: nothing to restyle
                objc_setAssociatedObject(c, kListSigKey, sig, OBJC_ASSOCIATION_COPY_NONATOMIC);
            } @catch (__unused NSException *e) { return; }
        }
        CLDChatLookPass(c);
    });
}
%hook AWEIMMessageListViewController
- (void)viewDidLayoutSubviews {
    %orig;
    if (CLDChatLookOn()) CLDChatLookSoon((UIViewController *)self, YES);
}
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    if (!CLDChatLookOn()) return;
    UIViewController *vc = (UIViewController *)self;
    // the input and the header are laid out after the list: one more pass once all of it is there
    __weak UIViewController *wvc = vc;
    for (NSNumber *after in @[@0.05, @0.6, @1.6]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(after.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (wvc) CLDChatLookPass(wvc);
        });
    }
}
%end

%group ChatInput
%hook _TtC17TikTokIMImplSwift23ChatInputViewController
// 2.1.98 (owner: «в чатах просто зависает», «зависания при попытке напечатать текст»): typing lays the input out on every
// letter, and every one started a walk over the whole chat. The input asks for the look again only when its size
// changes (a new line, the keyboard); the list's own layouts still do.
- (void)viewDidLayoutSubviews {
    %orig;
    if (!CLDChatLookOn()) return;
    static const void *kInputSizeKey = &kInputSizeKey;
    UIViewController *vc = (UIViewController *)self;
    CGSize now = vc.view.bounds.size;
    NSValue *was = objc_getAssociatedObject(vc, kInputSizeKey);
    if (was && CGSizeEqualToSize(was.CGSizeValue, now)) return;
    objc_setAssociatedObject(vc, kInputSizeKey, [NSValue valueWithCGSize:now], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CLDChatLookSoon(vc, NO);
}
%end
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    if (objc_getClass("AWEIMMessageListViewController")) %init;
    if (objc_getClass("_TtC17TikTokIMImplSwift23ChatInputViewController")) %init(ChatInput);
}
