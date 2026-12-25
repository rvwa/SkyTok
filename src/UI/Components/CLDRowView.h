// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// CLDRowView — one reusable settings row: scalloped chip + title/subtitle + a
// trailing control (toggle, value+chevron, chevron, or none). Tap via onTap.
#import <UIKit/UIKit.h>
#import "CLDTouch.h"

// The menu's switch (one per design system); 15.12: shared with the home screen's tiles.
@interface CLDSealToggle : UIControl
@property (nonatomic, getter=isOn) BOOL on;
- (void)setOn:(BOOL)on animated:(BOOL)animated;
@property (nonatomic) BOOL listed;   // 23.12: Liquid Glass — in a list's row: the system switch's look (the accent when on, no rim)
// 22.12 (Nothing mockup «меню»): on a lit (white) tile the Nothing switch swaps its ink and page colours
@property (nonatomic) BOOL ntInverted;
// 22.12 (the reference's M3Switch.inverted): on a coloured tile the switched-on track and knob take the tile's own pair
- (void)setOnTrack:(UIColor *)track knob:(UIColor *)knob;
// 24.12: how far the switch has got (0 off … 1 on), and a switch made anew going on from there: a page built again by the
// switch's own tap cut its movement short
@property (nonatomic, readonly) CGFloat travelled;
- (void)lean:(BOOL)held;   // the look under the finger, for a row that turns the switch wherever it is tapped
- (void)goOnFrom:(CGFloat)travelled;
@end

// The same switch at its whole size, for lists and stacks that lay a system switch out by its intrinsic size.
@interface CLDSwitch : CLDSealToggle
@end

typedef NS_ENUM(NSInteger, CLDRowTrailing) {
    CLDTrailingNone = 0,
    CLDTrailingChevron,
    CLDTrailingValueChevron,
    CLDTrailingToggle,
    CLDTrailingValue,   // 23.12: a value alone (a slider's number)
    CLDTrailingCheck,   // 23.12: the chosen one of a list, where a tap chooses at once
};

@interface CLDRowView : UIControl
- (instancetype)initWithSymbol:(NSString *)symbol
                         title:(NSString *)title
                      subtitle:(NSString *)subtitle
                      trailing:(CLDRowTrailing)trailing;
@property (nonatomic, copy)   NSString *value;        // for value+chevron
@property (nonatomic, assign, getter=isOn) BOOL on;   // for toggle
@property (nonatomic, assign) BOOL showSeparator;     // top hairline
@property (nonatomic, copy)   void (^onToggle)(BOOL);
@property (nonatomic, copy)   void (^onTap)(void);
@property (nonatomic, copy)   NSString *detail;       // long-press description (else the subtitle)
@property (nonatomic, readonly) NSString *titleText, *subtitleText;
@property (nonatomic, copy) NSString *place;              // 23.12: among the search's results the line under the name is the section's name
@property (nonatomic, copy) NSString *subtitleOverride;   // 2.1.55: a status line in place of the subtitle (fades in)
@property (nonatomic, readonly) NSString *symbolName;   // 2.1.4: for pinned tiles
@property (nonatomic, readonly) CLDRowTrailing trailingKind;
// 0.70 (owner: «вместо описания — i: когда выключено, обычное описание, когда включено, оно плавно
// переходит в i»): a toggle row with a subtitle folds the subtitle into an ⓘ after the title while ON.
@property (nonatomic, copy)   void (^onInfo)(void);
// 0.70: a small live picture of the setting (CLDMiniPreview), right before the value / chevron.
@property (nonatomic, strong) UIView *preview;
@property (nonatomic, strong) UIColor *mark;      // 23.12: a colour's row — a dot of it before the value
@property (nonatomic, strong) UIImage *face;      // 23.12: a person's round picture before the value
@property (nonatomic, strong) UIImage *picture;   // 23.12: a picture of its own in place of the symbol's block
// 25.12 (owner: «если функция вырублена, то более тёмной становятся её настройки»): the row is a setting of the function with this
// switch. While that is off the row stands back, its words paler and its tile nearer to the page; it still takes taps. A row
// may have more than one. See CLDNeeds.h for the key and the block.
- (void)cornersFrom:(CLDRowView *)old;   // the page was built again: the tile's corners go on from the old row's to their own
- (void)needs:(NSString *)key;
- (void)needs:(NSString *)key when:(BOOL (^)(void))on;
@property (nonatomic, readonly) BOOL dependent;
- (void)applyTheme;
// 2.1.24 (owner: «меню как у эталона 1:1, Material 3»): in Material 3 a row is one tile of its list — its own fill, large
// corners at the ends of the list and small ones inside, which spring round while the finger holds it.
@property (nonatomic, strong) UIColor *tileFill;
@property (nonatomic) CGFloat tileTop, tileBottom;
// 2.1.24: a control under the row's name, the row's whole width (a choice made right in the list)
@property (nonatomic, strong) UIView *below;
// 2.1.52: a function whose settings open under it (the reference's disclosure arrow); `expanded` turns the arrow up
@property (nonatomic) BOOL disclosure, expanded;
// 23.12: a function with settings of its own — the row opens its page, the switch stays apart behind a thin line
@property (nonatomic) BOOL opensPage;
// 2.1.32 (owner: «верни иконки для разделов, формы Material 3 должны быть именно на функциях»): a row that opens a
// subsection keeps its picture; a function starts with a Material 3 shape.
@property (nonatomic) BOOL keepsIcon;
- (CGFloat)preferredHeight;
@end

// 2.1.24: Material 3 segmented buttons — one outlined capsule, the chosen part filled with a check before its name.
@interface CLDSegments : UIControl
- (instancetype)initWithLabels:(NSArray<NSString *> *)labels chosen:(NSInteger)chosen;
@property (nonatomic) NSInteger chosen;
@property (nonatomic, copy) void (^onPick)(NSInteger i);
@property (nonatomic) BOOL tabs;   // 23.12: Material 3 — a page's tabs (48 high): the chosen one a primary pill
@property (nonatomic) BOOL foot;   // the tabs' second line: its large corners are at the bottom
@property (nonatomic) BOOL apart;  // 24.12: Material 3 — buttons of their own, 6 apart (the look card's designs)
@property (nonatomic, strong) UIColor *ground;   // 23.12: Liquid Glass — the coloured glass it stands on; nil: the page
@end

// 15.12: the designer's slider (Material 3 Expressive); `ground` is the colour under it (the gaps by the handle).
void CLDStyleSlider(UISlider *slider, UIColor *ground);

// A tiny drawing (about 44×26 pt) for a row: `draw` paints it in the given rect, with the theme's
// colours at hand; -setNeedsDisplay redraws it.
@interface CLDMiniPreview : UIView
@property (nonatomic, copy) void (^draw)(CGContextRef ctx, CGRect rect);
+ (instancetype)previewWithDraw:(void (^)(CGContextRef ctx, CGRect rect))draw;
@end

// 2.1.26: choices as tiles in a sideways strip under a row (the reference's icons, fonts, shapes, colour dots): a picture
// and a name each; the chosen one has a ring of the accent (colour dots: a rounded square with a ring).
@interface CLDTileChoice : CLDTouchScroll
- (instancetype)initWithImages:(NSArray<UIImage *> *)images labels:(NSArray<NSString *> *)labels chosen:(NSInteger)chosen tile:(CGSize)tile;
@property (nonatomic) BOOL dots;   // round colour swatches, no names
@property (nonatomic, copy) void (^onPick)(NSInteger i);
@end
