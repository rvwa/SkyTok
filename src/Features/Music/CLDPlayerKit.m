// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// The parts every music player is built from (25.12, by the owner's drawing of the sound page): the look, the wave, the cookie
// play button, connected buttons, a running title, the cover banner, the card.
#import "CLDPlayerKit.h"
#import "CLDM3Motion.h"
#import "CLDTheme.h"
#import "CLDHomeParts.h"
#import "CLDGlassPlate.h"
#import "CLDBento.h"
#import "CLDLoc.h"

UIFont *CLDMusicFont(CGFloat size, UIFontWeight weight);   // CLDProfileMusic.m

static BOOL Calm(void) { return UIAccessibilityIsReduceMotionEnabled(); }
static CGFloat Within(CGFloat v) { return MAX(0, MIN(1, v)); }

NSString *CLDPlayerTime(double s) {
    if (!isfinite(s) || s < 0) s = 0;
    return [NSString stringWithFormat:@"%d:%02d", (int)s / 60, (int)s % 60];
}

#pragma mark - colours

@interface CLDPlayerLook ()
@property (nonatomic, readwrite) BOOL dark;
@property (nonatomic, strong, readwrite) UIColor *ground, *over, *card, *track, *wave, *text, *soft, *edge, *button, *onButton, *buttonSign,
    *chosen, *onChosen, *cookie, *onCookie, *cookieOn, *onCookieOn, *pillA, *onPillA, *pillB, *onPillB;
@end
@implementation CLDPlayerLook
+ (instancetype)dark:(BOOL)dark seed:(UIColor *)seed {
    CLDPlayerLook *k = [self new];
    k.dark = dark;
    CLDDesign design = CLDTheme.shared.design;
    if (design == CLDDesignNothing) {
        UIColor *(^h)(uint32_t) = ^UIColor *(uint32_t v) { return [CLDTheme colorFromHex:v]; };
        UIColor *ink = h(dark ? 0xF5F5F5 : 0x0A0A0A), *paper = h(dark ? 0x0A0A0A : 0xFFFFFF), *plate = h(dark ? 0x262626 : 0xE4E4E4);
        k.ground = k.over = h(dark ? 0x000000 : 0xF2F2F2);
        k.card = h(dark ? 0x141414 : 0xFFFFFF);
        k.edge = h(dark ? 0x2C2C2C : 0xD6D6D6);
        k.track = h(dark ? 0x444444 : 0xCFCFCF);
        k.wave = k.text = ink;
        k.soft = h(dark ? 0x9E9E9E : 0x666666);
        k.button = plate; k.onButton = k.buttonSign = ink;
        k.chosen = ink; k.onChosen = paper;
        k.cookie = k.card; k.onCookie = ink; k.cookieOn = ink; k.onCookieOn = paper;
        k.pillA = ink; k.onPillA = paper; k.pillB = plate; k.onPillB = ink;
        return k;
    }
    BOOL glass = design == CLDDesignGlass;
    UIColor *from = seed ?: [CLDTheme m3Seed];
    UIColor *(^tone)(CGFloat, CGFloat) = ^UIColor *(CGFloat l, CGFloat chroma) {
        return glass && !seed ? [CLDTheme glassTone:l chroma:chroma] : [CLDTheme m3Tone:from chroma:chroma turn:0 tone:l];
    };
    k.over = glass ? [CLDTheme colorFromHex:dark ? 0x121212 : 0xFFFFFF] : tone(dark ? 17 : 98, dark ? 3 : 2);
    k.ground = glass ? nil : k.over;
    if (dark) {   // the owner's drawing, read off it in tones: page 17, card 29, line 44, buttons 40, pills 72 and 45
        k.card = tone(29, 9); k.track = tone(46, 9); k.wave = tone(80, 36);
        k.text = tone(96, 3); k.soft = tone(82, 6);
        k.button = tone(40, 50); k.onButton = UIColor.whiteColor; k.buttonSign = tone(86, 26);
        k.chosen = tone(80, 36); k.onChosen = tone(16, 30);
        k.cookie = k.card; k.onCookie = UIColor.whiteColor; k.cookieOn = tone(80, 36); k.onCookieOn = tone(18, 34);
        k.pillA = tone(72, 32); k.onPillA = tone(6, 6); k.pillB = tone(45, 40); k.onPillB = tone(97, 3);
    } else {
        k.card = tone(92, 7); k.track = tone(77, 9); k.wave = tone(40, 50);
        k.text = tone(10, 4); k.soft = tone(34, 8);
        k.button = tone(40, 50); k.onButton = UIColor.whiteColor; k.buttonSign = tone(90, 20);
        k.chosen = tone(84, 30); k.onChosen = tone(12, 30);
        k.cookie = k.card; k.onCookie = tone(14, 16); k.cookieOn = tone(40, 50); k.onCookieOn = UIColor.whiteColor;
        k.pillA = tone(84, 30); k.onPillA = tone(8, 10); k.pillB = tone(40, 46); k.onPillB = UIColor.whiteColor;
    }
    return k;
}
@end

