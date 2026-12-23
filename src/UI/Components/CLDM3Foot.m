// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDM3Foot.h"
#import "CLDM3Motion.h"
#import "CLDGlyph.h"
#import "CLDHostTheme.h"
#import "CLDMenuFont.h"

static UIColor *Role(CLDRole r) { return [CLDTheme.shared role:r]; }
static CGFloat Tall(CGFloat h) { return round(h * MAX(1, CLDMenuTextScale())); }

#pragma mark - ground

@interface CLDM3Sheet : UIView <CLDRethemed>
@end
@implementation CLDM3Sheet {
    UIView *_grip;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.userInteractionEnabled = NO;
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.layer.cornerRadius = 30;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;
    _grip = [UIView new];
    _grip.layer.cornerRadius = 2.5;
    [self addSubview:_grip];
    [self cldRetheme];
    return self;
}
- (void)cldRetheme {
    self.backgroundColor = Role(CLDRoleSheet);
    _grip.backgroundColor = [CLDTheme.shared packageLight:0x667B97 dark:0x8898B3];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    _grip.frame = CGRectMake((self.bounds.size.width - 46) / 2, 10, 46, 5);
}
@end
void CLDM3Ground(UIView *card) {
    CLDM3Sheet *s = [[CLDM3Sheet alloc] initWithFrame:card.bounds];
    [card insertSubview:s atIndex:0];
}
void CLDM3HeadWords(UILabel *title, UILabel *sub) {
    CLDTheme *t = CLDTheme.shared;
    title.font = [t m3FontOfSize:23 wght:740];
    title.numberOfLines = 0;
    CLDWear(title, -1, CLDRoleOnSurface);
    sub.font = [t m3FontOfSize:14.5 wght:400];
    sub.numberOfLines = 0;
    CLDWear(sub, -1, CLDRoleOnSurfaceVariant);
}
void CLDM3DressButton(UIButton *b, BOOL primary) {
    b.titleLabel.font = [CLDTheme.shared m3FontOfSize:15.5 wght:670];
    b.titleLabel.adjustsFontSizeToFitWidth = YES;
    b.titleLabel.minimumScaleFactor = 0.7;
    b.contentEdgeInsets = UIEdgeInsetsMake(0, 16, 0, 16);
    b.layer.cornerRadius = Tall(50) / 2;
    b.layer.cornerCurve = kCACornerCurveContinuous;
    CLDWear(b, primary ? CLDRolePrimary : CLDRoleControlFill, primary ? CLDRoleOnPrimary : CLDRolePrimary);
    for (NSLayoutConstraint *c in b.constraints) if (c.firstAttribute == NSLayoutAttributeHeight) c.active = NO;
    [b.heightAnchor constraintEqualToConstant:Tall(50)].active = YES;
}
void CLDM3DressField(UIView *field, CGFloat height) {
    CLDTheme *t = CLDTheme.shared;
    field.layer.cornerRadius = 18;
    field.layer.cornerCurve = kCACornerCurveContinuous;
    field.layer.borderWidth = 2;
    field.layer.borderColor = Role(CLDRolePrimary).CGColor;
    field.tintColor = Role(CLDRolePrimary);
    CLDWear(field, CLDRoleSheet, CLDRoleOnSurface);
    UIKeyboardAppearance keys = t.menuLight ? UIKeyboardAppearanceLight : UIKeyboardAppearanceDark;
    if ([field isKindOfClass:UITextField.class]) {
        UITextField *f = (UITextField *)field;
        f.font = [t m3FontOfSize:17 wght:500];
        f.leftView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 18, 1)];
        f.leftViewMode = UITextFieldViewModeAlways;
        f.keyboardAppearance = keys;
        NSString *hint = f.attributedPlaceholder.string ?: f.placeholder;
        if (hint.length) f.attributedPlaceholder = [[NSAttributedString alloc] initWithString:hint
            attributes:@{ NSForegroundColorAttributeName: Role(CLDRoleSecondaryText), NSFontAttributeName: f.font }];
    } else if ([field isKindOfClass:UITextView.class]) {
        UITextView *v = (UITextView *)field;
        v.font = [t m3FontOfSize:16 wght:450];
        v.keyboardAppearance = keys;
    }
    for (NSLayoutConstraint *c in field.constraints)
        if (c.firstItem == field && c.firstAttribute == NSLayoutAttributeHeight && !c.secondItem) c.active = NO;
    [field.heightAnchor constraintEqualToConstant:height].active = YES;
}
void CLDStyleSlider(UISlider *sl, UIColor *ground);   // CLDRowView.m
@interface CLDM3SheetSlide : UISlider <CLDRethemed>
@end
@implementation CLDM3SheetSlide
- (void)cldRetheme { CLDStyleSlider(self, Role(CLDRoleSheet)); }
@end
UISlider *CLDM3SheetSlider(void) {
    CLDM3SheetSlide *s = [CLDM3SheetSlide new];
    [s cldRetheme];
    [s.heightAnchor constraintEqualToConstant:44].active = YES;
    return s;
}
UIColor *CLDM3Danger(void) { return [CLDTheme colorFromHex:CLDTheme.shared.menuLight ? 0xBA1A1A : 0xFFB4AB]; }

