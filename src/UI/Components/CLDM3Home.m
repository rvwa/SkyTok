// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDM3Home.h"
#import "CLDM3Motion.h"
#import "CLDRowView.h"
#import "CLDGlyph.h"
#import "CLDLoc.h"
#import "CLDSettings.h"
#import "CLDTouch.h"

UIImage *CLDKonataPicture(void);   // CLDKonata.x

static UIColor *Pair(uint32_t light, uint32_t dark) { return [CLDTheme.shared packageLight:light dark:dark]; }

UIBezierPath *CLDCookiePath(CGFloat side, NSInteger lobes) {
    UIBezierPath *p = [UIBezierPath bezierPath];
    CGFloat k = side / 100;
    NSInteger n = lobes * 24;
    for (NSInteger i = 0; i < n; i++) {
        CGFloat a = 2 * M_PI * i / n - M_PI_2, r = 44 + 2.25 * cos(lobes * (a + M_PI_2));
        CGPoint at = CGPointMake((50 + r * cos(a)) * k, (50 + r * sin(a)) * k);
        if (i) [p addLineToPoint:at]; else [p moveToPoint:at];
    }
    [p closePath];
    return p;
}
static UIView *Drawn(CGSize box, void (^add)(UIView *v)) {
    UIView *v = [[UIView alloc] initWithFrame:(CGRect){ CGPointZero, box }];
    v.userInteractionEnabled = NO;
    add(v);
    return v;
}
static CAShapeLayer *Line(UIBezierPath *path, UIColor *ink, CGFloat width) {
    CAShapeLayer *l = [CAShapeLayer layer];
    l.path = path.CGPath;
    l.fillColor = nil;
    l.strokeColor = ink.CGColor;
    l.lineWidth = width;
    l.lineCap = kCALineCapRound;
    l.lineJoin = kCALineJoinRound;
    return l;
}
UIView *CLDCookieLine(CGFloat side, NSInteger lobes, UIColor *line) {
    return Drawn(CGSizeMake(side, side), ^(UIView *v) { [v.layer addSublayer:Line(CLDCookiePath(side, lobes), line, side * 0.035)]; });
}
// A shape filled from one colour at the top to another at the foot.
static UIView *Faded(CGSize box, CAShapeLayer *shape, UIColor *top, UIColor *bottom) {
    return Drawn(box, ^(UIView *v) {
        CAGradientLayer *g = [CAGradientLayer layer];
        g.frame = v.bounds;
        g.colors = @[(id)top.CGColor, (id)bottom.CGColor];
        shape.frame = v.bounds;
        g.mask = shape;
        [v.layer addSublayer:g];
    });
}
static UIImageView *Glyph(NSString *name, CGFloat box, UIColor *top, UIColor *bottom, CGFloat alpha) {
    UIImageView *v = [[UIImageView alloc] initWithImage:[UIImage cld_glyph:name box:box top:top bottom:bottom]];
    v.alpha = alpha;
    return v;
}
static UIView *Wave(CGFloat w) {
    return Drawn(CGSizeMake(w, 10), ^(UIView *v) {
        UIBezierPath *p = [UIBezierPath bezierPath];
        [p moveToPoint:CGPointMake(0, 5)];
        for (CGFloat x = 0; x < w; x += 28) {
            [p addQuadCurveToPoint:CGPointMake(x + 14, 5) controlPoint:CGPointMake(x + 7, 1)];
            [p addQuadCurveToPoint:CGPointMake(x + 28, 5) controlPoint:CGPointMake(x + 21, 9)];
        }
        [v.layer addSublayer:Line(p, [CLDTheme.shared role:CLDRoleWave], 1.6)];
        v.alpha = 0.85;
    });
}
static UIImageView *Konata(void) {
    UIImageView *v = [[UIImageView alloc] initWithImage:CLDKonataPicture()];
    v.contentMode = UIViewContentModeScaleAspectFit;
    return v;
}
static BOOL Light(void) { return CLDTheme.shared.menuLight; }

@interface CLDM3Mark : NSObject {
@public
    UIView *view;
    CGFloat turn;
    CGRect (^where)(CGSize);
}
@end
@implementation CLDM3Mark
@end

