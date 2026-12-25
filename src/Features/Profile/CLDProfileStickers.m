// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// «Стикеры для профиля» (2.1.74; owner: «косметика для профиля, которую можно получить через промокоды: стикеры, ты их
// можешь прилепить как угодно в профиль, на шапку»). What an account holds and where its stickers lie on its header come
// from the server (GET /cosmetics/<uid>.json: places as shares of the header's width and height, a size and a turn), so
// everyone with SkyTok sees them the same. On your own profile «Стикеры» opens the editing: drag, pinch, turn, add from
// what you hold, take off; «Готово» saves (PUT /cosmetics/<uid>/layout).
#import "CLDPicture.h"
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDTheme.h"
#import "CLDLoc.h"
#import "CLDLogger.h"
#import "CLDRegistry.h"
#import "CLDSheet.h"
#import "CLDPanel.h"

NSString *CLDVerifyToken(NSString *uid);
static NSString * const kCosBase = @"https://skytok.site";
static const CGFloat kCosSide = 64;   // a sticker at scale 1

static NSDictionary<NSString *, NSDictionary *> *gCatalog;   // id → {name, img}
static CFAbsoluteTime gCatalogAt;
static NSMutableDictionary<NSString *, NSDictionary *> *gCos;   // uid → {items, layout}
static NSMutableDictionary<NSString *, NSNumber *> *gCosAt;
static NSMapTable<NSString *, UIView *> *gCosHeaders;
static NSCache<NSString *, UIImage *> *gCosImages;

