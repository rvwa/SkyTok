// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// The download «island» (2.1.52, owner's video 1: «сделай анимацию выбора загрузки видео/фото как на видео, такая же
// анимация, кружок сверху»; the reference's DownloadIsland / DownloadWave / DownloadMorph). A dark pill at the top of the
// screen with what is going on and a wave under the words: the wave runs up to the downloaded part, its height grows in
// as the download starts and settles flat near the end (the reference: 40 pt crests, 3 pt high, ramps at 10 % and 95 %).
// When it is done the pill flows into an eight-petal flower in the accent, a check is drawn in it, and the words say where
// it went; a failure shakes the pill and turns it red. The same API as before, every caller unchanged.
#import "CLDDownloadHUD.h"
#import "CLDTheme.h"

// The reference's flower: a radius every 1/128 of a turn (traced from its PNG), as a fraction of the outer radius.
static const float kFlower[128] = {0.9076482f,0.9133127f,0.9253145f,0.9426181f,0.9573000f,0.9702557f,0.9775118f,0.9793025f,0.9773890f,0.9710281f,0.9618292f,0.9466557f,0.9273509f,0.9090994f,0.8882439f,0.8765814f,0.8749839f,0.8866054f,0.9018374f,0.9201358f,0.9326994f,0.9435017f,0.9506057f,0.9532097f,0.9527942f,0.9495406f,0.9457078f,0.9377436f,0.9224823f,0.9038563f,0.8788343f,0.8618000f,0.8526303f,0.8588390f,0.8728246f,0.8943824f,0.9120311f,0.9320147f,0.9477793f,0.9567148f,0.9613319f,0.9636667f,0.9643513f,0.9620809f,0.9524021f,0.9397566f,0.9219615f,0.9083153f,0.8980865f,0.8988706f,0.9085552f,0.9266721f,0.9434139f,0.9620575f,0.9778512f,0.9878928f,0.9964129f,0.9999122f,0.9988238f,0.9918252f,0.9789865f,0.9647258f,0.9456785f,0.9322664f,0.9249985f,0.9299549f,0.9426415f,0.9613611f,0.9767160f,0.9898005f,0.9969513f,0.9981567f,0.9957224f,0.9890748f,0.9802446f,0.9652642f,0.9460764f,0.9286676f,0.9119024f,0.9054187f,0.9105975f,0.9245363f,0.9396161f,0.9562526f,0.9683012f,0.9791035f,0.9858857f,0.9885716f,0.9881444f,0.9836269f,0.9766751f,0.9640470f,0.9467494f,0.9282521f,0.9042952f,0.8881620f,0.8818246f,0.8927731f,0.9103283f,0.9333548f,0.9497689f,0.9649716f,0.9756334f,0.9812160f,0.9839429f,0.9821932f,0.9772836f,0.9674410f,0.9532506f,0.9378723f,0.9168295f,0.9001346f,0.8884604f,0.8899409f,0.9011645f,0.9198256f,0.9359705f,0.9523495f,0.9648604f,0.9717889f,0.9765580f,0.9796302f,0.9796009f,0.9752121f,0.9614664f,0.9458248f,0.9253730f,0.9128445f};
static const int kRays = 128;

