// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// CLDSheet — see header. Floating card that springs up from the bottom,
// rows fade in staggered, drag down / tap outside to close.
#import "CLDField.h"
#import "CLDTouch.h"
#import "CLDRowView.h"
#import "CLDGlyph.h"
#import <objc/runtime.h>
#import "CLDLoc.h"
#import "CLDDotFont.h"
#import "CLDSheet.h"
#import "CLDTheme.h"
#import "CLDSurfaceView.h"
#import "CLDHostTheme.h"
#import "CLDM3Foot.h"
#import "CLDM3Motion.h"
#import "CLDBento.h"

// 23.12 (the design package, frames 07 and 20): Material 3's panels by CLDM3Foot
static BOOL CLDMd(void) { return CLDTheme.shared.design == CLDDesignMaterial; }

// ---- block target/action (controls keep their blocks alive) ----

@interface CLDBlockTarget : NSObject
@property (nonatomic, copy) void (^block)(id sender);
@end
@implementation CLDBlockTarget
- (void)fire:(id)sender { if (self.block) self.block(sender); }
@end

static char kCLDTargetsKey;

// Blocks must use `sender`, never capture the control itself (retain cycle).
static void CLDOn(UIControl *c, UIControlEvents ev, void (^block)(id sender)) {
    CLDBlockTarget *t = [CLDBlockTarget new];
    t.block = block;
    NSMutableArray *keep = objc_getAssociatedObject(c, &kCLDTargetsKey);
    if (!keep) {
        keep = [NSMutableArray array];
        objc_setAssociatedObject(c, &kCLDTargetsKey, keep, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [keep addObject:t];
    [c addTarget:t action:@selector(fire:) forControlEvents:ev];
}

static UIColor *CLDRowFill(void) {
    CLDTheme *t = CLDTheme.shared;
    return t.usesBlur ? [UIColor colorWithWhite:1 alpha:0.07] : t.surface2;
}

// ---- row ----

@interface CLDSheetRow : UIControl
@property (nonatomic, strong, readonly) UIView *fill;
@property (nonatomic, strong, readonly) UILabel *label;
@property (nonatomic, strong, readonly) UIView *trailing;
@property (nonatomic) BOOL first, last;   // Material 3: where it stands among the rows around it
- (instancetype)initWithTitle:(NSString *)title lead:(UIView *)lead trailing:(UIView *)trailing;
@end

@implementation CLDSheetRow {
    CGFloat _give;   // how far the corners have gone to the held shape
}
- (instancetype)initWithTitle:(NSString *)title lead:(UIView *)lead trailing:(UIView *)trailing {
    if ((self = [super initWithFrame:CGRectZero])) {
        CLDTheme *t = CLDTheme.shared;
        _fill = [UIView new];
        _fill.backgroundColor = CLDRowFill();
        _fill.layer.cornerRadius = 14;
        _fill.layer.cornerCurve = kCACornerCurveContinuous;
        _fill.userInteractionEnabled = NO;
        _fill.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_fill];

        _label = [UILabel new];
        _label.text = title;
        _label.font = [t menuFontOfSize:16 weight:UIFontWeightMedium];
        _label.textColor = t.textPrimary;
        _label.numberOfLines = 2;
        _trailing = trailing;

        NSMutableArray *parts = [NSMutableArray array];
        if (lead) [parts addObject:lead];
        [parts addObject:_label];
        if (trailing) [parts addObject:trailing];
        UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:parts];
        row.alignment = UIStackViewAlignmentCenter;
        row.spacing = 12;
        row.userInteractionEnabled = NO;
        row.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:row];
        [_label setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];

        [NSLayoutConstraint activateConstraints:@[
            [_fill.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [_fill.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
            [_fill.topAnchor constraintEqualToAnchor:self.topAnchor],
            [_fill.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
            [row.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:16],
            [row.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-14],
            [row.topAnchor constraintEqualToAnchor:self.topAnchor constant:12],
            [row.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-12],
            [self.heightAnchor constraintGreaterThanOrEqualToConstant:52],
        ]];
        self.isAccessibilityElement = YES;
        self.accessibilityLabel = title;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        if (CLDMd()) {
            _fill.layer.cornerRadius = 0;
            _fill.layer.mask = [CAShapeLayer layer];
            _first = _last = YES;
            _label.font = [t menuFontOfSize:16 weight:UIFontWeightRegular];
            _label.numberOfLines = 0;
            CLDWear(_fill, CLDRoleSheetRow, -1);
            CLDWear(_label, -1, CLDRoleOnSurface);
            [self.heightAnchor constraintGreaterThanOrEqualToConstant:56].active = YES;
        }
    }
    return self;
}
- (void)setFirst:(BOOL)f { if (_first != f) { _first = f; [self setNeedsLayout]; } }
- (void)setLast:(BOOL)l { if (_last != l) { _last = l; [self setNeedsLayout]; } }
- (void)layoutSubviews {
    [super layoutSubviews];
    CAShapeLayer *m = (CAShapeLayer *)_fill.layer.mask;
    if (!m) return;
    [self shape];
}
- (void)shape {
    CGFloat a = _first ? 20 : 4, b = _last ? 20 : 4;
    a = MAX(0, a + (16 - a) * _give);
    b = MAX(0, b + (16 - b) * _give);
    const CGFloat c[4] = { a, a, b, b };
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    ((CAShapeLayer *)_fill.layer.mask).path = CLDFourCorners(self.bounds, c).CGPath;
    [CATransaction commit];
}
- (void)setHighlighted:(BOOL)h {
    [super setHighlighted:h];
    if (CLDMd()) {
        if (!CLDMenuCalm()) {
            CLDSpringRun(CLDSpringFast, ^{ self.transform = h ? CGAffineTransformMakeScale(0.985, 0.985) : CGAffineTransformIdentity; }, nil);
            __weak CLDSheetRow *ws = self;
            CLDSpringTo(self, @"shape", CLDSpringFast, _give, h ? 1 : 0, ^(CGFloat p) { CLDSheetRow *me = ws; if (me) { me->_give = p; [me shape]; } }, nil);
        }
        CLDWear(_fill, h ? CLDRoleContainerHigh : CLDRoleSheetRow, -1);
        return;
    }
    [UIView animateWithDuration:h ? 0.12 : 0.3 delay:0 usingSpringWithDamping:0.7 initialSpringVelocity:0
                        options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
        self.transform = h ? CGAffineTransformMakeScale(0.98, 0.98) : CGAffineTransformIdentity;
        self->_fill.alpha = h ? 0.65 : 1;
    } completion:nil];
}
@end

// Scrolling may start on a row (UIScrollView refuses to cancel UIControls by default).
@interface CLDSheetScroll : CLDTouchScroll
@end
@implementation CLDSheetScroll
- (BOOL)touchesShouldCancelInContentView:(UIView *)view { return ![view isKindOfClass:UISlider.class]; }
@end

static UIButton *CLDPrimaryButton(NSString *title) {
    CLDTheme *t = CLDTheme.shared;
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:title forState:UIControlStateNormal];
    [b setTitleColor:t.controlOnFg forState:UIControlStateNormal];
    b.titleLabel.font = [t menuFontOfSize:16 weight:UIFontWeightSemibold];
    b.backgroundColor = t.controlOn;
    // 21.12 («Небо 02», PNG 03 / 04): Material 3's filled button is a full pill
    b.layer.cornerRadius = t.design == CLDDesignNothing ? 12 : 26;
    b.layer.cornerCurve = kCACornerCurveContinuous;
    [b.heightAnchor constraintEqualToConstant:52].active = YES;
    if (CLDMd()) CLDM3DressButton(b, YES);
    return b;
}

// ---- secondary (grey) button ----

static UIButton *CLDSecondaryButton(NSString *title) {
    CLDTheme *t = CLDTheme.shared;
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:title forState:UIControlStateNormal];
    [b setTitleColor:t.textPrimary forState:UIControlStateNormal];
    b.titleLabel.font = [t menuFontOfSize:16 weight:UIFontWeightSemibold];
    b.backgroundColor = CLDRowFill();
    b.layer.cornerRadius = 16;
    b.layer.cornerCurve = kCACornerCurveContinuous;
    [b.heightAnchor constraintEqualToConstant:52].active = YES;
    if (CLDMd()) CLDM3DressButton(b, NO);
    return b;
}

// ---- photo grid ----

@interface CLDPhotoTile : UIControl
@property (nonatomic, strong) UIImageView *image;
@property (nonatomic, strong) UIView *check;
@property (nonatomic, strong) UIImageView *tick;
@property (nonatomic, strong) UILabel *number;
@property (nonatomic) BOOL picked;
@end

