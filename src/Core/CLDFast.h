// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// 24.12 (owner, Saved 337107: «оптимизируй везде мод… ускорь отклик»): what the mod asks thousands of times a second while a
// list is laid out, remembered after the first time. Given to every file by the Makefile (-include).
#pragma once
#ifdef __OBJC__
#import <Foundation/Foundation.h>
#ifdef __cplusplus
extern "C" {
#endif
// NSStringFromClass makes a new string on each call; a class keeps its name, so one string per class is enough.
NSString *CLDClassName(Class c);
// is `part` (a literal) in the class's name: one comparison per class and word
BOOL CLDClassHas(Class c, NSString *part);
// is any of `parts` in it: one comparison per class and list. The list must be a static one, it is told by its address.
BOOL CLDClassHasAny(Class c, NSArray<NSString *> *parts);
// a picture or font cache that cannot grow without end (NSCache alone has no limit until the system asks for memory)
NSCache *CLDCacheOf(NSUInteger most);
#ifdef __cplusplus
}
#endif
#define NSStringFromClass(c) CLDClassName(c)   // CLDFast.m takes it back (#undef): there the system's own is meant
#endif
