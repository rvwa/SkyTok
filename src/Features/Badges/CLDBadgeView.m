// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import <objc/runtime.h>
#import "CLDPicture.h"
#import "CLDInfoCard.h"
#import "CLDBadgeView.h"
#import "CLDLoc.h"
#import "CLDRegistry.h"
#import "CLDTheme.h"
#import "CLDBadgeAssets.h"
#import "CLDBadgeArt.h"
#import "CLDHostTheme.h"
#import "CLDM3Foot.h"
#import "CLDM3Motion.h"

// 19.12 (owner, Saved 331892: «как в идеале должен выглядеть комментарий: красиво расположены бейджи»): 3 pt between badges,
// as the reference sets each badge picture in the name's text (BadgeSpan, gap 3 dp).
static CGFloat CLDGap(CGFloat h) { (void)h; return 3; }

// Custom badge pictures: memory + Caches/skytok-badges (URLs are versioned, so a file
// never goes stale). The callback runs on the main queue, possibly right away.
void CLDBadgeImage(NSString *url, void (^cb)(UIImage *img)) {
    static NSCache *mem;
    static NSMutableDictionary<NSString *, NSMutableArray *> *waiting;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ mem = CLDPictureCache(8); waiting = [NSMutableDictionary dictionary]; });
    if (!url.length) return;
    UIImage *hit = [mem objectForKey:url];
    if (hit) { cb(hit); return; }
    NSString *dir = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject
                     stringByAppendingPathComponent:@"skytok-badges"];
    NSString *file = [dir stringByAppendingPathComponent:
        [[url componentsSeparatedByCharactersInSet:NSCharacterSet.alphanumericCharacterSet.invertedSet] componentsJoinedByString:@"_"]];
    UIImage *disk = CLDPictureFile(file, 400);
    if (disk) { CLDPictureKeep(mem, disk, url); cb(disk); return; }
    if (waiting[url]) { [waiting[url] addObject:[cb copy]]; return; }
    waiting[url] = [NSMutableArray arrayWithObject:[cb copy]];
    [[NSURLSession.sharedSession dataTaskWithURL:[NSURL URLWithString:url] completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        UIImage *img = d.length && d.length < 512 * 1024 ? CLDPictureData(d, 400) : nil;
        if (img) {
            [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
            [d writeToFile:file atomically:YES];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            NSArray *cbs = waiting[url];
            [waiting removeObjectForKey:url];
            if (!img) return;
            CLDPictureKeep(mem, img, url);
            for (void (^c)(UIImage *) in cbs) c(img);
        });
    }] resume];
}

// 0.84 drawn glyphs (template images, the badge's gradient fills them):
//  cld:helper — «Помощь в разработке», the owner's picture: a gear ring with soft rounded teeth and a
//               four-point star in the middle.
//  cld:custom — a custom badge: a rosette seal with a brush cut out of it («your own», not a stock badge).
static UIImage *CLDDrawnGlyph(NSString *name, CGFloat pointSize) {
    static NSCache<NSString *, UIImage *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = CLDCacheOf(80); });
    NSString *key = [NSString stringWithFormat:@"%@|%.0f", name, pointSize];
    UIImage *hit = [cache objectForKey:key];
    if (hit) return hit;
    CGFloat S = pointSize * 1.15;
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.opaque = NO;
    UIImage *img = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(S, S) format:fmt] imageWithActions:^(UIGraphicsImageRendererContext *rc) {
        CGContextRef cx = rc.CGContext;
        CGFloat c = S / 2;
        [UIColor.blackColor setFill];
        if ([name isEqualToString:@"cld:poop"]) {
            // 2.1.48 (owner: «бейдж dolbaeb, на его картинке смайлик какашки»): three soft tiers with a curled tip, two eyes and
            // a smile cut out of the bottom tier
            UIBezierPath *p = [UIBezierPath bezierPath];
            [p appendPath:[UIBezierPath bezierPathWithRoundedRect:CGRectMake(S * 0.06, S * 0.62, S * 0.88, S * 0.30) cornerRadius:S * 0.15]];
            [p appendPath:[UIBezierPath bezierPathWithRoundedRect:CGRectMake(S * 0.16, S * 0.40, S * 0.68, S * 0.27) cornerRadius:S * 0.135]];
            [p appendPath:[UIBezierPath bezierPathWithRoundedRect:CGRectMake(S * 0.27, S * 0.21, S * 0.46, S * 0.23) cornerRadius:S * 0.115]];
            UIBezierPath *tip = [UIBezierPath bezierPath];
            [tip moveToPoint:CGPointMake(S * 0.36, S * 0.24)];
            [tip addQuadCurveToPoint:CGPointMake(S * 0.58, S * 0.04) controlPoint:CGPointMake(S * 0.40, S * 0.06)];
            [tip addQuadCurveToPoint:CGPointMake(S * 0.62, S * 0.24) controlPoint:CGPointMake(S * 0.56, S * 0.16)];
            [tip closePath];
            [p appendPath:tip];
            [p fill];
            CGContextSetBlendMode(cx, kCGBlendModeClear);
            CGFloat er = S * 0.065;
            [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(S * 0.33 - er, S * 0.52 - er, er * 2, er * 2)] fill];
            [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(S * 0.67 - er, S * 0.52 - er, er * 2, er * 2)] fill];
            UIBezierPath *smile = [UIBezierPath bezierPath];
            [smile moveToPoint:CGPointMake(S * 0.34, S * 0.72)];
            [smile addQuadCurveToPoint:CGPointMake(S * 0.66, S * 0.72) controlPoint:CGPointMake(S * 0.5, S * 0.86)];
            smile.lineWidth = MAX(1, S * 0.06);
            smile.lineCapStyle = kCGLineCapRound;
            [smile stroke];
            CGContextSetBlendMode(cx, kCGBlendModeNormal);
        } else if ([name isEqualToString:@"cld:net"] || [name isEqualToString:@"cld:net2"]) {
            // 2.1.62 (owner: «бейдж баг-хантера странно нарисован»): the net hung over its own handle and its mesh turned
            // to mush at badge size. Now: a hoop, the bag hanging to the right of it (half-filled: it reads lighter), one
            // strand down the bag, and the handle from the lower left into the hoop — nothing crosses.
            // 2.1.74 (owner: «верни старые бейджики, но пофикси баг-хантера: он будто лупа с сеткой, и сетка криво сделана»): a
            // round hoop on a handle reads as a magnifier. Now a butterfly net seen from the side: the hoop a tilted ellipse at
            // the top right, the bag a cone hanging from it to the lower right with a straight, even diamond mesh clipped inside
            // it, and a long thin handle from the lower left.
            [UIColor.blackColor setStroke];
            CGFloat lw = MAX(1.2, S * 0.075);
            CGPoint hc = CGPointMake(S * 0.60, S * 0.30);
            CGFloat ra = S * 0.30, rb = S * 0.14, tilt = -28 * M_PI / 180;
            CGPoint (^on)(CGFloat) = ^CGPoint(CGFloat deg) {
                CGFloat t = deg * M_PI / 180, x = ra * cos(t), y = rb * sin(t);
                return CGPointMake(hc.x + x * cos(tilt) - y * sin(tilt), hc.y + x * sin(tilt) + y * cos(tilt));
            };
            CGPoint tip = CGPointMake(S * 0.84, S * 0.90);
            UIBezierPath *bag = [UIBezierPath bezierPath];
            [bag moveToPoint:on(180)];
            for (int d = 180; d >= 0; d -= 10) [bag addLineToPoint:on(d)];   // the hoop's near (lower) half
            [bag addQuadCurveToPoint:tip controlPoint:CGPointMake(S * 0.98, S * 0.52)];
            [bag addQuadCurveToPoint:on(180) controlPoint:CGPointMake(S * 0.50, S * 0.78)];
            [bag closePath];
            [[UIColor colorWithWhite:0 alpha:0.32] setFill];
            [bag fill];
            CGContextSaveGState(cx);
            [bag addClip];
            UIBezierPath *mesh = [UIBezierPath bezierPath];
            CGFloat step = S * 0.16;
            for (CGFloat k = -S; k < 2 * S; k += step) {   // two families of straight lines at ±45°
                [mesh moveToPoint:CGPointMake(k, 0)]; [mesh addLineToPoint:CGPointMake(k + S, S)];
                [mesh moveToPoint:CGPointMake(k, S)]; [mesh addLineToPoint:CGPointMake(k + S, 0)];
            }
            mesh.lineWidth = MAX(0.6, S * 0.03);
            [mesh stroke];
            CGContextRestoreGState(cx);
            bag.lineWidth = lw * 0.55;
            bag.lineJoinStyle = kCGLineJoinRound;
            [bag stroke];
            UIBezierPath *hoop = [UIBezierPath bezierPath];
            for (int d = 0; d <= 360; d += 10) { CGPoint q = on(d); if (d == 0) [hoop moveToPoint:q]; else [hoop addLineToPoint:q]; }
            [hoop closePath];
            hoop.lineWidth = lw;
            hoop.lineJoinStyle = kCGLineJoinRound;
            [hoop stroke];
            CGPoint h0 = CGPointMake(S * 0.06, S * 0.95), h1 = on(200);
            UIBezierPath *handle = [UIBezierPath bezierPath];
            [handle moveToPoint:h0];
            [handle addLineToPoint:h1];
            handle.lineWidth = lw * 1.1;
            handle.lineCapStyle = kCGLineCapRound;
            [handle stroke];
            if ([name isEqualToString:@"cld:net2"]) {
                // level 2: two bands across the handle, cut out of it
                CGContextSetBlendMode(cx, kCGBlendModeClear);
                CGFloat ux = h1.x - h0.x, uy = h1.y - h0.y, len = hypot(ux, uy);
                ux /= len; uy /= len;
                for (int i = 0; i < 2; i++) {
                    CGFloat t = len * (0.42 + 0.18 * i);
                    CGPoint m = CGPointMake(h0.x + ux * t, h0.y + uy * t);
                    UIBezierPath *band = [UIBezierPath bezierPath];
                    [band moveToPoint:CGPointMake(m.x - uy * lw, m.y + ux * lw)];
                    [band addLineToPoint:CGPointMake(m.x + uy * lw, m.y - ux * lw)];
                    band.lineWidth = MAX(0.8, lw * 0.35);
                    [band stroke];
                }
                CGContextSetBlendMode(cx, kCGBlendModeNormal);
            }
        } else if ([name isEqualToString:@"cld:helper"]) {
            // Gear: radius swings between an outer and inner value with 8 rounded teeth.
            UIBezierPath *gear = [UIBezierPath bezierPath];
            const int N = 160;
            CGFloat R0 = S * 0.47, R1 = S * 0.40;
            for (int i = 0; i <= N; i++) {
                double t = (double)i / N * 2 * M_PI;
                double k = 0.5 + 0.5 * cos(8 * t);
                k = k * k * (3 - 2 * k);   // smoothstep: flat-topped, round teeth
                double r = R1 + (R0 - R1) * k;
                CGPoint p = CGPointMake(c + cos(t) * r, c + sin(t) * r);
                if (i == 0) [gear moveToPoint:p]; else [gear addLineToPoint:p];
            }
            [gear closePath];
            // The ring's hole: a gear-shaped inner edge too (as in the picture).
            UIBezierPath *hole = [UIBezierPath bezierPath];
            for (int i = 0; i <= N; i++) {
                double t = (double)i / N * 2 * M_PI;
                double k = 0.5 + 0.5 * cos(8 * t);
                k = k * k * (3 - 2 * k);
                double r = S * 0.27 + S * 0.035 * k;
                CGPoint p = CGPointMake(c + cos(t) * r, c + sin(t) * r);
                if (i == 0) [hole moveToPoint:p]; else [hole addLineToPoint:p];
            }
            [hole closePath];
            [gear appendPath:hole];
            gear.usesEvenOddFillRule = YES;
            [gear fill];
            // Four-point star with concave sides.
            CGFloat a = S * 0.2;
            UIBezierPath *star = [UIBezierPath bezierPath];
            [star moveToPoint:CGPointMake(c, c - a)];
            [star addQuadCurveToPoint:CGPointMake(c + a, c) controlPoint:CGPointMake(c + a * 0.16, c - a * 0.16)];
            [star addQuadCurveToPoint:CGPointMake(c, c + a) controlPoint:CGPointMake(c + a * 0.16, c + a * 0.16)];
            [star addQuadCurveToPoint:CGPointMake(c - a, c) controlPoint:CGPointMake(c - a * 0.16, c + a * 0.16)];
            [star addQuadCurveToPoint:CGPointMake(c, c - a) controlPoint:CGPointMake(c - a * 0.16, c - a * 0.16)];
            [star fill];
        } else {
            // Rosette seal (12 soft points) with a paintbrush cut out.
            UIBezierPath *seal = [UIBezierPath bezierPath];
            const int N = 180;
            for (int i = 0; i <= N; i++) {
                double t = (double)i / N * 2 * M_PI;
                double r = S * (0.44 + 0.04 * cos(12 * t));
                CGPoint p = CGPointMake(c + cos(t) * r, c + sin(t) * r);
                if (i == 0) [seal moveToPoint:p]; else [seal addLineToPoint:p];
            }
            [seal closePath];
            [seal fill];
            UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:S * 0.42 weight:UIImageSymbolWeightBold];
            UIImage *brush = [UIImage systemImageNamed:@"paintbrush.pointed.fill" withConfiguration:cfg] ?: [UIImage systemImageNamed:@"pencil" withConfiguration:cfg];
            if (brush) {
                CGSize bs = brush.size;
                [brush drawInRect:CGRectMake(c - bs.width / 2, c - bs.height / 2, bs.width, bs.height) blendMode:kCGBlendModeDestinationOut alpha:1];
            }
            (void)cx;
        }
    }];
    img = [img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    if (img) [cache setObject:img forKey:key];
    return img;
}

