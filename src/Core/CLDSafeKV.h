// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// Safe property read for TikTok's objects (0.55, owner's crash log 14:46: tapping a quoted
// reply in a chat jumped into heap memory). Plain -valueForKey: falls back to reading an
// instance variable when there is no getter; on Swift classes such a variable may be a
// closure, a struct or a weak box — KVC hands its raw bytes back as an «object», and the next
// message sent to it jumps anywhere. Here only real getters are called (object or number
// result, no arguments) and only object-typed instance variables are read.
#pragma once
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <objc/message.h>

static inline id CLDSafeKV(id o, NSString *k) {
    if (!o || !k.length) return nil;
    @try {
        if ([o isKindOfClass:NSDictionary.class]) return [(NSDictionary *)o objectForKey:k];
        SEL sel = NSSelectorFromString(k);
        Class cls = object_getClass(o);
        Method m = class_isMetaClass(cls) ? class_getClassMethod((Class)o, sel) : class_getInstanceMethod(cls, sel);
        if (m) {
            if (method_getNumberOfArguments(m) != 2) return nil;
            char t[32] = {0};
            method_getReturnType(m, t, sizeof t);
            const char *p = t;
            while (*p == 'r' || *p == 'n' || *p == 'N' || *p == 'o' || *p == 'O' || *p == 'R' || *p == 'V') p++;
            if (*p == '@' || *p == '#') return ((id (*)(id, SEL))objc_msgSend)(o, sel);
            switch (*p) {   // numbers: KVC boxes them through the getter itself
                case 'c': case 'C': case 's': case 'S': case 'i': case 'I': case 'l': case 'L':
                case 'q': case 'Q': case 'f': case 'd': case 'B':
                    return [o valueForKey:k];
                default:
                    return nil;   // structs, pointers, unknown Swift types
            }
        }
        if (class_isMetaClass(cls)) return nil;
        // No getter: only an object-typed ivar, «_key» or «key».
        for (NSString *name in @[[@"_" stringByAppendingString:k], k]) {
            Ivar iv = class_getInstanceVariable(cls, name.UTF8String);
            if (!iv) continue;
            const char *enc = ivar_getTypeEncoding(iv);
            if (enc && enc[0] == '@') return object_getIvar(o, iv);
            return nil;
        }
    } @catch (__unused NSException *e) {}
    return nil;
}
