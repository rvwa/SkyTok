// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// «Пропуск спонсоров» by SOUND (2.1.6, owner: «по звуку распознаёт очень точно эти баннеры… я прикреплю звуки rubup,
// musor drop, natria vpn»; «скип рекламы не работает»). The 2.1.4 version read the video's captions only, and most videos
// have none. Now the sound itself is matched:
//   • what TikTok's player sends to the speaker is read where it leaves the app: its AudioUnit render callback and
//     AudioQueue buffers (CLDRebind: only TikTok's own calls are redirected, the audio itself is never changed). The
//     audio thread only copies samples into a ring buffer — no locks, no allocation, nothing Objective-C;
//   • a background queue turns it into an audio fingerprint ten times a second (Haitsma & Kalker's: 8 kHz mono, a 256 ms
//     Hann window every 16 ms, 33 log-spaced bands between 300 Hz and 2 kHz, one 32-bit word per frame from the signs of
//     the band-energy differences across bands and time) — robust to volume, codec and a voice on top;
//   • the owner's three clips (CLDSponsorSounds.h) go through the very same pipeline once; a 2.5 s stretch of the live
//     fingerprint matching one of them (bit error rate under 0.3) is that sponsor's insert, and where in the clip it is
//     says how much of it is left: the feed jumps past its end (CLDSponsorSkip.x).
#import <Foundation/Foundation.h>
#import <AVFoundation/AVFoundation.h>
#import <AudioToolbox/AudioToolbox.h>
#import <Accelerate/Accelerate.h>
#import <QuartzCore/QuartzCore.h>
#import <stdatomic.h>
#import <mach/mach_time.h>
#import "CLDRebind.h"
#import "CLDLogger.h"

#define FP_SR    8000.0
#define FP_LOG2N 11
#define FP_N     (1 << FP_LOG2N)   // 2048 samples = 256 ms
#define FP_HOP   128               // 16 ms
#define FP_BANDS 33
#define FP_K     160               // frames compared at once (2.56 s)
#define FP_THR   0.30              // bit error rate that still counts as the same sound

#pragma mark - the ring (audio thread → analyser)

#define RING (1u << 19)            // 524288 mono samples, ~11 s at 48 kHz
static float gRing[RING];
static _Atomic uint64_t gWritten;  // samples written so far
static _Atomic uint32_t gRingRate; // their sample rate
static _Atomic uintptr_t gSource;  // the unit / queue that writes (one at a time)
static _Atomic uint64_t gSourceAt; // when it last wrote (mach time)
static _Atomic bool gWanted;       // a listener runs (otherwise the audio thread copies nothing)
static _Atomic bool gSrcEngine;    // 2.1.7: the current writer is the player's own processor (it wins over outputs)
static bool gWantSponsor, gWantBeat;

static void CLDRingPush(uintptr_t source, const AudioStreamBasicDescription *f, const AudioBufferList *abl, uint32_t frames) {
    if (!atomic_load_explicit(&gWanted, memory_order_relaxed) || !f || !abl || !frames || f->mFormatID != kAudioFormatLinearPCM) return;
    uint64_t now = mach_absolute_time();
    uintptr_t cur = atomic_load_explicit(&gSource, memory_order_relaxed);
    if (cur != source) {
        // Another output took over only when the current one has been silent for a while (about half a second).
        static mach_timebase_info_data_t tb;
        if (!tb.denom) mach_timebase_info(&tb);
        uint64_t idle = (now - atomic_load_explicit(&gSourceAt, memory_order_relaxed)) * tb.numer / tb.denom;
        if (cur && idle < 500000000ull) return;
        atomic_store(&gSource, source);
        atomic_store(&gSrcEngine, false);
    }
    atomic_store_explicit(&gSourceAt, now, memory_order_relaxed);
    atomic_store_explicit(&gRingRate, (uint32_t)f->mSampleRate, memory_order_relaxed);
    BOOL isFloat = (f->mFormatFlags & kAudioFormatFlagIsFloat) != 0, nonInter = (f->mFormatFlags & kAudioFormatFlagIsNonInterleaved) != 0;
    uint32_t bits = f->mBitsPerChannel, ch = MAX(1u, f->mChannelsPerFrame);
    uint64_t w = atomic_load_explicit(&gWritten, memory_order_relaxed);
    for (uint32_t i = 0; i < frames; i++) {
        float s = 0;
        if (isFloat && bits == 32) {
            if (nonInter) {
                uint32_t nb = MIN(abl->mNumberBuffers, 2u);
                for (uint32_t b = 0; b < nb; b++) if (abl->mBuffers[b].mData && abl->mBuffers[b].mDataByteSize >= (i + 1) * 4) s += ((const float *)abl->mBuffers[b].mData)[i];
                s /= MAX(1u, nb);
            } else if (abl->mBuffers[0].mData && abl->mBuffers[0].mDataByteSize >= (i + 1) * ch * 4) {
                const float *p = (const float *)abl->mBuffers[0].mData + i * ch;
                for (uint32_t c = 0; c < ch && c < 2; c++) s += p[c];
                s /= MIN(ch, 2u);
            }
        } else if (!isFloat && bits == 16) {
            if (nonInter) {
                if (abl->mBuffers[0].mData && abl->mBuffers[0].mDataByteSize >= (i + 1) * 2) s = ((const int16_t *)abl->mBuffers[0].mData)[i] / 32768.0f;
            } else if (abl->mBuffers[0].mData && abl->mBuffers[0].mDataByteSize >= (i + 1) * ch * 2) {
                const int16_t *p = (const int16_t *)abl->mBuffers[0].mData + i * ch;
                s = (ch >= 2 ? (p[0] + p[1]) * 0.5f : p[0]) / 32768.0f;
            }
        } else return;   // a format the fingerprint does not read
        gRing[(w + i) & (RING - 1)] = s;
    }
    atomic_store_explicit(&gWritten, w + frames, memory_order_release);
}

