// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDM3Pictures.h"
#import "CLDM3Foot.h"
#import "CLDM3Home.h"
#import "CLDM3Motion.h"
#import "CLDMenuFont.h"
#import "CLDPreviewArt.h"
#import "CLDGlyph.h"
#import "CLDLoc.h"
#import "CLDSettings.h"
#import "CLDStreak.h"
#import "CLDTouch.h"

UIImage *CLDKonataPicture(void);     // CLDKonata.x
UIImage *CLDKonataPictureNow(void);  // CLDKonata.x: the one that walks, the owner's own or the konata
UIImage *CLDScreamerPreviewImage(void);   // CLDPranks.x
UIImage *CLDAvariykaPreviewImage(void);   // CLDPranks.x
NSURL *CLDParticleOwnURL(void);      // CLDParticles.x
void CLDNickLeavePlain(UILabel *l);

static UIColor *Role(CLDRole r) { return [CLDTheme.shared role:r]; }
static UIColor *Pair(uint32_t light, uint32_t dark) { return [CLDTheme.shared packageLight:light dark:dark]; }
// The words of a picture grow with the system's text only a little: the picture has one size, VoiceOver reads its label.
static UIFont *PicFont(CGFloat size, CGFloat wght) {
    CGFloat k = CLDMenuTextScale();
    return [CLDTheme.shared m3FontOfSize:k > 1.15 ? size * 1.15 / k : size wght:wght];
}
static UILabel *Words(UIView *box, NSString *text, CGFloat size, CGFloat wght, UIColor *ink, NSTextAlignment align) {
    UILabel *l = [UILabel new];
    CLDNickLeavePlain(l);
    l.text = text;
    l.font = PicFont(size, wght);
    l.textColor = ink;
    l.textAlignment = align;
    l.adjustsFontSizeToFitWidth = YES;
    l.minimumScaleFactor = 0.6;
    [box addSubview:l];
    return l;
}
static void Stand(UILabel *l, CGFloat x, CGFloat centre, CGFloat w) {   // a line of words by its middle
    CGFloat h = ceil(l.font.lineHeight) + 2;
    l.frame = CGRectMake(x, centre - h / 2, w, h);
}
static UIImageView *Pic(UIView *box, UIImage *img) {
    UIImageView *v = [[UIImageView alloc] initWithImage:img];
    v.contentMode = UIViewContentModeScaleAspectFit;
    [box addSubview:v];
    return v;
}
static void Seat(UIView *v, CGRect r) {   // a view that may carry a transform
    v.bounds = (CGRect){ CGPointZero, r.size };
    v.center = CGPointMake(CGRectGetMidX(r), CGRectGetMidY(r));
}
static void Told(UIView *v, NSMapTable *was, BOOL after) {   // the words and pictures that change with the pose
    for (UIView *s in v.subviews) {
        id now = [s isKindOfClass:UILabel.class] ? (id)((UILabel *)s).text : [s isKindOfClass:UIImageView.class] ? (id)((UIImageView *)s).image : nil;
        if (!after) { if (now) [was setObject:now forKey:s]; }
        else {
            id old = [was objectForKey:s];
            if (old && now != old && ![now isEqual:old]) {
                CATransition *f = [CATransition animation];
                f.type = kCATransitionFade;
                f.duration = 0.24;
                f.timingFunction = CLDCurveFunction(CLDCurveBoth);
                [s.layer addAnimation:f forKey:@"cld.words"];
            }
        }
        Told(s, was, after);
    }
}
// From the pose of now to the next one; at once when nothing should move. 24.12 (owner: «в предпросмотрах сделай более плавные
// анимации»): on Material's slow spatial spring, which takes over from a change still running (the 0.3 s curve began each one
// anew), and words and pictures that change fade over the old ones instead of jumping.
static void Move(UIView *v, BOOL animated, void (^b)(void)) {
    if (!animated || CLDMenuCalm() || !v.window) { [UIView performWithoutAnimation:b]; return; }
    NSMapTable *was = [NSMapTable strongToStrongObjectsMapTable];
    Told(v, was, NO);
    CLDSpringRun(CLDSpringSlow, b, nil);
    Told(v, was, YES);
}

