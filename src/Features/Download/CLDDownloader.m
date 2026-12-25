// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDDownloader.h"
#import <AVFoundation/AVFoundation.h>
#import "CLDLoc.h"
#import "Claudetok.h"
#import "CLDLogger.h"
#import "CLDSettings.h"
#import "CLDDownloadHUD.h"
#import "CLDPickerHost.h"
#import "CLDSheet.h"
#import <Photos/Photos.h>
#import <objc/runtime.h>

@interface CLDDownloader () <NSURLSessionDownloadDelegate>
@property (nonatomic, strong) NSURLSession *session;
@property (nonatomic, strong) CLDDownloadHUD *hud;
@property (nonatomic, assign) long long expectedBytes;   // fallback when server omits length
@property (nonatomic, assign) BOOL busy;
@property (nonatomic, copy)   NSString *audioFileName;   // non-nil = this download is the sound
@property (nonatomic, strong) NSMutableArray<NSString *> *audioNext;   // 24.12: where else the sound is, the video itself last
@property (nonatomic, strong) NSMutableArray<NSString *> *videoFallbacks;   // 2.1.1: next URLs if a file has no sound or does not open
@property (nonatomic, assign) NSInteger videoTries;                         // files of this video that have come so far
@property (nonatomic, strong) NSURL *mutePicture, *soundFile;               // 24.12: a picture without sound, a sound whose picture does not open
@property (nonatomic, copy)   NSString *markedURL;                          // TikTok's file with its watermark: the last one asked for
@property (nonatomic, strong) NSArray<NSString *> *soundStreams;   // 2.1.126: the post's own sound, to put under a silent picture
@end

// UIImageWriteToSavedPhotosAlbum with its answer.
@interface CLDImageSaver : NSObject
@property (nonatomic, copy) void (^done)(BOOL saved);
+ (void)save:(UIImage *)img done:(void (^)(BOOL saved))done;
@end
@implementation CLDImageSaver
static NSMutableSet *gSavers;
+ (void)save:(UIImage *)img done:(void (^)(BOOL saved))done {
    CLDImageSaver *s = [CLDImageSaver new];
    s.done = done;
    if (!gSavers) gSavers = [NSMutableSet set];
    [gSavers addObject:s];
    UIImageWriteToSavedPhotosAlbum(img, s, @selector(image:didFinishSavingWithError:contextInfo:), NULL);
}
- (void)image:(UIImage *)image didFinishSavingWithError:(NSError *)error contextInfo:(void *)ctx {
    if (error) CLDLog(@"photos: plain save failed too (%@)", error.localizedDescription);
    void (^d)(BOOL) = self.done;
    [gSavers removeObject:self];
    if (d) d(error == nil);
}
@end

// What a quality is coded with, as TikTok's model says it (-[AWEVideoModel isVideoH266] compares the same number with 2):
// 0 H.264, 1 ByteVC1 (H.265), 2 ByteVC2 (H.266), which no iPhone opens.
static NSInteger CLDCodec(id m) {
    @try { return [m respondsToSelector:NSSelectorFromString(@"isBytevc1")] ? [[m valueForKey:@"isBytevc1"] integerValue] : 0; } @catch (__unused NSException *e) { return 0; }
}

@implementation CLDDownloader

+ (instancetype)shared {
    static CLDDownloader *s; static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [CLDDownloader new]; });
    return s;
}

#pragma mark - URL resolution

+ (NSString *)noWatermarkURLForAweme:(AWEAwemeModel *)aweme {
    @try {
        AWEVideoModel *v = aweme.video;
        if (!v) return nil;
        // 0.84 (owner: «все видео / фото в рекомендациях — в наилучшем качестве»): the best of the
        // qualities TikTok streams (AWEVideoBSModel: bitrate + playAddr) — usually above the
        // «download» file. The highest bitrate wins; the old chain stays the fallback.
        @try {
            NSArray *models = [(id)v valueForKey:@"bitrateModels"];
            id best = nil; double bestRate = -1;
            for (id m in [models isKindOfClass:NSArray.class] ? models : @[]) {
                if (CLDCodec(m) == 2) continue;
                double rate = [[m valueForKey:@"bitrate"] doubleValue];
                id addr = [m valueForKey:@"playAddr"];
                NSArray *list = [addr valueForKey:@"URLList"];
                if (![list isKindOfClass:NSArray.class] || !list.count) continue;
                if (rate > bestRate) { bestRate = rate; best = list; }
            }
            for (id u in (NSArray *)best) if ([u isKindOfClass:NSString.class] && [u hasPrefix:@"http"]) {
                CLDLog(@"download: best quality %.0f kbps", bestRate / 1000);
                return u;
            }
        } @catch (__unused NSException *e) {}
        NSArray<AWEURLModel *> *candidates = @[ v.downloadNoWatermarkURL ?: (id)NSNull.null,
                                                v.h264URL                ?: (id)NSNull.null,
                                                v.playURL                ?: (id)NSNull.null ];
        for (AWEURLModel *m in candidates) {
            if ([m isKindOfClass:NSNull.class]) continue;
            for (NSString *u in m.URLList) {
                if ([u hasPrefix:@"http"]) return u;
            }
        }
    } @catch (NSException *e) { CLDLog(@"resolve url failed: %@", e.reason); }
    return nil;
}

+ (long long)expectedSizeForAweme:(AWEAwemeModel *)aweme {
    @try { return aweme.video.downloadNoWatermarkURL.remoteFileSize ?: aweme.video.playURL.remoteFileSize; }
    @catch (__unused NSException *e) { return 0; }
}

#pragma mark - Download

