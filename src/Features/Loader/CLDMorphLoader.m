// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDMorphLoader.h"
#import "CLDTheme.h"
#import "CLDSettings.h"

// 2.1.48 (owner: «добавь на выбор ещё одну анимацию загрузки: облачко с логотипа SkyTok летит на ветру на одном месте»):
// loader.style 1. The logo's cloud (three puffs on a flat base) bobs and leans into the wind on the spot, and three thin
// wind lines run past it from right to left. All Core Animation; nothing runs per frame in the app.
static UIBezierPath *CLDCloudPath(CGFloat R) {
    CGFloat w = R * 1.9, h = R * 1.15, x0 = -w / 2, y0 = -h / 2 + R * 0.08;
    UIBezierPath *p = [UIBezierPath bezierPath];
    [p appendPath:[UIBezierPath bezierPathWithRoundedRect:CGRectMake(x0, y0 + h * 0.45, w, h * 0.55) cornerRadius:h * 0.275]];
    [p appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(x0 + w * 0.10, y0 + h * 0.22, w * 0.38, w * 0.38)]];
    [p appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(x0 + w * 0.32, y0 - h * 0.02, w * 0.48, w * 0.48)]];
    [p appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(x0 + w * 0.60, y0 + h * 0.28, w * 0.30, w * 0.30)]];
    p.usesEvenOddFillRule = NO;
    return p;
}
static NSInteger CLDLoaderStyle(void) { return [CLDSettings.shared integerForKey:@"loader.style"] == 1 ? 1 : 0; }

// Every shape is a closed polar curve r(θ) sampled at the same N angles, so Core
// Animation can morph between them point by point (same point count = smooth path
// interpolation, done by the render server).
static const int kPoints = 144;
static const CFTimeInterval kPerShape = 0.65;   // s per shape (hold + morph)
static const CFTimeInterval kSpin = 2.4;        // s per full turn

typedef CGFloat (*CLDRadiusFn)(CGFloat theta);

static CGFloat CLDPentagon(CGFloat t) { return 1.0 + 0.075 * cos(5 * t); }
static CGFloat CLDBurst(CGFloat t)    { return 1.0 + 0.13 * cos(8 * t); }
static CGFloat CLDCookie(CGFloat t)   { return 1.0 + 0.06 * cos(9 * t); }
static CGFloat CLDOval(CGFloat t) {
    const CGFloat a = 1.0, b = 0.62;
    return a * b / sqrt(pow(b * cos(t), 2) + pow(a * sin(t), 2));
}
static CGFloat CLDRoundSquare(CGFloat t) {   // superellipse |x|^4 + |y|^4 = 1
    return 1.0 / pow(pow(fabs(cos(t)), 4) + pow(fabs(sin(t)), 4), 0.25);
}

static UIBezierPath *CLDShapePath(CLDRadiusFn fn, CGFloat radius) {
    CGFloat maxR = 0, r[kPoints];
    for (int i = 0; i < kPoints; i++) { r[i] = fn(2 * M_PI * i / kPoints - M_PI_2); maxR = MAX(maxR, r[i]); }
    UIBezierPath *p = [UIBezierPath bezierPath];
    for (int i = 0; i < kPoints; i++) {
        CGFloat t = 2 * M_PI * i / kPoints - M_PI_2, k = radius * r[i] / maxR;   // every shape fits the same circle
        CGPoint pt = CGPointMake(k * cos(t), k * sin(t));
        if (i == 0) [p moveToPoint:pt]; else [p addLineToPoint:pt];
    }
    [p closePath];
    return p;
}

