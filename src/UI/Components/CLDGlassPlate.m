// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDGlassPlate.h"
#import "CLDTheme.h"
#import <objc/message.h>
#import "CLDSwiftGlass.h"

@interface CLDGlassBackdrop : UIView
@end
@implementation CLDGlassBackdrop
+ (Class)layerClass { return NSClassFromString(@"CABackdropLayer") ?: CALayer.class; }
@end

@implementation CLDGlassPlate {
    CLDGlassBackdrop *_backdrop;
    UIView *_tint;
    CAGradientLayer *_rim, *_glint, *_bounce;
    CAShapeLayer *_rimMask, *_clip;
    CGSize _laidFor;
    UIBezierPath *_laidShape;
    CGFloat _laidRadius;
    NSString *_group;
    UIView *_swift;      // 22.12: the SwiftUI glass (SkyGlass.dylib)
    UIColor *_mixed;     // the own tint's colour, opaque: the SwiftUI glass's ink unless one is given
}

- (instancetype)initWithGroup:(NSString *)group {
    if ((self = [super initWithFrame:CGRectZero])) {
        self.userInteractionEnabled = NO;
        self.clipsToBounds = YES;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        _tintAlpha = 0x2E / 255.0;
        _backdrop = [CLDGlassBackdrop new];
        _backdrop.userInteractionEnabled = NO;
        Class bd = NSClassFromString(@"CABackdropLayer"), F = NSClassFromString(@"CAFilter");
        SEL make = NSSelectorFromString(@"filterWithType:");
        if (bd && F && [_backdrop.layer isKindOfClass:bd] && [F respondsToSelector:make]) {
            @try {
                id blur = ((id (*)(id, SEL, id))objc_msgSend)(F, make, @"gaussianBlur");
                [blur setValue:@2.3 forKey:@"inputRadius"];   // the tab bar's light blur
                [blur setValue:@YES forKey:@"inputNormalizeEdges"];
                if (blur) _backdrop.layer.filters = @[blur];
                [_backdrop.layer setValue:@0.25 forKey:@"scale"];
                if (group.length) [_backdrop.layer setValue:group forKey:@"groupName"];
                _group = [group copy];
            } @catch (__unused NSException *e) {}
        }
        [self addSubview:_backdrop];
        _tint = [UIView new];
        _tint.userInteractionEnabled = NO;
        [self addSubview:_tint];
        _rim = [CAGradientLayer layer];
        _rim.startPoint = CGPointMake(0, 0);
        _rim.endPoint = CGPointMake(1, 1);
        // 2.1.55 (owner: «стекло со странными острыми рамками»): the rim was a bright 55 % white hairline, half of it cut by the
        // clip, which read as a sharp frame. It is a soft 1 pt light now (at most 20 %), and on iOS 26+ (the system draws its
        // own edge light on glass) there is none.
        _rim.colors = @[(id)[UIColor colorWithWhite:1 alpha:0.20].CGColor, (id)[UIColor colorWithWhite:1 alpha:0.03].CGColor,
                        (id)[UIColor colorWithWhite:1 alpha:0.10].CGColor];
        _rimMask = [CAShapeLayer layer];
        _rimMask.fillColor = UIColor.clearColor.CGColor;
        _rimMask.strokeColor = UIColor.blackColor.CGColor;
        _rimMask.lineWidth = 2;   // half of it inside the clip: 1 pt seen
        if (CLDTheme.hasNativeGlass) { _rimOff = YES; _rim.hidden = YES; }
        _rim.mask = _rimMask;
        [self.layer addSublayer:_rim];
        [self paintTint];
        [self chooseGlass];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(chooseGlass)
                                                   name:UIAccessibilityReduceTransparencyStatusDidChangeNotification object:nil];
    }
    return self;
}

