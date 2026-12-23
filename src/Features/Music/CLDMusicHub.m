// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// The music tab (2.1.78; 2.1.87 rebuilt as the reference's, owner: «на фото 1/2/3/4/5/6/7 показал как должен выглядеть плеер,
// музыка в профиле и тд, повтори все 1 в 1… функции которых нету на скринах удали»).
//   • «Понравившиеся»: a like keeps the track on the phone (Documents/SkyTokMusic: library.json, files/); it plays offline.
//   • «Для тебя»: TikTok's sounds near the ones you like and play; «Недавно играло».
//   • Search «Песни и исполнители» in TikTok (its own sound search), SoundCloud (its web API, no account) and YouTube Music
//     (2.1.88, as the reference: its web search; the sound through the visionOS / iOS apps' player).
//   • The tab lies over TikTok's last tab, under the bar (CLDMusicTabShow, called by the M3 bar).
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
NSDictionary *CLDMusicNow(void);
BOOL CLDMusicIsPlaying(void);
BOOL CLDMusicIsLoading(void);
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

#pragma mark - pieces of the music tab (2.1.87: the reference's, owner's photos 1–3)

static UIColor *CLDMix(UIColor *a, UIColor *b, CGFloat k) {
    CGFloat r1, g1, b1, a1, r2, g2, b2, a2;
    if (![a getRed:&r1 green:&g1 blue:&b1 alpha:&a1]) { CGFloat w; [a getWhite:&w alpha:&a1]; r1 = g1 = b1 = w; }
    if (![b getRed:&r2 green:&g2 blue:&b2 alpha:&a2]) { CGFloat w; [b getWhite:&w alpha:&a2]; r2 = g2 = b2 = w; }
    return [UIColor colorWithRed:r1 + (r2 - r1) * k green:g1 + (g2 - g1) * k blue:b1 + (b2 - b1) * k alpha:1];
}
static UIImage *CLDMSym(NSString *name, CGFloat size) {
    return [UIImage cld_symbol:name size:size weight:UIImageSymbolWeightSemibold];
}
static void CLDMCover(UIImageView *v, NSDictionary *t, NSString **slot) {
    NSString *cover = CLDMStr(t[@"cover"]) ?: @"";
    *slot = cover;
    v.image = CLDMSym(@"music.note", 18);
    v.contentMode = UIViewContentModeCenter;
    objc_setAssociatedObject(v, @selector(image), cover, OBJC_ASSOCIATION_COPY_NONATOMIC);
    if (!cover.length) return;
    __weak UIImageView *wv = v;
    NSString *want = cover;
    CLDMusicCoverFor(t, ^(UIImage *img) {
        UIImageView *s = wv;
        if (!s || !img || ![objc_getAssociatedObject(s, @selector(image)) isEqualToString:want]) return;
        s.contentMode = UIViewContentModeScaleAspectFill;
        s.image = img;
    });
}
static BOOL CLDMIsNow(NSDictionary *t) { return t && [CLDMusicTrackKey(CLDMusicNow()) isEqualToString:CLDMusicTrackKey(t)]; }
// 2.1.98 (owner: «музыка должна быть 1 в 1 с эталоном»): the reference's list is one card cut in tiles — 20 pt corners at
// the ends of the list, 4 pt between — on a surface a step off the page.
static UIBezierPath *CLDMTilePath(CGRect r, CGFloat top, CGFloat bottom) {
    CGFloat m = MIN(r.size.width, r.size.height) / 2;
    top = MIN(top, m); bottom = MIN(bottom, m);
    CGFloat x0 = CGRectGetMinX(r), x1 = CGRectGetMaxX(r), y0 = CGRectGetMinY(r), y1 = CGRectGetMaxY(r);
    UIBezierPath *p = [UIBezierPath bezierPath];
    [p moveToPoint:CGPointMake(x0 + top, y0)];
    [p addLineToPoint:CGPointMake(x1 - top, y0)];
    [p addArcWithCenter:CGPointMake(x1 - top, y0 + top) radius:top startAngle:-M_PI_2 endAngle:0 clockwise:YES];
    [p addLineToPoint:CGPointMake(x1, y1 - bottom)];
    [p addArcWithCenter:CGPointMake(x1 - bottom, y1 - bottom) radius:bottom startAngle:0 endAngle:M_PI_2 clockwise:YES];
    [p addLineToPoint:CGPointMake(x0 + bottom, y1)];
    [p addArcWithCenter:CGPointMake(x0 + bottom, y1 - bottom) radius:bottom startAngle:M_PI_2 endAngle:M_PI clockwise:YES];
    [p addLineToPoint:CGPointMake(x0, y0 + top)];
    [p addArcWithCenter:CGPointMake(x0 + top, y0 + top) radius:top startAngle:M_PI endAngle:3 * M_PI_2 clockwise:YES];
    [p closePath];
    return p;
}
static UIColor *CLDMSurface(void) {
    CLDTheme *t = CLDTheme.shared;
    return CLDMix(t.bg, t.textPrimary, CLDThemeTextIsLight() ? 0.07 : 0.05);
}