#pragma mark - a picture

@interface CLDM3Picture ()
@property (nonatomic) CLDM3Pic kind;
- (void)build;
- (void)place;            // frames and colours from the state
- (BOOL)read;             // the settings; YES when the picture changes
- (void)live:(BOOL)on;    // on screen or not: the endless movements
- (NSString *)saying;
@end
@interface CLDPicWho : CLDM3Picture @end
@interface CLDPicNick : CLDM3Picture @end
@interface CLDPicStreak : CLDM3Picture @end
@interface CLDPicKonata : CLDM3Picture @end
@interface CLDPicFall : CLDM3Picture @end
@interface CLDPicFeed : CLDM3Picture @end

@implementation CLDM3Picture
+ (instancetype)of:(CLDM3Pic)kind {
    Class c = CLDPicWho.class;
    switch (kind) {
        case CLDM3PicWho: case CLDM3PicBadges: case CLDM3PicFont: c = CLDPicWho.class; break;
        case CLDM3PicNick: c = CLDPicNick.class; break;
        case CLDM3PicStreak: c = CLDPicStreak.class; break;
        case CLDM3PicKonata: case CLDM3PicScream: case CLDM3PicAlarm: case CLDM3PicKonataOne: c = CLDPicKonata.class; break;
        case CLDM3PicFall: c = CLDPicFall.class; break;
        case CLDM3PicFeed: c = CLDPicFeed.class; break;
    }
    CLDM3Picture *p = [[c alloc] initWithFrame:CGRectMake(0, 0, 360, 180)];
    p.kind = kind;
    [p read];
    [p build];
    return p;
}
- (CGFloat)height {
    switch (self.kind) {
        case CLDM3PicWho: return 164;
        case CLDM3PicBadges: return 150;
        case CLDM3PicNick: return 88;
        case CLDM3PicFont: return 116;
        case CLDM3PicStreak: return 183;
        case CLDM3PicScream: case CLDM3PicAlarm: case CLDM3PicKonataOne: return 160;
        case CLDM3PicKonata: return 148;
        case CLDM3PicFall: return 140;
        case CLDM3PicFeed: return 150;
    }
    return 148;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.clipsToBounds = YES;
    self.userInteractionEnabled = NO;
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitImage;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(changed:) name:CLDSettingsDidChangeNotification object:nil];
    return self;
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (void)changed:(__unused NSNotification *)n {
    __weak CLDM3Picture *ws = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        CLDM3Picture *me = ws;
        if (!me || ![me read]) return;
        me.accessibilityLabel = [me saying];
        Move(me, YES, ^{ [me place]; });
        [me live:me.window != nil];
    });
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window && [self read]) [self setNeedsLayout];
    [self live:self.window != nil];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    self.accessibilityLabel = [self saying];
    [UIView performWithoutAnimation:^{ [self place]; }];
    [self live:self.window != nil];
}
- (void)setAvatar:(UIImage *)avatar { _avatar = avatar; [self setNeedsLayout]; }
- (void)setFrameID:(NSString *)frameID { _frameID = [frameID copy]; [self setNeedsLayout]; }
- (void)setNick:(NSString *)nick { _nick = [nick copy]; [self setNeedsLayout]; }
- (void)setHandle:(NSString *)handle { _handle = [handle copy]; [self setNeedsLayout]; }
- (void)setTitle:(UIView *)title { [_title removeFromSuperview]; _title = title; if (title) [self addSubview:title]; [self setNeedsLayout]; }
- (void)build {}
- (void)place {}
- (BOOL)read { return NO; }
- (void)live:(__unused BOOL)on {}
- (NSString *)saying { return CLDL(@"Предпросмотр"); }
// What moves through the picture goes out softly at its edges: it has no ground to be cut by.
- (void)fadeOut:(BOOL)sideways {
    CAGradientLayer *g = [self.layer.mask isKindOfClass:CAGradientLayer.class] ? (CAGradientLayer *)self.layer.mask : [CAGradientLayer layer];
    CGFloat at = 16 / MAX(33, sideways ? self.bounds.size.width : self.bounds.size.height);
    g.frame = self.bounds;
    g.colors = @[(id)UIColor.clearColor.CGColor, (id)UIColor.blackColor.CGColor, (id)UIColor.blackColor.CGColor, (id)UIColor.clearColor.CGColor];
    g.locations = @[@0, @(at), @(1 - at), @1];
    g.startPoint = sideways ? CGPointMake(0, 0.5) : CGPointMake(0.5, 0);
    g.endPoint = sideways ? CGPointMake(1, 0.5) : CGPointMake(0.5, 1);
    self.layer.mask = g;
}
// The nick given as a view, kept inside the picture.
- (void)seatTitle:(CGFloat)centre {
    UIView *t = self.title;
    CGFloat w = t.bounds.size.width, room = self.bounds.size.width - 32;
    t.transform = w > room && w > 0 ? CGAffineTransformMakeScale(room / w, room / w) : CGAffineTransformIdentity;
    t.center = CGPointMake(self.bounds.size.width / 2, centre);
}
@end

