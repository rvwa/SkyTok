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

#ifdef __cplusplus
extern "C"
#endif
id CLDSafeKV(id o, NSString *k);   // CLDFast.m (24.12: how a class answers a key is looked up once)

#include <malloc/malloc.h>
// 2.1.38 (owner's crash log 27.11 10:56, 2.1.36: objc_retain of 0x3a6e0062190 on the main thread, from the avatar hooks'
// image-URL check): some image views answer -bd_imageURL with something that is not a live object. The value is taken
// without retaining it, and kept only when the getter really returns an object and the pointer is a live heap block
// (or a tagged pointer) — anything else is treated as «no URL».
static inline NSURL *CLDImageURLOf(id iv) {
    SEL sel = sel_registerName("bd_imageURL");
    if (!iv || ![iv respondsToSelector:sel]) return nil;
    Method m = class_getInstanceMethod(object_getClass(iv), sel);
    if (!m || method_getNumberOfArguments(m) != 2) return nil;
    char t[16] = {0};
    method_getReturnType(m, t, sizeof t);
    if (t[0] != '@') return nil;
    void *raw = ((void *(*)(id, SEL))objc_msgSend)(iv, sel);
    if (!raw) return nil;
    if ((intptr_t)raw >= 0 && malloc_zone_from_ptr(raw) == NULL) return nil;   // not tagged and not on the heap
    id o = (__bridge id)raw;
    return [o isKindOfClass:NSURL.class] ? (NSURL *)o : nil;
}
