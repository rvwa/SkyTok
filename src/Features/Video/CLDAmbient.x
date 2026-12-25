// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// «Ambient-режим» (video.ambient, on by default; 2.1.5, owner: «как в YouTube: в зависимости от того, что происходит на
// видео, перекрашивает чёрный фон при просмотре», photo 1). A video that does not fill the screen (a landscape clip with
// bars above and below, a 4:3 one with bars at the sides) gets those bars lit with the picture's own colours: a soft,
// blurred glow that follows the scene.
//
// 2.1.6 (owner: «эмбиент режим не работает»). 2.1.5 drew the player into a bitmap and looked for black rows: the video
// itself is not in such a drawing (it comes out black), and TikTok draws the bars inside its own video view, so a glow
// put BEHIND the player could never show. Now:
//   • the colours come from the playing video engine itself (-[TTVideoEngine copyPixelBuffer], scaled down on the GPU),
//     a drawing of the player only when the engine gives no frame;
//   • where the picture is comes from the video's own size (aspect-fit into TikTok's video view), not from guessing rows;
//   • the glow lies ABOVE the video view, masked to the bars only, so it shows whatever TikTok paints there and never
//     covers the picture.
// 24.12 (owner: «возьми опять эмбиент с эталона полностью»; report 0604B403: grey and black bars instead of the glow, its log:
// «player not in its place», a drawing 540 high in a page of 932): the reference measures nothing but the bars themselves. The
// same here now: a picture of any height is lit, bars at the sides too, a paused video keeps its glow, a sheet over the video
// leaves it as it was, the glow takes the whole cell of the feed, and photo posts are lit as well (each page once).
// Nothing runs while the feed scrolls, while another screen / sheet covers it, in the background, or with the switch off.
#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <CoreImage/CoreImage.h>
#import <CoreVideo/CoreVideo.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDSafeKV.h"
#import "CLDSettings.h"
#import "CLDLogger.h"

static BOOL CLDAmbientOn(void) {
    id v = [CLDSettings.shared objectForKey:@"video.ambient"];
    return !v || [v boolValue];
}

static NSHashTable *gEngines;                  // TTVideoEngine instances that started playing (weak)
static const void *kGlowKey = &kGlowKey;       // on the host view: our glow

