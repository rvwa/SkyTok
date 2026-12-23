// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// The run's journal (src/Features/Debug/CLDRun.c) on the computer: real processes that end in real ways, the next one reads
// what is left.  cc -I src/Features/Debug tools/analysis/run-test.c src/Features/Debug/CLDRun.c -o /tmp/run-test && /tmp/run-test
#include "CLDRun.h"
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

static char dir[] = "/tmp/run-test-XXXXXX";
static int bad, n;
static void put(const char *name) { char p[200]; snprintf(p, sizeof p, "%s/%s", dir, name); int f = open(p, O_CREAT | O_WRONLY, 0644); if (write(f, "x", 1) != 1) exit(9); close(f); }

typedef void (*Life)(void);
// runs one process of the app; what it saw of the run before comes back through its exit file
static void run(int build, const char *app, bool prewarm, Life life, int *death, int *starts, int *safe) {
    int p[2]; if (pipe(p)) exit(9);
    pid_t c = fork();
    if (!c) {
        CLDRunOpen(dir, build, app, prewarm);
        int out[3] = { CLDRunDeath(), CLDRunNow()->startDeaths, CLDRunNow()->safe };
        if (write(p[1], out, sizeof out) != sizeof out) _exit(9);
        life();
        _exit(0);
    }
    int out[3] = { -1, -1, -1 };
    if (read(p[0], out, sizeof out) != sizeof out) exit(9);
    close(p[0]); close(p[1]);
    int st; waitpid(c, &st, 0);
    if (death) *death = out[0];
    if (starts) *starts = out[1];
    if (safe) *safe = out[2];
}
static void die(void) { kill(getpid(), SIGKILL); pause(); }
static void idle(void) {}
static void onScreen(void) { CLDRunState(CLDRunLaunching); CLDRunState(CLDRunActive); CLDRunBeat(0, 400, 1500, 0); }
static void settle(void) { onScreen(); CLDRunNow()->settled = 1; }
static void killedOnScreen(void) { settle(); CLDRunBeat(0, 400, 1500, 0); die(); }
static void killedForMemory(void) { settle(); CLDRunBeat(0, 2900, 40, 0); die(); }
static void killedAfterWarning(void) { settle(); CLDRunWarning(); CLDRunBeat(0, 2000, 900, 0); die(); }
static void killedFrozen(void) { settle(); CLDRunBeat(6.5, 400, 1500, 0); die(); }
static void swipedAway(void) { settle(); CLDRunState(CLDRunInactive); die(); }
static void background(void) { settle(); CLDRunState(CLDRunInactive); CLDRunState(CLDRunBackground); die(); }
static void closedWell(void) { settle(); CLDRunEnds(CLDRunEndClosed); die(); }
static void relaunch(void) { settle(); CLDRunEnds(CLDRunEndRelaunch); CLDRunEnds(CLDRunEndClosed); die(); }
static void crashAtStart(void) { CLDRunState(CLDRunLaunching); put("crash-1-signal.txt"); CLDRunCaught("crash-1-signal.txt"); die(); }
static void crashLater(void) { settle(); put("crash-2-signal.txt"); CLDRunCaught("crash-2-signal.txt"); die(); }
static void survived(void) { settle(); CLDRunCaught("crash-3-gone.txt"); CLDRunState(CLDRunInactive); die(); }   // its file was taken away: no crash
static void frozenStart(void) { CLDRunState(CLDRunLaunching); CLDRunBeat(15, 200, 2000, 0); die(); }
static void swipedAtStart(void) { CLDRunState(CLDRunLaunching); CLDRunBeat(0.2, 200, 2000, 0); die(); }

static void check(const char *what, int got, int want) { n++; if (got != want) { bad++; printf("FAIL %s: %d, expected %d\n", what, got, want); } }
static void ends(const char *what, Life life, int want) {
    int d; run(290, "48.2.0", false, life, NULL, NULL, NULL);
    run(290, "48.2.0", false, closedWell, &d, NULL, NULL);
    check(what, d, want);
}

