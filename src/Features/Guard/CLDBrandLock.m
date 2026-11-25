// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDBrandLock.h"
#import "CLDLogger.h"

// Authorship watermark. The features only run while this exact line is intact in the
// binary; rebranding means editing it, which changes the hash and turns everything off.
static const char kBrand[] =
    "SkyTok — TikTok mod by nebeesny. Client-side cosmetics only. "
    "Do not rebrand or pass this off as your own work.";

// FNV-1a (64-bit) over the bytes of kBrand (without the trailing NUL).
static uint64_t CLDFNV1a(const char *p, size_t n) {
    uint64_t h = 1469598103934665603ULL;
    for (size_t i = 0; i < n; i++) { h ^= (uint8_t)p[i]; h *= 1099511628211ULL; }
    return h;
}

// Hash of kBrand as published. Regenerate with tools when kBrand changes.
#define CLD_BRAND_HASH 0x6DE6075B015034F0ULL

BOOL CLDBrandOK(void) {
    static BOOL ok;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        ok = (CLDFNV1a(kBrand, sizeof(kBrand) - 1) == CLD_BRAND_HASH);
        if (!ok) CLDLog(@"brand: authorship line changed — features off");
    });
    return ok;
}
