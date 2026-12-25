// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDNameTail.h"
#import "CLDBadgeView.h"
#import "CLDRegistry.h"
#import "CLDWhose.h"
#import "CLDLogger.h"
#import <objc/runtime.h>
#import <objc/message.h>
#include <stdatomic.h>

BOOL CLDNickFontIs(NSString *name);   // CLDNickFont.m

@interface CLDNameTail : NSObject {
@public
    NSArray<CLDBadgeDef *> *defs;
    NSString *name;
    CLDBadgeView *row;
    CGFloat size;        // the letters' size the badges were measured for
    CGFloat most;        // the cap (CGFLOAT_MAX: none)
    CGFloat outAt;       // stepped out at this width of the label (0: no)
    CGSize drawnFor;     // the room its text was last drawn in, and the scale UIKit gave it there
    CGFloat drawnAt;
    BOOL inside, less;
    __weak UIView *beside;
}
@property (atomic, copy) NSString *seen;     // read by whoever measures, any thread
@property (atomic) BOOL mine;                // that text is this name
@property (atomic) CGFloat asked, taken;
@end
@implementation CLDNameTail @end

static const void *kTailKey = &kTailKey;
static atomic_int gTails;                    // labels that ever carried badges: none, and the hooks cost nothing
static _Thread_local int gBare;              // the name is being measured or drawn without them

CGFloat CLDPx(CGFloat v) {
    static CGFloat k;
    if (k <= 0) k = UIScreen.mainScreen.scale ?: 3;
    return round(v * k) / k;
}
// After the name: a thin space and 3 pt (the reference), for the text's size.
CGFloat CLDBadgeLead(CGFloat h) { return CLDPx(3 + h * 0.18); }
// The top of a badge `h` tall on a line whose middle is midY: its foot stands on the foot of the line, as the reference sets
// it in the text (about a tenth of its height below the middle). A font with a very tall line does not pull it lower.
CGFloat CLDBadgeTop(UIView *label, CGFloat midY, CGFloat h) {
    UIFont *f = [label respondsToSelector:@selector(font)] ? [(id)label font] : nil;
    CGFloat low = [f isKindOfClass:UIFont.class] ? (f.lineHeight - h) / 2 : 0;
    return CLDPx(midY - h / 2 + MAX(0, MIN(h * 0.12, low)));
}
static CGFloat CLDTailHeight(CGFloat pointSize) { return CLDPx(MIN(40, MAX(10, pointSize))); }

static CLDNameTail *CLDTailOf(UILabel *l) {
    if (!l || atomic_load_explicit(&gTails, memory_order_relaxed) == 0) return nil;
    return objc_getAssociatedObject(l, kTailKey);
}
static NSString *CLDLabelText(UILabel *l) {
    id t = l.text;
    if ([t isKindOfClass:NSAttributedString.class]) t = [(NSAttributedString *)t string];
    return [t isKindOfClass:NSString.class] ? t : nil;
}
// Does the label show the name these badges belong to? A reused label shows somebody else until it is dressed again.
static BOOL CLDTailMine(UILabel *l, CLDNameTail *t) {
    NSString *now = CLDLabelText(l);
    if (!now.length) return NO;
    NSString *seen = t.seen;
    if (now == seen || (seen && [now isEqualToString:seen])) return t.mine;
    if (!NSThread.isMainThread) return NO;   // `name` is the main thread's
    t.mine = CLDNameIs(now, t->name);
    t.seen = now;
    return t.mine;
}

CGFloat CLDTailWidth(NSArray<CLDBadgeDef *> *defs, CGFloat pointSize) {
    if (!defs.count || pointSize <= 0) return 0;
    CGFloat h = CLDTailHeight(pointSize), w = CLDBadgeWidth(defs[0], h);
    if (defs.count == 2) w += 3 + CLDBadgeWidth(defs[1], h);
    else if (defs.count > 2) w += 3 + h;   // the first and the four dots
    return CLDBadgeLead(h) + w;
}
// The badges follow the size of the letters. Main thread only.
static void CLDTailMeasure(UILabel *l, CLDNameTail *t) {
    CGFloat size = CLDLettersSize(l.font) ?: 14;
    t->size = size;
    CGFloat h = CLDTailHeight(size), lead = CLDBadgeLead(h), w = CLDTailWidth(t->defs, size);
    if (w > t->most) {
        CGFloat part = [t->row widthForHeight:h maxWidth:t->most - lead];
        w = t->most >= lead + h && part > 0 ? lead + part : 0;
    }
    t.asked = w;
}

