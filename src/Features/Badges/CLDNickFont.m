// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// 2.1.78 (owner: «добавь функцию "шрифт ника"… любой из списка… его будут видеть все… функция доступна только для саппортов,
// свой шрифт из файла нельзя поставить!!! меняется именно шрифт ника, а не юза»).
// The fonts live on skytok.site (/fonts/<id>.ttf); each file is checked against the SHA-256 written here before it is
// used, so only these exact files ever load. A font is used straight from its descriptor (never registered by name).
#import <UIKit/UIKit.h>
#import <CoreText/CoreText.h>
#import <CommonCrypto/CommonDigest.h>
#import <objc/runtime.h>
#import "CLDRegistry.h"
#import "CLDRes.h"
#import "CLDLogger.h"
#import "CLDLoc.h"
#import "CLDLabelFit.h"
#include <stdatomic.h>

UIFont *CLDFontAsIs(UIFont *(^make)(void));   // CLDFontHook.x
UIFont *CLDFontAdjusted(UIFont *f);
NSString *CLDEmojiFontNameIfLoaded(void);

// The PostScript names of the nick fonts made so far. Fonts are made on any thread, so the list only grows and each name
// is written before the count that shows it.
static char *gNames[24];
static atomic_uint gNameCount;
static void CLDNickFontNote(UIFont *f) {   // main thread
    const char *n = f.fontName.UTF8String;
    unsigned c = atomic_load(&gNameCount);
    if (!n || c >= 24) return;
    for (unsigned i = 0; i < c; i++) if (!strcmp(gNames[i], n)) return;
    gNames[c] = strdup(n);
    atomic_store(&gNameCount, c + 1);
}
BOOL CLDNickFontIs(NSString *fontName) {
    unsigned c = atomic_load(&gNameCount);
    const char *n = c ? fontName.UTF8String : NULL;
    if (!n) return NO;
    for (unsigned i = 0; i < c; i++) if (!strcmp(gNames[i], n)) return YES;
    return NO;
}

// 22.12 (owner: «всю систему градиентов ника, шрифтов ника переделай, все шрифты должны быть как в эталоне»): the reference's
// seven fonts, its names, its order and its sizes — Mono (JetBrains Mono), Poster (Oswald), Lilita (Lilita One), Minecraft
// (Monocraft, 0.95), Lobster (1.05), Russo (Russo One) and Handwritten (Caveat, 1.2) — shipped inside the app (SIL OFL 1.1,
// their licences beside them as cld_nick_<id>-OFL.txt), so a nick shows its font at once, with no download. Each file is
// still checked against its SHA-256 here. Lilita is Lilita One again (2.1.137 had put the Brawl Stars face in its place).
// Google Sans and SF Pro Expanded are no longer offered; a nick that still wears one keeps it, and the island badge uses
// Google Sans (both stay known, Google Sans from skytok.site/fonts as before).
static NSDictionary<NSString *, NSArray *> *CLDNickFontTable(void) {
    // id: name shown (loc key), SHA-256 of the file, size against the label's own font
    return @{
        @"mono":       @[@"Моно",       @"21f3a9b9f5a43211d18327074e5b24a9ed423e82ff4b00709435827d8d7e6ac2", @1.0],
        @"poster":     @[@"Плакатный",  @"c449bb0a7f0602a4a0fb1403e8341cb6f973219d2e1d35e8949c3568be60a07c", @1.0],
        @"lilita":     @[@"Лилита",     @"bd1767db54c79915176e797cde0e84bce85347016b36e87511ec95abfa9b41c3", @1.0],
        @"minecraft":  @[@"Майнкрафт",  @"c3906e842d1b7e99947abcc5ae3c8b409abf8cefd1006cbba1890f1096e132f2", @0.95],
        @"lobster":    @[@"Лобстер",    @"d6568e697fd50cedc0be04d8aae4127fe95add607e7bff954ca88604be80c205", @1.05],
        @"russo":      @[@"Руссо",      @"bc0abcc660bd8b7ad3000ecb2898a27c58a29a50f7ec81652fa12e75148d09df", @1.0],
        @"hand":       @[@"Рукописный", @"0bdb6b660482d31531b3945849fba5916b3ef8695da7024a9e6b9ee3c4157988", @1.2],
        @"googlesans": @[@"Google Sans", @"7eff82e98265edfa7069a41e87f713841c4eb388cc643fda44a8b2e2f0e9e922", @1.0],
        @"sfexpanded": @[@"SF Pro Expanded", @"", @1.0],   // the system font itself, wide and black (Apple's file is not handed out)
    };
}
// what the picker offers, in the reference's order
NSArray<NSString *> *CLDNickFontIDs(void) { return @[@"mono", @"poster", @"lilita", @"minecraft", @"lobster", @"russo", @"hand"]; }
NSString *CLDNickFontName(NSString *fid) { NSString *n = fid ? CLDNickFontTable()[fid].firstObject : nil; return n ? CLDL(n) : nil; }
CGFloat CLDNickFontScale(NSString *fid) { NSNumber *k = fid ? CLDNickFontTable()[fid][2] : nil; return k ? k.doubleValue : 1; }
BOOL CLDNickFontKnown(NSString *fid) { return [fid isKindOfClass:NSString.class] && CLDNickFontTable()[fid] != nil; }

