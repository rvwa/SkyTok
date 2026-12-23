// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// The streak's «Что отправлять» (2.1.6, owner: «в огоньке должен открываться интерфейс для выбора одного стикера, который
// будет скидываться, из твоих избранных; убери эти «стикер 1, 2»; должен быть мини-предпросмотр стикера»). A sheet: the
// chosen sticker large on top (what the friends will get), the favourites as a grid of their own pictures under it, a
// «Текст» tile first. One tap chooses; the choice is marked with an accent ring and a tick.
#import "CLDTouch.h"
#import "CLDGlyph.h"
#import <UIKit/UIKit.h>
#import <objc/message.h>
#import "CLDSettings.h"
#import "CLDSheet.h"
#import "CLDStreak.h"
#import "CLDTheme.h"
#import "CLDLoc.h"
#import "CLDHostTheme.h"
#import "CLDMenuFont.h"
#import "CLDM3Foot.h"
#import "CLDM3Motion.h"

static BOOL CLDMd(void) { return CLDTheme.shared.design == CLDDesignMaterial; }

// 2.1.10 (owner: «стикеры в выборе огонька не рисуются»): the saved favourites keep "" for a missing link, and
// `staticURL ?: animateURL` took that empty string, so nothing was loaded; TikTok's picture links also stop working
// after a while (they are signed). Now every non-empty link is tried in turn and a picture that loaded once is kept on
// disk under the sticker's id, so it shows even after its link has expired.
// 23.12, 2.1.186 (owner, Saved 336816: «стикеры не грузятся», eight cells and not one picture): the links had run out before
// the pictures were ever asked for, and the folder lay in Caches, which iOS empties. Now a picture is put on disk the moment
// TikTok shows its sticker to the mod (CLDStickersKeep), in Application Support; TikTok's own loader is asked first, its
// cache knows a picture by its address without the signature, so an old link still finds it; then every link in turn.
static NSCache<NSString *, UIImage *> *gStickerThumbs;
static NSString *CLDThumbName(NSString *sid) {
    NSCharacterSet *bad = [[NSCharacterSet alphanumericCharacterSet] invertedSet];
    return [[[sid componentsSeparatedByCharactersInSet:bad] componentsJoinedByString:@"_"] stringByAppendingString:@".png"];
}
static NSString *CLDThumbDir(void) {
    static NSString *dir;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSFileManager *fm = NSFileManager.defaultManager;
        NSString *up = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject;
        NSString *old = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"skytok-stickers"];
        dir = [up stringByAppendingPathComponent:@"skytok-stickers"];
        [fm createDirectoryAtPath:up withIntermediateDirectories:YES attributes:nil error:nil];
        if (![fm fileExistsAtPath:dir] && [fm fileExistsAtPath:old]) [fm moveItemAtPath:old toPath:dir error:nil];
        [fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
        [[NSURL fileURLWithPath:dir] setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:nil];
    });
    return dir;
}
static NSString *CLDThumbFile(NSString *sid) { return sid.length ? [CLDThumbDir() stringByAppendingPathComponent:CLDThumbName(sid)] : nil; }
static NSArray<NSString *> *CLDStickerURLs(CLDStreakStickerCandidate *c, BOOL animatedFirst) {
    NSMutableOrderedSet *out = [NSMutableOrderedSet orderedSet];
    for (NSString *u in animatedFirst ? @[c.animateURL ?: @"", c.staticURL ?: @""] : @[c.staticURL ?: @"", c.animateURL ?: @""]) if (u.length) [out addObject:u];
    [out addObjectsFromArray:c.links ?: @[]];
    return out.array;
}
// The picture as it is kept: 256 at most on a side (the largest place it is shown at is 110 points).
static UIImage *CLDStickerSmall(UIImage *img) {
    CGFloat w = img.size.width * img.scale, h = img.size.height * img.scale, k = MIN(1, 256 / MAX(1, MAX(w, h)));
    if (w < 1 || h < 1) return nil;
    CGSize size = CGSizeMake(MAX(1, round(w * k)), MAX(1, round(h * k)));
    UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat new];
    f.scale = 1; f.opaque = NO;
    return [[[UIGraphicsImageRenderer alloc] initWithSize:size format:f] imageWithActions:^(__unused UIGraphicsImageRendererContext *x) {
        [img drawInRect:CGRectMake(0, 0, size.width, size.height)];
    }];
}
static void CLDLoadPlain(NSArray<NSString *> *urls, NSUInteger i, void (^done)(UIImage *img)) {
    if (i >= urls.count) { done(nil); return; }
    NSURL *u = [NSURL URLWithString:urls[i]];
    if (!u) { CLDLoadPlain(urls, i + 1, done); return; }
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:u];
    r.timeoutInterval = 12;
    [[NSURLSession.sharedSession dataTaskWithRequest:r completionHandler:^(NSData *d, NSURLResponse *answer, __unused NSError *e) {
        NSInteger code = [answer isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)answer).statusCode : 200;
        UIImage *img = d.length && code < 400 ? [UIImage imageWithData:d] : nil;
        if (img) done(img); else CLDLoadPlain(urls, i + 1, done);
    }] resume];
}
// TikTok's loader (BDWebImage): it reads every format its stickers come in, animated ones too. done: on any thread.
static void CLDLoadFrom(NSArray<NSString *> *urls, void (^done)(UIImage *img)) {
    NSMutableArray<NSURL *> *links = [NSMutableArray array];
    for (NSString *s in urls) { NSURL *u = [NSURL URLWithString:s]; if (u) [links addObject:u]; }
    Class c = NSClassFromString(@"BDWebImageManager");
    SEL shared = NSSelectorFromString(@"sharedManager"), ask = NSSelectorFromString(@"requestImage:alternativeURLs:options:cacheName:progress:complete:");
    id m = links.count && [c respondsToSelector:shared] ? ((id (*)(id, SEL))objc_msgSend)(c, shared) : nil;
    if (![m respondsToSelector:ask]) { CLDLoadPlain(urls, 0, done); return; }
    void (^answer)(id, UIImage *, NSData *, NSError *, NSInteger) = ^(__unused id request, UIImage *img, __unused NSData *data, __unused NSError *e, __unused NSInteger from) {
        if ([img isKindOfClass:UIImage.class]) done(img); else CLDLoadPlain(urls, 0, done);
    };
    @try {
        NSArray *rest = links.count > 1 ? [links subarrayWithRange:NSMakeRange(1, links.count - 1)] : nil;
        ((id (*)(id, SEL, id, id, NSUInteger, id, id, id))objc_msgSend)(m, ask, links.firstObject, rest, 0, nil, nil, answer);
    } @catch (__unused NSException *e) { CLDLoadPlain(urls, 0, done); }
}
// done: on the main thread; nil when the picture cannot be had any more
static void CLDLoadSticker(CLDStreakStickerCandidate *c, BOOL animatedFirst, void (^done)(UIImage *img)) {
    if (!gStickerThumbs) { gStickerThumbs = [NSCache new]; gStickerThumbs.countLimit = 40; }
    NSArray *urls = CLDStickerURLs(c, animatedFirst);
    NSString *key = c.stickerID.length ? c.stickerID : urls.firstObject;
    if (!key.length) { done(nil); return; }
    UIImage *hit = [gStickerThumbs objectForKey:key];
    if (hit) { done(hit); return; }
    NSString *file = CLDThumbFile(c.stickerID);
    void (^give)(UIImage *) = ^(UIImage *img) {
        dispatch_async(dispatch_get_main_queue(), ^{ if (img) [gStickerThumbs setObject:img forKey:key]; done(img); });
    };
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        UIImage *disk = file ? [UIImage imageWithContentsOfFile:file] : nil;
        if (disk) { give(disk); return; }
        CLDLoadFrom(urls, ^(UIImage *img) {
            dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
                UIImage *small = img ? CLDStickerSmall(img) : nil;
                NSData *png = small && file ? UIImagePNGRepresentation(small) : nil;
                if (png.length) [png writeToFile:file atomically:YES];
                give(small);
            });
        });
    });
}
// One after another at the lowest priority; what is on disk already costs one look at the folder. Pictures of stickers that
// are in the list no longer go.
void CLDStickersKeep(NSArray<CLDStreakStickerCandidate *> *list) {
    static dispatch_queue_t q;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ q = dispatch_queue_create("skytok.stickers", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_BACKGROUND, 0)); });
    NSArray *all = [list copy];
    dispatch_async(q, ^{
        NSFileManager *fm = NSFileManager.defaultManager;
        NSMutableSet *there = [NSMutableSet setWithArray:[fm contentsOfDirectoryAtPath:CLDThumbDir() error:nil] ?: @[]];
        if (all.count > 1) {
            NSMutableSet *gone = [there mutableCopy];
            for (CLDStreakStickerCandidate *c in all) if (c.stickerID.length) [gone removeObject:CLDThumbName(c.stickerID)];
            if (gone.count > 40) for (NSString *n in gone) [fm removeItemAtPath:[CLDThumbDir() stringByAppendingPathComponent:n] error:nil];
        }
        int asked = 0;
        for (CLDStreakStickerCandidate *c in all) {
            if (!c.stickerID.length || [there containsObject:CLDThumbName(c.stickerID)] || !CLDStickerURLs(c, NO).count) continue;
            if (++asked > 40) break;
            dispatch_semaphore_t s = dispatch_semaphore_create(0);
            CLDLoadFrom(CLDStickerURLs(c, NO), ^(UIImage *img) {
                UIImage *small = img ? CLDStickerSmall(img) : nil;
                NSData *png = small ? UIImagePNGRepresentation(small) : nil;
                if (png.length) [png writeToFile:CLDThumbFile(c.stickerID) atomically:YES];
                dispatch_semaphore_signal(s);
            });
            dispatch_semaphore_wait(s, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(20 * NSEC_PER_SEC)));
        }
    });
}