// Distance from the middle to the edge of a rounded rectangle along an angle (the reference's roundedDirection).
static CGFloat CLDPillRay(CGFloat a, CGFloat w, CGFloat h, CGFloat corner) {
    CGFloat x = fabs(cos(a)), y = fabs(sin(a)), hw = w / 2, hh = h / 2, r = MIN(corner, MIN(hw, hh));
    CGFloat ray = MIN(hw / MAX(x, 1e-5), hh / MAX(y, 1e-5));
    if (ray * x <= hw - r || ray * y <= hh - r) return ray;
    CGFloat cx = hw - r, cy = hh - r, b = cx * x + cy * y;
    return b + sqrt(MAX(0, b * b - cx * cx - cy * cy + r * r));
}
// One outline, sampled at the same 128 angles whatever it is, so Core Animation morphs one into the other point by point.
static CGPathRef CLDIslandPath(CGPoint c, CGFloat w, CGFloat h, CGFloat flower, CGFloat phase) {
    UIBezierPath *p = [UIBezierPath bezierPath];
    for (int i = 0; i < kRays; i++) {
        CGFloat a = 2 * M_PI * i / kRays;
        CGFloat pill = CLDPillRay(a, w, h, h / 2), fl = flower * kFlower[i];
        CGFloat r = pill + (fl - pill) * phase;
        CGPoint pt = CGPointMake(c.x + r * cos(a), c.y + r * sin(a));
        if (i == 0) [p moveToPoint:pt]; else [p addLineToPoint:pt];
    }
    [p closePath];
    return CGPathCreateCopy(p.CGPath);
}

@interface CLDDownloadHUD ()
@property (nonatomic, strong) UIWindow *window;
@end

@implementation CLDDownloadHUD {
    UIView *_root;
    CAShapeLayer *_shape, *_wave, *_rest, *_check;
    UILabel *_title, *_sub;
    CADisplayLink *_link;
    double _progress, _shown;
    CGFloat _cycle, _amp;
    CGFloat _W, _H;
    BOOL _done;
}

+ (instancetype)showInKeyWindow {
    CLDDownloadHUD *h = [CLDDownloadHUD new];
    [h build];
    return h;
}

- (void)build {
    UIWindowScene *scene = nil;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes)
        if ([s isKindOfClass:UIWindowScene.class] && s.activationState == UISceneActivationStateForegroundActive) scene = (UIWindowScene *)s;
    if (!scene) return;
    UIWindow *w = [[UIWindow alloc] initWithWindowScene:scene];
    w.windowLevel = UIWindowLevelAlert + 5;
    w.userInteractionEnabled = NO;   // the island is a sign, not a control
    w.backgroundColor = UIColor.clearColor;
    w.hidden = NO;
    self.window = w;
    CGFloat sw = w.bounds.size.width, top = MAX(w.safeAreaInsets.top, 20);
    _W = MIN(260, sw - 64); _H = 56;
    _root = [[UIView alloc] initWithFrame:CGRectMake((sw - _W) / 2, top + 6, _W, _H)];
    [w addSubview:_root];
    _shape = [CAShapeLayer layer];
    _shape.fillColor = [UIColor colorWithRed:0.11 green:0.11 blue:0.13 alpha:0.96].CGColor;
    _shape.shadowColor = UIColor.blackColor.CGColor;
    _shape.shadowOpacity = 0.3;
    _shape.shadowRadius = 10;
    _shape.shadowOffset = CGSizeMake(0, 4);
    CGPathRef p0 = CLDIslandPath(CGPointMake(_W / 2, _H / 2), _W, _H, 34, 0);
    _shape.path = p0;
    CGPathRelease(p0);
    [_root.layer addSublayer:_shape];
    _title = [UILabel new];
    _title.font = [CLDTheme.shared bodyFontOfSize:14 weight:UIFontWeightSemibold];
    _title.textColor = [UIColor colorWithRed:0.95 green:0.94 blue:0.96 alpha:1];
    _title.textAlignment = NSTextAlignmentCenter;
    _title.frame = CGRectMake(16, 9, _W - 32, 18);
    [_root addSubview:_title];
    _sub = [UILabel new];
    _sub.font = [CLDTheme.shared bodyFontOfSize:12 weight:UIFontWeightMedium];
    _sub.textColor = [UIColor colorWithWhite:1 alpha:0.75];
    _sub.textAlignment = NSTextAlignmentCenter;
    _sub.alpha = 0;
    [_root addSubview:_sub];
    UIColor *acc = CLDTheme.shared.accentBright;
    _wave = [CAShapeLayer layer]; _rest = [CAShapeLayer layer];
    for (CAShapeLayer *l in @[_rest, _wave]) { l.fillColor = UIColor.clearColor.CGColor; l.lineCap = kCALineCapRound; [_root.layer addSublayer:l]; }
    _wave.strokeColor = acc.CGColor; _wave.lineWidth = 3;
    _rest.strokeColor = [acc colorWithAlphaComponent:0.3].CGColor; _rest.lineWidth = 2;
    _check = [CAShapeLayer layer];
    _check.fillColor = UIColor.clearColor.CGColor;
    _check.strokeColor = UIColor.whiteColor.CGColor;
    _check.lineWidth = 3.5;
    _check.lineCap = kCALineCapRound;
    _check.lineJoin = kCALineJoinRound;
    _check.strokeEnd = 0;
    [_root.layer addSublayer:_check];
    _progress = -1;   // unknown until told: the wave runs at full height
    _amp = 0;
    _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick)];
    if (@available(iOS 15.0, *)) _link.preferredFrameRateRange = CAFrameRateRangeMake(30, 60, 60);
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    // a caller that never says how it ended does not leave the island up for good
    __weak CLDDownloadHUD *ws = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(240 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        CLDDownloadHUD *s = ws;
        if (s && !s->_done) [s failWithTitle:@""];
    });
    _root.alpha = 0;
    _root.transform = CGAffineTransformMakeScale(0.6, 0.6);
    [UIView animateWithDuration:0.45 delay:0 usingSpringWithDamping:0.75 initialSpringVelocity:0.5 options:0 animations:^{
        self->_root.alpha = 1;
        self->_root.transform = CGAffineTransformIdentity;
    } completion:nil];
}

