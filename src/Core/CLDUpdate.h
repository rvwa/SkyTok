// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// New-version notice: the Skytok releases feed (what Skytok Patcher installs from) is read
// at launch and every 6 h; a newer version shows once as a sheet and stays as a row at the
// top of the mod menu until it is installed.
#import <Foundation/Foundation.h>

void CLDUpdateStart(void);
// The newer version on the feed ("0.8.0"), or nil when this build is current / unknown.
NSString *CLDUpdateAvailable(void);
