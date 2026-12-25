// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// The feed's seek bar the way Material 3 draws one (24.12, owner: «волну-полоску перемотки возьми с эталона»): what has been
// watched is a wave in the accent colour, 4 pt thick, 28 pt long, 3 pt high, which moves while the video plays and lies flat
// when it stops; 5 pt of air; a short upright handle, 4 × 18, which grows to 5 × 24 under the finger; the rest is a faint
// straight line with a dot at its end. AWEFeedPlayerBottomProgressBar (feed and opened videos, a slider) keeps its touch
// handling, only its own picture is hidden.
//
// 25.12 (Saved 338252: «мод начал лагать»): the wave was drawn anew from the main thread sixty times a second for as long as a
// video played, while TikTok builds its next page on that same thread. It is made once now, one wavelength longer than the bar,
// and Core Animation moves it, its end, the rest of the line and the handle; the main thread is asked only when the player says
// where it is.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDSettings.h"
#import "CLDTheme.h"

static const void *kSeekWaveKey = &kSeekWaveKey;
static const CGFloat kLambda = 28, kRise = 3, kAir = 5;

@interface CLDSeekWaveView : UIView
@property (nonatomic) double fraction;
@property (nonatomic) BOOL held;                // the finger is on it
@property (nonatomic) CFTimeInterval valueAt;   // 2.1.1: when its slider last got a value from the player
@property (nonatomic) BOOL ghosted;             // hidden as a stale copy over a live bar
- (void)recolor;
@end

static NSString * const kGlide = @"cld.glide", * const kSwell = @"cld.swell";
static NSArray<NSString *> *CLDRunKeys(void) { return @[@"transform.translation.x", @"strokeStart", @"strokeEnd"]; }
static CAFrameRateRange CLDWaveRate(void) {
    float hz = NSProcessInfo.processInfo.isLowPowerModeEnabled ? 30 : 60;
    return CAFrameRateRangeMake(30, hz, hz);
}

@implementation CLDSeekWaveView {
    CAShapeLayer *_wave, *_rest;       // _wave: the bar's width and one wavelength more; its stroke's ends show what is watched
    CALayer *_dot, *_knob;
    double _from, _to;                 // the drawn fraction goes between them in _over seconds from _t0
    CFTimeInterval _t0, _over;
    CFTimeInterval _moved, _beat;      // when the player last moved it on, and how often it does
    CFTimeInterval _runAt;             // since when the wave moves
    BOOL _plays, _watched;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.userInteractionEnabled = NO;
        _rest = [CAShapeLayer layer];
        _wave = [CAShapeLayer layer];
        for (CAShapeLayer *l in @[_rest, _wave]) { l.fillColor = nil; l.lineCap = kCALineCapRound; l.lineJoin = kCALineJoinRound; [self.layer addSublayer:l]; }
        _dot = [CALayer layer];
        _knob = [CALayer layer];
        [self.layer addSublayer:_dot];
        [self.layer addSublayer:_knob];
        _beat = 0.5;
        [self recolor];
    }
    return self;
}
- (void)recolor {
    UIColor *c = CLDTheme.shared.accentBright;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _wave.strokeColor = _dot.backgroundColor = _knob.backgroundColor = c.CGColor;
    _rest.strokeColor = [c colorWithAlphaComponent:0.3].CGColor;
    [CATransaction commit];
}
- (double)shownAt:(CFTimeInterval)now { return _over > 0 && now < _t0 + _over ? _from + (_to - _from) * MAX(0, now - _t0) / _over : _to; }

