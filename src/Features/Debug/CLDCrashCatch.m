// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// 2.1.30 (owner: TikTok closes when a video is published; the system's crash list is a long way down in Settings): when
// the app ends on an uncaught exception or a fatal signal, what happened is written to Library/Caches/skytok-crashes: the
// versions, the reason, the call stack as image + offset, the mod's last log lines. The next start sends it (CLDAutoReport.m).
// 2.1.186 (owner 23.12: «сделай норм детектор крашей, чтобы все краши детектило»): how a run can end, and who sees it:
//   • a fault (bad memory, a trap, an illegal instruction): the Mach exception, taken on a thread of our own, so a stack that
//     ran out, on any thread, is no obstacle; the signal handler below is the second net for the same faults;
//   • abort() (an uncaught exception, C++ or Objective-C, a failed assertion), SIGPIPE, SIGSYS: the signal handler;
//   • an uncaught Objective-C exception: its name, reason and own stack, before the abort;
//   • exit() and kill() called by TikTok's own code; exit() called by anyone while the app is on the screen;
//   • SIGKILL (memory, the system's watchdog, a freeze ended by hand): nothing runs then, so the next start tells it from the
//     run's journal (CLDRun.h) and writes the file itself;
//   • and the system's own reports (MetricKit, CLDAutoReport.m) are read beside all of these.
// On the way of a crash nothing allocates and nothing asks the loader: its lock may be held by the thread that died. Images
// come from our own table, memory is read through the kernel, names of system functions are looked up on a spare thread
// that is waited for one second at most. The handlers that were there before (TikTok's reporter, the system's) still run:
// ours writes and hands the crash on. A fault that turns out not to be fatal (some runtimes catch their own) leaves no file:
// a watcher sees the app still running, removes it and puts the handlers back.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#include <signal.h>
#include <dlfcn.h>
#include <fcntl.h>
#include <unistd.h>
#include <time.h>
#include <string.h>
#include <sys/sysctl.h>
#include <sys/ucontext.h>
#include <mach/mach.h>
#include <mach-o/dyld.h>
#include <mach-o/loader.h>
#include <pthread.h>
#include <os/proc.h>
#import <QuartzCore/QuartzCore.h>
#import "CLDLogger.h"
#import "CLDVersion.h"
#import "CLDRebind.h"
#import "CLDRun.h"

void CLDLogTailWrite(int fd);
BOOL CLDModDisabled(void);
BOOL CLDSafeStart(void);
BOOL CLDSafeOnly(void);   // CLDVersionGate.m: off for this run only because of the safe start

static const int kSignals[] = { SIGSEGV, SIGBUS, SIGABRT, SIGILL, SIGTRAP, SIGFPE, SIGSYS, SIGPIPE };
#define CLD_NSIG (sizeof kSignals / sizeof kSignals[0])
static struct sigaction gOld[CLD_NSIG];
static char gDir[900];
static char gHead[300];
static char gFile[1000];          // the file the last crash wrote
static volatile int gIn;          // a crash is being handled (taken with an atomic exchange: two threads may die at once)
static volatile int gWriting, gByMach;
static volatile pthread_t gWriter;
static volatile sig_atomic_t gReturned;
static volatile time_t gWhen;
static NSUncaughtExceptionHandler *gPrevExc;
static void *(*gCppType)(void);   // __cxa_current_exception_type

#pragma mark - writing without Objective-C and without locks

static void CLDPut(int fd, const char *s) { if (s) write(fd, s, strlen(s)); }
static void CLDHex(int fd, uintptr_t v) {
    char b[20]; int i = 19; b[i] = 0;
    do { b[--i] = "0123456789abcdef"[v & 15]; v >>= 4; } while (v && i > 2);
    b[--i] = 'x'; b[--i] = '0';
    CLDPut(fd, b + i);
}
static void CLDDec(int fd, long v) {
    char b[24]; int i = 23; b[i] = 0; BOOL neg = v < 0; unsigned long u = neg ? (unsigned long)-v : (unsigned long)v;
    do { b[--i] = (char)('0' + u % 10); u /= 10; } while (u && i > 1);
    if (neg) b[--i] = '-';
    CLDPut(fd, b + i);
}
static void CLDCat(char *dst, size_t cap, const char *src) {
    size_t n = strlen(dst);
    while (*src && n + 1 < cap) dst[n++] = *src++;
    dst[n] = 0;
}
// memory read through the kernel: a wrong address is an answer, not a second fault
static BOOL CLDReadMem(uintptr_t at, void *out, size_t n) {
    vm_size_t got = 0;
    return at && vm_read_overwrite(mach_task_self(), (vm_address_t)at, n, (vm_address_t)out, &got) == KERN_SUCCESS && got == n;
}
static BOOL CLDReadWords(uintptr_t at, uintptr_t out[2]) { return (at & 7) == 0 && CLDReadMem(at, out, sizeof(uintptr_t) * 2); }

// The images of the process: read while all is well, looked through when it is not.
#define CLD_IMAGES 6000
static struct { uintptr_t lo; const char *name; } gImg[CLD_IMAGES];
static volatile uint32_t gImgN;
static void CLDImagesRead(void) {
    static uint32_t seen;
    uint32_t n = _dyld_image_count();
    if (n == seen) return;
    uint32_t k = 0;
    for (uint32_t i = 0; i < n && k < CLD_IMAGES; i++) {
        uintptr_t lo = (uintptr_t)_dyld_get_image_header(i);
        if (!lo) continue;
        if (gImg[k].lo != lo) {
            const char *path = _dyld_get_image_name(i), *base = path ? strrchr(path, '/') : NULL;
            const char *name = path ? strdup(base ? base + 1 : path) : NULL;   // the loader's own string goes with the image
            gImg[k].lo = lo;
            gImg[k].name = name ?: "?";
        }
        k++;
    }
    gImgN = k;
    seen = n;
}
static uintptr_t CLDTextEnd(uintptr_t lo) {
    struct mach_header_64 mh;
    if (!CLDReadMem(lo, &mh, sizeof mh) || mh.magic != MH_MAGIC_64) return 0;
    uintptr_t at = lo + sizeof mh;
    for (uint32_t i = 0; i < mh.ncmds && i < 12; i++) {
        struct segment_command_64 sg;
        if (!CLDReadMem(at, &sg, sizeof sg) || !sg.cmdsize) return 0;
        if (sg.cmd == LC_SEGMENT_64 && !strncmp(sg.segname, "__TEXT", 16)) return lo + sg.vmsize;
        at += sg.cmdsize;
    }
    return 0;
}
// «MusicallyCore + 0x1a2b3c»: enough to find the place in the binary.
static void CLDFrame(int fd, uintptr_t addr) {
    CLDHex(fd, addr);
    uint32_t best = UINT32_MAX;
    for (uint32_t i = 0; i < gImgN; i++)
        if (gImg[i].lo <= addr && (best == UINT32_MAX || gImg[i].lo > gImg[best].lo)) best = i;
    if (best != UINT32_MAX && addr < CLDTextEnd(gImg[best].lo)) {
        CLDPut(fd, " "); CLDPut(fd, gImg[best].name);
        CLDPut(fd, " + "); CLDHex(fd, addr - gImg[best].lo);
    }
    CLDPut(fd, "\n");
}