CGFloat CLDTailAsked(UILabel *l) {
    if (gBare) return 0;
    CLDNameTail *t = CLDTailOf(l);
    if (!t || !CLDTailMine(l, t)) return 0;
    if (NSThread.isMainThread && fabs(t->size - CLDLettersSize(l.font)) > 0.05) CLDTailMeasure(l, t);
    return t.asked;
}
CGFloat CLDTailTaken(UILabel *l) {
    if (gBare) return 0;
    CLDNameTail *t = CLDTailOf(l);
    return t && t->inside ? t.taken : 0;
}
CLDBadgeView *CLDTailRow(UILabel *l) {
    CLDNameTail *t = CLDTailOf(l);
    return t && t->inside && !t->row.hidden ? t->row : nil;
}
CGFloat CLDTailLeast(UILabel *l, CGFloat pointSize) {
    CLDNameTail *t = CLDTailOf(l);
    if (!t || CLDTailAsked(l) <= 0) return 0;
    CGFloat h = CLDTailHeight(pointSize);
    return MIN(CLDTailWidth(t->defs, pointSize), CLDBadgeLead(h) + h);
}
void CLDTailTouched(UILabel *l) {
    if (!CLDTailOf(l) || !NSThread.isMainThread) return;
    [l setNeedsLayout];
    [l setNeedsDisplay];
}
BOOL CLDTailShort(UILabel *l) { CLDNameTail *t = CLDTailOf(l); return t && t->inside && t->less; }

CGSize CLDNameSize(UIView *label, CGSize fit) {
    gBare++;
    CGSize s = [label sizeThatFits:fit];
    gBare--;
    return s;
}

static UIEdgeInsets CLDLabelPads(UIView *l) {
    static SEL pads;
    if (!pads) pads = NSSelectorFromString(@"paddings");
    if (![l respondsToSelector:pads]) return UIEdgeInsetsZero;
    return ((UIEdgeInsets (*)(id, SEL))objc_msgSend)(l, pads);
}
void CLDNameSpan(UIView *label, CGFloat *from, CGFloat *to) {
    CGRect b = label.bounds;
    BOOL plain = [label isKindOfClass:UILabel.class];
    UIEdgeInsets p = plain ? CLDLabelPads(label) : UIEdgeInsetsZero;
    CGFloat taken = plain ? CLDTailTaken((UILabel *)label) : 0;
    CGFloat room = MAX(0, b.size.width - p.left - p.right - taken);
    CGFloat w = MIN(room, CLDNameSize(label, CGSizeMake(CGFLOAT_MAX, b.size.height)).width - p.left - p.right);
    if (w <= 0) w = room;
    NSTextAlignment al = [label respondsToSelector:@selector(textAlignment)] ? [(id)label textAlignment] : NSTextAlignmentLeft;
    CGFloat x = al == NSTextAlignmentRight ? room - w : al == NSTextAlignmentCenter ? (room - w) / 2 : 0;
    if (from) *from = p.left + x;
    if (to) *to = p.left + x + w;
}

// The last line of a name that takes more than one, in the label's coords. NO when the name does not end on screen.
static BOOL CLDLastLine(UILabel *l, UIEdgeInsets p, CGRect *line) {
    NSAttributedString *at = l.attributedText;
    CGFloat W = l.bounds.size.width - p.left - p.right;
    if (!at.length || W < 8) return NO;
    NSMutableAttributedString *m = [at mutableCopy];
    [at enumerateAttribute:NSParagraphStyleAttributeName inRange:NSMakeRange(0, at.length) options:0 usingBlock:^(NSParagraphStyle *v, NSRange r, __unused BOOL *stop) {
        NSMutableParagraphStyle *ps = [v isKindOfClass:NSParagraphStyle.class] ? [v mutableCopy] : [NSMutableParagraphStyle new];
        ps.lineBreakMode = NSLineBreakByWordWrapping;   // «…» makes one line of the whole text here
        ps.alignment = NSTextAlignmentLeft;
        [m addAttribute:NSParagraphStyleAttributeName value:ps range:r];
    }];
    if (![at attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL] && l.font) [m addAttribute:NSFontAttributeName value:l.font range:NSMakeRange(0, m.length)];
    NSTextStorage *store = [[NSTextStorage alloc] initWithAttributedString:m];
    NSLayoutManager *lm = [NSLayoutManager new];
    NSTextContainer *box = [[NSTextContainer alloc] initWithSize:CGSizeMake(W, CGFLOAT_MAX)];
    box.lineFragmentPadding = 0;
    box.maximumNumberOfLines = (NSUInteger)MAX(0, l.numberOfLines);
    [lm addTextContainer:box];
    [store addLayoutManager:lm];
    NSRange shown = [lm glyphRangeForTextContainer:box];
    if (!shown.length || NSMaxRange(shown) < lm.numberOfGlyphs) return NO;
    CGRect all = [lm usedRectForTextContainer:box];
    CGRect last = [lm lineFragmentUsedRectForGlyphAtIndex:NSMaxRange(shown) - 1 effectiveRange:NULL];
    CGFloat spare = l.textAlignment == NSTextAlignmentCenter ? (W - last.size.width) / 2 : l.textAlignment == NSTextAlignmentRight ? W - last.size.width : 0;
    *line = CGRectMake(p.left + spare, (l.bounds.size.height - all.size.height) / 2 + last.origin.y, last.size.width, last.size.height);
    return YES;
}

