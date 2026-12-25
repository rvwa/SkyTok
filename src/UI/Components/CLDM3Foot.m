// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDM3Foot.h"
#import "CLDM3Motion.h"
#import "CLDGlyph.h"
#import "CLDHostTheme.h"
#import "CLDMenuFont.h"
#import "CLDBento.h"
#import <objc/runtime.h>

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
    self.layer.cornerRadius = 28;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;
    _grip = [UIView new];
    _grip.layer.cornerRadius = 2;
    [self addSubview:_grip];
    [self cldRetheme];
    return self;
}
- (void)cldRetheme {
    self.backgroundColor = Role(CLDRoleSheet);
    _grip.backgroundColor = Role(CLDRoleOnSurfaceVariant);
}
- (void)layoutSubviews {
    [super layoutSubviews];
    _grip.frame = CGRectMake((self.bounds.size.width - 32) / 2, 14, 32, 4);
}
@end
void CLDM3Ground(UIView *card) {
    // it goes on under the screen's edge: the spring takes the panel a little past its place
    CGRect r = card.bounds;
    r.size.height += 48;
    [card insertSubview:[[CLDM3Sheet alloc] initWithFrame:r] atIndex:0];
    card.clipsToBounds = card.superview.clipsToBounds = NO;
}
void CLDM3HeadWords(UILabel *title, UILabel *sub) {
    CLDTheme *t = CLDTheme.shared;
    title.font = [t menuTitleOfSize:24 weight:UIFontWeightRegular];
    title.numberOfLines = 0;
    CLDWear(title, -1, CLDRoleOnSurface);
    sub.font = [t menuFontOfSize:14 weight:UIFontWeightRegular];
    sub.numberOfLines = 0;
    CLDWear(sub, -1, CLDRoleOnSurfaceVariant);
}
CGFloat CLDM3ButtonHigh(void) { return Tall(56); }
// Google's two sizes: medium 56 (title medium 16, 24 at the sides, 12 held), small 40 (label large 14, 16 at the sides, 8 held).
static void Dress(UIButton *b, BOOL primary, BOOL small) {
    CGFloat high = small ? Tall(40) : CLDM3ButtonHigh(), side = small ? 16 : 24, heldR = small ? 8 : 12;
    b.titleLabel.font = [CLDTheme.shared menuFontOfSize:small ? 14 : 16 weight:UIFontWeightMedium];
    b.titleLabel.adjustsFontSizeToFitWidth = YES;
    b.titleLabel.minimumScaleFactor = 0.7;
    b.contentEdgeInsets = UIEdgeInsetsMake(0, side, 0, side);
    b.layer.cornerRadius = high / 2;
    b.layer.cornerCurve = kCACornerCurveContinuous;
    CLDWear(b, primary ? CLDRolePrimary : CLDRolePrimaryContainer, primary ? CLDRoleOnPrimary : CLDRoleOnContainer);
    for (NSLayoutConstraint *c in b.constraints) if (c.firstAttribute == NSLayoutAttributeHeight) c.active = NO;
    [b.heightAnchor constraintEqualToConstant:high].active = YES;
    static char held;
    if (objc_getAssociatedObject(b, &held)) return;
    objc_setAssociatedObject(b, &held, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    void (^look)(UIButton *, BOOL) = ^(UIButton *x, BOOL down) {
        CLDSpringRun(CLDSpringFast, ^{
            x.layer.cornerRadius = down ? heldR : x.bounds.size.height / 2;
            x.transform = down ? CGAffineTransformMakeScale(0.985, 0.985) : CGAffineTransformIdentity;
        }, nil);
    };
    [b addAction:[UIAction actionWithHandler:^(UIAction *a) { if (!CLDMenuCalm()) look(a.sender, YES); }] forControlEvents:UIControlEventTouchDown | UIControlEventTouchDragEnter];
    [b addAction:[UIAction actionWithHandler:^(UIAction *a) { if (!CLDMenuCalm()) look(a.sender, NO); }]
        forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchDragExit | UIControlEventTouchCancel];
}
void CLDM3DressButton(UIButton *b, BOOL primary) { Dress(b, primary, NO); }
void CLDM3DressSmall(UIButton *b, BOOL primary) { Dress(b, primary, YES); }
// The outline of a field: what it says depends on whether one types in it.
@interface CLDM3Edge : NSObject <CLDRethemed>
@property (nonatomic, weak) UIView *field;
@property (nonatomic) BOOL wrong, here;   // here: one types in it
@end
@implementation CLDM3Edge
- (void)watch {
    for (NSNotificationName n in @[UITextFieldTextDidBeginEditingNotification, UITextFieldTextDidEndEditingNotification,
                                   UITextViewTextDidBeginEditingNotification, UITextViewTextDidEndEditingNotification])
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(typing:) name:n object:self.field];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(cldRetheme) name:CLDHostThemeDidChangeNotification object:nil];
    _here = self.field.isFirstResponder;
    [self cldRetheme];
}
- (void)typing:(NSNotification *)n {
    _here = [n.name isEqualToString:UITextFieldTextDidBeginEditingNotification] || [n.name isEqualToString:UITextViewTextDidBeginEditingNotification];
    [self cldRetheme];
}
- (void)setWrong:(BOOL)wrong { _wrong = wrong; [self cldRetheme]; }
- (void)cldRetheme {
    UIView *f = self.field;
    f.layer.borderWidth = _here || _wrong ? 2 : 1;
    f.layer.borderColor = (_wrong ? CLDM3Danger() : Role(_here ? CLDRolePrimary : CLDRoleOutline)).CGColor;
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
@end
static const void *kEdge = &kEdge;
void CLDM3FieldWrong(UIView *field, BOOL wrong) { ((CLDM3Edge *)objc_getAssociatedObject(field, kEdge)).wrong = wrong; }
void CLDM3DressField(UIView *field, CGFloat height) {
    CLDTheme *t = CLDTheme.shared;
    field.layer.cornerRadius = 12;
    field.layer.cornerCurve = kCACornerCurveContinuous;
    CLDM3Edge *edge = [CLDM3Edge new];
    edge.field = field;
    objc_setAssociatedObject(field, kEdge, edge, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [edge watch];
    field.tintColor = Role(CLDRolePrimary);
    CLDWear(field, CLDRoleSheet, CLDRoleOnSurface);
    UIKeyboardAppearance keys = t.menuLight ? UIKeyboardAppearanceLight : UIKeyboardAppearanceDark;
    if ([field isKindOfClass:UITextField.class]) {
        UITextField *f = (UITextField *)field;
        f.font = [t menuFontOfSize:16 weight:UIFontWeightRegular];
        f.leftView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 16, 1)];
        f.leftViewMode = UITextFieldViewModeAlways;
        f.keyboardAppearance = keys;
        NSString *hint = f.attributedPlaceholder.string ?: f.placeholder;
        if (hint.length) f.attributedPlaceholder = [[NSAttributedString alloc] initWithString:hint
            attributes:@{ NSForegroundColorAttributeName: Role(CLDRoleSecondaryText), NSFontAttributeName: f.font }];
    } else if ([field isKindOfClass:UITextView.class]) {
        UITextView *v = (UITextView *)field;
        v.font = [t menuFontOfSize:16 weight:UIFontWeightRegular];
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
    UIViewPropertyAnimator *_run, *_fade;
    void (^_close)(void);
    CFTimeInterval _moved;
    CGFloat _from, _flung;   // where the finger took it, how fast it let it go
    BOOL _leaving;
}
static void Shade(UIView *dim) { dim.backgroundColor = [UIColor colorWithWhite:0 alpha:0.32]; }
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
// On its springs from wherever it is, with the finger's own speed: a panel caught on its way turns round there.
- (void)to:(CGFloat)y dim:(CGFloat)d spring:(CLDSpringKind)kind done:(void (^)(void))done {
    UIView *dim = _dim, *card = _card;
    [_run stopAnimation:YES];
    [_fade stopAnimation:YES];
    _run = _fade = nil;
    CGFloat way = y - card.transform.ty, speed = fabs(way) > 1 ? MAX(-30, MIN(30, _flung / way)) : 0;
    _flung = 0;
    void (^move)(void) = ^{ card.transform = y == 0 ? CGAffineTransformIdentity : CGAffineTransformMakeTranslation(0, y); };
    if (CLDMenuCalm()) { dim.alpha = d; move(); if (done) done(); return; }
    _run = [[UIViewPropertyAnimator alloc] initWithDuration:0 timingParameters:CLDSpringTiming(kind, CGVectorMake(speed, 0))];
    _run.userInteractionEnabled = YES;
    [_run addAnimations:move];
    if (done) [_run addCompletion:^(__unused UIViewAnimatingPosition p) { done(); }];
    [_run startAnimation];
    _fade = CLDSpringRun(d > 0 ? CLDSpringSlowEffect : CLDSpringEffect, ^{ dim.alpha = d; }, nil);
}
- (void)hide {
    _dim.alpha = 0;
    _card.transform = CGAffineTransformMakeTranslation(0, [self own]);
}
- (void)rise:(void (^)(void))done { [self hide]; [self to:0 dim:1 spring:CLDSpringDefault done:done]; }
- (void)leave:(void (^)(void))done {
    _leaving = YES;
    _pan.enabled = NO;
    [self to:[self own] dim:0 spring:CLDSpringEffect done:done];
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
    if (g.state == UIGestureRecognizerStateBegan) {
        [_run stopAnimation:YES];
        [_fade stopAnimation:YES];
        _run = _fade = nil;
        _from = _card.transform.ty;
    }
    CGFloat dy = MAX(0, _from + [g translationInView:_card.superview].y), H = [self own], v = [g velocityInView:_card.superview].y;
    if (g.state == UIGestureRecognizerStateBegan || g.state == UIGestureRecognizerStateChanged) {
        _moved = CACurrentMediaTime();
        _card.transform = CGAffineTransformMakeTranslation(0, dy);
        _dim.alpha = 1 - 0.6 * MIN(1, dy / H);
        return;
    }
    BOOL flick = CACurrentMediaTime() - _moved < 0.1 && dy > 24 && v > 900;
    _flung = CACurrentMediaTime() - _moved < 0.1 ? v : 0;
    if (g.state == UIGestureRecognizerStateEnded && (dy >= MAX(64, 0.28 * H) || flick) && _close) { _close(); return; }
    [self to:0 dim:1 spring:CLDSpringDefault done:nil];
}
@end

void CLDM3DialogIn(UIView *dim, UIView *card) {
    Shade(dim);
    dim.alpha = card.alpha = 0;
    card.transform = CGAffineTransformMakeScale(0.9, 0.9);
    // 24.12 (owner: «почему когда нажимаешь на бейдж, резко открывается менюшка»): the emphasized curve goes 70 % of the way
    // in its first frames; the card comes up on Material's slow spring instead, its opacity on the slow effects one
    if (CLDMenuCalm()) { dim.alpha = card.alpha = 1; card.transform = CGAffineTransformIdentity; return; }
    CLDSpringRun(CLDSpringSlowEffect, ^{ dim.alpha = card.alpha = 1; }, nil);
    CLDSpringRun(CLDSpringSlow, ^{ card.transform = CGAffineTransformIdentity; }, nil);
}
void CLDM3DialogOut(UIView *dim, UIView *card, void (^done)(void)) {
    CLDSpringRun(CLDSpringEffect, ^{ dim.alpha = 0; card.alpha = 0; card.transform = CGAffineTransformMakeScale(0.94, 0.94); }, done);
}

static const UIViewAnimationOptions kTouchable = UIViewAnimationOptionAllowUserInteraction;
void CLDCardOpen(UIView *dim, UIView *card, NSArray<UIView *> *pictures) {
    if (CLDTheme.shared.design == CLDDesignMaterial) Shade(dim);
    BOOL calm = UIAccessibilityIsReduceMotionEnabled();
    dim.alpha = card.alpha = 0;
    if (!calm) {
        card.transform = CGAffineTransformMakeScale(0.86, 0.86);
        for (UIView *v in pictures) v.transform = CGAffineTransformMakeScale(0.4, 0.4);
    }
    // the card's drawing goes to the screen first: its cost would otherwise eat the first frames of the way
    [CATransaction flush];
    [UIView animateWithDuration:0.25 delay:0 options:kTouchable animations:^{ dim.alpha = 1; if (calm) card.alpha = 1; } completion:nil];
    if (calm) return;
    [UIView animateWithDuration:0.5 delay:0 usingSpringWithDamping:0.78 initialSpringVelocity:0.5 options:kTouchable
                     animations:^{ card.alpha = 1; card.transform = CGAffineTransformIdentity; } completion:nil];
    [UIView animateWithDuration:0.6 delay:0.08 usingSpringWithDamping:0.55 initialSpringVelocity:0.8 options:kTouchable
                     animations:^{ for (UIView *v in pictures) v.transform = CGAffineTransformIdentity; } completion:nil];
}
void CLDCardClose(UIView *dim, UIView *card, void (^done)(void)) {
    BOOL calm = UIAccessibilityIsReduceMotionEnabled();
    [UIView animateWithDuration:0.2 delay:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{
        dim.alpha = card.alpha = 0;
        if (!calm) card.transform = CGAffineTransformMakeScale(0.92, 0.92);
    } completion:^(__unused BOOL f) { if (done) done(); }];
}
void CLDCardTurn(UIView *page, BOOL forward, void (^fill)(void)) {
    CGFloat dx = UIAccessibilityIsReduceMotionEnabled() ? 0 : forward ? -24 : 24;
    [UIView animateWithDuration:0.12 delay:0 options:kTouchable | UIViewAnimationOptionBeginFromCurrentState animations:^{
        page.alpha = 0;
        page.transform = CGAffineTransformMakeTranslation(dx, 0);
    } completion:^(__unused BOOL f) {
        page.transform = CGAffineTransformMakeTranslation(-dx, 0);
        fill();
        [UIView animateWithDuration:0.32 delay:0 usingSpringWithDamping:0.82 initialSpringVelocity:0.4 options:kTouchable
                         animations:^{ page.alpha = 1; page.transform = CGAffineTransformIdentity; } completion:nil];
    }];
}

#pragma mark - choice

@interface CLDM3Choice () <CLDRethemed>
@end
@implementation CLDM3Choice {
    UILabel *_detail;
    UIView *_lead;
    UIImageView *_tick;
    CAShapeLayer *_shape;
    CGFloat _top, _bottom, _lit;   // the corners as they are drawn; how far it is chosen, 0…1
}
- (instancetype)initWithTitle:(NSString *)title detail:(NSString *)detail lead:(UIView *)lead { return [self initWithTitle:title detail:detail lead:lead middle:NO]; }
- (instancetype)initInMiddle:(NSString *)title { return [self initWithTitle:title detail:nil lead:nil middle:YES]; }
- (instancetype)initWithTitle:(NSString *)title detail:(NSString *)detail lead:(UIView *)lead middle:(BOOL)middle {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _lead = lead;
    _size = 16;
    _first = _last = YES;
    _top = _bottom = 20;
    _shape = [CAShapeLayer layer];
    self.layer.mask = _shape;
    _name = [UILabel new];
    _name.text = title;
    _name.numberOfLines = 0;
    _detail = detail.length ? [UILabel new] : nil;
    _detail.text = detail;
    _detail.numberOfLines = 0;
    _tick = [[UIImageView alloc] initWithImage:[UIImage cld_glyph:@"checkmark" box:24]];
    UIStackView *words = [[UIStackView alloc] initWithArrangedSubviews:_detail ? @[_name, _detail] : @[_name]];
    words.axis = UILayoutConstraintAxisVertical;
    words.spacing = 2;
    for (UIView *v in lead ? @[words, _tick, lead] : @[words, _tick]) {
        v.translatesAutoresizingMaskIntoConstraints = NO;
        v.userInteractionEnabled = NO;
        [self addSubview:v];
    }
    [NSLayoutConstraint activateConstraints:@[
        [self.heightAnchor constraintGreaterThanOrEqualToConstant:_detail ? 72 : 56],
        [words.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        [words.topAnchor constraintGreaterThanOrEqualToAnchor:self.topAnchor constant:10],
        [words.bottomAnchor constraintLessThanOrEqualToAnchor:self.bottomAnchor constant:-10],
        [_tick.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        [_tick.widthAnchor constraintEqualToConstant:24],
        [_tick.heightAnchor constraintEqualToConstant:24],
    ]];
    if (middle) {
        _name.textAlignment = NSTextAlignmentCenter;
        [NSLayoutConstraint activateConstraints:@[
            [words.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:44],
            [words.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-44],
            [_tick.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:14],
        ]];
    } else {
        if (lead) [NSLayoutConstraint activateConstraints:@[
            [lead.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:16],
            [lead.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        ]];
        [NSLayoutConstraint activateConstraints:@[
            lead ? [words.leadingAnchor constraintEqualToAnchor:lead.trailingAnchor constant:14] : [words.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:20],
            [words.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-52],
            [_tick.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-16],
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
- (CGFloat)restTop { return _chosen ? 28 : _first ? 20 : 4; }
- (CGFloat)restBottom { return _chosen ? 28 : _last ? 20 : 4; }
- (void)setFirst:(BOOL)first { if (_first == first) return; _first = first; _top = [self restTop]; [self shape]; }
- (void)setLast:(BOOL)last { if (_last == last) return; _last = last; _bottom = [self restBottom]; [self shape]; }
- (void)shape {
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    CGFloat most = self.bounds.size.height / 2;
    const CGFloat c[4] = { MIN(most, _top), MIN(most, _top), MIN(most, _bottom), MIN(most, _bottom) };
    _shape.path = CLDFourCorners(self.bounds, c).CGPath;
    [CATransaction commit];
}
- (void)layoutSubviews { [super layoutSubviews]; [self shape]; }
- (void)setChosen:(BOOL)chosen { [self setChosen:chosen animated:NO]; }
- (void)setChosen:(BOOL)chosen animated:(BOOL)animated {
    _chosen = chosen;
    self.accessibilityTraits = UIAccessibilityTraitButton | (chosen ? UIAccessibilityTraitSelected : 0);
    if (!animated || !self.window) {
        for (NSString *k in @[@"top", @"bottom", @"lit"]) CLDMotionStop(self, k);
        _lit = chosen; _top = [self restTop]; _bottom = [self restBottom];
        [self shape];
        [self cldRetheme];
        return;
    }
    __weak CLDM3Choice *ws = self;
    CLDSpringTo(self, @"top", CLDSpringFast, _top, [self restTop], ^(CGFloat v) { CLDM3Choice *me = ws; if (me) { me->_top = MAX(0, v); [me shape]; } }, nil);
    CLDSpringTo(self, @"bottom", CLDSpringFast, _bottom, [self restBottom], ^(CGFloat v) { CLDM3Choice *me = ws; if (me) { me->_bottom = MAX(0, v); [me shape]; } }, nil);
    CLDSpringTo(self, @"lit", CLDSpringEffect, _lit, chosen, ^(CGFloat v) { CLDM3Choice *me = ws; if (me) { me->_lit = MAX(0, MIN(1, v)); [me cldRetheme]; } }, nil);
}
- (void)cldRetheme {
    CLDTheme *t = CLDTheme.shared;
    _name.font = [t menuFontOfSize:_size weight:_chosen ? UIFontWeightMedium : UIFontWeightRegular];
    _detail.font = [t menuFontOfSize:14 weight:UIFontWeightRegular];
    UIColor *on = Role(CLDRoleOnContainer);
    self.backgroundColor = CLDBentoMix(Role(CLDRoleSheetRow), Role(CLDRolePrimaryContainer), _lit);
    _name.textColor = CLDBentoMix(_danger ? CLDM3Danger() : Role(CLDRoleOnSurface), on, _lit);
    _detail.textColor = CLDBentoMix(Role(CLDRoleOnSurfaceVariant), on, _lit);
    self.waveInk = _danger ? CLDM3Danger() : Role(CLDRolePrimary);
    _tick.tintColor = on;
    _tick.alpha = _lit;
    if ([_lead isKindOfClass:UIImageView.class] && ((UIImageView *)_lead).image.renderingMode == UIImageRenderingModeAlwaysTemplate)
        _lead.tintColor = CLDBentoMix(_danger ? CLDM3Danger() : Role(CLDRolePrimary), on, _lit);
}
@end
