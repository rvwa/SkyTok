// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDSpringButton.h"
#import "CLDTouch.h"

const CFTimeInterval CLDWayEnd = HUGE_VAL;
static const CFTimeInterval kSeen = 0.09;   // a quick tap is seen too: the plate goes back no earlier than this after the touch

static BOOL Calm(void) { return UIAccessibilityIsReduceMotionEnabled(); }
static CGFloat Within(CGFloat v) { return MAX(0, MIN(1, v)); }

#pragma mark - the ways

static void Ran(const CLDLeg *l, double t, double *off, double *speed) {
    double x = l->off, v = l->speed, w = l->w, z = l->z;
    if (t <= 0 || w <= 0) { *off = x; *speed = v; return; }
    double e = exp(-z * w * t);
    if (z < 1) {
        double d = w * sqrt(1 - z * z), b = (v + z * w * x) / d, c = cos(d * t), s = sin(d * t);
        *off = e * (x * c + b * s);
        *speed = e * ((b * d - z * w * x) * c - (x * d + z * w * b) * s);
    } else {
        double b = v + w * x;
        *off = e * (x + b * t);
        *speed = e * (b - w * (x + b * t));
    }
}
static const CLDLeg *LegAt(const CLDWay *way, CFTimeInterval when) { return way->two && when >= way->b.at ? &way->b : &way->a; }
void CLDWayPut(CLDWay *way, CGFloat v) { *way = (CLDWay){ .a = { .to = v } }; }
CGFloat CLDWayAt(const CLDWay *way, CFTimeInterval when) {
    const CLDLeg *l = LegAt(way, when);
    if (when == CLDWayEnd) return l->to;
    double off, speed;
    Ran(l, when - l->at, &off, &speed);
    return l->to + off;
}
static CLDLeg LegOn(const CLDWay *way, CLDSpringKind spring, CGFloat to, CFTimeInterval start) {
    static const double K[6][2] = { { 0.6, 800 }, { 0.8, 380 }, { 0.8, 200 }, { 1, 3800 }, { 1, 1600 }, { 1, 800 } };
    const CLDLeg *l = LegAt(way, start);
    double off, speed;
    Ran(l, start - l->at, &off, &speed);
    return (CLDLeg){ .to = to, .off = l->to + off - to, .speed = speed, .w = sqrt(K[spring][1]), .z = K[spring][0], .at = start };
}
void CLDWayAim(CLDWay *way, CLDSpringKind spring, CGFloat to, CFTimeInterval start) {
    CFTimeInterval now = CACurrentMediaTime();
    if (way->two && now >= way->b.at) way->a = way->b;
    way->two = NO;
    if (start > now + 0.004) { way->b = LegOn(way, spring, to, start); way->two = YES; }
    else way->a = LegOn(way, spring, to, now);
}
void CLDWayKick(CLDWay *way, CLDSpringKind spring, CGFloat speed) {
    CLDWayAim(way, spring, CLDWayAt(way, CLDWayEnd), 0);
    way->a.speed += speed;
}
CFTimeInterval CLDWayLeft(const CLDWay *way) {
    const CLDLeg *l = way->two ? &way->b : &way->a;
    if (l->w <= 0 || fabs(l->off) + fabs(l->speed) / l->w < 1e-5) return 0;
    return MAX(0, l->at + (6.2 + (l->z < 1 ? 0 : 2)) / (l->z * l->w) - CACurrentMediaTime());   // down to 0.2 % of the way
}
CAKeyframeAnimation *CLDWayKeys(NSString *path, CFTimeInterval secs, id (^value)(CFTimeInterval)) {
    CFTimeInterval now = CACurrentMediaTime();
    NSInteger n = MAX(2, (NSInteger)ceil(secs * 60));
    NSMutableArray *all = [NSMutableArray arrayWithCapacity:(NSUInteger)n + 1];
    for (NSInteger i = 0; i < n; i++) [all addObject:value(now + secs * i / n)];
    [all addObject:value(CLDWayEnd)];
    CAKeyframeAnimation *a = [CAKeyframeAnimation animationWithKeyPath:path];
    a.values = all;
    a.duration = secs;
    a.calculationMode = kCAAnimationLinear;
    if (@available(iOS 15.0, *)) a.preferredFrameRateRange = CAFrameRateRangeMake(60, 120, 120);
    return a;
}