// 2.1.7: planar float samples from TikTok's own player audio processor (below). Same arbitration as above.
static void CLDRingPushPlanar(uintptr_t source, float *const *data, int channels, int frames, int rate) {
    if (!atomic_load_explicit(&gWanted, memory_order_relaxed) || !data || !data[0] || frames <= 0 || rate < 8000 || rate > 192000) return;
    uint64_t now = mach_absolute_time();
    uintptr_t cur = atomic_load_explicit(&gSource, memory_order_relaxed);
    if (cur != source) {
        static mach_timebase_info_data_t tb;
        if (!tb.denom) mach_timebase_info(&tb);
        uint64_t idle = (now - atomic_load_explicit(&gSourceAt, memory_order_relaxed)) * tb.numer / tb.denom;
        // The decoded track of the video wins over a speaker output at once; another track waits for a pause.
        if (cur && idle < 500000000ull && atomic_load_explicit(&gSrcEngine, memory_order_relaxed)) return;
        atomic_store(&gSource, source);
        atomic_store(&gSrcEngine, true);
    }
    atomic_store_explicit(&gSourceAt, now, memory_order_relaxed);
    atomic_store_explicit(&gRingRate, (uint32_t)rate, memory_order_relaxed);
    const float *l = data[0], *r = channels >= 2 ? data[1] : NULL;
    uint64_t w = atomic_load_explicit(&gWritten, memory_order_relaxed);
    for (int i = 0; i < frames; i++) gRing[(w + i) & (RING - 1)] = r ? (l[i] + r[i]) * 0.5f : l[i];
    atomic_store_explicit(&gWritten, w + (uint64_t)frames, memory_order_release);
}

#pragma mark - TikTok's player audio processor (2.1.7)

// Owner, 2.1.7: «пропуск рекламы не работает… чтобы реклама пропускалась именно по звуку, идеально распознавая его».
// TikTok's player (TTVideoEngine) has a hook of its own for the decoded sound: -setAudioProcessor: takes an
// EngineAudioWrapper — open(ctx, samplerate, channels, duration), process(ctx, float **planar, samples, timestamp),
// close(ctx), release(ctx), ctx (types read from TikTok 47.8: -[TTKPlayVideoAudioMetricsManager
// processAudioMetricsWithContext:audioData:samples:timeStamp:] is «v44@0:8^{…}16^^f24i32q36», and TikTok's own
// loudness meter is installed exactly this way). The mod's processor sits in front of TikTok's: TikTok's runs first,
// with the same arguments, then the samples are copied into the ring. Nothing is changed in the sound. This is the
// decoded track of the video itself — the sound the fingerprint is compared against — wherever TikTok sends it on.
typedef struct CLDEngineAudioWrapper {
    void (*open)(void *ctx, int samplerate, int channels, int duration);
    void (*process)(void *ctx, float **data, int samples, int64_t timestamp);
    void (*close)(void *ctx);
    void (*release)(void *ctx);
    void *context;
} CLDEngineAudioWrapper;
#define CLD_CHAIN_MAGIC 0x534B5954u   // 'SKYT'
typedef struct {
    CLDEngineAudioWrapper pub;        // handed to the engine; pub.context points back here
    uint32_t magic;
    CLDEngineAudioWrapper *inner;     // TikTok's own processor (or NULL): points at innerCopy
    CLDEngineAudioWrapper innerCopy;  // 2.1.9: a copy, so TikTok freeing or reusing its struct never reaches the mod
    _Atomic int rate, channels;
} CLDChain;

