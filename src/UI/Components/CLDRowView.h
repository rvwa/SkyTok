// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// CLDRowView — one reusable settings row: scalloped chip + title/subtitle + a
// trailing control (toggle, value+chevron, chevron, or none). Tap via onTap.
#import <UIKit/UIKit.h>

typedef NS_ENUM(NSInteger, CLDRowTrailing) {
    CLDTrailingNone = 0,
    CLDTrailingChevron,
    CLDTrailingValueChevron,
    CLDTrailingToggle,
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
@property (nonatomic, readonly) NSString *symbolName;   // 2.1.4: for pinned tiles
@property (nonatomic, readonly) CLDRowTrailing trailingKind;
// 0.70 (owner: «вместо описания — i: когда выключено, обычное описание, когда включено, оно плавно
// переходит в i»): a toggle row with a subtitle folds the subtitle into an ⓘ after the title while ON.
@property (nonatomic, copy)   void (^onInfo)(void);
// 0.70: a small live picture of the setting (CLDMiniPreview), right before the value / chevron.
@property (nonatomic, strong) UIView *preview;
- (void)applyTheme;
@end

// A tiny drawing (about 44×26 pt) for a row: `draw` paints it in the given rect, with the theme's
// colours at hand; -setNeedsDisplay redraws it.
@interface CLDMiniPreview : UIView
@property (nonatomic, copy) void (^draw)(CGContextRef ctx, CGRect rect);
+ (instancetype)previewWithDraw:(void (^)(CGContextRef ctx, CGRect rect))draw;
@end
