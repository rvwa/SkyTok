// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDBento.h"
#import "CLDM3Motion.h"
#import "CLDTouch.h"
#import "CLDGlyph.h"
#import "CLDTheme.h"
#import "CLDShapes.h"
#import "CLDRowView.h"
#import "CLDLoc.h"

static UIColor *CLDMixTo(UIColor *a, UIColor *b, CGFloat t) {
    CGFloat r1 = 0, g1 = 0, b1 = 0, a1 = 1, r2 = 0, g2 = 0, b2 = 0, a2 = 1;
    [a getRed:&r1 green:&g1 blue:&b1 alpha:&a1];
    [b getRed:&r2 green:&g2 blue:&b2 alpha:&a2];
    return [UIColor colorWithRed:r1 + (r2 - r1) * t green:g1 + (g2 - g1) * t blue:b1 + (b2 - b1) * t alpha:1];
}
static CGFloat CLDLuma(UIColor *c) {
    CGFloat r = 0, g = 0, b = 0, a = 1;
    [c getRed:&r green:&g blue:&b alpha:&a];
    return 0.299 * r + 0.587 * g + 0.114 * b;
}
UIColor *CLDBentoMix(UIColor *a, UIColor *b, CGFloat t) { return CLDMixTo(a, b, t); }
void CLDBentoTones(UIColor *fill, UIColor **top, UIColor **bottom) {
    if (CLDLuma(fill) > 0.5) {
        *top = [UIColor colorWithWhite:1 alpha:0xB8 / 255.0];
        *bottom = [UIColor colorWithWhite:1 alpha:0x10 / 255.0];
        return;
    }
    UIColor *tint = CLDMixTo(fill, UIColor.whiteColor, 0.52);
    *top = [tint colorWithAlphaComponent:0x7A / 255.0];
    *bottom = [tint colorWithAlphaComponent:0x0E / 255.0];
}