#pragma mark - the wave

// One line at the bar's middle: what is played, then the handle, then what is left. A playing track waves (amplitude 3.2,
// wavelength 36, a cycle in 1.3 s), easing to nothing over 18 pt at both ends; held or paused it straightens. The clock runs
// only while something on it moves.
@interface CLDWaveBar () <UIGestureRecognizerDelegate>
@end
@implementation CLDWaveBar {
    CAShapeLayer *_line, *_rest;
    CALayer *_knob, *_dot;
    CADisplayLink *_clock;
    CFTimeInterval _t0, _was, _seekAt, _toldAt, _markAt;
    double _shown, _seekTo, _amp, _pace, _mark;   // _pace: how much of the track goes by in a second
    CGFloat _here, _grip;                          // the handle: 0 none … 1; 1 … 1.35 under a finger
    BOOL _dragging, _touched, _drawn;
    UIPanGestureRecognizer *_pan;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        _thick = 4; _inset = 10; _grip = 1; _here = 1;
        _line = [CAShapeLayer layer]; _rest = [CAShapeLayer layer];
        for (CAShapeLayer *l in @[_rest, _line]) { l.fillColor = nil; l.lineCap = kCALineCapRound; [self.layer addSublayer:l]; }
        _knob = [CALayer layer]; _dot = [CALayer layer];
        [self.layer addSublayer:_dot]; [self.layer addSublayer:_knob];
        _pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(drag:)];
        _pan.delegate = self;
        [self addGestureRecognizer:_pan];
        [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(drag:)]];
        _t0 = CACurrentMediaTime();
        self.isAccessibilityElement = YES;
        self.accessibilityLabel = CLDL(@"Перемотка");
        self.accessibilityTraits = UIAccessibilityTraitAdjustable;
    }
    return self;
}
- (BOOL)held { return _dragging || _touched; }
- (void)setStill:(BOOL)still { _still = still; self.userInteractionEnabled = !still; self.isAccessibilityElement = !still; [self setNeedsLayout]; }
- (void)setInk:(UIColor *)ink { _ink = ink; [self setNeedsLayout]; }
- (void)setRestInk:(UIColor *)ink { _restInk = ink; [self setNeedsLayout]; }
// While a finger is on it the player's own reports do not move it; for 0.8 s after a seek the old place still coming in is not
// taken (2.1.80: «ползунок песни часто дёргается»). Between two reports the line goes on at the pace of the last ones.
- (void)setProgress:(double)p {
    if (!isfinite(p)) p = 0;
    if (_dragging) return;
    CFTimeInterval now = CACurrentMediaTime();
    if (now - _seekAt < 0.8 && fabs(p - _seekTo) > 0.02) return;
    double gone = now - _markAt;
    if (_markAt <= 0 || p < _mark || p - _mark > 0.08) { _pace = 0; _mark = p; _markAt = now; }
    else if (gone >= 0.4) { _pace = MIN(0.2, (p - _mark) / gone); _mark = p; _markAt = now; }
    _progress = p;
    _toldAt = now;
    [self wake];
}
- (void)setPlaying:(BOOL)playing { if (_playing == playing) return; _playing = playing; _markAt = 0; [self wake]; }
- (void)setIdle:(BOOL)idle {
    if (_idle == idle) return;
    _idle = idle;
    __weak CLDWaveBar *ws = self;
    if (!self.window) { _here = idle ? 0 : 1; [self setNeedsLayout]; return; }
    CLDSpringTo(self, @"here", CLDSpringDefault, _here, idle ? 0 : 1, ^(CGFloat v) { CLDWaveBar *me = ws; if (me) { me->_here = v; [me draw]; } }, nil);
}
- (double)aim {
    if (_idle) return 0;
    double p = _progress;
    if (_playing && !_dragging && _pace > 0) p += _pace * MIN(0.7, CACurrentMediaTime() - _toldAt);
    return Within(p);
}
- (double)height { return _playing && !_dragging && !_idle && !Calm() ? 1 : 0; }
- (BOOL)moves { return (_playing && !_idle) || fabs(_amp - [self height]) > 0.002 || fabs([self aim] - _shown) > 0.0003; }
- (void)wake {
    if (!self.window || _clock) return;
    if (![self moves]) { [self draw]; return; }
    _was = CACurrentMediaTime();
    _clock = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick)];
    if (@available(iOS 15.0, *)) _clock.preferredFrameRateRange = _still ? CAFrameRateRangeMake(24, 30, 30) : CAFrameRateRangeMake(30, 60, 60);
    [_clock addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}
