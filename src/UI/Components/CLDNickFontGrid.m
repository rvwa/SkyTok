// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDTouch.h"
#import "CLDGlyph.h"
#import "CLDNickFontGrid.h"
#import "CLDTheme.h"
#import "CLDLoc.h"
#import "CLDBento.h"
#import "CLDHostTheme.h"
#import "CLDM3Motion.h"
#import "CLDMenuFont.h"

UIFont *CLDNickFont(NSString *fid, CGFloat size);   // CLDNickFont.m
NSString *CLDNickFontName(NSString *fid);
CGFloat CLDNickFontScale(NSString *fid);

static const CGFloat kHeroH = 64, kCellH = 92, kGap = 8;

// The package's frame 11: a cell of 99, the name at 19 and the font's name under it; a tick for the worn, a lock for the closed.
@interface CLDNickFontTile : CLDPressControl <CLDRethemed>
@property (nonatomic) BOOL held, worn;
@end
static CGFloat Tall(CGFloat h) { return round(h * MAX(1, CLDMenuTextScale())); }
@implementation CLDNickFontTile {
    UILabel *_sample, *_named;
    UIImageView *_mark;
}
- (instancetype)initWithName:(NSString *)name font:(NSString *)fid title:(NSString *)title held:(BOOL)held worn:(BOOL)worn {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    CLDTheme *t = CLDTheme.shared;
    _held = held;
    _worn = worn;
    self.layer.cornerRadius = 22;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.clipsToBounds = YES;
    self.heldRadius = 14;
    _sample = [UILabel new];
    _sample.text = name;
    UIFont *own = fid.length ? CLDNickFont(fid, 19 * CLDNickFontScale(fid)) : nil;
    _sample.font = own ?: [t m3FontOfSize:19 wght:700];
    _sample.adjustsFontSizeToFitWidth = YES;
    _sample.minimumScaleFactor = 0.6;
    _named = [UILabel new];
    _named.text = title;
    _named.font = [t m3FontOfSize:13 wght:500];
    _mark = [UIImageView new];
    for (UIView *v in @[_sample, _named, _mark]) { v.userInteractionEnabled = NO; [self addSubview:v]; }
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = title;
    [self cldRetheme];
    return self;
}
- (void)setWorn:(BOOL)worn {
    if (_worn == worn) return;
    _worn = worn;
    if (CLDMenuCalm()) { [self cldRetheme]; return; }
    [UIView transitionWithView:self duration:0.18 options:UIViewAnimationOptionTransitionCrossDissolve | UIViewAnimationOptionAllowUserInteraction
                    animations:^{ [self cldRetheme]; } completion:nil];
}
- (void)cldRetheme {
    CLDTheme *t = CLDTheme.shared;
    UIColor *ink = [t role:!_worn ? CLDRoleOnSurface : t.menuLight ? CLDRoleSelectionInk : CLDRoleOnPrimary];
    self.backgroundColor = [t role:!_worn ? CLDRoleContainerHigh : t.menuLight ? CLDRoleSelection : CLDRolePrimary];
    _sample.textColor = self.waveInk = ink;
    _named.textColor = _worn ? ink : [t role:CLDRoleOnSurfaceVariant];
    _mark.image = _worn ? [UIImage cld_glyph:@"checkmark.circle.fill" box:21] : _held ? nil : [UIImage cld_glyph:@"lock" box:21];
    _mark.tintColor = _worn ? ink : [t role:CLDRoleSecondaryText];
    self.accessibilityTraits = UIAccessibilityTraitButton | (_worn ? UIAccessibilityTraitSelected : 0);
    self.accessibilityValue = _held ? nil : CLDL(@"закрыто");
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width, H = self.bounds.size.height, foot = Tall(26);
    _sample.frame = CGRectMake(14, 14, W - 28, H - 14 - foot - 13);
    _named.frame = CGRectMake(14, H - foot - 10, W - 14 - 40, foot);
    _mark.frame = CGRectMake(W - 15 - 21, H - 10 - foot / 2 - 10.5, 21, 21);
}
@end

