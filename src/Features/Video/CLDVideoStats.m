// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// 18.12 (owner, the kit's photos 23–24 and its parts 8/9, 9/9): «Статистика видео». A tap on the date under a video opens
// the post's numbers (views and views an hour, engagement, likes, comments, shares, saves, reposts, downloads, each with its
// share of the views), «Динамика» — a chart of how they grew — and the details (time, region, file, sound, hashtags, link, ID).
// The chart is a history SkyTok users build together: now and then a client sends the post's PUBLIC totals (POST /vstats),
// the server keeps one point per post per half hour, GET /vstats/<aid> gives the series. A point carries the post's ID, the
// time and five counters — no viewer, device or account; «Статистика для всех» in the menu stops the sending.
#import "../../UI/Components/CLDGlyph.h"
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDSafeKV.h"
#import "CLDSettings.h"
#import "CLDLogger.h"
#import "CLDLoc.h"
#import "CLDTheme.h"

NSString *CLDRegionRealAwemeRegion(id aweme);

static NSString * const kVSBase = @"https://skytok.site/vstats";

#pragma mark - reading the post

static NSString *CLDVSStr(id v) {
    if ([v isKindOfClass:NSString.class]) return v;
    if ([v isKindOfClass:NSNumber.class]) return [v stringValue];
    return nil;
}
NSString *CLDVSAid(id aweme) {
    if (!aweme) return nil;
    for (NSString *k in @[@"awemeId", @"awemeID", @"itemID"]) {
        NSString *s = CLDVSStr(CLDSafeKV(aweme, k));
        if (s.length >= 6 && s.length <= 25 && [s rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location == NSNotFound) return s;
    }
    return nil;
}
static long long CLDVSNum(id st, NSArray<NSString *> *keys) {
    for (NSString *k in keys) {
        id v = CLDSafeKV(st, k);
        if ([v isKindOfClass:NSNumber.class] || [v isKindOfClass:NSString.class]) return MAX(0LL, [v longLongValue]);
    }
    return -1;   // TikTok did not give it
}
typedef struct { long long play, digg, comment, share, collect, download, repost; } CLDVSCounts;
static CLDVSCounts CLDVSCountsOf(id aweme) {
    id st = CLDSafeKV(aweme, @"statistics");
    CLDVSCounts c;
    c.play = CLDVSNum(st, @[@"playCount"]);
    c.digg = CLDVSNum(st, @[@"diggCount"]);
    c.comment = CLDVSNum(st, @[@"commentCount"]);
    c.share = CLDVSNum(st, @[@"shareCount"]);
    c.collect = CLDVSNum(st, @[@"collectCount", @"favoriteCount"]);
    c.download = CLDVSNum(st, @[@"downLoadCount", @"downloadCount"]);
    c.repost = CLDVSNum(st, @[@"repostCount", @"forwardCount"]);
    return c;
}
// a public post only: not private, friends-only, under review or removed (drafts and chat attachments have no public ID here)
static BOOL CLDVSPublic(id aweme) {
    id status = CLDSafeKV(aweme, @"status");
    if (!status) return YES;
    if ([CLDSafeKV(status, @"privacyType") integerValue] != 0) return NO;
    for (NSString *k in @[@"isSelfSeeing", @"deleted", @"inReviewing", @"isProhibited"])
        if ([CLDSafeKV(status, k) boolValue]) return NO;
    return YES;
}

#pragma mark - sending the points (POST /vstats)

static NSString * const kSeenKey = @"skytok.vstats.seen";     // aid → when this device last sent it (500 at most)
static NSString * const kQueueKey = @"skytok.vstats.queue";   // points not sent yet (200 at most, an hour old at most)
static NSString * const kSentKey = @"skytok.vstats.sentAt";
static BOOL gVSFlying;

static void CLDVSFlush(void) {
    if (gVSFlying) return;
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    NSArray *q = [d arrayForKey:kQueueKey] ?: @[];
    double now = NSDate.date.timeIntervalSince1970, sent = [d doubleForKey:kSentKey];
    if (!q.count || (q.count < 40 && now - sent < 300)) return;   // a batch of 40, or 5 minutes after the last sending
    NSArray *batch = [q subarrayWithRange:NSMakeRange(0, MIN((NSUInteger)50, q.count))];
    NSData *body = [NSJSONSerialization dataWithJSONObject:@{ @"points": batch } options:0 error:nil];
    if (!body) return;
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:kVSBase]];
    r.HTTPMethod = @"POST";
    r.HTTPBody = body;
    r.timeoutInterval = 15;
    [r setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    gVSFlying = YES;
    [d setDouble:now forKey:kSentKey];
    [[NSURLSession.sharedSession dataTaskWithRequest:r completionHandler:^(__unused NSData *data, NSURLResponse *resp, NSError *err) {
        NSInteger code = [resp isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        dispatch_async(dispatch_get_main_queue(), ^{
            gVSFlying = NO;
            // taken, or refused for good (a 4xx but «too many» and «not there yet» does not get better on a retry)
            BOOL done = (code >= 200 && code < 300) || (code >= 400 && code < 500 && code != 429 && code != 404 && code != 408);
            if (done) {
                NSMutableArray *rest = [[d arrayForKey:kQueueKey] ?: @[] mutableCopy];
                [rest removeObjectsInArray:batch];
                [d setObject:rest forKey:kQueueKey];
            }
            CLDLog(@"vstats: %lu point(s) %@ (HTTP %ld%@)", (unsigned long)batch.count, done ? @"sent" : @"kept for later", (long)code,
                   err ? [@", " stringByAppendingString:err.localizedDescription] : @"");
        });
    }] resume];
}

// When a public post starts playing (and when its statistics open): its totals, once an hour per post from this device.
void CLDVStatsNote(id aweme) {
    @try {
        if (!aweme || ![CLDSettings.shared boolForKey:@"vstats.share"]) return;
        NSString *aid = CLDVSAid(aweme);
        CLDVSCounts c = CLDVSCountsOf(aweme);
        if (!aid || c.play <= 0 || !CLDVSPublic(aweme)) return;
        NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
        double now = NSDate.date.timeIntervalSince1970;
        NSMutableDictionary *seen = [([d dictionaryForKey:kSeenKey] ?: @{}) mutableCopy];
        if (now - [seen[aid] doubleValue] < 3600) return;
        seen[aid] = @((long long)now);
        if (seen.count > 500) {
            NSArray *oldest = [seen keysSortedByValueUsingSelector:@selector(compare:)];
            [seen removeObjectsForKeys:[oldest subarrayWithRange:NSMakeRange(0, seen.count - 500)]];
        }
        [d setObject:seen forKey:kSeenKey];
        NSMutableArray *q = [NSMutableArray array];
        for (NSDictionary *p in [d arrayForKey:kQueueKey] ?: @[])   // the server would re-date a point older than an hour
            if ([p isKindOfClass:NSDictionary.class] && now - [p[@"t"] doubleValue] < 3300) [q addObject:p];
        [q addObject:@{ @"aid": aid, @"t": @((long long)now), @"play": @(c.play), @"digg": @(MAX(0LL, c.digg)),
                        @"comment": @(MAX(0LL, c.comment)), @"share": @(MAX(0LL, c.share)), @"collect": @(MAX(0LL, c.collect)) }];
        if (q.count > 200) [q removeObjectsInRange:NSMakeRange(0, q.count - 200)];
        [d setObject:q forKey:kQueueKey];
        CLDVSFlush();
    } @catch (__unused NSException *e) {}
}

#pragma mark - numbers as the page writes them

static BOOL CLDVSComma(void) { return ![CLDLang() isEqualToString:@"en"]; }
static NSString *CLDVSDec(double v, int places) {
    NSString *s = [NSString stringWithFormat:@"%.*f", places, v];
    return CLDVSComma() ? [s stringByReplacingOccurrencesOfString:@"." withString:@","] : s;
}
// 2 152 with no-break spaces (2,152 in English)
static NSString *CLDVSWhole(long long n) {
    NSString *digits = [NSString stringWithFormat:@"%lld", MAX(0LL, n)];
    NSMutableString *out = [NSMutableString string];
    for (NSUInteger i = 0; i < digits.length; i++) {
        if (i && (digits.length - i) % 3 == 0) [out appendString:CLDVSComma() ? @" " : @","];
        [out appendString:[digits substringWithRange:NSMakeRange(i, 1)]];
    }
    return out;
}
// to 10 000 the whole number, then «643,8 тыс.», «6,7 млн», «1 млрд» (one decimal, no «,0»)
static NSString *CLDVSCompact(long long n) {
    if (n < 0) return @"—";
    if (n < 10000) return CLDVSWhole(n);
    NSArray *units = @[CLDL(@"тыс."), CLDL(@"млн"), CLDL(@"млрд")];
    double v = (double)n;
    int u = -1;
    while (v >= 1000 && u < 2) { v /= 1000; u++; }
    double r = round(v * 10) / 10;
    if (r >= 1000 && u < 2) { r /= 1000; u++; }
    NSString *num = fmod(r, 1) == 0 ? [NSString stringWithFormat:@"%.0f", r] : CLDVSDec(r, 1);
    return [NSString stringWithFormat:@"%@ %@", num, units[u]];
}
NSString *CLDShortCount(long long n) { return CLDVSCompact(n); }   // for the sound page too
static NSString *CLDVSPct(double part, double play) {
    if (play <= 0 || part < 0) return @"—";
    return [CLDVSDec(100.0 * part / play, 2) stringByAppendingString:@"%"];
}

#pragma mark - the chart

@interface CLDVSChart : UIView
@property (nonatomic, copy) NSArray<NSArray<NSNumber *> *> *rows;   // [t, play, digg, comment, share, collect]
@property (nonatomic) NSInteger column;                             // 1 views · 2 likes · 3 comments
@property (nonatomic, copy) NSString *note;                         // instead of the line: loading, or too few points
@end
@implementation CLDVSChart
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) { self.opaque = NO; self.backgroundColor = UIColor.clearColor; self.contentMode = UIViewContentModeRedraw; _column = 1; }
    return self;
}
- (void)setRows:(NSArray *)rows { _rows = [rows copy]; [self setNeedsDisplay]; }
- (void)setColumn:(NSInteger)c { _column = c; [self setNeedsDisplay]; }
- (void)setNote:(NSString *)n { _note = [n copy]; [self setNeedsDisplay]; }
- (void)drawRect:(__unused CGRect)rect {
    CLDTheme *t = CLDTheme.shared;
    CGRect b = self.bounds;
    NSDictionary *small = @{ NSFontAttributeName: [UIFont systemFontOfSize:12 weight:UIFontWeightMedium], NSForegroundColorAttributeName: t.textMuted };
    if (_note.length || _rows.count < 2) {
        NSMutableParagraphStyle *ps = [NSMutableParagraphStyle new];
        ps.alignment = NSTextAlignmentCenter;
        NSDictionary *a = @{ NSFontAttributeName: [UIFont systemFontOfSize:14], NSForegroundColorAttributeName: t.textMuted, NSParagraphStyleAttributeName: ps };
        CGRect box = CGRectInset(b, 24, 0);
        CGRect need = [_note ?: @"" boundingRectWithSize:CGSizeMake(box.size.width, CGFLOAT_MAX) options:NSStringDrawingUsesLineFragmentOrigin attributes:a context:nil];
        [_note ?: @"" drawInRect:CGRectMake(box.origin.x, CGRectGetMidY(b) - ceil(need.size.height) / 2, box.size.width, ceil(need.size.height)) withAttributes:a];
        return;
    }
    // the plot: 16 at the sides, 14 above (under the labels) and 26 below (the dates)
    CGRect p = CGRectMake(16, 14 + 18, b.size.width - 32, b.size.height - 14 - 18 - 26);
    double t0 = [_rows.firstObject[0] doubleValue], t1 = [_rows.lastObject[0] doubleValue];
    double lo = DBL_MAX, hi = -DBL_MAX;
    for (NSArray *r in _rows) { double v = [r[(NSUInteger)_column] doubleValue]; lo = MIN(lo, v); hi = MAX(hi, v); }
    CGPoint (^at)(NSArray *) = ^CGPoint(NSArray *r) {
        double x = t1 > t0 ? ([r[0] doubleValue] - t0) / (t1 - t0) : 1;
        double y = hi > lo ? ([r[(NSUInteger)self.column] doubleValue] - lo) / (hi - lo) : 0.5;   // a flat series stays flat, in the middle
        return CGPointMake(p.origin.x + x * p.size.width, CGRectGetMaxY(p) - y * p.size.height);
    };
    UIBezierPath *line = [UIBezierPath bezierPath];
    for (NSUInteger i = 0; i < _rows.count; i++) { CGPoint q = at(_rows[i]); if (i) [line addLineToPoint:q]; else [line moveToPoint:q]; }
    UIColor *tone = t.accentBright;
    CGContextRef c = UIGraphicsGetCurrentContext();
    // the fill under the line, fading to nothing
    UIBezierPath *fill = [line copy];
    [fill addLineToPoint:CGPointMake(at(_rows.lastObject).x, CGRectGetMaxY(p))];
    [fill addLineToPoint:CGPointMake(at(_rows.firstObject).x, CGRectGetMaxY(p))];
    [fill closePath];
    CGContextSaveGState(c);
    [fill addClip];
    CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
    NSArray *cols = @[(id)[tone colorWithAlphaComponent:0.34].CGColor, (id)[tone colorWithAlphaComponent:0].CGColor];
    CGGradientRef g = CGGradientCreateWithColors(sp, (__bridge CFArrayRef)cols, NULL);
    CGContextDrawLinearGradient(c, g, CGPointMake(0, p.origin.y), CGPointMake(0, CGRectGetMaxY(p)), 0);
    CGGradientRelease(g);
    CGColorSpaceRelease(sp);
    CGContextRestoreGState(c);
    line.lineWidth = 2.5;
    line.lineCapStyle = kCGLineCapRound;
    line.lineJoinStyle = kCGLineJoinRound;
    [tone setStroke];
    [line stroke];
    CGPoint end = at(_rows.lastObject);
    [tone setFill];
    [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(end.x - 4, end.y - 4, 8, 8)] fill];
    // the highest value at the top left, how much it grew at the top right, the first and the last day below
    [CLDVSCompact((long long)hi) drawAtPoint:CGPointMake(16, 10) withAttributes:small];
    NSString *grew = [@"+" stringByAppendingString:CLDVSCompact((long long)(hi - lo))];
    CGSize gs = [grew sizeWithAttributes:small];
    [grew drawAtPoint:CGPointMake(b.size.width - 16 - gs.width, 10) withAttributes:small];
    NSDateFormatter *df = [NSDateFormatter new];
    df.locale = [NSLocale localeWithLocaleIdentifier:[CLDLang() isEqualToString:@"en"] ? @"en_US" : CLDLang()];
    df.dateStyle = NSDateFormatterShortStyle;
    NSString *d0 = [df stringFromDate:[NSDate dateWithTimeIntervalSince1970:t0]], *d1 = [df stringFromDate:[NSDate dateWithTimeIntervalSince1970:t1]];
    CGFloat yb = b.size.height - 20;
    [d0 drawAtPoint:CGPointMake(16, yb) withAttributes:small];
    if (![d1 isEqualToString:d0]) {
        CGSize ds = [d1 sizeWithAttributes:small];
        [d1 drawAtPoint:CGPointMake(b.size.width - 16 - ds.width, yb) withAttributes:small];
    }
}
@end