// 2.1.14 (owner: «когда выбираешь стикер для продления огонька, к некоторым из них цвет акцента применяется»): the
// accent tint (CLDAccentTint.x) turns small one-colour pictures into accent icons and spares artwork by the names of the
// views it lies in. The cells were spared («Sticker»), the big preview on top was not: it now lies in a view so named.
@interface CLDStickerStage : UIView <CLDRethemed>
@end
@implementation CLDStickerStage { CAGradientLayer *_ground; }
- (void)cldRetheme {
    if (!CLDMd()) return;
    if (!_ground) { _ground = [CAGradientLayer layer]; [self.layer insertSublayer:_ground atIndex:0]; self.clipsToBounds = YES; }
    CLDTheme *t = CLDTheme.shared;
    _ground.colors = @[(id)[t role:CLDRolePreviewStart].CGColor, (id)[t role:CLDRolePreviewEnd].CGColor];
}
- (void)layoutSubviews { [super layoutSubviews]; _ground.frame = self.bounds; }
@end

@interface CLDStickerCell : UICollectionViewCell <CLDRethemed>
@property (nonatomic, strong) UIImageView *image;
@property (nonatomic, strong) UILabel *text;
@property (nonatomic, strong) UIImageView *tick;
@property (nonatomic, copy) NSString *url;
@property (nonatomic, strong) UIImageView *none;   // stands where a picture cannot be had
@property (nonatomic) BOOL lost;
@end
@implementation CLDStickerCell
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        CLDTheme *t = CLDTheme.shared;
        self.contentView.backgroundColor = t.surface2;
        self.contentView.layer.cornerRadius = 18;
        self.contentView.layer.cornerCurve = kCACornerCurveContinuous;
        _image = [[UIImageView alloc] initWithFrame:CGRectInset(self.contentView.bounds, 10, 10)];
        _image.contentMode = UIViewContentModeScaleAspectFit;
        _image.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self.contentView addSubview:_image];
        _text = [[UILabel alloc] initWithFrame:self.contentView.bounds];
        _text.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _text.textAlignment = NSTextAlignmentCenter;
        _text.font = [t menuTitleOfSize:22 weight:UIFontWeightBold];
        _text.textColor = t.textPrimary;
        [self.contentView addSubview:_text];
        _tick = [[UIImageView alloc] initWithImage:[UIImage cld_symbol:@"checkmark.circle.fill"]];
        _tick.tintColor = t.menuAccent;
        _tick.backgroundColor = t.bg;
        _tick.layer.cornerRadius = 10;
        _tick.frame = CGRectMake(f.size.width - 24, 4, 20, 20);
        [self.contentView addSubview:_tick];
        if (CLDMd()) {   // 23.12, the package's frame 19: the picture itself, the chosen one in a ring of 3 around it
            self.contentView.backgroundColor = UIColor.clearColor;
            self.contentView.layer.cornerRadius = 21;
            _image.frame = CGRectInset(self.contentView.bounds, 4, 4);
            _image.layer.cornerRadius = 17;
            _image.clipsToBounds = YES;
            _text.font = [t m3FontOfSize:22 wght:700];
            CLDWear(_text, -1, CLDRoleOnSurface);
        }
    }
    return self;
}
- (void)cldRetheme { [self setPicked:self.contentView.layer.borderWidth > 0]; self.lost = self.lost; }
- (void)setLost:(BOOL)lost {
    _lost = lost;
    if (lost && !_none) {
        _none = [[UIImageView alloc] initWithImage:[UIImage cld_symbol:@"face.smiling"]];
        _none.contentMode = UIViewContentModeScaleAspectFit;
        CGFloat side = 28, w = self.contentView.bounds.size.width, h = self.contentView.bounds.size.height;
        _none.frame = CGRectMake((w - side) / 2, (h - side) / 2, side, side);
        _none.autoresizingMask = UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin | UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
        [self.contentView addSubview:_none];
    }
    _none.hidden = !lost;
    CLDTheme *t = CLDTheme.shared;
    _none.tintColor = CLDMd() ? [t role:CLDRoleOnContainer] : t.textMuted;
    if (lost && CLDMd()) self.contentView.backgroundColor = [t role:CLDRoleContainerHigh];
}
- (void)setPicked:(BOOL)on {
    if (CLDMd()) {
        CLDTheme *t = CLDTheme.shared;
        self.contentView.layer.borderWidth = on ? 3 : 0;
        self.contentView.layer.borderColor = [t role:CLDRolePrimary].CGColor;
        self.contentView.backgroundColor = self.text.text.length || self.lost ? [t role:CLDRoleContainerHigh] : UIColor.clearColor;
        self.tick.hidden = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton | (on ? UIAccessibilityTraitSelected : 0);
        self.isAccessibilityElement = YES;
        return;
    }
    self.contentView.layer.borderWidth = on ? 2.5 : 0;
    self.contentView.layer.borderColor = CLDTheme.shared.menuAccent.CGColor;
    self.tick.hidden = !on;
}
@end

