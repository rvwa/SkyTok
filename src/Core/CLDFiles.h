// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// Where SkyTok keeps its files (0.58, owner: «разложи всё в папке skytok красиво, ничего не
// ломая»). Everything lives under Documents/skytok (Files → On My iPhone → skytok → skytok):
//   fonts/   imported fonts + emoji fonts        konata/  your konata picture / sound
//   import/  files you drop in to import
// Names are lowercase on purpose: the iOS file system may ignore case, and the old folder was
// already «skytok». Old locations (Documents/CLDFonts, Documents/CLDKonata, loose files in
// skytok/) move here once, on first use; old report copies are removed.
#import <Foundation/Foundation.h>

// Documents/skytok/<sub> (created). nil / empty sub → Documents/skytok itself.
NSURL *CLDFilesDir(NSString *sub);
