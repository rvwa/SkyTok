// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDNeeds.h"
#import "CLDTouch.h"
#import "CLDGlyph.h"
#import "CLDRowView.h"
#import "../../Core/CLDLoc.h"
#import "CLDM3Motion.h"
#import <objc/runtime.h>
#import "CLDBento.h"
#import "CLDSparkChip.h"
#import "CLDTheme.h"
#import "CLDShapes.h"
#import "CLDInfoCard.h"

// The menu's switch. 0.85: one per design system, drawn in the same 34 pt control (its touch area never
// changes; the drawing may reach a little past it):
//  Material 3   — the scalloped seal (0.42): filled with the accent and a check when on, an outline when off;
//  Liquid Glass — iOS 26's switch: a capsule track (accent when on, frosted when off) and a glass knob
//                 with a light rim that stretches while the finger holds it and springs across;
//  Nothing UI   — a monochrome pill outline with a dot: on, the pill fills with ink and the dot turns
//                 paper-coloured; the dot travels with a precise, damped ease.
static UIColor *CLDMixColor(UIColor *a, UIColor *b, CGFloat t);
// 22.12 (owner: «галочка должна быть из эталона»): the check its switch draws — a 2 pt round line in a 16 pt box.
static UIImage *CLDTick(void) {
    static UIImage *img;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        img = [[[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(16, 16)] imageWithActions:^(__unused UIGraphicsImageRendererContext *c) {
            const CGFloat k = 16.0 / 24;
            UIBezierPath *p = [UIBezierPath bezierPath];
            [p moveToPoint:CGPointMake(8 - 6.5 * k, 8 + 0.5 * k)];
            [p addLineToPoint:CGPointMake(8 - 2 * k, 8 + 5 * k)];
            [p addLineToPoint:CGPointMake(8 + 7 * k, 8 - 4.5 * k)];
            p.lineWidth = 2;
            p.lineCapStyle = kCGLineCapRound;
            p.lineJoinStyle = kCGLineJoinRound;
            [p stroke];
        }] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    });
    return img;
}
@implementation CLDSealToggle {
    CAShapeLayer *_track;       // glass / nothing
    UIView *_knob;              // glass / nothing
    CAGradientLayer *_knobRim;
    UIImageView *_m3Check;      // 2.1.24: Material 3 — the check inside the thumb
    BOOL _pressed;
    NSInteger _builtFor;
    UIColor *_onTrack, *_onKnob;
    // 23.12: Material 3 draws the whole switch from one progress (0 off … 1 on), see m3Draw
    CAShapeLayer *_thumb, *_tick;
    CGFloat _p, _held, _dragFrom;
    BOOL _dragging;
    UIPanGestureRecognizer *_drag;
    CFTimeInterval _turned;     // when it last began to move
}
- (void)setOnTrack:(UIColor *)track knob:(UIColor *)knob { _onTrack = track; _onKnob = knob; [self setNeedsLayout]; }
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _builtFor = -1;
        _track = [CAShapeLayer layer];
        _track.name = @"cld.switchTrack";
        [self.layer insertSublayer:_track atIndex:0];
        _knob = [UIView new];
        _knob.userInteractionEnabled = NO;
        _knob.layer.cornerCurve = kCACornerCurveContinuous;
        [self addSubview:_knob];
        _knobRim = [CAGradientLayer layer];
        _knobRim.startPoint = CGPointMake(0.2, 0);
        _knobRim.endPoint = CGPointMake(0.8, 1);
        [_knob.layer addSublayer:_knobRim];
        _m3Check = [[UIImageView alloc] initWithImage:CLDTick()];
        _m3Check.contentMode = UIViewContentModeCenter;
        [_knob addSubview:_m3Check];
        [self addTarget:self action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
    }
    return self;
}
// The Material 3 switch by the design package and the reference's M3Switch (23.12): a 52 × 32 track with a 2 pt outline
// that goes as it turns on, a thumb of 16 off, 24 with ✓ on, 28 under the finger. Colour, place and size follow one
// progress, so a drag, a tap and a change from outside look the same and can take over from each other midway.
- (void)m3Layers {
    if (_thumb) return;
    _thumb = [CAShapeLayer layer];
    _tick = [CAShapeLayer layer];
    const CGFloat k = 16.0 / 24;
    UIBezierPath *v = [UIBezierPath bezierPath];
    [v moveToPoint:CGPointMake(-6.5 * k, 0.5 * k)];
    [v addLineToPoint:CGPointMake(-2 * k, 5 * k)];
    [v addLineToPoint:CGPointMake(7 * k, -4.5 * k)];
    _tick.path = v.CGPath;
    _tick.fillColor = nil; _tick.lineWidth = 2; _tick.lineCap = kCALineCapRound; _tick.lineJoin = kCALineJoinRound;
    for (CAShapeLayer *l in @[_thumb, _tick]) [self.layer addSublayer:l];
    _drag = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(dragged:)];
    _drag.delegate = (id<UIGestureRecognizerDelegate>)self;
    _drag.maximumNumberOfTouches = 1;
    [self addGestureRecognizer:_drag];
}
- (void)m3Draw {
    [self m3Layers];
    CLDTheme *t = CLDTheme.shared;
    CGRect tr = [self trackRect];
    CGFloat q = MAX(0, MIN(1, _p)), e = q * q * (3 - 2 * q);
    BOOL rtl = self.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
    CGFloat x = CGRectGetMinX(tr) + 16 + 20 * (rtl ? 1 - _p : _p), y = CGRectGetMidY(tr), rest = 16 + 8 * q, d = rest + (28 - rest) * _held;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _track.frame = self.bounds;
    _track.path = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(tr, 1 - e, 1 - e) cornerRadius:16 - (1 - e)].CGPath;
    _track.fillColor = CLDMixColor([t role:CLDRoleContainerHigh], [t role:CLDRolePrimary], e).CGColor;
    _track.strokeColor = [[t role:CLDRoleOutline] colorWithAlphaComponent:1 - e].CGColor;
    _track.lineWidth = 2;
    _thumb.path = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(x - d / 2, y - d / 2, d, d)].CGPath;
    _thumb.fillColor = CLDMixColor([t role:CLDRoleOutline], [t role:CLDRoleOnPrimary], e).CGColor;
    _tick.position = CGPointMake(x, y);
    _tick.strokeColor = [t role:CLDRolePrimary].CGColor;
    CGFloat drawn = MAX(0, MIN(1, 2 * e - 1));   // the check is written as the thumb arrives
    _tick.strokeEnd = drawn;
    _tick.opacity = MIN(1, drawn * 4);
    [CATransaction commit];
}
- (void)m3GoTo:(CGFloat)to animated:(BOOL)animated { [self m3GoTo:to speed:CLDSpringOwnSpeed animated:animated]; }
- (void)m3GoTo:(CGFloat)to speed:(CGFloat)speed animated:(BOOL)animated {
    if (!animated || !self.window) { CLDMotionStop(self, @"on"); _p = to; [self m3Draw]; return; }
    __weak CLDSealToggle *ws = self;
    // 25.12: on Google's own spring for a switch (fast spatial): the thumb runs a hair past its end and settles
    CLDSpringToAt(self, @"on", CLDSpringFast, _p, to, speed, ^(CGFloat p) { CLDSealToggle *me = ws; if (me) { me->_p = p; [me m3Draw]; } }, nil);
}
- (void)m3Hold:(BOOL)held {
    if (!self.window) { CLDMotionStop(self, @"held"); _held = held; [self m3Draw]; return; }
    __weak CLDSealToggle *ws = self;
    CLDSpringTo(self, @"held", CLDSpringFast, _held, held ? 1 : 0, ^(CGFloat h) { CLDSealToggle *me = ws; if (me) { me->_held = h; [me m3Draw]; } }, nil);
}
- (void)dragged:(UIPanGestureRecognizer *)g {
    CGFloat way = self.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft ? -1 : 1;
    if (g.state == UIGestureRecognizerStateBegan) {
        CLDMotionStop(self, @"on");
        _dragging = YES;
        _dragFrom = _p;
        [self setPressedLook:YES];
    } else if (g.state == UIGestureRecognizerStateChanged) {
        _p = MAX(0, MIN(1, _dragFrom + [g translationInView:self].x * way / 20));
        [self m3Draw];
    } else {
        _dragging = NO;
        [self setPressedLook:NO];
        BOOL on = g.state == UIGestureRecognizerStateEnded ? _p >= 0.5 : _on, changed = on != _on;
        _on = on;
        [self m3GoTo:on ? 1 : 0 speed:[g velocityInView:self].x * way / 20 animated:YES];   // on with the finger's own speed
        if (changed) [self sendActionsForControlEvents:UIControlEventValueChanged];
    }
}
// a sideways move that starts on the switch is the switch's: the page's own swipe waits for it
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    if (g != _drag) return [super gestureRecognizerShouldBegin:g];
    CGPoint v = [_drag velocityInView:self];
    return self.enabled && CLDTheme.shared.design == CLDDesignMaterial && fabs(v.x) > fabs(v.y);
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)other {
    return g == _drag && [other isKindOfClass:UIPanGestureRecognizer.class];
}
- (BOOL)pointInside:(CGPoint)p withEvent:(UIEvent *)e {
    if (CLDTheme.shared.design != CLDDesignMaterial) return [super pointInside:p withEvent:e];
    return CGRectContainsPoint(CGRectUnion(self.bounds, CGRectInset([self trackRect], -4, -8)), p);
}
- (NSString *)accessibilityValue { return self.on ? @"1" : @"0"; }
- (CGSize)intrinsicContentSize { return CGSizeMake(30, 30); }

// Track and knob rectangles (self coordinates; they may extend past the 34 pt control).
- (CGRect)trackRect {
    CLDDesign d = CLDTheme.shared.design;
    // 2.1.24: Material 3's switch — a 52 × 32 track
    if (d == CLDDesignMaterial) { CGRect b = self.bounds; return CGRectMake(CGRectGetMaxX(b) - 52, CGRectGetMidY(b) - 16, 52, 32); }
    // 21.12 (the Liquid Glass photo): the glass switch is 63 × 28
    // 21.12 (Nothing menu mockup): Nothing's own switch, a 52 × 30 capsule with a round knob carrying × or ✓
    CGSize s = d == CLDDesignGlass ? CGSizeMake(63, 28) : CGSizeMake(52, 30);
    CGRect b = self.bounds;
    if (d == CLDDesignGlass || d == CLDDesignNothing) return CGRectMake(CGRectGetMaxX(b) - s.width, CGRectGetMidY(b) - s.height / 2, s.width, s.height);
    return CGRectMake(CGRectGetMaxX(b) - s.width + 4, CGRectGetMidY(b) - s.height / 2, s.width, s.height);
}
- (CGRect)knobRectOn:(BOOL)on {
    CLDDesign d = CLDTheme.shared.design;
    CGRect t = [self trackRect];
    if (d == CLDDesignGlass) {
        CGFloat h = t.size.height - 4, w = _pressed ? h + 9 : h + 4;   // a capsule knob, wider while held
        CGFloat x = on ? CGRectGetMaxX(t) - 2 - w : CGRectGetMinX(t) + 2;
        return CGRectMake(x, CGRectGetMinY(t) + 2, w, h);
    }
    CGFloat dsz = t.size.height - 4 + (_pressed ? 2 : 0);   // Nothing: a round knob 2 pt inside the capsule
    CGFloat x = on ? CGRectGetMaxX(t) - 2 - dsz : CGRectGetMinX(t) + 2;
    return CGRectMake(x, CGRectGetMidY(t) - dsz / 2, dsz, dsz);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self paint];
}

