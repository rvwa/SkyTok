// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// The reference's Hear (22.12), ported line for line: what a print is must not change between the phone that marks an
// advert and the phone that listens for it. The only platform part is reading the sound: AVAssetReader hands out the
// track's own rate and channels as 16-bit PCM, and the same plain resampler as the reference brings it to 11025 Hz mono.
#import "CLDHear.h"
#import <AVFoundation/AVFoundation.h>
#import <math.h>

#define WINDOW 1024
#define HOP 512
#define FAN 3
#define REACH 30
static const int kBands[] = { 10, 20, 40, 80, 160, 300 };
#define NBANDS 5

#pragma mark - the sound

typedef struct { float step, carried, sum; int counted; int16_t *kept; size_t size, cap, most; } CLDResampler;

static void CLDResamplerFrom(CLDResampler *r, double rate) { r->step = (float)(rate / CLD_HEAR_RATE); }
static BOOL CLDResamplerFull(CLDResampler *r) { return r->size >= r->most; }
static void CLDResamplerAdd(CLDResampler *r, float sample) {
    r->sum += sample;
    r->counted++;
    r->carried += 1.0f;
    if (r->carried >= r->step) {
        r->carried -= r->step;
        if (r->size == r->cap) {
            size_t cap = r->cap ? r->cap * 2 : CLD_HEAR_RATE * 30;
            int16_t *grown = realloc(r->kept, cap * sizeof(int16_t));
            if (!grown) return;
            r->kept = grown;
            r->cap = cap;
        }
        float v = r->sum / r->counted;
        r->kept[r->size++] = (int16_t)fmaxf(-32768.f, fminf(32767.f, v));
        r->sum = 0;
        r->counted = 0;
    }
}

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
NSData *CLDHearSound(NSString *path, long long longestMs) {
    @autoreleasepool {
        AVURLAsset *asset = [AVURLAsset URLAssetWithURL:[NSURL fileURLWithPath:path] options:nil];
        AVAssetTrack *track = [asset tracksWithMediaType:AVMediaTypeAudio].firstObject;
        if (!track) return nil;
        NSError *err = nil;
        AVAssetReader *reader = [AVAssetReader assetReaderWithAsset:asset error:&err];
        if (!reader) return nil;
        NSDictionary *pcm = @{ AVFormatIDKey: @(kAudioFormatLinearPCM), AVLinearPCMBitDepthKey: @16, AVLinearPCMIsFloatKey: @NO,
                               AVLinearPCMIsBigEndianKey: @NO, AVLinearPCMIsNonInterleaved: @NO };
        AVAssetReaderTrackOutput *output = [AVAssetReaderTrackOutput assetReaderTrackOutputWithTrack:track outputSettings:pcm];
        output.alwaysCopiesSampleData = NO;
        if (![reader canAddOutput:output]) return nil;
        [reader addOutput:output];
        if (![reader startReading]) return nil;
        CLDResampler r = {0};
        long long most = longestMs * CLD_HEAR_RATE / 1000;
        r.most = (size_t)MAX(0, MIN(most, (long long)INT32_MAX / 2));
        CLDResamplerFrom(&r, 44100);
        double rateSet = 0;
        int16_t *chunk = NULL;
        size_t chunkCap = 0;
        CMSampleBufferRef sb = NULL;
        while (!CLDResamplerFull(&r) && (sb = [output copyNextSampleBuffer])) {
            const AudioStreamBasicDescription *f = CMAudioFormatDescriptionGetStreamBasicDescription(CMSampleBufferGetFormatDescription(sb));
            CMBlockBufferRef bb = CMSampleBufferGetDataBuffer(sb);
            size_t len = bb ? CMBlockBufferGetDataLength(bb) : 0;
            int channels = f && f->mChannelsPerFrame ? (int)f->mChannelsPerFrame : 1;
            if (f && f->mSampleRate > 0 && f->mSampleRate != rateSet) { rateSet = f->mSampleRate; CLDResamplerFrom(&r, rateSet); }
            if (len >= 2) {
                if (len > chunkCap) { int16_t *g = realloc(chunk, len); if (g) { chunk = g; chunkCap = len; } }
                if (chunk && len <= chunkCap && CMBlockBufferCopyDataBytes(bb, 0, len, chunk) == kCMBlockBufferNoErr) {
                    size_t frames = len / sizeof(int16_t) / (size_t)channels;
                    for (size_t i = 0; i < frames && !CLDResamplerFull(&r); i++) {
                        int sum = 0;
                        for (int c = 0; c < channels; c++) sum += chunk[i * channels + c];
                        CLDResamplerAdd(&r, sum / (float)channels);
                    }
                }
            }
            CFRelease(sb);
        }
        [reader cancelReading];
        free(chunk);
        size_t n = MIN(r.size, r.most);
        NSData *out = n ? [NSData dataWithBytes:r.kept length:n * sizeof(int16_t)] : nil;
        free(r.kept);
        return out;
    }
}
#pragma clang diagnostic pop

