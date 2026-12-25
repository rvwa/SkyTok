// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// 22.12 (owner: «зависание в лс, при попытке ответить на сооб, напечатать сооб, нажать на кнопку стикеров»). All three move
// the chat's input, and the one stack ever caught of it (crash 324952: iOS closed the app after 10 s) is a layout that never
// settles: a view laid out again and again inside one turn of the run loop, because something marks it for layout from
// within its own pass. A stack shows where such a loop is, not who keeps it going. This does both:
//  • nothing is installed while the app answers. When the watchdog (CLDAutoReport.m) finds the main thread silent for a
//    second, four UIView methods get a counting version: layoutSublayersOfLayer:, setNeedsLayout, setFrame:, setBounds:;
//  • from then on every view's passes in this turn are counted, and for the views that come round again: who called
//    setNeedsLayout on them and who changed their size or their parts' size, with the callers' addresses;
//  • a view on screen laid out 60 times in one turn that already lasts 0.7 s is in an endless layout. Its further passes
//    in this turn are skipped: it stays as the last pass left it, the loop has nothing more to do and the chat answers again;
//  • 25.12 (owner: «если перейти во вкладку входящие, всё зависнет»; 5586 passes, not cut): a new chat row is laid out before it is
//    on screen. A view that is not on screen is cut too, when it was marked again from within its own pass 200 times: a row
//    that is only measured, however often, never is;
//  • 23.12 (owner: «при открытии в лс стикеров, там их не видно сначала, надо перенажать»; his report has the sticker board cut
//    this way): the last pass can leave a view half made, a grid put back to its start with no cells. A view cut is laid out
//    once more on the next turn, by itself and with its lists; if the loop comes back it is cut again and left alone for 3 s;
//  • what was counted goes with the freeze report. After a cut the counting stays on until the app is closed, so the same loop
//    is cut within the turn it starts in. With no cut the methods go back to what they were.
#import "CLDLayoutGuard.h"
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <pthread.h>
#import <stdatomic.h>
#import "CLDLogger.h"

enum { kSlots = 2048, kProbe = 16, kMarks = 32, kDepth = 10, kWatched = 8, kCutAt = 60, kCutOffAt = 200 };
static const double kCutAfter = 0.7, kCutAgainAfter = 0.12;   // the second one once a loop has been cut in this run

typedef struct { uintptr_t view; Class cls; uint32_t turn; int n, again; BOOL cut; float w, h; } CLDPassSlot;
typedef struct { Class cls; int kind, n; float w0, h0, w1, h1; uintptr_t pc[kDepth]; } CLDDirtyMark;   // kind: 0 marked, 1 frame, 2 bounds

static CLDPassSlot gSlots[kSlots];
static CLDDirtyMark gMarks[kMarks];
static uint32_t gTurn;
static double gTurnAt;
static atomic_bool gArmed;
static int gCuts, gCutPasses;
static double gCutSeconds;
static BOOL gCutNew;
static NSHashTable<UIView *> *gCutViews;         // cut in this turn, held weakly
static NSMapTable<UIView *, NSNumber *> *gMendedAt;   // when a view was last given its fresh pass
static Method gMLayout, gMMark, gMFrame, gMBounds;
static void (*gLayout)(UIView *, SEL, CALayer *);
static void (*gMark)(UIView *, SEL);
static void (*gFrame)(UIView *, SEL, CGRect);
static void (*gBounds)(UIView *, SEL, CGRect);
void (*CLDLayoutGuardOnCut)(int, double);

static CLDPassSlot *CLDSlotOf(UIView *v, BOOL make) {
    uintptr_t p = (uintptr_t)(__bridge void *)v;
    uint32_t h = (uint32_t)((p >> 4) * 2654435761u);
    CLDPassSlot *room = NULL;
    for (int i = 0; i < kProbe; i++) {
        CLDPassSlot *s = &gSlots[(h + (uint32_t)i) & (kSlots - 1)];
        if (s->view == p) {
            if (s->turn == gTurn) return s;
            room = s;
            break;
        }
        if (!room && (!s->view || s->turn != gTurn)) room = s;
        if (!s->view) break;
    }
    if (!make || !room) return NULL;
    *room = (CLDPassSlot){ .view = p, .cls = object_getClass(v), .turn = gTurn };
    return room;
}
static BOOL CLDComesRound(UIView *v) {
    CLDPassSlot *s = v ? CLDSlotOf(v, NO) : NULL;
    return s && s->n >= kWatched;
}
// the callers, from the frame chain of the thread itself
static __attribute__((noinline)) void CLDNoteMark(int kind, UIView *v, CGSize was, CGSize now) {
    uintptr_t pc[kDepth] = {0};
    const uintptr_t mask = 0x0000000FFFFFFFFFULL;
    uintptr_t *fp = (uintptr_t *)__builtin_frame_address(0);
    for (int i = -1; i < kDepth && fp; i++) {   // -1: our own replacement method
        uintptr_t next = fp[0] & mask, ret = fp[1] & mask;
        if (!ret) break;
        if (i >= 0) pc[i] = ret;
        if (next <= (uintptr_t)fp || (next & 7)) break;
        fp = (uintptr_t *)next;
    }
    Class c = object_getClass(v);
    for (int i = 0; i < kMarks; i++) {
        CLDDirtyMark *m = &gMarks[i];
        if (m->n && !(m->cls == c && m->kind == kind && m->pc[0] == pc[0] && m->pc[1] == pc[1] && m->pc[2] == pc[2])) continue;
        if (!m->n) { m->cls = c; m->kind = kind; memcpy(m->pc, pc, sizeof pc); }
        m->w0 = (float)was.width; m->h0 = (float)was.height; m->w1 = (float)now.width; m->h1 = (float)now.height;
        m->n++;
        return;
    }
}