#pragma mark - the button

// A rounded box with its own corners at each end, always of the same eight pieces: Core Animation goes from one path to another
// point by point.
UIBezierPath *CLDSlab(CGRect b, CGFloat l, CGFloat r) {
    CGFloat most = MIN(b.size.width, b.size.height) / 2, x0 = CGRectGetMinX(b), y0 = CGRectGetMinY(b), x1 = CGRectGetMaxX(b), y1 = CGRectGetMaxY(b);
    l = MAX(0.5, MIN(most, l)); r = MAX(0.5, MIN(most, r));
    const CGFloat q = 0.4477;   // 1 − 0.5523: the quarter circle's handles
    UIBezierPath *p = [UIBezierPath bezierPath];
    [p moveToPoint:CGPointMake(x0 + l, y0)];
    [p addLineToPoint:CGPointMake(x1 - r, y0)];
    [p addCurveToPoint:CGPointMake(x1, y0 + r) controlPoint1:CGPointMake(x1 - r * q, y0) controlPoint2:CGPointMake(x1, y0 + r * q)];
    [p addLineToPoint:CGPointMake(x1, y1 - r)];
    [p addCurveToPoint:CGPointMake(x1 - r, y1) controlPoint1:CGPointMake(x1, y1 - r * q) controlPoint2:CGPointMake(x1 - r * q, y1)];
    [p addLineToPoint:CGPointMake(x0 + l, y1)];
    [p addCurveToPoint:CGPointMake(x0, y1 - l) controlPoint1:CGPointMake(x0 + l * q, y1) controlPoint2:CGPointMake(x0, y1 - l * q)];
    [p addLineToPoint:CGPointMake(x0, y0 + l)];
    [p addCurveToPoint:CGPointMake(x0 + l, y0) controlPoint1:CGPointMake(x0, y0 + l * q) controlPoint2:CGPointMake(x0 + l * q, y0)];
    [p closePath];
    return p;
}

// a over b, `k` of the way; always in RGB, so that Core Animation can go between them
static UIColor *Lay(UIColor *under, UIColor *over, CGFloat k) {
    CGFloat r1 = 0, g1 = 0, b1 = 0, a1 = 0, r2 = 0, g2 = 0, b2 = 0, a2 = 0;
    [under getRed:&r1 green:&g1 blue:&b1 alpha:&a1];
    [over getRed:&r2 green:&g2 blue:&b2 alpha:&a2];
    CGFloat p = a1 * (1 - k), q = a2 * k, a = p + q;
    if (a < 0.001) return [UIColor colorWithRed:r2 green:g2 blue:b2 alpha:0];
    return [UIColor colorWithRed:(r1 * p + r2 * q) / a green:(g1 * p + g2 * q) / a blue:(b1 * p + b2 * q) / a alpha:a];
}

@implementation CLDSpringButton {
    CAShapeLayer *_plate;
    CLDWay _left, _right;   // how much wider the plate is at each side
    CFTimeInterval _heldAt;
    NSString *_symbol;
    CGFloat _symbolSize;
    CGSize _laid;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        _shrink = 0.08;
        _plate = [CAShapeLayer layer];
        [self.layer addSublayer:_plate];
        _face = [UIView new];
        _face.userInteractionEnabled = NO;
        [self addSubview:_face];
        _icon = [UIImageView new];
        _icon.contentMode = UIViewContentModeCenter;
        [_face addSubview:_icon];
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton;
    }
    return self;
}
- (UIBezierPath *)plateIn:(CGRect)r at:(__unused CFTimeInterval)when { return [UIBezierPath bezierPathWithRect:r]; }
- (void)inkChanged:(__unused UIColor *)ink {}

