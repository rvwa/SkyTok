// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDM3Home.h"
#import "CLDM3Motion.h"
#import "CLDTouch.h"

@interface CLDM3Mark : NSObject {
@public
    UIView *view;
    CGFloat turn;
    CGRect (^where)(CGSize);
}
@end
@implementation CLDM3Mark
@end

@implementation CLDM3Tile {
    CGFloat _c[4];
    CAShapeLayer *_mask;
    NSMutableArray<CLDM3Mark *> *_marks;
    NSMutableArray<UILabel *> *_words;
    UIImageView *_lead;
    UIFont *_plain;   // the name's font before it was fitted
    NSHashTable<CLDM3Tile *> *_mates;
}
- (instancetype)initWithFill:(UIColor *)fill corners:(const CGFloat[4])corners {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    for (int i = 0; i < 4; i++) _c[i] = corners[i];
    _marks = [NSMutableArray array];
    _words = [NSMutableArray array];
    _side = 13; _foot = 13; _gap = 0;
    _align = NSTextAlignmentNatural;
    _mask = [CAShapeLayer layer];
    self.layer.mask = _mask;
    self.heldRadius = 16;
    self.fill = fill;
    self.waveInk = CLDTheme.shared.menuAccent;
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    [self addTarget:self action:@selector(fire) forControlEvents:UIControlEventTouchUpInside];
    return self;
}
- (void)setFill:(UIColor *)fill { _fill = fill; self.backgroundColor = fill; }
- (void)fire { if (self.onTap) { CLDHapticLight(); self.onTap(); } }
- (UILabel *)say:(NSString *)text size:(CGFloat)size wght:(CGFloat)wght ink:(UIColor *)ink lines:(NSInteger)lines {
    UILabel *l = [UILabel new];
    l.text = text;
    l.font = [CLDTheme.shared m3FontOfSize:size wght:wght];
    l.textColor = ink;
    l.numberOfLines = lines;
    l.adjustsFontSizeToFitWidth = YES;
    l.minimumScaleFactor = 0.7;
    l.userInteractionEnabled = NO;
    [self addSubview:l];
    [_words addObject:l];
    self.accessibilityLabel = self.accessibilityLabel.length ? [NSString stringWithFormat:@"%@, %@", self.accessibilityLabel, text] : text;
    return l;
}
- (void)lead:(UIImage *)glyph ink:(UIColor *)ink say:(NSString *)text font:(UIFont *)font ink:(UIColor *)words {
    _lead = [[UIImageView alloc] initWithImage:glyph];
    _lead.tintColor = ink;
    _lead.contentMode = UIViewContentModeCenter;
    [self addSubview:_lead];
    UILabel *l = [self say:text size:15 wght:500 ink:words lines:2];
    l.font = font;
    _plain = l.font;   // as the label wears it: the app-wide font may have made it bigger
}
+ (void)level:(NSArray<CLDM3Tile *> *)tiles {
    NSHashTable *all = [NSHashTable weakObjectsHashTable];
    for (CLDM3Tile *t in tiles) { [all addObject:t]; t->_mates = all; [t setNeedsLayout]; }
}
- (CGFloat)longestWord {
    CGFloat most = 0;
    for (NSString *w in [_words.firstObject.text componentsSeparatedByString:@" "]) most = MAX(most, ceil([w sizeWithAttributes:@{ NSFontAttributeName: _plain }].width));
    return most;
}
- (void)shape:(const CGFloat[4])corners { for (int i = 0; i < 4; i++) _c[i] = corners[i]; [self setNeedsLayout]; }
- (void)mark:(UIView *)view turn:(CGFloat)degrees where:(CGRect (^)(CGSize))where {
    CLDM3Mark *m = [CLDM3Mark new];
    m->view = view; m->turn = degrees; m->where = [where copy];
    view.userInteractionEnabled = NO;
    [self insertSubview:view atIndex:_marks.count];
    [_marks addObject:m];
    [self setNeedsLayout];
}
- (void)reshape {
    CGFloat half = MIN(self.bounds.size.width, self.bounds.size.height) / 2, c[4];
    for (int i = 0; i < 4; i++) c[i] = [self cornerNow:MIN(half, _c[i])];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _mask.frame = self.bounds;
    _mask.path = CLDFourCorners(self.bounds, c).CGPath;
    [CATransaction commit];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize s = self.bounds.size;
    if (s.width < 2 || s.height < 2) return;
    [self reshape];
    // «where» is written for left to right; the mirror keeps a picture away from its words
    BOOL rtl = self.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
    for (CLDM3Mark *m in _marks) {
        CGRect r = m->where(s);
        if (rtl) r.origin.x = s.width - CGRectGetMaxX(r);
        m->view.transform = CGAffineTransformIdentity;
        if (!CGSizeEqualToSize(m->view.bounds.size, r.size)) m->view.bounds = (CGRect){ CGPointZero, r.size };
        m->view.center = CGPointMake(CGRectGetMidX(r), CGRectGetMidY(r));
        m->view.transform = CGAffineTransformMakeRotation(m->turn * M_PI / 180);
    }
    if (_lead) {   // the glyph and the name on one line, both in the tile's middle
        UILabel *l = _words.firstObject;
        CGFloat side = 24, at = 20, x = 58, end = 12, word = [self longestWord], column = _wide ? (s.width - 2) / 2 : s.width;
        // 25.12 (Saved 338630: «Лента» over «Спонсор-блок», each with a margin and a size of its own): the longest word sets the grid
        for (CLDM3Tile *t in _mates) if (t->_lead) word = MAX(word, [t longestWord]);
        if (word > column - x - end) { at = 14; x = 46; end = 8; }   // a narrow screen: a word is never broken in its middle
        UIFont *f = word > column - x - end ? [CLDTheme font:_plain times:MAX(0.7, (column - x - end) / word)] : _plain;
        if (![l.font isEqual:f]) l.font = f;
        CGFloat room = s.width - x - end;
        _lead.frame = CGRectMake(rtl ? s.width - at - side : at, (s.height - side) / 2, side, side);
        l.textAlignment = rtl ? NSTextAlignmentRight : NSTextAlignmentLeft;
        l.frame = CGRectMake(rtl ? end : x, 4, room, s.height - 8);
        return;
    }
    CGFloat w = s.width - _side * 2, y = s.height - _foot;
    NSTextAlignment a = _align;
    if (rtl && a == NSTextAlignmentRight) a = NSTextAlignmentLeft;
    else if (a == NSTextAlignmentNatural) a = rtl ? NSTextAlignmentRight : NSTextAlignmentLeft;
    for (UILabel *l in _words.reverseObjectEnumerator) {
        l.textAlignment = a;
        CGFloat h = ceil([l sizeThatFits:CGSizeMake(w, CGFLOAT_MAX)].height);
        CGFloat most = ceil(l.font.lineHeight * MAX(1, l.numberOfLines)) + 1;
        h = MIN(h, most);
        y -= h;
        l.frame = CGRectMake(_side, y, w, h);
        y -= _gap;
    }
}
@end