static void cld_eng_open(void *ctx, int sr, int ch, int dur) {
    CLDChain *c = ctx;
    if (!c || c->magic != CLD_CHAIN_MAGIC) return;
    if (sr >= 8000 && sr <= 192000) atomic_store(&c->rate, sr);
    if (ch >= 1 && ch <= 8) atomic_store(&c->channels, ch);
    if (c->inner && c->inner->open) c->inner->open(c->inner->context, sr, ch, dur);
}
static void cld_eng_process(void *ctx, float **data, int samples, int64_t ts) {
    CLDChain *c = ctx;
    if (!c || c->magic != CLD_CHAIN_MAGIC) return;
    if (c->inner && c->inner->process) c->inner->process(c->inner->context, data, samples, ts);
    int rate = atomic_load_explicit(&c->rate, memory_order_relaxed), ch = atomic_load_explicit(&c->channels, memory_order_relaxed);
    if (data && samples > 0 && samples <= 32768 && rate) CLDRingPushPlanar((uintptr_t)c, data, ch, samples, rate);
}
static void cld_eng_close(void *ctx) {
    CLDChain *c = ctx;
    if (!c || c->magic != CLD_CHAIN_MAGIC) return;
    if (c->inner && c->inner->close) c->inner->close(c->inner->context);
}
static void cld_eng_release(void *ctx) {
    CLDChain *c = ctx;
    if (!c || c->magic != CLD_CHAIN_MAGIC) return;
    if (c->inner && c->inner->release) c->inner->release(c->inner->context);
    c->magic = 0;
    free(c);
}

// What -[TTVideoEngine setAudioProcessor:] should get instead of `inner` (TikTok's processor, NULL for none): a new
// processor of the mod with TikTok's inside; `inner` itself when it already is the mod's.
BOOL CLDSponsorEngineIsOurs(void *wrapper) {
    CLDEngineAudioWrapper *w = wrapper;
    return w && w->context && w->process == cld_eng_process;
}
void *CLDSponsorEngineWrap(void *inner) {
    CLDEngineAudioWrapper *w = inner;
    if (CLDSponsorEngineIsOurs(inner)) return inner;
    CLDChain *c = calloc(1, sizeof *c);
    if (!c) return inner;
    c->pub.open = cld_eng_open; c->pub.process = cld_eng_process; c->pub.close = cld_eng_close; c->pub.release = cld_eng_release;
    c->pub.context = c;
    c->magic = CLD_CHAIN_MAGIC;
    if (w) { c->innerCopy = *w; c->inner = &c->innerCopy; }
    atomic_store(&c->rate, 44100);
    atomic_store(&c->channels, 2);
    return &c->pub;
}
BOOL CLDSponsorAudioWanted(void) { return atomic_load_explicit(&gWanted, memory_order_relaxed); }
// Has the sound of a player been coming in within the last `seconds`?
BOOL CLDSponsorAudioHeard(double seconds) {
    uint64_t at = atomic_load_explicit(&gSourceAt, memory_order_relaxed);
    static mach_timebase_info_data_t tb;
    if (!tb.denom) mach_timebase_info(&tb);
    return at && (double)(mach_absolute_time() - at) * tb.numer / tb.denom < seconds * 1e9;
}

// 2.1.7: for the phrase listener (CLDSponsorSpeech.m): the mono samples written since `*cursor` (at most `max`), their
// rate in `*rate`. A reader that fell far behind starts again half a second before now.
size_t CLDSponsorAudioRead(uint64_t *cursor, float *out, size_t max, uint32_t *rate) {
    uint64_t w = atomic_load_explicit(&gWritten, memory_order_acquire);
    uint32_t r = atomic_load_explicit(&gRingRate, memory_order_relaxed);
    if (rate) *rate = r;
    if (!cursor || !out || !max || !r) return 0;
    if (*cursor > w || w - *cursor > RING / 2) *cursor = w > r / 2 ? w - r / 2 : 0;
    size_t n = (size_t)MIN((uint64_t)max, w - *cursor);
    for (size_t i = 0; i < n; i++) out[i] = gRing[(*cursor + i) & (RING - 1)];
    *cursor += n;
    return n;
}
// 2.1.7: the phrase listener needs the samples too, without the fingerprint or the beats running.
static _Atomic bool gWantSpeech;
void CLDSponsorAudioWantSpeech(BOOL on) {
    atomic_store(&gWantSpeech, on);
    atomic_store(&gWanted, gWantSponsor || gWantBeat || on);
}

