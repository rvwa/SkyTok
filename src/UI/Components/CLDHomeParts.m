// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDTouch.h"
#import "CLDGlyph.h"
#import "CLDHomeParts.h"
#import "CLDM3Home.h"
#import <objc/message.h>
#import "CLDTheme.h"
#import "CLDShapes.h"
#import "CLDRowView.h"
#import "CLDLoc.h"
#import "CLDGlassPlate.h"
#import "CLDVersion.h"
#import "CLDSettings.h"
#import "CLDDotFont.h"
#import "CLDM3Motion.h"

void CLDNickLeavePlain(UILabel *l);   // CLDBadgeHook.x: a name of the menu's own, never matched to an account

// 21.12 («Небо 02», photo 8 / PNG 07): Liquid Glass puts a plate of the menu's own glass under a view — its live blur
// (CABackdropLayer: the same with «Понижение прозрачности» on, by the owner's word), a tint, a top-left light and the
// soft rim. `dark`: the dense blue-graphite of the header's capsules; else the milky light of the tiles.
UIView *CLDGlassUnderView(UIView *v, CGFloat radius, BOOL dark, UIColor *tone, CGFloat toneMix) {
    if (CLDTheme.shared.design != CLDDesignGlass || !v) return nil;
    CLDGlassPlate *p = nil;
    for (UIView *s in v.subviews) if ([s isKindOfClass:CLDGlassPlate.class]) { p = (CLDGlassPlate *)s; break; }
    if (!p) {
        p = [[CLDGlassPlate alloc] initWithGroup:@"cld.menu.glass"];
        p.frame = v.bounds;
        p.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [v insertSubview:p atIndex:0];
    }
    v.backgroundColor = UIColor.clearColor;
    BOOL milky = !dark && CLDTheme.shared.glassLight;   // the tiles on the dark appearance: a smoky glass of their own
    p.lightUI = milky;
    p.tintAlpha = dark ? 0.68 : milky ? 0.46 : 0.30;
    UIColor *capsule = dark ? [CLDTheme glassPaint:CLDPaintCapsule light:CLDTheme.shared.glassLight] : nil;
    p.tone = tone ?: capsule ?: CLDTheme.shared.accentBright;
    p.toneMix = dark ? 0.85 : toneMix;
    p.rimOff = NO;
    p.matte = YES;
    p.sheen = YES;
    p.radius = radius;
    // 22.12 (the example, SkyTokGlass.swift): its header buttons are navy 0x303D59 at 0.91 on the glass, its tiles 0.78; with
    // the SwiftUI glass the shadow is the example's own, drawn by it
    p.ink = capsule;   // 23.12: that navy, in the accent's own hue
    p.depth = dark ? 0.91 : 0.78;
    p.coat = dark ? 0.66 : 0;
    p.glassShadow = YES;
    // 23.12 (Saved 336272 and the support chat: no cross and no magnifier in the header): a UIButton makes its picture's view
    // late and puts it under what is already there, so the glass lay over the picture. The plate is drawn first whatever the order.
    p.layer.zPosition = -1;
    v.layer.shadowColor = [CLDTheme colorFromHex:0x1A2440].CGColor;   // a short soft shadow, no glow
    v.layer.shadowOpacity = p.swiftGlass ? 0 : dark ? 0.18 : 0.10;
    v.layer.shadowRadius = 10;
    v.layer.shadowOffset = CGSizeMake(0, 4);
    return p;
}

static UIColor *CLDBlend(UIColor *a, UIColor *b, CGFloat t);
// 23.12 (336272: «coloured matte glass»; support chat, photo 3875: dark words on dark glass): a tile of its own colour is
// matte glass with a coat of that colour. Returned is what is seen: the coat over the page, which the words are chosen by.
static const CGFloat kGlassCoat = 0.62;
UIColor *CLDGlassCoatOf(UIView *v, CGFloat radius, UIColor *fill, CGFloat coat) {
    CLDGlassPlate *p = (CLDGlassPlate *)CLDGlassUnderView(v, radius, NO, fill, 1);
    p.ink = fill;
    p.coat = coat;
    return CLDBlend(CLDTheme.shared.bg, fill, coat);
}
static UIColor *CLDGlassCoat(UIView *v, CGFloat radius, UIColor *fill) { return CLDGlassCoatOf(v, radius, fill, kGlassCoat); }
UIColor *CLDGlassCardUnder(UIView *v, CGFloat radius) {
    return CLDGlassCoat(v, radius, [CLDTheme glassPaint:CLDPaintCard light:CLDTheme.shared.glassLight]);
}

static UIColor *CLDTurn(UIColor *c, CGFloat dh) {
    CGFloat h = 0, s = 0, b = 0, a = 1;
    if (![c getHue:&h saturation:&s brightness:&b alpha:&a]) return c;
    h = fmod(h + dh + 1, 1);
    return [UIColor colorWithHue:h saturation:s brightness:b alpha:a];
}
static UIColor *CLDBlend(UIColor *a, UIColor *b, CGFloat t) {
    CGFloat r1 = 0, g1 = 0, b1 = 0, a1 = 1, r2 = 0, g2 = 0, b2 = 0, a2 = 1;
    [a getRed:&r1 green:&g1 blue:&b1 alpha:&a1];
    [b getRed:&r2 green:&g2 blue:&b2 alpha:&a2];
    return [UIColor colorWithRed:r1 + (r2 - r1) * t green:g1 + (g2 - g1) * t blue:b1 + (b2 - b1) * t alpha:a1 + (a2 - a1) * t];
}

UIColor *CLDArtToneFill(CLDArtTone tone);
// 23.12 (owner: the lower plates «должны быть цветным стеклом также как и сверху»): the sections' tiles in the menu's glass
static UIColor *CLDArtGlassFill(CLDArtTone tone) {
    static const CLDGlassPaint paint[] = { [CLDArtToneDeep] = CLDPaintDeep, [CLDArtToneLight] = CLDPaintPale, [CLDArtToneAltDeep] = CLDPaintMid,
                                           [CLDArtToneAltLight] = CLDPaintPale, [CLDArtToneCard] = CLDPaintCard };
    return [CLDTheme glassPaint:paint[tone] light:CLDTheme.shared.glassLight];
}
UIColor *CLDArtToneFill(CLDArtTone tone) {
    CLDTheme *t = CLDTheme.shared;
    if (tone == CLDArtToneCard) return t.surface;
    if (t.design == CLDDesignMaterial && !t.themed) {
        // 21.12 («Небо 02», mockups 11 and 01): the brand start keeps the owner's sky blues; any other colour — a seed, a
        // preset, a custom accent — takes the reference's harmonics (md3Harmonic: turn, chroma, the tone on dark)
        if (t.sky) switch (tone) {
            case CLDArtToneDeep:     return [CLDTheme colorFromHex:0x2F5491];
            case CLDArtToneLight:    return [CLDTheme colorFromHex:0x9DC4F8];
            case CLDArtToneAltDeep:  return [CLDTheme colorFromHex:0x2A679A];
            case CLDArtToneAltLight: return [CLDTheme colorFromHex:0xA9DCF6];
            default: break;
        }
        switch (tone) {
            case CLDArtToneDeep:     return [CLDTheme harmonicTurn:-34 chroma:36 darkTone:44];   // the lock
            case CLDArtToneLight:    return [CLDTheme harmonicTurn:-8 chroma:36 darkTone:78];    // the profile
            case CLDArtToneAltDeep:  return [CLDTheme harmonicTurn:40 chroma:38 darkTone:48];    // the notifications
            case CLDArtToneAltLight: return [CLDTheme harmonicTurn:26 chroma:38 darkTone:84];    // the feed
            default: break;
        }
    }
    switch (tone) {
        case CLDArtToneDeep:     return t.accentPillBg;
        case CLDArtToneLight:    return t.menuAccent;
        case CLDArtToneAltDeep:  return CLDTurn(t.accentPillBg, 0.075);
        case CLDArtToneAltLight: return CLDTurn(t.menuAccent, 0.075);
        default:                 return t.surface;
    }
}
// 19.12, 2.1.168 (owner, Saved 332172): the words' colour comes from the tile's own fill (md3TileInk); 21.12: picked by
// WCAG contrast and kept at 4.5:1 or more (CLDTheme inkOn:)
UIColor *CLDArtToneInk(CLDArtTone tone) {
    CLDTheme *t = CLDTheme.shared;
    if (tone == CLDArtToneCard) return t.textPrimary;
    return [t inkOn:CLDArtToneFill(tone)];
}

#pragma mark - the wavy header

// A tile's picture told where the tile's switch is, to keep clear of it (2.1.164).
@protocol CLDKeepOutArt <NSObject>
- (void)setKeepOut:(CGRect)r;
@end

@implementation CLDHeroHeader {
    CGFloat _skyWide;
    CAGradientLayer *_ground;
    CAShapeLayer *_waveMask;
    CALayer *_shapes;
    UIButton *_close, *_search;
    UIControl *_pill;
    UIImageView *_face;
    CAShapeLayer *_faceMask;
    UILabel *_nick, *_status, *_name, *_ver;
    UIImageView *_logo;
    BOOL _built;
    CGFloat _skyTop, _skyBottom;
    CGFloat _pull;
    UIView *_ring;       // 23.12 (the design package): the cookie's outline round the cloud, left of «SkyTok»
    NSString *_version;
    CGFloat _extra, _extraFrom, _extraTo;
    CFTimeInterval _extraAt;
    CADisplayLink *_extraLink;
}
// 18.12 (owner, Saved 326531: «волны должны быть более мягкие и не такие частые, а частицы сверху — плавно подниматься вверх и
// шевелиться»; 330951: «частицы минималистичные, но прикольные»): a lower, twice as long wave that moves half as fast; the
// shapes are smaller and fewer, each rises through the sky, sways a little and fades at both ends.
static const CGFloat kWave = 4.5, kWaveLen = 72;