#pragma mark - motion

@implementation CLDM3Foot {
    __weak UIView *_dim, *_card;
    __weak UIScrollView *_scroll;
    UIPanGestureRecognizer *_pan;
    UIViewPropertyAnimator *_run;
    void (^_close)(void);
    CFTimeInterval _moved;
    BOOL _leaving;
}
static void Shade(UIView *dim) {
    dim.backgroundColor = CLDTheme.shared.menuLight ? [[CLDTheme colorFromHex:0x13294A] colorWithAlphaComponent:0.34]
                                                    : [[CLDTheme colorFromHex:0x000615] colorWithAlphaComponent:0.56];
}
- (instancetype)initWithDim:(UIView *)dim card:(UIView *)card scroll:(UIScrollView *)scroll close:(void (^)(void))close {
    if (!(self = [super init])) return nil;
    _dim = dim; _card = card; _scroll = scroll; _close = [close copy];
    Shade(dim);
    _pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(drag:)];
    _pan.delegate = self;
    _pan.maximumNumberOfTouches = 1;
    [card addGestureRecognizer:_pan];
    [scroll.panGestureRecognizer requireGestureRecognizerToFail:_pan];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(themed) name:CLDHostThemeDidChangeNotification object:nil];
    return self;
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (void)themed { if (_dim) Shade(_dim); }
- (CGFloat)own { return MAX(1, _card.bounds.size.height); }
- (void)to:(CGFloat)y dim:(CGFloat)d alpha:(CGFloat)a seconds:(CFTimeInterval)s curve:(CLDCurve)curve done:(void (^)(void))done {
    UIView *dim = _dim, *card = _card;
    void (^set)(void) = ^{
        dim.alpha = d;
        card.alpha = a;
        card.transform = y == 0 ? CGAffineTransformIdentity : CGAffineTransformMakeTranslation(0, y);
    };
    [_run stopAnimation:YES];
    _run = nil;
    if (CLDMenuCalm()) { set(); if (done) done(); return; }
    UIViewPropertyAnimator *r = [[UIViewPropertyAnimator alloc] initWithDuration:s timingParameters:CLDCurveTiming(curve)];
    r.userInteractionEnabled = YES;
    [r addAnimations:set];
    if (done) [r addCompletion:^(__unused UIViewAnimatingPosition p) { done(); }];
    _run = r;
    [r startAnimation];
}
- (void)hide {
    _dim.alpha = 0;
    _card.alpha = 0;
    _card.transform = CGAffineTransformMakeTranslation(0, [self own]);
}
- (void)rise:(void (^)(void))done { [self hide]; [self to:0 dim:1 alpha:1 seconds:0.28 curve:CLDCurveE done:done]; }
- (void)leave:(void (^)(void))done {
    _leaving = YES;
    _pan.enabled = NO;
    [self to:[self own] dim:0 alpha:0 seconds:0.18 curve:CLDCurveExit done:done];
}
// Down only, and only from where the panel's own list begins.
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    if (g != _pan || _leaving) return !_leaving;
    CGPoint v = [_pan velocityInView:_card];
    if (v.y <= 0 || fabs(v.y) <= fabs(v.x)) return NO;
    UIScrollView *s = _scroll;
    CGPoint p = [_pan locationInView:s];
    return !s || ![s pointInside:p withEvent:nil] || s.contentOffset.y <= -s.adjustedContentInset.top + 0.5;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldReceiveTouch:(UITouch *)touch {
    for (UIView *v = touch.view; v && v != _card; v = v.superview) {
        if ([v isKindOfClass:UISlider.class] || [v isKindOfClass:UITextView.class] || [v isKindOfClass:UIDatePicker.class] ||
            [v isKindOfClass:UIPickerView.class]) return NO;
        if ([v isKindOfClass:UIScrollView.class]) {
            if (v != _scroll && ((UIScrollView *)v).contentSize.height > v.bounds.size.height + 1) return NO;
        } else for (UIGestureRecognizer *own in v.gestureRecognizers) if ([own isKindOfClass:UIPanGestureRecognizer.class]) return NO;   // a colour field
    }
    return YES;
}
- (void)drag:(UIPanGestureRecognizer *)g {
    if (_leaving) return;
    CGFloat dy = MAX(0, [g translationInView:_card.superview].y), H = [self own];
    if (g.state == UIGestureRecognizerStateBegan || g.state == UIGestureRecognizerStateChanged) {
        [_run stopAnimation:YES];
        _run = nil;
        _moved = CACurrentMediaTime();
        _card.alpha = 1;
        _card.transform = CGAffineTransformMakeTranslation(0, dy);
        _dim.alpha = 1 - 0.6 * MIN(1, dy / H);
        return;
    }
    BOOL flick = CACurrentMediaTime() - _moved < 0.1 && dy > 24 && [g velocityInView:_card.superview].y > 900;
    if (g.state == UIGestureRecognizerStateEnded && (dy >= MAX(64, 0.28 * H) || flick) && _close) { _close(); return; }
    [self to:0 dim:1 alpha:1 seconds:0.22 curve:CLDCurveE done:nil];
}
@end