@implementation CLDPressControl {
    CALayer *_wave;
    CGFloat _give, _rest;   // how far the corners have gone, 0 … 1; the layer's own radius
}
- (CGFloat)cornerNow:(CGFloat)rest { return self.heldRadius > 0 ? MAX(0, rest + (self.heldRadius - rest) * _give) : rest; }
- (void)restAt:(CGFloat)radius {
    _rest = radius;
    if (_give == 0) self.layer.cornerRadius = radius;
}
- (void)reshape {
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.layer.cornerRadius = _wave.cornerRadius = [self cornerNow:_rest];
    [CATransaction commit];
}
- (void)press:(BOOL)held {
    if (CLDMenuCalm()) return;   // the wave alone answers the finger
    if (self.heldRadius > 0 && CLDTheme.shared.design == CLDDesignMaterial) {
        if (held && _give == 0) _rest = self.layer.cornerRadius;
        __weak CLDPressControl *ws = self;
        CLDSpringTo(self, @"shape", CLDSpringFast, _give, held ? 1 : 0, ^(CGFloat p) { CLDPressControl *me = ws; if (me) { me->_give = p; [me reshape]; } },
                    ^{ CLDPressControl *me = ws; if (me) { me->_give = held ? 1 : 0; [me reshape]; } });
    }
    BOOL glass = CLDTheme.shared.design == CLDDesignGlass;
    void (^to)(void) = ^{ self.transform = held ? CGAffineTransformMakeScale(0.985, 0.985) : CGAffineTransformIdentity; };
    if (glass && !held) {
        [UIView animateWithDuration:0.34 delay:0 usingSpringWithDamping:0.62 initialSpringVelocity:0.4
                            options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:to completion:nil];
        return;
    }
    if (CLDTheme.shared.design == CLDDesignMaterial) { CLDSpringRun(CLDSpringFast, to, nil); return; }
    UIViewPropertyAnimator *a = [[UIViewPropertyAnimator alloc] initWithDuration:held ? 0.11 : 0.14 controlPoint1:CGPointMake(0.2, 0) controlPoint2:CGPointMake(0, 1) animations:to];
    a.userInteractionEnabled = YES;
    [a startAnimation];
}
- (void)setHighlighted:(BOOL)highlighted {
    if (highlighted == self.highlighted) return;
    [super setHighlighted:highlighted];
    [self press:highlighted];
    if (!highlighted) [self waveAway];
}
- (BOOL)beginTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    CLDHapticReady();
    if (CLDTheme.shared.design != CLDDesignGlass) [self waveFrom:[touch locationInView:self]];
    return [super beginTrackingWithTouch:touch withEvent:event];
}
- (void)waveFrom:(CGPoint)p {
    [_wave removeFromSuperlayer];
    CGSize s = self.bounds.size;
    if (s.width < 2 || s.height < 2) return;
    CGFloat R = hypot(MAX(p.x, s.width - p.x), MAX(p.y, s.height - p.y));
    // 24.12 (owner's photo: a big grey circle behind the «SkyTok» capsule): the wave was cut only where the control cuts its
    // own children; it lies in a box of the control's shape now, whatever the control does
    CALayer *box = [CALayer layer];
    box.frame = self.layer.bounds;
    box.cornerRadius = MIN(self.layer.cornerRadius, MIN(s.width, s.height) / 2);
    box.cornerCurve = self.layer.cornerCurve;
    box.maskedCorners = self.layer.maskedCorners;
    box.masksToBounds = YES;
    CAShapeLayer *dot = [CAShapeLayer layer];
    dot.bounds = CGRectMake(0, 0, R * 2, R * 2);
    dot.position = p;
    dot.path = [UIBezierPath bezierPathWithOvalInRect:dot.bounds].CGPath;
    dot.fillColor = [(self.waveInk ?: CLDTheme.shared.textPrimary) colorWithAlphaComponent:(CLDTheme.shared.design == CLDDesignMaterial ? 0x22 : 0x2E) / 255.0].CGColor;
    CABasicAnimation *grow = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
    grow.fromValue = @0.06;
    grow.toValue = @1;
    grow.duration = 0.3;
    grow.timingFunction = [CAMediaTimingFunction functionWithControlPoints:0.2 :0 :0 :1];
    if (!CLDMenuCalm()) [dot addAnimation:grow forKey:@"cld.wave"];
    [box addSublayer:dot];
    [self.layer addSublayer:box];
    _wave = box;
}
- (void)waveAway {
    CALayer *w = _wave;
    _wave = nil;
    if (!w) return;
    [CATransaction begin];
    [CATransaction setCompletionBlock:^{ [w removeFromSuperlayer]; }];
    CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
    fade.fromValue = @1;
    fade.toValue = @0;
    fade.duration = 0.3;
    w.opacity = 0;
    [w addAnimation:fade forKey:@"cld.fade"];
    [CATransaction commit];
}
@end

UIBezierPath *CLDFourCorners(CGRect b, const CGFloat c[4]) {
    CGFloat m = MIN(b.size.width, b.size.height) / 2, W = b.size.width, H = b.size.height;
    CGFloat tl = MIN(c[0], m), tr = MIN(c[1], m), br = MIN(c[2], m), bl = MIN(c[3], m);
    UIBezierPath *p = [UIBezierPath bezierPath];
    [p addArcWithCenter:CGPointMake(tl, tl) radius:tl startAngle:M_PI endAngle:M_PI * 1.5 clockwise:YES];
    [p addArcWithCenter:CGPointMake(W - tr, tr) radius:tr startAngle:-M_PI_2 endAngle:0 clockwise:YES];
    [p addArcWithCenter:CGPointMake(W - br, H - br) radius:br startAngle:0 endAngle:M_PI_2 clockwise:YES];
    [p addArcWithCenter:CGPointMake(bl, H - bl) radius:bl startAngle:M_PI_2 endAngle:M_PI clockwise:YES];
    [p closePath];
    return p;
}

