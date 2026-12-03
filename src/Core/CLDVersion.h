// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// skytok version shown in the menu and the log. Keep CLD_VERSION equal to `Version:` in
// src/control (the release tag comes from there); CLD_BUILD counts published releases.
#define CLD_VERSION @"2.1.50"
#define CLD_BUILD 159

// Update display name (shown in the patcher and the mod's menu footer), owner @nebeesny.
#define CLD_UPDATE_NAME @"Glow Up Update"
// Base TikTok version this build is adapted to.
#define CLD_TIKTOK_VERSION @"47.9.0"   // 48.0.0: hooks checked 03.12 (none gone); switch once TikTok-48.0.0.ipa is on the server
#define CLD_OWNER @"@nebeesny"

// 2.1.1 (owner: «в новой версии патчера я сам перед выпуском в релиз выбираю версию и название»): the version and the
// update's name the owner gives a release on promote are written by Sky Patcher into the app's Info.plist
// (SkyTokDisplayVersion / SkyTokUpdateName) when it builds the IPA. They win over the compiled ones wherever the
// mod shows or compares its version (menu, update check, version gate). Info.plist is outside the signed __TEXT,
// so the integrity signature is unaffected.
#import <Foundation/Foundation.h>
static inline NSString *CLDVersionString(void) {
    id v = [NSBundle.mainBundle objectForInfoDictionaryKey:@"SkyTokDisplayVersion"];
    return [v isKindOfClass:NSString.class] && [(NSString *)v length] && [(NSString *)v length] < 24 ? v : CLD_VERSION;
}
static inline NSString *CLDUpdateName(void) {
    id v = [NSBundle.mainBundle objectForInfoDictionaryKey:@"SkyTokUpdateName"];
    return [v isKindOfClass:NSString.class] && [(NSString *)v length] && [(NSString *)v length] < 60 ? v : CLD_UPDATE_NAME;
}
