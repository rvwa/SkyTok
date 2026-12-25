// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// CLDBento — the Material 3 home's pieces (22.12, owner: «меню должно по коду выглядеть 1 в 1 как эталон»): the press every
// tile answers with, the harmonic tile with a picture that fades down, and the small drawings on them.
#import <UIKit/UIKit.h>

// The press: 0.985 in 110 ms, back in 140 (0.2, 0, 0, 1), a wave from the finger in the words' colour. Liquid Glass has no wave.
@interface CLDPressControl : UIControl
@property (nonatomic, strong) UIColor *waveInk;   // the text's colour by default
// 25.12 (owner: «анимации в стиле md3 expressive»; Google's shape morph): while the finger holds it, a Material 3 control's
// corners go to this, on the fast spatial spring (0: the shape stays). One that draws its own shape asks cornerNow: for each
// corner in reshape; the others have the layer's radius moved.
@property (nonatomic) CGFloat heldRadius;
- (void)restAt:(CGFloat)radius;   // the layer's radius while nobody holds it, also when it changes under the finger
- (CGFloat)cornerNow:(CGFloat)rest;
- (void)reshape;
@end

// The picture's fade on a tile of this colour, top and bottom.
void CLDBentoTones(UIColor *fill, UIColor **top, UIColor **bottom);

@interface CLDBentoTile : CLDPressControl
// corners: top left, top right, bottom right, bottom left
- (instancetype)initWithTitle:(NSString *)title fill:(UIColor *)fill corners:(const CGFloat[4])corners;
@property (nonatomic, readonly) UIColor *fill, *ink;
@property (nonatomic, copy) void (^onTap)(void);
@property (nonatomic) CGFloat badgeGap;            // over the name, 6 by default
// The big picture: a glyph fading down, or any view; where says its frame in a tile of that size, before the turn.
- (void)setMark:(NSString *)glyph turn:(CGFloat)degrees where:(CGRect (^)(CGSize tile))where;
- (void)setMarkView:(UIView *)v turn:(CGFloat)degrees where:(CGRect (^)(CGSize tile))where;
@property (nonatomic, strong) UIView *badge;      // a small thing over the name (its bounds are its size)
@property (nonatomic) BOOL nameAtEnd;             // the name in the middle of the height, at the right (16 pt)
@property (nonatomic) BOOL nameAtStart;           // the wide tile: the name in the middle, at the left (16.5 pt)
@property (nonatomic, strong) UIView *side;       // the wide tile's drawing at the right (its bounds are its size)
- (void)addSwitchOn:(BOOL)on changed:(void (^)(BOOL on))changed;   // top right; with nameAtEnd in the middle of the height
@end

// A shape with four corners of its own: top left, top right, bottom right, bottom left
UIBezierPath *CLDFourCorners(CGRect b, const CGFloat c[4]);
// The harmonic mixes the tiles are filled with, 0…1 from a to b.
UIColor *CLDBentoMix(UIColor *a, UIColor *b, CGFloat t);
UIView *CLDBentoPhone(UIColor *fill);                                    // a phone with a heart and two lines
UIView *CLDBentoChips(NSArray<UIImage *> *pics, UIColor *fill);          // 32 pt chips overlapping by 8
UIView *CLDBentoFan(UIImage *small, UIImage *middle, UIImage *big);      // three app icons, 26, 38 and 52 pt
UIView *CLDBentoCookie(UIColor *line);                                   // a twelve-petal outline with «Aa»