- (void)paint {
    CLDTheme *t = CLDTheme.shared;
    CLDDesign d = t.design;
    // 2.1.24: Material 3 draws the real M3 switch (the scalloped seal is gone)
    _track.hidden = NO;
    BOOL m3 = d == CLDDesignMaterial;
    _knob.hidden = m3;
    _thumb.hidden = _tick.hidden = !m3;
    if (m3) { _builtFor = d; [self m3Draw]; return; }
    _m3Check.hidden = d != CLDDesignMaterial && d != CLDDesignNothing;
    _builtFor = d;
    CGRect tr = [self trackRect];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _track.frame = self.bounds;
    _track.path = [UIBezierPath bezierPathWithRoundedRect:tr cornerRadius:tr.size.height / 2].CGPath;
    if (d == CLDDesignGlass) {
        // 21.12 (the photo): on — the deep navy track #132040, off — a pale grey one
        _track.fillColor = [self lgTrack].CGColor;
        _track.strokeColor = [UIColor colorWithWhite:1 alpha:_listed ? 0 : self.on ? 0.18 : 0.30].CGColor;
        _track.lineWidth = 1;
        _knob.backgroundColor = [UIColor colorWithWhite:1 alpha:_pressed ? 0.72 : 0.97];
        _knob.layer.shadowColor = UIColor.blackColor.CGColor;
        _knob.layer.shadowOpacity = _listed ? 0.18 : 0.28;
        _knob.layer.shadowRadius = 4;
        _knob.layer.shadowOffset = CGSizeMake(0, 2);
        _knobRim.hidden = _listed;
        _knobRim.colors = @[ (id)[UIColor colorWithWhite:1 alpha:0.9].CGColor, (id)[UIColor colorWithWhite:1 alpha:0.0].CGColor ];
    } else {
        [self ntTrack];
        _knob.layer.shadowOpacity = 0;
        _knobRim.hidden = YES;
    }
    [CATransaction commit];
    CGRect kr = [self knobRectOn:self.on];
    _knob.bounds = CGRectMake(0, 0, kr.size.width, kr.size.height);
    _knob.center = CGPointMake(CGRectGetMidX(kr), CGRectGetMidY(kr));
    _knob.layer.cornerRadius = kr.size.height / 2;
    _knobRim.frame = CGRectInset(_knob.bounds, 0, 0);
    _knobRim.cornerRadius = kr.size.height / 2;
    _m3Check.frame = _knob.bounds;
}
// 21.12 (Nothing mockup): off — the page's colour inside a 2 pt ink outline, an ink knob with × in a thin ring; on — an ink
// track with a knob of the page's colour and ✓
- (void)setNtInverted:(BOOL)v { _ntInverted = v; [self setNeedsLayout]; }
- (void)ntTrack {
    CLDTheme *t = CLDTheme.shared;
    UIColor *ink = _ntInverted ? t.bg : t.textPrimary, *page = _ntInverted ? t.textPrimary : t.bg;
    _track.fillColor = (self.on ? ink : page).CGColor;
    _track.strokeColor = (self.on ? page : ink).CGColor;
    _track.lineWidth = 2;
    [self ntKnob];
}
- (void)ntKnob {
    CLDTheme *t = CLDTheme.shared;
    UIColor *ink = _ntInverted ? t.bg : t.textPrimary, *page = _ntInverted ? t.textPrimary : t.bg;
    _knob.backgroundColor = self.on ? page : ink;
    _knob.layer.borderWidth = 1.2;
    _knob.layer.borderColor = (self.on ? ink : page).CGColor;
    _m3Check.image = self.on ? CLDTick() : [UIImage cld_symbol:@"xmark" size:11 weight:UIImageSymbolWeightBold];
    _m3Check.tintColor = self.on ? ink : page;
    _m3Check.alpha = 1;
    _m3Check.frame = _knob.bounds;
}
- (void)setOn:(BOOL)on { [self setOn:on animated:NO]; }
- (CGFloat)travelled {
    if (CLDTheme.shared.design == CLDDesignMaterial) return _p;
    return CACurrentMediaTime() - _turned < 0.25 ? (_on ? 0 : 1) : (_on ? 1 : 0);
}
- (void)goOnFrom:(CGFloat)at {
    if (fabs(at - (_on ? 1 : 0)) < 0.02 || !self.window) return;
    if (CLDTheme.shared.design == CLDDesignMaterial) {
        _p = at;
        [self m3GoTo:_on ? 1 : 0 animated:YES];
        return;
    }
    BOOL on = _on;
    _on = !on;
    [self paint];
    [self setOn:on animated:YES];
}
- (void)setOn:(BOOL)on animated:(BOOL)animated {
    BOOL same = _on == on;
    if (!same && animated) _turned = CACurrentMediaTime();
    _on = on;
    CLDDesign d = CLDTheme.shared.design;
    if (d == CLDDesignMaterial) {
        if (_dragging || (same && animated)) return;   // the finger has it, or it is on its way there
        [self m3GoTo:on ? 1 : 0 animated:animated];
        return;
    }
    _p = on ? 1 : 0;
    BOOL reduce = NO /* 2.1.31: Reduce Motion does not change the mod (owner) */;
    if (!animated || reduce) { [self paint]; return; }
    // The track colour cross-fades (layer action), the knob travels.
    [CATransaction begin];
    [CATransaction setAnimationDuration:d == CLDDesignNothing ? 0.22 : 0.3];
    [self paintTrackOnly];
    [CATransaction commit];
    if (d == CLDDesignGlass) {
        [UIView animateWithDuration:0.5 delay:0 usingSpringWithDamping:0.68 initialSpringVelocity:0.6
                            options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                         animations:^{ [self paintKnobOnly]; } completion:nil];
    } else {
        [UIView animateWithDuration:0.22 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionCurveEaseOut
                         animations:^{ [self paintKnobOnly]; } completion:nil];
    }
}
// 23.12 (photo 3909: the navy track was lost on the dark card): in a list the switch is the system's — the accent, deep enough
// for the white knob (3:1) and so for the card too; on a home tile it stays the example's navy
- (UIColor *)lgTrack {
    CLDTheme *t = CLDTheme.shared;
    if (!_listed) return self.on ? [CLDTheme colorFromHex:0x132040] : [UIColor colorWithWhite:0.55 alpha:0.32];
    if (!self.on) return [UIColor colorWithRed:0.471 green:0.471 blue:0.502 alpha:t.glassLight ? 0.30 : 0.42];
    return [CLDTheme readable:t.menuAccent on:UIColor.whiteColor min:3.0];
}
- (void)setListed:(BOOL)listed { _listed = listed; [self setNeedsLayout]; }
- (void)paintTrackOnly {
    CLDTheme *t = CLDTheme.shared;
    if (t.design == CLDDesignGlass) {
        _track.fillColor = [self lgTrack].CGColor;
        _track.strokeColor = [UIColor colorWithWhite:1 alpha:_listed ? 0 : self.on ? 0.18 : 0.30].CGColor;
    } else {
        UIColor *ink = t.textPrimary, *page = t.bg;
        _track.fillColor = (self.on ? ink : page).CGColor;
        _track.strokeColor = (self.on ? page : ink).CGColor;
    }
}
- (void)paintKnobOnly {
    CLDTheme *t = CLDTheme.shared;
    CGRect kr = [self knobRectOn:self.on];
    _knob.bounds = CGRectMake(0, 0, kr.size.width, kr.size.height);
    _knob.center = CGPointMake(CGRectGetMidX(kr), CGRectGetMidY(kr));
    _knob.layer.cornerRadius = kr.size.height / 2;
    if (t.design == CLDDesignNothing) [self ntKnob];
    else _knob.backgroundColor = [UIColor colorWithWhite:1 alpha:_pressed ? 0.72 : 0.97];
    _knobRim.frame = _knob.bounds;
    _knobRim.cornerRadius = kr.size.height / 2;
}

// Held: the glass knob grows and goes clearer (Apple's «lifted» glass); Nothing: a small, exact press.
- (void)setPressedLook:(BOOL)p {
    if (_pressed == p) return;
    _pressed = p;
    CLDDesign d = CLDTheme.shared.design;
    if (NO /* 2.1.31: Reduce Motion does not change the mod (owner) */) return;
    if (d == CLDDesignMaterial) [self m3Hold:p];
    else if (d == CLDDesignGlass) {
        [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.7 initialSpringVelocity:0.4
                            options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                         animations:^{
            [self paintKnobOnly];
            self->_knob.transform = p ? CGAffineTransformMakeScale(1.12, 1.12) : CGAffineTransformIdentity;
        } completion:nil];
    } else {
        [UIView animateWithDuration:0.12 delay:0 options:UIViewAnimationOptionBeginFromCurrentState
                         animations:^{ self->_knob.transform = p ? CGAffineTransformMakeScale(0.82, 0.82) : CGAffineTransformIdentity; } completion:nil];
    }
}
- (void)lean:(BOOL)held { if (!_dragging) [self setPressedLook:held]; }
- (BOOL)beginTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    [self setPressedLook:YES];
    return [super beginTrackingWithTouch:touch withEvent:event];
}
- (void)endTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    [super endTrackingWithTouch:touch withEvent:event];
    [self setPressedLook:NO];
}
- (void)cancelTrackingWithEvent:(UIEvent *)event {
    [super cancelTrackingWithEvent:event];
    [self setPressedLook:NO];
}

- (void)tapped {
    if (_dragging) return;
    [self setOn:!self.on animated:YES];
    [self sendActionsForControlEvents:UIControlEventValueChanged];
}
@end

@implementation CLDSwitch
- (CGSize)whole {
    CLDDesign d = CLDTheme.shared.design;
    return d == CLDDesignGlass ? CGSizeMake(63, 28) : d == CLDDesignNothing ? CGSizeMake(52, 30) : CGSizeMake(52, 32);
}
- (instancetype)initWithFrame:(CGRect)f {
    if (!(self = [super initWithFrame:f])) return nil;
    if (CGRectIsEmpty(f)) self.frame = (CGRect){ CGPointZero, self.whole };
    for (NSNumber *a in @[@(UILayoutConstraintAxisHorizontal), @(UILayoutConstraintAxisVertical)]) {
        [self setContentHuggingPriority:UILayoutPriorityRequired forAxis:a.integerValue];
        [self setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:a.integerValue];
    }
    return self;
}
- (CGSize)intrinsicContentSize { return self.whole; }
- (CGSize)sizeThatFits:(__unused CGSize)s { return self.whole; }
- (void)setEnabled:(BOOL)e { [super setEnabled:e]; self.alpha = e ? 1 : 0.4; }
@end

@implementation CLDMiniPreview
+ (instancetype)previewWithDraw:(void (^)(CGContextRef, CGRect))draw {
    CLDMiniPreview *p = [[CLDMiniPreview alloc] initWithFrame:CGRectMake(0, 0, 44, 26)];
    p.draw = draw;
    p.opaque = NO;
    p.backgroundColor = UIColor.clearColor;
    p.userInteractionEnabled = NO;
    p.contentMode = UIViewContentModeRedraw;
    return p;
}
- (void)drawRect:(CGRect)rect {
    if (self.draw) self.draw(UIGraphicsGetCurrentContext(), self.bounds);
}
@end

// 2.1.24: a tile with its own top and bottom corners (one path, so the corners can move between two shapes)
static UIBezierPath *CLDTilePath(CGRect r, CGFloat top, CGFloat bottom) {
    CGFloat lim = r.size.height / 2;
    top = MAX(0, MIN(top, lim)); bottom = MAX(0, MIN(bottom, lim));
    CGFloat x0 = CGRectGetMinX(r), x1 = CGRectGetMaxX(r), y0 = CGRectGetMinY(r), y1 = CGRectGetMaxY(r);
    UIBezierPath *p = [UIBezierPath bezierPath];
    [p moveToPoint:CGPointMake(x0 + top, y0)];
    [p addLineToPoint:CGPointMake(x1 - top, y0)];
    [p addArcWithCenter:CGPointMake(x1 - top, y0 + top) radius:top startAngle:-M_PI_2 endAngle:0 clockwise:YES];
    [p addLineToPoint:CGPointMake(x1, y1 - bottom)];
    [p addArcWithCenter:CGPointMake(x1 - bottom, y1 - bottom) radius:bottom startAngle:0 endAngle:M_PI_2 clockwise:YES];
    [p addLineToPoint:CGPointMake(x0 + bottom, y1)];
    [p addArcWithCenter:CGPointMake(x0 + bottom, y1 - bottom) radius:bottom startAngle:M_PI_2 endAngle:M_PI clockwise:YES];
    [p addLineToPoint:CGPointMake(x0, y0 + top)];
    [p addArcWithCenter:CGPointMake(x0 + top, y0 + top) radius:top startAngle:M_PI endAngle:M_PI * 1.5 clockwise:YES];
    [p closePath];
    return p;
}
// 19.12 (owner, Saved 331599–331601: «скругления при зажатии»): a held tile draws in a little from the sides and rounds every
// corner, as the reference's rows; on release it springs back to its place in the group.
static UIBezierPath *CLDHeldPath(CGRect b) {
    CGRect r = CGRectInset(b, 6, 0);
    CGFloat R = MIN(24, r.size.height / 2);
    return CLDTilePath(r, R, R);
}
static UIColor *CLDMixColor(UIColor *a, UIColor *b, CGFloat t) {
    CGFloat r1 = 0, g1 = 0, b1 = 0, a1 = 1, r2 = 0, g2 = 0, b2 = 0, a2 = 1;
    [a getRed:&r1 green:&g1 blue:&b1 alpha:&a1]; [b getRed:&r2 green:&g2 blue:&b2 alpha:&a2];
    return [UIColor colorWithRed:r1 + (r2 - r1) * t green:g1 + (g2 - g1) * t blue:b1 + (b2 - b1) * t alpha:a1 + (a2 - a1) * t];
}