- (void)rest { [_clock invalidate]; _clock = nil; }
- (void)tick {
    CFTimeInterval now = CACurrentMediaTime(), dt = MIN(0.1, now - _was);
    _was = now;
    double aim = [self aim], amp = [self height];
    _shown = _dragging || Calm() ? aim : _shown + (aim - _shown) * (1 - exp(-dt / 0.09));
    if (fabs(aim - _shown) < 0.0003) _shown = aim;
    _amp += (amp - _amp) * (1 - exp(-dt / 0.12));
    if (fabs(_amp - amp) < 0.002) _amp = amp;
    [self draw];
    if (![self moves]) [self rest];
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self rest];
    if (!self.window) return;
    _shown = [self aim];
    [self wake];
}
- (void)dealloc { [_clock invalidate]; }
- (void)layoutSubviews {
    [super layoutSubviews];
    if (!_drawn) { _drawn = YES; _shown = [self aim]; }
    [self draw];
}
- (void)draw {
    CGFloat W = self.bounds.size.width, mid = self.bounds.size.height / 2, x0 = _inset, x1 = MAX(x0 + 1, W - _inset);
    if (W < 4) return;
    CGFloat here = _still ? 0 : MAX(0, _here), radius = (_thick / 2 + 5) * _grip * here, air = _still ? _thick : 4 * here;
    CGFloat x = x0 + (x1 - x0) * Within(_shown), end = x - radius - air, from = x + radius + air;
    if (_still) { end = x; from = MIN(x1, x + (x > x0 ? _thick + 3 : 0)); }
    UIColor *ink = [self.ink ?: CLDTheme.shared.accentBright resolvedColorWithTraitCollection:self.traitCollection];
    UIColor *rest = self.restInk ? [self.restInk resolvedColorWithTraitCollection:self.traitCollection] : [ink colorWithAlphaComponent:0.3];
    double phase = fmod((CACurrentMediaTime() - _t0) / 1.3, 1.0);
    CGFloat high = MIN(3.2, MAX(0, mid - _thick / 2)) * _amp;
    UIBezierPath *w = [UIBezierPath bezierPath];
    if (end > x0 + 0.5) {
        for (CGFloat px = x0;; px = MIN(end, px + 2)) {
            CGFloat env = Within(MIN((px - x0) / 18, (end - px) / 18));
            CGPoint at = CGPointMake(px, mid + sin(((px - x0) / 36 - phase) * M_PI * 2) * high * env);
            if (px == x0) [w moveToPoint:at]; else [w addLineToPoint:at];
            if (px >= end) break;
        }
    }
    UIBezierPath *r = [UIBezierPath bezierPath];
    if (x1 > from + 0.5) { [r moveToPoint:CGPointMake(from, mid)]; [r addLineToPoint:CGPointMake(x1, mid)]; }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _line.lineWidth = _rest.lineWidth = _thick;
    _line.path = w.CGPath; _line.strokeColor = ink.CGColor;
    _rest.path = r.CGPath; _rest.strokeColor = rest.CGColor;
    _knob.bounds = CGRectMake(0, 0, radius * 2, radius * 2);
    _knob.position = CGPointMake(x, mid);
    _knob.cornerRadius = radius;
    _knob.backgroundColor = ink.CGColor;
    _dot.frame = CGRectMake(x1 - 2, mid - 2, 4, 4);
    _dot.cornerRadius = 2;
    _dot.backgroundColor = ink.CGColor;
    _dot.opacity = _still ? 0 : here * Within((x1 - x - radius - 4) / 8);
    [CATransaction commit];
}
- (void)grip:(BOOL)on {
    __weak CLDWaveBar *ws = self;
    CLDSpringTo(self, @"grip", CLDSpringFast, _grip, on ? 1.35 : 1, ^(CGFloat v) { CLDWaveBar *me = ws; if (me) { me->_grip = v; [me draw]; } }, nil);
}
- (void)touchesBegan:(NSSet<UITouch *> *)t withEvent:(UIEvent *)e { _touched = YES; [self grip:YES]; [super touchesBegan:t withEvent:e]; }
- (void)touchesEnded:(NSSet<UITouch *> *)t withEvent:(UIEvent *)e { _touched = NO; if (!_dragging) [self grip:NO]; [super touchesEnded:t withEvent:e]; }
- (void)touchesCancelled:(NSSet<UITouch *> *)t withEvent:(UIEvent *)e { _touched = NO; if (!_dragging) [self grip:NO]; [super touchesCancelled:t withEvent:e]; }
- (void)drag:(UIGestureRecognizer *)g {
    BOOL tap = g != _pan, end = tap || g.state >= UIGestureRecognizerStateEnded;
    double f = Within(([g locationInView:self].x - _inset) / MAX(1, self.bounds.size.width - _inset * 2));
    if (!_idle) _progress = f;
    _dragging = !end;
    _pace = 0; _markAt = 0;
    if (!tap && !_idle) _shown = f;   // a tap: the line glides there
    [self grip:!end];
    if (!end) {
        if (self.onDrag && !_idle) self.onDrag(f);
        [self draw];
        return;
    }
    if (g.state == UIGestureRecognizerStateFailed) return;
    if (!_idle) { _seekAt = CACurrentMediaTime(); _seekTo = f; }
    [self wake];
    if (self.onSeek) self.onSeek(f);
}
// only a sideways pull is a seek: the page under it still scrolls, the sheet it lies in still comes down
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    if (g != _pan) return [super gestureRecognizerShouldBegin:g];
    CGPoint v = [_pan velocityInView:self];
    return fabs(v.x) > fabs(v.y);
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)o {
    return g == _pan && [o isKindOfClass:UIPanGestureRecognizer.class] && ![o isKindOfClass:UIScreenEdgePanGestureRecognizer.class];
}
- (NSString *)accessibilityValue { return self.say ? self.say(_progress) : [NSString stringWithFormat:@"%d%%", (int)round(_progress * 100)]; }
- (void)nudge:(double)by {
    double f = Within(_progress + by);
    _progress = _seekTo = f;
    _seekAt = CACurrentMediaTime();
    [self wake];
    if (self.onSeek) self.onSeek(f);
}
- (void)accessibilityIncrement { [self nudge:0.05]; }
- (void)accessibilityDecrement { [self nudge:-0.05]; }
@end