@implementation CLDBentoTile {
    CGFloat _c[4];
    CAShapeLayer *_mask;
    UIView *_mark;
    CGFloat _turn;
    CGRect (^_where)(CGSize);
    UILabel *_name;
    CLDSealToggle *_switch;
    void (^_changed)(BOOL);
}
- (instancetype)initWithTitle:(NSString *)title fill:(UIColor *)fill corners:(const CGFloat[4])corners {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    memcpy(_c, corners, sizeof(_c));
    _fill = fill;
    _badgeGap = 6;
    _ink = [CLDTheme.shared inkOn:fill];
    self.waveInk = _ink;
    self.backgroundColor = fill;
    _mask = [CAShapeLayer layer];
    self.layer.mask = _mask;
    self.heldRadius = 12;
    _name = [UILabel new];
    _name.text = title;
    _name.textColor = _ink;
    _name.numberOfLines = 2;
    _name.userInteractionEnabled = NO;
    [self addSubview:_name];
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = title;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    [self addTarget:self action:@selector(fire) forControlEvents:UIControlEventTouchUpInside];
    return self;
}
- (void)setMark:(NSString *)glyph turn:(CGFloat)degrees where:(CGRect (^)(CGSize))where {
    UIColor *top = nil, *bottom = nil;
    CLDBentoTones(_fill, &top, &bottom);
    CGFloat side = where(CGSizeMake(180, 100)).size.width;
    UIImageView *v = [[UIImageView alloc] initWithImage:[UIImage cld_glyph:glyph box:side top:top bottom:bottom]];
    [self setMarkView:v turn:degrees where:where];
}
- (void)setMarkView:(UIView *)v turn:(CGFloat)degrees where:(CGRect (^)(CGSize))where {
    [_mark removeFromSuperview];
    _mark = v;
    _turn = degrees * M_PI / 180;
    _where = [where copy];
    v.userInteractionEnabled = NO;
    if (v) [self insertSubview:v atIndex:0];
    [self setNeedsLayout];
}
- (void)setBadge:(UIView *)badge { [_badge removeFromSuperview]; _badge = badge; badge.userInteractionEnabled = NO; if (badge) [self addSubview:badge]; }
- (void)setSide:(UIView *)side { [_side removeFromSuperview]; _side = side; side.userInteractionEnabled = NO; if (side) [self addSubview:side]; }
- (void)addSwitchOn:(BOOL)on changed:(void (^)(BOOL))changed {
    _changed = [changed copy];
    _switch = [CLDSealToggle new];
    BOOL dark = CLDLuma(_fill) <= 0.5;   // the reference's inverted switch: its own pair on a coloured tile
    [_switch setOnTrack:dark ? [CLDTheme harmonicTurn:0 chroma:40 darkTone:86] : _ink knob:dark ? CLDMixTo(_fill, UIColor.blackColor, 0.35) : _fill];
    [_switch setOn:on animated:NO];
    [_switch addTarget:self action:@selector(switched) forControlEvents:UIControlEventValueChanged];
    [self addSubview:_switch];
    self.accessibilityValue = on ? CLDL(@"включено") : CLDL(@"выключено");
}
- (void)switched {
    CLDHapticSelect();
    self.accessibilityValue = _switch.isOn ? CLDL(@"включено") : CLDL(@"выключено");
    if (_changed) _changed(_switch.isOn);
}
- (void)fire {
    if (self.onTap) { CLDHapticLight(); self.onTap(); return; }
    if (_switch) { [_switch setOn:!_switch.isOn animated:YES]; [self switched]; }
}
// The name is never cut: two lines, then smaller, and a word is not broken across lines.
- (CGSize)fitName:(CGFloat)size width:(CGFloat)w height:(CGFloat)h {
    CGSize got = CGSizeZero;
    for (; size >= 10; size -= 0.5) {
        UIFont *f = [CLDTheme.shared menuFontOfSize:size weight:UIFontWeightBold];
        _name.font = f;
        BOOL whole = YES;
        for (NSString *word in [_name.text componentsSeparatedByString:@" "])
            if (ceil([word sizeWithAttributes:@{ NSFontAttributeName: f }].width) > w) { whole = NO; break; }
        got = [_name sizeThatFits:CGSizeMake(w, CGFLOAT_MAX)];
        if (whole && got.height <= h + 0.5 && got.height <= ceil(f.lineHeight * 2) + 1) break;
    }
    return CGSizeMake(MIN(w, ceil(got.width)), MIN(h, ceil(got.height)));
}
- (void)reshape {
    const CGFloat c[4] = { [self cornerNow:_c[0]], [self cornerNow:_c[1]], [self cornerNow:_c[2]], [self cornerNow:_c[3]] };
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    _mask.frame = self.bounds;
    _mask.path = CLDFourCorners(self.bounds, c).CGPath;
    [CATransaction commit];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width, H = self.bounds.size.height;
    if (W < 2 || H < 2) return;
    [self reshape];
    if (_mark && _where) {
        CGRect f = _where(self.bounds.size);
        _mark.transform = CGAffineTransformIdentity;
        _mark.frame = f;
        _mark.transform = CGAffineTransformMakeRotation(_turn);
    }
    CGSize sw = _switch ? CGSizeMake(52, 32) : CGSizeZero;
    if (_nameAtEnd) {
        CGFloat right = W - 18;
        if (_switch) { _switch.frame = CGRectMake(W - 16 - sw.width, (H - sw.height) / 2, sw.width, sw.height); right = CGRectGetMinX(_switch.frame) - 14; }
        CGSize n = [self fitName:16 width:MAX(40, right - 18) height:H - 16];
        _name.textAlignment = NSTextAlignmentRight;
        _name.frame = CGRectMake(right - n.width, (H - n.height) / 2, n.width, n.height);
        return;
    }
    if (_nameAtStart) {
        CGFloat right = W - 16;
        if (_side) {
            CGSize s = _side.bounds.size;
            _side.center = CGPointMake(W - 16 - s.width / 2, H / 2);
            right -= s.width + 12;
        }
        CGSize n = [self fitName:16.5 width:MAX(40, right - 18) height:H - 16];
        _name.textAlignment = NSTextAlignmentLeft;
        _name.frame = CGRectMake(18, (H - n.height) / 2, n.width, n.height);
        return;
    }
    if (_switch) _switch.frame = CGRectMake(W - 10 - sw.width, 10, sw.width, sw.height);
    CGFloat over = (_badge ? _badge.bounds.size.height + _badgeGap : 0) + (_switch && !_badge ? sw.height + 2 : 0);
    CGSize n = [self fitName:15.5 width:W - 26 height:H - 12 - 8 - over];
    CGFloat y = H - 12 - n.height;
    _name.textAlignment = NSTextAlignmentLeft;
    _name.frame = CGRectMake(14, y, n.width, n.height);
    if (_badge) _badge.center = CGPointMake(14 + _badge.bounds.size.width / 2, y - _badgeGap - _badge.bounds.size.height / 2);
}
@end

