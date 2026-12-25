// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDTune.h"
#import "CLDPlayMorph.h"
#import "CLDM3Motion.h"
#import "CLDGlyph.h"
#import "CLDTheme.h"
#import "CLDHomeParts.h"
#import "CLDLoc.h"

UIFont *CLDMusicFont(CGFloat size, UIFontWeight weight);   // CLDProfileMusic.m

static BOOL Calm(void) { return UIAccessibilityIsReduceMotionEnabled(); }
static CGFloat Within(CGFloat v, CGFloat a, CGFloat b) { return MAX(a, MIN(b, v)); }

#pragma mark - movement

CLDTuneEase CLDTuneEven(void) { return ^CGFloat(CGFloat t) { return t; }; }
CLDTuneEase CLDTuneUsual(void) { return ^CGFloat(CGFloat t) { return cos((t + 1) * M_PI) / 2 + 0.5; }; }
CLDTuneEase CLDTuneSlow(CGFloat f) { return ^CGFloat(CGFloat t) { return 1 - pow(1 - t, 2 * f); }; }
CLDTuneEase CLDTuneOver(CGFloat s) { return ^CGFloat(CGFloat t) { return CLDOver(s, t); }; }
CLDTuneEase CLDTuneBezier(CGFloat x1, CGFloat y1, CGFloat x2, CGFloat y2) { return ^CGFloat(CGFloat t) { return CLDCurveAt(x1, y1, x2, y2, t); }; }

// the way as sixty stops a second, `at` making each stop's value
static CAKeyframeAnimation *Way(NSString *path, CFTimeInterval secs, id (^at)(CGFloat t)) {
    NSUInteger n = MAX((NSUInteger)2, (NSUInteger)ceil(secs * 60));
    NSMutableArray *v = [NSMutableArray arrayWithCapacity:n + 1];
    for (NSUInteger i = 0; i <= n; i++) [v addObject:at((CGFloat)i / n)];
    CAKeyframeAnimation *k = [CAKeyframeAnimation animationWithKeyPath:path];
    k.values = v;
    k.duration = secs;
    return k;
}
static void Go(CALayer *l, NSString *path, CGFloat from, CGFloat to, CFTimeInterval secs, CLDTuneEase ease, CGFloat least, CGFloat most) {
    NSString *key = [@"cld.tune." stringByAppendingString:path];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [l setValue:@(Within(to, least, most)) forKeyPath:path];
    [CATransaction commit];
    [l removeAnimationForKey:key];
    if (Calm() || fabs(to - from) < 0.0005) return;
    [l addAnimation:Way(path, secs, ^id(CGFloat t) { return @(Within(from + (to - from) * ease(t), least, most)); }) forKey:key];
}
static CGFloat Now(CALayer *l, NSString *path) {
    CALayer *seen = [l animationForKey:[@"cld.tune." stringByAppendingString:path]] ? l.presentationLayer : nil;
    return [[(seen ?: l) valueForKeyPath:path] doubleValue];
}
void CLDTuneRun(CALayer *l, NSString *path, CGFloat to, CFTimeInterval secs, CLDTuneEase ease) { Go(l, path, Now(l, path), to, secs, ease, -CGFLOAT_MAX, CGFLOAT_MAX); }

static NSString * const kScale = @"transform.scale";
void CLDTuneTouch(UIView *v, BOOL down) {
    if (Calm() && down) return;
    BOOL glass = CLDTheme.shared.design == CLDDesignGlass;   // glass comes back slower and passes its place a little
    CLDTuneRun(v.layer, kScale, down ? 0.985 : 1, down ? 0.11 : glass ? 0.34 : 0.14, glass ? CLDTuneOver(0.85) : CLDTuneBezier(0.2, 0, 0, 1));
}
void CLDTuneSink(UIView *v, BOOL down) {
    if (Calm() && down) return;
    CLDTuneRun(v.layer, kScale, down ? 0.95 : 1, down ? 0.12 : 0.22, CLDTuneUsual());
}
void CLDTunePop(UIView *v) { if (!Calm()) Go(v.layer, kScale, 0.7, 1, 0.38, CLDTuneOver(3), 0, CGFLOAT_MAX); }
void CLDTuneRise(UIView *v) {
    CFTimeInterval secs = 0.28;
    if (Calm()) {
        [v.layer addAnimation:Way(@"opacity", 0.15, ^id(CGFloat t) { return @(t); }) forKey:@"cld.tune.opacity"];
        return;
    }
    CLDTuneEase e = CLDTuneBezier(0.2, 0, 0, 1);
    Go(v.layer, @"transform.translation.y", MAX(1, v.bounds.size.height), 0, secs, e, -CGFLOAT_MAX, CGFLOAT_MAX);
    Go(v.layer, @"opacity", 0, 1, secs, e, 0, 1);
}

