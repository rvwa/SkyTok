// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// 2.1.108 (owner: «сделай для мода бейдж под чёлкой/островком, который под каждый телефон подстраивается и на скринах виден, а
// так вообще не виден: облачко и надпись SkyTok, Sky голубым, Tok белым, шрифтом Google Sans»): a black plate the shape of the
// phone's cut-out, just inside it, with the cloud and «SkyTok». The cut-out hides it on the phone itself; screenshots and
// screen recordings, which do not have the cut-out, show it.
//
// Where: from the top safe-area inset in portrait — 54 pt and more is a Dynamic Island (126 × 37 pt, its top 48 pt above the
// inset's end: 11 pt on 59, 14 pt on 62), 44–53 is a notch (the plate stays inside the narrowest one, iPhone 13/14's).
// Below 44 (a home button) or in landscape there is no cut-out over the screen's middle and no plate. «brand.islandBadge».
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDSettings.h"
#import "CLDRes.h"
#import "CLDLogger.h"

BOOL CLDModDisabled(void);
UIFont *CLDNickFont(NSString *fid, CGFloat size);

@interface CLDIslandWindow : UIWindow @end
@implementation CLDIslandWindow
- (UIView *)hitTest:(__unused CGPoint)p withEvent:(__unused UIEvent *)e { return nil; }   // never takes a touch
@end

static CLDIslandWindow *gWin;
static UIView *gPlate;
static UIImageView *gCloud;
static UILabel *gWord;

static UIColor *CLDSkyBlue(void) { return [UIColor colorWithRed:111 / 255.0 green:159 / 255.0 blue:244 / 255.0 alpha:1]; }   // the cloud's own blue

// The brand cloud (cld_splash_logo_cloud, put in the app at repack) cut to its drawing; SF Symbols' cloud if it is missing.
static UIImage *CLDCloudPic(void) {
    static UIImage *pic;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        UIImage *im = CLDResImage(@"cld_splash_logo_cloud");
        CGImageRef cg = im.CGImage;
        if (cg) {
            // the drawing spans 166…587 × 241…512 of the 753 px square (@3x)
            CGFloat k = CGImageGetWidth(cg) / 753.0;
            CGImageRef cut = CGImageCreateWithImageInRect(cg, CGRectMake(166 * k, 241 * k, 421 * k, 271 * k));
            if (cut) { pic = [UIImage imageWithCGImage:cut scale:im.scale orientation:UIImageOrientationUp]; CGImageRelease(cut); }
        }
        if (!pic) pic = [[UIImage systemImageNamed:@"cloud.fill"] imageWithTintColor:CLDSkyBlue() renderingMode:UIImageRenderingModeAlwaysOriginal];
    });
    return pic;
}

// 2.1.121 (owner 10.12: «подстраивай бейджик под островком под тему тик тока, а ещё его должно быть видно только на
// скриншотах, даже если приложение сворачивать, его не должно быть видно»): on TikTok's light theme the plate is white and
// «Tok» black; the plate goes away the moment the app stops being active (the app switcher's picture has no cut-out over it)
// and comes back when it is active again. TikTok's theme is read from its own window; a quiet view in that window tells
// when it changes.
static BOOL gLightTheme;
static void CLDIslandLayout(void);
@interface CLDIslandProbe : UIView @end
@implementation CLDIslandProbe
- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    if (previous.userInterfaceStyle != self.traitCollection.userInterfaceStyle)
        dispatch_async(dispatch_get_main_queue(), ^{ @try { CLDIslandLayout(); } @catch (__unused NSException *e) {} });
}
@end
static NSAttributedString *CLDWord(CGFloat size) {
    UIFont *f = CLDNickFont(@"googlesans", size);
    if (f) {
        UIFontDescriptor *bold = [f.fontDescriptor fontDescriptorWithSymbolicTraits:UIFontDescriptorTraitBold];
        f = bold ? [UIFont fontWithDescriptor:bold size:size] : f;
    }
    if (!f) f = [UIFont systemFontOfSize:size weight:UIFontWeightBold];   // until Google Sans is downloaded
    NSMutableAttributedString *t = [[NSMutableAttributedString alloc] initWithString:@"Sky" attributes:@{ NSFontAttributeName: f, NSForegroundColorAttributeName: CLDSkyBlue() }];
    [t appendAttributedString:[[NSAttributedString alloc] initWithString:@"Tok" attributes:@{ NSFontAttributeName: f, NSForegroundColorAttributeName: gLightTheme ? UIColor.blackColor : UIColor.whiteColor }]];
    return t;
}