#pragma mark - 1, 5, 8: who you are

@implementation CLDPicWho {
    CLDAvatarArt *_art;
    UILabel *_name, *_at;
}
- (void)build {
    BOOL small = self.kind == CLDM3PicBadges;
    _art = [CLDAvatarArt art];
    [self addSubview:_art];
    _name = Words(self, nil, small ? 21 : 22, 700, Role(CLDRoleOnSurface), NSTextAlignmentCenter);
    _at = Words(self, nil, 14, 400, Role(CLDRoleOnSurfaceVariant), NSTextAlignmentCenter);
}
- (void)place {
    BOOL small = self.kind == CLDM3PicBadges;
    CGFloat W = self.bounds.size.width, d = small ? 64 : 80;
    if (self.kind == CLDM3PicFont) {
        _art.picture = self.avatar;
        _art.frame = CGRectMake(0, -6, W, 62 + 24);
        _name.text = self.nick;
        _name.hidden = self.title != nil;
        _at.hidden = YES;
        Stand(_name, 16, 94, W - 32);
        [self seatTitle:94];
        return;
    }
    _art.picture = self.avatar;
    _art.frameID = self.frameID;
    _art.frame = CGRectMake(0, 0, W, d + 24);   // the drawing keeps 12 above and below the avatar
    _name.text = self.nick;
    _at.text = self.handle;
    _name.hidden = self.title != nil;
    Stand(_name, 16, small ? 102 : 118, W - 32);
    [self seatTitle:small ? 102 : 118];
    Stand(_at, 16, small ? 130 : 144, W - 32);
}
- (NSString *)saying { return [NSString stringWithFormat:@"%@, %@ %@", CLDL(@"Предпросмотр"), self.nick ?: @"", self.handle ?: @""]; }
@end

@implementation CLDPicNick {
    UILabel *_name;
}
- (void)build { _name = Words(self, nil, 28, 700, Role(CLDRoleOnSurface), NSTextAlignmentCenter); }
- (void)place {
    _name.text = self.nick;
    _name.hidden = self.title != nil;
    Stand(_name, 16, self.bounds.size.height / 2, self.bounds.size.width - 32);
    [self seatTitle:self.bounds.size.height / 2];
}
- (NSString *)saying { return [NSString stringWithFormat:@"%@, %@", CLDL(@"Предпросмотр"), self.nick ?: @""]; }
@end

