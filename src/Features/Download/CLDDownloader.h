// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// CLDDownloader — resolves the watermark-free video URL (or the sound's audio
// URL) from an AWEAwemeModel and downloads it with progress. Video goes to
// Photos; audio (Photos can't hold it) is handed to the share sheet so it can be
// saved to Files. One download at a time.
#import <UIKit/UIKit.h>
@class AWEAwemeModel;

@interface CLDDownloader : NSObject

+ (instancetype)shared;

// Resolve the best no-watermark URL for an aweme (downloadNoWatermarkURL → h264URL → playURL).
+ (NSString *)noWatermarkURLForAweme:(AWEAwemeModel *)aweme;

// Download the aweme's video and save to Photos. Shows a themed HUD.
- (void)downloadVideoFromAweme:(AWEAwemeModel *)aweme;
// 2.1.135: the sizes this post is really published in, tallest first, one per height (its highest bitrate):
// [{h: NSNumber (the shorter side: 1080 for 1080×1920; 0 when TikTok does not say), r: bitrate, u: the first https address}]
+ (NSArray<NSDictionary *> *)videoQualitiesForAweme:(AWEAwemeModel *)aweme;
// the video in the size picked (its address first, then the usual ones if that file fails or has no sound)
- (void)downloadVideoFromAweme:(AWEAwemeModel *)aweme preferring:(NSString *)url;

// Download the aweme's sound (music.playURL) and offer it in the share sheet.
- (void)downloadAudioFromAweme:(AWEAwemeModel *)aweme;

// A photo post's pictures, original quality without TikTok's watermark (one URL list per
// picture, in post order); nil for a video.
+ (NSArray<NSArray<NSString *> *> *)photoURLsForAweme:(AWEAwemeModel *)aweme;

// Download these pictures (one URL list each, first working URL wins) into Photos.
- (void)downloadPhotos:(NSArray<NSArray<NSString *> *> *)photos;

// Walk a view's responder chain / object graph for an AWEAwemeModel (fallback entry).
+ (AWEAwemeModel *)findAwemeFromView:(UIView *)view;

// Top-most presented view controller of the key window.
+ (UIViewController *)topViewController;

+ (void)offerFiles:(NSString *)path;   // 2.1.79: what Photos turned down, to «Файлы»
@end