#pragma mark - catching the player's output

// AudioUnit: the render callback TikTok's player installs is wrapped — TikTok's runs, then its output is copied.
typedef struct { AURenderCallback proc; void *refCon; AudioUnit unit; } CLDWrapped;
#define MAX_UNITS 8
static struct { AudioUnit unit; AudioStreamBasicDescription f; } gUnitFmt[MAX_UNITS];
static const AudioStreamBasicDescription *CLDUnitFormat(AudioUnit u) {
    for (int i = 0; i < MAX_UNITS; i++) if (gUnitFmt[i].unit == u) return &gUnitFmt[i].f;
    return NULL;
}
static void CLDUnitFormatSet(AudioUnit u, const AudioStreamBasicDescription *f) {
    int free = -1;
    for (int i = 0; i < MAX_UNITS; i++) {
        if (gUnitFmt[i].unit == u) { gUnitFmt[i].f = *f; return; }
        if (!gUnitFmt[i].unit && free < 0) free = i;
    }
    if (free >= 0) { gUnitFmt[free].f = *f; gUnitFmt[free].unit = u; }
}

static OSStatus CLDRender(void *ref, AudioUnitRenderActionFlags *flags, const AudioTimeStamp *ts, UInt32 bus, UInt32 frames, AudioBufferList *io) {
    CLDWrapped *w = (CLDWrapped *)ref;
    OSStatus st = w->proc ? w->proc(w->refCon, flags, ts, bus, frames, io) : noErr;
    if (st == noErr && !(flags && (*flags & kAudioUnitRenderAction_OutputIsSilence))) {
        const AudioStreamBasicDescription *f = CLDUnitFormat(w->unit);
        AudioStreamBasicDescription def;
        if (!f) {   // never told: the RemoteIO default on iOS is 32-bit float, non-interleaved
            memset(&def, 0, sizeof def);
            def.mFormatID = kAudioFormatLinearPCM;
            def.mFormatFlags = kAudioFormatFlagIsFloat | kAudioFormatFlagIsNonInterleaved;
            def.mBitsPerChannel = 32;
            def.mChannelsPerFrame = io && io->mNumberBuffers ? io->mNumberBuffers : 1;
            def.mSampleRate = 44100;
            f = &def;
        }
        CLDRingPush((uintptr_t)w->unit, f, io, frames);
    }
    return st;
}

static OSStatus cld_AudioUnitSetProperty(AudioUnit u, AudioUnitPropertyID pid, AudioUnitScope scope, AudioUnitElement el, const void *data, UInt32 size) {
    if (pid == kAudioUnitProperty_StreamFormat && scope == kAudioUnitScope_Input && el == 0 && data && size >= sizeof(AudioStreamBasicDescription))
        CLDUnitFormatSet(u, (const AudioStreamBasicDescription *)data);
    if (pid == kAudioUnitProperty_SetRenderCallback && data && size >= sizeof(AURenderCallbackStruct)) {
        const AURenderCallbackStruct *cb = (const AURenderCallbackStruct *)data;
        if (cb->inputProc && cb->inputProc != CLDRender) {
            CLDWrapped *w = calloc(1, sizeof *w);   // kept for the unit's life (a few per app run)
            if (w) {
                w->proc = cb->inputProc;
                w->refCon = cb->inputProcRefCon;
                w->unit = u;
                AURenderCallbackStruct mine = { CLDRender, w };
                OSStatus st = AudioUnitSetProperty(u, pid, scope, el, &mine, sizeof mine);
                if (st == noErr) return st;
                free(w);
            }
        }
    }
    return AudioUnitSetProperty(u, pid, scope, el, data, size);
}