#pragma mark - play

// 0 the cookie, 1 the soft square; it makes a quarter-turn on the way. Nothing keeps its plain circle. The two outlines are
// worked out once: only the way between them changes from frame to frame.
static UIBezierPath *Cookie(CGRect b, CGFloat t, BOOL plain) {
    enum { n = 192 };
    static CGFloat lobes[n], square[n], co[n], si[n];
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        for (int i = 0; i < n; i++) {
            double a = 2 * M_PI * i / n;
            co[i] = cos(a); si[i] = sin(a);
            lobes[i] = 0.955 + 0.045 * cos(12 * a);
            square[i] = 0.87 / pow(pow(fabs(cos(a)), 5) + pow(fabs(sin(a)), 5), 0.2);
        }
    });
    CGFloat turn = plain ? 0 : t * M_PI_2, ct = cos(turn), st = sin(turn), rx = b.size.width / 2, ry = b.size.height / 2;
    CGFloat cx = CGRectGetMidX(b), cy = CGRectGetMidY(b);
    CGMutablePathRef p = CGPathCreateMutable();
    for (int i = 0; i < n; i++) {
        CGFloat from = plain ? 0.98 : lobes[i], r = from + (square[i] - from) * t;
        CGFloat x = cx + rx * r * (co[i] * ct - si[i] * st), y = cy + ry * r * (si[i] * ct + co[i] * st);
        if (i) CGPathAddLineToPoint(p, NULL, x, y); else CGPathMoveToPoint(p, NULL, x, y);
    }
    CGPathCloseSubpath(p);
    UIBezierPath *out = [UIBezierPath bezierPathWithCGPath:p];
    CGPathRelease(p);
    return out;
}
@implementation CLDCookieButton {
    CLDPlayMorph *_mark;
    CLDShapeSpinner *_wait;
    CLDPlayerLook *_look;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        _mark = [CLDPlayMorph new];
        _wait = [CLDShapeSpinner new];
        _wait.hidden = YES;
        for (UIView *v in @[_mark, _wait]) [self.face addSubview:v];
        self.accessibilityLabel = CLDL(@"Играть");
    }
    return self;
}
- (BOOL)playing { return self.on; }
- (void)wear:(CLDPlayerLook *)look { _look = look; [self dress]; }
- (void)setPlate:(UIColor *)c { _plate = c; [self dress]; }
- (void)setSign:(UIColor *)c { _sign = c; [self dress]; }
- (void)dress {
    if (!_look) return;
    self.fill = _plate ?: _look.cookie; self.ink = _sign ?: _look.onCookie;
    self.onFill = _look.cookieOn; self.onInk = _look.onCookieOn;
    self.edge = _look.edge;
    [self paint];
}
- (void)inkChanged:(UIColor *)ink {
    if ([_mark.color isEqual:ink]) return;
    _mark.color = ink; _wait.color = ink;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat s = round(MIN(self.bounds.size.width, self.bounds.size.height) * 0.58);
    _mark.bounds = _wait.bounds = CGRectMake(0, 0, s, s);
    _mark.center = _wait.center = CGPointMake(self.bounds.size.width / 2, self.bounds.size.height / 2);
}
// Held, the cookie is already half-way to the square it becomes, and the square goes a little past itself; let go, it runs on.
- (UIBezierPath *)plateIn:(CGRect)r at:(CFTimeInterval)when {
    CGFloat at = CLDWayAt(&_form, when);
    return Cookie(r, at + (0.5 - 0.35 * at) * CLDWayAt(&_down, when), CLDTheme.shared.design == CLDDesignNothing);
}
- (void)setPlaying:(BOOL)playing animated:(BOOL)animated {
    if (playing == self.on) return;
    self.accessibilityLabel = playing ? CLDL(@"Пауза") : CLDL(@"Играть");
    [_mark setPlaying:playing animated:animated && self.window];
    [self setOn:playing animated:animated];
}
- (void)press {
    [self setPlaying:!self.on animated:YES];
    if (!self.on) self.busy = NO;
    if (self.window) [CATransaction flush];
}
- (void)setBusy:(BOOL)busy {
    if (busy == _busy) return;
    _busy = busy;
    _wait.hidden = NO;
    CGAffineTransform small = Calm() ? CGAffineTransformIdentity : CGAffineTransformMakeScale(0.5, 0.5);
    if (busy) { _wait.alpha = 0; _wait.transform = small; }
    CLDSpringRun(CLDSpringFast, ^{
        self->_wait.transform = busy ? CGAffineTransformIdentity : small;
        self->_mark.transform = busy ? small : CGAffineTransformIdentity;
    }, nil);
    [UIView animateWithDuration:0.16 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{
        self->_wait.alpha = busy ? 1 : 0;
        self->_mark.alpha = busy ? 0 : 1;
    } completion:^(__unused BOOL f) { self->_wait.hidden = !self->_busy; }];
}
@end