@implementation CLDRowView {
    NSMutableArray<NSArray *> *_needs;   // {key, block or null}
    CGFloat _offs[3], _off;      // how far each of them, and the row, stands back (0 … 1)
    CLDRowTrailing _trailing;
    NSString *_titleWords, *_subWords;
    BOOL _built, _onState;
    CLDSparkChip *_chip;
    CAShapeLayer *_tile;
    BOOL _held;
    CGFloat _cornerTop, _cornerBottom;   // 23.12: Material 3 — the corners drawn now (they move while the row is held)
    BOOL _cornersMoving;
    CALayer *_ripple;            // 19.12: the wave from the finger, kept inside the tile's shape
    CGPoint _touchAt;
    UILabel *_title, *_subtitle, *_valueLabel;
    UIFont *_titleFont;          // the name's font before it was fitted
    UIView *_markDot;
    CLDSealToggle *_toggle;
    UIImageView *_chevron, *_pictureView, *_faceView;
    UIImageView *_disc;
    UIView *_split;
    UIView *_separator;
    UIView *_highlight;
    UIButton *_info;
}

// 22.12 (owner: «ускорь отклик кнопок», «понизить потребление оперативки»): the menu writes down every row of every section on
// each opening and shows one section of them. A row keeps its words and its state only; its views are made the first time it
// is put into a list or measured.
- (instancetype)initWithSymbol:(NSString *)symbol
                         title:(NSString *)title
                      subtitle:(NSString *)subtitle
                      trailing:(CLDRowTrailing)trailing {
    if ((self = [super initWithFrame:CGRectZero])) {
        _trailing = trailing;
        _symbolName = [symbol copy];
        // 0.85: text written for Material 3 names the design system chosen now.
        _titleWords = [[CLDTheme styled:title] copy];
        _subWords = [[CLDTheme styled:subtitle] copy];
    }
    return self;
}
- (void)willMoveToSuperview:(UIView *)v {
    [super willMoveToSuperview:v];
    if (v) [self build];
}
- (void)build {
    if (_built) return;
    _built = YES;
    _highlight = [[UIView alloc] init];
    _highlight.alpha = 0;
    _highlight.userInteractionEnabled = NO;
    [self addSubview:_highlight];
    if (_symbolName.length) {
        _chip = [[CLDSparkChip alloc] initWithSymbol:_symbolName soft:NO];
        [self addSubview:_chip];
    }
    _tile = [CAShapeLayer layer];
    _tile.hidden = YES;
    [self.layer insertSublayer:_tile atIndex:0];
    _title = [UILabel new]; _title.text = _titleWords;
    [self addSubview:_title];
    if (_subWords.length || _subtitleOverride.length) {
        _subtitle = [UILabel new];
        _subtitle.text = _subtitleOverride.length ? _subtitleOverride : _subWords;
        [self addSubview:_subtitle];
    }
    if (_trailing == CLDTrailingToggle) {
        _toggle = [CLDSealToggle new];
        _toggle.listed = YES;
        [_toggle setOn:_onState animated:NO];
        [_toggle addTarget:self action:@selector(toggleChanged) forControlEvents:UIControlEventValueChanged];
        [self addSubview:_toggle];
    }
    if (_trailing == CLDTrailingValueChevron || _trailing == CLDTrailingValue) {
        _valueLabel = [UILabel new];
        _valueLabel.text = _value;
        _valueLabel.textAlignment = NSTextAlignmentRight;
        [self addSubview:_valueLabel];
    }
    if (_picture) {
        _pictureView = [[UIImageView alloc] initWithImage:_picture];
        _pictureView.contentMode = UIViewContentModeScaleAspectFit;
        [self addSubview:_pictureView];
        _chip.hidden = YES;
    }
    if (_trailing == CLDTrailingChevron || _trailing == CLDTrailingValueChevron || _trailing == CLDTrailingCheck) {
        _chevron = [UIImageView new];
        _chevron.contentMode = UIViewContentModeScaleAspectFit;
        [self addSubview:_chevron];
    }
    _separator = [[UIView alloc] init];
    _separator.hidden = !_showSeparator;
    [self addSubview:_separator];
    // 2.1.48 (owner: «в меню мода вместо зажатия для просмотра полного описания функций всегда есть кнопочка с i»): every
    // row with words about it (a subtitle or a longer description) has its (i)
    if (_subWords.length || (_detail.length && _titleWords.length)) [self cldEnsureInfo];
    if (_disclosure) [self makeDisc];
    if (_opensPage && _toggle) [self makeSplit];
    if (_below) [self addSubview:_below];
    for (NSUInteger i = 0; i < _needs.count; i++) [self tie:i];
    [self addTarget:self action:@selector(touchDown) forControlEvents:UIControlEventTouchDown];
    [self addTarget:self action:@selector(touchUp)   forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    [self addTarget:self action:@selector(fire)      forControlEvents:UIControlEventTouchUpInside];
    [self applyTheme];
}

- (BOOL)dependent { return _needs.count > 0; }
- (void)needs:(NSString *)key { [self needs:key when:nil]; }
- (void)needs:(NSString *)key when:(BOOL (^)(void))on {
    if (!key.length || _needs.count >= sizeof(_offs) / sizeof(_offs[0])) return;
    for (NSArray *n in _needs) if ([n[0] isEqual:key]) return;
    if (!_needs) _needs = [NSMutableArray array];
    [_needs addObject:@[[key copy], on ? (id)[on copy] : NSNull.null]];
    if (_built) [self tie:_needs.count - 1];
}
- (void)tie:(NSUInteger)i {
    id on = _needs[i][1];
    __weak CLDRowView *ws = self;
    // one key per row here: the same key of two rows is one number, a row with two keys has two
    [CLDNeeds tie:self to:_needs[i][0] when:on == NSNull.null ? nil : on step:^(CGFloat off) {
        CLDRowView *me = ws;
        if (!me) return;
        me->_offs[i] = off;
        me->_off = MAX(me->_offs[0], MAX(me->_offs[1], me->_offs[2]));
        [me standBack];
    }];
}
- (UIColor *)fillNow { return _off > 0 && _tileFill ? CLDMixColor(_tileFill, CLDTheme.shared.bg, 0.62 * _off) : _tileFill; }
- (void)standBack {
    CGFloat ink = 1 - (1 - CLDOffInk) * _off;
    for (UIView *v in self.subviews) if (v != _highlight && v != _separator) v.alpha = ink;
    if (_tile.hidden || _held || !_tileFill) return;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _tile.fillColor = [self fillNow].CGColor;
    [CATransaction commit];
}

- (void)cldEnsureInfo {
    if (_info || !_built) return;
    _info = [UIButton buttonWithType:UIButtonTypeSystem];
    _info.accessibilityLabel = _detail.length ? _detail : _subWords;
    [_info addTarget:self action:@selector(infoTapped) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:_info];
    [self themeInfo];
    [self setNeedsLayout];
}
- (void)setDetail:(NSString *)detail {
    _detail = [detail copy];
    if (_detail.length && _titleWords.length) [self cldEnsureInfo];
    if (_info && _detail.length) _info.accessibilityLabel = _detail;
}
- (void)setOnInfo:(void (^)(void))onInfo {
    _onInfo = [onInfo copy];
    if (_onInfo && _titleWords.length && (_subWords.length || _detail.length)) [self cldEnsureInfo];
}
- (void)setFace:(UIImage *)face {
    _face = face;
    if (face && !_faceView) {
        _faceView = [UIImageView new];
        _faceView.contentMode = UIViewContentModeScaleAspectFill;
        _faceView.clipsToBounds = YES;
        _faceView.layer.cornerRadius = 12;
        [self addSubview:_faceView];
    }
    _faceView.image = face;
    _faceView.hidden = !face;
    [self setNeedsLayout];
}
// a person's row: the name of the row stays whole, the nick takes what is left (its picture 24, 3 before it, 8 after the words)
- (CGFloat)faceValueWidthIn:(CGFloat)room {
    CGFloat words = ceil([_valueLabel sizeThatFits:CGSizeMake(CGFLOAT_MAX, 24)].width), name = [self nameWide];
    return MIN(words, MAX(56, room - name - 24 - 3 - 8));
}
- (void)setMark:(UIColor *)mark {
    _mark = mark;
    if (mark && !_markDot) {
        _markDot = [UIView new];
        _markDot.userInteractionEnabled = NO;
        _markDot.layer.name = @"cld.mark";
        _markDot.layer.cornerRadius = 11;
        [self addSubview:_markDot];
    }
    _markDot.hidden = !mark;
    _markDot.backgroundColor = mark;
    [self setNeedsLayout];
}
- (void)setValue:(NSString *)value { _value = [value copy]; _valueLabel.text = value; }
// 22.12 (owner: «не делай странные предпросмотры по всему интерфейсу»; the reference's rows carry no pictures): a row shows
// its name, value and switch only — a picture handed to it is not drawn.
- (void)setPreview:(UIView *)preview {
    [_preview removeFromSuperview];
    _preview = nil;
    [self setNeedsLayout];
}
- (void)infoTapped {
    CLDHapticSelect();
    if (self.onInfo) { self.onInfo(); return; }
    // 2.1.24: what the function does, in the same window as the badges' (the reference's (i))
    [CLDInfoCard showWithIcon:nil tint:nil title:_titleWords body:_detail.length ? _detail : _subWords details:@[]];
}
// 21.12 (References/Glass Frames 1–13): Liquid Glass lays its rows out as the designer's Material 3 tiles, in glass
// 22.12 (Nothing mockups: every row a tile of its own, a white round icon, a bold name): Nothing lays its rows out the same way
static BOOL CLDMd(void) { return CLDTheme.shared.design == CLDDesignMaterial; }   // 23.12: Material 3 alone — the design package's row
static BOOL CLDLg(void) { return CLDTheme.shared.design == CLDDesignGlass; }        // 23.12: Liquid Glass — a row of a SwiftUI-like list
static BOOL CLDM3(void) { CLDDesign d = CLDTheme.shared.design; return d == CLDDesignMaterial || d == CLDDesignGlass || d == CLDDesignNothing; }
// ON + a subtitle: the subtitle folds into ⓘ. Material 3 (2.1.24): a switch's words always live behind its (i).
// 22.12 (owner: «посмотри дизайн маргита, его кнопок, переключателей»; the reference 2.5.2 rows): a switch row is its name,
// an (i) and the switch — the words about it live behind the (i), on or off, in every design.
- (BOOL)folded { return _info && _toggle && !_subtitleOverride.length; }   // a live status line stays in sight   // 15.12: Material 3 shows the words under the name   // only a switch's words fold into its (i)
- (void)setTileFill:(UIColor *)f { _tileFill = f; [self setNeedsLayout]; }
- (void)setDisclosure:(BOOL)d {
    _disclosure = d;
    if (d && _built) [self makeDisc];
    _disc.hidden = !d;
    [self setNeedsLayout];
}
- (void)setOpensPage:(BOOL)o {
    _opensPage = o;
    if (o && _built && _toggle) [self makeSplit];
    _split.hidden = !o;
    [self setNeedsLayout];
}
- (void)makeSplit {
    if (_split) return;
    _split = [UIView new];
    _split.userInteractionEnabled = NO;
    _split.backgroundColor = [CLDTheme.shared.textMuted colorWithAlphaComponent:0.35];
    _split.layer.cornerRadius = 0.5;
    [self addSubview:_split];
}
- (void)makeDisc {
    if (_disc) return;
    _disc = [[UIImageView alloc] initWithImage:[UIImage cld_symbol:@"chevron.down" size:15 weight:UIImageSymbolWeightMedium]];
    _disc.contentMode = UIViewContentModeCenter;
    _disc.tintColor = CLDTheme.shared.design == CLDDesignNothing ? CLDTheme.shared.textPrimary : CLDTheme.shared.textMuted;
    if (_expanded) _disc.transform = CGAffineTransformMakeRotation(M_PI);
    [self addSubview:_disc];
}
// 16.12 (owner: «физику и вид того как раскрываются настройки как в эталоне сделай, из сурсов прямо»): the reference's
// arrow — a thin chevron in the muted colour, no plate; it turns half a circle as the row opens.
- (void)setExpanded:(BOOL)e {
    BOOL was = _expanded;
    _expanded = e;
    CGAffineTransform up = CGAffineTransformMakeRotation(M_PI);
    if (was == e || !self.window) { _disc.transform = e ? up : CGAffineTransformIdentity; return; }
    __weak UIImageView *d = _disc;
    CLDSpringTo(self, @"turn", CLDSpringDefault, fabs([[_disc.layer valueForKeyPath:@"transform.rotation.z"] doubleValue]), e ? M_PI : 0,
                ^(CGFloat a) { d.transform = CGAffineTransformMakeRotation(a); }, nil);
}
- (void)setPlace:(NSString *)place { _place = [place copy]; self.subtitleOverride = place; }
- (void)setSubtitleOverride:(NSString *)text {
    _subtitleOverride = [text copy];
    if (!_built || (!_subtitle && !text.length)) return;
    if (!_subtitle) { _subtitle = [UILabel new]; [self addSubview:_subtitle]; [self applyTheme]; }
    [UIView transitionWithView:_subtitle duration:0.2 options:UIViewAnimationOptionTransitionCrossDissolve
                    animations:^{ self->_subtitle.text = text.length ? text : self->_subWords; } completion:nil];
    [self setNeedsLayout];
}
- (void)setBelow:(UIView *)below {
    [_below removeFromSuperview];
    _below = below;
    if (below && _built) [self addSubview:below];
    [self setNeedsLayout];
}
- (CGFloat)preferredHeight {
    [self build];
    CLDTheme *t = CLDTheme.shared;
    CGFloat bh = _below.bounds.size.height > 1 ? _below.bounds.size.height : 40;
    if (_below && !_titleWords.length && !_symbolName.length) return bh + 24;   // 2.1.26: a preview tile — the picture only
    if (!CLDM3()) return t.rowHeight + (_below ? bh + 14 : 0);
    CGFloat line = [self m3LineHeight];
    if (_below) return line + bh + 14;
    return line;
}
// 16.12: the height of the line with the name, from the words it has at the width the list gives it (16 pt at each side
// of the page). 20.12 (owner, Saved 332788 / 332786: «текст выходит за рамки», «в меню мода не выходил текст за рамки
// никуда»): the height is measured with the labels themselves at the width -layoutM3 gives them — it used to take a font of
// its own and a width without the (i) and the value, so a long name and its words came out taller than the card.
- (BOOL)needsInfo { return self.onInfo || [self folded] || (_detail.length && ![_detail isEqualToString:_subtitle.text ?: @""]); }
- (CGFloat)m3TextWidthIn:(CGFloat)W {
    BOOL lg = CLDLg();
    CGFloat textX = _symbolName.length ? (lg ? 60 : 16 + 40 + 20) : 16, rightX = W - 16;   // 21.12: as layoutM3
    if (_toggle) rightX -= lg ? 63 + 2 : 52 + 4;
    if (_split && !_split.hidden) rightX -= 21;
    if (_disc && !_disc.hidden) rightX -= 30;
    if (_chevron) rightX -= _trailing == CLDTrailingCheck ? 34 : 20;
    if (_info && [self needsInfo]) rightX -= 40 + 4;
    if (_preview) { CGFloat pw = _preview.bounds.size.width < 1 ? 44 : _preview.bounds.size.width; rightX -= pw + 8; }
    if (_face && _valueLabel.text.length) rightX -= [self faceValueWidthIn:rightX - textX] + 24 + 3 + 8;
    else if (_valueLabel.text.length) {
        CGFloat vw = MIN(ceil([_valueLabel sizeThatFits:CGSizeMake(W / 2, 24)].width) + 18, MAX(48, (rightX - textX) * 0.55));
        rightX -= vw + 8;
    }
    if (_mark) rightX -= 22;
    return MAX(20, rightX - textX);
}
- (CGFloat)nameWide { return _titleFont && _title.text.length ? ceil([_title.text sizeWithAttributes:@{ NSFontAttributeName: _titleFont }].width) : 0; }
// 25.12 (Saved 338630, with the text at 120 %: «Против / укачивания», «Камера 60/120 / к/с»): a name that misses its line by a
// little is set up to an eighth smaller and stays on it; a longer one takes two lines at its full size.
- (void)fitNameIn:(CGFloat)w {
    if (!_titleFont || !CLDM3()) return;
    CGFloat wide = [self nameWide];
    UIFont *f = wide > w && wide * 0.875 <= w ? [CLDTheme font:_titleFont times:(w - 0.5) / wide] : _titleFont;
    if (![_title.font isEqual:f]) _title.font = f;
}
// The name keeps at most two lines (whatever its font's line is).
- (CGFloat)m3TitleCap { return MAX(44, ceil(_title.font.lineHeight * 2) + 2); }
- (CGFloat)m3LineHeight {
    CGFloat W = self.bounds.size.width > 100 ? self.bounds.size.width : UIScreen.mainScreen.bounds.size.width - 32;
    CGFloat textW = [self m3TextWidthIn:W];
    [self fitNameIn:textW];
    _title.numberOfLines = 2;
    _subtitle.numberOfLines = 0;
    CGFloat th = _title.text.length ? MIN([self m3TitleCap], ceil([_title sizeThatFits:CGSizeMake(textW, CGFLOAT_MAX)].height)) : 0;
    CGFloat sh = 0;
    if (_subtitle.superview && ![self folded] && _subtitle.text.length)
        sh = 2 + ceil([_subtitle sizeThatFits:CGSizeMake(textW, CGFLOAT_MAX)].height);
    // 21.12 (the reference: 56 a plain row, 60 with the icon area, 72 with words under the name; 10 above and under the text)
    BOOL icon = _symbolName.length > 0;
    CGFloat base = CLDLg() ? (sh > 0 ? 62 : 52)   // 23.12: a SwiftUI list's row
                          : sh > 0 ? 72 : icon ? 60 : 56;
    return MAX(base, ceil(th + sh + (CLDLg() ? 22 : 20)));
}
- (CLDRowTrailing)trailingKind { return _trailing; }
- (BOOL)isOn { return _toggle ? _toggle.isOn : _onState; }
- (NSString *)titleText { return _titleWords; }
- (NSString *)subtitleText { return _subtitle && !_place.length ? _subtitle.text : _subWords; }
- (void)setOn:(BOOL)on { _onState = on; [_toggle setOn:on animated:NO]; [self setNeedsLayout]; }
- (void)setShowSeparator:(BOOL)show { _showSeparator = show; _separator.hidden = !show; if (CLDLg()) [self setNeedsLayout]; }

- (void)toggleChanged {
    CLDHapticSelect();
    if (_info) {
        [self setNeedsLayout];
        if (CLDMd()) CLDSpringRun(CLDSpringDefault, ^{ [self layoutIfNeeded]; }, nil);
        else [UIView animateWithDuration:0.42 delay:0 usingSpringWithDamping:0.82 initialSpringVelocity:0.4
                            options:UIViewAnimationOptionBeginFromCurrentState animations:^{ [self layoutIfNeeded]; } completion:nil];
    }
    if (self.onToggle) self.onToggle(_toggle.isOn);
}
- (BOOL)still { return !_toggle && !self.onTap; }   // 23.12: a slider's row, nothing to press
- (void)fire {
    if ([self still]) return;
    CLDHapticLight();
    if (_toggle && !self.onTap) { [_toggle setOn:!_toggle.isOn animated:YES]; [self toggleChanged]; return; }
    if (self.onTap) self.onTap();
}

// Press (0.85): Material — a soft highlight; Liquid Glass — the row also gives a little under the finger
// and springs back; Nothing — an exact, quick dip. The row's frame stays: only a transform.
// 24.12: the corners go to 16 and the tile gives to 0.985 on Material's fast spatial spring, back the same way from wherever
// the finger left them
- (void)mdHold:(BOOL)held {
    if (held) [self rippleFrom:_touchAt]; else [self rippleAway];
    CGFloat t1 = held ? 16 : _tileTop, b1 = held ? 16 : _tileBottom;
    __weak CLDRowView *ws = self;
    _cornersMoving = YES;
    CLDSpringTo(self, @"cornerTop", CLDSpringFast, _cornerTop, t1, ^(CGFloat r) { CLDRowView *me = ws; if (me) { me->_cornerTop = MAX(0, r); [me mdTile]; } }, nil);
    CLDSpringTo(self, @"cornerBottom", CLDSpringFast, _cornerBottom, b1, ^(CGFloat r) { CLDRowView *me = ws; if (me) { me->_cornerBottom = MAX(0, r); [me mdTile]; } },
                ^{ CLDRowView *me = ws; if (me) me->_cornersMoving = held; });
    CLDSpringTo(self, @"press", CLDSpringFast, sqrt(fabs(self.transform.a * self.transform.d)), held ? 0.985 : 1,
                ^(CGFloat s) { ws.transform = fabs(s - 1) < 1e-4 ? CGAffineTransformIdentity : CGAffineTransformMakeScale(s, s); }, nil);
}
- (void)cornersFrom:(CLDRowView *)old {
    if (old == self || !CLDMd() || !_tileFill || !old->_tileFill) return;
    CGFloat t0 = old->_cornerTop, b0 = old->_cornerBottom;
    if (fabs(t0 - _tileTop) < 0.5 && fabs(b0 - _tileBottom) < 0.5) return;
    __weak CLDRowView *ws = self;
    _cornersMoving = YES;
    CLDSpringTo(self, @"cornerTop", CLDSpringDefault, t0, _tileTop, ^(CGFloat r) { CLDRowView *me = ws; if (me) { me->_cornerTop = MAX(0, r); [me mdTile]; } }, nil);
    CLDSpringTo(self, @"cornerBottom", CLDSpringDefault, b0, _tileBottom, ^(CGFloat r) { CLDRowView *me = ws; if (me) { me->_cornerBottom = MAX(0, r); [me mdTile]; } },
                ^{ CLDRowView *me = ws; if (me) me->_cornersMoving = NO; });
}
- (void)mdTile {
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _tile.frame = self.bounds;
    UIBezierPath *p = CLDTilePath(self.bounds, _cornerTop, _cornerBottom);
    _tile.path = p.CGPath;
    _tile.fillColor = [self fillNow].CGColor;
    ((CAShapeLayer *)_ripple.mask).path = p.CGPath;
    [CATransaction commit];
}
- (void)holdTile:(BOOL)held {
    if (_tile.hidden || _held == held) return;
    _held = held;
    if (CLDMd()) { [self mdHold:held]; return; }
    CGPathRef to = (held ? CLDHeldPath(self.bounds) : CLDTilePath(self.bounds, _tileTop, _tileBottom)).CGPath;
    if (held) [self rippleFrom:_touchAt]; else [self rippleAway];
    UIColor *fill = held ? CLDMixColor([self fillNow], CLDTheme.shared.textPrimary, 0.08) : [self fillNow];
    if (NO /* 2.1.31: Reduce Motion does not change the mod (owner) */) { _tile.path = to; _tile.fillColor = fill.CGColor; return; }
    CASpringAnimation *a = [CASpringAnimation animationWithKeyPath:@"path"];
    a.fromValue = (__bridge id)(_tile.presentationLayer.path ?: _tile.path);
    a.toValue = (__bridge id)to;
    a.damping = held ? 14 : 24; a.stiffness = held ? 420 : 380; a.mass = 1;
    a.duration = a.settlingDuration;
    _tile.path = to;
    [_tile addAnimation:a forKey:@"cld.corners"];
    CABasicAnimation *c = [CABasicAnimation animationWithKeyPath:@"fillColor"];
    c.fromValue = (__bridge id)(_tile.presentationLayer.fillColor ?: _tile.fillColor);
    c.toValue = (__bridge id)fill.CGColor;
    c.duration = held ? 0.12 : 0.22;
    _tile.fillColor = fill.CGColor;
    [_tile addAnimation:c forKey:@"cld.fill"];
    // 21.12 (the reference UiMotion.press): the tile gives to 0.985 in 110 ms and comes back in 140, M3 emphasized curve
    UIViewPropertyAnimator *press = [[UIViewPropertyAnimator alloc] initWithDuration:held ? 0.11 : 0.14
                                                                       controlPoint1:CGPointMake(0.2, 0) controlPoint2:CGPointMake(0, 1)
                                                                          animations:^{
        self.transform = held ? CGAffineTransformMakeScale(0.985, 0.985) : CGAffineTransformIdentity;
    }];
    press.userInteractionEnabled = YES;
    [press startAnimation];
}
// 19.12 (owner, Saved 331599, 331614: «волна расходится из точки касания, остаётся внутри контура и плавно исчезает»)
- (BOOL)beginTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    _touchAt = [touch locationInView:self];
    return [super beginTrackingWithTouch:touch withEvent:event];
}
- (void)rippleFrom:(CGPoint)p {
    [_ripple removeFromSuperlayer];
    CGRect b = self.bounds;
    if (b.size.width < 2 || b.size.height < 2) return;
    if (!CGRectContainsPoint(b, p)) p = CGPointMake(CGRectGetMidX(b), CGRectGetMidY(b));
    CALayer *host = [CALayer layer];
    host.frame = b;
    CAShapeLayer *clip = [CAShapeLayer layer];
    clip.frame = b;
    clip.path = CLDMd() ? _tile.path : CLDHeldPath(b).CGPath;
    host.mask = clip;
    CAShapeLayer *dot = [CAShapeLayer layer];
    dot.frame = b;
    dot.fillColor = (CLDMd() ? [CLDTheme.shared.menuAccent colorWithAlphaComponent:0x22 / 255.0] : [CLDTheme.shared.textPrimary colorWithAlphaComponent:0.10]).CGColor;
    CGFloat R = hypot(MAX(p.x, b.size.width - p.x), MAX(p.y, b.size.height - p.y));
    UIBezierPath *from = [UIBezierPath bezierPathWithArcCenter:p radius:4 startAngle:0 endAngle:2 * M_PI clockwise:YES];
    UIBezierPath *to = [UIBezierPath bezierPathWithArcCenter:p radius:R startAngle:0 endAngle:2 * M_PI clockwise:YES];
    dot.path = to.CGPath;
    CABasicAnimation *grow = [CABasicAnimation animationWithKeyPath:@"path"];
    grow.fromValue = (__bridge id)from.CGPath;
    grow.toValue = (__bridge id)to.CGPath;
    grow.duration = 0.45;
    grow.timingFunction = [CAMediaTimingFunction functionWithControlPoints:0.2 :0 :0 :1];   // M3 emphasized decelerate
    [dot addAnimation:grow forKey:@"cld.ripple"];
    [host addSublayer:dot];
    if (_tile.superlayer == self.layer) [self.layer insertSublayer:host above:_tile];
    else [self.layer insertSublayer:host atIndex:0];
    _ripple = host;
}
- (void)rippleAway {
    CALayer *r = _ripple;
    _ripple = nil;
    if (!r) return;
    [CATransaction begin];
    [CATransaction setCompletionBlock:^{ [r removeFromSuperlayer]; }];
    CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
    fade.fromValue = @(r.presentationLayer ? r.presentationLayer.opacity : 1);
    fade.toValue = @0;
    fade.duration = 0.3;
    r.opacity = 0;
    [r addAnimation:fade forKey:@"cld.fade"];
    [CATransaction commit];
}
// 23.12: a list's row lights up from edge to edge, round only where the card is (tileTop / tileBottom: its corners)
- (void)shapeHighlight {
    CGFloat R = MAX(_tileTop, _tileBottom);
    CACornerMask m = 0;
    if (_tileTop > 1) m |= kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;
    if (_tileBottom > 1 && !_below) m |= kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _highlight.layer.maskedCorners = m;
    _highlight.layer.cornerRadius = m ? R : 0;
    [CATransaction commit];
}
- (void)touchDown {
    if ([self still]) return;
    CLDHapticReady();
    if (_toggle && !self.onTap) [_toggle lean:YES];
    CLDDesign d = CLDTheme.shared.design;
    BOOL reduce = NO /* 2.1.31: Reduce Motion does not change the mod (owner) */;
    if (!_tile.hidden) { [self holdTile:YES]; return; }
    if (CLDLg()) [self shapeHighlight];
    [UIView animateWithDuration:d == CLDDesignNothing ? 0.08 : 0.12 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{
        self->_highlight.alpha = 1;
        if (!reduce && d == CLDDesignNothing) self.transform = CGAffineTransformMakeScale(0.985, 0.985);   // 23.12: a list's row only darkens
    } completion:nil];
}
- (void)touchUp {
    if (_toggle && !self.onTap) [_toggle lean:NO];
    CLDDesign d = CLDTheme.shared.design;
    if (!_tile.hidden) { [self holdTile:NO]; return; }
    if (d == CLDDesignGlass) {
        [UIView animateWithDuration:0.35 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseOut
                         animations:^{ self->_highlight.alpha = 0; } completion:nil];
        return;
    }
    [UIView animateWithDuration:d == CLDDesignNothing ? 0.16 : 0.2 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:^{ self->_highlight.alpha = 0; self.transform = CGAffineTransformIdentity; } completion:nil];
}

