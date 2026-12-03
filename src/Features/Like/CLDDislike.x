// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// «Дизлайк» (feed.dislike, on by default; 2.1.52, owner: «добавь функцию «дизлайк», будет выглядеть как на первом фото,
// нажатие работает как нажатие на кнопку в TikTok «не интересно», при этом не пропуская видео, можно будет выключить,
// качественно под интерфейс подстрой»). A broken heart under the like in the feed's right column, drawn like TikTok's
// own icons (white, soft shadow, no number). A tap sends TikTok's own «not interested» for the video
// (+[AWEAwemeInteractionManager dislikeAweme:withMethodType:enterFrom:enterMethod:completion:]); the feed's «drop this
// video» notice that follows is held back for that video, so it keeps playing. The heart then turns the accent colour.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDSettings.h"
#import "CLDTheme.h"
#import "CLDLoc.h"
#import "CLDLogger.h"

static BOOL CLDDislikeOn(void) {
    id v = [CLDSettings.shared objectForKey:@"feed.dislike"];
    return !v || [v boolValue];
}
static NSMutableSet<NSString *> *gDisliked;    // aweme ids, this session
static __weak id gHoldAweme;                   // the video whose «drop it» notice is held back
static CFTimeInterval gHoldUntil;

static NSString *CLDAwemeID(id aweme) {
    for (NSString *k in @[@"awemeId", @"awemeID", @"itemID"]) {
        @try { if ([aweme respondsToSelector:NSSelectorFromString(k)]) { id v = [aweme valueForKey:k]; if ([v description].length) return [v description]; } } @catch (__unused NSException *e) {}
    }
    return nil;
}

