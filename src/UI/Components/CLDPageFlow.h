// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// CLDPageFlow — a menu page built again keeps its rows in sight (25.12, owner: «добавь всему в меню мода анимации в стиле md3
// expressive»). A setting that has come grows in, one that has gone shrinks away, the rest slide to their new places on
// Material's default spatial spring. All on the layers: nothing waits for it and the rows take touches at once.
#pragma once
#import <UIKit/UIKit.h>

@interface CLDPageFlow : NSObject
+ (instancetype)of:(UIStackView *)stack;   // what stands on the page now, asked before it is built again
// The page has been built and laid out. NO: nothing has moved, or this is another page altogether, and nothing was animated.
- (BOOL)run;
// A page that has just come from the side: the lower a row stands on the screen, the further behind it is, all of them at once.
+ (void)trail:(UIStackView *)stack by:(CGFloat)side;
@end
