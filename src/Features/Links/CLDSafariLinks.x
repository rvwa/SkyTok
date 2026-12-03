// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// The «skytok» URL scheme: only Sky Patcher's login comes through it (skytok://patcher-login, CLDPatcherAccount.m).
// 2.1.56 (owner: «функцию ссылок не делай вообще, удали всё»): the Safari extension, skytok://open?url=… and the
// short-link resolving are gone; any other skytok:// address is ignored.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDLogger.h"

BOOL CLDPatcherLoginURL(NSURL *url, double delay);

%group SceneLinks
%hook CLDSceneDelegate
- (void)scene:(UIScene *)scene openURLContexts:(NSSet<UIOpenURLContext *> *)contexts {
    NSMutableSet *rest = [NSMutableSet set];
    for (UIOpenURLContext *c in contexts) {
        if (CLDPatcherLoginURL(c.URL, 0.3)) continue;
        if ([c.URL.scheme.lowercaseString isEqualToString:@"skytok"]) continue;   // nothing else of ours
        [rest addObject:c];
    }
    if (rest.count) %orig(scene, rest);
}
- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options {
    %orig;
    @try {
        for (UIOpenURLContext *c in options.URLContexts) if (CLDPatcherLoginURL(c.URL, 2.0)) break;   // after TikTok's first screens
    } @catch (__unused NSException *e) {}
}
%end
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    NSDictionary *m = NSBundle.mainBundle.infoDictionary[@"UIApplicationSceneManifest"];
    NSArray *roles = [m[@"UISceneConfigurations"] isKindOfClass:NSDictionary.class] ? m[@"UISceneConfigurations"][@"UIWindowSceneSessionRoleApplication"] : nil;
    NSString *name = [roles isKindOfClass:NSArray.class] && [roles.firstObject isKindOfClass:NSDictionary.class] ? roles.firstObject[@"UISceneDelegateClassName"] : nil;
    Class sd = name.length ? NSClassFromString(name) : nil;
    if (sd && class_getInstanceMethod(sd, @selector(scene:openURLContexts:)) && class_getInstanceMethod(sd, @selector(scene:willConnectToSession:options:)))
        %init(SceneLinks, CLDSceneDelegate = sd);
    else CLDLog(@"patcher login: no scene delegate to take skytok:// (%@)", name ?: @"-");
}
