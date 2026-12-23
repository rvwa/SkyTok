// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// 21.12 («Небо 02», раздел 3.5 Б/Г): the base colours of Material 3, as the reference's seed picker — a row of round
// samples, each split into its primary (the upper half), secondary and tertiary (the lower quarters). The chosen one has a
// ring, the system one a dot. A tap turns Material colours on, stores the seed and repaints at once. One row is used on
// the home card (34 pt circles, step 40 → 44 for the touch) and on «Оформление» (56 pt cells); both share the choice
// and keep their scroll position across rebuilds.
#import <UIKit/UIKit.h>

@interface CLDSeedStrip : UIView
- (instancetype)initWithCircle:(CGFloat)circle step:(CGFloat)step;
@property (nonatomic, copy) void (^onPick)(NSInteger index);
@end
