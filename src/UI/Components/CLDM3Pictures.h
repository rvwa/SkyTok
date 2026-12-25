// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// CLDM3Pictures — a setting shown as it will look, the first tile of the list that changes it (Material 3). It has no ground
// of its own: it lies on the list's (24.12, owner: «фон предпросмотров как раньше, минималистичный»).
#pragma once
#import <UIKit/UIKit.h>

typedef NS_ENUM(NSInteger, CLDM3Pic) {
    CLDM3PicWho,       // the avatar in its frame, the nick, @name
    CLDM3PicBadges,    // the same smaller, for the nick with its badges
    CLDM3PicNick,      // the nick alone, large
    CLDM3PicFont,      // the avatar and the nick in the font worn
    CLDM3PicStreak,    // a chat and what goes out by itself
    CLDM3PicKonata,    // three konatas in the water; weightless ones float
    CLDM3PicScream,    // one konata, larger (or the owner's own picture)
    CLDM3PicAlarm,     // the same for «Аварийка»: its card
    CLDM3PicKonataOne, // the konata alone
    CLDM3PicFall,      // the particles chosen
    CLDM3PicFeed,      // the feed as a strip of cards: what is hidden folds out of it
};

@interface CLDM3Picture : UIView
+ (instancetype)of:(CLDM3Pic)kind;
@property (nonatomic, readonly) CGFloat height;
@property (nonatomic, strong) UIImage *avatar;
@property (nonatomic, copy) NSString *nick, *handle, *frameID;
@property (nonatomic, strong) UIView *title;         // the nick as everyone sees it, in place of the plain one (its bounds are its size)
@end

// A page's button, a whole pill: the primary one or the quiet one.
UIControl *CLDM3Button(NSString *text, BOOL primary, void (^tap)(void));