// supporters, developers and the owner: every font; 2.1.79: anyone else the fonts a promo code gave
static BOOL CLDNickFontAll(void) {
    NSString *me = [CLDRegistry.shared currentUID];
    if (!me.length) return NO;
    NSArray *b = [CLDRegistry.shared badgesForUID:me];
    return [b containsObject:@"supporter"] || [b containsObject:@"developer"] || [b containsObject:@"owner"];
}
NSArray<NSString *> *CLDNickFontIDsAllowed(void) {
    if (CLDNickFontAll()) return CLDNickFontIDs();
    NSArray *given = [CLDRegistry.shared fontsForUID:[CLDRegistry.shared currentUID]];
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *f in CLDNickFontIDs()) if ([given containsObject:f]) [out addObject:f];
    return out;
}
BOOL CLDNickFontAllowed(void) { return CLDNickFontIDsAllowed().count > 0; }

static NSMutableDictionary<NSString *, id> *gDesc;          // id → CTFontDescriptorRef
static NSMutableSet<NSString *> *gLoading;
static NSMutableDictionary<NSString *, NSNumber *> *gFailedAt;
static NSMutableDictionary<NSString *, NSNumber *> *gScaleByName;   // our fonts' names → their size (a label already in one)

static NSString *CLDSHA256(NSData *d) {
    unsigned char h[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(d.bytes, (CC_LONG)d.length, h);
    NSMutableString *s = [NSMutableString stringWithCapacity:64];
    for (int i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) [s appendFormat:@"%02x", h[i]];
    return s;
}
static NSURL *CLDNickFontFile(NSString *fid) {
    NSURL *dir = [[NSFileManager.defaultManager URLsForDirectory:NSCachesDirectory inDomains:NSUserDomainMask].firstObject URLByAppendingPathComponent:@"SkyTokFonts" isDirectory:YES];
    [NSFileManager.defaultManager createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return [dir URLByAppendingPathComponent:[fid stringByAppendingString:@".ttf"]];
}
// the data, if it is the expected file: a descriptor for it
static BOOL CLDNickFontTake(NSString *fid, NSData *data) {
    if (!data.length || ![CLDSHA256(data) isEqualToString:CLDNickFontTable()[fid][1]]) return NO;
    CTFontDescriptorRef d = CTFontManagerCreateFontDescriptorFromData((__bridge CFDataRef)data);
    if (!d) return NO;
    gDesc[fid] = (__bridge_transfer id)d;
    UIFont *f = CLDFontAsIs(^{ return [UIFont fontWithDescriptor:(__bridge UIFontDescriptor *)d size:12]; });
    if (f.fontName) { CLDNickFontNote(f); gScaleByName[f.fontName] = @(CLDNickFontScale(fid)); }
    return YES;
}

static UIFont *CLDNickFontMake(NSString *fid, CGFloat size);
// 25.12: asked with every text, colour and layout of a decorated name, and made a font each time
UIFont *CLDNickFont(NSString *fid, CGFloat size) {
    if (!CLDNickFontKnown(fid) || size <= 0) return nil;
    static NSCache<NSString *, UIFont *> *made;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ made = CLDCacheOf(64); });
    NSString *key = [NSString stringWithFormat:@"%@|%.4f", fid, size];
    UIFont *f = [made objectForKey:key];
    if (f) return f;
    f = CLDNickFontMake(fid, size);
    if (f) [made setObject:f forKey:key];   // nil: its file is still on the way
    return f;
}
static UIFont *CLDNickFontMake(NSString *fid, CGFloat size) {
    if (!CLDNickFontKnown(fid) || size <= 0) return nil;
    if (!gDesc) { gDesc = [NSMutableDictionary dictionary]; gLoading = [NSMutableSet set]; gFailedAt = [NSMutableDictionary dictionary]; gScaleByName = [NSMutableDictionary dictionary]; }
    if ([fid isEqualToString:@"sfexpanded"]) {
        return CLDFontAsIs(^{
            UIFont *base = [UIFont systemFontOfSize:size weight:UIFontWeightBlack];
            UIFontDescriptor *wide = [base.fontDescriptor fontDescriptorByAddingAttributes:@{
                UIFontDescriptorTraitsAttribute: @{ UIFontWeightTrait: @(UIFontWeightBlack), UIFontWidthTrait: @(0.2) } }];
            UIFont *f = [UIFont fontWithDescriptor:wide size:size];
            if (f && ![f.fontName isEqualToString:base.fontName]) CLDNickFontNote(f);
            return f ?: base;
        });
    }
    id d = gDesc[fid];
    if (!d) {   // 22.12: the copy inside the app first
        NSString *own = [CLDResBundle() pathForResource:[@"cld_nick_" stringByAppendingString:fid] ofType:@"ttf"];
        if (own && CLDNickFontTake(fid, [NSData dataWithContentsOfFile:own])) d = gDesc[fid];
    }
    if (!d) {
        NSURL *file = CLDNickFontFile(fid);
        if (CLDNickFontTake(fid, [NSData dataWithContentsOfURL:file])) d = gDesc[fid];
        else [NSFileManager.defaultManager removeItemAtURL:file error:nil];
    }
    if (d) return CLDFontAsIs(^{ return [UIFont fontWithDescriptor:(__bridge UIFontDescriptor *)(__bridge CTFontDescriptorRef)d size:size]; });
    if ([gLoading containsObject:fid] || CFAbsoluteTimeGetCurrent() - gFailedAt[fid].doubleValue < 120) return nil;
    [gLoading addObject:fid];
    // 22.12: only when the app has no copy (an older patcher left it out): the same file from skytok.site, checked as above.
    // Lilita One and Monocraft sit there as lilita1 / monocraft: lilita.ttf and minecraft.ttf stay the old files older mods check.
    NSString *remote = [fid isEqualToString:@"lilita"] ? @"lilita1.ttf" : [fid isEqualToString:@"minecraft"] ? @"monocraft.ttf"
                     : [fid stringByAppendingString:@".ttf"];
    NSURL *url = [NSURL URLWithString:[@"https://skytok.site/fonts/" stringByAppendingString:remote]];
    [[NSURLSession.sharedSession dataTaskWithURL:url completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        NSInteger code = [resp isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        dispatch_async(dispatch_get_main_queue(), ^{
            [gLoading removeObject:fid];
            if (code == 200 && CLDNickFontTake(fid, data)) {
                [data writeToURL:CLDNickFontFile(fid) atomically:YES];
                CLDLog(@"nick font: %@ loaded", fid);
                [NSNotificationCenter.defaultCenter postNotificationName:@"CLDSocialChanged" object:nil];
            } else {
                gFailedAt[fid] = @(CFAbsoluteTimeGetCurrent());
                CLDLog(@"nick font: %@ not loaded (%ld%@)", fid, (long)code, err ? [@" " stringByAppendingString:err.localizedDescription] : @"");
            }
        });
    }] resume];
    return nil;
}

