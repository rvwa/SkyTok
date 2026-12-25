// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// 2.1.55 (owner: «выбор своего градиента сделай удобнее, возможность пресеты делать и сохранять, не две функции «2–3 цвета»,
// а удобнее; выбор цветов удобнее»): one editor under its row —
//   • the nickname flowing in the chosen colours (a text layer masks the colours; the colours slide under it);
//   • presets: ready ones and the user's own (tap = take it, hold your own = delete), «Сохранить как пресет»;
//   • the colours as one row of circles: tap one to paint it, «+» adds a colour (up to three), hold one to remove it;
//   • two strips paint the chosen circle: the hue, then how light or deep it is;
//   • the speed as four steps: still, slow, middle, fast.
#import "CLDTouch.h"
#import "CLDGlyph.h"
#import "CLDNickGradEditor.h"
#import "CLDTheme.h"
#import "CLDLoc.h"
#import "CLDSettings.h"
#import "CLDHostTheme.h"
#import "CLDM3Pictures.h"
#import "CLDMenuFont.h"
#import "CLDRowView.h"

UIFont *CLDNickFont(NSString *fid, CGFloat size);   // CLDNickFont.m
CGFloat CLDNickFontScale(NSString *fid);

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
// 15.12 (owner: «градиент ники полностью как в эталоне»): two to five colours, painted still
static const NSUInteger kMostColors = 5;

// 19.12 (owner, kit №11 «Градиент ника»): Material 3's slider as the reference draws it — a thick track, the part up to the
// value filled and rounded at its start, a gap, a narrow upright handle, the rest pale with a stop dot at its end.
@interface CLDHSBSlider : UIControl <CLDRethemed>
@property (nonatomic) CGFloat value, maximum;
@property (nonatomic) BOOL md;   // 23.12 (the package's frame 10): a track of 12, a handle of 8 × 36 with the card's colour around it
@end
static UIBezierPath *CLDTrackPath(CGRect r, CGFloat left, CGFloat right) {
    if (r.size.width <= 0.5) return nil;
    left = MIN(left, MIN(r.size.width, r.size.height) / 2); right = MIN(right, MIN(r.size.width, r.size.height) / 2);
    CGFloat x0 = CGRectGetMinX(r), x1 = CGRectGetMaxX(r), y0 = CGRectGetMinY(r), y1 = CGRectGetMaxY(r);
    UIBezierPath *b = [UIBezierPath bezierPath];
    [b moveToPoint:CGPointMake(x0 + left, y0)];
    [b addLineToPoint:CGPointMake(x1 - right, y0)];
    [b addArcWithCenter:CGPointMake(x1 - right, y0 + right) radius:right startAngle:-M_PI_2 endAngle:0 clockwise:YES];
    [b addLineToPoint:CGPointMake(x1, y1 - right)];
    [b addArcWithCenter:CGPointMake(x1 - right, y1 - right) radius:right startAngle:0 endAngle:M_PI_2 clockwise:YES];
    [b addLineToPoint:CGPointMake(x0 + left, y1)];
    [b addArcWithCenter:CGPointMake(x0 + left, y1 - left) radius:left startAngle:M_PI_2 endAngle:M_PI clockwise:YES];
    [b addLineToPoint:CGPointMake(x0, y0 + left)];
    [b addArcWithCenter:CGPointMake(x0 + left, y0 + left) radius:left startAngle:M_PI endAngle:1.5 * M_PI clockwise:YES];
    [b closePath];
    return b;
}
@implementation CLDHSBSlider {
    CAShapeLayer *_on, *_off, *_knob, *_stop;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        _maximum = 100;
        _off = [CAShapeLayer layer]; _on = [CAShapeLayer layer]; _stop = [CAShapeLayer layer]; _knob = [CAShapeLayer layer];
        for (CALayer *l in @[_off, _on, _stop, _knob]) [self.layer addSublayer:l];
        [self addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(moved:)]];
        [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(moved:)]];
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitAdjustable;
    }
    return self;
}
- (void)setValue:(CGFloat)v { _value = MAX(0, MIN(_maximum, v)); [self setNeedsLayout]; }
- (void)moved:(UIGestureRecognizer *)g {
    CGFloat W = MAX(1, self.bounds.size.width - 8);
    CGFloat v = round(MIN(1, MAX(0, ([g locationInView:self].x - 4) / W)) * _maximum);
    BOOL tap = [g isKindOfClass:UITapGestureRecognizer.class];
    if (g.state == UIGestureRecognizerStateBegan || tap) CLDHapticSelect();
    if (v == _value && !tap) return;
    _value = v;
    [self setNeedsLayout];
    [self sendActionsForControlEvents:UIControlEventValueChanged];
}
- (void)setMd:(BOOL)md { _md = md; [self setNeedsLayout]; }
- (void)cldRetheme { [self setNeedsLayout]; }
- (NSString *)accessibilityValue { return [NSString stringWithFormat:@"%.0f", _value]; }
- (void)accessibilityIncrement { self.value = _value + MAX(1, round(_maximum / 20)); [self sendActionsForControlEvents:UIControlEventValueChanged]; }
- (void)accessibilityDecrement { self.value = _value - MAX(1, round(_maximum / 20)); [self sendActionsForControlEvents:UIControlEventValueChanged]; }
- (void)layoutSubviews {
    [super layoutSubviews];
    CLDTheme *t = CLDTheme.shared;
    UIColor *ink = t.menuAccent ?: t.accentBright;
    CGRect b = self.bounds;
    CGFloat H = 16, y = (b.size.height - H) / 2, x0 = 4, W = b.size.width - 8, gap = 6;
    CGFloat kx = x0 + W * (_maximum > 0 ? _value / _maximum : 0);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (_md) {
        y = (b.size.height - 12) / 2;
        _off.path = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(x0, y, W, 12) cornerRadius:6].CGPath;
        _on.path = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(x0, y, MAX(12, kx - x0), 12) cornerRadius:6].CGPath;
        _knob.path = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(kx - 4, (b.size.height - 36) / 2, 8, 36) cornerRadius:4].CGPath;
        _stop.path = nil;
        _off.fillColor = [t role:CLDRoleSlider].CGColor;
        _on.fillColor = [t role:CLDRolePrimary].CGColor;
        _knob.fillColor = [t packageLight:0x123765 dark:0xD5E3FF].CGColor;
        _knob.strokeColor = [t role:CLDRoleContainer].CGColor;
        _knob.lineWidth = 2;
        [CATransaction commit];
        return;
    }
    _on.path = CLDTrackPath(CGRectMake(x0, y, MAX(0, kx - gap - x0), H), H / 2, 2).CGPath;
    CGRect offR = CGRectMake(kx + gap, y, MAX(0, x0 + W - kx - gap), H);
    _off.path = CLDTrackPath(offR, 2, H / 2).CGPath;
    _on.fillColor = ink.CGColor;
    _off.fillColor = [ink colorWithAlphaComponent:0.2].CGColor;
    _knob.path = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(kx - 2, (b.size.height - 44) / 2, 4, 44) cornerRadius:2].CGPath;
    _knob.fillColor = ink.CGColor;
    _stop.path = offR.size.width > 14 ? [UIBezierPath bezierPathWithOvalInRect:CGRectMake(CGRectGetMaxX(offR) - 8, y + H / 2 - 2, 4, 4)].CGPath : nil;
    _stop.fillColor = ink.CGColor;
    [CATransaction commit];
}
@end

