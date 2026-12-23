// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDGlyph.h"
#import "CLDM3Motion.h"
#import "CLDSparkChip.h"
#import "CLDTheme.h"
#import "CLDShapes.h"

// A row's icon chip (0.85: per design system — the frame never changes):
//  Material 3   — the accent «spark» shape (as before);
//  Liquid Glass — a round accent-tinted lens with a light rim, white glyph;
//  Nothing UI   — no fill: a hairline ring, a monochrome glyph.
@implementation CLDSparkChip {
    CAShapeLayer *_mask;
    CAShapeLayer *_ring;
    UIImageView *_glyph;
    NSString *_symbol;
}
@synthesize glyph = _glyph;

- (instancetype)initWithSymbol:(NSString *)symbol soft:(BOOL)soft {
    if ((self = [super initWithFrame:CGRectZero])) {
        _soft = soft;
        _symbol = [symbol copy];
        _mask = [CAShapeLayer layer];
        self.layer.mask = _mask;
        _ring = [CAShapeLayer layer];
        _ring.fillColor = UIColor.clearColor.CGColor;
        _ring.name = @"cld.chipRing";
        [self.layer addSublayer:_ring];
        _glyph = [[UIImageView alloc] init];
        _glyph.contentMode = UIViewContentModeScaleAspectFit;
        _glyph.image = [UIImage cld_symbol:symbol ?: @"circle" size:19 weight:UIImageSymbolWeightRegular];
        [self addSubview:_glyph];
        [self applyTheme];
        // 2.1.45 (owner: «формы Material 3 в меню мода часто не под цвет акцента»): the shape took the accent once, when its
        // row was made; a new accent (or the adaptive interface's live one) left it in the old colour. It follows now.
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(applyTheme) name:@"CLDSettingsDidChangeNotification" object:nil];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(applyTheme) name:@"CLDAdaptiveDidChangeNotification" object:nil];
    }
    return self;
}

- (void)setSoft:(BOOL)soft { _soft = soft; [self applyTheme]; }
- (void)setSquircle:(BOOL)s { if (_squircle == s) return; _squircle = s; [self applyTheme]; }
- (void)setBare:(BOOL)b { if (_bare == b) return; _bare = b; [self applyTheme]; }
- (void)setBlock:(BOOL)b { if (_block == b) return; _block = b; [self applyTheme]; }
- (void)setCorner:(NSString *)c { _corner = [c copy]; [self applyTheme]; }
- (void)setDimmed:(BOOL)d { [self setDimmed:d animated:NO]; }
- (void)setDimmed:(BOOL)d animated:(BOOL)animated {
    if (_dimmed == d) return;
    _dimmed = d;
    if (!animated || CLDMenuCalm()) { [self applyTheme]; return; }
    [UIView animateWithDuration:0.28 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:^{ [self applyTheme]; } completion:nil];
}
- (void)setShapeKind:(NSInteger)k { _shapeKind = k; [self setNeedsLayout]; }

