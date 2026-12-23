// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDM3Pictures.h"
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

#pragma mark - the ground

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
@interface CLDPicPhone : CLDM3Picture @end
@interface CLDPicStreak : CLDM3Picture @end
@interface CLDPicNotices : CLDM3Picture @end
@interface CLDPicChats : CLDM3Picture @end
@interface CLDPicWave : CLDM3Picture @end
@interface CLDPicKonata : CLDM3Picture @end
@interface CLDPicFall : CLDM3Picture @end
@interface CLDPicThanks : CLDM3Picture @end
@interface CLDPicFile : CLDM3Picture @end

@implementation CLDM3Picture {
    CAGradientLayer *_ground;
    NSMutableArray<CAShapeLayer *> *_cookies;
}
+ (instancetype)of:(CLDM3Pic)kind {
    Class c = CLDPicWho.class;
    switch (kind) {
        case CLDM3PicWho: case CLDM3PicBadges: case CLDM3PicFont: c = CLDPicWho.class; break;
        case CLDM3PicNick: c = CLDPicNick.class; break;
        case CLDM3PicPhone: c = CLDPicPhone.class; break;
        case CLDM3PicStreak: c = CLDPicStreak.class; break;
        case CLDM3PicNotices: c = CLDPicNotices.class; break;
        case CLDM3PicChats: c = CLDPicChats.class; break;
        case CLDM3PicWave: c = CLDPicWave.class; break;
        case CLDM3PicKonata: case CLDM3PicScream: case CLDM3PicAlarm: case CLDM3PicKonataOne: c = CLDPicKonata.class; break;
        case CLDM3PicFall: c = CLDPicFall.class; break;
        case CLDM3PicThanks: c = CLDPicThanks.class; break;
        case CLDM3PicFile: c = CLDPicFile.class; break;
    }
    CLDM3Picture *p = [[c alloc] initWithFrame:CGRectMake(0, 0, 360, 180)];
    p.kind = kind;
    [p read];
    [p build];
    return p;
}
- (CGFloat)height {
    switch (self.kind) {
        case CLDM3PicWho: return 186;
        case CLDM3PicBadges: return 172;
        case CLDM3PicNick: return 148;
        case CLDM3PicFont: return 138;
        case CLDM3PicPhone: return 263;
        case CLDM3PicStreak: case CLDM3PicScream: case CLDM3PicAlarm: return 183;
        case CLDM3PicKonataOne: return 400;
        case CLDM3PicNotices: return 197;
        case CLDM3PicChats: return 187;
        case CLDM3PicWave: return 161;
        case CLDM3PicKonata: return 180;
        case CLDM3PicFall: return 175;
        case CLDM3PicThanks: return 220;
        case CLDM3PicFile: return 188;
    }
    return 180;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.layer.cornerRadius = 24;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.clipsToBounds = YES;
    self.userInteractionEnabled = NO;
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitImage;
    _ground = [CAGradientLayer layer];
    [self.layer addSublayer:_ground];
    _cookies = [NSMutableArray array];
    for (int i = 0; i < 4; i++) { CAShapeLayer *c = [CAShapeLayer layer]; [_cookies addObject:c]; [self.layer addSublayer:c]; }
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
    [self turn:self.window != nil];
    [self live:self.window != nil];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width, H = self.bounds.size.height;
    BOOL thanks = self.kind == CLDM3PicThanks, light = CLDTheme.shared.menuLight;
    const CGRect at[4] = { { { -64, H - 129 }, { 182, 182 } }, { { W - 114, -64 }, { 163, 163 } }, { { 47, 20 }, { 39, 39 } }, { { W - 75, H - 49 }, { 38, 38 } } };
    const CGFloat day[4] = { 0.198, 0.242, 0.286, 0.33 }, night[4] = { 0.09, 0.11, 0.13, 0.15 };
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _ground.frame = self.bounds;
    _ground.colors = @[(id)Role(thanks ? CLDRoleHeroStart : CLDRolePreviewStart).CGColor, (id)Role(thanks ? CLDRoleHeroEnd : CLDRolePreviewEnd).CGColor];
    for (int i = 0; i < 4; i++) {
        _cookies[i].bounds = (CGRect){ CGPointZero, at[i].size };   // it carries a turn: placed by its middle
        _cookies[i].position = CGPointMake(CGRectGetMidX(at[i]), CGRectGetMidY(at[i]));
        _cookies[i].path = CLDCookiePath(at[i].size.width, 10).CGPath;
        _cookies[i].fillColor = [UIColor colorWithWhite:1 alpha:light ? day[i] : night[i]].CGColor;
    }
    [CATransaction commit];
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
// The four shapes of the ground turn as slowly as the sky's (3.6° a second) while the picture is on the screen.
- (void)turn:(BOOL)on {
    const CGFloat speed[4] = { 2.25, -3.15, 3.6, -3.6 };
    static CFTimeInterval born;   // one clock: a picture made anew goes on from where the last one stood
    if (!born) born = CACurrentMediaTime();
    for (int i = 0; i < 4; i++) {
        CALayer *c = _cookies[i];
        if (!on || CLDMenuCalm() || [CLDSettings.shared perfMode]) { [c removeAnimationForKey:@"cld.turn"]; continue; }
        if ([c animationForKey:@"cld.turn"]) continue;
        CABasicAnimation *t = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
        t.byValue = @(speed[i] > 0 ? M_PI * 2 : -M_PI * 2);
        t.duration = 360 / fabs(speed[i]);
        t.repeatCount = HUGE_VALF;
        t.removedOnCompletion = NO;
        t.beginTime = [c convertTime:born fromLayer:nil];
        if (@available(iOS 15.0, *)) t.preferredFrameRateRange = CAFrameRateRangeMake(30, 60, 60);
        [c addAnimation:t forKey:@"cld.turn"];
    }
}
- (void)live:(__unused BOOL)on {}
- (NSString *)saying { return CLDL(@"Предпросмотр"); }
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
    _name = Words(self, nil, small ? 21 : 22, small ? 760 : 780, Role(CLDRoleOnSurface), NSTextAlignmentCenter);
    _at = Words(self, nil, small ? 13.5 : 14, small ? 430 : 480, Role(CLDRoleOnContainer), NSTextAlignmentCenter);
}
- (void)place {
    BOOL small = self.kind == CLDM3PicBadges;
    CGFloat W = self.bounds.size.width, d = small ? 64 : 80;
    if (self.kind == CLDM3PicFont) {
        _art.picture = self.avatar;
        _art.frame = CGRectMake(0, 1, W, 62 + 24);
        _name.text = self.nick;
        _name.hidden = self.title != nil;
        _at.hidden = YES;
        Stand(_name, 16, 101, W - 32);
        [self seatTitle:101];
        return;
    }
    _art.picture = self.avatar;
    _art.frameID = self.frameID;
    _art.frame = CGRectMake(0, (small ? 22 : 23) - 12, W, d + 24);   // the drawing keeps 12 above and below the avatar
    _name.text = self.nick;
    _at.text = self.handle;
    _name.hidden = self.title != nil;
    Stand(_name, 16, small ? 112 : 129, W - 32);
    [self seatTitle:small ? 112 : 129];
    Stand(_at, 16, small ? 141 : 154, W - 32);
}
- (NSString *)saying { return [NSString stringWithFormat:@"%@, %@ %@", CLDL(@"Предпросмотр"), self.nick ?: @"", self.handle ?: @""]; }
@end