// Every clean URL of the post, best first: the stream qualities by bitrate, then TikTok's download / h264 / play
// files. 2.1.1 (owner: «видео иногда скачивается без аудиодорожки»): some stream qualities are picture-only —
// the download that turns out to have no sound is replaced by the next URL.
// 2.1.19 (owner: «можно выбрать битрейт, фпс, разрешение»): the stream qualities are ranked by the choices in the menu
// (download.res: 0 max · 1 1080p · 2 720p · 3 540p; download.fps: 0 as is · 1 60 if there · 2 30; download.bitrate:
// 0 max · 1 middle · 2 economy). A quality above the chosen height goes to the end, never away: a post that has only
// a bigger one still downloads. The height comes from TikTok's gear name («normal_1080_0», «adapt_540_1»).
static NSInteger CLDGearHeight(NSString *gear) {
    if (![gear isKindOfClass:NSString.class]) return 0;
    NSInteger best = 0;
    for (NSString *part in [gear componentsSeparatedByCharactersInSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet]) {
        NSInteger v = part.integerValue;
        if (v >= 240 && v <= 4320) best = MAX(best, v);
    }
    return best;
}
// 18.12 (owner, Saved 330677: «галерея часто не принимает видео»; device reports: PHPhotosErrorDomain 3302 ×500, «incompatible»,
// the re-making «Операция остановлена»): TikTok's ByteVC1 qualities are files Photos refuses and AVFoundation cannot re-make.
// The H.264 qualities go first now; a ByteVC1 one is taken only when the post has nothing else.
// 24.12 (Saved 338082, 338086: «видео не скачиваются, галерея их не принимает», «только звук»): ByteVC2 stood among them as if it
// were ByteVC1. Its file has a sound and a picture the phone cannot open: Photos refused it, and «Файлы» played the sound
// alone. It is left out; every other file is looked at before it is saved (-videoArrived:).
+ (NSArray<NSString *> *)videoURLCandidatesForAweme:(AWEAwemeModel *)aweme {
    NSMutableOrderedSet<NSString *> *out = [NSMutableOrderedSet orderedSet];
    NSInteger res = [CLDSettings.shared integerForKey:@"download.res"], fpsPick = [CLDSettings.shared integerForKey:@"download.fps"];
    NSInteger rate = [CLDSettings.shared integerForKey:@"download.bitrate"];
    NSInteger cap = res == 1 ? 1080 : res == 2 ? 720 : res == 3 ? 540 : 0;
    @try {
        AWEVideoModel *v = aweme.video;
        NSMutableArray<NSDictionary *> *rated = [NSMutableArray array];
        @try {
            NSArray *models = [v respondsToSelector:NSSelectorFromString(@"bitrateModels")] ? [(id)v valueForKey:@"bitrateModels"] : nil;
            for (id m in [models isKindOfClass:NSArray.class] ? models : @[]) {
                NSArray *list = [[m valueForKey:@"playAddr"] valueForKey:@"URLList"];
                if (![list isKindOfClass:NSArray.class] || CLDCodec(m) == 2) continue;
                NSString *gear = [m respondsToSelector:NSSelectorFromString(@"gearName")] ? [m valueForKey:@"gearName"] : nil;
                NSInteger fps = [m respondsToSelector:NSSelectorFromString(@"fps")] ? [[m valueForKey:@"fps"] integerValue] : 0;
                for (id u in list) if ([u isKindOfClass:NSString.class] && [u hasPrefix:@"http"]) {
                    [rated addObject:@{ @"r": @([[m valueForKey:@"bitrate"] doubleValue]), @"u": u, @"h": @(CLDGearHeight(gear)), @"f": @(fps), @"b": @(CLDCodec(m) == 1) }];
                    break;
                }
            }
        } @catch (__unused NSException *e) {}
        // the middle bitrate: the one closest to the median of the qualities that pass the height
        NSMutableArray<NSNumber *> *rates = [NSMutableArray array];
        for (NSDictionary *q in rated) if (!cap || ![q[@"h"] integerValue] || [q[@"h"] integerValue] <= cap) [rates addObject:q[@"r"]];
        [rates sortUsingSelector:@selector(compare:)];
        double median = rates.count ? rates[rates.count / 2].doubleValue : 0;
        [rated sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
            BOOL ba = [a[@"b"] boolValue], bb = [b[@"b"] boolValue];
            if (ba != bb) return ba ? NSOrderedDescending : NSOrderedAscending;   // a file Photos takes first
            NSInteger ha = [a[@"h"] integerValue], hb = [b[@"h"] integerValue];
            BOOL fitA = !cap || !ha || ha <= cap, fitB = !cap || !hb || hb <= cap;
            if (fitA != fitB) return fitA ? NSOrderedAscending : NSOrderedDescending;
            if (fpsPick) {
                NSInteger fa = [a[@"f"] integerValue], fb = [b[@"f"] integerValue];
                BOOL okA = fpsPick == 1 ? fa >= 50 : (fa > 0 && fa <= 31), okB = fpsPick == 1 ? fb >= 50 : (fb > 0 && fb <= 31);
                if (okA != okB) return okA ? NSOrderedAscending : NSOrderedDescending;
            }
            if (cap && ha != hb && fitA && fitB) return ha > hb ? NSOrderedAscending : NSOrderedDescending;   // the largest that fits
            double ra = [a[@"r"] doubleValue], rb = [b[@"r"] doubleValue];
            if (rate == 2) return [@(ra) compare:@(rb)];
            if (rate == 1) return [@(fabs(ra - median)) compare:@(fabs(rb - median))];
            return [@(rb) compare:@(ra)];
        }];
        for (NSDictionary *r in rated) if (![r[@"b"] boolValue]) [out addObject:r[@"u"]];
        if (rated.count) {
            NSDictionary *f = rated.firstObject;
            CLDLog(@"download: picked %ldp %ld fps %.0f kbps %@ (res %ld fps %ld rate %ld)", (long)[f[@"h"] integerValue], (long)[f[@"f"] integerValue],
                   [f[@"r"] doubleValue] / 1000, [f[@"b"] boolValue] ? @"bvc1" : @"h264", (long)res, (long)fpsPick, (long)rate);
        }
        // TikTok's own files next (h264 first: it is H.264 by name), then the ByteVC1 qualities as the last resort
        for (AWEURLModel *m in @[ v.h264URL ?: (id)NSNull.null, v.downloadNoWatermarkURL ?: (id)NSNull.null, v.playURL ?: (id)NSNull.null ]) {
            if ([m isKindOfClass:NSNull.class]) continue;
            for (NSString *u in m.URLList) if ([u hasPrefix:@"http"]) { [out addObject:u]; break; }
        }
        for (NSDictionary *r in rated) if ([r[@"b"] boolValue]) [out addObject:r[@"u"]];
    } @catch (NSException *e) { CLDLog(@"resolve urls failed: %@", e.reason); }
    return out.array;
}

