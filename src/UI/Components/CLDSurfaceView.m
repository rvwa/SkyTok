// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import <objc/runtime.h>
#import "CLDSurfaceView.h"
#import "CLDTheme.h"
#import "CLDGlassPlate.h"

// A card of the mod's UI in the design system chosen (0.85):
//  Material 3   — a tonal accent fill (the look up to 0.84, unchanged);
//  Liquid Glass — no fill at all: a glass material (Apple's UIGlassEffect on iOS 26+, the system's live
//                 thin material before) shows what is behind it, with a specular rim — light on the
//                 top-left edge, fading round the card — so it reads as a lens, not a grey plate;
//  Nothing UI   — a flat monochrome card, a 1 px hairline, no shadow, tighter corners.
// Only the look: the card's frame and its content never move.
@implementation CLDSurfaceView {
    UIView *_content;
    UIVisualEffectView *_glass;
    CAGradientLayer *_glassFill;   // 2.1.9: the light card's veil (no backdrop)
    CLDGlassPlate *_plate;         // 2.1.48: the light card's glass (shared capture)
    CAGradientLayer *_rim;
    CAShapeLayer *_rimMask;
    NSInteger _builtFor;
}
@synthesize contentView = _content;

- (instancetype)initWithRadius:(CGFloat)radius {
    if ((self = [super initWithFrame:CGRectZero])) {
        _radius = radius;
        _builtFor = -1;
        _content = [[UIView alloc] init];
        _content.backgroundColor = UIColor.clearColor;
        _content.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_content];
        [NSLayoutConstraint activateConstraints:@[
            [_content.topAnchor constraintEqualToAnchor:self.topAnchor],
            [_content.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
            [_content.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [_content.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        ]];
        [self applyTheme];
    }
    return self;
}

- (void)setRadius:(CGFloat)radius { _radius = radius; [self setNeedsLayout]; [self applyTheme]; }
- (void)setElevated:(BOOL)elevated { _elevated = elevated; [self applyTheme]; }

- (void)setLight:(BOOL)light { _light = light; [self applyTheme]; }
- (void)setBare:(BOOL)bare { _bare = bare; [self applyTheme]; }
- (void)setGrouped:(BOOL)grouped { _grouped = grouped; [self applyTheme]; }

- (void)dropGlass {
    [_plate removeFromSuperview]; _plate = nil;
    [_glassFill removeFromSuperlayer]; _glassFill = nil;
    [_glass removeFromSuperview]; _glass = nil;
    [_rim removeFromSuperlayer]; _rim = nil; _rimMask = nil;
}

// 2.1.19: glass cards are rounder than the other styles' (as round as the card allows).
- (CGFloat)shownRadius {
    if (CLDTheme.shared.design != CLDDesignGlass || _grouped) return _radius;
    CGFloat r = _radius > 0 ? _radius + 10 : 0;
    CGFloat h = self.bounds.size.height;
    return h > 1 ? MIN(r, h / 2) : r;
}

- (void)applyTheme {
    CLDTheme *t = CLDTheme.shared;
    CLDDesign d = t.design;
    self.layer.cornerRadius = [self shownRadius];
    self.layer.cornerCurve = kCACornerCurveContinuous;
    if (d != CLDDesignGlass) [self dropGlass];
    // 2.1.38 (owner: «понижение прозрачности не должно влиять»): iOS makes Apple's glass opaque with «Понижение
    // прозрачности», so the menu's cards are the drawn veil again (2.1.36 used Apple's glass on iOS 26+).
    if (d == CLDDesignGlass && _grouped) {
        // 23.12 (support chat, photo 3909; owner: «лучше с кнопок его убери, в разделах, сделай там SwiftUI стиль»): a list on a
        // section's page is one calm opaque card; glass stays with what floats over it (the header's buttons, the search, sheets)
        [self dropGlass];
        self.backgroundColor = t.listFill;
        self.layer.borderWidth = 0;
        self.layer.shadowOpacity = 0;
    } else if (d == CLDDesignGlass) {
        // 21.12 (owner: «при понижении прозрачности меняться не должно ничего, стекло в меню максимально приближенно к
        // примеру»): every glass surface of the menu is the same plate — a CABackdropLayer blur that iOS leaves as it is with
        // «Понижение прозрачности», a tint, a top-left light, a 1 pt rim brighter top-left and a short soft shadow (photo 8).
        // UIVisualEffectView / UIGlassEffect turned opaque there, so the menu no longer uses them.
        [_glass removeFromSuperview]; _glass = nil;
        [_glassFill removeFromSuperlayer]; _glassFill = nil;
        [_rim removeFromSuperlayer]; _rim = nil; _rimMask = nil;
        self.backgroundColor = UIColor.clearColor;
        self.layer.borderWidth = 0;
        BOOL lightUI = t.glassLight;
        if (!_plate) {
            _plate = [[CLDGlassPlate alloc] initWithGroup:@"cld.menu.glass"];
            [self insertSubview:_plate atIndex:0];
        }
        _plate.lightUI = lightUI;
        // a sheet or a dialog (elevated) is denser: its words stay readable over a busy page or a video
        _plate.tintAlpha = lightUI ? (_elevated ? 0.74 : 0.46) : (_elevated ? 0.66 : 0.30);
        _plate.tone = t.accentBright;
        _plate.toneMix = lightUI ? 0.12 : 0.18;
        _plate.rimOff = NO;
        _plate.matte = YES;
        _plate.sheen = YES;
        _plate.radius = [self shownRadius];
        // 22.12 (the example): a card is its ink at 0.76 on the SwiftUI glass with the example's shadow; a sheet stays denser
        // and keeps its own deep shadow
        _plate.depth = _elevated ? 0.88 : 0.76;
        _plate.glassShadow = !_elevated;
        self.layer.shadowColor = [CLDTheme colorFromHex:0x1A2440].CGColor;
        self.layer.shadowOpacity = _elevated ? 0.22 : (_plate.swiftGlass ? 0 : _light ? 0.10 : 0.0);
        self.layer.shadowRadius = _elevated ? 22 : 10;
        self.layer.shadowOffset = CGSizeMake(0, _elevated ? 10 : 4);
    } else if (d == CLDDesignNothing) {
        self.backgroundColor = t.surface;
        self.layer.borderWidth = 1.0 / UIScreen.mainScreen.scale * 1.5;
        self.layer.borderColor = t.hairline.CGColor;
        self.layer.shadowOpacity = _elevated ? 0.12 : 0.0;
        if (_elevated) {
            self.layer.shadowColor = UIColor.blackColor.CGColor;
            self.layer.shadowRadius = 10;
            self.layer.shadowOffset = CGSizeMake(0, 4);
        }
    } else if (_bare) {
        self.backgroundColor = UIColor.clearColor;
        self.layer.borderWidth = 0;
        self.layer.shadowOpacity = 0;
    } else {
        self.backgroundColor = t.surface;
        self.layer.borderWidth = 0;
        self.layer.shadowOpacity = _elevated ? 0.30 : 0.0;
        if (_elevated) {
            self.layer.shadowColor = UIColor.blackColor.CGColor;
            self.layer.shadowRadius = 16;
            self.layer.shadowOffset = CGSizeMake(0, 8);
        }
    }
    _builtFor = d;
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (_builtFor != CLDTheme.shared.design) [self applyTheme];   // the style changed while we were off screen
    CGFloat R = [self shownRadius];
    if (fabs(self.layer.cornerRadius - R) > 0.1) { self.layer.cornerRadius = R; _glass.layer.cornerRadius = R; _glassFill.cornerRadius = R; }
    if (_plate) {
        if (!CGRectEqualToRect(_plate.frame, self.bounds)) _plate.frame = self.bounds;
        if (fabs(_plate.radius - R) > 0.1) _plate.radius = R;
    }
    if (self.layer.shadowOpacity > 0)   // 2.1.9: from the outline (no offscreen pass per frame)
        self.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:self.bounds cornerRadius:R].CGPath;
    if (_glassFill) {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        _glassFill.frame = self.bounds;
        _rim.frame = self.bounds;
        _rimMask.frame = self.bounds;
        _rimMask.path = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(self.bounds, 0.6, 0.6) cornerRadius:MAX(0, R - 0.6)].CGPath;
        [CATransaction commit];
    }
    if (_glass) {
        _glass.frame = self.bounds;
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        _rim.frame = self.bounds;
        _rimMask.frame = self.bounds;
        _rimMask.path = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(self.bounds, 0.6, 0.6) cornerRadius:MAX(0, R - 0.6)].CGPath;
        [CATransaction commit];
        [self sendSubviewToBack:_glass];
    }
    [self bringSubviewToFront:_content];
}
@end

BOOL CLDGlassUnder(UIView *card, CGFloat radius) {
    if (!card || CLDTheme.shared.design != CLDDesignGlass) return NO;
    CLDSurfaceView *glass = [[CLDSurfaceView alloc] initWithRadius:radius];
    glass.elevated = YES;   // its veil keeps the text readable over a busy video
    glass.frame = card.bounds;
    glass.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    glass.userInteractionEnabled = NO;
    [card insertSubview:glass atIndex:0];
    card.backgroundColor = UIColor.clearColor;
    return YES;
}
