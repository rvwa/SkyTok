// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// 2.1.55 (owner: «выбор своего градиента сделай удобнее, возможность пресеты делать и сохранять, не две функции «2–3 цвета»,
// а удобнее; выбор цветов удобнее»): one editor under its row —
//   • the nickname flowing in the chosen colours (a text layer masks the colours; the colours slide under it);
//   • presets: ready ones and the user's own (tap = take it, hold your own = delete), «Сохранить как пресет»;
//   • the colours as one row of circles: tap one to paint it, «+» adds a colour (up to three), hold one to remove it;
//   • two strips paint the chosen circle: the hue, then how light or deep it is;
//   • the speed as four steps: still, slow, middle, fast.
#import "CLDNickGradEditor.h"
#import "CLDTheme.h"
#import "CLDLoc.h"
#import "CLDSettings.h"

static NSString *CLDHexOf(UIColor *c) {
    CGFloat r = 0, g = 0, b = 0, a = 0;
    [c getRed:&r green:&g blue:&b alpha:&a];
    return [NSString stringWithFormat:@"#%02X%02X%02X", (int)lround(MIN(1, MAX(0, r)) * 255), (int)lround(MIN(1, MAX(0, g)) * 255), (int)lround(MIN(1, MAX(0, b)) * 255)];
}
static UIColor *CLDColorOf(NSString *hex) {
    unsigned v = 0;
    if ([hex isKindOfClass:NSString.class] && hex.length == 7) [[NSScanner scannerWithString:[hex substringFromIndex:1]] scanHexInt:&v];
    return [CLDTheme colorFromHex:v];
}
static NSArray<NSDictionary *> *CLDBuiltInPresets(void) {
    return @[
        @{@"n": CLDL(@"Небо"),    @"c": @[@"#7DD3FC", @"#C084FC"], @"s": @3},
        @{@"n": CLDL(@"Закат"),   @"c": @[@"#FF9F43", @"#FF5A8A", @"#8B5CF6"], @"s": @3},
        @{@"n": CLDL(@"Мята"),    @"c": @[@"#6EE7B7", @"#22D3EE"], @"s": @3},
        @{@"n": CLDL(@"Огонь"),   @"c": @[@"#FFD65A", @"#FF5A1F"], @"s": @1.5},
        @{@"n": CLDL(@"Лёд"),     @"c": @[@"#FFFFFF", @"#93C5FD"], @"s": @6},
        @{@"n": CLDL(@"Неон"),    @"c": @[@"#22D3EE", @"#F472B6", @"#A3E635"], @"s": @1.5},
        @{@"n": CLDL(@"Сакура"),  @"c": @[@"#FBCFE8", @"#F472B6"], @"s": @6},
    ];
}
static NSArray<NSDictionary *> *CLDOwnPresets(void) {
    id v = [CLDSettings.shared objectForKey:@"nick.gradPresets"];
    return [v isKindOfClass:NSArray.class] ? v : @[];
}
static const double kSpeeds[4] = {0, 6, 3, 1.5};

@implementation CLDNickGradEditor {
    NSString *_nick;
    NSMutableArray<UIColor *> *_colors;   // 2 or 3
    NSInteger _well;
    double _secs;
    CGFloat _hue;
    UIView *_previewBox;
    CALayer *_holder;            // masked by the text, holds the sliding colours
    CAGradientLayer *_band;
    CATextLayer *_text;
    UIScrollView *_presets;
    NSMutableArray<UIButton *> *_wells;
    UIButton *_add;
    UIView *_hueStrip, *_toneStrip;
    CAGradientLayer *_hueLayer, *_toneLayer;
    UIView *_hueMark, *_toneMark;
    UISegmentedControl *_speed;
    UIButton *_save, *_reset, *_keep;
    UILabel *_presetTitle, *_colorTitle, *_speedTitle;
}

