// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// 2.1.132 (owner 11.12, «про дизайн.txt»: «анимировать предпросмотры … предпросмотры должны быть интерактивны вместе с
// переключателями, например в чатах сообщения с анимацией зачёркиваются в зависимости от ползунков»). Six pictures after
// the designer's screens. Each is built once and laid out from its state; a switch changes the state and the layout moves
// to it on a spring. The looping ones (tab bar, feed, reposts, notifications) run only while they are on screen.
#import "CLDGlyph.h"
#import "CLDM3Motion.h"
#import "CLDLivePreview.h"
#import "CLDTheme.h"
#import "CLDSettings.h"
#import "CLDShapes.h"
#import "CLDLoc.h"
#import "CLDStreak.h"
#import "CLDM3Home.h"
#import "CLDMenuFont.h"
UIImage *CLDKonataPicture(void);   // CLDKonata.x

// as the switches read it (the always-on keys, the integrity guard)
static BOOL CLDPrefOn(NSString *k) { return [CLDSettings.shared boolForKey:k]; }
static UIImage *CLDSym(NSString *name, CGFloat pt, UIImageSymbolWeight w) {
    return [UIImage cld_symbol:name size:pt weight:w];
}
void CLDNickLeavePlain(UILabel *l);
static UILabel *CLDTextLabel(CGFloat size, UIFontWeight w) {
    UILabel *l = [UILabel new];
    l.font = [CLDTheme.shared menuFontOfSize:size weight:w];
    l.textColor = CLDTheme.shared.textPrimary;
    l.lineBreakMode = NSLineBreakByTruncatingTail;
    CLDNickLeavePlain(l);   // 16.12: a name in a picture is plain text, no badges or gradient
    return l;
}
// Moves to the new layout on a spring; at once when not animated.
static void CLDSpring(BOOL animated, double dur, CGFloat damping, void (^b)(void)) {
    if (!animated || CLDMenuCalm()) { [UIView performWithoutAnimation:b]; return; }   // «Уменьшение движения» in MD3: the end state at once
    [UIView animateWithDuration:dur delay:0 usingSpringWithDamping:damping initialSpringVelocity:0
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:b completion:nil];
}
// A line drawn through a label's text, from left to right (and taken back the other way).
static void CLDStrike(UILabel *l, BOOL on, BOOL animated) {
    CAShapeLayer *s = nil;
    for (CALayer *x in l.layer.sublayers) if ([x.name isEqualToString:@"cld.strike"]) { s = (CAShapeLayer *)x; break; }
    if (!s) {
        s = [CAShapeLayer layer];
        s.name = @"cld.strike";
        s.lineWidth = 1.6;
        s.lineCap = kCALineCapRound;
        s.fillColor = nil;
        s.strokeEnd = 0;
        [l.layer addSublayer:s];
    }
    CGSize b = l.bounds.size;
    CGFloat w = MIN(b.width, ceil([l sizeThatFits:CGSizeMake(CGFLOAT_MAX, b.height)].width));
    UIBezierPath *p = [UIBezierPath bezierPath];
    [p moveToPoint:CGPointMake(-1, round(b.height / 2) + 0.5)];
    [p addLineToPoint:CGPointMake(w + 1, round(b.height / 2) + 0.5)];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    s.frame = l.bounds;
    s.path = p.CGPath;
    s.strokeColor = CLDTheme.shared.textMuted.CGColor;
    [CATransaction commit];
    CGFloat want = on ? 1 : 0;
    if (s.strokeEnd == want) return;
    if (animated && !CLDMenuCalm()) {
        CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
        a.fromValue = @(s.presentationLayer ? s.presentationLayer.strokeEnd : s.strokeEnd);
        a.toValue = @(want);
        a.duration = 0.38;
        a.timingFunction = [CAMediaTimingFunction functionWithControlPoints:0.2 :0 :0 :1];
        [s addAnimation:a forKey:@"strike"];
    }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    s.strokeEnd = want;
    [CATransaction commit];
}
// A view that may carry a transform is placed by its bounds and centre.
static void CLDPut(UIView *v, CGRect r) {
    v.bounds = (CGRect){CGPointZero, r.size};
    v.center = CGPointMake(CGRectGetMidX(r), CGRectGetMidY(r));
}

#pragma mark - the base: header, settings, the loop

@interface CLDLivePreview ()
@property (nonatomic) CLDLivePreviewKind kind;
- (void)build;
- (void)place;                       // frames, colours and alphas from the state (no animation of its own)
- (BOOL)readState;                   // YES when something the picture shows has changed
- (void)apply:(BOOL)animated;
- (double)loopEvery;                 // 0: no loop
- (void)tick;
@end

@interface CLDLookPreview : CLDLivePreview
@end
@interface CLDFeedPreview : CLDLivePreview
@end
@interface CLDProfilePreview : CLDLivePreview
@end
@interface CLDRepostsPreview : CLDLivePreview
- (void)run;
- (void)take:(NSArray<NSNumber *> *)which;
- (void)refill;
@end
@interface CLDChatsPreview : CLDLivePreview
@end
@interface CLDPrivacyPreview : CLDLivePreview
@end
@interface CLDFunPreview : CLDLivePreview
@end
@interface CLDStreakPreview : CLDLivePreview
@end
@interface CLDExportPreview : CLDLivePreview
@end

@implementation CLDLivePreview {
    UILabel *_head;
    NSUInteger _loop;
}

static BOOL CLDMd(void) { return CLDTheme.shared.design == CLDDesignMaterial; }
+ (CGFloat)heightOf:(CLDLivePreviewKind)kind {
    if (CLDMd() && kind == CLDLivePreviewProfile) return 230;   // 23.12 (the design package, frame 6): a card without a name over it
    switch (kind) {
        case CLDLivePreviewLook: return 108;
        case CLDLivePreviewFeed: return 176;
        case CLDLivePreviewProfile: return 176;   // 18.12 (photo 14): the banner, the avatar over its foot, the counters
        case CLDLivePreviewReposts: return 118;
        case CLDLivePreviewChats: return 210;
        case CLDLivePreviewPrivacy: return 120;
        case CLDLivePreviewFun: return 136;
        case CLDLivePreviewStreak: return 128;
        case CLDLivePreviewExport: return 126;
    }
    return 120;
}
+ (NSString *)sectionOf:(CLDLivePreviewKind)kind {
    switch (kind) {
        case CLDLivePreviewLook: return CLDL(@"Оформление");
        case CLDLivePreviewFeed: return CLDL(@"Лента и видео");
        case CLDLivePreviewProfile: return CLDL(@"Профиль");
        case CLDLivePreviewReposts: return CLDL(@"Репосты");
        case CLDLivePreviewChats: return CLDL(@"Чаты");
        case CLDLivePreviewPrivacy: return CLDL(@"Приватность");
        case CLDLivePreviewFun: return CLDL(@"Смифняфки");
        case CLDLivePreviewStreak: return CLDL(@"Огонёк");
        case CLDLivePreviewExport: return CLDL(@"Экспорт и импорт");
    }
    return @"";
}

+ (instancetype)previewOf:(CLDLivePreviewKind)kind {
    Class c = CLDLivePreview.class;
    switch (kind) {
        case CLDLivePreviewLook: c = CLDLookPreview.class; break;
        case CLDLivePreviewFeed: c = CLDFeedPreview.class; break;
        case CLDLivePreviewProfile: c = CLDProfilePreview.class; break;
        case CLDLivePreviewReposts: c = CLDRepostsPreview.class; break;
        case CLDLivePreviewChats: c = CLDChatsPreview.class; break;
        case CLDLivePreviewPrivacy: c = CLDPrivacyPreview.class; break;
        case CLDLivePreviewFun: c = CLDFunPreview.class; break;
        case CLDLivePreviewStreak: c = CLDStreakPreview.class; break;
        case CLDLivePreviewExport: c = CLDExportPreview.class; break;
    }
    CLDLivePreview *p = [[c alloc] initWithFrame:CGRectMake(0, 0, 320, [self heightOf:kind])];
    p.kind = kind;
    [p build];
    [p readState];
    return p;
}

- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.backgroundColor = UIColor.clearColor;
        self.isAccessibilityElement = YES;
        _head = CLDTextLabel(11.5, UIFontWeightSemibold);
        [self addSubview:_head];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(changed:) name:CLDSettingsDidChangeNotification object:nil];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(changed:) name:CLDDesignDidChangeNotification object:nil];
    }
    return self;
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }

- (void)setAvatar:(UIImage *)avatar { _avatar = avatar; [self setNeedsLayout]; }
- (void)setNick:(NSString *)nick { _nick = [nick copy]; [self setNeedsLayout]; }
- (void)setHandle:(NSString *)handle { _handle = [handle copy]; [self setNeedsLayout]; }