#pragma mark - colours

UIColor *CLDTuneMix(UIColor *a, UIColor *b, CGFloat t) {
    CGFloat p[4] = {0, 0, 0, 1}, q[4] = {0, 0, 0, 1};
    if (![a getRed:&p[0] green:&p[1] blue:&p[2] alpha:&p[3]]) { [a getWhite:&p[0] alpha:&p[3]]; p[1] = p[2] = p[0]; }
    if (![b getRed:&q[0] green:&q[1] blue:&q[2] alpha:&q[3]]) { [b getWhite:&q[0] alpha:&q[3]]; q[1] = q[2] = q[0]; }
    for (int i = 0; i < 4; i++) p[i] += (q[i] - p[i]) * t;
    return [UIColor colorWithRed:p[0] green:p[1] blue:p[2] alpha:p[3]];
}

@interface CLDTuneLook ()
@property (nonatomic, strong, readwrite) UIColor *ground, *ink, *soft, *primary, *onPrimary, *surface, *tile, *highest, *tonal, *onTonal, *outline;
@end
@implementation CLDTuneLook
+ (instancetype)now {
    CLDTuneLook *k = [self new];
    CLDTheme *t = CLDTheme.shared;
    BOOL dark = CLDThemeTextIsLight();
    if (t.design == CLDDesignMaterial) {
        UIColor *seed = [CLDTheme m3Seed];
        UIColor *(^tone)(CGFloat, CGFloat, CGFloat, CGFloat) = ^UIColor *(CGFloat dc, CGFloat dt, CGFloat lc, CGFloat lt) {
            return [CLDTheme m3Tone:seed chroma:dark ? dc : lc turn:0 tone:dark ? dt : lt];
        };
        k.ground = tone(6, 6, 4, 98);   k.surface = tone(7, 14, 5, 94); k.tile = tone(8, 19, 6, 91); k.highest = tone(9, 24, 7, 87);
        k.ink = tone(6, 90, 6, 12);     k.soft = tone(10, 74, 10, 34);
        k.primary = tone(42, 80, 46, 38); k.onPrimary = dark ? tone(32, 14, 0, 100) : UIColor.whiteColor;
        k.tonal = tone(18, 28, 18, 88); k.onTonal = tone(16, 90, 24, 18);
        k.outline = tone(8, 52, 8, 48);
        return k;
    }
    k.ground = t.bg; k.ink = t.textPrimary; k.soft = t.textMuted; k.primary = t.accentBright;
    k.onPrimary = [CLDTheme readable:dark ? [UIColor colorWithWhite:0.08 alpha:1] : UIColor.whiteColor on:k.primary min:4.5];
    k.surface = CLDTuneMix(t.bg, k.ink, dark ? 0.07 : 0.05);
    k.tile = CLDTuneMix(t.bg, k.ink, dark ? 0.11 : 0.08);
    k.highest = CLDTuneMix(t.bg, k.ink, dark ? 0.15 : 0.1);
    k.tonal = CLDTuneMix(t.bg, k.primary, dark ? 0.3 : 0.2);
    k.onTonal = k.ink;
    k.outline = CLDTuneMix(t.bg, k.ink, 0.4);
    return k;
}
@end

#pragma mark - a plate

