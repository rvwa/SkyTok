// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// Sizes and colours: frame 31 of the owner's package. Behaviour: Google's Material 3 Expressive — lists (segmented, gap 2,
// corners to 16 while held or chosen, the leading picture turns into a check), icon buttons (corners to 12 while held),
// app bars (the large name goes into the bar as the page scrolls), search, filter chips, floating toolbar.
#import "CLDField.h"
#import "CLDM3Table.h"
#import "CLDBento.h"
#import "CLDGlyph.h"
#import "CLDHostTheme.h"
#import "CLDLoc.h"
#import "CLDM3Foot.h"
#import "CLDM3Motion.h"
#import "CLDMenuFont.h"
#import "CLDPanel.h"
#import "CLDRowView.h"
#import "CLDTheme.h"

UIBezierPath *CLDFourCorners(CGRect b, const CGFloat c[4]);

static const CGFloat kSide = 15, kGap = 2;

BOOL CLDM3TableOn(void) { return CLDTheme.shared.design == CLDDesignMaterial; }
static UIColor *Role(CLDRole r) { return [CLDTheme.shared role:r]; }
static UIFont *Face(CGFloat size, CGFloat wght) { return [CLDTheme.shared m3FontOfSize:size wght:wght]; }
static CGFloat Tall(CGFloat h) { return round(h * MAX(1, CLDMenuTextScale())); }
static CGFloat High(UILabel *l, CGFloat w) { return l.text.length ? ceil([l sizeThatFits:CGSizeMake(w, CGFLOAT_MAX)].height) : 0; }

#pragma mark - round button

static const CGFloat kRound = 40;   // the reference's round button; 52 to touch
@interface CLDM3Round () <CLDRethemed>
@end
@implementation CLDM3Round {
    void (^_tap)(void);
    CALayer *_veil;
    CGFloat _r, _side;
}
+ (instancetype)glyph:(NSString *)symbol label:(NSString *)label tap:(void (^)(void))tap {
    CLDM3Round *b = [self buttonWithType:UIButtonTypeCustom];
    b.frame = CGRectMake(0, 0, kRound, kRound);
    b.reach = UIEdgeInsetsMake(6, 6, 6, 6);
    b.adjustsImageWhenHighlighted = NO;
    b->_tap = [tap copy];
    b->_side = kRound;
    b->_r = kRound / 2;
    b.layer.cornerRadius = kRound / 2;
    b->_veil = [CALayer layer];
    b->_veil.frame = b.bounds;
    b->_veil.cornerRadius = kRound / 2;
    b->_veil.opacity = 0;
    [b.layer addSublayer:b->_veil];
    [b setGlyph:symbol label:label];
    [b addTarget:b action:@selector(go) forControlEvents:UIControlEventTouchUpInside];
    [b cldRetheme];
    return b;
}
- (void)setGlyph:(NSString *)symbol label:(NSString *)label {
    [self setImage:[UIImage cld_glyph:symbol box:24] forState:UIControlStateNormal];
    self.accessibilityLabel = label;
}
- (void)setPicture:(UIImage *)picture label:(NSString *)label {
    self.accessibilityLabel = label;
    if (!self.window || [self imageForState:UIControlStateNormal] == picture) { [self setImage:picture forState:UIControlStateNormal]; return; }
    [UIView transitionWithView:self.imageView duration:0.18 options:UIViewAnimationOptionTransitionCrossDissolve | UIViewAnimationOptionAllowUserInteraction
                    animations:^{ [self setImage:picture forState:UIControlStateNormal]; } completion:nil];
}
- (CGFloat)side { return _side; }
- (void)setSide:(CGFloat)side {
    _side = side;
    _r = side / 2;
    self.bounds = CGRectMake(0, 0, side, side);
    _veil.frame = self.bounds;
    self.layer.cornerRadius = _veil.cornerRadius = _r;
}
- (void)go { if (_tap) { CLDHapticLight(); _tap(); } }
- (void)setOnCard:(BOOL)on { _onCard = on; [self cldRetheme]; }
- (void)setFilled:(BOOL)f { _filled = f; [self cldRetheme]; }
- (void)cldRetheme {
    self.backgroundColor = Role(_filled ? CLDRolePrimary : _onCard ? CLDRoleContainerHigh : CLDRoleContainer);
    self.tintColor = Role(_filled ? CLDRoleOnPrimary : CLDRoleOnSurface);
    _veil.backgroundColor = self.tintColor.CGColor;
}
- (void)setEnabled:(BOOL)on { [super setEnabled:on]; self.alpha = on ? 1 : 0.38; }
- (void)setHighlighted:(BOOL)on {
    BOOL was = self.highlighted;
    [super setHighlighted:on];
    if (was == on) return;
    if (on) CLDHapticReady();
    [CATransaction begin];
    [CATransaction setAnimationDuration:0.12];
    _veil.opacity = on ? 0.1 : 0;
    [CATransaction commit];
    __weak CLDM3Round *ws = self;
    CLDSpringTo(self, @"shape", CLDSpringFast, _r, on ? 12 : _side / 2, ^(CGFloat r) {
        CLDM3Round *me = ws;
        if (!me) return;
        me->_r = MAX(0, MIN(me->_side / 2, r));
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        me.layer.cornerRadius = me->_veil.cornerRadius = me->_r;
        [CATransaction commit];
    }, nil);
}
@end

#pragma mark - search

