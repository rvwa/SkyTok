// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// 2.1.130 (owner, Saved 320289/320291: «сделай такое же сообщение при краше» — a card in the middle of the screen with a
// picture on top, «Упс…», a line on what goes in the report and two buttons): after a run that crashed, the next launch
// asks whether to send that crash to the developer. The picture is our own — a big emoji on the accent's tonal square.
// 2.1.186 (owner 23.12: «вызывало тот самый экран с предложением отправить их, если автоотправка не сработала»): the card also
// comes when a report that was to go by itself did not, and it stays until it can say what became of the report: sending,
// sent, or not sent and why, with another try and the report as a file. In Material 3 it is the package's dialog
// (guidelines/components/dialogs.md: corner 28, fields 24, 16 between the words, 24 to the actions, 8 between them).
#import "CLDCrashPrompt.h"
#import <objc/runtime.h>
#import "CLDTheme.h"
#import "CLDHostTheme.h"
#import "CLDM3Foot.h"
#import "CLDM3Motion.h"
#import "CLDPlayMorph.h"
#import "CLDLoc.h"
#import "CLDLogger.h"

@interface CLDCrashPromptWindow : UIWindow
@end
@implementation CLDCrashPromptWindow
@end

static UIWindow *gCrashWin;

@interface CLDCrashCard : UIView
@property (nonatomic) CLDCrashCardKind kind;
@property (nonatomic, copy) void (^send)(void (^answer)(NSInteger code));
@property (nonatomic, copy) void (^closed)(BOOL agreed);
@property (nonatomic, copy) NSURL *(^file)(void);
- (void)build;
- (void)appear;
@end

@implementation CLDCrashCard {
    BOOL _md, _agreed, _leaving;
    UIView *_dim, *_card, *_wait;
    UILabel *_title, *_body;
    UIButton *_main, *_share, *_other;
}

