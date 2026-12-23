// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// «Входящие в Material 3» (inbox.m3, on by default; 2.1.57, owner: «добавь все функции интерфейса Material 3 из эталона, прям
// из исходников, например вкладка «Входящие»»). The reference's inbox, on TikTok's own rows (nothing is rebuilt, taps and
// swipes stay TikTok's):
//   • a chat row: the name 16.5 pt in the page's ink, the last message 14 pt muted, the time 12 pt muted, on the name's
//     line at the right edge (16 pt in);
//   • «Новый чат»: an extended floating button (56 pt, corners 16, the primary container) at the bottom right, over the tab
//     bar; a tap is a tap on TikTok's own «new chat» button.
// What a label is, is read from what it shows: the boldest is the name, a short time-like text is the time, the rest the
// message. Restyled only when the row's texts change (the reference's «only when something changed»).
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDSettings.h"
#import "CLDTheme.h"
#import "CLDLogger.h"
#import "CLDLoc.h"
#import "CLDGlyph.h"
#import "CLDHomeParts.h"
#import "CLDGlassPlate.h"
#import "CLDHostTheme.h"
#import <dlfcn.h>

static BOOL CLDInboxM3On(void) {
    id v = [CLDSettings.shared objectForKey:@"inbox.m3"];
    return !v || [v boolValue];
}
static const void *kSigKey = &kSigKey;
static const void *kRowOfKey = &kRowOfKey;   // on a row's label: the row, weakly

static BOOL CLDLooksLikeTime(NSString *t) {
    if (t.length == 0 || t.length > 12) return NO;
    static NSRegularExpression *re;
    if (!re) re = [NSRegularExpression regularExpressionWithPattern:@"^(\\d{1,2}[:.]\\d{2}|\\d{1,2}[./-]\\d{1,2}([./-]\\d{2,4})?|\\d+\\s?(мин|ч|д|дн|нед|н|м|г|s|m|h|d|w|y)\\.?|вчера|yesterday|сейчас|now|пн|вт|ср|чт|пт|сб|вс|mon|tue|wed|thu|fri|sat|sun)$"
                                                    options:NSRegularExpressionCaseInsensitive error:nil];
    return [re firstMatchInString:t options:0 range:NSMakeRange(0, t.length)] != nil;
}
static NSString *CLDTextOfLabel(UIView *v) {
    if ([v isKindOfClass:UILabel.class]) return ((UILabel *)v).text ?: ((UILabel *)v).attributedText.string;
    if ([v respondsToSelector:@selector(attributedText)]) { id a = [v valueForKey:@"attributedText"]; if ([a isKindOfClass:NSAttributedString.class]) return [a string]; }
    if ([v respondsToSelector:@selector(text)]) { id t = [v valueForKey:@"text"]; if ([t isKindOfClass:NSString.class]) return t; }
    return nil;
}

// 23.12 (owner, Saved 336507: «ник так обрезается теперь», his photo: «Workich♡» and «епендрык☆» cut through the last sign):
// TikTok measured the name's box for its own size. The bigger font was left to UILabel's «smaller to fit», which was held at
// 100 % whenever the app-wide font is enlarged, and is not used at all for a text the emoji font has made attributed. The
// size is now chosen for the box: as asked, or as much smaller as the whole name needs.
// 23.12 (owner: «ники часто дёргаются, везде»): a name in the holder's own font is measured and compared in that font. The
// row used to put the app's face on it and the nick code its own, in turns, at every layout.
UIFont *CLDNickFontWorn(UILabel *l, UIFont *theirs);   // CLDBadgeHook.x
static BOOL gRowDressing;
static const void *kPartKey = &kPartKey;   // on a row's label: 1 its name, 2 its time, 3 its message
static void CLDFontToBox(UILabel *l, CGFloat size, UIFontWeight weight) {
    UIFont *f = [UIFont systemFontOfSize:size weight:weight], *worn = CLDNickFontWorn(l, f);
    NSString *words = CLDTextOfLabel(l);
    CGFloat box = l.bounds.size.width;
    if (box > 20 && words.length && l.numberOfLines == 1) {
        CGFloat need = ceil([words sizeWithAttributes:@{ NSFontAttributeName: worn }].width);
        if (need > box) {   // a longer name still ends in «…»
            f = [UIFont systemFontOfSize:size * MAX(0.75, box / need) weight:weight];
            worn = CLDNickFontWorn(l, f);
        }
    }
    if (fabs(l.font.pointSize - worn.pointSize) > 0.1 || ![l.font.fontName isEqualToString:worn.fontName]) l.font = f;
}

