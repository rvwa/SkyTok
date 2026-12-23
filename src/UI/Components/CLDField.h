// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import <UIKit/UIKit.h>

// A text field of the mod's own windows. 24.12 (crash 0FD78DD0: «UITargetedPreview requires that the view is in a window»,
// a UITextField, on the settings screen right after the file picker was cancelled): a window or a page was closed with a
// finger still on its field, and iOS 27 finished the touch on a field that was no longer anywhere. A field that leaves the
// screen lets go of its touches first.
@interface CLDField : UITextField
@end