#pragma mark - peaks and pairs

static void CLDFFT(float *re, float *im, int n) {
    for (int i = 1, j = 0; i < n; i++) {
        int bit = n >> 1;
        for (; (j & bit) != 0; bit >>= 1) j ^= bit;
        j ^= bit;
        if (i < j) {
            float t = re[i]; re[i] = re[j]; re[j] = t;
            t = im[i]; im[i] = im[j]; im[j] = t;
        }
    }
    for (int len = 2; len <= n; len <<= 1) {
        double angle = -2 * M_PI / len;
        float wr = (float)cos(angle), wi = (float)sin(angle);
        for (int i = 0; i < n; i += len) {
            float cr = 1.f, ci = 0.f;
            for (int k = 0; k < len / 2; k++) {
                int a = i + k, b = i + k + len / 2;
                float xr = re[b] * cr - im[b] * ci, xi = re[b] * ci + im[b] * cr;
                re[b] = re[a] - xr;
                im[b] = im[a] - xi;
                re[a] += xr;
                im[a] += xi;
                float nr = cr * wr - ci * wi;
                ci = cr * wi + ci * wr;
                cr = nr;
            }
        }
    }
}

// The strong peaks: (step, bin) pairs flattened.
static NSData *CLDPoints(NSData *sound) {
    const int16_t *s = sound.bytes;
    size_t len = sound.length / sizeof(int16_t);
    NSMutableData *out = [NSMutableData data];
    if (len < WINDOW) return out;
    static float shape[WINDOW];
    static dispatch_once_t once;
    dispatch_once(&once, ^{ for (int i = 0; i < WINDOW; i++) shape[i] = (float)(0.5 - 0.5 * cos(2 * M_PI * i / (WINDOW - 1))); });
    float re[WINDOW], im[WINDOW], best[NBANDS];
    int at[NBANDS];
    for (long long step = 0; step * HOP + WINDOW <= (long long)len; step++) {
        long long base = step * HOP;
        for (int i = 0; i < WINDOW; i++) { re[i] = s[base + i] * shape[i]; im[i] = 0.f; }
        CLDFFT(re, im, WINDOW);
        float mean = 0.f;
        for (int b = 0; b < NBANDS; b++) {
            best[b] = 0.f;
            at[b] = kBands[b];
            for (int k = kBands[b]; k < kBands[b + 1]; k++) {
                float power = re[k] * re[k] + im[k] * im[k];
                if (power > best[b]) { best[b] = power; at[b] = k; }
            }
            mean += best[b];
        }
        mean /= NBANDS;
        for (int b = 0; b < NBANDS; b++) {
            if (best[b] >= 1.5f * mean && best[b] > 1e7f) { int32_t p[2] = { (int32_t)step, at[b] }; [out appendBytes:p length:sizeof p]; }
        }
    }
    return out;
}

static NSData *CLDPairs(NSData *points, int fromStep, int toStep) {
    const int32_t *p = points.bytes;
    size_t n = points.length / (2 * sizeof(int32_t));
    NSMutableData *out = [NSMutableData data];
    for (size_t i = 0; i < n; i++) {
        int32_t as = p[2 * i], ab = p[2 * i + 1];
        if (as < fromStep || as >= toStep) continue;
        int made = 0;
        for (size_t j = i + 1; j < n && made < FAN; j++) {
            int32_t bs = p[2 * j], bbin = p[2 * j + 1];
            int dt = bs - as;
            if (dt <= 0) continue;
            if (dt > REACH) break;
            if (bs >= toStep) break;
            int32_t pair[2] = { (ab << 15) | (bbin << 6) | dt, as - fromStep };
            [out appendBytes:pair length:sizeof pair];
            made++;
        }
    }
    return out;
}