- (NSArray *)glassSky {
    BOOL light = CLDTheme.shared.glassLight;
    return @[(id)[CLDTheme glassPaint:CLDPaintSkyTop light:light].CGColor, (id)[CLDTheme glassPaint:CLDPaintSkyEnd light:light].CGColor];
}
- (instancetype)initWithNick:(NSString *)nick status:(NSString *)status version:(NSString *)version {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    CLDTheme *t = CLDTheme.shared;
    _version = [version copy];
    UIColor *sky = t.accentBright;   // the accent's light tone in both themes (the header is always the sky)
    _ground = [CAGradientLayer layer];
    // 22.12 (owner: «фон одного цвета, как в маргит»): the reference's hero is one solid tone of the accent, not a fade
    UIColor *heroTone = CLDBlend(CLDBlend(sky, UIColor.whiteColor, 0.18), CLDBlend(sky, t.accentPillBg, 0.42), 0.5);
    _ground.colors = @[(id)heroTone.CGColor, (id)heroTone.CGColor];
    if (t.design == CLDDesignGlass) _ground.colors = [self glassSky];
    _ground.startPoint = CGPointMake(0.5, 0);
    _ground.endPoint = CGPointMake(0.5, 1);
    _waveMask = [CAShapeLayer layer];
    _ground.mask = _waveMask;
    [self.layer addSublayer:_ground];
    _shapes = [CALayer layer];
    [_ground addSublayer:_shapes];

    UIColor *chip = [CLDBlend(t.bg, sky, 0.12) colorWithAlphaComponent:0.92];
    UIButton *(^round)(NSString *, NSString *) = ^UIButton *(NSString *sym, NSString *label) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        [b setImage:[UIImage cld_symbol:sym size:19 weight:UIImageSymbolWeightSemibold]
           forState:UIControlStateNormal];
        b.tintColor = UIColor.whiteColor;
        b.backgroundColor = chip;
        b.layer.cornerRadius = 24;
        b.accessibilityLabel = label;
        return b;
    };
    _close = round(@"xmark", CLDL(@"Закрыть"));
    _search = round(@"magnifyingglass", CLDL(@"Поиск"));
    [_close addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];
    [_search addTarget:self action:@selector(searchTapped) forControlEvents:UIControlEventTouchUpInside];
    _pill = [UIControl new];
    _pill.backgroundColor = chip;
    _pill.layer.cornerRadius = 26;
    [_pill addTarget:self action:@selector(accountTapped) forControlEvents:UIControlEventTouchUpInside];
    _face = [UIImageView new];
    _face.contentMode = UIViewContentModeScaleAspectFill;
    _face.backgroundColor = [UIColor colorWithWhite:1 alpha:0.18];
    _faceMask = [CAShapeLayer layer];
    _face.layer.mask = _faceMask;
    _nick = [UILabel new];
    CLDNickLeavePlain(_nick);   // 23.12 (owner: «тут двоятся значки»): the header draws the badges itself, the name hook drew them again
    _nick.text = nick.length ? nick : @"SkyTok";
    _nick.font = [t menuFontOfSize:16 weight:UIFontWeightBold];
    _nick.textColor = UIColor.whiteColor;
    _status = [UILabel new];
    _status.text = status;
    _status.font = [t menuFontOfSize:12.5 weight:UIFontWeightRegular];
    _status.textColor = [UIColor colorWithWhite:1 alpha:0.78];
    for (UIView *v in @[_face, _nick, _status]) { v.userInteractionEnabled = NO; [_pill addSubview:v]; }
    // photo 8: separate dark glass capsules over the sky, a deep tone of its hue
    CLDGlassUnderView(_close, 24, YES, nil, 0);
    CLDGlassUnderView(_search, 24, YES, nil, 0);
    CLDGlassUnderView(_pill, 26, YES, nil, 0);

    UIImage *cloud = [UIImage cld_symbol:@"cloud.fill" size:44 weight:UIImageSymbolWeightBold];
    _logo = [[UIImageView alloc] initWithImage:cloud];
    _logo.tintColor = UIColor.whiteColor;
    _logo.contentMode = UIViewContentModeScaleAspectFit;
    _logo.layer.shadowColor = [UIColor colorWithWhite:0 alpha:1].CGColor;
    _logo.layer.shadowOpacity = 0.12;
    _logo.layer.shadowRadius = 8;
    _name = [UILabel new];
    _name.text = @"SkyTok";
    _name.font = [t menuTitleOfSize:42 weight:UIFontWeightHeavy];
    _name.textColor = UIColor.whiteColor;
    _name.userInteractionEnabled = YES;
    [_name addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(logoTapped)]];
    _ver = [UILabel new];
    _ver.text = version;
    _ver.font = [t menuFontOfSize:13.5 weight:UIFontWeightSemibold];
    _ver.textColor = [UIColor colorWithWhite:1 alpha:0.92];
    _ver.textAlignment = NSTextAlignmentCenter;
    for (UIView *v in @[_close, _search, _pill, _logo, _name, _ver]) [self addSubview:v];
    self.clipsToBounds = NO;
    return self;
}
- (void)setAvatar:(UIImage *)avatar {
    _avatar = avatar;
    if (!avatar) return;
    [UIView transitionWithView:_face duration:0.3 options:UIViewAnimationOptionTransitionCrossDissolve animations:^{ self->_face.image = avatar; } completion:nil];
}
- (void)setBadges:(UIView *)badges {
    [_badges removeFromSuperview];
    _badges = badges;
    _status.hidden = badges != nil;
    if (badges) { badges.userInteractionEnabled = NO; [_pill addSubview:badges]; }
    [self setNeedsLayout];
}
- (void)closeTapped { [[UIImpactFeedbackGenerator new] impactOccurred]; if (self.onClose) self.onClose(); }
- (void)searchTapped { CLDHapticSelect(); if (self.onSearch) self.onSearch(); }
- (void)setSearchOpen:(BOOL)open {
    _searchOpen = open;
    if (self.slim) { [self barAlpha]; return; }   // Material 3: the search field stands where the bar was
    [_search setImage:[UIImage cld_symbol:open ? @"xmark" : @"magnifyingglass" size:19 weight:UIImageSymbolWeightSemibold]
             forState:UIControlStateNormal];
    _search.accessibilityLabel = open ? CLDL(@"Закрыть") : CLDL(@"Поиск");
}
- (void)barShown:(CGFloat)k { for (UIView *v in @[_close, _pill, _search]) v.alpha = k; }
- (void)barAlpha {
    [self barShown:_searchOpen ? 0 : 1];
    for (UIView *v in @[_close, _pill, _search]) v.accessibilityElementsHidden = _searchOpen;
}
- (void)logoTapped {
    // 19.12 (the reference's heading): every tap squashes the name a little and lets it go
    UIView *n = _name;
    [UIView animateWithDuration:0.09 animations:^{ n.transform = CGAffineTransformMakeScale(1.04, 0.82); } completion:^(__unused BOOL f) {
        [UIView animateWithDuration:0.16 animations:^{ n.transform = CGAffineTransformIdentity; }];
    }];
    if (self.onLogo) self.onLogo();
}
- (void)accountTapped { CLDHapticSelect(); if (self.onAccount) self.onAccount(); }