UIView *CLDBentoPhone(UIColor *fill) {
    CGSize S = CGSizeMake(64, 82);
    UIColor *a = nil, *b = nil;
    CLDBentoTones(fill, &a, &b);
    CGFloat ta = CGColorGetAlpha(a.CGColor);
    UIImage *img = [[[UIGraphicsImageRenderer alloc] initWithSize:S] imageWithActions:^(UIGraphicsImageRendererContext *c) {
        CGContextRef g = c.CGContext;
        CGRect r = CGRectInset(CGRectMake(0, 0, S.width, S.height), 2, 2);
        UIBezierPath *body = [UIBezierPath bezierPathWithRoundedRect:r cornerRadius:12];
        CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
        CGGradientRef inside = CGGradientCreateWithColors(rgb, (__bridge CFArrayRef)@[(id)[a colorWithAlphaComponent:0x30 / 255.0].CGColor, (id)[b colorWithAlphaComponent:0x05 / 255.0].CGColor], NULL);
        CGGradientRef edge = CGGradientCreateWithColors(rgb, (__bridge CFArrayRef)@[(id)a.CGColor, (id)b.CGColor], NULL);
        CGContextSaveGState(g);
        [body addClip];
        CGContextDrawLinearGradient(g, inside, CGPointZero, CGPointMake(0, S.height), 0);
        CGContextRestoreGState(g);
        CGContextSaveGState(g);
        CGContextAddPath(g, body.CGPath);
        CGContextSetLineWidth(g, 2.2);
        CGContextReplacePathWithStrokedPath(g);
        CGContextClip(g);
        CGContextDrawLinearGradient(g, edge, CGPointZero, CGPointMake(0, S.height), 0);
        CGContextRestoreGState(g);
        CGGradientRelease(inside); CGGradientRelease(edge); CGColorSpaceRelease(rgb);
        [[[UIImage cld_glyph:@"heart" box:14] imageWithTintColor:[a colorWithAlphaComponent:1] renderingMode:UIImageRenderingModeAlwaysOriginal]
            drawInRect:CGRectMake(S.width - 14 - 8, S.height * 0.36, 14, 14) blendMode:kCGBlendModeNormal alpha:ta];
        [[a colorWithAlphaComponent:0x66 / 255.0] setFill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(9, S.height - 20, S.width * 0.62 - 9, 3.5) cornerRadius:1.75] fill];
        [[a colorWithAlphaComponent:0x44 / 255.0] setFill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(9, S.height - 13, S.width * 0.45 - 9, 3.5) cornerRadius:1.75] fill];
    }];
    return [[UIImageView alloc] initWithImage:img];
}