static void CLDTailLeave(UILabel *l, CLDNameTail *t) {
    if (t.taken > 0) [l setNeedsDisplay];
    t->inside = NO; t->less = NO; t.taken = 0;
    if (!t->row.hidden) t->row.hidden = YES;
}
static CGFloat CLDTailStand(UILabel *l, CLDNameTail *t, CGRect f, CGFloat taken, BOOL less) {
    CLDBadgeView *row = t->row;
    BOOL fresh = row.superview != l || row.hidden || row.bounds.size.width < 1;
    void (^put)(void) = ^{
        if (row.superview != l) [l addSubview:row];
        if (!CGRectEqualToRect(row.frame, f)) row.frame = f;
        row.hidden = NO;
        [row layoutIfNeeded];
    };
    // a row that was not there stands in its place at once, whatever TikTok is animating round it
    if (fresh) [UIView performWithoutAnimation:put]; else put();
    if (fabs(t.taken - taken) > 0.1) [l setNeedsDisplay];   // the text is drawn in another width
    t->inside = YES; t->less = less; t.taken = taken;
    UIView *other = t->beside;
    if (other) { other.hidden = YES; t->beside = nil; }
    return CGRectGetMaxX(f);
}

CGFloat CLDTailSettle(UILabel *l) {
    CLDNameTail *t = CLDTailOf(l);
    if (!t) return 0;
    CGRect b = l.bounds;
    if (b.size.width < 2 || b.size.height < 2 || CLDTailAsked(l) <= 0) { CLDTailLeave(l, t); return 0; }
    if (t->outAt > 0 && fabs(t->outAt - b.size.width) > 0.5) t->outAt = 0;
    if (t->outAt > 0) { CLDTailLeave(l, t); return 0; }
    CGFloat was = t.asked;
    CLDTailMeasure(l, t);
    if (fabs(t.asked - was) > 0.3) CLDTailMoved(l);   // a badge's own picture came and is wider than its sign was
    UIEdgeInsets p = CLDLabelPads(l);
    CGFloat W = b.size.width - p.left - p.right;
    CGFloat bare = CLDNameSize(l, CGSizeMake(CGFLOAT_MAX, b.size.height)).width - p.left - p.right;
    CGFloat h = CLDTailHeight(t->size), lead = CLDBadgeLead(h), full = CLDTailWidth(t->defs, t->size);
    CLDBadgeView *row = t->row;

    if (l.numberOfLines != 1 && bare > W + 0.5) {   // the name takes several lines: after its last word, without moving it
        CGRect line = CGRectZero;
        if (!CLDLastLine(l, p, &line)) { CLDTailLeave(l, t); return 0; }
        CGFloat w = [row widthForHeight:h maxWidth:MIN(p.left + W - CGRectGetMaxX(line), t->most) - lead];
        if (w <= 0) { CLDTailLeave(l, t); return 0; }
        return CLDTailStand(l, t, CGRectMake(CLDPx(CGRectGetMaxX(line) + lead), CLDBadgeTop(l, CGRectGetMidY(line), h), w, h), 0, lead + w < full - 0.5);
    }

    // As many as fit after the whole name. A label that may draw its text smaller (TikTok's or the mod's own rule for it) does
    // so rather than lose a badge, but a little at most; the last badge may take all the rule gives.
    CGFloat least = l.adjustsFontSizeToFitWidth && l.numberOfLines == 1 && l.minimumScaleFactor > 0 ? MAX(0.6, l.minimumScaleFactor) : 1;
    CGFloat k = 1, w = [row widthForHeight:h maxWidth:MIN(W - bare, t->most) - lead];
    if (least < 1 && lead + w < MIN(full, t->most) - 0.5) {
        // 25.12 (Saved 338629: the profile's name with four dots and no badge): the large name of a page has size to give, a name
        // in a list does not
        CGFloat want[2] = { MIN(full, t->most), lead + h }, bound[2] = { t->size >= 22 ? least : MAX(least, 0.9), least };
        for (int i = 0; i < (w > 0 ? 1 : 2); i++) {
            CGFloat fit = W / (bare + want[i]);
            if (fit < bound[i] || fit >= 1) continue;
            CGFloat hh = CLDPx(h * fit), ll = CLDBadgeLead(hh), ww = [row widthForHeight:hh maxWidth:want[i] * fit - ll + 0.7];
            if (ww <= 0) continue;
            k = fit; h = hh; lead = ll; w = ww;
            break;
        }
    }
    // The name itself is already cut: one mark after its «…», where the label is long enough for both.
    if (w <= 0 && bare > W + 0.5 && W >= 120 && t->most > lead + h) w = [row widthForHeight:h maxWidth:h];
    if (w <= 0) { CLDTailLeave(l, t); return 0; }
    CGFloat taken = lead + w, text = MIN(bare * k, W - taken);
    // UIKit may have drawn the letters smaller than their room asks: the badges stand after what is on screen
    if (t->drawnAt > 0 && fabs(t->drawnFor.width - (W - taken)) < 0.5 && fabs(t->drawnFor.height - bare) < 0.5) text = MIN(text, bare * t->drawnAt);
    CGFloat x = l.textAlignment == NSTextAlignmentCenter ? (W - taken - text) / 2 : l.textAlignment == NSTextAlignmentRight ? W - taken - text : 0;
    return CLDTailStand(l, t, CGRectMake(CLDPx(p.left + x + text + lead), CLDBadgeTop(l, CGRectGetMidY(b), h), w, h), taken, taken < full * k - 1);
}

