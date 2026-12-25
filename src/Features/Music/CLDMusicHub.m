// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// The music tab (2.1.78; 2.1.87 rebuilt as the reference's, owner: «на фото 1/2/3/4/5/6/7 показал как должен выглядеть плеер,
// музыка в профиле и тд, повтори все 1 в 1… функции которых нету на скринах удали»).
//   • «Понравившиеся»: a like keeps the track on the phone (Documents/SkyTokMusic: library.json, files/); it plays offline.
//   • «Для тебя»: TikTok's sounds near the ones you like and play; «Недавно играло».
//   • Search «Песни и исполнители» in TikTok (its own sound search), SoundCloud (its web API, no account) and YouTube Music
//     (2.1.88, as the reference: its web search; the sound through the visionOS / iOS apps' player).
//   • The tab lies over TikTok's last tab, under the bar (CLDMusicTabShow, called by the M3 bar).
#import "CLDTune.h"
#import "CLDPlayMorph.h"
#import "CLDTouch.h"
#import "CLDHomeParts.h"
#import "CLDM3Motion.h"
#import "CLDField.h"
#import "../../UI/Components/CLDGlyph.h"
#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <MediaPlayer/MediaPlayer.h>
#import "CLDTheme.h"
#import "CLDLoc.h"
#import "CLDLogger.h"
#import "CLDSettings.h"
#import "CLDPanel.h"
#import "CLDSafeKV.h"
#import <objc/runtime.h>
#import <objc/message.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import "CLDPickerHost.h"

void CLDMusicPlayList(NSArray<NSDictionary *> *tracks, NSInteger index, NSString *from);   // CLDProfileMusic.m
UIFont *CLDMusicFont(CGFloat size, UIFontWeight weight);
NSDictionary *CLDMusicNow(void);
BOOL CLDMusicIsPlaying(void);
BOOL CLDMusicIsLoading(void);
BOOL CLDMusicIsBusy(void);
void CLDMusicToggleNow(void);
void CLDMusicStepNow(NSInteger by);
void CLDMusicSeekNow(double fraction);
void CLDMusicTimes(double *cur, double *dur);
void CLDMusicOpenFull(UIViewController *host);
void CLDMusicCoverFor(NSDictionary *track, void (^done)(UIImage *img));
static NSString * const kMusicChanged = @"CLDMusicChanged";
static NSString * const kLibChanged = @"CLDMusicLibChanged";

#pragma mark - small things

static NSString *CLDMStr(id v) { return [v isKindOfClass:NSString.class] ? v : nil; }
static NSArray *CLDMArr(id v) { return [v isKindOfClass:NSArray.class] ? v : @[]; }
static NSDictionary *CLDMDict(id v) { return [v isKindOfClass:NSDictionary.class] ? v : nil; }
static NSString *CLDMDuration(double s) { if (!isfinite(s) || s <= 0) return @""; return [NSString stringWithFormat:@"%d:%02d", (int)s / 60, (int)s % 60]; }
static NSString *CLDMSafe(NSString *s) {
    NSMutableString *o = [NSMutableString string];
    for (NSUInteger i = 0; i < s.length && o.length < 80; i++) {
        unichar c = [s characterAtIndex:i];
        [o appendString:(isalnum(c) && c < 128) || c == '-' || c == '_' ? [NSString stringWithCharacters:&c length:1] : @"_"];
    }
    return o;
}

#pragma mark - the library

static NSURL *CLDLibDir(void) {
    NSURL *d = [[NSFileManager.defaultManager URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject URLByAppendingPathComponent:@"SkyTokMusic" isDirectory:YES];
    [NSFileManager.defaultManager createDirectoryAtURL:[d URLByAppendingPathComponent:@"files"] withIntermediateDirectories:YES attributes:nil error:nil];
    return d;
}
static NSMutableArray<NSMutableDictionary *> *gLists;   // [{id, name, tracks:[…]}]
static void CLDLibSave(void) {
    NSData *d = [NSJSONSerialization dataWithJSONObject:@{ @"lists": gLists ?: @[] } options:0 error:nil];
    [d writeToURL:[CLDLibDir() URLByAppendingPathComponent:@"library.json"] atomically:YES];
    [NSNotificationCenter.defaultCenter postNotificationName:kLibChanged object:nil];
}
static NSMutableArray<NSMutableDictionary *> *CLDLib(void) {
    if (gLists) return gLists;
    gLists = [NSMutableArray array];
    NSData *d = [NSData dataWithContentsOfURL:[CLDLibDir() URLByAppendingPathComponent:@"library.json"]];
    NSDictionary *j = d ? CLDMDict([NSJSONSerialization JSONObjectWithData:d options:0 error:nil]) : nil;
    for (id l in CLDMArr(j[@"lists"])) {
        if (!CLDMDict(l) || !CLDMStr(l[@"id"])) continue;
        NSMutableDictionary *m = [l mutableCopy];
        NSMutableArray *ts = [NSMutableArray array];
        for (id t in CLDMArr(l[@"tracks"])) if (CLDMDict(t) && CLDMStr(t[@"id"])) [ts addObject:t];
        m[@"tracks"] = ts;
        [gLists addObject:m];
    }
    if (!gLists.count) { [gLists addObject:[@{ @"id": @"mine", @"name": CLDL(@"Моя музыка"), @"tracks": [NSMutableArray array] } mutableCopy]]; CLDLibSave(); }
    return gLists;
}
static NSArray<NSDictionary *> *CLDLibAllTracks(void) {
    NSMutableArray *all = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    for (NSDictionary *l in CLDLib()) for (NSDictionary *t in l[@"tracks"]) if (![seen containsObject:t[@"id"]]) { [seen addObject:t[@"id"]]; [all addObject:t]; }
    return all;
}

NSString *CLDMusicTrackKey(NSDictionary *t) { return CLDMStr(t[@"id"]) ?: CLDMStr(t[@"url"]) ?: @""; }
static NSURL *CLDOfflineURL(NSDictionary *t) {
    NSString *key = CLDMusicTrackKey(t);
    return key.length ? [[CLDLibDir() URLByAppendingPathComponent:@"files"] URLByAppendingPathComponent:[CLDMSafe(key) stringByAppendingString:@".mp3"]] : nil;
}
NSURL *CLDMusicOfflineFile(NSDictionary *t) {
    NSURL *u = CLDMStr(t[@"id"]) ? CLDOfflineURL(t) : nil;
    return u && [NSFileManager.defaultManager fileExistsAtPath:u.path] ? u : nil;
}

#pragma mark - SoundCloud (its public web API, no account)

static NSString *gSCClient;
static NSMutableArray *gSCWaiting;
static NSString * const kSCUA = @"Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Safari/605.1.15";

static void CLDGetText(NSString *url, void (^done)(NSString *text, NSInteger code)) {
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:url] cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:20];
    [r setValue:kSCUA forHTTPHeaderField:@"User-Agent"];
    [[NSURLSession.sharedSession dataTaskWithRequest:r completionHandler:^(NSData *d, NSURLResponse *resp, __unused NSError *e) {
        NSInteger code = [resp isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        NSString *s = d ? [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{ done(s, code); });
    }] resume];
}
// The web player's own id, read from the scripts its page loads (kept a day).
static void CLDSCClient(BOOL fresh, void (^done)(NSString *cid)) {
    NSString *saved = [CLDSettings.shared objectForKey:@"music.scClient"];
    double at = [[CLDSettings.shared objectForKey:@"music.scClientAt"] doubleValue];
    if (!fresh && !gSCClient && [saved isKindOfClass:NSString.class] && saved.length == 32 && NSDate.date.timeIntervalSince1970 - at < 86400) gSCClient = saved;
    if (!fresh && gSCClient) { done(gSCClient); return; }
    if (gSCWaiting) { [gSCWaiting addObject:[done copy]]; return; }
    gSCWaiting = [NSMutableArray arrayWithObject:[done copy]];
    void (^finish)(NSString *) = ^(NSString *cid) {
        gSCClient = cid;
        if (cid) { [CLDSettings.shared setQuietObject:cid forKey:@"music.scClient"]; [CLDSettings.shared setQuietObject:@(NSDate.date.timeIntervalSince1970) forKey:@"music.scClientAt"]; }
        else CLDLog(@"music: SoundCloud's web id not found");
        NSArray *w = gSCWaiting; gSCWaiting = nil;
        for (void (^b)(NSString *) in w) b(cid);
    };
    CLDGetText(@"https://soundcloud.com/", ^(NSString *html, __unused NSInteger code) {
        NSMutableArray<NSString *> *scripts = [NSMutableArray array];
        NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"<script[^>]+src=\"(https://a-v2\\.sndcdn\\.com/assets/[^\"]+\\.js)\"" options:0 error:nil];
        for (NSTextCheckingResult *m in [re matchesInString:html ?: @"" options:0 range:NSMakeRange(0, html.length)]) [scripts addObject:[html substringWithRange:[m rangeAtIndex:1]]];
        NSRegularExpression *idre = [NSRegularExpression regularExpressionWithPattern:@"client_id[=:]\\s*\"?([A-Za-z0-9]{32})" options:0 error:nil];
        __block void (^look)(NSInteger);
        __block __weak void (^wlook)(NSInteger);
        look = ^(NSInteger i) {
            if (i < 0) { finish(nil); look = nil; return; }
            void (^again)(NSInteger) = wlook;
            CLDGetText(scripts[(NSUInteger)i], ^(NSString *js, __unused NSInteger c) {
                // 2.1.98: a script is megabytes of text — read off the main thread (the search stalled the screen on it)
                dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
                    NSTextCheckingResult *m = js ? [idre firstMatchInString:js options:0 range:NSMakeRange(0, js.length)] : nil;
                    NSString *cid = m ? [js substringWithRange:[m rangeAtIndex:1]] : nil;
                    dispatch_async(dispatch_get_main_queue(), ^{
                        if (cid) { finish(cid); look = nil; return; }
                        again(i - 1);
                    });
                });
            });
        };
        wlook = look;
        look((NSInteger)scripts.count - 1);   // the id is in one of the last ones
    });
}
static void CLDSCGet(NSString *pathQuery, BOOL retried, void (^done)(id j, NSInteger code)) {
    CLDSCClient(retried, ^(NSString *cid) {
        if (!cid) { done(nil, 0); return; }
        NSString *sep = [pathQuery containsString:@"?"] ? @"&" : @"?";
        NSString *url = [pathQuery hasPrefix:@"https://"] ? [NSString stringWithFormat:@"%@%@client_id=%@", pathQuery, sep, cid]
                                                         : [NSString stringWithFormat:@"https://api-v2.soundcloud.com%@%@client_id=%@", pathQuery, sep, cid];
        CLDGetText(url, ^(NSString *text, NSInteger code) {
            if ((code == 401 || code == 403) && !retried) { CLDSCGet(pathQuery, YES, done); return; }   // a new web id
            id j = text ? [NSJSONSerialization JSONObjectWithData:[text dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil] : nil;
            done(j, code);
        });
    });
}
// SoundCloud's track as one of ours; nil for a preview-only or blocked one.
static NSDictionary *CLDSCTrack(NSDictionary *x) {
    if (!CLDMDict(x) || ![x[@"id"] respondsToSelector:@selector(longLongValue)]) return nil;
    NSString *policy = CLDMStr(x[@"policy"]) ?: @"";
    if ([policy isEqualToString:@"BLOCK"] || [policy isEqualToString:@"SNIP"]) return nil;
    NSString *sc = [NSString stringWithFormat:@"%lld", [x[@"id"] longLongValue]];
    NSString *art = CLDMStr(x[@"artwork_url"]) ?: CLDMStr(CLDMDict(x[@"user"])[@"avatar_url"]);
    art = [art stringByReplacingOccurrencesOfString:@"-large." withString:@"-t500x500."];
    if (CLDMStr(x[@"kind"]) && ![x[@"kind"] isEqualToString:@"track"]) return nil;
    NSString *pubArtist = CLDMStr(CLDMDict(x[@"publisher_metadata"])[@"artist"]);
    NSMutableDictionary *t = [@{ @"id": [@"sc:" stringByAppendingString:sc], @"src": @"sc", @"sc": sc,
                                 @"title": CLDMStr(x[@"title"]) ?: @"—", @"artist": pubArtist.length ? pubArtist : CLDMStr(CLDMDict(x[@"user"])[@"username"]) ?: @"" } mutableCopy];
    if ([art hasPrefix:@"https://"]) t[@"cover"] = art;
    id full = [x[@"full_duration"] respondsToSelector:@selector(doubleValue)] ? x[@"full_duration"] : x[@"duration"];
    if ([full respondsToSelector:@selector(doubleValue)]) t[@"dur"] = @([full doubleValue] / 1000.0);
    return t;
}
static NSArray<NSDictionary *> *CLDSCTracks(id j) {
    NSMutableArray *out = [NSMutableArray array];
    NSArray *list = CLDMDict(j) ? CLDMArr(j[@"collection"]) : CLDMArr(j);
    for (id x in list) { NSDictionary *t = CLDSCTrack(x); if (t) [out addObject:t]; }
    return out;
}
static void CLDSCSearch(NSString *q, void (^done)(NSArray<NSDictionary *> *tracks, BOOL failed)) {
    NSString *enc = [q stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLQueryAllowedCharacterSet.mutableCopy] ?: @"";
    enc = [enc stringByReplacingOccurrencesOfString:@"&" withString:@"%26"];
    CLDSCGet([NSString stringWithFormat:@"/search/tracks?q=%@&limit=30&offset=0&linked_partitioning=1", enc], NO, ^(id j, NSInteger code) {
        done(CLDSCTracks(j), code != 200);
    });
}

// The sound: a plain MP3 when SoundCloud has one, else its HLS MP3 pieces, one after the other, into one file.
static NSDictionary<NSString *, NSString *> *CLDVMHeadersFor(NSString *url);
static void CLDDownloadTry(NSString *url, NSString *agent, NSURL *dest, int attempt, void (^done)(BOOL ok));
static void CLDDownloadTo(NSString *url, NSString *agent, NSURL *dest, void (^done)(BOOL ok)) { CLDDownloadTry(url, agent, dest, 0, done); }
// 2.1.138: the API makes the file while it sends it — the body may pause longer than a minute; a body that broke off
// after «200» is asked for once more (the API has it ready by then), and the reason is written to the log.
static void CLDDownloadTry(NSString *url, NSString *agent, NSURL *dest, int attempt, void (^done)(BOOL ok)) {
    NSURL *u = [NSURL URLWithString:url ?: @""];
    if (!u) { done(NO); return; }
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:u cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:150];
    if (agent) [req setValue:agent forHTTPHeaderField:@"User-Agent"];
    // 2.1.133 (the music API's owner, Saved 320683–320687: «из 51 трека, которые мод разрешил через resolve, только 4 потом
    // запросили файл»): the file on the API's own host was asked for without the key and the device, so the API could not
    // tell it was SkyTok's; now it goes with them
    [CLDVMHeadersFor(url) enumerateKeysAndObjectsUsingBlock:^(NSString *k, NSString *v, __unused BOOL *stop) { [req setValue:v forHTTPHeaderField:k]; }];
    [[NSURLSession.sharedSession downloadTaskWithRequest:req completionHandler:^(NSURL *tmp, NSURLResponse *r, NSError *e) {
        NSInteger code = [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 0;
        BOOL ok = NO;
        if (tmp && code == 200) {
            [NSFileManager.defaultManager removeItemAtURL:dest error:nil];
            ok = [NSFileManager.defaultManager moveItemAtURL:tmp toURL:dest error:nil];
        }
        if (!ok) CLDLog(@"music: the file from %@ → %ld%@ %@ %ld, try %d", u.host ?: @"?", (long)code, tmp ? @"" : @" (nothing came)",
                        e.domain ?: @"-", (long)e.code, attempt + 1);
        if (!ok && code == 200 && !tmp && attempt == 0) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                CLDDownloadTry(url, agent, dest, 1, done);
            });
            return;
        }
        dispatch_async(dispatch_get_main_queue(), ^{ done(ok); });
    }] resume];
}
static void CLDHLSTo(NSString *m3u8, __unused NSString *agent, NSURL *dest, void (^done)(BOOL ok)) {
    CLDGetText(m3u8, ^(NSString *text, NSInteger code) {
        if (code != 200 || !text.length) { done(NO); return; }
        NSMutableArray<NSString *> *parts = [NSMutableArray array];
        NSURL *base = [NSURL URLWithString:m3u8];
        NSRegularExpression *mapre = [NSRegularExpression regularExpressionWithPattern:@"^#EXT-X-MAP:.*URI=\"([^\"]+)\"" options:0 error:nil];
        for (NSString *line in [text componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]) {
            NSString *l = [line stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
            NSTextCheckingResult *map = [mapre firstMatchInString:l options:0 range:NSMakeRange(0, l.length)];
            if (map) {   // MP4 pieces: their init piece goes first
                NSString *abs = [NSURL URLWithString:[l substringWithRange:[map rangeAtIndex:1]] relativeToURL:base].absoluteString;
                if (abs) [parts insertObject:abs atIndex:0];
                continue;
            }
            if (!l.length || [l hasPrefix:@"#"]) continue;
            NSString *abs = [NSURL URLWithString:l relativeToURL:base].absoluteString;
            if (abs) [parts addObject:abs];
        }
        if (!parts.count || parts.count > 400) { done(NO); return; }
        // 2.1.99 (owner: «музыка медленно грузится, песни не грузятся»): the pieces came one after another — 30–60 round trips
        // before a song could play, and one failed piece lost the song. Now six at a time, each tried twice, and the file is
        // put together off the main thread in the pieces' order.
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            NSUInteger n = parts.count;
            NSMutableArray *got = [NSMutableArray arrayWithCapacity:n];
            for (NSUInteger i = 0; i < n; i++) [got addObject:NSNull.null];
            NSLock *lock = [NSLock new];
            __block BOOL bad = NO;
            dispatch_semaphore_t slots = dispatch_semaphore_create(6);
            dispatch_group_t all = dispatch_group_create();
            for (NSUInteger i = 0; i < n; i++) {
                dispatch_semaphore_wait(slots, DISPATCH_TIME_FOREVER);
                [lock lock]; BOOL stop = bad; [lock unlock];
                NSURL *pu = stop ? nil : [NSURL URLWithString:parts[i]];
                if (!pu) { [lock lock]; bad = YES; [lock unlock]; dispatch_semaphore_signal(slots); break; }
                dispatch_group_enter(all);
                __block void (^fetch)(int);
                __block __weak void (^wfetch)(int);
                fetch = ^(int left) {
                    NSMutableURLRequest *rq = [NSMutableURLRequest requestWithURL:pu cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:30];
                    void (^retry)(int) = wfetch;
                    [[NSURLSession.sharedSession dataTaskWithRequest:rq completionHandler:^(NSData *d, NSURLResponse *r, __unused NSError *e) {
                        NSInteger c = [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 0;
                        if ((c != 200 || !d.length) && left > 0 && retry) { retry(left - 1); return; }
                        [lock lock];
                        if (c == 200 && d.length) got[i] = d; else bad = YES;
                        [lock unlock];
                        fetch = nil;
                        dispatch_group_leave(all);
                        dispatch_semaphore_signal(slots);
                    }] resume];
                };
                wfetch = fetch;
                fetch(1);
            }
            dispatch_group_wait(all, DISPATCH_TIME_FOREVER);
            BOOL ok = !bad;
            if (ok) {
                NSURL *tmp = [dest URLByAppendingPathExtension:@"part"];
                [NSFileManager.defaultManager removeItemAtURL:tmp error:nil];
                [NSFileManager.defaultManager createFileAtPath:tmp.path contents:nil attributes:nil];
                NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:tmp.path];
                @try { for (id d in got) { if (![d isKindOfClass:NSData.class]) { ok = NO; break; } [fh writeData:d]; } }
                @catch (__unused NSException *x) { ok = NO; }
                [fh closeFile];
                if (ok) { [NSFileManager.defaultManager removeItemAtURL:dest error:nil]; ok = [NSFileManager.defaultManager moveItemAtURL:tmp toURL:dest error:nil]; }
                else [NSFileManager.defaultManager removeItemAtURL:tmp error:nil];
            }
            dispatch_async(dispatch_get_main_queue(), ^{ done(ok); });
        });
    });
}
// 2.1.88 (owner: «подключи их также как в маргите»): as the reference — a plain file when SoundCloud has one, else its HLS
// AAC (the best bitrate), else HLS MP3. 2.1.78 took MP3 only, and most tracks no longer have it («песни не грузятся»).
static NSString *CLDSCPick(NSDictionary *x, BOOL *hls, BOOL *aac) {
    NSString *prog = nil, *bestAAC = nil, *mp3 = nil;
    NSInteger rank = -1;
    NSRegularExpression *kre = [NSRegularExpression regularExpressionWithPattern:@"(\\d+)k" options:0 error:nil];
    for (id tc in CLDMArr(CLDMDict(x[@"media"])[@"transcodings"])) {
        NSDictionary *one = CLDMDict(tc);
        if (!one || [one[@"snipped"] boolValue]) continue;
        NSDictionary *f = CLDMDict(one[@"format"]);
        NSString *proto = CLDMStr(f[@"protocol"]) ?: @"", *mime = CLDMStr(f[@"mime_type"]) ?: @"", *url = CLDMStr(one[@"url"]);
        if (!url.length) continue;
        if ([proto isEqualToString:@"progressive"] && !prog) prog = url;
        else if ([proto isEqualToString:@"hls"] && [mime hasPrefix:@"audio/mp4"]) {
            NSString *preset = CLDMStr(one[@"preset"]) ?: @"";
            NSTextCheckingResult *m = [kre firstMatchInString:preset options:0 range:NSMakeRange(0, preset.length)];
            NSInteger r = m ? [[preset substringWithRange:[m rangeAtIndex:1]] integerValue] : 0;
            if (r > rank) { rank = r; bestAAC = url; }
        } else if ([proto isEqualToString:@"hls"] && [mime isEqualToString:@"audio/mpeg"] && !mp3) mp3 = url;
    }
    *hls = !prog; *aac = !prog && bestAAC != nil;
    return prog ?: bestAAC ?: mp3;
}
// HLS made of MP4 pieces (an init piece, then the rest): put together, then made one plain M4A file the player opens.
static void CLDToM4A(NSURL *fmp4, NSURL *dest, void (^done)(BOOL ok)) {
    AVURLAsset *a = [AVURLAsset URLAssetWithURL:fmp4 options:nil];
    AVAssetExportSession *ex = [AVAssetExportSession exportSessionWithAsset:a presetName:AVAssetExportPresetPassthrough];
    if (![ex.supportedFileTypes containsObject:AVFileTypeAppleM4A]) ex = [AVAssetExportSession exportSessionWithAsset:a presetName:AVAssetExportPresetAppleM4A];
    NSURL *out = [[dest URLByDeletingPathExtension] URLByAppendingPathExtension:@"tmp.m4a"];
    [NSFileManager.defaultManager removeItemAtURL:out error:nil];
    ex.outputURL = out;
    ex.outputFileType = AVFileTypeAppleM4A;
    if (!ex) { done(NO); return; }
    [ex exportAsynchronouslyWithCompletionHandler:^{
        BOOL ok = ex.status == AVAssetExportSessionStatusCompleted;
        if (ok) { [NSFileManager.defaultManager removeItemAtURL:dest error:nil]; ok = [NSFileManager.defaultManager moveItemAtURL:out toURL:dest error:nil]; }
        else CLDLog(@"music: HLS → M4A failed (%@)", ex.error.localizedDescription);
        [NSFileManager.defaultManager removeItemAtURL:fmp4 error:nil];
        dispatch_async(dispatch_get_main_queue(), ^{ done(ok); });
    }];
}
static void CLDSCFetch(NSString *sc, NSURL *dest, void (^done)(BOOL ok)) {
    CLDSCGet([@"/tracks/" stringByAppendingString:sc], NO, ^(id j, NSInteger code) {
        NSDictionary *x = CLDMDict(j);
        if (code != 200 || !x) { CLDLog(@"music: SoundCloud track %@ → %ld", sc, (long)code); done(NO); return; }
        BOOL hls = NO, aac = NO;
        NSString *tu = CLDSCPick(x, &hls, &aac);
        if (!tu.length) { CLDLog(@"music: SoundCloud has no sound for %@", sc); done(NO); return; }
        NSString *auth = CLDMStr(x[@"track_authorization"]);
        NSString *ask = auth.length ? [NSString stringWithFormat:@"%@%@track_authorization=%@", tu, [tu containsString:@"?"] ? @"&" : @"?", auth] : tu;
        CLDSCGet(ask, NO, ^(id s, __unused NSInteger c2) {
            NSString *media = CLDMStr(CLDMDict(s)[@"url"]);
            if (!media.length) { CLDLog(@"music: SoundCloud gave no address for %@", sc); done(NO); return; }
            if (!hls) { CLDDownloadTo(media, nil, dest, done); return; }
            if (!aac) { CLDHLSTo(media, nil, dest, done); return; }
            NSURL *raw = [[dest URLByDeletingPathExtension] URLByAppendingPathExtension:@"raw.mp4"];
            CLDHLSTo(media, nil, raw, ^(BOOL ok) { if (!ok) { done(NO); return; } CLDToM4A(raw, dest, done); });
        });
    });
}

