// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// TikTok's sound page by the owner's drawing (24.12: «он должен выглядеть как тут, перемотка-волна, … обложка-баннер, и все как
// на фото»): the cover as a banner behind the head, the head itself (CLDSoundHero) in the place of TikTok's picture, name and
// favourites row, the posts as rounded tiles with air between them, the two buttons at the foot as a light and a deeper pill.
// Whatever else TikTok shows in its head (a matched song, a live event, templates) stays, under the card.
// Before that (2.1.133 … 2.1.200) the mod's player stood under TikTok's own head.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDSettings.h"
#import "CLDTheme.h"
#import "CLDLogger.h"
#import "CLDSafeKV.h"
#import "CLDSoundHero.h"

NSDictionary *CLDMusicTrackFromMusicModel(id music);   // CLDMusicHub.m

static const char kHero, kMine, kShade, kPill, kSeen;
static BOOL gRaw;   // TikTok's own numbers are wanted

static BOOL CLDSoundPageOn(void) {
    id v = [CLDSettings.shared objectForKey:@"music.soundPage"];
    return !v || [v boolValue];
}
static id CLDSoundModel(UIView *header) {
    id m = nil;
    @try { m = CLDSafeKV(header, @"model") ?: CLDSafeKV(header, @"audioModel"); } @catch (__unused NSException *e) {}
    return [m respondsToSelector:@selector(musicName)] && CLDMusicTrackFromMusicModel(m) ? m : nil;   // a sound with a file to play
}
static CLDSoundHero *CLDHeroOf(id header) { return header ? objc_getAssociatedObject(header, &kHero) : nil; }
static BOOL CLDHeroOurs(id header) { return CLDHeroOf(header).ours; }
static double CLDAsk(id o, SEL s) { return [o respondsToSelector:s] ? ((double (*)(id, SEL))objc_msgSend)(o, s) : 0; }

// The matched song and its artists: TikTok's rows between its picture and its buttons.
static double CLDMatchedHeight(UIView *header, id model) {
    id v = CLDSafeKV(header, @"advancedInfoView");
    if (![v respondsToSelector:@selector(advancedInfoHeight:)]) return 0;
    double h = ((double (*)(id, SEL, id))objc_msgSend)(v, @selector(advancedInfoHeight:), model);
    return isfinite(h) && h > 1 && h < 600 ? h : 0;
}
// TikTok's optional blocks under its buttons, the space around them included.
static double CLDBelowHeight(id header, double whole) {
    double own = CLDAsk(header, @selector(primaryContentHeight));
    return own > 0 && whole > own + 4 ? whole - own : 0;
}
static double CLDHeroHeight(UIView *header, id model, double whole) {
    double matched = CLDMatchedHeight(header, model), below = CLDBelowHeight(header, whole);
    return CLDSoundHero.height + (matched > 0 ? matched + 10 : 0) + below;
}
static double CLDRawHeight(id header) {
    gRaw = YES;
    double h = 0;
    @try { h = CLDAsk(header, @selector(headerViewHeight)); } @catch (__unused NSException *e) {}
    gRaw = NO;
    return h;
}

#pragma mark - the page around the head