static void CLDCosCatalog(void) {
    if (CFAbsoluteTimeGetCurrent() - gCatalogAt < 300) return;
    gCatalogAt = CFAbsoluteTimeGetCurrent();
    [[NSURLSession.sharedSession dataTaskWithURL:[NSURL URLWithString:[kCosBase stringByAppendingString:@"/cosmetics.json"]]
                               completionHandler:^(NSData *d, __unused NSURLResponse *r, __unused NSError *e) {
        id j = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        NSArray *list = [j isKindOfClass:NSArray.class] ? j : [j isKindOfClass:NSDictionary.class] ? j[@"items"] : nil;
        NSMutableDictionary *m = [NSMutableDictionary dictionary];
        for (id x in [list isKindOfClass:NSArray.class] ? list : @[])
            if ([x isKindOfClass:NSDictionary.class] && [x[@"id"] isKindOfClass:NSString.class] && [x[@"img"] isKindOfClass:NSString.class] &&
                [x[@"img"] hasPrefix:@"https://skytok.site/"]) m[x[@"id"]] = x;
        dispatch_async(dispatch_get_main_queue(), ^{ gCatalog = m; for (UIView *h in gCosHeaders.objectEnumerator) [h setNeedsLayout]; });
    }] resume];
}
id CLDKeptFor(NSString *kind, NSString *uid);   // CLDProfileMusic.m: what the server said last, from the disk
void CLDKeepFor(NSString *kind, NSString *uid, id what);
NSDictionary *CLDCosmeticsFor(NSString *uid, UIView *header) {
    if (!uid.length) return nil;
    if (!gCos) { gCos = [NSMutableDictionary dictionary]; gCosAt = [NSMutableDictionary dictionary];
                 gCosHeaders = [NSMapTable strongToWeakObjectsMapTable]; gCosImages = CLDPictureCache(12); }
    CLDCosCatalog();
    if (header) [gCosHeaders setObject:header forKey:uid];
    if (!gCos[uid] && !gCosAt[uid]) {
        id kept = CLDKeptFor(@"cosmetics", uid);
        if ([kept isKindOfClass:NSDictionary.class]) gCos[uid] = kept;
    }
    double now = CFAbsoluteTimeGetCurrent();
    if (now - gCosAt[uid].doubleValue > 45) {
        gCosAt[uid] = @(now);
        NSURL *u = [NSURL URLWithString:[NSString stringWithFormat:@"%@/cosmetics/%@.json", kCosBase, uid]];
        [[NSURLSession.sharedSession dataTaskWithURL:u completionHandler:^(NSData *d, NSURLResponse *r, __unused NSError *e) {
            NSInteger code = [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 0;
            id j = d && code == 200 ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
            if (![j isKindOfClass:NSDictionary.class]) return;
            dispatch_async(dispatch_get_main_queue(), ^{
                BOOL changed = ![gCos[uid] isEqualToDictionary:j];
                gCos[uid] = j;
                CLDKeepFor(@"cosmetics", uid, j);
                if (changed) [[gCosHeaders objectForKey:uid] setNeedsLayout];
            });
        }] resume];
    }
    return gCos[uid];
}
static void CLDCosImage(NSString *sid, void (^done)(UIImage *img)) {
    NSString *url = gCatalog[sid][@"img"];
    if (!url) { done(nil); return; }
    UIImage *hit = [gCosImages objectForKey:url];
    if (hit) { done(hit); return; }
    [[NSURLSession.sharedSession dataTaskWithURL:[NSURL URLWithString:url] completionHandler:^(NSData *d, __unused NSURLResponse *r, __unused NSError *e) {
        UIImage *img = d.length && d.length < 3 * 1024 * 1024 ? CLDPictureData(d, 800) : nil;
        dispatch_async(dispatch_get_main_queue(), ^{ CLDPictureKeep(gCosImages, img, url); done(img); });
    }] resume];
}

// The stickers over a header: one layer of image views above everything of TikTok's there, touch-through.
static const void *kCosLayerKey = &kCosLayerKey;
@interface CLDStickerLayer : UIView
@property (nonatomic, copy) NSString *uid, *sig;
@property (nonatomic) BOOL editing;
@end
@implementation CLDStickerLayer
- (UIView *)hitTest:(CGPoint)p withEvent:(UIEvent *)e {
    if (!self.editing) return nil;
    UIView *h = [super hitTest:p withEvent:e];
    return h == self ? nil : h;
}
@end

static void CLDPlaceSticker(UIImageView *iv, NSDictionary *it, CGSize box) {
    double x = [it[@"x"] doubleValue], y = [it[@"y"] doubleValue], sc = [it[@"scale"] doubleValue] ?: 1, rot = [it[@"rot"] doubleValue];
    iv.transform = CGAffineTransformIdentity;
    iv.bounds = CGRectMake(0, 0, kCosSide, kCosSide);
    iv.center = CGPointMake(MAX(0, MIN(1, x)) * box.width, MAX(0, MIN(1, y)) * box.height);
    iv.transform = CGAffineTransformRotate(CGAffineTransformMakeScale(MAX(0.2, MIN(4, sc)), MAX(0.2, MIN(4, sc))), rot * M_PI / 180);
}
void CLDLayoutProfileStickers(UIView *header, NSString *uid) {
    CLDStickerLayer *layer = objc_getAssociatedObject(header, kCosLayerKey);
    NSDictionary *c = uid ? CLDCosmeticsFor(uid, header) : nil;
    NSArray *lay = [c[@"layout"] isKindOfClass:NSArray.class] ? c[@"layout"] : @[];
    if (layer.editing) return;
    if (!lay.count || !gCatalog.count) { [layer removeFromSuperview]; objc_setAssociatedObject(header, kCosLayerKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); return; }
    if (!layer) {
        layer = [CLDStickerLayer new];
        objc_setAssociatedObject(header, kCosLayerKey, layer, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (layer.superview != header) [header addSubview:layer];
    layer.layer.zPosition = 800;
    layer.frame = header.bounds;
    NSString *sig = [NSString stringWithFormat:@"%@|%.0fx%.0f|%lu", uid, header.bounds.size.width, header.bounds.size.height, (unsigned long)lay.hash];
    if ([layer.sig isEqualToString:sig]) return;
    layer.sig = sig; layer.uid = uid;
    for (UIView *v in [layer.subviews copy]) [v removeFromSuperview];
    for (NSDictionary *it in lay) {
        if (![it isKindOfClass:NSDictionary.class] || ![it[@"id"] isKindOfClass:NSString.class]) continue;
        UIImageView *iv = [UIImageView new];
        iv.contentMode = UIViewContentModeScaleAspectFit;
        iv.accessibilityIdentifier = it[@"id"];
        CLDPlaceSticker(iv, it, header.bounds.size);
        __weak UIImageView *wiv = iv;
        CLDCosImage(it[@"id"], ^(UIImage *img) { wiv.image = img; });
        [layer addSubview:iv];
    }
}

#pragma mark - editing your own

@interface CLDStickerEditor : NSObject <UIGestureRecognizerDelegate>
@property (nonatomic, weak) UIView *header;
@property (nonatomic, strong) CLDStickerLayer *layer;
@property (nonatomic, strong) UIView *bar;
@end
static CLDStickerEditor *gEditor;
@implementation CLDStickerEditor
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)a shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)b { return YES; }
- (void)arm:(UIImageView *)iv {
    iv.userInteractionEnabled = YES;
    for (Class k in @[UIPanGestureRecognizer.class, UIPinchGestureRecognizer.class, UIRotationGestureRecognizer.class]) {
        UIGestureRecognizer *g = [[k alloc] initWithTarget:self action:@selector(moved:)];
        g.delegate = self;
        [iv addGestureRecognizer:g];
    }
    UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(remove:)];
    [iv addGestureRecognizer:lp];
}
- (void)moved:(UIGestureRecognizer *)g {
    UIView *v = g.view;
    if ([g isKindOfClass:UIPanGestureRecognizer.class]) {
        CGPoint t = [(UIPanGestureRecognizer *)g translationInView:v.superview];
        v.center = CGPointMake(v.center.x + t.x, v.center.y + t.y);
        [(UIPanGestureRecognizer *)g setTranslation:CGPointZero inView:v.superview];
    } else if ([g isKindOfClass:UIPinchGestureRecognizer.class]) {
        CGFloat s = [(UIPinchGestureRecognizer *)g scale];
        CGFloat now = sqrt(v.transform.a * v.transform.a + v.transform.c * v.transform.c);
        if (now * s > 0.2 && now * s < 4) v.transform = CGAffineTransformScale(v.transform, s, s);
        [(UIPinchGestureRecognizer *)g setScale:1];
    } else if ([g isKindOfClass:UIRotationGestureRecognizer.class]) {
        v.transform = CGAffineTransformRotate(v.transform, [(UIRotationGestureRecognizer *)g rotation]);
        [(UIRotationGestureRecognizer *)g setRotation:0];
    }
}
- (void)remove:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    [[UIImpactFeedbackGenerator new] impactOccurred];
    UIView *v = g.view;
    [UIView animateWithDuration:0.2 animations:^{ v.alpha = 0; v.transform = CGAffineTransformScale(v.transform, 0.3, 0.3); } completion:^(__unused BOOL f) { [v removeFromSuperview]; }];
}
- (void)addSticker:(NSString *)sid {
    UIImageView *iv = [UIImageView new];
    iv.contentMode = UIViewContentModeScaleAspectFit;
    iv.accessibilityIdentifier = sid;
    CLDPlaceSticker(iv, @{ @"x": @0.5, @"y": @0.35, @"scale": @1, @"rot": @0 }, self.layer.bounds.size);
    __weak UIImageView *wiv = iv;
    CLDCosImage(sid, ^(UIImage *img) { wiv.image = img; });
    [self arm:iv];
    [self.layer addSubview:iv];
}
- (void)pick {
    NSString *me = CLDRegistry.shared.currentUID;
    NSArray *items = [gCos[me][@"items"] isKindOfClass:NSArray.class] ? gCos[me][@"items"] : @[];
    CLDPanel *p = [[CLDPanel withTitle:CLDL(@"Твои стикеры")] subtitle:items.count ? CLDL(@"Нажми, чтобы прилепить на шапку. Двигай пальцем, растягивай двумя, крути. Долгое нажатие убирает.")
                                                                     : CLDL(@"Стикеры дают промокоды. Пока у тебя их нет.")];
    for (NSString *sid in items) {
        if (![sid isKindOfClass:NSString.class]) continue;
        [p item:@"face.smiling" title:gCatalog[sid][@"name"] ?: sid detail:nil tap:^{ [self addSticker:sid]; }];
    }
    [p quiet:CLDL(@"Закрыть") tap:nil];
    [p show];
}
- (void)save {
    NSString *me = CLDRegistry.shared.currentUID, *proof = me.length ? CLDVerifyToken(me) : nil;
    CGSize box = self.layer.bounds.size;
    NSMutableArray *lay = [NSMutableArray array];
    for (UIImageView *iv in self.layer.subviews) {
        if (![iv isKindOfClass:UIImageView.class] || !iv.accessibilityIdentifier.length || lay.count >= 20) continue;
        CGAffineTransform t = iv.transform;
        double sc = sqrt(t.a * t.a + t.c * t.c), rot = atan2(t.b, t.a) * 180 / M_PI;
        [lay addObject:@{ @"id": iv.accessibilityIdentifier, @"x": @(MAX(0, MIN(1, iv.center.x / MAX(1, box.width)))), @"y": @(MAX(0, MIN(1, iv.center.y / MAX(1, box.height)))),
                          @"scale": @(MAX(0.2, MIN(4, sc))), @"rot": @(MAX(-180, MIN(180, rot))) }];
    }
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:[NSString stringWithFormat:@"%@/cosmetics/%@/layout", kCosBase, me]]];
    r.HTTPMethod = @"PUT";
    [r setValue:@"application/json" forHTTPHeaderField:@"content-type"];
    if (proof.length) [r setValue:proof forHTTPHeaderField:@"x-skytok-verify"];
    r.HTTPBody = [NSJSONSerialization dataWithJSONObject:@{ @"layout": lay } options:0 error:nil];
    UIView *header = self.header;
    [[NSURLSession.sharedSession dataTaskWithRequest:r completionHandler:^(__unused NSData *d, NSURLResponse *resp, __unused NSError *e) {
        NSInteger code = [resp isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        dispatch_async(dispatch_get_main_queue(), ^{
            [[UINotificationFeedbackGenerator new] notificationOccurred:code == 200 ? UINotificationFeedbackTypeSuccess : UINotificationFeedbackTypeError];
            NSMutableDictionary *c = [gCos[me] ?: @{} mutableCopy];
            if (code == 200) { c[@"layout"] = lay; gCos[me] = c; CLDKeepFor(@"cosmetics", me, c); }
            else CLDLog(@"stickers: layout not saved (%ld)", (long)code);
            CLDStickerLayer *l = objc_getAssociatedObject(header, kCosLayerKey);
            l.sig = nil;
            [header setNeedsLayout];
        });
    }] resume];
}
- (void)finish {
    self.layer.editing = NO;
    for (UIView *v in self.layer.subviews) { v.userInteractionEnabled = NO; for (UIGestureRecognizer *g in [v.gestureRecognizers copy]) [v removeGestureRecognizer:g]; }
    [self.bar removeFromSuperview];
    [self save];
    gEditor = nil;
}
@end

