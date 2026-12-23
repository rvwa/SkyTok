// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import <UIKit/UIKit.h>

// 21.12 («Небо 02», «Отметить рекламу» → «Где реклама»): the part of a video where the author reads an advert, chosen on a
// strip of its frames with two red handles; the chosen part can be listened to before it is sent.
@interface CLDSponsorEditor : UIView
- (instancetype)initWithStream:(NSURL *)stream length:(double)length start:(double)start stop:(double)stop;
@property (nonatomic, readonly) double start, stop;   // seconds
@property (nonatomic, readonly) double length;
@property (nonatomic, copy) void (^changed)(CLDSponsorEditor *e);
- (void)stopListening;
@end

// The stream TikTok plays for `aweme` (its own CDN address), nil when there is none.
NSURL *CLDSponsorStreamOf(id aweme);