// The example's SwiftUI glass on iOS 26+ with «Понижение прозрачности» off; else (and when SkyGlass.dylib is missing or
// changed) the plate's own glass. The SwiftUI view shapes the glass itself and its shadow falls outside, so the plate
// clips only its own glass.
- (BOOL)swiftGlass { return _swift && !_swift.hidden; }
- (void)chooseGlass {
    Class C = CLDTheme.hasNativeGlass && !UIAccessibilityIsReduceTransparencyEnabled() ? CLDSwiftGlassClass() : Nil;
    if (C && !_swift) {
        _swift = [[C alloc] initWithFrame:self.bounds];
        _swift.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self insertSubview:_swift atIndex:0];
    }
    BOOL on = C != Nil;
    _swift.hidden = !on;
    _backdrop.hidden = _tint.hidden = on;
    _rim.hidden = on || _rimOff;
    _glint.hidden = _bounce.hidden = on || !_sheen;
    [self applyClip];
    [self pushSwift];
}
- (void)applyClip {
    BOOL on = self.swiftGlass;
    self.clipsToBounds = !on;
    if (_shape && !on) {
        if (!_clip) _clip = [CAShapeLayer layer];
        self.layer.mask = _clip;
    } else self.layer.mask = nil;
    self.layer.cornerRadius = _shape ? 0 : _radius;
}
- (void)pushSwift {
    if (!self.swiftGlass) return;
    UIColor *ink = _ink ?: _mixed ?: UIColor.clearColor;
    // how much of the colour lies on the glass. A plate with a coat is matte and coloured; the others keep the thin veil of
    // 22.12 (a third of the example's depth), the rest is the system's glass
    double depth = _coat > 0 ? _coat : MIN(0.34, (_depth > 0 ? _depth : 0.76) * 0.36);
    ((void (*)(id, SEL, id, double, CGFloat, id, BOOL))objc_msgSend)(_swift, NSSelectorFromString(@"setInk:depth:radius:outline:shadow:"),
                                                                    ink, depth, _radius, _shape, _glassShadow);
}
- (void)setInk:(UIColor *)ink { _ink = ink; if (_coat > 0) [self paintTint]; else [self pushSwift]; }
- (void)setCoat:(CGFloat)coat { if (coat == _coat) return; _coat = coat; [self paintTint]; }
- (void)setDepth:(CGFloat)depth { _depth = depth; [self pushSwift]; }
- (void)setGlassShadow:(BOOL)on { _glassShadow = on; [self pushSwift]; }
// 2.1.99 (owner: «странные блики в меню мода при переходе во вкладки» with Liquid Glass): every card of every menu screen
// shared ONE capture (one group). While a section slides in over the menu, the two screens' cards were in that one group,
// so the new screen's cards showed the capture taken under the old screen — bright flashes of its rows as it moved. The
// group is now per screen: the cards of one screen still share a capture (cheap), two screens never do.
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (!_group.length || !self.window) return;
    UIResponder *r = self.nextResponder;
    while (r && ![r isKindOfClass:UIViewController.class]) r = r.nextResponder;
    NSString *g = r ? [NSString stringWithFormat:@"%@.%p", _group, (void *)r] : _group;
    @try {
        if (![[_backdrop.layer valueForKey:@"groupName"] isEqual:g]) [_backdrop.layer setValue:g forKey:@"groupName"];
    } @catch (__unused NSException *e) {}
}

