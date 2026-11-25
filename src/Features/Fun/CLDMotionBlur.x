// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// «Моушен блюр» (fun.motionBlur), Развлечения, owner 0.38. 0.97 (owner: «настроить как на видео; убрать
// интенсивность, только переключатель»): one tuned look — the trail grows with speed from a slow scroll on
// (soft at a normal flick, a long continuous smear at a fast one, ~1/40 s shutter), more mirrors at fixed,
// evenly spread positions (0.98: no per-frame jitter — it flickered); long vertical lists (Inbox …) blur too, the header and
// the bottom bar (siblings above the list) stay sharp.
//
// A real shutter blur, not a filter guess: while a big scroll view (the feed pager, profile
// grid, lists) moves, a few live mirrors of it — _UIPortalView, drawn by the render server from
// the scroll view itself every frame, video included, no snapshots — are laid over it. Each one
// is shifted back along the motion by a share of the shutter's travel (speed × exposure) and is
// fainter the older it is, so the eye sums them like a camera's open shutter: moving content
// smears along its own path, still content stays sharp, and it fades in and out with speed.
//
// Cheap when idle: nothing exists until a scroll view moves fast; the display link runs only
// while a veil is up. Off in Low Power Mode; fewer mirrors on older devices.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDSettings.h"
#import "CLDLogger.h"

static BOOL gOn = NO;
static Class gPortalCls;

static void CLDReadBlurSettings(void) {
    gOn = [CLDSettings.shared boolForKey:@"fun.motionBlur"];
}

// 2.1.8 (owner: «моушен блюр очень сильно лагает… не должен менять цвета… в чате очень странно всё», video 2 = the look):
// 14 full-screen mirrors of a playing video were 14 extra renders of it every frame (the lag), and the Gaussian filter
// over them with their alphas shifted the colours. Now: 6 mirrors, equal-weight average only (colours of still areas
// stay exactly as they are), no filter, one veil at a time; never over a list that has blur / material views inside
// (chat bubbles, sheets: a mirror of them came out as black and white blocks).
static NSUInteger CLDGhostCount(void) {
    if (NSProcessInfo.processInfo.lowPowerModeEnabled || NSProcessInfo.processInfo.thermalState >= NSProcessInfoThermalStateSerious) return 0;
    return NSProcessInfo.processInfo.activeProcessorCount >= 6 ? 6 : 4;
}

@interface CLDBlurVeil : UIView
@property (nonatomic, weak) UIScrollView *source;
@property (nonatomic, strong) NSArray<UIView *> *ghosts;
@property (nonatomic) CGPoint lastOffset, vel;
@property (nonatomic) CFTimeInterval lastAt, quietSince;
@property (nonatomic) CGPoint tickOffset;        // 0.93: offset at the previous display frame
@property (nonatomic) CFTimeInterval tickAt;
@property (nonatomic) CGFloat shownMix;          // eased mix actually drawn
@property (nonatomic) CGPoint shownTravel;       // 0.98: eased smear vector actually drawn
@property (nonatomic) int stillFrames;           // 0.98: display frames in a row with no new offset
@end
@implementation CLDBlurVeil
@end

static const void *kVeilKey = &kVeilKey;
static NSHashTable<CLDBlurVeil *> *gVeils;
static CADisplayLink *gLink;

@interface CLDBlurClock : NSObject
@end

static UIView *CLDMakeGhost(UIScrollView *src) {
    UIView *g = nil;
    @try {
        SEL init = NSSelectorFromString(@"initWithSourceView:");
        if (![gPortalCls instancesRespondToSelector:init]) return nil;
        g = ((id (*)(id, SEL, id))objc_msgSend)([gPortalCls alloc], init, src);
        for (NSString *k in @[@"hidesSourceView", @"matchesPosition", @"matchesTransform", @"matchesAlpha"])
            @try { [g setValue:@NO forKey:k]; } @catch (__unused NSException *e) {}
        @try { [g setValue:@NO forKey:@"allowsHitTesting"]; } @catch (__unused NSException *e) {}
    } @catch (__unused NSException *e) { g = nil; }
    g.userInteractionEnabled = NO;
    return g;
}

