// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// The run's journal: one small record in a file mapped into memory (skytok-crashes/run.bin). Writing it is a store to memory,
// so it is up to date at any moment, and what was written stays in the file however the process ends, SIGKILL included.
// The next start reads it and tells how the run ended when nothing else could: killed for memory, killed while frozen,
// closed with no trace. Plain C, checked on the computer by tools/analysis/run-test.c.
#pragma once
#include <stdbool.h>
#include <stdint.h>

enum { CLDRunLoading = 0, CLDRunLaunching, CLDRunActive, CLDRunInactive, CLDRunBackground };
enum { CLDRunEndNone = 0, CLDRunEndClosed, CLDRunEndRelaunch };
typedef enum {
    CLDDeathNone = 0,   // closed as it should be, or nobody can tell (closed by hand, the background, a restart of the phone)
    CLDDeathCaught,     // a crash file was written
    CLDDeathFrozen,     // ended on the screen while the main thread was silent
    CLDDeathMemory,     // ended on the screen with the memory limit near
    CLDDeathKilled,     // ended on the screen with no trace at all
} CLDDeath;

typedef struct {
    uint32_t magic, size;
    char     boot[40];        // the phone's start this run belongs to
    char     app[24];         // TikTok's version
    int32_t  build;           // the mod's build
    int32_t  prewarm;         // iOS started the process ahead of time, nobody opened it
    int32_t  state, end;
    int32_t  settled;         // on the screen long enough to say the start went well
    int32_t  safe;            // this run goes without the mod's functions
    int32_t  startDeaths;     // starts in a row that ended in a crash before this run
    int32_t  mb, freeMB, heat, warnings;
    double   wallStart, wallBeat;     // seconds since 1970
    double   monoStart, monoBeat, monoActive, monoWarning;   // seconds since the phone's start
    double   silent;          // how long the main thread had not answered at the last beat
    char     screen[80];
    char     caught[64];      // the crash file this run wrote
} CLDRun;

// Opens the journal in `dir` and starts this run's record. Safe to call once per process. With no file to write to, the
// record lives in memory only and the previous run reads as «nobody can tell».
void CLDRunOpen(const char *dir, int build, const char *app, bool prewarm);
CLDRun *CLDRunNow(void);              // never NULL
const CLDRun *CLDRunBefore(void);     // the previous run's record, NULL when there is none
CLDDeath CLDRunDeath(void);           // how the previous run ended

void CLDRunState(int state);
void CLDRunEnds(int end);             // the first reason stays
void CLDRunBeat(double silent, int mb, int freeMB, int heat);
void CLDRunWarning(void);
void CLDRunScreen(const char *name);
void CLDRunCaught(const char *file);  // callable from a signal handler

// for the test
CLDDeath CLDRunClassify(const CLDRun *before, const CLDRun *now, bool fileThere);
int CLDRunStartDeaths(const CLDRun *before, const CLDRun *now, CLDDeath death);