#pragma mark - the page

@interface CLDVideoStatsVC : UIViewController
- (instancetype)initWithAweme:(id)aweme ago:(NSString *)ago;
@end

@implementation CLDVideoStatsVC {
    NSString *_aid, *_nick, *_handle, *_desc, *_ago, *_region, *_sound, *_link, *_file;
    NSArray<NSString *> *_tags;
    double _created;
    BOOL _ads, _photo;
    CLDVSCounts _n;
    UIScrollView *_scroll;
    UIStackView *_column;
    CLDVSChart *_chart;
    NSArray<UIButton *> *_segs;
    UILabel *_copied;
}

- (instancetype)initWithAweme:(id)aweme ago:(NSString *)ago {
    if (!(self = [super init])) return nil;
    _aid = CLDVSAid(aweme);
    _ago = [ago copy];
    _n = CLDVSCountsOf(aweme);
    id author = CLDSafeKV(aweme, @"author");
    _nick = CLDVSStr(CLDSafeKV(author, @"nickname"));
    for (NSString *k in @[@"uniqueID", @"uniqueId", @"customID"]) { NSString *s = CLDVSStr(CLDSafeKV(author, k)); if (s.length) { _handle = s; break; } }
    _desc = CLDVSStr(CLDSafeKV(aweme, @"descriptionString")) ?: CLDVSStr(CLDSafeKV(aweme, @"desc"));
    _created = [CLDSafeKV(aweme, @"createTime") doubleValue];
    _ads = [CLDSafeKV(aweme, @"isAds") boolValue];
    NSString *iso = CLDRegionRealAwemeRegion(aweme);
    if ([iso isKindOfClass:NSString.class] && iso.length == 2) {
        NSLocale *loc = [NSLocale localeWithLocaleIdentifier:[CLDLang() isEqualToString:@"en"] ? @"en_US" : CLDLang()];
        _region = [loc localizedStringForCountryCode:iso.uppercaseString] ?: iso.uppercaseString;
    }
    // the file: m:ss · width×height · the highest bitrate TikTok streams it at; a photo post: how many photos
    NSArray *photos = CLDSafeKV(CLDSafeKV(aweme, @"photoAlbum"), @"photos");
    if ([photos isKindOfClass:NSArray.class] && photos.count) {
        _photo = YES;
        _file = [NSString stringWithFormat:CLDL(@"%lu фото"), (unsigned long)photos.count];
    } else {
        id v = CLDSafeKV(aweme, @"video");
        double ms = [CLDSafeKV(v, @"duration") doubleValue];
        long w = [CLDSafeKV(v, @"width") longValue], h = [CLDSafeKV(v, @"height") longValue];
        double best = 0;
        NSArray *models = CLDSafeKV(v, @"bitrateModels");
        for (id m in [models isKindOfClass:NSArray.class] ? models : @[]) best = MAX(best, [CLDSafeKV(m, @"bitrate") doubleValue]);
        NSMutableArray *parts = [NSMutableArray array];
        if (ms > 0) { long s = lround(ms / 1000); [parts addObject:[NSString stringWithFormat:@"%ld:%02ld", s / 60, s % 60]]; }
        if (w > 0 && h > 0) [parts addObject:[NSString stringWithFormat:@"%ld×%ld", w, h]];
        if (best > 0) [parts addObject:[NSString stringWithFormat:CLDL(@"%@ Мбит/с"), CLDVSDec(best / 1e6, 1)]];
        _file = parts.count ? [parts componentsJoinedByString:@" · "] : nil;
    }
    id music = CLDSafeKV(aweme, @"music");
    NSString *mt = CLDVSStr(CLDSafeKV(music, @"musicName")) ?: CLDVSStr(CLDSafeKV(music, @"title")), *ma = CLDVSStr(CLDSafeKV(music, @"authorName"));
    _sound = mt.length ? (ma.length ? [NSString stringWithFormat:@"%@ · %@", mt, ma] : mt) : nil;
    // hashtags: TikTok's own list and the words with # in the caption, once each whatever the case
    NSMutableArray *tags = [NSMutableArray array];
    NSMutableSet *had = [NSMutableSet set];
    void (^add)(NSString *) = ^(NSString *s) {
        s = [s stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"# \n"]];
        if (s.length && ![had containsObject:s.lowercaseString]) { [had addObject:s.lowercaseString]; [tags addObject:[@"#" stringByAppendingString:s]]; }
    };
    NSArray *extras = CLDSafeKV(aweme, @"textExtras");
    for (id x in [extras isKindOfClass:NSArray.class] ? extras : @[]) { NSString *h = CLDVSStr(CLDSafeKV(x, @"hashtagName")); if (h.length) add(h); }
    for (NSString *word in [_desc ?: @"" componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet])
        if ([word hasPrefix:@"#"] && word.length > 1) add(word);
    _tags = tags;
    if (_aid) _link = [NSString stringWithFormat:@"https://www.tiktok.com/@%@/%@/%@", _handle ?: @"", _photo ? @"photo" : @"video", _aid];
    return self;
}