static UIBezierPath *Plate(CGRect r, CLDTuneCorners c) {
    CGFloat most = MIN(r.size.width, r.size.height) / 2, k = 0.4477152;   // 1 − 0.5522848: a quarter of a circle in one curve
    CGFloat tl = Within(c.tl, 0, most), tr = Within(c.tr, 0, most), br = Within(c.br, 0, most), bl = Within(c.bl, 0, most);
    CGFloat x0 = CGRectGetMinX(r), x1 = CGRectGetMaxX(r), y0 = CGRectGetMinY(r), y1 = CGRectGetMaxY(r);
    UIBezierPath *p = [UIBezierPath bezierPath];
    [p moveToPoint:CGPointMake(x0 + tl, y0)];
    [p addLineToPoint:CGPointMake(x1 - tr, y0)];
    [p addCurveToPoint:CGPointMake(x1, y0 + tr) controlPoint1:CGPointMake(x1 - tr * k, y0) controlPoint2:CGPointMake(x1, y0 + tr * k)];
    [p addLineToPoint:CGPointMake(x1, y1 - br)];
    [p addCurveToPoint:CGPointMake(x1 - br, y1) controlPoint1:CGPointMake(x1, y1 - br * k) controlPoint2:CGPointMake(x1 - br * k, y1)];
    [p addLineToPoint:CGPointMake(x0 + bl, y1)];
    [p addCurveToPoint:CGPointMake(x0, y1 - bl) controlPoint1:CGPointMake(x0 + bl * k, y1) controlPoint2:CGPointMake(x0, y1 - bl * k)];
    [p addLineToPoint:CGPointMake(x0, y0 + tl)];
    [p addCurveToPoint:CGPointMake(x0 + tl, y0) controlPoint1:CGPointMake(x0, y0 + tl * k) controlPoint2:CGPointMake(x0 + tl * k, y0)];
    [p closePath];
    return p;
}

@implementation CLDTuneTile {
    CAShapeLayer *_shape, *_clip;
    CALayer *_wash;
    CGFloat _from, _to;          // how far the corners have gone to `held`
    CFTimeInterval _at;
    BOOL _down;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        _held = -1;
        _shape = [CAShapeLayer layer];
        _shape.fillColor = nil;
        [self.layer addSublayer:_shape];
        self.userInteractionEnabled = NO;
    }
    return self;
}
- (void)setFill:(UIColor *)c {
    _fill = c;
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    _shape.fillColor = c.CGColor;
    [CATransaction commit];
}
- (void)setStroke:(UIColor *)c {
    _stroke = c;
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    _shape.strokeColor = c.CGColor;
    _shape.lineWidth = c ? 1 : 0;
    [CATransaction commit];
    [self draw];
}
- (void)setCorners:(CLDTuneCorners)c { _corners = c; [self draw]; }
- (void)layoutSubviews { [super layoutSubviews]; [self draw]; }
- (UIBezierPath *)path:(CGFloat)k {
    CLDTuneCorners c = _corners;
    CGFloat h = _held;
    return Plate(_stroke ? CGRectInset(self.bounds, 0.5, 0.5) : self.bounds, (CLDTuneCorners){ c.tl + (h - c.tl) * k, c.tr + (h - c.tr) * k, c.br + (h - c.br) * k, c.bl + (h - c.bl) * k });
}
- (void)draw {
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    _shape.frame = self.bounds;
    _shape.path = [self path:_held < 0 ? 0 : _to].CGPath;
    if (_clip) { _clip.frame = self.bounds; _clip.path = _shape.path; }
    [CATransaction commit];
}
- (CFTimeInterval)secs { return _to > _from ? 0.26 : 0.2; }
- (CGFloat)place:(CGFloat)t { return _from + (_to - _from) * (_to > _from ? CLDOver(1.8, t) : CLDTuneSlow(1)(t)); }
- (void)morph:(CGFloat)to {
    CFTimeInterval now = CACurrentMediaTime();
    CGFloat here = _at > 0 ? [self place:Within((now - _at) / self.secs, 0, 1)] : _to;
    _from = here; _to = to; _at = now;
    [self draw];
    if (Calm() || fabs(_to - _from) < 0.001) return;
    CAKeyframeAnimation *k = Way(@"path", self.secs, ^id(CGFloat t) { return (__bridge id)[self path:[self place:t]].CGPath; });
    [_shape addAnimation:k forKey:@"cld.tune.path"];
    [_clip addAnimation:k forKey:@"cld.tune.path"];
}
- (void)press:(BOOL)down at:(CGPoint)p {
    if (down == _down) return;
    _down = down;
    if (down) [self rippleAt:p]; else [self rippleAway];
    if (_held >= 0) [self morph:down ? 1 : 0];
}
// out from the finger to the whole plate in 450 ms, gone in 375 once the finger leaves
- (void)rippleAt:(CGPoint)p {
    [_wash removeFromSuperlayer];
    _wash = nil; _clip = nil;
    CGRect b = self.bounds;
    if (!self.ripple || b.size.width < 2 || b.size.height < 2) return;
    if (!CGRectContainsPoint(b, p)) p = CGPointMake(CGRectGetMidX(b), CGRectGetMidY(b));
    CGPoint mid = CGPointMake(CGRectGetMidX(b), CGRectGetMidY(b));
    CGFloat R = hypot(b.size.width, b.size.height) / 2 + 1;
    _wash = [CALayer layer];
    _wash.frame = b;
    _clip = [CAShapeLayer layer];
    _clip.frame = b;
    _clip.path = _shape.path;
    _wash.mask = _clip;
    CALayer *dot = [CALayer layer];
    dot.bounds = CGRectMake(0, 0, R * 2, R * 2);
    dot.cornerRadius = R;
    dot.position = mid;
    dot.backgroundColor = self.ripple.CGColor;
    [_wash addSublayer:dot];
    [self.layer addSublayer:_wash];
    if (Calm()) return;
    CABasicAnimation *grow = [CABasicAnimation animationWithKeyPath:kScale], *go = [CABasicAnimation animationWithKeyPath:@"position"];
    grow.fromValue = @0.1;
    go.fromValue = [NSValue valueWithCGPoint:p];
    CAAnimationGroup *g = [CAAnimationGroup animation];
    g.animations = @[grow, go];
    g.duration = 0.45;
    g.timingFunction = [CAMediaTimingFunction functionWithControlPoints:0.4 :0 :0.2 :1];
    [dot addAnimation:g forKey:@"cld.tune.ripple"];
}
- (void)rippleAway {
    CALayer *w = _wash;
    _wash = nil; _clip = nil;
    if (!w) return;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [CATransaction setCompletionBlock:^{ [w removeFromSuperlayer]; }];
    CABasicAnimation *f = [CABasicAnimation animationWithKeyPath:@"opacity"];
    f.fromValue = @1; f.toValue = @0; f.duration = 0.375;
    w.opacity = 0;
    [w addAnimation:f forKey:@"cld.tune.away"];
    [CATransaction commit];
}
@end

