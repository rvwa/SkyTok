// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// Hearing an advert in a video's sound (22.12, the reference's Hear, ported as it is): the sound at 11025 Hz mono, peaks
// of six bands in 1024-sample windows every 512, pairs of peaks hashed (frequency, frequency, distance) — a marked advert's
// pairs are its print; a video's pairs voting for one offset of one print is that advert in the video.
#import <Foundation/Foundation.h>

#define CLD_HEAR_RATE 11025
#define CLD_HEAR_STEP_MS (512 * 1000.0 / CLD_HEAR_RATE)

// The sound of a media file, mono 16-bit at CLD_HEAR_RATE, at most `longestMs` of it (nil when it has none).
NSData *CLDHearSound(NSString *path, long long longestMs);
// The print of [fromMs, toMs) of a sound: pairs (hash, step) flattened.
NSArray<NSNumber *> *CLDHearPrint(NSData *sound, long long fromMs, long long toMs);

// The prints known (from /sb/prints).
@interface CLDHearIndex : NSObject
- (void)addID:(long long)pid length:(long long)lengthMs hashes:(NSArray<NSNumber *> *)flat;
@property (nonatomic, readonly) BOOL empty;
// Adverts heard in a whole sound: @[start ms, stop ms, -print id] each.
- (NSArray<NSArray<NSNumber *> *> *)findIn:(NSData *)sound;
@end
