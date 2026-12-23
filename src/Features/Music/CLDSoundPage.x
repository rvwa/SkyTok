// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// 2.1.133 (owner 11.12, Saved 320560/320561: «ВАЖНО: при заходе на звук должен быть такой плеер, как на фото»): TikTok's
// sound page gets the mod's player under its own header — the wavy bar, back 10 s / play / ahead 10 s, «В мою музыку» and
// «В профиль», in the cover's colours. The header is made taller by the block (TikTok measures it from headerViewHeight
// and the section's sectionHeight); the block lies under TikTok's own content.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDSettings.h"
#import "CLDLogger.h"
#import "CLDSafeKV.h"

UIView *CLDSoundPageBlock(id musicModel, UIView *page);   // CLDProfileMusic.m
BOOL CLDSoundPagePlayable(id musicModel);
CGFloat CLDSoundPageBlockHeight(void);
void CLDSoundPageBlockSet(UIView *block, id musicModel);
BOOL CLDSoundPageOurs(UIView *block);      // the mod's player holds this page's sound
void CLDSoundPageHandOver(void);           // it pauses: TikTok's disc was pressed

static const void *kSoundBlockKey = &kSoundBlockKey;
static BOOL gRawHeight;

static BOOL CLDSoundPageOn(void) {
    id v = [CLDSettings.shared objectForKey:@"music.soundPage"];
    return !v || [v boolValue];
}
static id CLDSoundModel(UIView *header) {
    id m = nil;
    @try { m = CLDSafeKV(header, @"model") ?: CLDSafeKV(header, @"audioModel"); } @catch (__unused NSException *e) {}
    return [m respondsToSelector:@selector(musicName)] && CLDSoundPagePlayable(m) ? m : nil;   // a sound with a file to play
}
static double CLDRawHeaderHeight(UIView *header) {
    gRawHeight = YES;
    double h = 0;
    @try { h = ((double (*)(id, SEL))objc_msgSend)(header, @selector(headerViewHeight)); } @catch (__unused NSException *e) {}
    gRawHeight = NO;
    return h;
}

static CFTimeInterval gDiscPressedAt;   // a press on TikTok's own disc
static BOOL CLDDiscByHand(void) { return CACurrentMediaTime() - gDiscPressedAt < 6; }
static BOOL CLDPageSoundIsOurs(id header) { return CLDSoundPageOurs(objc_getAssociatedObject(header, kSoundBlockKey)); }