// the chosen colour's dot: a scalloped seal (the reference's), the others plain circles
static UIBezierPath *CLDSealPath(CGRect r) {
    CGPoint c = CGPointMake(CGRectGetMidX(r), CGRectGetMidY(r));
    CGFloat R = MIN(r.size.width, r.size.height) / 2 / 1.09;
    UIBezierPath *b = [UIBezierPath bezierPath];
    for (int i = 0; i <= 120; i++) {
        double th = i * 2 * M_PI / 120, rr = R * (1 + 0.09 * cos(10 * th));
        CGPoint q = CGPointMake(c.x + rr * cos(th), c.y + rr * sin(th));
        if (i) [b addLineToPoint:q]; else [b moveToPoint:q];
    }
    [b closePath];
    return b;
}

@implementation CLDNickGradEditor {
    NSString *_nick;
    NSMutableArray<UIColor *> *_colors;   // 2 to kMostColors
    NSInteger _well;
    double _secs;
    CGFloat _hue, _sat, _val;
    UIImageView *_wheel;
    UIView *_previewBox;
    CALayer *_holder;
    UIFont *_shownFont;   // 22.12: the preview's font (the nick font worn, else the usual bold)            // masked by the text, holds the sliding colours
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
    UILabel *_presetTitle, *_colorTitle, *_speedTitle, *_note;
    UIView *_bar;                 // 19.12 (kit №11): the colours as a band, the dots under it
    CAGradientLayer *_barLayer;
    NSArray<CLDHSBSlider *> *_sliders;   // hue 0–359, saturation and brightness 0–100
    NSArray<UILabel *> *_sliderNames, *_sliderValues;
    NSArray<UIImageView *> *_sliderIcons;
    BOOL _md;                     // 23.12: the package's frame 10
    CLDM3Picture *_pic;
    UIView *_mdCard;
    NSArray<CLDRowView *> *_mdRows;
    UIControl *_mdSave, *_mdCancel;
    CGFloat _mdHeight;
}