- (CGFloat)safeTop {
    UIWindow *w = self.window ?: UIApplication.sharedApplication.windows.firstObject;
    return w.safeAreaInsets.top;
}
// The header stands in the menu's list (16 pt in from the sides, 18 pt below its top): its colour reaches past both, up
// under the status bar and out to the screen's edges.
static const CGFloat kListTop = 18;
// 23.12 (the design package, frame 30): in Material 3 the top row is 46 pt high, white on the light sky and deep blue on the
// dark one; the cloud in its cookie stands left of the name, the links lie over the sky's foot. The other designs keep their 52.
- (BOOL)slim { return _rounded && CLDTheme.shared.design == CLDDesignMaterial; }
- (CGFloat)barHeight { return self.slim ? 46 : 52; }
- (CGFloat)side {
    CGFloat own = self.slim ? 15 : 16;
    return self.window ? CLDPageSide(self.window.bounds.size.width, own) : own;
}
- (CGSize)intrinsicContentSize {
    CGFloat lift = MAX(0, self.safeTop + 6 - kListTop);
    if (self.slim) return CGSizeMake(UIViewNoIntrinsicMetric, lift + kCLDHeroSlim);
    if (_rounded) return CGSizeMake(UIViewNoIntrinsicMetric, lift + self.barHeight + 16 + 44 + 2 + 19 + 18);
    return CGSizeMake(UIViewNoIntrinsicMetric, lift + 52 + 22 + 56 + 4 + 18 + 34 + kWave);
}
- (void)setRounded:(BOOL)r {
    _rounded = r;
    CLDTheme *t = CLDTheme.shared;
    // the reference: the word in the black weight at 37, -0.02 em, a faint shadow; «v<version>» 15.5 black under it
    _name.font = r ? [UIFont systemFontOfSize:37 weight:UIFontWeightBlack] : [t menuTitleOfSize:42 weight:UIFontWeightHeavy];
    _name.attributedText = r ? [[NSAttributedString alloc] initWithString:@"SkyTok" attributes:@{
        NSFontAttributeName: _name.font, NSForegroundColorAttributeName: UIColor.whiteColor, NSKernAttributeName: @(-0.74) }] : nil;
    if (!r) _name.text = @"SkyTok";
    _name.layer.shadowColor = UIColor.blackColor.CGColor;
    _name.layer.shadowOpacity = r ? 0.13 : 0;
    _name.layer.shadowRadius = 4;
    _name.layer.shadowOffset = CGSizeMake(0, 1);
    _ver.font = r ? [UIFont systemFontOfSize:15.5 weight:UIFontWeightBlack] : [t menuFontOfSize:13.5 weight:UIFontWeightSemibold];
    if (r) _ver.text = [@"v" stringByAppendingString:CLDVersionString()];
    _ver.textColor = [UIColor colorWithWhite:1 alpha:r ? 0.925 : 0.92];
    if (r) [self paintRoundedSky];
    if (self.slim) [self slimBar];
    [self invalidateIntrinsicContentSize];
    [self setNeedsLayout];
}
- (void)slimBar {
    CLDTheme *t = CLDTheme.shared;
    UIColor *deep = [t role:CLDRoleDeep], *icon = [t role:CLDRoleDeepIcon], *ink = [t role:CLDRoleHeroInk];
    [_close setImage:[UIImage cld_glyph:@"xmark" box:26] forState:UIControlStateNormal];
    [_search setImage:[UIImage cld_glyph:@"magnifyingglass" box:26] forState:UIControlStateNormal];
    for (UIButton *b in @[_close, _search]) { b.backgroundColor = deep; b.tintColor = icon; b.layer.cornerRadius = 23; }
    _pill.backgroundColor = deep;
    _pill.layer.cornerRadius = 23;
    _face.backgroundColor = [t role:CLDRoleSelection];
    _nick.font = [t m3FontOfSize:13.5 wght:600];
    _nick.textColor = [t role:CLDRoleOnSurface];
    _status.font = [t m3FontOfSize:10.5 wght:400];
    _status.textColor = [t packageLight:0x345278 dark:0xBCCBE6];
    _status.adjustsFontSizeToFitWidth = YES;
    _status.minimumScaleFactor = 0.8;
    UIFont *f = [t m3FontOfSize:34 wght:800];
    _name.attributedText = [[NSAttributedString alloc] initWithString:@"SkyTok" attributes:@{
        NSFontAttributeName: f, NSForegroundColorAttributeName: ink, NSKernAttributeName: @(-0.32) }];
    _name.layer.shadowOpacity = 0;
    _logo.image = [UIImage cld_glyph:@"cloud.fill" box:34];
    UIColor *mark = [t packageLight:0x143C70 dark:0xFFFFFF];
    _logo.tintColor = mark;
    _logo.layer.shadowOpacity = 0;
    [_ring removeFromSuperview];
    _ring = CLDCookieLine(49, 12, mark);
    [self insertSubview:_ring belowSubview:_logo];
    _ver.text = _version;
    _ver.font = [t m3FontOfSize:12.5 wght:600];
    _ver.textColor = ink;
    _ver.adjustsFontSizeToFitWidth = YES;
    _ver.minimumScaleFactor = 0.7;
    [self barAlpha];
}
- (void)setGroundBelow:(CGFloat)b { _groundBelow = b; [self setNeedsLayout]; }
- (CGFloat)extra { return _extra; }
- (void)setExtra:(CGFloat)extra animated:(BOOL)animated {
    extra = MAX(0, round(extra));
    if (!animated || !self.window || UIAccessibilityIsReduceMotionEnabled()) {
        [_extraLink invalidate]; _extraLink = nil;
        _extra = _extraTo = extra;
        [self setNeedsLayout];
        return;
    }
    if (fabs(extra - (_extraLink ? _extraTo : _extra)) < 0.5) return;
    _extraFrom = _extra; _extraTo = extra; _extraAt = CACurrentMediaTime();
    if (!_extraLink) {
        _extraLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(extraTick:)];
        [_extraLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    }
}
- (void)extraTick:(CADisplayLink *)l {
    CGFloat t = MIN(1, (CACurrentMediaTime() - _extraAt) / 0.45), e = 1 - pow(1 - t, 3);   // ease out (cubic), as the list's move
    _extra = _extraFrom + (_extraTo - _extraFrom) * e;
    if (t >= 1 || !self.window) { _extra = _extraTo; [_extraLink invalidate]; _extraLink = nil; }
    [self setNeedsLayout];
    [self layoutIfNeeded];
}
- (void)removeFromSuperview { [_extraLink invalidate]; _extraLink = nil; [super removeFromSuperview]; }
- (CGFloat)pull { return _pull; }
- (void)setPull:(CGFloat)pull {
    pull = _rounded ? MAX(0, round(pull * 2) / 2) : 0;
    if (fabs(pull - _pull) < 0.5) return;
    _pull = pull;
    // the content moves up by the pull (it stays where it was on screen while the list comes down), the sky grows by it
    CGRect b = self.bounds;
    b.origin.y = pull;
    self.bounds = b;
    [self setNeedsLayout];
    [self layoutIfNeeded];
}
// 21.12: the rounded sky's colour — the reference md3Harmonic(0, 46, 56) (dark 44 / 68); Liquid Glass — the calibrated photo
// (#7A91D5 at the top to #8A9FDE in the middle)
- (void)paintRoundedSky {
    CLDTheme *t = CLDTheme.shared;
    if (t.design == CLDDesignGlass) {
        _ground.colors = [self glassSky];   // 23.12: one hue for the sky, its shapes, the links and the tiles
        return;
    }
    _ground.colors = @[(id)[t role:CLDRoleHeroStart].CGColor, (id)[t role:CLDRoleHeroEnd].CGColor];
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self invalidateIntrinsicContentSize];
    if (self.window) [self startMotion];
}
- (UIBezierPath *)wavePathIn:(CGRect)r phase:(CGFloat)phase {
    UIBezierPath *p = [UIBezierPath bezierPath];
    CGFloat base = CGRectGetMaxY(r) - kWave;
    [p moveToPoint:CGPointMake(CGRectGetMinX(r), CGRectGetMinY(r))];
    [p addLineToPoint:CGPointMake(CGRectGetMaxX(r), CGRectGetMinY(r))];
    CGFloat x0 = CGRectGetMinX(r) - kWaveLen, x1 = CGRectGetMaxX(r) + kWaveLen;
    NSInteger n = (NSInteger)ceil((x1 - x0) / 4.0);
    for (NSInteger i = n; i >= 0; i--) {
        CGFloat x = x0 + i * 4.0;
        CGFloat y = base + kWave * sin((x + phase) / kWaveLen * 2 * M_PI);
        [p addLineToPoint:CGPointMake(MIN(MAX(x, CGRectGetMinX(r)), CGRectGetMaxX(r)), y)];
    }
    [p closePath];
    return p;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width, H = self.bounds.size.height;
    CGFloat lift = MAX(0, self.safeTop + 6 - kListTop);
    CGFloat below = _rounded ? _groundBelow : 0;
    CGFloat pull = _rounded ? _pull + _extra : 0, kListSide = self.side;
    CGRect ground = CGRectMake(-kListSide, -kListTop - 400, W + kListSide * 2, H + kListTop + 400 + below + pull);   // 400: the list's pull-down
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _ground.frame = ground;
    CGRect local = CGRectMake(0, 0, ground.size.width, ground.size.height);
    if (_rounded) {
        [_waveMask removeAnimationForKey:@"cld.wave"];
        UIBezierPath *sky = [UIBezierPath bezierPathWithRoundedRect:local byRoundingCorners:UIRectCornerBottomLeft | UIRectCornerBottomRight
                                                        cornerRadii:CGSizeMake(34, 34)];
        _waveMask.path = sky.CGPath;
    } else if (![_waveMask animationForKey:@"cld.wave"]) _waveMask.path = [self wavePathIn:local phase:0].CGPath;
    _waveMask.frame = local;
    _shapes.frame = local;
    if (self.slim && local.size.height > 1) _ground.startPoint = CGPointMake(0.5, 400 / local.size.height);   // the fade begins at the screen's top
    [CATransaction commit];
    CGFloat skyTop = self.slim ? 400 : kListTop + 400 - lift;
    if (_built && _rounded && fabs(_skyWide - local.size.width) > 0.5) {   // turned on its side: the shapes take their places anew
        _built = NO;
        for (CALayer *l in [_shapes.sublayers copy]) [l removeFromSuperlayer];
        __weak CLDHeroHeader *ws = self;
        dispatch_async(dispatch_get_main_queue(), ^{ if (ws.window) [ws startMotion]; });
    }
    _skyWide = local.size.width;
    if (!_built) { _built = YES; if (_rounded) [self blobsIn:local top:skyTop]; else [self scatterShapesIn:local top:skyTop]; }
    else if (_rounded) {   // 22.12: the shapes keep their places as fractions of the sky, which is taller while pulled
        CGFloat top = skyTop, h = local.size.height - top;
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        for (CALayer *l in _shapes.sublayers) {
            NSNumber *fy = [l valueForKey:@"cld.fy"];
            if (fy) l.position = CGPointMake(l.position.x, top + h * fy.doubleValue);
        }
        [CATransaction commit];
    }

    CGFloat y = lift;
    CGFloat bar = self.barHeight, nx = 56, bh = 16;
    if (self.slim) {   // 14 pt from the screen's edges: 1 out of the list's inset
        _close.frame = CGRectMake(-1, y, 46, 46);
        _search.frame = CGRectMake(W + 1 - 46, y, 46, 46);
        _pill.frame = CGRectMake(51, y, W - 51 * 2, 46);
        _face.frame = CGRectMake(5, 4, 38, 38);
        nx = 52; bh = 14;
    } else {
        _close.frame = CGRectMake(0, y + 2, 48, 48);
        _search.frame = CGRectMake(W - 48, y + 2, 48, 48);
        _pill.frame = CGRectMake(56, y, W - 112, 52);
        _face.frame = CGRectMake(5, 5, 42, 42);
    }
    _faceMask.path = self.slim ? [UIBezierPath bezierPathWithOvalInRect:_face.bounds].CGPath
                               : [CLDShapes sparkPathInRect:_face.bounds lobes:9 amplitude:0.06].CGPath;
    // the nick and the line under it (the badges, or how many there are) stand together in the middle, as tall as their font
    CGFloat room = _pill.bounds.size.width - nx - 10, nh = ceil(_nick.font.lineHeight);
    CGFloat sh = _badges ? bh : ceil(_status.font.lineHeight), under = sh ? 1 : 0;
    CGFloat ny = MAX(1, round((bar - nh - under - sh) / 2));
    _nick.frame = CGRectMake(nx, ny, room, nh);
    _status.hidden = _badges != nil;
    _status.frame = CGRectMake(nx, ny + nh + under, room, sh);
    if (_badges) {
        CGFloat bw = [_badges respondsToSelector:@selector(widthForHeight:maxWidth:)]
            ? ((CGFloat (*)(id, SEL, CGFloat, CGFloat))objc_msgSend)(_badges, @selector(widthForHeight:maxWidth:), bh, room) : room;
        _badges.frame = CGRectMake(nx, ny + nh + under, MIN(room, bw), bh);
    }
    if (self.slim) {   // the cookie 49 at 60 under the bar's top, the name 3 from it, the pair in the middle; the version at 113
        CGSize ns = [_name sizeThatFits:CGSizeMake(W, 60)];
        CGFloat x = round((W - 49 - 3 - ns.width) / 2);
        _ring.frame = CGRectMake(x, y + 60, 49, 49);
        _logo.hidden = NO;
        _logo.frame = CGRectMake(x + 7, y + 67, 34, 34);
        _name.frame = CGRectMake(x + 52, y + 86 - ceil(ns.height / 2), ns.width, ceil(ns.height));
        CGFloat vh = ceil(_ver.font.lineHeight);
        _ver.frame = CGRectMake(0, y + 122 - vh / 2, W, vh);
        return;
    }
    if (_rounded) {   // 21.12 (the reference brand: 16 under the bar, the word 37 black, the version 2 under it, 18 below)
        y += bar + 16;
        _logo.hidden = YES;
        CGSize ns = [_name sizeThatFits:CGSizeMake(W, 48)];
        _name.frame = CGRectMake((W - ns.width) / 2, y, ns.width, 44);
        y += 44 + 2;
        _ver.frame = CGRectMake(0, y, W, 19);
        return;
    }
    _logo.hidden = NO;
    y += 52 + 22;
    CGSize ns = [_name sizeThatFits:CGSizeMake(W, 56)];
    CGFloat lw = 58, gap = 8, total = lw + gap + ns.width, x = (W - total) / 2;
    _logo.frame = CGRectMake(x, y + 4, lw, 48);
    _name.frame = CGRectMake(x + lw + gap, y, ns.width, 56);
    y += 56 + 4;
    _ver.frame = CGRectMake(0, y, W, 18);
}
// 21.12 (the reference heroBlobs): two COOKIE9 and a BURST12 in a light mix of the sky (0.58 to white, 35 %), a dot in a softer
// one, at the reference's places and sizes (fractions of the sky's width and height); each drifts and turns slowly.
- (void)blobsIn:(CGRect)r top:(CGFloat)top {
    CGRect sky = CGRectMake(r.origin.x, top, r.size.width, CGRectGetMaxY(r) - top);
    CGFloat w = sky.size.width, h = sky.size.height, big = MIN(w, 560);   // 24.12: on a wide screen the shapes stay a phone's size
    UIColor *base = CLDTheme.shared.accentBright;
    UIColor *cloud = [CLDBlend(base, UIColor.whiteColor, 0.58) colorWithAlphaComponent:0.345];
    UIColor *soft = [CLDBlend(base, UIColor.whiteColor, 0.45) colorWithAlphaComponent:0.22];
    if (CLDTheme.shared.design == CLDDesignGlass)   // 23.12 (Saved 336993: grey-brown shapes on a blue sky): a lighter tone of the sky itself
        cloud = soft = [[CLDTheme glassPaint:CLDPaintShape light:CLDTheme.shared.glassLight] colorWithAlphaComponent:0.42];
    if (self.slim) {   // 23.12 (the package): white over the sky, twice as strong on the light one
        cloud = [[UIColor alloc] initWithWhite:1 alpha:CLDTheme.shared.menuLight ? 0.36 : 0.18];
        soft = [[UIColor alloc] initWithWhite:1 alpha:0.08];
    }
    struct { NSInteger lobes; CGFloat amp, fx, fy, fr; } B[] = {
        // 24.12 (owner: «мд3 формы сверху меню сделай более не резкими»): the lobes are as shallow as the reference's (its depth
        // 0.05 and 0.04 × 1.15, tips on the radius); they stood two and three times as deep
        { 9, 0.0526, 0.34, 0.23, 0.0713 }, { 9, 0.0526, 0.84, 0.44, 0.1188 }, { 12, 0.0482, 0.16, 0.72, 0.2003 },
    };
    for (int i = 0; i < 4; i++) {
        CAShapeLayer *l = [CAShapeLayer layer];
        CGFloat rad = big * (i < 3 ? B[i].fr : 0.036);
        CGRect box = CGRectMake(0, 0, rad * 2, rad * 2);
        l.bounds = box;
        l.path = i < 3 ? [CLDShapes sparkPathInRect:box lobes:B[i].lobes amplitude:B[i].amp].CGPath : [UIBezierPath bezierPathWithOvalInRect:box].CGPath;
        l.fillColor = (i < 3 ? cloud : soft).CGColor;
        l.position = i < 3 ? CGPointMake(sky.origin.x + w * B[i].fx, top + h * B[i].fy) : CGPointMake(sky.origin.x + w * 0.59, top + h * 0.66);
        [l setValue:@(i < 3 ? B[i].fy : 0.66) forKey:@"cld.fy"];
        [_shapes addSublayer:l];
    }
    if (_waveMask) [_waveMask removeAnimationForKey:@"cld.wave"];
}
// Pale shapes (the Material 3 Expressive set) scattered over the sky, drifting slowly.
- (void)scatterShapesIn:(CGRect)r top:(CGFloat)top {
    __block uint32_t seed = 7;
    CGFloat (^rnd)(void) = ^CGFloat { seed = seed * 1103515245u + 12345u; return ((seed >> 8) & 0xFFFF) / 65535.0; };
    _skyTop = top; _skyBottom = CGRectGetMaxY(r) - kWave * 2;
    for (int i = 0; i < 9; i++) {
        CGFloat s = 9 + rnd() * 16;
        CGFloat x = r.origin.x + rnd() * r.size.width, y = top + rnd() * (r.size.height - top - 10);
        CAShapeLayer *l = [CAShapeLayer layer];
        CGRect box = CGRectMake(0, 0, s, s);
        NSInteger kind = i % 3;
        l.path = kind == 0 ? [UIBezierPath bezierPathWithRoundedRect:box cornerRadius:s * 0.3].CGPath
               : kind == 1 ? [CLDShapes sparkPathInRect:box lobes:8 amplitude:0.09].CGPath
                           : [UIBezierPath bezierPathWithOvalInRect:box].CGPath;
        l.fillColor = [UIColor colorWithWhite:1 alpha:0.10 + rnd() * 0.10].CGColor;
        l.bounds = box;
        l.position = CGPointMake(x, y);
        l.transform = CATransform3DMakeRotation(rnd() * M_PI, 0, 0, 1);
        [_shapes addSublayer:l];
    }
}
- (void)startMotion {
    if (_rounded) {   // the reference: sin drift of 5 pt and a slow turn (8, -7, 5 «phase» per 2.2 s)
        if (CLDMenuCalm()) return;
        if (_shapes.sublayers.count == 0 || [_shapes.sublayers.firstObject animationForKey:@"cld.drift"]) {
            if (_shapes.sublayers.count == 0) dispatch_async(dispatch_get_main_queue(), ^{ if (self.window) [self startMotion]; });
            return;
        }
        const CGFloat fx[] = { 0.4, -0.5, 0.6, -0.3 }, fy[] = { -0.3, 0.3, -0.3, 0.4 }, spin[] = { 8, -7, 5, 0 };
        NSInteger i = 0;
        // 23.12 (owner: «мд3 формы не крутятся плавно»): the list is built anew at every change, and each new header began its
        // shapes from zero (a jump at every switch); after the background they stood still. One clock for all headers now, the
        // animations outlive the background, and the screen is asked for full rate (left alone, so slow a turn is drawn seldom).
        static CFTimeInterval born;
        if (!born) born = CACurrentMediaTime();
        void (^run)(CALayer *, CAAnimation *, NSString *) = ^(CALayer *l, CAAnimation *a, NSString *key) {
            a.beginTime = [l convertTime:born fromLayer:nil];
            a.removedOnCompletion = NO;
            if (@available(iOS 15.0, *)) a.preferredFrameRateRange = [CLDSettings.shared perfMode] ? CAFrameRateRangeMake(20, 30, 30) : CAFrameRateRangeMake(60, 120, 60);
            [l addAnimation:a forKey:key];
        };
        for (CALayer *l in _shapes.sublayers) {
            // 22.12: added to the place rather than around it, so a pull that moves the shape keeps the drift
            CAKeyframeAnimation *d = [CAKeyframeAnimation animationWithKeyPath:@"position"];
            NSMutableArray *pts = [NSMutableArray array];
            for (int k = 0; k <= 24; k++) {
                CGFloat s = sin(k / 24.0 * 2 * M_PI) * 5;
                [pts addObject:[NSValue valueWithCGPoint:CGPointMake(s * fx[i], s * fy[i])]];
            }
            d.values = pts;
            d.additive = YES;
            d.duration = 2 * M_PI / 0.45;   // one turn of the reference's phase
            d.repeatCount = HUGE_VALF;
            d.calculationMode = kCAAnimationCubic;
            run(l, d, @"cld.drift");
            if (spin[i]) {
                CABasicAnimation *t = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
                t.byValue = @(spin[i] > 0 ? M_PI * 2 : -M_PI * 2);
                // the reference turns by phase × spin DEGREES (Expressive.shape: Math.toRadians(turn)), phase = 0.45 per second:
                // 3.6°/s for the first. 22.12 (owner: «формы мд3 сверху меню странно быстро крутятся») — it was read as radians, 57× faster.
                t.duration = 360.0 / (fabs(spin[i]) * 0.45);
                t.repeatCount = HUGE_VALF;
                run(l, t, @"cld.spin");
            }
            i++;
        }
        return;
    }
    if ([_waveMask animationForKey:@"cld.wave"] || _waveMask.bounds.size.width < 1) {
        if (_waveMask.bounds.size.width < 1) dispatch_async(dispatch_get_main_queue(), ^{ if (self.window) [self startMotion]; });
        return;
    }
    CGRect local = _waveMask.bounds;
    CABasicAnimation *w = [CABasicAnimation animationWithKeyPath:@"path"];
    w.fromValue = (__bridge id)[self wavePathIn:local phase:0].CGPath;
    w.toValue = (__bridge id)[self wavePathIn:local phase:kWaveLen].CGPath;
    w.duration = 6.4;
    w.repeatCount = HUGE_VALF;
    [_waveMask addAnimation:w forKey:@"cld.wave"];
    NSInteger i = 0;
    CGFloat skyH = _skyBottom - _skyTop;
    for (CALayer *l in _shapes.sublayers) {
        CGFloat s = l.bounds.size.height, d = 11 + (i % 5) * 1.9, start = d * fmod(i * 0.37, 1.0);
        if (skyH > 40) {
            CABasicAnimation *rise = [CABasicAnimation animationWithKeyPath:@"position.y"];
            rise.fromValue = @(_skyBottom + s);
            rise.toValue = @(_skyTop - s);
            CAKeyframeAnimation *fade = [CAKeyframeAnimation animationWithKeyPath:@"opacity"];
            fade.values = @[@0, @1, @1, @0];
            fade.keyTimes = @[@0, @0.18, @0.78, @1];
            CAAnimationGroup *g = [CAAnimationGroup animation];
            g.animations = @[rise, fade];
            g.duration = d;
            g.repeatCount = HUGE_VALF;
            g.timeOffset = start;   // spread over the sky from the first frame
            [l addAnimation:g forKey:@"cld.rise"];
        }
        CAKeyframeAnimation *sway = [CAKeyframeAnimation animationWithKeyPath:@"position.x"];
        CGFloat x = l.position.x, a = 4 + (i % 3) * 2;
        sway.values = @[@(x), @(x + a), @(x), @(x - a), @(x)];
        sway.duration = 3.6 + (i % 4) * 0.7;
        sway.repeatCount = HUGE_VALF;
        sway.calculationMode = kCAAnimationCubic;
        [l addAnimation:sway forKey:@"cld.sway"];
        CABasicAnimation *spin = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
        spin.byValue = @(i % 2 ? M_PI * 2 : -M_PI * 2);
        spin.duration = 30 + i * 3;
        spin.repeatCount = HUGE_VALF;
        [l addAnimation:spin forKey:@"cld.spin"];
        i++;
    }
}
@end