// 2.1.135 (owner 10.12, Saved 320333: «меню скачивания как у эталона, и сам принцип скачивания у него возьми»): the reference
// offers only the sizes the post really has. Each stream quality's height is the shorter side of its picture (its own
// width/height, its address's, or the number in TikTok's gear name «normal_1080_0»); one per height, its highest bitrate.
static NSInteger CLDNum(id o, NSString *k) {
    @try { return [o respondsToSelector:NSSelectorFromString(k)] ? [[o valueForKey:k] integerValue] : 0; } @catch (__unused NSException *e) { return 0; }
}
+ (NSArray<NSDictionary *> *)videoQualitiesForAweme:(AWEAwemeModel *)aweme {
    NSMutableDictionary<NSNumber *, NSDictionary *> *byH = [NSMutableDictionary dictionary];
    @try {
        AWEVideoModel *v = aweme.video;
        NSArray *models = [v respondsToSelector:NSSelectorFromString(@"bitrateModels")] ? [(id)v valueForKey:@"bitrateModels"] : nil;
        NSUInteger n = 0;
        for (id m in [models isKindOfClass:NSArray.class] ? models : @[]) {
            if (n++ >= 64) break;
            if (CLDCodec(m) == 2) continue;
            id addr = [m respondsToSelector:NSSelectorFromString(@"playAddr")] ? [m valueForKey:@"playAddr"] : nil;
            NSArray *list = [addr respondsToSelector:NSSelectorFromString(@"URLList")] ? [addr valueForKey:@"URLList"] : nil;
            NSString *u = nil;
            for (id x in [list isKindOfClass:NSArray.class] ? list : @[]) if ([x isKindOfClass:NSString.class] && [x hasPrefix:@"https://"]) { u = x; break; }
            if (!u) continue;
            NSInteger h = CLDNum(m, @"height"), w = CLDNum(m, @"width");
            if (h <= 0) { h = CLDNum(addr, @"height"); w = CLDNum(addr, @"width"); }
            if (h > 0 && w > 0 && w < h) h = w;
            if (h <= 0) h = CLDGearHeight([m respondsToSelector:NSSelectorFromString(@"gearName")] ? [m valueForKey:@"gearName"] : nil);
            double r = [m respondsToSelector:NSSelectorFromString(@"bitrate")] ? [[m valueForKey:@"bitrate"] doubleValue] : 0;
            NSDictionary *have = byH[@(h)];
            BOOL bvc = CLDCodec(m) == 1, haveBvc = [have[@"b"] boolValue];
            // 18.12: per size an H.264 file wins over a ByteVC1 one whatever their bitrates (Photos refuses ByteVC1)
            if (!have || (haveBvc && !bvc) || (haveBvc == bvc && r > [have[@"r"] doubleValue])) byH[@(h)] = @{ @"h": @(h), @"r": @(r), @"u": u, @"b": @(bvc) };
        }
    } @catch (NSException *e) { CLDLog(@"download: qualities failed %@", e.reason); }
    NSArray *out = [byH.allValues sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        NSInteger ha = [a[@"h"] integerValue], hb = [b[@"h"] integerValue];
        if (ha != hb) return ha > hb ? NSOrderedAscending : NSOrderedDescending;
        return [b[@"r"] compare:a[@"r"]];
    }];
    // a size TikTok does not name stands only when it is the only one
    if (out.count > 1) out = [out filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"h > 0"]];
    return out;
}
- (void)downloadVideoFromAweme:(AWEAwemeModel *)aweme { [self downloadVideoFromAweme:aweme preferring:nil]; }
- (void)downloadVideoFromAweme:(AWEAwemeModel *)aweme preferring:(NSString *)prefer {
    if (self.busy) { return; }
    NSMutableArray<NSString *> *all = [[CLDDownloader videoURLCandidatesForAweme:aweme] mutableCopy];
    if (prefer.length) { [all removeObject:prefer]; [all insertObject:prefer atIndex:0]; }
    NSString *urlStr = all.firstObject ?: [CLDDownloader noWatermarkURLForAweme:aweme];
    if (!urlStr) { [[CLDDownloadHUD showInKeyWindow] failWithTitle:CLDL(@"Нет ссылки на видео")]; return; }
    if (all.count) [all removeObjectAtIndex:0];
    // 2.1.126 (owner 10.12 and the chat: «видео скачиваются без звука»): the next three were often three more picture-only
    // stream qualities, and TikTok's own files (download / h264 / play, which carry the sound) never came. Two qualities,
    // then TikTok's files, are tried; a file still silent gets the post's sound stream put under it.
    NSMutableOrderedSet<NSString *> *next = [NSMutableOrderedSet orderedSet];
    for (NSString *u in all) { if (next.count >= 2) break; [next addObject:u]; }
    @try {
        AWEVideoModel *v = aweme.video;
        for (AWEURLModel *m in @[ v.downloadNoWatermarkURL ?: (id)NSNull.null, v.h264URL ?: (id)NSNull.null, v.playURL ?: (id)NSNull.null ]) {
            if ([m isKindOfClass:NSNull.class]) continue;
            for (NSString *u in m.URLList) if ([u hasPrefix:@"http"] && ![u isEqualToString:urlStr]) { [next addObject:u]; break; }
        }
    } @catch (__unused NSException *e) {}
    // 24.12: then everything else the post has, and TikTok's own file with the watermark when nothing else opens
    for (NSString *u in all) [next addObject:u];
    self.markedURL = nil;
    @try {
        for (NSString *u in aweme.video.downloadURL.URLList)
            if ([u isKindOfClass:NSString.class] && [u hasPrefix:@"http"] && ![u isEqualToString:urlStr] && ![next containsObject:u]) { self.markedURL = u; [next addObject:u]; break; }
    } @catch (__unused NSException *e) {}
    self.videoFallbacks = [next.array mutableCopy];
    self.videoTries = 0;
    self.audioNext = nil;
    self.soundStreams = [CLDDownloader soundStreamsForAweme:aweme];
    self.audioFileName = nil;
    [self startURL:urlStr expected:[CLDDownloader expectedSizeForAweme:aweme] title:CLDL(@"Видео") subtitle:CLDL(@"без водяного знака")];
}

- (void)downloadAudioFromAweme:(AWEAwemeModel *)aweme {
    if (self.busy) { return; }
    // 24.12 (the chat 23.12: «просто не получается скачать аудио»): only the first address of the sound's own file was tried. A
    // sound without a file (muted in a country, taken down, a photo post's) has none, and an old address answers 403. Now every
    // address is tried, then the post's own sound streams, and in the end the sound is taken out of the video.
    NSString *name = nil;
    long long size = 0;
    NSMutableOrderedSet<NSString *> *all = [NSMutableOrderedSet orderedSet];
    @try {
        AWEMusicModel *m = aweme.music;
        for (NSString *u in m.playURL.URLList) if ([u isKindOfClass:NSString.class] && [u hasPrefix:@"http"]) [all addObject:u];
        name = m.musicName;
        size = m.playURL.remoteFileSize;
    } @catch (NSException *e) { CLDLog(@"resolve audio failed: %@", e.reason); }
    if (all.count > 3) [all removeObjectsInRange:NSMakeRange(3, all.count - 3)];
    for (NSString *u in [CLDDownloader soundStreamsForAweme:aweme]) [all addObject:u];
    @try {
        AWEVideoModel *v = aweme.video;
        for (AWEURLModel *m in @[ v.h264URL ?: (id)NSNull.null, v.playURL ?: (id)NSNull.null, v.downloadNoWatermarkURL ?: (id)NSNull.null ]) {
            if ([m isKindOfClass:NSNull.class]) continue;
            for (NSString *u in m.URLList) if ([u isKindOfClass:NSString.class] && [u hasPrefix:@"http"]) { [all addObject:u]; break; }
        }
    } @catch (__unused NSException *e) {}
    NSString *urlStr = all.firstObject;
    if (!urlStr) { [[CLDDownloadHUD showInKeyWindow] failWithTitle:CLDL(@"Нет ссылки на звук")]; return; }
    self.audioNext = [all.array mutableCopy];
    [self.audioNext removeObjectAtIndex:0];

    NSString *ext = [NSURL URLWithString:urlStr].pathExtension.lowercaseString;
    if (![@[@"mp3", @"m4a", @"aac", @"wav"] containsObject:ext]) ext = @"m4a";
    NSCharacterSet *bad = [NSCharacterSet characterSetWithCharactersInString:@"/\\:?%*|\"<>\n\r"];
    NSString *base = [[(name.length ? name : @"TikTok sound") componentsSeparatedByCharactersInSet:bad] componentsJoinedByString:@" "];
    if (base.length > 60) base = [base substringToIndex:60];
    self.audioFileName = [NSString stringWithFormat:@"%@.%@", base, ext];
    [self startURL:urlStr expected:size title:CLDL(@"Аудио") subtitle:name.length ? name : CLDL(@"звук из видео")];
}

- (void)startURL:(NSString *)urlStr expected:(long long)expected title:(NSString *)title subtitle:(NSString *)subtitle {
    NSURL *url = [NSURL URLWithString:urlStr];
    if (!url) { [[CLDDownloadHUD showInKeyWindow] failWithTitle:CLDL(@"Некорректная ссылка")]; return; }

    self.busy = YES;
    self.expectedBytes = expected;
    self.hud = [CLDDownloadHUD showInKeyWindow];
    [self.hud setTitle:title subtitle:subtitle];

    if (!self.session) {
        NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration defaultSessionConfiguration];
        cfg.HTTPAdditionalHeaders = @{ @"User-Agent": @"com.ss.iphone.ugc.Ame/TikTok",
                                       @"Referer": @"https://www.tiktok.com/" };
        self.session = [NSURLSession sessionWithConfiguration:cfg delegate:self delegateQueue:nil];
    }
    [[self.session downloadTaskWithURL:url] resume];
    CLDLog(@"download started: %@", url.host);
}

- (void)finishBusy {
    self.busy = NO; self.hud = nil; self.videoFallbacks = nil; self.soundStreams = nil; self.audioNext = nil; self.markedURL = nil;
    for (NSURL *f in @[self.mutePicture ?: (id)NSNull.null, self.soundFile ?: (id)NSNull.null])
        if ([f isKindOfClass:NSURL.class]) [NSFileManager.defaultManager removeItemAtURL:f error:nil];
    self.mutePicture = self.soundFile = nil;
}