static UIScrollView *CLDListOf(UIView *v) {
    for (UIView *p = v.superview; p; p = p.superview) if ([p isKindOfClass:UIScrollView.class]) return (UIScrollView *)p;
    return nil;
}
// The banner lies behind the list, where TikTok keeps its blurred cover. It goes up with the page a little slower than the
// page does, and grows when the page is pulled down.
static void CLDSoundGround(UIViewController *vc) {
    if (!vc.isViewLoaded) return;
    UIView *header = CLDSafeKV(vc, @"headerViewV2");
    CLDSoundHero *hero = [header isKindOfClass:UIView.class] ? CLDHeroOf(header) : nil;
    if (!hero) return;
    CLDCoverBanner *banner = hero.banner;
    if (vc.view.window) banner.bar = [vc.view convertPoint:CGPointZero toView:nil].y > 30 ? 24 : 100;   // in a sheet no signs lie on the cover
    BOOL there = CLDSoundPageOn() && hero.window && !hero.hidden;
    if (!there) { banner.hidden = YES; return; }
    UIView *page = vc.view, *theirs = CLDSafeKV(vc, @"coverBackgroundView");
    UIScrollView *list = CLDListOf(header);
    if (banner.superview != page) {
        if ([theirs isKindOfClass:UIView.class] && theirs.superview == page) [page insertSubview:banner aboveSubview:theirs];
        else [page insertSubview:banner atIndex:0];
    }
    if ([theirs isKindOfClass:UIView.class] && !theirs.hidden) theirs.hidden = YES;
    UIColor *ground = hero.look.ground;
    if (ground && ![page.backgroundColor isEqual:ground]) page.backgroundColor = ground;
    if (list.backgroundColor && CGColorGetAlpha(list.backgroundColor.CGColor) > 0) list.backgroundColor = UIColor.clearColor;
    CGFloat W = page.bounds.size.width, foot = [hero convertPoint:CGPointMake(0, hero.foot) toView:page].y;
    CGFloat gone = list ? list.contentOffset.y + list.adjustedContentInset.top : 0;
    CGRect f = gone <= 0 ? CGRectMake(0, 0, W, MAX(1, foot)) : CGRectMake(0, -gone, W, MAX(1, foot + gone));
    banner.hidden = CGRectGetMaxY(f) < 1;
    if (!CGRectEqualToRect(banner.frame, f)) banner.frame = f;
    banner.lag = UIAccessibilityIsReduceMotionEnabled() ? 0 : MAX(0, gone) * 0.3;
    UIView *bar = CLDSafeKV(vc, @"awe_naviBar");   // TikTok fills it as the page scrolls; the fill takes the page's colour
    if (ground && [bar isKindOfClass:UIView.class] && bar.backgroundColor) {
        CGFloat a = CGColorGetAlpha(bar.backgroundColor.CGColor);
        if (a > 0.001) bar.backgroundColor = [ground colorWithAlphaComponent:a];
    }
}

