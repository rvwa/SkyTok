// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// CLDRegionHook — region spoof: chosen country in the common params of feed/search
// requests + geo display gates (see CLDRegionHook.x). Not SIM-based since 0.19.
#import <Foundation/Foundation.h>

void CLDRegionInit(void);        // call once at load, after defaults are registered
void CLDRegionRefresh(void);     // re-read the settings cache
int  CLDRegionCount(void);       // number of countries in the picker
NSString *CLDRegionNameAt(int i);// display name for picker index
NSString *CLDRegionRealAwemeRegion(id aweme);   // AWEAwemeModel.region before the spoof
