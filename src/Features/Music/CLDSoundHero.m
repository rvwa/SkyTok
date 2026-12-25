// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// The head of TikTok's sound page (25.12, the owner's drawing): the cover as a banner, what plays, the card with the wave.
#import "CLDSoundHero.h"
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDM3Motion.h"
#import "CLDTheme.h"
#import "CLDTouch.h"
#import "CLDLoc.h"
#import "CLDLogger.h"
#import "CLDSafeKV.h"

NSString *CLDMusicTrackKey(NSDictionary *t);                             // CLDMusicHub.m
NSDictionary *CLDMusicTrackFromMusicModel(id music);
NSString *CLDMusicBigCover(id music);
BOOL CLDMusicLiked(NSDictionary *t);
void CLDMusicToggleLike(NSDictionary *t, UIViewController *host);
void CLDMusicCoverFor(NSDictionary *track, void (^done)(UIImage *img));  // CLDProfileMusic.m
UIFont *CLDMusicFont(CGFloat size, UIFontWeight weight);
void CLDMusicPlayList(NSArray<NSDictionary *> *tracks, NSInteger index, NSString *from);
NSDictionary *CLDMusicNow(void);
BOOL CLDMusicIsPlaying(void);
BOOL CLDMusicIsLoading(void);
BOOL CLDMusicIsBusy(void);
void CLDMusicToggleNow(void);
void CLDMusicSeekNow(double fraction);
void CLDMusicTimes(double *cur, double *dur);
void CLDMusicOpenFull(UIViewController *host);
void CLDMusicPutOnProfile(UIViewController *host, NSDictionary *track);
NSString *CLDShortCount(long long n);                                    // CLDVideoStats.m

typedef struct { BOOL playing, busy, idle; double now, all; } CLDHeard;

static const CGFloat kWords = 62, kSide = 10;
// The words end 205 pt from the screen's top, as drawn. TikTok has two layouts of this page: in the older one its list begins
// under the navigation bar, in the simplified one («v2») at the screen's very top (Saved 338251: there the words lay over the
// clock and TikTok's buttons).
static CGFloat WordsTop(void) {
    static CGFloat bar = 0;
    if (bar <= 0) for (UIWindow *w in UIApplication.sharedApplication.windows) bar = MAX(bar, w.safeAreaInsets.top);
    static id policy;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        Class c = objc_getClass("_TtC26TikTokDetailCollectionImpl20TTKMDPSimplifyPolicy");
        if ([c respondsToSelector:@selector(shared)]) policy = ((id (*)(id, SEL))objc_msgSend)(c, @selector(shared));
        CLDLog(@"sound page: the simplified layout %@", [policy respondsToSelector:@selector(v2Enabled)] ? @"can be asked" : @"is not there");
    });
    BOOL full = [policy respondsToSelector:@selector(v2Enabled)] && ((BOOL (*)(id, SEL))objc_msgSend)(policy, @selector(v2Enabled));
    return full ? MAX(142, bar + 44 + 12) : MAX(36, 142 - (bar + 44));
}

// «667,1 тыс. публикаций»
static NSString *CLDPosts(long long n) {
    if (n <= 0) return nil;
    long m10 = n % 10, m100 = n % 100;
    BOOL slavic = ![CLDLang() isEqualToString:@"en"] && n < 10000;
    BOOL one = slavic ? m10 == 1 && m100 != 11 : n == 1, few = slavic && m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14);
    return [NSString stringWithFormat:one ? CLDL(@"%@ публикация") : few ? CLDL(@"%@ публикации") : CLDL(@"%@ публикаций"), CLDShortCount(n)];
}

