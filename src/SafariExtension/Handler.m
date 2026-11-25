// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// «SkyTok для Safari» (2.1.8): the native side of the Safari web extension that opens tiktok.com links in SkyTok.
// Everything happens in web/content.js (a tiktok.com page → skytok://open?url=…, handled by the mod in
// Features/Links/CLDSafariLinks.x). The extension sends the app no messages, so every request is simply answered.
#import <Foundation/Foundation.h>

@interface SKTSafariHandler : NSObject <NSExtensionRequestHandling>
@end

@implementation SKTSafariHandler
- (void)beginRequestWithExtensionContext:(NSExtensionContext *)context {
    [context completeRequestReturningItems:@[] completionHandler:nil];
}
@end