// The reference's look: a 20 × 20 picture of the frame, softened, stretched over the whole page round the video, a new one
// fading over the last in 0.9 s, under a dimming (0x6E of black) that keeps the video the brightest thing on the screen.
@interface CLDAmbientGlow : UIView
@property (nonatomic, weak) id engine;
@end
@implementation CLDAmbientGlow {
    CALayer *_pic, *_dim;
    CAShapeLayer *_hole;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.userInteractionEnabled = NO;
        self.accessibilityElementsHidden = YES;
        self.backgroundColor = UIColor.blackColor;
        self.clipsToBounds = YES;
        _pic = [CALayer layer];
        _pic.contentsGravity = kCAGravityResize;
        _pic.magnificationFilter = kCAFilterLinear;
        [self.layer addSublayer:_pic];
        _dim = [CALayer layer];
        _dim.backgroundColor = [UIColor colorWithWhite:0 alpha:0x6E / 255.0].CGColor;
        [self.layer addSublayer:_dim];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _pic.frame = _dim.frame = _hole.frame = self.bounds;
    [CATransaction commit];
}
// The picture's rect (own coordinates): the glow is everything around it.
- (void)setBand:(CGRect)band {
    if (!_hole) {
        _hole = [CAShapeLayer layer];
        _hole.fillRule = kCAFillRuleEvenOdd;
        _hole.frame = self.bounds;
        self.layer.mask = _hole;
    }
    UIBezierPath *p = [UIBezierPath bezierPathWithRect:self.bounds];
    [p appendPath:[UIBezierPath bezierPathWithRect:CGRectInset(band, 0.5, 0.5)]];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _hole.path = p.CGPath;
    [CATransaction commit];
}
// Three passes of a box 5 wide, across and down.
static CGImageRef CLDSoftened(CGImageRef cg) CF_RETURNS_RETAINED {
    if (!cg) return NULL;
    enum { N = 20 };
    uint8_t a[N * N * 4], b[N * N * 4];
    memset(a, 0, sizeof a);
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(a, N, N, 8, N * 4, cs, kCGImageAlphaNoneSkipLast | kCGBitmapByteOrder32Big);
    if (!ctx) { CGColorSpaceRelease(cs); return NULL; }
    CGContextSetInterpolationQuality(ctx, kCGInterpolationMedium);
    CGContextDrawImage(ctx, CGRectMake(0, 0, N, N), cg);
    CGContextRelease(ctx);
    for (int pass = 0; pass < 6; pass++) {
        BOOL across = pass % 2 == 0;
        uint8_t *from = across ? a : b, *to = across ? b : a;
        for (int y = 0; y < N; y++) for (int x = 0; x < N; x++) {
            int r = 0, g = 0, bl = 0, n = 0;
            for (int d = -2; d <= 2; d++) {
                int xx = across ? x + d : x, yy = across ? y : y + d;
                if (xx < 0 || yy < 0 || xx >= N || yy >= N) continue;
                const uint8_t *q = from + (yy * N + xx) * 4;
                r += q[0]; g += q[1]; bl += q[2]; n++;
            }
            uint8_t *o = to + (y * N + x) * 4;
            o[0] = r / n; o[1] = g / n; o[2] = bl / n; o[3] = 255;
        }
    }
    ctx = CGBitmapContextCreate(a, N, N, 8, N * 4, cs, kCGImageAlphaNoneSkipLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(cs);
    CGImageRef out = ctx ? CGBitmapContextCreateImage(ctx) : NULL;
    if (ctx) CGContextRelease(ctx);
    return out;
}
// The first picture comes up out of the black, a new video's stands at once, the next ones flow over the last.
- (void)takeSoft:(CGImageRef)soft engine:(id)e {
    if (!soft) return;
    BOOL first = !_pic.contents, fresh = first || e != self.engine;
    self.engine = e;
    CATransition *fade = nil;
    if (!fresh) {
        fade = [CATransition animation];
        fade.type = kCATransitionFade;
        fade.duration = 0.9;
        [_pic addAnimation:fade forKey:@"cld.fade"];
    } else [_pic removeAnimationForKey:@"cld.fade"];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _pic.contents = (__bridge id)soft;
    [CATransaction commit];
    if (first) {
        CABasicAnimation *up = [CABasicAnimation animationWithKeyPath:@"opacity"];
        up.fromValue = @0;
        up.toValue = @1;
        up.duration = 0.35;
        up.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
        [_pic addAnimation:up forKey:@"cld.up"];
    }
}
@end

// Bars on two sides, much alike: the picture lies in the middle (the reference's own rule).
static BOOL CLDBarred(CGFloat a, CGFloat b, CGFloat whole) {
    CGFloat least = MIN(a, b), most = MAX(a, b);
    return least > whole * 0.03 && least >= most * 0.5;
}

// A number a method returns, whatever its C type (TikTok's engine answers ints, longs or doubles depending on the build).
static double CLDNumberFrom(id o, SEL s) {
    if (![o respondsToSelector:s]) return -1;
    Method m = class_getInstanceMethod([o class], s);
    const char *t = m ? method_getTypeEncoding(m) : NULL;
    switch (t ? t[0] : 'q') {
        case 'i': return ((int (*)(id, SEL))objc_msgSend)(o, s);
        case 'I': return ((unsigned (*)(id, SEL))objc_msgSend)(o, s);
        case 'f': return ((float (*)(id, SEL))objc_msgSend)(o, s);
        case 'd': return ((double (*)(id, SEL))objc_msgSend)(o, s);
        case 'B': case 'c': return ((BOOL (*)(id, SEL))objc_msgSend)(o, s);
        case 'q': case 'l': case 'Q': case 'L': return (double)((long long (*)(id, SEL))objc_msgSend)(o, s);
        default: return -1;
    }
}

// 2.1.117 (owner 09.12: «эмбиент не ворк»; his logs: «no glow (the video is moving)» on a resting video): any animation on
// any view above the player counted — a fade, a colour, the glass bar's own — so the glow almost never came. Only an
// animation that moves or resizes (position, bounds, transform, frame, a group) is movement.
static BOOL CLDLayerMoving(CALayer *l) {
    for (NSString *k in l.animationKeys) {
        CAAnimation *a = [l animationForKey:k];
        if ([a isKindOfClass:CAAnimationGroup.class]) return YES;
        NSString *kp = [a isKindOfClass:CAPropertyAnimation.class] ? ((CAPropertyAnimation *)a).keyPath : nil;
        if (!kp || [kp hasPrefix:@"position"] || [kp hasPrefix:@"bounds"] || [kp hasPrefix:@"transform"] || [kp hasPrefix:@"frame"]
            || [kp hasPrefix:@"anchorPoint"] || [kp hasPrefix:@"sublayerTransform"]) return YES;
    }
    return NO;
}
static BOOL CLDInMotion(UIView *v) {
    for (UIView *s = v.superview; s; s = s.superview)
        if ([s isKindOfClass:UIScrollView.class] && (((UIScrollView *)s).isDragging || ((UIScrollView *)s).isDecelerating)) return YES;
    return NO;
}

// The full-screen block the video view sits in (the feed page's player area).
// 2.1.41 (owner: «эмбиент не везде работает: должен везде, где чёрный фон у видео: в рекомендациях, когда тебе скинули
// и т. д.»): it had to start within 60 pt of the screen's top, and a probe 12 % down had to land in the same feed cell.
// A video opened from a chat or a link lies under its page's own top bar (the back button): the probe hit that bar and the
// video was taken for covered. Now: the block covers most of the screen's height, at full width, wherever it starts.
static UIView *CLDAmbientHost(UIView *pv) {
    UIWindow *w = pv.window;
    for (UIView *v = pv; v && v != (UIView *)w; v = v.superview) {
        CGRect r = [v convertRect:v.bounds toView:nil];
        CGRect on = CGRectIntersection(r, w.bounds);
        if (fabs(r.size.width - w.bounds.size.width) < 4 && fabs(r.origin.x) < 4 && on.size.height >= w.bounds.size.height * 0.55) return v;
    }
    return nil;
}

// The screen shown on top of everything in a window.
static UIViewController *CLDTopVCOf(UIWindow *w) {
    UIViewController *top = w.rootViewController;
    while (top.presentedViewController && !top.presentedViewController.isBeingDismissed) top = top.presentedViewController;
    return top;
}

static CFTimeInterval gWhyAt;
static void CLDAmbientWhy(NSString *why) {   // once a minute: why a playing video got no glow (for the developer report)
    CFTimeInterval now = CACurrentMediaTime();
    if (now - gWhyAt < 60) return;
    gWhyAt = now;
    CLDLog(@"ambient: no glow (%@)", why);
}

// The video on the screen: the playing one, else a paused one. `covered`: there is one, under a sheet or a page.
static id CLDRestingEngine(UIView **viewOut, UIView **hostOut, BOOL *paused, BOOL *covered) {
    NSString *why = nil;
    for (int pass = 0; pass < 2; pass++) for (id e in gEngines.allObjects) {
        // 1 = playing, 2 = paused
        if (CLDNumberFrom(e, NSSelectorFromString(@"playbackState")) != pass + 1) continue;
        UIView *pv = CLDSafeKV(e, @"playerView");
        if (![pv isKindOfClass:UIView.class] || !pv.window || pv.hidden || !pv.window.isKeyWindow) continue;
        UIView *host = CLDAmbientHost(pv);
        if (!host) { if (!pass) why = @"no full-screen block around the video"; continue; }
        // on the screen shown on top (a sheet or a page presented over it hides it)
        UIViewController *top = CLDTopVCOf(host.window);
        if (top.view && ![host isDescendantOfView:top.view]) { *covered = YES; continue; }
        // 2.1.45: a probe in the middle of the picture hit the «×2» label; a screen shown on top is the only cover.
        // 2.1.126: the glow moves with its cell, so a page on the move does not stop it.
        *viewOut = pv;
        *hostOut = host;
        *paused = pass == 1;
        return e;
    }
    if (why) CLDAmbientWhy(why);
    return nil;
}

static CIContext *CLDAmbientCI(void) {
    static CIContext *c;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ c = [CIContext contextWithOptions:@{ kCIContextCacheIntermediates: @NO }]; });
    return c;
}