#pragma mark - buttons

// The tap is handed on after the button has turned back, as Android posts its click: what the tap starts does not hold the
// way back up.
static void Tapped(void (^block)(void)) {
    if (!block) return;
    dispatch_async(dispatch_get_main_queue(), ^{ [CATransaction flush]; block(); });
}

@implementation CLDTuneButton {
    UIView *_body;
    CLDShapeSpinner *_spin;
    CGFloat _side, _rest, _pressed;
    UIColor *_ink;
    BOOL _down;
}
- (instancetype)initWithIcon:(CGFloat)side glyph:(NSString *)glyph label:(NSString *)label {
    if ((self = [super initWithFrame:CGRectZero])) {
        _side = side; _rest = 0.5; _pressed = 0.22; _pressScale = 0.92;
        _body = [UIView new];
        _body.userInteractionEnabled = NO;
        [self addSubview:_body];
        _icon = [UIImageView new];
        _icon.contentMode = UIViewContentModeScaleAspectFit;
        [_body addSubview:_icon];
        self.glyph = glyph;
        self.isAccessibilityElement = YES;
        self.accessibilityLabel = label;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        [self addTarget:self action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
    }
    return self;
}
- (void)tapped { Tapped(self.onTap); }
- (BOOL)accessibilityActivate { if (!self.enabled) return NO; [self tapped]; return YES; }
- (void)setGlyph:(NSString *)g {
    if (!g || [g isEqualToString:_glyph ?: @""]) return;
    _glyph = [g copy];
    _icon.image = [UIImage cld_glyph:g box:_side];
}
// the sign's own ink takes 0.8 of the icon's side and stands in its middle
- (void)setLetter:(NSString *)s {
    _letter = [s copy];
    UIFont *(^font)(CGFloat) = ^UIFont *(CGFloat pt) { return [UIFont systemFontOfSize:pt weight:UIFontWeightBold]; };
    CGRect (^inkOf)(CGFloat) = ^CGRect(CGFloat pt) {
        return [s boundingRectWithSize:CGSizeMake(1000, 1000) options:NSStringDrawingUsesDeviceMetrics attributes:@{ NSFontAttributeName: font(pt) } context:nil];
    };
    CGRect big = inkOf(100);
    CGFloat pt = 100 * _side * 0.8 / MAX(1, MAX(big.size.width, big.size.height));
    CGRect ink = inkOf(pt);
    _icon.image = [[[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(_side, _side)] imageWithActions:^(__unused UIGraphicsImageRendererContext *c) {
        [s drawWithRect:CGRectMake((self->_side - ink.size.width) / 2 - ink.origin.x, (self->_side + ink.size.height) / 2 + ink.origin.y, 0, 0)
                options:0 attributes:@{ NSFontAttributeName: font(pt), NSForegroundColorAttributeName: UIColor.blackColor } context:nil];
    }] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}
- (void)setFill:(UIColor *)fill ink:(UIColor *)ink {
    _body.backgroundColor = fill;
    _ink = ink;
    _icon.tintColor = ink;
    _spin.color = ink;
}
- (void)setLoading:(BOOL)on {
    if (on == _loading) return;
    _loading = on;
    if (on && !_spin) {
        _spin = [CLDShapeSpinner new];
        _spin.color = _ink;
        [_body addSubview:_spin];
        [self setNeedsLayout];
    }
    _spin.hidden = !on;
    _icon.hidden = on;
}
- (CGFloat)least { return MIN(self.bounds.size.width, self.bounds.size.height); }
- (void)corner:(CGFloat)part bouncy:(BOOL)bouncy {
    CGFloat s = self.least;
    CALayer *l = _body.layer;
    Go(l, @"cornerRadius", Now(l, @"cornerRadius"), part * s, bouncy ? 0.42 : 0.16, bouncy ? CLDTuneOver(2.4) : CLDTuneEven(), 0, s / 2);
}
- (void)setRest:(CGFloat)rest pressed:(CGFloat)pressed animated:(BOOL)animated {
    _pressed = pressed;
    if (rest == _rest) return;
    _rest = rest;
    if (animated && self.window) [self corner:_down ? _pressed : _rest bouncy:YES];
    else [self setNeedsLayout];
}
- (void)setHighlighted:(BOOL)h {
    [super setHighlighted:h];
    if (h == _down) return;
    _down = h;
    if (Calm()) return;
    [self corner:h ? _pressed : _rest bouncy:!h];
    CLDTuneRun(_body.layer, kScale, h ? _pressScale : 1, h ? 0.09 : 0.26, h ? CLDTuneEven() : CLDTuneOver(2.2));
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect b = self.bounds;
    CGPoint mid = CGPointMake(b.size.width / 2, b.size.height / 2);
    BOOL sized = CGSizeEqualToSize(_body.bounds.size, b.size);
    _body.bounds = CGRectMake(0, 0, b.size.width, b.size.height);
    _body.center = mid;
    _icon.frame = CGRectMake(mid.x - _side / 2, mid.y - _side / 2, _side, _side);
    CGFloat w = round(_side * 1.1);
    _spin.frame = CGRectMake(mid.x - w / 2, mid.y - w / 2, w, w);
    if (!sized || ![_body.layer animationForKey:@"cld.tune.cornerRadius"]) _body.layer.cornerRadius = Within(_down ? _pressed : _rest, 0, 0.5) * self.least;
}
@end

@implementation CLDTuneIcon {
    UIImageView *_picture;
    CLDTuneTile *_round;
    CGFloat _side;
}
- (instancetype)initWithIcon:(CGFloat)side glyph:(NSString *)glyph label:(NSString *)label {
    if ((self = [super initWithFrame:CGRectZero])) {
        _side = side;
        _round = [CLDTuneTile new];
        _picture = [UIImageView new];
        _picture.contentMode = UIViewContentModeScaleAspectFit;
        for (UIView *v in @[_round, _picture]) [self addSubview:v];
        self.glyph = glyph;
        self.isAccessibilityElement = YES;
        self.accessibilityLabel = label;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        [self addTarget:self action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
    }
    return self;
}
- (void)tapped { Tapped(self.onTap); }
- (BOOL)accessibilityActivate { if (!self.enabled) return NO; [self tapped]; return YES; }
- (void)setGlyph:(NSString *)g {
    if (!g || [g isEqualToString:_glyph ?: @""]) return;
    _glyph = [g copy];
    _picture.image = [UIImage cld_glyph:g box:_side];
}
- (void)setInk:(UIColor *)c { _ink = c; _picture.tintColor = c; _round.ripple = [c colorWithAlphaComponent:0.12]; }
- (BOOL)beginTrackingWithTouch:(UITouch *)t withEvent:(UIEvent *)e {
    [_round press:YES at:[t locationInView:_round]];
    return [super beginTrackingWithTouch:t withEvent:e];
}
- (void)setHighlighted:(BOOL)h { [super setHighlighted:h]; if (!h) [_round press:NO at:CGPointZero]; }
- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize s = self.bounds.size;
    CGFloat r = MIN(s.width, s.height);
    _round.frame = CGRectMake((s.width - r) / 2, (s.height - r) / 2, r, r);
    _round.corners = (CLDTuneCorners){ r / 2, r / 2, r / 2, r / 2 };
    _picture.frame = CGRectMake((s.width - _side) / 2, (s.height - _side) / 2, _side, _side);
}
@end

@implementation CLDTuneSegment {
    CLDTuneTile *_tile;
    UIImageView *_picture;
    UILabel *_word;
}
- (instancetype)initWithTitle:(NSString *)title glyph:(NSString *)glyph {
    if ((self = [super initWithFrame:CGRectZero])) {
        _tile = [CLDTuneTile new];
        _picture = [[UIImageView alloc] initWithImage:[UIImage cld_glyph:glyph box:18]];
        _word = [UILabel new];
        _word.text = title;
        _word.font = CLDMusicFont(14, UIFontWeightMedium);
        for (UIView *v in @[_tile, _picture, _word]) [self addSubview:v];
        self.isAccessibilityElement = YES;
        self.accessibilityLabel = title;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        [self addTarget:self action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
    }
    return self;
}
- (void)tapped { Tapped(self.onTap); }
- (BOOL)accessibilityActivate { [self tapped]; return YES; }
- (void)setCorners:(CLDTuneCorners)c fill:(UIColor *)fill ink:(UIColor *)ink {
    _tile.corners = c;
    _tile.fill = fill;
    _tile.ripple = [ink colorWithAlphaComponent:0.12];
    _picture.tintColor = ink;
    _word.textColor = ink;
}
- (CGFloat)width { return 14 + 18 + 8 + ceil([_word sizeThatFits:CGSizeMake(400, 40)].width) + 16; }
- (BOOL)beginTrackingWithTouch:(UITouch *)t withEvent:(UIEvent *)e {
    [_tile press:YES at:[t locationInView:_tile]];
    return [super beginTrackingWithTouch:t withEvent:e];
}
- (void)setHighlighted:(BOOL)h { [super setHighlighted:h]; if (!h) [_tile press:NO at:CGPointZero]; }
- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect b = self.bounds;
    _tile.frame = b;
    _picture.frame = CGRectMake(14, (b.size.height - 18) / 2, 18, 18);
    _word.frame = CGRectMake(40, 0, MAX(0, b.size.width - 40 - 16), b.size.height);
}
@end

#pragma mark - the wave

@implementation CLDTuneWave {
    CAShapeLayer *_line, *_rest;
    CALayer *_thumb, *_dot;
    UILabel *_now, *_left;
    CADisplayLink *_clock;
    CFTimeInterval _was;
    CGFloat _amp, _phase, _grip;
    double _held;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        _times = YES; _grip = 1;
        _line = [CAShapeLayer layer]; _rest = [CAShapeLayer layer];
        for (CAShapeLayer *l in @[_rest, _line]) { l.fillColor = nil; l.lineWidth = 4; l.lineCap = kCALineCapRound; l.lineJoin = kCALineJoinRound; [self.layer addSublayer:l]; }
        _dot = [CALayer layer]; _thumb = [CALayer layer];
        for (CALayer *l in @[_dot, _thumb]) [self.layer addSublayer:l];
        _now = [UILabel new]; _left = [UILabel new];
        _left.textAlignment = NSTextAlignmentRight;
        for (UILabel *l in @[_now, _left]) { l.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightRegular]; [self addSubview:l]; }
        self.isAccessibilityElement = YES;
        self.accessibilityLabel = CLDL(@"Перемотка");
        self.accessibilityTraits = UIAccessibilityTraitAdjustable;
    }
    return self;
}
- (void)setOn:(UIColor *)on off:(UIColor *)off text:(UIColor *)text {
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    _line.strokeColor = on.CGColor; _thumb.backgroundColor = on.CGColor; _dot.backgroundColor = on.CGColor;
    _rest.strokeColor = off.CGColor;
    [CATransaction commit];
    _now.textColor = _left.textColor = text;
}
- (void)setTimes:(BOOL)on { _times = on; _now.hidden = _left.hidden = !on; }
- (void)setDuration:(double)d { d = isfinite(d) && d > 0 ? d : 0; if (d == _duration) return; _duration = d; [self draw]; }
- (void)setProgress:(double)p {
    p = isfinite(p) ? Within(p, 0, 1) : 0;
    if (p == _progress) return;
    _progress = p;
    if (!_dragging && !_clock) [self draw];
}
- (void)setPlaying:(BOOL)on { if (on == _playing) return; _playing = on; [self wake]; }
- (void)wake {
    if (_clock || !self.window) return;
    _was = 0;
    _clock = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick)];
    [_clock addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}
