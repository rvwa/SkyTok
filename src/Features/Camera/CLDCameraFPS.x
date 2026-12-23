// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// 2.1.78 (owner: «сделай, что бы камера TikTok снимала в 60/120 fps, максимум сколько телефон выдать может, а не 30 fps»).
// When TikTok picks a camera format, the same size with the highest frame rate this phone has is taken instead (up to 120),
// and the frame duration TikTok asks for is the shortest that format allows. Off (camera.highFPS): TikTok's own choice.
#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>
#import "CLDSettings.h"
#import "CLDLogger.h"

static BOOL CLDFPSOn(void) { return [CLDSettings.shared boolForKey:@"camera.highFPS"]; }

static Float64 CLDMaxRate(AVCaptureDeviceFormat *f) {
    Float64 best = 0;
    for (AVFrameRateRange *r in f.videoSupportedFrameRateRanges) best = MAX(best, r.maxFrameRate);
    return MIN(best, 120);
}

// The same picture size and pixel format as TikTok's choice, the most frames a second.
static AVCaptureDeviceFormat *CLDFastest(AVCaptureDevice *dev, AVCaptureDeviceFormat *want) {
    if (!want) return want;
    CMVideoDimensions d = CMVideoFormatDescriptionGetDimensions(want.formatDescription);
    FourCharCode sub = CMFormatDescriptionGetMediaSubType(want.formatDescription);
    AVCaptureDeviceFormat *best = want;
    Float64 rate = CLDMaxRate(want);
    for (AVCaptureDeviceFormat *f in dev.formats) {
        CMVideoDimensions fd = CMVideoFormatDescriptionGetDimensions(f.formatDescription);
        if (fd.width != d.width || fd.height != d.height || CMFormatDescriptionGetMediaSubType(f.formatDescription) != sub) continue;
        if (f.isVideoHDRSupported != want.isVideoHDRSupported && want.isVideoHDRSupported) continue;   // keep HDR if TikTok had it
        Float64 r = CLDMaxRate(f);
        if (r > rate + 0.5) { best = f; rate = r; }
    }
    return best;
}

%hook AVCaptureDevice
- (void)setActiveFormat:(AVCaptureDeviceFormat *)format {
    if (!CLDFPSOn() || ![self hasMediaType:AVMediaTypeVideo]) { %orig; return; }
    AVCaptureDeviceFormat *fast = CLDFastest(self, format);
    if (fast != format) CLDLog(@"camera fps: %.0f → %.0f a second", CLDMaxRate(format), CLDMaxRate(fast));
    %orig(fast);
}
- (void)setActiveVideoMinFrameDuration:(CMTime)t {
    if (!CLDFPSOn() || ![self hasMediaType:AVMediaTypeVideo]) { %orig; return; }
    Float64 rate = CLDMaxRate(self.activeFormat);
    if (rate >= 31) t = CMTimeMake(1, (int32_t)rate);
    %orig(t);
}
- (void)setActiveVideoMaxFrameDuration:(CMTime)t {
    if (!CLDFPSOn() || ![self hasMediaType:AVMediaTypeVideo]) { %orig; return; }
    Float64 rate = CLDMaxRate(self.activeFormat);
    // the slowest it may go stays TikTok's (low light), never below the fastest
    if (rate >= 31 && CMTIME_IS_VALID(t) && CMTimeGetSeconds(t) < 1.0 / rate) t = CMTimeMake(1, (int32_t)rate);
    %orig(t);
}
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    %init;
}