#pragma mark - YouTube Music (2.1.88, as the reference: its web search, the sound through the visionOS / iOS apps' player)

static NSString * const kYTBrowser = @"Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36";
static NSString * const kYTDesktop = @"Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36";
static NSString * const kYTVision = @"Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15";
static NSString * const kYTiOS = @"com.google.ios.youtube/21.26.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)";
static NSString * const kYTRemix = @"1.20241127.01.00";

static void CLDHTTP(NSString *url, NSString *agent, NSDictionary *json, NSDictionary *headers, void (^done)(NSData *d, NSInteger code)) {
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:url] cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:20];
    [r setValue:agent ?: kYTBrowser forHTTPHeaderField:@"User-Agent"];
    [r setValue:NSLocale.preferredLanguages.firstObject ?: @"en" forHTTPHeaderField:@"Accept-Language"];
    [headers enumerateKeysAndObjectsUsingBlock:^(NSString *k, NSString *v, __unused BOOL *stop) { if (v.length) [r setValue:v forHTTPHeaderField:k]; }];
    if (json) {
        r.HTTPMethod = @"POST";
        [r setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
        r.HTTPBody = [NSJSONSerialization dataWithJSONObject:json options:0 error:nil];
    }
    [[NSURLSession.sharedSession dataTaskWithRequest:r completionHandler:^(NSData *d, NSURLResponse *resp, __unused NSError *e) {
        NSInteger code = [resp isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        dispatch_async(dispatch_get_main_queue(), ^{ done(d, code); });
    }] resume];
}
static NSString *gYTVisitor;
static double gYTVisitorAt;
static void CLDYTVisitor(void (^done)(NSString *v)) {
    if (gYTVisitor && CFAbsoluteTimeGetCurrent() - gYTVisitorAt < 6 * 3600) { done(gYTVisitor); return; }
    CLDHTTP(@"https://www.youtube.com/sw.js_data", kYTDesktop, nil, nil, ^(NSData *d, __unused NSInteger code) {
        NSString *s = d ? [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] : nil;
        NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"\"(Cg[A-Za-z0-9_%-]{10,}={0,2})\"" options:0 error:nil];
        NSTextCheckingResult *m = s ? [re firstMatchInString:s options:0 range:NSMakeRange(0, s.length)] : nil;
        if (m) { gYTVisitor = [[s substringWithRange:[m rangeAtIndex:1]] stringByRemovingPercentEncoding]; gYTVisitorAt = CFAbsoluteTimeGetCurrent(); }
        done(gYTVisitor);
    });
}
static NSDictionary *CLDYTContext(NSString *name, NSString *version, NSString *visitor) {
    NSString *lang = [NSLocale.preferredLanguages.firstObject componentsSeparatedByString:@"-"].firstObject ?: @"en";
    NSString *country = [NSLocale.currentLocale objectForKey:NSLocaleCountryCode] ?: @"US";
    NSMutableDictionary *c = [@{ @"clientName": name, @"clientVersion": version, @"hl": lang, @"gl": country } mutableCopy];
    if ([name isEqualToString:@"VISIONOS"]) [c addEntriesFromDictionary:@{ @"deviceMake": @"Apple", @"deviceModel": @"RealityDevice17,1", @"osName": @"visionOS", @"osVersion": @"26.5.23O471", @"userAgent": kYTVision }];
    else if ([name isEqualToString:@"IOS"]) [c addEntriesFromDictionary:@{ @"deviceMake": @"Apple", @"deviceModel": @"iPhone16,2", @"osName": @"iPhone", @"osVersion": @"18.3.2.22D82", @"userAgent": kYTiOS }];
    if (visitor.length) c[@"visitorData"] = visitor;
    return @{ @"client": c };
}
static void CLDYTWalk(id node, NSString *key, NSMutableArray *found, int depth, NSUInteger cap) {
    if (depth > 40 || found.count >= cap) return;
    if ([node isKindOfClass:NSDictionary.class]) {
        NSDictionary *d = node;
        if (CLDMDict(d[key])) { [found addObject:d[key]]; return; }
        for (id v in d.allValues) CLDYTWalk(v, key, found, depth + 1, cap);
    } else if ([node isKindOfClass:NSArray.class]) for (id v in node) CLDYTWalk(v, key, found, depth + 1, cap);
}
static NSString *CLDYTText(NSDictionary *text, BOOL all) {
    if (!CLDMDict(text)) return @"";
    if (CLDMStr(text[@"simpleText"])) return text[@"simpleText"];
    NSArray *runs = CLDMArr(text[@"runs"]);
    if (!runs.count) return @"";
    if (!all) return CLDMStr(CLDMDict(runs.firstObject)[@"text"]) ?: @"";
    NSMutableString *o = [NSMutableString string];
    for (id r in runs) [o appendString:CLDMStr(CLDMDict(r)[@"text"]) ?: @""];
    return o;
}
static double CLDYTSeconds(NSString *part) {
    NSArray *n = [[part stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet] componentsSeparatedByString:@":"];
    if (n.count < 2 || n.count > 3) return 0;
    for (NSString *x in n) if (!x.length || [x rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location != NSNotFound) return 0;
    return n.count == 2 ? [n[0] doubleValue] * 60 + [n[1] doubleValue] : [n[0] doubleValue] * 3600 + [n[1] doubleValue] * 60 + [n[2] doubleValue];
}
static NSString *CLDYTThumb(NSArray *thumbs, NSString *vid) {
    NSString *u = CLDMStr(CLDMDict(thumbs.lastObject)[@"url"]);
    if (!u.length) return [NSString stringWithFormat:@"https://i.ytimg.com/vi/%@/hqdefault.jpg", vid];
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"=w\\d+-h\\d+" options:0 error:nil];
    return [re stringByReplacingMatchesInString:u options:0 range:NSMakeRange(0, u.length) withTemplate:@"=w544-h544"];
}
static NSDictionary *CLDYTTrack(NSString *vid, NSString *title, NSString *artist, double dur, NSString *cover) {
    if (vid.length != 11 || !title.length) return nil;
    NSMutableDictionary *t = [@{ @"id": [@"yt:" stringByAppendingString:vid], @"src": @"yt", @"yt": vid, @"title": title, @"artist": artist ?: @"" } mutableCopy];
    if (dur > 0) t[@"dur"] = @(dur);
    if (cover.length) t[@"cover"] = cover;
    return t;
}
static NSDictionary *CLDYTItem(NSDictionary *item) {
    NSString *vid = CLDMStr(CLDMDict(item[@"playlistItemData"])[@"videoId"]);
    if (!vid) {
        NSData *d = [NSJSONSerialization dataWithJSONObject:item options:0 error:nil];
        NSString *s = d ? [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] : @"";
        NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"\"videoId\":\"([A-Za-z0-9_-]{11})\"" options:0 error:nil];
        NSTextCheckingResult *m = [re firstMatchInString:s options:0 range:NSMakeRange(0, s.length)];
        if (m) vid = [s substringWithRange:[m rangeAtIndex:1]];
    }
    NSArray *cols = CLDMArr(item[@"flexColumns"]);
    if (!vid || !cols.count) return nil;
    NSString *title = CLDYTText(CLDMDict(CLDMDict(cols[0])[@"musicResponsiveListItemFlexColumnRenderer"])[@"text"], NO);
    NSString *second = cols.count > 1 ? CLDYTText(CLDMDict(CLDMDict(cols[1])[@"musicResponsiveListItemFlexColumnRenderer"])[@"text"], YES) : @"";
    NSArray *parts = [second componentsSeparatedByString:@" • "];
    double dur = 0;
    for (NSString *p in parts) { double x = CLDYTSeconds(p); if (x > 0) dur = x; }
    NSArray *thumbs = CLDMArr(CLDMDict(CLDMDict(CLDMDict(item[@"thumbnail"])[@"musicThumbnailRenderer"])[@"thumbnail"])[@"thumbnails"]);
    return CLDYTTrack(vid, title, parts.firstObject, dur, CLDYTThumb(thumbs, vid));
}
static void CLDYTSearch(NSString *q, void (^done)(NSArray<NSDictionary *> *tracks, BOOL failed)) {
    CLDYTVisitor(^(NSString *visitor) {
        NSDictionary *body = @{ @"context": CLDYTContext(@"WEB_REMIX", kYTRemix, visitor), @"query": q ?: @"", @"params": @"EgWKAQIIAWoKEAkQBRAKEAMQBA==" };
        CLDHTTP(@"https://music.youtube.com/youtubei/v1/search?prettyPrint=false", kYTBrowser, body,
                @{ @"Origin": @"https://music.youtube.com", @"X-Goog-Api-Format-Version": @"1" }, ^(NSData *d, NSInteger code) {
            id j = d && code == 200 ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
            NSMutableArray *items = [NSMutableArray array];
            CLDYTWalk(j, @"musicResponsiveListItemRenderer", items, 0, 25);
            NSMutableArray *out = [NSMutableArray array];
            for (NSDictionary *it in items) { NSDictionary *t = CLDYTItem(it); if (t) [out addObject:t]; }
            if (!out.count) CLDLog(@"music: YouTube Music search → %ld, %lu items", (long)code, (unsigned long)items.count);
            done(out, code != 200);
        });
    });
}
// «радио» of a song: what YouTube Music plays after it
static void CLDYTRadio(NSString *vid, void (^done)(NSArray<NSDictionary *> *tracks)) {
    CLDYTVisitor(^(NSString *visitor) {
        NSDictionary *body = @{ @"context": CLDYTContext(@"WEB_REMIX", kYTRemix, visitor), @"videoId": vid,
                                @"playlistId": [@"RDAMVM" stringByAppendingString:vid], @"isAudioOnly": @YES };
        CLDHTTP(@"https://music.youtube.com/youtubei/v1/next?prettyPrint=false", kYTBrowser, body,
                @{ @"Origin": @"https://music.youtube.com", @"X-Goog-Api-Format-Version": @"1" }, ^(NSData *d, NSInteger code) {
            id j = d && code == 200 ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
            NSMutableArray *items = [NSMutableArray array];
            CLDYTWalk(j, @"playlistPanelVideoRenderer", items, 0, 30);
            NSMutableArray *out = [NSMutableArray array];
            for (NSDictionary *it in items) {
                NSString *v = CLDMStr(it[@"videoId"]) ?: @"";
                NSString *by = CLDYTText(CLDMDict(it[@"longBylineText"]), YES);
                NSDictionary *t = CLDYTTrack(v, CLDYTText(CLDMDict(it[@"title"]), NO), [by componentsSeparatedByString:@" • "].firstObject,
                                             CLDYTSeconds(CLDYTText(CLDMDict(it[@"lengthText"]), NO)), CLDYTThumb(CLDMArr(CLDMDict(it[@"thumbnail"])[@"thumbnails"]), v));
                if (t) [out addObject:t];
            }
            done(out);
        });
    });
}
static NSString *CLDYTBestAudio(NSDictionary *answer) {
    NSString *best = nil;
    NSInteger rate = -1;
    for (id f in CLDMArr(CLDMDict(answer[@"streamingData"])[@"adaptiveFormats"])) {
        NSDictionary *one = CLDMDict(f);
        NSString *mime = CLDMStr(one[@"mimeType"]) ?: @"", *url = CLDMStr(one[@"url"]);
        if (!url.length || ![mime hasPrefix:@"audio/"]) continue;
        if (![mime hasPrefix:@"audio/mp4"]) continue;   // the phone's player opens M4A, not WebM
        NSInteger r = [one[@"bitrate"] integerValue];
        if (r > rate) { rate = r; best = url; }
    }
    return best;
}
static void CLDYTPlayer(NSString *vid, NSString *name, NSString *version, NSString *number, NSString *agent, void (^done)(NSDictionary *answer)) {
    CLDYTVisitor(^(NSString *visitor) {
        NSDictionary *body = @{ @"context": CLDYTContext(name, version, visitor), @"videoId": vid, @"contentCheckOk": @YES, @"racyCheckOk": @YES };
        CLDHTTP(@"https://www.youtube.com/youtubei/v1/player?prettyPrint=false", agent, body,
                @{ @"X-YouTube-Client-Name": number, @"X-YouTube-Client-Version": version, @"Origin": @"https://www.youtube.com", @"X-Goog-Visitor-Id": visitor ?: @"" },
                ^(NSData *d, NSInteger code) {
            NSDictionary *j = CLDMDict(d && code == 200 ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil);
            NSString *status = CLDMStr(CLDMDict(j[@"playabilityStatus"])[@"status"]);
            if (j && status && ![status isEqualToString:@"OK"]) { CLDLog(@"music: YouTube %@ → %@", name, CLDMStr(CLDMDict(j[@"playabilityStatus"])[@"reason"]) ?: status); j = nil; }
            if (!j) CLDLog(@"music: YouTube %@ player → %ld", name, (long)code);
            done(j);
        });
    });
}
static void CLDYTFetch(NSString *vid, NSURL *dest, void (^done)(BOOL ok)) {
    CLDYTPlayer(vid, @"VISIONOS", @"1.02", @"101", kYTVision, ^(NSDictionary *a) {
        NSString *url = CLDYTBestAudio(a);
        if (url) { CLDDownloadTo(url, kYTVision, dest, done); return; }
        CLDYTPlayer(vid, @"IOS", @"21.26.4", @"5", kYTiOS, ^(NSDictionary *b) {
            NSString *u2 = CLDYTBestAudio(b);
            if (u2) { CLDDownloadTo(u2, kYTiOS, dest, done); return; }
            CLDLog(@"music: YouTube gave no sound for %@", vid);
            done(NO);
        });
    });
}