- (instancetype)initWithNick:(NSString *)nick gradient:(NSDictionary *)g {
    if (!(self = [super initWithFrame:CGRectMake(0, 0, 320, 410)])) return nil;
    CLDTheme *t = CLDTheme.shared;
    _nick = nick.length ? nick : @"skytok";
    _colors = [NSMutableArray array];
    for (id h in [g[@"c"] isKindOfClass:NSArray.class] ? g[@"c"] : @[]) [_colors addObject:CLDColorOf(h)];
    if (_colors.count < 2) _colors = [@[CLDColorOf(@"#7DD3FC"), CLDColorOf(@"#C084FC")] mutableCopy];
    while (_colors.count > 3) [_colors removeLastObject];
    _secs = [g[@"s"] respondsToSelector:@selector(doubleValue)] ? [g[@"s"] doubleValue] : 3;

    _previewBox = [UIView new];
    _previewBox.backgroundColor = [t.textPrimary colorWithAlphaComponent:0.05];
    _previewBox.layer.cornerRadius = 16;
    _previewBox.layer.cornerCurve = kCACornerCurveContinuous;
    _previewBox.clipsToBounds = YES;
    [self addSubview:_previewBox];
    _holder = [CALayer layer];
    _holder.masksToBounds = YES;
    [_previewBox.layer addSublayer:_holder];
    _band = [CAGradientLayer layer];
    _band.name = @"cld.nickPreview";
    _band.startPoint = CGPointMake(0, 0.5);
    _band.endPoint = CGPointMake(1, 0.5);
    [_holder addSublayer:_band];
    _text = [CATextLayer layer];
    _text.string = [@"@" stringByAppendingString:_nick];
    UIFont *f = [UIFont systemFontOfSize:24 weight:UIFontWeightBold];
    _text.font = (__bridge CFTypeRef)f;
    _text.fontSize = 24;
    _text.alignmentMode = kCAAlignmentCenter;
    _text.contentsScale = UIScreen.mainScreen.scale;
    _text.foregroundColor = UIColor.blackColor.CGColor;
    _text.truncationMode = kCATruncationEnd;
    _holder.mask = _text;

    _presetTitle = [self caption:CLDL(@"Пресеты")];
    _presets = [UIScrollView new];
    _presets.showsHorizontalScrollIndicator = NO;
    _presets.alwaysBounceHorizontal = YES;
    [self addSubview:_presets];

    _colorTitle = [self caption:CLDL(@"Цвета · нажми, чтобы изменить, удержи, чтобы убрать")];
    _wells = [NSMutableArray array];
    for (NSInteger i = 0; i < 3; i++) {
        UIButton *w = [UIButton buttonWithType:UIButtonTypeCustom];
        w.tag = i;
        w.layer.cornerRadius = 20;
        w.layer.borderWidth = 3;
        [w addTarget:self action:@selector(wellTapped:) forControlEvents:UIControlEventTouchUpInside];
        [w addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(wellHeld:)]];
        [self addSubview:w];
        [_wells addObject:w];
    }
    _add = [UIButton buttonWithType:UIButtonTypeSystem];
    [_add setImage:[UIImage systemImageNamed:@"plus" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:16 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
    _add.tintColor = t.accentPillFg;
    _add.backgroundColor = t.accentPillBg;
    _add.layer.cornerRadius = 20;
    _add.accessibilityLabel = CLDL(@"Добавить цвет");
    [_add addTarget:self action:@selector(addTapped) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:_add];

    _hueStrip = [self strip:&_hueLayer];
    NSMutableArray *hues = [NSMutableArray array];
    for (int i = 0; i <= 12; i++) [hues addObject:(id)[UIColor colorWithHue:i / 12.0 saturation:0.8 brightness:1 alpha:1].CGColor];
    _hueLayer.colors = hues;
    _toneStrip = [self strip:&_toneLayer];
    _hueMark = [self mark];
    _toneMark = [self mark];

    _speedTitle = [self caption:CLDL(@"Скорость перелива")];
    _speed = [[UISegmentedControl alloc] initWithItems:@[CLDL(@"Стоит"), CLDL(@"Медленно"), CLDL(@"Средне"), CLDL(@"Быстро")]];
    _speed.selectedSegmentTintColor = t.accentPillBg;
    [_speed setTitleTextAttributes:@{NSForegroundColorAttributeName: t.accentPillFg} forState:UIControlStateSelected];
    NSInteger seg = 2;
    for (NSInteger i = 0; i < 4; i++) if (fabs(kSpeeds[i] - _secs) < 0.3) seg = i;
    _speed.selectedSegmentIndex = seg;
    _secs = kSpeeds[seg];
    [_speed addTarget:self action:@selector(speedChanged) forControlEvents:UIControlEventValueChanged];
    [self addSubview:_speed];

    _save = [self pill:CLDL(@"Сохранить") filled:YES action:@selector(saveTapped)];
    _keep = [self pill:CLDL(@"В пресеты") filled:NO action:@selector(keepTapped)];
    _reset = [self pill:CLDL(@"Как у значка") filled:NO action:@selector(resetTapped)];
    [self pickHueFromWell];
    [self buildPresets];
    [self refresh];
    return self;
}

- (UILabel *)caption:(NSString *)text {
    UILabel *l = [UILabel new];
    l.text = text;
    l.font = [CLDTheme.shared bodyFontOfSize:13 weight:UIFontWeightMedium];
    l.textColor = CLDTheme.shared.textMuted;
    l.adjustsFontSizeToFitWidth = YES;
    l.minimumScaleFactor = 0.8;
    [self addSubview:l];
    return l;
}
- (UIView *)strip:(CAGradientLayer * __strong *)layer {
    UIView *v = [UIView new];
    v.layer.cornerRadius = 14;
    v.clipsToBounds = YES;
    CAGradientLayer *g = [CAGradientLayer layer];
    g.name = @"cld.strip";
    g.startPoint = CGPointMake(0, 0.5);
    g.endPoint = CGPointMake(1, 0.5);
    [v.layer addSublayer:g];
    [v addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(stripMoved:)]];
    [v addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(stripMoved:)]];
    [self addSubview:v];
    *layer = g;
    return v;
}
- (UIView *)mark {
    UIView *m = [UIView new];
    m.userInteractionEnabled = NO;
    m.bounds = CGRectMake(0, 0, 22, 22);
    m.layer.cornerRadius = 11;
    m.layer.borderWidth = 3;
    m.layer.borderColor = UIColor.whiteColor.CGColor;
    m.layer.shadowColor = UIColor.blackColor.CGColor;
    m.layer.shadowOpacity = 0.4;
    m.layer.shadowRadius = 2;
    m.layer.shadowOffset = CGSizeZero;
    [self addSubview:m];
    return m;
}
- (UIButton *)pill:(NSString *)title filled:(BOOL)filled action:(SEL)sel {
    CLDTheme *t = CLDTheme.shared;
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:title forState:UIControlStateNormal];
    b.titleLabel.font = [t bodyFontOfSize:14 weight:UIFontWeightSemibold];
    b.titleLabel.adjustsFontSizeToFitWidth = YES;
    b.titleLabel.minimumScaleFactor = 0.8;
    [b setTitleColor:filled ? t.controlOnFg : t.accentPillFg forState:UIControlStateNormal];
    b.backgroundColor = filled ? t.controlOn : t.accentPillBg;
    b.layer.cornerRadius = 20;
    [b addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:b];
    return b;
}