#pragma mark - 18: the streak

@implementation CLDPicStreak {
    UIImageView *_ava, *_flame, *_spark, *_gift;
    UILabel *_name, *_days, *_line, *_mine;
    UIView *_bubble, *_reply, *_card;
    CAShapeLayer *_shape;
    BOOL _on, _sticker;
    NSString *_text;
}
- (void)build {
    _ava = Pic(self, nil);
    _ava.contentMode = UIViewContentModeScaleAspectFill;
    _ava.layer.cornerRadius = 22;
    _ava.clipsToBounds = YES;
    _name = Words(self, nil, 16, 700, Role(CLDRoleOnSurface), NSTextAlignmentLeft);
    _flame = Pic(self, [UIImage cld_glyph:@"flame.fill" box:17]);
    _days = Words(self, [NSString stringWithFormat:CLDL(@"%d дней"), 128], 12.5, 520, Role(CLDRoleOnContainer), NSTextAlignmentLeft);
    _bubble = [UIView new];
    _shape = [CAShapeLayer layer];
    [_bubble.layer addSublayer:_shape];
    [self addSubview:_bubble];
    _line = Words(_bubble, CLDL(@"Продолжаем?"), 15, 500, Role(CLDRoleOnSurface), NSTextAlignmentLeft);
    _spark = Pic(_bubble, [UIImage cld_glyph:@"flame.fill" box:21]);
    _card = [UIView new];
    _card.layer.cornerRadius = 21;
    _card.layer.cornerCurve = kCACornerCurveContinuous;
    [self addSubview:_card];
    _gift = Pic(_card, CLDKonataPicture());
    _reply = [UIView new];
    _reply.layer.cornerRadius = 22;
    _reply.layer.cornerCurve = kCACornerCurveContinuous;
    [self addSubview:_reply];
    _mine = Words(_reply, nil, 15, 500, Role(CLDRoleOnPrimary), NSTextAlignmentCenter);
}
- (BOOL)read {
    BOOL on = [CLDSettings.shared boolForKey:@"feature.streak"], st = CLDStreak.shared.contentType == CLDStreakContentTypeSticker;
    NSString *x = [CLDSettings.shared objectForKey:@"streak.text"];
    if (![x isKindOfClass:NSString.class] || !x.length) x = @"🔥";
    BOOL ch = on != _on || st != _sticker || ![x isEqualToString:_text ?: @""];
    _on = on; _sticker = st; _text = [x copy];
    return ch;
}
- (void)place {
    CGFloat W = self.bounds.size.width, H = self.bounds.size.height;
    _ava.image = self.avatar;
    _ava.frame = CGRectMake(14, 13, 44, 44);
    _name.text = self.nick;
    Stand(_name, 69, 26, W - 69 - 16);
    _flame.frame = CGRectMake(68, 37, 17, 17);
    _flame.tintColor = _spark.tintColor = _on ? Pair(0xB85514, 0xFFD1A1) : Role(CLDRoleOnSurfaceVariant);
    Stand(_days, 89, 46, W - 89 - 16);
    CGFloat lw = MIN(ceil([_line sizeThatFits:CGSizeMake(W, 40)].width), W - 210);
    CGRect b = CGRectMake(16, 69, lw + 14 + 9 + 21 + 14, 42);
    _bubble.frame = b;
    const CGFloat c[4] = { 7, 22, 22, 22 };
    _shape.path = CLDFourCorners(_bubble.bounds, c).CGPath;
    _shape.fillColor = Role(CLDRoleContainerHigh).CGColor;
    Stand(_line, 14, 21, lw);
    _spark.frame = CGRectMake(b.size.width - 14 - 21, 10, 21, 21);
    // what the mod sends: the sticker or the words chosen; nothing while the streak is not kept
    CGAffineTransform gone = CGAffineTransformMakeScale(0.7, 0.7);
    BOOL s = _on && _sticker, m = _on && !_sticker;
    Seat(_card, CGRectMake(W - 101, H - 105, 88, 88));
    _card.backgroundColor = Role(CLDRoleContainerHigh);
    _card.alpha = s ? 1 : 0;
    _card.transform = s ? CGAffineTransformIdentity : gone;
    _gift.frame = CGRectMake(9, 9, 70, 70);
    _mine.text = _text;
    CGFloat mw = MIN(W - 90, ceil([_mine sizeThatFits:CGSizeMake(W, 40)].width) + 30);
    Seat(_reply, CGRectMake(W - 13 - MAX(48, mw), H - 17 - 42, MAX(48, mw), 42));
    _reply.backgroundColor = Role(CLDRolePrimary);
    Stand(_mine, 12, 21, _reply.bounds.size.width - 24);
    _reply.alpha = m ? 1 : 0;
    _reply.transform = m ? CGAffineTransformIdentity : gone;
}
- (NSString *)saying {
    return [NSString stringWithFormat:@"%@, %@", CLDL(@"Предпросмотр"), !_on ? CLDL(@"огонёк ждёт твоё сообщение") : _sticker ? CLDL(@"стикер") : _text];
}
@end

