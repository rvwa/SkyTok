// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// «смехуятинка🤝🤣🥶» (2.1.19, owner): three jokes, on the reference mod's mechanisms in the mod's own code.
//
// «Лаги» (fun.lags): «бешеные лаги, которые работают только в разделе рекомендации». Not a real hang: while the For You
// feed is on screen, a still picture of the screen is laid over it for 0.35–1.2 s (taps go nowhere), then it lives for
// 0.09–0.26 s, then freezes again. After 4.5–7 s a system-like alert asks what to do: «Закрыть» closes TikTok and
// switches the joke off, «Подождать» goes on for another 5.5–9 s, «Исправить» switches it off. Anywhere else than For You
// (other feeds, profiles, chats, the mod's menu) nothing happens. Which feed TikTok shows is read from its feed container
// (AWEFeedContainerViewController: the current tab's name / channel; failing that, the brightest title of its top tabs).
//
// «Скримеры» (fun.screamer): at a random moment (how often: «редко» 15–40 min, «иногда» 4–12 min, «часто» 1–2 min) a
// picture stretched to the screen's edges jumps out (0.3 → 1.25 in 0.16 s, then settles to 1.1) with a loud sound, for
// 1.3 s or until a tap. The konata and its sound by default, your own photo or sound if picked. «Показать сейчас» in the
// menu is the preview.
//
// «Аварийка» (fun.avariyka): a fake «emergency update» card, the owner's own picture (the dark one on TikTok's dark theme,
// the light one on the light), comes up in the middle of the screen a minute or two after TikTok is opened and then
// every 1.25–3 min. Its cross counts down five seconds and only then closes it; the card's button does nothing.
//
// None of them runs while the keyboard is up or TikTok is in the background; the screamer and the card wait for the mod's
// menu to close.
#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDSettings.h"
#import "CLDRes.h"
#import "CLDLogger.h"
#import "CLDFiles.h"
#import "CLDLoc.h"
#import "CLDPickerHost.h"
#import "../Debug/CLDRun.h"

UIImage *CLDKonataBuiltinImage(void);
NSData *CLDKonataBuiltinSound(void);
BOOL CLDModDisabled(void);

static BOOL gKeyboard;

#pragma mark - lags

static __weak UIViewController *gFeedContainer;

static id CLDPrankCall(id o, NSString *sel) {
    SEL s = NSSelectorFromString(sel);
    if (!o || ![o respondsToSelector:s]) return nil;
    NSMethodSignature *sig = [o methodSignatureForSelector:s];
    if (sig.numberOfArguments != 2) return nil;
    const char *r = sig.methodReturnType;
    @try {
        if (r[0] == '@') return ((id (*)(id, SEL))objc_msgSend)(o, s);
        if (strchr("qQlLiIcCsSB", r[0])) return @(((long long (*)(id, SEL))objc_msgSend)(o, s));
    } @catch (__unused NSException *e) {}
    return nil;
}

static NSSet<NSString *> *CLDForYouNames(void) {
    static NSSet *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        s = [NSSet setWithArray:@[@"рекомендации", @"для вас", @"for you", @"для тебе", @"рекомендації", @"для цябе", @"рэкамендацыі"]];
    });
    return s;
}

// The top tab TikTok shows as chosen: the most opaque of its tab titles near the top of the feed.
static NSString *CLDBrightestTopTab(UIView *root) {
    NSString *best = nil; CGFloat bestA = -1;
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:root];
    for (int n = 0; q.count && n < 600; n++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        if (v.hidden || v.alpha < 0.05) continue;
        if ([v isKindOfClass:UILabel.class]) {
            CGRect w = [v convertRect:v.bounds toView:nil];
            NSString *t = [((UILabel *)v).text.lowercaseString stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
            if (t.length && t.length < 24 && CGRectGetMinY(w) < 150) {
                CGFloat a = 1; [((UILabel *)v).textColor getWhite:NULL alpha:&a];
                for (UIView *p = v; p && p != root; p = p.superview) a *= p.alpha;
                if (a > bestA + 0.05) { bestA = a; best = t; }
            }
            continue;
        }
        [q addObjectsFromArray:v.subviews];
    }
    return best;
}