// 2.1.22 (owner: «переделай все иконки бейджей, они должны быть как у маргиТ, бейдж создателя: нотка с короной … но с
// облачком!»): SkyTok's own badges are clouds — a soft cloud filled with the badge's gradient, its sign cut out of it.
// The creator's is a note with a crown. Custom badges keep their own pictures.
// 2.1.31 (owner: «иконки бейджей должны быть без фона: облачко, и над облачком корона, облачко с молотком у разраба»):
// the sign is no longer cut out of a big cloud. A small cloud sits low, the badge's sign stands on it (the creator's: a
// crown), a thin gap of air between them; both take the badge's gradient, nothing behind them.
__attribute__((unused)) static UIImage *CLDCloudGlyph(NSString *symbol, CGFloat pointSize, BOOL owner) {
    static NSCache<NSString *, UIImage *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = CLDCacheOf(24); });
    NSString *key = [NSString stringWithFormat:@"cloud2|%@|%d|%.0f", symbol, owner, pointSize];
    UIImage *hit = [cache objectForKey:key];
    if (hit) return hit;
    CGFloat S = pointSize * 1.15;
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.opaque = NO;
    UIImage *img = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(S, S) format:fmt] imageWithActions:^(__unused UIGraphicsImageRendererContext *rc) {
        [UIColor.blackColor setFill];
        UIBezierPath *cloud = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(S * 0.06, S * 0.64, S * 0.88, S * 0.30) cornerRadius:S * 0.15];
        [cloud appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(S * 0.08, S * 0.52, S * 0.34, S * 0.34)]];
        [cloud appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(S * 0.29, S * 0.42, S * 0.42, S * 0.42)]];
        [cloud appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(S * 0.57, S * 0.53, S * 0.32, S * 0.32)]];
        cloud.usesEvenOddFillRule = NO;
        [cloud fill];
        NSString *name = owner ? @"crown.fill" : symbol;
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:S * (owner ? 0.36 : 0.34) weight:UIImageSymbolWeightBlack];
        UIImage *g = [UIImage systemImageNamed:name withConfiguration:cfg];
        if (!g) return;
        CGSize z = g.size;
        CGFloat k = MIN(1.0, MIN(S * 0.62 / MAX(1, z.width), S * 0.42 / MAX(1, z.height)));
        z = CGSizeMake(z.width * k, z.height * k);
        CGRect at = CGRectMake(S * 0.5 - z.width / 2, S * 0.46 - z.height, z.width, z.height);
        // the gap of air: the sign, a little bigger all round, cut out of the cloud first
        CGFloat gap = MAX(0.6, S * 0.045);
        for (int i = 0; i < 8; i++) {
            CGFloat a = i * M_PI_4;
            [g drawInRect:CGRectOffset(at, cos(a) * gap, sin(a) * gap) blendMode:kCGBlendModeDestinationOut alpha:1];
        }
        [g drawInRect:at blendMode:kCGBlendModeNormal alpha:1];
    }];
    img = [img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    if (img) [cache setObject:img forKey:key];
    return img;
}

