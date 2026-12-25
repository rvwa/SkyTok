// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// 2.1.22 (owner: «переделай окошки при нажатии на бейдж на такие же, как в маргиТ»; «бейджи одного цвета, а при нажатии
// окошко другого цвета»): the reference's dialog, drawn here. A card in the middle of the screen (up to 320 pt, 86 % of
// the width), the page's own surface, corners of 28, 24 pt inside; the title large at the start, the words under it
// muted, the picture big (96 pt) in its own colours, and one full-width button in the accent at the bottom. The screen
// dims to 60 %; a tap outside closes it. The card is neutral: only the picture carries the badge's colour, so the two
// never disagree.
#import "CLDM3Foot.h"
#import "CLDHostTheme.h"
#import "CLDTouch.h"
#import "CLDInfoCard.h"
#import "CLDTheme.h"
#import "CLDSurfaceView.h"
#import "CLDLoc.h"
#import "CLDSettings.h"
// 2.1.99 (owner: «вкладки при нажатии, например бейджи, как у эталона»): what is above is the reference's FROSTED dialog
// (its glass design). With the Material design the reference shows its M3 one: the picture (72) on top, the title 17 bold
// and the words 15 centred, a filled 40 pt button at the end, 16 / 16 / 16 / 12 inside, its «surface high» tone, the
// screen dimmed to 42 %. That one is used here with every design but Liquid Glass.