static BOOL CLDOnForYouNow(void);
// Asked many times a second while the lags run: the answer is kept for half a second.
static BOOL CLDOnForYou(void) {
    static CFTimeInterval at;
    static BOOL last;
    CFTimeInterval now = CACurrentMediaTime();
    if (now - at < 0.5) return last;
    at = now;
    last = CLDOnForYouNow();
    return last;
}
static BOOL CLDOnForYouNow(void) {
    UIViewController *c = gFeedContainer;
    if (!c.isViewLoaded || !c.view.window || c.view.hidden) return NO;
    CGRect onScreen = [c.view convertRect:c.view.bounds toView:nil];
    if (!CGRectIntersectsRect(onScreen, c.view.window.bounds) || onScreen.size.width < c.view.window.bounds.size.width * 0.8) return NO;
    if (c.presentedViewController) return NO;   // comments, share panel, a profile over it
    static int logged;
    id name = CLDPrankCall(c, @"currentTabNameForSharePlayEntrance");
    id channel = CLDPrankCall(c, @"currentFeedTabItemChannelID");
    if (logged < 4) { logged++; CLDLog(@"lags: feed tab name=%@ channel=%@ type=%@", name, channel, CLDPrankCall(c, @"currentTabItemType")); }
    for (id v in @[name ?: NSNull.null, channel ?: NSNull.null]) {
        if (![v isKindOfClass:NSString.class] || ![(NSString *)v length]) continue;
        NSString *s = [(NSString *)v lowercaseString];
        if ([s containsString:@"hot"] || [s containsString:@"foryou"] || [s containsString:@"for_you"] || [s containsString:@"recommend"]) return YES;
        if ([s containsString:@"follow"] || [s containsString:@"friend"] || [s containsString:@"stem"] || [s containsString:@"explore"]
            || [s containsString:@"shop"] || [s containsString:@"live"] || [s containsString:@"near"] || [s containsString:@"local"]) return NO;
    }
    NSString *tab = CLDBrightestTopTab(c.view);
    return tab && [CLDForYouNames() containsObject:tab];
}

static UIViewController *CLDPrankTop(void);
static BOOL CLDPrankMenuOpen(void);

// One session of lags: a still of the screen over it, on and off, and the alert now and then.
static UIView *gLagCover;
static UIAlertController *gLagAlert;
static CFTimeInterval gLagNext, gLagAlertAt;
static BOOL gLagFrozen;

static double CLDPrankBetween(double lo, double hi) { return lo + (hi - lo) * (arc4random_uniform(10000) / 10000.0); }

static void CLDLagThaw(void) {
    [gLagCover removeFromSuperview];
    gLagCover = nil;
    gLagFrozen = NO;
}
static void CLDLagStop(void) {
    CLDLagThaw();
    gLagNext = gLagAlertAt = 0;
    if (gLagAlert.presentingViewController) [gLagAlert dismissViewControllerAnimated:NO completion:nil];
    gLagAlert = nil;
}

static UIWindow *CLDPrankKeyWindow(void) {
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if (![s isKindOfClass:UIWindowScene.class] || s.activationState != UISceneActivationStateForegroundActive) continue;
        for (UIWindow *w in ((UIWindowScene *)s).windows) if (w.isKeyWindow) return w;
    }
    return nil;
}

static void CLDLagAsk(void) {
    UIViewController *top = CLDPrankTop();
    if (!top || gLagAlert) return;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:CLDL(@"TikTok не отвечает")
                                                               message:CLDL(@"Подождать, пока приложение очнётся, или закрыть его?")
                                                        preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:CLDL(@"Закрыть") style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *x) {
        [CLDSettings.shared setBool:NO forKey:@"fun.lags"];   // saved before TikTok goes, so it does not come back on
        CLDLagStop();
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ CLDRunEnds(CLDRunEndRelaunch); exit(0); });   // asked for: not a crash
    }]];
    [a addAction:[UIAlertAction actionWithTitle:CLDL(@"Подождать") style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *x) {
        gLagAlert = nil;
        CLDLagThaw();
        CFTimeInterval now = CACurrentMediaTime();
        gLagNext = now + 0.4;
        gLagAlertAt = now + CLDPrankBetween(5.5, 9.0);
    }]];
    [a addAction:[UIAlertAction actionWithTitle:CLDL(@"Исправить") style:UIAlertActionStyleCancel handler:^(__unused UIAlertAction *x) {
        [CLDSettings.shared setBool:NO forKey:@"fun.lags"];
        CLDLagStop();
    }]];
    gLagAlert = a;
    [top presentViewController:a animated:YES completion:nil];
}

