// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// «Конаты» (feature.konata, owner 0.34; photos 5 / 6, «пример анимки.mp4»).
//
// While a video is on screen (feed or a video page; not under comments, share sheets or the
// mod menu) three konatas of different sizes hop left and right along an animated, slightly
// transparent accent-coloured wave just above the tab bar — each with its own speed, hop
// height and run length. Tap one: a sound (konata.volume; own sound up to 4 s), a «мур» bubble
// and hearts. Hold and drag one anywhere; let go and it falls back down (thrown with the
// finger's speed), bounces, and goes on hopping.
//
// The stage is a full-window view whose hit test only answers for the konatas, so every other
// touch goes to TikTok. Physics run on a display link only while the stage is shown. Video
// screens are found through TikTok's own views (TTKFeedInteractionRootView, the bottom progress
// bar) as they enter a window — no view-tree scans.
#import "CLDPicture.h"
#import "CLDRate.h"
#import <UIKit/UIKit.h>
#import "CLDFiles.h"
#import "CLDLoc.h"
#import <AVFoundation/AVFoundation.h>
#import <Photos/Photos.h>
#import <PhotosUI/PhotosUI.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <objc/runtime.h>
#import "CLDKonata.h"
#import "CLDKonataAssets.h"
#import "CLDSettings.h"
#import "CLDTheme.h"
#import "CLDLogger.h"
#import "CLDPickerHost.h"
#import "CLDSheet.h"
#import "CLDRowView.h"
#import "CLDPanel.h"
#import "CLDM3Foot.h"
#import "CLDHostTheme.h"
#import "CLDMenuFont.h"

static BOOL CLDKonataOn(void) { return [CLDSettings.shared boolForKey:@"feature.konata"]; }

// «Ещё о конатах»: how many (konata.count, 1–10; 2.1.48, owner: «повысь лимит конат до 10») and where they walk (konata.offset, pt below
// the default line; negative = higher).
static NSInteger CLDKonataCount(void) {
    id v = [CLDSettings.shared objectForKey:@"konata.count"];
    return [v respondsToSelector:@selector(integerValue)] ? MIN(10, MAX(1, [v integerValue])) : 3;
}
// konata.touch: 0 everything, 1 tap only, 2 drag only, 3 hands off (touches pass through).
static NSInteger CLDKonataTouch(void) {
    id v = [CLDSettings.shared objectForKey:@"konata.touch"];
    return [v respondsToSelector:@selector(integerValue)] ? MIN(3, MAX(0, [v integerValue])) : 0;
}
// konata.size: a scale for all of them (owner 0.42: «размер ползунком»), 0.6 … 1.8.
static CGFloat CLDKonataSize(void) {
    id v = [CLDSettings.shared objectForKey:@"konata.size"];
    return [v respondsToSelector:@selector(doubleValue)] ? MIN(1.8, MAX(0.6, [v doubleValue])) : 1.0;
}
// 0.69 (owner): the wave's colour — konata.waveColor «#RRGGBB», empty = the accent. A plain
// CoreGraphics colour on a «cld.» layer: the accent tint leaves both alone (a red wave stays red).
static NSString *CLDKonataWaveHex(void) {
    id v = [CLDSettings.shared objectForKey:@"konata.waveColor"];
    return [v isKindOfClass:NSString.class] && [v length] == 7 && [v hasPrefix:@"#"] ? v : nil;
}
static void CLDKonataPaintWave(CAShapeLayer *w, CGFloat alpha) {
    NSString *hex = CLDKonataWaveHex();
    if (!hex) { w.strokeColor = [CLDTheme.shared.accentBright colorWithAlphaComponent:alpha].CGColor; return; }
    unsigned v = 0;
    [[NSScanner scannerWithString:[hex substringFromIndex:1]] scanHexInt:&v];
    CGFloat comps[4] = { ((v >> 16) & 0xFF) / 255.0, ((v >> 8) & 0xFF) / 255.0, (v & 0xFF) / 255.0, MIN(1, alpha + 0.15) };
    CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
    CGColorRef c = CGColorCreate(sp, comps);
    w.strokeColor = c;
    CGColorRelease(c);
    CGColorSpaceRelease(sp);
}
// Height of the wave at x: crests of different heights (0.69, owner: «каждая волна может чуть выше,
// ниже другой быть»), repeating every 4 wavelengths so the endless slide stays seamless.
// 2.1.48 (owner: «добавь конатам чуть желе-физики, чтобы они плющились при ударе об стены»)
@class CLDKonataView;
static CGFloat CLDKonataWaveY(CGFloat x, CGFloat lambda, CGFloat A) {
    CGFloat L = lambda * 4;
    // 0.70 (owner: «более динамичная, больше волны, но не переборщи»): crests 0.3–1.7 × A.
    // 0.75 (owner: «волны больше, но чуть разных размеров, а сами волны выше»): crests 0.3–1.8 × A of a
    // taller A, and each wave a little wider or narrower (±20 %) — the phase wobbles once per 4-wave
    // pattern and still gains exactly 4 turns over it, so the endless slide stays seamless.
    // 0.76 (owner: «верни, чтобы волны были просто волны, всегда на одном уровне, только волна на
    // несколько пикселей больше/меньше»): one plain sine at a fixed level; each crest only ±1.5 pt.
    // 2.1.54 (owner: «волны для конат — менее частые взлёты, всё плавно, как на фото»): the crests barely differ (±0.4 pt)
    CGFloat amp = A;   // 2.1.58: every crest the same, as on the owner's video 2
    (void)L;
    return amp * sin(x / lambda * 2 * M_PI);
}

// 2.1.89 (owner: «волну для питомцев, тоже из маргита возьми, анимацию, форму»): the reference's ground — a sine 150 pt
// long and 7 pt high, a 3 pt line in the accent at 40 %, running to the right at 1.2 rad/s; the konatas stand on it and
// ride it up and down (their ground is the wave under their feet, worked out from the same clock as the layer's slide).
static const CGFloat kKWaveLambda = 150, kKWaveA = 7;
static const double kKWavePeriod = 2 * M_PI / 1.2;   // one wavelength's slide
static CFTimeInterval gKWaveT0 = 0;
static BOOL gKWaveShown = NO;
static CGFloat CLDKonataWaveAt(CGFloat x, CFTimeInterval now) {
    if (!gKWaveShown || gKWaveT0 <= 0) return 0;
    double f = fmod((now - gKWaveT0) / kKWavePeriod, 1.0);
    CGFloat pos = -kKWaveLambda + kKWaveLambda * f;
    return kKWaveA * sin((x - pos) / kKWaveLambda * 2 * M_PI);
}

static CGFloat CLDKonataOffset(void) {
    id v = [CLDSettings.shared objectForKey:@"konata.offset"];
    return [v respondsToSelector:@selector(doubleValue)] ? MIN(40, MAX(-220, [v doubleValue])) : 0;
}

extern BOOL CLDZeroGFloating(void);
extern CGPoint CLDZeroGPull(void);

#pragma mark - TikTok's video screens

static NSHashTable<UIView *> *gVideoViews, *gBars;
static __weak UIView *gTabBar;

static void CLDNote(NSHashTable * __strong *table, UIView *v) {
    if (!*table) *table = [NSHashTable weakObjectsHashTable];
    [*table addObject:v];
}

%hook TTKFeedInteractionRootView
- (void)didMoveToWindow {
    %orig;
    if (((UIView *)self).window) CLDNote(&gVideoViews, (UIView *)self);
}
%end

%hook AWEFeedPlayerBottomProgressBar
- (void)didMoveToWindow {
    %orig;
    if (((UIView *)self).window) CLDNote(&gBars, (UIView *)self);
}
%end

%hook TTKTabBar
- (void)didMoveToWindow {
    %orig;
    if (((UIView *)self).window) gTabBar = (UIView *)self;
}
%end

// 24.12 (Saved 337801: «когда зажимаешь экран для х2 видео, конат не видно»): while a video is held at ×2 TikTok lays a view of
// its own over the whole window, tab bar included (the rounded frame and the «pull down to lock» bar at the foot, right where
// the konatas walk). They stand in the screen under it since 19.12; for as long as that view is up they go over it.
static __weak UIView *gSpeedView;
static void CLDKonataLookNow(void);
static void CLDSpeedViewMoved(UIView *v) {
    if (v.window) gSpeedView = v; else if (gSpeedView == v) gSpeedView = nil; else return;
    dispatch_async(dispatch_get_main_queue(), ^{ CLDKonataLookNow(); });
}
%hook _TtC24TikTokLongVideoSwiftImpl29LongPressSpeedUpIndicatorView
- (void)didMoveToWindow {
    %orig;
    CLDSpeedViewMoved((UIView *)self);
}
%end
%hook _TtC21TikTokSocialImplSwift35Story2LongPressSpeedUpIndicatorView
- (void)didMoveToWindow {
    %orig;
    CLDSpeedViewMoved((UIView *)self);
}
%end

static BOOL CLDShows(UIView *v) {
    for (UIView *a = v; a; a = a.superview) if (a.hidden || a.alpha < 0.01) return NO;
    return v.window != nil;
}

// 23.12 (owner: «конаты иногда мелькают»): TikTok's own window, always the same one. It was whichever window was key: an alert,
// a toast or a player that took the keys for a moment pulled the konatas into itself and gave them back later.
static UIWindow *CLDKonataWindow(void) {
    static __weak UIWindow *known;
    UIWindow *w = gTabBar.window;
    if (!w && [UIApplication.sharedApplication.delegate respondsToSelector:@selector(window)]) w = UIApplication.sharedApplication.delegate.window;
    if (!w || !w.rootViewController) w = known;
    if (!w) {
        for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
            if (![s isKindOfClass:UIWindowScene.class]) continue;
            for (UIWindow *o in ((UIWindowScene *)s).windows)
                if (!w && !o.hidden && o.windowLevel == UIWindowLevelNormal && o.rootViewController && ![NSStringFromClass(o.class) hasPrefix:@"CLD"]) w = o;
        }
    }
    known = w;
    return w.hidden ? nil : w;
}

// A video is the main thing on screen and nothing (comments, share, the mod menu) is presented
// over it. Returns the view whose frame tells where the video ends, or nil.
static UIView *CLDActiveVideo(UIWindow *key) {
    if (!key) return nil;
    UIViewController *top = key.rootViewController;
    while (top.presentedViewController && !top.presentedViewController.isBeingDismissed) top = top.presentedViewController;
    CGRect screen = key.bounds;
    CGPoint mid = CGPointMake(CGRectGetMidX(screen), CGRectGetMidY(screen));
    for (UIView *v in gVideoViews.allObjects) {
        if (v.window != key || !CLDShows(v)) continue;
        if (!CGRectContainsPoint([v convertRect:v.bounds toView:nil], mid)) continue;
        if (top.view && ![v isDescendantOfView:top.view]) continue;
        return v;
    }
    for (UIView *b in gBars.allObjects) {
        if (b.window != key || !CLDShows(b)) continue;
        CGRect r = [b convertRect:b.bounds toView:nil];
        if (CGRectGetMinY(r) < screen.size.height * 0.5 || CGRectGetMinX(r) < -1 || CGRectGetMaxX(r) > screen.size.width + 1) continue;
        if (top.view && ![b isDescendantOfView:top.view]) continue;
        return b;
    }
    return nil;
}

// Typing: the konatas step aside while the keyboard is up (owner 0.42: «везде, только при
// печатанье скрываются»).
static BOOL gKeyboardUp = NO;
static CFTimeInterval gKeyboardDownAt = 0;   // one field handing over to another says «hidden» and «shown» in a row
static BOOL CLDKonataTyping(void) { return gKeyboardUp || CACurrentMediaTime() - gKeyboardDownAt < 0.3; }

// Where the konatas stand: the tab bar's top edge (a little into it, photo 6), else the bottom of
// the video (video pages have no tab bar, the comment field sits there).
static CGFloat CLDGround(UIWindow *key, __unused UIView *video) {
    // 0.61 (owner: «в разных разделах у конат меняется уровень»): ONE line on every screen — the
    // standard tab bar top + 20 pt, from the window and its safe area only. Neither TikTok's
    // bar (floating / see-through / hidden per tab) nor a video page's frame moves it any more.
    // 19.12, 2.1.168 (owner: «1в1 по сурсам»): the reference's line, 18 pt above the bottom inset
    CGFloat H = key.bounds.size.height;
    return H - key.safeAreaInsets.bottom - 18;
}

#pragma mark - files: picture and sound

static NSURL *CLDKonataDir(void) {
    return CLDFilesDir(@"konata");
}

// 2.1.69 (security audit, BUG #6 / NEW-5): a path from settings (an imported file can set any) is used only while it stays
// inside the mod's konata folder; anything that climbs out names nothing.
static NSURL *CLDKonataInside(NSString *rel) {
    if (![rel isKindOfClass:NSString.class] || !rel.length || [rel hasPrefix:@"/"] || [rel hasPrefix:@"~"] || [rel containsString:@".."]) return nil;
    NSURL *u = [CLDKonataDir() URLByAppendingPathComponent:rel];
    NSString *root = CLDKonataDir().URLByStandardizingPath.URLByResolvingSymlinksInPath.path;
    NSString *full = u.URLByStandardizingPath.URLByResolvingSymlinksInPath.path;
    return root.length && [full hasPrefix:[root stringByAppendingString:@"/"]] ? u : nil;
}

static NSURL *CLDKonataFile(NSString *key) {
    NSString *name = [CLDSettings.shared objectForKey:key];
    if (![name isKindOfClass:NSString.class] || !name.length) return nil;
    // 2.1.69 (security audit, BUG #6): a name from an imported settings file could climb out of the mod's folder
    // («../../»): only a path that stays inside it is read.
    if ([name hasPrefix:@"/"] || [name hasPrefix:@"~"] || [name containsString:@".."]) return nil;
    NSURL *u = [CLDKonataDir() URLByAppendingPathComponent:name];
    NSString *root = CLDKonataDir().URLByStandardizingPath.URLByResolvingSymlinksInPath.path;
    NSString *full = u.URLByStandardizingPath.URLByResolvingSymlinksInPath.path;
    if (!root.length || ![full hasPrefix:[root stringByAppendingString:@"/"]]) return nil;
    return [NSFileManager.defaultManager fileExistsAtPath:full] ? u : nil;
}

BOOL CLDKonataHasCustomSound(void) { return CLDKonataFile(@"konata.sound") != nil; }
BOOL CLDKonataHasCustomImage(void) { return CLDKonataFile(@"konata.image") != nil; }

// 2.1.48 (owner: «при нажатии на чуть-чуть времени становится другая фотка, а потом обычная, как будто анимированно»):
// konata/tap.png, shown for a moment on a tap.
static UIImage *gTapImage;
static BOOL gTapLooked;
static UIImage *CLDKonataTapImage(void) {
    if (gTapLooked) return gTapImage;
    gTapLooked = YES;
    NSURL *u = CLDKonataFile(@"konata.tapImage");
    gTapImage = u ? CLDPictureFile(u.path, 1200) : nil;
    return gTapImage;
}
static UIImage *gImage;
static UIImage *CLDKonataImage(void) {
    if (gImage) return gImage;
    NSURL *u = CLDKonataFile(@"konata.image");
    UIImage *img = u ? CLDPictureFile(u.path, 1200) : nil;
    if (!img) img = [UIImage imageWithData:[NSData dataWithBytesNoCopy:(void *)konata_png length:konata_png_len freeWhenDone:NO] scale:3];
    gImage = img;
    return img;
}

UIImage *CLDKonataPicture(void) { return CLDKonataImage(); }   // 15.12: the menu's «Конаты» tile

// 2.1.48 (owner: «добавь изменение эффектов при нажатии на своё png, по умолчанию обычные красные сердечки; также шанс
// выпадения фраз при нажатии»): konata.effect = a picture of one's own that flies up instead of the hearts
// (konata/effect.png), konata.phraseChance = how often a tap brings a phrase (0–100 %, 100 by default).
static UIImage *gEffect;
static BOOL gEffectLooked;
static UIImage *CLDKonataEffect(void) {
    if (gEffectLooked) return gEffect;
    gEffectLooked = YES;
    NSURL *u = CLDKonataFile(@"konata.effect");
    gEffect = u ? CLDPictureFile(u.path, 400) : nil;
    return gEffect;
}
static NSInteger CLDKonataPhraseChance(void) {
    id v = [CLDSettings.shared objectForKey:@"konata.phraseChance"];
    return [v respondsToSelector:@selector(integerValue)] ? MAX(0, MIN(100, [v integerValue])) : 100;
}

static NSData *CLDKonataSound(void) {
    NSURL *u = CLDKonataFile(@"konata.sound");
    NSData *d = u ? [NSData dataWithContentsOfURL:u] : nil;
    return d ?: [NSData dataWithBytesNoCopy:(void *)konata_mp3 length:konata_mp3_len freeWhenDone:NO];
}

// 2.1.19: the built-in picture and sound, for the screamers (CLDPranks.x).
UIImage *CLDKonataBuiltinImage(void) { return [UIImage imageWithData:[NSData dataWithBytesNoCopy:(void *)konata_png length:konata_png_len freeWhenDone:NO] scale:3]; }
NSData *CLDKonataBuiltinSound(void) { return [NSData dataWithBytesNoCopy:(void *)konata_mp3 length:konata_mp3_len freeWhenDone:NO]; }

static float CLDKonataVolume(void) {
    id v = [CLDSettings.shared objectForKey:@"konata.volume"];
    return [v respondsToSelector:@selector(floatValue)] ? MIN(1, MAX(0, [v floatValue])) : 0.8f;
}

static NSMutableArray<AVAudioPlayer *> *gPlayers;

void CLDKonataPlaySound(void) {
    float vol = CLDKonataVolume();
    if (vol <= 0.001) return;
    NSError *err = nil;
    AVAudioPlayer *p = [[AVAudioPlayer alloc] initWithData:CLDKonataSound() error:&err];
    if (!p) { CLDLog(@"konata: sound not playable (%@)", err.localizedDescription); return; }
    p.volume = vol;
    [p prepareToPlay];
    [p play];
    if (!gPlayers) gPlayers = [NSMutableArray array];
    [gPlayers addObject:p];
    if (gPlayers.count > 6) [gPlayers removeObjectAtIndex:0];
    __weak AVAudioPlayer *wp = p;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((p.duration + 0.5) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        AVAudioPlayer *sp = wp;
        if (sp) [gPlayers removeObject:sp];
    });
}

// 2.1.47 (owner: «в зависимости от их размера сделай звук при нажатии выше/ниже»): a tap plays the sound faster and
// higher for a small konata, slower and lower for a big one (a varispeed, the way a smaller voice sounds). The sound is
// decoded once; the audio engine runs only while a sound plays and stops two seconds after the last one.
static AVAudioEngine *gKEngine;
static AVAudioPCMBuffer *gKBuffer;
static NSString *gKBufferKey;
static NSInteger gKLive;
static NSURL *CLDKonataSoundURL(void) {
    NSURL *u = CLDKonataFile(@"konata.sound");
    if (u) return u;
    NSURL *b = [CLDKonataDir() URLByAppendingPathComponent:@"builtin.mp3"];
    if (![NSFileManager.defaultManager fileExistsAtPath:b.path])
        [[NSData dataWithBytesNoCopy:(void *)konata_mp3 length:konata_mp3_len freeWhenDone:NO] writeToURL:b atomically:YES];
    return [NSFileManager.defaultManager fileExistsAtPath:b.path] ? b : nil;
}
static AVAudioPCMBuffer *CLDKonataBuffer(void) {
    NSURL *u = CLDKonataSoundURL();
    if (!u) return nil;
    NSDate *m = [[NSFileManager.defaultManager attributesOfItemAtPath:u.path error:nil] fileModificationDate];
    NSString *key = [NSString stringWithFormat:@"%@|%f", u.path, m.timeIntervalSince1970];
    if (gKBuffer && [gKBufferKey isEqualToString:key]) return gKBuffer;
    NSError *err = nil;
    AVAudioFile *f = [[AVAudioFile alloc] initForReading:u error:&err];
    if (!f || f.length <= 0 || f.length > (AVAudioFramePosition)(f.processingFormat.sampleRate * 8)) return nil;
    AVAudioPCMBuffer *b = [[AVAudioPCMBuffer alloc] initWithPCMFormat:f.processingFormat frameCapacity:(AVAudioFrameCount)f.length];
    if (!b || ![f readIntoBuffer:b error:&err]) { CLDLog(@"konata: sound not decoded (%@)", err.localizedDescription); return nil; }
    gKBuffer = b;
    gKBufferKey = key;
    return b;
}
static void CLDKonataEngineRest(void) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (gKLive <= 0 && gKEngine.isRunning) [gKEngine stop];
    });
}
static BOOL CLDKonataPlayPitched(float vol, float rate) {
    AVAudioPCMBuffer *buf = CLDKonataBuffer();
    if (!buf) return NO;
    if (!gKEngine) gKEngine = [AVAudioEngine new];
    AVAudioEngine *eng = gKEngine;
    AVAudioPlayerNode *pn = [AVAudioPlayerNode new];
    AVAudioUnitVarispeed *vs = [AVAudioUnitVarispeed new];
    vs.rate = rate;
    @try {
        [eng attachNode:pn];
        [eng attachNode:vs];
        [eng connect:pn to:vs format:buf.format];
        [eng connect:vs to:eng.mainMixerNode format:buf.format];
        if (!eng.isRunning) {
            NSError *err = nil;
            [eng prepare];
            if (![eng startAndReturnError:&err]) {
                CLDLog(@"konata: audio engine did not start (%@)", err.localizedDescription);
                [eng detachNode:pn]; [eng detachNode:vs];
                return NO;
            }
        }
    } @catch (NSException *e) {
        CLDLog(@"konata: audio engine %@", e.reason);
        return NO;
    }
    pn.volume = vol;
    gKLive++;
    [pn scheduleBuffer:buf atTime:nil options:0 completionCallbackType:AVAudioPlayerNodeCompletionDataPlayedBack
     completionHandler:^(__unused AVAudioPlayerNodeCompletionCallbackType t) {
        dispatch_async(dispatch_get_main_queue(), ^{
            @try { [pn stop]; [eng detachNode:pn]; [eng detachNode:vs]; } @catch (__unused NSException *e) {}
            gKLive = MAX(0, gKLive - 1);
            if (!gKLive) CLDKonataEngineRest();
        });
    }];
    [pn play];
    return YES;
}
// The tap's sound for a konata `side` points tall: 62 pt (the middle one) is the sound as recorded.
static void CLDKonataPlaySoundFor(CGFloat side) {
    float vol = CLDKonataVolume();
    if (vol <= 0.001) return;
    // 2.1.48 (owner: «сделай им голос ниже, как было, а то слишком высокий»): never above the recording; big ones lower
    float rate = (float)MIN(1.0, MAX(0.6, 62.0 / MAX(1.0, side)));
    // 2.1.48 (owner: «сделай, что можно разные вариации звука при нажатии ставить»): konata.soundVary, each tap a little
    // lower or higher than the last (never above the recording)
    if ([CLDSettings.shared integerForKey:@"konata.soundVary"] == 1) rate *= 0.78 + 0.22 * (arc4random_uniform(1000) / 1000.0);
    if (fabsf(rate - 1) < 0.02 || !CLDKonataPlayPitched(vol, rate)) CLDKonataPlaySound();
}

