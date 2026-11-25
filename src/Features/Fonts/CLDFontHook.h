// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// CLDFontHook — global-font control (scale + optional system-design restyle).
#import <UIKit/UIKit.h>

void CLDFontHookInit(void);     // call once at load, after defaults are registered
void CLDFontHookRefresh(void);  // re-read the settings cache
// The global font for the mod's own UI (chosen family + size), nil when the global
// font is off — callers fall back to their own font.
UIFont *CLDModFont(CGFloat size, UIFontWeight weight);
