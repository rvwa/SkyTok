// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDRowView.h"
#import "CLDSparkChip.h"
#import "CLDTheme.h"
#import "CLDShapes.h"

// The menu's switch. 0.85: one per design system, drawn in the same 34 pt control (its touch area never
// changes; the drawing may reach a little past it):
//  Material 3   — the scalloped seal (0.42): filled with the accent and a check when on, an outline when off;
//  Liquid Glass — iOS 26's switch: a capsule track (accent when on, frosted when off) and a glass knob
//                 with a light rim that stretches while the finger holds it and springs across;
//  Nothing UI   — a monochrome pill outline with a dot: on, the pill fills with ink and the dot turns
//                 paper-coloured; the dot travels with a precise, damped ease.
@interface CLDSealToggle : UIControl
@property (nonatomic, getter=isOn) BOOL on;
- (void)setOn:(BOOL)on animated:(BOOL)animated;
@end

@implementation CLDSealToggle {
    CAShapeLayer *_seal;
    UIImageView *_check;
    CAShapeLayer *_track;       // glass / nothing
    UIView *_knob;              // glass / nothing
    CAGradientLayer *_knobRim;
    BOOL _pressed;
    NSInteger _builtFor;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _builtFor = -1;
        _seal = [CAShapeLayer layer];
        _seal.lineWidth = 2;
        [self.layer addSublayer:_seal];
        _check = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"checkmark"
                    withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:12 weight:UIImageSymbolWeightBlack]]];
        _check.contentMode = UIViewContentModeCenter;
        _check.userInteractionEnabled = NO;
        [self addSubview:_check];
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
        [self addTarget:self action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
    }
    return self;
}
- (CGSize)intrinsicContentSize { return CGSizeMake(30, 30); }

// Track and knob rectangles (self coordinates; they may extend past the 34 pt control).
- (CGRect)trackRect {
    CLDDesign d = CLDTheme.shared.design;
    CGSize s = d == CLDDesignGlass ? CGSizeMake(46, 28) : CGSizeMake(42, 24);
    CGRect b = self.bounds;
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
    CGFloat dsz = on ? 12 : 9, inset = (t.size.height - dsz) / 2;   // Nothing: a dot
    CGFloat x = on ? CGRectGetMaxX(t) - inset - dsz - 2 : CGRectGetMinX(t) + inset + 2;
    return CGRectMake(x, CGRectGetMidY(t) - dsz / 2, dsz, dsz);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _seal.frame = self.bounds;
    _seal.path = [CLDShapes sparkPathInRect:CGRectInset(self.bounds, 3, 3) lobes:10 amplitude:0.08].CGPath;
    _check.frame = self.bounds;
    [self paint];
}