// Names of the functions, on a thread of their own: dladdr waits for the loader's lock, and the thread that died may hold it.
static semaphore_t gNamesGo, gNamesDone;
static uintptr_t gStack[64];
static int gStackN, gNamesFd;
static void *CLDNamesThread(__unused void *x) {
    pthread_setname_np("skytok.names");
    for (;;) {
        kern_return_t kr = semaphore_wait(gNamesGo);
        if (kr == KERN_ABORTED) continue;
        if (kr != KERN_SUCCESS) return NULL;
        for (int i = 0; i < gStackN; i++) {
            Dl_info d;
            if (!dladdr((void *)gStack[i], &d) || !d.dli_sname) continue;
            CLDHex(gNamesFd, gStack[i]); CLDPut(gNamesFd, " "); CLDPut(gNamesFd, d.dli_sname);
            CLDPut(gNamesFd, " + "); CLDHex(gNamesFd, gStack[i] - (uintptr_t)d.dli_saddr); CLDPut(gNamesFd, "\n");
        }
        semaphore_signal(gNamesDone);
    }
}
static void CLDWriteStack(int fd, const uintptr_t *pcs, int n) {
    CLDPut(fd, "---- stack ----\n");
    gStackN = 0;
    for (int i = 0; i < n && i < 64; i++) { CLDFrame(fd, pcs[i]); gStack[gStackN++] = pcs[i]; }
    if (!gNamesGo || !gNamesDone) return;
    CLDPut(fd, "---- names ----\n");
    gNamesFd = fd;
    semaphore_signal(gNamesGo);
    semaphore_timedwait(gNamesDone, (mach_timespec_t){ 1, 0 });
}

static int CLDOpenNew(const char *kind) {
    if (!gDir[0] || CLDRunNow()->end != CLDRunEndNone) return -1;   // already leaving: what breaks on the way out is no crash
    char name[64] = "crash-";
    char num[24]; int i = 23; num[i] = 0; unsigned long t = (unsigned long)time(NULL);
    do { num[--i] = (char)('0' + t % 10); t /= 10; } while (t && i > 0);
    CLDCat(name, sizeof name, num + i);
    CLDCat(name, sizeof name, "-");
    CLDCat(name, sizeof name, kind);
    CLDCat(name, sizeof name, ".txt");
    gFile[0] = 0;
    CLDCat(gFile, sizeof gFile, gDir);
    CLDCat(gFile, sizeof gFile, "/");
    CLDCat(gFile, sizeof gFile, name);
    int fd = open(gFile, O_WRONLY | O_CREAT | O_TRUNC, 0644);
    if (fd >= 0) CLDRunCaught(name);   // the journal names it: the next start knows how this run ended
    return fd;
}
static const char *CLDStateName(int s) {
    switch (s) {
        case CLDRunLoading: return "loading"; case CLDRunLaunching: return "starting"; case CLDRunActive: return "on the screen";
        case CLDRunInactive: return "inactive"; case CLDRunBackground: return "in the background";
    }
    return "?";
}
static void CLDWriteRun(int fd) {
    const CLDRun *r = CLDRunNow();
    CLDPut(fd, "run: "); CLDPut(fd, CLDStateName(r->state));
    CLDPut(fd, ", up "); CLDDec(fd, (long)time(NULL) - (long)r->wallStart); CLDPut(fd, " s, screen "); CLDPut(fd, r->screen[0] ? r->screen : "-");
    CLDPut(fd, ", memory "); CLDDec(fd, r->mb); CLDPut(fd, " MB, left "); CLDDec(fd, (long)(os_proc_available_memory() >> 20)); CLDPut(fd, " MB\n");
}
static const uintptr_t kStrip = 0x0000000FFFFFFFFFULL;   // the pointer-auth bits off (system code signs what it keeps on the stack)
#if defined(__arm64__)
static int CLDWalk(const arm_thread_state64_t *st, uintptr_t *out, int max) {
    int n = 0;
    out[n++] = (uintptr_t)__darwin_arm_thread_state64_get_pc(*st) & kStrip;
    out[n++] = (uintptr_t)__darwin_arm_thread_state64_get_lr(*st) & kStrip;
    uintptr_t fp = (uintptr_t)__darwin_arm_thread_state64_get_fp(*st) & kStrip, w[2];
    while (n < max && CLDReadWords(fp, w)) {
        uintptr_t next = w[0] & kStrip, ret = w[1] & kStrip;
        if (!ret) break;
        out[n++] = ret;
        if (next <= fp) break;
        fp = next;
    }
    return n;
}
#endif
static void CLDThreadName(int fd, thread_t t) {   // asked from the kernel: the pthread list has a lock
    thread_extended_info_data_t x;
    mach_msg_type_number_t c = THREAD_EXTENDED_INFO_COUNT;
    if (thread_info(t, THREAD_EXTENDED_INFO, (thread_info_t)&x, &c) != KERN_SUCCESS) return;
    x.pth_name[sizeof x.pth_name - 1] = 0;
    CLDPut(fd, x.pth_name[0] ? x.pth_name : "no name");
}
// 2.1.113 (owner: «систему сборов логов/крашей возьми с эталона»): as in the reference's crash reports, the stack of every
// other thread at that moment (the trouble is often on another thread: a lock somebody never let go).
static void CLDWriteThreads(int fd, thread_t dead) {
#if defined(__arm64__)
    thread_act_array_t list = NULL;
    mach_msg_type_number_t count = 0;
    if (task_threads(mach_task_self(), &list, &count) != KERN_SUCCESS || !list) return;
    thread_t me = mach_thread_self();
    unsigned shown = 0;
    for (mach_msg_type_number_t i = 0; i < count && shown < 40; i++) {
        thread_t t = list[i];
        if (t == me || t == dead) continue;
        arm_thread_state64_t st;
        mach_msg_type_number_t sc = ARM_THREAD_STATE64_COUNT;
        if (thread_get_state(t, ARM_THREAD_STATE64, (thread_state_t)&st, &sc) != KERN_SUCCESS) continue;
        shown++;
        CLDPut(fd, "---- thread "); CLDDec(fd, (long)i); CLDPut(fd, " ("); CLDThreadName(fd, t); CLDPut(fd, ") ----\n");
        uintptr_t pcs[16];
        int n = CLDWalk(&st, pcs, 16);
        for (int k = 0; k < n; k++) CLDFrame(fd, pcs[k]);
    }
    for (mach_msg_type_number_t i = 0; i < count; i++) mach_port_deallocate(mach_task_self(), list[i]);
    vm_deallocate(mach_task_self(), (vm_address_t)list, sizeof(thread_t) * count);
    mach_port_deallocate(mach_task_self(), me);
#endif
}
static void CLDWriteTail(int fd) {
    CLDPut(fd, "---- last lines of the mod's log ----\n");
    CLDLogTailWrite(fd);
    CLDPut(fd, "\n");
}
// A C++ exception nobody caught ends in abort(): its type is all that is left of it.
static void CLDWriteCpp(int fd) {
    void *type = gCppType ? gCppType() : NULL;
    uintptr_t w[2];
    char name[17] = {0};
    if (!type || !CLDReadWords((uintptr_t)type, w)) return;
    CLDPut(fd, "C++ exception: ");
    uintptr_t at = w[1] & 0x7FFFFFFFFFFFFFFFULL;   // the top bit marks a name that is not unique
    for (int i = 0; i < 8 && CLDReadMem(at, name, 16); i++, at += 16) { CLDPut(fd, name); if (strlen(name) < 16) break; }
    CLDPut(fd, "\n");
}

