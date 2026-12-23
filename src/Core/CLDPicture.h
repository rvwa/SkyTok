// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#pragma once
#import <UIKit/UIKit.h>

// Pictures from files and from the network, decoded no larger than they are ever shown: a photo of 4000 × 3000 takes 48 MB
// as it is and 4 MB at 1000 pixels on its long side. The picture keeps its size in points, so nothing moves on the screen.
UIImage *CLDPictureFile(NSString *path, CGFloat longSidePixels);
UIImage *CLDPictureData(NSData *data, CGFloat longSidePixels);

// A cache of pictures with a limit in megabytes; it counts what each one really takes.
NSCache *CLDPictureCache(NSUInteger megabytes);
void CLDPictureKeep(NSCache *cache, UIImage *img, id key);