// The buttons at the foot: TikTok's own, where TikTok puts them, as two pills on a shade of the page.
static void CLDPillWear(UIView *b, CLDPlayerLook *look, BOOL first) {
    UIColor *fill = first ? look.pillA : look.pillB, *ink = first ? look.onPillA : look.onPillB;
    // On iOS 26 the button keeps its colour in a glass configuration and may have none: it is asked once, not at every layout
    id now = b.backgroundColor ?: NSNull.null;
    if (![now isEqual:fill] && ![now isEqual:objc_getAssociatedObject(b, &kSeen)]) {
        b.backgroundColor = fill;
        objc_setAssociatedObject(b, &kSeen, b.backgroundColor ?: NSNull.null, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    UILabel *word = CLDSafeKV(b, @"textLabel");
    if ([word isKindOfClass:UILabel.class] && ![word.textColor isEqual:ink]) word.textColor = ink;
    UIImageView *icon = CLDSafeKV(b, @"iconImageView");
    if ([icon isKindOfClass:UIImageView.class] && icon.image) {
        if (icon.image.renderingMode != UIImageRenderingModeAlwaysTemplate) icon.image = [icon.image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        if (![icon.tintColor isEqual:ink]) icon.tintColor = ink;
    }
    CGFloat r = b.bounds.size.height / 2;
    if (fabs(b.layer.cornerRadius - r) > 0.5) { b.layer.cornerRadius = r; b.layer.cornerCurve = kCACornerCurveContinuous; }
    b.layer.shadowOpacity = 0;
}
static void CLDSoundPills(UIViewController *vc) {
    UIView *header = CLDSafeKV(vc, @"headerViewV2");
    CLDSoundHero *hero = [header isKindOfClass:UIView.class] ? CLDHeroOf(header) : nil;
    if (!hero || hero.hidden || !CLDSoundPageOn() || !vc.isViewLoaded) return;
    UIView *page = vc.view;
    id holder = CLDSafeKV(vc, @"viewHolder");
    NSMutableArray<UIView *> *row = [NSMutableArray array];
    for (NSString *k in @[@"actionButton", @"trySimilarButton", @"shareMusicToStoryButton", @"quickCreateButton"]) {
        UIView *b = CLDSafeKV(holder, k);
        if (![b isKindOfClass:UIView.class] || b.hidden || b.alpha < 0.01 || b.bounds.size.height < 30 || ![b isDescendantOfView:page]) continue;
        if (![row containsObject:b]) [row addObject:b];
    }
    [row sortUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
        return [@([a convertPoint:CGPointZero toView:page].x) compare:@([b convertPoint:CGPointZero toView:page].x)];
    }];
    [row enumerateObjectsUsingBlock:^(UIView *b, NSUInteger i, __unused BOOL *stop) {
        objc_setAssociatedObject(b, &kPill, @[hero.look, @(i == 0)], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CLDPillWear(b, hero.look, i == 0);
    }];
    UIView *shade = objc_getAssociatedObject(page, &kShade);
    if (!row.count) { shade.hidden = YES; return; }
    UIView *under = row.firstObject;
    while (under.superview && under.superview != page) under = under.superview;
    if (under.superview != page) return;
    if (!shade) {
        shade = [UIView new];
        shade.userInteractionEnabled = NO;
        [shade.layer addSublayer:[CAGradientLayer layer]];
        objc_setAssociatedObject(page, &kShade, shade, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    NSUInteger at = [page.subviews indexOfObject:under], now = shade.superview == page ? [page.subviews indexOfObject:shade] : NSNotFound;
    if (now == NSNotFound || now > at) [page insertSubview:shade belowSubview:under];
    shade.hidden = NO;
    CGFloat top = MAX(0, [row.firstObject convertPoint:CGPointZero toView:page].y - 56);
    CGRect f = CGRectMake(0, top, page.bounds.size.width, MAX(0, page.bounds.size.height - top));
    if (!CGRectEqualToRect(shade.frame, f)) shade.frame = f;
    CAGradientLayer *g = (CAGradientLayer *)shade.layer.sublayers.firstObject;
    UIColor *over = hero.look.over;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    g.frame = shade.bounds;
    g.colors = @[(id)[over colorWithAlphaComponent:0].CGColor, (id)[over colorWithAlphaComponent:0.86].CGColor];
    g.locations = @[@0, @0.75];
    [CATransaction commit];
}
static UIViewController *CLDSoundVC(UIView *v) {
    for (UIResponder *r = v.nextResponder; r; r = r.nextResponder) if ([r respondsToSelector:@selector(headerViewV2)]) return (UIViewController *)r;
    return nil;
}

#pragma mark - the head

static CFTimeInterval gDiscPressedAt;   // a press on TikTok's own disc
static BOOL CLDDiscByHand(void) { return CACurrentMediaTime() - gDiscPressedAt < 6; }

%hook TikTokMusicDetailNewHeaderViewV2
- (void)startAutoPlay {
    if (CLDHeroOurs(self)) { CLDLog(@"sound page: TikTok's own start left out, the player has the sound"); return; }
    %orig;
}
- (void)startPlaying {
    if (!CLDDiscByHand() && CLDHeroOurs(self)) return;
    %orig;
}
- (void)albumPlayClick:(id)sender {
    gDiscPressedAt = CACurrentMediaTime();
    if (CLDHeroOurs(self)) [CLDHeroOf(self) handOver];
    %orig;
}
- (void)playerWrapper:(id)wrapper didChangePlayStatus:(NSUInteger)status {
    %orig;
    @try {
        CLDSoundHero *hero = CLDHeroOf(self);
        if (!hero) return;
        dispatch_async(dispatch_get_main_queue(), ^{ [hero refresh]; });
        if (!hero.ours || ![wrapper respondsToSelector:@selector(isPlaying)] || !((BOOL (*)(id, SEL))objc_msgSend)(wrapper, @selector(isPlaying))) return;
        if (CLDDiscByHand()) { [hero handOver]; return; }
        if (![wrapper respondsToSelector:@selector(pause)]) return;
        // 24.12 (Saved 337184, 337185: «звук двоится»): TikTok's player was still loading when it was told to pause and began by
        // itself once the sound had come
        CLDLog(@"sound page: TikTok's disc started over the player, paused");
        dispatch_async(dispatch_get_main_queue(), ^{ ((void (*)(id, SEL))objc_msgSend)(wrapper, @selector(pause)); });
    } @catch (__unused NSException *e) {}
}
- (double)headerViewHeight {
    double h = %orig;
    if (gRaw || !CLDSoundPageOn() || h <= 0) return h;
    id model = CLDSoundModel((UIView *)self);
    return model ? CLDHeroHeight((UIView *)self, model, h) : h;
}
- (void)layoutSubviews {
    %orig;
    @try {
        UIView *me = (UIView *)self;
        CLDSoundHero *hero = CLDHeroOf(me);
        id model = CLDSoundPageOn() ? CLDSoundModel(me) : nil;
        UIView *info = CLDSafeKV(me, @"basicInfoView"), *row = CLDSafeKV(me, @"mainOperationView"), *matched = CLDSafeKV(me, @"advancedInfoView");
        if (!model) {   // no sound to play: TikTok's own head comes back
            if (!hero || hero.hidden) return;
            hero.hidden = hero.banner.hidden = YES;
            info.hidden = row.hidden = NO;
            for (UIView *v in me.subviews) v.transform = CGAffineTransformIdentity;
            UIView *theirs = CLDSafeKV(CLDSoundVC(me), @"coverBackgroundView");
            theirs.hidden = NO;
            return;
        }
        if (!hero) {
            hero = [CLDSoundHero new];
            hero.page = me;
            objc_setAssociatedObject(me, &kHero, hero, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            CLDLog(@"sound page: the head is ours (%.0f, TikTok's %.0f)", CLDSoundHero.height, CLDRawHeight(me));
        }
        hero.model = model;
        if (hero.superview != me) [me addSubview:hero];
        hero.hidden = NO;
        info.hidden = row.hidden = YES;
        CGFloat top = CLDSoundHero.height;
        CGRect f = CGRectMake(0, 0, me.bounds.size.width, top);
        if (!CGRectEqualToRect(hero.frame, f)) hero.frame = f;
        // What TikTok lays out below its own row goes under the card in the same order; moved by a transform, which TikTok's
        // constraints do not touch, so a second pass starts from TikTok's own places again
        CGFloat (^natural)(UIView *) = ^CGFloat(UIView *v) { return v.center.y - v.bounds.size.height / 2; };
        CGFloat y = top;
        double mh = CLDMatchedHeight(me, model);
        if (mh > 0 && !matched.hidden) { matched.transform = CGAffineTransformMakeTranslation(0, y - natural(matched)); y += mh + 10; }
        CGFloat floor = row.bounds.size.height > 1 ? natural(row) + row.bounds.size.height - 4 : info.bounds.size.height;
        NSMutableArray<UIView *> *rest = [NSMutableArray array];
        for (UIView *v in me.subviews) {
            if (v == hero || v == info || v == row || v == matched || v.hidden || v.bounds.size.height < 2) continue;
            if (natural(v) < floor || floor <= 0) {
                static int told;
                if (told++ < 6) CLDLog(@"sound page: %@ stays at %.0f, %.0f high", v.class, natural(v), v.bounds.size.height);
                continue;
            }
            [rest addObject:v];
        }
        CGFloat first = CGFLOAT_MAX;
        for (UIView *v in rest) first = MIN(first, natural(v));
        for (UIView *v in rest) v.transform = CGAffineTransformMakeTranslation(0, y + 8 - first);
        [me bringSubviewToFront:hero];
        UIViewController *vc = CLDSoundVC(me);
        if (vc) CLDSoundGround(vc);
    } @catch (NSException *e) { CLDLog(@"sound page: layout threw %@", e.reason); }
}
%end

%hook TikTokMusicDetailHeaderSectionController
- (double)sectionHeight {
    double h = %orig;
    if (!CLDSoundPageOn() || h <= 0) return h;
    @try {
        UIView *header = CLDSafeKV(self, @"singleHeaderViewV2");
        id model = [header isKindOfClass:UIView.class] ? CLDSoundModel(header) : nil;
        if (!model) return h;
        double raw = CLDRawHeight(header), want = CLDHeroHeight(header, model, raw);
        // TikTok measures its section from the head's height and may add something of its own to it
        double own = raw > 0 && fabs(h - want) > fabs(h - raw) ? h - raw : h - want;
        static int told;
        if (told++ < 3) CLDLog(@"sound page: section %.0f, TikTok's head %.0f, ours %.0f", h, raw, want);
        return want + (own > 0 && own < 80 ? own : 0);
    } @catch (__unused NSException *e) {}
    return h;
}
%end

#pragma mark - the page and its tiles

%hook TikTokMusicDetailFeedViewController
- (void)scrollViewDidScroll:(UIScrollView *)scroll {
    %orig;
    @try { CLDSoundGround((UIViewController *)self); } @catch (__unused NSException *e) {}
}
- (void)viewDidLayoutSubviews {
    %orig;
    @try { CLDSoundGround((UIViewController *)self); CLDSoundPills((UIViewController *)self); } @catch (NSException *e) { CLDLog(@"sound page: %@", e.reason); }
}
%end

// Its text and its colours come and go as it opens and folds; ours go on again after every pass of its own.
%hook TTKAnimatedDetailsActionButton
- (void)layoutSubviews {
    %orig;
    NSArray *worn = objc_getAssociatedObject(self, &kPill);
    if (worn.count == 2 && CLDSoundPageOn()) CLDPillWear((UIView *)self, worn[0], [worn[1] boolValue]);
}
%end

// Three tiles across a phone, 7.5 between them, 10 between the rows and at the sides (where the card above them ends), 130 to 150
// as drawn (TikTok: a pixel apart from edge to edge, 3 to 4).
%hook TikTokMusicDetailFeedSectionController
- (void)updateCellSizeForLayoutWidth:(double)width {
    %orig;
    if (!CLDSoundPageOn() || width < 200) return;
    int n = width > 1024 ? 5 : width > 650 ? 4 : 3;
    CGFloat w = floor((width - 20 - 7.5 * (n - 1)) / n * 3) / 3;
    if ([(NSObject *)self respondsToSelector:@selector(setCellSize:)]) ((void (*)(id, SEL, CGSize))objc_msgSend)(self, @selector(setCellSize:), CGSizeMake(w, round(w * 150 / 130)));
}
- (UIEdgeInsets)inset {
    UIEdgeInsets i = %orig;
    return CLDSoundPageOn() ? UIEdgeInsetsMake(i.top, 10, i.bottom, 10) : i;
}
- (double)minimumLineSpacing { return CLDSoundPageOn() ? 10 : %orig; }
- (double)minimumInteritemSpacing { return CLDSoundPageOn() ? 7 : %orig; }
%end
%hook TTKMusicDetailAwemeCollectionViewCell
- (void)layoutSubviews {
    %orig;
    if (!CLDSoundPageOn()) return;
    UIView *me = (UIView *)self;
    if (me.layer.cornerRadius != 12) { me.layer.cornerRadius = 12; me.layer.cornerCurve = kCACornerCurveContinuous; me.layer.masksToBounds = YES; }
    UIViewController *vc = objc_getAssociatedObject(self, &kMine) ? nil : CLDSoundVC(me);
    if (!vc) return;
    CLDSoundHero *hero = CLDHeroOf(CLDSafeKV(vc, @"headerViewV2"));
    if (!hero) return;
    objc_setAssociatedObject(self, &kMine, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    me.backgroundColor = hero.look.card;   // what shows until the picture has come
}
%end
