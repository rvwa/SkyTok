// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// CLDAdminViewController — the badge admin panel (0.69, owner: «переделай админ-панель, чтобы она была
// рассчитана на то, что у многих людей будут бейджи, с поиском»).
//
// One screen instead of a chain of sheets: search (handle, nickname, uid, badge name), filter chips per
// badge with counts (plus «Рекомендованные»), sorting, a list where every row shows the person's
// badges and who granted them, multi-select to grant / take a badge from many people at once, and a
// page per person with a switch for every badge. Server, token, publishing and export live in one
// section at the top. Opened from the «Админ-панель» tile (owner, or a holder of the developer badge).
#import <UIKit/UIKit.h>
#import "Components/CLDM3Table.h"

@interface CLDAdminViewController : CLDM3List
@end
