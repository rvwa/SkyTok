// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// The parts of the music's own screens (25.12, owner: «анимации в плеере при нажатии на все… должны выглядеть 1в1», «весь вид
// музыки и плееров»): the mini player, the full player and the music tab. Every size, colour, time and curve is the
// reference's (TuneParts, TuneViews, Motion). The page that opens from a sound keeps the owner's drawing (CLDPlayerKit).
// Movement is worked out at the touch and given to Core Animation, so it stays even while the main thread starts a track.
#pragma once
#import <UIKit/UIKit.h>

// Android's interpolators: y for the time t, 0…1
typedef CGFloat (^CLDTuneEase)(CGFloat t);
CLDTuneEase CLDTuneEven(void);              // linear (setInterpolator(null))
CLDTuneEase CLDTuneUsual(void);             // AccelerateDecelerate, the default of View.animate()
CLDTuneEase CLDTuneSlow(CGFloat factor);    // Decelerate(factor)
CLDTuneEase CLDTuneOver(CGFloat tension);   // Overshoot(tension)
CLDTuneEase CLDTuneBezier(CGFloat x1, CGFloat y1, CGFloat x2, CGFloat y2);

// Runs a number of the layer from where it stands to `to`; the layer itself is set at once. Nothing moves with Reduce Motion.
void CLDTuneRun(CALayer *layer, NSString *path, CGFloat to, CFTimeInterval secs, CLDTuneEase ease);
void CLDTuneTouch(UIView *view, BOOL down);     // a surface under a finger: 0.985 in 110 ms, back in 140
void CLDTuneSink(UIView *view, BOOL down);      // a cover or a card: 0.95 in 120 ms, back in 220
void CLDTunePop(UIView *view);                  // the heart: 0.7 → 1 in 380 ms, Overshoot 3
void CLDTuneRise(UIView *view);                 // a surface at the bottom: up by its height and in, 280 ms

UIColor *CLDTuneMix(UIColor *a, UIColor *b, CGFloat t);

// The colours of the pages (the full player takes the cover's instead).
@interface CLDTuneLook : NSObject
@property (nonatomic, strong, readonly) UIColor *ground, *ink, *soft, *primary, *onPrimary, *surface, *tile, *highest, *tonal, *onTonal, *outline;
+ (instancetype)now;
@end

typedef struct { CGFloat tl, tr, br, bl; } CLDTuneCorners;

// A plate with its own four corners: held, they head for `held` (260 ms, Overshoot 1.8; back in 200) and a ripple goes out
// from the finger.
@interface CLDTuneTile : UIView
@property (nonatomic, strong) UIColor *fill, *stroke, *ripple;    // nil: none; the stroke is 1 thick, inside
@property (nonatomic) CLDTuneCorners corners;
@property (nonatomic) CGFloat held;                      // below 0: the corners stay (the default)
- (void)press:(BOOL)down at:(CGPoint)p;
@end

// An icon on a plate that is a circle at rest: held, the corner goes to `pressed` (160 ms) and the button to 0.92 (90 ms); let
// go, they spring back (420 ms Overshoot 2.4, 260 ms Overshoot 2.2). The corner is a part of the shorter side, 0.5 a circle.
@interface CLDTuneButton : UIControl
- (instancetype)initWithIcon:(CGFloat)side glyph:(NSString *)glyph label:(NSString *)label;
@property (nonatomic, readonly) UIImageView *icon;
@property (nonatomic) CGFloat pressScale;                // 0.92
@property (nonatomic) BOOL loading;                      // the loading shape in the icon's place
@property (nonatomic, copy) void (^onTap)(void);         // after the button has begun its way back
@property (nonatomic, copy) NSString *glyph;
@property (nonatomic, copy) NSString *letter;            // a sign of text instead of the icon
- (void)setFill:(UIColor *)fill ink:(UIColor *)ink;      // fill nil: no plate
- (void)setRest:(CGFloat)rest pressed:(CGFloat)pressed animated:(BOOL)animated;   // 0.5 and 0.22
@end

// An icon without a plate, 48: only a round ripple under the finger.
@interface CLDTuneIcon : UIControl
- (instancetype)initWithIcon:(CGFloat)side glyph:(NSString *)glyph label:(NSString *)label;
@property (nonatomic, copy) NSString *glyph;
@property (nonatomic, strong) UIColor *ink;
@property (nonatomic, copy) void (^onTap)(void);
@end

// «Текст» and «Очередь»: 40 high, corners 20 outside and 6 inside, 20 all round when chosen.
@interface CLDTuneSegment : UIControl
- (instancetype)initWithTitle:(NSString *)title glyph:(NSString *)glyph;
@property (nonatomic, copy) void (^onTap)(void);
- (void)setCorners:(CLDTuneCorners)c fill:(UIColor *)fill ink:(UIColor *)ink;
- (CGFloat)width;
@end

// The seek line, 54 with the times under it, 32 without: what is played waves while it plays, a round thumb, a dot at the end.
// The place is taken at the touch, the track goes there when the finger leaves.
@interface CLDTuneWave : UIView
@property (nonatomic) double progress, duration;
@property (nonatomic) BOOL playing, times;
@property (nonatomic, readonly) BOOL dragging;
@property (nonatomic, copy) void (^onSeek)(double f);
- (void)setOn:(UIColor *)on off:(UIColor *)off text:(UIColor *)text;
@end

// The line at the foot of the mini player: 4 high, 12 from the sides.
@interface CLDTuneLine : UIView
@property (nonatomic) double progress;
@property (nonatomic, strong) UIColor *on, *off;
@end