static void CLDStyleChatRow(UIView *cell) {
    if (!CLDInboxM3On() || !cell.window || cell.bounds.size.height < 40) return;
    NSMutableArray<UILabel *> *labels = [NSMutableArray array];
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:cell];
    for (int n = 0; q.count && n < 160; n++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        if (v.hidden || v.alpha < 0.05) continue;
        if ([v isKindOfClass:UILabel.class]) { if (CLDTextOfLabel(v).length) [labels addObject:(UILabel *)v]; continue; }
        [q addObjectsFromArray:v.subviews];
    }
    if (labels.count < 2) return;
    NSString *(^signature)(void) = ^NSString *{
        NSMutableString *s = [NSMutableString string];
        for (UILabel *l in labels) [s appendFormat:@"%@|%@|%.1f|%.0f|", CLDTextOfLabel(l), l.font.fontName, l.font.pointSize, l.bounds.size.width];
        [s appendFormat:@"%.0f|%@", cell.bounds.size.width, CLDTheme.shared.textPrimary];
        return s;
    };
    if ([objc_getAssociatedObject(cell, kSigKey) isEqualToString:signature()]) return;
    UILabel *name = nil, *time = nil;
    CGFloat best = -1;
    for (UILabel *l in labels) {
        CGRect f = [l convertRect:l.bounds toView:cell];
        if (CGRectGetMinX(f) > cell.bounds.size.width * 0.6 && CLDLooksLikeTime(CLDTextOfLabel(l))) { time = l; continue; }
        CGFloat w = 0;
        id traits = [l.font.fontDescriptor objectForKey:UIFontDescriptorTraitsAttribute];
        if ([traits isKindOfClass:NSDictionary.class]) w = [traits[UIFontWeightTrait] doubleValue];
        CGFloat score = l.font.pointSize * 10 + w * 20 - CGRectGetMinY(f) * 0.05;
        if (score > best) { best = score; name = l; }
    }
    if (!name) return;
    CLDTheme *t = CLDTheme.shared;
    UIColor *muted = [t.textPrimary colorWithAlphaComponent:0.62];
    gRowDressing = YES;
    for (UILabel *l in labels) {
        if (!objc_getAssociatedObject(l, kRowOfKey)) {
            NSPointerArray *box = [NSPointerArray weakObjectsPointerArray];
            [box addPointer:(__bridge void *)cell];
            objc_setAssociatedObject(l, kRowOfKey, box, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        objc_setAssociatedObject(l, kPartKey, l == name ? @1 : l == time ? @2 : @3, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (l == name) {
            CLDFontToBox(l, 16.5, UIFontWeightSemibold);
        } else if (l == time) {
            if (fabs(l.font.pointSize - 12) > 0.1) l.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightRegular];
            l.textColor = muted;
        } else if (l.font.pointSize <= 16) {
            if (fabs(l.font.pointSize - 14) > 0.1) l.font = [UIFont systemFontOfSize:14 weight:UIFontWeightRegular];
            if (![l.textColor isEqual:t.accentBright]) l.textColor = muted;   // an unread line keeps TikTok's own colour
        }
    }
    gRowDressing = NO;
    // 24.12 (Saved 337125 «ники часто меняют размер», 337291): what the row looked like BEFORE it was dressed was kept, so
    // TikTok's own fonts coming back looked like «nothing changed» and every other refresh left the name in TikTok's size.
    // What is kept now is the dressed row.
    objc_setAssociatedObject(cell, kSigKey, signature(), OBJC_ASSOCIATION_COPY_NONATOMIC);
}

// 24.12: a name's font is changed as TikTok hands it over. TikTok then measures the name's box in the font it is drawn in;
// before, the box was made for TikTok's smaller font and the bigger one lost its end to «…» until the next refresh.
static UIFont *CLDNameFontFor(UILabel *l) {
    if (gRowDressing || !NSThread.isMainThread || [objc_getAssociatedObject(l, kPartKey) integerValue] != 1 || !CLDInboxM3On()) return nil;
    return [UIFont systemFontOfSize:16.5 weight:UIFontWeightSemibold];
}

// TikTok gives a row its own fonts again when a chat is refreshed, without laying the row out: the name stood in TikTok's
// size until something else moved the row. The row is laid out in the same pass now, so the change is never seen.
%hook UILabel
- (void)setAttributedText:(NSAttributedString *)text {
    UIFont *ours = text.length ? CLDNameFontFor(self) : nil;
    if (!ours) { %orig; return; }
    NSMutableAttributedString *m = [text mutableCopy];
    [text enumerateAttribute:NSFontAttributeName inRange:NSMakeRange(0, text.length) options:0 usingBlock:^(id f, NSRange r, __unused BOOL *stop) {
        if ([text attribute:NSAttachmentAttributeName atIndex:r.location effectiveRange:NULL]) return;
        if (![f isKindOfClass:UIFont.class] || ![[(UIFont *)f fontName] containsString:@"moji"]) [m addAttribute:NSFontAttributeName value:ours range:r];
    }];
    %orig(m);
}
- (void)setFont:(UIFont *)font {
    UIFont *ours = font ? CLDNameFontFor(self) : nil;
    %orig(ours ?: font);
    if (gRowDressing || !NSThread.isMainThread) return;
    NSPointerArray *box = objc_getAssociatedObject(self, kRowOfKey);
    UIView *cell = box.count ? (__bridge UIView *)[box pointerAtIndex:0] : nil;
    if (cell.window) [cell setNeedsLayout];
}
%end


#pragma mark - «Новый чат»

@interface CLDComposeFAB : UIButton
@property (nonatomic, weak) UIControl *target;   // TikTok's own button
@property (nonatomic, copy) NSString *look;      // the design and the colours it wears
@end
@implementation CLDComposeFAB
// 23.12 (owner, Saved 336996: «эта кнопка в ликвид глас должна тоже быть матовым-цветным стеклом, как в меню мода»)
- (void)wearGlass:(UIColor *)fill ink:(UIColor *)ink {
    CLDGlassCoatOf(self, 28, fill, 0.80);   // denser than a tile: chats pass under its words
    self.layer.cornerRadius = 28;
    [self wearInk:ink];
}
- (void)wearFill:(UIColor *)fill ink:(UIColor *)ink {
    for (UIView *v in self.subviews.copy) if ([v isKindOfClass:CLDGlassPlate.class]) [v removeFromSuperview];
    self.layer.cornerRadius = 16;
    self.backgroundColor = fill;
    self.layer.shadowColor = UIColor.blackColor.CGColor;
    self.layer.shadowOpacity = 0.18;
    self.layer.shadowRadius = 8;
    self.layer.shadowOffset = CGSizeMake(0, 3);
    [self wearInk:ink];
}
- (void)wearInk:(UIColor *)ink { [self setTitleColor:ink forState:UIControlStateNormal]; self.tintColor = ink; }
- (void)setHighlighted:(BOOL)h {
    [super setHighlighted:h];
    [UIView animateWithDuration:0.15 animations:^{ self.transform = h ? CGAffineTransformMakeScale(0.95, 0.95) : CGAffineTransformIdentity; }];
}
@end

static UIControl *CLDFindCompose(UIView *root) {
    NSArray *words = @[@"новое сообщение", @"новый чат", @"написать", @"создать чат", @"new message", @"new chat", @"compose", @"нове повідомлення", @"новае паведамленне"];
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:root];
    CGFloat top = root.window ? 160 : 0;
    for (int n = 0; q.count && n < 600; n++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        if (v.hidden || v.alpha < 0.05 || [v isKindOfClass:CLDComposeFAB.class]) continue;
        if ([v isKindOfClass:UIControl.class]) {
            NSString *a = [(v.accessibilityLabel ?: @"") lowercaseString], *i = [(v.accessibilityIdentifier ?: @"") lowercaseString];
            CGRect f = [v convertRect:v.bounds toView:nil];
            if (CGRectGetMinY(f) < top) for (NSString *w in words) if ([a containsString:w] || [i containsString:w]) return (UIControl *)v;
        }
        [q addObjectsFromArray:v.subviews];
    }
    return nil;
}

