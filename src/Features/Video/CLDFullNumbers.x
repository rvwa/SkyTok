// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// «Полные числа» (feature.fullNumbers; 2.1.73, owner: «сделай функцию «показывать полные числа»: вместо 13 тыс. будет 13087»).
// TikTok writes its counts short («13,1 тыс.», «2,4 млн», «13.1K»). The exact numbers are in the models next to them — a
// video's statistics in the feed, an account's counters on its profile — so every short count there is matched to the
// exact number it stands for (the one it rounds from) and written out in full. Nothing is guessed: a short count with no
// exact number that rounds to it stays as TikTok wrote it.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDSettings.h"
#import "CLDSafeKV.h"
#import "CLDLabelFit.h"
#import "CLDLogger.h"

static BOOL CLDFullOn(void) { return [CLDSettings.shared boolForKey:@"feature.fullNumbers"]; }

// «13,1 тыс.» → 13100 with its step (100); NO for anything that is not a short count.
static BOOL CLDParseShort(NSString *t, double *value, double *step) {
    static NSRegularExpression *re;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        re = [NSRegularExpression regularExpressionWithPattern:@"^\\s*([0-9]+)(?:[.,]([0-9]+))?\\s*(тыс|тис|мың|млн|млрд|мільйон|K|M|B|k|m|b)\\.?\\s*$" options:0 error:nil];
    });
    if (t.length < 2 || t.length > 16) return NO;
    NSTextCheckingResult *m = [re firstMatchInString:t options:0 range:NSMakeRange(0, t.length)];
    if (!m) return NO;
    NSString *whole = [t substringWithRange:[m rangeAtIndex:1]];
    NSRange fr = [m rangeAtIndex:2];
    NSString *frac = fr.location != NSNotFound ? [t substringWithRange:fr] : @"";
    NSString *unit = [[t substringWithRange:[m rangeAtIndex:3]] lowercaseString];
    double mul = [unit isEqualToString:@"млрд"] || [unit isEqualToString:@"b"] ? 1e9
               : [unit hasPrefix:@"млн"] || [unit hasPrefix:@"мільйон"] || [unit isEqualToString:@"m"] ? 1e6 : 1e3;
    double v = [[NSString stringWithFormat:@"%@.%@", whole, frac.length ? frac : @"0"] doubleValue] * mul;
    *value = v;
    *step = mul / pow(10, frac.length);
    return YES;
}

// the exact number a short one was made from (TikTok rounds down or to nearest: one step either way); nil: none
static NSString *CLDFullFor(NSString *text, NSArray<NSNumber *> *exact) {
    double val = 0, step = 0;
    if (!text.length || !exact.count || !CLDParseShort(text, &val, &step)) return nil;
    long long best = -1;
    for (NSNumber *e in exact) {
        long long x = e.longLongValue;
        if (x >= val - step && x < val + step && (best < 0 || llabs(x - (long long)val) < llabs(best - (long long)val))) best = x;
    }
    return best >= 0 ? [NSString stringWithFormat:@"%lld", best] : nil;
}

static void CLDFullIn(UIView *root, NSArray<NSNumber *> *exact) {
    if (!root || !exact.count) return;
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:root];
    for (NSUInteger n = 0; n < q.count && n < 400; n++) {
        UIView *v = q[n];
        if (v.hidden) continue;
        if ([v isKindOfClass:UILabel.class]) {
            UILabel *l = (UILabel *)v;
            NSString *full = CLDFullFor(l.text, exact);
            if (full && ![l.text isEqualToString:full]) {
                l.text = full;
                CLDLabelFit(l, YES, 0.7);
            }
            continue;
        }
        [q addObjectsFromArray:v.subviews];
    }
}

static NSArray<NSNumber *> *CLDNumbersOf(id model, NSArray<NSString *> *keys) {
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *k in keys) {
        id v = CLDSafeKV(model, k);
        if ([v respondsToSelector:@selector(longLongValue)] && [v longLongValue] >= 1000) [out addObject:@([v longLongValue])];
    }
    return out;
}

// The video's statistics, found the way the feed buttons find it (CLDFeedButtons.x): the caption or the author's avatar
// carry the AWEAwemeModel.
static id CLDFeedAwemeIn(UIView *root) {
    static Class aw, desc, av;
    if (!aw) { aw = NSClassFromString(@"AWEAwemeModel"); desc = NSClassFromString(@"AWEPlayInteractionDescriptionLabel"); av = NSClassFromString(@"AWEPlayInteractionUserAvatarView"); }
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:root];
    for (NSUInteger n = 0; n < q.count && n < 400; n++) {
        UIView *x = q[n];
        if ((desc && [x isKindOfClass:desc]) || (av && [x isKindOfClass:av])) {
            id a = CLDSafeKV(x, @"model");
            if (aw && [a isKindOfClass:aw]) return a;
        }
        [q addObjectsFromArray:x.subviews];
    }
    return nil;
}