- (void)changed:(__unused NSNotification *)n {
    dispatch_async(dispatch_get_main_queue(), ^{
        if ([self readState]) [self apply:self.window != nil];
    });
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    _loop++;
    if (!self.window) return;
    [self readState];
    [self apply:NO];
    if ([self loopEvery] > 0 && !CLDMenuCalm()) [self scheduleTick];
}
- (void)scheduleTick {
    NSUInteger tok = _loop;
    __weak typeof(self) ws = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)([self loopEvery] * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        CLDLivePreview *me = ws;
        if (!me || me->_loop != tok || !me.window) return;
        [me tick];
        [me scheduleTick];
    });
}
// A step of a sequence: it does not run once the picture has left the screen or a newer sequence began.
- (void)after:(double)s run:(void (^)(id me))b {
    NSUInteger tok = _loop;
    __weak typeof(self) ws = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(s * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        CLDLivePreview *me = ws;
        if (!me || me->_loop != tok || !me.window) return;
        b(me);
    });
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CLDTheme *t = CLDTheme.shared;
    _head.text = [NSString stringWithFormat:CLDL(@"%@ • Предпросмотр"), [CLDLivePreview sectionOf:self.kind]];
    _head.textColor = t.menuAccent;
    _head.frame = CGRectMake(4, 0, self.bounds.size.width - 8, 16);
    _head.hidden = [self bare];
    self.accessibilityLabel = _head.text;
    [UIView performWithoutAnimation:^{ [self place]; }];
}
- (BOOL)bare { return CLDMd() && self.kind == CLDLivePreviewProfile; }
- (CGRect)stage { if ([self bare]) return self.bounds; return CGRectMake(0, 24, self.bounds.size.width, MAX(0, self.bounds.size.height - 24)); }
- (void)build {}
- (void)place {}
- (BOOL)readState { return NO; }
- (void)apply:(BOOL)animated { CLDSpring(animated, 0.55, 0.82, ^{ [self place]; }); }
- (double)loopEvery { return 0; }
- (void)tick {}
@end

#pragma mark - Оформление: the bar

@implementation CLDLookPreview {
    UIView *_bar, *_sel, *_dot;
    NSArray<UIImageView *> *_icons;
    NSInteger _on, _design;
    BOOL _capsule, _flat;   // 22.12: _flat — the Material 3 navigation bar
}
- (void)build {
    _bar = [UIView new];
    _bar.layer.cornerCurve = kCACornerCurveContinuous;
    [self addSubview:_bar];
    _sel = [UIView new];
    _sel.layer.cornerCurve = kCACornerCurveContinuous;
    [_bar addSubview:_sel];
    _dot = [UIView new];
    _dot.layer.cornerRadius = 2.5;
    [_bar addSubview:_dot];
    NSMutableArray *a = [NSMutableArray array];
    for (NSString *n in @[@"house.fill", @"person.2.fill", @"envelope.fill", @""]) {
        UIImageView *iv = [[UIImageView alloc] initWithImage:n.length ? CLDSym(n, 17, UIImageSymbolWeightSemibold) : nil];
        iv.contentMode = n.length ? UIViewContentModeCenter : UIViewContentModeScaleAspectFill;
        iv.clipsToBounds = !n.length;
        [_bar addSubview:iv];
        [a addObject:iv];
    }
    _icons = a;
}
- (BOOL)readState {
    NSInteger d = CLDTheme.shared.design;
    BOOL cap = CLDPrefOn(@"feature.m3TabBar");
    // 22.12: Material 3 draws the reference's navigation bar now (the capsule only with «Таббар-капсула»)
    BOOL flat = cap && d == CLDDesignMaterial && !CLDPrefOn(@"tabbar.m3Capsule");
    BOOL ch = d != _design || cap != _capsule || flat != _flat;
    _design = d; _capsule = cap; _flat = flat;
    return ch;
}
- (void)place {
    CLDTheme *t = CLDTheme.shared;
    CGRect S = [self stage];
    _icons.lastObject.image = self.avatar;
    CGFloat h = _capsule && !_flat ? 58 : 50, w = _capsule && !_flat ? MIN(S.size.width - 24, 330) : S.size.width;
    _bar.frame = CGRectMake(round((S.size.width - w) / 2), CGRectGetMidY(S) - h / 2, w, h);
    _bar.layer.cornerRadius = _capsule && !_flat ? h / 2 : 14;
    BOOL glass = _design == CLDDesignGlass, nothing = _design == CLDDesignNothing;
    _bar.backgroundColor = [t veil:_capsule ? (glass ? 0.09 : nothing ? 0.03 : 0.07) : 0.04];
    _bar.layer.borderWidth = _capsule && (glass || nothing) ? (nothing ? 1 : 0.7) : 0;
    _bar.layer.borderColor = [t veil:nothing ? 0.24 : 0.20].CGColor;
    CGFloat slot = w / 4;
    for (NSInteger i = 0; i < 4; i++) {
        UIImageView *iv = _icons[(NSUInteger)i];
        CGFloat s = i == 3 ? 26 : 30;
        CLDPut(iv, CGRectMake(slot * i + (slot - s) / 2, (h - s) / 2, s, s));
        iv.layer.cornerRadius = i == 3 ? s / 2 : 0;
        BOOL me = i == _on;
        UIColor *c = !_capsule ? (me ? t.textPrimary : t.textMuted)
                   : nothing ? (me ? t.textPrimary : t.textMuted)
                   : glass ? (me ? t.menuAccent : t.textMuted)
                   : (me ? t.accentPillFg : t.textMuted);
        iv.tintColor = c;
        iv.alpha = i == 3 ? (me ? 1 : 0.75) : 1;
        iv.transform = me && _capsule && glass ? CGAffineTransformMakeScale(1.08, 1.08) : CGAffineTransformIdentity;
    }
    UIView *onIcon = _icons[(NSUInteger)_on];
    CGRect it = CGRectMake(onIcon.center.x - onIcon.bounds.size.width / 2, onIcon.center.y - onIcon.bounds.size.height / 2, onIcon.bounds.size.width, onIcon.bounds.size.height);
    if (glass) {
        CLDPut(_sel, CGRectMake(slot * _on + 4, 4, slot - 8, h - 8));
        _sel.layer.cornerRadius = (h - 8) / 2;
        _sel.backgroundColor = [t veil:0.12];
        _sel.layer.borderWidth = 0.7;
        _sel.layer.borderColor = [t veil:0.26].CGColor;
    } else if (_flat) {   // the indicator 56 × 32 behind the icon (the reference's Material 3 bar)
        CGFloat pw = MIN(slot - 8, 56), ph = 32;
        CLDPut(_sel, CGRectMake(CGRectGetMidX(it) - pw / 2, (h - ph) / 2, pw, ph));
        _sel.layer.cornerRadius = ph / 2;
        _sel.backgroundColor = t.accentPillBg;
        _sel.layer.borderWidth = 0;
    } else {
        CGFloat pw = MIN(slot - 10, 64), ph = 34;
        CLDPut(_sel, CGRectMake(CGRectGetMidX(it) - pw / 2, (h - ph) / 2, pw, ph));
        _sel.layer.cornerRadius = ph / 2;
        _sel.backgroundColor = t.accentPillBg;
        _sel.layer.borderWidth = 0;
    }
    _sel.alpha = _capsule && !nothing ? 1 : 0;
    _dot.frame = CGRectMake(CGRectGetMidX(it) - 2.5, MIN(h - 7, CGRectGetMaxY(it) + 1), 5, 5);
    _dot.backgroundColor = t.nothingRed;
    _dot.alpha = _capsule && nothing ? 1 : 0;
}
- (double)loopEvery { return 1.7; }
- (void)tick {
    _on = (_on + 1) % 4;
    if (_capsule && _design == CLDDesignGlass) {
        // the drop lifts, goes over and settles (the bar's own motion)
        [UIView animateWithDuration:0.14 animations:^{ self->_sel.transform = CGAffineTransformMakeScale(1.1, 1.14); }];
        CLDSpring(YES, 0.5, 0.78, ^{ [self place]; });
        [UIView animateWithDuration:0.3 delay:0.22 usingSpringWithDamping:0.7 initialSpringVelocity:0 options:UIViewAnimationOptionBeginFromCurrentState
                         animations:^{ self->_sel.transform = CGAffineTransformIdentity; } completion:nil];
    } else if (_design == CLDDesignNothing) {
        [UIView animateWithDuration:0.22 delay:0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState
                         animations:^{ [self place]; } completion:nil];
    } else {
        CLDSpring(YES, 0.5, 0.8, ^{ [self place]; });
    }
}
@end

#pragma mark - Лента и видео: the phone and its chips

