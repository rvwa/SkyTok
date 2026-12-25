// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// «Liquid Glass» design → TikTok's glass sheets + a full-screen feed under SkyTok's glass capsule (0.105; first 0.102, owner's video «ливкид глас.mp4»: the floating glass
// tab bar of iOS 26 with every tab titled, the video running UNDER it with no black strip, the selected tab a lens
// that can be held and dragged; «и так со всеми панелями»).
//
// TikTok 47.7 already ships all of that, behind its server experiments (TikTokTabBarBasic, TTKTabBarLiquidGlassConfig.swift):
//   • the tab bar: experiment «ttk_tabbar_liquid_glass_config» — a dictionary whose keys switch the glass bar on
//     («ttk_tabbar_liquid_glass_enabled»), allow it with the regular (non-full-screen) layout, keep the titles under
//     the icons, scale it on scroll, and list the tabs that keep a FULL black bar under the glass
//     («ttk_tabbar_liquid_glass_full_bar_background_tabs» — the black strip the owner wants gone);
//   • sheets, menus, popovers, dialogs, toasts, modals: TUXExperiments' cached switches (_isLiquidGlass…Enabled).
// The environment checks stay TikTok's (iOS 26+, a full-screen window, not a fold): on an older iOS nothing changes.
//
// With the «Liquid Glass» design chosen in SkyTok, this module answers those experiments as «on» (TikTok's Swift reads
// them through +[BDABTestManager getExperimentValueForKey:withExposure:], as for the comment reposts), forces the
// cached TUX switches, and never lets a tab keep the full bar background. SkyTok's own capsule steps aside while
// TikTok's glass bar is up (CLDM3Hook asks CLDTikTokGlassBarUp) — two bars on top of each other never show.
// 22.12: switching the design applies at once (the sheets' cached answers are rewritten, see the %ctor).
//
// VERIFY ON DEVICE: that the experiment answers reach TikTok's Swift config (log «glass ab: …»), the drag of the lens
// (UIKit's own on the glass bar), the video under the bar.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDSettings.h"
#import "CLDLogger.h"

static BOOL gGlass = NO;   // design «Liquid Glass» at launch, on iOS 26+

BOOL CLDTikTokGlassOn(void) { return gGlass; }

// 0.105 (owner: «стекло не прозрачное, вкладку нельзя зажать и перетащить, видео должно быть на весь экран, таббар без
// чёрной подложки»): TikTok's own glass tab bar is NOT forced any more — what came up was TikTok's chrome (no drag,
// not see-through), or nothing at all. The bar is always SkyTok's capsule (CLDM3Hook: clear glass, a lens held and
// dragged across the tabs). TikTok's glass sheets / menus / toasts stay (TUXGlass below).
BOOL CLDTikTokGlassBarUp(UIView *bar) { (void)bar; return NO; }

// The feed under the bar. TikTok lays its home feed out ABOVE the tab bar (owner's dump: the list 769 pt in an 852 pt
// screen — the black strip under the bar is simply the empty space below the list, the bar's own background is already
// transparent). With «Liquid Glass» the list reaches the bottom of the screen and each page is that tall, so the video
// runs under the glass; the caption / buttons are lifted above the capsule by CLDM3Hook (M3Lift), as in the Friends tab.
static BOOL gGlassFeed = NO;
static CGFloat gFeedGap = 0;   // how much taller the pages got (the band the bar stood on)
BOOL CLDFullFeedOn(void) { return gGlassFeed; }
CGFloat CLDFullFeedGap(void) { return gGlassFeed ? gFeedGap : 0; }
static BOOL CLDGlassGap(CGFloat gap) { return gap >= 40 && gap <= 130; }

@interface AWENewFeedTableView : UITableView
@end

// 24.12 (bug report 23.12: «when playing lives on the fy the name and every information shows under the bar»): a LIVE card in the
// feed is another page than a video's and was never lifted: its column (chips, name, words) stood 12 pt over the page's foot,
// which runs under the capsule now. The card asks its own -bottomOffset how high that column stands; the band the bar
// stands on is added there, only for a card in the lengthened feed.
@interface TTKLivePreviewPageContainerView : UIView
- (CGFloat)bottomOffset;
- (void)refreshStackViewBottomOffsetForResize;
@end
static BOOL CLDCardUnderBar(UIView *v) {
    static Class feed;
    if (!gGlassFeed) return NO;
    if (!feed) feed = objc_getClass("AWENewFeedTableView");
    for (UIView *s = v.superview; s && feed; s = s.superview) if ([s isKindOfClass:feed]) return CLDGlassGap(gFeedGap);
    return NO;
}