static void CLDLagTick(void) {
    if (![CLDSettings.shared boolForKey:@"fun.lags"]) { if (gLagCover || gLagAlert || gLagNext) CLDLagStop(); return; }
    if (gLagAlert) return;   // the question is up: the still stays under it
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive || gKeyboard || CLDPrankMenuOpen() || !CLDOnForYou()) {
        if (gLagCover || gLagNext) CLDLagStop();
        return;
    }
    CFTimeInterval now = CACurrentMediaTime();
    if (!gLagNext) { gLagNext = now + 0.6; gLagAlertAt = now + CLDPrankBetween(4.5, 7.0); return; }
    if (now >= gLagAlertAt) { if (!gLagCover) gLagNext = now; else { CLDLagAsk(); return; } }
    if (now < gLagNext) return;
    if (gLagFrozen) {
        CLDLagThaw();
        gLagNext = now + CLDPrankBetween(0.09, 0.26);
        return;
    }
    UIWindow *w = CLDPrankKeyWindow();
    UIView *still = [w snapshotViewAfterScreenUpdates:NO];
    if (!still) { gLagNext = now + 0.3; return; }
    still.frame = w.bounds;
    still.userInteractionEnabled = YES;   // a frozen screen takes no taps
    [w addSubview:still];
    // 2.1.48 (owner: «при включённых лагах сделай также, что интерфейс съезжает, дёргается и потом обратно»): about every
    // other freeze the frozen picture slides off a little (sometimes tilted) and shudders; on the thaw it is back in place.
    if (arc4random_uniform(100) < 55) {
        CGFloat dx = CLDPrankBetween(-16, 16), dy = CLDPrankBetween(-22, 22);
        CGFloat tilt = arc4random_uniform(100) < 30 ? CLDPrankBetween(-0.035, 0.035) : 0;
        [UIView animateWithDuration:0.07 animations:^{
            still.transform = CGAffineTransformRotate(CGAffineTransformMakeTranslation(dx, dy), tilt);
        }];
        CAKeyframeAnimation *shake = [CAKeyframeAnimation animationWithKeyPath:@"position.x"];
        shake.values = @[@0, @-5, @4, @-3, @2, @0];
        shake.additive = YES;
        shake.duration = 0.22;
        shake.beginTime = CACurrentMediaTime() + 0.08;
        [still.layer addAnimation:shake forKey:@"cld.lagShake"];
    }
    gLagCover = still;
    gLagFrozen = YES;
    gLagNext = now + CLDPrankBetween(0.35, 1.2);
    static int told;
    if (told++ < 2) CLDLog(@"lags: frozen over For You");
}

%hook AWEFeedContainerViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    gFeedContainer = (UIViewController *)self;
}
- (void)viewDidLayoutSubviews {
    %orig;
    if (!gFeedContainer) gFeedContainer = (UIViewController *)self;
}
%end

#pragma mark - screamers

static NSURL *CLDScreamerFile(NSString *key) {
    NSString *name = [CLDSettings.shared objectForKey:key];
    if (![name isKindOfClass:NSString.class] || !name.length) return nil;
    NSURL *u = [CLDFilesDir(@"screamer") URLByAppendingPathComponent:name];
    return [NSFileManager.defaultManager fileExistsAtPath:u.path] ? u : nil;
}
BOOL CLDScreamerHasImage(void) { return CLDScreamerFile(@"screamer.image") != nil; }
UIImage *CLDScreamerPreviewImage(void) {
    NSURL *u = CLDScreamerFile(@"screamer.image");
    UIImage *img = u ? [UIImage imageWithContentsOfFile:u.path] : nil;
    return img ?: CLDKonataBuiltinImage();
}
BOOL CLDScreamerHasSound(void) { return CLDScreamerFile(@"screamer.sound") != nil; }