#pragma mark - the connected row

@implementation CLDLinkButton {
    UILabel *_word;
    CLDPlayerLook *_look;
    @package BOOL _first, _last;
}
- (instancetype)initWithTitle:(NSString *)title symbol:(NSString *)symbol {
    if ((self = [super initWithFrame:CGRectZero])) {
        _first = _last = YES;
        self.shrink = 0.03;
        _word = [UILabel new];
        _word.font = CLDMusicFont(15, UIFontWeightBold);
        _word.adjustsFontSizeToFitWidth = YES;
        _word.minimumScaleFactor = 0.75;
        [self.face addSubview:_word];
        [self setTitle:title symbol:symbol on:NO animated:NO];
    }
    return self;
}
- (void)setTitle:(NSString *)title symbol:(NSString *)symbol on:(BOOL)on animated:(BOOL)animated {
    BOOL turned = on != self.on, renamed = ![_word.text isEqualToString:title];
    if (!turned && !renamed && self.icon.image) return;
    if (renamed) {
        if (animated && self.window) [self fade];
        _word.text = title;
        self.accessibilityLabel = title;
        [self setNeedsLayout];
    }
    [self setSymbol:symbol size:17];
    [self setOn:on animated:animated];
    if (turned && on && animated) [self pop];
}
- (void)fade {
    CATransition *f = [CATransition animation];
    f.type = kCATransitionFade; f.duration = 0.2;
    [_word.layer addAnimation:f forKey:@"cld.word"];
}
- (void)wear:(CLDPlayerLook *)look {
    _look = look;
    self.fill = look.button; self.ink = look.onButton;
    self.onFill = look.chosen; self.onInk = look.onChosen;
    [self paint];
    if (!self.on) self.icon.tintColor = look.buttonSign;
}
- (void)inkChanged:(UIColor *)ink {
    if (!self.on && _look) self.icon.tintColor = _look.buttonSign;
    if ([_word.textColor isEqual:ink]) return;
    if (self.window) [self fade];
    _word.textColor = ink;
}
- (CGFloat)corner:(BOOL)end most:(CGFloat)most at:(CFTimeInterval)when {
    if (end) return most;
    CGFloat rest = 6 + (most - 6) * CLDWayAt(&_form, when);
    return rest + (3 - MIN(rest, 6)) * CLDWayAt(&_down, when);
}
- (UIBezierPath *)plateIn:(CGRect)r at:(CFTimeInterval)when {
    CGFloat most = r.size.height / 2;
    return CLDSlab(r, [self corner:_first most:most at:when], [self corner:_last most:most at:when]);
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width, H = self.bounds.size.height, icon = 22, gap = 7;
    CGFloat room = W - 24 - icon - gap, tw = MIN(MAX(0, room), ceil([_word sizeThatFits:CGSizeMake(CGFLOAT_MAX, H)].width));
    CGFloat x = round((W - icon - gap - tw) / 2);
    self.icon.bounds = CGRectMake(0, 0, icon, icon);
    self.icon.center = CGPointMake(x + icon / 2, H / 2);
    _word.frame = CGRectMake(x + icon + gap, 0, tw, H);
}
@end
void CLDLinkRow(NSArray<CLDLinkButton *> *row, CGRect frame) {
    NSUInteger n = row.count;
    if (!n) return;
    CGFloat gap = 5, w = (frame.size.width - gap * (n - 1)) / n;
    for (NSUInteger i = 0; i < n; i++) {
        CLDLinkButton *b = row[i];
        BOOL first = i == 0, last = i == n - 1;
        if (b->_first != first || b->_last != last) { b->_first = first; b->_last = last; [b go]; }
        CGRect f = CGRectMake(CGRectGetMinX(frame) + i * (w + gap), CGRectGetMinY(frame), w, frame.size.height);
        if (!CGRectEqualToRect(b.frame, f)) b.frame = f;
    }
}