static const char *CLDSignalName(int sig) {
    switch (sig) {
        case SIGSEGV: return "SIGSEGV"; case SIGBUS: return "SIGBUS"; case SIGABRT: return "SIGABRT";
        case SIGILL: return "SIGILL"; case SIGTRAP: return "SIGTRAP"; case SIGFPE: return "SIGFPE";
        case SIGSYS: return "SIGSYS"; case SIGPIPE: return "SIGPIPE";
    }
    return "signal";
}

#pragma mark - signals

static void CLDOnSignal(int sig, siginfo_t *si, void *ucv);
static BOOL CLDOurs(const struct sigaction *a) { return (a->sa_flags & SA_SIGINFO) && a->sa_sigaction == CLDOnSignal; }
static void CLDRestoreOld(void) {
    for (size_t i = 0; i < CLD_NSIG; i++) {
        struct sigaction cur;
        if (sigaction(kSignals[i], NULL, &cur) == 0 && CLDOurs(&cur)) sigaction(kSignals[i], &gOld[i], NULL);
    }
}

static void CLDOnSignal(int sig, siginfo_t *si, void *ucv) {
    if (__atomic_exchange_n(&gIn, 1, __ATOMIC_SEQ_CST)) {
        if (!__atomic_exchange_n(&gByMach, 0, __ATOMIC_SEQ_CST)) {
            // Another thread is still writing its crash: it gets three seconds to finish.
            if (gWriting && !pthread_equal(gWriter, pthread_self()))
                for (int i = 0; i < 300 && gWriting; i++) nanosleep(&(struct timespec){ 0, 10000000 }, NULL);
            // Else re-entered: a second fault while writing, or the previous handler calling us back as its own predecessor.
            // The default action from here on, so the app always ends instead of looping.
            signal(sig, SIG_DFL);
            return;
        }
        // the Mach thread has written this one: it is only handed on below
    } else {
        gReturned = 0;
        gWhen = time(NULL);
        gWriter = pthread_self();
        gWriting = 1;
        int fd = CLDOpenNew("signal");
        if (fd >= 0) {
            CLDPut(fd, gHead);
            CLDPut(fd, "signal "); CLDPut(fd, CLDSignalName(sig)); CLDPut(fd, " ("); CLDDec(fd, sig);
            CLDPut(fd, "), code "); CLDDec(fd, si ? si->si_code : 0);
            CLDPut(fd, ", address "); CLDHex(fd, si ? (uintptr_t)si->si_addr : 0); CLDPut(fd, "\n");
            if (sig == SIGABRT) CLDWriteCpp(fd);
            CLDWriteRun(fd);
            thread_t me = mach_thread_self();
            CLDPut(fd, "thread: "); if (pthread_main_np()) CLDPut(fd, "main, "); CLDThreadName(fd, me); CLDPut(fd, "\n");
#if defined(__arm64__)
            ucontext_t *uc = (ucontext_t *)ucv;
            if (uc && uc->uc_mcontext) {
                uintptr_t pcs[64];
                CLDWriteStack(fd, pcs, CLDWalk(&uc->uc_mcontext->__ss, pcs, 64));
            }
#endif
            CLDWriteTail(fd);
            CLDWriteThreads(fd, me);
            mach_port_deallocate(mach_task_self(), me);
            close(fd);
        }
        gWriting = 0;
    }
    // Hand the crash on: the handler that was there before ours (TikTok's reporter), or the system's default.
    size_t k = 0;
    while (k < CLD_NSIG && kSignals[k] != sig) k++;
    CLDRestoreOld();
    if (k < CLD_NSIG) {
        struct sigaction *o = &gOld[k];
        if ((o->sa_flags & SA_SIGINFO) && o->sa_sigaction) o->sa_sigaction(sig, si, ucv);
        else if (!(o->sa_flags & SA_SIGINFO) && o->sa_handler != SIG_DFL && o->sa_handler != SIG_IGN) o->sa_handler(sig);
        else if (sig == SIGABRT || sig == SIGPIPE || sig == SIGSYS) { signal(sig, SIG_DFL); raise(sig); }   // no instruction to run again
    }
    // A fault re-runs the instruction and lands in the handler now installed; abort() raises again by default.
    gReturned = 1;
}

