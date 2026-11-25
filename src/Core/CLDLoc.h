// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// CLDLoc — the mod's interface language (app.language: "en" default, "ru", "uk", "be";
// owner 0.42). Every user-facing string in the sources stays Russian and goes through CLDL():
// the table (CLDLocTable.h, generated from Core/loc.tsv) gives the English / Ukrainian /
// Belarusian text; a string missing there shows in Russian (never empty).
#import <Foundation/Foundation.h>

NSString *CLDL(NSString *ru);
NSString *CLDLang(void);   // "en" / "ru" / "uk" / "be"
