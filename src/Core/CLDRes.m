// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDRes.h"
#import "CLDLogger.h"
#import <dlfcn.h>

static NSString *CLDOwnPath(void) {
    static NSString *path;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        Dl_info info;
        if (dladdr((const void *)&CLDResInApp, &info) && info.dli_fname) path = @(info.dli_fname);
    });
    return path;
}
BOOL CLDResInApp(void) {
    static BOOL in;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        // by the app folder's name: the same file is reached through /var and /private/var
        NSString *app = NSBundle.mainBundle.bundlePath.lastPathComponent, *own = CLDOwnPath();
        in = !own.length || !app.length || [own containsString:[NSString stringWithFormat:@"/%@/", app]];
    });
    return in;
}
NSBundle *CLDResBundle(void) {
    static NSBundle *found;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        if (!CLDResInApp()) {
            NSString *own = CLDOwnPath();
            NSMutableArray<NSString *> *roots = [NSMutableArray array];
            for (NSString *mark in @[@"/usr/lib/skytok/", @"/Library/MobileSubstrate/", @"/usr/lib/TweakInject/"]) {   // the jailbreak's own root, wherever it is
                NSRange r = [own rangeOfString:mark options:NSBackwardsSearch];
                if (r.location != NSNotFound) [roots addObject:[own substringToIndex:r.location]];
            }
            [roots addObjectsFromArray:@[@"/var/jb", @""]];
            for (NSString *root in roots) {
                NSBundle *b = [NSBundle bundleWithPath:[root stringByAppendingString:@"/Library/Application Support/SkyTok.bundle"]];
                if ([b pathForResource:@"Info" ofType:@"plist"]) { found = b; break; }
            }
            CLDLog(@"files: tweak install, %@", found ? found.bundlePath : @"SkyTok.bundle not found");
        }
        if (!found) found = NSBundle.mainBundle;
    });
    return found;
}
UIImage *CLDResImage(NSString *name) {
    return CLDResInApp() ? [UIImage imageNamed:name] : [UIImage imageNamed:name inBundle:CLDResBundle() compatibleWithTraitCollection:nil];
}
BOOL CLDResSpareCopy(void) {
    static BOOL spare;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        if (CLDResInApp()) return;
        NSString *app = NSBundle.mainBundle.bundlePath;
        for (NSString *at in @[@"Frameworks/SkyTok.dylib", @"SkyTok.dylib"])
            if ([NSFileManager.defaultManager fileExistsAtPath:[app stringByAppendingPathComponent:at]]) spare = YES;
        if (spare) CLDLog(@"files: this TikTok already has the mod inside, the tweak from the .deb stays out");
    });
    return spare;
}
