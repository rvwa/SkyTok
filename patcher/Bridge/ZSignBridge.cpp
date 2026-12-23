// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#include "ZSignBridge.h"

#include "common.h"
#include "archive.h"
#include "bundle.h"
#include "fs.h"
#include "json.h"
#include "log.h"
#include "mach-o.h"
#include "macho.h"
#include "openssl.h"
#include "util.h"

#include "third-party/minizip/unzip.h"
#include "third-party/minizip/zip.h"

#include <openssl/pkcs12.h>
#include <openssl/provider.h>
#include <openssl/x509.h>

#include <sys/stat.h>

#include <algorithm>
#include <cstring>
#include <ctime>
#include <mutex>
#include <string>
#include <vector>

extern void (*g_zsign_log_hook)(int nColor, const char *szLog);

extern bool g_skytok_strip_apple_ents;   // vendor/zsign/src/archo.cpp
extern bool g_skytok_zip_nospace;         // vendor/zsign/src/common/archive.cpp
namespace {
std::mutex gLock;
std::string gErrors;    // red (colour 12) zsign lines of the current run
std::string gWarnings;  // our own non-fatal notes for the report

void CollectLog(int nColor, const char *szLog) {
    if (nColor == 12 && szLog) {
        gErrors += szLog;
        if (gErrors.size() > 4096) gErrors.erase(0, gErrors.size() - 4096);
    }
}

void Warn(const std::string &w) {
    if (!gWarnings.empty()) gWarnings += "\n";
    gWarnings += w;
}

int Fail(const std::string &what, char *errBuf, int errBufLen) {
    std::string msg = what;
    if (!gErrors.empty()) msg += "\n" + gErrors;
    if (errBuf && errBufLen > 0) snprintf(errBuf, (size_t)errBufLen, "%s", msg.c_str());
    return -1;
}

bool Has(const char *s) { return s && *s; }

void CopyOut(char *dst, size_t cap, const std::string &s) { snprintf(dst, cap, "%s", s.c_str()); }

// FairPlay-encrypted (App Store) binaries can't run after re-signing; detect them up front.
// Returns 1 encrypted, 0 not, -1 unreadable.
int IsEncrypted(const std::string &path) {
    size_t size = 0;
    uint8_t *base = (uint8_t *)ZFile::MapFile(path.c_str(), 0, 0, &size, true);
    if (!base || size < sizeof(mach_header_64)) return -1;
    int result = 0;
    std::vector<std::pair<uint8_t *, size_t>> slices;
    uint32_t magic = *(uint32_t *)base;
    if (magic == FAT_CIGAM || magic == FAT_MAGIC) {
        fat_header *fh = (fat_header *)base;
        uint32_t n = (magic == FAT_MAGIC) ? fh->nfat_arch : LE(fh->nfat_arch);
        for (uint32_t i = 0; i < n && sizeof(fat_header) + sizeof(fat_arch) * (i + 1) <= size; i++) {
            fat_arch *fa = (fat_arch *)(base + sizeof(fat_header) + sizeof(fat_arch) * i);
            uint32_t off = (magic == FAT_MAGIC) ? fa->offset : LE(fa->offset);
            uint32_t len = (magic == FAT_MAGIC) ? fa->size : LE(fa->size);
            if ((size_t)off + len <= size) slices.push_back({base + off, len});
        }
    } else {
        slices.push_back({base, size});
    }
    for (auto &sl : slices) {
        mach_header_64 *mh = (mach_header_64 *)sl.first;
        if (mh->magic != MH_MAGIC_64 && mh->magic != MH_MAGIC) continue;
        size_t hdr = (mh->magic == MH_MAGIC_64) ? sizeof(mach_header_64) : sizeof(mach_header);
        uint8_t *p = sl.first + hdr;
        uint8_t *end = sl.first + std::min(sl.second, hdr + (size_t)mh->sizeofcmds);
        for (uint32_t i = 0; i < mh->ncmds && p + sizeof(load_command) <= end; i++) {
            load_command *lc = (load_command *)p;
            if (lc->cmd == LC_ENCRYPTION_INFO || lc->cmd == LC_ENCRYPTION_INFO_64) {
                if (((encryption_info_command *)lc)->cryptid != 0) result = 1;
            }
            if (lc->cmdsize == 0) break;
            p += lc->cmdsize;
        }
    }
    ZFile::UnmapFile(base, size);
    return result;
}

// Copies every file under src into dst. With onlyReplace, a file is copied only if it already exists
// in dst (used for the TikTok-version-specific launch-screen nib, so a mismatched TikTok build is left alone).
bool CopyTree(const std::string &src, const std::string &dst, bool onlyReplace, int &copied, int &skipped) {
    bool ok = true;
    ZFile::EnumFolder(src.c_str(), true, NULL, [&](bool bFolder, const string &strPath) {
        std::string rel = strPath.substr(src.size() + 1);
        std::string target = dst + "/" + rel;
        if (bFolder) {
            if (!onlyReplace) ZFile::CreateFolder(target.c_str());
            return false;
        }
        if (onlyReplace && !ZFile::IsFileExists(target.c_str())) {
            skipped++;
            return false;
        }
        std::string parent = target.substr(0, target.find_last_of('/'));
        ZFile::CreateFolder(parent.c_str());
        if (!ZFile::CopyFile(strPath.c_str(), target.c_str())) {
            ok = false;
            return true;
        }
        copied++;
        return false;
    });
    return ok;
}

// Files that deflate can't shrink: storing them saves most of the packing time at almost no size cost.
bool Incompressible(const std::string &path) {
    static const char *exts[] = {".png", ".jpg", ".jpeg", ".gif", ".webp", ".heic", ".mp3", ".mp4", ".m4a",
                                 ".aac", ".mov", ".m4v", ".zip", ".gz", ".xz", ".lz4", ".lzma", ".br", ".zst"};
    std::string low = path;
    for (auto &c : low) c = (char)tolower((unsigned char)c);
    for (const char *e : exts) {
        size_t n = strlen(e);
        if (low.size() > n && low.compare(low.size() - n, n, e) == 0) return true;
    }
    return false;
}

// Replaces zsign's Zip::Archive for the output IPA: byte progress for the UI (the "Packing IPA" step used to
// look frozen), a 1 MiB copy buffer instead of 4 KiB, store instead of deflate where deflate doesn't help
// (everything at level 0), and a conventional layout — entries sorted so Payload/ comes first and every
// folder precedes its contents, "made by Unix" with real permission bits (strict unzippers such as
// AltStore's use them; zsign wrote 0, i.e. MS-DOS without an executable bit).
bool PackFolder(const std::string &folder, const std::string &out, int level, CTProgressCallback onProgress,
                void *ctx) {
    struct Item {
        std::string rel;
        std::string path;
        bool dir;
        struct stat st;
    };
    std::vector<Item> items;
    long long total = 0;
    ZFile::EnumFolder(folder.c_str(), true, NULL, [&](bool bFolder, const string &strPath) {
        Item it;
        it.path = strPath;
        it.rel = strPath.substr(folder.size() + 1) + (bFolder ? "/" : "");
        it.dir = bFolder;
        if (stat(strPath.c_str(), &it.st) != 0) memset(&it.st, 0, sizeof(it.st));
        if (!bFolder) total += (long long)it.st.st_size;
        items.push_back(it);
        return false;
    });
    std::sort(items.begin(), items.end(), [](const Item &a, const Item &b) { return a.rel < b.rel; });

    zipFile zf = zipOpen64(out.c_str(), 0);
    if (!zf) return false;
    std::vector<char> buf(1 << 20);
    long long done = 0, reported = -1;
    auto report = [&](bool force) {
        if (!onProgress) return;
        if (force || done - reported >= (8 << 20)) {
            reported = done;
            onProgress(CTStageZip, done, total, ctx);
        }
    };
    report(true);
    bool ok = true;
    for (auto &it : items) {
        zip_fileinfo zi;
        memset(&zi, 0, sizeof(zi));
        struct tm tm;
        memset(&tm, 0, sizeof(tm));
        time_t mt = it.st.st_mtime;
        localtime_r(&mt, &tm);
        zi.tmz_date.tm_sec = tm.tm_sec;
        zi.tmz_date.tm_min = tm.tm_min;
        zi.tmz_date.tm_hour = tm.tm_hour;
        zi.tmz_date.tm_mday = tm.tm_mday;
        zi.tmz_date.tm_mon = tm.tm_mon;
        zi.tmz_date.tm_year = tm.tm_year + 1900;
        unsigned mode = it.st.st_mode & 07777;
        FILE *fp = NULL;
        if (it.dir) {
            zi.external_fa = ((unsigned long)(S_IFDIR | (mode ? mode : 0755)) << 16) | 0x10;  // + MS-DOS directory bit
        } else {
            fp = fopen(it.path.c_str(), "rb");
            if (!fp) {
                ok = false;
                break;
            }
            // zsign's unzip writes every file 0644: give executables (any Mach-O) 0755, as Xcode's IPAs have.
            uint32_t magic = 0;
            if (fread(&magic, 1, 4, fp) == 4 &&
                (magic == 0xfeedface || magic == 0xfeedfacf || magic == 0xcefaedfe || magic == 0xcffaedfe ||
                 magic == 0xcafebabe || magic == 0xbebafeca)) {
                mode |= 0755;
            }
            fseek(fp, 0, SEEK_SET);
            zi.external_fa = (unsigned long)(S_IFREG | (mode ? mode : 0644)) << 16;
        }
        bool store = it.dir || level == 0 || Incompressible(it.rel);
        int zip64 = (!it.dir && (long long)it.st.st_size >= 0xFFFFFFFFLL) ? 1 : 0;
        if (zipOpenNewFileInZip4_64(zf, it.rel.c_str(), &zi, NULL, 0, NULL, 0, NULL, store ? 0 : Z_DEFLATED,
                                    store ? 0 : level, 0, -MAX_WBITS, DEF_MEM_LEVEL, Z_DEFAULT_STRATEGY, NULL, 0,
                                    (3 << 8) | 20 /* Unix, zip 2.0 */, 0, zip64) != ZIP_OK) {
            if (fp) fclose(fp);
            ok = false;
            break;
        }
        if (fp) {
            size_t n;
            while ((n = fread(buf.data(), 1, buf.size(), fp)) > 0) {
                if (zipWriteInFileInZip(zf, buf.data(), (unsigned)n) < 0) {
                    ok = false;
                    break;
                }
                done += (long long)n;
                report(false);
            }
            fclose(fp);
        }
        if (zipCloseFileInZip(zf) != ZIP_OK) ok = false;
        if (!ok) break;
    }
    if (onProgress) onProgress(CTStageZipEntries, done, total, ctx);
    if (zipClose(zf, NULL) != ZIP_OK) ok = false;
    report(true);
    if (onProgress) onProgress(CTStageZipClosed, done, total, ctx);
    return ok;
}


// 1.4.3 (owner 05.12, SkyClient on iOS 15.8.5: «dyld: Library not loaded: SwiftUICore»): apps built with the iOS 18 SDK
// may name /System/Library/Frameworks/SwiftUICore.framework directly, and before iOS 18 there is no such framework, so
// they die at launch. Those symbols live in SwiftUI itself before iOS 18, and from iOS 18 SwiftUI re-exports SwiftUICore,
// so the load command is pointed at SwiftUI: the app starts on iOS 15–17 and stays the same on 18+. Every Mach-O of the
// app (thin or fat) is fixed before signing. Returns how many load commands changed.
const char *kSwiftUICore = "/System/Library/Frameworks/SwiftUICore.framework/SwiftUICore";
const char *kSwiftUI = "/System/Library/Frameworks/SwiftUI.framework/SwiftUI";

static uint32_t Rd32(const uint8_t *p, bool swap) {
    uint32_t v;
    memcpy(&v, p, 4);
    return swap ? __builtin_bswap32(v) : v;
}

static int FixSlice(uint8_t *base, size_t size) {
    if (size < 32) return 0;
    uint32_t magic;
    memcpy(&magic, base, 4);
    bool is64 = magic == 0xfeedfacf, is32 = magic == 0xfeedface;
    if (!is64 && !is32) return 0;
    uint32_t ncmds = Rd32(base + 16, false), sizeofcmds = Rd32(base + 20, false);
    size_t off = is64 ? 32 : 28;
    if (off + sizeofcmds > size) return 0;
    int changed = 0;
    for (uint32_t i = 0; i < ncmds && off + 8 <= size; i++) {
        uint32_t cmd = Rd32(base + off, false), cmdsize = Rd32(base + off + 4, false);
        if (cmdsize < 8 || off + cmdsize > size) break;
        // a weak load (0x80000018) of a missing SwiftUICore does no harm: it stays as it is (SkyClient 0.6.7 had that, with
        // its imports already on SwiftUI; pointing it at SwiftUI would only load SwiftUI twice)
        bool dylib = cmd == 0xc || cmd == 0x8000001f || cmd == 0x20 || cmd == 0x80000023;
        if (dylib && cmdsize >= 24) {
            uint32_t nameOff = Rd32(base + off + 8, false);
            if (nameOff < cmdsize) {
                char *name = (char *)(base + off + nameOff);
                size_t room = cmdsize - nameOff;
                if (strnlen(name, room) < room && strcmp(name, kSwiftUICore) == 0 && strlen(kSwiftUI) < room) {
                    memset(name, 0, room);
                    memcpy(name, kSwiftUI, strlen(kSwiftUI));
                    uint32_t compat = 0x10000;   // 1.0.0: SwiftUI of iOS 15 is that or newer
                    memcpy(base + off + 20, &compat, 4);
                    changed++;
                }
            }
        }
        off += cmdsize;
    }
    return changed;
}

int FixSwiftUICore(const std::string &appDir) {
    int total = 0;
    ZFile::EnumFolder(appDir.c_str(), true, NULL, [&](bool bFolder, const string &path) {
        if (bFolder) return false;
        FILE *fp = fopen(path.c_str(), "rb");
        if (!fp) return false;
        uint8_t head[4] = {0};
        size_t got = fread(head, 1, 4, fp);
        uint32_t m;
        memcpy(&m, head, 4);
        bool fat = m == 0xbebafeca, thin = m == 0xfeedfacf || m == 0xfeedface;
        if (got != 4 || (!fat && !thin)) { fclose(fp); return false; }
        fseek(fp, 0, SEEK_END);
        long len = ftell(fp);
        if (len <= 0 || len > 1024L * 1024 * 1024) { fclose(fp); return false; }
        std::vector<uint8_t> buf((size_t)len);
        fseek(fp, 0, SEEK_SET);
        bool ok = fread(buf.data(), 1, buf.size(), fp) == buf.size();
        fclose(fp);
        if (!ok) return false;
        int n = 0;
        if (thin) n = FixSlice(buf.data(), buf.size());
        else {
            uint32_t narch = Rd32(buf.data() + 4, true);
            for (uint32_t i = 0; i < narch && 8 + (i + 1) * 20 <= buf.size(); i++) {
                const uint8_t *a = buf.data() + 8 + i * 20;
                uint32_t o = Rd32(a + 8, true), sz = Rd32(a + 12, true);
                if ((size_t)o + sz <= buf.size()) n += FixSlice(buf.data() + o, sz);
            }
        }
        if (n) {
            FILE *w = fopen(path.c_str(), "r+b");
            if (w) {
                fwrite(buf.data(), 1, buf.size(), w);
                fclose(w);
                total += n;
            }
        }
        return false;
    });
    return total;
}

bool FindApp(const std::string &folder, std::string &app) {
    std::string payload = folder + "/Payload";
    bool found = false;
    ZFile::EnumFolder(payload.c_str(), false, NULL, [&](bool bFolder, const string &strPath) {
        if (bFolder && ZFile::IsPathSuffix(strPath, ".app")) {
            app = strPath;
            found = true;
            return true;
        }
        return false;
    });
    return found;
}
}  // namespace

