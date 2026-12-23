// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// «Уведомления» (2.1.77; owner: «добавь выбор, какие сообщения будут приходить, например о комментариях, о подписках»).
// On iOS a push that arrives while TikTok is closed is shown by the system, not by the app, so the mod cannot sort them on
// the phone. What decides which pushes are sent at all is TikTok's own list (likes, comments, new followers, mentions,
// messages, LIVE…), kept on TikTok's server: the menu opens it. And TikTok's windows asking to turn notifications on can
// be kept away.
#import "../../UI/Components/CLDGlyph.h"
#import <UIKit/UIKit.h>
#import <UserNotifications/UserNotifications.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDSettings.h"
#import "CLDLogger.h"
#import "CLDPanel.h"
#import "CLDTheme.h"
#import "CLDLoc.h"

BOOL CLDModDisabled(void);

void CLDOpenTikTokNotificationSettings(UIViewController *host) {
    if (!host) return;
    Class c = objc_getClass("AWENotificationSettingViewController");
    UIViewController *vc = nil;
    @try {
        vc = c ? [[c alloc] init] : nil;
        SEL cfg = NSSelectorFromString(@"configWithRouterParamDict:");
        if (vc && [vc respondsToSelector:cfg]) ((void (*)(id, SEL, id))objc_msgSend)(vc, cfg, @{ @"enter_from": @"settings" });
    } @catch (NSException *e) { CLDLog(@"notifications: TikTok's settings page failed (%@)", e.reason); vc = nil; }
    if (![vc isKindOfClass:UIViewController.class]) {
        [UIApplication.sharedApplication openURL:[NSURL URLWithString:UIApplicationOpenSettingsURLString] options:@{} completionHandler:nil];
        return;
    }
    if (host.navigationController) { [host.navigationController pushViewController:vc animated:YES]; return; }
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    [host presentViewController:nav animated:YES completion:nil];
}

void CLDOpenSystemNotificationSettings(void) {
    // SkyTok's page in iOS Settings (its «Notifications» is the first row there); iOS 15.0 is the lowest we run on
    [UIApplication.sharedApplication openURL:[NSURL URLWithString:UIApplicationOpenSettingsURLString] options:@{} completionHandler:nil];
}


// 2.1.127 (owner 10.12: «сделай более красивое и удобное меню, где выбираешь, какие сообщения будут приходить»): one window
// instead of a bare link. Four tiles — likes, comments, followers, mentions — say what «Активность» shows (a filled tile
// shows it; a tap morphs the tile between a round and a square shape with a spring, Material 3 Expressive), and two rows
// lead to what SkyTok cannot decide on the phone: TikTok's own push list (kept on its server) and iOS's sound and banners.
@interface CLDNotifyTile : UIControl
@property (nonatomic, copy) NSString *key;   // the «hide» setting: a tile is on when it is NO
@end
@implementation CLDNotifyTile {
    UIImageView *_glyph;
    UILabel *_name, *_state;
}
- (instancetype)initWithKey:(NSString *)key symbol:(NSString *)sym title:(NSString *)title {
    if ((self = [super initWithFrame:CGRectZero])) {
        _key = [key copy];
        self.layer.cornerCurve = kCACornerCurveContinuous;
        _glyph = [[UIImageView alloc] initWithImage:[UIImage cld_symbol:sym size:20 weight:UIImageSymbolWeightSemibold]];
        _glyph.contentMode = UIViewContentModeCenter;
        _name = [UILabel new];
        _name.text = title;
        _name.font = [CLDTheme.shared bodyFontOfSize:15 weight:UIFontWeightSemibold];
        _name.adjustsFontSizeToFitWidth = YES;
        _name.minimumScaleFactor = 0.8;
        _state = [UILabel new];
        _state.font = [CLDTheme.shared bodyFontOfSize:12 weight:UIFontWeightRegular];
        for (UIView *v in @[_glyph, _name, _state]) { v.userInteractionEnabled = NO; [self addSubview:v]; }
        self.accessibilityLabel = title;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        [self addTarget:self action:@selector(flip) forControlEvents:UIControlEventTouchUpInside];
        [self paint:NO];
    }
    return self;
}
- (BOOL)on { return ![CLDSettings.shared boolForKey:_key]; }
- (void)paint:(BOOL)animated {
    CLDTheme *t = CLDTheme.shared;
    BOOL on = self.on;
    UIColor *bg = on ? t.menuAccent : [t.textPrimary colorWithAlphaComponent:0.07];
    CGFloat r = 0, g = 0, b = 0, al = 1;
    [t.menuAccent getRed:&r green:&g blue:&b alpha:&al];
    UIColor *onAccent = (r * 299 + g * 587 + b * 114) / 1000 > 0.59 ? [UIColor colorWithRed:0.11 green:0.17 blue:0.14 alpha:1] : UIColor.whiteColor;
    UIColor *fg = on ? onAccent : t.textPrimary;
    void (^apply)(void) = ^{
        self.backgroundColor = bg;
        self.layer.cornerRadius = on ? 28 : 14;
        self->_glyph.tintColor = fg;
        self->_name.textColor = fg;
        self->_state.textColor = [fg colorWithAlphaComponent:0.72];
    };
    _state.text = on ? CLDL(@"видно в «Активности»") : CLDL(@"скрыто");
    self.accessibilityValue = _state.text;
    if (!animated) { apply(); return; }
    [UIView animateWithDuration:0.42 delay:0 usingSpringWithDamping:0.62 initialSpringVelocity:0.6 options:UIViewAnimationOptionAllowUserInteraction
                     animations:apply completion:nil];
}
- (void)setHighlighted:(BOOL)h {
    [super setHighlighted:h];
    [UIView animateWithDuration:0.3 delay:0 usingSpringWithDamping:0.6 initialSpringVelocity:0.4 options:UIViewAnimationOptionAllowUserInteraction
                     animations:^{ self.transform = h ? CGAffineTransformMakeScale(0.94, 0.94) : CGAffineTransformIdentity; } completion:nil];
}
- (void)flip {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    [CLDSettings.shared setBool:self.on forKey:_key];   // on → hide
    [self paint:YES];
    _glyph.transform = CGAffineTransformMakeScale(0.6, 0.6);
    [UIView animateWithDuration:0.5 delay:0 usingSpringWithDamping:0.5 initialSpringVelocity:0.8 options:0
                     animations:^{ self->_glyph.transform = CGAffineTransformIdentity; } completion:nil];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize b = self.bounds.size;
    _glyph.frame = CGRectMake(16, 14, 28, 28);
    _name.frame = CGRectMake(16, b.height - 46, b.width - 28, 20);
    _state.frame = CGRectMake(16, b.height - 26, b.width - 28, 16);
}
@end