UIImage *CLDBadgeSymbol(CLDBadgeDef *def, CGFloat pointSize) {
    NSString *name = def.symbol ?: @"seal.fill";
    // 2.1.32 (owner: «верни иконки бейджей до того, как ты их менял, когда на овнере была корона просто»): the badges'
    // own symbols again, as up to 2.1.22 — no clouds (CLDCloudGlyph is kept below, unused).
    if ([name isEqualToString:@"cld:helper"] || [name isEqualToString:@"cld:custom"] || [name isEqualToString:@"cld:net"] ||
        [name isEqualToString:@"cld:net2"] || [name isEqualToString:@"cld:poop"]) return CLDDrawnGlyph(name, pointSize);
    if ([name isEqualToString:@"cld:tester"]) {
        static UIImage *tester;
        static dispatch_once_t once;
        dispatch_once(&once, ^{
            UIImage *raw = [UIImage imageWithData:[NSData dataWithBytesNoCopy:(void *)cld_badge_tester_png length:sizeof cld_badge_tester_png freeWhenDone:NO]];
            tester = [[UIImage imageWithCGImage:raw.CGImage scale:2 orientation:UIImageOrientationUp] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        });
        if (pointSize >= 40 || !tester) return tester;
        CGFloat s = pointSize * 1.15;   // a symbol at `pointSize` is about this wide
        return [[[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(s, s)] imageWithActions:^(__unused UIGraphicsImageRendererContext *c) {
            [tester drawInRect:CGRectMake(0, 0, s, s)];
        }] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    }
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:pointSize weight:UIImageSymbolWeightBold];
    return [[UIImage systemImageNamed:name withConfiguration:cfg] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

// 0.98: a picture painted in one colour (the reference's «colour»: its shape, filled), cached per picture + colour.
static UIImage *CLDTinted(UIImage *img, uint32_t hex) {
    // 24.12: kept on the picture itself. By its address, a picture freed and another made in its place gave the wrong badge.
    static const void *kTintsKey = &kTintsKey;
    if (!img) return nil;
    NSMutableDictionary<NSNumber *, UIImage *> *made = objc_getAssociatedObject(img, kTintsKey);
    UIImage *hit = made[@(hex)];
    if (hit) return hit;
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.opaque = NO;
    fmt.scale = img.scale;
    UIImage *out = [[[UIGraphicsImageRenderer alloc] initWithSize:img.size format:fmt] imageWithActions:^(UIGraphicsImageRendererContext *c) {
        CGRect r = (CGRect){CGPointZero, img.size};
        [img drawInRect:r];
        [[CLDTheme colorFromHex:hex] setFill];
        UIRectFillUsingBlendMode(r, kCGBlendModeSourceIn);
    }];
    out = [out imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
    if (out) {
        if (!made) { made = [NSMutableDictionary dictionary]; objc_setAssociatedObject(img, kTintsKey, made, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        if (made.count >= 4) [made removeAllObjects];
        made[@(hex)] = out;
    }
    return out ?: img;
}

// 2.1.97 (owner: «переделай бейджи… они без фона должны быть, прям все перенеси», the sheet «Бейджи SkyTok»): each built-in
// badge is the owner's drawing itself — no shape, no gradient, no symbol (glyph tag 3: drawn as it is, never clipped round).
// Bug Hunter II has its golden net. Custom and other mods' badges keep their own pictures.
static UIImage *CLDBadgeArt(CLDBadgeDef *def) {
    if (!def.bid.length || def.custom || def.external || def.imageURL) return nil;
    NSString *key = [def.symbol isEqualToString:@"cld:net2"] ? @"bughunter2" : def.bid;
    static NSMutableDictionary<NSString *, id> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSMutableDictionary dictionary]; });
    id hit = cache[key];
    if (hit) return hit == NSNull.null ? nil : hit;
    const unsigned char *bytes = NULL; size_t length = 0;
    UIImage *img = CLDBadgeArtData(key, &bytes, &length)
        ? [UIImage imageWithData:[NSData dataWithBytesNoCopy:(void *)bytes length:length freeWhenDone:NO] scale:3] : nil;
    img = [img imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
    cache[key] = img ?: (id)NSNull.null;
    return img;
}

// 23.12 (owner: «размер и положение бейджей возьми с эталона», «сделай отображение более чётким и безошибочным в любых
// ситуациях»). One picture of a badge for every place that shows it, made as the reference makes its own:
//  - the empty margin round the drawing is cut off, so a badge is as tall as the letters beside it whatever its file is;
//  - as wide as the drawing's proportions ask, never squeezed into a square;
//  - drawn once at the exact pixels it takes on the screen (a layer shrinking a 288 px file to 40 px blurred and shimmered).
static CGRect CLDInkRect(CGImageRef cg, BOOL *solid) {   // where the picture has anything, in its pixels; solid: no see-through corner
    size_t W = cg ? CGImageGetWidth(cg) : 0, H = cg ? CGImageGetHeight(cg) : 0;
    CGRect all = CGRectMake(0, 0, W, H);
    if (solid) *solid = NO;
    if (!W || !H) return CGRectZero;
    CGImageAlphaInfo ai = CGImageGetAlphaInfo(cg);
    if (ai == kCGImageAlphaNone || ai == kCGImageAlphaNoneSkipLast || ai == kCGImageAlphaNoneSkipFirst) { if (solid) *solid = YES; return all; }
    CGFloat k = MIN(1, 512.0 / MAX(W, H));   // big files are measured on a small copy
    size_t w = MAX((size_t)1, (size_t)lround(W * k)), h = MAX((size_t)1, (size_t)lround(H * k));
    uint8_t *a = calloc(w * h, 1);
    CGContextRef c = a ? CGBitmapContextCreate(a, w, h, 8, w, NULL, (CGBitmapInfo)kCGImageAlphaOnly) : NULL;
    if (!c) { free(a); return all; }
    CGContextDrawImage(c, CGRectMake(0, 0, w, h), cg);
    CGContextRelease(c);
    size_t l = w, t = h, r = 0, b = 0;
    for (size_t y = 0; y < h; y++) for (size_t x = 0; x < w; x++) {
        if (a[y * w + x] < 8) continue;
        l = MIN(l, x); r = MAX(r, x + 1); t = MIN(t, y); b = MAX(b, y + 1);
    }
    if (solid && r > l && b > t) *solid = a[t * w + l] > 200 && a[t * w + r - 1] > 200 && a[(b - 1) * w + l] > 200 && a[(b - 1) * w + r - 1] > 200;
    free(a);
    if (r <= l || b <= t) return all;
    return CGRectIntersection(all, CGRectIntegral(CGRectMake(l / k, t / k, (r - l) / k, (b - t) / k)));
}
@interface CLDBadgeSource : NSObject
@property (nonatomic, strong) UIImage *image;   // the drawing without its margin, whole resolution
@property (nonatomic) BOOL solid;               // a photo: it gets soft corners
@property (nonatomic) CGFloat aspect;           // width / height, 0.5 … 2.5
@end
@implementation CLDBadgeSource @end
static CLDBadgeSource *CLDBadgeCut(UIImage *img) {
    CGImageRef cg = img.CGImage;
    if (!cg) return nil;
    BOOL solid = NO;
    CGRect ink = CLDInkRect(cg, &solid);
    if (ink.size.width < 1 || ink.size.height < 1) return nil;
    CGImageRef part = CGImageCreateWithImageInRect(cg, ink);
    if (!part) return nil;
    CLDBadgeSource *s = [CLDBadgeSource new];
    s.image = [UIImage imageWithCGImage:part scale:1 orientation:img.imageOrientation];
    s.solid = solid;
    s.aspect = MAX(0.5, MIN(2.5, ink.size.width / ink.size.height));
    CGImageRelease(part);
    return s;
}
static NSString *CLDBadgeKey(CLDBadgeDef *d) {
    return [NSString stringWithFormat:@"%@|%@|%@|%x|%x|%d%x", d.bid ?: @"", d.symbol ?: @"", d.imageURL ?: @"", d.c1, d.c2, d.hasTint, d.hasTint ? d.tintHex : 0];
}
static UIImage *CLDGlyphPicture(CLDBadgeDef *d, CGFloat side);
// nil only when the badge has nothing to draw; waiting: its own picture is on its way, this is its sign meanwhile.
static CLDBadgeSource *CLDBadgeSourceOf(CLDBadgeDef *d, BOOL *waiting) {
    static NSCache<NSString *, CLDBadgeSource *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; cache.countLimit = 80; });
    if (waiting) *waiting = NO;
    if (!d) return nil;
    NSString *key = CLDBadgeKey(d);
    CLDBadgeSource *hit = [cache objectForKey:key];
    if (hit) return hit;
    UIImage *art = CLDBadgeArt(d);
    __block UIImage *own = nil;
    if (!art && d.imageURL.length) {
        __block BOOL now = YES;
        CLDBadgeImage(d.imageURL, ^(UIImage *img) { if (now) own = img; });   // in memory or on disk: this very call
        now = NO;
        if (own && d.hasTint) own = CLDTinted(own, d.tintHex);
    }
    CLDBadgeSource *s = CLDBadgeCut(art ?: own);
    if (s) { [cache setObject:s forKey:key]; return s; }
    if (d.imageURL.length && !art && !own) {
        if (waiting) *waiting = YES;
        CLDBadgeSource *sign = [cache objectForKey:[key stringByAppendingString:@"|sign"]];
        if (!sign && (sign = CLDBadgeCut(CLDGlyphPicture(d, 64)))) [cache setObject:sign forKey:[key stringByAppendingString:@"|sign"]];
        return sign;
    }
    if ((s = CLDBadgeCut(CLDGlyphPicture(d, 64)))) [cache setObject:s forKey:key];
    return s;
}
static CGFloat CLDPixel(CGFloat v) { CGFloat k = UIScreen.mainScreen.scale ?: 3; return round(v * k) / k; }
static UIImage *CLDBadgeDraw(CLDBadgeSource *s, CGSize box, CGRect at) {
    if (!s.image || box.width <= 0 || box.height <= 0) return nil;
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.opaque = NO;
    fmt.scale = UIScreen.mainScreen.scale ?: 3;
    UIImage *out = [[[UIGraphicsImageRenderer alloc] initWithSize:box format:fmt] imageWithActions:^(UIGraphicsImageRendererContext *rc) {
        CGContextSetInterpolationQuality(rc.CGContext, kCGInterpolationHigh);
        if (s.solid) [[UIBezierPath bezierPathWithRoundedRect:at cornerRadius:MIN(at.size.width, at.size.height) * 0.22] addClip];
        [s.image drawInRect:at];
    }];
    return [out imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
}
static CGRect CLDFitRect(CGSize img, CGSize box) {   // the proportions kept, centred
    if (img.width <= 0 || img.height <= 0) return CGRectMake(0, 0, box.width, box.height);
    CGFloat k = MIN(box.width / img.width, box.height / img.height);
    CGFloat w = img.width * k, h = img.height * k;
    return CGRectMake((box.width - w) / 2, (box.height - h) / 2, w, h);
}
CGFloat CLDBadgeWidth(CLDBadgeDef *d, CGFloat h) {
    CLDBadgeSource *s = CLDBadgeSourceOf(d, NULL);
    return MAX(1, CLDPixel(h * (s ? s.aspect : 1)));
}
UIImage *CLDBadgeShot(CLDBadgeDef *d, CGFloat h, BOOL *waiting) {
    static NSCache<NSString *, UIImage *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; cache.countLimit = 160; });
    BOOL wait = NO;
    CLDBadgeSource *s = CLDBadgeSourceOf(d, &wait);
    if (waiting) *waiting = wait;
    if (!s || h <= 0) return nil;
    NSString *key = [NSString stringWithFormat:@"%@|%d|%.2f", CLDBadgeKey(d), wait, h];
    UIImage *hit = [cache objectForKey:key];
    if (hit) return hit;
    CGSize box = CGSizeMake(MAX(1, CLDPixel(h * s.aspect)), h);
    UIImage *img = CLDBadgeDraw(s, box, CLDFitRect(s.image.size, box));
    if (img) [cache setObject:img forKey:key];
    return img;
}
// `then` once, on the main queue, when a badge's own picture has come (never when it is here already or cannot be had).
void CLDBadgeWhenHere(CLDBadgeDef *d, void (^then)(void)) {
    BOOL wait = NO;
    CLDBadgeSourceOf(d, &wait);
    if (!wait || !then) return;
    CLDBadgeImage(d.imageURL, ^(__unused UIImage *img) { dispatch_async(dispatch_get_main_queue(), then); });
}

// 2.1.72 (owner sent the sheet of badges back redrawn: every badge a Material 3 Expressive shape — cookies, flowers,
// clovers, bursts, an arch, a pill, a hexagon — in its gradient, with a dark symbol on it). The shape of each built-in
// badge, in a box; nil for a badge with no shape of its own (custom pictures keep theirs).
static BOOL gShapesForAll = NO;
static BOOL CLDBadgeShapesOn(void) { return gShapesForAll; }
UIBezierPath *CLDCoverShape(NSString *bid, CGRect r);
static UIBezierPath *CLDWavyShape(CGRect r, int n, CGFloat amp, CGFloat phase, CGFloat sharp) {
    CGPoint c = CGPointMake(CGRectGetMidX(r), CGRectGetMidY(r));
    CGFloat R = MIN(r.size.width, r.size.height) / 2;
    UIBezierPath *p = [UIBezierPath bezierPath];
    const int steps = 240;
    for (int i = 0; i <= steps; i++) {
        CGFloat th = 2 * M_PI * i / steps - M_PI_2;
        CGFloat t = (cos(n * (th + M_PI_2) + phase) + 1) / 2;   // 1 at a bump, 0 between
        CGFloat k = 1 - amp * (1 - pow(t, sharp));
        CGPoint q = CGPointMake(c.x + cos(th) * R * k, c.y + sin(th) * R * k);
        if (i == 0) [p moveToPoint:q]; else [p addLineToPoint:q];
    }
    [p closePath];
    return p;
}
static UIBezierPath *CLDArchShape(CGRect r, CGFloat top) {
    CGFloat w = r.size.width, h = r.size.height, x = r.origin.x, y = r.origin.y, rt = w * top, rb = w * 0.14;
    UIBezierPath *p = [UIBezierPath bezierPath];
    [p moveToPoint:CGPointMake(x, y + rt)];
    [p addArcWithCenter:CGPointMake(x + rt, y + rt) radius:rt startAngle:M_PI endAngle:-M_PI_2 clockwise:YES];
    [p addLineToPoint:CGPointMake(x + w - rt, y)];
    [p addArcWithCenter:CGPointMake(x + w - rt, y + rt) radius:rt startAngle:-M_PI_2 endAngle:0 clockwise:YES];
    [p addLineToPoint:CGPointMake(x + w, y + h - rb)];
    [p addArcWithCenter:CGPointMake(x + w - rb, y + h - rb) radius:rb startAngle:0 endAngle:M_PI_2 clockwise:YES];
    [p addLineToPoint:CGPointMake(x + rb, y + h)];
    [p addArcWithCenter:CGPointMake(x + rb, y + h - rb) radius:rb startAngle:M_PI_2 endAngle:M_PI clockwise:YES];
    [p closePath];
    return p;
}
static UIBezierPath *CLDRoundedPolygon(CGRect r, int sides, CGFloat rot, CGFloat round) {
    CGPoint c = CGPointMake(CGRectGetMidX(r), CGRectGetMidY(r));
    CGFloat R = MIN(r.size.width, r.size.height) / 2;
    NSMutableArray<NSValue *> *pts = [NSMutableArray array];
    for (int i = 0; i < sides; i++) {
        CGFloat a = rot + 2 * M_PI * i / sides;
        [pts addObject:[NSValue valueWithCGPoint:CGPointMake(c.x + cos(a) * R, c.y + sin(a) * R)]];
    }
    UIBezierPath *p = [UIBezierPath bezierPath];
    for (int i = 0; i < sides; i++) {
        CGPoint a = pts[(i + sides - 1) % sides].CGPointValue, b = pts[i].CGPointValue, n = pts[(i + 1) % sides].CGPointValue;
        CGPoint p1 = CGPointMake(b.x + (a.x - b.x) * round, b.y + (a.y - b.y) * round);
        CGPoint p2 = CGPointMake(b.x + (n.x - b.x) * round, b.y + (n.y - b.y) * round);
        if (i == 0) [p moveToPoint:p1]; else [p addLineToPoint:p1];
        [p addQuadCurveToPoint:p2 controlPoint:b];
    }
    [p closePath];
    return p;
}
UIBezierPath *CLDBadgeShape(NSString *bid, CGRect r) {
    if (!bid.length || r.size.width < 2) return nil;
    if (!CLDBadgeShapesOn()) return nil;   // 2.1.74 (owner: «верни старые бейджики»): the shapes stay for the player's cover only
    static NSDictionary<NSString *, NSArray *> *wavy;   // id → {bumps, depth, phase, sharpness}
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        wavy = @{ @"owner":     @[@12, @0.06, @0, @1.0],      // cookie, twelve soft scallops
                  @"developer": @[@8, @0.07, @0, @1.0],       // cookie of eight
                  @"supporter": @[@8, @0.11, @0, @0.8],       // flower
                  @"old":       @[@4, @0.12, @(M_PI), @0.7],  // puffy square
                  @"bughunter": @[@4, @0.20, @(M_PI), @0.6],  // four-leaf clover
                  @"tester":    @[@4, @0.14, @(M_PI), @0.7],
                  @"manager":   @[@4, @0.12, @(M_PI), @0.8],
                  @"helper":    @[@8, @0.14, @0, @1.6],       // sunny
                  @"idea":      @[@8, @0.06, @0, @0.7],       // puffy
                  @"media":     @[@10, @0.20, @0, @3.0],      // burst
                  @"dolbaeb":   @[@16, @0.18, @0, @3.0] };
    });
    NSArray *w = wavy[bid];
    if (w) return CLDWavyShape(r, [w[0] intValue], [w[1] doubleValue], [w[2] doubleValue], [w[3] doubleValue]);
    CGFloat side = MIN(r.size.width, r.size.height);
    if ([bid isEqualToString:@"friend"]) return [UIBezierPath bezierPathWithOvalInRect:r];
    if ([bid isEqualToString:@"sweet"]) return CLDArchShape(r, 0.5);
    if ([bid isEqualToString:@"zhyrny"]) return CLDArchShape(r, 0.42);
    if ([bid isEqualToString:@"promocoder"] || [bid isEqualToString:@"promocoder_secret"])
        return [UIBezierPath bezierPathWithRoundedRect:r cornerRadius:side * 0.28];
    if ([bid isEqualToString:@"burgerking"]) return CLDRoundedPolygon(r, 6, -M_PI_2, 0.22);
    if ([bid isEqualToString:@"artist"]) {   // a pill lying from the lower left to the upper right
        CGFloat len = side * 1.18, thick = side * 0.66;
        UIBezierPath *p = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(-len / 2, -thick / 2, len, thick) cornerRadius:thick / 2];
        [p applyTransform:CGAffineTransformMakeRotation(-M_PI_4)];
        [p applyTransform:CGAffineTransformMakeTranslation(CGRectGetMidX(r), CGRectGetMidY(r))];
        return p;
    }
    return nil;
}
UIBezierPath *CLDCoverShape(NSString *bid, CGRect r) {   // the same shapes for pictures that are not badges (the player's cover)
    BOOL was = gShapesForAll;
    gShapesForAll = YES;
    UIBezierPath *p = CLDBadgeShape(bid, r);
    gShapesForAll = was;
    return p;
}
// 24.12 (owner: «возьми их визуал полностью с эталона, то что их 4, и они переливаются цветами бейджей, которые есть»): the
// folded badges are always four circles in a square of 86 % of the row (radius 22 % of it, centres half of it apart), and one
// blend of all the folded badges' colours runs across them from corner to corner. Drawn once for a set of colours and a size.
static UIImage *CLDDotsShot(NSArray<UIColor *> *cols, CGFloat h) {
    static NSCache<NSString *, UIImage *> *shots;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shots = [NSCache new]; shots.countLimit = 48; });
    NSMutableString *key = [NSMutableString stringWithFormat:@"%.2f", h];
    NSMutableArray *cg = [NSMutableArray array];
    for (UIColor *c in cols) {
        CGFloat r = 0, g = 0, b = 0;
        [c getRed:&r green:&g blue:&b alpha:NULL];
        [key appendFormat:@"/%02x%02x%02x", (int)lround(r * 255), (int)lround(g * 255), (int)lround(b * 255)];
        [cg addObject:(id)c.CGColor];
    }
    UIImage *known = [shots objectForKey:key];
    if (known || !cg.count) return known;
    if (cg.count == 1) [cg addObject:cg[0]];
    known = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(h, h)] imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGContextRef c = ctx.CGContext;
        CGFloat side = h * 0.86, left = (h - side) / 2, r = side * 0.22;
        for (int i = 0; i < 4; i++)
            CGContextAddEllipseInRect(c, CGRectMake(left + side * (0.25 + 0.5 * (i % 2)) - r, left + side * (0.25 + 0.5 * (i / 2)) - r, r * 2, r * 2));
        CGContextClip(c);
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGGradientRef g = CGGradientCreateWithColors(cs, (__bridge CFArrayRef)cg, NULL);
        CGContextDrawLinearGradient(c, g, CGPointMake(left, left), CGPointMake(left + side, left + side),
                                    kCGGradientDrawsBeforeStartLocation | kCGGradientDrawsAfterEndLocation);
        CGGradientRelease(g); CGColorSpaceRelease(cs);
    }];
    [shots setObject:known forKey:key];
    return known;
}
// 2.1.22 (owner: «сделай, что бейджи листаются, но только если их, например, «6+»»): a row with more badges than room
// fills the room and scrolls sideways under a finger (the chips sit in a clipping strip, so the particles above the row
// are not cut off); «+N» is left only for a room too small for two badges.
@interface CLDBadgeView () <UIGestureRecognizerDelegate>
@end
@implementation CLDBadgeView {
    NSArray<CLDBadgeDef *> *_defs;
    NSMutableArray<UIView *> *_chips;
    UILabel *_more;          // "+N"
    UIView *_dots;           // past two badges, the rest folded into four dots (CLDDotsShot)
    NSUInteger _visible;     // chips laid out (the rest is counted in _more)
    UIView *_strip;          // 2.1.22: holds the chips, clips them while the row scrolls
    CGFloat _scroll, _panFrom;
    BOOL _scrolls, _panning;
    CGFloat _room;           // the width the last -widthForHeight:maxWidth: was asked for
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _chips = [NSMutableArray array];
        _more = [UILabel new];
        _more.textAlignment = NSTextAlignmentCenter;
        _more.textColor = UIColor.whiteColor;
        _more.backgroundColor = [UIColor colorWithWhite:0.45 alpha:0.9];
        _more.clipsToBounds = YES;
        _more.hidden = YES;
        _strip = [UIView new];
        _strip.clipsToBounds = YES;
        _strip.userInteractionEnabled = NO;
        [self addSubview:_strip];
        [self addSubview:_more];
        _dots = [UIView new];
        _dots.userInteractionEnabled = NO;
        _dots.hidden = YES;
        _dots.layer.contentsGravity = kCAGravityResize;
        _dots.isAccessibilityElement = YES;
        _dots.accessibilityLabel = CLDL(@"Значки");
        _dots.accessibilityTraits = UIAccessibilityTraitButton;
        [self addSubview:_dots];
        [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(cldTap:)]];
        UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(cldPan:)];
        pan.delegate = self;
        [self addGestureRecognizer:pan];
    }
    return self;
}