static void CLDInstallSignals(void) {
    struct sigaction sa;
    memset(&sa, 0, sizeof sa);
    sa.sa_sigaction = CLDOnSignal;
    sa.sa_flags = SA_SIGINFO | SA_ONSTACK;
    sigemptyset(&sa.sa_mask);
    for (size_t i = 0; i < CLD_NSIG; i++) {
        struct sigaction cur;
        if (sigaction(kSignals[i], NULL, &cur) != 0 || CLDOurs(&cur)) continue;   // ours is on top already
        if (!(cur.sa_flags & SA_SIGINFO) && cur.sa_handler == SIG_IGN) continue;    // ignored (SIGPIPE, mostly): it ends nothing
        gOld[i] = cur;
        sigaction(kSignals[i], &sa, NULL);
    }
}

// A stack of its own for the handler, so a stack overflow can still be written down.
static void CLDAltStack(void) {
    static char *stack;
    if (stack) return;
    stack = malloc(64 * 1024);
    if (!stack) return;
    stack_t ss = { .ss_sp = stack, .ss_size = 64 * 1024, .ss_flags = 0 };
    sigaltstack(&ss, NULL);
}

#pragma mark - Mach exceptions

// The kernel's message (mach_exc.defs, mach_exception_raise) and the answer to it.
#pragma pack(push, 4)
typedef struct {
    mach_msg_header_t head;
    mach_msg_body_t body;
    mach_msg_port_descriptor_t thread, task;
    NDR_record_t ndr;
    exception_type_t exception;
    mach_msg_type_number_t codes;
    int64_t code[2];
    char room[512];
} CLDExcAsk;
typedef struct { mach_msg_header_t head; NDR_record_t ndr; kern_return_t result; } CLDExcAnswer;
#pragma pack(pop)

static const exception_mask_t kExcMask = EXC_MASK_BAD_ACCESS | EXC_MASK_BAD_INSTRUCTION | EXC_MASK_ARITHMETIC | EXC_MASK_BREAKPOINT;
typedef struct {
    mach_msg_type_number_t n;
    exception_mask_t mask[EXC_TYPES_COUNT];
    mach_port_t port[EXC_TYPES_COUNT];
    exception_behavior_t how[EXC_TYPES_COUNT];
    thread_state_flavor_t flavor[EXC_TYPES_COUNT];
} CLDExcPorts;
static CLDExcPorts gOldExc;
static mach_port_t gExcPort;
static volatile int gEased;   // writes of TikTok's rebinder that were let through (told in the log)