@implementation CLDPhotoTile
- (instancetype)initWithNumber:(NSUInteger)n {
    if ((self = [super initWithFrame:CGRectZero])) {
        CLDTheme *t = CLDTheme.shared;
        self.layer.cornerRadius = 14;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.clipsToBounds = YES;
        self.backgroundColor = CLDRowFill();
        _image = [UIImageView new];
        _image.contentMode = UIViewContentModeScaleAspectFill;
        _image.clipsToBounds = YES;
        _image.userInteractionEnabled = NO;
        _image.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_image];
        _check = [UIView new];
        _check.layer.cornerRadius = 12;
        _check.layer.borderWidth = 2;
        _check.layer.borderColor = UIColor.whiteColor.CGColor;
        _check.userInteractionEnabled = NO;
        _check.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_check];
        _tick = [[UIImageView alloc] initWithImage:[UIImage cld_symbol:@"checkmark" size:11 weight:UIImageSymbolWeightBold]];
        _tick.tintColor = t.bg;
        _tick.contentMode = UIViewContentModeCenter;
        _tick.translatesAutoresizingMaskIntoConstraints = NO;
        [_check addSubview:_tick];
        _number = [UILabel new];
        _number.text = [NSString stringWithFormat:@"%lu", (unsigned long)n];
        _number.font = [t menuFontOfSize:12 weight:UIFontWeightBold];
        _number.textColor = UIColor.whiteColor;
        _number.shadowColor = [UIColor colorWithWhite:0 alpha:0.6];
        _number.shadowOffset = CGSizeMake(0, 1);
        _number.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_number];
        [NSLayoutConstraint activateConstraints:@[
            [_image.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [_image.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
            [_image.topAnchor constraintEqualToAnchor:self.topAnchor],
            [_image.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
            [_check.topAnchor constraintEqualToAnchor:self.topAnchor constant:7],
            [_check.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-7],
            [_check.widthAnchor constraintEqualToConstant:24],
            [_check.heightAnchor constraintEqualToConstant:24],
            [_tick.centerXAnchor constraintEqualToAnchor:_check.centerXAnchor],
            [_tick.centerYAnchor constraintEqualToAnchor:_check.centerYAnchor],
            [_number.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:9],
            [_number.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-6],
            [self.heightAnchor constraintEqualToAnchor:self.widthAnchor multiplier:4.0 / 3.0],
        ]];
        self.isAccessibilityElement = YES;
        self.accessibilityLabel = [NSString stringWithFormat:CLDL(@"Фото %lu"), (unsigned long)n];
        [self applyPicked:NO animated:NO];
    }
    return self;
}
- (void)applyPicked:(BOOL)on animated:(BOOL)animated {
    _picked = on;
    CLDTheme *t = CLDTheme.shared;
    void (^apply)(void) = ^{
        self->_check.backgroundColor = on ? t.menuAccent : [UIColor colorWithWhite:0 alpha:0.28];
        self->_check.layer.borderColor = (on ? t.menuAccent : UIColor.whiteColor).CGColor;
        self->_tick.alpha = on ? 1 : 0;
        self->_image.alpha = on ? 1 : 0.82;
        self.layer.borderWidth = on ? 3 : 0;
        self.layer.borderColor = t.menuAccent.CGColor;
        self.transform = on ? CGAffineTransformMakeScale(0.96, 0.96) : CGAffineTransformIdentity;
    };
    self.accessibilityTraits = UIAccessibilityTraitButton | (on ? UIAccessibilityTraitSelected : 0);
    if (!animated) { apply(); return; }
    CLDMove(CLDSpringFast, 0.35, 0.7, apply, nil);
}
@end

static NSCache<NSString *, UIImage *> *CLDThumbCache(void) {
    static NSCache *c;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ c = [NSCache new]; c.countLimit = 60; });
    return c;
}

static void CLDLoadThumb(NSString *url, UIImageView *into) {
    UIImage *hit = url ? [CLDThumbCache() objectForKey:url] : nil;
    if (hit) { into.image = hit; return; }
    NSURL *u = url ? [NSURL URLWithString:url] : nil;
    if (!u) return;
    __weak UIImageView *w = into;
    [[NSURLSession.sharedSession dataTaskWithURL:u completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        UIImage *img = d ? [UIImage imageWithData:d] : nil;
        if (img && (img.size.width > 360 || img.size.height > 360)) {
            CGFloat k = 360.0 / MAX(img.size.width, img.size.height);
            img = [img imageByPreparingThumbnailOfSize:CGSizeMake(img.size.width * k, img.size.height * k)] ?: img;
        }
        if (!img) return;
        [CLDThumbCache() setObject:img forKey:url];
        dispatch_async(dispatch_get_main_queue(), ^{
            UIImageView *iv = w;
            if (!iv) return;
            iv.alpha = 0;
            iv.image = img;
            [UIView animateWithDuration:0.25 animations:^{ iv.alpha = 1; }];
        });
    }] resume];
}

// ---- sheet ----

typedef void (^CLDSheetFill)(CLDSheet *sheet, UIStackView *body);

@interface CLDSheet () <UIGestureRecognizerDelegate>
+ (void)showOptionsFrom:(UIViewController *)host title:(NSString *)title options:(NSArray<NSString *> *)options
               swatches:(NSArray<UIColor *> *)swatches images:(NSArray<UIImage *> *)images
               selected:(NSInteger)selected onPick:(void (^)(NSInteger))onPick;
@end

BOOL (^CLDSheetSay)(UIViewController *, NSString *, NSString *);
// A one-button message that only acknowledges (no action behind the button).
static BOOL CLDSheetIsAck(NSString *a) {
    for (NSString *w in @[@"Понятно", @"OK", @"Ок", @"Хорошо", @"Закрыть", @"Got it", @"Close"])
        if ([a isEqualToString:CLDL(w)] || [a isEqualToString:w]) return YES;
    return NO;
}

@interface CLDNtRadio : UIView
@property (nonatomic) BOOL on;
@property (nonatomic, strong) UIColor *ink;
@end
@implementation CLDNtRadio
- (instancetype)init {
    if ((self = [super initWithFrame:CGRectMake(0, 0, 26, 26)])) { self.backgroundColor = UIColor.clearColor; self.userInteractionEnabled = NO; }
    return self;
}
- (void)setOn:(BOOL)on { _on = on; [self setNeedsDisplay]; }
- (void)setInk:(UIColor *)ink { _ink = ink; [self setNeedsDisplay]; }
- (void)drawRect:(CGRect)r {
    [(self.ink ?: UIColor.whiteColor) set];
    UIBezierPath *ring = [UIBezierPath bezierPathWithOvalInRect:CGRectInset(self.bounds, 1.5, 1.5)];
    ring.lineWidth = 2;
    [ring stroke];
    if (self.on) [[UIBezierPath bezierPathWithOvalInRect:CGRectInset(self.bounds, 6.5, 6.5)] fill];
}
@end

@implementation CLDSheet {
    NSString *_titleText, *_subtitleText;
    UIView *_dim;
    CLDSurfaceView *_card;
    UIScrollView *_scroll;
    UIStackView *_body;
    UIView *_footer;
    NSLayoutConstraint *_cardBottom, *_foot;   // _foot: Material 3's last content over the screen's edge
    CLDM3Foot *_md;
    CGFloat _keyboard;
    BOOL _closing, _shown;
    CLDSheetFill _fill;
    void (^_onAppear)(void);
}

+ (instancetype)sheetWithTitle:(NSString *)title subtitle:(NSString *)subtitle fill:(CLDSheetFill)fill {
    CLDSheet *s = [self new];
    s->_titleText = title;
    s->_subtitleText = subtitle;
    s->_fill = [fill copy];
    s.modalPresentationStyle = UIModalPresentationOverFullScreen;
    return s;
}

- (BOOL)isClosing { return _closing; }

// 0.84 (owner: «при выборе своего цвета / смене иконки всё зависает»): a sheet opened from another
// sheet's pick was put ON that sheet, which then closed — and UIKit dismissed what sat on top of it
// instead, leaving an invisible sheet over the whole screen. A new sheet now waits until a closing
// one is really gone and is presented from what is under it.
- (void)presentFrom:(UIViewController *)host {
    [self presentFrom:host attempt:0];
}
- (void)presentFrom:(UIViewController *)host attempt:(int)n {
    UIViewController *top = host;
    while (top.presentedViewController && !top.presentedViewController.isBeingDismissed) top = top.presentedViewController;
    BOOL busy = ([top isKindOfClass:CLDSheet.class] && ((CLDSheet *)top)->_closing) || top.isBeingDismissed || top.isBeingPresented;
    if (busy && n < 25) {
        __weak UIViewController *wh = host;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.08 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIViewController *h = wh;
            if (h) [self presentFrom:h attempt:n + 1];
        });
        return;
    }
    [top presentViewController:self animated:NO completion:nil];
}

- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }

- (void)viewDidLoad {
    [super viewDidLoad];
    CLDTheme *t = CLDTheme.shared;
    UIView *v = self.view;
    v.backgroundColor = UIColor.clearColor;

    _dim = [[UIView alloc] initWithFrame:v.bounds];
    _dim.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _dim.backgroundColor = [UIColor colorWithWhite:0 alpha:t.design == CLDDesignGlass ? 0.22 : t.nothingLight || t.menuLight ? 0.3 : 0.5];
    _dim.alpha = 0;
    [_dim addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dimTapped)]];
    [v addSubview:_dim];

    BOOL md = CLDMd();
    _card = [[CLDSurfaceView alloc] initWithRadius:t.design == CLDDesignNothing ? 20 : t.design == CLDDesignGlass ? 34 : md ? 0 : 30];
    _card.elevated = !md;
    _card.bare = md;
    _card.translatesAutoresizingMaskIntoConstraints = NO;
    _card.accessibilityViewIsModal = YES;
    [v addSubview:_card];
    UIView *c = _card.contentView;
    if (md) CLDM3Ground(c);

    UIView *grabber = [UIView new];
    grabber.backgroundColor = t.design == CLDDesignNothing ? [t.textPrimary colorWithAlphaComponent:0.3] : [t veil:0.22];
    grabber.layer.cornerRadius = 2.5;
    grabber.translatesAutoresizingMaskIntoConstraints = NO;
    [c addSubview:grabber];

    UILabel *title = [UILabel new];
    title.text = _titleText;
    title.font = [t menuTitleOfSize:t.design == CLDDesignNothing ? 16 : 19 weight:UIFontWeightSemibold];
    if (t.design == CLDDesignNothing) title.text = _titleText.uppercaseString;   // Nothing: system-label caps
    title.textColor = t.textPrimary;
    title.numberOfLines = 2;
    title.accessibilityTraits = UIAccessibilityTraitHeader;
    title.translatesAutoresizingMaskIntoConstraints = NO;
    // 21.12 (Nothing mockups): the heading in the dot-matrix capitals, Cyrillic included
    if (t.design == CLDDesignNothing && CLDDotCovers(_titleText)) {
        NSTextAttachment *att = [NSTextAttachment new];
        UIImage *dots = CLDDotText(_titleText, 15, t.textPrimary, YES);
        att.image = dots;
        att.bounds = CGRectMake(0, -1, dots.size.width, dots.size.height);
        title.attributedText = [NSAttributedString attributedStringWithAttachment:att];
        title.accessibilityLabel = _titleText;
    }
    [c addSubview:title];
    if (md) CLDM3HeadWords(title, nil);

    UIView *above = title;
    if (_subtitleText.length) {
        UILabel *sub = [UILabel new];
        sub.text = _subtitleText;
        sub.font = [t menuFontOfSize:13 weight:UIFontWeightRegular];
        sub.textColor = t.textMuted;
        sub.numberOfLines = 0;
        sub.translatesAutoresizingMaskIntoConstraints = NO;
        if (md) CLDM3HeadWords(nil, sub);
        [c addSubview:sub];
        [NSLayoutConstraint activateConstraints:@[
            [sub.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:4],
            [sub.leadingAnchor constraintEqualToAnchor:c.leadingAnchor constant:md ? 24 : 22],
            [sub.trailingAnchor constraintEqualToAnchor:c.trailingAnchor constant:md ? -24 : -22],
        ]];
        above = sub;
    }

    _scroll = [CLDSheetScroll new];
    _scroll.delaysContentTouches = NO;
    _scroll.alwaysBounceVertical = NO;
    _scroll.showsVerticalScrollIndicator = NO;
    _scroll.translatesAutoresizingMaskIntoConstraints = NO;
    [c addSubview:_scroll];

    _body = [UIStackView new];
    _body.axis = UILayoutConstraintAxisVertical;
    _body.spacing = 8;
    _body.translatesAutoresizingMaskIntoConstraints = NO;
    [_scroll addSubview:_body];

    // 2.1.48 (owner: «убери все панели, которые выходят снизу … замени на более минимальный вариант Material 3, и чтобы он был
    // посередине экрана, как при нажатии на бейдж»): every sheet is a dialog in the middle of the screen now (lifted by half
    // the keyboard when one is up), no grabber, no drag; it comes in by scale and fade.
    // 18.12 (owner, Saved 326945: «везде убери такие плашки по середине, кроме нажатия на бейджи, сделай их менее слопными и
    // поставь снизу экрана»): the dialog sits at the screen's foot — 8 pt from the sides and from the safe area's foot,
    // above the keyboard when one is up — and rises from below.
    // Material 3 (23.12): from edge to edge, down to the screen's foot.
    NSLayoutConstraint *width = [_card.widthAnchor constraintEqualToAnchor:v.widthAnchor constant:md ? 0 : -16];
    width.priority = UILayoutPriorityDefaultHigh;
    NSLayoutConstraint *fit = [_scroll.heightAnchor constraintEqualToAnchor:_body.heightAnchor];
    fit.priority = UILayoutPriorityDefaultHigh;
    _cardBottom = md ? [_card.bottomAnchor constraintEqualToAnchor:v.bottomAnchor]
                     : [_card.bottomAnchor constraintEqualToAnchor:v.safeAreaLayoutGuide.bottomAnchor constant:-8];
    [NSLayoutConstraint activateConstraints:@[
        [_card.centerXAnchor constraintEqualToAnchor:v.centerXAnchor],
        [_card.leadingAnchor constraintGreaterThanOrEqualToAnchor:v.leadingAnchor constant:md ? 0 : 8],
        [_card.widthAnchor constraintLessThanOrEqualToConstant:md ? 640 : 560],
        width, _cardBottom,
        [_card.topAnchor constraintGreaterThanOrEqualToAnchor:v.safeAreaLayoutGuide.topAnchor constant:10],

        [grabber.topAnchor constraintEqualToAnchor:c.topAnchor constant:8],
        [grabber.centerXAnchor constraintEqualToAnchor:c.centerXAnchor],
        [grabber.widthAnchor constraintEqualToConstant:38],
        [grabber.heightAnchor constraintEqualToConstant:5],

        [title.topAnchor constraintEqualToAnchor:c.topAnchor constant:md ? 36 : 24],
        [title.leadingAnchor constraintEqualToAnchor:c.leadingAnchor constant:md ? 24 : 22],
        [title.trailingAnchor constraintEqualToAnchor:c.trailingAnchor constant:md ? -24 : -22],

        [_scroll.topAnchor constraintEqualToAnchor:above.bottomAnchor constant:14],
        [_scroll.leadingAnchor constraintEqualToAnchor:c.leadingAnchor constant:md ? 16 : 12],
        [_scroll.trailingAnchor constraintEqualToAnchor:c.trailingAnchor constant:md ? -16 : -12],
        fit,
        [_scroll.heightAnchor constraintLessThanOrEqualToAnchor:v.heightAnchor multiplier:0.62],

        [_body.leadingAnchor constraintEqualToAnchor:_scroll.contentLayoutGuide.leadingAnchor],
        [_body.trailingAnchor constraintEqualToAnchor:_scroll.contentLayoutGuide.trailingAnchor],
        [_body.topAnchor constraintEqualToAnchor:_scroll.contentLayoutGuide.topAnchor],
        [_body.bottomAnchor constraintEqualToAnchor:_scroll.contentLayoutGuide.bottomAnchor],
        [_body.widthAnchor constraintEqualToAnchor:_scroll.frameLayoutGuide.widthAnchor],
    ]];

    if (_fill) { _fill(self, _body); _fill = nil; }

    if (_footer) {
        _footer.translatesAutoresizingMaskIntoConstraints = NO;
        [c addSubview:_footer];
        [NSLayoutConstraint activateConstraints:@[
            [_footer.topAnchor constraintEqualToAnchor:_scroll.bottomAnchor constant:!md ? 12 : _body.arrangedSubviews.count ? 16 : 4],
            [_footer.leadingAnchor constraintEqualToAnchor:c.leadingAnchor constant:md ? 16 : 12],
            [_footer.trailingAnchor constraintEqualToAnchor:c.trailingAnchor constant:md ? -16 : -12],
        ]];
        _foot = [_footer.bottomAnchor constraintEqualToAnchor:c.bottomAnchor constant:-16];
    } else {
        _foot = [_scroll.bottomAnchor constraintEqualToAnchor:c.bottomAnchor constant:-14];
    }
    _foot.active = YES;

    grabber.hidden = YES;
    if (md) {
        __weak CLDSheet *ws = self;
        _md = [[CLDM3Foot alloc] initWithDim:_dim card:_card scroll:_scroll close:^{ [ws closeThen:nil]; }];
        CLDHostThemeKeep(v);
    }

    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(keyboardWillChange:)
                                               name:UIKeyboardWillChangeFrameNotification object:nil];
}

- (void)updateGap {
    CGFloat sab = self.view.safeAreaInsets.bottom;
    if (_md) {
        _cardBottom.constant = -_keyboard;
        _foot.constant = -(_keyboard > 0 ? 16 : sab + 16);
        return;
    }
    _cardBottom.constant = _keyboard > 0 ? -(MAX(0, _keyboard - sab) + 8) : -8;
}

- (void)viewSafeAreaInsetsDidChange {
    [super viewSafeAreaInsetsDidChange];
    [self updateGap];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (_md) [self groupRows];
    // Scroll only when the content really overflows — no rubber-banding otherwise.
    _scroll.scrollEnabled = _scroll.contentSize.height > _scroll.bounds.size.height + 1;
}