#pragma mark - the music API (2.1.118)

// 2.1.118 (owner 10.12, «Избранное» 318308: «кинул промт/апи для подключения одного сервиса для музыки, там через него чтобы
// музыка шла, а также сделай, чтобы в поиске больше сервисов музыки, столько сколько в этом нашем апи»): V.Music's
// «Skytok API» — search (music, podcasts), the «for you» feed, a playable link, favourites. Its address and key come from our
// server (GET /vmusic.json; the key is in neither the mod nor the git), kept for a day. Every call carries the key and this
// install's own device id; 429 waits 1, 2, 4 s; 503 / 502 once more after 1.5 s; 401 is «the key is not set up» and stops.
NSString *CLDSocialServerBase(void);
static NSString *gVMBase, *gVMKey;
static double gVMAt;
static BOOL gVMNoKey;
static NSString *CLDVMDevice(void) {
    NSString *d = [CLDSettings.shared objectForKey:@"music.vmDevice"];
    if (![d isKindOfClass:NSString.class] || d.length < 8) {
        d = [[NSUUID.UUID.UUIDString stringByReplacingOccurrencesOfString:@"-" withString:@""] lowercaseString];
        [CLDSettings.shared setQuietObject:d forKey:@"music.vmDevice"];
    }
    return d;
}
static void CLDVMConfig(void (^done)(BOOL ok)) {
    if (gVMBase && gVMKey && CFAbsoluteTimeGetCurrent() - gVMAt < 86400) { done(YES); return; }
    NSDictionary *saved = [CLDSettings.shared objectForKey:@"music.vmConfig"];
    if ([saved isKindOfClass:NSDictionary.class] && [saved[@"at"] doubleValue] > CFAbsoluteTimeGetCurrent() - 86400 && CLDMStr(saved[@"base"]) && CLDMStr(saved[@"key"])) {
        gVMBase = saved[@"base"]; gVMKey = saved[@"key"]; gVMAt = [saved[@"at"] doubleValue];
        done(YES); return;
    }
    NSString *base = CLDSocialServerBase();
    NSURL *u = base ? [NSURL URLWithString:[base stringByAppendingString:@"/vmusic.json"]] : nil;
    if (!u) { done(gVMBase != nil); return; }
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:u cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:15];
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *d, __unused NSURLResponse *r, __unused NSError *e) {
        NSDictionary *j = d ? CLDMDict([NSJSONSerialization JSONObjectWithData:d options:0 error:nil]) : nil;
        NSString *b = CLDMStr(j[@"base"]), *k = CLDMStr(j[@"key"]);
        dispatch_async(dispatch_get_main_queue(), ^{
            if ([b hasPrefix:@"https://"] && k.length >= 8) {
                gVMBase = b; gVMKey = k; gVMAt = CFAbsoluteTimeGetCurrent(); gVMNoKey = NO;
                [CLDSettings.shared setQuietObject:@{ @"base": b, @"key": k, @"at": @(gVMAt) } forKey:@"music.vmConfig"];
            } else CLDLog(@"music: the music API is not set up on the server");
            done(gVMBase != nil);
        });
    }] resume];
}
static NSDictionary<NSString *, NSString *> *CLDVMHeadersFor(NSString *url) {
    NSString *host = [NSURL URLWithString:url ?: @""].host, *mine = gVMBase ? [NSURL URLWithString:gVMBase].host : nil;
    if (!host.length || !mine.length || ![host.lowercaseString isEqualToString:mine.lowercaseString] || !gVMKey.length) return @{};
    return @{ @"X-Skytok-Key": gVMKey, @"X-Skytok-Device": CLDVMDevice() };
}
static void CLDVMCall(NSString *method, NSString *pathQuery, NSDictionary *body, int attempt, void (^done)(id j, NSInteger code)) {
    CLDVMConfig(^(BOOL ok) {
        if (!ok) { done(nil, 0); return; }
        NSURL *u = [NSURL URLWithString:[gVMBase stringByAppendingString:pathQuery]];
        if (!u) { done(nil, 400); return; }
        NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:u cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:20];
        req.HTTPMethod = method;
        [req setValue:gVMKey forHTTPHeaderField:@"X-Skytok-Key"];
        [req setValue:CLDVMDevice() forHTTPHeaderField:@"X-Skytok-Device"];
        if (body) {
            [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
            req.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:nil];
        }
        [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *d, NSURLResponse *r, __unused NSError *e) {
            NSInteger code = [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 0;
            id j = d.length ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
            dispatch_async(dispatch_get_main_queue(), ^{
                if (code == 401) {
                    if (!gVMNoKey) CLDLog(@"music: API key not set up (401)");
                    gVMNoKey = YES;
                    [CLDSettings.shared setQuietObject:nil forKey:@"music.vmConfig"];   // a new key is fetched next time
                    gVMBase = nil; gVMKey = nil;
                } else gVMNoKey = NO;
                double wait = code == 429 && attempt < 3 ? pow(2, attempt) : (code == 503 || code == 502) && attempt < 1 ? 1.5 : 0;
                if (wait > 0) {
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(wait * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ CLDVMCall(method, pathQuery, body, attempt + 1, done); });
                    return;
                }
                done(j, code);
            });
        }] resume];
    });
}
static NSString *CLDVMEnc(NSString *q) {
    NSMutableCharacterSet *ok = NSCharacterSet.URLQueryAllowedCharacterSet.mutableCopy;
    [ok removeCharactersInString:@"&=+?#"];
    return [q stringByAddingPercentEncodingWithAllowedCharacters:ok] ?: @"";
}
static NSString *CLDVMLang(void) {
    NSString *l = [NSLocale.preferredLanguages.firstObject lowercaseString] ?: @"en";
    for (NSString *x in @[@"ru", @"uk", @"be"]) if ([l hasPrefix:x]) return x;
    return @"en";
}
// the API's track as one of ours: the keys of the old YouTube / SoundCloud tracks stay (liked ones still match), «vm» added
static NSDictionary *CLDVMTrack(NSDictionary *x) {
    NSString *vid = CLDMStr(x[@"id"]);
    if (!vid.length || [x[@"live"] boolValue]) return nil;   // a live stream: the player plays files only
    NSString *title = CLDMStr(x[@"title"]);
    if (!title.length) return nil;
    NSMutableDictionary *t = [@{ @"vm": vid, @"title": title, @"artist": CLDMStr(x[@"artist"]) ?: @"" } mutableCopy];
    if ([vid hasPrefix:@"sc-"]) { NSString *n = [vid substringFromIndex:3]; t[@"id"] = [@"sc:" stringByAppendingString:n]; t[@"src"] = @"sc"; t[@"sc"] = n; }
    else { t[@"id"] = [@"yt:" stringByAppendingString:vid]; t[@"src"] = @"yt"; if (vid.length == 11) t[@"yt"] = vid; }
    double len = [x[@"length"] respondsToSelector:@selector(doubleValue)] ? [x[@"length"] doubleValue] : 0;
    if (len > 0) t[@"dur"] = @(len);
    NSString *img = CLDMStr(x[@"image"]);
    if ([img hasPrefix:@"https://"]) t[@"cover"] = img;
    return t;
}
static NSArray<NSDictionary *> *CLDVMTracks(id j) {
    NSMutableArray *out = [NSMutableArray array];
    for (id x in CLDMArr(CLDMDict(j)[@"items"])) { NSDictionary *t = CLDMDict(x) ? CLDVMTrack(x) : nil; if (t) [out addObject:t]; }
    return out;
}
static void CLDVMSearch(NSString *q, NSString *kind, void (^done)(NSArray<NSDictionary *> *tracks, BOOL failed)) {
    NSString *pq = [NSString stringWithFormat:@"/search?q=%@&kind=%@&lang=%@&limit=40", CLDVMEnc(q), kind, CLDVMLang()];
    CLDVMCall(@"GET", pq, nil, 0, ^(id j, NSInteger code) {
        NSArray *out = code == 200 ? CLDVMTracks(j) : @[];
        if (code != 200) CLDLog(@"music: API search (%@) → %ld", kind, (long)code);
        done(out, code != 200);
    });
}
static void CLDVMFeed(void (^done)(NSArray<NSDictionary *> *tracks)) {
    CLDVMCall(@"GET", [NSString stringWithFormat:@"/feed?lang=%@&limit=40", CLDVMLang()], nil, 0, ^(id j, NSInteger code) {
        done(code == 200 ? CLDVMTracks(j) : @[]);
    });
}
// the API's favourites follow the heart (the phone's own list stays the one shown)
static void CLDVMFavourite(NSDictionary *t, BOOL on) {
    NSString *vid = CLDMStr(t[@"vm"]);
    if (!vid.length) {   // a track found before 2.1.118: its YouTube / SoundCloud id
        if (CLDMStr(t[@"yt"]).length == 11) vid = t[@"yt"];
        else if (CLDMStr(t[@"sc"]).length) vid = [@"sc-" stringByAppendingString:t[@"sc"]];
    }
    if (!vid.length) return;
    if (!on) { CLDVMCall(@"DELETE", [@"/favorites/" stringByAppendingString:CLDVMEnc(vid)], nil, 0, ^(__unused id j, __unused NSInteger c) {}); return; }
    NSDictionary *track = @{ @"id": vid, @"title": CLDMStr(t[@"title"]) ?: @"", @"artist": CLDMStr(t[@"artist"]) ?: @"",
                             @"length": @((NSInteger)[t[@"dur"] doubleValue]), @"image": CLDMStr(t[@"cover"]) ?: @"" };
    CLDVMCall(@"POST", @"/favorites", @{ @"track": track }, 0, ^(__unused id j, NSInteger c) { if (c != 200) CLDLog(@"music: API favourite → %ld", (long)c); });
}
// the sound through the API: a file (Range) or an HLS stream, written to `dest`; NO and the old way is tried
static void CLDVMFetch(NSString *vid, NSURL *dest, void (^done)(BOOL ok)) {
    CLDVMCall(@"GET", [NSString stringWithFormat:@"/resolve/%@?live=0", CLDVMEnc(vid)], nil, 0, ^(id j, NSInteger code) {
        NSString *url = CLDMStr(CLDMDict(j)[@"url"]);
        if (code != 200 || ![url hasPrefix:@"https://"]) { CLDLog(@"music: API link for %@ → %ld", vid, (long)code); done(NO); return; }
        static int told;
        if (told++ < 6) CLDLog(@"music: API link for %@ → %@%@", vid, [NSURL URLWithString:url].host ?: @"?", [CLDMDict(j)[@"hls"] boolValue] ? @" (HLS)" : @"");
        if ([CLDMDict(j)[@"hls"] boolValue]) CLDHLSTo(url, nil, dest, done);
        else CLDDownloadTo(url, nil, dest, done);
    });
}

void CLDMusicFetch(NSDictionary *t, NSURL *dest, void (^done)(BOOL ok)) {
    if (!dest) { done(NO); return; }
    NSString *vm = CLDMStr(t[@"vm"]);
    if (vm.length && !CLDMStr(t[@"oldWay"])) {   // 2.1.118: through the music API first, the old way if it fails
        NSMutableDictionary *again = [t mutableCopy];
        again[@"oldWay"] = @"1";
        CLDVMFetch(vm, dest, ^(BOOL ok) { if (ok) done(YES); else CLDMusicFetch(again, dest, done); });
        return;
    }
    NSString *sc = CLDMStr(t[@"sc"]), *yt = CLDMStr(t[@"yt"]);
    if (sc.length) { CLDSCFetch(sc, dest, done); return; }
    if (yt.length) { CLDYTFetch(yt, dest, done); return; }
    NSString *url = CLDMStr(t[@"url"]);
    if ([url hasPrefix:@"https://"] || [url hasPrefix:@"http://"]) { CLDDownloadTo(url, nil, dest, done); return; }
    done(NO);
}

#pragma mark - keeping tracks on the phone

static NSMutableSet<NSString *> *gSaving;
static void CLDKeepOffline(NSDictionary *t, void (^done)(BOOL ok)) {
    if (CLDMusicOfflineFile(t)) { if (done) done(YES); return; }
    NSString *key = CLDMusicTrackKey(t);
    if (!gSaving) gSaving = [NSMutableSet set];
    if (!key.length || [gSaving containsObject:key]) { if (done) done(NO); return; }
    [gSaving addObject:key];
    [NSNotificationCenter.defaultCenter postNotificationName:kLibChanged object:nil];
    CLDMusicFetch(t, CLDOfflineURL(t), ^(BOOL ok) {
        [gSaving removeObject:key];
        if (!ok) CLDLog(@"music: «%@» not kept offline", t[@"title"] ?: @"");
        [NSNotificationCenter.defaultCenter postNotificationName:kLibChanged object:nil];
        if (done) done(ok);
    });
}

