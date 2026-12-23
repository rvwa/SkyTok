// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDSponsorDemo.h"
#import "CLDTheme.h"
#import "CLDLoc.h"

static const CGFloat kSide = 28, kRed0 = 0.38, kRed1 = 0.62, kLoop = 4.6;

@implementation CLDSponsorDemo {
    CALayer *_track, *_red, *_played, *_thumb;
    UILabel *_ad;
    UIView *_pill;
    CGFloat _laidW;
}
+ (CGFloat)height { return 120; }
- (instancetype)initWithFrame:(CGRect)f {
    if (!(self = [super initWithFrame:f])) return nil;
    _skips = YES;
    CLDTheme *t = CLDTheme.shared;
    _track = [CALayer layer]; _track.backgroundColor = [t veil:0.18].CGColor; _track.cornerRadius = 3;
    _played = [CALayer layer]; _played.backgroundColor = t.menuAccent.CGColor; _played.cornerRadius = 3; _played.anchorPoint = CGPointMake(0, 0.5);
    _red = [CALayer layer]; _red.backgroundColor = [UIColor colorWithRed:1 green:0.23 blue:0.19 alpha:1].CGColor; _red.cornerRadius = 3;
    _thumb = [CALayer layer]; _thumb.backgroundColor = t.menuAccent.CGColor; _thumb.cornerRadius = 8;
    _thumb.borderWidth = 2.5; _thumb.borderColor = t.surface.CGColor;
    for (CALayer *l in @[_track, _red, _played, _thumb]) [self.layer addSublayer:l];
    _ad = [UILabel new];
    _ad.text = CLDL(@"Реклама");
    _ad.font = [t menuFontOfSize:12 weight:UIFontWeightSemibold];
    _ad.textColor = [CLDTheme readable:[UIColor colorWithRed:0.86 green:0.15 blue:0.12 alpha:1] on:t.surface min:4.5];
    [self addSubview:_ad];
    _pill = [UIView new];
    _pill.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.92];
    _pill.layer.cornerRadius = 16;
    _pill.layer.cornerCurve = kCACornerCurveContinuous;
    UILabel *w = [UILabel new];
    NSMutableAttributedString *s = [[NSMutableAttributedString alloc] initWithString:[CLDL(@"Реклама пропущена") stringByAppendingString:@" · "]
        attributes:@{NSFontAttributeName: [t menuFontOfSize:13 weight:UIFontWeightMedium], NSForegroundColorAttributeName: UIColor.whiteColor}];
    [s appendAttributedString:[[NSAttributedString alloc] initWithString:CLDL(@"Вернуть")
        attributes:@{NSFontAttributeName: [t menuFontOfSize:13 weight:UIFontWeightBold], NSForegroundColorAttributeName: [CLDTheme colorFromHex:0xB6E4FC]}]];
    w.attributedText = s;
    w.tag = 1;
    [_pill addSubview:w];
    [self addSubview:_pill];
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = CLDL(@"Реклама пропущена");
    return self;
}
- (void)setSkips:(BOOL)skips { _skips = skips; _laidW = 0; [self setNeedsLayout]; }
- (void)didMoveToWindow { [super didMoveToWindow]; _laidW = 0; [self setNeedsLayout]; }
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    if (w < 2 * kSide + 40 || (w == _laidW && _thumb.animationKeys.count)) return;
    _laidW = w;
    CGFloat L = kSide, W = w - 2 * kSide, y = h * 0.62;
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    _track.frame = CGRectMake(L, y - 3, W, 6);
    _red.frame = CGRectMake(L + W * kRed0, y - 3, W * (kRed1 - kRed0), 6);
    _played.bounds = CGRectMake(0, 0, W * 0.05, 6); _played.position = CGPointMake(L, y);
    _thumb.bounds = CGRectMake(0, 0, 16, 16);
    [_ad sizeToFit];
    _ad.center = CGPointMake(L + W * (kRed0 + kRed1) / 2, y + 18);
    UILabel *pw = [_pill viewWithTag:1];
    [pw sizeToFit];
    _pill.bounds = CGRectMake(0, 0, pw.bounds.size.width + 28, 32);
    pw.center = CGPointMake(_pill.bounds.size.width / 2, 16);
    _pill.center = CGPointMake(w / 2, y - 34);
    [CATransaction commit];
    for (CALayer *l in @[_thumb, _played, _pill.layer]) [l removeAllAnimations];
    BOOL still = UIAccessibilityIsReduceMotionEnabled() || !self.window;
    // where the thumb is (0…1 of the bar) at the given seconds of the loop
    NSArray *at = _skips ? @[@0.05, @(kRed0), @(kRed0 + 0.012), @(kRed1), @0.95] : @[@0.05, @0.95];
    NSArray *times = _skips ? @[@0, @(1.6 / kLoop), @(1.9 / kLoop), @(1.905 / kLoop), @1] : @[@0, @1];
    if (still) {   // one frame: just past the red part, the pill up
        CGFloat p = _skips ? kRed1 + 0.06 : 0.5;
        _thumb.position = CGPointMake(L + W * p, y);
        _played.bounds = CGRectMake(0, 0, W * p, 6);
        _pill.alpha = _skips ? 1 : 0;
        return;
    }
    NSMutableArray *xs = [NSMutableArray array], *ws = [NSMutableArray array];
    for (NSNumber *n in at) { [xs addObject:@(L + W * n.doubleValue)]; [ws addObject:@(W * n.doubleValue)]; }
    CAKeyframeAnimation *mx = [CAKeyframeAnimation animationWithKeyPath:@"position.x"];
    mx.values = xs; mx.keyTimes = times; mx.duration = kLoop; mx.repeatCount = HUGE_VALF; mx.removedOnCompletion = NO;
    _thumb.position = CGPointMake([xs.firstObject doubleValue], y);
    [_thumb addAnimation:mx forKey:@"run"];
    CAKeyframeAnimation *mw = [CAKeyframeAnimation animationWithKeyPath:@"bounds.size.width"];
    mw.values = ws; mw.keyTimes = times; mw.duration = kLoop; mw.repeatCount = HUGE_VALF; mw.removedOnCompletion = NO;
    [_played addAnimation:mw forKey:@"run"];
    _pill.alpha = 1;
    _pill.layer.opacity = 0;
    if (_skips) {
        CAKeyframeAnimation *po = [CAKeyframeAnimation animationWithKeyPath:@"opacity"];
        po.values = @[@0, @0, @1, @1, @0, @0];
        po.keyTimes = @[@0, @(1.9 / kLoop), @(2.1 / kLoop), @(3.4 / kLoop), @(3.6 / kLoop), @1];
        po.duration = kLoop; po.repeatCount = HUGE_VALF; po.removedOnCompletion = NO;
        [_pill.layer addAnimation:po forKey:@"run"];
    }
}
@end