- (instancetype)initWithNick:(NSString *)nick gradient:(NSDictionary *)g {
    if (!(self = [super initWithFrame:CGRectMake(0, 0, 320, 744)])) return nil;
    CLDTheme *t = CLDTheme.shared;
    _nick = nick.length ? nick : @"skytok";
    _colors = [NSMutableArray array];
    for (id h in [g[@"c"] isKindOfClass:NSArray.class] ? g[@"c"] : @[]) [_colors addObject:CLDColorOf(h)];
    if (_colors.count < 2) _colors = [@[CLDColorOf(@"#7DD3FC"), CLDColorOf(@"#C084FC")] mutableCopy];
    while (_colors.count > kMostColors) [_colors removeLastObject];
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
    _shownFont = f;
    _text.font = (__bridge CFTypeRef)f;
    _text.fontSize = 24;
    _text.alignmentMode = kCAAlignmentCenter;
    _text.contentsScale = UIScreen.mainScreen.scale;
    _text.foregroundColor = UIColor.blackColor.CGColor;
    _text.truncationMode = kCATruncationEnd;
    _holder.mask = _text;

    _presetTitle = [self caption:CLDL(@"Пресеты")];
    _presets = [CLDTouchScroll new];
    _presets.showsHorizontalScrollIndicator = NO;
    _presets.alwaysBounceHorizontal = YES;
    [self addSubview:_presets];

    _colorTitle = [self caption:CLDL(@"Цвета · нажми, чтобы изменить, удержи, чтобы убрать")];
    _wells = [NSMutableArray array];
    for (NSUInteger i = 0; i < kMostColors; i++) {
        UIButton *w = [UIButton buttonWithType:UIButtonTypeCustom];
        w.tag = (NSInteger)i;
        w.layer.cornerRadius = 20;
        w.layer.borderWidth = 3;
        [w addTarget:self action:@selector(wellTapped:) forControlEvents:UIControlEventTouchUpInside];
        [w addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(wellHeld:)]];
        [self addSubview:w];
        [_wells addObject:w];
    }
    _add = [self rowButton:CLDL(@"Добавить цвет") symbol:@"paintpalette.fill" action:@selector(addTapped)];

    // 19.12 (kit №11): the band of the colours (28 high, corners 10) with the dots under it; hue, saturation and brightness
    // as three sliders with their values at the right
    _bar = [UIView new];
    _bar.layer.cornerRadius = 10;
    _bar.layer.cornerCurve = kCACornerCurveContinuous;
    _bar.clipsToBounds = YES;
    _barLayer = [CAGradientLayer layer];
    _barLayer.startPoint = CGPointMake(0, 0.5);
    _barLayer.endPoint = CGPointMake(1, 0.5);
    [_bar.layer addSublayer:_barLayer];
    [self addSubview:_bar];
    NSMutableArray *sl = [NSMutableArray array], *names = [NSMutableArray array], *vals = [NSMutableArray array], *icons = [NSMutableArray array];
    NSArray *titles = @[CLDL(@"Тон"), CLDL(@"Насыщенность"), CLDL(@"Яркость")];
    for (NSUInteger i = 0; i < 3; i++) {
        CLDHSBSlider *x = [CLDHSBSlider new];
        x.maximum = i == 0 ? 359 : 100;
        x.tag = (NSInteger)i;
        x.accessibilityLabel = titles[i];
        [x addTarget:self action:@selector(sliderMoved:) forControlEvents:UIControlEventValueChanged];
        [self addSubview:x];
        [sl addObject:x];
        UILabel *n = [UILabel new];
        n.text = titles[i];
        n.font = [t menuFontOfSize:16 weight:UIFontWeightRegular];
        n.textColor = t.textPrimary;
        [self addSubview:n];
        [names addObject:n];
        UILabel *v = [UILabel new];
        v.font = [UIFont monospacedDigitSystemFontOfSize:15 weight:UIFontWeightRegular];
        v.textColor = t.textMuted;
        v.textAlignment = NSTextAlignmentRight;
        [self addSubview:v];
        [vals addObject:v];
        UIImageView *ic = [[UIImageView alloc] initWithImage:[UIImage cld_symbol:@"slider.horizontal.3" size:17 weight:UIImageSymbolWeightMedium]];
        ic.tintColor = t.textMuted;
        ic.contentMode = UIViewContentModeCenter;
        [self addSubview:ic];
        [icons addObject:ic];
    }
    _sliders = sl; _sliderNames = names; _sliderValues = vals; _sliderIcons = icons;

    // 2.1.58 (owner: «цвета выбираются некорректно, сделай выбор для каждого цвета в кольце»): a colour wheel — the angle is
    // the hue, the distance from the middle how vivid — and a strip for how light, for the circle chosen above
    _wheel = [[UIImageView alloc] initWithImage:[self wheelImage:180]];
    _wheel.userInteractionEnabled = YES;
    [_wheel addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(wheelMoved:)]];
    [_wheel addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(wheelMoved:)]];
    [self addSubview:_wheel];
    _toneStrip = [self strip:&_toneLayer];
    _hueMark = [self mark];
    _toneMark = [self mark];
    for (UIView *v in @[_wheel, _toneStrip, _hueMark, _toneMark]) v.hidden = YES;   // 19.12: the sliders paint the colour now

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

    _save = [self rowButton:CLDL(@"Сохранить") symbol:@"star.fill" action:@selector(saveTapped)];
    _keep = [self rowButton:CLDL(@"В пресеты") symbol:@"square.and.arrow.down" action:@selector(keepTapped)];
    _reset = [self rowButton:CLDL(@"Снять свой градиент") symbol:@"eye.slash" action:@selector(resetTapped)];
    _note = [self caption:CLDL(@"Видят все со SkyTok. Менять можно раз в минуту.")];
    _note.numberOfLines = 2;
    [self pickHueFromWell];
    if (t.design == CLDDesignMaterial) [self dressMd];
    [self buildPresets];
    [self refresh];
    return self;
}

#pragma mark - Material 3

