// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDLoc.h"
#import "CLDSettings.h"
#include "CLDLocTable.h"   // static const char *kCLDLocRows[][4] = {{ru, en, uk, be}, …}

NSString *CLDLang(void) {
    NSString *l = [CLDSettings.shared objectForKey:@"app.language"];
    if ([l isKindOfClass:NSString.class] && ([l isEqualToString:@"ru"] || [l isEqualToString:@"uk"] || [l isEqualToString:@"be"])) return l;
    return @"en";
}

NSString *CLDL(NSString *ru) {
    if (![ru isKindOfClass:NSString.class] || !ru.length) return ru;
    NSString *lang = CLDLang();
    if ([lang isEqualToString:@"ru"]) return ru;
    static NSDictionary<NSString *, NSArray<NSString *> *> *table;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        size_t n = sizeof kCLDLocRows / sizeof kCLDLocRows[0];
        NSMutableDictionary *t = [NSMutableDictionary dictionaryWithCapacity:n];
        for (size_t i = 0; i < n; i++)
            t[@(kCLDLocRows[i][0])] = @[ @(kCLDLocRows[i][1]), @(kCLDLocRows[i][2]), @(kCLDLocRows[i][3]) ];
        table = t;
    });
    NSArray<NSString *> *row = table[ru];
    if (!row) return ru;
    NSString *out = [lang isEqualToString:@"uk"] ? row[1] : [lang isEqualToString:@"be"] ? row[2] : row[0];
    return out.length ? out : ru;
}
