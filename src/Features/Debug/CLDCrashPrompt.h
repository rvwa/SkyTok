// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#pragma once
#import <UIKit/UIKit.h>

typedef NS_ENUM(NSInteger, CLDCrashCardKind) {
    CLDCrashCardAsk = 0,    // automatic reports are off: may this one go?
    CLDCrashCardOffline,    // it was to go by itself and could not: no connection
    CLDCrashCardRefused,    // … and the server did not take it
    CLDCrashCardSafe,       // TikTok runs without the mod after two crashes at the start; the report is still here
    CLDCrashCardSafeSent,   // … and the report has gone
    CLDCrashCardSafeBare,   // … and there is no report to speak of
};

// send: called on a tap, answers on the main queue with the server's code (0: no connection).
// closed: the card is gone without the report sent; agreed says the person did ask to send it.
// file: the report as a file, for «Поделиться файлом».
void CLDShowCrashCard(CLDCrashCardKind kind, void (^send)(void (^answer)(NSInteger code)), void (^closed)(BOOL agreed), NSURL *(^file)(void));