static UIButton *CLDCrashButton(id target, SEL tap, BOOL filled, BOOL md) {
    CLDTheme *t = CLDTheme.shared;
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.titleLabel.font = [t bodyFontOfSize:17 weight:UIFontWeightSemibold];
    b.titleLabel.adjustsFontSizeToFitWidth = YES;
    b.titleLabel.minimumScaleFactor = 0.7;
    b.layer.cornerRadius = 26;
    b.layer.cornerCurve = kCACornerCurveContinuous;
    [b.heightAnchor constraintGreaterThanOrEqualToConstant:52].active = YES;
    if (md) CLDM3DressButton(b, filled);
    else {
        UIColor *ink = t.textPrimary ?: UIColor.whiteColor;
        b.backgroundColor = filled ? [ink colorWithAlphaComponent:0.86] : [t veil:0.10];
        [b setTitleColor:filled ? (t.surface ?: UIColor.blackColor) : ink forState:UIControlStateNormal];
    }
    [b addTarget:target action:tap forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (void)build {
    CLDTheme *t = CLDTheme.shared;
    _md = t.design == CLDDesignMaterial;
    self.accessibilityViewIsModal = YES;
    _dim = [[UIView alloc] initWithFrame:self.bounds];
    _dim.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _dim.backgroundColor = [UIColor colorWithWhite:0 alpha:0.55];
    [self addSubview:_dim];
    _card = [UIView new];
    _card.layer.cornerRadius = _md ? 28 : 32;
    _card.layer.cornerCurve = kCACornerCurveContinuous;
    _card.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:_card];

    UIView *pic = [UIView new];
    pic.layer.cornerRadius = 22;
    pic.layer.cornerCurve = kCACornerCurveContinuous;
    pic.clipsToBounds = YES;
    pic.isAccessibilityElement = NO;
    UILabel *face = [UILabel new];
    face.text = @"\U0001F635‍\U0001F4AB";   // face with spiral eyes
    face.font = [UIFont systemFontOfSize:108];
    face.textAlignment = NSTextAlignmentCenter;
    face.adjustsFontSizeToFitWidth = YES;
    face.accessibilityElementsHidden = YES;
    face.translatesAutoresizingMaskIntoConstraints = NO;
    [pic addSubview:face];

    _title = [UILabel new];
    _title.font = [t displayFontOfSize:26 weight:UIFontWeightBold];
    _title.accessibilityTraits = UIAccessibilityTraitHeader;
    _body = [UILabel new];
    _body.font = [t bodyFontOfSize:16 weight:UIFontWeightMedium];
    if (_md) {
        CLDM3HeadWords(_title, _body);
        CLDWear(_card, CLDRoleSheet, -1);
        CLDWear(pic, CLDRolePrimaryContainer, -1);
    } else {
        _title.textColor = t.textPrimary;
        _body.textColor = t.textMuted;
        _card.backgroundColor = t.surface ?: [UIColor colorWithWhite:0.12 alpha:1];
        pic.backgroundColor = [t.accentBright ?: UIColor.systemBlueColor colorWithAlphaComponent:0.22];
    }
    _title.textAlignment = _body.textAlignment = NSTextAlignmentCenter;
    _title.numberOfLines = _body.numberOfLines = 0;

    _main = CLDCrashButton(self, @selector(mainTapped), YES, _md);
    _share = CLDCrashButton(self, @selector(shareTapped), NO, _md);
    _other = CLDCrashButton(self, @selector(otherTapped), NO, _md);
    [_share setTitle:CLDL(@"Поделиться файлом") forState:UIControlStateNormal];
    if (_md) {
        CLDShapeSpinner *sp = [CLDShapeSpinner new];
        sp.color = [_main titleColorForState:UIControlStateNormal];
        _wait = sp;
    } else {
        UIActivityIndicatorView *sp = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
        sp.color = [_main titleColorForState:UIControlStateNormal];
        [sp startAnimating];
        _wait = sp;
    }
    _wait.userInteractionEnabled = NO;
    _wait.hidden = YES;
    _wait.translatesAutoresizingMaskIntoConstraints = NO;
    [_main addSubview:_wait];

    // The words scroll when large letters or a small screen leave them no room; the buttons stay where they are.
    UIStackView *words = [[UIStackView alloc] initWithArrangedSubviews:@[_title, _body]];
    words.axis = UILayoutConstraintAxisVertical;
    words.spacing = _md ? 16 : 12;
    words.translatesAutoresizingMaskIntoConstraints = NO;
    UIScrollView *room = [UIScrollView new];
    room.alwaysBounceVertical = NO;
    [room addSubview:words];
    UIStackView *acts = [[UIStackView alloc] initWithArrangedSubviews:@[_main, _share, _other]];
    acts.axis = UILayoutConstraintAxisVertical;
    acts.spacing = _md ? 8 : 12;
    UIStackView *col = [[UIStackView alloc] initWithArrangedSubviews:@[pic, room, acts]];
    col.axis = UILayoutConstraintAxisVertical;
    [col setCustomSpacing:_md ? 16 : 18 afterView:pic];
    [col setCustomSpacing:_md ? 24 : 22 afterView:room];
    col.translatesAutoresizingMaskIntoConstraints = NO;
    [_card addSubview:col];

    CGFloat pad = _md ? 24 : 20;
    UILayoutGuide *g = self.safeAreaLayoutGuide;
    NSLayoutConstraint *wide = [_card.widthAnchor constraintEqualToAnchor:g.widthAnchor constant:-48];
    wide.priority = 999;
    NSLayoutConstraint *tall = [pic.heightAnchor constraintEqualToAnchor:pic.widthAnchor multiplier:0.62];
    tall.priority = 600;                       // the picture gives way first
    NSLayoutConstraint *whole = [room.heightAnchor constraintEqualToAnchor:words.heightAnchor];
    whole.priority = 700;                      // then the words begin to scroll
    [NSLayoutConstraint activateConstraints:@[
        [_card.centerXAnchor constraintEqualToAnchor:g.centerXAnchor], [_card.centerYAnchor constraintEqualToAnchor:g.centerYAnchor],
        wide, [_card.widthAnchor constraintLessThanOrEqualToConstant:_md ? 560 : 480],
        [_card.heightAnchor constraintLessThanOrEqualToAnchor:g.heightAnchor constant:-24],
        [col.topAnchor constraintEqualToAnchor:_card.topAnchor constant:pad], [col.bottomAnchor constraintEqualToAnchor:_card.bottomAnchor constant:-pad],
        [col.leadingAnchor constraintEqualToAnchor:_card.leadingAnchor constant:pad], [col.trailingAnchor constraintEqualToAnchor:_card.trailingAnchor constant:-pad],
        [words.topAnchor constraintEqualToAnchor:room.contentLayoutGuide.topAnchor], [words.bottomAnchor constraintEqualToAnchor:room.contentLayoutGuide.bottomAnchor],
        [words.leadingAnchor constraintEqualToAnchor:room.contentLayoutGuide.leadingAnchor], [words.trailingAnchor constraintEqualToAnchor:room.contentLayoutGuide.trailingAnchor],
        [words.widthAnchor constraintEqualToAnchor:room.frameLayoutGuide.widthAnchor], whole,
        tall, [pic.heightAnchor constraintGreaterThanOrEqualToConstant:72],
        [face.centerXAnchor constraintEqualToAnchor:pic.centerXAnchor], [face.centerYAnchor constraintEqualToAnchor:pic.centerYAnchor],
        [face.heightAnchor constraintLessThanOrEqualToAnchor:pic.heightAnchor], [face.widthAnchor constraintLessThanOrEqualToAnchor:pic.widthAnchor],
        [_wait.leadingAnchor constraintEqualToAnchor:_main.leadingAnchor constant:18], [_wait.centerYAnchor constraintEqualToAnchor:_main.centerYAnchor],
        [_wait.widthAnchor constraintEqualToConstant:24], [_wait.heightAnchor constraintEqualToConstant:24],
    ]];
    [self say];
}

// The words and the buttons of the state the card is in.
- (void)say {
    BOOL safe = self.kind >= CLDCrashCardSafe, only = !self.send;   // only: nothing to send, the button closes
    NSString *body;
    if (safe) {
        body = CLDL(@"Мод закрылся при запуске два раза подряд, поэтому сейчас TikTok открыт без него. В следующий раз он откроется с модом. Проверьте, нет ли обновления в SkyStore.");
        if (self.kind != CLDCrashCardSafeBare)
            body = [NSString stringWithFormat:@"%@\n\n%@", body, self.kind == CLDCrashCardSafeSent ? CLDL(@"Отчёт об ошибке отправлен.") : CLDL(@"Отчёт об ошибке ещё не отправлен.")];
    } else if (self.kind == CLDCrashCardOffline) {
        body = CLDL(@"SkyTok закрылся из-за ошибки, а отчёт о ней не ушёл сам: нет связи с сервером. Отправить его ещё раз?");
    } else if (self.kind == CLDCrashCardRefused) {
        body = CLDL(@"SkyTok закрылся из-за ошибки, а сервер не принял отчёт о ней. Отправить его ещё раз?");
    } else {
        body = CLDL(@"SkyTok закрылся из-за ошибки. Отправить отчёт об этом разработчику? В нём нет ваших сообщений, имён и номеров, только сведения об ошибке и об устройстве.");
    }
    [self title:safe ? CLDL(@"SkyTok не запустился") : CLDL(@"Упс…") body:body
           main:only ? CLDL(@"Понятно") : CLDL(@"Отправить отчёт") share:NO other:only ? nil : CLDL(@"Не сейчас")];
}
- (void)title:(NSString *)title body:(NSString *)body main:(NSString *)main share:(BOOL)share other:(NSString *)other {
    _title.text = title;
    _body.text = body;
    [UIView performWithoutAnimation:^{
        [self->_main setTitle:main forState:UIControlStateNormal];
        [self->_other setTitle:other forState:UIControlStateNormal];
        [self->_main layoutIfNeeded];
        [self->_other layoutIfNeeded];
    }];
    _share.hidden = !share;
    _other.hidden = !other;
}
- (void)busy:(BOOL)on {
    _wait.hidden = !on;
    _main.userInteractionEnabled = !on;
    _share.enabled = _other.enabled = !on;
    _share.alpha = _other.alpha = on ? 0.38 : 1;
    if (on) _main.accessibilityTraits |= UIAccessibilityTraitNotEnabled; else _main.accessibilityTraits &= ~UIAccessibilityTraitNotEnabled;
}

- (void)mainTapped {
    if (_leaving) return;
    if (!self.send) { [self leave]; return; }   // sent already: the button only closes
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    _agreed = YES;
    [_main setTitle:CLDL(@"Отправляю…") forState:UIControlStateNormal];
    [self busy:YES];
    __weak CLDCrashCard *ws = self;
    self.send(^(NSInteger code) { [ws answered:code]; });
}
- (void)answered:(NSInteger)code {
    if (_leaving) return;
    [self busy:NO];
    BOOL ok = code >= 200 && code < 300;
    [[UINotificationFeedbackGenerator new] notificationOccurred:ok ? UINotificationFeedbackTypeSuccess : UINotificationFeedbackTypeError];
    CLDLog(@"crash card: %@ (%ld)", ok ? @"sent" : @"not sent", (long)code);
    if (ok) {
        self.send = nil;
        self.closed = nil;
        if (self.kind == CLDCrashCardSafe) { self.kind = CLDCrashCardSafeSent; [self say]; }
        else [self title:_title.text body:CLDL(@"Отчёт отправлен. Спасибо!") main:CLDL(@"Готово") share:NO other:nil];
    } else {
        [self title:_title.text
               body:code ? CLDL(@"Сервер не принял отчёт. Он сохранён и уйдёт при следующем запуске, а сейчас его можно передать файлом.")
                         : CLDL(@"Отчёт не отправился: нет связи с сервером. Он сохранён и уйдёт при следующем запуске, а сейчас его можно передать файлом.")
               main:CLDL(@"Повторить") share:self.file != nil other:CLDL(@"Закрыть")];
    }
    if (UIAccessibilityIsReduceMotionEnabled()) [self layoutIfNeeded];
    else [UIView animateWithDuration:0.25 delay:0 options:UIViewAnimationOptionCurveEaseInOut animations:^{ [self layoutIfNeeded]; } completion:nil];
    UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification, _body);
}
- (void)shareTapped {
    NSURL *url = self.file ? self.file() : nil;
    if (!url) return;
    UIActivityViewController *vc = [[UIActivityViewController alloc] initWithActivityItems:@[url] applicationActivities:nil];
    vc.popoverPresentationController.sourceView = _share;
    vc.popoverPresentationController.sourceRect = _share.bounds;
    [self.window.rootViewController presentViewController:vc animated:YES completion:nil];
}
- (void)otherTapped { [self leave]; }

