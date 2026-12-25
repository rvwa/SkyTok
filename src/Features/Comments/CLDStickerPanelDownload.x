// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// 2.1.61 (owner, photo 1: «кнопку скачать стикер поставь как системную, я обвёл куда, остальные кнопки подвинь»): in the
// sticker's own sheet (AWEIMStickerPreviewPanelViewController: «Поделиться», «Сохранить») a «Скачать» button of the same
// kind sits between the two, and the pill that lay over the sticker picture is hidden. The row is TikTok's stack, so the
// button joins it as one more item; the others make room by themselves (no frames are set by hand: no layout loop).
// It saves the sticker file to Photos (animated: as GIF), the same way as the long press in the comments.
#import "../../UI/Components/CLDGlyph.h"
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDLoc.h"
#import "CLDLogger.h"
#import "CLDSettings.h"
#import "CLDSafeKV.h"

void CLDStickerSave(NSURL *url, BOOL asVideo, void (^done)(BOOL ok));   // CLDStickerSaver.m
BOOL CLDModDisabled(void);
void CLDSaveSticker(UIView *panel);            // CLDDownloadHook.x: the player's file, the frames it plays, its file, its picture
void CLDStickerWordButtonGone(UIView *panel);  // CLDDownloadHook.x: the word button, where one was put before the round one

@interface CLDStickerDownloadButton : UIButton
@property (nonatomic, copy) NSURL *url;
@property (nonatomic, weak) UIView *source;   // 22.12: the sheet whose picture is the sticker (looked at on the tap)
@property (nonatomic, weak) id owner;         // its controller, when it names the sticker's file itself
@property (nonatomic, weak) UIView *like;     // the button whose colours it wears
@end
@implementation CLDStickerDownloadButton
@end

static const void *kDLKey = &kDLKey;

static id CLDSPGet(id o, NSString *k) {
    if (!o || !k.length) return nil;
    SEL s = NSSelectorFromString(k);
    if (![o respondsToSelector:s]) return nil;
    @try { return [o valueForKey:k]; } @catch (__unused NSException *e) { return nil; }
}
static NSURL *CLDSPURL(id x) {
    if ([x isKindOfClass:NSURL.class]) return x;
    if ([x isKindOfClass:NSString.class] && [x hasPrefix:@"http"]) return [NSURL URLWithString:x];
    for (NSString *k in @[@"originURLList", @"URLList", @"urlList"]) {
        id l = CLDSPGet(x, k);
        if ([l isKindOfClass:NSArray.class]) for (id u in l) if ([u isKindOfClass:NSString.class] && [u hasPrefix:@"http"]) return [NSURL URLWithString:u];
    }
    return nil;
}
static NSURL *CLDSPStickerURL(id vc) {
    NSURL *u = CLDSPURL(CLDSPGet(vc, @"stickerUrl"));
    if (!u) u = CLDSPURL(CLDSPGet(CLDSPGet(vc, @"stickerModel"), @"stickerUrl"));
    if (!u) u = CLDSPURL(CLDSPGet(CLDSPGet(CLDSPGet(vc, @"viewModel"), @"stickerModel"), @"stickerUrl"));
    return u;
}
static UILabel *CLDSPLabelOf(UIView *b) {
    if ([b isKindOfClass:UIButton.class]) return ((UIButton *)b).titleLabel;
    NSMutableArray *q = [NSMutableArray arrayWithObject:b];
    for (int n = 0; q.count && n < 20; n++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        if ([v isKindOfClass:UILabel.class]) return (UILabel *)v;
        [q addObjectsFromArray:v.subviews];
    }
    return nil;
}