// under the finger: 6 thick, the handle 5 × 24; else 4 and 4 × 18
- (CGFloat)thick { return _held ? 6 : 4; }
- (CGFloat)half { return _held ? 2.5 : 2; }
- (CGFloat)wide { return self.bounds.size.width; }
- (CGPathRef)newWave:(CGFloat)high CF_RETURNS_RETAINED {
    CGFloat mid = self.bounds.size.height / 2, end = self.wide + kLambda, k = 2 * M_PI / kLambda;
    CGMutablePathRef p = CGPathCreateMutable();
    CGPathMoveToPoint(p, NULL, 0, mid);
    for (CGFloat x = 2; x < end; x += 2) CGPathAddLineToPoint(p, NULL, x, mid + sin(x * k) * high);
    CGPathAddLineToPoint(p, NULL, end, mid + sin(end * k) * high);
    return p;
}
// where the parts stand with `f` watched
- (CGFloat)waveEnd:(double)f { return MAX(self.thick / 2, self.wide * f - kAir) / (self.wide + kLambda); }
- (CGFloat)restStart:(double)f { return MIN(1, (self.wide * f + kAir + 2) / (self.wide - self.thick / 2)); }
- (CGFloat)knobX:(double)f { return MIN(self.wide - self.half, MAX(self.half, self.wide * f)); }

// The end stands at once; what is left of the way there is added to it and runs out, so it adds up with the wave's own motion.
static void CLDGlideTo(CALayer *l, NSString *key, CGFloat from, CGFloat to, CFTimeInterval left) {
    [l setValue:@(to) forKeyPath:key];
    if (left < 0.02 || fabs(from - to) < 1e-6) { [l removeAnimationForKey:kGlide]; return; }
    CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:key];
    a.additive = YES;
    a.fromValue = @(from - to);
    a.toValue = @0;
    a.duration = left;
    a.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear];
    a.preferredFrameRateRange = CLDWaveRate();
    [l addAnimation:a forKey:kGlide];
}
- (void)aim {
    if (self.wide < 8) return;
    CFTimeInterval now = CACurrentMediaTime(), left = _over > 0 ? _t0 + _over - now : 0;
    double shown = MIN(1, MAX(0, [self shownAt:now])), to = MIN(1, MAX(0, _to));
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    CLDGlideTo(_wave, @"strokeEnd", [self waveEnd:shown], [self waveEnd:to], left);
    CLDGlideTo(_rest, @"strokeStart", [self restStart:shown], [self restStart:to], left);
    CLDGlideTo(_knob, @"position.x", [self knobX:shown], [self knobX:to], left);
    [CATransaction commit];
}
// what the finger's hold changes: at once, or in 0.18 s
- (void)gripAnimated:(BOOL)animated {
    CGFloat w = self.wide, mid = self.bounds.size.height / 2, thick = self.thick, d = thick / 1.2;
    if (w < 8) return;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    CGMutablePathRef line = CGPathCreateMutable();
    CGPathMoveToPoint(line, NULL, 0, mid);
    CGPathAddLineToPoint(line, NULL, w - thick / 2, mid);
    _rest.path = line;
    CGPathRelease(line);
    _wave.strokeStart = thick / 2 / (w + kLambda);
    [CATransaction commit];
    [CATransaction begin];
    if (animated) {
        [CATransaction setAnimationDuration:0.18];
        [CATransaction setAnimationTimingFunction:[CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut]];
    } else [CATransaction setDisableActions:YES];
    _wave.lineWidth = _rest.lineWidth = thick;
    _dot.bounds = CGRectMake(0, 0, d, d);
    _dot.cornerRadius = d / 2;
    _dot.position = CGPointMake(w - thick / 2, mid);
    _knob.bounds = CGRectMake(0, 0, 2 * self.half, _held ? 24 : 18);
    _knob.cornerRadius = self.half;
    [CATransaction commit];
}
// One wavelength to the left, for ever: the line goes and the ends of its stroke go against it, so they stand on the screen.
- (void)run {
    if (self.wide < 8) return;
    CGFloat part = kLambda / (self.wide + kLambda);
    CFTimeInterval at = [_wave convertTime:_runAt fromLayer:nil];
    for (NSString *key in CLDRunKeys()) {
        BOOL moves = [key hasPrefix:@"transform"];
        CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:key];
        a.additive = !moves;
        a.fromValue = @0;
        a.toValue = @(moves ? -kLambda : part);
        a.duration = 1 / 1.2;
        a.beginTime = at;
        a.repeatCount = INFINITY;
        a.removedOnCompletion = NO;   // it goes on after the app was away
        a.preferredFrameRateRange = CLDWaveRate();
        [_wave addAnimation:a forKey:key];
    }
}
- (void)setPlays:(BOOL)on {
    if (on == _plays) {
        if (on && ![_wave animationForKey:@"strokeEnd"]) [self run];
        return;
    }
    _plays = on;
    if (on && ![_wave animationForKey:@"strokeEnd"]) { _runAt = CACurrentMediaTime(); [self run]; }
    if (self.wide < 8) return;
    // it rises as it starts and lies flat as it stops, and only a flat one stands still
    CGPathRef was = NULL, now = [self newWave:on ? kRise : 0];   // kept: the shown layer is a copy that goes with its path
    if ([_wave animationForKey:kSwell]) was = CGPathRetain(((CAShapeLayer *)_wave.presentationLayer).path);
    if (!was) was = CGPathRetain(_wave.path);
    CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"path"];
    a.fromValue = (__bridge id)(was ?: now);
    a.duration = 0.35;
    a.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    a.preferredFrameRateRange = CLDWaveRate();
    __weak CLDSeekWaveView *weak = self;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [CATransaction setCompletionBlock:^{ [weak rest]; }];
    _wave.path = now;
    [_wave addAnimation:a forKey:kSwell];
    [CATransaction commit];
    CGPathRelease(now);
    CGPathRelease(was);
}
- (void)rest {
    if (_plays) return;
    for (NSString *key in CLDRunKeys()) [_wave removeAnimationForKey:key];
}
// the player tells where it is a few times a second (long videos every two): silent for longer than usual = paused
- (CFTimeInterval)patience { return MIN(2.6, MAX(0.7, _beat * 1.8)); }
- (void)watch:(CFTimeInterval)wait {
    _watched = YES;
    __weak CLDSeekWaveView *weak = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(wait * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [weak listen]; });
}
- (void)listen {
    CFTimeInterval left = _moved + self.patience - CACurrentMediaTime();
    if (_plays && left > 0.02) { [self watch:left]; return; }
    _watched = NO;
    [self setPlays:NO];
}