@implementation CLDPicNick {
    UILabel *_name;
}
- (void)build { _name = Words(self, nil, 29, 800, Role(CLDRoleOnSurface), NSTextAlignmentCenter); }
- (void)place {
    _name.text = self.nick;
    _name.hidden = self.title != nil;
    Stand(_name, 16, self.bounds.size.height / 2, self.bounds.size.width - 32);
    [self seatTitle:self.bounds.size.height / 2];
}
- (NSString *)saying { return [NSString stringWithFormat:@"%@, %@", CLDL(@"Предпросмотр"), self.nick ?: @""]; }
@end

#pragma mark - 15: the feed

@implementation CLDPicPhone {
    CLDPhoneArt *_phone;
    NSMutableArray<UIView *> *_glow;
    BOOL _ambient;
}
- (void)build {
    _glow = [NSMutableArray array];
    for (int i = 0; i < 6; i++) {
        UIView *g = [UIView new];
        g.layer.cornerRadius = 36;
        g.layer.cornerCurve = kCACornerCurveContinuous;
        g.backgroundColor = [CLDTheme colorFromHex:0x93B7FF];
        [self addSubview:g];
        [_glow addObject:g];
    }
    _phone = [CLDPhoneArt art];
    [self addSubview:_phone];
}
- (BOOL)read {
    BOOL a = [CLDSettings.shared boolForKey:@"video.ambient"], ch = a != _ambient;
    _ambient = a;
    return ch;
}
- (void)place {
    CGFloat W = self.bounds.size.width;
    CGRect p = CGRectMake((W - 114) / 2, 17, 114, 229);
    _phone.avatar = self.avatar;
    _phone.frame = CGRectMake(0, 7, W, 249);   // the drawing keeps 10 above and below the phone
    for (int i = 0; i < 6; i++) {
        _glow[i].frame = CGRectInset(p, -(26 - 5 * i), -(11 - 4 * i));
        _glow[i].alpha = _ambient ? 0.105 : 0;
    }
}
- (NSString *)saying { return CLDL(@"Как выглядит лента"); }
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