// The engine's current frame, 24 px wide; `size` gets the video's own size.
// 2.1.47 (owner: «мод нагревает телефон»): the frame was scaled down by Core Image (a Lanczos pass over the whole
// 1080p picture on the GPU) twice a second. Now 24×N points are read straight from the decoded frame (BGRA, or the
// video's own Y + CbCr planes), with no copy and no GPU work; Core Image stays for any other pixel format.
// SMPTE ST 2084 to what an ordinary screen shows, 0…255 both: white at 203 cd/m², the lights above it cut
static double CLDFromPQ(double v) {
    double e = pow(MAX(0, MIN(1, v / 255)), 1 / 78.84375), l = pow(MAX(0, e - 0.8359375) / (18.8515625 - 18.6875 * e), 1 / 0.1593017578125);
    return 255 * pow(MIN(1, l * 10000 / 203), 1 / 2.2);
}
static UIImage *CLDSampledFrame(CVPixelBufferRef pb, size_t W, size_t H) {
    OSType fmt = CVPixelBufferGetPixelFormatType(pb);
    BOOL bgra = fmt == kCVPixelFormatType_32BGRA;
    BOOL yuv = fmt == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange || fmt == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange;
    // 25.12 (server, 2.1.198: the main thread stood 18 s at a lock of Core Image): an HDR video has ten bits a channel and was
    // still scaled by Core Image, three times a second for as long as it played. It is read here, too.
    BOOL ten = fmt == kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange || fmt == kCVPixelFormatType_420YpCbCr10BiPlanarFullRange;
    if (!bgra && !yuv && !ten) return nil;
    BOOL full = fmt == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange || fmt == kCVPixelFormatType_420YpCbCr10BiPlanarFullRange;
    BOOL pq = NO;
    if (ten) {
        CFTypeRef curve = CVBufferCopyAttachment(pb, kCVImageBufferTransferFunctionKey, NULL);
        pq = curve && CFEqual(curve, kCVImageBufferTransferFunction_SMPTE_ST_2084_PQ);
        if (curve) CFRelease(curve);
    }
    const size_t ow = 24, oh = MAX((size_t)6, (size_t)llround(24.0 * H / W));
    if (oh > 96) return nil;
    uint8_t *px = calloc(ow * oh * 4, 1);
    if (!px) return nil;
    if (CVPixelBufferLockBaseAddress(pb, kCVPixelBufferLock_ReadOnly) != kCVReturnSuccess) { free(px); return nil; }
    BOOL ok = YES;
    if (bgra) {
        const uint8_t *base = CVPixelBufferGetBaseAddress(pb);
        size_t row = CVPixelBufferGetBytesPerRow(pb);
        if (!base) ok = NO;
        for (size_t y = 0; ok && y < oh; y++) for (size_t x = 0; x < ow; x++) {
            const uint8_t *s = base + ((y * 2 + 1) * H / (oh * 2)) * row + ((x * 2 + 1) * W / (ow * 2)) * 4;
            uint8_t *d = px + (y * ow + x) * 4;
            d[0] = s[2]; d[1] = s[1]; d[2] = s[0]; d[3] = 255;
        }
    } else {
        const uint8_t *Y = CVPixelBufferGetBaseAddressOfPlane(pb, 0), *C = CVPixelBufferGetBaseAddressOfPlane(pb, 1);
        size_t yr = CVPixelBufferGetBytesPerRowOfPlane(pb, 0), cr = CVPixelBufferGetBytesPerRowOfPlane(pb, 1);
        size_t cw = CVPixelBufferGetWidthOfPlane(pb, 1), ch = CVPixelBufferGetHeightOfPlane(pb, 1);
        if (!Y || !C || cw < 2 || ch < 2) ok = NO;
        for (size_t y = 0; ok && y < oh; y++) for (size_t x = 0; x < ow; x++) {
            size_t sx = (x * 2 + 1) * W / (ow * 2), sy = (y * 2 + 1) * H / (oh * 2);
            size_t cx = MIN(cw - 1, sx / 2), cy = MIN(ch - 1, sy / 2);
            double l, cb, crr;
            if (ten) {   // the ten bits lie at the top of sixteen
                const uint16_t *c = (const uint16_t *)(C + cy * cr) + cx * 2;
                l = ((const uint16_t *)(Y + sy * yr))[sx] / 256.0;
                cb = c[0] / 256.0 - 128.0; crr = c[1] / 256.0 - 128.0;
            } else {
                l = Y[sy * yr + sx];
                cb = C[cy * cr + cx * 2] - 128.0; crr = C[cy * cr + cx * 2 + 1] - 128.0;
            }
            if (!full) { l = (l - 16) * (255.0 / 219.0); cb *= 255.0 / 224.0; crr *= 255.0 / 224.0; }
            double r = l + 1.5748 * crr, g = l - 0.1873 * cb - 0.4681 * crr, b = l + 1.8556 * cb;   // BT.709
            if (ten) {
                r = l + 1.4746 * crr; g = l - 0.1646 * cb - 0.5714 * crr; b = l + 1.8814 * cb;      // BT.2020
                if (pq) { r = CLDFromPQ(r); g = CLDFromPQ(g); b = CLDFromPQ(b); }                   // HLG looks right as it is
            }
            uint8_t *d = px + (y * ow + x) * 4;
            d[0] = (uint8_t)MAX(0, MIN(255, r)); d[1] = (uint8_t)MAX(0, MIN(255, g)); d[2] = (uint8_t)MAX(0, MIN(255, b)); d[3] = 255;
        }
    }
    CVPixelBufferUnlockBaseAddress(pb, kCVPixelBufferLock_ReadOnly);
    UIImage *out = nil;
    if (ok) {
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGContextRef ctx = CGBitmapContextCreate(px, ow, oh, 8, ow * 4, cs, kCGImageAlphaNoneSkipLast | kCGBitmapByteOrder32Big);
        CGColorSpaceRelease(cs);
        CGImageRef cg = ctx ? CGBitmapContextCreateImage(ctx) : NULL;
        if (ctx) CGContextRelease(ctx);
        if (cg) { out = [UIImage imageWithCGImage:cg]; CGImageRelease(cg); }
    }
    free(px);
    return out;
}

