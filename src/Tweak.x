// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// skytok entry point.
#import "CLDFiles.h"
#import "CLDRes.h"
#include <sys/sysctl.h>
#include <sys/time.h>
#include <unistd.h>
// 15.12 (owner, Saved 324996: «сделай более быстрый запуск»): how long after the process began the mod is set up and TikTok
// is on screen, in the log of every run — the first measure before anything is cut.
static double CLDProcessAge(void) {
    struct kinfo_proc kp; size_t len = sizeof kp; int mib[4] = { CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid() };
    if (sysctl(mib, 4, &kp, &len, NULL, 0) != 0) return -1;
    struct timeval now; gettimeofday(&now, NULL);
    return (now.tv_sec - kp.kp_proc.p_starttime.tv_sec) + (now.tv_usec - kp.kp_proc.p_starttime.tv_usec) / 1e6;
}
#import "CLDVersion.h"
#import "CLDSettings.h"
#import "CLDLogger.h"
#import "CLDBurnInGuard.h"
#import "CLDFontHook.h"
#import "CLDAvatarHook.h"
#import "CLDRegionHook.h"
#import "CLDAuthFix.h"
#import "CLDStreak.h"
#import "CLDUpdate.h"
#import "CLDKonata.h"

void CLDKeychainFixInit(void);
void CLDBundleIdentityInit(void);
BOOL CLDModDisabled(void);
BOOL CLDSafeOnly(void);