static void CLDToast(UIViewController *host, NSString *text);
void CLDMusicTell(UIViewController *host, NSString *text) { CLDToast(host, text); }
static void CLDToast(UIViewController *host, NSString *text) {
    UIView *root = host.view.window ?: host.view;
    if (!root) return;
    UILabel *l = [UILabel new];
    l.text = [NSString stringWithFormat:@"   %@   ", text];
    l.font = [CLDTheme.shared bodyFontOfSize:14 weight:UIFontWeightSemibold];
    l.textColor = UIColor.whiteColor;
    l.backgroundColor = [UIColor colorWithWhite:0.1 alpha:0.92];
    l.layer.cornerRadius = 20;
    l.clipsToBounds = YES;
    l.textAlignment = NSTextAlignmentCenter;
    CGSize s = [l sizeThatFits:CGSizeMake(root.bounds.size.width - 40, 40)];
    l.frame = CGRectMake((root.bounds.size.width - MIN(s.width, root.bounds.size.width - 40)) / 2, root.safeAreaInsets.top + 12, MIN(s.width, root.bounds.size.width - 40), 40);
    l.alpha = 0;
    [root addSubview:l];
    [UIView animateWithDuration:0.25 animations:^{ l.alpha = 1; } completion:^(__unused BOOL f) {
        [UIView animateWithDuration:0.3 delay:1.8 options:0 animations:^{ l.alpha = 0; } completion:^(__unused BOOL g) { [l removeFromSuperview]; }];
    }];
}

#pragma mark - liked and recent (2.1.87: the reference's «Понравившиеся» — a like keeps the track on the phone)

BOOL CLDMusicLiked(NSDictionary *t) {
    NSString *k = CLDMusicTrackKey(t);
    if (!k.length) return NO;
    for (NSDictionary *l in CLDLib()) for (NSDictionary *x in l[@"tracks"]) if ([CLDMusicTrackKey(x) isEqualToString:k]) return YES;
    return NO;
}
static NSArray<NSDictionary *> *CLDLikedTracks(void) { return CLDLibAllTracks().reverseObjectEnumerator.allObjects; }   // newest first
void CLDMusicToggleLike(NSDictionary *t, UIViewController *host) {
    NSString *k = CLDMusicTrackKey(t);
    if (!k.length) return;
    if (CLDMusicLiked(t)) {
        NSURL *file = nil;
        for (NSMutableDictionary *l in CLDLib()) {
            NSMutableArray *ts = l[@"tracks"];
            for (NSInteger i = (NSInteger)ts.count - 1; i >= 0; i--) if ([CLDMusicTrackKey(ts[(NSUInteger)i]) isEqualToString:k]) {
                file = file ?: CLDMusicOfflineFile(ts[(NSUInteger)i]);
                [ts removeObjectAtIndex:(NSUInteger)i];
            }
        }
        if (file) [NSFileManager.defaultManager removeItemAtURL:file error:nil];
        CLDLibSave();
        CLDVMFavourite(t, NO);
        CLDToast(host, CLDL(@"Трек убран из твоей музыки"));
        return;
    }
    NSMutableDictionary *clean = [NSMutableDictionary dictionary];
    for (NSString *key in @[@"id", @"src", @"url", @"sc", @"yt", @"vm", @"title", @"artist", @"cover", @"dur"]) if (t[key]) clean[key] = t[key];
    if (!clean[@"id"]) clean[@"id"] = k;
    [CLDLib().firstObject[@"tracks"] addObject:clean];
    CLDLibSave();
    CLDVMFavourite(clean, YES);
    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
    CLDToast(host, CLDL(@"Трек в твоей музыке"));
    CLDKeepOffline(clean, nil);
}

static NSMutableArray<NSDictionary *> *gRecent;
static NSURL *CLDRecentFile(void) { return [CLDLibDir() URLByAppendingPathComponent:@"recent.json"]; }
static NSMutableArray<NSDictionary *> *CLDRecent(void) {
    if (gRecent) return gRecent;
    gRecent = [NSMutableArray array];
    NSData *d = [NSData dataWithContentsOfURL:CLDRecentFile()];
    for (id t in CLDMArr(d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil)) if (CLDMDict(t) && CLDMusicTrackKey(t).length) [gRecent addObject:t];
    return gRecent;
}
static void CLDRecentAdd(NSDictionary *t) {
    NSString *k = CLDMusicTrackKey(t);
    if (!k.length) return;
    NSMutableArray *r = CLDRecent();
    for (NSInteger i = (NSInteger)r.count - 1; i >= 0; i--) if ([CLDMusicTrackKey(r[(NSUInteger)i]) isEqualToString:k]) [r removeObjectAtIndex:(NSUInteger)i];
    NSMutableDictionary *clean = [NSMutableDictionary dictionary];
    for (NSString *key in @[@"id", @"src", @"url", @"sc", @"yt", @"title", @"artist", @"cover", @"dur"]) if ([t[key] isKindOfClass:NSString.class] || [t[key] isKindOfClass:NSNumber.class]) clean[key] = t[key];
    if (!clean[@"id"]) clean[@"id"] = k;
    [r insertObject:clean atIndex:0];
    while (r.count > 20) [r removeLastObject];
    [[NSJSONSerialization dataWithJSONObject:r options:0 error:nil] writeToURL:CLDRecentFile() atomically:YES];
    [NSNotificationCenter.defaultCenter postNotificationName:kLibChanged object:nil];
}
__attribute__((constructor)) static void CLDMusicRecentWatch(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        static NSString *last;
        [NSNotificationCenter.defaultCenter addObserverForName:kMusicChanged object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) {
            NSDictionary *now = CLDMusicNow();
            NSString *k = CLDMusicTrackKey(now);
            if (!k.length || [k isEqualToString:last ?: @""] || !CLDMusicIsPlaying()) return;
            last = k;
            CLDRecentAdd(now);
        }];
    });
}

#pragma mark - TikTok's sound

static NSString *CLDURLIn(id model, NSString *key) {
    id m = CLDSafeKV(model, key);
    for (NSString *lk in @[@"originURLList", @"URLList", @"urlList"]) {
        id list = CLDSafeKV(m, lk);
        if ([list isKindOfClass:NSArray.class]) for (id u in list) if ([u isKindOfClass:NSString.class] && [u hasPrefix:@"http"]) return u;
    }
    return nil;
}
static NSDictionary *CLDMusicTrackFromMusic(id music) {
    NSString *audio = CLDURLIn(music, @"playURL");
    if (!audio) return nil;
    id mid = CLDSafeKV(music, @"musicID") ?: CLDSafeKV(music, @"mid");
    NSString *key = [mid description].length ? [mid description] : [NSString stringWithFormat:@"%lx", (unsigned long)audio.hash];
    NSMutableDictionary *t = [@{ @"id": [@"tt:" stringByAppendingString:key], @"src": @"tt", @"url": audio,
                                 @"title": CLDMStr(CLDSafeKV(music, @"musicName")) ?: CLDL(@"Звук из TikTok"),
                                 @"artist": CLDMStr(CLDSafeKV(music, @"authorName")) ?: @"TikTok" } mutableCopy];
    NSString *cover = CLDURLIn(music, @"coverMedium") ?: CLDURLIn(music, @"coverLarge") ?: CLDURLIn(music, @"coverThumb");
    if (cover) t[@"cover"] = cover;
    id d = CLDSafeKV(music, @"duration");
    if ([d respondsToSelector:@selector(doubleValue)] && [d doubleValue] > 0) t[@"dur"] = d;
    return t;
}
// 25.12: the sharpest cover the sound has, for a banner across the whole screen
NSString *CLDMusicBigCover(id music) { return CLDURLIn(music, @"coverHd") ?: CLDURLIn(music, @"coverLarge") ?: CLDURLIn(music, @"coverMedium"); }
NSDictionary *CLDMusicTrackFromAweme(id aweme) { return CLDMusicTrackFromMusic(CLDSafeKV(aweme, @"music")); }
NSDictionary *CLDMusicTrackFromMusicModel(id music) { return music ? CLDMusicTrackFromMusic(music) : nil; }   // 2.1.133: the sound page

// 2.1.87: TikTok's own sound search (AWESearchMusicManager, what «Добавить звук» uses); the results are read from the
// manager's list once it says it is done.
static NSMutableSet *gTTBusy;
static void CLDTTSearch(NSString *q, void (^done)(NSArray<NSDictionary *> *tracks, BOOL failed)) {
    Class C = objc_getClass("AWESearchMusicManager");
    SEL plain = @selector(searchWithKeyword:searchSource:completion:), acc = @selector(acc_searchWithKeyword:searchSource:completion:);
    SEL sel = [C instancesRespondToSelector:plain] ? plain : [C instancesRespondToSelector:acc] ? acc : NULL;
    if (!C || !sel || !q.length) { CLDLog(@"music: TikTok search is not there"); done(@[], YES); return; }
    id m = [C new];
    if (!gTTBusy) gTTBusy = [NSMutableSet set];
    [gTTBusy addObject:m];
    __block BOOL over = NO;
    void (^finish)(void) = ^{
        if (over) return;
        over = YES;
        [gTTBusy removeObject:m];
        id raw = CLDSafeKV(m, @"dataList");
        NSArray *items = [raw isKindOfClass:NSArray.class] ? [raw copy] : @[];
        SEL un = @selector(acc_unwrapMusicModelsFromSearchModels:);
        if (items.count && ![items.firstObject respondsToSelector:@selector(musicName)] && [m respondsToSelector:un]) {
            id u = ((id (*)(id, SEL, id))objc_msgSend)(m, un, items);
            if ([u isKindOfClass:NSArray.class] && [u count]) items = u;
        }
        NSMutableArray *out = [NSMutableArray array];
        NSMutableSet *seen = [NSMutableSet set];
        for (id x in items) {
            id music = [x respondsToSelector:@selector(musicName)] ? x : (CLDSafeKV(x, @"music") ?: CLDSafeKV(x, @"musicModel"));
            NSDictionary *t = music ? CLDMusicTrackFromMusic(music) : nil;
            if (t && ![seen containsObject:t[@"id"]]) { [seen addObject:t[@"id"]]; [out addObject:t]; }
        }
        CLDLog(@"music: TikTok search → %lu tracks of %lu (%@)", (unsigned long)out.count, (unsigned long)items.count,
               items.count ? NSStringFromClass([items.firstObject class]) : @"empty");
        done(out, !items.count);
    };
    @try {
        ((void (*)(id, SEL, id, id, id))objc_msgSend)(m, sel, q, @"music_search", ^{ dispatch_async(dispatch_get_main_queue(), finish); });
    } @catch (NSException *ex) {
        CLDLog(@"music: TikTok search threw %@", ex.reason);
        finish();
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(15 * NSEC_PER_SEC)), dispatch_get_main_queue(), finish);
}

#pragma mark - «Для тебя» (the reference's: sounds near the ones you like and play, refreshed every 4 hours)

static NSArray<NSDictionary *> *gRecs;
static double gRecsAt;
static BOOL gRecsBusy;
static NSString *CLDRecWords(NSDictionary *t) {
    NSString *w = [[NSString stringWithFormat:@"%@ %@", CLDMStr(t[@"artist"]) ?: @"", CLDMStr(t[@"title"]) ?: @""]
                   stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    NSString *low = w.lowercaseString;
    if ([low containsString:@"original sound"] || [low containsString:@"оригинальный звук"] || [low containsString:@"tiktok"]) return nil;
    return w.length > 2 ? w : nil;
}
static void CLDRecsRun(NSArray<NSString *> *words, NSSet *skip, void (^done)(NSArray<NSDictionary *> *tracks)) {
    NSMutableArray *pool = [NSMutableArray array];
    __block NSUInteger left = words.count;
    for (NSString *w in words) CLDTTSearch(w, ^(NSArray<NSDictionary *> *tracks, __unused BOOL failed) {
        [pool addObjectsFromArray:tracks];
        if (--left) return;
        for (NSUInteger i = pool.count; i > 1; i--) [pool exchangeObjectAtIndex:i - 1 withObjectAtIndex:arc4random_uniform((uint32_t)i)];
        NSMutableArray *out = [NSMutableArray array];
        NSMutableSet *seen = [skip mutableCopy];
        for (NSDictionary *t in pool) {
            if ([seen containsObject:CLDMusicTrackKey(t)]) continue;
            [seen addObject:CLDMusicTrackKey(t)];
            [out addObject:t];
            if (out.count >= 24) break;
        }
        done(out);
    });
}
static void CLDRecsTikTok(NSArray<NSString *> *words, NSString *popular, NSSet *skip, void (^finish)(NSArray *)) {
    CLDRecsRun(words.count ? words : @[popular], skip, ^(NSArray<NSDictionary *> *tracks) {
        if (tracks.count || !words.count) { finish(tracks); return; }
        CLDRecsRun(@[popular], skip, finish);
    });
}
static NSArray *CLDRecsPick(NSArray *pool, NSSet *skip) {
    NSMutableArray *p = [pool mutableCopy];
    for (NSUInteger i = p.count; i > 1; i--) [p exchangeObjectAtIndex:i - 1 withObjectAtIndex:arc4random_uniform((uint32_t)i)];
    NSMutableArray *out = [NSMutableArray array];
    NSMutableSet *seen = [skip mutableCopy];
    for (NSDictionary *t in p) {
        NSString *k = [[NSString stringWithFormat:@"%@|%@", CLDMStr(t[@"artist"]) ?: @"", CLDMStr(t[@"title"]) ?: @""] lowercaseString];
        if ([seen containsObject:CLDMusicTrackKey(t)] || [seen containsObject:k]) continue;
        [seen addObject:CLDMusicTrackKey(t)];
        [seen addObject:k];
        [out addObject:t];
        if (out.count >= 24) break;
    }
    return out;
}
static void CLDRecsBuild(BOOL force, void (^done)(void)) {
    if (gRecsBusy) return;
    if (!force && gRecs.count && CFAbsoluteTimeGetCurrent() - gRecsAt < 4 * 3600) { done(); return; }
    gRecsBusy = YES;
    NSMutableArray *seeds = [NSMutableArray arrayWithArray:CLDLikedTracks()];
    [seeds addObjectsFromArray:CLDRecent()];
    for (NSUInteger i = seeds.count; i > 1; i--) [seeds exchangeObjectAtIndex:i - 1 withObjectAtIndex:arc4random_uniform((uint32_t)i)];
    NSMutableSet *skip = [NSMutableSet set];
    for (NSDictionary *t in CLDLikedTracks()) {
        [skip addObject:CLDMusicTrackKey(t)];
        [skip addObject:[[NSString stringWithFormat:@"%@|%@", CLDMStr(t[@"artist"]) ?: @"", CLDMStr(t[@"title"]) ?: @""] lowercaseString]];
    }
    NSMutableArray *ytSeeds = [NSMutableArray array], *words = [NSMutableArray array];
    for (NSDictionary *t in seeds) {
        if (CLDMStr(t[@"yt"]) && ![ytSeeds containsObject:t[@"yt"]]) { [ytSeeds addObject:t[@"yt"]]; [words addObject:@""]; }
        else { NSString *w = CLDRecWords(t); if (w && ![words containsObject:w]) { [words addObject:w]; [ytSeeds addObject:@""]; } }
        if (words.count >= 3) break;
    }
    NSString *lang = NSLocale.preferredLanguages.firstObject.lowercaseString ?: @"";
    NSString *popular = [lang hasPrefix:@"ru"] ? @"популярные песни" : [lang hasPrefix:@"uk"] ? @"популярні пісні" : @"top songs";
    void (^finish)(NSArray *) = ^(NSArray *out) { gRecsBusy = NO; gRecs = out; gRecsAt = out.count ? CFAbsoluteTimeGetCurrent() : 0; done(); };
    NSMutableArray *pool = [NSMutableArray array];
    NSMutableArray *ttWords = [NSMutableArray array];
    for (NSString *w in words) if (w.length) [ttWords addObject:w];
    void (^fallback)(void) = ^{
        if (pool.count) { finish(CLDRecsPick(pool, skip)); return; }
        CLDYTSearch(popular, ^(NSArray<NSDictionary *> *tracks, __unused BOOL failed) {
            if (tracks.count) { finish(CLDRecsPick(tracks, skip)); return; }
            CLDRecsTikTok(ttWords, popular, skip, finish);   // YouTube silent: TikTok's sounds
        });
    };
    // 2.1.118: the music API's own «for you» feed first (it changes every 10 minutes); the old way when it gives little
    void (^old)(void) = ^{
        if (!words.count) { fallback(); return; }
        __block NSUInteger left = words.count;
        void (^one)(NSArray *) = ^(NSArray *radio) {
            if (radio.count > 1) [pool addObjectsFromArray:[radio subarrayWithRange:NSMakeRange(1, radio.count - 1)]];
            if (--left == 0) fallback();
        };
        for (NSUInteger i = 0; i < words.count; i++) {
            NSString *vid = ytSeeds[i], *w = words[i];
            if (vid.length) { CLDYTRadio(vid, one); continue; }
            CLDYTSearch(w, ^(NSArray<NSDictionary *> *found, __unused BOOL failed) {
                NSString *first = CLDMStr(found.firstObject[@"yt"]);
                if (first) CLDYTRadio(first, one); else one(@[]);
            });
        }
    };
    CLDVMFeed(^(NSArray<NSDictionary *> *feed) {
        NSArray *picked = feed.count >= 6 ? CLDRecsPick(feed, skip) : nil;
        if (picked.count >= 6) { finish(picked); return; }
        old();
    });
}

#pragma mark - the lock screen

NSString *CLDMusicAuthor(NSDictionary *t);   // CLDProfileMusic.m (2.1.127)
static void CLDNowPlaying(void) {
    NSDictionary *t = CLDMusicNow();
    MPNowPlayingInfoCenter *c = MPNowPlayingInfoCenter.defaultCenter;
    if (!t) { c.nowPlayingInfo = nil; return; }
    double cur = 0, dur = 0;
    CLDMusicTimes(&cur, &dur);
    NSMutableDictionary *info = [@{ MPMediaItemPropertyTitle: CLDMStr(t[@"title"]) ?: @"",
                                    MPMediaItemPropertyArtist: CLDMusicAuthor(t) ?: @"SkyTok",   // 2.1.127: the author
                                    MPNowPlayingInfoPropertyElapsedPlaybackTime: @(cur),
                                    MPMediaItemPropertyPlaybackDuration: @(dur),
                                    MPNowPlayingInfoPropertyPlaybackRate: @(CLDMusicIsPlaying() ? 1 : 0) } mutableCopy];
    MPMediaItemArtwork *old = c.nowPlayingInfo[MPMediaItemPropertyArtwork];
    if (old && [c.nowPlayingInfo[MPMediaItemPropertyTitle] isEqual:info[MPMediaItemPropertyTitle]]) info[MPMediaItemPropertyArtwork] = old;
    c.nowPlayingInfo = info;
    if (@available(iOS 13.0, *)) c.playbackState = CLDMusicIsPlaying() ? MPNowPlayingPlaybackStatePlaying : MPNowPlayingPlaybackStatePaused;
    if (!old) CLDMusicCoverFor(t, ^(UIImage *img) {
        if (!img || ![CLDMusicNow()[@"id"] ?: @"" isEqual:t[@"id"] ?: @""]) return;
        NSMutableDictionary *i2 = [c.nowPlayingInfo mutableCopy] ?: [NSMutableDictionary dictionary];
        i2[MPMediaItemPropertyArtwork] = [[MPMediaItemArtwork alloc] initWithBoundsSize:img.size requestHandler:^UIImage *(__unused CGSize s) { return img; }];
        c.nowPlayingInfo = i2;
    });
}
static void CLDRemoteSetup(void) {
    static BOOL done;
    if (done) return;
    done = YES;
    MPRemoteCommandCenter *rc = MPRemoteCommandCenter.sharedCommandCenter;
    [rc.togglePlayPauseCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(__unused MPRemoteCommandEvent *e) { CLDMusicToggleNow(); return MPRemoteCommandHandlerStatusSuccess; }];
    [rc.playCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(__unused MPRemoteCommandEvent *e) { if (!CLDMusicIsPlaying()) CLDMusicToggleNow(); return MPRemoteCommandHandlerStatusSuccess; }];
    [rc.pauseCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(__unused MPRemoteCommandEvent *e) { if (CLDMusicIsPlaying()) CLDMusicToggleNow(); return MPRemoteCommandHandlerStatusSuccess; }];
    [rc.nextTrackCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(__unused MPRemoteCommandEvent *e) { CLDMusicStepNow(1); return MPRemoteCommandHandlerStatusSuccess; }];
    [rc.previousTrackCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(__unused MPRemoteCommandEvent *e) { CLDMusicStepNow(-1); return MPRemoteCommandHandlerStatusSuccess; }];
    [rc.changePlaybackPositionCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *e) {
        double cur = 0, dur = 0;
        CLDMusicTimes(&cur, &dur);
        if (dur > 0 && [e isKindOfClass:MPChangePlaybackPositionCommandEvent.class]) CLDMusicSeekNow(((MPChangePlaybackPositionCommandEvent *)e).positionTime / dur);
        return MPRemoteCommandHandlerStatusSuccess;
    }];
    static CFAbsoluteTime last;
    [NSNotificationCenter.defaultCenter addObserverForName:kMusicChanged object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n) {
        CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
        if (now - last < 0.9 && CLDMusicIsPlaying()) return;   // the progress is told twice a second; once is enough
        last = now;
        CLDNowPlaying();
        // 2.1.80 (owner: «когда вырубаешь музыку, в Dynamic Island она остаётся»): stopped and still stopped 3 s later — gone
        if (!CLDMusicIsPlaying() && !CLDMusicIsLoading()) {
            static NSUInteger gen;
            NSUInteger mine = ++gen;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                if (mine != gen || CLDMusicIsPlaying()) return;
                MPNowPlayingInfoCenter.defaultCenter.nowPlayingInfo = nil;
                if (@available(iOS 13.0, *)) MPNowPlayingInfoCenter.defaultCenter.playbackState = MPNowPlayingPlaybackStateStopped;
            });
        }
    }];
}