static const char *CLDExcName(exception_type_t e) {
    switch (e) {
        case EXC_BAD_ACCESS: return "EXC_BAD_ACCESS"; case EXC_BAD_INSTRUCTION: return "EXC_BAD_INSTRUCTION";
        case EXC_ARITHMETIC: return "EXC_ARITHMETIC"; case EXC_BREAKPOINT: return "EXC_BREAKPOINT";
    }
    return "exception";
}
static void CLDExcHandBack(BOOL toOld) {
    if (!toOld || !gOldExc.n) {
        task_set_exception_ports(mach_task_self(), kExcMask, MACH_PORT_NULL, EXCEPTION_DEFAULT, THREAD_STATE_NONE);
        return;
    }
    for (mach_msg_type_number_t i = 0; i < gOldExc.n; i++) {
        BOOL none = !MACH_PORT_VALID(gOldExc.port[i]);
        task_set_exception_ports(mach_task_self(), gOldExc.mask[i], none ? MACH_PORT_NULL : gOldExc.port[i],
                                 none ? EXCEPTION_DEFAULT : gOldExc.how[i], none ? THREAD_STATE_NONE : gOldExc.flavor[i]);
    }
}
static void CLDWriteExc(const CLDExcAsk *m) {
    int fd = CLDOpenNew("fault");
    if (fd < 0) return;
    thread_t dead = m->thread.name;
    CLDPut(fd, gHead);
    CLDPut(fd, CLDExcName(m->exception)); CLDPut(fd, ", code "); CLDHex(fd, (uintptr_t)m->code[0]);
    CLDPut(fd, ", address "); CLDHex(fd, m->codes > 1 ? (uintptr_t)m->code[1] : 0); CLDPut(fd, "\n");
    CLDWriteRun(fd);
    CLDPut(fd, "thread: "); CLDThreadName(fd, dead); CLDPut(fd, "\n");
#if defined(__arm64__)
    arm_thread_state64_t st;
    mach_msg_type_number_t c = ARM_THREAD_STATE64_COUNT;
    if (thread_get_state(dead, ARM_THREAD_STATE64, (thread_state_t)&st, &c) == KERN_SUCCESS) {
        uintptr_t pcs[64];
        CLDWriteStack(fd, pcs, CLDWalk(&st, pcs, 64));
    }
#endif
    CLDWriteTail(fd);
    CLDWriteThreads(fd, dead);
    close(fd);
}
// 24.12 (8 phones on 2.4, at the start): TikTok's symbol rebinder walks the loaded libraries on a background thread, asks
// whether a pointer page may be written, and writes. When the loader finishes a library in between, that page has just become
// read-only and the write ends the app (MusicallyCore 0x1f17d9a0). The page is opened the way TikTok itself opens one it finds
// closed (a private copy, writable) and the same write runs again. Only this one store, known by its three instructions
// («str x1, [x0]; mov w0, #1; ret») and its address register; everything else stays a crash.
static BOOL CLDExcRebindStore(const CLDExcAsk *m) {
#if defined(__arm64__)
    static int eased;
    if (m->exception != EXC_BAD_ACCESS || m->codes < 2 || m->code[0] != KERN_PROTECTION_FAILURE || eased >= 256) return NO;
    arm_thread_state64_t st;
    mach_msg_type_number_t c = ARM_THREAD_STATE64_COUNT;
    if (thread_get_state(m->thread.name, ARM_THREAD_STATE64, (thread_state_t)&st, &c) != KERN_SUCCESS) return NO;
    uint32_t in[3];
    uintptr_t at = (uintptr_t)m->code[1], pc = (uintptr_t)arm_thread_state64_get_pc(st) & kStrip;
    if (st.__x[0] != at || (at & 7) || !CLDReadMem(pc, in, sizeof in)) return NO;
    if (in[0] != 0xf9000001 || in[1] != 0x52800020 || in[2] != 0xd65f03c0) return NO;
    vm_address_t page = at & ~(uintptr_t)(vm_page_size - 1);
    if (vm_protect(mach_task_self(), page, vm_page_size, 0, VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY) != KERN_SUCCESS) return NO;
    eased++;
    gEased = eased;
    return YES;
#else
    return NO;
#endif
}
static void CLDExcReply(const CLDExcAsk *m, kern_return_t result) {
    CLDExcAnswer a;
    memset(&a, 0, sizeof a);
    a.head.msgh_bits = MACH_MSGH_BITS(MACH_MSGH_BITS_REMOTE(m->head.msgh_bits), 0);
    a.head.msgh_size = sizeof a;
    a.head.msgh_remote_port = m->head.msgh_remote_port;
    a.head.msgh_id = m->head.msgh_id + 100;
    a.ndr = m->ndr;
    a.result = result;
    mach_msg(&a.head, MACH_SEND_MSG, sizeof a, 0, MACH_PORT_NULL, MACH_MSG_TIMEOUT_NONE, MACH_PORT_NULL);
    mach_port_deallocate(mach_task_self(), m->thread.name);
    mach_port_deallocate(mach_task_self(), m->task.name);
}
static void *CLDExcServer(__unused void *x) {
    pthread_setname_np("skytok.crash");
    for (;;) {
        CLDExcAsk m;
        memset(&m, 0, sizeof m);
        kern_return_t kr = mach_msg(&m.head, MACH_RCV_MSG, 0, sizeof m, gExcPort, MACH_MSG_TIMEOUT_NONE, MACH_PORT_NULL);
        if (kr == MACH_RCV_INVALID_NAME || kr == MACH_RCV_PORT_DIED || kr == MACH_RCV_PORT_CHANGED) return NULL;
        if (kr != MACH_MSG_SUCCESS) continue;
        if (CLDExcRebindStore(&m)) { CLDExcReply(&m, KERN_SUCCESS); continue; }
        if (!__atomic_exchange_n(&gIn, 1, __ATOMIC_SEQ_CST)) {
            CLDExcHandBack(YES);   // first of all: a fault in the lines below must not wait for this very thread
            gReturned = 0;
            gWhen = time(NULL);
            gWriter = pthread_self();
            gWriting = 1;
            CLDWriteExc(&m);
            gWriting = 0;
            gByMach = 1;           // the signal that follows is the same crash
        } else {
            // A second fault, or the previous reporter handing the same one back: the system's default ends the app now.
            CLDExcHandBack(NO);
            for (size_t i = 0; i < CLD_NSIG; i++) signal(kSignals[i], SIG_DFL);
        }
        // «Not handled»: the kernel turns the exception into a signal, and what was there before us takes its turn.
        CLDExcReply(&m, KERN_FAILURE);
    }
}
static BOOL CLDStartThread(void *(*body)(void *)) {
    pthread_t t;
    pthread_attr_t at;
    pthread_attr_init(&at);
    pthread_attr_setdetachstate(&at, PTHREAD_CREATE_DETACHED);
    pthread_attr_setstacksize(&at, 256 * 1024);
    int r = pthread_create(&t, &at, body, NULL);
    pthread_attr_destroy(&at);
    return r == 0;
}
static BOOL CLDInstallMach(void) {
    if (!gExcPort) {
        mach_port_t p = MACH_PORT_NULL;
        if (mach_port_allocate(mach_task_self(), MACH_PORT_RIGHT_RECEIVE, &p) != KERN_SUCCESS) return NO;
        if (mach_port_insert_right(mach_task_self(), p, p, MACH_MSG_TYPE_MAKE_SEND) != KERN_SUCCESS) return NO;
        gExcPort = p;
        if (!CLDStartThread(CLDExcServer)) { gExcPort = MACH_PORT_NULL; return NO; }   // nobody to answer: never installed
    }
    CLDExcPorts now;
    memset(&now, 0, sizeof now);
    now.n = EXC_TYPES_COUNT;
    if (task_get_exception_ports(mach_task_self(), kExcMask, now.mask, &now.n, now.port, now.how, now.flavor) != KERN_SUCCESS) return NO;
    // A breakpoint port somebody else holds is left to them: hook libraries work through it (the hook is a breakpoint, not a
    // crash). A trap that is a crash still comes to the signal handler.
    exception_mask_t want = kExcMask;
    BOOL ours = now.n > 0;
    for (mach_msg_type_number_t i = 0; i < now.n; i++) {
        BOOL others = MACH_PORT_VALID(now.port[i]) && now.port[i] != gExcPort;
        if (others && (now.mask[i] & EXC_MASK_BREAKPOINT)) want &= ~(exception_mask_t)EXC_MASK_BREAKPOINT;
        if (now.port[i] != gExcPort && (now.mask[i] & want)) ours = NO;
    }
    if (ours) return YES;
    for (mach_msg_type_number_t i = 0; i < now.n; i++) if (now.port[i] == gExcPort) now.port[i] = MACH_PORT_NULL;
    CLDExcPorts was = gOldExc;
    gOldExc = now;   // before ours goes in: a crash in between must find it
    if (task_set_exception_ports(mach_task_self(), want, gExcPort, (exception_behavior_t)(EXCEPTION_DEFAULT | MACH_EXCEPTION_CODES), THREAD_STATE_NONE) == KERN_SUCCESS) return YES;
    gOldExc = was;
    return NO;
}

#pragma mark - uncaught Objective-C exceptions