// Material 3: rows that follow one another are one shape, 2 apart.
- (void)groupRows {
    NSMutableArray<UIView *> *seen = [NSMutableArray array];
    for (UIView *v in _body.arrangedSubviews) if (!v.hidden) [seen addObject:v];
    BOOL (^row)(NSInteger) = ^BOOL(NSInteger i) {
        if (i < 0 || i >= (NSInteger)seen.count) return NO;
        return [seen[(NSUInteger)i] isKindOfClass:CLDSheetRow.class] || [seen[(NSUInteger)i] isKindOfClass:CLDM3Choice.class];
    };
    for (NSInteger i = 0; i < (NSInteger)seen.count; i++) {
        if (!row(i)) continue;
        CLDM3Choice *v = (CLDM3Choice *)seen[(NSUInteger)i];   // both kinds have the two
        v.first = !row(i - 1);
        v.last = !row(i + 1);
        if ([_body customSpacingAfterView:v] != (v.last ? UIStackViewSpacingUseDefault : 2)) [_body setCustomSpacing:v.last ? UIStackViewSpacingUseDefault : 2 afterView:v];
    }
}
- (void)keyboardWillChange:(NSNotification *)n {
    if (_closing) return;
    CGRect end = [self.view convertRect:[n.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue] fromView:nil];
    _keyboard = MAX(0, CGRectGetMaxY(self.view.bounds) - CGRectGetMinY(end));
    [self updateGap];
    if (!_shown) return;
    double dur = [n.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
    NSUInteger curve = [n.userInfo[UIKeyboardAnimationCurveUserInfoKey] unsignedIntegerValue];
    [UIView animateWithDuration:dur > 0 ? dur : 0.25 delay:0
                        options:(curve << 16) | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{ [self.view layoutIfNeeded]; } completion:nil];
}

// 0.86 (owner: «если поставить Nothing-дизайн, то при повторном нажатии „Дизайн-система“ там не будет
// никаких вкладок, и всё зависает»): -viewWillAppear: hides every row (alpha 0) for the cascade, but only
// the Material branch brought them — and the dim — back. Under Nothing / Liquid Glass the card came up
// EMPTY, and alpha-0 rows and dim take no touches, so the sheet could be neither used nor closed.
// Every design now reveals the rows and the dim; only the motion differs.
- (void)revealRowsSpring:(BOOL)spring step:(NSTimeInterval)step duration:(NSTimeInterval)duration {
    [UIView animateWithDuration:0.25 animations:^{ self->_dim.alpha = 1; }];
    NSInteger i = 0;
    for (UIView *row in _body.arrangedSubviews) {
        NSTimeInterval delay = 0.05 + step * MIN(i, 10);
        void (^show)(void) = ^{ row.alpha = 1; row.transform = CGAffineTransformIdentity; };
        if (spring)
            [UIView animateWithDuration:duration delay:delay usingSpringWithDamping:0.8 initialSpringVelocity:0
                                options:UIViewAnimationOptionAllowUserInteraction animations:show completion:nil];
        else
            [UIView animateWithDuration:duration delay:delay options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseOut
                             animations:show completion:nil];
        i++;
    }
}

// Distance that puts the card's top edge just below the screen.
- (CGFloat)offscreenOffset {
    CGFloat top = _card.center.y - _card.bounds.size.height / 2;   // ignores the current transform
    return CGRectGetHeight(self.view.bounds) - top + 24;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if (_shown) return;
    [self updateGap];
    [self.view layoutIfNeeded];
    if (_md) { [_md hide]; return; }
    if (NO /* 2.1.31: Reduce Motion does not change the mod (owner) */) { _card.alpha = 0; return; }
    _card.transform = CGAffineTransformMakeTranslation(0, [self offscreenOffset]);
    for (UIView *row in _body.arrangedSubviews) {
        row.alpha = 0;
        row.transform = CGAffineTransformMakeTranslation(0, 14);
    }
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (_shown) return;
    _shown = YES;
    [self.view layoutIfNeeded];
    if (_md) [_md rise:nil];
    else if (NO /* 2.1.31: Reduce Motion does not change the mod (owner) */) {
        [UIView animateWithDuration:0.2 animations:^{ self->_card.alpha = 1; self->_dim.alpha = 1; }];
    } else if ((YES)) {
        // 18.12: every design: the dialog rises from below the screen on a soft spring.
        _card.transform = CGAffineTransformMakeTranslation(0, [self offscreenOffset]);
        _card.alpha = 1;
        [UIView animateWithDuration:0.5 delay:0 usingSpringWithDamping:0.86 initialSpringVelocity:0.3
                            options:UIViewAnimationOptionAllowUserInteraction
                         animations:^{ self->_card.transform = CGAffineTransformIdentity; } completion:nil];
        [UIView animateWithDuration:0.22 animations:^{ self->_card.alpha = 1; }];
        [self revealRowsSpring:NO step:0.025 duration:0.26];
    } else if (CLDTheme.shared.design == CLDDesignNothing) {
        // Nothing UI: a precise slide, no bounce.
        _card.transform = CGAffineTransformMakeTranslation(0, [self offscreenOffset]);
        [UIView animateWithDuration:0.34 delay:0 options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseOut
                         animations:^{ self->_card.transform = CGAffineTransformIdentity; } completion:nil];
        [self revealRowsSpring:NO step:0.02 duration:0.18];
    } else {
        _card.transform = CGAffineTransformMakeTranslation(0, [self offscreenOffset]);
        [UIView animateWithDuration:0.55 delay:0 usingSpringWithDamping:0.82 initialSpringVelocity:0.6
                            options:UIViewAnimationOptionAllowUserInteraction
                         animations:^{ self->_card.transform = CGAffineTransformIdentity; } completion:nil];
        [UIView animateWithDuration:0.3 animations:^{ self->_dim.alpha = 1; }];
        NSInteger i = 0;
        for (UIView *row in _body.arrangedSubviews) {
            [UIView animateWithDuration:0.45 delay:0.08 + 0.04 * MIN(i, 10) usingSpringWithDamping:0.8 initialSpringVelocity:0
                                options:UIViewAnimationOptionAllowUserInteraction
                             animations:^{ row.alpha = 1; row.transform = CGAffineTransformIdentity; } completion:nil];
            i++;
        }
    }
    UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, _card);
    if (_onAppear) { _onAppear(); _onAppear = nil; }
}

- (void)closeThen:(void (^)(void))then {
    if (_closing) return;
    _closing = YES;
    [self.view endEditing:YES];
    if (_md) { [_md leave:^{ [self dismissWhenFree:then attempt:0]; }]; return; }
    BOOL reduce = NO /* 2.1.31: Reduce Motion does not change the mod (owner) */;
    CGFloat off = [self offscreenOffset];
    [UIView animateWithDuration:0.26 delay:0
                        options:UIViewAnimationOptionCurveEaseIn | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
        if (reduce) self->_card.alpha = 0;
        else self->_card.transform = CGAffineTransformMakeTranslation(0, off);
        self->_dim.alpha = 0;
    } completion:^(BOOL finished) {
        [self dismissWhenFree:then attempt:0];
    }];
}

// Something got presented on top of this sheet meanwhile (a system alert — the app icon one —, a
// colour picker): dismissing now would dismiss THAT. This sheet stops taking touches and goes once
// the other one is closed.
- (void)dismissWhenFree:(void (^)(void))then attempt:(int)n {
    if (self.presentedViewController && n < 600) {
        self.view.userInteractionEnabled = NO;
        self.view.alpha = 0;
        __weak CLDSheet *ws = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [ws dismissWhenFree:then attempt:n + 1];
        });
        return;
    }
    [self dismissViewControllerAnimated:NO completion:then];
}

- (void)dimTapped { [self closeThen:nil]; }

- (BOOL)accessibilityPerformEscape { [self closeThen:nil]; return YES; }

// ---- drag to dismiss ----