// a track: cover, name, «artist · 0:22», a heart
@interface CLDMusicRow : UITableViewCell
@property (nonatomic, strong) UIImageView *art;
@property (nonatomic, strong) UIImageView *wave;
@property (nonatomic, strong) UILabel *title, *sub;
@property (nonatomic, strong) UIButton *heart;
@property (nonatomic, strong) UIView *plate;
@property (nonatomic, copy) NSString *coverFor;
@property (nonatomic, copy) void (^onHeart)(void);
@property (nonatomic) BOOL first, last;   // where the row stands in its list (the tile's corners)
@end
@implementation CLDMusicRow
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)rid {
    if (!(self = [super initWithStyle:style reuseIdentifier:rid])) return nil;
    CLDTheme *t = CLDTheme.shared;
    self.backgroundColor = UIColor.clearColor;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    _plate = [UIView new];
    _plate.layer.cornerRadius = 18;
    _plate.layer.cornerCurve = kCACornerCurveContinuous;
    _art = [UIImageView new];
    _art.clipsToBounds = YES;
    _art.layer.cornerRadius = 12;
    _art.layer.cornerCurve = kCACornerCurveContinuous;
    _art.backgroundColor = [t.textPrimary colorWithAlphaComponent:0.08];
    _art.tintColor = t.textMuted;
    _wave = [[UIImageView alloc] initWithImage:CLDMSym(@"waveform", 20)];
    _wave.contentMode = UIViewContentModeCenter;
    _wave.tintColor = UIColor.whiteColor;
    _wave.backgroundColor = [UIColor colorWithWhite:0 alpha:0.35];
    _title = [UILabel new];
    _title.font = [t bodyFontOfSize:16 weight:UIFontWeightSemibold];
    _sub = [UILabel new];
    _sub.font = [t bodyFontOfSize:13 weight:UIFontWeightRegular];
    _sub.textColor = t.textMuted;
    _heart = [UIButton buttonWithType:UIButtonTypeSystem];
    _heart.tintColor = t.textPrimary;
    [_heart addTarget:self action:@selector(hearted) forControlEvents:UIControlEventTouchUpInside];
    for (UIView *v in @[_plate, _art, _title, _sub, _heart]) [self.contentView addSubview:v];
    [_art addSubview:_wave];
    return self;
}
- (void)hearted { [[UIImpactFeedbackGenerator new] impactOccurred]; if (self.onHeart) self.onHeart(); }
- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect b = self.contentView.bounds;
    CGFloat h = b.size.height;
    // 2.1.98: the reference's row — a tile 16 pt in from the edges, 2 pt from the next, the cover 52, a 48 pt heart button
    CGFloat W = b.size.width;
    _plate.frame = CGRectMake(16, 1, W - 32, h - 2);
    _plate.layer.cornerRadius = 0;
    CAShapeLayer *m = [_plate.layer.mask isKindOfClass:CAShapeLayer.class] ? (CAShapeLayer *)_plate.layer.mask : [CAShapeLayer layer];
    m.frame = _plate.bounds;
    m.path = CLDMTilePath(_plate.bounds, self.first ? 20 : 4, self.last ? 20 : 4).CGPath;
    _plate.layer.mask = m;
    _art.frame = CGRectMake(26, (h - 52) / 2, 52, 52);
    _wave.frame = _art.bounds;
    _heart.frame = CGRectMake(W - 16 - 4 - 48, (h - 48) / 2, 48, 48);
    CGFloat x = 26 + 52 + 14, w = W - x - 16 - 4 - 48 - 4;
    _title.frame = CGRectMake(x, h / 2 - 20, w, 21);
    _sub.frame = CGRectMake(x, h / 2 + 2, w, 17);
}
- (void)fill:(NSDictionary *)t {
    CLDTheme *th = CLDTheme.shared;
    _title.text = CLDMStr(t[@"title"]) ?: CLDL(@"Без названия");
    NSMutableArray *bits = [NSMutableArray array];
    if (CLDMStr(t[@"artist"]).length) [bits addObject:t[@"artist"]];
    if ([t[@"dur"] respondsToSelector:@selector(doubleValue)] && [t[@"dur"] doubleValue] > 0) [bits addObject:CLDMDuration([t[@"dur"] doubleValue])];
    _sub.text = [bits componentsJoinedByString:@" · "];
    BOOL now = CLDMIsNow(t);
    _title.textColor = now ? th.accentBright : th.textPrimary;
    _plate.backgroundColor = now ? CLDMix(CLDMSurface(), th.accentBright, 0.18) : CLDMSurface();
    _wave.hidden = !now;
    BOOL liked = CLDMusicLiked(t);
    [_heart setImage:CLDMSym(liked ? @"heart.fill" : @"heart", 20) forState:UIControlStateNormal];
    _heart.tintColor = liked ? th.accentBright : th.textMuted;
    NSString *slot = nil;
    CLDMCover(_art, t, &slot);
    self.coverFor = slot;
}
@end

// a shelf of covers («Для тебя», «Недавно играло»)
@interface CLDMusicTile : UICollectionViewCell
@property (nonatomic, strong) UIImageView *art;
@property (nonatomic, strong) UILabel *title, *sub;
@end
@implementation CLDMusicTile
- (instancetype)initWithFrame:(CGRect)f {
    if (!(self = [super initWithFrame:f])) return nil;
    CLDTheme *t = CLDTheme.shared;
    _art = [UIImageView new];
    _art.clipsToBounds = YES;
    _art.layer.cornerRadius = 24;
    _art.layer.cornerCurve = kCACornerCurveContinuous;
    _art.backgroundColor = [t.textPrimary colorWithAlphaComponent:0.08];
    _art.tintColor = t.textMuted;
    _title = [UILabel new];
    _title.font = [t bodyFontOfSize:15 weight:UIFontWeightSemibold];
    _title.textColor = t.textPrimary;
    _sub = [UILabel new];
    _sub.font = [t bodyFontOfSize:13 weight:UIFontWeightRegular];
    _sub.textColor = t.textMuted;
    for (UIView *v in @[_art, _title, _sub]) [self.contentView addSubview:v];
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.contentView.bounds.size.width;
    _art.frame = CGRectMake(0, 0, w, w);
    _title.frame = CGRectMake(4, w + 8, w - 8, 20);
    _sub.frame = CGRectMake(4, w + 29, w - 8, 17);
}
@end

@interface CLDMusicShelf : UITableViewCell <UICollectionViewDataSource, UICollectionViewDelegate>
@property (nonatomic, copy) NSArray<NSDictionary *> *tracks;
@property (nonatomic, copy) void (^onPick)(NSInteger i);
@property (nonatomic, strong) UICollectionView *cv;
@end
@implementation CLDMusicShelf
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)rid {
    if (!(self = [super initWithStyle:style reuseIdentifier:rid])) return nil;
    self.backgroundColor = UIColor.clearColor;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    UICollectionViewFlowLayout *l = [UICollectionViewFlowLayout new];
    l.scrollDirection = UICollectionViewScrollDirectionHorizontal;
    l.itemSize = CGSizeMake(160, 160 + 52);
    l.minimumLineSpacing = 12;
    l.sectionInset = UIEdgeInsetsMake(0, 16, 0, 16);
    _cv = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:l];
    _cv.backgroundColor = UIColor.clearColor;
    _cv.showsHorizontalScrollIndicator = NO;
    _cv.dataSource = self;
    _cv.delegate = self;
    [_cv registerClass:CLDMusicTile.class forCellWithReuseIdentifier:@"t"];
    [self.contentView addSubview:_cv];
    return self;
}
- (void)setTracks:(NSArray<NSDictionary *> *)tracks { _tracks = [tracks copy]; [_cv reloadData]; }
- (void)layoutSubviews { [super layoutSubviews]; _cv.frame = self.contentView.bounds; }
- (NSInteger)collectionView:(__unused UICollectionView *)cv numberOfItemsInSection:(__unused NSInteger)s { return (NSInteger)_tracks.count; }
- (UICollectionViewCell *)collectionView:(UICollectionView *)cv cellForItemAtIndexPath:(NSIndexPath *)ip {
    CLDMusicTile *c = [cv dequeueReusableCellWithReuseIdentifier:@"t" forIndexPath:ip];
    NSDictionary *t = _tracks[(NSUInteger)ip.item];
    c.title.text = CLDMStr(t[@"title"]) ?: CLDL(@"Без названия");
    c.title.textColor = CLDMIsNow(t) ? CLDTheme.shared.accentBright : CLDTheme.shared.textPrimary;
    c.sub.text = CLDMStr(t[@"artist"]) ?: @"";
    NSString *slot = nil;
    CLDMCover(c.art, t, &slot);
    return c;
}
- (void)collectionView:(__unused UICollectionView *)cv didSelectItemAtIndexPath:(NSIndexPath *)ip { if (self.onPick) self.onPick(ip.item); }
@end