// The nickname label in the holder's font; TikTok's own font comes back when the label shows someone without one.
static const void *kOrigFontKey = &kOrigFontKey;
// The face of the label's words. A name that starts with an emoji answers -font with the emoji's face.
static UIFont *CLDWordsFont(UIView *label) {
    UIFont *f = [(id)label font];
    NSString *emoji = CLDEmojiFontNameIfLoaded();
    if (![f isKindOfClass:UIFont.class]) return nil;
    if (!emoji || ![f.fontName isEqualToString:emoji]) return f;
    NSAttributedString *at = [label respondsToSelector:@selector(attributedText)] ? [(id)label attributedText] : nil;
    if (![at isKindOfClass:NSAttributedString.class]) return nil;
    __block UIFont *words = nil;
    [at enumerateAttribute:NSFontAttributeName inRange:NSMakeRange(0, at.length) options:0 usingBlock:^(id v, __unused NSRange r, BOOL *stop) {
        if ([v isKindOfClass:UIFont.class] && ![((UIFont *)v).fontName isEqualToString:emoji]) { words = v; *stop = YES; }
    }];
    return words;   // nil: nothing but emoji, no letters to dress
}

// 23.12 (owner: «ники часто дёргаются, везде»): what a label wearing nick font `fid` shows when TikTok gives it `theirs`.
// TikTok sets a name's font again on every refresh of its row; the nick stood in TikTok's face until it was next drawn.
// nil: `theirs` goes on as it is.
static NSMutableDictionary<NSString *, UIFont *> *gFaceByPlace;   // the faces TikTok gives names, by place (CLDNickFontSweep)
static NSString *CLDPlaceOf(UIView *l) { return [NSString stringWithFormat:@"%@/%@", NSStringFromClass(l.class), NSStringFromClass(l.superview.class)]; }
UIFont *CLDNickFontInstead(UIView *label, UIFont *theirs, NSString *fid) {
    if (!CLDNickFontKnown(fid) || ![theirs isKindOfClass:UIFont.class] || CLDNickFontIs(theirs.fontName)) return nil;
    if ([theirs.fontName isEqualToString:CLDEmojiFontNameIfLoaded() ?: @""]) return nil;
    theirs = CLDFontAdjusted(theirs) ?: theirs;
    // 22.12: the reference's size per font (Handwritten ×1.2, Lobster ×1.05, Minecraft ×0.95) against TikTok's own size
    UIFont *f = CLDNickFont(fid, theirs.pointSize * CLDNickFontScale(fid));
    if (f) {
        objc_setAssociatedObject(label, kOrigFontKey, theirs, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (label.superview) {
            if (!gFaceByPlace) gFaceByPlace = [NSMutableDictionary dictionary];
            gFaceByPlace[CLDPlaceOf(label)] = theirs;
        }
    }
    return f;
}
// The size of a name is chosen by its row (CLDInboxM3.x): what the nick font is counted from follows it, or the two sizes would
// be put on in turns.
void CLDNickFontBase(UIView *label, UIFont *theirs) {
    UIFont *was = objc_getAssociatedObject(label, kOrigFontKey);
    if (theirs && !(was && fabs(was.pointSize - theirs.pointSize) < 0.01 && [was.fontName isEqualToString:theirs.fontName]))
        objc_setAssociatedObject(label, kOrigFontKey, theirs, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
void CLDApplyNickFontOnly(UIView *label, NSString *fid) {
    if (![label respondsToSelector:@selector(setFont:)] || ![label respondsToSelector:@selector(font)]) return;
    UIFont *orig = objc_getAssociatedObject(label, kOrigFontKey);
    BOOL known = CLDNickFontKnown(fid);
    if (!known && !orig) return;
    UIFont *cur = CLDWordsFont(label);
    BOOL ours = cur && CLDNickFontIs(cur.fontName);
    if (!known) {
        objc_setAssociatedObject(label, kOrigFontKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (ours || !cur) [(id)label setFont:orig];
        return;
    }
    if (!cur) return;
    UIFont *f;
    if (ours) f = CLDNickFont(fid, (orig ? orig.pointSize : cur.pointSize / MAX(0.5, gScaleByName[cur.fontName].doubleValue ?: 1)) * CLDNickFontScale(fid));
    else f = CLDNickFontInstead(label, cur, fid);
    if (!f) return;
    if (![cur.fontName isEqualToString:f.fontName] || fabs(cur.pointSize - f.pointSize) > 0.1) [(id)label setFont:f];
}

// 19.12 (owner, Saved 331535, 331605: «ники часто обрезаются, они вообще нигде не должны отрезаться»): TikTok sizes a name
// label for its own font; a wider nick font (or a long name) ran past that width and the end became «…». A one-line name
// label now draws the whole name a little smaller instead (UILabel's own fit, never under 82 % — still readable); the
// font itself is not changed, so nothing measures against a shrunk font later.
// 24.12 (Saved 337738: «ники все также меняют размер»): it was put on every nick that passed here, also on those with no font of
// their own (each comment, each author of the feed), and a stranger's name shrank and grew with the width of its row. Only a
// name in a nick font is fitted, and it gives TikTok's own fitting back when it takes the font off.
static const void *kFitWasKey = &kFitWasKey;
static void CLDFitWholeNick(UIView *label, BOOL worn) {
    if (![label isKindOfClass:UILabel.class]) return;
    UILabel *l = (UILabel *)label;
    NSArray *was = objc_getAssociatedObject(l, kFitWasKey);
    if (!worn) {
        if (!was) return;
        objc_setAssociatedObject(l, kFitWasKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CLDLabelFit(l, [was[0] boolValue], [was[1] doubleValue]);
        l.baselineAdjustment = (UIBaselineAdjustment)[was[2] integerValue];
        return;
    }
    if (l.numberOfLines != 1) return;
    if (!was) objc_setAssociatedObject(l, kFitWasKey, @[@(l.adjustsFontSizeToFitWidth), @(l.minimumScaleFactor), @(l.baselineAdjustment)], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CLDLabelFit(l, YES, l.minimumScaleFactor <= 0 || l.minimumScaleFactor > 0.82 ? 0.82 : l.minimumScaleFactor);
    if (l.baselineAdjustment != UIBaselineAdjustmentAlignCenters) l.baselineAdjustment = UIBaselineAdjustmentAlignCenters;
}

// 24.12: a name with no style of its own in somebody's nick font: TikTok made its text with the font it read from a label that
// was wearing one. The size stays, the face is TikTok's again (the one its label in this place had).
void CLDNickFontSweep(UIView *label) {
    static Class tux;
    if (!tux) tux = NSClassFromString(@"TUXLabel");   // TikTok's own labels; the mod's font picker draws with UILabel
    if (!gScaleByName.count || !tux || ![label isKindOfClass:tux] || objc_getAssociatedObject(label, kOrigFontKey)) return;
    UIFont *cur = CLDWordsFont(label);
    if (!cur || !CLDNickFontIs(cur.fontName)) return;
    CGFloat size = cur.pointSize / MAX(0.5, gScaleByName[cur.fontName].doubleValue ?: 1);
    UIFont *face = gFaceByPlace[CLDPlaceOf(label)];
    UIFont *f = face ? [face fontWithSize:size] : [UIFont systemFontOfSize:size weight:UIFontWeightSemibold];
    [(id)label setFont:f];
    static int told;
    if (told++ < 6) CLDLog(@"nick font: taken off a name that has none (%@)", CLDPlaceOf(label));
}

// The size of the line's own letters: a nick font is drawn larger or smaller than them (its scale), the badges are not.
CGFloat CLDLettersSize(UIFont *f) {
    if (![f isKindOfClass:UIFont.class]) return 0;
    double k = gScaleByName.count ? gScaleByName[f.fontName ?: @""].doubleValue : 0;
    return k > 0.3 ? f.pointSize / k : f.pointSize;
}

void CLDApplyNickFont(UIView *label, NSString *fid) {
    CLDApplyNickFontOnly(label, fid);
    UIFont *now = CLDNickFontKnown(fid) ? CLDWordsFont(label) : nil;
    CLDFitWholeNick(label, now && CLDNickFontIs(now.fontName));
}