@implementation CLDM3Tile {
    CGFloat _c[4];
    CAShapeLayer *_mask;
    NSMutableArray<CLDM3Mark *> *_marks;
    NSMutableArray<UILabel *> *_words;
    CLDSealToggle *_corner;
    void (^_changed)(BOOL);
}
- (instancetype)initWithFill:(UIColor *)fill corners:(const CGFloat[4])corners {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    for (int i = 0; i < 4; i++) _c[i] = corners[i];
    _marks = [NSMutableArray array];
    _words = [NSMutableArray array];
    _side = 13; _foot = 13; _gap = 0;
    _align = NSTextAlignmentNatural;
    _mask = [CAShapeLayer layer];
    self.layer.mask = _mask;
    self.fill = fill;
    self.waveInk = CLDTheme.shared.menuAccent;
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    [self addTarget:self action:@selector(fire) forControlEvents:UIControlEventTouchUpInside];
    return self;
}
- (void)setFill:(UIColor *)fill { _fill = fill; self.backgroundColor = fill; }
- (void)fire { if (self.onTap) { CLDHapticLight(); self.onTap(); } }
- (UILabel *)say:(NSString *)text size:(CGFloat)size wght:(CGFloat)wght ink:(UIColor *)ink lines:(NSInteger)lines {
    UILabel *l = [UILabel new];
    l.text = text;
    l.font = [CLDTheme.shared m3FontOfSize:size wght:wght];
    l.textColor = ink;
    l.numberOfLines = lines;
    l.adjustsFontSizeToFitWidth = YES;
    l.minimumScaleFactor = 0.7;
    l.userInteractionEnabled = NO;
    [self addSubview:l];
    [_words addObject:l];
    self.accessibilityLabel = self.accessibilityLabel.length ? [NSString stringWithFormat:@"%@, %@", self.accessibilityLabel, text] : text;
    return l;
}
- (void)addSwitchOn:(BOOL)on changed:(void (^)(BOOL))changed {
    _changed = [changed copy];
    _corner = [CLDSealToggle new];
    [_corner setOn:on animated:NO];
    [_corner addTarget:self action:@selector(cornerChanged) forControlEvents:UIControlEventValueChanged];
    [self addSubview:_corner];
    self.accessibilityValue = on ? CLDL(@"включено") : CLDL(@"выключено");
    if (!self.accessibilityCustomActions.count)
        self.accessibilityCustomActions = @[[[UIAccessibilityCustomAction alloc] initWithName:CLDL(@"Включить или выключить") target:self selector:@selector(sayFlip)]];
}
- (BOOL)sayFlip { [self flip]; return YES; }
- (void)flip { [_corner setOn:!_corner.isOn animated:YES]; [self cornerChanged]; }
- (void)cornerChanged {
    CLDHapticSelect();
    if (_changed) _changed(_corner.isOn);
    self.accessibilityValue = _corner.isOn ? CLDL(@"включено") : CLDL(@"выключено");
}
- (void)mark:(UIView *)view turn:(CGFloat)degrees where:(CGRect (^)(CGSize))where {
    CLDM3Mark *m = [CLDM3Mark new];
    m->view = view; m->turn = degrees; m->where = [where copy];
    view.userInteractionEnabled = NO;
    [self insertSubview:view atIndex:_marks.count];
    [_marks addObject:m];
    [self setNeedsLayout];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize s = self.bounds.size;
    if (s.width < 2 || s.height < 2) return;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _mask.frame = self.bounds;
    _mask.path = CLDFourCorners(self.bounds, _c).CGPath;
    [CATransaction commit];
    // «where» is written for left to right; the mirror keeps a picture away from its words
    BOOL rtl = self.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
    for (CLDM3Mark *m in _marks) {
        CGRect r = m->where(s);
        if (rtl) r.origin.x = s.width - CGRectGetMaxX(r);
        m->view.transform = CGAffineTransformIdentity;
        if (!CGSizeEqualToSize(m->view.bounds.size, r.size)) m->view.bounds = (CGRect){ CGPointZero, r.size };
        m->view.center = CGPointMake(CGRectGetMidX(r), CGRectGetMidY(r));
        m->view.transform = CGAffineTransformMakeRotation(m->turn * M_PI / 180);
    }
    _corner.frame = CGRectMake(rtl ? 12 : s.width - 12 - 52, 12, 52, 32);
    CGFloat w = s.width - _side * 2, y = s.height - _foot;
    NSTextAlignment a = _align;
    if (rtl && a == NSTextAlignmentRight) a = NSTextAlignmentLeft;
    else if (a == NSTextAlignmentNatural) a = rtl ? NSTextAlignmentRight : NSTextAlignmentLeft;
    for (UILabel *l in _words.reverseObjectEnumerator) {
        l.textAlignment = a;
        CGFloat h = ceil([l sizeThatFits:CGSizeMake(w, CGFLOAT_MAX)].height);
        CGFloat most = ceil(l.font.lineHeight * MAX(1, l.numberOfLines)) + 1;
        h = MIN(h, most);
        y -= h;
        l.frame = CGRectMake(_side, y, w, h);
        y -= _gap;
    }
}
@end