#pragma mark - big tiles

// 22.12 (owner's photo: «Экспорт и им…», «Поддержать…»): a tile's name is never cut — it takes two lines and, if it still
// does not fit (a long word, a big name), steps down a point at a time; a word is never broken across lines.
static CGFloat CLDFitTileTitle(UILabel *l, CGFloat base, CGFloat w, CGFloat maxH) {
    if (w <= 0 || !l.text.length) return 0;
    l.numberOfLines = 2;
    l.adjustsFontSizeToFitWidth = NO;
    l.lineBreakMode = NSLineBreakByWordWrapping;
    UIFontWeight weight = UIFontWeightHeavy;
    CGFloat size = base > 0 ? base : 17, h = 0;
    for (; size >= 11; size -= 1) {
        l.font = [CLDTheme.shared menuTitleOfSize:size weight:weight];
        BOOL wordFits = YES;
        for (NSString *word in [l.text componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceCharacterSet])
            if (word.length && [word sizeWithAttributes:@{ NSFontAttributeName: l.font }].width > w) { wordFits = NO; break; }
        CGRect r = [l.text boundingRectWithSize:CGSizeMake(w, CGFLOAT_MAX) options:NSStringDrawingUsesLineFragmentOrigin
                                     attributes:@{ NSFontAttributeName: l.font } context:nil];
        h = ceil(r.size.height);
        if (wordFits && h <= MIN(maxH, ceil(l.font.lineHeight * 2) + 1)) break;
    }
    return MIN(h, ceil(l.font.lineHeight * 2) + 1);
}