extern "C" int ct_p12_inspect(const void *data, int len, const char *password,
                               char *cnBuf, int cnBufLen, unsigned char *der, int derCap, int *derLen) {
    std::lock_guard<std::mutex> lock(gLock);
    if (cnBuf && cnBufLen > 0) cnBuf[0] = 0;
    if (derLen) *derLen = 0;
    // Explicitly loading one provider stops OpenSSL from auto-loading the default one, so load both:
    // default for AES/PBKDF2 (OpenSSL 3 exports), legacy for RC2-40/3DES (Keychain Access exports).
    OSSL_PROVIDER_load(NULL, "default");
    OSSL_PROVIDER_load(NULL, "legacy");
    const unsigned char *p = (const unsigned char *)data;
    PKCS12 *p12 = d2i_PKCS12(NULL, &p, len);
    if (!p12) return -1;
    const char *pass = password ? password : "";
    // PKCS12_parse treats "" and NULL as the two encodings of "no password" and tries both.
    if (PKCS12_mac_present(p12)) {
        bool macOK = PKCS12_verify_mac(p12, pass, -1) || (*pass == 0 && PKCS12_verify_mac(p12, NULL, 0));
        if (!macOK) {
            PKCS12_free(p12);
            return -2;
        }
    }
    EVP_PKEY *key = NULL;
    X509 *cert = NULL;
    STACK_OF(X509) *ca = NULL;
    int ok = PKCS12_parse(p12, pass, &key, &cert, &ca);
    PKCS12_free(p12);
    int rc = 0;
    if (!ok) {
        rc = -2;
    } else if (!key || !cert || !X509_check_private_key(cert, key)) {
        rc = -3;
    } else {
        X509_NAME_get_text_by_NID(X509_get_subject_name(cert), NID_commonName, cnBuf, cnBufLen);
        int n = i2d_X509(cert, NULL);
        if (derLen) *derLen = n;
        if (der && n > 0 && n <= derCap) {
            unsigned char *q = der;
            i2d_X509(cert, &q);
        }
    }
    EVP_PKEY_free(key);
    X509_free(cert);
    sk_X509_pop_free(ca, X509_free);
    return rc;
}