@interface CLDStickerPickerVC : UIViewController <UICollectionViewDataSource, UICollectionViewDelegate>
@property (nonatomic, copy) NSArray<CLDStreakStickerCandidate *> *items;
@property (nonatomic, copy) void (^onDone)(void);
@end
@implementation CLDStickerPickerVC {
    UICollectionView *_grid;
    UIImageView *_big;
    UILabel *_bigText, *_caption, *_hint;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    CLDTheme *t = CLDTheme.shared;
    self.view.backgroundColor = t.bg;
    UILabel *title = [UILabel new];
    title.text = CLDL(@"Что отправлять");
    title.font = [t menuTitleOfSize:22 weight:UIFontWeightBold];
    title.textColor = t.textPrimary;
    title.translatesAutoresizingMaskIntoConstraints = NO;
    UIView *stage = [CLDStickerStage new];
    stage.backgroundColor = t.surface;
    stage.layer.cornerRadius = 28;
    stage.layer.cornerCurve = kCACornerCurveContinuous;
    stage.translatesAutoresizingMaskIntoConstraints = NO;
    _big = [UIImageView new];
    _big.contentMode = UIViewContentModeScaleAspectFit;
    _big.translatesAutoresizingMaskIntoConstraints = NO;
    _bigText = [UILabel new];
    _bigText.font = [t menuTitleOfSize:40 weight:UIFontWeightBold];
    _bigText.textColor = t.textPrimary;
    _bigText.textAlignment = NSTextAlignmentCenter;
    _bigText.adjustsFontSizeToFitWidth = YES;
    _bigText.minimumScaleFactor = 0.4;
    _bigText.translatesAutoresizingMaskIntoConstraints = NO;
    _caption = [UILabel new];
    _caption.font = [t menuFontOfSize:13 weight:UIFontWeightMedium];
    _caption.textColor = t.textMuted;
    _caption.textAlignment = NSTextAlignmentCenter;
    _caption.translatesAutoresizingMaskIntoConstraints = NO;
    for (UIView *v in @[_big, _bigText, _caption]) [stage addSubview:v];
    UICollectionViewFlowLayout *lay = [UICollectionViewFlowLayout new];
    lay.minimumInteritemSpacing = 8;
    lay.minimumLineSpacing = 8;
    lay.sectionInset = UIEdgeInsetsMake(4, 16, 24, 16);
    _grid = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:lay];
    _grid.backgroundColor = UIColor.clearColor;
    _grid.dataSource = self;
    _grid.delegate = self;
    [_grid registerClass:CLDStickerCell.class forCellWithReuseIdentifier:@"s"];
    _grid.translatesAutoresizingMaskIntoConstraints = NO;
    _hint = [UILabel new];
    _hint.numberOfLines = 0;
    _hint.font = [t menuFontOfSize:14 weight:UIFontWeightRegular];
    _hint.textColor = t.textMuted;
    _hint.textAlignment = NSTextAlignmentCenter;
    _hint.text = CLDL(@"Избранных стикеров пока нет. Открой стикеры в любом чате TikTok один раз, и избранные появятся здесь сами.");
    _hint.translatesAutoresizingMaskIntoConstraints = NO;
    for (UIView *v in @[title, stage, _grid, _hint]) [self.view addSubview:v];
    if (CLDMd()) {
        CLDM3HeadWords(title, nil);
        CLDWear(self.view, CLDRoleSheet, -1);
        stage.backgroundColor = UIColor.clearColor;
        stage.layer.cornerRadius = 24;
        [(CLDStickerStage *)stage cldRetheme];
        _bigText.font = [t m3FontOfSize:40 wght:700];
        CLDWear(_bigText, -1, CLDRoleOnSurface);
        _caption.font = [t m3FontOfSize:13.5 wght:500];
        CLDWear(_caption, -1, CLDRoleOnContainer);
        _hint.font = [t m3FontOfSize:13.5 wght:420];
        CLDWear(_hint, -1, CLDRoleSecondaryText);
        lay.minimumInteritemSpacing = lay.minimumLineSpacing = 4;
        lay.sectionInset = UIEdgeInsetsMake(4, 12, 24, 12);
        CLDHostThemeKeep(self.view);
    }
    UILayoutGuide *g = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [title.topAnchor constraintEqualToAnchor:g.topAnchor constant:22],
        [title.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:20],
        [stage.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:14],
        [stage.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:16],
        [stage.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-16],
        [stage.heightAnchor constraintEqualToConstant:170],
        [_big.centerXAnchor constraintEqualToAnchor:stage.centerXAnchor],
        [_big.topAnchor constraintEqualToAnchor:stage.topAnchor constant:16],
        [_big.widthAnchor constraintEqualToConstant:110],
        [_big.heightAnchor constraintEqualToConstant:110],
        [_bigText.centerXAnchor constraintEqualToAnchor:_big.centerXAnchor],
        [_bigText.centerYAnchor constraintEqualToAnchor:_big.centerYAnchor],
        [_bigText.widthAnchor constraintEqualToAnchor:stage.widthAnchor constant:-40],
        [_caption.topAnchor constraintEqualToAnchor:_big.bottomAnchor constant:10],
        [_caption.leadingAnchor constraintEqualToAnchor:stage.leadingAnchor constant:16],
        [_caption.trailingAnchor constraintEqualToAnchor:stage.trailingAnchor constant:-16],
        [_grid.topAnchor constraintEqualToAnchor:stage.bottomAnchor constant:16],
        [_grid.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_grid.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_grid.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [_hint.topAnchor constraintEqualToAnchor:stage.bottomAnchor constant:120],
        [_hint.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:32],
        [_hint.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-32],
    ]];
    [self showChoice];
    __weak typeof(self) ws = self;
    [CLDStreak.shared loadFavoritesWithCompletion:^{ ws.items = CLDStreak.shared.ownStickers; [ws reload]; }];
}
- (void)reload { [_grid reloadData]; [self showChoice]; }
- (BOOL)textChosen { return CLDStreak.shared.contentType != CLDStreakContentTypeSticker; }
- (CLDStreakStickerCandidate *)chosen {
    if ([self textChosen]) return nil;
    for (CLDStreakStickerCandidate *c in self.items) if ([c.stickerID isEqualToString:CLDStreak.shared.selectedStickerID]) return c;
    return nil;
}
// The stage: what will actually be sent.
- (void)showChoice {
    _hint.hidden = self.items.count > 0;
    CLDStreakStickerCandidate *c = [self chosen];
    if (!c) {
        _big.image = nil;
        NSString *txt = CLDStreak.shared.customText.length ? CLDStreak.shared.customText : @"🔥";
        _bigText.text = [txt componentsSeparatedByString:@"|"].firstObject;
        _caption.text = CLDL(@"Будет отправлен текст");
        return;
    }
    _bigText.text = nil;
    _caption.text = c.displayName.length ? c.displayName : CLDL(@"Будет отправлен этот стикер");
    __weak UIImageView *wb = _big;
    NSString *sid = c.stickerID;
    CLDLoadSticker(c, YES, ^(UIImage *img) { if ([[self chosen].stickerID isEqualToString:sid]) wb.image = img; });
}
- (NSInteger)collectionView:(UICollectionView *)cv numberOfItemsInSection:(NSInteger)s { return (NSInteger)self.items.count + 1; }
- (CGSize)collectionView:(UICollectionView *)cv layout:(UICollectionViewLayout *)l sizeForItemAtIndexPath:(NSIndexPath *)ip {
    CGFloat w = CLDMd() ? floor((cv.bounds.size.width - 24 - 4 * 3) / 4) : floor((cv.bounds.size.width - 32 - 8 * 3) / 4);
    return CGSizeMake(w, w);
}
- (UICollectionViewCell *)collectionView:(UICollectionView *)cv cellForItemAtIndexPath:(NSIndexPath *)ip {
    CLDStickerCell *cell = [cv dequeueReusableCellWithReuseIdentifier:@"s" forIndexPath:ip];
    cell.tick.frame = CGRectMake(cell.bounds.size.width - 24, 4, 20, 20);
    cell.lost = NO;
    if (ip.item == 0) {
        cell.image.image = nil;
        cell.text.text = CLDL(@"Аа");
        cell.url = nil;
        [cell setPicked:[self textChosen]];
        cell.accessibilityLabel = CLDL(@"Текст");
        return cell;
    }
    CLDStreakStickerCandidate *c = self.items[(NSUInteger)ip.item - 1];
    cell.text.text = nil;
    cell.image.image = nil;
    NSString *url = c.stickerID.length ? c.stickerID : (c.staticURL.length ? c.staticURL : c.animateURL);
    cell.url = url;
    __weak CLDStickerCell *wc = cell;
    CLDLoadSticker(c, NO, ^(UIImage *img) { if ([wc.url isEqualToString:url]) { wc.image.image = img; wc.lost = !img; } });
    [cell setPicked:![self textChosen] && [c.stickerID isEqualToString:CLDStreak.shared.selectedStickerID]];
    cell.accessibilityLabel = c.displayName.length ? c.displayName : CLDL(@"Стикер");
    return cell;
}
- (void)collectionView:(UICollectionView *)cv didSelectItemAtIndexPath:(NSIndexPath *)ip {
    CLDHapticSelect();
    if (ip.item == 0) {
        CLDStreak.shared.contentType = CLDStreakContentTypeText;
        __weak typeof(self) ws = self;
        __weak UICollectionView *wcv = cv;
        [CLDSheet showTextFieldFrom:self title:CLDL(@"Текст огонька") placeholder:CLDL(@"варианты через |, выбирается случайный")
                               text:[CLDSettings.shared objectForKey:@"streak.text"] onDone:^(NSString *text) {
            NSString *t = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            [CLDSettings.shared setObject:(t.length ? t : @"🔥") forKey:@"streak.text"];
            [wcv reloadData];
            [ws showChoice];
        }];
    } else {
        CLDStreak.shared.selectedStickerID = self.items[(NSUInteger)ip.item - 1].stickerID;
        CLDStreak.shared.contentType = CLDStreakContentTypeSticker;
    }
    [cv reloadData];
    [self showChoice];
    if (CLDMenuCalm()) return;
    // the stage answers with a small bounce: this is now what goes out
    _big.transform = CGAffineTransformMakeScale(0.85, 0.85);
    _bigText.transform = _big.transform;
    [UIView animateWithDuration:0.4 delay:0 usingSpringWithDamping:0.55 initialSpringVelocity:0.6 options:0 animations:^{
        self->_big.transform = CGAffineTransformIdentity;
        self->_bigText.transform = CGAffineTransformIdentity;
    } completion:nil];
}
- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    if (self.onDone) self.onDone();
}
@end

