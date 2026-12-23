// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDGlyph.h"
#import "CLDTheme.h"
#import "CLDGlyphData.h"

static const CGFloat kBoxPerPoint = 24.0 / 19.0;   // a 24-unit Material icon stands where a 19 pt symbol does

static BOOL CLDGlyphOffset(NSString *name, uint32_t *at) {
    const char *n = name.UTF8String;
    if (!n) return NO;
    size_t lo = 0, hi = sizeof(kCLDGlyphs) / sizeof(kCLDGlyphs[0]);
    while (lo < hi) {
        size_t mid = (lo + hi) / 2;
        int c = strcmp(n, kCLDGlyphs[mid].name);
        if (!c) { *at = kCLDGlyphs[mid].at; return YES; }
        if (c < 0) hi = mid; else lo = mid + 1;
    }
    return NO;
}
static CGPathRef CLDGlyphCopyPath(uint32_t at, CGFloat side) {
    CGMutablePathRef p = CGPathCreateMutable();
    const uint16_t *d = kCLDGlyphPath + at, *end = kCLDGlyphPath + sizeof(kCLDGlyphPath) / sizeof(kCLDGlyphPath[0]);
    CGFloat k = side / 24.0;
#define V(i) (((CGFloat)d[i] / 2048.0 - 4.0) * k)
    while (d < end && *d != 9) {
        uint16_t op = *d++;
        if (op == 0) { CGPathMoveToPoint(p, NULL, V(0), V(1)); d += 2; }
        else if (op == 1) { CGPathAddLineToPoint(p, NULL, V(0), V(1)); d += 2; }
        else if (op == 2) { CGPathAddCurveToPoint(p, NULL, V(0), V(1), V(2), V(3), V(4), V(5)); d += 6; }
        else if (op == 3) CGPathCloseSubpath(p);
        else break;
    }
#undef V
    return p;
}

@implementation UIImage (CLDGlyph)
+ (UIImage *)cld_glyph:(NSString *)name box:(CGFloat)side {
    uint32_t at = 0;
    if (side <= 0 || !CLDGlyphOffset(name, &at)) return nil;
    static NSCache *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; cache.totalCostLimit = 2 << 20; });
    side = round(side * 2) / 2;
    NSString *key = [NSString stringWithFormat:@"%u|%.1f", at, side];
    UIImage *hit = [cache objectForKey:key];
    if (hit) return hit;
    UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat preferredFormat];
    f.preferredRange = UIGraphicsImageRendererFormatRangeStandard;
    UIImage *img = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(side, side) format:f] imageWithActions:^(UIGraphicsImageRendererContext *c) {
        CGPathRef p = CLDGlyphCopyPath(at, side);
        CGContextAddPath(c.CGContext, p);
        CGContextSetFillColorWithColor(c.CGContext, UIColor.blackColor.CGColor);
        CGContextFillPath(c.CGContext);
        CGPathRelease(p);
    }];
    img = [img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    [cache setObject:img forKey:key cost:(NSUInteger)(side * side * img.scale * img.scale * 4)];
    return img;
}
+ (UIImage *)cld_block:(NSString *)name corner:(NSString *)corner {
    uint32_t at = 0, sign = 0;
    if (!CLDGlyphOffset(name, &at)) return nil;
    BOOL marked = corner.length && CLDGlyphOffset(corner, &sign), way = [corner isEqualToString:@"cld.logout"], lens = [corner isEqualToString:@"at"], over = [corner isEqualToString:@"magnifyingglass"];
    static NSCache *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; cache.countLimit = 32; });
    NSString *key = [NSString stringWithFormat:@"%u|%u", at, sign];
    UIImage *hit = [cache objectForKey:key];
    if (hit) return hit;
    UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat preferredFormat];
    f.preferredRange = UIGraphicsImageRendererFormatRangeStandard;
    UIImage *img = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(40, 40) format:f] imageWithActions:^(UIGraphicsImageRendererContext *c) {
        CGContextRef g = c.CGContext;
        void (^put)(uint32_t, CGRect) = ^(uint32_t which, CGRect r) {
            CGPathRef p = CLDGlyphCopyPath(which, r.size.width);
            CGContextSaveGState(g);
            CGContextTranslateCTM(g, r.origin.x, r.origin.y);
            CGContextAddPath(g, p);
            CGContextSetFillColorWithColor(g, UIColor.blackColor.CGColor);
            CGContextFillPath(g);
            CGContextRestoreGState(g);
            CGPathRelease(p);
        };
        put(at, CGRectMake(5, 5, 30, 30));
        if (!marked) return;
        if (lens) { put(sign, CGRectMake(12, 11.5, 11, 11)); return; }   // inside the magnifier's ring
        CGRect hole = way ? CGRectMake(20, 22, 12, 10) : over ? CGRectMake(20, 5, 14, 14) : CGRectMake(22, 22, 14, 14);   // frame 31: the magnifier stands at the top
        CGContextSetBlendMode(g, kCGBlendModeClear);
        [[UIBezierPath bezierPathWithRoundedRect:hole cornerRadius:way ? 3 : 7] fill];
        CGContextSetBlendMode(g, kCGBlendModeNormal);
        put(sign, way ? CGRectMake(21, 21, 11, 11) : over ? CGRectMake(21, 5, 14, 14) : CGRectMake(23, 23, 12, 12));
    }];
    img = [img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    [cache setObject:img forKey:key];
    return img;
}
+ (UIImage *)cld_glyph:(NSString *)name box:(CGFloat)side top:(UIColor *)top bottom:(UIColor *)bottom {
    uint32_t at = 0;
    if (side <= 0 || !CLDGlyphOffset(name, &at)) return nil;
    UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat preferredFormat];
    f.preferredRange = UIGraphicsImageRendererFormatRangeStandard;
    UIImage *img = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(side, side) format:f] imageWithActions:^(UIGraphicsImageRendererContext *c) {
        CGPathRef p = CLDGlyphCopyPath(at, side);
        CGContextAddPath(c.CGContext, p);
        CGContextClip(c.CGContext);
        CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
        CGGradientRef g = CGGradientCreateWithColors(rgb, (__bridge CFArrayRef)@[(id)top.CGColor, (id)bottom.CGColor], NULL);
        CGContextDrawLinearGradient(c.CGContext, g, CGPointZero, CGPointMake(0, side), kCGGradientDrawsBeforeStartLocation | kCGGradientDrawsAfterEndLocation);
        CGGradientRelease(g);
        CGColorSpaceRelease(rgb);
        CGPathRelease(p);
    }];
    return [img imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
}
+ (UIImage *)cld_symbol:(NSString *)name size:(CGFloat)pt weight:(UIImageSymbolWeight)weight {
    if (!name.length) return nil;
    BOOL check = [name isEqualToString:@"checkmark"] || [name hasPrefix:@"checkmark.circle"];
    if (check || CLDTheme.shared.design == CLDDesignMaterial) {
        UIImage *m = [self cld_glyph:name box:pt * kBoxPerPoint];
        if (m) return m;
    }
    return [UIImage systemImageNamed:name withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:pt weight:weight]];
}
+ (UIImage *)cld_symbol:(NSString *)name { return [self cld_symbol:name size:17 weight:UIImageSymbolWeightRegular]; }
@end