- (void)pan:(UIPanGestureRecognizer *)g {
    if (_closing) return;
    CGFloat raw = [g translationInView:self.view].y;
    CGFloat h = MAX(_card.bounds.size.height, 1);
    switch (g.state) {
        case UIGestureRecognizerStateChanged: {
            CGFloat ty = raw >= 0 ? raw : -sqrt(-raw) * 2;   // rubber-band upwards
            _card.transform = CGAffineTransformMakeTranslation(0, ty);
            _dim.alpha = 1 - MIN(1, MAX(0, ty) / h) * 0.8;
            break;
        }
        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled: {
            CGFloat vy = [g velocityInView:self.view].y;
            if (g.state == UIGestureRecognizerStateEnded && (raw > h * 0.3 || vy > 900)) {
                [self closeThen:nil];
            } else {
                [UIView animateWithDuration:0.45 delay:0 usingSpringWithDamping:0.8 initialSpringVelocity:0
                                    options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
                                 animations:^{
                    self->_card.transform = CGAffineTransformIdentity;
                    self->_dim.alpha = 1;
                } completion:nil];
            }
            break;
        }
        default: break;
    }
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldReceiveTouch:(UITouch *)touch {
    for (UIView *v = touch.view; v && v != _card; v = v.superview) {
        if ([v isKindOfClass:UISlider.class] || [v isKindOfClass:CLDSealToggle.class] || [v isKindOfClass:UITextField.class]) return NO;
        if (v == _scroll && _scroll.scrollEnabled) return NO;
    }
    return YES;
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    if (![g isKindOfClass:UIPanGestureRecognizer.class]) return YES;
    CGPoint v = [(UIPanGestureRecognizer *)g velocityInView:self.view];
    return v.y > 0 && fabs(v.y) > fabs(v.x);
}

// ---- options ----

// 21.12 (~/Загрузки «всплывающие окна для nothing style»): a Nothing choice is a radio row — the chosen one white (ink on
// the dark theme) with dark words and a filled ring, the rest dark grey with an empty ring; nothing applies until «Применить».
static void CLDNtMark(CLDSheetRow *row, CLDNtRadio *radio, BOOL on, BOOL animated) {
    CLDTheme *t = CLDTheme.shared;
    UIColor *hi = t.textPrimary, *lo = t.surface2;   // white / #1C1C1C on the dark theme, the other way round on the light
    void (^apply)(void) = ^{
        row.fill.backgroundColor = on ? hi : lo;
        row.label.textColor = on ? t.bg : t.textPrimary;
    };
    radio.on = on;
    radio.ink = on ? t.bg : t.textPrimary;
    row.accessibilityTraits = UIAccessibilityTraitButton | (on ? UIAccessibilityTraitSelected : 0);
    if (!animated) { apply(); return; }
    CLDMove(CLDSpringEffect, 0.16, 1, apply, nil);
}
static void CLDMark(CLDSheetRow *row, BOOL on, BOOL animated) {
    CLDTheme *t = CLDTheme.shared;
    void (^apply)(void) = ^{
        row.fill.backgroundColor = on ? [t.controlOn colorWithAlphaComponent:t.design == CLDDesignNothing ? 0.10 : 0.16] : CLDRowFill();
        row.trailing.alpha = on ? 1 : 0;
        row.trailing.transform = on ? CGAffineTransformIdentity : CGAffineTransformMakeScale(0.4, 0.4);
    };
    row.accessibilityTraits = UIAccessibilityTraitButton | (on ? UIAccessibilityTraitSelected : 0);
    if (!animated) {
        apply();
        row.label.textColor = on ? t.controlOn : t.textPrimary;
        return;
    }
    CLDMove(CLDSpringFast, 0.45, 0.6, apply, nil);
    [UIView transitionWithView:row.label duration:0.2 options:UIViewAnimationOptionTransitionCrossDissolve
                    animations:^{ row.label.textColor = on ? t.controlOn : t.textPrimary; } completion:nil];
}

+ (void)showOptionsFrom:(UIViewController *)host title:(NSString *)title options:(NSArray<NSString *> *)options
                 images:(NSArray<UIImage *> *)images selected:(NSInteger)selected onPick:(void (^)(NSInteger))onPick {
    [self showOptionsFrom:host title:title options:options swatches:nil images:images selected:selected onPick:onPick];
}

+ (void)showOptionsFrom:(UIViewController *)host title:(NSString *)title options:(NSArray<NSString *> *)options
               swatches:(NSArray<UIColor *> *)swatches selected:(NSInteger)selected onPick:(void (^)(NSInteger))onPick {
    [self showOptionsFrom:host title:title options:options swatches:swatches images:nil selected:selected onPick:onPick];
}

+ (void)showOptionsFrom:(UIViewController *)host title:(NSString *)title options:(NSArray<NSString *> *)options
               swatches:(NSArray<UIColor *> *)swatches images:(NSArray<UIImage *> *)images
               selected:(NSInteger)selected onPick:(void (^)(NSInteger))onPick {
    void (^pick)(NSInteger) = [onPick copy];
    if (CLDTheme.shared.design == CLDDesignNothing) {   // 21.12: the Nothing mockups — choose, then «Применить» / «Отмена»
        CLDSheet *sheet = [self sheetWithTitle:title subtitle:nil fill:^(CLDSheet *s, UIStackView *body) {
            CLDTheme *t = CLDTheme.shared;
            __weak CLDSheet *ws = s;
            __block NSInteger current = selected;
            NSMutableArray<CLDSheetRow *> *rows = [NSMutableArray array];
            NSMutableArray<CLDNtRadio *> *radios = [NSMutableArray array];
            body.spacing = 6;
            [options enumerateObjectsUsingBlock:^(NSString *name, NSUInteger i, BOOL *stop) {
                CLDNtRadio *radio = [CLDNtRadio new];
                [radio.widthAnchor constraintEqualToConstant:26].active = YES;
                [radio.heightAnchor constraintEqualToConstant:26].active = YES;
                UIView *tail = nil;
                if (i < images.count && [images[i] isKindOfClass:UIImage.class]) {
                    UIImageView *pv = [[UIImageView alloc] initWithImage:images[i]];
                    pv.contentMode = UIViewContentModeScaleAspectFit;
                    [pv.widthAnchor constraintEqualToConstant:30].active = YES;
                    [pv.heightAnchor constraintEqualToConstant:30].active = YES;
                    tail = pv;
                } else if (i < swatches.count) {
                    tail = [UIView new];
                    tail.layer.name = @"cld.swatch";
                    tail.backgroundColor = swatches[i];
                    tail.layer.cornerRadius = 12;
                    [tail.widthAnchor constraintEqualToConstant:24].active = YES;
                    [tail.heightAnchor constraintEqualToConstant:24].active = YES;
                }
                CLDSheetRow *row = [[CLDSheetRow alloc] initWithTitle:name lead:radio trailing:tail];
                row.label.font = [t menuFontOfSize:17 weight:UIFontWeightBold];
                row.fill.layer.cornerRadius = 12;
                row.tag = (NSInteger)i;
                CLDNtMark(row, radio, (NSInteger)i == selected, NO);
                [rows addObject:row];
                [radios addObject:radio];
                CLDOn(row, UIControlEventTouchUpInside, ^(CLDSheetRow *sender) {
                    NSInteger idx = sender.tag;
                    if (idx == current) return;
                    if (current >= 0 && current < (NSInteger)rows.count) CLDNtMark(rows[current], radios[current], NO, YES);
                    CLDNtMark(sender, radios[idx], YES, YES);
                    current = idx;
                    CLDHapticSelect();
                });
                [body addArrangedSubview:row];
            }];
            UIButton *apply = CLDPrimaryButton(CLDL(@"Применить"));
            UIButton *cancel = CLDSecondaryButton(CLDL(@"Отмена"));
            for (UIButton *b in @[apply, cancel]) { b.layer.cornerRadius = 14; b.titleLabel.font = [t menuFontOfSize:17 weight:UIFontWeightBold]; }
            [apply addAction:[UIAction actionWithHandler:^(__unused UIAction *a) {
                CLDSheet *sh = ws;
                if (!sh || sh->_closing) return;
                NSInteger idx = current;
                [sh closeThen:^{ if (pick && idx >= 0) pick(idx); }];
            }] forControlEvents:UIControlEventTouchUpInside];
            [cancel addAction:[UIAction actionWithHandler:^(__unused UIAction *a) { [ws closeThen:nil]; }] forControlEvents:UIControlEventTouchUpInside];
            UIStackView *btns = [[UIStackView alloc] initWithArrangedSubviews:@[apply, cancel]];
            btns.distribution = UIStackViewDistributionFillEqually;
            btns.spacing = 10;
            [body addArrangedSubview:btns];
            [body setCustomSpacing:12 afterView:rows.lastObject ?: btns];
        }];
        [sheet presentFrom:host];
        return;
    }
    if (CLDMd()) {   // 23.12 (frame 20): tiles, the chosen one in the primary with the check; a tap chooses and closes
        [[self sheetWithTitle:title subtitle:nil fill:^(CLDSheet *s, UIStackView *body) {
            __weak CLDSheet *ws = s;
            __weak UIStackView *wb = body;
            [options enumerateObjectsUsingBlock:^(NSString *name, NSUInteger i, BOOL *stop) {
                UIView *lead = nil;
                if (i < images.count && [images[i] isKindOfClass:UIImage.class]) {
                    lead = [[UIImageView alloc] initWithImage:images[i]];
                    lead.contentMode = UIViewContentModeScaleAspectFit;
                } else if (i < swatches.count) {
                    lead = [UIView new];
                    lead.layer.name = @"cld.swatch";
                    lead.backgroundColor = swatches[i];
                    lead.layer.cornerRadius = 15;
                    lead.layer.borderWidth = 1;
                    lead.layer.borderColor = [[CLDTheme.shared role:CLDRoleOutline] colorWithAlphaComponent:0.5].CGColor;
                }
                [lead.widthAnchor constraintEqualToConstant:30].active = YES;
                [lead.heightAnchor constraintEqualToConstant:30].active = YES;
                CLDM3Choice *tile = [[CLDM3Choice alloc] initWithTitle:name detail:nil lead:lead];
                tile.chosen = (NSInteger)i == selected;
                __weak CLDM3Choice *wt = tile;
                tile.onTap = ^{
                    CLDSheet *sh = ws;
                    if (!sh || sh->_closing) return;
                    for (CLDM3Choice *x in wb.arrangedSubviews) if (x.chosen != (x == wt)) [x setChosen:x == wt animated:YES];
                    CLDHapticSelect();
                    sh.view.userInteractionEnabled = NO;
                    if (pick) pick((NSInteger)i);
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.18 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [ws closeThen:nil]; });
                };
                [body addArrangedSubview:tile];
            }];
            UIButton *no = CLDSecondaryButton(CLDL(@"Отмена"));
            CLDOn(no, UIControlEventTouchUpInside, ^(id sender) { [ws closeThen:nil]; });
            s->_footer = no;
        }] presentFrom:host];
        return;
    }
    CLDSheet *sheet = [self sheetWithTitle:title subtitle:nil fill:^(CLDSheet *s, UIStackView *body) {
        CLDTheme *t = CLDTheme.shared;
        __weak CLDSheet *ws = s;
        __weak UIStackView *wb = body;
        __block NSInteger current = selected;
        [options enumerateObjectsUsingBlock:^(NSString *name, NSUInteger i, BOOL *stop) {
            UIView *lead = nil;
            if (i < images.count && [images[i] isKindOfClass:UIImage.class]) {
                UIImageView *pv = [[UIImageView alloc] initWithImage:images[i]];
                pv.contentMode = UIViewContentModeScaleAspectFit;
                [pv.widthAnchor constraintEqualToConstant:30].active = YES;
                [pv.heightAnchor constraintEqualToConstant:30].active = YES;
                lead = pv;
            } else if (i < swatches.count) {
                lead = [UIView new];
                lead.layer.name = @"cld.swatch";   // a red swatch stays red under the accent tint (0.69)
                lead.backgroundColor = swatches[i];
                lead.layer.cornerRadius = 12;
                lead.layer.borderWidth = 1;
                lead.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.2].CGColor;
                [lead.widthAnchor constraintEqualToConstant:24].active = YES;
                [lead.heightAnchor constraintEqualToConstant:24].active = YES;
            }
            UIImageView *check = [[UIImageView alloc] initWithImage:[UIImage cld_symbol:@"checkmark.circle.fill" size:19 weight:UIImageSymbolWeightSemibold]];
            check.tintColor = t.controlOn;
            // Fixed square: in the row's stack view an unsized image view gets stretched to fill.
            check.contentMode = UIViewContentModeScaleAspectFit;
            [check.widthAnchor constraintEqualToConstant:24].active = YES;
            [check.heightAnchor constraintEqualToConstant:24].active = YES;
            CLDSheetRow *row = [[CLDSheetRow alloc] initWithTitle:name lead:lead trailing:check];
            row.tag = (NSInteger)i;
            CLDMark(row, (NSInteger)i == selected, NO);
            CLDOn(row, UIControlEventTouchUpInside, ^(CLDSheetRow *sender) {
                CLDSheet *sh = ws;
                UIStackView *b = wb;
                if (!sh || sh->_closing) return;
                NSInteger idx = sender.tag;
                if (idx == current) { if (pick) pick(idx); [sh closeThen:nil]; return; }
                if (current >= 0 && current < (NSInteger)b.arrangedSubviews.count)
                    CLDMark((CLDSheetRow *)b.arrangedSubviews[current], NO, YES);
                CLDMark(sender, YES, YES);
                current = idx;
                CLDHapticSelect();
                if (pick) pick(idx);
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.32 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    [ws closeThen:nil];
                });
            });
            [body addArrangedSubview:row];
        }];
    }];
    [sheet presentFrom:host];
}

