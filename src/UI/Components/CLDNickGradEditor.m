// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDNickGradEditor.h"
#import "CLDTheme.h"
#import "CLDLoc.h"

static NSString *CLDHexOf(UIColor *c) {
    CGFloat r = 0, g = 0, b = 0, a = 0;
    [c getRed:&r green:&g blue:&b alpha:&a];
    return [NSString stringWithFormat:@"#%02X%02X%02X", (int)lround(r * 255), (int)lround(g * 255), (int)lround(b * 255)];
}
static UIColor *CLDColorOf(NSString *hex) {
    unsigned v = 0;
    if (hex.length == 7) [[NSScanner scannerWithString:[hex substringFromIndex:1]] scanHexInt:&v];
    return [CLDTheme colorFromHex:v];
}

@implementation CLDNickGradEditor {
    NSString *_nick;
    NSMutableArray<UIColor *> *_colors;   // 2 or 3
    NSInteger _well;                      // the well being painted
    double _secs;
    UILabel *_preview, *_speedLabel;
    CAGradientLayer *_band;
    UIView *_previewBox;
    NSMutableArray<UIButton *> *_wells;
    UIButton *_third;
    NSMutableArray<UIButton *> *_swatches;
    UIView *_hue;
    CAGradientLayer *_hueLayer;
    UISlider *_speed;
    UIButton *_save, *_reset;
}

- (instancetype)initWithNick:(NSString *)nick gradient:(NSDictionary *)g {
    if (!(self = [super initWithFrame:CGRectMake(0, 0, 320, 356)])) return nil;
    CLDTheme *t = CLDTheme.shared;
    _nick = nick.length ? nick : @"skytok";
    _colors = [NSMutableArray array];
    for (id h in [g[@"c"] isKindOfClass:NSArray.class] ? g[@"c"] : @[]) if ([h isKindOfClass:NSString.class]) [_colors addObject:CLDColorOf(h)];
    if (_colors.count < 2) _colors = [@[[CLDTheme colorFromHex:0x7DD3FC], [CLDTheme colorFromHex:0xC084FC]] mutableCopy];
    while (_colors.count > 3) [_colors removeLastObject];
    _secs = [g[@"s"] respondsToSelector:@selector(doubleValue)] ? [g[@"s"] doubleValue] : 2.6;

    _previewBox = [UIView new];
    _previewBox.backgroundColor = [t.textPrimary colorWithAlphaComponent:0.05];
    _previewBox.layer.cornerRadius = 16;
    _previewBox.layer.cornerCurve = kCACornerCurveContinuous;
    _previewBox.clipsToBounds = YES;
    [self addSubview:_previewBox];
    _preview = [UILabel new];
    _preview.text = [@"@" stringByAppendingString:_nick];
    _preview.font = [UIFont systemFontOfSize:22 weight:UIFontWeightBold];
    _preview.textAlignment = NSTextAlignmentCenter;
    _band = [CAGradientLayer layer];
    _band.name = @"cld.nickPreview";
    _band.startPoint = CGPointMake(0, 0.5);
    _band.endPoint = CGPointMake(1, 0.5);
    [_previewBox.layer addSublayer:_band];
    _band.mask = _preview.layer;

    _wells = [NSMutableArray array];
    for (NSInteger i = 0; i < 3; i++) {
        UIButton *w = [UIButton buttonWithType:UIButtonTypeCustom];
        w.tag = i;
        w.layer.cornerRadius = 18;
        w.layer.borderWidth = 3;
        [w addTarget:self action:@selector(wellTapped:) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:w];
        [_wells addObject:w];
    }
    _third = [UIButton buttonWithType:UIButtonTypeSystem];
    _third.titleLabel.font = [t bodyFontOfSize:14 weight:UIFontWeightSemibold];
    _third.tintColor = t.accentPillFg;
    _third.backgroundColor = t.accentPillBg;
    _third.layer.cornerRadius = 18;
    [_third addTarget:self action:@selector(thirdTapped) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:_third];

    _swatches = [NSMutableArray array];
    for (NSNumber *hex in @[@0xFF5A5F, @0xFF9F43, @0xFFD65A, @0x6EE7B7, @0x34D399, @0x22D3EE, @0x60A5FA, @0x818CF8,
                            @0xC084FC, @0xF472B6, @0xFFFFFF, @0x94A3B8]) {
        UIButton *s = [UIButton buttonWithType:UIButtonTypeCustom];
        s.backgroundColor = [CLDTheme colorFromHex:hex.unsignedIntValue];
        s.layer.cornerRadius = 13;
        s.layer.borderWidth = 1;
        s.layer.borderColor = [t.textPrimary colorWithAlphaComponent:0.12].CGColor;
        [s addTarget:self action:@selector(swatchTapped:) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:s];
        [_swatches addObject:s];
    }
    _hue = [UIView new];
    _hue.layer.cornerRadius = 12;
    _hue.clipsToBounds = YES;
    _hueLayer = [CAGradientLayer layer];
    _hueLayer.name = @"cld.hue";
    _hueLayer.startPoint = CGPointMake(0, 0.5);
    _hueLayer.endPoint = CGPointMake(1, 0.5);
    NSMutableArray *hues = [NSMutableArray array];
    for (int i = 0; i <= 12; i++) [hues addObject:(id)[UIColor colorWithHue:i / 12.0 saturation:0.75 brightness:1 alpha:1].CGColor];
    _hueLayer.colors = hues;
    [_hue.layer addSublayer:_hueLayer];
    [_hue addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(huePicked:)]];
    [_hue addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(huePicked:)]];
    [self addSubview:_hue];

    _speedLabel = [UILabel new];
    _speedLabel.font = [t bodyFontOfSize:14 weight:UIFontWeightMedium];
    _speedLabel.textColor = t.textMuted;
    [self addSubview:_speedLabel];
    _speed = [UISlider new];
    _speed.minimumValue = 0;
    _speed.maximumValue = 10;
    _speed.value = (float)MIN(10, MAX(0, _secs));
    _speed.minimumTrackTintColor = t.accentBright;
    [_speed addTarget:self action:@selector(speedChanged) forControlEvents:UIControlEventValueChanged];
    [self addSubview:_speed];

    _save = [self pill:CLDL(@"Сохранить") filled:YES action:@selector(saveTapped)];
    _reset = [self pill:CLDL(@"Как у значка") filled:NO action:@selector(resetTapped)];
    [self refresh];
    return self;
}