static UIWindow *gScreamWindow;
static AVAudioPlayer *gScreamPlayer;
static CFAbsoluteTime gNextScream;

static void CLDScreamClose(void) {
    UIWindow *w = gScreamWindow;
    if (!w) return;
    gScreamWindow = nil;
    [UIView animateWithDuration:0.18 animations:^{ w.alpha = 0; } completion:^(__unused BOOL f) { w.hidden = YES; }];
    [gScreamPlayer stop];
    gScreamPlayer = nil;
}

@interface CLDScreamTarget : NSObject
@end
@implementation CLDScreamTarget
+ (void)tap { CLDScreamClose(); }
@end

void CLDScreamerShowNow(void) {
    if (gScreamWindow) return;
    UIWindowScene *scene = nil;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes)
        if ([s isKindOfClass:UIWindowScene.class] && s.activationState == UISceneActivationStateForegroundActive) { scene = (UIWindowScene *)s; break; }
    if (!scene) return;
    NSURL *iu = CLDScreamerFile(@"screamer.image");
    UIImage *img = iu ? [UIImage imageWithContentsOfFile:iu.path] : nil;
    if (!img) img = CLDKonataBuiltinImage();
    UIWindow *w = [[UIWindow alloc] initWithWindowScene:scene];
    w.windowLevel = UIWindowLevelAlert + 950;
    w.backgroundColor = UIColor.blackColor;
    UIViewController *vc = [UIViewController new];
    vc.view.backgroundColor = UIColor.blackColor;
    UIImageView *iv = [[UIImageView alloc] initWithImage:img];
    iv.frame = vc.view.bounds;
    iv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    iv.contentMode = UIViewContentModeScaleToFill;   // stretched to the edges: that is the whole look of it
    iv.clipsToBounds = YES;
    [vc.view addSubview:iv];
    [vc.view addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:CLDScreamTarget.class action:@selector(tap)]];
    w.rootViewController = vc;
    w.hidden = NO;
    gScreamWindow = w;
    // it jumps at you: 0.3 → 1.25 in 0.16 s, then settles to 1.1 for the rest of its 1.3 s
    iv.transform = CGAffineTransformMakeScale(0.3, 0.3);
    [UIView animateWithDuration:0.16 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
        iv.transform = CGAffineTransformMakeScale(1.25, 1.25);
    } completion:^(__unused BOOL f) {
        [UIView animateWithDuration:1.14 delay:0 options:UIViewAnimationOptionCurveLinear animations:^{
            iv.transform = CGAffineTransformMakeScale(1.1, 1.1);
        } completion:nil];
    }];
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleHeavy] impactOccurred];
    NSURL *su = CLDScreamerFile(@"screamer.sound");
    NSData *snd = su ? [NSData dataWithContentsOfURL:su] : nil;
    NSError *err = nil;
    gScreamPlayer = [[AVAudioPlayer alloc] initWithData:snd ?: CLDKonataBuiltinSound() error:&err];
    gScreamPlayer.volume = 1.0;
    [gScreamPlayer prepareToPlay];
    [gScreamPlayer play];
    if (!gScreamPlayer) CLDLog(@"screamer: no sound (%@)", err.localizedDescription);
    CLDLog(@"screamer: shown (%@, %@)", iu ? @"own picture" : @"konata", su ? @"own sound" : @"konata sound");
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (gScreamWindow == w) CLDScreamClose();
    });
}

// 2.1.48 (owner: «убери настройку частоты скримеров, аварийки, оно само появляется, желательно часто»): one pace, often,
// with no setting: every 1.5–4 minutes at a random moment.
static NSTimeInterval CLDScreamGap(void) {
    return 90 + 150 * (arc4random_uniform(10000) / 10000.0);
}