// The next file of the video; NO = none left. With a picture in hand and only its sound missing, five files are enough.
- (BOOL)nextVideo:(NSString *)why {
    while (!self.audioFileName && self.videoFallbacks.count && !(self.mutePicture && self.videoTries >= 5)) {
        NSString *s = self.videoFallbacks.firstObject;
        [self.videoFallbacks removeObjectAtIndex:0];
        NSURL *u = [NSURL URLWithString:s];
        if (!u || (self.mutePicture && [s isEqualToString:self.markedURL])) continue;
        CLDLog(@"download: %@, trying %@ (%lu left)", why, u.host, (unsigned long)self.videoFallbacks.count);
        if ([s isEqualToString:self.markedURL])
            dispatch_async(dispatch_get_main_queue(), ^{ [self.hud setTitle:CLDL(@"Видео") subtitle:CLDL(@"с водяным знаком: другого файла нет")]; });
        [[self.session downloadTaskWithURL:u] resume];
        return YES;
    }
    return NO;
}

// The next place the sound may be in; NO = none left.
- (BOOL)nextAudio:(NSString *)why {
    while (self.audioFileName && self.audioNext.count) {
        NSURL *u = [NSURL URLWithString:self.audioNext.firstObject];
        [self.audioNext removeObjectAtIndex:0];
        if (!u) continue;
        CLDLog(@"audio: %@, trying %@ (%lu left)", why, u.host, (unsigned long)self.audioNext.count);
        [[self.session downloadTaskWithURL:u] resume];
        return YES;
    }
    return NO;
}
// The file as it came: a sound goes to the share sheet under the name of what it really is, a video gives its sound away.
- (void)audioArrived:(NSURL *)file {
    NSFileHandle *h = [NSFileHandle fileHandleForReadingAtPath:file.path];
    NSData *head = [h readDataOfLength:12];
    [h closeFile];
    const uint8_t *b = head.length >= 12 ? head.bytes : NULL;
    NSString *ext = file.pathExtension;
    if (b && !memcmp(b + 4, "ftyp", 4)) ext = @"m4a";
    else if (b && (!memcmp(b, "ID3", 3) || (b[0] == 0xFF && (b[1] & 0xE6) == 0xE2))) ext = @"mp3";
    else if (b && b[0] == 0xFF && (b[1] & 0xF6) == 0xF0) ext = @"aac";
    NSURL *named = [[file URLByDeletingPathExtension] URLByAppendingPathExtension:ext];
    if (![named isEqual:file]) {
        [NSFileManager.defaultManager removeItemAtURL:named error:nil];
        if (![NSFileManager.defaultManager moveItemAtURL:file toURL:named error:nil]) named = file;
    }
    AVURLAsset *a = [AVURLAsset URLAssetWithURL:named options:nil];
    if (![a tracksWithMediaType:AVMediaTypeAudio].count) {
        [NSFileManager.defaultManager removeItemAtURL:named error:nil];
        if ([self nextAudio:@"no sound in the file"]) return;
        dispatch_async(dispatch_get_main_queue(), ^{ [self.hud failWithTitle:CLDL(@"В этой публикации нет звука")]; [self finishBusy]; });
        return;
    }
    if (![a tracksWithMediaType:AVMediaTypeVideo].count) { [self shareAudioFile:named]; return; }
    NSURL *out = [NSURL fileURLWithPath:[[named.path stringByDeletingPathExtension] stringByAppendingString:@" .m4a"]];
    [NSFileManager.defaultManager removeItemAtURL:out error:nil];
    AVAssetExportSession *ex = [[AVAssetExportSession alloc] initWithAsset:a presetName:AVAssetExportPresetAppleM4A];
    ex.outputURL = out;
    ex.outputFileType = AVFileTypeAppleM4A;
    ex.timeRange = CMTimeRangeMake(kCMTimeZero, a.duration);
    if (!ex) { dispatch_async(dispatch_get_main_queue(), ^{ [self.hud failWithTitle:CLDL(@"Ошибка файла")]; [self finishBusy]; }); return; }
    [ex exportAsynchronouslyWithCompletionHandler:^{
        BOOL ok = ex.status == AVAssetExportSessionStatusCompleted;
        CLDLog(@"audio: taken out of the video (%@)", ok ? @"done" : ex.error.localizedDescription);
        [NSFileManager.defaultManager removeItemAtURL:named error:nil];
        if (!ok) { dispatch_async(dispatch_get_main_queue(), ^{ [self.hud failWithTitle:CLDL(@"Ошибка файла")]; [self finishBusy]; }); return; }
        [NSFileManager.defaultManager moveItemAtURL:out toURL:named error:nil];   // its own name again
        [self shareAudioFile:[NSFileManager.defaultManager fileExistsAtPath:named.path] ? named : out];
    }];
}

// 2.1.126: the post's separate sound streams (TikTok 48 sends some posts' picture and sound apart), best bitrate first, then
// the post's music file
+ (NSArray<NSString *> *)soundStreamsForAweme:(AWEAwemeModel *)aweme {
    NSMutableArray<NSDictionary *> *rated = [NSMutableArray array];
    @try {
        id v = aweme.video;
        NSArray *models = [v respondsToSelector:NSSelectorFromString(@"audioBitrateModels")] ? [v valueForKey:@"audioBitrateModels"] : nil;
        for (id m in [models isKindOfClass:NSArray.class] ? models : @[]) {
            id meta = [m respondsToSelector:NSSelectorFromString(@"audioMeta")] ? [m valueForKey:@"audioMeta"] : nil;
            NSDictionary *map = [meta respondsToSelector:NSSelectorFromString(@"urlMap")] ? [meta valueForKey:@"urlMap"] : nil;
            double rate = [meta respondsToSelector:NSSelectorFromString(@"bitrate")] ? [[meta valueForKey:@"bitrate"] doubleValue] : 0;
            if (![map isKindOfClass:NSDictionary.class]) continue;
            for (NSString *k in @[@"main_url", @"mainUrl", @"backup_url", @"backupUrl", @"fallback_url"]) {
                id u = map[k];
                if ([u isKindOfClass:NSString.class] && [u hasPrefix:@"http"]) { [rated addObject:@{ @"r": @(rate), @"u": u }]; break; }
            }
            if (!rated.count || ![rated.lastObject[@"r"] isEqual:@(rate)])
                for (id u in map.allValues) if ([u isKindOfClass:NSString.class] && [u hasPrefix:@"http"]) { [rated addObject:@{ @"r": @(rate), @"u": u }]; break; }
        }
    } @catch (__unused NSException *e) {}
    [rated sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) { return [b[@"r"] compare:a[@"r"]]; }];
    NSMutableOrderedSet<NSString *> *out = [NSMutableOrderedSet orderedSet];
    for (NSDictionary *r in rated) [out addObject:r[@"u"]];
    // 18.12 (owner, Saved 326846: «звук иногда добавляется не тот вообще, или они накладываются»): the post's music was put
    // under a silent picture whatever it was — a song plays from its start, not from the part the video used, and over the
    // author's voice it is another sound altogether. Only the author's own original sound (taken from this very video) is.
    @try {
        AWEMusicModel *m = aweme.music;
        BOOL own = NO;
        for (NSString *k in @[@"isOriginalSound", @"isOriginal"])
            if ([m respondsToSelector:NSSelectorFromString(k)] && [[(id)m valueForKey:k] boolValue]) { own = YES; break; }
        if (own) {
            for (NSString *u in m.playURL.URLList) if ([u hasPrefix:@"http"]) { [out addObject:u]; break; }
        } else if (m) CLDLog(@"download: the post's music is a song, not this video's sound — not put under the picture");
    } @catch (__unused NSException *e) {}
    return out.array;
}

