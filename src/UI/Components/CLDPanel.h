// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import <UIKit/UIKit.h>

// 2.1.27 (owner: «папки… интерфейс ты должен полностью у эталона взять»): the reference's window for anything more than a
// sentence — a sheet rising from the bottom with a grip, corners of 28, a title, words, lists of choices (a ring each,
// the chosen one filled with a check), rows with an icon, a red row for what removes, an outlined field, and buttons
// stacked under it: the main one filled with the accent, the rest quiet. A button closes it unless kept open.
@interface CLDPanel : NSObject
+ (instancetype)withTitle:(NSString *)title;
- (instancetype)subtitle:(NSString *)text;
- (instancetype)text:(NSString *)text;
- (instancetype)section:(NSString *)title;   // a section's name above the rows that follow; nil only starts a new group
- (instancetype)option:(NSString *)title chosen:(BOOL)chosen stay:(BOOL)stay tap:(void (^)(void))tap;
- (instancetype)item:(NSString *)symbol title:(NSString *)title detail:(NSString *)detail tap:(void (^)(void))tap;
- (instancetype)danger:(NSString *)symbol title:(NSString *)title detail:(NSString *)detail tap:(void (^)(void))tap;
- (UITextField *)field:(NSString *)placeholder text:(NSString *)text;
// 2.1.127 (owner 10.12: «сделай норм окно, где ты всё сразу заполнить можешь и отправить, и везде так»): a form in one window
- (UITextView *)area:(NSString *)placeholder text:(NSString *)text height:(CGFloat)height;   // an outlined field of several lines
- (instancetype)view:(UIView *)view height:(CGFloat)height;                                 // any view, the panel's width
- (void)relayout;
- (instancetype)primary:(NSString *)title keepOpen:(BOOL)keep tap:(void (^)(void))tap;
- (instancetype)quiet:(NSString *)title tap:(void (^)(void))tap;
- (void)setError:(NSString *)error;   // under the field
@property (nonatomic, copy) void (^onClosed)(void);   // after it left, however it was closed
- (void)show;
- (void)focus;   // the field takes the keyboard (again)
- (void)close;
- (void)closeThen:(void (^)(void))after;
@end