- (void)paint {
    CLDTheme *t = CLDTheme.shared;
    CLDDesign d = t.design;
    BOOL seal = d == CLDDesignMaterial;
    _seal.hidden = !seal;
    _check.hidden = !seal;
    _track.hidden = seal;
    _knob.hidden = seal;
    _builtFor = d;
    if (seal) {
        _seal.fillColor = self.on ? t.accentBright.CGColor : UIColor.clearColor.CGColor;
        _seal.strokeColor = (self.on ? t.accentBright : [t.textMuted colorWithAlphaComponent:0.6]).CGColor;
        _check.tintColor = t.bg;
        _check.alpha = self.on ? 1 : 0;
        return;
    }
    CGRect tr = [self trackRect];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _track.frame = self.bounds;
    _track.path = [UIBezierPath bezierPathWithRoundedRect:tr cornerRadius:tr.size.height / 2].CGPath;
    if (d == CLDDesignGlass) {
        _track.fillColor = (self.on ? [t.accentBright colorWithAlphaComponent:0.95] : [UIColor colorWithWhite:1 alpha:0.16]).CGColor;
        _track.strokeColor = [UIColor colorWithWhite:1 alpha:self.on ? 0.25 : 0.22].CGColor;
        _track.lineWidth = 1;
        _knob.backgroundColor = [UIColor colorWithWhite:1 alpha:_pressed ? 0.72 : 0.97];
        _knob.layer.shadowColor = UIColor.blackColor.CGColor;
        _knob.layer.shadowOpacity = 0.28;
        _knob.layer.shadowRadius = 4;
        _knob.layer.shadowOffset = CGSizeMake(0, 2);
        _knobRim.hidden = NO;
        _knobRim.colors = @[ (id)[UIColor colorWithWhite:1 alpha:0.9].CGColor, (id)[UIColor colorWithWhite:1 alpha:0.0].CGColor ];
    } else {
        UIColor *ink = t.textPrimary;
        _track.fillColor = (self.on ? ink : UIColor.clearColor).CGColor;
        _track.strokeColor = (self.on ? ink : [ink colorWithAlphaComponent:0.55]).CGColor;
        _track.lineWidth = 1.4;
        _knob.backgroundColor = self.on ? t.bg : [ink colorWithAlphaComponent:0.85];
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
}

- (void)setOn:(BOOL)on { [self setOn:on animated:NO]; }
- (void)setOn:(BOOL)on animated:(BOOL)animated {
    _on = on;
    CLDDesign d = CLDTheme.shared.design;
    BOOL reduce = UIAccessibilityIsReduceMotionEnabled();
    if (!animated || reduce || d == CLDDesignMaterial) {
        [self paint];
        if (!animated || reduce || d != CLDDesignMaterial) return;
        self.transform = CGAffineTransformMakeScale(0.7, 0.7);
        [UIView animateWithDuration:0.45 delay:0 usingSpringWithDamping:0.45 initialSpringVelocity:0.8 options:0
                         animations:^{ self.transform = CGAffineTransformIdentity; } completion:nil];
        return;
    }
    // The track colour cross-fades (layer action), the knob travels.
    [CATransaction begin];
    [CATransaction setAnimationDuration:d == CLDDesignGlass ? 0.3 : 0.22];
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
- (void)paintTrackOnly {
    CLDTheme *t = CLDTheme.shared;
    if (t.design == CLDDesignGlass) {
        _track.fillColor = (self.on ? [t.accentBright colorWithAlphaComponent:0.95] : [UIColor colorWithWhite:1 alpha:0.16]).CGColor;
    } else {
        UIColor *ink = t.textPrimary;
        _track.fillColor = (self.on ? ink : UIColor.clearColor).CGColor;
        _track.strokeColor = (self.on ? ink : [ink colorWithAlphaComponent:0.55]).CGColor;
    }
}
- (void)paintKnobOnly {
    CLDTheme *t = CLDTheme.shared;
    CGRect kr = [self knobRectOn:self.on];
    _knob.bounds = CGRectMake(0, 0, kr.size.width, kr.size.height);
    _knob.center = CGPointMake(CGRectGetMidX(kr), CGRectGetMidY(kr));
    _knob.layer.cornerRadius = kr.size.height / 2;
    if (t.design == CLDDesignNothing) _knob.backgroundColor = self.on ? t.bg : [t.textPrimary colorWithAlphaComponent:0.85];
    else _knob.backgroundColor = [UIColor colorWithWhite:1 alpha:_pressed ? 0.72 : 0.97];
    _knobRim.frame = _knob.bounds;
    _knobRim.cornerRadius = kr.size.height / 2;
}

// Held: the glass knob grows and goes clearer (Apple's «lifted» glass); Nothing: a small, exact press.
- (void)setPressedLook:(BOOL)p {
    if (_pressed == p) return;
    _pressed = p;
    CLDDesign d = CLDTheme.shared.design;
    if (d == CLDDesignMaterial || UIAccessibilityIsReduceMotionEnabled()) return;
    if (d == CLDDesignGlass) {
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
    [self setOn:!self.on animated:YES];
    [self sendActionsForControlEvents:UIControlEventValueChanged];
}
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

@implementation CLDRowView {
    CLDRowTrailing _trailing;
    CLDSparkChip *_chip;
    UILabel *_title, *_subtitle, *_valueLabel;
    CLDSealToggle *_toggle;
    UIImageView *_chevron;
    UIView *_separator;
    UIView *_highlight;
    UIButton *_info;
}

- (instancetype)initWithSymbol:(NSString *)symbol
                         title:(NSString *)title
                      subtitle:(NSString *)subtitle
                      trailing:(CLDRowTrailing)trailing {
    if ((self = [super initWithFrame:CGRectZero])) {
        _trailing = trailing;
        _symbolName = [symbol copy];

        _highlight = [[UIView alloc] init];
        _highlight.alpha = 0;
        _highlight.userInteractionEnabled = NO;
        [self addSubview:_highlight];

        _chip = [[CLDSparkChip alloc] initWithSymbol:symbol soft:NO];
        [self addSubview:_chip];

        // 0.85: text written for Material 3 names the design system chosen now.
        title = [CLDTheme styled:title]; subtitle = [CLDTheme styled:subtitle];
        _title = [UILabel new]; _title.text = title;
        _subtitle = [UILabel new]; _subtitle.text = subtitle;
        [self addSubview:_title];
        if (subtitle.length) [self addSubview:_subtitle];

        if (trailing == CLDTrailingToggle) {
            _toggle = [CLDSealToggle new];
            [_toggle addTarget:self action:@selector(toggleChanged) forControlEvents:UIControlEventValueChanged];
            [self addSubview:_toggle];
            if (subtitle.length) {
                _info = [UIButton buttonWithType:UIButtonTypeSystem];
                [_info setImage:[UIImage systemImageNamed:@"info.circle" withConfiguration:
                                 [UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
                _info.alpha = 0;
                _info.accessibilityLabel = subtitle;
                [_info addTarget:self action:@selector(infoTapped) forControlEvents:UIControlEventTouchUpInside];
                [self addSubview:_info];
            }
        }
        if (trailing == CLDTrailingValueChevron) {
            _valueLabel = [UILabel new];
            _valueLabel.textAlignment = NSTextAlignmentRight;
            [self addSubview:_valueLabel];
        }
        if (trailing == CLDTrailingChevron || trailing == CLDTrailingValueChevron) {
            _chevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"]];
            _chevron.contentMode = UIViewContentModeScaleAspectFit;
            [self addSubview:_chevron];
        }

        _separator = [[UIView alloc] init];
        [self addSubview:_separator];

        [self addTarget:self action:@selector(touchDown) forControlEvents:UIControlEventTouchDown];
        [self addTarget:self action:@selector(touchUp)   forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
        [self addTarget:self action:@selector(fire)      forControlEvents:UIControlEventTouchUpInside];

        [self applyTheme];
    }
    return self;
}

- (void)setValue:(NSString *)value { _value = [value copy]; _valueLabel.text = value; }
- (void)setPreview:(UIView *)preview {
    [_preview removeFromSuperview];
    _preview = preview;
    preview.userInteractionEnabled = NO;
    if (preview) [self addSubview:preview];
    [self setNeedsLayout];
}
- (void)infoTapped {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    if (self.onInfo) self.onInfo();
}
// ON + a subtitle: the subtitle folds into ⓘ.
- (BOOL)folded { return _info && _toggle.isOn; }
- (CLDRowTrailing)trailingKind { return _trailing; }
- (BOOL)isOn { return _toggle.isOn; }
- (NSString *)titleText { return _title.text; }
- (NSString *)subtitleText { return _subtitle.text; }
- (void)setOn:(BOOL)on { [_toggle setOn:on animated:NO]; [self setNeedsLayout]; }
- (void)setShowSeparator:(BOOL)show { _showSeparator = show; _separator.hidden = !show; }

- (void)toggleChanged {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    if (_info) {
        [self setNeedsLayout];
        [UIView animateWithDuration:0.42 delay:0 usingSpringWithDamping:0.82 initialSpringVelocity:0.4
                            options:UIViewAnimationOptionBeginFromCurrentState animations:^{ [self layoutIfNeeded]; } completion:nil];
    }
    if (self.onToggle) self.onToggle(_toggle.isOn);
}
- (void)fire {
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
    if (_toggle && !self.onTap) { [_toggle setOn:!_toggle.isOn animated:YES]; [self toggleChanged]; return; }
    if (self.onTap) self.onTap();
}

// Press (0.85): Material — a soft highlight; Liquid Glass — the row also gives a little under the finger
// and springs back; Nothing — an exact, quick dip. The row's frame stays: only a transform.
- (void)touchDown {
    CLDDesign d = CLDTheme.shared.design;
    BOOL reduce = UIAccessibilityIsReduceMotionEnabled();
    [UIView animateWithDuration:d == CLDDesignNothing ? 0.08 : 0.12 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{
        self->_highlight.alpha = 1;
        if (!reduce && d != CLDDesignMaterial) self.transform = CGAffineTransformMakeScale(d == CLDDesignGlass ? 0.975 : 0.985, d == CLDDesignGlass ? 0.975 : 0.985);
    } completion:nil];
}
- (void)touchUp {
    CLDDesign d = CLDTheme.shared.design;
    if (d == CLDDesignGlass) {
        [UIView animateWithDuration:0.45 delay:0 usingSpringWithDamping:0.6 initialSpringVelocity:0.5
                            options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                         animations:^{ self->_highlight.alpha = 0; self.transform = CGAffineTransformIdentity; } completion:nil];
        return;
    }
    [UIView animateWithDuration:d == CLDDesignNothing ? 0.16 : 0.2 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:^{ self->_highlight.alpha = 0; self.transform = CGAffineTransformIdentity; } completion:nil];
}

- (void)applyTheme {
    CLDTheme *t = CLDTheme.shared;
    [_chip applyTheme];
    _highlight.backgroundColor = t.design == CLDDesignNothing ? [t.textPrimary colorWithAlphaComponent:0.06]
                               : [UIColor colorWithWhite:1 alpha:t.design == CLDDesignGlass ? 0.10 : 0.06];
    _highlight.layer.cornerRadius = t.design == CLDDesignMaterial ? 0 : 12;
    _highlight.layer.cornerCurve = kCACornerCurveContinuous;
    _title.font = [t bodyFontOfSize:15 weight:UIFontWeightSemibold];
    _title.textColor = t.textPrimary;
    _subtitle.font = [t bodyFontOfSize:12.5 weight:UIFontWeightRegular];
    _subtitle.textColor = t.textMuted;
    _valueLabel.font = [t bodyFontOfSize:14 weight:UIFontWeightRegular];
    _valueLabel.textColor = t.textMuted;
    [_toggle setNeedsLayout];
    _chevron.tintColor = t.textMuted;
    _info.tintColor = t.accentBright;
    _separator.backgroundColor = t.design == CLDDesignMaterial ? [UIColor colorWithWhite:1 alpha:0.06] : t.hairline;
    _title.font = t.design == CLDDesignNothing ? [t bodyFontOfSize:15 weight:UIFontWeightMedium] : _title.font;
    _info.tintColor = t.design == CLDDesignNothing ? t.textPrimary : t.accentBright;
    [_toggle setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CLDTheme *t = CLDTheme.shared;
    CGFloat W = self.bounds.size.width, H = self.bounds.size.height, pad = 15, chip = t.chipSize;

    _highlight.frame = self.bounds;
    _separator.frame = CGRectMake(pad + chip + 14, 0, W - (pad + chip + 14), 1.0 / UIScreen.mainScreen.scale);
    _chip.frame = CGRectMake(pad, (H - chip) / 2, chip, chip);

    CGFloat rightX = W - pad;
    if (_toggle)   { _toggle.frame = CGRectMake(rightX - 34, (H - 34) / 2, 34, 34); rightX -= 46; }
    if (_chevron)  { _chevron.frame = CGRectMake(rightX - 9, (H - 15) / 2, 9, 15); rightX -= 22; }
    if (_preview) {
        CGSize ps = _preview.bounds.size;
        if (ps.width < 1) ps = CGSizeMake(44, 26);
        _preview.frame = CGRectMake(rightX - ps.width, (H - ps.height) / 2, ps.width, ps.height);
        rightX -= ps.width + 8;
    }
    if (_valueLabel) {
        CGFloat vx = MIN(W / 2, rightX - 40);
        _valueLabel.frame = CGRectMake(vx, (H - 20) / 2, rightX - vx - 6, 20);
        rightX = vx;
    }

    CGFloat textX = pad + chip + 14;
    CGFloat textW = rightX - textX - 6;
    BOOL fold = [self folded];
    if (_subtitle.superview && !fold) {
        _title.frame = CGRectMake(textX, H / 2 - 19, textW, 19);
        // 0.71 (owner's photo: the text of a switched-off row ran onto its icon): a frame set while
        // the folded scale was still on came out wider — identity first, then the frame.
        _subtitle.transform = CGAffineTransformIdentity;
        _subtitle.frame = CGRectMake(textX, H / 2 + 1, textW, 16);
        _subtitle.alpha = 1;
        _info.alpha = 0;
        _info.transform = CGAffineTransformMakeScale(0.4, 0.4);
    } else {
        CGFloat tw = _info ? MIN(textW - 26, ceil([_title sizeThatFits:CGSizeMake(textW, 20)].width)) : textW;
        _title.frame = CGRectMake(textX, (H - 20) / 2, tw, 20);
        if (_subtitle.superview) {   // folded: the subtitle melts into the ⓘ
            _subtitle.transform = CGAffineTransformIdentity;
            _subtitle.frame = CGRectMake(textX, H / 2 + 1, textW, 16);
            _subtitle.alpha = 0;
            _subtitle.transform = CGAffineTransformMakeScale(0.85, 0.85);
        }
        _info.alpha = 1;
        _info.transform = CGAffineTransformIdentity;
    }
    if (_info) _info.frame = CGRectMake(CGRectGetMaxX(_title.frame) + 4, (H - 24) / 2, 24, 24);
}
@end