// the reference's numbers: amplitude ramps in from 10 % and out by 95 %, a crest every 40 pt, 3 pt high
static CGFloat CLDWaveAmp(double p) {
    if (p < 0) return 1;
    CGFloat a = MAX(0, MIN(1, (p - 0.1) / 0.08)), b = MAX(0, MIN(1, (0.95 - p) / 0.08));
    return a * b;
}
- (void)tick {
    if (_done) return;
    double target = _progress < 0 ? 1 : _progress;
    _shown += (target - _shown) * 0.15;
    _cycle += 1.0 / 60 / 1.1;   // one crest passes in about a second
    _amp += (CLDWaveAmp(_progress < 0 ? -1 : _shown) - _amp) * 0.2;
    CGFloat x0 = 22, x1 = _W - 22, y = _H - 16, end = x0 + (x1 - x0) * _shown;
    UIBezierPath *p = [UIBezierPath bezierPath];
    for (CGFloat x = x0; x <= end; x += 1.5) {
        CGFloat yy = y + sin(((x - x0) / 40 - _cycle) * M_PI * 2) * 3 * _amp;
        if (x == x0) [p moveToPoint:CGPointMake(x, yy)]; else [p addLineToPoint:CGPointMake(x, yy)];
    }
    UIBezierPath *r = [UIBezierPath bezierPath];
    [r moveToPoint:CGPointMake(MIN(x1, end + 6), y)];
    [r addLineToPoint:CGPointMake(x1, y)];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _wave.path = end > x0 + 2 ? p.CGPath : nil;
    _rest.path = end + 6 < x1 ? r.CGPath : nil;
    [CATransaction commit];
}

- (void)setTitle:(NSString *)title subtitle:(NSString *)subtitle {
    _title.text = title;   // one line in the pill: the subtitle shows only with the result
}
- (void)setProgress:(double)fraction { _progress = MAX(0, MIN(1, fraction)); }