// The rect a one-line name in a nick font is drawn in: a face taller than TikTok's was made smaller to fit the label's height, too.
// Its letters are lower than its line, so nothing is cut by giving the line its height round the same middle.
CGRect CLDTailTallRect(UILabel *l, CGRect r) {
    if (l.numberOfLines != 1 || !l.adjustsFontSizeToFitWidth) return r;
    UIFont *f = l.font;
    CGFloat line = CLDNickFontIs(f.fontName) ? ceil(f.lineHeight) : 0;
    return line > r.size.height && r.size.height > 4 ? CGRectInset(r, 0, (r.size.height - line) / 2) : r;
}
// The text has just been drawn: at which scale, and do its badges stand where it ends?
void CLDTailDrawn(UILabel *l) {
    CLDNameTail *t = CLDTailOf(l);
    if (!t || !t->inside || l.numberOfLines != 1 || !NSThread.isMainThread) return;
    static SEL scale;
    static BOOL can;
    if (!scale) { scale = NSSelectorFromString(@"_actualScaleFactor"); can = [UILabel instancesRespondToSelector:scale]; }
    if (!can) return;
    CGFloat s = l.adjustsFontSizeToFitWidth ? ((CGFloat (*)(id, SEL))objc_msgSend)(l, scale) : 1;
    if (!(s > 0.3 && s <= 1)) return;
    UIEdgeInsets p = CLDLabelPads(l);
    CGFloat W = l.bounds.size.width - p.left - p.right;
    CGFloat bare = CLDNameSize(l, CGSizeMake(CGFLOAT_MAX, l.bounds.size.height)).width - p.left - p.right;
    CGSize room = CGSizeMake(W - t.taken, bare);
    if (fabs(t->drawnAt - s) < 0.004 && fabs(t->drawnFor.width - room.width) < 0.5 && fabs(t->drawnFor.height - bare) < 0.5) return;
    BOOL off = bare * s < MIN(bare, room.width) - 1.5;
    t->drawnAt = s; t->drawnFor = room;
    if (!off) return;
    static int told;
    if (told++ < 6) CLDLog(@"name badges: %.0f pt of text drawn at %.0f%% in %.0f, the badges follow it", bare, s * 100, room.width);
    __weak UILabel *wl = l;
    dispatch_async(dispatch_get_main_queue(), ^{ [wl setNeedsLayout]; });
}

void CLDTailStepOut(UILabel *l) {
    CLDNameTail *t = CLDTailOf(l);
    if (!t) return;
    t->outAt = l.bounds.size.width;
    CLDTailLeave(l, t);
}

void CLDTailInstead(UILabel *l, UIView *row) {
    CLDNameTail *t = CLDTailOf(l);
    if (t && !t->inside) t->beside = row;
}