#pragma mark - konata view

typedef NS_ENUM(NSInteger, CLDKState) { CLDKIdle, CLDKHop, CLDKDrag, CLDKFall, CLDKFloat };

// 19.12, 2.1.168 (owner: «1в1 по сурсам маргита волну … ты её должен скопировать прям»; «сделай конатам те же фразы, эффекты
// при взаимодействии, и вообще сделай, что они так же делают, как в маргите, там салют иногда»): the walkers are the
// reference's runway now, move for move. Three of 54 / 42 / 34 pt run at 70 / 104 / 58 pt/s along the wave, bobbing as they
// run; now and then a hop (one in seven a big one, a quarter of them spinning), a rest or a turn. Every 10–25 s a scene:
// two meet for a hug or a kiss with hearts, three jump in rolling waves and end in fireworks, or one crouches and leaps
// up spinning twice. A tap pets one the old way (20.12: a phrase, hearts, pink cheeks, a small hop), two taps feed it (a fish
// falls, it hops to catch it: «ням!»), holding strokes it («мур», hearts), a drag picks it up («!») and a
// flick throws it («уиии!»): it flies, bounces, lands in a puff of dust and laughs. The mod's own extras stay: the sound
// and the picture on a tap, the user's phrases, the user's effect picture for the hearts, zero-g.
@interface CLDKonataView : UIImageView
@property (nonatomic) CGFloat h, speed, x, phase, air, airDur, airH, rest, tx, lean, sx, sy, lifted, sceneRot;
@property (nonatomic) NSInteger dir;
@property (nonatomic) BOOL spin, busy, still, held, flying, floating;
@property (nonatomic) CGFloat fy, vx, vy, angle, turn;
@property (nonatomic) CGFloat blush, laugh, full;
// 23.12 (support chat 3927: «если взять две конаты одновременно, то одна из них зависнет»): the finger on it. One place for
// all of them lost the first konata as soon as a second finger took another; each keeps its own now.
@property (nonatomic) BOOL pressed, dragged, stroked;
@property (nonatomic) CGFloat downX, downY, lastX, lastY, velX, velY, nextHeart;
@property (nonatomic) CFTimeInterval downAt, lastAt;
@property (nonatomic, copy) NSString *say;
@property (nonatomic) CGFloat sayLeft;
@property (nonatomic, strong) UILabel *bubble;
@property (nonatomic, strong) CALayer *cheeks;
- (BOOL)loose;      // held, thrown or floating: off the ground
- (CGFloat)aspect;  // the picture's width / height
- (CGFloat)w;
@end
@implementation CLDKonataView
- (BOOL)loose { return self.held || self.flying || self.floating; }
- (CGFloat)aspect {
    CGSize s = self.image.size;
    return s.width > 1 && s.height > 1 ? s.width / s.height : 1;
}
- (CGFloat)w { return self.h * [self aspect]; }
@end

// A heart, a spark, a crumb or a puff of dust: a layer moved by the director every frame.
@interface CLDKPart : NSObject
@property (nonatomic) CGFloat x, y, vx, vy, life, max, size;
@property (nonatomic) BOOL heart;
@property (nonatomic, strong) CALayer *layer;
@end
@implementation CLDKPart @end
// A fish falling to the konata that was fed.
@interface CLDKTreat : NSObject
@property (nonatomic) CGFloat x, y, vy, turn;
@property (nonatomic, weak) CLDKonataView *to;
@property (nonatomic, strong) CALayer *layer;
@end
@implementation CLDKTreat @end
// A scene: 0 hug / kiss, 1 salute, 2 leap.
@interface CLDKScene : NSObject
@property (nonatomic) NSInteger kind, phase;
@property (nonatomic) BOOL kiss, fired;
@property (nonatomic) CGFloat t, hold, nextHeart, total, peak;
@property (nonatomic, strong) NSArray<CLDKonataView *> *cats;
@end
@implementation CLDKScene @end

static void CLDKonataLookNow(void);
@interface CLDKonataStage : UIView
@property (nonatomic, strong) NSArray<CLDKonataView *> *konatas;
@property (nonatomic, strong) CAShapeLayer *wave;
@property (nonatomic) CGFloat ground;
@property (nonatomic) CGFloat scale;   // konata.size it was built with
@end

// The middle of a konata as drawn, set by the director every frame (for the hit test).
static const void *kKCentreKey = &kKCentreKey;
static BOOL CLDKIsSlider(UIView *v) {
    if ([v isKindOfClass:UISlider.class]) return YES;
    NSString *n = NSStringFromClass(v.class);
    return [n rangeOfString:@"slider" options:NSCaseInsensitiveSearch].length > 0 || [n rangeOfString:@"progress" options:NSCaseInsensitiveSearch].length > 0;
}
@implementation CLDKonataStage
// Their screen was taken off the window with them on it: found a new one at once, not at the next look.
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (!self.window && self.superview) dispatch_async(dispatch_get_main_queue(), ^{ CLDKonataLookNow(); });
}
// Only the konatas take touches; everything else falls through to TikTok. 22.12 (owner: «увеличи конатам хитбокс как раньше»):
// the konatas of 19.12 are smaller (54 / 42 / 34 pt, they were 52–72) and never stand long, so each answers within the box
// of the old biggest one, 10 pt round it, and of two under the finger the nearer one answers.
- (UIView *)hitTest:(CGPoint)p withEvent:(UIEvent *)e {
    if (self.hidden || self.alpha < 0.05 || CLDKonataTouch() == 3) return nil;
    CLDKonataView *found = nil;
    CGFloat best = CGFLOAT_MAX, old = 72 * CLDKonataSize();
    for (CLDKonataView *k in self.konatas) {
        NSValue *c = objc_getAssociatedObject(k, kKCentreKey);
        if (!c) continue;
        CGPoint m = c.CGPointValue;
        CGFloat dx = fabs(p.x - m.x), dy = fabs(p.y - m.y);
        if (dx > MAX([k w], old) / 2 + 10 || dy > MAX(k.h, old) / 2 + 10) continue;
        BOOL body = dx <= [k w] / 2 && dy <= k.h / 2;
        CGFloat d = hypot(dx, dy) - (body ? 1000 + k.h : 0);   // on a body: that one, the biggest is drawn on top
        if (d < best) { found = k; best = d; }
    }
    if (!found) return nil;
    // 2.1.68 (server reports: taps on the tab bar and the login buttons landed on a konata standing over them): a
    // konata over a button of TikTok's lets the tap through to the button. The video's progress line is a control the whole
    // screen wide, right where they walk: it is not a button and took most of their taps.
    UIView *sup = self.superview;
    NSUInteger me = [sup.subviews indexOfObject:self];
    for (NSInteger i = (NSInteger)me - 1; sup && me != NSNotFound && i >= 0; i--) {
        UIView *s = sup.subviews[i];
        UIView *under = [s hitTest:[self convertPoint:p toView:s] withEvent:e];
        if (!under) continue;
        for (UIView *v = under; v && v != sup; v = v.superview)
            if ([v isKindOfClass:UIControl.class] && ((UIControl *)v).enabled && v.bounds.size.height < 120 && !CLDKIsSlider(v)) return nil;
        break;
    }
    return found;
}
@end

static CGFloat CLDRand(CGFloat a, CGFloat b) { return a + (b - a) * (arc4random_uniform(10001) / 10000.0); }
static CGFloat CLDKSmooth(CGFloat v) { CGFloat k = MAX(0, MIN(1, v)); return k * k * (3 - 2 * k); }
static CGColorRef CLDKColor(uint32_t argb) {
    CGFloat c[4] = { ((argb >> 16) & 0xFF) / 255.0, ((argb >> 8) & 0xFF) / 255.0, (argb & 0xFF) / 255.0, ((argb >> 24) & 0xFF) / 255.0 };
    CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
    CGColorRef col = CGColorCreate(sp, c);
    CGColorSpaceRelease(sp);
    return (CGColorRef)CFAutorelease(col);
}
// The reference's heart, a unit high, and its fish, a unit long (nose to the right).
static CGPathRef CLDKHeartPath(void) {
    static CGPathRef p;
    if (!p) {
        CGMutablePathRef m = CGPathCreateMutable();
        CGPathMoveToPoint(m, NULL, 0, 0.9);
        CGPathAddCurveToPoint(m, NULL, -1.5, -0.2, -0.7, -1.3, 0, -0.45);
        CGPathAddCurveToPoint(m, NULL, 0.7, -1.3, 1.5, -0.2, 0, 0.9);
        CGPathCloseSubpath(m);
        p = m;
    }
    return p;
}
static CGPathRef CLDKFishPath(void) {
    static CGPathRef p;
    if (!p) {
        CGMutablePathRef m = CGPathCreateMutable();
        CGPathMoveToPoint(m, NULL, 0.5, 0);
        CGPathAddCurveToPoint(m, NULL, 0.3, -0.32, -0.2, -0.3, -0.28, 0);
        CGPathAddLineToPoint(m, NULL, -0.5, -0.22);
        CGPathAddLineToPoint(m, NULL, -0.45, 0);
        CGPathAddLineToPoint(m, NULL, -0.5, 0.22);
        CGPathAddLineToPoint(m, NULL, -0.28, 0);
        CGPathAddCurveToPoint(m, NULL, -0.2, 0.3, 0.3, 0.32, 0.5, 0);
        CGPathCloseSubpath(m);
        p = m;
    }
    return p;
}
static NSString *CLDKWord(NSString *ru) { return CLDL(ru); }
static NSArray<NSString *> *CLDKonataPhrases(void);

#pragma mark - director

@interface CLDKonataDirector : NSObject
@property (nonatomic, strong) CLDKonataStage *stage;
@property (nonatomic, strong) CADisplayLink *link;
@property (nonatomic, strong) NSTimer *watch;
@property (nonatomic) CFTimeInterval last;
@property (nonatomic) BOOL shown, placed, floating;
@property (nonatomic) CGFloat waveWidth;
@property (nonatomic) CFTimeInterval lastVideo;   // last moment a video was under the konatas
@property (nonatomic, weak) UIViewController *hostVC;   // whose screen they stand on
@property (nonatomic, strong) NSMutableArray<CLDKPart *> *parts;
@property (nonatomic, strong) NSMutableArray<CLDKTreat *> *treats;
@property (nonatomic, strong) CLDKScene *scene;
@property (nonatomic) CGFloat nextScene;
// the finger
@property (nonatomic, weak) CLDKonataView *lastTapped;
@property (nonatomic) CFTimeInterval lastTapAt;
@property (nonatomic) NSInteger taps;
@end

@implementation CLDKonataDirector

+ (instancetype)shared {
    static CLDKonataDirector *d;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ d = [CLDKonataDirector new]; d.parts = [NSMutableArray array]; d.treats = [NSMutableArray array]; d.nextScene = 7; });
    return d;
}

- (void)refresh {
    if (CLDKonataOn()) {
        if (!self.watch) {
            self.watch = [NSTimer scheduledTimerWithTimeInterval:0.6 target:self selector:@selector(look) userInfo:nil repeats:YES];
            self.watch.tolerance = 0.2;   // 0.38: a lazier look is plenty (and lets iOS batch wake-ups)
            CLDLog(@"konata: on");
        }
        [self paintWave];
        if (self.stage && ((NSInteger)self.stage.konatas.count != CLDKonataCount() || fabs(self.stage.scale - CLDKonataSize()) > 0.01)) {
            // A new number of konatas: the stage is built again on the next look.
            [self show:NO];
            [self.stage removeFromSuperview];
            self.stage = nil;
            self.placed = NO;
            self.waveWidth = 0;
        }
    } else if (self.watch) {
        [self.watch invalidate];
        self.watch = nil;
        [self show:NO];
        [self.stage removeFromSuperview];
        self.stage = nil;
        self.placed = NO;
        CLDLog(@"konata: off");
    }
}

- (void)paintWave {
    CAShapeLayer *w = self.stage.wave;
    if (!w) return;
    CLDKonataPaintWave(w, 0.4);   // 2.1.89: the reference's 40 %
}

// The wave: one sine a wavelength longer than the screen, slid left by a wavelength forever.
- (void)buildWave:(CGFloat)width {
    CAShapeLayer *w = self.stage.wave;
    if (!w || fabs(width - self.waveWidth) < 0.5) return;
    self.waveWidth = width;
    // 0.69: crests of different heights, slid by their whole 4-wave pattern, and the whole wave
    // slowly breathing taller and flatter — livelier, same cost (one path, two animations).
    // 2.1.52 (owner: «волна для конат должна быть прям 1 в 1 как на фото 2, такая толстая»): the photo's line, measured on
    // it: a crest every ~36 pt, ~3.5 pt high, ~3 pt thick, round ends
    const CGFloat lambda = kKWaveLambda, A = kKWaveA, L = lambda, H = A * 1.6;   // 2.1.89: the reference's wave
    UIBezierPath *p = [UIBezierPath bezierPath];
    [p moveToPoint:CGPointMake(0, H)];
    for (CGFloat x = 0; x <= width + L; x += 2) [p addLineToPoint:CGPointMake(x, H + CLDKonataWaveY(x, lambda, A))];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    w.bounds = CGRectMake(0, 0, width + L, H * 2);
    w.anchorPoint = CGPointMake(0, 0.5);
    w.path = p.CGPath;
    [w removeAnimationForKey:@"cld.flow"];
    [w removeAnimationForKey:@"cld.breath"];
    w.position = CGPointMake(0, self.stage.ground);
    CABasicAnimation *flow = [CABasicAnimation animationWithKeyPath:@"position.x"];
    flow.fromValue = @(-L);   // 2.1.89: to the right, one wavelength per 2π / 1.2 s (the reference)
    flow.toValue = @0;
    flow.duration = kKWavePeriod;
    gKWaveT0 = CACurrentMediaTime();
    flow.beginTime = [w convertTime:gKWaveT0 fromLayer:nil];
    flow.repeatCount = HUGE_VALF;
    flow.removedOnCompletion = NO;
    CLDCapRate(flow, 60);
    [w addAnimation:flow forKey:@"cld.flow"];
    CABasicAnimation *breath = [CABasicAnimation animationWithKeyPath:@"transform.scale.y"];
    breath.fromValue = @0.75;   // 0.75: never as flat as before
    breath.toValue = @1.3;
    breath.duration = 2.8;
    breath.autoreverses = YES;
    breath.repeatCount = HUGE_VALF;
    breath.removedOnCompletion = NO;
    breath.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    (void)breath;   // 0.76: no breathing — the wave keeps one level (owner)
    [CATransaction commit];
    [self paintWave];
}


- (CLDKonataStage *)makeStage {
    CLDKonataStage *st = [CLDKonataStage new];
    st.alpha = 0;
    st.layer.zPosition = 900;
    CAShapeLayer *w = [CAShapeLayer layer];
    w.name = @"cld.wave";
    w.fillColor = UIColor.clearColor.CGColor;
    w.lineWidth = 3;   // the reference's 3 pt, round ends
    w.lineCap = kCALineCapRound;
    w.lineJoin = kCALineJoinRound;
    [st.layer addSublayer:w];
    st.wave = w;
    // the reference's three: 54 pt quick one way, 42 pt quickest the other, 34 pt slow; past three the same again,
    // a little smaller or bigger
    const CGFloat hs[3] = {54, 42, 34}, speeds[3] = {70, 104, 58};
    const NSInteger dirs[3] = {1, -1, 1};
    NSMutableArray *ks = [NSMutableArray array];
    NSInteger n = CLDKonataCount();
    CGFloat sc = CLDKonataSize();
    for (int i = 0; i < n; i++) {
        CLDKonataView *k = [[CLDKonataView alloc] initWithImage:CLDKonataImage()];
        k.contentMode = UIViewContentModeScaleToFill;
        k.userInteractionEnabled = YES;
        int j = i % 3;
        CGFloat vary = i < 3 ? 1 : (i % 2 ? 0.9 : 1.1);
        k.h = hs[j] * sc * vary; k.speed = speeds[j] * vary; k.dir = i < 3 ? dirs[j] : (i % 2 ? -1 : 1);
        k.phase = CLDRand(0, 1); k.air = -1; k.sx = 1; k.sy = 1;
        k.layer.anchorPoint = CGPointMake(0.5, 0.5);
        k.layer.zPosition = 10 + k.h / 10;   // smaller ones behind, the biggest on top (the reference's draw order)
        CALayer *cheeks = [CALayer layer];
        cheeks.name = @"cld.blush";
        for (int c = 0; c < 2; c++) {
            CALayer *o = [CALayer layer];
            o.backgroundColor = CLDKColor(0xFFFF6F91);
            [cheeks addSublayer:o];
        }
        cheeks.opacity = 0;
        [k.layer addSublayer:cheeks];
        k.cheeks = cheeks;
        UILongPressGestureRecognizer *press = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(press:)];
        press.minimumPressDuration = 0;
        press.allowableMovement = CGFLOAT_MAX;
        [k addGestureRecognizer:press];
        [st addSubview:k];
        [ks addObject:k];
    }
    st.konatas = ks;
    st.scale = sc;
    return st;
}

// 19.12 (owner's photo, Saved 332288: the konatas walked over «Вручную» / «Закрыть» of the verification sheet): the stage lay on
// the key window over everything. The reference puts its walkers into each TikTok screen's own window (the activity's decor)
// and skips its own screens; dialogs and sheets are windows above it, so they cover the walkers. Here the stage goes into the
// top TikTok screen that fills the window (the root one or a full-screen one presented over it); a sheet, an alert or a mod
// screen presented above stays over the konatas.
// 23.12: a screen still sliding in is not taken yet (they jumped onto it and slid along), one sliding out is left at once.
static UIView *CLDKonataHost(UIWindow *key, UIViewController **who) {
    UIViewController *vc = key.rootViewController, *host = vc;
    while (vc.presentedViewController) {
        vc = vc.presentedViewController;
        if (vc.isBeingDismissed || !vc.isViewLoaded || !vc.view.window) break;
        if (vc.isBeingPresented && host.isViewLoaded && host.view.window) break;
        CGRect f = [vc.view convertRect:vc.view.bounds toView:nil];
        BOOL full = fabs(f.size.width - key.bounds.size.width) < 1 && fabs(f.size.height - key.bounds.size.height) < 1
                 && fabs(f.origin.x) < 1 && fabs(f.origin.y) < 1;
        if ([NSStringFromClass(vc.class) hasPrefix:@"CLD"] || !full) break;
        host = vc;
    }
    if (who) *who = host;
    UIView *v = host.isViewLoaded ? host.view : nil;
    UIView *fast = gSpeedView;
    if (v && fast.window == key && ![fast isDescendantOfView:v]) {
        static int told;
        if (told++ < 3) CLDLog(@"konata: over TikTok's ×2 view (it lies in %@)", NSStringFromClass(fast.superview.class));
        return key;
    }
    if (!v || v.window != key || [v isKindOfClass:UIScrollView.class]) return key;
    CGRect f = [v convertRect:v.bounds toView:nil];
    if (fabs(f.origin.x) > 1 || fabs(f.origin.y) > 1 || fabs(f.size.width - key.bounds.size.width) > 1 || fabs(f.size.height - key.bounds.size.height) > 1) return key;
    return v;
}

- (void)look {
    if (!CLDKonataOn()) return;
    // in the background they only stop; a notification or Control Center pulled over the app changes nothing
    if (UIApplication.sharedApplication.applicationState == UIApplicationStateBackground) {
        [self.link invalidate];
        self.link = nil;
        self.shown = NO;
        return;
    }
    UIWindow *key = CLDKonataWindow();
    // Everywhere since 0.42 (was: only over a video); never while typing.
    UIView *video = CLDActiveVideo(key);
    extern BOOL CLDSystemSheetUp(void);
    if (!key || CLDKonataTyping() || CLDSystemSheetUp()) {
        [self show:NO];
        if (CLDSystemSheetUp()) self.stage.hidden = YES;   // 0.68: not even an invisible layer over Files
        return;
    }
    if (!self.stage) self.stage = [self makeStage];
    CLDKonataStage *st = self.stage;
    st.hidden = NO;
    UIViewController *who = nil;
    UIView *host = CLDKonataHost(key, &who);
    self.hostVC = who;
    if (st.superview != host) {
        BOOL seen = st.window && self.shown;   // moved while on the screen: nothing to see. Their old screen went away: they come softly
        [UIView performWithoutAnimation:^{ [host addSubview:st]; }];
        if (!seen && self.shown) {
            [st.layer removeAnimationForKey:@"opacity"];
            st.alpha = 0;
            [UIView animateWithDuration:0.25 animations:^{ st.alpha = 1; }];
        }
    }
    if (!CGRectEqualToRect(st.frame, host.bounds)) st.frame = host.bounds;
    if (host.subviews.lastObject != st) [host bringSubviewToFront:st];
    CGFloat H = key.bounds.size.height;
    CGFloat ground = MIN(H - 6, MAX(H * 0.35, CLDGround(key, video) + CLDKonataOffset()));
    if (fabs(ground - st.ground) > 0.5) {
        st.ground = ground;
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        st.wave.position = CGPointMake(st.wave.position.x, ground);
        [CATransaction commit];
    }
    [self buildWave:st.bounds.size.width];
    // The wave rides under a video. Video detection can blink for a frame while the feed scrolls,
    // so keep the wave through a short grace window instead of flashing it off (owner 0.54: «иногда
    // пропадает волна»). Also re-arm the endless flow animation if iOS stripped it (e.g. after the
    // app returned from the background) so the wave never freezes or vanishes.
    // 0.55 (owner): konatas on screen = the wave under them, on every tab (it vanished in the
    // inbox and friends, where no video is under the konatas).
    CFTimeInterval tnow = CACurrentMediaTime();
    if (video) self.lastVideo = tnow;
    // 2.1.48 (owner: «добавь возможность убрать волну у конат»): konata.wave, on by default
    id wv = [CLDSettings.shared objectForKey:@"konata.wave"];
    BOOL wantWave = !wv || [wv boolValue];
    st.wave.hidden = !wantWave;
    gKWaveShown = wantWave;
    if (wantWave && ![st.wave animationForKey:@"cld.flow"]) { self.waveWidth = 0; [self buildWave:st.bounds.size.width]; }
    if (!self.placed) {
        self.placed = YES;
        CGFloat W = st.bounds.size.width;
        NSUInteger n = st.konatas.count;
        for (NSUInteger i = 0; i < n; i++) {
            CLDKonataView *k = st.konatas[i];
            // the reference's three start at a fifth, a half and four fifths of the screen; more spread out between
            k.x = n <= 3 ? W * (0.2 + 0.3 * i) : W * (0.12 + 0.76 * i / (n - 1));
        }
        self.nextScene = 7;
        CLDLog(@"konata: shown, ground y=%.0f", ground);
    }
    [self show:YES];
}