// 24.12: does this phone open the picture of a downloaded file. ByteVC1 is H.265 under two names of its own: with the usual
// name (hvc1) and the decoder's settings where iOS looks for them (hvcC) it is an ordinary file, so the four letters are
// put right in place; nothing is re-coded.
static BOOL CLDPictureOpens(NSURL *file, NSString **tag) {
    AVAssetTrack *t = [[AVURLAsset URLAssetWithURL:file options:nil] tracksWithMediaType:AVMediaTypeVideo].firstObject;
    CMFormatDescriptionRef d = (__bridge CMFormatDescriptionRef)t.formatDescriptions.firstObject;
    uint32_t c = d ? CMFormatDescriptionGetMediaSubType(d) : 0;
    if (tag) *tag = c ? [NSString stringWithFormat:@"%c%c%c%c", (char)(c >> 24), (char)(c >> 16), (char)(c >> 8), (char)c] : @"none";
    return t && t.isPlayable && t.isDecodable;
}
static BOOL CLDNameHEVC(NSURL *file) {
    NSData *d = [NSData dataWithContentsOfURL:file options:NSDataReadingMappedIfSafe error:nil];
    const uint8_t *b = d.bytes;
    unsigned long long at = 0;
    static const char *way[] = {"moov", "trak", "mdia", "minf", "stbl", "stsd"};
    // the boxes on the way to the picture's entry; trak: the one whose entry carries H.265 settings
    __block unsigned long long found = 0;
    __block __weak void (^weak)(unsigned long long, unsigned long long, int);
    void (^walk)(unsigned long long, unsigned long long, int) = ^(unsigned long long from, unsigned long long to, int k) {
        while (!found && from + 8 <= to) {
            unsigned long long size = CFSwapInt32BigToHost(*(const uint32_t *)(b + from)), head = 8;
            if (size == 1 && from + 16 <= to) { size = CFSwapInt64BigToHost(*(const uint64_t *)(b + from + 8)); head = 16; }
            if (size == 0) size = to - from;
            if (size < head || size > to - from) return;
            if (!memcmp(b + from + 4, way[k], 4)) {
                if (k < 5) weak(from + head, from + size, k + 1);
                else if (size > head + 16 + 86) {
                    unsigned long long e = from + head + 8;   // version, count, then the first entry
                    BOOL own = !memcmp(b + e + 4, "hev1", 4) || !memcmp(b + e + 4, "bvc1", 4);
                    if (own && memmem(b + e, (size_t)(from + size - e), "hvcC", 4)) found = e + 4;
                }
            }
            from += size;
        }
    };
    weak = walk;
    if (d.length > 16) walk(at, d.length, 0);
    if (!found) return NO;
    NSFileHandle *h = [NSFileHandle fileHandleForUpdatingURL:file error:nil];
    @try { [h seekToFileOffset:found]; [h writeData:[NSData dataWithBytes:"hvc1" length:4]]; [h closeFile]; } @catch (__unused NSException *e) { return NO; }
    return h != nil;
}
// A file of the video as it came: picture and sound go to Photos; one that lacks either is kept, and the next file is asked for.
- (void)videoArrived:(NSURL *)file {
    self.videoTries++;
    NSString *tag = nil;
    BOOL opens = CLDPictureOpens(file, &tag);
    if (!opens && CLDNameHEVC(file)) { opens = CLDPictureOpens(file, NULL); CLDLog(@"download: %@ named hvc1 (%@)", tag, opens ? @"opens" : @"still does not open"); }
    BOOL sound = [[AVURLAsset URLAssetWithURL:file options:nil] tracksWithMediaType:AVMediaTypeAudio].count > 0;
    if (opens && sound) { [self saveVideoToPhotos:file]; return; }
    if (opens && !self.mutePicture) self.mutePicture = file;
    else if (!opens && sound && !self.soundFile) self.soundFile = file;
    else [NSFileManager.defaultManager removeItemAtURL:file error:nil];
    if ([self nextVideo:opens ? @"the file has no sound" : [NSString stringWithFormat:@"the picture does not open (%@)", tag]]) return;
    [self settleVideo:nil];
}
// No file is left: the silent picture gets the post's sound, or the sound of the file whose picture did not open.
- (void)settleVideo:(NSString *)why {
    NSURL *pic = self.mutePicture, *snd = self.soundFile;
    if (!pic) {
        CLDLog(@"photos: no file of this video opens on the phone (%ld came%@)", (long)self.videoTries, why.length ? [@"; " stringByAppendingString:why] : @"");
        BOOL came = self.videoTries > 0;
        dispatch_async(dispatch_get_main_queue(), ^{
            [self.hud failWithTitle:came ? CLDL(@"Устройство не открывает файлы этого видео") : why ?: CLDL(@"Ошибка загрузки")];
            [self finishBusy];
        });
        return;
    }
    self.mutePicture = nil;
    if (self.soundStreams.count) {
        CLDLog(@"download: no quality had sound — adding the post's sound stream");
        [self mixSoundInto:pic then:^(NSURL *result) { [self saveVideoToPhotos:result]; }];
    } else if (snd) {
        self.soundFile = nil;
        CLDLog(@"download: the sound of the file that does not open goes under the silent picture");
        [self putSound:snd under:pic then:^(NSURL *result) { [self saveVideoToPhotos:result]; }];
    } else [self saveVideoToPhotos:pic];
}

// 2.1.126: a silent picture and the post's sound in one file (no re-encoding)
- (void)mixSoundInto:(NSURL *)picture then:(void (^)(NSURL *result))done {
    NSArray<NSString *> *streams = self.soundStreams;
    if (!streams.count) { done(picture); return; }
    NSURL *u = [NSURL URLWithString:streams.firstObject];
    NSURLSessionDownloadTask *t = [NSURLSession.sharedSession downloadTaskWithURL:u completionHandler:^(NSURL *loc, NSURLResponse *resp, NSError *err) {
        NSInteger code = [resp isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        if (err || !loc || code >= 400) { CLDLog(@"download: sound stream failed (%ld %@)", (long)code, err.localizedDescription ?: @""); done(picture); return; }
        NSURL *snd = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"skytok_snd_%.0f.m4a", NSDate.date.timeIntervalSince1970 * 1000]]];
        [NSFileManager.defaultManager removeItemAtURL:snd error:nil];
        if (![NSFileManager.defaultManager moveItemAtURL:loc toURL:snd error:nil]) { done(picture); return; }
        [self putSound:snd under:picture then:done];
    }];
    [t resume];
}
- (void)putSound:(NSURL *)snd under:(NSURL *)picture then:(void (^)(NSURL *result))done {
    AVURLAsset *va = [AVURLAsset URLAssetWithURL:picture options:nil], *aa = [AVURLAsset URLAssetWithURL:snd options:nil];
    AVAssetTrack *vt = [va tracksWithMediaType:AVMediaTypeVideo].firstObject, *at = [aa tracksWithMediaType:AVMediaTypeAudio].firstObject;
    if (!vt || !at) { CLDLog(@"download: sound stream has no track (%d/%d)", vt != nil, at != nil); [NSFileManager.defaultManager removeItemAtURL:snd error:nil]; done(picture); return; }
    AVMutableComposition *mix = [AVMutableComposition composition];
    CMTimeRange span = CMTimeRangeMake(kCMTimeZero, va.duration);
    AVMutableCompositionTrack *cv = [mix addMutableTrackWithMediaType:AVMediaTypeVideo preferredTrackID:kCMPersistentTrackID_Invalid];
    AVMutableCompositionTrack *ca = [mix addMutableTrackWithMediaType:AVMediaTypeAudio preferredTrackID:kCMPersistentTrackID_Invalid];
    NSError *e1 = nil, *e2 = nil;
    [cv insertTimeRange:span ofTrack:vt atTime:kCMTimeZero error:&e1];
    cv.preferredTransform = vt.preferredTransform;
    CMTime sndLen = CMTimeMinimum(aa.duration, va.duration);
    [ca insertTimeRange:CMTimeRangeMake(kCMTimeZero, sndLen) ofTrack:at atTime:kCMTimeZero error:&e2];
    if (e1 || e2) { CLDLog(@"download: mixing failed (%@)", (e1 ?: e2).localizedDescription); [NSFileManager.defaultManager removeItemAtURL:snd error:nil]; done(picture); return; }
    NSURL *out = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"skytok_%.0f_snd.mp4", NSDate.date.timeIntervalSince1970]]];
    [NSFileManager.defaultManager removeItemAtURL:out error:nil];
    AVAssetExportSession *ex = [AVAssetExportSession exportSessionWithAsset:mix presetName:AVAssetExportPresetPassthrough];
    ex.outputURL = out;
    ex.outputFileType = AVFileTypeMPEG4;
    [ex exportAsynchronouslyWithCompletionHandler:^{
        [NSFileManager.defaultManager removeItemAtURL:snd error:nil];
        if (ex.status == AVAssetExportSessionStatusCompleted) {
            CLDLog(@"download: the post's sound put under the silent picture");
            [NSFileManager.defaultManager removeItemAtURL:picture error:nil];
            done(out);
        } else { CLDLog(@"download: export failed (%@)", ex.error.localizedDescription); done(picture); }
    }];
}

