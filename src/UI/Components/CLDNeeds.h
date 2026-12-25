// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// CLDNeeds — the settings of a function stand back while its switch is off (25.12, owner: «если функция вырублена, то более
// тёмной становятся её настройки»). Everything tied to one switch goes by one number, so the rows darken and come back
// together, and a page built again in the middle of it goes on from there.
#pragma once
#import <UIKit/UIKit.h>

extern const CGFloat CLDOffInk;   // how much of a thing is left while its function is off

@interface CLDNeeds : NSObject
// `key`: a switch's key, or «key>0» for a choice whose first answer is «off». `on` (may be nil) answers in place of the
// setting where nothing stored means «on». `step` gets 0 (on) … 1 (off), at once and on every change.
+ (void)tie:(UIView *)owner to:(NSString *)key when:(BOOL (^)(void))on step:(void (^)(CGFloat off))step;
@end

// A view that is not a row: it only pales.
void CLDStandBack(UIView *v, NSString *key);