// A heart broken down the middle by a zigzag, as a template image.
static UIImage *CLDBrokenHeart(CGFloat side) {
    UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat preferredFormat];
    f.opaque = NO;
    return [[[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(side, side) format:f] imageWithActions:^(UIGraphicsImageRendererContext *rc) {
        CGContextRef c = rc.CGContext;
        CGFloat s = side;
        UIBezierPath *h = [UIBezierPath bezierPath];
        [h moveToPoint:CGPointMake(s * 0.5, s * 0.88)];
        [h addCurveToPoint:CGPointMake(s * 0.06, s * 0.36) controlPoint1:CGPointMake(s * 0.22, s * 0.68) controlPoint2:CGPointMake(s * 0.06, s * 0.54)];
        [h addCurveToPoint:CGPointMake(s * 0.5, s * 0.22) controlPoint1:CGPointMake(s * 0.06, s * 0.08) controlPoint2:CGPointMake(s * 0.40, s * 0.06)];
        [h addCurveToPoint:CGPointMake(s * 0.94, s * 0.36) controlPoint1:CGPointMake(s * 0.60, s * 0.06) controlPoint2:CGPointMake(s * 0.94, s * 0.08)];
        [h addCurveToPoint:CGPointMake(s * 0.5, s * 0.88) controlPoint1:CGPointMake(s * 0.94, s * 0.54) controlPoint2:CGPointMake(s * 0.78, s * 0.68)];
        [h closePath];
        [UIColor.blackColor setFill];
        [h fill];
        CGContextSetBlendMode(c, kCGBlendModeClear);
        UIBezierPath *z = [UIBezierPath bezierPath];
        [z moveToPoint:CGPointMake(s * 0.52, s * 0.18)];
        [z addLineToPoint:CGPointMake(s * 0.42, s * 0.42)];
        [z addLineToPoint:CGPointMake(s * 0.58, s * 0.52)];
        [z addLineToPoint:CGPointMake(s * 0.46, s * 0.92)];
        z.lineWidth = MAX(1.5, s * 0.07);
        z.lineJoinStyle = kCGLineJoinMiter;
        [z stroke];
    }] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

@interface CLDDislikeButton : UIControl
@property (nonatomic, strong) UIImageView *icon;
@property (nonatomic, weak) UIStackView *stack;
@end
@implementation CLDDislikeButton
- (instancetype)init {
    if ((self = [super initWithFrame:CGRectMake(0, 0, 48, 48)])) {
        _icon = [[UIImageView alloc] initWithImage:CLDBrokenHeart(64)];
        _icon.contentMode = UIViewContentModeScaleAspectFit;
        _icon.tintColor = UIColor.whiteColor;
        _icon.layer.shadowColor = UIColor.blackColor.CGColor;   // TikTok's icons over video carry a soft shadow
        _icon.layer.shadowOpacity = 0.25;
        _icon.layer.shadowRadius = 2;
        _icon.layer.shadowOffset = CGSizeMake(0, 1);
        _icon.userInteractionEnabled = NO;
        [self addSubview:_icon];
        self.isAccessibilityElement = YES;
        self.accessibilityLabel = CLDL(@"Не интересно");
        self.accessibilityTraits = UIAccessibilityTraitButton;
        [self addTarget:self action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
    }
    return self;
}
- (CGSize)intrinsicContentSize { return CGSizeMake(48, 46); }
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat s = 34;
    _icon.frame = CGRectMake((self.bounds.size.width - s) / 2, (self.bounds.size.height - s) / 2, s, s);
}
- (void)setHighlighted:(BOOL)h {
    [super setHighlighted:h];
    [UIView animateWithDuration:0.12 animations:^{ self->_icon.transform = h ? CGAffineTransformMakeScale(0.88, 0.88) : CGAffineTransformIdentity; }];
}
- (void)showState:(BOOL)done animated:(BOOL)animated {
    UIColor *c = done ? CLDTheme.shared.accentBright : UIColor.whiteColor;
    if (!animated) { _icon.tintColor = c; return; }
    _icon.transform = CGAffineTransformMakeScale(0.6, 0.6);
    [UIView animateWithDuration:0.45 delay:0 usingSpringWithDamping:0.45 initialSpringVelocity:0.8 options:0 animations:^{
        self->_icon.transform = CGAffineTransformIdentity;
        self->_icon.tintColor = c;
    } completion:nil];
}
- (void)tapped {
    id aweme = nil;
    @try { aweme = [self.stack valueForKey:@"model"]; } @catch (__unused NSException *e) {}
    NSString *aid = CLDAwemeID(aweme);
    if (!aweme || !aid) return;
    if (!gDisliked) gDisliked = [NSMutableSet set];
    if ([gDisliked containsObject:aid]) { [self showState:YES animated:YES]; return; }
    Class m = NSClassFromString(@"AWEAwemeInteractionManager");
    SEL sel = NSSelectorFromString(@"dislikeAweme:withMethodType:enterFrom:enterMethod:completion:");
    Method meth = m ? class_getClassMethod(m, sel) : NULL;
    if (!meth) { CLDLog(@"dislike: TikTok's «not interested» is not there"); return; }
    NSMethodSignature *sig = [m methodSignatureForSelector:sel];
    const char *t3 = sig.numberOfArguments == 7 ? [sig getArgumentTypeAtIndex:3] : "";
    if (!sig || sig.numberOfArguments != 7 || [sig getArgumentTypeAtIndex:2][0] != '@' || !strchr("qQiIlL", t3[0])) {
        CLDLog(@"dislike: unexpected signature, not sent");
        return;
    }
    NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
    inv.target = m;
    inv.selector = sel;
    long long type = 0;
    NSString *from = @"homepage_hot", *how = @"click_button";
    void (^done)(id, id) = ^(__unused id a, __unused id b) {};
    __unsafe_unretained id doneArg = done;
    __unsafe_unretained id aw = aweme, fr = from, hw = how;
    [inv setArgument:&aw atIndex:2];
    [inv setArgument:&type atIndex:3];
    [inv setArgument:&fr atIndex:4];
    [inv setArgument:&hw atIndex:5];
    [inv setArgument:&doneArg atIndex:6];
    gHoldAweme = aweme;
    gHoldUntil = CACurrentMediaTime() + 8;
    @try { [inv invoke]; } @catch (NSException *e) { CLDLog(@"dislike: %@", e.reason); return; }
    [gDisliked addObject:aid];
    [[UIImpactFeedbackGenerator new] impactOccurred];
    [self showState:YES animated:YES];
    CLDLog(@"dislike: «not interested» sent for %@", aid);
}
@end

static const void *kDislikeKey = &kDislikeKey;
static UIView *CLDLikeViewIn(UIStackView *st) {
    for (UIView *v in st.arrangedSubviews) {
        NSString *n = NSStringFromClass(v.class);
        if ([n containsString:@"Like"] || [n containsString:@"Digg"]) return v;
        for (UIView *s in v.subviews) { NSString *sn = NSStringFromClass(s.class); if ([sn containsString:@"Like"] || [sn containsString:@"Digg"]) return v; }
    }
    return nil;
}

%hook TTKFeedRightInteractionStackView
- (void)layoutSubviews {
    %orig;
    @try {
        UIStackView *st = (UIStackView *)self;
        if (![st isKindOfClass:UIStackView.class]) return;
        CLDDislikeButton *b = objc_getAssociatedObject(self, kDislikeKey);
        if (!CLDDislikeOn()) { if (b) { [st removeArrangedSubview:b]; [b removeFromSuperview]; objc_setAssociatedObject(self, kDislikeKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); } return; }
        UIView *like = CLDLikeViewIn(st);
        if (!like) return;
        if (!b) {
            b = [CLDDislikeButton new];
            b.stack = st;
            objc_setAssociatedObject(self, kDislikeKey, b, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        NSUInteger li = [st.arrangedSubviews indexOfObject:like], bi = [st.arrangedSubviews indexOfObject:b];
        if (li != NSNotFound && bi != li + 1) {
            if (bi != NSNotFound) [st removeArrangedSubview:b];
            li = [st.arrangedSubviews indexOfObject:like];
            [st insertArrangedSubview:b atIndex:li + 1];
        }
        id aweme = nil;
        @try { aweme = [st valueForKey:@"model"]; } @catch (__unused NSException *e) {}
        NSString *aid = CLDAwemeID(aweme);
        [b showState:aid && [gDisliked containsObject:aid] animated:NO];
    } @catch (__unused NSException *e) {}
}
// the column only passes touches to its own elements: ours is one of them
- (UIView *)hitTest:(CGPoint)p withEvent:(UIEvent *)e {
    CLDDislikeButton *b = objc_getAssociatedObject(self, kDislikeKey);
    if (b && !b.hidden && b.superview && CGRectContainsPoint(b.frame, p)) return b;
    return %orig;
}
%end

// TikTok drops a «not interested» video from the feed through this notice; for ours it is held back (the video stays)
%hook AWEAwemeInteractionManager
+ (void)postDislikeNotificationWithAweme:(id)aweme {
    if (aweme && aweme == gHoldAweme && CACurrentMediaTime() < gHoldUntil) { CLDLog(@"dislike: the feed keeps the video"); return; }
    %orig;
}
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    %init;
}