// AudioQueue: the format is known at creation; each buffer handed to the queue is copied on its way out.
#define MAX_QUEUES 8
static struct { AudioQueueRef q; AudioStreamBasicDescription f; } gQueueFmt[MAX_QUEUES];
static OSStatus cld_AudioQueueNewOutput(const AudioStreamBasicDescription *f, AudioQueueOutputCallback cb, void *ud, CFRunLoopRef rl, CFStringRef mode, UInt32 flags, AudioQueueRef *out) {
    OSStatus st = AudioQueueNewOutput(f, cb, ud, rl, mode, flags, out);
    if (st == noErr && out && *out && f) {
        for (int i = 0; i < MAX_QUEUES; i++) if (!gQueueFmt[i].q || gQueueFmt[i].q == *out) { gQueueFmt[i].q = *out; gQueueFmt[i].f = *f; break; }
    }
    return st;
}
static OSStatus cld_AudioQueueEnqueueBuffer(AudioQueueRef q, AudioQueueBufferRef b, UInt32 n, const AudioStreamPacketDescription *pd) {
    if (b && b->mAudioDataByteSize && atomic_load_explicit(&gWanted, memory_order_relaxed)) {
        for (int i = 0; i < MAX_QUEUES; i++) {
            if (gQueueFmt[i].q != q) continue;
            const AudioStreamBasicDescription *f = &gQueueFmt[i].f;
            if (f->mFormatID == kAudioFormatLinearPCM && f->mBytesPerFrame) {
                AudioBufferList abl = { 1, { { f->mChannelsPerFrame, b->mAudioDataByteSize, b->mAudioData } } };
                CLDRingPush((uintptr_t)q, f, &abl, b->mAudioDataByteSize / f->mBytesPerFrame);
            }
            break;
        }
    }
    return AudioQueueEnqueueBuffer(q, b, n, pd);
}

#pragma mark - the fingerprint

typedef struct {
    double step, pos;              // resampler: input samples per output sample, position in the current one
    double acc; int accN;
    float frame[FP_N]; int head;   // the last FP_N samples at 8 kHz, circular
    long count; int sinceHop;
    float prevE[FP_BANDS]; bool havePrev;
    uint32_t *fp; size_t fpN, fpCap;
} CLDFP;

static FFTSetup gFFT;
static float gWin[FP_N];
static int gBandLo[FP_BANDS + 1];

static void CLDFPSetup(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        gFFT = vDSP_create_fftsetup(FP_LOG2N, kFFTRadix2);
        vDSP_hann_window(gWin, FP_N, vDSP_HANN_NORM);
        for (int b = 0; b <= FP_BANDS; b++) {
            double hz = 300.0 * pow(2000.0 / 300.0, (double)b / FP_BANDS);
            gBandLo[b] = (int)lround(hz / (FP_SR / FP_N));
        }
    });
}

static void CLDFPReset(CLDFP *s, double rate) {
    free(s->fp);
    memset(s, 0, sizeof *s);
    s->step = rate / FP_SR;
}

static void CLDFPFrame(CLDFP *s) {
    float re[FP_N / 2], im[FP_N / 2], w[FP_N];
    int tail = FP_N - s->head;   // oldest first
    vDSP_vmul(s->frame + s->head, 1, gWin, 1, w, 1, tail);
    if (s->head) vDSP_vmul(s->frame, 1, gWin + tail, 1, w + tail, 1, s->head);
    DSPSplitComplex sc = { re, im };
    vDSP_ctoz((const DSPComplex *)w, 2, &sc, 1, FP_N / 2);
    vDSP_fft_zrip(gFFT, &sc, 1, FP_LOG2N, FFT_FORWARD);
    float e[FP_BANDS];
    for (int b = 0; b < FP_BANDS; b++) {
        float sum = 0;
        for (int k = gBandLo[b]; k < gBandLo[b + 1] && k < FP_N / 2; k++) sum += re[k] * re[k] + im[k] * im[k];
        e[b] = sum;
    }
    if (s->havePrev) {
        uint32_t word = 0;
        for (int m = 0; m < 32; m++) {
            float d = (e[m] - e[m + 1]) - (s->prevE[m] - s->prevE[m + 1]);
            if (d > 0) word |= (1u << m);
        }
        if (s->fpN == s->fpCap) {
            size_t cap = s->fpCap ? s->fpCap * 2 : 512;
            uint32_t *n = realloc(s->fp, cap * sizeof(uint32_t));
            if (!n) return;
            s->fp = n; s->fpCap = cap;
        }
        s->fp[s->fpN++] = word;
    }
    memcpy(s->prevE, e, sizeof e);
    s->havePrev = true;
}

// Samples at the source rate in; 8 kHz windows (box-averaged down) out; a word per hop once the window is full.
static void CLDFPFeed(CLDFP *s, const float *in, size_t n) {
    for (size_t i = 0; i < n; i++) {
        s->acc += in[i];
        s->accN++;
        s->pos += 1.0;
        if (s->pos < s->step) continue;
        s->pos -= s->step;
        float v = (float)(s->acc / MAX(1, s->accN));
        s->acc = 0; s->accN = 0;
        s->frame[s->head] = v;
        s->head = (s->head + 1) & (FP_N - 1);
        s->count++;
        if (s->count < FP_N) continue;
        if (s->count == FP_N || ++s->sinceHop >= FP_HOP) { s->sinceHop = 0; CLDFPFrame(s); }
    }
}