- (void)show:(BOOL)on {
    if (self.shown == on) return;
    self.shown = on;
    if (on) {
        if (!self.link) {
            self.link = [CADisplayLink displayLinkWithTarget:self selector:@selector(step:)];
            // 0.71 (owner: «сделай анимации плавными»): up to 120 Hz on ProMotion (TikTok's Info.plist
            // already allows it), 60 elsewhere; the physics step uses the real frame time.
            if (@available(iOS 15.0, *)) self.link.preferredFrameRateRange = CAFrameRateRangeMake(60, 60, 60);   // 2.1.69 (owner: «убери нагрев»): a steady 60, never 120 (twice the work on ProMotion phones for walkers)   // 2.1.48 (owner: «у конат очень маленький фпс»): the 2.1.47 cap let the system drop them to 40
            else self.link.preferredFramesPerSecond = 60;
            [self.link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
        }
        self.last = 0;
        if (self.stage.alpha < 1) [UIView animateWithDuration:0.3 animations:^{ self.stage.alpha = 1; }];
    } else {
        [self.link invalidate];
        self.link = nil;
        [UIView animateWithDuration:0.2 animations:^{ self.stage.alpha = 0; }];
    }
}

// 0.75 (owner: «при падении конат сделай под ними как будто пыль»): a few soft puffs roll out to
// both sides along the ground and fade — more and further the harder the landing. Plain layers
// behind the konatas (named «cld.», so the accent tint leaves their colour alone), gone in 0.8 s.

#pragma mark the ground

- (CGFloat)groundY:(CGFloat)x { return self.stage.ground + CLDKonataWaveAt(x, CACurrentMediaTime()); }
- (CGFloat)slope:(CGFloat)x { return ([self groundY:x + 1] - [self groundY:x - 1]) / 2; }
- (CGFloat)lift:(CLDKonataView *)k {
    CGFloat laugh = k.laugh > 0 ? fabs(sin(k.laugh * 18)) * k.h * 0.06 : 0;
    if (k.air >= 0) {
        CGFloat u = k.air / k.airDur;
        return 4 * k.airH * u * (1 - u) + laugh;
    }
    if (k.still || k.rest > 0) return k.lifted + laugh;
    return fabs(sin(k.phase * M_PI)) * k.h * 0.12 + k.lifted + laugh;
}
- (CGFloat)centreY:(CLDKonataView *)k { return [k loose] ? k.fy : [self groundY:k.x] - [self lift:k] - k.h / 2; }

#pragma mark words, hearts, sparks, dust

- (void)say:(CLDKonataView *)k text:(NSString *)text seconds:(CGFloat)secs { k.say = text; k.sayLeft = secs; }

- (CLDKPart *)partAt:(CGFloat)x y:(CGFloat)y vx:(CGFloat)vx vy:(CGFloat)vy life:(CGFloat)life colour:(uint32_t)argb heart:(BOOL)heart size:(CGFloat)size {
    CLDKonataStage *st = self.stage;
    if (!st || self.parts.count > 160) return nil;
    CLDKPart *p = [CLDKPart new];
    p.x = x; p.y = y; p.vx = vx; p.vy = vy; p.life = life; p.max = life; p.heart = heart; p.size = size;
    CALayer *l;
    UIImage *own = heart ? CLDKonataEffect() : nil;
    if (own) {
        l = [CALayer layer];
        l.contents = (__bridge id)own.CGImage;
        l.contentsGravity = kCAGravityResizeAspect;
        l.bounds = CGRectMake(0, 0, 2, 2);
    } else if (heart) {
        CAShapeLayer *s = [CAShapeLayer layer];
        s.path = CLDKHeartPath();
        s.fillColor = CLDKColor(argb | 0xFF000000);
        l = s;
    } else {
        l = [CALayer layer];
        l.bounds = CGRectMake(0, 0, 2, 2);
        l.cornerRadius = 1;
        l.backgroundColor = CLDKColor(argb | 0xFF000000);
    }
    l.name = @"cld.konataPart";
    l.zPosition = 60;   // over the konatas and the fish
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    l.position = CGPointMake(x, y);
    l.opacity = 0;
    [st.layer addSublayer:l];
    [CATransaction commit];
    p.layer = l;
    [self.parts addObject:p];
    return p;
}
- (void)heartAtX:(CGFloat)x y:(CGFloat)y big:(BOOL)big { [self partAt:x y:y vx:0 vy:0 life:1.5 colour:0xFFFF5C8A heart:YES size:big ? 13 : 7]; }
- (void)burstAtX:(CGFloat)x y:(CGFloat)y colour:(uint32_t)c {
    for (int i = 0; i < 18; i++) {
        double a = i * 2 * M_PI / 18 + CLDRand(0, 0.3);
        CGFloat speed = CLDRand(70, 180);
        [self partAt:x y:y vx:cos(a) * speed vy:sin(a) * speed life:1.2 colour:c heart:NO size:3.2];
    }
}
- (void)dustAtX:(CGFloat)x y:(CGFloat)y {
    for (int i = 0; i < 9; i++) {
        CGFloat dir = i % 2 == 0 ? 1 : -1;
        [self partAt:x y:y vx:dir * CLDRand(20, 70) vy:-CLDRand(10, 40) life:0.6 colour:0xFFE6E0D4 heart:NO size:3];
    }
}

#pragma mark the finger

- (void)press:(UILongPressGestureRecognizer *)g {
    CLDKonataView *k = (CLDKonataView *)g.view;
    CLDKonataStage *st = self.stage;
    if (![k isKindOfClass:CLDKonataView.class] || !st) return;
    CGPoint p = [g locationInView:st];
    CFTimeInterval now = CACurrentMediaTime();
    switch (g.state) {
        case UIGestureRecognizerStateBegan: [self grab:k x:p.x y:p.y now:now]; break;
        case UIGestureRecognizerStateChanged: [self move:k x:p.x y:p.y now:now]; break;
        case UIGestureRecognizerStateEnded: [self letGo:k now:now]; break;
        default: [self drop:k]; break;
    }
}
- (void)grab:(CLDKonataView *)k x:(CGFloat)x y:(CGFloat)y now:(CFTimeInterval)now {
    if (self.scene && [self.scene.cats containsObject:k]) { [self releaseAll]; self.scene = nil; self.nextScene = 8; }
    if (k.floating) return;   // zero-g: it floats on
    k.fy = [self centreY:k];
    k.busy = YES; k.air = -1; k.rest = 0;
    k.pressed = YES; k.dragged = NO; k.stroked = NO;
    k.downX = k.lastX = x; k.downY = k.lastY = y;
    k.downAt = k.lastAt = now;
    k.velX = k.velY = 0; k.nextHeart = 0;
}
- (void)move:(CLDKonataView *)k x:(CGFloat)x y:(CGFloat)y now:(CFTimeInterval)now {
    if (!k.pressed) return;
    BOOL canDrag = CLDKonataTouch() != 1;
    if (canDrag && !k.dragged && hypot(x - k.downX, y - k.downY) > 10) {
        k.dragged = YES; k.stroked = NO;
        k.held = YES; k.flying = NO; k.angle = 0;
        [self say:k text:@"!" seconds:0.6];
        [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
    }
    if (k.dragged) {
        CGFloat dt = MAX(0.001, now - k.lastAt);
        // the speed the finger has at the end is the throw
        k.velX = k.velX * 0.5 + (x - k.lastX) / dt * 0.5;
        k.velY = k.velY * 0.5 + (y - k.lastY) / dt * 0.5;
        CGFloat W = self.stage.bounds.size.width, hw = [k w] / 2;
        k.x = MAX(hw, MIN(W - hw, x));
        k.fy = MAX(k.h / 2, MIN([self groundY:k.x] - k.h / 2, y));
    }
    k.lastX = x; k.lastY = y; k.lastAt = now;
}
- (void)letGo:(CLDKonataView *)k now:(CFTimeInterval)now {
    if (!k.pressed) return;
    k.pressed = NO;
    if (k.dragged) {
        // a flick: off it goes, spinning the way it was thrown
        CGFloat most = 2600;
        k.held = NO; k.flying = YES;
        k.vx = MAX(-most, MIN(most, k.velX));
        k.vy = MAX(-most, MIN(most, k.velY));
        k.turn = k.vx * 0.35;
        if (hypot(k.vx, k.vy) > 500) [self say:k text:CLDKWord(@"уиии!") seconds:1.1];
        return;
    }
    k.busy = NO;
    if (k.stroked) { [self say:k text:CLDKWord(@"мур") seconds:1.2]; return; }
    if (CLDKonataTouch() == 2) return;   // drag only: a tap does nothing
    // a tap: petted; two quick ones: fed; a lot of them: tickled
    BOOL twice = k == self.lastTapped && now - self.lastTapAt < 0.32;
    self.taps = k == self.lastTapped && now - self.lastTapAt < 0.6 ? self.taps + 1 : 1;
    self.lastTapped = k;
    self.lastTapAt = now;
    CLDKonataPlaySoundFor(k.h);
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleSoft] impactOccurred];
    UIImage *alt = CLDKonataTapImage();
    if (alt) {
        k.image = alt;
        __weak CLDKonataView *wk = k;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.38 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ wk.image = CLDKonataImage(); });
    }
    // 20.12 (owner, Saved 332849: «при нажатии сделай конате старые эффекты, но рыбку оставь, она должна как раньше реагировать
    // на нажатие»): two quick taps still feed it the fish; any other tap is the old pat of 2.1.167 — a phrase by its chance,
    // three hearts (or the user's picture), the pink cheeks for 1.5 s and a little hop.
    if (twice) {
        [self feed:k];
    } else {
        if ((NSInteger)arc4random_uniform(100) < CLDKonataPhraseChance()) [self bubbleOver:k];
        [self heartsOver:k];
        [self oldBlush:k];
        if (k.air < 0) { k.air = 0; k.airDur = 0.42; k.airH = 20; k.spin = NO; }
    }
}