// 18.12 (owner, Saved 327487: «кнопка новый чат часто не ворк»): the tap went to TikTok's button as touch-up-inside only, and
// to the button found at the last layout. TikTok rebuilds its header (the button kept was gone) and some of its buttons
// listen for «primary action» instead. The button is looked up again at the tap and pressed the way it listens.
static void CLDPressNative(UIControl *c) {
    UIControlEvents ev = c.allControlEvents;
    NSString *how;
    if (ev & UIControlEventTouchUpInside) { [c sendActionsForControlEvents:UIControlEventTouchUpInside]; how = @"touch-up"; }
    else if (ev & UIControlEventPrimaryActionTriggered) { [c sendActionsForControlEvents:UIControlEventPrimaryActionTriggered]; how = @"primary action"; }
    else { how = [c accessibilityActivate] ? @"accessibility" : @"nothing listens"; }
    static int told;
    if (told++ < 3) CLDLog(@"inbox: «Новый чат» → %@ (%@)", NSStringFromClass(c.class), how);
}

// 22.12 (owner: «кнопка новый чат не всегда появляется»): the button was placed only when a chat row was laid out, and TikTok's
// own button was looked for by its spoken name. Rows laid out before the header, a return from a chat (no row is laid out
// then) or a name in another language left the page without it. TikTok's header (TTKInboxNavBarWidget) holds its own «new
// chat» and «new group» buttons: they are read from there, and the page asks again whenever it appears or is laid out.
static NSHashTable *gNavBars;   // TikTok's inbox headers, weakly
static UIControl *CLDHeaderButton(id bar, const char *name) {
    Ivar iv = class_getInstanceVariable(object_getClass(bar), name);
    // a Swift weak field: read by Swift's own loader, never as a plain pointer
    static void *(*load)(void *);
    static dispatch_once_t once;
    dispatch_once(&once, ^{ load = (void *(*)(void *))dlsym(RTLD_DEFAULT, "swift_unknownObjectWeakLoadStrong"); });
    if (!iv || !load) return nil;
    id b = CFBridgingRelease(load((uint8_t *)(__bridge void *)bar + ivar_getOffset(iv)));
    return [b isKindOfClass:UIControl.class] ? b : nil;
}
static UIControl *CLDNativeCompose(UIView *root) {
    UIControl *spare = nil;
    for (id bar in gNavBars.allObjects)
        for (int i = 0; i < 2; i++) {
            UIControl *b = CLDHeaderButton(bar, i ? "newGroupChatButton" : "newSingleChatButton");
            if (!b) continue;
            if (b.window && b.window == root.window) return b;
            if (!spare) spare = b;
        }
    return CLDFindCompose(root) ?: spare;
}

