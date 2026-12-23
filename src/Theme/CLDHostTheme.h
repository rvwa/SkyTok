// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// The theme TikTok shows now, and word of its change. Used by the Material 3 design only.
#import <UIKit/UIKit.h>

BOOL CLDHostThemeLight(void);          // unknown counts as light
void CLDHostThemeWatch(void);          // starts watching; called when a screen or a panel of the mod opens
FOUNDATION_EXPORT NSString * const CLDHostThemeDidChangeNotification;   // main thread, only in Material 3

// Repaints a tree made in the other theme: every colour that equals a Material 3 role of `wasLight` becomes the same role of
// now (its alpha kept). For panels that cannot be built again without losing what was typed.
void CLDRepaintRoles(UIView *root, BOOL wasLight);

// A panel or a page outside the settings list: repainted by itself at every change while it lives (held weakly).
void CLDHostThemeKeep(UIView *root);

// A view keeps to its roles by itself: its ground and its ink (a label's or a field's words, a button's title, a picture's
// tint); −1 leaves that part alone. Painted now and at every repaint, also where two roles share a colour in one of the themes.
void CLDWear(UIView *v, NSInteger ground, NSInteger ink);

@protocol CLDRethemed <NSObject>
- (void)cldRetheme;                    // a view that draws its colours itself paints them again
@end