// The pat of 2.1.167, on the runway's konata (its middle is centreY:, its height h).
- (void)bubbleOver:(CLDKonataView *)k {
    NSArray *words = CLDKonataPhrases();
    if (!words.count) return;
    UILabel *b = [UILabel new];
    b.text = words[arc4random_uniform((uint32_t)words.count)];
    b.font = [CLDTheme.shared displayFontOfSize:13 weight:UIFontWeightBold];
    b.textColor = [UIColor colorWithWhite:0.12 alpha:1];
    b.backgroundColor = UIColor.whiteColor;
    b.textAlignment = NSTextAlignmentCenter;
    b.layer.cornerRadius = 11;
    b.layer.cornerCurve = kCACornerCurveContinuous;
    b.clipsToBounds = YES;
    CGSize sz = [b sizeThatFits:CGSizeMake(200, 40)];
    b.bounds = CGRectMake(0, 0, sz.width + 18, 22);
    b.center = CGPointMake(k.x, [self centreY:k] - k.h / 2 - 16);
    b.transform = CGAffineTransformMakeScale(0.3, 0.3);
    b.alpha = 0;
    [self.stage addSubview:b];
    [UIView animateWithDuration:0.4 delay:0 usingSpringWithDamping:0.55 initialSpringVelocity:0.8 options:0
                     animations:^{ b.transform = CGAffineTransformIdentity; b.alpha = 1; } completion:nil];
    [UIView animateWithDuration:0.35 delay:1.1 options:UIViewAnimationOptionCurveEaseIn
                     animations:^{ b.alpha = 0; b.transform = CGAffineTransformMakeTranslation(0, -10); }
                     completion:^(__unused BOOL f) { [b removeFromSuperview]; }];
}
- (void)heartsOver:(CLDKonataView *)k {
    UIImage *own = CLDKonataEffect();
    CGFloat top = [self centreY:k] - k.h * 0.3;
    for (int i = 0; i < 3; i++) {
        UIView *h;
        if (own) {
            UIImageView *iv = [[UIImageView alloc] initWithImage:own];
            iv.contentMode = UIViewContentModeScaleAspectFit;
            CGFloat side = CLDRand(16, 26);
            iv.bounds = CGRectMake(0, 0, side, side);
            h = iv;
        } else {
            UILabel *l = [UILabel new];
            l.text = @"♥";
            l.font = [UIFont systemFontOfSize:CLDRand(12, 19) weight:UIFontWeightBold];
            l.textColor = [UIColor colorWithRed:1.0 green:0.42 blue:0.62 alpha:1];
            [l sizeToFit];
            h = l;
        }
        h.center = CGPointMake(k.x + CLDRand(-k.h * 0.3, k.h * 0.3), top);
        h.alpha = 0;
        [self.stage addSubview:h];
        CGFloat dx = CLDRand(-22, 22), dy = CLDRand(40, 72);
        [UIView animateWithDuration:0.2 delay:0.08 * i options:0 animations:^{ h.alpha = 1; } completion:nil];
        [UIView animateWithDuration:1.2 delay:0.08 * i options:UIViewAnimationOptionCurveEaseOut animations:^{
            h.center = CGPointMake(h.center.x + dx, h.center.y - dy);
            h.transform = CGAffineTransformMakeScale(1.2, 1.2);
        } completion:nil];
        [UIView animateWithDuration:0.45 delay:0.85 + 0.08 * i options:0 animations:^{ h.alpha = 0; }
                         completion:^(__unused BOOL f) { [h removeFromSuperview]; }];
    }
}
// 2.1.58 (owner: «при нажатии у них на время румянец чуть появляется»): two soft pink ovals on the cheeks, for 1.5 s
- (void)oldBlush:(CLDKonataView *)k {
    static const void *kBlushKey = &kBlushKey;
    CALayer *b = objc_getAssociatedObject(k, kBlushKey);
    if (!b) {
        b = [CALayer layer];
        b.name = @"cld.blush";
        for (int i = 0; i < 2; i++) {
            CAGradientLayer *c = [CAGradientLayer layer];
            c.type = kCAGradientLayerRadial;
            c.colors = @[(id)[UIColor colorWithRed:1 green:0.42 blue:0.55 alpha:0.75].CGColor, (id)[UIColor colorWithRed:1 green:0.42 blue:0.55 alpha:0].CGColor];
            c.startPoint = CGPointMake(0.5, 0.5);
            c.endPoint = CGPointMake(1, 1);
            [b addSublayer:c];
        }
        b.opacity = 0;
        [k.layer addSublayer:b];
        objc_setAssociatedObject(k, kBlushKey, b, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    CGSize s = k.bounds.size;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    b.frame = k.bounds;
    CGFloat w = s.width * 0.24, h = s.height * 0.14;
    CGPoint cs[2] = { CGPointMake(s.width * 0.28, s.height * 0.62), CGPointMake(s.width * 0.72, s.height * 0.62) };
    for (int i = 0; i < 2 && i < (int)b.sublayers.count; i++) {
        CALayer *c = b.sublayers[(NSUInteger)i];
        c.bounds = CGRectMake(0, 0, w, h);
        c.position = cs[i];
    }
    [CATransaction commit];
    CAKeyframeAnimation *a = [CAKeyframeAnimation animationWithKeyPath:@"opacity"];
    a.values = @[@0, @1, @1, @0];
    a.keyTimes = @[@0, @0.12, @0.7, @1];
    a.duration = 1.5;
    [b addAnimation:a forKey:@"cld.blush"];
}
- (void)drop:(CLDKonataView *)k {
    if (!k.pressed) return;
    k.pressed = NO;
    k.busy = NO;
    if (k.held) { k.held = NO; k.flying = YES; k.vx = 0; k.vy = 0; k.turn = 0; }
}
// A fish falls from above; the konata looks up, hops and catches it.
- (void)feed:(CLDKonataView *)k {
    CLDKonataStage *st = self.stage;
    CLDKTreat *t = [CLDKTreat new];
    t.x = k.x + k.dir * [k w] * 0.3;
    t.y = MAX(10, [self groundY:k.x] - k.h - 170);
    t.to = k;
    CAShapeLayer *fish = [CAShapeLayer layer];
    fish.name = @"cld.konataFish";
    fish.zPosition = 50;
    fish.path = CLDKFishPath();
    fish.fillColor = CLDKColor(0xFF7EB8E8);
    CAShapeLayer *eye = [CAShapeLayer layer];
    CGPathRef ep = CGPathCreateWithEllipseInRect(CGRectMake(0.28 - 0.045, -0.04 - 0.045, 0.09, 0.09), NULL);
    eye.path = ep;
    CGPathRelease(ep);
    eye.fillColor = CLDKColor(0xFF2B2B2B);
    [fish addSublayer:eye];
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    fish.position = CGPointMake(t.x, t.y);
    [st.layer addSublayer:fish];
    [CATransaction commit];
    t.layer = fish;
    [self.treats addObject:t];
    k.rest = 2.5;
}
- (void)stroke:(CLDKonataView *)k dt:(CGFloat)dt {
    if (!k.pressed || k.dragged || CLDKonataTouch() == 2) return;
    if (!k.stroked && CACurrentMediaTime() - k.downAt > 0.42) {
        k.stroked = YES;
        [self say:k text:CLDKWord(@"мур") seconds:30];
    }
    if (!k.stroked) return;
    k.blush = MIN(1, k.blush + dt * 0.8);
    k.phase += dt * 0.5;
    k.nextHeart -= dt;
    if (k.nextHeart <= 0) {
        k.nextHeart = 0.35;
        [self heartAtX:k.x + CLDRand(-0.5, 0.5) * k.h * 0.6 y:[self centreY:k] - k.h * 0.6 big:CLDRand(0, 1) < 0.3];
    }
}

#pragma mark the air

- (void)fly:(CLDKonataView *)k dt:(CGFloat)dt {
    CGFloat g = 1500, w = [k w] / 2, W = self.stage.bounds.size.width;
    k.vy += g * dt;
    k.x += k.vx * dt;
    k.fy += k.vy * dt;
    k.angle += k.turn * dt;
    k.turn *= 0.995;
    if (k.x < w) { k.x = w; k.vx = -k.vx * 0.55; k.turn = -k.turn * 0.6; }
    if (k.x > W - w) { k.x = W - w; k.vx = -k.vx * 0.55; k.turn = -k.turn * 0.6; }
    if (k.fy < k.h / 2) { k.fy = k.h / 2; k.vy = fabs(k.vy) * 0.4; }
    CGFloat floor = [self groundY:k.x] - k.h / 2;
    if (k.fy >= floor && k.vy > 0) {
        k.fy = floor;
        if (k.vy > 380) {   // a bounce, and a little dust each time
            k.vy = -k.vy * 0.38;
            k.vx *= 0.7;
            [self dustAtX:k.x y:[self groundY:k.x]];
        } else {
            k.flying = NO; k.busy = k.pressed;   // still under a finger: it waits there
            k.vx = k.vy = 0; k.angle = 0; k.air = -1; k.rest = 0.6;
            [self dustAtX:k.x y:[self groundY:k.x]];
            k.laugh = 1.6;
            k.blush = MIN(1, k.blush + 0.3);
            [self say:k text:CLDKWord(@"хи-хи") seconds:1.4];
        }
    }
}
// zero-g (Развлечения → Невесомость): it floats with the rest of the screen and falls back when it lands
- (void)floatK:(CLDKonataView *)k dt:(CGFloat)dt pull:(CGPoint)pull {
    CGFloat W = self.stage.bounds.size.width, H = self.stage.bounds.size.height, w = [k w] / 2, drag = pow(0.55, dt);
    k.vx = (k.vx + pull.x * dt) * drag;
    k.vy = (k.vy + pull.y * dt) * drag;
    k.x += k.vx * dt;
    k.fy += k.vy * dt;
    k.angle += k.turn * dt;
    if (k.x < w) { k.x = w; k.vx = fabs(k.vx) * 0.7; k.turn = -k.turn * 0.8; }
    if (k.x > W - w) { k.x = W - w; k.vx = -fabs(k.vx) * 0.7; k.turn = -k.turn * 0.8; }
    if (k.fy < k.h / 2) { k.fy = k.h / 2; k.vy = fabs(k.vy) * 0.7; }
    if (k.fy > H - k.h / 2) { k.fy = H - k.h / 2; k.vy = -fabs(k.vy) * 0.7; }
}
- (void)treatsStep:(CGFloat)dt {
    for (CLDKTreat *t in [self.treats copy]) {
        CLDKonataView *k = t.to;
        t.vy += 900 * dt;
        t.y += t.vy * dt;
        t.turn += dt * 6;
        BOOL gone = !k;
        if (k) {
            CGFloat mouth = [self centreY:k] - k.h * 0.05;
            BOOL near = ![k loose] && fabs(t.x - k.x) < [k w] * 0.6;
            if (near && k.air < 0 && t.y > mouth - k.h * 1.1) { k.air = 0; k.airDur = 0.45; k.airH = 22; k.spin = NO; }   // it hops up to meet it
            if (near && t.y >= mouth - k.h * 0.25) {   // caught
                for (int i = 0; i < 7; i++) [self partAt:t.x y:t.y vx:CLDRand(-0.5, 0.5) * 120 vy:-CLDRand(20, 80) life:0.5 colour:0xFFF2A65A heart:NO size:2.4];
                k.full = 8;
                k.blush = MIN(1, k.blush + 0.7);
                k.rest = 0.8;
                [self heartAtX:k.x y:[self centreY:k] - k.h * 0.8 big:YES];
                [self say:k text:CLDKWord(@"ням!") seconds:1.3];
                gone = YES;
            } else if (t.y > [self groundY:t.x]) {   // missed: it lies there a moment and is gone
                [self say:k text:@"?" seconds:0.9];
                k.rest = 0;
                gone = YES;
            }
        }
        if (gone) { [t.layer removeFromSuperlayer]; [self.treats removeObject:t]; continue; }
        CGFloat size = k.h * 0.42;
        t.layer.position = CGPointMake(t.x, t.y);
        t.layer.transform = CATransform3DScale(CATransform3DMakeRotation(sin(t.turn) * 25 * M_PI / 180, 0, 0, 1), size, size, 1);
    }
}

#pragma mark ordinary life: mostly jumping

- (void)jump:(CLDKonataView *)k big:(BOOL)big {
    k.air = 0;
    k.airDur = 0.6 + CLDRand(0, 0.3);
    k.airH = big ? 85 + CLDRand(0, 35) : 30 + CLDRand(0, 42);
    if (big) k.airDur += 0.25;
    k.spin = CLDRand(0, 1) < 0.25;
}
- (void)live:(CLDKonataView *)k dt:(CGFloat)dt {
    CGFloat margin = k.h, W = self.stage.bounds.size.width;
    if (k.rest > 0) {
        k.rest -= dt;
        k.phase += dt * 0.6;
        if (k.air >= 0) { k.air += dt; if (k.air >= k.airDur) k.air = -1; }
        return;
    }
    if (k.air >= 0) {
        k.air += dt;
        k.x += k.dir * k.speed * 0.9 * dt;
        if (k.air >= k.airDur) k.air = -1;
    } else {
        k.x += k.dir * k.speed * dt;
        k.phase += dt * k.speed / (k.h * 1.1);
        CGFloat roll = CLDRand(0, 1);
        if (roll < dt * 0.65) [self jump:k big:CLDRand(0, 1) < 0.15];
        else if (roll < dt * 0.69) k.rest = 1 + CLDRand(0, 1.5);
        else if (roll < dt * 0.75) k.dir = -k.dir;
    }
    if (k.x < margin) { k.x = margin; k.dir = 1; }
    else if (k.x > W - margin) { k.x = W - margin; k.dir = -1; }
}

#pragma mark scenes

- (BOOL)walk:(CLDKonataView *)k dt:(CGFloat)dt {
    CGFloat d = k.tx - k.x;
    if (fabs(d) < 3) { k.x = k.tx; k.still = YES; return YES; }
    k.still = NO;
    k.dir = d > 0 ? 1 : -1;
    k.x += k.dir * MIN(k.speed * 1.5 * dt, fabs(d));
    k.phase += dt * k.speed / (k.h * 1.1);
    return NO;
}
- (void)releaseCats:(NSArray<CLDKonataView *> *)group {
    for (CLDKonataView *k in group) { k.busy = NO; k.still = NO; k.lean = 0; k.sx = 1; k.sy = 1; k.lifted = 0; k.sceneRot = 0; }
}
- (void)releaseAll {
    for (CLDKonataView *k in self.stage.konatas) if (![k loose] && !k.pressed) [self releaseCats:@[k]];
}
- (void)startScene {
    CGFloat W = self.stage.bounds.size.width;
    NSMutableArray<CLDKonataView *> *free = [NSMutableArray array];
    for (CLDKonataView *k in self.stage.konatas) if (!k.busy && ![k loose] && k.air < 0 && k.rest <= 0) [free addObject:k];
    for (NSUInteger i = free.count; i > 1; i--) [free exchangeObjectAtIndex:i - 1 withObjectAtIndex:arc4random_uniform((uint32_t)i)];
    CLDKScene *s = nil;
    uint32_t pick = arc4random_uniform(4);
    if (pick <= 1 && free.count >= 2) {   // two meet in the middle: a hug, or a kiss with hearts
        s = [CLDKScene new];
        s.kind = 0;
        s.kiss = arc4random_uniform(2) == 1;
        CLDKonataView *a = free[0], *b = free[1];
        CLDKonataView *left = a.x <= b.x ? a : b, *right = left == a ? b : a;
        s.cats = @[left, right];
        s.total = s.kiss ? 2.1 : 2.9;
        s.nextHeart = 0.5;
        CGFloat gap = ([left w] + [right w]) * 0.5 * (s.kiss ? 0.80 : 0.70);
        CGFloat mx = W * (0.25 + CLDRand(0, 0.5));
        left.tx = mx - gap / 2; right.tx = mx + gap / 2;
        left.busy = right.busy = YES;
    } else if (pick == 2 && free.count >= 3) {   // three in a row: two rolling waves of jumps, one together, and fireworks
        s = [CLDKScene new];
        s.kind = 1;
        NSArray<CLDKonataView *> *trio = [[free subarrayWithRange:NSMakeRange(0, 3)] sortedArrayUsingComparator:^NSComparisonResult(CLDKonataView *a, CLDKonataView *b) {
            return a.x < b.x ? NSOrderedAscending : a.x > b.x ? NSOrderedDescending : NSOrderedSame;
        }];
        s.cats = trio;
        CGFloat spacing = 0;
        for (CLDKonataView *k in trio) spacing += [k w];
        spacing = spacing / trio.count * 0.95;
        CGFloat mx = W * (0.3 + CLDRand(0, 0.4));
        for (NSUInteger i = 0; i < trio.count; i++) { trio[i].tx = mx + ((CGFloat)i - 1) * spacing; trio[i].busy = YES; }
    } else if (pick == 3 && free.count >= 1) {   // one crouches, flies up spinning twice and lands in a puff of dust
        s = [CLDKScene new];
        s.kind = 2;
        CLDKonataView *k = free[0];
        s.cats = @[k];
        s.peak = MAX(k.h, MIN(250, self.stage.ground - k.h * 1.7 - 30));
        k.busy = YES; k.still = YES;
    }
    self.scene = s;
    self.nextScene = s ? 10 + CLDRand(0, 15) : 1.5;
}
// YES when the scene is over
- (BOOL)sceneStep:(CLDKScene *)s dt:(CGFloat)dt {
    if (s.kind == 0) {
        CLDKonataView *left = s.cats[0], *right = s.cats[1];
        if (s.phase == 0) {
            s.t += dt;
            BOOL l = [self walk:left dt:dt], r = [self walk:right dt:dt];
            if (l && r) { s.phase = 1; left.dir = 1; right.dir = -1; }
            else if (s.t > 10) { [self releaseCats:s.cats]; return YES; }
            return NO;
        }
        s.hold += dt;
        CGFloat ease = CLDKSmooth(s.hold / 0.45) * CLDKSmooth((s.total - s.hold) / 0.35);
        CGFloat lean = (s.kiss ? 11 : 7) * ease;
        left.lean = lean; right.lean = -lean;
        CGFloat top = MAX(left.h, right.h);
        if (s.kiss) {
            CGFloat off = left.h * 0.12 * ease;
            left.x = left.tx + off; right.x = right.tx - off;
            left.lifted = left.h * 0.05 * ease; right.lifted = right.h * 0.05 * ease;
            left.blush = MAX(left.blush, ease); right.blush = MAX(right.blush, ease);
            if (s.hold > 0.75 && s.nextHeart > 0) {
                s.nextHeart = -1;
                CGFloat mid = (left.x + right.x) / 2;
                [self heartAtX:mid y:[self groundY:mid] - top * 1.25 big:YES];
                [self heartAtX:mid - 22 y:[self groundY:mid] - top * 1.0 big:NO];
                [self heartAtX:mid + 22 y:[self groundY:mid] - top * 1.05 big:NO];
            }
        } else {
            CGFloat sq = 1 + 0.045 * ease * sin(s.hold * 8);
            left.sx = sq; left.sy = 1 / sq;
            right.sx = 1 + 0.045 * ease * sin(s.hold * 8 + 1.5); right.sy = 1 / right.sx;
            if (s.hold > s.nextHeart) {
                s.nextHeart += 0.5;
                CGFloat mid = (left.x + right.x) / 2 + CLDRand(-0.5, 0.5) * 30;
                [self heartAtX:mid y:[self groundY:mid] - top * 1.2 big:NO];
            }
        }
        if (s.hold >= s.total) {
            [self releaseCats:s.cats];
            left.dir = -1; right.dir = 1;
            return YES;
        }
        return NO;
    }
    if (s.kind == 1) {
        NSArray<CLDKonataView *> *trio = s.cats;
        if (s.phase == 0) {
            s.t += dt;
            BOOL done = YES;
            for (CLDKonataView *k in trio) done &= [self walk:k dt:dt];
            if (done) { s.phase = 1; s.t = 0; trio[0].dir = 1; trio[1].dir = 1; trio[2].dir = -1; }
            else if (s.t > 10) { [self releaseCats:trio]; return YES; }
            return NO;
        }
        s.t += dt;
        for (NSUInteger i = 0; i < trio.count; i++) {
            CGFloat lift = 0;
            for (int r = 0; r <= 1 && !lift; r++) {
                CGFloat start = r * 0.8 + i * 0.12, u = (s.t - start) / 0.62;
                if (u >= 0 && u <= 1) lift = 4 * 52 * u * (1 - u);
            }
            if (!lift) { CGFloat u = (s.t - 1.75) / 0.85; if (u >= 0 && u <= 1) lift = 4 * 100 * u * (1 - u); }
            trio[i].lifted = lift;
        }
        if (!s.fired && s.t > 1.75 + 0.425) {
            s.fired = YES;
            uint32_t acc = 0xFF000000;
            CGFloat r = 0, g = 0, b = 0, a = 1;
            if ([CLDTheme.shared.accentBright getRed:&r green:&g blue:&b alpha:&a]) acc |= ((uint32_t)lround(r * 255) << 16) | ((uint32_t)lround(g * 255) << 8) | (uint32_t)lround(b * 255);
            const uint32_t sparks[5] = {acc, 0xFFFF7EB6, 0xFFFFC857, 0xFF8B7CFF, 0xFFFFFFFF};
            for (NSUInteger i = 0; i < trio.count; i++) {
                CLDKonataView *k = trio[i];
                [self burstAtX:k.x y:[self groundY:k.x] - k.lifted - k.h * 1.6 - 18 colour:sparks[(i * 2) % 5]];
            }
        }
        if (s.t > 3.1) { [self releaseCats:trio]; return YES; }
        return NO;
    }
    CLDKonataView *k = s.cats.firstObject;
    s.t += dt;
    if (s.phase == 0) {
        CGFloat q = CLDKSmooth(s.t / 0.5);
        k.sy = 1 - 0.3 * q; k.sx = 1 / k.sy;
        if (s.t >= 0.5) { s.phase = 1; s.t = 0; }
    } else if (s.phase == 1) {
        CGFloat u = MAX(0, MIN(1, s.t / 1.8));
        k.lifted = 4 * s.peak * u * (1 - u);
        k.sceneRot = -k.dir * 720 * u;
        k.sy = 1 + 0.12 * sin(u * M_PI); k.sx = 1 / k.sy;
        if (s.t >= 1.8) { s.phase = 2; s.t = 0; k.lifted = 0; k.sceneRot = 0; [self dustAtX:k.x y:[self groundY:k.x]]; }
    } else {
        CGFloat q = CLDKSmooth(s.t / 0.4);
        k.sy = 0.7 + 0.3 * q; k.sx = 1 / k.sy;
        if (s.t >= 0.4) { [self releaseCats:@[k]]; return YES; }
    }
    return NO;
}

#pragma mark the frame

- (void)step:(CADisplayLink *)link {
    CFTimeInterval now = CACurrentMediaTime();
    CGFloat dt = self.last > 0 ? MIN(now - self.last, 0.1) : 0;
    self.last = now;
    CLDKonataStage *st = self.stage;
    if (!st) return;
    // their screen has begun to leave: they stand on the one under it before it is seen
    UIViewController *mine = self.hostVC;
    if (mine.isBeingDismissed && [st isDescendantOfView:mine.viewIfLoaded ?: st]) [self look];
    // Zero-g (Развлечения → Невесомость): the konatas float with the rest of the screen and fall back when it lands.
    BOOL zeroG = CLDZeroGFloating();
    if (zeroG != self.floating) {
        self.floating = zeroG;
        if (zeroG) { [self releaseAll]; self.scene = nil; }
        for (CLDKonataView *k in st.konatas) {
            if (k.held) continue;
            if (zeroG) {
                k.fy = [self centreY:k];
                double dir = CLDRand(0, 2 * M_PI), speed = CLDRand(250, 600);
                k.vx = cos(dir) * speed; k.vy = sin(dir) * speed; k.turn = CLDRand(-170, 170);
                k.floating = YES; k.flying = NO; k.busy = YES;
            } else if (k.floating) {
                k.floating = NO; k.flying = YES;
            }
        }
    }
    CGPoint pull = zeroG ? CLDZeroGPull() : CGPointZero;
    if (!zeroG) {
        if (self.scene) { if ([self sceneStep:self.scene dt:dt]) self.scene = nil; }
        else { self.nextScene -= dt; if (self.nextScene <= 0) [self startScene]; }
    }
    for (CLDKonataView *k in st.konatas) {
        if (k.floating) [self floatK:k dt:dt pull:pull];
        else if (k.flying) [self fly:k dt:dt];
        else if (!k.busy) [self live:k dt:dt];
        k.blush = MAX(0, k.blush - dt * 0.25);
        k.laugh = MAX(0, k.laugh - dt);
        k.full = MAX(0, k.full - dt);
        if (k.sayLeft > 0) k.sayLeft -= dt;
    }
    for (CLDKonataView *k in st.konatas) [self stroke:k dt:dt];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [self treatsStep:dt];
    // the konatas, smallest first (the biggest on top)
    NSArray *order = [st.konatas sortedArrayUsingComparator:^NSComparisonResult(CLDKonataView *a, CLDKonataView *b) {
        return a.h < b.h ? NSOrderedAscending : a.h > b.h ? NSOrderedDescending : NSOrderedSame;
    }];
    for (CLDKonataView *k in order) {
        CGFloat w = [k w];
        CGFloat breathe = sin(k.phase * 2 * M_PI * (k.rest > 0 || k.still ? 0.5 : 1));
        CGFloat plump = 1 + 0.12 * CLDKSmooth(k.full / 1.5);
        CGFloat sy = (1 + 0.05 * breathe) * k.sy, sx = k.sx / (1 + 0.05 * breathe) * plump;
        CGFloat cy, rot;
        if ([k loose]) {
            cy = k.fy;
            rot = k.held ? sin(now * 14) * 9 : k.angle;   // held, it dangles and wriggles
        } else {
            cy = [self groundY:k.x] - [self lift:k] - k.h / 2;
            rot = k.lean + k.sceneRot;
            if (!k.still) rot += atan([self slope:k.x]) * 180 / M_PI + sin(k.phase * 2 * M_PI) * 3;
            if (k.air >= 0 && k.spin) rot += -k.dir * 360 * (k.air / k.airDur);
        }
        if (k.laugh > 0) rot += sin(k.laugh * 36) * 7 * MIN(1, k.laugh);
        if (!CGSizeEqualToSize(k.bounds.size, CGSizeMake(w, k.h))) k.bounds = CGRectMake(0, 0, w, k.h);
        k.layer.position = CGPointMake(k.x, cy);
        CGAffineTransform t = CGAffineTransformMakeRotation(rot * M_PI / 180);
        k.transform = CGAffineTransformScale(t, k.dir * sx, sy);
        objc_setAssociatedObject(k, kKCentreKey, [NSValue valueWithCGPoint:CGPointMake(k.x, cy)], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        // the cheeks either side of the nose
        if (k.blush > 0.02) {
            CGFloat r = k.h * 0.055;
            k.cheeks.frame = CGRectMake(0, 0, w, k.h);
            CGPoint at[2] = { CGPointMake(w * 0.28, k.h * 0.62), CGPointMake(w * 0.72, k.h * 0.62) };
            for (int i = 0; i < 2 && i < (int)k.cheeks.sublayers.count; i++) {
                CALayer *o = k.cheeks.sublayers[(NSUInteger)i];
                o.bounds = CGRectMake(0, 0, r * 2.8, r * 2);
                o.cornerRadius = r;
                o.position = at[i];
            }
            k.cheeks.opacity = 150.0 / 255 * MIN(1, k.blush);
        } else if (k.cheeks.opacity != 0) k.cheeks.opacity = 0;
    }
    // hearts, sparks, crumbs and dust
    for (CLDKPart *p in [self.parts copy]) {
        p.life -= dt;
        if (p.life <= 0) { [p.layer removeFromSuperlayer]; [self.parts removeObject:p]; continue; }
        if (p.heart) {
            p.y -= 38 * dt;
            p.x += sin(p.life * 5) * 12 * dt;
        } else {
            p.vy += 130 * dt;
            p.x += p.vx * dt;
            p.y += p.vy * dt;
        }
        CGFloat a = MAX(0, MIN(1, p.life / (p.max * 0.45)));
        p.layer.opacity = a;
        p.layer.position = CGPointMake(p.x, p.y);
        CGFloat s = p.heart ? p.size : p.size * (0.5 + 0.5 * a);
        p.layer.transform = CATransform3DMakeScale(s, s, 1);
    }
    [CATransaction commit];
    // the words over their heads
    for (CLDKonataView *k in order) {
        if (k.sayLeft <= 0 || !k.say.length) { if (k.bubble.superview) [k.bubble removeFromSuperview]; continue; }
        UILabel *b = k.bubble;
        if (!b) {
            b = [UILabel new];
            b.font = [UIFont systemFontOfSize:12 weight:UIFontWeightBold];
            b.textColor = [UIColor colorWithRed:0x2B / 255.0 green:0x2B / 255.0 blue:0x2B / 255.0 alpha:1];
            b.backgroundColor = [UIColor colorWithWhite:1 alpha:0xF2 / 255.0];
            b.textAlignment = NSTextAlignmentCenter;
            b.clipsToBounds = YES;
            b.userInteractionEnabled = NO;
            b.layer.zPosition = 70;   // the words over everything
            k.bubble = b;
        }
        if (![b.text isEqualToString:k.say]) b.text = k.say;
        CGFloat tw = [b.text sizeWithAttributes:@{ NSFontAttributeName: b.font }].width;
        CGFloat bw = ceil(tw) + 16, bh = 22, cy = [self centreY:k] - k.h * 0.75 - 12;
        b.bounds = CGRectMake(0, 0, bw, bh);
        b.layer.cornerRadius = bh / 2;
        b.center = CGPointMake(k.x, cy);
        b.alpha = MIN(1, k.sayLeft / 0.3);
        if (b.superview != st) [st addSubview:b];
    }
}

#pragma mark reactions

// 0.84 (owner: «конатам можно менять список фраз при нажатии, но с лимитом по символам»): the
// phrases live in konata.phrases (up to 12, each up to 16 characters); empty → the reference's «мур».
static const NSUInteger kPhraseMax = 16, kPhraseCount = 12;
static NSArray<NSString *> *CLDKonataDefaultPhrases(void) { return @[CLDL(@"мур"), CLDL(@"ням!"), CLDL(@"ня~"), CLDL(@"мур-мур")]; }
static NSArray<NSString *> *CLDKonataPhrases(void) {
    id v = [CLDSettings.shared objectForKey:@"konata.phrases"];
    NSMutableArray *out = [NSMutableArray array];
    if ([v isKindOfClass:NSArray.class])
        for (id p in v) if ([p isKindOfClass:NSString.class] && [(NSString *)p length]) [out addObject:p];
    return out.count ? out : CLDKonataDefaultPhrases();
}
static NSArray<NSString *> *CLDKonataParsePhrases(NSString *text) {
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *raw in [text componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@",\n;"]]) {
        NSString *p = [raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!p.length) continue;
        if (p.length > kPhraseMax) p = [p substringToIndex:[p rangeOfComposedCharacterSequenceAtIndex:kPhraseMax - 1].location +
                                                          [p rangeOfComposedCharacterSequenceAtIndex:kPhraseMax - 1].length];
        [out addObject:p];
        if (out.count >= kPhraseCount) break;
    }
    return out;
}



- (void)reloadImages {
    gImage = nil;
    for (CLDKonataView *k in self.stage.konatas) k.image = CLDKonataImage();
}

@end

#pragma mark - menu: own sound / picture

@interface CLDKonataImporter : NSObject <UIDocumentPickerDelegate>
@property (nonatomic, copy) void (^done)(NSString *status);
@property (nonatomic, weak) UIViewController *host;
@end

static CLDKonataImporter *gImporter;   // alive while a picker is open
void CLDKonataPickSoundSystem(UIViewController *host, void (^done)(NSString *));

// 24.12 (Saved 337273: «настройки конат не открываются»): a window that had closed without leaving its place kept «busy» for
// good, and after two seconds the settings gave up without a word. Now a window that is on the screen carries the new one, and
// one that is not leaves first.
static void CLDPresentWhenFree(UIViewController *host, UIViewController *vc, int tries) {
    if (!host || vc.presentingViewController) return;
    UIViewController *busy = host.presentedViewController;
    if (!busy) { [host presentViewController:vc animated:YES completion:nil]; return; }
    if (tries < 6) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ CLDPresentWhenFree(host, vc, tries + 1); });
        return;
    }
    while (busy.presentedViewController && !busy.presentedViewController.isBeingDismissed) busy = busy.presentedViewController;
    BOOL seen = busy.viewIfLoaded.window && !busy.isBeingDismissed;
    CLDLog(@"konata: %@ held the place (%@)", NSStringFromClass(busy.class), seen ? @"on the screen" : @"not on the screen, closed");
    if (seen) { [busy presentViewController:vc animated:YES completion:nil]; return; }
    [host dismissViewControllerAnimated:NO completion:^{ [host presentViewController:vc animated:YES completion:nil]; }];
}

static void CLDRemoveFiles(NSString *prefix) {
    NSFileManager *fm = NSFileManager.defaultManager;
    for (NSString *n in [fm contentsOfDirectoryAtPath:CLDKonataDir().path error:nil] ?: @[])
        if ([n hasPrefix:prefix]) [fm removeItemAtURL:[CLDKonataDir() URLByAppendingPathComponent:n] error:nil];
}

#pragma mark - sound: trim to 4 s, or take it from a video in Photos

// Any audio (a picked file, a video's track) → konata's sound.m4a, the part in `range`.
static void CLDKonataExportSound(AVAsset *asset, CMTimeRange range, void (^done)(BOOL ok, double seconds)) {
    AVAssetExportSession *ex = [[AVAssetExportSession alloc] initWithAsset:asset presetName:AVAssetExportPresetAppleM4A];
    if (!ex) { done(NO, 0); return; }
    NSURL *tmp = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"konata-%u.m4a", arc4random()]]];
    ex.outputURL = tmp;
    ex.outputFileType = AVFileTypeAppleM4A;
    ex.timeRange = range;
    [ex exportAsynchronouslyWithCompletionHandler:^{
        BOOL ok = ex.status == AVAssetExportSessionStatusCompleted;
        if (ok) {
            NSFileManager *fm = NSFileManager.defaultManager;
            [fm createDirectoryAtURL:CLDKonataDir() withIntermediateDirectories:YES attributes:nil error:nil];
            CLDRemoveFiles(@"sound.");
            ok = [fm moveItemAtURL:tmp toURL:[CLDKonataDir() URLByAppendingPathComponent:@"sound.m4a"] error:nil];
        }
        if (!ok) CLDLog(@"konata: sound export failed %@", ex.error);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (ok) [CLDSettings.shared setObject:@"sound.m4a" forKey:@"konata.sound"];
            done(ok, CMTimeGetSeconds(range.duration));
        });
    }];
}