- (CGRect)rectAt:(CFTimeInterval)when {
    CGFloat l = CLDWayAt(&_left, when), r = CLDWayAt(&_right, when);
    CGSize s = self.bounds.size;
    CGRect b = CGRectMake(-l, 0, MAX(8, s.width + l + r), s.height);
    CGFloat in = _swell > 0 ? 0 : _shrink * CLDWayAt(&_down, when) / 2;
    return CGRectInset(b, b.size.width * in, b.size.height * in);
}
- (UIColor *)fillAt:(CFTimeInterval)when {
    CGFloat k = _onFill ? Within(CLDWayAt(&_tone, when)) : 0;
    UIColor *plate = Lay(_fill ?: UIColor.clearColor, _onFill ?: UIColor.clearColor, k);
    return Lay(plate, k > 0.5 && _onInk ? _onInk : _ink ?: UIColor.whiteColor, 0.1 * Within(CLDWayAt(&_down, when)));
}
- (CATransform3D)faceAt:(CFTimeInterval)when {
    CGFloat side = (CLDWayAt(&_right, when) - CLDWayAt(&_left, when)) / 2, k = _swell > 0 ? 1 : 1 - _shrink * CLDWayAt(&_down, when);
    return CATransform3DScale(CATransform3DMakeTranslation(side, 0, 0), k, k, 1);
}
// everything as it is once the springs rest
- (void)stand {
    CGSize s = self.bounds.size;
    if (s.width < 4 || s.height < 4) return;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _plate.frame = self.bounds;
    _plate.path = [self plateIn:[self rectAt:CLDWayEnd] at:CLDWayEnd].CGPath;
    _plate.fillColor = [self fillAt:CLDWayEnd].CGColor;
    _plate.strokeColor = _edge.CGColor;
    _plate.lineWidth = _edge ? 1 : 0;
    _face.layer.transform = [self faceAt:CLDWayEnd];
    [CATransaction commit];
}
- (void)go {
    CLDWay *all[] = { &_down, &_form, &_tone, &_left, &_right };
    CFTimeInterval secs = 0;
    for (int i = 0; i < 5; i++) {
        if (!self.window || Calm()) CLDWayPut(all[i], CLDWayAt(all[i], CLDWayEnd));
        secs = MAX(secs, CLDWayLeft(all[i]));
    }
    [self stand];
    if (secs < 0.02 || self.bounds.size.width < 4) {
        for (NSString *k in @[@"cld.path", @"cld.fill"]) [_plate removeAnimationForKey:k];
        [_face.layer removeAnimationForKey:@"cld.face"];
        return;
    }
    [_plate addAnimation:CLDWayKeys(@"path", secs, ^id(CFTimeInterval t) { return (id)[self plateIn:[self rectAt:t] at:t].CGPath; }) forKey:@"cld.path"];
    [_plate addAnimation:CLDWayKeys(@"fillColor", secs, ^id(CFTimeInterval t) { return (id)[self fillAt:t].CGColor; }) forKey:@"cld.fill"];
    [_face.layer addAnimation:CLDWayKeys(@"transform", secs, ^id(CFTimeInterval t) { return [NSValue valueWithCATransform3D:[self faceAt:t]]; }) forKey:@"cld.face"];
}
- (void)didMoveToWindow { [super didMoveToWindow]; if (!self.window) [self go]; }
- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize s = self.bounds.size;
    _face.bounds = self.bounds;
    _face.center = CGPointMake(s.width / 2, s.height / 2);
    if (CGSizeEqualToSize(s, _laid)) return;
    _laid = s;
    _icon.bounds = CGRectMake(0, 0, 32, 32);
    _icon.center = CGPointMake(s.width / 2, s.height / 2);
    [self go];
}
- (void)paint {
    UIColor *ink = _on && _onInk ? _onInk : _ink ?: UIColor.whiteColor;
    if (![_icon.tintColor isEqual:ink]) {
        if (self.window && _icon.image) [self fade:_icon.layer];
        _icon.tintColor = ink;
    }
    [self inkChanged:ink];
    [self stand];
}
- (void)fade:(CALayer *)l {
    CATransition *f = [CATransition animation];
    f.type = kCATransitionFade;
    f.duration = 0.2;
    [l addAnimation:f forKey:@"cld.turn"];
}
- (void)setSymbol:(NSString *)name size:(CGFloat)size {
    if ([name isEqualToString:_symbol ?: @""] && size == _symbolSize) return;
    if (_symbol && self.window) [self fade:_icon.layer];
    _symbol = [name copy];
    _symbolSize = size;
    _icon.image = [[UIImage systemImageNamed:name withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:size weight:UIImageSymbolWeightSemibold]]
                   imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}