static volatile int gExcDepth;
static void CLDOnException(NSException *e) {
    // gIn first: the abort() that follows is the same crash, and a fault while this is written must not start a second file
    if (__atomic_fetch_add(&gExcDepth, 1, __ATOMIC_SEQ_CST) == 0 && !__atomic_exchange_n(&gIn, 1, __ATOMIC_SEQ_CST)) {
        gReturned = 0;
        gWhen = time(NULL);
        gWriter = pthread_self();
        gWriting = 1;
        @try {
            int fd = CLDOpenNew("exception");
            if (fd >= 0) {
                NSMutableString *s = [NSMutableString stringWithUTF8String:gHead];
                [s appendFormat:@"exception %@: %@\n", e.name, e.reason];
                NSArray<NSNumber *> *addrs = e.callStackReturnAddresses;
                CLDPut(fd, s.UTF8String);
                CLDWriteRun(fd);
                thread_t me = mach_thread_self();
                CLDPut(fd, "thread: "); if (pthread_main_np()) CLDPut(fd, "main, "); CLDThreadName(fd, me); CLDPut(fd, "\n");
                uintptr_t pcs[64];
                int n = 0;
                for (NSNumber *x in addrs) if (n < 64) pcs[n++] = x.unsignedLongValue;
                CLDWriteStack(fd, pcs, n);
                CLDWriteTail(fd);
                CLDWriteThreads(fd, me);
                mach_port_deallocate(mach_task_self(), me);
                close(fd);
            }
        } @catch (__unused NSException *x) {}
        gWriting = 0;
    }
    // 24.12 (a crash report: the stack was this and TikTok's reporter by turns until it ran out): each of the two keeps the other as
    // «the one before». The chain is walked once.
    static volatile int walked;
    if (gPrevExc && gPrevExc != CLDOnException && !__atomic_exchange_n(&walked, 1, __ATOMIC_SEQ_CST)) gPrevExc(e);
}

static void CLDInstallException(void) {
    NSUncaughtExceptionHandler *cur = NSGetUncaughtExceptionHandler();
    if (cur == CLDOnException) return;
    gPrevExc = cur;
    NSSetUncaughtExceptionHandler(CLDOnException);
}

#pragma mark - reading them back

static NSString *CLDCrashDir(void) {
    NSString *caches = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject;
    return caches ? [caches stringByAppendingPathComponent:@"skytok-crashes"] : nil;
}
static NSArray<NSString *> *CLDCrashFiles(void) {
    NSString *dir = CLDCrashDir();
    NSArray *names = dir ? [NSFileManager.defaultManager contentsOfDirectoryAtPath:dir error:nil] : nil;
    NSMutableArray *out = [NSMutableArray array];
    // 2.1.55: the freezes the watchdog caught (hang-<unix time>.txt, the main thread's stack) go into the report too
    for (NSString *n in names) if (([n hasPrefix:@"crash-"] || [n hasPrefix:@"hang-"]) && [n hasSuffix:@".txt"]) [out addObject:[dir stringByAppendingPathComponent:n]];
    // <kind>-<unix time>…: newest first
    [out sortUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        NSString *x = [a.lastPathComponent substringFromIndex:[a.lastPathComponent rangeOfString:@"-"].location + 1];
        NSString *y = [b.lastPathComponent substringFromIndex:[b.lastPathComponent rangeOfString:@"-"].location + 1];
        return [y compare:x options:NSNumericSearch];
    }];
    return out;
}

// The newest crash files as text (newest first), nil when there are none. Used by the log report.
NSString *CLDCrashReportText(NSUInteger maxFiles) {
    NSArray *files = CLDCrashFiles();
    if (!files.count) return nil;
    NSMutableString *r = [NSMutableString string];
    for (NSUInteger i = 0; i < files.count && i < maxFiles; i++) {
        NSString *t = [NSString stringWithContentsOfFile:files[i] encoding:NSUTF8StringEncoding error:nil];
        if (!t) {
            NSData *d = [NSData dataWithContentsOfFile:files[i]];
            t = d ? [[NSString alloc] initWithData:d encoding:NSISOLatin1StringEncoding] : nil;
        }
        if (t.length) [r appendFormat:@"== %@ ==\n%@\n", [files[i] lastPathComponent], t];
    }
    return r.length ? r : nil;
}

// 15.12 (owner, Saved 324992: «мод уже раз 10 крашнулся, и краши даже в аналитике на айфоне не появились»): a run that ends
// with no report anywhere, the system's own included, ended itself — exit() or kill() called by TikTok's own code. Those
// calls from TikTok's binaries (never the system's, never ours) come here first: who called is written down as a crash file
// of the kind «exit», then the call goes on unchanged. Not while TikTok is in the background (nobody saw a crash then).
static void (*gExit)(int), (*g_Exit)(int);
static int (*gKill)(pid_t, int), (*gRaise)(int);
static void CLDWriteExit(const char *how, long code, const char *from) {
    static volatile int written;
    const CLDRun *r = CLDRunNow();
    if (r->state == CLDRunBackground || r->end != CLDRunEndNone || gIn || !gDir[0]) return;
    if (code == 0 && r->state == CLDRunInactive && r->monoBeat - r->monoStart > 10) return;   // 24.12: exit(0) from the app switcher is a person closing it
    if (written++) return;
    int fd = CLDOpenNew("exit");
    if (fd < 0) return;
    CLDPut(fd, gHead);
    CLDPut(fd, "the run ended itself: "); CLDPut(fd, how); CLDPut(fd, "("); CLDDec(fd, code);
    CLDPut(fd, ")"); CLDPut(fd, from); CLDPut(fd, "\n");
    CLDWriteRun(fd);
    uintptr_t pcs[64], w[2], fp = (uintptr_t)__builtin_frame_address(0);
    int n = 0;
    while (n < 64 && CLDReadWords(fp, w) && (w[1] & kStrip)) {
        pcs[n++] = w[1] & kStrip;
        if ((w[0] & kStrip) <= fp) break;
        fp = w[0] & kStrip;
    }
    CLDWriteStack(fd, pcs, n);
    CLDWriteTail(fd);
    close(fd);
}
static BOOL CLDEndsRun(pid_t pid, int sig) {
    return (pid == getpid() || pid == 0) && (sig == SIGKILL || sig == SIGTERM || sig == SIGQUIT);
}
static void CLDExitHook(int code) { CLDWriteExit("exit", code, " from TikTok's code"); if (gExit) gExit(code); exit(code); }
static void CLD_ExitHook(int code) { CLDWriteExit("_exit", code, " from TikTok's code"); if (g_Exit) g_Exit(code); _exit(code); }
static int CLDKillHook(pid_t pid, int sig) { if (CLDEndsRun(pid, sig)) CLDWriteExit("kill", sig, " from TikTok's code"); return gKill ? gKill(pid, sig) : kill(pid, sig); }
static int CLDRaiseHook(int sig) { if (CLDEndsRun(getpid(), sig)) CLDWriteExit("raise", sig, " from TikTok's code"); return gRaise ? gRaise(sig) : raise(sig); }
// exit() from a system library, or from anywhere the four above do not see, with TikTok on the screen
static void CLDAtExit(void) {
    if (CLDRunNow()->state == CLDRunActive) CLDWriteExit("exit", 0, ", the app was on the screen");
    CLDRunEnds(CLDRunEndClosed);
}
// TikTok's own repair screen (IESSafemodeViewController): it comes after several crashes at the start, clears the caches and
// closes the app itself. That is no crash (server report 7503B405, 23.12: the exit came right after 2.1.184's crashes).
static void CLDWatchRepair(void) {
    Class c = objc_getClass("IESSafemodeViewController");
    SEL s = sel_registerName("exitApp");
    Method m = c ? class_getInstanceMethod(c, s) : NULL;
    if (!m) return;
    void (*was)(id, SEL) = (void (*)(id, SEL))method_getImplementation(m);
    method_setImplementation(m, imp_implementationWithBlock(^(id me) {
        CLDLog(@"crash: TikTok's repair screen closes the app (not a crash)");
        CLDRunEnds(CLDRunEndRelaunch);
        was(me, s);
    }));
}
static void CLDWatchExits(void) {
    atexit(CLDAtExit);
    CLDWatchRepair();
    CLDRebinding rb[] = {
        { "exit",  (void *)CLDExitHook,  (void **)&gExit },
        { "_exit", (void *)CLD_ExitHook, (void **)&g_Exit },
        { "kill",  (void *)CLDKillHook,  (void **)&gKill },
        { "raise", (void *)CLDRaiseHook, (void **)&gRaise },
    };
    int n = CLDRebindSymbols(rb, sizeof rb / sizeof rb[0], NSBundle.mainBundle.bundlePath.fileSystemRepresentation, "SkyTok.dylib");
    CLDLog(@"crash: watching TikTok's own exits (%d places)", n);
}