- (void)rest { [_clock invalidate]; _clock = nil; }
- (void)didMoveToWindow { [super didMoveToWindow]; if (self.window) [self wake]; else [self rest]; }
- (void)dealloc { [_clock invalidate]; }
- (void)tick {
    CFTimeInterval now = CACurrentMediaTime();
    CGFloat dt = _was > 0 ? MIN(0.064, now - _was) : 0;
    _was = now;
    CGFloat amp = _playing && !_dragging && !Calm() ? 1 : 0, grip = _dragging ? 1.35 : 1;
    _amp = _amp < amp ? MIN(amp, _amp + dt / 0.35) : MAX(amp, _amp - dt / 0.35);
    if (_amp > 0) _phase = fmod(_phase + 2 * M_PI * dt / 1.3, 2 * M_PI);
    CGFloat step = dt / 0.15 * 0.35;
    _grip = _grip < grip ? MIN(grip, _grip + step) : MAX(grip, _grip - step);
    [self draw];
    if (_amp == 0 && amp == 0 && _grip == grip) [self rest];
}
- (void)layoutSubviews { [super layoutSubviews]; [self draw]; }
- (void)draw {
    CGFloat W = self.bounds.size.width, left = 10, right = W - 10, y = 16;
    if (W < 30) return;
    CGFloat p = _dragging ? _held : _progress, x = left + (right - left) * p, r = 7 * _grip, end = x - r - 4, from = x + r + 4;
    UIBezierPath *w = [UIBezierPath bezierPath], *o = [UIBezierPath bezierPath];
    if (end > left) {
        [w moveToPoint:CGPointMake(left, y)];
        if (_amp <= 0.01) [w addLineToPoint:CGPointMake(end, y)];
        else for (CGFloat at = left + 1.5; ; at += 1.5) {
            CGFloat cx = MIN(at, end), env = MAX(0, MIN(1, MIN((cx - left) / 18, (end - cx) / 18)));
            [w addLineToPoint:CGPointMake(cx, y + 3.2 * _amp * env * sin(2 * M_PI * (cx - left) / 36 - _phase))];
            if (cx >= end) break;
        }
    }
    if (from < right) { [o moveToPoint:CGPointMake(from, y)]; [o addLineToPoint:CGPointMake(right, y)]; }
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    _line.path = w.CGPath; _rest.path = o.CGPath;
    _thumb.bounds = CGRectMake(0, 0, r * 2, r * 2); _thumb.cornerRadius = r; _thumb.position = CGPointMake(x, y);
    _dot.frame = CGRectMake(right - 2, y - 2, 4, 4); _dot.cornerRadius = 2;
    _dot.hidden = !(right - x > r + 6);
    [CATransaction commit];
    if (!_times) return;
    double at = p * _duration;
    NSString *a = _duration > 0 ? [self time:at] : @"", *b = _duration > 0 ? [@"-" stringByAppendingString:[self time:MAX(0, _duration - at)]] : @"";
    if (![_now.text isEqualToString:a]) _now.text = a;
    if (![_left.text isEqualToString:b]) _left.text = b;
    CGFloat base = self.bounds.size.height - 6, up = _now.font.ascender, h = ceil(_now.font.lineHeight);
    _now.frame = CGRectMake(left - 2, base - up, 90, h);
    _left.frame = CGRectMake(right + 2 - 90, base - up, 90, h);
}
- (NSString *)time:(double)s { return [NSString stringWithFormat:@"%d:%02d", (int)s / 60, (int)s % 60]; }
- (void)take:(UITouch *)t { _held = Within(([t locationInView:self].x - 10) / MAX(1, self.bounds.size.width - 20), 0, 1); }
- (void)touchesBegan:(NSSet<UITouch *> *)t withEvent:(__unused UIEvent *)e { _dragging = YES; [self take:t.anyObject]; [self draw]; [self wake]; }
- (void)touchesMoved:(NSSet<UITouch *> *)t withEvent:(__unused UIEvent *)e { if (!_dragging) return; [self take:t.anyObject]; [self draw]; }
- (void)touchesEnded:(NSSet<UITouch *> *)t withEvent:(__unused UIEvent *)e {
    if (!_dragging) return;
    [self take:t.anyObject];
    _progress = _held;
    _dragging = NO;
    [self draw];
    [self wake];
    if (self.onSeek) self.onSeek(_progress);
}
- (void)touchesCancelled:(__unused NSSet<UITouch *> *)t withEvent:(__unused UIEvent *)e { _dragging = NO; [self draw]; [self wake]; }
- (NSString *)accessibilityValue { return _duration > 0 ? [self time:_progress * _duration] : nil; }
- (void)nudge:(double)by { _progress = Within(_progress + by, 0, 1); [self draw]; if (self.onSeek) self.onSeek(_progress); }
- (void)accessibilityIncrement { [self nudge:0.05]; }
- (void)accessibilityDecrement { [self nudge:-0.05]; }
@end