- (void)applyBadges:(NSArray<CLDBadgeDef *> *)defs {
    BOOL same = defs.count == _defs.count;
    for (NSUInteger i = 0; same && i < defs.count; i++) same = [CLDBadgeKey(defs[i]) isEqualToString:CLDBadgeKey(_defs[i])];
    _defs = [defs copy];
    self.hidden = defs.count == 0;
    if (same) return;   // called on every layout pass; rebuild only on change
    for (UIView *c in _chips) [c removeFromSuperview];
    [_chips removeAllObjects];
    for (CLDBadgeDef *def in defs) {
        // a plain view with the picture in its layer: no image view of TikTok's or the mod's rules for them touches it
        UIView *chip = [UIView new];
        chip.layer.contentsGravity = kCAGravityResize;
        chip.isAccessibilityElement = YES;
        chip.accessibilityLabel = def.title;
        chip.accessibilityTraits = UIAccessibilityTraitButton;
        [_strip addSubview:chip];
        [_chips addObject:chip];
        __weak typeof(self) ws = self;
        CLDBadgeWhenHere(def, ^{ [ws pictureCame:def]; });
    }
    _scroll = 0;
    [self setNeedsLayout];
}
// A badge's own picture has come: it may be wider or narrower than the sign that stood for it.
- (void)pictureCame:(CLDBadgeDef *)def {
    if (![_defs containsObject:def]) return;
    CGFloat h = self.bounds.size.height, w = h > 0 && _room > 0 ? [self widthForHeight:h maxWidth:_room] : 0;
    if (w > 0 && fabs(w - self.bounds.size.width) > 0.2) { CGRect f = self.frame; f.size.width = w; self.frame = f; }
    [self setNeedsLayout];
    [self.superview setNeedsLayout];
}

