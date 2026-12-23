// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// Host (Linux) driver for SkyStore's app calls (1.4.0): the same bridge code the iOS app links.
//   app-test sign <folder with Payload/X.app> <out.ipa> [p12 password provision]
//   app-test zpatch <old file> <patch.zst> <out file>
//   app-test deb <in.ipa> <out.deb> <version> <TikTok version>
#include "ZSignBridge.h"

#include <cstdio>
#include <cstring>

static void stage(CTStage s, void *) {
    printf("[stage] %d\n", (int)s);
    fflush(stdout);
}

int main(int argc, char **argv) {
    char err[4096] = {0};
    if (argc == 5 && strcmp(argv[1], "zpatch") == 0) {
        int rc = ct_zstd_patch(argv[2], argv[3], argv[4], err, sizeof(err));
        if (rc) printf("FAIL %s\n", err); else printf("OK\n");
        return rc ? 1 : 0;
    }
    if (argc == 6 && strcmp(argv[1], "deb") == 0) {
        int rc = ct_make_deb(argv[2], argv[3], argv[4], argv[5], nullptr, nullptr, err, sizeof(err));
        if (rc) printf("FAIL %s\n", err); else printf("OK\n");
        return rc ? 1 : 0;
    }
    if ((argc == 4 || argc == 7) && strcmp(argv[1], "sign") == 0) {
        CTSignConfig cfg = {};
        cfg.folder = argv[2];
        cfg.outputIPA = argv[3];
        if (argc == 7) {
            cfg.p12Path = argv[4];
            cfg.password = argv[5];
            cfg.provisionPath = argv[6];
        }
        cfg.zipLevel = 1;
        int rc = ct_sign_app(&cfg, stage, nullptr, err, sizeof(err));
        if (rc) printf("FAIL %s\n", err); else printf("OK\n");
        return rc ? 1 : 0;
    }
    fprintf(stderr, "usage: %s sign <folder> <out.ipa> [p12 password provision] | zpatch <old> <patch> <out> | deb <ipa> <out.deb> <version> <tiktok>\n", argv[0]);
    return 2;
}
