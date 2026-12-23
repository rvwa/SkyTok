// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// 1.4.30 (owner, Saved 337327: «встраивай в деб сразу и сам тикток»): packs the built TikTok with the mod into a .deb on
// the phone, so the server does not have to keep another ~600 MB per version. The package carries the IPA; its postinst
// gives it to appinst (AppSync Unified's installer), the way the «Джейлбрейк» build is installed, and removes the copy.
// Format: an ar archive of debian-binary, control.tar.gz and data.tar (not compressed: the IPA already is).
#include "ZSignBridge.h"

#include <algorithm>
#include <cctype>
#include <cstdio>
#include <cstring>
#include <ctime>
#include <string>
#include <vector>
#include <zlib.h>

namespace {

const char *kDir = "./var/jb/usr/share/skytok/";
const char *kFind =
    "A=\"$(command -v appinst || true)\"\n"
    "for p in /var/jb/usr/bin/appinst /var/jb/usr/local/bin/appinst; do [ -z \"$A\" ] && [ -x \"$p\" ] && A=\"$p\"; done\n";

bool okVersion(const std::string &v) {
    if (v.empty() || v.size() > 40 || v[0] < '0' || v[0] > '9') return false;
    for (char c : v) if (!(isalnum((unsigned char)c) || c == '.' || c == '+' || c == '~' || c == '-')) return false;
    return true;
}

// one ustar header; `type` '0' file, '5' folder
void tarHeader(std::string &out, const std::string &name, long long size, int mode, char type, long long now) {
    char h[512];
    memset(h, 0, sizeof(h));
    snprintf(h, 100, "%s", name.c_str());
    snprintf(h + 100, 8, "%07o", mode);
    snprintf(h + 108, 8, "%07o", 0);
    snprintf(h + 116, 8, "%07o", 0);
    snprintf(h + 124, 12, "%011llo", (unsigned long long)size);
    snprintf(h + 136, 12, "%011llo", (unsigned long long)now);
    memset(h + 148, ' ', 8);
    h[156] = type;
    memcpy(h + 257, "ustar", 6);
    memcpy(h + 263, "00", 2);
    snprintf(h + 265, 32, "root");
    snprintf(h + 297, 32, "wheel");
    unsigned sum = 0;
    for (unsigned char c : h) sum += c;
    snprintf(h + 148, 8, "%06o", sum);
    h[155] = ' ';
    out.append(h, sizeof(h));
}

void tarFile(std::string &out, const std::string &name, const std::string &data, int mode, long long now) {
    tarHeader(out, name, (long long)data.size(), mode, '0', now);
    out += data;
    out.append((512 - data.size() % 512) % 512, '\0');
}

bool gzip(const std::string &in, std::string &out) {
    z_stream z;
    memset(&z, 0, sizeof(z));
    if (deflateInit2(&z, 9, Z_DEFLATED, 15 + 16, 8, Z_DEFAULT_STRATEGY) != Z_OK) return false;
    out.resize(deflateBound(&z, in.size()) + 64);
    z.next_in = (Bytef *)in.data();
    z.avail_in = (uInt)in.size();
    z.next_out = (Bytef *)&out[0];
    z.avail_out = (uInt)out.size();
    int rc = deflate(&z, Z_FINISH);
    out.resize(z.total_out);
    deflateEnd(&z);
    return rc == Z_STREAM_END;
}

bool arMember(FILE *f, const char *name, long long size, long long now) {
    char h[61];
    int n = snprintf(h, sizeof(h), "%-16s%-12lld%-6d%-6d%-8s%-10lld`\n", name, now, 0, 0, "100644", size);
    return n == 60 && fwrite(h, 1, 60, f) == 60;
}

int fail(char *err, int len, const std::string &why, FILE *a, FILE *b, const char *half) {
    if (a) fclose(a);
    if (b) fclose(b);
    if (half) remove(half);
    if (err && len > 0) snprintf(err, (size_t)len, "%s", why.c_str());
    return -1;
}

}  // namespace

