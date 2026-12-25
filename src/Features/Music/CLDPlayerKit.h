// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// What every player of the mod is built from (24.12, the owner's drawing of the sound page: the cover as a banner, a wave to
// seek with, a lobed play button, two connected buttons in a card). Material 3 Expressive's own measures; Liquid Glass and
// Nothing keep their materials on the same layout.
#pragma once
#import <UIKit/UIKit.h>
#import "CLDPlayMorph.h"
#import "CLDSpringButton.h"

// The colours. Material's are tones of the accent (or of a cover, given as the seed).
@interface CLDPlayerLook : NSObject
@property (nonatomic, readonly) BOOL dark;
@property (nonatomic, strong, readonly) UIColor *ground;               // the page under it; nil: the page keeps its own
@property (nonatomic, strong, readonly) UIColor *over;                 // what a banner's foot is shaded with
@property (nonatomic, strong, readonly) UIColor *card, *track, *wave, *text, *soft, *edge;   // edge: Nothing's hairline
@property (nonatomic, strong, readonly) UIColor *button, *onButton, *buttonSign, *chosen, *onChosen;
@property (nonatomic, strong, readonly) UIColor *cookie, *onCookie, *cookieOn, *onCookieOn;
@property (nonatomic, strong, readonly) UIColor *pillA, *onPillA, *pillB, *onPillB;
+ (instancetype)dark:(BOOL)dark seed:(UIColor *)seed;                  // nil: the accent
@end

// The played part waves while it plays, a handle between it and the rest, a dot at the end. Dragged or tapped to seek.
@interface CLDWaveBar : UIView
@property (nonatomic) double progress;
@property (nonatomic) BOOL playing;
@property (nonatomic) BOOL idle;                        // nothing of this sound is played yet: a plain line, no handle
@property (nonatomic, copy) void (^onSeek)(double f);
@property (nonatomic, copy) void (^onDrag)(double f);   // while the finger moves
@property (nonatomic, copy) NSString *(^say)(double f); // the place in words, for VoiceOver
@property (nonatomic, strong) UIColor *ink, *restInk;   // restInk nil: the ink at 0.3
@property (nonatomic) CGFloat thick, inset;             // 4 and 10
@property (nonatomic) BOOL still;                       // shows only: no handle, no touches
@property (nonatomic, readonly) BOOL held;              // a finger is on it
@end

// Play and pause on a shape: twelve lobes at rest, a soft square while it plays.
@interface CLDCookieButton : CLDSpringButton
@property (nonatomic, readonly) BOOL playing;
@property (nonatomic) BOOL busy;                        // the loading indicator in the sign's place
@property (nonatomic, strong) UIColor *plate, *sign;    // its colours at rest, where the look's would not show
- (void)setPlaying:(BOOL)playing animated:(BOOL)animated;
- (void)press;                                          // turns over at once, before the player has done its part
- (void)wear:(CLDPlayerLook *)look;
@end

// One of a connected row: round at the row's ends, 6 between, 3 while held, round all over when chosen.
@interface CLDLinkButton : CLDSpringButton
- (instancetype)initWithTitle:(NSString *)title symbol:(NSString *)symbol;
- (void)setTitle:(NSString *)title symbol:(NSString *)symbol on:(BOOL)on animated:(BOOL)animated;
- (void)wear:(CLDPlayerLook *)look;
@end
void CLDLinkRow(NSArray<CLDLinkButton *> *row, CGRect frame);

// A line of text that runs along when it does not fit.
@interface CLDRunLabel : UIView
@property (nonatomic) BOOL atOnce;                      // new words come without a fade
@property (nonatomic, copy) NSString *text;
@property (nonatomic, strong) UIFont *font;
@property (nonatomic, strong) UIColor *color;
@end

// The cover across the whole width, melting into the page at its foot.
@interface CLDCoverBanner : UIView
@property (nonatomic, strong) UIColor *over;            // the page's colour
@property (nonatomic) CGFloat words;                    // how much of the foot has text on it
@property (nonatomic) CGFloat bar;                      // how much of the top has signs on it (100)
@property (nonatomic) CGFloat lag;                      // the picture's own shift, for the scroll
@property (nonatomic, readonly) UIImage *picture;
- (void)setPicture:(UIImage *)picture animated:(BOOL)animated;
@end

// The card: the wave, the times, a connected row.
@interface CLDWaveCard : UIView
@property (nonatomic, readonly) CLDWaveBar *bar;
@property (nonatomic, readonly) UILabel *from, *to;
@property (nonatomic, copy) NSArray<CLDLinkButton *> *row;
@property (nonatomic, copy) NSArray<CLDToneButton *> *between;   // small buttons between the two times
@property (nonatomic) BOOL flat;                          // on a glass sheet: a tint, not a second plate; set before wear:
- (void)wear:(CLDPlayerLook *)look;
- (void)showTime:(double)now of:(double)all playing:(BOOL)playing idle:(BOOL)idle;
- (CGFloat)height;
@end

NSString *CLDPlayerTime(double s);
// The parts come up one after another; with Reduce Motion they only fade.
void CLDRiseIn(NSArray<UIView *> *views, CGFloat by);
// A round button without a plate of its own (back and ahead 10 seconds, the next track)
CLDToneButton *CLDPlayerSmall(NSString *symbol, CGFloat size, NSString *label, id target, SEL action);