@interface CLDM3Search () <UITextFieldDelegate, CLDRethemed>
@end
@implementation CLDM3Search {
    UIImageView *_lens;
    CLDReachButton *_clear;
    NSString *_hint;
}
- (instancetype)initWithPlaceholder:(NSString *)placeholder {
    if (!(self = [super initWithFrame:CGRectMake(0, 0, 360, Tall(56))])) return nil;
    _hint = [placeholder copy];
    _lens = [[UIImageView alloc] initWithImage:[UIImage cld_glyph:@"magnifyingglass" box:24]];
    _field = [CLDField new];
    _field.font = Face(16, 400);
    _field.delegate = self;
    _field.returnKeyType = UIReturnKeySearch;
    _field.autocapitalizationType = UITextAutocapitalizationTypeNone;
    _field.autocorrectionType = UITextAutocorrectionTypeNo;
    _field.accessibilityLabel = placeholder;
    [_field addTarget:self action:@selector(typed) forControlEvents:UIControlEventEditingChanged];
    _clear = [CLDReachButton buttonWithType:UIButtonTypeSystem];
    [_clear setImage:[UIImage cld_glyph:@"xmark" box:24] forState:UIControlStateNormal];
    _clear.accessibilityLabel = CLDL(@"Очистить");
    _clear.reach = UIEdgeInsetsMake(2, 2, 2, 2);
    _clear.hidden = YES;
    [_clear addTarget:self action:@selector(wipe) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:_lens];
    [self addSubview:_field];
    [self addSubview:_clear];
    [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:_field action:@selector(becomeFirstResponder)]];
    [self cldRetheme];
    return self;
}
- (void)cldRetheme {
    self.backgroundColor = Role(CLDRoleContainerHigh);
    _lens.tintColor = Role(CLDRoleOnSurface);
    _field.tintColor = Role(CLDRolePrimary);
    _clear.tintColor = Role(CLDRoleOnSurfaceVariant);
    _field.textColor = Role(CLDRoleOnSurface);
    _field.keyboardAppearance = CLDTheme.shared.menuLight ? UIKeyboardAppearanceLight : UIKeyboardAppearanceDark;
    _field.attributedPlaceholder = [[NSAttributedString alloc] initWithString:_hint ?: @"" attributes:@{NSForegroundColorAttributeName: Role(CLDRoleOnSurfaceVariant)}];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width, H = self.bounds.size.height;
    self.layer.cornerRadius = H / 2;
    _lens.frame = CGRectMake(16, (H - 24) / 2, 24, 24);
    _clear.frame = CGRectMake(W - 47, (H - 44) / 2, 44, 44);
    _field.frame = CGRectMake(56, 0, W - 56 - 50, H);
}
- (void)typed { _clear.hidden = !_field.text.length; if (self.onText) self.onText(_field.text ?: @""); }
- (void)wipe { CLDHapticLight(); _field.text = @""; [self typed]; }
- (BOOL)textFieldShouldReturn:(UITextField *)f { [f resignFirstResponder]; return YES; }
@end

#pragma mark - chips

@interface CLDM3Chip : CLDPressControl <CLDRethemed>
@property (nonatomic, copy) NSString *key;
@property (nonatomic) BOOL chosen;
@end
@implementation CLDM3Chip {
    UILabel *_name;
    UIImageView *_tick;
}
- (instancetype)initWithKey:(NSString *)key title:(NSString *)title chosen:(BOOL)chosen {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _key = [key copy];
    _chosen = chosen;
    self.clipsToBounds = YES;
    self.layer.cornerRadius = 8;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    _name = [UILabel new];
    _name.text = title;
    _name.font = Face(14, 500);
    [self addSubview:_name];
    _tick = [[UIImageView alloc] initWithImage:[UIImage cld_glyph:@"checkmark" box:18]];
    _tick.hidden = !chosen;
    [self addSubview:_tick];
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = title;
    self.accessibilityTraits = UIAccessibilityTraitButton | (chosen ? UIAccessibilityTraitSelected : 0);
    CGSize s = [_name sizeThatFits:CGSizeMake(400, 40)];
    CGFloat h = Tall(32), lead = chosen ? 8 + 18 + 8 : 16;
    self.bounds = CGRectMake(0, 0, lead + ceil(s.width) + 16, h);
    _tick.frame = CGRectMake(8, (h - 18) / 2, 18, 18);
    _name.frame = CGRectMake(lead, 0, ceil(s.width), h);
    [self cldRetheme];
    return self;
}
- (void)cldRetheme {
    self.backgroundColor = _chosen ? Role(CLDRoleSelection) : UIColor.clearColor;
    self.layer.borderWidth = _chosen ? 0 : 1;
    self.layer.borderColor = Role(CLDRoleOutline).CGColor;
    self.waveInk = _name.textColor = _tick.tintColor = Role(_chosen ? CLDRoleSelectionInk : CLDRoleOnSurfaceVariant);
}
- (BOOL)pointInside:(CGPoint)p withEvent:(__unused UIEvent *)e { return CGRectContainsPoint(CGRectInset(self.bounds, -4, -9), p); }
@end

@implementation CLDM3Chips {
    CLDTouchScroll *_scroll;
}
- (instancetype)initWithFrame:(CGRect)f {
    if (!(self = [super initWithFrame:f])) return nil;
    _scroll = [[CLDTouchScroll alloc] initWithFrame:self.bounds];
    _scroll.showsHorizontalScrollIndicator = NO;
    _scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _scroll.contentInset = UIEdgeInsetsMake(0, kSide, 0, kSide);
    _scroll.contentOffset = CGPointMake(-kSide, 0);
    [self addSubview:_scroll];
    return self;
}
- (void)setItems:(NSArray<NSArray<NSString *> *> *)items chosen:(NSString *)key {
    for (UIView *v in [_scroll.subviews copy]) if ([v isKindOfClass:CLDM3Chip.class]) [v removeFromSuperview];
    CGFloat x = 0, H = self.bounds.size.height;
    for (NSArray<NSString *> *it in items) {
        CLDM3Chip *c = [[CLDM3Chip alloc] initWithKey:it[0] title:it[1] chosen:[it[0] isEqualToString:key ?: @""]];
        c.frame = CGRectMake(x, (H - c.bounds.size.height) / 2, c.bounds.size.width, c.bounds.size.height);
        [c addTarget:self action:@selector(chip:) forControlEvents:UIControlEventTouchUpInside];
        [_scroll addSubview:c];
        x += c.bounds.size.width + 8;
    }
    _scroll.contentSize = CGSizeMake(MAX(0, x - 8), H);
    CGFloat most = MAX(-kSide, _scroll.contentSize.width + kSide - _scroll.bounds.size.width);
    if (_scroll.contentOffset.x > most) _scroll.contentOffset = CGPointMake(most, 0);
}
- (void)chip:(CLDM3Chip *)c { CLDHapticSelect(); if (self.onPick) self.onPick(c.key); }
@end

#pragma mark - row