// 23.12, the package's frame 19: the first eight favourites on the streak's own page; one tap chooses. All of them and the
// text are behind «Что отправлять».
@interface CLDStickerCard : UIView <CLDRethemed>
@property (nonatomic, copy) void (^onChange)(void);
@end
@implementation CLDStickerCard {
    UILabel *_head;
    NSArray<CLDStreakStickerCandidate *> *_items;
    NSArray<CLDStickerCell *> *_cells;
    NSLayoutConstraint *_tall;
    UILabel *_why;   // under the cells when some picture is missing: what brings it back
}
- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.layer.cornerRadius = 24;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    CLDWear(self, CLDRoleContainer, -1);
    _head = [UILabel new];
    _head.text = CLDL(@"Стикеры");
    _head.font = [CLDTheme.shared m3FontOfSize:16 wght:700];
    _head.accessibilityTraits = UIAccessibilityTraitHeader;
    CLDWear(_head, -1, CLDRolePrimary);
    [self addSubview:_head];
    _tall = [self.heightAnchor constraintEqualToConstant:0];
    _tall.active = YES;
    [self fill];
    __weak typeof(self) ws = self;
    [CLDStreak.shared loadFavoritesWithCompletion:^{ dispatch_async(dispatch_get_main_queue(), ^{ [ws fill]; }); }];
    return self;
}
- (void)cldRetheme {}
- (void)tellLost {
    if (_why) return;
    _why = [UILabel new];
    _why.text = CLDL(@"Откройте стикеры в любом чате, и картинки появятся здесь. Отправка работает и без них.");
    _why.numberOfLines = 0;
    _why.font = [CLDTheme.shared m3FontOfSize:13.5 wght:420];
    CLDWear(_why, -1, CLDRoleSecondaryText);
    [self addSubview:_why];
    [self setNeedsLayout];
}
- (void)fill {
    NSArray<CLDStreakStickerCandidate *> *all = CLDStreak.shared.ownStickers;
    NSArray *now = [all subarrayWithRange:NSMakeRange(0, MIN((NSUInteger)8, all.count))];
    NSString *worn = CLDStreak.shared.selectedStickerID;
    // the chosen one is among them even when it stands further in the list
    if (worn.length && ![[now valueForKey:@"stickerID"] containsObject:worn])
        for (CLDStreakStickerCandidate *c in all) if ([c.stickerID isEqualToString:worn]) { now = [@[c] arrayByAddingObjectsFromArray:[now subarrayWithRange:NSMakeRange(0, MIN((NSUInteger)7, now.count))]]; break; }
    self.hidden = now.count == 0;
    if (![[now valueForKey:@"stickerID"] isEqual:[_items valueForKey:@"stickerID"]]) {
        [_cells makeObjectsPerformSelector:@selector(removeFromSuperview)];
        [_why removeFromSuperview];
        _why = nil;
        _items = now;
        NSMutableArray *cells = [NSMutableArray array];
        for (NSUInteger i = 0; i < now.count; i++) {
            CLDStreakStickerCandidate *c = now[i];
            CLDStickerCell *cell = [[CLDStickerCell alloc] initWithFrame:CGRectMake(0, 0, 84, 84)];
            cell.accessibilityLabel = c.displayName.length ? c.displayName : [NSString stringWithFormat:@"%@ %lu", CLDL(@"Стикер"), (unsigned long)i + 1];
            __weak CLDStickerCell *wc = cell;
            __weak typeof(self) ws = self;
            CLDLoadSticker(c, NO, ^(UIImage *img) { wc.image.image = img; wc.lost = !img; if (!img) [ws tellLost]; });
            UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped:)];
            [cell addGestureRecognizer:tap];
            [self addSubview:cell];
            [cells addObject:cell];
        }
        _cells = cells;
    }
    [self mark];
    [self setNeedsLayout];
}
- (void)mark {
    BOOL sticker = CLDStreak.shared.contentType == CLDStreakContentTypeSticker;
    for (NSUInteger i = 0; i < _cells.count; i++) [_cells[i] setPicked:sticker && [_items[i].stickerID isEqualToString:CLDStreak.shared.selectedStickerID]];
}
- (void)tapped:(UITapGestureRecognizer *)g {
    NSUInteger i = [_cells indexOfObject:(CLDStickerCell *)g.view];
    if (i == NSNotFound) return;
    CLDHapticSelect();
    CLDStreak.shared.selectedStickerID = _items[i].stickerID;
    CLDStreak.shared.contentType = CLDStreakContentTypeSticker;
    [self mark];
    if (self.onChange) self.onChange();
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width, head = round(24 * MAX(1, CLDMenuTextScale()));
    _head.frame = CGRectMake(16, 13, W - 32, head);
    // four in a line: 76 pictures and 8 between them at 360
    CGFloat step = (W - 32 + 8) / 4, side = step - 8, y = 13 + head + 9;
    for (NSUInteger i = 0; i < _cells.count; i++)
        _cells[i].frame = CGRectMake(16 - 4 + (i % 4) * step, y + (i / 4) * (side + 10), side + 8, side + 8);
    CGFloat rows = (_cells.count + 3) / 4, H = _cells.count ? y + rows * (side + 10) + 13 : 0;
    if (_why && _cells.count) {
        CGFloat h = ceil([_why sizeThatFits:CGSizeMake(W - 32, CGFLOAT_MAX)].height);
        _why.frame = CGRectMake(16, H - 5, W - 32, h);
        H += h + 11;
    }
    if (fabs(_tall.constant - H) > 0.5) _tall.constant = H;
}
@end
UIView *CLDStickerCardMake(void (^changed)(void)) {
    CLDStickerCard *c = [[CLDStickerCard alloc] initWithFrame:CGRectMake(0, 0, 360, 0)];
    c.onChange = changed;
    return c;
}

void CLDShowStickerPicker(UIViewController *host, void (^done)(void)) {
    CLDStickerPickerVC *vc = [CLDStickerPickerVC new];
    vc.items = CLDStreak.shared.ownStickers;
    vc.onDone = done;
    vc.modalPresentationStyle = UIModalPresentationPageSheet;
    if (@available(iOS 15.0, *)) {
        UISheetPresentationController *sh = vc.sheetPresentationController;
        sh.detents = @[UISheetPresentationControllerDetent.mediumDetent, UISheetPresentationControllerDetent.largeDetent];
        sh.prefersGrabberVisible = YES;
        sh.preferredCornerRadius = CLDMd() ? 30 : 32;
    }
    UIViewController *top = host;
    while (top.presentedViewController) top = top.presentedViewController;
    [top presentViewController:vc animated:YES completion:nil];
}