@implementation CLDM3Quick {
    NSString *_key;
    CLDSealToggle *_switch;
    UILabel *_name, *_sub;
    UIView *_markOn, *_markOff, *_ringOn, *_ringOff;
    UILongPressGestureRecognizer *_held;
    CGFloat _at;   // how far the ground has gone to its lit colour, 0…1
}
- (instancetype)initWithTitle:(NSString *)title sub:(NSString *)sub key:(NSString *)key glyph:(NSString *)glyph turn:(CGFloat)turn {
    const CGFloat c[4] = { 22, 22, 22, 22 };
    CLDTheme *t = CLDTheme.shared;
    if (!(self = [super initWithFill:[t role:CLDRoleContainerHigh] corners:c])) return nil;
    _key = [key copy];
    self.side = 11; self.foot = 9; self.gap = 3;
    BOOL light = Light();
    if (glyph) {
        CGRect (^ring)(CGSize) = ^CGRect(CGSize s) { return CGRectMake(s.width - 105, 10, 144, 144); };
        CGRect (^pic)(CGSize) = ^CGRect(CGSize s) { return CGRectMake(s.width - 86, 37, 113, 113); };
        _ringOff = CLDCookieLine(144, 9, Pair(0x547FC0, 0x547FC0));
        _ringOn = CLDCookieLine(144, 9, [t role:CLDRoleSelectionInk]);
        _markOff = Glyph(glyph, 113, Pair(0x90B3E6, 0xF4F5F7), Pair(0x6086BE, 0x454C5D), light ? 0.34 : 0.55);
        _markOn = Glyph(glyph, 113, Pair(0x345EA7, 0x3F68AB), Pair(0x6596DE, 0xADC9FB), light ? 0.39 : 0.55);
        [self mark:_ringOff turn:0 where:ring];
        [self mark:_ringOn turn:0 where:ring];
        [self mark:_markOff turn:turn where:pic];
        [self mark:_markOn turn:turn where:pic];
    } else {
        UIView *wave = Wave(480);
        [self mark:wave turn:0 where:^CGRect(CGSize s) { return CGRectMake(0, 61, 480, 10); }];
        [self mark:Konata() turn:-14 where:^CGRect(CGSize s) { return CGRectMake(11, 15, 22, 22); }];
        [self mark:Konata() turn:0 where:^CGRect(CGSize s) { return CGRectMake(33, 35, 31, 31); }];
        [self mark:Konata() turn:28 where:^CGRect(CGSize s) { return CGRectMake(MIN(78, s.width - 97), 8, 30, 30); }];
    }
    _name = [self say:title size:14.2 wght:750 ink:[t role:CLDRoleOnSurface] lines:2];
    _sub = [self say:sub size:10.5 wght:400 ink:[t role:CLDRoleTileSub] lines:2];
    _switch = [CLDSealToggle new];
    [_switch setOn:[CLDSettings.shared boolForKey:key] animated:NO];
    [_switch addTarget:self action:@selector(knob) forControlEvents:UIControlEventValueChanged];
    [self addSubview:_switch];
    self.accessibilityLabel = title;
    self.accessibilityHint = sub;
    [self paint:_switch.isOn ? 1 : 0];
    __weak typeof(self) ws = self;
    self.onTap = ^{
        CLDM3Quick *me = ws;
        if (!me || (me.may && !me.may())) return;
        [me->_switch setOn:!me->_switch.isOn animated:YES];
        [me switched];
    };
    // the same key changed elsewhere (its own page, an import): the tile shows the stored value
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(stored) name:CLDSettingsDidChangeNotification object:nil];
    return self;
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (void)setSubNow:(NSString *(^)(BOOL))subNow { _subNow = [subNow copy]; if (_subNow) _sub.text = _subNow(_switch.isOn); [self setNeedsLayout]; }
- (void)setOnHold:(void (^)(void))onHold {
    _onHold = [onHold copy];
    if (_held || !onHold) return;
    _held = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(held:)];
    [self addGestureRecognizer:_held];
    self.accessibilityCustomActions = @[[[UIAccessibilityCustomAction alloc] initWithName:CLDL(@"Настроить") target:self selector:@selector(sayHold)]];
}
- (BOOL)sayHold { if (_onHold) _onHold(); return YES; }
- (void)held:(UILongPressGestureRecognizer *)g { if (g.state == UIGestureRecognizerStateBegan && _onHold) _onHold(); }
- (void)stored {
    dispatch_async(dispatch_get_main_queue(), ^{
        BOOL on = [CLDSettings.shared boolForKey:self->_key];
        if (on == self->_switch.isOn) return;
        [self->_switch setOn:on animated:self.window != nil];
        [self go:self.window != nil];
    });
}
- (void)knob {
    if (self.may && !self.may()) { [_switch setOn:!_switch.isOn animated:YES]; return; }
    [self switched];
}
- (void)switched {
    [CLDSettings.shared setBoolFromTouch:_switch.isOn forKey:_key];
    CLDHapticSelect();
    [self go:YES];
}
- (void)paint:(CGFloat)k {
    _at = k;
    CLDTheme *t = CLDTheme.shared;
    self.fill = CLDBentoMix([t role:CLDRoleContainerHigh], [t role:CLDRoleSelection], k);
    BOOL light = Light();
    _ringOff.alpha = 0.16 * (1 - k); _ringOn.alpha = 0.16 * k;
    _markOff.alpha = (light ? 0.34 : 0.55) * (1 - k); _markOn.alpha = (light ? 0.39 : 0.55) * k;
    _name.textColor = CLDBentoMix([t role:CLDRoleOnSurface], [t role:CLDRoleSelectionInk], k);
    _sub.textColor = CLDBentoMix([t role:CLDRoleTileSub], [t role:CLDRoleSelectionInk], k);
    self.accessibilityValue = _switch.isOn ? CLDL(@"включено") : CLDL(@"выключено");
}
// MOTION.md: the ground goes from what it is now to its new colour in 220 ms, 1 − (1 − t)^2.8
- (void)go:(BOOL)animated {
    if (_subNow) { _sub.text = _subNow(_switch.isOn); [self setNeedsLayout]; }
    CGFloat to = _switch.isOn ? 1 : 0, from = _at;
    if (!animated || CLDMenuCalm()) { CLDMotionStop(self, @"ground"); [self paint:to]; return; }
    __weak CLDM3Quick *ws = self;
    CLDMotionRun(self, @"ground", 0.22, ^(CGFloat x) { [ws paint:from + (to - from) * (1 - pow(1 - x, 2.8))]; }, nil);
}
- (void)layoutSubviews {
    [super layoutSubviews];
    BOOL rtl = self.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
    _switch.frame = CGRectMake(rtl ? 11 : self.bounds.size.width - 11 - 52, 12, 52, 32);
}
@end