- (UIButton *)pill:(NSString *)title filled:(BOOL)filled action:(SEL)sel {
    CLDTheme *t = CLDTheme.shared;
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:title forState:UIControlStateNormal];
    b.titleLabel.font = [t bodyFontOfSize:15 weight:UIFontWeightSemibold];
    [b setTitleColor:filled ? t.controlOnFg : t.accentPillFg forState:UIControlStateNormal];
    b.backgroundColor = filled ? t.controlOn : t.accentPillBg;
    b.layer.cornerRadius = 20;
    [b addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:b];
    return b;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width, y = 0;
    _previewBox.frame = CGRectMake(0, y, W, 64);
    _preview.frame = _previewBox.bounds;
    [self placeBand];
    y += 76;
    CGFloat x = 0;
    for (NSUInteger i = 0; i < 3; i++) {
        UIButton *w = _wells[i];
        w.hidden = i >= _colors.count;
        if (w.hidden) continue;
        w.frame = CGRectMake(x, y, 36, 36);
        x += 46;
    }
    [_third setTitle:_colors.count == 3 ? CLDL(@"Убрать третий") : CLDL(@"+ третий цвет") forState:UIControlStateNormal];
    CGFloat tw = [_third sizeThatFits:CGSizeMake(200, 36)].width + 28;
    _third.frame = CGRectMake(W - tw, y, tw, 36);
    y += 48;
    NSUInteger per = 6;
    CGFloat sw = 26, gap = (W - per * sw) / (per - 1);
    for (NSUInteger i = 0; i < _swatches.count; i++)
        _swatches[i].frame = CGRectMake((i % per) * (sw + gap), y + (i / per) * (sw + 10), sw, sw);
    y += 2 * (sw + 10) + 4;
    _hue.frame = CGRectMake(0, y, W, 24);
    _hueLayer.frame = _hue.bounds;
    y += 36;
    _speedLabel.frame = CGRectMake(0, y, W, 18);
    y += 20;
    _speed.frame = CGRectMake(0, y, W, 30);
    y += 42;
    CGFloat bw = (W - 8) / 2;
    _save.frame = CGRectMake(0, y, bw, 40);
    _reset.frame = CGRectMake(bw + 8, y, bw, 40);
}

