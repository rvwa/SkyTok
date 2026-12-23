// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// 22.12 (owner: «стекло кнопок в ликвид гласе … как на примере 1в1»): the example's glass is SwiftUI (.glassEffect, iOS 26),
// which the mod's own toolchain cannot compile, so it lives in SkyGlass.dylib next to the mod (Frameworks/). Before loading
// it the mod hashes the library's __TEXT the way the build hashed it and loads it only on a match: the hash sits in the
// mod's own __TEXT, which the release key signs, so a changed library is never run (the mod keeps its own glass then).
#import "CLDSwiftGlass.h"
#import "CLDRes.h"
#import <dlfcn.h>
#import "CLDMachHash.h"
#import "CLDSkyGlassHash.h"
#import "CLDLogger.h"

// The hasher trusts the Mach-O it reads (it reads the mod's own image): a cut or broken file must not send it past the end.
static BOOL CLDMachFits(const uint8_t *b, size_t len) {
    if (len < 32) return NO;
    uint32_t magic, ncmds, sizeofcmds;
    memcpy(&magic, b, 4); memcpy(&ncmds, b + 16, 4); memcpy(&sizeofcmds, b + 20, 4);
    if (magic != 0xfeedfacf || 32ull + sizeofcmds > len) return NO;
    size_t at = 32, end = 32 + sizeofcmds;
    for (uint32_t i = 0; i < ncmds; i++) {
        if (at + 8 > end) return NO;
        uint32_t cmd, size;
        memcpy(&cmd, b + at, 4); memcpy(&size, b + at + 4, 4);
        if (size < 8 || at + size > end) return NO;
        if (cmd == 0x19 && size >= 72 && !memcmp(b + at + 8, "__TEXT", 7)) {   // the __TEXT segment: its sections lie in the file
            uint32_t nsects; memcpy(&nsects, b + at + 64, 4);
            if (72ull + 80ull * nsects > size) return NO;
            for (uint32_t k = 0; k < nsects; k++) {
                const uint8_t *sc = b + at + 72 + 80 * k;
                uint64_t ssize; uint32_t off;
                memcpy(&ssize, sc + 40, 8); memcpy(&off, sc + 48, 4);
                if (ssize && ssize < (64ull << 20) && (uint64_t)off + ssize > len) return NO;
            }
        }
        at += size;
    }
    return YES;
}

Class CLDSwiftGlassClass(void) {
    static Class cls = Nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        // (no @available: the mod's toolchain links no compiler-rt)
        if (![NSProcessInfo.processInfo isOperatingSystemAtLeastVersion:(NSOperatingSystemVersion){26, 0, 0}]) return;
        const char *want = CLD_SKYGLASS_SHA256;
        if (strlen(want) != 64) { CLDLog(@"swift glass: not in this build"); return; }
        NSString *path = [(CLDResInApp() ? NSBundle.mainBundle.privateFrameworksPath : CLDResBundle().bundlePath) stringByAppendingPathComponent:@"SkyGlass.dylib"];
        NSData *file = [NSData dataWithContentsOfFile:path options:NSDataReadingMappedIfSafe error:nil];
        if (file.length < 4096) { CLDLog(@"swift glass: SkyGlass.dylib missing"); return; }
        uint8_t h[32];
        if (!CLDMachFits(file.bytes, file.length) || cld_image_text_sha256(file.bytes, 0, 0, h) != 0) { CLDLog(@"swift glass: unreadable library"); return; }
        char hex[65];
        for (int i = 0; i < 32; i++) snprintf(hex + i * 2, 3, "%02x", h[i]);
        if (strcmp(hex, want) != 0) { CLDLog(@"swift glass: library changed, not loaded"); return; }
        file = nil;
        void *lib = dlopen(path.fileSystemRepresentation, RTLD_NOW | RTLD_LOCAL);
        if (!lib) { const char *e = dlerror(); CLDLog(@"swift glass: dlopen failed: %s", e ?: "?"); return; }
        cls = NSClassFromString(@"CLDSwiftGlassView");
        CLDLog(@"swift glass: %@", cls ? @"loaded" : @"no class");
    });
    return cls;
}