- (void)applyTheme {
    if (!_built) return;
    CLDTheme *t = CLDTheme.shared;
    [_chip applyTheme];
    BOOL m3 = CLDM3();
    _highlight.backgroundColor = t.design == CLDDesignNothing ? [t.textPrimary colorWithAlphaComponent:0.06]
                               : [t veil:t.design == CLDDesignGlass ? 0.10 : 0.06];
    _highlight.layer.cornerRadius = t.design == CLDDesignNothing ? 12 : 0;
    _highlight.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner | kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
    _highlight.layer.cornerCurve = kCACornerCurveContinuous;
    _title.font = [t menuFontOfSize:15 weight:UIFontWeightSemibold];
    _title.textColor = t.textPrimary;
    _subtitle.font = [t menuFontOfSize:12.5 weight:UIFontWeightRegular];
    _subtitle.textColor = t.textMuted;
    _valueLabel.font = [t menuFontOfSize:14 weight:UIFontWeightRegular];
    _valueLabel.textColor = t.textMuted;
    [_toggle setNeedsLayout];
    _chevron.tintColor = t.textMuted;
    _split.backgroundColor = [t.textMuted colorWithAlphaComponent:0.35];
    _separator.backgroundColor = t.design == CLDDesignMaterial ? [t veil:0.06] : t.hairline;
    _title.font = t.design == CLDDesignNothing ? [t menuFontOfSize:15 weight:UIFontWeightMedium] : _title.font;
    if (m3) {   // 15.12 (the designer's menu): a bold name, quiet words under it, the value in an accent pill
        // 21.12 (the reference 2.5.2 M3Type / SettingsActivity.label()/detail()): the name 16 regular, the words under it 14 in
        // the muted colour, a value at the right as plain muted words
        _title.font = [t menuFontOfSize:16 weight:UIFontWeightRegular];
        _subtitle.font = [t menuFontOfSize:14 weight:UIFontWeightRegular];
        _subtitle.numberOfLines = 2;
        _valueLabel.font = [t menuFontOfSize:14 weight:UIFontWeightRegular];
        _valueLabel.backgroundColor = UIColor.clearColor;
        _valueLabel.textColor = t.textMuted;
        _valueLabel.textAlignment = NSTextAlignmentRight;
        _valueLabel.layer.cornerRadius = 0;
        _valueLabel.layer.masksToBounds = NO;
        _valueLabel.adjustsFontSizeToFitWidth = YES;   // 16.12: a long value gets smaller, not cut
        _valueLabel.minimumScaleFactor = 0.7;
        _chevron.tintColor = t.textPrimary;
        _chevron.image = [UIImage cld_symbol:@"chevron.right" size:15 weight:UIImageSymbolWeightBold];
        _disc.backgroundColor = UIColor.clearColor;   // 16.12: the reference's bare chevron
        _disc.tintColor = t.textMuted;
        _disc.image = [UIImage cld_symbol:@"chevron.down" size:15 weight:UIImageSymbolWeightMedium];
        if (t.design == CLDDesignMaterial) {
            _markDot.layer.borderWidth = 1;   // a white or black dot shows on the row as well
            _markDot.layer.borderColor = [t role:CLDRoleOutline].CGColor;
            _chevron.tintColor = t.textMuted;
            _chevron.image = [UIImage cld_symbol:@"chevron.right" size:15 weight:UIImageSymbolWeightMedium];
            self.accessibilityHint = _detail.length ? _detail : (_toggle ? _subWords : nil);
        }
        if (t.design == CLDDesignGlass) {   // 23.12: SwiftUI's List — body, footnote, a secondary value, a small quiet chevron
            _title.font = [t menuFontOfSize:17 weight:UIFontWeightRegular];
            _subtitle.font = [t menuFontOfSize:13 weight:UIFontWeightRegular];
            _valueLabel.font = [t menuFontOfSize:16 weight:UIFontWeightRegular];
            _subtitle.textColor = _valueLabel.textColor = [CLDTheme readable:t.textMuted on:t.listFill min:4.5];
            _chevron.image = [UIImage cld_symbol:@"chevron.right" size:13 weight:UIImageSymbolWeightSemibold];
            _chevron.tintColor = [t.textMuted colorWithAlphaComponent:t.glassLight ? 0.75 : 0.5];
            _disc.image = [UIImage cld_symbol:@"chevron.down" size:14 weight:UIImageSymbolWeightSemibold];
            _disc.tintColor = t.listTint;
            _split.backgroundColor = _separator.backgroundColor = t.listLine;
        }
        if (t.design == CLDDesignNothing) {   // 22.12 (mockups «приватность», «лента и видео»): a bold name, white marks
            _title.font = [t menuFontOfSize:16.5 weight:UIFontWeightBold];
            _subtitle.font = [t menuFontOfSize:13 weight:UIFontWeightRegular];
            _valueLabel.font = [UIFont monospacedSystemFontOfSize:14 weight:UIFontWeightMedium];
            _valueLabel.textColor = t.textPrimary;
            _chevron.tintColor = t.textPrimary;
            _disc.tintColor = t.textPrimary;
        }
    }
    _titleFont = _title.font;   // as the label wears it: the app-wide font may have made it bigger
    if (_trailing == CLDTrailingCheck) {
        _chevron.image = [UIImage cld_glyph:@"checkmark" box:24];
        _chevron.tintColor = [t role:CLDRolePrimary];
        _chevron.isAccessibilityElement = YES;
        _chevron.accessibilityLabel = CLDL(@"Выбрано");
    }
    [self themeInfo];
    [_toggle setNeedsLayout];
    [self setNeedsLayout];
}
- (void)themeInfo {
    if (!_info) return;
    CLDTheme *t = CLDTheme.shared;
    if (t.design == CLDDesignGlass) {   // 23.12: the detail button of a system list
        [_info setImage:[UIImage cld_symbol:@"info.circle" size:20 weight:UIImageSymbolWeightRegular] forState:UIControlStateNormal];
        _info.tintColor = t.listTint;
        return;
    }
    [_info setImage:[UIImage cld_symbol:@"info.circle.fill" size:20 weight:UIImageSymbolWeightRegular] forState:UIControlStateNormal];
    _info.tintColor = t.design == CLDDesignNothing ? t.textPrimary : [t.textMuted colorWithAlphaComponent:0.9];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (!_built) return;
    CLDTheme *t = CLDTheme.shared;
    BOOL tiled = _tileFill && CLDM3();
    _tile.hidden = !tiled;
    if (tiled && CLDMd()) {
        if (!_cornersMoving) { _cornerTop = _tileTop; _cornerBottom = _tileBottom; }
        [_tile removeAnimationForKey:@"cld.corners"];
        [self mdTile];
    } else if (tiled) {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        _tile.frame = self.bounds;
        // 23.12 (owner, Saved 336508: «когда разворачиваешь что-то, странно всё очень», his video: the ground and the rows
        // move apart): the press's own animation of the corners kept the shape of the old height, and nothing drew it anew
        // when it ended. A row whose size has changed drops that animation and takes the shape it has now.
        CGRect drawn = _tile.path ? CGPathGetBoundingBox(_tile.path) : CGRectZero;
        if (fabs(drawn.size.height - self.bounds.size.height) > 0.5 || fabs(drawn.size.width - self.bounds.size.width) > 0.5)
            [_tile removeAnimationForKey:@"cld.corners"];
        if (![_tile animationForKey:@"cld.corners"]) _tile.path = (_held ? CLDHeldPath(self.bounds) : CLDTilePath(self.bounds, _tileTop, _tileBottom)).CGPath;
        if (![_tile animationForKey:@"cld.fill"]) _tile.fillColor = (_held ? CLDMixColor([self fillNow], t.textPrimary, 0.08) : [self fillNow]).CGColor;
        [CATransaction commit];
    }
    [self layoutM3];
    if (_needs) [self standBack];
}
// 2.1.24: the reference's list row — 16 pt in, a 24 pt icon, the name at 56 pt, then the (i) and the switch on the right;
// a choice row holds its segments under the name.
- (void)layoutM3 {
    CGFloat W = self.bounds.size.width, H = self.bounds.size.height, pad = 16;
    if (_below && !_titleWords.length && !_symbolName.length) {   // a preview tile
        _chip.hidden = YES; _separator.hidden = YES; _highlight.hidden = YES;
        _below.frame = CGRectMake(pad, 12, W - pad * 2, H - 24);
        return;
    }
    CGFloat top = _below ? [self m3LineHeight] : H;   // the line with the name
    // 2.1.31 (owner: «убери значок в начале функций, по типу у конаты заяц, замени их на разные формы Material 3»): a row
    // starts with a Material 3 Expressive shape of its own (cookie, four-leaf, eight-leaf, burst, sunny — the same one
    // for the same row every time), in the accent's tonal colour, no picture in it.
    // 2.1.127 (supporters' chat 10.12, photos: «почему тогда где-то иконки такого типа?»): a section's row had a bare line
    // icon while every function had a shape, so the shapes looked like icons that failed to load. A section is a shape
    // too now, with its picture inside (a page opens), a function stays a plain shape.
    // 15.12 (the designer's menu): every row starts with its picture in a rounded square of the accent's container tone;
    // a switched-off function's square is grey.
    // 21.12 (the reference 2.5.2 SettingsActivity.row(): 16 in, a 40 pt icon area, the words 20 after it): the icon is the
    // picture alone in the accent, no square under it
    BOOL lg = CLDLg();
    CGFloat chipS = lg ? 30 : 40, chipX = pad;
    if (_chip) {
        if (!_chip.squircle) _chip.squircle = YES;
        if (!_chip.bare) _chip.bare = YES;
        _chip.glyph.hidden = NO;
        BOOL dim = _toggle && !_toggle.isOn;
        if (_chip.dimmed != dim) [_chip setDimmed:dim animated:self.window != nil];
    }
    _highlight.frame = lg ? CGRectMake(0, 0, W, top) : self.bounds;
    _highlight.hidden = !_tile.hidden ? YES : NO;
    _separator.hidden = YES;
    _chip.frame = CGRectMake(chipX, (top - chipS) / 2, chipS, chipS);
    CGFloat textX = _chip ? chipX + chipS + (lg ? 14 : 20) : pad, rightX = W - pad;
    if (lg && _showSeparator) {   // 23.12: a thin line from the words to the card's margin, as in a system list
        CGFloat px = 1.0 / UIScreen.mainScreen.scale;
        _separator.hidden = NO;
        _separator.frame = CGRectMake(textX, 0, W - textX - pad, px);
    }
    // 23.12 (photo 3909: the (i) stuck to the switch): the glass switch is 63 wide, the row kept 52 for it
    CGFloat tw = lg ? 63 : 52;
    if (_toggle) { _toggle.frame = CGRectMake(rightX - tw, (top - 32) / 2, tw, 32); rightX -= tw + (lg ? 2 : 4); }
    if (_split && !_split.hidden) { _split.frame = CGRectMake(rightX - 9, (top - 28) / 2, 1, 28); rightX -= 21; }
    if (_disc && !_disc.hidden) { _disc.bounds = CGRectMake(0, 0, 24, 24); _disc.center = CGPointMake(rightX - 12, top / 2); rightX -= 30; }
    _pictureView.frame = _chip ? _chip.frame : CGRectMake(chipX, (top - chipS) / 2, chipS, chipS);
    if (_chevron && _trailing == CLDTrailingCheck) { _chevron.frame = CGRectMake(rightX - 24, (top - 24) / 2, 24, 24); rightX -= 34; }
    else if (_chevron) { _chevron.frame = CGRectMake(rightX - 10, (top - 16) / 2, 10, 16); rightX -= 20; }   // 2.1.48: the (i) left of it
    // 15.12: the (i) only where there is more to read than the words under the name
    BOOL needInfo = [self needsInfo];
    _info.hidden = !needInfo;
    if (_info && needInfo) {
        _info.transform = CGAffineTransformIdentity;
        _info.alpha = 1;
        _info.frame = CGRectMake(rightX - 40, (top - 40) / 2, 40, 40);   // 21.12 (the reference info(): 40, 4 before the switch)
        rightX -= 40 + 4;
    }
    if (_preview) {
        CGSize ps = _preview.bounds.size;
        if (ps.width < 1) ps = CGSizeMake(44, 26);
        _preview.frame = CGRectMake(rightX - ps.width, (top - ps.height) / 2, ps.width, ps.height);
        rightX -= ps.width + 8;
    }
    if (_face && _valueLabel.text.length) {
        CGFloat vw = [self faceValueWidthIn:rightX - textX];
        _valueLabel.hidden = NO;
        _valueLabel.frame = CGRectMake(rightX - vw, (top - 24) / 2, vw, 24);
        _faceView.frame = CGRectMake(rightX - vw - 3 - 24, (top - 24) / 2, 24, 24);
        rightX -= vw + 24 + 3 + 8;
    } else if (_valueLabel) {
        CGFloat vw = MIN(ceil([_valueLabel sizeThatFits:CGSizeMake(W / 2, 24)].width) + 18, MAX(48, (rightX - textX) * 0.55));
        _valueLabel.hidden = !_valueLabel.text.length;
        _valueLabel.frame = CGRectMake(rightX - vw, (top - 24) / 2, vw, 24);
        rightX -= _valueLabel.hidden ? 0 : vw + 8;
        if (_markDot) {   // the value's words stand at the right of their box: the dot goes 10 before them
            CGFloat words = _valueLabel.hidden ? 0 : MIN(vw, ceil([_valueLabel sizeThatFits:CGSizeMake(vw, 24)].width));
            _markDot.frame = CGRectMake(CGRectGetMaxX(_valueLabel.frame) - words - 10 - 22, (top - 22) / 2, 22, 22);
            rightX = MIN(rightX, CGRectGetMinX(_markDot.frame) - 8);
        }
    }
    CGFloat textW = MAX(20, rightX - textX);
    [self fitNameIn:textW];
    BOOL sub = _subtitle.superview && ![self folded];
    _subtitle.transform = CGAffineTransformIdentity;
    _subtitle.hidden = !sub;
    // 16.12 (owner: «чтобы не обрезалось ничего»): the name takes two lines when it needs them and the words under it as
    // many as they have (preferredHeight gives the row that height)
    _title.numberOfLines = 2;
    _subtitle.numberOfLines = 0;
    if (sub) {
        CGFloat th = MIN(ceil([_title sizeThatFits:CGSizeMake(textW, CGFLOAT_MAX)].height), [self m3TitleCap]);
        CGFloat sh = ceil([_subtitle sizeThatFits:CGSizeMake(textW, CGFLOAT_MAX)].height);
        CGFloat block = th + 2 + sh, y = MAX(8, (top - block) / 2);
        _title.frame = CGRectMake(textX, y, textW, th);
        _subtitle.frame = CGRectMake(textX, y + th + 2, textW, sh);
        _subtitle.alpha = 1;
    } else {
        CGFloat th = MIN(ceil([_title sizeThatFits:CGSizeMake(textW, CGFLOAT_MAX)].height), [self m3TitleCap]);
        _title.frame = CGRectMake(textX, (top - th) / 2, textW, th);
    }
    if (_below) { CGFloat bh = _below.bounds.size.height > 1 ? _below.bounds.size.height : 40; _below.frame = CGRectMake(pad, top, W - pad * 2, bh); }
}
@end