@interface CLDM3Cell () <CLDRethemed>
@end
@implementation CLDM3Cell {
    UIView *_plate, *_box, *_trail;
    CAShapeLayer *_tile;
    CALayer *_wave;
    UILabel *_name, *_sub, *_val;
    NSArray<UILabel *> *_tags;
    UIImageView *_pic, *_arrow, *_tick;
    UITableViewCellAccessoryType _kind;
    CGFloat _top, _bottom;       // corners now
    BOOL _first, _last, _live, _held;
    CGPoint _at;
}
- (instancetype)initWithStyle:(__unused UITableViewCellStyle)style reuseIdentifier:(NSString *)rid {
    if (!(self = [super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:rid])) return nil;
    super.selectionStyle = UITableViewCellSelectionStyleNone;
    super.backgroundColor = UIColor.clearColor;
    self.contentView.clipsToBounds = NO;
    _live = YES;
    _plate = [UIView new];
    [self.contentView addSubview:_plate];
    _tile = [CAShapeLayer layer];
    [_plate.layer addSublayer:_tile];
    _box = [UIView new];
    _box.userInteractionEnabled = NO;
    _box.clipsToBounds = YES;
    _pic = [UIImageView new];
    _pic.contentMode = UIViewContentModeCenter;
    [_box addSubview:_pic];
    _tick = [[UIImageView alloc] initWithImage:[UIImage cld_glyph:@"checkmark" box:24]];
    _tick.contentMode = UIViewContentModeCenter;
    _tick.layer.cornerRadius = 20;
    _tick.alpha = 0;
    _name = [UILabel new];
    _sub = [UILabel new];
    _val = [UILabel new];
    _val.font = Face(13.5, 500);
    _val.textAlignment = NSTextAlignmentRight;
    _val.adjustsFontSizeToFitWidth = YES;
    _val.minimumScaleFactor = 0.7;
    _arrow = [[UIImageView alloc] initWithImage:[UIImage cld_glyph:@"chevron.right" box:21]];
    for (UIView *v in @[_box, _tick, _name, _sub, _val, _arrow]) [_plate addSubview:v];
    [self clean];
    return self;
}
// What a data source changes in a system cell comes to these.
- (UILabel *)textLabel { return _name; }
- (UILabel *)detailTextLabel { return _sub; }
- (UIImageView *)imageView { return _pic; }
- (UIView *)accessoryView { return _trail; }
- (void)setAccessoryView:(UIView *)v {
    if (_trail == v) return;
    if (_trail.superview == _plate) [_trail removeFromSuperview];
    _trail = v;
    if (v) [_plate addSubview:v];
    [self setNeedsLayout];
}
- (UITableViewCellAccessoryType)accessoryType { return _kind; }
- (void)setAccessoryType:(UITableViewCellAccessoryType)k { _kind = k; [self setNeedsLayout]; }
- (void)setSelectionStyle:(UITableViewCellSelectionStyle)s { _live = s != UITableViewCellSelectionStyleNone; }
- (void)setBackgroundColor:(__unused UIColor *)c { super.backgroundColor = UIColor.clearColor; }

- (void)clean {
    _symbol = _value = nil;
    self.chips = nil;
    _face = _danger = _strong = _quiet = NO;
    _live = YES;
    _kind = UITableViewCellAccessoryNone;
    _pic.image = nil;
    _name.text = _sub.text = _val.text = nil;
    _name.alpha = 1;
    _name.numberOfLines = 2;
    _sub.numberOfLines = 2;
    _name.font = Face(15.7, 700);
    _sub.font = Face(12.4, 400);
    self.accessibilityIdentifier = nil;
    [self setPicked:NO animated:NO];
    [self setNeedsLayout];
}
- (void)prepareForReuse {
    [super prepareForReuse];
    [_wave removeFromSuperlayer];
    _wave = nil;
    _held = NO;
    CLDMotionStop(self, @"corners");
    CLDMotionStop(self, @"press");
    _plate.transform = CGAffineTransformIdentity;
    [self clean];
}
- (void)setSymbol:(NSString *)s {
    _symbol = [s copy];
    _pic.image = [UIImage cld_glyph:s box:26] ?: [UIImage cld_symbol:s size:19 weight:UIImageSymbolWeightRegular];
    [self setNeedsLayout];
}
- (void)setFace:(BOOL)f { _face = f; [self setNeedsLayout]; }
- (void)setValue:(NSString *)v { _value = [v copy]; _val.text = v; [self setNeedsLayout]; }
- (void)setChips:(NSArray<NSArray *> *)chips {
    if (_chips == chips || [_chips isEqual:chips]) return;
    _chips = [chips copy];
    for (UILabel *l in _tags) [l removeFromSuperview];
    NSMutableArray *tags = [NSMutableArray array];
    for (NSArray *c in _chips) {
        UILabel *l = [UILabel new];
        l.text = c[0];
        l.font = Face(13, 500);
        l.textAlignment = NSTextAlignmentCenter;
        l.clipsToBounds = YES;
        [_plate addSubview:l];
        [tags addObject:l];
    }
    _tags = tags;
    [self setNeedsLayout];
}
- (void)setQuiet:(BOOL)q {
    _quiet = q;
    if (!q) return;
    _name.font = Face(14.5, 400);
    _name.numberOfLines = 0;
    _live = NO;
}
- (void)first:(BOOL)first last:(BOOL)last {
    _first = first; _last = last;
    if (_held) return;
    CLDMotionStop(self, @"corners");
    [self rest:&_top bottom:&_bottom];
    [self shape];
}
- (void)rest:(CGFloat *)top bottom:(CGFloat *)bottom {
    *top = _picked ? 16 : _first ? 24 : 4;
    *bottom = _picked ? 16 : _last ? 24 : 4;
}
- (void)cldRetheme {
    UIColor *ink = _picked ? Role(CLDRoleSelectionInk) : _danger ? CLDM3Danger() : _quiet ? Role(CLDRoleOnSurfaceVariant) : Role(_strong ? CLDRolePrimary : CLDRoleOnSurface);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _tile.fillColor = Role(_picked ? CLDRoleSelection : CLDRoleContainer).CGColor;
    [CATransaction commit];
    _name.textColor = ink;
    _sub.textColor = _picked ? ink : Role(CLDRoleOnSurface);
    _val.textColor = _picked ? ink : Role(CLDRolePrimary);
    _arrow.tintColor = _picked ? ink : Role(CLDRoleOnSurface);
    _box.backgroundColor = _face ? UIColor.clearColor : _danger ? [CLDM3Danger() colorWithAlphaComponent:0.12] : Role(CLDRolePrimaryContainer);
    if (_symbol) _pic.tintColor = _danger ? CLDM3Danger() : Role(CLDRolePrimary);
    _tick.backgroundColor = Role(CLDRolePrimary);
    _tick.tintColor = Role(CLDRoleOnPrimary);
    [_tags enumerateObjectsUsingBlock:^(UILabel *l, NSUInteger i, __unused BOOL *stop) {
        BOOL accent = [self->_chips[i][1] boolValue];
        l.backgroundColor = Role(accent ? CLDRolePrimaryContainer : CLDRoleContainerHigh);
        l.textColor = Role(accent ? CLDRoleOnContainer : CLDRoleOnSurfaceVariant);
    }];
}
- (void)setPicked:(BOOL)picked { [self setPicked:picked animated:NO]; }
- (void)setPicked:(BOOL)picked animated:(BOOL)animated {
    BOOL change = _picked != picked;
    _picked = picked;
    void (^look)(void) = ^{
        self->_tick.alpha = picked ? 1 : 0;
        self->_box.alpha = picked ? 0 : 1;
        self->_tick.transform = picked || CLDMenuCalm() ? CGAffineTransformIdentity : CGAffineTransformMakeScale(0.6, 0.6);
    };
    if (!animated || !change) { look(); [self cldRetheme]; [self rest:&_top bottom:&_bottom]; [self shape]; return; }
    CLDSpringRun(CLDSpringFast, look, nil);
    [self cldRetheme];
    [self corners:NO];
}

