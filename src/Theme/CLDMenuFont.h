// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// The face of the Material 3 settings: Rubik (SIL OFL 1.1), a variable font shipped as cld_rubik.ttf under the name
// SkyTokMenu, so it never meets a Rubik the user imported.
#import <UIKit/UIKit.h>

// `wght` is the font's own weight axis, 300…900. nil outside Material 3, when the user chose an app-wide font of their own,
// or when the file is not in the app: the caller then takes the theme's usual face.
UIFont *CLDMenuFont(CGFloat size, CGFloat wght);
CGFloat CLDMenuTextScale(void);        // the system's text size against its default, 0.85…1.6; 1 outside Material 3