// 2.1.24: Material 3 segmented buttons (the reference's quality / speed choices right in the list).
// 2.1.119 (owner 09.12: «вкладки в меню мода в режиме Liquid Glass сделай тоже как и таббар, но более оптимизированно»; 10.12:
// «делай по таббару»): with Liquid Glass the choice is the glass tab bar in small — a glass capsule (a still fill and the
// bar's 0.75 pt light line: no live blur, a menu has many of these), the bar's resting drop under the chosen part (white
// 34/255 over dark, black 20/255 over light, as round as it is tall), sliding to a tapped part with the bar's 90 ms easing
// and following a finger held on it (40 ms), the names lit as the drop passes them (the bar's «lift»). A display link runs
// only while the drop moves.
@interface CLDSegments (Drop)
- (void)dropTick:(CADisplayLink *)l;
@end
@interface CLDSegDropTicker : NSObject
@property (nonatomic, weak) CLDSegments *owner;
@end
@implementation CLDSegDropTicker
- (void)tick:(CADisplayLink *)l { [self.owner dropTick:l]; }
@end

// One part's ground: four corners and a colour, both able to move (Material 3)
@interface CLDSegCell : UIView {
@public
    CGFloat now[4], from[4], to[4];
    UIColor *fill, *fillFrom, *fillTo;
}
- (void)at:(CGFloat)shape colour:(CGFloat)k;
@end
@implementation CLDSegCell
+ (Class)layerClass { return CAShapeLayer.class; }
- (void)at:(CGFloat)shape colour:(CGFloat)k {
    for (int i = 0; i < 4; i++) now[i] = MAX(0, from[i] + (to[i] - from[i]) * shape);
    fill = k >= 1 || !fillFrom ? fillTo : CLDMixColor(fillFrom, fillTo, k);
    [self draw];
}
- (void)draw {
    CAShapeLayer *l = (CAShapeLayer *)self.layer;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    l.path = CLDFourCorners(self.bounds, now).CGPath;
    l.fillColor = fill.CGColor;
    [CATransaction commit];
}
- (void)layoutSubviews { [super layoutSubviews]; [self draw]; }
@end

