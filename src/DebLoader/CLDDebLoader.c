// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// The .deb's tweak. A tweak loader opens it while dyld is still starting the process, and the mod's own set-up cannot run
// there: it asks UIKit for a symbol picture, UIKit waits for another thread, that thread waits for dyld, and after twenty
// seconds the system closes TikTok (24.12, iPhone 8 on iOS 16.7: «process-launch watchdog», the main thread in
// -[CLDRegistry buildCatalog] under libinjector.dylib). Inside an IPA the same set-up runs after TikTok's own.
// So this file only puts itself in the place of UIApplicationMain in TikTok's import table. When TikTok calls it, dyld is
// done: the mod is opened, its initialisers are run in their order (make-deb.sh marks their section as plain data, so dyld
// leaves them alone), and TikTok goes on.
#include <dlfcn.h>
#include <limits.h>
#include <mach-o/dyld.h>
#include <mach-o/getsect.h>
#include <mach-o/loader.h>
#include <os/log.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>
#include "../Core/CLDRebind.h"

typedef int (*CLDMainFn)(int, char **, void *, void *);
typedef void (*CLDInitFn)(int, char **, char **, char **);
extern char **environ;

static CLDMainFn gMain;
static char gApp[PATH_MAX];     // …/TikTok.app
static char gRoot[PATH_MAX];    // the jailbreak's own root, "" for the old layout

static void CLDStartMod(int argc, char **argv) {
    static int went;
    if (went) return;
    went = 1;
    const char *roots[] = { gRoot, "/var/jb", "" };
    void *mod = NULL;
    for (int i = 0; i < 3 && !mod; i++) {
        char at[PATH_MAX];
        if (snprintf(at, sizeof at, "%s/usr/lib/skytok/SkyTok.dylib", roots[i]) >= (int)sizeof at) continue;
        mod = dlopen(at, RTLD_NOW | RTLD_GLOBAL);
        if (!mod) os_log(OS_LOG_DEFAULT, "SkyTok: %{public}s", dlerror());
    }
    if (!mod) return;   // TikTok runs plain
    for (uint32_t i = _dyld_image_count(); i-- > 0;) {
        const char *name = _dyld_get_image_name(i);
        const char *tail = "/usr/lib/skytok/SkyTok.dylib";
        size_t n = name ? strlen(name) : 0, t = strlen(tail);
        if (n < t || strcmp(name + n - t, tail) != 0) continue;
        unsigned long size = 0;
        const struct mach_header_64 *mh = (const struct mach_header_64 *)_dyld_get_image_header(i);
        CLDInitFn *run = (CLDInitFn *)getsectiondata(mh, "__DATA_CONST", "__mod_init_func", &size);
        if (!run) run = (CLDInitFn *)getsectiondata(mh, "__DATA", "__mod_init_func", &size);
        for (unsigned long k = 0; run && k < size / sizeof *run; k++) run[k](argc, argv, environ, NULL);
        return;
    }
}

static int CLDMain(int argc, char **argv, void *principal, void *delegate) {
    CLDStartMod(argc, argv);
    return gMain(argc, argv, principal, delegate);
}

__attribute__((constructor)) static void CLDDebLoaderInit(void) {
    uint32_t size = sizeof gApp;
    if (_NSGetExecutablePath(gApp, &size) != 0) return;
    char *end = strstr(gApp, ".app/");
    if (!end || strstr(gApp, ".appex/")) return;   // an extension has no UIApplicationMain
    end[4] = 0;
    for (int i = 0; i < 2; i++) {   // a .deb over an IPA with the mod: the copy inside the app works
        char at[PATH_MAX];
        if (snprintf(at, sizeof at, "%s/%s", gApp, i ? "SkyTok.dylib" : "Frameworks/SkyTok.dylib") < (int)sizeof at && access(at, F_OK) == 0) return;
    }
    Dl_info me;
    if (dladdr((const void *)&CLDStartMod, &me) && me.dli_fname && strlen(me.dli_fname) < sizeof gRoot) {
        strcpy(gRoot, me.dli_fname);
        char *mark = strstr(gRoot, "/Library/MobileSubstrate/");
        if (!mark) mark = strstr(gRoot, "/usr/lib/TweakInject/");
        gRoot[mark ? mark - gRoot : 0] = 0;
    }
    gMain = (CLDMainFn)dlsym(RTLD_DEFAULT, "UIApplicationMain");
    if (!gMain) return;
    const char *app = strrchr(gApp, '/');   // "/TikTok.app": one folder is reached through /var and /private/var
    char needle[NAME_MAX + 3];
    snprintf(needle, sizeof needle, "%s/", app ? app : gApp);
    CLDRebinding rb[] = { { "UIApplicationMain", (void *)CLDMain, NULL } };
    if (CLDRebindSymbols(rb, 1, needle, NULL) > 0) return;
    // a TikTok that does not import it by name: the jailbreak's own hook library
    void (*hook)(void *, void *, void **) = (void (*)(void *, void *, void **))dlsym(RTLD_DEFAULT, "MSHookFunction");
    if (hook) { void *was = (void *)gMain; hook(was, (void *)CLDMain, (void **)&gMain); }
}
