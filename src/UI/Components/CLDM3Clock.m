// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDM3Clock.h"
#import "CLDM3Foot.h"
#import "CLDM3Motion.h"
#import "CLDHostTheme.h"
#import "CLDMenuFont.h"
#import "CLDField.h"
#import "CLDGlyph.h"
#import "CLDTheme.h"
#import "CLDTouch.h"
#import "CLDBento.h"
#import "CLDLoc.h"

static UIColor *Role(CLDRole r) { return [CLDTheme.shared role:r]; }
static CGFloat Tall(CGFloat h) { return round(h * MAX(1, CLDMenuTextScale())); }

// The dial 256 with the numbers' rings at 101 and 69, its handle 48; the fields 114 × 80 over it, 96 × 72 where one types;
// 24 in from every edge, the words 20 over the fields, the dial 36 under them, the buttons 24 lower.
static const CGFloat kDial = 256, kOuter = 101, kInner = 69, kHandle = 48, kColon = 24, kPad = 24, kLead = 20, kToDial = 36, kToActs = 24, kAct = 40;
static const CGSize kField = { 114, 80 }, kTyped = { 96, 72 };
static const CGFloat kDigits = 57, kTypedDigits = 45;   // display large, display medium

#pragma mark - a field

@interface CLDM3ClockField : CLDPressControl <CLDRethemed>
@property (nonatomic, readonly) UITextField *digits;    // takes the finger only while the time is typed
@property (nonatomic, copy) void (^onTap)(void);
@property (nonatomic, copy) void (^onStep)(NSInteger by);
@property (nonatomic) BOOL typed, lit, edge;            // edge: one types in it now
- (void)stand:(CGRect)frame scale:(CGFloat)k;
@end
@implementation CLDM3ClockField
- (instancetype)initWithName:(NSString *)name {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    self.layer.cornerRadius = 8;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    _digits = [CLDField new];
    _digits.textAlignment = NSTextAlignmentCenter;
    _digits.font = [CLDTheme.shared m3FontOfSize:kDigits / MAX(1, CLDMenuTextScale()) wght:400];   // already as large as the field takes
    _digits.keyboardType = UIKeyboardTypeASCIICapableNumberPad;
    _digits.userInteractionEnabled = NO;
    _digits.accessibilityLabel = self.accessibilityLabel = name;
    [self addSubview:_digits];
    self.isAccessibilityElement = YES;
    [self addTarget:self action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
    [self cldRetheme];
    return self;
}
- (void)tapped { if (self.onTap) self.onTap(); }
// The digits are set once, in the large size, and scaled: going over to typing they shrink with their field.
- (void)stand:(CGRect)f scale:(CGFloat)k {
    self.bounds = CGRectMake(0, 0, f.size.width, f.size.height);
    self.center = CGPointMake(CGRectGetMidX(f), CGRectGetMidY(f));
    _digits.transform = CGAffineTransformIdentity;
    _digits.bounds = CGRectMake(0, 0, f.size.width / k, f.size.height / k);
    _digits.center = CGPointMake(f.size.width / 2, f.size.height / 2);
    _digits.transform = CGAffineTransformMakeScale(k, k);
    [_digits layoutIfNeeded];
}
- (void)setTyped:(BOOL)typed {
    _typed = typed;
    _digits.userInteractionEnabled = typed;
    self.isAccessibilityElement = !typed;
}
- (void)setLit:(BOOL)lit { _lit = lit; [self cldRetheme]; }
- (void)setEdge:(BOOL)edge { _edge = edge; [self cldRetheme]; }
- (void)cldRetheme {
    self.backgroundColor = Role(_lit ? CLDRolePrimaryContainer : CLDRoleSheetRow);
    _digits.textColor = Role(_lit ? CLDRoleOnContainer : CLDRoleOnSurface);
    _digits.tintColor = Role(CLDRolePrimary);
    _digits.keyboardAppearance = CLDTheme.shared.menuLight ? UIKeyboardAppearanceLight : UIKeyboardAppearanceDark;
    self.layer.borderColor = Role(CLDRolePrimary).CGColor;
    self.layer.borderWidth = _edge ? 2 : 0;
    self.accessibilityTraits = UIAccessibilityTraitAdjustable | (_lit ? UIAccessibilityTraitSelected : 0);
}
- (void)accessibilityIncrement { if (self.onStep) self.onStep(1); }
- (void)accessibilityDecrement { if (self.onStep) self.onStep(-1); }
@end

#pragma mark - the dial

@interface CLDM3Dial : UIView <CLDRethemed>
@property (nonatomic) CGFloat angle, reach, mix;   // where the hand stands (0 at the top, clockwise), its length, 0 hours … 1 minutes
@property (nonatomic) BOOL between;                // a minute with no number of its own: a dot in the handle
@end
@implementation CLDM3Dial
- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.backgroundColor = UIColor.clearColor;
    self.opaque = NO;
    self.contentMode = UIViewContentModeRedraw;
    return self;
}
- (void)cldRetheme { [self setNeedsDisplay]; }
- (void)numbers:(UIColor *)ink {
    CGPoint o = CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds));
    UIFont *face = [CLDTheme.shared m3FontOfSize:16 / MAX(1, CLDMenuTextScale() / 1.2) wght:400];   // two rings: a fifth larger at the most
    void (^put)(NSString *, CGFloat, NSInteger, CGFloat) = ^(NSString *s, CGFloat r, NSInteger at, CGFloat alpha) {
        if (alpha < 0.01) return;
        NSDictionary *look = @{ NSFontAttributeName: face, NSForegroundColorAttributeName: [ink colorWithAlphaComponent:alpha] };
        CGSize z = [s sizeWithAttributes:look];
        CGFloat a = at * M_PI / 6;
        [s drawAtPoint:CGPointMake(o.x + sin(a) * r - z.width / 2, o.y - cos(a) * r - z.height / 2) withAttributes:look];
    };
    for (NSInteger i = 0; i < 12; i++) {
        put(i ? [NSString stringWithFormat:@"%ld", (long)i] : @"00", kOuter, i, 1 - _mix);
        put([NSString stringWithFormat:@"%ld", (long)(12 + i)], kInner, i, 1 - _mix);
        put([NSString stringWithFormat:@"%02ld", (long)(i * 5)], kOuter, i, _mix);
    }
}
- (void)drawRect:(__unused CGRect)rect {
    CGContextRef c = UIGraphicsGetCurrentContext();
    CGPoint o = CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds)), p = CGPointMake(o.x + sin(_angle) * _reach, o.y - cos(_angle) * _reach);
    CGRect hold = CGRectMake(p.x - kHandle / 2, p.y - kHandle / 2, kHandle, kHandle);
    [Role(CLDRoleSheetRow) setFill];
    CGContextFillEllipseInRect(c, self.bounds);
    [self numbers:Role(CLDRoleOnSurface)];
    UIColor *hand = Role(CLDRolePrimary), *on = Role(CLDRoleOnPrimary);
    [hand set];
    CGContextSetLineWidth(c, 2);
    CGContextMoveToPoint(c, o.x, o.y);
    CGContextAddLineToPoint(c, p.x, p.y);
    CGContextStrokePath(c);
    CGContextFillEllipseInRect(c, CGRectMake(o.x - 4, o.y - 4, 8, 8));
    CGContextFillEllipseInRect(c, hold);
    CGContextSaveGState(c);
    CGContextAddEllipseInRect(c, hold);
    CGContextClip(c);
    if (_between) { [on setFill]; CGContextFillEllipseInRect(c, CGRectMake(p.x - 2, p.y - 2, 4, 4)); }
    else [self numbers:on];
    CGContextRestoreGState(c);
}
@end