UIView *CLDBentoChips(NSArray<UIImage *> *pics, UIColor *fill) {
    UIColor *ink = [CLDTheme.shared inkOn:fill], *chip = CLDMixTo(fill, ink, 0.16);
    UIView *box = [[UIView alloc] initWithFrame:CGRectMake(0, 0, pics.count ? 32 + 24 * (pics.count - 1) : 0, 32)];
    CGFloat x = 0;
    for (UIImage *p in pics) {
        UIView *one = [[UIView alloc] initWithFrame:CGRectMake(x, 0, 32, 32)];
        one.backgroundColor = chip;
        one.layer.cornerRadius = 10;
        one.layer.cornerCurve = kCACornerCurveContinuous;
        one.layer.borderWidth = 2;
        one.layer.borderColor = fill.CGColor;
        UIImageView *v = [[UIImageView alloc] initWithFrame:CGRectMake(6, 6, 20, 20)];
        v.image = p;
        v.tintColor = ink;
        v.contentMode = UIViewContentModeScaleAspectFit;
        [one addSubview:v];
        [box addSubview:one];
        x += 24;
    }
    return box;
}

@interface CLDFanView : UIView
@property (nonatomic, copy) NSArray<UIImageView *> *cards;
@end
@implementation CLDFanView
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width, H = self.bounds.size.height;
    self.cards[0].center = CGPointMake(6 + 13, H / 2 + 4);
    self.cards[1].center = CGPointMake(W / 2 + 4, H / 2 + 2);
    self.cards[2].center = CGPointMake(W - 6 - 26, H / 2);
}
@end
UIView *CLDBentoFan(UIImage *small, UIImage *middle, UIImage *big) {
    CLDFanView *fan = [CLDFanView new];
    struct { CGFloat side, radius, turn, alpha; } K[] = { { 26, 7, -8, 0.85 }, { 38, 10, 11, 0.94 }, { 52, 14, 0, 1 } };
    NSArray *imgs = @[small ?: (id)NSNull.null, middle ?: (id)NSNull.null, big ?: (id)NSNull.null];
    NSMutableArray *cards = [NSMutableArray array];
    for (NSUInteger i = 0; i < 3; i++) {
        CGFloat s = K[i].side;
        UIImage *src = imgs[i] == NSNull.null ? nil : imgs[i];
        CGFloat radius = K[i].radius;
        // drawn once at its size: the bundle's icons are far larger, and a rounded clip per frame is dear
        UIImage *img = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(s, s)] imageWithActions:^(__unused UIGraphicsImageRendererContext *c) {
            [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, s, s) cornerRadius:radius] addClip];
            if (src) [src drawInRect:CGRectMake(0, 0, s, s)];
            else { [CLDTheme.shared.menuAccent setFill]; UIRectFill(CGRectMake(0, 0, s, s)); }
        }];
        UIImageView *v = [[UIImageView alloc] initWithImage:img];
        v.alpha = K[i].alpha;
        v.transform = CGAffineTransformMakeRotation(K[i].turn * M_PI / 180);
        [fan addSubview:v];
        [cards addObject:v];
    }
    fan.cards = cards;
    return fan;
}

UIView *CLDBentoCookie(UIColor *line) {
    UIView *box = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 66, 66)];
    CAShapeLayer *l = [CAShapeLayer layer];
    l.frame = box.bounds;
    l.path = [CLDShapes sparkPathInRect:CGRectInset(box.bounds, 2.4, 2.4) lobes:12 amplitude:0.075].CGPath;
    l.fillColor = UIColor.clearColor.CGColor;
    l.strokeColor = line.CGColor;
    l.lineWidth = 2.4;
    [box.layer addSublayer:l];
    UILabel *aa = [[UILabel alloc] initWithFrame:box.bounds];
    aa.text = @"Aa";
    aa.textAlignment = NSTextAlignmentCenter;
    aa.font = [CLDTheme.shared menuTitleOfSize:23 weight:UIFontWeightBold];
    aa.textColor = line;
    [box addSubview:aa];
    return box;
}
