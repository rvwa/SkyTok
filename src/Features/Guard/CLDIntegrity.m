// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// Build-integrity lock. At launch the mod hashes its OWN __TEXT (code + literals) with the
// shared hasher and verifies an ECDSA-P256 signature that the release pipeline wrote into the
// app Info.plist, or that of the .deb's SkyTok.bundle (SkyTokBuildSignature over SkyTokBuildHash). The private key lives only on the
// owner's machine, so:
//   • re-signing (ldid / zsign / SideStore) does NOT change __TEXT → the signature still checks;
//   • editing the mod's code (to rebrand, strip a watermark, change behaviour) DOES change
//     __TEXT → the signature no longer matches, and there is no way to forge a new one.
// On a genuine mismatch, or a build with no signature at all, a full-screen window takes over and
// every cosmetic feature is turned off (CLDSettings reads CLDIntegrityOK). On an API/edge error
// (self-image not found, Security framework failure) it FAILS OPEN — never bricks a real build.
//
// Honest limits: this is a client-side check in open source. Someone with the sources can delete
// the call — but then they are shipping their own unsigned fork, which this same check flags as
// «изменённая сборка» on anyone else's device, and they still cannot sign it as SkyTok. It raises
// the cost of theft; it is not DRM.
#import <UIKit/UIKit.h>
#import <Security/Security.h>
#import <mach-o/dyld.h>
#import <dlfcn.h>
#import <objc/runtime.h>
#import "CLDMachHash.h"
#import "CLDRes.h"
#import "CLDLogger.h"

BOOL CLDIntegrityOK(void);
void CLDIntegrityEnforce(void);

// Public half of the release signing key (X9.63 uncompressed point, 65 bytes). The private half
// is never in the repo or the binary.
static const uint8_t kCLDPub[65] = {
    0x04,0x14,0x91,0x9c,0xa1,0x3b,0xb0,0x89,0xa0,0x61,0x2a,0x0a,0x91,0xb9,0xc1,0x73,
    0x79,0xf1,0xd5,0x2a,0xa1,0x0f,0xfa,0xae,0x6b,0x3f,0xc2,0x71,0x11,0x20,0x83,0x2e,
    0xc3,0x51,0x24,0x89,0x6f,0x06,0x3b,0x8e,0xbe,0x6c,0x20,0x6d,0x34,0x9b,0xe6,0xb4,
    0xe9,0x0d,0x95,0x59,0x54,0x29,0x06,0x61,0x88,0x6a,0xc3,0x32,0x8b,0x95,0xc5,0x19,
    0x34 };

static BOOL gChecked = NO;
static BOOL gOK = YES;              // until proven bad
static UIWindow *gBlockWindow = nil;

// Locate the mach_header + slide of the image this very code lives in.
static const void *cld_self_image(long *slideOut) {
    Dl_info info;
    if (!dladdr((const void *)&CLDIntegrityOK, &info) || !info.dli_fbase) return NULL;
    const void *base = info.dli_fbase;
    uint32_t n = _dyld_image_count();
    for (uint32_t i = 0; i < n; i++) {
        if ((const void *)_dyld_get_image_header(i) == base) {
            *slideOut = _dyld_get_image_vmaddr_slide(i);
            return base;
        }
    }
    return NULL;
}