- (void)placeBand {
    CGFloat W = _previewBox.bounds.size.width, H = _previewBox.bounds.size.height;
    if (W < 1) return;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    CGFloat period = MAX(80, [_preview sizeThatFits:CGSizeMake(W, H)].width);
    NSMutableArray *cycle = [NSMutableArray array];
    for (UIColor *c in _colors) [cycle addObject:(id)c.CGColor];
    NSMutableArray *strip = [NSMutableArray array];
    for (int k = 0; k < 3; k++) [strip addObjectsFromArray:cycle];
    [strip addObject:cycle.firstObject];
    _band.colors = strip;
    _band.anchorPoint = CGPointMake(0, 0.5);
    _band.bounds = CGRectMake(0, 0, MAX(W, period) + period * 2, H);
    _band.position = CGPointMake(-period, H / 2);
    _preview.frame = CGRectMake(period, 0, W, H);   // the mask lies over the box's middle while the strip slides
    _preview.layer.frame = CGRectMake(period, 0, W, H);
    [CATransaction commit];
    [_band removeAnimationForKey:@"flow"];
    if (_secs > 0.05) {
        CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"position.x"];
        a.fromValue = @(-period);
        a.toValue = @0;
        a.duration = MAX(0.4, _secs);
        a.repeatCount = HUGE_VALF;
        [_band addAnimation:a forKey:@"flow"];
        CABasicAnimation *m = [CABasicAnimation animationWithKeyPath:@"position.x"];   // the letters stay still
        m.fromValue = @(period + W / 2);
        m.toValue = @(W / 2);
        m.duration = a.duration;
        m.repeatCount = HUGE_VALF;
        [_preview.layer addAnimation:m forKey:@"flow"];
    } else [_preview.layer removeAnimationForKey:@"flow"];
}

- (void)refresh {
    CLDTheme *t = CLDTheme.shared;
    for (NSUInteger i = 0; i < _wells.count; i++) {
        UIButton *w = _wells[i];
        if (i < _colors.count) w.backgroundColor = _colors[i];
        w.layer.borderColor = ((NSInteger)i == _well ? t.textPrimary : [t.textPrimary colorWithAlphaComponent:0.12]).CGColor;
    }
    _speedLabel.text = _speed.value < 0.3 ? CLDL(@"Перелив: без движения")
                     : [NSString stringWithFormat:CLDL(@"Перелив: один круг за %.1f с"), _speed.value];
    [self setNeedsLayout];
}

- (void)wellTapped:(UIButton *)w {
    _well = w.tag;
    [[UISelectionFeedbackGenerator new] selectionChanged];
    [self refresh];
}
- (void)thirdTapped {
    if (_colors.count == 3) { [_colors removeLastObject]; if (_well > 1) _well = 1; }
    else { [_colors addObject:[CLDTheme colorFromHex:0xF472B6]]; _well = 2; }
    [self refresh];
}
- (void)paint:(UIColor *)c {
    if (_well >= (NSInteger)_colors.count) _well = 0;
    _colors[(NSUInteger)_well] = c;
    [self refresh];
}
- (void)swatchTapped:(UIButton *)s { [[UISelectionFeedbackGenerator new] selectionChanged]; [self paint:s.backgroundColor]; }
- (void)huePicked:(UIGestureRecognizer *)g {
    CGFloat x = MIN(1, MAX(0, [g locationInView:_hue].x / MAX(1, _hue.bounds.size.width)));
    [self paint:[UIColor colorWithHue:x saturation:0.75 brightness:1 alpha:1]];
}
- (void)speedChanged {
    _secs = _speed.value < 0.3 ? 0 : _speed.value;
    [self refresh];
}
- (void)saveTapped {
    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
    NSMutableArray *hex = [NSMutableArray array];
    for (UIColor *c in _colors) [hex addObject:CLDHexOf(c)];
    if (self.onSave) self.onSave(@{ @"c": hex, @"s": @(round(_secs * 10) / 10) });
}
- (void)resetTapped {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    if (self.onSave) self.onSave(nil);
}
@end
