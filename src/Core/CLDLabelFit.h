// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// A label's «make the text smaller so it fits», switched without touching its text.
// TikTok's TUXLabel overrides -setAdjustsFontSizeToFitWidth: and ends it with [self setText:self.tuxText]
// (MusicallyCore 48.2, 0x1fa98d58); -setAttributedText: leaves tuxText nil (0x205e98f4), and TikTok sets nicknames as
// attributed text. So a plain `label.adjustsFontSizeToFitWidth = YES` on such a label wiped the nickname, and the name row
// then remembered a width of 0 for it. UILabel's own implementation only stores the flag and redraws.
#pragma once
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

static inline void CLDLabelFit(UILabel *l, BOOL on, CGFloat minScale) {
    static void (*setFit)(id, SEL, BOOL);
    static void (*setScale)(id, SEL, CGFloat);
    if (!setFit) {
        setScale = (void (*)(id, SEL, CGFloat))class_getMethodImplementation(UILabel.class, @selector(setMinimumScaleFactor:));
        setFit = (void (*)(id, SEL, BOOL))class_getMethodImplementation(UILabel.class, @selector(setAdjustsFontSizeToFitWidth:));
    }
    if (l.minimumScaleFactor != minScale) setScale(l, @selector(setMinimumScaleFactor:), minScale);
    if (l.adjustsFontSizeToFitWidth != on) setFit(l, @selector(setAdjustsFontSizeToFitWidth:), on);
}