- (void)paintTint {
    UIColor *base = _lightUI ? [UIColor colorWithWhite:0.93 alpha:1] : [UIColor colorWithWhite:0.07 alpha:1];
    CGFloat k = MAX(0, MIN(1, _toneMix));
    CGFloat r1 = 0, g1 = 0, b1 = 0, r2 = 0, g2 = 0, b2 = 0, a = 1;
    if (_tone && k > 0 && [base getRed:&r1 green:&g1 blue:&b1 alpha:&a] && [_tone getRed:&r2 green:&g2 blue:&b2 alpha:&a])
        base = [UIColor colorWithRed:r1 + (r2 - r1) * k green:g1 + (g2 - g1) * k blue:b1 + (b2 - b1) * k alpha:1];
    _tint.backgroundColor = _coat > 0 ? [(_ink ?: base) colorWithAlphaComponent:_coat] : [base colorWithAlphaComponent:_tintAlpha];
    _mixed = base;
    [self pushSwift];
}
- (void)setTone:(UIColor *)c { _tone = c; [self paintTint]; }
- (void)setToneMix:(CGFloat)k { _toneMix = k; [self paintTint]; }
// 18.12 (owner, Saved 326772: «ликвид глас режим — материал 3, но более подстроенный под стекло, такие стеклянные блики»):
// light falling on the glass from the top left (a soft white wash that fades by the middle) and its faint bounce at the
// opposite corner. Two still gradients drawn once per size: nothing runs per frame.
- (void)setSheen:(BOOL)on {
    _sheen = on;
    if (on && !_glint) {
        _glint = [CAGradientLayer layer];
        _glint.startPoint = CGPointMake(0, 0);
        _glint.endPoint = CGPointMake(0.75, 0.9);
        _glint.locations = @[@0, @0.18, @0.5];
        _bounce = [CAGradientLayer layer];
        _bounce.type = kCAGradientLayerRadial;
        _bounce.startPoint = CGPointMake(1, 1);
        _bounce.endPoint = CGPointMake(0.45, 0.35);
        [self.layer insertSublayer:_glint below:_rim];
        [self.layer insertSublayer:_bounce below:_rim];
    }
    BOOL bright = _tintAlpha >= 0.3;   // a light page (the menu's cards keep the white tint on both: the alpha tells them apart)
    CGFloat top = bright ? 0.34 : 0.13, mid = bright ? 0.10 : 0.04;
    _glint.colors = @[(id)[UIColor colorWithWhite:1 alpha:top].CGColor, (id)[UIColor colorWithWhite:1 alpha:mid].CGColor, (id)[UIColor colorWithWhite:1 alpha:0].CGColor];
    _bounce.colors = @[(id)[UIColor colorWithWhite:1 alpha:bright ? 0.16 : 0.06].CGColor, (id)[UIColor colorWithWhite:1 alpha:0].CGColor];
    _glint.hidden = _bounce.hidden = !on || self.swiftGlass;
    _laidFor = CGSizeZero;
    [self setNeedsLayout];
}
- (void)setTintAlpha:(CGFloat)a { _tintAlpha = a; [self paintTint]; if (_glint) self.sheen = _sheen; }
- (void)setLightUI:(BOOL)l { _lightUI = l; [self paintTint]; }
- (void)setMatte:(BOOL)m {
    if (_matte == m) return;
    _matte = m;
    @try {
        id blur = _backdrop.layer.filters.firstObject;
        if (blur) { [blur setValue:@(m ? 6.0 : 2.3) forKey:@"inputRadius"]; _backdrop.layer.filters = @[blur]; }
    } @catch (__unused NSException *e) {}
    _rim.colors = m ? @[(id)[UIColor colorWithWhite:1 alpha:0.42].CGColor, (id)[UIColor colorWithWhite:1 alpha:0.06].CGColor,
                        (id)[UIColor colorWithWhite:1 alpha:0.16].CGColor]
                    : @[(id)[UIColor colorWithWhite:1 alpha:0.20].CGColor, (id)[UIColor colorWithWhite:1 alpha:0.03].CGColor,
                        (id)[UIColor colorWithWhite:1 alpha:0.10].CGColor];
}
- (void)setRimOff:(BOOL)off { _rimOff = off; _rim.hidden = off || self.swiftGlass; }
- (void)setRadius:(CGFloat)r { _radius = r; if (!_shape) self.layer.cornerRadius = r; [self setNeedsLayout]; [self pushSwift]; }
- (void)setShape:(UIBezierPath *)shape {
    if (shape == _shape || [shape isEqual:_shape]) return;
    _shape = [shape copy];
    [self applyClip];
    _laidFor = CGSizeZero;
    [self setNeedsLayout];
    [self pushSwift];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect b = self.bounds;
    if (CGSizeEqualToSize(b.size, _laidFor) && fabs(_laidRadius - _radius) < 0.01 && _laidShape == _shape) return;   // nothing moved inside
    _laidFor = b.size;
    _laidRadius = _radius;
    _laidShape = _shape;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _backdrop.frame = b;
    _tint.frame = b;
    _glint.frame = b;
    _bounce.frame = b;
    _rim.frame = b;
    _rimMask.frame = b;
    if (_shape) {
        _clip.frame = b;
        _clip.path = _shape.CGPath;
        _rimMask.path = _shape.CGPath;   // stroked on the outline; the outer half is clipped away
        _rimMask.lineWidth = 1.6;
    } else {
        CGFloat r = MIN(_radius, MIN(b.size.width, b.size.height) / 2);
        _rimMask.path = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(b, 0.4, 0.4) cornerRadius:MAX(0, r - 0.4)].CGPath;
        _rimMask.lineWidth = 0.8;
    }
    [CATransaction commit];
}
@end