@interface CLDSoundHero () <UIContextMenuInteractionDelegate, UIGestureRecognizerDelegate>
@end
@implementation CLDSoundHero {
    NSDictionary *_track;
    UILabel *_count, *_author;
    CLDRunLabel *_title;
    CLDCookieButton *_play;
    CLDWaveCard *_card;
    CLDLinkButton *_save, *_love;
    NSTimer *_timer;
    double _from;                 // where the player is to begin once it has the sound, 0…1; 0: nothing asked
    CFTimeInterval _savedAt;      // «Сохранить» was just pressed: TikTok answers a moment later
    BOOL _savedNow, _risen;
    NSString *_coverAsked;        // the picture's address the banner was filled from, or is being
    BOOL _own;                    // the banner has the sound's own picture, not one borrowed from TikTok's views
}
+ (CGFloat)height { return WordsTop() + kWords + 8 + 108 + 10; }
- (CGFloat)foot { return WordsTop() + kWords + 5; }
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        _banner = [CLDCoverBanner new];
        _banner.words = kWords;
        _count = [UILabel new]; _count.font = CLDMusicFont(12, UIFontWeightRegular);
        _title = [CLDRunLabel new]; _title.font = CLDMusicFont(24, UIFontWeightHeavy);
        _title.accessibilityTraits = UIAccessibilityTraitHeader;
        _author = [UILabel new]; _author.font = CLDMusicFont(17, UIFontWeightRegular);
        _author.isAccessibilityElement = YES;
        _author.accessibilityTraits = UIAccessibilityTraitButton;
        _author.userInteractionEnabled = YES;
        [_author addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(authorTap)]];
        _play = [CLDCookieButton new];
        [_play addTarget:self action:@selector(playTap) forControlEvents:UIControlEventTouchUpInside];
        [_play addInteraction:[[UIContextMenuInteraction alloc] initWithDelegate:self]];
        _card = [CLDWaveCard new];
        __weak CLDSoundHero *ws = self;
        _card.bar.onSeek = ^(double at) { [ws seek:at]; };
        _save = [[CLDLinkButton alloc] initWithTitle:CLDL(@"Сохранить") symbol:@"bookmark"];
        [_save addTarget:self action:@selector(saveTap) forControlEvents:UIControlEventTouchUpInside];
        _love = [[CLDLinkButton alloc] initWithTitle:CLDL(@"В любимое") symbol:@"heart"];
        [_love addTarget:self action:@selector(loveTap) forControlEvents:UIControlEventTouchUpInside];
        _card.row = @[_save, _love];
        for (UIView *v in @[_count, _title, _author, _play, _card]) [self addSubview:v];
        UITapGestureRecognizer *open = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(openTap)];
        open.delegate = self;
        [self addGestureRecognizer:open];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:@"CLDMusicChanged" object:nil];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:@"CLDMusicLibChanged" object:nil];
        [self paint];
    }
    return self;
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; [_timer invalidate]; }
- (void)didMoveToWindow {
    [super didMoveToWindow];
    [_timer invalidate]; _timer = nil;
    if (!self.window) return;
    __weak CLDSoundHero *ws = self;
    _timer = [NSTimer timerWithTimeInterval:0.5 repeats:YES block:^(NSTimer *t) { if (!ws) [t invalidate]; else [ws refresh]; }];
    _timer.tolerance = 0.05;
    [NSRunLoop.mainRunLoop addTimer:_timer forMode:NSRunLoopCommonModes];
    [self paint];
    [self refresh];
    if (!_risen) { _risen = YES; CLDRiseIn(@[_count, _title, _author, _play, _card], 18); }
}
- (void)traitCollectionDidChange:(UITraitCollection *)was {
    [super traitCollectionDidChange:was];
    if (was.userInterfaceStyle != self.traitCollection.userInterfaceStyle) [self paint];
}
- (void)paint {
    BOOL dark = (self.page ?: self).traitCollection.userInterfaceStyle != UIUserInterfaceStyleLight;
    _look = [CLDPlayerLook dark:dark seed:nil];
    _count.textColor = _look.text;
    _title.color = _author.textColor = _look.text;
    [_play wear:_look];
    [_card wear:_look];
    _banner.over = _look.over;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width, y = WordsTop(), cookie = 52, right = W - kSide - cookie, w = right - 12 - kSide;
    _count.frame = CGRectMake(kSide, y, w, 15);
    _title.frame = CGRectMake(kSide, y + 13, w, 30);
    _author.frame = CGRectMake(kSide, y + 41, MIN(w, ceil([_author sizeThatFits:CGSizeMake(w, 21)].width) + 8), 21);
    _play.frame = CGRectMake(right, y + 4, cookie, cookie);
    _card.frame = CGRectMake(kSide, y + kWords + 8, W - kSide * 2, 108);
}

#pragma mark what it shows