static void CLDScreamTick(void) {
    if (![CLDSettings.shared boolForKey:@"fun.screamer"]) { gNextScream = 0; return; }
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive || gKeyboard || CLDPrankMenuOpen()) return;
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (!gNextScream) { gNextScream = now + CLDScreamGap(); return; }
    if (now < gNextScream) return;
    gNextScream = now + CLDScreamGap();
    CLDScreamerShowNow();
}

#pragma mark - avariyka

static UIViewController *CLDPrankTop(void) {
    UIViewController *top = CLDPrankKeyWindow().rootViewController;
    while (top.presentedViewController && !top.presentedViewController.isBeingDismissed) top = top.presentedViewController;
    return top;
}
// The mod's own menu (or a sheet of it) is up: the jokes wait, the menu stays usable — its switches included.
static BOOL CLDPrankMenuOpen(void) {
    for (UIViewController *v = CLDPrankKeyWindow().rootViewController; v; v = v.presentedViewController) {
        UIViewController *x = [v isKindOfClass:UINavigationController.class] ? ((UINavigationController *)v).viewControllers.firstObject : v;
        if ([NSStringFromClass(x.class) hasPrefix:@"CLD"] || [NSStringFromClass(v.class) hasPrefix:@"CLD"]) return YES;
    }
    return NO;
}

static UIWindow *gAlarmWindow;
static CFAbsoluteTime gNextAlarm;

