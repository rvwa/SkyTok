// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// skytok version shown in the menu and the log. Keep CLD_VERSION equal to `Version:` in
// src/control (the release tag comes from there); CLD_BUILD counts published releases.
#define CLD_VERSION @"2.1.205"
#define CLD_BUILD 310

// Update display name (shown in the patcher and the mod's menu footer), owner @nebeesny.
#define CLD_UPDATE_NAME @"Glow Up Update"
// Base TikTok version this build is adapted to.
#define CLD_TIKTOK_VERSION @"48.2.0"
#define CLD_OWNER @"@nebeesny"

// 2.1.1 (owner: «в новой версии патчера я сам перед выпуском в релиз выбираю версию и название»): the version and the
// update's name the owner gives a release on promote are written by SkyStore into the app's Info.plist
// (SkyTokDisplayVersion / SkyTokUpdateName) when it builds the IPA. They win over the compiled ones wherever the
// mod shows or compares its version (menu, update check, version gate). Info.plist is outside the signed __TEXT,
// so the integrity signature is unaffected.
#import <Foundation/Foundation.h>
// 23.12 (owner: «везде где указана версия скайтока, в релизе там должна быть указанная при выставке в релиз версия»): a
// phone that got this very build as a beta, before the owner released it, has nothing in its Info.plist. The public feed
// says under which version the build went out (CLDUpdate.m keeps it, matched by mod_build). nil = not a release.
static inline NSString *CLDReleaseVersion(void) {
    id v = [NSBundle.mainBundle objectForInfoDictionaryKey:@"SkyTokDisplayVersion"];
    if ([v isKindOfClass:NSString.class] && [(NSString *)v length] && [(NSString *)v length] < 24) return v;
    id f = [NSUserDefaults.standardUserDefaults objectForKey:@"skytok.feedVersion"];
    id b = [NSUserDefaults.standardUserDefaults objectForKey:@"skytok.feedVersionBuild"];
    if ([f isKindOfClass:NSString.class] && [(NSString *)f length] && [(NSString *)f length] < 24 && [b respondsToSelector:@selector(integerValue)] && [b integerValue] == CLD_BUILD) return f;
    return nil;
}
static inline NSString *CLDVersionString(void) { return CLDReleaseVersion() ?: CLD_VERSION; }
// 18.12 (owner, Saved 329877: «название обновления во всём интерфейсе должно быть таким, какое я выставляю в патчере»):
// Info.plist first; else the name the public feed gives this very build (CLDUpdate.m keeps it, matched by mod_build);
// else none — a beta has no name yet, and the compiled one went stale. CLDUpdateLabel() is the version with it.
static inline NSString *CLDUpdateName(void) {
    id v = [NSBundle.mainBundle objectForInfoDictionaryKey:@"SkyTokUpdateName"];
    if ([v isKindOfClass:NSString.class] && [(NSString *)v length] && [(NSString *)v length] < 60) return v;
    id f = [NSUserDefaults.standardUserDefaults objectForKey:@"skytok.feedUpdateName"];
    id b = [NSUserDefaults.standardUserDefaults objectForKey:@"skytok.feedUpdateBuild"];
    if ([f isKindOfClass:NSString.class] && [(NSString *)f length] && [(NSString *)f length] < 60 && [b respondsToSelector:@selector(integerValue)] && [b integerValue] == CLD_BUILD) return f;
    return nil;
}
static inline NSString *CLDUpdateLabel(void) {
    NSString *n = CLDUpdateName();
    return n.length ? [NSString stringWithFormat:@"%@ · %@", CLDVersionString(), n] : CLDVersionString();
}