+ (void)showPicturesFrom:(UIViewController *)host title:(NSString *)title images:(NSArray<UIImage *> *)images
                  labels:(NSArray<NSString *> *)labels selected:(NSInteger)selected onApply:(void (^)(NSInteger))onApply {
    void (^apply)(NSInteger) = [onApply copy];
    CLDSheet *sheet = [self sheetWithTitle:title subtitle:nil fill:^(CLDSheet *s, UIStackView *body) {
        CLDTheme *t = CLDTheme.shared;
        __weak CLDSheet *ws = s;
        __block NSInteger current = selected;
        NSMutableArray<UIControl *> *cards = [NSMutableArray array];
        NSMutableArray<UILabel *> *names = [NSMutableArray array];
        body.spacing = 8;
        void (^paint)(void) = ^{
            for (NSUInteger i = 0; i < cards.count; i++) {
                BOOL on = (NSInteger)i == current;
                cards[i].backgroundColor = on ? t.textPrimary : t.surface2;
                names[i].textColor = on ? t.bg : t.textPrimary;
                cards[i].accessibilityTraits = UIAccessibilityTraitButton | (on ? UIAccessibilityTraitSelected : 0);
            }
        };
        for (NSUInteger i = 0; i < images.count; i++) {
            UIControl *card = [UIControl new];
            card.layer.cornerRadius = 14;
            card.layer.cornerCurve = kCACornerCurveContinuous;
            UIImageView *pic = [[UIImageView alloc] initWithImage:images[i]];
            pic.contentMode = UIViewContentModeScaleAspectFit;
            pic.layer.cornerRadius = 10;
            pic.clipsToBounds = YES;
            UILabel *name = [UILabel new];
            name.text = i < labels.count ? labels[i] : @"";
            name.font = [t menuFontOfSize:17 weight:UIFontWeightBold];
            name.textAlignment = NSTextAlignmentCenter;
            UIImage *dots = (t.design == CLDDesignNothing && [name.text isEqualToString:@"Nothing"]) ? CLDDotText(name.text, 15, UIColor.blackColor, YES) : nil;
            if (dots) { name.text = nil; }
            for (UIView *v in @[pic, name]) { v.userInteractionEnabled = NO; v.translatesAutoresizingMaskIntoConstraints = NO; [card addSubview:v]; }
            CGFloat ratio = images[i].size.width > 0 ? images[i].size.height / images[i].size.width : 0.2;
            [NSLayoutConstraint activateConstraints:@[
                [pic.topAnchor constraintEqualToAnchor:card.topAnchor constant:10],
                [pic.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:10],
                [pic.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-10],
                [pic.heightAnchor constraintEqualToAnchor:pic.widthAnchor multiplier:ratio],
                [name.topAnchor constraintEqualToAnchor:pic.bottomAnchor constant:8],
                [name.centerXAnchor constraintEqualToAnchor:card.centerXAnchor],
                [name.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-10],
                [name.heightAnchor constraintEqualToConstant:22],
            ]];
            if (dots) {   // the Nothing card's name in the matrix, black on the light card or white on the dark one
                NSTextAttachment *att = [NSTextAttachment new];
                att.image = [dots imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
                att.bounds = CGRectMake(0, -1, dots.size.width, dots.size.height);
                name.attributedText = [NSAttributedString attributedStringWithAttachment:att];
            }
            card.isAccessibilityElement = YES;
            card.accessibilityLabel = i < labels.count ? labels[i] : nil;
            card.tag = (NSInteger)i;
            [card addAction:[UIAction actionWithHandler:^(UIAction *a) {
                NSInteger idx = ((UIControl *)a.sender).tag;
                if (idx == current) return;
                current = idx;
                CLDHapticSelect();
                CLDMove(CLDSpringEffect, 0.16, 1, paint, nil);
            }] forControlEvents:UIControlEventTouchUpInside];
            [cards addObject:card];
            [names addObject:name];
            [body addArrangedSubview:card];
        }
        paint();
        UIButton *ok = CLDPrimaryButton(CLDL(@"Применить"));
        UIButton *no = CLDSecondaryButton(CLDL(@"Отмена"));
        for (UIButton *b in @[ok, no]) { b.layer.cornerRadius = 14; b.titleLabel.font = [t menuFontOfSize:17 weight:UIFontWeightBold]; }
        [ok addAction:[UIAction actionWithHandler:^(__unused UIAction *a) {
            CLDSheet *sh = ws;
            if (!sh || sh->_closing) return;
            NSInteger idx = current;
            [sh closeThen:^{ if (apply && idx >= 0) apply(idx); }];
        }] forControlEvents:UIControlEventTouchUpInside];
        [no addAction:[UIAction actionWithHandler:^(__unused UIAction *a) { [ws closeThen:nil]; }] forControlEvents:UIControlEventTouchUpInside];
        UIStackView *btns = [[UIStackView alloc] initWithArrangedSubviews:@[ok, no]];
        btns.distribution = UIStackViewDistributionFillEqually;
        btns.spacing = 10;
        [body addArrangedSubview:btns];
        if (cards.lastObject) [body setCustomSpacing:12 afterView:cards.lastObject];
    }];
    [sheet presentFrom:host];
}

+ (void)showCardsFrom:(UIViewController *)host title:(NSString *)title images:(NSArray<UIImage *> *)images
               labels:(NSArray<NSString *> *)labels selected:(NSInteger)selected onApply:(void (^)(NSInteger))onApply {
    void (^apply)(NSInteger) = [onApply copy];
    CLDSheet *sheet = [self sheetWithTitle:title subtitle:nil fill:^(CLDSheet *s, UIStackView *body) {
        CLDTheme *t = CLDTheme.shared;
        __weak CLDSheet *ws = s;
        __block NSInteger current = selected;
        NSMutableArray<UIControl *> *cards = [NSMutableArray array];
        NSMutableArray<UILabel *> *names = [NSMutableArray array];
        NSMutableArray<UIImageView *> *pics = [NSMutableArray array];
        void (^paint)(void) = ^{
            for (NSUInteger i = 0; i < cards.count; i++) {
                BOOL on = (NSInteger)i == current;
                cards[i].backgroundColor = on ? t.textPrimary : t.surface2;
                names[i].textColor = on ? t.bg : t.textPrimary;
                pics[i].tintColor = on ? [t.bg colorWithAlphaComponent:0.75] : [t.textPrimary colorWithAlphaComponent:0.85];
                cards[i].accessibilityTraits = UIAccessibilityTraitButton | (on ? UIAccessibilityTraitSelected : 0);
            }
        };
        UIScrollView *lane = [CLDTouchScroll new];
        lane.showsHorizontalScrollIndicator = NO;
        lane.alwaysBounceHorizontal = YES;
        lane.clipsToBounds = NO;
        UIStackView *row = [UIStackView new];
        row.spacing = 8;
        row.translatesAutoresizingMaskIntoConstraints = NO;
        [lane addSubview:row];
        const CGFloat cw = 112, side = 84;
        for (NSUInteger i = 0; i < images.count; i++) {
            UIControl *card = [UIControl new];
            card.layer.cornerRadius = 20;
            card.layer.cornerCurve = kCACornerCurveContinuous;
            UIImageView *pic = [[UIImageView alloc] initWithImage:images[i]];
            pic.contentMode = UIViewContentModeScaleAspectFill;
            pic.layer.cornerRadius = 18;
            pic.layer.cornerCurve = kCACornerCurveContinuous;
            pic.clipsToBounds = YES;
            UILabel *name = [UILabel new];
            name.text = i < labels.count ? labels[i] : @"";
            name.font = [t menuFontOfSize:15 weight:UIFontWeightBold];
            name.textAlignment = NSTextAlignmentCenter;
            name.adjustsFontSizeToFitWidth = YES;
            name.minimumScaleFactor = 0.7;
            for (UIView *v in @[pic, name]) { v.userInteractionEnabled = NO; v.translatesAutoresizingMaskIntoConstraints = NO; [card addSubview:v]; }
            card.translatesAutoresizingMaskIntoConstraints = NO;
            [NSLayoutConstraint activateConstraints:@[
                [card.widthAnchor constraintEqualToConstant:cw],
                [pic.topAnchor constraintEqualToAnchor:card.topAnchor constant:12],
                [pic.centerXAnchor constraintEqualToAnchor:card.centerXAnchor],
                [pic.widthAnchor constraintEqualToConstant:side],
                [pic.heightAnchor constraintEqualToConstant:side],
                [name.topAnchor constraintEqualToAnchor:pic.bottomAnchor constant:6],
                [name.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:6],
                [name.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-6],
                [name.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-10],
                [name.heightAnchor constraintEqualToConstant:20],
            ]];
            card.isAccessibilityElement = YES;
            card.accessibilityLabel = name.text;
            card.tag = (NSInteger)i;
            [card addAction:[UIAction actionWithHandler:^(UIAction *a) {
                NSInteger idx = ((UIControl *)a.sender).tag;
                if (idx == current) return;
                current = idx;
                CLDHapticSelect();
                CLDMove(CLDSpringEffect, 0.16, 1, paint, nil);
            }] forControlEvents:UIControlEventTouchUpInside];
            [cards addObject:card];
            [names addObject:name];
            [pics addObject:pic];
            [row addArrangedSubview:card];
        }
        [NSLayoutConstraint activateConstraints:@[
            [row.leadingAnchor constraintEqualToAnchor:lane.contentLayoutGuide.leadingAnchor],
            [row.trailingAnchor constraintEqualToAnchor:lane.contentLayoutGuide.trailingAnchor],
            [row.topAnchor constraintEqualToAnchor:lane.contentLayoutGuide.topAnchor],
            [row.bottomAnchor constraintEqualToAnchor:lane.contentLayoutGuide.bottomAnchor],
            [row.heightAnchor constraintEqualToAnchor:lane.frameLayoutGuide.heightAnchor],
            [lane.heightAnchor constraintEqualToConstant:12 + side + 6 + 20 + 10],
        ]];
        [body addArrangedSubview:lane];
        paint();
        if (current > 2) dispatch_async(dispatch_get_main_queue(), ^{   // the chosen card in view
            [lane layoutIfNeeded];
            [lane scrollRectToVisible:CGRectInset(cards[(NSUInteger)current].frame, -16, 0) animated:NO];
        });
        UIButton *ok = CLDPrimaryButton(CLDL(@"Применить"));
        UIButton *no = CLDSecondaryButton(CLDL(@"Отмена"));
        for (UIButton *b in @[ok, no]) { b.layer.cornerRadius = 14; b.titleLabel.font = [t menuFontOfSize:17 weight:UIFontWeightBold]; }
        [ok addAction:[UIAction actionWithHandler:^(__unused UIAction *a) {
            CLDSheet *sh = ws;
            if (!sh || sh->_closing) return;
            NSInteger idx = current;
            [sh closeThen:^{ if (apply && idx >= 0) apply(idx); }];
        }] forControlEvents:UIControlEventTouchUpInside];
        [no addAction:[UIAction actionWithHandler:^(__unused UIAction *a) { [ws closeThen:nil]; }] forControlEvents:UIControlEventTouchUpInside];
        UIStackView *btns = [[UIStackView alloc] initWithArrangedSubviews:@[ok, no]];
        btns.distribution = UIStackViewDistributionFillEqually;
        btns.spacing = 10;
        [body addArrangedSubview:btns];
        [body setCustomSpacing:12 afterView:lane];
    }];
    [sheet presentFrom:host];
}

// ---- slider ----

+ (void)showSliderFrom:(UIViewController *)host title:(NSString *)title min:(float)min max:(float)max step:(float)step
                 value:(float)value format:(NSString *(^)(float))format onChange:(void (^)(float))onChange {
    NSString *(^fmt)(float) = [format copy];
    void (^change)(float) = [onChange copy];
    CLDSheet *sheet = [self sheetWithTitle:title subtitle:nil fill:^(CLDSheet *s, UIStackView *body) {
        CLDTheme *t = CLDTheme.shared;
        __weak CLDSheet *ws = s;
        float (^snap)(float) = ^float(float v) {
            if (step > 0) v = roundf((v - min) / step) * step + min;
            return MIN(max, MAX(min, v));
        };
        __block float last = snap(value), committed = last;

        UILabel *big = [UILabel new];
        big.text = fmt ? fmt(last) : [NSString stringWithFormat:@"%g", last];
        big.font = [t menuTitleOfSize:40 weight:UIFontWeightBold];
        big.textColor = t.controlOn;
        big.textAlignment = NSTextAlignmentCenter;

        UISlider *slider = CLDMd() ? CLDM3SheetSlider() : [UISlider new];
        slider.minimumValue = min;
        slider.maximumValue = max;
        slider.value = last;
        if (!CLDMd()) {
            slider.minimumTrackTintColor = t.controlOn;
            slider.maximumTrackTintColor = [t veil:0.12];
        }
        slider.accessibilityLabel = title;
        if (CLDMd()) {
            big.font = [t m3FontOfSize:40 wght:760];
            CLDWear(big, -1, CLDRolePrimary);
        }

        UILabel *lo = [UILabel new], *hi = [UILabel new];
        lo.text = fmt ? fmt(min) : [NSString stringWithFormat:@"%g", min];
        hi.text = fmt ? fmt(max) : [NSString stringWithFormat:@"%g", max];
        for (UILabel *l in @[lo, hi]) {
            l.font = [t menuFontOfSize:12 weight:UIFontWeightMedium];
            l.textColor = t.textMuted;
            if (CLDMd()) { l.font = [t m3FontOfSize:13 wght:500]; CLDWear(l, -1, CLDRoleOnSurfaceVariant); }
        }
        UIStackView *caps = [[UIStackView alloc] initWithArrangedSubviews:@[lo, [UIView new], hi]];
        caps.distribution = UIStackViewDistributionEqualSpacing;

        UIStackView *track = [[UIStackView alloc] initWithArrangedSubviews:@[slider, caps]];
        track.axis = UILayoutConstraintAxisVertical;
        track.spacing = 6;
        track.layoutMarginsRelativeArrangement = YES;
        track.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(0, 10, 4, 10);

        CLDOn(slider, UIControlEventValueChanged, ^(UISlider *sl) {
            float v = snap(sl.value);
            sl.value = v;
            if (v == last) return;
            last = v;
            CLDHapticSelect();
            big.text = fmt ? fmt(v) : [NSString stringWithFormat:@"%g", v];
            if (CLDMenuCalm()) return;
            big.transform = CGAffineTransformMakeScale(1.06, 1.06);
            CLDMove(CLDSpringFast, 0.35, 0.5, ^{ big.transform = CGAffineTransformIdentity; }, nil);
        });
        void (^commit)(void) = ^{
            if (last == committed) return;
            committed = last;
            if (change) change(last);
        };
        CLDOn(slider, UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel,
              ^(id sender) { commit(); });

        [body addArrangedSubview:big];
        [body addArrangedSubview:track];
        [body setCustomSpacing:14 afterView:big];

        UIButton *done = CLDPrimaryButton(@"Готово");
        CLDOn(done, UIControlEventTouchUpInside, ^(id sender) { commit(); [ws closeThen:nil]; });
        s->_footer = done;
    }];
    [sheet presentFrom:host];
}

// ---- switch list ----

+ (void)showSwitchListFrom:(UIViewController *)host title:(NSString *)title subtitle:(NSString *)subtitle
                     items:(NSArray<NSString *> *)items states:(NSArray<NSNumber *> *)states
                 emptyText:(NSString *)emptyText onToggle:(void (^)(NSInteger, BOOL))onToggle {
    [self showSwitchListFrom:host title:title subtitle:subtitle items:items leads:nil states:states emptyText:emptyText
                    onToggle:onToggle doneTitle:nil onDone:nil];
}

+ (void)showSwitchListFrom:(UIViewController *)host title:(NSString *)title subtitle:(NSString *)subtitle
                     items:(NSArray<NSString *> *)items leads:(NSArray<UIView *> *)leads states:(NSArray<NSNumber *> *)states
                 emptyText:(NSString *)emptyText onToggle:(void (^)(NSInteger, BOOL))onToggle {
    [self showSwitchListFrom:host title:title subtitle:subtitle items:items leads:leads states:states emptyText:emptyText
                    onToggle:onToggle doneTitle:nil onDone:nil];
}

+ (void)showSwitchListFrom:(UIViewController *)host title:(NSString *)title subtitle:(NSString *)subtitle
                     items:(NSArray<NSString *> *)items states:(NSArray<NSNumber *> *)states
                 doneTitle:(NSString *)doneTitle onDone:(void (^)(NSArray<NSNumber *> *))onDone {
    NSMutableArray<NSNumber *> *now = [states mutableCopy];
    while (now.count < items.count) [now addObject:@NO];
    [self showSwitchListFrom:host title:title subtitle:subtitle items:items leads:nil states:now emptyText:nil
                    onToggle:^(NSInteger i, BOOL on) { now[(NSUInteger)i] = @(on); }
                   doneTitle:doneTitle onDone:^{ if (onDone) onDone([now copy]); }];
}

+ (void)showSwitchListFrom:(UIViewController *)host title:(NSString *)title subtitle:(NSString *)subtitle
                     items:(NSArray<NSString *> *)items leads:(NSArray<UIView *> *)leads states:(NSArray<NSNumber *> *)states
                 emptyText:(NSString *)emptyText onToggle:(void (^)(NSInteger, BOOL))onToggle
                 doneTitle:(NSString *)doneTitle onDone:(void (^)(void))onDone {
    void (^toggle)(NSInteger, BOOL) = [onToggle copy];
    void (^finish)(void) = [onDone copy];
    CLDSheet *sheet = [self sheetWithTitle:title subtitle:subtitle fill:^(CLDSheet *s, UIStackView *body) {
        CLDTheme *t = CLDTheme.shared;
        __weak CLDSheet *ws = s;
        if (items.count == 0) {
            UILabel *empty = [UILabel new];
            empty.text = emptyText ?: CLDL(@"Пусто");
            empty.font = [t menuFontOfSize:14 weight:UIFontWeightRegular];
            empty.textColor = t.textMuted;
            empty.textAlignment = NSTextAlignmentCenter;
            empty.numberOfLines = 0;
            if (CLDMd()) CLDM3HeadWords(nil, empty);
            [empty.heightAnchor constraintGreaterThanOrEqualToConstant:72].active = YES;
            [body addArrangedSubview:empty];
        }
        [items enumerateObjectsUsingBlock:^(NSString *name, NSUInteger i, BOOL *stop) {
            CLDSwitch *sw = [CLDSwitch new];
            sw.on = i < states.count && states[i].boolValue;
            CLDSheetRow *row = [[CLDSheetRow alloc] initWithTitle:name lead:(i < leads.count ? leads[i] : nil) trailing:sw];
            row.tag = (NSInteger)i;
            row.accessibilityValue = sw.on ? CLDL(@"включено") : CLDL(@"выключено");
            CLDOn(row, UIControlEventTouchUpInside, ^(CLDSheetRow *sender) {
                if (!ws) return;
                CLDSwitch *control = (CLDSwitch *)sender.trailing;
                BOOL on = !control.on;
                [control setOn:on animated:YES];
                sender.accessibilityValue = on ? CLDL(@"включено") : CLDL(@"выключено");
                CLDHapticSelect();
                if (toggle) toggle(sender.tag, on);
            });
            [body addArrangedSubview:row];
        }];
        UIButton *done = CLDPrimaryButton(doneTitle ?: CLDL(@"Готово"));
        CLDOn(done, UIControlEventTouchUpInside, ^(id sender) { [ws closeThen:finish]; });
        s->_footer = done;
    }];
    [sheet presentFrom:host];
}

// ---- text field ----

+ (void)showTextFieldFrom:(UIViewController *)host title:(NSString *)title placeholder:(NSString *)placeholder
                     text:(NSString *)text onDone:(void (^)(NSString *))onDone {
    void (^done)(NSString *) = [onDone copy];
    CLDSheet *sheet = [self sheetWithTitle:title subtitle:nil fill:^(CLDSheet *s, UIStackView *body) {
        CLDTheme *t = CLDTheme.shared;
        __weak CLDSheet *ws = s;
        UITextField *f = [CLDField new];
        f.text = text;
        if (placeholder) f.attributedPlaceholder = [[NSAttributedString alloc] initWithString:placeholder
                                                                                   attributes:@{NSForegroundColorAttributeName: t.textMuted}];
        f.font = [t menuFontOfSize:17 weight:UIFontWeightRegular];
        f.textColor = t.textPrimary;
        f.tintColor = t.menuAccent;
        f.backgroundColor = [t veil:0.07];
        f.layer.cornerRadius = 14;
        f.layer.cornerCurve = kCACornerCurveContinuous;
        f.leftView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 14, 1)];
        f.leftViewMode = UITextFieldViewModeAlways;
        f.clearButtonMode = UITextFieldViewModeWhileEditing;
        f.returnKeyType = UIReturnKeyDone;
        f.autocapitalizationType = UITextAutocapitalizationTypeNone;
        f.autocorrectionType = UITextAutocorrectionTypeNo;
        f.spellCheckingType = UITextSpellCheckingTypeNo;
        f.keyboardAppearance = UIKeyboardAppearanceDark;
        f.accessibilityLabel = title;
        [f.heightAnchor constraintEqualToConstant:52].active = YES;
        if (CLDMd()) CLDM3DressField(f, 56);
        [body addArrangedSubview:f];

        __weak UITextField *wf = f;
        void (^finish)(void) = ^{
            CLDSheet *sh = ws;
            if (!sh) return;
            NSString *v = [wf.text ?: @"" stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            [sh closeThen:^{ if (done) done(v); }];
        };
        CLDOn(f, UIControlEventEditingDidEndOnExit, ^(id sender) { finish(); });
        UIButton *ok = CLDPrimaryButton(CLDL(@"Готово"));
        CLDOn(ok, UIControlEventTouchUpInside, ^(id sender) { finish(); });
        s->_footer = ok;
        if (CLDMd()) {
            UIButton *no = CLDSecondaryButton(CLDL(@"Отмена"));
            CLDOn(no, UIControlEventTouchUpInside, ^(id sender) { [ws closeThen:nil]; });
            s->_footer = [self pair:@[ok, no]];
        }
        s->_onAppear = ^{ [wf becomeFirstResponder]; };
    }];
    [sheet presentFrom:host];
}