- (void)dressMd {
    CLDTheme *t = CLDTheme.shared;
    _md = YES;
    _pic = [CLDM3Picture of:CLDM3PicNick];
    _pic.nick = _nick;
    _previewBox.backgroundColor = UIColor.clearColor;
    _previewBox.layer.cornerRadius = 0;
    _previewBox.bounds = CGRectMake(0, 0, 320, 46);
    _pic.title = _previewBox;
    [self insertSubview:_pic atIndex:0];
    _bar.layer.cornerRadius = 9;
    _mdCard = [UIView new];
    _mdCard.layer.cornerRadius = 24;
    _mdCard.layer.cornerCurve = kCACornerCurveContinuous;
    CLDWear(_mdCard, CLDRoleContainer, -1);
    [self insertSubview:_mdCard atIndex:0];
    for (NSUInteger i = 0; i < _sliders.count; i++) {
        _sliders[i].md = YES;
        _sliderIcons[i].hidden = YES;
        _sliderNames[i].font = [t menuFontOfSize:16 weight:UIFontWeightRegular];
        _sliderValues[i].font = [t menuFontOfSize:14 weight:UIFontWeightMedium];
        CLDWear(_sliderNames[i], -1, CLDRoleOnSurface);
        CLDWear(_sliderValues[i], -1, CLDRolePrimary);
    }
    _sliderNames[0].text = _sliders[0].accessibilityLabel = CLDL(@"Оттенок");
    for (UIView *v in @[_add, _save, _keep, _reset, _speed, _speedTitle]) v.hidden = YES;
    __weak typeof(self) ws = self;
    CLDRowView *add = [[CLDRowView alloc] initWithSymbol:@"plus" title:CLDL(@"Добавить цвет") subtitle:nil trailing:CLDTrailingChevron];
    add.onTap = ^{ [ws addTapped]; };
    CLDRowView *keep = [[CLDRowView alloc] initWithSymbol:@"square.and.arrow.down" title:CLDL(@"В пресеты") subtitle:nil trailing:CLDTrailingChevron];
    keep.onTap = ^{ [ws keepTapped]; };
    CLDRowView *reset = [[CLDRowView alloc] initWithSymbol:@"arrow.counterclockwise" title:CLDL(@"Сбросить градиент") subtitle:nil trailing:CLDTrailingChevron];
    reset.onTap = ^{ [ws resetTapped]; };
    _mdRows = @[add, keep, reset];
    for (NSUInteger i = 0; i < _mdRows.count; i++) {
        _mdRows[i].tileTop = i ? 4 : 24;
        _mdRows[i].tileBottom = i + 1 < _mdRows.count ? 4 : 24;
        _mdRows[i].tileFill = [t role:CLDRoleContainer];
        [self addSubview:_mdRows[i]];
    }
    _presetTitle.font = [t menuFontOfSize:14 weight:UIFontWeightMedium];
    _presetTitle.accessibilityTraits = UIAccessibilityTraitHeader;
    CLDWear(_presetTitle, -1, CLDRolePrimary);
    _colorTitle.text = CLDL(@"Нажми на цвет, чтобы изменить его. Удержи, чтобы убрать.");
    for (UILabel *l in @[_colorTitle, _note]) {
        l.font = [t menuFontOfSize:13 weight:UIFontWeightRegular];
        l.numberOfLines = 0;
        l.adjustsFontSizeToFitWidth = NO;
        CLDWear(l, -1, CLDRoleOnSurfaceVariant);
    }
    _mdSave = CLDM3Button(CLDL(@"Сохранить"), YES, ^{ [ws saveTapped]; });
    _mdCancel = CLDM3Button(CLDL(@"Отмена"), NO, ^{ if (ws.onCancel) ws.onCancel(); });
    for (UIView *b in @[_mdSave, _mdCancel]) [self addSubview:b];
}
- (void)say:(NSString *)text {
    _note.text = text;
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, text);
    [self setNeedsLayout];
}
- (CGSize)intrinsicContentSize { return CGSizeMake(UIViewNoIntrinsicMetric, _md ? MAX(_mdHeight, 200) : 744); }
- (void)layoutMd {
    CGFloat W = self.bounds.size.width, y = 0;
    if (W < 1) return;
    _pic.frame = CGRectMake(0, 0, W, 92);
    _previewBox.bounds = CGRectMake(0, 0, W - 32, 46);
    [_pic setNeedsLayout];
    // the band inside the picture and a dot of 30 for every colour where it sits in it
    CGFloat side = 23, bw = W - side * 2;
    _bar.frame = CGRectMake(side, 94, bw, 18);
    _barLayer.frame = _bar.bounds;
    NSUInteger n = _colors.count;
    for (NSUInteger i = 0; i < kMostColors; i++) {
        UIButton *w = _wells[i];
        w.hidden = i >= n;
        w.bounds = CGRectMake(0, 0, 44, 44);   // a finger's size; the dot in it is 30
        w.center = CGPointMake(side + 15 + (bw - 30) * (n > 1 ? i / (CGFloat)(n - 1) : 0.5), 103);
    }
    y = 126;
    CGFloat line = MAX(21, ceil(_sliderNames[0].font.lineHeight)), step = line + 59, top = y;
    for (NSUInteger i = 0; i < _sliders.count; i++) {
        CGFloat vw = ceil([_sliderValues[i] sizeThatFits:CGSizeMake(200, line)].width) + 4;
        _sliderNames[i].frame = CGRectMake(20, top + 18.5, W - 40 - vw - 8, line);
        _sliderValues[i].frame = CGRectMake(W - 20 - vw, top + 18.5, vw, line);
        _sliders[i].frame = CGRectMake(16, top + 18.5 + line + 0.5 + 12 + 6 - 22, W - 32, 44);
        top += step;
    }
    _mdCard.frame = CGRectMake(0, 0, W, y + step * _sliders.count + 11);
    y = CGRectGetMaxY(_mdCard.frame) + 16;
    for (CLDRowView *r in _mdRows) {
        r.frame = CGRectMake(0, y, W, 56);
        CGFloat h = MAX(56, [r preferredHeight]);
        r.frame = CGRectMake(0, y, W, h);
        y += h + 2;
    }
    BOOL more = n < kMostColors;
    _mdRows[0].userInteractionEnabled = more;
    _mdRows[0].alpha = more ? 1 : 0.45;
    y += 8;
    CGFloat h = ceil([_colorTitle sizeThatFits:CGSizeMake(W - 32, CGFLOAT_MAX)].height);
    _colorTitle.frame = CGRectMake(16, y, W - 32, h); y += h + 20;
    h = ceil([_presetTitle sizeThatFits:CGSizeMake(W - 32, CGFLOAT_MAX)].height);
    _presetTitle.frame = CGRectMake(16, y, W - 32, h); y += h + 8;
    CGFloat ph = _presets.contentSize.height;
    _presets.frame = CGRectMake(0, y, W, ph); y += ph + 18;
    h = ceil([_note sizeThatFits:CGSizeMake(W - 32, CGFLOAT_MAX)].height);
    _note.frame = CGRectMake(16, y, W - 32, h); y += h + 16;
    CGFloat bh = MAX(48, ceil([CLDTheme.shared menuFontOfSize:14 weight:UIFontWeightMedium].lineHeight) + 26);
    _mdSave.frame = CGRectMake(0, y, W, bh); y += bh + 8;
    _mdCancel.frame = CGRectMake(0, y, W, bh); y += bh;
    if (fabs(_mdHeight - y) > 0.5) { _mdHeight = y; [self invalidateIntrinsicContentSize]; }
    [self placeBand];
}