// 24.12 (support chat on 2.4: «в обнове видео почему то вверх смещаются и связано это скорее с новым таббаром»): the pages change
// their height while the feed is open (the bar is 83, then 64; the design is switched), the rows follow, and the list stays
// where it was: every page already passed leaves the video that much too high. TikTok puts the list back on its page only on
// an iPad. Here it is done on every phone: the page that stood on the screen stands on it again.
static const void *kPageHKey = &kPageHKey;       // on the list: the height its pages were last laid out by
static const void *kAskedKey = &kAskedKey;       // on the list: the frame TikTok gave it
static void CLDBackToPage(UITableView *tv, NSInteger page, int tries) {
    __weak UITableView *w = tv;
    dispatch_async(dispatch_get_main_queue(), ^{
        UITableView *t = w;
        if (!t.window || t.isTracking || t.isDragging || t.isDecelerating) return;
        if (t.numberOfSections < 1 || page >= [t numberOfRowsInSection:0]) return;
        CGRect row = [t rectForRowAtIndexPath:[NSIndexPath indexPathForRow:page inSection:0]];
        CGFloat H = t.bounds.size.height, off = row.origin.y - t.contentOffset.y;
        if (fabs(row.size.height - H) > 1) {   // the rows still have the old height
            if (tries > 0) { [t setNeedsLayout]; CLDBackToPage(t, page, tries - 1); }
            return;
        }
        if (fabs(off) < 0.5 || fabs(off) > H) return;
        static int told;
        if (told++ < 6) CLDLog(@"feed: pages are %.0f high now, page %ld was %.0f pt off, put back", H, (long)page, off);
        [t setContentOffset:CGPointMake(t.contentOffset.x, row.origin.y) animated:NO];
    });
}
%group FeedPages
%hook AWENewFeedTableView
- (void)layoutSubviews {
    UITableView *tv = (UITableView *)self;
    CGFloat H = tv.bounds.size.height, was = [objc_getAssociatedObject(tv, kPageHKey) doubleValue];
    NSInteger page = -1;
    if (H > 300 && was > 300 && fabs(H - was) > 0.5 && fabs(H - was) <= 130) page = lround(tv.contentOffset.y / was);
    %orig;
    if (H > 300 && fabs(H - was) > 0.5) objc_setAssociatedObject(tv, kPageHKey, @(H), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (page < 0) return;
    if (tv.rowHeight > 300 && fabs(tv.rowHeight - H) > 0.5) tv.rowHeight = H;
    CLDBackToPage(tv, page, 3);
}
%end
%end

%group GlassFeed
%hook TTKLivePreviewPageContainerView
- (CGFloat)bottomOffset {
    CGFloat o = %orig;
    return CLDCardUnderBar((UIView *)self) ? o + gFeedGap : o;
}
- (void)didMoveToWindow {
    %orig;
    // the column is placed while the card is not in the feed yet
    if (((UIView *)self).window && CLDCardUnderBar((UIView *)self) && [self respondsToSelector:@selector(refreshStackViewBottomOffsetForResize)])
        [self refreshStackViewBottomOffsetForResize];
}
%end
%hook AWENewFeedTableView
- (void)setFrame:(CGRect)f {
    objc_setAssociatedObject(self, kAskedKey, [NSValue valueWithCGRect:f], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (!gGlassFeed) { %orig(f); return; }
    UIView *sup = ((UIView *)self).superview;
    if (sup && f.origin.y <= 2 && f.size.height > 300 && fabs(f.size.width - sup.bounds.size.width) < 2) {
        CGFloat gap = sup.bounds.size.height - CGRectGetMaxY(f);
        if (CLDGlassGap(gap)) { gFeedGap = gap; f.size.height = sup.bounds.size.height - f.origin.y; }
    }
    CGFloat oldRow = ((UITableView *)self).rowHeight;
    %orig(f);
    UITableView *tv = (UITableView *)self;
    // Pages as tall as the list (TikTok sets the row height to the old, shorter list).
    if (oldRow > 300 && fabs(oldRow - tv.bounds.size.height) > 0.5 && CLDGlassGap(tv.bounds.size.height - oldRow)) tv.rowHeight = tv.bounds.size.height;
}
- (void)didMoveToSuperview {
    %orig;
    UIView *v = (UIView *)self;
    if (gGlassFeed && v.superview) [v setFrame:v.frame];
}
- (void)setRowHeight:(CGFloat)h {
    if (!gGlassFeed) { %orig(h); return; }
    UITableView *tv = (UITableView *)self;
    CGFloat H = tv.bounds.size.height, old = tv.rowHeight;
    if (h > 300 && H > h && CLDGlassGap(H - h)) h = H;
    if (fabs(h - old) < 0.5) { %orig(h); return; }
    // The page on screen stays the page on screen.
    NSInteger page = old > 1 ? lround(tv.contentOffset.y / old) : 0;
    %orig(h);
    if (old > 300 && page >= 0) [tv setContentOffset:CGPointMake(tv.contentOffset.x, page * h) animated:NO];
}
%end
// A video that does not fill the page (landscape, square) stays centred in the part of the page above the capsule: its
// player is as tall as the page was before, from the top.
BOOL CLDFillsTall(CGSize video);   // CLDFillHook.x
%hook TTKFeedInteractionPlayerContainerElement
- (NSInteger)p_effectivePlayerScalingMode {
    NSInteger mode = %orig;
    if (!gGlassFeed) return mode;
    @try {
        UIView *pc = [(id)self valueForKey:@"playerContainerView"];
        UIView *sup = pc.superview;
        CGFloat gap = gFeedGap;
        if (![pc isKindOfClass:UIView.class] || !sup || gap < 40) return mode;
        id v = [(id)self valueForKey:@"videoSize"];
        CGSize s = [v isKindOfClass:NSValue.class] ? [v CGSizeValue] : CGSizeZero;
        CGFloat H = sup.bounds.size.height, tall = s.width > 1 ? pc.frame.size.width * s.height / s.width : 0;
        // TikTok letterboxes it. 24.12: a tall one, too, when it is not made to fill the page (CLDFillHook.x) and has room above the
        // capsule at its full width: it stands where TikTok has it.
        BOOL wide = s.width > 1 && (s.height / s.width < 1.6 || (mode == 1 && !CLDFillsTall(s) && tall <= H - gap + 1));
        CGRect want = wide ? CGRectMake(pc.frame.origin.x, 0, pc.frame.size.width, H - gap) : CGRectMake(pc.frame.origin.x, 0, pc.frame.size.width, H);
        if (H > 300 && fabs(pc.frame.size.height - want.size.height) > 0.5 && fabs(pc.frame.origin.y) < 1) pc.frame = want;
    } @catch (__unused NSException *e) {}
    return mode;
}
%end

%hook AWENewFeedTableViewController
- (double)cellHeight {
    double h = %orig;
    if (!gGlassFeed) return h;
    @try {
        UITableView *tv = [(id)self valueForKey:@"tableView"];
        CGFloat H = [tv isKindOfClass:UITableView.class] ? tv.bounds.size.height : 0;
        if (h > 300 && H > h && CLDGlassGap(H - h)) return H;
    } @catch (__unused NSException *e) {}
    return h;
}
%end
%end   // GlassFeed

// Sheets, menus, popovers, dialogs, toasts, modals, in-app pushes: TUXExperiments caches each answer in a stored
// Bool? (nil = not asked yet). Written «true» once the shared object exists; its getters say YES too.
%group TUXGlass
%hook _TtC12TUXSwiftBase14TUXExperiments
// 16.12 (owner, Saved 326206/326207: «Ваши вероятные знакомые» and «2x» on a white plate over the video): TikTok's glass
// buttons, toasts and floating notices come out as opaque white capsules on the feed, so they keep TikTok's own look;
// sheets, menus, popovers, dialogs and modals stay glass.
// 22.12 (owner: «смены дизайн-системы не должны просить перезагрузки»): the answer follows the design chosen now
- (BOOL)isLiquidGlassMenuEnabled { return gGlass ? YES : %orig; }
- (BOOL)isLiquidGlassIntroPanelEnabled { return gGlass ? YES : %orig; }
- (BOOL)isLiquidGlassModalEnabled { return gGlass ? YES : %orig; }
- (BOOL)isLiquidGlassPopoverEnabled { return gGlass ? YES : %orig; }
- (BOOL)isLiquidGlassSheetEnabled { return gGlass ? YES : %orig; }
- (BOOL)isLiquidGlassDialogEnabled { return gGlass ? YES : %orig; }
%end
%end

// The cached Bool? of each switch: 1 forces glass, 2 («not asked yet») lets TikTok ask its own experiment again.
static void CLDForceTUXSwitches(void);
static uint8_t gTUXValue = 1;
static void CLDForceTUXSwitches(void) {
    Class c = objc_getClass("_TtC12TUXSwiftBase14TUXExperiments");
    SEL sh = sel_registerName("shared");
    if (!c || ![c respondsToSelector:sh]) return;
    id ex = nil;
    @try { ex = ((id (*)(id, SEL))objc_msgSend)(c, sh); } @catch (__unused NSException *e) {}
    if (!ex) return;
    unsigned n = 0;
    Ivar *ivars = class_copyIvarList(c, &n);
    int set = 0;
    for (unsigned i = 0; i < n; i++) {
        const char *name = ivar_getName(ivars[i]);
        // Bool? is one byte: 0 false, 1 true, 2 nil (not asked yet).
        if (name && strncmp(name, "_isLiquidGlass", 14) == 0 && !strstr(name, "Button") && !strstr(name, "Toast")
            && !strstr(name, "FloatingNotice") && !strstr(name, "InAppPush")) {
            *((uint8_t *)(__bridge void *)ex + ivar_getOffset(ivars[i])) = gTUXValue;
            set++;
        }
    }
    free(ivars);
    CLDLog(@"glass: %d TUX glass switches on", set);
}

BOOL CLDModDisabled(void);
// 2.1.101 (owner's photo 318056, «странный эффект»): TikTok blurs the foot of a video into the strip its bar stood on (a
// progressive blur the height of that bar). With the page running under the capsule that strip is the video itself, and
// the blur showed as a hazy band across it. Under the full-screen feed TikTok is not given that blur.
static id cld_noBlurView(__unused id self, __unused SEL _cmd) { return nil; }
static void cld_noBlurStep(__unused id self, __unused SEL _cmd) {}
static void CLDNoBottomBlur(BOOL off) {
    static IMP own[3];   // TikTok's own, for a design where the bar keeps its strip
    Class a = objc_getClass("AWEFeedInteractionElementScreenAdaptor");
    struct { Class cls; BOOL meta; const char *sel; IMP imp; } spots[] = {
        { a, YES, "bottomProgressiveBlurViewWithPlayer:model:normalizedSampleRect:blurViewFrame:overlapHeight:", (IMP)cld_noBlurView },
        { a, YES, "prepareBottomProgressiveBlurCapabilityWithPlayer:model:", (IMP)cld_noBlurStep },
        { objc_getClass("TTKPlayerPreloadManager"), NO, "attachBottomProgressiveBlurIfNeeded", (IMP)cld_noBlurStep },
    };
    int n = 0;
    for (size_t i = 0; i < sizeof spots / sizeof *spots; i++) {
        if (!spots[i].cls) continue;
        Method m = spots[i].meta ? class_getClassMethod(spots[i].cls, sel_registerName(spots[i].sel)) : class_getInstanceMethod(spots[i].cls, sel_registerName(spots[i].sel));
        if (!m) continue;
        if (off && !own[i]) own[i] = method_setImplementation(m, spots[i].imp);
        else if (!off && own[i]) { method_setImplementation(m, own[i]); own[i] = NULL; }
        else continue;
        n++;
    }
    if (n) CLDLog(@"glass: TikTok's bottom blur %@ (%d of 3)", off ? @"off" : @"on again", n);
}

static BOOL CLDWantsLongFeed(void) {
    id fs = [CLDSettings.shared objectForKey:@"feed.fullScreen"];
    // 22.12 (owner's video of the reference's Material 3 bar: the video ends on the bar's top, the bar keeps its ground): with the
    // Material 3 navigation bar (Material design, «tabbar.m3Capsule» off) the feed stays above the bar as TikTok lays it out.
    BOOL flatBar = [CLDSettings.shared integerForKey:@"design.style"] == 0 && ![CLDSettings.shared boolForKey:@"tabbar.m3Capsule"];
    return (!fs || [fs boolValue]) && [CLDSettings.shared boolForKey:@"feature.m3TabBar"] && !flatBar;
}
// 24.12: the feed's length was settled once at the start, so after a switch between Liquid Glass and Material 3 it kept the old
// design's: under the flat panel, or a black strip under the capsule. Now it follows the design at once.
static void CLDFeedLengthChanged(void) {
    BOOL want = CLDWantsLongFeed();
    if (want == gGlassFeed) return;
    gGlassFeed = want;
    CLDNoBottomBlur(want);
    CLDLog(@"glass: the feed now %@", want ? @"runs under the capsule" : @"ends on the bar");
    Class feed = objc_getClass("AWENewFeedTableView");
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
        if (![sc isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *win in ((UIWindowScene *)sc).windows) {
            NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:win];
            for (NSUInteger n = 0; n < q.count && n < 3000; n++) {
                UIView *v = q[n];
                if (![v isKindOfClass:feed]) { [q addObjectsFromArray:v.subviews]; continue; }
                NSValue *asked = objc_getAssociatedObject(v, kAskedKey);
                CGRect f = asked ? asked.CGRectValue : v.frame;
                if (!want && !asked) f.size.height -= gFeedGap;
                [v setFrame:f];
                [v setNeedsLayout];
            }
        }
    }
}

%ctor {
    if (CLDModDisabled()) return;   // 2.1.1 version gate: a revoked version installs nothing
    NSInteger design = [CLDSettings.shared integerForKey:@"design.style"];
    BOOL ios26 = [NSProcessInfo.processInfo isOperatingSystemAtLeastVersion:(NSOperatingSystemVersion){26, 0, 0}];
    // The full-screen feed goes with the glass capsule (the lift that keeps the caption above it lives there).
    // 2.0 (owner's photo: «видео просто спускается вниз, и описание тоже — убери это»): TikTok centres a landscape
    // video in the taller page and keeps its caption at the page's bottom, under the capsule. The full-screen feed is
    // off; the code stays for a later, proper version.
    // 2.1.84 (owner: «у эталона нет подложки под таббаром нигде, ни в профиле, ни в рекомендациях… всё делай»): the full-screen
    // feed is back, with any design of the capsule. What made it go in 2.0 is handled now: the caption and the buttons are
    // lifted above the capsule on every page (M3Lift), and a letterboxed (landscape) video stays centred in the part above
    // the capsule (TTKFeedInteractionPlayerContainerElement below). «feed.fullScreen» switches it off.
    gGlassFeed = CLDWantsLongFeed();
    if (objc_getClass("AWENewFeedTableView")) %init(FeedPages);
    %init(GlassFeed);
    if (gGlassFeed) { CLDLog(@"glass: full-screen feed under the capsule"); CLDNoBottomBlur(YES); }
    [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) { CLDFeedLengthChanged(); }];
    gGlass = design == 1 && ios26;
    if (!ios26) return;
    // 22.12 (owner: «эти функции не должны просить перезагрузки»): the hooks are always in on iOS 26 and follow the design
    // chosen now; a switch of the design rewrites TikTok's cached answers, so the next sheet or menu already has it.
    if (objc_getClass("_TtC12TUXSwiftBase14TUXExperiments")) %init(TUXGlass);
    if (gGlass) { CLDLog(@"glass: TikTok's glass sheets and menus"); dispatch_async(dispatch_get_main_queue(), ^{ CLDForceTUXSwitches(); }); }
    [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) {
        BOOL now = [CLDSettings.shared integerForKey:@"design.style"] == 1;
        if (now == gGlass) return;
        gGlass = now;
        gTUXValue = now ? 1 : 2;
        CLDForceTUXSwitches();
        CLDLog(@"glass: TikTok's sheets and menus %@ without a restart", now ? @"glass" : @"back to TikTok's own");
    }];
}