extern "C" int ct_unzip(const char *zipPath, const char *outDir) {
    std::lock_guard<std::mutex> lock(gLock);
    ZFile::RemoveFolder(outDir);
    return Zip::Extract(zipPath, outDir) ? 0 : -1;
}

// 1.4.21 (security review P1): the archive's own central directory is read before anything is unpacked: at most maxFiles
// entries and maxBytes unpacked in all, so a broken or hostile package cannot fill the phone. 0 = within the limits.
extern "C" int ct_zip_check(const char *zipPath, long long maxFiles, long long maxBytes) {
    unzFile uf = unzOpen64(zipPath);
    if (!uf) return -1;
    long long files = 0, bytes = 0;
    int rc = 0;
    char name[1024];
    unz_file_info64 fi;
    int r = unzGoToFirstFile(uf);
    for (; r == UNZ_OK; r = unzGoToNextFile(uf)) {
        if (unzGetCurrentFileInfo64(uf, &fi, name, sizeof(name), NULL, 0, NULL, 0) != UNZ_OK) { rc = -2; break; }
        files += 1;
        bytes += (long long)fi.uncompressed_size;
        if (files > maxFiles || bytes > maxBytes || (long long)fi.uncompressed_size < 0) { rc = -3; break; }
    }
    if (rc == 0 && r != UNZ_END_OF_LIST_OF_FILE) rc = -2;
    unzClose(uf);
    return rc;
}