// YES = run; NO = block. Fail-open on anything that is not a definite tamper.
static BOOL cld_verify(void) {
    long slide = 0;
    const void *base = cld_self_image(&slide);
    if (!base) { CLDLog(@"integrity: self image not found — allow"); return YES; }

    uint8_t digest[32];
    if (cld_image_text_sha256(base, slide, 1, digest) != 0) {
        CLDLog(@"integrity: __TEXT hash failed — allow");
        return YES;
    }

    id sigObj = [CLDResBundle() objectForInfoDictionaryKey:@"SkyTokBuildSignature"];
    if (![sigObj isKindOfClass:NSString.class] || [(NSString *)sigObj length] == 0) {
        CLDLog(@"integrity: build has no signature — BLOCK");
        return NO;                                  // not a genuine signed build
    }
    NSData *sig = [[NSData alloc] initWithBase64EncodedString:(NSString *)sigObj options:0];
    if (sig.length == 0) { CLDLog(@"integrity: signature unreadable — BLOCK"); return NO; }

    NSDictionary *attrs = @{ (id)kSecAttrKeyType:  (id)kSecAttrKeyTypeECSECPrimeRandom,
                             (id)kSecAttrKeyClass: (id)kSecAttrKeyClassPublic,
                             (id)kSecAttrKeySizeInBits: @256 };
    CFErrorRef err = NULL;
    SecKeyRef key = SecKeyCreateWithData((__bridge CFDataRef)[NSData dataWithBytes:kCLDPub length:sizeof(kCLDPub)],
                                         (__bridge CFDictionaryRef)attrs, &err);
    if (!key) { if (err) CFRelease(err); CLDLog(@"integrity: pubkey import failed — allow"); return YES; }

    NSData *digestData = [NSData dataWithBytes:digest length:sizeof(digest)];
    BOOL ok = SecKeyVerifySignature(key, kSecKeyAlgorithmECDSASignatureDigestX962SHA256,
                                    (__bridge CFDataRef)digestData, (__bridge CFDataRef)sig, &err);
    CFRelease(key);
    if (err) { CFRelease(err); err = NULL; }
    if (!ok) { CLDLog(@"integrity: signature MISMATCH — BLOCK"); return NO; }
    CLDLog(@"integrity: verified");
    return YES;
}

static void cld_show_block(void) {
    if (gBlockWindow) return;
    UIWindowScene *scene = nil;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes)
        if ([s isKindOfClass:UIWindowScene.class]) { scene = (UIWindowScene *)s; if (s.activationState == UISceneActivationStateForegroundActive) break; }
    UIWindow *w = scene ? [[UIWindow alloc] initWithWindowScene:scene]
                        : [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    w.windowLevel = UIWindowLevelAlert + 1000;
    w.backgroundColor = UIColor.blackColor;

    UIViewController *vc = [UIViewController new];
    vc.view.backgroundColor = UIColor.blackColor;
    w.rootViewController = vc;

    UILabel *title = [UILabel new];
    title.translatesAutoresizingMaskIntoConstraints = NO;
    title.text = @"Неофициальная сборка";
    title.textColor = UIColor.whiteColor;
    title.font = [UIFont systemFontOfSize:22 weight:UIFontWeightBold];
    title.textAlignment = NSTextAlignmentCenter;
    title.numberOfLines = 0;

    UILabel *body = [UILabel new];
    body.translatesAutoresizingMaskIntoConstraints = NO;
    body.text = @"Код этой сборки SkyTok был изменён, поэтому она отключена.\n\nСкачайте оригинал только через SkyStore.";
    body.textColor = [UIColor colorWithWhite:0.8 alpha:1];
    body.font = [UIFont systemFontOfSize:16];
    body.textAlignment = NSTextAlignmentCenter;
    body.numberOfLines = 0;

    [vc.view addSubview:title];
    [vc.view addSubview:body];
    [NSLayoutConstraint activateConstraints:@[
        [title.centerYAnchor constraintEqualToAnchor:vc.view.centerYAnchor constant:-40],
        [title.leadingAnchor constraintEqualToAnchor:vc.view.leadingAnchor constant:32],
        [title.trailingAnchor constraintEqualToAnchor:vc.view.trailingAnchor constant:-32],
        [body.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:16],
        [body.leadingAnchor constraintEqualToAnchor:vc.view.leadingAnchor constant:32],
        [body.trailingAnchor constraintEqualToAnchor:vc.view.trailingAnchor constant:-32],
    ]];
    w.hidden = NO;
    [w makeKeyAndVisible];
    gBlockWindow = w;
}

void CLDIntegrityEnforce(void) {
    if (!gChecked) { gOK = cld_verify(); gChecked = YES; }
    if (!gOK) dispatch_async(dispatch_get_main_queue(), ^{ cld_show_block(); });
}

BOOL CLDIntegrityOK(void) {
    if (!gChecked) { gOK = cld_verify(); gChecked = YES; }
    return gOK;
}

__attribute__((constructor))
static void cld_integrity_ctor(void) {
    // After launch settles (scenes connected), verify and, if tampered, take over the screen.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{ CLDIntegrityEnforce(); });
}