@implementation CLDSegments {
    NSArray<NSString *> *_labels;
    NSMutableArray<UILabel *> *_parts;
    NSMutableArray<UIView *> *_lines;
    CAShapeLayer *_outline;
    UIView *_fill;
    // Liquid Glass
    UIView *_shell;
    CAGradientLayer *_rimLine;
    CAShapeLayer *_rimMask;
    UIView *_drop;
    CGFloat _dropX, _dragX;
    BOOL _dragging;
    CADisplayLink *_link;
    CFTimeInterval _tickAt;
    UIColor *_quiet, *_lit;
    NSMutableArray<CLDSegCell *> *_cells;   // Material 3 (22.12, the reference's look card): every part is a button of its own
    BOOL _picked;                        // the finger chose: the change moves
    NSInteger _heldPart, _wasHeld;       // the part under the finger, from 1
    CGFloat _shapedFor, _cellShape, _cellInk;
}
// The chosen part's name with the reference's check before it (16 pt, 5 apart).
- (NSAttributedString *)ticked:(NSString *)name font:(UIFont *)f color:(UIColor *)c {
    NSTextAttachment *a = [NSTextAttachment new];
    a.image = [[UIImage cld_glyph:@"checkmark" box:16] imageWithTintColor:c renderingMode:UIImageRenderingModeAlwaysOriginal];
    a.bounds = CGRectMake(0, (f.capHeight - 16) / 2, 16, 16);
    NSMutableAttributedString *s = [[NSMutableAttributedString alloc] initWithAttributedString:[NSAttributedString attributedStringWithAttachment:a]];
    [s appendAttributedString:[[NSAttributedString alloc] initWithString:[@"\u2006" stringByAppendingString:name]]];
    [s addAttributes:@{ NSFontAttributeName: f, NSForegroundColorAttributeName: c } range:NSMakeRange(0, s.length)];
    return s;
}
- (BOOL)glass { return CLDTheme.shared.design == CLDDesignGlass; }
- (instancetype)initWithLabels:(NSArray<NSString *> *)labels chosen:(NSInteger)chosen {
    if ((self = [super initWithFrame:CGRectZero])) {
        _labels = [labels copy];
        _chosen = chosen;
        _fill = [UIView new];
        _fill.userInteractionEnabled = NO;
        [self addSubview:_fill];
        _parts = [NSMutableArray array];
        _lines = [NSMutableArray array];
        for (NSUInteger i = 0; i < labels.count; i++) {
            UILabel *l = [UILabel new];
            l.textAlignment = NSTextAlignmentCenter;
            l.adjustsFontSizeToFitWidth = YES;
            l.minimumScaleFactor = 0.7;
            [self addSubview:l];
            [_parts addObject:l];
            if (i) { UIView *line = [UIView new]; [self addSubview:line]; [_lines addObject:line]; }
        }
        _outline = [CAShapeLayer layer];
        _outline.fillColor = UIColor.clearColor.CGColor;
        _outline.lineWidth = 1;
        [self.layer addSublayer:_outline];
        _dropX = NAN;
        if (self.glass) {
            _shell = [UIView new];
            _shell.userInteractionEnabled = NO;
            [self insertSubview:_shell atIndex:0];
            _drop = [UIView new];
            _drop.userInteractionEnabled = NO;
            _drop.layer.cornerCurve = kCACornerCurveContinuous;
            [self insertSubview:_drop aboveSubview:_shell];
            _rimLine = [CAGradientLayer layer];
            _rimLine.startPoint = CGPointMake(0, 0);
            _rimLine.endPoint = CGPointMake(1, 1);
            _rimLine.colors = @[(id)[UIColor colorWithWhite:1 alpha:0.20].CGColor, (id)[UIColor colorWithWhite:1 alpha:0.05].CGColor,
                                (id)[UIColor colorWithWhite:1 alpha:0.14].CGColor];
            _rimMask = [CAShapeLayer layer];
            _rimMask.fillColor = UIColor.clearColor.CGColor;
            _rimMask.strokeColor = UIColor.blackColor.CGColor;
            _rimMask.lineWidth = 0.75;
            _rimLine.mask = _rimMask;
            [self.layer addSublayer:_rimLine];
            UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(dragged:)];
            [self addGestureRecognizer:pan];
        }
        self.clipsToBounds = YES;
        [self addTarget:self action:@selector(tapped:forEvent:) forControlEvents:UIControlEventTouchUpInside];
        [self paint];
    }
    return self;
}
- (void)setChosen:(NSInteger)chosen { _chosen = chosen; [self paint]; [self setNeedsLayout]; if (_drop) [self kick]; }
- (void)setGround:(UIColor *)ground { _ground = ground; [self paint]; }
- (void)dealloc { [_link invalidate]; }
- (void)didMoveToWindow { [super didMoveToWindow]; if (!self.window) { [_link invalidate]; _link = nil; } }
- (CGFloat)partWidth { return self.bounds.size.width / MAX(1, _parts.count); }
- (BOOL)darkGround {
    CGFloat w = 1, a = 1;
    UIColor *ink = [CLDTheme.shared.textPrimary resolvedColorWithTraitCollection:self.traitCollection];
    if (![ink getWhite:&w alpha:&a]) { CGFloat r = 1, g = 1, b = 1; [ink getRed:&r green:&g blue:&b alpha:&a]; w = 0.3 * r + 0.59 * g + 0.11 * b; }
    return w > 0.5;   // light letters: a dark ground
}
- (void)paintGlass {
    CLDTheme *t = CLDTheme.shared;
    BOOL dark = _ground ? [CLDTheme contrastOf:UIColor.whiteColor on:_ground] >= 4.5 : self.darkGround;
    _outline.hidden = YES;
    _fill.hidden = YES;
    for (UIView *line in _lines) line.hidden = YES;
    _shell.backgroundColor = dark ? [UIColor colorWithWhite:1 alpha:0.07] : [UIColor colorWithWhite:0 alpha:0.045];
    _rimLine.hidden = !dark;
    _drop.backgroundColor = dark ? [UIColor colorWithWhite:1 alpha:34.0 / 255] : [UIColor colorWithWhite:0 alpha:20.0 / 255];
    // the bar's colours: the quiet names toward the text, the lit one the accent mixed 40 % toward the text
    _quiet = CLDMixColor(t.textMuted, t.textPrimary, 0.35);
    _lit = CLDMixColor(t.menuAccent, t.textPrimary, 0.4);
    // 23.12 (Saved 336993: grey «Liquid Glass» on a grey drop): both are kept readable over what is really under them
    UIColor *under = _ground ?: t.bg, *white = UIColor.whiteColor, *black = UIColor.blackColor;
    UIColor *shell = CLDMixColor(under, dark ? white : black, dark ? 0.07 : 0.045), *drop = CLDMixColor(shell, dark ? white : black, dark ? 34.0 / 255 : 20.0 / 255);
    if (_ground) { _quiet = [[t inkOn:_ground] colorWithAlphaComponent:0.84]; _lit = [t inkOn:drop]; }
    _quiet = [CLDTheme readable:_quiet on:shell min:4.5];
    _lit = [CLDTheme readable:_lit on:drop min:4.5];
    for (NSUInteger i = 0; i < _parts.count; i++) {
        _parts[i].text = _labels[i];
        _parts[i].font = [t menuFontOfSize:14 weight:UIFontWeightSemibold];
    }
    [self paintNames];
}
- (void)paintNames {
    if (!_quiet || !_lit) return;
    CGFloat w = MAX(1, self.partWidth);
    for (NSUInteger i = 0; i < _parts.count; i++) {
        CGFloat c = (i + 0.5) * w;
        CGFloat lift = isnan(_dropX) ? ((NSInteger)i == _chosen ? 1 : 0) : MAX(0, 1 - fabs(c - _dropX) / w);
        _parts[i].textColor = CLDMixColor(_quiet, _lit, round(lift * 20) / 20);
    }
}
- (CGRect)dropRectAt:(CGFloat)x {
    CGFloat w = self.partWidth, H = self.bounds.size.height;
    CGFloat dw = MAX(20, w - 6), dh = MAX(16, H - 6);
    return CGRectMake(x - dw / 2, (H - dh) / 2, dw, dh);
}
- (void)placeDrop {
    BOOL show = !isnan(_dropX) && (_dragging || (_chosen >= 0 && _chosen < (NSInteger)_parts.count));
    _drop.hidden = !show;
    if (!show) return;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    CGRect r = [self dropRectAt:_dropX];
    _drop.frame = r;
    _drop.layer.cornerRadius = r.size.height / 2;
    [CATransaction commit];
    [self paintNames];
}
- (void)kick {
    if (_link || !self.window) { if (!self.window) { [self placeDropAtRest]; } return; }
    CLDSegDropTicker *tk = [CLDSegDropTicker new];
    tk.owner = self;
    _tickAt = 0;
    _link = [CADisplayLink displayLinkWithTarget:tk selector:@selector(tick:)];
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}
- (void)placeDropAtRest {
    if (_chosen < 0 || _chosen >= (NSInteger)_parts.count) { _dropX = NAN; [self placeDrop]; return; }
    _dropX = (_chosen + 0.5) * self.partWidth;
    [self placeDrop];
}
- (void)dropTick:(CADisplayLink *)l {
    CFTimeInterval now = CACurrentMediaTime();
    double dt = _tickAt > 0 ? MIN(0.064, MAX(0.001, now - _tickAt)) : 1.0 / 60;
    _tickAt = now;
    CGFloat goal = _dragging ? _dragX : (_chosen >= 0 && _chosen < (NSInteger)_parts.count ? (_chosen + 0.5) * self.partWidth : _dropX);
    if (isnan(_dropX)) _dropX = goal;
    if (isnan(goal)) { [_link invalidate]; _link = nil; return; }
    _dropX += (goal - _dropX) * (1 - exp(-dt / (_dragging ? 0.040 : 0.090)));
    BOOL moving = fabs(goal - _dropX) > 0.5;
    if (!moving) _dropX = goal;
    [self placeDrop];
    if (!moving && !_dragging) { [_link invalidate]; _link = nil; }
}
- (void)dragged:(UIPanGestureRecognizer *)g {
    CGFloat w = MAX(1, self.partWidth), x = MIN(MAX([g locationInView:self].x, w / 2), self.bounds.size.width - w / 2);
    if (g.state == UIGestureRecognizerStateBegan || g.state == UIGestureRecognizerStateChanged) {
        _dragging = YES;
        _dragX = x;
        [self kick];
        return;
    }
    _dragging = NO;
    NSInteger i = (NSInteger)floor(x / w);
    if (g.state == UIGestureRecognizerStateEnded && i >= 0 && i < (NSInteger)_parts.count && i != _chosen) {
        CLDHapticSelect();
        _chosen = i;
        if (self.onPick) self.onPick(i);
    }
    [self kick];
}
- (void)paint {
    CLDTheme *t = CLDTheme.shared;
    if (_drop) { [self paintGlass]; return; }
    _outline.strokeColor = [t.textMuted colorWithAlphaComponent:0.6].CGColor;
    _fill.backgroundColor = CLDMixColor(t.surface, t.menuAccent, 0.32);
    for (UIView *line in _lines) line.backgroundColor = [t.textMuted colorWithAlphaComponent:0.6];
    BOOL m3 = t.design == CLDDesignMaterial || t.design == CLDDesignGlass;
    // 15.12 (the designer's menu): a dark capsule with the chosen part as a pill of the accent's light tone, a check and
    // dark bold letters in it; no outline, no lines between the parts.
    if (t.design == CLDDesignMaterial) {
        if (!_cells) {
            _cells = [NSMutableArray array];
            for (NSUInteger i = 0; i < _parts.count; i++) {
                CLDSegCell *c = [CLDSegCell new];
                c.userInteractionEnabled = NO;
                [self insertSubview:c atIndex:0];
                [_cells addObject:c];
            }
        }
        self.clipsToBounds = NO;
        self.backgroundColor = UIColor.clearColor;
        _fill.hidden = YES;
        // The look card's designs are the reference's: buttons of their own, the chosen one a pill of the base colour's light
        // tone with a check, 13.5 bold. A row's choice and a page's tabs are Google's connected button group (it took the
        // outlined segmented button's place): 2 apart, the chosen one a primary pill, labels 14 medium.
        UIColor *lit = _apart ? [CLDTheme harmonicTurn:0 chroma:42 darkTone:83] : [t role:CLDRolePrimary];
        UIColor *quiet = _apart ? CLDMixColor(t.surface, t.textPrimary, 0.08) : [t role:_tabs ? CLDRoleContainerHigh : CLDRoleControlFill];
        _outline.hidden = YES;
        for (UIView *line in _lines) line.hidden = YES;
        for (NSUInteger i = 0; i < _parts.count; i++) {
            BOOL on = (NSInteger)i == _chosen;
            UIColor *ink = on ? (_apart ? [t inkOn:lit] : [t role:CLDRoleOnPrimary]) : _apart ? t.textPrimary : t.textMuted;
            UIFont *f = _apart ? [t menuFontOfSize:13.5 weight:on ? UIFontWeightBold : UIFontWeightMedium] : [t menuFontOfSize:14 weight:UIFontWeightMedium];
            _cells[i]->fillTo = on ? lit : quiet;
            _parts[i].font = f;
            _parts[i].textColor = ink;
            _parts[i].accessibilityTraits = UIAccessibilityTraitButton | (on ? UIAccessibilityTraitSelected : 0);
            if (on && _apart) _parts[i].attributedText = [self ticked:_labels[i] font:f color:ink];   // a connected one shows by its shape
            else { _parts[i].attributedText = nil; _parts[i].text = _labels[i]; }
        }
        [self shapeCells];
        return;
    }
    if (m3) {
        _outline.strokeColor = UIColor.clearColor.CGColor;
        self.backgroundColor = t.menuLight ? [t.textPrimary colorWithAlphaComponent:0.07] : [UIColor colorWithWhite:0 alpha:0.30];
        _fill.backgroundColor = t.menuAccent;
        for (UIView *line in _lines) line.backgroundColor = UIColor.clearColor;
    }
    for (NSUInteger i = 0; i < _parts.count; i++) {
        BOOL on = (NSInteger)i == _chosen;
        UIFont *f = [t menuFontOfSize:14 weight:m3 ? UIFontWeightBold : UIFontWeightMedium];
        UIColor *ink = m3 && on ? t.controlOnFg : t.textPrimary;
        _parts[i].font = f;
        _parts[i].textColor = ink;
        if (on) _parts[i].attributedText = [self ticked:_labels[i] font:f color:ink];
        else { _parts[i].attributedText = nil; _parts[i].text = _labels[i]; }
    }
}
- (void)setApart:(BOOL)apart { _apart = apart; _shapedFor = 0; [self paint]; [self setNeedsLayout]; }
- (void)setTabs:(BOOL)tabs { _tabs = tabs; _shapedFor = 0; [self paint]; [self setNeedsLayout]; }
- (void)setFoot:(BOOL)foot { _foot = foot; _shapedFor = 0; [self setNeedsLayout]; }
// Where every part's corners belong. The look card's: 14, the chosen one a pill. A connected group's: round at the ends, 8
// between, 4 there while a part is held, the chosen one a pill.
- (void)shapeCells {
    BOOL rtl = self.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
    CGFloat H = self.bounds.size.height, outer = _apart ? MIN(14, H / 2) : H / 2, inner = _apart ? outer : 8;
    NSInteger n = _parts.count;
    BOOL move = (_picked || _wasHeld != _heldPart) && self.window && !CLDMenuCalm();
    _picked = NO;
    _wasHeld = _heldPart;
    for (NSInteger i = 0; i < n; i++) {
        CLDSegCell *c = _cells[i];
        BOOL first = rtl ? i == n - 1 : i == 0, last = rtl ? i == 0 : i == n - 1;
        CGFloat in = i == _heldPart - 1 && !_apart ? 4 : inner, l = first ? outer : in, r = last ? outer : in;
        CGFloat bl = l, br = r;
        if (_tabs) {   // large at the ends of the top edge only (the second line: of the bottom one); the chosen is a pill
            if (_foot) { l = r = in; } else { bl = br = in; }
        }
        if (i == _chosen) l = r = bl = br = H / 2;
        const CGFloat want[4] = { l, r, br, bl };
        for (int k = 0; k < 4; k++) { c->from[k] = c->now[k]; c->to[k] = want[k]; }
        c->fillFrom = c->fill;
        if (!move) { [c at:1 colour:1]; }
    }
    CLDMotionStop(self, @"cells");   // the cells keep the shape and the colour they have got to and go on from there
    CLDMotionStop(self, @"cellInk");
    if (!move) return;
    _cellShape = _cellInk = 0;
    __weak CLDSegments *ws = self;
    void (^draw)(void) = ^{ CLDSegments *me = ws; if (me) for (CLDSegCell *c in me->_cells) [c at:me->_cellShape colour:me->_cellInk]; };
    CLDSpringTo(self, @"cells", CLDSpringFast, 0, 1, ^(CGFloat v) { CLDSegments *me = ws; if (me) { me->_cellShape = v; draw(); } }, nil);
    CLDSpringTo(self, @"cellInk", CLDSpringSlowEffect, 0, 1, ^(CGFloat v) { CLDSegments *me = ws; if (me) { me->_cellInk = MIN(1, v); draw(); } }, nil);
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width, H = self.bounds.size.height, n = MAX(1, _parts.count), w = W / n;
    if (_cells) {
        BOOL rtl = self.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
        CGFloat gap = _apart ? 6 : 2, cw = (W - gap * (n - 1)) / n;
        for (NSUInteger i = 0; i < _parts.count; i++) {
            NSUInteger at = rtl ? _parts.count - 1 - i : i;
            CGRect c = CGRectMake(at * (cw + gap), 0, cw, H);
            _cells[i].frame = c;
            _parts[i].frame = CGRectInset(c, 6, 0);
        }
        if (_shapedFor != H) { _shapedFor = H; [self shapeCells]; }
        return;
    }
    self.layer.cornerRadius = H / 2;
    _outline.frame = self.bounds;
    _outline.path = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(self.bounds, 0.5, 0.5) cornerRadius:H / 2 - 0.5].CGPath;
    for (NSUInteger i = 0; i < _parts.count; i++) _parts[i].frame = CGRectMake(i * w + 6, 0, w - 12, H);
    for (NSUInteger i = 0; i < _lines.count; i++) _lines[i].frame = CGRectMake((i + 1) * w - 0.5, 0, 1, H);
    if (_drop) {
        _shell.frame = self.bounds;
        _shell.layer.cornerRadius = H / 2;
        _rimLine.frame = self.bounds;
        _rimMask.frame = self.bounds;
        _rimMask.path = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(self.bounds, 0.375, 0.375) cornerRadius:MAX(0, H / 2 - 0.375)].CGPath;
        if (!_link) [self placeDropAtRest];
        return;
    }
    if (_chosen >= 0 && _chosen < (NSInteger)_parts.count) _fill.frame = CGRectMake(_chosen * w, 0, w, H);
    _fill.hidden = _chosen < 0 || _chosen >= (NSInteger)_parts.count;
}
- (NSInteger)partAt:(CGPoint)p {
    NSInteger i = (NSInteger)floor(p.x / MAX(1, self.bounds.size.width / MAX(1, _parts.count)));
    if (_cells && self.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft) i = (NSInteger)_parts.count - 1 - i;
    return i;
}
- (void)holdPart:(NSInteger)i {   // counted from 1; 0: none
    if (!_cells || _apart || _heldPart == i) return;
    _heldPart = i;
    [self shapeCells];
}
- (BOOL)beginTrackingWithTouch:(UITouch *)t withEvent:(UIEvent *)e {
    NSInteger i = [self partAt:[t locationInView:self]];
    if (i >= 0 && i < (NSInteger)_parts.count && i != _chosen) [self holdPart:i + 1];
    return [super beginTrackingWithTouch:t withEvent:e];
}
- (void)endTrackingWithTouch:(UITouch *)t withEvent:(UIEvent *)e { [super endTrackingWithTouch:t withEvent:e]; [self holdPart:0]; }
- (void)cancelTrackingWithEvent:(UIEvent *)e { [super cancelTrackingWithEvent:e]; [self holdPart:0]; }
- (void)tapped:(UIControl *)c forEvent:(UIEvent *)e {
    NSInteger i = [self partAt:[e.allTouches.anyObject locationInView:self]];
    if (i < 0 || i >= (NSInteger)_parts.count || i == _chosen) return;
    CLDHapticSelect();
    _chosen = i;
    if (_cells) { _picked = YES; [self paint]; if (self.onPick) self.onPick(i); return; }
    if (_drop) { [self kick]; if (self.onPick) self.onPick(i); return; }   // the drop slides (the bar's easing)
    [UIView animateWithDuration:0.3 delay:0 usingSpringWithDamping:0.8 initialSpringVelocity:0.3 options:UIViewAnimationOptionBeginFromCurrentState
                     animations:^{ [self paint]; [self layoutSubviews]; } completion:nil];
    if (self.onPick) self.onPick(i);
}
@end