#pragma mark - the owner's clips

// 22.12 (owner: «спонсор-блок полностью переделай, удали текущий, и возьми его… с маргита»): the owner's three built-in clips
// are gone — adverts are known by the prints people's marks make (CLDHear.m, the reference's Hear). This file keeps the ring
// of the player's sound for «Вибрация в такт»; the clip matcher below has nothing to match and is never started.
typedef struct { const char *sid; const unsigned char *mp3; size_t len; uint32_t *fp; size_t n; double dur; } CLDRef;
static CLDRef gRefs[1];
static const int kRefs = 0;
static _Atomic bool gRefsReady;
static void CLDLoadRefs(void) { atomic_store(&gRefsReady, true); }

#pragma mark - the analyser

static dispatch_queue_t gQ;
static dispatch_source_t gTimer;
static CLDFP gLive;
static uint64_t gRead;
static uint32_t gLiveRate;
static void (^gOnHit)(NSString *sid, double left, double into);
static BOOL (^gEnabledRef)(NSString *sid);
static double gQuietUntil;

static void CLDAnalyse(void) {
    if (!atomic_load(&gRefsReady)) return;
    uint64_t w = atomic_load_explicit(&gWritten, memory_order_acquire);
    uint32_t rate = atomic_load_explicit(&gRingRate, memory_order_relaxed);
    if (!rate) return;
    if (rate != gLiveRate || w < gRead || w - gRead > RING / 2) { CLDFPReset(&gLive, rate); gLiveRate = rate; gRead = w; return; }
    float chunk[4096];
    while (gRead < w) {
        size_t n = (size_t)MIN((uint64_t)4096, w - gRead);
        for (size_t i = 0; i < n; i++) chunk[i] = gRing[(gRead + i) & (RING - 1)];
        CLDFPFeed(&gLive, chunk, n);
        gRead += n;
    }
    // Only the newest words matter: keep a few seconds.
    if (gLive.fpN > 1200) { memmove(gLive.fp, gLive.fp + (gLive.fpN - 600), 600 * sizeof(uint32_t)); gLive.fpN = 600; }
    if (gLive.fpN < FP_K || CFAbsoluteTimeGetCurrent() < gQuietUntil) return;
    const uint32_t *live = gLive.fp + (gLive.fpN - FP_K);
    // 2.1.7: two-step decision. A very close match (BER under 0.22) is the insert at once. A looser one (under 0.34:
    // the clip under a voice, music or another mix) counts only when it is seen again 0.3–1.5 s later at the place in
    // the clip where the first one has moved on to by then (±0.2 s) — a sound that only resembles the clip does not
    // move along it in step. The best distance is logged now and then, so a log shows how close the feed came.
    static int candRef = -1; static size_t candO; static double candAt;
    static double lastNear;
    double nowT = CFAbsoluteTimeGetCurrent();
    for (int r = 0; r < kRefs; r++) {
        CLDRef *ref = &gRefs[r];
        if (ref->n < FP_K) continue;
        NSString *sid = @(ref->sid);
        if (gEnabledRef && !gEnabledRef(sid)) continue;
        int best = INT_MAX; size_t bestO = 0;
        for (size_t o = 0; o + FP_K <= ref->n; o++) {
            int errs = 0;
            for (int k = 0; k < FP_K && errs < best; k++) errs += __builtin_popcount(live[k] ^ ref->fp[o + k]);
            if (errs < best) { best = errs; bestO = o; }
        }
        double ber = best / (double)(FP_K * 32);
        BOOL sure = ber < 0.22;
        if (!sure && ber < 0.34) {
            double dt = nowT - candAt;
            double expect = dt * FP_SR / FP_HOP;   // frames the clip has moved on since the candidate
            if (candRef == r && dt >= 0.3 && dt <= 1.5 && fabs(((double)bestO - (double)candO) - expect) <= 12) sure = YES;
            else if (candRef != r || dt > 1.5) { candRef = r; candO = bestO; candAt = nowT; }
        }
        if (ber < 0.42 && nowT - lastNear > 5) {
            lastNear = nowT;
            CLDLog(@"sponsor sound: closest %s BER %.2f at %.1f s%@", ref->sid, ber, bestO * (double)FP_HOP / FP_SR, sure ? @" → match" : @"");
        }
        if (sure) {
            candRef = -1;
            double into = (bestO + FP_K) * (double)FP_HOP / FP_SR + 0.05;   // where in the clip the sound is now
            double left = ref->dur - into;
            CLDLog(@"sponsor sound: %s matched (BER %.2f) %.1f s in, %.1f s left", ref->sid, ber, into, left);
            gQuietUntil = CFAbsoluteTimeGetCurrent() + MAX(2.0, left + 1.5);
            CLDFPReset(&gLive, rate);
            if (gOnHit && left > 0.4) dispatch_async(dispatch_get_main_queue(), ^{ gOnHit(sid, left, into); });
            return;
        }
    }
}