// 2.1.128 (owner 10.12: «поставь кнопку скачивания стикера в то же место, где она у эталона, 1 в 1»): not a word button
// between TikTok's two any more, but a round one at the end of their row. It is as tall as their buttons, takes their
// background (or, if they draw none, a circle of their text colour at 12 %) and has Material's «download» arrow over a
// tray in their text colour. TikTok's two buttons share what is left of the row. When their buttons are stacked one under
// another, the round one sits to the right of the lowest, which gives up the width. A press springs it; a saved sticker
// shows a tick for a moment.
static UIBezierPath *CLDSPPath(const char *s) {
    UIBezierPath *p = [UIBezierPath bezierPath];
    char cmd = 'M';
    while (*s) {
        if (*s == ' ' || *s == ',') { s++; continue; }
        if ((*s >= 'A' && *s <= 'Z') || (*s >= 'a' && *s <= 'z')) { if (*s == 'Z' || *s == 'z') [p closePath]; else cmd = *s; s++; continue; }
        double v[6];
        int need = cmd == 'C' ? 6 : 2;
        for (int i = 0; i < need; i++) {
            while (*s == ' ' || *s == ',') s++;
            char *e = NULL;
            v[i] = strtod(s, &e);
            if (e == s) return p;
            s = e;
        }
        if (cmd == 'M') { [p moveToPoint:CGPointMake(v[0], v[1])]; cmd = 'L'; }
        else if (cmd == 'L') [p addLineToPoint:CGPointMake(v[0], v[1])];
        else if (cmd == 'C') [p addCurveToPoint:CGPointMake(v[4], v[5]) controlPoint1:CGPointMake(v[0], v[1]) controlPoint2:CGPointMake(v[2], v[3])];
        else return p;
    }
    return p;
}
// Material Symbols «download» (rounded, 24 × 24)
static UIImage *CLDSPGlyph(void) {
    static UIImage *img;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        UIBezierPath *path = CLDSPPath("M 11.725 15.825 C 11.642 15.792 11.558 15.733 11.475 15.65 L 7.7 11.875 C 7.55 11.72 7.479 11.54 7.487 11.334 "
            "C 7.496 11.128 7.572 10.95 7.715 10.8 C 7.872 10.65 8.054 10.575 8.262 10.575 C 8.471 10.575 8.65 10.65 8.8 10.8 L 11.25 13.275 "
            "L 11.25 4.75 C 11.25 4.537 11.322 4.359 11.467 4.216 C 11.612 4.072 11.791 4 12.005 4 C 12.218 4 12.396 4.072 12.537 4.216 "
            "C 12.679 4.359 12.75 4.537 12.75 4.75 L 12.75 13.275 L 15.225 10.8 C 15.372 10.65 15.546 10.579 15.747 10.588 "
            "C 15.949 10.596 16.128 10.675 16.285 10.825 C 16.428 10.975 16.5 11.154 16.5 11.363 C 16.5 11.571 16.425 11.75 16.275 11.9 "
            "L 12.525 15.65 C 12.442 15.733 12.357 15.792 12.272 15.825 C 12.186 15.858 12.094 15.875 11.997 15.875 "
            "C 11.899 15.875 11.808 15.858 11.725 15.825 Z M 5.5 20 C 5.1 20 4.75 19.85 4.45 19.55 C 4.15 19.25 4 18.9 4 18.5 "
            "L 4 15.675 C 4 15.463 4.072 15.284 4.217 15.141 C 4.362 14.997 4.541 14.925 4.754 14.925 C 4.968 14.925 5.146 14.997 5.287 15.141 "
            "C 5.429 15.284 5.5 15.463 5.5 15.675 L 5.5 18.5 L 18.5 18.5 L 18.5 15.675 C 18.5 15.463 18.572 15.284 18.717 15.141 "
            "C 18.861 14.997 19.041 14.925 19.255 14.925 C 19.468 14.925 19.646 14.997 19.788 15.141 C 19.929 15.284 20 15.463 20 15.675 "
            "L 20 18.5 C 20 18.9 19.85 19.25 19.55 19.55 C 19.25 19.85 18.9 20 18.5 20 L 5.5 20 Z");
        img = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(24, 24)] imageWithActions:^(__unused UIGraphicsImageRendererContext *c) {
            [UIColor.blackColor setFill];
            [path fill];
        }];
        img = [img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    });
    return img;
}
// their button's fill: its own colour, or a full-size view inside it that carries one
static UIColor *CLDSPGround(UIView *like, CGFloat *radius) {
    *radius = like.layer.cornerRadius;
    UIColor *c = like.backgroundColor;
    if (c && CGColorGetAlpha(c.CGColor) > 0.01) return c;
    for (UIView *v in like.subviews) {
        if (v.bounds.size.width < like.bounds.size.width - 2 || v.bounds.size.height < like.bounds.size.height - 2) continue;
        UIColor *x = v.backgroundColor;
        if (x && CGColorGetAlpha(x.CGColor) > 0.01) { *radius = v.layer.cornerRadius; return x; }
    }
    return nil;
}
static void CLDSPSaveTapped(CLDStickerDownloadButton *x) {
    if (!x || !x.enabled) return;
    x.enabled = NO;
    [[UIImpactFeedbackGenerator.alloc initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
    __weak CLDStickerDownloadButton *wb = x;
    void (^finish)(BOOL) = ^(BOOL ok) {
        CLDStickerDownloadButton *y = wb;
        if (!y) return;
        [[UINotificationFeedbackGenerator new] notificationOccurred:ok ? UINotificationFeedbackTypeSuccess : UINotificationFeedbackTypeError];
        UIImage *mark = [UIImage cld_symbol:ok ? @"checkmark" : @"xmark" size:17 weight:UIImageSymbolWeightBold];
        y.accessibilityValue = ok ? CLDL(@"Сохранено") : CLDL(@"Не вышло");
        [UIView transitionWithView:y duration:0.2 options:UIViewAnimationOptionTransitionCrossDissolve
                        animations:^{ [y setImage:mark forState:UIControlStateNormal]; } completion:nil];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            CLDStickerDownloadButton *z = wb;
            if (!z) return;
            z.enabled = YES;
            z.accessibilityValue = nil;
            [UIView transitionWithView:z duration:0.2 options:UIViewAnimationOptionTransitionCrossDissolve
                            animations:^{ [z setImage:CLDSPGlyph() forState:UIControlStateNormal]; } completion:nil];
        });
    };
    // 22.12: the file is found now, on the tap — the picture has long loaded by then, and the sheet's layout passes no
    // longer look at it (a chat sheet lays out all the time while its sticker moves)
    NSURL *url = x.url;
    if (!url && x.owner) url = CLDSPStickerURL(x.owner);
    if (!url && x.source) {   // 23.12: the word button's own way — a moving sticker is saved moving; its notice tells the rest
        CLDSaveSticker(x.source);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ wb.enabled = YES; });
        return;
    }
    if (!url) { CLDLog(@"sticker sheet: no sticker file at the tap"); finish(NO); return; }
    x.url = url;
    NSString *ext = url.pathExtension.lowercaseString;
    CLDStickerSave(url, [ext isEqualToString:@"mp4"] || [ext isEqualToString:@"mov"], finish);
}
static NSString *CLDSPTitle(UIView *b) { return CLDSPLabelOf(b).text ?: @""; }
static UIColor *CLDSPIconInk(UIView *button);
static CGFloat CLDSPLight(UIColor *c, UIColor *under) {   // the relative luminance of a colour, over what is under it
    CGFloat a[4] = { 0, 0, 0, 1 }, b[4] = { 0, 0, 0, 1 }, sum = 0;
    static const CGFloat k[3] = { 0.2126, 0.7152, 0.0722 };
    if (![c getRed:&a[0] green:&a[1] blue:&a[2] alpha:&a[3]]) return -1;
    if (a[3] < 0.99 && ![under getRed:&b[0] green:&b[1] blue:&b[2] alpha:&b[3]]) return -1;
    for (int i = 0; i < 3; i++) {
        CGFloat x = MAX(0, MIN(1, a[i] * a[3] + b[i] * (1 - a[3])));
        sum += k[i] * (x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4));
    }
    return sum;
}
// 24.12 (Saved 338122: a white arrow on a pale circle): the colours were read once, on the sheet's first pass, before TikTok had
// made its button a quiet one. They are read on every pass now and set only when they changed; an arrow that would not be
// seen on the circle (under 3 : 1) is black or white instead.
static void CLDSPDress(CLDStickerDownloadButton *b) {
    UIView *like = b.like;
    if (!like) return;
    UITraitCollection *tc = b.window ? b.traitCollection : like.traitCollection;
    UIColor *ink = (CLDSPTitle(like).length ? nil : CLDSPIconInk(like)) ?: CLDSPLabelOf(like).textColor ?: UIColor.labelColor;
    CGFloat r = 0;
    UIColor *ground = CLDSPGround(like, &r) ?: [ink colorWithAlphaComponent:0.12];
    ink = [ink resolvedColorWithTraitCollection:tc];
    ground = [ground resolvedColorWithTraitCollection:tc];
    UIColor *sheet = [UIColor.systemBackgroundColor resolvedColorWithTraitCollection:tc];
    CGFloat g = CLDSPLight(ground, sheet), i = CLDSPLight(ink, sheet);
    if (g >= 0 && i >= 0 && (MAX(g, i) + 0.05) / (MIN(g, i) + 0.05) < 3) ink = g > 0.18 ? UIColor.blackColor : UIColor.whiteColor;
    if (![b.backgroundColor isEqual:ground]) b.backgroundColor = ground;
    if (![b.tintColor isEqual:ink]) b.tintColor = ink;
}
static CLDStickerDownloadButton *CLDSPRound(UIView *like, CGFloat tall, NSURL *url) {
    CLDStickerDownloadButton *b = [CLDStickerDownloadButton buttonWithType:UIButtonTypeCustom];
    b.url = url;
    b.like = like;
    CGFloat r = 0;
    UIColor *ground = CLDSPGround(like, &r);
    b.layer.cornerRadius = ground && r > 0 ? MIN(r, tall / 2) : tall / 2;
    b.layer.cornerCurve = like.layer.cornerCurve;
    b.clipsToBounds = YES;
    [b setImage:CLDSPGlyph() forState:UIControlStateNormal];
    CLDSPDress(b);
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    b.adjustsImageWhenHighlighted = NO;   // no configuration here, so it still counts: the arrow is not dimmed under the finger
#pragma clang diagnostic pop
    b.imageView.contentMode = UIViewContentModeCenter;
    b.accessibilityLabel = CLDL(@"Скачать стикер");
    __weak CLDStickerDownloadButton *wb = b;
    void (^press)(BOOL) = ^(BOOL down) {
        [UIView animateWithDuration:down ? 0.18 : 0.45 delay:0 usingSpringWithDamping:down ? 1 : 0.5 initialSpringVelocity:0.5
                            options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
                         animations:^{ wb.transform = down ? CGAffineTransformMakeScale(0.88, 0.88) : CGAffineTransformIdentity; } completion:nil];
    };
    [b addAction:[UIAction actionWithHandler:^(__unused UIAction *a) { press(YES); }] forControlEvents:UIControlEventTouchDown | UIControlEventTouchDragEnter];
    [b addAction:[UIAction actionWithHandler:^(__unused UIAction *a) { press(NO); }]
          forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel | UIControlEventTouchDragExit];
    [b addAction:[UIAction actionWithHandler:^(__unused UIAction *a) { CLDSPSaveTapped(wb); }] forControlEvents:UIControlEventTouchUpInside];
    return b;
}
// puts it at the end of their row (or right of their lowest button when they are stacked)
static BOOL CLDSPPlace(UIStackView *row, CLDStickerDownloadButton *b) {
    NSMutableArray<UIView *> *theirs = [NSMutableArray array];
    for (UIView *a in row.arrangedSubviews)
        if (!a.hidden && [a isKindOfClass:UIButton.class] && ![a isKindOfClass:CLDStickerDownloadButton.class]) [theirs addObject:a];
    if (!theirs.count) return NO;
    UIView *like = theirs.firstObject;
    CGFloat tall = like.bounds.size.height > 20 ? like.bounds.size.height : 44;
    NSLayoutConstraint *w = [b.widthAnchor constraintEqualToConstant:tall], *h = [b.heightAnchor constraintEqualToConstant:tall];
    h.priority = UILayoutPriorityDefaultHigh;
    [NSLayoutConstraint activateConstraints:@[w, h]];
    // 22.12 (owner, Saved 335782: the reference's sheet — a circle as tall as «Поделиться» / «Сохранить», right of them)
    b.layer.cornerRadius = tall / 2;
    b.layer.cornerCurve = kCACornerCurveCircular;
    if (row.axis == UILayoutConstraintAxisHorizontal) {
        if (row.distribution != UIStackViewDistributionFill) row.distribution = UIStackViewDistributionFill;
        for (NSUInteger i = 1; i < theirs.count; i++) {
            NSLayoutConstraint *eq = [theirs[i].widthAnchor constraintEqualToAnchor:like.widthAnchor];
            eq.priority = UILayoutPriorityDefaultHigh;
            eq.active = YES;
        }
        if (row.spacing < 8) row.spacing = 8;
        [row addArrangedSubview:b];
        return YES;
    }
    UIView *last = theirs.lastObject;
    NSUInteger i = [row.arrangedSubviews indexOfObject:last];
    if (i == NSNotFound) return NO;
    UIStackView *pair = [UIStackView new];
    pair.axis = UILayoutConstraintAxisHorizontal;
    pair.alignment = UIStackViewAlignmentCenter;
    pair.spacing = MAX(row.spacing, 8);
    [row insertArrangedSubview:pair atIndex:i];
    [pair addArrangedSubview:last];
    [pair addArrangedSubview:b];
    return YES;
}