#pragma mark - presets

- (UIImage *)swatchFor:(NSArray *)hexes {
    CGSize sz = CGSizeMake(44, 24);
    return [[[UIGraphicsImageRenderer alloc] initWithSize:sz] imageWithActions:^(UIGraphicsImageRendererContext *rc) {
        NSMutableArray *cg = [NSMutableArray array];
        for (NSString *h in hexes) [cg addObject:(id)CLDColorOf(h).CGColor];
        CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
        CGGradientRef gr = CGGradientCreateWithColors(sp, (__bridge CFArrayRef)cg, NULL);
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, sz.width, sz.height) cornerRadius:12] addClip];
        CGContextDrawLinearGradient(rc.CGContext, gr, CGPointZero, CGPointMake(sz.width, 0), 0);
        CGGradientRelease(gr);
        CGColorSpaceRelease(sp);
    }];
}
- (void)buildPresets {
    for (UIView *v in _presets.subviews) if ([v isKindOfClass:UIButton.class]) [v removeFromSuperview];
    CLDTheme *t = CLDTheme.shared;
    NSArray *own = CLDOwnPresets(), *all = [own arrayByAddingObjectsFromArray:CLDBuiltInPresets()];
    CGFloat x = 0;
    for (NSUInteger i = 0; i < all.count; i++) {
        NSDictionary *p = all[i];
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.tag = (NSInteger)i;
        b.backgroundColor = [t.textPrimary colorWithAlphaComponent:0.06];
        b.layer.cornerRadius = 18;
        UIImageView *sw = [[UIImageView alloc] initWithImage:[self swatchFor:p[@"c"]]];
        sw.frame = CGRectMake(6, 6, 44, 24);
        sw.userInteractionEnabled = NO;
        [b addSubview:sw];
        UILabel *l = [UILabel new];
        l.text = [p[@"n"] isKindOfClass:NSString.class] ? p[@"n"] : [NSString stringWithFormat:CLDL(@"Мой %lu"), (unsigned long)i + 1];
        l.font = [t bodyFontOfSize:13 weight:UIFontWeightMedium];
        l.textColor = t.textPrimary;
        [l sizeToFit];
        l.frame = CGRectMake(56, 0, l.bounds.size.width, 36);
        [b addSubview:l];
        CGFloat w = 56 + l.bounds.size.width + 12;
        b.frame = CGRectMake(x, 0, w, 36);
        [b addTarget:self action:@selector(presetTapped:) forControlEvents:UIControlEventTouchUpInside];
        if (i < own.count) [b addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(presetHeld:)]];
        [_presets addSubview:b];
        x += w + 8;
    }
    _presets.contentSize = CGSizeMake(MAX(0, x - 8), 36);
}
- (NSDictionary *)presetAt:(NSInteger)i {
    NSArray *all = [CLDOwnPresets() arrayByAddingObjectsFromArray:CLDBuiltInPresets()];
    return i >= 0 && i < (NSInteger)all.count ? all[(NSUInteger)i] : nil;
}
- (void)presetTapped:(UIButton *)b {
    NSDictionary *p = [self presetAt:b.tag];
    if (!p) return;
    [[UISelectionFeedbackGenerator new] selectionChanged];
    _colors = [NSMutableArray array];
    for (NSString *h in p[@"c"]) [_colors addObject:CLDColorOf(h)];
    _well = 0;
    double s = [p[@"s"] doubleValue];
    NSInteger seg = 2;
    for (NSInteger i = 0; i < 4; i++) if (fabs(kSpeeds[i] - s) < 0.3) seg = i;
    _speed.selectedSegmentIndex = seg;
    _secs = kSpeeds[seg];
    [self pickHueFromWell];
    [self refresh];
}
- (void)presetHeld:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    NSMutableArray *own = [CLDOwnPresets() mutableCopy];
    NSInteger i = g.view.tag;
    if (i < 0 || i >= (NSInteger)own.count) return;
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    [own removeObjectAtIndex:(NSUInteger)i];
    [CLDSettings.shared setQuietObject:own forKey:@"nick.gradPresets"];
    [self buildPresets];
}
- (void)keepTapped {
    NSMutableArray *own = [CLDOwnPresets() mutableCopy];
    NSMutableArray *hex = [NSMutableArray array];
    for (UIColor *c in _colors) [hex addObject:CLDHexOf(c)];
    NSDictionary *p = @{@"c": hex, @"s": @(_secs)};
    for (NSDictionary *q in own) if ([q[@"c"] isEqual:hex] && [q[@"s"] doubleValue] == _secs) return;
    [own insertObject:p atIndex:0];
    while (own.count > 12) [own removeLastObject];
    [CLDSettings.shared setQuietObject:own forKey:@"nick.gradPresets"];
    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
    [self buildPresets];
    [_presets setContentOffset:CGPointZero animated:YES];
}

