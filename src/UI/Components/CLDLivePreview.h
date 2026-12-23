// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// CLDLivePreview — 2.1.132 (owner 11.12, the designer's screens «… • Предпросмотр»): the live picture at the top of a menu
// section. It reads the switches it shows and moves to their new state while the menu is open; the tab bar, the feed,
// the reposts and the notifications also move by themselves.
#import <UIKit/UIKit.h>

typedef NS_ENUM(NSInteger, CLDLivePreviewKind) {
    CLDLivePreviewLook,      // Оформление: the bar in the design chosen (design.style, feature.m3TabBar)
    CLDLivePreviewFeed,      // Лента и видео: a phone and three chips (feature.downloads, video.ambient, feature.hideAds)
    CLDLivePreviewProfile,   // Профиль: TikTok's header or the new one (feature.m3Profile, profile.avatarSide); still until switched
    CLDLivePreviewReposts,   // Профиль → Репосты: reposts going away, always (reposts.allAtOnce)
    CLDLivePreviewChats,     // Чаты: the four kinds of «Активность», struck when hidden (notices.hide*)
    CLDLivePreviewPrivacy,   // Приватность: what the ghost keeps from others (feature.ghost, ghost.*)
    CLDLivePreviewFun,       // 15.12 Смифняфки: a little screen that floats, lags, gets snow and a konata (fun.*, particles.kind)
    CLDLivePreviewStreak,    // 15.12 Огонёк: a chat whose flame is kept by a message going out by itself (feature.streak)
    CLDLivePreviewExport,    // 15.12 Экспорт и импорт: the settings file, line by line
};

@interface CLDLivePreview : UIView
@property (nonatomic, strong) UIImage *avatar;   // the owner's picture, as the other previews use
@property (nonatomic, copy) NSString *nick, *handle;   // 23.12: Material 3 shows the account's own
+ (instancetype)previewOf:(CLDLivePreviewKind)kind;
+ (CGFloat)heightOf:(CLDLivePreviewKind)kind;
@end