- (UIStatusBarStyle)preferredStatusBarStyle {
    CGFloat ink = 1; [CLDTheme.shared.textPrimary getWhite:&ink alpha:NULL];
    return ink < 0.5 ? UIStatusBarStyleDarkContent : UIStatusBarStyleLightContent;
}

- (UILabel *)label:(CGFloat)size weight:(UIFontWeight)w color:(UIColor *)c {
    UILabel *l = [UILabel new];
    l.font = [UIFont systemFontOfSize:size weight:w];
    l.textColor = c;
    l.adjustsFontForContentSizeCategory = NO;
    return l;
}
- (UIImageView *)icon:(NSString *)sym size:(CGFloat)size color:(UIColor *)c {
    UIImageView *v = [[UIImageView alloc] initWithImage:[UIImage cld_symbol:sym size:size weight:UIImageSymbolWeightSemibold]];
    v.tintColor = c;
    v.contentMode = UIViewContentModeCenter;
    [v setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    return v;
}
- (UIView *)card {
    UIView *v = [UIView new];
    v.backgroundColor = CLDTheme.shared.surface;
    v.layer.cornerRadius = 22;
    v.layer.cornerCurve = kCACornerCurveContinuous;
    return v;
}
- (void)pin:(UIView *)inner in:(UIView *)outer insets:(UIEdgeInsets)e {
    inner.translatesAutoresizingMaskIntoConstraints = NO;
    [outer addSubview:inner];
    [NSLayoutConstraint activateConstraints:@[
        [inner.leadingAnchor constraintEqualToAnchor:outer.leadingAnchor constant:e.left],
        [inner.trailingAnchor constraintEqualToAnchor:outer.trailingAnchor constant:-e.right],
        [inner.topAnchor constraintEqualToAnchor:outer.topAnchor constant:e.top],
        [inner.bottomAnchor constraintEqualToAnchor:outer.bottomAnchor constant:-e.bottom]]];
}
- (UILabel *)section:(NSString *)title {
    UILabel *l = [self label:15 weight:UIFontWeightMedium color:CLDTheme.shared.accentBright];
    l.text = title;
    UIView *pad = [UIView new];
    [self pin:l in:pad insets:UIEdgeInsetsMake(18, 20, 6, 20)];
    [_column addArrangedSubview:pad];
    return l;
}

// a tap copies the whole value
static const void *kCopyKey = &kCopyKey;
- (void)copyable:(UIView *)v text:(NSString *)s {
    if (!s.length) return;
    objc_setAssociatedObject(v, kCopyKey, s, OBJC_ASSOCIATION_COPY_NONATOMIC);
    v.userInteractionEnabled = YES;
    [v addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(copyTap:)]];
}
- (void)copyTap:(UITapGestureRecognizer *)g {
    NSString *s = objc_getAssociatedObject(g.view, kCopyKey);
    if (!s.length) return;
    UIPasteboard.generalPasteboard.string = s;
    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
    _copied.alpha = 0;
    _copied.hidden = NO;
    [UIView animateWithDuration:0.18 animations:^{ self->_copied.alpha = 1; } completion:^(__unused BOOL f) {
        [UIView animateWithDuration:0.3 delay:1.0 options:0 animations:^{ self->_copied.alpha = 0; } completion:nil];
    }];
}

