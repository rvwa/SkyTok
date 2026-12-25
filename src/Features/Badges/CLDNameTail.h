// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// The badges that stand IN a name, right after its last letter.
//
// The reference writes them into the name's text (name, thin space, one mark per badge), so whoever measures the name measures
// them too: the tick, «· Автор», the date and the other name of a reply simply come after them, and they move, fade and leave
// with the name. A label of TikTok's cannot carry marks in its text (its setters rebuild it, and the text is compared with the
// nickname in many places), so the label itself answers for them: it says it is wider by the badges (-textRectForBounds:,
// -sizeThatFits:), draws its text in what is left, and holds the row as its own subview.
#pragma once
#import <UIKit/UIKit.h>
@class CLDBadgeDef, CLDBadgeView;

// `l` carries these badges whenever it shows `name` (none: they go). YES: its width changed and its parents must measure again.
FOUNDATION_EXPORT BOOL CLDTailWear(UILabel *l, NSArray<CLDBadgeDef *> *defs, NSString *uid, NSString *name);
// The most the badges may add to the name (a reply gives way to the other person's name). YES: the width changed.
FOUNDATION_EXPORT BOOL CLDTailCap(UILabel *l, CGFloat most);
// Tell everybody round the label that its width changed.
FOUNDATION_EXPORT void CLDTailMoved(UILabel *l);
// Its text or font has just been set: the row is placed again in the layout pass that shows it.
FOUNDATION_EXPORT void CLDTailTouched(UILabel *l);

// Stand the row in its place for the label's present size. Where it ends (label coords), 0 when it does not stand inside.
FOUNDATION_EXPORT CGFloat CLDTailSettle(UILabel *l);
// Inside, but with fewer badges than there are (the label is short of room).
FOUNDATION_EXPORT BOOL CLDTailShort(UILabel *l);
// The label's size leaves less room than its line has: the row stands beside the label until that size changes.
FOUNDATION_EXPORT void CLDTailStepOut(UILabel *l);
// `row` shows the same badges beside the label for now; it goes the moment they stand inside.
FOUNDATION_EXPORT void CLDTailInstead(UILabel *l, UIView *row);

FOUNDATION_EXPORT CGFloat CLDTailAsked(UILabel *l);   // points the name's width grows by (0: no badges, or another name)
FOUNDATION_EXPORT CGFloat CLDTailTaken(UILabel *l);   // points the text gives up in the label's present size
FOUNDATION_EXPORT CGFloat CLDTailWidth(NSArray<CLDBadgeDef *> *defs, CGFloat pointSize);   // the same for a text not yet in a label
FOUNDATION_EXPORT CGFloat CLDTailLeast(UILabel *l, CGFloat pointSize);   // room for one mark after a name of that size (0: it has none)
FOUNDATION_EXPORT CLDBadgeView *CLDTailRow(UILabel *l);   // the row when it stands inside, else nil

// The name alone, without its badges: its size, and from where to where it runs in the label.
FOUNDATION_EXPORT CGSize CLDNameSize(UIView *label, CGSize fit);
FOUNDATION_EXPORT void CLDNameSpan(UIView *label, CGFloat *from, CGFloat *to);

FOUNDATION_EXPORT CGFloat CLDLettersSize(UIFont *f);    // a font's size without the nick font's own scale (CLDNickFont.m)
FOUNDATION_EXPORT CGFloat CLDPx(CGFloat v);            // to a whole pixel
FOUNDATION_EXPORT CGFloat CLDBadgeLead(CGFloat h);      // the gap after the name
FOUNDATION_EXPORT CGFloat CLDBadgeTop(UIView *label, CGFloat midY, CGFloat h);   // the top of a badge on a line