int ct_make_deb(const char *ipaPath, const char *outPath, const char *version, const char *tiktokVersion,
                CTProgressCallback onProgress, void *ctx, char *errBuf, int errBufLen) {
    std::string ver = version ? version : "", tk = tiktokVersion ? tiktokVersion : "";
    if (!okVersion(ver)) return fail(errBuf, errBufLen, "Не удалось собрать .deb: неверный номер версии", nullptr, nullptr, nullptr);
    if (!tk.empty() && !okVersion(tk)) tk.clear();
    FILE *in = fopen(ipaPath, "rb");
    if (!in) return fail(errBuf, errBufLen, "Не удалось собрать .deb: нет собранного IPA", nullptr, nullptr, nullptr);
    fseeko(in, 0, SEEK_END);
    long long size = (long long)ftello(in);
    fseeko(in, 0, SEEK_SET);
    // the tar's size field holds 8 GB, the ar's 9.9 GB
    if (size <= 0 || size >= (8LL << 30)) return fail(errBuf, errBufLen, "Не удалось собрать .deb: нет собранного IPA", in, nullptr, nullptr);
    long long now = (long long)time(nullptr);

    std::string control =
        "Package: site.skytok.tiktok\nName: SkyTok + TikTok\nVersion: " + ver + "\nArchitecture: iphoneos-arm64\nSection: Applications\n"
        "Depends: firmware (>= 15.0)\nConflicts: site.skytok.mod\nReplaces: site.skytok.mod\nMaintainer: nebeesny\nAuthor: nebeesny\n"
        "Homepage: https://skytok.site\nInstalled-Size: " + std::to_string(size / 1024 + 1) + "\n"
        "Description: TikTok" + (tk.empty() ? "" : " " + tk) + " с модом SkyTok\n"
        " Ставит TikTok, в который мод уже встроен. Нужны AppSync Unified и appinst.\n"
        " Обычный TikTok будет заменён. Удалить приложение можно с главного экрана.\n";
    std::string preinst = std::string("#!/var/jb/bin/sh\n") + kFind +
        "if [ -z \"$A\" ]; then echo \"SkyTok: сначала установи AppSync Unified и appinst\" >&2; exit 1; fi\nexit 0\n";
    std::string postinst = std::string("#!/var/jb/bin/sh\n[ \"$1\" = configure ] || exit 0\nIPA=/var/jb/usr/share/skytok/SkyTok.ipa\n"
        "[ -f \"$IPA\" ] || exit 0\n") + kFind +
        "if [ -z \"$A\" ]; then echo \"SkyTok: сначала установи AppSync Unified и appinst\" >&2; exit 1; fi\n"
        "\"$A\" \"$IPA\" || { echo \"SkyTok: appinst не установил TikTok\" >&2; exit 1; }\nrm -f \"$IPA\"\nexit 0\n";

    std::string ctar, cgz;
    tarHeader(ctar, "./", 0, 0755, '5', now);
    tarFile(ctar, "./control", control, 0644, now);
    tarFile(ctar, "./preinst", preinst, 0755, now);
    tarFile(ctar, "./postinst", postinst, 0755, now);
    ctar.append(1024, '\0');
    if (!gzip(ctar, cgz)) return fail(errBuf, errBufLen, "Не удалось собрать .deb: ошибка сжатия", in, nullptr, nullptr);

    std::string head;   // the folders and the IPA's own header; its bytes are streamed after it
    std::string dir = kDir;
    for (size_t i = 1; (i = dir.find('/', i)) != std::string::npos; i++) tarHeader(head, dir.substr(0, i + 1), 0, 0755, '5', now);
    tarHeader(head, dir + "SkyTok.ipa", size, 0644, '0', now);
    std::string tail((512 - size % 512) % 512 + 1024, '\0');

    FILE *out = fopen(outPath, "wb");
    const std::string full = "Не удалось собрать .deb: не записался файл, проверь свободное место";
    if (!out) return fail(errBuf, errBufLen, full, in, nullptr, nullptr);
    bool ok = fwrite("!<arch>\n", 1, 8, out) == 8 && arMember(out, "debian-binary", 4, now) && fwrite("2.0\n", 1, 4, out) == 4 &&
              arMember(out, "control.tar.gz", (long long)cgz.size(), now) && fwrite(cgz.data(), 1, cgz.size(), out) == cgz.size() &&
              (cgz.size() % 2 == 0 || fputc('\n', out) != EOF) &&
              arMember(out, "data.tar", (long long)head.size() + size + (long long)tail.size(), now) &&
              fwrite(head.data(), 1, head.size(), out) == head.size();
    std::vector<char> buf(1 << 20);
    long long done = 0;
    while (ok && done < size) {
        size_t want = (size_t)std::min<long long>((long long)buf.size(), size - done), got = fread(buf.data(), 1, want, in);
        if (got == 0) return fail(errBuf, errBufLen, "Не удалось собрать .deb: IPA не читается", in, out, outPath);
        ok = fwrite(buf.data(), 1, got, out) == got;
        done += (long long)got;
        if (onProgress) onProgress(CTStageZip, done, size, ctx);
    }
    ok = ok && fwrite(tail.data(), 1, tail.size(), out) == tail.size() && fflush(out) == 0;
    if (!ok) return fail(errBuf, errBufLen, full, in, out, outPath);
    fclose(in);
    if (fclose(out) != 0) { remove(outPath); return fail(errBuf, errBufLen, full, nullptr, nullptr, nullptr); }
    return 0;
}