#pragma mark - 21: the notices

static NSString *const kHide[4] = { @"notices.hideLikes", @"notices.hideComments", @"notices.hideFollows", @"notices.hideMentions" };
@implementation CLDPicNotices {
    NSMutableArray<UIView *> *_rows;
    NSMutableArray<UIImageView *> *_marks;
    NSMutableArray<UILabel *> *_words;
    UILabel *_none;
    BOOL _hidden[4];
}
- (void)build {
    NSArray *g = @[@"heart.fill", @"bubble.left.and.bubble.right", @"person.fill.badge.plus", @"at"];
    NSArray *w = @[CLDL(@"Твоё видео понравилось"), CLDL(@"Новый комментарий"), CLDL(@"Новый подписчик"), CLDL(@"Тебя отметили")];
    _rows = [NSMutableArray array]; _marks = [NSMutableArray array]; _words = [NSMutableArray array];
    for (NSUInteger i = 0; i < 4; i++) {
        UIView *r = [UIView new];
        r.layer.cornerRadius = 18;
        r.layer.cornerCurve = kCACornerCurveContinuous;
        r.backgroundColor = Role(CLDRoleContainerHigh);
        [self addSubview:r];
        [_rows addObject:r];
        UIImageView *m = Pic(r, [UIImage cld_glyph:g[i] box:24]);
        m.tintColor = Role(CLDRolePrimary);
        [_marks addObject:m];
        [_words addObject:Words(r, w[i], 15, 600, Role(CLDRoleOnSurface), NSTextAlignmentLeft)];
    }
    _none = Words(self, CLDL(@"Уведомления скрыты"), 16, 600, Role(CLDRoleOnContainer), NSTextAlignmentCenter);
}
- (BOOL)read {
    BOOL ch = NO;
    for (int i = 0; i < 4; i++) { BOOL h = [CLDSettings.shared boolForKey:kHide[i]]; if (h != _hidden[i]) ch = YES; _hidden[i] = h; }
    return ch;
}
- (void)place {
    CGFloat W = self.bounds.size.width, H = self.bounds.size.height;
    NSInteger n = 0, at = 0;
    for (int i = 0; i < 4; i++) if (!_hidden[i]) n++;
    CGFloat h = MIN(55, floor((H - 24 - 4 * MAX(0, n - 1)) / MAX(1, n))), top = (H - (h * n + 4 * MAX(0, n - 1))) / 2;
    for (int i = 0; i < 4; i++) {
        UIView *r = _rows[i];
        CGFloat y = top + (h + 4) * at;
        r.frame = CGRectMake(12, MIN(y, H - h - 12), W - 24, h);   // a hidden one goes where it stood
        r.alpha = _hidden[i] ? 0 : 1;
        _marks[i].frame = CGRectMake(13, (h - 24) / 2, 24, 24);
        Stand(_words[i], 50, h / 2, W - 24 - 50 - 14);
        if (!_hidden[i]) at++;
    }
    Stand(_none, 16, H / 2, W - 32);
    _none.alpha = n ? 0 : 1;
}
- (NSString *)saying {
    NSMutableArray *s = [NSMutableArray arrayWithObject:CLDL(@"Предпросмотр")];
    for (int i = 0; i < 4; i++) if (!_hidden[i] && _words.count == 4) [s addObject:_words[i].text];
    return [s componentsJoinedByString:@", "];
}
@end