// the small player over the tab bar: cover, name, artist, play / pause, next
@interface CLDMusicMini : UIControl
@property (nonatomic, strong) UIImageView *art;
@property (nonatomic, strong) UILabel *title, *sub;
@property (nonatomic, strong) UIButton *play, *next;
@property (nonatomic, copy) NSString *shownKey;
@property (nonatomic, strong) CALayer *clip, *track, *done;   // 2.1.98: the reference's 2 pt line of the track played
@property (nonatomic, strong) CALayer *stop;   // 22.12 (the reference's MusicPage.mini): the dot at the end of the line
@property (nonatomic, strong) UIView *spin;    // 22.12: the loading indicator in place of play
@property (nonatomic, strong) NSTimer *tick;
@property (nonatomic) NSInteger shownPlaying;   // 2.1.127: -1 not drawn yet
@end
UIFont *CLDMusicFont(CGFloat size, UIFontWeight weight);   // CLDProfileMusic.m (2.1.127: TikTok's face)
NSString *CLDMusicTrouble(void);                           // CLDProfileMusic.m (22.12)
@interface CLDShapeSpinner : UIView                        // CLDProfileMusic.m (22.12): M3's loading indicator
@property (nonatomic, strong) UIColor *color;
@end
// 2.1.127 (owner 10.12: «сделай больше Material 3 Expressive анимаций: включения музыки, появления мини-плеера и т. д.»):
// M3 Expressive's spatial spring (damping 0.8-ish, a slight overshoot) as a layer animation, the model untouched
static void CLDMusicSpringIn(CALayer *l, CATransform3D from, CGFloat stiffness) {
    CASpringAnimation *sp = [CASpringAnimation animationWithKeyPath:@"transform"];
    sp.fromValue = [NSValue valueWithCATransform3D:from];
    sp.toValue = [NSValue valueWithCATransform3D:CATransform3DIdentity];
    sp.mass = 1; sp.stiffness = stiffness; sp.damping = 2 * sqrt(stiffness) * 0.72; sp.initialVelocity = 0;
    sp.duration = sp.settlingDuration;
    [l addAnimation:sp forKey:@"cld.springIn"];
}
@implementation CLDMusicMini
- (instancetype)initWithFrame:(CGRect)f {
    if (!(self = [super initWithFrame:f])) return nil;
    CLDTheme *t = CLDTheme.shared;
    BOOL dark = CLDThemeTextIsLight();
    self.backgroundColor = CLDMix(CLDMSurface(), t.accentBright, dark ? 0.14 : 0.1);
    self.layer.cornerRadius = 16;   // 18.12 (photo 03): 68 tall, corners 16, the art 48 with corners 12
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.layer.shadowColor = UIColor.blackColor.CGColor;
    // 22.12 (the reference's mini: elevation 2): a light shadow
    self.layer.shadowOpacity = dark ? 0.3 : 0.12;
    self.layer.shadowRadius = 3;
    self.layer.shadowOffset = CGSizeMake(0, 1);
    _art = [UIImageView new];
    _art.clipsToBounds = YES;
    _art.layer.cornerRadius = 12;
    _art.layer.cornerCurve = kCACornerCurveContinuous;
    _art.backgroundColor = [t.textPrimary colorWithAlphaComponent:0.08];
    _art.tintColor = t.textMuted;
    _art.userInteractionEnabled = NO;
    _shownPlaying = -1;
    _title = [UILabel new];
    _title.font = CLDMusicFont(16, UIFontWeightSemibold);
    _title.textColor = t.textPrimary;
    _sub = [UILabel new];
    _sub.font = CLDMusicFont(14, UIFontWeightRegular);
    _sub.textColor = t.textMuted;
    _play = [UIButton buttonWithType:UIButtonTypeSystem];
    _next = [UIButton buttonWithType:UIButtonTypeSystem];
    [_next setImage:CLDMSym(@"forward.end.fill", 21) forState:UIControlStateNormal];
    for (UIButton *b in @[_play, _next]) b.tintColor = t.textPrimary;
    [_play addTarget:self action:@selector(playTap) forControlEvents:UIControlEventTouchUpInside];
    [_next addTarget:self action:@selector(nextTap) forControlEvents:UIControlEventTouchUpInside];
    for (UIView *v in @[_art, _title, _sub, _play, _next]) [self addSubview:v];
    _clip = [CALayer layer];
    _clip.cornerRadius = 16;
    _clip.cornerCurve = kCACornerCurveContinuous;
    _clip.masksToBounds = YES;
    _track = [CALayer layer];
    _track.backgroundColor = [t.accentBright colorWithAlphaComponent:0.25].CGColor;
    _done = [CALayer layer];
    _done.backgroundColor = t.accentBright.CGColor;
    _track.cornerRadius = 2; _done.cornerRadius = 2;
    [_clip addSublayer:_track];
    [_clip addSublayer:_done];
    _stop = [CALayer layer];
    _stop.backgroundColor = t.accentBright.CGColor;
    _stop.cornerRadius = 2;
    [_clip addSublayer:_stop];
    CLDShapeSpinner *sp = [CLDShapeSpinner new];
    sp.color = t.textPrimary;
    sp.hidden = YES;
    _spin = sp;
    [self addSubview:sp];
    [self.layer addSublayer:_clip];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:kMusicChanged object:nil];
    [self refresh];
    return self;
}
- (void)dealloc { [_tick invalidate]; [NSNotificationCenter.defaultCenter removeObserver:self]; }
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
    CGFloat f = dur > 0 && isfinite(cur) ? MIN(1, MAX(0, cur / dur)) : 0;
    CGRect b = self.bounds;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _clip.frame = b;
    // 18.12 (photo 03): a straight line 4 thick, 12 in from the sides and 4 from the foot; the played part, 4 of air, the rest
    CGFloat x0 = 12, x1 = b.size.width - 12, y = b.size.height - 4 - 4, xf = x0 + (x1 - x0) * f;
    _done.frame = CGRectMake(x0, y, MAX(0, xf - x0), 4);
    _done.hidden = xf - x0 < 1;
    CGFloat rest = MIN(x1, xf + (f > 0 ? 4 : 0));
    _track.frame = CGRectMake(rest, y, MAX(0, x1 - rest), 4);
    _stop.frame = CGRectMake(x1 - 4, y, 4, 4);
    _stop.hidden = rest >= x1 - 4;
    [CATransaction commit];
}
- (void)playTap { [[UIImpactFeedbackGenerator new] impactOccurred]; CLDMusicToggleNow(); }
- (void)nextTap { CLDMusicStepNow(1); }
- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect b = self.bounds;
    CGFloat h = b.size.height;
    CGFloat mid = (h - 8) / 2;   // over the line
    _art.frame = CGRectMake(8, mid - 24, 48, 48);
    _next.frame = CGRectMake(b.size.width - 4 - 48, mid - 24, 48, 48);
    _play.frame = CGRectMake(b.size.width - 4 - 96, mid - 24, 48, 48);
    _spin.frame = CGRectInset(_play.frame, 9, 9);
    CGFloat x = 8 + 48 + 12, w = b.size.width - x - 4 - 96 - 4;
    _title.frame = CGRectMake(x, mid - 20, w, 21);
    _sub.frame = CGRectMake(x, mid + 2, w, 18);
    [self showProgress];
}
NSString *CLDMusicAuthor(NSDictionary *t);   // CLDProfileMusic.m (2.1.127)
- (void)refresh {
    NSDictionary *t = CLDMusicNow();
    BOOL onScreen = self.window != nil && !UIAccessibilityIsReduceMotionEnabled();
    if (!t) {
        if (self.hidden) return;
        if (!onScreen) { self.hidden = YES; return; }
        // gone: sinks and fades (an exit is quicker than an entry)
        [CATransaction begin];
        [CATransaction setCompletionBlock:^{ self.hidden = YES; [self.layer removeAnimationForKey:@"cld.out"]; [self.layer removeAnimationForKey:@"cld.outFade"]; [self.superview setNeedsLayout]; }];
        CABasicAnimation *mv = [CABasicAnimation animationWithKeyPath:@"transform"];
        mv.toValue = [NSValue valueWithCATransform3D:CATransform3DConcat(CATransform3DMakeScale(0.94, 0.94, 1), CATransform3DMakeTranslation(0, 36, 0))];
        CABasicAnimation *fd = [CABasicAnimation animationWithKeyPath:@"opacity"];
        fd.toValue = @0;
        for (CABasicAnimation *a in @[mv, fd]) { a.duration = 0.2; a.fillMode = kCAFillModeForwards; a.removedOnCompletion = NO; a.timingFunction = [CAMediaTimingFunction functionWithControlPoints:0.3 :0 :0.8 :0.15]; }
        [self.layer addAnimation:mv forKey:@"cld.out"];
        [self.layer addAnimation:fd forKey:@"cld.outFade"];
        [CATransaction commit];
        return;
    }
    if (self.hidden) {
        self.hidden = NO;
        [self.superview setNeedsLayout];
        if (onScreen) {   // arrives: rises from under the content with the spatial spring
            CLDMusicSpringIn(self.layer, CATransform3DConcat(CATransform3DMakeScale(0.9, 0.9, 1), CATransform3DMakeTranslation(0, 48, 0)), 260);
            CABasicAnimation *fd = [CABasicAnimation animationWithKeyPath:@"opacity"];
            fd.fromValue = @0; fd.toValue = @1; fd.duration = 0.18;
            [self.layer addAnimation:fd forKey:@"cld.inFade"];
        }
    }
    BOOL playing = CLDMusicIsPlaying() || CLDMusicIsLoading();
    [_play setImage:CLDMSym(playing ? @"pause.fill" : @"play.fill", 23) forState:UIControlStateNormal];
    BOOL waiting = CLDMusicIsLoading() && !CLDMusicIsPlaying();
    _spin.hidden = !waiting;
    _play.imageView.alpha = waiting ? 0 : 1;
    if (_shownPlaying >= 0 && playing != (BOOL)_shownPlaying && onScreen)   // the button answers with a squash and a bounce
        CLDMusicSpringIn(_play.layer, CATransform3DMakeScale(0.72, 0.72, 1), 520);
    _shownPlaying = playing;
    NSString *k = CLDMusicTrackKey(t);
    if ([k isEqualToString:self.shownKey ?: @""]) return;
    BOOL change = self.shownKey.length > 0 && onScreen;
    self.shownKey = k;
    if (change) {   // a new track: the words slide up into place, the cover pops
        for (UILabel *l in @[_title, _sub]) {
            CATransition *tr = [CATransition animation];
            tr.type = kCATransitionPush; tr.subtype = kCATransitionFromTop; tr.duration = 0.32;
            tr.timingFunction = [CAMediaTimingFunction functionWithControlPoints:0.2 :0 :0 :1];
            [l.layer addAnimation:tr forKey:@"cld.swap"];
        }
        CLDMusicSpringIn(_art.layer, CATransform3DMakeScale(0.8, 0.8, 1), 300);
    }
    _title.text = CLDMStr(t[@"title"]) ?: CLDL(@"Без названия");
    // 22.12 (the reference): why it does not play, in the artist's place
    NSString *trouble = CLDMusicTrouble();
    _sub.text = trouble.length ? trouble : CLDMusicAuthor(t) ?: @"";
    _sub.textColor = trouble.length ? [UIColor colorWithRed:0.95 green:0.45 blue:0.42 alpha:1] : CLDTheme.shared.textMuted;
    NSString *slot = nil;
    CLDMCover(_art, t, &slot);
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
// the card that opens it: a tonal surface, the plus in a filled circle, what it does under the title
static UIView *CLDImportCard(CGFloat W, id target, SEL action) {
    CLDTheme *t = CLDTheme.shared;
    BOOL dark = CLDThemeTextIsLight();
    UIControl *box = [[UIControl alloc] initWithFrame:CGRectMake(16, 4, W, 72)];
    box.backgroundColor = CLDMix(t.bg, t.accentBright, dark ? 0.16 : 0.1);
    box.layer.cornerRadius = 24;
    box.layer.cornerCurve = kCACornerCurveContinuous;
    box.accessibilityLabel = CLDL(@"Добавить с телефона");
    box.accessibilityTraits = UIAccessibilityTraitButton;
    box.isAccessibilityElement = YES;
    [box addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    UIView *dot = [[UIView alloc] initWithFrame:CGRectMake(14, 14, 44, 44)];
    dot.backgroundColor = t.accentBright;
    dot.layer.cornerRadius = 22;
    dot.userInteractionEnabled = NO;
    CGFloat pr = 0, pg = 0, pb = 0, pa = 1;
    [t.accentBright getRed:&pr green:&pg blue:&pb alpha:&pa];
    UIImageView *plus = [[UIImageView alloc] initWithImage:CLDMSym(@"plus", 20)];
    plus.tintColor = 0.2126 * pr + 0.7152 * pg + 0.0722 * pb > 0.6 ? [UIColor colorWithWhite:0.08 alpha:1] : UIColor.whiteColor;
    plus.contentMode = UIViewContentModeCenter;
    plus.frame = dot.bounds;
    [dot addSubview:plus];
    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(72, 15, W - 72 - 44, 22)];
    title.text = CLDL(@"Добавить с телефона");
    title.font = [t bodyFontOfSize:17 weight:UIFontWeightSemibold];
    title.textColor = t.textPrimary;
    UILabel *sub = [[UILabel alloc] initWithFrame:CGRectMake(72, 38, W - 72 - 44, 18)];
    sub.text = CLDL(@"свои MP3, M4A, WAV из «Файлов»");
    sub.font = [t bodyFontOfSize:13 weight:UIFontWeightRegular];
    sub.textColor = t.textMuted;
    UIImageView *go = [[UIImageView alloc] initWithImage:CLDMSym(@"chevron.right", 14)];
    go.tintColor = t.textMuted;
    go.contentMode = UIViewContentModeCenter;
    go.frame = CGRectMake(W - 40, 22, 28, 28);
    for (UIView *v in @[dot, title, sub, go]) { v.userInteractionEnabled = NO; [box addSubview:v]; }
    return box;
}

#pragma mark - «Понравившиеся»

@interface CLDMusicLikedVC : UIViewController <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic) CGFloat bottomRoom;
@end
// 2.1.127 (supporters' chat 10.12, photos: «я в ловушке понравившихся», «баг с интерфейсом в избранном» — the page had no way
// back, its first row lay under the clock, and «Лайкни трек…» stayed over a list with a track in it): the page draws its own
// head — a back button and the title, under the status bar — instead of the navigation bar (hidden in the music tab), the
// list starts below it, a swipe from the edge goes back too, and the hint shows only while the list is empty.
@implementation CLDMusicLikedVC {
    UITableView *_table;
    CLDMusicMini *_mini;
    UILabel *_empty, *_head;
    UIButton *_back, *_add;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    CLDTheme *t = CLDTheme.shared;
    self.view.backgroundColor = t.bg;
    self.title = CLDL(@"Понравившиеся");
    _table = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStylePlain];
    _table.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _table.backgroundColor = UIColor.clearColor;
    _table.separatorStyle = UITableViewCellSeparatorStyleNone;
    _table.dataSource = self;
    _table.delegate = self;
    _table.rowHeight = 70;
    [_table registerClass:CLDMusicRow.class forCellReuseIdentifier:@"r"];
    _table.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    [self.view addSubview:_table];
    _head = [UILabel new];
    _head.text = CLDL(@"Понравившиеся");
    _head.font = CLDMusicFont(30, UIFontWeightBold);
    _head.textColor = t.textPrimary;
    [self.view addSubview:_head];
    _back = [UIButton buttonWithType:UIButtonTypeSystem];
    [_back setImage:CLDMSym(@"chevron.left", 19) forState:UIControlStateNormal];
    _back.tintColor = t.textPrimary;
    _back.backgroundColor = [t.textPrimary colorWithAlphaComponent:CLDThemeTextIsLight() ? 0.1 : 0.07];
    _back.layer.cornerRadius = 22;
    _back.accessibilityLabel = CLDL(@"Назад");
    [_back addTarget:self action:@selector(goBack) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_back];
    _add = [UIButton buttonWithType:UIButtonTypeSystem];   // 2.1.134: own files from the phone
    [_add setImage:CLDMSym(@"plus", 19) forState:UIControlStateNormal];
    _add.tintColor = t.textPrimary;
    _add.backgroundColor = _back.backgroundColor;
    _add.layer.cornerRadius = 22;
    _add.accessibilityLabel = CLDL(@"Добавить с телефона");
    [_add addTarget:self action:@selector(addFiles) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_add];
    _empty = [UILabel new];
    _empty.text = CLDL(@"Лайкни трек или добавь свой файл кнопкой «+», и он появится здесь. Понравившиеся играют без интернета");
    _empty.numberOfLines = 0;
    _empty.textAlignment = NSTextAlignmentCenter;
    _empty.font = [t bodyFontOfSize:15 weight:UIFontWeightRegular];
    _empty.textColor = t.textMuted;
    [self.view addSubview:_empty];
    _mini = [CLDMusicMini new];
    [_mini addTarget:self action:@selector(full) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_mini];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(reload) name:kLibChanged object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(nowChanged) name:kMusicChanged object:nil];
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; [self.navigationController setNavigationBarHidden:YES animated:a]; [self reload]; }
- (void)viewDidAppear:(BOOL)a {
    [super viewDidAppear:a];
    UIGestureRecognizer *pop = self.navigationController.interactivePopGestureRecognizer;
    pop.delegate = nil;   // the edge swipe works with the bar hidden
    pop.enabled = self.navigationController.viewControllers.count > 1;
}
- (void)goBack {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    UINavigationController *nav = self.navigationController;
    if (nav.viewControllers.count > 1) [nav popViewControllerAnimated:YES];
    else [(nav ?: (UIViewController *)self) dismissViewControllerAnimated:YES completion:nil];
}
- (void)full { CLDMusicOpenFull(self); }
- (void)addFiles { CLDMusicImportFiles(self); }
- (void)reload { [_table reloadData]; _empty.hidden = CLDLikedTracks().count > 0; [self.view setNeedsLayout]; }
- (void)nowChanged {
    static NSString *last; static BOOL lastPlaying;
    NSString *k = CLDMusicTrackKey(CLDMusicNow());
    if ([k isEqualToString:last ?: @""] && lastPlaying == CLDMusicIsPlaying()) return;
    last = k; lastPlaying = CLDMusicIsPlaying();
    [_table reloadData];
    [self.view setNeedsLayout];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect b = self.view.bounds;
    CGFloat room = MAX(self.bottomRoom, self.view.safeAreaInsets.bottom) + 8;
    _mini.frame = CGRectMake(12, b.size.height - room - 68, b.size.width - 24, 68);
    CGFloat top = MAX(self.view.safeAreaInsets.top, self.view.window.safeAreaInsets.top);
    _back.frame = CGRectMake(12, top + 6, 44, 44);
    _add.frame = CGRectMake(b.size.width - 56, top + 6, 44, 44);
    _head.frame = CGRectMake(20, top + 58, b.size.width - 40, 38);
    CGFloat listTop = top + 104;
    UIEdgeInsets in = UIEdgeInsetsMake(listTop, 0, room + (_mini.hidden ? 0 : 76), 0);
    if (!UIEdgeInsetsEqualToEdgeInsets(_table.contentInset, in)) {
        BOOL atTop = _table.contentOffset.y <= -_table.contentInset.top + 1;
        _table.contentInset = in;
        _table.scrollIndicatorInsets = in;
        if (atTop) _table.contentOffset = CGPointMake(0, -listTop);
    }
    _empty.frame = CGRectMake(32, MAX(listTop + 40, b.size.height * 0.3), b.size.width - 64, 80);
}
- (NSInteger)tableView:(__unused UITableView *)tv numberOfRowsInSection:(__unused NSInteger)s {
    NSUInteger n = CLDLikedTracks().count;
    _empty.hidden = n > 0;   // 2.1.127: the hint follows the list itself (a like did not always say the library changed)
    return (NSInteger)n;
}
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    CLDMusicRow *c = [tv dequeueReusableCellWithIdentifier:@"r" forIndexPath:ip];
    NSArray *all = CLDLikedTracks();
    NSDictionary *t = (NSUInteger)ip.row < all.count ? all[(NSUInteger)ip.row] : nil;
    [c fill:t];
    c.first = ip.row == 0;
    c.last = (NSUInteger)ip.row + 1 >= all.count;
    [c setNeedsLayout];
    __weak CLDMusicLikedVC *ws = self;
    c.onHeart = ^{ CLDMusicToggleLike(t, ws); };
    return c;
}
- (void)tableView:(__unused UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    CLDMusicPlayList(CLDLikedTracks(), ip.row, CLDL(@"Понравившиеся"));
}
@end