static void CLDCountedLayout(UIView *self, SEL _cmd, CALayer *layer) {
    if (!atomic_load(&gArmed) || !pthread_main_np()) { gLayout(self, _cmd, layer); return; }
    CLDPassSlot *s = CLDSlotOf(self, YES);
    if (!s) { gLayout(self, _cmd, layer); return; }
    if (s->cut) return;
    s->n++;
    if (s->n >= kCutAt) {
        double on = CACurrentMediaTime() - gTurnAt;
        if (on > (gCuts ? kCutAgainAfter : kCutAfter) && (self.window || s->again >= kCutOffAt)) {
            s->cut = YES;
            gCuts++;
            gCutNew = YES;
            gCutPasses = s->n;
            gCutSeconds = on;
            [gCutViews addObject:self];
            return;
        }
    }
    uint32_t turn = s->turn;
    BOOL watched = s->n >= kWatched;
    CGSize size = self.bounds.size;
    s->w = (float)size.width; s->h = (float)size.height;
    gLayout(self, _cmd, layer);
    if (watched && turn == gTurn && [layer needsLayout]) {   // marked again from within its own pass
        CLDPassSlot *after = CLDSlotOf(self, NO);
        if (after) after->again++;
    }
}
static void CLDCountedMark(UIView *self, SEL _cmd) {
    if (atomic_load(&gArmed) && pthread_main_np() && CLDComesRound(self)) CLDNoteMark(0, self, CGSizeZero, CGSizeZero);
    gMark(self, _cmd);
}
static BOOL CLDSizeMoves(UIView *v, CGSize to) {
    if (!atomic_load(&gArmed) || !pthread_main_np()) return NO;
    CGSize is = v.bounds.size;
    if (fabs(is.width - to.width) < 0.01 && fabs(is.height - to.height) < 0.01) return NO;
    return CLDComesRound(v) || CLDComesRound(v.superview);
}
static void CLDCountedFrame(UIView *self, SEL _cmd, CGRect r) {
    if (CLDSizeMoves(self, r.size)) CLDNoteMark(1, self, self.bounds.size, r.size);
    gFrame(self, _cmd, r);
}
static void CLDCountedBounds(UIView *self, SEL _cmd, CGRect r) {
    if (CLDSizeMoves(self, r.size)) CLDNoteMark(2, self, self.bounds.size, r.size);
    gBounds(self, _cmd, r);
}

// One more pass for the views cut in the turn before (gMark: the plain method, nothing of it is counted as a mark).
static void CLDMendCut(void) {
    NSArray<UIView *> *cut = gCutViews.allObjects;
    [gCutViews removeAllObjects];
    double now = CACurrentMediaTime();
    for (UIView *v in cut) {
        NSNumber *was = [gMendedAt objectForKey:v];
        if (!v.window || (was && now - was.doubleValue < 3)) continue;
        [gMendedAt setObject:@(now) forKey:v];
        for (UIView *s in v.subviews) if ([s isKindOfClass:UIScrollView.class]) gMark(s, @selector(setNeedsLayout));
        gMark(v, @selector(setNeedsLayout));
    }
}