int main(void) {
    if (!mkdtemp(dir)) return 9;
    int d, s, safe;
    run(290, "48.2.0", false, closedWell, &d, &s, &safe);
    check("first run ever", d, CLDDeathNone); check("first run: not safe", safe, 0);
    ends("killed on the screen", killedOnScreen, CLDDeathKilled);
    ends("killed for memory", killedForMemory, CLDDeathMemory);
    ends("killed after a memory warning", killedAfterWarning, CLDDeathMemory);
    ends("killed while frozen", killedFrozen, CLDDeathFrozen);
    ends("swiped away", swipedAway, CLDDeathNone);
    ends("ended in the background", background, CLDDeathNone);
    ends("closed well", closedWell, CLDDeathNone);
    ends("the mod's own restart", relaunch, CLDDeathNone);
    ends("crash at the start", crashAtStart, CLDDeathCaught);
    ends("crash later", crashLater, CLDDeathCaught);
    ends("a fault the app survived", survived, CLDDeathNone);
    ends("frozen at the start", frozenStart, CLDDeathFrozen);
    ends("closed by hand at the start", swipedAtStart, CLDDeathNone);
    // an update in place of the running app, with and without a crash file
    run(290, "48.2.0", false, killedOnScreen, NULL, NULL, NULL);
    run(291, "48.2.0", false, closedWell, &d, NULL, NULL); check("updated while open", d, CLDDeathNone);
    run(290, "48.2.0", false, crashLater, NULL, NULL, NULL);
    run(291, "48.2.0", false, closedWell, &d, &s, NULL); check("crash, then an update", d, CLDDeathCaught); check("a new version starts clean", s, 0);
    // the phone restarted: another boot, and with no boot name a clock that went back
    CLDRun a = { .state = CLDRunActive, .build = 1, .monoBeat = 500 }, b = { .build = 1, .monoStart = 600 };
    strcpy(a.boot, "A"); strcpy(b.boot, "B"); check("restarted phone", CLDRunClassify(&a, &b, false), CLDDeathNone);
    a.boot[0] = b.boot[0] = 0; check("same start of the phone", CLDRunClassify(&a, &b, false), CLDDeathKilled);
    b.monoStart = 20; check("restarted phone, no boot name", CLDRunClassify(&a, &b, false), CLDDeathNone);
    // a loop of crashes at the start: the third start is the safe one, then the mod is tried again
    run(292, "48.2.0", false, crashAtStart, NULL, &s, &safe); check("loop 1", s * 10 + safe, 0);
    run(292, "48.2.0", false, crashAtStart, NULL, &s, &safe); check("loop 2", s * 10 + safe, 10);
    run(292, "48.2.0", false, onScreen, NULL, &s, &safe); check("loop 3 is safe", s * 10 + safe, 21);
    run(292, "48.2.0", false, crashAtStart, NULL, &s, &safe); check("then with the mod", s * 10 + safe, 10);
    run(292, "48.2.0", false, settle, NULL, &s, &safe); check("safe again", s * 10 + safe, 21);
    run(292, "48.2.0", false, settle, NULL, &s, &safe); check("a safe run leaves the mod one try", s * 10 + safe, 10);
    run(292, "48.2.0", false, settle, NULL, &s, &safe); check("a good run clears it", s * 10 + safe, 0);
    run(293, "48.2.0", false, swipedAtStart, NULL, NULL, NULL);
    run(293, "48.2.0", false, swipedAtStart, NULL, NULL, NULL);
    run(293, "48.2.0", true, idle, NULL, &s, &safe); check("closed by hand twice: no safe start", s * 10 + safe, 0);
    // a record that is not ours, and no folder at all
    char p[200]; snprintf(p, sizeof p, "%s/run.bin", dir); int f = open(p, O_WRONLY | O_TRUNC); if (write(f, "garbage", 7) != 7) return 9; close(f);
    run(293, "48.2.0", false, idle, &d, NULL, NULL); check("a broken file", d, CLDDeathNone);
    pid_t c = fork();
    if (!c) { CLDRunOpen(NULL, 1, NULL, false); CLDRunState(CLDRunActive); CLDRunBeat(0, 1, 1, 0); _exit(CLDRunDeath() == CLDDeathNone && CLDRunNow()->state == CLDRunActive ? 0 : 1); }
    int st; waitpid(c, &st, 0); check("no folder", WIFEXITED(st) ? WEXITSTATUS(st) : -1, 0);
    char cmd[200]; snprintf(cmd, sizeof cmd, "rm -r %s", dir); if (system(cmd)) return 9;
    printf("%d of %d ok\n", n - bad, n);
    return bad != 0;
}
