// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// 2.1.135: Material 3 Expressive's wavy circular progress indicator, the indeterminate one (as the reference draws it on its
// repost page): a pale ring for the track, and on it an arc drawn as a wave with round ends. The arc's head runs 250° ahead
// in the first half of a 1.333 s cycle and its tail catches up in the second (the standard ease), while the whole turns once
// in 1.568 s and each cycle starts 250° further on; a wave every ~14 pt of the way round travels along it in 0.9 s and dies
// away near both ends. Stroke 4 pt, wave height 1.6 pt, the gap at each end of the track 1.6 strokes.
#import "CLDWavyRing.h"
#import "CLDTheme.h"

@implementation CLDWavyRing {
    CAShapeLayer *_track, *_arc;
    CADisplayLink *_link;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.userInteractionEnabled = NO;
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitUpdatesFrequently;
        _track = [CAShapeLayer layer];
        _arc = [CAShapeLayer layer];
        for (CAShapeLayer *l in @[_track, _arc]) {
            l.fillColor = UIColor.clearColor.CGColor;
            l.lineWidth = 4;
            l.lineCap = kCALineCapRound;
            l.lineJoin = kCALineJoinRound;
            l.actions = @{ @"path": NSNull.null, @"strokeColor": NSNull.null };
            [self.layer addSublayer:l];
        }
        _color = CLDTheme.shared.accentBright;
    }
    return self;
}
- (void)dealloc { [_link invalidate]; }
- (void)setColor:(UIColor *)c { _color = c; [self draw]; }
- (void)didMoveToWindow {
    [super didMoveToWindow];
    [_link invalidate]; _link = nil;
    if (!self.window) return;
    _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(draw)];
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    [self draw];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    _track.frame = _arc.frame = self.bounds;
    [self draw];
}
static CGFloat CLDRingEase(CGFloat t) { return t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2; }
- (void)draw {
    CGFloat side = MIN(self.bounds.size.width, self.bounds.size.height);
    if (side < 8) return;
    CGFloat stroke = 4, amp = 1.6, c = side / 2, r = c - stroke / 2 - amp;
    double now = CACurrentMediaTime();
    if (UIAccessibilityIsReduceMotionEnabled()) now = 0.4;
    double spin = 1.568, cycle = 1.333, ripple = 0.9;
    CGFloat turn = fmod(now, spin) / spin * 360, within = fmod(now, cycle) / cycle;
    long laps = (long)floor(now / cycle);
    CGFloat head = within < 0.5 ? 250 * CLDRingEase(within * 2) : 250;
    CGFloat tail = within < 0.5 ? 0 : 250 * CLDRingEase((within - 0.5) * 2);
    CGFloat start = turn + tail + (CGFloat)(laps % 360) * 250, sweep = 30 + head - tail;
    start = fmod(start, 360);
    CGFloat gap = (stroke * 1.6) / r * 180 / M_PI, room = 360 - sweep - 2 * gap;
    UIBezierPath *t = [UIBezierPath bezierPath];
    if (room > 0) {
        CGFloat a0 = (start + sweep + gap) * M_PI / 180;
        [t addArcWithCenter:CGPointMake(c, c) radius:r startAngle:a0 endAngle:a0 + room * M_PI / 180 clockwise:YES];
    }
    NSInteger waves = MAX(6, lround(2 * M_PI * r / 14));
    CGFloat rip = fmod(now, ripple) / ripple * 2 * M_PI;
    UIBezierPath *w = [UIBezierPath bezierPath];
    for (CGFloat a = 0; a <= sweep; a += 2) {
        CGFloat ang = (start + a) * M_PI / 180, along = (a * M_PI / 180) * waves - rip;
        CGFloat edge = MIN(1, MIN(a, sweep - a) / 14);
        CGFloat rr = r + amp * edge * sin(along);
        CGPoint p = CGPointMake(c + rr * cos(ang), c + rr * sin(ang));
        if (a == 0) [w moveToPoint:p]; else [w addLineToPoint:p];
    }
    _track.strokeColor = [_color colorWithAlphaComponent:0.22].CGColor;
    _arc.strokeColor = _color.CGColor;
    _track.path = t.CGPath;
    _arc.path = w.CGPath;
}
@end
