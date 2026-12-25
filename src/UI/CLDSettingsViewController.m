// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#import "CLDNeeds.h"
#import "CLDPageFlow.h"
#import "Components/CLDMenuTurn.h"
#import "Components/CLDTouch.h"
#import "Components/CLDGlyph.h"
#import "CLDFiles.h"
#import "CLDRes.h"
#import "CLDSettingsViewController.h"
#import "CLDColorPicker.h"
#import "CLDLoc.h"
#import "CLDVersion.h"
#import "CLDSettings.h"
#import "CLDLogger.h"
#import "CLDHostTheme.h"
#import "CLDTheme.h"
#import "CLDSurfaceView.h"
#import "CLDRowView.h"
#import "CLDM3Motion.h"
#import "CLDHomeParts.h"
#import "CLDM3Home.h"
#import "CLDM3Foot.h"
#import "CLDM3Clock.h"
#import "CLDM3Table.h"
#import "CLDMenuFont.h"
#import "CLDBento.h"
#import "CLDSheet.h"
#import "CLDPanel.h"
#import "CLDInfoCard.h"
#import "CLDNickGradEditor.h"
#import "CLDAdminViewController.h"
#import "CLDTileGrid.h"
#include <sys/socket.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <unistd.h>
#import "CLDRegistry.h"
#import "CLDRegionHook.h"
#import "CLDStreak.h"
#import "CLDRuntimeScanner.h"
#import "CLDUpdate.h"
#import "CLDDotFont.h"
#import "CLDShapes.h"
#import "CLDDownloader.h"
#import "CLDDownloadHUD.h"
#import "CLDKonata.h"
#import "CLDPickerHost.h"
#import "CLDBadgeView.h"
#import "CLDNameTail.h"
#import "CLDSparkChip.h"
#import "CLDSectionArt.h"
#import "CLDGlassPlate.h"
#import "CLDNickFontGrid.h"
BOOL CLDLockBioAvailable(void);
NSURL *CLDParticleOwnURL(void);
NSString *CLDLockBioName(void);
#import "CLDCatAsset.h"
#import "CLDPreviewArt.h"
#import "CLDLivePreview.h"
#import "CLDM3Pictures.h"
#import "CLDSeedStrip.h"
#import "CLDSponsorDemo.h"
#import "CLDAdminDevice.h"
// 21.12 («Небо 02», References/Glass Frames 1–13): Liquid Glass lays the menu out as the designer's Material 3 menu does
// (the big centred heading, the live preview, the grouped rows, the footer) — only the material differs (CLDSurfaceView,
// CLDGlassPlate). Nothing UI keeps its own layout.
static inline BOOL CLDLg(void) { return CLDTheme.shared.design == CLDDesignGlass; }
// 23.12 (the owner's design package): the look of the design package belongs to Material 3 alone; Liquid Glass and Nothing keep theirs
static inline BOOL CLDMd(void) { return CLDTheme.shared.design == CLDDesignMaterial; }
static inline BOOL CLDDesignerLook(void) { CLDDesign d = CLDTheme.shared.design; return d == CLDDesignMaterial || d == CLDDesignGlass; }
#import "CLDPreviewAvatar.h"
#import <AVFoundation/AVFoundation.h>
#import <PhotosUI/PhotosUI.h>
#import "../Features/Loader/CLDMorphLoader.h"
#import <objc/runtime.h>
UIImage *CLDAvatarFramePreview(NSInteger kind);
NSString *CLDCrashReportText(NSUInteger maxFiles);
BOOL CLDTikTokGlassOn(void);   // CLDTikTokGlass.x
BOOL CLDStreakClosed(void);
NSData *CLDEmojiFixSpacing(NSData *font);
NSDictionary *CLDSocialMe(NSString *uid);
UIImage *CLDLiftSubject(UIImage *img);
NSDictionary *CLDSocialRec(NSString *uid);
NSArray<NSString *> *CLDSocialRecUIDs(void);
void CLDSocialPublishMe(NSDictionary *fields, void (^done)(BOOL ok, NSString *msg));
BOOL CLDSocialNeedsVerify(void);                                              // CLDSocial.m (2.1.40)
BOOL CLDVerifyIsVerified(void);                                               // CLDVerify.x (2.1.40)
void CLDVerifyProbe(void (^done)(BOOL available));                             // CLDVerify.x (2.1.40)
void CLDVerifyPresent(UIViewController *from, void (^done)(BOOL verified));  // CLDVerify.x (2.1.40)
void CLDPromoPresent(UIViewController *host, void (^done)(void));             // CLDPromo.m (2.1.48)
void CLDSocialSyncSoon(void);   // CLDSocial.m (2.1.48)
void CLDMusicOpenPlayer(UIViewController *host);   // CLDProfileMusic.m (2.1.74)
void CLDMusicHubOpen(UIViewController *host);      // CLDMusicHub.m (2.1.78)
void CLDCapsReorderOpen(UIViewController *host);   // CLDRecPlaque.x
void CLDAccLoginByCode(UIViewController *host);    // CLDPatcherAccount.m
// SkyID (CLDSkyID.m, 20.12): hidden until the server answers its status
BOOL CLDSkyIDSupported(void);
BOOL CLDSkyIDLinked(void);
NSDictionary *CLDSkyIDState(void);
void CLDSkyIDRefresh(BOOL force, void (^changed)(void));
void CLDSkyIDCopyID(void);
void CLDSkyIDOpen(UIViewController *host, void (^changed)(void));
void CLDSkyIDOnReturn(void (^changed)(void));
void CLDSkyIDLink(UIViewController *host, void (^changed)(void));
void CLDSkyIDShowDonations(UIViewController *host);
void CLDSkyIDDonate(UIViewController *host, void (^changed)(void));
void CLDOpenTikTokNotificationSettings(UIViewController *host);   // CLDNotifySettings.x (2.1.77)
void CLDOpenSystemNotificationSettings(void);
void CLDOpenNotifyMenu(UIViewController *host);
void CLDTrailRelaunch(void);   // CLDNotifySettings.x (2.1.127)
void CLDMusicEdit(UIViewController *host);
static NSString *CLDFrameTitle(NSString *fid) {
    if (!fid.length) return CLDL(@"нет");
    if ([fid isEqualToString:@"catears"]) return CLDL(@"Кошачьи ушки");
    if ([fid isEqualToString:@"catears2"]) return CLDL(@"Кошачьи ушки · тёмные");
    if ([fid isEqualToString:@"tilkayo"]) return CLDL(@"Тилькайо-коната");
    if ([fid isEqualToString:@"lace"]) return CLDL(@"Кружево");
    if ([fid isEqualToString:@"patpat"]) return @"Pat-Pat";
    return CLDL(@"Ангельское свечение");
}
// The choice of one's own frame (2.1.48; 19.12 also from the share panel, kit №22): every frame the account holds, one to
// wear or none. Only the own profile's frame changes (synced through SkyTok); nothing is sent, nothing is drawn on a file.
void CLDSocialSyncSoon(void);
void CLDPickMyFrame(UIViewController *host, void (^done)(void)) {
    if (!host) return;
    NSString *me = [CLDRegistry.shared currentUID];
    NSArray<NSString *> *have = me.length ? [CLDRegistry.shared framesForUID:me] : @[];
    if (!have.count) {
        // 2.1.77 (owner: «убери надпись… не упоминай админ-панель и бота»)
        [CLDInfoCard showWithIcon:[UIImage cld_symbol:@"sparkles" size:64 weight:UIImageSymbolWeightSemibold] tint:nil title:CLDL(@"Рамок пока нет")
                             body:CLDL(@"Рамки приходят с промокодами и в конкурсах SkyTok. Первая полученная сразу появится здесь, и её можно будет надеть.") details:@[]];
        return;
    }
    NSMutableArray *names = [NSMutableArray array];
    for (NSString *f in have) [names addObject:CLDFrameTitle(f)];
    [names addObject:CLDL(@"Без рамки")];
    NSString *cur = [CLDRegistry.shared frameIDForUID:me];
    NSInteger at = cur ? (NSInteger)[have indexOfObject:cur] : (NSInteger)have.count;
    if (at == NSNotFound) at = (NSInteger)have.count;
    [CLDSheet showOptionsFrom:host title:CLDL(@"Ваши рамки") options:names swatches:nil selected:at onPick:^(NSInteger k) {
        [CLDSettings.shared setObject:(k < (NSInteger)have.count ? have[(NSUInteger)k] : @"none") forKey:@"avatar.frameID"];
        CLDSocialSyncSoon();
        CLDLog(@"frame: %@ chosen", k < (NSInteger)have.count ? have[(NSUInteger)k] : @"none");
        if (done) done();
    }];
}
BOOL CLDSocialLastWasOtherDevice(void);
void CLDSocialRequestRebind(void (^done)(BOOL ok, NSString *msg));
void CLDSocialSetRec(NSString *uid, BOOL on, NSString *reason, void (^done)(BOOL ok, NSString *msg));
void CLDPickPhoto(UIViewController *host, void (^done)(UIImage *img));
void CLDSendBugReport(NSString *text, UIImage *photo, void (^done)(BOOL ok, NSString *msg));   // CLDAutoReport.m (2.1.62)
void CLDShowBadgeOrder(UIViewController *host, NSArray<CLDBadgeDef *> *defs, void (^done)(NSArray<NSString *> *order));
NSURL *CLDEmojiDir(void);
NSURL *CLDEmojiFileFor(NSString *name);
BOOL CLDEmojiFileUsable(NSURL *url);
UIImage *CLDEmojiPreview(NSURL *url);
NSArray<NSString *> *CLDTopTabsKnown(void);
UIView *CLDTopTabsPreview(void);
UIView *CLDTakoPreview(void);
NSString *CLDCommentBGSet(NSURL *src);               // CLDCommentBackground.x (2.1.4)
void CLDShowFlagsEditor(UIViewController *from);      // CLDFlagsEditor.m (2.1.4)
NSString *CLDSocialTransferCode(void);                // CLDSocial.m (2.1.8)
BOOL CLDSocialAdoptCode(NSString *code);              // CLDSocial.m (2.1.8)
BOOL CLDLockIsSet(void);                              // CLDPrivacy.x (2.1.4)
void CLDLockSet(NSString *password, NSString *codeWord);
void CLDLockPrompt(void (^unlocked)(void));
NSString *CLDMoodName(NSInteger v);                 // CLDFeedButtons.x (0.98)
void CLDMoodPick(UIViewController *from);
void CLDMoodSearch(UIViewController *from);
UIView *CLDMotionFXPreview(NSInteger kind);
void CLDScreamerShowNow(void);
NSArray<NSArray *> *CLDKonataRowGroups(UIViewController *vc);      // CLDKonata.x: frame 25's lists, @[@[name, rows] …]
NSArray<CLDRowView *> *CLDKonataPictureRows(UIViewController *vc); // frame 27's
UIView *CLDKonataSizesCard(void);
UIView *CLDKonataWalk(void);
BOOL CLDScreamerHasImage(void);
BOOL CLDScreamerHasSound(void);
void CLDScreamerSaveImage(UIImage *img);
void CLDParticleSaveImage(UIImage *img);
BOOL CLDParticleHasOwn(void);
UIImage *CLDFramePictureFor(NSString *fid);   // CLDAvatarHook.x
void CLDScreamerReset(void);
void CLDScreamerPickSound(UIViewController *host, void (^done)(NSString *));
UIImage *CLDScreamerPreviewImage(void);
void CLDAvariykaShowNow(void);
void CLDChatFolderCreate(UIViewController *host);
UIImage *CLDAvariykaPreviewImage(void);
UIImage *CLDEmojiSystemPreview(void);
BOOL CLDFontIsCBDT(NSData *font);
NSData *CLDConvertCBDTToSbix(NSData *font);
void CLDOfflineApply(long long n);
void CLDDeleteAllReposts(UIViewController *host);
#import <CoreText/CoreText.h>
#import <objc/message.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

// Feature-flag keys (shared with hooks as those features land)
static NSString * const kFlagDownloads  = @"feature.downloads";
static NSString * const kFlagHideAds    = @"feature.hideAds";
static NSString * const kFlagOLED       = @"feature.oledShift";
static NSString * const kFlagGlobalFont = @"feature.globalFont";
static void CLDRestartSnapshot(void);   // 16.12: the restart bar (see «Перезапуск»)
void CLDAdminSheetOpen(NSString *uid, NSString *name, UIViewController *host, void (^changed)(void));   // CLDAdminSheet.m
void CLDAdminFindBy(NSString *by, UIViewController *host, void (^changed)(void));
void CLDAdminFind(UIViewController *host, void (^changed)(void));   // CLDAdminSkyID.m: SkyID, @username or UID
// 23.12 (frame 31): the last opened person's picture for its row, kept for the next time the page is built.
static void CLDFaceLoad(NSString *address, CLDRowView *row) {
    static NSCache<NSString *, UIImage *> *kept;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ kept = [NSCache new]; kept.countLimit = 8; });
    NSURL *url = [address isKindOfClass:NSString.class] && address.length ? [NSURL URLWithString:address] : nil;
    if (!url) return;
    UIImage *hit = [kept objectForKey:address];
    if (hit) { row.face = hit; return; }
    __weak CLDRowView *wr = row;
    [[NSURLSession.sharedSession dataTaskWithURL:url completionHandler:^(NSData *d, __unused NSURLResponse *r, __unused NSError *e) {
        UIImage *whole = d.length ? [UIImage imageWithData:d] : nil;
        UIImage *small = [whole imageByPreparingThumbnailOfSize:CGSizeMake(72, 72)] ?: whole;
        if (!small) return;
        [kept setObject:small forKey:address];
        dispatch_async(dispatch_get_main_queue(), ^{ wr.face = small; });
    }] resume];
}
UIViewController *CLDPromoAdminController(void);
static char kRestartExtraKey;
static UIColor *CLDBarMix(UIColor *a, UIColor *b, CGFloat t);
static const void *kRestartBarKey;
static NSString * const kFlagAvatarShape = @"feature.avatarShape";

// Round gradient swatch for a badge's nickname gradient.
static UIImage *CLDGradSwatch(uint32_t a, uint32_t b) {
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(26, 26)];
    return [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGContextRef c = ctx.CGContext;
        CGContextAddEllipseInRect(c, CGRectMake(1, 1, 24, 24));
        CGContextClip(c);
        CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
        NSArray *cols = @[ (id)[CLDTheme colorFromHex:a].CGColor, (id)[CLDTheme colorFromHex:b].CGColor ];
        CGGradientRef g = CGGradientCreateWithColors(sp, (__bridge CFArrayRef)cols, NULL);
        CGContextDrawLinearGradient(c, g, CGPointMake(0, 0), CGPointMake(26, 26), 0);
        CGGradientRelease(g); CGColorSpaceRelease(sp);
    }];
}

static const NSInteger kGrantedPage = 25;

BOOL CLDDeviceHas120Hz(void);
@class CLDPopGate;
// The mod's icons are declared in the Info.plist of an IPA; the stock TikTok of a .deb install knows only its own.
static BOOL CLDIconsHere(void) { return CLDResInApp() && UIApplication.sharedApplication.supportsAlternateIcons; }

@interface CLDSettingsViewController () <UIDocumentPickerDelegate, UIColorPickerViewControllerDelegate, PHPickerViewControllerDelegate, UIGestureRecognizerDelegate, UIScrollViewDelegate>
@property (nonatomic, copy) NSString *pickingColorKey;   // settings key the open colour picker writes
@property (nonatomic, strong) UIColor *pickedColor;       // 2.1.6: the last colour the picker settled on
@property (nonatomic, copy) NSArray<NSString *> *pickingBadge;   // @[uid, cid] while picking a badge picture
@property (nonatomic, strong) UIScrollView *scroll;
@property (nonatomic, strong) UIStackView *stack;
@property (nonatomic, strong) CAGradientLayer *glow;
@property (nonatomic, strong) UISearchTextField *search;   // «Поиск функций», above the list (survives rebuilds)
// 0.38 menu: nil = the home screen (header, section tiles); a section's title = that section's page.
@property (nonatomic, copy) NSString *page;
@property (nonatomic, copy) NSString *subpage;   // 2.1.31: a group of the page, shown as a page of its own
@property (nonatomic, strong) UIButton *floatBack;   // 2.1.31: the back arrow pinned over the list
@property (nonatomic, copy) NSString *startAt;   // 23.12: the group a page opens at
@property (nonatomic, strong) UIButton *floatSearch; // 15.12: the designer's round search over a page
@property (nonatomic, strong) CLDPopGate *popGate;
@property (nonatomic, strong) NSMutableArray<NSArray<CLDRowView *> *> *designerChunks;   // 15.12: a page's rows, laid out at the end
@property (nonatomic) NSInteger pageIndex, pageCount;
@property (nonatomic, strong) CLDBadgeDef *gradBadge;   // 2.1.4: the custom badge whose gradient is being picked
@property (nonatomic, copy) NSString *gradFirst;   // «3 / 7» on a section page
@end

static const NSInteger kSectionTag = 0x5EC7;   // a section title in the stack
static NSString *CLDFold(NSString *s);

// A section tile on the home screen: a scalloped chip, the name, what is inside.
@interface CLDMenuTile : UIControl
@property (nonatomic, copy) NSString *section;
@property (nonatomic, strong) UIView *card;
@end
void CLDTelegramSetHidden(BOOL hidden, void (^done)(BOOL ok, NSString *msg));   // CLDPatcherAccount.m

@implementation CLDMenuTile
- (void)setHighlighted:(BOOL)h {
    [super setHighlighted:h];
    CGFloat k = CLDTheme.shared.design == CLDDesignMaterial ? 0.985 : 0.96;
    CLDMove(CLDSpringFast, h ? 0.12 : 0.35, 0.7, ^{ self.transform = h ? CGAffineTransformMakeScale(k, k) : CGAffineTransformIdentity; }, nil);
}
@end

// 0.69: «Огонёк» is closed for repair — two planks nailed across its tile and a «На ремонте» sign.
static UIView *CLDPlank(CGFloat angle) {
    UIView *p = [UIView new];
    p.userInteractionEnabled = NO;
    p.translatesAutoresizingMaskIntoConstraints = NO;
    CAGradientLayer *g = [CAGradientLayer layer];
    g.colors = @[(id)[CLDTheme colorFromHex:0xB07A45].CGColor, (id)[CLDTheme colorFromHex:0x8A5A2E].CGColor];
    g.startPoint = CGPointMake(0, 0); g.endPoint = CGPointMake(0, 1);
    g.cornerRadius = 5;
    g.borderWidth = 1;
    g.borderColor = [CLDTheme colorFromHex:0x5E3B1C].CGColor;
    g.name = @"wood";
    [p.layer addSublayer:g];
    for (int i = 0; i < 2; i++) {   // grain
        CALayer *line = [CALayer layer];
        line.backgroundColor = [CLDTheme colorFromHex:0x6E4724 alpha:0.45].CGColor;
        line.name = i ? @"grain1" : @"grain0";
        [p.layer addSublayer:line];
    }
    for (int i = 0; i < 2; i++) {   // nails
        CALayer *n = [CALayer layer];
        n.backgroundColor = [CLDTheme colorFromHex:0xD8D8DC].CGColor;
        n.borderColor = [CLDTheme colorFromHex:0x6B6B70].CGColor;
        n.borderWidth = 1;
        n.cornerRadius = 3;
        n.name = i ? @"nail1" : @"nail0";
        [p.layer addSublayer:n];
    }
    p.transform = CGAffineTransformMakeRotation(angle);
    p.layer.shadowColor = UIColor.blackColor.CGColor;
    p.layer.shadowOpacity = 0.35;
    p.layer.shadowRadius = 3;
    p.layer.shadowOffset = CGSizeMake(0, 2);
    return p;
}

@interface CLDPlankHost : UIView
@end
@implementation CLDPlankHost
- (void)layoutSubviews {
    [super layoutSubviews];
    for (UIView *p in self.subviews) {
        CGRect b = p.bounds;
        for (CALayer *l in p.layer.sublayers) {
            if ([l.name isEqualToString:@"wood"]) l.frame = b;
            else if ([l.name isEqualToString:@"grain0"]) l.frame = CGRectMake(10, b.size.height * 0.35, b.size.width - 20, 1);
            else if ([l.name isEqualToString:@"grain1"]) l.frame = CGRectMake(18, b.size.height * 0.68, b.size.width - 40, 1);
            else if ([l.name isEqualToString:@"nail0"]) l.frame = CGRectMake(8, b.size.height / 2 - 3, 6, 6);
            else if ([l.name isEqualToString:@"nail1"]) l.frame = CGRectMake(b.size.width - 14, b.size.height / 2 - 3, 6, 6);
        }
    }
}
@end



// 2.1.1: the streak time as an iOS wheel (UIDatePicker, wheels) in a half-height sheet, «Любое время» above it.
@interface CLDTimeWheel : UIViewController
@property (nonatomic, copy) void (^done)(void);
@property (nonatomic, strong) UIDatePicker *picker;
@property (nonatomic, strong) CLDSwitch *any;
+ (void)showFrom:(UIViewController *)from done:(void (^)(void))done;
@end

@implementation CLDTimeWheel
// 23.12 (the owner's design package, frame 20): the usual hours as tiles, one tap each. The wheel stays for any other time,
// behind the last tile; when such a time is set, that tile is the lit one and says it.
+ (void)tiles:(void (^)(void))done {
    CLDStreak *st = CLDStreak.shared;
    CLDPanel *p = [[CLDPanel withTitle:CLDL(@"Время продления")] subtitle:CLDL(@"По местному времени устройства")];
    __weak CLDPanel *wp = p;
    UIStackView *all = [UIStackView new];
    all.axis = UILayoutConstraintAxisVertical;
    all.spacing = 8;
    CLDM3Choice *any = [[CLDM3Choice alloc] initInMiddle:CLDL(@"В любое время")];
    any.chosen = st.anyTime;
    any.onTap = ^{ CLDHapticSelect(); st.anyTime = YES; [wp closeThen:done]; };
    [all addArrangedSubview:any];
    BOOL listed = st.anyTime;
    UIStackView *line = nil;
    for (NSInteger h = 6; h <= 21; h += 3) {
        CLDM3Choice *c = [[CLDM3Choice alloc] initInMiddle:[NSString stringWithFormat:@"%02ld:00", (long)h]];
        c.size = 18;
        c.chosen = !st.anyTime && st.scheduledHour == h && st.scheduledMinute == 0;
        listed = listed || c.chosen;
        c.onTap = ^{ CLDHapticSelect(); [st setScheduledHour:h minute:0]; st.anyTime = NO; [wp closeThen:done]; };
        if (!line || line.arrangedSubviews.count == 2) {
            line = [UIStackView new];
            line.spacing = 8;
            line.distribution = UIStackViewDistributionFillEqually;
            [all addArrangedSubview:line];
        }
        [line addArrangedSubview:c];
    }
    NSString *own = listed ? CLDL(@"Другое время") : [NSString stringWithFormat:@"%@: %02ld:%02ld", CLDL(@"Другое время"), (long)st.scheduledHour, (long)st.scheduledMinute];
    CLDM3Choice *other = [[CLDM3Choice alloc] initInMiddle:own];
    other.chosen = !listed;
    other.onTap = ^{ [wp closeThen:^{ [CLDTimeWheel clock:done]; }]; };
    [all addArrangedSubview:other];
    [p view:all height:0];
    [p quiet:CLDL(@"Отмена") tap:nil];
    [p show];
}
+ (void)clock:(void (^)(void))done {
    CLDStreak *st = CLDStreak.shared;
    [CLDM3Clock showHour:st.scheduledHour minute:st.scheduledMinute done:^(NSInteger hour, NSInteger minute) {
        [st setScheduledHour:hour minute:minute];
        st.anyTime = NO;
        if (done) done();
    }];
}
+ (void)showFrom:(UIViewController *)from done:(void (^)(void))done {
    if (CLDTheme.shared.design == CLDDesignMaterial) [self tiles:done];
    else [self wheelFrom:from done:done];
}
+ (void)wheelFrom:(UIViewController *)from done:(void (^)(void))done {
    CLDTimeWheel *w = [CLDTimeWheel new];
    w.done = done;
    w.modalPresentationStyle = UIModalPresentationPageSheet;
    if (@available(iOS 15.0, *)) {
        UISheetPresentationController *sp = w.sheetPresentationController;
        sp.detents = @[UISheetPresentationControllerDetent.mediumDetent];
        sp.prefersGrabberVisible = YES;
        sp.preferredCornerRadius = 28;
    }
    [from presentViewController:w animated:YES completion:nil];
}
- (void)viewDidLoad {
    [super viewDidLoad];
    CLDTheme *t = CLDTheme.shared;
    CLDStreak *st = CLDStreak.shared;
    self.view.backgroundColor = t.surface ?: UIColor.systemBackgroundColor;
    UILabel *title = [UILabel new];
    title.text = CLDL(@"Время продления");
    title.font = [t menuTitleOfSize:22 weight:UIFontWeightBold];
    title.textColor = t.textPrimary;
    UILabel *anyL = [UILabel new];
    anyL.text = CLDL(@"Любое время — сразу, как серия ждёт сообщения");
    anyL.numberOfLines = 2;
    anyL.font = [t menuFontOfSize:15 weight:UIFontWeightMedium];
    anyL.textColor = t.textPrimary;
    self.any = [CLDSwitch new];
    self.any.on = st.anyTime;
    [self.any addTarget:self action:@selector(anyChanged) forControlEvents:UIControlEventValueChanged];
    self.picker = [UIDatePicker new];
    self.picker.datePickerMode = UIDatePickerModeTime;
    self.picker.preferredDatePickerStyle = UIDatePickerStyleWheels;
    self.picker.locale = [NSLocale localeWithLocaleIdentifier:@"ru_RU"];   // 24 h
    self.picker.minuteInterval = 5;
    NSDateComponents *c = [NSDateComponents new];
    c.hour = st.scheduledHour; c.minute = st.scheduledMinute;
    self.picker.date = [[NSCalendar currentCalendar] dateFromComponents:c] ?: NSDate.date;
    self.picker.tintColor = t.menuAccent;
    UIButton *ok = [UIButton buttonWithType:UIButtonTypeSystem];
    [ok setTitle:CLDL(@"Готово") forState:UIControlStateNormal];
    ok.titleLabel.font = [t menuFontOfSize:17 weight:UIFontWeightSemibold];
    [ok setTitleColor:t.controlOnFg ?: UIColor.whiteColor forState:UIControlStateNormal];
    ok.backgroundColor = t.controlOn ?: t.menuAccent;
    ok.layer.cornerRadius = 24;
    ok.layer.cornerCurve = kCACornerCurveContinuous;
    [ok addTarget:self action:@selector(okTapped) forControlEvents:UIControlEventTouchUpInside];
    for (UIView *v in @[title, anyL, self.any, self.picker, ok]) { v.translatesAutoresizingMaskIntoConstraints = NO; [self.view addSubview:v]; }
    UILayoutGuide *g = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [title.topAnchor constraintEqualToAnchor:g.topAnchor constant:22],
        [title.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:22],
        [anyL.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:14],
        [anyL.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:22],
        [anyL.trailingAnchor constraintEqualToAnchor:self.any.leadingAnchor constant:-12],
        [self.any.centerYAnchor constraintEqualToAnchor:anyL.centerYAnchor],
        [self.any.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-22],
        [self.picker.topAnchor constraintEqualToAnchor:anyL.bottomAnchor constant:6],
        [self.picker.centerXAnchor constraintEqualToAnchor:g.centerXAnchor],
        [ok.topAnchor constraintGreaterThanOrEqualToAnchor:self.picker.bottomAnchor constant:6],
        [ok.bottomAnchor constraintEqualToAnchor:g.bottomAnchor constant:-14],
        [ok.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:22],
        [ok.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-22],
        [ok.heightAnchor constraintGreaterThanOrEqualToConstant:50],
    ]];
    [self anyChanged];
}
- (void)anyChanged {
    CLDMove(CLDSpringSlowEffect, 0.25, 1, ^{ self.picker.alpha = self.any.on ? 0.3 : 1; }, nil);
    self.picker.userInteractionEnabled = !self.any.on;
    CLDHapticSelect();
}
- (void)okTapped {
    CLDStreak *st = CLDStreak.shared;
    NSDateComponents *c = [[NSCalendar currentCalendar] components:NSCalendarUnitHour | NSCalendarUnitMinute fromDate:self.picker.date];
    if (!self.any.on) [st setScheduledHour:c.hour minute:c.minute];
    st.anyTime = self.any.on;
    void (^d)(void) = self.done;
    [self dismissViewControllerAnimated:YES completion:^{ if (d) d(); }];
}
@end

// The screen's own corner radius: 0 on a Home-button iPhone (SE, 8), ~39–55 pt on Face ID ones.
// 2.1.48 (owner: «сделай, как на 10 фото, изменения порядка / включения-выключения бейджей»): one centred dialog — each badge
// with its picture, name, ▲ ▼ to move it and a switch to show or hide it. Changes apply as they are made; the order goes
// to the server when the dialog closes.
@interface CLDBadgeOrderRows : UIStackView
- (instancetype)initWithDefs:(NSArray<CLDBadgeDef *> *)defs;
@property (nonatomic, readonly) NSArray<NSString *> *order;
@property (nonatomic, copy) void (^onRefill)(void);
@end
@implementation CLDBadgeOrderRows { NSMutableArray<CLDBadgeDef *> *_defs; }
- (instancetype)initWithDefs:(NSArray<CLDBadgeDef *> *)defs {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _defs = [defs mutableCopy];
    self.axis = UILayoutConstraintAxisVertical;
    self.spacing = CLDTheme.shared.design == CLDDesignMaterial ? 7 : 4;
    [self fill];
    return self;
}
- (NSArray<NSString *> *)order {
    NSMutableArray *order = [NSMutableArray array];
    for (CLDBadgeDef *d in _defs) [order addObject:d.bid];
    return order;
}
- (UIButton *)arrow:(NSString *)sym say:(NSString *)say tag:(NSInteger)tag enabled:(BOOL)on {
    BOOL md = CLDTheme.shared.design == CLDDesignMaterial;
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setImage:md ? [UIImage cld_glyph:sym box:26] : [UIImage cld_symbol:sym size:15 weight:UIImageSymbolWeightSemibold] forState:UIControlStateNormal];
    b.tintColor = CLDTheme.shared.textPrimary;
    if (md) CLDWear(b, -1, CLDRoleOnSurfaceVariant);
    b.enabled = on;
    b.alpha = on ? 1 : 0.3;
    b.tag = tag;
    b.accessibilityLabel = say;
    [b.widthAnchor constraintEqualToConstant:40].active = YES;
    [b.heightAnchor constraintEqualToConstant:md ? 48 : 44].active = YES;
    [b addTarget:self action:@selector(move:) forControlEvents:UIControlEventTouchUpInside];
    return b;
}
- (void)fill {
    CLDTheme *t = CLDTheme.shared;
    BOOL md = t.design == CLDDesignMaterial;
    for (UIView *v in self.arrangedSubviews) [v removeFromSuperview];
    for (NSUInteger i = 0; i < _defs.count; i++) {
        CLDBadgeDef *d = _defs[i];
        CLDBadgeView *bv = [[CLDBadgeView alloc] initWithFrame:CGRectMake(0, 0, 28, 28)];
        [bv applyBadges:@[d]];
        bv.userInteractionEnabled = NO;
        [bv.widthAnchor constraintEqualToConstant:28].active = YES;
        [bv.heightAnchor constraintEqualToConstant:28].active = YES;
        UILabel *name = [UILabel new];
        name.text = d.title;
        name.font = md ? [t m3FontOfSize:15.7 wght:680] : [t menuFontOfSize:16 weight:UIFontWeightSemibold];
        name.textColor = t.textPrimary;
        if (md) CLDWear(name, -1, CLDRoleOnSurface);
        name.numberOfLines = 2;
        [name setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
        [name setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
        CLDSwitch *sw = [CLDSwitch new];
        sw.on = ![CLDRegistry.shared isBadgeHidden:d.bid];
        sw.tag = (NSInteger)i;
        sw.accessibilityLabel = d.title;
        [sw addTarget:self action:@selector(toggled:) forControlEvents:UIControlEventValueChanged];
        UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[bv, name,
            [self arrow:@"chevron.up" say:[NSString stringWithFormat:@"%@: %@", d.title, CLDL(@"выше")] tag:(NSInteger)i * 2 enabled:i > 0],
            [self arrow:@"chevron.down" say:[NSString stringWithFormat:@"%@: %@", d.title, CLDL(@"ниже")] tag:(NSInteger)i * 2 + 1 enabled:i + 1 < _defs.count], sw]];
        row.spacing = md ? 4 : 8;
        row.alignment = UIStackViewAlignmentCenter;
        [row setCustomSpacing:14 afterView:bv];
        [row.heightAnchor constraintGreaterThanOrEqualToConstant:md ? 62 : 52].active = YES;
        if (md) {
            row.layoutMarginsRelativeArrangement = YES;
            row.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(6, 14, 6, 12);
            row.layer.cornerRadius = 19;
            row.layer.cornerCurve = kCACornerCurveContinuous;
            CLDWear(row, CLDRoleSurface, -1);
        }
        [self addArrangedSubview:row];
    }
    if (self.onRefill) self.onRefill();
}
- (void)move:(UIButton *)b {
    NSUInteger i = (NSUInteger)b.tag / 2;
    BOOL up = b.tag % 2 == 0;
    NSUInteger j = up ? i - 1 : i + 1;
    if (i >= _defs.count || j >= _defs.count) return;
    [_defs exchangeObjectAtIndex:i withObjectAtIndex:j];
    CLDHapticSelect();
    if (CLDMenuCalm()) { [self fill]; return; }
    [self fill];
    [self layoutIfNeeded];
    // the two rows come from each other's places
    UIView *a = self.arrangedSubviews[i], *c = self.arrangedSubviews[j];
    CGFloat way = CGRectGetMinY(c.frame) - CGRectGetMinY(a.frame);
    a.transform = CGAffineTransformMakeTranslation(0, way);
    c.transform = CGAffineTransformMakeTranslation(0, -way);
    [self bringSubviewToFront:c];
    CLDMove(CLDSpringDefault, 0.24, 1, ^{ a.transform = c.transform = CGAffineTransformIdentity; }, nil);
}
- (void)toggled:(CLDSwitch *)sw {
    if ((NSUInteger)sw.tag >= _defs.count) return;
    [CLDRegistry.shared setBadge:_defs[(NSUInteger)sw.tag].bid hidden:!sw.on];
}
@end

@interface CLDBadgeArrangeView : UIView
@property (nonatomic, copy) void (^onClose)(NSArray<NSString *> *order);
- (instancetype)initWithDefs:(NSArray<CLDBadgeDef *> *)defs frame:(CGRect)f;
- (void)present;
@end
@implementation CLDBadgeArrangeView {
    UIView *_dim, *_card;
    CLDBadgeOrderRows *_rows;
    UIScrollView *_scroll;
}
- (instancetype)initWithDefs:(NSArray<CLDBadgeDef *> *)defs frame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        CLDTheme *t = CLDTheme.shared;
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _dim = [[UIView alloc] initWithFrame:self.bounds];
        _dim.autoresizingMask = self.autoresizingMask;
        _dim.backgroundColor = [UIColor colorWithWhite:0 alpha:0.45];
        [_dim addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(close)]];
        [self addSubview:_dim];
        _card = [UIView new];
        _card.backgroundColor = t.surface;
        _card.layer.cornerRadius = 28;
        _card.layer.cornerCurve = kCACornerCurveContinuous;
        _card.clipsToBounds = YES;
        [self addSubview:_card];
        UILabel *title = [UILabel new];
        title.text = CLDL(@"Порядок и показ");
        title.font = [t menuTitleOfSize:24 weight:UIFontWeightRegular];
        title.textColor = t.textPrimary;
        title.frame = CGRectMake(24, 24, 300, 30);
        [_card addSubview:title];
        _scroll = [CLDTouchScroll new];
        [_card addSubview:_scroll];
        _rows = [[CLDBadgeOrderRows alloc] initWithDefs:defs];
        __weak typeof(self) ws = self;
        _rows.onRefill = ^{ [ws setNeedsLayout]; };
        [_scroll addSubview:_rows];
        UIButton *ok = [UIButton buttonWithType:UIButtonTypeSystem];
        [ok setTitle:CLDL(@"Готово") forState:UIControlStateNormal];
        ok.titleLabel.font = [t menuFontOfSize:15 weight:UIFontWeightMedium];
        ok.backgroundColor = t.menuAccent;
        CGFloat lum = 0; [t.menuAccent getWhite:&lum alpha:NULL];
        [ok setTitleColor:lum > 0.6 ? UIColor.blackColor : UIColor.whiteColor forState:UIControlStateNormal];
        ok.layer.cornerRadius = 22;
        ok.layer.cornerCurve = kCACornerCurveContinuous;
        ok.tag = 77;
        [ok addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];
        [_card addSubview:ok];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = MIN(self.bounds.size.width - 48, 420), inner = W - 32;
    CGSize fit = [_rows systemLayoutSizeFittingSize:CGSizeMake(inner, UILayoutFittingCompressedSize.height)
                      withHorizontalFittingPriority:UILayoutPriorityRequired verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
    CGFloat maxList = self.bounds.size.height * 0.8 - 24 - 30 - 12 - 48 - 40;
    CGFloat listH = MIN(fit.height, MAX(120, maxList));
    CGFloat H = 24 + 30 + 12 + listH + 16 + 48 + 20;
    _card.bounds = CGRectMake(0, 0, W, H);
    _card.center = CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds));
    _scroll.frame = CGRectMake(16, 24 + 30 + 12, inner, listH);
    _rows.frame = CGRectMake(0, 0, inner, fit.height);
    _scroll.contentSize = CGSizeMake(inner, fit.height);
    [_card viewWithTag:77].frame = CGRectMake(24, H - 20 - 48, W - 48, 48);
}
- (void)present {
    _dim.alpha = 0; _card.alpha = 0;
    _card.transform = CGAffineTransformMakeScale(0.9, 0.9);
    CLDMove(CLDSpringSlowEffect, 0.22, 1, ^{ self->_dim.alpha = 1; self->_card.alpha = 1; }, nil);
    CLDMove(CLDSpringDefault, 0.38, 0.82, ^{ self->_card.transform = CGAffineTransformIdentity; }, nil);
}
- (void)close {
    NSArray *order = _rows.order;
    void (^cb)(NSArray *) = self.onClose;
    self.onClose = nil;
    CLDMove(CLDSpringEffect, 0.18, 1, ^{ self->_dim.alpha = 0; self->_card.alpha = 0; self->_card.transform = CGAffineTransformMakeScale(0.94, 0.94); },
            ^{ [self removeFromSuperview]; if (cb) cb(order); });
}
- (BOOL)accessibilityPerformEscape { [self close]; return YES; }
@end


// 2.1.52 (owner: «не всё в одной куче, а всё разворачивается (настройки для функции)», the reference's disclosure): a function's
// own settings opened under its row, as one more stretch of the same list.
@interface CLDFnBody : UIView
- (instancetype)initWithRows:(NSArray<CLDRowView *> *)rows;
@end
@implementation CLDFnBody {
    NSArray<CLDRowView *> *_rows;
}
- (instancetype)initWithRows:(NSArray<CLDRowView *> *)rows {
    if ((self = [super initWithFrame:CGRectZero])) {
        _rows = rows;
        CGFloat h = 0;
        for (NSUInteger i = 0; i < rows.count; i++) {
            CLDRowView *row = rows[i];
            [self addSubview:row];
            if (![row isKindOfClass:CLDRowView.class]) { h += row.bounds.size.height + 16 + (i ? 2 : 0); continue; }   // 2.1.54: an editor
            // 2.1.62 (owner: «вкладки, которые разворачиваются: не делай, чтобы потом доп подложки появлялись»): what opens is
            // more of the same card — no plate of its own under each inner row
            row.tileTop = i == 0 ? 6 : 0;
            row.tileBottom = i + 1 == rows.count ? 6 : 0;
            BOOL lg = CLDTheme.shared.design == CLDDesignGlass;
            row.tileFill = lg ? nil : UIColor.clearColor;
            if (lg) { row.tileTop = row.tileBottom = 0; row.showSeparator = YES; }   // 23.12: more rows of the same list
            row.frame = CGRectMake(0, 0, UIScreen.mainScreen.bounds.size.width - 64, 64);   // 16.12: words measured at the body's width
            h += [row preferredHeight] + (i ? 2 : 0);
        }
        self.bounds = CGRectMake(0, 0, 320, h);
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat y = 0, W = self.bounds.size.width;
    for (CLDRowView *row in _rows) {
        if (![row isKindOfClass:CLDRowView.class]) {
            CGFloat h = row.bounds.size.height;
            row.frame = CGRectMake(8, y + 8, W - 16, h);
            y += h + 18;
            continue;
        }
        CGFloat h = [row preferredHeight];
        row.frame = CGRectMake(0, y, W, h);
        y += h + 2;
    }
}
@end
// 2.1.67 (owner's photos of the reference: «Мои значки» opens in place into the badges, each with ^ v and a switch): the
// order and what is shown, edited right under the row; every change is kept at once and sent a moment later.
@interface CLDBadgeOrderList : UIView
- (instancetype)initWithDefs:(NSArray<CLDBadgeDef *> *)defs;
@property (nonatomic, copy) void (^onChange)(NSArray<NSString *> *order);
@end
@implementation CLDBadgeOrderList {
    NSMutableArray<CLDBadgeDef *> *_defs;
    NSMutableArray<UIView *> *_lines;   // in _defs' order
}
static const CGFloat kOrderLineH = 52;
- (instancetype)initWithDefs:(NSArray<CLDBadgeDef *> *)defs {
    if ((self = [super initWithFrame:CGRectZero])) {
        _defs = [defs mutableCopy];
        _lines = [NSMutableArray array];
        for (CLDBadgeDef *d in _defs) { UIView *l = [self lineFor:d]; [self addSubview:l]; [_lines addObject:l]; }
        self.bounds = CGRectMake(0, 0, 320, kOrderLineH * _defs.count);
        [self refreshArrows];
    }
    return self;
}
- (UIButton *)arrow:(NSString *)sym up:(BOOL)up {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setImage:[UIImage cld_symbol:sym size:15 weight:UIImageSymbolWeightSemibold] forState:UIControlStateNormal];
    b.tintColor = CLDTheme.shared.textPrimary;
    b.tag = up ? 1 : 2;
    b.accessibilityLabel = up ? CLDL(@"Выше") : CLDL(@"Ниже");
    [b addTarget:self action:@selector(moveTapped:) forControlEvents:UIControlEventTouchUpInside];
    return b;
}
- (UIView *)lineFor:(CLDBadgeDef *)d {
    CLDTheme *t = CLDTheme.shared;
    UIView *line = [UIView new];
    CLDBadgeView *bv = [[CLDBadgeView alloc] initWithFrame:CGRectMake(0, 0, 28, 28)];
    [bv applyBadges:@[d]];
    bv.userInteractionEnabled = NO;
    bv.tag = 10;
    UILabel *name = [UILabel new];
    name.text = d.title;
    name.font = [t menuFontOfSize:16 weight:UIFontWeightMedium];
    name.textColor = t.textPrimary;
    name.numberOfLines = 2;
    name.adjustsFontSizeToFitWidth = YES;
    name.minimumScaleFactor = 0.8;
    name.tag = 11;
    CLDSwitch *sw = [CLDSwitch new];
    sw.on = ![CLDRegistry.shared isBadgeHidden:d.bid];
    sw.accessibilityLabel = d.title;
    sw.tag = 14;
    [sw addTarget:self action:@selector(switched:) forControlEvents:UIControlEventValueChanged];
    for (UIView *v in @[bv, name, [self arrow:@"chevron.up" up:YES], [self arrow:@"chevron.down" up:NO], sw]) [line addSubview:v];
    return line;
}
- (void)layoutLine:(UIView *)line width:(CGFloat)W {
    UIView *bv = [line viewWithTag:10], *name = [line viewWithTag:11], *up = [line viewWithTag:1], *down = [line viewWithTag:2], *sw = [line viewWithTag:14];
    CGFloat H = kOrderLineH, x = 14;
    CGFloat bw = MAX(28, MIN(64, [(CLDBadgeView *)bv widthForHeight:28]));
    bv.frame = CGRectMake(x, (H - 28) / 2, bw, 28);
    CGSize sws = [sw sizeThatFits:CGSizeZero];
    sw.frame = CGRectMake(W - 14 - sws.width, (H - sws.height) / 2, sws.width, sws.height);
    down.frame = CGRectMake(CGRectGetMinX(sw.frame) - 8 - 40, 4, 40, H - 8);
    up.frame = CGRectMake(CGRectGetMinX(down.frame) - 40, 4, 40, H - 8);
    CGFloat nx = CGRectGetMaxX(bv.frame) + 14;
    name.frame = CGRectMake(nx, 0, MAX(40, CGRectGetMinX(up.frame) - 4 - nx), H);
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width;
    [_lines enumerateObjectsUsingBlock:^(UIView *line, NSUInteger i, BOOL *stop) {
        line.frame = CGRectMake(0, kOrderLineH * i, W, kOrderLineH);
        [self layoutLine:line width:W];
    }];
}
- (void)refreshArrows {
    [_lines enumerateObjectsUsingBlock:^(UIView *line, NSUInteger i, BOOL *stop) {
        UIButton *up = [line viewWithTag:1], *down = [line viewWithTag:2];
        up.enabled = i > 0; up.alpha = up.enabled ? 1 : 0.3;
        down.enabled = i + 1 < self->_lines.count; down.alpha = down.enabled ? 1 : 0.3;
    }];
}
- (NSArray<NSString *> *)order {
    NSMutableArray *o = [NSMutableArray array];
    for (CLDBadgeDef *d in _defs) [o addObject:d.bid];
    return o;
}
- (void)moveTapped:(UIButton *)b {
    NSUInteger i = [_lines indexOfObject:b.superview];
    if (i == NSNotFound) return;
    NSUInteger j = b.tag == 1 ? i - 1 : i + 1;
    if (j >= _lines.count) return;
    [_lines exchangeObjectAtIndex:i withObjectAtIndex:j];
    [_defs exchangeObjectAtIndex:i withObjectAtIndex:j];
    CLDHapticSelect();
    CLDMove(CLDSpringDefault, 0.3, 0.86, ^{ [self layoutSubviews]; }, nil);
    [self refreshArrows];
    if (self.onChange) self.onChange([self order]);
}
- (void)switched:(CLDSwitch *)sw {
    NSUInteger i = [_lines indexOfObject:sw.superview];
    if (i == NSNotFound) return;
    [CLDRegistry.shared setBadge:_defs[i].bid hidden:!sw.on];
    if (self.onChange) self.onChange([self order]);
}
@end

// 2.1.54 (owner: «настройка плотности, скорости частиц»): settings under a row — a choice and sliders, each with its value.
@interface CLDTuneBox : UIView
- (instancetype)initWithChoice:(CLDSegments *)seg sliders:(NSArray<NSArray *> *)sliders;   // {title, key, min, max, format}
@end
@implementation CLDTuneBox {
    CLDSegments *_seg;
    NSMutableArray<UILabel *> *_titles, *_values;
    NSMutableArray<UISlider *> *_sliders;
    NSArray<NSArray *> *_specs;
}
- (instancetype)initWithChoice:(CLDSegments *)seg sliders:(NSArray<NSArray *> *)sliders {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    CLDTheme *t = CLDTheme.shared;
    _seg = seg;
    if (seg) [self addSubview:seg];
    _specs = sliders;
    _titles = [NSMutableArray array];
    _values = [NSMutableArray array];
    _sliders = [NSMutableArray array];
    BOOL m3 = CLDDesignerLook();
    for (NSArray *sp in sliders) {
        UILabel *l = [UILabel new];
        l.font = [t menuFontOfSize:m3 ? 16 : 14 weight:CLDMd() ? UIFontWeightRegular : m3 ? UIFontWeightBold : UIFontWeightMedium];   // Material: as any row's name
        l.textColor = m3 ? t.textPrimary : t.textMuted;
        [self addSubview:l];
        [_titles addObject:l];
        UILabel *vl = [UILabel new];   // 15.12 (the designer's menu): the value on the right, in the accent
        vl.font = CLDMd() ? [t menuFontOfSize:14 weight:UIFontWeightMedium] : [t menuFontOfSize:16 weight:UIFontWeightBold];
        vl.textColor = t.menuAccent;
        vl.textAlignment = NSTextAlignmentRight;
        vl.hidden = !m3;
        [self addSubview:vl];
        [_values addObject:vl];
        UISlider *sl = [UISlider new];
        sl.minimumValue = [sp[2] floatValue];
        sl.maximumValue = [sp[3] floatValue];
        id v = [CLDSettings.shared objectForKey:sp[1]];
        sl.value = [v respondsToSelector:@selector(floatValue)] ? [v floatValue] : 1;
        sl.minimumTrackTintColor = t.menuAccent;
        CLDStyleSlider(sl, t.surface);
        [sl addTarget:self action:@selector(moved:) forControlEvents:UIControlEventValueChanged];
        [sl addTarget:self action:@selector(done:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside];
        [self addSubview:sl];
        [_sliders addObject:sl];
    }
    [self label];
    self.bounds = CGRectMake(0, 0, 320, (seg ? 54 : 0) + sliders.count * 70);
    return self;
}
- (void)label {
    BOOL m3 = CLDDesignerLook();
    for (NSUInteger i = 0; i < _sliders.count; i++) {
        NSString *val = [NSString stringWithFormat:_specs[i][4], _sliders[i].value];
        _titles[i].text = m3 ? _specs[i][0] : [NSString stringWithFormat:@"%@: %@", _specs[i][0], val];
        _values[i].text = val;
    }
}
- (void)moved:(UISlider *)sl { [self label]; }
- (void)done:(UISlider *)sl {
    NSUInteger i = [_sliders indexOfObject:sl];
    if (i == NSNotFound) return;
    [CLDSettings.shared setObject:@(round(sl.value * 100) / 100) forKey:_specs[i][1]];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width, y = 0;
    if (_seg) { _seg.frame = CGRectMake(0, 0, W, 44); y = 54; }
    for (NSUInteger i = 0; i < _sliders.count; i++) {
        _titles[i].frame = CGRectMake(2, y, W * 0.65, 20);
        _values[i].frame = CGRectMake(W * 0.65, y, W * 0.35 - 2, 20);
        _sliders[i].frame = CGRectMake(0, y + 22, W, 40);
        y += 70;
    }
}
@end

static NSMutableSet<NSString *> *gFnOpen;   // functions whose settings are open under their row (kept across rebuilds)
UIImage *CLDMyAvatarNow(void (^ready)(UIImage *img));   // CLDM3Hook.x
UIImage *CLDKonataPicture(void);                         // CLDKonata.x

// 15.12: with the bar hidden (the designer's menu has its own round buttons) a swipe from the edge still goes back.
@interface CLDPopGate : NSObject <UIGestureRecognizerDelegate>
@property (nonatomic, weak) UINavigationController *nav;
@end
@implementation CLDPopGate
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g { return self.nav.viewControllers.count > 1; }
@end

// 23.12 (MOTION.md, «Смена раздела», the reference's Motion.navigate): the page leaves 28 pt back and out in 110 ms, the next
// one comes from 36 pt ahead in 340 ms, no row by itself. The next page is the open one as soon as the first is gone, so it
// takes touches while it still moves. The finger's own swipe back stays the system's.
@interface CLDSettingsViewController (Turn)
- (void)trailBehind:(CGFloat)side;
@end
@interface CLDPageTurn : NSObject <UINavigationControllerDelegate, UIViewControllerAnimatedTransitioning>
@property (nonatomic) BOOL back;
@end
@implementation CLDPageTurn
+ (void)on:(UINavigationController *)nav {
    static char key;
    CLDPageTurn *mine = objc_getAssociatedObject(nav, &key);
    BOOL want = CLDTheme.shared.design == CLDDesignMaterial;
    if (want && !mine) { mine = [CLDPageTurn new]; objc_setAssociatedObject(nav, &key, mine, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    if (want && !nav.delegate) nav.delegate = mine;
    else if (!want && mine && nav.delegate == mine) nav.delegate = nil;
}
static BOOL CLDSwiping(UINavigationController *nav) {
    UIGestureRecognizer *whole = [nav respondsToSelector:NSSelectorFromString(@"interactiveContentPopGestureRecognizer")]
        ? [nav valueForKey:@"interactiveContentPopGestureRecognizer"] : nil;   // iOS 26: from anywhere on the page
    for (UIGestureRecognizer *g in @[nav.interactivePopGestureRecognizer ?: (id)NSNull.null, whole ?: (id)NSNull.null])
        if ([g isKindOfClass:UIGestureRecognizer.class] && (g.state == UIGestureRecognizerStateBegan || g.state == UIGestureRecognizerStateChanged)) return YES;
    return NO;
}
- (id<UIViewControllerAnimatedTransitioning>)navigationController:(UINavigationController *)nav animationControllerForOperation:(UINavigationControllerOperation)op
                                               fromViewController:(__unused UIViewController *)from toViewController:(__unused UIViewController *)to {
    if (op == UINavigationControllerOperationNone || CLDSwiping(nav)) return nil;
    self.back = op == UINavigationControllerOperationPop;
    return self;
}
- (NSTimeInterval)transitionDuration:(__unused id<UIViewControllerContextTransitioning>)c { return CLDMenuCalm() ? 0 : 0.11; }
- (void)animateTransition:(id<UIViewControllerContextTransitioning>)c {
    UIView *from = [c viewForKey:UITransitionContextFromViewKey], *to = [c viewForKey:UITransitionContextToViewKey];
    UIViewController *next = [c viewControllerForKey:UITransitionContextToViewControllerKey];
    CGFloat d = self.back ? -1 : 1;
    to.frame = [c finalFrameForViewController:next];
    to.alpha = 0;
    [c.containerView insertSubview:to belowSubview:from];
    void (^swap)(void) = ^{
        from.transform = CGAffineTransformIdentity;
        from.alpha = 1;
        to.alpha = 1;
        BOOL gone = !c.transitionWasCancelled;
        [c completeTransition:gone];
        if (!gone || CLDMenuCalm()) return;
        // on the layer, over a page that already stands in its place: the finger may take it back at once
        CASpringAnimation *x = [CASpringAnimation animationWithKeyPath:@"transform.translation.x"], *a = [CASpringAnimation animationWithKeyPath:@"opacity"];
        x.stiffness = 380; x.damping = 2 * 0.8 * sqrt(380);   // CLDSpringDefault
        a.stiffness = 800; a.damping = 2 * sqrt(800);         // CLDSpringSlowEffect
        x.fromValue = @(36 * d); x.toValue = @0; x.duration = x.settlingDuration;
        a.fromValue = @0; a.toValue = @1; a.duration = a.settlingDuration;
        [to.layer addAnimation:x forKey:@"cld.turn"];
        [to.layer addAnimation:a forKey:@"cld.turnInk"];
        if ([next isKindOfClass:CLDSettingsViewController.class]) [(CLDSettingsViewController *)next trailBehind:d];
    };
    if (CLDMenuCalm()) { swap(); return; }
    UIViewPropertyAnimator *out = [[UIViewPropertyAnimator alloc] initWithDuration:0.11 timingParameters:CLDCurveTiming(CLDCurveIn)];
    [out addAnimations:^{ from.transform = CGAffineTransformMakeTranslation(-28 * d, 0); from.alpha = 0; }];
    [out addCompletion:^(__unused UIViewAnimatingPosition p) { swap(); }];
    [out startAnimation];
}
@end

// 15.12: the «Конаты» tile — three of them bobbing over a wave
@interface CLDKonataArt : UIView
// 19.12, 2.1.168 (owner, Saved 332172: «раздел смешнявок в главном меню — как в эталоне, 1 заметный элемент»): one big konata
// at the tile's right edge, standing on its foot, facing the name (the reference's wide «Развлечения» tile)
@property (nonatomic) BOOL single;
@end
@implementation CLDKonataArt {
    NSArray<UIImageView *> *_ks;
    CAShapeLayer *_wave;
    CGRect _keepOut;
}
- (instancetype)initWithFrame:(CGRect)f {
    if (!(self = [super initWithFrame:f])) return nil;
    UIImage *img = CLDKonataPicture();
    NSMutableArray *ks = [NSMutableArray array];
    for (int i = 0; i < 3; i++) {
        UIImageView *k = [[UIImageView alloc] initWithImage:img];
        k.contentMode = UIViewContentModeScaleAspectFit;
        [self addSubview:k];
        [ks addObject:k];
    }
    _ks = ks;
    _wave = [CAShapeLayer layer];
    _wave.fillColor = UIColor.clearColor.CGColor;
    _wave.lineWidth = 2.5;
    _wave.lineCap = kCALineCapRound;
    [self.layer addSublayer:_wave];
    _keepOut = CGRectNull;
    return self;
}
- (void)setKeepOut:(CGRect)r { _keepOut = r; [self setNeedsLayout]; }
- (void)setSingle:(BOOL)single {
    _single = single;
    for (NSUInteger i = 1; i < _ks.count; i++) _ks[i].hidden = single;
    _wave.hidden = single;
    [self setNeedsLayout];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width, H = self.bounds.size.height;
    if (_single) {
        UIImageView *k = _ks.firstObject;
        CGSize s = k.image.size;
        CGFloat h = MIN(56, H - 16), w = s.height > 1 ? MIN(78, h * s.width / s.height) : h;
        k.bounds = CGRectMake(0, 0, w, h);
        k.center = CGPointMake(W - 16 - w / 2, H - 8 - h / 2);
        k.transform = CGAffineTransformMakeScale(-1, 1);
        return;
    }
    CGFloat sizes[3] = { 26, 32, 28 };
    CGPoint at[3] = { CGPointMake(W * 0.18, H * 0.22), CGPointMake(W * 0.46, H * 0.50), CGPointMake(W * 0.72, H * 0.16) };
    CGFloat y = H * 0.70;
    // 19.12, 2.1.164 (owner: «переключатель перекрывает конату»): on a tile with a switch the three stand in the free part
    // of its row, on a wave right under it, above the words
    CGRect ko = _keepOut;
    if (!CGRectIsNull(ko) && !CGRectIsEmpty(ko)) {
        BOOL swRight = CGRectGetMidX(ko) > W / 2;
        CGFloat x0 = swRight ? 10 : CGRectGetMaxX(ko) + 8, x1 = swRight ? CGRectGetMinX(ko) - 8 : W - 10;
        CGFloat span = MAX(40, x1 - x0), ground = CGRectGetMaxY(ko) + 2;
        sizes[0] = 24; sizes[1] = 28; sizes[2] = 24;
        for (int i = 0; i < 3; i++) at[i] = CGPointMake(x0 + span * (0.17 + 0.33 * i), ground - sizes[i] / 2);
        y = ground + 4;
    }
    for (int i = 0; i < 3; i++) { _ks[i].bounds = CGRectMake(0, 0, sizes[i], sizes[i]); _ks[i].center = at[i]; }
    UIBezierPath *p = [UIBezierPath bezierPath];
    [p moveToPoint:CGPointMake(0, y)];
    for (CGFloat x = 0; x <= W; x += 3) [p addLineToPoint:CGPointMake(x, y + 3 * sin(x / 22 * 2 * M_PI))];
    _wave.path = p.CGPath;
    _wave.strokeColor = [CLDTheme.shared.menuAccent colorWithAlphaComponent:0.9].CGColor;
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (!self.window || CLDMenuCalm()) return;
    for (NSUInteger i = 0; i < _ks.count; i++) {
        if ([_ks[i].layer animationForKey:@"cld.bob"]) continue;
        CABasicAnimation *b = [CABasicAnimation animationWithKeyPath:@"transform.translation.y"];
        b.fromValue = @0; b.toValue = @(-5 - (CGFloat)i * 1.5);
        b.duration = 0.9 + i * 0.25;
        b.autoreverses = YES;
        b.repeatCount = HUGE_VALF;
        b.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        b.beginTime = CACurrentMediaTime() + i * 0.2;
        [_ks[i].layer addAnimation:b forKey:@"cld.bob"];
    }
}
@end

NSArray<NSString *> *CLDNickFontIDs(void);              // CLDNickFont.m
NSArray<NSString *> *CLDNickFontIDsAllowed(void);
NSString *CLDNickFontName(NSString *fid);
UIFont *CLDNickFont(NSString *fid, CGFloat size);
CGFloat CLDNickFontScale(NSString *fid);
BOOL CLDNickFontAllowed(void);
// 2.1.138 (outside report on 2.3.1, Saved 321538 №3): an imported «comments.bg» may be a number; only a file name counts.
static BOOL CLDCommentBGIsSet(void) {
    id v = [CLDSettings.shared objectForKey:@"comments.bg"];
    return [v isKindOfClass:NSString.class] && [(NSString *)v length] > 0;
}

// A height that grows with the menu's text (Dynamic Type), never shrinks.
static CGFloat CLDHigh(CGFloat h) { return round(h * MAX(1, CLDMenuTextScale())); }

@implementation CLDSettingsViewController {
    NSLayoutConstraint *_sideLeft, *_sideRight;   // the list's side margins: 15 in Material 3, 16 in the others
    BOOL _didAnimateEntrance;   // entrance stagger runs once per presentation
    BOOL _askedVerify;          // 2.1.40: «Мои бейджи» asked to verify the account once per opening
    CFTimeInterval _entranceAt;  // 2.1.34: when the stagger started
    CLDGlassPlate *_searchGlass; // 2.1.48: the floating search's glass (Liquid Glass)
    NSInteger _badgeTab;         // 2.1.48: «Мои бейджи» page: 0 mine, 1 how to get, -1 not chosen yet
    BOOL _rebuildPending;       // 2.1.34: a rebuild waits for the stagger to finish
    NSMutableArray<NSString *> *_tiles;   // home: the sections met during a build, in order
    NSString *_materialAdmin;             // 22.12: the owner's section, a line of the Material home's foot
    NSMutableDictionary<NSString *, CLDRowView *> *_pinRows;      // 2.1.4: every row of this build by title
    NSMutableDictionary<NSString *, NSString *> *_pinSections;    // … and the section it is in
    BOOL _wasSearching;
    CGPoint _searchFrom;        // where the list was before the search
    UIView *_searchBar;         // 19.12: the Material home's search, a pill in the list (kept across rebuilds)
    UIButton *_searchGo;        // 21.12: «Поиск» / «Очистить» in it (the reference heroSearch)
    __weak UIView *_heroView;   // 21.12: the home's hero, for the floating capsule
    __weak CLDHeroHeader *_heroHeader;   // 22.12: the sky that grows with a pull
    UIControl *_dock;           // 21.12 (the reference buildDock): the SkyTok capsule once the hero has scrolled away
    UILabel *_barTitle;         // 23.12: Material 3 — the page's name between the round buttons
    UIView *_topScrim;          // 22.12: the page's colour under the status bar (and the floating buttons) once the list moves
    BOOL _dockShown;
    NSString *_searchAsked;     // 21.12: the query that was searched — what is typed is not searched until «Поиск»
    UILabel *_searchNone;       // 21.12: «Ничего не найдено»
    BOOL _searchOpen;
    BOOL _animateRebuilds;      // crossfade value-change rebuilds, not the first build
    BOOL _pickingSettings;      // the open document picker is for «Импорт настроек», not a font
    BOOL _pickingEmoji;         // … or for «Шрифт эмодзи» → «Свой файл»
    CLDTileGrid *_grid;         // 0.70: the section tiles (drag to reorder, resize)
    UIBarButtonItem *_rightBeforeEditing;
    BOOL _menuPressAdded;
    NSMutableDictionary<NSString *, CLDRowView *> *_mdRows;   // 23.12: a Material 3 page's rows by name (mdNoteRows:)
    NSMutableSet<NSString *> *_mdOwn, *_mdMade;               // … the page's own among them; the ones made for its plan
    BOOL _mdWhole;                                            // the frame draws the function's page whole
    NSString *_mdGiving;                                      // what a gift brings («Пожертвования»)
}

- (void)viewDidLoad {
    [super viewDidLoad];
    CLDRestartSnapshot();
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(restartSettingsChanged:) name:CLDSettingsDidChangeNotification object:nil];
    if (!self.page) [CLDTileGrid resetEditing];
    self.title = self.page ? @"" : CLDL(@"Настройки мода");   // a page has its own big title
    self.navigationController.view.backgroundColor = CLDTheme.shared.bg;   // no white strip under the list
    // 0.84: the user's own server entry changed (nick colour, frame…): the rows that show it redraw.
    __weak typeof(self) wself = self;
    // 2.1.34 (owner: «в меню мода пропало появление разделов»): opening the menu fetches the user's own server entry, and its
    // first «changed» always rebuilt the page — before the cards' entrance had played, so the new cards just stood there.
    // The entry as it is now is the starting point (only a real change rebuilds), and a rebuild that comes while the
    // cards are still coming in waits for them (then crossfades).
    objc_setAssociatedObject(self, @selector(viewDidLoad), [CLDSocialMe([CLDRegistry.shared currentUID]) description] ?: @"", OBJC_ASSOCIATION_COPY_NONATOMIC);
    [NSNotificationCenter.defaultCenter addObserverForName:@"CLDSocialChanged" object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) {
        typeof(self) me = wself;
        if (!me || !me.view.window) return;
        NSString *sig = [CLDSocialMe([CLDRegistry.shared currentUID]) description] ?: @"";
        if ([sig isEqualToString:objc_getAssociatedObject(me, @selector(viewDidLoad)) ?: @""]) return;
        objc_setAssociatedObject(me, @selector(viewDidLoad), sig, OBJC_ASSOCIATION_COPY_NONATOMIC);
        [me rebuildAfterEntrance];
    }];

    // Presented modally (two-finger tap / no host nav) → give it a Close button.
    if (self.navigationController.viewControllers.firstObject == self) {
        self.navigationItem.leftBarButtonItem =
            [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose
                                                          target:self action:@selector(cldClose)];
    }

    self.glow = [CAGradientLayer layer];
    self.glow.name = @"cld.glow";   // the mod's own: the accent hooks leave its colours alone
    self.glow.startPoint = CGPointMake(0.5, 0);
    self.glow.endPoint = CGPointMake(0.5, 0.55);
    [self.view.layer addSublayer:self.glow];

    _badgeTab = -1;
    self.search = [UISearchTextField new];
    self.search.placeholder = CLDL(@"Поиск по настройкам");
    self.search.translatesAutoresizingMaskIntoConstraints = NO;
    self.search.returnKeyType = UIReturnKeySearch;
    self.search.autocorrectionType = UITextAutocorrectionTypeNo;
    self.search.clearButtonMode = UITextFieldViewModeWhileEditing;
    [self.search addTarget:self action:@selector(searchChanged) forControlEvents:UIControlEventEditingChanged];
    [self.search addTarget:self action:@selector(searchDone) forControlEvents:UIControlEventEditingDidEndOnExit];
    [self.view addSubview:self.search];
    self.search.hidden = self.page != nil;   // the search lives on the home screen only
    // 15.12 (the designer's menu): on the home screen the search opens from the header's round button
    if (!self.page && [self designerLayout]) self.search.hidden = YES;
    [self.search addTarget:self action:@selector(searchEnded) forControlEvents:UIControlEventEditingDidEnd];

    self.scroll = [[CLDTouchScroll alloc] init];
    self.scroll.translatesAutoresizingMaskIntoConstraints = NO;
    self.scroll.alwaysBounceVertical = YES;
    self.scroll.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    self.scroll.delegate = self;
    [self.view addSubview:self.scroll];

    self.stack = [[UIStackView alloc] init];
    self.stack.axis = UILayoutConstraintAxisVertical;
    self.stack.spacing = 24;
    self.stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.scroll addSubview:self.stack];

    UILayoutGuide *cg = self.scroll.contentLayoutGuide, *fg = self.scroll.frameLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [self.search.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:8],
        [self.search.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16],
        [self.search.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
        [self.search.heightAnchor constraintEqualToConstant:self.page ? 0 : 48],
        // 2.1.48 (owner: «сверху поиск должен быть плавающим, без фона сзади»): on the home screen the list runs under the
        // search (its inset keeps the first card below it), the bar above stays see-through
        self.page ? [self.scroll.topAnchor constraintEqualToAnchor:self.search.bottomAnchor] : [self.scroll.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [self.scroll.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [self.scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],

        [self.stack.topAnchor constraintEqualToAnchor:cg.topAnchor constant:18],
        [self.stack.bottomAnchor constraintEqualToAnchor:cg.bottomAnchor constant:-40],
        _sideLeft = [self.stack.leadingAnchor constraintEqualToAnchor:fg.leadingAnchor constant:16],
        _sideRight = [self.stack.trailingAnchor constraintEqualToAnchor:fg.trailingAnchor constant:-16],
    ]];

    if (!self.page) {
        self.scroll.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
        _searchGlass = [[CLDGlassPlate alloc] initWithGroup:@"cld.menu.glass"];
        _searchGlass.radius = 24;
        _searchGlass.depth = 0.7;          // 22.12: the example's search capsule
        _searchGlass.glassShadow = YES;
        _searchGlass.hidden = self.search.hidden;
        [self.view insertSubview:_searchGlass belowSubview:self.search];
        [self.view bringSubviewToFront:_searchGlass];
        [self.view bringSubviewToFront:self.search];
    }

    [self rebuild];
    [self applyChrome];
    CLDHostThemeWatch();
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(hostThemeChanged:) name:CLDHostThemeDidChangeNotification object:nil];
}
// 22.12 (the owner's design package): Material 3 follows the theme TikTok shows. The open page is built again in the new
// theme where it stands; a page with a field being typed in is repainted instead, so the words and the caret stay.
static BOOL CLDFieldIn(UIView *v, UIView *except) {   // a field with the caret somewhere under v
    if (v == except) return NO;
    if (v.isFirstResponder) return YES;
    for (UIView *s in v.subviews) if (CLDFieldIn(s, except)) return YES;
    return NO;
}
// 24.12: how far the list is scrolled from its top, and the same place after a rebuild. The bare offset put back over a room at
// the top that had grown meanwhile (Nothing's header, a first layout that came later) left the header under the status bar.
- (CGFloat)scrolledIn { return self.scroll.contentOffset.y + self.scroll.adjustedContentInset.top; }
- (void)scrollBackTo:(CGFloat)into {
    CGFloat top = -self.scroll.adjustedContentInset.top,
            foot = MAX(top, self.scroll.contentSize.height + self.scroll.adjustedContentInset.bottom - self.scroll.bounds.size.height);
    [self.scroll setContentOffset:CGPointMake(self.scroll.contentOffset.x, MIN(foot, MAX(top, top + into))) animated:NO];
}
- (void)hostThemeChanged:(NSNotification *)n {
    BOOL wasLight = [n.userInfo[@"wasLight"] boolValue];
    CGFloat into = [self scrolledIn];
    self.navigationController.view.backgroundColor = CLDTheme.shared.bg;
    [self applyChrome];
    if (CLDFieldIn(self.stack, _searchBar)) CLDRepaintRoles(self.stack, wasLight);
    else {
        BOOL fades = _animateRebuilds;
        _animateRebuilds = NO;
        if (_searchBar) CLDRepaintRoles(_searchBar, wasLight);
        [self rebuild];
        _animateRebuilds = fades;
    }
    [self.view layoutIfNeeded];
    [self scrollBackTo:into];
}

- (void)placeSides {
    CGFloat side = CLDPageSide(self.view.bounds.size.width, 16);
    if (_sideLeft.constant == side) return;
    _sideLeft.constant = side;
    _sideRight.constant = -side;
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (_dockShown) [self updateDock:NO];
    self.glow.frame = self.view.bounds;
    [self placeSides];
    if (!self.page) {
        // 19.12: the list's search scrolls with the list; over the results (no header) the list starts under the status bar
        // 24.12 (Saved 338142, 338143: «сверху … перекрывают кнопки и ник именно в теме nothing»): the home with its own header has
        // its search in the list from the start, also before it was opened once (the field still lay, hidden, on the page, and
        // Nothing's header went under the clock and the Dynamic Island)
        BOOL inList = self.search.superview != self.view || [self searchInList];
        CGFloat top = inList ? ([self mdHero] || ([self designerHome] && CLDDesignerLook()) ? 0 : self.view.safeAreaInsets.top + 8)
                             : self.search.hidden ? 0 : CGRectGetMaxY(self.search.frame) + 4,
                bottom = self.view.safeAreaInsets.bottom + [objc_getAssociatedObject(self, &kRestartExtraKey) doubleValue];
        UIEdgeInsets in = UIEdgeInsetsMake(top, 0, bottom, 0);
        if (!UIEdgeInsetsEqualToEdgeInsets(self.scroll.contentInset, in)) {
            BOOL atTop = self.scroll.contentOffset.y <= -self.scroll.contentInset.top + 1;
            self.scroll.contentInset = in;
            self.scroll.verticalScrollIndicatorInsets = in;
            if (atTop) self.scroll.contentOffset = CGPointMake(0, -top);
        }
        if (!inList && !CGRectEqualToRect(_searchGlass.frame, self.search.frame)) _searchGlass.frame = self.search.frame;
        if (inList) _searchGlass.hidden = YES;   // 22.12: the field lives in the list — its floating glass is not needed
    }
    [self updateTopScrim];
}

- (void)rebuildAfterEntrance {
    CFTimeInterval left = _didAnimateEntrance ? 0.9 - (CACurrentMediaTime() - _entranceAt) : 0.9;
    if (left <= 0) { [self rebuild]; return; }
    if (_rebuildPending) return;
    _rebuildPending = YES;
    __weak typeof(self) ws = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(left * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        typeof(self) me = ws;
        if (!me) return;
        me->_rebuildPending = NO;
        if (me.view.window) [me rebuild];
    });
}

// Entrance: cards fade + rise in a short stagger, once per presentation.
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    UINavigationController *ownNav = [self.navigationController.viewControllers.firstObject isKindOfClass:CLDSettingsViewController.class] ? self.navigationController : nil;
    if (ownNav) {
        BOOL m3 = [self designerLayout];   // 21.12: the glass home has its own header too (PNG 07)
        if (ownNav.navigationBarHidden != m3) [ownNav setNavigationBarHidden:m3 animated:animated];
        if (m3 && !self.popGate) { self.popGate = [CLDPopGate new]; self.popGate.nav = ownNav; }
        if (m3) ownNav.interactivePopGestureRecognizer.delegate = self.popGate;
        [CLDPageTurn on:ownNav];
    }
    // Back from a section page: the tiles / values may have changed there.
    if (_didAnimateEntrance) { if (self.isMovingToParentViewController == NO) [self rebuild]; return; }
    BOOL pushedPage = self.navigationController.viewControllers.firstObject != self;
    BOOL likeRef = CLDTheme.shared.design == CLDDesignMaterial && !pushedPage;
    if (pushedPage && CLDTheme.shared.design == CLDDesignMaterial) {   // 23.12: the page comes whole (CLDPageTurn)
        _didAnimateEntrance = _animateRebuilds = YES;
        _entranceAt = CACurrentMediaTime();
        return;
    }
    if (likeRef && [CLDMenuTurn growsOutOfRow:self.navigationController]) {   // 25.12: the menu grows out of TikTok's row, whole
        _didAnimateEntrance = _animateRebuilds = YES;
        _entranceAt = CACurrentMediaTime();
        return;
    }
    for (UIView *v in self.stack.arrangedSubviews) {
        if (likeRef) {   // 22.12 (the reference's rise): the hero stands, the rest comes up 14 pt
            if (v == self.stack.arrangedSubviews.firstObject) continue;
            v.alpha = 0;
            v.transform = CGAffineTransformMakeTranslation(0, 14);
            continue;
        }
        v.alpha = 0;
        v.transform = pushedPage ? CGAffineTransformScale(CGAffineTransformMakeTranslation(0, 14), 0.97, 0.97)
                                 : CGAffineTransformScale(CGAffineTransformMakeTranslation(0, 26), 0.94, 0.94);
    }
    {   // with the push or the opening, not after it
        __weak typeof(self) ws = self;
        dispatch_async(dispatch_get_main_queue(), ^{ [ws runEntrance]; });
    }
}

// 2.1.19 (owner: «когда зажимаешь в меню мода для изменения порядка разделов, и потом выходишь из меню, этот режим
// остается включенным»): leaving the menu ends the tiles' editing; a menu opened anew starts without it.
- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    if (gDesignPending && (self.navigationController.isBeingDismissed || self.isBeingDismissed)) {   // 18.12: the menu closes
        gDesignPending = NO;
        UIViewController *under = self.navigationController.presentingViewController ?: self.presentingViewController;
        @try { CLDRelayoutWindowNow(under.view.window); } @catch (NSException *e) { CLDLog(@"design: relayout failed %@", e.reason); }
    }
    UINavigationController *nav = self.navigationController;
    UIViewController *next = nav.topViewController;
    if (nav.navigationBarHidden && next != self && ![next isKindOfClass:CLDSettingsViewController.class] && !CLDM3IsPage(next))
        [nav setNavigationBarHidden:NO animated:animated];   // 15.12: the admin screen and others keep their bar
    if (_grid.editing) [_grid setEditing:NO animated:NO];
    else if (!self.page && [CLDTileGrid editingNow]) [CLDTileGrid resetEditing];
}

// 2.1.64 (owner: «меню мода остаётся в разделе «Входящие», если открыть его там, а потом выйти в другую вкладку»): the
// floating tab bar stays above the menu; a tab chosen meanwhile hid the menu with the tab, and it waited there. A menu
// page that leaves the screen while it is still the top of its own stack, with nothing of its own over it and its stack
// not on its way out, was taken away by something else: the whole menu closes.
- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    UINavigationController *nav = self.navigationController;
    if (!nav || nav.topViewController != self || nav.isBeingDismissed || nav.isMovingFromParentViewController || self.isMovingFromParentViewController) return;
    if (self.presentedViewController || nav.presentedViewController || !nav.presentingViewController) return;
    __weak UINavigationController *wn = nav;
    dispatch_async(dispatch_get_main_queue(), ^{
        UINavigationController *n = wn;
        if (!n || n.view.window || n.presentedViewController || !n.presentingViewController) return;
        CLDLog(@"settings: the menu was hidden by a tab switch, closing it");
        [n.presentingViewController dismissViewControllerAnimated:NO completion:nil];
    });
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self updateRestartBar];
    // 2.1.40 «Верификация аккаунта»: «Мои бейджи» (nick colour, gradients, badges) is where the account's own look is
    // changed; an account not verified on this phone is asked to verify as soon as the page opens (once per opening).
    // 2.1.47: someone with no badges only reads how to get them there: not asked
    NSString *meUID = [CLDRegistry.shared currentUID];
    if ([self.page isEqualToString:CLDL(@"Мои бейджи")] && !_askedVerify && !CLDVerifyIsVerified() && meUID
        && [CLDRegistry.shared badgeDefsForUID:meUID].count) {
        _askedVerify = YES;
        __weak typeof(self) ws = self;
        CLDVerifyProbe(^(BOOL available) {
            CLDSettingsViewController *s = ws;
            if (!available || !s.view.window || s.presentedViewController) return;
            CLDVerifyPresent(s, ^(__unused BOOL v) { [ws rebuild]; });
        });
    }
    [self runEntrance];
    [self goToStart];
}

// 2.1.48 (owner: «анимации перехода на другой раздел сделай плавнее и чуть быстрее»): a section's cards came in only after
// the push had finished (the page slid in empty), each half a second with a long stagger. They now rise together with the
// push itself, shorter, closer together and with less travel.
- (void)runEntrance {
    if (_didAnimateEntrance) return;
    _didAnimateEntrance = YES;
    _entranceAt = CACurrentMediaTime();
    BOOL pushed = self.navigationController.viewControllers.firstObject != self;
    if (CLDTheme.shared.design == CLDDesignMaterial && !pushed) {
        BOOL calm = CLDMenuCalm();
        [self.stack.arrangedSubviews enumerateObjectsUsingBlock:^(UIView *v, NSUInteger i, __unused BOOL *stop) {
            if (!i) return;
            if (calm) { v.alpha = 1; v.transform = CGAffineTransformIdentity; return; }
            NSTimeInterval wait = 0.025 * MIN(i, 8);
            UIViewPropertyAnimator *a = [[UIViewPropertyAnimator alloc] initWithDuration:0 timingParameters:CLDSpringTiming(CLDSpringDefault, CGVectorMake(0, 0))],
                                   *b = [[UIViewPropertyAnimator alloc] initWithDuration:0 timingParameters:CLDSpringTiming(CLDSpringSlowEffect, CGVectorMake(0, 0))];
            [a addAnimations:^{ v.transform = CGAffineTransformIdentity; }];
            [b addAnimations:^{ v.alpha = 1; }];
            [a startAnimationAfterDelay:wait];
            [b startAnimationAfterDelay:wait];
        }];
        _animateRebuilds = YES;
        return;
    }
    [self.stack.arrangedSubviews enumerateObjectsUsingBlock:^(UIView *v, NSUInteger i, __unused BOOL *stop) {
        [UIView animateWithDuration:pushed ? 0.42 : 0.5 delay:MIN(i * (pushed ? 0.022 : 0.04), pushed ? 0.18 : 0.5)
             usingSpringWithDamping:pushed ? 0.92 : 0.86 initialSpringVelocity:0.2
                            options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction animations:^{
            v.alpha = 1;
            v.transform = CGAffineTransformIdentity;
        } completion:nil];
    }];
    _animateRebuilds = YES;   // from here, value changes crossfade instead of snapping
}

// 2.1.19: the download quality choices (CLDDownloader reads the same keys).
static NSArray<NSString *> *CLDDownloadChoices(NSString *key) {
    if ([key isEqualToString:@"download.res"]) return @[CLDL(@"Максимальное"), @"1080p", @"720p", @"540p"];
    if ([key isEqualToString:@"download.fps"]) return @[CLDL(@"Как в видео"), CLDL(@"60 кадров, если есть"), CLDL(@"30 кадров")];
    return @[CLDL(@"Максимальный"), CLDL(@"Средний"), CLDL(@"Экономный")];
}
__attribute__((unused)) static NSString *CLDDownloadChoiceName(NSString *key, NSInteger i) {
    NSArray *c = CLDDownloadChoices(key);
    return c[(NSUInteger)MAX(0, MIN((NSInteger)c.count - 1, i))];
}

#pragma mark - Naming

// 2.1.4: «Графит» sits before «Свой цвет…» in the list; the list index → accent goes through this table.
static const CLDAccent kAccentOrder[] = { CLDAccentGreen, CLDAccentPurple, CLDAccentBlue, CLDAccentAmber, CLDAccentCloud, CLDAccentGraphite, CLDAccentCustom };
static NSInteger CLDAccentRow(CLDAccent a) {
    for (NSInteger i = 0; i < (NSInteger)(sizeof kAccentOrder / sizeof kAccentOrder[0]); i++) if (kAccentOrder[i] == a) return i;
    return -1;
}
- (NSArray<NSString *> *)accentNames {
    return @[CLDL(@"Зелёный"), CLDL(@"Фиолетовый"), CLDL(@"Синий"), CLDL(@"Янтарный"), CLDL(@"Облако"), CLDL(@"Графит"), CLDL(@"Свой цвет…")];
}
- (NSArray<UIColor *> *)accentSwatches {
    UIColor *custom = [self colorForKey:@"accent.custom"] ?: [CLDTheme colorFromHex:0xFFFFFF];
    return @[[CLDTheme colorFromHex:0xA7E8B0], [CLDTheme colorFromHex:0xD9C2F0], [CLDTheme colorFromHex:0xA9D7F0],
             [CLDTheme colorFromHex:0xE8CE9A], [CLDTheme colorFromHex:0x6F9FF4], [CLDTheme colorFromHex:0x5E6168], custom];
}
- (UIColor *)colorForKey:(NSString *)key {
    if ([key isEqualToString:@"_nickColor"]) {
        NSString *c = CLDSocialMe([CLDRegistry.shared currentUID])[@"color"];
        return [c isKindOfClass:NSString.class] && c.length == 7 ? [CLDTheme colorFromHex:(uint32_t)strtoul(c.UTF8String + 1, NULL, 16)] : nil;
    }
    id v = [CLDSettings.shared objectForKey:key];
    unsigned hex = 0;
    if (![v isKindOfClass:NSString.class] || [(NSString *)v length] != 6 || ![[NSScanner scannerWithString:v] scanHexInt:&hex]) return nil;
    return [CLDTheme colorFromHex:hex];
}
- (NSArray<NSString *> *)borderColorNames { return @[CLDL(@"Чёрный"), CLDL(@"Белый"), CLDL(@"Акцент"), CLDL(@"Свой цвет…")]; }
- (NSString *)borderColorName {
    NSString *h = [CLDSettings.shared objectForKey:@"avatar.borderColor"];
    if (![h isKindOfClass:NSString.class] || [h isEqualToString:@"000000"]) return @"Чёрный";
    if ([h isEqualToString:@"FFFFFF"]) return @"Белый";
    return CLDL(@"Свой");
}

// System colour wheel/grid/sliders; the pick is saved when the picker closes, so
// dragging through colours doesn't flood every module with change notifications.
- (void)pickColorForKey:(NSString *)key title:(NSString *)title {
    // 2.1.26 (owner: «сделай красивее кастомные пикеры цветов везде»): the mod's own colour window (CLDColorPicker); the
    // pick is saved by the same code the system picker's «Готово» ran.
    self.pickingColorKey = key;
    self.pickedColor = nil;
    __weak typeof(self) ws = self;
    [CLDColorPicker showWithTitle:title initial:[self colorForKey:key] ?: CLDTheme.shared.menuAccent onPick:^(UIColor *c) {
        typeof(self) me = ws;
        if (!me) return;
        me.pickedColor = nil;
        [me savePickedColor:c];
    } onCancel:^{ ws.pickingColorKey = nil; }];
}
- (void)systemPickColorForKey:(NSString *)key title:(NSString *)title {
    UIColorPickerViewController *p = [UIColorPickerViewController new];
    p.delegate = self;
    p.title = title;
    p.supportsAlpha = NO;
    p.selectedColor = [self colorForKey:key] ?: CLDTheme.shared.menuAccent;
    self.pickingColorKey = key;
    self.pickedColor = nil;
    [self presentWhenFree:p tries:0];
    // A swipe down closes the picker without «Готово» on some iOS versions: that is a finish too.
    p.presentationController.delegate = (id<UIAdaptivePresentationControllerDelegate>)self;
}
- (void)presentationControllerDidDismiss:(UIPresentationController *)pc {
    if ([pc.presentedViewController isKindOfClass:UIColorPickerViewController.class])
        [self colorPickerViewControllerDidFinish:(UIColorPickerViewController *)pc.presentedViewController];
}
- (void)colorPickerViewController:(UIColorPickerViewController *)vc didSelectColor:(UIColor *)color continuously:(BOOL)continuously API_AVAILABLE(ios(15.0)) {
    if (!continuously) self.pickedColor = color;
}
// The picker hands colours in Display P3 / extended sRGB; the hex is taken in plain sRGB, so the saved colour is the one
// that was seen (a P3 colour read as sRGB components could come out clamped into another one).
static NSString *CLDHexOfColor(UIColor *c) {
    if (!c) return nil;
    CGColorSpaceRef srgb = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGColorRef m = srgb ? CGColorCreateCopyByMatchingToColorSpace(srgb, kCGRenderingIntentDefault, c.CGColor, NULL) : NULL;
    if (srgb) CGColorSpaceRelease(srgb);
    CGFloat r = 0, g = 0, b = 0, a = 1;
    if (m) {
        const CGFloat *p = CGColorGetComponents(m);
        size_t n = CGColorGetNumberOfComponents(m);
        r = p[0]; g = n >= 3 ? p[1] : p[0]; b = n >= 3 ? p[2] : p[0];
        CGColorRelease(m);
    } else if (![c getRed:&r green:&g blue:&b alpha:&a]) return nil;
    return [NSString stringWithFormat:@"%02lX%02lX%02lX", lround(MIN(MAX(r, 0), 1) * 255), lround(MIN(MAX(g, 0), 1) * 255), lround(MIN(MAX(b, 0), 1) * 255)];
}

// Our sheets close with their own animation after the pick callback; present once the
// previous one is really gone (bounded: ~2 s).
- (void)presentWhenFree:(UIViewController *)vc tries:(int)n {
    [CLDPickerHost present:vc from:self];
}
- (void)colorPickerViewControllerDidFinish:(UIColorPickerViewController *)vc {
    [self savePickedColor:self.pickedColor ?: vc.selectedColor];
}
// What a colour window gave is saved under the key it was opened for (the mod's own window and the system one).
- (void)savePickedColor:(UIColor *)picked {
    NSString *key = self.pickingColorKey;
    self.pickingColorKey = nil;
    NSString *hex = key ? CLDHexOfColor(picked) : nil;
    self.pickedColor = nil;
    if (!hex) return;
    if ([key isEqualToString:@"_ownerGrad"]) {   // 2.1.29: the creator badge's two colours
        if (!self.gradFirst) {
            self.gradFirst = [@"#" stringByAppendingString:hex];
            __weak typeof(self) ws = self;
            // 18.12 (owner, Saved 326749: «градиент своего значка не ставится»): a fixed 0.4 s; the first colour window was
            // often still closing, the second one never opened and nothing was sent. It waits for the window to go now.
            [ws whenNoSheet:^{ [ws pickColorForKey:@"_ownerGrad" title:CLDL(@"Второй цвет градиента")]; } tries:0];
            return;
        }
        NSArray *grad = @[self.gradFirst, [@"#" stringByAppendingString:hex]];
        self.gradFirst = nil;
        __weak typeof(self) ws = self;
        CLDSocialPublishMe(@{@"ownerGrad": grad}, ^(BOOL ok, NSString *msg) { [ws socialDone:ok msg:msg]; });
        return;
    }
    if ([key isEqualToString:@"_badgeGrad"] && self.gradBadge) {   // 2.1.4: the custom badge's own gradient
        if (!self.gradFirst) {
            self.gradFirst = [@"#" stringByAppendingString:hex];
            __weak typeof(self) ws = self;
            [ws whenNoSheet:^{ [ws pickColorForKey:@"_badgeGrad" title:CLDL(@"Второй цвет градиента")]; } tries:0];   // 18.12, as above
            return;
        }
        CLDBadgeDef *d = self.gradBadge;
        NSArray *grad = @[self.gradFirst, [@"#" stringByAppendingString:hex]];
        self.gradBadge = nil; self.gradFirst = nil;
        __weak typeof(self) ws = self;
        CLDSocialPublishMe(@{@"custom": @{d.bid: @{@"title": d.title ?: @"", @"desc": d.desc ?: @"", @"grad": grad}}},
                           ^(BOOL ok, NSString *msg) { [ws socialDone:ok msg:msg]; });
        return;
    }
    if ([key isEqualToString:@"_nickColor"]) {   // the nick colour lives on the badges server
        __weak typeof(self) ws = self;
        [CLDRegistry.shared setNickGradientOn:NO];   // 2.1.62: an own colour turns the gradient off
        CLDSocialPublishMe(@{@"color": [@"#" stringByAppendingString:hex], @"grad": @NO}, ^(BOOL ok, NSString *msg) { [ws socialDone:ok msg:msg]; });
        return;
    }
    [CLDSettings.shared setObject:hex forKey:key];
    if ([key isEqualToString:@"accent.custom"]) CLDSettings.shared.accent = CLDAccentCustom;
    [CLDSettings.shared flush];
    CLDLog(@"colour %@ = %@", key, hex);
    [self recolour];
}
- (NSArray<NSString *> *)fontFamilyNames {
    NSMutableArray *a = [@[CLDL(@"Системный"), CLDL(@"Скруглённый"), CLDL(@"С засечками"), CLDL(@"Моноширинный")] mutableCopy];
    NSString *custom = [self customFontName];
    if (custom && ![custom isEqualToString:@"Minecraft.ttf"]) {   // 2.1.48: the bundled one has its own tile
        NSString *n = [CLDL(@"Свой: ") stringByAppendingString:custom.stringByDeletingPathExtension];
        id cyr = [CLDSettings.shared objectForKey:@"font.customCyrillic"];
        if (cyr && ![cyr boolValue]) n = [n stringByAppendingString:CLDL(@" · без кириллицы")];
        [a addObject:n];
    }
    return a;
}
- (NSArray<NSString *> *)avatarShapeNames { return @[CLDL(@"Круг"), CLDL(@"Сквиркл"), CLDL(@"Печенье"), CLDL(@"Соты"), CLDL(@"Скруглённый квадрат"), CLDL(@"Цветок"), CLDL(@"Сердце"), CLDL(@"Звезда"), CLDL(@"Клевер"), CLDL(@"Ромб"),
                                                       CLDL(@"Квадрат"), CLDL(@"Взрыв"), CLDL(@"Солнце"), CLDL(@"Пятиугольник")]; }

- (NSString *)modeName   { return CLDSettings.shared.mode == CLDModeBlur ? @"Liquid Glass" : @"Material You"; }
- (NSString *)accentName { return [self nameIn:[self accentNames] at:CLDAccentRow(CLDSettings.shared.accent)]; }
- (NSString *)nameIn:(NSArray<NSString *> *)names at:(NSInteger)i {
    return (i >= 0 && i < (NSInteger)names.count) ? names[i] : names.firstObject;
}
- (NSInteger)fontScalePct {
    NSInteger pct = [CLDSettings.shared integerForKey:@"font.scalePct"];
    return (pct < 50 || pct > 200) ? 100 : pct;
}
- (NSInteger)commentScalePct {   // the comments' own size, or the app-wide one while none was chosen
    NSInteger own = [CLDSettings.shared integerForKey:@"comments.scalePct"];
    if (own >= 70 && own <= 160) return own;
    return [CLDSettings.shared boolForKey:kFlagGlobalFont] ? MIN(140, MAX(80, [self fontScalePct])) : 100;
}
- (NSInteger)oledLevel {   // 1..4 pt
    NSInteger i = [CLDSettings.shared integerForKey:@"oled.intensity"];
    return (i < 1 || i > 4) ? 2 : i;
}
- (NSString *)maxAgeName:(NSInteger)h {
    switch (h) {
        case 6: return CLDL(@"6 часов");
        case 12: return CLDL(@"12 часов");
        case 24: return CLDL(@"1 день");
        case 48: return CLDL(@"2 дня");
        case 72: return CLDL(@"3 дня");
        case 120: return CLDL(@"5 дней");
        case 168: return CLDL(@"Неделя");
        default: return CLDL(@"Выключено");
    }
}
- (NSArray<NSString *> *)typingDeleteNames { return @[CLDL(@"Как появление, наоборот"), CLDL(@"Рассыпается в пыль")]; }
- (NSInteger)typingDeleteMode {
    id v = [CLDSettings.shared objectForKey:@"typing.delete"];
    return v ? ([v boolValue] ? 1 : 0) : 1;
}
- (NSArray<NSString *> *)typingNames { return @[CLDL(@"Выкл"), CLDL(@"Подъём снизу"), CLDL(@"Размытие"), CLDL(@"Пружина"), CLDL(@"Падение"), CLDL(@"Вращение"), CLDL(@"Печатная машинка")]; }
- (float)typingSpeed {
    float v = [[CLDSettings.shared objectForKey:@"typing.speed"] floatValue];
    return v >= 0.5 ? v : 1.0f;
}

- (NSArray<NSString *> *)oledNames { return @[@"1 pt", @"2 pt", @"3 pt", @"4 pt"]; }
- (NSString *)customFontName {
    id n = [CLDSettings.shared objectForKey:@"font.custom"];
    return ([n isKindOfClass:NSString.class] && [(NSString *)n length]) ? n : nil;
}
- (void)pickCountry {
    __weak typeof(self) ws = self;
    NSMutableArray *names = [NSMutableArray array];
    for (int i = 0; i < CLDRegionCount(); i++) [names addObject:CLDRegionNameAt(i)];
    if (!names.count) return;
    [CLDSheet showOptionsFrom:self title:CLDL(@"Страна") options:names swatches:nil
                     selected:[CLDSettings.shared integerForKey:@"region.index"] onPick:^(NSInteger i) {
        [CLDSettings.shared setInteger:i forKey:@"region.index"];
        [ws rebuild];
    }];
}
- (NSString *)regionName {
    return CLDRegionNameAt((int)[CLDSettings.shared integerForKey:@"region.index"]);
}

#pragma mark - Build

- (UIView *)sectionLabel:(NSString *)text {
    CLDTheme *t = CLDTheme.shared;
    UIView *wrap = [UIView new];
    wrap.tag = kSectionTag;
    wrap.accessibilityLabel = text;
    UILabel *l = [UILabel new];
    l.text = text;
    l.font = [t menuFontOfSize:13.5 weight:UIFontWeightSemibold];
    l.textColor = t.textMuted;
    if (CLDDesignerLook()) {   // 21.12 (the reference 2.5.2 sectionLabel: titleSmall — 14 medium in the accent, 32 from the edge)
        l.font = [t menuFontOfSize:14 weight:UIFontWeightMedium];
        l.textColor = t.menuAccent;
        l.numberOfLines = CLDMd() ? 0 : 1;
        l.accessibilityTraits = UIAccessibilityTraitHeader;
    }
    if (t.design == CLDDesignNothing) {
        l.text = text.uppercaseString;
        l.font = [UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightMedium];
        l.attributedText = [[NSAttributedString alloc] initWithString:text.uppercaseString attributes:@{
            NSKernAttributeName: @1.4, NSFontAttributeName: l.font, NSForegroundColorAttributeName: t.textMuted }];
        if (CLDDotCovers(text)) {   // 21.12 (the Nothing menu mockup: «РАЗДЕЛЫ», «ДРУГОЕ»): the dot-matrix capitals
            NSTextAttachment *att = [NSTextAttachment new];
            UIImage *dots = CLDDotText(text, 17, t.textPrimary, YES);
            att.image = dots;
            att.bounds = CGRectMake(0, 0, dots.size.width, dots.size.height);
            l.attributedText = [NSAttributedString attributedStringWithAttachment:att];
            l.accessibilityLabel = text;
        }
    }
    l.translatesAutoresizingMaskIntoConstraints = NO;
    [wrap addSubview:l];
    [NSLayoutConstraint activateConstraints:@[
        [l.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor constant:CLDDesignerLook() ? 16 : 6],
        [l.trailingAnchor constraintLessThanOrEqualToAnchor:wrap.trailingAnchor],
        [l.topAnchor constraintEqualToAnchor:wrap.topAnchor],
        [l.bottomAnchor constraintEqualToAnchor:wrap.bottomAnchor],
    ]];
    return wrap;
}
// 21.12 (the reference: a section's title 8 above its list): called with the title once it is in the stack
- (void)tightenAfterSection:(UIView *)label { if (CLDDesignerLook()) [self.stack setCustomSpacing:8 afterView:label]; }

// «Вышла версия»: SkyStore 1.0.4+ answers skytokpatcher://; without it (or an older one)
// the patcher's post in the mod's Telegram channel is offered.
- (void)openPatcher {
    __weak typeof(self) ws = self;
    [UIApplication.sharedApplication openURL:[NSURL URLWithString:@"skytokpatcher://update"] options:@{} completionHandler:^(BOOL ok) {
        if (ok) return;
        dispatch_async(dispatch_get_main_queue(), ^{
            CLDSettingsViewController *s = ws;
            if (!s) return;
            [CLDSheet showConfirmFrom:s title:CLDL(@"SkyStore не найден")
                              message:CLDL(@"Открыть в Telegram пост, где можно скачать SkyStore?")
                         confirmTitle:CLDL(@"Открыть в Telegram") cancelTitle:CLDL(@"Отмена") onConfirm:^{
                [UIApplication.sharedApplication openURL:[NSURL URLWithString:@"https://t.me/SkyTok_Mod/68"] options:@{} completionHandler:nil];
            }];
        });
    }];
}

// The mod logo recoloured to the accent (owner 0.38): the picture's light and shade stay,
// its hue becomes the accent's.
static UIImage *CLDAccentLogo(UIImage *logo) {
    UIColor *accent = CLDTheme.shared.menuAccent;
    CGRect r = CGRectMake(0, 0, logo.size.width, logo.size.height);
    UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat preferredFormat];
    f.scale = logo.scale;
    return [[[UIGraphicsImageRenderer alloc] initWithSize:logo.size format:f] imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        [logo drawInRect:r];
        [accent setFill];
        UIRectFillUsingBlendMode(r, kCGBlendModeColor);
        [logo drawInRect:r blendMode:kCGBlendModeDestinationIn alpha:1];
    }];
}

// Easter egg: «skytok» in the header shows the owner's cat.
// The cat opens on the fifth quick tap (owner 0.42: a single tap was too easy to hit).
// 19.12 (owner, Saved 331594, 331613: «девелопер мод как в эталоне, врубается по многоразовому нажатию на название мода»):
// the reference's rule — five taps in a row, more than a second between two starts the count again; one tap by accident
// does nothing. The fifth opens the cat card and switches developer mode on (kept in the settings: it outlives a restart).
- (void)catTap {
    static CFAbsoluteTime last;
    static int taps;
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    taps = now - last > 1.0 ? 1 : taps + 1;
    last = now;
    if (taps < 5) { [[[UISelectionFeedbackGenerator alloc] init] selectionChanged]; return; }
    taps = 0;
    BOOL was = [CLDSettings.shared boolForKey:@"developer.mode"];
    if (!was) {
        [CLDSettings.shared setBool:YES forKey:@"developer.mode"];
        CLDLog(@"developer mode on");
    }
    [self showCat];
    NSString *note = was ? CLDL(@"Режим разработчика уже включён") : CLDL(@"Режим разработчика включён");
    __weak typeof(self) ws = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [ws devNote:note]; });
    if (!was) [self rebuild];
}
// a short line at the bottom of the card's screen, as the reference's toast
- (void)devNote:(NSString *)text {
    if (CLDMd() && !self.presentedViewController) { [self say:text text:nil]; return; }
    UIView *host = self.presentedViewController.view ?: self.view;
    if (!host) return;
    UILabel *l = [UILabel new];
    l.text = [NSString stringWithFormat:@"   %@   ", text];
    l.font = [CLDTheme.shared menuFontOfSize:14 weight:UIFontWeightMedium];
    l.textColor = UIColor.whiteColor;
    l.backgroundColor = [UIColor colorWithWhite:0.12 alpha:0.92];
    l.layer.cornerRadius = 18;
    l.clipsToBounds = YES;
    l.alpha = 0;
    [l sizeToFit];
    CGFloat w = MIN(host.bounds.size.width - 40, l.bounds.size.width), h = 36;
    l.frame = CGRectMake((host.bounds.size.width - w) / 2, host.bounds.size.height - host.safeAreaInsets.bottom - h - 24, w, h);
    l.textAlignment = NSTextAlignmentCenter;
    [host addSubview:l];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, text);
    [UIView animateWithDuration:0.2 animations:^{ l.alpha = 1; } completion:^(__unused BOOL f) {
        [UIView animateWithDuration:0.3 delay:1.6 options:0 animations:^{ l.alpha = 0; } completion:^(__unused BOOL g) { [l removeFromSuperview]; }];
    }];
}

// A different cat each time: a shuffled bag so the order varies, every cat shows once before
// any repeat, and the same one never comes up twice in a row across a reshuffle.
static NSData *CLDNextCatData(void) {
    static NSMutableArray<NSNumber *> *bag;
    static NSInteger last = -1;
    if (!bag.count) {
        NSMutableArray *a = [NSMutableArray array];
        for (int i = 0; i < CLD_CAT_COUNT; i++) [a addObject:@(i)];
        for (NSInteger i = (NSInteger)a.count - 1; i > 0; i--)   // Fisher-Yates
            [a exchangeObjectAtIndex:i withObjectAtIndex:arc4random_uniform((uint32_t)(i + 1))];
        if (CLD_CAT_COUNT > 1 && [a.lastObject integerValue] == last)
            [a exchangeObjectAtIndex:0 withObjectAtIndex:a.count - 1];
        bag = a;
    }
    last = [bag.lastObject integerValue];
    [bag removeLastObject];
    return [NSData dataWithBytesNoCopy:(void *)cld_cats[last].data length:cld_cats[last].len freeWhenDone:NO];
}

// 2.1.4 (owner ТЗ 6.12: «окошко с фотографиями котов, их можно листать, внизу «Коты и кошки подписчиков ✅»; при
// открытии случайный короткий звук мяуканья»). Every cat on a page, the first one random. The meow is synthesised here
// (no sound files ship with the mod): a pitch that rises and falls like «мя-у», with harmonics, vibrato and a soft
// envelope — a little different each time.
static NSData *CLDMeowWAV(void) {
    const int rate = 22050;
    double dur = 0.45 + arc4random_uniform(30) / 100.0;           // 0.45–0.75 s
    double f0 = 520 + arc4random_uniform(220), peak = f0 * (1.35 + arc4random_uniform(30) / 100.0), end = f0 * 0.8;
    int n = (int)(dur * rate);
    NSMutableData *pcm = [NSMutableData dataWithLength:(NSUInteger)n * 2];
    int16_t *o = pcm.mutableBytes;
    double phase = 0;
    for (int i = 0; i < n; i++) {
        double t = (double)i / n;
        double f = t < 0.35 ? f0 + (peak - f0) * sin(t / 0.35 * M_PI_2) : peak + (end - peak) * ((t - 0.35) / 0.65);
        f *= 1 + 0.012 * sin(2 * M_PI * 6.5 * i / rate);           // vibrato
        phase += 2 * M_PI * f / rate;
        double vow = 0.5 + 0.5 * sin(M_PI * MIN(1.0, t * 1.4));      // «м» → «я» → «у»: brighter in the middle
        double v = sin(phase) + 0.55 * vow * sin(2 * phase) + 0.3 * vow * sin(3 * phase) + 0.12 * sin(4 * phase);
        double env = MIN(1.0, t / 0.08) * MIN(1.0, (1 - t) / 0.25);
        o[i] = (int16_t)(MAX(-1.0, MIN(1.0, v * env * 0.28)) * 32767);
    }
    NSMutableData *wav = [NSMutableData data];
    uint32_t dataLen = (uint32_t)pcm.length, riff = 36 + dataLen, sr = rate, br = rate * 2, fmtLen = 16;
    uint16_t fmt = 1, ch = 1, align = 2, bits = 16;
    [wav appendBytes:"RIFF" length:4]; [wav appendBytes:&riff length:4]; [wav appendBytes:"WAVEfmt " length:8];
    [wav appendBytes:&fmtLen length:4]; [wav appendBytes:&fmt length:2]; [wav appendBytes:&ch length:2];
    [wav appendBytes:&sr length:4]; [wav appendBytes:&br length:4]; [wav appendBytes:&align length:2]; [wav appendBytes:&bits length:2];
    [wav appendBytes:"data" length:4]; [wav appendBytes:&dataLen length:4]; [wav appendData:pcm];
    return wav;
}
static AVAudioPlayer *gMeow;

// 19.12 (owner, Saved 331594–331597: «такое же окно при нажатии на название мода должно быть»): as the reference — a card over
// the dimmed page: a cat, a line under it and two doors, «Диагностика» and «Что мод видел». A tap on the photo shows the next
// cat (the leafing of the 6.12 gallery). A tap outside, or a swipe down, closes it.
- (void)showCat {
    CLDHapticLight();
    CLDTheme *t = CLDTheme.shared;
    UIViewController *vc = [UIViewController new];
    vc.view.backgroundColor = [UIColor colorWithWhite:0 alpha:0.36];
    vc.modalPresentationStyle = UIModalPresentationOverFullScreen;
    vc.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
    UIView *card = [UIView new];
    card.backgroundColor = t.bg;
    card.layer.cornerRadius = 28;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.clipsToBounds = YES;
    card.translatesAutoresizingMaskIntoConstraints = NO;
    UIView *tint = [UIView new];
    tint.backgroundColor = t.surface;
    tint.translatesAutoresizingMaskIntoConstraints = NO;
    tint.userInteractionEnabled = NO;
    [card addSubview:tint];
    [vc.view addSubview:card];
    UIImageView *photo = [[UIImageView alloc] initWithImage:[UIImage imageWithData:CLDNextCatData()]];
    photo.contentMode = UIViewContentModeScaleAspectFill;
    photo.clipsToBounds = YES;
    photo.layer.cornerRadius = 18;
    photo.layer.cornerCurve = kCACornerCurveContinuous;
    photo.userInteractionEnabled = YES;
    photo.isAccessibilityElement = YES;
    photo.accessibilityLabel = CLDL(@"Кот подписчика, нажми — следующий");
    photo.translatesAutoresizingMaskIntoConstraints = NO;
    __weak UIImageView *wphoto = photo;
    UITapGestureRecognizer *next = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(nextCat:)];
    [photo addGestureRecognizer:next];
    (void)wphoto;
    UILabel *name = [UILabel new];
    name.text = CLDL(@"Коты и кошки подписчиков");
    name.font = [t menuTitleOfSize:17 weight:UIFontWeightBold];
    name.textColor = t.textPrimary;
    name.textAlignment = NSTextAlignmentCenter;
    name.numberOfLines = 0;
    UILabel *from = [UILabel new];
    from.text = [NSString stringWithFormat:CLDL(@"нажми на фото — следующий · %d"), CLD_CAT_COUNT];
    from.font = [t menuFontOfSize:13 weight:UIFontWeightRegular];
    from.textColor = t.textMuted;
    from.textAlignment = NSTextAlignmentCenter;
    __weak typeof(self) ws = self;
    __weak UIViewController *wvc = vc;
    UIButton *(^door)(NSString *, NSString *) = ^UIButton *(NSString *title, NSString *section) {
        UIButton *d = [UIButton buttonWithType:UIButtonTypeSystem];
        [d setTitle:title forState:UIControlStateNormal];
        d.titleLabel.font = [t menuFontOfSize:14 weight:UIFontWeightMedium];
        d.titleLabel.adjustsFontSizeToFitWidth = YES;
        d.titleLabel.minimumScaleFactor = 0.75;
        [d setTitleColor:t.textPrimary forState:UIControlStateNormal];
        d.backgroundColor = [t.textPrimary colorWithAlphaComponent:0.10];
        d.layer.cornerRadius = 14;
        d.layer.cornerCurve = kCACornerCurveContinuous;
        [d.heightAnchor constraintEqualToConstant:46].active = YES;
        [d addAction:[UIAction actionWithHandler:^(__unused UIAction *x) {
            CLDHapticSelect();
            [wvc dismissViewControllerAnimated:YES completion:^{ [ws openSection:section from:nil]; }];
        }] forControlEvents:UIControlEventTouchUpInside];
        return d;
    };
    UIStackView *doors = [[UIStackView alloc] initWithArrangedSubviews:@[door(CLDL(@"Диагностика"), CLDL(@"Разделы")),
                                                                         door(CLDL(@"Что мод видел"), [@"fn:" stringByAppendingString:CLDL(@"Что мод видел")])]];
    doors.spacing = 8;
    doors.distribution = UIStackViewDistributionFillEqually;
    UIStackView *col = [[UIStackView alloc] initWithArrangedSubviews:@[photo, name, from, doors]];
    col.axis = UILayoutConstraintAxisVertical;
    col.spacing = 4;
    [col setCustomSpacing:14 afterView:photo];
    [col setCustomSpacing:14 afterView:from];
    col.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:col];
    NSLayoutConstraint *wide = [card.widthAnchor constraintEqualToAnchor:vc.view.widthAnchor constant:-48];
    wide.priority = UILayoutPriorityDefaultHigh;
    [NSLayoutConstraint activateConstraints:@[
        [card.centerXAnchor constraintEqualToAnchor:vc.view.centerXAnchor],
        [card.centerYAnchor constraintEqualToAnchor:vc.view.centerYAnchor],
        wide, [card.widthAnchor constraintLessThanOrEqualToConstant:380],
        [tint.leadingAnchor constraintEqualToAnchor:card.leadingAnchor], [tint.trailingAnchor constraintEqualToAnchor:card.trailingAnchor],
        [tint.topAnchor constraintEqualToAnchor:card.topAnchor], [tint.bottomAnchor constraintEqualToAnchor:card.bottomAnchor],
        [col.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:14],
        [col.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-14],
        [col.topAnchor constraintEqualToAnchor:card.topAnchor constant:14],
        [col.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-14],
        [photo.heightAnchor constraintEqualToAnchor:photo.widthAnchor multiplier:1.0],
    ]];
    UITapGestureRecognizer *outside = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dismissCat:)];
    outside.cancelsTouchesInView = NO;
    outside.delegate = self;
    [vc.view addGestureRecognizer:outside];
    UISwipeGestureRecognizer *down = [UISwipeGestureRecognizer new];
    down.direction = UISwipeGestureRecognizerDirectionDown;
    [down addTarget:self action:@selector(dismissCat:)];
    [vc.view addGestureRecognizer:down];
    card.transform = CGAffineTransformMakeScale(0.92, 0.92);
    [UIView animateWithDuration:0.45 delay:0.05 usingSpringWithDamping:0.78 initialSpringVelocity:0.4 options:0 animations:^{ card.transform = CGAffineTransformIdentity; } completion:nil];
    [self presentWhenFree:vc tries:0];
    @try {
        gMeow = [[AVAudioPlayer alloc] initWithData:CLDMeowWAV() error:nil];
        gMeow.volume = 0.9;
        [gMeow play];
    } @catch (__unused NSException *e) {}
}
- (void)nextCat:(UITapGestureRecognizer *)g {
    UIImageView *iv = (UIImageView *)g.view;
    if (![iv isKindOfClass:UIImageView.class]) return;
    CLDHapticSelect();
    UIImage *img = [UIImage imageWithData:CLDNextCatData()];
    [UIView transitionWithView:iv duration:0.25 options:UIViewAnimationOptionTransitionCrossDissolve animations:^{ iv.image = img; } completion:nil];
}

- (void)dismissCat:(UIGestureRecognizer *)g {
    [self.presentedViewController dismissViewControllerAnimated:YES completion:nil];
}

// Logo tile + wordmark. cld_logo@2x/@3x are injected loose into the .app by repack.sh.
// 2.1.52 (owner: «ОЧЕНЬ ВАЖНО: скопируй у эталона оформление меню мода полностью»; «верхнюю плашку в меню мода с версией,
// бета или релиз, точно такую же сделай», photo 19 of 02.12): the home page opens with a card in the accent — the account
// (picture and @name), the app's name large beside its cloud, whether this is a beta or a release with its version, and
// three buttons to where the mod lives (channel, bot, source code), each a tonal tile of its own colour.
__attribute__((unused)) static NSString *CLDMyAvatarURL(void) {
    id me = [CLDRegistry.shared currentUserModel];
    for (NSString *k in @[@"avatarThumb", @"avatarMedium"]) {
        id m = [me respondsToSelector:NSSelectorFromString(k)] ? [me valueForKey:k] : nil;
        for (NSString *lk in @[@"originURLList", @"URLList", @"urlList"]) {
            id list = [m respondsToSelector:NSSelectorFromString(lk)] ? [m valueForKey:lk] : nil;
            if ([list isKindOfClass:NSArray.class]) for (id u in list) if ([u isKindOfClass:NSString.class] && [u hasPrefix:@"http"]) return u;
        }
    }
    return nil;
}
- (UIButton *)heroButton:(NSString *)symbol title:(NSString *)title fill:(UIColor *)fill url:(NSString *)url {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    UIButtonConfiguration *c = [UIButtonConfiguration filledButtonConfiguration];
    c.baseBackgroundColor = fill;
    c.baseForegroundColor = CLDTheme.shared.accentPillFg;   // 2.1.54: tonal, in the accent's family
    c.image = [UIImage cld_symbol:symbol size:14 weight:UIImageSymbolWeightSemibold];
    c.imagePlacement = NSDirectionalRectEdgeLeading;
    c.imagePadding = 6;
    c.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    c.contentInsets = NSDirectionalEdgeInsetsMake(11, 10, 11, 10);
    NSAttributedString *t = [[NSAttributedString alloc] initWithString:title attributes:@{ NSFontAttributeName: [CLDTheme.shared menuFontOfSize:14 weight:UIFontWeightSemibold] }];
    c.attributedTitle = t;
    b.configuration = c;
    b.accessibilityLabel = title;
    [b addAction:[UIAction actionWithHandler:^(__unused UIAction *a) {
        [[UIImpactFeedbackGenerator new] impactOccurred];
        [UIApplication.sharedApplication openURL:[NSURL URLWithString:url] options:@{} completionHandler:nil];
    }] forControlEvents:UIControlEventTouchUpInside];
    return b;
}
// 2.1.67 (owner's photos of the reference's home page): under the header, a card about the supporter's badge — what it
// brings and a button to the donations; the cross puts it away for good.
// 18.12 (owner, Saved 331124): the donation page's server side — /donate.json (where to pay, the threshold, whether the
// badge comes by itself), /donate/order (a request tied to the SkyTok ID: an opaque label and the official YooMoney form)
// and /donate/status. Before the server has them every call fails quietly and the page stays on the manual reserve.
static NSString * const kCLDDonFundraise = @"https://yoomoney.ru/fundraise/1M8EDRAE15I.261218";
static NSString * const kCLDDonStars = @"https://t.me/nebeesny";
static NSString *gDonStatus;
static CFAbsoluteTime gDonAt;
static NSDictionary *CLDDonConfig(void) {
    NSDictionary *c = [CLDSettings.shared objectForKey:@"donate.cfg"];
    return [c isKindOfClass:NSDictionary.class] ? c : @{};
}
static NSString *CLDDonStatus(void) { return gDonStatus; }
// only https links of YooMoney or Telegram are opened from the server's answer; anything else falls back to the built-in one
static NSString *CLDDonURL(id v, NSString *fallback) {
    if (![v isKindOfClass:NSString.class]) return fallback;
    NSURL *u = [NSURL URLWithString:v];
    NSString *h = u.host.lowercaseString ?: @"";
    // 18.12 (server): the order's pay_url is skytok.site/donate/pay/<label> — our page with YooMoney's official form (its
    // quickpay is documented as a POST only)
    BOOL ours = [h isEqualToString:@"skytok.site"] && ([u.path hasPrefix:@"/donate/"] || [u.path isEqualToString:@"/donate"]);
    BOOL ok = [u.scheme isEqualToString:@"https"] && ([h isEqualToString:@"yoomoney.ru"] || [h hasSuffix:@".yoomoney.ru"] || [h isEqualToString:@"t.me"] || ours);
    return ok ? v : fallback;
}
static void CLDDonOpen(NSString *url) {
    NSURL *u = [NSURL URLWithString:url ?: @""];
    // 22.12 (server, 335708): our /donate pages speak ru/uk/be/en and take the language from ?lang= — the mod's own one
    NSString *lang = CLDLang();
    if ([u.host.lowercaseString isEqualToString:@"skytok.site"] && [u.path hasPrefix:@"/donate"] &&
        [@[@"ru", @"uk", @"be", @"en"] containsObject:lang ?: @""] && ![u.query containsString:@"lang="]) {
        NSURLComponents *uc = [NSURLComponents componentsWithURL:u resolvingAgainstBaseURL:NO];
        NSMutableArray<NSURLQueryItem *> *qi = [NSMutableArray arrayWithArray:uc.queryItems ?: @[]];
        [qi addObject:[NSURLQueryItem queryItemWithName:@"lang" value:lang]];
        uc.queryItems = qi;
        if (uc.URL) u = uc.URL;
    }
    if (u) [UIApplication.sharedApplication openURL:u options:@{} completionHandler:nil];
}
static NSString *CLDDonMiddle(NSString *s, NSUInteger max) {
    if (s.length <= max) return s;
    NSUInteger keep = (max - 1) / 2;
    return [NSString stringWithFormat:@"%@…%@", [s substringToIndex:keep], [s substringFromIndex:s.length - keep]];
}
NSString *CLDVerifyToken(NSString *uid);   // CLDVerify.x
static NSMutableURLRequest *CLDDonRequest(NSString *path, NSString *uid) {
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:[@"https://skytok.site" stringByAppendingString:path]]];
    r.timeoutInterval = 15;
    r.cachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
    NSString *token = uid.length ? CLDVerifyToken(uid) : nil;
    if (token) [r setValue:token forHTTPHeaderField:@"x-skytok-verify"];
    return r;
}
static void CLDDonRefresh(void (^changed)(void)) {
    if (CFAbsoluteTimeGetCurrent() - gDonAt < 10) return;   // the page asks again at most every 10 s
    gDonAt = CFAbsoluteTimeGetCurrent();
    NSString *uid = [CLDRegistry.shared currentUID];
    [[NSURLSession.sharedSession dataTaskWithRequest:CLDDonRequest(@"/donate.json", nil) completionHandler:^(NSData *data, NSURLResponse *resp, __unused NSError *err) {
        NSInteger code = [resp isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        id j = code == 200 && data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            BOOL moved = NO;
            if ([j isKindOfClass:NSDictionary.class]) {
                NSMutableDictionary *c = [NSMutableDictionary dictionary];
                for (NSString *k in @[@"fundraise", @"stars", @"any", @"min_rub", @"support_rub", @"donate_min_rub", @"auto"]) if (j[k] && j[k] != NSNull.null) c[k] = j[k];
                if (![c isEqualToDictionary:CLDDonConfig()]) { [CLDSettings.shared setQuietObject:c forKey:@"donate.cfg"]; moved = YES; }
            }
            if (![CLDDonConfig()[@"auto"] boolValue] || !uid.length) { if (moved && changed) changed(); return; }
            NSString *q = [@"/donate/status?uid=" stringByAppendingString:[uid stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.alphanumericCharacterSet]];
            [[NSURLSession.sharedSession dataTaskWithRequest:CLDDonRequest(q, uid) completionHandler:^(NSData *d2, NSURLResponse *r2, __unused NSError *e2) {
                NSInteger c2 = [r2 isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r2).statusCode : 0;
                id s2 = c2 == 200 && d2 ? [NSJSONSerialization JSONObjectWithData:d2 options:0 error:nil] : nil;
                NSString *st = [s2 isKindOfClass:NSDictionary.class] && [s2[@"status"] isKindOfClass:NSString.class] ? s2[@"status"] : nil;
                dispatch_async(dispatch_get_main_queue(), ^{
                    BOOL m2 = moved || (st && ![st isEqualToString:gDonStatus ?: @""]);
                    if (st) gDonStatus = st;
                    if (m2 && changed) changed();
                });
            }] resume];
        });
    }] resume];
}
static void CLDDonOrder(NSString *uid, void (^done)(NSString *payURL, NSString *err)) {
    NSMutableURLRequest *r = CLDDonRequest(@"/donate/order", uid);
    r.HTTPMethod = @"POST";
    [r setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    r.HTTPBody = [NSJSONSerialization dataWithJSONObject:@{ @"uid": uid } options:0 error:nil];   // the ID as a string, always
    [[NSURLSession.sharedSession dataTaskWithRequest:r completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        NSInteger code = [resp isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        id j = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        NSString *pay = code == 200 && [j isKindOfClass:NSDictionary.class] && [j[@"ok"] boolValue] ? CLDDonURL(j[@"pay_url"], nil) : nil;
        NSString *why = [j isKindOfClass:NSDictionary.class] && [j[@"error"] isKindOfClass:NSString.class] ? j[@"error"] : err.localizedDescription ?: [NSString stringWithFormat:@"HTTP %ld", (long)code];
        CLDLog(@"donate: order %@ (%ld)", pay ? @"made" : why, (long)code);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (pay) { gDonStatus = @"pending"; gDonAt = 0; }
            done(pay, pay ? nil : why);
        });
    }] resume];
}

- (UIView *)supportCard {
    CLDTheme *t = CLDTheme.shared;
    UIView *card = [UIView new];
    card.backgroundColor = t.surface;
    card.layer.cornerRadius = t.design == CLDDesignGlass ? 30 : 20;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    UIColor *seen = t.design == CLDDesignGlass ? CLDGlassCardUnder(card, 30) : nil, *ink = seen ? [t inkOn:seen] : nil;   // PNG 07: the wide matte card
    UIColor *fill = seen ? [CLDTheme glassPaint:CLDPaintButton light:t.glassLight] : t.menuAccent;
    UILabel *title = [UILabel new];
    title.text = CLDL(@"Значок за поддержку");
    title.font = [t menuFontOfSize:16 weight:UIFontWeightSemibold];
    title.textColor = ink ?: t.textPrimary;
    title.accessibilityTraits = UIAccessibilityTraitHeader;
    UILabel *body = [UILabel new];
    body.text = CLDL(@"От 200 ₽: значок саппорта, беты мода раньше всех и закрытый чат поддержавших.");
    body.font = [t menuFontOfSize:14 weight:UIFontWeightRegular];
    body.textColor = ink ? [CLDTheme readable:[ink colorWithAlphaComponent:0.84] on:seen min:4.5] : t.textMuted;
    body.numberOfLines = 0;
    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    [close setImage:[UIImage cld_symbol:@"xmark" size:14 weight:UIImageSymbolWeightSemibold] forState:UIControlStateNormal];
    close.tintColor = ink ?: t.textPrimary;
    close.accessibilityLabel = CLDL(@"Закрыть");
    __weak typeof(self) ws = self;
    __weak UIView *wcard = card;
    [close addAction:[UIAction actionWithHandler:^(__unused UIAction *a) {
        [CLDSettings.shared setBool:YES forKey:@"home.supportCard.off"];
        CLDMove(CLDSpringDefault, 0.25, 1, ^{ wcard.hidden = YES; wcard.alpha = 0; [wcard.superview layoutIfNeeded]; }, ^{ [wcard removeFromSuperview]; });
    }] forControlEvents:UIControlEventTouchUpInside];
    UIButton *go = [UIButton buttonWithType:UIButtonTypeSystem];
    UIButtonConfiguration *c = [UIButtonConfiguration filledButtonConfiguration];
    c.baseBackgroundColor = fill;
    c.baseForegroundColor = [t inkOn:fill];
    c.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    c.contentInsets = NSDirectionalEdgeInsetsMake(10, 20, 10, 20);
    c.attributedTitle = [[NSAttributedString alloc] initWithString:CLDL(@"Поддержать") attributes:@{ NSFontAttributeName: [t menuFontOfSize:14 weight:UIFontWeightSemibold] }];
    go.configuration = c;
    [go addAction:[UIAction actionWithHandler:^(__unused UIAction *a) {
        [[UIImpactFeedbackGenerator new] impactOccurred];
        [ws openSection:CLDL(@"Пожертвования") from:nil];
    }] forControlEvents:UIControlEventTouchUpInside];
    for (UIView *v in @[title, body, close, go]) { v.translatesAutoresizingMaskIntoConstraints = NO; [card addSubview:v]; }
    [NSLayoutConstraint activateConstraints:@[
        [title.topAnchor constraintEqualToAnchor:card.topAnchor constant:18],
        [title.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:20],
        [title.trailingAnchor constraintLessThanOrEqualToAnchor:close.leadingAnchor constant:-8],
        [close.centerYAnchor constraintEqualToAnchor:title.centerYAnchor],
        [close.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-8],
        [close.widthAnchor constraintEqualToConstant:44], [close.heightAnchor constraintEqualToConstant:44],
        [body.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:8],
        [body.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:20],
        [body.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-20],
        [go.topAnchor constraintEqualToAnchor:body.bottomAnchor constant:14],
        [go.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16],
        [go.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-16],
    ]];
    return card;
}

// 2.1.52 (the reference's home page, photo 19): four switches used most, two to a row, right under the header. A tile is
// filled with the accent while its function is on; a tap switches it, the (i) says what it does.
- (void)artTileHeld:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    NSArray *ti = objc_getAssociatedObject(g.view, @selector(artTileHeld:));
    if (ti.count == 2) [CLDInfoCard showWithIcon:nil tint:nil title:ti[0] body:ti[1] details:@[]];
}
- (UIView *)quickToggle:(NSString *)symbol title:(NSString *)title key:(NSString *)key info:(NSString *)info {
    CLDTheme *t = CLDTheme.shared;
    // 2.1.132: «!key» — the tile is on while the key is off (the designer's «Чаты»: a kind of notification lit while it comes)
    BOOL inverted = [key hasPrefix:@"!"];
    if (inverted) key = [key substringFromIndex:1];
    BOOL on = [CLDSettings.shared storedBoolForKey:key] != inverted;
    if (t.design == CLDDesignGlass) {   // 23.12 (the owner: no glass on the buttons in the sections): a row of the list with a switch
        NSString *sym = [symbol hasSuffix:@".fill"] ? [symbol substringToIndex:symbol.length - 5] : symbol;
        CLDRowView *r = [self toggleRow:[UIImage systemImageNamed:sym] ? sym : symbol title:title subtitle:nil key:key];
        r.on = on;
        if (inverted) r.onToggle = ^(BOOL now) { [CLDSettings.shared setBoolFromTouch:!now forKey:key]; };
        if (info.length) r.detail = info;
        return r;
    }
    if (CLDDesignerLook()) {   // 15.12 (the designer's «Чаты»): a big tile, its picture cut by the edge, a switch
        NSString *sym = [symbol hasSuffix:@".fill"] ? [symbol substringToIndex:symbol.length - 5] : symbol;
        if (![UIImage systemImageNamed:sym]) sym = symbol;
        CLDArtTile *tile = [[CLDArtTile alloc] initWithTitle:title subtitle:nil symbol:sym tone:CLDArtToneDeep];
        NSString *k = key;
        [tile addSwitchOn:on changed:^(BOOL now) { [CLDSettings.shared setBoolFromTouch:now != inverted forKey:k]; }];
        if (info.length) {
            objc_setAssociatedObject(tile, @selector(artTileHeld:), @[title, info], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [tile addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(artTileHeld:)]];
        }
        return tile;
    }
    UIColor *acc = t.menuAccent;
    // 2.1.54 (owner: «без резких переходов, переизбытка цветов»): a switched-on tile is tonal (the accent's pale container),
    // an off one the plain surface; a tap changes it in place, the page is not rebuilt.
    UIColor *onInk = t.accentPillFg;
    UIButton *tile = [UIButton buttonWithType:UIButtonTypeCustom];
    tile.backgroundColor = on ? t.accentPillBg : t.surface;
    tile.layer.cornerRadius = 18;
    tile.layer.cornerCurve = kCACornerCurveContinuous;
    tile.accessibilityLabel = title;
    tile.accessibilityValue = on ? CLDL(@"включено") : CLDL(@"выключено");
    [tile.heightAnchor constraintEqualToConstant:52].active = YES;
    UIImageView *ic = [[UIImageView alloc] initWithImage:[UIImage cld_symbol:symbol size:15 weight:UIImageSymbolWeightSemibold]];
    ic.tintColor = on ? onInk : acc;
    ic.contentMode = UIViewContentModeCenter;
    UILabel *l = [UILabel new];
    l.text = title;
    l.font = [t menuFontOfSize:14 weight:UIFontWeightSemibold];
    l.textColor = on ? onInk : t.textPrimary;
    l.adjustsFontSizeToFitWidth = YES;
    l.minimumScaleFactor = 0.75;
    UIButton *i = [UIButton buttonWithType:UIButtonTypeSystem];
    [i setImage:[UIImage cld_symbol:@"info.circle.fill"] forState:UIControlStateNormal];
    i.tintColor = on ? [onInk colorWithAlphaComponent:0.7] : t.textMuted;
    i.accessibilityLabel = [NSString stringWithFormat:@"%@: %@", title, CLDL(@"Что это")];
    [i addAction:[UIAction actionWithHandler:^(__unused UIAction *a) { [CLDInfoCard showWithIcon:nil tint:nil title:title body:info details:@[]]; }]
       forControlEvents:UIControlEventTouchUpInside];
    for (UIView *v in @[ic, l, i]) { v.translatesAutoresizingMaskIntoConstraints = NO; v.userInteractionEnabled = v == i; [tile addSubview:v]; }
    [NSLayoutConstraint activateConstraints:@[
        [ic.leadingAnchor constraintEqualToAnchor:tile.leadingAnchor constant:12], [ic.centerYAnchor constraintEqualToAnchor:tile.centerYAnchor],
        [ic.widthAnchor constraintEqualToConstant:22],
        [l.leadingAnchor constraintEqualToAnchor:ic.trailingAnchor constant:8], [l.centerYAnchor constraintEqualToAnchor:tile.centerYAnchor],
        [i.trailingAnchor constraintEqualToAnchor:tile.trailingAnchor constant:-6], [i.centerYAnchor constraintEqualToAnchor:tile.centerYAnchor],
        [i.widthAnchor constraintEqualToConstant:36], [i.heightAnchor constraintEqualToConstant:44],
        [l.trailingAnchor constraintLessThanOrEqualToAnchor:i.leadingAnchor constant:-2],
    ]];
    __weak UIButton *wt = tile;
    __weak UIImageView *wic = ic;
    __weak UILabel *wl = l;
    __weak UIButton *wi = i;
    [tile addAction:[UIAction actionWithHandler:^(__unused UIAction *a) {
        [[UIImpactFeedbackGenerator new] impactOccurred];
        BOOL now = [CLDSettings.shared storedBoolForKey:key] == inverted;
        [CLDSettings.shared setBoolFromTouch:now != inverted forKey:key];
        CLDMove(CLDSpringSlowEffect, 0.25, 1, ^{
            wt.backgroundColor = now ? t.accentPillBg : t.surface;
            wic.tintColor = now ? onInk : acc;
            wl.textColor = now ? onInk : t.textPrimary;
            wi.tintColor = now ? [onInk colorWithAlphaComponent:0.7] : t.textMuted;
        }, nil);
        wt.accessibilityValue = now ? CLDL(@"включено") : CLDL(@"выключено");
    }] forControlEvents:UIControlEventTouchUpInside];
    return tile;
}
// 2.1.52 (the reference's «Оформление» card, photo 19): the look at a glance — «Aa» in the menu's font with the accent
// colours under it, a gear into the section, and the design system right on the card.
- (UIView *)lookCard {
    CLDTheme *t = CLDTheme.shared;
    if (CLDDesignerLook() || t.design == CLDDesignGlass) return [self designerLookCard];
    if (t.design == CLDDesignNothing) return [self ntLookTile];   // 22.12 (nothing style/меню.png: «Оформления»)
    UIView *card = [UIView new];
    card.backgroundColor = t.surface;   // 2.1.54: the same surface as the header and the lists
    card.layer.cornerRadius = 24;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    UILabel *title = [UILabel new];
    title.text = CLDL(@"Оформление");
    title.font = [t menuTitleOfSize:20 weight:UIFontWeightSemibold];
    title.textColor = t.textPrimary;
    UILabel *aa = [UILabel new];
    aa.text = @"Aa";
    aa.font = [t menuTitleOfSize:22 weight:UIFontWeightBold];
    aa.textColor = t.textPrimary;
    UIStackView *dots = [UIStackView new];
    dots.spacing = 3;
    NSArray<UIColor *> *sw = [self accentSwatches];
    for (NSUInteger k = 0; k < MIN((NSUInteger)4, sw.count); k++) {
        UIView *d = [UIView new];
        d.backgroundColor = sw[k];
        d.layer.cornerRadius = 4;
        [d.widthAnchor constraintEqualToConstant:8].active = YES;
        [d.heightAnchor constraintEqualToConstant:8].active = YES;
        [dots addArrangedSubview:d];
    }
    UIStackView *mark = [[UIStackView alloc] initWithArrangedSubviews:@[aa, dots]];
    mark.axis = UILayoutConstraintAxisVertical;
    mark.alignment = UIStackViewAlignmentCenter;
    mark.spacing = 2;
    UIButton *gear = [UIButton buttonWithType:UIButtonTypeSystem];
    [gear setImage:[UIImage cld_symbol:@"gearshape.fill" size:17 weight:UIImageSymbolWeightSemibold] forState:UIControlStateNormal];
    gear.tintColor = t.textPrimary;
    gear.backgroundColor = [t.textPrimary colorWithAlphaComponent:0.1];
    gear.layer.cornerRadius = 22;
    gear.accessibilityLabel = CLDL(@"Оформление");
    [gear.widthAnchor constraintEqualToConstant:44].active = YES;
    [gear.heightAnchor constraintEqualToConstant:44].active = YES;
    __weak typeof(self) ws = self;
    [gear addAction:[UIAction actionWithHandler:^(__unused UIAction *a) { [ws openSection:CLDL(@"Оформление") from:nil]; }] forControlEvents:UIControlEventTouchUpInside];
    UIView *spacer = [UIView new];
    [spacer setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *top = [[UIStackView alloc] initWithArrangedSubviews:@[title, spacer, mark, gear]];
    top.alignment = UIStackViewAlignmentCenter;
    top.spacing = 12;
    CLDSegments *seg = [[CLDSegments alloc] initWithLabels:[self designNames] chosen:CLDTheme.shared.design];
    seg.onPick = ^(NSInteger i) { dispatch_async(dispatch_get_main_queue(), ^{ [ws applyDesign:i]; }); };
    [seg.heightAnchor constraintEqualToConstant:44].active = YES;
    UIStackView *all = [[UIStackView alloc] initWithArrangedSubviews:@[top, seg]];
    all.axis = UILayoutConstraintAxisVertical;
    all.spacing = 14;
    all.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:all];
    [NSLayoutConstraint activateConstraints:@[
        [all.topAnchor constraintEqualToAnchor:card.topAnchor constant:16],
        [all.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:18],
        [all.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-14],
        [all.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-14],
    ]];
    return card;
}
#pragma mark - the designer's home (15.12)

// 21.12 («Небо 02», PNG 07 / 12): Liquid Glass's home is the designer's one too, drawn in glass; its pages keep the bar
// 22.12 (~/Загрузки … nothing style): Nothing has its own home and page headers too (no system bar)
- (BOOL)designerLayout { return CLDDesignerLook() || CLDTheme.shared.design == CLDDesignNothing; }
- (BOOL)designerHome {
    return !self.page && [self designerLayout] && !CLDFold(self.search.text ?: @"").length;
}
// 23.12: the Material 3 home has its sky, searching or not.
- (BOOL)mdHero { return CLDMd() && !self.page; }
- (UIView *)heroHeader {
    NSString *nick = [CLDRegistry.shared currentUsername], *uid = [CLDRegistry.shared currentUID];
    // 23.12: the row everyone sees by the nick (order, hidden ones, the ones of other mods), not only the ones SkyTok gave
    NSArray<CLDBadgeDef *> *worn = uid ? [CLDRegistry.shared styleForUID:uid].badges : nil;
    NSUInteger nb = worn.count;
    NSString *status = nb ? [NSString stringWithFormat:CLDL(@"бейджей: %lu"), (unsigned long)nb] : CLDL(@"бейджей пока нет");
    NSString *ver = [NSString stringWithFormat:@"%@ • TikTok %@", CLDUpdateLabel(), CLD_TIKTOK_VERSION];   // 18.12: with the update's name
    CLDHeroHeader *h = [[CLDHeroHeader alloc] initWithNick:nick.length ? [@"@" stringByAppendingString:nick] : nil status:status version:ver];
    __weak typeof(self) ws = self;
    __weak CLDHeroHeader *wh = h;
    h.avatar = CLDMyAvatarNow(^(UIImage *img) { wh.avatar = img; });
    // 19.12 (owner, Saved 332171: «вместо „бейджей 4“ в меню мода должны быть твои бейджи нарисованы»): the badges themselves,
    // the ones shown to everyone, in the order everyone sees
    if (nb) {
        CLDBadgeView *bv = [CLDBadgeView new];
        bv.ownerUID = uid;
        [bv applyBadges:worn];
        h.badges = bv;
    }
    h.onClose = ^{   // the menu's own way out (it shrinks away), as the bar's «Close» did
        CLDSettingsViewController *me = ws;
        CLDHapticSelect();
        if (me.navigationController.viewControllers.firstObject == me && me.navigationController.presentingViewController) [me cldClose];
        else [me donePage];
    };
    h.searchOpen = _searchOpen;
    h.onSearch = ^{ [ws openSearch]; };
    h.onLogo = ^{ [ws catTap]; };
    h.onAccount = ^{ [ws openSection:CLDMd() ? CLDL(@"Профиль") : CLDL(@"Мои бейджи") from:nil]; };
    return h;
}
- (void)searchEnded {
    if ([self searchInList]) return;   // the list's search stays open until its × is tapped
    if (self.page || ![self designerLayout] || self.search.text.length) return;
    self.search.hidden = YES;
    _searchGlass.hidden = YES;
    [self.view setNeedsLayout];
}
- (UIView *)tileRow:(NSArray<UIView *> *)tiles height:(CGFloat)h {
    UIStackView *r = [[UIStackView alloc] initWithArrangedSubviews:tiles];
    r.distribution = UIStackViewDistributionFillEqually;
    r.spacing = 8;
    [r.heightAnchor constraintEqualToConstant:h].active = YES;
    return r;
}
// 21.12 (the reference 2.5.2 buildDock / updateDock): a 52 pt accent capsule with the cloud and «SkyTok», centred under the
// status bar, once the scroll passes the hero's foot - 64; it comes in from 0.85 and -18 pt in 320 ms with a little
// overshoot and goes to 0.9 and -14 pt in 180 ms. A tap scrolls to the top.
- (UIControl *)dockView {
    if (_dock) return _dock;
    CLDTheme *t = CLDTheme.shared;
    BOOL md = CLDMd();
    UIControl *pill = md ? [CLDPressControl new] : [UIControl new];
    pill.backgroundColor = t.menuAccent;
    pill.layer.cornerRadius = 26;
    pill.layer.cornerCurve = kCACornerCurveContinuous;
    pill.layer.shadowColor = UIColor.blackColor.CGColor;
    pill.layer.shadowOpacity = 0.18;
    pill.layer.shadowRadius = 10;
    pill.layer.shadowOffset = CGSizeMake(0, 3);
    UIColor *ink = [t inkOn:t.menuAccent];
    if (md) ((CLDPressControl *)pill).waveInk = ink;
    if (t.design == CLDDesignGlass) { CLDGlassUnderView(pill, 26, YES, nil, 0); ink = UIColor.whiteColor; pill.backgroundColor = UIColor.clearColor; }
    UIImageView *cloud = [[UIImageView alloc] initWithImage:md ? [UIImage cld_glyph:@"cloud.fill" box:24]
                                                               : [UIImage cld_symbol:@"cloud.fill" size:20 weight:UIImageSymbolWeightBold]];
    cloud.tintColor = ink;
    UILabel *word = [UILabel new];
    word.text = @"SkyTok";
    word.font = [UIFont systemFontOfSize:18 weight:UIFontWeightBold];
    word.textColor = ink;
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[cloud, word]];
    row.spacing = 8;
    row.alignment = UIStackViewAlignmentCenter;
    row.userInteractionEnabled = NO;
    row.translatesAutoresizingMaskIntoConstraints = NO;
    [pill addSubview:row];
    pill.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:pill];
    [NSLayoutConstraint activateConstraints:@[
        [pill.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:6],
        [pill.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [pill.heightAnchor constraintEqualToConstant:52],
        [row.leadingAnchor constraintEqualToAnchor:pill.leadingAnchor constant:16],
        [row.trailingAnchor constraintEqualToAnchor:pill.trailingAnchor constant:-22],
        [row.centerYAnchor constraintEqualToAnchor:pill.centerYAnchor],
    ]];
    pill.isAccessibilityElement = YES;
    pill.accessibilityLabel = CLDL(@"Наверх");
    pill.accessibilityTraits = UIAccessibilityTraitButton;
    __weak typeof(self) ws = self;
    [pill addAction:[UIAction actionWithHandler:^(__unused UIAction *a) {
        CLDSettingsViewController *me = ws;
        UIScrollView *sv = me.scroll;
        if (!sv) return;
        CGFloat top = -sv.adjustedContentInset.top, from = sv.contentOffset.y;
        if (!CLDMd()) { [sv setContentOffset:CGPointMake(0, top) animated:YES]; return; }
        if (CLDMenuCalm()) { [sv setContentOffset:CGPointMake(0, top) animated:NO]; return; }
        [sv setContentOffset:sv.contentOffset animated:NO];   // a glide stops where it is
        __weak UIScrollView *wsv = sv;
        __weak CLDSettingsViewController *wme = me;
        // 24.12 (owner: «плавно вверх перекидывать, а не резко»): the reference's length, but the curve that also sets off gently
        CLDMotionRun(me, @"top", MIN(0.85, 0.4 + (from - top) / 2200.0), ^(CGFloat x) {
            UIScrollView *s = wsv;
            if (s.isTracking) { if (wme) CLDMotionStop(wme, @"top"); return; }
            s.contentOffset = CGPointMake(0, from + (top - from) * CLDCurveAt(0.45, 0, 0.1, 1, x));
        }, nil);
    }] forControlEvents:UIControlEventTouchUpInside];
    pill.alpha = 0;
    pill.hidden = YES;
    _dock = pill;
    return pill;
}
- (void)scrollViewDidScroll:(UIScrollView *)sv {
    if (sv != self.scroll) return;
    [self updateDock:YES];
    [self updateTopScrim];
    // 22.12 (owner: «верхняя панелька с формами чуть больше выезжает»): pulled down, the brand and the lane stay at the top and
    // the sky with its shapes grows under them, as in the reference
    CLDHeroHeader *hh = _heroHeader;
    if (hh.window && CLDTheme.shared.design == CLDDesignMaterial) {   // Liquid Glass keeps its own look
        CGFloat p = MAX(0, -(sv.contentOffset.y + sv.adjustedContentInset.top));
        hh.pull = p;
        UIView *lane = _heroView;
        CGAffineTransform t = p > 0 ? CGAffineTransformMakeTranslation(0, -hh.pull) : CGAffineTransformIdentity;
        if (lane && !CGAffineTransformEqualToTransform(lane.transform, t)) lane.transform = t;
    }
}
// 22.12 (owner, photos 335700/335706/335707: the account capsule ran under the clock, a row «Насыщенность 90%» showed between
// the floating back and search buttons): the menus with their own header (MD3, Liquid Glass, Nothing) had nothing under the
// status bar, so whatever scrolled up stayed readable there. As the reference's top bar: once the list moves, a band of the
// page's own colour covers the status bar — on a page also the floating buttons' row — and fades out under it.
- (void)updateTopScrim {
    if (!self.isViewLoaded) return;
    if (![self designerLayout]) { _topScrim.hidden = YES; _barTitle.hidden = YES; return; }
    if (!_topScrim) {
        _topScrim = [UIView new];
        _topScrim.userInteractionEnabled = NO;
        CAGradientLayer *g = [CAGradientLayer layer];
        g.name = @"cld.scrim";
        [_topScrim.layer addSublayer:g];
    }
    if (_topScrim.superview != self.view || [self.view.subviews indexOfObject:_topScrim] != [self.view.subviews indexOfObject:self.scroll] + 1)
        [self.view insertSubview:_topScrim aboveSubview:self.scroll];   // over the list, under the buttons, the dock and the banners
    CGFloat safe = self.view.safeAreaInsets.top, W = self.view.bounds.size.width, fade = 18;
    UIView *fb = self.floatBack;
    CGFloat band = self.page && fb && !fb.hidden && fb.superview == self.view ? MAX(safe, CGRectGetMaxY(fb.frame) + 10) : safe;
    CGRect f = CGRectMake(0, 0, W, band + fade);
    CAGradientLayer *g = (CAGradientLayer *)_topScrim.layer.sublayers.firstObject;
    UIColor *bg = CLDTheme.shared.bg;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (!CGRectEqualToRect(_topScrim.frame, f)) { _topScrim.frame = f; g.frame = _topScrim.bounds; }
    g.colors = @[(id)bg.CGColor, (id)bg.CGColor, (id)[bg colorWithAlphaComponent:0].CGColor];
    g.locations = @[@0, @(band / (band + fade)), @1];
    [CATransaction commit];
    CGFloat into = self.scroll.contentOffset.y + self.scroll.adjustedContentInset.top;
    _topScrim.alpha = MIN(1, MAX(0, into / 14));
    _topScrim.hidden = NO;
    [self mdBarTitleNow];
}
- (void)updateDock:(BOOL)animated {
    UIView *hero = _heroView;
    // 24.12 (bug report: «текст мешает зайти в поиск в настройках»): asked before the list had its first layout, a hero of no height
    // counted as scrolled away, and nothing asked again: the capsule lay over the header until the next scroll
    CGFloat scrolled = self.scroll.contentOffset.y + self.scroll.adjustedContentInset.top;
    BOOL want = hero.window && !self.page && CLDDesignerLook() && hero.bounds.size.height > 64 && scrolled > 24
        && [hero convertRect:hero.bounds toView:self.scroll].origin.y + hero.bounds.size.height - 64 < self.scroll.contentOffset.y + self.scroll.adjustedContentInset.top;
    if (want == _dockShown) return;
    _dockShown = want;
    if (!want && !_dock) return;
    UIControl *d = [self dockView];
    [self.view bringSubviewToFront:d];
    if (want) {
        d.hidden = NO;
        if (!animated || CLDMenuCalm()) { CLDMotionStop(d, @"dock"); d.alpha = 1; d.transform = CGAffineTransformIdentity; return; }
        if (CLDMd()) {   // from 18 above and 0.85, on the default spatial spring: a scroll back and forth turns it round where it is
            if (d.alpha < 0.01) d.transform = CGAffineTransformScale(CGAffineTransformMakeTranslation(0, -18), 0.85, 0.85);
            CLDSpringRun(CLDSpringSlowEffect, ^{ d.alpha = 1; }, nil);
            CLDSpringRun(CLDSpringDefault, ^{ d.transform = CGAffineTransformIdentity; }, nil);
            return;
        }
        d.alpha = 0;
        d.transform = CGAffineTransformScale(CGAffineTransformMakeTranslation(0, -18), 0.85, 0.85);
        [UIView animateWithDuration:0.32 delay:0 usingSpringWithDamping:0.72 initialSpringVelocity:0.6
                            options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                         animations:^{ d.alpha = 1; d.transform = CGAffineTransformIdentity; } completion:nil];
    } else {
        if (!animated || CLDMenuCalm()) { CLDMotionStop(d, @"dock"); d.alpha = 0; d.hidden = YES; return; }
        __weak typeof(self) ws = self;
        if (CLDMd()) {
            CLDSpringRun(CLDSpringDefault, ^{ d.transform = CGAffineTransformScale(CGAffineTransformMakeTranslation(0, -14), 0.9, 0.9); }, nil);
            CLDSpringRun(CLDSpringSlowEffect, ^{ d.alpha = 0; }, ^{ CLDSettingsViewController *me = ws; if (me && !me->_dockShown) d.hidden = YES; });
            return;
        }
        [UIView animateWithDuration:0.18 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionCurveEaseIn
                         animations:^{ d.alpha = 0; d.transform = CGAffineTransformScale(CGAffineTransformMakeTranslation(0, -14), 0.9, 0.9); }
                         completion:^(__unused BOOL f) { CLDSettingsViewController *me = ws; if (me && !me->_dockShown) d.hidden = YES; }];
    }
}
// 21.12 (the reference 2.5.2 heroCard): the hero's lane — Канал / Чат / Исходники, 86 pt high, widths 1.55 : 1 : 1, 8 apart,
// each with its own corners ([28,16,16,24], [18,18,18,18], [16,28,24,16] from the top left clockwise); MD3 colours are the
// reference's harmonics of the seed, Liquid Glass the calibrated photo's.
static const CGFloat kLaneHigh = 86, kLaneGap = 4;   // under the brand; the sky ends 44 over its foot
- (UIView *)heroLane {
    BOOL glass = CLDTheme.shared.design == CLDDesignGlass;
    UIColor *ch = glass ? [CLDTheme glassPaint:CLDPaintLinkDeep light:CLDTheme.shared.glassLight] : [CLDTheme harmonicTurn:18 chroma:38 darkTone:30];
    UIColor *fo = glass ? [CLDTheme glassPaint:CLDPaintLinkMid light:CLDTheme.shared.glassLight] : [CLDTheme harmonicTurn:-24 chroma:34 darkTone:48];
    UIColor *sr = glass ? [CLDTheme glassPaint:CLDPaintLinkPale light:CLDTheme.shared.glassLight] : [CLDTheme harmonicTurn:44 chroma:42 darkTone:84];
    const CGFloat c1[4] = { 28, 16, 16, 24 }, c2[4] = { 18, 18, 18, 18 }, c3[4] = { 16, 28, 24, 16 };
    CLDHeaderLink *a = [[CLDHeaderLink alloc] initWithTitle:CLDL(@"Канал") symbol:@"paperplane.fill" fill:ch wide:YES corners:c1 url:@"https://t.me/SkyTok_Mod"];
    CLDHeaderLink *b = [[CLDHeaderLink alloc] initWithTitle:CLDL(@"Чат") symbol:@"person.2.fill" fill:fo wide:NO corners:c2 url:@"https://t.me/SkyTok_Chat"];
    CLDHeaderLink *c = [[CLDHeaderLink alloc] initWithTitle:CLDL(@"Исходники") symbol:@"arrow.triangle.branch" fill:sr wide:NO corners:c3 url:@"https://git.skytok.site/skytok/SkyTok"];
    UIView *lane = [UIView new];
    for (UIView *v in @[a, b, c]) { v.translatesAutoresizingMaskIntoConstraints = NO; [lane addSubview:v]; }
    [NSLayoutConstraint activateConstraints:@[
        [lane.heightAnchor constraintEqualToConstant:kLaneHigh],
        [a.leadingAnchor constraintEqualToAnchor:lane.leadingAnchor],
        [b.leadingAnchor constraintEqualToAnchor:a.trailingAnchor constant:8],
        [c.leadingAnchor constraintEqualToAnchor:b.trailingAnchor constant:8],
        [c.trailingAnchor constraintEqualToAnchor:lane.trailingAnchor],
        [b.widthAnchor constraintEqualToAnchor:c.widthAnchor],
        [a.widthAnchor constraintEqualToAnchor:b.widthAnchor multiplier:1.55],
    ]];
    for (UIView *v in @[a, b, c]) {
        [v.topAnchor constraintEqualToAnchor:lane.topAnchor].active = YES;
        [v.bottomAnchor constraintEqualToAnchor:lane.bottomAnchor].active = YES;
    }
    return lane;
}
- (UIView *)homeLinks {
    if (CLDDesignerLook()) return [self heroLane];
    CLDArtTile *(^link)(NSString *, NSString *, CLDArtTone, NSString *) = ^CLDArtTile *(NSString *title, NSString *sym, CLDArtTone tone, NSString *url) {
        CLDArtTile *t = [[CLDArtTile alloc] initWithTitle:title subtitle:nil symbol:sym tone:tone];
        t.onTap = ^{ [UIApplication.sharedApplication openURL:[NSURL URLWithString:url] options:@{} completionHandler:nil]; };
        return t;
    };
    return [self tileRow:@[
        link(CLDL(@"Канал"), @"paperplane.fill", CLDArtToneDeep, @"https://t.me/SkyTok_Mod"),
        link(CLDL(@"Чат"), @"bubble.left.and.bubble.right.fill", CLDArtToneAltDeep, @"https://t.me/SkyTok_Chat"),
        link(CLDL(@"Исходники"), @"arrow.triangle.branch", CLDArtToneLight, @"https://git.skytok.site/skytok/SkyTok"),
    ] height:96];
}
- (UIView *)homeSwitches {
    __weak typeof(self) ws = self;
    if (CLDDesignerLook()) {   // 21.12 (the reference quick chips; the Liquid Glass photo): 2×2, 96 high, 8 apart
        // held, a chip tells what it does
        CLDQuickChip *ghost = [[CLDQuickChip alloc] initWithTitle:CLDL(@"Призрак") symbol:@"eye.slash.fill" key:@"feature.ghost" gear:nil];
        CLDQuickChip *fast = [[CLDQuickChip alloc] initWithTitle:CLDL(@"Быстрый режим") symbol:@"speedometer" key:@"perf.mode" gear:nil];
        CLDQuickChip *sb = [[CLDQuickChip alloc] initWithTitle:CLDL(@"Спонсор-блок") symbol:@"forward.fill" key:@"sponsor.skip"
                                                          gear:^{ [ws openFunctionPage:[@"fn:" stringByAppendingString:CLDL(@"Спонсор-блок")]]; }];
        CLDQuickChip *sick = [[CLDQuickChip alloc] initWithTitle:CLDL(@"Укачивание") symbol:@"circle.circle" key:@"fun.motionCues" gear:nil];
        // 24.12 (Saved 337186: «в md3 автоогонёк в главном меню сразу виден, а в ликвид глас его нет»)
        CLDQuickChip *streak = [[CLDQuickChip alloc] initWithTitle:CLDL(@"Авто огонёк") symbol:@"flame.fill" key:@"feature.streak"
                                                              gear:^{ [ws openSection:CLDL(@"Огонёк") from:nil]; }];
        CLDQuickChip *gone = [[CLDQuickChip alloc] initWithTitle:CLDL(@"Удалённые сообщения") symbol:@"envelope.open.fill" key:@"feature.keepDeleted"
                                                            gear:^{ [ws openSection:CLDL(@"Приватность") from:nil]; }];
        // Material 3 has the reference's four: the streak and the deleted messages have tiles and rows of their own a tap away
        NSArray *lines = CLDMd() ? @[@[ghost, fast], @[sb, sick]] : @[@[ghost, streak], @[gone, fast], @[sb, sick]];
        UIStackView *grid = [UIStackView new];
        for (NSArray<UIView *> *line in lines) [grid addArrangedSubview:[self tileRow:line height:CLDMd() ? CLDHigh(96) : 96]];
        grid.axis = UILayoutConstraintAxisVertical;
        grid.spacing = 8;
        return grid;
    }
    CLDArtTile *(^sw)(NSString *, NSString *, NSString *, NSString *, CLDArtTone, NSString *) =
        ^CLDArtTile *(NSString *title, NSString *sub, NSString *sym, NSString *key, CLDArtTone tone, NSString *section) {
        CLDArtTile *t = [[CLDArtTile alloc] initWithTitle:title subtitle:sub symbol:sym tone:tone];
        t.titleSize = 17;
        [t addSwitchOn:[CLDSettings.shared boolForKey:key] changed:^(BOOL on) { [CLDSettings.shared setBoolFromTouch:on forKey:key]; }];
        t.onTap = ^{ [ws openSection:section from:nil]; };
        return t;
    };
    NSString *streakSub = [CLDSettings.shared boolForKey:@"feature.streak"]
        ? [NSString stringWithFormat:@"%@ • %@", CLDL(@"каждый день"), [[self streakContentName] lowercaseString]] : CLDL(@"продлевает за тебя");
    CLDArtTile *ghost = sw(CLDL(@"Призрак"), CLDL(@"Не видно в онлайн"), @"eye.slash.fill", @"feature.ghost", CLDArtToneLight, CLDL(@"Приватность"));
    CLDArtTile *streak = sw(CLDL(@"Авто огонёк"), streakSub, @"flame.fill", @"feature.streak", CLDArtToneLight, CLDL(@"Огонёк"));
    CLDArtTile *gone = sw(CLDL(@"Удалённые сообщения"), CLDL(@"Видны сообщения, которые удалены"), @"envelope.open.fill", @"feature.keepDeleted", CLDArtToneLight, CLDL(@"Приватность"));
    CLDArtTile *kon = sw(CLDL(@"Конаты"), CLDL(@"Бегают по экрану"), nil, @"feature.konata", CLDArtToneLight, CLDL(@"Смифняфки"));
    kon.art = [CLDKonataArt new];
    UIStackView *all = [[UIStackView alloc] initWithArrangedSubviews:@[[self tileRow:@[ghost, streak] height:112], [self tileRow:@[gone, kon] height:112]]];
    all.axis = UILayoutConstraintAxisVertical;
    all.spacing = 8;
    return all;
}
#pragma mark - the Material 3 home (22.12, owner: «меню должно по коду выглядеть 1 в 1 как эталон»)

- (void)openSection:(NSString *)section sub:(NSString *)sub {
    CLDHapticSelect();
    CLDSettingsViewController *pg = [CLDSettingsViewController new];
    pg.page = section;
    pg.subpage = sub;
    pg.uiSnapshot = self.uiSnapshot;
    pg.contextAweme = self.contextAweme;
    [self.navigationController pushViewController:pg animated:YES];
}
// The reference's appearanceTile: a 66 pt cookie with «Aa», the name with the base colours under it, two 34 pt buttons one
// over the other (the theme, all of «Оформление»), the three designs as buttons of their own.
- (UIView *)materialLookCard {
    CLDTheme *t = CLDTheme.shared;
    __weak typeof(self) ws = self;
    const CGFloat round[4] = { 28, 28, 28, 28 };
    CLDCornerBox *card = [[CLDCornerBox alloc] initWithCorners:round fill:t.surface];
    void (^open)(void) = ^{ [ws openSection:CLDL(@"Оформление") from:nil]; };
    card.onTap = open;
    UIView *cookie = CLDBentoCookie([CLDTheme harmonicTurn:0 chroma:t.menuLight ? 46 : 40 darkTone:t.menuLight ? 38 : 82]);
    cookie.userInteractionEnabled = NO;
    UILabel *title = [UILabel new];
    title.text = CLDL(@"Оформление");
    title.font = [t menuFontOfSize:19 weight:UIFontWeightBold];
    title.textColor = t.textPrimary;
    title.adjustsFontSizeToFitWidth = YES;
    title.minimumScaleFactor = 0.7;
    CLDSeedStrip *strip = [[CLDSeedStrip alloc] initWithCircle:34 step:40];
    strip.onPick = ^(NSInteger i) { [ws chooseMaterialSeed:i]; };
    UIButton *(^side)(NSString *, NSString *, void (^)(void)) = ^UIButton *(NSString *sym, NSString *said, void (^go)(void)) {
        CLDReachButton *b = [CLDReachButton buttonWithType:UIButtonTypeSystem];
        b.reach = UIEdgeInsetsMake(3, 5, 3, 16);   // 34 pt to look at, the card's edge and half the gap to touch
        [b setImage:[UIImage cld_glyph:sym box:18] forState:UIControlStateNormal];
        b.tintColor = t.textPrimary;
        b.backgroundColor = CLDBentoMix(t.surface, t.textPrimary, 0.09);
        b.layer.cornerRadius = 12;
        b.layer.cornerCurve = kCACornerCurveContinuous;
        b.accessibilityLabel = said;
        [b addAction:[UIAction actionWithHandler:^(__unused UIAction *a) { go(); }] forControlEvents:UIControlEventTouchUpInside];
        return b;
    };
    UIButton *theme = side(@"flare", CLDL(@"Тема"), ^{ [ws openSection:CLDL(@"Оформление") sub:CLDL(@"Тема")]; });
    UIButton *gear = side(@"gearshape", CLDL(@"Оформление"), open);
    CLDSegments *seg = [[CLDSegments alloc] initWithLabels:@[@"MD3", @"Glass", @"Nothing"] chosen:t.design];
    seg.apart = YES;
    seg.onPick = ^(NSInteger i) { dispatch_async(dispatch_get_main_queue(), ^{ [ws applyDesign:i]; }); };
    for (UIView *v in @[cookie, title, strip, theme, gear, seg]) { v.translatesAutoresizingMaskIntoConstraints = NO; [card addSubview:v]; }
    UILayoutGuide *mid = [UILayoutGuide new];
    [card addLayoutGuide:mid];
    [NSLayoutConstraint activateConstraints:@[
        [theme.topAnchor constraintEqualToAnchor:card.topAnchor constant:16],
        [theme.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16],
        [theme.widthAnchor constraintEqualToConstant:34], [theme.heightAnchor constraintEqualToConstant:34],
        [gear.topAnchor constraintEqualToAnchor:theme.bottomAnchor constant:6],
        [gear.trailingAnchor constraintEqualToAnchor:theme.trailingAnchor],
        [gear.widthAnchor constraintEqualToConstant:34], [gear.heightAnchor constraintEqualToConstant:34],
        [cookie.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16],
        [cookie.centerYAnchor constraintEqualToAnchor:mid.centerYAnchor],
        [cookie.widthAnchor constraintEqualToConstant:66], [cookie.heightAnchor constraintEqualToConstant:66],
        [mid.topAnchor constraintEqualToAnchor:theme.topAnchor], [mid.bottomAnchor constraintEqualToAnchor:gear.bottomAnchor],
        [title.leadingAnchor constraintEqualToAnchor:cookie.trailingAnchor constant:12],
        [title.trailingAnchor constraintLessThanOrEqualToAnchor:theme.leadingAnchor constant:-8],
        [title.topAnchor constraintEqualToAnchor:mid.topAnchor constant:2],
        [strip.leadingAnchor constraintEqualToAnchor:title.leadingAnchor constant:-3],   // the 34 pt circle stands in a 40 pt cell
        [strip.trailingAnchor constraintEqualToAnchor:theme.leadingAnchor constant:-8],
        [strip.bottomAnchor constraintEqualToAnchor:mid.bottomAnchor constant:3],
        [seg.topAnchor constraintEqualToAnchor:mid.bottomAnchor constant:14],
        [seg.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16],
        [seg.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16],
        [seg.heightAnchor constraintEqualToConstant:46],
        [seg.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-16],
    ]];
    return card;
}
- (BOOL)supportsMod {
    NSString *uid = [CLDRegistry.shared currentUID];
    if (uid) for (CLDBadgeDef *d in [CLDRegistry.shared badgeDefsForUID:uid]) if ([d.bid isEqualToString:@"supporter"]) return YES;
    return NO;
}
// The reference's supportCard: a wash of the accent across the card, a 54 pt medal with the badge, the words, ×, the button.
- (UIView *)materialSupportCard {
    CLDTheme *t = CLDTheme.shared;
    __weak typeof(self) ws = self;
    UIView *card = [UIView new];
    card.layer.cornerRadius = 24;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.clipsToBounds = YES;
    UIColor *a = CLDBentoMix(t.surface, t.menuAccent, 0.32), *b = CLDBentoMix(t.surface, t.menuAccent, 0.10);
    UIImage *wash = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(32, 32)] imageWithActions:^(UIGraphicsImageRendererContext *c) {
        CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
        CGGradientRef g = CGGradientCreateWithColors(rgb, (__bridge CFArrayRef)@[(id)a.CGColor, (id)b.CGColor], NULL);
        CGContextDrawLinearGradient(c.CGContext, g, CGPointZero, CGPointMake(32, 32), 0);
        CGGradientRelease(g); CGColorSpaceRelease(rgb);
    }];
    UIImageView *ground = [[UIImageView alloc] initWithImage:wash];
    ground.frame = card.bounds;
    ground.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [card addSubview:ground];
    UIView *medal = [UIView new];
    medal.backgroundColor = CLDBentoMix(t.surface, t.menuAccent, 0.45);
    medal.layer.cornerRadius = 27;
    CLDBadgeDef *def = [CLDRegistry.shared badgeForID:@"supporter"];
    UIImage *pic = def ? CLDBadgeIcon(def, 30) ?: CLDBadgeSymbol(def, 22) : nil;
    UIImageView *badge = [[UIImageView alloc] initWithImage:pic ?: [UIImage cld_glyph:@"heart" box:30]];
    badge.tintColor = t.menuAccent;
    badge.contentMode = UIViewContentModeScaleAspectFit;
    UILabel *title = [UILabel new];
    title.text = CLDL(@"Значок за поддержку");
    title.font = [t menuFontOfSize:17 weight:UIFontWeightBold];
    title.textColor = t.textPrimary;
    title.numberOfLines = 2;
    title.accessibilityTraits = UIAccessibilityTraitHeader;
    UILabel *body = [UILabel new];
    body.text = CLDL(@"От 200 ₽: значок саппорта, беты мода раньше всех и закрытый чат поддержавших.");
    body.font = [t menuFontOfSize:13 weight:UIFontWeightRegular];
    body.textColor = t.textMuted;
    body.numberOfLines = 0;
    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    [close setImage:[UIImage cld_glyph:@"xmark" box:20] forState:UIControlStateNormal];
    close.tintColor = t.textMuted;
    close.accessibilityLabel = CLDL(@"Закрыть");
    __weak UIView *wcard = card;
    [close addAction:[UIAction actionWithHandler:^(__unused UIAction *x) {
        [CLDSettings.shared setBool:YES forKey:@"home.supportCard.off"];
        CLDSpringRun(CLDSpringEffect, ^{ wcard.alpha = 0; }, ^{
            CLDSpringRun(CLDSpringDefault, ^{ wcard.hidden = YES; [ws.stack layoutIfNeeded]; }, ^{ [wcard removeFromSuperview]; });
        });
    }] forControlEvents:UIControlEventTouchUpInside];
    const CGFloat k[4] = { 22, 22, 22, 22 };
    CLDCornerBox *go = [[CLDCornerBox alloc] initWithCorners:k fill:t.menuAccent];
    go.waveInk = [t inkOn:t.menuAccent];
    go.onTap = ^{ [ws openSection:CLDL(@"Пожертвования") from:nil]; };
    go.isAccessibilityElement = YES;
    go.accessibilityLabel = CLDL(@"Поддержать");
    go.accessibilityTraits = UIAccessibilityTraitButton;
    UILabel *word = [UILabel new];
    word.text = CLDL(@"Поддержать");
    word.font = [t menuFontOfSize:14.5 weight:UIFontWeightMedium];
    word.textColor = go.waveInk;
    word.textAlignment = NSTextAlignmentCenter;
    for (UIView *v in @[medal, title, body, close, go]) { v.translatesAutoresizingMaskIntoConstraints = NO; [card addSubview:v]; }
    badge.translatesAutoresizingMaskIntoConstraints = word.translatesAutoresizingMaskIntoConstraints = NO;
    [medal addSubview:badge];
    [go addSubview:word];
    [NSLayoutConstraint activateConstraints:@[
        [title.topAnchor constraintEqualToAnchor:card.topAnchor constant:16],
        [title.leadingAnchor constraintEqualToAnchor:medal.trailingAnchor constant:14],
        [title.trailingAnchor constraintEqualToAnchor:close.leadingAnchor constant:-4],
        [body.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:3],
        [body.leadingAnchor constraintEqualToAnchor:title.leadingAnchor], [body.trailingAnchor constraintEqualToAnchor:title.trailingAnchor],
        [medal.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:18],
        [medal.topAnchor constraintGreaterThanOrEqualToAnchor:card.topAnchor constant:16],
        [medal.widthAnchor constraintEqualToConstant:54], [medal.heightAnchor constraintEqualToConstant:54],
        [badge.centerXAnchor constraintEqualToAnchor:medal.centerXAnchor], [badge.centerYAnchor constraintEqualToAnchor:medal.centerYAnchor],
        [badge.widthAnchor constraintEqualToConstant:30], [badge.heightAnchor constraintEqualToConstant:30],
        [close.topAnchor constraintEqualToAnchor:card.topAnchor constant:10], [close.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-10],
        [close.widthAnchor constraintEqualToConstant:44], [close.heightAnchor constraintEqualToConstant:44],
        [go.topAnchor constraintGreaterThanOrEqualToAnchor:body.bottomAnchor constant:14],
        [go.topAnchor constraintGreaterThanOrEqualToAnchor:medal.bottomAnchor constant:14],
        [go.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:18], [go.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-18],
        [go.heightAnchor constraintEqualToConstant:44],
        [go.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-16],
        [word.leadingAnchor constraintEqualToAnchor:go.leadingAnchor constant:12], [word.trailingAnchor constraintEqualToAnchor:go.trailingAnchor constant:-12],
        [word.centerYAnchor constraintEqualToAnchor:go.centerYAnchor],
    ]];
    // the medal stands in the middle of the words' height
    UILayoutGuide *words = [UILayoutGuide new];
    [card addLayoutGuide:words];
    NSLayoutConstraint *mid = [medal.centerYAnchor constraintEqualToAnchor:words.centerYAnchor];
    mid.priority = UILayoutPriorityDefaultHigh;
    NSLayoutConstraint *tight = [go.topAnchor constraintEqualToAnchor:body.bottomAnchor constant:14];
    tight.priority = UILayoutPriorityDefaultHigh;
    [NSLayoutConstraint activateConstraints:@[
        [words.topAnchor constraintEqualToAnchor:title.topAnchor], [words.bottomAnchor constraintEqualToAnchor:body.bottomAnchor], mid, tight,
    ]];
    return card;
}
// The reference's bento, tile for tile, with the mod's own sections in it.
- (void)addMaterialSections:(NSArray<NSString *> *)ordered {
    __weak typeof(self) ws = self;
    CLDTheme *t = CLDTheme.shared;
    CLDBentoTile *(^make)(NSString *, UIColor *, CGFloat, CGFloat, CGFloat, CGFloat, void (^)(void)) =
        ^CLDBentoTile *(NSString *name, UIColor *fill, CGFloat tl, CGFloat tr, CGFloat br, CGFloat bl, void (^go)(void)) {
        const CGFloat c[4] = { tl, tr, br, bl };
        CLDBentoTile *b = [[CLDBentoTile alloc] initWithTitle:name fill:fill corners:c];
        b.onTap = go;
        return b;
    };
    void (^(^door)(NSString *))(void) = ^(NSString *sec) { return ^{ [ws openSection:sec from:nil]; }; };
    UIColor *(^tone)(CGFloat, CGFloat, CGFloat) = ^UIColor *(CGFloat turn, CGFloat chroma, CGFloat dark) { return [CLDTheme harmonicTurn:turn chroma:chroma darkTone:dark]; };

    UILabel *heading = [UILabel new];
    heading.text = CLDL(@"Разделы");
    heading.font = [t menuFontOfSize:18.5 weight:UIFontWeightBold];
    heading.textColor = t.textPrimary;
    heading.accessibilityTraits = UIAccessibilityTraitHeader;
    UIView *head = [UIView new];
    heading.translatesAutoresizingMaskIntoConstraints = NO;
    [head addSubview:heading];
    [NSLayoutConstraint activateConstraints:@[
        [heading.leadingAnchor constraintEqualToAnchor:head.leadingAnchor constant:4], [heading.trailingAnchor constraintEqualToAnchor:head.trailingAnchor],
        [heading.topAnchor constraintEqualToAnchor:head.topAnchor], [heading.bottomAnchor constraintEqualToAnchor:head.bottomAnchor],
    ]];
    [self.stack setCustomSpacing:18 afterView:self.stack.arrangedSubviews.lastObject];
    [self.stack addArrangedSubview:head];
    [self.stack setCustomSpacing:10 afterView:head];

    CLDBentoTile *profile = make(CLDL(@"Профиль"), tone(-8, 36, 78), 30, 16, 16, 24, door(CLDL(@"Профиль")));
    [profile setMark:@"music.note" turn:8 where:^CGRect(CGSize s) { return CGRectMake(s.width + 18 - 146, -12, 146, 146); }];
    UIView *chip = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 30, 30)];
    chip.backgroundColor = profile.ink;
    chip.layer.cornerRadius = 9;
    chip.layer.cornerCurve = kCACornerCurveContinuous;
    UIImageView *id_ = [[UIImageView alloc] initWithImage:[UIImage cld_glyph:@"person.text.rectangle" box:20]];
    id_.tintColor = profile.fill;
    id_.center = CGPointMake(15, 15);
    [chip addSubview:id_];
    profile.badge = chip;

    CLDBentoTile *feed = make(CLDL(@"Лента и видео"), tone(26, 38, 84), 16, 30, 16, 16, door(CLDL(@"Лента и видео")));
    [feed setMarkView:CLDBentoPhone(feed.fill) turn:-14 where:^CGRect(CGSize s) { return CGRectMake(s.width + 2 - 64, (s.height - 82) / 2 + 6, 64, 82); }];
    CLDBentoTile *lock = make(CLDL(@"Приватность"), tone(-34, 36, 44), 16, 16, 16, 16, door(CLDL(@"Приватность")));
    [lock setMark:@"lock" turn:14 where:^CGRect(CGSize s) { return CGRectMake(s.width + 12 - 86, (s.height - 86) / 2 + 4, 86, 86); }];
    UIStackView *col = [[UIStackView alloc] initWithArrangedSubviews:@[feed, lock]];
    col.axis = UILayoutConstraintAxisVertical;
    col.distribution = UIStackViewDistributionFillEqually;
    col.spacing = 8;

    CLDBentoTile *burn = make(CLDL(@"Антивыгорание"), tone(14, 42, 86), 16, 16, 30, 16, ^{ [ws openFunctionPage:[@"fn:" stringByAppendingString:CLDL(@"Антивыгорание")]]; });
    burn.nameAtEnd = YES;
    [burn setMark:@"eye_open" turn:0 where:^CGRect(CGSize s) { return CGRectMake(8, (s.height - 150) / 2 + 24, 150, 150); }];

    CLDBentoTile *streak = make(CLDL(@"Огонёк"), tone(-22, 34, 30), 16, 16, 16, 30, door(CLDL(@"Огонёк")));
    [streak setMark:@"flare" turn:14 where:^CGRect(CGSize s) { return CGRectMake(s.width + 10 - 96, (s.height - 96) / 2, 96, 96); }];
    CLDBentoTile *notes = make(CLDL(@"Уведомления"), tone(40, 38, 48), 16, 16, 16, 16, ^{ [ws openSection:CLDL(@"Чаты") sub:CLDL(@"Уведомления")]; });
    [notes setMark:@"bell" turn:-12 where:^CGRect(CGSize s) { return CGRectMake(2, 2, 84, 84); }];

    BOOL spoof = [CLDSettings.shared boolForKey:@"feature.regionSpoof"];
    CLDBentoTile *region = make(CLDL(@"Регион"), tone(-42, 36, 46), 16, 30, 16, 16, ^{ CLDHapticSelect(); [ws pickCountry]; });
    [region setMark:@"public" turn:-10 where:^CGRect(CGSize s) { return CGRectMake(s.width + 10 - 86, s.height + 18 - 86, 86, 86); }];
    UILabel *flag = [UILabel new];
    NSString *country = [self regionName];
    flag.text = country.length ? [country substringWithRange:[country rangeOfComposedCharacterSequenceAtIndex:0]] : @"";
    flag.font = [UIFont systemFontOfSize:21];
    flag.alpha = spoof ? 1 : 0.45;
    [flag sizeToFit];
    region.badgeGap = 2;   // the emoji's own line is a little taller than its picture
    region.badge = flag;
    region.accessibilityHint = country;
    __weak UILabel *wflag = flag;
    [region addSwitchOn:spoof changed:^(BOOL on) {
        [CLDSettings.shared setBoolFromTouch:on forKey:@"feature.regionSpoof"];
        CLDSpringRun(CLDSpringSlowEffect, ^{ wflag.alpha = on ? 1 : 0.45; }, nil);
    }];

    CLDBentoTile *icon = make(CLDL(@"Значок"), tone(20, 38, 84), 30, 16, 16, 16, ^{ [ws openSection:CLDL(@"Оформление") sub:CLDL(@"Иконка приложения")]; });
    UIImage *(^iconOf)(NSString *) = ^UIImage *(NSString *ident) { return ident.length ? CLDResImage([@"cld_icon_" stringByAppendingString:ident]) : CLDResImage(@"cld_logo"); };
    NSString *cur = [self currentIconID];
    NSMutableArray<UIImage *> *others = [NSMutableArray array];
    for (NSString *ident in [self appIconIDs]) {
        UIImage *img = others.count < 2 && ![ident isEqualToString:cur] ? iconOf(ident) : nil;
        if (img) [others addObject:img];
    }
    [icon setMarkView:CLDBentoFan(others.count > 1 ? others[1] : nil, others.firstObject, iconOf(cur)) turn:0
                where:^CGRect(CGSize s) { return CGRectMake(0, (s.height - 64) / 2 - 4, s.width, 64); }];

    // where the reference has its plugins: what is inside stands in the row of chips
    CLDBentoTile *chats = make(CLDL(@"Чаты"), tone(-14, 28, 27), 24, 24, 24, 24, door(CLDL(@"Чаты")));
    chats.nameAtStart = YES;
    [chats setMark:@"bubble.left.and.bubble.right.fill" turn:-12 where:^CGRect(CGSize s) { return CGRectMake(s.width - 4 - 84, (s.height - 84) / 2, 84, 84); }];
    chats.side = CLDBentoChips(@[[UIImage cld_glyph:@"text.bubble" box:20], [UIImage cld_glyph:@"face.smiling" box:20], [UIImage cld_glyph:@"tray.full" box:20]], chats.fill);

    CLDBentoTile *fun = make(CLDL(@"Смифняфки"), tone(32, 38, 82), 24, 24, 30, 30, door(CLDL(@"Смифняфки")));
    fun.nameAtStart = YES;
    CLDKonataArt *one = [CLDKonataArt new];
    one.single = YES;
    [fun setMarkView:one turn:0 where:^CGRect(CGSize s) { return (CGRect){ CGPointZero, s }; }];

    UIStackView *bento = [[UIStackView alloc] initWithArrangedSubviews:@[
        [self tileRow:@[profile, col] height:CLDHigh(196)],
        [self tileRow:@[burn] height:CLDHigh(84)],
        [self tileRow:@[streak, notes] height:CLDHigh(94)],
        [self tileRow:@[region, icon] height:CLDHigh(98)],
        [self tileRow:@[chats] height:CLDHigh(78)],
        [self tileRow:@[fun] height:CLDHigh(78)],
    ]];
    bento.axis = UILayoutConstraintAxisVertical;
    bento.spacing = 8;
    [self.stack addArrangedSubview:bento];
    [self.stack setCustomSpacing:16 afterView:bento];
    _materialAdmin = nil;
    for (NSString *s in ordered) if ([s hasPrefix:CLDL(@"Админ-панель")]) _materialAdmin = s;
}
// The reference's updateCard: «Благодарности», then the version with «Проверить», then the settings' copies, one group with
// 28 pt outer and 6 pt inner corners, 3 apart. The mod's diagnostics and the owner's panel stand in the same group.
- (UIView *)materialFooter {
    CLDTheme *t = CLDTheme.shared;
    __weak typeof(self) ws = self;
    UILabel *(^label)(NSString *, CGFloat, UIFontWeight, UIColor *) = ^UILabel *(NSString *x, CGFloat size, UIFontWeight w, UIColor *c) {
        UILabel *l = [UILabel new];
        l.text = x;
        l.font = [t menuFontOfSize:size weight:w];
        l.textColor = c;
        l.numberOfLines = 2;
        l.adjustsFontSizeToFitWidth = YES;
        l.minimumScaleFactor = 0.75;
        l.userInteractionEnabled = NO;
        [l setContentCompressionResistancePriority:UILayoutPriorityRequired - 1 forAxis:UILayoutConstraintAxisHorizontal];
        return l;
    };
    UIImageView *(^glyph)(NSString *, CGFloat, UIColor *) = ^UIImageView *(NSString *sym, CGFloat box, UIColor *c) {
        UIImageView *v = [[UIImageView alloc] initWithImage:[UIImage cld_glyph:sym box:box]];
        v.tintColor = c;
        [v setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [v setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        return v;
    };
    UIStackView *all = [UIStackView new];
    all.axis = UILayoutConstraintAxisVertical;
    all.spacing = 3;
    CLDCornerBox *(^box)(CGFloat, CGFloat, CGFloat, CGFloat, UIColor *) = ^CLDCornerBox *(CGFloat a, CGFloat b, CGFloat c, CGFloat d, UIColor *fill) {
        const CGFloat k[4] = { a, b, c, d };
        return [[CLDCornerBox alloc] initWithCorners:k fill:fill];
    };
    void (^fill)(UIView *, UIView *, CGFloat, CGFloat) = ^(UIView *b, UIView *row, CGFloat left, CGFloat right) {
        row.translatesAutoresizingMaskIntoConstraints = NO;
        [b addSubview:row];
        [NSLayoutConstraint activateConstraints:@[
            [row.leadingAnchor constraintEqualToAnchor:b.leadingAnchor constant:left],
            [row.trailingAnchor constraintEqualToAnchor:b.trailingAnchor constant:-right],
            [row.centerYAnchor constraintEqualToAnchor:b.centerYAnchor],
            [b.heightAnchor constraintGreaterThanOrEqualToAnchor:row.heightAnchor constant:20],
        ]];
    };
    void (^line)(NSString *, NSString *, BOOL, BOOL, void (^)(void)) = ^(NSString *sym, NSString *name, BOOL first, BOOL lit, void (^go)(void)) {
        UIColor *ground = lit ? t.menuAccent : t.surface, *ink = lit ? [t inkOn:t.menuAccent] : t.textPrimary;
        CLDCornerBox *b = first ? box(28, 28, 6, 6, ground) : box(6, 6, 6, 6, ground);
        b.waveInk = ink;
        UIStackView *r = [[UIStackView alloc] initWithArrangedSubviews:@[glyph(sym, 22, lit ? ink : t.menuAccent), label(name, 15.5, UIFontWeightBold, ink)]];
        r.spacing = 14;
        r.alignment = UIStackViewAlignmentCenter;
        r.userInteractionEnabled = NO;
        fill(b, r, 18, 16);
        [b.heightAnchor constraintGreaterThanOrEqualToConstant:58].active = YES;
        b.onTap = go;
        b.isAccessibilityElement = YES;
        b.accessibilityLabel = name;
        b.accessibilityTraits = UIAccessibilityTraitButton;
        [all addArrangedSubview:b];
    };
    // 24.12 (Saved 338059: «если ты задонатил и у тебя есть саппорт, меню пожертвований пропадает»): the card above was the only
    // door to the donations here, and it goes with the badge or with its ×. The line stays for everyone.
    line(@"heart", CLDL(@"Поддержать SkyTok"), YES, NO, ^{ [ws openSection:CLDL(@"Пожертвования") from:nil]; });
    line(@"person.2", CLDL(@"Благодарности"), NO, NO, ^{ [ws openThanks]; });
    line(@"doc.text.magnifyingglass", CLDL(@"Диагностика"), NO, NO, ^{ [ws openSection:CLDL(@"Разделы") from:nil]; });
    NSString *admin = _materialAdmin;
    if (admin) line(@"shield.lefthalf.filled", CLDL(@"Админ панель"), NO, NO, ^{ [ws openSection:admin from:nil]; });
    NSString *newer = CLDUpdateAvailable();
    if (newer) line(@"square.and.arrow.down", [NSString stringWithFormat:CLDL(@"Вышла версия %@"), newer], NO, YES, ^{ [ws openPatcher]; });

    CLDCornerBox *ver = box(6, 6, 6, 6, t.surface);
    NSString *name = CLDUpdateName();
    UIStackView *words = [[UIStackView alloc] initWithArrangedSubviews:@[label([@"SkyTok " stringByAppendingString:CLDVersionString()], 15.5, UIFontWeightBold, t.textPrimary)]];
    if (name.length) [words addArrangedSubview:label(name, 12.5, UIFontWeightRegular, t.textMuted)];
    words.axis = UILayoutConstraintAxisVertical;
    UIButton *info = [UIButton buttonWithType:UIButtonTypeSystem];
    [info setImage:[UIImage cld_glyph:@"info.circle" box:24] forState:UIControlStateNormal];
    info.tintColor = t.textMuted;
    info.accessibilityLabel = CLDL(@"Подробнее");
    [info.widthAnchor constraintEqualToConstant:44].active = YES;
    [info.heightAnchor constraintEqualToConstant:44].active = YES;
    [info addAction:[UIAction actionWithHandler:^(__unused UIAction *a) { [ws showVersionInfo]; }] forControlEvents:UIControlEventTouchUpInside];
    CLDCornerBox *check = box(21, 21, 21, 21, t.menuAccent);
    UIColor *onAccent = [t inkOn:t.menuAccent];
    check.waveInk = onAccent;
    UILabel *cl = label(CLDL(@"Проверить"), 14, UIFontWeightBold, onAccent);
    cl.numberOfLines = 1;
    UIStackView *cr = [[UIStackView alloc] initWithArrangedSubviews:@[glyph(@"update", 18, onAccent), cl]];
    cr.spacing = 8;
    cr.alignment = UIStackViewAlignmentCenter;
    cr.userInteractionEnabled = NO;
    fill(check, cr, 14, 16);
    [check.heightAnchor constraintEqualToConstant:42].active = YES;
    check.onTap = ^{ [ws checkUpdateNow]; };
    check.isAccessibilityElement = YES;
    check.accessibilityLabel = CLDL(@"Проверить");
    check.accessibilityTraits = UIAccessibilityTraitButton;
    [check setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [cr setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [words setContentHuggingPriority:1 forAxis:UILayoutConstraintAxisHorizontal];
    [cl setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *vr = [[UIStackView alloc] initWithArrangedSubviews:@[words, info, check]];
    vr.alignment = UIStackViewAlignmentCenter;
    vr.spacing = 6;
    fill(ver, vr, 18, 12);
    [ver.heightAnchor constraintGreaterThanOrEqualToConstant:72].active = YES;
    [all addArrangedSubview:ver];

    UIStackView *pair = [UIStackView new];
    pair.distribution = UIStackViewDistributionFillEqually;
    pair.spacing = 3;
    void (^copy)(NSString *, NSString *, CLDCornerBox *, void (^)(void)) = ^(NSString *sym, NSString *what, CLDCornerBox *b, void (^go)(void)) {
        UIStackView *r = [[UIStackView alloc] initWithArrangedSubviews:@[glyph(sym, 18, t.menuAccent), label(what, 13.5, UIFontWeightBold, t.textPrimary)]];
        r.spacing = 8;
        r.alignment = UIStackViewAlignmentCenter;
        r.userInteractionEnabled = NO;
        r.translatesAutoresizingMaskIntoConstraints = NO;
        [b addSubview:r];
        [NSLayoutConstraint activateConstraints:@[
            [r.centerXAnchor constraintEqualToAnchor:b.centerXAnchor], [r.centerYAnchor constraintEqualToAnchor:b.centerYAnchor],
            [r.leadingAnchor constraintGreaterThanOrEqualToAnchor:b.leadingAnchor constant:10],
            [r.trailingAnchor constraintLessThanOrEqualToAnchor:b.trailingAnchor constant:-10],
            [b.heightAnchor constraintGreaterThanOrEqualToAnchor:r.heightAnchor constant:14],
        ]];
        b.onTap = go;
        b.isAccessibilityElement = YES;
        b.accessibilityLabel = what;
        b.accessibilityTraits = UIAccessibilityTraitButton;
        [pair addArrangedSubview:b];
    };
    copy(@"square.and.arrow.up", CLDL(@"Экспорт настроек"), box(6, 6, 6, 28, t.surface), ^{ [ws exportSettings]; });
    copy(@"square.and.arrow.down", CLDL(@"Импорт настроек"), box(6, 6, 28, 6, t.surface), ^{ [ws importSettings]; });
    [pair.heightAnchor constraintGreaterThanOrEqualToConstant:52].active = YES;
    [all addArrangedSubview:pair];
    return all;
}
// «Благодарности»: the people behind the mod, a part of the support page.
- (void)openThanks {
    CLDHapticSelect();
    CLDSettingsViewController *pg = [CLDSettingsViewController new];
    pg.page = CLDL(@"Пожертвования");
    pg.startAt = CLDL(@"Поддержать команду");
    pg.uiSnapshot = self.uiSnapshot;
    pg.contextAweme = self.contextAweme;
    [self.navigationController pushViewController:pg animated:YES];
}
// A page opened at one of its groups: its heading comes under the buttons once the page is laid out.
- (void)goToStart {
    NSString *want = _startAt;
    _startAt = nil;
    if (!want.length) return;
    [self.view layoutIfNeeded];
    for (UIView *v in self.stack.arrangedSubviews) {
        for (UIView *l in v.subviews) {
            if (![l isKindOfClass:UILabel.class] || ![((UILabel *)l).text isEqualToString:want]) continue;
            CGFloat top = [v convertRect:v.bounds toView:self.scroll].origin.y - 78, inset = self.scroll.adjustedContentInset.top;
            CGFloat last = MAX(-inset, self.scroll.contentSize.height + self.scroll.adjustedContentInset.bottom - self.scroll.bounds.size.height);
            [self.scroll setContentOffset:CGPointMake(0, MIN(last, MAX(-inset, top))) animated:!CLDMenuCalm()];
            return;
        }
    }
}
- (void)showVersionInfo {
    __weak typeof(self) ws = self;
    NSString *name = CLDUpdateName();
    BOOL release = CLDReleaseVersion() != nil;
    NSString *msg = [NSString stringWithFormat:@"SkyTok %@\n%@%@TikTok %@\n%@", CLDVersionString(), name.length ? name : @"",
                     name.length ? @"\n" : @"", CLD_TIKTOK_VERSION, release ? CLDL(@"релиз") : CLDL(@"бета")];
    [CLDSheet showConfirmFrom:self title:CLDL(@"Версия") message:msg confirmTitle:CLDL(@"Проверить") cancelTitle:CLDL(@"Закрыть")
                    onConfirm:^{ [ws checkUpdateNow]; }];
}
- (UIView *)designerLookCard {
    if (CLDTheme.shared.design == CLDDesignMaterial) return [self materialLookCard];
    CLDTheme *t = CLDTheme.shared;
    __weak typeof(self) ws = self;
    UIView *card = [UIView new];
    card.backgroundColor = t.surface;
    card.layer.cornerRadius = 28;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    // 23.12 (owner: «должны быть цветным стеклом также как и сверху»): coloured matte glass; its words and icons by what is seen
    BOOL glass = t.design == CLDDesignGlass;
    UIColor *seen = glass ? CLDGlassCardUnder(card, 28) : nil, *ink = seen ? [t inkOn:seen] : nil;
    UIImageView *aa = [[UIImageView alloc] initWithImage:[UIImage cld_symbol:@"paintpalette.fill" size:22 weight:UIImageSymbolWeightSemibold]];   // mockup 11
    aa.tintColor = ink ?: t.menuAccent;
    aa.contentMode = UIViewContentModeCenter;
    [aa.widthAnchor constraintEqualToConstant:30].active = YES;
    [aa.heightAnchor constraintEqualToConstant:30].active = YES;
    UILabel *title = [UILabel new];
    title.text = CLDL(@"Оформление");
    title.font = [t menuTitleOfSize:22 weight:UIFontWeightHeavy];
    title.textColor = ink ?: t.textPrimary;
    // 21.12 («Небо 02», mockup 11): the Material base colours right on the card (the reference's appearancePaletteStrip),
    // the old five accent dots gave way to them; the accents stay on «Оформление»
    CLDSeedStrip *strip = [[CLDSeedStrip alloc] initWithCircle:34 step:44];
    strip.onPick = ^(NSInteger i) { [ws chooseMaterialSeed:i]; };
    UIStackView *words = [[UIStackView alloc] initWithArrangedSubviews:@[title]];
    words.axis = UILayoutConstraintAxisVertical;
    words.alignment = UIStackViewAlignmentLeading;
    UIButton *gear = [UIButton buttonWithType:UIButtonTypeSystem];
    [gear setImage:[UIImage cld_symbol:@"gearshape.fill" size:19 weight:UIImageSymbolWeightSemibold]
          forState:UIControlStateNormal];
    gear.tintColor = ink ?: t.menuAccent;
    gear.backgroundColor = ink ? [ink colorWithAlphaComponent:0.12] : t.accentPillBg;
    gear.layer.cornerRadius = 14;
    gear.layer.cornerCurve = kCACornerCurveContinuous;
    gear.accessibilityLabel = CLDL(@"Оформление");
    [gear.widthAnchor constraintEqualToConstant:44].active = YES;
    [gear.heightAnchor constraintEqualToConstant:44].active = YES;
    [gear addAction:[UIAction actionWithHandler:^(__unused UIAction *a) { [ws openSection:CLDL(@"Оформление") from:nil]; }] forControlEvents:UIControlEventTouchUpInside];
    UIView *spacer = [UIView new];
    [spacer setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *top = [[UIStackView alloc] initWithArrangedSubviews:@[aa, words, spacer, gear]];
    top.alignment = UIStackViewAlignmentCenter;
    top.spacing = 14;
    if (glass) {   // 24.12: straight to the theme, as from the Material card
        UIButton *theme = [UIButton buttonWithType:UIButtonTypeSystem];
        [theme setImage:[UIImage cld_symbol:@"swatchpalette.fill" size:18 weight:UIImageSymbolWeightSemibold] forState:UIControlStateNormal];
        theme.tintColor = gear.tintColor;
        theme.backgroundColor = gear.backgroundColor;
        theme.layer.cornerRadius = 14;
        theme.layer.cornerCurve = kCACornerCurveContinuous;
        theme.accessibilityLabel = CLDL(@"Тема");
        [theme.widthAnchor constraintEqualToConstant:44].active = YES;
        [theme.heightAnchor constraintEqualToConstant:44].active = YES;
        [theme addAction:[UIAction actionWithHandler:^(__unused UIAction *a) { [ws openSection:CLDL(@"Оформление") sub:CLDL(@"Тема")]; }] forControlEvents:UIControlEventTouchUpInside];
        [top insertArrangedSubview:theme atIndex:3];
        [top setCustomSpacing:8 afterView:theme];
        [top setCustomSpacing:0 afterView:words];
        title.adjustsFontSizeToFitWidth = YES;
        title.minimumScaleFactor = 0.7;
    }
    CLDSegments *seg = [[CLDSegments alloc] initWithLabels:@[@"MD3", @"Liquid Glass", @"Nothing"] chosen:CLDTheme.shared.design];
    seg.ground = seen;
    seg.onPick = ^(NSInteger i) { dispatch_async(dispatch_get_main_queue(), ^{ [ws applyDesign:i]; }); };
    [seg.heightAnchor constraintEqualToConstant:50].active = YES;
    UIStackView *all = [[UIStackView alloc] initWithArrangedSubviews:@[top, strip, seg]];
    all.axis = UILayoutConstraintAxisVertical;
    all.spacing = 16;
    all.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:all];
    [NSLayoutConstraint activateConstraints:@[
        [all.topAnchor constraintEqualToAnchor:card.topAnchor constant:16],
        [all.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16],
        [all.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16],
        [all.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-16],
    ]];
    return card;
}
#pragma mark - the Nothing home (22.12, ~/Загрузки … nothing style/меню.png)

- (UIView *)ntTopLine {
    NSString *nick = [CLDRegistry.shared currentUsername], *uid = [CLDRegistry.shared currentUID];
    NSUInteger nb = uid ? [CLDRegistry.shared badgeDefsForUID:uid].count : 0;
    NSString *status = nb ? [NSString stringWithFormat:CLDL(@"бейджей: %lu"), (unsigned long)nb] : CLDL(@"бейджей пока нет");
    CLDNtTopLine *line = [[CLDNtTopLine alloc] initWithNick:nick.length ? [@"@" stringByAppendingString:nick] : @"SkyTok" status:status];
    __weak typeof(self) ws = self;
    __weak CLDNtTopLine *wl = line;
    line.avatar = CLDMyAvatarNow(^(UIImage *img) { wl.avatar = img; });
    line.onBack = ^{
        CLDSettingsViewController *me = ws;
        CLDHapticSelect();
        if (me.navigationController.viewControllers.firstObject == me && me.navigationController.presentingViewController) [me cldClose];
        else [me donePage];
    };
    line.onAccount = ^{ [ws openSection:CLDL(@"Мои бейджи") from:nil]; };
    line.onSearch = ^{ [ws openSearch]; };
    [line.heightAnchor constraintEqualToConstant:52].active = YES;
    return line;
}
- (UIView *)ntBrand {
    CLDNtBrand *b = [[CLDNtBrand alloc] initWithVersion:[NSString stringWithFormat:@"%@ • TikTok %@", CLDUpdateLabel(), CLD_TIKTOK_VERSION]];
    b.onLink = ^(NSInteger which) {
        NSArray *urls = @[@"https://t.me/SkyTok_Mod", @"https://t.me/SkyTok_Chat", @"https://git.skytok.site/skytok/SkyTok"];
        [UIApplication.sharedApplication openURL:[NSURL URLWithString:urls[(NSUInteger)which]] options:@{} completionHandler:nil];
    };
    __weak typeof(self) ws = self;
    b.onCloud = ^{ [ws catTap]; };
    [b.heightAnchor constraintEqualToConstant:188].active = YES;
    return b;
}
- (UIView *)ntSwitches {
    __weak typeof(self) ws = self;
    CLDNtTile *(^sw)(NSString *, NSString *, NSString *, NSString *, BOOL, NSString *) =
        ^CLDNtTile *(NSString *title, NSString *sub, NSString *sym, NSString *key, BOOL right, NSString *section) {
        CLDNtTile *t = [[CLDNtTile alloc] initWithTitle:title subtitle:sub symbol:sym key:key discRight:right big:NO];
        if (section) t.onTap = ^{ [ws openSection:section from:nil]; };
        return t;
    };
    NSString *streakSub = [CLDSettings.shared boolForKey:@"feature.streak"]
        ? [NSString stringWithFormat:@"%@ • %@", CLDL(@"каждый день"), [[self streakContentName] lowercaseString]] : CLDL(@"продлевает за тебя");
    UIStackView *all = [[UIStackView alloc] initWithArrangedSubviews:@[
        [self tileRow:@[sw(CLDL(@"Призрак"), CLDL(@"Не видно в онлайн"), @"eye.slash", @"feature.ghost", NO, nil),
                        sw(CLDL(@"Авто огонёк"), streakSub, @"flame.fill", @"feature.streak", YES, CLDL(@"Огонёк"))] height:118],
        [self tileRow:@[sw(CLDL(@"Удалённые сообщения"), CLDL(@"Видны сообщения, которые удалены"), @"text.bubble", @"feature.keepDeleted", NO, nil),
                        sw(CLDL(@"Конаты"), CLDL(@"Бегают по экрану"), @"star", @"feature.konata", YES, nil)] height:118],
    ]];
    all.axis = UILayoutConstraintAxisVertical;
    all.spacing = 8;
    return all;
}
- (UIView *)ntLookTile {
    __weak typeof(self) ws = self;
    NSString *what = [self tileStyleFor:CLDL(@"Оформление")].lastObject ?: @"";
    if (what.length) what = [[what substringToIndex:1].uppercaseString stringByAppendingString:[what substringFromIndex:1]];
    CLDNtTile *t = [[CLDNtTile alloc] initWithTitle:CLDL(@"Оформление") subtitle:what symbol:@"paintpalette.fill"
                                                key:nil discRight:YES big:NO];
    t.onTap = ^{ [ws openSection:CLDL(@"Оформление") from:nil]; };
    [t.heightAnchor constraintEqualToConstant:64].active = YES;
    return t;
}
- (void)addNothingSections:(NSArray<NSString *> *)ordered {
    __weak typeof(self) ws = self;
    CLDTheme *t = CLDTheme.shared;
    NSDictionary<NSString *, NSArray *> *art = @{   // the words under the name, the picture
        CLDL(@"Профиль"):       @[CLDL(@"Вид, аватар, рамка"), @"person.crop.circle"],
        CLDL(@"Лента и видео"): @[CLDL(@"Загрузки, обложки"), @"play.rectangle"],
        CLDL(@"Чаты"):          @[CLDL(@"Входящие, комменты"), @"text.bubble"],
        CLDL(@"Смифняфки"):     @[CLDL(@"Конаты, скримеры, аварийка"), @"face.smiling"],
    };
    NSArray *other = @[CLDL(@"Настройки мода"), CLDL(@"Разделы"), CLDL(@"Пожертвования")];
    NSArray *cards = @[CLDL(@"Приватность"), CLDL(@"Мои бейджи")];
    NSMutableArray<CLDRowView *> *rows = [NSMutableArray array];
    for (NSString *sec in ordered) {   // the list: the four of the mockup, then whatever else has no place of its own
        if ([other containsObject:sec] || [cards containsObject:sec] || [sec hasPrefix:CLDL(@"Админ-панель")]) continue;
        if ([sec isEqualToString:CLDL(@"Оформление")]) continue;   // «Оформление» is the wide tile above
        NSArray *a = art[sec];
        NSArray *st = [self tileStyleFor:sec];
        NSString *sym = a ? a[1] : st.firstObject, *what = a ? a[0] : st.lastObject;
        NSString *plain = [sym hasSuffix:@".fill"] ? [sym substringToIndex:sym.length - 5] : sym;
        if (![UIImage systemImageNamed:plain]) plain = sym;
        NSString *sub = what.length ? [[what substringToIndex:1].uppercaseString stringByAppendingString:[what substringFromIndex:1]] : nil;
        CLDRowView *r = [[CLDRowView alloc] initWithSymbol:plain title:[self tileNameFor:sec] subtitle:sub trailing:CLDTrailingNone];
        __weak CLDRowView *wr = r;
        r.onTap = ^{ [ws openSection:sec from:wr]; };
        [rows addObject:r];
    }
    UIView *partsLabel = [self sectionLabel:CLDL(@"Разделы")];
    [self.stack addArrangedSubview:partsLabel];
    [self tightenAfterSection:partsLabel];
    if (rows.count) [self.stack addArrangedSubview:[self cardWithRows:rows]];
    NSMutableArray<UIView *> *pair = [NSMutableArray array];
    NSDictionary *cardArt = @{CLDL(@"Приватность"): @[CLDL(@"Приватность"), CLDL(@"Пароль, защита"), @"lock.fill"],
                              CLDL(@"Мои бейджи"): @[CLDL(@"Бейджи"), CLDL(@"Градиент ника"), @"checkmark.seal.fill"]};
    for (NSString *sec in cards) {
        if (![ordered containsObject:sec]) continue;
        NSArray *a = cardArt[sec];
        CLDNtTile *tile = [[CLDNtTile alloc] initWithTitle:a[0] subtitle:a[1] symbol:a[2] key:nil discRight:pair.count == 1 big:NO];
        tile.onTap = ^{ [ws openSection:sec from:nil]; };
        [pair addObject:tile];
    }
    if (pair.count == 1) [pair addObject:[UIView new]];
    if (pair.count) {
        UIView *r = [self tileRow:pair height:64];
        [self.stack setCustomSpacing:8 afterView:self.stack.arrangedSubviews.lastObject];
        [self.stack addArrangedSubview:r];
    }
    NSMutableArray<NSString *> *more = [NSMutableArray array];
    for (NSString *sec in ordered) if ([other containsObject:sec] || [sec hasPrefix:CLDL(@"Админ-панель")]) [more addObject:sec];
    [more sortUsingComparator:^NSComparisonResult(NSString *x, NSString *y) {   // export, diagnostics, admin, support
        NSInteger (^rank)(NSString *) = ^NSInteger(NSString *s) {
            if ([s hasPrefix:CLDL(@"Админ-панель")]) return 2;
            NSUInteger i = [other indexOfObject:s];
            return i == 2 ? 3 : (NSInteger)i;
        };
        return [@(rank(x)) compare:@(rank(y))];
    }];
    if (!more.count) return;
    UIView *otherLabel = [self sectionLabel:CLDL(@"Другое")];
    [self.stack addArrangedSubview:otherLabel];
    [self tightenAfterSection:otherLabel];
    NSDictionary *bigArt = @{CLDL(@"Настройки мода"): @[CLDL(@"Экспорт и импорт"), @"square.and.arrow.up.on.square"],
                             CLDL(@"Разделы"): @[CLDL(@"Диагностика"), @"doc.text.magnifyingglass"],
                             CLDL(@"Пожертвования"): @[CLDL(@"Поддержать SkyTok"), @"heart"]};
    UIStackView *grid = [UIStackView new];
    grid.axis = UILayoutConstraintAxisVertical;
    grid.spacing = 8;
    for (NSUInteger i = 0; i < more.count; i += 2) {
        NSMutableArray<UIView *> *two = [NSMutableArray array];
        for (NSUInteger k = i; k < MIN(i + 2, more.count); k++) {
            NSString *sec = more[k];
            NSArray *a = bigArt[sec] ?: @[CLDL(@"Админ панель"), @"shield.lefthalf.filled"];
            CLDNtTile *tile = [[CLDNtTile alloc] initWithTitle:a[0] subtitle:nil symbol:a[1] key:nil discRight:k % 2 == 1 big:YES];
            tile.onTap = ^{ [ws openSection:sec from:nil]; };
            [two addObject:tile];
        }
        if (two.count == 1) [two addObject:[UIView new]];
        [grid addArrangedSubview:[self tileRow:two height:96]];
    }
    [self.stack addArrangedSubview:grid];
    (void)t;
}
- (UIView *)ntFooter {
    CLDTheme *t = CLDTheme.shared;
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    UIButtonConfiguration *c = [UIButtonConfiguration plainButtonConfiguration];
    c.image = [UIImage cld_symbol:@"cloud.fill" size:13 weight:UIImageSymbolWeightSemibold];
    c.imagePadding = 6;
    c.baseForegroundColor = t.textPrimary;
    NSMutableAttributedString *w = [[NSMutableAttributedString alloc] initWithString:[NSString stringWithFormat:@"SkyTok %@ • ", CLDVersionString()]
        attributes:@{NSFontAttributeName: [UIFont fontWithName:@"Georgia" size:14] ?: [UIFont systemFontOfSize:14]}];
    [w appendAttributedString:[[NSAttributedString alloc] initWithString:CLDL(@"Проверить")
        attributes:@{NSFontAttributeName: [UIFont systemFontOfSize:14 weight:UIFontWeightBold]}]];
    c.attributedTitle = w;
    b.configuration = c;
    [b addTarget:self action:@selector(checkUpdateNow) forControlEvents:UIControlEventTouchUpInside];
    [b.heightAnchor constraintEqualToConstant:52].active = YES;
    return b;
}

- (UILabel *)bigHeading:(NSString *)text {
    UILabel *l = [UILabel new];
    l.text = text;
    l.font = [CLDTheme.shared menuTitleOfSize:28 weight:UIFontWeightHeavy];
    l.textColor = CLDTheme.shared.textPrimary;
    l.accessibilityTraits = UIAccessibilityTraitHeader;
    return l;
}
// The designer's sections: «Разделы» as a bento of tiles, «Другое» as plain cards, each opening its page.
- (void)addDesignerSections:(NSArray<NSString *> *)ordered {
    if (CLDTheme.shared.design == CLDDesignMaterial) { [self addMaterialSections:ordered]; return; }
    __weak typeof(self) ws = self;
    NSDictionary<NSString *, NSArray *> *art = @{   // name on the tile, short line, picture
        CLDL(@"Профиль"):        @[CLDL(@"Профиль"), CLDL(@"Вид, аватар, рамка"), @"person.crop.circle"],
        CLDL(@"Лента и видео"):  @[CLDL(@"Лента и видео"), CLDL(@"Загрузки, обложки"), @"play.rectangle"],
        CLDL(@"Чаты"):           @[CLDL(@"Чаты"), CLDL(@"Входящие, комменты"), @"text.bubble"],
        CLDL(@"Смифняфки"):      @[CLDL(@"Смифняфки"), CLDL(@"Конаты, скримеры, аварийка"), @""],
        CLDL(@"Приватность"):    @[CLDL(@"Приватность"), CLDL(@"Пароль, защита"), @"lock"],
        CLDL(@"Мои бейджи"):     @[CLDL(@"Бейджи"), CLDL(@"Градиент ника"), @"checkmark.seal"],
        CLDL(@"Огонёк"):         @[CLDL(@"Огонёк"), CLDL(@"Продление огоньков"), @"flame"],
        CLDL(@"Настройки мода"): @[CLDL(@"Экспорт и импорт"), @"", @"square.and.arrow.up.on.square"],
        CLDL(@"Разделы"):        @[CLDL(@"Диагностика"), @"", @"doc.text.magnifyingglass"],
        CLDL(@"Пожертвования"):  @[CLDL(@"Поддержать SkyTok"), @"", @"heart"],
    };
    CLDArtTile *(^tile)(NSString *, CLDArtTone, BOOL) = ^CLDArtTile *(NSString *sec, CLDArtTone tone, BOOL right) {
        NSArray *a = art[sec];
        NSString *name = a ? a[0] : [self tileNameFor:sec];
        NSString *sub = a ? a[1] : [self tileStyleFor:sec].lastObject;
        if ([sec hasPrefix:CLDL(@"Админ-панель")]) { name = CLDL(@"Админ панель"); sub = @""; }
        NSString *sym = a ? a[2] : [self tileStyleFor:sec].firstObject;
        if ([sec hasPrefix:CLDL(@"Админ-панель")]) sym = @"shield.lefthalf.filled";
        if ([sym hasSuffix:@".fill"]) sym = [sym substringToIndex:sym.length - 5];
        if (sub.length) sub = [[sub substringToIndex:1].uppercaseString stringByAppendingString:[sub substringFromIndex:1]];
        CLDArtTile *t = [[CLDArtTile alloc] initWithTitle:name subtitle:sub symbol:sym tone:tone];
        t.nameOnRight = right;
        t.titleSize = 20;
        __weak CLDArtTile *wt = t;
        t.onTap = ^{ [ws openSection:sec from:wt]; };
        return t;
    };
    NSArray *other = @[CLDL(@"Настройки мода"), CLDL(@"Разделы"), CLDL(@"Пожертвования")];
    BOOL (^has)(NSString *) = ^BOOL(NSString *s) { return [ordered containsObject:s]; };
    NSMutableArray<NSString *> *rest = [NSMutableArray array];
    for (NSString *s in ordered) {
        if ([other containsObject:s] || [s hasPrefix:CLDL(@"Админ-панель")]) continue;
        if ([@[CLDL(@"Профиль"), CLDL(@"Лента и видео"), CLDL(@"Чаты"), CLDL(@"Смифняфки"), CLDL(@"Приватность"), CLDL(@"Мои бейджи")] containsObject:s]) continue;
        [rest addObject:s];
    }
    [self.stack addArrangedSubview:[self bigHeading:CLDL(@"Разделы")]];
    UIStackView *bento = [UIStackView new];
    bento.axis = UILayoutConstraintAxisVertical;
    bento.spacing = 8;
    if (has(CLDL(@"Профиль")) && has(CLDL(@"Лента и видео")) && has(CLDL(@"Чаты"))) {
        UIStackView *col = [[UIStackView alloc] initWithArrangedSubviews:@[tile(CLDL(@"Лента и видео"), CLDArtToneLight, NO), tile(CLDL(@"Чаты"), CLDArtToneAltDeep, NO)]];
        col.axis = UILayoutConstraintAxisVertical;
        col.distribution = UIStackViewDistributionFillEqually;
        col.spacing = 8;
        [bento addArrangedSubview:[self tileRow:@[tile(CLDL(@"Профиль"), CLDArtToneDeep, NO), col] height:244]];
    } else {
        for (NSString *s in @[CLDL(@"Профиль"), CLDL(@"Лента и видео"), CLDL(@"Чаты")]) if (has(s)) [rest insertObject:s atIndex:0];
    }
    if (has(CLDL(@"Смифняфки"))) {
        // 19.12 (owner, Saved 332172): the reference's wide tile — the name alone on the left, one konata on the right
        NSString *funName = CLDL(@"Смифняфки");
        CLDArtTile *fun = [[CLDArtTile alloc] initWithTitle:funName subtitle:nil symbol:@"" tone:CLDArtToneAltLight];
        fun.titleSize = 18;
        __weak CLDArtTile *wf = fun;
        fun.onTap = ^{ [ws openSection:funName from:wf]; };
        CLDKonataArt *one = [CLDKonataArt new];
        one.single = YES;
        fun.art = one;
        fun.accessibilityLabel = funName;
        [bento addArrangedSubview:[self tileRow:@[fun] height:78]];
    }
    NSMutableArray<CLDArtTile *> *pair = [NSMutableArray array];
    NSMutableArray<NSString *> *cards = [NSMutableArray array];
    for (NSString *s in @[CLDL(@"Приватность"), CLDL(@"Мои бейджи")]) if (has(s)) [cards addObject:s];
    // 16.12 (owner: «меню мода само должно быть 1 в 1, те же вкладки как на работах дизайнера»): the home page has the
    // designer's tiles only; «Огонёк» opens from its switch tile above, «Уведомления» live in «Чаты», «Оформление» behind
    // the gear of the look card
    for (NSString *s in rest) if ([s isEqualToString:CLDL(@"Обновление")]) [cards addObject:s];
    for (NSString *s in cards) {
        [pair addObject:tile(s, CLDArtToneCard, pair.count == 1)];
        if (pair.count == 2) { [bento addArrangedSubview:[self tileRow:pair height:100]]; pair = [NSMutableArray array]; }
    }
    if (pair.count) [bento addArrangedSubview:[self tileRow:@[pair[0], [UIView new]] height:100]];
    // 24.12 (owner: «в ликвид глас некоторых функций, которые в мд3 есть, нету»): what the Material home opens at once
    CLDArtTile *(^quick)(NSString *, NSString *, NSString *, CLDArtTone, void (^)(void)) = ^CLDArtTile *(NSString *name, NSString *sub, NSString *sym, CLDArtTone tone, void (^go)(void)) {
        CLDArtTile *t = [[CLDArtTile alloc] initWithTitle:name subtitle:sub symbol:sym tone:tone];
        t.titleSize = 20;
        t.onTap = go;
        return t;
    };
    NSString *kinds = CLDL(@"лайки, комментарии, подписчики, упоминания");
    CLDArtTile *notes = quick(CLDL(@"Уведомления"), [[kinds substringToIndex:1].uppercaseString stringByAppendingString:[kinds substringFromIndex:1]], @"bell", CLDArtToneCard,
                              ^{ [ws openSection:CLDL(@"Чаты") sub:CLDL(@"Уведомления")]; });
    CLDArtTile *region = quick(CLDL(@"Регион"), [self regionName], @"globe", CLDArtToneLight, ^{ CLDHapticSelect(); [ws pickCountry]; });
    [region addSwitchOn:[CLDSettings.shared boolForKey:@"feature.regionSpoof"] changed:^(BOOL on) { [CLDSettings.shared setBoolFromTouch:on forKey:@"feature.regionSpoof"]; }];
    CLDArtTile *icon = quick(CLDL(@"Иконка"), [self appIconName], @"app.badge", CLDArtToneCard, ^{ [ws openSection:CLDL(@"Оформление") sub:CLDL(@"Иконка приложения")]; });
    CLDArtTile *burn = quick(CLDL(@"Антивыгорание"), CLDL(@"Бережёт OLED-экран от следов кнопок"), @"circle.lefthalf.filled", CLDArtToneLight, nil);   // a tap turns it on and off
    [burn addSwitchOn:[CLDSettings.shared boolForKey:kFlagOLED] changed:^(BOOL on) { [CLDSettings.shared setBoolFromTouch:on forKey:kFlagOLED]; }];
    region.nameOnRight = burn.nameOnRight = YES;
    [bento addArrangedSubview:[self tileRow:@[notes, region] height:124]];
    [bento addArrangedSubview:[self tileRow:@[icon, burn] height:124]];
    [self.stack addArrangedSubview:bento];

    NSMutableArray<NSString *> *more = [NSMutableArray array];
    for (NSString *s in ordered) if ([other containsObject:s] || [s hasPrefix:CLDL(@"Админ-панель")]) [more addObject:s];
    [more sortUsingComparator:^NSComparisonResult(NSString *x, NSString *y) {   // export, diagnostics, admin, support
        NSInteger (^rank)(NSString *) = ^NSInteger(NSString *s) {
            if ([s hasPrefix:CLDL(@"Админ-панель")]) return 2;
            NSUInteger i = [other indexOfObject:s];
            return i == 2 ? 3 : (NSInteger)i;
        };
        return [@(rank(x)) compare:@(rank(y))];
    }];
    if (!more.count) return;
    [self.stack addArrangedSubview:[self bigHeading:CLDL(@"Другое")]];
    UIStackView *grid = [UIStackView new];
    grid.axis = UILayoutConstraintAxisVertical;
    grid.spacing = 8;
    for (NSUInteger i = 0; i < more.count; i += 2) {
        CLDArtTile *a = tile(more[i], CLDArtToneCard, NO);
        UIView *b = i + 1 < more.count ? tile(more[i + 1], CLDArtToneCard, YES) : [UIView new];
        [grid addArrangedSubview:[self tileRow:@[a, b] height:100]];
    }
    [self.stack addArrangedSubview:grid];
}

- (UIView *)quickToggles {
    UIView *(^pair)(UIView *, UIView *) = ^UIView *(UIView *a, UIView *b) {
        UIStackView *r = [[UIStackView alloc] initWithArrangedSubviews:@[a, b]];
        r.distribution = UIStackViewDistributionFillEqually;
        r.spacing = 8;
        return r;
    };
    UIStackView *all = [[UIStackView alloc] initWithArrangedSubviews:@[
        pair([self quickToggle:@"eye.slash" title:CLDL(@"Призрак") key:@"feature.ghost"
                         info:CLDL(@"Собеседник не видит, что ты прочитал сообщение, смотрел историю, заходил в профиль, печатаешь или в сети.")],
             [self quickToggle:@"speedometer" title:CLDL(@"Быстрый режим") key:@"perf.mode"
                         info:CLDL(@"Все функции остаются включёнными, тяжёлые эффекты становятся легче: размытие в движении короче и реже, Ambient смотрит на видео раз в секунду, конаты и невесомость идут на 60 кадрах, частиц вдвое меньше, ники переливаются плавно, но реже, у стеклянного таббара нет изгиба по краю.")]),
        pair([self quickToggle:@"forward.fill" title:CLDL(@"Спонсор-блок") key:@"sponsor.skip"
                         info:CLDL(@"Куски, где автор что-то рекламирует, пропускаются сами, а вернуться можно кнопкой «Вернуть». Рекламу в роликах отмечает небесный.")],
             [self quickToggle:@"car.fill" title:CLDL(@"Укачивание") key:@"fun.motionCues"
                         info:CLDL(@"точки по краям двигаются вместе с машиной")]),
    ]];
    all.axis = UILayoutConstraintAxisVertical;
    all.spacing = 8;
    return all;
}
// 2.1.54 (owner: «дизайн меню более минималистичным, без резких переходов, переизбытка цветов; штуку сверху более
// минималистичной, только с тгк и сурсами, кнопки более под цвет акцента»): a quiet surface instead of the accent fill —
// the logo and the name in one line with the version under it, and two tonal accent buttons, the channel and the sources.
- (UIView *)brandHeader {
    CLDTheme *t = CLDTheme.shared;
    UIView *card = [UIView new];
    card.backgroundColor = t.surface;
    card.layer.cornerRadius = 24;
    card.layer.cornerCurve = kCACornerCurveContinuous;

    UIImage *logo = CLDResImage(@"cld_logo");
    UIImageView *iv = [[UIImageView alloc] initWithImage:logo ? CLDAccentLogo(logo) : nil];
    iv.layer.cornerRadius = 10;
    iv.layer.cornerCurve = kCACornerCurveContinuous;
    iv.clipsToBounds = YES;
    [iv.widthAnchor constraintEqualToConstant:40].active = YES;
    [iv.heightAnchor constraintEqualToConstant:40].active = YES;
    UILabel *name = [UILabel new];
    name.text = @"SkyTok";
    name.font = [t menuTitleOfSize:24 weight:UIFontWeightSemibold];
    name.textColor = t.textPrimary;
    name.userInteractionEnabled = YES;
    [name addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(catTap)]];
    BOOL release = CLDReleaseVersion() != nil;
    UILabel *ver = [UILabel new];
    ver.text = [NSString stringWithFormat:@"%@ · %@ · TikTok %@", CLDUpdateLabel(), release ? CLDL(@"релиз") : CLDL(@"бета"), CLD_TIKTOK_VERSION];
    ver.font = [t menuFontOfSize:13 weight:UIFontWeightRegular];
    ver.textColor = t.textMuted;
    UIStackView *words = [[UIStackView alloc] initWithArrangedSubviews:@[name, ver]];
    words.axis = UILayoutConstraintAxisVertical;
    words.spacing = 0;
    UIStackView *titleRow = [[UIStackView alloc] initWithArrangedSubviews:@[iv, words]];
    titleRow.spacing = 12;
    titleRow.alignment = UIStackViewAlignmentCenter;

    UIStackView *buttons = [[UIStackView alloc] initWithArrangedSubviews:@[
        [self heroButton:@"paperplane.fill" title:CLDL(@"Канал") fill:t.accentPillBg url:@"https://t.me/SkyTok_Mod"],
        [self heroButton:@"chevron.left.forwardslash.chevron.right" title:CLDL(@"Исходники") fill:t.accentPillBg url:@"https://git.skytok.site/skytok/SkyTok"],
    ]];
    buttons.distribution = UIStackViewDistributionFillEqually;
    buttons.spacing = 8;

    UIStackView *all = [[UIStackView alloc] initWithArrangedSubviews:@[titleRow, buttons]];
    all.axis = UILayoutConstraintAxisVertical;
    all.spacing = 14;
    all.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:all];
    [NSLayoutConstraint activateConstraints:@[
        [all.topAnchor constraintEqualToAnchor:card.topAnchor constant:16],
        [all.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16],
        [all.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16],
        [all.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-16],
    ]];
    card.isAccessibilityElement = NO;
    return card;
}

static const CGFloat kListRadius = 26;   // iOS 26's inset grouped list
// The rows whose function's switch is another row of the same page (the ones on a function's own page are tied in fn:key:options:).
- (NSDictionary<NSString *, NSString *> *)rowNeeds {
    return @{
        CLDL(@"Страна"): @"feature.regionSpoof",
        CLDL(@"Таббар-капсула"): @"feature.m3TabBar", CLDL(@"Кнопка «+»"): @"feature.m3TabBar",
        CLDL(@"Кому продлевать"): @"feature.streak", CLDL(@"Время продления"): @"feature.streak",
        CLDL(@"Что отправлять"): @"feature.streak", CLDL(@"Автопрокачка огонька"): @"feature.streak",
        CLDL(@"Настройки конат"): @"feature.konata",
        CLDL(@"Скорость вращения"): @"avatar.spin",
        CLDL(@"Семейство"): kFlagGlobalFont, CLDL(@"Размер"): kFlagGlobalFont,
    };
}
- (CLDSurfaceView *)cardWithRows:(NSArray<CLDRowView *> *)rows {
    CLDTheme *t = CLDTheme.shared;
    // 2.1.24 (owner: «меню как у эталона 1:1»): Material 3 lists as the reference draws them — no card under them; every
    // row is a tile of its own, 2 pt apart, the list's ends with corners of 16 and the inner ones of 4.
    BOOL nt = t.design == CLDDesignNothing;   // 22.12 (Nothing mockups): tiles too — 18 round, 6 apart, #1C1C1C
    BOOL lg = t.design == CLDDesignGlass;     // 23.12: Liquid Glass — a SwiftUI-like list: one card, its rows with thin lines between
    BOOL m3 = CLDDesignerLook() || nt;
    CLDSurfaceView *card = [[CLDSurfaceView alloc] initWithRadius:lg ? kListRadius : m3 ? 24 : t.groupRadius];
    card.grouped = lg;
    card.elevated = !m3;
    card.light = YES;   // 2.1.9: the menu's sections — Liquid Glass without a backdrop (see CLDSurfaceView)
    card.bare = m3;
    card.translatesAutoresizingMaskIntoConstraints = NO;

    UIStackView *rowStack = [[UIStackView alloc] initWithArrangedSubviews:rows];
    rowStack.axis = UILayoutConstraintAxisVertical;
    rowStack.spacing = nt ? 6 : lg ? 0 : m3 ? 2 : 0;   // 21.12 (the reference 2.5.2 UiStyle.MATERIAL: segment gap 2)
    rowStack.translatesAutoresizingMaskIntoConstraints = NO;
    [card.contentView addSubview:rowStack];
    [NSLayoutConstraint activateConstraints:@[
        [rowStack.topAnchor constraintEqualToAnchor:card.contentView.topAnchor],
        [rowStack.bottomAnchor constraintEqualToAnchor:card.contentView.bottomAnchor],
        [rowStack.leadingAnchor constraintEqualToAnchor:card.contentView.leadingAnchor],
        [rowStack.trailingAnchor constraintEqualToAnchor:card.contentView.trailingAnchor],
    ]];
    NSDictionary<NSString *, NSString *> *needs = [self rowNeeds];
    [rows enumerateObjectsUsingBlock:^(CLDRowView *row, NSUInteger i, BOOL *stop) {
        if ([row isKindOfClass:CLDRowView.class] && row.titleText.length) [row needs:needs[row.titleText]];
        CGFloat h = [row respondsToSelector:@selector(preferredHeight)] ? [row preferredHeight] : t.rowHeight;
        [row.heightAnchor constraintEqualToConstant:h].active = YES;
        row.showSeparator = (i > 0) && (lg || !m3);
        if (lg && [row isKindOfClass:CLDRowView.class]) {
            row.tileTop = i == 0 ? kListRadius : 0;   // the card's corners, for the row's light under the finger
            row.tileBottom = i + 1 == rows.count ? kListRadius : 0;
        } else if (m3 && [row respondsToSelector:@selector(setTileFill:)]) {
            row.tileFill = nt ? t.surface2 : t.surface;
            row.tileTop = nt ? 18 : i == 0 ? 24 : 4;   // 21.12 (UiStyle.MATERIAL: outer 24, inner 4)
            row.tileBottom = nt ? 18 : i + 1 == rows.count ? 24 : 4;
        }
        [row addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(rowLongPressed:)]];
    }];
    return card;
}

// Long press on a row: its full name and what it does (owner, 0.20).
// 2.1.4 (owner ТЗ §10: «зажми любую функцию — она с красивой анимацией закрепляется в самом верху меню»): a long press
// pins / unpins the row (at most 4); «Что это» shows its description as before.
- (NSArray<NSString *> *)pinnedTitles {
    id v = [CLDSettings.shared objectForKey:@"menu.pinned"];
    return [v isKindOfClass:NSArray.class] ? v : @[];
}
- (void)rowLongPressed:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan || ![g.view isKindOfClass:CLDRowView.class]) return;
    CLDRowView *row = (CLDRowView *)g.view;
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    NSString *t = row.titleText;
    if (!t.length) return;
    BOOL pinned = [[self pinnedTitles] containsObject:t];
    __weak typeof(self) ws = self;
    [CLDSheet showActionsFrom:self title:t subtitle:nil
                      actions:@[pinned ? CLDL(@"Открепить") : CLDL(@"Закрепить наверху"), CLDL(@"Что это")]
                      symbols:@[pinned ? @"pin.slash" : @"pin.fill", @"info.circle"] destructive:-1 onPick:^(NSInteger i) {
        if (i == 1) { [ws showDetailOf:row]; return; }
        NSMutableArray *p = [[ws pinnedTitles] mutableCopy];
        if (pinned) [p removeObject:t];
        else {
            if (p.count >= 4) [p removeObjectAtIndex:0];   // at most 4: the oldest gives way
            [p addObject:t];
        }
        [CLDSettings.shared setObject:p forKey:@"menu.pinned"];
        [ws rebuild];
        // the pinned tile flies in at the top
        UIView *pins = ws.stack.arrangedSubviews.firstObject;
        if (!pinned && pins) {
            pins.transform = CGAffineTransformMakeScale(0.9, 0.9); pins.alpha = 0;
            CLDMove(CLDSpringDefault, 0.45, 0.7, ^{ pins.transform = CGAffineTransformIdentity; pins.alpha = 1; }, nil);
            [ws.scroll setContentOffset:CGPointMake(0, -ws.scroll.adjustedContentInset.top) animated:YES];
        }
    }];
}

// One pinned tile: the row's icon, name and state; a tap does what the row does (a switch flips), the pencil opens the
// section with the function's settings.
- (UIView *)pinTileFor:(CLDRowView *)row section:(NSString *)section big:(BOOL)big {
    CLDTheme *t = CLDTheme.shared;
    UIControl *tile = [UIControl new];
    tile.translatesAutoresizingMaskIntoConstraints = NO;
    BOOL toggle = row.trailingKind == CLDTrailingToggle;
    tile.backgroundColor = toggle && row.isOn ? [t.menuAccent colorWithAlphaComponent:0.28] : (t.surface2 ?: t.surface);
    tile.layer.cornerRadius = 24;
    tile.layer.cornerCurve = kCACornerCurveContinuous;
    CLDSparkChip *chip = [[CLDSparkChip alloc] initWithSymbol:row.symbolName ?: @"star" soft:!(toggle && row.isOn)];
    chip.userInteractionEnabled = NO;
    chip.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *name = [UILabel new];
    name.text = row.titleText;
    name.font = [t menuTitleOfSize:big ? 17 : 15 weight:UIFontWeightBold];
    name.textColor = t.textPrimary;
    name.numberOfLines = 2;
    name.adjustsFontSizeToFitWidth = YES;
    name.minimumScaleFactor = 0.75;
    name.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *state = [UILabel new];
    state.text = toggle ? (row.isOn ? CLDL(@"включено") : CLDL(@"выключено")) : (row.value.length ? row.value : @"");
    state.font = [t menuFontOfSize:12 weight:UIFontWeightSemibold];
    state.textColor = toggle && row.isOn ? t.menuAccent : t.textMuted;
    state.translatesAutoresizingMaskIntoConstraints = NO;
    for (UIView *v in @[chip, name, state]) [tile addSubview:v];
    [NSLayoutConstraint activateConstraints:@[
        [tile.heightAnchor constraintEqualToConstant:big ? 84 : 118],
        [chip.leadingAnchor constraintEqualToAnchor:tile.leadingAnchor constant:14],
        [chip.topAnchor constraintEqualToAnchor:tile.topAnchor constant:14],
        [chip.widthAnchor constraintEqualToConstant:36], [chip.heightAnchor constraintEqualToConstant:36],
        [name.leadingAnchor constraintEqualToAnchor:big ? chip.trailingAnchor : tile.leadingAnchor constant:big ? 12 : 14],
        [name.trailingAnchor constraintEqualToAnchor:tile.trailingAnchor constant:-40],
        big ? [name.topAnchor constraintEqualToAnchor:tile.topAnchor constant:18] : [name.topAnchor constraintEqualToAnchor:chip.bottomAnchor constant:10],
        [state.leadingAnchor constraintEqualToAnchor:name.leadingAnchor],
        [state.topAnchor constraintEqualToAnchor:name.bottomAnchor constant:2],
    ]];
    __weak typeof(self) ws = self;
    __weak CLDRowView *wr = row;
    [tile addAction:[UIAction actionWithHandler:^(__unused UIAction *a) {
        CLDHapticSelect();
        CLDRowView *r = wr;
        if (!r) return;
        if (r.trailingKind == CLDTrailingToggle) { if (r.onToggle) r.onToggle(!r.isOn); [ws rebuild]; }
        else if (r.onTap) r.onTap();
    }] forControlEvents:UIControlEventTouchUpInside];
    if (section.length) {   // the pencil: the function's section
        UIButton *pen = [UIButton buttonWithType:UIButtonTypeSystem];
        [pen setImage:[UIImage cld_symbol:@"pencil.circle.fill" size:22 weight:UIImageSymbolWeightSemibold] forState:UIControlStateNormal];
        pen.tintColor = t.menuAccent;
        pen.translatesAutoresizingMaskIntoConstraints = NO;
        [tile addSubview:pen];
        [NSLayoutConstraint activateConstraints:@[
            [pen.topAnchor constraintEqualToAnchor:tile.topAnchor constant:8],
            [pen.trailingAnchor constraintEqualToAnchor:tile.trailingAnchor constant:-8],
            [pen.widthAnchor constraintEqualToConstant:32], [pen.heightAnchor constraintEqualToConstant:32],
        ]];
        [pen addAction:[UIAction actionWithHandler:^(__unused UIAction *a) {
            CLDSettingsViewController *pg = [CLDSettingsViewController new];
            pg.page = section;
            pg.uiSnapshot = ws.uiSnapshot;
            pg.contextAweme = ws.contextAweme;
            [ws.navigationController pushViewController:pg animated:YES];
        }] forControlEvents:UIControlEventTouchUpInside];
    }
    return tile;
}
- (UIView *)pinnedArea {
    NSMutableArray<UIView *> *tiles = [NSMutableArray array];
    NSArray *titles = [self pinnedTitles];
    NSMutableArray *live = [NSMutableArray array];
    for (NSString *t in titles) if (_pinRows[t]) [live addObject:t];
    if (!live.count) return nil;
    BOOL big = live.count == 1;
    for (NSString *t in live) [tiles addObject:[self pinTileFor:_pinRows[t] section:_pinSections[t] big:big]];
    UIStackView *v = [UIStackView new];
    v.axis = UILayoutConstraintAxisVertical;
    v.spacing = 10;
    for (NSUInteger i = 0; i < tiles.count; i += 2) {
        UIStackView *h = [UIStackView new];
        h.axis = UILayoutConstraintAxisHorizontal;
        h.spacing = 10;
        h.distribution = UIStackViewDistributionFillEqually;
        [h addArrangedSubview:tiles[i]];
        if (i + 1 < tiles.count) [h addArrangedSubview:tiles[i + 1]];
        else if (!big) [h addArrangedSubview:[UIView new]];   // an odd one stays square
        [v addArrangedSubview:h];
    }
    return v;
}

- (void)showDetailOf:(CLDRowView *)row {
    if (!row) return;
    NSString *text = row.detail.length ? row.detail : row.subtitleText.length ? row.subtitleText : CLDL(@"Нажми, чтобы открыть или переключить.");
    // 2.1.48 (owner: «когда нажимаешь i для просмотра функции полностью … посередине экрана, как при нажатии на бейдж»)
    [CLDInfoCard showWithIcon:nil tint:nil title:row.titleText ?: @"" body:text details:@[]];
}

// Longer descriptions for the long press, by setting key.
+ (NSDictionary<NSString *, NSString *> *)rowDetails {
    return @{
        @"feature.accentTint": CLDL(@"Перекрашивает элементы TikTok в цвет акцента мода: лайк, кнопку подписки, полосу перемотки (волной) и т. п."),
        @"feature.m3TabBar": CLDL(@"Нижняя панель Material 3 во всю ширину: значок выбранной вкладки в пилюле, подписи под значками, «+» плашкой; подложка под панелью остаётся. Применяется после перезапуска TikTok."),
        @"tabbar.musicSecond": CLDL(@"Вторая вкладка внизу открывает музыку: поиск, «Моя волна», твои плейлисты. Выключи, и на её месте снова будут «Друзья»."),
        @"tabbar.m3Capsule": CLDL(@"Возвращает прежнюю плавающую капсулу: выбранная вкладка раскрывается с подписью, лента идёт под таббаром. Применяется после перезапуска TikTok."),
        @"feature.m3Profile": CLDL(@"Счётчики и описание профиля на плашках в тонах акцента, кнопки «Изменить» и «Поделиться» капсулами, аватарку можно поставить слева или справа. Применяется сразу."),
        @"feature.downloads": CLDL(@"«Поделиться» → «Скачать» открывает меню мода: видео или фото без водяного знака, аудио или скачивание как в TikTok. В историях появляется своя кнопка «Скачать»."),
        @"feature.hideAds": CLDL(@"Видео с пометкой «Реклама» не попадают в ленты."),
        @"feature.hideLive": CLDL(@"Прямые эфиры не попадают в ленту рекомендаций."),
        @"feature.hideAI": CLDL(@"Убирает из ленты видео, которые TikTok пометил как созданные ИИ."),
        @"comments.copyNoAt": CLDL(@"При копировании комментария берётся только его текст, без «@автор:» в начале."),
        @"badges.peer": CLDL(@"Значки другого мода TikTok. У кого они есть, тот увидит их и в SkyTok: в профиле и рядом с ником, после наших значков. Список и картинки мод берёт с сервера того мода раз в 10 минут; ник они не перекрашивают."),
        @"mood.feed": CLDL(@"Пока выбрано настроение (не «Обычный»), мод смотрит хэштеги и описание видео в ленте «Для вас» и пролистывает ролики, где нет слов этого настроения — в любых формах и на русском, украинском и английском (например, для «Грустного»: #грусть, #грустное, #sad, #тоска, #одиночество…). Если подходящих долго нет, мод предложит открыть страницу хэштега. Профили, поиск и страницы хэштегов не трогаются."),
        @"comments.repost": CLDL(@"TikTok включает репост комментариев не всем. Мод отвечает экспериментам TikTok «включено», и в меню долгого нажатия на комментарий появляется «Репост». Если окно репостов начнёт вылетать — выключи. Применяется после перезапуска."),
        @"feature.profileBanner": CLDL(@"Включает функцию TikTok «фон профиля»: «Изменить профиль» → фон. Баннер видят все. После перезапуска."),
        @"feature.ghost": CLDL(@"Собеседник не видит, что ты прочитал сообщение, смотрел историю, заходил в профиль, печатаешь или в сети."),
        @"feature.keepDeleted": CLDL(@"Сообщения, которые собеседник удалил у всех, остаются у тебя в чате полупрозрачными."),
        @"feature.regionSpoof": CLDL(@"Выбранная страна применяется к запросам TikTok, данным оператора, локали и часовому поясу после перезапуска. Показ контента зависит от сервера. При выключенной подмене обработчики региона не устанавливаются."),
        @"feature.streak": CLDL(@"Когда огонёк ждёт твоего сообщения, мод сам отправляет текст огонька людям из списка «Кому продлевать» (по умолчанию включены все, выключить можно каждого). Отправка идёт, только пока TikTok открыт: в фоне iOS не даёт ему работать."),
        @"fun.zeroG": CLDL(@"Встряхни телефон — все элементы интерфейса разлетятся и будут плавать, следуя наклону телефона. Встряхни ещё раз — всё плавно вернётся на место."),
        kFlagAvatarShape: CLDL(@"Все аватарки в TikTok — в выбранной форме. Кольца историй тоже: в цвете акцента, если история не просмотрена, серые — если просмотрена."),
        @"avatar.border": CLDL(@"Тонкий контур по форме аватарки."),
        kFlagOLED: CLDL(@"Кнопки и подпись над видео и нижняя панель раз в 20 секунд плавно сдвигаются на пару точек, чтобы не оставить след на экране. Яркость не меняется, список и свайпы не двигаются."),
        @"feature.accentSurfaces": CLDL(@"Фоны, серые плашки, кнопки и чипы TikTok (профиль, комментарии, входящие) — в светлых или тёмных тонах акцента. Текст не меняется. Полностью — после перезапуска."),
        @"feature.videoMeta": CLDL(@"Рядом с ником автора на любом видео — сколько ему и флаг страны, откуда оно выложено. На видео из профиля заменяет надпись TikTok «· N назад»."),
        @"feature.roundCovers": CLDL(@"Обложки видео в профилях, поиске и других списках — со скруглёнными углами. Степень скругления — строкой ниже."),
        @"feature.fillVideo": CLDL(@"Высокое видео растягивается на весь экран, края по бокам обрезаются. Выключи, и видео будет видно целиком, с полосами сверху и снизу. Меняется со следующего видео."),
        @"inbox.newChat": CLDL(@"Большая кнопка внизу «Входящих», которая открывает новый чат. Выключи, и она пропадёт; та же кнопка TikTok останется вверху."),
        @"avatar.hideThoughts": CLDL(@"Облачка «мыслей» над аватарками в профиле и во «Входящих». Когда скрыты, своих тоже не добавить."),
        @"feature.readAll": CLDL(@"Зажми вкладку «Входящие» — мод предложит прочитать все уведомления и чаты на сервере, чтобы счётчик не висел. Работает и с режимом призрака: на время чтения он отступает."),
        @"feature.konata": CLDL(@"Над таббаром прыгают конаты на волне цвета акцента. Нажми — звук; зажми и перетащи — после броска она упадёт обратно. Всё остальное — в «Настройки конат»."),
        @"perf.mode": CLDL(@"Все функции остаются включёнными, тяжёлые эффекты становятся легче: размытие в движении короче и реже, Ambient смотрит на видео раз в секунду, конаты и невесомость идут на 60 кадрах, частиц вдвое меньше, ники переливаются плавно, но реже, у стеклянного таббара нет изгиба по краю."),
        @"fun.motionBlur": CLDL(@"Настоящее размытие в движении: пока лента, комментарии или длинный список (например, «Входящие») прокручиваются, картинка смазывается вдоль движения — чем быстрее, тем длиннее шлейф, как выдержка у камеры. Шапка и нижняя панель остаются чёткими. Не включается в режиме энергосбережения."),
        @"feature.accentText": CLDL(@"Тёмный и серый текст TikTok и значки (иконки вкладок, кнопок) — в тёмных и приглушённых тонах акцента. Белый текст на видео не меняется. Полностью — после перезапуска."),
    };
}

// 0.38 menu: the home screen shows a tile per section (a few short contextual sections stay as
// cards); a section page shows just its own card. While searching, home lists every section.
// 19.12 (owner: «в меню мода что: сделай все по цветам и тем как их можно настроить, больше как у маргит, 1в1, те же их
// применения»): the reference's «Тема» card — AMOLED, ready themes, and «Цвета интерфейса» (a colour per role, the light
// and the dark theme each their own; CLDAccentTint.x puts them on TikTok's colour tokens, the tab bar and the controls).
static BOOL gThemeColorsOpen;
static NSArray<NSString *> *CLDThemeRoles(void) {
    return @[@"accent", @"background", @"secondary_background", @"surface", @"text", @"secondary_text", @"divider",
             @"selected_tab", @"nav_icon", @"control", @"switch", @"progress", @"profile", @"nickname"];
}
static NSString *CLDThemeRoleName(NSString *role) {
    NSDictionary *n = @{@"accent": CLDL(@"Цвет акцента"), @"background": CLDL(@"Основной фон"), @"secondary_background": CLDL(@"Дополнительный фон"),
                        @"surface": CLDL(@"Панели и карточки"), @"text": CLDL(@"Основной текст"), @"secondary_text": CLDL(@"Вторичный текст"),
                        @"divider": CLDL(@"Разделители"), @"selected_tab": CLDL(@"Выбранная вкладка"), @"nav_icon": CLDL(@"Значки навигации"),
                        @"control": CLDL(@"Активные элементы"), @"switch": CLDL(@"Включённые переключатели"), @"progress": CLDL(@"Ползунки и прогресс"),
                        @"profile": CLDL(@"Акцент профиля"), @"nickname": CLDL(@"Цвет ника")};
    return n[role] ?: role;
}
static NSString *CLDThemeRoleSymbol(NSString *role) {
    NSDictionary *n = @{@"accent": @"paintpalette", @"background": @"rectangle.fill", @"secondary_background": @"rectangle.split.1x2",
                        @"surface": @"square.stack", @"text": @"textformat", @"secondary_text": @"textformat.size.smaller",
                        @"divider": @"minus", @"selected_tab": @"dock.rectangle", @"nav_icon": @"square.grid.2x2",
                        @"control": @"hand.tap", @"switch": @"switch.2", @"progress": @"slider.horizontal.3", @"profile": @"person.crop.circle", @"nickname": @"person.text.rectangle"};
    return n[role] ?: @"circle";
}
static BOOL CLDThemeDarkNow(UIViewController *vc) {
    if (CLDTheme.shared.design == CLDDesignMaterial) return !CLDHostThemeLight();   // 22.12: the colours are TikTok's, so is the theme they are for
    UIUserInterfaceStyle st = vc.view.window.windowScene.traitCollection.userInterfaceStyle;
    if (st == UIUserInterfaceStyleUnspecified) st = UIScreen.mainScreen.traitCollection.userInterfaceStyle;
    return st != UIUserInterfaceStyleLight;
}
static NSString *CLDThemeRoleHex(NSString *role, BOOL dark) {
    id all = [CLDSettings.shared objectForKey:@"ui.colors"];
    id m = [all isKindOfClass:NSDictionary.class] ? ((NSDictionary *)all)[dark ? @"dark" : @"light"] : nil;
    id v = [m isKindOfClass:NSDictionary.class] ? ((NSDictionary *)m)[role] : nil;
    return [v isKindOfClass:NSString.class] ? v : nil;
}
static void CLDThemeSetRole(NSString *role, NSString *hex, BOOL dark) {
    id all = [CLDSettings.shared objectForKey:@"ui.colors"];
    NSMutableDictionary *m = [all isKindOfClass:NSDictionary.class] ? [all mutableCopy] : [NSMutableDictionary dictionary];
    NSString *mode = dark ? @"dark" : @"light";
    NSMutableDictionary *d = [m[mode] isKindOfClass:NSDictionary.class] ? [m[mode] mutableCopy] : [NSMutableDictionary dictionary];
    if (hex.length) d[role] = hex; else [d removeObjectForKey:role];
    m[mode] = d;
    [CLDSettings.shared setObject:m forKey:@"ui.colors"];
    [CLDSettings.shared setObject:nil forKey:@"theme.preset"];   // a colour picked by hand: the ready theme is not on any more
    [CLDSettings.shared setObject:nil forKey:@"theme.gradient"];
}
// 23.12 (owner, Saved 336676): what a role shows now, as in the reference: its colour and #RRGGBB, «TikTok» while it has none.
static UIColor *CLDThemeRoleNow(NSString *role, BOOL dark) {
    if ([role isEqualToString:@"accent"]) return [CLDSettings.shared boolForKey:@"theme.tiktok"] ? nil : CLDTheme.shared.accentBright;
    NSString *hex = CLDThemeRoleHex(role, dark);
    unsigned v = 0;
    return hex && [[NSScanner scannerWithString:hex] scanHexInt:&v] ? [CLDTheme colorFromHex:v] : nil;
}
// A theme is on: a ready one, a Material seed's, or AMOLED in the dark (CLDAccentTint.x: CLDNeutReload).
static BOOL CLDThemeGroundOn(void) {
    return [CLDSettings.shared objectForKey:@"theme.ground"] || [CLDTheme materialSeedIndex] >= 0;
}
- (NSArray *)spliceThemeRows:(NSArray *)rows {
    NSMutableArray *out = [NSMutableArray array];
    for (id r in rows) {
        if ([r isKindOfClass:NSString.class] && [r isEqualToString:@"<theme>"]) [out addObjectsFromArray:[self themeRows]];
        else [out addObject:r];
    }
    return out;
}
- (NSArray<CLDRowView *> *)themeRows {
    __weak typeof(self) ws = self;
    BOOL dark = CLDThemeDarkNow(self);
    NSMutableArray *rows = [NSMutableArray array];
    [rows addObject:[self groupRow:CLDL(@"Тема")]];
    // 19.12, 2.1.168 (owner: «вайс-сити не надо … точно такую же настройку цветов, те же пресеты»): the reference's card —
    // AMOLED with its note for this theme, the ready themes (classic, blue, TikTok's own), the interface colours
    [rows addObject:[self toggleRow:@"circle.lefthalf.filled" title:CLDL(@"AMOLED")
                           subtitle:dark ? CLDL(@"Чистый чёрный вместо тёмно-серого.") : CLDL(@"Работает только с тёмной темой TikTok.") key:@"theme.amoled"]];
    // 21.12 («Небо 02», 3.5 Б, mockup 13): Material colours — the switch and the base colours in place, 56 pt cells
    CLDRowView *mat = [[CLDRowView alloc] initWithSymbol:@"square.grid.3x3.square" title:CLDL(@"Цвета Material")
                                                subtitle:CLDL(@"Базовый цвет и его оттенки") trailing:CLDTrailingToggle];
    mat.on = [CLDTheme materialSeedIndex] >= 0;
    mat.onToggle = ^(BOOL on) {
        [CLDTheme setMaterialColours:on];
        dispatch_async(dispatch_get_main_queue(), ^{ [ws recolour]; });
    };
    [rows addObject:mat];
    if ([CLDTheme materialSeedIndex] >= 0) {
        CLDSeedStrip *strip = [[CLDSeedStrip alloc] initWithCircle:48 step:56];
        strip.onPick = ^(NSInteger i) { [ws chooseMaterialSeed:i]; };
        CLDRowView *sr = [[CLDRowView alloc] initWithSymbol:nil title:nil subtitle:nil trailing:CLDTrailingNone];
        strip.frame = CGRectMake(0, 0, 300, 60);
        sr.below = strip;
        [rows addObject:sr];
    }
    // 20.12 (owner, Saved 332786): «Классический» is SkyTok's own blue (the cloud of the logo), «Синий» the reference's
    NSArray *presets = @[CLDL(@"Классический пресет"), CLDL(@"Синий пресет"), CLDL(@"Сбросить к теме TikTok")];
    NSArray *presetSwatches = @[[CLDTheme colorFromHex:0x6F9FF4], [CLDTheme colorFromHex:0x3D8BFF], [UIColor colorWithWhite:0.55 alpha:1]];
    id pv = [CLDSettings.shared objectForKey:@"theme.preset"];
    NSInteger on = [pv respondsToSelector:@selector(integerValue)] ? [pv integerValue] : -1;
    BOOL known = on == 0 || on == 1, own = [CLDSettings.shared boolForKey:@"theme.tiktok"];
    [rows addObject:[self linkRow:@"swatchpalette" title:CLDL(@"Готовые темы")
                         subtitle:known ? presets[(NSUInteger)on] : own ? CLDL(@"Как в TikTok") : CLDL(@"Классическая синяя SkyTok, синяя или исходная тема TikTok") tap:^{
        [CLDSheet showOptionsFrom:ws title:CLDL(@"Готовые темы") options:presets swatches:presetSwatches selected:known ? on : own ? 2 : -1 onPick:^(NSInteger i) {
            [ws applyThemePreset:i == 2 ? 3 : i];
        }];
    }]];
    if (CLDMd()) {   // a page of its own (mdLayWhole)
        [rows addObject:[self linkRow:@"slider.horizontal.3" title:CLDL(@"Цвета интерфейса") subtitle:CLDL(@"Для светлой и тёмной темы цвета свои.") tap:^{
            [ws openFunctionPage:[@"fn:" stringByAppendingString:CLDL(@"Цвета интерфейса")]];
        }]];
        return rows;
    }
    [rows addObject:[self valueRow:gThemeColorsOpen ? @"chevron.up" : @"chevron.down" title:CLDL(@"Цвета интерфейса")
                             value:CLDL(@"Для светлой и тёмной темы цвета свои.") tap:^{
        gThemeColorsOpen = !gThemeColorsOpen;
        [ws rebuild];
    }]];
    if (!gThemeColorsOpen) return rows;
    for (NSString *role in CLDThemeRoles()) [rows addObject:[self themeRoleRow:role]];
    return rows;
}
// The accent on every ground, or a theme's ground: one of the two. While a theme is on this one shows off; turned on, it
// takes the theme's place.
- (CLDRowView *)accentSurfacesRow {
    __weak typeof(self) ws = self;
    CLDRowView *row = [self toggleRow:@"square.on.square" title:CLDL(@"Цвет акцента на все фоны")
                             subtitle:CLDL(@"фоны, плашки, кнопки и чипы TikTok в тонах акцента") key:@"feature.accentSurfaces"];
    if (!CLDThemeGroundOn()) return row;
    row.on = NO;
    row.onToggle = ^(BOOL on) {
        if (!on) return;
        CLDSettings *st = CLDSettings.shared;
        for (NSString *k in @[@"theme.ground", @"theme.preset"]) [st setObject:nil forKey:k];
        [st setBool:NO forKey:@"theme.material"];
        [st setBoolFromTouch:YES forKey:@"feature.accentSurfaces"];
        dispatch_async(dispatch_get_main_queue(), ^{ [ws recolour]; });
    };
    return row;
}
- (CLDRowView *)themeRoleRow:(NSString *)role {
    __weak typeof(self) ws = self;
    UIColor *now = CLDThemeRoleNow(role, CLDThemeDarkNow(self));
    BOOL nick = [role isEqualToString:@"nickname"];
    NSString *value = nick ? [self myColorName] : now ? [@"#" stringByAppendingString:CLDHexOfColor(now)] : @"TikTok";
    CLDRowView *row = [self valueRow:CLDThemeRoleSymbol(role) title:CLDThemeRoleName(role) value:value tap:^{ [ws pickThemeRole:role]; }];
    if (CLDMd() && !nick) { row.preview = nil; row.mark = now ?: [CLDTheme.shared role:CLDRoleControlHigh]; }
    return row;
}
- (void)pickThemeRole:(NSString *)role {
    if ([role isEqualToString:@"accent"]) { [self pickColorForKey:@"accent.custom" title:CLDL(@"Цвет акцента")]; return; }
    if ([role isEqualToString:@"nickname"]) { [self pickMyColor]; return; }
    BOOL dark = CLDThemeDarkNow(self);
    NSString *hex = CLDThemeRoleHex(role, dark);
    unsigned v = 0;
    UIColor *initial = hex && [[NSScanner scannerWithString:hex] scanHexInt:&v] ? [CLDTheme colorFromHex:v] : [CLDTheme colorFromHex:0xFE2C55];   // as in the reference: from TikTok's pink
    __weak typeof(self) ws = self;
    [CLDColorPicker showWithTitle:CLDThemeRoleName(role) initial:initial onPick:^(UIColor *c) {
        NSString *h = CLDHexOfColor(c);
        if (!h.length) return;
        CLDThemeSetRole(role, h, dark);
        [CLDSettings.shared flush];
        CLDLog(@"theme: %@ (%@) = %@", role, dark ? @"dark" : @"light", h);
        [ws recolour];
    } onCancel:nil];
}
// The reference's ready themes (0 classic, 1 blue): a ground and words for the light and the dark theme each (23.12: both at
// once, so TikTok's own switch of themes keeps the look), their accent; no role colour left over from before. 3 = TikTok's
// own: no theme, no role colours, its pink and cyan. (19.12: no Vice City, owner.)
- (void)applyThemePreset:(NSInteger)i {
    CLDSettings *st = CLDSettings.shared;
    [st setObject:nil forKey:@"ui.colors"];
    [st setBool:NO forKey:@"theme.material"];
    if ([st boolForKey:@"feature.mood"]) { [st setBool:NO forKey:@"feature.mood"]; CLDThemeSetLiveAccent(nil); }
    if (i == 0 || i == 1) {
        [st setObject:@{ @"dark": @{ @"background": i == 1 ? @"0D1B2A" : @"161823", @"text": @"FFFFFF" },
                         @"light": @{ @"background": i == 1 ? @"EAF3FA" : @"F8F8F8", @"text": @"161823" } } forKey:@"theme.ground"];
        if (i == 1) {
            [st setObject:@"3D8BFF" forKey:@"accent.custom"];
            st.accent = CLDAccentCustom;
        } else st.accent = CLDAccentCloud;   // 20.12: the classic one is SkyTok's blue
        [st setObject:@(i) forKey:@"theme.preset"];
    } else {
        [st setObject:nil forKey:@"theme.preset"];
        [st setObject:nil forKey:@"theme.ground"];
        [st setBool:NO forKey:@"feature.accentSurfaces"];   // AMOLED stays as it was set, as in the reference
        st.accent = CLDAccentCloud;   // the mod's own screens keep a colour of their own
        [st setBool:YES forKey:@"theme.tiktok"];
    }
    [CLDSettings.shared flush];
    CLDLog(@"theme: preset %ld", (long)i);
    [self recolour];
}

// 22.12: a page shows one section; the rows of the others are not built for it (the home page needs every section's name).
// 22.12 (freezes: 1.1–2.4 s without a frame when the menu opens, reports of 2.1.169–2.1.181): the home screen shows a section
// as a tile, so its rows are made there only for a search or for pinned functions, which look a row up by its title.
- (BOOL)wants:(NSString *)section {
    if (self.page) return [self.page hasPrefix:@"fn:"] || [section isEqualToString:self.page];   // a function's own page is filled by its row
    if (CLDFold(self.search.text ?: @"").length || [self pinnedTitles].count) return YES;
    if (!_tiles) _tiles = [NSMutableArray array];
    if (![_tiles containsObject:section]) [_tiles addObject:section];
    return NO;
}
// The same, for a block whose rows Material 3 may show on another section's page (mdHome): `names` are those rows.
- (BOOL)wants:(NSString *)section lent:(NSArray<NSString *> *)names {
    if ([self wants:section]) return YES;
    if (![self mdPlanned]) return NO;
    for (NSArray<NSString *> *block in [self mdPlan]) for (NSString *item in block) if ([names containsObject:item]) return YES;
    return NO;
}
// 24.12: the rows that stand in another section in Material 3 than in the other designs, by the reference's sections.
- (NSDictionary<NSString *, NSString *> *)mdHome {
    static NSDictionary *home;
    static NSString *lang;
    if (!home || ![lang isEqualToString:CLDLang()]) {
        lang = CLDLang();
        NSMutableDictionary *m = [NSMutableDictionary dictionary];
        NSDictionary<NSString *, NSArray<NSString *> *> *by = @{
            @"Оформление": @[@"Форма аватара", @"Обложки", @"Волна в перемотке", @"Входящие в Material 3"],
            @"Лента и видео": @[@"Вкладка «Музыка»", @"Видео под таббаром", @"Вкладки сверху", @"Скрыть Tako", @"ProMotion · 120 Гц", @"Против укачивания"],
            @"Профиль": @[@"Кнопка Telegram в профиле"],
        };
        for (NSString *section in by) for (NSString *name in by[section]) m[CLDL(name)] = CLDL(section);
        home = m;
    }
    return home;
}
// Gives such rows of `title` to their own section; what stays. nil: nothing but group names is left.
- (NSArray<CLDRowView *> *)mdRehome:(NSArray<CLDRowView *> *)rows from:(NSString *)title {
    if ([title hasPrefix:@"fn:"]) return rows;
    NSDictionary<NSString *, NSString *> *home = [self mdHome];
    NSMutableArray<CLDRowView *> *stay = [NSMutableArray array];
    NSMutableDictionary<NSString *, NSMutableArray<CLDRowView *> *> *go = [NSMutableDictionary dictionary];
    BOOL any = NO;
    for (CLDRowView *r in rows) {
        NSString *to = [r isKindOfClass:CLDRowView.class] && r.tag != kGroupTag && r.titleText.length ? home[r.titleText] : nil;
        if (!to || [to isEqualToString:title]) { [stay addObject:r]; if (r.tag != kGroupTag) any = YES; continue; }
        if (!go[to]) go[to] = [NSMutableArray array];
        [go[to] addObject:r];
    }
    if (!go.count) return rows;
    for (NSString *to in go) [self addSection:to rows:go[to]];
    return any ? stay : nil;
}
static const void *kFlatRowsKey = &kFlatRowsKey;
// 23.12: a holder of Liquid Glass's switches (tilesRow:) gives its rows to the list it stands in
static NSArray<CLDRowView *> *CLDFlatRows(NSArray<CLDRowView *> *rows) {
    NSMutableArray<CLDRowView *> *out = nil;
    for (NSUInteger i = 0; i < rows.count; i++) {
        NSArray<CLDRowView *> *inner = objc_getAssociatedObject(rows[i], kFlatRowsKey);
        if (inner && !out) out = [[rows subarrayWithRange:NSMakeRange(0, i)] mutableCopy];
        if (inner) [out addObjectsFromArray:inner];
        else [out addObject:rows[i]];
    }
    return out ?: rows;
}
- (void)addSection:(NSString *)title rows:(NSArray<CLDRowView *> *)rows {
    rows = CLDFlatRows(rows);
    if (CLDMd() && !(rows = [self mdRehome:rows from:title])) return;
    if (!_pinRows) { _pinRows = [NSMutableDictionary dictionary]; _pinSections = [NSMutableDictionary dictionary]; }
    for (CLDRowView *r in rows) if ([r isKindOfClass:CLDRowView.class] && r.titleText.length && !_pinRows[r.titleText]) {
        _pinRows[r.titleText] = r; _pinSections[r.titleText] = title;
    }
    if ([self mdPlanned]) [self mdNoteRows:rows of:title];
    if (self.page) {
        if (_mdWhole || ![title isEqualToString:self.page]) return;
        if ([self mdPlanned] || [self designerPage]) {
            if (!self.designerChunks) self.designerChunks = [NSMutableArray array];
            [self.designerChunks addObject:rows];
        } else [self addGroupedRows:rows];
        return;
    }
    BOOL searching = CLDFold(self.search.text ?: @"").length > 0;
    BOOL fnPage = [title hasPrefix:@"fn:"];   // 2.1.6: a function's own page — never a tile of the menu
    if (searching || [title isEqualToString:CLDL(@"Обновление")] || [title isEqualToString:CLDL(@"Это видео")]) {
        NSString *said = fnPage ? [title substringFromIndex:3] : title;
        if (searching && CLDMd())
            for (CLDRowView *row in rows) if ([row isKindOfClass:CLDRowView.class] && row.tag != kGroupTag) row.place = [self tileNameFor:said];
        UIView *secLabel = [self sectionLabel:said];
        [self.stack addArrangedSubview:secLabel];
        [self tightenAfterSection:secLabel];
        [self.stack addArrangedSubview:[self cardWithRows:[self withoutGroups:rows]]];
        return;
    }
    if (fnPage) return;
    if (!_tiles) _tiles = [NSMutableArray array];
    // 2.1.5: several blocks may land in one section (small ones merged into a bigger one): one tile per section.
    if (![_tiles containsObject:title]) [_tiles addObject:title];
}

// Name, symbol and a short line for each section's tile.
- (NSString *)tileNameFor:(NSString *)section {
    if ([section hasPrefix:@"fn:"]) return [section substringFromIndex:3];
    if ([section isEqualToString:CLDL(@"Разделы")]) return CLDL(@"Диагностика");   // 2.1.54 (owner)
    if ([section isEqualToString:CLDL(@"Настройки мода")]) return CLDL(@"Экспорт и импорт");
    if (CLDMd() && [section isEqualToString:CLDL(@"Мои бейджи")]) return CLDL(@"Значки");   // 24.12: the reference's name for it
    if (CLDMd() && [section hasPrefix:CLDL(@"Админ-панель")]) return CLDL(@"Админ панель");   // frame 31
    return section;
}

- (NSArray<NSString *> *)tileStyleFor:(NSString *)section {
    NSDictionary<NSString *, NSArray *> *m = @{
        CLDL(@"Оформление"):        @[@"paintpalette.fill", CLDL(@"акцент, шрифт, таббар и движение")],
        CLDL(@"Профиль"):           @[@"person.crop.circle.fill", CLDL(@"вид профиля, аватар, репосты")],
        CLDL(@"Лента и видео"):     @[@"play.rectangle.fill", CLDL(@"загрузки, лента, обложки и регион")],
        CLDL(@"Чаты"):              @[@"bubble.left.and.bubble.right.fill", CLDL(@"входящие, уведомления, комментарии")],
        CLDL(@"Функции"):           @[@"square.grid.2x2.fill", CLDL(@"загрузки, реклама, обложки")],
        CLDL(@"Приватность"):       @[@"eye.slash.fill", CLDL(@"призрак, пароль, удалённые сообщения")],
        CLDL(@"Уведомления"):       @[@"bell.badge.fill", CLDL(@"что присылает TikTok, без просьб включить")],
        CLDL(@"Анимация печати"):   @[@"character.cursor.ibeam", CLDL(@"стиль и скорость")],
        CLDL(@"Регион"):            @[@"globe.europe.africa.fill", CLDL(@"страна ленты и поиска")],
        CLDL(@"Огонёк"):            @[@"flame.fill", CLDL(@"продление огоньков")],
        CLDL(@"Аватар"):            @[@"person.crop.circle.fill", CLDL(@"форма, обводка, кольца")],
        CLDL(@"Иконка приложения"): @[@"app.badge.fill", CLDL(@"иконка на экране «Домой»")],
        CLDL(@"Шрифт"):             @[@"textformat", CLDL(@"семейство и размер")],
        CLDL(@"Смифняфки"): @[@"sparkles", CLDL(@"конаты, лаги, скримеры, аварийка")],
        CLDL(@"Скрытие интерфейса"): @[@"eye.slash.circle.fill", CLDL(@"Tako, вкладки сверху")],
        CLDL(@"Пожертвования"):      @[@"heart.fill", CLDL(@"поддержать создателя и разработчика")],
        CLDL(@"Мои бейджи"):        @[@"star.circle.fill", CLDL(@"бейджи и градиент ника")],
        CLDL(@"Мой ник"):           @[@"textformat.abc", CLDL(@"цвет ника — видят все")],
        CLDL(@"Разделы"):           @[@"ellipsis.circle.fill", CLDL(@"логи и отчёт для разработчика")],
        CLDL(@"Настройки мода"):    @[@"arrow.up.arrow.down.circle.fill", CLDL(@"все настройки в файл и обратно")],
    };
    NSArray *s = m[section];
    if (!s && [section hasPrefix:CLDL(@"Админ-панель")]) s = @[@"shield.lefthalf.filled", CLDL(@"значки другим людям")];
    return s ?: @[@"circle.grid.2x2.fill", @""];
}

- (UIView *)tileFor:(NSString *)section { return [self tileFor:section size:1]; }

// 0.70: three sizes (CLDTileGrid): 0 small — picture and name; 1 medium — the old tile; 2 wide —
// picture on the left, name and what is inside on the right, the whole row.
static NSArray<NSString *> *CLDTileDefaultOrder(void);
static NSString *CLDSectionSymbol(NSString *key);
static NSArray<UIImage *> *CLDParticlePreviews(void);
- (UIView *)tileFor:(NSString *)section size:(NSInteger)size {
    CLDTheme *t = CLDTheme.shared;
    NSArray<NSString *> *style = [self tileStyleFor:section];
    CLDMenuTile *tile = [CLDMenuTile new];
    tile.section = section;
    tile.isAccessibilityElement = YES;
    tile.accessibilityLabel = [self tileNameFor:section];
    tile.accessibilityTraits = UIAccessibilityTraitButton;
    // 2.1.6: a flat tonal surface; its corners come from the block it is part of (CLDTileGrid, connected M3 list).
    CLDSurfaceView *card = [[CLDSurfaceView alloc] initWithRadius:0];
    card.elevated = NO;
    card.light = YES;
    card.userInteractionEnabled = NO;
    card.translatesAutoresizingMaskIntoConstraints = NO;
    [tile addSubview:card];
    // 2.1.47 (owner: «вместо материал три формы должны быть картинки под раздел, минималистичные»): a small picture of
    // the section (CLDSectionArt) in place of the icon in an M3 shape; the rows inside keep theirs.
    // 2.1.52 (owner: «верни иконки для разделов, в стиле Material 3, минималистичные»): one plain symbol per section in
    // the accent, as the reference's tiles have it, in place of the small pictures.
    NSString *artKey = [section isEqualToString:CLDL(@"Разделы")] ? @"Разделы" : [self tileKeyFor:section];
    UIImageView *chip = [[UIImageView alloc] initWithImage:[UIImage cld_symbol:CLDSectionSymbol(artKey) size:size == 0 ? 22 : 28 weight:UIImageSymbolWeightSemibold]];
    chip.tintColor = t.menuAccent;
    chip.contentMode = UIViewContentModeCenter;
    chip.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *name = [UILabel new];
    name.text = [self tileNameFor:section];
    name.font = [t menuTitleOfSize:size == 0 ? 14 : 16 weight:UIFontWeightBold];
    name.textColor = t.textPrimary;
    name.adjustsFontSizeToFitWidth = YES;
    name.minimumScaleFactor = 0.7;
    name.numberOfLines = size == 0 ? 2 : 1;
    name.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *sub = [UILabel new];
    sub.text = style[1];
    sub.font = [t menuFontOfSize:12 weight:UIFontWeightMedium];
    sub.textColor = t.textMuted;
    sub.numberOfLines = 2;
    sub.translatesAutoresizingMaskIntoConstraints = NO;
    UIView *c = card.contentView;
    [c addSubview:chip];
    [c addSubview:name];
    if (size != 0) [c addSubview:sub];
    NSMutableArray *cs = [@[
        [card.topAnchor constraintEqualToAnchor:tile.topAnchor],
        [card.bottomAnchor constraintEqualToAnchor:tile.bottomAnchor],
        [card.leadingAnchor constraintEqualToAnchor:tile.leadingAnchor],
        [card.trailingAnchor constraintEqualToAnchor:tile.trailingAnchor],
    ] mutableCopy];
    if (size == 0) {
        [cs addObjectsFromArray:@[
            [chip.topAnchor constraintEqualToAnchor:c.topAnchor constant:14],
            [chip.leadingAnchor constraintEqualToAnchor:c.leadingAnchor constant:14],
            [chip.widthAnchor constraintEqualToConstant:36],
            [chip.heightAnchor constraintEqualToConstant:36],
            [name.leadingAnchor constraintEqualToAnchor:c.leadingAnchor constant:14],
            [name.trailingAnchor constraintEqualToAnchor:c.trailingAnchor constant:-10],
            [name.bottomAnchor constraintEqualToAnchor:c.bottomAnchor constant:-12],
        ]];
    } else if (size == 2) {
        UIImageView *chev = [[UIImageView alloc] initWithImage:[UIImage cld_symbol:@"chevron.right" size:15 weight:UIImageSymbolWeightSemibold]];
        chev.tintColor = t.textMuted;
        chev.contentMode = UIViewContentModeCenter;
        chev.translatesAutoresizingMaskIntoConstraints = NO;
        [c addSubview:chev];
        [cs addObjectsFromArray:@[
            [chip.centerYAnchor constraintEqualToAnchor:c.centerYAnchor],
            [chip.leadingAnchor constraintEqualToAnchor:c.leadingAnchor constant:16],
            [chip.widthAnchor constraintEqualToConstant:46],
            [chip.heightAnchor constraintEqualToConstant:46],
            [chev.trailingAnchor constraintEqualToAnchor:c.trailingAnchor constant:-18],
            [chev.centerYAnchor constraintEqualToAnchor:c.centerYAnchor],
            [name.leadingAnchor constraintEqualToAnchor:chip.trailingAnchor constant:16],
            [name.trailingAnchor constraintEqualToAnchor:chev.leadingAnchor constant:-12],
            [name.bottomAnchor constraintEqualToAnchor:c.centerYAnchor constant:-1],
            [sub.leadingAnchor constraintEqualToAnchor:name.leadingAnchor],
            [sub.trailingAnchor constraintEqualToAnchor:name.trailingAnchor],
            [sub.topAnchor constraintEqualToAnchor:c.centerYAnchor constant:3],
        ]];
    } else {
        // the reference's tile: the symbol in the top right corner, the name at the bottom left
        sub.numberOfLines = 1;
        [cs addObjectsFromArray:@[
            [chip.topAnchor constraintEqualToAnchor:c.topAnchor constant:14],
            [chip.trailingAnchor constraintEqualToAnchor:c.trailingAnchor constant:-14],
            [chip.widthAnchor constraintEqualToConstant:40],
            [chip.heightAnchor constraintEqualToConstant:40],
            [name.topAnchor constraintGreaterThanOrEqualToAnchor:chip.bottomAnchor constant:18],
            [name.leadingAnchor constraintEqualToAnchor:c.leadingAnchor constant:16],
            [name.trailingAnchor constraintEqualToAnchor:c.trailingAnchor constant:-12],
            [sub.topAnchor constraintEqualToAnchor:name.bottomAnchor constant:2],
            [sub.leadingAnchor constraintEqualToAnchor:name.leadingAnchor],
            [sub.trailingAnchor constraintEqualToAnchor:name.trailingAnchor],
            [sub.bottomAnchor constraintEqualToAnchor:c.bottomAnchor constant:-14],
        ]];
    }
    [NSLayoutConstraint activateConstraints:cs];
    [tile addTarget:self action:@selector(tileTapped:) forControlEvents:UIControlEventTouchUpInside];
    if ([section isEqualToString:CLDL(@"Огонёк")] && CLDStreakClosed()) [self boardUp:tile];
    return tile;
}

static NSString *CLDSectionSymbol(NSString *key) {
    NSDictionary *m = @{ @"Оформление": @"paintpalette.fill", @"Профиль": @"person.crop.circle.fill", @"Лента и видео": @"play.rectangle.fill",
                         @"Чаты": @"bubble.left.and.bubble.right.fill", @"Огонёк": @"flame.fill", @"Приватность": @"lock.fill",
                         @"Уведомления": @"bell.badge.fill",
                         @"Мои бейджи": @"seal.fill", @"Смифняфки": @"face.smiling.inverse", @"Пожертвования": @"heart.fill",
                         @"Настройки мода": @"gearshape.fill", @"Админ-панель": @"shield.lefthalf.filled", @"Разделы": @"square.grid.2x2.fill" };
    return m[key] ?: @"circle.grid.2x2.fill";
}
// The tiles' keys: the sections' Russian names (a language switch keeps the saved order / sizes).
static NSArray<NSString *> *CLDTileDefaultOrder(void) {
    // 2.1.5 (owner: «самое главное — сверху, менее востребованное — снизу»). The merged small sections (Мой ник, Анимация
    // печати, Иконка приложения, Регион, Скрытие интерфейса) are no longer tiles of their own.
    // 2.1.32: the reference's order of categories (Оформление, Профиль, Лента и видео, Чаты …)
    // 22.12 (owner, the reference 2.5.2 screenshots: «положение функций… как в эталоне»): Профиль, Лента, Блокировка, Огоньки,
    // Уведомления, then the rest; the look stays first (the reference's appearance card sits above its sections).
    return @[@"Оформление", @"Профиль", @"Лента и видео", @"Приватность", @"Огонёк", @"Уведомления", @"Чаты", @"Мои бейджи", @"Смифняфки",
             @"Пожертвования", @"Настройки мода"];
}
- (NSString *)tileKeyFor:(NSString *)section {
    for (NSString *k in CLDTileDefaultOrder()) if ([CLDL(k) isEqualToString:section]) return k;
    if ([section hasPrefix:CLDL(@"Админ-панель")]) return @"Админ-панель";
    return section;
}

// The section tiles (0.47: in the order people need them; 0.70: any order and size — CLDTileGrid).
- (void)addTiles {
    if (!_tiles.count) return;
    NSMutableDictionary<NSString *, NSString *> *byKey = [NSMutableDictionary dictionary];
    NSMutableArray<NSString *> *keys = [NSMutableArray array];
    for (NSString *sec in _tiles) { NSString *k = [self tileKeyFor:sec]; byKey[k] = sec; [keys addObject:k]; }
    NSArray *def = CLDTileDefaultOrder();
    [keys sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSString *x, NSString *y) {
        NSUInteger ix = [def indexOfObject:x], iy = [def indexOfObject:y];
        return ix == iy ? NSOrderedSame : ix < iy ? NSOrderedAscending : NSOrderedDescending;
    }];
    NSMutableArray *ordered = [NSMutableArray array];
    for (NSString *k in [CLDTileGrid orderedKeys:keys]) [ordered addObject:byKey[k]];
    _tiles = ordered;   // pages are numbered in the tiles' order
    if ([self designerHome] && CLDTheme.shared.design == CLDDesignNothing) { [self addNothingSections:ordered]; return; }
    if ([self designerHome]) { [self addDesignerSections:ordered]; return; }
    // 2.1.24 (owner: «меню как у эталона 1:1»): in Material 3 the home is the reference's list of sections — an icon, the
    // name, what is inside — one tile each, in the order the tiles were put in.
    if (CLDDesignerLook()) {
        NSMutableArray<CLDRowView *> *rows = [NSMutableArray array];
        __weak typeof(self) ws = self;
        for (NSString *sec in ordered) {
            NSArray *st = [self tileStyleFor:sec];
            NSString *sym = st.firstObject, *what = st.lastObject;
            NSString *plain = [sym hasSuffix:@".fill"] ? [sym substringToIndex:sym.length - 5] : sym;
            if (![UIImage systemImageNamed:plain]) plain = sym;
            NSString *sub = what.length ? [[what substringToIndex:1].uppercaseString stringByAppendingString:[what substringFromIndex:1]] : nil;
            CLDRowView *r = [[CLDRowView alloc] initWithSymbol:plain title:[self tileNameFor:sec] subtitle:sub trailing:CLDTrailingNone];
            __weak CLDRowView *wr = r;
            r.onTap = ^{ [ws openSection:sec from:wr]; };
            [rows addObject:r];
        }
        [self.stack addArrangedSubview:[self cardWithRows:rows]];
        return;
    }
    UIView *partsLabel = [self sectionLabel:CLDL(@"Разделы")];
    [self.stack addArrangedSubview:partsLabel];
    [self tightenAfterSection:partsLabel];
    CLDTileGrid *grid = [[CLDTileGrid alloc] initWithKeys:keys];
    __weak typeof(self) ws = self;
    grid.makeTile = ^UIView *(NSString *k, NSInteger size) { return [ws tileFor:byKey[k] ?: k size:size]; };
    grid.onEditing = ^(BOOL on) { [ws gridEditing:on]; };
    _grid = grid;
    [self.stack addArrangedSubview:grid];
    if (grid.editing) [self gridEditing:YES];
    [self addMenuLongPress];
}

// Long press on any free place of the menu (not a row, not a field): the tiles start editing.
- (void)addMenuLongPress {
    if (_menuPressAdded) return;
    _menuPressAdded = YES;
    UILongPressGestureRecognizer *g = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(menuLongPressed:)];
    g.minimumPressDuration = 0.5;
    g.delegate = self;
    [self.view addGestureRecognizer:g];
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldReceiveTouch:(UITouch *)touch {
    // 19.12: the cat card's dimmed space closes it; a tap on the card itself does not
    if ([g isKindOfClass:UITapGestureRecognizer.class] && g.view && g.view == self.presentedViewController.view) return touch.view == g.view;
    if (![g isKindOfClass:UILongPressGestureRecognizer.class] || g.view != self.view) return YES;
    if (self.page || !_grid) return NO;
    for (UIView *v = touch.view; v && v != self.view; v = v.superview)
        if ([v isKindOfClass:CLDRowView.class] || [v isKindOfClass:UITextField.class] || v == _grid) return NO;
    return YES;
}
- (void)menuLongPressed:(UILongPressGestureRecognizer *)g {
    if (g.state == UIGestureRecognizerStateBegan) [_grid setEditing:YES animated:YES];
}
- (void)gridEditing:(BOOL)on {
    if (on) {
        if (!_rightBeforeEditing) _rightBeforeEditing = self.navigationItem.rightBarButtonItem ?: (id)NSNull.null;
        self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:CLDL(@"Готово") style:UIBarButtonItemStyleDone
                                                                                 target:self action:@selector(endGridEditing)];
    } else if (_rightBeforeEditing) {
        self.navigationItem.rightBarButtonItem = [_rightBeforeEditing isKindOfClass:UIBarButtonItem.class] ? _rightBeforeEditing : nil;
        _rightBeforeEditing = nil;
    }
    self.search.enabled = !on;
}
- (void)endGridEditing { [_grid setEditing:NO animated:YES]; }

// 21.12: a Material base colour (home card and «Оформление» share it): Material colours on, md3.seed stored, the accent set
- (void)chooseMaterialSeed:(NSInteger)i {
    [CLDTheme applyMaterialSeed:i];
    CLDLog(@"theme: material seed %ld", (long)i);
    [self recolour];
}
- (void)chooseAccentRow:(NSInteger)row {
    __weak typeof(self) ws = self; (void)ws;
    if (row < 0 || row >= (NSInteger)(sizeof kAccentOrder / sizeof kAccentOrder[0])) return;
    CLDAccent i = kAccentOrder[row];
    if (i == CLDAccentCustom) { [self pickColorForKey:@"accent.custom" title:CLDL(@"Свой акцент")]; return; }
    // 0.89 (owner: «ставлю фиолетовый, а ставится янтарный»): «Режим настроения» ведёт акцент —
    // пока он включён, выбранный акцент сразу перекрашивается. Ручной выбор акцента его выключает.
    if ([CLDSettings.shared boolForKey:@"feature.mood"]) {
        [CLDSettings.shared setBool:NO forKey:@"feature.mood"];
        CLDThemeSetLiveAccent(nil);
    }
    CLDSettings.shared.accent = (CLDAccent)i;
    [self recolour];
}

// 2.1.26: a preview tile at the top of a group (the reference's live pictures of a setting).
- (CLDRowView *)previewRow:(UIView *)content height:(CGFloat)h {
    CLDRowView *r = [[CLDRowView alloc] initWithSymbol:nil title:nil subtitle:nil trailing:CLDTrailingNone];
    content.frame = CGRectMake(0, 0, 300, h);
    content.userInteractionEnabled = NO;
    r.below = content;
    return r;
}
// 2.1.132 (owner 11.12, the designer's screens): the live picture at the top of a section (CLDLivePreview)
- (CLDRowView *)livePreviewRow:(CLDLivePreviewKind)kind {
    CLDLivePreview *p = [CLDLivePreview previewOf:kind];
    p.avatar = [self menuCat];
    return [self previewRow:p height:[CLDLivePreview heightOf:kind]];
}
// 2.1.132 (the designer's «Чаты»): switch tiles two by two right in the list, as on the main page
- (CLDRowView *)tilesRow:(NSArray<UIView *> *)tiles {
    if ([tiles.firstObject isKindOfClass:CLDRowView.class]) {   // Liquid Glass: rows, put into the list by addSection:rows:
        CLDRowView *holder = [[CLDRowView alloc] initWithSymbol:nil title:nil subtitle:nil trailing:CLDTrailingNone];
        objc_setAssociatedObject(holder, kFlatRowsKey, tiles, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return holder;
    }
    NSMutableArray *lines = [NSMutableArray array];
    BOOL art = [tiles.firstObject isKindOfClass:CLDArtTile.class];   // 15.12: the designer's big switch tiles
    for (NSUInteger i = 0; i < tiles.count; i++) if ([tiles[i] isKindOfClass:CLDArtTile.class]) {
        ((CLDArtTile *)tiles[i]).switchOnLeft = i % 2 == 0;
        ((CLDArtTile *)tiles[i]).nameOnRight = i % 2 == 1;
    }
    for (NSUInteger i = 0; i < tiles.count; i += 2) {
        NSArray *two = i + 1 < tiles.count ? @[tiles[i], tiles[i + 1]] : @[tiles[i]];
        UIStackView *r = [[UIStackView alloc] initWithArrangedSubviews:two];
        r.distribution = UIStackViewDistributionFillEqually;
        r.spacing = 8;
        [lines addObject:r];
    }
    UIStackView *all = [[UIStackView alloc] initWithArrangedSubviews:lines];
    all.axis = UILayoutConstraintAxisVertical;
    all.spacing = 8;
    CGFloat lineH = art ? 116 : 52;
    all.frame = CGRectMake(0, 0, 300, lineH * lines.count + 8 * (lines.count ? lines.count - 1 : 0));
    CLDRowView *row = [[CLDRowView alloc] initWithSymbol:nil title:nil subtitle:nil trailing:CLDTrailingNone];
    row.below = all;
    return row;
}
// The font as it will look: the name large and a line of words, in the family chosen.
- (CLDRowView *)fontPreviewRow {
    CLDTheme *t = CLDTheme.shared;
    NSArray *designs = @[UIFontDescriptorSystemDesignDefault, UIFontDescriptorSystemDesignRounded, UIFontDescriptorSystemDesignSerif, UIFontDescriptorSystemDesignMonospaced];
    NSInteger fam = [CLDSettings.shared integerForKey:@"font.family"];
    UIFont *(^face)(CGFloat, UIFontWeight) = ^UIFont *(CGFloat sz, UIFontWeight w) {
        UIFontDescriptor *d = [[UIFont systemFontOfSize:sz weight:w].fontDescriptor fontDescriptorWithDesign:fam >= 0 && fam < (NSInteger)designs.count ? designs[fam] : UIFontDescriptorSystemDesignDefault];
        return d ? [UIFont fontWithDescriptor:d size:sz] : [UIFont systemFontOfSize:sz weight:w];
    };
    UIView *box = [UIView new];
    UILabel *big = [UILabel new];
    big.text = @"SkyTok";
    big.font = face(30, UIFontWeightBold);
    big.textColor = t.textPrimary;
    big.frame = CGRectMake(4, 4, 280, 38);
    big.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    UILabel *line = [UILabel new];
    line.text = CLDL(@"Съешь же ещё этих мягких французских булок");
    line.font = face(15, UIFontWeightRegular);
    line.textColor = t.textMuted;
    line.numberOfLines = 2;
    line.frame = CGRectMake(4, 46, 280, 40);
    line.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [box addSubview:big];
    [box addSubview:line];
    return [self previewRow:box height:90];
}
// 2.1.30: the owner's cat stands in for the pictures of the previews (an author on the phone, the avatar); one cat for
// each opening of the menu.
// The design system chosen (from its tiles or its list): the whole menu in it at once.
// 18.12 (owner, Saved 326634: «дизайн в приложении должен обновляться после перехода только»; the kit, 1/6: «оформление
// самого приложения примени при следующем переходе без мелькания старой темы»): TikTok's screens under the menu took the
// new design view by view, as each happened to lay out, and showed the old one in between. The menu notes the change; when
// it closes, every view of TikTok's window is laid out again before the menu slides away, so the screen under it comes
// back in the new design whole.
static BOOL gDesignPending;
static void CLDRelayoutWindowNow(UIWindow *w) {
    if (!w) return;
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:w];
    NSUInteger n = 0;
    while (q.count && n < 6000) {
        UIView *v = q.lastObject; [q removeLastObject]; n++;
        [v setNeedsLayout];
        [q addObjectsFromArray:v.subviews];
    }
    [w layoutIfNeeded];
    CLDLog(@"design: TikTok's screen laid out again in the new design (%lu views)", (unsigned long)n);
}
- (void)applyDesign:(NSInteger)i {
    if (i == CLDTheme.shared.design) return;
    gDesignPending = YES;
    __weak typeof(self) ws = self;
                [CLDSettings.shared setInteger:i forKey:@"design.style"];
    [NSNotificationCenter.defaultCenter postNotificationName:CLDDesignDidChangeNotification object:nil];
    // The whole menu in the new style at once (no relaunch); the bar follows by itself.
    // 24.12: quick picks one after another each repainted the whole menu; now only the last one does
    static NSUInteger turn;
    NSUInteger mine = ++turn;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (mine != turn) return;
        [UIView transitionWithView:ws.view duration:NO /* 2.1.31: Reduce Motion does not change the mod (owner) */ ? 0 : 0.3
                           options:UIViewAnimationOptionTransitionCrossDissolve
                        animations:^{
            [ws applyChrome];
            [ws rebuild];
            // 24.12: each design's header has its own room at the top; the page itself does not lay out for a new list
            [ws.view setNeedsLayout];
            [ws.view layoutIfNeeded];
        } completion:nil];
        // 0.102: TikTok's own glass tab bar and panels (CLDTikTokGlass.x) are decided at its launch.
        BOOL ios26 = [NSProcessInfo.processInfo isOperatingSystemAtLeastVersion:(NSOperatingSystemVersion){26, 0, 0}];
        (void)ios26;
        [ws updateRestartBar];   // 16.12: the restart bar at the foot, not a sheet
    });
}
static UIColor *CLDTowardWhite(UIColor *c, CGFloat k) {   // k of the way to white
    CGFloat r = 0, g = 0, b = 0, a = 1;
    [c getRed:&r green:&g blue:&b alpha:&a];
    return [UIColor colorWithRed:r + (1 - r) * k green:g + (1 - g) * k blue:b + (1 - b) * k alpha:1];
}
// 21.12 (spec «Nothing style», mockup «стиль дизайна»; ~/Загрузки … таббары/md3.png, lg.png, nt.png): each design's own
// tab bar drawn as a picture — the five tabs (home, friends, «+», inbox, your avatar) in that design's capsule.
- (UIImage *)tabBarPreview:(NSInteger)d {
    CLDTheme *t = CLDTheme.shared;
    CGSize S = CGSizeMake(330, 62);
    UIImage *face = CLDMyAvatarNow(nil);
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.opaque = NO;
    return [[[UIGraphicsImageRenderer alloc] initWithSize:S format:fmt] imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGRect cap = CGRectMake(4, 5, S.width - 8, S.height - 10);
        UIBezierPath *pill = [UIBezierPath bezierPathWithRoundedRect:cap cornerRadius:cap.size.height / 2];
        UIColor *fill, *rim, *ink, *plusFill, *plusInk;
        CGFloat rimW = 1;
        if (d == CLDDesignMaterial) {
            fill = [CLDTheme colorFromHex:0x1B1F2A]; rim = [t.menuAccent colorWithAlphaComponent:0.55]; ink = [UIColor colorWithWhite:0.92 alpha:1];
            plusFill = CLDTowardWhite(t.menuAccent, 0.45); plusInk = [CLDTheme colorFromHex:0x10131C];
        } else if (d == CLDDesignGlass) {
            fill = [CLDTheme colorFromHex:0x1D2029]; rim = [UIColor colorWithWhite:1 alpha:0.22]; ink = UIColor.whiteColor;
            plusFill = [CLDTheme colorFromHex:0x2D3B5E]; plusInk = UIColor.whiteColor;
        } else {
            fill = UIColor.blackColor; rim = UIColor.whiteColor; rimW = 1.6; ink = UIColor.whiteColor;
            plusFill = UIColor.whiteColor; plusInk = UIColor.blackColor;
        }
        [fill setFill]; [pill fill];
        if (d == CLDDesignGlass) {   // the glass's sheen along the top
            CGContextSaveGState(ctx.CGContext);
            [pill addClip];
            CGFloat locs[2] = { 0, 1 };
            CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
            NSArray *cols = @[(id)[UIColor colorWithWhite:1 alpha:0.14].CGColor, (id)[UIColor colorWithWhite:1 alpha:0].CGColor];
            CGGradientRef gr = CGGradientCreateWithColors(sp, (__bridge CFArrayRef)cols, locs);
            CGContextDrawLinearGradient(ctx.CGContext, gr, cap.origin, CGPointMake(cap.origin.x, CGRectGetMidY(cap)), 0);
            CGGradientRelease(gr); CGColorSpaceRelease(sp);
            CGContextRestoreGState(ctx.CGContext);
        }
        [rim setStroke]; pill.lineWidth = rimW; [pill stroke];
        NSArray *syms = @[@"house", @"person.2", @"plus", @"envelope", @""];
        CGFloat step = cap.size.width / 5;
        for (NSInteger i = 0; i < 5; i++) {
            CGPoint c = CGPointMake(cap.origin.x + step * (i + 0.5), CGRectGetMidY(cap));
            if (i == 2) {
                UIBezierPath *b = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(c.x - 20, c.y - 14, 40, 28) cornerRadius:d == CLDDesignNothing ? 8 : 10];
                [plusFill setFill]; [b fill];
            }
            if (i == 4) {
                CGRect a = CGRectMake(c.x - 15, c.y - 15, 30, 30);
                UIBezierPath *o = [UIBezierPath bezierPathWithOvalInRect:a];
                if (face) { CGContextSaveGState(ctx.CGContext); [o addClip]; [face drawInRect:a]; CGContextRestoreGState(ctx.CGContext); }
                else { [CLDTowardWhite(t.menuAccent, 0.35) setFill]; [o fill]; }
                continue;
            }
            UIImage *g = [[UIImage cld_symbol:syms[i] size:17 weight:UIImageSymbolWeightMedium]
                          imageWithTintColor:i == 2 ? plusInk : ink renderingMode:UIImageRenderingModeAlwaysOriginal];
            [g drawAtPoint:CGPointMake(c.x - g.size.width / 2, c.y - g.size.height / 2)];
        }
    }];
}
- (void)showDesignPicker {
    __weak typeof(self) ws = self;
    NSArray *pics = @[[self tabBarPreview:CLDDesignMaterial], [self tabBarPreview:CLDDesignGlass], [self tabBarPreview:CLDDesignNothing]];
    [CLDSheet showPicturesFrom:self title:CLDL(@"Стиль дизайна") images:pics labels:@[@"Material Design 3", @"Liquid Glass", @"Nothing"]
                      selected:CLDTheme.shared.design onApply:^(NSInteger i) { [ws applyDesign:i]; }];
}
// 2.1.31: the three design systems as small pictures under the row, chosen with one tap.
- (CLDRowView *)designTilesRow {
    if (CLDTheme.shared.design == CLDDesignNothing) {   // 21.12: the Nothing popup with the three tab bars
        __weak typeof(self) ws = self;
        return [self valueRow:@"square.stack.3d.up" title:CLDL(@"Стиль дизайна") value:@"Nothing" tap:^{ [ws showDesignPicker]; }];
    }
    NSMutableArray *pics = [NSMutableArray array];
    for (NSInteger i = 0; i < 3; i++) { UIImage *p = [self designPreview:i]; [pics addObject:p ?: [UIImage new]]; }
    CLDTileChoice *tiles = [[CLDTileChoice alloc] initWithImages:pics labels:[self designNames] chosen:CLDTheme.shared.design tile:CGSizeMake(104, 132)];
    __weak typeof(self) ws = self;
    tiles.onPick = ^(NSInteger i) { dispatch_async(dispatch_get_main_queue(), ^{ [ws applyDesign:i]; }); };
    tiles.frame = CGRectMake(0, 0, 300, 132);
    return [self tilesRow:@"square.stack.3d.up" title:CLDL(@"Дизайн-система") choice:tiles];
}
// 2.1.31 (owner: «если нужна картинка-аватарка для предпросмотра, то возьми мою»): the owner's picture, not a cat.
- (UIImage *)menuCat {
    static UIImage *img;
    if (!img) img = [UIImage imageWithData:[NSData dataWithBytesNoCopy:(void *)cld_preview_avatar_jpg length:sizeof cld_preview_avatar_jpg freeWhenDone:NO]];
    return img;
}
// 2.1.30 (the reference's phone): the feed as the switches below make it look; it follows them while the menu is open.
- (CLDRowView *)phonePreviewRow {
    CLDPhoneArt *a = [CLDPhoneArt art];
    a.avatar = [self menuCat];
    return [self previewRow:a height:250];
}
// 2.1.30 (the reference's frames card): the avatar large, in its shape and frame.
- (CLDRowView *)avatarPreviewRow {
    CLDAvatarArt *a = [CLDAvatarArt art];
    a.picture = [self menuCat];
    a.frameID = [CLDRegistry.shared frameIDForUID:[CLDRegistry.shared currentUID]];   // 2.1.62: any frame, not only the glow
    return [self previewRow:a height:150];
}
// 2.1.30 (the reference's cat card): a cat as wide as the list, r28; a tap opens all the cats.
- (CLDRowView *)catPreviewRow {
    UIImageView *iv = [[UIImageView alloc] initWithImage:[self menuCat]];
    iv.contentMode = UIViewContentModeScaleAspectFill;
    iv.clipsToBounds = YES;
    iv.layer.cornerRadius = 28;
    iv.layer.cornerCurve = kCACornerCurveContinuous;
    CLDRowView *r = [self previewRow:iv height:190];
    r.accessibilityLabel = CLDL(@"Коты и кошки подписчиков ✅");
    __weak typeof(self) ws = self;
    r.onTap = ^{ [ws showCat]; };
    return r;
}
// The accent on things it colours: a filled button, a tonal chip, a liked heart.
- (CLDRowView *)accentPreviewRow {
    CLDTheme *t = CLDTheme.shared;
    UIColor *acc = t.menuAccent;
    UIView *box = [UIView new];
    UILabel *btn = [UILabel new];
    btn.text = CLDL(@"Подписаться");
    btn.font = [t menuFontOfSize:14 weight:UIFontWeightSemibold];
    btn.textAlignment = NSTextAlignmentCenter;
    CGFloat r = 0, g = 0, b = 0, a = 1;
    [acc getRed:&r green:&g blue:&b alpha:&a];
    btn.textColor = (r * 299 + g * 587 + b * 114) / 1000 > 0.59 ? [UIColor colorWithRed:0.11 green:0.17 blue:0.14 alpha:1] : UIColor.whiteColor;
    btn.backgroundColor = acc;
    btn.layer.cornerRadius = 18;
    btn.layer.masksToBounds = YES;
    btn.frame = CGRectMake(0, 10, 132, 36);
    UILabel *chip = [UILabel new];
    chip.text = CLDL(@"Для вас");
    chip.font = [t menuFontOfSize:13 weight:UIFontWeightMedium];
    chip.textAlignment = NSTextAlignmentCenter;
    chip.textColor = t.textPrimary;
    chip.backgroundColor = [acc colorWithAlphaComponent:0.24];
    chip.layer.cornerRadius = 8;
    chip.layer.masksToBounds = YES;
    chip.frame = CGRectMake(144, 14, 76, 28);
    UIImageView *heart = [[UIImageView alloc] initWithImage:[UIImage cld_symbol:@"heart.fill" size:26 weight:UIImageSymbolWeightRegular]];
    heart.tintColor = acc;
    heart.contentMode = UIViewContentModeCenter;
    heart.frame = CGRectMake(232, 8, 40, 40);
    for (UIView *v in @[btn, chip, heart]) [box addSubview:v];
    return [self previewRow:box height:56];
}

// 2.1.26 (owner: «превью и выборы как у эталона»): a row whose choices are tiles under its name, chosen with one tap.
- (CLDRowView *)tilesRow:(NSString *)symbol title:(NSString *)title choice:(CLDTileChoice *)c {
    CLDRowView *r = [[CLDRowView alloc] initWithSymbol:symbol title:title subtitle:nil trailing:CLDTrailingNone];
    r.below = c;
    return r;
}
- (CLDRowView *)iconTilesRow {
    __weak typeof(self) ws = self;
    if (!CLDIconsHere())
        return [self valueRow:@"app.badge" title:CLDL(@"Иконка") value:[self appIconName] tap:^{ [ws pickAppIcon]; }];
    NSMutableArray *imgs = [NSMutableArray array];
    // 24.12 (the server's logs: half a second of standing still on every repaint of the menu): each small picture was cut
    // from its full-size icon anew each time. Drawn once, kept while there is memory.
    static NSCache<NSString *, UIImage *> *drawn;
    if (!drawn) drawn = CLDCacheOf(24);
    for (NSString *ident in [self appIconIDs]) {
        UIImage *small = [drawn objectForKey:ident];
        if (!small) {
            UIImage *img = ident.length ? CLDResImage([@"cld_icon_" stringByAppendingString:ident]) : CLDResImage(@"cld_logo");
            small = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(52, 52)] imageWithActions:^(__unused UIGraphicsImageRendererContext *c) {
                [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, 52, 52) cornerRadius:12] addClip];
                if (img) [img drawInRect:CGRectMake(0, 0, 52, 52)];
                else { [CLDTheme.shared.menuAccent setFill]; UIRectFill(CGRectMake(0, 0, 52, 52)); }
            }];
            if (img) [drawn setObject:small forKey:ident];
        }
        [imgs addObject:small];
    }
    CLDTileChoice *tiles = [[CLDTileChoice alloc] initWithImages:imgs labels:[self appIconNames]
                                                          chosen:(NSInteger)[[self appIconIDs] indexOfObject:[self currentIconID]] tile:CGSizeMake(80, 96)];
    tiles.onPick = ^(NSInteger i) {
        NSString *ident = [ws appIconIDs][i];
        [UIApplication.sharedApplication setAlternateIconName:(ident.length ? ident : nil) completionHandler:^(NSError *e) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (e) CLDLog(@"app icon: %@", e);
                else {
                    [CLDSettings.shared setObject:ident forKey:@"app.icon"];
                    NSString *credit = [ws appIconCredit:ident];
                    if (credit) [CLDInfoCard showWithIcon:CLDResImage([@"cld_icon_" stringByAppendingString:ident]) tint:nil
                                                    title:[ws appIconNames][(NSUInteger)i] body:credit details:@[]];
                }
            });
        }];
    };
    return [self tilesRow:@"app.badge" title:CLDL(@"Иконка") choice:tiles];
}
static UIFont *CLDBundledFont(NSString *name, CGFloat size) {
    NSString *path = [CLDResBundle() pathForResource:name ofType:@"ttf"];
    if (!path) return nil;
    CFArrayRef ds = CTFontManagerCreateFontDescriptorsFromURL((__bridge CFURLRef)[NSURL fileURLWithPath:path]);
    UIFont *f = nil;
    if (ds && CFArrayGetCount(ds)) f = (__bridge_transfer UIFont *)CTFontCreateWithFontDescriptor((CTFontDescriptorRef)CFArrayGetValueAtIndex(ds, 0), size, NULL);
    if (ds) CFRelease(ds);
    return f;
}
static UIImage *CLDAaImage(UIFont *f) {
    return [[[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(56, 40)] imageWithActions:^(__unused UIGraphicsImageRendererContext *c) {
        NSDictionary *a = @{NSFontAttributeName: f, NSForegroundColorAttributeName: UIColor.blackColor};
        CGSize sz = [@"Aa" sizeWithAttributes:a];
        [@"Aa" drawAtPoint:CGPointMake((56 - sz.width) / 2, (40 - sz.height) / 2) withAttributes:a];
    }] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}
- (CLDRowView *)fontTilesRow {
    NSArray *names = [self fontFamilyNames];
    NSArray *designs = @[UIFontDescriptorSystemDesignDefault, UIFontDescriptorSystemDesignRounded, UIFontDescriptorSystemDesignSerif, UIFontDescriptorSystemDesignMonospaced];
    NSMutableArray *imgs = [NSMutableArray array];
    for (NSUInteger i = 0; i < names.count; i++) {
        UIFontDescriptor *d = [[UIFont systemFontOfSize:26 weight:UIFontWeightSemibold].fontDescriptor fontDescriptorWithDesign:i < designs.count ? designs[i] : UIFontDescriptorSystemDesignDefault];
        UIFont *f = d ? [UIFont fontWithDescriptor:d size:26] : [UIFont systemFontOfSize:26];
        if (i >= designs.count) f = [UIFont italicSystemFontOfSize:26];   // «Свой»: its own file
        [imgs addObject:CLDAaImage(f)];
    }
    // 2.1.48 (owner: «в варианты выбора шрифта добавь шрифт, который я прикреплю»): «Minecraft» (the owner's file,
    // cld_minecraft.ttf in the app), one tap: installed as the own font.
    NSInteger mcAt = (NSInteger)names.count;
    names = [names arrayByAddingObject:@"Minecraft"];
    UIFont *mc = CLDBundledFont(@"cld_minecraft", 26);
    [imgs addObject:CLDAaImage(mc ?: [UIFont systemFontOfSize:26])];
    // 2.1.89 (owner: «сделай в скайтоке по умолчанию шрифт Nunito, в выборе шрифтов тоже его добавь»): Nunito, the
    // default since 2.1.16 (cld_nunito.ttf in the app), can be picked back after another font.
    NSInteger nuAt = (NSInteger)names.count;
    names = [names arrayByAddingObject:@"Nunito"];
    UIFont *nu = CLDBundledFont(@"cld_nunito", 26);
    [imgs addObject:CLDAaImage(nu ?: [UIFont systemFontOfSize:26])];
    NSInteger fam = [CLDSettings.shared integerForKey:@"font.family"];
    if (fam == 4 && [[self customFontName] isEqualToString:@"Minecraft.ttf"]) fam = mcAt;
    if (fam == 4 && [[self customFontName] isEqualToString:@"Nunito.ttf"]) fam = nuAt;
    CLDTileChoice *tiles = [[CLDTileChoice alloc] initWithImages:imgs labels:names chosen:fam tile:CGSizeMake(84, 84)];
    __weak typeof(self) ws = self;
    __weak CLDTileChoice *wt = tiles;
    tiles.onPick = ^(NSInteger i) {
        if (i == mcAt) { [ws useBundledFont:@"cld_minecraft" as:@"Minecraft.ttf"]; return; }
        if (i == nuAt) { [ws useBundledFont:@"cld_nunito" as:@"Nunito.ttf"]; return; }
        [CLDSettings.shared setInteger:i forKey:@"font.family"];
        [CLDSettings.shared setBool:YES forKey:kFlagGlobalFont];
        [ws askFontRestartWhenFree:0];
        (void)wt;
    };
    for (UIView *t in tiles.subviews) for (UIView *iv in t.subviews) if ([iv isKindOfClass:UIImageView.class]) ((UIImageView *)iv).tintColor = CLDTheme.shared.textPrimary;
    return [self tilesRow:@"character" title:CLDL(@"Семейство") choice:tiles];
}
- (CLDRowView *)shapeTilesRow {
    UIColor *c = CLDTheme.shared.menuAccent;
    NSMutableArray *imgs = [NSMutableArray array];
    for (NSUInteger i = 0; i < [self avatarShapeNames].count; i++) [imgs addObject:[CLDShapes avatarPreviewForShape:(NSInteger)i side:44 color:c]];
    CLDTileChoice *tiles = [[CLDTileChoice alloc] initWithImages:imgs labels:[self avatarShapeNames] chosen:[CLDSettings.shared integerForKey:@"avatar.shape"] tile:CGSizeMake(84, 90)];
    __weak typeof(self) ws = self;
    tiles.onPick = ^(NSInteger i) {
        [CLDSettings.shared setInteger:i forKey:@"avatar.shape"];
        [CLDSettings.shared setBool:YES forKey:kFlagAvatarShape];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [ws rebuild]; });
    };
    return [self tilesRow:@"square.on.circle" title:CLDL(@"Форма") choice:tiles];
}

// 2.1.24: a choice made right in its row (Material 3 segmented buttons under the name).
- (CLDRowView *)choiceRow:(NSString *)symbol title:(NSString *)title key:(NSString *)key labels:(NSArray<NSString *> *)labels {
    CLDRowView *r = [[CLDRowView alloc] initWithSymbol:symbol title:title subtitle:nil trailing:CLDTrailingNone];
    NSInteger cur = MAX(0, MIN((NSInteger)labels.count - 1, [CLDSettings.shared integerForKey:key]));
    CLDSegments *seg = [[CLDSegments alloc] initWithLabels:labels chosen:cur];
    seg.onPick = ^(NSInteger i) { [CLDSettings.shared setInteger:i forKey:key]; };
    r.below = seg;
    return r;
}
- (void)pickDownloadChoice:(NSString *)key title:(NSString *)title {
    __weak typeof(self) ws = self;
    [CLDSheet showOptionsFrom:self title:title options:CLDDownloadChoices(key) swatches:nil
                     selected:[CLDSettings.shared integerForKey:key] onPick:^(NSInteger i) {
        [CLDSettings.shared setInteger:i forKey:key];
        [ws rebuild];
    }];
}

- (void)boardUp:(UIView *)tile {
    CLDPlankHost *host = [CLDPlankHost new];
    host.userInteractionEnabled = NO;
    host.translatesAutoresizingMaskIntoConstraints = NO;
    [tile addSubview:host];
    UIView *a = CLDPlank(-0.22), *b = CLDPlank(0.18);
    [host addSubview:a];
    [host addSubview:b];
    UILabel *sign = [UILabel new];
    sign.text = CLDL(@"На ремонте");
    sign.font = [CLDTheme.shared menuTitleOfSize:13 weight:UIFontWeightHeavy];
    sign.textColor = [CLDTheme colorFromHex:0x3B2410];
    sign.textAlignment = NSTextAlignmentCenter;
    sign.backgroundColor = [CLDTheme colorFromHex:0xF2C94C];
    sign.layer.cornerRadius = 6;
    sign.layer.masksToBounds = YES;
    sign.translatesAutoresizingMaskIntoConstraints = NO;
    [host addSubview:sign];
    [NSLayoutConstraint activateConstraints:@[
        [host.topAnchor constraintEqualToAnchor:tile.topAnchor],
        [host.bottomAnchor constraintEqualToAnchor:tile.bottomAnchor],
        [host.leadingAnchor constraintEqualToAnchor:tile.leadingAnchor],
        [host.trailingAnchor constraintEqualToAnchor:tile.trailingAnchor],
        [a.centerXAnchor constraintEqualToAnchor:host.centerXAnchor],
        [a.centerYAnchor constraintEqualToAnchor:host.centerYAnchor constant:-14],
        [a.widthAnchor constraintEqualToAnchor:host.widthAnchor multiplier:1.08],
        [a.heightAnchor constraintEqualToConstant:24],
        [b.centerXAnchor constraintEqualToAnchor:host.centerXAnchor],
        [b.centerYAnchor constraintEqualToAnchor:host.centerYAnchor constant:22],
        [b.widthAnchor constraintEqualToAnchor:host.widthAnchor multiplier:1.08],
        [b.heightAnchor constraintEqualToConstant:24],
        [sign.centerXAnchor constraintEqualToAnchor:host.centerXAnchor],
        [sign.centerYAnchor constraintEqualToAnchor:host.centerYAnchor constant:4],
        [sign.widthAnchor constraintEqualToConstant:108],
        [sign.heightAnchor constraintEqualToConstant:26],
    ]];
    tile.clipsToBounds = YES;
    tile.layer.cornerRadius = 24;
    tile.accessibilityLabel = [NSString stringWithFormat:@"%@, %@", CLDL(@"Огонёк"), CLDL(@"На ремонте")];
}

- (void)streakClosedTapped:(UIView *)tile {
    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeError];
    CAKeyframeAnimation *shake = [CAKeyframeAnimation animationWithKeyPath:@"transform.translation.x"];
    shake.values = @[@0, @-8, @8, @-5, @5, @0];
    shake.duration = 0.35;
    [tile.layer addAnimation:shake forKey:@"cld.shake"];
    [CLDSheet showActionsFrom:self title:CLDL(@"Огонёк на ремонте")
                     subtitle:CLDL(@"Раздел временно закрыт: продление огоньков переделывается. Пока он закрыт, мод ничего не отправляет.")
                      actions:@[CLDL(@"Понятно")] symbols:@[@"hammer.fill"] destructive:-1 onPick:^(__unused NSInteger i) {}];
}

- (void)tileTapped:(CLDMenuTile *)tile {
    if (_grid.editing) return;   // editing the tiles: a tap does not open the section
    [self openSection:tile.section from:tile];
}
- (void)openSection:(NSString *)section from:(UIView *)tile {
    CLDHapticSelect();
    if ([section isEqualToString:CLDL(@"Огонёк")] && CLDStreakClosed()) { [self streakClosedTapped:tile]; return; }
    // 0.69: the admin panel is its own screen (search, filters, many people at once).
    // 16.12 (owner: «сделай админ меню 1в1 как в эталоне, либо удобнее и как на скринах дизайнера»): with Material 3 it is
    // the designer's page («Быстро», «Сервер»); the people list is a row on it
    // 22.12 (Saved 335645): the page («Найти», «Люди», «Сервер») in every design, Nothing too
    if ([section hasPrefix:CLDL(@"Админ-панель")] && ![self designerLayout]) {
        [self.navigationController pushViewController:CLDM3Paged([CLDAdminViewController new]) animated:YES];
        return;
    }
    CLDSettingsViewController *pg = [CLDSettingsViewController new];
    pg.page = section;
    pg.pageIndex = (NSInteger)[_tiles indexOfObject:section] + 1;
    pg.pageCount = (NSInteger)_tiles.count;
    pg.uiSnapshot = self.uiSnapshot;
    pg.contextAweme = self.contextAweme;
    [self.navigationController pushViewController:pg animated:YES];
}

- (CLDRowView *)valueRow:(NSString *)symbol title:(NSString *)title value:(NSString *)value tap:(void(^)(void))tap {
    CLDRowView *r = [[CLDRowView alloc] initWithSymbol:symbol title:title subtitle:nil trailing:CLDTrailingValueChevron];
    r.value = value;
    r.onTap = tap;
    r.preview = [self previewForTitle:title];
    return r;
}

#pragma mark - Мини-превью (0.70)

// 0.70 (owner: «мини-превью функций, где это нужно — значком минималистично показать, как это будет
// выглядеть»): a tiny live drawing on the rows whose value is easier seen than read.
static UIColor *CLDHexColor(NSString *h) {
    if (![h isKindOfClass:NSString.class]) return nil;
    NSString *s = [h hasPrefix:@"#"] ? [h substringFromIndex:1] : h;
    unsigned v = 0;
    if (s.length != 6 || ![[NSScanner scannerWithString:s] scanHexInt:&v]) return nil;
    return [CLDTheme colorFromHex:v];
}

- (UIView *)previewForTitle:(NSString *)title {
    CLDTheme *t = CLDTheme.shared;
    UIColor *acc = t.menuAccent, *muted = [t.textMuted colorWithAlphaComponent:0.55], *plate = t.surface2;
    if ([title isEqualToString:CLDL(@"Кнопка «+»")]) {
        NSInteger mode = [CLDSettings.shared integerForKey:@"tabbar.plus"];
        return [CLDMiniPreview previewWithDraw:^(__unused CGContextRef c, CGRect r) {
            // a phone-ish frame: the capsule at the bottom, «+» where it goes
            [[muted colorWithAlphaComponent:0.25] setStroke];
            UIBezierPath *ph = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(r, 6, 0.5) cornerRadius:5];
            ph.lineWidth = 1; [ph stroke];
            CGRect cap = CGRectMake(9, r.size.height - 8, r.size.width - 18, 5);
            [plate setFill]; [[UIBezierPath bezierPathWithRoundedRect:cap cornerRadius:2.5] fill];
            NSInteger dots = mode == 0 ? 4 : 4;
            CGFloat step = cap.size.width / (mode == 0 ? 5 : 4);
            [muted setFill];
            for (NSInteger i = 0, k = 0; i < (mode == 0 ? 5 : 4); i++) {
                CGFloat x = cap.origin.x + step * (i + 0.5);
                if (mode == 0 && i == 2) {
                    [acc setFill]; [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(x - 2.5, cap.origin.y - 0.5, 5, 6) cornerRadius:1.5] fill]; [muted setFill];
                    continue;
                }
                if (k++ >= dots) break;
                [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(x - 1.2, cap.origin.y + 1.3, 2.4, 2.4)] fill];
            }
            if (mode >= 2) {
                CGFloat x = mode == 2 ? 10 : r.size.width - 15;
                [acc setFill]; [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(x, 6, 5, 5)] fill];
            }
        }];
    }
    if ([title isEqualToString:CLDL(@"Акцент")]) {
        return [CLDMiniPreview previewWithDraw:^(__unused CGContextRef c, CGRect r) {
            [t.accentPillBg setFill]; [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(4, 6, r.size.width - 8, 14) cornerRadius:7] fill];
            [acc setFill]; [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(6, 8, 10, 10)] fill];
            [t.accentPillFg setFill]; [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(19, 11.5, r.size.width - 28, 3) cornerRadius:1.5] fill];
        }];
    }
    if ([title isEqualToString:CLDL(@"Форма")]) {
        NSInteger shape = [CLDSettings.shared integerForKey:@"avatar.shape"];
        return [CLDMiniPreview previewWithDraw:^(__unused CGContextRef c, CGRect r) {
            CGRect a = CGRectMake((r.size.width - 22) / 2, 2, 22, 22);
            [[acc colorWithAlphaComponent:0.35] setFill];
            UIBezierPath *p = [CLDShapes avatarPathForShape:shape inRect:a];
            [p fill];
            [acc setStroke]; p.lineWidth = 1.5; [p stroke];
        }];
    }
    if ([title isEqualToString:CLDL(@"Рамка аватара")]) {
        NSInteger kind = [CLDSettings.shared integerForKey:@"avatar.frame"];
        UIImage *img = kind > 0 ? CLDAvatarFramePreview(kind) : nil;
        return [CLDMiniPreview previewWithDraw:^(__unused CGContextRef c, CGRect r) {
            CGRect a = CGRectMake((r.size.width - 16) / 2, 9, 16, 16);
            [[acc colorWithAlphaComponent:0.45] setFill];
            [[UIBezierPath bezierPathWithOvalInRect:a] fill];
            if (img && kind > 100) [img drawInRect:a];   // 0.100: a badge ring sits inside the avatar
            else if (img) {
                CGFloat w = 24, h = w * img.size.height / MAX(1, img.size.width);
                [img drawInRect:CGRectMake((r.size.width - w) / 2, MAX(0, 13 - h * 0.75), w, h)];
            }
        }];
    }
    if ([title isEqualToString:CLDL(@"Цвет ника")]) {
        UIColor *nick = CLDHexColor(CLDSocialMe([CLDRegistry.shared currentUID])[@"color"]) ?: t.textPrimary;
        return [CLDMiniPreview previewWithDraw:^(__unused CGContextRef c, CGRect r) {
            NSDictionary *a = @{ NSFontAttributeName: [UIFont systemFontOfSize:15 weight:UIFontWeightBold], NSForegroundColorAttributeName: nick };
            CGSize s = [@"Aa" sizeWithAttributes:a];
            [@"Aa" drawAtPoint:CGPointMake((r.size.width - s.width) / 2, (r.size.height - s.height) / 2) withAttributes:a];
        }];
    }
    if ([title isEqualToString:CLDL(@"Цвет обводки")]) {
        NSString *h = [CLDSettings.shared objectForKey:@"avatar.borderColor"];
        UIColor *ring = CLDHexColor(h) ?: UIColor.blackColor;
        return [CLDMiniPreview previewWithDraw:^(__unused CGContextRef c, CGRect r) {
            CGRect a = CGRectMake((r.size.width - 20) / 2, 3, 20, 20);
            [[acc colorWithAlphaComponent:0.35] setFill]; [[UIBezierPath bezierPathWithOvalInRect:a] fill];
            [ring setStroke];
            UIBezierPath *p = [UIBezierPath bezierPathWithOvalInRect:CGRectInset(a, 1, 1)]; p.lineWidth = 2.5; [p stroke];
            [[t.textMuted colorWithAlphaComponent:0.4] setStroke];
            UIBezierPath *o = [UIBezierPath bezierPathWithOvalInRect:CGRectInset(a, -0.5, -0.5)]; o.lineWidth = 0.5; [o stroke];
        }];
    }
    if ([title isEqualToString:CLDL(@"Порядок бейджей")]) {
        NSArray<CLDBadgeDef *> *defs = [CLDRegistry.shared badgeDefsForUID:[CLDRegistry.shared currentUID]];
        NSArray *order = CLDSocialMe([CLDRegistry.shared currentUID])[@"order"];
        if ([order isKindOfClass:NSArray.class]) {
            defs = [defs sortedArrayUsingComparator:^NSComparisonResult(CLDBadgeDef *x, CLDBadgeDef *y) {
                NSUInteger ix = [order indexOfObject:x.bid], iy = [order indexOfObject:y.bid];
                return ix == iy ? NSOrderedSame : ix < iy ? NSOrderedAscending : NSOrderedDescending;
            }];
        }
        if (!defs.count) return nil;
        return [CLDMiniPreview previewWithDraw:^(__unused CGContextRef c, CGRect r) {
            NSUInteger n = MIN(defs.count, (NSUInteger)4);
            CGFloat d = 10, gap = 1.5, x = r.size.width - n * d - (n - 1) * gap;
            for (NSUInteger i = 0; i < n; i++) {
                [[CLDTheme colorFromHex:defs[i].c1] setFill];
                [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(x + i * (d + gap), (r.size.height - d) / 2, d, d)] fill];
            }
        }];
    }
    return nil;
}
- (CLDRowView *)toggleRow:(NSString *)symbol title:(NSString *)title subtitle:(NSString *)sub key:(NSString *)key {
    CLDRowView *r = [[CLDRowView alloc] initWithSymbol:symbol title:title subtitle:sub trailing:CLDTrailingToggle];
    r.on = [CLDSettings.shared storedBoolForKey:key];
    __weak typeof(self) ws = self;
    r.onToggle = ^(BOOL on){
        // 0.84: 120 Hz only where the screen can do it.
        if (on && [key isEqualToString:@"fun.proMotion"] && !CLDDeviceHas120Hz()) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [ws rebuild];
                [CLDSheet showActionsFrom:ws title:CLDL(@"Ваше устройство не поддерживает 120 Гц")
                                 subtitle:CLDL(@"ProMotion есть только у iPhone 13 Pro и новее Pro-моделей, iPhone 17 и iPad Pro / Air с ProMotion. На этом экране максимум 60 кадров в секунду.")
                                  actions:@[CLDL(@"Понятно")] symbols:@[@"speedometer"] destructive:-1 onPick:^(__unused NSInteger i) {}];
            });
            return;
        }
        [CLDSettings.shared setBoolFromTouch:on forKey:key];
    };
    r.detail = [CLDTheme styled:[CLDSettingsViewController rowDetails][key]];
    __weak CLDRowView *wr = r;
    r.onInfo = ^{ [ws showDetailOf:wr]; };   // the ⓘ an ON row shows instead of its description
    return r;
}
// 21.12: a switch whose key is on until the user turns it off (nothing stored = on)
- (CLDRowView *)defaultOnToggle:(NSString *)symbol title:(NSString *)title subtitle:(NSString *)sub key:(NSString *)key {
    CLDRowView *r = [[CLDRowView alloc] initWithSymbol:symbol title:title subtitle:sub trailing:CLDTrailingToggle];
    id v = [CLDSettings.shared objectForKey:key];
    r.on = !v || [v boolValue];
    __weak typeof(self) ws = self;
    r.onToggle = ^(BOOL on) {
        [CLDSettings.shared setBoolFromTouch:on forKey:key];
        if ([key isEqualToString:@"sponsor.autoSkip"]) dispatch_async(dispatch_get_main_queue(), ^{ [ws rebuild]; });   // the picture follows
    };
    return r;
}
- (NSArray<CLDRowView *> *)sponsorOptions {
    NSMutableArray *o = [NSMutableArray arrayWithObjects:[self sponsorDemoRow],
        [self defaultOnToggle:@"forward.fill" title:CLDL(@"Пропускать рекламу") subtitle:CLDL(@"Выключи, если хочешь только видеть рекламу на шкале.") key:@"sponsor.autoSkip"], nil];
    CLDRowView *sound = [self defaultOnToggle:@"speaker.wave.2.fill" title:CLDL(@"Искать рекламу по звуку")
                                     subtitle:CLDL(@"Одну и ту же рекламу вставляют во много роликов. Мод узнаёт её по звуку, даже если в этом ролике её никто не отмечал. Для этого он ещё раз скачивает лёгкую версию ролика.")
                                          key:@"sponsor.sound"];
    [o addObject:sound];
    CLDRowView *mobile = [self toggleRow:@"globe" title:CLDL(@"По звуку и на мобильном интернете")
                            subtitle:CLDL(@"Без этого по звуку ищется только на Wi-Fi. Лёгкая версия ролика весит обычно от 1 до 3 МБ.") key:@"sponsor.mobile"];
    [mobile needs:@"sponsor.sound" when:^BOOL { id v = [CLDSettings.shared objectForKey:@"sponsor.sound"]; return !v || [v boolValue]; }];
    [o addObject:mobile];
    [o addObject:[self defaultOnToggle:@"chart.line.uptrend.xyaxis" title:CLDL(@"Показывать рекламу красным на шкале") subtitle:nil key:@"sponsor.marks"]];
    return o;
}
- (CLDRowView *)sponsorDemoRow {
    CLDSponsorDemo *d = [[CLDSponsorDemo alloc] initWithFrame:CGRectMake(0, 0, 300, CLDSponsorDemo.height)];
    id v = [CLDSettings.shared objectForKey:@"sponsor.autoSkip"];
    d.skips = !v || [v boolValue];
    CLDRowView *r = [[CLDRowView alloc] initWithSymbol:nil title:nil subtitle:nil trailing:CLDTrailingNone];
    r.below = d;
    return r;
}
// A group heading inside a section's list (0.42). Not a real row: on a section page the rows
// after it go to their own card under this small title; in search it is left out.
static const NSInteger kGroupTag = 7707;
- (CLDRowView *)groupRow:(NSString *)name {
    CLDRowView *r = [[CLDRowView alloc] initWithSymbol:@"circle" title:name subtitle:nil trailing:CLDTrailingNone];
    r.tag = kGroupTag;
    return r;
}

- (UIView *)groupLabel:(NSString *)text {
    CLDTheme *t = CLDTheme.shared;
    UIView *wrap = [UIView new];
    UILabel *l = [UILabel new];
    l.text = text.uppercaseString;
    l.font = [t menuFontOfSize:12 weight:UIFontWeightBold];
    l.textColor = [t.menuAccent colorWithAlphaComponent:0.85];
    if (CLDDesignerLook()) {   // 2.1.24: the reference's titleSmall — as written, the accent lightened
        l.text = text;
        l.font = [t menuFontOfSize:14 weight:UIFontWeightMedium];
        CGFloat r = 0, g = 0, b = 0, a = 1, k = 0.45;
        [t.menuAccent getRed:&r green:&g blue:&b alpha:&a];
        l.textColor = [UIColor colorWithRed:r + (1 - r) * k green:g + (1 - g) * k blue:b + (1 - b) * k alpha:1];
        if (t.design == CLDDesignGlass) {   // 23.12: a SwiftUI list's header — quiet, in the second ink
            l.font = [t menuFontOfSize:15 weight:UIFontWeightSemibold];
            l.textColor = t.textMuted;
        }
        if (CLDMd()) {   // 24.12: titleSmall in the primary itself (lightened it was under 4.5:1 on the light ground)
            l.textColor = [t role:CLDRolePrimary];
            l.numberOfLines = 0;
        }
        l.accessibilityTraits = UIAccessibilityTraitHeader;
        l.translatesAutoresizingMaskIntoConstraints = NO;
        [wrap addSubview:l];
        [NSLayoutConstraint activateConstraints:@[
            [l.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor constant:16],
            [l.trailingAnchor constraintLessThanOrEqualToAnchor:wrap.trailingAnchor],
            [l.topAnchor constraintEqualToAnchor:wrap.topAnchor constant:4],
            [l.bottomAnchor constraintEqualToAnchor:wrap.bottomAnchor],
        ]];
        return wrap;
    }
    l.translatesAutoresizingMaskIntoConstraints = NO;
    [wrap addSubview:l];
    [NSLayoutConstraint activateConstraints:@[
        [l.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor constant:10],
        [l.topAnchor constraintEqualToAnchor:wrap.topAnchor constant:4],
        [l.bottomAnchor constraintEqualToAnchor:wrap.bottomAnchor constant:-2],
    ]];
    return wrap;
}

// 2.1.31 (owner: «сделай больше разделов: меню мода → раздел → мелкие разделы, где подходящие друг другу функции, как в
// маргиТ»): a section's groups («Видео», «Лента», «Акцент» …) are subsections now. The section's page lists them —
// each a row with its own shape, its name and what is inside — and a tap opens the group as a page of its own. A
// section with a single group (or very few rows) stays one page.
- (void)openSub:(NSString *)name {
    CLDHapticSelect();
    CLDSettingsViewController *pg = [CLDSettingsViewController new];
    pg.page = self.page;
    pg.subpage = name;
    pg.uiSnapshot = self.uiSnapshot;
    pg.contextAweme = self.contextAweme;
    [self.navigationController pushViewController:pg animated:YES];
}
- (BOOL)addSubsectionIndex:(NSArray<CLDRowView *> *)rows {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    NSMutableDictionary<NSString *, NSMutableArray<CLDRowView *> *> *byName = [NSMutableDictionary dictionary];
    NSMutableArray<CLDRowView *> *lead = [NSMutableArray array];
    NSString *cur = nil;
    for (CLDRowView *r in rows) {
        if (r.tag == kGroupTag) { cur = r.titleText; if (cur && !byName[cur]) { byName[cur] = [NSMutableArray array]; [names addObject:cur]; } continue; }
        if (cur) [byName[cur] addObject:r]; else [lead addObject:r];
    }
    // 2.1.32 (owner: «для единственной функции «язык» не надо отдельный подраздел; не 1 раздел для одной функции»): only a
    // group of three functions or more is a subsection; a smaller group stays on the page, under its small title.
    NSUInteger total = rows.count, big = 0;
    for (NSString *n in names) if (byName[n].count >= 3) big++;
    if (!big || total < 7) return NO;
    if (lead.count) [self.stack addArrangedSubview:[self cardWithRows:lead]];
    NSMutableArray<CLDRowView *> *links = [NSMutableArray array];
    __weak typeof(self) ws = self;
    void (^flushLinks)(void) = ^{
        if (!links.count) return;
        [self.stack addArrangedSubview:[self cardWithRows:[links copy]]];
        [links removeAllObjects];
    };
    for (NSString *n in names) {
        NSArray<CLDRowView *> *its = byName[n];
        if (its.count < 3) {
            flushLinks();
            if (!its.count) continue;
            UIView *label = [self groupLabel:n];
            [self.stack addArrangedSubview:label];
            if (CLDDesignerLook()) [self.stack setCustomSpacing:8 afterView:label];
            [self.stack addArrangedSubview:[self cardWithRows:its]];
            continue;
        }
        NSMutableArray<NSString *> *what = [NSMutableArray array];
        for (CLDRowView *r in its) if (r.titleText.length && what.count < 3) [what addObject:r.titleText];
        CLDRowView *link = [[CLDRowView alloc] initWithSymbol:[self symbolForGroup:n] title:n
                                                     subtitle:[[what componentsJoinedByString:@", "] lowercaseString] trailing:CLDTrailingChevron];
        link.keepsIcon = YES;
        link.onTap = ^{ [ws openSub:n]; };
        [links addObject:link];
    }
    flushLinks();
    return YES;
}
// A symbol for a subsection, by its name (the shape around it comes from the row).
- (NSString *)symbolForGroup:(NSString *)n {
    NSDictionary<NSString *, NSString *> *m = @{
        CLDL(@"Видео"): @"play.rectangle", CLDL(@"Лента"): @"rectangle.stack", CLDL(@"Акцент"): @"paintpalette",
        CLDL(@"Вид"): @"dock.rectangle", CLDL(@"Язык"): @"globe", CLDL(@"Дизайн-система"): @"square.stack.3d.up",
        CLDL(@"Движение"): @"wind", CLDL(@"Репосты"): @"arrow.2.squarepath", CLDL(@"Скрытие интерфейса"): @"eye.slash",
        CLDL(@"Ник"): @"textformat.abc", CLDL(@"Чаты"): @"bubble.left.and.bubble.right", CLDL(@"Комментарии"): @"text.bubble",
        CLDL(@"Профиль"): @"person.crop.square", CLDL(@"Аватарка"): @"person.crop.circle", CLDL(@"Форма"): @"seal",
    };
    return m[n] ?: @"square.grid.2x2";
}

// A section page: each group → its small title + its own card.
- (void)addGroupedRows:(NSArray<CLDRowView *> *)rows {
    // 2.1.31: a subsection's page shows only its own group; a section's page lists its subsections
    if (self.subpage) {
        NSMutableArray<CLDRowView *> *mine = [NSMutableArray array];
        NSString *cur = nil;
        for (CLDRowView *r in rows) {
            if (r.tag == kGroupTag) { cur = r.titleText; continue; }
            if ([cur isEqualToString:self.subpage]) [mine addObject:r];
        }
        if (mine.count) [self.stack addArrangedSubview:[self cardWithRows:mine]];
        return;
    }
    if (![self.page hasPrefix:@"fn:"] && [self addSubsectionIndex:rows]) return;
    NSMutableArray<CLDRowView *> *chunk = [NSMutableArray array];
    NSString *name = nil;
    void (^flush)(void) = ^{
        if (!chunk.count) return;
        if (name.length) {
            UIView *label = [self groupLabel:name];
            [self.stack addArrangedSubview:label];
            if (CLDDesignerLook()) [self.stack setCustomSpacing:8 afterView:label];
        }
        [self.stack addArrangedSubview:[self cardWithRows:[chunk copy]]];
        [chunk removeAllObjects];
    };
    for (CLDRowView *r in rows) {
        if (r.tag == kGroupTag) { flush(); name = r.titleText; continue; }
        [chunk addObject:r];
    }
    flush();
}

#pragma mark - the designer's pages (15.12)

// A section's page in Material 3 is laid out as on the designer's screens: their groups first, in their order and under
// their names, all on the page itself (no subsection links); whatever the mod has beyond the screens follows, as it was.
- (BOOL)designerPage {
    return self.page && !self.subpage && ![self.page hasPrefix:@"fn:"] && CLDDesignerLook()
        && ![self.page isEqualToString:CLDL(@"Мои бейджи")] && !CLDFold(self.search.text ?: @"").length;
}
// The rows each of the designer's screens has, by the mod's names, in the screen's order (nil: the page as it is).
- (NSArray<NSString *> *)designerKeepFor:(NSString *)page {
    static NSDictionary<NSString *, NSArray<NSString *> *> *spec;
    static NSString *lang;
    NSString *now = [CLDSettings.shared objectForKey:@"app.language"] ?: @"";
    if (!spec || ![lang isEqual:now]) {
        lang = [now description];
        spec = @{
            CLDL(@"Оформление"): @[CLDL(@"Насыщенность"), CLDL(@"Язык"), CLDL(@"Шрифт"), CLDL(@"Новый таббар"), CLDL(@"Кнопка «+»"),
                                  CLDL(@"Вкладки сверху"), CLDL(@"Скрыть Tako"), CLDL(@"Режим производительности"),
                                  CLDL(@"Текущая иконка"), CLDL(@"Иконка"), CLDL(@"Своё изображение"), CLDL(@"Вернуть стандартную иконку")],
            CLDL(@"Лента и видео"): @[CLDL(@"Загрузки"), CLDL(@"Ambient-режим"), CLDL(@"Обложки"), CLDL(@"Регион"), CLDL(@"Страна")],
            CLDL(@"Профиль"): @[CLDL(@"Новый вид профиля"), CLDL(@"Форма аватара"), CLDL(@"Рамка"), CLDL(@"Удалить репосты"),
                               CLDL(@"Как удалять")],
            CLDL(@"Чаты"): @[CLDL(@"Лайки"), CLDL(@"Комментарии"), CLDL(@"Подписчики"), CLDL(@"Отметки"),
                              CLDL(@"Входящие в Material 3"), CLDL(@"Фон комментариев")],
            CLDL(@"Приватность"): @[CLDL(@"Призрак"), CLDL(@"Пароль на TikTok"), CLDL(@"Защита данных"), CLDL(@"Отменённые сообщения"),
                                   CLDL(@"Кнопка Telegram в профиле")],
            CLDL(@"Смифняфки"): @[CLDL(@"Невесомость"), CLDL(@"Лаги"), CLDL(@"Конаты"), CLDL(@"Настройки конат"), CLDL(@"Частицы"),
                                 CLDL(@"Скримеры"), CLDL(@"Аварийка")],
            CLDL(@"Огонёк"): @[CLDL(@"Автоогонёк"), CLDL(@"Кому продлевать"), CLDL(@"Время продления"), CLDL(@"Что отправлять"),
                              CLDL(@"Автопрокачка огонька"), CLDL(@"Тест отправки"), CLDL(@"Журнал и логи")],
            CLDL(@"Разделы"): @[CLDL(@"Флаги TikTok"), CLDL(@"Журнал и отчёт"), CLDL(@"Отчёты о сбоях"), CLDL(@"Сообщить о баге")],
            CLDL(@"Настройки мода"): @[CLDL(@"Экспорт"), CLDL(@"Импорт"), CLDL(@"Об обновлениях")],
            CLDL(@"Админ-панель"): @[CLDL(@"Найти человека"), CLDL(@"Найти по @username"), CLDL(@"Найти или добавить по UID"), CLDL(@"Найти по SkyID"), CLDL(@"Последний открытый"), CLDL(@"Мой аккаунт"), CLDL(@"Все с бейджами"),
                                    CLDL(@"Рекомендованные"), CLDL(@"Кто кому выдал"), CLDL(@"Промокоды"), CLDL(@"Это устройство"),
                                    CLDL(@"Токен сервера"), CLDL(@"Сервер значков"), CLDL(@"Опубликовать сейчас"), CLDL(@"Обновить с сервера"),
                                    CLDL(@"Экспорт JSON")],
        };
    }
    if ([page hasPrefix:CLDL(@"Админ-панель")]) page = CLDL(@"Админ-панель");
    if (CLDMd() && [page isEqualToString:CLDL(@"Админ-панель")]) return nil;   // 23.12: written down in the frame's own order
    return spec[page];
}
- (void)flushDesignerPage {
    NSArray<NSArray<CLDRowView *> *> *chunks = self.designerChunks;
    self.designerChunks = nil;
    if ([self mdPlanned]) { [self mdLayPage:chunks ?: @[]]; return; }
    if (!chunks.count) return;
    if (CLDMd() && [self.page hasPrefix:CLDL(@"Админ-панель")]) { [self mdLayAdmin:chunks]; return; }
    // a name before a row the screens put under a name of their own
    NSDictionary<NSString *, NSString *> *before = @{
        CLDL(@"Пароль на TikTok"): CLDL(@"Защита"),
        CLDL(@"Отменённые сообщения"): CLDL(@"Сообщения"),
        CLDL(@"Кому продлевать"): CLDL(@"Как продлевать?"),
        CLDL(@"Тест отправки"): CLDL(@"Проверка"),
        CLDL(@"Отчёты о сбоях"): CLDL(@"Сбои"),
    };
    // the screens' groups, in order: the name shown, then the mod's groups gathered under it
    NSDictionary<NSString *, NSArray<NSArray<NSString *> *> *> *order = @{
        CLDL(@"Оформление"): @[@[CLDL(@"Дизайн-система")], @[CLDL(@"Акцент")], @[CLDL(@"Язык")], @[CLDL(@"Шрифт")], @[CLDL(@"Вид")],
                               @[CLDL(@"Скрытие интерфейса")], @[CLDL(@"Движение")], @[CLDL(@"Иконка приложения")]],
        CLDL(@"Лента и видео"): @[@[CLDL(@"Видео")], @[CLDL(@"Лента")], @[CLDL(@"Обложки и регион"), CLDL(@"Обложки"), CLDL(@"Регион")]],
        CLDL(@"Профиль"): @[@[CLDL(@"Вид профиля")], @[CLDL(@"Аватар")], @[CLDL(@"Репосты")]],
        CLDL(@"Чаты"): @[@[CLDL(@"Уведомления")], @[CLDL(@"Входящие")], @[CLDL(@"Комментарии")]],
        CLDL(@"Приватность"): @[@[CLDL(@"Защита")], @[CLDL(@"Сообщения"), CLDL(@"Сообщения"), CLDL(@"Telegram")]],
    };
    NSMutableArray<NSString *> *names = [NSMutableArray array];          // block names, in the code's order ("" — no name)
    NSMutableArray<NSMutableArray<CLDRowView *> *> *blocks = [NSMutableArray array];
    for (NSArray<CLDRowView *> *chunk in chunks) {
        NSMutableArray<CLDRowView *> *cur = nil;
        for (CLDRowView *r in chunk) {
            NSString *put = r.tag == kGroupTag ? r.titleText : before[r.titleText ?: @""];
            if (put || !cur) {
                [names addObject:put ?: @""];
                cur = [NSMutableArray array];
                [blocks addObject:cur];
            }
            if (r.tag != kGroupTag) [cur addObject:r];
        }
    }
    NSMutableArray<NSString *> *outNames = [NSMutableArray array];
    NSMutableArray<NSMutableArray<CLDRowView *> *> *outRows = [NSMutableArray array];
    NSMutableIndexSet *used = [NSMutableIndexSet indexSet];
    if (blocks.count && !names[0].length) { [outNames addObject:@""]; [outRows addObject:blocks[0]]; [used addIndex:0]; }
    for (NSArray<NSString *> *g in order[self.page] ?: @[]) {
        NSMutableArray<CLDRowView *> *rows = [NSMutableArray array];
        NSArray<NSString *> *from = g.count > 1 ? [g subarrayWithRange:NSMakeRange(1, g.count - 1)] : g;
        for (NSUInteger i = 0; i < blocks.count; i++)
            if (![used containsIndex:i] && [from containsObject:names[i]]) { [rows addObjectsFromArray:blocks[i]]; [used addIndex:i]; }
        if (rows.count) { [outNames addObject:g[0]]; [outRows addObject:rows]; }
    }
    for (NSUInteger i = 0; i < blocks.count; i++) {
        if ([used containsIndex:i] || !blocks[i].count) continue;
        NSUInteger same = [outNames indexOfObject:names[i]];   // a group met again further on joins the first one
        if (names[i].length && same != NSNotFound && same >= outNames.count - 1) { [outRows[same] addObjectsFromArray:blocks[i]]; continue; }
        [outNames addObject:names[i]];
        [outRows addObject:blocks[i]];
    }
    // 16.12 (owner: «те же разделы… убери странные лишние настройки, то что не вписывается»): a page shows the rows of the
    // designer's screen in its order. 23.12 (owner, Saved 336508: «таких разворотов максимально мало»): the rest no longer
    // folds into «Ещё»; it stands under the same group's name, after the designer's rows
    NSArray<NSString *> *keep = [self designerKeepFor:self.page];
    if (keep) {
        for (NSUInteger i = 0; i < outRows.count; i++) {
            NSMutableArray<CLDRowView *> *kept = [NSMutableArray array], *rest = [NSMutableArray array];
            NSMutableArray<NSNumber *> *rank = [NSMutableArray array];
            double last = -1;
            for (CLDRowView *r in outRows[i]) {
                NSString *t = [r respondsToSelector:@selector(titleText)] ? r.titleText : nil;
                NSUInteger at = t.length ? [keep indexOfObject:t] : NSNotFound;
                if (t.length && at == NSNotFound) { [rest addObject:r]; continue; }
                last = t.length ? (double)at : last + 0.001;
                [kept addObject:r];
                [rank addObject:@(last)];
            }
            NSArray *order = [kept copy];
            NSArray *sorted = [order sortedArrayWithOptions:NSSortStable usingComparator:^NSComparisonResult(CLDRowView *x, CLDRowView *y) {
                return [rank[[order indexOfObjectIdenticalTo:x]] compare:rank[[order indexOfObjectIdenticalTo:y]]];
            }];
            outRows[i] = [[sorted arrayByAddingObjectsFromArray:rest] mutableCopy];
        }
    }
    for (NSUInteger i = 0; i < outRows.count; i++) {
        if (!outRows[i].count) continue;
        if (outNames[i].length) {
            UIView *label = [self groupLabel:outNames[i]];
            [self.stack addArrangedSubview:label];
            [self.stack setCustomSpacing:8 afterView:label];
        }
        [self.stack addArrangedSubview:[self cardWithRows:outRows[i]]];
    }
}

#pragma mark - Material 3 pages (24.12: the owner's NodeRaft drawing, by the reference)

// A page in its order: blocks of a name (or none) and what stands under it. An item is a row by the name the mod gives it, or
//   "#x"      a card of its own (mdPiece:)
//   "+x"      rows made for these pages (mdOwnRows:)
//   "*>Name"  a tile that opens a part of the page: its own plan below, else the group of that name; tiles that follow one
//             another make one joined grid. "*=Name" opens another section, "*:Name" a function's page, "*Name" does what
//             mdTile: says
// Which section has what, the parts and the order are the reference's (24.12, the owner: «меню прям 1в1 как там по разделам»);
// what the reference has no such thing for stands in the section nearest by meaning.
//   "~Name"   every row of the mod's group of that name ("~" alone: the ones before the first group)
// What a page has beyond its plan follows under the mod's own group names, so nothing gets lost.
- (NSDictionary<NSString *, NSArray<NSArray<NSString *> *> *> *)mdPlans {
    static NSDictionary *plans;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ plans = @{
        @"Профиль": @[
            @[@"", @"+skyid"], @[@"", @"+gift"], @[@"", @"*=Мои бейджи", @"*>Рамка аватара", @"*Градиент ника", @"*Шрифт ника"],
            @[@"Аккаунт", @"+ids", @"Войти по коду"],
            @[@"Вид профиля", @"+look", @"Новый вид профиля", @"Порядок капсул", @"Кнопка Telegram в профиле"],
            @[@"Мои репосты", @"+reposts", @"Удалить репосты", @"Как удалять"],
        ],
        @"Профиль/Рамка аватара": @[ @[@"", @"+pic:frame", @"+frames"], @[@"", @"+gift"] ],
        @"Мои бейджи": @[
            @[@"", @"#badgetabs"], @[@"", @"+pic:badges", @"Значки", @"+order", @"Мой кастомный бейдж", @"Значки и градиенты"],
            @[@"Ник", @"+gradient", @"Шрифт ника"], @[@"Проверка", @"Аккаунт подтверждён", @"Подтвердить аккаунт"], @[@"", @"+gift"],
        ],
        @"Мои бейджи/Градиент ника": @[ @[@"", @"+pic:nick", @"Градиент ника", @"Градиент", @"Свой градиент", @"Цвет ника"] ],
        @"Мои бейджи/1": @[ @[@"", @"#badgetabs", @"#nobadges"], @[@"", @"~", @"+gift"], @[@"", @"#support"] ],
        @"Лента и видео": @[
            @[@"", @"*>Лента", @"*>Видео", @"*:Спонсор-блок", @"*>Регион", @"*:Антивыгорание", @"*:Загрузки"],
            @[@"Укачивание", @"Против укачивания"], @[@"Камера", @"~Камера"],
        ],
        @"Лента и видео/Лента": @[
            @[@"", @"+pic:feed", @"Без LIVE", @"Без ИИ-видео", @"Без подборок", @"Скрытые авторы", @"Фильтр хэштегов", @"Полные числа", @"Дата и регион", @"Формат даты", @"Точные даты"],
            @[@"Навигация", @"Вкладки сверху", @"Скрыть Tako", @"Видео под таббаром", @"Вкладка «Музыка»"],
            @[@"Ambient-режим", @"Ambient-режим"], @[@"Вибрация в такт", @"Вибрация в такт", @"Что слушать", @"Сила"],
            @[@"Упрощённая лента", @"Описание по ⓘ"], @[@"Фильтр по дате", @"#ages"],
        ],
        @"Лента и видео/Видео": @[ @[@"", @"Видео на весь экран", @"Анти-HDR", @"Статистика для всех"], @[@"Частота кадров", @"ProMotion · 120 Гц"] ],
        @"Лента и видео/Регион": @[ @[@"", @"Регион", @"Страна"] ],
        @"Приватность": @[
            @[@"", @"*:Призрак", @"*>Защита входа"], @[@"Защита данных", @"Защита данных"], @[@"Отменённые сообщения", @"Отменённые сообщения"],
        ],
        @"Приватность/Защита входа": @[ @[@"", @"Пароль на TikTok", @"+bio"] ],
        @"Огонёк": @[
            @[@"", @"+pic:streak", @"Автоогонёк", @"Кому продлевать", @"Время продления", @"Что отправлять"],
            @[@"", @"#stickers"], @[@"Проверка", @"Автопрокачка огонька", @"Тест отправки", @"Журнал и логи"],
        ],
        @"Чаты": @[
            @[@"Комментарии", @"Фон комментариев", @"Круглые стикеры"],
            @[@"Входящие", @"Без групп", @"Кнопка «Новый чат»", @"Скрывать «мысли»", @"Точное время сообщений", @"Новая папка чатов"],
        ],
        @"Чаты/Уведомления": @[ @[@"Какие уведомления приходят", @"+notices"], @[@"", @"+pushes", @"Уведомления в iOS"] ],
        @"Смифняфки": @[
            @[@"", @"*:Конаты", @"*:Скримеры", @"*>Частицы"], @[@"Невесомость", @"Невесомость"],
            @[@"Аварийка", @"+pic:alarm", @"Аварийка", @"+alarm"], @[@"Лаги", @"Лаги"],
        ],
        @"Смифняфки/Частицы": @[ @[@"", @"#falltabs"], @[@"", @"+pic:fall", @"+fall"] ],
        @"Разделы": @[
            @[@"", @"+log", @"Отчёты о сбоях", @"Сообщить о баге", @"Записывать подвисания", @"Скопировать диагностику"],
            @[@"", @"Об обновлениях"], @[@"Для разработчика", @"~Для разработчика"],
        ],
        @"Настройки мода": @[ @[@"", @"+files"], @[@"", @"#filenote"] ],
        @"Пожертвования": @[
            @[@"Способ поддержки", @"Поддержать по SkyID", @"ЮMoney", @"Звёзды Telegram", @"Пожертвовать любую сумму", @"Мои донаты"], @[@"", @"#giving"],
            @[@"Проверка", @"Отправить чек боту", @"Скопировать сообщение для бота"],
            @[@"Мой SkyID", @"~Мой SkyID"], @[@"Мой SkyTok ID", @"~Мой SkyTok ID"], @[@"Поддержать команду", @"~Поддержать команду"],
        ],
        @"Оформление": @[
            @[@"", @"*>TikTok в стиле Material 3", @"*>Тема", @"*>Шрифт", @"*>Анимации интерфейса"],
            @[@"Анимация печати", @"Стиль", @"Скорость", @"Удаление", @"Толстая каретка"], @[@"Моушен блюр", @"Моушен блюр"], @[@"", @"Язык"],
        ],
        @"Оформление/TikTok в стиле Material 3": @[
            @[@"Анимация загрузки", @"+loader", @"Анимация загрузки"], @[@"Форма аватара", @"Форма аватара", @"Форма", @"Вращение формы", @"Скорость вращения"],
            @[@"", @"Новый таббар", @"Таббар-капсула", @"Кнопка «+»", @"Новые вкладки сверху", @"Волна в перемотке", @"Входящие в Material 3"],
            @[@"Обложки", @"Обложки", @"Скругление"],
        ],
        @"Оформление/Тема": @[ @[@"", @"~Тема"], @[@"Акцент", @"Насыщенность", @"Лайк в цвет акцента", @"Цвет акцента на все фоны"] ],
        @"Оформление/Шрифт": @[ @[@"", @"~Шрифт"] ],
        @"Оформление/Анимации интерфейса": @[ @[@"", @"Желейные кнопки", @"Анимация лайка", @"Режим производительности"] ],
        @"Оформление/Иконка приложения": @[ @[@"", @"+iconnow"], @[@"Иконки SkyTok", @"#icons"], @[@"", @"Своё изображение", @"+iconback"] ],
    }; });
    return plans;
}
// The mod's rows a page shows in another way: the tiles, the tabs or a part of the page in their place.
- (NSSet<NSString *> *)mdReplaced {
    static NSSet *names;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        names = [NSSet setWithArray:@[@"Фильтр по дате", @"Какие уведомления приходят", @"Что мод видел", @"Мои значки", @"Рамка", @"Частицы", @"Где", @"Подарочный код", @"Иконка", @"Порядок и показ", @"Экспорт", @"Импорт",
                                      @"Дизайн-система",      // the home's look card has the three designs
                                      @"Анимация печати", @"Призрак", @"Скримеры", @"Конаты", @"Настройки конат", @"Спонсор-блок", @"Антивыгорание", @"Загрузки"]];
    });
    return names;
}
- (NSArray<NSArray<NSString *> *> *)mdPlan {
    for (NSString *key in [self mdPlans]) {
        NSArray<NSString *> *at = [key componentsSeparatedByString:@"/"];
        if (![CLDL(at[0]) isEqualToString:self.page]) continue;
        NSString *part = at.count > 1 ? at[1] : nil;
        if ([part isEqualToString:@"1"]) { if (!self.subpage && _badgeTab == 1) return [self mdPlans][key]; continue; }
        if (!part && !self.subpage && _badgeTab != 1) return [self mdPlans][key];
        if (part && self.subpage && [CLDL(part) isEqualToString:self.subpage]) return [self mdPlans][key];
    }
    return self.subpage ? @[@[@"", [@"~" stringByAppendingString:self.subpage]]] : nil;
}
- (BOOL)mdPlanned {
    return CLDMd() && self.page && ![self.page hasPrefix:@"fn:"] && ![self.page hasPrefix:CLDL(@"Админ-панель")] && !CLDFold(self.search.text ?: @"").length;
}

- (void)mdPut:(UIView *)v gap:(CGFloat)gap {
    UIView *last = self.stack.arrangedSubviews.lastObject;
    if (last) [self.stack setCustomSpacing:gap afterView:last];
    [self.stack addArrangedSubview:v];
}
// The pages of functions laid out whole: a picture where the setting has something to show, the function's own rows with its
// switch among them. YES: nothing of the usual page of a function goes under them.
- (BOOL)mdLayWhole {
    if (!CLDMd() || ![self.page hasPrefix:@"fn:"] || CLDFold(self.search.text ?: @"").length) return NO;
    NSString *fn = [self.page substringFromIndex:3];
    __weak typeof(self) ws = self;
    if ([fn isEqualToString:CLDL(@"Призрак")]) {   // 24.12 (the reference): the picture and the switch, then each kind with a switch of its own
        CLDRowView *on = [self toggleRow:@"eye.slash" title:CLDL(@"Режим призрака") subtitle:nil key:@"feature.ghost"];
        [self mdPut:[self cardWithRows:@[[self livePreviewRow:CLDLivePreviewPrivacy], on]] gap:8];
        [self mdPut:[self mdNote:CLDL(@"Отмеченное ниже другие не увидят, пока режим включён.")] gap:12];
        [self mdPut:[self groupLabel:CLDL(@"Что скрыть")] gap:16];
        [self mdPut:[self cardWithRows:[self ghostSwitches]] gap:8];
        return YES;
    }
    if ([fn isEqualToString:CLDL(@"Конаты")]) {
        CLDRowView *on = [self toggleRow:@"hare" title:CLDL(@"Конаты") subtitle:nil key:@"feature.konata"];
        [self mdPut:[self cardWithRows:@[[self mdPictureRow:CLDM3PicKonata], on]] gap:8];
        UIView *sizes = CLDKonataSizesCard();
        CLDStandBack(sizes, @"feature.konata");
        [self mdPut:sizes gap:12];
        for (NSArray *group in CLDKonataRowGroups(self)) {
            NSString *name = group[0];
            if (name.length) [self mdPut:[self groupLabel:name] gap:16];
            for (CLDRowView *r in group[1]) [r needs:@"feature.konata"];
            [self mdPut:[self cardWithRows:group[1]] gap:name.length ? 8 : 12];
        }
        return YES;
    }
    if ([fn isEqualToString:CLDL(@"Цвета интерфейса")]) {   // 23.12 (Saved 336676): the reference's fourteen, by what they paint
        [self mdPut:[self mdNote:CLDThemeDarkNow(self) ? CLDL(@"Цвета для тёмной темы. Для светлой они свои: включи её в TikTok и выбери.")
                                                       : CLDL(@"Цвета для светлой темы. Для тёмной они свои: включи её в TikTok и выбери.")] gap:8];
        NSArray *groups = @[ @[CLDL(@"Акцент"), @"accent", @"control", @"switch", @"progress"],
                             @[CLDL(@"Фон"), @"background", @"secondary_background", @"surface", @"divider"],
                             @[CLDL(@"Текст"), @"text", @"secondary_text"],
                             @[CLDL(@"Навигация"), @"selected_tab", @"nav_icon"],
                             @[CLDL(@"Профиль"), @"profile", @"nickname"] ];
        for (NSArray<NSString *> *g in groups) {
            NSMutableArray *rows = [NSMutableArray array];
            for (NSUInteger i = 1; i < g.count; i++) [rows addObject:[self themeRoleRow:g[i]]];
            [self mdPut:[self groupLabel:g[0]] gap:16];
            [self mdPut:[self cardWithRows:rows] gap:8];
        }
        return YES;
    }
    if ([fn isEqualToString:CLDL(@"Где ходят")]) {
        [self mdPut:CLDKonataWalk() gap:8];
        [self mdPut:[self mdNote:CLDL(@"Потяни картинку вверх или вниз. Двойное касание вернёт как было.")] gap:12];
        return YES;
    }
    if ([fn isEqualToString:CLDL(@"Коната")]) {
        [self mdPut:[self cardWithRows:[@[[self mdPictureRow:CLDM3PicKonataOne]] arrayByAddingObjectsFromArray:CLDKonataPictureRows(self)]] gap:8];
        return YES;
    }
    if ([fn isEqualToString:CLDL(@"Скримеры")]) {
        CLDRowView *on = [self toggleRow:@"asterisk" title:CLDL(@"Скримеры") subtitle:nil key:@"fun.screamer"];
        CLDRowView *pic = [self valueRow:@"photo" title:CLDL(@"Своя картинка") value:CLDScreamerHasImage() ? CLDL(@"своя") : nil
                                     tap:^{ if (ws) CLDPickPhoto(ws, ^(UIImage *img) { if (img) CLDScreamerSaveImage(img); [ws rebuild]; }); }];
        CLDRowView *snd = [self valueRow:@"speaker.wave.3" title:CLDL(@"Свой звук") value:CLDScreamerHasSound() ? CLDL(@"свой") : nil
                                     tap:^{ if (ws) CLDScreamerPickSound(ws, ^(__unused NSString *st) { [ws rebuild]; }); }];
        CLDRowView *back = [self linkRow:@"arrow.uturn.backward" title:CLDL(@"Вернуть конату") subtitle:nil tap:^{ CLDScreamerReset(); [ws rebuild]; }];
        for (CLDRowView *r in @[pic, snd, back]) [r needs:@"fun.screamer"];
        [self mdPut:[self cardWithRows:@[[self mdPictureRow:CLDM3PicScream], on, pic, snd, back]] gap:8];
        [self mdPut:CLDM3Button(CLDL(@"Показать сейчас"), YES, ^{ CLDScreamerShowNow(); }) gap:16];
        return YES;
    }
    if ([fn isEqualToString:CLDL(@"Аварийка")]) {
        CLDRowView *alarm = [self toggleRow:@"light.beacon.max.fill" title:CLDL(@"Аварийка") subtitle:nil key:@"fun.avariyka"];
        [self mdPut:[self cardWithRows:@[[self mdPictureRow:CLDM3PicAlarm], alarm]] gap:8];
        [self mdPut:[self mdNote:CLDL(@"Появляется раз в пару минут. Закрыть можно крестиком через 5 секунд.")] gap:12];
        [self mdPut:CLDM3Button(CLDL(@"Показать сейчас"), YES, ^{ [ws dismissViewControllerAnimated:YES completion:^{ CLDAvariykaShowNow(); }]; }) gap:16];
        return YES;
    }
    if ([fn isEqualToString:CLDL(@"Антивыгорание")]) {
        CLDRowView *burn = [self toggleRow:@"circle.lefthalf.filled" title:CLDL(@"Антивыгорание") subtitle:nil key:kFlagOLED];
        [self mdPut:[self cardWithRows:@[burn]] gap:8];
        [self mdPut:[self mdNote:CLDL(@"Раз в 20 секунд кнопки и нижняя панель сдвигаются на пару точек, чтобы не оставить след на экране. Яркость не меняется.")] gap:12];
        return YES;
    }
    return NO;
}
// The admin's page: the same groups as everywhere, a name 20 under the card before and 8 over its own.
- (void)mdLayAdmin:(NSArray<NSArray<CLDRowView *> *> *)chunks {
    BOOL first = YES;
    for (NSArray<CLDRowView *> *chunk in chunks) {
        NSArray<CLDRowView *> *rows = [self withoutGroups:chunk];
        if (!rows.count) continue;
        CLDRowView *name = chunk.firstObject.tag == kGroupTag ? chunk.firstObject : nil;
        if (name) [self mdPut:[self groupLabel:name.titleText] gap:first ? 4 : 16];   // the label has 4 of its own above
        [self mdPut:[self cardWithRows:rows] gap:name ? 8 : first ? 8 : 12];
        first = NO;
    }
}
- (void)mdLayPage:(NSArray<NSArray<CLDRowView *> *> *)chunks {
    // the page's rows by the mod's groups
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    NSMutableDictionary<NSString *, NSMutableArray<CLDRowView *> *> *groups = [NSMutableDictionary dictionary];
    NSString *cur = @"";
    for (NSArray<CLDRowView *> *chunk in chunks) {
        cur = @"";
        for (CLDRowView *r in chunk) {
            if (r.tag == kGroupTag) { cur = r.titleText ?: @""; continue; }
            if (!groups[cur]) { groups[cur] = [NSMutableArray array]; [names addObject:cur]; }
            [groups[cur] addObject:r];
        }
    }
    NSHashTable<CLDRowView *> *used = [NSHashTable hashTableWithOptions:NSPointerFunctionsObjectPointerPersonality];
    NSArray *plan = [self mdPlan];
    BOOL first = YES;
    for (NSArray<NSString *> *block in plan) {
        __block BOOL said = !block[0].length;
        __block UIView *before = nil;
        CGFloat into = first ? (said ? 8 : 4) : said ? 12 : 16;   // the label has 4 of its own above
        void (^put)(UIView *) = ^(UIView *v) {
            if (!said) { [self mdPut:[self groupLabel:CLDL(block[0])] gap:into]; said = YES; [self mdPut:v gap:8]; }
            else [self mdPut:v gap:before ? 12 : into];
            before = v;
        };
        NSMutableArray<CLDRowView *> *rows = [NSMutableArray array];
        NSMutableArray<NSString *> *tiles = [NSMutableArray array];
        for (NSUInteger i = 1; i <= block.count; i++) {
            NSString *item = i < block.count ? block[i] : nil;
            if (tiles.count && ![item hasPrefix:@"*"]) { UIView *g = [self mdGrid:tiles]; if (g) put(g); [tiles removeAllObjects]; }
            if (rows.count && (!item || [item hasPrefix:@"#"] || [item hasPrefix:@"*"])) { put([self cardWithRows:[rows copy]]); [rows removeAllObjects]; }
            if (!item) break;
            if ([item hasPrefix:@"*"]) { [tiles addObject:[item substringFromIndex:1]]; continue; }
            if ([item hasPrefix:@"#"]) { UIView *v = [self mdPiece:[item substringFromIndex:1]]; if (v) put(v); continue; }
            for (CLDRowView *r in [self mdRowsFor:item groups:groups]) {
                if ([used containsObject:r]) continue;
                [used addObject:r];
                [rows addObject:r];
            }
        }
        if (before) first = NO;
    }
    if (self.subpage) return;
    // what the plan does not name: under the mod's own group names; the rows of the page's parts are on those parts
    NSMutableSet<NSString *> *away = [NSMutableSet set], *partGroups = [NSMutableSet set];
    for (NSString *n in [self mdReplaced]) [away addObject:CLDL(n)];
    for (NSArray<NSString *> *block in plan) for (NSString *item in block) if ([item hasPrefix:@"*>"]) [partGroups addObject:CLDL([item substringFromIndex:2])];
    for (NSString *key in [self mdPlans]) {
        NSArray<NSString *> *at = [key componentsSeparatedByString:@"/"];
        if (at.count < 2 || ![CLDL(at[0]) isEqualToString:self.page]) continue;
        BOOL whole = NO;   // a part that picks its rows by name leaves the rest of the mod's group of that name here
        for (NSArray<NSString *> *block in [self mdPlans][key]) for (NSString *item in block) if ([item isEqualToString:[@"~" stringByAppendingString:at[1]]]) whole = YES;
        if (!whole) [partGroups removeObject:CLDL(at[1])];
        for (NSArray<NSString *> *block in [self mdPlans][key]) for (NSUInteger i = 1; i < block.count; i++) {
            if ([block[i] hasPrefix:@"~"]) { if (block[i].length > 1) [partGroups addObject:CLDL([block[i] substringFromIndex:1])]; }
            else [away addObject:CLDL(block[i])];
        }
    }
    for (NSString *n in names) {
        if (n.length && [partGroups containsObject:n]) continue;
        NSMutableArray<CLDRowView *> *rest = [NSMutableArray array];
        BOOL named = NO;
        for (CLDRowView *r in groups[n]) {
            if ([used containsObject:r] || (r.titleText.length && [away containsObject:r.titleText])) continue;
            // rows made anew for the plan (SkyID's, the biometrics') stand for the ones of the list
            if (r.titleText.length && [_mdMade containsObject:r.titleText]) continue;
            if (r.titleText.length) named = YES;
            [rest addObject:r];
        }
        if (!named) continue;   // only pictures are left: the plan has its own
        if (n.length) { [self mdPut:[self groupLabel:n] gap:16]; [self mdPut:[self cardWithRows:rest] gap:8]; }
        else [self mdPut:[self cardWithRows:rest] gap:12];
    }
}
- (NSArray<CLDRowView *> *)mdRowsFor:(NSString *)item groups:(NSDictionary<NSString *, NSArray<CLDRowView *> *> *)groups {
    unichar how = [item characterAtIndex:0];
    NSString *name = [item substringFromIndex:1];
    if (how == '~') return groups[name.length ? CLDL(name) : @""] ?: @[];
    if (how == '+') {
        NSArray<CLDRowView *> *own = [self mdOwnRows:name];
        if (!_mdMade) _mdMade = [NSMutableSet set];
        for (CLDRowView *r in own) if (r.titleText.length) [_mdMade addObject:r.titleText];
        return own;
    }
    CLDRowView *r = _mdRows[CLDL(item)];
    if (!r) return @[];
    // the settings of such a function stand right under it, so the row has no page to open
    if (r.opensPage && [@[@"Дата и регион", @"Обложки", @"Форма аватара", @"Вибрация в такт", @"Аварийка"] containsObject:item]) { r.opensPage = NO; r.onTap = nil; }
    return @[r];
}
// The reference's shelfGrid: the parts of a page two in a line, 2 apart, as one shape — 22 at its outer corners, 5 inside; a
// last one alone takes the whole line. A tile is 64 high: a bare 24 glyph in the accent, the name in 15 medium.
- (UIView *)mdGrid:(NSArray<NSString *> *)names {
    CLDTheme *t = CLDTheme.shared;
    NSMutableArray<CLDM3Tile *> *tiles = [NSMutableArray array];
    for (NSString *item in names) {
        NSString *symbol = nil, *title = nil;
        void (^go)(void) = [self mdTile:item title:&title symbol:&symbol];
        if (!go) continue;
        CLDM3Tile *tile = [[CLDM3Tile alloc] initWithFill:t.surface corners:(const CGFloat[4]){ 5, 5, 5, 5 }];
        [tile lead:[UIImage cld_glyph:symbol box:24] ink:t.menuAccent say:title font:[t menuFontOfSize:15 weight:UIFontWeightMedium] ink:t.textPrimary];
        tile.onTap = go;
        [tiles addObject:tile];
    }
    [CLDM3Tile level:tiles];
    return tiles.count ? [self mdJoin:tiles inLine:2 height:64] : nil;
}
// Tiles as one shape: `n` in a line, 2 apart.
- (UIView *)mdJoin:(NSArray<CLDM3Tile *> *)tiles inLine:(NSUInteger)n height:(CGFloat)h {
    UIStackView *all = [UIStackView new];
    all.axis = UILayoutConstraintAxisVertical;
    all.spacing = 2;
    NSUInteger lines = (tiles.count + n - 1) / n;
    for (NSUInteger l = 0; l < lines; l++) {
        NSArray<CLDM3Tile *> *line = [tiles subarrayWithRange:NSMakeRange(l * n, MIN(n, tiles.count - l * n))];
        BOOL alone = line.count == 1;   // a last one alone spans the line; two of three keep their column
        for (NSUInteger c = 0; c < line.count; c++) {
            BOOL left = c == 0, right = alone || c == n - 1, last = l == lines - 1;
            // the line over a shorter last one ends the shape at its free side
            BOOL over = l + 2 == lines && !alone && tiles.count % n > 1 && c >= tiles.count % n;
            const CGFloat r[4] = { l == 0 && left ? 22 : 5, l == 0 && right ? 22 : 5, (last && (right || c == line.count - 1)) || (over && c == n - 1) ? 22 : 5, last && left ? 22 : 5 };
            [line[c] shape:r];
            line[c].wide = alone;
        }
        NSMutableArray<UIView *> *views = [line mutableCopy];
        while (!alone && views.count < n) [views addObject:[UIView new]];
        UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:views];
        row.distribution = UIStackViewDistributionFillEqually;
        row.spacing = 2;
        [row.heightAnchor constraintEqualToConstant:CLDHigh(h)].active = YES;
        [all addArrangedSubview:row];
    }
    return all;
}
// A few pages carry another name here than the mod's own for them.
- (NSString *)mdSaid:(NSString *)name {
    if ([name isEqualToString:CLDL(@"Призрак")]) return CLDL(@"Режим призрака");
    if ([name isEqualToString:CLDL(@"Мои бейджи")]) return CLDL(@"Значки");
    return name;
}
// What a tile of the grid is: its glyph (the reference's own choice for that part) and where it leads; nil: not for this one.
- (void (^)(void))mdTile:(NSString *)item title:(NSString **)title symbol:(NSString **)symbol {
    __weak typeof(self) ws = self;
    unichar how = [item characterAtIndex:0];
    NSString *name = how == '>' || how == '=' || how == ':' ? [item substringFromIndex:1] : item, *said = CLDL(name);
    NSDictionary<NSString *, NSString *> *look = @{
        @"Мои бейджи": @"checkmark.seal.fill", @"Рамка аватара": @"person.crop.circle", @"Градиент ника": @"paintpalette", @"Шрифт ника": @"textformat",
        @"Лента": @"dock.rectangle", @"Видео": @"play.circle", @"Спонсор-блок": @"forward.fill", @"Регион": @"public", @"Антивыгорание": @"eye_open",
        @"Загрузки": @"arrow.down.circle", @"TikTok в стиле Material 3": @"dock.rectangle", @"Тема": @"circle.lefthalf.filled", @"Шрифт": @"textformat",
        @"Анимации интерфейса": @"animation", @"Призрак": @"eye.slash", @"Защита входа": @"lock",
        @"Конаты": @"hare", @"Скримеры": @"exclamationmark.triangle.fill", @"Частицы": @"snowflake",
    };
    *title = [self mdSaid:said];
    *symbol = look[name] ?: @"circle";
    if (how == '>') return ^{ [ws openSub:said]; };
    if (how == '=') return ^{ [ws openSection:said from:nil]; };
    if (how == ':') return ^{ [ws openFunctionPage:[@"fn:" stringByAppendingString:said]]; };
    if ([name isEqualToString:@"Шрифт ника"]) return ^{ [ws pickNickFont]; };
    if ([name isEqualToString:@"Градиент ника"]) return ^{
        BOOL mine = CLDVerifyIsVerified() && [CLDRegistry.shared badgeDefsForUID:[CLDRegistry.shared currentUID]].count;
        [ws openSection:CLDL(@"Мои бейджи") sub:mine ? CLDL(@"Градиент ника") : nil];
    };
    return nil;
}

#pragma mark rows made for these pages

- (NSArray<NSString *> *)mdFallNames { return @[CLDL(@"Выкл"), CLDL(@"Снег"), CLDL(@"Листья"), CLDL(@"Дождь"), CLDL(@"Своя картинка")]; }
- (NSInteger)mdFallKind { return MAX(0, MIN(4, [CLDSettings.shared integerForKey:@"particles.kind"])); }
- (NSArray<CLDRowView *> *)mdOwnRows:(NSString *)name {
    __weak typeof(self) ws = self;
    NSString *me = [CLDRegistry.shared currentUID];
    if ([name isEqualToString:@"skyid"]) return CLDSkyIDSupported() ? @[[self skyIDRow]] : @[];
    if ([name isEqualToString:@"gift"])
        return @[[self linkRow:@"ticket" title:CLDL(@"Подарочный код") subtitle:nil tap:^{ CLDPromoPresent(ws, ^{ [ws rebuild]; }); }]];
    if ([name isEqualToString:@"ids"]) {   // the account's two ids, each copied by a tap
        id model = [CLDRegistry.shared currentUserModel];
        SEL sec = NSSelectorFromString(@"secUserID");
        id sid = [model respondsToSelector:sec] ? ((id (*)(id, SEL))objc_msgSend)(model, sec) : nil;
        CLDRowView *(^one)(NSString *, NSString *, NSString *) = ^CLDRowView *(NSString *symbol, NSString *title, NSString *text) {
            NSString *brief = text.length > 26 ? [NSString stringWithFormat:@"%@…%@", [text substringToIndex:14], [text substringFromIndex:text.length - 8]] : text;
            return [ws linkRow:symbol title:title subtitle:brief tap:^{
                UIPasteboard.generalPasteboard.string = text;
                [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
                [ws devNote:CLDL(@"Скопировано")];
            }];
        };
        NSMutableArray *out = [NSMutableArray array];
        if (me.length) [out addObject:one(@"touchid", CLDL(@"ID аккаунта"), me)];
        if ([sid isKindOfClass:NSString.class] && [sid length]) [out addObject:one(@"link", CLDL(@"ID для ссылок"), sid)];
        return out;
    }
    if ([name isEqualToString:@"reposts"]) return @[[self livePreviewRow:CLDLivePreviewReposts]];
    if ([name isEqualToString:@"loader"]) {   // TikTok's loading as it turns now
        CLDMorphLoader *turn = [[CLDMorphLoader alloc] initWithFrame:CGRectMake(0, 0, 64, 64)];
        UIView *stage = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 300, 104)];
        stage.backgroundColor = CLDTheme.shared.surface;   // the loader takes its colour from what is under it
        turn.center = CGPointMake(150, 52);
        turn.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
        [stage addSubview:turn];
        [turn startAnimating];
        return @[[self previewRow:stage height:104]];
    }
    if ([name isEqualToString:@"alarm"])
        return @[[self linkRow:@"play.circle" title:CLDL(@"Показать сейчас") subtitle:nil tap:^{ [ws dismissViewControllerAnimated:YES completion:^{ CLDAvariykaShowNow(); }]; }]];
    if ([name hasPrefix:@"pic:"]) {
        NSNumber *kind = @{ @"frame": @(CLDM3PicWho), @"badges": @(CLDM3PicBadges), @"nick": @(CLDM3PicNick), @"streak": @(CLDM3PicStreak),
                            @"konata": @(CLDM3PicKonata), @"fall": @(CLDM3PicFall), @"alarm": @(CLDM3PicAlarm), @"feed": @(CLDM3PicFeed) }[[name substringFromIndex:4]];
        return @[[self mdPictureRow:kind.integerValue]];
    }
    if ([name isEqualToString:@"look"]) {   // the profile as it will look, over the switch that changes it
        CLDLivePreview *p = [CLDLivePreview previewOf:CLDLivePreviewProfile];
        __weak CLDLivePreview *wp = p;
        NSString *user = [CLDRegistry.shared currentUsername];
        p.nick = [self mdMyName];
        p.handle = user.length ? [@"@" stringByAppendingString:user] : nil;
        p.avatar = CLDMyAvatarNow(^(UIImage *img) { if (img) wp.avatar = img; }) ?: [self menuCat];
        return @[[self previewRow:p height:[CLDLivePreview heightOf:CLDLivePreviewProfile]]];
    }
    if ([name isEqualToString:@"gradient"]) {
        if (!_mdRows[CLDL(@"Градиент ника")] && !_mdRows[CLDL(@"Свой градиент")] && !_mdRows[CLDL(@"Цвет ника")]) return @[];
        return @[[self valueRow:@"paintpalette" title:CLDL(@"Градиент ника") value:_mdRows[CLDL(@"Градиент ника")] ? [self myGradientName] : [self myColorName]
                            tap:^{ [ws openSub:CLDL(@"Градиент ника")]; }]];
    }
    if ([name isEqualToString:@"bio"]) return CLDLockIsSet() && CLDLockBioAvailable() ? @[[self bioRow]] : @[];
    if ([name isEqualToString:@"frames"]) {
        NSArray<NSString *> *have = me.length ? [CLDRegistry.shared framesForUID:me] : @[];
        NSString *worn = [CLDRegistry.shared frameIDForUID:me];
        if (![have containsObject:worn ?: @""]) worn = nil;
        NSMutableArray *out = [NSMutableArray array];
        for (NSUInteger i = 0; i <= have.count; i++) {
            NSString *fid = i ? have[i - 1] : nil;
            BOOL on = fid ? [fid isEqualToString:worn ?: @""] : !worn;
            CLDRowView *r = [[CLDRowView alloc] initWithSymbol:fid ? @"person.crop.circle" : @"nosign" title:fid ? CLDFrameTitle(fid) : CLDL(@"Без рамки")
                                                      subtitle:nil trailing:on ? CLDTrailingCheck : CLDTrailingNone];
            r.picture = fid ? CLDFramePictureFor(fid) : nil;
            r.onTap = ^{
                if (on) return;
                CLDHapticSelect();
                [CLDSettings.shared setObject:fid ?: @"none" forKey:@"avatar.frameID"];
                CLDSocialSyncSoon();
                CLDLog(@"frame: %@ chosen", fid ?: @"none");
                [ws rebuild];
            };
            [out addObject:r];
        }
        return out;
    }
    if ([name isEqualToString:@"order"]) {
        NSArray<CLDBadgeDef *> *defs = me ? [CLDRegistry.shared badgeDefsForUID:me] : @[];
        if (!defs.count || !CLDVerifyIsVerified()) return @[];
        return @[[self linkRow:@"arrow.up.arrow.down" title:CLDL(@"Порядок и показ") subtitle:CLDL(@"Выбрать и расставить значки") tap:^{ [ws pickMyOrder]; }]];
    }
    if ([name isEqualToString:@"notices"]) {
        NSArray *all = @[@[@"heart.fill", CLDL(@"Лайки"), @"notices.hideLikes"], @[@"bubble.left.and.bubble.right", CLDL(@"Комментарии"), @"notices.hideComments"],
                         @[@"person.fill.badge.plus", CLDL(@"Подписчики"), @"notices.hideFollows"], @[@"at", CLDL(@"Отметки"), @"notices.hideMentions"]];
        NSMutableArray *out = [NSMutableArray array];
        for (NSArray<NSString *> *n in all) {
            CLDRowView *r = [[CLDRowView alloc] initWithSymbol:n[0] title:n[1] subtitle:nil trailing:CLDTrailingToggle];
            NSString *key = n[2];
            r.on = ![CLDSettings.shared boolForKey:key];
            r.onToggle = ^(BOOL on) { [CLDSettings.shared setBoolFromTouch:!on forKey:key]; };
            [out addObject:r];
        }
        return out;
    }
    if ([name isEqualToString:@"pushes"])
        return @[[self linkRow:@"bell" title:CLDL(@"Пуши TikTok") subtitle:CLDL(@"Что приходит, когда приложение закрыто") tap:^{ CLDOpenTikTokNotificationSettings(ws); }]];
    if ([name isEqualToString:@"log"])
        return @[[self linkRow:@"doc.text.magnifyingglass" title:CLDL(@"Журнал и отчёт") subtitle:CLDL(@"Посмотреть события мода")
                           tap:^{ [ws openSection:[@"fn:" stringByAppendingString:CLDL(@"Что мод видел")] from:nil]; }]];
    if ([name isEqualToString:@"files"])
        return @[[self linkRow:@"square.and.arrow.up" title:CLDL(@"Экспорт настроек") subtitle:CLDL(@"Сохранить настройки в файл") tap:^{ [ws exportSettings]; }],
                 [self linkRow:@"square.and.arrow.down" title:CLDL(@"Импорт настроек") subtitle:CLDL(@"Выбрать JSON в приложении «Файлы»") tap:^{ [ws importSettings]; }]];
    if ([name isEqualToString:@"iconnow"]) {   // frame 22: the icon on the Home Screen now; a tap tells whose it is
        if (!CLDIconsHere()) return @[];
        NSString *ident = [self currentIconID], *label = [self appIconName];
        UIImage *pic = ident.length ? CLDResImage([@"cld_icon_" stringByAppendingString:ident]) : CLDResImage(@"cld_logo");
        CLDRowView *r = [self valueRow:@"app.badge" title:CLDL(@"Текущая иконка") value:label tap:^{
            [CLDInfoCard showWithIcon:pic tint:nil title:label body:[ws appIconCredit:ident] ?: CLDL(@"Стоит на экране «Домой». Другую выбери ниже.") details:@[]];
        }];
        if (pic) {
            CGRect box = CGRectMake(0, 0, 40, 40);
            r.picture = [[[UIGraphicsImageRenderer alloc] initWithSize:box.size] imageWithActions:^(__unused UIGraphicsImageRendererContext *c) {
                [[UIBezierPath bezierPathWithRoundedRect:box cornerRadius:13] addClip];
                [pic drawInRect:box];
            }];
        }
        return @[r];
    }
    if ([name isEqualToString:@"iconback"])
        return CLDIconsHere() && [self currentIconID].length
            ? @[[self linkRow:@"arrow.counterclockwise" title:CLDL(@"Вернуть стандартную иконку") subtitle:nil tap:^{ [ws takeIcon:0]; }]] : @[];
    if ([name isEqualToString:@"fall"]) {
        NSArray *places = @[CLDL(@"Профиль и чаты"), CLDL(@"Профиль"), CLDL(@"Чаты"), CLDL(@"Везде")];
        NSInteger where = MAX(0, MIN(3, [CLDSettings.shared integerForKey:@"particles.where"]));
        CLDRowView *own = [self valueRow:@"photo" title:CLDL(@"Своя картинка") value:[self mdFallKind] == 4 ? CLDL(@"выбрана") : @"" tap:^{
            CLDPickPhoto(ws, ^(UIImage *img) {
                if (img) CLDParticleSaveImage(img);
                if (!img && !CLDParticleHasOwn()) return;
                [CLDSettings.shared setInteger:4 forKey:@"particles.kind"];
                [ws rebuild];
            });
        }];
        CLDRowView *at = [self valueRow:@"arrow.up.and.down.and.arrow.left.and.right" title:CLDL(@"Где падают частицы") value:places[(NSUInteger)where] tap:^{
            [CLDSheet showOptionsFrom:ws title:CLDL(@"Где падают частицы") options:places swatches:nil selected:where onPick:^(NSInteger i) {
                [CLDSettings.shared setInteger:i forKey:@"particles.where"];
                [ws rebuild];
            }];
        }];
        CLDRowView *(^tune)(NSString *, NSString *, NSString *, float) = ^CLDRowView *(NSString *sym, NSString *title, NSString *key, float least) {
            id v = [CLDSettings.shared objectForKey:key];
            float now = [v respondsToSelector:@selector(floatValue)] && [v floatValue] > 0 ? [v floatValue] : 1;
            return [ws sliderRow:sym title:title min:least max:3 step:0 value:now format:^NSString *(float x) { return [NSString stringWithFormat:@"×%.2f", x]; }
                        onChange:^(float x) { [CLDSettings.shared setObject:@(x) forKey:key]; }];
        };
        CLDRowView *thick = tune(@"asterisk", CLDL(@"Плотность"), @"particles.density", 0.25), *fast = tune(@"speedometer", CLDL(@"Скорость"), @"particles.speed", 0.3);
        for (CLDRowView *r in @[at, thick, fast]) [r needs:@"particles.kind>0"];
        return @[own, at, thick, fast];
    }
    return @[];
}

#pragma mark pictures and cards of the pages

// The nick as everyone sees it: its font at its size, its colours over its letters (still, as they are everywhere since
// 2.1.69), the badges after its last letter.
UIColor *CLDNickPaint(CGSize text, CGFloat from, CLDUserStyle *style);   // CLDBadgeHook.x
CGFloat CLDNickFontScale(NSString *fid);
- (UIView *)mdNick:(CGFloat)size wght:(CGFloat)wght badges:(BOOL)badges {
    return [self mdNick:size wght:wght badges:badges font:nil];
}
// font: nil the one worn, @"" the usual one
- (UIView *)mdNick:(CGFloat)size wght:(CGFloat)wght badges:(BOOL)badges font:(NSString *)font {
    CLDTheme *t = CLDTheme.shared;
    NSString *uid = [CLDRegistry.shared currentUID];
    CLDUserStyle *st = uid ? [CLDRegistry.shared styleForUID:uid] : nil;
    id fid = font ? font : uid ? CLDSocialMe(uid)[@"font"] : nil;
    UILabel *l = [UILabel new];
    l.text = [self mdMyName];
    l.font = ([fid isKindOfClass:NSString.class] ? CLDNickFont(fid, size * CLDNickFontScale(fid)) : nil) ?: [t m3FontOfSize:size wght:wght];
    l.textColor = [t role:CLDRoleOnSurface];
    CGSize s = [l sizeThatFits:CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX)];
    UIColor *paint = CLDNickPaint(s, 0, st);
    if (paint) l.textColor = paint;
    CGFloat h = MAX(26, ceil(s.height)), w = ceil(s.width) + 2;
    UIView *box = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, h)];
    [box addSubview:l];
    l.frame = CGRectMake(0, (h - ceil(s.height)) / 2, w, ceil(s.height));
    if (badges && st.badges.count) {
        CLDBadgeView *bv = [CLDBadgeView new];
        bv.ownerUID = uid;
        [bv applyBadges:st.badges];
        CGFloat bh = CLDPx(size), x = CLDPx(s.width + CLDBadgeLead(bh)), bw = [bv widthForHeight:bh maxWidth:200];
        bv.frame = CGRectMake(x, CLDBadgeTop(l, h / 2, bh), bw, bh);
        [box addSubview:bv];
        box.frame = CGRectMake(0, 0, x + bw, h);
    }
    return box;
}
- (NSString *)mdMyName {
    NSString *me = [CLDRegistry.shared currentUID];
    id model = [CLDRegistry.shared currentUserModel];
    NSString *nick = [model respondsToSelector:NSSelectorFromString(@"nickname")] ? [[model valueForKey:@"nickname"] description] : nil;
    return nick.length ? nick : (me ? [self nickForUID:me] : nil) ?: [CLDRegistry.shared currentUsername] ?: @"SkyTok";
}
static const NSInteger kNoteTag = 7711;   // the words of mdNote:
- (CLDM3Picture *)mdPicture:(CLDM3Pic)kind {
    CLDM3Picture *p = [CLDM3Picture of:kind];
    __weak CLDM3Picture *wp = p;
    NSString *user = [CLDRegistry.shared currentUsername];
    p.nick = [self mdMyName];
    p.handle = user.length ? [@"@" stringByAppendingString:user] : @"";
    p.avatar = CLDMyAvatarNow(^(UIImage *img) { if (img) wp.avatar = img; }) ?: [self menuCat];
    if (kind == CLDM3PicWho || kind == CLDM3PicBadges) p.frameID = [CLDRegistry.shared frameIDForUID:[CLDRegistry.shared currentUID]];
    if (kind == CLDM3PicWho) p.title = [self mdNick:22 wght:700 badges:NO];
    if (kind == CLDM3PicBadges) p.title = [self mdNick:21 wght:700 badges:YES];
    if (kind == CLDM3PicNick) p.title = [self mdNick:28 wght:700 badges:NO];
    if (kind == CLDM3PicFont) p.title = [self mdNick:24 wght:700 badges:NO];
    return p;
}
// A picture is the first tile of the list whose settings it shows, on the list's own ground.
- (CLDRowView *)mdPictureRow:(CLDM3Pic)kind { CLDM3Picture *p = [self mdPicture:kind]; return [self previewRow:p height:p.height]; }
- (UIView *)mdNote:(NSString *)text {   // the reference's caption under a card: 13, muted, on the rows' own line
    CLDTheme *t = CLDTheme.shared;
    UIView *wrap = [UIView new];
    UILabel *l = [UILabel new];
    l.tag = kNoteTag;
    l.text = text;
    l.font = [t menuFontOfSize:13 weight:UIFontWeightRegular];
    l.textColor = t.textMuted;
    l.numberOfLines = 0;
    l.translatesAutoresizingMaskIntoConstraints = NO;
    [wrap addSubview:l];
    [NSLayoutConstraint activateConstraints:@[
        [l.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor constant:16],
        [l.trailingAnchor constraintEqualToAnchor:wrap.trailingAnchor constant:-16],
        [l.topAnchor constraintEqualToAnchor:wrap.topAnchor],
        [l.bottomAnchor constraintEqualToAnchor:wrap.bottomAnchor constant:-4],
    ]];
    return wrap;
}
- (UIView *)mdPiece:(NSString *)name {
    __weak typeof(self) ws = self;
    if ([name isEqualToString:@"badgetabs"]) {
        CLDSegments *s = [[CLDSegments alloc] initWithLabels:@[CLDL(@"Мои значки"), CLDL(@"Как получить")] chosen:MAX(0, _badgeTab)];
        s.tabs = YES;
        s.onPick = ^(NSInteger i) { typeof(self) me = ws; if (!me || i == me->_badgeTab) return; me->_badgeTab = i; [me rebuild]; };
        [s.heightAnchor constraintEqualToConstant:CLDHigh(48)].active = YES;
        return s;
    }
    if ([name isEqualToString:@"nobadges"]) {
        NSString *me = [CLDRegistry.shared currentUID];
        return me && [CLDRegistry.shared badgeDefsForUID:me].count ? nil : [self mdNote:CLDL(@"У тебя пока нет значков. Как их получить")];
    }
    if ([name isEqualToString:@"support"]) {
        UIStackView *two = [[UIStackView alloc] initWithArrangedSubviews:@[CLDM3Button(CLDL(@"Поддержать SkyTok"), YES, ^{ [ws openSection:CLDL(@"Пожертвования") from:nil]; })]];
        two.axis = UILayoutConstraintAxisVertical;
        two.spacing = 8;
        if (CLDSkyIDSupported() && CLDSkyIDLinked()) [two addArrangedSubview:CLDM3Button(CLDL(@"Мои донаты"), NO, ^{ CLDSkyIDShowDonations(ws); })];
        return two;
    }
    if ([name isEqualToString:@"ages"]) return [self mdAges];
    if ([name isEqualToString:@"falltabs"]) {
        NSInteger kind = [self mdFallKind];
        CLDSegments *s = [[CLDSegments alloc] initWithLabels:[[self mdFallNames] subarrayWithRange:NSMakeRange(0, 4)] chosen:kind < 4 ? kind : -1];
        s.tabs = YES;
        s.onPick = ^(NSInteger i) { [CLDSettings.shared setInteger:i forKey:@"particles.kind"]; };   // the picture above follows the setting
        [s.heightAnchor constraintEqualToConstant:CLDHigh(48)].active = YES;
        return s;
    }
    if ([name isEqualToString:@"stickers"]) {
        UIView *CLDStickerCardMake(void (^changed)(void));   // CLDStickerPicker.m
        UIView *card = CLDStickerCardMake(^{ [ws rebuild]; });
        if (card) CLDStandBack(card, @"feature.streak");
        return card;
    }
    if ([name isEqualToString:@"filenote"]) return [self mdNote:CLDL(@"Сохрани файл, чтобы перенести настройки на другое устройство.")];
    if ([name isEqualToString:@"giving"]) return _mdGiving.length ? [self mdNote:_mdGiving] : nil;   // what a gift brings
    if ([name isEqualToString:@"icons"]) return [self mdIcons];
    return nil;
}
// How old a video may be: the eight ages in two lines of connected buttons, what the choice means.
- (UIView *)mdAges {
    NSArray<NSNumber *> *hours = @[@0, @6, @12, @24, @48, @72, @120, @168];
    NSArray<NSString *> *names = @[CLDL(@"Выкл"), CLDL(@"6 часов"), CLDL(@"12 часов"), CLDL(@"Сутки"), CLDL(@"2 дня"), CLDL(@"3 дня"), CLDL(@"5 дней"), CLDL(@"Неделя")];
    NSArray<NSString *> *said = @[@"", CLDL(@"6 часов"), CLDL(@"12 часов"), CLDL(@"сутки"), CLDL(@"2 дня"), CLDL(@"3 дня"), CLDL(@"5 дней"), CLDL(@"7 дней")];
    NSUInteger at = [hours indexOfObject:@([CLDSettings.shared integerForKey:@"feed.maxAgeHours"])];
    NSInteger now = at == NSNotFound ? 0 : (NSInteger)at;
    UIView *said_ = [self mdNote:nil];
    UILabel *note = [said_ viewWithTag:kNoteTag];
    void (^tell)(NSInteger) = ^(NSInteger i) {
        note.text = i ? [NSString stringWithFormat:CLDL(@"В ленте останутся видео за последние %@. Свои видео, эфиры и реклама не скрываются."), said[(NSUInteger)i]]
                      : CLDL(@"В ленте остаются видео любого возраста.");
    };
    tell(now);
    CLDSegments *top = [[CLDSegments alloc] initWithLabels:[names subarrayWithRange:NSMakeRange(0, 4)] chosen:now < 4 ? now : -1];
    CLDSegments *foot = [[CLDSegments alloc] initWithLabels:[names subarrayWithRange:NSMakeRange(4, 4)] chosen:now < 4 ? -1 : now - 4];
    __weak CLDSegments *wtop = top, *wfoot = foot;
    void (^pick)(NSInteger) = ^(NSInteger i) {
        [CLDSettings.shared setInteger:hours[(NSUInteger)i].integerValue forKey:@"feed.maxAgeHours"];
        tell(i);
    };
    top.onPick = ^(NSInteger i) { wfoot.chosen = -1; pick(i); };
    foot.onPick = ^(NSInteger i) { wtop.chosen = -1; pick(i + 4); };
    top.tabs = foot.tabs = YES;
    foot.foot = YES;
    for (CLDSegments *s in @[top, foot]) [s.heightAnchor constraintEqualToConstant:CLDHigh(48)].active = YES;
    UIStackView *all = [[UIStackView alloc] initWithArrangedSubviews:@[top, foot, said_]];
    all.axis = UILayoutConstraintAxisVertical;
    all.spacing = 12;
    [all setCustomSpacing:2 afterView:top];
    return all;
}
// The icons, three in a line, as one shape.
- (UIView *)mdIcons {
    if (!CLDIconsHere()) return [self mdNote:CLDL(@"Здесь иконку приложения сменить нельзя.")];
    CLDTheme *t = CLDTheme.shared;
    __weak typeof(self) ws = self;
    NSArray<NSString *> *ids = [self appIconIDs], *names = [self appIconNames];
    NSString *now = [self currentIconID];
    NSMutableArray *tiles = [NSMutableArray array];
    for (NSUInteger i = 0; i < ids.count; i++) {
        BOOL on = [ids[i] isEqualToString:now ?: @""];
        CLDM3Tile *tile = [[CLDM3Tile alloc] initWithFill:[t role:on ? CLDRolePrimaryContainer : CLDRoleContainer] corners:(const CGFloat[4]){ 5, 5, 5, 5 }];
        tile.side = 6;
        tile.foot = 11;
        tile.align = NSTextAlignmentCenter;
        [tile say:names[i] size:13 wght:500 ink:[t role:on ? CLDRoleOnContainer : CLDRoleOnSurface] lines:1];
        UIImageView *pic = [[UIImageView alloc] initWithImage:ids[i].length ? CLDResImage([@"cld_icon_" stringByAppendingString:ids[i]]) : CLDResImage(@"cld_logo")];
        pic.contentMode = UIViewContentModeScaleAspectFill;
        pic.layer.cornerRadius = 14;
        pic.layer.cornerCurve = kCACornerCurveContinuous;
        pic.clipsToBounds = YES;
        [tile mark:pic turn:0 where:^CGRect(CGSize s) { return CGRectMake((s.width - 58) / 2, 10, 58, 58); }];
        if (on) {
            UIView *disc = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 24, 24)];
            disc.backgroundColor = [t role:CLDRolePrimary];
            disc.layer.cornerRadius = 12;
            UIImageView *check = [[UIImageView alloc] initWithImage:[UIImage cld_glyph:@"checkmark" box:18]];
            check.tintColor = [t role:CLDRoleOnPrimary];
            check.frame = CGRectMake(3, 3, 18, 18);
            [disc addSubview:check];
            [tile mark:disc turn:0 where:^CGRect(CGSize s) { return CGRectMake((s.width + 58) / 2 - 11, 49, 24, 24); }];
        }
        tile.accessibilityTraits = UIAccessibilityTraitButton | (on ? UIAccessibilityTraitSelected : 0);
        tile.onTap = ^{ [ws takeIcon:(NSInteger)i]; };
        [tiles addObject:tile];
    }
    return [self mdJoin:tiles inLine:3 height:105];
}
- (void)takeIcon:(NSInteger)i {
    NSString *ident = [self appIconIDs][(NSUInteger)i];
    if ([ident isEqualToString:[self currentIconID] ?: @""]) return;
    CLDHapticSelect();
    __weak typeof(self) ws = self;
    [UIApplication.sharedApplication setAlternateIconName:ident.length ? ident : nil completionHandler:^(NSError *e) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (e) { CLDLog(@"app icon: %@", e); return; }
            [CLDSettings.shared setObject:ident forKey:@"app.icon"];
            [ws rebuild];
            NSString *credit = [ws appIconCredit:ident];
            if (credit) [CLDInfoCard showWithIcon:CLDResImage([@"cld_icon_" stringByAppendingString:ident]) tint:nil
                                            title:[ws appIconNames][(NSUInteger)i] body:credit details:@[]];
        });
    }];
}
// The menu's font as its row names it.
- (NSString *)fontName {
    NSInteger fam = [CLDSettings.shared integerForKey:@"font.family"];
    NSString *own = [self customFontName].stringByDeletingPathExtension;
    if (fam == 4 && own.length) return own;
    NSArray<NSString *> *names = [self fontFamilyNames];
    return fam >= 0 && fam < (NSInteger)names.count ? names[(NSUInteger)fam] : names.firstObject;
}
// The rows of this page (and of its functions) by name: the page's own come before a function's.
- (void)mdNoteRows:(NSArray<CLDRowView *> *)rows of:(NSString *)title {
    BOOL mine = [title isEqualToString:self.page];
    if (!mine && ![title hasPrefix:@"fn:"]) return;
    if (!_mdRows) { _mdRows = [NSMutableDictionary dictionary]; _mdOwn = [NSMutableSet set]; }
    for (CLDRowView *r in rows) {
        if (![r isKindOfClass:CLDRowView.class] || r.tag == kGroupTag || !r.titleText.length) continue;
        NSString *t = r.titleText;
        if (_mdRows[t] && (!mine || [_mdOwn containsObject:t])) continue;
        _mdRows[t] = r;
        if (mine) [_mdOwn addObject:t];
    }
}
// What a page is about, said once over its list (nil: its name says it all).
- (NSString *)mdCaption {
    if ([self.page hasPrefix:@"fn:"]) {
        NSString *fn = [self.page substringFromIndex:3];
        NSDictionary<NSString *, NSString *> *of = @{
            CLDL(@"Конаты"): CLDL(@"Бегают по экрану и прячутся при вводе"), CLDL(@"Скримеры"): CLDL(@"Картинка и звук поверх видео"),
            CLDL(@"Призрак"): CLDL(@"Что о тебе не узнают другие"), CLDL(@"Загрузки"): CLDL(@"Без водяного знака, в выбранном качестве"),
            CLDL(@"Антивыгорание"): CLDL(@"Бережёт OLED-экран от следов кнопок"),
        };
        return of[fn];
    }
    static NSDictionary<NSString *, NSString *> *said;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ said = @{
        @"Оформление/TikTok в стиле Material 3": @"Загрузка, аватарки, панели и обложки",
        @"Оформление/Тема": @"AMOLED, готовые темы и цвета интерфейса",
        @"Оформление/Шрифт": @"Один шрифт для всего TikTok",
        @"Оформление/Анимации интерфейса": @"Как отзываются кнопки и лайк",
        @"Профиль/Рамка аватара": @"Как тебя видят в SkyTok",
        @"Мои бейджи": @"Какие значки носишь и в каком порядке",
        @"Мои бейджи/Градиент ника": @"Цвета ника, которые видят все в SkyTok",
        @"Лента и видео/Лента": @"Что попадает в ленту и что видно на экране",
        @"Лента и видео/Видео": @"Размер, яркость и частота кадров",
        @"Лента и видео/Регион": @"Страна, по которой подбирается лента",
        @"Приватность/Защита входа": @"TikTok открывается по паролю",
        @"Чаты/Уведомления": @"Что показывать в «Активности»",
        @"Огонёк": @"Сообщение уходит само, серия не сгорает",
        @"Смифняфки/Частицы": @"Падают в профиле и чатах",
    }; });
    for (NSString *key in said) {
        NSArray<NSString *> *at = [key componentsSeparatedByString:@"/"];
        if (![CLDL(at[0]) isEqualToString:self.page]) continue;
        if (at.count > 1 ? [CLDL(at[1]) isEqualToString:self.subpage ?: @""] : !self.subpage) return CLDL(said[key]);
    }
    return nil;
}

- (NSArray<CLDRowView *> *)withoutGroups:(NSArray<CLDRowView *> *)rows {
    return [rows filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(CLDRowView *r, __unused id b) { return r.tag != kGroupTag; }]];
}

// The page's own header (owner's reference, photo 13): «3 / 7» in a pill, the big title.
// 2.1.24: Material 3 pages open as the reference's do — a round back button, the page's name large on the left, what is
// inside it under the name.
// 24.12 (the reference): a bar 64 high, a round button of 40 on the card's colour, 8 from the edge and in the bar's middle
- (UIButton *)mdRound:(NSString *)symbol label:(NSString *)label leading:(BOOL)leading action:(SEL)action {
    CLDM3Round *b = [CLDM3Round glyph:symbol label:label tap:nil];   // corners to 12 while it is held
    b.tag = (NSInteger)CLDDesignMaterial + 1;
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    b.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:b];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [b.widthAnchor constraintEqualToConstant:40], [b.heightAnchor constraintEqualToConstant:40],
        [b.topAnchor constraintEqualToAnchor:safe.topAnchor constant:12],
        leading ? [b.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:8]
                : [b.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-8],
    ]];
    return b;
}
// Each design has its own size and place: a button left from another one is made again.
- (void)dropFloatsOfOtherDesign {
    NSInteger mine = (NSInteger)CLDTheme.shared.design + 1;
    if (self.floatBack && self.floatBack.tag != mine) { [self.floatBack removeFromSuperview]; self.floatBack = nil; }
    if (self.floatSearch && self.floatSearch.tag != mine) { [self.floatSearch removeFromSuperview]; self.floatSearch = nil; }
}
- (void)mdPinButtons {
    [self dropFloatsOfOtherDesign];
    BOOL finds = [self.page hasPrefix:CLDL(@"Админ-панель")];   // the settings' own search is at home; the admin's looks for a person
    if (!self.floatBack) self.floatBack = [self mdRound:@"arrow.left" label:CLDL(@"Назад") leading:YES action:@selector(donePage)];
    if (finds && !self.floatSearch) self.floatSearch = [self mdRound:@"magnifyingglass" label:CLDL(@"Найти человека") leading:NO action:@selector(searchFromPage)];
    if (self.floatBack) [self.view bringSubviewToFront:self.floatBack];
    if (self.floatSearch) [self.view bringSubviewToFront:self.floatSearch];
}
// The page's name stands in the bar beside the button and stays there while the list goes under it.
- (void)mdBarTitle:(NSString *)name {
    if (!_barTitle) {
        _barTitle = [UILabel new];
        _barTitle.textAlignment = NSTextAlignmentNatural;
        _barTitle.adjustsFontSizeToFitWidth = YES;
        _barTitle.minimumScaleFactor = 0.6;
        _barTitle.translatesAutoresizingMaskIntoConstraints = NO;
        [self.view addSubview:_barTitle];
        UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
        [NSLayoutConstraint activateConstraints:@[
            [_barTitle.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:56],
            [_barTitle.trailingAnchor constraintLessThanOrEqualToAnchor:safe.trailingAnchor constant:[self.page hasPrefix:CLDL(@"Админ-панель")] ? -56 : -16],
            [_barTitle.centerYAnchor constraintEqualToAnchor:safe.topAnchor constant:32],
        ]];
    }
    _barTitle.text = name;
    _barTitle.font = [CLDTheme.shared menuFontOfSize:22 weight:UIFontWeightRegular];
    _barTitle.accessibilityTraits = UIAccessibilityTraitHeader;
    _barTitle.textColor = [CLDTheme.shared role:CLDRoleOnSurface];
}
- (void)mdBarTitleNow {
    if (!_barTitle) return;
    _barTitle.hidden = !CLDMd() || !self.page;
    if (_barTitle.hidden) return;
    if (_topScrim.superview == self.view && [self.view.subviews indexOfObject:_barTitle] < [self.view.subviews indexOfObject:_topScrim])
        [self.view insertSubview:_barTitle aboveSubview:_topScrim];
}
// The bar's room over the list (it begins 26 under the safe area, the bar ends at 64) and, where there is one, the lead.
- (UIView *)mdPageHeader {
    CLDTheme *t = CLDTheme.shared;
    self.navigationItem.hidesBackButton = YES;
    [self mdPinButtons];
    BOOL fn = [self.page hasPrefix:@"fn:"];
    [self mdBarTitle:self.subpage ?: [self mdSaid:fn ? [self.page substringFromIndex:3] : [self tileNameFor:self.page]]];
    NSString *what = [self mdCaption];
    UIView *head = [UIView new];
    if (!what.length) { [head.heightAnchor constraintEqualToConstant:38].active = YES; return head; }
    UILabel *lead = [UILabel new];
    lead.text = what;
    lead.font = [t menuFontOfSize:14 weight:UIFontWeightRegular];
    lead.textColor = t.textMuted;
    lead.numberOfLines = 0;
    lead.translatesAutoresizingMaskIntoConstraints = NO;
    [head addSubview:lead];
    [NSLayoutConstraint activateConstraints:@[
        [lead.topAnchor constraintEqualToAnchor:head.topAnchor constant:38],
        [lead.leadingAnchor constraintEqualToAnchor:head.leadingAnchor constant:8],
        [lead.trailingAnchor constraintEqualToAnchor:head.trailingAnchor constant:-8],
        [lead.bottomAnchor constraintEqualToAnchor:head.bottomAnchor constant:-2],
    ]];
    return head;
}
- (void)pinBackLike:(UIButton *)model {
    [self dropFloatsOfOtherDesign];
    if (!self.floatBack) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        [b addTarget:self action:@selector(donePage) forControlEvents:UIControlEventTouchUpInside];
        b.accessibilityLabel = CLDL(@"Назад");
        // 21.12 (the reference pages): a 40 pt round back button level with the page's name
        BOOL nt = CLDTheme.shared.design == CLDDesignNothing;
        CGFloat side = CLDDesignerLook() ? 40 : nt ? 52 : 48;
        b.layer.cornerRadius = side / 2;   // 15.12: the designer's round buttons
        b.layer.shadowColor = UIColor.blackColor.CGColor;
        b.layer.shadowOpacity = 0.18;
        b.layer.shadowRadius = 6;
        b.layer.shadowOffset = CGSizeMake(0, 2);
        b.translatesAutoresizingMaskIntoConstraints = NO;
        [self.view addSubview:b];
        [NSLayoutConstraint activateConstraints:@[
            [b.widthAnchor constraintEqualToConstant:side], [b.heightAnchor constraintEqualToConstant:side],
            [b.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor constant:16],
            [b.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:CLDDesignerLook() || nt ? 26 : 6],
        ]];
        b.tag = (NSInteger)CLDTheme.shared.design + 1;
        self.floatBack = b;
    }
    [self.floatBack setImage:[model imageForState:UIControlStateNormal] forState:UIControlStateNormal];
    self.floatBack.tintColor = model.tintColor;
    self.floatBack.backgroundColor = model.backgroundColor;
    self.floatBack.hidden = NO;
    [self.view bringSubviewToFront:self.floatBack];
}

// 15.12 (the designer's menu): round «back» and «search» over the page, its name big in the middle, what is inside under it.
- (UIButton *)roundButton:(NSString *)symbol label:(NSString *)label action:(SEL)action {
    CLDTheme *t = CLDTheme.shared;
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setImage:[UIImage cld_symbol:symbol size:19 weight:UIImageSymbolWeightSemibold] forState:UIControlStateNormal];
    b.tintColor = t.textPrimary;
    b.backgroundColor = t.surface;
    b.accessibilityLabel = label;
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return b;
}
- (void)pinSearchButton {
    [self dropFloatsOfOtherDesign];
    if (!self.floatSearch) {
        UIButton *b = [self roundButton:@"magnifyingglass" label:CLDL(@"Поиск") action:@selector(searchFromPage)];
        b.layer.cornerRadius = CLDDesignerLook() ? 20 : 24;   // 21.12: 40 pt, level with the page's name
        b.translatesAutoresizingMaskIntoConstraints = NO;
        [self.view addSubview:b];
        [NSLayoutConstraint activateConstraints:@[
            [b.widthAnchor constraintEqualToConstant:CLDDesignerLook() ? 40 : 48], [b.heightAnchor constraintEqualToConstant:CLDDesignerLook() ? 40 : 48],
            [b.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor constant:-16],
            [b.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:CLDDesignerLook() ? 26 : 6],
        ]];
        b.tag = (NSInteger)CLDTheme.shared.design + 1;
        self.floatSearch = b;
    }
    self.floatSearch.backgroundColor = CLDTheme.shared.surface;
    self.floatSearch.tintColor = CLDTheme.shared.textPrimary;
    self.floatSearch.hidden = NO;
    [self.view bringSubviewToFront:self.floatSearch];
}
// 23.12: the account may have been changed while the admin's page was open: what it can do is asked again before every action.
- (BOOL)adminStillMine {
    if ([CLDRegistry.shared isOwnerCurrent]) return YES;
    CLDLog(@"admin page: the account is not the owner's any more");
    [self.navigationController popToRootViewControllerAnimated:YES];
    return NO;
}
// The search lives on the home screen: from a page it goes home and opens there.
- (void)searchFromPage {
    CLDHapticSelect();
    if (CLDMd() && [self.page hasPrefix:CLDL(@"Админ-панель")]) {   // 23.12 (frame 31): here the magnifier looks for a person
        __weak typeof(self) ws = self;
        if ([self adminStillMine]) CLDAdminFind(self, ^{ [ws rebuild]; });
        return;
    }
    UINavigationController *nav = self.navigationController;
    CLDSettingsViewController *home = nil;
    for (UIViewController *vc in nav.viewControllers)
        if ([vc isKindOfClass:CLDSettingsViewController.class] && !((CLDSettingsViewController *)vc).page) { home = (CLDSettingsViewController *)vc; break; }
    if (!home || home == self) { [self openSearch]; return; }
    [nav popToViewController:home animated:YES];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [home openSearch]; });
}
// 19.12 (owner's photos of the reference's menu: the header's magnifier turns into ×, and a pill «Поиск по настройкам» with
// a tonal «Поиск» button opens under the three tiles). On the Material home the field lives in the list: one bar, moved
// between rebuilds and never taken out of the window, so the keyboard stays up while the results change under it.
- (BOOL)searchInList { return !self.page && [self designerLayout]; }
- (UIView *)searchBarView {
    CLDTheme *t = CLDTheme.shared;
    if (_searchBar && _searchBar.tag == (NSInteger)t.design + 1) return _searchBar;
    [_searchBar removeFromSuperview];   // made for another design: made again (the field moves into the new one)
    _searchBar = nil;
    _searchGo = nil;
    if (t.design == CLDDesignNothing) { UIView *nb = [self ntSearchBar]; nb.tag = (NSInteger)t.design + 1; return nb; }
    UIView *bar = [UIView new];
    bar.backgroundColor = t.surface2;
    bar.layer.cornerRadius = 28;
    bar.layer.cornerCurve = kCACornerCurveContinuous;
    [bar.heightAnchor constraintEqualToConstant:56].active = YES;
    UIButtonConfiguration *c = [UIButtonConfiguration filledButtonConfiguration];
    c.baseBackgroundColor = t.accentPillBg;
    c.baseForegroundColor = t.accentPillFg;
    c.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    c.contentInsets = NSDirectionalEdgeInsetsMake(0, 16, 0, 16);   // 21.12 (the reference: 40 high, 20 round, 16 at the sides, 14 medium)
    c.attributedTitle = [[NSAttributedString alloc] initWithString:CLDL(@"Поиск")
                                                        attributes:@{NSFontAttributeName: [t menuFontOfSize:14 weight:UIFontWeightMedium]}];
    UIButton *go = [UIButton buttonWithConfiguration:c primaryAction:nil];
    [go addTarget:self action:@selector(searchGoTapped) forControlEvents:UIControlEventTouchUpInside];
    _searchGo = go;
    go.translatesAutoresizingMaskIntoConstraints = NO;
    UISearchTextField *f = self.search;
    f.clearButtonMode = UITextFieldViewModeNever;   // 21.12: «Очистить» is the bar's own button
    [f removeFromSuperview];   // its constraints to the screen go with it
    f.hidden = NO;
    _searchGlass.hidden = YES;
    f.borderStyle = UITextBorderStyleNone;
    f.backgroundColor = UIColor.clearColor;
    f.leftViewMode = UITextFieldViewModeAlways;
    f.textAlignment = NSTextAlignmentNatural;
    f.font = [t menuFontOfSize:16 weight:UIFontWeightRegular];   // 21.12 (the reference searchField: 16)
    f.textColor = t.textPrimary;
    f.tintColor = t.menuAccent;
    f.leftView.tintColor = t.textMuted;
    f.attributedPlaceholder = [[NSAttributedString alloc] initWithString:CLDL(@"Поиск по настройкам")
                                                              attributes:@{NSForegroundColorAttributeName: t.textMuted}];
    f.translatesAutoresizingMaskIntoConstraints = NO;
    [bar addSubview:f];
    [bar addSubview:go];
    [NSLayoutConstraint activateConstraints:@[
        [f.leadingAnchor constraintEqualToAnchor:bar.leadingAnchor constant:16],
        [f.centerYAnchor constraintEqualToAnchor:bar.centerYAnchor],
        [f.heightAnchor constraintEqualToConstant:44],
        [go.leadingAnchor constraintEqualToAnchor:f.trailingAnchor constant:6],
        [go.trailingAnchor constraintEqualToAnchor:bar.trailingAnchor constant:-8],
        [go.centerYAnchor constraintEqualToAnchor:bar.centerYAnchor],
        [go.heightAnchor constraintEqualToConstant:40],
    ]];
    [go setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    bar.tag = (NSInteger)t.design + 1;
    _searchBar = bar;
    return bar;
}
// 22.12 (~/Загрузки … поисковик.png): Nothing's search — a black capsule in a white rim, a dark well with «П О И С К» in
// spaced capitals, a white round button with the black magnifier at the right
- (UIView *)ntSearchBar {
    CLDTheme *t = CLDTheme.shared;
    UIView *bar = [UIView new];
    bar.backgroundColor = t.bg;
    bar.layer.cornerRadius = 32;
    bar.layer.cornerCurve = kCACornerCurveContinuous;
    bar.layer.borderWidth = 1.6;
    bar.layer.borderColor = t.textPrimary.CGColor;
    [bar.heightAnchor constraintEqualToConstant:64].active = YES;
    UIView *well = [UIView new];
    well.backgroundColor = t.surface2;
    well.layer.cornerRadius = 22;
    well.layer.cornerCurve = kCACornerCurveContinuous;
    well.translatesAutoresizingMaskIntoConstraints = NO;
    UIButtonConfiguration *c = [UIButtonConfiguration filledButtonConfiguration];
    c.baseBackgroundColor = t.textPrimary;
    c.baseForegroundColor = t.bg;
    c.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    c.contentInsets = NSDirectionalEdgeInsetsZero;
    UIButton *go = [UIButton buttonWithConfiguration:c primaryAction:nil];
    [go addTarget:self action:@selector(searchGoTapped) forControlEvents:UIControlEventTouchUpInside];
    go.translatesAutoresizingMaskIntoConstraints = NO;
    _searchGo = go;
    UISearchTextField *f = self.search;
    f.clearButtonMode = UITextFieldViewModeNever;
    [f removeFromSuperview];
    f.hidden = NO;
    _searchGlass.hidden = YES;
    f.borderStyle = UITextBorderStyleNone;
    f.backgroundColor = UIColor.clearColor;
    f.leftViewMode = UITextFieldViewModeNever;
    f.font = [UIFont monospacedSystemFontOfSize:16 weight:UIFontWeightMedium];
    f.textColor = t.textPrimary;
    f.tintColor = t.textPrimary;
    f.textAlignment = NSTextAlignmentCenter;
    f.attributedPlaceholder = [[NSAttributedString alloc] initWithString:[CLDL(@"Поиск") uppercaseString] attributes:@{
        NSForegroundColorAttributeName: [t.textPrimary colorWithAlphaComponent:0.32],
        NSFontAttributeName: [UIFont monospacedSystemFontOfSize:17 weight:UIFontWeightRegular],
        NSKernAttributeName: @9}];
    f.translatesAutoresizingMaskIntoConstraints = NO;
    [bar addSubview:well];
    [well addSubview:f];
    [bar addSubview:go];
    [NSLayoutConstraint activateConstraints:@[
        [well.leadingAnchor constraintEqualToAnchor:bar.leadingAnchor constant:10],
        [well.centerYAnchor constraintEqualToAnchor:bar.centerYAnchor],
        [well.heightAnchor constraintEqualToConstant:44],
        [go.leadingAnchor constraintEqualToAnchor:well.trailingAnchor constant:8],
        [go.trailingAnchor constraintEqualToAnchor:bar.trailingAnchor constant:-7],
        [go.centerYAnchor constraintEqualToAnchor:bar.centerYAnchor],
        [go.heightAnchor constraintEqualToConstant:50],
        [go.widthAnchor constraintEqualToConstant:50],
        [f.leadingAnchor constraintEqualToAnchor:well.leadingAnchor constant:14],
        [f.trailingAnchor constraintEqualToAnchor:well.trailingAnchor constant:-14],
        [f.topAnchor constraintEqualToAnchor:well.topAnchor],
        [f.bottomAnchor constraintEqualToAnchor:well.bottomAnchor],
    ]];
    _searchBar = bar;
    [self paintSearchGo];
    return bar;
}
// Called by -rebuild once the home's tiles are in: the bar under them (or first, over the results).
- (void)placeSearchBarAfter:(UIView *)links {
    if (!_searchOpen || ![self searchInList]) { if (_searchBar.superview == self.stack) [_searchBar removeFromSuperview]; return; }
    UIView *bar = [self searchBarView];
    if (bar.superview == self.stack) [self.stack removeArrangedSubview:bar];   // still in the window: the keyboard stays
    if (bar.superview == self.scroll) [bar removeFromSuperview];
    NSUInteger at = links && [self.stack.arrangedSubviews containsObject:links] ? [self.stack.arrangedSubviews indexOfObject:links] + 1 : 0;
    [self.stack insertArrangedSubview:bar atIndex:at];
    [self.stack setCustomSpacing:links ? 8 : 12 afterView:bar];
}
- (void)toggleListSearch {
    _searchOpen = !_searchOpen;
    if (CLDMd()) { [self toggleHeroSearch]; return; }
    if (!_searchOpen) {
        [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(searchSettled) object:nil];
        self.search.text = @"";
        _searchAsked = nil;
        [self.search resignFirstResponder];
        _wasSearching = NO;
    }
    [self rebuild];
    [self paintSearchGo];
    [self.view setNeedsLayout];
    if (_searchOpen) {
        [self.search becomeFirstResponder];
        [self.view layoutIfNeeded];
        if (_searchBar.window) [self.scroll scrollRectToVisible:[_searchBar convertRect:CGRectInset(_searchBar.bounds, 0, -24) toView:self.scroll] animated:YES];
    }
}

- (void)toggleHeroSearch {
    CLDHapticSelect();
    BOOL fades = _animateRebuilds;
    _animateRebuilds = NO;
    if (_searchOpen) _searchFrom = self.scroll.contentOffset;
    else {
        [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(searchSettled) object:nil];
        [self.search resignFirstResponder];
        self.search.text = @"";
        _searchAsked = nil;
        _wasSearching = NO;
    }
    [self rebuild];
    _animateRebuilds = fades;
    [self.view layoutIfNeeded];
    CGFloat top = -self.scroll.adjustedContentInset.top;
    CGFloat last = MAX(top, self.scroll.contentSize.height + self.scroll.adjustedContentInset.bottom - self.scroll.bounds.size.height);
    [self.scroll setContentOffset:_searchOpen ? CGPointMake(0, top) : CGPointMake(0, MIN(last, MAX(top, _searchFrom.y))) animated:NO];
    [self paintSearchGo];
    [self openUnderLane];
    if (_searchOpen) [self.search becomeFirstResponder];
}
// The field opens between the lane and the switches: what is under it goes from where it stood on the default spatial spring,
// the field fades in on an effect one. A second tap in the middle turns both round where they are.
- (void)openUnderLane {
    NSArray<UIView *> *all = self.stack.arrangedSubviews;
    NSUInteger at = _heroView ? [all indexOfObject:_heroView] : NSNotFound;
    if (at == NSNotFound || CLDMenuCalm() || !self.view.window) return;
    UIView *bar = _searchOpen ? _searchBar : nil;
    CGFloat way = 56 + 8;
    NSMutableArray<UIView *> *under = [NSMutableArray array];
    for (NSUInteger i = at + 1; i < all.count; i++) if (all[i] != bar) [under addObject:all[i]];
    for (UIView *v in under) v.transform = CGAffineTransformMakeTranslation(0, _searchOpen ? -way : way);
    bar.alpha = 0;
    CLDSpringRun(CLDSpringDefault, ^{ for (UIView *v in under) v.transform = CGAffineTransformIdentity; }, nil);
    if (bar) CLDSpringRun(CLDSpringEffect, ^{ bar.alpha = 1; }, nil);
}
- (void)openSearch {
    if ([self mdHero] && _searchOpen) { [self.search becomeFirstResponder]; return; }
    if ([self searchInList]) { [self toggleListSearch]; return; }
    if (self.page) return;
    self.search.hidden = NO;
    _searchGlass.hidden = NO;
    [self.scroll setContentOffset:CGPointMake(0, -self.scroll.contentInset.top) animated:YES];
    [self.search becomeFirstResponder];
}
- (UIView *)m3PageHeader {
    if (CLDMd()) return [self mdPageHeader];
    CLDTheme *t = CLDTheme.shared;
    self.navigationItem.hidesBackButton = YES;
    if ((YES)) {
        // 21.12 (the reference 2.5.2 pages, spec «вложенные страницы»): the round 40 pt back button (floating, so it stays on
        // screen) and the page's name 22 beside it, what is inside under them in 14, muted
        UIButton *back = [self roundButton:@"arrow.left" label:CLDL(@"Назад") action:@selector(donePage)];
        [self pinBackLike:back];
        [self pinSearchButton];
        UIStackView *col = [UIStackView new];
        col.axis = UILayoutConstraintAxisVertical;
        col.spacing = 10;
        UIView *room = [UIView new];   // the floating back button stands here
        [room.widthAnchor constraintEqualToConstant:40].active = YES;
        [room.heightAnchor constraintEqualToConstant:40].active = YES;
        UILabel *title = [UILabel new];
        title.text = self.subpage ?: ([self.page hasPrefix:@"fn:"] ? [self.page substringFromIndex:3] : [self tileNameFor:self.page]);
        title.font = [t menuFontOfSize:22 weight:UIFontWeightRegular];
        title.textColor = t.textPrimary;
        title.numberOfLines = 2;
        title.adjustsFontSizeToFitWidth = YES;
        title.minimumScaleFactor = 0.7;
        title.accessibilityTraits = UIAccessibilityTraitHeader;
        UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[room, title]];
        row.alignment = UIStackViewAlignmentCenter;
        row.spacing = 12;
        UIView *searchRoom = [UIView new];   // the floating search on the right
        [searchRoom.widthAnchor constraintEqualToConstant:48].active = YES;
        [row addArrangedSubview:searchRoom];
        [col addArrangedSubview:row];
        NSString *what = self.subpage ? [self tileNameFor:self.page] : [self tileStyleFor:self.page].lastObject;
        if (what.length && ![self.page hasPrefix:@"fn:"]) {
            UILabel *sub = [UILabel new];
            sub.text = [[what substringToIndex:1].uppercaseString stringByAppendingString:[what substringFromIndex:1]];
            sub.font = [t menuFontOfSize:14 weight:UIFontWeightRegular];
            sub.textColor = t.textMuted;
            sub.numberOfLines = 0;
            UIView *pad = [UIView new];
            sub.translatesAutoresizingMaskIntoConstraints = NO;
            [pad addSubview:sub];
            [NSLayoutConstraint activateConstraints:@[
                [sub.leadingAnchor constraintEqualToAnchor:pad.leadingAnchor constant:8],
                [sub.trailingAnchor constraintEqualToAnchor:pad.trailingAnchor constant:-8],
                [sub.topAnchor constraintEqualToAnchor:pad.topAnchor],
                [sub.bottomAnchor constraintEqualToAnchor:pad.bottomAnchor],
            ]];
            [col addArrangedSubview:pad];
        }
        return col;
    }
    UIStackView *col = [UIStackView new];
    col.axis = UILayoutConstraintAxisVertical;
    col.spacing = 12;
    UIStackView *row = [UIStackView new];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.alignment = UIStackViewAlignmentCenter;
    row.spacing = 12;
    UIButton *back = [UIButton buttonWithType:UIButtonTypeSystem];
    [back setImage:[UIImage cld_symbol:@"arrow.left" size:18 weight:UIImageSymbolWeightMedium] forState:UIControlStateNormal];
    back.tintColor = t.textPrimary;
    back.backgroundColor = t.surface;
    back.layer.cornerRadius = 20;
    back.accessibilityLabel = CLDL(@"Назад");
    [back.widthAnchor constraintEqualToConstant:40].active = YES;
    [back.heightAnchor constraintEqualToConstant:40].active = YES;
    [back addTarget:self action:@selector(donePage) forControlEvents:UIControlEventTouchUpInside];
    // 2.1.31 (owner: «если пролистать вниз, стрелочка назад пропадает, а надо, чтобы она всегда была на экране»): the
    // arrow is pinned over the list (floatBack); the header keeps its room so the title stays where it was.
    [self pinBackLike:back];
    back.alpha = 0;
    back.userInteractionEnabled = NO;
    UILabel *title = [UILabel new];
    title.text = self.subpage ?: ([self.page hasPrefix:@"fn:"] ? [self.page substringFromIndex:3] : [self tileNameFor:self.page]);
    title.font = [t menuTitleOfSize:24 weight:UIFontWeightRegular];
    title.textColor = t.textPrimary;
    title.numberOfLines = 2;
    title.adjustsFontSizeToFitWidth = YES;
    title.minimumScaleFactor = 0.7;
    title.accessibilityTraits = UIAccessibilityTraitHeader;
    [row addArrangedSubview:back];
    [row addArrangedSubview:title];
    [col addArrangedSubview:row];
    NSString *what = self.subpage ? [self tileNameFor:self.page] : [self tileStyleFor:self.page].lastObject;
    if (what.length && ![self.page hasPrefix:@"fn:"]) {
        UILabel *sub = [UILabel new];
        sub.text = [what substringToIndex:1].uppercaseString.length ? [[what substringToIndex:1].uppercaseString stringByAppendingString:[what substringFromIndex:1]] : what;
        sub.font = [t menuFontOfSize:14 weight:UIFontWeightRegular];
        sub.textColor = t.textMuted;
        sub.numberOfLines = 0;
        UIView *pad = [UIView new];
        sub.translatesAutoresizingMaskIntoConstraints = NO;
        [pad addSubview:sub];
        [NSLayoutConstraint activateConstraints:@[
            [sub.leadingAnchor constraintEqualToAnchor:pad.leadingAnchor constant:8],
            [sub.trailingAnchor constraintEqualToAnchor:pad.trailingAnchor constant:-8],
            [sub.topAnchor constraintEqualToAnchor:pad.topAnchor],
            [sub.bottomAnchor constraintEqualToAnchor:pad.bottomAnchor],
        ]];
        [col addArrangedSubview:pad];
    }
    return col;
}

- (UIView *)pageHeader {
    CLDTheme *t = CLDTheme.shared;
    if (CLDDesignerLook()) return [self m3PageHeader];
    self.navigationItem.hidesBackButton = NO;
    UIStackView *st = [UIStackView new];
    st.axis = UILayoutConstraintAxisVertical;
    st.alignment = UIStackViewAlignmentCenter;
    st.spacing = 10;
    // 2.1.1 (owner: «убери вверху раздела индикатор «какой по счёту раздел»»).
    if ((NO) && self.pageCount > 0) {
        UILabel *pill = [UILabel new];
        pill.text = [NSString stringWithFormat:@"%ld / %ld", (long)self.pageIndex, (long)self.pageCount];
        pill.font = [t menuFontOfSize:14 weight:UIFontWeightSemibold];
        pill.textColor = t.textPrimary;
        pill.textAlignment = NSTextAlignmentCenter;
        pill.backgroundColor = t.design == CLDDesignNothing ? UIColor.clearColor : [t.menuAccent colorWithAlphaComponent:0.28];
        if (t.design == CLDDesignNothing) { pill.layer.borderWidth = 1; pill.layer.borderColor = t.hairline.CGColor; pill.font = [UIFont monospacedSystemFontOfSize:13 weight:UIFontWeightMedium]; }
        pill.layer.cornerRadius = 15;
        pill.layer.masksToBounds = YES;
        [pill.widthAnchor constraintEqualToConstant:64].active = YES;
        [pill.heightAnchor constraintEqualToConstant:30].active = YES;
        [st addArrangedSubview:pill];
    }
    if (t.design == CLDDesignNothing) {
        // 22.12 (Nothing mockups «приватность», «лента и видео»): a round back button (floating, always on screen), the
        // page's name in the dot-matrix capitals beside it, what is inside under the name
        self.navigationItem.hidesBackButton = YES;
        UIButton *back = [self roundButton:@"arrow.left" label:CLDL(@"Назад") action:@selector(donePage)];
        back.backgroundColor = t.surface2;
        [self pinBackLike:back];
        NSString *name = self.subpage ?: ([self.page hasPrefix:@"fn:"] ? [self.page substringFromIndex:3] : [self tileNameFor:self.page]);
        UIView *head;
        CGFloat maxW = UIScreen.mainScreen.bounds.size.width - 32 - 52 - 14;
        if (CLDDotCovers(name)) {
            UIImage *dots = CLDDotText(name, 21, t.textPrimary, YES);
            UIImageView *iv = [[UIImageView alloc] initWithImage:dots];
            iv.contentMode = UIViewContentModeScaleAspectFit;
            iv.isAccessibilityElement = YES;
            iv.accessibilityLabel = name;
            iv.accessibilityTraits = UIAccessibilityTraitHeader;
            CGFloat w = MIN(dots.size.width, maxW);
            [iv.widthAnchor constraintEqualToConstant:w].active = YES;
            [iv.heightAnchor constraintEqualToConstant:dots.size.height * w / MAX(1, dots.size.width)].active = YES;
            head = iv;
        } else {   // a letter the dot font has not: plain bold words
            UILabel *l = [UILabel new];
            l.text = name;
            l.font = [UIFont monospacedSystemFontOfSize:20 weight:UIFontWeightBold];
            l.textColor = t.textPrimary;
            l.numberOfLines = 2;
            l.adjustsFontSizeToFitWidth = YES;
            l.minimumScaleFactor = 0.7;
            l.accessibilityTraits = UIAccessibilityTraitHeader;
            head = l;
        }
        UIStackView *words = [[UIStackView alloc] initWithArrangedSubviews:@[head]];
        words.axis = UILayoutConstraintAxisVertical;
        words.alignment = UIStackViewAlignmentLeading;
        words.spacing = 4;
        NSString *what = self.subpage ? [self tileNameFor:self.page] : [self tileStyleFor:self.page].lastObject;
        if (what.length && ![self.page hasPrefix:@"fn:"]) {
            UILabel *sub = [UILabel new];
            sub.text = [[what substringToIndex:1].uppercaseString stringByAppendingString:[what substringFromIndex:1]];
            sub.font = [t menuFontOfSize:13 weight:UIFontWeightRegular];
            sub.textColor = t.textMuted;
            sub.numberOfLines = 2;
            [words addArrangedSubview:sub];
        }
        UIView *room = [UIView new];   // the floating back button stands here
        [room.widthAnchor constraintEqualToConstant:52].active = YES;
        [room.heightAnchor constraintEqualToConstant:52].active = YES;
        UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[room, words]];
        row.alignment = UIStackViewAlignmentCenter;
        row.spacing = 14;
        return row;
    }
    if (t.design == CLDDesignNothing) {
        // Nothing UI: the page name in dot-matrix letters.
        NSString *name = [[self tileNameFor:self.page] uppercaseString];
        UIImage *dots = [CLDTheme dotMatrixText:name height:30 color:t.textPrimary];
        if (dots) {
            UIImageView *iv = [[UIImageView alloc] initWithImage:dots];
            iv.contentMode = UIViewContentModeScaleAspectFit;
            iv.isAccessibilityElement = YES;
            iv.accessibilityLabel = [self tileNameFor:self.page];
            iv.accessibilityTraits = UIAccessibilityTraitHeader;
            CGFloat maxW = UIScreen.mainScreen.bounds.size.width - 48, w = MIN(dots.size.width, maxW);
            [iv.widthAnchor constraintEqualToConstant:w].active = YES;
            [iv.heightAnchor constraintEqualToConstant:dots.size.height * w / MAX(1, dots.size.width)].active = YES;
            [st addArrangedSubview:iv];
            return st;
        }
    }
    UILabel *title = [UILabel new];
    title.text = [self tileNameFor:self.page];
    title.font = [t menuTitleOfSize:30 weight:UIFontWeightBold];
    title.textColor = t.textPrimary;
    title.textAlignment = NSTextAlignmentCenter;
    title.numberOfLines = 2;
    title.adjustsFontSizeToFitWidth = YES;
    title.minimumScaleFactor = 0.7;
    [st addArrangedSubview:title];
    return st;
}

- (UIView *)doneButton {
    CLDTheme *t = CLDTheme.shared;
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:CLDL(@"Готово") forState:UIControlStateNormal];
    [b setTitleColor:t.textPrimary forState:UIControlStateNormal];
    b.titleLabel.font = [t menuFontOfSize:17 weight:UIFontWeightSemibold];
    b.backgroundColor = [t.menuAccent colorWithAlphaComponent:0.35];
    b.layer.cornerRadius = 26;
    b.layer.cornerCurve = kCACornerCurveContinuous;
    [b.heightAnchor constraintEqualToConstant:52].active = YES;
    [b addTarget:self action:@selector(donePage) forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (void)donePage {
    CLDHapticSelect();
    if (self.navigationController.viewControllers.count > 1) [self.navigationController popViewControllerAnimated:YES];
    else [self dismissViewControllerAnimated:YES completion:nil];
}

#pragma mark - a function's own page (2.1.6)

// 2.1.6 (owner: «меню мода — разделы — разделы для функций: у каждой функции свой раздел, если у неё есть хоть одна доп.
// настройка, и он подстроен под функцию»). A function with options keeps its switch in the section's list; a tap on the
// row opens the function's own page: its main switch as the page's largest element, then only its options.
static NSMutableDictionary<NSString *, NSString *> *gFnKeys;   // page → the function's switch key
- (CLDRowView *)fn:(CLDRowView *)row key:(NSString *)key options:(NSArray<CLDRowView *> *)opts {
    NSString *page = [@"fn:" stringByAppendingString:row.titleText ?: @""];
    if (!gFnKeys) gFnKeys = [NSMutableDictionary dictionary];
    if (key) gFnKeys[page] = key;
    for (CLDRowView *o in opts) if (key && o.tag != kGroupTag && o.titleText.length && ![o.titleText isEqualToString:CLDL(@"Показать сейчас")]) [o needs:key];
    if (CLDMd() && key && [page isEqualToString:self.page]) {   // 24.12 (the reference): the switch is a row of the page's list, right after its picture
        NSUInteger at = 0;
        while (at < opts.count && !opts[at].titleText.length) at++;
        NSMutableArray<CLDRowView *> *all = [NSMutableArray arrayWithArray:opts ?: @[]];
        [all insertObject:row atIndex:at];
        opts = all;
    }
    if (opts.count) [self addSection:page rows:opts];
    __weak typeof(self) ws = self;
    // 2.1.8 (owner: «убери переключатели у функций с доп. настройками, их ты включаешь при заходе в раздел»): in the list
    // such a function is a plain row with its state in the subtitle; the switch is the big one on its own page.
    // 2.1.52: the switch is back in the row and the settings open under it (the reference's disclosure arrow); a search
    // still lists the function as a row that opens its page.
    if (CLDFold(self.search.text ?: @"").length) {
        NSString *state = key ? ([CLDSettings.shared boolForKey:key] ? CLDL(@"включено") : CLDL(@"выключено")) : nil;
        NSString *sub = state ? (row.subtitleText.length ? [NSString stringWithFormat:@"%@ · %@", state, row.subtitleText] : state) : row.subtitleText;
        CLDRowView *link = [[CLDRowView alloc] initWithSymbol:row.symbolName ?: @"circle" title:row.titleText subtitle:sub trailing:CLDTrailingChevron];
        link.preview = row.preview;
        link.detail = row.detail;
        __weak CLDRowView *wl = link;
        if (row.onInfo) link.onInfo = ^{ [ws showDetailOf:wl]; };
        link.onTap = ^{ [ws openFunctionPage:page]; };
        return link;
    }
    // 23.12 (owner, Saved 336508): not under the row any more. A tap on the row opens the function's page, the switch at
    // its end works by itself; only what the reference opens in place still does (own badges, own colours).
    CLDRowView *head = [[CLDRowView alloc] initWithSymbol:row.symbolName ?: @"circle" title:row.titleText subtitle:row.subtitleText
                                                 trailing:key ? CLDTrailingToggle : CLDTrailingChevron];
    if (key) {
        head.on = [CLDSettings.shared storedBoolForKey:key];
        head.onToggle = ^(BOOL on) { [CLDSettings.shared setBoolFromTouch:on forKey:key]; };
        head.opensPage = YES;
    }
    head.preview = row.preview;
    head.detail = row.detail;
    // 24.12 (Saved 337297: «описание функции не открывается», the ⓘ at «Загрузки»): the row it was made from is gone by the
    // time the ⓘ is pressed, and its block knew only that row
    __weak CLDRowView *wh = head;
    if (row.onInfo) head.onInfo = ^{ [ws showDetailOf:wh]; };
    head.onTap = ^{ [ws openFunctionPage:page]; };
    return head;
}
// 2.1.54 (owner: «при развороте чего-либо текст багается иногда»): a disclosure opens in place. The row grows with its
// settings under it in one animation; their words are laid out before they show. The page is no longer rebuilt (the
// rebuild's crossfade showed the new rows mid-layout).
static const void *kDiscKeyKey = &kDiscKeyKey;   // on a head row: the key it opens with
- (void)toggleDisclosure:(CLDRowView *)head key:(NSString *)openKey rows:(NSArray<CLDRowView *> *)inner {
    CLDHapticSelect();
    if (!gFnOpen) gFnOpen = [NSMutableSet set];
    BOOL open = ![gFnOpen containsObject:openKey];
    objc_setAssociatedObject(head, kDiscKeyKey, openKey, OBJC_ASSOCIATION_COPY_NONATOMIC);
    // 2.1.64 (owner: «возьми у эталона логику сворачивания»): like the reference, one section is open at a time — opening
    // one folds the one that was open.
    if (open) {
        NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:self.view];
        NSMutableArray<CLDRowView *> *others = [NSMutableArray array];
        for (int n = 0; q.count && n < 3000; n++) {
            UIView *v = q.firstObject; [q removeObjectAtIndex:0];
            if ([v isKindOfClass:CLDRowView.class] && v != head && ((CLDRowView *)v).below) {
                NSString *k = objc_getAssociatedObject(v, kDiscKeyKey);
                if (k && [gFnOpen containsObject:k] && ![head isDescendantOfView:v]) { [others addObject:(CLDRowView *)v]; continue; }
            }
            [q addObjectsFromArray:v.subviews];
        }
        for (CLDRowView *o in others) [self toggleDisclosure:o key:objc_getAssociatedObject(o, kDiscKeyKey) rows:@[]];
    }
    if (open) [gFnOpen addObject:openKey]; else [gFnOpen removeObject:openKey];
    NSLayoutConstraint *hc = nil;
    for (NSLayoutConstraint *c in head.constraints)
        if (c.firstItem == head && c.firstAttribute == NSLayoutAttributeHeight && !c.secondItem) hc = c;
    if (!hc || !head.window || (open && !inner.count)) { [self rebuild]; return; }
    // 23.12 (owner, Saved 336508: «возьми то, как они работают, из эталона»): the reference's DisclosureBody. The body is
    // laid out once at its whole height; what moves is one number, 0…1, and the row's height is taken from it on every
    // frame, so the ground, the words and the rows below move as one. A
    // tap in the middle turns back from the height reached.
    CGFloat now = hc.constant;
    if (open && !head.below) {
        CLDFnBody *body = [[CLDFnBody alloc] initWithRows:inner];
        head.below = body;
        [UIView performWithoutAnimation:^{ [head layoutIfNeeded]; [body layoutIfNeeded]; for (UIView *r in body.subviews) [r layoutIfNeeded]; }];
    }
    CGFloat whole = [head preferredHeight], shut = whole - (head.below ? head.below.bounds.size.height + 14 : 0);
    CGFloat from = whole > shut ? MAX(0, MIN(1, (now - shut) / (whole - shut))) : 0, to = open ? 1 : 0;
    head.clipsToBounds = YES;
    head.expanded = open;
    __weak typeof(self) ws = self;
    __weak CLDRowView *wh = head;
    void (^at)(CGFloat) = ^(CGFloat p) {
        [UIView performWithoutAnimation:^{ hc.constant = round((shut + (whole - shut) * p) * 3) / 3; [ws.view layoutIfNeeded]; }];
    };
    void (^end)(void) = ^{
        CLDRowView *h = wh;
        if (!open) h.below = nil;
        h.clipsToBounds = NO;
        hc.constant = [h preferredHeight];
    };
    if (CLDMenuCalm()) { CLDMotionStop(head, @"unfold"); at(to); end(); return; }
    if (CLDMd()) {   // 24.12: on Material's spatial spring; it closes on one that does not pass its end
        CLDSpringTo(head, @"unfold", open ? CLDSpringDefault : CLDSpringEffect, from, to, ^(CGFloat p) { at(MAX(0, p)); }, end);
        return;
    }
    CLDCurve curve = open ? CLDCurveE : CLDCurveExit;
    CLDMotionRun(head, @"unfold", 0.18, ^(CGFloat x) { at(from + (to - from) * CLDCurveValue(curve, x)); }, end);
}

- (void)openFunctionPage:(NSString *)page {
    CLDHapticSelect();
    CLDSettingsViewController *pg = [CLDSettingsViewController new];
    pg.page = page;
    pg.uiSnapshot = self.uiSnapshot;
    pg.contextAweme = self.contextAweme;
    [self.navigationController pushViewController:pg animated:YES];
}
// The page's main switch: a large pill that takes the accent when the function is on. Material 3 has it in the list (fn:key:options:).
- (UIView *)mainSwitchFor:(NSString *)page {
    NSString *key = gFnKeys[page];
    if (!key) return nil;
    CLDTheme *t = CLDTheme.shared;
    if (t.design == CLDDesignGlass) {   // 23.12: a card of the list with the function's switch
        CLDRowView *r = [[CLDRowView alloc] initWithSymbol:@"power" title:CLDL(@"Включено") subtitle:nil trailing:CLDTrailingToggle];
        r.on = [CLDSettings.shared storedBoolForKey:key];
        r.onToggle = ^(BOOL on) { [CLDSettings.shared setBool:on forKey:key]; };
        return [self cardWithRows:@[r]];
    }
    UIControl *pill = [UIControl new];
    pill.layer.cornerRadius = 32;
    pill.layer.cornerCurve = kCACornerCurveContinuous;
    [pill.heightAnchor constraintEqualToConstant:64].active = YES;
    UILabel *l = [UILabel new];
    l.font = [t menuTitleOfSize:18 weight:UIFontWeightSemibold];
    l.translatesAutoresizingMaskIntoConstraints = NO;
    CLDSwitch *sw = [CLDSwitch new];
    sw.translatesAutoresizingMaskIntoConstraints = NO;
    sw.on = [CLDSettings.shared storedBoolForKey:key];
    [pill addSubview:l];
    [pill addSubview:sw];
    [NSLayoutConstraint activateConstraints:@[
        [l.leadingAnchor constraintEqualToAnchor:pill.leadingAnchor constant:24],
        [l.centerYAnchor constraintEqualToAnchor:pill.centerYAnchor],
        [sw.trailingAnchor constraintEqualToAnchor:pill.trailingAnchor constant:-18],
        [sw.centerYAnchor constraintEqualToAnchor:pill.centerYAnchor],
    ]];
    void (^paint)(BOOL) = ^(BOOL on) {
        pill.backgroundColor = on ? t.menuAccent : t.surface2;
        l.textColor = on ? t.accentPillFg : t.textPrimary;
        l.text = on ? CLDL(@"Включено") : CLDL(@"Выключено");
        [sw setOnTrack:t.accentPillFg knob:t.menuAccent];
    };
    paint(sw.on);
    __weak CLDSwitch *wsw = sw;
    void (^flip)(BOOL) = ^(BOOL on) {
        [CLDSettings.shared setBool:on forKey:key];
        CLDHapticLight();
        CLDSpringRun(CLDSpringSlowEffect, ^{ paint(on); }, nil);
    };
    [sw addAction:[UIAction actionWithHandler:^(__unused UIAction *a) { flip(wsw.on); }] forControlEvents:UIControlEventValueChanged];
    [pill addAction:[UIAction actionWithHandler:^(__unused UIAction *a) { CLDSwitch *x = wsw; [x setOn:!x.on animated:YES]; flip(x.on); }]
   forControlEvents:UIControlEventTouchUpInside];
    pill.accessibilityTraits = UIAccessibilityTraitButton;
    return pill;
}

// The two tabs of «Мои бейджи»: «Мои значки» is locked (a lock, a shake) while the account has no badges.
- (UIView *)badgeTabs:(BOOL)hasBadges {
    CLDTheme *t = CLDTheme.shared;
    UIStackView *row = [UIStackView new];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.spacing = 8;
    row.distribution = UIStackViewDistributionFillProportionally;
    NSArray *names = @[CLDL(@"Мои значки"), CLDL(@"Получить")];
    for (NSInteger i = 0; i < 2; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        BOOL sel = _badgeTab == i, locked = i == 0 && !hasBadges;
        [b setTitle:names[i] forState:UIControlStateNormal];
        if (locked) {
            [b setImage:[UIImage cld_symbol:@"lock.fill" size:12 weight:UIImageSymbolWeightSemibold] forState:UIControlStateNormal];
            b.imageEdgeInsets = UIEdgeInsetsMake(0, -4, 0, 4);
        }
        b.tintColor = sel ? t.textPrimary : t.textMuted;
        [b setTitleColor:sel ? t.textPrimary : t.textMuted forState:UIControlStateNormal];
        b.titleLabel.font = [t menuFontOfSize:15 weight:sel ? UIFontWeightBold : UIFontWeightSemibold];
        b.backgroundColor = sel ? t.surface2 : [t.surface2 colorWithAlphaComponent:0.35];
        b.layer.cornerRadius = 18;
        b.layer.cornerCurve = kCACornerCurveContinuous;
        b.contentEdgeInsets = UIEdgeInsetsMake(0, 18, 0, 18);
        b.tag = i * 10 + (locked ? 1 : 0);
        [b.heightAnchor constraintEqualToConstant:44].active = YES;
        [b addTarget:self action:@selector(badgeTabTapped:) forControlEvents:UIControlEventTouchUpInside];
        [row addArrangedSubview:b];
    }
    UIView *wrap = [UIView new];
    row.translatesAutoresizingMaskIntoConstraints = NO;
    [wrap addSubview:row];
    [NSLayoutConstraint activateConstraints:@[
        [row.topAnchor constraintEqualToAnchor:wrap.topAnchor], [row.bottomAnchor constraintEqualToAnchor:wrap.bottomAnchor],
        [row.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor],
        [row.trailingAnchor constraintLessThanOrEqualToAnchor:wrap.trailingAnchor],
    ]];
    return wrap;
}
- (void)badgeTabTapped:(UIButton *)b {
    NSInteger i = b.tag / 10;
    if (b.tag % 10) {   // locked
        [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeWarning];
        CAKeyframeAnimation *a = [CAKeyframeAnimation animationWithKeyPath:@"transform.translation.x"];
        a.values = @[@0, @-8, @7, @-4, @2, @0];
        a.duration = 0.36;
        [b.layer addAnimation:a forKey:@"shake"];
        return;
    }
    if (i == _badgeTab) return;
    CLDHapticSelect();
    _badgeTab = i;
    [self rebuild];
}
// Your name and badges as everyone sees them: the colour or gradient of the nick, the badges shown, in their order (the page
// is rebuilt after every change, so the preview follows it).
- (UIView *)badgePreviewFor:(NSString *)uid {
    CLDTheme *t = CLDTheme.shared;
    UIView *card = [UIView new];
    card.backgroundColor = t.surface;
    card.layer.cornerRadius = 24;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    [card.heightAnchor constraintEqualToConstant:96].active = YES;
    CLDUserStyle *st = [CLDRegistry.shared styleForUID:uid];
    id meModel = [CLDRegistry.shared currentUserModel];
    NSString *nick = [meModel respondsToSelector:NSSelectorFromString(@"nickname")] ? [[meModel valueForKey:@"nickname"] description] : nil;
    if (!nick.length) nick = [CLDRegistry.shared currentUsername] ?: @"";
    UILabel *name = [UILabel new];
    name.text = nick;
    name.font = (st.nickFont.length ? CLDNickFont(st.nickFont, 22 * CLDNickFontScale(st.nickFont)) : nil) ?: [t menuTitleOfSize:22 weight:UIFontWeightHeavy];
    name.textColor = CLDNickPaint([name sizeThatFits:CGSizeMake(CGFLOAT_MAX, 30)], 0, st) ?: t.textPrimary;
    name.lineBreakMode = NSLineBreakByTruncatingTail;
    UIView *nameBox = [UIView new];
    [nameBox addSubview:name];
    CLDBadgeView *bv = [CLDBadgeView new];
    [bv applyBadges:st.badges ?: @[]];
    CGFloat bw = [bv widthForHeight:22 maxWidth:180];
    CGSize ns = [name sizeThatFits:CGSizeMake(220, 30)];
    ns.width = MIN(ns.width, MAX(80, 300 - bw));
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[nameBox, bv]];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.spacing = 8;
    row.alignment = UIStackViewAlignmentCenter;
    row.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:row];
    [NSLayoutConstraint activateConstraints:@[
        [nameBox.widthAnchor constraintEqualToConstant:ceil(ns.width)], [nameBox.heightAnchor constraintEqualToConstant:30],
        [bv.widthAnchor constraintEqualToConstant:bw], [bv.heightAnchor constraintEqualToConstant:22],
        [row.centerXAnchor constraintEqualToAnchor:card.centerXAnchor], [row.centerYAnchor constraintEqualToAnchor:card.centerYAnchor],
        [row.leadingAnchor constraintGreaterThanOrEqualToAnchor:card.leadingAnchor constant:16],
    ]];
    name.translatesAutoresizingMaskIntoConstraints = NO;
    [NSLayoutConstraint activateConstraints:@[
        [name.leadingAnchor constraintEqualToAnchor:nameBox.leadingAnchor], [name.trailingAnchor constraintEqualToAnchor:nameBox.trailingAnchor],
        [name.centerYAnchor constraintEqualToAnchor:nameBox.centerYAnchor],
    ]];
    return card;
}
- (CLDRowView *)bioRow {
    BOOL touch = [CLDLockBioName() isEqualToString:@"Touch ID"];
    CLDRowView *r = [[CLDRowView alloc] initWithSymbol:touch ? @"touchid" : @"faceid"
                                                 title:[NSString stringWithFormat:CLDL(@"Вход по %@"), CLDLockBioName()]
                                              subtitle:CLDL(@"пароль можно не вводить") trailing:CLDTrailingToggle];
    id v = [CLDSettings.shared objectForKey:@"privacy.lockBio"];
    r.on = v ? [v boolValue] : YES;
    r.onToggle = ^(BOOL on) { [CLDSettings.shared setObject:@(on) forKey:@"privacy.lockBio"]; };
    return r;
}
- (CLDRowView *)linkRow:(NSString *)symbol title:(NSString *)title subtitle:(NSString *)sub tap:(void(^)(void))tap {
    CLDRowView *r = [[CLDRowView alloc] initWithSymbol:symbol title:title subtitle:sub trailing:CLDTrailingChevron];
    r.onTap = tap;
    r.preview = [self previewForTitle:title];
    return r;
}

+ (void)load {
    CLDSheetSay = ^BOOL(UIViewController *host, NSString *title, NSString *text) {
        if (![host isKindOfClass:CLDSettingsViewController.class] || !host.view.window) return NO;
        [(CLDSettingsViewController *)host say:title text:text];
        return YES;
    };
}
// 24.12 (owner: «плавное переключение ползунков, смены цветов и тд»): a page built again by a switch's tap stopped the switch
// half way: the new one of the same name goes on from where the old one had got.
static void CLDSwitchesIn(UIView *v, NSString *name, void (^each)(CLDSealToggle *t, NSString *name)) {
    if ([v isKindOfClass:CLDSealToggle.class]) { if (name.length) each((CLDSealToggle *)v, name); return; }
    NSString *own = [v isKindOfClass:CLDRowView.class] ? ((CLDRowView *)v).titleText : [v isKindOfClass:UIControl.class] ? v.accessibilityLabel : nil;
    for (UIView *s in v.subviews) CLDSwitchesIn(s, own.length ? own : name, each);
}
- (void)trailBehind:(CGFloat)side {
    [self.view layoutIfNeeded];
    [CLDPageFlow trail:self.stack by:side];
}
- (void)rebuild {
    NSMutableDictionary<NSString *, NSNumber *> *was = [NSMutableDictionary dictionary];
    if (self.stack.window) CLDSwitchesIn(self.stack, nil, ^(CLDSealToggle *t, NSString *name) { was[name] = @(t.travelled); });
    // 25.12: a page of settings built again moves its rows instead of a crossfade of the whole list; a search keeps the fade
    BOOL flows = CLDMd() && self.page && _animateRebuilds && self.stack.window && !CLDMenuCalm() && !CLDFold(self.search.text ?: @"").length;
    CLDPageFlow *flow = flows ? [CLDPageFlow of:self.stack] : nil;
    if (flow) _animateRebuilds = NO;
    [self buildPage];
    if (flow) {
        _animateRebuilds = YES;
        [self.view layoutIfNeeded];
        if (![flow run]) {
            CATransition *fade = [CATransition animation];
            fade.type = kCATransitionFade;
            fade.duration = 0.25;
            [self.stack.layer addAnimation:fade forKey:@"cld.fade"];
        }
    }
    if (!was.count) return;
    __block BOOL laid = NO;
    CLDSwitchesIn(self.stack, nil, ^(CLDSealToggle *t, NSString *name) {
        NSNumber *at = was[name];
        if (!at || fabs(at.doubleValue - (t.on ? 1 : 0)) < 0.02) return;
        if (!laid) { laid = YES; [self.view layoutIfNeeded]; }
        [t goOnFrom:at.doubleValue];
    });
}
// The colours of the menu changed: the whole screen passes from the old ones to the new at once, where it stands (the list,
// the bars and the page's ground changed one after another).
- (void)recolour {
    CGFloat into = [self scrolledIn];
    void (^paint)(void) = ^{
        BOOL fades = self->_animateRebuilds;
        self->_animateRebuilds = NO;
        [self applyChrome];
        [self rebuild];
        self->_animateRebuilds = fades;
        [self.view layoutIfNeeded];
        [self scrollBackTo:into];
    };
    if (!self.view.window || CLDMenuCalm()) { paint(); return; }
    [UIView transitionWithView:self.view duration:0.34
                       options:UIViewAnimationOptionTransitionCrossDissolve | UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseInOut
                    animations:paint completion:nil];
}
- (void)buildPage {
    // Crossfade the stack in place. (The old full-screen snapshot overlay got stuck
    // over the scroll view during rubber-band overscroll and blurred everything.)
    if (_animateRebuilds && self.stack.window) {
        [UIView transitionWithView:self.stack duration:0.25
                           options:UIViewAnimationOptionTransitionCrossDissolve | UIViewAnimationOptionAllowUserInteraction
                        animations:nil completion:nil];
    }
    for (UIView *v in self.stack.arrangedSubviews) {
        if (v == _searchBar) continue;   // 19.12: the list's search is moved, never taken out (it holds the keyboard)
        [self.stack removeArrangedSubview:v]; [v removeFromSuperview];
    }

    __weak typeof(self) ws = self;
    __unused CLDSettings *s = CLDSettings.shared;
    _tiles = [NSMutableArray array];
    [_dock removeFromSuperview]; _dock = nil; _dockShown = NO;   // 21.12: made again in the colours of now
    self.designerChunks = nil;
    [self placeSides];
    [_pinRows removeAllObjects]; [_pinSections removeAllObjects];
    _mdRows = nil; _mdOwn = nil; _mdMade = nil; _mdGiving = nil;

    // 2.1.58 (owner: «в меню мода убери быстрые настройки, плашку с ТГК и сурсами»): the home page starts with the look card
    UIView *brand = self.page ? [self pageHeader] : nil;
    if (brand) [self.stack addArrangedSubview:brand];
    if (brand && CLDMd()) [self.stack setCustomSpacing:8 afterView:brand];
    BOOL designerHome = [self designerHome];
    if ([self mdHero]) {   // the reference's order: the brand, the lane, the search, the switches; the sky stays while something is searched
        CLDHeroHeader *hero = (CLDHeroHeader *)[self heroHeader];
        UIView *links = [self homeLinks];
        [self.stack addArrangedSubview:hero];
        [self.stack addArrangedSubview:links];
        hero.groundBelow = kLaneGap + kLaneHigh - 44;
        hero.rounded = YES;
        hero.searchOpen = _searchOpen;
        _heroView = links;
        _heroHeader = hero;
        [self.stack setCustomSpacing:kLaneGap afterView:hero];
        [self.stack setCustomSpacing:8 afterView:links];
        [self placeSearchBarAfter:links];
        if (designerHome) {
            if (![self supportsMod] && ![CLDSettings.shared boolForKey:@"home.supportCard.off"]) {
                UIView *sup = [self materialSupportCard];
                [self.stack addArrangedSubview:sup];
                [self.stack setCustomSpacing:12 afterView:sup];
            }
            UIView *switches = [self homeSwitches];
            [self.stack addArrangedSubview:switches];
            [self.stack setCustomSpacing:14 afterView:switches];
        }
    } else if (designerHome && CLDTheme.shared.design == CLDDesignNothing) {   // 22.12 (nothing style/меню.png)
        UIView *top = [self ntTopLine], *brand = [self ntBrand], *switches = [self ntSwitches];
        for (UIView *v in @[top, brand, switches]) [self.stack addArrangedSubview:v];
        [self.stack setCustomSpacing:10 afterView:top];
        [self.stack setCustomSpacing:8 afterView:brand];
        [self.stack setCustomSpacing:8 afterView:switches];
        [self placeSearchBarAfter:brand];
    } else if (designerHome) {   // 15.12 (~/Загрузки/Дизайн «главное меню»)
        UIView *hero = [self heroHeader], *links = [self homeLinks], *switches = [self homeSwitches];
        for (UIView *v in @[hero, links, switches]) [self.stack addArrangedSubview:v];
        [self.stack setCustomSpacing:20 afterView:hero];
        _heroHeader = nil;
        if (CLDDesignerLook() && [hero isKindOfClass:CLDHeroHeader.class]) {   // 21.12: the reference — the lane right under the brand,
            [self.stack setCustomSpacing:kLaneGap afterView:hero];             // the sky's rounding half way down it
            ((CLDHeroHeader *)hero).groundBelow = kLaneGap + kLaneHigh - 44;
            ((CLDHeroHeader *)hero).rounded = YES;
            _heroView = links;   // the capsule comes once the lane under the brand has gone (the reference: the hero's foot)
            _heroHeader = (CLDHeroHeader *)hero;
        }
        [self.stack setCustomSpacing:8 afterView:links];
        [self.stack setCustomSpacing:14 afterView:switches];
        [self placeSearchBarAfter:links];
        // PNG 07: the glass home keeps the support card between the links and the switches
        if (CLDTheme.shared.design == CLDDesignGlass && ![CLDSettings.shared boolForKey:@"home.supportCard.off"]) {
            UIView *sup = [self supportCard];
            [self.stack insertArrangedSubview:sup atIndex:[self.stack.arrangedSubviews indexOfObject:switches]];
            [self.stack setCustomSpacing:12 afterView:sup];
        }
    } else [self placeSearchBarAfter:nil];
    if (!self.page && !CLDFold(self.search.text ?: @"").length) [self.stack addArrangedSubview:[self lookCard]];
    if (!designerHome && !self.page && !CLDFold(self.search.text ?: @"").length && ![CLDSettings.shared boolForKey:@"home.supportCard.off"])
        [self.stack addArrangedSubview:[self supportCard]];
    if (CLDMd() && [self.page isEqualToString:[@"fn:" stringByAppendingString:CLDL(@"Шрифт ника")]]) [self mdLayNickFonts];
    _mdWhole = [self mdLayWhole];
    UIView *mainSwitch = !CLDMd() && [self.page hasPrefix:@"fn:"] ? [self mainSwitchFor:self.page] : nil;
    if (mainSwitch) [self.stack addArrangedSubview:mainSwitch];

    NSString *newer = CLDUpdateAvailable();
    if (newer) {
        [self addSection:CLDL(@"Обновление") rows:@[
            [self linkRow:@"arrow.down.circle" title:[NSString stringWithFormat:CLDL(@"Вышла версия %@"), newer]
                 subtitle:[NSString stringWithFormat:CLDL(@"у тебя %@ — нажми, чтобы открыть SkyStore"), CLDVersionString()]
                      tap:^{ [ws openPatcher]; }],
        ]];
    }

    // 2.1.89 (owner: «из меню мода убери кнопку скачать видео последнее и тд»): the «Это видео» section is gone; saving
    // stays in TikTok's «Поделиться» → «Скачать».

    // Админ-панель — the owner only. 21.12 (owner: «убери доступ разработчику», as the reference: its admin is the owner's
    // alone; the server takes writes only from the owner's approved phone, ADMIN_DEVICE_ONLY): the developer badge no longer
    // opens it. Read on every build, so it follows an account switch the next time the menu opens.
    BOOL isOwner = [CLDRegistry.shared isOwnerCurrent];
    BOOL isDev = NO;
    CLDLog(@"settings: current account @%@ owner=%d developer=%d", [CLDRegistry.shared currentUsername] ?: @"?", isOwner, isDev);
    if (isOwner || isDev) {
        NSMutableArray *rows = [NSMutableArray array];
        NSDictionary *seen = CLDRegistry.shared.lastViewed;   // the last profile opened in TikTok
        if (seen[@"uid"]) {
            NSString *who = seen[@"name"] ? [@"@" stringByAppendingString:seen[@"name"]] : seen[@"uid"];
            [rows addObject:[self linkRow:@"person.crop.circle.badge.plus" title:[CLDL(@"Выдать: ") stringByAppendingString:who]
                                 subtitle:CLDL(@"последний открытый профиль") tap:^{ [ws ownerEditUID:seen[@"uid"] name:seen[@"name"]]; }]];
        }
        if (seen[@"uid"]) {
            BOOL rec = CLDSocialRec(seen[@"uid"]) != nil;
            NSString *who = seen[@"name"] ? [@"@" stringByAppendingString:seen[@"name"]] : seen[@"uid"];
            [rows addObject:[self linkRow:@"checkmark.seal" title:[NSString stringWithFormat:(rec ? CLDL(@"Убрать рекомендацию: %@") : CLDL(@"Рекомендовать: %@")), who]
                                 subtitle:CLDL(@"плашка «Рекомендуемый» у этого аккаунта") tap:^{ [ws ownerRecommend:seen[@"uid"] name:seen[@"name"]]; }]];
        }
        // 0.61 (owner: «самому себе её выдать не можешь»): the own account, not only the last opened one.
        NSString *me = [CLDRegistry.shared currentUID];
        if (me.length) {
            BOOL recMe = CLDSocialRec(me) != nil;
            [rows addObject:[self linkRow:@"person.crop.circle.badge.checkmark" title:recMe ? CLDL(@"Убрать рекомендацию у себя") : CLDL(@"Рекомендовать себя")
                                 subtitle:CLDL(@"плашка «Рекомендуемый» в твоём профиле") tap:^{ [ws ownerRecommend:me name:[CLDRegistry.shared currentUsername]]; }]];
        }
        [rows addObject:[self valueRow:@"checkmark.seal.fill" title:CLDL(@"Рекомендованные")
                                 value:[NSString stringWithFormat:@"%lu", (unsigned long)CLDSocialRecUIDs().count] tap:^{ [ws ownerShowRecs]; }]];
        [rows addObject:[self linkRow:@"number" title:CLDL(@"Выдать по UID") subtitle:CLDL(@"или открой профиль человека и вернись сюда")
                                  tap:^{ [ws ownerAskUID]; }]];
        [rows addObject:[self valueRow:@"person.2" title:CLDL(@"Выданные")
                                 value:[NSString stringWithFormat:@"%lu", (unsigned long)CLDRegistry.shared.allUIDs.count]
                                   tap:^{ [ws ownerShowGrantedPage:0]; }]];
        [rows addObject:[self linkRow:@"server.rack" title:CLDL(@"Сервер значков")
                             subtitle:(CLDRegistry.shared.serverURL.length ? CLDRegistry.shared.serverURL : CLDL(@"не задан — значки только локально"))
                                  tap:^{ [ws ownerAskServer]; }]];
        // 21.12 (owner: «одобрение устройств админки через Telegram»): this phone signs the admin calls once the owner
        // approves it with the bot's code; the server token is then not needed here
        [rows addObject:[self valueRow:@"lock.iphone" title:CLDL(@"Это устройство") value:CLDAdminDeviceName() tap:^{
            CLDAdminDeviceEnroll(ws, ^(BOOL ok) { if (ok) CLDLog(@"admin device: approved"); [ws rebuild]; });
        }]];
        if (!CLDAdminDeviceReady()) [rows addObject:[self linkRow:@"key" title:CLDL(@"Токен сервера")
                             subtitle:(CLDRegistry.shared.hasPublishToken
                                       ? [CLDL(@"автопубликация: ") stringByAppendingString:CLDRegistry.shared.publishStatus ?: CLDL(@"включена")]
                                       : CLDL(@"без него изменения видны только тебе"))
                                  tap:^{ [ws ownerAskToken]; }]];
        [rows addObject:[self linkRow:@"square.and.arrow.up" title:CLDL(@"Экспорт для всех") subtitle:CLDL(@"JSON общего списка в буфер")
                                  tap:^{ [ws ownerExport]; }]];
        // 22.12 (owner, Saved 335645: «интерфейс админ панели также полностью переработай под остальной, и сделай его удобнее»;
        // 16.12: the designer's «Быстро» / «Сервер» / «Ещё»): one page in every design (MD3, Liquid Glass, Nothing). «Найти»
        // first — one search for a SkyID, an @username or a UID (a SkyID gets its badges on all its TikToks at once), the last
        // opened profile, your own account; «Люди» — everyone with badges, the recommended, who gave what, the promo codes;
        // «Сервер» last — this phone's approval, the token only while the phone is not approved, publishing and the list.
        // The old flat rows that only repeated these (give to the last opened, give by UID, recommend) live in a person's sheet.
        if ([self designerLayout]) {
            void (^person)(NSString *, NSString *) = ^(NSString *uid, NSString *name) {
                if (uid.length) CLDAdminSheetOpen(uid, name, ws, ^{ [ws rebuild]; });
            };
            NSMutableArray *find = [NSMutableArray array];
            [find addObject:[self linkRow:@"magnifyingglass" title:CLDL(@"Найти человека") subtitle:CLDL(@"SkyID, @ник или UID")
                                      tap:^{ CLDAdminFind(ws, ^{ [ws rebuild]; }); }]];
            if (seen[@"uid"]) {
                // 19.12 (332512): the account (its name, @handle), not the bare id
                NSString *who = [seen[@"nick"] length] ? seen[@"nick"] : seen[@"name"] ? [@"@" stringByAppendingString:seen[@"name"]] : seen[@"uid"];
                [find addObject:[self valueRow:@"person.crop.circle.badge.clock" title:CLDL(@"Последний открытый") value:who
                                           tap:^{ person(seen[@"uid"], seen[@"name"]); }]];
            }
            if (me.length) [find addObject:[self linkRow:@"person.crop.circle" title:CLDL(@"Мой аккаунт") subtitle:nil
                                                    tap:^{ person(me, [CLDRegistry.shared currentUsername]); }]];
            NSMutableArray *people = [NSMutableArray array];
            [people addObject:[self valueRow:@"person.2" title:CLDL(@"Все с бейджами")
                                       value:[NSString stringWithFormat:@"%lu", (unsigned long)CLDRegistry.shared.allUIDs.count]
                                         tap:^{ [ws.navigationController pushViewController:CLDM3Paged([CLDAdminViewController new]) animated:YES]; }]];
            [people addObject:[self valueRow:@"checkmark.seal.fill" title:CLDL(@"Рекомендованные")
                                       value:[NSString stringWithFormat:@"%lu", (unsigned long)CLDSocialRecUIDs().count] tap:^{ [ws ownerShowRecs]; }]];
            [people addObject:[self linkRow:@"list.bullet.rectangle" title:CLDL(@"Кто кому выдал") subtitle:nil tap:^{ [ws ownerShowGrantedPage:0]; }]];
            if (isOwner) [people addObject:[self linkRow:@"ticket" title:CLDL(@"Промокоды") subtitle:CLDL(@"код на бейдж или рамку")
                                                     tap:^{ [ws.navigationController pushViewController:CLDPromoAdminController() animated:YES]; }]];
            NSMutableArray *server = [NSMutableArray array];
            [server addObject:[self valueRow:@"lock.iphone" title:CLDL(@"Это устройство") value:CLDAdminDeviceName() tap:^{
                CLDAdminDeviceEnroll(ws, ^(BOOL ok) { if (ok) CLDLog(@"admin device: approved"); [ws rebuild]; });
            }]];
            if (!CLDAdminDeviceReady()) [server addObject:[self linkRow:@"key" title:CLDL(@"Токен сервера")
                                   subtitle:(CLDRegistry.shared.hasPublishToken
                                             ? [CLDL(@"Автопубликация: ") stringByAppendingString:CLDRegistry.shared.publishStatus ?: CLDL(@"включена")]
                                             : CLDL(@"Без него изменения видны только тебе"))
                                        tap:^{ [ws ownerAskToken]; }]];
            [server addObject:[self linkRow:@"server.rack" title:CLDL(@"Сервер значков")
                                   subtitle:(CLDRegistry.shared.serverURL.length ? CLDRegistry.shared.serverURL : CLDL(@"не задан — значки только локально"))
                                        tap:^{ [ws ownerAskServer]; }]];
            [server addObject:[self linkRow:@"arrow.up.circle" title:CLDL(@"Опубликовать сейчас") subtitle:nil tap:^{
                [CLDRegistry.shared publishNowThen:^{ [ws say:CLDL(@"Опубликовано") text:CLDL(@"Список на сервере обновлён.")]; [ws rebuild]; }];
            }]];
            [server addObject:[self linkRow:@"arrow.down.circle" title:CLDL(@"Обновить с сервера") subtitle:nil tap:^{
                [CLDRegistry.shared refreshShared];
                [ws say:CLDL(@"Обновляю") text:CLDL(@"Списки значков придут через пару секунд.")];
            }]];
            [server addObject:[self linkRow:@"curlybraces.square" title:CLDL(@"Экспорт JSON") subtitle:CLDL(@"Общий список в буфер обмена")
                                        tap:^{ [ws ownerExport]; }]];
            NSMutableArray *access = [NSMutableArray array];
            if (CLDMd()) {   // 23.12: the last opened first
                // the frame's own rows: a search by the @username and one by the UID; by the SkyID beside them. The magnifier
                // at the top takes any of the three.
                void (^seek)(NSString *) = ^(NSString *by) { CLDAdminFindBy(by, ws, ^{ [ws rebuild]; }); };
                [find removeObjectAtIndex:0];
                NSUInteger at = seen[@"uid"] ? 1 : 0;
                [find insertObjects:@[[self linkRow:@"magnifyingglass" title:CLDL(@"Найти по @username") subtitle:nil tap:^{ seek(@"handle"); }],
                                      [self linkRow:@"number" title:CLDL(@"Найти или добавить по UID") subtitle:nil tap:^{ seek(@"uid"); }],
                                      [self linkRow:@"person.crop.square" title:CLDL(@"Найти по SkyID") subtitle:nil tap:^{ seek(@"skyid"); }]]
                          atIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(at, 3)]];
                // «Сервер»: the token (always there, never shown as text), publishing, the list; the phone's approval and the
                // server's address are not on the frame and stand in a group of their own at the end
                BOOL ready = CLDAdminDeviceReady() || CLDRegistry.shared.hasPublishToken;
                CLDRowView *token = [self linkRow:@"key" title:CLDL(@"Токен сервера")
                                         subtitle:ready ? [CLDL(@"Автопубликация: ") stringByAppendingString:CLDRegistry.shared.publishStatus ?: CLDL(@"включена")]
                                                        : CLDL(@"Без него изменения видны только тебе")
                                              tap:^{ [ws ownerAskToken]; }];
                NSMutableArray *four = [NSMutableArray arrayWithObject:token];
                for (CLDRowView *r in server) {
                    if ([r.titleText isEqualToString:CLDL(@"Токен сервера")]) continue;
                    BOOL own = [r.titleText isEqualToString:CLDL(@"Это устройство")] || [r.titleText isEqualToString:CLDL(@"Сервер значков")];
                    [own ? access : four addObject:r];
                }
                server = four;
                NSDictionary<NSString *, NSString *> *art = @{
                    CLDL(@"Последний открытый"): @"person.fill",  CLDL(@"Найти по @username"): @"magnifyingglass",
                    CLDL(@"Найти или добавить по UID"): @"number", CLDL(@"Найти по SkyID"): @"person.crop.square",
                    CLDL(@"Мой аккаунт"): @"person.fill",                   CLDL(@"Все с бейджами"): @"person.2",
                    CLDL(@"Рекомендованные"): @"checkmark.seal.fill",       CLDL(@"Кто кому выдал"): @"list.bullet.rectangle",
                    CLDL(@"Промокоды"): @"ticket",                          CLDL(@"Это устройство"): @"lock.iphone",
                    CLDL(@"Токен сервера"): @"cld.storage",                 CLDL(@"Сервер значков"): @"cld.storage",
                    CLDL(@"Опубликовать сейчас"): @"cld.storage", CLDL(@"Обновить с сервера"): @"cld.storage",
                    CLDL(@"Экспорт JSON"): @"curlybraces.square",
                };
                NSMutableArray<CLDRowView *> *(^drawn)(NSArray<CLDRowView *> *) = ^NSMutableArray<CLDRowView *> *(NSArray<CLDRowView *> *from) {
                    NSMutableArray<CLDRowView *> *out = [NSMutableArray array];
                    for (CLDRowView *r in from) {
                        BOOL valued = r.trailingKind == CLDTrailingValueChevron;
                        CLDRowView *n = [[CLDRowView alloc] initWithSymbol:art[r.titleText ?: @""] ?: r.symbolName title:r.titleText subtitle:r.subtitleText trailing:r.trailingKind];
                        if (valued) n.value = r.value;
                        void (^go)(void) = r.onTap;
                        n.onTap = ^{ if (go && [ws adminStillMine]) go(); };
                        [out addObject:n];
                    }
                    return out;
                };
                find = drawn(find); people = drawn(people); server = drawn(server); access = drawn(access);
                for (CLDRowView *r in find) if ([r.titleText isEqualToString:CLDL(@"Последний открытый")]) {
                    if ([seen[@"name"] length]) r.value = [@"@" stringByAppendingString:seen[@"name"]];
                    r.face = [UIImage cld_glyph:@"person.crop.circle" box:24];   // until its picture comes
                    CLDFaceLoad([seen[@"avatar"] length] ? seen[@"avatar"] : [CLDRegistry.shared avatarURLForUID:seen[@"uid"]], r);
                    break;
                }
            }
            NSString *sec = isOwner ? CLDL(@"Админ-панель") : CLDL(@"Админ-панель · developer");
            [self addSection:sec rows:[@[[self groupRow:CLDMd() ? CLDL(@"Быстро") : CLDL(@"Найти")]] arrayByAddingObjectsFromArray:find]];
            if (access.count) {   // Material 3: the frame's «Сервер» comes second
                [self addSection:sec rows:[@[[self groupRow:CLDL(@"Сервер")]] arrayByAddingObjectsFromArray:server]];
                [self addSection:sec rows:[@[[self groupRow:CLDL(@"Люди")]] arrayByAddingObjectsFromArray:people]];
                [self addSection:sec rows:[@[[self groupRow:CLDL(@"Подключение")]] arrayByAddingObjectsFromArray:access]];
            } else {
                [self addSection:sec rows:[@[[self groupRow:CLDL(@"Люди")]] arrayByAddingObjectsFromArray:people]];
                [self addSection:sec rows:[@[[self groupRow:CLDL(@"Сервер")]] arrayByAddingObjectsFromArray:server]];
            }
            rows = nil;
        }
        // 2.1.52 (owner: «скопируй у эталона … «развернуть» админ-меню»): no tile of its own any more; one row in «Мои
        // бейджи» that unfolds the admin rows under it (the same disclosure as a function's settings).
        if (!gFnOpen) gFnOpen = [NSMutableSet set];
        BOOL adminOpen = [gFnOpen containsObject:@"admin"];
        CLDRowView *admin = [[CLDRowView alloc] initWithSymbol:@"shield.lefthalf.filled" title:(isOwner ? CLDL(@"Админ-панель") : CLDL(@"Админ-панель · developer"))
                                                      subtitle:CLDL(@"значки, рамки, рекомендации, сервер") trailing:CLDTrailingNone];
        admin.disclosure = YES;
        admin.expanded = adminOpen;
        NSArray *adminRows = [self withoutGroups:rows];
        if (adminOpen && adminRows.count) admin.below = [[CLDFnBody alloc] initWithRows:adminRows];
        __weak CLDRowView *wa = admin;
        admin.onTap = ^{ [ws toggleDisclosure:wa key:@"admin" rows:adminRows]; };
        // 2.1.61 (owner: «админ-панель в разделе «Мои бейджи» убери»): only the section of its own stays.
        // 2.1.55 (owner: «верни меню админ-панели, где по юзеру выдавать можно, и сделай отдельным разделом, как раньше»):
        // the tile is back; it opens the people list (search, filters, a person's page with badges, frames and rights).
        if (rows) [self addSection:(isOwner ? CLDL(@"Админ-панель") : CLDL(@"Админ-панель · developer")) rows:adminRows.count ? adminRows : @[admin]];
    }

    // Ник (0.45, owner: «у всех людей по умолчанию обычные цвета ника, можно выбрать свой
    // цвет; градиенты — только за бейджи»): visible to every skytok user via me.json.
    // 2.1.5 (owner: «не надо отдельных разделов под одну функцию, например смена цвета ника»): «Цвет ника» is the
    // first row of «Мои бейджи», or a «Ник» group at the end of «Оформление» for someone with no badges.
    CLDRowView *nickRow = [CLDRegistry.shared currentUID]
        ? [self valueRow:@"paintpalette" title:CLDL(@"Цвет ника") value:[self myColorName] tap:^{ [ws pickMyColor]; }] : nil;
    // 2.1.78 (owner: «шрифт ника… любой из списка… его будут видеть все… только для саппортов»)
    CLDRowView *fontRow = nickRow && CLDNickFontAllowed()
        ? [self valueRow:@"textformat" title:CLDL(@"Шрифт ника") value:CLDNickFontName(CLDSocialMe([CLDRegistry.shared currentUID])[@"font"]) ?: CLDL(@"Обычный")
                     tap:^{ [ws pickNickFont]; }] : nil;

    // 2.1.21 (owner 24.11: «если к патчеру привязан телеграм + тик ток аккаунт, в твоём тик ток профиле есть кнопка
    // телеграма … в настройках мода эту кнопку можно скрыть для всех»): shown once this account signed in to SkyStore.
    CLDRowView *tgToggle = nil;   // 2.1.32 (owner: «скрытие привязки тг перенеси в приватность»): added to «Приватность» below
    NSString *patcherUID = [CLDSettings.shared objectForKey:@"patcher.accountUID"];
    if ([patcherUID isKindOfClass:NSString.class] && [patcherUID isEqualToString:[CLDRegistry.shared currentUID] ?: @""]) {
        tgToggle = [[CLDRowView alloc] initWithSymbol:@"paperplane" title:CLDL(@"Кнопка Telegram в профиле")
                                                         subtitle:CLDL(@"видят все; Telegram привязывается в SkyStore") trailing:CLDTrailingToggle];
        tgToggle.on = ![CLDSettings.shared boolForKey:@"tg.hidden"];
        __weak CLDRowView *wt = tgToggle;
        tgToggle.onToggle = ^(BOOL on) {
            CLDTelegramSetHidden(!on, ^(BOOL ok, NSString *msg) {
                if (ok) return;
                wt.on = !on;
                [CLDSheet showActionsFrom:ws title:CLDL(@"Не получилось") subtitle:msg actions:@[CLDL(@"Понятно")]
                                  symbols:@[@"exclamationmark.triangle"] destructive:-1 onPick:^(__unused NSInteger i) {}];
            });
        };
    }

    // Мои значки — the logged-in user picks which badges show on THEM and whose gradient
    // colours their nickname (every badge brings its own).
    NSString *me = [CLDRegistry.shared currentUID];
    NSArray<CLDBadgeDef *> *myDefs = me ? [CLDRegistry.shared badgeDefsForUID:me] : @[];
    // 2.1.48 (owner, photo 1: the reference's «Значки»): the page has two tabs — «Мои значки» (a live preview of your name
    // and badges, then their settings; locked while you have none) and «Получить» (how each badge is given).
    BOOL badgePage = [self.page isEqualToString:CLDL(@"Мои бейджи")];
    BOOL verified = CLDVerifyIsVerified();
    if (badgePage) {
        // 2.1.48 (owner: «в разделе мои значки добавь кнопку «Подтвердить аккаунт»: если пройдено, стоит галочка, если нет,
        // крестик, и функции, связанные со значками и градиентами, под замочком»; «добавь «промокоды»», photo 1): the first
        // tab is there for everyone: the preview, the account's state, the gift code; the badge settings wait for the check.
        if (_badgeTab < 0) _badgeTab = 0;
        if (!CLDMd()) [self.stack addArrangedSubview:[self badgeTabs:YES]];
        if (_badgeTab == 0 && me && !CLDMd()) [self.stack addArrangedSubview:[self badgePreviewFor:me]];
        if (_badgeTab == 0) {
            CLDRowView *vr = [self linkRow:verified ? @"checkmark.circle.fill" : @"xmark.circle.fill"
                                     title:verified ? CLDL(@"Аккаунт подтверждён") : CLDL(@"Подтвердить аккаунт")
                                  subtitle:verified ? CLDL(@"значки и градиенты сохраняются на сервере, их видят все")
                                                    : CLDL(@"без подтверждения значки, градиенты и промокоды закрыты")
                                       tap:^{ if (!CLDVerifyIsVerified()) CLDVerifyPresent(ws, ^(__unused BOOL v) { [ws rebuild]; }); }];
            CLDRowView *promo = [self linkRow:@"ticket" title:CLDL(@"Подарочный код") subtitle:CLDL(@"введи код и получи то, что к нему привязано")
                                          tap:^{ CLDPromoPresent(ws, ^{ [ws rebuild]; }); }];
            // 2.1.67 (owner's photos of the reference's «Значки»): the switch for all badges and «Мои значки», which opens
            // into the badges in place, come first, then the account and the gift code.
            NSMutableArray *head = [NSMutableArray array];
            if (verified && myDefs.count) {
                [head addObject:[self toggleRow:@"heart" title:CLDL(@"Значки") subtitle:CLDL(@"значки у ников в TikTok") key:@"feature.badges"]];
                [head addObject:[self myBadgesRow:myDefs]];
            }
            [head addObjectsFromArray:@[vr, promo]];
            [self addSection:CLDL(@"Мои бейджи") rows:head];
        }
    }
    if (myDefs.count && badgePage && _badgeTab == 0 && !verified) {
        [self addSection:CLDL(@"Мои бейджи") rows:@[[self linkRow:@"lock.fill" title:CLDL(@"Значки и градиенты")
                                                          subtitle:CLDL(@"откроются после подтверждения аккаунта")
                                                               tap:^{ CLDVerifyPresent(ws, ^(__unused BOOL v) { [ws rebuild]; }); }]]];
    } else if (myDefs.count && (!badgePage || _badgeTab == 0)) {
        NSUInteger shown = 0;
        for (CLDBadgeDef *d in myDefs) if (![CLDRegistry.shared isBadgeHidden:d.bid]) shown++;
        CLDRowView *gradToggle = [[CLDRowView alloc] initWithSymbol:@"wand.and.stars" title:CLDL(@"Градиент ника")
                                                           subtitle:CLDL(@"цвет ника от бейджа") trailing:CLDTrailingToggle];
        gradToggle.on = CLDRegistry.shared.nickGradientOn;
        gradToggle.onToggle = ^(BOOL on) { [CLDRegistry.shared setNickGradientOn:on]; [ws rebuild]; };
        NSMutableArray *badgeRows = [NSMutableArray array];
        if (nickRow) [badgeRows addObject:nickRow];
        if (fontRow) [badgeRows addObject:fontRow];
        nickRow = nil;   // placed

        // 2.1.22 (owner: «если у тебя нету кастом бейджа, убери вкладку с его настройкой»)
        BOOL hasCustom = NO;
        for (CLDBadgeDef *d in myDefs) if (d.custom && !d.external) hasCustom = YES;
        CLDRowView *customRow = hasCustom ? [self linkRow:@"seal" title:CLDL(@"Мой кастомный бейдж") subtitle:CLDL(@"название, описание и картинка — видят все")
                                                      tap:^{ [ws editMyCustom]; }] : nil;
        // 2.1.29 (owner: «свой выбираемый градиент для бейджа создателя»): the creator's badge in two colours of their own
        BOOL hasOwner = NO;
        for (CLDBadgeDef *d in myDefs) if ([d.bid isEqualToString:@"owner"] && !d.external) hasOwner = YES;
        // 2.1.58 (owner: «убери кнопку «Градиент бейджа создателя», она не нужна, оставь только «Свой градиент»»)
        CLDRowView *ownerRow = nil; (void)hasOwner;
        CLDRowView *ownGradRow = [self ownGradientRow];
        // 2.1.59 (owner: «переделай раздел «Мои бейджи», убери лишнее, сделай удобнее, не в одной куче»): two groups — the
        // nickname (its colour, the badge gradient on or off, which one, the own gradient) and the badges (which and in what
        // order, the dots, the custom badge).
        (void)ownerRow;
        NSMutableArray *nickGroup = [NSMutableArray arrayWithObject:[self groupRow:CLDL(@"Ник")]];
        [nickGroup addObjectsFromArray:badgeRows];
        [nickGroup addObject:gradToggle];
        if (CLDRegistry.shared.nickGradientOn)
            [nickGroup addObject:[self valueRow:@"paintbrush" title:CLDL(@"Градиент") value:[self myGradientName] tap:^{ [ws pickMyGradient]; }]];
        if (ownGradRow) [nickGroup addObject:ownGradRow];
        NSMutableArray *badgeGroup = [NSMutableArray arrayWithObject:[self groupRow:CLDL(@"Значки")]];
        if (badgePage) (void)shown;   // the order is «Мои значки» at the top of the page (2.1.67)
        else [badgeGroup addObject:[self valueRow:@"star.circle" title:CLDL(@"Порядок и показ")
                                       value:[NSString stringWithFormat:CLDL(@"%lu из %lu"), (unsigned long)shown, (unsigned long)myDefs.count]
                                         tap:^{ [ws pickMyOrder]; }]];
        if (customRow) [badgeGroup addObject:customRow];
        [self addSection:CLDL(@"Мои бейджи") rows:nickGroup];
        [self addSection:CLDL(@"Мои бейджи") rows:badgeGroup];
    }
    // 2.1.47 (owner: «сделай что вкладка «Мои значки» в меню мода у всех, но если значков у тебя нету, то там отображается
    // только то, как их получить»): the tile is there for everyone; with no badges the page holds only «Получить».
    if (!myDefs.count && !self.page)
        [self addSection:CLDL(@"Мои бейджи") rows:@[[self linkRow:@"star.circle" title:CLDL(@"Как получить значки")
                                                         subtitle:CLDL(@"за что дают каждый значок") tap:^{ [ws openSection:CLDL(@"Мои бейджи") from:nil]; }]]];
    // 2.1.17 (owner: «раздел «Мои бейджи» раздели на две части: Мои, Получить. Мои — настраивать бейджи, которые у тебя уже
    // есть; Получить — узнать, как получить каждый из бейджей; если какой-то у тебя уже есть, он помечается галочкой»).
    if (badgePage && _badgeTab == 1) {   // the page only (the menu's tile stays one)
        NSSet *mine = [NSSet setWithArray:me ? [CLDRegistry.shared badgesForUID:me] : @[]];
        // 2.1.48 (owner: «в меню, где написано, как бейджи получить, оставь только их: developer, supporter, bug hunter,
        // менеджер, фишка-дел, медийка, помощь в разработке»): only the badges one can earn are listed, in this order.
        NSDictionary *how = @{
            @"developer": CLDL(@"Выдаётся разработчикам SkyTok."),
            @"supporter": CLDL(@"За донат от 200 ₽. Вместе с ним рамка «Ангельское свечение»."),
            @"bughunter": CLDL(@"Найди баг и пришли его через «Отчёт для разработчика». Серьёзный баг или много мелких дают второй уровень."),
            @"manager": CLDL(@"Модераторам телеграм-канала и чата SkyTok."),
            @"idea": CLDL(@"Предложи идею: если её сделают в SkyTok, значок твой."),
            @"media": CLDL(@"Расскажи о SkyTok: видео, реклама, посты про мод."),
            @"helper": CLDL(@"За помощь в разработке мода."),
            @"skyid": CLDL(@"Привяжи аккаунт TikTok к SkyID: единый аккаунт для сервисов Sky, значок выдаётся сразу после привязки."),
        };
        NSArray *earnable = CLDSkyIDSupported() ? @[@"developer", @"supporter", @"skyid", @"bughunter", @"manager", @"idea", @"media", @"helper"]
                                                : @[@"developer", @"supporter", @"bughunter", @"manager", @"idea", @"media", @"helper"];
        NSMutableArray *get = [NSMutableArray array];
        for (NSString *bid in earnable) {
            CLDBadgeDef *d = [CLDRegistry.shared badgeForID:bid];
            if (!d) continue;
            BOOL has = [mine containsObject:bid];
            NSString *sym = [d.symbol hasPrefix:@"cld:"] ? @"star.fill" : (d.symbol ?: @"star.fill");
            if (has || ([bid isEqualToString:@"skyid"] && CLDSkyIDLinked())) sym = @"checkmark";   // 22.12: the check is the row's picture
            NSString *sub = has ? [CLDL(@"уже есть · ") stringByAppendingString:how[bid] ?: d.desc ?: @""] : (how[bid] ?: d.desc ?: @"");
            if ([bid isEqualToString:@"skyid"] && !has) {   // the reference's card: «Привязать к …» right here
                // 20.12: SkyStore's accounts moved to SkyID are linked without the badge (it comes from a link request only)
                if (CLDSkyIDLinked()) sub = [CLDL(@"уже привязано · ") stringByAppendingString:sub];
                [get addObject:[self linkRow:sym title:d.title subtitle:sub tap:^{ CLDSkyIDOpen(ws, ^{ [ws rebuild]; }); }]];
                continue;
            }
            [get addObject:[self linkRow:sym title:d.title subtitle:sub tap:^{ [CLDBadgeCard showBadges:@[d] startingAt:0]; }]];
        }
        if (get.count) {
            if (!myDefs.count && !CLDMd()) [self.stack addArrangedSubview:[self sectionLabel:CLDL(@"У тебя пока нет значков. Как их получить")]];
            [self addSection:CLDL(@"Мои бейджи") rows:get];
        }
    }

    // Оформление
    if ([self wants:CLDL(@"Оформление") lent:@[@"Вкладка «Музыка»", @"Видео под таббаром"]]) [self addSection:CLDL(@"Оформление") rows:[self spliceThemeRows:@[
        [self groupRow:CLDL(@"Язык")],
        [self valueRow:@"globe" title:CLDL(@"Язык") value:[self languageName] tap:^{
            NSArray *codes = @[@"auto", @"en", @"ru", @"uk", @"be", @"kk"];
            NSString *cur = [CLDSettings.shared objectForKey:@"app.language"];
            NSUInteger at = [cur isKindOfClass:NSString.class] ? [codes indexOfObject:cur] : NSNotFound;
            [CLDSheet showOptionsFrom:ws title:CLDL(@"Язык") options:@[CLDL(@"Как в TikTok"), @"English", @"Русский", @"Українська", @"Беларуская", @"Қазақша"] swatches:nil
                             selected:at == NSNotFound ? 0 : (NSInteger)at onPick:^(NSInteger i) {
                [CLDSettings.shared setObject:codes[(NSUInteger)i] forKey:@"app.language"];
                ws.title = ws.page ? [ws tileNameFor:ws.page] : CLDL(@"Настройки мода");
                ws.search.placeholder = CLDL(@"Поиск функций");
                [ws rebuild];
            }];
        }],
        [self groupRow:CLDL(@"Дизайн-система")],
        // 2.1.31 (owner: «у выбора дизайн-системы как в маргиТ: 3 дизайн-системы, мелкие их превью, нажатием выбираешь»)
        [self designTilesRow],
        // 20.12 (owner, Saved 332786: «удали обычные акценты, сделай там пресеты цветов как и в маргите, но классический наш
        // синий должен быть»): the accent comes with a ready theme (the «Тема» card below) or as the «Акцент» colour there
        [self groupRow:CLDL(@"Акцент")],
        [self sliderRow:@"dial.medium" title:CLDL(@"Насыщенность") min:0 max:200 step:10 value:[CLDTheme accentSaturation] * 100
                              format:^NSString *(float v) { return [NSString stringWithFormat:@"%.0f%%", v]; }
                            onChange:^(float v) {
                [CLDSettings.shared setObject:@(v / 100.0) forKey:@"accent.saturation"];
                [ws recolour];
            }],
        // 2.1.19 (owner: «если вырублен акцент к лайку — то и к этой анимации он должен быть вырублен»)
        [self toggleRow:@"heart" title:CLDL(@"Лайк в цвет акцента") subtitle:CLDL(@"кнопка лайка и его анимации в тонах акцента") key:@"like.accent"],
        // 2.1.19 (owner: «верни переключатель «цвет акцента на все фоны»»)
        [self accentSurfacesRow],
        (CLDRowView *)(id)@"<theme>",   // 19.12: the reference's «Тема» card (themeRows) goes here
        [self groupRow:CLDL(@"Вид")],
        [self toggleRow:@"dock.rectangle" title:CLDL(@"Новый таббар")
               subtitle:CLDL(@"панель Material 3 с подписями и своей подложкой · после перезапуска") key:@"feature.m3TabBar"],
        // 22.12 (owner: «старый можно вернуть отдельным переключателем»)
        [self toggleRow:@"capsule" title:CLDL(@"Таббар-капсула")
               subtitle:CLDL(@"прежняя плавающая капсула вместо панели · после перезапуска") key:@"tabbar.m3Capsule"],
        [self toggleRow:@"music.note.house" title:CLDL(@"Вкладка «Музыка»")
               subtitle:CLDL(@"вместо «Друзей» в нижней панели") key:@"tabbar.musicSecond"],
        [self toggleRow:@"rectangle.bottomhalf.filled" title:CLDL(@"Видео под таббаром")
               subtitle:CLDL(@"лента на весь экран, без полосы под таббаром · после перезапуска") key:@"feed.fullScreen"],
        [self valueRow:@"plus.app" title:CLDL(@"Кнопка «+»") value:[self plusModeName] tap:^{
            NSMutableArray *pics = [NSMutableArray array];
            for (NSInteger m = 0; m < 4; m++) [pics addObject:[ws plusPreviewImage:m]];
            [CLDSheet showOptionsFrom:ws title:CLDL(@"Кнопка «+»") options:[ws plusModeNames] images:pics
                             selected:[CLDSettings.shared integerForKey:@"tabbar.plus"] onPick:^(NSInteger i) {
                [CLDSettings.shared setInteger:i forKey:@"tabbar.plus"];
                [ws rebuild];
            }];
        }],
        // 2.1.10 (owner: «переливающийся градиент ников» and «частицы по бейджам»): how everyone else's nicknames look here.
    ]]];

    // 2.1.32 (owner: «расположи разделы и функции грамотно, в маргиТ подсмотри»): the reference's categories — Оформление,
    // Профиль, Лента и видео, Чаты, Приватность, Огонёк, Смифно; small groups stay inside them, big ones are subsections.
    // 20.12 (owner, Saved 332519–332540 «SkyID»; «интерфейс SkyID 1в1, но с нашей палитрой»): as in the reference, a card
    // of one row at the head of «Профиль» — the SkyID's name and @username, or «Привязать к SkyID»; it opens the SkyID site.
    // Nothing of it until the server answers SkyID's status.
    CLDSkyIDRefresh(NO, ^{ [ws rebuildAfterEntrance]; });
    CLDSkyIDOnReturn(^{ [ws rebuild]; });
    if (CLDSkyIDSupported()) [self addSection:CLDL(@"Профиль") rows:@[[self skyIDRow]]];
    // 23.12 (owner, photo 336512: «убери лишние функции»): «Музыка» and the switch of the player on a sound's page are gone from
    // here. The music opens from its tab and from the profile's «Музыка» capsule; the player stays as it was set.
    NSArray<CLDRowView *> *ids = CLDLg() ? [self mdOwnRows:@"ids"] : @[];   // 24.12: Material 3 has them by its plan
    if ([self wants:CLDL(@"Профиль")]) [self addSection:CLDL(@"Профиль") rows:[[@[
        [self groupRow:CLDL(@"Капсулы")],
        [self linkRow:@"arrow.up.arrow.down" title:CLDL(@"Порядок капсул") subtitle:CLDL(@"или зажми капсулу в своём профиле; видят все") tap:^{ CLDCapsReorderOpen(ws); }],
        [self groupRow:CLDLg() ? CLDL(@"Аккаунт") : CLDL(@"SkyStore")],
    ] arrayByAddingObjectsFromArray:ids] arrayByAddingObject:
        [self linkRow:@"number.square" title:CLDL(@"Войти по коду") subtitle:CLDL(@"если SkyStore не открыл SkyTok сам") tap:^{ CLDAccLoginByCode(ws); }]]];
    // 18.12 (photo 14): the profile's picture first, the switch of the new look right under it, with (i)
    CLDRowView *lookRow = [self toggleRow:@"square.grid.3x3.fill" title:CLDL(@"Новый вид профиля")
                                 subtitle:CLDL(@"плашки, кнопки-капсулы, аватарка слева от ника") key:@"feature.m3Profile"];
    lookRow.detail = CLDL(@"Шапка профиля как на картинке выше: аватарка сбоку от ника, кнопки «Изменить» и «Поделиться» капсулами, описание и ссылка на общей карточке, трек профиля отдельной строкой. Меняет только то, как профили выглядят у тебя в приложении.");
    if ([self wants:CLDL(@"Профиль")]) [self addSection:CLDL(@"Профиль") rows:@[
        [self groupRow:CLDL(@"Вид профиля")],
        // 2.1.10 (owner, photo 2): plates under the counters and the bio, capsule buttons; 20.12: the avatar on the left only
        lookRow,
    ]];

    // Лента и видео
    if ([self wants:CLDL(@"Лента и видео") lent:@[@"Волна в перемотке"]]) [self addSection:CLDL(@"Лента и видео") rows:@[
        [self groupRow:CLDL(@"Видео")],
        // 2.1.19 (owner: «в настройках скачивания видео без водяного знака можно выбрать битрейт, фпс, разрешение»).
        [self fn:[self toggleRow:@"arrow.down.circle" title:CLDL(@"Загрузки") subtitle:CLDL(@"Поделиться → Скачать: видео или аудио") key:kFlagDownloads]
             key:kFlagDownloads options:@[
            [self groupRow:CLDL(@"Качество видео")],
            // 2.1.24 (owner: «например, битрейт выбор прямо без отдельного окна»): chosen right in the list
            [self choiceRow:@"rectangle.expand.vertical" title:CLDL(@"Разрешение") key:@"download.res" labels:@[CLDL(@"Макс."), @"1080p", @"720p", @"540p"]],
            [self choiceRow:@"speedometer" title:CLDL(@"Частота кадров") key:@"download.fps" labels:@[CLDL(@"Как в видео"), @"60", @"30"]],
            [self choiceRow:@"gauge.with.dots.needle.50percent" title:CLDL(@"Битрейт") key:@"download.bitrate" labels:@[CLDL(@"Макс."), CLDL(@"Средний"), CLDL(@"Экономный")]],
        ]],
        [self toggleRow:@"rays" title:CLDL(@"Ambient-режим") subtitle:CLDL(@"поля вокруг видео светятся его цветами") key:@"video.ambient"],
        // 2.1.6 (owner: «анти-HDR: HDR-видео показывается как обычное, без бешеной яркости»).
        [self toggleRow:@"arrow.up.left.and.arrow.down.right" title:CLDL(@"Видео на весь экран") subtitle:CLDL(@"без полос, края немного обрезаются") key:@"feature.fillVideo"],
        [self toggleRow:@"sun.max.trianglebadge.exclamationmark" title:CLDL(@"Анти-HDR") subtitle:CLDL(@"HDR-видео как обычные, без слепящей яркости") key:@"video.antiHDR"],
        // 22.12 (owner: «функцию спонсор блок полностью переделай… возьми его, и его настройки с маргита полностью»): the
        // reference's section «Реклама в видео» — its picture, the main switch and, under it, its four
        [self fn:[self toggleRow:@"forward.fill" title:CLDL(@"Спонсор-блок")
                        subtitle:CLDL(@"Куски, где автор что-то рекламирует, пропускаются сами, а вернуться можно кнопкой «Вернуть». Рекламу в роликах отмечает небесный.")
                             key:@"sponsor.skip"]
             key:@"sponsor.skip" options:[self sponsorOptions]],
        [self fn:[self toggleRow:@"clock.badge" title:CLDL(@"Дата и регион") subtitle:CLDL(@"у ника автора: «🇫🇮 21 час», по нажатию — подробно") key:@"feature.videoMeta"]
             key:@"feature.videoMeta" options:@[
            // 2.1.1 (owner): the date itself, «дд.мм.гг», instead of «сколько назад».
            [self groupRow:CLDL(@"Формат даты")],
            [self valueRow:@"calendar.badge.clock" title:CLDL(@"Формат даты")
                     value:[CLDSettings.shared integerForKey:@"videoMeta.format"] == 1 ? CLDL(@"дд.мм.гг") : CLDL(@"сколько назад") tap:^{
                [CLDSheet showOptionsFrom:ws title:CLDL(@"Формат даты") options:@[CLDL(@"Сколько назад · «21 час», после недели — дата"), CLDL(@"Дата · «21.11.26»")]
                                 swatches:nil selected:[CLDSettings.shared integerForKey:@"videoMeta.format"] == 1 ? 1 : 0 onPick:^(NSInteger i) {
                    [CLDSettings.shared setInteger:i forKey:@"videoMeta.format"];
                    [CLDSettings.shared setBool:YES forKey:@"feature.videoMeta"];
                    [ws rebuild];
                }];
            }],
        ]],
        [self toggleRow:@"calendar" title:CLDL(@"Точные даты") subtitle:CLDL(@"истории и репосты: «12 нояб., 14:35» вместо «2 дня назад»") key:@"feature.exactDates"],
        // 18.12 (owner, kit 9/9): the shared history behind «Статистика видео» (a tap on the date under a video)
        [self toggleRow:@"chart.xyaxis.line" title:CLDL(@"Статистика для всех") subtitle:CLDL(@"просмотры идут в общий график «Динамика», анонимно") key:@"vstats.share"],
        // 2.1.4 (owner's list 22.11).
        // 2.1.89 (owner: «добавь возможность вырубить волну - перемотку»).
        [self toggleRow:@"water.waves" title:CLDL(@"Волна в перемотке") subtitle:CLDL(@"полоса перемотки волной в цвет акцента") key:@"feature.seekWave"],
        // 22.12 (owner: «вибрация под музыку… из эталона»): the reference's two ways to hear the beat and three strengths
        [self fn:[self toggleRow:@"waveform.path" title:CLDL(@"Вибрация в такт") subtitle:CLDL(@"телефон отбивает бит звука видео") key:@"vibe.beat"]
             key:@"vibe.beat" options:@[
            [self choiceRow:@"waveform" title:CLDL(@"Что слушать") key:@"vibe.beatMode" labels:@[CLDL(@"Басы"), CLDL(@"Весь ритм")]],
            [self choiceRow:@"dial.medium" title:CLDL(@"Сила") key:@"vibe.beatPower" labels:@[CLDL(@"Слабо"), CLDL(@"Средне"), CLDL(@"Сильно")]],
        ]],
        [self toggleRow:@"info.circle" title:CLDL(@"Описание по ⓘ") subtitle:CLDL(@"описание видео скрыто, открывается по ⓘ") key:@"feature.descInfo"],
        // «Офлайн-видео» убран из меню (0.54): выбор теперь в самом экране TikTok «Видео офлайн»
        // (прокрути ниже вариантов TikTok — там карточка SkyTok).
        [self groupRow:CLDL(@"Лента")],
        // 2.1.69 (owner: «удали функцию анимация листания, полностью»): the row and the feature are gone.
        // 2.1.73 (owner: «сделай функцию «показывать полные числа»: вместо 13 тыс. будет 13087»)
        [self toggleRow:@"number.circle" title:CLDL(@"Полные числа") subtitle:CLDL(@"13087 вместо «13 тыс.» в ленте и профилях") key:@"feature.fullNumbers"],
        [self toggleRow:@"dot.radiowaves.left.and.right" title:CLDL(@"Без LIVE") subtitle:CLDL(@"прямые эфиры не попадают в ленту") key:@"feature.hideLive"],
        [self toggleRow:@"cpu" title:CLDL(@"Без ИИ-видео") subtitle:CLDL(@"созданные ИИ — по метке TikTok") key:@"feature.hideAI"],
        // 2.1.93 (owner: «дата и регион с эталона полностью, и её переключатели»): the reference's «Фильтр по дате».
        [self valueRow:@"clock.arrow.circlepath" title:CLDL(@"Фильтр по дате") value:[self maxAgeName:[CLDSettings.shared integerForKey:@"feed.maxAgeHours"]] tap:^{
            NSArray<NSNumber *> *hours = @[@0, @6, @12, @24, @48, @72, @120, @168];
            NSMutableArray *names = [NSMutableArray array];
            for (NSNumber *h in hours) [names addObject:[ws maxAgeName:h.integerValue]];
            NSUInteger sel = [hours indexOfObject:@([CLDSettings.shared integerForKey:@"feed.maxAgeHours"])];
            [CLDSheet showOptionsFrom:ws title:CLDL(@"Видео старше не попадают в ленту; свои, эфиры и реклама остаются") options:names swatches:nil
                             selected:sel == NSNotFound ? 0 : (NSInteger)sel onPick:^(NSInteger i) {
                [CLDSettings.shared setInteger:hours[(NSUInteger)i].integerValue forKey:@"feed.maxAgeHours"];
                [ws rebuild];
            }];
        }],
        [self fn:[self toggleRow:@"number" title:CLDL(@"Фильтр хэштегов") subtitle:CLDL(@"видео с этими хэштегами не попадают в ленту") key:@"feature.hashtagFilter"]
             key:@"feature.hashtagFilter" options:@[
            [self groupRow:CLDL(@"Хэштеги")],
            [self valueRow:@"list.bullet" title:CLDL(@"Хэштеги") value:[self hashtagsSummary] tap:^{ [ws editHashtags]; }],
        ]],
        // 2.1.4 (owner: «чёрный список и фильтры»; «без повторов в ленте»).
        [self valueRow:@"person.crop.circle.badge.xmark" title:CLDL(@"Скрытые авторы") value:[self handlesSummary:@"feed.blockedAuthors"]
                   tap:^{ [ws editHandles:@"feed.blockedAuthors" title:CLDL(@"Скрытые авторы через пробел")]; }],
        [self toggleRow:@"square.stack" title:CLDL(@"Без подборок") subtitle:CLDL(@"видео из подборок не попадают в ленту") key:@"feed.hideMixes"],
    ]];
    {   // 2.1.57 (owner: «все функции Material 3 из эталона, например вкладка «Входящие»»)
        CLDRowView *im = [[CLDRowView alloc] initWithSymbol:@"tray.full" title:CLDL(@"Входящие в Material 3")
                                                   subtitle:CLDL(@"крупнее имена, время справа, кнопка «Новый чат»") trailing:CLDTrailingToggle];
        id v = [CLDSettings.shared objectForKey:@"inbox.m3"];
        im.on = !v || [v boolValue];
        im.onToggle = ^(BOOL on) { [CLDSettings.shared setBoolFromTouch:on forKey:@"inbox.m3"]; };
        // 2.1.132 (the designer's «Чаты»): the picture, then the four kinds of «Активность» as tiles — lit while they come
        NSArray<CLDRowView *> *mine = @[
            [self tilesRow:@[
                [self quickToggle:@"heart.fill" title:CLDL(@"Лайки") key:@"!notices.hideLikes" info:CLDL(@"Уведомления о лайках в «Активности». Выключи — они перестанут показываться.")],
                [self quickToggle:@"bubble.left.fill" title:CLDL(@"Комментарии") key:@"!notices.hideComments" info:CLDL(@"Уведомления о комментариях и ответах в «Активности».")],
                [self quickToggle:@"person.fill.badge.plus" title:CLDL(@"Подписчики") key:@"!notices.hideFollows" info:CLDL(@"Уведомления о новых подписчиках в «Активности».")],
                [self quickToggle:@"at" title:CLDL(@"Отметки") key:@"!notices.hideMentions" info:CLDL(@"Уведомления об упоминаниях и отметках в «Активности».")],
            ]],
            im,
        ];
        // 24.12: Liquid Glass has the group the home's tile opens; TikTok's pushes and iOS's own settings join it further down
        if (CLDLg()) mine = @[[self groupRow:CLDL(@"Уведомления")], mine[0], [self groupRow:CLDL(@"Входящие")], im];
        [self addSection:CLDL(@"Чаты") rows:mine];
    }
    if ([self wants:CLDL(@"Чаты")]) [self addSection:CLDL(@"Чаты") rows:@[
        [self groupRow:CLDL(@"Комментарии")],
        // 2.1.127: «Полные комменты» is always on (CLDSettings.m)
        [self valueRow:@"photo.on.rectangle.angled" title:CLDL(@"Фон комментариев")
                 value:CLDCommentBGIsSet() ? CLDL(@"свой") : CLDL(@"нет") tap:^{ [ws pickCommentBackground]; }],
        [self toggleRow:@"face.smiling" title:CLDL(@"Круглые стикеры") subtitle:CLDL(@"стикеры и картинки в комментариях и чатах") key:@"stickers.round"],
        [self groupRow:CLDL(@"Входящие")],
        // 2.1.127: the four «Активность» filters moved into «Уведомления» → «Какие уведомления приходят» (tiles)
        [self toggleRow:@"person.3" title:CLDL(@"Без групп") subtitle:CLDL(@"групповые чаты не показываются во «Входящих»") key:@"inbox.hideGroups"],
        // 24.12 (Saved 337301: «сделай, чтобы эту кнопку можно было убрать»; 337311: «мысли»)
        [self toggleRow:@"square.and.pencil" title:CLDL(@"Кнопка «Новый чат»") subtitle:CLDL(@"плавающая кнопка внизу «Входящих»") key:@"inbox.newChat"],
        [self toggleRow:@"bubble.middle.bottom" title:CLDL(@"Скрывать «мысли»") subtitle:CLDL(@"облачка с текстом над аватарками") key:@"avatar.hideThoughts"],
        [self toggleRow:@"clock" title:CLDL(@"Точное время сообщений") subtitle:CLDL(@"под каждым сообщением в чате время до секунды") key:@"chat.exactTime"],
        [self linkRow:@"folder.badge.plus" title:CLDL(@"Новая папка чатов") subtitle:CLDL(@"чипом рядом с фильтрами «Входящих»")
                  tap:^{ CLDChatFolderCreate(ws); }],
        // 0.104 (owner): «Автопролистывание» removed for now (CLDFeedButtons.x, kAutoScrollRemoved).
    ]];
    {   // 2.1.54 (owner): TikTok's colour selfie light, for everyone
        CLDRowView *cf = [[CLDRowView alloc] initWithSymbol:@"camera.filters" title:CLDL(@"Цветная вспышка")
                                                   subtitle:CLDL(@"цветная подсветка для селфи в камере TikTok") trailing:CLDTrailingToggle];
        id v = [CLDSettings.shared objectForKey:@"camera.colorFlash"];
        cf.on = !v || [v boolValue];
        cf.onToggle = ^(BOOL on) { [CLDSettings.shared setBoolFromTouch:on forKey:@"camera.colorFlash"]; };
        // 2.1.78 (owner: «камера TikTok снимала в 60/120 fps, максимум сколько телефон выдать может»)
        CLDRowView *fps = [self toggleRow:@"speedometer" title:CLDL(@"Камера 60/120 к/с") subtitle:CLDL(@"столько кадров в секунду, сколько даёт телефон") key:@"camera.highFPS"];
        [self addSection:CLDL(@"Лента и видео") rows:@[ [self groupRow:CLDL(@"Камера")], cf, fps ]];
    }
    CLDRowView *burnRow = [self toggleRow:@"circle.lefthalf.filled" title:CLDL(@"Антивыгорание") subtitle:CLDL(@"кнопки и нижняя панель понемногу сдвигаются") key:kFlagOLED];
    if (CLDLg()) burnRow.detail = CLDL(@"Раз в 20 секунд кнопки и нижняя панель сдвигаются на пару точек, чтобы не оставить след на экране. Яркость не меняется.");
    if (CLDMd()) burnRow = [self fn:burnRow key:kFlagOLED options:@[]];   // 23.12 (frame 17): its page explains it with a picture
    if ([self wants:CLDL(@"Лента и видео") lent:@[@"Обложки"]]) [self addSection:CLDL(@"Лента и видео") rows:@[
        [self groupRow:CLDL(@"Обложки")],
        [self fn:[self toggleRow:@"rectangle.roundedtop" title:CLDL(@"Обложки") subtitle:CLDL(@"обложки видео в профилях и списках") key:@"feature.roundCovers"]
             key:@"feature.roundCovers" options:@[
            [self groupRow:CLDL(@"Скругление")],
            [self sliderRow:@"square.dashed" title:CLDL(@"Скругление") min:4 max:24 step:1 value:[self coverRadius]
                                  format:^NSString *(float v) { return [NSString stringWithFormat:@"%.0f pt", v]; }
                                onChange:^(float v) {
                    [CLDSettings.shared setObject:@(v) forKey:@"covers.radius"];
                    [CLDSettings.shared setBool:YES forKey:@"feature.roundCovers"];
                    [ws rebuild];
                }],
        ]],
        [self groupRow:CLDL(@"Экран")],
        // 20.12 (owner, Saved 332799 / 332991: «верни старое антивыгорание», «удали странный глаз»): the one switch of 2.1.168
        burnRow,
    ]];

    // Приватность (2.1.5: one section — the ghost first, then the passwords, data protection, unsent messages)
    BOOL lockSet = CLDLockIsSet();
    NSMutableArray *privRows = [NSMutableArray array];
    [privRows addObjectsFromArray:@[
        [self fn:[self toggleRow:@"eye.slash" title:CLDL(@"Призрак") subtitle:CLDL(@"скрывает прочтение, просмотры, «печатает» и «в сети»") key:@"feature.ghost"]
             key:@"feature.ghost" options:[@[
            // 0.83 (owner: «режим призрака расширенней — выбирать, на что он действует»): each kind apart.
            [self groupRow:CLDL(@"Что скрыть")]] arrayByAddingObjectsFromArray:CLDLg() ? [self ghostSwitches] : @[
            [self valueRow:@"slider.horizontal.3" title:CLDL(@"Что скрыть") value:[self ghostSummary] tap:^{ [ws pickGhostKinds]; }],
        ]]],
        [self valueRow:@"lock.fill" title:CLDL(@"Пароль на TikTok") value:lockSet ? CLDL(@"включён") : CLDL(@"нет") tap:^{ [ws editAppLock]; }],
        // 2.1.45 (owner): a chat's password is set from its long-press menu in «Входящие», no longer here
        [self toggleRow:@"hand.raised.fill" title:CLDL(@"Защита данных") subtitle:CLDL(@"TikTok не видит контакты, геопозицию и список приложений") key:@"privacy.protect"],
        [self toggleRow:@"trash.slash" title:CLDL(@"Отменённые сообщения") subtitle:CLDL(@"отменённые собеседником остаются в чате, полупрозрачные") key:@"feature.keepDeleted"],
    ]];
    // 2.1.48 (owner): the password can be opened with Face ID / Touch ID, when the phone has it
    if (lockSet && CLDLockBioAvailable()) [privRows insertObject:[self bioRow] atIndex:3];   // 2.1.132: after the picture
    // 2.1.48 (owner: «лог автоматически присылается на сервер … можно вырубить в приватности, по умолчанию включено»);
    // 2.1.54: in «Диагностика», asked once at the first start (CLDReportConsent.m)
    CLDRowView *reportsRow = nil;
    {
        CLDRowView *rep = [[CLDRowView alloc] initWithSymbol:@"ladybug" title:CLDL(@"Отчёты о сбоях")
                                                    subtitle:CLDL(@"вылеты, зависания и нехватка памяти тихо уходят разработчику") trailing:CLDTrailingToggle];
        id v = [CLDSettings.shared objectForKey:@"privacy.autoReports"];
        rep.on = v ? [v boolValue] : YES;   // 2.1.61: as CLDAutoReportsOn (on until «Не отправлять»)
        NSString *last = [CLDSettings.shared objectForKey:@"reports.last"];
        if ([last isKindOfClass:NSString.class] && last.length)
            rep.subtitleOverride = [NSString stringWithFormat:CLDL(@"последний отчёт: %@"), last];
        rep.onToggle = ^(BOOL on) { [CLDSettings.shared setObject:@(on) forKey:@"privacy.autoReports"]; [CLDSettings.shared setBool:YES forKey:@"reports.asked"]; };
        // 2.1.168 (owner: «каким образом отчёт я отправлю, если всё зависает полностью»): what to do when nothing takes a tap
        rep.detail = [@[CLDL(@"Когда SkyTok вылетает, зависает дольше полутора секунд, заметно тормозит или iOS предупреждает о нехватке памяти, мод отправляет короткий отчёт: версии, модель телефона, экран, расход памяти и последние строки журнала мода. Переписка и пароли в отчёт не попадают. Не больше 6 отчётов в день. Функция временная: её уберут, когда вылеты будут исправлены."),
                        CLDL(@"Когда экран не отвечает на нажатия, сделай два скриншота в течение 12 секунд. Мод сразу отправит отчёт о зависании: что было на экране, последние секунды работы и журнал. Сами скриншоты мод не читает и не отправляет. Телефон коротко вибрирует, когда отчёт ушёл.")] componentsJoinedByString:@"\n\n"];
        reportsRow = rep;
    }
    if ([self wants:CLDL(@"Приватность")]) [self addSection:CLDL(@"Приватность") rows:privRows];
    if (tgToggle) [self addSection:CLDL(@"Приватность") rows:@[ [self groupRow:CLDL(@"Telegram")], tgToggle ]];

    if (nickRow) {   // no badges: here (2.1.54: with the own gradient for those given one without a badge)
        CLDRowView *og = [self ownGradientRow];
        NSMutableArray *nr = [NSMutableArray arrayWithObjects:[self groupRow:CLDL(@"Ник")], nickRow, nil];
        if (og) [nr addObject:og];
        if (fontRow) [nr addObject:fontRow];   // 2.1.79: a font given by a promo code, with no badge
        [self addSection:CLDL(@"Оформление") rows:nr];
    }

    // 2.1.48 (owner): «частицы» — snow, leaves, rain or a picture of one's own falling in profiles and chats
    {
        NSArray *kinds = @[CLDL(@"Выкл"), CLDL(@"Снег"), CLDL(@"Листья"), CLDL(@"Дождь"), CLDL(@"Своя картинка")];
        NSArray *places = @[CLDL(@"Профиль и чаты"), CLDL(@"Профиль"), CLDL(@"Чаты"), CLDL(@"Везде")];
        NSInteger kind = MAX(0, MIN(4, [CLDSettings.shared integerForKey:@"particles.kind"])), where = MAX(0, MIN(3, [CLDSettings.shared integerForKey:@"particles.where"]));
        CLDRowView *pk = [self valueRow:@"snowflake" title:CLDL(@"Частицы") value:kinds[kind] tap:^{
            void (^pick)(NSInteger) = ^(NSInteger i) {
                if (i == 4) {
                    CLDPickPhoto(ws, ^(UIImage *img) {
                        if (!img) return;
                        CGFloat k = MIN(1.0, 64 / MAX(img.size.width, img.size.height));
                        UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat preferredFormat];
                        f.opaque = NO; f.scale = 1;
                        UIImage *small = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(img.size.width * k, img.size.height * k) format:f]
                                          imageWithActions:^(__unused UIGraphicsImageRendererContext *c) { [img drawInRect:CGRectMake(0, 0, img.size.width * k, img.size.height * k)]; }];
                        [UIImagePNGRepresentation(small) writeToURL:CLDParticleOwnURL() atomically:YES];
                        [CLDSettings.shared setInteger:4 forKey:@"particles.kind"];
                        [ws rebuild];
                    });
                    return;
                }
                [CLDSettings.shared setInteger:i forKey:@"particles.kind"];
                [ws rebuild];
            };
            if (CLDTheme.shared.design == CLDDesignNothing)   // 22.12 (Nothing mockup «эффект»)
                [CLDSheet showCardsFrom:ws title:CLDL(@"Частицы") images:CLDParticlePreviews() labels:kinds selected:kind onApply:pick];
            else [CLDSheet showOptionsFrom:ws title:CLDL(@"Частицы") options:kinds swatches:nil selected:kind onPick:pick];
        }];
        pk.detail = CLDL(@"Мелкие снежинки, листья, капли дождя или своя картинка плавно падают в профиле и в чатах. В режиме производительности выключены.");
        NSMutableArray *rows = [NSMutableArray arrayWithObjects:[self groupRow:CLDL(@"Частицы")], pk, nil];
        if (kind > 0) [rows addObject:[self valueRow:@"mappin.and.ellipse" title:CLDL(@"Где") value:places[where] tap:^{
            [CLDSheet showOptionsFrom:ws title:CLDL(@"Где падают частицы") options:places swatches:nil selected:where onPick:^(NSInteger i) {
                [CLDSettings.shared setInteger:i forKey:@"particles.where"];
                [ws rebuild];
            }];
        }]];
        if (!CLDDesignerLook()) [self addSection:CLDL(@"Оформление") rows:rows];   // Material 3 and Liquid Glass: in «Смифняфки» alone
    }

    // Анимация печати — 2.1.8 (owner: «анимация печати и скорость печати одна функция: нажимаешь «Анимация печати» и там
    // настраиваешь всё»): one row, its style and speed on its own page.
    if ([self wants:CLDL(@"Оформление")]) [self addSection:CLDL(@"Оформление") rows:@[
        [self fn:[self linkRow:@"character.cursor.ibeam" title:CLDL(@"Анимация печати")
                      subtitle:[NSString stringWithFormat:@"%@ · %.2g×", [self nameIn:[self typingNames] at:[CLDSettings.shared integerForKey:@"typing.style"]], [self typingSpeed]] tap:nil]
             key:nil options:@[
        [self valueRow:@"character.cursor.ibeam" title:CLDL(@"Стиль") value:[self nameIn:[self typingNames] at:[CLDSettings.shared integerForKey:@"typing.style"]] tap:^{
            [CLDSheet showOptionsFrom:ws title:CLDL(@"Анимация печати") options:[ws typingNames] swatches:nil
                             selected:[CLDSettings.shared integerForKey:@"typing.style"] onPick:^(NSInteger i) {
                [CLDSettings.shared setInteger:i forKey:@"typing.style"];
                [ws rebuild];
            }];
        }],
        [self sliderRow:@"speedometer" title:CLDL(@"Скорость") min:0.5 max:2.0 step:0.25 value:[self typingSpeed]
                              format:^NSString *(float v) { return [NSString stringWithFormat:@"%.2g×", v]; }
                            onChange:^(float v) { [CLDSettings.shared setObject:@(v) forKey:@"typing.speed"]; [ws rebuild]; }],
        // 2.1.9 (owner, video 3): the thick drop-like caret and the dust when text is deleted.
        [self valueRow:@"trash" title:CLDL(@"Удаление") value:[self nameIn:[self typingDeleteNames] at:[self typingDeleteMode]] tap:^{
            [CLDSheet showOptionsFrom:ws title:CLDL(@"Удаление текста") options:[ws typingDeleteNames] swatches:nil
                             selected:[ws typingDeleteMode] onPick:^(NSInteger i) {
                [CLDSettings.shared setInteger:i forKey:@"typing.delete"];
                [ws rebuild];
            }];
        }],
        [self toggleRow:@"character.cursor.ibeam" title:CLDL(@"Толстая каретка") subtitle:CLDL(@"широкая, плавно перетекает при наборе и мягко мигает") key:@"typing.caret"],
        ]],
    ]];

    // Регион
    if ([self wants:CLDL(@"Лента и видео")]) [self addSection:CLDL(@"Лента и видео") rows:@[
        [self groupRow:CLDL(@"Регион")],
        [self toggleRow:@"antenna.radiowaves.left.and.right" title:CLDL(@"Регион") subtitle:CLDL(@"регион TikTok, оператор и часовой пояс · после перезапуска") key:@"feature.regionSpoof"],
        [self valueRow:@"globe" title:CLDL(@"Страна") value:[self regionName] tap:^{ [ws pickCountry]; }],
    ]];

    // Огонёк (Streak 2, 0.90): only existing streaks; the boards are off (CLDStreakClosed → NO).
    CLDStreak *streak = CLDStreak.shared;
    if (CLDStreakClosed()) {
        if (!CLDFold(self.search.text ?: @"").length && !self.page) {
            if (!_tiles) _tiles = [NSMutableArray array];
            [_tiles addObject:CLDL(@"Огонёк")];
        }
    } else
    if ([self wants:CLDL(@"Огонёк")]) [self addSection:CLDL(@"Огонёк") rows:@[
        [self toggleRow:@"flame" title:CLDL(@"Автоогонёк") subtitle:CLDL(@"сразу, как огонёк ждёт твоё сообщение") key:@"feature.streak"],
        [self valueRow:@"person.2.wave.2" title:CLDL(@"Кому продлевать")
                 value:[NSString stringWithFormat:CLDL(@"%lu из %lu"), (unsigned long)streak.consentCount, (unsigned long)streak.liveUIDs.count]
                   tap:^{ [ws showStreakPeople]; }],
        // 0.90: Streak 2 — a daily time (its own schedule, with catch-up when the app opens later).
        // 2.1.1 (owner: «выбор времени отправки как iOS-таймер (барабан), а не скучный переключатель; вариант «Любое
        // время»»): a wheel picker sheet with «Любое время» on top.
        [self valueRow:@"clock" title:CLDL(@"Время продления")
                 value:streak.anyTime ? CLDL(@"любое время") : [NSString stringWithFormat:@"%02ld:%02ld", (long)streak.scheduledHour, (long)streak.scheduledMinute] tap:^{
            [CLDTimeWheel showFrom:ws done:^{ [ws rebuild]; }];
        }],
        // 0.106 (owner: «добавь возможность свои стикеры для продления ставить»): text or one of your own stickers.
        [self valueRow:@"face.smiling.inverse" title:CLDL(@"Что отправлять") value:[self streakContentName] tap:^{ [ws pickStreakContent]; }],
        // 2.1.65 (owner: «автопрокачка огонька: все задания огонька выполняются автоматически; мод сам отправляет друзьям разные
        // сообщения, если функция включена»): only to the people in «Кому продлевать», only where a streak already runs
        ({
            CLDRowView *lv = [self toggleRow:@"chart.line.uptrend.xyaxis" title:CLDL(@"Автопрокачка огонька") subtitle:CLDL(@"сам выполняет задания питомца на сегодня") key:@"streak.levelUp"];
            lv.detail = CLDL(@"Раз в день мод смотрит задания питомца огонька у каждого, кто отмечен в «Кому продлевать» и с кем уже идёт огонёк, и выполняет со своей стороны то, что может: сообщение и стикер. Задания с видео, фото или голосом остаются тебе (они видны в журнале). Другим людям ничего не уходит.");
            lv;
        }),
        // 2.1.48 (owner: «в авто огоньке убери надпись «текст»: текст вписываешь, когда выбираешь вместо стикеров текст»): the text
        // is typed in the picker, on its «Аа» tile.
        // 0.98 (owner): a short test message to everyone with a streak — asks first, then one by one.
        [self linkRow:@"paperplane" title:CLDL(@"Тест отправки") subtitle:CLDL(@"всем, с кем огонёк — проверить, что продление работает")
                  tap:^{ [CLDStreak.shared sendTestMessageFrom:ws]; }],
        // 0.91: journal + the log collector in one place (owner: «добавь собиратель логов»).
        [self valueRow:@"list.bullet.rectangle" title:CLDL(@"Журнал и логи")
                 value:[NSString stringWithFormat:@"%lu", (unsigned long)streak.journalLines.count]
                   tap:^{ [ws showStreakJournal]; }],
    ]];

    // Аватар
    // 2.1.6: «Форма аватара» is a function with its own page (the shape, banners, the spin); the frame stays a row of
    // the section. The outline colour row is gone with the outline itself (removed in 2.1.4).
    if ([self wants:CLDL(@"Профиль") lent:@[@"Форма аватара"]]) [self addSection:CLDL(@"Профиль") rows:@[
        [self groupRow:CLDL(@"Аватар")],
        [self avatarPreviewRow],
        [self fn:[self toggleRow:@"person.crop.circle" title:CLDL(@"Форма аватара") subtitle:CLDL(@"у всех аватарок — только на этом устройстве") key:kFlagAvatarShape]
             key:kFlagAvatarShape options:@[
            [self groupRow:CLDL(@"Форма")],
            [self shapeTilesRow],
            [self groupRow:CLDL(@"Вращение")],
            [self toggleRow:@"arrow.triangle.2.circlepath" title:CLDL(@"Вращение формы") subtitle:CLDL(@"крутится форма и кольцо истории, не сама картинка") key:@"avatar.spin"],
            [self sliderRow:@"speedometer" title:CLDL(@"Скорость вращения") min:2 max:30 step:1 value:(float)[self spinSeconds]
                                  format:^NSString *(float v) { return [NSString stringWithFormat:CLDL(@"%.0f с"), v]; }
                                onChange:^(float v) { [CLDSettings.shared setObject:@(v) forKey:@"avatar.spinSpeed"]; [ws rebuild]; }],
        ]],
        // 2.1.4 (owner): old frames and the outline are gone; a frame is given through the bot / admin panel.
        // 2.1.6 (owner: «когда выбираешь рамку… должна быть надпись «у вас нету рамок», а если есть — выбираешь нужную»).
        // 2.1.48: every frame the account holds (the bot / admin panel give them), one to wear or none
        [self valueRow:@"sparkles" title:CLDL(@"Рамка") value:CLDFrameTitle([CLDRegistry.shared frameIDForUID:[CLDRegistry.shared currentUID]]) tap:^{
            CLDPickMyFrame(ws, ^{ [ws rebuild]; });
        }],
    ]];

    // Иконка приложения
    if ([self wants:CLDL(@"Оформление")]) {
        NSMutableArray<CLDRowView *> *icons = [NSMutableArray arrayWithObject:[self groupRow:CLDL(@"Иконка приложения")]];
        if (CLDLg()) [icons addObjectsFromArray:[self mdOwnRows:@"iconnow"]];
        [icons addObject:[self iconTilesRow]];
        [icons addObject:[self linkRow:@"photo.on.rectangle" title:CLDL(@"Своё изображение") subtitle:CLDL(@"ярлык на экран «Домой» с твоей картинкой")
                                   tap:^{ [ws pickCustomIconImage]; }]];
        if (CLDLg()) [icons addObjectsFromArray:[self mdOwnRows:@"iconback"]];
        [self addSection:CLDL(@"Оформление") rows:icons];
    }

    // Шрифт — выбор семейства/размера сам включает глобальный шрифт.
    if ([self wants:CLDL(@"Оформление")]) [self addSection:CLDL(@"Оформление") rows:@[
        [self groupRow:CLDL(@"Шрифт")],
        [self fontToggleRow],
        [self fontTilesRow],
        [self sliderRow:@"textformat.size" title:CLDL(@"Размер") min:80 max:150 step:5 value:[self fontScalePct]
                              format:^NSString *(float v) { return [NSString stringWithFormat:@"%.0f%%", v]; }
                            onChange:^(float v) {
                // Only save: a restart prompt presented from this closing sheet raced its
                // dismissal. The «Перезагрузить» row applies it.
                [CLDSettings.shared setInteger:lroundf(v) forKey:@"font.scalePct"];
                [CLDSettings.shared setBool:YES forKey:kFlagGlobalFont];
            }],
        [self sliderRow:@"text.bubble" title:CLDL(@"Размер в комментариях") min:80 max:150 step:5 value:[self commentScalePct]
                              format:^NSString *(float v) { return [NSString stringWithFormat:@"%.0f%%", v]; }
                            onChange:^(float v) { [CLDSettings.shared setInteger:lroundf(v) forKey:@"comments.scalePct"]; }],
        [self valueRow:@"face.smiling" title:CLDL(@"Шрифт эмодзи") value:[self emojiName] tap:^{ [ws pickEmojiFont]; }],
        [self linkRow:@"square.and.arrow.down" title:CLDL(@"Импорт шрифта") subtitle:CLDL(@".ttf / .otf из Файлов")
                  tap:^{ [ws importFont]; }],
        [self linkRow:@"arrow.clockwise" title:CLDL(@"Перезагрузить") subtitle:CLDL(@"закрыть TikTok, чтобы применить шрифт")
                  tap:^{ [ws relaunchApp]; }],
    ]];

    CLDRowView *pro = [self toggleRow:@"speedometer" title:CLDL(@"ProMotion · 120 Гц") subtitle:CLDL(@"принудительно 120 кадров в секунду · после перезапуска") key:@"fun.proMotion"];
    CLDRowView *dots = [self toggleRow:@"car.fill" title:CLDL(@"Против укачивания") subtitle:CLDL(@"точки по краям двигаются вместе с машиной") key:@"fun.motionCues"];
    // 0.93 (owner: «скрытие интерфейса: Tako, разделы верхнего таббара, не ломая интерфейс; превью с анимацией»).
    CLDRowView *takoRow = [self toggleRow:@"sparkle.magnifyingglass" title:CLDL(@"Скрыть Tako") subtitle:CLDL(@"ИИ-помощник в ленте, поиске, комментариях и «Входящих»") key:@"hide.tako"];
    takoRow.preview = CLDTakoPreview();
    NSArray *hiddenTabs = [CLDSettings.shared objectForKey:@"hide.topTabs"];
    NSUInteger nHidden = [hiddenTabs isKindOfClass:NSArray.class] ? hiddenTabs.count : 0;
    CLDRowView *tabsRow = [self valueRow:@"rectangle.split.3x1" title:CLDL(@"Вкладки сверху")
                                   value:nHidden ? [NSString stringWithFormat:CLDL(@"скрыто %lu"), (unsigned long)nHidden] : CLDL(@"все")
                                     tap:^{ [ws showTopTabsPicker]; }];
    tabsRow.preview = CLDTopTabsPreview();
    CLDRowView *newTabs = [self toggleRow:@"capsule" title:CLDL(@"Новые вкладки сверху") subtitle:CLDL(@"вкладки ленты на капсуле с бегущей подсветкой") key:@"topTabs.new"];
    if ([self wants:CLDL(@"Оформление") lent:@[@"Вкладки сверху", @"Скрыть Tako"]]) [self addSection:CLDL(@"Оформление") rows:@[ [self groupRow:CLDL(@"Скрытие интерфейса")], takoRow, tabsRow, newTabs ]];

    // 2.1.1 (owner): the «Анимации» section is gone; one switch is left — «Желейные кнопки» (in «Развлечения»).
    CLDRowView *fxPress = [self toggleRow:@"hand.tap" title:CLDL(@"Желейные кнопки") subtitle:CLDL(@"любая кнопка мягко пружинит, как желе") key:@"fx.press"];
    fxPress.preview = CLDMotionFXPreview(0);

    CLDRowView *screamToggle = [self toggleRow:@"exclamationmark.triangle.fill" title:CLDL(@"Скримеры")
                                      subtitle:CLDL(@"в случайный момент на весь экран выскакивает коната с громким звуком") key:@"fun.screamer"];
    // 2.1.22 (owner: «там фотки скримера и аварийки убери»): no picture in the row.
    CLDRowView *screamRow = [self fn:screamToggle key:@"fun.screamer" options:@[
        [self groupRow:CLDL(@"Скримеры")],
        [self linkRow:@"play.circle" title:CLDL(@"Показать сейчас") subtitle:CLDL(@"предпросмотр: так он и выскочит") tap:^{ CLDScreamerShowNow(); }],
        [self linkRow:@"photo" title:CLDL(@"Своя картинка") subtitle:CLDScreamerHasImage() ? CLDL(@"своя") : CLDL(@"коната")
                  tap:^{ CLDPickPhoto(ws, ^(UIImage *img) { if (img) CLDScreamerSaveImage(img); [ws rebuild]; }); }],
        [self linkRow:@"speaker.wave.3" title:CLDL(@"Свой звук") subtitle:CLDScreamerHasSound() ? CLDL(@"свой") : CLDL(@"звук конаты")
                  tap:^{ CLDScreamerPickSound(ws, ^(__unused NSString *st) { [ws rebuild]; }); }],
        [self linkRow:@"arrow.counterclockwise" title:CLDL(@"Вернуть конату") subtitle:CLDL(@"картинка и звук по умолчанию")
                  tap:^{ CLDScreamerReset(); [ws rebuild]; }],
    ]];

    // 2.1.20 (owner: «добавь функцию аварийки … с другим фото, там две вариации, белая тема / чёрная тема»)
    CLDRowView *alarmToggle = [self toggleRow:@"light.beacon.max.fill" title:CLDL(@"Аварийка")
                                     subtitle:CLDL(@"раз в пару минут посреди экрана «экстренное обновление», крестик через 5 секунд") key:@"fun.avariyka"];
    CLDRowView *alarmRow = [self fn:alarmToggle key:@"fun.avariyka" options:@[
        [self groupRow:CLDL(@"Аварийка")],
        [self linkRow:@"play.circle" title:CLDL(@"Показать сейчас") subtitle:CLDL(@"предпросмотр: так она и выскочит") tap:^{
            [ws dismissViewControllerAnimated:YES completion:^{ CLDAvariykaShowNow(); }];
        }],
    ]];

    // 2.1.48 (owner: «добавь частицы: снег, листья, дождь, своя картинка, которые плавно падают в профиле/чатах»)
    NSArray *particleKinds = @[CLDL(@"Выкл"), CLDL(@"Снег"), CLDL(@"Листья"), CLDL(@"Дождь"), CLDL(@"Своя картинка")];
    NSInteger particleAt = MAX(0, MIN(4, [CLDSettings.shared integerForKey:@"particles.kind"]));
    CLDRowView *particlesRow = [self valueRow:@"snowflake" title:CLDL(@"Частицы") value:particleKinds[(NSUInteger)particleAt] tap:^{
        void (^pick)(NSInteger) = ^(NSInteger i) {
            void (^set)(void) = ^{ [CLDSettings.shared setInteger:i forKey:@"particles.kind"]; [ws rebuild]; };
            if (i == 4) CLDPickPhoto(ws, ^(UIImage *img) { if (img) CLDParticleSaveImage(img); if (img || CLDParticleHasOwn()) set(); });
            else set();
        };
        if (CLDTheme.shared.design == CLDDesignNothing)   // 22.12 (Nothing mockup «эффект»): pictures of the fall
            [CLDSheet showCardsFrom:ws title:CLDL(@"Частицы") images:CLDParticlePreviews() labels:particleKinds selected:particleAt onApply:pick];
        else [CLDSheet showOptionsFrom:ws title:CLDL(@"Частицы") options:particleKinds swatches:nil selected:particleAt onPick:pick];
    }];
    if (particleAt) {   // 2.1.54: «Везде», the density and the speed
        CLDSegments *where = [[CLDSegments alloc] initWithLabels:@[CLDL(@"Профиль и чаты"), CLDL(@"Профиль"), CLDL(@"Чаты"), CLDL(@"Везде")]
                                                          chosen:MAX(0, MIN(3, [CLDSettings.shared integerForKey:@"particles.where"]))];
        where.onPick = ^(NSInteger i) { [CLDSettings.shared setInteger:i forKey:@"particles.where"]; };
        particlesRow.below = [[CLDTuneBox alloc] initWithChoice:where sliders:@[
            @[CLDL(@"Плотность"), @"particles.density", @0.25, @3, @"×%.2f"],
            @[CLDL(@"Скорость"), @"particles.speed", @0.3, @3, @"×%.2f"],
        ]];
    }

    // 2.1.22 (owner: «переименуй его в Смифно, убери смайлики; какого хуя антиукачивание в смехуятинке, моушен блюр тоже не
    // там должен быть, удалить репосты, анимация лайка, про моушен, желейные кнопки»): only the jokes stay in «Смифно»; the
    // motion settings go to «Оформление → Движение», deleting reposts to «Функции → Репосты».
    if ([self wants:CLDL(@"Оформление") lent:@[@"ProMotion · 120 Гц", @"Против укачивания"]]) [self addSection:CLDL(@"Оформление") rows:@[
        [self groupRow:CLDL(@"Движение")],
        [self toggleRow:@"speedometer" title:CLDL(@"Режим производительности") subtitle:CLDL(@"облегчает тяжёлые эффекты, функции остаются") key:@"perf.mode"],
        fxPress,
        [self valueRow:@"heart.fill" title:CLDL(@"Анимация лайка") value:[self nameIn:@[CLDL(@"Печенье"), CLDL(@"Летит в кнопку")] at:[CLDSettings.shared integerForKey:@"like.anim"]] tap:^{
            [CLDSheet showOptionsFrom:ws title:CLDL(@"Анимация лайка") options:@[CLDL(@"Печенье — сердце в кнопке становится печеньем"), CLDL(@"Летит в кнопку — двойной тап, сердце летит к лайку")] swatches:nil
                             selected:[CLDSettings.shared integerForKey:@"like.anim"] onPick:^(NSInteger i) {
                [CLDSettings.shared setInteger:i forKey:@"like.anim"];
                [ws rebuild];
            }];
        }],
        [self toggleRow:CLDMd() ? @"animation" : @"wind" title:CLDL(@"Моушен блюр") subtitle:CLDL(@"размытие в движении при быстрой прокрутке") key:@"fun.motionBlur"],
        // 2.1.48 (owner): a second loading animation, the logo's cloud in the wind
        [self valueRow:CLDMd() ? @"animation" : @"cloud" title:CLDL(@"Анимация загрузки") value:[self nameIn:@[CLDL(@"Фигуры"), CLDL(@"Облачко на ветру")] at:[CLDSettings.shared integerForKey:@"loader.style"]] tap:^{
            [CLDSheet showOptionsFrom:ws title:CLDL(@"Анимация загрузки") options:@[CLDL(@"Фигуры: форма меняется и крутится"), CLDL(@"Облачко на ветру: облако из логотипа качается на ветру")] swatches:nil
                             selected:[CLDSettings.shared integerForKey:@"loader.style"] onPick:^(NSInteger i) {
                [CLDSettings.shared setInteger:i forKey:@"loader.style"];
                [ws rebuild];
            }];
        }],
        pro, dots,
    ]];
    if ([self wants:CLDL(@"Профиль")]) [self addSection:CLDL(@"Профиль") rows:@[
        [self groupRow:CLDL(@"Репосты")],
        // 2.1.132 (the designer's «Профиль»): the picture of reposts going away, the order (21.12: no second question)
        [self livePreviewRow:CLDLivePreviewReposts],
        [self linkRow:@"arrow.2.squarepath" title:CLDL(@"Удалить репосты") subtitle:CLDL(@"можно остановить в любой момент")
                  tap:^{ CLDDeleteAllReposts(ws); }],
        [self choiceRow:@"list.number" title:CLDL(@"Как удалять") key:@"reposts.allAtOnce" labels:@[CLDL(@"По очереди"), CLDL(@"Все сразу")]],
    ]];
    // 2.1.77 (owner: «добавь выбор, какие сообщения будут приходить, например о комментариях, о подписках»)
    {
        // 2.1.127: one window — what «Активность» shows (tiles), TikTok's pushes, iOS; TikTok's «turn notifications on»
        // windows are kept away always (notify.noPrompts is always on, CLDSettings.m)
        CLDRowView *what = [self linkRow:@"bell.badge" title:CLDL(@"Какие уведомления приходят")
                                subtitle:CLDL(@"лайки, комментарии, подписчики, упоминания") tap:^{ CLDOpenNotifyMenu(ws); }];
        what.detail = CLDL(@"Плитки скрывают лайки, комментарии, подписчиков и упоминания в «Активности». Пуши, которые TikTok присылает, когда приложение закрыто, выбираются в его собственных настройках — ссылка там же.");
        CLDRowView *ios = [self linkRow:@"gearshape" title:CLDL(@"Уведомления в iOS") subtitle:CLDL(@"звук, баннеры, значок на иконке")
                                    tap:^{ CLDOpenSystemNotificationSettings(); }];
        if (CLDLg()) [self addSection:CLDL(@"Чаты") rows:@[[self groupRow:CLDL(@"Уведомления")], [self mdOwnRows:@"pushes"][0], ios]];
        else [self addSection:(CLDDesignerLook() ? CLDL(@"Чаты") : CLDL(@"Уведомления")) rows:@[what, ios]];
    }

    if (CLDDesignerLook() && self.page && !CLDMd()) [self addSection:CLDL(@"Смифняфки") rows:@[   // 15.12 (the designer's «Смифняфки»)
        [self tilesRow:@[
            [self quickToggle:@"sparkles" title:CLDL(@"Невесомость") key:@"fun.zeroG" info:CLDL(@"встряхни — интерфейс поплывёт, ещё раз — вернётся")],
            [self quickToggle:@"tortoise.fill" title:CLDL(@"Лаги") key:@"fun.lags" info:CLDL(@"бешеные лаги, только в «Рекомендациях»")],
        ]],
        [self toggleRow:@"hare" title:CLDL(@"Конаты") subtitle:CLDL(@"прыгают по экрану, прячутся, когда печатаешь") key:@"feature.konata"],
        [self linkRow:@"slider.horizontal.3" title:CLDL(@"Настройки конат") subtitle:CLDL(@"сколько, где ходят, касания, размер, звук, картинка")
                  tap:^{ CLDKonataShowSettings(ws); }],
        particlesRow,
        screamRow,
        alarmRow,
    ]];
    else [self addSection:CLDL(@"Смифняфки") rows:@[
        [self toggleRow:CLDMd() ? @"arrow.up.and.down.and.arrow.left.and.right" : @"sparkles" title:CLDL(@"Невесомость") subtitle:CLDL(@"встряхни — интерфейс поплывёт, ещё раз — вернётся") key:@"fun.zeroG"],
        [self toggleRow:@"hare" title:CLDL(@"Конаты") subtitle:CLDL(@"прыгают по экрану, прячутся, когда печатаешь") key:@"feature.konata"],
        [self linkRow:@"slider.horizontal.3" title:CLDL(@"Настройки конат") subtitle:CLDL(@"сколько, где ходят, касания, размер, звук, картинка")
                  tap:^{
            if (CLDMd()) [ws openFunctionPage:[@"fn:" stringByAppendingString:CLDL(@"Конаты")]];
            else CLDKonataShowSettings(ws);
        }],
        [self toggleRow:@"tortoise" title:CLDL(@"Лаги") subtitle:CLDL(@"бешеные лаги, только в «Рекомендациях»") key:@"fun.lags"],
        particlesRow,
        screamRow,
        alarmRow,
    ]];

    // 18.12 (owner, Saved 331124: «старый способ донатов сломался», CloudTips): the page «Значок за поддержку» — ЮMoney to
    // небесный (the Supporter badge comes by itself once the server sees a confirmed transfer tied to the SkyTok ID, when
    // /donate.json says auto), Telegram stars (a gift in the profile, nothing given for it), the SkyTok ID to copy with the
    // state of its request, and the old manual check (receipt and ID to the bot) as the reserve.
    BOOL donPage = [self.page isEqualToString:CLDL(@"Пожертвования")];
    if (donPage) CLDDonRefresh(^{ [ws rebuild]; });
    NSDictionary *donCfg = CLDDonConfig();
    BOOL donAuto = [donCfg[@"auto"] boolValue];
    NSInteger donMin = [donCfg[@"min_rub"] respondsToSelector:@selector(integerValue)] && [donCfg[@"min_rub"] integerValue] > 0 ? [donCfg[@"min_rub"] integerValue] : 200;
    if ([donCfg[@"support_rub"] respondsToSelector:@selector(integerValue)] && [donCfg[@"support_rub"] integerValue] > 0) donMin = [donCfg[@"support_rub"] integerValue];
    // 18.12 (owner, through the server): a donation from 50 ₽, the Supporter badge from 200 ₽ in all
    NSInteger donFrom = [donCfg[@"donate_min_rub"] respondsToSelector:@selector(integerValue)] ? [donCfg[@"donate_min_rub"] integerValue] : 0;
    BOOL twoSteps = donAuto && donFrom > 0 && donFrom < donMin;
    NSString *donFund = CLDDonURL(donCfg[@"fundraise"], kCLDDonFundraise), *donStars = CLDDonURL(donCfg[@"stars"], kCLDDonStars);
    NSString *myUID = [CLDRegistry.shared currentUID];
    NSString *myHandle = [CLDRegistry.shared currentUsername];
    UILabel *donHead = [UILabel new];
    donHead.numberOfLines = 0;
    {
        CLDTheme *t = CLDTheme.shared;
        NSMutableAttributedString *at = [NSMutableAttributedString new];
        [at appendAttributedString:[[NSAttributedString alloc] initWithString:[CLDL(@"Значок за поддержку") stringByAppendingString:@"\n"]
                                                                   attributes:@{ NSFontAttributeName: [t menuTitleOfSize:28 weight:UIFontWeightBold], NSForegroundColorAttributeName: t.textPrimary }]];
        NSString *body = CLDSkyIDSupported()
            ? [NSString stringWithFormat:CLDL(@"Донат небесному через ЮMoney от %ld ₽ — значок Supporter придёт на твой SkyID и будет виден у ника на всех привязанных TikTok: беты раньше всех и чат поддержавших."), (long)donMin]
            : twoSteps
            ? [NSString stringWithFormat:CLDL(@"Донат небесному через ЮMoney — от %ld ₽, значок Supporter — от %ld ₽: он придёт сам на твой SkyTok ID, виден всем у ника, беты раньше всех и чат поддержавших."), (long)donFrom, (long)donMin]
            : donAuto
            ? [NSString stringWithFormat:CLDL(@"Переведи небесному через ЮMoney от %ld ₽ — значок Supporter придёт сам на твой SkyTok ID: он виден всем у ника, беты раньше всех и чат поддержавших."), (long)donMin]
            : [NSString stringWithFormat:CLDL(@"Переведи небесному через ЮMoney от %ld ₽ и пришли боту чек и свой SkyTok ID — после проверки придёт значок Supporter: он виден всем у ника, беты раньше всех и чат поддержавших."), (long)donMin];
        _mdGiving = body;
        NSMutableParagraphStyle *ps = [NSMutableParagraphStyle new];
        ps.paragraphSpacingBefore = 6;
        ps.lineSpacing = 2;
        [at appendAttributedString:[[NSAttributedString alloc] initWithString:body attributes:@{ NSFontAttributeName: [t menuFontOfSize:15 weight:UIFontWeightRegular],
                                                                                                 NSForegroundColorAttributeName: t.textMuted, NSParagraphStyleAttributeName: ps }]];
        donHead.attributedText = at;
    }
    UIView *donHeadBox = [UIView new];
    donHead.translatesAutoresizingMaskIntoConstraints = NO;
    [donHeadBox addSubview:donHead];
    [NSLayoutConstraint activateConstraints:@[
        [donHead.topAnchor constraintEqualToAnchor:donHeadBox.topAnchor constant:6],
        [donHead.leadingAnchor constraintEqualToAnchor:donHeadBox.leadingAnchor constant:4],
        [donHead.trailingAnchor constraintEqualToAnchor:donHeadBox.trailingAnchor constant:-4],
    ]];
    CLDRowView *yooRow = [self linkRow:@"rublesign.circle.fill" title:CLDL(@"ЮMoney")
                              subtitle:twoSteps ? [NSString stringWithFormat:CLDL(@"донат от %ld ₽, значок от %ld ₽ — выдаётся сам"), (long)donFrom, (long)donMin]
                                       : donAuto ? [NSString stringWithFormat:CLDL(@"от %ld ₽ небесному, значок выдаётся сам"), (long)donMin]
                                               : [NSString stringWithFormat:CLDL(@"от %ld ₽ небесному, потом чек и ID боту"), (long)donMin]
                                   tap:^{
        [[UIImpactFeedbackGenerator new] impactOccurred];
        if (!donAuto || !myUID.length) { CLDDonOpen(donFund); return; }
        CLDDonOrder(myUID, ^(NSString *payURL, NSString *err) {
            if (payURL) { CLDDonOpen(payURL); [ws rebuild]; return; }
            [CLDSheet showActionsFrom:ws title:CLDL(@"Заявка не создалась") subtitle:CLDL(@"Можно перевести через страницу сбора и прислать боту чек и ID — значок выдадут после проверки.")
                              actions:@[CLDL(@"Открыть страницу сбора"), CLDL(@"Отмена")] symbols:@[@"rublesign.circle", @"xmark"] destructive:-1 onPick:^(NSInteger k) {
                if (k == 0) CLDDonOpen(donFund);
            }];
        });
    }];
    // 19.12 (owner, Saved 332008 / 332044): the YooMoney link for any sum, from /donate.json «any» (skytok.site/donate: the
    // SkyTok ID, then the sum; the server's contract: ?uid= fills the ID in). With the ID, from the threshold the badge comes
    // by itself.
    NSString *donAny = donCfg[@"any"] ? CLDDonURL(donCfg[@"any"], nil) : nil;
    if (donAny && myUID.length) {
        NSURLComponents *uc = [NSURLComponents componentsWithString:donAny];
        NSMutableArray<NSURLQueryItem *> *qi = [NSMutableArray arrayWithArray:uc.queryItems ?: @[]];
        [qi addObject:[NSURLQueryItem queryItemWithName:@"uid" value:myUID]];
        uc.queryItems = qi;
        if (uc.URL.absoluteString.length) donAny = uc.URL.absoluteString;
    }
    CLDRowView *anyRow = donAny ? [self linkRow:@"heart.circle.fill" title:CLDL(@"Пожертвовать любую сумму")
                                       subtitle:myUID.length ? [NSString stringWithFormat:CLDL(@"ЮMoney, сумма на твой выбор; от %ld ₽ значок придёт сам"), (long)donMin]
                                                             : CLDL(@"ЮMoney, сумма на твой выбор")
                                            tap:^{
        [[UIImpactFeedbackGenerator new] impactOccurred];
        CLDDonOpen(donAny);
    }] : nil;
    CLDRowView *starsRow = [self linkRow:@"star.fill" title:CLDL(@"Звёзды Telegram") subtitle:CLDL(@"подарок в профиле @nebeesny, значок сам не выдаётся")
                                     tap:^{ CLDDonOpen(donStars); }];
    CLDRowView *idRow = myUID.length
        ? [self linkRow:@"person.text.rectangle" title:CLDDonMiddle(myUID, 22) subtitle:CLDL(@"твой SkyTok ID, нажми, чтобы скопировать") tap:^{
              UIPasteboard.generalPasteboard.string = myUID;   // the whole ID, never the shortened one
              [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
              [CLDSheet showActionsFrom:ws title:CLDL(@"SkyTok ID скопирован") subtitle:myUID actions:@[CLDL(@"Понятно")] symbols:@[@"checkmark"] destructive:-1 onPick:^(__unused NSInteger k) {}];
          }]
        : nil;   // no account, no ID: no row either
    NSString *st = CLDDonStatus();
    CLDRowView *stateRow = nil;
    if (myUID.length && donAuto && st.length && ![st isEqualToString:@"none"]) {
        BOOL granted = [st isEqualToString:@"granted"], under = [st isEqualToString:@"underpaid"], paid = [st isEqualToString:@"paid"];
        // 18.12 (server): underpaid = a donation taken below the badge's sum (topping up the same order adds up); paid = the
        // moment before the badge is written
        NSString *underSub = [NSString stringWithFormat:CLDL(@"донат принят, спасибо; значок — от %ld ₽ в сумме, можно доплатить через ЮMoney"), (long)donMin];
        stateRow = [[CLDRowView alloc] initWithSymbol:granted ? @"checkmark.seal.fill" : under ? @"heart.circle" : paid ? @"checkmark.circle" : @"hourglass"
                                                title:granted ? CLDL(@"Supporter выдан") : under ? CLDL(@"Перевод меньше порога") : paid ? CLDL(@"Перевод получен") : CLDL(@"Ожидаем перевод")
                                             subtitle:granted ? CLDL(@"значок уже у твоего ника") : under ? underSub : paid ? CLDL(@"значок вот-вот появится") : CLDL(@"статус обновится сам после перевода")
                                             trailing:CLDTrailingNone];
    }
    CLDRowView *botRow = [self linkRow:@"paperplane.fill" title:CLDL(@"Отправить чек боту") subtitle:CLDL(@"@SkyTok_Robot выдаст значок после проверки")
                                   tap:^{ CLDDonOpen(@"https://t.me/SkyTok_Robot?start=support"); }];
    // 22.12 (owner: «убери странные плашки функций, которые ничего не выполняют, например «Пришли чек и ID»»): the steps are the ⓘ here
    botRow.detail = [NSString stringWithFormat:CLDL(@"1. Переведи от %ld ₽ небесному через ЮMoney.\n2. Нажми «Отправить чек боту» и пришли одним сообщением свой SkyTok ID и чек — скриншот или файл.\n3. Владелец проверит перевод, и бот выдаст значок. Один перевод — один значок."), (long)donMin];
    CLDRowView *copyRow = [self linkRow:@"doc.on.doc" title:CLDL(@"Скопировать сообщение для бота") subtitle:CLDL(@"ID уже в нём, останется приложить чек") tap:^{
        UIPasteboard.generalPasteboard.string = [NSString stringWithFormat:CLDL(@"SkyTok ID: %@\nTikTok: @%@\nЧек: "), myUID.length ? myUID : @"", myHandle.length ? myHandle : CLDL(@"твой_юзернейм")];
        [CLDSheet showActionsFrom:ws title:CLDL(@"Скопировано") subtitle:CLDL(@"Вставь сообщение в чат с ботом и приложи чек.")
                          actions:@[CLDL(@"Открыть бота"), CLDL(@"Понятно")] symbols:@[@"paperplane.fill", @"checkmark"] destructive:-1 onPick:^(NSInteger k) {
            if (k == 0) CLDDonOpen(@"https://t.me/SkyTok_Robot?start=support");
        }];
    }];
    // 22.12: the card is as tall as its text at this width (a fixed 150 let the text run out of it on narrow phones / big text)
    CGFloat donHeadW = UIScreen.mainScreen.bounds.size.width - 32 - 32 - 8;
    CGFloat donHeadH = ceil([donHead.attributedText boundingRectWithSize:CGSizeMake(donHeadW, CGFLOAT_MAX)
                                                                 options:NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingUsesFontLeading
                                                                 context:nil].size.height) + 16;
    NSMutableArray *donRows = [NSMutableArray arrayWithObjects:[self previewRow:donHeadBox height:MAX(80, donHeadH)], nil];
    if (CLDSkyIDSupported()) {
        // 20.12 (SkyID, part 7 and the server's contract: «новым сборкам — только /skyid/donate/*»): the badge goes to a
        // SkyID only — one's own or, as a gift, an exact number; the SkyID number with copying, «Мои донаты»
        NSDictionary *sky = CLDSkyIDState();
        BOOL skyLinked = CLDSkyIDLinked();
        [donRows addObjectsFromArray:@[
            [self groupRow:CLDL(@"Способы")],
            [self linkRow:@"rublesign.circle.fill" title:CLDL(@"Поддержать по SkyID") subtitle:CLDL(@"ЮMoney, себе или в подарок по номеру SkyID")
                      tap:^{ CLDSkyIDDonate(ws, ^{ [ws rebuild]; }); }],
            starsRow,
            [self groupRow:CLDL(@"Мой SkyID")],
            skyLinked
                ? [self linkRow:@"person.text.rectangle" title:[NSString stringWithFormat:@"%@ · ID %@", [sky[@"username"] length] ? [@"@" stringByAppendingString:sky[@"username"]] : @"SkyID", sky[@"sky_id"]]
                       subtitle:CLDL(@"нажми, чтобы скопировать номер") tap:^{
                      CLDSkyIDCopyID();
                      [CLDSheet showActionsFrom:ws title:CLDL(@"SkyID скопирован") subtitle:sky[@"sky_id"] actions:@[CLDL(@"Понятно")] symbols:@[@"checkmark"] destructive:-1 onPick:^(__unused NSInteger k) {}];
                  }]
                : [self linkRow:@"person.text.rectangle" title:CLDL(@"Привязать к SkyID") subtitle:CLDL(@"значок выдаётся на SkyID и виден на всех твоих TikTok")
                            tap:^{ CLDSkyIDOpen(ws, ^{ [ws rebuild]; }); }],
        ]];
        if (skyLinked)
            [donRows addObject:[self linkRow:@"heart.text.square" title:CLDL(@"Мои донаты") subtitle:CLDL(@"права, сроки и история заказов") tap:^{ CLDSkyIDShowDonations(ws); }]];
    } else {
        [donRows addObjectsFromArray:@[[self groupRow:CLDL(@"Способы")], yooRow]];
        if (anyRow) [donRows addObject:anyRow];
        [donRows addObject:starsRow];
        if (idRow) [donRows addObjectsFromArray:@[[self groupRow:CLDL(@"Мой SkyTok ID")], idRow]];
        if (stateRow) [donRows addObject:stateRow];
    }
    [donRows addObjectsFromArray:@[
        [self groupRow:CLDL(@"Проверка вручную")],
        botRow,
        copyRow,
        [self groupRow:CLDL(@"Поддержать команду")],
        // 0.82 (owner): the author whose feature ideas and some of the designs skytok took.
        [self linkRow:@"lightbulb.fill" title:CLDL(@"Нарезанный — идеи и дизайн") subtitle:CLDL(@"нажми, чтобы поддержать")
                  tap:^{ [UIApplication.sharedApplication openURL:[NSURL URLWithString:@"https://yoomoney.ru/to/4100118196133693"] options:@{} completionHandler:nil]; }],
        [self linkRow:@"hammer.fill" title:CLDL(@"scrt — разработчик") subtitle:CLDL(@"нажми, чтобы поддержать")
                  tap:^{ [UIApplication.sharedApplication openURL:[NSURL URLWithString:@"https://pay.cloudtips.ru/p/1f4e54c0"] options:@{} completionHandler:nil]; }],
    ]];
    if ([self wants:CLDL(@"Пожертвования")]) [self addSection:CLDL(@"Пожертвования") rows:donRows];

    // 19.12 (owner, Saved 331594–331597, 331613: «в дополнительно (переименуй в диагностика) сделай функции, которые на
    // скринах, а не дохуя чего»): «Диагностика» holds what the reference's page holds — crash reports, recording stutters,
    // copying the diagnostics — and the door to «Что мод видел». The developer's tools (TikTok's flags, the old tool sheet)
    // show in developer mode only (five taps on the mod's name); none of their code is gone.
    {
        NSMutableArray *diag = [NSMutableArray array];
        if (reportsRow) [diag addObject:reportsRow];
        CLDRowView *stut = [self toggleRow:@"waveform.path.ecg" title:CLDL(@"Записывать подвисания") subtitle:CLDL(@"подтормаживания попадают в журнал мода и отчёт") key:@"reports.stutters"];
        stut.detail = CLDL(@"Когда интерфейс заметно подтормаживает (8 опозданий кадра за 30 секунд), мод записывает это в свой журнал вместе с экраном, где это было, а при включённых «Отчётах о сбоях» отправляет короткий отчёт. Переписка и пароли не записываются.");
        [diag addObject:stut];
        CLDRowView *copyDiag = [self linkRow:@"doc.on.clipboard" title:CLDL(@"Скопировать диагностику") subtitle:CLDL(@"версии, телефон и журнал мода — в буфер обмена") tap:^{ [ws copyDeveloperReport]; }];
        copyDiag.detail = CLDL(@"Копирует один текст: версии мода, TikTok и iOS, модель телефона, настройки мода без секретов, журнал мода и снимок экрана под меню. Вставь его в чат с разработчиком. ID аккаунта, токены и переписка в него не попадают.");
        [diag addObject:copyDiag];
        [diag addObject:[self linkRow:@"doc.text.magnifyingglass" title:CLDL(@"Что мод видел") subtitle:CLDL(@"журнал мода, если что-то сломалось")
                                  tap:^{ [ws openSection:[@"fn:" stringByAppendingString:CLDL(@"Что мод видел")] from:nil]; }]];
        if ([CLDSettings.shared boolForKey:@"developer.mode"]) {
            [diag addObject:[self groupRow:CLDL(@"Для разработчика")]];
            // 2.1.7 (owner: «добавь встроенный редактор A/B-флагов»)
            [diag addObject:[self linkRow:@"flag.2.crossed" title:CLDL(@"Флаги TikTok") subtitle:CLDL(@"редактор A/B-флагов: скрытые функции TikTok") tap:^{ CLDShowFlagsEditor(ws); }]];
            [diag addObject:[self linkRow:@"wrench.and.screwdriver" title:CLDL(@"Инструменты разработчика") subtitle:CLDL(@"снимок интерфейса, Флекс, сканер классов, отчёт файлом") tap:^{ [ws showMore]; }]];
            CLDRowView *dev = [[CLDRowView alloc] initWithSymbol:@"hammer" title:CLDL(@"Режим разработчика") subtitle:CLDL(@"включается пятью нажатиями на название мода") trailing:CLDTrailingToggle];
            dev.on = YES;
            dev.onToggle = ^(BOOL on) {
                if (on) return;
                [CLDSettings.shared setBool:NO forKey:@"developer.mode"];
                CLDLog(@"developer mode off");
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.32 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [ws rebuild]; });   // after the switch's own 300 ms
            };
            [diag addObject:dev];
        }
        [self addSection:CLDL(@"Разделы") rows:diag];
    }
    // «Что мод видел»: the mod's diary (the reference's page) and, 2.1.62 (owner: «сделай возможность в моде прямо баг
    // отправлять, с фото, на сервер»), the bug report, which sends that diary along
    {
        NSString *sawPage = [@"fn:" stringByAppendingString:CLDL(@"Что мод видел")];
        CLDRowView *diary = [[CLDRowView alloc] initWithSymbol:@"doc.text" title:CLDL(@"Журнал мода") subtitle:CLDL(@"последние записи, свежие внизу") trailing:CLDTrailingNone];
        if ([self.page isEqualToString:sawPage]) diary.below = [self diaryBox];
        CLDRowView *bug = [self linkRow:@"ladybug.fill" title:CLDL(@"Сообщить о баге") subtitle:CLDL(@"текст и фото уйдут разработчику") tap:^{ [ws reportBug]; }];
        bug.detail = CLDL(@"Опиши, что случилось и где, и приложи фото: снимок экрана под меню или картинку из галереи. Отчёт сразу уходит разработчику. До пяти отчётов в день.");
        [self addSection:sawPage rows:@[ diary, bug ]];
    }

    CLDRowView *exp = [self linkRow:@"square.and.arrow.up" title:CLDL(@"Экспорт") subtitle:CLDL(@"все настройки мода в файл JSON") tap:^{ [ws exportSettings]; }];
    exp.detail = CLDL(@"Сохраняет все настройки мода в файл skytok-settings.json — его можно отправить себе или другу и загрузить через «Импорт настроек».");
    CLDRowView *imp = [self linkRow:@"square.and.arrow.down" title:CLDL(@"Импорт") subtitle:CLDL(@"загрузить из файла JSON") tap:^{ [ws importSettings]; }];
    imp.detail = CLDL(@"Загружает настройки из файла skytok-settings.json. Текущие настройки с теми же названиями заменятся. Шрифт и таббар — после перезапуска.");
    // 0.66 (owner): the «Вышла skytok X» pop-up can be switched off; the update row in this menu stays.
    CLDRowView *upd = [self toggleRow:@"bell.badge" title:CLDL(@"Об обновлениях") subtitle:CLDL(@"окно о новой версии; строка в меню есть всегда") key:@"update.notify"];
    if (CLDMd() && self.page) {   // 23.12 (frames 34 and 23): the file's page has the two rows, the updates stand in «Диагностика»
        if ([self wants:CLDL(@"Разделы")]) [self addSection:CLDL(@"Разделы") rows:@[ upd ]];
        if ([self wants:CLDL(@"Настройки мода")]) [self addSection:CLDL(@"Настройки мода") rows:@[ exp, imp ]];
    } else
    if (CLDTheme.shared.design == CLDDesignGlass && self.page) {   // 23.12: rows of the list, no glass tiles
        [self addSection:CLDL(@"Настройки мода") rows:@[ exp, imp, upd ]];
    } else
    if (CLDDesignerLook() && self.page) {   // 15.12 (the designer's «Экспорт и импорт»): the file, two tiles
        CLDArtTile *te = [[CLDArtTile alloc] initWithTitle:CLDL(@"Экспорт") subtitle:CLDL(@"все настройки мода в файл JSON") symbol:@"square.and.arrow.up" tone:CLDArtToneDeep];
        te.onTap = ^{ [ws exportSettings]; };
        CLDArtTile *ti = [[CLDArtTile alloc] initWithTitle:CLDL(@"Импорт") subtitle:CLDL(@"загрузить из файла JSON") symbol:@"square.and.arrow.down" tone:CLDArtToneLight];
        ti.onTap = ^{ [ws importSettings]; };
        [self addSection:CLDL(@"Настройки мода") rows:@[ [self tilesRow:@[te, ti]], upd ]];
    } else
    if ([self wants:CLDL(@"Настройки мода")]) [self addSection:CLDL(@"Настройки мода") rows:@[ upd, exp, imp ]];
    if (!self.page && !CLDFold(self.search.text ?: @"").length) [self addTiles];
    if (!self.page && !CLDFold(self.search.text ?: @"").length) {   // 2.1.4: pinned functions, above everything
        UIView *pins = [self pinnedArea];
        if (pins) [self.stack insertArrangedSubview:pins atIndex:[self mdHero] ? 2 : [self designerHome] ? 1 : 0];   // Material 3: under the links, which lie on the sky
        if (pins && [self mdHero]) [self.stack setCustomSpacing:12 afterView:pins];
    }
    [self flushDesignerPage];
    if (self.page && !CLDDesignerLook()) [self.stack addArrangedSubview:[self doneButton]];   // M3: the round back button
    if (!self.page && CLDDesignerLook() && !CLDFold(self.search.text ?: @"").length) [self.stack addArrangedSubview:[self designerFooter]];
    if (!self.page && CLDTheme.shared.design == CLDDesignNothing && !CLDFold(self.search.text ?: @"").length) [self.stack addArrangedSubview:[self ntFooter]];
    if (!CLDFold(self.search.text ?: @"").length) [self.stack addArrangedSubview:[self signatureFooter]];
    [self applySearch];   // a rebuild while searching keeps the filter
}

// Signature at the bottom of the menu (ТЗ §3): «Название (версия) · TikTok · сделал @nebeesny · GPL-3 с доп. условиями».
// 21.12 (the reference 2.5.2 footer): «Благодарности» (the supporters' page), then the version — the number and the update's
// name on lines of their own, ⓘ with the build's details and «Проверить», which reads the feed now — and Export / Import
// as two halves, the outer corners 28 and the inner 6.
- (UIView *)designerFooter {
    if (CLDTheme.shared.design == CLDDesignMaterial) return [self materialFooter];
    CLDTheme *t = CLDTheme.shared;
    __weak typeof(self) ws = self;
    UIColor *card = t.surface ?: UIColor.secondarySystemBackgroundColor;
    UILabel *(^label)(NSString *, CGFloat, UIFontWeight, UIColor *) = ^UILabel *(NSString *x, CGFloat size, UIFontWeight w, UIColor *c) {
        UILabel *l = [UILabel new];
        l.text = x;
        l.font = [t menuFontOfSize:size weight:w];
        l.textColor = c;
        l.userInteractionEnabled = NO;
        // 22.12 (owner's photo: «SkyTok 2.1.1…», «Экспорт настр…»): never cut — shrink a little, then a second line
        l.numberOfLines = 2;
        l.adjustsFontSizeToFitWidth = YES;
        l.minimumScaleFactor = 0.75;
        l.lineBreakMode = NSLineBreakByWordWrapping;
        [l setContentCompressionResistancePriority:UILayoutPriorityRequired - 1 forAxis:UILayoutConstraintAxisHorizontal];
        return l;
    };
    UIImageView *(^glyph)(NSString *, CGFloat, UIColor *) = ^UIImageView *(NSString *sym, CGFloat size, UIColor *c) {
        UIImageView *v = [[UIImageView alloc] initWithImage:[UIImage cld_symbol:sym size:size weight:UIImageSymbolWeightSemibold]];
        v.tintColor = c;
        v.contentMode = UIViewContentModeCenter;
        v.userInteractionEnabled = NO;
        return v;
    };
    void (^pin)(UIView *, UIView *, CGFloat) = ^(UIView *box, UIView *row, CGFloat inset) {
        row.translatesAutoresizingMaskIntoConstraints = NO;
        [box addSubview:row];
        [NSLayoutConstraint activateConstraints:@[
            [row.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:inset],
            [row.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-inset],
            [row.centerYAnchor constraintEqualToAnchor:box.centerYAnchor],
        ]];
    };

    const CGFloat whole[4] = { 24, 24, 24, 24 };
    CLDCornerBox *thanks = [[CLDCornerBox alloc] initWithCorners:whole fill:card];
    UIStackView *tr = [[UIStackView alloc] initWithArrangedSubviews:@[glyph(@"heart.fill", 20, t.menuAccent), label(CLDL(@"Благодарности"), 16, UIFontWeightMedium, t.textPrimary)]];
    tr.spacing = 16; tr.alignment = UIStackViewAlignmentCenter; tr.userInteractionEnabled = NO;
    pin(thanks, tr, 20);
    [thanks.heightAnchor constraintEqualToConstant:56].active = YES;
    thanks.accessibilityLabel = CLDL(@"Благодарности");
    thanks.isAccessibilityElement = YES;
    thanks.onTap = ^{ [ws openThanks]; };

    const CGFloat top[4] = { 28, 28, 6, 6 };
    CLDCornerBox *ver = [[CLDCornerBox alloc] initWithCorners:top fill:card];
    ver.userInteractionEnabled = YES;
    NSString *name = CLDUpdateName();
    UIStackView *words = [[UIStackView alloc] initWithArrangedSubviews:@[label([@"SkyTok " stringByAppendingString:CLDVersionString()], 16, UIFontWeightSemibold, t.textPrimary)]];
    if (name.length) [words addArrangedSubview:label(name, 14, UIFontWeightRegular, t.textMuted)];
    words.axis = UILayoutConstraintAxisVertical; words.spacing = 2; words.userInteractionEnabled = NO;
    UIButton *info = [UIButton buttonWithType:UIButtonTypeSystem];
    [info setImage:[UIImage cld_symbol:@"info.circle.fill" size:18 weight:UIImageSymbolWeightSemibold]
          forState:UIControlStateNormal];
    info.tintColor = t.textMuted;
    info.accessibilityLabel = CLDL(@"Подробнее");
    [info.widthAnchor constraintEqualToConstant:40].active = YES;
    [info.heightAnchor constraintEqualToConstant:40].active = YES;
    [info addAction:[UIAction actionWithHandler:^(__unused UIAction *a) {
        [ws showVersionInfo];
    }] forControlEvents:UIControlEventTouchUpInside];
    UIButtonConfiguration *cc = [UIButtonConfiguration filledButtonConfiguration];
    cc.baseBackgroundColor = t.menuAccent;
    cc.baseForegroundColor = [t inkOn:t.menuAccent];
    cc.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    cc.image = [UIImage cld_symbol:@"arrow.clockwise" size:13 weight:UIImageSymbolWeightBold];
    cc.imagePadding = 6;
    cc.contentInsets = NSDirectionalEdgeInsetsMake(0, 16, 0, 16);
    cc.attributedTitle = [[NSAttributedString alloc] initWithString:CLDL(@"Проверить") attributes:@{NSFontAttributeName: [t menuFontOfSize:14 weight:UIFontWeightMedium]}];
    UIButton *check = [UIButton buttonWithConfiguration:cc primaryAction:[UIAction actionWithHandler:^(__unused UIAction *a) { [ws checkUpdateNow]; }]];
    [check.heightAnchor constraintEqualToConstant:40].active = YES;
    [check setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    UIView *gap = [UIView new];
    [gap setContentHuggingPriority:1 forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *vr = [[UIStackView alloc] initWithArrangedSubviews:@[words, gap, info, check]];
    vr.alignment = UIStackViewAlignmentCenter;
    vr.spacing = 4;
    [vr setCustomSpacing:4 afterView:info];
    pin(ver, vr, 20);
    [ver.heightAnchor constraintGreaterThanOrEqualToConstant:name.length ? 72 : 60].active = YES;

    const CGFloat left[4] = { 6, 6, 6, 28 }, right[4] = { 6, 6, 28, 6 };
    CLDCornerBox *exp = [[CLDCornerBox alloc] initWithCorners:left fill:card];
    CLDCornerBox *imp = [[CLDCornerBox alloc] initWithCorners:right fill:card];
    NSArray *ex = @[@[exp, @"square.and.arrow.up", CLDL(@"Экспорт настроек")], @[imp, @"square.and.arrow.down", CLDL(@"Импорт настроек")]];
    for (NSArray *e in ex) {
        UIStackView *r = [[UIStackView alloc] initWithArrangedSubviews:@[glyph(e[1], 15, t.textPrimary), label(e[2], 14, UIFontWeightMedium, t.textPrimary)]];
        r.spacing = 8; r.alignment = UIStackViewAlignmentCenter; r.userInteractionEnabled = NO;
        CLDCornerBox *b = e[0];
        r.translatesAutoresizingMaskIntoConstraints = NO;
        [b addSubview:r];
        [r.centerXAnchor constraintEqualToAnchor:b.centerXAnchor].active = YES;
        [r.centerYAnchor constraintEqualToAnchor:b.centerYAnchor].active = YES;
        [r.leadingAnchor constraintGreaterThanOrEqualToAnchor:b.leadingAnchor constant:10].active = YES;
        [r.trailingAnchor constraintLessThanOrEqualToAnchor:b.trailingAnchor constant:-10].active = YES;
        b.isAccessibilityElement = YES;
        b.accessibilityLabel = e[2];
        b.accessibilityTraits = UIAccessibilityTraitButton;
    }
    exp.onTap = ^{ [ws exportSettings]; };
    imp.onTap = ^{ [ws importSettings]; };
    UIStackView *pair = [[UIStackView alloc] initWithArrangedSubviews:@[exp, imp]];
    pair.distribution = UIStackViewDistributionFillEqually;
    pair.spacing = 2;
    [pair.heightAnchor constraintGreaterThanOrEqualToConstant:56].active = YES;

    UIStackView *all = [[UIStackView alloc] initWithArrangedSubviews:@[thanks, ver, pair]];
    all.axis = UILayoutConstraintAxisVertical;
    all.spacing = 2;
    [all setCustomSpacing:12 afterView:thanks];
    return all;
}
- (void)checkUpdateNow {
    __weak typeof(self) ws = self;
    CLDUpdateCheckNow(^(BOOL read, NSString *newer) {
        CLDSettingsViewController *me = ws;
        if (!me || !me.view.window) return;
        if (!read) {
            [CLDSheet showConfirmFrom:me title:CLDL(@"Не удалось проверить") message:CLDL(@"Нет связи с сервером обновлений. Попробуй позже.")
                         confirmTitle:CLDL(@"Повторить") cancelTitle:CLDL(@"Закрыть") onConfirm:^{ [ws checkUpdateNow]; }];
            return;
        }
        [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];   // the check is done
        if (newer) {
            [CLDSheet showConfirmFrom:me title:[NSString stringWithFormat:CLDL(@"Вышла версия %@"), newer]
                              message:[NSString stringWithFormat:CLDL(@"у тебя %@ — нажми, чтобы открыть SkyStore"), CLDVersionString()]
                         confirmTitle:CLDL(@"Открыть SkyStore") cancelTitle:CLDL(@"Закрыть") onConfirm:^{ [ws openPatcher]; }];
            [ws rebuild];
        } else
            [CLDSheet showConfirmFrom:me title:CLDL(@"Обновлений нет") message:[NSString stringWithFormat:CLDL(@"У тебя последняя версия, %@."), CLDVersionString()]
                         confirmTitle:CLDL(@"Хорошо") cancelTitle:CLDL(@"Закрыть") onConfirm:^{}];
    });
}
- (UIView *)signatureFooter {
    CLDTheme *t = CLDTheme.shared;
    UILabel *l = [UILabel new];
    l.numberOfLines = 0;
    l.textAlignment = NSTextAlignmentCenter;
    l.font = [t menuFontOfSize:11 weight:UIFontWeightMedium];
    l.textColor = t.textMuted;
    l.text = [NSString stringWithFormat:CLDL(@"%@ · TikTok %@ · сделал @nebeesny · Защищено GPL-3 с доп. условиями"),
              CLDUpdateLabel(), CLD_TIKTOK_VERSION];
    l.alpha = 0.9;
    if (CLDMd()) {   // 23.12 (frames 30 and 31): the cloud, who made it, the licence
        BOOL home = !self.page;
        UIColor *ink = [t role:home ? CLDRoleFooterInk : CLDRoleOnSurface];
        UIFont *f = [t m3FontOfSize:home ? 12 : 12.5 wght:400], *fb = home ? f : [t m3FontOfSize:12.5 wght:700];
        CGFloat side = home ? 19 : 21;
        NSTextAttachment *cloud = [NSTextAttachment new];
        cloud.image = [[UIImage cld_glyph:@"cloud.fill" box:side] imageWithTintColor:home ? [t packageLight:0x456287 dark:0x9CAABD] : ink renderingMode:UIImageRenderingModeAlwaysOriginal];
        cloud.bounds = CGRectMake(0, round((f.capHeight - side) / 2), side, side);
        NSMutableAttributedString *s = [[NSAttributedString attributedStringWithAttachment:cloud] mutableCopy];
        void (^add)(NSString *, UIFont *) = ^(NSString *x, UIFont *font) {
            [s appendAttributedString:[[NSAttributedString alloc] initWithString:x attributes:@{NSFontAttributeName: font, NSForegroundColorAttributeName: ink}]];
        };
        add(home ? [NSString stringWithFormat:@" %@ ", CLDL(@"Сделал")] : [NSString stringWithFormat:@" SkyTok %@ • %@ ", CLDVersionString(), CLDL(@"Сделал")], f);
        add(@"@nebeesny", fb);
        if (home) add([@" • " stringByAppendingString:CLDL(@"GPL-3.0 с доп. условиями")], f);
        l.attributedText = s;
        l.alpha = 1;
        return l;
    }
    if (CLDDesignerLook()) {   // 15.12 (the designer's menu): «☁ SkyTok 2.1.x • Сделал @nebeesny», the nick bold
        UIFont *f = [t menuFontOfSize:15 weight:UIFontWeightMedium], *fb = [t menuFontOfSize:15 weight:UIFontWeightBold];
        UIColor *ink = t.textPrimary;
        NSMutableAttributedString *s = [NSMutableAttributedString new];
        NSTextAttachment *cloud = [NSTextAttachment new];
        cloud.image = [[UIImage cld_symbol:@"cloud.fill" size:15 weight:UIImageSymbolWeightBold]
                       imageWithTintColor:ink renderingMode:UIImageRenderingModeAlwaysOriginal];
        [s appendAttributedString:[NSAttributedString attributedStringWithAttachment:cloud]];
        NSString *head = self.page ? [NSString stringWithFormat:@" SkyTok %@ • %@ ", CLDVersionString(), CLDL(@"Сделал")] : [NSString stringWithFormat:@" %@ ", CLDL(@"Сделал")];
        [s appendAttributedString:[[NSAttributedString alloc] initWithString:head attributes:@{NSFontAttributeName: f, NSForegroundColorAttributeName: ink}]];
        [s appendAttributedString:[[NSAttributedString alloc] initWithString:@"@nebeesny" attributes:@{NSFontAttributeName: fb, NSForegroundColorAttributeName: ink}]];
        if (!self.page)
            [s appendAttributedString:[[NSAttributedString alloc] initWithString:[@" • " stringByAppendingString:CLDL(@"GPL-3.0 с доп. условиями")]
                                                                      attributes:@{NSFontAttributeName: [t menuFontOfSize:13 weight:UIFontWeightRegular], NSForegroundColorAttributeName: t.textMuted}]];
        l.attributedText = s;
        l.alpha = 1;
    }
    return l;
}

#pragma mark - Поиск функций

// Typing the first letter swaps the tiles for every section's rows (and back when cleared).
// 2.1.67 (owner: «оптимизируй поиск в меню мода»): typing waits 0.12 s for the next letter, so a fast word filters once,
// not on every letter; each row's folded text is made once; only rows whose state changes are touched.
- (void)searchChanged {
    // 21.12 (the reference heroSearch / runSearch): in the Material home's bar the typed words are searched on «Поиск» (or the
    // keyboard's Search), not on every letter; the button says «Очистить» while what is shown is what was asked
    if ([self searchInList] && !CLDMd()) { [self paintSearchGo]; return; }
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(searchSettled) object:nil];
    [self performSelector:@selector(searchSettled) withObject:nil afterDelay:0.12];
}
- (BOOL)searchShowsAsked {
    NSString *typed = CLDFold(self.search.text ?: @"");
    return typed.length && [typed isEqualToString:_searchAsked ?: @""];
}
- (void)paintSearchGo {
    if (!_searchGo) return;
    CLDTheme *t = CLDTheme.shared;
    UIButtonConfiguration *c = _searchGo.configuration;
    if (t.design == CLDDesignNothing) {   // 22.12 (поисковик.png): the round button — the magnifier, a cross once it has searched
        BOOL clear = [self searchShowsAsked];
        c.image = [UIImage cld_symbol:clear ? @"xmark" : @"magnifyingglass" size:20 weight:UIImageSymbolWeightBold];
        _searchGo.configuration = c;
        _searchGo.accessibilityLabel = clear ? CLDL(@"Очистить") : CLDL(@"Поиск");
        return;
    }
    c.attributedTitle = [[NSAttributedString alloc] initWithString:[self searchShowsAsked] ? CLDL(@"Очистить") : CLDL(@"Поиск")
                                                        attributes:@{NSFontAttributeName: [t menuFontOfSize:14 weight:UIFontWeightMedium]}];
    _searchGo.configuration = c;
}
- (void)searchGoTapped {
    if ([self searchInList] && [self searchShowsAsked]) {   // «Очистить»: the menu back, the bar stays open
        self.search.text = @"";
        _searchAsked = nil;
        [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(searchSettled) object:nil];
        [self searchSettled];
        [self paintSearchGo];
        [self.search becomeFirstResponder];
        return;
    }
    [self searchDone];
}
- (void)searchSettled {
    if (CLDMd()) { _searchAsked = CLDFold(self.search.text ?: @""); [self paintSearchGo]; }   // the results come as you type
    BOOL now = CLDFold(self.search.text ?: @"").length > 0;
    if (now != _wasSearching) {
        _wasSearching = now;
        BOOL anim = _animateRebuilds;
        _animateRebuilds = NO;   // no crossfade snapshot of the whole menu on the first letter
        [self rebuild];
        _animateRebuilds = anim;
        [self.scroll setContentOffset:CGPointMake(0, -self.scroll.adjustedContentInset.top) animated:NO];
        return;
    }
    [self applySearch];
    [self.scroll setContentOffset:CGPointMake(0, -self.scroll.adjustedContentInset.top) animated:NO];
}
- (void)searchDone {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(searchSettled) object:nil];
    _searchAsked = CLDFold(self.search.text ?: @"");
    if (_searchAsked.length) CLDHapticSelect();
    [self searchSettled];
    [self paintSearchGo];
    [self.search resignFirstResponder];
}

static NSString *CLDFold(NSString *s) {
    return [[s.lowercaseString stringByReplacingOccurrencesOfString:@"ё" withString:@"е"]
            stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"";
}

static const void *kFoldedKey = &kFoldedKey;
// A row's (or a section title's) text for the search, folded once.
static NSString *CLDFoldedOf(UIView *v) {
    NSString *f = objc_getAssociatedObject(v, kFoldedKey);
    if (f) return f;
    if ([v isKindOfClass:CLDRowView.class]) {
        CLDRowView *row = (CLDRowView *)v;
        f = CLDFold([NSString stringWithFormat:@"%@\n%@\n%@", row.titleText ?: @"", row.subtitleText ?: @"", row.detail ?: @""]);
    } else f = CLDFold(v.accessibilityLabel ?: @"");
    objc_setAssociatedObject(v, kFoldedKey, f, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return f;
}
// Every word of the query somewhere in the text, in any order («скачать видео» finds «Видео: скачать без знака»).
static BOOL CLDHasWords(NSString *text, NSArray<NSString *> *words) {
    for (NSString *w in words) if (w.length && ![text containsString:w]) return NO;
    return YES;
}
static void CLDSetHidden(UIView *v, BOOL hidden) { if (v.hidden != hidden) v.hidden = hidden; }

// Rows whose title, subtitle or description has the text stay, and so do whole sections whose
// title has it; everything else (cards, titles, the header) is hidden while searching.
- (void)applySearch {
    NSString *q = CLDFold(self.search.text ?: @"");
    NSArray<NSString *> *words = [q componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    BOOL nt = CLDTheme.shared.design == CLDDesignNothing;
    BOOL lg = CLDTheme.shared.design == CLDDesignGlass;
    BOOL m3 = CLDDesignerLook() || nt;
    BOOL md = [self mdHero];
    NSMutableArray<CLDRowView *> *all = [NSMutableArray array];
    __block BOOL sectionHit = NO;
    __block NSUInteger found = 0;
    [UIView performWithoutAnimation:^{
        UIView *sectionView = nil;
        for (UIView *v in self.stack.arrangedSubviews) {
            if (v.tag == kSectionTag) {
                sectionView = v;
                sectionHit = q.length && CLDHasWords(CLDFoldedOf(v), words);
                continue;
            }
            if (md && (v == _heroHeader || v == _heroView)) continue;
            if (v == _searchBar || v == _searchNone) continue;   // 21.12: the bar and the empty state are the search's own
            if (![v isKindOfClass:CLDSurfaceView.class]) { CLDSetHidden(v, q.length > 0); continue; }
            UIStackView *rows = nil;
            for (UIView *s in ((CLDSurfaceView *)v).contentView.subviews) if ([s isKindOfClass:UIStackView.class]) { rows = (UIStackView *)s; break; }
            NSMutableArray<CLDRowView *> *shownRows = [NSMutableArray array];
            NSUInteger shown = 0;
            for (UIView *r in rows.arrangedSubviews) {
                BOOL hit = !q.length || sectionHit;
                if (!hit && [r isKindOfClass:CLDRowView.class]) hit = CLDHasWords(CLDFoldedOf(r), words);
                CLDSetHidden(r, !hit);
                if (hit) shown++;
                if (!hit || ![r isKindOfClass:CLDRowView.class]) continue;
                CLDRowView *row = (CLDRowView *)r;
                BOOL sep = (lg || !m3) && shownRows.count > 0;
                if (row.showSeparator != sep) row.showSeparator = sep;
                [shownRows addObject:row];
            }
            // M3 tiles: the first and last shown row get the list's round ends, as without a search
            if (md && q.length) {   // 23.12 (frame 29): one list for all the sections, the section's name under each row's own
                [all addObjectsFromArray:shownRows];
                [self.stack setCustomSpacing:2 afterView:v];
            } else
            if (m3) [shownRows enumerateObjectsUsingBlock:^(CLDRowView *row, NSUInteger i, BOOL *stop) {
                if (![row respondsToSelector:@selector(setTileTop:)]) return;
                CGFloat top = nt ? 18 : i == 0 ? (lg ? kListRadius : 24) : lg ? 0 : 4, bottom = nt ? 18 : i + 1 == shownRows.count ? (lg ? kListRadius : 24) : lg ? 0 : 4;
                if (row.tileTop != top) row.tileTop = top;
                if (row.tileBottom != bottom) row.tileBottom = bottom;
            }];
            CLDSetHidden(v, shown == 0);
            if (sectionView) CLDSetHidden(sectionView, shown == 0 || (md && q.length));
            sectionView = nil;
            found += shown;
        }
        [all enumerateObjectsUsingBlock:^(CLDRowView *row, NSUInteger i, BOOL *stop) {
            row.tileTop = i == 0 ? 24 : 4;
            row.tileBottom = i + 1 == all.count ? 24 : 4;
        }];
    }];
    if (q.length && !found) CLDLog(@"menu search: nothing for «%@»", q);
    // 21.12: a short «Ничего не найдено» where the results would be
    BOOL none = q.length && !found;
    if (none && !_searchNone) {
        _searchNone = [UILabel new];
        _searchNone.text = CLDL(@"Ничего не найдено");
        _searchNone.textAlignment = NSTextAlignmentCenter;
        _searchNone.numberOfLines = 0;
    }
    if (_searchNone) {
        _searchNone.font = [CLDTheme.shared menuFontOfSize:16 weight:UIFontWeightRegular];
        _searchNone.textColor = CLDTheme.shared.textMuted;
        _searchNone.text = md ? [NSString stringWithFormat:CLDL(@"По запросу «%@» ничего нет. Попробуй другое слово."), self.search.text ?: @""] : CLDL(@"Ничего не найдено");
        if (none && _searchNone.superview != self.stack) [self.stack addArrangedSubview:_searchNone];
        if (none) { [self.stack bringSubviewToFront:_searchNone]; _searchNone.hidden = NO; }
        else if (_searchNone.superview) { [self.stack removeArrangedSubview:_searchNone]; [_searchNone removeFromSuperview]; }
    }
}

#pragma mark - Режим призрака: что скрывать (0.83)

- (NSArray<NSString *> *)ghostKinds { return @[@"read", @"typing", @"online", @"story", @"profile", @"views"]; }
- (NSArray<NSString *> *)ghostKindNames {
    return @[CLDL(@"Прочтение сообщений"), CLDL(@"«Печатает…»"), CLDL(@"«В сети»"), CLDL(@"Просмотр историй"), CLDL(@"Заход в профиль"),
             CLDL(@"Просмотр видео (без «Недавно просмотренных»)")];   // 2.1.4 (owner ТЗ 6.6); 2.1.54: off by default
}
- (BOOL)ghostKindOn:(NSString *)k {
    id v = [CLDSettings.shared objectForKey:[@"ghost." stringByAppendingString:k]];
    if (!v && [k isEqualToString:@"views"]) return NO;
    return !v || [v boolValue];
}
- (NSArray<CLDRowView *> *)ghostSwitches {
    NSArray<NSString *> *names = [self ghostKindNames], *kinds = [self ghostKinds];
    NSArray<NSString *> *pics = @[@"envelope.open", @"ellipsis.bubble", @"person.wave.2", @"circle.dashed", @"person.crop.circle", @"play.rectangle"];
    NSMutableArray<CLDRowView *> *out = [NSMutableArray array];
    for (NSUInteger i = 0; i < kinds.count; i++) {
        NSString *key = [@"ghost." stringByAppendingString:kinds[i]];
        CLDRowView *r = [[CLDRowView alloc] initWithSymbol:CLDMd() ? @"eye_open" : pics[i] title:names[i] subtitle:nil trailing:CLDTrailingToggle];
        r.on = [self ghostKindOn:kinds[i]];
        [r needs:@"feature.ghost"];
        r.onToggle = ^(BOOL yes) { [CLDSettings.shared setBoolFromTouch:yes forKey:key]; };
        [out addObject:r];
    }
    return out;
}
- (NSString *)ghostSummary {
    NSUInteger on = 0;
    for (NSString *k in [self ghostKinds]) if ([self ghostKindOn:k]) on++;
    if (on == [self ghostKinds].count) return CLDL(@"всё");
    if (on == 0) return CLDL(@"ничего");
    return [NSString stringWithFormat:CLDL(@"%lu из %lu"), (unsigned long)on, (unsigned long)[self ghostKinds].count];
}
- (void)pickGhostKinds {
    NSArray<NSString *> *kinds = [self ghostKinds];
    NSMutableArray *states = [NSMutableArray array];
    for (NSString *k in kinds) [states addObject:@([self ghostKindOn:k])];
    __weak typeof(self) ws = self;
    [CLDSheet showSwitchListFrom:self title:CLDL(@"Что скрыть")
                        subtitle:CLDL(@"вкл — собеседник этого не увидит, пока включён «Режим призрака»")
                           items:[self ghostKindNames] states:states emptyText:nil onToggle:^(NSInteger i, BOOL on) {
        [CLDSettings.shared setBool:on forKey:[@"ghost." stringByAppendingString:kinds[(NSUInteger)i]]];
        [ws rebuild];
    }];
}

#pragma mark - После закрытия листа

// Run `block` once this screen presents nothing (a closing sheet is gone): every 0.1 s, up to 3 s.
- (void)whenNoSheet:(void (^)(void))block tries:(int)n {
    UIViewController *p = self.presentedViewController;
    if (!p || n >= 30) {
        if (p && n >= 30) CLDLog(@"theme: a sheet stayed up (%@) — opening anyway", NSStringFromClass(p.class));
        block();
        return;
    }
    __weak typeof(self) ws = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [ws whenNoSheet:block tries:n + 1];
    });
}

#pragma mark - Импорт / экспорт настроек

// 2.1.127 (owner 10.12: «при баг-репорте сделай норм окно, где ты всё сразу заполнить можешь и отправить, и везде так
// сделай, а не по одному шагу»): one window — the words, the picture (the screen under the menu, one from the gallery, or
// none: three tiles, the chosen one outlined) and «Отправить». The journal and the previous run's last seconds go along.
- (void)reportBug {
    __weak typeof(self) ws = self;
    UIImage *under = nil;
    UIViewController *below = self.navigationController.presentingViewController ?: self.presentingViewController;
    UIView *bv = below.view.window ? below.view : nil;
    if (bv) under = [[[UIGraphicsImageRenderer alloc] initWithBounds:bv.bounds] imageWithActions:^(__unused UIGraphicsImageRendererContext *c) {
        [bv drawViewHierarchyInRect:bv.bounds afterScreenUpdates:NO];
    }];
    CLDTheme *t = CLDTheme.shared;
    CLDPanel *p = [CLDPanel withTitle:CLDL(@"Сообщить о баге")];
    [p subtitle:CLDL(@"Уйдёт разработчику вместе с журналом. Если приложение зависло, отправь сразу после перезапуска: прошлый запуск тоже приложится.")];
    UITextView *words = [p area:CLDL(@"Что случилось и где") text:nil height:118];
    // the picture: three tiles
    __block UIImage *chosen = under;
    __block NSInteger pick = under ? 0 : 2;
    UIStackView *row = [UIStackView new];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.spacing = 8;
    row.distribution = UIStackViewDistributionFillEqually;
    NSMutableArray<UIButton *> *tiles = [NSMutableArray array];
    NSArray *names = @[CLDL(@"Экран под меню"), CLDL(@"Из галереи"), CLDL(@"Без фото")];
    NSArray *syms = @[@"rectangle.dashed", @"photo.on.rectangle", @"text.alignleft"];
    void (^paint)(void) = ^{
        for (NSUInteger i = 0; i < tiles.count; i++) {
            UIButton *b = tiles[i];
            BOOL on = (NSInteger)i == pick;
            b.layer.borderWidth = on ? 2 : 1;
            b.layer.borderColor = (on ? t.menuAccent : [t.textMuted colorWithAlphaComponent:0.5]).CGColor;
            b.backgroundColor = on ? [t.menuAccent colorWithAlphaComponent:0.12] : [t.textPrimary colorWithAlphaComponent:0.04];
        }
    };
    for (NSUInteger i = 0; i < 3; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        UIButtonConfiguration *c = [UIButtonConfiguration plainButtonConfiguration];
        c.image = [UIImage cld_symbol:syms[i] size:20 weight:UIImageSymbolWeightRegular];
        c.imagePlacement = NSDirectionalRectEdgeTop;
        c.imagePadding = 6;
        c.baseForegroundColor = t.textPrimary;
        c.attributedTitle = [[NSAttributedString alloc] initWithString:names[i] attributes:@{ NSFontAttributeName: [t menuFontOfSize:12 weight:UIFontWeightMedium] }];
        c.contentInsets = NSDirectionalEdgeInsetsMake(10, 4, 10, 4);
        b.configuration = c;
        b.layer.cornerRadius = 16;
        b.layer.cornerCurve = kCACornerCurveContinuous;
        b.clipsToBounds = YES;
        if (i == 0 && !under) b.enabled = NO;
        [tiles addObject:b];
        [row addArrangedSubview:b];
    }
    __weak UIButton *wGallery = tiles[1];
    __weak UITextView *wWords = words;
    __weak CLDPanel *formPanel = p;
    void (^choose)(NSInteger) = ^(NSInteger i) {
        CLDHapticSelect();
        if (i == 1) {
            typeof(self) me = ws;
            if (!me) return;
            // 24.12 (bug report 23.12: «если сначала выбрать фото, а потом начать писать, клавиатуру не открывает и предлагает
            // только autofill»): the gallery took the screen while the words still held the keyboard. It came back to a field that
            // counted as being typed in, so a tap on it asked for the menu, not for the keyboard. The words let go of it first and
            // take it anew once the gallery is gone.
            [wWords resignFirstResponder];
            CLDPickPhoto(me, ^(UIImage *img) {
                [me whenNoSheet:^{ [formPanel focus]; } tries:0];
                if (!img) return;
                chosen = img; pick = 1;
                UIButtonConfiguration *c = wGallery.configuration;
                c.image = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(28, 28)] imageWithActions:^(__unused UIGraphicsImageRendererContext *x) {
                    CGFloat k = MAX(28 / img.size.width, 28 / img.size.height);
                    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, 28, 28) cornerRadius:6] addClip];
                    [img drawInRect:CGRectMake((28 - img.size.width * k) / 2, (28 - img.size.height * k) / 2, img.size.width * k, img.size.height * k)];
                }];
                c.image = [c.image imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
                wGallery.configuration = c;
                paint();
            });
            return;
        }
        pick = i;
        chosen = i == 0 ? under : nil;
        paint();
    };
    for (NSUInteger i = 0; i < 3; i++)
        [tiles[i] addAction:[UIAction actionWithHandler:^(__unused UIAction *x) { choose((NSInteger)i); }] forControlEvents:UIControlEventTouchUpInside];
    paint();
    [p view:row height:78];
    __weak CLDPanel *wp = p;
    [p primary:CLDL(@"Отправить") keepOpen:YES tap:^{
        NSString *text = [words.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (text.length < 3) { [wp setError:CLDL(@"Опиши хотя бы парой слов, что случилось")]; return; }
        [words resignFirstResponder];
        [wp close];
        CLDDownloadHUD *hud = [CLDDownloadHUD showInKeyWindow];
        CLDSendBugReport(text, pick == 2 ? nil : chosen, ^(BOOL ok, NSString *msg) {
            if (ok) [hud finishWithTitle:CLDL(@"Отчёт отправлен") subtitle:CLDL(@"спасибо, разработчик посмотрит")];
            else [hud failWithTitle:msg ?: CLDL(@"Не получилось")];
        });
    }];
    [p quiet:CLDL(@"Отмена") tap:nil];
    [p show];
}
- (void)exportSettings {
    NSDictionary *all = [CLDSettings.shared exportAll];
    NSData *json = [NSJSONSerialization dataWithJSONObject:@{ @"skytok": CLDVersionString(), @"settings": all }
                                                   options:NSJSONWritingPrettyPrinted | NSJSONWritingSortedKeys error:nil];
    if (!json) return;
    [self saveDiagnostic:[[NSString alloc] initWithData:json encoding:NSUTF8StringEncoding] name:@"skytok-settings.json"];
    CLDLog(@"settings export: %lu keys", (unsigned long)all.count);
}

// 2.1 (ТЗ §12: «Импорт настроек: открывается проводник, выбираешь JSON-файл, а не кладёшь в папку»): the system
// Files window opens at once, any JSON file can be chosen; the pick lands in -documentPicker:didPickDocumentsAtURLs:.
- (void)importSettings {
    _pickingEmoji = NO;
    _pickingSettings = YES;
    UIDocumentPickerViewController *p = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeJSON] asCopy:YES];
    p.delegate = self;
    p.allowsMultipleSelection = NO;
    [CLDPickerHost present:p from:self];
}

- (void)importSettingsFrom:(NSURL *)url {
    NSData *data = [NSData dataWithContentsOfURL:url];
    id obj = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    NSDictionary *settings = nil;
    if ([obj isKindOfClass:NSDictionary.class]) settings = [obj[@"settings"] isKindOfClass:NSDictionary.class] ? obj[@"settings"] : obj;
    NSUInteger n = settings ? [CLDSettings.shared importAll:settings] : 0;
    CLDLog(@"settings import: %lu keys from %@", (unsigned long)n, url.lastPathComponent);
    [self rebuild];
    [self applyChrome];
    [CLDSheet showActionsFrom:self title:(n ? CLDL(@"Настройки загружены") : CLDL(@"Не получилось"))
                     subtitle:(n ? [NSString stringWithFormat:CLDL(@"применено настроек: %lu. Шрифт и таббар — после перезапуска."), (unsigned long)n]
                                 : CLDL(@"это не файл настроек skytok"))
                      actions:@[CLDL(@"Понятно")] symbols:@[@"checkmark"] destructive:-1 onPick:^(__unused NSInteger i) {}];
}

- (void)applyChrome {
    CLDTheme *t = CLDTheme.shared;
    self.view.backgroundColor = t.bg;
    // 22.12 (owner: «убери градиент на фоне в меню мода… сам фон одного цвета, как в маргит»): one solid page colour
    self.glow.colors = @[ (id)t.bg.CGColor, (id)t.bg.CGColor ];
    UINavigationBar *bar = self.navigationController.navigationBar;
    bar.tintColor = t.menuAccent;
    // Without an explicit appearance iOS swaps in its default (light) bar once content
    // scrolls under it — the white strip at the top of the menu.
    // 0.83 (owner: «в меню слишком резкий переход сверху — сделай плавный переход из цвета в цвет»): the
    // bar was an opaque block of the page colour and the menu's glow began only BELOW it — a hard
    // edge. At the top the bar is now see-through and the page (glow included) runs up under it to the
    // screen's top; scrolled content passes under a soft blur in the page's tone, not a line.
    NSDictionary *titleAttrs = @{
        NSForegroundColorAttributeName: t.textPrimary,
        NSFontAttributeName: [t menuTitleOfSize:17 weight:UIFontWeightHeavy],
    };
    UINavigationBarAppearance *top = [UINavigationBarAppearance new];
    [top configureWithTransparentBackground];
    top.titleTextAttributes = titleAttrs;
    UINavigationBarAppearance *a = [UINavigationBarAppearance new];
    [a configureWithDefaultBackground];
    BOOL light = t.nothingLight || t.menuLight;
    a.backgroundEffect = [UIBlurEffect effectWithStyle:light ? UIBlurEffectStyleSystemChromeMaterialLight : UIBlurEffectStyleSystemChromeMaterialDark];
    a.backgroundColor = [t.bg colorWithAlphaComponent:t.design == CLDDesignGlass ? 0.45 : 0.85];
    if (t.design == CLDDesignGlass) {   // 21.12: no system blur in the glass menu (it turns solid with «Понижение прозрачности»)
        a.backgroundEffect = nil;
        a.backgroundColor = [t.bg colorWithAlphaComponent:0.86];
    }
    bar.tintColor = t.design == CLDDesignNothing ? t.textPrimary : t.menuAccent;
    self.overrideUserInterfaceStyle = light ? UIUserInterfaceStyleLight : UIUserInterfaceStyleDark;
    a.shadowColor = UIColor.clearColor;
    a.titleTextAttributes = titleAttrs;
    // 2.1.55 (owner: «добавь подложку под надпись «Настройки мода», чтобы не перекрывали её настройки»): the home screen gets
    // the same soft underlay as the pages once its content scrolls under the title (at the very top it stays see-through)
    bar.standardAppearance = a;
    bar.scrollEdgeAppearance = top;
    bar.compactAppearance = a;
    bar.compactScrollEdgeAppearance = top;
    self.extendedLayoutIncludesOpaqueBars = YES;
    self.edgesForExtendedLayout = UIRectEdgeAll;
    if (@available(iOS 15.0, *)) [self setContentScrollView:self.scroll forEdge:NSDirectionalRectEdgeTop];
    self.scroll.backgroundColor = UIColor.clearColor;
    BOOL glassSearch = !self.page && t.design == CLDDesignGlass && ![self searchInList];   // 22.12: else a blank plate over the brand
    _searchGlass.hidden = !glassSearch;
    _searchGlass.lightUI = YES;
    _searchGlass.tintAlpha = t.nothingLight || t.menuLight ? 0.55 : 0.10;
    [self updateTopScrim];
    self.search.backgroundColor = glassSearch ? UIColor.clearColor : t.usesBlur ? [UIColor colorWithWhite:1 alpha:0.08] : t.surface2;
    self.search.textColor = t.textPrimary;
    self.search.tintColor = t.menuAccent;
    self.search.keyboardAppearance = t.nothingLight || t.menuLight ? UIKeyboardAppearanceLight : UIKeyboardAppearanceDark;
    self.search.tintColor = t.design == CLDDesignNothing ? t.textPrimary : t.menuAccent;
    self.search.layer.borderWidth = CLDDesignerLook() ? 0 : 1;
    self.search.layer.borderColor = t.hairline.CGColor;
    self.search.font = [t menuFontOfSize:16 weight:UIFontWeightRegular];
    // 2.1.19 (owner: «в настройках мода в поиске убери кнопку «найти»»): a plain pill, the search runs as you type.
    self.search.layer.cornerRadius = 24;
    self.search.layer.cornerCurve = kCACornerCurveContinuous;
    self.search.clipsToBounds = YES;
    self.search.attributedPlaceholder = [[NSAttributedString alloc] initWithString:CLDL(@"Поиск по настройкам")
        attributes:@{NSForegroundColorAttributeName: t.textMuted}];
    if (self.search.rightView.tag == 4242) self.search.rightView = nil;
    self.search.rightViewMode = UITextFieldViewModeNever;
    self.search.clearButtonMode = UITextFieldViewModeWhileEditing;
    self.search.leftView.tintColor = t.textMuted;
}

#pragma mark - Панель владельца

- (void)ownerAskUID {
    __weak typeof(self) ws = self;
    [CLDSheet showTextFieldFrom:self title:CLDL(@"UID аккаунта TikTok") placeholder:CLDL(@"например 6912345678901234567") text:nil onDone:^(NSString *text) {
        NSString *uid = [CLDRegistry normalizeUID:text];
        if (uid) [ws ownerEditUID:uid name:nil];
    }];
}

- (void)ownerAskServer {
    __weak typeof(self) ws = self;
    [CLDSheet showTextFieldFrom:self title:CLDL(@"Сервер значков")
                    placeholder:@"https://skytok.site/badges.json" text:CLDRegistry.shared.serverURL onDone:^(NSString *text) {
        [CLDRegistry.shared setServerURL:text];
        [ws rebuild];
    }];
}

- (void)ownerAskToken {
    __weak typeof(self) ws = self;
    [CLDSheet showTextFieldFrom:self title:CLDL(@"Токен записи сервера")
                    placeholder:CLDL(@"токен из WRITE_TOKENS — пусто, чтобы удалить") text:nil onDone:^(NSString *text) {
        [CLDRegistry.shared setPublishToken:text];
        [ws rebuild];
    }];
}

- (NSString *)labelForUID:(NSString *)uid {
    NSString *n = [CLDRegistry.shared nameForUID:uid];
    return n ? [NSString stringWithFormat:@"@%@ · %@", n, uid] : uid;
}

// The granted list, a page at a time; each row says who granted.
- (void)ownerShowGrantedPage:(NSInteger)page {
    NSArray<NSString *> *uids = CLDRegistry.shared.allUIDs;
    NSInteger pages = MAX(1, ((NSInteger)uids.count + kGrantedPage - 1) / kGrantedPage);
    page = MIN(MAX(page, 0), pages - 1);
    NSRange r = NSMakeRange((NSUInteger)(page * kGrantedPage), MIN((NSUInteger)kGrantedPage, uids.count - (NSUInteger)(page * kGrantedPage)));
    NSArray<NSString *> *slice = uids.count ? [uids subarrayWithRange:r] : @[];
    NSMutableArray *titles = [NSMutableArray array], *symbols = [NSMutableArray array];
    for (NSString *u in slice) {
        NSString *by = [CLDRegistry.shared granterSummaryForUID:u];
        // User and granter only — the uid is in the row's own sheet.
        NSString *n = [CLDRegistry.shared nameForUID:u];
        NSString *who = n ? [@"@" stringByAppendingString:n] : u;
        [titles addObject:by ? [NSString stringWithFormat:@"%@ — %@", who, by] : who];
        [symbols addObject:@"person.crop.circle"];
    }
    BOOL prev = page > 0, next = page < pages - 1;
    if (next) { [titles addObject:CLDL(@"Следующая страница")]; [symbols addObject:@"chevron.right"]; }
    if (prev) { [titles addObject:CLDL(@"Предыдущая страница")]; [symbols addObject:@"chevron.left"]; }
    __weak typeof(self) ws = self;
    NSString *sub = uids.count ? [NSString stringWithFormat:CLDL(@"Страница %ld из %ld · всего %lu"), (long)page + 1, (long)pages, (unsigned long)uids.count]
                               : CLDL(@"Пока никому не выдано.");
    [CLDSheet showActionsFrom:self title:CLDL(@"Выданные") subtitle:sub actions:titles symbols:symbols destructive:-1 onPick:^(NSInteger i) {
        if (i >= 0 && i < (NSInteger)slice.count) [ws ownerEditUID:slice[i] name:nil];
        else if (next && i == (NSInteger)slice.count) [ws ownerShowGrantedPage:page + 1];
        else if (prev) [ws ownerShowGrantedPage:page - 1];
    }];
}

- (NSString *)nickForUID:(NSString *)u {
    NSDictionary *seen = CLDRegistry.shared.lastViewed;
    return [seen[@"uid"] isEqualToString:u] ? seen[@"nick"] : nil;
}

- (void)ownerEditUID:(NSString *)u name:(NSString *)name {
    NSMutableArray *titles = [NSMutableArray array];
    for (CLDBadgeDef *d in [CLDRegistry.shared badgeDefsForUID:u]) [titles addObject:d.grantedBy ? [NSString stringWithFormat:CLDL(@"%@ (выдал @%@)"), d.title, d.grantedBy] : d.title];
    NSString *summary = [CLDL(@"Бейджи: ") stringByAppendingString:titles.count ? [titles componentsJoinedByString:@", "] : CLDL(@"нет")];
    BOOL owner = CLDRegistry.shared.canCreateCustom;
    NSMutableArray *actions = [@[CLDL(@"Бейджи")] mutableCopy], *symbols = [@[@"star.circle"] mutableCopy];
    NSArray<CLDBadgeDef *> *customs = owner ? [CLDRegistry.shared customDefsForUID:u] : @[];
    if (owner) {
        [actions addObjectsFromArray:@[CLDL(@"Создать кастомный бейдж"), CLDL(@"Удалить всё")]];
        [symbols addObjectsFromArray:@[@"seal", @"trash"]];
        if (customs.count) { [actions addObject:CLDL(@"Картинка кастомного бейджа")]; [symbols addObject:@"photo"]; }
    }
    __weak typeof(self) ws = self;
    NSString *title = name ? [NSString stringWithFormat:@"@%@ · %@", name, u] : [self labelForUID:u];
    [CLDSheet showActionsFrom:self title:title subtitle:summary actions:actions symbols:symbols
                  destructive:(owner ? 2 : -1) onPick:^(NSInteger i) {
        if (i == 0) [ws ownerPickBadges:u name:name];
        else if (i == 1) [ws ownerCreateCustomFor:u name:name];
        else if (i == 2) { [CLDRegistry.shared removeUID:u]; [ws rebuild]; }
        else if (i == 3) [ws ownerPickPictureFor:u among:customs];
    }];
}

- (void)ownerPickPictureFor:(NSString *)u among:(NSArray<CLDBadgeDef *> *)customs {
    if (customs.count == 1) { [self pickBadgePicture:customs.firstObject.bid uid:u]; return; }
    NSMutableArray *names = [NSMutableArray array], *syms = [NSMutableArray array];
    for (CLDBadgeDef *d in customs) { [names addObject:d.title]; [syms addObject:@"seal"]; }
    __weak typeof(self) ws = self;
    [CLDSheet showActionsFrom:self title:CLDL(@"Какой бейдж") subtitle:nil actions:names symbols:syms destructive:-1 onPick:^(NSInteger i) {
        if (i >= 0 && i < (NSInteger)customs.count) [ws pickBadgePicture:customs[i].bid uid:u];
    }];
}

- (void)pickBadgePicture:(NSString *)cid uid:(NSString *)u {
    self.pickingBadge = @[u, cid];
    __weak typeof(self) ws = self;
    CLDPickPhoto(self, ^(UIImage *img) { [ws uploadBadgePicture:img]; });
}

- (void)uploadBadgePicture:(UIImage *)img {
    NSArray<NSString *> *pb = self.pickingBadge;
    self.pickingBadge = nil;
    if (pb.count != 2) return;
    __weak typeof(self) ws = self;
    [CLDRegistry.shared setImage:img forCustomBadge:pb[1] uid:pb[0] done:^(BOOL ok, NSString *msg) {
        [[UINotificationFeedbackGenerator new] notificationOccurred:ok ? UINotificationFeedbackTypeSuccess : UINotificationFeedbackTypeError];
        [CLDSheet showActionsFrom:ws title:(ok ? CLDL(@"Готово") : CLDL(@"Не получилось")) subtitle:msg actions:@[CLDL(@"Ок")] symbols:@[@"checkmark"]
                      destructive:-1 onPick:^(__unused NSInteger i) {}];
        [ws rebuild];
    }];
}

// Owner only: a one-off badge with its own name and description (the icon is shared).
// 2.1.127 (owner: «везде так сделай, а не по одному шагу»): name, description and «with a picture» in one window
- (void)ownerCreateCustomFor:(NSString *)u name:(NSString *)name {
    __weak typeof(self) ws = self;
    CLDPanel *p = [CLDPanel withTitle:CLDL(@"Новый бейдж")];
    UITextField *title = [p field:CLDL(@"Название, до 32 символов") text:nil];
    UITextField *desc = [p field:CLDL(@"Описание: за что выдан") text:nil];
    __block BOOL withPicture = NO;
    CLDSwitch *sw = [CLDSwitch new];
    UILabel *sl = [UILabel new];
    sl.text = CLDL(@"Своя картинка вместо печати");
    sl.font = [CLDTheme.shared menuFontOfSize:15 weight:UIFontWeightRegular];
    sl.textColor = CLDTheme.shared.textPrimary;
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[sl, sw]];
    row.alignment = UIStackViewAlignmentCenter;
    [sw addAction:[UIAction actionWithHandler:^(__unused UIAction *x) { withPicture = sw.on; }] forControlEvents:UIControlEventValueChanged];
    [p view:row height:44];
    __weak CLDPanel *wp = p;
    [p primary:CLDL(@"Создать") keepOpen:YES tap:^{
        NSString *t = [title.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!t.length) { [wp setError:CLDL(@"Нужно название")]; return; }
        [wp close];
        NSString *cid = [CLDRegistry.shared createCustomBadgeTitled:t desc:desc.text forUID:u name:name nick:[ws nickForUID:u]];
        [ws rebuild];
        if (!cid) return;
        [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
        if (withPicture) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [ws pickBadgePicture:cid uid:u]; });
    }];
    [p quiet:CLDL(@"Отмена") tap:nil];
    [p show];
}

- (void)ownerExport {
    UIPasteboard.generalPasteboard.string = [CLDRegistry.shared exportJSON];
    NSString *sub = CLDRegistry.shared.hasPublishToken
        ? CLDL(@"JSON скопирован. Автопубликация включена — вручную ничего делать не нужно.")
        : CLDL(@"JSON скопирован. Загрузи его на сервер значков — у всех обновится при следующем запуске.");
    [CLDSheet showActionsFrom:self title:CLDL(@"Экспорт") subtitle:sub actions:@[CLDL(@"Готово")] symbols:@[@"checkmark"]
                  destructive:-1 onPick:^(__unused NSInteger i) {}];
}

// What this account may toggle for `u`: catalog badges it can grant, plus `u`'s custom
// badges for the owner (to take them back).
- (void)ownerPickBadges:(NSString *)u name:(NSString *)name {
    NSMutableArray<NSString *> *ids = [NSMutableArray array];
    NSMutableArray *names = [NSMutableArray array], *states = [NSMutableArray array];
    NSArray<NSString *> *cur = [CLDRegistry.shared badgesForUID:u];
    for (NSString *bid in CLDRegistry.shared.catalogIDs) {
        if (![CLDRegistry.shared canGrant:bid]) continue;
        [ids addObject:bid];
        [names addObject:[CLDRegistry.shared badgeForID:bid].title ?: bid];
        [states addObject:@([cur containsObject:bid])];
    }
    for (CLDBadgeDef *d in [CLDRegistry.shared badgeDefsForUID:u]) {
        if (!d.custom || ![CLDRegistry.shared canGrant:d.bid]) continue;
        [ids addObject:d.bid];
        [names addObject:[d.title stringByAppendingString:CLDL(@" (кастомный)")]];
        [states addObject:@YES];
    }
    __weak typeof(self) ws = self;
    NSString *sub = CLDRegistry.shared.canCreateCustom ? CLDL(@"градиент ника приходит вместе с бейджем")
                                                       : CLDL(@"developer не выдаёт Owner, Developer и кастомные");
    [CLDSheet showSwitchListFrom:self title:[CLDL(@"Бейджи ") stringByAppendingString:[self labelForUID:u]] subtitle:sub
                           items:names states:states emptyText:CLDL(@"Нечего выдавать.") onToggle:^(NSInteger i, BOOL on) {
        [CLDRegistry.shared setBadge:ids[i] granted:on forUID:u name:name nick:[ws nickForUID:u]];
        [ws rebuild];
    }];
}

#pragma mark - Мои значки

- (void)pickMyBadges {
    NSString *me = [CLDRegistry.shared currentUID];
    NSArray<CLDBadgeDef *> *defs = me ? [CLDRegistry.shared badgeDefsForUID:me] : @[];
    NSMutableArray *names = [NSMutableArray array], *states = [NSMutableArray array], *leads = [NSMutableArray array];
    for (CLDBadgeDef *d in defs) {
        [names addObject:d.title];
        [states addObject:@(![CLDRegistry.shared isBadgeHidden:d.bid])];
        // 0.73 (owner: «добавь в этом меню превью каждого значка»): the chip itself, as it is drawn.
        CLDBadgeView *bv = [[CLDBadgeView alloc] initWithFrame:CGRectZero];
        [bv applyBadges:@[d]];
        CGFloat bw = MAX(24, [bv widthForHeight:24]);
        bv.frame = CGRectMake(0, 0, bw, 24);
        bv.userInteractionEnabled = NO;
        bv.translatesAutoresizingMaskIntoConstraints = NO;
        [bv.widthAnchor constraintEqualToConstant:bw].active = YES;
        [bv.heightAnchor constraintEqualToConstant:24].active = YES;
        [leads addObject:bv];
    }
    __weak typeof(self) ws = self;
    [CLDSheet showSwitchListFrom:self title:CLDL(@"Мои бейджи") subtitle:CLDL(@"вкл — значок видят все у твоего ника")
                           items:names leads:leads states:states emptyText:CLDL(@"Тебе пока не выдано значков.") onToggle:^(NSInteger i, BOOL on) {
        [CLDRegistry.shared setBadge:defs[i].bid hidden:!on];
        [ws publishVisibleBadges];
        [ws rebuild];
    }];
}

// 2.1.67: «Мои значки» — opens in place into the badges in the order everyone sees (CLDBadgeOrderList).
- (CLDRowView *)myBadgesRow:(NSArray<CLDBadgeDef *> *)myDefs {
    NSArray *have = CLDSocialMe([CLDRegistry.shared currentUID])[@"order"];
    NSArray<CLDBadgeDef *> *defs = myDefs;
    if ([have isKindOfClass:NSArray.class])
        defs = [defs sortedArrayWithOptions:NSSortStable usingComparator:^NSComparisonResult(CLDBadgeDef *a, CLDBadgeDef *b) {
            NSUInteger ia = [have indexOfObject:a.bid], ib = [have indexOfObject:b.bid];
            return ia == ib ? NSOrderedSame : ia < ib ? NSOrderedAscending : NSOrderedDescending;
        }];
    CLDRowView *head = [[CLDRowView alloc] initWithSymbol:@"heart.text.square" title:CLDL(@"Мои значки")
                                                 subtitle:CLDL(@"порядок и что показывать; сохраняется на сервере, видно всем")
                                                 trailing:CLDTrailingNone];
    head.disclosure = YES;
    if (!gFnOpen) gFnOpen = [NSMutableSet set];
    BOOL open = [gFnOpen containsObject:@"myBadges"];
    head.expanded = open;
    CLDBadgeOrderList *list = [[CLDBadgeOrderList alloc] initWithDefs:defs];
    __weak typeof(self) ws = self;
    __weak CLDRowView *whead = head;
    list.onChange = ^(NSArray<NSString *> *order) {
        NSMutableArray *vis = [NSMutableArray array];   // the hidden ones stay hidden for everyone (0.73)
        for (NSString *b in order) if (![CLDRegistry.shared isBadgeHidden:b] && vis.count < 29) [vis addObject:b];
        [vis addObject:@"_v"];
        objc_setAssociatedObject(whead, @selector(myBadgesRow:), vis, OBJC_ASSOCIATION_COPY_NONATOMIC);
        // a few taps in a row go out once
        [NSObject cancelPreviousPerformRequestsWithTarget:ws selector:@selector(sendMyBadgeOrder:) object:whead];
        [ws performSelector:@selector(sendMyBadgeOrder:) withObject:whead afterDelay:0.8];
        [NSNotificationCenter.defaultCenter postNotificationName:@"CLDSocialChanged" object:nil];
    };
    if (open) head.below = [[CLDFnBody alloc] initWithRows:@[(CLDRowView *)list]];
    head.onTap = ^{ [ws toggleDisclosure:whead key:@"myBadges" rows:@[(CLDRowView *)list]]; };
    return head;
}
- (void)sendMyBadgeOrder:(CLDRowView *)head {
    NSArray *vis = objc_getAssociatedObject(head, @selector(myBadgesRow:));
    if (!vis) return;
    __weak typeof(self) ws = self;
    __weak CLDRowView *wh = head;
    wh.subtitleOverride = CLDL(@"отправляю…");
    CLDSocialPublishMe(@{@"order": vis}, ^(BOOL ok, NSString *msg) {
        if (!ok && CLDSocialNeedsVerify()) { [ws socialDone:ok msg:msg]; return; }
        wh.subtitleOverride = ok ? CLDL(@"сохранено, видят все") : CLDL(@"нет сети: отправлю, когда появится");
        if (!ok) CLDSocialSyncSoon();
    });
}

// 2.1.54 (owner): a gradient of one's own, edited under its row (CLDNickGradEditor), for those who may have one.
- (CLDRowView *)ownGradientRow {
    NSString *me = [CLDRegistry.shared currentUID];
    if (!me || ![CLDRegistry.shared mayGradientUID:me]) return nil;
    NSDictionary *g = [CLDRegistry.shared myOwnGradient];
    CLDRowView *head = [[CLDRowView alloc] initWithSymbol:@"paintpalette" title:CLDL(@"Свой градиент")
                                                 subtitle:g ? CLDL(@"свои цвета, видят все") : CLDL(@"2–5 цветов на ник")
                                                 trailing:CLDTrailingNone];
    // 23.12 (owner, Saved 336508; the package's frame 10): in Material 3 the editor has a page of its own
    NSString *mdPage = CLDMd() ? [@"fn:" stringByAppendingString:CLDL(@"Свой градиент")] : nil;
    if (mdPage) {
        __weak typeof(self) wself = self;
        head = [[CLDRowView alloc] initWithSymbol:@"paintpalette" title:CLDL(@"Свой градиент")
                                         subtitle:g ? CLDL(@"свои цвета, видят все") : CLDL(@"2–5 цветов на ник") trailing:CLDTrailingChevron];
        head.onTap = ^{ [wself openFunctionPage:mdPage]; };
        if (![self.page isEqualToString:mdPage]) return head;
    }
    head.disclosure = !mdPage;
    if (!gFnOpen) gFnOpen = [NSMutableSet set];
    BOOL open = !mdPage && [gFnOpen containsObject:@"ownGrad"];
    head.expanded = open;
    NSString *nick = mdPage ? [self mdMyName] : [CLDRegistry.shared currentUsername] ?: @"skytok";
    CLDNickGradEditor *ed = [[CLDNickGradEditor alloc] initWithNick:nick gradient:g ?: @{}];
    id wornFont = CLDSocialMe([CLDRegistry.shared currentUID])[@"font"];
    if ([wornFont isKindOfClass:NSString.class]) ed.fontID = wornFont;   // 22.12: the preview in the nick font worn
    __weak typeof(self) ws = self;
    __weak CLDRowView *whead = head;
    __weak CLDNickGradEditor *wed = ed;
    if (mdPage) {
        ed.onCancel = ^{ [ws.navigationController popViewControllerAnimated:YES]; };
        if (![self.stack.arrangedSubviews.lastObject isKindOfClass:CLDNickGradEditor.class]) [self.stack addArrangedSubview:ed];
    }
    ed.onSave = ^(NSDictionary *gradient) {
        // 2.1.55 (owner: «зависает после «сетевое подключение потеряно» при установке градиента»): a failed send no longer
        // opens a window and rebuilds the page; the row says it, and the next sync sends it again (the server's copy is
        // compared at every sync, CLDSocial).
        [CLDRegistry.shared setMyOwnGradient:gradient];
        if (gradient && !CLDRegistry.shared.nickGradientOn) [CLDRegistry.shared setNickGradientOn:YES];
        [NSNotificationCenter.defaultCenter postNotificationName:@"CLDSocialChanged" object:nil];
        whead.subtitleOverride = CLDL(@"отправляю…");
        if (mdPage) [wed say:CLDL(@"отправляю…")];
        CLDSocialPublishMe(@{@"ng": gradient ?: (id)NSNull.null}, ^(BOOL ok, NSString *msg) {
            if (!ok && CLDSocialNeedsVerify()) { [ws socialDone:ok msg:msg]; return; }
            [[UINotificationFeedbackGenerator new] notificationOccurred:ok ? UINotificationFeedbackTypeSuccess : UINotificationFeedbackTypeWarning];
            // 15.12: the server takes a new gradient once a minute; the next sync sends it on its own
            BOOL soon = [msg isEqualToString:@"too_often"];
            NSString *how = ok ? CLDL(@"сохранено, видят все") : soon ? CLDL(@"меняется раз в минуту: отправлю чуть позже")
                                                                      : CLDL(@"нет сети: отправлю, когда появится");
            whead.subtitleOverride = how;
            if (!ok) CLDSocialSyncSoon();
            if (mdPage && ok && wed.window && ws.navigationController.topViewController == ws) [ws.navigationController popViewControllerAnimated:YES];
            else if (mdPage) [wed say:how];
        });
    };
    if (open) head.below = [[CLDFnBody alloc] initWithRows:@[(CLDRowView *)ed]];
    if (mdPage) return head;
    __weak CLDRowView *wh = head;
    head.onTap = ^{ [ws toggleDisclosure:wh key:@"ownGrad" rows:@[(CLDRowView *)ed]]; };
    return head;
}

- (NSString *)myGradientName {
    if (!CLDRegistry.shared.nickGradientOn) return CLDL(@"выключен");
    NSString *meUID = [CLDRegistry.shared currentUID];
    if (meUID && [CLDRegistry.shared mayGradientUID:meUID] && [CLDRegistry.shared myOwnGradient]) return CLDL(@"свой");   // 2.1.58 (owner)
    CLDUserStyle *st = [CLDRegistry.shared styleForUID:[CLDRegistry.shared currentUID]];
    // 2.1.23: the badge picked last is the answer (matching colours lagged behind and two badges could share them)
    NSString *pick = [CLDRegistry.shared pickedGradient];
    for (CLDBadgeDef *d in [CLDRegistry.shared badgeDefsForUID:[CLDRegistry.shared currentUID]])
        if (pick && [d.bid isEqualToString:pick] && st.hasNickColor && d.c1 == st.nickHex && d.c2 == st.nickHex2) return d.title;
    for (CLDBadgeDef *d in [CLDRegistry.shared badgeDefsForUID:[CLDRegistry.shared currentUID]])
        if (st.hasNickColor && d.c1 == st.nickHex && d.c2 == st.nickHex2) return d.title;
    return @"—";
}

- (void)pickMyGradient {
    NSMutableArray<CLDBadgeDef *> *defs = [NSMutableArray array];   // 2.1.58: every badge has its gradient again
    for (CLDBadgeDef *d in [CLDRegistry.shared badgeDefsForUID:[CLDRegistry.shared currentUID]]) if (!d.external) [defs addObject:d];
    if (!defs.count) {
        [CLDInfoCard showWithIcon:[UIImage cld_symbol:@"paintbrush" size:64 weight:UIImageSymbolWeightSemibold] tint:nil title:CLDL(@"Градиент ника")
                             body:CLDL(@"Градиент дают значки саппорта, разработчика, создателя и кастомный. Владелец может выдать его и отдельно.") details:nil];
        return;
    }
    NSMutableArray *options = [NSMutableArray array], *images = [NSMutableArray array];
    NSString *cur = [self myGradientName];
    NSInteger sel = -1;
    for (CLDBadgeDef *d in defs) {
        if ([d.title isEqualToString:cur]) sel = (NSInteger)options.count;
        [options addObject:d.title];
        [images addObject:CLDGradSwatch(d.c1, d.c2)];
    }
    __weak typeof(self) ws = self;
    [CLDSheet showOptionsFrom:self title:CLDL(@"Градиент ника") options:options images:images selected:sel onPick:^(NSInteger i) {
        [CLDRegistry.shared setPickedGradient:defs[i].bid];
        [CLDRegistry.shared setNickGradientOn:YES];
        if ([CLDRegistry.shared myOwnGradient]) {   // a badge's gradient picked: the own one steps aside (kept as a preset)
            [CLDRegistry.shared setMyOwnGradient:nil];
            CLDSocialPublishMe(@{@"ng": NSNull.null}, nil);
        }
        [ws rebuild];
        // 2.1.23: the nicknames on screen and the open profile take the new gradient now, not on their next redraw
        [NSNotificationCenter.defaultCenter postNotificationName:@"CLDSocialChanged" object:nil];
    }];
}

#pragma mark - Иконка приложения

// Alternate icons bundled by repack.sh (CFBundleAlternateIcons); nil = the main icon.
// 2.1.48 (owner: «добавь иконку с 16 фото, Sky, описание: облачная иконка от @alsonotjorik, и с 17 фото — keytok, облачные
// кнопки от @terraaworld»)
- (NSArray<NSString *> *)appIconIDs { return @[@"", @"apple", @"chat", @"sky", @"skyv2", @"stilllife", @"nyamno", @"konata", @"skt6", @"glass", @"skyyou", @"cloudsky", @"keytok"]; }
- (NSArray<NSString *> *)appIconNames { return @[CLDL(@"Стандартная"), @"Apple", CLDL(@"Чат skytok"), @"Sky TikTok", @"Sky TikTok V2", @"Still Life", CLDL(@"НямноTok!"), CLDL(@"Коната"), @"SKT 6", @"Liquid Glass", @"Skytok You", @"Sky", @"keytok"]; }
- (NSString *)appIconCredit:(NSString *)ident {
    if ([ident isEqualToString:@"cloudsky"]) return CLDL(@"Облачная иконка от @alsonotjorik");
    if ([ident isEqualToString:@"keytok"]) return CLDL(@"Облачные кнопки от @terraaworld");
    return nil;
}

- (NSString *)currentIconID {
    NSString *cur = UIApplication.sharedApplication.alternateIconName;
    if ([[self appIconIDs] containsObject:cur ?: @""] && cur.length) return cur;
    id saved = [CLDSettings.shared objectForKey:@"app.icon"];   // what we set last
    return [saved isKindOfClass:NSString.class] ? saved : @"";
}

- (NSString *)appIconName {
    NSString *cur = [self currentIconID];
    NSUInteger i = [[self appIconIDs] indexOfObject:cur];
    return i == NSNotFound ? cur : [self appIconNames][i];
}

// 22.12 (Nothing mockup «эффект»): the particle kinds drawn as little scenes — nothing, snow, leaves, rain, a picture — in
// template ink, so the chosen (light) card shows them dark
static NSArray<UIImage *> *CLDParticlePreviews(void) {
    NSMutableArray<UIImage *> *out = [NSMutableArray array];
    const CGFloat S = 84;
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(S, S)];
    for (NSInteger kind = 0; kind < 5; kind++) {
        UIImage *img = [r imageWithActions:^(UIGraphicsImageRendererContext *c) {
            [UIColor.blackColor set];
            __block uint32_t seed = 7 + (uint32_t)kind * 31;
            CGFloat (^rnd)(void) = ^CGFloat { seed = seed * 1103515245u + 12345u; return (CGFloat)((seed >> 8) & 0xFFFF) / 65535.0; };
            if (kind == 0) {   // off: an empty ring crossed
                UIBezierPath *p = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(22, 22, 40, 40)];
                [p moveToPoint:CGPointMake(28, 56)]; [p addLineToPoint:CGPointMake(56, 28)];
                p.lineWidth = 4; [p stroke];
            } else if (kind == 1) {   // snow: soft dots of several sizes
                for (int i = 0; i < 14; i++) {
                    CGFloat d = 4 + rnd() * 9, x = rnd() * (S - d), y = rnd() * (S - d);
                    [[UIColor colorWithWhite:0 alpha:0.45 + rnd() * 0.55] setFill];
                    [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(x, y, d, d)] fill];
                }
            } else if (kind == 2) {   // leaves
                UIImage *leaf = [UIImage cld_symbol:@"leaf.fill"];
                for (int i = 0; i < 7; i++) {
                    CGFloat d = 12 + rnd() * 10, x = rnd() * (S - d), y = rnd() * (S - d);
                    CGContextSaveGState(c.CGContext);
                    CGContextTranslateCTM(c.CGContext, x + d / 2, y + d / 2);
                    CGContextRotateCTM(c.CGContext, rnd() * M_PI * 2);
                    [[leaf imageWithTintColor:[UIColor colorWithWhite:0 alpha:0.5 + rnd() * 0.5]] drawInRect:CGRectMake(-d / 2, -d / 2, d, d)];
                    CGContextRestoreGState(c.CGContext);
                }
            } else if (kind == 3) {   // rain: slanted streaks
                for (int i = 0; i < 13; i++) {
                    CGFloat x = rnd() * S, y = rnd() * S, l = 10 + rnd() * 14;
                    UIBezierPath *p = [UIBezierPath bezierPath];
                    [p moveToPoint:CGPointMake(x, y)]; [p addLineToPoint:CGPointMake(x - l * 0.25, y + l)];
                    p.lineWidth = 2.6; p.lineCapStyle = kCGLineCapRound;
                    [[UIColor colorWithWhite:0 alpha:0.4 + rnd() * 0.6] setStroke];
                    [p stroke];
                }
            } else {   // a picture of one's own
                UIImage *ph = [UIImage cld_symbol:@"photo" size:36 weight:UIImageSymbolWeightSemibold];
                CGSize z = ph.size;
                [[ph imageWithTintColor:UIColor.blackColor] drawInRect:CGRectMake((S - z.width) / 2, (S - z.height) / 2, z.width, z.height)];
            }
        }];
        [out addObject:[img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate]];
    }
    return out;
}
- (void)pickAppIcon {
    if (!CLDIconsHere()) {
        [CLDSheet showActionsFrom:self title:CLDL(@"Иконки недоступны") subtitle:CLDL(@"В этой установке нет альтернативных иконок. Обнови SkyStore до 1.0.1 и пропатчи TikTok заново (или поставь готовый IPA).")
                          actions:@[CLDL(@"Понятно")] symbols:@[@"checkmark"] destructive:-1 onPick:^(__unused NSInteger i) {}];
        return;
    }
    NSMutableArray<UIImage *> *previews = [NSMutableArray array];
    for (NSString *ident in [self appIconIDs]) {
        UIImage *img = ident.length ? CLDResImage([@"cld_icon_" stringByAppendingString:ident]) : CLDResImage(@"cld_logo");
        UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(30, 30)];
        [previews addObject:[r imageWithActions:^(__unused UIGraphicsImageRendererContext *c) {
            [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, 30, 30) cornerRadius:7] addClip];
            if (img) [img drawInRect:CGRectMake(0, 0, 30, 30)];
            else { [CLDTheme.shared.menuAccent setFill]; UIRectFill(CGRectMake(0, 0, 30, 30)); }
        }]];
    }
    NSString *cur = [self currentIconID];
    __weak typeof(self) ws = self;
    void (^take)(NSInteger) = ^(NSInteger i) {
        NSString *ident = [ws appIconIDs][i];
        [UIApplication.sharedApplication setAlternateIconName:(ident.length ? ident : nil) completionHandler:^(NSError *e) {
            dispatch_async(dispatch_get_main_queue(), ^{
                // 2.1 (ТЗ §12: «убери предупреждение "Не удалось сменить иконку"»): a refusal from iOS (TrollStore's
                // «System» registration) only goes to the log; no alert.
                if (e) CLDLog(@"app icon: %@", e);
                else [CLDSettings.shared setObject:ident forKey:@"app.icon"];
                [ws rebuild];
            });
        }];
    };
    NSInteger at = (NSInteger)[[self appIconIDs] indexOfObject:cur];
    if (CLDTheme.shared.design == CLDDesignNothing) {   // 22.12 (Nothing mockup «иконка приложения»): big icons in a row
        NSMutableArray<UIImage *> *big = [NSMutableArray array];
        for (NSString *ident in [self appIconIDs]) {
            UIImage *img = ident.length ? CLDResImage([@"cld_icon_" stringByAppendingString:ident]) : CLDResImage(@"cld_logo");
            UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(84, 84)];
            [big addObject:[r imageWithActions:^(__unused UIGraphicsImageRendererContext *c) {
                if (img) [img drawInRect:CGRectMake(0, 0, 84, 84)];
                else { [CLDTheme.shared.menuAccent setFill]; UIRectFill(CGRectMake(0, 0, 84, 84)); }
            }]];
        }
        [CLDSheet showCardsFrom:self title:CLDL(@"Иконка приложения") images:big labels:[self appIconNames] selected:at onApply:take];
        return;
    }
    [CLDSheet showOptionsFrom:self title:CLDL(@"Иконка приложения") options:[self appIconNames] images:previews selected:at onPick:take];
}

// iOS only switches between icons shipped inside the app, so a picture of your own
// becomes a Home Screen shortcut instead: a configuration profile with a web clip that
// opens TikTok (snssdk1233://) under your image. Saved to Files; tapping it there
// downloads the profile, Settings → Profile Downloaded installs it.
- (void)pickCustomIconImage {
    __weak typeof(self) ws = self;
    CLDPickPhoto(self, ^(UIImage *img) { [ws shareIconProfileWithImage:img]; });
}

- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results {
    [picker dismissViewControllerAnimated:YES completion:nil];
    NSItemProvider *ip = results.firstObject.itemProvider;
    BOOL badge = self.pickingBadge != nil;
    if (![ip canLoadObjectOfClass:UIImage.class]) { self.pickingBadge = nil; return; }
    __weak typeof(self) ws = self;
    [ip loadObjectOfClass:UIImage.class completionHandler:^(id obj, __unused NSError *e) {
        if (![obj isKindOfClass:UIImage.class]) return;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (badge) [ws uploadBadgePicture:obj];
            else [ws shareIconProfileWithImage:obj];
        });
    }];
}

// 2.1.6 (owner: «свою иконку приложения прям из фоток выбрать, без файлов в папках»). iOS installs a Home Screen web
// clip only from a configuration profile that Safari downloads. The profile is served for one minute by the mod itself on
// the phone's own loopback address (127.0.0.1, a random port, nothing reaches the network) and Safari is opened on it:
// iOS answers «Профиль загружен», Settings installs it. No file goes through «Файлы».
// 2.1.69 (security audit, BUG #7): another app on the phone could read the profile (with the user's photo in it) by
// scanning loopback ports for that minute, and a silent client held the only accept forever. Now the address carries a
// one-time random path that nothing else knows, a request has two seconds to arrive, and the file is served once.
static int CLDServeOnce(NSData *body, NSString *type, NSString *token) {
    int fd = socket(AF_INET, SOCK_STREAM, 0);
    if (fd < 0) return 0;
    int yes = 1;
    setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &yes, sizeof yes);
    struct sockaddr_in a = {0};
    a.sin_len = sizeof a;
    a.sin_family = AF_INET;
    a.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    a.sin_port = 0;
    socklen_t len = sizeof a;
    if (bind(fd, (struct sockaddr *)&a, sizeof a) != 0 || listen(fd, 4) != 0 || getsockname(fd, (struct sockaddr *)&a, &len) != 0) { close(fd); return 0; }
    int port = ntohs(a.sin_port);
    UIApplication *app = UIApplication.sharedApplication;
    __block UIBackgroundTaskIdentifier task = [app beginBackgroundTaskWithName:@"cld.iconProfile" expirationHandler:^{ close(fd); }];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        CFAbsoluteTime until = CFAbsoluteTimeGetCurrent() + 60;
        int served = 0;
        int tries = 0;
        NSData *want = [[NSString stringWithFormat:@"GET /%@/", token] dataUsingEncoding:NSUTF8StringEncoding];
        while (CFAbsoluteTimeGetCurrent() < until && served < 1 && tries < 8) {
            fd_set set; FD_ZERO(&set); FD_SET(fd, &set);
            struct timeval tv = { 1, 0 };
            if (select(fd + 1, &set, NULL, NULL, &tv) <= 0) continue;
            int c = accept(fd, NULL, NULL);
            if (c < 0) break;
            tries++;
            struct timeval rt = { 2, 0 };
            setsockopt(c, SOL_SOCKET, SO_RCVTIMEO, &rt, sizeof rt);
            setsockopt(c, SOL_SOCKET, SO_SNDTIMEO, &rt, sizeof rt);
            int nosig = 1;
            setsockopt(c, SOL_SOCKET, SO_NOSIGPIPE, &nosig, sizeof nosig);
            char buf[2048];
            ssize_t got = recv(c, buf, sizeof buf, 0);
            if (got < (ssize_t)want.length || memcmp(buf, want.bytes, want.length) != 0) {
                const char *nope = "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n";
                send(c, nope, strlen(nope), 0);
                close(c);
                continue;
            }
            NSString *head = [NSString stringWithFormat:@"HTTP/1.1 200 OK\r\nContent-Type: %@\r\nContent-Length: %lu\r\nContent-Disposition: attachment; filename=\"skytok-icon.mobileconfig\"\r\nConnection: close\r\n\r\n",
                              type, (unsigned long)body.length];
            NSData *h = [head dataUsingEncoding:NSUTF8StringEncoding];
            send(c, h.bytes, h.length, 0);
            send(c, body.bytes, body.length, 0);
            close(c);
            served++;
        }
        close(fd);
        dispatch_async(dispatch_get_main_queue(), ^{ [app endBackgroundTask:task]; task = UIBackgroundTaskInvalid; });
    });
    return port;
}

- (void)shareIconProfileWithImage:(UIImage *)img {
    // Square 180 pt crop from the middle.
    CGFloat side = MIN(img.size.width, img.size.height);
    UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat defaultFormat];
    f.scale = 1;
    UIImage *icon = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(180, 180) format:f] imageWithActions:^(__unused UIGraphicsImageRendererContext *c) {
        CGFloat k = 180.0 / side;
        [img drawInRect:CGRectMake(-(img.size.width - side) / 2.0 * k, -(img.size.height - side) / 2.0 * k, img.size.width * k, img.size.height * k)];
    }];
    NSData *png = UIImagePNGRepresentation(icon);
    if (!png) return;
    NSString *clipUUID = NSUUID.UUID.UUIDString, *rootUUID = NSUUID.UUID.UUIDString;
    NSDictionary *profile = @{
        @"PayloadType": @"Configuration", @"PayloadVersion": @1,
        @"PayloadIdentifier": [@"com.skytok.icon." stringByAppendingString:rootUUID],
        @"PayloadUUID": rootUUID, @"PayloadDisplayName": CLDL(@"skytok — своя иконка"),
        @"PayloadDescription": CLDL(@"Ярлык на экран «Домой», открывает TikTok."),
        @"PayloadRemovalDisallowed": @NO,
        @"PayloadContent": @[ @{
            @"PayloadType": @"com.apple.webClip.managed", @"PayloadVersion": @1,
            @"PayloadIdentifier": [@"com.skytok.icon.clip." stringByAppendingString:clipUUID],
            @"PayloadUUID": clipUUID, @"PayloadDisplayName": @"skytok",
            @"Label": @"skytok", @"URL": @"snssdk1233://", @"Icon": png,
            @"IsRemovable": @YES, @"FullScreen": @YES, @"Precomposed": @YES, @"IgnoreManifestScope": @YES,
        } ],
    };
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:profile format:NSPropertyListXMLFormat_v1_0 options:0 error:nil];
    if (!data) return;
    [CLDSheet showActionsFrom:self title:CLDL(@"Своя иконка")
                     subtitle:CLDL(@"iOS меняет иконку приложения только на встроенные, поэтому твоя картинка станет ярлыком TikTok на экране «Домой». Нажми «Установить»: откроется Safari и загрузит профиль, затем Настройки → «Профиль загружен» → Установить. Старую иконку можно убрать в Библиотеку приложений.")
                      actions:@[CLDL(@"Установить"), CLDL(@"Отмена")] symbols:@[@"square.and.arrow.down", @"xmark"]
                  destructive:-1 onPick:^(NSInteger i) {
        if (i != 0) return;
        NSString *token = [NSUUID.UUID.UUIDString stringByReplacingOccurrencesOfString:@"-" withString:@""];
        int port = CLDServeOnce(data, @"application/x-apple-aspen-config", token);
        if (!port) { CLDLog(@"icon profile: no local port"); return; }
        NSURL *u = [NSURL URLWithString:[NSString stringWithFormat:@"http://127.0.0.1:%d/%@/skytok-icon.mobileconfig", port, token]];
        [UIApplication.sharedApplication openURL:u options:@{} completionHandler:nil];
    }];
}

#pragma mark - Огонёк

- (NSInteger)streakTimeIndex {
    NSInteger m = [CLDSettings.shared integerForKey:@"streak.sendMinute"];
    NSArray *mins = @[@0, @360, @540, @720, @900, @1080, @1260];
    NSUInteger i = [mins indexOfObject:@(m)];
    return i == NSNotFound ? 0 : (NSInteger)i;
}

- (NSString *)streakTimeName {
    NSArray *names = @[CLDL(@"В любое время"), @"06:00", @"09:00", @"12:00", @"15:00", @"18:00", @"21:00"];
    return names[[self streakTimeIndex]];
}

// 0.91: the people list reads TikTok afresh (nickname + days); stored contacts fill in the rest.
- (void)showStreakPeople {
    __weak typeof(self) ws = self;
    [CLDStreak.shared reloadAllStreaksWithPagination:NO completion:^(NSArray<CLDStreakContactEntry *> *entries, __unused BOOL ok) {
        CLDStreak *streak = CLDStreak.shared;
        NSMutableArray<NSString *> *uids = [NSMutableArray array];
        NSMutableArray *names = [NSMutableArray array], *states = [NSMutableArray array];
        for (CLDStreakContactEntry *e in entries) {
            if (!e.uid.length || [uids containsObject:e.uid]) continue;
            // 0.93 (owner: «огоньки, которых уже нет, не показывай»): an ended streak is not listed.
            if (e.status == CLDStreakDialogStatusExpired || e.days <= 0) continue;
            [uids addObject:e.uid];
            // 0.93 (owner: «вместо айди — юзернейм»): @handle first, then the name, never a bare id when TikTok knows more.
            NSString *who = e.username.length ? [@"@" stringByAppendingString:e.username]
                          : (e.nickname.length && ![e.nickname isEqualToString:e.uid] ? e.nickname : e.uid);
            [names addObject:[NSString stringWithFormat:@"%@ · 🔥 %ld", who, (long)e.days]];
            [states addObject:@([streak isConsented:e.uid])];
        }
        for (NSString *uid in (entries.count ? @[] : streak.knownUIDs)) {
            if ([uids containsObject:uid]) continue;
            id rec = [streak respondsToSelector:NSSelectorFromString(@"contacts")] ? [[streak valueForKey:@"contacts"] objectForKey:uid] : nil;
            if ([rec isKindOfClass:NSDictionary.class] && [rec[@"days"] integerValue] <= 0) continue;
            [uids addObject:uid];
            // 0.100: the stored @handle and days, never a bare id.
            NSString *un = [rec isKindOfClass:NSDictionary.class] && [rec[@"username"] isKindOfClass:NSString.class] ? rec[@"username"] : nil;
            NSString *who = un.length ? [@"@" stringByAppendingString:un] : [streak nameForUID:uid];
            NSInteger d = [rec isKindOfClass:NSDictionary.class] ? [rec[@"days"] integerValue] : 0;
            [names addObject:d > 0 ? [NSString stringWithFormat:@"%@ · 🔥 %ld", who, (long)d] : who];
            [states addObject:@([streak isConsented:uid])];
        }
        typeof(self) ss = ws;
        if (!ss) return;
        [CLDSheet showSwitchListFrom:ss title:CLDL(@"Кому продлевать") subtitle:CLDL(@"вкл — продлевать огонёк этому человеку")
                               items:names states:states
                           emptyText:CLDL(@"Пусто. Человек появится здесь, когда TikTok покажет огонёк с ним в чате.")
                            onToggle:^(NSInteger i, BOOL on) {
            [CLDStreak.shared setConsented:on forUID:uids[i]];
            [ws rebuild];
        }];
    }];
}

- (NSString *)streakContentName {
    CLDStreak *st = CLDStreak.shared;
    if (st.contentType != CLDStreakContentTypeSticker) return [CLDSettings.shared objectForKey:@"streak.text"] ?: @"🔥";
    for (CLDStreakStickerCandidate *c in st.ownStickers)
        if ([c.stickerID isEqualToString:st.selectedStickerID] && c.displayName.length) return c.displayName;
    return CLDL(@"стикер");
}
// 2.1.6: one sticker from the favourites, chosen on a grid of their pictures with the chosen one large on top.
void CLDShowStickerPicker(UIViewController *host, void (^done)(void));
- (void)pickStreakContent {
    __weak typeof(self) ws = self;
    CLDShowStickerPicker(self, ^{ [ws rebuild]; });
}

- (void)showStreakJournal {
    NSArray<NSString *> *lines = CLDStreak.shared.journalLines;
    NSString *preview = lines.count ? [[lines subarrayWithRange:NSMakeRange(0, MIN(lines.count, (NSUInteger)6))]
                                       componentsJoinedByString:@"\n"]
                                    : CLDL(@"Пока пусто.");
    __weak typeof(self) ws = self;
    [CLDSheet showActionsFrom:self title:CLDL(@"Журнал огонька") subtitle:preview
                      actions:@[CLDL(@"Собрать логи огонька"), CLDL(@"Скопировать журнал"), CLDL(@"Очистить журнал")]
                      symbols:@[@"ladybug", @"doc.on.doc", @"trash"] destructive:2 onPick:^(NSInteger i) {
        if (i == 0) {
            // One file that shows where detection breaks — the owner sends it to the developer.
            [CLDStreak.shared reloadAllStreaksWithPagination:NO completion:^(__unused NSArray *e, __unused BOOL ok) {
                [ws saveDiagnostic:[CLDStreak.shared diagnosticReport] name:@"skytok-streak.txt"];
            }];
        } else if (i == 1) UIPasteboard.generalPasteboard.string = [lines componentsJoinedByString:@"\n"];
        else if (i == 2) { [CLDStreak.shared clearJournal]; [ws rebuild]; }
    }];
}

// 0.93: the top feed tabs — a switch per tab TikTok has shown (on = shown). «Рекомендации» is never listed.
- (void)showTopTabsPicker {
    NSArray<NSString *> *keys = CLDTopTabsKnown();
    id h = [CLDSettings.shared objectForKey:@"hide.topTabs"];
    // 2.1.168: a tab hidden under its title in another language is the same tab (CLDTopTabCanon)
    NSString *CLDTopTabCanon(NSString *title);
    NSMutableSet *hidden = [NSMutableSet set];
    for (id t in [h isKindOfClass:NSArray.class] ? h : @[]) if ([t isKindOfClass:NSString.class]) [hidden addObject:CLDTopTabCanon(t)];
    NSMutableArray *names = [NSMutableArray array], *states = [NSMutableArray array];
    for (NSString *k in keys) {
        NSString *n = [k isEqualToString:@"live"] ? @"LIVE" : [k isEqualToString:@"search"] ? CLDL(@"Поиск")
                    : [[k substringToIndex:1].uppercaseString stringByAppendingString:[k substringFromIndex:1]];
        [names addObject:n];
        [states addObject:@(![hidden containsObject:CLDTopTabCanon(k)])];
    }
    __weak typeof(self) ws = self;
    [CLDSheet showSwitchListFrom:self title:CLDL(@"Вкладки сверху") subtitle:CLDL(@"выключи — вкладка уберётся из таббара TikTok; если не пропала — перезапусти")
                           items:names states:states
                       emptyText:CLDL(@"Открой ленту — вкладки появятся здесь.")
                        onToggle:^(NSInteger i, BOOL on) {
        id cur = [CLDSettings.shared objectForKey:@"hide.topTabs"];
        NSMutableSet *set = [NSMutableSet setWithArray:[cur isKindOfClass:NSArray.class] ? cur : @[]];
        for (NSString *t in set.allObjects) if ([t isKindOfClass:NSString.class] && [CLDTopTabCanon(t) isEqualToString:CLDTopTabCanon(keys[i])]) [set removeObject:t];
        if (!on) [set addObject:keys[i]];
        [CLDSettings.shared setObject:set.allObjects forKey:@"hide.topTabs"];
        [ws rebuild];
    }];
}

#pragma mark - Диагностика

// «Журнал мода» on «Что мод видел» (19.12, the reference's diary): «Копировать» and «Очистить» over the log's last lines, which
// scroll inside the card (the newest at the bottom).
- (UIView *)diaryBox {
    CLDTheme *t = CLDTheme.shared;
    UIView *box = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 300, 430)];
    UITextView *tv = [UITextView new];
    tv.editable = NO;
    tv.backgroundColor = [t.textPrimary colorWithAlphaComponent:0.05];
    tv.layer.cornerRadius = 14;
    tv.layer.cornerCurve = kCACornerCurveContinuous;
    tv.textContainerInset = UIEdgeInsetsMake(10, 8, 10, 8);
    tv.font = [UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightRegular];
    tv.textColor = t.textPrimary;
    NSString *all = [CLDLogger dump] ?: @"";
    NSArray *lines = [all componentsSeparatedByString:@"\n"];
    if (lines.count > 400) lines = [lines subarrayWithRange:NSMakeRange(lines.count - 400, 400)];
    tv.text = lines.count && all.length ? [lines componentsJoinedByString:@"\n"] : CLDL(@"Журнал пуст");
    tv.frame = CGRectMake(0, 54, 300, 376);
    tv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    __weak UITextView *wtv = tv;
    __weak typeof(self) ws = self;
    UIButton *(^pill)(NSString *, void (^)(void)) = ^UIButton *(NSString *title, void (^act)(void)) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        [b setTitle:title forState:UIControlStateNormal];
        b.titleLabel.font = [t menuFontOfSize:15 weight:UIFontWeightMedium];
        [b setTitleColor:t.accentPillFg forState:UIControlStateNormal];
        b.backgroundColor = t.accentPillBg;
        b.layer.cornerRadius = 22;
        b.layer.cornerCurve = kCACornerCurveContinuous;
        [b addAction:[UIAction actionWithHandler:^(__unused UIAction *x) { act(); }] forControlEvents:UIControlEventTouchUpInside];
        return b;
    };
    UIButton *copy = pill(CLDL(@"Копировать"), ^{
        UIPasteboard.generalPasteboard.string = [ws logReport];
        [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
        [ws devNote:CLDL(@"Скопировано")];
    });
    UIButton *clear = pill(CLDL(@"Очистить"), ^{
        [CLDLogger clear];
        wtv.text = CLDL(@"Журнал пуст");
        [[UIImpactFeedbackGenerator new] impactOccurred];
    });
    copy.frame = CGRectMake(0, 0, 146, 44);
    clear.frame = CGRectMake(154, 0, 146, 44);
    copy.autoresizingMask = UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleWidth;
    clear.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleWidth;
    for (UIView *v in @[copy, clear, tv]) [box addSubview:v];
    dispatch_async(dispatch_get_main_queue(), ^{   // the newest lines in view
        UITextView *v = wtv;
        if (v.text.length) [v scrollRangeToVisible:NSMakeRange(v.text.length - 1, 1)];
    });
    return box;
}

#pragma mark - Инструменты разработчика (бывшее «Дополнительно»)

- (void)showMore {
    NSString *custom = [self customFontName];
    NSMutableArray *actions = [@[CLDL(@"Скопировать логи"), CLDL(@"Поделиться логами"), CLDL(@"Очистить логи"), CLDL(@"Снимок интерфейса"),
                                 CLDL(@"Сканер IM-классов"), CLDL(@"Отчёт для разработчика"), CLDL(@"Скопировать отчёт текстом")] mutableCopy];
    NSMutableArray *symbols = [@[@"doc.on.doc", @"square.and.arrow.up", @"trash", @"rectangle.dashed",
                                 @"magnifyingglass", @"ladybug", @"doc.on.clipboard"] mutableCopy];
    // 2.0 (owner): «Флекс» — the element inspector and logs (CLDFlex.x). Always at index 7.
    BOOL flex = [CLDSettings.shared boolForKey:@"debug.flex"];
    [actions addObject:flex ? CLDL(@"Флекс: выключить") : CLDL(@"Флекс: включить")];
    [symbols addObject:@"scope"];
    [actions addObject:CLDL(@"Редактор флагов TikTok")];   // 2.1.4: index 8
    [symbols addObject:@"flag.2.crossed"];
    if (custom) { [actions addObject:CLDL(@"Удалить свой шрифт")]; [symbols addObject:@"xmark.circle"]; }
    __weak typeof(self) ws = self;
    [CLDSheet showActionsFrom:self title:CLDL(@"Диагностика")
                     subtitle:CLDL(@"Отчёт для разработчика: открой экран с багом, открой мод двумя пальцами и нажми — получится один файл, пришли его")
                      actions:actions symbols:symbols destructive:2 onPick:^(NSInteger i) {
        if (i == 0) UIPasteboard.generalPasteboard.string = [ws logReport];
        else if (i == 1) [ws shareLogs];
        else if (i == 2) [CLDLogger clear];
        else if (i == 3) [ws shareUISnapshot];
        else if (i == 4) CLDRuntimeScan(^(NSURL *file) { if (file) [ws shareFile:file]; });
        else if (i == 5) [ws shareDeveloperReport];
        else if (i == 6) [ws copyDeveloperReport];
        else if (i == 7) {
            [CLDSettings.shared setBool:!flex forKey:@"debug.flex"];
            if (!flex) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [CLDSheet showActionsFrom:ws title:CLDL(@"Флекс включён")
                                 subtitle:CLDL(@"Нажми кружок, потом любой элемент — появится его адрес, «Копировать» — и пришли его. Удержи кружок — журнал мода и сеть. Кружок можно перетаскивать.")
                                  actions:@[CLDL(@"Понятно")] symbols:@[@"checkmark"] destructive:-1 onPick:^(__unused NSInteger j) {}];
            });
        }
        else if (i == 8) [ws whenNoSheet:^{ CLDShowFlagsEditor(ws); } tries:0];
        else if (i == 9) [ws removeCustomFont];
    }];
}

// 0.60 (owner: the Files window hangs, so nothing could be sent): the same report and the freeze
// records go to the clipboard instead — paste into Telegram / Notes, no system window at all.
- (NSString *)developerReportText {
    NSMutableString *r = [NSMutableString stringWithString:[self logReport]];
    [r appendString:CLDL(@"\n==== журнал огонька ====\n")];
    [r appendString:[CLDStreak.shared.journalLines componentsJoinedByString:@"\n"]];
    [r appendString:CLDL(@"\n==== снимок экрана под меню ====\n")];
    [r appendString:self.uiSnapshot ?: CLDUIDump()];
    return r;
}
- (void)copyDeveloperReport {
    UIPasteboard.generalPasteboard.string = [self developerReportText];
    [CLDSheet showActionsFrom:self title:CLDL(@"Скопировано") subtitle:CLDL(@"Отчёт в буфере обмена — вставь его в сообщение или в «Заметки».")
                      actions:@[CLDL(@"Готово")] symbols:nil destructive:-1 onPick:^(__unused NSInteger i) {}];
}
// TikTok's view tree under the mod menu (whole screen), for the user to paste back.
static BOOL CLDIsOurs(UIView *v) {
    // Our small pieces inside TikTok's screens (the like heart, seek wave, story tile) stay in
    // the dump — 0.26 hid our heart from it; only our menu / sheets are left out.
    // 2.1.14: wide but low pieces (the tab bar capsule, the profile's buttons and chips) are in it too; the menu and
    // sheets are tall.
    if ([NSStringFromClass(v.class) hasPrefix:@"CLD"]) return v.bounds.size.height > 150;
    UIResponder *r = v.nextResponder;   // a view controller's root view
    if ([r isKindOfClass:UINavigationController.class]) r = ((UINavigationController *)r).viewControllers.firstObject;
    return [r isKindOfClass:UIViewController.class] && [NSStringFromClass(r.class) hasPrefix:@"CLD"];
}

static NSString *CLDHexCG(CGColorRef c) {
    if (!c) return @"-";
    CGFloat r = 0, g = 0, b = 0, a = 0;
    if (![[UIColor colorWithCGColor:c] getRed:&r green:&g blue:&b alpha:&a]) return @"?";
    return [NSString stringWithFormat:@"%02X%02X%02X/%.2f", (int)lround(r * 255), (int)lround(g * 255), (int)lround(b * 255), a];
}

// Every layer of an avatar (the story ring and outlines are layers, not views — 0.19–0.23 could
// not see what draws a ring). Ours are named cld.*.
static void CLDDumpLayer(CALayer *l, int depth, NSMutableString *out, NSUInteger *lines) {
    if (*lines > 1900 || depth > 70) return;   // depth is absolute (the avatar sits ~20 deep)
    CGRect w = [l convertRect:l.bounds toLayer:nil];
    NSString *who = [l.delegate isKindOfClass:UIView.class] ? NSStringFromClass([(id)l.delegate class]) : NSStringFromClass(l.class);
    NSMutableString *line = [NSMutableString stringWithFormat:@"%*sL %@%@ (%.0f,%.0f %.0fx%.0f)", depth, "", who,
                             l.name.length ? [NSString stringWithFormat:@" [%@]", l.name] : @"", w.origin.x, w.origin.y, w.size.width, w.size.height];
    if (l.hidden) [line appendString:@" HIDDEN"];
    if (l.opacity < 1) [line appendFormat:@" op=%.2f", l.opacity];
    if (l.backgroundColor && CGColorGetAlpha(l.backgroundColor) > 0) [line appendFormat:@" bg=%@", CLDHexCG(l.backgroundColor)];
    if (l.borderWidth > 0) [line appendFormat:@" border=%.1f/%@", l.borderWidth, CLDHexCG(l.borderColor)];
    if (l.cornerRadius > 0) [line appendFormat:@" r=%.0f%@", l.cornerRadius, l.masksToBounds ? @"c" : @""];
    if (l.contents) [line appendString:@" CONTENTS"];
    if ([l isKindOfClass:CAShapeLayer.class]) {
        CAShapeLayer *sh = (CAShapeLayer *)l;
        CGRect pb = sh.path ? CGPathGetBoundingBox(sh.path) : CGRectZero;
        [line appendFormat:@" path=%.0fx%.0f fill=%@ stroke=%@ lw=%.1f end=%.2f", pb.size.width, pb.size.height,
            CLDHexCG(sh.fillColor), CLDHexCG(sh.strokeColor), sh.lineWidth, sh.strokeEnd];
    }
    if ([l isKindOfClass:CAGradientLayer.class]) {
        NSMutableArray *cs = [NSMutableArray array];
        for (id c in ((CAGradientLayer *)l).colors) [cs addObject:CLDHexCG((__bridge CGColorRef)c)];
        [line appendFormat:@" colors=%@", [cs componentsJoinedByString:@","]];
    }
    if (l.mask) {
        CALayer *m = l.mask;
        CGRect pb = [m isKindOfClass:CAShapeLayer.class] && ((CAShapeLayer *)m).path ? CGPathGetBoundingBox(((CAShapeLayer *)m).path) : CGRectZero;
        [line appendFormat:@" MASK=%@%@ path=%.0fx%.0f", NSStringFromClass(m.class), m.name.length ? [NSString stringWithFormat:@"[%@]", m.name] : @"",
            pb.size.width, pb.size.height];
    }
    [out appendFormat:@"%@\n", line];
    (*lines)++;
    for (CALayer *sub in l.sublayers) CLDDumpLayer(sub, depth + 1, out, lines);
}

static int gLayerDumps;   // avatars dumped layer by layer in this dump

static void CLDDumpView(UIView *v, int depth, CGFloat top, NSMutableString *out, NSUInteger *lines) {
    {
        if (*lines > 1500 || depth > 45 || CLDIsOurs(v)) return;   // skip our own menu / sheets
        CGRect w = [v convertRect:v.bounds toView:nil];
        if (CGRectGetMaxY(w) < top || w.size.width < 1 || w.size.height < 1) return;
        CGFloat r = 0, g = 0, b = 0, a = 0;
        NSString *bg = [v.backgroundColor getRed:&r green:&g blue:&b alpha:&a]
            ? [NSString stringWithFormat:@" bg=%02X%02X%02X/%.2f", (int)(r * 255), (int)(g * 255), (int)(b * 255), a] : @"";
        NSString *text = [v respondsToSelector:@selector(text)] ? [(id)v text] : nil;
        if (![text isKindOfClass:NSString.class]) text = nil;
        // The font that really draws the text (YYLabel: the first run of its layout) — what a
        // "font not applied" report needs.
        NSString *fontNote = @"";
        @try {
            id font = nil;
            id layout = [v respondsToSelector:NSSelectorFromString(@"textLayout")] ? [v valueForKey:@"textLayout"] : nil;
            NSAttributedString *at = [layout respondsToSelector:@selector(text)] ? [layout valueForKey:@"text"] : nil;
            if ([at isKindOfClass:NSAttributedString.class] && at.length) {
                font = [at attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL];
                if (!text) text = at.string;
            }
            if (!font && text && [v respondsToSelector:@selector(font)]) font = [(id)v font];
            if ([font isKindOfClass:UIFont.class])
                fontNote = [NSString stringWithFormat:@" font=%@/%.0f", ((UIFont *)font).fontName, ((UIFont *)font).pointSize];
        } @catch (__unused NSException *e) {}
        [out appendFormat:@"%*s%@ (%.0f,%.0f %.0fx%.0f)%@%@%@%@%@%@\n", depth, "", NSStringFromClass(v.class),
            w.origin.x, w.origin.y, w.size.width, w.size.height,
            v.hidden ? @" HIDDEN" : @"", v.alpha < 1 ? [NSString stringWithFormat:@" a=%.2f", v.alpha] : @"", bg,
            v.layer.mask ? @" MASK" : @"",
            v.layer.cornerRadius > 0 ? [NSString stringWithFormat:@" r=%.0f%@", v.layer.cornerRadius, v.layer.masksToBounds ? @"c" : @""] : @"", [NSString stringWithFormat:@"%@%@", text.length ? [NSString stringWithFormat:@" '%@'", [text substringToIndex:MIN(30u, text.length)]] : @"", fontNote]];
        (*lines)++;
        if (v.hidden) return;
        NSString *cls = NSStringFromClass(v.class);
        if (gLayerDumps < 6 && ([cls isEqualToString:@"TTKStoryAvatarView"] || [cls containsString:@"AvatarRingView"])) {
            gLayerDumps++;
            CLDDumpLayer(v.layer, depth + 1, out, lines);
            return;   // its views are in the layer tree
        }
        for (UIView *s in v.subviews) CLDDumpView(s, depth + 1, top, out, lines);
    }
}

NSString *CLDUIDump(void) {
    NSMutableString *out = [NSMutableString stringWithString:@"skytok UI dump (whole screen)\n"];
    CGFloat top = 0;
    NSUInteger lines = 0;
    gLayerDumps = 0;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if (![s isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *win in ((UIWindowScene *)s).windows) {
            [out appendFormat:@"== %@ level=%.0f%@\n", NSStringFromClass(win.class), win.windowLevel, win.hidden ? @" HIDDEN" : @""];
            if (!win.hidden) CLDDumpView(win, 0, top, out, &lines);
        }
    }
    return out;
}

// Header (versions + feature flags) + the log ring; this is what the user pastes back.
- (NSString *)logReport {
    NSDictionary *info = NSBundle.mainBundle.infoDictionary;
    NSMutableString *r = [NSMutableString stringWithFormat:@"skytok log · TikTok %@ (%@) · iOS %@ · %@\n",
        info[@"CFBundleShortVersionString"], info[@"CFBundleVersion"],
        UIDevice.currentDevice.systemVersion, UIDevice.currentDevice.model];
    NSDictionary *all = [[NSUserDefaults alloc] initWithSuiteName:@"com.claudetok.ios.settings"].dictionaryRepresentation;
    // 2.1.69 (security audit, BUG #4): the account's transfer secret (social.secret.*) went into this file in the clear, and
    // people send it to the support chat. No secret, token or key is written here, whatever its prefix.
    NSArray *prefixes = @[@"feature.", @"font.", @"avatar.", @"motionBlur.", @"oled.", @"region.", @"streak.", @"social.", @"fun.", @"mood.", @"autoScroll.", @"like."];
    for (NSString *k in [all.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        NSString *lk = k.lowercaseString;
        if ([lk containsString:@"secret"] || [lk containsString:@"token"] || [lk containsString:@"key"] || [lk containsString:@"pass"] || [lk containsString:@"proof"]) continue;
        for (NSString *p in prefixes) if ([k hasPrefix:p]) { [r appendFormat:@"%@=%@\n", k, all[k]]; break; }
    }
    // 22.12 (the reference's Diagnostics): where the phone says it is and what TikTok is told — countries only. A profile or a
    // search that loads for some people and not for others may come down to these two disagreeing.
    // The phone's own country is read from its settings (AppleLocale), which the region hooks leave alone; what TikTok is
    // told is NSLocale's answer now.
    NSString *own = [[NSUserDefaults.standardUserDefaults stringForKey:@"AppleLocale"] componentsSeparatedByString:@"@"].firstObject;
    NSRange us = [own rangeOfString:@"_" options:NSBackwardsSearch];
    own = us.location != NSNotFound ? [own substringFromIndex:us.location + 1] : @"?";
    NSString *told = [NSLocale.currentLocale objectForKey:NSLocaleCountryCode] ?: @"?";
    [r appendFormat:@"region: phone %@ · TikTok is told %@%@ · %@\n", own, told,
        [CLDSettings.shared boolForKey:@"feature.regionSpoof"] ? @" (mod)" : @"",
        [CLDSettings.shared boolForKey:@"developer.mode"] ? @"developer mode" : @"user"];
    [r appendString:@"----\n"];
    [r appendString:[CLDLogger dump]];
    // 2.1.30: what the last crashes wrote (CLDCrashCatch.m), newest first.
    NSString *crashes = CLDCrashReportText(3);
    if (crashes) { [r appendString:CLDL(@"\n==== прошлые вылеты ====\n")]; [r appendString:crashes]; }
    return r;
}

- (void)shareLogs {
    [self saveDiagnostic:[self logReport] name:@"skytok-log.txt"];   // Files window, pick a folder
}

// Everything a bug report needs in one file: versions + settings + the log, the streak
// journal, and the screen under the menu (with the fonts that draw each text).
- (void)shareDeveloperReport {
    NSMutableString *r = [NSMutableString stringWithString:[self logReport]];
    [r appendString:CLDL(@"\n==== журнал огонька ====\n")];
    [r appendString:[CLDStreak.shared.journalLines componentsJoinedByString:@"\n"]];
    [r appendString:CLDL(@"\n==== снимок экрана под меню ====\n")];
    [r appendString:self.uiSnapshot ?: CLDUIDump()];
    [self saveDiagnostic:r name:@"skytok-report.txt"];
}

- (void)shareUISnapshot {
    [self saveDiagnostic:self.uiSnapshot ?: CLDUIDump() name:@"skytok-ui.txt"];
}

// Saved to the app's own Documents/skytok (0.42): with UIFileSharingEnabled the folder is in
// the Files app (На iPhone → TikTok → skytok) — a way to get the report out with no system
// file window inside TikTok at all (those hang on the owner's phone; the cause is not known).
// 0.57 (owner: «нужно, чтобы открывался проводник и ты выбирал, куда сохранить»): the file is
// written to a temporary folder and the system Files window opens at once in export mode — pick
// any folder, «Сохранить». 0.58: no silent copy anywhere (owner) — only where you choose.
- (void)saveDiagnostic:(NSString *)text name:(NSString *)name {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSError *err = nil;
    NSURL *tmpDir = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"skytok-export"] isDirectory:YES];
    [fm createDirectoryAtURL:tmpDir withIntermediateDirectories:YES attributes:nil error:nil];
    NSURL *file = [tmpDir URLByAppendingPathComponent:name];
    [fm removeItemAtURL:file error:nil];
    // 2.1.78 (owner: «не удалось сохранить файл skytok-ui.txt, используя кодировку текста Unicode (UTF-8)»): a dump cut in the
    // middle of an emoji holds half of it, which UTF-8 cannot write; such a half is written as «?» now
    NSData *bytes = [text ?: @"" dataUsingEncoding:NSUTF8StringEncoding allowLossyConversion:YES] ?: [NSData data];
    BOOL saved = [bytes writeToURL:file options:NSDataWritingAtomic error:&err];
    if (!saved) {
        [CLDSheet showActionsFrom:self title:CLDL(@"Ошибка сохранения") subtitle:err.localizedDescription
                          actions:@[CLDL(@"Скопировать текст"), CLDL(@"Закрыть")] symbols:nil destructive:-1 onPick:^(NSInteger i) {
            if (i == 0) UIPasteboard.generalPasteboard.string = text;
        }];
        return;
    }
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initForExportingURLs:@[file] asCopy:YES];
    picker.shouldShowFileExtensions = YES;
    CLDLog(@"export: opening Files to save %@", name);
    [CLDPickerHost present:picker from:self];
}
- (void)shareFile:(NSURL *)url {
    UIActivityViewController *vc = [[UIActivityViewController alloc] initWithActivityItems:@[url] applicationActivities:nil];
    vc.popoverPresentationController.sourceView = self.view;
    vc.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMaxY(self.view.bounds) - 40, 1, 1);
    [self presentWhenFree:vc tries:0];   // a closing sheet made it silently fail now and then
}

#pragma mark - Обложки и конаты

- (NSString *)languageName {
    NSDictionary *n = @{@"en": @"English", @"ru": @"Русский", @"uk": @"Українська", @"be": @"Беларуская", @"kk": @"Қазақша"};
    NSString *set = [CLDSettings.shared objectForKey:@"app.language"];
    NSString *name = n[CLDLang()] ?: @"English";
    if (![set isKindOfClass:NSString.class] || !n[set]) return [NSString stringWithFormat:@"%@ · %@", CLDL(@"как в TikTok"), name];
    return name;
}

// «Офлайн-видео» убрано из меню (0.54) — выбор теперь в самом экране TikTok «Видео офлайн»
// (CLDExtras.x, карточка-футер под списком TikTok).

// 0.70: where the new tab bar's «+» goes (tabbar.plus; CLDM3Hook.x).
- (NSArray<NSString *> *)plusModeNames {
    return @[CLDL(@"В таббаре"), CLDL(@"Скрыть"), CLDL(@"Сверху слева"), CLDL(@"Сверху справа")];
}
- (NSString *)plusModeName { return [self nameIn:[self plusModeNames] at:[CLDSettings.shared integerForKey:@"tabbar.plus"]]; }

// 0.71 (owner: «в настройках кнопки «+» сделай превью, где она будет»): a little phone for each
// choice — the top row (LIVE · tabs · search), the capsule tab bar, and the «+» where it goes.
- (UIImage *)plusPreviewImage:(NSInteger)mode {
    CLDTheme *t = CLDTheme.shared;
    CGSize sz = CGSizeMake(40, 56);
    return [[[UIGraphicsImageRenderer alloc] initWithSize:sz] imageWithActions:^(__unused UIGraphicsImageRendererContext *c) {
        UIColor *acc = t.menuAccent, *muted = [t.textMuted colorWithAlphaComponent:0.6];
        CGRect phone = CGRectMake(2, 1, sz.width - 4, sz.height - 2);
        [[UIColor colorWithWhite:0 alpha:0.35] setFill];
        [[UIBezierPath bezierPathWithRoundedRect:phone cornerRadius:7] fill];
        [[t.textMuted colorWithAlphaComponent:0.45] setStroke];
        UIBezierPath *edge = [UIBezierPath bezierPathWithRoundedRect:phone cornerRadius:7];
        edge.lineWidth = 1; [edge stroke];
        // top row: LIVE, two tab titles, search
        [muted setFill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(6, 6, 3.5, 3.5)] fill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(12, 6.5, 6, 2.5) cornerRadius:1.2] fill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(20, 6.5, 8, 2.5) cornerRadius:1.2] fill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(sz.width - 9.5, 6, 3.5, 3.5)] fill];
        // the capsule tab bar
        CGRect cap = CGRectMake(5, sz.height - 11, sz.width - 10, 7);
        [t.surface2 setFill];
        [[UIBezierPath bezierPathWithRoundedRect:cap cornerRadius:3.5] fill];
        NSInteger n = mode == 0 ? 5 : 4;
        CGFloat step = cap.size.width / n;
        for (NSInteger i = 0; i < n; i++) {
            CGFloat x = cap.origin.x + step * (i + 0.5);
            if (mode == 0 && i == 2) {
                [acc setFill];
                [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(x - 3, cap.origin.y + 0.5, 6, 6) cornerRadius:2] fill];
                continue;
            }
            [muted setFill];
            [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(x - 1.4, cap.origin.y + 2.1, 2.8, 2.8)] fill];
        }
        if (mode >= 2) {   // under LIVE (left) or search (right)
            CGFloat x = mode == 2 ? 5 : sz.width - 13;
            [acc setFill];
            [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(x, 12.5, 8, 8)] fill];
            [t.bg setFill];
            [[UIBezierPath bezierPathWithRect:CGRectMake(x + 3.4, 14, 1.2, 5)] fill];
            [[UIBezierPath bezierPathWithRect:CGRectMake(x + 1.5, 15.9, 5, 1.2)] fill];
        }
    }];
}

// 0.84: frame kinds offered — none, the pictures, then one per badge the user holds (101…).
extern NSInteger CLDBadgeFrameKind(NSString *bid);
- (NSArray<NSNumber *> *)frameKinds {
    NSMutableArray *k = [NSMutableArray array];
    for (NSUInteger i = 0; i < [self frameNames].count; i++) [k addObject:@(i)];
    NSString *me = [CLDRegistry.shared currentUID];
    for (NSString *bid in me ? [CLDRegistry.shared badgesForUID:me] : @[]) {
        NSInteger kind = CLDBadgeFrameKind(bid);
        if (kind) [k addObject:@(kind)];
    }
    return k;
}
- (NSString *)frameNameFor:(NSInteger)kind {
    if (kind > 100) {
        NSArray *ids = CLDRegistry.shared.catalogIDs;
        NSString *bid = kind - 101 < (NSInteger)ids.count ? ids[(NSUInteger)(kind - 101)] : nil;
        CLDBadgeDef *d = [CLDRegistry.shared badgeForID:bid];
        return [NSString stringWithFormat:CLDL(@"За бейдж «%@»"), d.title ?: bid ?: @"?"];
    }
    return [self nameIn:[self frameNames] at:kind];
}
- (NSString *)autoPhotoSummary {
    if (![CLDSettings.shared boolForKey:@"autoScroll.photos"]) return CLDL(@"не листать");
    double v = [[CLDSettings.shared objectForKey:@"autoScroll.photoSeconds"] doubleValue] ?: 3;
    return [NSString stringWithFormat:CLDL(@"%.0f с"), v];
}
- (NSString *)autoScrollSummary {
    if ([CLDSettings.shared integerForKey:@"autoScroll.mode"] == 1) return CLDL(@"целиком");
    double v = [[CLDSettings.shared objectForKey:@"autoScroll.seconds"] doubleValue] ?: 15;
    return [NSString stringWithFormat:CLDL(@"%.0f с"), v];
}
- (NSArray<NSString *> *)frameNames {
    // 0.69 (owner): «Котик» is «Мэй Мэй» now; Yui Hirasawa and Boykisser added.
    return @[CLDL(@"Без рамки"), CLDL(@"Коната"), CLDL(@"Мэй Мэй"), CLDL(@"Юи Хирасава"), CLDL(@"Бойкиссер")];   // index = avatar.frame
}

- (NSString *)styleName { return CLDTheme.shared.designName; }
- (NSArray<NSString *> *)designNames { return @[@"Material 3", @"Liquid Glass", @"Nothing UI"]; }
// 0.85: a small preview of each design system for the picker.
- (UIImage *)designPreview:(NSInteger)i {
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(30, 30)];
    UIColor *acc = CLDTheme.shared.menuAccent;
    return [r imageWithActions:^(__unused UIGraphicsImageRendererContext *c) {
        if (i == 1) {
            UIBezierPath *bg = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(1, 7, 28, 16) cornerRadius:8];
            [[acc colorWithAlphaComponent:0.35] setFill]; [bg fill];
            [[UIColor colorWithWhite:1 alpha:0.75] setStroke]; bg.lineWidth = 1; [bg stroke];
            [[UIColor colorWithWhite:1 alpha:0.9] setFill];
            [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(4, 10, 12, 10) cornerRadius:5] fill];
        } else if (i == 2) {
            [UIColor.blackColor setFill]; [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(1, 1, 28, 28) cornerRadius:7] fill];
            [UIColor.whiteColor setFill];
            for (int y = 0; y < 3; y++) for (int x = 0; x < 3; x++) [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(7 + x * 6, 7 + y * 6, 3.5, 3.5)] fill];
            [[CLDTheme colorFromHex:0xD71921] setFill]; [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(21, 4, 5, 5)] fill];
        } else {
            [acc setFill]; [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(1, 7, 28, 16) cornerRadius:8] fill];
            [[acc colorWithAlphaComponent:0.45] setFill];
            [UIColor.whiteColor setFill]; [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(4, 10, 12, 10) cornerRadius:5] fill];
        }
    }];
}

#pragma mark - Мой ник и мои значки (me.json)

- (NSArray<NSString *> *)paletteHex { return @[@"", @"#FF453A", @"#FF9F0A", @"#FFD60A", @"#30D158", @"#64D2FF", @"#0A84FF", @"#BF5AF2", @"#FF6FB5"]; }
- (NSArray<NSString *> *)paletteNames {
    return @[CLDL(@"Обычный"), CLDL(@"Красный"), CLDL(@"Оранжевый"), CLDL(@"Жёлтый"), CLDL(@"Зелёный"), CLDL(@"Голубой"), CLDL(@"Синий"), CLDL(@"Фиолетовый"), CLDL(@"Розовый")];
}

- (NSString *)myColorName {
    NSString *c = CLDSocialMe([CLDRegistry.shared currentUID])[@"color"];
    if (![c isKindOfClass:NSString.class] || !c.length) return CLDL(@"Обычный");
    NSUInteger i = [[self paletteHex] indexOfObject:c];
    return i == NSNotFound ? c : [self paletteNames][i];
}

- (void)socialDone:(BOOL)ok msg:(NSString *)msg {
    __weak typeof(self) ws = self;
    if (!ok && CLDSocialNeedsVerify()) {   // 2.1.40: not verified (or the server dropped the token): verify, then do it again
        CLDVerifyPresent(self, ^(__unused BOOL v) { [ws rebuild]; });
        return;
    }
    [[UINotificationFeedbackGenerator new] notificationOccurred:ok ? UINotificationFeedbackTypeSuccess : UINotificationFeedbackTypeError];
    if (!ok && CLDSocialLastWasOtherDevice()) {
        // 2.1.9: the account is held by another device (or another install): ask for the binding, or take the code.
        [CLDSheet showActionsFrom:self title:CLDL(@"Аккаунт на другом устройстве") subtitle:msg
                          actions:@[CLDL(@"Попросить перепривязку"), CLDL(@"Ввести код с другого устройства"), CLDL(@"Закрыть")]
                          symbols:@[@"arrow.triangle.2.circlepath", @"keyboard", @"xmark"] destructive:-1 onPick:^(NSInteger i) {
            if (i == 1) { [ws enterTransferCode]; return; }
            if (i != 0) return;
            CLDSocialRequestRebind(^(BOOL sent, NSString *m) {
                [CLDSheet showActionsFrom:ws title:sent ? CLDL(@"Запрос отправлен") : CLDL(@"Не получилось")
                                 subtitle:sent ? CLDL(@"Админы SkyTok увидят его в Telegram-боте. Когда привяжут, просто повтори изменение. Если ждать не хочется, напиши в бот @SkyTok_Robot.") : m
                                  actions:@[CLDL(@"Понятно")] symbols:@[sent ? @"paperplane" : @"exclamationmark.triangle"] destructive:-1 onPick:^(__unused NSInteger k) {}];
            });
        }];
    } else if (!ok) [CLDSheet showActionsFrom:self title:CLDL(@"Не получилось") subtitle:msg actions:@[CLDL(@"Ок")] symbols:@[@"exclamationmark.triangle"]
                                  destructive:-1 onPick:^(__unused NSInteger i) {}];
    [self rebuild];
}

// 22.12 (owner: «шрифты ника… все как в эталоне»): the reference's picker — your name in the font worn, then every font as a
// cell with your name in it (dimmed with a lock when not yours: supporters have them all, a promo code gives one)
// 23.12: the package's frame 11: a page of its own, the choice is worn at once.
- (void)mdLayNickFonts {
    NSString *me = [CLDRegistry.shared currentUID];
    NSArray<NSString *> *held = CLDNickFontIDsAllowed(), *ids = CLDNickFontIDs();
    NSString *(^worn)(void) = ^NSString *{
        NSString *cur = CLDSocialMe(me)[@"font"];
        return [cur isKindOfClass:NSString.class] && [ids containsObject:cur] ? cur : @"";
    };
    CLDM3Picture *pic = [self mdPicture:CLDM3PicFont];
    CLDNickFontGrid *grid = [[CLDNickFontGrid alloc] initWithName:[self mdMyName] ids:ids held:held worn:worn()];
    [grid.heightAnchor constraintEqualToConstant:[grid heightForWidth:0]].active = YES;
    [self mdPut:[self cardWithRows:@[[self previewRow:pic height:pic.height]]] gap:8];
    [self mdPut:grid gap:12];
    if (held.count < ids.count) [self mdPut:[self mdNote:CLDL(@"Шрифты доступны по коду или за поддержку SkyTok.")] gap:12];
    __weak typeof(self) ws = self;
    __weak CLDNickFontGrid *wg = grid;
    __weak CLDM3Picture *wpic = pic;
    grid.onLocked = ^(NSString *fid) {
        CLDPanel *p = [[CLDPanel withTitle:CLDNickFontName(fid) ?: CLDL(@"Шрифт ника")]
                       subtitle:CLDL(@"Все шрифты ника есть у поддержавших SkyTok. Отдельный шрифт дают промокодом.")];
        [p primary:CLDL(@"Поддержать SkyTok") keepOpen:NO tap:^{ [ws openSection:CLDL(@"Пожертвования") from:nil]; }];
        [p quiet:CLDL(@"Ввести подарочный код") tap:^{ if (ws) CLDPromoPresent(ws, ^{ [ws rebuild]; }); }];
        [p quiet:CLDL(@"Закрыть") tap:nil];
        [p show];
    };
    grid.onPick = ^(NSString *fid) {
        [wg wear:fid];
        wpic.title = [ws mdNick:24 wght:700 badges:NO font:fid];
        CLDSocialPublishMe(@{ @"font": fid.length ? fid : (id)NSNull.null }, ^(BOOL ok, NSString *msg) {
            if (!ok) { [wg wear:worn()]; wpic.title = [ws mdNick:24 wght:700 badges:NO]; }
            [ws socialDone:ok msg:msg];
        });
    };
}
- (void)pickNickFont {
    if (CLDMd()) { [self openFunctionPage:[@"fn:" stringByAppendingString:CLDL(@"Шрифт ника")]]; return; }
    NSString *me = [CLDRegistry.shared currentUID];
    NSArray<NSString *> *held = CLDNickFontIDsAllowed();   // 2.1.79: a promo's fonts for those without the badge
    NSString *cur = CLDSocialMe(me)[@"font"];
    NSString *worn = [cur isKindOfClass:NSString.class] && [CLDNickFontIDs() containsObject:cur] ? cur : @"";
    NSString *name = [CLDRegistry.shared nickForUID:me] ?: [CLDRegistry.shared currentUsername] ?: @"SkyTok";
    CLDNickFontGrid *grid = [[CLDNickFontGrid alloc] initWithName:name ids:CLDNickFontIDs() held:held worn:worn];
    CLDPanel *p = [CLDPanel withTitle:CLDL(@"Шрифт ника")];
    [p view:grid height:[grid heightForWidth:0]];
    [p quiet:CLDL(@"Закрыть") tap:nil];
    __weak typeof(self) ws = self;
    __weak CLDPanel *wp = p;
    grid.onLocked = ^(__unused NSString *fid) {
        [wp setError:CLDL(@"Все шрифты ника есть у поддержавших SkyTok. Отдельный шрифт дают промокодом.")];
    };
    grid.onPick = ^(NSString *fid) {
        [wp close];
        CLDSocialPublishMe(@{ @"font": fid.length ? fid : (id)NSNull.null }, ^(BOOL ok, NSString *msg) { [ws socialDone:ok msg:msg]; });
    };
    [p show];
}
- (void)pickMyColor {
    NSMutableArray *sw = [NSMutableArray arrayWithObject:UIColor.clearColor];
    for (NSString *h in [[self paletteHex] subarrayWithRange:NSMakeRange(1, [self paletteHex].count - 1)]) [sw addObject:[CLDTheme colorFromHex:(uint32_t)strtoul(h.UTF8String + 1, NULL, 16)]];
    NSMutableArray *names = [[self paletteNames] mutableCopy];
    [names addObject:CLDL(@"Свой (#RRGGBB)…")];
    [sw addObject:UIColor.grayColor];
    __weak typeof(self) ws = self;
    [CLDSheet showOptionsFrom:self title:CLDL(@"Цвет ника") options:names swatches:sw selected:-1 onPick:^(NSInteger i) {
        if (i == (NSInteger)names.count - 1) {
            // 0.84 (owner: «при выборе своего цвета ника — палитра, а то сейчас всё зависает»).
            [ws pickColorForKey:@"_nickColor" title:CLDL(@"Цвет ника")];
            return;
        }
        NSString *h = [ws paletteHex][(NSUInteger)i];
        // 2.1.62: a colour picked turns the gradient off (here and for everyone); «Обычный» leaves it as it was
        if (h.length) [CLDRegistry.shared setNickGradientOn:NO];
        CLDSocialPublishMe(@{@"color": h.length ? h : NSNull.null, @"grad": @([CLDRegistry.shared nickGradientOn])},
                           ^(BOOL ok, NSString *msg) { [ws socialDone:ok msg:msg]; });
    }];
}

// 0.73 (owner: «я отключаю значки, но остальные всё равно их видят»): the hidden ones were hidden on
// this phone only. The badges shown go to me.json as the order, marked "_v" = «exactly these» — every
// skytok (0.73+) then shows only those, in that order. (The badges server takes "order" as it is.)
- (NSArray<NSString *> *)visibleBadgeOrder {
    NSString *me = [CLDRegistry.shared currentUID];
    NSArray<CLDBadgeDef *> *defs = me ? [CLDRegistry.shared badgeDefsForUID:me] : @[];
    NSArray *have = CLDSocialMe(me)[@"order"];
    if ([have isKindOfClass:NSArray.class])
        defs = [defs sortedArrayWithOptions:NSSortStable usingComparator:^NSComparisonResult(CLDBadgeDef *a, CLDBadgeDef *b) {
            NSUInteger ia = [have indexOfObject:a.bid], ib = [have indexOfObject:b.bid];
            return ia == ib ? NSOrderedSame : ia < ib ? NSOrderedAscending : NSOrderedDescending;
        }];
    NSMutableArray *out = [NSMutableArray array];
    for (CLDBadgeDef *d in defs) if (![CLDRegistry.shared isBadgeHidden:d.bid] && out.count < 29) [out addObject:d.bid];
    [out addObject:@"_v"];
    return out;
}
- (void)publishVisibleBadges {
    __weak typeof(self) ws = self;
    CLDSocialPublishMe(@{@"order": [self visibleBadgeOrder]}, ^(BOOL ok, NSString *msg) { if (!ok) [ws socialDone:ok msg:msg]; });
}

- (void)pickMyOrder {
    NSArray<CLDBadgeDef *> *defs = [CLDRegistry.shared badgeDefsForUID:[CLDRegistry.shared currentUID]];
    if (!defs.count) return;
    // The order the server already has first, then the rest.
    NSArray *have = CLDSocialMe([CLDRegistry.shared currentUID])[@"order"];
    if ([have isKindOfClass:NSArray.class])
        defs = [defs sortedArrayWithOptions:NSSortStable usingComparator:^NSComparisonResult(CLDBadgeDef *a, CLDBadgeDef *b) {
            NSUInteger ia = [have indexOfObject:a.bid], ib = [have indexOfObject:b.bid];
            return ia == ib ? NSOrderedSame : ia < ib ? NSOrderedAscending : NSOrderedDescending;
        }];
    __weak typeof(self) ws = self;
    UIWindow *win = self.view.window;
    if (!win) return;
    void (^closed)(NSArray<NSString *> *) = ^(NSArray<NSString *> *order) {
        NSMutableArray *vis = [NSMutableArray array];   // the hidden ones stay hidden for everyone (0.73)
        for (NSString *b in order) if (![CLDRegistry.shared isBadgeHidden:b] && vis.count < 29) [vis addObject:b];
        [vis addObject:@"_v"];
        CLDSocialPublishMe(@{@"order": vis}, ^(BOOL ok, NSString *msg) { [ws socialDone:ok msg:msg]; });
        [ws rebuild];
    };
    if (CLDMd()) {   // 23.12: the package's panel at the screen's foot
        CLDBadgeOrderRows *rows = [[CLDBadgeOrderRows alloc] initWithDefs:defs];
        CLDPanel *p = [CLDPanel withTitle:CLDL(@"Порядок и показ")];
        [p view:rows height:0];
        [p primary:CLDL(@"Готово") keepOpen:NO tap:nil];
        p.onClosed = ^{ closed(rows.order); };
        [p show];
        return;
    }
    CLDBadgeArrangeView *v = [[CLDBadgeArrangeView alloc] initWithDefs:defs frame:win.bounds];
    v.onClose = closed;
    [win addSubview:v];
    [v layoutIfNeeded];
    [v present];
}

// 2.1.29: the creator badge's gradient — two colours one after the other, or the catalog's back.
- (void)editOwnerGradient {
    __weak typeof(self) ws = self;
    [CLDSheet showActionsFrom:self title:CLDL(@"Градиент бейджа создателя") subtitle:CLDL(@"Облачко, ник и частицы бейджа создателя в двух твоих цветах. Видят все.")
                      actions:@[CLDL(@"Выбрать два цвета"), CLDL(@"Как было"), CLDL(@"Закрыть")]
                      symbols:@[@"paintpalette", @"arrow.uturn.backward", @"xmark"] destructive:-1 onPick:^(NSInteger i) {
        if (i == 0) {
            ws.gradFirst = nil;
            [ws whenNoSheet:^{ [ws pickColorForKey:@"_ownerGrad" title:CLDL(@"Первый цвет градиента")]; } tries:0];
        } else if (i == 1) {
            CLDSocialPublishMe(@{@"ownerGrad": NSNull.null}, ^(BOOL ok, NSString *msg) { [ws socialDone:ok msg:msg]; });
        }
    }];
}

// The holder edits their own custom badge: name (never a catalog badge's), description, picture.
- (void)editMyCustom {
    NSString *me = [CLDRegistry.shared currentUID];
    NSArray<CLDBadgeDef *> *customs = me ? [CLDRegistry.shared customDefsForUID:me] : @[];
    if (!customs.count) {
        [CLDSheet showActionsFrom:self title:CLDL(@"Мой кастомный бейдж") subtitle:CLDL(@"Кастомный бейдж выдаёт создатель skytok. Когда он у тебя появится, здесь можно будет поменять его название, описание и картинку.")
                          actions:@[CLDL(@"Понятно")] symbols:@[@"info.circle"] destructive:-1 onPick:^(__unused NSInteger i) {}];
        return;
    }
    CLDBadgeDef *d = customs.firstObject;
    __weak typeof(self) ws = self;
    [CLDSheet showActionsFrom:self title:d.title subtitle:CLDL(@"Кастомный бейдж: видят все. Нельзя назвать его как обычные бейджи.")
                      actions:@[CLDL(@"Название и описание"), CLDL(@"Картинка"), CLDL(@"Градиент из двух цветов"), CLDL(@"Закрыть")]
                      symbols:@[@"pencil", @"photo", @"paintpalette", @"xmark"]
                  destructive:-1 onPick:^(NSInteger i) {
        if (i == 2) {   // 2.1.4 (owner): two colours, picked one after the other
            ws.gradBadge = d;
            ws.gradFirst = nil;
            [ws whenNoSheet:^{ [ws pickColorForKey:@"_badgeGrad" title:CLDL(@"Первый цвет градиента")]; } tries:0];
            return;
        }
        if (i == 0) {
            // 2.1.127: name and description in one window
            CLDPanel *p = [CLDPanel withTitle:CLDL(@"Бейдж")];
            UITextField *title = [p field:CLDL(@"Название, до 32 символов") text:d.title];
            UITextField *desc = [p field:CLDL(@"Описание: за что выдан") text:d.desc];
            [p primary:CLDL(@"Сохранить") keepOpen:NO tap:^{
                CLDSocialPublishMe(@{@"custom": @{d.bid: @{@"title": title.text ?: @"", @"desc": desc.text ?: @""}}},
                                   ^(BOOL ok, NSString *msg) { [ws socialDone:ok msg:msg]; });
            }];
            [p quiet:CLDL(@"Отмена") tap:nil];
            [ws whenNoSheet:^{ [p show]; } tries:0];
        } else if (i == 1) {
            [ws whenNoSheet:^{ [ws pickCustomBadgePicture:d]; } tries:0];
        }
    }];
}

// 0.77 (owner: «добавь возможность к кастом бейджам добавлять картинку с прозрачным фоном»): the
// picture keeps its alpha all the way — from the gallery the ORIGINAL file is read (a PNG / HEIC with
// transparency stays so; the old thumbnail came flattened), a PNG can come from «Файлы», or the
// background is cut away on the phone (Vision, iOS 17+). A transparent picture is fitted, not cropped.
- (void)pickCustomBadgePicture:(CLDBadgeDef *)d {
    __weak typeof(self) ws = self;
    BOOL lift = NSClassFromString(@"VNGenerateForegroundInstanceMaskRequest") != nil;
    NSMutableArray *acts = [NSMutableArray arrayWithArray:@[CLDL(@"Из галереи"), CLDL(@"PNG из «Файлов»")]];
    NSMutableArray *syms = [NSMutableArray arrayWithArray:@[@"photo", @"doc"]];
    if (lift) { [acts addObject:CLDL(@"Из галереи без фона")]; [syms addObject:@"person.crop.square.filled.and.at.rectangle"]; }
    [CLDSheet showActionsFrom:self title:CLDL(@"Картинка бейджа")
                     subtitle:CLDL(@"Прозрачный фон сохраняется (PNG). «Без фона» вырезает главный объект с фото прямо на телефоне.")
                      actions:acts symbols:syms destructive:-1 onPick:^(NSInteger k) {
        void (^publish)(UIImage *) = ^(UIImage *img) { [ws publishCustomBadge:d image:img]; };
        if (k == 0) CLDPickPhoto(ws, publish);
        else if (k == 1) [ws whenNoSheet:^{
            CLDPickLocalFile(ws, CLDL(@"Картинка бейджа"), @[@"png", @"webp", @"heic", @"jpg", @"jpeg"], ^(NSURL *u) {
                UIImage *img = [UIImage imageWithData:[NSData dataWithContentsOfURL:u]];
                if (img) publish(img);
            }, nil);
        } tries:0];
        else if (k == 2) CLDPickPhoto(ws, ^(UIImage *img) {
            CLDDownloadHUD *hud = [CLDDownloadHUD showInKeyWindow];
            [hud setTitle:CLDL(@"Картинка бейджа") subtitle:CLDL(@"убираю фон…")];
            dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
                UIImage *cut = CLDLiftSubject(img);
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (!cut) { [hud failWithTitle:CLDL(@"Не нашёл объект на фото")]; return; }
                    [hud finishWithTitle:CLDL(@"Картинка бейджа") subtitle:CLDL(@"фон убран")];
                    publish(cut);
                });
            });
        });
    }];
}

static BOOL CLDHasAlpha(UIImage *img) {
    CGImageAlphaInfo a = CGImageGetAlphaInfo(img.CGImage);
    return a != kCGImageAlphaNone && a != kCGImageAlphaNoneSkipFirst && a != kCGImageAlphaNoneSkipLast;
}

- (void)publishCustomBadge:(CLDBadgeDef *)d image:(UIImage *)img {
    if (!img) return;
    __weak typeof(self) ws = self;
    UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat defaultFormat];
    f.scale = 1;
    f.opaque = NO;   // transparent canvas: the PNG keeps its alpha
    BOOL alpha = CLDHasAlpha(img);
    CGFloat S = 96;
    UIImage *sq = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(S, S) format:f] imageWithActions:^(__unused UIGraphicsImageRendererContext *c) {
        CGFloat w = img.size.width, h = img.size.height;
        if (alpha) {   // fitted whole, centred — a cut-out is never cropped
            CGFloat k = S / MAX(w, h);
            [img drawInRect:CGRectMake((S - w * k) / 2, (S - h * k) / 2, w * k, h * k)];
        } else {       // a photo fills the square, as before
            CGFloat side = MIN(w, h), k = S / side;
            [img drawInRect:CGRectMake(-(w - side) / 2.0 * k, -(h - side) / 2.0 * k, w * k, h * k)];
        }
    }];
    NSString *png = [UIImagePNGRepresentation(sq) base64EncodedStringWithOptions:0];
    if (!png) return;
    CLDLog(@"badge picture: %@ %.0fx%.0f → 96 px PNG (%lu B)", alpha ? @"transparent" : @"opaque", img.size.width, img.size.height, (unsigned long)png.length * 3 / 4);
    CLDSocialPublishMe(@{@"custom": @{d.bid: @{@"title": d.title ?: @"", @"desc": d.desc ?: @"", @"png": png}}},
                       ^(BOOL ok, NSString *msg) { [ws socialDone:ok msg:msg]; });
}

// Admin: recommend the last opened profile (or take it back).
- (void)ownerRecommend:(NSString *)uid name:(NSString *)name {
    __weak typeof(self) ws = self;
    if (CLDSocialRec(uid)) {
        [CLDSheet showConfirmFrom:self title:[NSString stringWithFormat:CLDL(@"Убрать рекомендацию у @%@?"), name ?: uid] message:nil
                     confirmTitle:CLDL(@"Убрать") cancelTitle:CLDL(@"Отмена") onConfirm:^{
            CLDSocialSetRec(uid, NO, nil, ^(BOOL ok, NSString *msg) { [ws socialDone:ok msg:msg]; });
        }];
        return;
    }
    [CLDSheet showTextFieldFrom:self title:CLDL(@"Причина рекомендации") placeholder:CLDL(@"например: делает классные видео") text:nil onDone:^(NSString *reason) {
        CLDSocialSetRec(uid, YES, reason, ^(BOOL ok, NSString *msg) { [ws socialDone:ok msg:msg]; });
    }];
}

- (void)ownerShowRecs {
    NSArray<NSString *> *uids = CLDSocialRecUIDs();
    if (!uids.count) {
        [CLDSheet showActionsFrom:self title:CLDL(@"Рекомендованные") subtitle:CLDL(@"Пока никого.") actions:@[CLDL(@"Ок")] symbols:@[@"checkmark"]
                      destructive:-1 onPick:^(__unused NSInteger i) {}];
        return;
    }
    NSMutableArray *names = [NSMutableArray array];
    for (NSString *u in uids) {
        NSString *n = [CLDRegistry.shared nameForUID:u];
        NSDictionary *r = CLDSocialRec(u);
        [names addObject:[NSString stringWithFormat:@"%@ — %@", n ? [@"@" stringByAppendingString:n] : u, r[@"byName"] ? [@"@" stringByAppendingString:r[@"byName"]] : @"?"]];
    }
    __weak typeof(self) ws = self;
    [CLDSheet showOptionsFrom:self title:CLDL(@"Рекомендованные · нажми, чтобы убрать") options:names swatches:nil selected:-1 onPick:^(NSInteger i) {
        NSString *u = uids[(NSUInteger)i];
        [ws ownerRecommend:u name:[CLDRegistry.shared nameForUID:u]];
    }];
}

- (double)spinSeconds {
    double v = [[CLDSettings.shared objectForKey:@"avatar.spinSpeed"] doubleValue];
    return v >= 1 && v <= 30 ? v : 8;
}

- (NSArray<NSString *> *)hashtags {
    id v = [CLDSettings.shared objectForKey:@"feed.hashtags"];
    return [v isKindOfClass:NSArray.class] ? v : @[];
}

// 2.1.8: the badge server binds an account to the device that wrote first.
- (void)showTransferCode {
    NSString *code = CLDSocialTransferCode();
    if (!code.length) { [CLDSheet showActionsFrom:self title:CLDL(@"Код для другого устройства") subtitle:CLDL(@"Сначала войди в аккаунт TikTok.") actions:@[CLDL(@"Понятно")] symbols:@[@"person.crop.circle.badge.exclamationmark"] destructive:-1 onPick:^(__unused NSInteger i) {}]; return; }
    [CLDSheet showActionsFrom:self title:CLDL(@"Код для другого устройства")
                     subtitle:[NSString stringWithFormat:CLDL(@"Введи его в SkyTok на другом устройстве с этим же аккаунтом. Никому больше не показывай: с ним можно менять твои бейджи. Код: %@"), code]
                      actions:@[CLDL(@"Скопировать"), CLDL(@"Закрыть")] symbols:@[@"doc.on.doc", @"xmark"] destructive:-1 onPick:^(NSInteger i) {
        if (i == 0) UIPasteboard.generalPasteboard.string = code;
    }];
}
- (void)enterTransferCode {
    __weak typeof(self) ws = self;
    [CLDSheet showTextFieldFrom:self title:CLDL(@"Код с другого устройства") placeholder:CLDL(@"вставь код") text:@"" onDone:^(NSString *text) {
        BOOL ok = CLDSocialAdoptCode(text);
        [CLDSheet showActionsFrom:ws title:ok ? CLDL(@"Готово") : CLDL(@"Код не подошёл")
                         subtitle:ok ? CLDL(@"Теперь бейджи можно менять и отсюда.") : CLDL(@"Скопируй код целиком: только цифры и буквы a–f.")
                          actions:@[CLDL(@"Понятно")] symbols:@[ok ? @"checkmark.circle" : @"exclamationmark.triangle"] destructive:-1 onPick:^(__unused NSInteger i) {}];
    }];
}


// 2.1.4: «Фон комментариев» — a photo, a GIF or a video from Files (Documents/skytok first, as everywhere in the menu).
- (void)pickCommentBackground {
    __weak typeof(self) ws = self;
    BOOL has = CLDCommentBGIsSet();
    NSArray *acts = has ? @[CLDL(@"Фото из галереи"), CLDL(@"Файл: фото, GIF или видео"), CLDL(@"Убрать фон")]
                        : @[CLDL(@"Фото из галереи"), CLDL(@"Файл: фото, GIF или видео")];
    [CLDSheet showActionsFrom:self title:CLDL(@"Фон комментариев") subtitle:CLDL(@"под комментариями; видео — без звука, по кругу")
                      actions:acts symbols:has ? @[@"photo", @"folder", @"trash"] : @[@"photo", @"folder"] destructive:has ? 2 : -1 onPick:^(NSInteger i) {
        if (i == 2) { CLDCommentBGSet(nil); [ws rebuild]; return; }
        if (i == 0) {
            CLDPickPhoto(ws, ^(UIImage *img) {
                NSData *jpg = UIImageJPEGRepresentation(img, 0.9);
                NSURL *tmp = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"cld-comments-bg.jpg"]];
                if ([jpg writeToURL:tmp atomically:YES]) CLDCommentBGSet(tmp);
                [ws rebuild];
            });
            return;
        }
        [ws whenNoSheet:^{
            CLDPickLocalFile(ws, CLDL(@"Фон комментариев"), @[@"jpg", @"jpeg", @"png", @"heic", @"gif", @"webp", @"mp4", @"mov", @"m4v"], ^(NSURL *url) {
                if (url) CLDCommentBGSet(url);
                [ws rebuild];
            }, nil);
        } tries:0];
    }];
}

// 2.1.4: a list of @handles kept lowercase without «@» (blocked authors, chats under the password).
- (NSArray<NSString *> *)handlesFor:(NSString *)key {
    id v = [CLDSettings.shared objectForKey:key];
    return [v isKindOfClass:NSArray.class] ? v : @[];
}
- (NSString *)handlesSummary:(NSString *)key {
    NSArray *t = [self handlesFor:key];
    if (!t.count) return CLDL(@"нет");
    return t.count <= 2 ? [@"@" stringByAppendingString:[t componentsJoinedByString:@" @"]] : [NSString stringWithFormat:CLDL(@"%lu шт."), (unsigned long)t.count];
}
- (void)editHandles:(NSString *)key title:(NSString *)title {
    NSArray *t = [self handlesFor:key];
    __weak typeof(self) ws = self;
    [CLDSheet showTextFieldFrom:self title:title placeholder:@"@user1 @user2"
                           text:t.count ? [@"@" stringByAppendingString:[t componentsJoinedByString:@" @"]] : nil onDone:^(NSString *text) {
        NSMutableOrderedSet *out = [NSMutableOrderedSet orderedSet];
        NSCharacterSet *sep = [NSCharacterSet characterSetWithCharactersInString:@" ,;\n\t@"];
        for (NSString *w in [text.lowercaseString componentsSeparatedByCharactersInSet:sep]) if (w.length) [out addObject:w];
        [CLDSettings.shared setObject:out.array forKey:key];
        [ws rebuild];
    }];
}
// «Пароль на TikTok»: set (password + code word), change, or switch off — the current password first.
// 2.1.6: the code is made on the lock's own passcode screen (keypad and dots, or a letters password), then the code
// word that can reset it.
void CLDLockCreateCode(void (^done)(NSString *code));
- (void)editAppLock {
    __weak typeof(self) ws = self;
    void (^setNew)(void) = ^{
        CLDLockCreateCode(^(NSString *pass) {
            if (pass.length < 4) return;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [CLDSheet showTextFieldFrom:ws title:CLDL(@"Кодовое слово для сброса") placeholder:CLDL(@"запомни его") text:nil onDone:^(NSString *word) {
                    CLDLockSet(pass, word);
                    [ws rebuild];
                }];
            });
        });
    };
    if (!CLDLockIsSet()) { setNew(); return; }
    [CLDSheet showActionsFrom:self title:CLDL(@"Пароль на TikTok") subtitle:CLDL(@"сначала введи текущий пароль")
                      actions:@[CLDL(@"Сменить пароль"), CLDL(@"Убрать пароль")] symbols:@[@"key", @"lock.open"] destructive:1 onPick:^(NSInteger i) {
        CLDLockPrompt(^{
            if (i == 0) setNew(); else { CLDLockSet(nil, nil); [ws rebuild]; }
        });
    }];
}

- (NSString *)hashtagsSummary {
    NSArray *t = [self hashtags];
    if (!t.count) return CLDL(@"нет");
    return t.count <= 2 ? [@"#" stringByAppendingString:[t componentsJoinedByString:@" #"]] : [NSString stringWithFormat:CLDL(@"%lu шт."), (unsigned long)t.count];
}

// The list as text: «#tag1 #tag2 …» (spaces / commas / new lines), saved lowercase, no «#».
- (void)editHashtags {
    NSArray *t = [self hashtags];
    __weak typeof(self) ws = self;
    [CLDSheet showTextFieldFrom:self title:CLDL(@"Хэштеги через пробел") placeholder:CLDL(@"#спойлер #хоррор")
                           text:t.count ? [@"#" stringByAppendingString:[t componentsJoinedByString:@" #"]] : nil onDone:^(NSString *text) {
        NSMutableOrderedSet *out = [NSMutableOrderedSet orderedSet];
        NSCharacterSet *sep = [NSCharacterSet characterSetWithCharactersInString:@" ,;\n\t#"];
        for (NSString *w in [text.lowercaseString componentsSeparatedByCharactersInSet:sep]) if (w.length) [out addObject:w];
        [CLDSettings.shared setObject:out.array forKey:@"feed.hashtags"];
        if (out.count) [CLDSettings.shared setBool:YES forKey:@"feature.hashtagFilter"];
        [ws rebuild];
    }];
}

// 20.12 (SkyID 1:1 with the reference's row): the SkyID's name (else @username, else «SkyID») over «@username · SkyID»,
// «SkyID отключён · нажми для управления» when it is deactivated; not linked — «Привязать к SkyID». A chevron, the site.
- (CLDRowView *)skyIDRow {
    __weak typeof(self) ws = self;
    NSDictionary *sky = CLDSkyIDState();
    NSString *title, *sub;
    if (CLDSkyIDLinked()) {
        NSString *name = [sky[@"name"] length] ? sky[@"name"] : nil, *user = [sky[@"username"] length] ? sky[@"username"] : nil;
        title = name ?: (user ? [@"@" stringByAppendingString:user] : CLDL(@"SkyID"));
        sub = [sky[@"status"] isEqual:@"deactivated"] ? CLDL(@"SkyID отключён · нажми для управления")
            : user ? [NSString stringWithFormat:@"@%@ · SkyID", user] : CLDL(@"Управление SkyID");
    } else {
        title = CLDL(@"Привязать к SkyID");
        sub = CLDL(@"Единый аккаунт Sky и значок в профиль");
    }
    return [self linkRow:@"person.text.rectangle" title:title subtitle:sub tap:^{ CLDSkyIDOpen(ws, ^{ [ws rebuild]; }); }];
}

- (CGFloat)coverRadius {
    id r = [CLDSettings.shared objectForKey:@"covers.radius"];
    return [r respondsToSelector:@selector(doubleValue)] ? MIN(24, MAX(4, [r doubleValue])) : 12;
}

- (CGFloat)konataVolume {
    id v = [CLDSettings.shared objectForKey:@"konata.volume"];
    return [v respondsToSelector:@selector(doubleValue)] ? MIN(1, MAX(0, [v doubleValue])) : 0.8;
}

// After a sound / picture import: the menu shows the new value, a problem gets a short note.
- (void)konataStatus:(NSString *)status {
    [self rebuild];
    if (!status.length) return;
    BOOL bad = [status hasPrefix:@"Не "] || [status hasPrefix:CLDL(@"Не удалось сохранить звук")] || [status hasPrefix:CLDL(@"Не удалось прочитать этот звук")];
    if (!bad) return;
    [CLDSheet showActionsFrom:self title:status subtitle:nil actions:@[CLDL(@"Понятно")]
                      symbols:@[@"exclamationmark.triangle"] destructive:-1 onPick:^(__unused NSInteger i) {}];
}

#pragma mark - Свой шрифт

// A font shipped inside the app (2.1.48: the owner's Minecraft) becomes the own font in one tap.
- (void)useBundledFont:(NSString *)res as:(NSString *)fileName {
    NSString *src = [CLDResBundle() pathForResource:res ofType:@"ttf"];
    if (!src) { CLDLog(@"font: %@ is not in the app", res); return; }
    NSFileManager *fm = NSFileManager.defaultManager;
    NSURL *dir = [self fontsDir];
    [fm createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:nil];
    NSURL *dst = [dir URLByAppendingPathComponent:fileName];
    [fm removeItemAtURL:dst error:nil];
    if (![fm copyItemAtPath:src toPath:dst.path error:nil]) return;
    [self removeOldFontExcept:fileName];
    [CLDSettings.shared setBool:YES forKey:@"font.customCyrillic"];
    [CLDSettings.shared setObject:fileName forKey:@"font.custom"];
    [CLDSettings.shared setInteger:4 forKey:@"font.family"];
    [CLDSettings.shared setBool:YES forKey:kFlagGlobalFont];
    CLDLog(@"font: %@ set from the app", fileName);
    [self rebuild];
    [self askFontRestartWhenFree:0];
}

- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller {
    _pickingSettings = NO;
    CLDLog(@"picker: cancelled");
}

- (NSURL *)fontsDir {
    return CLDFilesDir(@"fonts");
}

// 0.61 (owner: «шрифт импортируешь — выбираешь файл из проводника»): the system Files window
// opens at once (any font file: .ttf / .otf / .ttc / .otc). It takes ~1 s to appear — that is the
// Files service itself (owner's picker traces 0.59–0.60: the app never stalled).
- (void)presentFontPicker {
    UIDocumentPickerViewController *p = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeFont] asCopy:YES];
    p.delegate = self;
    p.allowsMultipleSelection = NO;
    [CLDPickerHost present:p from:self];
}
- (void)importFont {
    _pickingEmoji = NO;
    _pickingSettings = NO;
    [self presentFontPicker];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    if (controller && (controller.documentPickerMode == UIDocumentPickerModeExportToService ||
        controller.documentPickerMode == UIDocumentPickerModeMoveToService)) {
        CLDLog(@"picker: report exported (%lu)", (unsigned long)urls.count);
        return;
    }
    NSURL *src = urls.firstObject;
    if (_pickingSettings) { _pickingSettings = NO; if (src) [self importSettingsFrom:src]; return; }
    if (_pickingEmoji) { _pickingEmoji = NO; if (src) [self installEmojiFrom:src name:@"custom" downloaded:NO]; return; }
    if (!src) return;
    // Reject anything CoreText can't read before it becomes the global font.
    CFArrayRef descs = CTFontManagerCreateFontDescriptorsFromURL((__bridge CFURLRef)src);
    BOOL ok = descs && CFArrayGetCount(descs) > 0;
    if (descs) CFRelease(descs);
    if (!ok) { CLDLog(@"font import: not a font: %@", src.lastPathComponent); return; }

    NSFileManager *fm = NSFileManager.defaultManager;
    NSURL *dir = [self fontsDir];
    [fm createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:nil];
    NSURL *dst = [dir URLByAppendingPathComponent:src.lastPathComponent];
    [fm removeItemAtURL:dst error:nil];
    NSError *err = nil;
    if (![fm copyItemAtURL:src toURL:dst error:&err]) { CLDLog(@"font import: copy failed %@", err); return; }

    [self removeOldFontExcept:dst.lastPathComponent];
    CFArrayRef d2 = CTFontManagerCreateFontDescriptorsFromURL((__bridge CFURLRef)dst);
    NSCharacterSet *cs = d2 && CFArrayGetCount(d2) ? CFBridgingRelease(CTFontDescriptorCopyAttribute(
        (CTFontDescriptorRef)CFArrayGetValueAtIndex(d2, 0), kCTFontCharacterSetAttribute)) : nil;
    if (d2) CFRelease(d2);
    BOOL cyr = [cs isKindOfClass:NSCharacterSet.class] && [cs characterIsMember:0x0430] && [cs characterIsMember:0x044F];
    [CLDSettings.shared setBool:cyr forKey:@"font.customCyrillic"];
    [CLDSettings.shared setObject:dst.lastPathComponent forKey:@"font.custom"];
    [CLDSettings.shared setInteger:4 forKey:@"font.family"];
    [CLDSettings.shared setBool:YES forKey:kFlagGlobalFont];
    CLDLog(@"font import: %@ (Cyrillic: %d)", dst.lastPathComponent, cyr);
    [self rebuild];
    if (!cyr) {
        __weak typeof(self) ws = self;
        [CLDSheet showActionsFrom:self title:CLDL(@"В шрифте нет кириллицы")
                         subtitle:CLDL(@"Латиница и цифры будут этим шрифтом, а русский текст iOS нарисует системным — в комментариях, подписях и меню. Нужен файл шрифта с кириллицей (Cyrillic).")
                          actions:@[CLDL(@"Понятно")] symbols:@[@"exclamationmark.triangle"] destructive:-1
                           onPick:^(__unused NSInteger i) { [ws askFontRestart]; }];
        return;
    }
    [self askFontRestart];
}

// TikTok builds most of its fonts once at launch (and the CoreText path is only wired
// at launch), so a font change is applied by restarting.
- (CLDRowView *)fontToggleRow {
    CLDRowView *r = [self toggleRow:@"textformat" title:CLDL(@"Шрифт везде") subtitle:CLDL(@"весь TikTok и меню мода; после перезапуска") key:kFlagGlobalFont];
    __weak typeof(self) ws = self;
    r.onToggle = ^(BOOL on) {
        [CLDSettings.shared setBool:on forKey:kFlagGlobalFont];
        [ws rebuild];
        [ws askFontRestart];
    };
    return r;
}

// Leaves to the Home screen first (looks like a normal close), then ends the process.
// 0.105 (owner: «после кнопки «перезагрузить» приложение не перезагружается»): the exit was a main-queue timer 0.45 s
// after going to the Home screen — iOS freezes a backgrounded app almost at once, the timer never fired, and the next
// open simply resumed the same process. A background task now keeps the process running until the exit is done, and
// the exit runs off the main queue (not held up by the suspend animation). iOS cannot open an app by itself: the
// next tap on the icon starts TikTok fresh.
#pragma mark - Под строкой и внизу (16.12)

// 23.12: a number is set right in the list, its slider always in sight under the name (the reference; no row to unfold and
// no window). Lifting the finger applies it.
- (CLDRowView *)sliderRow:(NSString *)symbol title:(NSString *)title min:(float)min max:(float)max step:(float)step value:(float)value
                   format:(NSString *(^)(float))format onChange:(void (^)(float))onChange {
    CLDTheme *t = CLDTheme.shared;
    CLDRowView *row = [[CLDRowView alloc] initWithSymbol:symbol title:title subtitle:nil trailing:CLDTrailingValue];
    UIView *box = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 44)];
    UISlider *sl = [[UISlider alloc] initWithFrame:CGRectMake(0, 0, 320, 44)];
    sl.minimumValue = min; sl.maximumValue = max; sl.value = value;
    sl.minimumTrackTintColor = t.menuAccent;
    sl.accessibilityLabel = title;
    CLDStyleSlider(sl, t.surface);
    sl.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [box addSubview:sl];
    NSString *(^fmt)(float) = [format copy];
    void (^change)(float) = [onChange copy];
    float (^snap)(float) = ^float(float v) { return step > 0 ? roundf((v - min) / step) * step + min : v; };
    __weak CLDRowView *wr = row;
    __weak UISlider *wsl = sl;
    void (^show)(void) = ^{
        float v = snap(wsl.value);
        NSString *words = fmt ? fmt(v) : [NSString stringWithFormat:@"%.0f", v];
        if ([wr.value isEqualToString:words]) return;
        wr.value = words;
        wsl.accessibilityValue = words;
        [wr setNeedsLayout];
    };
    show();
    objc_setAssociatedObject(sl, @selector(sliderRow:title:min:max:step:value:format:onChange:), show, OBJC_ASSOCIATION_COPY_NONATOMIC);
    objc_setAssociatedObject(sl, @selector(say:text:), ^{ if (change) change(snap(wsl.value)); }, OBJC_ASSOCIATION_COPY_NONATOMIC);
    [sl addTarget:self action:@selector(inlineSliderMoved:) forControlEvents:UIControlEventValueChanged];
    [sl addTarget:self action:@selector(inlineSliderDone:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside];
    row.below = box;
    return row;
}
- (void)inlineSliderMoved:(UISlider *)sl {
    void (^show)(void) = objc_getAssociatedObject(sl, @selector(sliderRow:title:min:max:step:value:format:onChange:));
    if (show) show();
}
- (void)inlineSliderDone:(UISlider *)sl {
    CLDHapticSelect();
    void (^apply)(void) = objc_getAssociatedObject(sl, @selector(say:text:));
    if (apply) apply();
}

// A short note at the foot that goes by itself (the reference's toast), for messages with one «Понятно».
- (void)say:(NSString *)title text:(NSString *)text {
    CLDTheme *t = CLDTheme.shared;
    UIView *old = [self.view viewWithTag:0x5A7];
    [old removeFromSuperview];
    UIView *note = [UIView new];
    note.tag = 0x5A7;
    note.translatesAutoresizingMaskIntoConstraints = NO;
    note.backgroundColor = CLDBarMix(t.surface, t.menuAccent, 0.14);
    note.layer.cornerRadius = 22;
    note.layer.cornerCurve = kCACornerCurveContinuous;
    note.layer.shadowColor = UIColor.blackColor.CGColor;
    note.layer.shadowOpacity = 0.25;
    note.layer.shadowRadius = 12;
    note.layer.shadowOffset = CGSizeMake(0, 5);
    // Material: Google's snackbar — the inverse surface, corners of 4, words of 14 on it, 16 in, 48 high at the least
    BOOL md = CLDMd();
    UIColor *ink = md ? [t role:CLDRoleSurface] : t.textPrimary, *quiet = md ? ink : t.textMuted;
    if (md) {
        CLDWear(note, CLDRoleOnSurface, -1);
        note.layer.cornerRadius = 4;
        note.layer.shadowOpacity = 0.2;
        note.layer.shadowRadius = 8;
        note.layer.shadowOffset = CGSizeMake(0, 4);
        [note.heightAnchor constraintGreaterThanOrEqualToConstant:48].active = YES;
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, text.length ? [NSString stringWithFormat:@"%@. %@", title, text] : title);
    }
    UILabel *l = [UILabel new];
    l.translatesAutoresizingMaskIntoConstraints = NO;
    l.numberOfLines = 5;
    NSMutableAttributedString *a = [[NSMutableAttributedString alloc] initWithString:title ?: @""
        attributes:@{NSFontAttributeName: md ? [t menuFontOfSize:14 weight:text.length ? UIFontWeightMedium : UIFontWeightRegular] : [t menuFontOfSize:15 weight:UIFontWeightBold],
                     NSForegroundColorAttributeName: ink}];
    if (text.length) [a appendAttributedString:[[NSAttributedString alloc] initWithString:[@"\n" stringByAppendingString:text]
        attributes:@{NSFontAttributeName: [t menuFontOfSize:md ? 14 : 13.5 weight:UIFontWeightRegular], NSForegroundColorAttributeName: quiet}]];
    l.attributedText = a;
    [note addSubview:l];
    [self.view addSubview:note];
    UIView *bar = objc_getAssociatedObject(self, kRestartBarKey);
    NSLayoutYAxisAnchor *foot = bar ? bar.topAnchor : self.view.safeAreaLayoutGuide.bottomAnchor;
    [NSLayoutConstraint activateConstraints:@[
        [note.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16],
        [note.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
        [note.bottomAnchor constraintEqualToAnchor:foot constant:-10],
        [l.leadingAnchor constraintEqualToAnchor:note.leadingAnchor constant:md ? 16 : 18],
        [l.trailingAnchor constraintEqualToAnchor:note.trailingAnchor constant:md ? -16 : -18],
        [l.topAnchor constraintEqualToAnchor:note.topAnchor constant:md ? 14 : 13],
        [l.bottomAnchor constraintEqualToAnchor:note.bottomAnchor constant:md ? -14 : -13],
    ]];
    [self.view layoutIfNeeded];
    note.transform = CGAffineTransformMakeTranslation(0, 60);
    note.alpha = 0;
    CLDMove(CLDSpringDefault, 0.45, 0.85, ^{ note.transform = CGAffineTransformIdentity; note.alpha = 1; }, nil);
    [note addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(sayAway:)]];
    NSTimeInterval stay = MIN(md ? 10 : 6, MAX(md ? 4 : 2.4, 1.6 + (title.length + text.length) * 0.035));
    __weak UIView *wn = note;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(stay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIView *n = wn;
        if (n) [self sayAway:(id)n];
    });
}
- (void)sayAway:(id)sender {
    UIView *n = [sender isKindOfClass:UIGestureRecognizer.class] ? ((UIGestureRecognizer *)sender).view : sender;
    if (![n isKindOfClass:UIView.class] || !n.superview) return;
    CLDMove(CLDSpringEffect, 0.2, 1, ^{ n.alpha = 0; n.transform = CGAffineTransformMakeTranslation(0, 30); }, ^{ [n removeFromSuperview]; });
}

#pragma mark - Перезапуск (16.12)

// 16.12 (owner: «вместо экрана на весь экран "перезагрузить" снизу должно появляться плавающее окошко как в эталоне
// "N функция требует перезагрузки" и там две кнопки, позже, либо перезагрузить»): the reference's restart bar. It floats
// at the foot of the menu (not in the list, so the page scrolls under it): a rounded container in the card's colour with
// the accent laid over it. It counts the functions changed since TikTok started that only apply at launch; putting a
// setting back takes it off the count. «Позже» puts the bar away until one more such function changes.
static NSDictionary<NSString *, id> *gLaunchValues;
static NSInteger gRestartLater = 0;
static NSArray<NSArray<NSString *> *> *CLDRestartGroups(void) {
    return @[@[@"feature.m3TabBar", @"tabbar.m3Capsule"], @[@"feed.fullScreen"], @[@"feature.regionSpoof", @"region.index"], @[@"fun.proMotion"],
             @[kFlagGlobalFont, @"font.family", @"font.custom", @"font.customCyrillic", @"font.scalePct"], @[@"emoji.font"]];
    // 22.12 (owner: «насчёт дизайн-систем, смены акцента — эти функции не должны просить перезагрузки»): the design applies at
    // once (CLDTikTokGlass follows it live), so it is no longer counted here
}
static id CLDRestartValue(NSString *k) { return [CLDSettings.shared objectForKey:k] ?: NSNull.null; }
static void CLDRestartSnapshot(void) {   // the menu first opens before anything in it can change
    if (gLaunchValues) return;
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    for (NSArray<NSString *> *g in CLDRestartGroups()) for (NSString *k in g) d[k] = CLDRestartValue(k);
    gLaunchValues = d;
}
static NSInteger CLDRestartCount(void) {
    CLDRestartSnapshot();
    BOOL ios26 = [NSProcessInfo.processInfo isOperatingSystemAtLeastVersion:(NSOperatingSystemVersion){26, 0, 0}];
    NSInteger n = 0;
    for (NSArray<NSString *> *g in CLDRestartGroups()) {
        if ([g.firstObject isEqualToString:@"design.style"]) {   // only TikTok's own glass (iOS 26) waits for a launch
            id was = gLaunchValues[@"design.style"], now = CLDRestartValue(@"design.style");
            if (!ios26 || [now isEqual:was] || !([now isEqual:@1] || [was isEqual:@1] || CLDTikTokGlassOn())) continue;
            n++;
            continue;
        }
        for (NSString *k in g) if (![CLDRestartValue(k) isEqual:gLaunchValues[k]]) { n++; break; }
    }
    return n;
}
static NSString *CLDRestartWords(NSInteger n) {
    NSInteger m10 = n % 10, m100 = n % 100;
    NSString *f = m10 == 1 && m100 != 11 ? CLDL(@"%ld функция требует перезагрузки")
                : (m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14)) ? CLDL(@"%ld функции требуют перезагрузки")
                : CLDL(@"%ld функций требуют перезагрузки");
    return [NSString stringWithFormat:f, (long)n];
}
static UIColor *CLDBarMix(UIColor *a, UIColor *b, CGFloat t) {
    CGFloat r1, g1, b1, a1, r2, g2, b2, a2;
    if (![a getRed:&r1 green:&g1 blue:&b1 alpha:&a1] || ![b getRed:&r2 green:&g2 blue:&b2 alpha:&a2]) return a;
    return [UIColor colorWithRed:r1 + (r2 - r1) * t green:g1 + (g2 - g1) * t blue:b1 + (b2 - b1) * t alpha:1];
}
static const void *kRestartBarKey = &kRestartBarKey;
- (void)restartBarLater {
    CLDHapticSelect();
    gRestartLater = CLDRestartCount();
    [self updateRestartBar];
}
- (void)restartBarGo { [self relaunchApp]; }
- (void)updateRestartBar {
    if (!self.isViewLoaded) return;
    NSInteger n = CLDRestartCount();
    if (n <= gRestartLater) gRestartLater = MIN(gRestartLater, n);   // a function put back: the next change shows it again
    BOOL want = n > 0 && n > gRestartLater;
    UIView *bar = objc_getAssociatedObject(self, kRestartBarKey);
    CLDTheme *t = CLDTheme.shared;
    if (!want) {
        if (!bar) return;
        objc_setAssociatedObject(self, kRestartBarKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CLDMove(CLDSpringEffect, 0.22, 1, ^{ bar.transform = CGAffineTransformMakeTranslation(0, 140); bar.alpha = 0; }, ^{ [bar removeFromSuperview]; });
        [self setRestartInset:0];
        return;
    }
    UILabel *words = nil;
    if (!bar) {
        bar = [UIView new];
        bar.translatesAutoresizingMaskIntoConstraints = NO;
        bar.layer.cornerRadius = 28;
        bar.layer.cornerCurve = kCACornerCurveContinuous;
        bar.layer.shadowColor = UIColor.blackColor.CGColor;
        bar.layer.shadowOpacity = 0.28;
        bar.layer.shadowRadius = 14;
        bar.layer.shadowOffset = CGSizeMake(0, 6);
        UIImageView *sym = [[UIImageView alloc] initWithImage:[UIImage cld_symbol:@"arrow.clockwise.circle.fill" size:22 weight:UIImageSymbolWeightSemibold]];
        sym.tag = 1;
        words = [UILabel new];
        words.tag = 2;
        words.numberOfLines = 2;
        words.font = [t menuFontOfSize:14.5 weight:UIFontWeightSemibold];
        UIButton *later = [UIButton buttonWithType:UIButtonTypeSystem];
        later.tag = 3;
        [later setTitle:CLDL(@"Позже") forState:UIControlStateNormal];
        later.titleLabel.font = [t menuFontOfSize:15 weight:UIFontWeightSemibold];
        later.contentEdgeInsets = UIEdgeInsetsMake(0, 16, 0, 16);
        later.layer.cornerRadius = 22;
        [later addTarget:self action:@selector(restartBarLater) forControlEvents:UIControlEventTouchUpInside];
        UIButton *go = [UIButton buttonWithType:UIButtonTypeSystem];
        go.tag = 4;
        [go setTitle:CLDL(@"Перезагрузить") forState:UIControlStateNormal];
        go.titleLabel.font = [t menuFontOfSize:15 weight:UIFontWeightBold];
        go.contentEdgeInsets = UIEdgeInsetsMake(0, 20, 0, 20);
        go.layer.cornerRadius = 22;
        [go addTarget:self action:@selector(restartBarGo) forControlEvents:UIControlEventTouchUpInside];
        for (UIView *v in @[sym, words, later, go]) { v.translatesAutoresizingMaskIntoConstraints = NO; [bar addSubview:v]; }
        [self.view addSubview:bar];
        [NSLayoutConstraint activateConstraints:@[
            [bar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:12],
            [bar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-12],
            [bar.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-10],
            [sym.leadingAnchor constraintEqualToAnchor:bar.leadingAnchor constant:18],
            [sym.centerYAnchor constraintEqualToAnchor:words.centerYAnchor],
            [sym.widthAnchor constraintEqualToConstant:26], [sym.heightAnchor constraintEqualToConstant:26],
            [words.leadingAnchor constraintEqualToAnchor:sym.trailingAnchor constant:12],
            [words.trailingAnchor constraintEqualToAnchor:bar.trailingAnchor constant:-18],
            [words.topAnchor constraintEqualToAnchor:bar.topAnchor constant:16],
            [go.trailingAnchor constraintEqualToAnchor:bar.trailingAnchor constant:-12],
            [go.topAnchor constraintEqualToAnchor:words.bottomAnchor constant:12],
            [go.bottomAnchor constraintEqualToAnchor:bar.bottomAnchor constant:-12],
            [go.heightAnchor constraintEqualToConstant:44],
            [later.trailingAnchor constraintEqualToAnchor:go.leadingAnchor constant:-8],
            [later.centerYAnchor constraintEqualToAnchor:go.centerYAnchor],
            [later.heightAnchor constraintEqualToConstant:44],
        ]];
        objc_setAssociatedObject(self, kRestartBarKey, bar, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [self.view layoutIfNeeded];
        bar.transform = CGAffineTransformMakeTranslation(0, 140);
        bar.alpha = 0;
        CLDMove(CLDSpringDefault, 0.55, 0.82, ^{ bar.transform = CGAffineTransformIdentity; bar.alpha = 1; }, nil);
        [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeWarning];
    }
    [self.view bringSubviewToFront:bar];
    words = [bar viewWithTag:2];
    UIImageView *sym = [bar viewWithTag:1];
    UIButton *later = [bar viewWithTag:3], *go = [bar viewWithTag:4];
    UIColor *accent = t.menuAccent;
    bar.backgroundColor = CLDBarMix(t.surface, accent, 0.22);
    sym.tintColor = accent;
    words.textColor = t.textPrimary;
    if (![words.text isEqualToString:CLDRestartWords(n)])
        [UIView transitionWithView:words duration:0.2 options:UIViewAnimationOptionTransitionCrossDissolve
                        animations:^{ words.text = CLDRestartWords(n); } completion:nil];
    [later setTitleColor:t.textPrimary forState:UIControlStateNormal];
    later.backgroundColor = [t.textPrimary colorWithAlphaComponent:0.08];
    // what to write on the accent: dark letters on a light accent (the reference's onAccent)
    CGFloat r = 0, g = 0, b = 0, a = 0;
    [accent getRed:&r green:&g blue:&b alpha:&a];
    UIColor *ink = (r * 0.299 + g * 0.587 + b * 0.114) > 0.62 ? [UIColor colorWithWhite:0.08 alpha:1] : UIColor.whiteColor;
    go.backgroundColor = accent;
    [go setTitleColor:ink forState:UIControlStateNormal];
    [self.view layoutIfNeeded];
    [self setRestartInset:bar.bounds.size.height + 20];
}
- (void)setRestartInset:(CGFloat)extra {
    objc_setAssociatedObject(self, &kRestartExtraKey, @(extra), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    UIEdgeInsets in = self.scroll.contentInset;
    CGFloat base = self.view.safeAreaInsets.bottom;
    if (fabs(in.bottom - (base + extra)) < 0.5) return;
    in.bottom = base + extra;
    self.scroll.contentInset = in;
}
- (void)restartSettingsChanged:(__unused NSNotification *)n {
    __weak typeof(self) ws = self;
    dispatch_async(dispatch_get_main_queue(), ^{ if (ws.view.window) [ws updateRestartBar]; });
}

- (void)relaunchApp {
    UIImpactFeedbackGenerator *h = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
    [h impactOccurred];
    UIApplication *app = UIApplication.sharedApplication;
    __block UIBackgroundTaskIdentifier task = [app beginBackgroundTaskWithName:@"cld.relaunch" expirationHandler:^{ exit(0); }];
    (void)task;
    [CLDSettings.shared flush];
    CLDLog(@"relaunch: leaving to the Home screen, then exit");
    CLDTrailRelaunch();   // 2.1.130: not a freeze on the next launch
    SEL suspend = NSSelectorFromString(@"suspend");
    if ([app respondsToSelector:suspend]) ((void (*)(id, SEL))objc_msgSend)(app, suspend);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{ exit(0); });
}

// After the sheet that triggered it is gone (up to ~3 s), then the restart prompt.
- (void)askFontRestartWhenFree:(int)tries {
    __weak typeof(self) ws = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        typeof(self) s = ws;
        if (!s.view.window) return;
        if (s.presentedViewController && tries < 12) { [s askFontRestartWhenFree:tries + 1]; return; }
        [s rebuild];
        [s askFontRestart];
    });
}

#pragma mark - Шрифт эмодзи

- (NSArray<NSString *> *)emojiIDs { return @[@"", @"twemoji", @"noto", @"blobmoji", @"custom"]; }
- (NSArray<NSString *> *)emojiNames { return @[CLDL(@"Как в TikTok"), @"Twemoji", @"Noto", @"Blobmoji", CLDL(@"Свой файл…")]; }
- (NSString *)emojiName {
    NSString *cur = [CLDSettings.shared objectForKey:@"emoji.font"] ?: @"";
    NSUInteger i = [[self emojiIDs] indexOfObject:cur];
    NSString *n = i == NSNotFound ? [self emojiNames][0] : [self emojiNames][i];
    extern BOOL CLDEmojiChosenButNotLoaded(void);
    // 0.71: chosen, but not loaded (before a restart, or the file failed — the log says why).
    if (cur.length && CLDEmojiChosenButNotLoaded()) n = [n stringByAppendingString:CLDL(@" · после перезапуска")];
    return n;
}

// 0.61: the presets come from SkyTok's own release server, re-made for iOS (Noto and Blobmoji were
// Android-only CBDT bitmaps — iOS draws none of it: converted to Apple's sbix; all three set to
// the same clip-safe size). Faster than GitHub. Twemoji keeps its original as a fallback (iOS
// draws its COLR as is). The server answer is checked: a 404 page is never taken for a font.
// 0.62 (owner: «пусть шрифты качаются с GitHub-страниц проектов»): each preset straight from its
// own project on GitHub — Twemoji (Mozilla's COLR build), Noto Color Emoji (Google Fonts repo,
// its last CBDT build v2.051), Blobmoji (its releases). 0.65: the Android ones are rebuilt for iOS on the device.
- (NSArray<NSString *> *)emojiURLsFor:(NSString *)name {
    NSDictionary *gh = @{
        @"twemoji":  @"https://github.com/mozilla/twemoji-colr/releases/download/v0.7.0/Twemoji.Mozilla.ttf",
        @"noto":     @"https://raw.githubusercontent.com/googlefonts/noto-emoji/v2.051/fonts/NotoColorEmoji.ttf",
        @"blobmoji": @"https://github.com/C1710/blobmoji/releases/latest/download/Blobmoji.ttf",
    };
    NSString *u = gh[name];
    return u ? @[u] : @[];
}

- (void)pickEmojiFont {
    __weak typeof(self) ws = self;
    NSString *cur = [CLDSettings.shared objectForKey:@"emoji.font"] ?: @"";
    // 0.67: each row shows 😀 painted by THAT font (iOS's own for «Как в TikTok»); not downloaded
    // yet → a download sign. A font iOS can't paint shows no picture — you see it before choosing.
    NSMutableArray<UIImage *> *previews = [NSMutableArray array];
    UIImage *dl = [UIImage cld_symbol:@"arrow.down.circle"];
    for (NSString *id_ in [self emojiIDs]) {
        UIImage *p = nil;
        if (!id_.length) {
            p = CLDEmojiSystemPreview();
        } else {
            NSURL *u = CLDEmojiFileFor(id_);
            p = u ? CLDEmojiPreview(u) : nil;
        }
        [previews addObject:p ?: dl];
    }
    [CLDSheet showOptionsFrom:self title:CLDL(@"Шрифт эмодзи") options:[self emojiNames] images:previews
                     selected:(NSInteger)[[self emojiIDs] indexOfObject:cur] onPick:^(NSInteger i) {
        NSString *name = [ws emojiIDs][(NSUInteger)i];
        if (!name.length) {
            [CLDSettings.shared setObject:@"" forKey:@"emoji.font"];
            [ws rebuild]; [ws askFontRestart];
            return;
        }
        NSURL *have = CLDEmojiFileFor(name);
        if (have && CLDEmojiFileUsable(have)) { [ws useEmoji:name]; return; }
        if (have) [NSFileManager.defaultManager removeItemAtURL:have error:nil];   // an old unusable download (0.60: 404 page / CBDT)
        if ([name isEqualToString:@"custom"]) {
            // 0.73 (owner: «при импорте своего шрифта эмодзи либо не открывается проводник, либо всё
            // зависает»): opened once this list is really gone (not after a fixed 0.4 s), and first the
            // font files in Files → skytok → import — the system Files window only on request.
            [ws whenNoSheet:^{
                typeof(self) s0 = ws;
                if (!s0) return;
                CLDPickLocalFile(s0, CLDL(@"Свой шрифт эмодзи"), @[@"ttf", @"otf", @"ttc"],
                                 ^(NSURL *u) { [ws installEmojiFrom:u name:@"custom" downloaded:NO]; },
                                 ^{
                    typeof(self) s1 = ws;
                    if (!s1) return;
                    s1->_pickingSettings = NO;
                    s1->_pickingEmoji = YES;   // the delegate installs it as the emoji font
                    [s1 presentFontPicker];
                });
            } tries:0];
            return;
        }
        [ws downloadEmoji:name];
    }];
}

- (void)downloadEmoji:(NSString *)name {
    NSArray<NSString *> *urls = [self emojiURLsFor:name];
    CLDDownloadHUD *hud = [CLDDownloadHUD showInKeyWindow];
    [hud setTitle:CLDL(@"Шрифт эмодзи") subtitle:CLDL(@"скачиваю…")];
    [self downloadEmoji:name urls:urls index:0 hud:hud];
}

- (void)downloadEmoji:(NSString *)name urls:(NSArray<NSString *> *)urls index:(NSUInteger)i hud:(CLDDownloadHUD *)hud {
    if (i >= urls.count) { [hud failWithTitle:CLDL(@"Не удалось скачать шрифт")]; return; }
    NSURL *url = [NSURL URLWithString:urls[i]];
    __weak typeof(self) ws = self;
    [[NSURLSession.sharedSession downloadTaskWithURL:url completionHandler:^(NSURL *loc, NSURLResponse *r, NSError *e) {
        NSInteger code = [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 0;
        NSURL *tmp = nil;
        if (loc && !e && code == 200) {
            tmp = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"emoji-dl.ttf"]];
            [NSFileManager.defaultManager removeItemAtURL:tmp error:nil];
            if (![NSFileManager.defaultManager moveItemAtURL:loc toURL:tmp error:nil]) tmp = nil;
        }
        CLDLog(@"emoji font: %@ → HTTP %ld%@", url.host, (long)code, tmp ? @"" : @" (next source)");
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) s = ws;
            if (!tmp) { [s downloadEmoji:name urls:urls index:i + 1 hud:hud]; return; }
            [hud finishWithTitle:CLDL(@"Шрифт эмодзи") subtitle:CLDL(@"скачан")];
            [s installEmojiFrom:tmp name:name downloaded:YES];
        });
    }] resume];
}

// 0.65: Android-only colour fonts (CBDT — Noto, Blobmoji, any imported one) are rebuilt for iOS on
// the device (CLDConvertCBDTToSbix, in the background), then checked like any other font.
- (void)installEmojiFrom:(NSURL *)src name:(NSString *)name downloaded:(BOOL)downloaded {
    NSFileManager *fm = NSFileManager.defaultManager;
    [fm createDirectoryAtURL:CLDEmojiDir() withIntermediateDirectories:YES attributes:nil error:nil];
    NSString *pe = src.pathExtension.lowercaseString;
    NSString *ext = [@[@"otf", @"ttc", @"otc"] containsObject:pe] ? pe : @"ttf";
    for (NSString *e in @[@"ttf", @"otf", @"ttc", @"otc"])
        [fm removeItemAtURL:[CLDEmojiDir() URLByAppendingPathComponent:[NSString stringWithFormat:@"emoji-%@.%@", name, e]] error:nil];
    NSURL *dst = [CLDEmojiDir() URLByAppendingPathComponent:[NSString stringWithFormat:@"emoji-%@.%@", name, ext]];
    NSData *raw = [NSData dataWithContentsOfURL:src options:NSDataReadingMappedIfSafe error:nil];
    if (!raw) return;
    BOOL android = CLDFontIsCBDT(raw);
    CLDDownloadHUD *hud = nil;
    if (android) {
        hud = [CLDDownloadHUD showInKeyWindow];
        [hud setTitle:CLDL(@"Шрифт эмодзи") subtitle:CLDL(@"переделываю для iOS…")];
    }
    __weak typeof(self) ws = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSData *conv = android ? CLDConvertCBDTToSbix(raw) : nil;
        // 0.69: no gaps after ❤️ / between emoji — joiner / selector / space widths fixed (any font).
        NSData *spaced = CLDEmojiFixSpacing(conv ?: raw);
        if (spaced) conv = spaced;
        BOOL ok = conv ? [conv writeToURL:dst atomically:YES] : [fm copyItemAtURL:src toURL:dst error:nil];
        BOOL usable = ok && CLDEmojiFileUsable(dst);
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) s = ws;
            if (android) { if (usable) [hud finishWithTitle:CLDL(@"Шрифт эмодзи") subtitle:CLDL(@"готов")]; else [hud failWithTitle:CLDL(@"Шрифт не подходит")]; }
            if (!s || !ok) return;
            if (!usable) {
                [fm removeItemAtURL:dst error:nil];
                [CLDSheet showActionsFrom:s title:CLDL(@"Шрифт не подходит")
                                 subtitle:CLDL(@"В этом файле iOS не нашла эмодзи, которые умеет рисовать. Нужен цветной шрифт формата sbix или COLR.")
                                  actions:@[CLDL(@"Понятно")] symbols:@[@"exclamationmark.triangle"] destructive:-1 onPick:^(__unused NSInteger i) {}];
                return;
            }
            [s useEmoji:name];
        });
    });
}

- (void)useEmoji:(NSString *)name {
    [CLDSettings.shared setObject:name forKey:@"emoji.font"];
    [self rebuild];
    [self askFontRestart];
}

// 0.75 (owner: «окно о перезагрузке мгновенно закрывается, и мод зависает»): it was shown from inside
// the emoji list's pick callback, while that list was still closing — the new sheet went with it and
// the screen stayed blocked. Now only after the list is really gone (as «Своя тема», 0.72).
- (void)askFontRestart {
    __weak typeof(self) ws = self;
    dispatch_async(dispatch_get_main_queue(), ^{ [ws whenNoSheet:^{ [ws showFontRestartSheet]; } tries:0]; });
}
- (void)showFontRestartSheet {
    __weak typeof(self) ws = self;
    if (!self.view.window) return;
    (void)ws;
    [self updateRestartBar];   // 16.12: the restart bar at the foot, not a sheet
}

- (void)removeOldFontExcept:(NSString *)keep {
    NSString *old = [self customFontName];
    if (old && ![old isEqualToString:keep])
        [NSFileManager.defaultManager removeItemAtURL:[[self fontsDir] URLByAppendingPathComponent:old] error:nil];
}

- (void)removeCustomFont {
    [self removeOldFontExcept:nil];
    [CLDSettings.shared setObject:nil forKey:@"font.custom"];
    if ([CLDSettings.shared integerForKey:@"font.family"] == 4) [CLDSettings.shared setInteger:0 forKey:@"font.family"];
    [self rebuild];
}

// Closing plays the opening backwards (CLDMenuTurn).
- (void)cldClose { [self.navigationController dismissViewControllerAnimated:YES completion:nil]; }

@end