// «Обрезать звук» (owner 0.42): a longer sound is not refused — pick its start and length
// (≤ 4 s), listen, save.
@interface CLDKonataTrimVC : UIViewController
@property (nonatomic, strong) AVAsset *asset;
@property (nonatomic) double total;
@property (nonatomic, copy) void (^done)(NSString *status);
@end

@implementation CLDKonataTrimVC {
    UISlider *_start, *_length;
    UILabel *_info;
    AVPlayer *_player;
    BOOL _saving;
    __weak CLDPanel *_panel;
}

// 24.12: Material 3 — the same two sliders in the menu's own panel
- (void)showPanel {
    CLDTheme *t = CLDTheme.shared;
    CLDPanel *p = [[CLDPanel withTitle:CLDL(@"Обрезать звук")] subtitle:CLDL(@"Звук длиннее 4 секунд — выберите кусочек")];
    _panel = p;
    _start = CLDM3SheetSlider();
    _length = CLDM3SheetSlider();
    UIStackView *all = [UIStackView new];
    all.axis = UILayoutConstraintAxisVertical;
    for (UISlider *s in @[_start, _length]) {
        NSString *said = s == _start ? CLDL(@"Начало") : CLDL(@"Длина (до 4 с)");
        UILabel *l = [UILabel new];
        l.text = said;
        l.font = [t m3FontOfSize:14 wght:600];
        l.isAccessibilityElement = NO;   // the slider says it
        CLDWear(l, -1, CLDRoleOnSurface);
        s.accessibilityLabel = said;
        [s addTarget:self action:@selector(changed) forControlEvents:UIControlEventValueChanged];
        [all addArrangedSubview:l];
        [all addArrangedSubview:s];
        [all setCustomSpacing:8 afterView:s];
    }
    [self spans];
    _info = [UILabel new];
    _info.font = [t m3FontOfSize:16 wght:600];
    _info.textAlignment = NSTextAlignmentCenter;
    CLDWear(_info, -1, CLDRolePrimary);
    UIButton *play = [UIButton buttonWithType:UIButtonTypeSystem];
    [play setTitle:CLDL(@"Послушать") forState:UIControlStateNormal];
    CLDM3DressSmall(play, NO);
    [play addTarget:self action:@selector(listen) forControlEvents:UIControlEventTouchUpInside];
    [all addArrangedSubview:_info];
    [all setCustomSpacing:16 afterView:_info];
    [all addArrangedSubview:play];
    [self changed];
    [p view:all height:0];
    [p primary:CLDL(@"Сохранить") keepOpen:YES tap:^{ [self save]; }];   // the panel keeps this object while it is open
    [p quiet:CLDL(@"Отмена") tap:nil];
    p.onClosed = ^{ [self->_player pause]; };
    [p show];
}
- (void)spans {
    _start.minimumValue = 0;
    _start.maximumValue = MAX(0, self.total - 0.5);
    _length.minimumValue = 0.5;
    _length.maximumValue = MIN(4.0, self.total);
    _length.value = _length.maximumValue;
}

- (UILabel *)caption:(NSString *)text {
    UILabel *l = [UILabel new];
    l.text = text;
    l.font = [CLDTheme.shared bodyFontOfSize:13 weight:UIFontWeightMedium];
    l.textColor = CLDTheme.shared.textMuted;
    l.numberOfLines = 0;
    return l;
}

- (UIButton *)button:(NSString *)title filled:(BOOL)filled action:(SEL)action {
    CLDTheme *t = CLDTheme.shared;
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:title forState:UIControlStateNormal];
    [b setTitleColor:filled ? t.bg : t.textPrimary forState:UIControlStateNormal];
    b.titleLabel.font = [t bodyFontOfSize:16 weight:UIFontWeightSemibold];
    b.backgroundColor = filled ? t.accentBright : [t.textMuted colorWithAlphaComponent:0.14];
    b.layer.cornerRadius = 16;
    b.layer.cornerCurve = kCACornerCurveContinuous;
    [b.heightAnchor constraintEqualToConstant:50].active = YES;
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    CLDTheme *t = CLDTheme.shared;
    self.view.backgroundColor = t.bg;
    UILabel *title = [UILabel new];
    title.text = CLDL(@"Обрезать звук");
    title.font = [t displayFontOfSize:22 weight:UIFontWeightBold];
    title.textColor = t.textPrimary;
    _start = [UISlider new];
    _length = [UISlider new];
    [self spans];
    for (UISlider *s in @[_start, _length]) {
        s.minimumTrackTintColor = t.accentBright;
        [s addTarget:self action:@selector(changed) forControlEvents:UIControlEventValueChanged];
    }
    _info = [UILabel new];
    _info.font = [t bodyFontOfSize:15 weight:UIFontWeightSemibold];
    _info.textColor = t.textPrimary;
    _info.textAlignment = NSTextAlignmentCenter;
    UIStackView *st = [[UIStackView alloc] initWithArrangedSubviews:@[
        title, [self caption:CLDL(@"Звук длиннее 4 секунд — выберите кусочек")],
        [self caption:CLDL(@"Начало")], _start, [self caption:CLDL(@"Длина (до 4 с)")], _length, _info,
        [self button:CLDL(@"Послушать") filled:NO action:@selector(listen)],
        [self button:CLDL(@"Сохранить") filled:YES action:@selector(save)] ]];
    st.axis = UILayoutConstraintAxisVertical;
    st.spacing = 12;
    [st setCustomSpacing:20 afterView:title];
    [st setCustomSpacing:20 afterView:_info];
    st.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:st];
    [NSLayoutConstraint activateConstraints:@[
        [st.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:24],
        [st.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:20],
        [st.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-20] ]];
    [self changed];
}

- (CMTimeRange)range {
    double start = MIN(_start.value, MAX(0, self.total - _length.value));
    return CMTimeRangeMake(CMTimeMakeWithSeconds(start, 600), CMTimeMakeWithSeconds(_length.value, 600));
}

- (void)changed {
    CMTimeRange r = [self range];
    double a = CMTimeGetSeconds(r.start), b = a + CMTimeGetSeconds(r.duration);
    _info.text = [NSString stringWithFormat:CLDL(@"%.1f – %.1f с из %.1f"), a, b, self.total];
}

- (void)listen {
    CMTimeRange r = [self range];
    if (!_player) _player = [AVPlayer playerWithPlayerItem:[AVPlayerItem playerItemWithAsset:self.asset]];
    [_player pause];
    [_player seekToTime:r.start toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero];
    _player.currentItem.forwardPlaybackEndTime = CMTimeAdd(r.start, r.duration);
    [_player play];
}

- (void)save {
    if (_saving) return;
    _saving = YES;
    [_player pause];
    __weak typeof(self) ws = self;
    CLDKonataExportSound(self.asset, [self range], ^(BOOL ok, double seconds) {
        CLDKonataTrimVC *vc = ws;
        void (^d)(NSString *) = vc.done;
        void (^say)(void) = ^{ if (d) d(ok ? [NSString stringWithFormat:CLDL(@"Свой звук: %.1f с"), seconds] : CLDL(@"Не удалось сохранить звук")); };
        CLDPanel *p = vc ? vc->_panel : nil;
        if (p) [p closeThen:say];
        else [vc dismissViewControllerAnimated:YES completion:say];
    });
}
@end

// A sound to use: short enough → straight in, longer → the trim screen over `host`.
static void CLDKonataUseSound(UIViewController *host, AVAsset *asset, void (^done)(NSString *)) {
    [asset loadValuesAsynchronouslyForKeys:@[@"duration", @"tracks"] completionHandler:^{
        dispatch_async(dispatch_get_main_queue(), ^{
            double d = CMTimeGetSeconds(asset.duration);
            BOOL audio = [asset tracksWithMediaType:AVMediaTypeAudio].count > 0;
            if (!audio || !(d > 0.05)) { if (done) done(@"Не удалось прочитать этот звук"); return; }
            if (d <= 4.05) {
                CLDKonataExportSound(asset, CMTimeRangeMake(kCMTimeZero, asset.duration), ^(BOOL ok, double s) {
                    if (done) done(ok ? [NSString stringWithFormat:CLDL(@"Свой звук: %.1f с"), s] : CLDL(@"Не удалось сохранить звук"));
                });
                return;
            }
            if (!host.view.window) return;
            CLDKonataTrimVC *vc = [CLDKonataTrimVC new];
            vc.asset = asset;
            vc.total = d;
            vc.done = done;
            if (CLDTheme.shared.design == CLDDesignMaterial) { [vc showPanel]; return; }
            vc.modalPresentationStyle = UIModalPresentationPageSheet;
            CLDPresentWhenFree(host, vc, 0);
        });
    }];
}

@implementation CLDKonataImporter
- (void)finish:(NSString *)status {
    void (^d)(NSString *) = self.done;
    self.done = nil;
    gImporter = nil;
    dispatch_async(dispatch_get_main_queue(), ^{ if (d) d(status); });
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *src = urls.firstObject;
    if (!src) { [self finish:nil]; return; }
    NSError *err = nil;
    AVAudioPlayer *probe = [[AVAudioPlayer alloc] initWithContentsOfURL:src error:&err];
    if (!probe) { [self finish:CLDL(@"Не удалось прочитать этот звук")]; return; }
    NSTimeInterval d = probe.duration;
    if (d > 4.05) {
        // Longer: keep a copy (the picker's file goes away) and offer the trim screen.
        NSURL *keep = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:
                       [@"konata-src." stringByAppendingString:src.pathExtension.length ? src.pathExtension : @"m4a"]]];
        [NSFileManager.defaultManager removeItemAtURL:keep error:nil];
        if (![NSFileManager.defaultManager copyItemAtURL:src toURL:keep error:nil]) { [self finish:CLDL(@"Не удалось прочитать этот звук")]; return; }
        void (^d2)(NSString *) = self.done;
        UIViewController *host = self.host;
        self.done = nil;
        gImporter = nil;
        dispatch_async(dispatch_get_main_queue(), ^{ CLDKonataUseSound(host, [AVURLAsset URLAssetWithURL:keep options:nil], d2); });
        return;
    }
    NSFileManager *fm = NSFileManager.defaultManager;
    [fm createDirectoryAtURL:CLDKonataDir() withIntermediateDirectories:YES attributes:nil error:nil];
    CLDRemoveFiles(@"sound.");
    NSString *ext = src.pathExtension.length ? src.pathExtension.lowercaseString : @"m4a";
    NSString *name = [@"sound." stringByAppendingString:ext];
    NSURL *dst = [CLDKonataDir() URLByAppendingPathComponent:name];
    if (![fm copyItemAtURL:src toURL:dst error:&err]) { [self finish:CLDL(@"Не удалось сохранить звук")]; return; }
    [CLDSettings.shared setObject:name forKey:@"konata.sound"];
    CLDLog(@"konata: own sound %@ (%.1f s)", name, d);
    [self finish:[NSString stringWithFormat:CLDL(@"Свой звук: %.1f с"), d]];
}

- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller { [self finish:nil]; }

@end

void CLDKonataPickSoundSystem(UIViewController *host, void (^done)(NSString *));

// 0.61 (owner: «со звуком конат то же самое — выбираешь файл из проводника»): straight to the
// system Files window (the picker traces showed the app responsive; Files itself takes ~1 s).
void CLDKonataPickSound(UIViewController *host, void (^done)(NSString *)) {
    CLDKonataPickSoundSystem(host, done);
}

void CLDKonataPickSoundSystem(UIViewController *host, void (^done)(NSString *)) {
    gImporter = [CLDKonataImporter new];
    gImporter.done = done;
    gImporter.host = host;
    UIDocumentPickerViewController *p = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeAudio] asCopy:YES];
    p.delegate = gImporter;
    p.allowsMultipleSelection = NO;
    [CLDPickerHost present:p from:host];
}

@interface CLDKPhotoGrid : UICollectionViewController
@property(nonatomic,strong) PHFetchResult<PHAsset *> *photos;
@property(nonatomic) BOOL videos;                 // pick a video: its sound
@property(nonatomic,copy) void (^onImage)(UIImage *img);   // any other caller: the picked picture
@property(nonatomic,weak) UIViewController *host;
@property(nonatomic,copy) void (^done)(NSString *);
@property(nonatomic) BOOL loading;
@end

@implementation CLDKPhotoGrid
- (void)viewDidLoad {
    [super viewDidLoad];
    if (!self.title) self.title = CLDL(@"Фото конаты");
    self.collectionView.backgroundColor = UIColor.systemBackgroundColor;
    [self.collectionView registerClass:UICollectionViewCell.class forCellWithReuseIdentifier:@"photo"];
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(cancel)];
}
- (void)cancel { [self dismissViewControllerAnimated:YES completion:nil]; }
- (NSInteger)collectionView:(UICollectionView *)cv numberOfItemsInSection:(NSInteger)section { return self.photos.count; }
- (UICollectionViewCell *)collectionView:(UICollectionView *)cv cellForItemAtIndexPath:(NSIndexPath *)ip {
    UICollectionViewCell *cell = [cv dequeueReusableCellWithReuseIdentifier:@"photo" forIndexPath:ip];
    UIImageView *iv = (UIImageView *)[cell.contentView viewWithTag:71];
    if (!iv) {
        iv = [[UIImageView alloc] initWithFrame:cell.contentView.bounds];
        iv.tag = 71;
        iv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        iv.contentMode = UIViewContentModeScaleAspectFill;
        iv.clipsToBounds = YES;
        [cell.contentView addSubview:iv];
    }
    iv.image = nil;
    PHAsset *asset = self.photos[ip.item];
    cell.tag = ip.item;
    [PHImageManager.defaultManager requestImageForAsset:asset targetSize:CGSizeMake(180,180) contentMode:PHImageContentModeAspectFill options:nil resultHandler:^(UIImage *img, NSDictionary *info) {
        if (cell.tag == ip.item && img) iv.image = img;
    }];
    return cell;
}
- (void)collectionView:(UICollectionView *)cv didSelectItemAtIndexPath:(NSIndexPath *)ip {
    if (self.loading) return;
    self.loading = YES;
    if (self.videos) {
        self.title = CLDL(@"Загрузка видео…");
        PHVideoRequestOptions *vo = [PHVideoRequestOptions new];
        vo.networkAccessAllowed = YES;
        vo.deliveryMode = PHVideoRequestOptionsDeliveryModeHighQualityFormat;
        __weak typeof(self) wg = self;
        [PHImageManager.defaultManager requestAVAssetForVideo:self.photos[ip.item] options:vo resultHandler:^(AVAsset *asset, AVAudioMix *mix, NSDictionary *info) {
            dispatch_async(dispatch_get_main_queue(), ^{
                CLDKPhotoGrid *grid = wg;
                if (!grid) return;
                grid.loading = NO;
                UIViewController *host = grid.host;
                void (^d)(NSString *) = grid.done;
                [grid dismissViewControllerAnimated:YES completion:^{
                    if (asset) CLDKonataUseSound(host, asset, d);
                    else if (d) d(@"Не удалось загрузить видео");
                }];
            });
        }];
        return;
    }
    self.title = CLDL(@"Загрузка фото…");
    if (self.onImage) {
        // 0.77: the original file, so a PNG / HEIC with a transparent background stays transparent
        // (the sized request below hands back a flattened copy). Large photos are scaled to ≤ 1024 px.
        PHImageRequestOptions *o = [PHImageRequestOptions new];
        o.deliveryMode = PHImageRequestOptionsDeliveryModeHighQualityFormat;
        o.networkAccessAllowed = YES;
        o.version = PHImageRequestOptionsVersionCurrent;
        __weak typeof(self) ws0 = self;
        [PHImageManager.defaultManager requestImageDataAndOrientationForAsset:self.photos[ip.item] options:o
                                                                resultHandler:^(NSData *data, __unused NSString *uti, __unused CGImagePropertyOrientation orient, __unused NSDictionary *info) {
            UIImage *img = data ? [UIImage imageWithData:data] : nil;
            if (img && MAX(img.size.width, img.size.height) > 1024) {
                CGFloat k = 1024 / MAX(img.size.width, img.size.height);
                UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat defaultFormat];
                f.scale = 1;
                f.opaque = NO;
                img = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(img.size.width * k, img.size.height * k) format:f]
                       imageWithActions:^(__unused UIGraphicsImageRendererContext *c) { [img drawInRect:CGRectMake(0, 0, img.size.width * k, img.size.height * k)]; }];
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                CLDKPhotoGrid *grid = ws0;
                if (!grid || !grid.view.window || grid.navigationController.isBeingDismissed) return;
                grid.loading = NO;
                void (^cb)(UIImage *) = grid.onImage;
                [grid dismissViewControllerAnimated:YES completion:^{ if (img) cb(img); }];
            });
        }];
        return;
    }
    // 2.1.8 (owner: «если загружаешь картинку для конаты без фона, то она без фона и используется»): the sized request
    // gave back a flattened copy (a white / black fill behind the picture). The file's own data keeps its transparency;
    // it is scaled down to ≤ 600 px with a transparent canvas.
    PHImageRequestOptions *opts = [PHImageRequestOptions new];
    opts.deliveryMode = PHImageRequestOptionsDeliveryModeHighQualityFormat;
    opts.networkAccessAllowed = YES;
    opts.version = PHImageRequestOptionsVersionCurrent;
    __weak typeof(self) weakSelf = self;
    [PHImageManager.defaultManager requestImageDataAndOrientationForAsset:self.photos[ip.item] options:opts
                                                            resultHandler:^(NSData *data, __unused NSString *uti, __unused CGImagePropertyOrientation orient, __unused NSDictionary *info) {
        UIImage *img = data ? [UIImage imageWithData:data] : nil;
        if (img && MAX(img.size.width, img.size.height) > 600) {
            CGFloat k = 600 / MAX(img.size.width, img.size.height);
            UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat defaultFormat];
            f.scale = 1;
            f.opaque = NO;
            UIImage *src = img;
            img = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(src.size.width * k, src.size.height * k) format:f]
                   imageWithActions:^(__unused UIGraphicsImageRendererContext *c) { [src drawInRect:CGRectMake(0, 0, src.size.width * k, src.size.height * k)]; }];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            CLDKPhotoGrid *grid = weakSelf;
            if (!grid || !grid.view.window || grid.navigationController.isBeingDismissed) return;
            grid.loading = NO;
            if (grid.onImage) {
                void (^cb)(UIImage *) = grid.onImage;
                [grid dismissViewControllerAnimated:YES completion:^{ cb(img); }];
                return;
            }
            NSURL *dir = CLDKonataDir();
            NSData *png = img ? UIImagePNGRepresentation(img) : nil;
            BOOL ok = png.length && [NSFileManager.defaultManager createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:nil] &&
                [png writeToURL:[dir URLByAppendingPathComponent:@"image.png"] atomically:YES];
            if (ok) {
                [CLDSettings.shared setObject:@"image.png" forKey:@"konata.image"];
                [CLDKonataDirector.shared reloadImages];
            }
            [grid dismissViewControllerAnimated:YES completion:^{ if (grid.done) grid.done(ok ? CLDL(@"Своя картинка") : CLDL(@"Не удалось загрузить фото")); }];
        });
    }];
}
@end

static void CLDKonataPickMedia(UIViewController *host, BOOL videos, void (^done)(NSString *));
void CLDKonataPickImage(UIViewController *host, void (^done)(NSString *)) { CLDKonataPickMedia(host, NO, done); }
void CLDKonataPickVideoSound(UIViewController *host, void (^done)(NSString *)) { CLDKonataPickMedia(host, YES, done); }
static void CLDKonataPickMediaEx(UIViewController *host, BOOL videos, void (^done)(NSString *), void (^onImage)(UIImage *));
static void CLDKonataPickMedia(UIViewController *host, BOOL videos, void (^done)(NSString *)) { CLDKonataPickMediaEx(host, videos, done, nil); }
// 2.1.62 (owner: «когда хочешь поставить своё фото на частицы, просто не открывается галерея»): the own grid left quietly
// when the host already showed something or iOS had said no to the photos. A picture is now chosen with the system picker,
// which needs no permission and always opens (from the topmost screen).
@interface CLDPhotoPickBox : NSObject <PHPickerViewControllerDelegate>
@property (nonatomic, copy) void (^done)(UIImage *img);
@end
@implementation CLDPhotoPickBox
- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results {
    void (^done)(UIImage *) = self.done;
    [picker dismissViewControllerAnimated:YES completion:nil];
    NSItemProvider *ip = results.firstObject.itemProvider;
    if (!ip || ![ip canLoadObjectOfClass:UIImage.class]) { if (done) done(nil); return; }
    [ip loadObjectOfClass:UIImage.class completionHandler:^(id<NSItemProviderReading> obj, __unused NSError *e) {
        dispatch_async(dispatch_get_main_queue(), ^{ if (done) done([(NSObject *)obj isKindOfClass:UIImage.class] ? (UIImage *)obj : nil); });
    }];
}
@end
void CLDPickPhoto(UIViewController *host, void (^done)(UIImage *img)) {
    UIViewController *top = host;
    while (top.presentedViewController && !top.presentedViewController.isBeingDismissed) top = top.presentedViewController;
    if (!top.view.window) return;
    PHPickerConfiguration *cfg = [[PHPickerConfiguration alloc] init];
    cfg.filter = [PHPickerFilter imagesFilter];
    cfg.selectionLimit = 1;
    PHPickerViewController *pk = [[PHPickerViewController alloc] initWithConfiguration:cfg];
    CLDPhotoPickBox *box = [CLDPhotoPickBox new];
    box.done = done;
    pk.delegate = box;
    objc_setAssociatedObject(pk, @selector(picker:didFinishPicking:), box, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [top presentViewController:pk animated:YES completion:nil];
}
static void CLDKonataPickMediaEx(UIViewController *host, BOOL videos, void (^done)(NSString *), void (^onImage)(UIImage *)) {
    if (host.presentedViewController) return;
    [PHPhotoLibrary requestAuthorizationForAccessLevel:PHAccessLevelReadWrite handler:^(PHAuthorizationStatus status) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!host.view.window || host.presentedViewController) return;
            if (status != PHAuthorizationStatusAuthorized && status != PHAuthorizationStatusLimited) {
                if (done) done(@"Разрешите доступ к выбранным фото в настройках iOS");
                return;
            }
            PHFetchOptions *opts = [PHFetchOptions new];
            opts.sortDescriptors = @[[NSSortDescriptor sortDescriptorWithKey:@"creationDate" ascending:NO]];
            UICollectionViewFlowLayout *layout = [UICollectionViewFlowLayout new];
            CGFloat side = floor((host.view.bounds.size.width - 8) / 3);
            layout.itemSize = CGSizeMake(side, side);
            layout.minimumInteritemSpacing = layout.minimumLineSpacing = 2;
            CLDKPhotoGrid *grid = [[CLDKPhotoGrid alloc] initWithCollectionViewLayout:layout];
            grid.videos = videos;
            grid.host = host;
            grid.onImage = onImage;
            grid.title = videos ? CLDL(@"Звук из видео") : CLDL(@"Фото конаты");
            grid.photos = [PHAsset fetchAssetsWithMediaType:videos ? PHAssetMediaTypeVideo : PHAssetMediaTypeImage options:opts];
            if (!grid.photos.count) { if (done) done(videos ? CLDL(@"Нет доступных видео") : CLDL(@"Нет доступных фото")); return; }
            grid.done = done;
            [host presentViewController:[[UINavigationController alloc] initWithRootViewController:grid] animated:YES completion:nil];
        });
    }];
}
void CLDKonataResetSound(void) {
    CLDRemoveFiles(@"sound.");
    [CLDSettings.shared setObject:@"" forKey:@"konata.sound"];
}

