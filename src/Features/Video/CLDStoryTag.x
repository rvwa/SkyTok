// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// 2.1.129 (supporters' chat 10.12, photo: «#баг, какая-то серая фигня около ника»): in «Друзья» a story or photo post has
// TikTok's own label beside the author's name (TTKStory2FeedTagView: an icon and «Фото»/«История» on a grey plate). It
// takes the mod's accent now — a tonal capsule, its icon and words in the accent's light tone — so it reads as a label of
// the interface, not as a grey patch. The close-friends variant keeps TikTok's green.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDSettings.h"
#import "CLDTheme.h"

BOOL CLDModDisabled(void);

%hook TTKStory2FeedTagView
- (void)layoutSubviews {
    %orig;
    @try {
        UIView *v = (UIView *)self;
        if ([[v valueForKey:@"ttk_closeFriendsStyle"] boolValue]) return;
        CLDTheme *t = CLDTheme.shared;
        UIColor *ink = t.accentBright ?: UIColor.whiteColor;
        UIColor *fill = [ink colorWithAlphaComponent:0.24];
        if (![v.backgroundColor isEqual:fill]) v.backgroundColor = fill;
        CGFloat r = v.bounds.size.height / 2;
        if (fabs(v.layer.cornerRadius - r) > 0.5) { v.layer.cornerRadius = r; v.layer.cornerCurve = kCACornerCurveContinuous; }
        UILabel *l = [v valueForKey:@"textLabel"];
        UIImageView *i = [v valueForKey:@"iconImageView"];
        UIColor *fg = [UIColor colorWithWhite:1 alpha:0.96];
        if ([l isKindOfClass:UILabel.class] && ![l.textColor isEqual:fg]) l.textColor = fg;
        if ([i isKindOfClass:UIImageView.class] && ![i.tintColor isEqual:fg]) {
            i.image = [i.image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
            i.tintColor = fg;
        }
    } @catch (__unused NSException *e) {}
}
%end

%ctor {
    if (CLDModDisabled()) return;
    if (objc_getClass("TTKStory2FeedTagView")) %init;
}