static const void *kFabKey = &kFabKey;
static void CLDPlaceFAB(UIViewController *vc, BOOL front) {
    UIView *root = vc.viewIfLoaded;
    CLDComposeFAB *fab = objc_getAssociatedObject(vc, kFabKey);
    if (!CLDInboxM3On() || ![CLDSettings.shared boolForKey:@"inbox.newChat"]) { fab.hidden = YES; return; }
    if (!root.window) return;   // the page is away: it takes its button with it
    UIControl *native = CLDNativeCompose(root);
    if (!native) {
        static int told;
        if (told++ < 3) CLDLog(@"inbox: «Новый чат» waits, TikTok's button is not there yet (%lu headers)", (unsigned long)gNavBars.count);
        fab.hidden = YES;
        return;
    }
    CLDTheme *t = CLDTheme.shared;
    if (!fab) {
        fab = [CLDComposeFAB buttonWithType:UIButtonTypeCustom];
        fab.layer.cornerCurve = kCACornerCurveContinuous;
        fab.titleLabel.font = [t bodyFontOfSize:14 weight:UIFontWeightSemibold];
        [fab setTitle:CLDL(@"Новый чат") forState:UIControlStateNormal];
        [fab setImage:[UIImage cld_glyph:@"pencil" box:24] forState:UIControlStateNormal];
        fab.imageEdgeInsets = UIEdgeInsetsMake(0, -6, 0, 6);   // 20 to the edges, 12 between the two
        fab.titleEdgeInsets = UIEdgeInsetsMake(0, 6, 0, -6);
        fab.contentEdgeInsets = UIEdgeInsetsMake(0, 26, 0, 26);
        fab.accessibilityLabel = CLDL(@"Новый чат");
        [fab addAction:[UIAction actionWithHandler:^(UIAction *a) {
            CLDComposeFAB *b = (CLDComposeFAB *)a.sender;
            [[UIImpactFeedbackGenerator new] impactOccurred];
            UIControl *now = (b.superview ? CLDNativeCompose(b.superview) : nil) ?: b.target;
            if (now) { b.target = now; CLDPressNative(now); }
            else CLDLog(@"inbox: «Новый чат», TikTok's button not found");
        }] forControlEvents:UIControlEventTouchUpInside];
        objc_setAssociatedObject(vc, kFabKey, fab, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    fab.target = native;
    BOOL glass = t.design == CLDDesignGlass, dark;
    UIColor *fill, *ink;
    if (glass) {
        dark = !CLDHostThemeLight();   // what is under it is TikTok's page
        fill = [CLDTheme glassPaint:CLDPaintFloat light:!dark];
        ink = [t inkOn:fill];
    } else {
        CGFloat lum = 0; [t.bg getWhite:&lum alpha:NULL];
        dark = lum < 0.5;
        UIColor *seed = CLDTheme.m3Seed;
        fill = [CLDTheme m3Tone:seed chroma:36 turn:0 tone:dark ? 30 : 90];
        ink = [CLDTheme m3Tone:seed chroma:dark ? 24 : 36 turn:0 tone:dark ? 90 : 10];
    }
    NSString *look = [NSString stringWithFormat:@"%d %d %@", glass, dark, fill];
    if (![fab.look isEqualToString:look]) {
        fab.look = look;
        if (glass) [fab wearGlass:fill ink:ink]; else [fab wearFill:fill ink:ink];
    }
    BOOL placed = fab.superview == root;
    if (!placed) [root addSubview:fab];
    if (fab.hidden) fab.hidden = NO;
    CGSize s = [fab sizeThatFits:CGSizeMake(300, 56)];
    CGFloat bottom = root.bounds.size.height - root.safeAreaInsets.bottom - 16;
    UITabBar *bar = vc.tabBarController.tabBar;
    if (bar && !bar.hidden && bar.window) bottom = MIN(bottom, [bar convertRect:bar.bounds toView:root].origin.y - 16);
    CGRect f = CGRectMake(root.bounds.size.width - 16 - ceil(s.width), bottom - 56, ceil(s.width), 56);
    // the press scales it: the frame is set through bounds and centre, which a transform leaves alone
    CGPoint c = CGPointMake(CGRectGetMidX(f), CGRectGetMidY(f));
    if (!CGSizeEqualToSize(fab.bounds.size, f.size)) fab.bounds = CGRectMake(0, 0, f.size.width, f.size.height);
    if (!CGPointEqualToPoint(fab.center, c)) fab.center = c;
    if (front && root.subviews.lastObject != fab) [root bringSubviewToFront:fab];
}
// The view the button lives in: the inbox page's outermost controller under the navigation / tab bar.
static UIViewController *CLDInboxHost(UIViewController *vc) {
    while (vc.parentViewController && ![vc.parentViewController isKindOfClass:UINavigationController.class] && ![vc.parentViewController isKindOfClass:UITabBarController.class]) vc = vc.parentViewController;
    return vc;
}
static __weak UIViewController *gInbox;
// One look per run loop, however many layouts asked for it.
static void CLDAskFAB(UIViewController *page, BOOL front) {
    if (page) gInbox = page;
    static BOOL asked, wantFront;
    wantFront |= front;
    if (asked) return;
    asked = YES;
    dispatch_async(dispatch_get_main_queue(), ^{
        BOOL up = wantFront;
        asked = NO; wantFront = NO;
        UIViewController *p = gInbox;
        if (p.viewIfLoaded.window) @try { CLDPlaceFAB(CLDInboxHost(p), up); } @catch (__unused NSException *e) {}
    });
}

// 2.1.65 (owner's photo: the «Общайтесь со знакомыми» card over the row of stories): with a bigger font (font.scalePct) the
// names under the stories need more room than the height TikTok gives the row, and the next card lies over them. A name
// that runs past its story's cell is made smaller, just enough to fit (marked as already scaled, so the font hook leaves it).
static void CLDFitStoryNames(UIView *root) {
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:root];
    CGFloat H = root.window.bounds.size.height;
    for (int n = 0; q.count && n < 2500; n++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        if (v.hidden) continue;
        if ([v isKindOfClass:UICollectionView.class]) {
            UICollectionView *cv = (UICollectionView *)v;
            CGRect r = [cv convertRect:cv.bounds toView:nil];
            BOOL row = cv.bounds.size.height >= 60 && cv.bounds.size.height <= 220 && cv.contentSize.width > cv.bounds.size.width + 1 && CGRectGetMinY(r) < H * 0.5;
            if (row) {
                for (UICollectionViewCell *cell in cv.visibleCells) {
                    NSMutableArray<UIView *> *lq = [NSMutableArray arrayWithObject:cell.contentView];
                    for (int m = 0; lq.count && m < 60; m++) {
                        UIView *x = lq.firstObject; [lq removeObjectAtIndex:0];
                        if ([x isKindOfClass:UILabel.class]) {
                            UILabel *l = (UILabel *)x;
                            CGRect lr = [l convertRect:l.bounds toView:cell];
                            CGFloat over = CGRectGetMaxY(lr) - cell.bounds.size.height;
                            if (over > 1 && l.font.pointSize > 9 && l.bounds.size.height > over + 4) {
                                CGFloat k = (l.bounds.size.height - over) / l.bounds.size.height;
                                CGFloat size = MAX(9, floor(l.font.pointSize * k * 100) / 100) + 0.003;
                                l.font = [l.font fontWithSize:size];
                                static int told;
                                if (told++ < 3) CLDLog(@"inbox: a story name ran %.0f pt past its cell, font %.1f", over, size);
                            }
                            continue;
                        }
                        [lq addObjectsFromArray:x.subviews];
                    }
                }
                continue;
            }
        }
        [q addObjectsFromArray:v.subviews];
    }
}
%hook AWEIMInboxChatCollectionViewCell
- (void)layoutSubviews {
    %orig;
    @try {
        CLDStyleChatRow((UIView *)self);
        static CFTimeInterval last;
        CFTimeInterval now = CACurrentMediaTime();
        if (now - last > 1.0) {
            last = now;
            UIResponder *r = (UIView *)self;
            while (r && ![r isKindOfClass:UIViewController.class]) r = r.nextResponder;
            UIViewController *vc = CLDInboxHost((UIViewController *)r);
            static Class page;
            if (!page) page = objc_getClass("TTKInboxWidgetViewController");
            if (!page) gInbox = (UIViewController *)r;   // an inbox of another build: the row's own page
            if (gInbox && CLDInboxHost(gInbox) == vc) CLDAskFAB(nil, YES);
            if (vc.view.window) CLDFitStoryNames(vc.view);
        }
    } @catch (__unused NSException *e) {}
}
%end

%group InboxPage
%hook TTKInboxWidgetViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    CLDAskFAB((UIViewController *)self, YES);
}
- (void)viewDidLayoutSubviews {
    %orig;
    CLDAskFAB((UIViewController *)self, NO);
}
%end
%end
%group InboxHeader
%hook TTKInboxNavBarWidget
- (void)widgetDidLoad {
    %orig;
    if (!gNavBars) gNavBars = [NSHashTable weakObjectsHashTable];
    [gNavBars addObject:self];
    CLDAskFAB(nil, NO);
}
- (void)pageDidLayoutSubviews {
    %orig;
    if (!gNavBars) gNavBars = [NSHashTable weakObjectsHashTable];
    if (![gNavBars containsObject:self]) [gNavBars addObject:self];
    CLDAskFAB(nil, NO);
}
- (void)pageDidAppear:(BOOL)animated {
    %orig;
    CLDAskFAB(nil, YES);
}
%end
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    if (objc_getClass("AWEIMInboxChatCollectionViewCell")) %init;
    if (objc_getClass("TTKInboxWidgetViewController")) %init(InboxPage);
    if (objc_getClass("TTKInboxNavBarWidget")) %init(InboxHeader);
}