#pragma mark - 24, 25, 26: the konatas

@implementation CLDPicKonata {
    NSMutableArray<UIImageView *> *_them;
    CAShapeLayer *_water;
    BOOL _loose, _scares;
}
- (void)build {
    _water = [CAShapeLayer layer];
    _water.fillColor = nil;
    _water.lineWidth = 1.6;
    _water.lineCap = kCALineCapRound;
    _water.opacity = 0.85;
    [self.layer addSublayer:_water];
    _them = [NSMutableArray array];
    UIImage *pic = self.kind == CLDM3PicScream ? CLDScreamerPreviewImage() : self.kind == CLDM3PicAlarm ? CLDAvariykaPreviewImage() : CLDKonataPictureNow();
    for (int i = 0; i < (self.kind == CLDM3PicKonata ? 3 : 1); i++) [_them addObject:Pic(self, pic ?: CLDKonataPicture())];
}
- (BOOL)read {
    BOOL z = [CLDSettings.shared boolForKey:@"fun.zeroG"], s = [CLDSettings.shared boolForKey:self.kind == CLDM3PicAlarm ? @"fun.avariyka" : @"fun.screamer"], ch = z != _loose || s != _scares;
    _loose = z; _scares = s;
    return ch;
}
- (void)place {
    CGFloat W = self.bounds.size.width, H = self.bounds.size.height;
    UIBezierPath *p = [UIBezierPath bezierPath];
    CGFloat y = H - 20;
    [p moveToPoint:CGPointMake(0, y)];
    for (CGFloat x = 0; x < W; x += 28) {
        [p addQuadCurveToPoint:CGPointMake(x + 14, y) controlPoint:CGPointMake(x + 7, y - 4)];
        [p addQuadCurveToPoint:CGPointMake(x + 28, y) controlPoint:CGPointMake(x + 21, y + 4)];
    }
    _water.path = p.CGPath;
    _water.strokeColor = Role(CLDRoleWave).CGColor;
    [self fadeOut:YES];
    _water.hidden = self.kind == CLDM3PicAlarm;
    if (self.kind == CLDM3PicAlarm) { Seat(_them[0], CGRectMake(0, 6, W, H - 12)); return; }
    if (_them.count == 1) { Seat(_them[0], CGRectMake((W - 114) / 2, H - 138, 114, 114)); return; }
    Seat(_them[0], CGRectMake(28, H - 83, 60, 60));
    Seat(_them[1], CGRectMake((W - 96) / 2, H - 118, 96, 96));
    Seat(_them[2], CGRectMake(W - 82, H - 134, 50, 50));
}
// weightless: they drift; the screamer: once in three seconds the konata jumps out
- (void)live:(BOOL)on {
    BOOL scream = _them.count == 1;
    if (self.kind == CLDM3PicKonataOne) return;
    for (NSUInteger i = 0; i < _them.count; i++) {
        CALayer *l = _them[i].layer;
        if (!on || CLDMenuCalm() || !(scream ? _scares : _loose)) { [l removeAnimationForKey:@"live"]; continue; }
        if ([l animationForKey:@"live"]) continue;
        CAAnimation *a;
        if (scream) {
            CAKeyframeAnimation *k = [CAKeyframeAnimation animationWithKeyPath:@"transform.scale"];
            k.values = @[@1, @1, self.kind == CLDM3PicAlarm ? @1.06 : @1.32, @1];
            k.keyTimes = @[@0, @0.7, @0.85, @1];
            k.timingFunctions = @[CLDCurveFunction(CLDCurveE), CLDCurveFunction(CLDCurveE), CLDCurveFunction(CLDCurveE)];
            k.duration = 3;
            a = k;
        } else {
            CABasicAnimation *up = [CABasicAnimation animationWithKeyPath:@"transform.translation.y"];
            up.fromValue = @4; up.toValue = @(-12);
            CABasicAnimation *turn = [CABasicAnimation animationWithKeyPath:@"transform.rotation"];
            turn.fromValue = @(-0.09); turn.toValue = @0.09;
            CAAnimationGroup *g = [CAAnimationGroup animation];
            g.animations = @[up, turn];
            g.duration = 2.1 + 0.45 * i;
            g.autoreverses = YES;
            g.timeOffset = 0.8 * i;
            g.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
            a = g;
        }
        a.repeatCount = HUGE_VALF;
        a.removedOnCompletion = NO;
        [l addAnimation:a forKey:@"live"];
    }
}
@end