#pragma mark - the line

@implementation CLDTuneLine {
    CALayer *_done, *_track, *_dot;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        _done = [CALayer layer]; _track = [CALayer layer]; _dot = [CALayer layer];
        for (CALayer *l in @[_track, _done, _dot]) [self.layer addSublayer:l];
        self.userInteractionEnabled = NO;
    }
    return self;
}
- (void)setOn:(UIColor *)c { _on = c; [self draw]; }
- (void)setOff:(UIColor *)c { _off = c; [self draw]; }
- (void)setProgress:(double)p { p = isfinite(p) ? Within(p, 0, 1) : 0; if (p == _progress) return; _progress = p; [self draw]; }
- (void)layoutSubviews { [super layoutSubviews]; [self draw]; }
- (void)draw {
    CGFloat h = self.bounds.size.height, left = 12, right = self.bounds.size.width - 12, done = MAX(0, right - left) * _progress;
    BOOL some = done > h;
    CGFloat from = some ? left + done + 4 : left;
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    for (CALayer *l in @[_done, _track, _dot]) l.cornerRadius = h / 2;
    _done.backgroundColor = _dot.backgroundColor = self.on.CGColor;
    _track.backgroundColor = self.off.CGColor;
    _done.hidden = !some;
    _done.frame = CGRectMake(left, 0, done, h);
    _track.hidden = _dot.hidden = !(from < right - h);
    _track.frame = CGRectMake(from, 0, MAX(0, right - from), h);
    _dot.frame = CGRectMake(right - h, 0, h, h);
    [CATransaction commit];
}
@end