#pragma mark geometry

- (CGFloat)lay:(CGFloat)W put:(BOOL)put {
    BOOL box = _pic.image != nil || _picked, arrow = _kind == UITableViewCellAccessoryDisclosureIndicator && !_trail, grab = self.showsReorderControl && self.editing;
    CGFloat x = box ? 61 : 16, r = grab ? W - 54 : W - 11, arrowX = 0, trailX = 0, valX = 0, valW = 0;
    CGSize ts = _trail ? _trail.bounds.size : CGSizeZero;
    if (_trail && (ts.width < 1 || ts.height < 1)) ts = _trail.intrinsicContentSize;
    if (arrow) { r -= 21; arrowX = r; r -= 3; }
    if (_trail) { r = W - 14 - ts.width; trailX = r; r -= 8; }
    if (_val.text.length) { valW = MIN(ceil([_val sizeThatFits:CGSizeMake(W, 40)].width), (r - x) * 0.5); r -= valW; valX = r; r -= 8; }
    CGFloat tw = MAX(40, r - x), nh = High(_name, tw), sh = High(_sub, tw), words = nh + (sh > 0 ? 1 + sh : 0);
    CGFloat H = MAX(Tall(61), words + 22);
    if (_tags.count) {   // the chips go on to a next line when they do not fit
        CGFloat h = Tall(24), cx = 0, cy = 0;
        NSMutableArray<NSValue *> *spots = [NSMutableArray array];
        for (UILabel *l in _tags) {
            CGFloat w = MIN(tw, ceil([l sizeThatFits:CGSizeMake(CGFLOAT_MAX, h)].width) + 22);
            if (cx > 0 && cx + w > tw) { cx = 0; cy += h + 5; }
            [spots addObject:[NSValue valueWithCGRect:CGRectMake(cx, cy, w, h)]];
            cx += w + 5;
        }
        words = nh + 6 + cy + h;
        H = MAX(Tall(61), words + 32);
        if (put) [_tags enumerateObjectsUsingBlock:^(UILabel *l, NSUInteger i, __unused BOOL *stop) {
            l.frame = CGRectOffset(spots[i].CGRectValue, x, (H - words) / 2 + nh + 6);
            l.layer.cornerRadius = h / 2;
        }];
    }
    if (!put) return H;
    CGFloat y = round((H - words) / 2 * 2) / 2;
    _name.frame = CGRectMake(x, y, tw, nh);
    _sub.frame = CGRectMake(x, y + nh + 1, tw, sh);
    _sub.hidden = sh <= 0;
    CGRect at = CGRectMake(12, (H - 40) / 2, 40, 40);
    _box.hidden = !box;
    _box.frame = at;
    _box.layer.cornerRadius = _face ? 20 : 13;
    _pic.frame = _box.bounds;
    CGAffineTransform tr = _tick.transform;
    _tick.transform = CGAffineTransformIdentity;
    _tick.frame = at;
    _tick.transform = tr;
    _arrow.hidden = !arrow;
    _arrow.frame = CGRectMake(arrowX, (H - 21) / 2, 21, 21);
    _trail.frame = CGRectMake(trailX, (H - ts.height) / 2, ts.width, ts.height);
    _val.hidden = valW <= 0;
    _val.frame = CGRectMake(valX, 0, valW, H);
    return H;
}
- (CGSize)high:(CGFloat)W { return CGSizeMake(W, [self lay:MAX(120, W - 2 * kSide) put:NO] + kGap); }
- (CGSize)sizeThatFits:(CGSize)s { return [self high:s.width]; }
- (CGSize)systemLayoutSizeFittingSize:(CGSize)s { return [self high:s.width]; }
- (CGSize)systemLayoutSizeFittingSize:(CGSize)s withHorizontalFittingPriority:(__unused UILayoutPriority)h verticalFittingPriority:(__unused UILayoutPriority)v {
    return [self high:s.width];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width - 2 * kSide;
    if (W < 40) return;
    CGFloat H = [self lay:W put:YES];
    _plate.bounds = CGRectMake(0, 0, W, H);
    _plate.center = CGPointMake(kSide + W / 2, H / 2);
    [self shape];
    if (!self.showsReorderControl) return;
    for (UIView *v in self.subviews) if (CLDClassHas(v.class, @"Reorder"))   // the handle stands on the plate, not past it
        v.frame = CGRectMake(kSide + W - 54, 0, 48, H);
}
- (void)shape {
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _tile.frame = _plate.bounds;
    UIBezierPath *p = CLDFourCorners(_plate.bounds, (CGFloat[4]){ _top, _top, _bottom, _bottom });
    _tile.path = p.CGPath;
    ((CAShapeLayer *)_wave.mask).path = p.CGPath;
    [CATransaction commit];
}

