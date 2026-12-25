// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// CLDM3Home — the Material 3 menu's tile: the parts of a page two in a line, the icons to choose from, a page's button.
#pragma once
#import "CLDBento.h"
#import "CLDTheme.h"

@interface CLDM3Tile : CLDPressControl
// corners: top left, top right, bottom right, bottom left
- (instancetype)initWithFill:(UIColor *)fill corners:(const CGFloat[4])corners;
@property (nonatomic, strong) UIColor *fill;
@property (nonatomic, copy) void (^onTap)(void);
// The words stand at the foot: `side` from the edges, `foot` from the bottom, the lines `gap` apart.
@property (nonatomic) CGFloat side, foot, gap;
@property (nonatomic) NSTextAlignment align;
// The picture before the words, in the middle of the tile: a glyph of 24 at 20, the words from 58.
- (void)lead:(UIImage *)glyph ink:(UIColor *)ink say:(NSString *)text font:(UIFont *)font ink:(UIColor *)words;
- (void)shape:(const CGFloat[4])corners;
// The tiles of one grid, set the same way: the glyph's place and the size of the names that the longest of them needs.
+ (void)level:(NSArray<CLDM3Tile *> *)tiles;
@property (nonatomic) BOOL wide;   // alone in its line, twice a column
- (UILabel *)say:(NSString *)text size:(CGFloat)size wght:(CGFloat)wght ink:(UIColor *)ink lines:(NSInteger)lines;
- (void)mark:(UIView *)view turn:(CGFloat)degrees where:(CGRect (^)(CGSize tile))where;   // a picture, cut by the tile
@end