#pragma mark - 33: the inbox

@implementation CLDPicChats {
    UIView *_card[2], *_logo;
    UIImageView *_face[2], *_cloud;
    UILabel *_who[2], *_said[2], *_count;
    BOOL _new;
}
- (void)build {
    for (int i = 0; i < 2; i++) {
        _card[i] = [UIView new];
        _card[i].layer.cornerCurve = kCACornerCurveContinuous;
        [self addSubview:_card[i]];
        _who[i] = Words(_card[i], i ? nil : @"SkyTok", 16, 680, Role(CLDRoleOnSurface), NSTextAlignmentLeft);
        _said[i] = Words(_card[i], i ? CLDL(@"Печатает…") : CLDL(@"Вышло обновление"), 14, 440, i ? Role(CLDRolePrimary) : Role(CLDRoleOnSurfaceVariant), NSTextAlignmentLeft);
    }
    _logo = [UIView new];
    _logo.layer.cornerRadius = 25;
    _logo.backgroundColor = UIColor.blackColor;
    [_card[0] addSubview:_logo];
    _cloud = Pic(_logo, [UIImage cld_glyph:@"cloud.fill" box:32]);
    _cloud.tintColor = UIColor.whiteColor;
    _face[1] = Pic(_card[1], nil);
    _face[1].contentMode = UIViewContentModeScaleAspectFill;
    _face[1].layer.cornerRadius = 25;
    _face[1].clipsToBounds = YES;
    _count = Words(_card[0], @"1", 13, 650, Role(CLDRoleOnPrimary), NSTextAlignmentCenter);
    _count.backgroundColor = Role(CLDRolePrimary);
    _count.layer.cornerRadius = 12.5;
    _count.clipsToBounds = YES;
}
- (BOOL)read {
    id v = [CLDSettings.shared objectForKey:@"inbox.m3"];
    BOOL n = !v || [v boolValue], ch = n != _new;
    _new = n;
    return ch;
}
- (void)place {
    CGFloat W = self.bounds.size.width;
    // the Material inbox: every chat on a card of its own; TikTok's: a plain list
    for (int i = 0; i < 2; i++) {
        _card[i].frame = CGRectMake(12, 12 + 83 * i, W - 24, 79);
        _card[i].layer.cornerRadius = _new ? 20 : 0;
        _card[i].backgroundColor = _new ? Role(CLDRoleContainerHigh) : [Role(CLDRoleContainerHigh) colorWithAlphaComponent:0];
        CGFloat x = _new ? 75 : 67;
        Stand(_who[i], x, 29, W - 24 - x - 56);
        Stand(_said[i], x, 51, W - 24 - x - 56);
    }
    _logo.frame = CGRectMake(_new ? 13 : 5, 14, 50, 50);
    _cloud.frame = CGRectMake(9, 9, 32, 32);
    _face[1].frame = _logo.frame;
    _face[1].image = self.avatar;
    _who[1].text = self.nick;
    _count.frame = CGRectMake(W - 24 - 21 - 25, 27, 25, 25);
}
@end

#pragma mark - 23: the diary