@implementation CLDFeedPreview {
    UIView *_phone, *_video, *_ad;
    CAGradientLayer *_videoFill, *_glowTop, *_glowBottom;
    UILabel *_mark;
    NSArray<UIView *> *_chips;
    NSArray<UIImageView *> *_chipIcons;
    NSArray<UILabel *> *_chipText;
    NSArray<UIView *> *_rail, *_caption;
    BOOL _clean, _ambient, _noAds;
    NSInteger _clip;
}
static const uint32_t kClips[][2] = { {0x6A3093, 0xA044FF}, {0x11998E, 0x38EF7D}, {0xF7971E, 0xFFD200}, {0x2B5876, 0x4E4376}, {0xEE0979, 0xFF6A00} };
static const NSInteger kClipCount = sizeof kClips / sizeof kClips[0];
- (void)build {
    _phone = [UIView new];
    _phone.backgroundColor = UIColor.blackColor;
    _phone.clipsToBounds = YES;
    _phone.layer.cornerRadius = 18;
    _phone.layer.cornerCurve = kCACornerCurveContinuous;
    _phone.layer.borderWidth = 1.5;
    [self addSubview:_phone];
    _glowTop = [CAGradientLayer layer];
    _glowBottom = [CAGradientLayer layer];
    [_phone.layer addSublayer:_glowTop];
    [_phone.layer addSublayer:_glowBottom];
    _video = [UIView new];
    _video.clipsToBounds = YES;
    _videoFill = [CAGradientLayer layer];
    _videoFill.startPoint = CGPointMake(0, 0);
    _videoFill.endPoint = CGPointMake(1, 1);
    [_video.layer addSublayer:_videoFill];
    [_phone addSubview:_video];
    NSMutableArray *rail = [NSMutableArray array];
    for (NSString *n in @[@"heart.fill", @"ellipsis.bubble.fill", @"arrowshape.turn.up.right.fill"]) {
        UIImageView *iv = [[UIImageView alloc] initWithImage:CLDSym(n, 11, UIImageSymbolWeightBold)];
        iv.tintColor = UIColor.whiteColor;
        iv.contentMode = UIViewContentModeCenter;
        [_phone addSubview:iv];
        [rail addObject:iv];
    }
    _rail = rail;
    NSMutableArray *cap = [NSMutableArray array];
    for (int i = 0; i < 2; i++) {
        UIView *b = [UIView new];
        b.backgroundColor = [UIColor colorWithWhite:1 alpha:i ? 0.45 : 0.8];
        b.layer.cornerRadius = 2.5;
        [_phone addSubview:b];
        [cap addObject:b];
    }
    _caption = cap;
    _mark = [UILabel new];
    _mark.text = @"♪ TikTok";
    _mark.font = [UIFont systemFontOfSize:8 weight:UIFontWeightHeavy];
    _mark.textColor = [UIColor colorWithWhite:1 alpha:0.75];
    [_phone addSubview:_mark];
    UILabel *ad = [UILabel new];
    ad.text = CLDL(@"Реклама");
    ad.font = [UIFont systemFontOfSize:7.5 weight:UIFontWeightBold];
    ad.textColor = UIColor.blackColor;
    ad.textAlignment = NSTextAlignmentCenter;
    ad.backgroundColor = [CLDTheme colorFromHex:0xFFD84D];
    ad.layer.cornerRadius = 4;
    ad.layer.masksToBounds = YES;
    [_phone addSubview:ad];
    _ad = ad;
    NSMutableArray *chips = [NSMutableArray array], *icons = [NSMutableArray array], *texts = [NSMutableArray array];
    for (NSString *s in @[CLDL(@"Без водяного знака"), CLDL(@"Ambient-подсветка"), CLDL(@"Реклама")]) {
        UIView *c = [UIView new];
        c.layer.cornerRadius = 11;
        c.layer.cornerCurve = kCACornerCurveContinuous;
        [self addSubview:c];
        UIImageView *iv = [UIImageView new];
        iv.contentMode = UIViewContentModeCenter;
        [c addSubview:iv];
        UILabel *l = CLDTextLabel(12.5, UIFontWeightSemibold);
        l.text = s;
        [c addSubview:l];
        [chips addObject:c]; [icons addObject:iv]; [texts addObject:l];
    }
    _chips = chips; _chipIcons = icons; _chipText = texts;
}
- (BOOL)readState {
    BOOL clean = CLDPrefOn(@"feature.downloads"), amb = CLDPrefOn(@"video.ambient"), ads = CLDPrefOn(@"feature.hideAds");
    BOOL ch = clean != _clean || amb != _ambient || ads != _noAds;
    _clean = clean; _ambient = amb; _noAds = ads;
    return ch;
}
- (void)paintClip {
    UIColor *a = [CLDTheme colorFromHex:kClips[_clip][0]], *b = [CLDTheme colorFromHex:kClips[_clip][1]];
    _videoFill.colors = @[(id)a.CGColor, (id)b.CGColor];
    UIColor *clear = [a colorWithAlphaComponent:0];
    _glowTop.colors = @[(id)clear.CGColor, (id)[a colorWithAlphaComponent:0.62].CGColor];
    _glowBottom.colors = @[(id)[b colorWithAlphaComponent:0.62].CGColor, (id)[b colorWithAlphaComponent:0].CGColor];
}
- (void)place {
    CLDTheme *t = CLDTheme.shared;
    CGRect S = [self stage];
    CGFloat pw = 94, ph = MIN(146, S.size.height - 4);
    _phone.frame = CGRectMake(6, S.origin.y + (S.size.height - ph) / 2, pw, ph);
    _phone.layer.borderColor = [t veil:0.16].CGColor;
    CGFloat vh = round(ph * 0.36), vy = round(ph * 0.30);
    _video.frame = CGRectMake(0, vy, pw, vh);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _videoFill.frame = _video.bounds;
    _glowTop.frame = CGRectMake(0, 0, pw, vy);
    _glowBottom.frame = CGRectMake(0, vy + vh, pw, ph - vy - vh);
    [CATransaction commit];
    [self paintClip];
    _glowTop.opacity = _ambient ? 1 : 0;
    _glowBottom.opacity = _ambient ? 1 : 0;
    for (NSUInteger i = 0; i < _rail.count; i++) CLDPut(_rail[i], CGRectMake(pw - 20, ph * 0.46 + 19 * i, 16, 16));
    _caption[0].frame = CGRectMake(8, ph - 24, 46, 5);
    _caption[1].frame = CGRectMake(8, ph - 15, 30, 5);
    _mark.frame = CGRectMake(8, 9, 50, 11);
    _mark.alpha = _clean ? 0 : 1;
    CLDPut(_ad, CGRectMake(8, ph - 40, 40, 12));
    _ad.alpha = _noAds ? 0 : 1;
    _ad.transform = _noAds ? CGAffineTransformMakeScale(0.6, 0.6) : CGAffineTransformIdentity;
    CGFloat x0 = CGRectGetMaxX(_phone.frame) + 12, cw = S.size.width - x0 - 4, chh = 32, gap = 9;
    CGFloat y0 = CGRectGetMidY(_phone.frame) - (chh * 3 + gap * 2) / 2;
    BOOL on[3] = { _clean, _ambient, _noAds };
    for (NSUInteger i = 0; i < 3; i++) {
        UIView *c = _chips[i];
        c.frame = CGRectMake(x0, y0 + (chh + gap) * i, cw, chh);
        BOOL struck = i == 2;   // «Реклама»: what the switch takes away
        BOOL active = on[i];
        c.backgroundColor = [t veil:active && !struck ? 0.10 : 0.05];
        UIImageView *iv = _chipIcons[i];
        iv.image = CLDSym(struck ? @"xmark" : @"checkmark", 11, UIImageSymbolWeightBold);
        iv.tintColor = struck ? t.textMuted : t.menuAccent;
        CLDPut(iv, CGRectMake(9, (chh - 16) / 2, 16, 16));
        iv.alpha = active ? 1 : 0;
        iv.transform = active ? CGAffineTransformIdentity : CGAffineTransformMakeScale(0.4, 0.4);
        UILabel *l = _chipText[i];
        CGFloat lx = active ? 29 : 12;
        l.frame = CGRectMake(lx, 0, MAX(10, cw - lx - 8), chh);
        l.textColor = active && !struck ? t.textPrimary : t.textMuted;
        if (struck && !active) l.textColor = t.textPrimary;
    }
    CLDStrike(_chipText[2], _noAds, NO);
}
- (void)apply:(BOOL)animated {
    CLDSpring(animated, 0.55, 0.78, ^{ [self place]; });
    CLDStrike(_chipText[2], _noAds, animated);
    CABasicAnimation *glow = nil;
    if (animated && !CLDMenuCalm()) {   // the glow comes up / goes away with the switch
        glow = [CABasicAnimation animationWithKeyPath:@"opacity"];
        glow.fromValue = @(_ambient ? 0 : 1);
        glow.toValue = @(_ambient ? 1 : 0);
        glow.duration = 0.45;
        [_glowTop addAnimation:glow forKey:@"amb"];
        [_glowBottom addAnimation:glow forKey:@"amb"];
    }
}
- (double)loopEvery { return 2.6; }
- (void)tick {
    // the next video comes up from below, the glow takes its colours
    UIView *old = [_video snapshotViewAfterScreenUpdates:NO];
    old.frame = _video.frame;
    [_phone insertSubview:old aboveSubview:_video];
    _clip = (_clip + 1) % kClipCount;
    CGRect f = _video.frame;
    _video.transform = CGAffineTransformMakeTranslation(0, f.size.height + 30);
    [CATransaction begin];
    [CATransaction setAnimationDuration:0.5];
    [self paintClip];
    [CATransaction commit];
    [UIView animateWithDuration:0.5 delay:0 usingSpringWithDamping:0.86 initialSpringVelocity:0 options:0 animations:^{
        self->_video.transform = CGAffineTransformIdentity;
        old.transform = CGAffineTransformMakeTranslation(0, -(f.size.height + 30));
        old.alpha = 0;
    } completion:^(__unused BOOL done) { [old removeFromSuperview]; }];
    [UIView animateWithDuration:0.18 animations:^{ self->_rail[0].transform = CGAffineTransformMakeScale(1.35, 1.35); }
                     completion:^(__unused BOOL done) {
        [UIView animateWithDuration:0.3 delay:0 usingSpringWithDamping:0.5 initialSpringVelocity:0 options:0
                         animations:^{ self->_rail[0].transform = CGAffineTransformIdentity; } completion:nil];
    }];
}
@end

#pragma mark - Профиль: the header

