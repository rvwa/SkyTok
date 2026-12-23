// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// The play / pause sign as one shape: the triangle opens into two bars and closes again (23.12, owner: «при включении,
// выключении трека в профиле у кнопки должна быть мд3 анимация, плавная, а не резкая»).
#pragma once
#import <UIKit/UIKit.h>

@interface CLDPlayMorph : UIView
@property (nonatomic, strong) UIColor *color;
@property (nonatomic, readonly) BOOL playing;
- (void)setPlaying:(BOOL)playing animated:(BOOL)animated;
@end

// In CLDProfileMusic.m. 22.12 (Saved 335952, the reference's TuneParts.Spinner): M3's loading indicator — seven soft shapes, each turning into the
// next in 0.65 s with a little give and 50° of turn, filled in one colour
@interface CLDShapeSpinner : UIView
@property (nonatomic, strong) UIColor *color;
@end