- (void)setFraction:(double)f {
    if (fabs(f - _fraction) < 0.00005) return;
    double was = _fraction;
    _fraction = f;
    CFTimeInterval now = CACurrentMediaTime(), dt = now - _moved;
    // Playing forward: it glides over the time since the last report. A step back, a big one or a new video: at once.
    BOOL glide = !_held && f > was && f - was < 0.25 && dt > 0.02 && dt < 2.4;
    if (glide) _beat = _beat * 0.6 + dt * 0.4;
    _from = glide ? [self shownAt:now] : f;
    _to = f;
    _t0 = now;
    _over = glide ? dt : 0;
    [self aim];
    if (_held) return;
    _moved = now;
    if (!self.window) return;
    [self setPlays:YES];
    if (!_watched) [self watch:self.patience];
}
- (void)setHeld:(BOOL)held {
    if (held == _held) return;
    _held = held;
    if (held) [self setPlays:NO];
    [self gripAnimated:YES];
    [self aim];
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (!self.window) return;
    [self aim];
    if (_plays) [self run];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    if (self.wide < 8) return;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _wave.frame = _rest.frame = self.bounds;
    [_wave removeAnimationForKey:kSwell];
    CGPathRef p = [self newWave:_plays ? kRise : 0];
    _wave.path = p;
    CGPathRelease(p);
    CGPoint at = _knob.position;
    _knob.position = CGPointMake(at.x, self.bounds.size.height / 2);
    [CATransaction commit];
    [self gripAnimated:NO];
    [self aim];
    if (_plays) [self run];
}
@end