#pragma mark - colours

- (void)pickHueFromWell {
    if (_well >= (NSInteger)_colors.count) _well = 0;
    CGFloat h = 0, s = 0, b = 0;
    [_colors[(NSUInteger)_well] getHue:&h saturation:&s brightness:&b alpha:NULL];
    if (s > 0.05) _hue = h;   // white / grey keep the hue the strip had
}
// The tone strip: from a pale tint (left) through the full colour (middle) to a deep one (right).
static UIColor *CLDTone(CGFloat hue, CGFloat t) {
    if (t < 0.5) return [UIColor colorWithHue:hue saturation:0.15 + 1.3 * t brightness:1 alpha:1];
    return [UIColor colorWithHue:hue saturation:0.8 + 0.2 * (t - 0.5) * 2 brightness:1 - 0.6 * (t - 0.5) * 2 alpha:1];
}
- (CGFloat)toneOf:(UIColor *)c {
    CGFloat h = 0, s = 0, b = 0;
    [c getHue:&h saturation:&s brightness:&b alpha:NULL];
    if (b < 0.99) return MIN(1, 0.5 + (1 - b) / 0.6 * 0.5);
    return MAX(0, MIN(0.5, (s - 0.15) / 1.3));
}
- (void)stripMoved:(UIGestureRecognizer *)g {
    UIView *v = g.view;
    CGFloat x = MIN(1, MAX(0, [g locationInView:v].x / MAX(1, v.bounds.size.width)));
    if (_well >= (NSInteger)_colors.count) _well = 0;
    if (v == _hueStrip) {
        CGFloat tone = [self toneOf:_colors[(NSUInteger)_well]];
        _hue = x * 0.999;
        _colors[(NSUInteger)_well] = CLDTone(_hue, tone);
    } else _colors[(NSUInteger)_well] = CLDTone(_hue, x);
    if (g.state == UIGestureRecognizerStateBegan || [g isKindOfClass:UITapGestureRecognizer.class]) [[UISelectionFeedbackGenerator new] selectionChanged];
    [self refresh];
}
- (void)wellTapped:(UIButton *)w {
    _well = w.tag;
    [self pickHueFromWell];
    [[UISelectionFeedbackGenerator new] selectionChanged];
    [self refresh];
}
- (void)wellHeld:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan || _colors.count <= 2) return;
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    [_colors removeObjectAtIndex:(NSUInteger)MIN(g.view.tag, (NSInteger)_colors.count - 1)];
    _well = MIN(_well, (NSInteger)_colors.count - 1);
    [self pickHueFromWell];
    [self refresh];
}
- (void)addTapped {
    if (_colors.count >= 3) return;
    [_colors addObject:CLDTone(fmod(_hue + 0.15, 1), 0.5)];
    _well = (NSInteger)_colors.count - 1;
    [self pickHueFromWell];
    [[UISelectionFeedbackGenerator new] selectionChanged];
    [self refresh];
}
- (void)speedChanged {
    _secs = kSpeeds[MAX(0, MIN(3, _speed.selectedSegmentIndex))];
    [self refresh];
}