void CLDKonataResetImage(void) {
    CLDRemoveFiles(@"image.");
    [CLDSettings.shared setObject:@"" forKey:@"konata.image"];
    [CLDKonataDirector.shared reloadImages];
}

static void CLDKonataLookNow(void) { [CLDKonataDirector.shared look]; }

void CLDKonataInit(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [CLDKonataDirector.shared refresh];
        [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(__unused NSNotification *n) { [CLDKonataDirector.shared refresh]; }];
        NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
        // only a keyboard that takes room counts: fields TikTok wakes early announce one of no height
        void (^keys)(NSNotification *) = ^(NSNotification *n) {
            CGRect f = [n.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
            BOOL up = f.size.height > 120 && CGRectGetMinY(f) < UIScreen.mainScreen.bounds.size.height - 60 && ![n.name isEqualToString:UIKeyboardWillHideNotification];
            if (up == gKeyboardUp) return;
            gKeyboardUp = up;
            if (up) { CLDKonataLookNow(); return; }
            gKeyboardDownAt = CACurrentMediaTime();
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.32 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ CLDKonataLookNow(); });
        };
        for (NSNotificationName name in @[UIKeyboardWillShowNotification, UIKeyboardWillChangeFrameNotification, UIKeyboardWillHideNotification])
            [nc addObserverForName:name object:nil queue:NSOperationQueue.mainQueue usingBlock:keys];
        [nc addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue
                    usingBlock:^(__unused NSNotification *n) { CLDKonataLookNow(); }];
    });
}

#pragma mark - «Ещё о конатах»: count and walking height

// A small mock of the bottom of the phone (video, caption, the capsule tab bar) with the wave
// and the konatas on it; drag up / down to move their line, double tap for the default.
static const CGFloat kRealH = 300;   // the preview shows the bottom 300 pt of the screen

@interface CLDKonataPreview : UIView <CLDRethemed>
@property (nonatomic) NSInteger count;
@property (nonatomic) CGFloat offset;
@property (nonatomic, copy) void (^onOffset)(CGFloat offset, BOOL done);
@end

@implementation CLDKonataPreview {
    CAGradientLayer *_bg;
    UIView *_cap1, *_cap2, *_bar;
    NSArray<UIView *> *_dots;
    CAShapeLayer *_wave;
    NSMutableArray<UIImageView *> *_ks;
    CGFloat _panStart;
}

- (UIView *)plate:(CGFloat)alpha {
    UIView *v = [UIView new];
    v.backgroundColor = [UIColor colorWithWhite:1 alpha:alpha];
    v.layer.cornerCurve = kCACornerCurveContinuous;
    [self addSubview:v];
    return v;
}

- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.layer.cornerRadius = 22;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.clipsToBounds = YES;
        _bg = [CAGradientLayer layer];
        _bg.colors = @[ (id)[UIColor colorWithRed:0.20 green:0.16 blue:0.30 alpha:1].CGColor,
                        (id)[UIColor colorWithRed:0.05 green:0.04 blue:0.08 alpha:1].CGColor ];
        [self.layer addSublayer:_bg];
        _cap1 = [self plate:0.55];
        _cap2 = [self plate:0.3];
        _dots = @[ [self plate:0.25], [self plate:0.25], [self plate:0.25] ];
        _bar = [self plate:0];
        _bar.backgroundColor = [CLDTheme.shared.accentBright colorWithAlphaComponent:0.28];
        _bar.layer.borderWidth = 1;
        _bar.layer.borderColor = [CLDTheme.shared.accentBright colorWithAlphaComponent:0.4].CGColor;
        _wave = [CAShapeLayer layer];
        _wave.name = @"cld.wave";
        _wave.fillColor = UIColor.clearColor.CGColor;
        CLDKonataPaintWave(_wave, 0.6);
        _wave.lineWidth = 2.8;
        [self.layer addSublayer:_wave];
        _ks = [NSMutableArray array];
        [self cldRetheme];
        self.isAccessibilityElement = YES;
        self.accessibilityLabel = CLDL(@"Где ходят");
        self.accessibilityTraits = UIAccessibilityTraitAdjustable;
        [self addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(pan:)]];
        UITapGestureRecognizer *dbl = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(reset)];
        dbl.numberOfTapsRequired = 2;
        [self addGestureRecognizer:dbl];
    }
    return self;
}

// 23.12: Material 3 draws the phone's foot in the colours of the pictures at the head of its pages.
- (void)cldRetheme {
    CLDTheme *t = CLDTheme.shared;
    if (t.design != CLDDesignMaterial) return;
    self.layer.cornerRadius = 24;
    _bg.colors = @[(id)[t role:CLDRolePreviewStart].CGColor, (id)[t role:CLDRolePreviewEnd].CGColor];
    UIColor *ink = [t role:CLDRoleOnContainer];
    _cap1.backgroundColor = [ink colorWithAlphaComponent:0.5];
    _cap2.backgroundColor = [ink colorWithAlphaComponent:0.28];
    for (UIView *d in _dots) d.backgroundColor = [ink colorWithAlphaComponent:0.22];
    _bar.backgroundColor = [t role:CLDRoleContainerHigh];
    _bar.layer.borderWidth = 0;
}
- (void)accessibilityIncrement { self.offset = _offset - 10; if (self.onOffset) self.onOffset(_offset, YES); }
- (void)accessibilityDecrement { self.offset = _offset + 10; if (self.onOffset) self.onOffset(_offset, YES); }
- (void)setCount:(NSInteger)count { _count = count; [self setNeedsLayout]; }
- (void)setOffset:(CGFloat)offset { _offset = MIN(40, MAX(-220, offset)); [self setNeedsLayout]; }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height, s = h / kRealH;
    CGFloat barTop = kRealH - 83;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _bg.frame = self.bounds;
    _cap1.frame = CGRectMake(14 * s, (barTop - 70) * s, w * 0.5, 9 * s);
    _cap2.frame = CGRectMake(14 * s, (barTop - 52) * s, w * 0.36, 9 * s);
    for (UIView *v in @[_cap1, _cap2]) v.layer.cornerRadius = v.bounds.size.height / 2;
    for (NSUInteger i = 0; i < _dots.count; i++) {
        _dots[i].frame = CGRectMake(w - 44 * s, (barTop - 210 + 56 * i) * s, 32 * s, 32 * s);
        _dots[i].layer.cornerRadius = 16 * s;
    }
    _bar.frame = CGRectMake(12 * s, (barTop + 5) * s, w - 24 * s, 54 * s);
    _bar.layer.cornerRadius = 27 * s;
    CGFloat ground = (barTop + 20 + _offset) * s;
    UIBezierPath *p = [UIBezierPath bezierPath];
    CGFloat A = kKWaveA, lambda = kKWaveLambda;   // the menu preview, as the real wave
    [p moveToPoint:CGPointMake(0, ground)];
    for (CGFloat x = 0; x <= w; x += 2) [p addLineToPoint:CGPointMake(x, ground + CLDKonataWaveY(x, lambda, A))];
    CLDKonataPaintWave(_wave, 0.6);
    _wave.frame = self.bounds;
    _wave.path = p.CGPath;
    [CATransaction commit];
    while ((NSInteger)_ks.count < _count) {
        UIImageView *iv = [[UIImageView alloc] initWithImage:CLDKonataImage()];
        iv.contentMode = UIViewContentModeScaleAspectFit;
        [self addSubview:iv];
        [_ks addObject:iv];
    }
    while ((NSInteger)_ks.count > _count) { [_ks.lastObject removeFromSuperview]; [_ks removeLastObject]; }
    CGFloat sides[5] = {52, 62, 72, 57, 67};
    for (NSUInteger i = 0; i < _ks.count; i++) {
        CGFloat side = sides[i % 5] * s * (_ks.count > 5 ? 0.8 : 1), x = w * (0.14 + 0.72 * (i + 0.5) / _ks.count);
        _ks[i].frame = CGRectMake(x - side / 2, ground - side, side, side);
    }
}

- (void)pan:(UIPanGestureRecognizer *)g {
    CGFloat s = self.bounds.size.height / kRealH;
    if (g.state == UIGestureRecognizerStateBegan) _panStart = _offset;
    self.offset = _panStart + [g translationInView:self].y / MAX(s, 0.1);
    BOOL done = g.state == UIGestureRecognizerStateEnded || g.state == UIGestureRecognizerStateCancelled;
    if (self.onOffset) self.onOffset(_offset, done);
}

- (void)reset {
    self.offset = 0;
    [[UISelectionFeedbackGenerator new] selectionChanged];
    if (self.onOffset) self.onOffset(0, YES);
}
@end

@interface CLDKonataSettingsController : UIViewController
@end

// 2.1.47 (owner: «добавь возможность сохранять пресеты конат (фото+звук)»): the picture and the sound in use are copied
// into a preset of their own (konata/presets/<id>/); a tap on it puts both back on, holding it offers to delete it.
static NSString * const kPresetsKey = @"konata.presets";   // [{id, name, image, sound}], paths inside the konata folder
static const NSUInteger kPresetMax = 12;
static NSArray<NSDictionary *> *CLDKonataPresets(void) {
    id v = [CLDSettings.shared objectForKey:kPresetsKey];
    NSMutableArray *out = [NSMutableArray array];
    if ([v isKindOfClass:NSArray.class]) for (id e in (NSArray *)v) if ([e isKindOfClass:NSDictionary.class] && [e[@"id"] isKindOfClass:NSString.class]) [out addObject:e];
    return out;
}
static NSString *CLDKonataCopyIn(NSString *key, NSString *dirRel, NSString *base) {
    NSURL *src = CLDKonataFile(key);
    if (!src) return @"";
    NSString *ext = src.pathExtension.length ? src.pathExtension : @"bin";
    NSString *rel = [NSString stringWithFormat:@"%@/%@.%@", dirRel, base, ext];
    NSURL *dst = [CLDKonataDir() URLByAppendingPathComponent:rel];
    [NSFileManager.defaultManager removeItemAtURL:dst error:nil];
    return [NSFileManager.defaultManager copyItemAtURL:src toURL:dst error:nil] ? rel : @"";
}
static BOOL CLDKonataPresetActive(NSDictionary *p) {
    id i = [CLDSettings.shared objectForKey:@"konata.image"], so = [CLDSettings.shared objectForKey:@"konata.sound"];
    NSString *ci = [i isKindOfClass:NSString.class] ? i : @"", *cs = [so isKindOfClass:NSString.class] ? so : @"";
    return [ci isEqualToString:p[@"image"] ?: @""] && [cs isEqualToString:p[@"sound"] ?: @""];
}

@implementation CLDKonataSettingsController {
    CLDKonataPreview *_preview;
    UILabel *_level, *_status;
    NSArray<UIButton *> *_swatches;
    UIStackView *_presetStack;
    UILabel *_chanceLabel;
}
- (void)showChance:(NSInteger)v {
    _chanceLabel.text = v >= 100 ? CLDL(@"фраза при каждом нажатии") : v <= 0 ? CLDL(@"без фраз")
                      : [NSString stringWithFormat:CLDL(@"фраза в %ld %% нажатий"), (long)v];
}
- (void)chanceMoved:(UISlider *)s { [self showChance:lround(s.value / 5) * 5]; }
- (void)chanceDone:(UISlider *)s {
    NSInteger v = lround(s.value / 5) * 5;
    s.value = v;
    [CLDSettings.shared setObject:@(v) forKey:@"konata.phraseChance"];
    [self showChance:v];
}
- (void)effectPill:(UIButton *)b {
    __weak typeof(self) ws = self;
    if (b.tag == 1) {
        CLDRemoveFiles(@"effect.");
        [CLDSettings.shared setObject:@"" forKey:@"konata.effect"];
        gEffect = nil; gEffectLooked = NO;
        [self showStatus:CLDL(@"Вернул сердечки")];
        return;
    }
    CLDKonataPickMediaEx(self, NO, ^(NSString *status) { [ws showStatus:status]; }, ^(UIImage *img) {
        if (!img) return;
        // kept small: it is drawn at 16–26 pt
        CGFloat side = 96, k = MIN(1.0, side / MAX(img.size.width, img.size.height));
        UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat preferredFormat];
        f.opaque = NO; f.scale = 1;
        UIImage *small = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(img.size.width * k, img.size.height * k) format:f]
                          imageWithActions:^(__unused UIGraphicsImageRendererContext *c) { [img drawInRect:CGRectMake(0, 0, img.size.width * k, img.size.height * k)]; }];
        CLDRemoveFiles(@"effect.");
        NSData *png = UIImagePNGRepresentation(small);
        if ([png writeToURL:[CLDKonataDir() URLByAppendingPathComponent:@"effect.png"] atomically:YES]) {
            [CLDSettings.shared setObject:@"effect.png" forKey:@"konata.effect"];
            gEffect = nil; gEffectLooked = NO;
            [ws showStatus:CLDL(@"Своя картинка эффекта поставлена")];
        }
    });
}

- (UIView *)presetRow {
    UIScrollView *sc = [UIScrollView new];
    sc.showsHorizontalScrollIndicator = NO;
    sc.alwaysBounceHorizontal = YES;
    sc.clipsToBounds = NO;
    [sc.heightAnchor constraintEqualToConstant:96].active = YES;
    _presetStack = [UIStackView new];
    _presetStack.axis = UILayoutConstraintAxisHorizontal;
    _presetStack.spacing = 10;
    _presetStack.translatesAutoresizingMaskIntoConstraints = NO;
    [sc addSubview:_presetStack];
    [NSLayoutConstraint activateConstraints:@[
        [_presetStack.topAnchor constraintEqualToAnchor:sc.contentLayoutGuide.topAnchor],
        [_presetStack.bottomAnchor constraintEqualToAnchor:sc.contentLayoutGuide.bottomAnchor],
        [_presetStack.leadingAnchor constraintEqualToAnchor:sc.contentLayoutGuide.leadingAnchor],
        [_presetStack.trailingAnchor constraintEqualToAnchor:sc.contentLayoutGuide.trailingAnchor],
        [_presetStack.heightAnchor constraintEqualToAnchor:sc.frameLayoutGuide.heightAnchor],
    ]];
    [self reloadPresets];
    return sc;
}

- (UIButton *)presetTile:(NSString *)name image:(UIImage *)img symbol:(NSString *)sym active:(BOOL)active tag:(NSInteger)tag {
    CLDTheme *t = CLDTheme.shared;
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.tag = tag;
    b.translatesAutoresizingMaskIntoConstraints = NO;
    [b.widthAnchor constraintEqualToConstant:76].active = YES;
    UIView *plate = [UIView new];
    plate.userInteractionEnabled = NO;
    plate.translatesAutoresizingMaskIntoConstraints = NO;
    plate.backgroundColor = t.surface2;
    plate.layer.cornerRadius = 18;
    plate.layer.cornerCurve = kCACornerCurveContinuous;
    plate.layer.borderWidth = active ? 2 : 0;
    plate.layer.borderColor = t.accentBright.CGColor;
    [b addSubview:plate];
    UIImageView *iv = [UIImageView new];
    iv.translatesAutoresizingMaskIntoConstraints = NO;
    iv.contentMode = UIViewContentModeScaleAspectFit;
    iv.image = img ?: [UIImage systemImageNamed:sym];
    iv.tintColor = t.textPrimary;
    [plate addSubview:iv];
    UILabel *l = [UILabel new];
    l.translatesAutoresizingMaskIntoConstraints = NO;
    l.text = name;
    l.font = [t bodyFontOfSize:12 weight:UIFontWeightSemibold];
    l.textColor = active ? t.accentBright : t.textPrimary;
    l.textAlignment = NSTextAlignmentCenter;
    l.lineBreakMode = NSLineBreakByTruncatingTail;
    [b addSubview:l];
    CGFloat inset = img ? 7 : 22;
    [NSLayoutConstraint activateConstraints:@[
        [plate.topAnchor constraintEqualToAnchor:b.topAnchor],
        [plate.centerXAnchor constraintEqualToAnchor:b.centerXAnchor],
        [plate.widthAnchor constraintEqualToConstant:68],
        [plate.heightAnchor constraintEqualToConstant:68],
        [iv.topAnchor constraintEqualToAnchor:plate.topAnchor constant:inset],
        [iv.bottomAnchor constraintEqualToAnchor:plate.bottomAnchor constant:-inset],
        [iv.leadingAnchor constraintEqualToAnchor:plate.leadingAnchor constant:inset],
        [iv.trailingAnchor constraintEqualToAnchor:plate.trailingAnchor constant:-inset],
        [l.topAnchor constraintEqualToAnchor:plate.bottomAnchor constant:6],
        [l.leadingAnchor constraintEqualToAnchor:b.leadingAnchor],
        [l.trailingAnchor constraintEqualToAnchor:b.trailingAnchor],
    ]];
    return b;
}

- (void)reloadPresets {
    for (UIView *v in _presetStack.arrangedSubviews.copy) { [_presetStack removeArrangedSubview:v]; [v removeFromSuperview]; }
    UIButton *add = [self presetTile:CLDL(@"Сохранить") image:nil symbol:@"plus" active:NO tag:-1];
    [add addTarget:self action:@selector(presetTapped:) forControlEvents:UIControlEventTouchUpInside];
    [_presetStack addArrangedSubview:add];
    NSArray *ps = CLDKonataPresets();
    [ps enumerateObjectsUsingBlock:^(NSDictionary *p, NSUInteger i, __unused BOOL *stop) {
        NSString *img = p[@"image"];
        UIImage *pic = [img isKindOfClass:NSString.class] && img.length
            ? CLDPictureFile(CLDKonataInside(img).path, 300) : nil;
        if (!pic) pic = CLDKonataBuiltinImage();
        NSString *name = [p[@"name"] isKindOfClass:NSString.class] && [p[@"name"] length] ? p[@"name"] : CLDL(@"Пресет");
        UIButton *b = [self presetTile:name image:pic symbol:@"photo" active:CLDKonataPresetActive(p) tag:(NSInteger)i];
        [b addTarget:self action:@selector(presetTapped:) forControlEvents:UIControlEventTouchUpInside];
        [b addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(presetHeld:)]];
        [self->_presetStack addArrangedSubview:b];
    }];
}

- (void)presetTapped:(UIButton *)b {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    if (b.tag < 0) { [self savePreset]; return; }
    NSArray *ps = CLDKonataPresets();
    if (b.tag >= (NSInteger)ps.count) return;
    NSDictionary *p = ps[(NSUInteger)b.tag];
    [CLDSettings.shared setObject:[p[@"image"] isKindOfClass:NSString.class] ? p[@"image"] : @"" forKey:@"konata.image"];
    [CLDSettings.shared setObject:[p[@"sound"] isKindOfClass:NSString.class] ? p[@"sound"] : @"" forKey:@"konata.sound"];
    [CLDKonataDirector.shared reloadImages];
    [self showStatus:[NSString stringWithFormat:CLDL(@"Включил пресет «%@»"), p[@"name"] ?: @""]];
    [self refreshPreview];
    [self reloadPresets];
    CLDKonataPlaySound();
}

- (void)savePreset {
    NSArray *ps = CLDKonataPresets();
    if (ps.count >= kPresetMax) { [self showStatus:[NSString stringWithFormat:CLDL(@"Пресетов уже %lu: удали лишний (зажми его)"), (unsigned long)kPresetMax]]; return; }
    if (!CLDKonataHasCustomImage() && !CLDKonataHasCustomSound()) { [self showStatus:CLDL(@"Сейчас стандартные картинка и звук: поставь свои, потом сохрани")]; return; }
    __weak typeof(self) ws = self;
    NSString *def = [NSString stringWithFormat:CLDL(@"Пресет %lu"), (unsigned long)ps.count + 1];
    [CLDSheet showTextFieldFrom:self title:CLDL(@"Название пресета") placeholder:def text:nil onDone:^(NSString *text) {
        NSString *name = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!name.length) name = def;
        if (name.length > 20) name = [name substringToIndex:20];
        NSString *pid = [NSString stringWithFormat:@"%lld", (long long)(NSDate.date.timeIntervalSince1970 * 1000)];
        NSString *rel = [@"presets" stringByAppendingPathComponent:pid];
        [NSFileManager.defaultManager createDirectoryAtURL:[CLDKonataDir() URLByAppendingPathComponent:rel] withIntermediateDirectories:YES attributes:nil error:nil];
        NSDictionary *p = @{ @"id": pid, @"name": name,
                             @"image": CLDKonataCopyIn(@"konata.image", rel, @"image"),
                             @"sound": CLDKonataCopyIn(@"konata.sound", rel, @"sound") };
        [CLDSettings.shared setObject:[CLDKonataPresets() arrayByAddingObject:p] forKey:kPresetsKey];
        [ws showStatus:[NSString stringWithFormat:CLDL(@"Сохранил пресет «%@»"), name]];
        [ws reloadPresets];
    }];
}

- (void)presetHeld:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    NSInteger i = g.view.tag;
    NSArray *ps = CLDKonataPresets();
    if (i < 0 || i >= (NSInteger)ps.count) return;
    NSDictionary *p = ps[(NSUInteger)i];
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    __weak typeof(self) ws = self;
    [CLDSheet showConfirmFrom:self title:[NSString stringWithFormat:CLDL(@"Удалить пресет «%@»?"), p[@"name"] ?: @""] message:nil
                 confirmTitle:CLDL(@"Удалить") cancelTitle:CLDL(@"Отмена") onConfirm:^{
        BOOL wasOn = CLDKonataPresetActive(p);
        {
            NSString *pid = [p[@"id"] isKindOfClass:NSString.class] ? p[@"id"] : @"";
            BOOL digits = pid.length > 0 && [pid rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location == NSNotFound;
            NSURL *dir = digits ? CLDKonataInside([@"presets" stringByAppendingPathComponent:pid]) : nil;
            if (dir) [NSFileManager.defaultManager removeItemAtURL:dir error:nil];
        }
        NSMutableArray *rest = [NSMutableArray array];
        for (NSDictionary *e in CLDKonataPresets()) if (![e[@"id"] isEqual:p[@"id"]]) [rest addObject:e];
        [CLDSettings.shared setObject:rest forKey:kPresetsKey];
        if (wasOn) {
            [CLDSettings.shared setObject:@"" forKey:@"konata.image"];
            [CLDSettings.shared setObject:@"" forKey:@"konata.sound"];
            [CLDKonataDirector.shared reloadImages];
        }
        [ws showStatus:CLDL(@"Пресет удалён")];
        [ws refreshPreview];
        [ws reloadPresets];
    }];
}