// 2.1.48 (owner: «как должны отображаться бейджики в профиле: если их больше двух, первый и второй отображаются, а
// остальные сворачиваются в такие точки, и при нажатии — окно», photo 25): two chips and a dots chip, everywhere.
// 2.1.54 (owner: «убери эти точки вместо бейджей, сделай как раньше» / «сделай, что точки вместо значков можно
// вырубить»): the folding is a switch now (badges.fold, off by default) and its dots show every badge's colours.
// 2.1.126 (owner 10.12: «как у эталона сделай такие же кружки, если значков много»): as the reference — from three badges on,
// the first stays and the rest become one chip of four circles in a diagonal blend of their colours; on by default.
// 18.12 (the kit, 4/9: «от трёх оставь первый, остальные всегда сверни в точки без переключателя badges.fold»): always.
- (BOOL)folds { return _defs.count > 2; }
- (CGFloat)widthOfFirst:(NSUInteger)n height:(CGFloat)h {   // n badges with the gaps between them
    CGFloat w = 0;
    for (NSUInteger i = 0; i < n && i < _defs.count; i++) w += CLDBadgeWidth(_defs[i], h) + (i ? CLDGap(h) : 0);
    return w;
}
- (NSUInteger)fitCount:(CGFloat)h maxWidth:(CGFloat)maxW {
    if ([self folds]) return maxW >= [self widthOfFirst:1 height:h] + CLDGap(h) + h ? 1 : 0;
    NSUInteger n = _defs.count;
    if ([self widthOfFirst:n height:h] <= maxW) return n;
    if (n == 1) return maxW >= h - 0.5 ? 1 : 0;   // one wide badge in a narrow place: drawn smaller, never swapped for a dot
    // Not all fit: with room for two or more the row scrolls (all chips, 2.1.22); with less, the dots only.
    return n > 2 && maxW >= [self widthOfFirst:2 height:h] ? n : 0;
}