static UIView *Telegram(void) {
    CAShapeLayer *l = [CAShapeLayer layer];
    UIBezierPath *p = [UIBezierPath bezierPath];
    [p moveToPoint:CGPointMake(5, 24)];
    [p addLineToPoint:CGPointMake(60, 1)];
    [p addQuadCurveToPoint:CGPointMake(66, 8) controlPoint:CGPointMake(68, -1)];
    [p addLineToPoint:CGPointMake(60, 46)];
    [p addQuadCurveToPoint:CGPointMake(53, 49) controlPoint:CGPointMake(59, 52)];
    [p addLineToPoint:CGPointMake(36, 37)];
    [p addQuadCurveToPoint:CGPointMake(37, 29) controlPoint:CGPointMake(32, 34)];
    [p addLineToPoint:CGPointMake(53, 14)];
    [p addQuadCurveToPoint:CGPointMake(51, 13) controlPoint:CGPointMake(55, 11)];
    [p addLineToPoint:CGPointMake(24, 31)];
    [p addQuadCurveToPoint:CGPointMake(17, 32) controlPoint:CGPointMake(21, 33)];
    [p addLineToPoint:CGPointMake(5, 29)];
    [p addQuadCurveToPoint:CGPointMake(5, 24) controlPoint:CGPointMake(0, 27)];
    [p closePath];
    l.path = p.CGPath;
    return Faded(CGSizeMake(68, 52), l, Pair(0x214F94, 0xFFFFFF), Pair(0x5F8AD0, 0x7184A7));
}
static UIView *Branches(void) {
    UIBezierPath *p = [UIBezierPath bezierPath];
    [p moveToPoint:CGPointMake(10, 47)]; [p addLineToPoint:CGPointMake(10, 24)];
    [p addQuadCurveToPoint:CGPointMake(26, 8) controlPoint:CGPointMake(10, 8)]; [p addLineToPoint:CGPointMake(33, 8)];
    [p moveToPoint:CGPointMake(10, 46)];
    [p addQuadCurveToPoint:CGPointMake(25, 30) controlPoint:CGPointMake(10, 30)]; [p addLineToPoint:CGPointMake(33, 30)];
    for (NSValue *c in @[@(CGPointMake(40, 8)), @(CGPointMake(40, 30)), @(CGPointMake(10, 51))]) {
        CGPoint o = c.CGPointValue;
        [p appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(o.x - 6, o.y - 6, 12, 12)]];
    }
    return Faded(CGSizeMake(54, 59), Line(p, UIColor.blackColor, 5), Pair(0x214F94, 0xFFFFFF), Pair(0x337DBD, 0xB7EBF5));
}
static UIView *Phone(void) {
    UIView *box = Drawn(CGSizeMake(87, 120), ^(UIView *v) {
        UIColor *ink = Pair(0x548ACA, 0xFFFFFF);
        CALayer *in = [CALayer layer];
        in.frame = v.bounds;
        UIBezierPath *words = [UIBezierPath bezierPath];
        [words moveToPoint:CGPointMake(24, 96)]; [words addLineToPoint:CGPointMake(58, 96)];
        [words moveToPoint:CGPointMake(24, 104)]; [words addLineToPoint:CGPointMake(42, 104)];
        [in addSublayer:Line([UIBezierPath bezierPathWithRoundedRect:CGRectMake(16, 12, 62, 106) cornerRadius:12], ink, 3)];
        [in addSublayer:Line(words, ink, 4)];
        CATransform3D t = CATransform3DMakeTranslation(0.5, 0, 0);
        in.transform = CATransform3DRotate(t, -16 * M_PI / 180, 0, 0, 1);
        [v.layer addSublayer:in];
    });
    box.alpha = Light() ? 0.35 : 0.68;
    return box;
}

