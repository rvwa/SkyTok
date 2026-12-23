// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDPicture.h"
#import <ImageIO/ImageIO.h>

// nil when the source is small enough or cannot be read this way: the caller then reads it as before
static UIImage *CLDPictureSmall(CGImageSourceRef src, CGFloat side) {
    if (!src || CGImageSourceGetCount(src) == 0) return nil;
    NSDictionary *p = (__bridge_transfer NSDictionary *)CGImageSourceCopyPropertiesAtIndex(src, 0, (__bridge CFDictionaryRef)@{ (id)kCGImageSourceShouldCache: @NO });
    CGFloat w = [p[(id)kCGImagePropertyPixelWidth] doubleValue], h = [p[(id)kCGImagePropertyPixelHeight] doubleValue], most = MAX(w, h);
    if (most <= side || side < 1) return nil;
    CGImageRef cg = CGImageSourceCreateThumbnailAtIndex(src, 0, (__bridge CFDictionaryRef)@{
        (id)kCGImageSourceCreateThumbnailFromImageAlways: @YES, (id)kCGImageSourceCreateThumbnailWithTransform: @YES,
        (id)kCGImageSourceShouldCacheImmediately: @YES, (id)kCGImageSourceThumbnailMaxPixelSize: @(side) });
    if (!cg) return nil;
    CGFloat scale = MAX(CGImageGetWidth(cg), CGImageGetHeight(cg)) / most;   // pixels per point: the size stays the source's
    UIImage *img = [UIImage imageWithCGImage:cg scale:scale orientation:UIImageOrientationUp];
    CGImageRelease(cg);
    return img;
}
UIImage *CLDPictureFile(NSString *path, CGFloat side) {
    if (!path.length) return nil;
    CGImageSourceRef src = CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], NULL);
    UIImage *img = CLDPictureSmall(src, side);
    if (src) CFRelease(src);
    return img ?: [UIImage imageWithContentsOfFile:path];
}
UIImage *CLDPictureData(NSData *data, CGFloat side) {
    if (!data.length) return nil;
    CGImageSourceRef src = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
    UIImage *img = CLDPictureSmall(src, side);
    if (src) CFRelease(src);
    return img ?: [UIImage imageWithData:data];
}
NSCache *CLDPictureCache(NSUInteger megabytes) {
    NSCache *c = [NSCache new];
    c.totalCostLimit = megabytes << 20;
    return c;
}
void CLDPictureKeep(NSCache *cache, UIImage *img, id key) {
    if (!img || !key) return;
    [cache setObject:img forKey:key cost:(NSUInteger)(img.size.width * img.scale * img.size.height * img.scale * 4)];
}