#pragma mark - Photo posts

// AWEAwemeModel.photoAlbum.photos → AWEPhotoAlbumPhoto (class-dump 47.5.0): originPhotoURL
// is the clean picture; userWatermarkedPhotoURL / ownerWatermarkedPhotoURL (what TikTok's
// own download saves) carry the watermark and are never used.
+ (NSArray<NSArray<NSString *> *> *)photoURLsForAweme:(AWEAwemeModel *)aweme {
    NSMutableArray *out = [NSMutableArray array];
    @try {
        NSArray *photos = [[(id)aweme valueForKey:@"photoAlbum"] valueForKey:@"photos"];
        if (![photos isKindOfClass:NSArray.class]) return nil;
        for (id p in photos) {
            NSMutableArray *urls = [NSMutableArray array];
            // 2.1.19 (owner: «иногда у людей не скачиваются фотки»): when the original picture's links fail, TikTok's own
            // ranked copies of the same clean picture (photoRankedURLModels, 47.x) come next, the thumbnail last.
            NSMutableArray *models = [NSMutableArray array];
            for (NSString *key in @[@"originPhotoURL", @"photoRankedURLModels", @"thumbnailPhotoURL"]) {
                id m = nil;
                if (![p respondsToSelector:NSSelectorFromString(key)]) continue;
                @try { m = [p valueForKey:key]; } @catch (__unused NSException *e) {}
                if ([m isKindOfClass:NSArray.class]) [models addObjectsFromArray:[(NSArray *)m subarrayWithRange:NSMakeRange(0, MIN((NSUInteger)4, [(NSArray *)m count]))]];
                else if (m) [models addObject:m];
            }
            for (id m in models) {
                id list = nil;
                @try {
                    if ([m respondsToSelector:NSSelectorFromString(@"originURLList")]) list = [m valueForKey:@"originURLList"];
                    if (![list isKindOfClass:NSArray.class] || ![(NSArray *)list count]) list = [m respondsToSelector:NSSelectorFromString(@"URLList")] ? [m valueForKey:@"URLList"] : nil;
                } @catch (__unused NSException *e) {}
                for (id u in [list isKindOfClass:NSArray.class] ? list : @[])
                    if ([u isKindOfClass:NSString.class] && [u hasPrefix:@"http"] && ![urls containsObject:u]) [urls addObject:u];
            }
            if (urls.count) [out addObject:urls];
        }
    } @catch (NSException *e) { CLDLog(@"photo urls failed: %@", e.reason); }
    return out.count ? out : nil;
}

// 22.12 (server: «image save failed (PHPhotosErrorDomain 3302), trying as JPEG» on nearly every photo post since 2.1.61 —
// TikTok's pictures come as WebP, which Photos does not take as they are): a picture goes in as its own file when Photos
// reads that kind (JPEG, PNG, HEIC, GIF), else as a JPEG straight away; the UIImage way, UIKit and «Файлы» stay behind it.
static NSData *CLDPhotoFileData(NSData *d, UIImage *img) {
    const uint8_t *b = d.length >= 12 ? (const uint8_t *)d.bytes : NULL;
    if (b) {
        if (b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) return d;
        if (b[0] == 0x89 && b[1] == 'P' && b[2] == 'N' && b[3] == 'G') return d;
        if (b[0] == 'G' && b[1] == 'I' && b[2] == 'F') return d;
        if (!memcmp(b + 4, "ftyp", 4) && (!memcmp(b + 8, "heic", 4) || !memcmp(b + 8, "heix", 4) || !memcmp(b + 8, "mif1", 4))) return d;
    }
    return img ? UIImageJPEGRepresentation(img, 0.95) : nil;
}

- (void)downloadPhotos:(NSArray<NSArray<NSString *> *> *)photos {
    if (self.busy || !photos.count) return;
    self.busy = YES;
    self.hud = [CLDDownloadHUD showInKeyWindow];
    NSString *what = photos.count == 1 ? CLDL(@"Фото") : [NSString stringWithFormat:CLDL(@"Фото · %lu шт."), (unsigned long)photos.count];
    [self.hud setTitle:what subtitle:CLDL(@"без водяного знака")];
    void (^go)(void) = ^{ [self fetchPhoto:0 of:photos saved:0]; };
    [PHPhotoLibrary requestAuthorizationForAccessLevel:PHAccessLevelAddOnly handler:^(PHAuthorizationStatus st) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (st != PHAuthorizationStatusDenied) go();   // 2.1.1: only a real «denied» stops it
            else { [self.hud failWithTitle:CLDL(@"Нет доступа к «Фото»")]; [self finishBusy]; }
        });
    }];
}