// ---- actions ----

+ (void)showActionsFrom:(UIViewController *)host title:(NSString *)title subtitle:(NSString *)subtitle
                actions:(NSArray<NSString *> *)actions symbols:(NSArray<NSString *> *)symbols
            destructive:(NSInteger)destructive onPick:(void (^)(NSInteger))onPick {
    if (actions.count == 1 && CLDSheetIsAck(actions[0]) && CLDSheetSay && CLDSheetSay(host, title, subtitle)) {
        void (^p)(NSInteger) = [onPick copy];
        if (p) dispatch_async(dispatch_get_main_queue(), ^{ p(0); });
        return;
    }
    void (^pick)(NSInteger) = [onPick copy];
    if (CLDMd()) {
        [[self sheetWithTitle:title subtitle:subtitle fill:^(CLDSheet *s, UIStackView *body) {
            __weak CLDSheet *ws = s;
            [actions enumerateObjectsUsingBlock:^(NSString *name, NSUInteger i, BOOL *stop) {
                UIImageView *lead = nil;
                if (i < symbols.count && symbols[i].length) {
                    lead = [[UIImageView alloc] initWithImage:[UIImage cld_glyph:symbols[i] box:26] ?:
                            [[UIImage cld_symbol:symbols[i] size:20 weight:UIImageSymbolWeightSemibold] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate]];
                    lead.contentMode = UIViewContentModeScaleAspectFit;
                    [lead.widthAnchor constraintEqualToConstant:26].active = YES;
                    [lead.heightAnchor constraintEqualToConstant:26].active = YES;
                }
                CLDM3Choice *tile = [[CLDM3Choice alloc] initWithTitle:name detail:nil lead:lead];
                tile.danger = (NSInteger)i == destructive;
                tile.onTap = ^{
                    CLDSheet *sh = ws;
                    if (!sh || sh->_closing) return;
                    CLDHapticLight();
                    [sh closeThen:^{ if (pick) pick((NSInteger)i); }];
                };
                [body addArrangedSubview:tile];
            }];
            UIButton *no = CLDSecondaryButton(CLDL(@"Отмена"));
            CLDOn(no, UIControlEventTouchUpInside, ^(id sender) { [ws closeThen:nil]; });
            s->_footer = no;
        }] presentFrom:host];
        return;
    }
    CLDSheet *sheet = [self sheetWithTitle:title subtitle:subtitle fill:^(CLDSheet *s, UIStackView *body) {
        CLDTheme *t = CLDTheme.shared;
        __weak CLDSheet *ws = s;
        [actions enumerateObjectsUsingBlock:^(NSString *name, NSUInteger i, BOOL *stop) {
            BOOL red = (NSInteger)i == destructive;
            UIImageView *lead = nil;
            if (i < symbols.count && symbols[i].length) {
                lead = [[UIImageView alloc] initWithImage:[UIImage cld_symbol:symbols[i] size:19 weight:UIImageSymbolWeightSemibold]];
                lead.tintColor = red ? UIColor.systemRedColor : t.menuAccent;
                lead.contentMode = UIViewContentModeScaleAspectFit;
                [lead.widthAnchor constraintEqualToConstant:24].active = YES;
                [lead.heightAnchor constraintEqualToConstant:24].active = YES;
            }
            CLDSheetRow *row = [[CLDSheetRow alloc] initWithTitle:name lead:lead trailing:nil];
            row.tag = (NSInteger)i;
            if (red) row.label.textColor = UIColor.systemRedColor;
            CLDOn(row, UIControlEventTouchUpInside, ^(CLDSheetRow *sender) {
                CLDSheet *sh = ws;
                if (!sh || sh->_closing) return;
                CLDHapticLight();
                NSInteger idx = sender.tag;
                [sh closeThen:^{ if (pick) pick(idx); }];
            });
            [body addArrangedSubview:row];
        }];
    }];
    [sheet presentFrom:host];
}