%ctor {
    double modStart = CLDProcessAge();
    @autoreleasepool {
        if (CLDResSpareCopy()) return;   // a .deb over an IPA with the mod: the copy inside the app works
        CLDBundleIdentityInit();
        // 2.1.1 version gate: a revoked version keeps only what TikTok itself needs on a re-signed install
        // (keychain / app-group fallbacks) and installs no feature at all; CLDVersionGate shows the card.
        if (CLDModDisabled()) {
            CLDLog(@"skytok %@: %@, TikTok runs plain", CLDVersionString(), CLDSafeOnly() ? @"two starts in a row ended in a crash, the mod is off for this run" : @"version revoked on the server, mod off");
            CLDAuthFixInit();
            CLDKeychainFixInit();
            return;
        }
        // Feature defaults (on before the user ever opens settings).
        [CLDSettings.shared registerDefaults:@{
            @"feature.downloads"  : @YES,
            @"update.notify"      : @YES,
            @"feature.hideAds"    : @YES,
            @"feature.hideLive"   : @NO,
            @"feature.hideAI"     : @NO,
            @"feature.ghost"      : @NO,
            @"fun.zeroG"          : @NO,
            @"video.ambient"       : @YES,   // 2.1.5: Ambient on by default (as in YouTube)
            @"feature.keepDeleted" : @YES,   // 2.1.1 (owner): unsent messages stay in the chat by default
            @"music.soundPage"    : @YES,   // 2.1.133: the player on TikTok's sound page
            @"typing.style"       : @1,
            @"typing.speed"       : @1.0,
            @"typing.caret"       : @YES,   // 2.1.9 (owner, video 3): the thick caret
            @"topTabs.new"        : @YES,   // 2.1.9: the feed's top tabs on the capsule (a switch again)
            @"nick.shimmer"       : @YES,   // 2.1.10: a slow sheen over gradient nicknames
            @"nick.particles"     : @YES,   // 2.1.10: badge glyphs float up from the badge row
            @"tabbar.musicSecond" : @YES,   // 2.1.78 (owner): music for the second tab; 24.12: a switch, asked for in the chat
            // 19.12 (owner, kit №01 «на этом фото аватар именно СЛЕВА, исправь возврат на правую сторону»): left by default; an
            // explicit «Справа» stays (2.1.95 had right as the default)
            @"profile.avatarSide" : @1,     // 0 as in TikTok, 1 left, 2 right
            @"typing.delete"      : @1,     // 2.1.9: deleted text turns to dust
            @"feature.profileBanner" : @YES,
            // 24.12 (Saved 338133 after 337170: «видосы обрезаются… через оригинальный ТТ текст был виден полностью»): a tall
            // video is shown whole, as TikTok shows it; filling the screen is a choice
            @"feature.fillVideo"  : @NO,
            @"feature.loader"     : @YES,
            @"feature.accentTint" : @YES,
            // feature.seekWave: no default here, it follows the design (CLDSettings storedBoolForKey:, 24.12)
            @"design.style"       : @0,   // 0.85: 0 Material 3, 1 Liquid Glass, 2 Nothing UI
            @"feature.mood"       : @NO,
            @"feature.adaptiveUI" : @NO,
            @"mood.vibe"          : @0,
            @"fun.proMotion"      : @NO,
            @"fun.motionCues"     : @NO,
            @"feature.autoScroll" : @NO,
            @"autoScroll.mode"    : @0,
            @"autoScroll.seconds" : @15,
            @"autoScroll.photos"  : @YES,
            @"autoScroll.photoSeconds" : @3,
            @"like.anim"          : @0,
            @"feature.chatFolders" : @NO,
            @"feature.undoSend"   : @NO,
            @"accent.saturation"  : @1.0,
            @"feature.accentSurfaces" : @YES,
            @"feature.accentText" : @YES,
            @"fun.motionBlur"     : @NO,
            @"feature.videoMeta"  : @YES,
            @"camera.highFPS"     : @YES,   // 2.1.78
            @"feed.fullScreen"    : @YES,   // 2.1.84
            @"feature.roundCovers" : @YES,
            @"covers.radius"      : @12,
            @"feature.readAll"    : @YES,
            @"inbox.newChat"      : @YES,
            @"chat.exactTime"     : @YES,
            @"badges.peer"      : @YES,   // 0.98: the reference's badges shown too
            @"mood.feed"          : @YES,   // 0.98: the vibe also picks the feed's videos by hashtag
            @"fx.press"           : @YES,   // 0.93 «Анимации»: on by default (owner: «больше динамичности»)
            @"fx.follow"          : @YES,
            @"fx.lists"           : @YES,
            @"fx.strength"        : @1,
            @"feature.konata"     : @NO,
            @"konata.volume"      : @0.8,
            @"konata.count"       : @3,
            @"konata.offset"      : @0,
            @"konata.size"        : @1.0,
            @"app.language"       : @"auto",   // 2.1.19: as in TikTok
            @"like.accent"        : @YES,
            @"pip.keep"           : @YES,
            @"emoji.font"         : @"",
            @"feature.feedTopTabs" : @NO,
            @"comments.repost"    : @YES,   // 2.1.55 (owner): on for everyone, like the reference
            @"links.clipboard"    : @YES,
            @"offline.count"      : @0,
            @"comments.expandAll" : @NO,
            @"feature.hashtagFilter" : @NO,
            @"feed.hashtags"      : @[],
            @"avatar.spin"        : @NO,
            @"stickers.round"     : @NO,
            @"feature.descInfo"   : @NO,
            @"avatar.spinSpeed"   : @8,
            @"konata.touch"       : @0,
            @"konata.sound"       : @"",
            @"konata.image"       : @"",
            @"comments.copyNoAt"  : @YES,
            @"feature.m3TabBar"   : @YES,
            @"feature.exactDates" : @YES,
            @"vstats.share" : @YES,
            @"reports.stutters" : @YES,   // 19.12: «Записывать подвисания» in «Диагностика»   // 18.12: the public totals of watched posts go to the shared «Динамика» chart
            @"feature.m3Profile"  : @YES,
            @"feature.oledShift"  : @NO,
            @"oled.intensity"     : @2,
            @"feature.globalFont" : @NO,
            @"font.scalePct"      : @100,
            @"font.family"        : @0,
            @"font.custom"        : @"",
            @"feature.avatarShape" : @NO,
            @"avatar.shape"        : @0,
            @"avatar.border"       : @NO,    // 2.1.4: the outline is removed
            @"avatar.borderColor"  : @"000000",
            @"feature.badges"      : @YES,
            // 2.1.1 (owner, ТЗ 6.14): region change on for everyone by default, Kazakhstan by default
            // (kCountries index 25). Whoever switched it off or picked a country keeps their choice.
            @"feature.regionSpoof" : @YES,
            @"region.index"        : @25,
            @"feature.streak"      : @NO,
            @"streak.stickerID"    : @"",
            @"streak.stickerURL"   : @"",
            @"streak.text"         : @"\U0001F525",
            @"streak.thresholdHours" : @8,
        }];
        // Always on since 0.3: no longer switchable in the menu (older installs may have them off).
        // 24.12 (Saved 337170: «видосы огромные… за экран заходят»): feature.fillVideo is a switch of «Лента и видео» again, off
        // unless chosen. A «yes» kept from before says nothing: the mod itself wrote it while there was no switch.
        if (![CLDSettings.shared objectForKey:@"fillVideo.asked"]) {
            [CLDSettings.shared setObject:@YES forKey:@"fillVideo.asked"];
            if ([CLDSettings.shared boolForKey:@"feature.fillVideo"]) [CLDSettings.shared setObject:nil forKey:@"feature.fillVideo"];
        }
        if (![CLDSettings.shared boolForKey:@"feature.loader"]) [CLDSettings.shared setBool:YES forKey:@"feature.loader"];
        // 0.69 (owner): no longer switches in the menu, always on — profile banner, PiP without a break,
        // comment repost. Read by their hooks as before.
        for (NSString *k in @[@"feature.profileBanner", @"pip.keep"])
            if (![CLDSettings.shared boolForKey:k]) [CLDSettings.shared setBool:YES forKey:k];
        // 0.98: «Репост комментариев» is a switch again (on by default) — the experiment answer can be turned off.
        if (![CLDSettings.shared objectForKey:@"comments.repost"]) [CLDSettings.shared setBool:YES forKey:@"comments.repost"];
        // 0.80 (owner: «удали функцию с кастомными темами и стекло, позже будем реализовывать»): design
        // systems, .mtui themes and Liquid Glass are gone. Whoever ran one is back on Material 3 with the
        // accent picked before it (or «Облако»); an imported theme's colours are dropped.
        {
            CLDSettings *st = CLDSettings.shared;
            id prev = [st objectForKey:@"design.prevAccent"];
            BOOL had = [st objectForKey:@"design.system"] != nil;
            if (st.accent == CLDAccentTheme) {
                NSInteger p = [prev respondsToSelector:@selector(integerValue)] ? [prev integerValue] : CLDAccentCloud;
                st.accent = p >= CLDAccentGreen && p <= CLDAccentCustom ? (CLDAccent)p : CLDAccentCloud;
            }
            for (NSString *k in @[@"design.system", @"design.theme", @"design.lastGood", @"design.prevAccent", @"theme.custom"])
                if ([st objectForKey:k]) [st setObject:nil forKey:k];
            if (had) CLDLog(@"design systems removed (0.80): back to Material 3, accent %ld", (long)st.accent);
        }

        // 2.1.1 (owner): «Режим настроения», «Адаптивный интерфейс» and the «Анимации» section are removed — whoever
        // had them on is switched off once (only «Желейные кнопки», fx.press, is left).
        for (NSString *k in @[@"feature.mood", @"feature.adaptiveUI", @"fx.follow", @"fx.lists"])
            if ([CLDSettings.shared boolForKey:k]) [CLDSettings.shared setBool:NO forKey:k];
        // 2.1.4 (owner): the old avatar frames and the outline are removed — a frame is given on the server now.
        if ([CLDSettings.shared integerForKey:@"avatar.frame"] != 0) [CLDSettings.shared setInteger:0 forKey:@"avatar.frame"];
        if ([CLDSettings.shared boolForKey:@"avatar.border"]) [CLDSettings.shared setBool:NO forKey:@"avatar.border"];
        // 2.1.1 (owner, ТЗ §13): always on, no switches any more — TikTok's colours / surfaces / text in the accent,
        // our seek bar, the feed tabs on a capsule, «мысли» hidden.
        // 2.1.19 (owner: «интерфейсы мода должны совпадать с языком в настройках тик ток»): once, every install follows
        // TikTok's language; another one can be picked in the menu again.
        if (![CLDSettings.shared boolForKey:@"app.languageFollows"]) {
            [CLDSettings.shared setObject:@"auto" forKey:@"app.language"];
            [CLDSettings.shared setBool:YES forKey:@"app.languageFollows"];
        }
        // 2.1.19: «Цвет акцента на все фоны» (feature.accentSurfaces) has its switch again, so it is no longer forced on.
        // 2.1.89: the seek wave has its switch again (default on, Tweak defaults above), so it is no longer forced.
        for (NSString *k in @[@"feature.accentTint", @"feature.accentText",
                              @"feature.feedTopTabs"])
            if (![CLDSettings.shared boolForKey:k]) [CLDSettings.shared setBool:YES forKey:k];
        // 24.12 (Saved 337311: «функции «мысли» нет: я не могу опубликовать мысль и не вижу чужие»): since 2.1.1 they were hidden
        // for everybody at every launch, with no switch left to bring them back. They show again (once, whatever was stored:
        // nobody had chosen it), and hiding them is a switch in «Чаты».
        if (![CLDSettings.shared boolForKey:@"thoughts.back"]) {
            [CLDSettings.shared setBool:NO forKey:@"avatar.hideThoughts"];
            [CLDSettings.shared setBool:YES forKey:@"thoughts.back"];
        }
        CLDLog(@"skytok %@ (сборка %d) loaded (mode=%ld accent=%ld custom=%@) %.2f s after start", CLDVersionString(), CLD_BUILD,
               (long)CLDSettings.shared.mode, (long)CLDSettings.shared.accent, [CLDSettings.shared objectForKey:@"accent.custom"] ?: @"-", modStart);
        __block id launchObs = [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil
                                                                                queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) {
            CLDLog(@"launch: on screen %.2f s after start (the mod's setup began at %.2f s)", CLDProcessAge(), modStart);
            [NSNotificationCenter.defaultCenter removeObserver:launchObs];
            launchObs = nil;
        }];

        CLDFilesDir(nil);      // tidy Documents/skytok once (before fonts / konata read their files)

        // Install the global-font hooks and prime their settings cache.
        CLDFontHookInit();
        CLDAvatarInit();
        CLDRegionInit();
        CLDAuthFixInit();
        CLDKeychainFixInit();   // login on re-signed builds: keychain access-group fallback
        CLDBundleCheckStart();

        // Start client-side guards once the UI is up.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            [CLDBurnInGuard.shared refresh];
            [CLDStreak.shared startAutoRenew];   // no-op unless feature.streak is on
            CLDUpdateStart();                    // new version on the SkyStore feed?
            CLDKonataInit();                     // follows feature.konata from here on
        });
        // Follow the streak switch later this session (on = start, off = drop the queue).
        [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification
                                                        object:nil queue:nil
                                                    usingBlock:^(__unused NSNotification *n) {
            [CLDStreak.shared settingsChanged];
        }];
    }
}