- (UILabel *)caption:(NSString *)text {
    UILabel *l = [UILabel new];
    l.text = text;
    l.font = [CLDTheme.shared menuFontOfSize:13 weight:UIFontWeightMedium];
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
// one action as a row of its own (kit №11): the icon at the left, the words after it
- (UIButton *)rowButton:(NSString *)title symbol:(NSString *)sym action:(SEL)sel {
    CLDTheme *t = CLDTheme.shared;
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:title forState:UIControlStateNormal];
    [b setImage:[UIImage cld_symbol:sym size:18 weight:UIImageSymbolWeightMedium] forState:UIControlStateNormal];
    b.tintColor = t.menuAccent ?: t.accentBright;
    [b setTitleColor:t.textPrimary forState:UIControlStateNormal];
    b.titleLabel.font = [t menuFontOfSize:16 weight:UIFontWeightRegular];
    b.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    b.contentEdgeInsets = UIEdgeInsetsMake(0, 18, 0, 12);
    b.titleEdgeInsets = UIEdgeInsetsMake(0, 22, 0, -22);
    b.backgroundColor = [t.textPrimary colorWithAlphaComponent:0.05];
    b.layer.cornerRadius = 6;
    b.layer.cornerCurve = kCACornerCurveContinuous;
    [b addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:b];
    return b;
}
- (void)sliderMoved:(CLDHSBSlider *)x {
    if (_well >= (NSInteger)_colors.count) _well = 0;
    if (x.tag == 0) _hue = x.value / 360.0;
    else if (x.tag == 1) _sat = x.value / 100.0;
    else _val = x.value / 100.0;
    _colors[(NSUInteger)_well] = [UIColor colorWithHue:_hue saturation:_sat brightness:_val alpha:1];
    [self refresh];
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
    b.titleLabel.font = [t menuFontOfSize:14 weight:UIFontWeightSemibold];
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
        CGFloat bh = _md ? MAX(48, ceil([t m3FontOfSize:14 wght:600].lineHeight) + 22) : 36;
        if (_md) { CLDWear(b, CLDRoleContainerHigh, -1); b.layer.cornerRadius = 16; b.layer.cornerCurve = kCACornerCurveContinuous; }
        UIImageView *sw = [[UIImageView alloc] initWithImage:[self swatchFor:p[@"c"]]];
        sw.frame = CGRectMake(_md ? 12 : 6, (bh - 24) / 2, 44, 24);
        sw.userInteractionEnabled = NO;
        [b addSubview:sw];
        UILabel *l = [UILabel new];
        l.text = [p[@"n"] isKindOfClass:NSString.class] ? p[@"n"] : [NSString stringWithFormat:CLDL(@"Мой %lu"), (unsigned long)i + 1];
        l.font = [t menuFontOfSize:13 weight:UIFontWeightMedium];
        l.textColor = t.textPrimary;
        if (_md) { l.font = [t m3FontOfSize:14 wght:600]; CLDWear(l, -1, CLDRoleOnSurface); }
        [l sizeToFit];
        CGFloat lx = _md ? 66 : 56;
        l.frame = CGRectMake(lx, 0, l.bounds.size.width, bh);
        [b addSubview:l];
        b.accessibilityLabel = l.text;
        CGFloat w = lx + l.bounds.size.width + (_md ? 16 : 12);
        b.frame = CGRectMake(x, 0, w, bh);
        [b addTarget:self action:@selector(presetTapped:) forControlEvents:UIControlEventTouchUpInside];
        if (i < own.count) [b addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(presetHeld:)]];
        [_presets addSubview:b];
        x += w + 8;
    }
    _presets.contentSize = CGSizeMake(MAX(0, x - 8), _md ? MAX(48, ceil([t m3FontOfSize:14 wght:600].lineHeight) + 22) : 36);
}
- (NSDictionary *)presetAt:(NSInteger)i {
    NSArray *all = [CLDOwnPresets() arrayByAddingObjectsFromArray:CLDBuiltInPresets()];
    return i >= 0 && i < (NSInteger)all.count ? all[(NSUInteger)i] : nil;
}
- (void)presetTapped:(UIButton *)b {
    NSDictionary *p = [self presetAt:b.tag];
    if (!p) return;
    CLDHapticSelect();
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
    CGFloat h = 0, sa = 0, b = 0;
    [_colors[(NSUInteger)_well] getHue:&h saturation:&sa brightness:&b alpha:NULL];
    if (sa > 0.02) _hue = h;   // white / grey keep the hue the wheel had
    _sat = sa; _val = b;
}
- (UIImage *)wheelImage:(CGFloat)side {
    CGFloat sc = UIScreen.mainScreen.scale;
    size_t n = (size_t)(side * sc);
    uint8_t *px = calloc(n * n, 4);
    if (!px) return nil;
    CGFloat c = n / 2.0, R = c - 1;
    for (size_t y = 0; y < n; y++) for (size_t x = 0; x < n; x++) {
        CGFloat dx = x - c, dy = y - c, r = sqrt(dx * dx + dy * dy);
        if (r > R + 1) continue;
        CGFloat h = atan2(dy, dx) / (2 * M_PI); if (h < 0) h += 1;
        CGFloat sa = MIN(1, r / R), rr, gg, bb;
        UIColor *col = [UIColor colorWithHue:h saturation:sa brightness:1 alpha:1];
        [col getRed:&rr green:&gg blue:&bb alpha:NULL];
        CGFloat a = MIN(1, MAX(0, R + 1 - r));   // a soft rim
        uint8_t *p = px + (y * n + x) * 4;
        p[0] = (uint8_t)(rr * 255 * a); p[1] = (uint8_t)(gg * 255 * a); p[2] = (uint8_t)(bb * 255 * a); p[3] = (uint8_t)(255 * a);
    }
    CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(px, n, n, 8, n * 4, sp, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGImageRef img = ctx ? CGBitmapContextCreateImage(ctx) : NULL;
    UIImage *out = img ? [UIImage imageWithCGImage:img scale:sc orientation:UIImageOrientationUp] : nil;
    if (img) CGImageRelease(img);
    if (ctx) CGContextRelease(ctx);
    CGColorSpaceRelease(sp);
    free(px);
    return out;
}
- (void)wheelMoved:(UIGestureRecognizer *)g {
    CGPoint p = [g locationInView:_wheel];
    CGFloat c = _wheel.bounds.size.width / 2, dx = p.x - c, dy = p.y - c;
    CGFloat h = atan2(dy, dx) / (2 * M_PI); if (h < 0) h += 1;
    _hue = h;
    _sat = MIN(1, sqrt(dx * dx + dy * dy) / MAX(1, c));
    if (_val < 0.15) _val = 1;   // a black circle picked on the wheel lights up
    if (_well >= (NSInteger)_colors.count) _well = 0;
    _colors[(NSUInteger)_well] = [UIColor colorWithHue:_hue saturation:_sat brightness:_val alpha:1];
    if (g.state == UIGestureRecognizerStateBegan || [g isKindOfClass:UITapGestureRecognizer.class]) CLDHapticSelect();
    [self refresh];
}
// The tone strip: from a pale tint (left) through the full colour (middle) to a deep one (right).
- (void)stripMoved:(UIGestureRecognizer *)g {
    UIView *v = g.view;
    CGFloat x = MIN(1, MAX(0, [g locationInView:v].x / MAX(1, v.bounds.size.width)));
    if (_well >= (NSInteger)_colors.count) _well = 0;
    (void)v;
    _val = MAX(0.05, x);
    _colors[(NSUInteger)_well] = [UIColor colorWithHue:_hue saturation:_sat brightness:_val alpha:1];
    if (g.state == UIGestureRecognizerStateBegan || [g isKindOfClass:UITapGestureRecognizer.class]) CLDHapticSelect();
    [self refresh];
}
- (void)wellTapped:(UIButton *)w {
    _well = w.tag;
    [self pickHueFromWell];
    CLDHapticSelect();
    [self refresh];
}
- (void)wellHeld:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan || _colors.count <= 2) return;
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    [self dropColor:g.view.tag];
}
- (void)addTapped {
    if (_colors.count >= kMostColors) return;
    [_colors addObject:[UIColor colorWithHue:fmod(_hue + 0.15, 1) saturation:0.7 brightness:1 alpha:1]];
    _well = (NSInteger)_colors.count - 1;
    [self pickHueFromWell];
    CLDHapticSelect();
    [self refresh];
}
- (void)speedChanged {
    _secs = kSpeeds[MAX(0, MIN(3, _speed.selectedSegmentIndex))];
    [self refresh];
}