- (void)setModel:(id)model {
    if (model == _model) return;
    _model = model;
    NSDictionary *t = CLDMusicTrackFromMusicModel(model);
    if (!t) return;
    BOOL other = ![CLDMusicTrackKey(t) isEqualToString:CLDMusicTrackKey(_track) ?: @""];
    _track = t;
    _title.text = t[@"title"];
    _author.text = t[@"artist"];
    _author.accessibilityLabel = t[@"artist"];
    [self setNeedsLayout];
    if (other) {
        _from = 0; _savedAt = 0;
        _own = NO; _coverAsked = nil;
        [_banner setPicture:nil animated:YES];
    }
    // the page opens with a model made of what the video knew; the whole one, with the pictures, comes later under the same key
    NSString *key = CLDMusicTrackKey(t), *big = CLDMusicBigCover(model), *ask = big ?: t[@"cover"];
    if (!ask.length || [ask isEqualToString:_coverAsked ?: @""]) { [self refresh]; return; }
    _coverAsked = ask;
    __weak CLDSoundHero *ws = self;
    void (^put)(UIImage *) = ^(UIImage *img) {
        CLDSoundHero *me = ws;
        if (!me || !img || ![CLDMusicTrackKey(me->_track) isEqualToString:key]) return;
        me->_own = YES;
        [me->_banner setPicture:img animated:YES];
    };
    CLDMusicCoverFor(t, ^(UIImage *img) {
        put(img);
        if (!big.length || [big isEqualToString:t[@"cover"] ?: @""]) return;
        NSMutableDictionary *wide = [t mutableCopy];
        wide[@"cover"] = big;
        CLDMusicCoverFor(wide, put);
    });
    [self refresh];
}
// A sound made of someone's video has no cover of its own: TikTok shows its author's picture. Until ours has come, and where
// there is none, the banner takes what TikTok itself has put on the page.
- (void)borrowTheirs {
    if (_own) return;
    id info = CLDSafeKV(self.page, @"basicInfoView");
    for (NSString *k in @[@"v2PUGCAvatarImageView", @"coverImageView"]) {
        UIImageView *v = CLDSafeKV(info, k);
        if (![v isKindOfClass:UIImageView.class] || !v.image || v.hidden) continue;
        UIImage *img = v.image;
        if (img.CGImage && img != _banner.picture && img.size.width >= 24) [_banner setPicture:img animated:YES];
        return;
    }
}
- (BOOL)mine {
    NSString *k = CLDMusicTrackKey(_track);
    return k.length && [CLDMusicTrackKey(CLDMusicNow()) isEqualToString:k];
}
- (BOOL)ours { return [self mine] && (CLDMusicIsPlaying() || CLDMusicIsLoading()); }
- (void)handOver { if (CLDMusicIsPlaying()) CLDMusicToggleNow(); }
- (id)theirs {   // TikTok's own player of this page
    id p = CLDSafeKV(self.page, @"audioPlayer");
    return [p respondsToSelector:@selector(pause)] ? p : nil;
}
static double Number(id o, NSString *key) {
    id v = CLDSafeKV(o, key);
    double d = [v respondsToSelector:@selector(doubleValue)] ? [v doubleValue] : 0;
    return isfinite(d) && d > 0 ? d : 0;
}
- (CLDHeard)heard {
    CLDHeard h = {0};
    double track = [_track[@"dur"] doubleValue];
    if ([self mine]) {
        CLDMusicTimes(&h.now, &h.all);
        h.playing = CLDMusicIsPlaying();
        h.busy = CLDMusicIsBusy();
        h.idle = h.all <= 0;
    } else {
        id p = [self theirs];
        h.playing = [CLDSafeKV(p, @"isPlaying") boolValue];
        h.now = Number(p, @"currentPlayTime");
        h.all = Number(p, @"duration");
        h.idle = !h.playing && h.now < 0.05;
    }
    if (h.all <= 0) h.all = track;
    if (h.all > 0) h.now = MIN(h.now, h.all);
    return h;
}
- (void)refresh {
    if (!_track) return;
    CLDHeard h = [self heard];
    if (_from > 0 && [self mine] && h.all > 0 && !h.busy) { double at = _from; _from = 0; CLDMusicSeekNow(at); h.now = at * h.all; }
    [_card showTime:h.now of:h.all playing:h.playing idle:h.idle];
    [_play setPlaying:h.playing || h.busy animated:YES];
    _play.busy = h.busy;
    // TikTok's own words for the number of posts, in its language and its short form
    UILabel *n = CLDSafeKV(CLDSafeKV(CLDSafeKV(self.page, @"basicInfoView"), @"rightView"), @"userCountView");
    NSString *posts = [n isKindOfClass:UILabel.class] ? n.text ?: n.attributedText.string : nil;
    if (!posts.length) posts = CLDPosts([CLDSafeKV(_model, @"userCount") longLongValue]);   // the simplified page leaves it out for people's own sounds
    if (posts.length && ![posts isEqualToString:_count.text ?: @""]) _count.text = posts;
    [self borrowTheirs];
    BOOL saved = [CLDSafeKV(_model, @"collectStat") integerValue] == 1;
    if (CACurrentMediaTime() - _savedAt < 1.6) saved = _savedNow;
    [_save setTitle:saved ? CLDL(@"Сохранено") : CLDL(@"Сохранить") symbol:saved ? @"bookmark.fill" : @"bookmark" on:saved animated:YES];
    BOOL loved = CLDMusicLiked(_track);
    [_love setTitle:loved ? CLDL(@"В любимом") : CLDL(@"В любимое") symbol:loved ? @"heart.fill" : @"heart" on:loved animated:YES];
}

