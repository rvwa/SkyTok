// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDMenuFont.h"
#import "CLDRes.h"
#import <CoreText/CoreText.h>
#import "CLDTheme.h"
#import "CLDSettings.h"
#import "CLDLogger.h"

// Nunito is what the mod itself sets as the app-wide font once per install, so it does not count as a choice.
static BOOL CLDUserHasFace(void) {
    CLDSettings *s = CLDSettings.shared;
    if (![s boolForKey:@"feature.globalFont"]) return NO;
    NSInteger family = [s integerForKey:@"font.family"];
    if (family <= 0 || family > 4) return NO;
    if (family < 4) return YES;
    NSString *file = [s objectForKey:@"font.custom"];
    return [file isKindOfClass:NSString.class] && file.length && ![file isEqualToString:@"Nunito.ttf"];
}

CGFloat CLDMenuTextScale(void) {
    if (CLDTheme.shared.design != CLDDesignMaterial) return 1;
    CGFloat k = [UIFontMetrics.defaultMetrics scaledValueForValue:100] / 100;
    return MIN(1.6, MAX(0.85, k));
}

UIFont *CLDMenuFont(CGFloat size, CGFloat wght) {
    if (CLDTheme.shared.design != CLDDesignMaterial || size <= 0 || CLDUserHasFace()) return nil;
    static id base;   // CTFontDescriptorRef
    static NSCache<NSString *, UIFont *> *kept;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        kept = CLDCacheOf(96);
        NSURL *file = [CLDResBundle() URLForResource:@"cld_rubik" withExtension:@"ttf"];
        NSData *d = file ? [NSData dataWithContentsOfURL:file options:NSDataReadingMappedIfSafe error:nil] : nil;
        if (d) base = (__bridge_transfer id)CTFontManagerCreateFontDescriptorFromData((__bridge CFDataRef)d);
        if (!base) CLDLog(@"menu font: cld_rubik.ttf is not in the app, the usual face is used");
    });
    if (!base) return nil;
    CLDSettings *s = CLDSettings.shared;
    NSInteger pct = [s boolForKey:@"feature.globalFont"] ? [s integerForKey:@"font.scalePct"] : 100;
    if (pct < 50 || pct > 200) pct = 100;
    size = round(size * CLDMenuTextScale() * pct) / 100;
    wght = MIN(900, MAX(300, round(wght)));
    NSString *key = [NSString stringWithFormat:@"%.2f|%.0f", size, wght];
    UIFont *f = [kept objectForKey:key];
    if (f) return f;
    NSDictionary *axis = @{ (__bridge NSString *)kCTFontVariationAttribute: @{ @(0x77676874): @(wght) } };   // 'wght'
    CTFontDescriptorRef d = CTFontDescriptorCreateCopyWithAttributes((__bridge CTFontDescriptorRef)base, (__bridge CFDictionaryRef)axis);
    f = d ? [UIFont fontWithDescriptor:(__bridge UIFontDescriptor *)d size:size] : nil;
    if (d) CFRelease(d);
    if (f) [kept setObject:f forKey:key];
    return f;
}