#pragma mark - pieces of the music tab (25.12: sizes, colours and movement are the reference's, CLDTune)

// A cover: a tile of the page's colour with a note in it, the picture over it. The track that is on is shaded, with its state;
// a big cover of a track kept on the phone has a mark in the corner, one that is being kept a turning shape.
@interface CLDMCover : UIView
- (instancetype)initWithSide:(CGFloat)side radius:(CGFloat)radius;
@property (nonatomic) BOOL plain;     // the picture alone, without the track's state
- (void)show:(NSDictionary *)t look:(CLDTuneLook *)k;
@end
static BOOL CLDMIsNow(NSDictionary *t) { return t && [CLDMusicTrackKey(CLDMusicNow()) isEqualToString:CLDMusicTrackKey(t)]; }
@implementation CLDMCover {
    CGFloat _side;
    UIImageView *_note, *_art, *_sign, *_kept;
    UIView *_shade, *_dot;
    CLDShapeSpinner *_wait, *_saving;
    NSString *_shown;
}
- (instancetype)initWithSide:(CGFloat)side radius:(CGFloat)radius {
    if (!(self = [super initWithFrame:CGRectMake(0, 0, side, side)])) return nil;
    _side = side;
    self.userInteractionEnabled = NO;
    self.clipsToBounds = YES;
    self.layer.cornerRadius = radius;
    CGFloat n = MAX(20, side / 3), mid = side / 2;
    _note = [[UIImageView alloc] initWithImage:[UIImage cld_glyph:@"music_note" box:n]];
    _note.frame = CGRectMake(mid - n / 2, mid - n / 2, n, n);
    _art = [[UIImageView alloc] initWithFrame:self.bounds];
    _art.contentMode = UIViewContentModeScaleAspectFill;
    _art.clipsToBounds = YES;
    for (UIView *v in @[_note, _art]) [self addSubview:v];
    return self;
}
- (void)show:(NSDictionary *)t look:(CLDTuneLook *)k {
    self.backgroundColor = k.tile;
    _note.tintColor = [k.ink colorWithAlphaComponent:0.4];
    NSString *cover = CLDMStr(t[@"cover"]) ?: @"";
    if (![cover isEqualToString:_shown ?: @"-"]) {
        _shown = [cover copy];
        _art.image = nil;
        __weak CLDMCover *ws = self;
        if (cover.length) CLDMusicCoverFor(t, ^(UIImage *img) {
            CLDMCover *s = ws;
            if (s && img && [s->_shown isEqualToString:cover]) s->_art.image = img;
        });
    }
    if (!self.plain) [self state:t];
}
- (void)state:(NSDictionary *)t {
    BOOL now = CLDMIsNow(t), busy = now && CLDMusicIsBusy();
    CGFloat s = MAX(22, _side / 4), mid = _side / 2;
    if (now && !_shade) {
        _shade = [[UIView alloc] initWithFrame:self.bounds];
        _shade.backgroundColor = [UIColor colorWithWhite:0 alpha:0x66 / 255.0];
        _sign = [[UIImageView alloc] initWithFrame:CGRectMake(mid - s / 2, mid - s / 2, s, s)];
        _sign.tintColor = UIColor.whiteColor;
        [_shade addSubview:_sign];
        [self addSubview:_shade];
    }
    _shade.hidden = !now;
    if (now) _sign.image = [UIImage cld_glyph:CLDMusicIsPlaying() ? @"graphic_eq" : @"pause_fill" box:s];
    _sign.hidden = busy;
    if (busy && !_wait) { _wait = [[CLDShapeSpinner alloc] initWithFrame:_sign.frame]; _wait.color = UIColor.whiteColor; [_shade addSubview:_wait]; }
    if (!busy) { [_wait removeFromSuperview]; _wait = nil; }
    BOOL saving = !now && [gSaving containsObject:CLDMusicTrackKey(t)];
    if (saving && !_saving) {
        _saving = [[CLDShapeSpinner alloc] initWithFrame:CGRectMake(_side - 6 - 18, _side - 6 - 18, 18, 18)];
        _saving.color = UIColor.whiteColor;
        [self addSubview:_saving];
    }
    if (!saving) { [_saving removeFromSuperview]; _saving = nil; }
    BOOL kept = !saving && _side >= 100 && CLDMusicOfflineFile(t) != nil;
    if (kept && !_dot) {
        _dot = [[UIView alloc] initWithFrame:CGRectMake(_side - 8 - 24, _side - 8 - 24, 24, 24)];
        _dot.backgroundColor = [UIColor colorWithWhite:0 alpha:0x88 / 255.0];
        _dot.layer.cornerRadius = 12;
        _kept = [[UIImageView alloc] initWithImage:[UIImage cld_glyph:@"download" box:16]];
        _kept.tintColor = UIColor.whiteColor;
        _kept.frame = CGRectMake(4, 4, 16, 16);
        [_dot addSubview:_kept];
        [self addSubview:_dot];
    }
    _dot.hidden = !kept;
}
@end

static NSString *CLDMTitle(NSDictionary *t) { return CLDMStr(t[@"title"]).length ? t[@"title"] : CLDL(@"Без названия"); }
static UILabel *CLDMText(CGFloat size, UIFontWeight weight) {
    UILabel *l = [UILabel new];
    l.font = CLDMusicFont(size, weight);
    return l;
}

// The list answers a finger at once, and a pull that begins on a button still scrolls it.
@interface CLDMTable : UITableView
@end
@implementation CLDMTable
- (BOOL)touchesShouldCancelInContentView:(__unused UIView *)v { return YES; }
@end
@interface CLDMStrip : UICollectionView
@end
@implementation CLDMStrip
- (BOOL)touchesShouldCancelInContentView:(__unused UIView *)v { return YES; }
@end

// a track: cover, name, «artist · 0:22», a heart; a piece of the card the whole list makes (corners 20 at its ends, 4 between,
// 20 all round while held)
@interface CLDMusicRow : UITableViewCell
@property (nonatomic, copy) void (^onHeart)(void);
- (void)fill:(NSDictionary *)t first:(BOOL)first last:(BOOL)last look:(CLDTuneLook *)k;
@end
@implementation CLDMusicRow {
    CLDTuneTile *_plate;
    CLDMCover *_art;
    UILabel *_title, *_sub;
    CLDTuneButton *_heart;
}
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)rid {
    if (!(self = [super initWithStyle:style reuseIdentifier:rid])) return nil;
    self.backgroundColor = UIColor.clearColor;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    _plate = [CLDTuneTile new];
    _plate.held = 20;
    _art = [[CLDMCover alloc] initWithSide:52 radius:12];
    _title = CLDMText(16, UIFontWeightMedium);
    _sub = CLDMText(13, UIFontWeightRegular);
    _heart = [[CLDTuneButton alloc] initWithIcon:24 glyph:@"favorite" label:CLDL(@"Нравится")];
    __weak CLDMusicRow *ws = self;
    __weak CLDTuneButton *wh = _heart;
    _heart.onTap = ^{ CLDHapticLight(); if (ws.onHeart) ws.onHeart(); if (wh) CLDTunePop(wh); };
    for (UIView *v in @[_plate, _art, _title, _sub, _heart]) [self.contentView addSubview:v];
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.contentView.bounds.size.width, x = 26 + 52 + 14, w = MAX(0, W - x - 16 - 4 - 48);
    _plate.frame = CGRectMake(16, 0, W - 32, 68);
    _art.frame = CGRectMake(26, 8, 52, 52);
    _heart.frame = CGRectMake(W - 16 - 4 - 48, 10, 48, 48);
    _title.frame = CGRectMake(x, 34 - 20, w, 22);
    _sub.frame = CGRectMake(x, 34 + 3, w, 17);
}
- (void)fill:(NSDictionary *)t first:(BOOL)first last:(BOOL)last look:(CLDTuneLook *)k {
    BOOL now = CLDMIsNow(t), liked = CLDMusicLiked(t);
    CGFloat a = first ? 20 : 4, b = last ? 20 : 4;
    _plate.corners = (CLDTuneCorners){ a, a, b, b };
    _plate.fill = now ? CLDTuneMix(k.surface, k.primary, 0.18) : k.surface;
    _plate.ripple = [k.ink colorWithAlphaComponent:0.12];
    _title.text = CLDMTitle(t);
    _title.textColor = now ? k.primary : k.ink;
    NSMutableArray *bits = [NSMutableArray array];
    if (CLDMStr(t[@"artist"]).length) [bits addObject:t[@"artist"]];
    if ([t[@"dur"] respondsToSelector:@selector(doubleValue)] && [t[@"dur"] doubleValue] > 0) [bits addObject:CLDMDuration([t[@"dur"] doubleValue])];
    _sub.text = [bits componentsJoinedByString:@" · "];
    _sub.textColor = k.soft;
    _heart.glyph = liked ? @"favorite_fill" : @"favorite";
    [_heart setFill:nil ink:liked ? k.primary : k.soft];
    _heart.accessibilityTraits = liked ? UIAccessibilityTraitButton | UIAccessibilityTraitSelected : UIAccessibilityTraitButton;
    [_art show:t look:k];
}
- (void)touchesBegan:(NSSet<UITouch *> *)t withEvent:(UIEvent *)e { [_plate press:YES at:[t.anyObject locationInView:_plate]]; [super touchesBegan:t withEvent:e]; }
- (void)touchesEnded:(NSSet<UITouch *> *)t withEvent:(UIEvent *)e { [_plate press:NO at:CGPointZero]; [super touchesEnded:t withEvent:e]; }
- (void)touchesCancelled:(NSSet<UITouch *> *)t withEvent:(UIEvent *)e { [_plate press:NO at:CGPointZero]; [super touchesCancelled:t withEvent:e]; }
@end

// a shelf of covers («Недавно играло», «Для тебя»)
@interface CLDMusicTile : UICollectionViewCell
- (void)fill:(NSDictionary *)t look:(CLDTuneLook *)k;
@end
@implementation CLDMusicTile {
    CLDMCover *_art;
    UILabel *_title, *_sub;
}
- (instancetype)initWithFrame:(CGRect)f {
    if (!(self = [super initWithFrame:f])) return nil;
    _art = [[CLDMCover alloc] initWithSide:160 radius:24];
    _title = CLDMText(15, UIFontWeightMedium);
    _sub = CLDMText(13, UIFontWeightRegular);
    for (UIView *v in @[_art, _title, _sub]) [self.contentView addSubview:v];
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    _title.frame = CGRectMake(4, 168, 152, 20);
    _sub.frame = CGRectMake(4, 188, 152, 17);
}
- (void)fill:(NSDictionary *)t look:(CLDTuneLook *)k {
    _title.text = CLDMTitle(t);
    _title.textColor = CLDMIsNow(t) ? k.primary : k.ink;
    _sub.text = CLDMStr(t[@"artist"]) ?: @"";
    _sub.textColor = k.soft;
    self.accessibilityLabel = _sub.text.length ? [NSString stringWithFormat:@"%@, %@", _title.text, _sub.text] : _title.text;
    [_art show:t look:k];
}
- (void)touchesBegan:(NSSet<UITouch *> *)t withEvent:(UIEvent *)e { CLDTuneSink(self.contentView, YES); [super touchesBegan:t withEvent:e]; }
- (void)touchesEnded:(NSSet<UITouch *> *)t withEvent:(UIEvent *)e { CLDTuneSink(self.contentView, NO); [super touchesEnded:t withEvent:e]; }
- (void)touchesCancelled:(NSSet<UITouch *> *)t withEvent:(UIEvent *)e { CLDTuneSink(self.contentView, NO); [super touchesCancelled:t withEvent:e]; }
@end

