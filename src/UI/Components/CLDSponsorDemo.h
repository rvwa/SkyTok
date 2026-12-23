// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// 21.12 («Небо 02», 3.4 «Визуал и плеер»): the sponsor block shown, as the reference's picture of it — a bar with a red
// part (38–62 %, «Реклама»), the thumb runs, jumps past the red part and a dark pill «Реклама пропущена · Вернуть» shows
// for a moment. A 4.6 s loop; skipping off → the thumb runs through; Reduce Motion → one still frame. No network.
#import <UIKit/UIKit.h>

@interface CLDSponsorDemo : UIView
@property (nonatomic) BOOL skips;   // «Пропускать рекламу»
+ (CGFloat)height;
@end
