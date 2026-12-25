// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// The menu's motion in one place: the reference's curves (Motion.java, DisclosureBody.java), its springs (M3Type.java) and
// a clock that stops by itself.
#pragma once
#import <UIKit/UIKit.h>

// y of cubic-bezier(x1, y1, x2, y2) at the time x (0…1)
CGFloat CLDCurveAt(CGFloat x1, CGFloat y1, CGFloat x2, CGFloat y2, CGFloat x);

typedef NS_ENUM(NSInteger, CLDCurve) {
    CLDCurveOut,      // .25, 1, .5, 1
    CLDCurveIn,       // .3, 0, .8, .15
    CLDCurveBoth,     // .4, 0, .2, 1
    CLDCurveEM,       // .05, .7, .1, 1    emphasized-decelerate
    CLDCurveE,        // .2, 0, 0, 1       emphasized
    CLDCurveExit,     // .4, 0, 1, 1
};
CGFloat CLDCurveValue(CLDCurve curve, CGFloat x);
UICubicTimingParameters *CLDCurveTiming(CLDCurve curve);
CAMediaTimingFunction *CLDCurveFunction(CLDCurve curve);

// the reference's spatial spring over its 0…1 time: 1 − e^(−6.2t)(cos 8.8t + 0.7045 sin 8.8t)
CGFloat CLDSpatial(CGFloat t);
// Android's OvershootInterpolator, O(s): 1 + (t − 1)²((s + 1)(t − 1) + s)
CGFloat CLDOver(CGFloat s, CGFloat t);

// 24.12 (owner: «сделай интерфейс и под айпады»): the side margins of a page `width` wide. A phone keeps its `usual` ones; on a
// wide screen the page is a column of 640 in the middle (Material's readable width for a list).
CGFloat CLDPageSide(CGFloat width, CGFloat usual);

// Reduce Motion: the Material 3 menu shows the final state at once (the other designs keep the owner's rule of 2.1.31)
BOOL CLDMenuCalm(void);

// Material 3 Expressive's own springs (AndroidX ExpressiveMotionTokens: damping ratio, stiffness). Spatial ones move and
// size things and may pass their end a little; effects change colour and opacity and never do. They start from where the
// view stands, so a new one takes over from one still running.
typedef NS_ENUM(NSInteger, CLDSpringKind) {
    CLDSpringFast,         // 0.6, 800
    CLDSpringDefault,      // 0.8, 380
    CLDSpringSlow,         // 0.8, 200
    CLDSpringFastEffect,   // 1, 3800
    CLDSpringEffect,       // 1, 1600
    CLDSpringSlowEffect,   // 1, 800
};
UISpringTimingParameters *CLDSpringTiming(CLDSpringKind spring, CGVector speed);
// Runs `set` on the spring; with Reduce Motion the end stands at once.
UIViewPropertyAnimator *CLDSpringRun(CLDSpringKind spring, void (^set)(void), void (^done)(void));
// For what all three designs share: Material on the spring, the others in `seconds` as they were (damping 1 — an even curve).
void CLDMove(CLDSpringKind spring, CFTimeInterval seconds, CGFloat damping, void (^set)(void), void (^done)(void));

// Runs `step` with 0…1 once a frame for `seconds`, then `done`. A run started for the same owner and key replaces the one
// before it; it ends with its owner.
void CLDMotionRun(NSObject *owner, NSString *key, CFTimeInterval seconds, void (^step)(CGFloat x), void (^done)(void));
void CLDMotionStop(NSObject *owner, NSString *key);

// A drawn number on one of the springs above: corners, a thumb's place, how far a colour has gone. Aimed anew in the middle of
// its way it goes on from where it is with the speed it has; `now` is where it starts when it stands still. `speed` is the
// finger's, in units a second (CLDSpringOwnSpeed: keep its own). With Reduce Motion the end stands at once.
extern const CGFloat CLDSpringOwnSpeed;
void CLDSpringTo(NSObject *owner, NSString *key, CLDSpringKind spring, CGFloat now, CGFloat to, void (^step)(CGFloat v), void (^done)(void));
void CLDSpringToAt(NSObject *owner, NSString *key, CLDSpringKind spring, CGFloat now, CGFloat to, CGFloat speed, void (^step)(CGFloat v), void (^done)(void));
