// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// Whose name is written here? One answer for every place that dresses a nick (CLDWhose.m).
#pragma once
#import <UIKit/UIKit.h>

// Is `shown`, as TikTok drew it, this name? The marks TikTok adds (attachments, the account arrow, invisible characters) do not
// count; a different letter, case or digit makes it somebody else.
FOUNDATION_EXPORT BOOL CLDNameIs(NSString *shown, NSString *name);

// The uid of the account the row says it shows and whose name is `text`; nil when the row shows somebody else or cannot tell.
// `anyone`: the row had readable accounts at all.
FOUNDATION_EXPORT NSString *CLDWhoseName(UIView *label, NSString *text, BOOL *anyone);

// The same for a sentence that starts with the name («Аня понравился ваш комментарий»); `where` is the name in `text`.
FOUNDATION_EXPORT NSString *CLDWhoseSentence(UIView *label, NSString *text, NSRange *where, BOOL *anyone);
