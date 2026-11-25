// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// «смехуятинка🤝🤣🥶» (2.1.19, owner): two jokes.
//
// «Лаги» (fun.lags): «бешеные лаги, которые работают только в разделе рекомендации». While the For You feed is on
// screen, the main thread is held still for 0.1–0.7 s at random moments, about once a second. Nowhere else: not in
// other feeds, profiles, chats or the mod's menu. Which feed TikTok shows is read from its feed container
// (AWEFeedContainerViewController: the current tab's name / channel; failing that, the brightest title of its top
// tabs). The first answers go to the log, so a log tells what TikTok reported.
//
// «Скримеры» (fun.screamer): at a random moment (how often: «редко» 15–40 min, «иногда» 4–12 min, «часто» 40–150 s)
// a picture jumps over the whole screen with a loud sound, shaking. The konata and its sound by default, your own
// photo or sound if picked. A tap or 2.5 s closes it. «Показать сейчас» in the menu is the preview.
// Neither runs while the keyboard is up, nor in Low Power Mode, nor while TikTok is in the background.
#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDSettings.h"
#import "CLDLogger.h"
#import "CLDFiles.h"
#import "CLDLoc.h"
#import "CLDPickerHost.h"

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

static BOOL CLDOnForYou(void) {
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

static void CLDLagTick(void) {
    if (![CLDSettings.shared boolForKey:@"fun.lags"] || gKeyboard) return;
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    if (arc4random_uniform(100) >= 30) return;   // ~ once a second at 3 checks a second
    if (!CLDOnForYou()) return;
    useconds_t us = 100000 + arc4random_uniform(600000);
    usleep(us);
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
    iv.contentMode = iu ? UIViewContentModeScaleAspectFill : UIViewContentModeScaleAspectFit;
    iv.clipsToBounds = YES;
    [vc.view addSubview:iv];
    [vc.view addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:CLDScreamTarget.class action:@selector(tap)]];
    w.rootViewController = vc;
    w.hidden = NO;
    gScreamWindow = w;
    // it jumps at you: from small to past the screen, then shakes
    iv.transform = CGAffineTransformMakeScale(0.2, 0.2);
    [UIView animateWithDuration:0.12 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
        iv.transform = CGAffineTransformMakeScale(1.15, 1.15);
    } completion:nil];
    CAKeyframeAnimation *shake = [CAKeyframeAnimation animationWithKeyPath:@"transform.translation"];
    NSMutableArray *pts = [NSMutableArray array];
    for (int i = 0; i < 24; i++) {
        CGFloat a = 22 * (1 - i / 24.0);
        [pts addObject:[NSValue valueWithCGPoint:CGPointMake(((int)arc4random_uniform(2) * 2 - 1) * a, ((int)arc4random_uniform(2) * 2 - 1) * a)]];
    }
    [pts addObject:[NSValue valueWithCGPoint:CGPointZero]];
    shake.values = pts;
    shake.duration = 1.2;
    shake.beginTime = CACurrentMediaTime() + 0.1;
    [iv.layer addAnimation:shake forKey:@"cld.shake"];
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
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (gScreamWindow == w) CLDScreamClose();
    });
}

static NSTimeInterval CLDScreamGap(void) {
    NSInteger often = [CLDSettings.shared integerForKey:@"screamer.often"];
    double lo = often == 2 ? 40 : often == 1 ? 240 : 900, hi = often == 2 ? 150 : often == 1 ? 720 : 2400;
    return lo + (hi - lo) * (arc4random_uniform(10000) / 10000.0);
}

static void CLDScreamTick(void) {
    if (![CLDSettings.shared boolForKey:@"fun.screamer"]) { gNextScream = 0; return; }
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive || gKeyboard || NSProcessInfo.processInfo.lowPowerModeEnabled) return;
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (!gNextScream) { gNextScream = now + CLDScreamGap(); return; }
    if (now < gNextScream) return;
    gNextScream = now + CLDScreamGap();
    CLDScreamerShowNow();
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
+ (void)scream:(__unused NSTimer *)t { @try { CLDScreamTick(); } @catch (__unused NSException *e) {} }
@end

%ctor {
    if (CLDModDisabled()) return;
    %init;
    dispatch_async(dispatch_get_main_queue(), ^{
        NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
        [nc addObserverForName:UIKeyboardWillShowNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) { gKeyboard = YES; }];
        [nc addObserverForName:UIKeyboardWillHideNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) { gKeyboard = NO; }];
        NSTimer *lag = [NSTimer timerWithTimeInterval:0.33 target:CLDPrankClock.class selector:@selector(lag:) userInfo:nil repeats:YES];
        [NSRunLoop.mainRunLoop addTimer:lag forMode:NSRunLoopCommonModes];
        NSTimer *scream = [NSTimer timerWithTimeInterval:5 target:CLDPrankClock.class selector:@selector(scream:) userInfo:nil repeats:YES];
        scream.tolerance = 1;
        [NSRunLoop.mainRunLoop addTimer:scream forMode:NSRunLoopCommonModes];
    });
}