// 21.12 (owner, Saved 334937: «аварийка не переведена на другие языки»): the card is the owner's picture with Russian
// words. In English, Ukrainian and Belarusian the words are painted over in place — each block is covered with its own
// ground colour (taken from the picture: 1840×1348) and the translation is drawn into it in the same colour and weight,
// shrunk to fit. The phone photo on the left stays as it is. In Russian the picture is shown untouched.
static void CLDAlarmWords(CGRect r, NSString *text, UIColor *ground, UIColor *ink, CGFloat size, NSInteger lines) {
    if (ground) { [ground setFill]; UIRectFill(r); }
    NSMutableParagraphStyle *ps = [NSMutableParagraphStyle new];
    ps.alignment = NSTextAlignmentCenter;
    ps.lineBreakMode = NSLineBreakByWordWrapping;
    CGFloat sz = size;
    NSDictionary *at = nil;
    CGRect fit = CGRectZero;
    for (; sz > 10; sz -= 2) {   // the biggest size that keeps the words inside the block in at most `lines` lines
        UIFont *f = [UIFont systemFontOfSize:sz weight:UIFontWeightHeavy];
        at = @{ NSFontAttributeName: f, NSForegroundColorAttributeName: ink, NSParagraphStyleAttributeName: ps };
        fit = [text boundingRectWithSize:CGSizeMake(r.size.width, CGFLOAT_MAX) options:NSStringDrawingUsesLineFragmentOrigin attributes:at context:nil];
        BOOL oneWord = YES;
        for (NSString *w in [text componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceCharacterSet])
            if ([w sizeWithAttributes:at].width > r.size.width) { oneWord = NO; break; }
        if (oneWord && fit.size.height <= r.size.height && fit.size.height <= f.lineHeight * lines + 1) break;
    }
    CGRect into = CGRectMake(r.origin.x, r.origin.y + (r.size.height - fit.size.height) / 2, r.size.width, fit.size.height);
    [text drawWithRect:into options:NSStringDrawingUsesLineFragmentOrigin attributes:at context:nil];
}
static UIImage *CLDAlarmLocalized(UIImage *img, BOOL dark) {
    NSString *head = CLDL(@"ЭКСТРЕННОЕ ОБНОВЛЕНИЕ");
    if ([head isEqualToString:@"ЭКСТРЕННОЕ ОБНОВЛЕНИЕ"] || img.size.width < 100) return img;   // Russian: the picture itself
    static NSCache *made;
    if (!made) made = [NSCache new];
    NSString *key = [NSString stringWithFormat:@"%@|%d", head, dark];
    UIImage *had = [made objectForKey:key];
    if (had) return had;
    CGFloat k = img.size.width / 1840.0;
    CGRect (^R)(CGFloat, CGFloat, CGFloat, CGFloat) = ^CGRect(CGFloat x0, CGFloat y0, CGFloat x1, CGFloat y1) { return CGRectMake(x0 * k, y0 * k, (x1 - x0) * k, (y1 - y0) * k); };
    UIColor *red = [UIColor colorWithRed:217 / 255.0 green:15 / 255.0 blue:15 / 255.0 alpha:1];
    UIColor *paper = dark ? [UIColor colorWithWhite:10 / 255.0 alpha:1] : UIColor.whiteColor;
    UIColor *ink = dark ? UIColor.whiteColor : UIColor.blackColor;
    UIColor *pill = dark ? [UIColor colorWithRed:1 green:212 / 255.0 blue:3 / 255.0 alpha:1] : [UIColor colorWithWhite:10 / 255.0 alpha:1];
    UIColor *pillInk = dark ? [UIColor colorWithWhite:10 / 255.0 alpha:1] : UIColor.whiteColor;
    UIColor *urgent = dark ? [UIColor colorWithRed:240 / 255.0 green:70 / 255.0 blue:60 / 255.0 alpha:1] : red;
    UIGraphicsImageRendererFormat *fm = [UIGraphicsImageRendererFormat preferredFormat];
    fm.scale = img.scale;
    UIImage *out = [[[UIGraphicsImageRenderer alloc] initWithSize:img.size format:fm] imageWithActions:^(__unused UIGraphicsImageRendererContext *c) {
        [img drawAtPoint:CGPointZero];
        CLDAlarmWords(R(505, 90, 1338, 172), head, red, UIColor.whiteColor, 66 * k, 1);
        CLDAlarmWords(R(760, 380, 1760, 512), CLDL(@"СРОЧНО!"), paper, urgent, 150 * k, 1);
        CLDAlarmWords(R(700, 540, 1775, 730), CLDL(@"СКАЧАЙТЕ АВАРИЙНУЮ ХУЦНЮ"), paper, ink, 84 * k, 2);
        CLDAlarmWords(R(858, 884, 1604, 962), CLDL(@"НА САЙТЕ POSHELNAHUI"), pill, pillInk, 56 * k, 1);
        CLDAlarmWords(R(742, 1018, 1720, 1082), CLDL(@"И МАКС КАНАЛЕ @NEBESNYPIDOREBANY"), pill, pillInk, 44 * k, 1);
        CLDAlarmWords(R(912, 1160, 1425, 1242), CLDL(@"СКАЧАТЬ СЕЙЧАС"), red, UIColor.whiteColor, 54 * k, 1);
    }];
    if (out) [made setObject:out forKey:key];
    return out ?: img;
}
static UIImage *CLDAlarmImage(BOOL dark) {
    NSString *name = dark ? @"cld_alarm_dark" : @"cld_alarm_light";
    NSString *path = [CLDResBundle() pathForResource:name ofType:@"jpg"];
    UIImage *img = path ? [UIImage imageWithContentsOfFile:path] : nil;
    if (!img) {   // the mod package keeps the mod's files next to the dylib on some installs
        NSString *alt = [[NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"Frameworks"] stringByAppendingPathComponent:[name stringByAppendingString:@".jpg"]];
        img = [UIImage imageWithContentsOfFile:alt];
    }
    return img ? CLDAlarmLocalized(img, dark) : nil;
}

@interface CLDAlarmTarget : NSObject
@end
@implementation CLDAlarmTarget
+ (void)close:(UIButton *)b {
    UIWindow *w = gAlarmWindow;
    if (!w || !b.enabled) return;
    gAlarmWindow = nil;
    [UIView animateWithDuration:0.2 animations:^{ w.alpha = 0; } completion:^(__unused BOOL f) { w.hidden = YES; }];
}
+ (void)press {   // the card's own button: the joke too, it goes nowhere
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleRigid] impactOccurred];
}
@end

UIImage *CLDAvariykaPreviewImage(void) {
    BOOL dark = CLDPrankKeyWindow().traitCollection.userInterfaceStyle != UIUserInterfaceStyleLight;
    return CLDAlarmImage(dark) ?: CLDAlarmImage(!dark);
}

