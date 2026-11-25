// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDInfoCard.h"
#import "CLDTheme.h"
#import "CLDLoc.h"

@interface CLDInfoCardView : UIView
@end
@implementation CLDInfoCardView {
    UIView *_dim, *_card, *_iconBox;
    UIImageView *_icon;
    UILabel *_title, *_body, *_details;
    UIButton *_ok;
    BOOL _closing;
}
- (instancetype)initWithFrame:(CGRect)f icon:(UIImage *)icon tint:(UIColor *)tint title:(NSString *)title body:(NSString *)body details:(NSArray<NSString *> *)details {
    if ((self = [super initWithFrame:f])) {
        CLDTheme *t = CLDTheme.shared;
        BOOL dark = self.traitCollection.userInterfaceStyle != UIUserInterfaceStyleLight;
        UIColor *tone = tint ?: t.accentBright;
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _dim = [[UIView alloc] initWithFrame:self.bounds];
        _dim.autoresizingMask = self.autoresizingMask;
        _dim.backgroundColor = [UIColor colorWithWhite:0 alpha:0.42];
        [_dim addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dismiss)]];
        [self addSubview:_dim];
        // the surface: the page's own colour with the meaning's tone mixed in (MD3 tonal container), its outline in the tone
        CGFloat r = 0, g = 0, b = 0, a = 1, base = dark ? 0.14 : 0.95, mix = dark ? 0.12 : 0.08;
        [tone getRed:&r green:&g blue:&b alpha:&a];
        _card = [UIView new];
        _card.backgroundColor = [UIColor colorWithRed:base + (r - base) * mix green:base + (g - base) * mix blue:base + (b - base) * mix alpha:1];
        _card.layer.cornerRadius = 24;
        _card.layer.cornerCurve = kCACornerCurveContinuous;
        _card.layer.borderWidth = 1;
        _card.layer.borderColor = [tone colorWithAlphaComponent:dark ? 0.35 : 0.30].CGColor;
        [self addSubview:_card];
        _iconBox = [UIView new];
        _iconBox.backgroundColor = [tone colorWithAlphaComponent:0.16];
        _iconBox.layer.cornerRadius = 12;
        _iconBox.layer.cornerCurve = kCACornerCurveContinuous;
        [_card addSubview:_iconBox];
        _icon = [[UIImageView alloc] initWithImage:icon];
        _icon.contentMode = UIViewContentModeScaleAspectFit;
        _icon.tintColor = tone;
        [_iconBox addSubview:_icon];
        _title = [UILabel new];
        _title.text = title;
        _title.font = [t displayFontOfSize:20 weight:UIFontWeightSemibold];
        _title.textColor = t.textPrimary;
        _title.numberOfLines = 2;
        _body = [UILabel new];
        _body.text = body;
        _body.font = [t bodyFontOfSize:15 weight:UIFontWeightRegular];
        _body.textColor = t.textPrimary;
        _body.numberOfLines = 0;
        _details = [UILabel new];
        _details.text = [details componentsJoinedByString:@"\n"];
        _details.font = [t bodyFontOfSize:13 weight:UIFontWeightMedium];
        _details.textColor = t.textMuted;
        _details.numberOfLines = 0;
        _ok = [UIButton buttonWithType:UIButtonTypeSystem];
        [_ok setTitle:CLDL(@"Понятно") forState:UIControlStateNormal];
        _ok.titleLabel.font = [t bodyFontOfSize:15 weight:UIFontWeightSemibold];
        [_ok setTitleColor:tone forState:UIControlStateNormal];
        _ok.backgroundColor = [tone colorWithAlphaComponent:0.14];
        _ok.layer.cornerCurve = kCACornerCurveContinuous;
        [_ok addTarget:self action:@selector(dismiss) forControlEvents:UIControlEventTouchUpInside];
        for (UIView *v in @[_title, _body, _details, _ok]) [_card addSubview:v];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = MIN(self.bounds.size.width - 32, 420), pad = 20, inner = W - pad * 2, y = pad;
    _iconBox.frame = CGRectMake(pad, y, 40, 40);
    _icon.frame = CGRectInset(_iconBox.bounds, 8, 8);
    CGFloat tw = inner - 40 - 12;
    CGFloat th = MIN(52, ceil([_title sizeThatFits:CGSizeMake(tw, CGFLOAT_MAX)].height));
    _title.frame = CGRectMake(pad + 52, y + MAX(0, (40 - th) / 2), tw, th);
    y += MAX(40, th) + 12;
    if (_body.text.length) {
        CGFloat h = ceil([_body sizeThatFits:CGSizeMake(inner, CGFLOAT_MAX)].height);
        _body.frame = CGRectMake(pad, y, inner, h); y += h + 10;
    }
    if (_details.text.length) {
        CGFloat h = ceil([_details sizeThatFits:CGSizeMake(inner, CGFLOAT_MAX)].height);
        _details.frame = CGRectMake(pad, y, inner, h); y += h + 12;
    }
    y += 4;
    _ok.frame = CGRectMake(pad, y, inner, 44);
    _ok.layer.cornerRadius = 22;
    y += 44 + pad;
    // 2.1.19 (owner: «меню при нажатии бейджей сделай как раньше посередине»; «оно дергано закрывается»): in the middle of
    // the screen. Placed by bounds and centre, never by frame: the card is scaled while it opens and closes, and a layout
    // pass in the middle of that set a frame on a transformed view, so the card jumped.
    UIEdgeInsets sa = self.safeAreaInsets;
    CGFloat H = self.bounds.size.height - sa.top - sa.bottom;
    _card.bounds = CGRectMake(0, 0, W, MIN(y, H - 24));
    _card.center = CGPointMake(self.bounds.size.width / 2, sa.top + H / 2);
}
- (void)present {
    [self layoutIfNeeded];
    _dim.alpha = 0;
    _card.alpha = 0;
    _card.transform = CGAffineTransformMakeScale(0.9, 0.9);
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
    [UIView animateWithDuration:0.2 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
        self->_dim.alpha = 1;
        self->_card.alpha = 1;
    } completion:nil];
    [UIView animateWithDuration:0.42 delay:0 usingSpringWithDamping:0.8 initialSpringVelocity:0.4
                        options:UIViewAnimationOptionAllowUserInteraction animations:^{
        self->_card.transform = CGAffineTransformIdentity;
    } completion:nil];
}
- (void)dismiss {
    if (_closing) return;   // the dim and the button may both be tapped
    _closing = YES;
    self.userInteractionEnabled = NO;
    [UIView animateWithDuration:0.2 delay:0 options:UIViewAnimationOptionCurveEaseIn | UIViewAnimationOptionBeginFromCurrentState animations:^{
        self->_dim.alpha = 0;
        self->_card.alpha = 0;
        self->_card.transform = CGAffineTransformMakeScale(0.94, 0.94);
    } completion:^(__unused BOOL f) { [self removeFromSuperview]; }];
}
@end

@implementation CLDInfoCard
+ (void)showWithIcon:(UIImage *)icon tint:(UIColor *)tint title:(NSString *)title body:(NSString *)body details:(NSArray<NSString *> *)details {
    UIWindow *win = nil;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if (![s isKindOfClass:UIWindowScene.class] || s.activationState != UISceneActivationStateForegroundActive) continue;
        for (UIWindow *w in ((UIWindowScene *)s).windows) if (w.isKeyWindow) win = w;
    }
    if (!win) return;
    CLDInfoCardView *v = [[CLDInfoCardView alloc] initWithFrame:win.bounds icon:icon tint:tint title:title body:body details:details];
    [win addSubview:v];
    [v present];
}
@end