BOOL CLDTailWear(UILabel *l, NSArray<CLDBadgeDef *> *defs, NSString *uid, NSString *name) {
    if (![l isKindOfClass:UILabel.class] || !NSThread.isMainThread) return NO;
    CLDNameTail *t = CLDTailOf(l);
    if (!defs.count || !name.length) {
        if (!t) return NO;
        CGFloat was = CLDTailAsked(l);
        CLDTailLeave(l, t);
        [t->row removeFromSuperview];
        objc_setAssociatedObject(l, kTailKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return was > 0;
    }
    BOOL fresh = !t;
    CGFloat was = fresh ? 0 : CLDTailAsked(l);
    if (fresh) {
        t = [CLDNameTail new];
        t->most = CGFLOAT_MAX;
        t->row = [[CLDBadgeView alloc] initWithFrame:CGRectZero];
        t->row.hidden = YES;
        objc_setAssociatedObject(l, kTailKey, t, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        atomic_fetch_add(&gTails, 1);
    }
    if (![t->row.ownerUID ?: @"" isEqualToString:uid ?: @""]) { t->most = CGFLOAT_MAX; t->outAt = 0; }
    if (![t->name isEqualToString:name]) { t->name = [name copy]; t.seen = nil; t.mine = NO; }
    BOOL hidden = t->row.hidden;
    [t->row applyBadges:defs];
    t->row.hidden = hidden;      // -applyBadges: shows it; the place decides that here
    t->row.ownerUID = uid;
    t->defs = [defs copy];
    CLDTailMeasure(l, t);        // a picture that has come since may have changed the width, too
    return fabs(CLDTailAsked(l) - was) > 0.3;
}

BOOL CLDTailCap(UILabel *l, CGFloat most) {
    CLDNameTail *t = CLDTailOf(l);
    if (!t || fabs(t->most - most) < 0.3) return NO;
    CGFloat was = CLDTailAsked(l);
    t->most = most;
    CLDTailMeasure(l, t);
    return fabs(CLDTailAsked(l) - was) > 0.3;
}

void CLDTailMoved(UILabel *l) {
    [l invalidateIntrinsicContentSize];
    [l setNeedsLayout];
    [l setNeedsDisplay];
    static Class holder, button;
    if (!holder) holder = NSClassFromString(@"AWEUserNameLabel");
    if (!button) button = NSClassFromString(@"AWEPlayInteractionAuthorUserNameButton");
    UIView *v = l.superview;
    for (int up = 0; v && up < 4; up++, v = v.superview) {
        if (holder && [v isKindOfClass:holder]) {
            // TikTok's own view for a name keeps the name's width in a constraint and writes it anew only with a new name
            static SEL frames, renew;
            if (!renew) { frames = NSSelectorFromString(@"useFrameLayout"); renew = NSSelectorFromString(@"updateLabelConstraints"); }
            if ([v respondsToSelector:frames] && [v respondsToSelector:renew] && !((BOOL (*)(id, SEL))objc_msgSend)(v, frames))
                ((void (*)(id, SEL))objc_msgSend)(v, renew);
            [v invalidateIntrinsicContentSize];
        } else if (button && [v isKindOfClass:button]) [v invalidateIntrinsicContentSize];
        [v setNeedsLayout];
        if ([v isKindOfClass:UICollectionViewCell.class] || [v isKindOfClass:UITableViewCell.class] || [v isKindOfClass:UIScrollView.class]) break;
    }
}

#pragma mark - The label

// Called by the UILabel hooks (CLDBadgeHook.x).
// 25.12 (owner, photos 338313-338315: an empty place after the name, the badges far from it or not there): the badges were
// added inside -textRectForBounds:, and UIKit keeps the size it worked out from that. The name «without them» then came back
// with them, they were added a second time, and there was no room left to stand in. UIKit only ever sees the bare name now;
// the badges are added once, to the answer it gives.
CGSize CLDTailSize(UILabel *l, CGSize s, CGFloat most, CGFloat add) {
    if (s.width <= 0 || (l.numberOfLines != 1 && s.height > l.font.lineHeight * 1.6)) return s;   // several lines: see CLDTailSettle
    CGFloat w = s.width + add;
    if (most > 0 && w > most) w = MAX(s.width, most);
    s.width = w;
    return s;
}
CGRect CLDTailDrawRect(UILabel *l, CGRect rect) {
    CGFloat taken = CLDTailTaken(l);
    if (taken > 0 && rect.size.width > taken + 1) rect.size.width -= taken;
    return rect;
}
void CLDTailBare(BOOL on) { gBare += on ? 1 : -1; }