static void CLDAudioInstall(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        CLDFPSetup();
        gQ = dispatch_queue_create("skytok.sponsor.audio", DISPATCH_QUEUE_SERIAL);
        CLDRebinding rb[] = {
            { "AudioUnitSetProperty", (void *)cld_AudioUnitSetProperty, NULL },
            { "AudioQueueNewOutput", (void *)cld_AudioQueueNewOutput, NULL },
            { "AudioQueueEnqueueBuffer", (void *)cld_AudioQueueEnqueueBuffer, NULL },
        };
        const char *app = NSBundle.mainBundle.bundlePath.fileSystemRepresentation;
        int n = CLDRebindSymbols(rb, sizeof rb / sizeof rb[0], app, "SkyTok.dylib");
        CLDLog(@"sponsor sound: %d audio call sites watched", n);
        dispatch_async(gQ, ^{ CLDLoadRefs(); });
    });
}

// Starts / stops listening. `onHit` (main queue): which sponsor, seconds of it left, seconds of it already played.
void CLDSponsorAudioRun(BOOL on, BOOL (^enabled)(NSString *sid), void (^onHit)(NSString *sid, double left, double into)) {
    CLDAudioInstall();
    dispatch_async(gQ, ^{
        gOnHit = [onHit copy];
        gEnabledRef = [enabled copy];
        gWantSponsor = on;
        atomic_store(&gWanted, gWantSponsor || gWantBeat || atomic_load(&gWantSpeech));
        if (on && !gTimer) {
            gTimer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, gQ);
            dispatch_source_set_timer(gTimer, dispatch_time(DISPATCH_TIME_NOW, 0), (uint64_t)(0.1 * NSEC_PER_SEC), (uint64_t)(0.02 * NSEC_PER_SEC));
            dispatch_source_set_event_handler(gTimer, ^{ CLDAnalyse(); });
            dispatch_resume(gTimer);
        } else if (!on && gTimer) {
            dispatch_source_cancel(gTimer);
            gTimer = nil;
            CLDFPReset(&gLive, gLiveRate ?: 44100);
        }
    });
}

// A new video: what was heard before belongs to the old one.
void CLDSponsorAudioNewVideo(void) {
    if (!gQ) return;
    dispatch_async(gQ, ^{ gRead = atomic_load(&gWritten); CLDFPReset(&gLive, gLiveRate ?: 44100); gQuietUntil = 0; });
}

#pragma mark - beats (2.1.6, «Вибрация в такт»)

// 2.1.6 (owner: «такты вибрации в ритм песни не всегда работают»): the beats are found in the very sound that is playing.
// 22.12 (owner: «сделай функцию вибрации под музыку, из эталона её по коду возьми»): the reference's way, in our own code.
// Every 20 ms the newest 1024 samples (about 21 ms: every hit is heard, nothing is read twice for long) go through an FFT:
//   • «Басы»: the energy between 30 and 180 Hz, the kick and the bass line;
//   • «Весь ритм»: how much louder the spectrum got since the last read, up to 6 kHz (spectral flux), every hit.
// A beat is a read above the last second's level (mean plus 0.8 deviations, and at least 15 % above the mean), rising,
// louder than silence ever is, and at least 110 ms after the last one; its strength (0..1) is how far above that line.
#define BT_N 1024
#define BT_LOG2N 10
#define BT_PAST 48
static dispatch_queue_t gBQ;
static dispatch_source_t gBTimer;
static int gBMode;
static FFTSetup gBFFT;
static float gBWin[BT_N], gBPrev[BT_N / 2];
static BOOL gBHavePrev;
static float gBPast[BT_PAST], gBBefore;
static int gBCount, gBAt;
static double gBLast;
static uint64_t gBSeen;
static void (^gOnBeat)(double power);