static UIWindowScene *CLDActiveScene(void) {
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes)
        if ([s isKindOfClass:UIWindowScene.class] && s.activationState == UISceneActivationStateForegroundActive) return (UIWindowScene *)s;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) if ([s isKindOfClass:UIWindowScene.class]) return (UIWindowScene *)s;
    return nil;
}

static void CLDIslandLayout(void) {
    BOOL on = ![CLDSettings.shared objectForKey:@"brand.islandBadge"] || [CLDSettings.shared boolForKey:@"brand.islandBadge"];
    UIWindowScene *scene = CLDActiveScene();
    UIWindow *main = nil;
    for (UIWindow *w in scene.windows) if (w != gWin && !w.hidden && w.bounds.size.height > 300) { main = w; break; }
    CGFloat top = main.safeAreaInsets.top, W = scene.screen.bounds.size.width;
    BOOL portrait = UIInterfaceOrientationIsPortrait(scene.interfaceOrientation);
    BOOL active = UIApplication.sharedApplication.applicationState == UIApplicationStateActive;
    if (!on || !active || !scene || !main || !portrait || top < 44 || W < 300) { gWin.hidden = YES; return; }
    static __weak UIView *probe;
    if (!probe || probe.window != main) {
        CLDIslandProbe *pr = [[CLDIslandProbe alloc] initWithFrame:CGRectZero];
        pr.userInteractionEnabled = NO;
        pr.alpha = 0;
        [main addSubview:pr];
        probe = pr;
    }
    gLightTheme = main.traitCollection.userInterfaceStyle == UIUserInterfaceStyleLight;
    BOOL island = top >= 54;
    CGSize plate = island ? CGSizeMake(122, 34) : CGSizeMake(112, 24);
    CGFloat y = island ? top - 48 + 1.5 : 3;
    CGRect f = CGRectMake(round((W - plate.width) / 2.0), y, plate.width, plate.height);
    if (!gWin) {
        gWin = [[CLDIslandWindow alloc] initWithWindowScene:scene];
        gWin.windowLevel = UIWindowLevelStatusBar + 50;
        gWin.backgroundColor = UIColor.clearColor;
        gWin.userInteractionEnabled = NO;
        gPlate = [UIView new];
        gPlate.backgroundColor = UIColor.blackColor;
        gPlate.layer.cornerCurve = kCACornerCurveContinuous;
        gCloud = [[UIImageView alloc] initWithImage:CLDCloudPic()];
        gCloud.contentMode = UIViewContentModeScaleAspectFit;
        gWord = [UILabel new];
        [gPlate addSubview:gCloud];
        [gPlate addSubview:gWord];
        [gWin addSubview:gPlate];
        CLDLog(@"island badge: %@, top inset %.0f", island ? @"Dynamic Island" : @"notch", top);
    }
    if (gWin.windowScene != scene) gWin.windowScene = scene;
    if (!CGRectEqualToRect(gWin.frame, f)) gWin.frame = f;
    gPlate.frame = gWin.bounds;
    gPlate.backgroundColor = gLightTheme ? UIColor.whiteColor : UIColor.blackColor;
    gPlate.layer.cornerRadius = plate.height / 2.0;
    CGFloat fs = island ? 15 : 13, ch = island ? 13 : 11;
    gWord.attributedText = CLDWord(fs);
    [gWord sizeToFit];
    CGFloat cw = ch * 421.0 / 271.0, gap = 4;
    CGFloat total = cw + gap + gWord.bounds.size.width, x = round((plate.width - total) / 2.0);
    gCloud.frame = CGRectMake(x, round((plate.height - ch) / 2.0), cw, ch);
    gWord.frame = CGRectMake(x + cw + gap, round((plate.height - gWord.bounds.size.height) / 2.0), gWord.bounds.size.width, gWord.bounds.size.height);
    gWin.hidden = NO;
}

%ctor {
    if (CLDModDisabled()) return;
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    void (^soon)(NSNotification *) = ^(__unused NSNotification *n) {
        dispatch_async(dispatch_get_main_queue(), ^{ @try { CLDIslandLayout(); } @catch (__unused NSException *e) {} });
    };
    [nc addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:nil usingBlock:soon];
    for (NSString *away in @[UIApplicationWillResignActiveNotification, UIApplicationDidEnterBackgroundNotification])   // 2.1.121: at once
        [nc addObserverForName:away object:nil queue:nil usingBlock:^(__unused NSNotification *n) { gWin.hidden = YES; }];
    [nc addObserverForName:UIDeviceOrientationDidChangeNotification object:nil queue:nil usingBlock:soon];
    [nc addObserverForName:@"CLDSocialChanged" object:nil queue:nil usingBlock:soon];        // Google Sans has come
    [nc addObserverForName:CLDSettingsDidChangeNotification object:nil queue:nil usingBlock:soon];
}
