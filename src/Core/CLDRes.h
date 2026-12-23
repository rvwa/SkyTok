// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// Where the mod's own files are (fonts, frames, icons, the build signature). In an IPA they lie in the app itself. Installed
// from the .deb on a jailbreak the app is the stock TikTok and nothing in it may be touched: the files lie in
// …/Library/Application Support/SkyTok.bundle beside the tweak, with the signature in that bundle's Info.plist.
#import <UIKit/UIKit.h>

BOOL CLDResInApp(void);              // the mod is part of the app (IPA); NO = installed as a tweak
NSBundle *CLDResBundle(void);        // the bundle with the mod's files
UIImage *CLDResImage(NSString *name);
BOOL CLDResSpareCopy(void);          // a tweak loaded into an app that already has the mod inside: this copy stays out