// One picture after the other (the HUD's wave fills per picture); a failed URL tries the next.
- (void)fetchPhoto:(NSUInteger)i of:(NSArray<NSArray<NSString *> *> *)photos saved:(NSUInteger)saved {
    if (i >= photos.count) {
        if (saved) [self.hud finishWithTitle:CLDL(@"Готово") subtitle:[NSString stringWithFormat:CLDL(@"сохранено в «Фото»: %lu"), (unsigned long)saved]];
        else [self.hud failWithTitle:CLDL(@"Не удалось скачать фото")];
        [self finishBusy];
        return;
    }
    [self.hud setProgress:(double)i / photos.count];
    [self fetchURLs:photos[i] index:0 done:^(UIImage *img, NSData *raw) {
        void (^next)(BOOL) = ^(BOOL ok) {
            dispatch_async(dispatch_get_main_queue(), ^{ [self fetchPhoto:i + 1 of:photos saved:saved + (ok ? 1 : 0)]; });
        };
        if (!img) { next(NO); return; }
        // 2.1.22 (owner: «скачал фото, написало, что сохранилось в галерею, хотя ничего не случилось»): the UIKit fallback
        // was counted as saved without asking whether it was. Now a picture counts only when Photos says it is saved; the
        // fallback reports its own result.
        NSData *file = CLDPhotoFileData(raw, img);
        void (^viaImage)(void) = ^{
            [PHPhotoLibrary.sharedPhotoLibrary performChanges:^{
                [PHAssetChangeRequest creationRequestForAssetFromImage:img];
            } completionHandler:^(BOOL ok2, NSError *err2) {
                if (ok2) { next(YES); return; }
                CLDLog(@"photos: image save failed (%@), trying UIKit", err2.localizedDescription);
                dispatch_async(dispatch_get_main_queue(), ^{ [CLDImageSaver save:img done:^(BOOL saved) {
                    NSData *jpg = saved ? nil : (file ?: UIImageJPEGRepresentation(img, 0.95));
                    if (jpg) {   // 2.1.79: to «Файлы» then
                        NSString *f = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"skytok_%.0f_%lu.jpg", NSDate.date.timeIntervalSince1970, (unsigned long)i]];
                        if ([jpg writeToFile:f atomically:YES]) [CLDDownloader offerFiles:f];
                    }
                    next(saved);
                }]; });
            }];
        };
        if (!file) { viaImage(); return; }
        [PHPhotoLibrary.sharedPhotoLibrary performChanges:^{
            [[PHAssetCreationRequest creationRequestForAsset] addResourceWithType:PHAssetResourceTypePhoto data:file options:nil];
        } completionHandler:^(BOOL ok, NSError *err) {
            if (ok) { next(YES); return; }
            CLDLog(@"photos: file save failed (%@), trying the picture", err.localizedDescription);
            viaImage();
        }];
    }];
}

- (void)fetchURLs:(NSArray<NSString *> *)urls index:(NSUInteger)k done:(void (^)(UIImage *, NSData *))done {
    if (k >= urls.count) { done(nil, nil); return; }
    NSURL *url = [NSURL URLWithString:urls[k]];
    if (!url) { [self fetchURLs:urls index:k + 1 done:done]; return; }
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:url];
    [r setValue:@"com.ss.iphone.ugc.Ame/TikTok" forHTTPHeaderField:@"User-Agent"];
    [r setValue:@"https://www.tiktok.com/" forHTTPHeaderField:@"Referer"];
    [[NSURLSession.sharedSession dataTaskWithRequest:r completionHandler:^(NSData *d, NSURLResponse *resp, NSError *err) {
        NSInteger code = [resp isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        UIImage *img = (d && code < 400) ? [UIImage imageWithData:d] : nil;
        if (img) done(img, d);
        else { CLDLog(@"photo: %ld %@ — next url", (long)code, err.localizedDescription ?: @""); [self fetchURLs:urls index:k + 1 done:done]; }
    }] resume];
}

#pragma mark - NSURLSessionDownloadDelegate

- (void)URLSession:(NSURLSession *)session downloadTask:(NSURLSessionDownloadTask *)task
                                           didWriteData:(int64_t)bytesWritten
                                      totalBytesWritten:(int64_t)total
                              totalBytesExpectedToWrite:(int64_t)expected {
    int64_t denom = expected > 0 ? expected : self.expectedBytes;
    double frac = denom > 0 ? (double)total / (double)denom : 0.0;
    dispatch_async(dispatch_get_main_queue(), ^{ [self.hud setProgress:frac]; });
}

- (void)URLSession:(NSURLSession *)session downloadTask:(NSURLSessionDownloadTask *)task
                              didFinishDownloadingToURL:(NSURL *)location {
    NSInteger status = [task.response isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)task.response).statusCode : 200;
    if (status >= 400) {
        CLDLog(@"download http %ld", (long)status);
        NSString *why = [NSString stringWithFormat:@"the server answered %ld", (long)status];
        if ([self nextAudio:why] || [self nextVideo:why]) return;
        NSString *said = [NSString stringWithFormat:CLDL(@"Сервер ответил %ld"), (long)status];
        if (!self.audioFileName) { [self settleVideo:said]; return; }
        dispatch_async(dispatch_get_main_queue(), ^{ [self.hud failWithTitle:said]; [self finishBusy]; });
        return;
    }
    // Move into tmp under a real extension (location is deleted when this returns).
    NSString *name = self.audioFileName ?: [NSString stringWithFormat:@"skytok_%.0f.mp4", NSDate.date.timeIntervalSince1970 * 1000];
    NSURL *dst = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:name]];
    [NSFileManager.defaultManager removeItemAtURL:dst error:nil];
    NSError *moveErr = nil;
    [NSFileManager.defaultManager moveItemAtURL:location toURL:dst error:&moveErr];
    if (moveErr) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self.hud failWithTitle:CLDL(@"Ошибка файла")]; [self finishBusy]; });
        return;
    }
    if (self.audioFileName) { [self audioArrived:dst]; return; }
    [self videoArrived:dst];
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    if (error) {
        CLDLog(@"download failed: %@", error.localizedDescription);
        if ([self nextAudio:error.localizedDescription] || [self nextVideo:error.localizedDescription]) return;
        if (!self.audioFileName) { [self settleVideo:nil]; return; }
        dispatch_async(dispatch_get_main_queue(), ^{ [self.hud failWithTitle:CLDL(@"Ошибка загрузки")]; [self finishBusy]; });
    }
}

#pragma mark - Save

// Photos can't store audio: hand the file to the share sheet («Сохранить в Файлы»).
- (void)shareAudioFile:(NSURL *)fileURL {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.hud finishWithTitle:CLDL(@"Готово") subtitle:CLDL(@"выберите, куда сохранить")];
        [self finishBusy];
        UIViewController *top = [CLDDownloader topViewController];
        if (!top) { CLDLog(@"audio: no presenter"); return; }
        UIActivityViewController *avc = [[UIActivityViewController alloc] initWithActivityItems:@[ fileURL ] applicationActivities:nil];
        avc.completionWithItemsHandler = ^(__unused UIActivityType type, __unused BOOL done, __unused NSArray *items, __unused NSError *err) {
            [NSFileManager.defaultManager removeItemAtURL:fileURL error:nil];
        };
        avc.popoverPresentationController.sourceView = top.view;
        avc.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(top.view.bounds), CGRectGetMaxY(top.view.bounds), 1, 1);
        [CLDPickerHost present:avc from:top];
    });
}

// 2.1.1 (owner: «иногда пишет «нет доступа к фото», хотя доступ есть»): every failure of the save was shown as «нет
// доступа» — a file Photos refused (format), or an access answer that is not «authorized» on some installs
// (LiveContainer, re-signed apps with «add only»). Now: the system's add-only save is tried whatever the answer,
// with the old UIKit call as a second way in, and only a real «denied» says «нет доступа».
- (void)videoDone:(NSString *)path didFinishSavingWithError:(NSError *)err contextInfo:(void *)ctx {
    if (!err) [NSFileManager.defaultManager removeItemAtPath:path error:nil];
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!err) [self.hud finishWithTitle:CLDL(@"Готово") subtitle:CLDL(@"сохранено в «Фото»")];
        else {
            CLDLog(@"save video failed: %@", err.localizedDescription);
            BOOL denied = [PHPhotoLibrary authorizationStatusForAccessLevel:PHAccessLevelAddOnly] == PHAuthorizationStatusDenied;
            [self.hud failWithTitle:denied ? CLDL(@"Нет доступа к «Фото»") : CLDL(@"«Фото» не приняли видео")];
            [CLDDownloader offerFiles:path];
        }
        [self finishBusy];
    });
}