- (void)appear {
    [self layoutIfNeeded];
    if (_md) {
        CLDHostThemeKeep(self);
        CLDM3DialogIn(_dim, _card);
    } else {
        BOOL calm = UIAccessibilityIsReduceMotionEnabled();
        _dim.alpha = _card.alpha = 0;
        if (!calm) _card.transform = CGAffineTransformMakeScale(0.9, 0.9);
        [UIView animateWithDuration:calm ? 0.2 : 0.5 delay:0 usingSpringWithDamping:calm ? 1 : 0.78 initialSpringVelocity:0.4 options:UIViewAnimationOptionAllowUserInteraction animations:^{
            self->_dim.alpha = self->_card.alpha = 1;
            self->_card.transform = CGAffineTransformIdentity;
        } completion:nil];
    }
    UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, _title);
}
- (void)leave {
    if (_leaving) return;
    _leaving = YES;
    self.userInteractionEnabled = NO;
    if (self.closed) self.closed(_agreed);
    void (^gone)(void) = ^{ gCrashWin.hidden = YES; gCrashWin = nil; };
    if (_md) { CLDM3DialogOut(_dim, _card, gone); return; }
    [UIView animateWithDuration:0.22 delay:0 options:UIViewAnimationOptionCurveEaseIn animations:^{
        self->_dim.alpha = self->_card.alpha = 0;
        if (!UIAccessibilityIsReduceMotionEnabled()) self->_card.transform = CGAffineTransformMakeScale(0.92, 0.92);
    } completion:^(__unused BOOL f) { gone(); }];
}
@end

