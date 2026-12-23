// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// CLDDotFont — 21.12 (spec «Nothing style»: a dot-matrix font that writes Cyrillic): a hand-drawn 5 × 7 matrix for the
// Latin and Cyrillic capitals (Russian, with the Ukrainian, Belarusian and Kazakh letters drawn from their nearest base),
// digits and the common signs. Text is set in capitals; a letter it has no matrix for is left out of the drawing.
#import <UIKit/UIKit.h>

// The text as an image `height` points tall (7 cells), one cell between letters. square — pixels (the Nothing headings
// of the mockups); otherwise round dots (the SKYTOK mark). nil when nothing could be drawn.
UIImage *CLDDotText(NSString *text, CGFloat height, UIColor *color, BOOL square);
// Whether every letter of the text has a matrix.
BOOL CLDDotCovers(NSString *text);