// 2.1.79 (owner: «если фото не приняли скачивание фото/видео, то можно их в Файлы сохранить»): the file that Photos turned
// down is offered to «Файлы» (the system's own save window); it is removed once that window is done.
+ (void)offerFiles:(NSString *)path {
    if (![NSFileManager.defaultManager fileExistsAtPath:path]) return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIViewController *top = [CLDDownloader topViewController];
        if (!top) { [NSFileManager.defaultManager removeItemAtPath:path error:nil]; return; }
        [CLDSheet showActionsFrom:top title:CLDL(@"Сохранить в «Файлы»?") subtitle:CLDL(@"«Фото» не приняли файл, а в «Файлы» он сохранится как есть.")
                          actions:@[CLDL(@"Сохранить в «Файлы»"), CLDL(@"Не надо")] symbols:@[@"folder", @"xmark"] destructive:-1 onPick:^(NSInteger i) {
            if (i != 0) { [NSFileManager.defaultManager removeItemAtPath:path error:nil]; return; }
            UIDocumentPickerViewController *p = [[UIDocumentPickerViewController alloc] initForExportingURLs:@[[NSURL fileURLWithPath:path]] asCopy:YES];
            [CLDPickerHost present:p from:top];
        }];
    });
}

// 2.1.78 (device reports: «PHPhotosErrorDomain 3302», «save video failed: incompatible»): TikTok's own codec (ByteVC1) is
// a file Photos does not take. Such a video is made again in the phone's own format (H.264/HEVC .mp4), then saved.
- (void)transcodeThenSave:(NSURL *)fileURL {
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:fileURL options:nil];
    AVAssetExportSession *ex = [AVAssetExportSession exportSessionWithAsset:asset presetName:AVAssetExportPresetHighestQuality];
    NSURL *out = [[fileURL URLByDeletingPathExtension] URLByAppendingPathExtension:@"re.mp4"];
    [NSFileManager.defaultManager removeItemAtURL:out error:nil];
    if (!ex || ![ex.supportedFileTypes containsObject:AVFileTypeMPEG4]) {
        [self videoDone:fileURL.path didFinishSavingWithError:[NSError errorWithDomain:@"skytok" code:1 userInfo:@{NSLocalizedDescriptionKey: @"incompatible"}] contextInfo:NULL];
        return;
    }
    ex.outputURL = out;
    ex.outputFileType = AVFileTypeMPEG4;
    ex.shouldOptimizeForNetworkUse = YES;
    CLDLog(@"photos: re-making the video in the phone's own format");
    [ex exportAsynchronouslyWithCompletionHandler:^{
        BOOL ok = ex.status == AVAssetExportSessionStatusCompleted;
        if (!ok) CLDLog(@"photos: re-making failed (%@)", ex.error.localizedDescription ?: @"");
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!ok) { [self videoDone:fileURL.path didFinishSavingWithError:[NSError errorWithDomain:@"skytok" code:1 userInfo:@{NSLocalizedDescriptionKey: @"incompatible"}] contextInfo:NULL]; return; }
            [NSFileManager.defaultManager removeItemAtURL:fileURL error:nil];
            [PHPhotoLibrary.sharedPhotoLibrary performChanges:^{
                [PHAssetCreationRequest creationRequestForAssetFromVideoAtFileURL:out];
            } completionHandler:^(BOOL success, NSError *err) {
                if (!success) CLDLog(@"photos: re-made video not taken either (%@)", err.localizedDescription);
                [self videoDone:out.path didFinishSavingWithError:success ? nil : err contextInfo:NULL];
            }];
        });
    }];
}

- (void)saveVideoToPhotos:(NSURL *)fileURL {
    void (^fallback)(void) = ^{
        if (UIVideoAtPathIsCompatibleWithSavedPhotosAlbum(fileURL.path))
            UISaveVideoAtPathToSavedPhotosAlbum(fileURL.path, self, @selector(videoDone:didFinishSavingWithError:contextInfo:), NULL);
        else [self transcodeThenSave:fileURL];
    };
    void (^save)(void) = ^{
        [PHPhotoLibrary.sharedPhotoLibrary performChanges:^{
            [PHAssetCreationRequest creationRequestForAssetFromVideoAtFileURL:fileURL];
        } completionHandler:^(BOOL success, NSError *err) {
            if (success) { [self videoDone:fileURL.path didFinishSavingWithError:nil contextInfo:NULL]; return; }
            CLDLog(@"photos: video save failed (%@) — UIKit fallback", err.localizedDescription);
            dispatch_async(dispatch_get_main_queue(), fallback);
        }];
    };
    [PHPhotoLibrary requestAuthorizationForAccessLevel:PHAccessLevelAddOnly handler:^(PHAuthorizationStatus st) {
        if (st == PHAuthorizationStatusDenied) dispatch_async(dispatch_get_main_queue(), ^{ [self videoDone:fileURL.path didFinishSavingWithError:[NSError errorWithDomain:@"skytok" code:2 userInfo:nil] contextInfo:NULL]; });
        else save();   // authorized / limited / an odd «restricted» / «not determined»: the save itself decides
    }];
}

+ (UIViewController *)topViewController {
    UIWindow *key = nil;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if (![s isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)s).windows) { if (w.isKeyWindow) { key = w; break; } }
        if (key) break;
    }
    UIViewController *top = key.rootViewController;
    while (top.presentedViewController && !top.presentedViewController.isBeingDismissed) top = top.presentedViewController;
    return top;
}

#pragma mark - Fallback aweme finder (runtime)

+ (AWEAwemeModel *)findAwemeFromView:(UIView *)view {
    Class awemeCls = objc_getClass("AWEAwemeModel");
    if (!awemeCls) return nil;
    UIResponder *r = view;
    int hops = 0;
    while (r && hops++ < 14) {
        AWEAwemeModel *found = [self scanObject:r forClass:awemeCls];
        if (found) return found;
        r = r.nextResponder;
    }
    return nil;
}

// Shallow ivar scan of one object for an instance of `cls`.
// 24.12 (report D4DA1244 of 2.4, two fingers twice on the screen): the values were asked -isKindOfClass:, and a proxy among
// them threw. Fields whose declared class has nothing to do with `cls` are not read at all, the rest are told by the runtime.
+ (id)scanObject:(id)obj forClass:(Class)cls {
    if (!obj) return nil;
    unsigned int n = 0;
    Ivar *ivars = class_copyIvarList(object_getClass(obj), &n);
    id result = nil;
    for (unsigned int i = 0; i < n && !result; i++) {
        const char *enc = ivar_getTypeEncoding(ivars[i]);
        if (!enc || enc[0] != '@' || enc[1] == '?') continue;         // objects only, no blocks
        if (enc[1] == '"' && enc[2] != '<') {
            char name[160] = {0};
            const char *end = strpbrk(enc + 2, "\"<");
            size_t len = end ? (size_t)(end - enc - 2) : 0;
            if (!len || len >= sizeof name) continue;
            memcpy(name, enc + 2, len);
            Class said = objc_getClass(name);
            BOOL near = NO;
            for (Class c = said; c && !near; c = class_getSuperclass(c)) near = c == cls;
            for (Class c = cls; c && said && !near; c = class_getSuperclass(c)) near = c == said;
            if (!near) continue;
        }
        id val = object_getIvar(obj, ivars[i]);
        for (Class c = val ? object_getClass(val) : Nil; c; c = class_getSuperclass(c)) if (c == cls) { result = val; break; }
    }
    free(ivars);
    return result;
}

@end