static void CLDSPAddToRow(UIView *panel, UIView *pictures, id owner, UIStackView *known);
static void CLDSPRefit(CLDStickerDownloadButton *b);
%group IMPanel
%hook AWEIMStickerPreviewPanelViewController
- (void)viewDidLayoutSubviews {
    %orig;
    @try {
        UIViewController *vc = (UIViewController *)self;
        if (![CLDSettings.shared boolForKey:@"feature.downloads"]) return;
        UIView *share = CLDSPGet(vc, @"shareBtn"), *fav = CLDSPGet(vc, @"favBtn");
        UIView *row = [share isKindOfClass:UIView.class] ? share.superview : nil;
        CLDStickerDownloadButton *b = objc_getAssociatedObject(vc, kDLKey);
        // 21.12 (the chat hang on stickers): once the button is in and TikTok's pill hidden, nothing is left to do here
        static const void *kDoneKey = &kDoneKey;
        if (b && b.superview && objc_getAssociatedObject(vc, kDoneKey)) { CLDSPDress(b); CLDSPRefit(b); return; }
        if (!b) {
            static int said;
            if (said++ < 3) CLDLog(@"sticker sheet: row %@, share %@, fav %@", row ? NSStringFromClass(row.class) : @"-",
                                   share ? NSStringFromClass(share.class) : @"-", fav ? NSStringFromClass(fav.class) : @"-");
            // 2.1.77: no stack around «Поделиться» — the way the Swift sheets are done; 22.12: the same way in both cases,
            // so the button comes with the sheet's first frames (the file is looked for on the tap)
            CLDSPAddToRow(vc.view, vc.view, vc, [row isKindOfClass:UIStackView.class] ? (UIStackView *)row : nil);
            b = objc_getAssociatedObject(vc.view, kDLKey);
            if (!b) return;
            objc_setAssociatedObject(vc, kDLKey, b, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        // TikTok's pill over the picture with the same word goes (its place is the row now)
        NSString *word = CLDL(@"Скачать");
        NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:vc.view];
        for (int n = 0; q.count && n < 400; n++) {
            UIView *v = q.firstObject; [q removeObjectAtIndex:0];
            if (v == row || v.hidden) continue;
            if ([v isKindOfClass:UILabel.class] && [((UILabel *)v).text isEqualToString:word]) {
                UIView *pill = v.superview;
                if (pill && pill != vc.view && pill.bounds.size.height < 60) pill.hidden = YES;
                continue;
            }
            [q addObjectsFromArray:v.subviews];
        }
        if (b.superview) objc_setAssociatedObject(vc, kDoneKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } @catch (__unused NSException *e) {}
}
%end
%end

// 2.1.69 (owner: «кнопку скачивания стикеров как системную, в ряду других кнопок» — still not there): the sheets the
// owner opens are TikTok's Swift ones — a sticker in the comments (CommentStickerPreviewPanelView: a stack of TUXButtons,
// «Поделиться» and «Сохранить»/«Использовать») and a sticker in a chat (IMStickerDetailPanelActionViewController). Their
// properties are Swift only, so the row is found in the view tree: the lowest horizontal stack with TikTok buttons in it.
// The sticker's file is the address of the biggest picture of the sheet.
static UIStackView *CLDSPButtonRow(UIView *root) {
    UIStackView *best = nil;
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:root];
    for (NSUInteger n = 0; n < q.count && n < 400; n++) {
        UIView *v = q[n];
        // 2.1.77 (owner again: «сделай кнопку скачать стикер в ряду других кнопок»): the buttons may be stacked one under
        // another as well (full-width «Поделиться» / «Сохранить»), so either way of stacking counts
        if ([v isKindOfClass:UIStackView.class] && !v.hidden) {
            NSUInteger buttons = 0;
            for (UIView *a in ((UIStackView *)v).arrangedSubviews) if ([a isKindOfClass:UIButton.class] && ![a isKindOfClass:CLDStickerDownloadButton.class]) buttons++;
            if (buttons >= 1 && v.bounds.size.width >= root.bounds.size.width * 0.5) {
                CGRect r = [v convertRect:v.bounds toView:root];
                if (!best || CGRectGetMaxY(r) > CGRectGetMaxY([best convertRect:best.bounds toView:root])) best = (UIStackView *)v;
            }
        }
        [q addObjectsFromArray:v.subviews];
    }
    return best;
}
// TikTok's quiet button (the grey «Поделиться», not the coloured «Сохранить»): the round one wears its colours
static UIButton *CLDSPQuiet(NSArray<UIView *> *row) {
    UIButton *best = nil;
    CGFloat least = 2;
    for (UIView *a in row) {
        if (a.hidden || ![a isKindOfClass:UIButton.class] || [a isKindOfClass:CLDStickerDownloadButton.class]) continue;
        CGFloat r = 0, h = 0, s = 0, v = 0, al = 0;
        UIColor *g = CLDSPGround(a, &r);
        if (!g || ![g getHue:&h saturation:&s brightness:&v alpha:&al]) s = 0;
        if (s < least) { least = s; best = (UIButton *)a; }
    }
    return best;
}
// 23.12 (support chat 3924: «кнопка сохранения стика сломана», «Скачать» lay over «Отменить сохранение»): the sheet of a sticker
// in a chat keeps its two buttons in a plain view, not in a stack. TikTok pins them with constraints: the first ends 5 pt before
// the view's middle, the second starts 5 pt after it and ends at the view's edge. No row was found here, and the word button cut
// the row by frames, which the next layout took back. The round button joins through the same constraints now: their constants
// move, nothing is laid out by hand. The two share the room by what their titles need, equally when both fit.
@interface CLDStickerPlainRow : NSObject
@property (nonatomic, weak) UIView *holder, *first, *last;
@property (nonatomic, strong) NSLayoutConstraint *end, *firstMid, *lastMid;
@property (nonatomic) CGFloat endWas, firstWas, lastWas, gap, tall;
@property (nonatomic, copy) NSString *seen;
@property (nonatomic) BOOL icons;   // round buttons without words at the ends, a wide one between them
@end
@implementation CLDStickerPlainRow
@end
static const void *kPlainKey = &kPlainKey;

// a constraint between an edge of the button and the view: what it adds to the view's side, whichever of the two comes first
static BOOL CLDSPTie(NSLayoutConstraint *c, UIView *button, UIView *holder, NSLayoutAttribute *edge, NSLayoutAttribute *side) {
    if (!c.active || c.relation != NSLayoutRelationEqual || fabs(c.multiplier - 1) > 0.001) return NO;
    if (c.firstItem == button && c.secondItem == holder) { *edge = c.firstAttribute; *side = c.secondAttribute; return YES; }
    if (c.secondItem == button && c.firstItem == holder) { *edge = c.secondAttribute; *side = c.firstAttribute; return YES; }
    return NO;
}
static CGFloat CLDSPValue(NSLayoutConstraint *c, UIView *button) { return c.firstItem == button ? c.constant : -c.constant; }
static void CLDSPSetValue(NSLayoutConstraint *c, UIView *button, CGFloat v) {
    CGFloat k = c.firstItem == button ? v : -v;
    if (fabs(c.constant - k) > 0.25) c.constant = k;
}
static CGFloat CLDSPNeeds(UIView *b) { return ceil(CLDSPLabelOf(b).intrinsicContentSize.width) + 28; }

static CLDStickerPlainRow *CLDSPFindPlain(UIView *root) {
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:root];
    for (NSUInteger n = 0; n < q.count && n < 400; n++) {
        UIView *v = q[n];
        if (v.hidden) continue;
        [q addObjectsFromArray:v.subviews];
        if ([v isKindOfClass:UIStackView.class] || v.bounds.size.width < MAX(200, root.bounds.size.width * 0.5)) continue;
        NSMutableArray<UIView *> *buttons = [NSMutableArray array];
        for (UIView *a in v.subviews)
            if ([a isKindOfClass:UIButton.class] && !a.hidden && !a.translatesAutoresizingMaskIntoConstraints && CLDSPTitle(a).length) [buttons addObject:a];
        if (buttons.count < 2) continue;
        if (buttons.lastObject.bounds.size.height < 20) [v layoutIfNeeded];   // the sheet's first pass: the view has its size, they do not yet
        for (UIView *last in buttons) {
            CLDStickerPlainRow *p = [CLDStickerPlainRow new];
            NSLayoutAttribute e = 0, s = 0;
            for (NSLayoutConstraint *c in v.constraints) {
                if (!CLDSPTie(c, last, v, &e, &s)) continue;
                BOOL ends = e == NSLayoutAttributeTrailing || e == NSLayoutAttributeRight, starts = e == NSLayoutAttributeLeading || e == NSLayoutAttributeLeft;
                if (ends && s == e) p.end = c;
                if (starts && s == NSLayoutAttributeCenterX) p.lastMid = c;
            }
            CGFloat tall = last.bounds.size.height;
            if (!p.end || !p.lastMid || tall < 34 || tall > 64) continue;
            for (UIView *first in buttons) {
                if (first == last || fabs(CGRectGetMidY(first.frame) - CGRectGetMidY(last.frame)) > 3) continue;
                for (NSLayoutConstraint *c in v.constraints)
                    if (CLDSPTie(c, first, v, &e, &s) && (e == NSLayoutAttributeTrailing || e == NSLayoutAttributeRight) && s == NSLayoutAttributeCenterX) { p.first = first; p.firstMid = c; }
            }
            if (!p.first) continue;
            p.holder = v; p.last = last; p.tall = tall;
            p.endWas = CLDSPValue(p.end, last); p.lastWas = CLDSPValue(p.lastMid, last); p.firstWas = CLDSPValue(p.firstMid, p.first);
            p.gap = MAX(8, MIN(16, p.lastWas - p.firstWas));
            return p;
        }
    }
    return nil;
}
// 24.12 (owner, Saved 337975: «в лс кнопка скачать старая»): the sheet of a sticker that can be remixed. A star, the wide «Ремикс»
// and an arrow lie in a plain view; the star and the arrow are circles without a word, so the search above passed them by and the
// old word button came over the sheet's top. TikTok ties the arrow to the view's edge and the wide one to the arrow, so moving
// the arrow's constraint makes room for a circle after it.
static CLDStickerPlainRow *CLDSPFindIcons(UIView *root) {
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:root];
    for (NSUInteger n = 0; n < q.count && n < 400; n++) {
        UIView *v = q[n];
        if (v.hidden) continue;
        [q addObjectsFromArray:v.subviews];
        if ([v isKindOfClass:UIStackView.class] || v.subviews.count < 2 || v.subviews.count > 8 || v.bounds.size.width < MAX(200, root.bounds.size.width * 0.5)) continue;
        for (UIView *last in v.subviews) {
            if (![last isKindOfClass:UIButton.class] || last.hidden || last.alpha < 0.05 || last.translatesAutoresizingMaskIntoConstraints || CLDSPTitle(last).length) continue;
            if (last.bounds.size.height < 20) [v layoutIfNeeded];
            CGSize s = last.bounds.size;
            if (s.height < 34 || s.height > 64 || fabs(s.width - s.height) > 6) continue;
            NSLayoutConstraint *end = nil;
            NSLayoutAttribute e = 0, side = 0;
            for (NSLayoutConstraint *c in v.constraints)
                if (CLDSPTie(c, last, v, &e, &side) && e == side && (e == NSLayoutAttributeTrailing || e == NSLayoutAttributeRight)) end = c;
            if (!end) continue;
            UIView *wide = nil;
            for (UIView *w in v.subviews)
                if (w != last && !w.hidden && w.alpha > 0.05 && w.bounds.size.width >= 120 && fabs(CGRectGetMidY(w.frame) - CGRectGetMidY(last.frame)) <= 3 &&
                    fabs(w.bounds.size.height - s.height) <= 12 && !CGRectIntersectsRect(w.frame, last.frame)) wide = w;
            if (!wide) continue;
            CLDStickerPlainRow *p = [CLDStickerPlainRow new];
            p.icons = YES;
            p.holder = v; p.first = wide; p.last = last; p.end = end; p.tall = s.height;
            p.endWas = CLDSPValue(end, last);
            CGFloat between = CGRectGetMinX(last.frame) > CGRectGetMinX(wide.frame) ? CGRectGetMinX(last.frame) - CGRectGetMaxX(wide.frame) : CGRectGetMinX(wide.frame) - CGRectGetMaxX(last.frame);
            p.gap = MAX(6, MIN(16, between));
            return p;
        }
    }
    return nil;
}
// the colour a button without a word draws its picture in
static UIColor *CLDSPIconInk(UIView *button) {
    UIImage *img = [button isKindOfClass:UIButton.class] ? ((UIButton *)button).currentImage : nil;
    if (!img) return nil;
    if (img.renderingMode == UIImageRenderingModeAlwaysTemplate) return button.tintColor;
    if (!img.CGImage) return nil;
    uint8_t px[16 * 16 * 4] = {0};
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef c = CGBitmapContextCreate(px, 16, 16, 8, 64, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(space);
    if (!c) return nil;
    CGContextDrawImage(c, CGRectMake(0, 0, 16, 16), img.CGImage);
    CGContextRelease(c);
    double r = 0, g = 0, b = 0, a = 0;
    for (int i = 0; i < 16 * 16; i++) { r += px[i * 4]; g += px[i * 4 + 1]; b += px[i * 4 + 2]; a += px[i * 4 + 3]; }
    if (a < 255 * 4) return nil;
    return [UIColor colorWithRed:MIN(1, r / a) green:MIN(1, g / a) blue:MIN(1, b / a) alpha:1];
}
// again when the view's width or a title has changed («Сохранить» turns into «Отменить сохранение»)
static void CLDSPFit(CLDStickerPlainRow *p) {
    UIView *v = p.holder, *a = p.first, *b = p.last;
    if (!v || !a || !b) return;
    if (p.icons) { CLDSPSetValue(p.end, b, p.endWas - p.tall - p.gap); return; }
    CGFloat W = v.bounds.size.width, room = W - p.tall - 2 * p.gap;
    NSString *now = [NSString stringWithFormat:@"%.1f|%@|%@", W, CLDSPTitle(a), CLDSPTitle(b)];
    if (room < 140 || [now isEqualToString:p.seen]) return;
    p.seen = now;
    CGFloat na = CLDSPNeeds(a), nb = CLDSPNeeds(b), w = floor(room / 2);
    if (nb > w && na < w) w = MAX(na, room - nb);
    else if (na > w && nb < w) w = MIN(na, room - nb);
    CLDSPSetValue(p.firstMid, a, w - W / 2);
    CLDSPSetValue(p.lastMid, b, w + p.gap - W / 2);
    CLDSPSetValue(p.end, b, p.endWas - p.tall - p.gap);
    for (UIView *x in @[a, b]) {
        UILabel *l = CLDSPLabelOf(x);
        if (!l.adjustsFontSizeToFitWidth) { l.adjustsFontSizeToFitWidth = YES; l.minimumScaleFactor = 0.7; }
    }
}
static BOOL CLDSPPlacePlain(CLDStickerPlainRow *p, CLDStickerDownloadButton *b) {
    UIView *v = p.holder;
    b.translatesAutoresizingMaskIntoConstraints = NO;
    b.layer.cornerRadius = p.tall / 2;
    b.layer.cornerCurve = kCACornerCurveCircular;
    [v addSubview:b];
    [NSLayoutConstraint activateConstraints:@[
        [b.trailingAnchor constraintEqualToAnchor:v.trailingAnchor constant:p.endWas], [b.centerYAnchor constraintEqualToAnchor:p.last.centerYAnchor],
        [b.widthAnchor constraintEqualToConstant:p.tall], [b.heightAnchor constraintEqualToConstant:p.tall]]];
    CLDSPFit(p);
    [v layoutIfNeeded];
    CGRect one = p.first.frame, two = p.last.frame, own = b.frame;
    CGFloat least = p.icons ? 34 : 60;
    if (one.size.width >= (p.icons ? 90 : 60) && two.size.width >= least && !CGRectIntersectsRect(one, two) && !CGRectIntersectsRect(two, own) && !CGRectIntersectsRect(one, own)) {
        objc_setAssociatedObject(b, kPlainKey, p, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CLDLog(@"sticker sheet: %@ in a plain row, %.0f + %.0f + %.0f of %.0f", p.icons ? @"one more circle" : @"three", one.size.width, two.size.width, own.size.width, v.bounds.size.width);
        return YES;
    }
    CLDLog(@"sticker sheet: a plain row did not take the button (%@ %@ %@)", NSStringFromCGRect(one), NSStringFromCGRect(two), NSStringFromCGRect(own));
    [b removeFromSuperview];
    if (p.firstMid) CLDSPSetValue(p.firstMid, p.first, p.firstWas);
    if (p.lastMid) CLDSPSetValue(p.lastMid, p.last, p.lastWas);
    CLDSPSetValue(p.end, p.last, p.endWas);
    [v layoutIfNeeded];
    return NO;
}
static void CLDSPRefit(CLDStickerDownloadButton *b) {
    CLDStickerPlainRow *p = b ? objc_getAssociatedObject(b, kPlainKey) : nil;
    if (p) CLDSPFit(p);
}
// the quiet one of the row it is in, as the row looks now
static UIView *CLDSPQuietNow(CLDStickerDownloadButton *b) {
    CLDStickerPlainRow *p = objc_getAssociatedObject(b, kPlainKey);
    if (p) return p.icons || !p.first || !p.last ? nil : CLDSPQuiet(@[p.first, p.last]);
    return [b.superview isKindOfClass:UIStackView.class] ? CLDSPQuiet(((UIStackView *)b.superview).arrangedSubviews) : nil;
}
static void CLDSPAddToRow(UIView *panel, UIView *pictures, id owner, UIStackView *known) {
    if (![CLDSettings.shared boolForKey:@"feature.downloads"] || !panel) return;
    CLDStickerDownloadButton *have = objc_getAssociatedObject(panel, kDLKey);
    if (have.superview) {
        UIView *quiet = CLDSPQuietNow(have);
        if (quiet && quiet != have.like) have.like = quiet;
        CLDSPDress(have);
        CLDSPRefit(have);
        return;
    }
    // 21.12 (owner: «при нажатии на стикеры мгновенно зависает»): every layout of a chat sheet (it lays out all the time
    // while its sticker moves) looked the sheet over and encoded the picture to a new PNG. 22.12 (owner, Saved 335782:
    // «должна быть вшита качественно … и не появляться там по времени, только после нажатия на стикер»): the tries were
    // 0.4 s apart and the first passes came before the row had a size, so the button waited for a later layout — the one a
    // tap on the sticker starts. Nothing at layout looks at the picture now (the file is found on the tap): the row is
    // looked for on each pass, and while it has no size yet once more on the next turn of the run loop, 12 times at most.
    static const void *kTriesKey = &kTriesKey, *kLaterKey = &kLaterKey;
    NSInteger n = [objc_getAssociatedObject(panel, kTriesKey) integerValue];
    if (n >= 12) return;
    objc_setAssociatedObject(panel, kTriesKey, @(n + 1), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    UIStackView *row = known ?: (panel.bounds.size.width > 0 ? CLDSPButtonRow(panel) : nil);
    CLDStickerPlainRow *flat = row || panel.bounds.size.width <= 0 ? nil : (CLDSPFindPlain(panel) ?: CLDSPFindIcons(panel));
    UIButton *like = row ? CLDSPQuiet(row.arrangedSubviews) : flat.icons ? (UIButton *)flat.last : flat ? CLDSPQuiet(@[flat.first, flat.last]) : nil;
    if (!like || like.bounds.size.height < 20) {
        if (n == 11) CLDLog(@"sticker sheet: no button row in %@", NSStringFromClass(panel.class));
        if (objc_getAssociatedObject(panel, kLaterKey)) return;
        objc_setAssociatedObject(panel, kLaterKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        __weak UIView *wp = panel, *wpic = pictures;
        __weak id wo = owner;
        __weak UIStackView *wk = known;
        dispatch_async(dispatch_get_main_queue(), ^{
            UIView *p = wp;
            if (!p) return;
            objc_setAssociatedObject(p, kLaterKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            @try { CLDSPAddToRow(p, wpic, wo, wk); } @catch (__unused NSException *e) {}
        });
        return;
    }
    // one button in a row, whichever of the sheet's views asked for it first
    for (UIView *s in (row ?: flat.holder).subviews)
        if ([s isKindOfClass:CLDStickerDownloadButton.class]) { objc_setAssociatedObject(panel, kDLKey, s, OBJC_ASSOCIATION_RETAIN_NONATOMIC); return; }
    CLDStickerDownloadButton *b = CLDSPRound(like, like.bounds.size.height, nil);
    b.source = pictures ?: panel;
    b.owner = owner;
    __block BOOL placed = NO;
    // in the sheet's own frames, not slid in by the presentation's animation
    [UIView performWithoutAnimation:^{
        placed = flat ? CLDSPPlacePlain(flat, b) : CLDSPPlace(row, b);
        if (placed && row) [(row.superview ?: row) layoutIfNeeded];
    }];
    if (!placed) { if (flat) objc_setAssociatedObject(panel, kTriesKey, @12, OBJC_ASSOCIATION_RETAIN_NONATOMIC); return; }
    objc_setAssociatedObject(panel, kTriesKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);   // a sheet that builds its buttons anew gets it again
    objc_setAssociatedObject(panel, kDLKey, b, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    for (UIView *v = panel; v; v = v.superview) CLDStickerWordButtonGone(v);
    CLDLog(@"sticker sheet: download button in %@ (pass %ld)", NSStringFromClass(panel.class), (long)n + 1);
}

// Whether the sheet has its round button by now (asked by CLDDownloadHook.x before it puts one of its own): one that is in
// already, anywhere in the sheet, or one that can join its row now.
BOOL CLDStickerRoundButton(UIView *panel) {
    for (int turn = 0; turn < 2; turn++) {
        NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:panel];
        for (NSUInteger n = 0; n < q.count && n < 500; n++) {
            if ([q[n] isKindOfClass:CLDStickerDownloadButton.class]) return YES;
            [q addObjectsFromArray:q[n].subviews];
        }
        if (turn == 0) @try { CLDSPAddToRow(panel, panel, nil, nil); } @catch (__unused NSException *e) {}
    }
    return NO;
}

%group CommentSheet
%hook _TtC17TikTokCommentImpl30CommentStickerPreviewPanelView
- (void)layoutSubviews {
    %orig;
    @try { CLDSPAddToRow((UIView *)self, (UIView *)self, nil, nil); } @catch (__unused NSException *e) {}
}
%end
%end

// 24.12 (Saved 338122: «это че такое», a hand's height of nothing under the buttons): TikTok makes this sheet 480 pt high instead
// of 380 for the stickers it means to show under the buttons (the sticker's set, the ones like it), and keeps that height
// when there are none. With nothing there the sheet is as high as TikTok's own plain one; when they come it grows again.
static BOOL CLDSPUnder(UIView *root, CGFloat y) {
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithArray:root.subviews];
    for (NSUInteger n = 0; n < q.count && n < 500; n++) {
        UIView *v = q[n];
        if (v.hidden || v.alpha < 0.05 || [v isKindOfClass:CLDStickerDownloadButton.class]) continue;
        CGRect r = [v convertRect:v.bounds toView:root];
        if (CGRectGetMaxY(r) <= y + 2) continue;
        [q addObjectsFromArray:v.subviews];
        if (CGRectGetMinY(r) < y - 2 || r.size.width < 4 || r.size.height < 4) continue;
        if ([v isKindOfClass:UILabel.class]) { if (((UILabel *)v).text.length) return YES; continue; }
        if ([v isKindOfClass:UIImageView.class]) { if (((UIImageView *)v).image) return YES; continue; }
        NSString *name = NSStringFromClass(v.class);
        if ([v isKindOfClass:UIActivityIndicatorView.class] || [name containsString:@"Hosting"] || [name containsString:@"Spinner"]
            || [name containsString:@"Skeleton"] || [name containsString:@"Shimmer"]) return YES;
        CGColorRef bg = v.layer.backgroundColor;
        if (!v.subviews.count && bg && CGColorGetAlpha(bg) > 0.02 && r.size.width < root.bounds.size.width - 8) return YES;
    }
    return NO;
}
static CGFloat CLDSPSheetHigh(UIViewController *vc, CGFloat theirs) {
    if (theirs < 381 || !vc.isViewLoaded) return theirs;
    UIView *root = vc.view;
    UIStackView *row = CLDSPButtonRow(root);
    if (row.bounds.size.height < 20) return theirs;   // not laid out yet
    CGFloat y = CGRectGetMaxY([row convertRect:row.bounds toView:root]);
    if (y < 120 || CLDSPUnder(root, y)) return theirs;
    return MIN(theirs, MAX(380, ceil(y + root.window.safeAreaInsets.bottom + 11)));   // 380: what TikTok gives a sheet without them
}
static const void *kSheetHighKey = &kSheetHighKey, *kSheetAsksKey = &kSheetAsksKey;
static void CLDSPSheetFit(UIViewController *vc) {
    NSNumber *was = objc_getAssociatedObject(vc, kSheetHighKey);
    if (!was) return;   // not on the screen yet: the presentation asks for the size itself
    CGSize s = vc.preferredContentSize;
    NSInteger asks = [objc_getAssociatedObject(vc, kSheetAsksKey) integerValue];
    if (s.height < 200 || fabs(s.height - was.doubleValue) < 2 || asks >= 8) return;
    objc_setAssociatedObject(vc, kSheetHighKey, @(s.height), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(vc, kSheetAsksKey, @(asks + 1), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CLDLog(@"sticker sheet: %.0f high (was %.0f)", s.height, was.doubleValue);
    __weak UIViewController *w = vc;
    dispatch_async(dispatch_get_main_queue(), ^{ UIViewController *x = w; x.preferredContentSize = x.preferredContentSize; });   // TikTok's own way
}
%group CommentSheetHeight
%hook TTKCommentStickerPreviewPanelController
- (CGSize)preferredContentSize {
    CGSize s = %orig;
    @try { s.height = CLDSPSheetHigh((UIViewController *)self, s.height); } @catch (__unused NSException *e) {}
    return s;
}
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    UIViewController *vc = (UIViewController *)self;
    if (!objc_getAssociatedObject(vc, kSheetHighKey)) objc_setAssociatedObject(vc, kSheetHighKey, @(vc.view.bounds.size.height), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CLDSPSheetFit(vc);
}
- (void)viewDidLayoutSubviews {
    %orig;
    CLDSPSheetFit((UIViewController *)self);
}
%end
%end

%group ChatSheet
%hook _TtC17TikTokIMImplSwift40IMStickerDetailPanelActionViewController
- (void)viewDidLayoutSubviews {
    %orig;
    @try {
        UIViewController *vc = (UIViewController *)self;
        UIViewController *top = vc.parentViewController ?: vc;
        CLDSPAddToRow(vc.view, top.view, vc, nil);
    } @catch (__unused NSException *e) {}
}
%end
%end

%ctor {
    if (CLDModDisabled()) return;
    if (objc_getClass("AWEIMStickerPreviewPanelViewController")) %init(IMPanel);
    if (objc_getClass("_TtC17TikTokCommentImpl30CommentStickerPreviewPanelView")) %init(CommentSheet);
    {
        Class c = objc_getClass("TTKCommentStickerPreviewPanelController");
        Method m = c ? class_getInstanceMethod(c, @selector(preferredContentSize)) : NULL;
        const char *t = m ? method_getTypeEncoding(m) : NULL;
        if (t && !strncmp(t, "{CGSize=dd}", 11)) %init(CommentSheetHeight);
    }
    if (objc_getClass("_TtC17TikTokIMImplSwift40IMStickerDetailPanelActionViewController")) %init(ChatSheet);
}