CLDM3Tile *CLDM3Link(NSInteger which, NSString *title, void (^go)(void)) {
    CLDTheme *t = CLDTheme.shared;
    const CGFloat c[3][4] = { { 26, 12, 12, 26 }, { 12, 12, 12, 12 }, { 12, 26, 26, 12 } };
    CLDM3Tile *b = [[CLDM3Tile alloc] initWithFill:[t role:which == 0 ? CLDRoleLinkChannel : which == 1 ? CLDRoleIndigo : CLDRoleLinkSource] corners:c[which]];
    b.side = 5; b.foot = 6;
    b.align = NSTextAlignmentCenter;
    b.onTap = go;
    if (which == 0) [b mark:Telegram() turn:0 where:^CGRect(CGSize s) { return CGRectMake(round((s.width - 68) / 2), 10, 68, 52); }];
    else if (which == 1) [b mark:Glyph(@"forum", 66, Pair(0x353677, 0xFFFFFF), Pair(0x797AD0, 0x676B9A), 1) turn:0
                            where:^CGRect(CGSize s) { return CGRectMake(round((s.width - 66) / 2), 7, 66, 66); }];
    else [b mark:Branches() turn:0 where:^CGRect(CGSize s) { return CGRectMake(round((s.width - 54) / 2), 5, 54, 59); }];
    [b say:title size:16 wght:750 ink:[t role:which == 2 ? CLDRoleSelectionInk : CLDRoleOnSurface] lines:1];
    b.accessibilityTraits = UIAccessibilityTraitLink;
    return b;
}
CLDM3Tile *CLDM3Section(CLDM3Door kind, NSString *title, NSString *sub, NSString *glyph, void (^go)(void)) {
    CLDTheme *t = CLDTheme.shared;
    BOOL light = Light();
    const CGFloat c[4] = { 28, 28, 28, 28 };
    UIColor *fill = [t role:CLDRoleContainerHigh], *ink = [t role:CLDRolePrimary];
    switch (kind) {
        case CLDM3DoorProfile: fill = [t role:light ? CLDRoleSelection : CLDRolePrimaryContainer]; ink = light ? [t role:CLDRoleSelectionInk] : Pair(0xD5E5FF, 0xD5E5FF); break;
        case CLDM3DoorFeed:    fill = [t role:CLDRoleIce]; ink = [t role:CLDRoleIceInk]; break;
        case CLDM3DoorChats:   fill = [t role:CLDRoleIndigo]; ink = [t role:CLDRoleIndigoInk]; break;
        case CLDM3DoorFun:     fill = [t role:CLDRoleLilac]; ink = [t role:CLDRoleLilacInk]; break;
        default: break;
    }
    CLDM3Tile *b = [[CLDM3Tile alloc] initWithFill:fill corners:c];
    b.onTap = go;
    CGFloat dim = light ? 0.34 : 0.55;
    UIColor *top = Pair(0x99B6E0, 0xD0D2D8), *foot = Pair(0x4677B5, 0x373C49);
    switch (kind) {
        case CLDM3DoorProfile: {
            UIView *ring = CLDCookieLine(172, 12, [t role:CLDRoleOnSurface]);
            ring.alpha = 0.2;
            [b mark:ring turn:0 where:^CGRect(CGSize s) { return CGRectMake(s.width - 110, -70, 172, 172); }];
            [b mark:Glyph(@"person.crop.circle", 171, Pair(0x527EBE, 0x425D8D), UIColor.whiteColor, 1) turn:14
              where:^CGRect(CGSize s) { return CGRectMake(s.width - 99, -65, 171, 171); }];
            break;
        }
        case CLDM3DoorFeed: {
            [b mark:Phone() turn:0 where:^CGRect(CGSize s) { return CGRectMake(s.width - 88, 4, 87, 120); }];
            UIImageView *heart = [[UIImageView alloc] initWithImage:[UIImage cld_glyph:@"heart.fill" box:19] ?: [UIImage cld_glyph:@"heart" box:19]];
            heart.tintColor = Pair(0x548ACA, 0xFFFFFF);
            heart.alpha = light ? 0.35 : 0.68;
            [b mark:heart turn:0 where:^CGRect(CGSize s) { return CGRectMake(s.width - 29, 39, 19, 19); }];
            break;
        }
        case CLDM3DoorChats:
            [b mark:Glyph(@"bubble.left.and.bubble.right.fill", 112, Pair(0x7B7ECE, 0xFFFFFF), Pair(0x484BA9, 0x646A9A), light ? 0.28 : 0.41) turn:-15
              where:^CGRect(CGSize s) { return CGRectMake(s.width - 99, 30, 112, 112); }];
            break;
        case CLDM3DoorFun: {
            [b mark:Wave(125) turn:0 where:^CGRect(CGSize s) { return CGRectMake(s.width - 125, 79, 125, 10); }];
            UIImageView *far = Konata();
            far.alpha = 0.53;
            [b mark:far turn:-23 where:^CGRect(CGSize s) { return CGRectMake(s.width - 114, 16, 33, 33); }];
            [b mark:Konata() turn:0 where:^CGRect(CGSize s) { return CGRectMake(s.width - 79, 42, 44, 44); }];
            break;
        }
        case CLDM3DoorBadges:
            b.align = NSTextAlignmentRight;
            [b mark:Glyph(@"checkmark.seal", 110, top, foot, dim) turn:18 where:^CGRect(CGSize s) { return CGRectMake(-25, 24, 110, 110); }];
            break;
        default:
            [b mark:Glyph(glyph, 110, top, foot, dim) turn:kind == CLDM3DoorPrivacy ? -26 : -14 where:^CGRect(CGSize s) { return CGRectMake(s.width - 89, 24, 110, 110); }];
            break;
    }
    [b say:title size:18.2 wght:800 ink:ink lines:1];
    if (sub.length) [b say:sub size:12.7 wght:400 ink:ink lines:1];
    return b;
}
CLDM3Tile *CLDM3Other(NSString *title, NSString *glyph, CGFloat turn, BOOL wordsRight, const CGFloat corners[4], void (^go)(void)) {
    CLDTheme *t = CLDTheme.shared;
    CLDM3Tile *b = [[CLDM3Tile alloc] initWithFill:[t role:CLDRoleContainer] corners:corners];
    b.side = 10; b.foot = 10;
    if (wordsRight) b.align = NSTextAlignmentRight;
    b.onTap = go;
    [b mark:Glyph(glyph, 99, Pair(0x91ACD5, 0xD8DDE5), Pair(0x5277B2, 0x383D49), Light() ? 0.34 : 0.44) turn:turn
      where:^CGRect(CGSize s) { return CGRectMake(wordsRight ? -12 : s.width - 91, 18, 99, 99); }];
    [b say:title size:15 wght:750 ink:[t role:CLDRoleOnSurface] lines:2];
    return b;
}