@interface CLDMusicShelf : UITableViewCell <UICollectionViewDataSource, UICollectionViewDelegate>
@property (nonatomic, copy, readonly) NSArray<NSDictionary *> *tracks;
@property (nonatomic, copy) void (^onPick)(NSArray<NSDictionary *> *tracks, NSInteger i);
- (void)show:(NSArray<NSDictionary *> *)tracks look:(CLDTuneLook *)k;
@end
@implementation CLDMusicShelf {
    CLDMStrip *_cv;
    CLDTuneLook *_look;
}
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)rid {
    if (!(self = [super initWithStyle:style reuseIdentifier:rid])) return nil;
    self.backgroundColor = UIColor.clearColor;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    UICollectionViewFlowLayout *l = [UICollectionViewFlowLayout new];
    l.scrollDirection = UICollectionViewScrollDirectionHorizontal;
    l.itemSize = CGSizeMake(160, 205);
    l.minimumLineSpacing = 12;
    l.sectionInset = UIEdgeInsetsMake(0, 16, 0, 16);
    _cv = [[CLDMStrip alloc] initWithFrame:CGRectZero collectionViewLayout:l];
    _cv.backgroundColor = UIColor.clearColor;
    _cv.showsHorizontalScrollIndicator = NO;
    _cv.delaysContentTouches = NO;
    _cv.dataSource = self;
    _cv.delegate = self;
    [_cv registerClass:CLDMusicTile.class forCellWithReuseIdentifier:@"t"];
    [self.contentView addSubview:_cv];
    return self;
}
// the same tracks: only what is seen is painted anew, the shelf stays where it was scrolled to
- (void)show:(NSArray<NSDictionary *> *)tracks look:(CLDTuneLook *)k {
    BOOL same = [[_tracks valueForKey:@"id"] isEqual:[tracks valueForKey:@"id"]];
    _tracks = [tracks copy];
    _look = k;
    if (!same) { [_cv reloadData]; return; }
    for (NSIndexPath *ip in _cv.indexPathsForVisibleItems)
        if ((NSUInteger)ip.item < _tracks.count) [(CLDMusicTile *)[_cv cellForItemAtIndexPath:ip] fill:_tracks[(NSUInteger)ip.item] look:k];
}
- (void)layoutSubviews { [super layoutSubviews]; _cv.frame = self.contentView.bounds; }
- (NSInteger)collectionView:(__unused UICollectionView *)cv numberOfItemsInSection:(__unused NSInteger)s { return (NSInteger)_tracks.count; }
- (UICollectionViewCell *)collectionView:(UICollectionView *)cv cellForItemAtIndexPath:(NSIndexPath *)ip {
    CLDMusicTile *c = [cv dequeueReusableCellWithReuseIdentifier:@"t" forIndexPath:ip];
    [c fill:_tracks[(NSUInteger)ip.item] look:_look];
    return c;
}
- (void)collectionView:(__unused UICollectionView *)cv didSelectItemAtIndexPath:(NSIndexPath *)ip { if (self.onPick) self.onPick(_tracks, ip.item); }
@end

// The mini player over the tab bar, only on the music's pages: 68 high, corners 16, the cover, the words, play and next, the
// line of what is played. It rises from under its own height when a track comes (280 ms) and is gone with the track.
@interface CLDMusicMini : UIControl
- (void)wear:(CLDTuneLook *)k;
@end
NSString *CLDMusicTrouble(void);             // CLDProfileMusic.m (22.12)
NSString *CLDMusicAuthor(NSDictionary *t);   // CLDProfileMusic.m (2.1.127)
@implementation CLDMusicMini {
    UIView *_card;
    CLDMCover *_art;
    UILabel *_title, *_sub;
    CLDTuneButton *_play, *_next;
    CLDTuneLine *_line;
    CLDTuneLook *_look;
    NSTimer *_tick;
}
- (instancetype)initWithFrame:(CGRect)f {
    if (!(self = [super initWithFrame:f])) return nil;
    _card = [UIView new];
    _card.userInteractionEnabled = NO;
    _card.layer.cornerRadius = 16;
    _card.layer.shadowColor = UIColor.blackColor.CGColor;
    _card.layer.shadowRadius = 3;
    _card.layer.shadowOffset = CGSizeMake(0, 1);
    _art = [[CLDMCover alloc] initWithSide:48 radius:12];
    _art.plain = YES;                        // its state is on the button
    _title = CLDMText(16, UIFontWeightMedium);
    _sub = CLDMText(14, UIFontWeightRegular);
    _play = [[CLDTuneButton alloc] initWithIcon:28 glyph:@"play_arrow_fill" label:CLDL(@"Слушать")];
    _play.onTap = ^{ CLDHapticLight(); CLDMusicToggleNow(); };
    _next = [[CLDTuneButton alloc] initWithIcon:26 glyph:@"skip_next_fill" label:CLDL(@"Следующий")];
    _next.onTap = ^{ CLDHapticLight(); CLDMusicStepNow(1); };
    _line = [CLDTuneLine new];
    for (UIView *v in @[_card, _art, _title, _sub, _play, _next, _line]) [self addSubview:v];
    self.hidden = YES;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:kMusicChanged object:nil];
    [self wear:[CLDTuneLook now]];
    return self;
}
- (void)dealloc { [_tick invalidate]; [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (void)wear:(CLDTuneLook *)k {
    _look = k;
    BOOL glass = CLDTheme.shared.design == CLDDesignGlass;
    _card.backgroundColor = k.highest;
    if (glass) CLDGlassCoatOf(_card, 16, k.highest, 0.72);
    _card.layer.shadowOpacity = CLDThemeTextIsLight() ? 0.3 : 0.12;
    _title.textColor = k.ink;
    _sub.textColor = k.soft;
    [_play setFill:nil ink:k.ink];
    [_next setFill:nil ink:k.ink];
    _line.on = k.primary; _line.off = k.tonal;
    [self refresh];
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    [_tick invalidate];
    _tick = nil;
    if (!self.window) return;
    __weak CLDMusicMini *ws = self;
    _tick = [NSTimer scheduledTimerWithTimeInterval:0.5 repeats:YES block:^(__unused NSTimer *tm) { [ws showProgress]; }];
    [self showProgress];
}
- (void)showProgress {
    double cur = 0, dur = 0;
    CLDMusicTimes(&cur, &dur);
    _line.progress = dur > 0 && isfinite(cur) ? cur / dur : 0;
}
- (void)setHighlighted:(BOOL)h { if (h != self.highlighted) CLDTuneTouch(self, h); [super setHighlighted:h]; }
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width, x = 8 + 48 + 12, w = MAX(0, W - 4 - 96 - x);
    _card.frame = self.bounds;
    _art.frame = CGRectMake(8, 6, 48, 48);
    _play.frame = CGRectMake(W - 4 - 96, 6, 48, 48);
    _next.frame = CGRectMake(W - 4 - 48, 6, 48, 48);
    _title.frame = CGRectMake(x, 30 - 21, w, 22);
    _sub.frame = CGRectMake(x, 30 + 2, w, 18);
    _line.frame = CGRectMake(0, 60, W, 4);
}
- (void)refresh {
    NSDictionary *t = CLDMusicNow();
    BOOL was = !self.hidden;
    if (was != (t != nil)) {
        self.hidden = t == nil;
        [self.superview setNeedsLayout];
        if (t && self.window) { [self.superview layoutIfNeeded]; CLDTuneRise(self); }
    }
    if (!t) return;
    BOOL busy = CLDMusicIsBusy(), on = CLDMusicIsPlaying() || busy;
    _play.glyph = on ? @"pause_fill" : @"play_arrow_fill";
    _play.accessibilityLabel = on ? CLDL(@"Пауза") : CLDL(@"Слушать");
    _play.loading = busy;
    _title.text = CLDMTitle(t);
    NSString *trouble = CLDMusicTrouble();   // why it does not play stands in the artist's place
    _sub.text = trouble.length ? trouble : CLDMusicAuthor(t) ?: @"";
    [_art show:t look:_look];
    [self showProgress];
}
@end

#pragma mark - your own files (2.1.134)

// 2.1.134 (owner 10.12, Saved 320549: «добавь добавление своей музыки в скайток плеер, с телефона просто файл выбираешь и
// всё, только сделай красиво»): audio files picked in «Файлы» (several at once) go into «Понравившиеся» on the phone. Each is
// copied next to the kept tracks; the title, artist, length and cover come from the file's own tags (the file's name when
// it has no title). The cover lies in covers/ as «skyfile:<name>», read from there by the player.
static NSURL *CLDCoversDir(void) {
    NSURL *d = [CLDLibDir() URLByAppendingPathComponent:@"covers" isDirectory:YES];
    [NSFileManager.defaultManager createDirectoryAtURL:d withIntermediateDirectories:YES attributes:nil error:nil];
    return d;
}
UIImage *CLDMusicLocalCover(NSString *ref) {
    if (![ref isKindOfClass:NSString.class] || ![ref hasPrefix:@"skyfile:"]) return nil;
    NSString *name = [ref substringFromIndex:8].lastPathComponent;
    return name.length ? [UIImage imageWithContentsOfFile:[CLDCoversDir() URLByAppendingPathComponent:name].path] : nil;
}
static NSDictionary *CLDImportFile(NSURL *src) {
    AVURLAsset *a = [AVURLAsset URLAssetWithURL:src options:nil];
    double dur = CMTimeGetSeconds(a.duration);
    if (!(dur > 0.5) || ![a tracksWithMediaType:AVMediaTypeAudio].count) return nil;
    NSString *title = nil, *artist = nil;
    UIImage *art = nil;
    for (AVMetadataItem *m in a.commonMetadata) {
        if ([m.commonKey isEqualToString:AVMetadataCommonKeyTitle] && m.stringValue.length) title = m.stringValue;
        else if ([m.commonKey isEqualToString:AVMetadataCommonKeyArtist] && m.stringValue.length) artist = m.stringValue;
        else if ([m.commonKey isEqualToString:AVMetadataCommonKeyArtwork] && !art) art = m.dataValue.length ? [UIImage imageWithData:m.dataValue] : nil;
    }
    if (!title.length) title = src.lastPathComponent.stringByDeletingPathExtension ?: CLDL(@"Мой трек");
    if (title.length > 120) title = [title substringToIndex:120];
    NSString *tid = [@"file-" stringByAppendingString:[[NSUUID UUID].UUIDString.lowercaseString substringToIndex:13]];
    NSMutableDictionary *t = [@{ @"id": tid, @"src": @"file", @"title": title, @"dur": @(round(dur)) } mutableCopy];
    if (artist.length) t[@"artist"] = artist.length > 120 ? [artist substringToIndex:120] : artist;
    NSURL *dest = CLDOfflineURL(t);
    [NSFileManager.defaultManager removeItemAtURL:dest error:nil];
    if (![NSFileManager.defaultManager copyItemAtURL:src toURL:dest error:nil]) return nil;
    if (art) {
        CGFloat side = 600, k = MIN(1, side / MAX(art.size.width, art.size.height));
        UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(round(art.size.width * k), round(art.size.height * k))];
        UIImage *small = [r imageWithActions:^(__unused UIGraphicsImageRendererContext *c) { [art drawInRect:CGRectMake(0, 0, round(art.size.width * k), round(art.size.height * k))]; }];
        NSString *name = [tid stringByAppendingString:@".jpg"];
        if ([UIImageJPEGRepresentation(small, 0.86) writeToURL:[CLDCoversDir() URLByAppendingPathComponent:name] atomically:YES])
            t[@"cover"] = [@"skyfile:" stringByAppendingString:name];
    }
    return t;
}
@interface CLDMusicImport : NSObject <UIDocumentPickerDelegate>
@property (nonatomic, weak) UIViewController *host;
@end
static CLDMusicImport *gImport;
@implementation CLDMusicImport
- (void)documentPickerWasCancelled:(__unused UIDocumentPickerViewController *)c { gImport = nil; }
- (void)documentPicker:(__unused UIDocumentPickerViewController *)c didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    UIViewController *host = self.host;
    gImport = nil;
    if (!urls.count) return;
    CLDToast(host, urls.count > 1 ? CLDL(@"Добавляю треки…") : CLDL(@"Добавляю трек…"));
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSMutableArray *added = [NSMutableArray array];
        for (NSURL *u in urls) {
            BOOL scoped = [u startAccessingSecurityScopedResource];
            NSDictionary *t = CLDImportFile(u);
            if (scoped) [u stopAccessingSecurityScopedResource];
            if (t) [added addObject:t];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            CLDLog(@"music: %lu of %lu own files added", (unsigned long)added.count, (unsigned long)urls.count);
            if (!added.count) { CLDToast(host, CLDL(@"Файл не открылся: нужен звук (MP3, M4A, WAV, FLAC)")); return; }
            [CLDLib().firstObject[@"tracks"] addObjectsFromArray:added];
            CLDLibSave();
            [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
            CLDToast(host, added.count == 1 ? CLDL(@"Трек в твоей музыке")
                                            : [NSString stringWithFormat:@"%@: %lu", CLDL(@"Добавлено треков"), (unsigned long)added.count]);
        });
    });
}
@end
static void CLDMusicImportFiles(UIViewController *host) {
    if (!host) return;
    [[UISelectionFeedbackGenerator new] selectionChanged];
    UIDocumentPickerViewController *p = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeAudio] asCopy:YES];
    p.allowsMultipleSelection = YES;
    gImport = [CLDMusicImport new];
    gImport.host = host;
    p.delegate = gImport;
    [CLDPickerHost present:p from:host];
}
#pragma mark - what both music pages have

// The page: one list, its head scrolling with it (the title in a 64 row under the status bar), the mini player over its foot.
@interface CLDMusicListVC : UIViewController <UITableViewDataSource, UITableViewDelegate> {
    CLDMTable *_table;
    UIView *_head;
    UILabel *_big;
    CLDTuneIcon *_back, *_add;
    CLDMusicMini *_mini;
    CLDTuneLook *_look;
    NSString *_drawn;      // the track and the state the list was last painted for
}
@property (nonatomic) BOOL inTab;
@property (nonatomic) CGFloat bottomRoom;
- (void)wear;                       // the colours of the design now chosen
- (void)freshen;                    // what is seen, painted anew in place
- (CGFloat)headFrom:(CGFloat)y width:(CGFloat)W;    // lays out what stands under the title, gives its foot
- (UITableViewCell *)note:(NSString *)text;
- (UITableViewCell *)waiting;
- (CGFloat)noteHeight:(NSString *)text;
- (CGRect)column;
- (void)home;                       // to the list's head
@end
@implementation CLDMusicListVC
- (void)viewDidLoad {
    [super viewDidLoad];
    _look = [CLDTuneLook now];
    _table = [[CLDMTable alloc] initWithFrame:self.view.bounds style:UITableViewStylePlain];
    _table.backgroundColor = UIColor.clearColor;
    _table.separatorStyle = UITableViewCellSeparatorStyleNone;
    _table.showsVerticalScrollIndicator = NO;
    _table.delaysContentTouches = NO;
    _table.dataSource = self;
    _table.delegate = self;
    _table.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    if (@available(iOS 15.0, *)) _table.sectionHeaderTopPadding = 0;
    [_table registerClass:CLDMusicRow.class forCellReuseIdentifier:@"r"];
    [self.view addSubview:_table];
    _head = [UIView new];
    [_table addSubview:_head];
    _big = CLDMText(32, UIFontWeightBold);
    _big.accessibilityTraits = UIAccessibilityTraitHeader;
    __weak CLDMusicListVC *ws = self;
    _back = [[CLDTuneIcon alloc] initWithIcon:24 glyph:@"arrow_back" label:CLDL(@"Назад")];
    _back.onTap = ^{ CLDHapticSelect(); [ws goBack]; };
    _add = [[CLDTuneIcon alloc] initWithIcon:24 glyph:@"add" label:CLDL(@"Добавить с телефона")];   // 2.1.134: own files from the phone
    _add.onTap = ^{ CLDMusicImportFiles(ws); };
    for (UIView *v in @[_big, _back, _add]) [_head addSubview:v];
    _mini = [CLDMusicMini new];
    [_mini addTarget:self action:@selector(full) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_mini];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(libChanged) name:kLibChanged object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(nowChanged) name:kMusicChanged object:nil];
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (void)viewWillAppear:(BOOL)a {
    [super viewWillAppear:a];
    [self.navigationController setNavigationBarHidden:YES animated:a];
    [self wear];
    [_table reloadData];
}
- (void)wear {
    _look = [CLDTuneLook now];
    self.view.backgroundColor = _look.ground;
    _big.textColor = _look.ink;
    _back.ink = _add.ink = _look.ink;
    [_mini wear:_look];
}
- (void)goBack {
    UINavigationController *nav = self.navigationController;
    [self.view endEditing:YES];
    if (nav.viewControllers.count > 1) [nav popViewControllerAnimated:YES];
    else if (!self.inTab) [(nav ?: (UIViewController *)self) dismissViewControllerAnimated:YES completion:nil];
}
- (void)full { [self.view endEditing:YES]; CLDMusicOpenFull(self); }
- (void)home { [_table setContentOffset:CGPointMake(0, -_table.contentInset.top) animated:YES]; }
- (void)libChanged { [_table reloadData]; }
- (void)freshen {}
- (void)nowChanged {
    NSString *k = [NSString stringWithFormat:@"%@ %d %d", CLDMusicTrackKey(CLDMusicNow()), CLDMusicIsPlaying(), CLDMusicIsBusy()];
    if ([k isEqualToString:_drawn ?: @""]) return;
    _drawn = k;
    [self freshen];
}
// 24.12 (iPad): the page is a column in the middle of a wide screen; a finger beside it still scrolls the list
- (CGRect)column {
    CGFloat w = self.view.bounds.size.width, x = MAX(0, CLDPageSide(w, 16) - 16);
    return CGRectMake(x, 0, w - x * 2, self.view.bounds.size.height);
}
- (CGFloat)headFrom:(CGFloat)y width:(__unused CGFloat)W { return y; }
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect b = self.view.bounds, col = [self column];
    if (col.origin.x > 0 && _table.panGestureRecognizer.view != self.view) [self.view addGestureRecognizer:_table.panGestureRecognizer];
    // 2.1.126 (owner 10.12: «надпись «Музыка» ниже сделай, а то она под часами»): the screen's own top inset can still be 0 when
    // it is laid out over the tab bar; the window's (the status bar and the island) is the floor
    CGFloat top = self.view.safeAreaInsets.top;
    UIWindow *win = self.view.window;
    if (!win) for (UIWindow *w in UIApplication.sharedApplication.windows) if (w.isKeyWindow) { win = w; break; }
    CGFloat y = MAX(top, win.safeAreaInsets.top) + 4, W = col.size.width;
    BOOL nested = !_back.hidden;
    _back.frame = CGRectMake(8, y + 8, 48, 48);
    _add.frame = CGRectMake(W - 8 - 48, y + 8, 48, 48);
    CGFloat x = nested ? 60 : 20;
    _big.frame = CGRectMake(x, y, MAX(0, W - 56 - x), 64);
    CGFloat H = [self headFrom:y + 64 width:W];
    BOOL turned = _table.frame.size.width > 0 && fabs(_table.frame.size.width - W) > 0.5;
    _table.frame = CGRectMake(col.origin.x, 0, W, b.size.height);
    _head.frame = CGRectMake(0, -H, W, H);
    CGFloat room = self.inTab ? self.bottomRoom : self.view.safeAreaInsets.bottom;
    UIEdgeInsets in = UIEdgeInsetsMake(H, 0, room + (_mini.hidden ? 24 : 96), 0);
    if (!UIEdgeInsetsEqualToEdgeInsets(_table.contentInset, in)) {
        BOOL atTop = _table.contentOffset.y <= -_table.contentInset.top + 1;
        _table.contentInset = in;
        if (atTop) _table.contentOffset = CGPointMake(0, -H);
    }
    if (turned) [_table reloadData];   // its cards are measured by the list's width
    // by its middle and size: the scale of a press stays whole
    _mini.bounds = CGRectMake(0, 0, W - 24, 68);
    _mini.center = CGPointMake(CGRectGetMidX(col), b.size.height - room - 8 - 34);
}
- (UITableViewCell *)bare {
    UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    c.backgroundColor = UIColor.clearColor;
    c.selectionStyle = UITableViewCellSelectionStyleNone;
    return c;
}
- (UILabel *)noteLabel:(NSString *)text {
    UILabel *l = CLDMText(15, UIFontWeightRegular);
    l.text = text;
    l.numberOfLines = 0;
    l.textAlignment = NSTextAlignmentCenter;
    l.textColor = _look.soft;
    CGFloat w = MAX(0, _table.bounds.size.width - 48);
    l.frame = CGRectMake(24, 24, w, ceil([l sizeThatFits:CGSizeMake(w, 600)].height));
    return l;
}
- (UITableViewCell *)note:(NSString *)text { UITableViewCell *c = [self bare]; [c.contentView addSubview:[self noteLabel:text]]; return c; }
- (CGFloat)noteHeight:(NSString *)text { return [self noteLabel:text].frame.size.height + 48; }
- (UITableViewCell *)waiting {
    UITableViewCell *c = [self bare];
    CLDShapeSpinner *s = [[CLDShapeSpinner alloc] initWithFrame:CGRectMake((_table.bounds.size.width - 48) / 2, 32, 48, 48)];
    s.color = _look.primary;
    [c.contentView addSubview:s];
    return c;
}
- (NSInteger)tableView:(__unused UITableView *)tv numberOfRowsInSection:(__unused NSInteger)s { return 0; }
- (UITableViewCell *)tableView:(__unused UITableView *)tv cellForRowAtIndexPath:(__unused NSIndexPath *)ip { return [self bare]; }
@end