static void Run(CFTimeInterval s, CLDCurve c, void (^set)(void), void (^done)(void)) {
    if (CLDMenuCalm()) { set(); if (done) done(); return; }
    UIViewPropertyAnimator *r = [[UIViewPropertyAnimator alloc] initWithDuration:s timingParameters:CLDCurveTiming(c)];
    r.userInteractionEnabled = YES;
    [r addAnimations:set];
    if (done) [r addCompletion:^(__unused UIViewAnimatingPosition p) { done(); }];
    [r startAnimation];
}
void CLDM3DialogIn(UIView *dim, UIView *card) {
    Shade(dim);
    dim.alpha = card.alpha = 0;
    card.transform = CGAffineTransformMakeScale(0.9, 0.9);
    // 24.12 (owner: «почему когда нажимаешь на бейдж, резко открывается менюшка»): the emphasized curve goes 70 % of the way
    // in its first frames; the card comes up on Material's slow spring instead, its opacity on the slow effects one
    if (CLDMenuCalm()) { dim.alpha = card.alpha = 1; card.transform = CGAffineTransformIdentity; return; }
    Run(0.3, CLDCurveBoth, ^{ dim.alpha = 1; }, nil);
    CLDSpringRun(CLDSpringSlowEffect, ^{ card.alpha = 1; }, nil);
    CLDSpringRun(CLDSpringSlow, ^{ card.transform = CGAffineTransformIdentity; }, nil);
}
void CLDM3DialogOut(UIView *dim, UIView *card, void (^done)(void)) {
    Run(0.2, CLDCurveBoth, ^{ dim.alpha = 0; card.alpha = 0; card.transform = CGAffineTransformMakeScale(0.94, 0.94); }, done);
}

#pragma mark - choice

