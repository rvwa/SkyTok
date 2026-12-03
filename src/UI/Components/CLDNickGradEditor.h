// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import <UIKit/UIKit.h>

// 2.1.54 (owner: «я могу делать градиент ника: из 3 цветов (или двух) и настроить скорость переливания»; «предпросмотр
// ника не работает»; «где настроить — штука, которая разворачивается по нажатию»): the editor opened under its row. A live
// preview of the nickname, two or three colour wells, ready colours and a hue strip for the chosen well, the flow speed.
@interface CLDNickGradEditor : UIView
- (instancetype)initWithNick:(NSString *)nick gradient:(NSDictionary *)g;   // g: {"c": ["#RRGGBB"…], "s": seconds}
@property (nonatomic, copy) void (^onSave)(NSDictionary *gradient);          // nil = reset to the badge's own
@end