#pragma mark - layout and drawing

- (void)layoutSubviews {
    [super layoutSubviews];
    if (_md) { [self layoutMd]; return; }
    CGFloat W = self.bounds.size.width, y = 0;
    _previewBox.frame = CGRectMake(0, y, W, 64);
    y += 76;
    _presetTitle.frame = CGRectMake(2, y, W - 4, 16); y += 20;
    _presets.frame = CGRectMake(0, y, W, 36); y += 48;
    _colorTitle.frame = CGRectMake(2, y, W - 4, 16); y += 22;
    // the band and, under it, a dot per colour where that colour sits in the band
    _bar.frame = CGRectMake(0, y, W, 28);
    _barLayer.frame = _bar.bounds;
    y += 36;
    NSUInteger n = _colors.count;
    for (NSUInteger i = 0; i < kMostColors; i++) {
        UIButton *w = _wells[i];
        w.hidden = i >= n;
        if (w.hidden) continue;
        CGFloat cx = n > 1 ? 18 + (W - 36) * i / (CGFloat)(n - 1) : W / 2;
        w.bounds = CGRectMake(0, 0, 32, 32);   // the unchosen dots are scaled: no frame under a transform
        w.center = CGPointMake(cx, y + 16);
    }
    y += 44;
    for (NSUInteger i = 0; i < _sliders.count; i++) {
        _sliderIcons[i].frame = CGRectMake(0, y, 28, 24);
        _sliderNames[i].frame = CGRectMake(40, y, W - 40 - 60, 24);
        _sliderValues[i].frame = CGRectMake(W - 60, y, 56, 24);
        y += 26;
        _sliders[i].frame = CGRectMake(36, y, W - 40, 48);
        y += 54;
    }
    y += 4;
    _add.enabled = _colors.count < kMostColors;
    _add.alpha = _add.enabled ? 1 : 0.45;
    NSArray *rows = @[_add, _save, _keep, _reset];
    for (NSUInteger i = 0; i < rows.count; i++) {
        UIButton *r = rows[i];
        r.frame = CGRectMake(0, y, W, 52);
        r.layer.cornerRadius = 6;
        r.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner | kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
        if (i == 0) { r.layer.cornerRadius = 18; r.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner; }
        if (i == rows.count - 1) { r.layer.cornerRadius = 18; r.layer.maskedCorners = kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner; }
        y += 54;
    }
    _speedTitle.hidden = _speed.hidden = YES;   // 2.1.69: nicks are painted still
    _note.frame = CGRectMake(2, y + 2, W - 4, 32);
    [self placeBand];
}