// Walks only the zip's central directory and inflates one small file, so it takes well under a second on
// a 0.5 GB IPA. No gLock: it shares nothing with a running patch.
extern "C" int ct_ipa_info(const char *ipaPath, char *bundleID, int bundleLen, char *version, int versionLen) {
    if (bundleID && bundleLen > 0) bundleID[0] = 0;
    if (version && versionLen > 0) version[0] = 0;
    unzFile uf = unzOpen64(ipaPath);
    if (!uf) return -1;
    int rc = -2;
    char name[1024];
    unz_file_info64 fi;
    for (int r = unzGoToFirstFile(uf); r == UNZ_OK; r = unzGoToNextFile(uf)) {
        if (unzGetCurrentFileInfo64(uf, &fi, name, sizeof(name), NULL, 0, NULL, 0) != UNZ_OK) break;
        // Exactly Payload/<X>.app/Info.plist (not a framework's or an extension's).
        std::string n = name;
        if (n.compare(0, 8, "Payload/") != 0) continue;
        size_t slash = n.find('/', 8);
        if (slash == std::string::npos || slash < 12 || n.compare(slash - 4, 4, ".app") != 0 ||
            n.compare(slash, std::string::npos, "/Info.plist") != 0) continue;
        if (fi.uncompressed_size == 0 || fi.uncompressed_size > (4u << 20)) break;
        if (unzOpenCurrentFile(uf) != UNZ_OK) break;
        std::string data((size_t)fi.uncompressed_size, '\0');
        int got = unzReadCurrentFile(uf, &data[0], (unsigned)data.size());
        unzCloseCurrentFile(uf);
        jvalue info;
        if (got != (int)data.size() || !info.read_plist(data.data(), data.size())) {
            rc = -3;
            break;
        }
        if (bundleID && bundleLen > 0) CopyOut(bundleID, (size_t)bundleLen, info["CFBundleIdentifier"].as_cstr());
        if (version && versionLen > 0) CopyOut(version, (size_t)versionLen, info["CFBundleShortVersionString"].as_cstr());
        rc = 0;
        break;
    }
    unzClose(uf);
    return rc;
}