#pragma mark - the buttons under it

// A text button, or a picture with no ground: 40 high, 48 under the finger; held it shows its ground and its corners go to 8.
@interface CLDM3ClockAct : CLDReachButton <CLDRethemed>
@property (nonatomic) CLDRole ink;
@end
@implementation CLDM3ClockAct
+ (instancetype)title:(NSString *)title ink:(CLDRole)ink {
    CLDM3ClockAct *b = [self buttonWithType:UIButtonTypeCustom];
    b.ink = ink;
    b.reach = UIEdgeInsetsMake(4, 4, 4, 4);
    b.adjustsImageWhenHighlighted = NO;
    b.layer.cornerRadius = Tall(kAct) / 2;
    b.layer.cornerCurve = kCACornerCurveContinuous;
    if (title) {
        [b setTitle:title forState:UIControlStateNormal];
        b.titleLabel.font = [CLDTheme.shared menuFontOfSize:14 weight:UIFontWeightMedium];
        b.titleLabel.adjustsFontSizeToFitWidth = YES;
        b.titleLabel.minimumScaleFactor = 0.7;
        b.contentEdgeInsets = UIEdgeInsetsMake(0, 16, 0, 16);
    }
    [b cldRetheme];
    return b;
}
- (CGFloat)wide { return self.currentTitle ? MAX(48, ceil([self.titleLabel sizeThatFits:CGSizeMake(400, 40)].width) + 32) : Tall(kAct); }
- (void)cldRetheme {
    UIColor *c = Role(self.ink);
    [self setTitleColor:c forState:UIControlStateNormal];
    self.tintColor = c;
    self.backgroundColor = [c colorWithAlphaComponent:self.highlighted ? 0.1 : 0];
}
- (void)setEnabled:(BOOL)on { [super setEnabled:on]; self.alpha = on ? 1 : 0.38; }
- (void)setHighlighted:(BOOL)on {
    BOOL was = self.highlighted;
    [super setHighlighted:on];
    if (was == on) return;
    if (on) CLDHapticReady();
    CLDSpringRun(CLDSpringFast, ^{ self.layer.cornerRadius = on ? 8 : self.bounds.size.height / 2; }, nil);
    CLDSpringRun(CLDSpringEffect, ^{ self.backgroundColor = [Role(self.ink) colorWithAlphaComponent:on ? 0.1 : 0]; }, nil);
}
@end

