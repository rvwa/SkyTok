// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// CLDFontHook — global-font control (scale + optional system-design restyle).
#import <UIKit/UIKit.h>

void CLDFontHookInit(void);     // call once at load, after defaults are registered
void CLDFontHookRefresh(void);  // re-read the settings cache
// The global font for the mod's own UI (chosen family + size), nil when the global
// font is off — callers fall back to their own font.
UIFont *CLDModFont(CGFloat size, UIFontWeight weight);
// The app-wide face and size for any font (what the hooks give it).
UIFont *CLDFontAdjusted(UIFont *f);
// The size TikTok asked for, before the app-wide scale (the same size when it was not scaled).
CGFloat CLDFontPlainSize(CGFloat size);
// A font made exactly as asked, past the app-wide face and its size.
UIFont *CLDFontAsIs(UIFont *(^make)(void));