- (void)endWithColor:(UIColor *)fill words:(NSString *)words ok:(BOOL)ok {
    if (_done) return;
    _done = YES;
    [_link invalidate]; _link = nil;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _wave.path = nil; _rest.path = nil;
    [CATransaction commit];
    CGFloat side = 58;
    CGPoint c = CGPointMake(_W / 2, _H / 2 + 2);
    if (ok) {
        // the pill flows into the flower (one outline, the same 128 points), the colour into the accent
        CGPathRef to = CLDIslandPath(c, _W, _H, side / 2, 1);
        CABasicAnimation *m = [CABasicAnimation animationWithKeyPath:@"path"];
        m.fromValue = (__bridge id)_shape.path;
        m.toValue = (__bridge id)to;
        m.duration = 0.42;
        m.timingFunction = [CAMediaTimingFunction functionWithControlPoints:0.2 :0 :0 :1];
        _shape.path = to;
        CGPathRelease(to);
        [_shape addAnimation:m forKey:@"morph"];
        CABasicAnimation *col = [CABasicAnimation animationWithKeyPath:@"fillColor"];
        col.fromValue = (__bridge id)_shape.fillColor;
        col.toValue = (__bridge id)fill.CGColor;
        col.duration = 0.42;
        _shape.fillColor = fill.CGColor;
        [_shape addAnimation:col forKey:@"colour"];
        // the check: down to the left of the middle, then up to the right (the reference's checkX / checkY)
        UIBezierPath *chk = [UIBezierPath bezierPath];
        [chk moveToPoint:CGPointMake(c.x - 10, c.y)];
        [chk addLineToPoint:CGPointMake(c.x - 3, c.y + 6)];
        [chk addLineToPoint:CGPointMake(c.x + 11, c.y - 8)];
        _check.path = chk.CGPath;
        CGFloat lum = 0; [fill getWhite:&lum alpha:NULL];
        _check.strokeColor = (lum > 0.65 ? [UIColor colorWithWhite:0.08 alpha:1] : UIColor.whiteColor).CGColor;
        CABasicAnimation *draw = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
        draw.fromValue = @0; draw.toValue = @1;
        draw.beginTime = CACurrentMediaTime() + 0.3;
        draw.duration = 0.28;
        draw.fillMode = kCAFillModeBackwards;
        _check.strokeEnd = 1;
        [_check addAnimation:draw forKey:@"draw"];
        [UIView animateWithDuration:0.2 animations:^{ self->_title.alpha = 0; }];
        _sub.text = words;
        _sub.frame = CGRectMake(-40, c.y + side / 2 + 8, _W + 80, 18);
        _sub.textColor = UIColor.whiteColor;
        _sub.layer.shadowColor = UIColor.blackColor.CGColor;
        _sub.layer.shadowOpacity = 0.6;
        _sub.layer.shadowRadius = 4;
        _sub.layer.shadowOffset = CGSizeZero;
        [UIView animateWithDuration:0.3 delay:0.35 options:0 animations:^{ self->_sub.alpha = 1; } completion:nil];
        [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
    } else {
        _shape.fillColor = fill.CGColor;
        _title.text = words;
        CAKeyframeAnimation *shake = [CAKeyframeAnimation animationWithKeyPath:@"position.x"];
        shake.values = @[@0, @-10, @9, @-6, @4, @0];
        shake.additive = YES;
        shake.duration = 0.4;
        [_root.layer addAnimation:shake forKey:@"shake"];
        [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeError];
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((ok ? 1.9 : 1.6) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [UIView animateWithDuration:0.3 animations:^{
            self->_root.alpha = 0;
            self->_root.transform = CGAffineTransformMakeScale(0.7, 0.7);
        } completion:^(__unused BOOL f) {
            self.window.hidden = YES;
            self.window = nil;
        }];
    });
}

- (void)finishWithTitle:(NSString *)title subtitle:(NSString *)subtitle {
    NSString *words = subtitle.length ? [NSString stringWithFormat:@"%@ · %@", title ?: @"", subtitle] : (title ?: @"");
    [self endWithColor:CLDTheme.shared.accentBright words:words ok:YES];
}
- (void)failWithTitle:(NSString *)title {
    [self endWithColor:[UIColor colorWithRed:0.72 green:0.15 blue:0.2 alpha:0.96] words:title ?: @"" ok:NO];
}

@end