#pragma mark - a line that runs

// Longer than its place, it waits 2 s and goes by at 32 pt/s, its edges faded (2.1.134, photo 320563).
@implementation CLDRunLabel {
    UIView *_belt;
    UILabel *_a, *_b;
    NSString *_sig;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.clipsToBounds = YES;
        self.userInteractionEnabled = NO;
        _belt = [UIView new];
        [self addSubview:_belt];
        _a = [UILabel new]; _b = [UILabel new];
        [_belt addSubview:_a]; [_belt addSubview:_b];
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitStaticText;
    }
    return self;
}
- (NSString *)text { return _a.text; }
- (void)setText:(NSString *)t {
    if ([_a.text ?: @"" isEqualToString:t ?: @""]) return;
    if (!self.atOnce && self.window && _a.text.length && !Calm()) {
        CATransition *f = [CATransition animation];
        f.type = kCATransitionFade; f.duration = 0.2;
        [self.layer addAnimation:f forKey:@"cld.words"];
    }
    _a.text = _b.text = t;
    self.accessibilityLabel = t;
    [self setNeedsLayout];
}
- (UIFont *)font { return _a.font; }
- (void)setFont:(UIFont *)f { _a.font = _b.font = f; [self setNeedsLayout]; }
- (UIColor *)color { return _a.textColor; }
- (void)setColor:(UIColor *)c { _a.textColor = _b.textColor = c; }
- (void)didMoveToWindow { [super didMoveToWindow]; _sig = nil; [self setNeedsLayout]; }
- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect b = self.bounds;
    if (b.size.width < 10) return;
    // 25.12: the reference's run: 30 pt/s, 1.2 s at the beginning, a third of the width between the words and their second copy
    CGFloat tw = ceil([_a sizeThatFits:CGSizeMake(CGFLOAT_MAX, b.size.height)].width), gap = round(b.size.width / 3);
    BOOL run = tw > b.size.width + 1 && !Calm();
    NSString *sig = [NSString stringWithFormat:@"%.0f|%.0f|%.0f|%@", tw, b.size.width, b.size.height, _a.text ?: @""];
    if ([sig isEqualToString:_sig ?: @""]) return;
    _sig = sig;
    [_belt.layer removeAnimationForKey:@"cld.run"];
    _belt.frame = CGRectMake(0, 0, run ? tw * 2 + gap : b.size.width, b.size.height);
    _a.frame = CGRectMake(0, 0, run ? tw : b.size.width, b.size.height);
    _b.frame = CGRectMake(tw + gap, 0, tw, b.size.height);
    _b.hidden = !run;
    if (!run) { self.layer.mask = nil; return; }
    CAGradientLayer *m = [CAGradientLayer layer];
    m.startPoint = CGPointMake(0, 0.5); m.endPoint = CGPointMake(1, 0.5);
    m.colors = @[(id)UIColor.blackColor.CGColor, (id)UIColor.blackColor.CGColor, (id)UIColor.clearColor.CGColor];
    m.locations = @[@0, @0.92, @1];
    m.frame = b;
    self.layer.mask = m;
    CGFloat far = tw + gap;
    double travel = far / 30, hold = 1.2, total = travel + hold;
    CAKeyframeAnimation *k = [CAKeyframeAnimation animationWithKeyPath:@"transform.translation.x"];
    k.values = @[@0, @0, @(-far)];
    k.keyTimes = @[@0, @(hold / total), @1];
    k.duration = total;
    k.repeatCount = HUGE_VALF;
    k.removedOnCompletion = NO;
    [_belt.layer addAnimation:k forKey:@"cld.run"];
}
@end

#pragma mark - the banner

