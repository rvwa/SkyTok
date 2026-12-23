// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// 21.12 (owner: «делай одобрение устройств админки через Telegram»; server contract api-contract-admin-device.md):
// the admin panel signs its calls with a key of this phone instead of carrying the server token. The key is a P-256
// key in the Secure Enclave (never leaves it); the server learns its public half once, the owner approves the phone
// with a 6-digit code the bot sends, and from then on every admin call goes out signed:
//   "skytok-admin\n<METHOD>\n<path?query>\n<uid>\n<at>\n<nonce>\n<sha256 hex of body>"  (ECDSA-SHA256, DER).
#import <UIKit/UIKit.h>

// A stand-in "token" the admin calls carry while this phone is approved; CLDAdminSign swaps it for the signature.
FOUNDATION_EXPORT NSString * const CLDAdminSignedToken;
BOOL CLDAdminDeviceReady(void);                       // approved for the account now signed in
NSString *CLDAdminDeviceName(void);                   // «одобрено» / «не одобрено» for the panel
NSString *CLDAdminTokenNow(NSString *stored);         // the stored token, else the stand-in while approved, else nil
void CLDAdminSign(NSURLRequest *r);                   // signs a mutable request that carries the stand-in (no-op otherwise)
void CLDAdminNoteRefusal(NSInteger code, id json);    // 403 "device": the approval is gone, ask again next time
void CLDAdminRefused(BOOL needsPhone, NSString *why, void (^approved)(void));   // tells the admin a change did not reach the server
void CLDAdminDeviceEnroll(UIViewController *host, void (^done)(BOOL ok));   // register → code from the bot → confirm