#pragma mark - the dialog

@interface CLDM3Clock () <UITextFieldDelegate>
@end
@implementation CLDM3Clock {
    NSInteger _hour, _minute;
    void (^_done)(NSInteger, NSInteger);
    UIView *_dim, *_card, *_body;          // the card carries the shadow, its body cuts what is inside at the corners
    UILabel *_head, *_colon, *_underHours, *_underMinutes;
    CLDM3ClockField *_hours, *_minutes, *_focus;
    CLDM3Dial *_dial;
    CLDM3ClockAct *_turn, *_cancel, *_ok;
    BOOL _typing, _onMinutes, _dragged, _closing;
    CGPoint _down;
    CGFloat _keyboard;
}
+ (void)showHour:(NSInteger)hour minute:(NSInteger)minute done:(void (^)(NSInteger, NSInteger))done {
    UIWindow *win = nil;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if (![s isKindOfClass:UIWindowScene.class] || s.activationState != UISceneActivationStateForegroundActive) continue;
        for (UIWindow *w in ((UIWindowScene *)s).windows) if (w.isKeyWindow) win = w;
    }
    if (!win) return;
    CLDM3Clock *c = [[self alloc] initWithFrame:win.bounds hour:hour minute:minute];
    c->_done = [done copy];
    [win addSubview:c];
    [c layoutIfNeeded];
    [NSNotificationCenter.defaultCenter addObserver:c selector:@selector(keyboard:) name:UIKeyboardWillChangeFrameNotification object:nil];
    CLDHostThemeKeep(c);
    CLDM3DialogIn(c->_dim, c->_card);
    UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, c->_hours);
}
- (instancetype)initWithFrame:(CGRect)frame hour:(NSInteger)hour minute:(NSInteger)minute {
    if (!(self = [super initWithFrame:frame])) return nil;
    CLDTheme *t = CLDTheme.shared;
    _hour = MAX(0, MIN(23, hour));
    _minute = MAX(0, MIN(59, minute));
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.accessibilityViewIsModal = YES;
    _dim = [UIView new];
    [_dim addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(leave)]];
    _card = [UIView new];
    _card.layer.shadowColor = UIColor.blackColor.CGColor;
    _card.layer.shadowOpacity = 0.2;
    _card.layer.shadowRadius = 8;
    _card.layer.shadowOffset = CGSizeMake(0, 4);
    _body = [UIView new];
    _body.clipsToBounds = YES;
    for (UIView *v in @[_card, _body]) {
        v.layer.cornerRadius = 28;
        v.layer.cornerCurve = kCACornerCurveContinuous;
        CLDWear(v, CLDRoleSheet, -1);
    }
    [self addSubview:_dim];
    [self addSubview:_card];
    [_card addSubview:_body];

    _head = [self words:nil];
    _head.font = [t menuFontOfSize:12 weight:UIFontWeightMedium];
    _head.textAlignment = NSTextAlignmentNatural;
    _head.accessibilityTraits = UIAccessibilityTraitHeader;
    _underHours = [self words:CLDL(@"Часы")];
    _underMinutes = [self words:CLDL(@"Минуты")];
    __weak typeof(self) ws = self;
    _hours = [[CLDM3ClockField alloc] initWithName:CLDL(@"Часы")];
    _minutes = [[CLDM3ClockField alloc] initWithName:CLDL(@"Минуты")];
    _hours.onTap = ^{ CLDHapticSelect(); [ws turnTo:NO]; };
    _minutes.onTap = ^{ CLDHapticSelect(); [ws turnTo:YES]; };
    _hours.onStep = ^(NSInteger by) { [ws step:by minutes:NO]; };
    _minutes.onStep = ^(NSInteger by) { [ws step:by * 5 minutes:YES]; };
    for (CLDM3ClockField *f in @[_hours, _minutes]) {
        f.digits.delegate = self;
        [f.digits addTarget:self action:@selector(typed:) forControlEvents:UIControlEventEditingChanged];
    }
    _colon = [self words:@":"];
    _colon.font = _hours.digits.font;
    _colon.isAccessibilityElement = NO;
    CLDWear(_colon, -1, CLDRoleOnSurface);
    _dial = [CLDM3Dial new];
    // it begins with the touch: the hand follows the finger from its first point
    UILongPressGestureRecognizer *g = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(touch:)];
    g.minimumPressDuration = 0;
    [_dial addGestureRecognizer:g];
    _turn = [CLDM3ClockAct title:nil ink:CLDRoleOnSurfaceVariant];
    _cancel = [CLDM3ClockAct title:CLDL(@"Отмена") ink:CLDRolePrimary];
    _ok = [CLDM3ClockAct title:CLDL(@"ОК") ink:CLDRolePrimary];
    [_turn addTarget:self action:@selector(turnOver) forControlEvents:UIControlEventTouchUpInside];
    [_cancel addTarget:self action:@selector(leave) forControlEvents:UIControlEventTouchUpInside];
    [_ok addTarget:self action:@selector(accept) forControlEvents:UIControlEventTouchUpInside];
    for (UIView *v in @[_head, _dial, _hours, _colon, _minutes, _underHours, _underMinutes, _turn, _cancel, _ok]) [_body addSubview:v];
    _typing = ![self dialFits];
    _turn.hidden = _typing;
    [self titles];
    [self looks];
    [self say];
    return self;
}
- (UILabel *)words:(NSString *)text {
    UILabel *l = [UILabel new];
    l.text = text;
    l.font = [CLDTheme.shared menuFontOfSize:12 weight:UIFontWeightRegular];
    l.textAlignment = NSTextAlignmentCenter;
    CLDWear(l, -1, CLDRoleOnSurfaceVariant);
    return l;
}