#pragma mark - the music tab

// 2.1.118: «Музыка» and «Подкасты» are the music API's (its search kinds); the three old sources stay beside them
typedef NS_ENUM(NSInteger, CLDMusicSource) { CLDMusicSourceTikTok, CLDMusicSourceSoundCloud, CLDMusicSourceYouTube, CLDMusicSourceAPI, CLDMusicSourcePodcast };

@interface CLDMusicPageVC : UIViewController <UITableViewDataSource, UITableViewDelegate, UITextFieldDelegate>
@property (nonatomic) BOOL inTab;
@property (nonatomic) CGFloat bottomRoom;
- (void)toTop;
@end
@implementation CLDMusicPageVC {
    UITableView *_table;
    UIView *_head, *_field;
    UILabel *_big;
    UITextField *_search;
    UIButton *_close;
    NSArray<UIButton *> *_chips;
    UIScrollView *_chipBar;
    CLDMusicMini *_mini;
    CLDMusicSource _source;
    NSString *_query;
    NSArray<NSDictionary *> *_found;
    BOOL _searching, _failed;
}
- (BOOL)searchMode { return _search.isFirstResponder || _search.text.length > 0; }
- (void)viewDidLoad {
    [super viewDidLoad];
    CLDTheme *t = CLDTheme.shared;
    self.view.backgroundColor = t.bg;
    _table = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStylePlain];
    _table.backgroundColor = UIColor.clearColor;
    _table.separatorStyle = UITableViewCellSeparatorStyleNone;
    _table.dataSource = self;
    _table.delegate = self;
    _table.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    _table.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    if (@available(iOS 15.0, *)) _table.sectionHeaderTopPadding = 0;
    [_table registerClass:CLDMusicRow.class forCellReuseIdentifier:@"r"];
    [_table registerClass:CLDMusicShelf.class forCellReuseIdentifier:@"s"];
    [self.view addSubview:_table];

    _head = [UIView new];
    _big = [UILabel new];
    _big.text = CLDL(@"Музыка");
    _big.font = [t displayFontOfSize:32 weight:UIFontWeightBold];
    _big.textColor = t.textPrimary;
    _field = [UIView new];
    _field.backgroundColor = [t.textPrimary colorWithAlphaComponent:CLDThemeTextIsLight() ? 0.08 : 0.06];
    _field.layer.cornerRadius = 28;
    _field.layer.cornerCurve = kCACornerCurveContinuous;
    UIImageView *glass = [[UIImageView alloc] initWithImage:CLDMSym(@"magnifyingglass", 18)];
    glass.tintColor = t.textMuted;
    glass.tag = 7;
    glass.contentMode = UIViewContentModeCenter;
    _search = [CLDField new];
    _search.attributedPlaceholder = [[NSAttributedString alloc] initWithString:CLDL(@"Песни и исполнители") attributes:@{ NSForegroundColorAttributeName: t.textMuted }];
    _search.font = [t bodyFontOfSize:16 weight:UIFontWeightRegular];
    _search.textColor = t.textPrimary;
    _search.tintColor = t.accentBright;
    _search.returnKeyType = UIReturnKeySearch;
    _search.clearButtonMode = UITextFieldViewModeWhileEditing;
    _search.autocorrectionType = UITextAutocorrectionTypeNo;
    _search.delegate = self;
    [_search addTarget:self action:@selector(typed) forControlEvents:UIControlEventEditingChanged];
    [_field addSubview:glass];
    [_field addSubview:_search];
    // 2.1.98: the reference's source chips — 14 pt, in a row that scrolls sideways when it is wider than the screen
    _chipBar = [UIScrollView new];
    _chipBar.showsHorizontalScrollIndicator = NO;
    [_head addSubview:_chipBar];
    NSMutableArray *chips = [NSMutableArray array];
    _source = CLDMusicSourceAPI;
    // 18.12 (photo 03): the reference's three sources first — TikTok, SoundCloud, YouTube Music; SkyTok's own two after them
    NSArray *sources = @[@[@"TikTok", @(CLDMusicSourceTikTok)], @[@"SoundCloud", @(CLDMusicSourceSoundCloud)], @[@"YouTube Music", @(CLDMusicSourceYouTube)],
                         @[CLDL(@"Музыка"), @(CLDMusicSourceAPI)], @[CLDL(@"Подкасты"), @(CLDMusicSourcePodcast)]];
    for (NSArray *src in sources) {
        NSString *name = src[0];
        UIButton *c = [UIButton buttonWithType:UIButtonTypeSystem];
        [c setTitle:name forState:UIControlStateNormal];
        c.titleLabel.font = [t bodyFontOfSize:14 weight:UIFontWeightMedium];
        c.contentEdgeInsets = UIEdgeInsetsMake(0, 16, 0, 16);
        c.layer.cornerRadius = 18;
        c.layer.cornerCurve = kCACornerCurveContinuous;
        c.tag = [src[1] integerValue];
        [c addTarget:self action:@selector(chip:) forControlEvents:UIControlEventTouchUpInside];
        [chips addObject:c];
        [_chipBar addSubview:c];
    }
    _chips = chips;
    for (UIView *v in @[_big, _field]) [_head addSubview:v];
    _head.backgroundColor = t.bg;
    [self.view addSubview:_head];
    if (!self.inTab) {
        _close = [UIButton buttonWithType:UIButtonTypeSystem];
        [_close setImage:CLDMSym(@"xmark", 18) forState:UIControlStateNormal];
        _close.tintColor = t.textPrimary;
        _close.backgroundColor = [t.textPrimary colorWithAlphaComponent:0.08];
        _close.layer.cornerRadius = 20;
        [_close addTarget:self action:@selector(closeTap) forControlEvents:UIControlEventTouchUpInside];
        [_head addSubview:_close];
    }
    _mini = [CLDMusicMini new];
    [_mini addTarget:self action:@selector(full) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_mini];
    [self paintChips];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(libChanged) name:kLibChanged object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(nowChanged) name:kMusicChanged object:nil];
    CLDRemoteSetup();
    __weak CLDMusicPageVC *ws = self;
    CLDRecsBuild(NO, ^{ [ws reloadHome]; });
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; [self.navigationController setNavigationBarHidden:YES animated:a]; [_table reloadData]; }
- (void)closeTap { [_search resignFirstResponder]; [self.navigationController dismissViewControllerAnimated:YES completion:nil]; }
- (void)full { [_search resignFirstResponder]; CLDMusicOpenFull(self); }
- (void)toTop {
    [self.navigationController popToRootViewControllerAnimated:YES];
    [_table setContentOffset:CGPointZero animated:YES];
}
- (void)reloadHome { if (!self.searchMode) [_table reloadData]; }
- (void)libChanged { [_table reloadData]; }
- (void)nowChanged {
    static NSString *last; static BOOL lastPlaying;
    NSString *k = CLDMusicTrackKey(CLDMusicNow());
    if ([k isEqualToString:last ?: @""] && lastPlaying == CLDMusicIsPlaying()) return;
    last = k; lastPlaying = CLDMusicIsPlaying();
    [_table reloadData];
    [self.view setNeedsLayout];
}
- (void)paintChips {
    CLDTheme *t = CLDTheme.shared;
    for (UIButton *c in _chips) {
        BOOL on = c.tag == _source;
        c.backgroundColor = on ? [t.accentBright colorWithAlphaComponent:CLDThemeTextIsLight() ? 0.3 : 0.2] : UIColor.clearColor;
        c.layer.borderWidth = on ? 0 : 1;
        c.layer.borderColor = [t.textPrimary colorWithAlphaComponent:0.2].CGColor;
        c.layer.cornerRadius = 8;   // 18.12 (photo 03): chips 32 tall, corners 8, the chosen one tinted, the others outlined
        [c setTitleColor:t.textPrimary forState:UIControlStateNormal];
        c.hidden = !self.searchMode;
    }
}
- (void)layoutHead {
    // 2.1.98 (owner: «в музыке все кнопки растянуты, и иконки»): the reference's header — a 64 pt row with the 32 pt title,
    // the 56 pt search pill (its magnifier a 24 pt icon; it was stretched down the pill's whole height), the chips under it
    // 2.1.126 (owner 10.12: «во вкладке «Музыка» надпись «Музыка» ниже сделай, а то она под часами»): the screen's own top inset
    // can still be 0 when it is laid out (opened over the tab bar): the window's (the status bar and the island) is the floor
    CGFloat top = self.view.safeAreaInsets.top;
    UIWindow *win = self.view.window;
    if (!win) for (UIWindow *w in UIApplication.sharedApplication.windows) if (w.isKeyWindow) { win = w; break; }
    top = MAX(top, win.safeAreaInsets.top);
    CGFloat W = [self column].size.width, y = top + 8;   // 24.12: the list's column on an iPad
    _big.frame = CGRectMake(20, y, W - 90, 64);
    _close.frame = CGRectMake(W - 60, y + 12, 40, 40);
    y += 64 + 4;
    _field.frame = CGRectMake(16, y, W - 32, 56);
    [_field viewWithTag:7].frame = CGRectMake(18, 16, 24, 24);
    _search.frame = CGRectMake(54, 0, W - 32 - 54 - 16, 56);
    y += 56 + 12;
    _chipBar.hidden = !self.searchMode;
    if (self.searchMode) {
        CGFloat x = 16;
        for (UIButton *c in _chips) {
            CGFloat w = ceil([c sizeThatFits:CGSizeMake(400, 32)].width);
            c.frame = CGRectMake(x, 0, w, 32);
            x += w + 8;
        }
        _chipBar.frame = CGRectMake(0, y, W, 32);
        _chipBar.contentSize = CGSizeMake(x + 8, 32);
        y += 32 + 8;
    }
    _head.frame = CGRectMake([self column].origin.x, 0, W, y);
}
// 24.12 (iPad): the page is a column in the middle of a wide screen; a finger beside it still scrolls the list
- (CGRect)column {
    CGFloat w = self.view.bounds.size.width, x = MAX(0, CLDPageSide(w, 16) - 16);
    return CGRectMake(x, 0, w - x * 2, self.view.bounds.size.height);
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect b = self.view.bounds, col = [self column];
    [self layoutHead];
    CGFloat top = CGRectGetMaxY(_head.frame);
    if (col.origin.x > 0 && _table.panGestureRecognizer.view != self.view) [self.view addGestureRecognizer:_table.panGestureRecognizer];
    BOOL turned = _table.frame.size.width > 0 && fabs(_table.frame.size.width - col.size.width) > 0.5;
    _table.frame = CGRectMake(col.origin.x, top, col.size.width, MAX(0, b.size.height - top));
    if (turned) [_table reloadData];   // its cards are measured by the list's width
    CGFloat room = (self.inTab ? self.bottomRoom : self.view.safeAreaInsets.bottom) + 8;
    _mini.frame = CGRectMake(col.origin.x + 12, b.size.height - room - 68, col.size.width - 24, 68);
    _table.contentInset = UIEdgeInsetsMake(0, 0, room + (_mini.hidden ? 0 : 76), 0);
    _table.scrollIndicatorInsets = _table.contentInset;
}
- (void)modeChanged {
    [self paintChips];
    [self.view setNeedsLayout];
    [self.view layoutIfNeeded];
    [_table reloadData];
}
- (void)textFieldDidBeginEditing:(__unused UITextField *)f { [self modeChanged]; }
- (void)textFieldDidEndEditing:(__unused UITextField *)f { [self modeChanged]; }
- (BOOL)textFieldShouldReturn:(UITextField *)f {
    [f resignFirstResponder];
    NSString *q = [f.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (q.length) [self runSearch:q];
    return YES;
}
- (BOOL)textFieldShouldClear:(__unused UITextField *)f { _query = nil; _found = nil; dispatch_async(dispatch_get_main_queue(), ^{ [self modeChanged]; }); return YES; }
// 2.1.98 (owner: «зависания при попытке напечатать текст»): as in the reference, the search runs from the keyboard's
// «Найти»; typing reloads nothing, an emptied field takes the results away
- (void)typed {
    NSString *typed = _search.text ?: @"";
    if (!typed.length && (_query || _found)) { _query = nil; _found = nil; [_table reloadData]; }
}
- (void)chip:(UIButton *)c {
    if (c.tag == _source) return;
    [[UISelectionFeedbackGenerator new] selectionChanged];
    _source = (CLDMusicSource)c.tag;
    [self paintChips];
    NSString *q = _query;
    _query = nil;
    if (q.length) [self runSearch:q]; else [_table reloadData];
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
    [[UISelectionFeedbackGenerator new] selectionChanged];
    __weak CLDMusicPageVC *ws = self;
    CLDRecsBuild(YES, ^{ [ws reloadHome]; });
    [_table reloadData];
}

// home: «Понравившиеся» · «Для тебя» · «Недавно играло»; searching: one list
- (NSInteger)numberOfSectionsInTableView:(__unused UITableView *)tv { return self.searchMode ? 1 : 3; }
- (NSInteger)tableView:(__unused UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    if (self.searchMode) return _found.count ? (NSInteger)_found.count : 1;
    if (s == 2) return CLDRecent().count ? 1 : 0;
    return s == 0 ? 2 : 1;
}
- (CGFloat)tableView:(__unused UITableView *)tv heightForRowAtIndexPath:(NSIndexPath *)ip {
    if (self.searchMode) return _found.count ? 70 : 96;
    if (ip.section == 0) return ip.row == 0 ? 128 : 80;
    if (ip.section == 1 && !gRecs.count) return 96;
    return 160 + 52 + 8;
}
- (CGFloat)tableView:(__unused UITableView *)tv heightForHeaderInSection:(NSInteger)s {
    if (self.searchMode || s == 0) return 0.01;
    if (s == 2 && !CLDRecent().count) return 0.01;
    return 56;
}
- (CGFloat)tableView:(__unused UITableView *)tv heightForFooterInSection:(__unused NSInteger)s { return 0.01; }
- (UIView *)tableView:(__unused UITableView *)tv viewForFooterInSection:(__unused NSInteger)s { return [UIView new]; }
- (UIView *)tableView:(UITableView *)tv viewForHeaderInSection:(NSInteger)s {
    if (self.searchMode || s == 0 || (s == 2 && !CLDRecent().count)) return [UIView new];
    CLDTheme *t = CLDTheme.shared;
    UIView *h = [[UIView alloc] initWithFrame:CGRectMake(0, 0, tv.bounds.size.width, 56)];
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(20, 14, tv.bounds.size.width - 160, 30)];
    l.text = s == 1 ? CLDL(@"Для тебя") : CLDL(@"Недавно играло");
    l.font = [t displayFontOfSize:22 weight:UIFontWeightSemibold];
    l.textColor = t.textPrimary;
    [h addSubview:l];
    if (s == 1) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        [b setTitle:CLDL(@"Обновить") forState:UIControlStateNormal];
        b.titleLabel.font = [t bodyFontOfSize:16 weight:UIFontWeightMedium];
        b.tintColor = t.accentBright;
        CGFloat w = [b sizeThatFits:CGSizeMake(160, 40)].width + 8;
        b.frame = CGRectMake(tv.bounds.size.width - 16 - w, 10, w, 40);
        b.enabled = !gRecsBusy;
        [b addTarget:self action:@selector(refreshRecs) forControlEvents:UIControlEventTouchUpInside];
        [h addSubview:b];
    }
    return h;
}
- (UITableViewCell *)note:(NSString *)text spinner:(BOOL)spin {
    CLDTheme *t = CLDTheme.shared;
    UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    c.backgroundColor = UIColor.clearColor;
    c.selectionStyle = UITableViewCellSelectionStyleNone;
    c.textLabel.text = text;
    c.textLabel.numberOfLines = 0;
    c.textLabel.textAlignment = NSTextAlignmentCenter;
    c.textLabel.font = [t bodyFontOfSize:15 weight:UIFontWeightRegular];
    c.textLabel.textColor = t.textMuted;
    if (spin) {
        UIActivityIndicatorView *a = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
        a.color = t.textMuted;
        [a startAnimating];
        a.center = CGPointMake(_table.bounds.size.width / 2, 48);
        [c.contentView addSubview:a];
    }
    return c;
}
- (UITableViewCell *)likedCard {
    // 2.1.98: the reference's «Понравившиеся» — the accent running darker to the far corner, 28 pt corners, a big heart, the
    // words in the colour that stands on the accent, and a play button once there is something to play
    CLDTheme *t = CLDTheme.shared;
    UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    c.backgroundColor = UIColor.clearColor;
    c.selectionStyle = UITableViewCellSelectionStyleNone;
    UIColor *primary = t.accentBright;
    CGFloat pr = 0, pg = 0, pb = 0, pa = 1;
    [primary getRed:&pr green:&pg blue:&pb alpha:&pa];
    UIColor *on = 0.2126 * pr + 0.7152 * pg + 0.0722 * pb > 0.6 ? [UIColor colorWithWhite:0.08 alpha:1] : UIColor.whiteColor;
    CGFloat W = _table.bounds.size.width - 32;
    UIView *box = [[UIView alloc] initWithFrame:CGRectMake(16, 4, W, 120)];
    box.layer.cornerRadius = 28;
    box.layer.cornerCurve = kCACornerCurveContinuous;
    box.clipsToBounds = YES;
    CAGradientLayer *g = [CAGradientLayer layer];
    g.name = @"cld.music.liked";
    g.frame = box.bounds;
    g.colors = @[(id)primary.CGColor, (id)CLDMix(primary, UIColor.blackColor, 0.28).CGColor];
    g.startPoint = CGPointZero;
    g.endPoint = CGPointMake(1, 1);
    [box.layer addSublayer:g];
    UIImageView *heart = [[UIImageView alloc] initWithImage:CLDMSym(@"heart.fill", 44)];
    heart.tintColor = on;
    heart.contentMode = UIViewContentModeCenter;
    heart.frame = CGRectMake(22, 30, 60, 60);
    NSUInteger n = CLDLikedTracks().count;
    CGFloat tw = W - 98 - (n ? 92 : 24);
    UILabel *title = [UILabel new];
    title.text = CLDL(@"Понравившиеся");
    title.font = [t displayFontOfSize:21 weight:UIFontWeightBold];
    title.textColor = on;
    UILabel *sub = [UILabel new];
    sub.text = n ? [NSString stringWithFormat:@"%lu %@", (unsigned long)n, CLDL(@"треков")] : CLDL(@"Лайкай треки, они скачаются и будут играть без сети");
    sub.numberOfLines = n ? 1 : 3;
    sub.font = [t bodyFontOfSize:(n ? 14 : 13) weight:UIFontWeightRegular];
    sub.textColor = [on colorWithAlphaComponent:0.8];
    CGFloat th = ceil(title.font.lineHeight), sh = MIN(64, ceil([sub sizeThatFits:CGSizeMake(tw, 200)].height));
    CGFloat ty = floor((120 - (th + 4 + sh)) / 2);
    title.frame = CGRectMake(98, ty, tw, th);
    sub.frame = CGRectMake(98, ty + th + 4, tw, sh);
    for (UIView *v in @[heart, title, sub]) [box addSubview:v];
    if (n) {
        UIButton *play = [UIButton buttonWithType:UIButtonTypeSystem];
        play.frame = CGRectMake(W - 20 - 56, 32, 56, 56);
        play.backgroundColor = on;
        play.tintColor = primary;
        play.layer.cornerRadius = 20;
        play.layer.cornerCurve = kCACornerCurveContinuous;
        [play setImage:CLDMSym(@"play.fill", 23) forState:UIControlStateNormal];
        [play addTarget:self action:@selector(playLiked) forControlEvents:UIControlEventTouchUpInside];
        [box addSubview:play];
    }
    [c.contentView addSubview:box];
    return c;
}
- (void)importTap { CLDMusicImportFiles(self); }
- (void)playLiked {
    [[UIImpactFeedbackGenerator new] impactOccurred];
    NSArray *all = CLDLikedTracks();
    if (all.count) CLDMusicPlayList(all, 0, CLDL(@"Понравившиеся"));
}
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    __weak CLDMusicPageVC *ws = self;
    if (self.searchMode) {
        if (!_query.length) return [self note:CLDL(@"Найди трек в TikTok, SoundCloud или YouTube Music") spinner:NO];
        if (_searching) return [self note:nil spinner:YES];
        if (_failed && gVMNoKey && (_source == CLDMusicSourceAPI || _source == CLDMusicSourcePodcast))
            return [self note:CLDL(@"API-ключ музыки не настроен. Выбери другой источник") spinner:NO];
        if (_failed) return [self note:CLDL(@"Поиск не сработал. Проверь интернет или выбери другой источник") spinner:NO];
        if (!_found.count) return [self note:CLDL(@"Ничего не нашлось") spinner:NO];
        CLDMusicRow *c = [tv dequeueReusableCellWithIdentifier:@"r" forIndexPath:ip];
        NSDictionary *t = _found[(NSUInteger)ip.row];
        [c fill:t];
        c.first = ip.row == 0;
        c.last = (NSUInteger)ip.row + 1 >= _found.count;
        [c setNeedsLayout];
        c.onHeart = ^{ CLDMusicPageVC *s = ws; CLDMusicToggleLike(t, s); [s->_table reloadData]; };
        return c;
    }
    if (ip.section == 0 && ip.row == 1) {
        UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        c.backgroundColor = UIColor.clearColor;
        c.selectionStyle = UITableViewCellSelectionStyleNone;
        [c.contentView addSubview:CLDImportCard(_table.bounds.size.width - 32, self, @selector(importTap))];
        return c;
    }
    if (ip.section == 0) return [self likedCard];
    if (ip.section == 1 && !gRecs.count)
        return gRecsBusy ? [self note:nil spinner:YES] : [self note:CLDL(@"Послушай или лайкни пару треков, и здесь появится подборка") spinner:NO];
    CLDMusicShelf *c = [tv dequeueReusableCellWithIdentifier:@"s" forIndexPath:ip];
    NSArray *list = ip.section == 1 ? gRecs : [CLDRecent() copy];
    c.tracks = list;
    NSString *from = ip.section == 1 ? CLDL(@"Для тебя") : CLDL(@"Недавно играло");
    c.onPick = ^(NSInteger i) { [[UISelectionFeedbackGenerator new] selectionChanged]; CLDMusicPlayList(list, i, from); };
    return c;
}
- (void)tableView:(__unused UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    if (self.searchMode) {
        if (!_found.count) return;
        [_search resignFirstResponder];
        CLDMusicPlayList(_found, ip.row, _source == CLDMusicSourceTikTok ? @"TikTok" : _source == CLDMusicSourceYouTube ? @"YouTube Music"
                         : _source == CLDMusicSourceAPI ? CLDL(@"Музыка") : _source == CLDMusicSourcePodcast ? CLDL(@"Подкасты") : @"SoundCloud");
        return;
    }
    if (ip.section == 0 && ip.row == 0) {
        CLDMusicLikedVC *vc = [CLDMusicLikedVC new];
        vc.bottomRoom = self.inTab ? self.bottomRoom : 0;
        [self.navigationController pushViewController:vc animated:YES];
    }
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
    nav.view.alpha = 0;
    [host insertSubview:nav.view belowSubview:branch];
    if (owner) [nav didMoveToParentViewController:owner];
    gTabHost = host;
    gTabBranch = branch;
    [UIView animateWithDuration:0.18 animations:^{ nav.view.alpha = 1; }];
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