extern "C" int ct_patch_ipa(const CTPatchConfig *cfg, CTStageCallback onStage, void *ctx,
                            CTPatchReport *report, char *errBuf, int errBufLen) {
    std::lock_guard<std::mutex> lock(gLock);
    gErrors.clear();
    gWarnings.clear();
    g_zsign_log_hook = CollectLog;
    g_skytok_strip_apple_ents = false;   // 1.4.12: only the TikTok export turns it on, below
    struct Reset {
        ~Reset() { g_zsign_log_hook = NULL; }
    } reset;
    if (errBuf && errBufLen > 0) errBuf[0] = 0;
    if (report) memset(report, 0, sizeof(*report));
    if (!cfg || !Has(cfg->tiktokIPA) || !Has(cfg->modDir) || !Has(cfg->outputIPA) || !Has(cfg->workDir)) {
        return Fail("Неполные параметры патча", errBuf, errBufLen);
    }

    // 1. Mod package manifest.
    jvalue mod;
    std::string modJSON;
    if (!ZFile::ReadFileV(modJSON, "%s/mod.json", cfg->modDir) || !mod.read(modJSON)) {
        return Fail("Пакет мода повреждён: нет mod.json", errBuf, errBufLen);
    }
    std::string dylibName = mod["dylib"].as_cstr();
    std::string dylibSrc = std::string(cfg->modDir) + "/" + dylibName;
    if (dylibName.empty() || dylibName.find('/') != std::string::npos || !ZFile::IsFileExists(dylibSrc.c_str())) {
        return Fail("В пакете мода нет dylib, указанного в mod.json", errBuf, errBufLen);
    }
    std::string modTarget = mod["tiktok"].as_cstr();

    // 2. Signing identity first, so a bad password fails before a minute of unzipping.
    ZSignAsset zsa;
    bool adhoc = !Has(cfg->p12Path);
    if (!zsa.Init("", adhoc ? "" : cfg->p12Path, adhoc ? "" : cfg->provisionPath, "",
                  Has(cfg->password) ? cfg->password : "", adhoc, false, false)) {
        return Fail("Не удалось загрузить сертификат или профиль", errBuf, errBufLen);
    }

    std::string folder = std::string(cfg->workDir) + "/payload";
    ZFile::RemoveFolder(folder.c_str());
    ZFile::CreateFolder(cfg->workDir);
    // 1.2.0 (owner: «зависает на "Упаковка IPA" на 100%»): the unpacked app (~1.4 GB, thousands of files) used
    // to be deleted right here, on the patch thread, after packing had already reached 100% — the UI sat on
    // «Упаковка IPA 100%» until the delete was done. Now it is only renamed (instant); the app deletes the whole
    // work folder on a background queue afterwards (PatcherModel.discardInBackground).
    struct Cleanup {
        std::string dir;
        void run() {
            if (dir.empty() || !ZFile::IsFolder(dir.c_str())) { dir.clear(); return; }
            std::string trash = dir + ".trash-" + std::to_string((long long)time(NULL));
            if (rename(dir.c_str(), trash.c_str()) != 0) ZFile::RemoveFolder(dir.c_str());
            dir.clear();
        }
        ~Cleanup() { run(); }
    } cleanup{folder};

    if (onStage) onStage(CTStageUnzip, ctx);
    if (!Zip::Extract(cfg->tiktokIPA, folder.c_str())) {
        if (g_skytok_zip_nospace)   // 1.4.18: the disk filled up while unpacking
            return Fail("На iPhone кончилось место во время распаковки TikTok. Освободи 3 ГБ и повтори.", errBuf, errBufLen);
        return Fail("Не удалось распаковать IPA TikTok — файл повреждён или это не .ipa", errBuf, errBufLen);
    }

    if (onStage) onStage(CTStagePatch, ctx);
    std::string app;
    if (!FindApp(folder, app)) return Fail("В IPA нет Payload/*.app", errBuf, errBufLen);
    jvalue info;
    if (!info.read_plist_from_file("%s/Info.plist", app.c_str())) {
        // 1.4.11: a missing or empty Info.plist means the unpacking stopped short (most often: no space left)
        std::string p = app + "/Info.plist";
        if (!ZFile::IsFileExists(p.c_str()) || ZFile::GetFileSize(p.c_str()) <= 0)
            return Fail("IPA TikTok распаковался не целиком (нет Info.plist)", errBuf, errBufLen);
        return Fail("Не читается Info.plist приложения", errBuf, errBufLen);
    }
    std::string inBundle = info["CFBundleIdentifier"].as_cstr();
    std::string inVersion = info["CFBundleShortVersionString"].as_cstr();
    std::string exe = info["CFBundleExecutable"].as_cstr();
    if (report) {
        CopyOut(report->bundleID, sizeof(report->bundleID), inBundle);
        CopyOut(report->version, sizeof(report->version), inVersion);
        CopyOut(report->modTargetVersion, sizeof(report->modTargetVersion), modTarget);
    }
    if (inBundle != "com.zhiliaoapp.musically") {
        Warn("Это не TikTok (" + inBundle + ") — мод рассчитан на com.zhiliaoapp.musically.");
    }
    if (!modTarget.empty() && inVersion != modTarget) {
        Warn("Мод собран под TikTok " + modTarget + ", а выбран " + inVersion +
             ". Хуки могут не сработать; лого на экране запуска пропущено.");
    }
    std::string exePath = app + "/" + exe;
    int enc = exe.empty() ? -1 : IsEncrypted(exePath);
    if (enc < 0) return Fail("Не найден исполняемый файл приложения (" + exe + ")", errBuf, errBufLen);
    if (enc > 0) {
        return Fail("IPA зашифрован (из App Store, FairPlay). Нужен расшифрованный IPA TikTok — "
                    "зашифрованный после переподписи не запустится.", errBuf, errBufLen);
    }

    // Mod files: dylib + frameworks always; bundle resources added at the root, replacements in
    // subfolders (the launch nib) only where the very same file exists in this TikTok build.
    std::string frameworks = app + "/Frameworks";
    ZFile::CreateFolder(frameworks.c_str());
    if (!ZFile::CopyFile(dylibSrc.c_str(), (frameworks + "/" + dylibName).c_str())) {
        return Fail("Не удалось скопировать dylib мода", errBuf, errBufLen);
    }
    int copied = 0, skipped = 0;
    std::string modFw = std::string(cfg->modDir) + "/Frameworks";
    if (ZFile::IsFolder(modFw.c_str()) && !CopyTree(modFw, frameworks, false, copied, skipped)) {
        return Fail("Не удалось скопировать фреймворки мода", errBuf, errBufLen);
    }
    std::string modBundle = std::string(cfg->modDir) + "/Bundle";
    if (ZFile::IsFolder(modBundle.c_str())) {
        bool sameBuild = modTarget.empty() || inVersion == modTarget;
        ZFile::EnumFolder(modBundle.c_str(), false, NULL, [&](bool bFolder, const string &strPath) {
            std::string name = strPath.substr(modBundle.size() + 1);
            if (bFolder) {
                if (sameBuild) CopyTree(strPath, app + "/" + name, true, copied, skipped);
            } else if (ZFile::CopyFile(strPath.c_str(), (app + "/" + name).c_str())) {
                copied++;
            }
            return false;
        });
    }
    // Same-length byte patches declared in mod.json ("patches": [{"dir","find","replace"}]), applied to
    // TikTok's own files in place (e.g. the launch-screen nib's logo name), so the package ships none of them.
    jvalue &patches = mod["patches"];
    for (size_t i = 0; patches.is_array() && i < patches.size(); i++) {
        std::string dir = patches[i]["dir"].as_cstr();
        std::string find = patches[i]["find"].as_cstr();
        std::string repl = patches[i]["replace"].as_cstr();
        if (dir.empty() || find.empty() || find.size() != repl.size() || dir.find("..") != std::string::npos) {
            Warn("Пропущен некорректный патч в mod.json");
            continue;
        }
        int hits = 0;
        std::string target = app + "/" + dir;
        ZFile::EnumFolder(target.c_str(), true, NULL, [&](bool bFolder, const string &strPath) {
            if (bFolder) return false;
            std::string data;
            if (!ZFile::ReadFile(strPath.c_str(), data)) return false;
            size_t pos = 0;
            bool changed = false;
            while ((pos = data.find(find, pos)) != std::string::npos) {
                data.replace(pos, find.size(), repl);
                pos += repl.size();
                changed = true;
            }
            if (changed ? ZFile::WriteFile(strPath.c_str(), data) : data.find(repl) != std::string::npos) {
                hits++;  // patched now, or already patched (re-patching a Skytok IPA)
            }
            return false;
        });
        if (hits == 0) Warn("«" + find + "» не найдено в " + dir + " — этот элемент оформления пропущен.");
    }
    if (skipped > 0) Warn(std::to_string(skipped) + " файл(ов) оформления не подошли к этой сборке TikTok и пропущены.");

    // Info.plist additions shipped with the mod (e.g. Photos usage strings for the downloader).
    jvalue extra;
    if (extra.read_plist_from_file("%s/Info-additions.plist", cfg->modDir) && extra.is_object()) {
        info.read_plist_from_file("%s/Info.plist", app.c_str());
        std::vector<std::string> keys;
        extra.get_keys(keys);
        for (auto &k : keys) info[k] = extra[k];
        info.style_write_plist_to_file("%s/Info.plist", app.c_str());
    }
    // Keys merged one level deep (alternate app icons go INTO TikTok's CFBundleIcons, whose
    // primary icon must stay).
    jvalue merge;
    if (merge.read_plist_from_file("%s/Info-merge.plist", cfg->modDir) && merge.is_object()) {
        info.read_plist_from_file("%s/Info.plist", app.c_str());
        std::vector<std::string> keys;
        merge.get_keys(keys);
        for (auto &k : keys) {
            if (info[k].is_object() && merge[k].is_object()) {
                std::vector<std::string> sub;
                merge[k].get_keys(sub);
                for (auto &s : sub) info[k][s] = merge[k][s];
            } else {
                info[k] = merge[k];
            }
        }
        info.style_write_plist_to_file("%s/Info.plist", app.c_str());
    }

    // 1.2.3 (owner: «ссылки на тт не работают… без отдельного билда функция эта должна быть, у всех, всегда»): the
    // mod's own app extensions (mod.json "plugins": ["PlugIns/SkyTokSafari.appex"], «SkyTok для Safari») go into every
    // build, with or without «remove extensions» (that option removes TikTok's extensions only, right here, so zsign
    // keeps the mod's), and the URL schemes they open the app with (mod.json "urlSchemes") join CFBundleURLTypes.
    // zsign gives each extension «<new bundle id>.<suffix>» and signs it with the app.
    bool removeTikTokExtensions = cfg->removeExtensions != 0;
    if (removeTikTokExtensions) {
        ZFile::RemoveFolder((app + "/PlugIns").c_str());
        ZFile::RemoveFolder((app + "/Extensions").c_str());
    }
    // An explicit (non-wildcard) profile covers only the app's own id: an extension signed with it fails the install,
    // so then the mod's extension is left out. Ad-hoc exports (SideStore, eSign, TrollStore, jailbreak)
    // and wildcard profiles keep it.
    const std::string &appId = zsa.m_strApplicationId;
    bool extOK = adhoc || appId.empty() || (appId.size() >= 2 && appId.compare(appId.size() - 2, 2, ".*") == 0);
    jvalue &plugins = mod["plugins"];
    // 1.3.2 (owner: «убери предупреждение о том что ссылки в сафари не будут вести в скайток»): left out silently.
    for (size_t i = 0; extOK && plugins.is_array() && i < plugins.size(); i++) {
        std::string rel = plugins[i].as_cstr();
        bool okName = rel.rfind("PlugIns/", 0) == 0 && rel.size() > 14 && rel.find("..") == std::string::npos &&
                      rel.compare(rel.size() - 6, 6, ".appex") == 0 && rel.find('/', 8) == std::string::npos;
        std::string src = std::string(cfg->modDir) + "/" + rel;
        if (!okName || !ZFile::IsFolder(src.c_str())) { Warn("Пропущено расширение мода: " + rel); continue; }
        std::string dst = app + "/" + rel;
        ZFile::RemoveFolder(dst.c_str());
        ZFile::CreateFolder((app + "/PlugIns").c_str());
        ZFile::CreateFolder(dst.c_str());
        int c = 0, sk = 0;
        if (!CopyTree(src, dst, false, c, sk)) return Fail("Не удалось скопировать расширение мода", errBuf, errBufLen);
    }
    jvalue &schemes = mod["urlSchemes"];
    if (schemes.is_array() && schemes.size() > 0) {
        info.read_plist_from_file("%s/Info.plist", app.c_str());
        jvalue &types = info["CFBundleURLTypes"];
        for (size_t i = 0; i < schemes.size(); i++) {
            std::string sc = schemes[i].as_cstr();
            bool okScheme = !sc.empty() && sc.size() < 32 && isalpha((unsigned char)sc[0]);
            for (char ch : sc) if (!isalnum((unsigned char)ch) && ch != '+' && ch != '-' && ch != '.') okScheme = false;
            if (!okScheme) { Warn("Пропущена URL-схема мода: " + sc); continue; }
            bool have = false;
            for (size_t t = 0; types.is_array() && t < types.size() && !have; t++) {
                jvalue &list = types[t]["CFBundleURLSchemes"];
                for (size_t k = 0; list.is_array() && k < list.size(); k++) if (sc == list[k].as_cstr()) have = true;
            }
            if (have) continue;
            jvalue entry;
            entry["CFBundleURLName"] = ("com.skytok." + sc).c_str();
            entry["CFBundleURLSchemes"].push_back(sc);
            types.push_back(entry);
        }
        info.style_write_plist_to_file("%s/Info.plist", app.c_str());
    }

    // 1.2.0: the version and name the owner gave the release when he made it public. The strings compiled into the
    // dylib can't change after it is signed (__TEXT), so the mod reads these from Info.plist (outside __TEXT).
    if (Has(cfg->displayVersion) || Has(cfg->updateName) || Has(cfg->betaTicket)) {
        info.read_plist_from_file("%s/Info.plist", app.c_str());
        if (Has(cfg->displayVersion)) info["SkyTokDisplayVersion"] = cfg->displayVersion;
        if (Has(cfg->updateName)) info["SkyTokUpdateName"] = cfg->updateName;
        if (Has(cfg->betaTicket)) info["SkyTokBetaTicket"] = cfg->betaTicket;
        info.style_write_plist_to_file("%s/Info.plist", app.c_str());
    }

    if (cfg->preSigned) {
        info.read_plist_from_file("%s/Info.plist", app.c_str());
        info["TSBundlePreSigned"] = true;
        // 1.4.13 (owner 07.12: «пофикси ошибку 175 при скачивании через джейл»): TrollStore reads TSBundlePreSigned only as
        // the old custom-root-certificate exploit, which iOS 15.5+ / 16 (Dopamine's range) lacks, so it re-signed every
        // binary with ldid anyway and ldid gave up on the ~900 MB MusicallyCore (error 175). TSPreAppliedExploitType 2
        // (CMS_SIGNERINFO_V1, iOS 14.0 – 16.6.1 and 17.0) makes it skip signing there; the jailbreak runs the ad-hoc binaries.
        info["TSPreAppliedExploitType"] = 2;
        info.style_write_plist_to_file("%s/Info.plist", app.c_str());
    }
    // 1.4.12 (07.12, LiveContainer: «вылетает окно аккаунта Apple при каждом входе»): the export without a certificate
    // (ad-hoc, not the TrollStore build) loses the iCloud containers in Info.plist; the entitlements go in archo.cpp.
    g_skytok_strip_apple_ents = adhoc && !cfg->preSigned;
    if (g_skytok_strip_apple_ents) {
        info.read_plist_from_file("%s/Info.plist", app.c_str());
        std::vector<std::string> keys;
        info.get_keys(keys);
        int dropped = 0;
        for (const std::string &k : keys)
            if (k.rfind("NSUbiquitous", 0) == 0) { info.erase(k.c_str()); dropped++; }
        if (dropped) info.style_write_plist_to_file("%s/Info.plist", app.c_str());
    }

    // Weak load command, same as the desktop pipeline (cyan): @rpath resolves to <app>/Frameworks.
    {
        ZMachO macho;
        if (!macho.Init(exePath.c_str())) return Fail("Не удалось открыть Mach-O приложения", errBuf, errBufLen);
        bool ok = macho.InjectDylib(true, ("@rpath/" + dylibName).c_str());
        macho.Free();
        if (!ok) return Fail("Не удалось добавить загрузку dylib в бинарник", errBuf, errBufLen);
    }

    if (onStage) onStage(CTStageSign, ctx);
    ZBundle bundle;
    bundle.m_bEnableDocuments = false;
    bundle.m_bRemoveExtensions = false;   // 1.2.3: TikTok's are already gone (above), the mod's stay
    (void)removeTikTokExtensions;
    bundle.m_bRemoveWatchApp = true;
    bundle.m_bRemoveUISupportedDevices = false;
    bundle.m_bInjectExtensions = false;
    if (Has(cfg->iconPNG)) bundle.m_strIconFile = cfg->iconPNG;
    std::vector<std::string> none;
    if (!bundle.SignFolder(&zsa, folder, Has(cfg->bundleID) ? cfg->bundleID : "", "",
                           Has(cfg->displayName) ? cfg->displayName : "", none, none,
                           /*force*/ true, /*weak*/ true, /*cache*/ false)) {
        return Fail("Ошибка подписи", errBuf, errBufLen);
    }

    if (onStage) onStage(CTStageZip, ctx);
    ZFile::RemoveFile(cfg->outputIPA);
    int level = cfg->zipLevel < 0 ? 0 : (cfg->zipLevel > 9 ? 9 : cfg->zipLevel);
    if (!PackFolder(folder, cfg->outputIPA, level, cfg->onProgress, ctx)) {
        ZFile::RemoveFile(cfg->outputIPA);
        return Fail("Не удалось упаковать готовый IPA", errBuf, errBufLen);
    }
    if (report) CopyOut(report->warnings, sizeof(report->warnings), gWarnings);
    cleanup.run();
    if (cfg->onProgress) cfg->onProgress(CTStageCleaned, 0, 0, ctx);
    return 0;
}