#pragma mark - «Понравившиеся»

@interface CLDMusicLikedVC : CLDMusicListVC
@end
// 2.1.127 (supporters' chat 10.12: «я в ловушке понравившихся»): the page draws its own head with a way back, a swipe from the
// edge goes back too, and the hint shows only while the list is empty.
@implementation CLDMusicLikedVC {
    NSArray<NSDictionary *> *_liked;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = _big.text = CLDL(@"Понравившиеся");
}
- (void)viewDidAppear:(BOOL)a {
    [super viewDidAppear:a];
    UIGestureRecognizer *pop = self.navigationController.interactivePopGestureRecognizer;
    pop.delegate = nil;   // the edge swipe works with the bar hidden
    pop.enabled = self.navigationController.viewControllers.count > 1;
}
- (NSString *)hint { return CLDL(@"Лайкни трек или добавь свой файл кнопкой «+», и он появится здесь. Понравившиеся играют без интернета"); }
- (CGFloat)headFrom:(CGFloat)y width:(__unused CGFloat)W { return y + 4; }
- (NSInteger)tableView:(__unused UITableView *)tv numberOfRowsInSection:(__unused NSInteger)s { _liked = CLDLikedTracks(); return MAX(1, (NSInteger)_liked.count); }
- (CGFloat)tableView:(__unused UITableView *)tv heightForRowAtIndexPath:(__unused NSIndexPath *)ip { return _liked.count ? 70 : [self noteHeight:self.hint]; }
- (void)fill:(CLDMusicRow *)c at:(NSUInteger)i {
    if (i >= _liked.count) return;
    NSDictionary *t = _liked[i];
    [c fill:t first:i == 0 last:i + 1 == _liked.count look:_look];
    __weak CLDMusicLikedVC *ws = self;
    c.onHeart = ^{ CLDMusicToggleLike(t, ws); };
}
- (void)freshen {
    for (NSIndexPath *ip in _table.indexPathsForVisibleRows) {
        CLDMusicRow *c = [_table cellForRowAtIndexPath:ip];
        if ([c isKindOfClass:CLDMusicRow.class]) [self fill:c at:(NSUInteger)ip.row];
    }
}
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    if (!_liked.count) return [self note:self.hint];
    CLDMusicRow *c = [tv dequeueReusableCellWithIdentifier:@"r" forIndexPath:ip];
    [self fill:c at:(NSUInteger)ip.row];
    return c;
}
- (void)tableView:(__unused UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    if ((NSUInteger)ip.row >= _liked.count) return;
    if (CLDMIsNow(_liked[(NSUInteger)ip.row])) [self full];
    else CLDMusicPlayList(_liked, ip.row, CLDL(@"Понравившиеся"));
}
@end

#pragma mark - the music tab

// 2.1.118: «Музыка» and «Подкасты» are the music API's (its search kinds); the three old sources stay beside them
typedef NS_ENUM(NSInteger, CLDMusicSource) { CLDMusicSourceTikTok, CLDMusicSourceSoundCloud, CLDMusicSourceYouTube, CLDMusicSourceAPI, CLDMusicSourcePodcast };

// a source of the search: 32 high, corners 8, the chosen one filled, the others outlined
@interface CLDMChip : UIControl
- (instancetype)initWithTitle:(NSString *)title;
- (void)wear:(CLDTuneLook *)k;
@end
@implementation CLDMChip {
    CLDTuneTile *_tile;
    UILabel *_word;
}
- (instancetype)initWithTitle:(NSString *)title {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _tile = [CLDTuneTile new];
    _tile.corners = (CLDTuneCorners){ 8, 8, 8, 8 };
    _word = CLDMText(14, UIFontWeightMedium);
    _word.text = title;
    _word.textAlignment = NSTextAlignmentCenter;
    for (UIView *v in @[_tile, _word]) [self addSubview:v];
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = title;
    return self;
}
- (void)wear:(CLDTuneLook *)k {
    _tile.fill = self.selected ? k.tonal : nil;
    _tile.stroke = self.selected ? nil : k.outline;
    _tile.ripple = [k.ink colorWithAlphaComponent:0.12];
    _word.textColor = self.selected ? k.onTonal : k.soft;
    self.accessibilityTraits = self.selected ? UIAccessibilityTraitButton | UIAccessibilityTraitSelected : UIAccessibilityTraitButton;
}
- (CGSize)sizeThatFits:(__unused CGSize)s { return CGSizeMake(ceil([_word sizeThatFits:CGSizeMake(400, 32)].width) + 32, 32); }
- (void)layoutSubviews { [super layoutSubviews]; _tile.frame = _word.frame = self.bounds; }
- (BOOL)pointInside:(CGPoint)p withEvent:(__unused UIEvent *)e { return CGRectContainsPoint(CGRectInset(self.bounds, -4, -6), p); }
- (BOOL)beginTrackingWithTouch:(UITouch *)t withEvent:(UIEvent *)e { [_tile press:YES at:[t locationInView:_tile]]; return [super beginTrackingWithTouch:t withEvent:e]; }
- (void)setHighlighted:(BOOL)h { [super setHighlighted:h]; if (!h) [_tile press:NO at:CGPointZero]; }
@end

// The page's first card: the accent running darker to the far corner, a big heart, how many there are and a button that plays
// them. Held, it gives to 0.95.
@interface CLDMLikedCard : UIControl
@property (nonatomic, copy) void (^onPlay)(void);
- (void)wear:(CLDTuneLook *)k;
@end
@implementation CLDMLikedCard {
    CAGradientLayer *_paint;
    UIImageView *_heart;
    UILabel *_title, *_sub;
    CLDTuneButton *_play;
    NSUInteger _count;
}
- (instancetype)initWithFrame:(CGRect)f {
    if (!(self = [super initWithFrame:f])) return nil;
    _paint = [CAGradientLayer layer];
    _paint.name = @"cld.music.liked";
    _paint.cornerRadius = 28;
    [self.layer addSublayer:_paint];
    _heart = [[UIImageView alloc] initWithImage:[UIImage cld_glyph:@"favorite_fill" box:60]];
    _title = CLDMText(21, UIFontWeightMedium);
    _title.text = CLDL(@"Понравившиеся");
    _sub = [UILabel new];
    _play = [[CLDTuneButton alloc] initWithIcon:28 glyph:@"play_arrow_fill" label:CLDL(@"Слушать")];
    [_play setRest:0.36 pressed:0.2 animated:NO];
    __weak CLDMLikedCard *ws = self;
    _play.onTap = ^{ CLDHapticLight(); if (ws.onPlay) ws.onPlay(); };
    for (UIView *v in @[_heart, _title, _sub, _play]) [self addSubview:v];
    self.accessibilityLabel = _title.text;
    return self;
}
- (void)wear:(CLDTuneLook *)k {
    NSArray *all = CLDLikedTracks();
    _count = all.count;
    NSUInteger kept = 0;
    for (NSDictionary *t in all) if (CLDMusicOfflineFile(t)) kept++;
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    _paint.colors = @[(id)k.primary.CGColor, (id)CLDTuneMix(k.primary, UIColor.blackColor, 0.28).CGColor];
    [CATransaction commit];
    _heart.tintColor = _title.textColor = k.onPrimary;
    _sub.textColor = [k.onPrimary colorWithAlphaComponent:0.8];
    _sub.font = CLDMusicFont(_count ? 14 : 13, UIFontWeightRegular);
    _sub.numberOfLines = _count ? 1 : 3;
    NSString *line = _count ? [NSString stringWithFormat:@"%lu %@", (unsigned long)_count, CLDL(@"треков")] : CLDL(@"Лайкай треки, они скачаются и будут играть без сети");
    if (kept) line = [line stringByAppendingFormat:@"  ·  %@: %lu", CLDL(@"без сети"), (unsigned long)kept];
    _sub.text = line;
    [_play setFill:k.onPrimary ink:k.primary];
    _play.hidden = _count == 0;
    [self setNeedsLayout];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width, H = self.bounds.size.height;
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    _paint.frame = self.bounds;
    // straight across the card's own diagonal (a layer's points are parts of its sides)
    CGFloat a = W * W, b = H * H, n = (a + b) / MAX(1, a * a + b * b);
    _paint.startPoint = CGPointZero;
    _paint.endPoint = CGPointMake(n * a, n * b);
    [CATransaction commit];
    _heart.frame = CGRectMake(22, (H - 60) / 2, 60, 60);
    CGFloat w = MAX(0, W - 98 - (_count ? 92 : 24)), th = ceil(_title.font.lineHeight), sh = MIN(64, ceil([_sub sizeThatFits:CGSizeMake(w, 200)].height));
    CGFloat y = floor((H - th - 4 - sh) / 2);
    _title.frame = CGRectMake(98, y, w, th);
    _sub.frame = CGRectMake(98, y + th + 4, w, sh);
    _play.frame = CGRectMake(W - 20 - 56, (H - 56) / 2, 56, 56);
}
- (void)setHighlighted:(BOOL)h { if (h != self.highlighted) CLDTuneSink(self, h); [super setHighlighted:h]; }
@end