#pragma mark places

- (CGFloat)headHigh { return ceil(_head.font.lineHeight); }
- (CGFloat)uprightHigh { return kPad + [self headHigh] + kLead + kField.height + kToDial + kDial + kToActs + Tall(kAct) + kPad; }
- (CGFloat)sideWide { return kPad + kField.width * 2 + kColon + kToDial + kDial + kPad; }
- (UIEdgeInsets)edges { return (self.window ?: self).safeAreaInsets; }
- (CGSize)room {   // with no keyboard
    UIEdgeInsets sa = [self edges];
    CGSize s = self.bounds.size;
    return CGSizeMake(s.width - sa.left - sa.right - 16, s.height - sa.top - sa.bottom - 16);
}
- (BOOL)upright { return [self room].height >= [self uprightHigh]; }
- (BOOL)dialFits { return [self upright] || ([self room].width >= [self sideWide] && [self room].height >= kPad * 2 + kDial); }
- (void)layoutSubviews {
    [super layoutSubviews];
    BOOL fits = [self dialFits];
    if (!fits && !_typing) { _typing = YES; [self titles]; [self looks]; }   // the window has become too low for a dial
    _turn.hidden = !fits;
    [self place];
}
- (void)safeAreaInsetsDidChange { [super safeAreaInsetsDidChange]; [self setNeedsLayout]; }
- (void)place {
    CGSize S = self.bounds.size;
    UIEdgeInsets sa = [self edges];
    CGFloat act = Tall(kAct), head = [self headHigh], cw = [_cancel wide], ow = [_ok wide], acts = 16 + act + 8 + cw + 8 + ow + kPad;
    BOOL side = !_typing && ![self upright];
    CGSize f = _typing ? kTyped : kField;
    CGFloat two = f.width * 2 + kColon, W, H, x, y = kPad + head + kLead;
    if (_typing) {
        W = MAX(two + kPad * 2, acts);
        H = y + f.height + 7 + ceil(_underHours.font.lineHeight) + kToActs + act + kPad;
    } else if (side) {
        W = [self sideWide];
        H = kPad * 2 + kDial;
    } else {
        W = MAX(kDial + kPad * 2, acts);
        H = [self uprightHigh];
    }
    W = MIN(W, S.width - 16);
    CGFloat col = side ? kPad * 2 + two : W;   // what the fields and the buttons stand in
    if (acts > col) cw = MAX(48, cw - (acts - col));
    x = (col - two) / 2;
    if (side) y = MAX(y, (H - f.height) / 2);
    CGFloat top = sa.top + 8, foot = S.height - MAX(_keyboard, sa.bottom) - 8;
    _dim.frame = self.bounds;
    _card.bounds = CGRectMake(0, 0, W, H);
    _card.center = CGPointMake(S.width / 2, top + MAX(H, foot - top) / 2);
    _body.frame = _card.bounds;
    BOOL rtl = self.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
    CGRect (^at)(CGFloat, CGFloat, CGFloat, CGFloat) = ^(CGFloat l, CGFloat t, CGFloat w, CGFloat h) { return CGRectMake(rtl ? W - l - w : l, t, w, h); };
    CGFloat k = (_typing ? kTypedDigits : kDigits) / kDigits, ax = x, bx = x + f.width + kColon;
    if (rtl) { CGFloat s = side ? W - col : 0; ax += s; bx += s; }   // a time reads from left to right everywhere
    _head.frame = at(kPad, kPad, col - kPad * 2, head);
    [_hours stand:CGRectMake(ax, y, f.width, f.height) scale:k];
    [_minutes stand:CGRectMake(bx, y, f.width, f.height) scale:k];
    _colon.frame = CGRectMake(ax + f.width, y, kColon, f.height);
    CGFloat under = ceil(_underHours.font.lineHeight);
    _underHours.frame = CGRectMake(ax, y + f.height + 7, f.width, under);
    _underMinutes.frame = CGRectMake(bx, y + f.height + 7, f.width, under);
    _dial.frame = side ? at(W - kPad - kDial, kPad, kDial, kDial) : CGRectMake((W - kDial) / 2, kPad + head + kLead + kField.height + kToDial, kDial, kDial);
    CGFloat ay = H - kPad - act;
    _turn.frame = at(16, ay, act, act);
    _ok.frame = at(col - kPad - ow, ay, ow, act);
    _cancel.frame = at(col - kPad - ow - 8 - cw, ay, cw, act);
}
- (void)keyboard:(NSNotification *)n {
    if (!self.window) return;
    CGRect k = [self convertRect:[n.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue] fromView:nil];
    BOOL docked = k.size.height > 1 && CGRectGetMaxY(k) >= CGRectGetMaxY(self.bounds) - 1;   // a floating one covers nothing for long
    _keyboard = docked ? MAX(0, CGRectGetMaxY(self.bounds) - CGRectGetMinY(k)) : 0;
    CLDSpringRun(CLDSpringDefault, ^{ [self place]; }, nil);
}