@implementation CLDMorphLoader {
    CAShapeLayer *_shape;
    NSArray<CAShapeLayer *> *_wind;
    NSInteger _style;
    CGFloat _builtRadius;
    BOOL _animating;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.userInteractionEnabled = NO;
        self.backgroundColor = UIColor.clearColor;
        _shape = [CAShapeLayer layer];
        _shape.lineWidth = 0;
        [self.layer addSublayer:_shape];
        NSMutableArray *wind = [NSMutableArray array];
        for (int i = 0; i < 3; i++) {
            CAShapeLayer *l = [CAShapeLayer layer];
            l.fillColor = UIColor.clearColor.CGColor;
            l.lineCap = kCALineCapRound;
            l.strokeStart = 0; l.strokeEnd = 0;
            l.hidden = YES;
            [self.layer addSublayer:l];
            [wind addObject:l];
        }
        _wind = wind;
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize s = self.bounds.size;
    CGFloat radius = floor(MAX(8.0, MIN(s.width, s.height)) / 2.0);
    _shape.frame = CGRectMake(s.width / 2.0, s.height / 2.0, 0, 0);   // path is centred on the layer origin
    NSInteger style = CLDLoaderStyle();
    if (fabs(radius - _builtRadius) > 0.5 || style != _style) {
        _builtRadius = radius;
        _style = style;
        _shape.path = style == 1 ? CLDCloudPath(radius * 0.8).CGPath : CLDShapePath(CLDPentagon, radius).CGPath;
        for (NSUInteger i = 0; i < _wind.count; i++) {
            CAShapeLayer *l = _wind[i];
            l.hidden = style != 1;
            l.frame = _shape.frame;
            UIBezierPath *w = [UIBezierPath bezierPath];
            CGFloat y = radius * (-0.55 + 0.5 * i), len = radius * (1.1 - 0.2 * i);
            [w moveToPoint:CGPointMake(radius * 1.25, y)];
            [w addCurveToPoint:CGPointMake(radius * 1.25 - len * 2.2, y + radius * 0.05)
                 controlPoint1:CGPointMake(radius * 0.6, y - radius * 0.12) controlPoint2:CGPointMake(-radius * 0.2, y + radius * 0.14)];
            l.path = w.CGPath;
            l.lineWidth = MAX(1, radius * 0.09);
        }
        if (_animating) { [self stopAnimating]; [self startAnimating]; }
    }
    [self refreshColor];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window) [self refreshColor];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    [self refreshColor];
}

// First (mostly) opaque background behind us; falls back to light/dark mode.
- (UIColor *)backdrop {
    for (UIView *v = self.superview; v; v = v.superview) {
        UIColor *c = [v.backgroundColor resolvedColorWithTraitCollection:self.traitCollection];
        CGFloat r = 0, g = 0, b = 0, a = 0;
        if (c && [c getRed:&r green:&g blue:&b alpha:&a] && a > 0.4) return c;
    }
    return self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark ? UIColor.blackColor : UIColor.whiteColor;
}

- (void)refreshColor {
    CGFloat r = 0, g = 0, b = 0, a = 0;
    [[[self backdrop] resolvedColorWithTraitCollection:self.traitCollection] getRed:&r green:&g blue:&b alpha:&a];
    BOOL darkBackdrop = (0.2126 * r + 0.7152 * g + 0.0722 * b) < 0.5;
    CGFloat h = 0, sat = 0, br = 0;
    [CLDTheme.shared.accentBright getHue:&h saturation:&sat brightness:&br alpha:NULL];
    BOOL grey = sat < 0.08;   // a grey accent: a grey loader
    UIColor *c = darkBackdrop ? [UIColor colorWithHue:h saturation:grey ? 0 : MIN(sat, 0.55) brightness:0.92 alpha:1]
                              : [UIColor colorWithHue:h saturation:grey ? 0 : MAX(sat, 0.75) brightness:0.48 alpha:1];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _shape.fillColor = c.CGColor;
    for (CAShapeLayer *l in _wind) l.strokeColor = [c colorWithAlphaComponent:0.7].CGColor;
    [CATransaction commit];
}