static void CLDDropVeil(CLDBlurVeil *veil) {
    UIScrollView *src = veil.source;
    if (src) objc_setAssociatedObject(src, kVeilKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [veil removeFromSuperview];
    [gVeils removeObject:veil];
    if (!gVeils.count) { [gLink invalidate]; gLink = nil; }
}

static void CLDStartClock(void);

// Every frame while a veil is up: ghosts follow the speed; quiet veils fade and go.
static void CLDBlurTick(void) {
    CFTimeInterval now = CACurrentMediaTime();
    // 2.1.6 (owner: «моушен блюр в профилях и везде, где можно скролить, и более размытым; не чтобы всё двоилось, а
    // размытие при быстром движении, которое зависит от скорости — плавно»). A longer shutter (1/32 s), more samples, and
    // the samples themselves softened by a blur that grows with the speed, so the copies melt into one smear.
    const CGFloat shutter = 1.0 / 32;
    for (CLDBlurVeil *veil in gVeils.allObjects) {
        UIScrollView *src = veil.source;
        if (!src || !src.window || !gOn || veil.superview != src.superview) { CLDDropVeil(veil); continue; }
        // 0.98 (owner: «моушен блюр кайф, но сделай более плавным, не дерганным»). What made it twitch:
        //  • 0.97's random per-frame sample jitter — the smear's copies moved randomly every frame (flicker);
        //  • a display frame with no new contentOffset (the scroll view updates on its own cadence) read as
        //    speed 0, the next one as double speed — the trail length pumped;
        //  • the trail vector followed the speed directly.
        // Now: fixed, evenly spread samples; speed is low-passed by time (τ ≈ 60 ms) and a frame with no new offset
        // keeps the last speed (up to 2 frames); the drawn trail itself eases toward its target.
        CGPoint o = src.contentOffset;
        CFTimeInterval fdt = veil.tickAt > 0 ? now - veil.tickAt : 0;
        if (fdt > 0.004 && fdt < 0.1) {
            CGPoint d = CGPointMake(o.x - veil.tickOffset.x, o.y - veil.tickOffset.y);
            if (d.x == 0 && d.y == 0 && veil.stillFrames < 2) {
                veil.stillFrames++;   // no new offset this frame: hold the speed, do not move the clock
                goto draw;
            }
            CFTimeInterval span = fdt;   // the clock was not moved on held frames: this spans all of them
            veil.stillFrames = 0;
            CGPoint inst = CGPointMake(d.x / span, d.y / span);
            CGFloat dot = inst.x * veil.vel.x + inst.y * veil.vel.y;
            CGFloat k = 1 - exp(-span / 0.06);
            if (dot < 0) veil.vel = CGPointMake(veil.vel.x * (1 - k), veil.vel.y * (1 - k));   // reversal: fade, never flip
            else veil.vel = CGPointMake(veil.vel.x + (inst.x - veil.vel.x) * k, veil.vel.y + (inst.y - veil.vel.y) * k);
        } else if (fdt >= 0.1) { veil.vel = CGPointZero; veil.stillFrames = 0; }
        veil.tickOffset = o;
        veil.tickAt = now;
    draw:;
        CGFloat speed = hypot(veil.vel.x, veil.vel.y);
        CGFloat target = MIN(1, MAX(0, (speed - 120) / 780));   // fades in from 120 pt/s, full at 900
        veil.shownMix += (target - veil.shownMix) * (target > veil.shownMix ? 0.25 : 0.2);   // eased, never jumps
        CGFloat mix = veil.shownMix;
        if (mix <= 0.01) {
            if (veil.quietSince == 0) veil.quietSince = now;
            if (now - veil.quietSince > 0.3) { CLDDropVeil(veil); continue; }
        } else veil.quietSince = 0;
        if (!CGRectEqualToRect(veil.frame, src.frame)) veil.frame = src.frame;
        // 0.42: a box filter, as a shutter really integrates — the live content and N mirrors spread evenly over the
        // shutter's travel, all with the same weight (the k-th layer over the source at 1/(k+1) alpha averages k+1
        // samples equally).
        CGFloat travel = MIN(110, speed * shutter);
        CGPoint want = speed > 1 ? CGPointMake(veil.vel.x / speed * travel, veil.vel.y / speed * travel) : CGPointZero;
        CGPoint tv = veil.shownTravel;
        tv = CGPointMake(tv.x + (want.x - tv.x) * 0.3, tv.y + (want.y - tv.y) * 0.3);
        veil.shownTravel = tv;
        NSUInteger n = veil.ghosts.count;
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        veil.alpha = 1;
        for (NSUInteger i = 0; i < n; i++) {
            CGFloat f = ((CGFloat)i + 1) / n;   // sample i+1 of the shutter, further back along the path
            UIView *g = veil.ghosts[i];
            CGRect fr = CGRectOffset(veil.bounds, round(tv.x * f * 2) / 2, round(tv.y * f * 2) / 2);
            if (!CGRectEqualToRect(g.frame, fr)) g.frame = fr;
            g.alpha = mix / (CGFloat)(i + 2);   // the k-th layer at 1/(k+1): every sample has the same weight
        }
        [CATransaction commit];
    }
}

@implementation CLDBlurClock
+ (instancetype)shared {
    static CLDBlurClock *c;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ c = [CLDBlurClock new]; });
    return c;
}
- (void)tick:(CADisplayLink *)l { CLDBlurTick(); }
@end