// 0.84 (owner: «добавь возможность вырубить кастомную полоску перемотки»): its own switch.
static BOOL CLDSeekWaveOn(void) { return [CLDSettings.shared boolForKey:@"feature.accentTint"] && [CLDSettings.shared boolForKey:@"feature.seekWave"]; }

// How far below its middle a seek bar is drawn: the wave's handle under the finger, or TikTok's own thin line. The tab bar's
// side (CLDM3Hook.x) keeps that much of it clear.
CGFloat CLDSeekReach(UIView *bar) { return MAX(bar.bounds.size.height / 2, CLDSeekWaveOn() ? 12 : 0); }

static double CLDFractionOf(UISlider *s) {
    float span = s.maximumValue - s.minimumValue;
    return span > 0 ? (s.value - s.minimumValue) / span : 0;
}

// Everything the slider draws itself (tracks and TikTok's thumb): touches still go to the slider.
// 2.1.37 (owner: «иногда странная синяя полоска появляется поверх волны для перемотки»): on iOS 26+ the slider's own
// fill is not always inside a «VisualElement» view any more, and it showed through (in the accent's blue). Everything the
// slider has besides the wave is hidden, and its track colours are clear.
static const void *kSeekWaveKey2 = &kSeekWaveKey2;
// 18.12 (owner, Saved 328263: «тут нету текста от TikTok типа „потяните вниз для x2“»): every view of the bar but the wave
// was hidden, TikTok's hints and labels on it too. A view that holds words (a label, a tip, a bubble) is left as it is.
static BOOL CLDHoldsWords(UIView *v, int depth) {
    if ([v isKindOfClass:UILabel.class]) return YES;
    Class c = v.class;
    if (CLDClassHas(c, @"Label") || CLDClassHas(c, @"Tip") || CLDClassHas(c, @"Hint") || CLDClassHas(c, @"Guide") || CLDClassHas(c, @"Bubble")) return YES;
    if (depth <= 0) return NO;
    for (UIView *s in v.subviews) if (CLDHoldsWords(s, depth - 1)) return YES;
    return NO;
}
static void CLDHideTracks(UIView *bar, BOOL hide) {
    __unsafe_unretained UIView *wave = objc_getAssociatedObject(bar, kSeekWaveKey2);   // compared, never messaged
    for (UIView *v in bar.subviews) {
        if (v == wave) continue;
        if (CLDHoldsWords(v, 3)) continue;   // TikTok shows and hides them itself
        if (CLDClassHas(v.class, @"VisualElement")) for (UIView *t in v.subviews) t.alpha = hide ? 0 : 1;
        else v.alpha = hide ? 0 : 1;
    }
    if (![bar isKindOfClass:UISlider.class]) return;
    UISlider *s = (UISlider *)bar;
    static const void *kTrackColorsKey = &kTrackColorsKey;   // TikTok's own track colours, back when the wave goes
    if (hide) {
        if (!objc_getAssociatedObject(s, kTrackColorsKey))
            objc_setAssociatedObject(s, kTrackColorsKey, @[s.minimumTrackTintColor ?: (id)NSNull.null, s.maximumTrackTintColor ?: (id)NSNull.null], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (![s.minimumTrackTintColor isEqual:UIColor.clearColor]) s.minimumTrackTintColor = UIColor.clearColor;
        if (![s.maximumTrackTintColor isEqual:UIColor.clearColor]) s.maximumTrackTintColor = UIColor.clearColor;
    } else {
        NSArray *was = objc_getAssociatedObject(s, kTrackColorsKey);
        if (was.count == 2) {
            s.minimumTrackTintColor = was[0] == NSNull.null ? nil : was[0];
            s.maximumTrackTintColor = was[1] == NSNull.null ? nil : was[1];
            objc_setAssociatedObject(s, kTrackColorsKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
}

// A transparent thumb: TikTok's round knob never shows, even for the moment of a scrub when
// the slider rebuilds its thumb view (owner 0.48: «на секунду появляется старый кружок»).
static UIImage *CLDClearThumb(void) {
    static UIImage *img;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        img = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(1, 1)] imageWithActions:^(__unused UIGraphicsImageRendererContext *c) {}];
    });
    return img;
}
static __thread BOOL gSettingThumb = NO;
static NSHashTable<UISlider *> *gWaveBars;