void CLDAvariykaShowNow(void) {
    if (gAlarmWindow) return;
    UIWindow *key = CLDPrankKeyWindow();
    UIWindowScene *scene = key.windowScene;
    if (!scene) return;
    BOOL dark = key.traitCollection.userInterfaceStyle != UIUserInterfaceStyleLight;
    UIImage *img = CLDAlarmImage(dark) ?: CLDAlarmImage(!dark);
    if (!img.size.width) { CLDLog(@"avariyka: picture not in this build"); return; }
    UIWindow *w = [[UIWindow alloc] initWithWindowScene:scene];
    w.windowLevel = UIWindowLevelAlert + 940;
    w.backgroundColor = UIColor.clearColor;
    UIViewController *vc = [UIViewController new];
    vc.view.backgroundColor = [UIColor colorWithWhite:0 alpha:0.6];
    CGFloat W = MIN(360, key.bounds.size.width - 32), H = W * img.size.height / img.size.width;
    UIImageView *card = [[UIImageView alloc] initWithImage:img];
    card.bounds = CGRectMake(0, 0, W, H);
    card.center = CGPointMake(CGRectGetMidX(key.bounds), CGRectGetMidY(key.bounds));
    card.autoresizingMask = UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin | UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
    card.layer.cornerRadius = 14;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.clipsToBounds = YES;
    card.userInteractionEnabled = YES;
    [card addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:CLDAlarmTarget.class action:@selector(press)]];
    [vc.view addSubview:card];
    // the cross: grey and counting down for five seconds, only then of any use
    UIButton *cross = [UIButton buttonWithType:UIButtonTypeCustom];
    cross.bounds = CGRectMake(0, 0, 34, 34);
    cross.center = CGPointMake(CGRectGetMaxX(card.frame) - 4, CGRectGetMinY(card.frame) + 4);
    cross.autoresizingMask = card.autoresizingMask;
    cross.layer.cornerRadius = 17;
    cross.backgroundColor = [UIColor colorWithWhite:0.54 alpha:1];
    cross.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightBold];
    [cross setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    [cross setTitle:@"5" forState:UIControlStateNormal];
    cross.enabled = NO;
    [cross setTitleColor:UIColor.whiteColor forState:UIControlStateDisabled];
    [cross addTarget:CLDAlarmTarget.class action:@selector(close:) forControlEvents:UIControlEventTouchUpInside];
    [vc.view addSubview:cross];
    w.rootViewController = vc;
    w.alpha = 0;
    w.hidden = NO;
    gAlarmWindow = w;
    card.transform = CGAffineTransformMakeScale(0.9, 0.9);
    [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.7 initialSpringVelocity:0.5 options:0 animations:^{
        w.alpha = 1;
        card.transform = CGAffineTransformIdentity;
    } completion:nil];
    __weak UIButton *wc = cross;
    for (int left = 4; left >= 0; left--) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((5 - left) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIButton *c = wc;
            if (!c) return;
            if (left > 0) { [c setTitle:[NSString stringWithFormat:@"%d", left] forState:UIControlStateNormal]; return; }
            [c setTitle:@"✕" forState:UIControlStateNormal];
            c.backgroundColor = [UIColor colorWithWhite:0.13 alpha:1];
            c.enabled = YES;
        });
    }
    CLDLog(@"avariyka: shown (%@)", dark ? @"dark" : @"light");
}

static void CLDAlarmTick(void) {
    if (![CLDSettings.shared boolForKey:@"fun.avariyka"]) { gNextAlarm = 0; return; }
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive || gKeyboard || CLDPrankMenuOpen()) {
        if (gNextAlarm && gNextAlarm - CFAbsoluteTimeGetCurrent() < 20) gNextAlarm = CFAbsoluteTimeGetCurrent() + 20;   // later, when someone looks
        return;
    }
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (!gNextAlarm) { gNextAlarm = now + CLDPrankBetween(25, 60); return; }   // 2.1.22 (owner: «аварийки сделай чаще»)
    if (now < gNextAlarm || gAlarmWindow || gScreamWindow) return;
    gNextAlarm = now + CLDPrankBetween(35, 90);
    CLDAvariykaShowNow();
}