#pragma mark touch

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)e {
    _at = [touches.anyObject locationInView:_plate];
    CLDHapticReady();
    [super touchesBegan:touches withEvent:e];
}
- (void)setHighlighted:(BOOL)on animated:(BOOL)a {
    [super setHighlighted:on animated:a];
    [self hold:on && [self answers]];
}
- (void)setHighlighted:(BOOL)on { [super setHighlighted:on]; [self hold:on && [self answers]]; }
- (CLDSwitch *)toggle { return [_trail isKindOfClass:CLDSwitch.class] ? (CLDSwitch *)_trail : nil; }
- (BOOL)answers { CLDSwitch *sw = [self toggle]; return sw ? sw.enabled : _live; }
- (BOOL)flip {   // a row with a switch is that switch, all of it
    CLDSwitch *sw = [self toggle];
    if (!sw.enabled) return NO;
    [sw setOn:!sw.on animated:YES];
    [sw sendActionsForControlEvents:UIControlEventValueChanged];
    return YES;
}
- (void)hold:(BOOL)on {
    if (_held == on) return;
    _held = on;
    if (on) [self waveFrom:_at]; else [self waveAway];
    [self corners:on];
    __weak UIView *plate = _plate;
    CLDSpringTo(self, @"press", CLDSpringFast, _plate.transform.a, on ? 0.985 : 1, ^(CGFloat s) {
        plate.transform = fabs(s - 1) < 1e-4 ? CGAffineTransformIdentity : CGAffineTransformMakeScale(s, s);
    }, nil);
}
- (void)corners:(BOOL)held {
    CGFloat t0 = _top, b0 = _bottom, t1 = 16, b1 = 16;
    if (!held) [self rest:&t1 bottom:&b1];
    __weak CLDM3Cell *ws = self;
    CLDSpringTo(self, @"top", CLDSpringFast, t0, t1, ^(CGFloat r) { CLDM3Cell *me = ws; if (me) { me->_top = MAX(0, r); [me shape]; } }, nil);
    CLDSpringTo(self, @"bottom", CLDSpringFast, b0, b1, ^(CGFloat r) { CLDM3Cell *me = ws; if (me) { me->_bottom = MAX(0, r); [me shape]; } }, nil);
}
- (void)waveFrom:(CGPoint)p {
    [_wave removeFromSuperlayer];
    CGRect b = _plate.bounds;
    if (b.size.width < 2) return;
    if (!CGRectContainsPoint(b, p)) p = CGPointMake(CGRectGetMidX(b), CGRectGetMidY(b));
    CALayer *host = [CALayer layer];
    host.frame = b;
    CAShapeLayer *clip = [CAShapeLayer layer], *dot = [CAShapeLayer layer];
    clip.path = _tile.path;
    host.mask = clip;
    CGFloat R = hypot(MAX(p.x, b.size.width - p.x), MAX(p.y, b.size.height - p.y));
    dot.bounds = CGRectMake(0, 0, R * 2, R * 2);
    dot.position = p;
    dot.path = [UIBezierPath bezierPathWithOvalInRect:dot.bounds].CGPath;
    dot.fillColor = [_name.textColor colorWithAlphaComponent:0.1].CGColor;
    if (!CLDMenuCalm()) {
        CABasicAnimation *grow = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
        grow.fromValue = @0.06;
        grow.toValue = @1;
        grow.duration = 0.45;
        grow.timingFunction = CLDCurveFunction(CLDCurveE);
        [dot addAnimation:grow forKey:@"cld.wave"];
    }
    [host addSublayer:dot];
    [_plate.layer insertSublayer:host above:_tile];
    _wave = host;
}
- (void)waveAway {
    CALayer *w = _wave;
    _wave = nil;
    if (!w) return;
    [CATransaction begin];
    [CATransaction setCompletionBlock:^{ [w removeFromSuperlayer]; }];
    CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
    fade.fromValue = @1;
    fade.toValue = @0;
    fade.duration = 0.3;
    w.opacity = 0;
    [w addAnimation:fade forKey:@"cld.fade"];
    [CATransaction commit];
}

#pragma mark for VoiceOver

- (BOOL)isAccessibilityElement { return !self.showsReorderControl; }   // the handle is an element of its own
- (NSString *)accessibilityLabel {
    NSMutableArray *said = [NSMutableArray array];
    for (NSString *s in @[_name.text ?: @"", _sub.text ?: @"", _val.text ?: @""]) if (s.length) [said addObject:s];
    for (NSArray *c in _chips) [said addObject:c[0]];
    return [said componentsJoinedByString:@", "];
}
- (NSString *)accessibilityValue { CLDSwitch *sw = [self toggle]; return sw ? (sw.on ? CLDL(@"Включено") : CLDL(@"Выключено")) : nil; }
- (UIAccessibilityTraits)accessibilityTraits {
    return ([self answers] ? UIAccessibilityTraitButton : UIAccessibilityTraitStaticText) | (_picked ? UIAccessibilityTraitSelected : 0);
}
- (BOOL)accessibilityActivate { return [self toggle] ? [self flip] : [super accessibilityActivate]; }
@end

UITableViewCell *CLDListCell(UITableView *tv, UITableViewCellStyle style, NSString *reuse) {
    BOOL m3 = CLDM3TableOn();
    NSString *rid = [NSString stringWithFormat:@"%@%@%ld", m3 ? @"m3" : @"", reuse, (long)style];
    UITableViewCell *c = [tv dequeueReusableCellWithIdentifier:rid] ?: [[(m3 ? CLDM3Cell.class : UITableViewCell.class) alloc] initWithStyle:style reuseIdentifier:rid];
    if (m3) return c;
    CLDTheme *t = CLDTheme.shared;
    c.backgroundColor = t.surface;
    c.textLabel.textColor = t.textPrimary;
    c.textLabel.font = [t menuFontOfSize:16 weight:UIFontWeightSemibold];
    c.textLabel.numberOfLines = 1;
    c.textLabel.alpha = 1;
    c.detailTextLabel.textColor = t.textMuted;
    c.detailTextLabel.font = [t menuFontOfSize:13 weight:UIFontWeightRegular];
    c.detailTextLabel.numberOfLines = 2;
    c.detailTextLabel.text = nil;
    c.imageView.image = nil;
    c.imageView.tintColor = t.accentBright;
    c.accessoryType = UITableViewCellAccessoryNone;
    c.selectionStyle = UITableViewCellSelectionStyleDefault;
    return c;
}
void CLDListSymbol(UITableViewCell *c, NSString *symbol) {
    if ([c isKindOfClass:CLDM3Cell.class]) ((CLDM3Cell *)c).symbol = symbol;
    else c.imageView.image = [UIImage cld_symbol:symbol];
}
void CLDListDanger(UITableViewCell *c) {
    if ([c isKindOfClass:CLDM3Cell.class]) ((CLDM3Cell *)c).danger = YES;
    else c.textLabel.textColor = c.imageView.tintColor = UIColor.systemRedColor;
}