static NSArray<NSNumber *> *CLDFeedNumbers(id aweme) {
    return CLDNumbersOf(CLDSafeKV(aweme, @"statistics"), @[@"diggCount", @"commentCount", @"shareCount", @"favoriteCount", @"collectCount", @"playCount",
                                                           @"repostCount", @"upvoteCount", @"forwardCount"]);
}
// 24.12 (Saved 337313: «баг на лайках», the count goes from 706630 back to «706,6 тыс.» after a like): the page was read
// only when it was laid out, and TikTok writes the count anew on a like, a save and a return to the video without that. The
// button now keeps its video and writes the whole number itself, whenever TikTok gives it a short one.
static const void *kButtonVideoKey = &kButtonVideoKey;   // on a button: a weak box with its video
static id CLDButtonVideo(id button) {
    id (^box)(void) = objc_getAssociatedObject(button, kButtonVideoKey);
    return box ? box() : nil;
}
static void CLDButtonsKnow(UIView *root, id aweme) {
    static Class cls;
    if (!cls) cls = NSClassFromString(@"AWEFeedVideoButton");
    if (!cls || !aweme) return;
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:root];
    for (NSUInteger n = 0; n < q.count && n < 400; n++) {
        UIView *v = q[n];
        if ([v isKindOfClass:cls]) {
            if (CLDButtonVideo(v) == aweme) continue;
            __weak id w = aweme;
            objc_setAssociatedObject(v, kButtonVideoKey, ^id { return w; }, OBJC_ASSOCIATION_COPY_NONATOMIC);
            continue;
        }
        [q addObjectsFromArray:v.subviews];
    }
}
static UILabel *CLDButtonLabel(id button) {
    UILabel *l = CLDSafeKV(button, @"label");
    return [l isKindOfClass:UILabel.class] ? l : nil;
}
static void CLDButtonWhole(id button, NSArray<NSNumber *> *numbers) {
    UILabel *l = CLDButtonLabel(button);
    NSString *full = CLDFullFor(l.text, numbers);
    if (!full) return;
    l.text = full;
    CLDLabelFit(l, YES, 0.7);
}

%group Feed
%hook TTKFeedInteractionMainView
- (void)layoutSubviews {
    %orig;
    if (!CLDFullOn()) return;
    @try {
        id aweme = CLDFeedAwemeIn((UIView *)self);
        CLDButtonsKnow((UIView *)self, aweme);
        CLDFullIn((UIView *)self, CLDFeedNumbers(aweme));
    } @catch (__unused NSException *e) {}
}
%end
%hook AWEFeedVideoButton
- (void)setLabelStringWithNumber:(long long)number needLocalFormat:(BOOL)local maxWidth:(double)width {
    %orig;
    if (number < 1000 || !CLDFullOn()) return;
    @try { CLDButtonWhole(self, @[@(number)]); } @catch (__unused NSException *e) {}
}
- (void)setLabelString:(NSString *)text {
    %orig;
    if (!CLDFullOn()) return;
    @try { CLDButtonWhole(self, CLDFeedNumbers(CLDButtonVideo(self))); } @catch (__unused NSException *e) {}
}
- (void)setLabelString:(NSString *)text fontSize:(double)size maxWidth:(double)width {
    %orig;
    if (!CLDFullOn()) return;
    @try { CLDButtonWhole(self, CLDFeedNumbers(CLDButtonVideo(self))); } @catch (__unused NSException *e) {}
}
%end
%end

// An account's counters on its profile: the header's account model.
static id CLDHeaderUser(UIView *header) {
    for (NSString *k in @[@"user", @"userModel", @"viewModel", @"model", @"context"]) {
        id v = CLDSafeKV(header, k);
        if ([v respondsToSelector:NSSelectorFromString(@"followerCount")]) return v;
        for (NSString *k2 in @[@"user", @"userModel", @"model"]) {
            id w = CLDSafeKV(v, k2);
            if ([w respondsToSelector:NSSelectorFromString(@"followerCount")]) return w;
        }
    }
    return nil;
}
%group Header
%hook TTKProfileHeaderView
- (void)layoutSubviews {
    %orig;
    if (!CLDFullOn()) return;
    @try {
        id user = CLDHeaderUser((UIView *)self);
        CLDFullIn((UIView *)self, CLDNumbersOf(user, @[@"followerCount", @"followingCount", @"totalFavorited", @"favoritingCount", @"awemeCount", @"friendCount"]));
    } @catch (__unused NSException *e) {}
}
%end
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    if (objc_getClass("TTKFeedInteractionMainView")) %init(Feed);
    if (objc_getClass("TTKProfileHeaderView")) %init(Header);
}