- (CGFloat)widthForHeight:(CGFloat)h maxWidth:(CGFloat)maxW {
    NSUInteger n = _defs.count;
    _room = maxW;
    if (!n || h <= 0) return 0;
    maxW += 0.01;
    NSUInteger k = [self fitCount:h maxWidth:maxW];
    if (n == 1 && k == 1 && [self widthOfFirst:1 height:h] > maxW) return h;
    if (![self folds] && k == n) return MIN([self widthOfFirst:n height:h], floor(maxW));   // all of them, or as many as the room shows (the rest scrolls)
    if (k == 1) return [self widthOfFirst:1 height:h] + CLDGap(h) + h;
    return maxW >= h ? h : 0;   // the dots alone
}

- (CGFloat)widthForHeight:(CGFloat)h { return [self widthForHeight:h maxWidth:CGFLOAT_MAX]; }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat h = self.bounds.size.height;
    if (h <= 0) return;
    _visible = [self fitCount:h maxWidth:self.bounds.size.width + 0.5];
    CGFloat allW = [self widthOfFirst:_defs.count height:h];
    _scrolls = _defs.count > 1 && _visible == _defs.count && allW > self.bounds.size.width + 0.5;
    if (!_scrolls) _scroll = 0;
    else if (!_panning) _scroll = MAX(0, MIN(_scroll, allW - self.bounds.size.width));
    _strip.frame = self.bounds;
    _strip.clipsToBounds = _scrolls;
    CGFloat x = -_scroll;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    for (NSUInteger i = 0; i < _chips.count; i++) {
        UIView *chip = _chips[i];
        chip.hidden = i >= _visible;
        if (chip.hidden) continue;
        CGFloat w = CLDBadgeWidth(_defs[i], h), bh = h, bx = x, by = 0;
        if (_defs.count == 1) {   // a box of a fixed size (menus): the badge whole, in its middle
            CGFloat room = self.bounds.size.width;
            if (w > room + 0.5) { bh = CLDPixel(h * room / w); w = room; by = CLDPixel((h - bh) / 2); }
            bx = CLDPixel(MAX(0, (room - w) / 2));
        }
        UIImage *shot = CLDBadgeShot(_defs[i], bh, NULL);
        chip.frame = CGRectMake(bx, by, w, bh);
        if (chip.layer.contents != (__bridge id)shot.CGImage) { chip.layer.contents = (__bridge id)shot.CGImage; chip.layer.contentsScale = shot.scale ?: 1; }
        x += w + CLDGap(h);
    }
    [CATransaction commit];
    NSUInteger rest = _defs.count - _visible;
    // 2.1.138 (owner 15.12, Saved 324914: «везде замени «2+», где значки не вмещаются, на точки значков»)
    if ([self folds] || rest > 0) {
        _more.hidden = YES;
        _dots.hidden = NO;
        _dots.frame = CGRectMake(x, 0, h, h);
        NSMutableArray<UIColor *> *cols = [NSMutableArray array];
        for (NSUInteger k = _visible; k < _defs.count; k++) {
            CLDBadgeDef *def = _defs[k];
            UIColor *c = [CLDTheme colorFromHex:def.hasTint ? def.tintHex : def.c1];
            [cols addObject:c ? [c colorWithAlphaComponent:1] : [UIColor colorWithRed:0x8D / 255.0 green:0xD1 / 255.0 blue:0xB0 / 255.0 alpha:1]];   // #8DD1B0
        }
        UIImage *shot = CLDDotsShot(cols, h);
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        if (_dots.layer.contents != (__bridge id)shot.CGImage) { _dots.layer.contents = (__bridge id)shot.CGImage; _dots.layer.contentsScale = shot.scale ?: 1; }
        [CATransaction commit];
        return;
    }
    _dots.hidden = YES;
    _more.hidden = rest == 0;
    if (rest) {
        _more.text = [NSString stringWithFormat:@"%lu+", (unsigned long)rest];
        _more.font = [UIFont systemFontOfSize:h * 0.5 weight:UIFontWeightBold];
        _more.frame = CGRectMake(x, 0, MAX(h, [_more sizeThatFits:CGSizeMake(CGFLOAT_MAX, h)].width + h * 0.4), h);
        _more.layer.cornerRadius = h / 2.0;
    }
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    if (![g isKindOfClass:UIPanGestureRecognizer.class]) return YES;
    if (!_scrolls) return NO;
    CGPoint v = [(UIPanGestureRecognizer *)g velocityInView:self];
    return fabs(v.x) > fabs(v.y) * 1.2;   // sideways only: a list keeps its vertical scroll
}
- (void)cldPan:(UIPanGestureRecognizer *)p {
    CGFloat h = self.bounds.size.height;
    CGFloat allW = [self widthOfFirst:_defs.count height:h], room = MAX(0, allW - self.bounds.size.width);
    if (p.state == UIGestureRecognizerStateBegan) { _panFrom = _scroll; _panning = YES; }
    CGFloat want = _panFrom - [p translationInView:self].x;
    if (want < 0) want = -sqrt(-want) * 2;                 // a little give past the ends
    else if (want > room) want = room + sqrt(want - room) * 2;
    _scroll = want;
    if (p.state == UIGestureRecognizerStateEnded || p.state == UIGestureRecognizerStateCancelled) {
        _scroll = MAX(0, MIN(room, want));
        _panning = NO;
        [UIView animateWithDuration:0.3 delay:0 usingSpringWithDamping:0.85 initialSpringVelocity:0 options:0
                         animations:^{ [self layoutSubviews]; } completion:nil];
        return;
    }
    [self layoutSubviews];
}