- (void)placeMarks {
    if (_well >= (NSInteger)_colors.count) return;
    UIColor *c = _colors[(NSUInteger)_well];
    CGFloat R = _wheel.bounds.size.width / 2;
    _hueMark.center = CGPointMake(CGRectGetMidX(_wheel.frame) + cos(_hue * 2 * M_PI) * _sat * R, CGRectGetMidY(_wheel.frame) + sin(_hue * 2 * M_PI) * _sat * R);
    _toneMark.center = CGPointMake(CGRectGetMinX(_toneStrip.frame) + _val * _toneStrip.bounds.size.width, CGRectGetMidY(_toneStrip.frame));
    _hueMark.backgroundColor = [UIColor colorWithHue:_hue saturation:_sat brightness:1 alpha:1];
    _toneMark.backgroundColor = c;
}

- (void)placeBand {
    CGFloat W = _previewBox.bounds.size.width, H = _previewBox.bounds.size.height;
    if (W < 1) return;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _holder.frame = _previewBox.bounds;
    CGFloat lineH = _md ? 44 : 30;
    _text.frame = CGRectMake(8, (H - lineH) / 2, W - 16, lineH);
    // 2.1.69: the colours once across the name, still — as the nick is painted now; 22.12: from its first letter to its last
    // (the reference's paint), not across the whole box
    CGFloat textW = MIN(W - 16, ceil([(NSString *)_text.string sizeWithAttributes:@{ NSFontAttributeName: _shownFont }].width));
    NSMutableArray *cycle = [NSMutableArray array];
    for (UIColor *c in _colors) [cycle addObject:(id)c.CGColor];
    if (cycle.count == 1) [cycle addObject:cycle.firstObject];
    _band.colors = cycle;
    _band.anchorPoint = CGPointMake(0, 0.5);
    _band.bounds = CGRectMake(0, 0, MAX(textW, 2), H);
    _band.position = CGPointMake((W - textW) / 2, H / 2);
    _holder.backgroundColor = (__bridge CGColorRef)cycle.lastObject;   // the last colour held past the end, as on the nick
    [_band removeAnimationForKey:@"flow"];
    [CATransaction commit];
}

