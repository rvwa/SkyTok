// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// CLDMenuTurn — how the mod's menu comes over TikTok and goes back.
#pragma once
#import <UIKit/UIKit.h>

@interface CLDMenuTurn : NSObject <UIViewControllerTransitioningDelegate>
// Before `menu` is presented (animated). `source` — the row that was tapped, nil when the menu was called by a gesture.
+ (void)on:(UIViewController *)menu from:(UIView *)source;
// The menu grows out of a row: it comes whole, its cards have no entrance of their own.
+ (BOOL)growsOutOfRow:(UIViewController *)menu;
@end

CGFloat CLDScreenCornerRadius(void);