- (void)setOn:(BOOL)on animated:(BOOL)animated {
    if (on == _on) return;
    _on = on;
    if (_onFill) self.accessibilityTraits = UIAccessibilityTraitButton | (on ? UIAccessibilityTraitSelected : 0);
    if (animated && self.window && !Calm()) {
        CLDWayAim(&_form, CLDSpringFast, on, 0);
        CLDWayAim(&_tone, CLDSpringSlowEffect, on, 0);
    } else { CLDWayPut(&_form, on); CLDWayPut(&_tone, on); }
    [self paint];
    [self go];
}

#pragma mark the touch

- (void)leanLeft:(CGFloat)l right:(CGFloat)r held:(BOOL)held from:(CFTimeInterval)start {
    CLDSpringKind s = held ? CLDSpringEffect : CLDSpringFast;
    CLDWayAim(&_left, s, l, start);
    CLDWayAim(&_right, s, r, start);
}
- (void)setHighlighted:(BOOL)h {
    if (h == self.highlighted) return;
    [super setHighlighted:h];
    CFTimeInterval now = CACurrentMediaTime(), start = h ? 0 : _heldAt + kSeen;
    if (h) { _heldAt = now; CLDHapticReady(); }
    CLDWayAim(&_down, h ? CLDSpringEffect : CLDSpringFast, h, start);
    CLDSpringButton *a = _before, *b = _after;
    if (_swell > 0 && !Calm()) {
        CGFloat more = h ? self.bounds.size.width * _swell / (a && b ? 2 : 1) : 0;
        [self leanLeft:a ? more : 0 right:b ? more : 0 held:h from:start];
        [a leanLeft:0 right:-more held:h from:start];
        [b leanLeft:-more right:0 held:h from:start];
        [a go]; [b go];
    }
    [self go];
    if (self.window) [CATransaction flush];   // before whatever the tap starts
}
- (BOOL)pointInside:(CGPoint)p withEvent:(__unused UIEvent *)e {
    CGFloat dx = MIN(0, (self.bounds.size.width - 48) / 2), dy = MIN(0, (self.bounds.size.height - 48) / 2);
    return CGRectContainsPoint(CGRectInset(self.bounds, dx, dy), p);
}

#pragma mark the sign

- (void)pop {
    if (!self.window || Calm()) return;
    __block CLDWay up;
    CLDWayPut(&up, 0.6);
    CLDWayAim(&up, CLDSpringFast, 1, 0);
    [_icon.layer addAnimation:CLDWayKeys(@"transform.scale", CLDWayLeft(&up), ^id(CFTimeInterval t) { return @(CLDWayAt(&up, t)); }) forKey:@"cld.pop"];
}
- (void)nudge:(CGFloat)dx turn:(CGFloat)angle {
    if (!self.window || Calm()) return;
    // pushed so that the farthest point is about dx points and `angle` radians away
    __block CLDWay out;
    CLDWayPut(&out, 0);
    CLDWayKick(&out, CLDSpringFast, 54);
    [_icon.layer addAnimation:CLDWayKeys(@"transform", CLDWayLeft(&out), ^id(CFTimeInterval t) {
        CGFloat k = CLDWayAt(&out, t);
        return [NSValue valueWithCATransform3D:CATransform3DRotate(CATransform3DMakeTranslation(dx * k, 0, 0), angle * k, 0, 0, 1)];
    }) forKey:@"cld.nudge"];
}
@end

void CLDSpringRow(NSArray<CLDSpringButton *> *row) {
    for (NSUInteger i = 0; i < row.count; i++) {
        row[i].before = i ? row[i - 1] : nil;
        row[i].after = i + 1 < row.count ? row[i + 1] : nil;
    }
}

@implementation CLDToneButton
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) { _onRadius = 14; _heldRadius = 10; }
    return self;
}
- (UIBezierPath *)plateIn:(CGRect)r at:(CFTimeInterval)when {
    CGFloat most = MIN(r.size.width, r.size.height) / 2, rest = most + (MIN(most, _onRadius) - most) * CLDWayAt(&_form, when);
    CGFloat c = rest + (MIN(most, _heldRadius) - rest) * CLDWayAt(&_down, when);
    return CLDSlab(r, c, c);
}
@end