extern "C" int ct_sign_app(const CTSignConfig *cfg, CTStageCallback onStage, void *ctx, char *errBuf, int errBufLen) {
    std::lock_guard<std::mutex> lock(gLock);
    gErrors.clear();
    gWarnings.clear();
    g_zsign_log_hook = CollectLog;
    g_skytok_strip_apple_ents = false;   // 1.4.12: only the TikTok export turns it on, below
    struct Reset {
        ~Reset() { g_zsign_log_hook = NULL; }
    } reset;
    if (errBuf && errBufLen > 0) errBuf[0] = 0;
    if (!cfg || !Has(cfg->folder) || !Has(cfg->outputIPA)) return Fail("Неполные параметры подписи", errBuf, errBufLen);
    std::string folder = cfg->folder;
    std::string app;
    if (!FindApp(folder, app)) return Fail("Нет Payload/*.app", errBuf, errBufLen);

    ZSignAsset zsa;
    bool adhoc = !Has(cfg->p12Path);
    if (!zsa.Init("", adhoc ? "" : cfg->p12Path, adhoc ? "" : cfg->provisionPath, "",
                  Has(cfg->password) ? cfg->password : "", adhoc, false, false)) {
        return Fail("Не удалось загрузить сертификат или профиль", errBuf, errBufLen);
    }
    struct Cleanup {
        std::string dir;
        ~Cleanup() {
            if (dir.empty() || !ZFile::IsFolder(dir.c_str())) return;
            std::string trash = dir + ".trash-" + std::to_string((long long)time(NULL));
            if (rename(dir.c_str(), trash.c_str()) != 0) ZFile::RemoveFolder(dir.c_str());
        }
    } cleanup{folder};

    if (int fixed = FixSwiftUICore(app)) Warn("SwiftUICore → SwiftUI: " + std::to_string(fixed) + " (запуск на iOS 15–17)");
    if (onStage) onStage(CTStageSign, ctx);
    ZBundle bundle;
    bundle.m_bEnableDocuments = false;
    bundle.m_bRemoveExtensions = false;
    bundle.m_bRemoveWatchApp = false;
    bundle.m_bRemoveUISupportedDevices = false;
    bundle.m_bInjectExtensions = false;
    std::vector<std::string> none;
    if (!bundle.SignFolder(&zsa, folder, Has(cfg->bundleID) ? cfg->bundleID : "", "", "", none, none,
                           /*force*/ true, /*weak*/ true, /*cache*/ false)) {
        return Fail("Ошибка подписи", errBuf, errBufLen);
    }
    if (onStage) onStage(CTStageZip, ctx);
    ZFile::RemoveFile(cfg->outputIPA);
    int level = cfg->zipLevel < 0 ? 0 : (cfg->zipLevel > 9 ? 9 : cfg->zipLevel);
    if (!PackFolder(folder, cfg->outputIPA, level, cfg->onProgress, ctx)) {
        ZFile::RemoveFile(cfg->outputIPA);
        return Fail("Не удалось упаковать IPA", errBuf, errBufLen);
    }
    if (cfg->onProgress) cfg->onProgress(CTStageCleaned, 0, 0, ctx);
    return 0;
}