void CLDOpenNotifyMenu(UIViewController *host) {
    CLDPanel *p = [CLDPanel withTitle:CLDL(@"Уведомления")];
    [p subtitle:CLDL(@"Что видно в «Активности». Нажми на плитку, чтобы скрыть или вернуть.")];
    NSArray *spec = @[@[@"notices.hideLikes", @"heart.fill", CLDL(@"Лайки")],
                      @[@"notices.hideComments", @"text.bubble.fill", CLDL(@"Комментарии")],
                      @[@"notices.hideFollows", @"person.badge.plus", CLDL(@"Подписчики")],
                      @[@"notices.hideMentions", @"at", CLDL(@"Упоминания")]];
    UIStackView *grid = [UIStackView new];
    grid.axis = UILayoutConstraintAxisVertical;
    grid.spacing = 8;
    grid.distribution = UIStackViewDistributionFillEqually;
    for (NSUInteger r = 0; r < 2; r++) {
        UIStackView *row = [UIStackView new];
        row.spacing = 8;
        row.distribution = UIStackViewDistributionFillEqually;
        for (NSUInteger c = 0; c < 2; c++) {
            NSArray *x = spec[r * 2 + c];
            [row addArrangedSubview:[[CLDNotifyTile alloc] initWithKey:x[0] symbol:x[1] title:x[2]]];
        }
        [grid addArrangedSubview:row];
    }
    [p view:grid height:2 * 100 + 8];
    [p item:@"bell.badge" title:CLDL(@"Пуши от TikTok") detail:CLDL(@"что TikTok присылает на телефон, даже когда он закрыт") tap:^{
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ CLDOpenTikTokNotificationSettings(host); });
    }];
    [p item:@"gearshape" title:CLDL(@"Звук и баннеры") detail:CLDL(@"в настройках iOS") tap:^{ CLDOpenSystemNotificationSettings(); }];
    [p primary:CLDL(@"Готово") keepOpen:NO tap:nil];
    [p show];
}

// TikTok's «turn notifications on» windows (PushGuideDialogViewController, the chats' AWEIMTurnOnPushGuideViewController,
// the multi-account one): not shown when «Не просить включить уведомления» is on.
static BOOL CLDIsPushNag(UIViewController *vc) {
    NSString *n = NSStringFromClass(vc.class);
    if ([vc isKindOfClass:UINavigationController.class]) n = NSStringFromClass(((UINavigationController *)vc).viewControllers.firstObject.class) ?: n;
    return [n containsString:@"PushGuide"] || [n containsString:@"PushPopup"] || [n containsString:@"PushPermission"];
}

%hook UIViewController
- (void)presentViewController:(UIViewController *)vc animated:(BOOL)animated completion:(void (^)(void))completion {
    BOOL skip = NO;
    @try { skip = vc && [CLDSettings.shared boolForKey:@"notify.noPrompts"] && CLDIsPushNag(vc); } @catch (__unused NSException *e) {}
    if (skip) {
        static int said;
        if (said++ < 5) CLDLog(@"notifications: TikTok's «turn notifications on» (%@) not shown", NSStringFromClass(vc.class));
        if (completion) completion();
        return;
    }
    %orig;
}
%end

%ctor {
    if (CLDModDisabled()) return;
    %init;
}
