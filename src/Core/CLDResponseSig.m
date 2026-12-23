// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// 2.1.71 (security audit, NEW-4 and «враждебный хост»): what the server says about the mod's behaviour — the remote config,
// the verification setup (which video, which words), a promo code's answer (badges, a joke screen) — is signed on the
// server (ECDSA P-256 over the body, header x-skytok-sig) and the mod takes it only when the signature holds. A changed
// or replayed-by-someone-else response, a proxy or a broken certificate check cannot make the mod show texts, post
// comments or open screens of its choosing.
#import <Foundation/Foundation.h>
#import <Security/Security.h>
#import "CLDLogger.h"

// The public half (X9.63, 65 bytes) of /etc/skytok/response-sign.pem.
static NSString * const kSigKey = @"BFRMEHhaFVIkAPaVpwK1s/llZqhr5vgdUQhvxWTsugfG1weJgQJVj/PTkmIW92dWSvkpQpZa85P3Do9ZuHjDfLY=";

static SecKeyRef CLDSigPublicKey(void) {
    static SecKeyRef key;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSData *raw = [[NSData alloc] initWithBase64EncodedString:kSigKey options:0];
        NSDictionary *attrs = @{ (__bridge id)kSecAttrKeyType: (__bridge id)kSecAttrKeyTypeECSECPrimeRandom,
                                 (__bridge id)kSecAttrKeyClass: (__bridge id)kSecAttrKeyClassPublic,
                                 (__bridge id)kSecAttrKeySizeInBits: @256 };
        CFErrorRef err = NULL;
        key = raw ? SecKeyCreateWithData((__bridge CFDataRef)raw, (__bridge CFDictionaryRef)attrs, &err) : NULL;
        if (!key) CLDLog(@"signature: the public key did not load");
        if (err) CFRelease(err);
    });
    return key;
}

// YES when the response carries the server's signature of exactly these bytes.
BOOL CLDResponseSigned(NSData *body, NSURLResponse *resp) {
    if (![resp isKindOfClass:NSHTTPURLResponse.class] || !body) return NO;
    NSString *sig = [(NSHTTPURLResponse *)resp valueForHTTPHeaderField:@"x-skytok-sig"];
    NSData *der = sig.length ? [[NSData alloc] initWithBase64EncodedString:sig options:0] : nil;
    SecKeyRef key = CLDSigPublicKey();
    if (!der.length || !key) return NO;
    CFErrorRef err = NULL;
    BOOL ok = SecKeyVerifySignature(key, kSecKeyAlgorithmECDSASignatureMessageX962SHA256, (__bridge CFDataRef)body, (__bridge CFDataRef)der, &err);
    if (err) CFRelease(err);
    if (!ok) CLDLog(@"signature: a response from %@ did not verify, dropped", resp.URL.path ?: @"?");
    return ok;
}