// Own picture / sound for the screamer (the menu's rows).
void CLDScreamerSaveImage(UIImage *img) {
    NSData *png = img ? UIImagePNGRepresentation(img) : nil;
    NSURL *dir = CLDFilesDir(@"screamer");
    if (!png.length || ![NSFileManager.defaultManager createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:nil]) return;
    if ([png writeToURL:[dir URLByAppendingPathComponent:@"image.png"] atomically:YES]) [CLDSettings.shared setObject:@"image.png" forKey:@"screamer.image"];
}
void CLDScreamerReset(void) {
    [CLDSettings.shared setObject:@"" forKey:@"screamer.image"];
    [CLDSettings.shared setObject:@"" forKey:@"screamer.sound"];
    [NSFileManager.defaultManager removeItemAtURL:CLDFilesDir(@"screamer") error:nil];
}

@interface CLDScreamSoundPicker : NSObject <UIDocumentPickerDelegate>
@property (nonatomic, copy) void (^done)(NSString *);
@end
static CLDScreamSoundPicker *gSoundPicker;
@implementation CLDScreamSoundPicker
- (void)documentPicker:(UIDocumentPickerViewController *)c didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *src = urls.firstObject;
    void (^d)(NSString *) = self.done;
    gSoundPicker = nil;
    NSString *status = CLDL(@"Не удалось прочитать этот звук");
    AVAudioPlayer *probe = src ? [[AVAudioPlayer alloc] initWithContentsOfURL:src error:nil] : nil;
    if (probe) {
        NSURL *dir = CLDFilesDir(@"screamer");
        [NSFileManager.defaultManager createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:nil];
        NSString *name = [@"sound." stringByAppendingString:src.pathExtension.length ? src.pathExtension.lowercaseString : @"m4a"];
        NSURL *dst = [dir URLByAppendingPathComponent:name];
        [NSFileManager.defaultManager removeItemAtURL:dst error:nil];
        if ([NSFileManager.defaultManager copyItemAtURL:src toURL:dst error:nil]) {
            [CLDSettings.shared setObject:name forKey:@"screamer.sound"];
            status = [NSString stringWithFormat:CLDL(@"Свой звук: %.1f с"), MIN(probe.duration, 99.0)];
        }
    }
    dispatch_async(dispatch_get_main_queue(), ^{ if (d) d(status); });
}
- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)c { gSoundPicker = nil; }
@end
void CLDScreamerPickSound(UIViewController *host, void (^done)(NSString *)) {
    gSoundPicker = [CLDScreamSoundPicker new];
    gSoundPicker.done = done;
    UIDocumentPickerViewController *p = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeAudio] asCopy:YES];
    p.delegate = gSoundPicker;
    [CLDPickerHost present:p from:host];
}

@interface CLDPrankClock : NSObject
@end
@implementation CLDPrankClock
+ (void)lag:(__unused NSTimer *)t { @try { CLDLagTick(); } @catch (__unused NSException *e) {} }
+ (void)scream:(__unused NSTimer *)t {
    @try { CLDScreamTick(); } @catch (__unused NSException *e) {}
    @try { CLDAlarmTick(); } @catch (__unused NSException *e) {}
}
@end

%ctor {
    if (CLDModDisabled()) return;
    %init;
    dispatch_async(dispatch_get_main_queue(), ^{
        NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
        [nc addObserverForName:UIKeyboardWillShowNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) { gKeyboard = YES; }];
        [nc addObserverForName:UIKeyboardWillHideNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) { gKeyboard = NO; }];
        NSTimer *lag = [NSTimer timerWithTimeInterval:0.05 target:CLDPrankClock.class selector:@selector(lag:) userInfo:nil repeats:YES];
        [NSRunLoop.mainRunLoop addTimer:lag forMode:NSRunLoopCommonModes];
        NSTimer *scream = [NSTimer timerWithTimeInterval:5 target:CLDPrankClock.class selector:@selector(scream:) userInfo:nil repeats:YES];
        scream.tolerance = 1;
        [NSRunLoop.mainRunLoop addTimer:scream forMode:NSRunLoopCommonModes];
    });
}