// 15.12 (the designer's menu): Material 3 Expressive slider. 23.12 (owner, Saved 336668: «слайдер с разрывом»), the reference's
// numbers, which are Google's: a 16 pt track broken at the handle by 8 pt each side of its centre, 8 pt corners outside and
// 2 pt at the break, a dot where the track ends, a handle 4 × 44 that narrows to 2 while it is held. The break is painted by
// the handle's picture in the colour of the ground, so it stands exactly where the handle is.
static char kHandleTurn;
@interface CLDHandleTurn : NSObject
@property (nonatomic, weak) UISlider *slider;
@property (nonatomic, copy) NSArray<UIImage *> *pictures;   // from the resting handle to the held one
@end
@implementation CLDHandleTurn {
    CGFloat _held;
    NSInteger _shown;
}
- (void)show { _shown = -1; [self draw]; }
- (void)draw {
    NSInteger i = lround(_held * (self.pictures.count - 1));
    if (i == _shown || !self.pictures.count) return;
    _shown = i;
    [self.slider setThumbImage:self.pictures[i] forState:UIControlStateNormal];
    [self.slider setThumbImage:self.pictures[i] forState:UIControlStateHighlighted];
}
- (void)to:(CGFloat)to {
    __weak CLDHandleTurn *ws = self;
    CLDSpringTo(self, @"held", CLDSpringFast, _held, to, ^(CGFloat v) { CLDHandleTurn *me = ws; if (me) { me->_held = MAX(0, MIN(1, v)); [me draw]; } }, nil);
}
- (void)down { [self to:1]; }
- (void)up { [self to:0]; }
@end
void CLDStyleSlider(UISlider *sl, UIColor *ground) {
    CLDTheme *t = CLDTheme.shared;
    if (t.design != CLDDesignMaterial || !sl) return;
    UIColor *on = [t role:CLDRolePrimary], *off = [t role:CLDRoleSlider], *gap = ground ?: t.surface;
    const CGFloat th = 16, edge = 2, cap = edge + th / 2, wide = 20;   // `edge` stays clear: nothing shows past the handle at either end
    UIImage *(^track)(UIColor *, BOOL) = ^UIImage *(UIColor *c, BOOL dot) {
        UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(cap * 2 + 1, th)];
        UIImage *img = [r imageWithActions:^(__unused UIGraphicsImageRendererContext *ctx) {
            [c setFill];
            [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(edge, 0, th + 1, th) cornerRadius:th / 2] fill];
            if (!dot) return;
            [on setFill];
            [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(cap * 2 + 1 - edge - 8, th / 2 - 2, 4, 4)] fill];
        }];
        return [img resizableImageWithCapInsets:UIEdgeInsetsMake(0, cap, 0, cap)];
    };
    UIImage *(^handle)(CGFloat) = ^UIImage *(CGFloat w) {
        UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(wide, 44)];
        return [r imageWithActions:^(__unused UIGraphicsImageRendererContext *ctx) {
            CGFloat top = 22 - th / 2, foot = 22 + th / 2;
            [gap setFill];
            UIBezierPath *hole = [UIBezierPath bezierPathWithRect:CGRectMake(edge, top - 0.5, wide - edge * 2, th + 1)];
            for (int side = 0; side < 2; side++) for (int low = 0; low < 2; low++) {   // the four 2 pt corners at the break
                CGFloat x0 = side ? wide - edge : edge, x1 = side ? wide : 0, y0 = low ? foot : top, y1 = low ? foot - edge : top + edge;
                [hole moveToPoint:CGPointMake(x1, y0)];
                [hole addQuadCurveToPoint:CGPointMake(x0, y1) controlPoint:CGPointMake(x0, y0)];
                [hole addLineToPoint:CGPointMake(x0, y0)];
                [hole closePath];
            }
            [hole fill];
            [on setFill];
            [[UIBezierPath bezierPathWithRoundedRect:CGRectMake((wide - w) / 2, 0, w, 44) cornerRadius:w / 2] fill];
        }];
    };
    [sl setMinimumTrackImage:track(on, NO) forState:UIControlStateNormal];
    [sl setMaximumTrackImage:track(off, YES) forState:UIControlStateNormal];
    // 24.12: the handle draws in from 4 to 2 under the finger and back; it jumped between two pictures
    CLDHandleTurn *turn = objc_getAssociatedObject(sl, &kHandleTurn);
    if (!turn) {
        turn = [CLDHandleTurn new];
        turn.slider = sl;
        objc_setAssociatedObject(sl, &kHandleTurn, turn, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [sl addTarget:turn action:@selector(down) forControlEvents:UIControlEventTouchDown];
        [sl addTarget:turn action:@selector(up) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    }
    turn.pictures = @[handle(4), handle(3.6), handle(3.2), handle(2.8), handle(2.4), handle(2)];
    [turn show];
}

// 2.1.32 (owner's photos 27.11: the icons, accents and design systems lay over each other, with a hole after them): each
// tile's tag is its number, and its picture and name were found by the tags 1 and 2 — -viewWithTag: answers with the view
// itself first, so tile 1 «was» its own picture (and was moved onto tile 0) and tile 2 its own name (and was hidden).
// The picture and the name have tags no tile number can reach.
static const NSInteger kTilePicTag = 0x71E1, kTileNameTag = 0x71E2;
@implementation CLDTileChoice {
    NSMutableArray<UIView *> *_tiles;
    NSInteger _chosen;
    CGSize _tile;
}
- (instancetype)initWithImages:(NSArray<UIImage *> *)images labels:(NSArray<NSString *> *)labels chosen:(NSInteger)chosen tile:(CGSize)tile {
    if ((self = [super initWithFrame:CGRectMake(0, 0, 300, tile.height)])) {
        _chosen = chosen;
        _tile = tile;
        self.showsHorizontalScrollIndicator = NO;
        self.alwaysBounceHorizontal = YES;
        // 2.1.45 (owner: «в превью акцентов, иконок и т. д., когда листаешь, они выходят за окно, где находятся»): the row
        // keeps its tiles inside itself while they scroll; 2 pt of room at its ends so a chosen tile's ring is whole
        self.clipsToBounds = YES;
        self.contentInset = UIEdgeInsetsMake(0, 2, 0, 2);
        _tiles = [NSMutableArray array];
        NSUInteger n = MAX(images.count, labels.count);
        for (NSUInteger i = 0; i < n; i++) {
            CLDPressControl *t = [CLDPressControl new];   // 25.12: answers the finger like everything else
            t.waveInk = CLDTheme.shared.menuAccent;
            t.heldRadius = 14;
            t.tag = (NSInteger)i;
            UIImageView *iv = [[UIImageView alloc] initWithImage:i < images.count ? images[i] : nil];
            iv.contentMode = UIViewContentModeScaleAspectFit;
            iv.tag = kTilePicTag;
            [t addSubview:iv];
            UILabel *l = [UILabel new];
            l.tag = kTileNameTag;
            l.text = i < labels.count ? labels[i] : nil;
            l.textAlignment = NSTextAlignmentCenter;
            // 2.1.31 (owner: «в выборе акцента / иконки названия баганно отображаются»): a name gets two lines, never
            // squeezed into one
            l.numberOfLines = 2;
            l.lineBreakMode = NSLineBreakByWordWrapping;
            l.adjustsFontSizeToFitWidth = YES;
            l.minimumScaleFactor = 0.85;
            [t addSubview:l];
            [t addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
            t.isAccessibilityElement = YES;
            t.accessibilityLabel = l.text;
            [self addSubview:t];
            [_tiles addObject:t];
        }
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CLDTheme *t = CLDTheme.shared;
    // 2.1.31 (owner: «огромный пробел между иконками или цветами»): the tiles sit closer
    CGFloat x = 0, gap = _dots ? 6 : 6, H = self.bounds.size.height;
    for (UIView *tile in _tiles) {
        BOOL on = tile.tag == _chosen;
        tile.bounds = CGRectMake(0, 0, _tile.width, H);   // not the frame: it may be pressed in now
        tile.center = CGPointMake(x + _tile.width / 2, H / 2);
        UIImageView *iv = [tile viewWithTag:kTilePicTag];
        UILabel *l = [tile viewWithTag:kTileNameTag];
        if (_dots) {
            tile.backgroundColor = UIColor.clearColor;
            iv.frame = CGRectInset(tile.bounds, on ? 5 : 2, on ? 5 : 2);
            iv.layer.cornerRadius = on ? 10 : iv.bounds.size.width / 2;
            iv.clipsToBounds = YES;
            [(CLDPressControl *)tile restAt:14];
            tile.layer.borderWidth = on ? 2 : 0;
            tile.layer.borderColor = t.textPrimary.CGColor;
            l.hidden = YES;
        } else {
            tile.backgroundColor = CLDMixColor(t.surface, t.textPrimary, 0.06);
            [(CLDPressControl *)tile restAt:on && CLDMd() ? 28 : 20];   // the chosen one is rounder
            tile.accessibilityTraits = UIAccessibilityTraitButton | (on ? UIAccessibilityTraitSelected : 0);
            tile.layer.cornerCurve = kCACornerCurveContinuous;
            tile.layer.borderWidth = on ? 2 : 0;
            tile.layer.borderColor = t.menuAccent.CGColor;
            CGFloat ih = l.text.length ? H - 40 : H - 16;
            iv.frame = CGRectMake(8, 6, _tile.width - 16, ih);
            l.frame = CGRectMake(3, H - 33, _tile.width - 6, 30);
            l.font = [t menuFontOfSize:11 weight:on ? UIFontWeightSemibold : UIFontWeightRegular];
            l.textColor = on ? t.textPrimary : t.textMuted;
            l.hidden = !l.text.length;
        }
        x += _tile.width + gap;
    }
    self.contentSize = CGSizeMake(MAX(0, x - gap), H);
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (!self.window || _chosen < 0 || _chosen >= (NSInteger)_tiles.count) return;
    [self layoutIfNeeded];   // the chosen tile in sight
    CGRect f = _tiles[_chosen].frame;
    CGFloat maxX = MAX(0, self.contentSize.width - self.bounds.size.width);
    self.contentOffset = CGPointMake(MIN(maxX, MAX(0, CGRectGetMidX(f) - self.bounds.size.width / 2)), 0);
}
- (void)tapped:(UIView *)tile {
    NSInteger i = tile.tag;
    CLDHapticSelect();
    _chosen = i;
    CLDMove(CLDSpringDefault, 0.3, 0.8, ^{ [self layoutSubviews]; }, nil);
    if (self.onPick) self.onPick(i);
}
@end
