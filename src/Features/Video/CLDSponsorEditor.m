// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "../../UI/Components/CLDGlyph.h"
#import "CLDSponsorEditor.h"
#import <AVFoundation/AVFoundation.h>
#import "CLDTheme.h"
#import "CLDLoc.h"
#import "CLDDownloader.h"

static NSString *CLDSBUA(void) {
    // TikTok's CDN answers its own app: the same user agent as TikTok's player (as CLDProfileBannerPlay)
    return [NSString stringWithFormat:@"com.zhiliaoapp.musically/%@ (iPhone; iOS %@; Scale/3.00)",
            NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"] ?: @"48.2.0", UIDevice.currentDevice.systemVersion];
}

NSURL *CLDSponsorStreamOf(id aweme) {
    NSString *u = nil;
    @try {
        id video = [aweme valueForKey:@"video"];
        for (NSString *k in @[@"playURL", @"h264URL", @"playLowBitURL"]) {
            id m = [video respondsToSelector:NSSelectorFromString(k)] ? [video valueForKey:k] : nil;
            for (NSString *lk in @[@"originURLList", @"URLList"]) {
                id l = [m respondsToSelector:NSSelectorFromString(lk)] ? [m valueForKey:lk] : nil;
                if ([l isKindOfClass:NSArray.class]) for (id x in l) if ([x isKindOfClass:NSString.class] && [x hasPrefix:@"http"]) { u = x; break; }
                if (u) break;
            }
            if (u) break;
        }
    } @catch (__unused NSException *e) {}
    if (!u) @try { u = [CLDDownloader noWatermarkURLForAweme:aweme]; } @catch (__unused NSException *e) {}
    return [u hasPrefix:@"http"] ? [NSURL URLWithString:u] : nil;
}

static NSString *CLDSBClock(double t) { t = MAX(0, t); return [NSString stringWithFormat:@"%d:%02d", (int)t / 60, (int)t % 60]; }

// A handle VoiceOver can move a second at a time
@interface CLDSBHandle : UIView
@property (nonatomic, copy) void (^nudge)(int by);
@end
@implementation CLDSBHandle
- (UIAccessibilityTraits)accessibilityTraits { return UIAccessibilityTraitAdjustable; }
- (void)accessibilityIncrement { if (self.nudge) self.nudge(1); }
- (void)accessibilityDecrement { if (self.nudge) self.nudge(-1); }
@end

static const CGFloat kStripH = 56, kHandleW = 16, kFrames = 8;

@implementation CLDSponsorEditor {
    AVURLAsset *_asset;
    AVAssetImageGenerator *_gen;
    UIView *_strip;
    NSMutableArray<UIImageView *> *_shots;
    UIView *_dimLeft, *_dimRight, *_band;
    CLDSBHandle *_a, *_b;
    UILabel *_times, *_note;
    UIButton *_listen;
    AVPlayer *_player;
    id _boundary;
    int _dragging;   // 0 none, 1 start, 2 stop
}

- (instancetype)initWithStream:(NSURL *)stream length:(double)length start:(double)start stop:(double)stop {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _length = MAX(1, length);
    _start = MAX(0, MIN(start, _length - 1));
    _stop = MAX(_start + 1, MIN(stop, _length));
    CLDTheme *t = CLDTheme.shared;

    _times = [UILabel new];
    _times.font = [UIFont monospacedDigitSystemFontOfSize:15 weight:UIFontWeightSemibold];
    _times.textColor = t.textPrimary;
    _times.textAlignment = NSTextAlignmentCenter;
    [self addSubview:_times];

    _strip = [UIView new];
    _strip.backgroundColor = [t veil:0.10];
    _strip.layer.cornerRadius = 12;
    _strip.layer.cornerCurve = kCACornerCurveContinuous;
    _strip.clipsToBounds = YES;
    [self addSubview:_strip];
    _shots = [NSMutableArray array];
    for (int i = 0; i < kFrames; i++) {
        UIImageView *iv = [UIImageView new];
        iv.contentMode = UIViewContentModeScaleAspectFill;
        iv.clipsToBounds = YES;
        [_strip addSubview:iv];
        [_shots addObject:iv];
    }
    _dimLeft = [UIView new]; _dimRight = [UIView new];
    for (UIView *d in @[_dimLeft, _dimRight]) { d.backgroundColor = [UIColor colorWithWhite:0 alpha:0.55]; d.userInteractionEnabled = NO; [_strip addSubview:d]; }
    _band = [UIView new];
    _band.userInteractionEnabled = NO;
    _band.layer.borderColor = UIColor.systemRedColor.CGColor;
    _band.layer.borderWidth = 3;
    _band.backgroundColor = [UIColor.systemRedColor colorWithAlphaComponent:0.18];
    [self addSubview:_band];

    __weak CLDSponsorEditor *ws = self;
    _a = [CLDSBHandle new]; _b = [CLDSBHandle new];
    for (CLDSBHandle *h in @[_a, _b]) {
        h.backgroundColor = UIColor.systemRedColor;
        h.layer.cornerRadius = 6;
        h.isAccessibilityElement = YES;
        UIView *grip = [UIView new];
        grip.backgroundColor = UIColor.whiteColor;
        grip.layer.cornerRadius = 1.5;
        grip.frame = CGRectMake(kHandleW / 2 - 1.5, kStripH / 2 - 10, 3, 20);
        grip.autoresizingMask = UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
        [h addSubview:grip];
        [self addSubview:h];
    }
    _a.accessibilityLabel = CLDL(@"Начало рекламы");
    _b.accessibilityLabel = CLDL(@"Конец рекламы");
    _a.nudge = ^(int by) { [ws moveStart:ws.start + by stop:ws.stop]; };
    _b.nudge = ^(int by) { [ws moveStart:ws.start stop:ws.stop + by]; };

    _note = [UILabel new];
    _note.font = [t bodyFontOfSize:13 weight:UIFontWeightRegular];
    _note.textColor = t.textMuted;
    _note.textAlignment = NSTextAlignmentCenter;
    _note.numberOfLines = 2;
    _note.text = CLDL(@"Загружаю кадры…");
    [self addSubview:_note];

    _listen = [UIButton buttonWithType:UIButtonTypeSystem];
    _listen.titleLabel.font = [t bodyFontOfSize:15 weight:UIFontWeightSemibold];
    _listen.tintColor = t.menuAccent;
    _listen.backgroundColor = t.tonal ?: [t veil:0.08];
    [_listen setTitleColor:[t inkOn:_listen.backgroundColor] forState:UIControlStateNormal];
    _listen.layer.cornerRadius = 20;
    _listen.layer.cornerCurve = kCACornerCurveContinuous;
    [_listen addTarget:self action:@selector(toggleListen) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:_listen];
    [self paintListen];

    [self addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(pan:)]];

    if (stream) {
        _asset = [AVURLAsset URLAssetWithURL:stream options:@{ @"AVURLAssetHTTPHeaderFieldsKey": @{ @"User-Agent": CLDSBUA() } }];
        [self loadFrames];
    } else {
        _note.text = CLDL(@"Кадры недоступны: двигай ручки по времени.");
        _listen.enabled = NO;
        _listen.alpha = 0.4;
    }
    [self update];
    return self;
}