#pragma mark - the run's journal

static BOOL gSafe;
static BOOL gJournal;
static void CLDRunBegin(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        if ([NSBundle.mainBundle.bundlePath hasSuffix:@".appex"]) return;   // an extension's life is not TikTok's
        NSString *dir = CLDCrashDir();
        [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
        NSString *app = NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"];
        const char *warm = getenv("ActivePrewarm");
        CLDRunOpen(dir.fileSystemRepresentation, CLD_BUILD, app.UTF8String, warm && warm[0] == '1');
        gSafe = CLDRunNow()->safe != 0;
        gJournal = YES;
    });
}
// Two starts in a row ended in a crash: this one goes without the mod's functions, so that TikTok opens, the report leaves the
// phone and the person sees what happened (CLDCrashPrompt.m). The next start is an ordinary one again.
BOOL CLDSafeStart(void) {
    CLDRunBegin();
    return gSafe;
}

static void CLDWatchState(void) {
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    [nc addObserverForName:UIApplicationDidFinishLaunchingNotification object:nil queue:nil usingBlock:^(__unused NSNotification *n) {
        if (CLDRunNow()->state == CLDRunLoading)
            CLDRunState(UIApplication.sharedApplication.applicationState == UIApplicationStateBackground ? CLDRunBackground : CLDRunLaunching);
    }];
    NSDictionary<NSString *, NSNumber *> *map = @{
        UIApplicationDidBecomeActiveNotification: @(CLDRunActive), UIApplicationWillResignActiveNotification: @(CLDRunInactive),
        UIApplicationDidEnterBackgroundNotification: @(CLDRunBackground), UIApplicationWillEnterForegroundNotification: @(CLDRunInactive),
    };
    [map enumerateKeysAndObjectsUsingBlock:^(NSString *name, NSNumber *state, __unused BOOL *stop) {
        int s = state.intValue;
        [nc addObserverForName:name object:nil queue:nil usingBlock:^(__unused NSNotification *n) { CLDRunState(s); }];
    }];
    [nc addObserverForName:UIApplicationWillTerminateNotification object:nil queue:nil usingBlock:^(__unused NSNotification *n) { CLDRunEnds(CLDRunEndClosed); }];
    [nc addObserverForName:UIApplicationDidReceiveMemoryWarningNotification object:nil queue:nil usingBlock:^(__unused NSNotification *n) { CLDRunWarning(); }];
}

// Once a second, off the main thread: the journal's beat, the table of images, and a fault the app lived through.
static volatile double gAsked, gAnswered;
static void CLDTick(void) {
    static double last;
    static int n;
    double now = CACurrentMediaTime();
    if (last > 0 && now - last > 4 && gAsked > gAnswered) gAsked = now;   // iOS had put the app to sleep: that is not silence
    last = now;
    double silent = gAsked > gAnswered ? now - gAsked : 0;
    if (silent == 0) {
        gAsked = now;
        dispatch_async(dispatch_get_main_queue(), ^{ gAnswered = CACurrentMediaTime(); });
    }
    task_vm_info_data_t vm;
    mach_msg_type_number_t c = TASK_VM_INFO_COUNT;
    int mb = task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&vm, &c) == KERN_SUCCESS ? (int)(vm.phys_footprint >> 20) : 0;
    CLDRunBeat(silent, mb, (int)(os_proc_available_memory() >> 20), (int)NSProcessInfo.processInfo.thermalState);
    if (n++ % 5 == 0 && silent == 0) CLDImagesRead();   // the main thread answers, so the loader is free
    static int toldEased;
    if (gEased != toldEased) { toldEased = gEased; CLDLog(@"crash: %d write(s) of TikTok's rebinder met a page the loader had just closed, let through", toldEased); }

    // A signal the app lived through (its runtime handled it) is no crash: its file goes, our handlers come back. 8 s after the
    // handler returned, or 40 s after it was called and the app still runs (a handler that recovered without returning, a
    // reporter that called the exception handler by hand). A silent main thread is no life: the crash stands.
    if (!gIn || gWriting || silent > 2) return;
    long ago = (long)(time(NULL) - gWhen);
    if (!(gReturned && ago >= 8) && ago < 40) return;
    if (gFile[0]) unlink(gFile);
    gFile[0] = 0;
    CLDRunCaught("");
    CLDLog(@"crash: a signal was handled by TikTok itself, the app lives on (not a crash)");
    gByMach = 0;
    gReturned = 0;
    gExcDepth = 0;
    gIn = 0;
    CLDInstallSignals();
    CLDInstallMach();
}