@interface CLDInfoCardView : UIView
@end
@implementation CLDInfoCardView {
    UIView *_dim, *_card;
    UIImageView *_picture;
    UILabel *_title, *_body, *_details;
    UIButton *_ok;
    BOOL _closing, _m3, _md;
    CLDM3Foot *_foot;
@public
    BOOL _bottom;   // 18.12: a sheet at the screen's foot (everything but the badges)
}
static UIColor *CLDOnAccent(UIColor *a) {
    CGFloat r = 0, g = 0, b = 0, al = 1;
    [a getRed:&r green:&g blue:&b alpha:&al];
    return (r * 299 + g * 587 + b * 114) / 1000 > 0.59 ? [UIColor colorWithRed:0x1C / 255.0 green:0x2C / 255.0 blue:0x24 / 255.0 alpha:1] : UIColor.whiteColor;
}
- (instancetype)initWithFrame:(CGRect)f icon:(UIImage *)icon tint:(UIColor *)tint title:(NSString *)title body:(NSString *)body details:(NSArray<NSString *> *)details {
    if ((self = [super initWithFrame:f])) {
        CLDTheme *t = CLDTheme.shared;
        BOOL dark = CLDThemeTextIsLight();
        _m3 = [CLDSettings.shared integerForKey:@"design.style"] != 1;
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _dim = [[UIView alloc] initWithFrame:self.bounds];
        _dim.autoresizingMask = self.autoresizingMask;
        _dim.backgroundColor = [UIColor colorWithWhite:0 alpha:_m3 ? 0.42 : 0.6];
        [_dim addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dismiss)]];
        [self addSubview:_dim];
        _card = [UIView new];
        _card.backgroundColor = dark ? [UIColor colorWithRed:0.17 green:0.16 blue:0.19 alpha:1] : [UIColor colorWithRed:0.97 green:0.96 blue:0.98 alpha:1];
        if (_m3) {   // M3 «surface high»: a grey of tone 19 / 91 with a breath of the accent's hue
            CGFloat h = 0, sat = 0, br = 0, al = 1;
            [t.menuAccent getHue:&h saturation:&sat brightness:&br alpha:&al];
            _card.backgroundColor = [UIColor colorWithHue:h saturation:MIN(sat, 1) * (dark ? 0.16 : 0.07) brightness:dark ? 0.2 : 0.93 alpha:1];
        }
        _card.layer.cornerRadius = 28;
        _card.layer.cornerCurve = kCACornerCurveContinuous;
        [self addSubview:_card];
        if (CLDGlassUnder(_card, 28)) _dim.backgroundColor = [UIColor colorWithWhite:0 alpha:0.22];   // 2.1.119
        _title = [UILabel new];
        _title.text = title;
        _title.font = [t menuTitleOfSize:24 weight:UIFontWeightRegular];
        // 2.1.131 (#баг из предложки 11.12, photo: «при сером оформлении и светлом режиме на телефоне текст, описывающий
        // бейдж, не видно»): the card picks its light or dark tone by CLDThemeTextIsLight(), the words took the theme's own
        // colours — white words on the light card. The words follow the card now.
        UIColor *ink = dark ? UIColor.whiteColor : [UIColor colorWithRed:0.11 green:0.106 blue:0.122 alpha:1];
        UIColor *inkSoft = [ink colorWithAlphaComponent:dark ? 0.72 : 0.66];
        _title.textColor = ink;
        _title.numberOfLines = 2;
        _body = [UILabel new];
        _body.text = body;
        _body.font = [t menuFontOfSize:14 weight:UIFontWeightRegular];
        _body.textColor = inkSoft;
        _body.numberOfLines = 0;
        _details = [UILabel new];
        _details.text = [details componentsJoinedByString:@"\n"];
        _details.font = [t menuFontOfSize:13 weight:UIFontWeightRegular];
        _details.textColor = inkSoft;
        _details.numberOfLines = 0;
        _picture = [[UIImageView alloc] initWithImage:icon];
        _picture.contentMode = UIViewContentModeScaleAspectFit;
        _picture.tintColor = tint ?: t.menuAccent;
        _picture.hidden = icon == nil;
        UIColor *acc = t.menuAccent;
        _ok = [UIButton buttonWithType:UIButtonTypeSystem];
        [_ok setTitle:CLDL(@"Понятно") forState:UIControlStateNormal];
        _ok.titleLabel.font = [t menuFontOfSize:14 weight:UIFontWeightMedium];
        [_ok setTitleColor:CLDOnAccent(acc) forState:UIControlStateNormal];
        _ok.backgroundColor = acc;
        if (_m3) {
            _title.font = [t menuFontOfSize:17 weight:UIFontWeightBold];
            _body.font = [t menuFontOfSize:15 weight:UIFontWeightRegular];
            _ok.titleLabel.font = [t menuFontOfSize:15 weight:UIFontWeightMedium];
            for (UILabel *l in @[_title, _body, _details]) l.textAlignment = NSTextAlignmentCenter;
            _ok.contentEdgeInsets = UIEdgeInsetsMake(0, 24, 0, 24);
        }
        _ok.layer.cornerCurve = kCACornerCurveContinuous;
        [_ok addTarget:self action:@selector(dismiss) forControlEvents:UIControlEventTouchUpInside];
        for (UIView *v in @[_title, _body, _details, _picture, _ok]) [_card addSubview:v];
        if ((_md = t.design == CLDDesignMaterial)) {   // 23.12: the package's panel (at the foot) and dialog (in the middle)
            CLDM3HeadWords(_title, _body);
            _details.font = [t menuFontOfSize:14 weight:UIFontWeightRegular];
            CLDWear(_details, -1, CLDRoleSecondaryText);
            if (!tint) CLDWear(_picture, -1, CLDRolePrimary);
            CLDM3DressButton(_ok, YES);
            _card.backgroundColor = UIColor.clearColor;
        }
    }
    return self;
}
- (void)layoutM3 {
    CGFloat W = MIN(320, self.bounds.size.width * 0.86), pad = 16, inner = W - pad * 2, y = 16;
    if (!_picture.hidden) { _picture.frame = CGRectMake((W - 72) / 2, y, 72, 72); y += 72 + 16; }
    if (_title.text.length) {
        CGFloat th = ceil([_title sizeThatFits:CGSizeMake(inner, CGFLOAT_MAX)].height);
        _title.frame = CGRectMake(pad, y, inner, th); y += th + 12;
    }
    if (_body.text.length) {
        CGFloat h = ceil([_body sizeThatFits:CGSizeMake(inner, CGFLOAT_MAX)].height);
        _body.frame = CGRectMake(pad, y, inner, h); y += h;
    }
    if (_details.text.length) {
        CGFloat h = ceil([_details sizeThatFits:CGSizeMake(inner, CGFLOAT_MAX)].height);
        _details.frame = CGRectMake(pad, y + 6, inner, h); y += h + 6;
    }
    y += 24;
    CGFloat bw = MIN(inner, MAX(84, ceil([_ok sizeThatFits:CGSizeMake(inner, 40)].width)));
    _ok.frame = CGRectMake(W - pad - bw, y, bw, 40);
    _ok.layer.cornerRadius = 20;
    y += 40 + 12;
    UIEdgeInsets sa = self.safeAreaInsets;
    CGFloat H = self.bounds.size.height - sa.top - sa.bottom;
    _card.bounds = CGRectMake(0, 0, W, MIN(y, H - 24));
    _card.center = CGPointMake(self.bounds.size.width / 2, sa.top + H / 2);
}
// 18.12 (owner, Saved 326945: «везде убери такие плашки по середине, кроме нажатия на бейджи, сделай их менее слопными и
// поставь снизу экрана»): the card is a sheet at the foot of the screen — the screen's width less 8 pt a side, the picture
// (36) beside the title, the words under them at the start, one full-width button; it rises from below and goes back down.
- (void)layoutBottom {
    UIEdgeInsets sa = self.safeAreaInsets;
    CGFloat W = MIN(560, self.bounds.size.width - 16), pad = 20, inner = W - pad * 2, y = 20;
    CGFloat textX = pad, textW = inner;
    for (UILabel *l in @[_title, _body, _details]) l.textAlignment = NSTextAlignmentNatural;
    if (!_picture.hidden) {
        _picture.frame = CGRectMake(pad, y, 36, 36);
        textX = pad + 36 + 12; textW = inner - 48;
    }
    if (_title.text.length) {
        _title.font = [CLDTheme.shared menuFontOfSize:18 weight:UIFontWeightBold];
        CGFloat th = ceil([_title sizeThatFits:CGSizeMake(textW, CGFLOAT_MAX)].height);
        CGFloat ty = _picture.hidden ? y : y + MAX(0, (36 - th) / 2);
        _title.frame = CGRectMake(textX, ty, textW, th);
        y = MAX(CGRectGetMaxY(_title.frame), _picture.hidden ? 0 : y + 36) + 10;
    } else if (!_picture.hidden) y += 36 + 10;
    if (_body.text.length) {
        CGFloat h = ceil([_body sizeThatFits:CGSizeMake(inner, CGFLOAT_MAX)].height);
        _body.frame = CGRectMake(pad, y, inner, h); y += h;
    }
    if (_details.text.length) {
        CGFloat h = ceil([_details sizeThatFits:CGSizeMake(inner, CGFLOAT_MAX)].height);
        _details.frame = CGRectMake(pad, y + 6, inner, h); y += h + 6;
    }
    y += 20;
    _ok.frame = CGRectMake(pad, y, inner, 48);
    _ok.layer.cornerRadius = 24;
    y += 48 + 16;
    CGFloat H = MIN(y, self.bounds.size.height - sa.top - sa.bottom - 24);
    _card.bounds = CGRectMake(0, 0, W, H);
    CGFloat foot = self.bounds.size.height - MAX(sa.bottom, 8) - 8;
    _card.center = CGPointMake(self.bounds.size.width / 2, foot - H / 2);
}
// Material 3: the same order of things at the foot (left) and in the middle (centred, the picture over the name).
- (void)layoutMd {
    UIEdgeInsets sa = self.safeAreaInsets;
    CGSize S = self.bounds.size;
    CGFloat W = _bottom ? MIN(640, S.width) : MIN(340, S.width - 40), pad = 24, inner = W - pad * 2, y = _bottom ? 36 : 24;
    CGFloat x = pad, w = inner, btn = CLDM3ButtonHigh();
    for (UILabel *l in @[_title, _body, _details]) l.textAlignment = _bottom ? NSTextAlignmentNatural : NSTextAlignmentCenter;
    if (!_picture.hidden) {
        if (_bottom) { _picture.frame = CGRectMake(pad, y - 2, 36, 36); x += 48; w -= 48; }
        else { _picture.frame = CGRectMake((W - 72) / 2, y, 72, 72); y += 72 + 14; }
    }
    if (_title.text.length) {
        CGFloat h = ceil([_title sizeThatFits:CGSizeMake(w, CGFLOAT_MAX)].height);
        _title.frame = CGRectMake(x, y, w, h);
        y += MAX(h, _bottom && !_picture.hidden ? 34 : 0) + 11;
    } else if (_bottom && !_picture.hidden) y += 45;
    for (UILabel *l in @[_body, _details]) {
        if (!l.text.length) continue;
        CGFloat h = ceil([l sizeThatFits:CGSizeMake(inner, CGFLOAT_MAX)].height);
        l.frame = CGRectMake(pad, y, inner, h);
        y += h + 8;
    }
    y += 14;
    CGFloat side = _bottom ? 16 : 24, foot = _bottom ? sa.bottom + 16 : 24;
    CGFloat H = MIN(y + btn + foot, S.height - sa.top - 16);
    _ok.frame = CGRectMake(side, H - foot - btn, W - side * 2, btn);
    _ok.layer.cornerRadius = btn / 2;
    _card.bounds = CGRectMake(0, 0, W, H);
    _card.center = CGPointMake(S.width / 2, _bottom ? S.height - H / 2 : sa.top + (S.height - sa.top - sa.bottom) / 2);
}
- (void)layoutSubviews {
    [super layoutSubviews];
    if (_md) { [self layoutMd]; return; }
    if (_bottom) { [self layoutBottom]; return; }
    if (_m3) { [self layoutM3]; return; }
    CGFloat W = MIN(320, self.bounds.size.width * 0.86), pad = 24, inner = W - pad * 2, y = pad;
    CGFloat th = ceil([_title sizeThatFits:CGSizeMake(inner, CGFLOAT_MAX)].height);
    _title.frame = CGRectMake(pad, y, inner, th);
    y += th + 8;
    if (_body.text.length) {
        CGFloat h = ceil([_body sizeThatFits:CGSizeMake(inner, CGFLOAT_MAX)].height);
        _body.frame = CGRectMake(pad, y, inner, h); y += h + 6;
    }
    if (_details.text.length) {
        CGFloat h = ceil([_details sizeThatFits:CGSizeMake(inner, CGFLOAT_MAX)].height);
        _details.frame = CGRectMake(pad, y, inner, h); y += h + 6;
    }
    if (!_picture.hidden) {
        y += 10;
        _picture.frame = CGRectMake((W - 96) / 2, y, 96, 96);
        y += 96;
    }
    y += 16;
    _ok.frame = CGRectMake(pad, y, inner, 44);
    _ok.layer.cornerRadius = 22;
    y += 44 + 20;
    // placed by bounds and centre (the card is scaled while it opens and closes)
    UIEdgeInsets sa = self.safeAreaInsets;
    CGFloat H = self.bounds.size.height - sa.top - sa.bottom;
    _card.bounds = CGRectMake(0, 0, W, MIN(y, H - 24));
    _card.center = CGPointMake(self.bounds.size.width / 2, sa.top + H / 2);
}
- (void)present {
    if (_md) {
        if (_bottom) { _card.layer.cornerRadius = 0; CLDM3Ground(_card); }
        else CLDWear(_card, CLDRoleSheet, -1);
    }
    [self layoutIfNeeded];
    self.accessibilityViewIsModal = YES;
    if (!_bottom) {   // the badge's own card
        CLDHapticLight();
        if (_md) CLDHostThemeKeep(self);
        CLDCardOpen(_dim, _card, @[_picture]);
        UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, _title);
        return;
    }
    if (_md) {
        CLDHapticLight();
        CLDHostThemeKeep(self);
        __weak CLDInfoCardView *ws = self;
        _foot = [[CLDM3Foot alloc] initWithDim:_dim card:_card scroll:nil close:^{ [ws dismiss]; }];
        [_foot rise:nil];
        UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, _title);
        return;
    }
    _dim.alpha = 0;
    _card.alpha = 0;
    _card.transform = CGAffineTransformMakeTranslation(0, _card.bounds.size.height + 40);
    CLDHapticLight();
    [UIView animateWithDuration:0.28 delay:0 options:UIViewAnimationOptionCurveEaseInOut animations:^{
        self->_dim.alpha = 1;
        self->_card.alpha = 1;
    } completion:nil];
    [UIView animateWithDuration:0.5 delay:0 usingSpringWithDamping:0.88 initialSpringVelocity:0
                        options:UIViewAnimationOptionAllowUserInteraction animations:^{
        self->_card.transform = CGAffineTransformIdentity;
    } completion:nil];
}
- (void)dismiss {
    if (_closing) return;   // the dim and the button may both be tapped
    _closing = YES;
    self.userInteractionEnabled = NO;
    void (^gone)(void) = ^{ [self removeFromSuperview]; };
    if (!_bottom) { CLDCardClose(_dim, _card, gone); return; }
    if (_md) { [_foot leave:gone]; return; }
    [UIView animateWithDuration:0.18 delay:0 options:UIViewAnimationOptionCurveEaseIn | UIViewAnimationOptionBeginFromCurrentState animations:^{
        self->_dim.alpha = 0;
        self->_card.alpha = 0;
        self->_card.transform = CGAffineTransformMakeTranslation(0, self->_card.bounds.size.height + 40);
    } completion:^(__unused BOOL f) { gone(); }];
}
- (BOOL)accessibilityPerformEscape { [self dismiss]; return YES; }
@end

@implementation CLDInfoCard
+ (void)showWithIcon:(UIImage *)icon tint:(UIColor *)tint title:(NSString *)title body:(NSString *)body details:(NSArray<NSString *> *)details {
    [self show:icon tint:tint title:title body:body details:details bottom:YES];
}
+ (void)showCenteredWithIcon:(UIImage *)icon tint:(UIColor *)tint title:(NSString *)title body:(NSString *)body details:(NSArray<NSString *> *)details {
    [self show:icon tint:tint title:title body:body details:details bottom:NO];
}
+ (void)show:(UIImage *)icon tint:(UIColor *)tint title:(NSString *)title body:(NSString *)body details:(NSArray<NSString *> *)details bottom:(BOOL)bottom {
    UIWindow *win = nil;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if (![s isKindOfClass:UIWindowScene.class] || s.activationState != UISceneActivationStateForegroundActive) continue;
        for (UIWindow *w in ((UIWindowScene *)s).windows) if (w.isKeyWindow) win = w;
    }
    if (!win) return;
    CLDInfoCardView *v = [[CLDInfoCardView alloc] initWithFrame:win.bounds icon:icon tint:tint title:title body:body details:details];
    v->_bottom = bottom;
    [win addSubview:v];
    [v present];
}
@end