#pragma mark what it shows

- (void)titles {
    _head.text = _typing ? CLDL(@"Введите время") : CLDL(@"Выберите время");
    [_turn setImage:[UIImage cld_glyph:_typing ? @"clock" : @"keyboard" box:24] forState:UIControlStateNormal];
    _turn.accessibilityLabel = _typing ? CLDL(@"Выбрать на циферблате") : CLDL(@"Ввести с клавиатуры");
}
- (void)looks {
    _hours.typed = _minutes.typed = _typing;
    for (CLDM3ClockField *f in @[_hours, _minutes]) {
        f.edge = _typing && f == _focus;
        f.lit = _typing ? f == _focus : _onMinutes == (f == _minutes);
    }
    _underHours.alpha = _underMinutes.alpha = _typing ? 1 : 0;
    _dial.alpha = _typing ? 0 : 1;
    _dial.userInteractionEnabled = !_typing;
}
- (CGFloat)angleNow { return _onMinutes ? _minute * M_PI / 30 : (_hour % 12) * M_PI / 6; }
- (CGFloat)reachNow { return !_onMinutes && _hour >= 12 ? kInner : kOuter; }
- (void)say {
    NSString *h = [NSString stringWithFormat:@"%02ld", (long)_hour], *m = [NSString stringWithFormat:@"%02ld", (long)_minute];
    if (_focus != _hours) _hours.digits.text = h;
    if (_focus != _minutes) _minutes.digits.text = m;
    _hours.accessibilityValue = h;
    _minutes.accessibilityValue = m;
    _dial.between = _onMinutes && _minute % 5;
    if (_typing || !_dial.reach) {   // nobody sees it move
        for (NSString *key in @[@"angle", @"reach", @"mix"]) CLDMotionStop(_dial, key);
        _dial.angle = [self angleNow];
        _dial.reach = [self reachNow];
        _dial.mix = _onMinutes ? 1 : 0;
    }
    [_dial setNeedsDisplay];
}
// The hand goes to its place the short way round.
- (void)aim {
    __weak CLDM3Dial *d = _dial;
    CGFloat to = [self angleNow];
    to += 2 * M_PI * round((_dial.angle - to) / (2 * M_PI));
    CLDSpringTo(_dial, @"angle", CLDSpringDefault, _dial.angle, to, ^(CGFloat v) { d.angle = v; [d setNeedsDisplay]; }, nil);
    CLDSpringTo(_dial, @"reach", CLDSpringDefault, _dial.reach, [self reachNow], ^(CGFloat v) { d.reach = v; [d setNeedsDisplay]; }, nil);
}
- (void)turnTo:(BOOL)minutes {
    if (minutes == _onMinutes || _typing) return;
    _onMinutes = minutes;
    __weak CLDM3Dial *d = _dial;
    CLDSpringRun(CLDSpringSlowEffect, ^{ [self looks]; }, nil);
    CLDSpringTo(_dial, @"mix", CLDSpringSlowEffect, _dial.mix, minutes ? 1 : 0, ^(CGFloat v) { d.mix = MAX(0, MIN(1, v)); [d setNeedsDisplay]; }, nil);
    [self say];
    [self aim];
}
- (void)step:(NSInteger)by minutes:(BOOL)minutes {
    if (minutes) _minute = (_minute + by + 60) % 60; else _hour = (_hour + by + 24) % 24;
    [self turnTo:minutes];
    [self say];
    [self aim];
}