// What a run that left nothing can still tell: written here, at the next start, as a crash file like the others.
static NSString *CLDTextOf(NSString *path) {
    NSData *d = [NSData dataWithContentsOfFile:path];
    return d.length ? ([[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] ?: [[NSString alloc] initWithData:d encoding:NSISOLatin1StringEncoding]) : nil;
}
static void CLDWriteUntold(void) {
    CLDDeath how = CLDRunDeath();
    const CLDRun *b = CLDRunBefore();
    if (!b || how == CLDDeathNone || how == CLDDeathCaught) return;
    NSString *what = how == CLDDeathFrozen ? [NSString stringWithFormat:@"closed while frozen: the main thread was silent for %.0f s", b->silent]
                   : how == CLDDeathMemory ? @"closed by the system, out of memory" : @"closed on the screen with no trace (the system ended it)";
    NSMutableString *s = [NSMutableString stringWithUTF8String:gHead];
    [s appendFormat:@"%@\nrun: %s, up %.0f s, screen %s, memory %d MB, left %d MB, warnings %d, heat %d, last beat %.0f\n", what, CLDStateName(b->state),
                    b->monoBeat - b->monoStart, b->screen[0] ? b->screen : "-", b->mb, b->freeMB, b->warnings, b->heat, b->wallBeat];
    NSString *dir = CLDCrashDir();
    if (how == CLDDeathFrozen)   // the watchdog's stacks of that very freeze (CLDAutoReport.m) belong here, not in a report of their own
        for (NSString *n in [NSFileManager.defaultManager contentsOfDirectoryAtPath:dir error:nil]) {
            if (![n hasPrefix:@"hang-"] || [n substringFromIndex:5].doubleValue < b->wallStart) continue;
            NSString *t = CLDTextOf([dir stringByAppendingPathComponent:n]);
            if (t.length) [s appendFormat:@"---- %@ ----\n%@\n", n, t.length > 14000 ? [t substringToIndex:14000] : t];
            [NSFileManager.defaultManager removeItemAtPath:[dir stringByAppendingPathComponent:n] error:nil];
        }
    NSString *trail = CLDTextOf([dir stringByAppendingPathComponent:@"trail.txt"]);
    if (trail.length) [s appendFormat:@"---- its last seconds ----\n%@\n", trail.length > 12000 ? [trail substringFromIndex:trail.length - 12000] : trail];
    NSString *file = [dir stringByAppendingPathComponent:[NSString stringWithFormat:@"crash-%.0f-%@.txt", b->wallBeat,
                                                          how == CLDDeathFrozen ? @"frozen" : how == CLDDeathMemory ? @"memory" : @"killed"]];
    [s writeToFile:file atomically:YES encoding:NSUTF8StringEncoding error:nil];
}

__attribute__((constructor)) static void CLDCrashCatchInit(void) {
    if (CLDModDisabled() && !CLDSafeOnly()) return;
    CLDRunBegin();
    if (!gJournal) return;
    @autoreleasepool {
        NSString *dir = CLDCrashDir();
        if (!dir) return;
        strlcpy(gDir, dir.fileSystemRepresentation, sizeof gDir);
        char model[64] = "?"; size_t len = sizeof model;
        sysctlbyname("hw.machine", model, &len, NULL, 0);
        NSDictionary *info = NSBundle.mainBundle.infoDictionary;
        NSString *head = [NSString stringWithFormat:@"SkyTok %@ (%d) · TikTok %@ · iOS %@ · %s\n", CLDVersionString(), CLD_BUILD,
                          info[@"CFBundleShortVersionString"] ?: @"?", NSProcessInfo.processInfo.operatingSystemVersionString, model];
        strlcpy(gHead, head.UTF8String ?: "SkyTok\n", sizeof gHead);
        CLDWriteUntold();
        NSArray *files = CLDCrashFiles();
        for (NSUInteger i = 8; i < files.count; i++) [NSFileManager.defaultManager removeItemAtPath:files[i] error:nil];
        if (CLDRunDeath() != CLDDeathNone) {
            NSArray *lines = [CLDTextOf(files.firstObject) componentsSeparatedByString:@"\n"];
            CLDLog(@"crash: the last run ended in a crash (%@): %@", [files.firstObject lastPathComponent], lines.count > 1 ? lines[1] : @"?");
        }
        if (gSafe) CLDLog(@"crash: %d starts in a row ended in a crash, this one goes without the mod's functions", CLDRunNow()->startDeaths);
    }
    gCppType = (void *(*)(void))dlsym(RTLD_DEFAULT, "__cxa_current_exception_type");
    CLDImagesRead();
    if (semaphore_create(mach_task_self(), &gNamesGo, SYNC_POLICY_FIFO, 0) != KERN_SUCCESS ||
        semaphore_create(mach_task_self(), &gNamesDone, SYNC_POLICY_FIFO, 0) != KERN_SUCCESS || !CLDStartThread(CLDNamesThread)) gNamesGo = gNamesDone = 0;
    CLDAltStack();
    CLDInstallSignals();
    CLDInstallException();
    BOOL mach = CLDInstallMach();
    CLDWatchExits();
    CLDWatchState();
    static dispatch_source_t timer;
    timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_queue_create("skytok.run", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_UTILITY, 0)));
    dispatch_source_set_timer(timer, dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), NSEC_PER_SEC, NSEC_PER_SEC / 5);
    dispatch_source_set_event_handler(timer, ^{ CLDTick(); });
    dispatch_resume(timer);
    // TikTok's own reporter sets its handlers up after launch; ours go on top of them then (and pass crashes on).
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (gIn) return;
        CLDInstallSignals();
        CLDInstallException();
        BOOL again = CLDInstallMach();
        CLDLog(@"crash: catcher ready (faults on a thread of our own: %@)", mach && again ? @"yes" : @"no, signals only");
    });
}