// 0.69 (owner: «в доп. настройках конат — цвет волны»): the accent (first) or one of these.
static NSArray<NSString *> *CLDWaveHexes(void) {
    return @[@"", @"#FFFFFF", @"#FF6FB5", @"#FF453A", @"#FF9F0A", @"#FFD60A", @"#30D158", @"#64D2FF", @"#BF5AF2"];
}

- (UIView *)waveColorRow {
    NSMutableArray *bs = [NSMutableArray array];
    NSArray *hexes = CLDWaveHexes();
    for (NSUInteger i = 0; i < hexes.count; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        NSString *h = hexes[i];
        unsigned v = 0;
        if (h.length) [[NSScanner scannerWithString:[h substringFromIndex:1]] scanHexInt:&v];
        b.layer.name = @"cld.swatch";
        b.backgroundColor = h.length ? [CLDTheme colorFromHex:v] : CLDTheme.shared.accentBright;
        if (!h.length) {
            [b setImage:[UIImage systemImageNamed:@"paintpalette.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:12 weight:UIImageSymbolWeightBold]] forState:UIControlStateNormal];
            b.tintColor = CLDTheme.shared.bg;
        }
        b.layer.cornerRadius = 15;
        b.tag = (NSInteger)i;
        b.accessibilityLabel = h.length ? h : CLDL(@"Цвет акцента");
        [b.widthAnchor constraintEqualToConstant:30].active = YES;
        [b.heightAnchor constraintEqualToConstant:30].active = YES;
        [b addTarget:self action:@selector(waveColorTapped:) forControlEvents:UIControlEventTouchUpInside];
        [bs addObject:b];
    }
    _swatches = bs;
    [self markWaveColor];
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:bs];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.distribution = UIStackViewDistributionEqualSpacing;
    row.alignment = UIStackViewAlignmentCenter;
    [row.heightAnchor constraintEqualToConstant:38].active = YES;
    return row;
}

- (void)markWaveColor {
    NSString *cur = CLDKonataWaveHex() ?: @"";
    NSArray *hexes = CLDWaveHexes();
    for (UIButton *b in _swatches) {
        BOOL on = [hexes[(NSUInteger)b.tag] isEqualToString:cur];
        b.layer.borderWidth = on ? 3 : 1;
        b.layer.borderColor = on ? CLDTheme.shared.textPrimary.CGColor : [CLDTheme.shared.textMuted colorWithAlphaComponent:0.4].CGColor;
    }
}

- (void)waveColorTapped:(UIButton *)b {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    [CLDSettings.shared setObject:CLDWaveHexes()[(NSUInteger)b.tag] forKey:@"konata.waveColor"];
    [self markWaveColor];
    [_preview setNeedsLayout];
}

- (UILabel *)caption:(NSString *)text {
    CLDTheme *t = CLDTheme.shared;
    UILabel *l = [UILabel new];
    l.text = text;
    l.font = [t bodyFontOfSize:14 weight:UIFontWeightSemibold];
    l.textColor = t.textMuted;
    l.numberOfLines = 0;
    return l;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    CLDTheme *t = CLDTheme.shared;
    self.view.backgroundColor = t.bg;

    UILabel *title = [UILabel new];
    title.text = CLDL(@"Ещё о конатах");
    title.font = [t displayFontOfSize:22 weight:UIFontWeightBold];
    title.textColor = t.textPrimary;

    UISegmentedControl *count = [[UISegmentedControl alloc] initWithItems:@[@"1", @"2", @"3", @"4", @"5", @"6", @"7", @"8", @"9", @"10"]];
    count.selectedSegmentIndex = CLDKonataCount() - 1;
    count.selectedSegmentTintColor = t.accentBright;
    [count setTitleTextAttributes:@{NSForegroundColorAttributeName: t.textPrimary,
                                    NSFontAttributeName: [t bodyFontOfSize:14 weight:UIFontWeightSemibold]} forState:UIControlStateNormal];
    [count setTitleTextAttributes:@{NSForegroundColorAttributeName: t.bg,
                                    NSFontAttributeName: [t bodyFontOfSize:14 weight:UIFontWeightBold]} forState:UIControlStateSelected];
    [count addTarget:self action:@selector(countChanged:) forControlEvents:UIControlEventValueChanged];
    [count.heightAnchor constraintEqualToConstant:40].active = YES;

    // What a touch does (owner 0.35): everything / tap only / drag only / nothing.
    UISegmentedControl *touch = [[UISegmentedControl alloc] initWithItems:@[CLDL(@"Всё"), CLDL(@"Нажатие"), CLDL(@"Перенос"), CLDL(@"Ничего")]];
    touch.selectedSegmentIndex = CLDKonataTouch();
    touch.selectedSegmentTintColor = t.accentBright;
    [touch setTitleTextAttributes:@{NSForegroundColorAttributeName: t.textPrimary,
                                    NSFontAttributeName: [t bodyFontOfSize:14 weight:UIFontWeightSemibold]} forState:UIControlStateNormal];
    [touch setTitleTextAttributes:@{NSForegroundColorAttributeName: t.bg,
                                    NSFontAttributeName: [t bodyFontOfSize:14 weight:UIFontWeightBold]} forState:UIControlStateSelected];
    [touch addTarget:self action:@selector(touchChanged:) forControlEvents:UIControlEventValueChanged];
    [touch.heightAnchor constraintEqualToConstant:40].active = YES;

    // Sound and picture (owner 0.38: every konata setting lives here now).
    UISlider *volume = [UISlider new];
    volume.minimumValue = 0;
    volume.maximumValue = 1;
    volume.value = CLDKonataVolume();
    volume.minimumTrackTintColor = t.accentBright;
    volume.minimumValueImage = [UIImage systemImageNamed:@"speaker.fill"];
    volume.maximumValueImage = [UIImage systemImageNamed:@"speaker.wave.3.fill"];
    volume.tintColor = t.textMuted;
    [volume addTarget:self action:@selector(volumeDone:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside];
    UISlider *size = [UISlider new];
    size.minimumValue = 0.6;
    size.maximumValue = 1.8;
    size.value = CLDKonataSize();
    size.minimumTrackTintColor = t.accentBright;
    size.minimumValueImage = [UIImage systemImageNamed:@"minus.magnifyingglass"];
    size.maximumValueImage = [UIImage systemImageNamed:@"plus.magnifyingglass"];
    size.tintColor = t.textMuted;
    [size addTarget:self action:@selector(sizeDone:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside];
    UIStackView *soundRow = [self pills:@[CLDL(@"Файл"), CLDL(@"Из видео"), CLDL(@"Послушать"), CLDL(@"Сброс")] action:@selector(soundPill:)];
    UIStackView *imageRow = [self pills:@[CLDL(@"Своя картинка"), CLDL(@"Стандартная")] action:@selector(imagePill:)];
    UIStackView *phraseRow = [self pills:@[CLDL(@"Изменить фразы"), CLDL(@"Стандартные")] action:@selector(phrasePill:)];
    UIStackView *effectRow = [self pills:@[CLDL(@"Своя картинка"), CLDL(@"Сердечки")] action:@selector(effectPill:)];
    UIStackView *tapRow = [self pills:@[CLDL(@"Своя картинка"), CLDL(@"Убрать")] action:@selector(tapImagePill:)];
    UISegmentedControl *vary = [[UISegmentedControl alloc] initWithItems:@[CLDL(@"Один звук"), CLDL(@"Разная высота")]];
    vary.selectedSegmentIndex = MIN(1, MAX(0, [CLDSettings.shared integerForKey:@"konata.soundVary"]));
    vary.selectedSegmentTintColor = t.accentBright;
    [vary addTarget:self action:@selector(varyChanged:) forControlEvents:UIControlEventValueChanged];
    [vary.heightAnchor constraintEqualToConstant:36].active = YES;
    UISegmentedControl *waveSeg = [[UISegmentedControl alloc] initWithItems:@[CLDL(@"Волна есть"), CLDL(@"Без волны")]];
    id wv = [CLDSettings.shared objectForKey:@"konata.wave"];
    waveSeg.selectedSegmentIndex = !wv || [wv boolValue] ? 0 : 1;
    waveSeg.selectedSegmentTintColor = t.accentBright;
    [waveSeg addTarget:self action:@selector(waveChanged:) forControlEvents:UIControlEventValueChanged];
    [waveSeg.heightAnchor constraintEqualToConstant:36].active = YES;
    UISlider *chance = [UISlider new];
    chance.minimumValue = 0;
    chance.maximumValue = 100;
    chance.value = CLDKonataPhraseChance();
    chance.minimumTrackTintColor = t.accentBright;
    chance.tintColor = t.textMuted;
    [chance addTarget:self action:@selector(chanceMoved:) forControlEvents:UIControlEventValueChanged];
    [chance addTarget:self action:@selector(chanceDone:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside];
    _chanceLabel = [UILabel new];
    _chanceLabel.font = [t bodyFontOfSize:14 weight:UIFontWeightMedium];
    _chanceLabel.textColor = t.textMuted;
    _chanceLabel.textAlignment = NSTextAlignmentCenter;
    [self showChance:CLDKonataPhraseChance()];
    _status = [UILabel new];
    _status.font = [t bodyFontOfSize:13 weight:UIFontWeightMedium];
    _status.textColor = t.textMuted;
    _status.numberOfLines = 0;
    [self showStatus:nil];

    _preview = [CLDKonataPreview new];
    _preview.count = CLDKonataCount();
    _preview.offset = CLDKonataOffset();
    [_preview.heightAnchor constraintEqualToConstant:250].active = YES;
    __weak typeof(self) ws = self;
    _preview.onOffset = ^(CGFloat offset, BOOL done) {
        [ws showLevel:offset];
        if (done) [CLDSettings.shared setObject:@(round(offset)) forKey:@"konata.offset"];
    };

    _level = [UILabel new];
    _level.font = [t bodyFontOfSize:14 weight:UIFontWeightMedium];
    _level.textColor = t.textMuted;
    _level.textAlignment = NSTextAlignmentCenter;
    [self showLevel:CLDKonataOffset()];

    UIButton *done = [UIButton buttonWithType:UIButtonTypeSystem];
    [done setTitle:CLDL(@"Готово") forState:UIControlStateNormal];
    [done setTitleColor:t.bg forState:UIControlStateNormal];
    done.titleLabel.font = [t bodyFontOfSize:16 weight:UIFontWeightSemibold];
    done.backgroundColor = t.accentBright;
    done.layer.cornerRadius = 16;
    done.layer.cornerCurve = kCACornerCurveContinuous;
    [done.heightAnchor constraintEqualToConstant:52].active = YES;
    [done addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];

    UIStackView *st = [[UIStackView alloc] initWithArrangedSubviews:@[
        title, [self caption:CLDL(@"Сколько конат")], count,
        [self caption:CLDL(@"Взаимодействие: нажатие — звук, перенос — поднять и бросить, «Нет» — касания проходят насквозь")], touch,
        [self caption:CLDL(@"Где они ходят: потяни картинку вверх или вниз, двойное касание вернёт как было")],
        _preview, _level,
        [self caption:CLDL(@"Волна под конатами")], waveSeg,
        [self caption:CLDL(@"Цвет волны")], [self waveColorRow],
        [self caption:CLDL(@"Размер")], size,
        [self caption:CLDL(@"Громкость звука")], volume,
        [self caption:CLDL(@"Звук при нажатии: файл или звук из видео в «Фото»; длиннее 4 с — обрежешь")], soundRow,
        [self caption:CLDL(@"Вариации звука: каждое нажатие звучит чуть по-другому")], vary,
        [self caption:CLDL(@"Картинка (лучше PNG без фона)")], imageRow, _status,
        [self caption:CLDL(@"Пресеты: картинка и звук вместе. Нажми, чтобы включить, зажми, чтобы удалить")], [self presetRow],
        [self caption:CLDL(@"Эффект при нажатии: своя картинка (PNG без фона) вместо сердечек")], effectRow,
        [self caption:CLDL(@"Картинка при нажатии: на миг меняется на эту и возвращается")], tapRow,
        [self caption:CLDL(@"Как часто нажатие показывает фразу")], chance, _chanceLabel,
        [self caption:[NSString stringWithFormat:CLDL(@"Фразы при нажатии — через запятую, до %lu штук, каждая до %lu символов. Сейчас: %@"),
                       (unsigned long)kPhraseCount, (unsigned long)kPhraseMax, [CLDKonataPhrases() componentsJoinedByString:@", "]]], phraseRow,
        done ]];
    st.axis = UILayoutConstraintAxisVertical;
    st.spacing = 12;
    [st setCustomSpacing:20 afterView:title];
    [st setCustomSpacing:22 afterView:count];
    [st setCustomSpacing:22 afterView:touch];
    [st setCustomSpacing:22 afterView:_level];
    st.translatesAutoresizingMaskIntoConstraints = NO;
    UIScrollView *scroll = [UIScrollView new];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.alwaysBounceVertical = YES;
    [self.view addSubview:scroll];
    [scroll addSubview:st];
    [NSLayoutConstraint activateConstraints:@[
        [scroll.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [st.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor constant:28],
        [st.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-24],
        [st.leadingAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.leadingAnchor constant:20],
        [st.trailingAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.trailingAnchor constant:-20],
    ]];
}

- (void)showLevel:(CGFloat)offset {
    long n = lround(fabs(offset));
    _level.text = n < 2 ? CLDL(@"по умолчанию: чуть выше таббара")
                        : [NSString stringWithFormat:CLDL(@"%@ на %ld pt"), offset < 0 ? CLDL(@"выше") : CLDL(@"ниже"), n];
}

- (UIStackView *)pills:(NSArray<NSString *> *)titles action:(SEL)action {
    CLDTheme *t = CLDTheme.shared;
    NSMutableArray *bs = [NSMutableArray array];
    [titles enumerateObjectsUsingBlock:^(NSString *title, NSUInteger i, BOOL *stop) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        [b setTitle:title forState:UIControlStateNormal];
        [b setTitleColor:t.textPrimary forState:UIControlStateNormal];
        b.titleLabel.font = [t bodyFontOfSize:14 weight:UIFontWeightSemibold];
        b.titleLabel.adjustsFontSizeToFitWidth = YES;
        b.titleLabel.minimumScaleFactor = 0.75;
        b.backgroundColor = t.surface2;
        b.layer.cornerRadius = 14;
        b.layer.cornerCurve = kCACornerCurveContinuous;
        b.tag = (NSInteger)i;
        [b.heightAnchor constraintEqualToConstant:44].active = YES;
        [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
        [bs addObject:b];
    }];
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:bs];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.spacing = 8;
    row.distribution = UIStackViewDistributionFillEqually;
    return row;
}

- (void)showStatus:(NSString *)note {
    NSString *sound = CLDKonataHasCustomSound() ? CLDL(@"свой") : CLDL(@"стандартный");
    NSString *image = CLDKonataHasCustomImage() ? CLDL(@"своя") : CLDL(@"стандартная");
    _status.text = [NSString stringWithFormat:CLDL(@"Сейчас: звук %@, картинка %@%@"), sound, image, note.length ? [@"\n" stringByAppendingString:note] : @""];
}

- (void)sizeDone:(UISlider *)s {
    [CLDSettings.shared setObject:@(round(s.value * 20) / 20) forKey:@"konata.size"];
}

- (void)volumeDone:(UISlider *)s {
    [CLDSettings.shared setObject:@(s.value) forKey:@"konata.volume"];
    CLDKonataPlaySound();
}

- (void)soundPill:(UIButton *)b {
    __weak typeof(self) ws = self;
    if (b.tag == 0) CLDKonataPickSound(self, ^(NSString *status) { [ws showStatus:status]; });
    else if (b.tag == 1) CLDKonataPickVideoSound(self, ^(NSString *status) { [ws showStatus:status]; });
    else if (b.tag == 2) CLDKonataPlaySound();
    else { CLDKonataResetSound(); [self showStatus:CLDL(@"Вернул стандартный звук")]; }
}

- (void)imagePill:(UIButton *)b {
    __weak typeof(self) ws = self;
    if (b.tag == 0) CLDKonataPickImage(self, ^(NSString *status) { [ws showStatus:status]; [ws refreshPreview]; });
    else { CLDKonataResetImage(); [self showStatus:CLDL(@"Вернул стандартную картинку")]; [self refreshPreview]; }
}

- (void)phrasePill:(UIButton *)b {
    if (b.tag == 1) {
        [CLDSettings.shared setObject:@[] forKey:@"konata.phrases"];
        [self showStatus:CLDL(@"Вернул стандартные фразы")];
        return;
    }
    __weak typeof(self) ws = self;
    [CLDSheet showTextFieldFrom:self title:CLDL(@"Фразы конат") placeholder:CLDL(@"мур, ня~, привет!")
                           text:[CLDKonataPhrases() componentsJoinedByString:@", "] onDone:^(NSString *text) {
        NSArray *ps = CLDKonataParsePhrases(text ?: @"");
        [CLDSettings.shared setObject:ps forKey:@"konata.phrases"];
        [ws showStatus:ps.count ? [NSString stringWithFormat:CLDL(@"Фраз: %lu (длинные обрезаны до %lu символов)"), (unsigned long)ps.count, (unsigned long)kPhraseMax]
                                : CLDL(@"Пусто — будут стандартные фразы")];
    }];
}

- (void)tapImagePill:(UIButton *)b {
    __weak typeof(self) ws = self;
    if (b.tag == 1) {
        CLDRemoveFiles(@"tap.");
        [CLDSettings.shared setObject:@"" forKey:@"konata.tapImage"];
        gTapImage = nil; gTapLooked = NO;
        [self showStatus:CLDL(@"Картинка при нажатии убрана")];
        return;
    }
    CLDKonataPickMediaEx(self, NO, ^(NSString *status) { [ws showStatus:status]; }, ^(UIImage *img) {
        if (!img) return;
        CGFloat side = 360, k = MIN(1.0, side / MAX(img.size.width, img.size.height));
        UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat preferredFormat];
        f.opaque = NO; f.scale = 1;
        UIImage *small = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(img.size.width * k, img.size.height * k) format:f]
                          imageWithActions:^(__unused UIGraphicsImageRendererContext *c) { [img drawInRect:CGRectMake(0, 0, img.size.width * k, img.size.height * k)]; }];
        CLDRemoveFiles(@"tap.");
        if ([UIImagePNGRepresentation(small) writeToURL:[CLDKonataDir() URLByAppendingPathComponent:@"tap.png"] atomically:YES]) {
            [CLDSettings.shared setObject:@"tap.png" forKey:@"konata.tapImage"];
            gTapImage = nil; gTapLooked = NO;
            [ws showStatus:CLDL(@"Картинка при нажатии поставлена")];
        }
    });
}
- (void)varyChanged:(UISegmentedControl *)c {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    [CLDSettings.shared setInteger:c.selectedSegmentIndex forKey:@"konata.soundVary"];
}
- (void)waveChanged:(UISegmentedControl *)c {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    [CLDSettings.shared setObject:@(c.selectedSegmentIndex == 0) forKey:@"konata.wave"];
}

- (void)refreshPreview {
    NSInteger n = _preview.count;
    _preview.count = 0;
    [_preview layoutIfNeeded];
    _preview.count = n;
}

- (void)touchChanged:(UISegmentedControl *)c {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    [CLDSettings.shared setObject:@(c.selectedSegmentIndex) forKey:@"konata.touch"];
}

- (void)countChanged:(UISegmentedControl *)c {
    NSInteger n = c.selectedSegmentIndex + 1;
    _preview.count = n;
    [[UISelectionFeedbackGenerator new] selectionChanged];
    [CLDSettings.shared setObject:@(n) forKey:@"konata.count"];
}

- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }
@end

void CLDKonataShowSettings(UIViewController *host) {
    CLDKonataSettingsController *vc = [CLDKonataSettingsController new];
    vc.modalPresentationStyle = UIModalPresentationPageSheet;
    vc.sheetPresentationController.prefersGrabberVisible = YES;
    CLDPresentWhenFree(host, vc, 0);
}

#pragma mark - the pages of Material 3 (23.12)

// The owner's design package, frames 25 and 27: the konatas' settings are pages of the menu with its own rows. Everything the
// sheet above has is here; what a frame does not show stands under it in the same rows.
@protocol CLDRowMaker
- (CLDRowView *)sliderRow:(NSString *)symbol title:(NSString *)title min:(float)min max:(float)max step:(float)step value:(float)value
                   format:(NSString *(^)(float))format onChange:(void (^)(float))onChange;
- (void)openFunctionPage:(NSString *)page;
- (void)rebuild;
- (void)say:(NSString *)title text:(NSString *)text;
@end
typedef UIViewController<CLDRowMaker> CLDKonataHostVC;

static CLDRowView *CLDKRow(NSString *sym, NSString *title, NSString *value, void (^tap)(void)) {
    CLDRowView *r = [[CLDRowView alloc] initWithSymbol:sym title:title subtitle:nil trailing:value ? CLDTrailingValueChevron : CLDTrailingChevron];
    r.value = value;
    r.onTap = tap;
    return r;
}
static CLDRowView *CLDKSwitch(NSString *sym, NSString *title, BOOL on, void (^set)(BOOL on)) {
    CLDRowView *r = [[CLDRowView alloc] initWithSymbol:sym title:title subtitle:nil trailing:CLDTrailingToggle];
    r.on = on;
    r.onToggle = set;
    return r;
}
static NSString *CLDKWhere(void) {
    CGFloat o = CLDKonataOffset();
    return o < -2 ? CLDL(@"Выше") : o > 2 ? CLDL(@"Ниже") : CLDL(@"Внизу");
}