void CLDEditProfileStickers(UIView *header) {
    NSString *me = CLDRegistry.shared.currentUID;
    if (!header.window || !me.length) return;
    CLDLayoutProfileStickers(header, me);
    CLDStickerLayer *layer = objc_getAssociatedObject(header, kCosLayerKey);
    if (!layer) {
        layer = [CLDStickerLayer new];
        objc_setAssociatedObject(header, kCosLayerKey, layer, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [header addSubview:layer];
        layer.frame = header.bounds;
        layer.layer.zPosition = 800;
    }
    gEditor = [CLDStickerEditor new];
    gEditor.header = header;
    gEditor.layer = layer;
    layer.editing = YES;
    for (UIImageView *iv in layer.subviews) if ([iv isKindOfClass:UIImageView.class]) [gEditor arm:iv];
    CLDTheme *t = CLDTheme.shared;
    UIView *bar = [UIView new];
    bar.backgroundColor = t.surface;
    bar.layer.cornerRadius = 26;
    bar.layer.cornerCurve = kCACornerCurveContinuous;
    UIWindow *win = header.window;
    CGFloat W = win.bounds.size.width;
    bar.frame = CGRectMake(16, win.bounds.size.height - win.safeAreaInsets.bottom - 76, W - 32, 60);
    UIButton *add = [UIButton buttonWithType:UIButtonTypeSystem], *done = [UIButton buttonWithType:UIButtonTypeSystem];
    [add setTitle:CLDL(@"Добавить стикер") forState:UIControlStateNormal];
    [done setTitle:CLDL(@"Готово") forState:UIControlStateNormal];
    for (UIButton *b in @[add, done]) { b.titleLabel.font = [t bodyFontOfSize:16 weight:UIFontWeightSemibold]; b.tintColor = t.accentBright; [bar addSubview:b]; }
    add.frame = CGRectMake(8, 8, (W - 32) / 2 - 8, 44);
    done.frame = CGRectMake((W - 32) / 2, 8, (W - 32) / 2 - 8, 44);
    [add addTarget:gEditor action:@selector(pick) forControlEvents:UIControlEventTouchUpInside];
    [done addTarget:gEditor action:@selector(finish) forControlEvents:UIControlEventTouchUpInside];
    gEditor.bar = bar;
    [win addSubview:bar];
}