#pragma mark the finger on the dial

- (void)take:(CGPoint)p whole:(BOOL)whole {
    CGFloat dx = p.x - CGRectGetMidX(_dial.bounds), dy = p.y - CGRectGetMidY(_dial.bounds), far = hypot(dx, dy);
    if (far < 12) return;   // over the middle the direction means nothing
    CGFloat a = atan2(dx, -dy);
    if (a < 0) a += 2 * M_PI;
    NSInteger was = _onMinutes ? _minute : _hour;
    if (_onMinutes) _minute = whole ? ((NSInteger)lround(a / (M_PI / 6)) % 12) * 5 : (NSInteger)lround(a / (M_PI / 30)) % 60;
    else _hour = (NSInteger)lround(a / (M_PI / 6)) % 12 + (far < (kOuter + kInner) / 2 ? 12 : 0);
    if (was == (_onMinutes ? _minute : _hour)) return;
    CLDHapticSelect();
    [self say];
    [self aim];
}
- (void)touch:(UILongPressGestureRecognizer *)g {
    CGPoint p = [g locationInView:_dial];
    if (g.state == UIGestureRecognizerStateBegan) { _down = p; _dragged = NO; [self take:p whole:YES]; return; }
    if (g.state == UIGestureRecognizerStateChanged) {
        if (!_dragged && hypot(p.x - _down.x, p.y - _down.y) < 6) return;
        _dragged = YES;
        [self take:p whole:NO];
        return;
    }
    if (g.state == UIGestureRecognizerStateEnded && !_onMinutes) [self turnTo:YES];   // the hour is there: on to the minutes
}