// A small picture of the frame (any thread): straight from BGRA / Y+CbCr, else Core Image.
static UIImage *CLDFrameFromBuffer(CVPixelBufferRef pb) {
    size_t W = CVPixelBufferGetWidth(pb), H = CVPixelBufferGetHeight(pb);
    if (W <= 8 || H <= 8) return nil;
    UIImage *out = CLDSampledFrame(pb, W, H);
    if (out) return out;
    CGFloat ow = 24, oh = MAX(6, round(24.0 * H / W));
    CIImage *ci = [CIImage imageWithCVPixelBuffer:pb];
    CIImage *small = [ci imageByApplyingTransform:CGAffineTransformMakeScale(ow / W, oh / H)];   // linear: enough for a colour
    CGImageRef cg = small ? [CLDAmbientCI() createCGImage:small fromRect:CGRectMake(0, 0, ow, oh)] : NULL;
    if (cg) { out = [UIImage imageWithCGImage:cg]; CGImageRelease(cg); }
    return out;
}

// No frame from the engine: the video view as drawn on screen, inside the picture's rect.
static UIImage *CLDDrawnFrame(UIView *pv, CGRect band) {
    if (band.size.width < 8 || band.size.height < 8) return nil;
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.scale = 1;
    fmt.opaque = YES;
    CGSize o = CGSizeMake(24, MAX(6, round(24 * band.size.height / band.size.width)));
    UIImage *img = [[[UIGraphicsImageRenderer alloc] initWithSize:o format:fmt] imageWithActions:^(UIGraphicsImageRendererContext *c) {
        CGFloat k = o.width / band.size.width;
        CGRect r = CGRectMake(-band.origin.x * k, -band.origin.y * k, pv.bounds.size.width * k, pv.bounds.size.height * k);
        [pv drawViewHierarchyInRect:r afterScreenUpdates:NO];
    }];
    // An all-black drawing (the video is not in it): no colours to show.
    CGImageRef cg = img.CGImage;
    uint8_t px[4] = {0};
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef probe = CGBitmapContextCreate(px, 1, 1, 8, 4, cs, kCGImageAlphaNoneSkipLast);
    CGColorSpaceRelease(cs);
    if (probe && cg) CGContextDrawImage(probe, CGRectMake(0, 0, 1, 1), cg);
    if (probe) CGContextRelease(probe);
    return (px[0] + px[1] + px[2]) > 9 ? img : nil;
}