static void CLDSeekWaveUpdate(UISlider *bar) {
    if (!gWaveBars) gWaveBars = [NSHashTable weakObjectsHashTable];
    [gWaveBars addObject:bar];   // with the wave off too: the switch is felt at once
    CLDSeekWaveView *w = objc_getAssociatedObject(bar, kSeekWaveKey);
    if (!CLDSeekWaveOn()) {
        if (w) {
            [w removeFromSuperview];
            objc_setAssociatedObject(bar, kSeekWaveKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            objc_setAssociatedObject(bar, kSeekWaveKey2, nil, OBJC_ASSOCIATION_ASSIGN);
            CLDHideTracks(bar, NO);
        }
        return;
    }
    if (!w) {
        w = [CLDSeekWaveView new];
        w.valueAt = CACurrentMediaTime();
        objc_setAssociatedObject(bar, kSeekWaveKey, w, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (w.superview != bar) [bar insertSubview:w atIndex:0];
    w.held = bar.isTracking;
    objc_setAssociatedObject(bar, kSeekWaveKey2, w, OBJC_ASSOCIATION_ASSIGN);
    // Taller than the 2 pt bar: the handle is 24 under the finger; centred on it.
    CGRect b = bar.bounds;
    CGFloat h = 26;
    CGFloat x0 = 0, wide = b.size.width;
    // 15.12 (owner, Saved 324991: «сделать шоб эта фигня с края экрана была? а то смотрится говняно»): TikTok's bar stops a
    // little short of the screen's sides; the wave runs edge to edge instead, when the bar nearly spans the screen anyway
    // (the feed), and the progress is measured across the whole width.
    UIWindow *win = bar.window;
    if (win && CGAffineTransformIsIdentity(bar.transform)) {
        CGRect inWin = [bar convertRect:b toView:nil];
        CGFloat W = win.bounds.size.width;
        if (inWin.origin.x >= 0 && inWin.origin.x < 40 && CGRectGetMaxX(inWin) > W - 40 && inWin.size.width > W * 0.75) {
            x0 = -inWin.origin.x;
            wide = W;
        }
    }
    w.frame = CGRectMake(x0, (b.size.height - h) / 2.0, wide, h);
    w.fraction = CLDFractionOf(bar);
    CLDHideTracks(bar, YES);
    if ([bar thumbImageForState:UIControlStateNormal] != CLDClearThumb()) {
        gSettingThumb = YES;
        for (NSNumber *st in @[@(UIControlStateNormal), @(UIControlStateHighlighted), @(UIControlStateSelected)])
            [bar setThumbImage:CLDClearThumb() forState:st.unsignedIntegerValue];
        gSettingThumb = NO;
    }
}

// 2.1.1 (owner: «полоска перемотки иногда двоится: фантомная неподвижная полоска, не исчезает до перезапуска»):
// TikTok sometimes leaves a retired progress bar in the cell and lays a new one over the same place — the old
// one keeps OUR wave (TikTok only hides its own drawing), frozen. A wave whose slider has had no value for 1.5 s
// while another bar over the same spot is being fed by the player is such a leftover: it fades out (and comes
// back on its own if the player ever feeds its slider again).
// 18.12 (owner, Saved 329860: «иногда пропадает полоска перемотки»): any fed bar over the same spot faded the other — the
// feed's bar under an opened video, a paused cell's bar during a scroll. TikTok's leftover lies in the same cell as the new
// bar, so only a bar of the same cell (or the same holder) is faded now.
static UIView *CLDCellOf(UIView *v) {
    for (int n = 0; v && n < 24; n++, v = v.superview)
        if ([v isKindOfClass:UICollectionViewCell.class] || [v isKindOfClass:UITableViewCell.class]) return v;
    return nil;
}
static void CLDGhostStale(UISlider *live, CLDSeekWaveView *lw) {
    static CFTimeInterval lastScan;
    CFTimeInterval now = CACurrentMediaTime();
    if (now - lastScan < 0.5 || !live.window) return;
    lastScan = now;
    CGRect lf = [live convertRect:live.bounds toView:nil];
    for (UISlider *b in gWaveBars.allObjects) {
        if (b == live || b.window != live.window) continue;
        CLDSeekWaveView *w = objc_getAssociatedObject(b, kSeekWaveKey);
        if (!w || w.ghosted || now - w.valueAt < 1.5) continue;
        CGRect f = [b convertRect:b.bounds toView:nil];
        if (!CGRectIntersectsRect(CGRectInset(f, 0, -12), lf)) continue;
        UIView *cb = CLDCellOf(b);
        if (b.superview != live.superview && (!cb || cb != CLDCellOf(live))) continue;
        w.ghosted = YES;
        [UIView animateWithDuration:0.2 animations:^{ w.alpha = 0; }];
    }
}

static void CLDSeekWaveValue(UISlider *bar) {
    CLDSeekWaveView *w = objc_getAssociatedObject(bar, kSeekWaveKey);
    if (!w) return;
    w.valueAt = CACurrentMediaTime();
    if (w.ghosted) { w.ghosted = NO; w.alpha = 1; }
    CLDGhostStale(bar, w);
    w.held = bar.isTracking;
    w.fraction = CLDFractionOf(bar);
    if (bar.isTracking) CLDHideTracks(bar, YES);   // a scrub may bring TikTok's knob view back
}

%hook AWEFeedPlayerBottomProgressBar
- (void)endTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    %orig;
    ((CLDSeekWaveView *)objc_getAssociatedObject(self, kSeekWaveKey)).held = NO;
}
- (void)cancelTrackingWithEvent:(UIEvent *)event {
    %orig;
    ((CLDSeekWaveView *)objc_getAssociatedObject(self, kSeekWaveKey)).held = NO;
}
- (void)layoutSubviews {
    %orig;
    @try { CLDSeekWaveUpdate((UISlider *)self); } @catch (__unused NSException *e) {}
}
- (void)setValue:(float)value {
    %orig;
    CLDSeekWaveValue((UISlider *)self);
}
// The player also moves it with -setValue:animated:, which does not go through -setValue:
// (owner 0.34: on long videos the wave only caught up in big jumps).
- (void)setValue:(float)value animated:(BOOL)animated {
    %orig;
    CLDSeekWaveValue((UISlider *)self);
}
- (void)setThumbImage:(UIImage *)image forState:(UIControlState)state {
    if (!gSettingThumb && objc_getAssociatedObject(self, kSeekWaveKey)) image = CLDClearThumb();
    %orig(image, state);
}
%end

// 2.1.1 version gate: a revoked version installs none of these hooks (explicit %ctor instead of Logos auto-init).
BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    %init;
    void (^again)(NSNotification *) = ^(__unused NSNotification *n) {
        for (UISlider *b in gWaveBars.allObjects) {
            [(CLDSeekWaveView *)objc_getAssociatedObject(b, kSeekWaveKey) recolor];
            @try { CLDSeekWaveUpdate(b); } @catch (__unused NSException *e) {}
        }
    };
    for (NSString *n in @[CLDSettingsDidChangeNotification, CLDDesignDidChangeNotification])
        [NSNotificationCenter.defaultCenter addObserverForName:n object:nil queue:NSOperationQueue.mainQueue usingBlock:again];
}