void CLDLayoutGuardPrepare(void) {
    if (gMLayout) return;
    gCutViews = [NSHashTable weakObjectsHashTable];
    gMendedAt = [NSMapTable weakToStrongObjectsMapTable];
    gMLayout = class_getInstanceMethod(UIView.class, @selector(layoutSublayersOfLayer:));
    gMMark = class_getInstanceMethod(UIView.class, @selector(setNeedsLayout));
    gMFrame = class_getInstanceMethod(UIView.class, @selector(setFrame:));
    gMBounds = class_getInstanceMethod(UIView.class, @selector(setBounds:));
    gTurnAt = CACurrentMediaTime();
    CFRunLoopObserverRef o = CFRunLoopObserverCreateWithHandler(NULL, kCFRunLoopEntry | kCFRunLoopBeforeSources | kCFRunLoopBeforeWaiting | kCFRunLoopAfterWaiting,
                                                                true, INT_MIN, ^(__unused CFRunLoopObserverRef x, __unused CFRunLoopActivity a) {
        gTurn++;
        gTurnAt = CACurrentMediaTime();
        if (!gCutNew) return;
        gCutNew = NO;
        dispatch_async(dispatch_get_main_queue(), ^{ CLDMendCut(); });
        if (CLDLayoutGuardOnCut) CLDLayoutGuardOnCut(gCutPasses, gCutSeconds);
    });
    CFRunLoopAddObserver(CFRunLoopGetMain(), o, kCFRunLoopCommonModes);
    CFRelease(o);
}
void CLDLayoutGuardArm(void) {
    if (atomic_load(&gArmed) || !gMLayout || !gMMark || !gMFrame || !gMBounds) return;
    memset(gSlots, 0, sizeof gSlots);
    memset(gMarks, 0, sizeof gMarks);
    // the methods as they are now (the mod's own hooks on them included)
    gLayout = (void (*)(UIView *, SEL, CALayer *))method_getImplementation(gMLayout);
    gMark = (void (*)(UIView *, SEL))method_getImplementation(gMMark);
    gFrame = (void (*)(UIView *, SEL, CGRect))method_getImplementation(gMFrame);
    gBounds = (void (*)(UIView *, SEL, CGRect))method_getImplementation(gMBounds);
    atomic_store(&gArmed, true);
    method_setImplementation(gMLayout, (IMP)CLDCountedLayout);
    method_setImplementation(gMMark, (IMP)CLDCountedMark);
    method_setImplementation(gMFrame, (IMP)CLDCountedFrame);
    method_setImplementation(gMBounds, (IMP)CLDCountedBounds);
}
void CLDLayoutGuardSettle(void) {
    if (!atomic_load(&gArmed) || gCuts > 0) return;   // a loop was cut: the counting stays for the next one
    // someone put a hook over ours meanwhile: it calls us, so the counting stays (a second arming would call itself for ever)
    if (method_getImplementation(gMLayout) != (IMP)CLDCountedLayout || method_getImplementation(gMMark) != (IMP)CLDCountedMark ||
        method_getImplementation(gMFrame) != (IMP)CLDCountedFrame || method_getImplementation(gMBounds) != (IMP)CLDCountedBounds) return;
    method_setImplementation(gMLayout, (IMP)gLayout);
    method_setImplementation(gMMark, (IMP)gMark);
    method_setImplementation(gMFrame, (IMP)gFrame);
    method_setImplementation(gMBounds, (IMP)gBounds);
    atomic_store(&gArmed, false);
}

static int CLDMorePasses(const void *a, const void *b) { return ((const CLDPassSlot *)b)->n - ((const CLDPassSlot *)a)->n; }
static int CLDMoreMarks(const void *a, const void *b) { return ((const CLDDirtyMark *)b)->n - ((const CLDDirtyMark *)a)->n; }
NSString *CLDLayoutGuardText(NSString *(*name)(uintptr_t)) {
    if (!atomic_load(&gArmed)) return nil;
    CLDPassSlot *s = malloc(sizeof gSlots);
    CLDDirtyMark *m = malloc(sizeof gMarks);
    if (!s || !m) { free(s); free(m); return nil; }
    memcpy(s, gSlots, sizeof gSlots);
    memcpy(m, gMarks, sizeof gMarks);
    qsort(s, kSlots, sizeof *s, CLDMorePasses);
    qsort(m, kMarks, sizeof *m, CLDMoreMarks);
    NSMutableString *o = [NSMutableString string];
    for (int i = 0; i < 16 && s[i].n >= kWatched; i++)
        [o appendFormat:@"%s: %d passes in one turn, %d times marked again by its own pass, %.1fx%.1f%s\n", class_getName(s[i].cls), s[i].n, s[i].again,
                        s[i].w, s[i].h, s[i].cut ? ", cut" : ""];
    if (o.length)
        for (int i = 0; i < 12 && m[i].n >= 3; i++) {
            if (m[i].kind) [o appendFormat:@"%d× %s of %s %.2fx%.2f → %.2fx%.2f by\n", m[i].n, m[i].kind == 1 ? "frame" : "bounds", class_getName(m[i].cls),
                                           m[i].w0, m[i].h0, m[i].w1, m[i].h1];
            else [o appendFormat:@"%d× setNeedsLayout on %s by\n", m[i].n, class_getName(m[i].cls)];
            for (int k = 0; k < kDepth && m[i].pc[k]; k++) [o appendFormat:@"   %@\n", name(m[i].pc[k])];
        }
    free(s);
    free(m);
    return o.length ? o : nil;
}