// 18.12: a view whose own layer is the gradient, so a spring moves the colours with the frame
@interface CLDGradView : UIView @end
@implementation CLDGradView
+ (Class)layerClass { return CAGradientLayer.class; }
@end
@implementation CLDProfilePreview {
    UIView *_banner, *_ring;
    CLDGradView *_strip;
    CAGradientLayer *_fill;
    UIImageView *_ava;
    UILabel *_name, *_handle;
    NSArray<UIView *> *_plates;
    NSArray<UILabel *> *_values, *_captions;
    BOOL _newLook;
    NSInteger _side;
    NSMutableArray<CAShapeLayer *> *_cookies;   // 23.12: Material 3, on the cover
}
- (void)build {
    _banner = [UIView new];
    _banner.clipsToBounds = YES;
    _banner.layer.cornerRadius = 20;
    _banner.layer.cornerCurve = kCACornerCurveContinuous;
    _strip = [CLDGradView new];
    _strip.layer.cornerCurve = kCACornerCurveContinuous;
    _fill = (CAGradientLayer *)_strip.layer;
    _fill.startPoint = CGPointMake(0, 0.5);
    _fill.endPoint = CGPointMake(1, 0.5);
    [_banner addSubview:_strip];
    [self addSubview:_banner];
    _ring = [UIView new];
    [_banner addSubview:_ring];
    _ava = [UIImageView new];
    _ava.contentMode = UIViewContentModeScaleAspectFill;
    _ava.clipsToBounds = YES;
    [_banner addSubview:_ava];
    _name = CLDTextLabel(18, UIFontWeightBold);
    _name.text = CLDL(@"небесный");
    _handle = CLDTextLabel(12, UIFontWeightMedium);
    _handle.text = @"@nebeesny";
    [_banner addSubview:_name];
    [_banner addSubview:_handle];
    NSMutableArray *plates = [NSMutableArray array], *vals = [NSMutableArray array], *caps = [NSMutableArray array];
    NSArray *v = @[@"4", @"1846", CLDL(@"11,8 тыс.")], *c = @[CLDL(@"Подписки"), CLDL(@"Подписчики"), CLDL(@"Лайки")];
    for (NSUInteger i = 0; i < 3; i++) {
        UIView *p = [UIView new];
        p.layer.cornerRadius = 11;
        p.layer.cornerCurve = kCACornerCurveContinuous;
        [_banner addSubview:p];
        UILabel *a = CLDTextLabel(13.5, UIFontWeightBold);
        a.text = v[i];
        a.textAlignment = NSTextAlignmentCenter;
        UILabel *b = CLDTextLabel(9.5, UIFontWeightMedium);
        b.text = c[i];
        b.textAlignment = NSTextAlignmentCenter;
        [_banner addSubview:a];
        [_banner addSubview:b];
        [plates addObject:p]; [vals addObject:a]; [caps addObject:b];
    }
    _plates = plates; _values = vals; _captions = caps;
}
- (BOOL)readState {
    BOOL nl = CLDPrefOn(@"feature.m3Profile");
    NSInteger side = 1;   // 20.12: the avatar on the left only (no choice of side any more)
    BOOL ch = nl != _newLook || side != _side;
    _newLook = nl; _side = side;
    return ch;
}
- (void)place {
    CLDTheme *t = CLDTheme.shared;
    CGRect S = [self stage];
    _banner.frame = CGRectMake(0, S.origin.y, S.size.width, S.size.height);
    _banner.backgroundColor = UIColor.clearColor;
    CGFloat W = S.size.width, H = S.size.height;
    _ava.image = self.avatar;
    if (CLDMd()) { [self placeCard:W h:H]; [self maskAvatar]; return; }
    _handle.textColor = t.textMuted;
    for (UILabel *l in _captions) l.textColor = t.textMuted;
    // the strong banner: the accent's hue, from a softer blue-violet side to a brighter one turned toward cyan
    CGFloat hh = 0, ss = 0, bb = 0, aa = 0;
    if (![t.menuAccent getHue:&hh saturation:&ss brightness:&bb alpha:&aa]) { hh = 0.6; ss = 0.5; bb = 0.8; }
    UIColor *c1 = [UIColor colorWithHue:hh saturation:MIN(0.5, MAX(0.3, ss * 0.6)) brightness:0.84 alpha:1];
    UIColor *c2 = [UIColor colorWithHue:fmod(hh + 0.92, 1) saturation:MIN(0.72, MAX(0.45, ss * 0.85)) brightness:0.84 alpha:1];
    if (_newLook) {
        // 18.12 (photo 14): the banner 56 with corners 14; the avatar 58 in a ring 3 of the card's colour sits 22 over its
        // foot (left, or right when the side is right); the name and handle beside it under the banner; the three counters
        // one line of words under the avatar — no plates
        BOOL right = _side == 2;
        CGFloat bh = 56, a = 58, ring = 3, pad = 14;
        _fill.colors = @[(id)c1.CGColor, (id)c2.CGColor];
        _strip.layer.cornerRadius = 14;
        CLDPut(_strip, CGRectMake(0, 0, W, bh));
        _strip.alpha = 1;
        CGFloat ax = right ? W - pad - a : pad, ay = bh - 22;
        _ring.backgroundColor = CLDThemeTextIsLight() ? t.bg : UIColor.whiteColor;
        _ring.frame = CGRectMake(ax - ring, ay - ring, a + ring * 2, a + ring * 2);
        _ring.alpha = 1;
        _ava.frame = CGRectMake(ax, ay, a, a);
        CGFloat tx = right ? pad : ax + a + 12, tw = W - a - pad * 2 - 12;
        _name.frame = CGRectMake(tx, bh + 4, tw, 22);
        _handle.frame = CGRectMake(tx, bh + 26, tw, 16);
        _name.textAlignment = _handle.textAlignment = right ? NSTextAlignmentRight : NSTextAlignmentLeft;
        CGFloat cy = MIN(H - 18, ay + a + 14), x = pad;
        for (NSUInteger i = 0; i < 3; i++) {
            _plates[i].alpha = 0;
            _values[i].font = [CLDTheme.shared menuFontOfSize:13 weight:UIFontWeightSemibold];
            _captions[i].font = [CLDTheme.shared menuFontOfSize:13 weight:UIFontWeightRegular];
            _values[i].textAlignment = _captions[i].textAlignment = NSTextAlignmentLeft;
            CGFloat vw = ceil([_values[i] sizeThatFits:CGSizeMake(200, 18)].width), cw = ceil([_captions[i] sizeThatFits:CGSizeMake(200, 18)].width);
            _values[i].frame = CGRectMake(x, cy, vw, 18);
            _captions[i].frame = CGRectMake(x + vw + 4, cy, cw, 18);
            x += vw + 4 + cw + 14;
        }
    } else {
        _fill.colors = @[(id)[t.menuAccent colorWithAlphaComponent:0.16].CGColor, (id)[t.menuAccent colorWithAlphaComponent:0.06].CGColor];
        _strip.layer.cornerRadius = 20;
        CLDPut(_strip, CGRectMake(0, 0, W, H));
        _ring.alpha = 0;
        for (NSUInteger i = 0; i < 3; i++) {
            _values[i].font = [CLDTheme.shared menuFontOfSize:13.5 weight:UIFontWeightBold];
            _captions[i].font = [CLDTheme.shared menuFontOfSize:9.5 weight:UIFontWeightMedium];
            _values[i].textAlignment = _captions[i].textAlignment = NSTextAlignmentCenter;
        }
        // TikTok's header: the avatar in the middle, the name under it, the counters in a row without plates
        CGFloat a = 56;
        _ava.frame = CGRectMake((W - a) / 2, 8, a, a);
        _name.frame = CGRectMake(12, 68, W - 24, 22);
        _handle.frame = CGRectMake(12, 88, W - 24, 14);
        _name.textAlignment = _handle.textAlignment = NSTextAlignmentCenter;
        CGFloat cw = MIN(86, (W - 24) / 3), x0 = (W - cw * 3) / 2, cy = 104;
        for (NSUInteger i = 0; i < 3; i++) {
            CGRect r = CGRectMake(x0 + cw * i, cy, cw, MAX(30, H - cy - 4));
            CLDPut(_plates[i], CGRectInset(r, 4, 2));
            _plates[i].alpha = 0;
            _plates[i].transform = CGAffineTransformMakeScale(0.8, 0.8);
            _values[i].frame = CGRectMake(r.origin.x, r.origin.y + 2, cw, 17);
            _captions[i].frame = CGRectMake(r.origin.x, r.origin.y + 19, cw, 13);
        }
    }
    [self maskAvatar];
}
// 23.12 (the design package, frame 6; owner: «не меняй только анимацию переключения нового вида профиля»): the same two poses and
// the same spring between them (apply:), in the package's look — a card, a cover 106 high with its two cookies, the avatar 80
// in a rim of the card's colour over the cover's foot, the nick beside it, the three counters in columns.
- (void)placeCard:(CGFloat)W h:(CGFloat)H {
    CLDTheme *t = CLDTheme.shared;
    UIColor *card = [t role:CLDRoleContainer];
    _banner.layer.cornerRadius = 24;
    _banner.backgroundColor = card;
    if (!_cookies) {
        _cookies = [NSMutableArray array];
        for (int i = 0; i < 2; i++) {
            CAShapeLayer *c = [CAShapeLayer layer];
            c.path = CLDCookiePath(i ? 55 : 191, i ? 10 : 9).CGPath;
            c.bounds = i ? CGRectMake(0, 0, 55, 55) : CGRectMake(0, 0, 191, 191);
            [_strip.layer addSublayer:c];
            [_cookies addObject:c];
        }
    }
    _strip.clipsToBounds = YES;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    for (int i = 0; i < 2; i++) {
        _cookies[i].position = i ? CGPointMake(91.5, 43.5) : CGPointMake(W - 66, 34);
        _cookies[i].fillColor = [UIColor colorWithWhite:1 alpha:i ? 0.18 : 0.14].CGColor;
    }
    [CATransaction commit];
    CGFloat k = MIN(1, 1.15 / MAX(0.01, CLDMenuTextScale()));   // the picture has one size
    _name.font = [t m3FontOfSize:21 * k wght:760];
    _handle.font = [t m3FontOfSize:13 * k wght:430];
    _name.textColor = [t role:CLDRoleOnSurface];
    _handle.textColor = [t role:CLDRoleOnSurfaceVariant];
    _name.adjustsFontSizeToFitWidth = YES;
    _name.minimumScaleFactor = 0.6;
    if (self.nick.length) _name.text = self.nick;
    if (self.handle.length) _handle.text = self.handle;
    CGFloat cw = (W - 12) / 3;
    for (NSUInteger i = 0; i < 3; i++) {
        _plates[i].alpha = 0;
        _values[i].font = [t m3FontOfSize:17 * k wght:700];
        _captions[i].font = [t m3FontOfSize:12.5 * k wght:400];
        _values[i].textColor = [t role:CLDRoleOnSurface];
        _captions[i].textColor = [t role:CLDRoleOnSurfaceVariant];
        _values[i].textAlignment = _captions[i].textAlignment = NSTextAlignmentCenter;
        _values[i].adjustsFontSizeToFitWidth = _captions[i].adjustsFontSizeToFitWidth = YES;
        _values[i].minimumScaleFactor = _captions[i].minimumScaleFactor = 0.7;
        _values[i].frame = CGRectMake(6 + cw * i, 163, cw, 24);
        _captions[i].frame = CGRectMake(6 + cw * i, 189, cw, 19);
    }
    _ring.backgroundColor = card;
    if (_newLook) {
        _fill.colors = @[(id)[t packageLight:0xB1D7FF dark:0x6799EA].CGColor, (id)[t packageLight:0x83B3F2 dark:0x3856A0].CGColor];
        CLDPut(_strip, CGRectMake(0, 0, W, 106));
        _strip.alpha = 1;
        _ring.frame = CGRectMake(17, 62, 88, 88);
        _ring.alpha = 1;
        _ava.frame = CGRectMake(21, 66, 80, 80);
        _name.textAlignment = _handle.textAlignment = NSTextAlignmentLeft;
        _name.frame = CGRectMake(116, 110, W - 116 - 16, 28);
        _handle.frame = CGRectMake(116, 136, W - 116 - 16, 18);
    } else {
        // TikTok's header: the avatar in the middle, the name under it
        _fill.colors = @[(id)[t role:CLDRolePreviewStart].CGColor, (id)[t role:CLDRolePreviewEnd].CGColor];
        CLDPut(_strip, CGRectMake(0, 0, W, H));
        _ring.frame = CGRectMake((W - 88) / 2, 14, 88, 88);
        _ring.alpha = 0;
        _ava.frame = CGRectMake((W - 80) / 2, 18, 80, 80);
        _name.textAlignment = _handle.textAlignment = NSTextAlignmentCenter;
        _name.frame = CGRectMake(16, 106, W - 32, 28);
        _handle.frame = CGRectMake(16, 134, W - 32, 18);
        for (UILabel *l in _captions) l.textColor = [t role:CLDRoleOnContainer];
        _handle.textColor = [t role:CLDRoleOnContainer];
    }
}
- (void)maskAvatar {
    UIBezierPath *shape = [CLDShapes avatarPathForShape:[CLDSettings.shared integerForKey:@"avatar.shape"] inRect:(CGRect){CGPointZero, _ava.bounds.size}];
    CAShapeLayer *m = [_ava.layer.mask isKindOfClass:CAShapeLayer.class] ? (CAShapeLayer *)_ava.layer.mask : [CAShapeLayer layer];
    m.path = shape.CGPath;
    _ava.layer.mask = m;
    UIBezierPath *rs = [CLDShapes avatarPathForShape:[CLDSettings.shared integerForKey:@"avatar.shape"] inRect:(CGRect){CGPointZero, _ring.bounds.size}];
    CAShapeLayer *rm = [_ring.layer.mask isKindOfClass:CAShapeLayer.class] ? (CAShapeLayer *)_ring.layer.mask : [CAShapeLayer layer];
    rm.path = rs.CGPath;
    _ring.layer.mask = rm;
}
- (void)apply:(BOOL)animated {
    // still until switched; a switch moves everything to the other pose at once, on one spring
    CLDSpring(animated, 0.7, 0.8, ^{ [self place]; });
}
@end

