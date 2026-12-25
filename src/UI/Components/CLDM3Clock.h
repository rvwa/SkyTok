// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// CLDM3Clock — Material 3's time picker, 24 hours, by Google's own measures (time-pickers.md): a dialog in the middle of the
// screen with a dial, and behind its keyboard button the same time typed in two fields.
#pragma once
#import <UIKit/UIKit.h>

@interface CLDM3Clock : UIView
// done: after «ОК», once the dialog has gone. «Отмена» and a tap past the dialog leave everything as it was.
+ (void)showHour:(NSInteger)hour minute:(NSInteger)minute done:(void (^)(NSInteger hour, NSInteger minute))done;
@end