#include "zstd.h"

extern "C" int ct_zstd_patch(const char *oldPath, const char *patchPath, const char *outPath, char *errBuf, int errBufLen) {
    if (errBuf && errBufLen > 0) errBuf[0] = 0;
    auto fail = [&](const std::string &why) {
        if (errBuf && errBufLen > 0) snprintf(errBuf, errBufLen, "%s", why.c_str());
        return -1;
    };
    std::string old;
    if (!ZFile::ReadFile(oldPath, old)) return fail("no base file");
    FILE *in = fopen(patchPath, "rb");
    if (!in) return fail("no patch");
    FILE *out = fopen(outPath, "wb");
    if (!out) { fclose(in); return fail("cannot write"); }
    ZSTD_DCtx *d = ZSTD_createDCtx();
    int rc = 0;
    std::vector<char> ib(ZSTD_DStreamInSize()), ob(ZSTD_DStreamOutSize());
    size_t last = 1;
    if (!d || ZSTD_isError(ZSTD_DCtx_setParameter(d, ZSTD_d_windowLogMax, 31)) ||
        ZSTD_isError(ZSTD_DCtx_refPrefix(d, old.data(), old.size()))) {
        rc = fail("zstd init");
    }
    while (rc == 0) {
        size_t n = fread(ib.data(), 1, ib.size(), in);
        if (n == 0) break;
        ZSTD_inBuffer zi = {ib.data(), n, 0};
        while (zi.pos < zi.size) {
            ZSTD_outBuffer zo = {ob.data(), ob.size(), 0};
            last = ZSTD_decompressStream(d, &zo, &zi);
            if (ZSTD_isError(last)) { rc = fail(std::string("zstd: ") + ZSTD_getErrorName(last)); break; }
            if (fwrite(ob.data(), 1, zo.pos, out) != zo.pos) { rc = fail("write failed"); break; }
        }
    }
    if (rc == 0 && last != 0) rc = fail("patch truncated");
    ZSTD_freeDCtx(d);
    fclose(in);
    if (fclose(out) != 0 && rc == 0) rc = fail("write failed");
    if (rc != 0) remove(outPath);
    return rc;
}