#pragma mark - list

@interface CLDM3Rows : UITableView
@end
@implementation CLDM3Rows
- (BOOL)touchesShouldCancelInContentView:(__unused UIView *)v { return YES; }   // a drag that begins on a switch scrolls
@end

@interface CLDM3List ()
@property (nonatomic, copy) void (^onScroll)(CGFloat into);
@property (nonatomic, copy) void (^onChange)(void);
@end
@implementation CLDM3List
- (instancetype)init {
    BOOL m3 = CLDM3TableOn();
    if ((self = [super initWithStyle:m3 ? UITableViewStyleGrouped : UITableViewStyleInsetGrouped])) _m3 = m3;
    return self;
}
- (void)loadView {
    if (!_m3) { [super loadView]; return; }
    CLDM3Rows *l = [[CLDM3Rows alloc] initWithFrame:UIScreen.mainScreen.bounds style:UITableViewStyleGrouped];
    l.delaysContentTouches = NO;
    l.dataSource = self;
    l.delegate = self;
    l.backgroundColor = UIColor.clearColor;
    l.separatorStyle = UITableViewCellSeparatorStyleNone;
    l.rowHeight = UITableViewAutomaticDimension;
    l.estimatedRowHeight = 63;
    l.estimatedSectionHeaderHeight = l.estimatedSectionFooterHeight = 0;
    l.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    l.contentInset = UIEdgeInsetsMake(0, 0, 20, 0);
    if (@available(iOS 15.0, *)) l.sectionHeaderTopPadding = 0;
    self.tableView = l;
}
- (NSString *)pageName { return self.title; }
- (NSString *)pageCaption { return nil; }
- (NSArray<CLDM3Round *> *)pageButtons { return @[]; }
- (UIView *)pageTop { return nil; }
- (UIView *)pageBar { return nil; }
- (BOOL)pageLoudHeads { return NO; }
- (NSString *)pageBackGlyph { return self.navigationController.viewControllers.count > 1 ? @"chevron.left" : @"xmark"; }
- (void)pageBack {
    if (self.navigationController.viewControllers.count > 1) [self.navigationController popViewControllerAnimated:YES];
    else [self dismissViewControllerAnimated:YES completion:nil];
}
- (void)pageChanged { if (self.onChange) self.onChange(); }

- (void)scrollViewDidScroll:(UIScrollView *)s { if (self.onScroll) self.onScroll(s.contentOffset.y + s.adjustedContentInset.top); }
- (void)tableView:(UITableView *)tv willDisplayCell:(UITableViewCell *)c forRowAtIndexPath:(NSIndexPath *)ip {
    if (![c isKindOfClass:CLDM3Cell.class]) return;
    [(CLDM3Cell *)c first:ip.row == 0 last:ip.row + 1 == [tv numberOfRowsInSection:ip.section]];
    [(CLDM3Cell *)c cldRetheme];
}
- (NSString *)words:(NSInteger)s head:(BOOL)head {
    if (head) return [self respondsToSelector:@selector(tableView:titleForHeaderInSection:)] ? [self tableView:self.tableView titleForHeaderInSection:s] : nil;
    return [self respondsToSelector:@selector(tableView:titleForFooterInSection:)] ? [self tableView:self.tableView titleForFooterInSection:s] : nil;
}
- (UILabel *)said:(NSString *)text head:(BOOL)head {
    UILabel *l = [UILabel new];
    l.numberOfLines = 0;
    l.font = head ? Face([self pageLoudHeads] ? 14 : 16, 750) : Face(13, 400);
    if (head && [self pageLoudHeads]) {
        l.attributedText = [[NSAttributedString alloc] initWithString:text.localizedUppercaseString attributes:@{NSKernAttributeName: @0.8, NSFontAttributeName: l.font}];
        l.accessibilityLabel = text;
    } else l.text = text;
    CLDWear(l, -1, head ? CLDRolePrimary : CLDRoleOnSurfaceVariant);
    if (head) l.accessibilityTraits = UIAccessibilityTraitHeader;
    return l;
}
- (UIView *)around:(NSInteger)s head:(BOOL)head {
    NSString *text = [self words:s head:head];
    UIView *v = [UIView new];
    if (!text.length) return v;
    UILabel *l = [self said:text head:head];
    CGFloat w = self.tableView.bounds.size.width - 54;
    l.frame = head && [self pageLoudHeads] ? CGRectMake(kSide + 6, s ? 28 : 14, w, High(l, w))
                                           : CGRectMake(27, head ? 8 : 6, w, MAX(head ? 22 : 0, High(l, w)));
    [v addSubview:l];
    return v;
}
- (CGFloat)heightAround:(NSInteger)s head:(BOOL)head {
    NSString *text = [self words:s head:head];
    if (!text.length) return head && s > 0 && [self.tableView.dataSource tableView:self.tableView numberOfRowsInSection:s] ? 12 : CGFLOAT_MIN;
    CGFloat w = self.tableView.bounds.size.width - 54, h = High([self said:text head:head], w);
    if (head && [self pageLoudHeads]) return (s ? 28 : 14) + h + 12;
    return head ? 8 + MAX(22, h) + 6 : 6 + h + 4;
}
- (UIView *)tableView:(__unused UITableView *)tv viewForHeaderInSection:(NSInteger)s { return _m3 ? [self around:s head:YES] : nil; }
- (UIView *)tableView:(__unused UITableView *)tv viewForFooterInSection:(NSInteger)s { return _m3 ? [self around:s head:NO] : nil; }
- (CGFloat)tableView:(__unused UITableView *)tv heightForHeaderInSection:(NSInteger)s { return _m3 ? [self heightAround:s head:YES] : UITableViewAutomaticDimension; }
- (CGFloat)tableView:(__unused UITableView *)tv heightForFooterInSection:(NSInteger)s { return _m3 ? [self heightAround:s head:NO] : UITableViewAutomaticDimension; }
@end

#pragma mark - page

@interface CLDM3Shade : UIView <CLDRethemed>
@property (nonatomic) CGFloat band;
@end
@implementation CLDM3Shade
+ (Class)layerClass { return CAGradientLayer.class; }
- (void)cldRetheme {
    UIColor *g = Role(CLDRoleSurface);
    CAGradientLayer *l = (CAGradientLayer *)self.layer;
    l.colors = @[(id)g.CGColor, (id)g.CGColor, (id)[g colorWithAlphaComponent:0].CGColor];
    CGFloat H = MAX(1, self.bounds.size.height);
    l.locations = @[@0, @(MIN(1, self.band / H)), @1];
}
- (void)layoutSubviews { [super layoutSubviews]; [self cldRetheme]; }
@end