#pragma mark - Профиль → Репосты: reposts going away

@implementation CLDRepostsPreview {
    NSArray<UIView *> *_tiles;
    UILabel *_status;
    BOOL _alive[4];
    BOOL _allAtOnce, _running;
    NSUInteger _run;
}
- (void)build {
    NSMutableArray *a = [NSMutableArray array];
    for (int i = 0; i < 4; i++) {
        UIView *v = [UIView new];
        v.layer.cornerRadius = 14;
        v.layer.cornerCurve = kCACornerCurveContinuous;
        UIImageView *iv = [[UIImageView alloc] initWithImage:CLDSym(@"arrow.2.squarepath", 19, UIImageSymbolWeightBold)];
        iv.contentMode = UIViewContentModeCenter;
        iv.tag = 7;
        [v addSubview:iv];
        [self addSubview:v];
        [a addObject:v];
        _alive[i] = YES;
    }
    _tiles = a;
    _status = CLDTextLabel(11.5, UIFontWeightSemibold);
    _status.textAlignment = NSTextAlignmentCenter;
    [self addSubview:_status];
}
- (BOOL)readState {
    BOOL all = CLDPrefOn(@"reposts.allAtOnce");
    BOOL ch = all != _allAtOnce;
    _allAtOnce = all;
    return ch;
}
- (NSInteger)gone { NSInteger n = 0; for (int i = 0; i < 4; i++) if (!_alive[i]) n++; return n; }
- (void)place {
    CLDTheme *t = CLDTheme.shared;
    CGRect S = [self stage];
    CGFloat gap = 8, tw = MIN(76, (S.size.width - gap * 3 - 8) / 4), th = 64;
    CGFloat x0 = (S.size.width - (tw * 4 + gap * 3)) / 2, y = S.origin.y + 4;
    NSInteger k = 0;
    for (int i = 0; i < 4; i++) {
        UIView *v = _tiles[(NSUInteger)i];
        v.backgroundColor = t.accentPillBg;
        UIImageView *iv = [v viewWithTag:7];
        iv.tintColor = t.accentPillFg;
        if (_alive[i]) {   // the ones left close up to the left
            v.bounds = CGRectMake(0, 0, tw, th);
            v.center = CGPointMake(x0 + (tw + gap) * k + tw / 2, y + th / 2);
            v.alpha = 1;
            v.transform = CGAffineTransformIdentity;
            k++;
        } else {
            v.alpha = 0;
            v.transform = CGAffineTransformConcat(CGAffineTransformMakeScale(0.35, 0.35), CGAffineTransformMakeRotation(-0.35));
        }
        iv.frame = CGRectMake(0, 0, tw, th);
    }
    _status.frame = CGRectMake(0, y + th + 8, S.size.width, 16);
    _status.textColor = t.textMuted;
    NSInteger gone = [self gone];
    _status.text = _allAtOnce ? (gone ? [NSString stringWithFormat:CLDL(@"все сразу · удалено %ld"), (long)gone] : CLDL(@"все сразу"))
                              : [NSString stringWithFormat:CLDL(@"по очереди · %ld из %d"), (long)gone, 4];
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    _running = NO;
    _run++;
    for (int i = 0; i < 4; i++) _alive[i] = YES;
    [UIView performWithoutAnimation:^{ [self place]; }];
    if (self.window) [self run];
}
- (void)apply:(BOOL)animated {
    [super apply:animated];
    if (!animated) return;
    // the other mode from the start
    _running = NO;
    _run++;
    for (int i = 0; i < 4; i++) _alive[i] = YES;
    CLDSpring(YES, 0.5, 0.8, ^{ [self place]; });
    [self run];
}
- (void)run {
    if (_running) return;
    _running = YES;
    NSUInteger r = ++_run;
    BOOL all = _allAtOnce;
    double t = 0.9;
    if (all) {
        [self after:t run:^(id me) { CLDRepostsPreview *p = me; if (p->_run == r) [p take:@[@0, @1, @2, @3]]; }];
        t += 1.3;
    } else {
        for (int i = 0; i < 4; i++) {
            [self after:t run:^(id me) { CLDRepostsPreview *p = me; if (p->_run == r) [p take:@[@(i)]]; }];
            t += 0.62;
        }
        t += 0.7;
    }
    [self after:t run:^(id me) { CLDRepostsPreview *p = me; if (p->_run == r) [p refill]; }];
}
- (void)take:(NSArray<NSNumber *> *)which {
    for (NSNumber *n in which) _alive[n.intValue] = NO;
    CLDSpring(YES, 0.42, 0.86, ^{ [self place]; });
}
- (void)refill {
    for (int i = 0; i < 4; i++) _alive[i] = YES;
    [UIView performWithoutAnimation:^{
        [self place];
        if (CLDMenuCalm()) return;
        for (UIView *v in self->_tiles) { v.alpha = 0; v.transform = CGAffineTransformMakeScale(0.6, 0.6); }
    }];
    for (NSUInteger i = 0; i < 4; i++) {
        UIView *v = _tiles[i];
        [UIView animateWithDuration:0.5 delay:0.07 * i usingSpringWithDamping:0.62 initialSpringVelocity:0 options:0
                         animations:^{ v.alpha = 1; v.transform = CGAffineTransformIdentity; } completion:nil];
    }
    _running = NO;
    NSUInteger r = _run;
    [self after:1.2 run:^(id me) { CLDRepostsPreview *p = me; if (p->_run == r) [p run]; }];
}
@end

#pragma mark - Чаты: the four kinds of «Активность»

