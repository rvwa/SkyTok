// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#include "CLDRun.h"
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <time.h>
#include <unistd.h>
#ifdef __APPLE__
#include <sys/sysctl.h>
#endif

#define CLD_RUN_MAGIC 0x534B5231u   // «SKR1»: a change of the record's layout changes its size, and an old one is not read
#define CLD_SETTLED 20.0            // seconds on the screen after which a start counts as a good one
#define CLD_FROZEN 4.0
#define CLD_LOW_MB 100
#define CLD_SAFE_AFTER 2

static CLDRun gLocal, gBefore;
static CLDRun *gRun = &gLocal;
static bool gHasBefore;
static CLDDeath gDeath;

static double CLDWall(void) { struct timeval t; gettimeofday(&t, NULL); return t.tv_sec + t.tv_usec / 1e6; }
static double CLDMono(void) {   // goes on while the phone sleeps; the clock in Settings does not move it
    struct timespec t;
#ifdef __APPLE__
    clock_gettime(CLOCK_MONOTONIC_RAW, &t);
#else
    clock_gettime(CLOCK_BOOTTIME, &t);
#endif
    return t.tv_sec + t.tv_nsec / 1e9;
}
static void CLDBootName(CLDRun *r) {
#ifdef __APPLE__
    size_t n = sizeof r->boot;
    if (sysctlbyname("kern.bootsessionuuid", r->boot, &n, NULL, 0) != 0) r->boot[0] = 0;
    r->boot[sizeof r->boot - 1] = 0;
#else
    r->boot[0] = 0;
#endif
}
static void CLDCopy(char *to, size_t cap, const char *from) {
    size_t i = 0;
    for (; from && from[i] && i + 1 < cap; i++) to[i] = from[i];
    to[i] = 0;
}

CLDRun *CLDRunNow(void) { return gRun; }
const CLDRun *CLDRunBefore(void) { return gHasBefore ? &gBefore : NULL; }
CLDDeath CLDRunDeath(void) { return gDeath; }

CLDDeath CLDRunClassify(const CLDRun *b, const CLDRun *now, bool fileThere) {
    if (!b) return CLDDeathNone;
    if (fileThere) return CLDDeathCaught;
    if (b->end != CLDRunEndNone) return CLDDeathNone;
    // the phone went off or restarted
    if (b->boot[0] && now->boot[0] ? strcmp(b->boot, now->boot) != 0 : now->monoStart < b->monoBeat) return CLDDeathNone;
    // an update took the place of the running app
    if (b->build != now->build || strcmp(b->app, now->app) != 0) return CLDDeathNone;
    if (b->state == CLDRunLoading || b->state == CLDRunLaunching)
        return !b->prewarm && b->silent >= 2 * CLD_FROZEN ? CLDDeathFrozen : CLDDeathNone;
    // Not active: the app switcher makes the app inactive before a swipe closes it, so that is a person closing it. A frozen
    // app never learns of the switcher and stays «active», which is right: it was frozen.
    if (b->state != CLDRunActive) return CLDDeathNone;
    if (b->silent >= CLD_FROZEN) return CLDDeathFrozen;
    if ((b->freeMB > 0 && b->freeMB < CLD_LOW_MB) || (b->monoWarning > 0 && b->monoBeat - b->monoWarning < 30)) return CLDDeathMemory;
    return CLDDeathKilled;
}

int CLDRunStartDeaths(const CLDRun *b, const CLDRun *now, CLDDeath death) {
    if (!b || b->build != now->build || strcmp(b->app, now->app) != 0) return 0;   // a new version starts from a clean page
    if (b->safe) return CLD_SAFE_AFTER - 1;   // one more try with the mod; a crash brings the safe start back
    if (b->settled) return 0;
    return b->startDeaths + (death == CLDDeathCaught || death == CLDDeathFrozen);
}

void CLDRunOpen(const char *dir, int build, const char *app, bool prewarm) {
    char path[1100];
    snprintf(path, sizeof path, "%s/run.bin", dir ? dir : "");
    int fd = dir ? open(path, O_RDWR | O_CREAT, 0644) : -1;
    if (fd >= 0) {
        gHasBefore = read(fd, &gBefore, sizeof gBefore) == (ssize_t)sizeof gBefore && gBefore.magic == CLD_RUN_MAGIC && gBefore.size == sizeof gBefore;
        if (gHasBefore) gBefore.boot[sizeof gBefore.boot - 1] = gBefore.app[sizeof gBefore.app - 1] =
                        gBefore.screen[sizeof gBefore.screen - 1] = gBefore.caught[sizeof gBefore.caught - 1] = 0;
        // the bytes are written the usual way first: on a full disk the record stays in memory instead of a page with no room
        if (ftruncate(fd, sizeof(CLDRun)) == 0 && pwrite(fd, &gLocal, sizeof gLocal, 0) == (ssize_t)sizeof gLocal) {
            void *m = mmap(NULL, sizeof(CLDRun), PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
            if (m != MAP_FAILED) gRun = m;
        }
        close(fd);
    }
    CLDRun r;
    memset(&r, 0, sizeof r);
    r.magic = CLD_RUN_MAGIC;
    r.size = sizeof r;
    r.build = build;
    r.prewarm = prewarm;
    r.freeMB = -1;
    CLDCopy(r.app, sizeof r.app, app);
    CLDBootName(&r);
    r.wallStart = r.wallBeat = CLDWall();
    r.monoStart = r.monoBeat = CLDMono();
    bool there = false;
    if (gHasBefore && gBefore.caught[0]) {
        struct stat st;
        snprintf(path, sizeof path, "%s/%s", dir, gBefore.caught);
        there = stat(path, &st) == 0 && st.st_size > 0;
    }
    gDeath = CLDRunClassify(gHasBefore ? &gBefore : NULL, &r, there);
    r.startDeaths = CLDRunStartDeaths(gHasBefore ? &gBefore : NULL, &r, gDeath);
    r.safe = r.startDeaths >= CLD_SAFE_AFTER;
    *gRun = r;
}

void CLDRunState(int state) {
    gRun->state = state;
    gRun->monoBeat = CLDMono();
    gRun->wallBeat = CLDWall();
    gRun->monoActive = state == CLDRunActive ? gRun->monoBeat : 0;
}
void CLDRunEnds(int end) { if (gRun->end == CLDRunEndNone) gRun->end = end; }
void CLDRunBeat(double silent, int mb, int freeMB, int heat) {
    gRun->monoBeat = CLDMono();
    gRun->wallBeat = CLDWall();
    gRun->silent = silent;
    gRun->mb = mb;
    gRun->freeMB = freeMB;
    gRun->heat = heat;
    if (!gRun->settled && gRun->state == CLDRunActive && gRun->monoActive > 0 && silent < 2 && gRun->monoBeat - gRun->monoActive >= CLD_SETTLED) gRun->settled = 1;
}
void CLDRunWarning(void) { gRun->warnings++; gRun->monoWarning = CLDMono(); }
void CLDRunScreen(const char *name) { CLDCopy(gRun->screen, sizeof gRun->screen, name); }
void CLDRunCaught(const char *file) { CLDCopy(gRun->caught, sizeof gRun->caught, file); }