@implementation CLDArtTile {
    CAShapeLayer *_cornerMask;
    CGFloat _corners[4];
    CLDArtTone _tone;
    UILabel *_title, *_sub;
    UIImageView *_glyph;
    CLDSealToggle *_switch;
    void (^_changed)(BOOL);
}
- (instancetype)initWithTitle:(NSString *)title subtitle:(NSString *)subtitle symbol:(NSString *)symbol tone:(CLDArtTone)tone {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _tone = tone;
    _titleSize = 18;
    self.layer.cornerRadius = 26;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.clipsToBounds = YES;
    self.accessibilityLabel = subtitle.length ? [NSString stringWithFormat:@"%@, %@", title, subtitle] : title;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    if (symbol.length) {
        UIImage *g = [UIImage cld_symbol:symbol size:96 weight:UIImageSymbolWeightRegular];
        _glyph = [[UIImageView alloc] initWithImage:g];
        _glyph.contentMode = UIViewContentModeScaleAspectFit;
        _glyph.userInteractionEnabled = NO;
        [self addSubview:_glyph];
    }
    _title = [UILabel new];
    _title.text = title;
    _title.numberOfLines = 2;
    _title.adjustsFontSizeToFitWidth = YES;
    _title.minimumScaleFactor = 0.7;
    _sub = [UILabel new];
    _sub.text = subtitle;
    _sub.numberOfLines = 2;
    for (UIView *v in @[_title, _sub]) { v.userInteractionEnabled = NO; [self addSubview:v]; }
    [self addTarget:self action:@selector(down) forControlEvents:UIControlEventTouchDown | UIControlEventTouchDragEnter];
    [self addTarget:self action:@selector(up) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel | UIControlEventTouchDragExit];
    [self addTarget:self action:@selector(fire) forControlEvents:UIControlEventTouchUpInside];
    [self paintOn:YES];
    return self;
}
- (void)setCornersTL:(CGFloat)tl tr:(CGFloat)tr br:(CGFloat)br bl:(CGFloat)bl {
    _corners[0] = tl; _corners[1] = tr; _corners[2] = br; _corners[3] = bl;
    if (!_cornerMask) { _cornerMask = [CAShapeLayer layer]; self.layer.mask = _cornerMask; }
    self.layer.cornerRadius = 0;
    [self setNeedsLayout];
}
static UIBezierPath *CLDCornersPath(CGRect b, const CGFloat c[4]) {
    CGFloat m = MIN(b.size.width, b.size.height) / 2;
    CGFloat tl = MIN(c[0], m), tr = MIN(c[1], m), br = MIN(c[2], m), bl = MIN(c[3], m);
    UIBezierPath *p = [UIBezierPath bezierPath];
    [p moveToPoint:CGPointMake(CGRectGetMinX(b) + tl, CGRectGetMinY(b))];
    [p addLineToPoint:CGPointMake(CGRectGetMaxX(b) - tr, CGRectGetMinY(b))];
    [p addArcWithCenter:CGPointMake(CGRectGetMaxX(b) - tr, CGRectGetMinY(b) + tr) radius:tr startAngle:-M_PI_2 endAngle:0 clockwise:YES];
    [p addLineToPoint:CGPointMake(CGRectGetMaxX(b), CGRectGetMaxY(b) - br)];
    [p addArcWithCenter:CGPointMake(CGRectGetMaxX(b) - br, CGRectGetMaxY(b) - br) radius:br startAngle:0 endAngle:M_PI_2 clockwise:YES];
    [p addLineToPoint:CGPointMake(CGRectGetMinX(b) + bl, CGRectGetMaxY(b))];
    [p addArcWithCenter:CGPointMake(CGRectGetMinX(b) + bl, CGRectGetMaxY(b) - bl) radius:bl startAngle:M_PI_2 endAngle:M_PI clockwise:YES];
    [p addLineToPoint:CGPointMake(CGRectGetMinX(b), CGRectGetMinY(b) + tl)];
    [p addArcWithCenter:CGPointMake(CGRectGetMinX(b) + tl, CGRectGetMinY(b) + tl) radius:tl startAngle:M_PI endAngle:M_PI * 1.5 clockwise:YES];
    [p closePath];
    return p;
}
- (void)setArt:(UIView *)art {
    [_art removeFromSuperview];
    _art = art;
    art.userInteractionEnabled = NO;
    if (art) { _glyph.hidden = YES; [self insertSubview:art atIndex:0]; }
    [self setNeedsLayout];
}
- (void)addSwitchOn:(BOOL)on changed:(void (^)(BOOL))changed {
    _changed = [changed copy];
    _switch = [CLDSealToggle new];
    [_switch setOn:on animated:NO];
    [_switch addTarget:self action:@selector(switched) forControlEvents:UIControlEventValueChanged];
    [self addSubview:_switch];
    [self paintOn:on];
    self.accessibilityValue = on ? CLDL(@"включено") : CLDL(@"выключено");
}
- (void)switched {
    BOOL on = _switch.isOn;
    CLDHapticSelect();
    [UIView animateWithDuration:0.32 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:^{ [self paintOn:on]; } completion:nil];
    [UIView animateWithDuration:0.6 delay:0 usingSpringWithDamping:0.55 initialSpringVelocity:0.8 options:UIViewAnimationOptionAllowUserInteraction animations:^{
        self->_glyph.transform = CGAffineTransformRotate(self->_glyph.transform, on ? 0.12 : -0.12);
        self->_art.transform = on ? CGAffineTransformIdentity : CGAffineTransformMakeScale(0.94, 0.94);
    } completion:nil];
    self.accessibilityValue = on ? CLDL(@"включено") : CLDL(@"выключено");
    if (_changed) _changed(on);
}
- (void)paintOn:(BOOL)on {
    CLDTheme *t = CLDTheme.shared;
    CLDArtTone tone = on ? _tone : CLDArtToneCard;
    UIColor *ink = CLDArtToneInk(tone);
    self.backgroundColor = CLDArtToneFill(tone);
    UIColor *sub = [ink colorWithAlphaComponent:0.78];
    BOOL glass = t.design == CLDDesignGlass;
    if (glass) {   // 23.12: matte coloured glass, as the switches above
        UIColor *seen = CLDGlassCoat(self, self.layer.cornerRadius, CLDArtGlassFill(tone));
        ink = [t inkOn:seen];
        sub = [CLDTheme readable:[ink colorWithAlphaComponent:0.84] on:seen min:4.5];
    }
    _title.textColor = ink;
    _sub.textColor = sub;
    _glyph.tintColor = [ink colorWithAlphaComponent:!glass && tone == CLDArtToneCard ? 0.10 : 0.22];
    _art.alpha = on ? 1 : 0.55;
    _title.font = [t menuTitleOfSize:_titleSize weight:UIFontWeightHeavy];
    _sub.font = [t menuFontOfSize:12.5 weight:UIFontWeightRegular];
    [self setNeedsLayout];   // 22.12: the name is fitted again (CLDFitTileTitle)
}
- (void)setTitleSize:(CGFloat)s { _titleSize = s; [self paintOn:_switch ? _switch.isOn : YES]; [self setNeedsLayout]; }
- (void)down {
    CLDHapticReady();
    [UIView animateWithDuration:0.18 delay:0 usingSpringWithDamping:0.9 initialSpringVelocity:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:^{ self.transform = CGAffineTransformMakeScale(0.965, 0.965); } completion:nil];
}
- (void)up {
    [UIView animateWithDuration:0.5 delay:0 usingSpringWithDamping:0.5 initialSpringVelocity:0.6 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:^{ self.transform = CGAffineTransformIdentity; } completion:nil];
}
- (void)fire {
    CLDHapticLight();
    if (self.onTap) { self.onTap(); return; }
    if (_switch) { [_switch setOn:!_switch.isOn animated:YES]; [self switched]; }
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width, H = self.bounds.size.height, pad = 14;
    BOOL right = _nameOnRight;
    // the picture: big, in the corner away from the name, cut by the tile's edge
    CGFloat g = MIN(H * 0.95, W * 0.7);
    if (_glyph) {
        CGAffineTransform keep = _glyph.transform;
        _glyph.transform = CGAffineTransformIdentity;
        _glyph.frame = right ? CGRectMake(-g * 0.12, H - g * 0.78, g, g) : CGRectMake(W - g * 0.88, H - g * 0.8, g, g);
        _glyph.transform = CGAffineTransformIsIdentity(keep) ? CGAffineTransformMakeRotation(right ? 0.16 : -0.16) : keep;
    }
    _art.frame = self.bounds;
    if (_cornerMask) {
        [CATransaction begin]; [CATransaction setDisableActions:YES];
        _cornerMask.frame = self.bounds;
        _cornerMask.path = CLDCornersPath(self.bounds, _corners).CGPath;
        [CATransaction commit];
    }
    if (_switch) _switch.frame = _switchOnLeft ? CGRectMake(pad, pad - 2, 52, 32) : CGRectMake(W - pad - 52, pad - 2, 52, 32);
    // 19.12, 2.1.164 (owner: «на быстрых функциях переключатель перекрывает текст, или же конату»): the words never run
    // under the switch — the subtitle drops to one line when two do not fit under it, and a title still reaching the
    // switch's row keeps to the other side of it; a picture of the tile is told where the switch is (keepOut).
    CGRect sw = _switch ? _switch.frame : CGRectNull;
    if ([_art respondsToSelector:@selector(setKeepOut:)]) [(id<CLDKeepOutArt>)_art setKeepOut:sw];
    CGFloat textW = W - pad * 2;
    _sub.numberOfLines = 2;
    CGFloat sh = _sub.text.length ? ceil([_sub sizeThatFits:CGSizeMake(textW, 34)].height) : 0;
    CGFloat th = CLDFitTileTitle(_title, _titleSize, textW, MAX(30, H - pad * 2 - sh - (_switch ? 40 : 0)));
    CGFloat gap = sh ? 2 : 0, top = _switch ? CGRectGetMaxY(sw) + 4 : pad;
    if (_switch && sh && th + gap + sh > H - pad - top) {
        _sub.numberOfLines = 1;
        sh = ceil(_sub.font.lineHeight);
    }
    CGFloat y = H - pad - sh - gap - th;
    CGRect tr = CGRectMake(pad, y, textW, th);
    if (_switch && CGRectIntersectsRect(tr, CGRectInset(sw, -4, -2))) {
        CGFloat narrow = textW - sw.size.width - 8;
        th = CLDFitTileTitle(_title, _titleSize, narrow, MAX(30, H - pad * 2 - sh));
        y = H - pad - sh - gap - th;
        tr = CGRectMake(_switchOnLeft ? pad + sw.size.width + 8 : pad, y, narrow, th);
    }
    if (!sh && !_switch && H < 90) {
        // 19.12 (the reference's wide tile, 78 pt): the name alone, in the middle of the height, 18 pt in; the picture keeps
        // the right-hand 110 pt
        CGFloat w = W - 18 - 110;
        th = CLDFitTileTitle(_title, _titleSize, w, H - 16);
        tr = CGRectMake(18, (H - th) / 2, w, th);
    }
    _title.textAlignment = _sub.textAlignment = right ? NSTextAlignmentRight : NSTextAlignmentLeft;
    _title.frame = tr;
    _sub.frame = CGRectMake(pad, y + th + gap, textW, sh);
}
@end