- (void)loadFrames {
    _gen = [AVAssetImageGenerator assetImageGeneratorWithAsset:_asset];
    _gen.appliesPreferredTrackTransform = YES;
    _gen.maximumSize = CGSizeMake(160, 160);
    _gen.requestedTimeToleranceBefore = CMTimeMakeWithSeconds(1, 600);
    _gen.requestedTimeToleranceAfter = CMTimeMakeWithSeconds(1, 600);
    NSMutableArray *times = [NSMutableArray array];
    for (int i = 0; i < kFrames; i++) [times addObject:[NSValue valueWithCMTime:CMTimeMakeWithSeconds(_length * (i + 0.5) / kFrames, 600)]];
    __weak CLDSponsorEditor *ws = self;
    __block int got = 0, done = 0;
    [_gen generateCGImagesAsynchronouslyForTimes:times completionHandler:^(CMTime asked, CGImageRef img, __unused CMTime actual,
                                                                           AVAssetImageGeneratorResult r, __unused NSError *e) {
        UIImage *im = r == AVAssetImageGeneratorSucceeded && img ? [UIImage imageWithCGImage:img] : nil;
        int idx = (int)llround(CMTimeGetSeconds(asked) / ws.length * kFrames - 0.5);
        dispatch_async(dispatch_get_main_queue(), ^{
            CLDSponsorEditor *s = ws;
            if (!s) return;
            done++;
            if (im && idx >= 0 && idx < (int)s->_shots.count) { s->_shots[idx].image = im; got++; }
            if (done == kFrames) s->_note.text = got ? CLDL(@"Тяни красные ручки к началу и концу рекламы.")
                                                     : CLDL(@"Кадры не загрузились: ручки всё равно работают.");
        });
    }];
}

- (void)willMoveToWindow:(UIWindow *)w {
    [super willMoveToWindow:w];
    if (!w) { [self stopListening]; [_gen cancelAllCGImageGeneration]; }
}
- (void)dealloc { [self stopListening]; [_gen cancelAllCGImageGeneration]; }