static const uint8_t kBar[36] = { 9, 27, 46, 15, 67, 88, 28, 75, 95, 34, 53, 61, 23, 17, 16, 23, 31, 73, 55, 40, 99, 71, 32, 83, 57, 16, 34, 15, 10, 39, 56, 13, 75, 91, 24, 77 };
@implementation CLDPicWave {
    NSMutableArray<UIView *> *_bars;
}
- (void)build {
    _bars = [NSMutableArray array];
    for (int i = 0; i < 36; i++) {
        UIView *b = [UIView new];
        b.layer.cornerRadius = 2.5;
        b.backgroundColor = Role(i < 23 ? CLDRoleOnContainer : CLDRoleAccent);
        [self addSubview:b];
        [_bars addObject:b];
    }
}
- (void)place {
    CGFloat x0 = (self.bounds.size.width - 36 * 8.9 + 3.9) / 2;
    for (int i = 0; i < 36; i++) _bars[i].frame = CGRectMake(x0 + 8.9 * i, 80 - kBar[i] / 2.0, 5, kBar[i]);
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
    CGFloat y = H - (self.kind == CLDM3PicKonataOne ? 55 : 28);
    [p moveToPoint:CGPointMake(0, y)];
    for (CGFloat x = 0; x < W; x += 28) {
        [p addQuadCurveToPoint:CGPointMake(x + 14, y) controlPoint:CGPointMake(x + 7, y - 4)];
        [p addQuadCurveToPoint:CGPointMake(x + 28, y) controlPoint:CGPointMake(x + 21, y + 4)];
    }
    _water.path = p.CGPath;
    _water.strokeColor = Role(CLDRoleWave).CGColor;
    if (self.kind == CLDM3PicKonataOne) { CGFloat d = MIN(320, W - 40); Seat(_them[0], CGRectMake((W - d) / 2, 351 - d, d, d)); return; }
    if (self.kind == CLDM3PicAlarm) { Seat(_them[0], CGRectMake(24, 14, W - 48, H - 28)); return; }
    if (_them.count == 1) { Seat(_them[0], CGRectMake((W - 114) / 2, H - 156, 114, 114)); return; }
    Seat(_them[0], CGRectMake(28, H - 91, 60, 60));
    Seat(_them[1], CGRectMake((W - 96) / 2, H - 126, 96, 96));
    Seat(_them[2], CGRectMake(W - 82, H - 152, 50, 50));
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
    _name = Words(self, nil, 27, 760, Role(CLDRoleOnSurface), NSTextAlignmentCenter);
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

#pragma mark - 32, 34

@implementation CLDPicThanks {
    UIView *_ring;
    UIImageView *_heart;
    UILabel *_big, *_small;
}
- (void)build {
    _ring = CLDCookieLine(102, 11, [UIColor colorWithWhite:1 alpha:0.84]);
    [self addSubview:_ring];
    _heart = Pic(self, [UIImage cld_glyph:@"heart.fill" box:60]);
    _big = Words(self, CLDL(@"Спасибо за поддержку!"), 23, 780, Role(CLDRoleOnSurface), NSTextAlignmentCenter);
    _small = Words(self, CLDL(@"Ты помогаешь развивать SkyTok"), 15, 450, Pair(0x163963, 0xFFFFFF), NSTextAlignmentCenter);
}
- (void)place {
    CGFloat W = self.bounds.size.width;
    _ring.center = CGPointMake(W / 2, 67);
    _heart.frame = CGRectMake((W - 60) / 2, 37, 60, 60);
    _heart.tintColor = Pair(0x164881, 0xFFFFFF);
    Stand(_big, 16, 146, W - 32);
    Stand(_small, 16, 179, W - 32);
}
- (NSString *)saying { return [NSString stringWithFormat:@"%@ %@", _big.text ?: @"", _small.text ?: @""]; }
@end

@implementation CLDPicFile {
    UIImageView *_mark;
    UILabel *_name;
}
- (void)build {
    _mark = Pic(self, [UIImage cld_glyph:@"curlybraces.square" box:86]);
    _name = Words(self, @"skytok-settings.json", 18, 650, Role(CLDRoleOnSurface), NSTextAlignmentCenter);
}
- (void)place {
    CGFloat W = self.bounds.size.width;
    _mark.frame = CGRectMake((W - 86) / 2, 26, 86, 86);
    _mark.tintColor = Role(CLDRoleOnContainer);
    Stand(_name, 16, 143, W - 32);
}
- (NSString *)saying { return _name.text ?: @""; }
@end

#pragma mark - 14: the ages

static const uint8_t kAge[20] = { 14, 19, 10, 18, 32, 44, 26, 53, 33, 36, 51, 41, 66, 44, 63, 77, 52, 74, 65, 88 };
@implementation CLDM3Ages {
    CGFloat _cut;      // the bars before it are out of the feed
    UILabel *_old, *_new;
}
- (instancetype)initWithFrame:(CGRect)f {
    if (!(self = [super initWithFrame:f])) return nil;
    self.backgroundColor = UIColor.clearColor;
    self.contentMode = UIViewContentModeRedraw;
    self.isAccessibilityElement = NO;
    _old = Words(self, CLDL(@"Старые"), 13, 450, Role(CLDRoleOnSurfaceVariant), NSTextAlignmentLeft);
    _new = Words(self, CLDL(@"Недавние"), 13, 450, Role(CLDRoleOnSurfaceVariant), NSTextAlignmentRight);
    return self;
}
static CGFloat CutFor(NSInteger h) {   // how many of the twenty bars are too old
    return h <= 0 ? 0 : h <= 6 ? 15 : h <= 12 ? 12 : h <= 24 ? 10 : h <= 48 ? 8 : h <= 72 ? 6 : h <= 120 ? 4 : 2;
}
- (void)setHours:(NSInteger)hours { [self setHours:hours animated:NO]; }
- (void)setHours:(NSInteger)hours animated:(BOOL)animated {
    _hours = hours;
    CGFloat from = _cut, to = CutFor(hours);
    if (!animated || !self.window || CLDMenuCalm()) { CLDMotionStop(self, @"cut"); _cut = to; [self setNeedsDisplay]; return; }
    __weak CLDM3Ages *ws = self;
    CLDMotionRun(self, @"cut", 0.42, ^(CGFloat x) {
        CLDM3Ages *me = ws;
        if (!me) return;
        me->_cut = from + (to - from) * CLDCurveValue(CLDCurveE, x);
        [me setNeedsDisplay];
    }, nil);
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width;
    Stand(_old, 17, 144, W / 2 - 17);
    Stand(_new, W / 2, 144, W / 2 - 17);
}
- (void)drawRect:(__unused CGRect)rect {
    CGFloat W = self.bounds.size.width;
    [Role(CLDRoleContainer) setFill];
    [[UIBezierPath bezierPathWithRoundedRect:self.bounds cornerRadius:24] fill];
    UIColor *kept = Role(CLDRolePrimary), *out = Pair(0xB3C9E5, 0x425678);
    CGFloat step = (W - 38 - 11 + 0.7) / 19;
    for (int i = 0; i < 20; i++) {
        [CLDBentoMix(out, kept, MAX(0, MIN(1, i + 1 - _cut))) setFill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(19 + step * i, 116 - kAge[i], 11, kAge[i]) cornerRadius:4] fill];
    }
    [Role(CLDRoleSecondaryText) setFill];
    UIRectFill(CGRectMake(17, 122, W - 34, 1));
}
@end