static void CLDAmbientOff(UIView *host) {
    CLDAmbientGlow *g = objc_getAssociatedObject(host, kGlowKey);
    if (!g) return;
    [g removeFromSuperview];
    objc_setAssociatedObject(host, kGlowKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static NSHashTable<UIView *> *gHosts;
// 2.1.48 (owner: «эмбиент постоянно пропадает, полностью переработай его»; «не должен выключаться, когда делаешь кроп
// видео двумя пальцами»; «должен работать всегда, если видео обрезано или само по себе не на весь экран»; «в комментариях
// на фото / лайв-фото эмбиент не должен действовать»):
//  - the frame is read off the main thread (only the buffer is taken on it): a lock of the decoder's buffer there could
//    hold a swipe for a moment;
//  - black bars inside the video itself (a wide film exported to a tall frame) count as bars: the picture's band is where
//    the frame is not black;
//  - while the picture is zoomed by two fingers the glow stays on, around the picture as it is now;
//  - with the comments open there is no glow.
static dispatch_queue_t CLDAmbientQueue(void) {
    static dispatch_queue_t q;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ q = dispatch_queue_create("skytok.ambient", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_UTILITY, 0)); });
    return q;
}
// The rows of the sampled frame that hold picture (not black): top and bottom as fractions of its height.
static void CLDPictureRows(UIImage *img, CGFloat *top, CGFloat *bottom) {
    *top = 0; *bottom = 1;
    CGImageRef cg = img.CGImage;
    if (!cg) return;
    size_t W = CGImageGetWidth(cg), H = CGImageGetHeight(cg);
    if (W < 4 || H < 6 || W * H > 24 * 96) return;
    uint8_t px[24 * 96 * 4];
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(px, W, H, 8, W * 4, cs, kCGImageAlphaNoneSkipLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(cs);
    if (!ctx) return;
    CGContextDrawImage(ctx, CGRectMake(0, 0, W, H), cg);
    CGContextRelease(ctx);
    const uint8_t *pxs = px;   // blocks cannot capture arrays
    BOOL (^dark)(size_t) = ^BOOL(size_t y) {
        for (size_t x = 0; x < W; x++) { const uint8_t *p = pxs + (y * W + x) * 4; if (MAX(p[0], MAX(p[1], p[2])) > 18) return NO; }
        return YES;
    };
    size_t t = 0, b = H;
    while (t < H / 2 && dark(t)) t++;
    while (b > H / 2 && dark(b - 1)) b--;
    if (t >= H / 2 || b <= H / 2) return;
    *top = (CGFloat)t / H; *bottom = (CGFloat)b / H;
}
static BOOL CLDCommentsOpen(UIWindow *w) {
    static Class panelA, panelB;
    if (!panelA) panelA = NSClassFromString(@"AWECommentPanelContainerView");
    if (!panelB) panelB = NSClassFromString(@"TTKCommentPanelViewController");
    UIViewController *top = CLDTopVCOf(w);
    for (UIViewController *vc = top; vc; vc = vc.presentingViewController)
        if (CLDClassHas(vc.class, @"CommentPanel")) return YES;
    for (UIViewController *c in top.childViewControllers)
        if (CLDClassHas(c.class, @"CommentPanel") && c.view.window && !c.view.hidden) return YES;
    return NO;
}
// 2.1.61 (owner: «не пофикшен эмбиент после комментариев, то что он на пол видео»): TikTok shrinks the player with a
// transform while the comments are open and on their way back; that counted as «zoomed by hand», which skips the check
// that the player is in its place, and the glow was laid over half the picture. Only a picture made BIGGER is a zoom; a
// smaller one anywhere on the way means the player is not in its place.
static BOOL CLDZoomed(UIView *pv, UIView *host) {
    BOOL bigger = NO;
    for (UIView *v = pv; v && v != host; v = v.superview) {
        CGAffineTransform t = v.transform;
        if (t.a < 0.98 || t.d < 0.98) return NO;
        if (t.a > 1.02 || t.d > 1.02) bigger = YES;
    }
    return bigger;
}
// 2.1.52 (owner: «иногда видео обрезается по бокам, и врубается эмбиент»): a video shown filled (cropped at the sides —
// TikTok's own fill or the mod's «на весь экран») may still report the fitting mode from its engine; the glow then lay over
// the picture's edges. The player's own layers say how it is drawn: an aspect-fill picture has no bars.
static BOOL CLDDrawnFilled(UIView *pv) {
    NSMutableArray<CALayer *> *q = [NSMutableArray arrayWithObject:pv.layer];
    for (int n = 0; q.count && n < 40; n++) {
        CALayer *l = q.firstObject; [q removeObjectAtIndex:0];
        if ([l isKindOfClass:AVPlayerLayer.class]) return [((AVPlayerLayer *)l).videoGravity isEqualToString:AVLayerVideoGravityResizeAspectFill];
        if ([l.contentsGravity isEqualToString:kCAGravityResizeAspectFill] && l.contents) return YES;
        [q addObjectsFromArray:l.sublayers ?: @[]];
    }
    return pv.contentMode == UIViewContentModeScaleAspectFill;
}
// 2.1.55 (owner: «всё так же меняет масштаб, перекрывает видео», dump: TTKFeedPlayerContainerView 357×699 while its
// TTMetalView draws 393 wide): the picture is drawn by a view that may be bigger than the player container (TikTok's zoom,
// the comments' shrink coming back). The band is measured on the view that actually draws the frames.
static CGRect CLDDrawingRect(UIView *pv) {
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:pv];
    for (int n = 0; q.count && n < 60; n++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        Class c = v.class;
        if (v != pv && !v.hidden && (CLDClassHas(c, @"MetalView") || CLDClassHas(c, @"RenderView") || [v.layer isKindOfClass:AVPlayerLayer.class] || [NSStringFromClass(c) isEqualToString:@"MTKView"]))
            return [v convertRect:v.bounds toView:pv];
        [q addObjectsFromArray:v.subviews];
    }
    return pv.bounds;
}
// Something on the way from the player to the page is animating (the comments closing, a page sliding): no glow now.
static BOOL CLDPlayerAnimating(UIView *pv, UIView *host) {
    for (UIView *v = pv; v && v != host.superview; v = v.superview) if (CLDLayerMoving(v.layer)) return YES;
    return NO;
}
static BOOL gSampling;
BOOL CLDM3FlatBar(void);   // CLDM3Hook.x
// The whole cell of the feed (the reference's cellOf), when nothing between cuts it off. Under the flat bar there is nothing
// to see: the block alone.
static CGRect CLDGlowArea(UIView *host) {
    CGRect hb = host.bounds;
    if (CLDM3FlatBar()) return hb;
    UIView *v = host;
    while (v && ![v isKindOfClass:UITableViewCell.class] && ![v isKindOfClass:UICollectionViewCell.class]) {
        if (v.clipsToBounds) return hb;
        v = v.superview;
    }
    return v ? CGRectUnion(hb, [v convertRect:v.bounds toView:host]) : hb;
}
static void CLDAmbientTick(void) {
    BOOL active = CLDAmbientOn() && UIApplication.sharedApplication.applicationState == UIApplicationStateActive;
    UIView *pv = nil, *host = nil;
    BOOL paused = NO, covered = NO;
    id e = active ? CLDRestingEngine(&pv, &host, &paused, &covered) : nil;
    if (!e && covered) {   // a sheet over the video: the glow stays as it is; the comments make the player small, so not then
        for (UIView *h in gHosts.allObjects) if (!h.window || CLDCommentsOpen(h.window)) CLDAmbientOff(h);
        return;
    }
    for (UIView *h in gHosts.allObjects) if (h != host) CLDAmbientOff(h);
    if (!e || CLDInMotion(host) || gSampling) return;
    if (CLDCommentsOpen(host.window) || CLDPlayerAnimating(pv, host)) { CLDAmbientOff(host); return; }
    BOOL zoomed = CLDZoomed(pv, host);
    // 2.1.58 (owner: «после выхода из комментариев такой эффект», photo; «отнесись к эмбиенту серьёзно»): the glow is drawn
    // only when the player lies where it always lies — over the whole page, in place — or when the video is zoomed by hand.
    // Any other state (the player still shrunk after the comments, moved, half on screen) gets no glow at all: a guess
    // there covered the picture.
    if (!zoomed) {
        CGRect pf = [pv convertRect:pv.bounds toView:host], hb0 = host.bounds;
        CGRect df = [pv convertRect:CLDDrawingRect(pv) toView:host];
        // a drawing wider than the player is a filled video (no bars), left without a word
        if (df.size.width > hb0.size.width + 4) { CLDAmbientOff(host); return; }
        // In place: nothing on the way shrunk (the comments' transform), the drawing wholly on the page and in the middle of
        // its width. 24.12: how tall it is does not matter; TikTok draws many videos in a view no bigger than the picture,
        // and those were all refused here.
        BOOL shrunk = NO;
        for (UIView *v = pv; v && v != host && !shrunk; v = v.superview) if (v.transform.a < 0.98 || v.transform.d < 0.98) shrunk = YES;
        BOOL inPlace = !shrunk && fabs(CGRectGetMidX(df) - CGRectGetMidX(hb0)) <= 4 && df.size.height > 40
                    && CGRectGetMinY(df) >= -4 && CGRectGetMaxY(df) <= MAX(hb0.size.height, CGRectGetMaxY(pf)) + 4;
        if (!inPlace) {
            CLDAmbientOff(host);
            CLDAmbientWhy([NSString stringWithFormat:@"player not in its place: player %@ drawing %@ page %@%@", NSStringFromCGRect(pf),
                           NSStringFromCGRect(df), NSStringFromCGSize(hb0.size), shrunk ? @" shrunk" : @""]);
            return;
        }
    }
    // 2.1.8: a FILLED video (-[TTVideoEngine scaleMode] 2, cropped by TikTok) has no bars and gets no glow — except while it
    // is zoomed by hand, when the glow stays round what is shown
    SEL cp = NSSelectorFromString(@"copyPixelBuffer");
    CVPixelBufferRef pbuf = [e respondsToSelector:cp] ? ((CVPixelBufferRef (*)(id, SEL))objc_msgSend)(e, cp) : NULL;
    CGSize vs = pbuf ? CGSizeMake(CVPixelBufferGetWidth(pbuf), CVPixelBufferGetHeight(pbuf)) : CGSizeZero;
    if (vs.width < 8) {
        double w = CLDNumberFrom(e, NSSelectorFromString(@"getVideoWidth")), h = CLDNumberFrom(e, NSSelectorFromString(@"getVideoHeight"));
        if (w > 8 && h > 8) vs = CGSizeMake(w, h);
    }
    if (vs.width < 8 || vs.height < 8) { if (pbuf) CVPixelBufferRelease(pbuf); CLDAmbientOff(host); return; }
    CGRect pbnd = CLDDrawingRect(pv);
    // a view cut to the picture's own shape shows all of it, whatever mode the engine names
    BOOL exact = pbnd.size.height > 1 && fabs(pbnd.size.width / pbnd.size.height - vs.width / vs.height) < 0.02 * vs.width / vs.height;
    if (!zoomed && !exact && (CLDNumberFrom(e, NSSelectorFromString(@"scaleMode")) >= 2 || CLDDrawnFilled(pv))) {
        if (pbuf) CVPixelBufferRelease(pbuf);
        CLDAmbientOff(host);
        return;
    }
    if (paused && objc_getAssociatedObject(host, kGlowKey)) { if (pbuf) CVPixelBufferRelease(pbuf); return; }   // the same frame
    CGFloat k = MIN(pbnd.size.width / vs.width, pbnd.size.height / vs.height);
    CGRect fit = CGRectMake(pbnd.origin.x + (pbnd.size.width - vs.width * k) / 2, pbnd.origin.y + (pbnd.size.height - vs.height * k) / 2, vs.width * k, vs.height * k);
    __weak UIView *wpv = pv, *whost = host;
    __weak id we = e;
    void (^apply)(UIImage *, id) = ^(UIImage *img, id softened) {
        UIView *pv2 = wpv, *host2 = whost;
        id e2 = we;
        if (!pv2 || !host2 || !e2 || !pv2.window) return;
        if (!img) img = CLDDrawnFrame(pv2, fit);
        if (!img) { CLDAmbientOff(host2); CLDAmbientWhy(@"no frame of the video to take the colour from"); return; }
        CGFloat top = 0, bottom = 1;
        CLDPictureRows(img, &top, &bottom);
        CGRect pic = CGRectMake(fit.origin.x, fit.origin.y + fit.size.height * top, fit.size.width, fit.size.height * (bottom - top));
        CGRect band = [pv2 convertRect:pic toView:host2];
        CGRect hb = host2.bounds, area = CLDGlowArea(host2);
        // Bars at the sides count only when they are real ones. 2.1.54: a picture measured a little narrower than it is drawn
        // must not have its sides covered, so any other band spans the whole width.
        BOOL sides = CLDBarred(CGRectGetMinX(band) - CGRectGetMinX(hb), CGRectGetMaxX(hb) - CGRectGetMaxX(band), hb.size.width);
        if (!sides) { band.origin.x = CGRectGetMinX(hb); band.size.width = hb.size.width; }
        CGFloat above = CGRectGetMinY(band) - CGRectGetMinY(area), below = CGRectGetMaxY(area) - CGRectGetMaxY(band);
        BOOL bars = sides || CLDBarred(above, below, area.size.height) || MAX(above, below) > 48;
        if (!bars) { CLDAmbientOff(host2); return; }
        // 2.1.52 (owner: «иногда все видео в эмбиент-режиме на секунду падает и только квадратик остаётся»): while the player
        // is between sizes (a page coming, a rotation) the picture's band came out tiny, and the black glow covered all but
        // that square. A band that is not a believable picture (too small, or off the screen's middle) shows no glow.
        BOOL believable = band.size.height >= hb.size.height * 0.15
                       && CGRectContainsPoint(CGRectInset(band, -hb.size.width * 0.1, -hb.size.height * 0.1), CGPointMake(CGRectGetMidX(hb), CGRectGetMidY(hb)));
        if (!believable) { CLDAmbientOff(host2); CLDAmbientWhy(@"picture band not believable"); return; }
        CLDAmbientGlow *g = objc_getAssociatedObject(host2, kGlowKey);
        if (!g) {
            g = [[CLDAmbientGlow alloc] initWithFrame:area];
            objc_setAssociatedObject(host2, kGlowKey, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            if (!gHosts) gHosts = [NSHashTable weakObjectsHashTable];
            [gHosts addObject:host2];
        }
        // Right above the branch that holds the video view: under everything else TikTok draws on the page.
        UIView *branch = pv2;
        while (branch.superview && branch.superview != host2) branch = branch.superview;
        if (g.superview != host2) [host2 insertSubview:g aboveSubview:branch];
        else if ([host2.subviews indexOfObject:g] != [host2.subviews indexOfObject:branch] + 1) [host2 insertSubview:g aboveSubview:branch];
        if (!CGRectEqualToRect(g.frame, area)) g.frame = area;
        [g setBand:CGRectOffset(band, -area.origin.x, -area.origin.y)];
        CGImageRef soft = softened ? CGImageRetain((__bridge CGImageRef)softened) : CLDSoftened(img.CGImage);
        [g takeSoft:soft engine:e2];
        CGImageRelease(soft);
        static int n;
        if (n++ < 3) CLDLog(@"ambient: glow around %@ in %@ (picture rows %.2f–%.2f)", NSStringFromCGRect(band), NSStringFromCGRect(area), top, bottom);
    };
    if (!pbuf) { apply(nil, nil); return; }
    gSampling = YES;
    dispatch_async(CLDAmbientQueue(), ^{
        UIImage *img = nil;
        id soft = nil;
        @autoreleasepool { img = CLDFrameFromBuffer(pbuf); soft = CFBridgingRelease(CLDSoftened(img.CGImage)); }
        CVPixelBufferRelease(pbuf);
        dispatch_async(dispatch_get_main_queue(), ^{ gSampling = NO; apply(img, soft); });
    });
}

// The engine playing on screen right now (also used by «Пропуск спонсоров» for the time and the seek).
id CLDPlayingEngine(void) {
    id best = nil;
    for (id e in gEngines.allObjects) {
        if (CLDNumberFrom(e, NSSelectorFromString(@"playbackState")) != 1) continue;
        UIView *pv = CLDSafeKV(e, @"playerView");
        if ([pv isKindOfClass:UIView.class] && pv.window && pv.window.isKeyWindow) return e;
        if (!best) best = e;
    }
    return best;
}

// 2.1.114: the glass tab bar draws the playing video under it from the same frames (UI/Components/CLDMetalGlass.m)
NSArray *CLDPlayingEngines(void) { return gEngines.allObjects ?: @[]; }
CGRect CLDVideoDrawingRect(UIView *pv) { return CLDDrawingRect(pv); }
BOOL CLDVideoFilled(id engine, UIView *pv) { return CLDNumberFrom(engine, NSSelectorFromString(@"scaleMode")) >= 2 || CLDDrawnFilled(pv); }

%hook TTVideoEngine
- (void)play {
    %orig;
    if (!gEngines) gEngines = [NSHashTable weakObjectsHashTable];
    [gEngines addObject:self];
    // the glow comes with the video, not up to 0.35 s after it
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.08 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        @try { CLDAmbientTick(); } @catch (__unused NSException *ex) {}
    });
}
%end