%hook TikTokMusicDetailNewHeaderViewV2
- (void)startAutoPlay {
    if (CLDPageSoundIsOurs(self)) { CLDLog(@"sound page: TikTok's own start left out, the player has the sound"); return; }
    %orig;
}
- (void)startPlaying {
    if (!CLDDiscByHand() && CLDPageSoundIsOurs(self)) return;
    %orig;
}
- (void)albumPlayClick:(id)sender {
    gDiscPressedAt = CACurrentMediaTime();
    if (CLDPageSoundIsOurs(self)) CLDSoundPageHandOver();
    %orig;
}
- (void)playerWrapper:(id)wrapper didChangePlayStatus:(NSUInteger)status {
    %orig;
    @try {
        if (!CLDPageSoundIsOurs(self) || ![wrapper respondsToSelector:@selector(isPlaying)] || !((BOOL (*)(id, SEL))objc_msgSend)(wrapper, @selector(isPlaying))) return;
        if (CLDDiscByHand()) { CLDSoundPageHandOver(); return; }
        if (![wrapper respondsToSelector:@selector(pause)]) return;
        CLDLog(@"sound page: TikTok's disc started over the player, paused");
        dispatch_async(dispatch_get_main_queue(), ^{ ((void (*)(id, SEL))objc_msgSend)(wrapper, @selector(pause)); });
    } @catch (__unused NSException *e) {}
}
- (double)headerViewHeight {
    double h = %orig;
    if (gRawHeight || !CLDSoundPageOn() || h <= 0 || !CLDSoundModel((UIView *)self)) return h;
    return h + CLDSoundPageBlockHeight();
}
- (void)layoutSubviews {
    %orig;
    @try {
        UIView *me = (UIView *)self;
        UIView *block = objc_getAssociatedObject(me, kSoundBlockKey);
        id model = CLDSoundPageOn() ? CLDSoundModel(me) : nil;
        static const void *kHushedKey = &kHushedKey;
        NSHashTable<UIView *> *hushed = objc_getAssociatedObject(me, kHushedKey);
        if (!model) {
            block.hidden = YES;
            for (UIView *v in hushed) v.alpha = 1;   // the player is gone: TikTok's own words come back
            [hushed removeAllObjects];
            return;
        }
        if (!block) {
            block = CLDSoundPageBlock(model, me);
            if (!block) return;
            objc_setAssociatedObject(me, kSoundBlockKey, block, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            CLDLog(@"sound page: player added (header %.0f, raw %.0f)", me.bounds.size.height, CLDRawHeaderHeight(me));
        } else CLDSoundPageBlockSet(block, model);
        if (block.superview != me) [me addSubview:block];
        block.hidden = NO;
        CGFloat top = CLDRawHeaderHeight(me), W = me.bounds.size.width;
        // 19.12, 2.1.168 (owner, Saved 332164: «при переходе на звук нету кнопки добавления его в избранное, а также его название
        // не видно»; his log: «player added (header 167, raw 203)»): the first pass came while the header was still shorter
        // than TikTok's own part, the player was put at its top, and the name and the favourites button under it were hidden
        // for good (nothing gave them back once the header grew). The player waits for the room made for it, and what it
        // hid is given back at every pass and hidden again only where the player really lies.
        if (top <= 0 || top + CLDSoundPageBlockHeight() > me.bounds.size.height + 1) {
            block.hidden = YES;
            for (UIView *v in hushed) v.alpha = 1;
            [hushed removeAllObjects];
            return;
        }
        for (UIView *v in hushed) v.alpha = 1;
        [hushed removeAllObjects];
        CGRect f = CGRectMake(14, top, MAX(0, W - 28), CLDSoundPageBlockHeight());
        if (!CGRectEqualToRect(block.frame, f)) block.frame = f;
        // 16.12 (owner, Saved 326205: «кнопки перекрывают интерфейс TikTok, «добавить в избранное» и так далее»): TikTok
        // keeps its last row (favourites, use the sound…) at the foot of the header, so the taller header put it under
        // the player. Such a row goes back up to where it stands without the player; the player is under it.
        static const void *kShiftedKey = &kShiftedKey;
        CGFloat add = CLDSoundPageBlockHeight();
        for (UIView *v in me.subviews) {
            if (v == block || v.hidden || v.alpha < 0.01) continue;
            NSValue *mine = objc_getAssociatedObject(v, kShiftedKey);
            if (mine && CGRectEqualToRect(mine.CGRectValue, v.frame)) continue;   // already moved, TikTok did not lay it out again
            if (CGRectGetMinY(v.frame) < top - 1 || CGRectGetMinY(v.frame) >= CGRectGetMaxY(f)) continue;
            CGRect up = CGRectOffset(v.frame, 0, -add);
            if (CGRectGetMinY(up) < 0) continue;
            v.frame = up;
            objc_setAssociatedObject(v, kShiftedKey, [NSValue valueWithCGRect:up], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        // 18.12 (owner, Saved 326845, circled: «▶ 1… Оригинальный… тыс. публикаций» showing through under the play
        // buttons): whatever small piece of TikTok's header still lies under the player is hidden while the player is
        // there; a big container over it is looked into instead
        if (!hushed) { hushed = [NSHashTable weakObjectsHashTable]; objc_setAssociatedObject(me, kHushedKey, hushed, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        NSMutableArray<UIView *> *q = [me.subviews mutableCopy];
        for (int n = 0; q.count && n < 300; n++) {
            UIView *v = q.firstObject; [q removeObjectAtIndex:0];
            if (v == block || v.hidden) continue;
            CGRect r = [v.superview convertRect:v.frame toView:me];
            CGRect in = CGRectIntersection(r, f);
            if (CGRectIsNull(in) || in.size.height < 6 || in.size.width < 6) continue;
            if (r.size.height > 64 || r.size.width > f.size.width + 40) { [q addObjectsFromArray:v.subviews]; continue; }
            if (v.alpha > 0.01 && ![hushed containsObject:v]) [hushed addObject:v];
            if (v.alpha > 0.01) v.alpha = 0;
        }
        static int toldHush;
        if (hushed.count && toldHush++ < 2) CLDLog(@"sound page: %lu of TikTok's views under the player hidden", (unsigned long)hushed.count);
        [me bringSubviewToFront:block];
    } @catch (NSException *e) { CLDLog(@"sound page: layout threw %@", e.reason); }
}
%end

%hook TikTokMusicDetailHeaderSectionController
- (double)sectionHeight {
    double h = %orig;
    if (!CLDSoundPageOn() || h <= 0) return h;
    @try {
        UIView *header = CLDSafeKV(self, @"singleHeaderViewV2");
        if (![header isKindOfClass:UIView.class] || !CLDSoundModel(header)) return h;
        double raw = CLDRawHeaderHeight(header), add = CLDSoundPageBlockHeight();
        // TikTok's section may already measure itself from the (taller) header; then nothing more is added
        BOOL counted = raw > 0 && h >= raw + add - 1;
        static int told;
        if (told++ < 3) CLDLog(@"sound page: section %.0f, header raw %.0f → %.0f", h, raw, counted ? h : h + add);
        return counted ? h : h + add;
    } @catch (__unused NSException *e) {}
    return h;
}
%end