@implementation CLDCoverBanner {
    UIImageView *_view;
    CAGradientLayer *_veil, *_melt;
    CGFloat _bright, _sky;   // the picture's lower part and its top, 0…1
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.clipsToBounds = YES;
        self.userInteractionEnabled = NO;
        _bright = _sky = 0.5; _words = 62; _bar = 100;
        _view = [UIImageView new];
        _view.contentMode = UIViewContentModeScaleAspectFill;
        _view.clipsToBounds = YES;
        [self addSubview:_view];
        _veil = [CAGradientLayer layer];
        [self.layer addSublayer:_veil];
        _melt = [CAGradientLayer layer];
        self.layer.mask = _melt;
    }
    return self;
}
- (UIImage *)picture { return _view.image; }
- (void)setOver:(UIColor *)over { _over = over; [self setNeedsLayout]; }
- (void)setWords:(CGFloat)words { if (_words != words) { _words = words; [self setNeedsLayout]; } }
- (void)setBar:(CGFloat)bar { if (_bar != bar) { _bar = bar; [self setNeedsLayout]; } }
- (void)setLag:(CGFloat)lag { if (_lag != lag) { _lag = lag; [self setNeedsLayout]; } }
// how light the picture is where the words and the top bar lie on it: the veil is as strong as they need, no stronger
static CGFloat Bright(UIImage *img, CGFloat *sky) {
    *sky = 0.5;
    if (!img.CGImage) return 0.5;
    unsigned char px[4 * 4] = {0};
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef c = CGBitmapContextCreate(px, 1, 4, 8, 4, cs, kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(cs);
    if (!c) return 0.5;
    CGContextSetInterpolationQuality(c, kCGInterpolationMedium);
    CGContextDrawImage(c, CGRectMake(0, 0, 1, 4), img.CGImage);
    CGContextRelease(c);
    CGFloat most = 0;
    for (int i = 0; i < 4; i++) {
        const unsigned char *p = px + i * 4;
        CGFloat light = (0.2126 * p[0] + 0.7152 * p[1] + 0.0722 * p[2]) / 255;
        if (i) most = MAX(most, light); else *sky = light;
    }
    return most;
}
- (void)setPicture:(UIImage *)picture animated:(BOOL)animated {
    if (picture == _view.image) return;
    _bright = Bright(picture, &_sky);
    if (animated && self.window) {
        CATransition *f = [CATransition animation];
        f.type = kCATransitionFade; f.duration = 0.35;
        [_view.layer addAnimation:f forKey:@"cld.cover"];
    }
    _view.image = picture;
    [self setNeedsLayout];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect b = self.bounds;
    CGFloat W = b.size.width, H = b.size.height;
    if (W < 10 || H < 10) return;
    CGRect f = CGRectMake(0, _lag, W, H);
    if (!CGRectEqualToRect(_view.frame, f)) _view.frame = f;
    UIColor *over = [_over ?: UIColor.blackColor resolvedColorWithTraitCollection:self.traitCollection];
    CGFloat white = 0;
    [over getWhite:&white alpha:NULL];
    CGFloat need = white < 0.5 ? _bright : 1 - _bright, strong = 0.36 + 0.36 * need;   // 0.72 over a white cover keeps white words at 4.5 : 1
    CGFloat high = 0.34 + 0.31 * (white < 0.5 ? _sky : 1 - _sky);
    CGFloat top = Within((H - _words - 14) / H), lead = Within((H - _words - 74) / H);
    // 25.12 (Saved 338615: a grey band with a hard edge): on a low banner, as in a sheet, both ends of the top shade fell on the
    // same place. Its fade takes at least half of it; with no signs up there (only the grabber) the shade is a light one.
    CGFloat barEnd = MIN(lead, (_bar + 36) / H), barMid = MIN(barEnd * 0.5, _bar * 0.75 / H);
    if (_bar < 40) { high *= 0.5; barMid = 0; }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _veil.frame = b;
    _veil.colors = @[(id)[over colorWithAlphaComponent:high].CGColor, (id)[over colorWithAlphaComponent:high].CGColor, (id)[over colorWithAlphaComponent:0.06].CGColor, (id)[over colorWithAlphaComponent:0.06].CGColor,
                     (id)[over colorWithAlphaComponent:strong].CGColor, (id)[over colorWithAlphaComponent:0.94].CGColor];
    _veil.locations = @[@0, @(barMid), @(barEnd), @(lead), @(top), @1];
    _melt.frame = b;
    _melt.colors = @[(id)UIColor.blackColor.CGColor, (id)UIColor.blackColor.CGColor, (id)UIColor.clearColor.CGColor];
    _melt.locations = @[@0, @(MAX(0, (H - 34) / H)), @1];
    [CATransaction commit];
}
@end

#pragma mark - the card

@implementation CLDWaveCard { CLDPlayerLook *_look; double _all; }
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.layer.cornerRadius = 24;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        _bar = [CLDWaveBar new];
        _bar.thick = 5;
        [self addSubview:_bar];
        _from = [UILabel new]; _to = [UILabel new];
        for (UILabel *l in @[_from, _to]) { l.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightMedium]; l.isAccessibilityElement = NO; [self addSubview:l]; }
        _to.textAlignment = NSTextAlignmentRight;
        __weak CLDWaveCard *ws = self;
        _bar.onDrag = ^(double at) { CLDWaveCard *me = ws; if (me && me->_all > 0) me->_from.text = CLDPlayerTime(me->_all * at); };
        _bar.say = ^NSString *(double at) {
            CLDWaveCard *me = ws;
            return me ? [NSString stringWithFormat:@"%@ / %@", CLDPlayerTime(me->_all * at), CLDPlayerTime(me->_all)] : @"";
        };
    }
    return self;
}
- (void)setRow:(NSArray<CLDLinkButton *> *)row {
    for (UIView *v in _row) if (![row containsObject:(CLDLinkButton *)v]) [v removeFromSuperview];
    _row = [row copy];
    for (CLDLinkButton *b in _row) { if (b.superview != self) [self addSubview:b]; if (_look) [b wear:_look]; }
    [self setNeedsLayout];
}
- (void)setBetween:(NSArray<CLDToneButton *> *)between {
    for (CLDToneButton *v in _between) if (![between containsObject:v]) [v removeFromSuperview];
    _between = [between copy];
    for (CLDToneButton *v in _between) { if (v.superview != self) [self addSubview:v]; if (_look) { v.ink = _look.text; [v paint]; } }
    [self setNeedsLayout];
}
- (void)wear:(CLDPlayerLook *)look {
    _look = look;
    self.backgroundColor = look.card;
    if (CLDTheme.shared.design == CLDDesignGlass) {
        if (_flat) self.backgroundColor = [look.text colorWithAlphaComponent:0.1];
        else CLDGlassCoatOf(self, 24, look.card, 0.62);
    }
    self.layer.borderWidth = look.edge ? 1 : 0;
    self.layer.borderColor = look.edge.CGColor;
    _bar.ink = look.wave; _bar.restInk = look.track;
    _from.textColor = _to.textColor = look.text;
    for (CLDToneButton *v in _between) { v.ink = look.text; [v paint]; }
    for (CLDLinkButton *b in _row) [b wear:look];
}
- (void)showTime:(double)now of:(double)all playing:(BOOL)playing idle:(BOOL)idle {
    _all = all;
    _bar.idle = idle;
    _bar.playing = playing;
    _bar.progress = all > 0 ? now / all : 0;
    if (!_bar.held) _from.text = CLDPlayerTime(now);
    _to.text = CLDPlayerTime(all);
}
- (CGFloat)height { return (_between.count ? 78 : 58) + (_row.count ? 50 : 4); }
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width, side = 15, mid = _between.count ? 58 : 43;
    _bar.frame = CGRectMake(side - _bar.inset, 6, W - (side - _bar.inset) * 2, 34);
    _from.frame = CGRectMake(side, mid - 8, 70, 16);
    _to.frame = CGRectMake(W - side - 70, mid - 8, 70, 16);
    CGFloat step = 52, x = (W - step * _between.count) / 2;
    for (UIView *v in _between) { v.frame = CGRectMake(x + (step - 44) / 2, mid - 20, 44, 40); x += step; }
    if (_row.count) CLDLinkRow(_row, CGRectMake(side, _between.count ? 78 : 58, W - side * 2, 40));
}
@end

#pragma mark - small things

void CLDRiseIn(NSArray<UIView *> *views, CGFloat by) {
    BOOL calm = Calm();
    NSUInteger i = 0;
    for (UIView *v in views) {
        CGFloat full = v.alpha;
        NSTimeInterval wait = calm ? 0 : 0.035 * i++;
        v.alpha = 0;
        if (!calm) v.transform = CGAffineTransformMakeTranslation(0, by);
        [UIView animateWithDuration:0.22 delay:wait options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseOut animations:^{ v.alpha = full; } completion:nil];
        if (calm) continue;
        [UIView animateWithDuration:0.5 delay:wait usingSpringWithDamping:0.8 initialSpringVelocity:0 options:UIViewAnimationOptionAllowUserInteraction
                         animations:^{ v.transform = CGAffineTransformIdentity; } completion:nil];
    }
}
CLDToneButton *CLDPlayerSmall(NSString *symbol, CGFloat size, NSString *label, id target, SEL action) {
    CLDToneButton *b = [CLDToneButton new];
    [b setSymbol:symbol size:size];
    b.accessibilityLabel = label;
    [b addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    return b;
}