- (void)applyTheme {
    CLDTheme *t = CLDTheme.shared;
    switch (t.design) {
        case CLDDesignGlass:
            self.backgroundColor = [t.menuAccent colorWithAlphaComponent:_soft ? 0.22 : 0.42];
            _glyph.tintColor = UIColor.whiteColor;
            _ring.strokeColor = [UIColor colorWithWhite:1 alpha:0.35].CGColor;
            _ring.lineWidth = 1;
            break;
        case CLDDesignNothing:
            // 22.12 (Nothing mockups): a row's mark is a white disc with the picture in black (the page's colour); a switched-off
            // function's disc is a ring
            self.backgroundColor = _dimmed ? UIColor.clearColor : t.textPrimary;
            _glyph.tintColor = _dimmed ? t.textPrimary : t.bg;
            _ring.strokeColor = (_dimmed ? t.textPrimary : UIColor.clearColor).CGColor;
            _ring.lineWidth = 1.6;
            break;
        default:
            self.backgroundColor = _soft ? [t.menuAccent colorWithAlphaComponent:0.32] : t.menuAccent;
            _glyph.tintColor     = _soft ?  t.menuAccent : [t inkOn:t.menuAccent];   // 19.12 (332369): ink from the fill
            if (_squircle) {
                self.backgroundColor = _dimmed ? [t.textPrimary colorWithAlphaComponent:0.09] : t.accentPillBg;
                _glyph.tintColor = _dimmed ? t.textMuted : [t inkOn:t.accentPillBg];
            }
            if (_block) {   // 23.12 (the design package): a 40 pt block of the container tone, the picture 26 in the primary one
                self.backgroundColor = [t role:CLDRolePrimaryContainer];
                _glyph.tintColor = [t role:CLDRolePrimary];
                UIImage *whole = _corner ? [UIImage cld_block:_symbol corner:_corner] : [UIImage cld_glyph:_symbol box:26];
                if (whole) _glyph.image = whole;
            }
            _ring.lineWidth = 0;
            _ring.strokeColor = UIColor.clearColor.CGColor;
            break;
    }
    if (_bare && !(_block && t.design == CLDDesignMaterial) && t.design != CLDDesignNothing) {   // 21.12: the reference's row icon — the picture alone, in the accent
        self.backgroundColor = UIColor.clearColor;
        _glyph.tintColor = t.design == CLDDesignGlass ? t.listTint : (_dimmed ? t.textMuted : t.menuAccent);   // 23.12: Liquid Glass — a SwiftUI Label's tinted icon
        _ring.lineWidth = 0;
        _ring.strokeColor = UIColor.clearColor.CGColor;
    }
    [self setNeedsLayout];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window) [self applyTheme];   // a row kept from before shows the accent of now
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CLDDesign d = CLDTheme.shared.design;
    UIBezierPath *shape = [UIBezierPath bezierPathWithOvalInRect:CGRectInset(self.bounds, 2, 2)];
    if (d == CLDDesignMaterial) {
        // 2.1.8 (owner: «в меню мода иконки разделов обрезаются, формы Material 3 обрезаются»): the shapes keep 1.5 pt
        // off the chip's edge (a parent's clip no longer shaves the lobes), the deep four-lobe one is shallower, and the
        // glyph below fits inside the shape's inner circle.
        static const NSInteger lobes[] = { 8, 9, 4, 8, 6, 12 };
        static const CGFloat amps[] = { 0.09, 0.06, 0.11, 0.08, 0.09, 0.045 };
        NSInteger k = _shapeKind >= 0 && _shapeKind <= 5 ? _shapeKind : 0;
        CGRect r = CGRectInset(self.bounds, 1.5, 1.5);
        shape = k == 0 ? [CLDShapes chipSparkInRect:r] : [CLDShapes sparkPathInRect:r lobes:lobes[k] amplitude:amps[k]];
        if (_block) {
            self.layer.mask = nil;
            self.layer.cornerRadius = self.bounds.size.width * 13 / 40;
            CGFloat g = _corner && _glyph.image.size.width >= 40 ? self.bounds.size.width : self.bounds.size.width * 26 / 40;
            _ring.path = nil;
            _glyph.frame = CGRectMake((self.bounds.size.width - g) / 2, (self.bounds.size.height - g) / 2, g, g);
            return;
        }
        if (_squircle) shape = [UIBezierPath bezierPathWithRoundedRect:self.bounds cornerRadius:self.bounds.size.width * 0.29];
    }
    // 22.12: the bare picture needs no mask — a mask is an off-screen pass for every row on screen
    BOOL masked = !(_bare && d != CLDDesignNothing);
    if (masked != (self.layer.mask != nil)) self.layer.mask = masked ? _mask : nil;
    _mask.path = shape.CGPath;
    _ring.frame = self.bounds;
    _ring.path = d == CLDDesignMaterial ? nil : [UIBezierPath bezierPathWithOvalInRect:CGRectInset(self.bounds, 2.6, 2.6)].CGPath;
    CGFloat g = self.bounds.size.width * (d == CLDDesignNothing ? 0.44 : d == CLDDesignMaterial ? (_squircle ? 0.54 : 0.42) : 0.5);
    if (_bare && d != CLDDesignNothing) { g = MIN(24, self.bounds.size.width); }
    _glyph.frame = CGRectMake((self.bounds.size.width - g) / 2, (self.bounds.size.height - g) / 2, g, g);
}
@end