@implementation CLDHeaderLink {
    CAShapeLayer *_shape, *_mask;
    CGFloat _c[4];
    BOOL _wide;
    UIImageView *_mark;
    UILabel *_label;
    NSString *_url;
}
- (instancetype)initWithTitle:(NSString *)title symbol:(NSString *)symbol fill:(UIColor *)fill wide:(BOOL)wide
                      corners:(const CGFloat[4])corners url:(NSString *)url {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    memcpy(_c, corners, sizeof(_c));
    _wide = wide;
    _url = [url copy];
    CLDTheme *t = CLDTheme.shared;
    UIColor *ink = [t inkOn:fill];
    self.backgroundColor = fill;
    _mask = [CAShapeLayer layer];
    self.layer.mask = _mask;
    // 23.12: a denser coat: the banner ends halfway down the links, and a thin one was cut in two by its edge
    if (t.design == CLDDesignGlass) ink = [t inkOn:CLDGlassCoatOf(self, 24, fill, 0.86)];
    self.waveInk = ink;
    // 22.12 (the reference's headerLink): the picture is white, fading down
    UIImage *pic = nil;
    if (t.design == CLDDesignMaterial) {
        CGFloat r = 0, g = 0, bl = 0, a = 1;
        [fill getRed:&r green:&g blue:&bl alpha:&a];
        BOOL dark = 0.299 * r + 0.587 * g + 0.114 * bl <= 0.5;
        pic = [UIImage cld_glyph:symbol box:wide ? 72 : 54 top:[UIColor colorWithWhite:1 alpha:(dark ? 0xCC : 0xD8) / 255.0] bottom:[UIColor colorWithWhite:1 alpha:0x22 / 255.0]];
    }
    _mark = [[UIImageView alloc] initWithImage:pic ?: [UIImage cld_symbol:symbol size:wide ? 60 : 44 weight:UIImageSymbolWeightBold]];
    _mark.contentMode = UIViewContentModeScaleAspectFit;
    _mark.tintColor = [ink colorWithAlphaComponent:wide ? 0.42 : 0.55];
    if (wide) _mark.transform = CGAffineTransformMakeRotation(-6 * M_PI / 180);
    _label = [UILabel new];
    _label.text = title;
    _label.textColor = ink;
    _label.font = wide ? [UIFont systemFontOfSize:17.5 weight:UIFontWeightBlack] : [UIFont systemFontOfSize:12.5 weight:UIFontWeightBold];
    _label.lineBreakMode = NSLineBreakByTruncatingTail;
    _label.adjustsFontSizeToFitWidth = YES;
    _label.minimumScaleFactor = 0.8;
    _label.textAlignment = wide ? NSTextAlignmentLeft : NSTextAlignmentCenter;
    for (UIView *v in @[_mark, _label]) { v.userInteractionEnabled = NO; [self addSubview:v]; }
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = title;
    self.accessibilityTraits = UIAccessibilityTraitLink;
    [self addTarget:self action:@selector(open) forControlEvents:UIControlEventTouchUpInside];
    return self;
}
- (void)open {
    NSURL *u = _url.length ? [NSURL URLWithString:_url] : nil;
    if (!u) return;
    [UIApplication.sharedApplication openURL:u options:@{} completionHandler:^(BOOL ok) {
        if (ok) CLDHapticLight();   // haptics on a done action
    }];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width, H = self.bounds.size.height;
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    _mask.frame = self.bounds;
    _mask.path = CLDCornersPath(self.bounds, _c).CGPath;
    [CATransaction commit];
    if (_wide) {
        CGAffineTransform k = _mark.transform;
        _mark.transform = CGAffineTransformIdentity;
        _mark.frame = CGRectMake(W - 4 - 72, (H - 72) / 2, 72, 72);
        _mark.transform = k;
        // 22.12 (owner: «надпись «Канал» обрезается»): the name lies over the picture, as the reference's, not beside it
        _label.frame = CGRectMake(16, 0, MAX(20, W - 16 - 12), H);
    } else {
        _mark.frame = CGRectMake((W - 54) / 2, 6, 54, 54);
        CGFloat lh = ceil(_label.font.lineHeight);
        _label.frame = CGRectMake(4, H - 9 - lh, W - 8, lh);
    }
}
@end