#pragma mark - 28: the particles

@implementation CLDPicFall {
    NSMutableArray<CALayer *> *_bits;
    UILabel *_name;
    NSInteger _what, _drawn;
    CGFloat _speed, _dense;
}
- (void)build {
    _drawn = -1;
    _bits = [NSMutableArray array];
    for (int i = 0; i < 43; i++) { CALayer *l = [CALayer layer]; [self.layer addSublayer:l]; [_bits addObject:l]; }
    _name = Words(self, nil, 22, 700, Role(CLDRoleOnSurface), NSTextAlignmentCenter);
}
- (BOOL)read {
    NSInteger w = MAX(0, MIN(4, [CLDSettings.shared integerForKey:@"particles.kind"]));
    id s = [CLDSettings.shared objectForKey:@"particles.speed"], d = [CLDSettings.shared objectForKey:@"particles.density"];
    CGFloat sp = [s respondsToSelector:@selector(doubleValue)] && [s doubleValue] > 0 ? [s doubleValue] : 1, de = [d respondsToSelector:@selector(doubleValue)] && [d doubleValue] > 0 ? [d doubleValue] : 1;
    BOOL ch = w != _what || fabs(sp - _speed) > 0.01 || fabs(de - _dense) > 0.01;
    _what = w; _speed = sp; _dense = de;
    return ch;
}
- (UIImage *)bitOf:(CGFloat)side {
    if (_what == 4) { NSURL *u = CLDParticleOwnURL(); return u ? [UIImage imageWithContentsOfFile:u.path] : nil; }
    return [[UIImage cld_glyph:_what == 2 ? @"leaf.fill" : @"drop.fill" box:side] imageWithTintColor:Role(CLDRoleOnContainer) renderingMode:UIImageRenderingModeAlwaysOriginal];
}
- (void)place {
    static const CGFloat size[5] = { 4, 6, 8, 3, 10 }, seen[5] = { 0.32, 0.46, 0.6, 0.74, 0.88 };
    CGFloat W = self.bounds.size.width, H = self.bounds.size.height;
    BOOL again = _drawn != _what;
    _drawn = _what;
    UIImage *img = again && _what > 1 ? [self bitOf:22] : nil;
    // the frame's number at the usual density, fewer for a thinner fall
    NSInteger shown = !_what ? 0 : MIN(43, MAX(8, lround(43 * MIN(1, _dense))));
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    for (int i = 0; i < 43; i++) {
        CALayer *l = _bits[i];
        CGFloat d = size[i % 5] * (_what > 1 ? 1.9 : 1);
        CGFloat x = fmod(7 + 101 * i, 350) / 350 * W, y = fmod(5 + 157 * i, 167) / 167 * H;
        [l removeAnimationForKey:@"fall"];
        l.bounds = CGRectMake(0, 0, d, d);
        l.position = CGPointMake(x + d / 2, y + d / 2);
        l.cornerRadius = _what == 1 ? d / 2 : 0;
        l.backgroundColor = _what == 1 ? Role(CLDRoleOnContainer).CGColor : nil;
        l.contentsGravity = kCAGravityResizeAspect;
        if (again) l.contents = (__bridge id)img.CGImage;
        l.opacity = seen[i % 5];
        l.hidden = i >= shown;
    }
    [CATransaction commit];
    _name.text = @[CLDL(@"Выкл"), CLDL(@"Снег"), CLDL(@"Листья"), CLDL(@"Дождь"), CLDL(@"Своя картинка")][(NSUInteger)_what];
    Stand(_name, 16, H / 2, W - 32);
    [self fadeOut:NO];
}
- (void)live:(BOOL)on {
    CGFloat H = self.bounds.size.height;
    for (NSUInteger i = 0; i < _bits.count; i++) {
        CALayer *l = _bits[i];
        if (!on || !_what || l.hidden || CLDMenuCalm() || H < 20) { [l removeAnimationForKey:@"fall"]; continue; }
        if ([l animationForKey:@"fall"]) continue;
        CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"position.y"];
        a.fromValue = @(-12);
        a.toValue = @(H + 12);
        a.duration = (_what == 3 ? 1.5 : 6) * (1 + 0.16 * (i % 4)) / MAX(0.3, _speed);
        a.timeOffset = a.duration * (l.position.y + 12) / (H + 24);   // each goes on from where it stands
        a.repeatCount = HUGE_VALF;
        a.removedOnCompletion = NO;
        [l addAnimation:a forKey:@"fall"];
    }
}
- (NSString *)saying { return [NSString stringWithFormat:@"%@, %@", CLDL(@"Предпросмотр"), _name.text ?: @""]; }
@end

