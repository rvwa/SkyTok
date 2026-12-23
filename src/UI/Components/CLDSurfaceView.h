// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// CLDSurfaceView — the menu's surface: an opaque tonal fill (Material), soft shadow when elevated.
// Add children to `contentView`. Call applyTheme after a mode/accent change.
#import <UIKit/UIKit.h>

@interface CLDSurfaceView : UIView
@property (nonatomic, strong, readonly) UIView *contentView;
@property (nonatomic, assign) CGFloat radius;
@property (nonatomic, assign) BOOL elevated;     // soft drop shadow (Material)
@property (nonatomic, assign) BOOL light;
@property (nonatomic, assign) BOOL bare;         // 2.1.24: no fill and no shadow (a Material 3 list: its rows are the tiles)        // 2.1.9: a card in a long list — Liquid Glass drawn without a backdrop
@property (nonatomic, assign) BOOL grouped;      // 23.12: Liquid Glass — an opaque SwiftUI-like list card, no glass in it
- (instancetype)initWithRadius:(CGFloat)radius;
- (void)applyTheme;
@end

// 2.1.119 (owner 09.12: «все окна мода тоже стеклянные»): with Liquid Glass a mod window's card (a panel, a dialog, the colour
// picker) gets the glass under it — the menu's live material with its rim — and its own fill is dropped. NO (nothing done)
// with the other designs.
BOOL CLDGlassUnder(UIView *card, CGFloat radius);