@implementation CLDChatsPreview {
    NSArray<UIView *> *_rows, *_dots;
    NSArray<UIImageView *> *_icons;
    NSArray<UILabel *> *_titles, *_subs;
    BOOL _hidden[4];
    NSInteger _pulse;
}
static NSString *const kNoticeKeys[4] = { @"notices.hideLikes", @"notices.hideComments", @"notices.hideFollows", @"notices.hideMentions" };
- (void)build {
    NSArray *syms = @[@"heart.fill", @"bubble.left.fill", @"person.fill.badge.plus", @"at"];
    NSArray *titles = @[CLDL(@"Лайки"), CLDL(@"Комментарии"), CLDL(@"Подписчики"), CLDL(@"Отметки")];
    NSArray *subs = @[CLDL(@"@sky и ещё 12: понравилось ваше видео"), CLDL(@"@cloud ответил(а) на ваш комментарий"),
                      CLDL(@"@rain подписался(ась) на вас"), CLDL(@"@star упомянул(а) вас")];
    NSMutableArray *rows = [NSMutableArray array], *icons = [NSMutableArray array], *tl = [NSMutableArray array], *sl = [NSMutableArray array], *dots = [NSMutableArray array];
    for (NSUInteger i = 0; i < 4; i++) {
        UIView *r = [UIView new];
        r.layer.cornerRadius = 13;
        r.layer.cornerCurve = kCACornerCurveContinuous;
        [self addSubview:r];
        UIView *dot = [UIView new];
        dot.layer.cornerRadius = 15;
        [r addSubview:dot];
        UIImageView *iv = [[UIImageView alloc] initWithImage:CLDSym(syms[i], 12.5, UIImageSymbolWeightBold)];
        iv.contentMode = UIViewContentModeCenter;
        [r addSubview:iv];
        UILabel *a = CLDTextLabel(13, UIFontWeightBold);
        a.text = titles[i];
        UILabel *b = CLDTextLabel(11, UIFontWeightMedium);
        b.text = subs[i];
        [r addSubview:a];
        [r addSubview:b];
        [rows addObject:r]; [icons addObject:iv]; [tl addObject:a]; [sl addObject:b]; [dots addObject:dot];
    }
    _rows = rows; _icons = icons; _titles = tl; _subs = sl; _dots = dots;
}
- (BOOL)readState {
    BOOL ch = NO;
    for (int i = 0; i < 4; i++) {
        BOOL h = CLDPrefOn(kNoticeKeys[i]);
        if (h != _hidden[i]) ch = YES;
        _hidden[i] = h;
    }
    return ch;
}
- (void)place {
    CLDTheme *t = CLDTheme.shared;
    CGRect S = [self stage];
    CGFloat gap = 5, rh = floor((S.size.height - gap * 3) / 4);
    for (NSUInteger i = 0; i < 4; i++) {
        BOOL h = _hidden[i];
        UIView *r = _rows[i];
        r.frame = CGRectMake(0, S.origin.y + (rh + gap) * i, S.size.width, rh);
        r.backgroundColor = [t veil:h ? 0.03 : 0.06];
        CLDPut(_dots[i], CGRectMake(9, (rh - 30) / 2, 30, 30));
        _dots[i].backgroundColor = h ? [t veil:0.07] : t.accentPillBg;
        CLDPut(_icons[i], CGRectMake(9, (rh - 30) / 2, 30, 30));
        _icons[i].tintColor = h ? t.textMuted : t.accentPillFg;
        CGFloat tx = 48, tw = S.size.width - tx - 10;
        _titles[i].frame = CGRectMake(tx, rh / 2 - 16, tw, 16);
        _subs[i].frame = CGRectMake(tx, rh / 2 + 1, tw, 14);
        _titles[i].textColor = h ? t.textMuted : t.textPrimary;
        _subs[i].textColor = t.textMuted;
        _titles[i].alpha = _subs[i].alpha = h ? 0.6 : 1;
        CLDStrike(_titles[i], h, NO);
        CLDStrike(_subs[i], h, NO);
    }
}
- (void)apply:(BOOL)animated {
    for (NSUInteger i = 0; i < 4; i++) {
        CLDStrike(_titles[i], _hidden[i], animated);
        CLDStrike(_subs[i], _hidden[i], animated);
    }
    CLDSpring(animated, 0.5, 0.85, ^{ [self place]; });
}
- (double)loopEvery { return 2.4; }
- (void)tick {
    // a new notification of a kind that still comes: its icon jumps
    for (int n = 0; n < 4; n++) {
        _pulse = (_pulse + 1) % 4;
        if (!_hidden[_pulse]) break;
    }
    if (_hidden[_pulse]) return;
    UIView *d = _dots[(NSUInteger)_pulse];
    UIImageView *iv = _icons[(NSUInteger)_pulse];
    [UIView animateWithDuration:0.16 animations:^{ d.transform = iv.transform = CGAffineTransformMakeScale(1.2, 1.2); }
                     completion:^(__unused BOOL done) {
        [UIView animateWithDuration:0.45 delay:0 usingSpringWithDamping:0.45 initialSpringVelocity:0 options:0
                         animations:^{ d.transform = iv.transform = CGAffineTransformIdentity; } completion:nil];
    }];
}
@end

#pragma mark - Приватность: what the ghost keeps away

@implementation CLDPrivacyPreview {
    UIView *_card, *_green, *_chip;
    UIImageView *_ava, *_chipIcon;
    UILabel *_name, *_online, *_arrow, *_away, *_chipText;
    NSArray<UIView *> *_pills;
    NSArray<UILabel *> *_pillText;
    BOOL _ghost, _kind[3], _hideOnline;
    NSInteger _dots;
}
- (void)build {
    _card = [UIView new];
    _card.layer.cornerRadius = 16;
    _card.layer.cornerCurve = kCACornerCurveContinuous;
    [self addSubview:_card];
    _ava = [UIImageView new];
    _ava.contentMode = UIViewContentModeScaleAspectFill;
    _ava.clipsToBounds = YES;
    [_card addSubview:_ava];
    _green = [UIView new];
    _green.backgroundColor = [CLDTheme colorFromHex:0x3DDC84];
    [_card addSubview:_green];
    _name = CLDTextLabel(15, UIFontWeightBold);
    _name.text = @"nebeesny";
    _online = CLDTextLabel(12, UIFontWeightMedium);
    _online.text = CLDL(@"в сети");
    _arrow = CLDTextLabel(12, UIFontWeightBold);
    _arrow.text = @"→";
    _away = CLDTextLabel(12, UIFontWeightMedium);
    _away.text = CLDL(@"был(а) давно");
    for (UIView *v in @[_name, _online, _arrow, _away]) [_card addSubview:v];
    _chip = [UIView new];
    _chip.layer.cornerRadius = 13;
    [_card addSubview:_chip];
    _chipIcon = [[UIImageView alloc] initWithImage:CLDSym(@"eye.slash.fill", 10.5, UIImageSymbolWeightBold)];
    _chipIcon.contentMode = UIViewContentModeCenter;
    [_chip addSubview:_chipIcon];
    _chipText = CLDTextLabel(11.5, UIFontWeightBold);
    _chipText.text = CLDL(@"Призрак");
    [_chip addSubview:_chipText];
    NSMutableArray *pills = [NSMutableArray array], *texts = [NSMutableArray array];
    for (NSString *s in @[CLDL(@"печатает…"), CLDL(@"прочитано ✓✓"), CLDL(@"история просмотрена")]) {
        UIView *p = [UIView new];
        p.layer.cornerRadius = 12;
        p.layer.cornerCurve = kCACornerCurveContinuous;
        [self addSubview:p];
        UILabel *l = CLDTextLabel(11, UIFontWeightSemibold);
        l.text = s;
        l.textAlignment = NSTextAlignmentCenter;
        [p addSubview:l];
        [pills addObject:p]; [texts addObject:l];
    }
    _pills = pills; _pillText = texts;
}
static BOOL CLDGhostKindOn(NSString *k) {
    id v = [CLDSettings.shared objectForKey:[@"ghost." stringByAppendingString:k]];
    if (!v && [k isEqualToString:@"views"]) return NO;
    return !v || [v boolValue];
}
- (BOOL)readState {
    BOOL g = CLDPrefOn(@"feature.ghost");
    BOOL k0 = g && CLDGhostKindOn(@"typing"), k1 = g && CLDGhostKindOn(@"read"), k2 = g && CLDGhostKindOn(@"story"), on = g && CLDGhostKindOn(@"online");
    BOOL ch = g != _ghost || k0 != _kind[0] || k1 != _kind[1] || k2 != _kind[2] || on != _hideOnline;
    _ghost = g; _kind[0] = k0; _kind[1] = k1; _kind[2] = k2; _hideOnline = on;
    return ch;
}
- (void)place {
    CLDTheme *t = CLDTheme.shared;
    CGRect S = [self stage];
    CGFloat W = S.size.width;
    _card.frame = CGRectMake(0, S.origin.y, W, 58);
    _card.backgroundColor = [t veil:0.06];
    _ava.frame = CGRectMake(10, 9, 40, 40);
    _ava.layer.cornerRadius = 20;
    _ava.image = self.avatar;
    CLDPut(_green, CGRectMake(40, 39, 11, 11));
    _green.layer.cornerRadius = 5.5;
    _green.layer.borderWidth = 2;
    _green.layer.borderColor = t.surface2.CGColor;
    _green.alpha = _hideOnline ? 0 : 1;
    _green.transform = _hideOnline ? CGAffineTransformMakeScale(0.2, 0.2) : CGAffineTransformIdentity;
    // the chip on the right, when the ghost is on
    CGFloat cw = ceil([_chipText sizeThatFits:CGSizeMake(200, 20)].width) + 34;
    CLDPut(_chip, CGRectMake(W - cw - 10, 16, cw, 26));
    _chip.backgroundColor = t.accentPillBg;
    _chipIcon.frame = CGRectMake(9, 5, 16, 16);
    _chipIcon.tintColor = t.accentPillFg;
    _chipText.frame = CGRectMake(26, 0, cw - 32, 26);
    _chipText.textColor = t.accentPillFg;
    _chip.alpha = _ghost ? 1 : 0;
    _chip.transform = _ghost ? CGAffineTransformIdentity : CGAffineTransformMakeScale(0.6, 0.6);
    CGFloat tx = 60, tw = W - tx - (_ghost ? cw + 18 : 10);
    _name.frame = CGRectMake(tx, 10, tw, 19);
    CGFloat ow = ceil([_online sizeThatFits:CGSizeMake(200, 16)].width);
    _online.frame = CGRectMake(tx, 31, ow, 16);
    _online.textColor = _hideOnline ? t.textMuted : [CLDTheme colorFromHex:0x3DDC84];
    CGFloat ax = tx + ow + 6;
    _arrow.frame = CGRectMake(ax + (_hideOnline ? 0 : -6), 31, 14, 16);
    _arrow.textColor = t.textMuted;
    _arrow.alpha = _hideOnline ? 1 : 0;
    _away.frame = CGRectMake(ax + 16 + (_hideOnline ? 0 : 10), 31, MAX(10, W - ax - 16 - 10), 16);
    _away.textColor = t.textPrimary;
    _away.alpha = _hideOnline ? 1 : 0;
    CLDStrike(_online, _hideOnline, NO);
    // what else the other side sees: struck when the ghost keeps it
    CGFloat gap = 6, py = S.origin.y + 58 + 10, x = 0;
    for (NSUInteger i = 0; i < 3; i++) {
        UILabel *l = _pillText[i];
        CGFloat w = ceil([l sizeThatFits:CGSizeMake(300, 20)].width) + 22;
        if (i == 0) w = MAX(w, ceil([CLDL(@"печатает…") sizeWithAttributes:@{NSFontAttributeName: l.font}].width) + 22);
        if (x + w > W) w = MAX(40, W - x);
        _pills[i].frame = CGRectMake(x, py, w, 24);
        _pills[i].backgroundColor = [t veil:_kind[i] ? 0.03 : 0.07];
        l.frame = CGRectMake(11, 0, w - 22, 24);
        l.textAlignment = NSTextAlignmentLeft;
        l.textColor = _kind[i] ? t.textMuted : t.textPrimary;
        l.alpha = _kind[i] ? 0.65 : 1;
        CLDStrike(l, _kind[i], NO);
        x += w + gap;
    }
}
- (void)apply:(BOOL)animated {
    CLDStrike(_online, _hideOnline, animated);
    for (NSUInteger i = 0; i < 3; i++) CLDStrike(_pillText[i], _kind[i], animated);
    CLDSpring(animated, 0.55, 0.78, ^{ [self place]; });
}
- (double)loopEvery { return 0.45; }
- (void)tick {
    if (_kind[0]) return;   // the ghost keeps «печатает» away: it stands still, struck
    _dots = (_dots + 1) % 4;
    NSString *base = [CLDL(@"печатает…") stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"…."]];
    _pillText[0].text = [base stringByAppendingString:[@"..." substringToIndex:(NSUInteger)_dots]];
}
@end