#pragma mark - layout and drawing

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width, y = 0;
    _previewBox.frame = CGRectMake(0, y, W, 64);
    y += 76;
    _presetTitle.frame = CGRectMake(2, y, W - 4, 16); y += 20;
    _presets.frame = CGRectMake(0, y, W, 36); y += 48;
    _colorTitle.frame = CGRectMake(2, y, W - 4, 16); y += 22;
    CGFloat x = 0;
    for (NSUInteger i = 0; i < 3; i++) {
        UIButton *w = _wells[i];
        w.hidden = i >= _colors.count;
        if (!w.hidden) { w.frame = CGRectMake(x, y, 40, 40); x += 50; }
    }
    _add.hidden = _colors.count >= 3;
    _add.frame = CGRectMake(x, y, 40, 40);
    y += 52;
    _hueStrip.frame = CGRectMake(0, y, W, 28); _hueLayer.frame = _hueStrip.bounds; y += 38;
    _toneStrip.frame = CGRectMake(0, y, W, 28); _toneLayer.frame = _toneStrip.bounds; y += 40;
    _speedTitle.frame = CGRectMake(2, y, W - 4, 16); y += 22;
    _speed.frame = CGRectMake(0, y, W, 32); y += 46;
    CGFloat bw = (W - 16) / 3;
    _save.frame = CGRectMake(0, y, bw, 40);
    _keep.frame = CGRectMake(bw + 8, y, bw, 40);
    _reset.frame = CGRectMake(2 * (bw + 8), y, bw, 40);
    [self placeMarks];
    [self placeBand];
}

