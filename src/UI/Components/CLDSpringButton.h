// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// Buttons that move on Material 3 Expressive's springs (25.12, owner: «сделай нормальные MD3 Expressive анимации кнопкам, а то они
// при нажатии просто дёрганно переходят в другой вид»). The whole way is worked out at the touch and given to Core Animation,
// so it stays even while the main thread starts a track or TikTok builds a page.
#pragma once
#import <UIKit/UIKit.h>
#import "CLDM3Motion.h"

// A number on a spring. Aimed anew it goes on from where it is, with the speed it has; it may also start a moment later.
typedef struct { double to, off, speed, w, z; CFTimeInterval at; } CLDLeg;
typedef struct { CLDLeg a, b; BOOL two; } CLDWay;
extern const CFTimeInterval CLDWayEnd;                                     // the moment everything has come to rest
void CLDWayPut(CLDWay *way, CGFloat v);                                    // stands there at once
void CLDWayAim(CLDWay *way, CLDSpringKind spring, CGFloat to, CFTimeInterval start);   // start 0: now
void CLDWayKick(CLDWay *way, CLDSpringKind spring, CGFloat speed);         // pushed out of its place, comes back
CGFloat CLDWayAt(const CLDWay *way, CFTimeInterval when);
CFTimeInterval CLDWayLeft(const CLDWay *way);                              // seconds until it rests
// the values of `path` from now on for `secs`, sixty a second
CAKeyframeAnimation *CLDWayKeys(NSString *path, CFTimeInterval secs, id (^value)(CFTimeInterval when));

// A plate and what stands on it. Held, the corners tighten and it either grows by 15 % to its neighbours, who give way (a standard
// button group), or shrinks a little when it stands alone.
@interface CLDSpringButton : UIControl {
    @protected
    CLDWay _down, _form, _tone;   // how far it is held, the shape's change and the colour's when it is chosen, 0…1
}
@property (nonatomic, readonly) BOOL on;
@property (nonatomic, weak) CLDSpringButton *before, *after;
@property (nonatomic) CGFloat swell, shrink;                 // 0 and 0.08; shrink counts without swell
@property (nonatomic, strong) UIColor *fill, *ink, *onFill, *onInk, *edge;
@property (nonatomic, strong, readonly) UIView *face;        // the sign and the words; goes with the plate
@property (nonatomic, strong, readonly) UIImageView *icon;
- (void)setOn:(BOOL)on animated:(BOOL)animated;
- (void)setSymbol:(NSString *)name size:(CGFloat)size;
- (void)paint;                                               // the colours were set
- (void)go;                                                  // a way was aimed
- (void)pop;                                                 // the sign springs up from 0.6
- (void)nudge:(CGFloat)dx turn:(CGFloat)angle;               // the sign goes that way and comes back
// what a kind of button draws
- (UIBezierPath *)plateIn:(CGRect)r at:(CFTimeInterval)when;
- (void)inkChanged:(UIColor *)ink;
@end
UIBezierPath *CLDSlab(CGRect b, CGFloat l, CGFloat r);       // a box with its own corners at the left and the right end
void CLDSpringRow(NSArray<CLDSpringButton *> *row);          // neighbours for one another

// An icon button: round at rest, a soft square when it is on.
@interface CLDToneButton : CLDSpringButton
@property (nonatomic) CGFloat onRadius, heldRadius;          // 14 and 10
@end