// Frame 25's card: how many and how large, 178 high.
@interface CLDKonataSizes : UIView
@end
@implementation CLDKonataSizes {
    UILabel *_names[2], *_says[2];
    UISlider *_slides[2];
}
static CGFloat CLDKTall(CGFloat h) { return round(h * MAX(1, CLDMenuTextScale())); }
- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    CLDTheme *t = CLDTheme.shared;
    self.layer.cornerRadius = 25;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    CLDWear(self, CLDRoleContainer, -1);
    for (int i = 0; i < 2; i++) {
        UILabel *n = _names[i] = [UILabel new], *v = _says[i] = [UILabel new];
        n.text = i ? CLDL(@"Размер") : CLDL(@"Количество");
        n.font = [t m3FontOfSize:15 wght:600];
        v.font = [t m3FontOfSize:14 wght:600];
        v.textAlignment = NSTextAlignmentRight;
        CLDWear(n, -1, CLDRoleOnSurface);
        CLDWear(v, -1, CLDRolePrimary);
        n.isAccessibilityElement = v.isAccessibilityElement = NO;   // the slider says both
        UISlider *s = _slides[i] = [UISlider new];
        s.minimumValue = i ? 0.6 : 1;
        s.maximumValue = i ? 1.8 : 10;
        s.value = i ? CLDKonataSize() : CLDKonataCount();
        s.accessibilityLabel = n.text;
        CLDStyleSlider(s, [t role:CLDRoleContainer]);
        [s addTarget:self action:@selector(moved:) forControlEvents:UIControlEventValueChanged];
        [s addTarget:self action:@selector(left:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
        for (UIView *x in @[n, v, s]) [self addSubview:x];
    }
    [self.heightAnchor constraintEqualToConstant:178 + 2 * (CLDKTall(21) - 21)].active = YES;
    [self say];
    return self;
}
- (float)snapped:(int)i { return i ? roundf(_slides[1].value * 20) / 20 : roundf(_slides[0].value); }
- (void)say {
    _says[0].text = [NSString stringWithFormat:CLDL(@"%ld из %ld"), (long)[self snapped:0], 10L];
    _says[1].text = [NSString stringWithFormat:@"%ld %%", lround([self snapped:1] * 100)];
    for (int i = 0; i < 2; i++) _slides[i].accessibilityValue = _says[i].text;
}
- (void)moved:(UISlider *)s {
    NSString *was = _says[0].text;
    [self say];
    if (s == _slides[0] && ![was isEqualToString:_says[0].text]) [[UISelectionFeedbackGenerator new] selectionChanged];
    if (!s.isTracking) [self left:s];   // VoiceOver
}
- (void)left:(UISlider *)s {
    int i = s == _slides[1];
    [s setValue:[self snapped:i] animated:YES];
    [CLDSettings.shared setObject:i ? @([self snapped:1]) : @((NSInteger)[self snapped:0]) forKey:i ? @"konata.size" : @"konata.count"];
    [self say];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width - 40, lh = CLDKTall(21), y = 20;
    for (int i = 0; i < 2; i++) {
        _names[i].frame = CGRectMake(20, y, W * 0.64, lh);
        _says[i].frame = CGRectMake(20 + W * 0.64, y, W * 0.36, lh);
        _slides[i].frame = CGRectMake(20, y + lh - 3, W, 44);   // the track's middle 19 under the words
        y += lh + 58;
    }
}
@end

static UIImage *CLDKSmall(UIImage *img, CGFloat side) {
    CGFloat k = MIN(1.0, side / MAX(img.size.width, img.size.height));
    CGSize z = CGSizeMake(MAX(1, img.size.width * k), MAX(1, img.size.height * k));
    UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat preferredFormat];
    f.opaque = NO; f.scale = 1;
    return [[[UIGraphicsImageRenderer alloc] initWithSize:z format:f] imageWithActions:^(__unused UIGraphicsImageRendererContext *c) { [img drawInRect:CGRectMake(0, 0, z.width, z.height)]; }];
}
// A picture for the tap: the hearts' (effect.png) or the konata's own for a moment (tap.png).
static void CLDKPicture(CLDKonataHostVC *host, BOOL hearts) {
    __weak CLDKonataHostVC *wh = host;
    NSString *key = hearts ? @"konata.effect" : @"konata.tapImage", *name = hearts ? @"effect" : @"tap";
    BOOL own = CLDKonataFile(key) != nil;
    void (^forget)(void) = ^{ if (hearts) { gEffect = nil; gEffectLooked = NO; } else { gTapImage = nil; gTapLooked = NO; } };
    CLDPanel *p = [[CLDPanel withTitle:hearts ? CLDL(@"Эффект при нажатии") : CLDL(@"Картинка при нажатии")]
                   subtitle:hearts ? CLDL(@"Своя картинка (PNG без фона) вместо сердечек.") : CLDL(@"На миг меняется на эту и возвращается.")];
    [p option:hearts ? CLDL(@"Сердечки") : CLDL(@"Без картинки") chosen:!own stay:NO tap:^{
        CLDRemoveFiles([name stringByAppendingString:@"."]);
        [CLDSettings.shared setObject:@"" forKey:key];
        forget();
        [wh rebuild];
    }];
    [p option:CLDL(@"Своя картинка") chosen:own stay:NO tap:^{
        if (!wh) return;
        CLDKonataPickMediaEx(wh, NO, ^(NSString *status) { if (status.length) [wh say:CLDL(@"Конаты") text:status]; }, ^(UIImage *img) {
            if (!img) return;
            NSString *file = [name stringByAppendingString:@".png"];
            CLDRemoveFiles([name stringByAppendingString:@"."]);
            if ([UIImagePNGRepresentation(CLDKSmall(img, hearts ? 96 : 360)) writeToURL:[CLDKonataDir() URLByAppendingPathComponent:file] atomically:YES]) {
                [CLDSettings.shared setObject:file forKey:key];
                forget();
            }
            [wh rebuild];
        });
    }];
    [p quiet:CLDL(@"Отмена") tap:nil];
    [p show];
}
static void CLDKSoundPanel(CLDKonataHostVC *host) {
    __weak CLDKonataHostVC *wh = host;
    void (^done)(NSString *) = ^(NSString *status) { [wh rebuild]; if (status.length) [wh say:CLDL(@"Конаты") text:status]; };
    CLDPanel *p = [[CLDPanel withTitle:CLDL(@"Звук при нажатии")] subtitle:CLDL(@"Файл или звук из видео в «Фото». Длиннее 4 с обрежешь сам.")];
    [p item:@"folder" title:CLDL(@"Выбрать файл") detail:nil tap:^{ if (wh) CLDKonataPickSound(wh, done); }];
    [p item:@"film" title:CLDL(@"Взять из видео") detail:nil tap:^{ if (wh) CLDKonataPickVideoSound(wh, done); }];
    if (CLDKonataHasCustomSound()) [p danger:@"arrow.counterclockwise" title:CLDL(@"Вернуть стандартный") detail:nil tap:^{ CLDKonataResetSound(); done(CLDL(@"Вернул стандартный звук")); }];
    [p quiet:CLDL(@"Закрыть") tap:nil];
    [p show];
}
static void CLDKPhrases(CLDKonataHostVC *host) {
    __weak CLDKonataHostVC *wh = host;
    CLDPanel *p = [[CLDPanel withTitle:CLDL(@"Фразы конат")] subtitle:[NSString stringWithFormat:CLDL(@"Через запятую, до %lu штук, каждая до %lu символов."),
                                                                        (unsigned long)kPhraseCount, (unsigned long)kPhraseMax]];
    UITextField *f = [p field:CLDL(@"мур, ня~, привет!") text:[CLDKonataPhrases() componentsJoinedByString:@", "]];
    [p primary:CLDL(@"Сохранить") keepOpen:NO tap:^{
        [CLDSettings.shared setObject:CLDKonataParsePhrases(f.text ?: @"") forKey:@"konata.phrases"];
        [wh rebuild];
    }];
    [p quiet:CLDL(@"Стандартные") tap:^{ [CLDSettings.shared setObject:@[] forKey:@"konata.phrases"]; [wh rebuild]; }];
    [p quiet:CLDL(@"Отмена") tap:nil];
    [p show];
}
static void CLDKPresetPut(NSDictionary *p) {
    [CLDSettings.shared setObject:[p[@"image"] isKindOfClass:NSString.class] ? p[@"image"] : @"" forKey:@"konata.image"];
    [CLDSettings.shared setObject:[p[@"sound"] isKindOfClass:NSString.class] ? p[@"sound"] : @"" forKey:@"konata.sound"];
    [CLDKonataDirector.shared reloadImages];
}
static void CLDKPresetDrop(NSDictionary *p) {
    BOOL wasOn = CLDKonataPresetActive(p);
    NSString *pid = [p[@"id"] isKindOfClass:NSString.class] ? p[@"id"] : @"";
    BOOL digits = pid.length > 0 && [pid rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location == NSNotFound;
    NSURL *dir = digits ? CLDKonataInside([@"presets" stringByAppendingPathComponent:pid]) : nil;
    if (dir) [NSFileManager.defaultManager removeItemAtURL:dir error:nil];
    NSMutableArray *rest = [NSMutableArray array];
    for (NSDictionary *e in CLDKonataPresets()) if (![e[@"id"] isEqual:p[@"id"]]) [rest addObject:e];
    [CLDSettings.shared setObject:rest forKey:kPresetsKey];
    if (wasOn) CLDKPresetPut(@{});
}
static void CLDKPresetSave(CLDKonataHostVC *host) {
    __weak CLDKonataHostVC *wh = host;
    NSArray *ps = CLDKonataPresets();
    if (ps.count >= kPresetMax) { [host say:CLDL(@"Пресеты") text:[NSString stringWithFormat:CLDL(@"Пресетов уже %lu, удали лишний"), (unsigned long)kPresetMax]]; return; }
    if (!CLDKonataHasCustomImage() && !CLDKonataHasCustomSound()) { [host say:CLDL(@"Пресеты") text:CLDL(@"Сейчас стандартные картинка и звук: поставь свои, потом сохрани")]; return; }
    NSString *def = [NSString stringWithFormat:CLDL(@"Пресет %lu"), (unsigned long)ps.count + 1];
    CLDPanel *p = [[CLDPanel withTitle:CLDL(@"Название пресета")] subtitle:CLDL(@"Сохранит картинку и звук, которые стоят сейчас.")];
    UITextField *f = [p field:def text:nil];
    [p primary:CLDL(@"Сохранить") keepOpen:NO tap:^{
        NSString *name = [f.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!name.length) name = def;
        if (name.length > 20) name = [name substringToIndex:[name rangeOfComposedCharacterSequenceAtIndex:19].location];
        NSString *pid = [NSString stringWithFormat:@"%lld", (long long)(NSDate.date.timeIntervalSince1970 * 1000)];
        NSString *rel = [@"presets" stringByAppendingPathComponent:pid];
        [NSFileManager.defaultManager createDirectoryAtURL:[CLDKonataDir() URLByAppendingPathComponent:rel] withIntermediateDirectories:YES attributes:nil error:nil];
        NSDictionary *one = @{ @"id": pid, @"name": name, @"image": CLDKonataCopyIn(@"konata.image", rel, @"image"), @"sound": CLDKonataCopyIn(@"konata.sound", rel, @"sound") };
        [CLDSettings.shared setObject:[CLDKonataPresets() arrayByAddingObject:one] forKey:kPresetsKey];
        [wh rebuild];
    }];
    [p quiet:CLDL(@"Отмена") tap:nil];
    [p show];
}
static void CLDKPresetPanel(CLDKonataHostVC *host, NSDictionary *preset) {
    __weak CLDKonataHostVC *wh = host;
    CLDPanel *p = [[CLDPanel withTitle:[preset[@"name"] isKindOfClass:NSString.class] ? preset[@"name"] : CLDL(@"Пресет")] subtitle:CLDL(@"Картинка и звук вместе.")];
    [p primary:CLDL(@"Включить") keepOpen:NO tap:^{ CLDKPresetPut(preset); [wh rebuild]; CLDKonataPlaySound(); }];
    [p quiet:CLDL(@"Удалить") tap:^{
        CLDPanel *q = [[CLDPanel withTitle:[NSString stringWithFormat:CLDL(@"Удалить пресет «%@»?"), preset[@"name"] ?: @""]] subtitle:CLDL(@"Вернуть его будет нельзя.")];
        [q danger:@"trash" title:CLDL(@"Удалить") detail:nil tap:^{ CLDKPresetDrop(preset); [wh rebuild]; }];
        [q quiet:CLDL(@"Отмена") tap:nil];
        [q show];
    }];
    [p quiet:CLDL(@"Отмена") tap:nil];
    [p show];
}

UIView *CLDKonataSizesCard(void) { return [[CLDKonataSizes alloc] initWithFrame:CGRectMake(0, 0, 360, 178)]; }
UIImage *CLDKonataPictureNow(void) { return CLDKonataImage(); }

// The page's lists: @[ @[name of the group or @"", rows] … ]
NSArray<NSArray *> *CLDKonataRowGroups(UIViewController *vc) {
    CLDKonataHostVC *host = (CLDKonataHostVC *)vc;
    __weak CLDKonataHostVC *wh = host;
    CLDSettings *s = CLDSettings.shared;
    CLDRowView *walk = CLDKRow(@"arrow.up.and.down.and.arrow.left.and.right", CLDL(@"Где ходят"), CLDKWhere(),
                               ^{ [wh openFunctionPage:[@"fn:" stringByAppendingString:CLDL(@"Где ходят")]]; });
    CLDRowView *sound = CLDKSwitch(@"speaker.wave.3", CLDL(@"Звук"), CLDKonataVolume() > 0.001, ^(BOOL on) {
        id was = [CLDSettings.shared objectForKey:@"konata.volumeWas"];
        if (!on) [CLDSettings.shared setObject:@(CLDKonataVolume()) forKey:@"konata.volumeWas"];
        float back = [was respondsToSelector:@selector(floatValue)] && [was floatValue] > 0.001 ? [was floatValue] : 0.8f;
        [CLDSettings.shared setObject:@(on ? back : 0) forKey:@"konata.volume"];
        [wh rebuild];
        if (on) CLDKonataPlaySound();
    });
    CLDRowView *pic = CLDKRow(@"photo", CLDL(@"Картинка"), CLDKonataHasCustomImage() ? CLDL(@"Своя") : CLDL(@"Коната"),
                              ^{ [wh openFunctionPage:[@"fn:" stringByAppendingString:CLDL(@"Коната")]]; });
    pic.picture = CLDKonataImage();

    NSArray *touches = @[CLDL(@"Всё"), CLDL(@"Только нажатие"), CLDL(@"Только перенос"), CLDL(@"Ничего")];
    NSInteger touchNow = MAX(0, MIN(3, CLDKonataTouch()));
    CLDRowView *touch = CLDKRow(@"hand.tap", CLDL(@"Касание"), touches[(NSUInteger)touchNow], ^{
        CLDPanel *p = [[CLDPanel withTitle:CLDL(@"Касание")] subtitle:CLDL(@"Нажатие включает звук, перенос поднимает и бросает. «Ничего» пропускает касания насквозь.")];
        for (NSUInteger i = 0; i < touches.count; i++)
            [p option:touches[i] chosen:(NSInteger)i == touchNow stay:NO tap:^{ [CLDSettings.shared setObject:@(i) forKey:@"konata.touch"]; [wh rebuild]; }];
        [p quiet:CLDL(@"Отмена") tap:nil];
        [p show];
    });
    CLDRowView *effect = CLDKRow(@"heart.fill", CLDL(@"Эффект при нажатии"), CLDKonataFile(@"konata.effect") ? CLDL(@"Свой") : CLDL(@"Сердечки"), ^{ if (wh) CLDKPicture(wh, YES); });
    CLDRowView *tapPic = CLDKRow(@"photo.on.rectangle", CLDL(@"Картинка при нажатии"), CLDKonataFile(@"konata.tapImage") ? CLDL(@"Своя") : CLDL(@"Нет"), ^{ if (wh) CLDKPicture(wh, NO); });
    CLDRowView *words = CLDKRow(@"text.bubble", CLDL(@"Фразы"), [NSString stringWithFormat:@"%lu", (unsigned long)CLDKonataPhrases().count], ^{ if (wh) CLDKPhrases(wh); });
    CLDRowView *chance = [host sliderRow:@"dial.medium" title:CLDL(@"Как часто фраза") min:0 max:100 step:5 value:CLDKonataPhraseChance()
                                  format:^NSString *(float v) { return [NSString stringWithFormat:@"%.0f %%", v]; }
                                onChange:^(float v) { [CLDSettings.shared setObject:@(lround(v)) forKey:@"konata.phraseChance"]; }];

    CLDRowView *file = CLDKRow(@"music.note", CLDL(@"Звук при нажатии"), CLDKonataHasCustomSound() ? CLDL(@"Свой") : CLDL(@"Стандартный"), ^{ if (wh) CLDKSoundPanel(wh); });
    CLDRowView *vol = [host sliderRow:@"speaker.wave.2.fill" title:CLDL(@"Громкость") min:0 max:100 step:5 value:CLDKonataVolume() * 100
                               format:^NSString *(float v) { return [NSString stringWithFormat:@"%.0f %%", v]; }
                             onChange:^(float v) { [CLDSettings.shared setObject:@(v / 100) forKey:@"konata.volume"]; CLDKonataPlaySound(); }];
    CLDRowView *vary = CLDKSwitch(@"waveform", CLDL(@"Разная высота звука"), [s integerForKey:@"konata.soundVary"] == 1, ^(BOOL on) { [CLDSettings.shared setInteger:on forKey:@"konata.soundVary"]; });

    id wv = [s objectForKey:@"konata.wave"];
    CLDRowView *wave = CLDKSwitch(@"water.waves", CLDL(@"Волна под конатами"), !wv || [wv boolValue], ^(BOOL on) { [CLDSettings.shared setObject:@(on) forKey:@"konata.wave"]; });
    NSArray *hexes = CLDWaveHexes();
    NSArray *names = @[CLDL(@"Цвет акцента"), CLDL(@"Белый"), CLDL(@"Розовый"), CLDL(@"Красный"), CLDL(@"Оранжевый"), CLDL(@"Жёлтый"), CLDL(@"Зелёный"), CLDL(@"Голубой"), CLDL(@"Фиолетовый")];
    NSUInteger at = [hexes indexOfObject:CLDKonataWaveHex() ?: @""];
    CLDRowView *colour = CLDKRow(@"paintpalette", CLDL(@"Цвет волны"), at < names.count ? names[at] : CLDKonataWaveHex(), ^{
        NSMutableArray *sw = [NSMutableArray array];
        for (NSString *h in hexes) {
            unsigned v = 0;
            if (h.length) [[NSScanner scannerWithString:[h substringFromIndex:1]] scanHexInt:&v];
            [sw addObject:h.length ? [CLDTheme colorFromHex:v] : CLDTheme.shared.accentBright];
        }
        if (wh) [CLDSheet showOptionsFrom:wh title:CLDL(@"Цвет волны") options:names swatches:sw selected:at < names.count ? (NSInteger)at : -1 onPick:^(NSInteger i) {
            [CLDSettings.shared setObject:hexes[(NSUInteger)i] forKey:@"konata.waveColor"];
            [wh rebuild];
        }];
    });

    NSMutableArray *presets = [NSMutableArray array];
    for (NSDictionary *p in CLDKonataPresets()) {
        BOOL on = CLDKonataPresetActive(p);
        NSString *name = [p[@"name"] isKindOfClass:NSString.class] && [p[@"name"] length] ? p[@"name"] : CLDL(@"Пресет");
        CLDRowView *r = CLDKRow(@"photo", name, on ? CLDL(@"Включён") : nil, ^{ if (wh) CLDKPresetPanel(wh, p); });
        NSString *img = p[@"image"];
        r.picture = ([img isKindOfClass:NSString.class] && img.length ? [UIImage imageWithContentsOfFile:CLDKonataInside(img).path] : nil) ?: CLDKonataBuiltinImage();
        [presets addObject:r];
    }
    [presets addObject:CLDKRow(@"plus", CLDL(@"Сохранить картинку и звук"), nil, ^{ if (wh) CLDKPresetSave(wh); })];
    return @[
        @[@"", @[walk, sound, pic]],
        @[CLDL(@"По нажатию"), @[touch, effect, tapPic, words, chance]],
        @[CLDL(@"Звук"), @[file, CLDKRow(@"play.circle", CLDL(@"Послушать"), nil, ^{ CLDKonataPlaySound(); }), vol, vary]],
        @[CLDL(@"Волна"), @[wave, colour]],
        @[CLDL(@"Пресеты"), presets],
    ];
}
// «Где ходят»: the phone's foot with the konatas on it, dragged up and down; the words under it say how far.
UIView *CLDKonataWalk(void) {
    CLDKonataPreview *pre = [CLDKonataPreview new];
    pre.count = CLDKonataCount();
    pre.offset = CLDKonataOffset();
    [pre.heightAnchor constraintEqualToConstant:263].active = YES;
    UILabel *level = [UILabel new];
    level.font = [CLDTheme.shared m3FontOfSize:14 wght:600];
    level.textAlignment = NSTextAlignmentCenter;
    CLDWear(level, -1, CLDRolePrimary);
    void (^show)(CGFloat) = ^(CGFloat offset) {
        long n = lround(fabs(offset));
        level.text = n < 2 ? CLDL(@"Чуть выше таббара") : [NSString stringWithFormat:CLDL(@"%@ на %ld"), offset < 0 ? CLDL(@"Выше") : CLDL(@"Ниже"), n];
    };
    show(pre.offset);
    __weak CLDKonataPreview *wp = pre;
    pre.accessibilityValue = level.text;
    pre.onOffset = ^(CGFloat offset, BOOL done) {
        show(offset);
        wp.accessibilityValue = level.text;
        if (done) [CLDSettings.shared setObject:@(round(offset)) forKey:@"konata.offset"];
    };
    UIStackView *all = [[UIStackView alloc] initWithArrangedSubviews:@[pre, level]];
    all.axis = UILayoutConstraintAxisVertical;
    all.spacing = 14;
    return all;
}
// Frame 27's two rows.
NSArray<CLDRowView *> *CLDKonataPictureRows(UIViewController *vc) {
    __weak CLDKonataHostVC *wh = (CLDKonataHostVC *)vc;
    CLDRowView *own = CLDKRow(@"photo", CLDL(@"Своя картинка"), nil, ^{
        if (wh) CLDKonataPickImage(wh, ^(NSString *status) { [wh rebuild]; if (status.length) [wh say:CLDL(@"Коната") text:status]; });
    });
    CLDRowView *back = CLDKRow(@"arrow.counterclockwise", CLDL(@"Вернуть конату"), nil, ^{
        if (!CLDKonataHasCustomImage()) { [wh say:CLDL(@"Коната") text:CLDL(@"Стандартная картинка уже стоит")]; return; }
        CLDKonataResetImage();
        [wh rebuild];
    });
    return @[own, back];
}

// 2.1.1 version gate: a revoked version installs none of these hooks (explicit %ctor instead of Logos auto-init).
BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    %init;
}