// ---- confirm ----

+ (void)showConfirmFrom:(UIViewController *)host title:(NSString *)title message:(NSString *)message
           confirmTitle:(NSString *)confirmTitle cancelTitle:(NSString *)cancelTitle onConfirm:(void (^)(void))onConfirm {
    void (^yes)(void) = [onConfirm copy];
    CLDSheet *sheet = [self sheetWithTitle:title subtitle:message fill:^(CLDSheet *s, UIStackView *body) {
        __weak CLDSheet *ws = s;
        UIButton *ok = CLDPrimaryButton(confirmTitle);
        CLDOn(ok, UIControlEventTouchUpInside, ^(id sender) {
            [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
            [ws closeThen:yes];
        });
        UIButton *no = CLDSecondaryButton(cancelTitle);
        CLDOn(no, UIControlEventTouchUpInside, ^(id sender) { [ws closeThen:nil]; });
        s->_footer = [self pair:@[ok, no]];
    }];
    [sheet presentFrom:host];
}
+ (UIView *)pair:(NSArray<UIView *> *)buttons {
    UIStackView *pair = [[UIStackView alloc] initWithArrangedSubviews:buttons];
    pair.axis = UILayoutConstraintAxisVertical;
    pair.spacing = CLDMd() ? 8 : 10;
    return pair;
}

+ (void)showPhotoPickerFrom:(UIViewController *)host title:(NSString *)title subtitle:(NSString *)subtitle
                  thumbURLs:(NSArray<NSString *> *)thumbURLs doneTitle:(NSString *)doneTitle
                     onDone:(void (^)(NSIndexSet *))onDone {
    void (^done)(NSIndexSet *) = [onDone copy];
    NSMutableIndexSet *picked = [NSMutableIndexSet indexSet];
    CLDSheet *sheet = [self sheetWithTitle:title subtitle:subtitle fill:^(CLDSheet *s, UIStackView *body) {
        __weak CLDSheet *ws = s;
        // Tiles and buttons are held weakly by the blocks (each control keeps its own blocks).
        NSHashTable<CLDPhotoTile *> *tiles = [NSHashTable weakObjectsHashTable];
        NSUInteger total = thumbURLs.count;
        UIButton *go = CLDPrimaryButton(doneTitle);
        UIButton *all = CLDSecondaryButton(@"Выбрать все");
        __weak UIButton *wgo = go, *wall = all;
        void (^refresh)(void) = ^{
            NSUInteger n = picked.count;
            [wgo setTitle:n ? [NSString stringWithFormat:@"%@ (%lu)", doneTitle, (unsigned long)n] : doneTitle forState:UIControlStateNormal];
            wgo.enabled = n > 0;
            wgo.alpha = n > 0 ? 1 : 0.4;
            [wall setTitle:n == total && n ? CLDL(@"Снять все") : CLDL(@"Выбрать все") forState:UIControlStateNormal];
        };
        const NSUInteger cols = 3;
        for (NSUInteger row = 0; row * cols < thumbURLs.count; row++) {
            UIStackView *line = [UIStackView new];
            line.axis = UILayoutConstraintAxisHorizontal;
            line.spacing = 8;
            line.distribution = UIStackViewDistributionFillEqually;
            line.alignment = UIStackViewAlignmentTop;
            for (NSUInteger c = 0; c < cols; c++) {
                NSUInteger i = row * cols + c;
                if (i >= thumbURLs.count) { [line addArrangedSubview:[UIView new]]; continue; }
                CLDPhotoTile *tile = [[CLDPhotoTile alloc] initWithNumber:i + 1];
                tile.tag = (NSInteger)i;
                CLDLoadThumb(thumbURLs[i], tile.image);
                CLDOn(tile, UIControlEventTouchUpInside, ^(CLDPhotoTile *sender) {
                    BOOL on = !sender.picked;
                    [sender applyPicked:on animated:YES];
                    if (on) [picked addIndex:(NSUInteger)sender.tag]; else [picked removeIndex:(NSUInteger)sender.tag];
                    CLDHapticSelect();
                    refresh();
                });
                [tiles addObject:tile];
                [line addArrangedSubview:tile];
            }
            [body addArrangedSubview:line];
        }
        CLDOn(all, UIControlEventTouchUpInside, ^(id sender) {
            BOOL on = picked.count != total;
            [picked removeAllIndexes];
            for (CLDPhotoTile *tile in tiles.allObjects) {
                [tile applyPicked:on animated:YES];
                if (on) [picked addIndex:(NSUInteger)tile.tag];
            }
            CLDHapticSelect();
            refresh();
        });
        CLDOn(go, UIControlEventTouchUpInside, ^(id sender) {
            if (!picked.count) return;
            NSIndexSet *chosen = [picked copy];
            [ws closeThen:^{ if (done) done(chosen); }];
        });
        UIStackView *pair = [[UIStackView alloc] initWithArrangedSubviews:@[all, go]];
        pair.axis = UILayoutConstraintAxisHorizontal;
        pair.spacing = 10;
        pair.distribution = UIStackViewDistributionFillEqually;
        refresh();
        s->_footer = pair;
    }];
    [sheet presentFrom:host];
}

@end