@implementation CLDQuickChip {
    NSString *_key, *_symbol;
    UIImage *_picOn, *_picOff;
    UIImageView *_pic;
    UIButton *_gear;
    CLDSealToggle *_switch;
    UILabel *_name;
    void (^_onGear)(void);
}
- (instancetype)initWithTitle:(NSString *)title symbol:(NSString *)symbol key:(NSString *)key gear:(void (^)(void))gear {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _key = [key copy];
    _symbol = [symbol copy];
    _onGear = [gear copy];
    self.layer.cornerRadius = 24;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.clipsToBounds = YES;
    _pic = [[UIImageView alloc] initWithImage:[UIImage cld_symbol:symbol size:70 weight:UIImageSymbolWeightBold]];
    _pic.contentMode = UIViewContentModeScaleAspectFit;
    _pic.userInteractionEnabled = NO;
    [self addSubview:_pic];
    if (gear) {
        _gear = [UIButton buttonWithType:UIButtonTypeSystem];
        [_gear setImage:[UIImage cld_symbol:@"gearshape.fill" size:13 weight:UIImageSymbolWeightBold]
               forState:UIControlStateNormal];
        _gear.layer.cornerRadius = 10;
        _gear.layer.cornerCurve = kCACornerCurveContinuous;
        _gear.accessibilityLabel = CLDL(@"Настроить");
        [_gear addTarget:self action:@selector(gearTapped) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_gear];
    }
    _switch = [CLDSealToggle new];
    [_switch setOn:[CLDSettings.shared boolForKey:key] animated:NO];
    [_switch addTarget:self action:@selector(switched) forControlEvents:UIControlEventValueChanged];
    [self addSubview:_switch];
    _name = [UILabel new];
    _name.text = title;
    _name.font = [CLDTheme.shared menuFontOfSize:13.5 weight:UIFontWeightBold];
    _name.lineBreakMode = NSLineBreakByTruncatingTail;
    _name.adjustsFontSizeToFitWidth = YES;
    _name.minimumScaleFactor = 0.75;
    _name.userInteractionEnabled = NO;
    [self addSubview:_name];
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = title;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    [self addTarget:self action:@selector(flip) forControlEvents:UIControlEventTouchUpInside];
    [self paint];
    return self;
}
- (void)gearTapped { if (_onGear) _onGear(); }
- (void)flip { [_switch setOn:!_switch.isOn animated:YES]; [self switched]; }
- (void)switched {
    [CLDSettings.shared setBoolFromTouch:_switch.isOn forKey:_key];
    CLDHapticSelect();   // the change is done
    [UIView animateWithDuration:0.22 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:^{ [self paint]; } completion:nil];
}
- (void)paint {
    CLDTheme *t = CLDTheme.shared;
    BOOL on = _switch.isOn, glass = t.design == CLDDesignGlass;
    // 23.12 (336272): the glass home's quick tiles are matte glass too, on the dark page in its own navy and periwinkle
    UIColor *active = glass ? [CLDTheme glassPaint:CLDPaintOn light:t.glassLight] : [CLDTheme harmonicTurn:0 chroma:42 darkTone:83];
    UIColor *idle = glass ? [CLDTheme glassPaint:CLDPaintOff light:t.glassLight] : (t.surface ?: UIColor.secondarySystemBackgroundColor);
    UIColor *fill = on ? active : idle;
    UIColor *ink = on ? [t inkOn:active] : t.textPrimary;
    self.backgroundColor = fill;
    if (glass) {
        fill = CLDGlassCoat(self, self.layer.cornerRadius, fill);
        ink = [t inkOn:fill];
    }
    if (t.design == CLDDesignMaterial) {   // 22.12: the picture fades down (0x4A → 0x0A on, 0x3A → 0x06 off)
        UIImage *(^make)(int, int) = ^UIImage *(int top, int bottom) {
            return [UIImage cld_glyph:self->_symbol box:84 top:[ink colorWithAlphaComponent:top / 255.0] bottom:[ink colorWithAlphaComponent:bottom / 255.0]];
        };
        if (on && !_picOn) _picOn = make(0x4A, 0x0A);
        if (!on && !_picOff) _picOff = make(0x3A, 0x06);
        UIImage *want = on ? _picOn : _picOff;
        if (want) _pic.image = want;
        [_switch setOnTrack:[t inkOn:active] knob:active];
    }
    self.waveInk = ink;
    _pic.tintColor = [ink colorWithAlphaComponent:on ? 0.22 : 0.15];
    _name.textColor = ink;
    _gear.backgroundColor = on ? ink : [ink colorWithAlphaComponent:0.09];
    _gear.tintColor = on ? fill : ink;
    self.accessibilityValue = on ? CLDL(@"включено") : CLDL(@"выключено");
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width, H = self.bounds.size.height;
    _pic.frame = CGRectMake(W - 84 + 4, H - 84 + 12, 84, 84);
    _gear.frame = CGRectMake(12, 12, 30, 30);
    CGSize sw = CLDTheme.shared.design == CLDDesignGlass ? CGSizeMake(63, 28) : CGSizeMake(52, 32);
    _switch.frame = CGRectMake(W - 12 - sw.width, 12, sw.width, sw.height);
    CGFloat lh = ceil(_name.font.lineHeight);
    _name.frame = CGRectMake(14, H - 12 - lh, W - 28, lh);
}
@end

@implementation CLDCornerBox {
    CAShapeLayer *_mask;
    CGFloat _c[4];
}
- (instancetype)initWithCorners:(const CGFloat[4])corners fill:(UIColor *)fill {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    memcpy(_c, corners, sizeof(_c));
    self.backgroundColor = fill;
    _mask = [CAShapeLayer layer];
    self.layer.mask = _mask;
    [self addTarget:self action:@selector(fire) forControlEvents:UIControlEventTouchUpInside];
    return self;
}
- (void)fire { if (self.onTap) { CLDHapticLight(); self.onTap(); } }
- (BOOL)beginTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event { return self.onTap ? [super beginTrackingWithTouch:touch withEvent:event] : NO; }
- (void)setHighlighted:(BOOL)h { [super setHighlighted:h && self.onTap != nil]; }
- (void)layoutSubviews {
    [super layoutSubviews];
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    _mask.frame = self.bounds;
    _mask.path = CLDCornersPath(self.bounds, _c).CGPath;
    [CATransaction commit];
}
@end

@implementation CLDNtTile {
    NSString *_key, *_titleText;
    BOOL _discRight, _big;
    UIView *_disc;
    UIImageView *_pic;
    UIImageView *_name;
    UILabel *_sub;
    CLDSealToggle *_switch;
}
- (instancetype)initWithTitle:(NSString *)title subtitle:(NSString *)subtitle symbol:(NSString *)symbol key:(NSString *)key
                    discRight:(BOOL)discRight big:(BOOL)big {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _key = [key copy];
    _titleText = [title copy];
    _discRight = discRight;
    _big = big;
    self.layer.cornerRadius = 22;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.clipsToBounds = YES;
    if (!big) {
        _disc = [UIView new];
        _disc.userInteractionEnabled = NO;
        [self addSubview:_disc];
    }
    _pic = [[UIImageView alloc] initWithImage:[UIImage cld_symbol:symbol size:big ? 80 : 30 weight:big ? UIImageSymbolWeightUltraLight : UIImageSymbolWeightSemibold]];
    _pic.contentMode = UIViewContentModeScaleAspectFit;
    _pic.userInteractionEnabled = NO;
    [self addSubview:_pic];
    _name = [UIImageView new];
    _name.contentMode = UIViewContentModeScaleAspectFit;
    _name.userInteractionEnabled = NO;
    [self addSubview:_name];
    _sub = [UILabel new];
    _sub.text = subtitle;
    _sub.font = [UIFont systemFontOfSize:10.5 weight:UIFontWeightRegular];
    _sub.numberOfLines = 1;
    _sub.adjustsFontSizeToFitWidth = YES;
    _sub.minimumScaleFactor = 0.8;
    _sub.textAlignment = discRight ? NSTextAlignmentLeft : NSTextAlignmentRight;
    _sub.userInteractionEnabled = NO;
    [self addSubview:_sub];
    if (key.length) {
        _switch = [CLDSealToggle new];
        [_switch setOn:[CLDSettings.shared boolForKey:key] animated:NO];
        [_switch addTarget:self action:@selector(switched) forControlEvents:UIControlEventValueChanged];
        [self addSubview:_switch];
    }
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = subtitle.length ? [NSString stringWithFormat:@"%@, %@", title, subtitle] : title;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    [self addTarget:self action:@selector(down) forControlEvents:UIControlEventTouchDown | UIControlEventTouchDragEnter];
    [self addTarget:self action:@selector(up) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel | UIControlEventTouchDragExit];
    [self addTarget:self action:@selector(fire) forControlEvents:UIControlEventTouchUpInside];
    [self paint];
    return self;
}
- (BOOL)lit { return _switch && _switch.isOn; }
- (void)paint {
    CLDTheme *t = CLDTheme.shared;
    BOOL lit = [self lit];
    UIColor *ink = lit ? t.bg : t.textPrimary, *fill = lit ? t.textPrimary : t.surface2;
    self.backgroundColor = fill;
    _disc.backgroundColor = ink;
    _pic.tintColor = _big ? [ink colorWithAlphaComponent:0.5] : fill;
    _name.image = CLDDotText(_titleText, _big ? 11 : 12, ink, YES);
    _sub.textColor = [ink colorWithAlphaComponent:0.7];
    if (_switch) { self.accessibilityValue = lit ? CLDL(@"включено") : CLDL(@"выключено"); _switch.ntInverted = lit; }
    [self setNeedsLayout];
}
- (void)switched {
    [CLDSettings.shared setBoolFromTouch:_switch.isOn forKey:_key];
    CLDHapticSelect();
    [UIView transitionWithView:self duration:0.18 options:UIViewAnimationOptionTransitionCrossDissolve | UIViewAnimationOptionAllowUserInteraction
                    animations:^{ [self paint]; } completion:nil];
}
- (void)down { [UIView animateWithDuration:0.08 animations:^{ self.transform = CGAffineTransformMakeScale(0.97, 0.97); }]; }
- (void)up { [UIView animateWithDuration:0.12 animations:^{ self.transform = CGAffineTransformIdentity; }]; }
- (void)fire {
    if (self.onTap) { self.onTap(); return; }
    if (_switch) { [_switch setOn:!_switch.isOn animated:YES]; [self switched]; }
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width, H = self.bounds.size.height, pad = 12;
    BOOL low = H < 80, left = _discRight;   // the name keeps away from the picture
    if (_big) {   // «Другое»: a large faint line picture in the top corner
        CGFloat ps = MIN(W, H) * 0.72;
        _pic.frame = CGRectMake(_discRight ? W - ps + 6 : -6, -6, ps, ps);
    } else if (low) {   // a low row: the disc runs out of the side, top and bottom
        CGFloat d = H * 1.6, cx = _discRight ? W - H * 0.55 : H * 0.55;
        _disc.frame = CGRectMake(cx - d / 2, H / 2 - d / 2, d, d);
        _disc.layer.cornerRadius = d / 2;
        _pic.frame = CGRectMake(cx - 19 + (_discRight ? -4 : 4), H / 2 - 19, 38, 38);
    }
    if (_switch) _switch.frame = _discRight ? CGRectMake(pad, pad, 52, 30) : CGRectMake(W - pad - 52, pad, 52, 30);
    CGFloat room = low && !_big ? H * 1.1 : 0;   // the disc's part of a low row
    CGFloat maxW = W - pad * 2 - room;
    CGSize ns = _name.image.size;
    CGFloat nw = MIN(ns.width, maxW), nh = ns.width > 0 ? ns.height * nw / ns.width : 0;
    CGFloat sh = _sub.text.length ? 13 : 0, gap = sh ? 3 : 0;
    CGFloat ny = low ? (H - nh - gap - sh) / 2 : H - pad - sh - gap - nh;
    CGFloat x0 = left ? pad : pad + room;   // the words' column
    _name.frame = CGRectMake(left ? x0 : x0 + maxW - nw, ny, nw, nh);
    _sub.textAlignment = left ? NSTextAlignmentLeft : NSTextAlignmentRight;
    _sub.frame = CGRectMake(x0, ny + nh + gap, maxW, sh);
    if (!_big && !low) {
        // a tall tile: the disc runs out of the top corner. 22.12 (owner, photo 335706: the circles lay over «УДАЛЁННЫЕ
        // СООБЩЕНИЯ» and «АВТО ОГОНЁК»): its foot stays 6 pt above the name — the disc goes further up rather than down.
        CGFloat d = MIN(H * 0.86, 100), cx = _discRight ? W - d * 0.36 : d * 0.36;
        CGFloat cy = MIN(d * 0.32, ny - 6 - d / 2);
        _disc.frame = CGRectMake(cx - d / 2, cy - d / 2, d, d);
        _disc.layer.cornerRadius = d / 2;
        CGFloat ps = 40, py = MAX(pad - 2, cy - ps / 2 + 6);
        _pic.frame = CGRectMake(cx - ps / 2 + (_discRight ? 4 : -4), py, ps, ps);
    }
}
@end