NSArray<NSNumber *> *CLDHearPrint(NSData *sound, long long fromMs, long long toMs) {
    int a = (int)(fromMs / CLD_HEAR_STEP_MS), b = (int)ceil(toMs / CLD_HEAR_STEP_MS);
    NSData *flat = CLDPairs(CLDPoints(sound), a, b);
    const int32_t *v = flat.bytes;
    size_t n = flat.length / sizeof(int32_t);
    NSMutableArray *out = [NSMutableArray arrayWithCapacity:n];
    for (size_t i = 0; i < n; i++) [out addObject:@(v[i])];
    return out;
}

#pragma mark - the index

@implementation CLDHearIndex {
    NSMutableDictionary<NSNumber *, NSMutableData *> *_byHash;   // hash → int64 entries (id << 20 | step)
    NSMutableDictionary<NSNumber *, NSNumber *> *_sizes, *_lengths;
}
- (instancetype)init {
    if ((self = [super init])) { _byHash = [NSMutableDictionary dictionary]; _sizes = [NSMutableDictionary dictionary]; _lengths = [NSMutableDictionary dictionary]; }
    return self;
}
- (BOOL)empty { return _sizes.count == 0; }
- (void)addID:(long long)pid length:(long long)lengthMs hashes:(NSArray<NSNumber *> *)flat {
    _sizes[@(pid)] = @(flat.count / 2);
    _lengths[@(pid)] = @(lengthMs);
    for (NSUInteger i = 0; i + 1 < flat.count; i += 2) {
        int64_t entry = ((int64_t)pid << 20) | (flat[i + 1].intValue & 0xFFFFF);
        NSNumber *h = @(flat[i].intValue);
        NSMutableData *was = _byHash[h];
        if (!was) { was = [NSMutableData data]; _byHash[h] = was; }
        if (was.length / sizeof(int64_t) >= 64) continue;
        [was appendBytes:&entry length:sizeof entry];
    }
}
- (NSArray<NSArray<NSNumber *> *> *)findIn:(NSData *)sound {
    NSData *video = CLDPairs(CLDPoints(sound), 0, INT32_MAX);
    const int32_t *v = video.bytes;
    size_t n = video.length / sizeof(int32_t);
    NSMutableDictionary<NSNumber *, NSNumber *> *votes = [NSMutableDictionary dictionary];
    for (size_t i = 0; i + 1 < n; i += 2) {
        NSMutableData *hits = _byHash[@(v[i])];
        if (!hits) continue;
        const int64_t *e = hits.bytes;
        size_t m = hits.length / sizeof(int64_t);
        for (size_t k = 0; k < m; k++) {
            int64_t pid = (int64_t)((uint64_t)e[k] >> 20);
            int offset = v[i + 1] - (int)(e[k] & 0xFFFFF);
            NSNumber *key = @((pid << 24) | ((offset + 0x800000) & 0xFFFFFF));
            votes[key] = @(votes[key].intValue + 1);
        }
    }
    NSMutableDictionary<NSNumber *, NSArray<NSNumber *> *> *best = [NSMutableDictionary dictionary];
    [votes enumerateKeysAndObjectsUsingBlock:^(NSNumber *key, NSNumber *count, __unused BOOL *stop) {
        int64_t pid = (int64_t)((uint64_t)key.longLongValue >> 24);
        int offset = (int)(key.longLongValue & 0xFFFFFF) - 0x800000;
        int need = MAX(12, (int)lroundf(0.15f * self->_sizes[@(pid)].intValue));
        if (count.intValue < need) return;
        NSArray *known = best[@(pid)];
        if (!known || count.intValue > [known[1] intValue]) best[@(pid)] = @[@(offset), count];
    }];
    NSMutableArray *out = [NSMutableArray array];
    [best enumerateKeysAndObjectsUsingBlock:^(NSNumber *pid, NSArray<NSNumber *> *o, __unused BOOL *stop) {
        long long start = MAX(0, llround(o[0].intValue * CLD_HEAR_STEP_MS));
        long long length = self->_lengths[pid].longLongValue;
        [out addObject:@[@(start), @(start + length), @(-pid.longLongValue)]];
    }];
    return out;
}
@end
