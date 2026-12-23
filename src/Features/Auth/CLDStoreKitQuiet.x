// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// 2.1.80 (a report in the channel: «когда захожу в мод, вылетает окно, где нужно войти в Apple iCloud»): a re-signed TikTok has
// no App Store receipt, and TikTok's purchase code asks StoreKit for a fresh one — iOS answers with its Apple ID sign-in window.
// With no receipt on the phone the request is not sent; its delegate is told it finished (nothing came, as before).
#import <StoreKit/StoreKit.h>
#import "CLDLogger.h"

static BOOL CLDNoReceipt(void) {
    NSURL *u = NSBundle.mainBundle.appStoreReceiptURL;
    return !u || ![NSFileManager.defaultManager fileExistsAtPath:u.path];
}

%hook SKReceiptRefreshRequest
- (void)start {
    if (!CLDNoReceipt()) { %orig; return; }
    static int n; if (n++ < 3) CLDLog(@"storekit: receipt refresh skipped (no App Store receipt on a re-signed app — no Apple ID window)");
    SKReceiptRefreshRequest *r = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        id<SKRequestDelegate> d = r.delegate;
        if ([d respondsToSelector:@selector(requestDidFinish:)]) [d requestDidFinish:r];
    });
}
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    %init;
}