// Photo posts: a page is a cell with its picture fitted in it. The glow lies behind the picture and is made once a picture.
@interface AWEPlayPhotoAlbumViewCell : UICollectionViewCell
- (UIImageView *)imageView;
- (BOOL)isInHalfPanel;
- (id)delegate;
@end
static NSHashTable<UICollectionViewCell *> *gPhotoCells;
// 24.12 (Saved 337973: «под описанием баг, серый блок какой то»): the room round a photo is painted with a colour TikTok names
// ConstBGInverse, a dark plate, and a theme gave it a page's grey: a strip over the tab bar and one at the top. Round a photo in
// the feed it is black, as round a video. Everything between the photo and the feed's own cell is looked at.
static BOOL CLDDarkPlate(CGColorRef c) {
    if (!c || CGColorSpaceGetModel(CGColorGetColorSpace(c)) != kCGColorSpaceModelRGB || CGColorGetNumberOfComponents(c) < 4) return NO;
    const CGFloat *p = CGColorGetComponents(c);
    CGFloat top = MAX(p[0], MAX(p[1], p[2]));
    return p[3] > 0.5 && top > 0.004 && top <= 0.34;
}
static void CLDPhotoFrame(AWEPlayPhotoAlbumViewCell *cell) {
    if (!cell.window) return;
    if ([cell respondsToSelector:@selector(isInHalfPanel)] && [cell isInHalfPanel]) return;
    id owner = [cell respondsToSelector:@selector(delegate)] ? [cell delegate] : nil;
    SEL page = NSSelectorFromString(@"isPresentedInFullPage");
    if ([owner respondsToSelector:page] && ((BOOL (*)(id, SEL))objc_msgSend)(owner, page)) return;   // on a page with words
    UIView *feed = cell.superview;
    int n = 0;
    while (feed && n++ < 16 && ![feed isKindOfClass:UITableViewCell.class] && ![feed isKindOfClass:UICollectionViewCell.class]) feed = feed.superview;
    if (!feed || n > 16 || feed.bounds.size.height < 400) return;
    for (UIView *v = cell.contentView; v; v = v.superview) {
        if (CLDDarkPlate(v.layer.backgroundColor)) {
            static int told;
            if (told++ < 4) CLDLog(@"photo post: %@ round the photo was a page's grey, black now", NSStringFromClass(v.class));
            v.backgroundColor = UIColor.blackColor;
        }
        if (v == feed) break;
    }
}
static void CLDPhotoGlow(AWEPlayPhotoAlbumViewCell *cell) {
    CLDAmbientGlow *g = objc_getAssociatedObject(cell, kGlowKey);
    UIImageView *iv = [cell respondsToSelector:@selector(imageView)] ? [cell imageView] : nil;
    UIView *page = cell.contentView, *branch = [iv isKindOfClass:UIImageView.class] ? iv : nil;
    while (branch && branch.superview && branch.superview != page) branch = branch.superview;
    CGRect b = page.bounds, r = branch.superview ? [iv convertRect:iv.bounds toView:page] : CGRectZero;
    UIImage *img = iv.image;
    BOOL want = CLDAmbientOn() && img.CGImage && branch.superview && !iv.hidden && b.size.height > 300 && r.size.height > 40;
    if (want && [cell respondsToSelector:@selector(isInHalfPanel)] && [cell isInHalfPanel]) want = NO;   // the comments are open
    if (want) {
        // the picture itself may be fitted inside a bigger view
        CGFloat k = MIN(r.size.width / img.size.width, r.size.height / img.size.height);
        if (iv.contentMode == UIViewContentModeScaleAspectFit) r = CGRectInset(r, (r.size.width - img.size.width * k) / 2, (r.size.height - img.size.height * k) / 2);
        want = CLDBarred(CGRectGetMinY(r), b.size.height - CGRectGetMaxY(r), b.size.height) || CLDBarred(CGRectGetMinX(r), b.size.width - CGRectGetMaxX(r), b.size.width)
            || b.size.height - r.size.height > 48;
    }
    if (!want) {
        if (g) { [g removeFromSuperview]; objc_setAssociatedObject(cell, kGlowKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        return;
    }
    if (!g) {
        g = [[CLDAmbientGlow alloc] initWithFrame:b];
        objc_setAssociatedObject(cell, kGlowKey, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (!CGRectEqualToRect(g.frame, b)) g.frame = b;
    if (g.superview != page || [page.subviews indexOfObject:g] + 1 != [page.subviews indexOfObject:branch]) [page insertSubview:g belowSubview:branch];
    static const void *kOfKey = &kOfKey;   // on the glow: the picture it was made of
    if (objc_getAssociatedObject(g, kOfKey) == img) return;
    objc_setAssociatedObject(g, kOfKey, img, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak CLDAmbientGlow *wg = g;
    dispatch_async(CLDAmbientQueue(), ^{
        id soft = nil;
        @autoreleasepool { soft = CFBridgingRelease(CLDSoftened(img.CGImage)); }
        dispatch_async(dispatch_get_main_queue(), ^{
            CLDAmbientGlow *g2 = wg;
            if (soft && objc_getAssociatedObject(g2, kOfKey) == img) [g2 takeSoft:(__bridge CGImageRef)soft engine:img];
        });
    });
}
%group PhotoGlow
%hook AWEPlayPhotoAlbumViewCell
- (void)layoutSubviews {
    %orig;
    if (!gPhotoCells) gPhotoCells = [NSHashTable weakObjectsHashTable];
    [gPhotoCells addObject:(UICollectionViewCell *)self];
    @try { CLDPhotoFrame((AWEPlayPhotoAlbumViewCell *)self); CLDPhotoGlow((AWEPlayPhotoAlbumViewCell *)self); } @catch (__unused NSException *e) {}
}
- (void)updateBackgroundColorWithColorName:(id)name {
    %orig;
    @try { CLDPhotoFrame((AWEPlayPhotoAlbumViewCell *)self); } @catch (__unused NSException *e) {}
}
- (void)prepareForReuse {
    %orig;
    CLDAmbientGlow *g = objc_getAssociatedObject(self, kGlowKey);
    if (!g) return;
    [g removeFromSuperview];
    objc_setAssociatedObject(self, kGlowKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
%end
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    if (!objc_getClass("TTVideoEngine")) return;
    %init;
    if (objc_getClass("AWEPlayPhotoAlbumViewCell")) %init(PhotoGlow);
    [NSNotificationCenter.defaultCenter addObserverForName:CLDSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) {
        for (AWEPlayPhotoAlbumViewCell *c in gPhotoCells.allObjects) if (c.window) @try { CLDPhotoGlow(c); } @catch (__unused NSException *e) {}
    }];
    // 2.1.92: the reference's pace, a look every 0.35 s
    NSTimer *tick = [NSTimer scheduledTimerWithTimeInterval:0.35 repeats:YES block:^(__unused NSTimer *t) {
        if (!gEngines.count && !gHosts.count) return;
        static unsigned n;   // «Режим производительности»: half as often
        if ((n++ & 1) && [CLDSettings.shared perfMode]) return;
        @try { CLDAmbientTick(); } @catch (__unused NSException *e) {}
    }];
    tick.tolerance = 0.1;
}