@interface CLDMusicPageVC : CLDMusicListVC <UITextFieldDelegate>
- (void)toTop;
@end
@implementation CLDMusicPageVC {
    CLDTuneTile *_pill;
    UIImageView *_glass;
    UITextField *_search;
    NSArray<CLDMChip *> *_chips;
    UIScrollView *_chipBar;
    CLDMusicSource _source;
    NSString *_query;
    NSArray<NSDictionary *> *_found;
    BOOL _searching, _failed;
    // home, from the top: the card of the liked, «Недавно играло» with its shelf, «Для тебя» with its own
    CLDMLikedCard *_likedCard;
    CLDMusicShelf *_recent, *_recs;
    NSArray<NSString *> *_rows;
}
- (BOOL)searchMode { return _search.isFirstResponder || _search.text.length > 0; }
- (void)viewDidLoad {
    [super viewDidLoad];
    _big.text = CLDL(@"Музыка");
    _back.hidden = self.inTab;
    _table.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    _pill = [CLDTuneTile new];
    _pill.corners = (CLDTuneCorners){ 28, 28, 28, 28 };
    _glass = [[UIImageView alloc] initWithImage:[UIImage cld_glyph:@"search" box:24]];
    _search = [CLDField new];
    _search.font = CLDMusicFont(16, UIFontWeightRegular);
    _search.returnKeyType = UIReturnKeySearch;
    _search.clearButtonMode = UITextFieldViewModeWhileEditing;
    _search.autocorrectionType = UITextAutocorrectionTypeNo;
    _search.delegate = self;
    [_search addTarget:self action:@selector(typed) forControlEvents:UIControlEventEditingChanged];
    _chipBar = [UIScrollView new];
    _chipBar.showsHorizontalScrollIndicator = NO;
    for (UIView *v in @[_pill, _glass, _search, _chipBar]) [_head addSubview:v];
    NSMutableArray *chips = [NSMutableArray array];
    _source = CLDMusicSourceTikTok;
    // the reference's three sources first, SkyTok's own two after them
    NSArray *sources = @[@[@"TikTok", @(CLDMusicSourceTikTok)], @[@"SoundCloud", @(CLDMusicSourceSoundCloud)], @[@"YouTube Music", @(CLDMusicSourceYouTube)],
                         @[CLDL(@"Музыка"), @(CLDMusicSourceAPI)], @[CLDL(@"Подкасты"), @(CLDMusicSourcePodcast)]];
    for (NSArray *src in sources) {
        CLDMChip *c = [[CLDMChip alloc] initWithTitle:src[0]];
        c.tag = [src[1] integerValue];
        [c addTarget:self action:@selector(chip:) forControlEvents:UIControlEventTouchUpInside];
        [chips addObject:c];
        [_chipBar addSubview:c];
    }
    _chips = chips;
    __weak CLDMusicPageVC *ws = self;
    _likedCard = [CLDMLikedCard new];
    _likedCard.onPlay = ^{
        NSArray *all = CLDLikedTracks();
        if (all.count) CLDMusicPlayList(all, 0, CLDL(@"Понравившиеся"));
    };
    [_likedCard addTarget:self action:@selector(openLiked) forControlEvents:UIControlEventTouchUpInside];
    _recent = [[CLDMusicShelf alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    _recent.onPick = ^(NSArray *list, NSInteger i) { [ws pick:i of:list from:CLDL(@"Недавно играло")]; };
    _recs = [[CLDMusicShelf alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    _recs.onPick = ^(NSArray *list, NSInteger i) { [ws pick:i of:list from:CLDL(@"Для тебя")]; };
    CLDRemoteSetup();
    CLDRecsBuild(NO, ^{ [ws reloadHome]; });
}
- (void)wear {
    [super wear];
    _pill.fill = _look.surface;
    _glass.tintColor = _look.soft;
    _search.attributedPlaceholder = [[NSAttributedString alloc] initWithString:CLDL(@"Песни и исполнители") attributes:@{ NSForegroundColorAttributeName: _look.soft }];
    _search.textColor = _look.ink;
    _search.tintColor = _look.primary;
    [self paintChips];
}
- (void)toTop {
    [self.navigationController popToRootViewControllerAnimated:YES];
    [self home];
}
- (void)reloadHome { if (!self.searchMode) [_table reloadData]; }
- (void)libChanged { if (self.searchMode) [self freshen]; else [_table reloadData]; }
- (void)freshen {
    if (!self.searchMode) { [self fillHome]; return; }
    for (NSIndexPath *ip in _table.indexPathsForVisibleRows) {
        CLDMusicRow *c = [_table cellForRowAtIndexPath:ip];
        if ([c isKindOfClass:CLDMusicRow.class]) [self fill:c at:(NSUInteger)ip.row];
    }
}
- (void)pick:(NSInteger)i of:(NSArray<NSDictionary *> *)list from:(NSString *)from {
    if (i < 0 || (NSUInteger)i >= list.count) return;
    if (CLDMIsNow(list[(NSUInteger)i])) { [self full]; return; }
    CLDHapticSelect();
    CLDMusicPlayList(list, i, from);
}
- (void)openLiked {
    CLDMusicLikedVC *vc = [CLDMusicLikedVC new];
    vc.inTab = self.inTab;
    vc.bottomRoom = self.bottomRoom;
    [self.navigationController pushViewController:vc animated:YES];
}
- (void)paintChips { for (CLDMChip *c in _chips) { c.selected = c.tag == _source; [c wear:_look]; } }
- (CGFloat)headFrom:(CGFloat)y width:(CGFloat)W {
    y += 4;
    _pill.frame = CGRectMake(16, y, W - 32, 56);
    _glass.frame = CGRectMake(16 + 18, y + 16, 24, 24);
    _search.frame = CGRectMake(16 + 54, y, W - 32 - 54 - 16, 56);
    y += 56 + 12;
    _chipBar.hidden = !self.searchMode;
    if (_chipBar.hidden) return y + 4;
    CGFloat x = 16;
    for (CLDMChip *c in _chips) {
        CGFloat w = [c sizeThatFits:CGSizeZero].width;
        c.frame = CGRectMake(x, 0, w, 32);
        x += w + 8;
    }
    _chipBar.frame = CGRectMake(0, y, W, 32);
    _chipBar.contentSize = CGSizeMake(x + 8, 32);
    return y + 32 + 8 + 4;
}
- (void)modeChanged {
    [_table reloadData];
    [self.view setNeedsLayout];
    [self.view layoutIfNeeded];
    _table.contentOffset = CGPointMake(0, -_table.contentInset.top);
}
- (void)textFieldDidBeginEditing:(UITextField *)f { if (!f.text.length) [self modeChanged]; }
- (void)textFieldDidEndEditing:(UITextField *)f { if (!f.text.length) [self modeChanged]; }
- (BOOL)textFieldShouldReturn:(UITextField *)f {
    [f resignFirstResponder];
    [self searchNow];
    return YES;
}
- (BOOL)textFieldShouldClear:(__unused UITextField *)f { [self forget]; dispatch_async(dispatch_get_main_queue(), ^{ [self modeChanged]; }); return YES; }
- (void)forget { _query = nil; _found = nil; _searching = _failed = NO; }
// 2.1.98 (owner: «зависания при попытке напечатать текст»): the search runs from the keyboard's «Найти»; typing reloads nothing,
// an emptied field takes the results away
- (void)typed { if (!_search.text.length && (_query || _found)) { [self forget]; [_table reloadData]; } }
- (void)searchNow {
    NSString *q = [_search.text ?: @"" stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (q.length) [self runSearch:q];
}
- (void)chip:(CLDMChip *)c {
    if (c.tag != _source) CLDHapticSelect();
    _source = (CLDMusicSource)c.tag;
    [self paintChips];
    [self searchNow];
}
- (void)runSearch:(NSString *)q {
    _query = q;
    _found = nil;
    _failed = NO;
    _searching = YES;
    [_table reloadData];
    __weak CLDMusicPageVC *ws = self;
    CLDMusicSource src = _source;
    void (^take)(NSArray<NSDictionary *> *, BOOL) = ^(NSArray<NSDictionary *> *tracks, BOOL failed) {
        CLDMusicPageVC *s = ws;
        if (!s || ![s->_query isEqualToString:q] || s->_source != src) return;
        s->_searching = NO;
        s->_failed = failed && !tracks.count;
        s->_found = tracks;
        [s->_table reloadData];
    };
    if (src == CLDMusicSourceTikTok) CLDTTSearch(q, take);
    else if (src == CLDMusicSourceYouTube) CLDYTSearch(q, take);
    else if (src == CLDMusicSourceAPI || src == CLDMusicSourcePodcast) {
        // the music API; when it cannot answer, the music search falls back to YouTube Music as before
        BOOL pod = src == CLDMusicSourcePodcast;
        CLDVMSearch(q, pod ? @"podcast" : @"music", ^(NSArray<NSDictionary *> *tracks, BOOL failed) {
            if (tracks.count || pod) { take(tracks, failed); return; }
            CLDYTSearch(q, take);
        });
    }
    else CLDSCSearch(q, take);
}
- (void)refreshRecs {
    CLDHapticSelect();
    __weak CLDMusicPageVC *ws = self;
    CLDRecsBuild(YES, ^{ [ws reloadHome]; });
    [_table reloadData];
}

- (NSString *)hint {
    if (!_query.length) return CLDL(@"Найди трек в TikTok, SoundCloud или YouTube Music");
    if (_failed && gVMNoKey && (_source == CLDMusicSourceAPI || _source == CLDMusicSourcePodcast)) return CLDL(@"API-ключ музыки не настроен. Выбери другой источник");
    return _failed ? CLDL(@"Поиск не сработал. Проверь интернет или выбери другой источник") : CLDL(@"Ничего не нашлось");
}
static NSString *CLDRecsHint(void) { return CLDL(@"Послушай или лайкни пару треков, и здесь появится подборка"); }
- (void)fillHome {
    [_likedCard wear:_look];
    NSArray *recent = CLDRecent();
    [_recent show:recent.count > 15 ? [recent subarrayWithRange:NSMakeRange(0, 15)] : [recent copy] look:_look];
    [_recs show:gRecs look:_look];
}
- (NSInteger)tableView:(__unused UITableView *)tv numberOfRowsInSection:(__unused NSInteger)s {
    if (self.searchMode) return MAX(1, (NSInteger)_found.count);
    [self fillHome];
    NSMutableArray *rows = [NSMutableArray arrayWithObject:@"liked"];
    if (_recent.tracks.count) [rows addObjectsFromArray:@[@"recent.title", @"recent"]];
    [rows addObjectsFromArray:@[@"recs.title", gRecs.count ? @"recs" : gRecsBusy ? @"wait" : @"note"]];
    _rows = rows;
    return (NSInteger)rows.count;
}
- (CGFloat)tableView:(__unused UITableView *)tv heightForRowAtIndexPath:(NSIndexPath *)ip {
    if (self.searchMode) return _found.count ? 70 : _searching ? 112 : [self noteHeight:self.hint];
    NSString *r = _rows[(NSUInteger)ip.row];
    if ([r isEqualToString:@"liked"]) return 120;
    if ([r isEqualToString:@"recent.title"]) return 20 + 29 + 10;
    if ([r isEqualToString:@"recs.title"]) return 20 + 36 + 10;
    return [r isEqualToString:@"wait"] ? 112 : [r isEqualToString:@"note"] ? [self noteHeight:CLDRecsHint()] : 205;
}
- (UITableViewCell *)title:(NSString *)words height:(CGFloat)h action:(NSString *)action {
    UITableViewCell *c = [self bare];
    CGFloat W = _table.bounds.size.width;
    UILabel *l = CLDMText(22, UIFontWeightMedium);
    l.text = words;
    l.textColor = _look.ink;
    l.accessibilityTraits = UIAccessibilityTraitHeader;
    [c.contentView addSubview:l];
    CGFloat w = 0;
    if (action) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        [b setTitle:action forState:UIControlStateNormal];
        [b setTitleColor:_look.primary forState:UIControlStateNormal];
        b.titleLabel.font = CLDMusicFont(15, UIFontWeightMedium);
        [b addTarget:self action:@selector(refreshRecs) forControlEvents:UIControlEventTouchUpInside];
        w = ceil([b.titleLabel sizeThatFits:CGSizeMake(200, 40)].width) + 24;
        b.frame = CGRectMake(W - 12 - w, 16, w, 44);
        [c.contentView addSubview:b];
    }
    l.frame = CGRectMake(20, 20, MAX(0, W - 32 - w), h);
    return c;
}
- (void)fill:(CLDMusicRow *)c at:(NSUInteger)i {
    if (i >= _found.count) return;
    NSDictionary *t = _found[i];
    [c fill:t first:i == 0 last:i + 1 == _found.count look:_look];
    __weak CLDMusicPageVC *ws = self;
    c.onHeart = ^{ CLDMusicToggleLike(t, ws); };
}
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    if (self.searchMode) {
        if (!_found.count) return _searching ? [self waiting] : [self note:self.hint];
        CLDMusicRow *c = [tv dequeueReusableCellWithIdentifier:@"r" forIndexPath:ip];
        [self fill:c at:(NSUInteger)ip.row];
        return c;
    }
    NSString *r = _rows[(NSUInteger)ip.row];
    if ([r isEqualToString:@"liked"]) {
        UITableViewCell *c = [self bare];
        CGPoint mid = CGPointMake(_table.bounds.size.width / 2, 60);
        _likedCard.bounds = CGRectMake(0, 0, _table.bounds.size.width - 32, 120);
        _likedCard.center = mid;
        [c.contentView addSubview:_likedCard];
        return c;
    }
    if ([r isEqualToString:@"recent.title"]) return [self title:CLDL(@"Недавно играло") height:29 action:nil];
    if ([r isEqualToString:@"recs.title"]) return [self title:CLDL(@"Для тебя") height:36 action:CLDL(@"Обновить")];
    if ([r isEqualToString:@"wait"]) return [self waiting];
    if ([r isEqualToString:@"note"]) return [self note:CLDRecsHint()];
    return [r isEqualToString:@"recent"] ? _recent : _recs;
}
- (void)tableView:(__unused UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    if (!self.searchMode || (NSUInteger)ip.row >= _found.count) return;
    [_search resignFirstResponder];
    [self pick:ip.row of:_found from:_source == CLDMusicSourceTikTok ? @"TikTok" : _source == CLDMusicSourceYouTube ? @"YouTube Music"
             : _source == CLDMusicSourceAPI ? CLDL(@"Музыка") : _source == CLDMusicSourcePodcast ? CLDL(@"Подкасты") : @"SoundCloud"];
}
@end

static UINavigationController *CLDMusicNav(BOOL inTab) {
    CLDMusicPageVC *vc = [CLDMusicPageVC new];
    vc.inTab = inTab;
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    CLDTheme *t = CLDTheme.shared;
    nav.navigationBar.tintColor = t.accentBright;
    UINavigationBarAppearance *ap = [UINavigationBarAppearance new];
    [ap configureWithOpaqueBackground];
    ap.backgroundColor = t.bg;
    ap.shadowColor = UIColor.clearColor;
    ap.titleTextAttributes = @{ NSForegroundColorAttributeName: t.textPrimary, NSFontAttributeName: [t displayFontOfSize:18 weight:UIFontWeightSemibold] };
    nav.navigationBar.standardAppearance = ap;
    nav.navigationBar.scrollEdgeAppearance = ap;
    nav.overrideUserInterfaceStyle = CLDThemeTextIsLight() ? UIUserInterfaceStyleDark : UIUserInterfaceStyleLight;
    [nav setNavigationBarHidden:YES animated:NO];
    return nav;
}

// From settings or the profile: the music tab over whatever is open.
void CLDMusicHubOpen(UIViewController *host) {
    if (!host) return;
    UINavigationController *nav = CLDMusicNav(NO);
    nav.modalPresentationStyle = UIModalPresentationFullScreen;
    [host presentViewController:nav animated:YES completion:nil];
}

#pragma mark - the music tab as a tab (2.1.87, the reference's: TikTok goes to its last tab, the page lies over it under the bar)

static UINavigationController *gTabNav;
static __weak UIView *gTabHost, *gTabBranch;
BOOL CLDMusicTabOpen(void) { return gTabNav.view.window != nil && gTabNav.view.superview == gTabHost && gTabHost; }
// 2.1.98 (owner: «в музыке все кнопки растянуты… интерфейс за края экрана лезет»): the page took its host's bounds, and a
// host wider than the screen (a pager holding several tabs side by side) stretched it past the edges. It now takes the
// window's part of the host.
static CGRect CLDMusicTabFrame(UIView *host) {
    UIWindow *w = host.window;
    if (!w) return host.bounds;
    CGRect r = CGRectIntersection(host.bounds, [w convertRect:w.bounds toView:host]);
    return CGRectIsNull(r) || r.size.width < 100 || r.size.height < 100 ? host.bounds : CGRectIntegral(r);
}
void CLDMusicTabKeep(void) {
    UIView *host = gTabHost, *branch = gTabBranch, *page = gTabNav.view;
    if (!host || !branch || page.superview != host || branch.superview != host) return;
    NSUInteger pi = [host.subviews indexOfObject:page], bi = [host.subviews indexOfObject:branch];
    if (pi != NSNotFound && bi != NSNotFound && pi + 1 != bi) [host insertSubview:page belowSubview:branch];
    CGRect want = CLDMusicTabFrame(host);
    if (!CGRectEqualToRect(page.frame, want)) page.frame = want;
}
void CLDMusicTabHide(void) {
    UINavigationController *nav = gTabNav;
    if (!nav.view.superview) return;
    [nav.view endEditing:YES];
    [nav willMoveToParentViewController:nil];
    [nav.view removeFromSuperview];
    [nav removeFromParentViewController];
    gTabHost = nil;
    gTabBranch = nil;
}
void CLDMusicTabShow(UIView *bar, UIView *capsule) {
    if (!bar.window) return;
    if (CLDMusicTabOpen()) { [(CLDMusicPageVC *)gTabNav.viewControllers.firstObject toTop]; return; }
    CGFloat H = bar.window.bounds.size.height;
    UIView *host = nil, *branch = nil, *up = bar;
    while (up.superview) {
        UIView *p = up.superview;
        if (p.bounds.size.height >= H * 0.9 && up.bounds.size.height < H * 0.5) { host = p; branch = up; break; }
        up = p;
    }
    if (!host) { CLDLog(@"music tab: no place under the bar"); return; }
    UIViewController *owner = nil;
    for (UIResponder *r = host; r; r = r.nextResponder) if ([r isKindOfClass:UIViewController.class]) { owner = (UIViewController *)r; break; }
    if (!gTabNav) gTabNav = CLDMusicNav(YES);
    UINavigationController *nav = gTabNav;
    CLDMusicPageVC *page = (CLDMusicPageVC *)nav.viewControllers.firstObject;
    CGRect barIn = [bar convertRect:bar.bounds toView:host];
    CGFloat top = CGRectGetMinY(barIn);
    if (capsule.window) top = MIN(top, CGRectGetMinY([capsule convertRect:capsule.bounds toView:host]));
    page.bottomRoom = MAX(0, host.bounds.size.height - top);
    for (UIViewController *vc in nav.viewControllers) if ([vc isKindOfClass:CLDMusicLikedVC.class]) ((CLDMusicLikedVC *)vc).bottomRoom = page.bottomRoom;
    if (owner) [owner addChildViewController:nav];
    nav.view.frame = CLDMusicTabFrame(host);
    nav.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [host insertSubview:nav.view belowSubview:branch];   // 25.12: at once, as the reference's

    if (owner) [nav didMoveToParentViewController:owner];
    gTabHost = host;
    gTabBranch = branch;
    // 2.1.127 (supporters' chat 10.12: «когда ты в музыке и нажимаешь по уведу в чате, у тебя остаётся музыка и пропадает нижняя
    // панель»): TikTok opened the chat in its own tab under the page and hid its bar; the page stayed over the chat. While
    // the page is up, a bar that TikTok hides, fades or moves off the screen takes the page away with it.
    static NSTimer *watch;
    [watch invalidate];
    watch = [NSTimer scheduledTimerWithTimeInterval:0.3 repeats:YES block:^(NSTimer *tm) {
        UIView *b = gTabBranch, *pageView = gTabNav.view;
        if (!CLDMusicTabOpen() || !b) { [tm invalidate]; return; }
        BOOL gone = !b.window || b.hidden || b.alpha < 0.05;
        if (!gone) {
            CGRect r = [b convertRect:b.bounds toView:nil];
            gone = CGRectGetMinY(r) >= b.window.bounds.size.height - 2;
            for (UIView *v = b.superview; !gone && v && v != b.window; v = v.superview) if (v.hidden || v.alpha < 0.05) gone = YES;
        }
        if (!gone) return;
        CLDLog(@"music tab: TikTok hid its bar (a chat or a page opened) — the music page steps aside");
        [tm invalidate];
        [UIView animateWithDuration:0.15 animations:^{ pageView.alpha = 0; } completion:^(__unused BOOL f) { CLDMusicTabHide(); pageView.alpha = 1; }];
    }];
    // TikTok lays its own tab (the one under the page) out a moment later; the page stays right under the bar
    for (NSNumber *d in @[@0.15, @0.4, @0.9]) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(d.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ CLDMusicTabKeep(); });
}
