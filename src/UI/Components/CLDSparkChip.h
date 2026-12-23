// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// CLDSparkChip — reusable scalloped icon chip (accent fill + SF Symbol glyph).
#import <UIKit/UIKit.h>

@interface CLDSparkChip : UIView
@property (nonatomic, strong, readonly) UIImageView *glyph;
@property (nonatomic, assign) BOOL soft;   // soft = translucent accent fill + accent-coloured glyph
// 2.1.6: Material 3 Expressive shapes (photo 6): 0 the chip spark, 1 cookie, 2 four-leaf, 3 eight-leaf, 4 soft burst, 5 sunny
@property (nonatomic, assign) NSInteger shapeKind;
// 15.12 (the designer's menu): Material 3 rows start with a rounded square in the accent's container tone, the picture in
// the accent; a switched-off function's square goes grey (dimmed).
@property (nonatomic, assign) BOOL squircle;
@property (nonatomic, assign) BOOL bare;   // 21.12 (the reference rows): no fill, the glyph alone (24 pt) in the accent
@property (nonatomic) BOOL block;   // 23.12: Material 3 — the picture on a rounded block (other designs ignore it)
// 23.12 (frame 31): with a block, the picture 30 and this small sign in its corner (@"" — the larger picture alone)
@property (nonatomic, copy) NSString *corner;
@property (nonatomic, assign) BOOL dimmed;
- (void)setDimmed:(BOOL)dimmed animated:(BOOL)animated;
- (instancetype)initWithSymbol:(NSString *)symbol soft:(BOOL)soft;
- (void)applyTheme;
@end