- (CGRect)stripRect { return CGRectMake(kHandleW, 30, MAX(1, self.bounds.size.width - 2 * kHandleW), kStripH); }
- (CGFloat)xOf:(double)t { CGRect s = [self stripRect]; return s.origin.x + s.size.width * t / _length; }
- (double)timeAt:(CGFloat)x { CGRect s = [self stripRect]; return MAX(0, MIN(_length, (x - s.origin.x) / s.size.width * _length)); }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width;
    _times.frame = CGRectMake(0, 0, W, 22);
    CGRect s = [self stripRect];
    _strip.frame = s;
    CGFloat w = s.size.width / kFrames;
    for (int i = 0; i < kFrames; i++) _shots[i].frame = CGRectMake(i * w, 0, ceil(w), kStripH);
    _note.frame = CGRectMake(0, CGRectGetMaxY(s) + 8, W, 34);
    _listen.frame = CGRectMake((W - 180) / 2, CGRectGetMaxY(_note.frame) + 6, 180, 40);
    [self place];
}

- (void)place {
    CGRect s = [self stripRect];
    CGFloat xa = [self xOf:_start], xb = [self xOf:_stop];
    _dimLeft.frame = CGRectMake(0, 0, xa - s.origin.x, kStripH);
    _dimRight.frame = CGRectMake(xb - s.origin.x, 0, CGRectGetMaxX(s) - xb, kStripH);
    _band.frame = CGRectMake(xa, s.origin.y, xb - xa, kStripH);
    _a.frame = CGRectMake(xa - kHandleW, s.origin.y, kHandleW, kStripH);
    _b.frame = CGRectMake(xb, s.origin.y, kHandleW, kStripH);
}

- (void)update {
    _times.text = [NSString stringWithFormat:@"%@ – %@  ·  %@", CLDSBClock(_start), CLDSBClock(_stop),
                   [NSString stringWithFormat:CLDL(@"%d с"), (int)llround(_stop - _start)]];
    _a.accessibilityValue = CLDSBClock(_start);
    _b.accessibilityValue = CLDSBClock(_stop);
    [self place];
    if (self.changed) self.changed(self);
}

- (void)moveStart:(double)a stop:(double)b {
    a = round(a); b = round(b);
    a = MAX(0, MIN(a, _length - 1));
    b = MAX(a + 1, MIN(b, _length));
    if (a == _start && b == _stop) return;
    _start = a; _stop = b;
    [self stopListening];
    [self update];
}

- (void)pan:(UIPanGestureRecognizer *)g {
    CGPoint p = [g locationInView:self];
    if (g.state == UIGestureRecognizerStateBegan) {
        CGFloat da = fabs(p.x - ([self xOf:_start] - kHandleW / 2)), db = fabs(p.x - ([self xOf:_stop] + kHandleW / 2));
        _dragging = MIN(da, db) > 34 ? 0 : da <= db ? 1 : 2;
        if (_dragging) [[UISelectionFeedbackGenerator new] selectionChanged];
        return;
    }
    if (!_dragging) return;
    if (g.state == UIGestureRecognizerStateChanged) {
        double t = [self timeAt:p.x + (_dragging == 1 ? kHandleW / 2 : -kHandleW / 2)];
        if (_dragging == 1) [self moveStart:MIN(t, _stop - 1) stop:_stop];
        else [self moveStart:_start stop:MAX(t, _start + 1)];
    } else _dragging = 0;
}

- (void)paintListen {
    BOOL on = _player && _player.rate > 0;
    [_listen setTitle:on ? CLDL(@"Стоп") : CLDL(@"Прослушать") forState:UIControlStateNormal];
    [_listen setImage:[UIImage cld_symbol:on ? @"stop.fill" : @"play.fill"] forState:UIControlStateNormal];
    _listen.tintColor = [CLDTheme.shared inkOn:_listen.backgroundColor];
}

- (void)toggleListen {
    if (_player && _player.rate > 0) { [self stopListening]; return; }
    if (!_asset) return;
    [AVAudioSession.sharedInstance setCategory:AVAudioSessionCategoryPlayback error:nil];
    if (!_player) _player = [AVPlayer playerWithPlayerItem:[AVPlayerItem playerItemWithAsset:_asset]];
    __weak CLDSponsorEditor *ws = self;
    if (_boundary) { [_player removeTimeObserver:_boundary]; _boundary = nil; }
    _boundary = [_player addBoundaryTimeObserverForTimes:@[[NSValue valueWithCMTime:CMTimeMakeWithSeconds(_stop, 600)]]
                                                   queue:dispatch_get_main_queue() usingBlock:^{ [ws stopListening]; }];
    [_player seekToTime:CMTimeMakeWithSeconds(_start, 600) toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero completionHandler:^(BOOL ok) {
        dispatch_async(dispatch_get_main_queue(), ^{ CLDSponsorEditor *s = ws; if (!s || !ok) return; [s->_player play]; [s paintListen]; });
    }];
    [self paintListen];
}

- (void)stopListening {
    [_player pause];
    if (_boundary) { [_player removeTimeObserver:_boundary]; _boundary = nil; }
    [self paintListen];
}
@end