#pragma mark - 12: the kinds kept out of the feed

@implementation CLDM3Kinds {
    NSArray<NSString *> *_keys, *_glyphs;
    NSMutableArray<CLDM3Tile *> *_tiles;
    NSMutableArray<UILabel *> *_names;
    NSMutableArray<UIImageView *> *_marks;
    UILabel *_note;
}
- (instancetype)initWithKeys:(NSArray<NSString *> *)keys names:(NSArray<NSString *> *)names glyphs:(NSArray<NSString *> *)glyphs {
    if (!(self = [super initWithFrame:CGRectMake(0, 0, 360, 151)])) return nil;
    _keys = keys; _glyphs = glyphs;
    self.backgroundColor = Role(CLDRoleContainer);
    self.layer.cornerRadius = 24;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    _tiles = [NSMutableArray array]; _names = [NSMutableArray array]; _marks = [NSMutableArray array];
    const CGFloat c[4] = { 19, 19, 19, 19 };
    for (NSUInteger i = 0; i < keys.count; i++) {
        CLDM3Tile *t = [[CLDM3Tile alloc] initWithFill:Role(CLDRolePrimaryContainer) corners:c];
        t.align = NSTextAlignmentCenter;
        t.side = 4;
        t.foot = 14;
        [_names addObject:[t say:names[i] size:12 wght:670 ink:Role(CLDRoleOnContainer) lines:1]];
        UIImageView *m = [[UIImageView alloc] initWithImage:[UIImage cld_glyph:glyphs[i] box:32]];
        [t mark:m turn:0 where:^CGRect(CGSize s) { return CGRectMake((s.width - 32) / 2, 13, 32, 32); }];
        [_marks addObject:m];
        t.accessibilityTraits = UIAccessibilityTraitButton;
        __weak typeof(self) ws = self;
        NSString *key = keys[i];
        t.onTap = ^{
            BOOL on = ![CLDSettings.shared storedBoolForKey:key];
            [CLDSettings.shared setBoolFromTouch:on forKey:key];
            [ws paint:YES];
            if (ws.onChange) ws.onChange(key, on);
        };
        [self addSubview:t];
        [_tiles addObject:t];
    }
    _note = [UILabel new];
    _note.text = CLDL(@"Выделенные категории скрыты из ленты");
    _note.font = [CLDTheme.shared m3FontOfSize:13 wght:420];
    _note.textColor = Role(CLDRoleOnSurfaceVariant);
    _note.textAlignment = NSTextAlignmentCenter;
    _note.numberOfLines = 0;
    [self addSubview:_note];
    [self paint:NO];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(changed:) name:CLDSettingsDidChangeNotification object:nil];
    return self;
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (void)changed:(__unused NSNotification *)n {
    __weak typeof(self) ws = self;
    dispatch_async(dispatch_get_main_queue(), ^{ [ws paint:YES]; });
}
- (void)paint:(BOOL)animated {
    void (^b)(void) = ^{
        for (NSUInteger i = 0; i < self->_keys.count; i++) {
            BOOL on = [CLDSettings.shared storedBoolForKey:self->_keys[i]];
            self->_tiles[i].fill = Role(on ? CLDRoleSelection : CLDRolePrimaryContainer);
            self->_names[i].textColor = Role(on ? CLDRoleSelectionInk : CLDRoleOnContainer);
            self->_marks[i].tintColor = Role(on ? CLDRoleSelectionInk : CLDRolePrimary);
            self->_tiles[i].accessibilityValue = on ? CLDL(@"скрыто") : CLDL(@"видно");
        }
    };
    if (animated) Move(self, YES, b); else b();
}
- (CGFloat)noteHeight:(CGFloat)w { return ceil([_note sizeThatFits:CGSizeMake(w, CGFLOAT_MAX)].height); }
- (CGFloat)height { return MAX(151, 116 + [self noteHeight:UIScreen.mainScreen.bounds.size.width - 30 - 32] + 17); }
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width, n = MAX(1, _tiles.count), w = (W - 24 - 5 * (n - 1)) / n;
    BOOL rtl = self.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
    for (NSUInteger i = 0; i < _tiles.count; i++) _tiles[i].frame = CGRectMake(12 + (w + 5) * (rtl ? n - 1 - i : i), 12, w, 88);
    _note.frame = CGRectMake(16, 116, W - 32, [self noteHeight:W - 32]);
}
@end

#pragma mark - the page's button

UIControl *CLDM3Button(NSString *text, BOOL primary, void (^tap)(void)) {
    const CGFloat c[4] = { 25, 25, 25, 25 };
    CLDM3Tile *t = [[CLDM3Tile alloc] initWithFill:Role(primary ? CLDRolePrimary : CLDRoleControlFill) corners:c];
    UIColor *ink = Role(primary ? CLDRoleOnPrimary : CLDRolePrimary);
    UILabel *l = [t say:text size:15.5 wght:670 ink:ink lines:1];
    CGFloat h = MAX(50, ceil(l.font.lineHeight) + 26);
    t.align = NSTextAlignmentCenter;
    t.side = 16;
    t.foot = (h - ceil(l.font.lineHeight)) / 2;
    t.waveInk = ink;
    t.onTap = tap;
    [t.heightAnchor constraintEqualToConstant:h].active = YES;
    return t;
}
