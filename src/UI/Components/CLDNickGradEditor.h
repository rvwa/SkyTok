// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import <UIKit/UIKit.h>

// 2.1.54 (owner: «я могу делать градиент ника: из 3 цветов (или двух) и настроить скорость переливания»; «предпросмотр
// ника не работает»; «где настроить — штука, которая разворачивается по нажатию»): the editor opened under its row. A live
// preview of the nickname, two or three colour wells, ready colours and a hue strip for the chosen well, the flow speed.
@interface CLDNickGradEditor : UIView
- (instancetype)initWithNick:(NSString *)nick gradient:(NSDictionary *)g;   // g: {"c": ["#RRGGBB"…], "s": seconds}
@property (nonatomic, copy) void (^onSave)(NSDictionary *gradient);          // nil = reset to the badge's own
@property (nonatomic, copy) void (^onCancel)(void);                          // 23.12, Material 3: the page's «Отмена»
- (void)say:(NSString *)text;                                                // the line above the buttons: how the saving goes
@property (nonatomic, copy) NSString *fontID;   // 22.12: the nick font worn — the preview shows the name in it, as everyone sees it
@end