@interface CLDM3Choice () <CLDRethemed>
@end
@implementation CLDM3Choice {
    UILabel *_detail;
    UIView *_lead;
    UIImageView *_tick;
}
- (instancetype)initWithTitle:(NSString *)title detail:(NSString *)detail lead:(UIView *)lead {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _lead = lead;
    _size = 16;
    self.layer.cornerRadius = 19;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.clipsToBounds = YES;
    _name = [UILabel new];
    _name.text = title;
    _name.numberOfLines = 0;
    _detail = detail.length ? [UILabel new] : nil;
    _detail.text = detail;
    _detail.numberOfLines = 0;
    _tick = [[UIImageView alloc] initWithImage:[UIImage cld_glyph:@"checkmark" box:24]];
    _tick.alpha = 0;
    UIStackView *words = [[UIStackView alloc] initWithArrangedSubviews:_detail ? @[_name, _detail] : @[_name]];
    words.axis = UILayoutConstraintAxisVertical;
    words.spacing = 2;
    for (UIView *v in lead ? @[words, _tick, lead] : @[words, _tick]) {
        v.translatesAutoresizingMaskIntoConstraints = NO;
        v.userInteractionEnabled = NO;
        [self addSubview:v];
    }
    [NSLayoutConstraint activateConstraints:@[
        [self.heightAnchor constraintGreaterThanOrEqualToConstant:_detail ? 68 : 58],
        [words.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        [words.topAnchor constraintGreaterThanOrEqualToAnchor:self.topAnchor constant:11],
        [words.bottomAnchor constraintLessThanOrEqualToAnchor:self.bottomAnchor constant:-11],
        [_tick.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        [_tick.widthAnchor constraintEqualToConstant:24],
        [_tick.heightAnchor constraintEqualToConstant:24],
    ]];
    if (lead) {
        [NSLayoutConstraint activateConstraints:@[
            [lead.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:15],
            [lead.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [words.leadingAnchor constraintEqualToAnchor:lead.trailingAnchor constant:13],
            [words.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-46],
            [_tick.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-14],
        ]];
    } else {
        _name.textAlignment = _detail.textAlignment = NSTextAlignmentCenter;
        [NSLayoutConstraint activateConstraints:@[
            [words.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:44],
            [words.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-44],
            [_tick.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:14],
        ]];
    }
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = detail.length ? [NSString stringWithFormat:@"%@, %@", title, detail] : title;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    [self addTarget:self action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
    [self cldRetheme];
    return self;
}
- (void)tapped { if (self.onTap) self.onTap(); }
- (void)setSize:(CGFloat)size { _size = size; [self cldRetheme]; }
- (void)setDanger:(BOOL)danger { _danger = danger; [self cldRetheme]; }
- (void)setChosen:(BOOL)chosen { [self setChosen:chosen animated:NO]; }
- (void)setChosen:(BOOL)chosen animated:(BOOL)animated {
    _chosen = chosen;
    self.accessibilityTraits = UIAccessibilityTraitButton | (chosen ? UIAccessibilityTraitSelected : 0);
    if (!animated || CLDMenuCalm()) { [self cldRetheme]; return; }
    [UIView transitionWithView:self duration:0.18 options:UIViewAnimationOptionTransitionCrossDissolve | UIViewAnimationOptionAllowUserInteraction
                    animations:^{ [self cldRetheme]; } completion:nil];
}
- (void)cldRetheme {
    CLDTheme *t = CLDTheme.shared;
    _name.font = [t m3FontOfSize:_size wght:650];
    _detail.font = [t m3FontOfSize:13 wght:400];
    UIColor *ink = _chosen ? Role(CLDRoleOnPrimary) : _danger ? CLDM3Danger() : Role(CLDRoleOnSurface);
    self.backgroundColor = Role(_chosen ? CLDRolePrimary : CLDRoleSurface);
    _name.textColor = self.waveInk = ink;
    _detail.textColor = _chosen ? ink : Role(CLDRoleOnSurfaceVariant);
    _tick.tintColor = ink;
    _tick.alpha = _chosen ? 1 : 0;
    if ([_lead isKindOfClass:UIImageView.class] && ((UIImageView *)_lead).image.renderingMode == UIImageRenderingModeAlwaysTemplate)
        _lead.tintColor = _chosen || _danger ? ink : Role(CLDRolePrimary);
}
@end