#pragma mark typing

- (void)turnOver {
    CLDHapticLight();
    if (_typing) [self say];   // the hand stands at what was typed
    _typing = !_typing;
    [UIView transitionWithView:_head duration:CLDMenuCalm() ? 0 : 0.2 options:UIViewAnimationOptionTransitionCrossDissolve animations:^{ [self titles]; } completion:nil];
    _hours.typed = _minutes.typed = _typing;
    if (_typing) [(_onMinutes ? _minutes : _hours).digits becomeFirstResponder];
    else [self endEditing:YES];
    [self say];
    CLDSpringRun(CLDSpringSlowEffect, ^{ [self looks]; }, nil);
    CLDSpringRun(CLDSpringDefault, ^{ [self place]; }, nil);
    UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification, _typing ? (UIView *)(_onMinutes ? _minutes : _hours).digits : _onMinutes ? _minutes : _hours);
}
- (CLDM3ClockField *)of:(UITextField *)f { return f == _minutes.digits ? _minutes : _hours; }
- (void)textFieldDidBeginEditing:(UITextField *)f {
    _focus = [self of:f];
    _onMinutes = _focus == _minutes;
    CLDSpringRun(CLDSpringSlowEffect, ^{ [self looks]; }, nil);
    dispatch_async(dispatch_get_main_queue(), ^{ if (f.isFirstResponder) [f selectAll:nil]; });   // the first digit replaces what was there
}
- (void)textFieldDidEndEditing:(UITextField *)f {
    if (_focus == [self of:f]) _focus = nil;
    [self say];
    _ok.enabled = YES;
    CLDSpringRun(CLDSpringSlowEffect, ^{ [self looks]; }, nil);
}
- (BOOL)textField:(UITextField *)f shouldChangeCharactersInRange:(NSRange)r replacementString:(NSString *)s {
    NSString *now = [f.text ?: @"" stringByReplacingCharactersInRange:r withString:s];
    if ([now rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"0123456789"].invertedSet].length) return NO;
    BOOL ok = now.length <= 2 && now.integerValue <= (f == _minutes.digits ? 59 : 23);
    if (!ok) [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeError];
    return ok;
}
- (void)typed:(UITextField *)f {
    NSUInteger n = f.text.length;
    _ok.enabled = n > 0;
    if (!n) return;
    if (f == _minutes.digits) _minute = f.text.integerValue; else _hour = f.text.integerValue;
    if (n == 2 && f == _hours.digits) [_minutes.digits becomeFirstResponder];
}
- (BOOL)textFieldShouldReturn:(UITextField *)f {   // a real keyboard
    if (f == _hours.digits) [_minutes.digits becomeFirstResponder];
    else if (_ok.enabled) [self accept];
    return NO;
}

#pragma mark the end

- (void)accept { CLDHapticLight(); [self leaveWith:_done]; }
- (void)leave { [self leaveWith:nil]; }
- (void)leaveWith:(void (^)(NSInteger, NSInteger))done {
    if (_closing) return;
    _closing = YES;
    self.userInteractionEnabled = NO;
    [NSNotificationCenter.defaultCenter removeObserver:self];
    [self endEditing:YES];
    CLDM3DialogOut(_dim, _card, ^{
        [self removeFromSuperview];
        if (done) done(self->_hour, self->_minute);
    });
}
- (BOOL)accessibilityPerformEscape { [self leave]; return YES; }
- (NSArray<UIKeyCommand *> *)keyCommands { return @[[UIKeyCommand keyCommandWithInput:UIKeyInputEscape modifierFlags:0 action:@selector(leave)]]; }
@end