- (void)placeMarks {
    if (_well >= (NSInteger)_colors.count) return;
    UIColor *c = _colors[(NSUInteger)_well];
    _hueMark.center = CGPointMake(CGRectGetMinX(_hueStrip.frame) + _hue * _hueStrip.bounds.size.width, CGRectGetMidY(_hueStrip.frame));
    _toneMark.center = CGPointMake(CGRectGetMinX(_toneStrip.frame) + [self toneOf:c] * _toneStrip.bounds.size.width, CGRectGetMidY(_toneStrip.frame));
    _hueMark.backgroundColor = [UIColor colorWithHue:_hue saturation:0.8 brightness:1 alpha:1];
    _toneMark.backgroundColor = c;
}

- (void)placeBand {
    CGFloat W = _previewBox.bounds.size.width, H = _previewBox.bounds.size.height;
    if (W < 1) return;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _holder.frame = _previewBox.bounds;
    CGFloat lineH = 30;
    _text.frame = CGRectMake(8, (H - lineH) / 2, W - 16, lineH);
    CGFloat period = MAX(80, W * 0.6);
    NSMutableArray *cycle = [NSMutableArray array];
    for (UIColor *c in _colors) [cycle addObject:(id)c.CGColor];
    NSMutableArray *strip = [NSMutableArray array];
    for (int k = 0; k < 3; k++) [strip addObjectsFromArray:cycle];
    [strip addObject:cycle.firstObject];
    _band.colors = strip;
    _band.anchorPoint = CGPointMake(0, 0.5);
    _band.bounds = CGRectMake(0, 0, W + period * 2, H);
    _band.position = CGPointMake(-period, H / 2);
    [CATransaction commit];
    NSString *sig = [NSString stringWithFormat:@"%.0f|%.1f", W, _secs];
    if ([[_band valueForKey:@"cldSig"] isEqual:sig] && ([_band animationForKey:@"flow"] || _secs <= 0)) return;
    [_band setValue:sig forKey:@"cldSig"];
    [_band removeAnimationForKey:@"flow"];
    if (_secs > 0) {
        CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"position.x"];
        a.fromValue = @(-period);
        a.toValue = @0;
        a.duration = _secs;
        a.repeatCount = HUGE_VALF;
        [_band addAnimation:a forKey:@"flow"];
    }
}

- (void)refresh {
    CLDTheme *t = CLDTheme.shared;
    for (NSUInteger i = 0; i < _wells.count; i++) {
        UIButton *w = _wells[i];
        if (i < _colors.count) w.backgroundColor = _colors[i];
        w.layer.borderColor = ((NSInteger)i == _well ? t.textPrimary : [t.textPrimary colorWithAlphaComponent:0.12]).CGColor;
    }
    NSMutableArray *tones = [NSMutableArray array];
    for (int i = 0; i <= 8; i++) [tones addObject:(id)CLDTone(_hue, i / 8.0).CGColor];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _toneLayer.colors = tones;
    [CATransaction commit];
    [self setNeedsLayout];
}

- (void)saveTapped {
    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
    NSMutableArray *hex = [NSMutableArray array];
    for (UIColor *c in _colors) [hex addObject:CLDHexOf(c)];
    if (self.onSave) self.onSave(@{ @"c": hex, @"s": @(_secs) });
}
- (void)resetTapped {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    if (self.onSave) self.onSave(nil);
}
@end