// one cell of the grid: the icon and its name, the value (titleLarge), the line under it
- (UIView *)tile:(NSString *)sym title:(NSString *)title value:(NSString *)value sub:(NSString *)sub copy:(NSString *)copy {
    CLDTheme *t = CLDTheme.shared;
    UIView *cell = [UIView new];
    if (!title) return cell;   // the empty place on the right
    UIStackView *head = [[UIStackView alloc] initWithArrangedSubviews:@[[self icon:sym size:15 color:t.accentBright], [self label:15 weight:UIFontWeightMedium color:t.textPrimary]]];
    head.spacing = 6;
    head.alignment = UIStackViewAlignmentCenter;
    ((UILabel *)head.arrangedSubviews[1]).text = title;
    UILabel *v = [self label:22 weight:UIFontWeightRegular color:t.textPrimary];
    v.text = value;
    v.adjustsFontSizeToFitWidth = YES;
    v.minimumScaleFactor = 0.7;
    UILabel *s = [self label:13 weight:UIFontWeightRegular color:t.textMuted];
    s.text = sub ?: @" ";
    s.hidden = !sub;
    UIStackView *col = [[UIStackView alloc] initWithArrangedSubviews:sub ? @[head, v, s] : @[head, v]];
    col.axis = UILayoutConstraintAxisVertical;
    col.alignment = UIStackViewAlignmentLeading;
    col.spacing = 4;
    [col setCustomSpacing:6 afterView:head];
    [self pin:col in:cell insets:UIEdgeInsetsMake(12, 16, 12, 12)];
    [self copyable:cell text:copy];
    cell.accessibilityLabel = [NSString stringWithFormat:@"%@: %@", title, value];
    cell.isAccessibilityElement = YES;
    return cell;
}
- (void)pairIn:(UIStackView *)grid left:(UIView *)l right:(UIView *)r {
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[l, r]];
    row.distribution = UIStackViewDistributionFillEqually;
    row.alignment = UIStackViewAlignmentTop;
    [grid addArrangedSubview:row];
}