@interface CLDM3Page : UIViewController
@property (nonatomic, strong) CLDM3List *list;
@end
@implementation CLDM3Page {
    UIView *_head, *_top, *_bar;
    UILabel *_name, *_sub;
    CLDM3Shade *_shade;
    CLDM3Round *_back;
    NSArray<CLDM3Round *> *_right;
    CGFloat _width, _barRoom;
}
- (UIStatusBarStyle)preferredStatusBarStyle { return CLDTheme.shared.menuLight ? UIStatusBarStyleDarkContent : UIStatusBarStyleLightContent; }
- (void)viewDidLoad {
    [super viewDidLoad];
    CLDWear(self.view, CLDRoleSurface, -1);
    self.navigationItem.hidesBackButton = YES;
    [self addChildViewController:self.list];
    self.list.view.frame = self.view.bounds;
    self.list.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:self.list.view];
    [self.list didMoveToParentViewController:self];
    _shade = [CLDM3Shade new];
    _shade.userInteractionEnabled = NO;
    _shade.alpha = 0;
    [self.view addSubview:_shade];
    _name = [UILabel new];
    _name.font = [CLDTheme.shared menuFontOfSize:22 weight:UIFontWeightRegular];
    _name.adjustsFontSizeToFitWidth = YES;
    _name.minimumScaleFactor = 0.75;
    _name.accessibilityTraits = UIAccessibilityTraitHeader;
    CLDWear(_name, -1, CLDRoleOnSurface);
    [self.view addSubview:_name];
    _head = [UIView new];
    _sub = [UILabel new];
    _sub.font = [CLDTheme.shared menuFontOfSize:14 weight:UIFontWeightRegular];
    _sub.numberOfLines = 0;
    CLDWear(_sub, -1, CLDRoleOnSurfaceVariant);
    [_head addSubview:_sub];
    __weak CLDM3Page *ws = self;
    _back = [CLDM3Round glyph:@"arrow.left" label:CLDL(@"Назад") tap:^{ [ws.list pageBack]; }];
    [self.view addSubview:_back];
    self.list.onChange = ^{ [ws fill]; };
    self.list.onScroll = ^(CGFloat into) { [ws scrolled:into]; };
    _top = [self.list pageTop];
    if (_top) [_head addSubview:_top];
    CLDHostThemeKeep(self.view);
    [self fill];
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if (!self.navigationController.navigationBarHidden) [self.navigationController setNavigationBarHidden:YES animated:animated];
    [self fill];
}
- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    UINavigationController *nav = self.navigationController;
    UIViewController *next = nav.topViewController;
    // a screen that is not of this design's kind keeps its bar; the menu's own pages take care of theirs
    if (next && next != self && !CLDM3IsPage(next) && ![next isKindOfClass:NSClassFromString(@"CLDSettingsViewController")]) [nav setNavigationBarHidden:NO animated:animated];
}
- (void)fill {
    if (!self.isViewLoaded) return;
    _name.text = [self.list pageName];
    _sub.text = [self.list pageCaption];
    NSString *g = [self.list pageBackGlyph];
    [_back setGlyph:g label:[g isEqualToString:@"xmark"] ? CLDL(@"Закрыть") : CLDL(@"Назад")];
    for (UIView *v in _right) [v removeFromSuperview];
    _right = [self.list pageButtons];
    for (UIView *v in _right) [self.view addSubview:v];
    UIView *bar = [self.list pageBar], *was = _bar;
    if (bar || was) {
        _bar = bar;
        if (bar) [self.view addSubview:bar];
        if (!was) [self raise:bar up:YES done:nil];
        else if (!bar) [self raise:was up:NO done:^{ [was removeFromSuperview]; }];
        else [was removeFromSuperview];
    }
    _width = 0;
    [self.view setNeedsLayout];
    if (self.view.window) [self.view layoutIfNeeded];
}
- (void)raise:(UIView *)bar up:(BOOL)up done:(void (^)(void))done {
    BOOL calm = CLDMenuCalm();
    CGAffineTransform low = calm ? CGAffineTransformIdentity : CGAffineTransformMakeTranslation(0, 90);
    if (up) { bar.alpha = 0; bar.transform = low; }
    // laid out in this turn, so the spring starts from its own place
    dispatch_async(dispatch_get_main_queue(), ^{
        CLDSpringRun(up ? CLDSpringDefault : CLDSpringEffect, ^{
            bar.alpha = up ? 1 : 0;
            bar.transform = up ? CGAffineTransformIdentity : low;
        }, done);
    });
}
- (void)viewSafeAreaInsetsDidChange { [super viewSafeAreaInsetsDidChange]; [self.view setNeedsLayout]; }
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    UIEdgeInsets sa = self.view.safeAreaInsets;
    CGFloat W = self.view.bounds.size.width, H = self.view.bounds.size.height, y = sa.top + 12, x = W - sa.right - 8 - kRound;
    BOOL rtl = self.view.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
    CGRect (^side)(CGRect) = ^CGRect(CGRect r) { if (rtl) r.origin.x = W - CGRectGetMaxX(r); return r; };
    _back.frame = side(CGRectMake(sa.left + 8, y, kRound, kRound));
    for (CLDM3Round *b in _right.reverseObjectEnumerator) { b.frame = side(CGRectMake(x, y, kRound, kRound)); x -= kRound + 8; }
    CGFloat from = sa.left + 56;   // the bar of every page: 64 high, the name beside the button
    _name.frame = side(CGRectMake(from, y, MAX(0, x + kRound - from), kRound));
    _name.textAlignment = rtl ? NSTextAlignmentRight : NSTextAlignmentLeft;
    _shade.band = y + kRound + 10;
    _shade.frame = CGRectMake(0, 0, W, _shade.band + 18);
    [_shade setNeedsLayout];
    CGFloat room = 0;
    if (_bar) {
        CGFloat bw = MIN(W - 2 * kSide, 560), bh = ceil([_bar systemLayoutSizeFittingSize:CGSizeMake(bw, 0) withHorizontalFittingPriority:UILayoutPriorityRequired
                                                                    verticalFittingPriority:UILayoutPriorityFittingSizeLevel].height);
        _bar.bounds = CGRectMake(0, 0, bw, bh);
        _bar.center = CGPointMake(W / 2, H - MAX(sa.bottom, 8) - 6 - bh / 2);
        room = bh + 14;
    }
    if (room != _barRoom) {
        UIEdgeInsets in = self.list.tableView.contentInset;
        in.bottom += room - _barRoom;
        _barRoom = room;
        self.list.tableView.contentInset = in;
    }
    // 24.12 (iPad): a column in the middle of a wide screen; a finger anywhere on the page still scrolls it
    CGFloat edge = MAX(0, CLDPageSide(W, kSide) - kSide), col = W - edge * 2;
    CGRect at = CGRectMake(edge, 0, col, H);
    UIPanGestureRecognizer *pan = self.list.tableView.panGestureRecognizer;
    if (edge > 0 && pan.view != self.view) [self.view addGestureRecognizer:pan];
    if (!CGRectEqualToRect(self.list.view.frame, at)) {
        self.list.view.frame = at;
        self.list.tableView.clipsToBounds = edge <= 0;
    }
    if (col != _width) { _width = col; [self head:col]; }
}
- (void)head:(CGFloat)W {
    CGFloat w = W - 48, y = 64, sh = High(_sub, w);
    if (sh > 0) { _sub.frame = CGRectMake(24, y, w, sh); y += sh + 10; }
    _sub.hidden = sh <= 0;
    _sub.textAlignment = NSTextAlignmentNatural;
    if (_top) {
        CGFloat h = _top.frame.size.height;
        _top.frame = CGRectMake(0, y, W, h);
        y += h + 8;
    }
    CGFloat H = y + (_top ? 0 : 4);
    UITableView *l = self.list.tableView;
    if (l.tableHeaderView == _head && CGSizeEqualToSize(_head.frame.size, CGSizeMake(W, H))) return;
    CGPoint keep = l.contentOffset;
    _head.frame = CGRectMake(0, 0, W, H);
    BOOL again = l.tableHeaderView == _head;
    l.tableHeaderView = _head;
    if (again) l.contentOffset = keep;
}
- (void)scrolled:(CGFloat)into { _shade.alpha = MIN(1, MAX(0, into / 14)); }
@end