- (void)setFontID:(NSString *)fid {
    _fontID = [fid copy];
    CGFloat size = _md ? 29 : 24;
    UIFont *f = fid.length ? CLDNickFont(fid, size * CLDNickFontScale(fid)) : nil;
    _shownFont = f ?: _md ? [CLDTheme.shared m3FontOfSize:29 wght:800] : [UIFont systemFontOfSize:24 weight:UIFontWeightBold];
    _text.font = (__bridge CFTypeRef)_shownFont;
    _text.fontSize = _shownFont.pointSize;
    [self setNeedsLayout];
}

- (void)refresh {
    for (NSUInteger i = 0; i < _wells.count; i++) {
        UIButton *w = _wells[i];
        if (i < _colors.count) w.backgroundColor = _colors[i];
        BOOL on = (NSInteger)i == _well;
        // 19.12 (kit №11): the chosen colour — a scalloped seal with a tick; the others — round dots
        w.layer.borderWidth = 0;
        CAShapeLayer *m = nil;
        if (on) { m = [CAShapeLayer layer]; m.path = CLDSealPath(CGRectMake(0, 0, 32, 32)).CGPath; }
        w.layer.mask = m;
        w.layer.cornerRadius = on ? 0 : 16;
        CGFloat bright = 1; [(i < _colors.count ? _colors[i] : UIColor.whiteColor) getWhite:&bright alpha:NULL];
        [w setImage:on ? [UIImage cld_symbol:@"checkmark" size:14 weight:UIImageSymbolWeightBold] : nil
           forState:UIControlStateNormal];
        w.tintColor = bright > 0.7 ? UIColor.blackColor : UIColor.whiteColor;
        if (_md) { [self dotMd:w color:i < _colors.count ? _colors[i] : UIColor.whiteColor on:on]; continue; }
        w.transform = on ? CGAffineTransformIdentity : CGAffineTransformMakeScale(0.86, 0.86);
        w.accessibilityLabel = [NSString stringWithFormat:CLDL(@"Цвет %lu"), (unsigned long)i + 1];
        w.accessibilityTraits = on ? (UIAccessibilityTraitButton | UIAccessibilityTraitSelected) : UIAccessibilityTraitButton;
    }
    NSMutableArray *band = [NSMutableArray array];
    for (UIColor *c in _colors) [band addObject:(id)c.CGColor];
    if (band.count == 1) [band addObject:band.firstObject];
    CGFloat vals[3] = { round(_hue * 360), round(_sat * 100), round(_val * 100) };
    if (vals[0] >= 360) vals[0] = 359;
    for (NSUInteger i = 0; i < _sliders.count; i++) {
        _sliders[i].value = vals[i];
        _sliderValues[i].text = [NSString stringWithFormat:_md ? (i ? @"%.0f %%" : @"%.0f°") : @"%.0f", vals[i]];
    }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _barLayer.colors = band;
    [CATransaction commit];
    NSMutableArray *tones = @[(id)UIColor.blackColor.CGColor, (id)[UIColor colorWithHue:_hue saturation:_sat brightness:1 alpha:1].CGColor].mutableCopy;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _toneLayer.colors = tones;
    [CATransaction commit];
    [self setNeedsLayout];
}

// frame 10: a dot of 30 with a white ring; the chosen one has the check
- (void)dotMd:(UIButton *)w color:(UIColor *)color on:(BOOL)on {
    w.backgroundColor = UIColor.clearColor;
    w.layer.mask = nil;
    w.transform = CGAffineTransformIdentity;
    UIImage *tick = on ? [[UIImage cld_glyph:@"checkmark" box:20] imageWithTintColor:w.tintColor] : nil;
    UIImage *dot = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(30, 30)] imageWithActions:^(__unused UIGraphicsImageRendererContext *c) {
        UIBezierPath *p = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(1, 1, 28, 28)];
        [color setFill]; [p fill];
        [UIColor.whiteColor setStroke]; p.lineWidth = 2; [p stroke];
        [tick drawInRect:CGRectMake(5, 5, 20, 20)];
    }];
    [w setImage:[dot imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal] forState:UIControlStateNormal];
    w.accessibilityLabel = [NSString stringWithFormat:CLDL(@"Цвет %lu"), (unsigned long)w.tag + 1];
    w.accessibilityTraits = UIAccessibilityTraitButton | (on ? UIAccessibilityTraitSelected : 0);
    __weak typeof(self) ws = self;
    NSInteger tag = w.tag;
    w.accessibilityCustomActions = _colors.count > 2 ? @[[[UIAccessibilityCustomAction alloc] initWithName:CLDL(@"Убрать цвет")
        actionHandler:^BOOL(__unused UIAccessibilityCustomAction *a) { [ws dropColor:tag]; return YES; }]] : nil;
}
- (void)dropColor:(NSInteger)i {
    if (_colors.count <= 2 || i < 0) return;
    [_colors removeObjectAtIndex:(NSUInteger)MIN(i, (NSInteger)_colors.count - 1)];
    _well = MIN(_well, (NSInteger)_colors.count - 1);
    [self pickHueFromWell];
    [self refresh];
}

- (void)saveTapped {
    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
    NSMutableArray *hex = [NSMutableArray array];
    for (UIColor *c in _colors) [hex addObject:CLDHexOf(c)];
    if (self.onSave) self.onSave(@{ @"c": hex, @"s": @0 });   // still: nothing flows any more
}
- (void)resetTapped {
    CLDHapticSelect();
    if (self.onSave) self.onSave(nil);
}
@end