@implementation CLDNickFontGrid {
    UILabel *_head;
    NSArray<CLDNickFontTile *> *_tiles;
    NSArray<NSString *> *_ids;
    NSArray<UIControl *> *_cells;
    UILabel *_hero;
}

static UIFont *CLDFontOrUsual(NSString *fid, CGFloat size) {
    UIFont *f = fid.length ? CLDNickFont(fid, size * CLDNickFontScale(fid)) : nil;
    return f ?: [UIFont systemFontOfSize:size weight:UIFontWeightBold];
}

- (instancetype)initWithName:(NSString *)name ids:(NSArray<NSString *> *)ids held:(NSArray<NSString *> *)held worn:(NSString *)worn {
    if (!(self = [super initWithFrame:CGRectMake(0, 0, 320, 200)])) return nil;
    CLDTheme *t = CLDTheme.shared;
    worn = worn ?: @"";
    _ids = [@[@""] arrayByAddingObjectsFromArray:ids];
    if (t.design == CLDDesignMaterial) {
        _head = [UILabel new];
        _head.text = CLDL(@"Выбери шрифт");
        _head.font = [t m3FontOfSize:17 wght:700];
        _head.accessibilityTraits = UIAccessibilityTraitHeader;
        CLDWear(_head, -1, CLDRolePrimary);
        [self addSubview:_head];
        NSMutableArray *tiles = [NSMutableArray array];
        for (NSString *fid in _ids) {
            CLDNickFontTile *c = [[CLDNickFontTile alloc] initWithName:name font:fid title:fid.length ? CLDNickFontName(fid) : CLDL(@"Обычный")
                                                                  held:!fid.length || [held containsObject:fid] worn:[fid isEqualToString:worn]];
            [c addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
            [self addSubview:c];
            [tiles addObject:c];
        }
        _tiles = tiles;
        return self;
    }
    _hero = [UILabel new];
    _hero.text = name;
    _hero.font = CLDFontOrUsual(worn, 26);
    _hero.textColor = t.textPrimary;
    _hero.textAlignment = NSTextAlignmentCenter;
    _hero.adjustsFontSizeToFitWidth = YES;
    _hero.minimumScaleFactor = 0.6;
    [self addSubview:_hero];
    NSMutableArray *cells = [NSMutableArray array];
    for (NSString *fid in _ids) {
        BOOL have = !fid.length || [held containsObject:fid], on = [fid isEqualToString:worn];
        UIControl *c = [UIControl new];
        c.layer.cornerRadius = 20;
        c.layer.cornerCurve = kCACornerCurveContinuous;
        c.backgroundColor = on ? t.accentPillBg : t.surface2;
        c.alpha = have ? 1 : 0.45;
        UIColor *ink = on ? t.accentPillFg : t.textPrimary, *muted = on ? t.accentPillFg : t.textMuted;
        UILabel *sample = [UILabel new];
        sample.text = name;
        sample.font = CLDFontOrUsual(fid, 21);
        sample.textColor = ink;
        sample.adjustsFontSizeToFitWidth = YES;
        sample.minimumScaleFactor = 0.7;
        sample.tag = 1;
        UILabel *named = [UILabel new];
        NSString *title = fid.length ? CLDNickFontName(fid) : CLDL(@"Обычный");
        named.text = title;
        named.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
        named.textColor = muted;
        named.tag = 2;
        for (UIView *v in @[sample, named]) { v.userInteractionEnabled = NO; [c addSubview:v]; }
        if (!have) {
            UIImageView *lock = [[UIImageView alloc] initWithImage:[UIImage cld_symbol:@"lock.fill" size:11 weight:UIImageSymbolWeightSemibold]];
            lock.tintColor = muted;
            lock.tag = 3;
            [c addSubview:lock];
        }
        if (on) {
            UIView *mark = [UIView new];
            mark.backgroundColor = t.accentBright;
            mark.layer.cornerRadius = 11;
            mark.tag = 4;
            UIImageView *tick = [[UIImageView alloc] initWithImage:[UIImage cld_symbol:@"checkmark" size:11 weight:UIImageSymbolWeightBold]];
            tick.tintColor = [t inkOn:t.accentBright];
            tick.frame = CGRectMake(0, 0, 22, 22);
            tick.contentMode = UIViewContentModeCenter;
            [mark addSubview:tick];
            mark.userInteractionEnabled = NO;
            [c addSubview:mark];
        }
        c.accessibilityLabel = title;
        c.accessibilityTraits = UIAccessibilityTraitButton | (on ? UIAccessibilityTraitSelected : 0) | (have ? 0 : UIAccessibilityTraitNotEnabled);
        c.isAccessibilityElement = YES;
        __weak typeof(self) ws = self;
        __weak UIControl *wc = c;
        [c addAction:[UIAction actionWithHandler:^(__unused UIAction *a) {
            CLDMove(CLDSpringFast, 0.12, 1, ^{ wc.transform = CGAffineTransformIdentity; }, nil);
            if (!have) { if (ws.onLocked) ws.onLocked(fid); return; }
            if (on) return;
            CLDHapticSelect();
            if (ws.onPick) ws.onPick(fid);
        }] forControlEvents:UIControlEventTouchUpInside];
        [c addAction:[UIAction actionWithHandler:^(__unused UIAction *a) {
            CLDMove(CLDSpringFast, 0.12, 1, ^{ CGFloat k = CLDTheme.shared.design == CLDDesignMaterial ? 0.985 : 0.97; wc.transform = CGAffineTransformMakeScale(k, k); }, nil);
        }] forControlEvents:UIControlEventTouchDown];
        [c addAction:[UIAction actionWithHandler:^(__unused UIAction *a) {
            CLDMove(CLDSpringFast, 0.18, 1, ^{ wc.transform = CGAffineTransformIdentity; }, nil);
        }] forControlEvents:UIControlEventTouchUpOutside | UIControlEventTouchCancel];
        [self addSubview:c];
        [cells addObject:c];
    }
    _cells = cells;
    return self;
}

- (void)tapped:(CLDNickFontTile *)c {
    NSString *fid = _ids[[_tiles indexOfObject:c]];
    if (!c.held) { CLDHapticLight(); if (self.onLocked) self.onLocked(fid); return; }
    if (c.worn) return;
    CLDHapticSelect();
    if (self.onPick) self.onPick(fid);
}
- (void)wear:(NSString *)fid {
    for (NSUInteger i = 0; i < _tiles.count; i++) _tiles[i].worn = [_ids[i] isEqualToString:fid ?: @""];
}
- (CGFloat)heightForWidth:(__unused CGFloat)width {
    if (_tiles) {
        NSUInteger rows = (_tiles.count + 1) / 2;
        return Tall(24) + 11 + rows * Tall(99) + (rows - 1) * kGap;
    }
    NSUInteger rows = (_cells.count + 1) / 2;
    return kHeroH + 4 + rows * kCellH + (rows ? rows - 1 : 0) * kGap;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width, cw = floor((W - kGap) / 2);
    if (_tiles) {
        _head.frame = CGRectMake(12, 0, W - 24, Tall(24));
        CGFloat h = Tall(99);
        for (NSUInteger i = 0; i < _tiles.count; i++)
            _tiles[i].frame = CGRectMake(i % 2 ? W - cw : 0, Tall(24) + 11 + (i / 2) * (h + kGap), cw, h);
        return;
    }
    _hero.frame = CGRectMake(8, 6, W - 16, kHeroH - 12);
    for (NSUInteger i = 0; i < _cells.count; i++) {
        UIControl *c = _cells[i];
        CGFloat x = (i % 2) ? W - cw : 0, y = kHeroH + 4 + (i / 2) * (kCellH + kGap);
        c.frame = CGRectMake(x, y, cw, kCellH);
        UIView *sample = [c viewWithTag:1], *named = [c viewWithTag:2], *lock = [c viewWithTag:3], *mark = [c viewWithTag:4];
        CGFloat right = mark ? 40 : 14;
        sample.frame = CGRectMake(14, 14, cw - 14 - right, 34);
        CGFloat nx = 14;
        if (lock) { lock.frame = CGRectMake(14, kCellH - 30, 14, 16); nx = 32; }
        named.frame = CGRectMake(nx, kCellH - 32, cw - nx - 14, 20);
        mark.frame = CGRectMake(cw - 32, 10, 22, 22);
    }
}
@end