- (void)startCloud {
    if ([_shape animationForKey:@"bob"]) return;
    CAKeyframeAnimation *bob = [CAKeyframeAnimation animationWithKeyPath:@"position.y"];
    CGFloat y = _shape.position.y, R = _builtRadius;
    bob.values = @[@(y), @(y - R * 0.12), @(y + R * 0.06), @(y)];
    bob.keyTimes = @[@0, @0.35, @0.75, @1];
    bob.duration = 1.1;
    bob.repeatCount = HUGE_VALF;
    bob.removedOnCompletion = NO;
    bob.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    [_shape addAnimation:bob forKey:@"bob"];
    CAKeyframeAnimation *lean = [CAKeyframeAnimation animationWithKeyPath:@"transform.rotation.z"];
    lean.values = @[@0, @(-0.10), @(0.04), @0];
    lean.keyTimes = @[@0, @0.4, @0.8, @1];
    lean.duration = 1.6;
    lean.repeatCount = HUGE_VALF;
    lean.removedOnCompletion = NO;
    [_shape addAnimation:lean forKey:@"lean"];
    CAKeyframeAnimation *push = [CAKeyframeAnimation animationWithKeyPath:@"position.x"];
    CGFloat x = _shape.position.x;
    push.values = @[@(x), @(x - R * 0.1), @(x + R * 0.04), @(x)];
    push.duration = 2.2;
    push.repeatCount = HUGE_VALF;
    push.removedOnCompletion = NO;
    [_shape addAnimation:push forKey:@"push"];
    for (NSUInteger i = 0; i < _wind.count; i++) {   // a gust runs through each line, one after another
        CAShapeLayer *l = _wind[i];
        CAAnimationGroup *g = [CAAnimationGroup animation];
        CABasicAnimation *head = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
        head.fromValue = @0; head.toValue = @1; head.duration = 0.55;
        CABasicAnimation *tail = [CABasicAnimation animationWithKeyPath:@"strokeStart"];
        tail.fromValue = @0; tail.toValue = @1; tail.beginTime = 0.25; tail.duration = 0.55;
        g.animations = @[head, tail];
        g.duration = 1.2;
        g.beginTime = CACurrentMediaTime() + 0.3 * i;
        g.repeatCount = HUGE_VALF;
        g.removedOnCompletion = NO;
        [l addAnimation:g forKey:@"gust"];
    }
}

- (void)startAnimating {
    if (_animating && ([_shape animationForKey:@"morph"] || [_shape animationForKey:@"bob"])) return;
    _animating = YES;
    if (_builtRadius <= 0) return;   // layoutSubviews starts it once sized
    if (_style == 1) { [self startCloud]; return; }
    CLDRadiusFn seq[] = { CLDPentagon, CLDOval, CLDBurst, CLDRoundSquare, CLDCookie };
    int n = sizeof seq / sizeof seq[0];
    NSMutableArray *values = [NSMutableArray array], *times = [NSMutableArray array], *timing = [NSMutableArray array];
    CAMediaTimingFunction *ease = [CAMediaTimingFunction functionWithControlPoints:0.3 :0.0 :0.2 :1.0];   // quick, soft landing
    CAMediaTimingFunction *flat = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear];
    for (int i = 0; i <= n; i++) {
        id path = (__bridge id)CLDShapePath(seq[i % n], _builtRadius).CGPath;
        double t0 = (double)i / n;
        [values addObject:path]; [times addObject:@(t0)];
        if (i < n) {   // hold 30% of the slot, morph the rest
            [values addObject:path]; [times addObject:@(t0 + 0.3 / n)];
            [timing addObject:flat]; [timing addObject:ease];
        }
    }
    CAKeyframeAnimation *morph = [CAKeyframeAnimation animationWithKeyPath:@"path"];
    morph.values = values;
    morph.keyTimes = times;
    morph.timingFunctions = timing;
    morph.duration = kPerShape * n;
    morph.repeatCount = HUGE_VALF;
    morph.removedOnCompletion = NO;
    [_shape addAnimation:morph forKey:@"morph"];

    CABasicAnimation *spin = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
    spin.fromValue = @0;
    spin.toValue = @(2 * M_PI);
    spin.duration = kSpin;
    spin.repeatCount = HUGE_VALF;
    spin.removedOnCompletion = NO;
    [_shape addAnimation:spin forKey:@"spin"];
}

- (void)stopAnimating {
    _animating = NO;
    [_shape removeAllAnimations];
    for (CAShapeLayer *l in _wind) [l removeAllAnimations];
}

@end