static void CLDBeatReset(void) {
    gBCount = 0; gBAt = 0; gBBefore = 0; gBLast = -1; gBHavePrev = NO; gBSeen = 0;
}
static void CLDBeatAnalyse(void) {
    uint64_t w = atomic_load_explicit(&gWritten, memory_order_acquire);
    uint32_t rate = atomic_load_explicit(&gRingRate, memory_order_relaxed);
    if (!rate || w < BT_N || w == gBSeen) return;   // nothing new played since the last read: the player is paused
    gBSeen = w;
    if (!gBFFT) {
        gBFFT = vDSP_create_fftsetup(BT_LOG2N, kFFTRadix2);
        vDSP_hann_window(gBWin, BT_N, vDSP_HANN_NORM);
    }
    static float x[BT_N], re[BT_N / 2], im[BT_N / 2];
    double loud = 0;
    for (int i = 0; i < BT_N; i++) { float v = gRing[(w - BT_N + i) & (RING - 1)]; loud += v * v; x[i] = v * gBWin[i]; }
    BOOL silent = sqrt(loud / BT_N) < 0.003;   // about -50 dBFS: what silence and a faded tail never reach
    DSPSplitComplex z = { re, im };
    vDSP_ctoz((const DSPComplex *)x, 2, &z, 1, BT_N / 2);
    vDSP_fft_zrip(gBFFT, &z, 1, BT_LOG2N, FFT_FORWARD);
    float bin = (float)rate / BT_N, energy = 0;
    if (gBMode == 0) {
        for (int k = 1; k < BT_N / 2; k++) {
            float hz = k * bin;
            if (hz < 30) continue;
            if (hz > 180) break;
            energy += re[k] * re[k] + im[k] * im[k];
        }
    } else {
        int top = MIN(BT_N / 2 - 1, (int)(6000 / bin));
        for (int k = 1; k <= top; k++) {
            float m = sqrtf(re[k] * re[k] + im[k] * im[k]);
            if (gBHavePrev) energy += MAX(0, m - gBPrev[k]);
            gBPrev[k] = m;
        }
        gBHavePrev = YES;
    }
    int n = MIN(gBCount, BT_PAST);
    float mean = 0, spread = 0;
    for (int i = 0; i < n; i++) mean += gBPast[i];
    mean = n ? mean / n : 0;
    for (int i = 0; i < n; i++) spread += (gBPast[i] - mean) * (gBPast[i] - mean);
    spread = n ? sqrtf(spread / n) : 0;
    gBPast[gBAt] = energy;
    gBAt = (gBAt + 1) % BT_PAST;
    gBCount++;
    float rising = gBBefore;
    gBBefore = energy;
    if (n < 12 || silent || energy <= rising) return;
    float line = mean + MAX(0.8f * spread, 0.15f * mean);
    double now = CACurrentMediaTime();
    if (energy < line || now - gBLast < 0.110) return;
    gBLast = now;
    double power = MIN(1.0, 0.4 + 0.6 * (energy - line) / (line + 1e-6f));
    void (^cb)(double) = gOnBeat;
    if (cb) dispatch_async(dispatch_get_main_queue(), ^{ cb(power); });
}

void CLDSponsorEnginesTap(void);   // CLDEngineAudioTap.x
void CLDBeatAudioRun(BOOL on, int mode, void (^onBeat)(double power)) {
    CLDAudioInstall();
    if (!gBQ) gBQ = dispatch_queue_create("skytok.beat.audio", DISPATCH_QUEUE_SERIAL);
    dispatch_async(gQ, ^{
        BOOL was = atomic_load(&gWanted);
        gWantBeat = on;
        atomic_store(&gWanted, gWantSponsor || gWantBeat || atomic_load(&gWantSpeech));
        if (on && !was) dispatch_async(dispatch_get_main_queue(), ^{ CLDSponsorEnginesTap(); });
    });
    dispatch_async(gBQ, ^{
        gOnBeat = [onBeat copy];
        if (gBMode != mode) { gBMode = mode; CLDBeatReset(); }
        if (on && !gBTimer) {
            CLDBeatReset();
            gBTimer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, gBQ);
            dispatch_source_set_timer(gBTimer, dispatch_time(DISPATCH_TIME_NOW, 0), (uint64_t)(0.02 * NSEC_PER_SEC), (uint64_t)(0.002 * NSEC_PER_SEC));
            dispatch_source_set_event_handler(gBTimer, ^{ CLDBeatAnalyse(); });
            dispatch_resume(gBTimer);
        } else if (!on && gBTimer) {
            dispatch_source_cancel(gBTimer);
            gBTimer = nil;
        }
    });
}