static UIButton *CLDNtRound(NSString *sym, CGFloat side, UIColor *fill, UIColor *ink, NSString *label) {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setImage:[UIImage cld_symbol:sym size:side * 0.42 weight:UIImageSymbolWeightSemibold]
       forState:UIControlStateNormal];
    b.tintColor = ink;
    b.backgroundColor = fill;
    b.layer.cornerRadius = side / 2;
    b.accessibilityLabel = label;
    b.translatesAutoresizingMaskIntoConstraints = NO;
    [b.widthAnchor constraintEqualToConstant:side].active = YES;
    [b.heightAnchor constraintEqualToConstant:side].active = YES;
    return b;
}

@implementation CLDNtBrand {
    UILabel *_small, *_style;
    UIImageView *_logo, *_cloud;
    UIView *_disc;
    CAShapeLayer *_halftone;
    NSArray<UIButton *> *_links;
    UIControl *_cloudHit;
}
- (instancetype)initWithVersion:(NSString *)version {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    CLDTheme *t = CLDTheme.shared;
    self.backgroundColor = [t.bg colorWithAlphaComponent:1];   // the card is the page colour, edged by the halftone and the disc
    self.layer.borderWidth = 1;
    self.layer.borderColor = [t.textPrimary colorWithAlphaComponent:0.10].CGColor;
    self.layer.cornerRadius = 24;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.clipsToBounds = YES;
    _halftone = [CAShapeLayer layer];
    _halftone.fillColor = [t.textPrimary colorWithAlphaComponent:0.20].CGColor;
    [self.layer addSublayer:_halftone];
    _disc = [UIView new];
    _disc.backgroundColor = t.textPrimary;
    _disc.userInteractionEnabled = NO;
    [self addSubview:_disc];
    _cloud = [[UIImageView alloc] initWithImage:[UIImage cld_symbol:@"cloud.fill" size:62 weight:UIImageSymbolWeightRegular]];
    _cloud.tintColor = t.bg;
    _cloud.contentMode = UIViewContentModeScaleAspectFit;
    [self addSubview:_cloud];
    _cloudHit = [UIControl new];
    [_cloudHit addTarget:self action:@selector(cloudTapped) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:_cloudHit];
    _small = [UILabel new];
    _small.text = version;
    _small.font = [UIFont fontWithName:@"Georgia" size:10] ?: [UIFont systemFontOfSize:10];
    _small.textColor = t.textMuted;
    [self addSubview:_small];
    _logo = [[UIImageView alloc] initWithImage:CLDDotText(@"SKYTOK", 34, t.textPrimary, NO)];
    _logo.contentMode = UIViewContentModeScaleAspectFit;
    _logo.isAccessibilityElement = YES;
    _logo.accessibilityLabel = @"SkyTok";
    _logo.accessibilityTraits = UIAccessibilityTraitHeader;
    [self addSubview:_logo];
    _style = [UILabel new];
    _style.text = @"Nothing Style";
    _style.font = [UIFont fontWithName:@"Georgia" size:17] ?: [UIFont systemFontOfSize:17];
    _style.textColor = t.textPrimary;
    [self addSubview:_style];
    NSMutableArray *links = [NSMutableArray array];
    NSArray *syms = @[@"paperplane.fill", @"bubble.left.and.bubble.right.fill", @"arrow.triangle.branch"];
    NSArray *names = @[CLDL(@"Канал"), CLDL(@"Чат"), CLDL(@"Исходники")];
    for (NSUInteger i = 0; i < 3; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        [b setImage:[UIImage cld_symbol:syms[i] size:22 weight:UIImageSymbolWeightSemibold]
           forState:UIControlStateNormal];
        b.tintColor = t.textPrimary;
        b.backgroundColor = [t.textPrimary colorWithAlphaComponent:0.12];
        b.layer.cornerRadius = 14;
        b.layer.cornerCurve = kCACornerCurveContinuous;
        b.accessibilityLabel = names[i];
        b.tag = (NSInteger)i;
        [b addTarget:self action:@selector(linkTapped:) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:b];
        [links addObject:b];
    }
    _links = links;
    return self;
}
- (CGSize)intrinsicContentSize { return CGSizeMake(UIViewNoIntrinsicMetric, 188); }
- (void)linkTapped:(UIButton *)b { CLDHapticSelect(); if (self.onLink) self.onLink(b.tag); }
- (void)cloudTapped { if (self.onCloud) self.onCloud(); }
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width, H = self.bounds.size.height, pad = 14;
    CGFloat d = MIN(150, W * 0.44);
    _disc.frame = CGRectMake(W - d * 0.78, -d * 0.30, d, d);
    _disc.layer.cornerRadius = d / 2;
    _cloud.frame = CGRectMake(W - d * 0.78 + d * 0.16, -d * 0.30 + d * 0.30, d * 0.56, d * 0.56);
    _cloudHit.frame = CGRectMake(W - d * 0.78, 0, d * 0.78, d * 0.70);
    _small.frame = CGRectMake(pad, 12, W - d * 0.78 - pad * 2, 13);
    CGSize ls = _logo.image.size;
    CGFloat lw = MIN(ls.width, W - d * 0.78 - pad * 2 + 20), lh = ls.width > 0 ? ls.height * lw / ls.width : 0;
    _logo.frame = CGRectMake(pad, 28, lw, lh);
    _style.frame = CGRectMake(pad, CGRectGetMaxY(_logo.frame) + 2, W - pad * 2, 22);
    CGFloat side = 54;
    for (NSUInteger i = 0; i < _links.count; i++) _links[i].frame = CGRectMake(pad + i * (side + 6), H - pad - side, side, side);
    // the halftone: dots growing toward the bottom right corner
    UIBezierPath *p = [UIBezierPath bezierPath];
    CGFloat step = 9, x0 = W * 0.52, y0 = H * 0.42;
    for (CGFloat y = y0; y < H + step; y += step)
        for (CGFloat x = x0; x < W + step; x += step) {
            CGFloat k = MIN(1, MAX(0, ((x - x0) / (W - x0) + (y - y0) / (H - y0)) / 2));
            CGFloat r = step * 0.46 * k;
            if (r < 0.5) continue;
            CGFloat ox = ((NSInteger)((y - y0) / step)) % 2 ? step / 2 : 0;
            [p appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(x + ox - r, y - r, r * 2, r * 2)]];
        }
    _halftone.frame = self.bounds;
    _halftone.path = p.CGPath;
}
@end

@implementation CLDNtTopLine {
    UIButton *_back, *_search;
    UIControl *_capsule;
    UIImageView *_ava;
    UILabel *_nick, *_status;
}
- (instancetype)initWithNick:(NSString *)nick status:(NSString *)status {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    CLDTheme *t = CLDTheme.shared;
    _back = CLDNtRound(@"arrow.left", 52, t.surface2, t.textPrimary, CLDL(@"Закрыть"));
    [_back addTarget:self action:@selector(backTapped) forControlEvents:UIControlEventTouchUpInside];
    _search = CLDNtRound(@"magnifyingglass", 52, t.surface2, t.textPrimary, CLDL(@"Поиск"));
    [_search addTarget:self action:@selector(searchTapped) forControlEvents:UIControlEventTouchUpInside];
    _capsule = [UIControl new];
    _capsule.backgroundColor = t.surface2;
    _capsule.layer.cornerRadius = 26;
    _capsule.translatesAutoresizingMaskIntoConstraints = NO;
    [_capsule addTarget:self action:@selector(accountTapped) forControlEvents:UIControlEventTouchUpInside];
    _capsule.isAccessibilityElement = YES;
    _capsule.accessibilityLabel = status.length ? [NSString stringWithFormat:@"%@, %@", nick ?: @"", status] : nick;
    _capsule.accessibilityTraits = UIAccessibilityTraitButton;
    _ava = [UIImageView new];
    _ava.backgroundColor = [t.textPrimary colorWithAlphaComponent:0.15];
    _ava.layer.cornerRadius = 20;
    _ava.clipsToBounds = YES;
    _ava.contentMode = UIViewContentModeScaleAspectFill;
    _nick = [UILabel new];
    _nick.text = nick;
    _nick.font = [UIFont systemFontOfSize:15 weight:UIFontWeightBold];
    _nick.textColor = t.textPrimary;
    _status = [UILabel new];
    _status.text = status;
    _status.font = [UIFont systemFontOfSize:11 weight:UIFontWeightRegular];
    _status.textColor = t.textMuted;
    for (UIView *v in @[_ava, _nick, _status]) { v.userInteractionEnabled = NO; [_capsule addSubview:v]; }
    for (UIView *v in @[_back, _capsule, _search]) [self addSubview:v];
    return self;
}
- (void)setAvatar:(UIImage *)avatar { _avatar = avatar; _ava.image = avatar; }
- (CGSize)intrinsicContentSize { return CGSizeMake(UIViewNoIntrinsicMetric, 52); }
- (void)backTapped { if (self.onBack) self.onBack(); }
- (void)searchTapped { if (self.onSearch) self.onSearch(); }
- (void)accountTapped { CLDHapticSelect(); if (self.onAccount) self.onAccount(); }
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width;
    _back.frame = CGRectMake(0, 0, 52, 52);
    _search.frame = CGRectMake(W - 52, 0, 52, 52);
    CGFloat cx = 52 + 8, maxW = W - cx - 52 - 8;
    CGFloat textW = MAX([_nick sizeThatFits:CGSizeMake(maxW, 20)].width, [_status sizeThatFits:CGSizeMake(maxW, 14)].width);
    CGFloat cw = MIN(maxW, 6 + 40 + 10 + textW + 18);
    _capsule.frame = CGRectMake(cx, 0, cw, 52);
    _ava.frame = CGRectMake(6, 6, 40, 40);
    _nick.frame = CGRectMake(56, 8, cw - 56 - 14, 20);
    _status.frame = CGRectMake(56, 28, cw - 56 - 14, 14);
}
@end