UIViewController *CLDM3Paged(CLDM3List *list) {
    if (!list.m3) return list;
    CLDM3Page *p = [CLDM3Page new];
    p.list = list;
    return p;
}
BOOL CLDM3IsPage(UIViewController *vc) { return [vc isKindOfClass:CLDM3Page.class]; }

#pragma mark - bar

@interface CLDM3Tray : UIView <CLDRethemed>
@property (nonatomic, copy) void (^left)(void), (^right)(void);
@end
@implementation CLDM3Tray
- (void)cldRetheme { self.backgroundColor = Role(CLDRoleSheet); self.layer.borderColor = [Role(CLDRoleOutline) colorWithAlphaComponent:0.35].CGColor; }
- (void)goLeft { CLDHapticLight(); if (self.left) self.left(); }
- (void)goRight { CLDHapticLight(); if (self.right) self.right(); }
@end
UIView *CLDM3PickBar(NSString *words, NSString *left, void (^onLeft)(void), NSString *right, void (^onRight)(void)) {
    CLDM3Tray *bar = [CLDM3Tray new];
    bar.left = onLeft;
    bar.right = onRight;
    bar.layer.cornerRadius = 28;
    bar.layer.cornerCurve = kCACornerCurveContinuous;
    bar.layer.borderWidth = 1;
    [bar cldRetheme];
    UILabel *l = [UILabel new];
    l.text = words;
    l.font = Face(14, 500);
    l.textAlignment = NSTextAlignmentCenter;
    l.numberOfLines = 0;
    CLDWear(l, -1, CLDRoleOnSurface);
    UIButton *a = [UIButton buttonWithType:UIButtonTypeSystem], *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [a setTitle:left forState:UIControlStateNormal];
    [b setTitle:right forState:UIControlStateNormal];
    [a addTarget:bar action:@selector(goLeft) forControlEvents:UIControlEventTouchUpInside];
    [b addTarget:bar action:@selector(goRight) forControlEvents:UIControlEventTouchUpInside];
    CLDM3DressSmall(a, NO);
    CLDM3DressSmall(b, YES);
    UIStackView *two = [[UIStackView alloc] initWithArrangedSubviews:@[a, b]];
    two.spacing = 8;
    two.distribution = UIStackViewDistributionFillEqually;
    UIStackView *all = [[UIStackView alloc] initWithArrangedSubviews:@[l, two]];
    all.axis = UILayoutConstraintAxisVertical;
    all.spacing = 10;
    all.translatesAutoresizingMaskIntoConstraints = NO;
    [bar addSubview:all];
    [NSLayoutConstraint activateConstraints:@[
        [all.leadingAnchor constraintEqualToAnchor:bar.leadingAnchor constant:12],
        [all.trailingAnchor constraintEqualToAnchor:bar.trailingAnchor constant:-12],
        [all.topAnchor constraintEqualToAnchor:bar.topAnchor constant:13],
        [all.bottomAnchor constraintEqualToAnchor:bar.bottomAnchor constant:-12],
    ]];
    return bar;
}

#pragma mark - words and a field

BOOL CLDM3Say(NSString *title, NSString *text, NSString *button) {
    if (!CLDM3TableOn()) return NO;
    CLDPanel *p = [CLDPanel withTitle:title];
    if (text.length) [p subtitle:text];
    [p primary:button keepOpen:NO tap:nil];
    [p show];
    return YES;
}
BOOL CLDM3Ask(NSString *title, NSString *text, NSString *placeholder, NSString *value, void (^dress)(UITextField *), NSString *button, NSString *cancel, void (^done)(NSString *)) {
    if (!CLDM3TableOn()) return NO;
    CLDPanel *p = [CLDPanel withTitle:title];
    if (text.length) [p subtitle:text];
    UITextField *f = [p field:placeholder text:value];
    if (dress) dress(f);
    __weak CLDPanel *wp = p;
    __block BOOL said = NO;
    p.onClosed = ^{ if (!said) { said = YES; done(nil); } };
    [p primary:button keepOpen:YES tap:^{
        NSString *t = [f.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"";
        if (said) return;
        said = YES;
        [wp closeThen:^{ done(t); }];
    }];
    [p quiet:cancel tap:nil];
    [p show];
    return YES;
}
