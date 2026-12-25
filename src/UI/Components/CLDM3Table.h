// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// CLDM3Table — the menu's long lists (people, one person, promo codes, TikTok's flags, the order of the capsules) in the
// Material 3 design: the page of the owner's package (frame 31) with rows that answer as Material 3 Expressive lists do.
// In the other designs a CLDM3List is a plain inset table and CLDM3Paged() returns it as it is.
#pragma once
#import <UIKit/UIKit.h>
#import "CLDTouch.h"

BOOL CLDM3TableOn(void);

// The round button of a page's head: 46 pt, 48 under the finger, corners to 12 while it is held.
@interface CLDM3Round : CLDReachButton
+ (instancetype)glyph:(NSString *)symbol label:(NSString *)label tap:(void (^)(void))tap;
- (void)setGlyph:(NSString *)symbol label:(NSString *)label;
- (void)setPicture:(UIImage *)picture label:(NSString *)label;   // fades over the one it had
@property (nonatomic) BOOL filled;     // the page's main action: the primary colour
@property (nonatomic) BOOL onCard;     // stands on a row's plate: one tone up from it
@property (nonatomic) CGFloat side;    // 40 unless told
@end

@interface CLDM3Search : UIView
@property (nonatomic, readonly) UITextField *field;
@property (nonatomic, copy) void (^onText)(NSString *text);
- (instancetype)initWithPlaceholder:(NSString *)placeholder;
@end

// Filter chips in one line that scrolls; items: @[key, title]. The chosen one carries a check.
@interface CLDM3Chips : UIView
@property (nonatomic, copy) void (^onPick)(NSString *key);
- (void)setItems:(NSArray<NSArray<NSString *> *> *)items chosen:(NSString *)key;
@end

// A row. textLabel, detailTextLabel, imageView, accessoryView and accessoryType are used as in any cell.
@interface CLDM3Cell : UITableViewCell
@property (nonatomic, copy) NSString *symbol;      // the picture on its block
@property (nonatomic) BOOL face;                   // imageView's picture is a person: 40 round
@property (nonatomic, copy) NSString *value;       // before the chevron, in the primary colour
@property (nonatomic, copy) NSArray<NSArray *> *chips;   // under the name in place of detailTextLabel: @[words, @(in the accent)]
@property (nonatomic) BOOL danger;
@property (nonatomic) BOOL strong;                 // the row that adds something: its name in the primary colour
@property (nonatomic) BOOL quiet;                  // only words: nothing found, loading
@property (nonatomic) BOOL picked;
- (void)setPicked:(BOOL)picked animated:(BOOL)animated;
- (void)first:(BOOL)first last:(BOOL)last;
- (BOOL)flip;                                      // a row with a switch: turns it as a finger would
@end

// The cell for a list in the current design: CLDM3Cell, or a system cell of this style with the theme's colours.
UITableViewCell *CLDListCell(UITableView *tv, UITableViewCellStyle style, NSString *reuse);
void CLDListSymbol(UITableViewCell *cell, NSString *symbol);
void CLDListDanger(UITableViewCell *cell);

@interface CLDM3List : UITableViewController
@property (nonatomic, readonly) BOOL m3;
// What the page shows around the rows; read when the page is made and at every -pageChanged.
- (NSString *)pageName;
- (NSString *)pageCaption;
- (NSArray<CLDM3Round *> *)pageButtons;            // on the right, the outermost last
- (UIView *)pageTop;                               // under the heading, its height is its frame's
- (UIView *)pageBar;                               // at the foot over the rows; nil — none
- (void)pageBack;                                  // the button on the left: back, or closes what was presented
- (NSString *)pageBackGlyph;
- (BOOL)pageLoudHeads;                             // the headings of the groups in capitals
- (void)pageChanged;
@end

// The list on its page (Material 3), or the list itself.
UIViewController *CLDM3Paged(CLDM3List *list);
BOOL CLDM3IsPage(UIViewController *vc);

// The bar at a page's foot while rows are being chosen: words over two buttons.
UIView *CLDM3PickBar(NSString *words, NSString *left, void (^onLeft)(void), NSString *right, void (^onRight)(void));

// Material 3 alone, NO otherwise (the caller then shows its own alert): a few words with a button; a field with a button.
BOOL CLDM3Say(NSString *title, NSString *text, NSString *button);
BOOL CLDM3Ask(NSString *title, NSString *text, NSString *placeholder, NSString *value, void (^dress)(UITextField *field),
              NSString *button, NSString *cancel, void (^done)(NSString *text));   // done(nil) — cancelled