// a details row: the icon, the name and the value — short at the right, long under the name
- (UIView *)detail:(NSString *)sym title:(NSString *)title value:(NSString *)value first:(BOOL)first last:(BOOL)last {
    CLDTheme *t = CLDTheme.shared;
    UIView *row = [UIView new];
    row.backgroundColor = t.surface;
    row.layer.cornerCurve = kCACornerCurveContinuous;
    row.layer.cornerRadius = first || last ? 22 : 5;
    row.layer.maskedCorners = first && last ? (kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner | kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner)
                            : first ? (kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner) : last ? (kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner)
                            : (kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner | kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner);
    if (!first && !last) row.layer.cornerRadius = 4;
    UIImageView *ic = [self icon:sym size:19 color:t.textMuted];
    [ic.widthAnchor constraintEqualToConstant:28].active = YES;
    UILabel *name = [self label:17 weight:UIFontWeightRegular color:t.textPrimary];
    name.text = title;
    UILabel *val = [self label:15 weight:UIFontWeightRegular color:t.textMuted];
    val.text = value;
    BOOL longOne = value.length > 22 || [value containsString:@"\n"];
    UIView *text;
    if (longOne) {
        val.numberOfLines = 0;
        UIStackView *s = [[UIStackView alloc] initWithArrangedSubviews:@[name, val]];
        s.axis = UILayoutConstraintAxisVertical;
        s.spacing = 3;
        text = s;
    } else {
        val.textAlignment = NSTextAlignmentRight;
        [name setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        UIStackView *s = [[UIStackView alloc] initWithArrangedSubviews:@[name, val]];
        s.spacing = 12;
        s.alignment = UIStackViewAlignmentFirstBaseline;
        text = s;
    }
    UIStackView *line = [[UIStackView alloc] initWithArrangedSubviews:@[ic, text]];
    line.spacing = 18;
    line.alignment = UIStackViewAlignmentCenter;
    [self pin:line in:row insets:UIEdgeInsetsMake(14, 18, 14, 20)];
    [row.heightAnchor constraintGreaterThanOrEqualToConstant:60].active = YES;
    [self copyable:row text:value];
    row.isAccessibilityElement = YES;
    row.accessibilityLabel = [NSString stringWithFormat:@"%@: %@", title, value];
    return row;
}

- (NSString *)postedText {
    if (_created <= 0) return nil;
    NSDateFormatter *df = [NSDateFormatter new];
    df.locale = [NSLocale localeWithLocaleIdentifier:[CLDLang() isEqualToString:@"en"] ? @"en_US" : CLDLang()];
    df.dateStyle = NSDateFormatterMediumStyle;
    df.timeStyle = NSDateFormatterShortStyle;
    return [df stringFromDate:[NSDate dateWithTimeIntervalSince1970:_created]];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    CLDTheme *t = CLDTheme.shared;
    self.view.backgroundColor = t.bg;

    // the top bar: a round back arrow, the title, share
    UIButton *back = [UIButton buttonWithType:UIButtonTypeSystem];
    [back setImage:[UIImage cld_symbol:@"arrow.left" size:18 weight:UIImageSymbolWeightSemibold] forState:UIControlStateNormal];
    back.tintColor = t.textPrimary;
    back.backgroundColor = t.surface;
    back.layer.cornerRadius = 22;
    back.accessibilityLabel = CLDL(@"Назад");
    [back addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];
    UIButton *share = [UIButton buttonWithType:UIButtonTypeSystem];
    [share setImage:[UIImage cld_symbol:@"square.and.arrow.up" size:19 weight:UIImageSymbolWeightSemibold] forState:UIControlStateNormal];
    share.tintColor = t.textPrimary;
    share.accessibilityLabel = CLDL(@"Поделиться");
    [share addTarget:self action:@selector(shareTap:) forControlEvents:UIControlEventTouchUpInside];
    UILabel *title = [self label:24 weight:UIFontWeightRegular color:t.textPrimary];
    title.text = CLDL(@"Статистика видео");
    title.adjustsFontSizeToFitWidth = YES;
    title.minimumScaleFactor = 0.75;
    UIView *bar = [UIView new];
    for (UIView *v in @[back, title, share]) { v.translatesAutoresizingMaskIntoConstraints = NO; [bar addSubview:v]; }
    bar.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:bar];
    [NSLayoutConstraint activateConstraints:@[
        [bar.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [bar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [bar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [bar.heightAnchor constraintEqualToConstant:60],
        [back.leadingAnchor constraintEqualToAnchor:bar.leadingAnchor constant:12],
        [back.centerYAnchor constraintEqualToAnchor:bar.centerYAnchor],
        [back.widthAnchor constraintEqualToConstant:44], [back.heightAnchor constraintEqualToConstant:44],
        [title.leadingAnchor constraintEqualToAnchor:back.trailingAnchor constant:14],
        [title.centerYAnchor constraintEqualToAnchor:bar.centerYAnchor],
        [title.trailingAnchor constraintLessThanOrEqualToAnchor:share.leadingAnchor constant:-8],
        [share.trailingAnchor constraintEqualToAnchor:bar.trailingAnchor constant:-12],
        [share.centerYAnchor constraintEqualToAnchor:bar.centerYAnchor],
        [share.widthAnchor constraintEqualToConstant:44], [share.heightAnchor constraintEqualToConstant:44]]];

    _scroll = [UIScrollView new];
    _scroll.alwaysBounceVertical = YES;
    _scroll.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_scroll];
    [NSLayoutConstraint activateConstraints:@[
        [_scroll.topAnchor constraintEqualToAnchor:bar.bottomAnchor],
        [_scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_scroll.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor]]];
    _column = [UIStackView new];
    _column.axis = UILayoutConstraintAxisVertical;
    _column.spacing = 10;
    _column.translatesAutoresizingMaskIntoConstraints = NO;
    [_scroll addSubview:_column];
    [NSLayoutConstraint activateConstraints:@[
        [_column.topAnchor constraintEqualToAnchor:_scroll.contentLayoutGuide.topAnchor constant:4],
        [_column.bottomAnchor constraintEqualToAnchor:_scroll.contentLayoutGuide.bottomAnchor constant:-28],
        [_column.leadingAnchor constraintEqualToAnchor:_scroll.frameLayoutGuide.leadingAnchor constant:14],
        [_column.trailingAnchor constraintEqualToAnchor:_scroll.frameLayoutGuide.trailingAnchor constant:-14]]];

    // the author: the round icon, the nick, @name · how long ago, the caption (three lines at most)
    {
        UIView *card = [self card];
        UIImageView *who = [self icon:@"person.crop.circle" size:26 color:t.textPrimary];
        UILabel *nick = [self label:17 weight:UIFontWeightSemibold color:t.textPrimary];
        nick.text = _nick.length ? _nick : (_handle ?: @"");
        UILabel *sub = [self label:15 weight:UIFontWeightRegular color:t.textMuted];
        NSMutableArray *bits = [NSMutableArray array];
        if (_handle.length) [bits addObject:[@"@" stringByAppendingString:_handle]];
        if (_ago.length) [bits addObject:_ago];
        sub.text = [bits componentsJoinedByString:@"  ·  "];
        UIStackView *names = [[UIStackView alloc] initWithArrangedSubviews:@[nick, sub]];
        names.axis = UILayoutConstraintAxisVertical;
        names.spacing = 2;
        UIStackView *top = [[UIStackView alloc] initWithArrangedSubviews:@[who, names]];
        top.spacing = 14;
        top.alignment = UIStackViewAlignmentCenter;
        [who.widthAnchor constraintEqualToConstant:44].active = YES;
        NSMutableArray *parts = [NSMutableArray arrayWithObject:top];
        if (_desc.length) {
            UILabel *d = [self label:15 weight:UIFontWeightRegular color:t.textPrimary];
            d.text = _desc;
            d.numberOfLines = 3;
            [parts addObject:d];
            [self copyable:d text:_desc];
        }
        UIStackView *col = [[UIStackView alloc] initWithArrangedSubviews:parts];
        col.axis = UILayoutConstraintAxisVertical;
        col.spacing = 12;
        [self pin:col in:card insets:UIEdgeInsetsMake(16, 14, 16, 16)];
        [_column addArrangedSubview:card];
    }

    // the numbers: two equal columns, no lines between the cells
    {
        UIView *card = [self card];
        UIStackView *grid = [UIStackView new];
        grid.axis = UILayoutConstraintAxisVertical;
        grid.spacing = 4;
        double play = (double)_n.play;
        double hours = _created > 0 ? MAX(1.0 / 60, (NSDate.date.timeIntervalSince1970 - _created) / 3600) : 0;
        NSString *perHour = hours > 0 && play >= 0 ? [NSString stringWithFormat:CLDL(@"%@ в час"), CLDVSCompact(llround(play / hours))] : nil;
        long long sum = MAX(0LL, _n.digg) + MAX(0LL, _n.comment) + MAX(0LL, _n.share) + MAX(0LL, _n.collect);
        NSString *eng = CLDVSPct((double)sum, play);
        [self pairIn:grid left:[self tile:@"play.circle.fill" title:CLDL(@"Просмотры") value:CLDVSCompact(_n.play) sub:perHour copy:_n.play >= 0 ? [NSString stringWithFormat:@"%lld", _n.play] : nil]
               right:[self tile:@"bolt.fill" title:CLDL(@"Вовлечённость") value:eng sub:nil copy:eng]];
        [self pairIn:grid left:[self tile:@"heart.fill" title:CLDL(@"Лайки") value:CLDVSCompact(_n.digg) sub:CLDVSPct((double)_n.digg, play) copy:[NSString stringWithFormat:@"%lld", MAX(0LL, _n.digg)]]
               right:[self tile:@"text.bubble.fill" title:CLDL(@"Комментарии") value:CLDVSCompact(_n.comment) sub:CLDVSPct((double)_n.comment, play) copy:[NSString stringWithFormat:@"%lld", MAX(0LL, _n.comment)]]];
        [self pairIn:grid left:[self tile:@"arrowshape.turn.up.right.fill" title:CLDL(@"Поделились") value:CLDVSCompact(_n.share) sub:CLDVSPct((double)_n.share, play) copy:[NSString stringWithFormat:@"%lld", MAX(0LL, _n.share)]]
               right:[self tile:@"bookmark.fill" title:CLDL(@"Сохранили") value:CLDVSCompact(_n.collect) sub:CLDVSPct((double)_n.collect, play) copy:[NSString stringWithFormat:@"%lld", MAX(0LL, _n.collect)]]];
        if (_n.repost > 0 || _n.download > 0)
            [self pairIn:grid left:[self tile:@"arrow.2.squarepath" title:CLDL(@"Репосты") value:CLDVSCompact(MAX(0LL, _n.repost)) sub:nil copy:[NSString stringWithFormat:@"%lld", MAX(0LL, _n.repost)]]
                   right:_n.download > 0 ? [self tile:@"arrow.down.to.line" title:CLDL(@"Скачивания") value:CLDVSCompact(_n.download) sub:nil copy:[NSString stringWithFormat:@"%lld", _n.download]]
                                         : [self tile:nil title:nil value:nil sub:nil copy:nil]];
        [self pin:grid in:card insets:UIEdgeInsetsMake(6, 4, 6, 4)];
        [_column addArrangedSubview:card];
    }

    // «Динамика»: the shared history
    if (_aid) {
        [self section:CLDL(@"Динамика")];
        UIView *card = [self card];
        UIStackView *seg = [UIStackView new];
        seg.distribution = UIStackViewDistributionFillEqually;
        seg.layer.borderWidth = 1;
        seg.layer.borderColor = t.textMuted.CGColor;
        seg.layer.cornerRadius = 20;
        seg.clipsToBounds = YES;
        NSMutableArray *segs = [NSMutableArray array];
        NSArray *names = @[CLDL(@"Просмотры"), CLDL(@"Лайки"), CLDL(@"Комментарии")];
        for (NSUInteger i = 0; i < names.count; i++) {
            UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
            b.tag = (NSInteger)i + 1;
            b.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
            b.titleLabel.adjustsFontSizeToFitWidth = YES;
            b.titleLabel.minimumScaleFactor = 0.7;
            b.contentEdgeInsets = UIEdgeInsetsMake(0, 6, 0, 6);
            [b setTitle:names[i] forState:UIControlStateNormal];
            [b addTarget:self action:@selector(segTap:) forControlEvents:UIControlEventTouchUpInside];
            if (i) {
                UIView *seam = [UIView new];
                seam.backgroundColor = t.textMuted;
                seam.translatesAutoresizingMaskIntoConstraints = NO;
                [b addSubview:seam];
                [NSLayoutConstraint activateConstraints:@[[seam.leadingAnchor constraintEqualToAnchor:b.leadingAnchor], [seam.topAnchor constraintEqualToAnchor:b.topAnchor],
                                                          [seam.bottomAnchor constraintEqualToAnchor:b.bottomAnchor], [seam.widthAnchor constraintEqualToConstant:1]]];
            }
            [seg addArrangedSubview:b];
            [segs addObject:b];
        }
        _segs = segs;
        [seg.heightAnchor constraintEqualToConstant:40].active = YES;
        _chart = [CLDVSChart new];
        [_chart.heightAnchor constraintEqualToConstant:170].active = YES;
        _chart.note = CLDL(@"Загрузка…");
        UIStackView *col = [[UIStackView alloc] initWithArrangedSubviews:@[seg, _chart]];
        col.axis = UILayoutConstraintAxisVertical;
        col.spacing = 10;
        [self pin:col in:card insets:UIEdgeInsetsMake(14, 14, 8, 14)];
        [_column addArrangedSubview:card];
        [self paintSegs:1];
        [self loadHistory];
    }

    // «Подробно»
    NSMutableArray<NSArray *> *rows = [NSMutableArray array];
    NSString *posted = [self postedText];
    if (posted) [rows addObject:@[@"clock.fill", CLDL(@"Опубликовано"), posted]];
    if (_region.length) [rows addObject:@[@"globe", CLDL(@"Регион"), _region]];
    if (_file.length) [rows addObject:@[_photo ? @"photo.on.rectangle" : @"film", CLDL(@"Файл"), _file]];
    if (_sound.length) [rows addObject:@[@"music.note", CLDL(@"Звук"), _sound]];
    if (_tags.count) [rows addObject:@[@"number", CLDL(@"Хештеги"), [_tags componentsJoinedByString:@" "]]];
    if (_ads) [rows addObject:@[@"megaphone.fill", CLDL(@"Реклама"), CLDL(@"да")]];
    if (_link.length) [rows addObject:@[@"link", CLDL(@"Ссылка"), _link]];
    if (_aid.length) [rows addObject:@[@"touchid", @"ID", _aid]];
    if (rows.count) {
        [self section:CLDL(@"Подробно")];
        UIStackView *list = [UIStackView new];
        list.axis = UILayoutConstraintAxisVertical;
        list.spacing = 2;   // the thin seams
        for (NSUInteger i = 0; i < rows.count; i++)
            [list addArrangedSubview:[self detail:rows[i][0] title:rows[i][1] value:rows[i][2] first:i == 0 last:i == rows.count - 1]];
        [_column addArrangedSubview:list];
    }

    _copied = [self label:14 weight:UIFontWeightMedium color:t.controlOnFg ?: UIColor.whiteColor];
    _copied.text = [NSString stringWithFormat:@"  %@  ", CLDL(@"Скопировано")];
    _copied.backgroundColor = t.controlOn ?: t.accentBright;
    _copied.layer.cornerRadius = 16;
    _copied.clipsToBounds = YES;
    _copied.textAlignment = NSTextAlignmentCenter;
    _copied.hidden = YES;
    _copied.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_copied];
    [NSLayoutConstraint activateConstraints:@[
        [_copied.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [_copied.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-16],
        [_copied.heightAnchor constraintEqualToConstant:32]]];
}

- (void)paintSegs:(NSInteger)chosen {
    CLDTheme *t = CLDTheme.shared;
    for (UIButton *b in _segs) {
        BOOL on = b.tag == chosen;
        [b setImage:on ? [UIImage cld_glyph:@"checkmark" box:16] : nil forState:UIControlStateNormal];
        b.tintColor = on ? t.accentPillFg : t.textPrimary;
        [b setTitleColor:on ? t.accentPillFg : t.textPrimary forState:UIControlStateNormal];
        b.backgroundColor = on ? t.accentPillBg : UIColor.clearColor;
        b.accessibilityTraits = on ? (UIAccessibilityTraitButton | UIAccessibilityTraitSelected) : UIAccessibilityTraitButton;
    }
}
- (void)segTap:(UIButton *)b {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    [self paintSegs:b.tag];
    _chart.column = b.tag;   // the same rows, another column: nothing is loaded again
}

- (void)loadHistory {
    NSString *aid = _aid;
    NSURL *u = [NSURL URLWithString:[NSString stringWithFormat:@"%@/%@", kVSBase, aid]];
    NSURLRequest *r = [NSURLRequest requestWithURL:u cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:15];
    __weak typeof(self) ws = self;
    [[NSURLSession.sharedSession dataTaskWithRequest:r completionHandler:^(NSData *data, NSURLResponse *resp, __unused NSError *err) {
        NSInteger code = [resp isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        NSArray *points = nil;
        if (code == 200 && data.length) {
            id j = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            id p = [j isKindOfClass:NSDictionary.class] ? j[@"points"] : nil;
            if ([p isKindOfClass:NSArray.class]) points = p;
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) s = ws;
            if (!s || ![s->_aid isEqualToString:aid]) return;   // closed, or another post by now
            [s showHistory:points failed:code != 200 && code != 404];
        });
    }] resume];
}
- (void)showHistory:(NSArray *)points failed:(BOOL)failed {
    NSMutableArray<NSArray<NSNumber *> *> *rows = [NSMutableArray array];
    for (id p in points ?: @[]) {
        if (![p isKindOfClass:NSArray.class] || [p count] < 6) continue;
        BOOL ok = YES;
        for (NSUInteger i = 0; i < 6; i++) if (![p[i] isKindOfClass:NSNumber.class]) ok = NO;
        if (ok) [rows addObject:[p subarrayWithRange:NSMakeRange(0, 6)]];
    }
    [rows sortUsingComparator:^NSComparisonResult(NSArray *a, NSArray *b) { return [a[0] compare:b[0]]; }];
    if (rows.count > 600) [rows removeObjectsInRange:NSMakeRange(0, rows.count - 600)];
    // this moment from the post's own numbers, when the series is empty or its last point is older than 10 minutes
    double now = NSDate.date.timeIntervalSince1970;
    if (_n.play > 0 && (!rows.count || now - [rows.lastObject[0] doubleValue] > 600))
        [rows addObject:@[@((long long)now), @(_n.play), @(MAX(0LL, _n.digg)), @(MAX(0LL, _n.comment)), @(MAX(0LL, _n.share)), @(MAX(0LL, _n.collect))]];
    _chart.rows = rows;
    _chart.note = rows.count >= 2 ? nil
                : failed ? CLDL(@"Историю не загрузить, проверь интернет")
                : CLDL(@"История появится, когда видео посмотрят пользователи SkyTok");
    CLDLog(@"vstats: history of %@ — %lu point(s)%@", _aid, (unsigned long)rows.count, failed ? @", the server did not answer" : @"");
}

- (NSString *)statsText {
    NSMutableArray *l = [NSMutableArray array];
    [l addObject:[NSString stringWithFormat:@"%@%@", CLDL(@"Статистика видео"), _handle.length ? [@" @" stringByAppendingString:_handle] : @""]];
    double play = (double)_n.play;
    if (_n.play >= 0) [l addObject:[NSString stringWithFormat:@"%@: %@", CLDL(@"Просмотры"), CLDVSWhole(_n.play)]];
    long long sum = MAX(0LL, _n.digg) + MAX(0LL, _n.comment) + MAX(0LL, _n.share) + MAX(0LL, _n.collect);
    [l addObject:[NSString stringWithFormat:@"%@: %@", CLDL(@"Вовлечённость"), CLDVSPct((double)sum, play)]];
    NSArray *pairs = @[@[CLDL(@"Лайки"), @(_n.digg)], @[CLDL(@"Комментарии"), @(_n.comment)], @[CLDL(@"Поделились"), @(_n.share)], @[CLDL(@"Сохранили"), @(_n.collect)]];
    for (NSArray *p in pairs) if ([p[1] longLongValue] >= 0)
        [l addObject:[NSString stringWithFormat:@"%@: %@ (%@)", p[0], CLDVSWhole([p[1] longLongValue]), CLDVSPct([p[1] doubleValue], play)]];
    if (_n.repost > 0) [l addObject:[NSString stringWithFormat:@"%@: %@", CLDL(@"Репосты"), CLDVSWhole(_n.repost)]];
    if (_n.download > 0) [l addObject:[NSString stringWithFormat:@"%@: %@", CLDL(@"Скачивания"), CLDVSWhole(_n.download)]];
    NSString *posted = [self postedText];
    if (posted) [l addObject:[NSString stringWithFormat:@"%@: %@", CLDL(@"Опубликовано"), posted]];
    if (_link.length) [l addObject:_link];
    return [l componentsJoinedByString:@"\n"];
}
- (void)shareTap:(UIButton *)b {
    UIActivityViewController *a = [[UIActivityViewController alloc] initWithActivityItems:@[[self statsText]] applicationActivities:nil];
    a.popoverPresentationController.sourceView = b;
    a.popoverPresentationController.sourceRect = b.bounds;
    [self presentViewController:a animated:YES completion:nil];
}
- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }
@end

// The date's tap (CLDVideoMeta.x): the page for this very post; NO when there is nothing to show (no ID: the date card then).
BOOL CLDVStatsOpen(UIViewController *host, id aweme, NSString *ago) {
    if (!host || !aweme || !CLDVSAid(aweme)) return NO;
    @try {
        CLDVStatsNote(aweme);
        CLDVideoStatsVC *vc = [[CLDVideoStatsVC alloc] initWithAweme:aweme ago:ago];
        vc.modalPresentationStyle = UIModalPresentationFullScreen;
        [host presentViewController:vc animated:YES completion:nil];
        CLDLog(@"vstats: the page of %@ opened", CLDVSAid(aweme));
        return YES;
    } @catch (NSException *e) {
        CLDLog(@"vstats: the page did not open — %@", e.reason);
        return NO;
    }
}