static void CLDStartClock(void) {
    if (gLink) return;
    gLink = [CADisplayLink displayLinkWithTarget:CLDBlurClock.shared selector:@selector(tick:)];
    [gLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

// The feed pager, the comment list (owner 0.42) and, 0.97, long vertical lists (the owner's reference was
// Inbox). Decided once per scroll view.
static const void *kPlaceKey = &kPlaceKey;
static BOOL CLDBlurPlace(UIScrollView *sv) {
    // 2.1.6: a «yes» is kept; a «no» is asked again after a second — a list decided while it was still empty (a profile's
    // grid before its videos load) stayed without blur for good.
    NSNumber *known = objc_getAssociatedObject(sv, kPlaceKey);
    if (known.doubleValue == 1) return YES;
    if (known && CACurrentMediaTime() - known.doubleValue < 1.0 && known.doubleValue > 1) return NO;
    BOOL ok = NO;
    NSString *n = NSStringFromClass(sv.class);
    if ([n containsString:@"FeedTableView"] || [n isEqualToString:@"TTKStory2FeedCollectionView"]) ok = YES;
    id dl = [sv respondsToSelector:@selector(delegate)] ? sv.delegate : nil;
    if (!ok && dl && [NSStringFromClass([dl class]) containsString:@"Comment"]) ok = YES;
    if (!ok && sv.window && ![sv isKindOfClass:UITextView.class]) {
        // Any list or page that really scrolls and is big enough to show it: profiles, grids, inbox, search, settings.
        CGFloat H = sv.window.bounds.size.height, W = sv.window.bounds.size.width;
        BOOL scrollsY = sv.contentSize.height > sv.bounds.size.height * 1.2;
        BOOL scrollsX = sv.contentSize.width > sv.bounds.size.width * 1.2;
        if ((scrollsY || scrollsX || sv.pagingEnabled) && sv.bounds.size.height >= H * 0.3 && sv.bounds.size.width >= W * 0.6) ok = YES;
    }
    UIView *v = sv.superview;
    for (int i = 0; !ok && v && i < 6; i++, v = v.superview)
        if ([NSStringFromClass(v.class) containsString:@"CommentPanel"] || [NSStringFromClass(v.class) containsString:@"CommentList"]) ok = YES;
    if (sv.window) objc_setAssociatedObject(sv, kPlaceKey, ok ? @1 : @(CACurrentMediaTime()), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return ok;
}

// A list with blur / material views inside (chat bubbles, glass) cannot be mirrored cleanly: decided once per view.
static const void *kMaterialKey = &kMaterialKey;
static BOOL CLDHasMaterial(UIScrollView *sv) {
    NSNumber *k = objc_getAssociatedObject(sv, kMaterialKey);
    if (k) return k.boolValue;
    BOOL found = NO;
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithArray:sv.subviews];
    for (int i = 0; q.count && i < 400 && !found; i++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        if ([v isKindOfClass:UIVisualEffectView.class] || [NSStringFromClass(v.class) containsString:@"Backdrop"]) found = YES;
        [q addObjectsFromArray:v.subviews];
    }
    NSString *dl = sv.delegate ? NSStringFromClass([sv.delegate class]) : @"";
    if ([dl containsString:@"IMMessage"] || [dl containsString:@"ChatRoom"]) found = YES;   // chats: their bubbles are materials
    objc_setAssociatedObject(sv, kMaterialKey, @(found), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return found;
}

static BOOL CLDBlurWorthy(UIScrollView *sv) {
    CGSize s = sv.bounds.size;
    if (s.width < 200 || s.height < 200 || !sv.window || !sv.superview) return NO;
    if ([sv isKindOfClass:UITextView.class]) return NO;
    for (UIView *v = sv; v; v = v.superview) if ([NSStringFromClass(v.class) hasPrefix:@"CLD"]) return NO;
    return CLDBlurPlace(sv) && !CLDHasMaterial(sv);
}

static void CLDBlurNoteOffset(UIScrollView *sv) {
    CFTimeInterval now = CACurrentMediaTime();
    CLDBlurVeil *veil = objc_getAssociatedObject(sv, kVeilKey);
    CGPoint o = sv.contentOffset;
    if (!veil) {
        if (sv.bounds.size.width < 200 || sv.bounds.size.height < 200) return;   // small scrollers never blur
        // Remember the last offset cheaply on the scroll view until it moves fast.
        static const void *kLastKey = &kLastKey;
        id last = objc_getAssociatedObject(sv, kLastKey);
        objc_setAssociatedObject(sv, kLastKey, @[[NSValue valueWithCGPoint:o], @(now)], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (![last isKindOfClass:NSArray.class]) return;
        CGPoint lo = [((NSArray *)last)[0] CGPointValue];
        CFTimeInterval lt = [((NSArray *)last)[1] doubleValue], dt = now - lt;
        if (dt <= 0.001 || dt > 0.1) return;
        CGPoint v = CGPointMake((o.x - lo.x) / dt, (o.y - lo.y) / dt);
        if (hypot(v.x, v.y) < 300 || !CLDBlurWorthy(sv)) return;
        if (gVeils.count) return;   // one veil at a time
        NSUInteger n = CLDGhostCount();
        if (!n || !gPortalCls) return;
        veil = [CLDBlurVeil new];
        veil.userInteractionEnabled = NO;
        veil.clipsToBounds = YES;
        veil.frame = sv.frame;
        veil.alpha = 0;
        NSMutableArray *ghosts = [NSMutableArray array];
        for (NSUInteger i = 0; i < n; i++) {
            UIView *g = CLDMakeGhost(sv);
            if (!g) break;
            [veil addSubview:g];
            [ghosts addObject:g];
        }
        if (!ghosts.count) return;
        veil.ghosts = ghosts;
        veil.source = sv;
        veil.vel = v;
        veil.tickOffset = o;
        veil.tickAt = now;
        [sv.superview insertSubview:veil aboveSubview:sv];
        objc_setAssociatedObject(sv, kVeilKey, veil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (!gVeils) gVeils = [NSHashTable hashTableWithOptions:NSPointerFunctionsStrongMemory];
        [gVeils addObject:veil];
        static int logged;
        if (logged++ < 3) CLDLog(@"motion blur: %lu mirrors over %@", (unsigned long)ghosts.count, NSStringFromClass(sv.class));
        CLDStartClock();
    }
    veil.lastOffset = o;
    veil.lastAt = now;
}

%hook UIScrollView
- (void)setContentOffset:(CGPoint)offset {
    %orig;
    if (!gOn) return;
    @try { CLDBlurNoteOffset((UIScrollView *)self); } @catch (__unused NSException *e) {}
}
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;   // 2.1.1 version gate: a revoked version installs nothing
    gPortalCls = NSClassFromString(@"_UIPortalView");
    CLDReadBlurSettings();
    [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) {
        CLDReadBlurSettings();
        if (!gOn) for (CLDBlurVeil *v in gVeils.allObjects) CLDDropVeil(v);
    }];
}
