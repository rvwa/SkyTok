// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// CLDM3Pictures — the pictures at the head of the Material 3 pages by the owner's design package (23.12): one ground
// (blue from top to foot with four cookies on it) and what the page is about, drawn from the settings of now. Only Material 3.
#pragma once
#import <UIKit/UIKit.h>

typedef NS_ENUM(NSInteger, CLDM3Pic) {
    CLDM3PicWho,       // 1, 5: the avatar in its frame, the nick, @name
    CLDM3PicBadges,    // 8: the same smaller, for the nick with its badges
    CLDM3PicNick,      // 10: the nick alone, large
    CLDM3PicFont,      // 11: the avatar and the nick in the font worn
    CLDM3PicPhone,     // 15: the feed in a phone; it glows while Ambient is on
    CLDM3PicStreak,    // 18: a chat and what goes out by itself
    CLDM3PicNotices,   // 21: the notices that still come
    CLDM3PicChats,     // 33: two chats of the inbox
    CLDM3PicWave,      // 23: the diary as a sound wave
    CLDM3PicKonata,    // 24, 25: three konatas in the water; weightless ones float
    CLDM3PicScream,    // 26: one konata, larger (or the owner's own picture)
    CLDM3PicAlarm,     // the same for «Аварийка»: its card
    CLDM3PicKonataOne, // 27: the konata alone, the whole width
    CLDM3PicFall,      // 28: the particles chosen
    CLDM3PicThanks,    // 32
    CLDM3PicFile,      // 34: the settings file
};

@interface CLDM3Picture : UIView
+ (instancetype)of:(CLDM3Pic)kind;
@property (nonatomic, readonly) CGFloat height;      // the frame's
@property (nonatomic, strong) UIImage *avatar;
@property (nonatomic, copy) NSString *nick, *handle, *frameID;
@property (nonatomic, strong) UIView *title;         // the nick as everyone sees it, in place of the plain one (its bounds are its size)
@end

// Frame 14: the ages of the videos in the feed; the ones younger than `hours` are kept (0: all of them).
@interface CLDM3Ages : UIView
@property (nonatomic) NSInteger hours;
- (void)setHours:(NSInteger)hours animated:(BOOL)animated;
@end

// Frame 12: four kinds of videos as tiles; a lit one is kept out of the feed.
@interface CLDM3Kinds : UIView
- (instancetype)initWithKeys:(NSArray<NSString *> *)keys names:(NSArray<NSString *> *)names glyphs:(NSArray<NSString *> *)glyphs;
@property (nonatomic, copy) void (^onChange)(NSString *key, BOOL on);
- (CGFloat)height;
@end

// Frames 8, 9, 10: a page's button, a whole pill: the primary one or the quiet one.
UIControl *CLDM3Button(NSString *text, BOOL primary, void (^tap)(void));
