// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// CLDPreviewArt — live pictures at the top of a menu group (2.1.30, the reference's settings art). Each one reads the
// switches it shows and moves to their new state when one of them changes, while the menu stays open.
#import <UIKit/UIKit.h>

// A phone with the feed as the mod makes it look: a landscape video whose black bars glow (video.ambient), the liked
// heart (like.accent), the author's date and region (feature.videoMeta), the description behind ⓘ (feature.descInfo),
// the bottom bar as a capsule (feature.m3TabBar).
@interface CLDPhoneArt : UIView
@property (nonatomic, strong) UIImage *avatar;   // the author's picture on the right rail
+ (instancetype)art;
@end

// The user's avatar, large: in the shape chosen (avatar.shape, turning with avatar.spin) and in their frame when they
// have one.
@interface CLDAvatarArt : UIView
@property (nonatomic, strong) UIImage *picture;
@property (nonatomic) BOOL framed;   // the «Ангельское свечение» frame around it
@property (nonatomic, copy) NSString *frameID;   // 2.1.62: any frame worn («rays», «catears», «tilkayo», «lace»…)
+ (instancetype)art;
@end
