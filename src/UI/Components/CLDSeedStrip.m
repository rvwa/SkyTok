// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDTouch.h"
#import "CLDSeedStrip.h"
#import "CLDTheme.h"
#import "CLDLoc.h"

static CGFloat gSeedScroll = -1;   // the row's horizontal position, kept across rebuilds (the home and the page share it)

@interface CLDSeedDisc : UIControl
@property (nonatomic, copy) NSArray<UIColor *> *parts;
@property (nonatomic) BOOL chosen, systemDot;
@property (nonatomic) CGFloat circle;
@end
@implementation CLDSeedDisc
- (instancetype)init { if ((self = [super init])) { self.backgroundColor = UIColor.clearColor; self.opaque = NO; } return self; }
- (void)drawRect:(CGRect)rect {
    CGFloat d = self.circle, x = (self.bounds.size.width - d) / 2, y = (self.bounds.size.height - d) / 2;
    CGRect c = CGRectMake(x, y, d, d);
    BOOL md = CLDTheme.shared.design == CLDDesignMaterial && d < 40;   // 23.12 (the package): the home card's dots, two halves, the ring outside
    if (self.chosen && !md) c = CGRectInset(c, 4, 4);
    CGContextRef cx = UIGraphicsGetCurrentContext();
    CGContextSaveGState(cx);
    [[UIBezierPath bezierPathWithOvalInRect:c] addClip];
    UIColor *p = self.parts.count > 0 ? self.parts[0] : UIColor.grayColor;
    UIColor *s = self.parts.count > 1 ? self.parts[1] : p, *t = self.parts.count > 2 ? self.parts[2] : p;
    [p setFill]; UIRectFill(CGRectMake(c.origin.x, c.origin.y, c.size.width, c.size.height / 2));
    [md ? t : s setFill]; UIRectFill(CGRectMake(c.origin.x, CGRectGetMidY(c), c.size.width / 2, c.size.height / 2));
    [t setFill]; UIRectFill(CGRectMake(CGRectGetMidX(c), CGRectGetMidY(c), c.size.width / 2, c.size.height / 2));
    CGContextRestoreGState(cx);
    if (self.systemDot && !md) {   // the system one: a small dot in the middle, in the ink of its upper half
        CGFloat r = MAX(3, d * 0.08);
        [[CLDTheme.shared inkOn:p] setFill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(CGRectGetMidX(c) - r, CGRectGetMidY(c) - r, r * 2, r * 2)] fill];
    }
    if (self.chosen && md) {
        UIBezierPath *ring = [UIBezierPath bezierPathWithOvalInRect:CGRectInset(c, -2, -2)];
        ring.lineWidth = 1.6;
        [[CLDTheme.shared packageLight:0x19457A dark:0xFFFFFF] setStroke];
        [ring stroke];
        return;
    }
    if (self.chosen) {
        UIBezierPath *ring = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(x + 1.25, y + 1.25, d - 2.5, d - 2.5)];
        ring.lineWidth = 2.5;
        [CLDTheme.shared.textPrimary setStroke];
        [ring stroke];
    }
}
@end

@interface CLDSeedStrip () <UIScrollViewDelegate>
@end
@implementation CLDSeedStrip {
    UIScrollView *_scroll;
    CGFloat _circle, _step;
}
- (instancetype)initWithCircle:(CGFloat)circle step:(CGFloat)step {
    if (!(self = [super init])) return nil;
    _circle = circle; _step = CLDTheme.shared.design == CLDDesignMaterial ? step : MAX(step, 40);   // every sample 44 pt high, 40 wide at the least (38 in Material 3)
    _scroll = [CLDTouchScroll new];
    _scroll.showsHorizontalScrollIndicator = NO;
    _scroll.alwaysBounceHorizontal = YES;
    _scroll.delegate = self;
    _scroll.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:_scroll];
    [NSLayoutConstraint activateConstraints:@[
        [_scroll.topAnchor constraintEqualToAnchor:self.topAnchor], [_scroll.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
        [_scroll.leadingAnchor constraintEqualToAnchor:self.leadingAnchor], [_scroll.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [self.heightAnchor constraintEqualToConstant:MAX(circle + 8, 44)],
    ]];
    BOOL dark = !CLDThemeLightNow();
    NSInteger chosen = [CLDTheme materialSeedIndex];
    NSArray<NSNumber *> *seeds = [CLDTheme materialSeeds];
    __weak typeof(self) ws = self;
    for (NSUInteger i = 0; i < seeds.count; i++) {
        CLDSeedDisc *d = [CLDSeedDisc new];
        d.circle = circle;
        d.parts = [CLDTheme materialSwatch:(uint32_t)seeds[i].unsignedIntValue dark:dark];
        d.chosen = (NSInteger)i == chosen;
        d.systemDot = i == 0;
        d.frame = CGRectMake(i * _step, 0, _step, MAX(circle + 8, 44));
        d.isAccessibilityElement = YES;
        d.accessibilityTraits = UIAccessibilityTraitButton | (d.chosen ? UIAccessibilityTraitSelected : 0);
        d.accessibilityLabel = i == 0 ? CLDL(@"Небо") : [NSString stringWithFormat:@"#%06X", seeds[i].unsignedIntValue];
        [d addAction:[UIAction actionWithHandler:^(__unused UIAction *a) {
            CLDHapticSelect();
            if (ws.onPick) ws.onPick((NSInteger)i);
        }] forControlEvents:UIControlEventTouchUpInside];
        [_scroll addSubview:d];
    }
    _scroll.contentSize = CGSizeMake(seeds.count * _step, MAX(circle + 8, 44));
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    for (UIView *v in _scroll.subviews) if ([v isKindOfClass:CLDSeedDisc.class]) {
        CGRect f = v.frame; f.size.height = self.bounds.size.height; v.frame = f; [v setNeedsDisplay];
    }
    CGFloat maxX = MAX(0, _scroll.contentSize.width - _scroll.bounds.size.width);
    if (gSeedScroll >= 0 && _scroll.bounds.size.width > 0 && !_scroll.isTracking && !_scroll.isDecelerating)
        _scroll.contentOffset = CGPointMake(MIN(gSeedScroll, maxX), 0);
}
- (void)scrollViewDidScroll:(UIScrollView *)s { if (s.isTracking || s.isDecelerating) gSeedScroll = s.contentOffset.x; }
@end