#pragma mark - the page's button

UIControl *CLDM3Button(NSString *text, BOOL primary, void (^tap)(void)) {
    const CGFloat h = CLDM3ButtonHigh(), c[4] = { h / 2, h / 2, h / 2, h / 2 };   // Google's medium button, as in the panels
    CLDM3Tile *t = [[CLDM3Tile alloc] initWithFill:Role(primary ? CLDRolePrimary : CLDRolePrimaryContainer) corners:c];
    UIColor *ink = Role(primary ? CLDRoleOnPrimary : CLDRoleOnContainer);
    UILabel *l = [t say:text size:16 wght:500 ink:ink lines:1];
    t.align = NSTextAlignmentCenter;
    t.side = 24;
    t.foot = (h - ceil(l.font.lineHeight)) / 2;
    t.waveInk = ink;
    t.heldRadius = 12;   // Google's pressed shape of a medium button
    t.onTap = tap;
    [t.heightAnchor constraintEqualToConstant:h].active = YES;
    return t;
}

#pragma mark - the feed's strip

// Cards of 38 by 92, 6 apart, in the picture's middle: the videos stay, a kind that is hidden narrows to nothing and the rest
// closes up over it. The line under it counts what is out.
static const int kStrip[7] = { 0, 1, 0, 2, 0, 3, 0 };   // 0 a video, else the kind
@implementation CLDPicFeed {
    NSMutableArray<UIView *> *_cards;
    NSMutableArray<UIView *> *_marks;   // the play glyph or the kind's name, over the cards so that it does not narrow with one
    UILabel *_said;
    BOOL _out[4];
}
- (NSArray<NSString *> *)keys { return @[@"", @"feature.hideLive", @"feature.hideAI", @"feed.hideMixes"]; }
- (NSArray<NSString *> *)names { return @[@"", @"LIVE", CLDL(@"ИИ"), CLDL(@"Подборка")]; }
- (void)build {
    _cards = [NSMutableArray array];
    _marks = [NSMutableArray array];
    for (int i = 0; i < 7; i++) {
        UIView *c = [UIView new];
        c.layer.cornerRadius = 9;
        c.layer.cornerCurve = kCACornerCurveContinuous;
        c.clipsToBounds = YES;
        [self addSubview:c];
        [_cards addObject:c];
        if (kStrip[i]) {
            UILabel *l = Words(c, self.names[(NSUInteger)kStrip[i]], 11, 700, UIColor.whiteColor, NSTextAlignmentCenter);
            [_marks addObject:l];
        } else [_marks addObject:Pic(c, [UIImage cld_glyph:@"play.fill" box:20])];
    }
    _said = Words(self, nil, 12, 500, Role(CLDRoleOnSurfaceVariant), NSTextAlignmentCenter);
}
- (BOOL)read {
    BOOL ch = NO;
    for (NSUInteger k = 1; k < 4; k++) {
        BOOL v = [CLDSettings.shared boolForKey:self.keys[k]];
        ch |= v != _out[k];
        _out[k] = v;
    }
    return ch;
}
- (void)place {
    const CGFloat wide = 38, high = 92, gap = 6, top = 18;
    UIColor *kinds[4] = { Role(CLDRolePrimaryContainer), [CLDTheme harmonicTurn:-34 chroma:36 darkTone:44],
                          [CLDTheme harmonicTurn:40 chroma:38 darkTone:46], [CLDTheme harmonicTurn:-22 chroma:34 darkTone:30] };
    CGFloat total = -gap;
    for (int i = 0; i < 7; i++) if (!_out[kStrip[i]]) total += wide + gap;
    CGFloat x = (self.bounds.size.width - total) / 2;
    int out = 0;
    for (int k = 1; k < 4; k++) out += _out[k];
    for (NSUInteger i = 0; i < 7; i++) {
        int k = kStrip[i];
        UIView *c = _cards[i], *m = _marks[i];
        BOOL off = _out[k];
        CGFloat w = off ? 0 : wide, h = off ? high * 0.7 : high;
        Seat(c, CGRectMake(off ? x - gap / 2 : x, top + (high - h) / 2, w, h));
        c.alpha = off ? 0 : 1;
        c.backgroundColor = kinds[k];
        UIColor *ink = k ? [CLDTheme.shared inkOn:kinds[k]] : Role(CLDRoleOnContainer);
        m.bounds = k ? CGRectMake(0, 0, high - 16, 20) : CGRectMake(0, 0, 20, 20);
        m.center = CGPointMake(w / 2, h / 2);
        m.transform = k ? CGAffineTransformMakeRotation(-M_PI_2) : CGAffineTransformIdentity;
        if (k) ((UILabel *)m).textColor = ink; else m.tintColor = ink;
        if (!off) x += wide + gap;
    }
    _said.textColor = Role(CLDRoleOnSurfaceVariant);
    _said.text = out ? [NSString stringWithFormat:CLDL(@"Скрыто: %d"), out] : CLDL(@"Лента как у TikTok");
    Stand(_said, 16, top + high + 20, self.bounds.size.width - 32);
}
- (NSString *)saying { return [NSString stringWithFormat:@"%@, %@", CLDL(@"Предпросмотр"), _said.text ?: @""]; }
@end
