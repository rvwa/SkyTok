// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// The feed's seek bar the way Material 3 draws one (24.12, owner: «волну-полоску перемотки возьми с эталона»): what has been
// watched is a wave in the accent colour, 4 pt thick, 28 pt long, 3 pt high, which moves while the video plays and lies flat
// when it stops; 5 pt of air; a short upright handle, 4 × 18, which grows to 5 × 24 under the finger; the rest is a faint
// straight line with a dot at its end. AWEFeedPlayerBottomProgressBar (feed and opened videos, a slider) keeps its touch
// handling, only its own picture is hidden.
//
// One clock draws the bars that can be seen and stops by itself: a paused, covered or scrolled-away bar costs nothing.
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
- (BOOL)step:(CFTimeInterval)now;               // draws; NO = nothing moves any more
- (void)recolor;
@end

static NSHashTable<CLDSeekWaveView *> *gMoving;
static CADisplayLink *gWaveLink;
@interface CLDSeekClock : NSObject
@end
@implementation CLDSeekClock
+ (void)tick:(CADisplayLink *)l {
    for (CLDSeekWaveView *v in gMoving.allObjects) if (![v step:l.timestamp]) [gMoving removeObject:v];
    if (!gMoving.count) { [gWaveLink invalidate]; gWaveLink = nil; }
}
+ (void)wake:(CLDSeekWaveView *)v {
    if (!gMoving) gMoving = [NSHashTable weakObjectsHashTable];
    [gMoving addObject:v];
    if (gWaveLink) return;
    gWaveLink = [CADisplayLink displayLinkWithTarget:CLDSeekClock.class selector:@selector(tick:)];
    float hz = NSProcessInfo.processInfo.isLowPowerModeEnabled ? 30 : 60;
    gWaveLink.preferredFrameRateRange = CAFrameRateRangeMake(30, hz, hz);
    [gWaveLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}
@end

@implementation CLDSeekWaveView {
    CAShapeLayer *_wave, *_rest;
    CALayer *_dot, *_knob;
    double _from, _to;                 // the drawn fraction goes between them in _over seconds from _t0
    CFTimeInterval _t0, _over, _last;  // _last: the frame before
    CFTimeInterval _moved, _beat;      // when the player last moved it on, and how often it does
    CGFloat _phase, _high, _grip;      // the wave's place and height, 0…1 of the finger's hold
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

// On the screen, not faded out and not scrolled away.
- (BOOL)seen {
    UIWindow *w = self.window;
    if (!w || self.alpha < 0.02) return NO;
    int n = 0;
    for (UIView *u = self; u && n < 40; u = u.superview, n++) if (u.hidden || u.alpha < 0.02) return NO;
    return CGRectIntersectsRect([self convertRect:self.bounds toView:w], w.bounds);
}

- (BOOL)step:(CFTimeInterval)now {
    if (![self seen]) { _last = 0; return NO; }   // the next value or layout wakes it
    CGFloat dt = _last > 0 ? MIN(0.05, now - _last) : 0;
    _last = now;
    // the player tells where it is a few times a second (long videos every two): silent for longer than usual = paused
    BOOL plays = !_held && _moved > 0 && now - _moved < MIN(2.6, MAX(0.7, _beat * 1.8));
    CGFloat high = plays ? kRise : 0, grip = _held ? 1 : 0;
    _high += (high - _high) * MIN(1, dt * 8);
    _grip += (grip - _grip) * MIN(1, dt * 14);
    if (plays) _phase = fmod(_phase + dt * kLambda * 1.2, kLambda);
    if (fabs(_high - high) < 0.04) _high = high;
    if (fabs(_grip - grip) < 0.01) _grip = grip;
    [self drawAt:[self shownAt:now]];
    return plays || _high != high || _grip != grip || now < _t0 + _over;
}
- (void)drawAt:(double)f {
    CGSize s = self.bounds.size;
    if (s.width < 8) return;
    CGFloat mid = s.height / 2, thick = 4 + 2 * _grip, at = s.width * MIN(1, MAX(0, f));
    CGFloat half = 2 + 0.5 * _grip, tall = 9 + 3 * _grip;
    CGMutablePathRef w = CGPathCreateMutable(), r = CGPathCreateMutable();
    CGFloat to = at - kAir, x0 = thick / 2, k = 2 * M_PI / kLambda;
    if (to > x0) {
        CGPathMoveToPoint(w, NULL, x0, mid + sin((x0 + _phase) * k) * _high);
        if (_high > 0) for (CGFloat x = x0 + 2; x < to; x += 2) CGPathAddLineToPoint(w, NULL, x, mid + sin((x + _phase) * k) * _high);
        CGPathAddLineToPoint(w, NULL, to, mid + sin((to + _phase) * k) * _high);
    }
    CGFloat from = at + kAir + 2, end = s.width - thick / 2;
    if (from < end) { CGPathMoveToPoint(r, NULL, from, mid); CGPathAddLineToPoint(r, NULL, end, mid); }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _wave.path = w; _rest.path = r;
    _wave.lineWidth = _rest.lineWidth = thick;
    CGFloat d = thick / 1.2;
    _dot.frame = CGRectMake(end - d / 2, mid - d / 2, d, d);
    _dot.cornerRadius = d / 2;
    _knob.frame = CGRectMake(MIN(s.width - 2 * half, MAX(0, at - half)), mid - tall, 2 * half, 2 * tall);
    _knob.cornerRadius = half;
    [CATransaction commit];
    CGPathRelease(w); CGPathRelease(r);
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
    if (!_held) _moved = now;
    [CLDSeekClock wake:self];
}
- (void)setHeld:(BOOL)held {
    if (held == _held) return;
    _held = held;
    [CLDSeekClock wake:self];
}
- (void)didMoveToWindow { [super didMoveToWindow]; if (self.window) [CLDSeekClock wake:self]; }
- (void)layoutSubviews {
    [super layoutSubviews];
    _wave.frame = _rest.frame = self.bounds;
    [self drawAt:[self shownAt:CACurrentMediaTime()]];
    [CLDSeekClock wake:self];
}
@end

// 0.84 (owner: «добавь возможность вырубить кастомную полоску перемотки»): its own switch.
static BOOL CLDSeekWaveOn(void) { return [CLDSettings.shared boolForKey:@"feature.accentTint"] && [CLDSettings.shared boolForKey:@"feature.seekWave"]; }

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
    NSString *cn = NSStringFromClass(v.class);
    if ([cn containsString:@"Label"] || [cn containsString:@"Tip"] || [cn containsString:@"Hint"] || [cn containsString:@"Guide"] || [cn containsString:@"Bubble"]) return YES;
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
