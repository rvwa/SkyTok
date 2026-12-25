// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDFast.h"
#import "CLDSafeKV.h"
#import <os/lock.h>
// 24.12 (2.4.1 fell at every launch): the Makefile gives CLDFast.h to every file before its first line, this one too, so a
// #define up here came too late: NSStringFromClass below was already CLDClassName, and the function called itself without end.
#undef NSStringFromClass

NSString *CLDClassName(Class c) {
    if (!c) return nil;
    static os_unfair_lock lock = OS_UNFAIR_LOCK_INIT;
    static CFMutableDictionaryRef names;
    os_unfair_lock_lock(&lock);
    if (!names) names = CFDictionaryCreateMutable(NULL, 0, NULL, &kCFTypeDictionaryValueCallBacks);
    NSString *n = (__bridge NSString *)CFDictionaryGetValue(names, (__bridge const void *)c);
    os_unfair_lock_unlock(&lock);
    if (n) return n;
    n = NSStringFromClass(c);
    if (!n) return nil;
    os_unfair_lock_lock(&lock);
    CFDictionarySetValue(names, (__bridge const void *)c, (__bridge const void *)n);
    os_unfair_lock_unlock(&lock);
    return n;
}

// A literal (or a tagged pointer) is told by its address alone; any other string could be freed and its address taken by another.
static BOOL CLDFixedString(NSString *s) {
    if ((intptr_t)(__bridge void *)s < 0) return YES;
    static Class literal;
    if (!literal) literal = object_getClass(@"cld");
    return object_getClass(s) == literal;
}
static inline NSUInteger CLDSlotOf(const void *a, const void *b, int bits) {
    uint64_t h = ((uint64_t)a >> 4) * 0x9E3779B97F4A7C15ull ^ ((uint64_t)b >> 3) * 0xC2B2AE3D27D4EB4Full;
    return (NSUInteger)((h ^ (h >> 29)) * 0x9E3779B97F4A7C15ull >> (64 - bits));
}

BOOL CLDClassHas(Class c, NSString *part) {
    if (!c || !part.length) return NO;
    if (!CLDFixedString(part)) return [CLDClassName(c) containsString:part];
    static os_unfair_lock lock = OS_UNFAIR_LOCK_INIT;
    static struct { const void *cls, *part; BOOL has; } slots[1024];
    const void *a = (__bridge const void *)c, *b = (__bridge const void *)part;
    NSUInteger i = CLDSlotOf(a, b, 10);
    os_unfair_lock_lock(&lock);
    BOOL hit = slots[i].cls == a && slots[i].part == b, has = slots[i].has;
    os_unfair_lock_unlock(&lock);
    if (hit) return has;
    has = [CLDClassName(c) containsString:part];
    os_unfair_lock_lock(&lock);
    slots[i].cls = a; slots[i].part = b; slots[i].has = has;
    os_unfair_lock_unlock(&lock);
    return has;
}

BOOL CLDClassHasAny(Class c, NSArray<NSString *> *parts) {
    if (!c || !parts.count) return NO;
    static os_unfair_lock lock = OS_UNFAIR_LOCK_INIT;
    static struct { const void *cls, *list; BOOL has; } slots[1024];
    const void *a = (__bridge const void *)c, *b = (__bridge const void *)parts;
    NSUInteger i = CLDSlotOf(a, b, 10);
    os_unfair_lock_lock(&lock);
    BOOL hit = slots[i].cls == a && slots[i].list == b, has = slots[i].has;
    os_unfair_lock_unlock(&lock);
    if (hit) return has;
    NSString *n = CLDClassName(c);
    has = NO;
    for (NSString *p in parts) if ([n containsString:p]) { has = YES; break; }
    os_unfair_lock_lock(&lock);
    slots[i].cls = a; slots[i].list = b; slots[i].has = has;
    os_unfair_lock_unlock(&lock);
    return has;
}

NSCache *CLDCacheOf(NSUInteger most) {
    NSCache *c = [NSCache new];
    c.countLimit = most;
    return c;
}

#pragma mark - CLDSafeKV

// How a class answers a key. The search itself (the selector, the method through all superclasses, its types) was the costly part.
typedef enum : uint8_t { KVNone = 1, KVObject, KVNumber, KVIvar, KVDict } CLDKVWay;
typedef struct { const void *cls, *key; SEL sel; Ivar iv; CFAbsoluteTime till; CLDKVWay way; } CLDKVSlot;

static CLDKVSlot CLDKVLook(id o, Class cls, NSString *k) {
    CLDKVSlot s = { (__bridge const void *)cls, (__bridge const void *)k, NULL, NULL, 0, KVNone };
    if ([o isKindOfClass:NSDictionary.class]) { s.way = KVDict; return s; }
    s.sel = NSSelectorFromString(k);
    BOOL meta = class_isMetaClass(cls);
    Method m = meta ? class_getClassMethod((Class)o, s.sel) : class_getInstanceMethod(cls, s.sel);
    if (m) {
        if (method_getNumberOfArguments(m) != 2) return s;
        char t[32] = {0};
        method_getReturnType(m, t, sizeof t);
        const char *p = t;
        while (*p == 'r' || *p == 'n' || *p == 'N' || *p == 'o' || *p == 'O' || *p == 'R' || *p == 'V') p++;
        if (*p == '@' || *p == '#') s.way = KVObject;
        else if (*p && strchr("cCsSiIlLqQfdB", *p)) s.way = KVNumber;   // KVC boxes them through the getter itself
        return s;   // structs, pointers, unknown Swift types: nothing
    }
    if (meta) return s;
    // No getter: only an object-typed ivar, «_key» or «key».
    for (NSString *name in @[[@"_" stringByAppendingString:k], k]) {
        Ivar iv = class_getInstanceVariable(cls, name.UTF8String);
        if (!iv) continue;
        const char *enc = ivar_getTypeEncoding(iv);
        if (enc && enc[0] == '@') { s.iv = iv; s.way = KVIvar; }
        return s;
    }
    return s;
}

id CLDSafeKV(id o, NSString *k) {
    if (!o || !k.length) return nil;
    @try {
        Class cls = object_getClass(o);
        CLDKVSlot s;
        if (!CLDFixedString(k) || class_isMetaClass(cls)) s = CLDKVLook(o, cls, k);
        else {
            static os_unfair_lock lock = OS_UNFAIR_LOCK_INIT;
            static CLDKVSlot slots[2048];
            NSUInteger i = CLDSlotOf((__bridge const void *)cls, (__bridge const void *)k, 11);
            os_unfair_lock_lock(&lock);
            s = slots[i];
            os_unfair_lock_unlock(&lock);
            BOOL hit = s.cls == (__bridge const void *)cls && s.key == (__bridge const void *)k;
            // «no such key» is asked again now and then: a class may be given a method while the app runs
            if (!hit || (s.till > 0 && CFAbsoluteTimeGetCurrent() > s.till)) {
                s = CLDKVLook(o, cls, k);
                s.till = s.way == KVNone ? CFAbsoluteTimeGetCurrent() + 20 : 0;
                os_unfair_lock_lock(&lock);
                slots[i] = s;
                os_unfair_lock_unlock(&lock);
            }
        }
        switch (s.way) {
            case KVDict: return [(NSDictionary *)o objectForKey:k];
            case KVObject: return ((id (*)(id, SEL))objc_msgSend)(o, s.sel);
            case KVNumber: return [o valueForKey:k];
            case KVIvar: return object_getIvar(o, s.iv);
            default: return nil;
        }
    } @catch (__unused NSException *e) {}
    return nil;
}