static void CLDShowCrashCardTry(CLDCrashCard *card, int left) {
    if (gCrashWin) return;
    UIWindowScene *scene = nil;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes)
        if ([s isKindOfClass:UIWindowScene.class] && s.activationState == UISceneActivationStateForegroundActive) { scene = (UIWindowScene *)s; break; }
    // 15.12 (owner, Saved 324994: «само это окно не всегда появляется»): with TikTok not on screen yet (a slow launch, the
    // lock screen) the card waits for the screen. 2.1.186: as long as the run lasts; the report is on the phone until then.
    if (!scene) {
        if (left > 0) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ CLDShowCrashCardTry(card, left - 1); });
        else {
            __block id token = [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue
                                                                           usingBlock:^(__unused NSNotification *n) {
                [NSNotificationCenter.defaultCenter removeObserver:token];
                CLDShowCrashCardTry(card, 5);
            }];
        }
        return;
    }
    UIWindow *w = [[CLDCrashPromptWindow alloc] initWithWindowScene:scene];
    w.windowLevel = UIWindowLevelAlert + 5;
    w.backgroundColor = UIColor.clearColor;
    UIViewController *vc = [UIViewController new];
    vc.view.backgroundColor = UIColor.clearColor;
    w.rootViewController = vc;
    card.frame = vc.view.bounds;
    card.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [vc.view addSubview:card];
    [card build];
    gCrashWin = w;
    [w makeKeyAndVisible];
    [card appear];
    CLDLog(@"crash card: shown (%ld)", (long)card.kind);
}
void CLDShowCrashCard(CLDCrashCardKind kind, void (^send)(void (^)(NSInteger)), void (^closed)(BOOL), NSURL *(^file)(void)) {
    CLDCrashCard *card = [CLDCrashCard new];
    card.kind = kind;
    card.send = send;
    card.closed = closed;
    card.file = file;
    CLDShowCrashCardTry(card, 30);
}