#pragma mark - 15.12 Смифняфки: a little screen that floats, lags, gets snow and a konata

@implementation CLDFunPreview {
    UIView *_card;
    NSArray<UIView *> *_blocks;
    UIImageView *_kon;
    CAEmitterLayer *_fall;
    BOOL _zeroG, _konata, _lags;
    NSInteger _particles, _fallKind;
    NSUInteger _step;
}
- (void)build {
    _card = [UIView new];
    _card.layer.cornerRadius = 16;
    _card.layer.cornerCurve = kCACornerCurveContinuous;
    _card.clipsToBounds = YES;
    [self addSubview:_card];
    NSMutableArray *bs = [NSMutableArray array];
    for (int i = 0; i < 4; i++) {   // a header, two messages, a round button
        UIView *b = [UIView new];
        b.layer.cornerCurve = kCACornerCurveContinuous;
        [_card addSubview:b];
        [bs addObject:b];
    }
    _blocks = bs;
    _fall = [CAEmitterLayer layer];
    _fall.emitterShape = kCAEmitterLayerLine;
    _fall.birthRate = 0;
    [_card.layer addSublayer:_fall];
    _fallKind = -1;
    _kon = [[UIImageView alloc] initWithImage:CLDKonataPicture()];
    _kon.contentMode = UIViewContentModeScaleAspectFit;
    [_card addSubview:_kon];
}
- (BOOL)readState {
    BOOL z = CLDPrefOn(@"fun.zeroG"), k = CLDPrefOn(@"feature.konata"), l = CLDPrefOn(@"fun.lags");
    NSInteger p = MAX(0, MIN(4, [CLDSettings.shared integerForKey:@"particles.kind"]));
    BOOL ch = z != _zeroG || k != _konata || l != _lags || p != _particles;
    _zeroG = z; _konata = k; _lags = l; _particles = p;
    return ch;
}
- (void)setUpFall {
    if (_fallKind == _particles) return;
    _fallKind = _particles;
    if (!_particles) { _fall.birthRate = 0; return; }
    NSString *sym = @[@"", @"snowflake", @"leaf.fill", @"drop.fill", @"sparkle"][(NSUInteger)_particles];
    UIImage *g = [CLDSym(sym, 18, UIImageSymbolWeightBold) imageWithTintColor:UIColor.whiteColor renderingMode:UIImageRenderingModeAlwaysOriginal];
    UIImage *img = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(24, 24)] imageWithActions:^(__unused UIGraphicsImageRendererContext *c) {
        [g drawInRect:CGRectMake((24 - g.size.width) / 2, (24 - g.size.height) / 2, g.size.width, g.size.height)];
    }];
    CAEmitterCell *c = [CAEmitterCell emitterCell];
    c.contents = (__bridge id)img.CGImage;
    BOOL rain = _particles == 3;
    c.birthRate = rain ? 7 : 3.2;
    c.lifetime = 7;
    c.velocity = rain ? 70 : 16;
    c.velocityRange = rain ? 15 : 8;
    c.yAcceleration = rain ? 30 : 5;
    c.emissionLongitude = M_PI;
    c.emissionRange = rain ? 0.05 : 0.5;
    c.spin = _particles == 2 ? 0.9 : 0.3;
    c.spinRange = 1.2;
    c.scale = rain ? 0.32 : 0.42;
    c.scaleRange = 0.15;
    c.alphaSpeed = -0.08;
    c.color = CLDTheme.shared.menuAccent.CGColor;
    _fall.emitterCells = @[c];
    _fall.birthRate = 1;
}
- (void)place {
    CLDTheme *t = CLDTheme.shared;
    CGRect S = [self stage];
    CGFloat W = S.size.width, H = S.size.height;
    _card.frame = CGRectMake(0, S.origin.y, W, H);
    _card.backgroundColor = [t veil:0.06];
    CGRect base[4] = {
        CGRectMake(12, 12, W * 0.42, 14),
        CGRectMake(12, 36, W * 0.55, 26),
        CGRectMake(W - 12 - W * 0.38, 70, W * 0.38, 26),
        CGRectMake(W - 12 - 26, 10, 26, 26),
    };
    for (NSUInteger i = 0; i < 4; i++) {
        UIView *b = _blocks[i];
        CLDPut(b, base[i]);
        b.layer.cornerRadius = i == 0 ? 7 : 13;
        b.backgroundColor = i == 2 ? t.accentPillBg : i == 3 ? t.menuAccent : [t veil:0.12];
        CGFloat ph = (CGFloat)_step * 0.9 + i * 1.7;
        b.transform = _zeroG ? CGAffineTransformRotate(CGAffineTransformMakeTranslation(5 * sin(ph), -7 - 6 * cos(ph)), 0.12 * sin(ph + 1))
                             : CGAffineTransformIdentity;
    }
    // the konata walks along the bottom while it is on
    CGFloat ks = 34, span = MAX(1, W - ks - 24);
    CGFloat pos = fmod((CGFloat)_step * 23, span * 2);
    CGFloat kx = 12 + (pos < span ? pos : span * 2 - pos);
    CLDPut(_kon, CGRectMake(kx, H - ks - 4, ks, ks));
    _kon.alpha = _konata ? 1 : 0;
    CGAffineTransform face = pos < span ? CGAffineTransformIdentity : CGAffineTransformMakeScale(-1, 1);
    _kon.transform = _konata ? CGAffineTransformTranslate(face, 0, (_step % 2) ? -3 : 0) : CGAffineTransformScale(face, 0.4, 0.4);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _fall.frame = _card.bounds;
    _fall.emitterPosition = CGPointMake(W / 2, -8);
    _fall.emitterSize = CGSizeMake(W, 1);
    [CATransaction commit];
    [self setUpFall];
}
- (void)apply:(BOOL)animated { CLDSpring(animated, 0.7, 0.72, ^{ [self place]; }); }
- (double)loopEvery { return 0.75; }
- (void)tick {
    _step++;
    if (_lags && _step % 3 == 0) {   // a stutter: everything jumps, then stands
        [UIView performWithoutAnimation:^{ [self place]; }];
        _card.transform = CGAffineTransformMakeTranslation((_step % 2) ? 4 : -4, 0);
        [self after:0.12 run:^(CLDFunPreview *me) { me->_card.transform = CGAffineTransformIdentity; }];
        return;
    }
    if (_zeroG || _konata) CLDSpring(YES, 0.72, 0.8, ^{ [self place]; });
}
@end

#pragma mark - 15.12 Огонёк: the chat whose flame keeps itself