// Taps on a small row are easy to miss: the hit area grows to at least 32 pt high.
- (BOOL)pointInside:(CGPoint)p withEvent:(UIEvent *)e {
    CGFloat dy = MAX(0, (32 - self.bounds.size.height) / 2.0);
    return CGRectContainsPoint(CGRectInset(self.bounds, -4, -dy), p);
}

- (void)cldTap:(UITapGestureRecognizer *)t {
    if (!_defs.count) return;
    CGFloat x = [t locationInView:self].x, h = self.bounds.size.height;
    NSUInteger i = 0;
    while (i < _visible && x + _scroll > [self widthOfFirst:i + 1 height:h] + CLDGap(h) / 2) i++;
    if (_visible < _defs.count && i >= _visible) { [CLDBadgeCard showList:[_defs subarrayWithRange:NSMakeRange(_visible, _defs.count - _visible)]]; return; }   // the folded ones
    [CLDBadgeCard showBadges:_defs startingAt:MIN(i, _defs.count - 1)];
}

@end

#pragma mark - Card

// The badge's sign filled with its gradient.
static UIImage *CLDGlyphPicture(CLDBadgeDef *d, CGFloat side) {
    UIImage *pic = CLDBadgeSymbol(d, side);
    if (!pic.CGImage) return nil;
    UIColor *c1 = [CLDTheme colorFromHex:d.c1], *c2 = [CLDTheme colorFromHex:d.c2];
    CGSize sz = CGSizeMake(side, side);
    return [[[[UIGraphicsImageRenderer alloc] initWithSize:sz] imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGContextRef c = ctx.CGContext;
        UIImage *m = [pic imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        CGRect r = CLDFitRect(m.size, sz);
        CGContextTranslateCTM(c, 0, sz.height); CGContextScaleCTM(c, 1, -1);
        CGContextClipToMask(c, r, m.CGImage);
        CGContextScaleCTM(c, 1, -1); CGContextTranslateCTM(c, 0, -sz.height);
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGGradientRef g = CGGradientCreateWithColors(cs, (__bridge CFArrayRef)@[(id)c1.CGColor, (id)c2.CGColor], NULL);
        CGContextDrawLinearGradient(c, g, CGPointZero, CGPointMake(sz.width, sz.height), 0);
        CGGradientRelease(g); CGColorSpaceRelease(cs);
    }] imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
}

// 2.1.106 (owner: «в админ-панели не поменялись иконки бейджей»): the admin lists showed the bare one-colour symbol; they
// take the profile's picture now (the drawing, the gradient glyph or the custom picture), fitted into a `side` box.
UIImage *CLDBadgeFit(UIImage *pic, CGFloat side) {
    if (!pic || side <= 0) return nil;
    CGSize sz = CGSizeMake(side, side);
    return [[[[UIGraphicsImageRenderer alloc] initWithSize:sz] imageWithActions:^(__unused UIGraphicsImageRendererContext *c) {
        [pic drawInRect:CLDFitRect(pic.size, sz)];
    }] imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
}
UIImage *CLDBadgeIcon(CLDBadgeDef *d, CGFloat side) {
    CLDBadgeSource *s = CLDBadgeSourceOf(d, NULL);
    CGSize box = CGSizeMake(side, side);
    return s ? CLDBadgeDraw(s, box, CLDFitRect(s.image.size, box)) : nil;
}

// 2.1.48 (photo 25): «Значки» — every badge of a profile in a centred Material 3 dialog, five a page, «‹ 1 / 2 ›», «Понятно».
@interface CLDBadgeListView : UIView
@end
@implementation CLDBadgeListView {
    NSArray<CLDBadgeDef *> *_defs;
    NSUInteger _page;
    UIView *_dim, *_card;
    UIStackView *_rows;
    UILabel *_pager;
    UIButton *_prev, *_next;
    BOOL _md, _closing;
}
static const NSUInteger kPerPage = 5;
- (instancetype)initWithDefs:(NSArray<CLDBadgeDef *> *)defs frame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        _defs = defs;
        CLDTheme *t = CLDTheme.shared;
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _dim = [[UIView alloc] initWithFrame:self.bounds];
        _dim.autoresizingMask = self.autoresizingMask;
        _dim.backgroundColor = [UIColor colorWithWhite:0 alpha:0.45];
        [_dim addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(close)]];
        [self addSubview:_dim];
        _card = [UIView new];
        _card.backgroundColor = t.surface;
        _card.layer.cornerRadius = 28;
        _card.layer.cornerCurve = kCACornerCurveContinuous;
        _md = t.design == CLDDesignMaterial;
        if (_md) CLDWear(_card, CLDRoleSheet, -1);
        [self addSubview:_card];
        UILabel *title = [UILabel new];
        title.text = CLDL(@"Значки");
        title.font = [t displayFontOfSize:24 weight:UIFontWeightRegular];
        title.textColor = t.textPrimary;
        if (_md) { CLDM3HeadWords(title, nil); title.textAlignment = NSTextAlignmentCenter; }
        _rows = [UIStackView new];
        _rows.axis = UILayoutConstraintAxisVertical;
        if (_md) {   // the list's segments: 16 round outside, 4 inside, 2 apart
            _rows.spacing = 2;
            _rows.layer.cornerRadius = 16;
            _rows.layer.cornerCurve = kCACornerCurveContinuous;
            _rows.clipsToBounds = YES;
        }
        _pager = [UILabel new];
        _pager.font = [t bodyFontOfSize:14 weight:UIFontWeightMedium];
        _pager.textColor = t.textMuted;
        _pager.textAlignment = NSTextAlignmentCenter;
        _prev = [UIButton buttonWithType:UIButtonTypeSystem];
        _next = [UIButton buttonWithType:UIButtonTypeSystem];
        [_prev setImage:[UIImage systemImageNamed:@"chevron.left"] forState:UIControlStateNormal];
        [_next setImage:[UIImage systemImageNamed:@"chevron.right"] forState:UIControlStateNormal];
        _prev.tintColor = _next.tintColor = t.textPrimary;
        _prev.accessibilityLabel = CLDL(@"Назад");
        _next.accessibilityLabel = CLDL(@"Дальше");
        [_prev addTarget:self action:@selector(prevPage) forControlEvents:UIControlEventTouchUpInside];
        [_next addTarget:self action:@selector(nextPage) forControlEvents:UIControlEventTouchUpInside];
        UIStackView *pg = [[UIStackView alloc] initWithArrangedSubviews:@[_prev, _pager, _next]];
        pg.distribution = UIStackViewDistributionFillEqually;
        [pg.heightAnchor constraintEqualToConstant:44].active = YES;
        if (_md) {
            pg.distribution = UIStackViewDistributionEqualCentering;
            for (UIButton *b in @[_prev, _next]) {
                CLDWear(b, CLDRolePrimaryContainer, CLDRoleOnContainer);
                b.layer.cornerRadius = 22;
                [b.widthAnchor constraintEqualToConstant:44].active = YES;
            }
            CLDWear(_pager, -1, CLDRoleSecondaryText);
            pg.layoutMargins = UIEdgeInsetsMake(0, 48, 0, 48);
            pg.layoutMarginsRelativeArrangement = YES;
        }
        pg.hidden = defs.count <= kPerPage;
        UIButton *ok = [UIButton buttonWithType:UIButtonTypeSystem];
        [ok setTitle:CLDL(@"Понятно") forState:UIControlStateNormal];
        ok.titleLabel.font = [t bodyFontOfSize:15 weight:UIFontWeightMedium];
        ok.backgroundColor = t.accentBright;
        CGFloat lum = 0; [t.accentBright getWhite:&lum alpha:NULL];
        [ok setTitleColor:lum > 0.6 ? UIColor.blackColor : UIColor.whiteColor forState:UIControlStateNormal];
        ok.layer.cornerRadius = 22;
        ok.layer.cornerCurve = kCACornerCurveContinuous;
        [ok.heightAnchor constraintEqualToConstant:_md ? 50 : 48].active = YES;
        if (_md) { CLDM3DressButton(ok, YES); ok.layer.cornerRadius = 25; }
        [ok addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];
        UIStackView *all = [[UIStackView alloc] initWithArrangedSubviews:@[title, _rows, pg, ok]];
        all.axis = UILayoutConstraintAxisVertical;
        all.spacing = 14;
        all.translatesAutoresizingMaskIntoConstraints = NO;
        [_card addSubview:all];
        [NSLayoutConstraint activateConstraints:@[
            [all.topAnchor constraintEqualToAnchor:_card.topAnchor constant:24],
            [all.leadingAnchor constraintEqualToAnchor:_card.leadingAnchor constant:24],
            [all.trailingAnchor constraintEqualToAnchor:_card.trailingAnchor constant:-24],
            [all.bottomAnchor constraintEqualToAnchor:_card.bottomAnchor constant:-20],
        ]];
        [self fillPage];
    }
    return self;
}
- (void)fillPage {
    CLDTheme *t = CLDTheme.shared;
    for (UIView *v in _rows.arrangedSubviews) [v removeFromSuperview];
    NSUInteger pages = MAX(1, (_defs.count + kPerPage - 1) / kPerPage);
    _page = MIN(_page, pages - 1);
    for (NSUInteger i = _page * kPerPage; i < MIN(_defs.count, (_page + 1) * kPerPage); i++) {
        CLDBadgeDef *d = _defs[i];
        UIImageView *icon = [[UIImageView alloc] initWithImage:CLDBadgeIcon(d, 40)];
        __weak UIImageView *wi = icon;
        CLDBadgeWhenHere(d, ^{ wi.image = CLDBadgeIcon(d, 40); });
        icon.contentMode = UIViewContentModeScaleAspectFit;
        [icon.widthAnchor constraintEqualToConstant:40].active = YES;
        [icon.heightAnchor constraintEqualToConstant:40].active = YES;
        UILabel *name = [UILabel new];
        name.text = d.title;
        name.font = [t bodyFontOfSize:16 weight:UIFontWeightBold];
        name.textColor = t.textPrimary;
        UILabel *desc = [UILabel new];
        desc.text = d.desc.length ? d.desc : CLDL(@"Кастомный бейдж SkyTok.");
        desc.font = [t bodyFontOfSize:13 weight:UIFontWeightRegular];
        desc.textColor = t.textMuted;
        desc.numberOfLines = 3;
        UIStackView *words = [[UIStackView alloc] initWithArrangedSubviews:@[name, desc]];
        words.axis = UILayoutConstraintAxisVertical;
        words.spacing = 2;
        UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[icon, words]];
        row.spacing = 14;
        row.alignment = UIStackViewAlignmentCenter;
        row.layoutMargins = UIEdgeInsetsMake(10, 0, 10, 0);
        row.layoutMarginsRelativeArrangement = YES;
        [_rows addArrangedSubview:row];
        if (_md) {
            row.layoutMargins = UIEdgeInsetsMake(10, 14, 10, 14);
            CLDWear(row, CLDRoleContainerHigh, -1);
            row.layer.cornerRadius = 4;
            CLDWear(name, -1, CLDRoleOnSurface);
            CLDWear(desc, -1, CLDRoleSecondaryText);
        } else if (i + 1 < MIN(_defs.count, (_page + 1) * kPerPage)) {
            UIView *line = [UIView new];
            line.backgroundColor = [t.textPrimary colorWithAlphaComponent:0.1];
            [line.heightAnchor constraintEqualToConstant:1].active = YES;
            [_rows addArrangedSubview:line];
        }
    }
    _pager.text = [NSString stringWithFormat:@"%lu / %lu", (unsigned long)_page + 1, (unsigned long)pages];
    _prev.enabled = _page > 0;
    _next.enabled = _page + 1 < pages;
    _prev.alpha = _prev.enabled ? 1 : 0.35;
    _next.alpha = _next.enabled ? 1 : 0.35;
    [self setNeedsLayout];
}
- (void)prevPage { if (_page > 0) [self turnTo:_page - 1]; }
- (void)nextPage { [self turnTo:_page + 1]; }
// The next page's words fade over the last ones while the card takes its new height.
- (void)turnTo:(NSUInteger)page {
    _page = page;
    [[UISelectionFeedbackGenerator new] selectionChanged];
    [UIView transitionWithView:_rows duration:0.2 options:UIViewAnimationOptionTransitionCrossDissolve | UIViewAnimationOptionAllowUserInteraction
                    animations:^{ [self fillPage]; [self->_rows layoutIfNeeded]; } completion:nil];
    CLDSpringRun(CLDSpringDefault, ^{ [self setNeedsLayout]; [self layoutIfNeeded]; }, nil);
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = MIN(self.bounds.size.width - 48, 420);
    CGSize fit = [_card systemLayoutSizeFittingSize:CGSizeMake(W, UILayoutFittingCompressedSize.height)
                      withHorizontalFittingPriority:UILayoutPriorityRequired verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
    _card.bounds = CGRectMake(0, 0, W, MIN(fit.height, self.bounds.size.height - 80));
    _card.center = CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds));
}
- (void)present {
    self.accessibilityViewIsModal = YES;
    if (_md) { CLDHostThemeKeep(self); CLDM3DialogIn(_dim, _card); return; }
    _dim.alpha = 0; _card.alpha = 0;
    _card.transform = CGAffineTransformMakeScale(0.9, 0.9);
    [UIView animateWithDuration:0.28 animations:^{ self->_dim.alpha = 1; self->_card.alpha = 1; }];
    [UIView animateWithDuration:0.5 delay:0 usingSpringWithDamping:0.88 initialSpringVelocity:0 options:0
                     animations:^{ self->_card.transform = CGAffineTransformIdentity; } completion:nil];
}
- (void)close {
    if (_closing) return;
    _closing = YES;
    self.userInteractionEnabled = NO;
    if (_md) { CLDM3DialogOut(_dim, _card, ^{ [self removeFromSuperview]; }); return; }
    [UIView animateWithDuration:0.18 animations:^{ self->_dim.alpha = 0; self->_card.alpha = 0; self->_card.transform = CGAffineTransformMakeScale(0.94, 0.94); }
                     completion:^(__unused BOOL f) { [self removeFromSuperview]; }];
}
- (BOOL)accessibilityPerformEscape { [self close]; return YES; }
@end

