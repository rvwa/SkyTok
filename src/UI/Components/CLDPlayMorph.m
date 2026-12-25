// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDPlayMorph.h"
#import "CLDSpringButton.h"

@implementation CLDPlayMorph {
    CAShapeLayer *_sign;
    CLDWay _at;   // 0 the triangle … 1 the bars
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.userInteractionEnabled = NO;
        _sign = [CAShapeLayer layer];
        _sign.lineJoin = kCALineJoinRound;
        [self.layer addSublayer:_sign];
        self.color = UIColor.labelColor;
    }
    return self;
}
- (void)setColor:(UIColor *)color { _color = color; [self paint]; }
- (void)traitCollectionDidChange:(UITraitCollection *)was { [super traitCollectionDidChange:was]; [self paint]; }
- (void)tintInk:(CGColorRef)ink { _sign.fillColor = ink; _sign.strokeColor = ink; }
- (void)paint {
    CGColorRef ink = [(_color ?: UIColor.labelColor) resolvedColorWithTraitCollection:self.traitCollection].CGColor;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [self tintInk:ink];
    [CATransaction commit];
}
// Two four-cornered halves on a 24-point grid. Closed they are the triangle cut in two, open they are the bars.
- (UIBezierPath *)pathAt:(CGFloat)p {
    static const CGFloat shut[2][8] = { { 8.6, 6.2, 13.3, 9.1, 13.3, 14.9, 8.6, 17.8 }, { 13.2, 9.04, 17.9, 12, 17.9, 12, 13.2, 14.96 } };
    static const CGFloat open[2][8] = { { 7.3, 6.3, 9.7, 6.3, 9.7, 17.7, 7.3, 17.7 }, { 14.3, 6.3, 16.7, 6.3, 16.7, 17.7, 14.3, 17.7 } };
    CGFloat s = MIN(self.bounds.size.width, self.bounds.size.height), k = s / 24;
    CGFloat ox = (self.bounds.size.width - s) / 2, oy = (self.bounds.size.height - s) / 2;
    UIBezierPath *path = [UIBezierPath bezierPath];
    for (int half = 0; half < 2; half++) {
        for (int i = 0; i < 4; i++) {
            CGFloat x = shut[half][i * 2] + (open[half][i * 2] - shut[half][i * 2]) * p;
            CGFloat y = shut[half][i * 2 + 1] + (open[half][i * 2 + 1] - shut[half][i * 2 + 1]) * p;
            CGPoint at = CGPointMake(ox + x * k, oy + y * k);
            if (i) [path addLineToPoint:at]; else [path moveToPoint:at];
        }
        [path closePath];
    }
    return path;
}
- (void)draw {
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _sign.frame = self.bounds;
    _sign.lineWidth = MIN(self.bounds.size.width, self.bounds.size.height) / 24 * 2;
    _sign.path = [self pathAt:CLDWayAt(&_at, CLDWayEnd)].CGPath;
    [CATransaction commit];
}
- (void)layoutSubviews { [super layoutSubviews]; [self draw]; }
- (void)setPlaying:(BOOL)playing animated:(BOOL)animated {
    if (playing == _playing) return;
    _playing = playing;
    if (animated && self.window && self.bounds.size.width > 1 && !UIAccessibilityIsReduceMotionEnabled()) CLDWayAim(&_at, CLDSpringDefault, playing, 0);
    else CLDWayPut(&_at, playing);
    [self draw];
    CFTimeInterval secs = CLDWayLeft(&_at);
    if (secs < 0.02) { [_sign removeAnimationForKey:@"cld.sign"]; return; }
    // 25.12: worked out at once and left to Core Animation, so that a busy main thread does not make it jump
    [_sign addAnimation:CLDWayKeys(@"path", secs, ^id(CFTimeInterval t) { return (id)[self pathAt:CLDWayAt(&self->_at, t)].CGPath; }) forKey:@"cld.sign"];
}
@end