@implementation CLDStreakPreview {
    UIView *_card, *_chip, *_bubble;
    UIImageView *_ava, *_flame, *_bubbleIcon;
    UILabel *_name, *_line, *_days, *_bubbleText;
    BOOL _on, _sent, _sticker;
    NSInteger _count;
    NSString *_text;
}
- (void)build {
    _card = [UIView new];
    _card.layer.cornerRadius = 16;
    _card.layer.cornerCurve = kCACornerCurveContinuous;
    [self addSubview:_card];
    _ava = [UIImageView new];
    _ava.contentMode = UIViewContentModeScaleAspectFill;
    _ava.clipsToBounds = YES;
    [_card addSubview:_ava];
    _name = CLDTextLabel(15, UIFontWeightBold);
    _name.text = @"nebeesny";
    _line = CLDTextLabel(12, UIFontWeightMedium);
    [_card addSubview:_name];
    [_card addSubview:_line];
    _chip = [UIView new];
    _chip.layer.cornerRadius = 14;
    [_card addSubview:_chip];
    _flame = [[UIImageView alloc] initWithImage:CLDSym(@"flame.fill", 13, UIImageSymbolWeightBold)];
    _flame.contentMode = UIViewContentModeCenter;
    [_chip addSubview:_flame];
    _days = CLDTextLabel(13, UIFontWeightHeavy);
    [_chip addSubview:_days];
    _bubble = [UIView new];
    _bubble.layer.cornerRadius = 15;
    _bubble.layer.cornerCurve = kCACornerCurveContinuous;
    [self addSubview:_bubble];
    _bubbleIcon = [[UIImageView alloc] initWithImage:CLDSym(@"face.smiling.inverse", 13, UIImageSymbolWeightBold)];
    _bubbleIcon.contentMode = UIViewContentModeCenter;
    [_bubble addSubview:_bubbleIcon];
    _bubbleText = CLDTextLabel(13, UIFontWeightBold);
    [_bubble addSubview:_bubbleText];
    _count = 41;
}
- (BOOL)readState {
    BOOL on = CLDPrefOn(@"feature.streak");
    BOOL st = CLDStreak.shared.contentType == CLDStreakContentTypeSticker;
    NSString *tx = [CLDSettings.shared objectForKey:@"streak.text"];
    if (![tx isKindOfClass:NSString.class] || !tx.length) tx = @"🔥";
    BOOL ch = on != _on || st != _sticker || ![tx isEqualToString:_text ?: @""];
    _on = on; _sticker = st; _text = tx;
    if (!on) _sent = NO;
    return ch;
}
- (void)place {
    CLDTheme *t = CLDTheme.shared;
    CGRect S = [self stage];
    CGFloat W = S.size.width;
    _card.frame = CGRectMake(0, S.origin.y, W, 58);
    _card.backgroundColor = [t veil:0.06];
    _ava.frame = CGRectMake(10, 9, 40, 40);
    _ava.layer.cornerRadius = 20;
    _ava.image = self.avatar;
    _days.text = [NSString stringWithFormat:@"%ld", (long)_count];
    CGFloat dw = ceil([_days sizeThatFits:CGSizeMake(80, 20)].width);
    CGFloat cw = dw + 36;
    CLDPut(_chip, CGRectMake(W - cw - 10, 15, cw, 28));
    _chip.backgroundColor = _on ? t.accentPillBg : [t veil:0.08];
    _flame.frame = CGRectMake(8, 6, 16, 16);
    _flame.tintColor = _on ? [CLDTheme colorFromHex:0xFF8A3D] : t.textMuted;
    _days.frame = CGRectMake(26, 0, dw, 28);
    _days.textColor = _on ? t.accentPillFg : t.textMuted;
    _name.frame = CGRectMake(60, 10, W - 60 - cw - 18, 19);
    _line.text = _on ? CLDL(@"огонёк продлится сам") : CLDL(@"огонёк ждёт твоё сообщение");
    _line.textColor = _on ? t.menuAccent : t.textMuted;
    _line.frame = CGRectMake(60, 31, W - 60 - cw - 18, 16);
    // the message that goes out by itself
    _bubbleText.text = _sticker ? CLDL(@"стикер") : _text;
    _bubbleIcon.hidden = !_sticker;
    CGFloat bw = ceil([_bubbleText sizeThatFits:CGSizeMake(W * 0.6, 20)].width) + (_sticker ? 44 : 26);
    CGRect br = CGRectMake(W - bw - 6, S.origin.y + 58 + 10, bw, 30);
    CLDPut(_bubble, br);
    _bubble.backgroundColor = t.menuAccent;
    _bubbleIcon.frame = CGRectMake(10, 7, 16, 16);
    _bubbleIcon.tintColor = t.controlOnFg;
    _bubbleText.frame = CGRectMake(_sticker ? 30 : 13, 0, bw - (_sticker ? 42 : 26), 30);
    _bubbleText.textColor = t.controlOnFg;
    _bubble.alpha = _sent ? 1 : 0;
    _bubble.transform = _sent ? CGAffineTransformIdentity : CGAffineTransformScale(CGAffineTransformMakeTranslation(24, 6), 0.7, 0.7);
}
- (void)apply:(BOOL)animated { CLDSpring(animated, 0.55, 0.72, ^{ [self place]; }); }
- (double)loopEvery { return 2.6; }
- (void)tick {
    if (!_on) return;
    _sent = NO;
    CLDSpring(YES, 0.3, 1, ^{ [self place]; });
    [self after:0.55 run:^(CLDStreakPreview *me) {
        me->_sent = YES;
        me->_count = me->_count >= 999 ? 1 : me->_count + 1;
        CLDSpring(YES, 0.6, 0.6, ^{ [me place]; });
        me->_chip.transform = CGAffineTransformMakeScale(1.18, 1.18);
        CLDSpring(YES, 0.6, 0.45, ^{ me->_chip.transform = CGAffineTransformIdentity; });
    }];
}
@end

#pragma mark - 15.12 Экспорт и импорт: the settings file

@implementation CLDExportPreview {
    UIView *_card, *_mark, *_file;
    UIImageView *_fileIcon;
    UILabel *_fileText;
    NSArray<UILabel *> *_lines;
    NSString *_sig;
    NSUInteger _at;
}
static NSArray<NSString *> *CLDExportKeys(void) { return @[@"feature.ghost", @"feature.streak", @"feature.konata", @"feature.keepDeleted"]; }
- (void)build {
    _card = [UIView new];
    _card.layer.cornerRadius = 16;
    _card.layer.cornerCurve = kCACornerCurveContinuous;
    _card.clipsToBounds = YES;
    [self addSubview:_card];
    _mark = [UIView new];
    _mark.layer.cornerRadius = 6;
    [_card addSubview:_mark];
    NSMutableArray *ls = [NSMutableArray array];
    for (NSUInteger i = 0; i < CLDExportKeys().count + 2; i++) {
        UILabel *l = [UILabel new];
        l.font = [UIFont monospacedSystemFontOfSize:11.5 weight:UIFontWeightMedium];
        l.lineBreakMode = NSLineBreakByTruncatingTail;
        [_card addSubview:l];
        [ls addObject:l];
    }
    _lines = ls;
    _file = [UIView new];
    _file.layer.cornerRadius = 13;
    [_card addSubview:_file];
    _fileIcon = [[UIImageView alloc] initWithImage:CLDSym(@"doc.text.fill", 11, UIImageSymbolWeightBold)];
    _fileIcon.contentMode = UIViewContentModeCenter;
    [_file addSubview:_fileIcon];
    _fileText = CLDTextLabel(11, UIFontWeightBold);
    _fileText.text = @"skytok-settings.json";
    [_file addSubview:_fileText];
}
- (BOOL)readState {
    NSMutableString *sig = [NSMutableString string];
    for (NSString *k in CLDExportKeys()) [sig appendString:CLDPrefOn(k) ? @"1" : @"0"];
    BOOL ch = ![sig isEqualToString:_sig ?: @""];
    _sig = sig;
    return ch;
}
- (void)place {
    CLDTheme *t = CLDTheme.shared;
    CGRect S = [self stage];
    CGFloat W = S.size.width;
    _card.frame = CGRectMake(0, S.origin.y, W, S.size.height);
    _card.backgroundColor = [t veil:0.06];
    NSArray<NSString *> *keys = CLDExportKeys();
    CGFloat lh = 14.5, y0 = 9;
    for (NSUInteger i = 0; i < _lines.count; i++) {
        UILabel *l = _lines[i];
        l.frame = CGRectMake(14, y0 + i * lh, W - 28, lh);
        if (i == 0) { l.text = @"{"; l.textColor = t.textMuted; continue; }
        if (i == _lines.count - 1) { l.text = @"}"; l.textColor = t.textMuted; continue; }
        NSString *k = keys[i - 1];
        BOOL on = CLDPrefOn(k);
        NSMutableAttributedString *a = [[NSMutableAttributedString alloc] initWithString:[NSString stringWithFormat:@"  \"%@\": ", k]
                                                                               attributes:@{NSForegroundColorAttributeName: t.textPrimary, NSFontAttributeName: l.font}];
        [a appendAttributedString:[[NSAttributedString alloc] initWithString:[NSString stringWithFormat:@"%@%@", on ? @"true" : @"false", i + 2 < _lines.count ? @"," : @""]
                                                                  attributes:@{NSForegroundColorAttributeName: on ? t.menuAccent : t.textMuted,
                                                                               NSFontAttributeName: [UIFont monospacedSystemFontOfSize:11.5 weight:UIFontWeightBold]}]];
        l.attributedText = a;
    }
    NSUInteger at = 1 + _at % keys.count;
    _mark.frame = CGRectMake(8, y0 + at * lh - 1, W - 16, lh + 2);
    _mark.backgroundColor = [t.menuAccent colorWithAlphaComponent:0.16];
    CGFloat fw = ceil([_fileText sizeThatFits:CGSizeMake(200, 20)].width) + 32;
    _file.frame = CGRectMake(W - fw - 10, 8, fw, 26);
    _file.backgroundColor = t.accentPillBg;
    _fileIcon.frame = CGRectMake(8, 5, 16, 16);
    _fileIcon.tintColor = t.accentPillFg;
    _fileText.frame = CGRectMake(25, 0, fw - 31, 26);
    _fileText.textColor = t.accentPillFg;
}
- (double)loopEvery { return 0.9; }
- (void)tick {
    _at++;
    CLDSpring(YES, 0.45, 0.82, ^{ [self place]; });
}
@end