@implementation CLDBadgeCard

+ (void)showList:(NSArray<CLDBadgeDef *> *)defs {
    if (!defs.count) return;
    UIWindow *win = nil;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if (![s isKindOfClass:UIWindowScene.class] || s.activationState != UISceneActivationStateForegroundActive) continue;
        for (UIWindow *w in ((UIWindowScene *)s).windows) if (w.isKeyWindow) win = w;
    }
    if (!win) return;
    [[UIImpactFeedbackGenerator new] impactOccurred];
    CLDBadgeListView *v = [[CLDBadgeListView alloc] initWithDefs:defs frame:win.bounds];
    [win addSubview:v];
    [v layoutIfNeeded];
    [v present];
}

+ (void)showBadges:(NSArray<CLDBadgeDef *> *)defs startingAt:(NSUInteger)index {
    if (!defs.count) return;
    // 2.1.4 (owner: «убери возможность листать бейджи; информация только при нажатии»): only the badge tapped.
    defs = @[defs[MIN(index, defs.count - 1)]];
    index = 0;
    UIWindow *win = nil;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if (![s isKindOfClass:UIWindowScene.class] || s.activationState != UISceneActivationStateForegroundActive) continue;
        for (UIWindow *w in ((UIWindowScene *)s).windows) if (w.isKeyWindow) win = w;
    }
    if (!win) return;
    // 2.1.17 (owner: «переделай плашки при нажатии на бейджи, сделай более MD3 и не слопно»): the badge in the shared
    // Material 3 info card — its own picture (a glyph in its gradient), its name, what it is for, when it was given.
    CLDBadgeDef *d = defs.firstObject;
    UIImage *pic = CLDBadgeIcon(d, 96);
    NSMutableArray *meta = [NSMutableArray array];
    if (d.grantedAt) {
        NSDateFormatter *f = [NSDateFormatter new];
        f.locale = [NSLocale localeWithLocaleIdentifier:@"ru_RU"];
        f.dateFormat = @"d MMMM yyyy";
        [meta addObject:[CLDL(@"Выдан: ") stringByAppendingString:[f stringFromDate:d.grantedAt]]];
    } else if (d.external) [meta addObject:CLDL(@"Значок другого мода")];
    if ([d.bid isEqualToString:@"supporter"]) [meta addObject:CLDL(@"Вместе с ним — рамка «Ангельское свечение».")];
    [CLDInfoCard showCenteredWithIcon:pic tint:[CLDTheme colorFromHex:d.c1] title:d.title
                         body:d.desc.length ? d.desc : CLDL(@"Кастомный бейдж SkyTok.") details:meta];
    (void)win;
}

@end