#pragma mark what it does

- (UIViewController *)host {
    UIViewController *top = self.window.rootViewController;
    while (top.presentedViewController) top = top.presentedViewController;
    return top;
}
- (UIResponder *)screen {   // TikTok's page
    for (UIResponder *r = self.nextResponder; r; r = r.nextResponder) if ([r respondsToSelector:@selector(onCollectionBtnClicked:)]) return r;
    return nil;
}
- (void)startAt:(double)from {
    @try { [[self theirs] pause]; } @catch (__unused NSException *e) {}
    _from = from > 0.01 && from < 0.98 ? from : 0;
    CLDMusicPlayList(@[_track], 0, @"sound page");
    CLDLog(@"sound page: plays «%@» from %.2f", _track[@"title"] ?: @"", _from);
}
// One sound, whoever plays it: TikTok's own preview pauses under this button, and the mod's player goes on from its place.
- (void)playTap {
    if (!_track) return;
    CLDHapticLight();
    [_play press];
    if ([self mine]) CLDMusicToggleNow();
    else {
        CLDHeard h = [self heard];
        if (h.playing) { @try { [[self theirs] pause]; } @catch (__unused NSException *e) {} }
        else [self startAt:h.all > 0 ? h.now / h.all : 0];
    }
    [self refresh];
}
- (void)seek:(double)at {
    if ([self mine]) { CLDMusicSeekNow(at); return; }
    CLDHeard h = [self heard];
    id p = [self theirs];
    if (h.playing && h.all > 0 && [p respondsToSelector:@selector(seekToTime:)]) {
        @try { ((void (*)(id, SEL, double))objc_msgSend)(p, @selector(seekToTime:), at * h.all); } @catch (__unused NSException *e) {}
    } else [self startAt:at];
}
- (void)by:(double)secs {
    CLDHeard h = [self heard];
    if (h.all > 0) [self seek:MAX(0, MIN(0.99, (h.now + secs) / h.all))];
    [self refresh];
}
static BOOL Answers(UIControl *b) {
    return [b isKindOfClass:UIControl.class] && b.allTargets.count && (b.allControlEvents & UIControlEventTouchUpInside);
}
- (void)saveTap {
    CLDHapticSelect();
    _savedNow = !_save.on;
    _savedAt = CACurrentMediaTime();
    id row = CLDSafeKV(self.page, @"mainOperationView");
    UIControl *b = CLDSafeKV(CLDSafeKV(row, @"entryAndFavoriteView"), @"collectBtn");
    if (!Answers(b)) b = CLDSafeKV(row, @"collectBtn");
    UIResponder *vc = [self screen];
    if (Answers(b)) [b sendActionsForControlEvents:UIControlEventTouchUpInside];
    else if (vc) ((void (*)(id, SEL, id))objc_msgSend)(vc, @selector(onCollectionBtnClicked:), nil);
    else { _savedAt = 0; CLDLog(@"sound page: TikTok's favourites button was not found"); }
    [self refresh];
}
- (void)loveTap {
    CLDHapticSelect();
    CLDMusicToggleLike(_track, [self host]);
    [self refresh];
}
- (void)authorTap {
    id who = CLDSafeKV(CLDSafeKV(CLDSafeKV(self.page, @"basicInfoView"), @"rightView"), @"authorView");
    NSArray *artists = CLDSafeKV(who, @"artists");
    UIResponder *vc = [self screen];
    @try {
        if ([artists isKindOfClass:NSArray.class] && artists.count && [who respondsToSelector:@selector(p_handleContentTap)])
            ((void (*)(id, SEL))objc_msgSend)(who, @selector(p_handleContentTap));
        else if ([vc respondsToSelector:@selector(ownerArrowClick)]) ((void (*)(id, SEL))objc_msgSend)(vc, @selector(ownerArrowClick));
    } @catch (NSException *e) { CLDLog(@"sound page: the author did not open: %@", e.reason); }
}
// the cover opens the whole player; its own controls keep their touches
- (BOOL)gestureRecognizer:(__unused UIGestureRecognizer *)g shouldReceiveTouch:(UITouch *)t {
    return [t locationInView:self].y < self.foot && t.view != _author && ![t.view isDescendantOfView:_play];
}
- (void)openTap { [self openFull]; }
- (void)openFull {
    if (!_track) return;
    if (![self mine]) { CLDHeard h = [self heard]; [self startAt:h.all > 0 ? h.now / h.all : 0]; }
    CLDMusicOpenFull([self host]);
}
- (UIContextMenuConfiguration *)contextMenuInteraction:(__unused UIContextMenuInteraction *)i configurationForMenuAtLocation:(__unused CGPoint)at {
    __weak CLDSoundHero *ws = self;
    UIAction *(^one)(NSString *, NSString *, void (^)(CLDSoundHero *)) = ^UIAction *(NSString *title, NSString *glyph, void (^run)(CLDSoundHero *)) {
        return [UIAction actionWithTitle:title image:[UIImage systemImageNamed:glyph] identifier:nil handler:^(__unused UIAction *a) { if (ws) run(ws); }];
    };
    NSMutableArray *all = [@[
        one(CLDL(@"Весь плеер"), @"arrow.up.left.and.arrow.down.right", ^(CLDSoundHero *me) { [me openFull]; }),
        one(CLDL(@"В профиль"), @"person.crop.circle", ^(CLDSoundHero *me) { CLDMusicPutOnProfile([me host], me->_track); }),
        one(CLDL(@"Назад на 10 секунд"), @"gobackward.10", ^(CLDSoundHero *me) { [me by:-10]; }),
        one(CLDL(@"Вперёд на 10 секунд"), @"goforward.10", ^(CLDSoundHero *me) { [me by:10]; }),
    ] mutableCopy];
    UIButton *out = CLDSafeKV(CLDSafeKV(CLDSafeKV(self.page, @"mainOperationView"), @"entryAndFavoriteView"), @"musicPlatformPlayBtn");
    NSString *name = [out isKindOfClass:UIButton.class] ? out.currentTitle ?: out.titleLabel.text : nil;
    if (name.length && !out.hidden && Answers(out))   // TikTok's «слушать в Apple Music / Spotify»
        [all addObject:one(name, @"arrow.up.forward.app", ^(__unused CLDSoundHero *me) { [out sendActionsForControlEvents:UIControlEventTouchUpInside]; })];
    return [UIContextMenuConfiguration configurationWithIdentifier:nil previewProvider:nil actionProvider:^UIMenu *(__unused NSArray *s) { return [UIMenu menuWithTitle:@"" children:all]; }];
}
- (UITargetedPreview *)shapeOnly {
    UIPreviewParameters *p = [UIPreviewParameters new];
    p.backgroundColor = UIColor.clearColor;
    p.shadowPath = [UIBezierPath bezierPath];
    return [[UITargetedPreview alloc] initWithView:_play parameters:p];
}
- (UITargetedPreview *)contextMenuInteraction:(__unused UIContextMenuInteraction *)i previewForHighlightingMenuWithConfiguration:(__unused UIContextMenuConfiguration *)c { return self.window ? [self shapeOnly] : nil; }
- (UITargetedPreview *)contextMenuInteraction:(__unused UIContextMenuInteraction *)i previewForDismissingMenuWithConfiguration:(__unused UIContextMenuConfiguration *)c { return self.window ? [self shapeOnly] : nil; }
@end
