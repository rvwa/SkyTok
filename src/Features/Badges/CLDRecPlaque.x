// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// «Рекомендуемый» as a plate in the profile (owner 0.47, photo: under the counters, full width):
// ✅ Рекомендуемый / Администрация SkyTok отметила этот аккаунт как хороший. Причина: «…».
// The profile header measures itself through -[TTKProfileHeaderView viewHeight]; the plate's
// height is added there, so TikTok makes the room itself (header, tabs, the grid below all
// move), and the header's blocks after the counters are shifted down by the same amount.
#import "CLDM3Table.h"
#import "CLDFront.h"
#import "CLDInfoCard.h"
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDSafeKV.h"
#import "CLDSettings.h"
#import "CLDRegistry.h"
#import "CLDLogger.h"
#import "CLDTheme.h"
#import "CLDLoc.h"
#import "CLDSheet.h"
#import "CLDPlayMorph.h"
#import "CLDTune.h"
#import "CLDM3Motion.h"
#import "CLDGlyph.h"
#import "CLDHomeParts.h"
#import "CLDGlassPlate.h"
#import "CLDHostTheme.h"
// 2.1.21: the account's Telegram (Features/Links/CLDPatcherAccount.m)
NSString *CLDTelegramFor(NSString *uid);
void CLDTelegramOpen(NSString *username);

NSDictionary *CLDSocialRec(NSString *uid);
BOOL CLDSocialRecIsBad(NSDictionary *rec);   // CLDSocial.m
static const void *kPlateKey = &kPlateKey;
static const void *kPlateHKey = &kPlateHKey;

static id CLDKV(id o, NSString *k) {
    if (!o) return nil;
    return CLDSafeKV(o, k);
}

// Whose profile this header shows: a user model on the header / its controllers, else the own
// one in the profile tab, else the profile last opened.
static NSString *CLDHeaderUID(UIView *header) {
    for (UIResponder *r = header; r; r = r.nextResponder) {
        for (NSString *k in @[@"user", @"userModel", @"profileUser"]) {
            id u = [r respondsToSelector:NSSelectorFromString(k)] ? CLDKV(r, k) : nil;
            NSString *uid = u ? [CLDRegistry.shared uidFromUser:u] : nil;
            if (uid.length) return uid;
        }
    }
    for (UIResponder *r = header; r; r = r.nextResponder) {
        if (![r isKindOfClass:UIViewController.class]) continue;
        NSString *n = NSStringFromClass(r.class);
        if ([n containsString:@"ProfileHome"]) return [CLDRegistry.shared currentUID];
        if ([n containsString:@"Profile"]) break;
    }
    id uid = CLDRegistry.shared.lastViewed[@"uid"];
    return [uid isKindOfClass:NSString.class] ? uid : nil;
}

NSString *CLDProfileUIDFor(UIView *v) { return CLDHeaderUID(v); }   // whose profile a view of it shows

// The nickname of the user this header shows (TikTok's user model on the header or its controllers).
static NSString *CLDHeaderNick(UIView *header) {
    for (UIResponder *r = header; r; r = r.nextResponder) {
        for (NSString *k in @[@"user", @"userModel", @"profileUser"]) {
            id u = [r respondsToSelector:NSSelectorFromString(k)] ? CLDKV(r, k) : nil;
            id n = u ? CLDKV(u, @"nickname") : nil;
            if ([n isKindOfClass:NSString.class] && [n length])
                return [(NSString *)n stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        }
    }
    return nil;
}

__attribute__((unused)) static NSString *CLDRecText(NSDictionary *rec) {
    NSMutableString *t = [NSMutableString stringWithString:CLDL(@"Администрация SkyTok отметила этот аккаунт как хороший.")];
    NSString *reason = [rec[@"reason"] isKindOfClass:NSString.class] ? rec[@"reason"] : @"";
    if (reason.length) [t appendFormat:CLDL(@" Причина: «%@»."), reason];
    return t;
}

// 0.61 (owner: «плашку сделай красивее, минималистичнее, чтобы в любой ситуации идеально
// отображалась»): one compact capsule — accent seal, «Рекомендуемый», then the reason in
// secondary text, cut with … on one line; the full text on a tap. 34 pt tall (was ~90), its
// width hugs the content, so it fits every profile header.
static UIFont *CLDRecTitleFont(void) { return [CLDTheme.shared bodyFontOfSize:14 weight:UIFontWeightSemibold]; }
static UIFont *CLDRecBodyFont(void) { return [CLDTheme.shared bodyFontOfSize:14 weight:UIFontWeightRegular]; }
static const CGFloat kRecH = 34, kRecGap = 10;

// The plate's full height (with its gap) for this width, 0 when there is no recommendation.
static CGFloat CLDRecHeight(NSDictionary *rec, CGFloat width) {
    return rec && width >= 100 ? kRecH + kRecGap : 0;
}

static NSString *CLDRecReason(NSDictionary *rec) {
    NSString *r = [rec[@"reason"] isKindOfClass:NSString.class] ? rec[@"reason"] : @"";
    return [r stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

@interface CLDRecPlate : UIView
@property (nonatomic, strong) UIImageView *seal;
@property (nonatomic, strong) UILabel *label;
@property (nonatomic, copy) NSDictionary *rec;
@property (nonatomic) CGFloat maxW;
@end
@implementation CLDRecPlate
- (instancetype)init {
    if ((self = [super initWithFrame:CGRectZero])) {
        self.layer.cornerRadius = kRecH / 2;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        _seal = [UIImageView new];
        _seal.contentMode = UIViewContentModeScaleAspectFit;
        _label = [UILabel new];
        _label.numberOfLines = 1;
        _label.lineBreakMode = NSLineBreakByTruncatingTail;
        [self addSubview:_seal];
        [self addSubview:_label];
        [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tap)]];
    }
    return self;
}
- (void)fill:(NSDictionary *)rec {
    self.rec = rec;
    UIColor *acc = CLDTheme.shared.accentBright;
    self.backgroundColor = [acc colorWithAlphaComponent:0.16];
    _seal.image = [UIImage systemImageNamed:@"checkmark.seal.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightSemibold]];
    _seal.tintColor = acc;
    NSMutableAttributedString *t = [[NSMutableAttributedString alloc] initWithString:CLDL(@"Рекомендуемый")
        attributes:@{NSFontAttributeName: CLDRecTitleFont(), NSForegroundColorAttributeName: UIColor.labelColor}];
    NSString *reason = CLDRecReason(rec);
    if (reason.length)
        [t appendAttributedString:[[NSAttributedString alloc] initWithString:[@"  ·  " stringByAppendingString:reason]
            attributes:@{NSFontAttributeName: CLDRecBodyFont(), NSForegroundColorAttributeName: UIColor.secondaryLabelColor}]];
    _label.attributedText = t;
}
// Width hugging the content, never wider than the header allows.
- (CGFloat)fitWidth {
    CGFloat textW = ceil([_label.attributedText boundingRectWithSize:CGSizeMake(1000, kRecH) options:NSStringDrawingUsesLineFragmentOrigin context:nil].size.width);
    return MIN(self.maxW, 12 + 18 + 8 + textW + 14);
}
- (void)layoutSubviews {
    [super layoutSubviews];
    if (self.bounds.size.height < kRecH - 1) return;   // the small chip (0.70) is placed by CLDPlaceChip
    _seal.frame = CGRectMake(12, (kRecH - 18) / 2, 18, 18);
    _label.frame = CGRectMake(38, 0, MAX(0, self.bounds.size.width - 38 - 14), kRecH);
}
- (void)tap {
    NSMutableString *t = [NSMutableString stringWithString:CLDL(@"Администрация SkyTok отметила этот аккаунт как хороший.")];
    NSString *reason = CLDRecReason(self.rec);
    if (reason.length) [t appendFormat:CLDL(@" Причина: «%@»."), reason];
    if (CLDM3Say(CLDL(@"Рекомендуемый"), t, CLDL(@"Понятно"))) return;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:CLDL(@"Рекомендуемый") message:t preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    UIViewController *top = self.window.rootViewController;
    while (top.presentedViewController) top = top.presentedViewController;
    [top presentViewController:a animated:YES completion:nil];
}
@end

// 0.70 (owner: «плашка «Рекомендуемый» в профиле не отображается»): TikTok 47.6 no longer has
// -[TTKProfileHeaderView viewHeight] (the class is empty in the 47.6 class-dump), so the room for
// the plate was never made and it was never drawn. Then it goes on the @handle line instead,
// after the badges: «✓ Рекомендуемый», or just the seal when the line is short; a tap shows why.
static const void *kChipKey = &kChipKey;
__unused static void CLDPlaceChip(UIView *header, NSDictionary *rec) {
    CLDRecPlate *chip = objc_getAssociatedObject(header, kChipKey);
    UILabel *handle = nil;
    NSMutableArray<UIView *> *level = [NSMutableArray arrayWithObject:header];
    for (int d = 0; d < 10 && level.count && !handle; d++) {
        NSMutableArray *next = [NSMutableArray array];
        for (UIView *v in level) {
            if (v.hidden || [v isKindOfClass:CLDRecPlate.class]) continue;
            if ([v isKindOfClass:UILabel.class] && [((UILabel *)v).text hasPrefix:@"@"]) { handle = (UILabel *)v; break; }
            [next addObjectsFromArray:v.subviews];
        }
        level = next;
    }
    if (!rec || !handle || !handle.window) { [chip removeFromSuperview]; return; }
    // The line: the handle's row (the view holding it and the badge row), as wide as the header column.
    UIView *row = handle.superview;
    while (row.superview && row.superview != header && row.bounds.size.width < 160) row = row.superview;
    CGFloat end = CGRectGetMaxX([handle convertRect:handle.bounds toView:row]);
    for (UIView *s in row.subviews) {
        if (s == chip || s.hidden) continue;
        CGRect f = s.frame;
        if (fabs(CGRectGetMidY(f) - CGRectGetMidY([handle convertRect:handle.bounds toView:row])) < 8) end = MAX(end, CGRectGetMaxX(f));
    }
    if (!chip) {
        chip = [CLDRecPlate new];
        objc_setAssociatedObject(header, kChipKey, chip, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (chip.superview != row) [row addSubview:chip];
    [chip fill:rec];
    chip.layer.borderWidth = 0;
    CGFloat room = row.bounds.size.width - end - 6;
    CGFloat midY = CGRectGetMidY([handle convertRect:handle.bounds toView:row]);
    CGFloat ch = 22;
    chip.layer.cornerRadius = ch / 2;
    chip.maxW = room;
    CGFloat w = [chip fitWidth];
    BOOL iconOnly = room < MIN(w, 120);
    if (iconOnly) { chip.label.hidden = YES; w = ch; } else { chip.label.hidden = NO; w = MIN(w, room); }
    chip.frame = CGRectMake(end + 6, round(midY - ch / 2), w, ch);
    chip.seal.frame = iconOnly ? CGRectMake(3, 3, 16, 16) : CGRectMake(6, 3, 16, 16);
    if (!iconOnly) chip.label.frame = CGRectMake(26, 0, MAX(0, w - 26 - 8), ch);
    chip.hidden = NO;
    if (room >= ch) return;
    // The line is full (badges): a seal on the avatar's lower-left corner, like a verified mark.
    UIView *avatar = nil;
    Class avCls = NSClassFromString(@"TTKProfileAvatarContainerView");
    NSMutableArray<UIView *> *lv = [NSMutableArray arrayWithObject:header];
    for (int d = 0; d < 10 && lv.count && !avatar; d++) {
        NSMutableArray *next = [NSMutableArray array];
        for (UIView *v in lv) { if (avCls && [v isKindOfClass:avCls]) { avatar = v; break; } [next addObjectsFromArray:v.subviews]; }
        lv = next;
    }
    if (!avatar) { chip.hidden = YES; return; }
    if (chip.superview != header) [header addSubview:chip];
    CGRect af = [avatar convertRect:avatar.bounds toView:header];
    CGFloat s = 26;
    chip.label.hidden = YES;
    chip.layer.cornerRadius = s / 2;
    chip.frame = CGRectMake(CGRectGetMinX(af) + 2, CGRectGetMaxY(af) - s - 2, s, s);
    chip.seal.frame = CGRectMake(4, 4, s - 8, s - 8);
    chip.backgroundColor = CLDTheme.shared.bg;   // a solid ring, so the seal reads on any picture
    chip.layer.borderWidth = 2;
    chip.layer.borderColor = CLDTheme.shared.accentBright.CGColor;
    CLDFront(header, chip);
}

// 2.1.4 (owner, ТЗ 7.2, photos 2 and 3): capsules in the profile — «✅ Рекомендовано» (not a badge any more) and the
// frame the account wears («😇 Ангельское свечение»); a tap tells when, why and who (the recommendation) / what the frame is.
// Own profile: in the row of TikTok's own pills, right after «TikTok Studio» (photo 2, purple then red); any
// profile without that row: on the @handle line after the badges; no room there — the next line under it is not
// TikTok's, so they wait in the @handle line's free space only (never over TikTok's buttons).
// 2.1.14 (owner: «кнопки в новом виде профиля просто не нажимаются»): TikTok's bio block has its own tap gesture, and
// UIKit lets a parent's tap gesture win over a plain UIControl (only UIButton and a few system controls get the touch
// first). The mod's controls there carry a tap gesture of their own that every other gesture has to wait for.
@interface CLDTapFirst : NSObject <UIGestureRecognizerDelegate>
+ (void)arm:(UIControl *)c;
@end
@protocol CLDOwnPress - (BOOL)ownPress; @end   // a control that answers the finger in its own way
@implementation CLDTapFirst
+ (instancetype)shared { static CLDTapFirst *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [CLDTapFirst new]; }); return s; }
+ (void)arm:(UIControl *)c {
    UITapGestureRecognizer *t = [[UITapGestureRecognizer alloc] initWithTarget:[self shared] action:@selector(tap:)];
    t.delegate = [self shared];
    [c addGestureRecognizer:t];
}
- (void)tap:(UITapGestureRecognizer *)g {
    UIControl *c = [g.view isKindOfClass:UIControl.class] ? (UIControl *)g.view : nil;
    if (!c.enabled || g.state != UIGestureRecognizerStateRecognized) return;
    if ([c respondsToSelector:@selector(ownPress)] && [(id<CLDOwnPress>)c ownPress]) { [c sendActionsForControlEvents:UIControlEventTouchUpInside]; return; }
    [UIView animateWithDuration:0.08 animations:^{ c.transform = CGAffineTransformMakeScale(0.96, 0.96); }
                     completion:^(__unused BOOL f) { [UIView animateWithDuration:0.18 animations:^{ c.transform = CGAffineTransformIdentity; }]; }];
    [c sendActionsForControlEvents:UIControlEventTouchUpInside];
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)other { return YES; }
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRequireFailureOfGestureRecognizer:(UIGestureRecognizer *)other { return NO; }
@end

@interface CLDProfileCapsule : UIControl
@property (nonatomic, strong) UILabel *label;
@property (nonatomic, strong) UIImageView *icon;   // 2.1.13: the frame's own picture (owner: «не смайликом, а её картинкой»)
@property (nonatomic, copy) NSString *kind;   // "rec" / "frame"
@property (nonatomic, copy) NSString *uid;
@property (nonatomic) BOOL heldFired;
@property (nonatomic) BOOL m3Chip;   // 19.12: the new profile's chip, as on the reference №01 (see CLDChipLook)
- (void)trackNamed:(NSString *)name cover:(UIImage *)cover own:(BOOL)own;   // 23.12: «music» — cover, sign, name, gear
@end
void CLDMusicBeat(UIView *cover, NSString *uid);   // CLDProfileMusic.m (23.12): the cover beats while the account's track plays
BOOL CLDMusicLoadingFor(NSString *uid);
NSArray<NSDictionary *> *CLDMusicFor(NSString *uid, UIView *header);              // CLDProfileMusic.m (2.1.74)
void CLDMusicOpen(NSString *uid, NSString *nick, NSUInteger index, UIView *header);
void CLDMusicTapProfile(NSString *uid, NSString *nick, UIView *header);   // 25.12: plays and pauses, as in the reference
BOOL CLDMusicLiked(NSDictionary *t);                                      // CLDMusicHub.m
void CLDMusicToggleLike(NSDictionary *t, UIViewController *host);
void CLDMusicTell(UIViewController *host, NSString *text);
void CLDMusicProfileTrackSheet(UIViewController *host, NSDictionary *track);   // CLDProfileMusic.m (2.1.87)
void CLDMusicHubOpen(UIViewController *host);   // CLDMusicHub.m
void CLDMusicCoverFor(NSDictionary *track, void (^done)(UIImage *img));
BOOL CLDMusicPlayingFor(NSString *uid);
void CLDLayoutProfileStickers(UIView *header, NSString *uid);   // CLDProfileStickers.m (2.1.74)
NSDictionary *CLDSocialMe(NSString *uid);
void CLDSocialPublishMe(NSDictionary *fields, void (^done)(BOOL ok, NSString *msg));
static void CLDCapsReorder(UIViewController *host);
static NSArray<NSString *> *gCLDOwnKinds;   // the capsules on your own profile, in the order shown
static __weak UIView *gCLDOwnHeader;
// a capsule's name in the published order: one name for both looks of a capsule
static NSString *CLDCapKey(NSString *k) {
    if ([k isEqualToString:@"bad"]) return @"rec";
    if ([k isEqualToString:@"musicAdd"]) return @"music";
    return k;
}
static NSArray<NSString *> *CLDCapsOrderFor(NSString *uid) {
    id caps = CLDSocialMe(uid)[@"caps"];
    return [caps isKindOfClass:NSArray.class] ? caps : nil;
}
void CLDEditProfileStickers(UIView *header);
NSDictionary *CLDCosmeticsFor(NSString *uid, UIView *header);
static NSString *CLDFrameName(NSString *fid);
static NSDate *CLDJoinedDate(NSString *uid);
static NSDictionary *CLDPLikeFor(NSString *uid, UIView *header);
static void CLDPLikeVote(NSString *uid, id vote, UIViewController *from);
// 23.12: the track's capsule by the reference's ProfileTrack.pill — 44 high, 6 to the cover of 32, 10, the sign 20, 6, the
// name (14, at most 190), then on your own profile 6 and the gear's box of 34 with 6 to the edge (14 to the edge on others').
// Low capsules (the row of chips) have the same parts, smaller.
// 25.12: on others' profiles a heart of 20 stands there, 10 from the name.
typedef struct { CGFloat pad, cover, toSign, sign, toWords, words, toGear, gear, end; } CLDTrackRow;
static CLDTrackRow CLDTrackRowFor(CGFloat h, BOOL own) {
    if (h >= 40) return (CLDTrackRow){ 6, 32, 10, 20, 6, 190, own ? 6 : 10, own ? 34 : 20, own ? 6 : 14 };
    return (CLDTrackRow){ 6, h - 10, 6, 14, 4, 150, own ? 6 : 8, own ? 26 : 14, own ? 4 : 12 };
}
@implementation CLDProfileCapsule {
    UIImageView *_sign;          // 25.12: the reference's signs, changed at once
    NSString *_signShown;
    CLDShapeSpinner *_wait;
    UIImageView *_gear;
    BOOL _track, _own;
}
- (void)trackNamed:(NSString *)name cover:(UIImage *)cover own:(BOOL)own {
    if (!_sign) {
        _sign = [UIImageView new];
        _sign.contentMode = UIViewContentModeScaleAspectFit;
        _wait = [CLDShapeSpinner new];
        _wait.hidden = YES;
        _gear = [UIImageView new];
        _gear.contentMode = UIViewContentModeCenter;
        for (UIView *v in @[_sign, _wait, _gear]) { v.userInteractionEnabled = NO; [self addSubview:v]; }
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(trackChanged) name:@"CLDMusicChanged" object:nil];
    }
    _track = YES;
    _own = own;
    _icon.hidden = NO;
    _icon.image = cover ?: [UIImage systemImageNamed:@"music.note"];
    if (![_label.text isEqualToString:name] || _label.attributedText.length != name.length) _label.text = name;
    _label.textColor = UIColor.labelColor;
    _sign.tintColor = _wait.color = UIColor.labelColor;
    _gear.hidden = NO;
    BOOL low = self.bounds.size.height < 40 && self.bounds.size.height > 0;
    if (own) _gear.image = [UIImage cld_glyph:@"settings" box:low ? 16 : 20];
    else [self heart];
    _gear.tintColor = own ? UIColor.secondaryLabelColor : [UIColor.labelColor colorWithAlphaComponent:0.8];
    CLDMusicBeat(_icon, self.uid);
    [self trackChanged];
    [self setNeedsLayout];
}
// what the account's track is, and whether it is among yours
- (NSDictionary *)track { return CLDMusicFor(self.uid, nil).firstObject; }
- (void)heart {
    BOOL liked = CLDMusicLiked([self track]), low = self.bounds.size.height < 40 && self.bounds.size.height > 0;
    _gear.image = [UIImage cld_glyph:liked ? @"favorite_fill" : @"favorite" box:low ? 14 : 20];
}
// the end of the capsule: the gear on your own profile, the heart on others', a little more than its box
- (BOOL)endHas:(CGFloat)x { return _track && !_gear.hidden && x >= _gear.frame.origin.x - (_own ? 0 : 8); }
- (void)likeTrack {
    NSDictionary *t = [self track];
    UIViewController *top = self.window.rootViewController;
    while (top.presentedViewController) top = top.presentedViewController;
    if (!t || !top) return;
    CLDMusicToggleLike(t, top);
    [self heart];
    CLDMusicTell(top, CLDMusicLiked(t) ? CLDL(@"Трек в твоей музыке") : CLDL(@"Трек убран из твоей музыки"));
}
- (void)trackChanged {
    if (!_track) return;
    if (!_own) [self heart];
    BOOL playing = CLDMusicPlayingFor(self.uid), waits = CLDMusicLoadingFor(self.uid);
    NSString *sign = playing ? @"pause_fill" : @"play_arrow";
    if (![sign isEqualToString:_signShown ?: @""]) { _signShown = sign; _sign.image = [UIImage cld_glyph:sign box:20]; }
    if (_wait.hidden == waits) _wait.hidden = !waits;
    _sign.alpha = waits ? 0 : 1;
    self.accessibilityLabel = [NSString stringWithFormat:@"%@, %@", _label.text ?: @"", playing ? CLDL(@"Пауза") : CLDL(@"Играть")];
}
// the capsule turned into another kind: the track's parts go
- (void)setKind:(NSString *)kind {
    _kind = [kind copy];
    if ([kind isEqualToString:@"music"] || !_track) return;
    _track = NO;
    _sign.alpha = 0;
    _wait.hidden = _gear.hidden = YES;
    self.accessibilityLabel = nil;
    CLDMusicBeat(_icon, nil);
}
- (void)layoutTrack {
    CGFloat h = self.bounds.size.height, W = self.bounds.size.width;
    CLDTrackRow t = CLDTrackRowFor(h, _own);
    BOOL m3 = CLDTheme.shared.design == CLDDesignMaterial;
    self.layer.cornerRadius = h / 2;
    self.clipsToBounds = YES;
    self.layer.borderWidth = m3 || h < 40 ? 0 : 1;   // the reference: the outline belongs to its glass look only
    self.layer.borderColor = [[UIColor.labelColor colorWithAlphaComponent:0.15] resolvedColorWithTraitCollection:self.traitCollection].CGColor;
    _icon.bounds = CGRectMake(0, 0, t.cover, t.cover);   // not the frame: the cover is scaled by the beat
    _icon.center = CGPointMake(t.pad + t.cover / 2, h / 2);
    CGFloat x = t.pad + t.cover + t.toSign;
    _sign.frame = _wait.frame = CGRectMake(x, (h - t.sign) / 2, t.sign, t.sign);
    x += t.sign + t.toWords;
    CGFloat right = W - t.end - t.gear - t.toGear;
    _label.hidden = NO;
    _label.textAlignment = NSTextAlignmentNatural;
    _label.frame = CGRectMake(x, 0, MAX(0, right - x), h);
    _gear.bounds = CGRectMake(0, 0, t.gear, t.gear);
    _gear.center = CGPointMake(W - t.end - t.gear / 2, h / 2);
}
- (CGFloat)trackWidth {
    CLDTrackRow t = CLDTrackRowFor(self.bounds.size.height > 0 ? self.bounds.size.height : 28, _own);
    CGFloat words = MIN(t.words, ceil([_label sizeThatFits:CGSizeMake(1000, 40)].width));
    return t.pad + t.cover + t.toSign + t.sign + t.toWords + words + t.toGear + t.gear + t.end;
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (instancetype)init {
    if ((self = [super initWithFrame:CGRectZero])) {
        _label = [UILabel new];
        _label.textAlignment = NSTextAlignmentCenter;
        _label.font = [CLDTheme.shared bodyFontOfSize:14 weight:UIFontWeightSemibold];
        _label.adjustsFontSizeToFitWidth = YES;
        _label.minimumScaleFactor = 0.8;
        [self addSubview:_label];
        _icon = [UIImageView new];
        _icon.contentMode = UIViewContentModeScaleAspectFit;
        _icon.hidden = YES;
        [self addSubview:_icon];
        self.layer.cornerCurve = kCACornerCurveContinuous;
        [self addTarget:self action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
        [CLDTapFirst arm:self];
    }
    return self;
}
// 2.1.14 (owner: «вкладки с рамкой и рекомендовано более миниатюрными, а также MD3»): a Material 3 chip — 8 pt corners,
// a leading icon, 8 pt before it and 12 pt after the words.
static CGFloat CLDChipIcon(CGFloat h) { return MAX(12, MIN(16, h - 10)); }
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat h = self.bounds.size.height;
    if (_track) { [self layoutTrack]; return; }
    if (self.m3Chip) {   // 19.12: a rounded rectangle (8), the picture 18 at 8 from the edge, 8 to the words, 16 after them
        self.layer.cornerRadius = 8;
        self.layer.borderWidth = 0;
        self.clipsToBounds = YES;
        BOOL pic = _icon.image && !_icon.hidden;
        _icon.frame = CGRectMake(8, (h - 18) / 2, 18, 18);
        _label.hidden = !_label.text.length;
        _label.textAlignment = pic ? NSTextAlignmentNatural : NSTextAlignmentCenter;
        _label.frame = pic ? CGRectMake(34, 0, MAX(0, self.bounds.size.width - 34 - 16), h) : CGRectInset(self.bounds, 16, 0);
        return;
    }
    _label.textAlignment = NSTextAlignmentCenter;
    // 2.1.54 (owner: «вкладки рекомендовано и т. д. как раньше, просто более формы пилюли, и чтобы не выходили за капсулу»;
    // photo 2): a full pill, the picture inside it (the frame's a little bigger than an icon, never past the edge)
    self.layer.cornerRadius = h / 2;
    BOOL pic = _icon.image && !_icon.hidden;
    CGFloat s = CLDChipIcon(h);
    if ([self.kind isEqualToString:@"frame"]) s = MAX(s, h - 4);
    BOOL bigMusic = h >= 40 && ([self.kind isEqualToString:@"music"] || [self.kind isEqualToString:@"musicAdd"]);
    if (bigMusic && [self.kind isEqualToString:@"music"]) s = h - 12;   // 2.1.121: the cover, not an icon (18.12: 32 in 44)
    self.layer.borderWidth = bigMusic ? 1 : 0;
    if (bigMusic) self.layer.borderColor = [[UIColor.labelColor colorWithAlphaComponent:0.16] resolvedColorWithTraitCollection:self.traitCollection].CGColor;
    self.clipsToBounds = YES;
    _icon.frame = CGRectMake(bigMusic ? 7 : 8, (h - s) / 2, s, s);
    _label.hidden = !_label.text.length;
    _label.frame = pic ? CGRectMake(8 + s + 6, 0, MAX(0, self.bounds.size.width - (8 + s + 6) - 14), h) : CGRectInset(self.bounds, 14, 0);
}
- (BOOL)ownPress { return _track; }
- (void)setHighlighted:(BOOL)h {
    if (h == self.highlighted) return;
    [super setHighlighted:h];
    if (_track) { CLDTuneTouch(self, h); return; }   // the reference's press: 0.985 in 110 ms, back in 140
    CGFloat k = 0.95;
    [UIView animateWithDuration:h ? 0.11 : 0.14 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:^{ self.transform = h ? CGAffineTransformMakeScale(k, k) : CGAffineTransformIdentity; } completion:nil];
}
// 2.1.75 (owner: «сделай возможность менять местами капсулы долгим нажатием, чтобы у всех так было»): a hold on your own
// profile's capsule opens their order. Timed from the touch itself: the tap gesture (CLDTapFirst) makes gestures wait.
- (BOOL)beginTrackingWithTouch:(UITouch *)t withEvent:(UIEvent *)e {
    objc_setAssociatedObject(self, @selector(beginTrackingWithTouch:withEvent:), @([t locationInView:self].x), OBJC_ASSOCIATION_RETAIN_NONATOMIC);   // 2.1.87: the gear
    self.heldFired = NO;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(heldFire) object:nil];
    // 2.1.127 (supporters' chat: «почему, когда пытаюсь на музыку нажать, настройки открываются»): on the music capsule
    // the hold is longer, so a slow tap plays instead of opening the order; a finger that moves cancels it
    objc_setAssociatedObject(self, @selector(continueTrackingWithTouch:withEvent:), [NSValue valueWithCGPoint:[t locationInView:self]], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (self.uid.length && (_track || [self.uid isEqualToString:[CLDRegistry.shared currentUID] ?: @""]))
        [self performSelector:@selector(heldFire) withObject:nil afterDelay:[self.kind isEqualToString:@"music"] && _own ? 0.9 : 0.55];
    return [super beginTrackingWithTouch:t withEvent:e];
}
- (BOOL)continueTrackingWithTouch:(UITouch *)t withEvent:(UIEvent *)e {
    CGPoint a = [objc_getAssociatedObject(self, _cmd) CGPointValue], b = [t locationInView:self];
    if (hypot(b.x - a.x, b.y - a.y) > 10) [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(heldFire) object:nil];
    return [super continueTrackingWithTouch:t withEvent:e];
}
- (void)endTrackingWithTouch:(UITouch *)t withEvent:(UIEvent *)e {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(heldFire) object:nil];
    [super endTrackingWithTouch:t withEvent:e];
}
- (void)cancelTrackingWithEvent:(UIEvent *)e {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(heldFire) object:nil];
    [super cancelTrackingWithEvent:e];
}
- (void)heldFire {
    if (!self.window || !self.isTracking) return;
    self.heldFired = YES;
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    if (_track && !_own) {
        CLDMusicOpen(self.uid, [CLDRegistry.shared nameForUID:self.uid] ?: @"", 0, objc_getAssociatedObject(self, @selector(layoutSubviews)) ?: self.superview);
        return;
    }
    UIViewController *top = self.window.rootViewController;
    while (top.presentedViewController) top = top.presentedViewController;
    if (top) CLDCapsReorder(top);
}
- (CGFloat)fitWidth {
    if (_track) return [self trackWidth];
    BOOL pic = _icon.image && !_icon.hidden;
    if (self.m3Chip) {
        CGFloat tw = _label.text.length ? ceil([_label sizeThatFits:CGSizeMake(400, 40)].width) : 0;
        return pic ? 34 + tw + 16 : 16 + tw + 16;
    }
    CGFloat h = self.bounds.size.height > 0 ? self.bounds.size.height : 28, s = CLDChipIcon(h);
    if ([self.kind isEqualToString:@"frame"]) s = MAX(s, h - 4);
    if (h >= 40 && [self.kind isEqualToString:@"music"]) s = h - 14;
    CGFloat tw = _label.text.length ? ceil([_label sizeThatFits:CGSizeMake(400, 40)].width) : 0;
    if (!tw) return pic ? 8 + s + 8 : 24;
    return (pic ? 8 + s + 6 : 14) + tw + 14;
}
- (void)tapped {
    if (self.heldFired) { self.heldFired = NO; return; }   // 2.1.75: the hold opened the order already
    // 2.1.21 (owner 24.11: «кнопка Telegram в TikTok-профиле»): the account's Telegram, linked through @SkyTok_Robot
    if ([self.kind isEqualToString:@"tg"]) { [[UISelectionFeedbackGenerator new] selectionChanged]; CLDTelegramOpen(CLDTelegramFor(self.uid)); return; }
    if ([self.kind isEqualToString:@"plike"]) {
        UIViewController *top = self.window.rootViewController;
        while (top.presentedViewController) top = top.presentedViewController;
        NSDictionary *pl = CLDPLikeFor(self.uid, nil);
        NSString *mine = [pl[@"mine"] isKindOfClass:NSString.class] ? pl[@"mine"] : @"";
        if ([self.uid isEqualToString:CLDRegistry.shared.currentUID ?: @""]) {
            [CLDInfoCard showWithIcon:[UIImage systemImageNamed:@"hand.thumbsup"] tint:CLDTheme.shared.accentBright title:CLDL(@"Оценки профиля")
                                 body:[NSString stringWithFormat:CLDL(@"Нравится: %@, не нравится: %@."), pl[@"likes"] ?: @0, pl[@"dislikes"] ?: @0]
                              details:@[CLDL(@"Оценки ставят пользователи SkyTok, видят все с модом. Себе поставить нельзя.")]];
            return;
        }
        NSString *uid = self.uid;
        NSMutableArray *acts = [NSMutableArray arrayWithObjects:[NSString stringWithFormat:CLDL(@"Нравится · %@"), pl[@"likes"] ?: @0],
                                [NSString stringWithFormat:CLDL(@"Не нравится · %@"), pl[@"dislikes"] ?: @0], nil];
        NSMutableArray *syms = [NSMutableArray arrayWithObjects:@"hand.thumbsup", @"hand.thumbsdown", nil];
        if (mine.length) { [acts addObject:CLDL(@"Убрать оценку")]; [syms addObject:@"arrow.uturn.backward"]; }
        UIViewController *from = top;
        [CLDSheet showActionsFrom:top title:CLDL(@"Оценка профиля") subtitle:CLDL(@"Видят все пользователи SkyTok. Один голос с подтверждённого аккаунта.")
                          actions:acts symbols:syms destructive:-1 onPick:^(NSInteger k) {
            if (k == 0) CLDPLikeVote(uid, [mine isEqualToString:@"like"] ? nil : @"like", from);
            else if (k == 1) CLDPLikeVote(uid, [mine isEqualToString:@"dislike"] ? nil : @"dislike", from);
            else if (k == 2) CLDPLikeVote(uid, nil, from);
        }];
        return;
    }
    if ([self.kind isEqualToString:@"stickers"]) {
        [[UISelectionFeedbackGenerator new] selectionChanged];
        UIView *header = objc_getAssociatedObject(self, @selector(layoutSubviews));
        if (header) CLDEditProfileStickers(header);
        return;
    }
    if ([self.kind isEqualToString:@"musicAdd"]) {
        UIViewController *top = self.window.rootViewController;
        while (top.presentedViewController) top = top.presentedViewController;
        [[UISelectionFeedbackGenerator new] selectionChanged];
        CLDMusicHubOpen(top);   // 2.1.87: a track is put on the profile from the music tab (player → profile button)
        return;
    }
    if ([self.kind isEqualToString:@"music"]) {
        [[UISelectionFeedbackGenerator new] selectionChanged];
        // 2.1.87 (owner's photo 5, the reference): on your own profile the gear at the end opens «Трек в профиле»
        // 2.1.127: only a touch on the gear itself; 23.12: its own box, as in the reference
        BOOL end = [self endHas:[objc_getAssociatedObject(self, @selector(beginTrackingWithTouch:withEvent:)) doubleValue]];
        if (end && !_own) { [self likeTrack]; return; }
        if (end) {
            UIViewController *top = self.window.rootViewController;
            while (top.presentedViewController) top = top.presentedViewController;
            CLDMusicProfileTrackSheet(top, nil);
            return;
        }
        UIView *header = objc_getAssociatedObject(self, @selector(layoutSubviews)) ?: self.superview;
        NSString *nick = [CLDRegistry.shared nameForUID:self.uid] ?: @"";
        // 25.12 (Saved 338460: «интерфейс всей музыки в профиле … оттуда возьми»): the capsule plays and pauses, as in the
        // reference; the player opens with a hold, on your own profile from the gear
        CLDMusicTapProfile(self.uid, nick, header);
        return;
    }
    if ([self.kind isEqualToString:@"since"]) {
        NSDate *d = CLDJoinedDate(self.uid);
        if (!d) return;
        NSDateFormatter *df = [NSDateFormatter new];
        df.dateStyle = NSDateFormatterLongStyle;
        df.timeStyle = NSDateFormatterShortStyle;
        [[UISelectionFeedbackGenerator new] selectionChanged];
        [CLDInfoCard showWithIcon:[UIImage systemImageNamed:@"calendar"] tint:CLDTheme.shared.accentBright title:CLDL(@"Аккаунт в TikTok")
                             body:[NSString stringWithFormat:CLDL(@"Создан %@."), [df stringFromDate:d]]
                          details:@[CLDL(@"Время зашито в номер аккаунта TikTok, его не поменять.")]];
        return;
    }
    UIViewController *top = self.window.rootViewController;
    while (top.presentedViewController) top = top.presentedViewController;
    if (!top) return;
    NSDateFormatter *f = [NSDateFormatter new];
    f.locale = [NSLocale localeWithLocaleIdentifier:@"ru_RU"];
    f.dateFormat = @"d MMMM yyyy";
    NSMutableArray *lines = [NSMutableArray array];
    NSString *title;
    if ([self.kind isEqualToString:@"rec"] || [self.kind isEqualToString:@"bad"]) {
        NSDictionary *rec = CLDSocialRec(self.uid);
        BOOL isBad = [self.kind isEqualToString:@"bad"];
        title = isBad ? CLDL(@"Не рекомендуемый") : CLDL(@"Рекомендовано ✅");
        [lines addObject:isBad ? CLDL(@"Администрация SkyTok отметила этот аккаунт как плохой.") : CLDL(@"Администрация SkyTok отметила этот аккаунт как хороший.")];
        double at = [rec[@"at"] respondsToSelector:@selector(doubleValue)] ? [rec[@"at"] doubleValue] : 0;
        if (at > 1e9) [lines addObject:[CLDL(@"Когда: ") stringByAppendingString:[f stringFromDate:[NSDate dateWithTimeIntervalSince1970:at]]]];
        NSString *reason = CLDRecReason(rec);
        if (reason.length) [lines addObject:[NSString stringWithFormat:CLDL(@"За что: %@"), reason]];
        NSString *by = [rec[@"byName"] isKindOfClass:NSString.class] ? rec[@"byName"] : nil;
        if (by.length) [lines addObject:[CLDL(@"Кто выдал: @") stringByAppendingString:by]];
    } else {
        NSDictionary *fi = [CLDRegistry.shared frameInfoForUID:self.uid];
        // 2.1.54 (owner: «когда меняешь рамку и нажимаешь в профиле на название, там описание от прошлой рамки»): the words
        // were always the glow's. Now they are the frame worn right now.
        NSString *fid = [CLDRegistry.shared frameIDForUID:self.uid];
        title = [NSString stringWithFormat:CLDL(@"Рамка «%@»"), CLDFrameName(fid)];
        if ([fid isEqualToString:@"catears"] || [fid isEqualToString:@"catears2"]) {
            [lines addObject:CLDL(@"Кошачьи ушки над аватаркой. Подстраиваются под её форму.")];
            [lines addObject:CLDL(@"Выдаёт владелец SkyTok.")];
        } else if ([fid isEqualToString:@"tilkayo"]) {
            [lines addObject:CLDL(@"Толстый тилькайо прыгает по кругу аватарки.")];
            [lines addObject:CLDL(@"Выдаёт владелец SkyTok.")];
        } else if ([fid isEqualToString:@"lace"]) {
            [lines addObject:CLDL(@"Кружево из-под трусов небесного.")];
            [lines addObject:CLDL(@"Выдаёт владелец SkyTok.")];
        } else if ([fid isEqualToString:@"patpat"]) {
            [lines addObject:CLDL(@"Рука гладит аватарку по макушке.")];
            [lines addObject:CLDL(@"Выдаёт владелец SkyTok.")];
        } else {
            [lines addObject:CLDL(@"Тёплое сияние и золотые лучи вокруг аватарки. Повторяют её форму и вращаются вместе с ней.")];
            [lines addObject:CLDL(@"Идёт вместе с бейджем Саппортера.")];
        }
        double at = [fi[@"at"] respondsToSelector:@selector(doubleValue)] ? [fi[@"at"] doubleValue] : 0;
        if (at > 1e9) [lines addObject:[CLDL(@"Выдана: ") stringByAppendingString:[f stringFromDate:[NSDate dateWithTimeIntervalSince1970:at]]]];
    }
    [[UISelectionFeedbackGenerator new] selectionChanged];
    // 2.1.17 (owner's photo 1: «⛔ Не рекомендуемый — Администрация … отметила этот аккаунт как плохой. Причина: …»): the
    // shared Material 3 card, its colour by meaning (accent · red · gold), the first line its words, the rest details.
    BOOL bad = [self.kind isEqualToString:@"bad"], rec = [self.kind isEqualToString:@"rec"];
    UIColor *tone = bad ? UIColor.systemRedColor : rec ? CLDTheme.shared.accentBright : [UIColor colorWithRed:1 green:0.78 blue:0.3 alpha:1];
    UIImage *icon = rec || bad ? [UIImage systemImageNamed:bad ? @"minus.circle.fill" : @"checkmark.seal.fill"] : (self.icon.image ?: [UIImage systemImageNamed:@"sparkles"]);
    NSString *body = lines.firstObject;
    NSArray *rest = lines.count > 1 ? [lines subarrayWithRange:NSMakeRange(1, lines.count - 1)] : @[];
    [CLDInfoCard showWithIcon:icon tint:tone title:[title stringByReplacingOccurrencesOfString:@" ✅" withString:@""] body:body details:rest];
    (void)top;
}
@end

static const void *kCapsulesKey = &kCapsulesKey;
// 2.1.55 (owner: «в профиле всё так же выходит за капсулу «Рекомендовано» и т. д., а должно обрезаться, как когда листаешь
// иконки приложения»): the rounded card that holds the row clips what it holds, so a chip that does not fit is cut at the
// card's edge (and the row scrolls under it) instead of lying over the page.
static void CLDClipToCapsule(UIView *v) {
    CGFloat sw = v.window ? v.window.bounds.size.width : UIScreen.mainScreen.bounds.size.width;
    int d = 0;
    for (UIView *u = v; u && d < 7; u = u.superview, d++) {
        if (u.layer.cornerRadius >= 12 && u.bounds.size.width < sw - 4 && u.bounds.size.width > sw * 0.6) {
            if (!u.clipsToBounds) u.clipsToBounds = YES;
            return;
        }
    }
}

static UIView *CLDFindLabel(UIView *root, BOOL (^match)(NSString *), int depth) {
    NSMutableArray<UIView *> *level = [NSMutableArray arrayWithObject:root];
    for (int d = 0; d < depth && level.count; d++) {
        NSMutableArray *next = [NSMutableArray array];
        for (UIView *v in level) {
            if (v.hidden || v.alpha < 0.01 || [v isKindOfClass:CLDProfileCapsule.class]) continue;
            NSString *t = [v isKindOfClass:UILabel.class] ? ((UILabel *)v).text : nil;
            if (t.length && match(t)) return v;
            [next addObjectsFromArray:v.subviews];
        }
        level = next;
    }
    return nil;
}

// 2.1.12: the bio's own view, marked by the height hook below with the capsule row it has room for.
static const void *kBioRowKey = &kBioRowKey;
static const void *kBioBtnKey = &kBioBtnKey;   // 2.1.12: room for the «Изменить» · «Поделиться» row at the bio's top
static const void *kBioUIDKey = &kBioUIDKey;   // 2.1.13: whose profile this bio is (TikTok's page context)
UIImage *CLDAvatarFramePreview(NSInteger kind);
static const CGFloat kCapRowH = 40, kBtnRowH = 60;   // 24.12: 8 over the buttons (they touched the avatar's ring), 40, 12 under
// 2.1.19 (owner: «таббар вкладок в профиле съехал, слишком близко к описанию»): room under the bio card, above the tabs.
static const CGFloat kBioGapH = 12;
static const void *kBioGapKey = &kBioGapKey;
// 2.1.99 (owner: «В TikTok с … как у эталона: отдельной строкой, там же и такого же размера»): the reference's own line, last
// in the profile's block — 13 pt, the text's ink at 60 %, 16 pt in from the sides, 6 above and 4 below
static const CGFloat kJoinedH = 40;   // 2.1.107: the line under the card (14 pt of its padding + 6 pt gap)
static const void *kBioJoinedKey = &kBioJoinedKey;   // on the bio view: the room the line has at its foot
// 2.1.110 (owner: «надпись музыка слишком высоко, должна быть ниже… отображаться точно так же, как у эталона», photo 317848):
// with the new look the account's music is its own capsule in the middle, under the line «В TikTok с …»
static const void *kBioMusicKey = &kBioMusicKey;     // on the bio view: the music row's room (below the date line)
// 2.1.121 (owner 10.12, screenshot: «как должна отображаться музыка в профиле»): a 52 pt pill — the cover a 38 pt circle,
// a quiet outline, the play sign and the name
static const CGFloat kMusicCapH = 44, kMusicOver = 10;   // the reference ProfileTrack.show: 10 over the pill, 6 under it
static CGFloat CLDMusicRoom(CGFloat joined) { return (joined > 0 ? 0 : 14) + kMusicOver + kMusicCapH + 6; }   // no date line: the card's own 14 first
// 19.12: the new profile's chips (frame, «Рекомендовано», Telegram, stickers) as the reference's ProfileMd3.chip — the
// tonal accent container and its «on» colour for the words, Label Large (14, medium). Light and dark: one family.
static UIColor *CLDChipTone(BOOL ink) {
    UIColor *a = CLDTheme.shared.accentBright;
    BOOL glass = CLDTheme.shared.design == CLDDesignGlass;
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        CGFloat r = 0, g = 0, b = 0, al = 1;
        [a getRed:&r green:&g blue:&b alpha:&al];
        BOOL dark = tc.userInterfaceStyle == UIUserInterfaceStyleDark;
        if (glass) {   // 23.12: the tone of the menu's coloured glass
            UIColor *fill = [CLDTheme glassPaint:CLDPaintOn light:!dark];
            return ink ? [CLDTheme.shared inkOn:fill] : fill;
        }
        CGFloat base = ink ? (dark ? 0.92 : 0.10) : (dark ? 0.16 : 0.97), k = ink ? (dark ? 0.22 : 0.45) : (dark ? 0.42 : 0.20);
        return [UIColor colorWithRed:base + (r - base) * k green:base + (g - base) * k blue:base + (b - base) * k alpha:1];
    }];
}
static void CLDChipLook(CLDProfileCapsule *c) {
    BOOL chip = ![c.kind isEqualToString:@"music"] && ![c.kind isEqualToString:@"musicAdd"] && ![c.kind isEqualToString:@"since"] &&
                ![c.kind isEqualToString:@"plike"];
    c.m3Chip = chip;
    c.label.font = [CLDTheme.shared bodyFontOfSize:chip ? 14 : 13 weight:chip ? UIFontWeightMedium : UIFontWeightSemibold];
    if (!chip) return;
    c.backgroundColor = CLDChipTone(NO);
    if (!c.label.attributedText.length || c.label.text.length) c.label.textColor = CLDChipTone(YES);
}

@interface CLDJoinedLine : UILabel
@property (nonatomic, copy) NSString *uid;
@end
// 23.12: the mod's own row of chips at the foot of the bio card, for a profile where TikTok has no row of its own (the
// reference makes such a row too). It scrolls sideways: chips that do not fit are neither cut short nor dropped.
@interface CLDChipStrip : UIScrollView
@end
@implementation CLDChipStrip
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.showsHorizontalScrollIndicator = NO;
        self.showsVerticalScrollIndicator = NO;
        self.scrollsToTop = NO;
        self.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    }
    return self;
}
- (BOOL)touchesShouldCancelInContentView:(UIView *)v { return YES; }   // a swipe that starts on a chip scrolls the row
@end
// 2.1.15: a header can hold a bio block TikTok has put aside (an old one, a hidden copy): the one on screen with the
// mod's rows wins, not merely the first one found.
static UIView *CLDFindBioRow(UIView *header) {
    UIView *best = nil;
    int bestScore = -1;
    NSMutableArray<UIView *> *level = [NSMutableArray arrayWithObject:header];
    for (int d = 0; d < 6 && level.count; d++) {
        NSMutableArray *next = [NSMutableArray array];
        for (UIView *v in level) {
            BOOL rows = objc_getAssociatedObject(v, kBioRowKey) || objc_getAssociatedObject(v, kBioBtnKey);
            if (rows || objc_getAssociatedObject(v, kBioUIDKey)) {
                int score = (v.window && !v.hidden && v.alpha > 0.01 && v.bounds.size.height > 0 ? 2 : 0) + (rows ? 1 : 0);
                if (score > bestScore) { best = v; bestScore = score; }
                continue;
            }
            [next addObjectsFromArray:v.subviews];
        }
        level = next;
    }
    return best;
}
// «Изменить» (filled, the accent) and «Поделиться» (tonal), Material 3 buttons side by side. «Изменить» taps TikTok's own
// edit control (the pencil of the left-aligned header); «Поделиться» taps TikTok's own share-profile control, or, when
// this header has none, opens the share sheet with the profile's address.
@interface CLDOwnButton : UIControl
@property (nonatomic, copy) NSString *look;   // the design and the colours it wears
@property (nonatomic, strong) UILabel *label;
@property (nonatomic, strong) UIImageView *icon;
@property (nonatomic) BOOL primary;
@end
@implementation CLDOwnButton
- (instancetype)init {
    if ((self = [super initWithFrame:CGRectZero])) {
        _label = [UILabel new];
        _label.font = [CLDTheme.shared bodyFontOfSize:15 weight:UIFontWeightSemibold];
        _label.adjustsFontSizeToFitWidth = YES;
        _label.minimumScaleFactor = 0.8;
        _icon = [UIImageView new];
        _icon.contentMode = UIViewContentModeScaleAspectFit;
        [self addSubview:_icon];
        [self addSubview:_label];
        self.layer.cornerCurve = kCACornerCurveContinuous;
        [CLDTapFirst arm:self];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize b = self.bounds.size;
    self.layer.cornerRadius = b.height / 2;
    CGFloat lw = MIN(b.width - 56, ceil([_label sizeThatFits:CGSizeMake(400, b.height)].width)), total = 18 + 8 + lw;
    CGFloat x = (b.width - total) / 2;
    _icon.frame = CGRectMake(x, (b.height - 18) / 2, 18, 18);
    _label.frame = CGRectMake(x + 26, 0, lw, b.height);
}
- (void)setHighlighted:(BOOL)h {
    [super setHighlighted:h];
    [UIView animateWithDuration:0.15 animations:^{ self.transform = h ? CGAffineTransformMakeScale(0.96, 0.96) : CGAffineTransformIdentity; }];
}
@end

static UIControl *CLDFindControl(UIView *root, NSArray<NSString *> *words, UIView *notIn) {
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:root];
    for (int n = 0; q.count && n < 1500; n++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        if (v.hidden || [v isKindOfClass:CLDOwnButton.class] || (notIn && [v isDescendantOfView:notIn])) continue;
        if ([v isKindOfClass:UIControl.class] || v.gestureRecognizers.count) {
            NSString *t = [[v.accessibilityLabel ?: @"" stringByAppendingFormat:@" %@", [v isKindOfClass:UIButton.class] ? ([(UIButton *)v currentTitle] ?: @"") : @""] lowercaseString];
            for (NSString *w in words) if (t.length && [t containsString:w]) return (UIControl *)v;
        }
        [q addObjectsFromArray:v.subviews];
    }
    return nil;
}

static void CLDTapView(UIView *v) {
    if ([v isKindOfClass:UIControl.class]) { [(UIControl *)v sendActionsForControlEvents:UIControlEventTouchUpInside]; return; }
    for (UIGestureRecognizer *g in v.gestureRecognizers)
        if ([g isKindOfClass:UITapGestureRecognizer.class] && g.enabled)
            @try { [g setValue:@(UIGestureRecognizerStateRecognized) forKey:@"state"]; } @catch (__unused NSException *e) {}
}

@interface CLDOwnButtonTarget : NSObject
@end
@implementation CLDOwnButtonTarget
+ (void)edit:(CLDOwnButton *)b {
    UIViewController *vc = nil;
    for (UIResponder *r = b; r; r = r.nextResponder) if ([r isKindOfClass:UIViewController.class]) vc = (UIViewController *)r;
    // 2.1.16 (owner: «кнопка «Изменить» в новом профиле не работает»): TikTok's own «edit profile» page is opened directly
    // (TIKTOKProfileEditMainViewController, made with a plain -init, it reads the signed-in account itself); finding TikTok's
    // pencil by its words missed it.
    Class page = NSClassFromString(@"TIKTOKProfileEditMainViewController");
    UINavigationController *nav = nil;
    for (UIResponder *r = b; r && !nav; r = r.nextResponder)
        if ([r isKindOfClass:UIViewController.class]) nav = ((UIViewController *)r).navigationController;
    if (page && nav) {
        @try {
            UIViewController *edit = [page new];
            if (edit) { [nav pushViewController:edit animated:YES]; return; }
        } @catch (__unused NSException *e) {}
    }
    UIView *root = vc.view ?: b.window;
    UIControl *c = CLDFindControl(root, @[@"изменить", @"редакт", @"edit"], nil);
    if (c) CLDTapView(c); else CLDLog(@"profile buttons: TikTok's edit page and control not found");
}
+ (void)share:(CLDOwnButton *)b {
    UIViewController *vc = nil;
    for (UIResponder *r = b; r; r = r.nextResponder) if ([r isKindOfClass:UIViewController.class]) { vc = (UIViewController *)r; break; }
    UIView *root = vc.view ?: b.window;
    UIControl *c = CLDFindControl(root, @[@"поделиться профилем", @"share profile", @"поделиться", @"share"], b.superview);
    if (c) { CLDTapView(c); return; }
    NSString *handle = nil;
    for (UIResponder *r = b; r && !handle; r = r.nextResponder)
        for (NSString *k in @[@"user", @"userModel", @"profileUser"]) {
            id u = [r respondsToSelector:NSSelectorFromString(k)] ? CLDKV(r, k) : nil;
            id h = u ? CLDKV(u, @"uniqueID") ?: CLDKV(u, @"uniqueId") : nil;
            if ([h isKindOfClass:NSString.class] && [h length]) { handle = h; break; }
        }
    if (!handle.length) handle = [CLDRegistry.shared currentUsername];
    if (!handle.length || !vc) { CLDLog(@"profile buttons: nothing to share (no share control, no handle)"); return; }
    NSURL *url = [NSURL URLWithString:[@"https://www.tiktok.com/@" stringByAppendingString:handle]];
    UIActivityViewController *a = [[UIActivityViewController alloc] initWithActivityItems:@[url] applicationActivities:nil];
    a.popoverPresentationController.sourceView = b;
    [vc presentViewController:a animated:YES completion:nil];
}
@end

// 2.1.14 (owner's dump: the bio's third line under the plates, the card over the profile tabs). TikTok stretches the bio's
// content to the whole height of its block, the room the mod asked for included, and sets the text in the middle of it.
// Moving it down by a transform then pushed the text out under the next row. Now TikTok's boxes are moved down by the
// buttons' row and cut back to end where the plates' row (or the block) begins: the text keeps the room TikTok gave it.
// What TikTok set is kept, so its own next layout is taken as it is and nothing moves twice.
static const void *kFitKey = &kFitKey;
static const void *kBioExtraKey = &kBioExtraKey;   // room the text needs on top of what TikTok measured (a scaled font)
static const void *kBioAskKey = &kBioAskKey;
static const void *kBioCutKey = &kBioCutKey;       // 24.12: room under the last line taken off, so the mod's chips stand right under it
// 2.1.15 (owner: «описание слезает вниз»): the extra height used to be added to on every layout pass while TikTok had not
// measured again yet, and climbed to 200 pt; then the text sat in the middle of a huge block. Now it is worked out from
// what the last -viewHeight really gave (and only once TikTok's frames show it), and the text is set at its block's top.
static const void *kBioUsedKey = &kBioUsedKey;           // extra height given by the last -viewHeight
static const void *kBioMeasuredKey = &kBioMeasuredKey;   // the height the last -viewHeight gave, and when
static const void *kBioMeasuredAtKey = &kBioMeasuredAtKey;
static const void *kBioBeforeKey = &kBioBeforeKey;   // how high the block stood when a measure gave it another height
// TikTok has laid the block out as it was last measured.
static BOOL CLDBioTaken(UIView *bio) {
    NSNumber *m = objc_getAssociatedObject(bio, kBioMeasuredKey);
    return !m || fabs(bio.bounds.size.height - m.doubleValue) < 1.5 || !objc_getAssociatedObject(bio, kBioBeforeKey);
}
static const void *kBioMineKey = &kBioMineKey;           // «your own profile», as seen once the block is on a screen
static const void *kBioAsksKey = &kBioAsksKey;
static void CLDFitPart(UIView *v, CGFloat dy, CGFloat limit, CGFloat exact) {
    if (!CGAffineTransformIsIdentity(v.transform)) v.transform = CGAffineTransformIdentity;   // 2.1.12–2.1.13 moved it so
    NSArray<NSValue *> *s = objc_getAssociatedObject(v, kFitKey);
    CGRect cur = v.frame, base = cur;
    if (s.count == 2 && CGRectEqualToRect(cur, s[1].CGRectValue)) base = s[0].CGRectValue;
    CGRect f = CGRectOffset(base, 0, dy);
    if (exact > 0) f.size.height = exact;
    else if (limit > 0 && CGRectGetMaxY(f) > limit + 0.5 && f.origin.y < limit) f.size.height = limit - f.origin.y;
    if (CGRectEqualToRect(f, base)) {
        if (s) {
            if (!CGRectEqualToRect(cur, base)) v.frame = base;
            objc_setAssociatedObject(v, kFitKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        return;
    }
    if (!CGRectEqualToRect(f, cur)) v.frame = f;
    objc_setAssociatedObject(v, kFitKey, @[[NSValue valueWithCGRect:base], [NSValue valueWithCGRect:f]], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
// The frame TikTok gave a part (before our move of it), as CLDFitPart reads it.
static CGRect CLDPartBase(UIView *v) {
    NSArray<NSValue *> *saved = objc_getAssociatedObject(v, kFitKey);
    CGRect cur = v.frame;
    if (saved.count == 2 && CGRectEqualToRect(cur, saved[1].CGRectValue)) return saved[0].CGRectValue;
    return cur;
}
// 23.12: only the words of a written bio. With no bio TikTok shows its own «Добавить описание» button there, and the title
// of that button was taken for a bio that needs more lines: the block grew by room nothing was in.
static UILabel *CLDBioText(UIView *root) {
    Class words = NSClassFromString(@"TTKBioSignatureContainerView");
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithArray:root.subviews];
    for (int n = 0; q.count && n < 200; n++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        if (v.hidden || v.alpha < 0.05 || [v isKindOfClass:UIControl.class]) continue;
        if (words && [v isKindOfClass:UILabel.class]) {
            UIView *u = v.superview;
            while (u && u != root && ![u isKindOfClass:words]) u = u.superview;
            if (!u || u == root) continue;
        }
        if ([v isKindOfClass:UILabel.class]) {
            UILabel *l = (UILabel *)v;
            if (l.numberOfLines != 1 && (l.attributedText.length || l.text.length) && l.bounds.size.width > 40) return l;
            continue;
        }
        [q addObjectsFromArray:v.subviews];
    }
    return nil;
}
id CLDProfileHeaderComponent(UIView *header);   // CLDProfileLook.x
void CLDProfileLookAgain(UIView *header);   // CLDProfileLook.x
// TikTok's own way through: the header lays its blocks out by their new heights (-updateUI), then the page takes the new total
// (-updateHeaderHeight: the header's frame, and from it the tabs and the lists under them). 25.12 (Saved 338629: the tabs over
// the date line and the music): only the first half was done here. The bio grew by the music's row, the header kept its 451 pt.
// A block that comes in with a measure starts clear and without height: the page grows it (-updateHeighAnimation) and ends that
// (-finishInsertAnimation). A measure the mod asked for has no page behind it, so both are done here, or the block stays unseen.
static void CLDFinishInsert(id comp) {
    SEL ins = NSSelectorFromString(@"needInserAnimation"), grow = NSSelectorFromString(@"updateHeighAnimation"), done = NSSelectorFromString(@"finishInsertAnimation");
    if (![comp respondsToSelector:ins] || !((BOOL (*)(id, SEL))objc_msgSend)(comp, ins)) return;
    id root = CLDKV(comp, @"p_parentViewComponent");
    id who = [root respondsToSelector:grow] && [root respondsToSelector:done] ? root : comp;
    if (![who respondsToSelector:grow] || ![who respondsToSelector:done]) return;
    ((void (*)(id, SEL))objc_msgSend)(who, grow);
    ((void (*)(id, SEL))objc_msgSend)(who, done);
    static int told;
    if (told++ < 4) CLDLog(@"profile header: a block came in with the measure, brought to its place (%@)", NSStringFromClass([who class]));
}
static void CLDHeaderMeasure(id comp, UIView *header) {
    SEL need = NSSelectorFromString(@"setNeedUpdateHeight:"), ui = NSSelectorFromString(@"updateUI"), page = NSSelectorFromString(@"updateHeaderHeight");
    CGFloat was = header.bounds.size.height;
    double sum = 0;
    @try {
        if ([comp respondsToSelector:need]) ((void (*)(id, SEL, BOOL))objc_msgSend)(comp, need, YES);
        // 25.12 (owner's photos 338635, 338636: an empty strip in the card, the date line over «TikTok Studio»): -updateUI gives
        // the header the total the last -viewHeight left in it, and that was still the old one, so the header was always one
        // measure behind its own blocks. TikTok's root block asks for the total first, and so does the mod now.
        if ([comp respondsToSelector:@selector(viewHeight)]) sum = ((double (*)(id, SEL))objc_msgSend)(comp, @selector(viewHeight));
        if ([comp respondsToSelector:ui]) ((void (*)(id, SEL))objc_msgSend)(comp, ui);
        CLDFinishInsert(comp);
        for (UIResponder *r = header; r; r = r.nextResponder) {
            if (![r isKindOfClass:UIViewController.class] || ![r respondsToSelector:page]) continue;
            ((void (*)(id, SEL))objc_msgSend)(r, page);
            static int told;
            if (told++ < 6) CLDLog(@"profile header: measured again, %.0f → %.0f pt, now %.0f (%@)", was, sum, header.bounds.size.height, NSStringFromClass(r.class));
            break;
        }
    } @catch (NSException *e) {
        static int told;
        if (told++ < 2) CLDLog(@"profile header: TikTok did not take the new height (%@)", e.reason);
    }
}
static void CLDAskRemeasure(UIView *bio) {
    UIView *header = bio.superview;
    while (header && ![NSStringFromClass(header.class) isEqualToString:@"TTKProfileHeaderView"]) header = header.superview;
    id comp = CLDProfileHeaderComponent(header);
    if (!comp) return;
    CFTimeInterval now = CACurrentMediaTime(), last = [objc_getAssociatedObject(bio, kBioAskKey) doubleValue];
    if (now - last < 0.4) {
        // too soon after the last one: made a moment later, unless a measure has come by itself meanwhile. 25.12: it was only
        // looked at again, and what had been worked out by then no longer asked for itself (the bio kept 42 pt it did not need)
        static const void *kLaterKey = &kLaterKey;
        if (objc_getAssociatedObject(bio, kLaterKey)) return;
        objc_setAssociatedObject(bio, kLaterKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        __weak UIView *lb = bio, *lh = header;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((0.45 - (now - last)) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIView *b = lb;
            if (!b) return;
            objc_setAssociatedObject(b, kLaterKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            if ([objc_getAssociatedObject(b, kBioMeasuredAtKey) doubleValue] > now) [lh setNeedsLayout];
            else CLDAskRemeasure(b);
        });
        return;
    }
    // 23.12 (Saved 336988: no chips on your own profile, others see them): six asks were the limit for the block's whole life.
    // Another account's page is made anew each time, your own tab lives as long as the app: once the six were spent on the
    // music, the date and the font, the chips' row was never given its room. Eight in a row, then a rest of half a minute.
    NSInteger asks = now - last > 30 ? 0 : [objc_getAssociatedObject(bio, kBioAsksKey) integerValue];
    if (asks >= 8) return;   // TikTok does not take it: no endless asking
    objc_setAssociatedObject(bio, kBioAsksKey, @(asks + 1), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(bio, kBioAskKey, @(now), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak id wc = comp;
    __weak UIView *wh = header;
    dispatch_async(dispatch_get_main_queue(), ^{
        id c = wc;
        UIView *h = wh;
        if (c && h) CLDHeaderMeasure(c, h);
    });
}
// 2.1.16 (owner's dump of 23.11 23:34: the bio block still 125 pt, its text pushed under the chips). TikTok's header adds
// up its blocks' -height (TTKProfileHeaderViewComponent -viewHeight reads -height, not what -viewHeight returned — the
// mod's room never reached it, in any version), and lays a block's insides out with constraints. So the room is added
// to the bio component's -height (hook below) and TikTok's own constraint that holds the text's top is moved down by the
// buttons' row (its bottom one up by the plates' row): TikTok then lays everything out itself, nothing is stretched.
static const void *kConsKey = &kConsKey;   // on a constraint: its constant before the mod moved it
static BOOL CLDShiftByConstraint(UIView *bio, UIView *part, CGFloat top, CGFloat foot) {
    BOOL found = NO;
    for (NSLayoutConstraint *c in bio.constraints) {
        if (!c.active) continue;
        id a = c.firstItem, b = c.secondItem;
        NSLayoutAttribute fa = c.firstAttribute, sa = c.secondAttribute;
        NSNumber *orig = objc_getAssociatedObject(c, kConsKey);
        CGFloat base = orig ? orig.doubleValue : c.constant, want;
        if (a == part && b == bio && fa == NSLayoutAttributeTop && sa == NSLayoutAttributeTop) want = base + top;
        else if (a == bio && b == part && fa == NSLayoutAttributeTop && sa == NSLayoutAttributeTop) want = base - top;
        else if (a == part && b == bio && fa == NSLayoutAttributeBottom && sa == NSLayoutAttributeBottom) want = base - foot;
        else if (a == bio && b == part && fa == NSLayoutAttributeBottom && sa == NSLayoutAttributeBottom) want = base + foot;
        else continue;
        if (fa == NSLayoutAttributeTop) found = YES;
        if (!orig) objc_setAssociatedObject(c, kConsKey, @(c.constant), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (fabs(c.constant - want) > 0.25) c.constant = want;
    }
    return found;
}
// 24.12 (Saved 337149: «+ Добавить колледж» a whole row lower than «+ Добавить описание», the link over «TikTok Studio»):
// a part can hang on another part, not on the block itself (the school chip beside the bio chip, the link under them). When
// TikTok's constraints carry the first one down, the second goes with it; it was then moved a second time by its frame.
static BOOL CLDHangsOn(UIView *bio, UIView *part, NSSet<UIView *> *carried) {
    for (NSLayoutConstraint *c in bio.constraints) {
        if (!c.active) continue;
        UIView *other = c.firstItem == part ? c.secondItem : c.secondItem == part ? c.firstItem : nil;
        if (!other || ![carried containsObject:other]) continue;
        NSLayoutAttribute at = c.firstItem == part ? c.firstAttribute : c.secondAttribute;
        if (at == NSLayoutAttributeTop || at == NSLayoutAttributeBottom || at == NSLayoutAttributeCenterY || at == NSLayoutAttributeFirstBaseline
            || at == NSLayoutAttributeLastBaseline) return YES;
    }
    CGFloat y = CGRectGetMinY(part.frame);
    if (part.frame.size.height > 0 && !objc_getAssociatedObject(part, kFitKey))
        for (UIView *o in carried) if (!o.hidden && o.frame.size.height > 0 && fabs(CGRectGetMinY(o.frame) - y) < 2) return YES;   // in one row with it
    return NO;
}
CGFloat CLDProfileSideExtra(void);   // CLDProfileLook.x (0: TikTok's own look)
// 24.12, the same photo: the school chip's box wore the page's colour (dark corners on the bio card), and in a wide font the
// chip ran past the card and the screen. Its box is clear on the card; a chip ends at the card's text edge, its words smaller.
static void CLDFitBioChips(UIView *bio, NSArray<UIView *> *parts) {
    CGFloat side = CLDProfileSideExtra(), right = bio.bounds.size.width - 16 - side;
    if (side <= 0 || right < 120) return;
    for (UIView *v in parts) {
        if (v.hidden || v.bounds.size.height < 8 || v.bounds.size.height > 60) continue;
        UILabel *word = nil;
        UIView *plate = nil;
        for (UIView *s in v.subviews) {
            if ([s isKindOfClass:UILabel.class] && s.layer.cornerRadius > 4) { word = (UILabel *)s; plate = s; }
            else if ([s isKindOfClass:UIButton.class] && s.layer.cornerRadius > 4) { plate = s; word = ((UIButton *)s).titleLabel; }
        }
        if (!plate) continue;
        if (v.layer.cornerRadius < 1 && v.layer.backgroundColor && CGColorGetAlpha(v.layer.backgroundColor) > 0.9) v.backgroundColor = UIColor.clearColor;
        CGFloat over = CGRectGetMaxX([plate convertRect:plate.bounds toView:bio]) - right;
        if (over < 1 || plate.bounds.size.width - over < 80) continue;
        word.adjustsFontSizeToFitWidth = YES;
        word.minimumScaleFactor = 0.6;
        CGRect f = plate.frame;
        f.size.width -= over;
        plate.frame = f;
    }
}
static const void *kBioCapsKey;
static const void *kBioTightKey = &kBioTightKey;   // 24.12: a row of chips goes under the words, the mod's own or TikTok's
// Where the last thing TikTok shows in the bio ends, a label by its words (the bio's own coordinates).
static CGFloat CLDBioWordsEnd(UIView *bio) {
    CGFloat end = -1;
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithArray:bio.subviews];
    for (int n = 0; q.count && n < 300; n++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        if (v.hidden || v.alpha < 0.05 || v.bounds.size.width < 4 || v.bounds.size.height < 4 || [NSStringFromClass(v.class) hasPrefix:@"CLD"]
            || [v.accessibilityIdentifier isEqualToString:@"cld.musicRow"]) continue;
        CGRect r = CGRectNull;
        if ([v isKindOfClass:UILabel.class]) {
            UILabel *l = (UILabel *)v;
            if (!l.text.length && !l.attributedText.length) continue;
            CGFloat h = MIN(l.bounds.size.height, ceil([l textRectForBounds:l.bounds limitedToNumberOfLines:l.numberOfLines].size.height));
            r = CGRectInset(l.bounds, 0, (l.bounds.size.height - h) / 2);
        } else if (([v isKindOfClass:UIImageView.class] && ((UIImageView *)v).image) || [NSStringFromClass(v.class) hasPrefix:@"TTT"]
                   || (v.layer.backgroundColor && CGColorGetAlpha(v.layer.backgroundColor) > 0.02 && v.layer.cornerRadius > 1)) r = v.bounds;
        if (!CGRectIsNull(r)) end = MAX(end, CGRectGetMaxY([v convertRect:r toView:bio]));
        [q addObjectsFromArray:v.subviews];
    }
    return end;
}
static void CLDFitBio(UIView *bio) {
    if (!bio) return;
    CGFloat top = [objc_getAssociatedObject(bio, kBioBtnKey) doubleValue];
    CGFloat foot = [objc_getAssociatedObject(bio, kBioRowKey) doubleValue];
    BOOL on = top > 0 || foot > 0;
    CGFloat limit = on ? bio.bounds.size.height - foot : 0;
    UILabel *text = on ? CLDBioText(bio) : nil;
    CGFloat need = 0;
    if (text) {   // measured again only when the words, the font or the width change (this runs on every layout pass)
        static const void *kNeedKey = &kNeedKey;
        NSUInteger sig = (text.attributedText.hash ?: text.text.hash) ^ (NSUInteger)(text.font.pointSize * 1000);
        CGFloat w = text.bounds.size.width;
        NSArray *c = objc_getAssociatedObject(text, kNeedKey);
        if (c.count == 3 && [c[0] unsignedIntegerValue] == sig && fabs([c[1] doubleValue] - w) < 0.5) need = [c[2] doubleValue];
        else {
            need = ceil([text sizeThatFits:CGSizeMake(w, CGFLOAT_MAX)].height);
            objc_setAssociatedObject(text, kNeedKey, @[@(sig), @(w), @(need)], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
    // 2.1.28 (owner: «в новом профиле ссылка при нажатии съезжает вниз»): a tap on the link makes TikTok lay the link out
    // again under the bio text — the text we had already moved down — and the link was moved down once more. The parts are
    // gone through top to bottom; one TikTok has already put under the moved part above it is left where it is.
    NSArray<UIView *> *parts = [bio.subviews sortedArrayUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
        CGFloat ya = CGRectGetMinY(CLDPartBase(a)), yb = CGRectGetMinY(CLDPartBase(b));
        return ya < yb ? NSOrderedAscending : ya > yb ? NSOrderedDescending : NSOrderedSame;
    }];
    CGFloat prevMax = -1;
    NSMutableArray<UIView *> *theirs = [NSMutableArray array];
    NSMutableSet<UIView *> *carried = [NSMutableSet set];
    for (UIView *v in parts) {
        if ([v isKindOfClass:CLDOwnButton.class] || [v isKindOfClass:CLDProfileCapsule.class] || [v isKindOfClass:NSClassFromString(@"CLDProfilePlate")]
            || [v isKindOfClass:CLDJoinedLine.class] || [v isKindOfClass:CLDChipStrip.class]) continue;
        [theirs addObject:v];
        if (CLDShiftByConstraint(bio, v, on ? top : 0, on ? foot : 0)) [carried addObject:v];
    }
    for (BOOL more = carried.count > 0; more; ) {
        more = NO;
        for (UIView *v in theirs) if (![carried containsObject:v] && CLDHangsOn(bio, v, carried)) { [carried addObject:v]; more = YES; }
    }
    for (UIView *v in theirs) {
        if ([carried containsObject:v]) {   // TikTok's constraints carry it
            CLDFitPart(v, 0, 0, 0);   // a frame moved by 2.1.14–2.1.15 goes back
            if (!v.hidden) prevMax = MAX(prevMax, CGRectGetMaxY(v.frame));
            continue;
        }
        CGFloat dy = on ? top : 0;
        CGRect base = CLDPartBase(v);
        if (dy > 0 && prevMax > 0 && base.size.height > 0 && CGRectGetMinY(base) >= prevMax - 1) dy = 0;
        CLDFitPart(v, dy, limit, 0);
        if (!v.hidden && v.frame.size.height > 0) prevMax = MAX(prevMax, CGRectGetMaxY(v.frame));
        // its inner boxes were stretched to the old height as well
        NSMutableArray<UIView *> *level = [NSMutableArray arrayWithArray:v.subviews];
        for (int d = 0; d < 3 && level.count; d++) {
            NSMutableArray<UIView *> *next = [NSMutableArray array];
            for (UIView *c in level) {
                CLDFitPart(c, 0, on ? c.superview.bounds.size.height : 0, on && c == text ? need : 0);
                [next addObjectsFromArray:c.subviews];
            }
            level = next;
        }
    }
    CLDFitBioChips(bio, theirs);
    if (!on || !text || need < 8) return;
    // A scaled font needs more room than TikTok measured with its own: the difference is added to the block's height
    // (-viewHeight below) and TikTok is asked to measure the header again. Worked out only once the block has the height
    // TikTok was last given (its frames show that measure), from what that measure held.
    NSNumber *measured = objc_getAssociatedObject(bio, kBioMeasuredKey);
    if (!measured) return;
    // settled: the block has the height TikTok was given, or (TikTok adds something of its own) the same height for half
    // a second since that measure
    static const void *kSeenKey = &kSeenKey;
    CGFloat H = bio.bounds.size.height, seen = [objc_getAssociatedObject(bio, kSeenKey) doubleValue];
    objc_setAssociatedObject(bio, kSeenKey, @(H), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    // 25.12: a block still as high as it was before the last measure has not been given it. Its foot was already the new one,
    // so the text seemed to have 60 pt less than it had.
    NSNumber *before = objc_getAssociatedObject(bio, kBioBeforeKey);
    if (before && fabs(before.doubleValue - H) > 0.5) { objc_setAssociatedObject(bio, kBioBeforeKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); before = nil; }
    BOOL settled = fabs(H - measured.doubleValue) < 1.5
                || (!before && CACurrentMediaTime() - [objc_getAssociatedObject(bio, kBioMeasuredAtKey) doubleValue] > 0.5 && fabs(seen - H) < 0.5);
    if (!settled) return;
    CGFloat room = limit - CGRectGetMinY([text convertRect:text.bounds toView:bio]);
    CGFloat used = [objc_getAssociatedObject(bio, kBioUsedKey) doubleValue], extra = [objc_getAssociatedObject(bio, kBioExtraKey) doubleValue];
    CGFloat cut = [objc_getAssociatedObject(bio, kBioCutKey) doubleValue];   // what was taken off counts as there
    CGFloat want = MAX(0, MIN(120, ceil(need - (room + cut - used))));
    if (fabs(want - extra) <= 3) {
        // 24.12 (Saved 337739: «слишком большой отступ», 27 pt from the link to the chips against the reference's 6): the chips
        // stand at the block's foot, and TikTok keeps a margin of its own under the last line. That margin comes off the
        // block's height; it is measured from the same settled block, so it is worked out once for a bio.
        // Saved 338011 (the second line under the «Telegram» chip): the cut made for a shorter bio stayed for a longer one. The
        // words' end was read from the box that cut had already shortened, so nothing looked wrong; it is where they need to end.
        CGFloat end = MAX(CLDBioWordsEnd(bio), CGRectGetMinY([text convertRect:text.bounds toView:bio]) + need);
        if (!objc_getAssociatedObject(bio, kBioTightKey) || end < 0 || extra > 0) return;
        CGFloat now = MAX(0, MIN(32, floor(cut + (limit - end) - 3)));
        if (fabs(now - cut) <= 3) return;
        objc_setAssociatedObject(bio, kBioCutKey, now > 0 ? @(now) : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CLDLog(@"profile bio: %.0f pt of nothing over the chips, %.0f taken off the block (was %.0f)", limit - end, now, cut);
        CLDAskRemeasure(bio);
        return;
    }
    objc_setAssociatedObject(bio, kBioExtraKey, @(want), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (want > 0) objc_setAssociatedObject(bio, kBioCutKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);   // no room to take off
    CLDLog(@"profile bio: text needs %.0f pt, room %.0f (extra in it %.0f): extra %.0f", need, room, used, want);
    CLDAskRemeasure(bio);
}

static const void *kOwnBtnsKey = &kOwnBtnsKey;
static UIView *CLDFindClassIn(UIView *root, NSString *name, int depth);
static void CLDLayoutOwnButtons(UIView *header, UIView *bio) {
    NSArray<CLDOwnButton *> *btns = objc_getAssociatedObject(header, kOwnBtnsKey);
    CGFloat rowH = bio ? [objc_getAssociatedObject(bio, kBioBtnKey) doubleValue] : 0;
    if (rowH <= 0) {
        for (UIView *b in btns) [b removeFromSuperview];
        CLDFitBio(bio ?: CLDFindClassIn(header, @"TTKProfileBIOSectionView", 6));
        return;
    }
    if (!btns) {
        CLDOwnButton *e = [CLDOwnButton new], *sh = [CLDOwnButton new];
        e.primary = YES;
        e.label.text = CLDL(@"Изменить");
        sh.label.text = CLDL(@"Поделиться");
        e.icon.image = [UIImage systemImageNamed:@"pencil"];
        sh.icon.image = [UIImage systemImageNamed:@"square.and.arrow.up"];
        [e addTarget:CLDOwnButtonTarget.class action:@selector(edit:) forControlEvents:UIControlEventTouchUpInside];
        [sh addTarget:CLDOwnButtonTarget.class action:@selector(share:) forControlEvents:UIControlEventTouchUpInside];
        btns = @[e, sh];
        objc_setAssociatedObject(header, kOwnBtnsKey, btns, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    // TikTok's bio moves down by the row, its boxes cut back to the room it measured (see CLDFitBio).
    CLDFitBio(bio);
    UIColor *acc = CLDTheme.shared.accentBright;
    CGFloat ab = 0; [acc getHue:NULL saturation:NULL brightness:&ab alpha:NULL];
    // 2.1.15 (owner: «кнопки всё так же не отображаются»): the row lies in the header itself, over the top of the bio
    // block. Inside TikTok's block it went when TikTok put the block aside or made a new one, and the block's own tap
    // took its touches.
    UIView *host = [bio isDescendantOfView:header] ? header : bio;
    CGRect bf = [bio convertRect:bio.bounds toView:host];
    CGFloat W = bf.size.width, gap = 8, x0 = 12, w = (W - x0 * 2 - gap) / 2, y = CGRectGetMinY(bf) + 8, h = rowH - 20;
    for (NSUInteger i = 0; i < btns.count; i++) {
        CLDOwnButton *b = btns[i];
        if (b.superview != host) [host addSubview:b];
        b.hidden = bio.hidden || bio.alpha < 0.01;
        b.frame = CGRectMake(CGRectGetMinX(bf) + x0 + i * (w + gap), y, w, h);
        // 23.12 (Saved 336996: the mod's buttons in TikTok are the menu's matte coloured glass in Liquid Glass; with a black
        // accent these two were black on TikTok's black page)
        BOOL glass = CLDTheme.shared.design == CLDDesignGlass, light = CLDHostThemeLight();
        UIColor *paint = glass ? [CLDTheme glassPaint:b.primary ? CLDPaintFloat : CLDPaintCard light:light] : nil;
        NSString *look = [NSString stringWithFormat:@"%d %d %.0f %@", glass, light, h, paint ?: acc];
        if ([b.look isEqualToString:look]) continue;
        b.look = look;
        UIColor *ink;
        if (glass) {
            CLDGlassCoatOf(b, h / 2, paint, 0.80);
            ink = [CLDTheme.shared inkOn:paint];
        } else {
            for (UIView *v in b.subviews.copy) if ([v isKindOfClass:CLDGlassPlate.class]) { [v removeFromSuperview]; b.layer.shadowOpacity = 0; }
            b.backgroundColor = b.primary ? acc : [acc colorWithAlphaComponent:0.22];
            ink = b.primary ? (ab > 0.7 ? [UIColor colorWithWhite:0.08 alpha:1] : UIColor.whiteColor) : UIColor.labelColor;
        }
        b.label.textColor = ink;
        b.icon.tintColor = ink;
    }
    CLDFrontAll(host, btns);
}

static UIView *CLDFindClassIn(UIView *root, NSString *name, int depth) {
    Class c = NSClassFromString(name);
    if (!c) return nil;
    NSMutableArray<UIView *> *level = [NSMutableArray arrayWithObject:root];
    for (int d = 0; d < depth && level.count; d++) {
        NSMutableArray *next = [NSMutableArray array];
        for (UIView *v in level) { if ([v isKindOfClass:c]) return v; [next addObjectsFromArray:v.subviews]; }
        level = next;
    }
    return nil;
}

static NSUInteger CLDCapsuleCount(NSString *uid) {
    if (!uid) return 0;
    return (CLDSocialRec(uid) ? 1 : 0) + ([CLDRegistry.shared frameIDForUID:uid].length ? 1 : 0) + (CLDTelegramFor(uid) ? 1 : 0);
}

// The mod's chips under a bio: the ones above and, on your own profile, your stickers.
static NSUInteger CLDFootChips(NSString *uid) {
    NSUInteger n = CLDCapsuleCount(uid);
    if (uid.length && [uid isEqualToString:[CLDRegistry.shared currentUID] ?: @""]) {
        NSArray *items = CLDCosmeticsFor(uid, nil)[@"items"];
        if ([items isKindOfClass:NSArray.class] && items.count) n++;
    }
    return n;
}
// 23.12 (support chat: «не рекомендовано» and the frame do not show on your own profile, others see them): the chips went
// into TikTok's row («TikTok Studio» …) on your own profile, and no room was made for them anywhere else. An account TikTok
// gives no such chips has no row (its height is 0 then), and on the @handle line they do not fit. Now it is known whether
// there is a row: by the number of TikTok's chips, which is what TikTok gives the row its height by. -1: not known.
static NSInteger CLDRowItems(id headerComp) {
    id adv = CLDKV(headerComp, @"advancedComponent");
    NSArray *kids = adv ? CLDKV(adv, @"childComponents") : nil;
    return [kids isKindOfClass:NSArray.class] ? (NSInteger)kids.count : -1;
}
// TikTok's row is on the screen and wide enough (centred, it is only as wide as TikTok's own chips, and cuts ours).
static BOOL CLDRowShows(UIScrollView *row, UIView *header) {
    if (![row isKindOfClass:UIScrollView.class] || row.bounds.size.height < 24 || row.bounds.size.width < header.bounds.size.width * 0.6) return NO;
    for (UIView *u = row; u && u != header; u = u.superview) if (u.hidden || u.alpha < 0.05) return NO;
    return [row isDescendantOfView:header];
}
// The room at the start of TikTok's row for the mod's chips: a left inset of the list. TikTok may set the list up again, so
// what the list really has is looked at, not only what was given.
static const void *kRowRoomKey = &kRowRoomKey, *kRowLeftKey = &kRowLeftKey;
static void CLDRowRoom(UIScrollView *row, CGFloat room) {
    if (![row isKindOfClass:UIScrollView.class]) return;
    UIEdgeInsets in = row.contentInset;
    CGFloat had = [objc_getAssociatedObject(row, kRowRoomKey) doubleValue];
    if (had > 0 && fabs(in.left - [objc_getAssociatedObject(row, kRowLeftKey) doubleValue]) > 0.5) had = 0;
    BOOL idle = !row.isTracking && !row.isDragging && !row.isDecelerating;
    if (fabs(room - had) <= 0.5) {   // 23.12: TikTok put the list back to its 0, where the mod's chips are out of sight
        if (room > 0 && idle && row.contentOffset.x == 0) row.contentOffset = CGPointMake(-in.left, row.contentOffset.y);
        return;
    }
    BOOL start = row.contentOffset.x <= 0;
    in.left += room - had;
    row.contentInset = in;
    if (start) row.contentOffset = CGPointMake(-in.left, row.contentOffset.y);
    objc_setAssociatedObject(row, kRowRoomKey, room > 0 ? @(room) : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(row, kRowLeftKey, room > 0 ? @(in.left) : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
// 25.12 (Saved 338649: an empty strip in the bio card; 338650: one under the music): TikTok's row is a list one line high, and
// on iOS 27 it can stand 13 to 50 pt down inside its own frame, as if it had the screen's safe area over it. All of it, TikTok's
// chip and the mod's, was then under the frame's edge: the room was there, nothing in it. The list takes no insets of the screen
// and has no way to go but sideways. YES: it had to be put back.
static const void *kRowStraightKey = &kRowStraightKey;   // on TikTok's row: the mod keeps it straight
static BOOL CLDRowStraight(UIScrollView *row) {
    if (![row isKindOfClass:UIScrollView.class]) return NO;
    CGFloat y = row.contentOffset.y;
    if (fabs(y) > 0.5) {
        static int told;
        if (told++ < 6) CLDLog(@"profile row: stood %.1f pt off in its own frame (%.0fx%.1f, content %.0fx%.1f, inset top %.1f, adjusted %.1f, safe area %.1f, mode %ld): put straight",
                               -y, row.bounds.size.width, row.bounds.size.height, row.contentSize.width, row.contentSize.height, row.contentInset.top,
                               row.adjustedContentInset.top, row.safeAreaInsets.top, (long)row.contentInsetAdjustmentBehavior);
    }
    if (!objc_getAssociatedObject(row, kRowStraightKey)) objc_setAssociatedObject(row, kRowStraightKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (row.contentInsetAdjustmentBehavior != UIScrollViewContentInsetAdjustmentNever) row.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    if (fabs(row.contentOffset.y) > 0.5) row.contentOffset = CGPointMake(row.contentOffset.x, 0);
    return fabs(y) > 0.5;
}
static const void *kBioDeadKey = &kBioDeadKey;     // 23.12: TikTok's row was tried, the chips are not seen in it (its number of chips then)
static const void *kRowGoneKey = &kRowGoneKey;     // 25.12: on TikTok's component of the row: nothing of it is seen, it takes no room (its number of chips then)
static const void *kBioCapsKey = &kBioCapsKey;     // the last -viewHeight gave the chips a row at the bio's foot
static const void *kBioNoRowKey = &kBioNoRowKey;   // what the screen showed: no row of TikTok's to put them in

// 2.1.15: whose profile a view is on, from the screen it lies in — the Profile tab is TTKProfileHomeViewController.
// Only a «yes»: your own profile opened from elsewhere may be shown by the other screen.
static BOOL CLDOnOwnProfileScreen(UIView *v) {
    for (UIResponder *r = v; r; r = r.nextResponder)
        if ([r isKindOfClass:UIViewController.class] && CLDClassHas(r.class, @"ProfileHome")) return YES;
    return NO;
}
// 2.1.23 (owner: «если нету нового вида профиля, сделай рек и рамку как на фото 5»): without the new profile look the
// recommendation and the frame are plates across the profile, under its bio: a soft tinted card with a thin edge of the
// same tone, a title and the words under it (green «Рекомендуемый» with the reason, red «Не рекомендуемый», the frame
// with its own picture). TikTok's bio block is measured with room for them (TTKProfileBIOComponent below). When the
// profile has no bio block to make room in, the recommendation stays a badge (CLDBadgeHook asks CLDPlatedUIDs).
static const void *kBioPlatesKey = &kBioPlatesKey;   // on the bio view: the height of the plates at its foot
NSMutableSet<NSString *> *CLDPlatedUIDs(void) {
    static NSMutableSet<NSString *> *set;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ set = [NSMutableSet set]; });
    return set;
}
static UIFont *CLDPlateTitleFont(void) { return [CLDTheme.shared bodyFontOfSize:15 weight:UIFontWeightMedium]; }
static UIFont *CLDPlateBodyFont(void) { return [CLDTheme.shared bodyFontOfSize:13 weight:UIFontWeightRegular]; }
static const CGFloat kPlatePadX = 14, kPlatePadY = 11, kPlatePic = 40, kPlateGap = 8, kPlateTop = 10, kPlateBottom = 6;
static NSArray<NSString *> *CLDPlateKinds(NSString *uid) {
    if (!uid.length) return @[];
    NSMutableArray *k = [NSMutableArray array];
    NSDictionary *rec = CLDSocialRec(uid);
    if (rec) [k addObject:CLDSocialRecIsBad(rec) ? @"bad" : @"rec"];
    if ([CLDRegistry.shared frameIDForUID:uid].length) [k addObject:@"frame"];
    return k;
}
static NSString *CLDFrameName(NSString *fid) {
    if ([fid isEqualToString:@"catears"]) return CLDL(@"Кошачьи ушки");
    if ([fid isEqualToString:@"catears2"]) return CLDL(@"Кошачьи ушки · тёмные");
    if ([fid isEqualToString:@"tilkayo"]) return CLDL(@"Тилькайо-коната");
    if ([fid isEqualToString:@"lace"]) return CLDL(@"Кружево");
    if ([fid isEqualToString:@"patpat"]) return @"Pat-Pat";
    return [fid isEqualToString:@"rays"] || !fid.length ? CLDL(@"Ангельское свечение") : fid;
}
UIImage *CLDFramePictureFor(NSString *fid);   // CLDAvatarHook.x (2.1.48)
static UIImage *CLDFramePic(NSString *fid) { return CLDFramePictureFor(fid) ?: CLDAvatarFramePreview(200); }
static NSString *CLDPlateTitle(NSString *kind, NSString *uid) {
    if ([kind isEqualToString:@"frame"]) return CLDFrameName([CLDRegistry.shared frameIDForUID:uid]);
    return [kind isEqualToString:@"bad"] ? CLDL(@"Не рекомендуемый") : CLDL(@"Рекомендуемый");
}
static NSString *CLDPlateBody(NSString *kind, NSString *uid) {
    if ([kind isEqualToString:@"frame"])   // 2.1.125: what the frame is for
        return [[CLDRegistry.shared frameIDForUID:uid] isEqualToString:@"rays"] ? CLDL(@"Идёт вместе с бейджем Саппортера. Её видят все, у кого стоит мод.")
                                                                                : CLDL(@"Выдаёт владелец SkyTok. Её видят все, у кого стоит мод.");
    NSString *reason = CLDRecReason(CLDSocialRec(uid));
    BOOL bad = [kind isEqualToString:@"bad"];
    if (reason.length)
        return [NSString stringWithFormat:bad ? CLDL(@"Администрация SkyTok отметила этот аккаунт как плохой. Причина: «%@».")
                                              : CLDL(@"Администрация SkyTok отметила этот аккаунт как хороший. Причина: «%@»."), reason];
    return bad ? CLDL(@"Администрация SkyTok отметила этот аккаунт как плохой.") : CLDL(@"Администрация SkyTok отметила этот аккаунт как хороший.");
}
static uint32_t CLDPlateTone(NSString *kind) {
    if ([kind isEqualToString:@"bad"]) return 0xE5484D;
    if ([kind isEqualToString:@"frame"]) return 0xC99A2E;
    return 0x2EAD5B;
}
static CGFloat CLDPlateTextX(NSString *kind) { return [kind isEqualToString:@"frame"] ? kPlatePadX + kPlatePic + 12 : kPlatePadX; }
static CGFloat CLDPlateBodyH(NSString *body, CGFloat w) {
    UIFont *f = CLDPlateBodyFont();
    CGFloat h = ceil([body boundingRectWithSize:CGSizeMake(MAX(20, w), CGFLOAT_MAX) options:NSStringDrawingUsesLineFragmentOrigin
                                     attributes:@{NSFontAttributeName: f} context:nil].size.height);
    return MIN(h, ceil(f.lineHeight * 4));   // four lines at most
}
static CGFloat CLDPlateHeight(NSString *kind, NSString *uid, CGFloat W) {
    CGFloat tw = W - CLDPlateTextX(kind) - kPlatePadX;
    CGFloat h = kPlatePadY + ceil(CLDPlateTitleFont().lineHeight) + 3 + CLDPlateBodyH(CLDPlateBody(kind, uid), tw) + kPlatePadY;
    if ([kind isEqualToString:@"frame"]) h = MAX(h, kPlatePadY * 2 + kPlatePic);
    return h;
}
static CGFloat CLDPlatesHeight(NSArray<NSString *> *kinds, NSString *uid, CGFloat W) {
    if (!kinds.count || W < 120) return 0;
    CGFloat h = kPlateTop + kPlateBottom + kPlateGap * (kinds.count - 1);
    for (NSString *k in kinds) h += CLDPlateHeight(k, uid, W);
    return h;
}
static UIColor *CLDHexColor(uint32_t c, CGFloat a) {
    return [UIColor colorWithRed:((c >> 16) & 0xFF) / 255.0 green:((c >> 8) & 0xFF) / 255.0 blue:(c & 0xFF) / 255.0 alpha:a];
}

@interface CLDProfilePlate : UIView
@property (nonatomic, copy) NSString *kind, *uid;
@property (nonatomic, strong) UIImageView *pic;
@property (nonatomic, strong) UILabel *title, *body;
@end
@implementation CLDProfilePlate
- (instancetype)init {
    if ((self = [super initWithFrame:CGRectZero])) {
        self.layer.cornerRadius = 16;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.layer.borderWidth = 1;
        _pic = [UIImageView new];
        _pic.contentMode = UIViewContentModeScaleAspectFit;
        _title = [UILabel new];
        _title.font = CLDPlateTitleFont();
        _title.textColor = UIColor.labelColor;
        _body = [UILabel new];
        _body.font = CLDPlateBodyFont();
        _body.numberOfLines = 4;
        _body.lineBreakMode = NSLineBreakByTruncatingTail;
        for (UIView *v in @[_pic, _title, _body]) [self addSubview:v];
    }
    return self;
}
- (void)fillKind:(NSString *)kind uid:(NSString *)uid {
    self.kind = kind; self.uid = uid;
    uint32_t tone = CLDPlateTone(kind);
    BOOL frame = [kind isEqualToString:@"frame"];
    self.backgroundColor = CLDHexColor(tone, frame ? 0x1F / 255.0 : 0.16);
    self.layer.borderColor = CLDHexColor(tone, frame ? 0x55 / 255.0 : 0.38).CGColor;
    self.layer.cornerRadius = frame ? 14 : 16;
    _pic.image = frame ? CLDFramePic([CLDRegistry.shared frameIDForUID:uid]) : nil;
    _pic.hidden = !frame || !_pic.image;
    NSString *t = CLDPlateTitle(kind, uid);
    _title.text = frame ? t : [([kind isEqualToString:@"bad"] ? @"⛔ " : @"✅ ") stringByAppendingString:t];
    _body.text = CLDPlateBody(kind, uid);
    _body.textColor = [UIColor.labelColor colorWithAlphaComponent:0.8];
    [self setNeedsLayout];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = self.bounds.size.width, x = _pic.hidden && ![_kind isEqualToString:@"frame"] ? kPlatePadX : CLDPlateTextX(_kind), tw = W - x - kPlatePadX;
    CGFloat th = ceil(_title.font.lineHeight), bh = CLDPlateBodyH(_body.text ?: @"", tw);
    CGFloat block = th + 3 + bh, y = MAX(kPlatePadY, (self.bounds.size.height - block) / 2);
    _pic.frame = CGRectMake(kPlatePadX, (self.bounds.size.height - kPlatePic) / 2, kPlatePic, kPlatePic);
    _title.frame = CGRectMake(x, y, tw, th);
    _body.frame = CGRectMake(x, y + th + 3, tw, bh);
}
@end

static const void *kPlatesViewsKey = &kPlatesViewsKey;
// Lays the plates into the room at the bio's foot (the old profile look). YES when it did.
static BOOL CLDLayoutPlates(UIView *bioRow, NSString *uid) {
    CGFloat room = [objc_getAssociatedObject(bioRow, kBioPlatesKey) doubleValue];
    NSMutableArray<CLDProfilePlate *> *views = objc_getAssociatedObject(bioRow, kPlatesViewsKey);
    NSArray<NSString *> *kinds = room > 1 ? CLDPlateKinds(uid) : @[];
    if (!views && kinds.count) { views = [NSMutableArray array]; objc_setAssociatedObject(bioRow, kPlatesViewsKey, views, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    while (views.count > kinds.count) { [views.lastObject removeFromSuperview]; [views removeLastObject]; }
    if (!kinds.count) return NO;
    while (views.count < kinds.count) [views addObject:[CLDProfilePlate new]];
    CGFloat W = bioRow.bounds.size.width - 32, y = bioRow.bounds.size.height - room + kPlateTop;
    for (NSUInteger i = 0; i < kinds.count; i++) {
        CLDProfilePlate *p = views[i];
        if (![p.kind isEqualToString:kinds[i]] || ![p.uid isEqualToString:uid] || !p.title.text.length) [p fillKind:kinds[i] uid:uid];
        CGFloat h = CLDPlateHeight(kinds[i], uid, W);
        if (p.superview != bioRow) [bioRow addSubview:p];
        p.frame = CGRectMake(16, y, W, h);
        y += h + kPlateGap;
    }
    CLDFrontAll(bioRow, views);
    return YES;
}

// 2.1.69 (owner: «ты почему-то не добавил дату захода в TikTok первого в профиль»): TikTok's account numbers start with the
// second the account was made (the top 32 bits are Unix time), so every profile shows since when it is on TikTok.
static NSDate *CLDJoinedDate(NSString *uid) {
    if (uid.length < 12) return nil;
    unsigned long long n = strtoull(uid.UTF8String, NULL, 10);
    double secs = (double)(n >> 32);
    if (secs < 1388534400 || secs > NSDate.date.timeIntervalSince1970 + 86400) return nil;   // 2014 … now
    return [NSDate dateWithTimeIntervalSince1970:secs];
}

static UIImage *CLDEmojiPic(NSString *emoji) {
    static NSCache<NSString *, UIImage *> *cache;
    if (!cache) cache = CLDCacheOf(16);
    UIImage *hit = [cache objectForKey:emoji];
    if (hit) return hit;
    NSAttributedString *t = [[NSAttributedString alloc] initWithString:emoji attributes:@{ NSFontAttributeName: [UIFont systemFontOfSize:40] }];
    CGSize sz = [t size];
    UIImage *img = [[[UIGraphicsImageRenderer alloc] initWithSize:sz] imageWithActions:^(__unused UIGraphicsImageRendererContext *c) { [t drawAtPoint:CGPointZero]; }];
    img = [img imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
    [cache setObject:img forKey:emoji];
    return img;
}

// 2.1.80 (owner: «надпись, когда человек зашёл в TikTok, должна подстраиваться под язык TikTok»): the words and the date in
// the language TikTok itself is in (its own setting, which iOS keeps as the app's first language)
static NSString *CLDJoinedText(NSDate *d) {
    if (!d) return @"";
    NSString *lang = [NSBundle.mainBundle preferredLocalizations].firstObject ?: @"en";
    id al = [NSUserDefaults.standardUserDefaults objectForKey:@"AppleLanguages"];
    if ([al isKindOfClass:NSArray.class] && [[al firstObject] isKindOfClass:NSString.class]) lang = [al firstObject];
    // 2.1.103 (owner's list 07.12: «язык надписи — язык TikTok»): the language chosen in TikTok's own settings comes first
    @try {
        Class c = NSClassFromString(@"AWELanguageManager");
        SEL sh = NSSelectorFromString(@"sharedInstance"), cur = NSSelectorFromString(@"currentLanguage");
        id m = NSThread.isMainThread && [c respondsToSelector:sh] ? ((id (*)(id, SEL))objc_msgSend)(c, sh) : nil;
        id v = [m respondsToSelector:cur] ? ((id (*)(id, SEL))objc_msgSend)(m, cur) : nil;
        if ([v isKindOfClass:NSString.class] && [(NSString *)v length]) lang = [(NSString *)v stringByReplacingOccurrencesOfString:@"_" withString:@"-"];
    } @catch (__unused NSException *e) {}
    NSString *code = [[lang componentsSeparatedByString:@"-"].firstObject lowercaseString] ?: @"en";
    NSDictionary *words = @{ @"ru": @"В TikTok с %@", @"uk": @"У TikTok з %@", @"be": @"У TikTok з %@", @"kk": @"TikTok-та %@ бастап",
                             @"en": @"On TikTok since %@", @"de": @"Seit %@ auf TikTok", @"es": @"En TikTok desde %@", @"pt": @"No TikTok desde %@",
                             @"fr": @"Sur TikTok depuis le %@", @"it": @"Su TikTok dal %@", @"tr": @"%@ tarihinden beri TikTok'ta",
                             @"pl": @"Na TikToku od %@", @"uz": @"TikTok'da %@ dan beri", @"ky": @"TikTok'то %@ бери", @"az": @"%@ tarixindən TikTok-da" };
    NSDateFormatter *f = [NSDateFormatter new];
    f.locale = [NSLocale localeWithLocaleIdentifier:lang];
    [f setLocalizedDateFormatFromTemplate:@"dMMMMyyyy"];
    return [NSString stringWithFormat:words[code] ?: words[@"en"], [f stringFromDate:d]];
}

// 2.1.73 (owner: «сделай в профилях в TikTok лайки/дизлайки: все пользователи мода могут ставить их и смотреть количество»):
// one capsule with both counts (GET /plike/<uid>.json); a tap gives the choice, a vote needs the account confirmed.
NSString *CLDVerifyToken(NSString *uid);
void CLDVerifyPresent(UIViewController *from, void (^done)(BOOL verified));
static NSMutableDictionary<NSString *, NSDictionary *> *gPLike;
static NSMutableDictionary<NSString *, NSNumber *> *gPLikeAt;
static NSMapTable<NSString *, UIView *> *gPLikeHeaders;
static NSString * const kPLikeBase = @"https://skytok.site";
static void CLDPLikeTake(NSString *uid, NSDictionary *j) {
    if (![j isKindOfClass:NSDictionary.class] || ![j[@"likes"] respondsToSelector:@selector(integerValue)]) return;
    gPLike[uid] = j;
    UIView *h = [gPLikeHeaders objectForKey:uid];
    [h setNeedsLayout];
}
static NSDictionary *CLDPLikeFor(NSString *uid, UIView *header) {
    if (!uid.length) return nil;
    if (!gPLike) { gPLike = [NSMutableDictionary dictionary]; gPLikeAt = [NSMutableDictionary dictionary];
                   gPLikeHeaders = [NSMapTable strongToWeakObjectsMapTable]; }
    if (header) [gPLikeHeaders setObject:header forKey:uid];
    double now = CFAbsoluteTimeGetCurrent();
    if (now - gPLikeAt[uid].doubleValue > 60) {
        gPLikeAt[uid] = @(now);
        NSString *me = CLDRegistry.shared.currentUID, *proof = me.length ? CLDVerifyToken(me) : nil;
        NSString *u = [NSString stringWithFormat:@"%@/plike/%@.json%@", kPLikeBase, uid, proof.length ? [@"?me=" stringByAppendingString:me] : @""];
        NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:u] cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:15];
        if (proof.length) [r setValue:proof forHTTPHeaderField:@"x-skytok-verify"];
        [[NSURLSession.sharedSession dataTaskWithRequest:r completionHandler:^(NSData *d, NSURLResponse *resp, __unused NSError *e) {
            NSInteger code = [resp isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
            id j = d && code == 200 ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
            dispatch_async(dispatch_get_main_queue(), ^{ CLDPLikeTake(uid, j); });
        }] resume];
    }
    return gPLike[uid];
}
static void CLDPLikeVote(NSString *uid, id vote, UIViewController *from) {
    NSString *me = CLDRegistry.shared.currentUID, *proof = me.length ? CLDVerifyToken(me) : nil;
    if (!proof.length) { CLDVerifyPresent(from, ^(BOOL ok) { if (ok) CLDPLikeVote(uid, vote, from); }); return; }
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:[NSString stringWithFormat:@"%@/plike/%@", kPLikeBase, uid]]];
    r.HTTPMethod = @"POST";
    r.timeoutInterval = 15;
    [r setValue:@"application/json" forHTTPHeaderField:@"content-type"];
    [r setValue:proof forHTTPHeaderField:@"x-skytok-verify"];
    r.HTTPBody = [NSJSONSerialization dataWithJSONObject:@{ @"uid": me, @"vote": vote ?: NSNull.null } options:0 error:nil];
    [[NSURLSession.sharedSession dataTaskWithRequest:r completionHandler:^(NSData *d, NSURLResponse *resp, __unused NSError *e) {
        NSInteger code = [resp isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        id j = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (code == 200) { [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess]; CLDPLikeTake(uid, j); return; }
            [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeError];
            CLDLog(@"plike: vote %ld", (long)code);
        });
    }] resume];
}
static NSAttributedString *CLDPLikeText(NSDictionary *pl, UIFont *font, UIColor *ink) {
    NSMutableAttributedString *t = [NSMutableAttributedString new];
    NSString *mine = [pl[@"mine"] isKindOfClass:NSString.class] ? pl[@"mine"] : @"";
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:font.pointSize * 0.9 weight:UIImageSymbolWeightSemibold];
    NSArray *parts = @[@[[mine isEqualToString:@"like"] ? @"hand.thumbsup.fill" : @"hand.thumbsup", pl[@"likes"] ?: @0],
                       @[[mine isEqualToString:@"dislike"] ? @"hand.thumbsdown.fill" : @"hand.thumbsdown", pl[@"dislikes"] ?: @0]];
    for (NSUInteger i = 0; i < parts.count; i++) {
        NSTextAttachment *a = [NSTextAttachment new];
        a.image = [[UIImage systemImageNamed:parts[i][0] withConfiguration:cfg] imageWithTintColor:ink renderingMode:UIImageRenderingModeAlwaysOriginal];
        a.bounds = CGRectMake(0, -2, a.image.size.width, a.image.size.height);
        if (i) [t appendAttributedString:[[NSAttributedString alloc] initWithString:@"   " attributes:@{NSFontAttributeName: font}]];
        [t appendAttributedString:[NSAttributedString attributedStringWithAttachment:a]];
        [t appendAttributedString:[[NSAttributedString alloc] initWithString:[NSString stringWithFormat:@" %@", parts[i][1]]
                                                                  attributes:@{NSFontAttributeName: font, NSForegroundColorAttributeName: ink}]];
    }
    return t;
}

static BOOL CLDJoinedShown(NSString *uid) {
    return uid.length && [CLDSettings.shared boolForKey:@"feature.m3Profile"] && CLDJoinedDate(uid) && ![CLDSettings.shared boolForKey:@"profile.noJoined"];
}

@implementation CLDJoinedLine
- (instancetype)init {
    if ((self = [super initWithFrame:CGRectZero])) {
        self.userInteractionEnabled = NO;   // 2.1.103 (owner's list 07.12: «не нажимается»)
        self.numberOfLines = 1;
        self.lineBreakMode = NSLineBreakByTruncatingTail;
    }
    return self;
}
@end

// 2.1.121 (owner 10.12, photo: «хуйня с „когда в тик токе был“»; the screenshot: the chips in the card, then the date, then
// the music): the room for the date line and the music is at the bio block's foot, but on your own profile TikTok's chip
// row («TikTok Studio», the mod's chips) is a block of its own UNDER the bio block — so the date sat in the card above the
// chips, with the music's empty room between them. That row is now raised by the room (CLDProfileLook.x moves it, told
// through the key below), and the date line and the music pill go under it, on the header itself (so the pill takes taps).
const void *CLDFootUpKey(void) { return sel_registerName("cld_footUp"); }
CGFloat CLDProfileSideExtra(void);   // (22.12): how much further in the bio card keeps its text and chips
static CGFloat CLDPlainY(UIView *v, UIView *root) {   // its place in `root` as the parents laid it out, transforms left out
    CGFloat y = 0;
    for (UIView *u = v; u && u != root; u = u.superview) {
        y += u.center.y - u.bounds.size.height * u.layer.anchorPoint.y;
        if (u.superview) y -= u.superview.bounds.origin.y;
    }
    return y;
}
// 22.12 (owner, Saved 335646, photo: the date line above the bio card and the music pill over its text — «плеер улетел»):
// the date and the pill went at the bio block's foot less the room it was measured with; when TikTok lays the block out
// without that room (it laid out an older measure — the account's music or date came after it), the foot less the room
// lands inside the bio's text. The lowest thing the bio shows, in the header: the card ends 14 pt under it, the date line
// 6 pt under the card, so the foot is never above it.
static CGFloat CLDBioShownBottom(UIView *header, UIView *bioRow) {
    CGFloat bottom = -1;
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithArray:bioRow.subviews];
    for (int n = 0; q.count && n < 300; n++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        if (v.hidden || v.alpha < 0.05 || [v isKindOfClass:CLDOwnButton.class] || [v isKindOfClass:CLDProfileCapsule.class]
            || [v isKindOfClass:CLDJoinedLine.class] || [v.accessibilityIdentifier isEqualToString:@"cld.musicRow"]) continue;
        BOOL leaf = [v isKindOfClass:UILabel.class] || [v isKindOfClass:UICollectionViewCell.class] || [v isKindOfClass:UIControl.class]
                 || [NSStringFromClass(v.class) hasPrefix:@"TTT"];
        if (!leaf) { [q addObjectsFromArray:v.subviews]; continue; }
        if (v.bounds.size.width > 4 && v.bounds.size.height > 4) bottom = MAX(bottom, CGRectGetMaxY([v convertRect:v.bounds toView:header]));
    }
    return bottom;
}
// 23.12: a cell of TikTok's row with nothing in it (no words, no picture).
BOOL CLDCellBlank(UIView *cell) {
    if (![cell isKindOfClass:UICollectionViewCell.class]) return NO;
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:cell];
    for (int n = 0; q.count && n < 60; n++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        if (v.hidden || v.alpha < 0.05) continue;
        if (v.layer.contents) return NO;
        if ([v isKindOfClass:UILabel.class] && (((UILabel *)v).text.length || ((UILabel *)v).attributedText.length)) return NO;
        if ([v isKindOfClass:UIImageView.class] && ((UIImageView *)v).image) return NO;
        if (v.backgroundColor && CGColorGetAlpha(v.backgroundColor.CGColor) > 0.02) return NO;
        for (CALayer *l in v.layer.sublayers) if (![l.delegate isKindOfClass:UIView.class] && !l.hidden && l.opacity > 0.05) return NO;   // drawn by hand
        [q addObjectsFromArray:v.subviews];
    }
    return YES;
}
// Anything to be seen in TikTok's row: a cell with something in it, or the mod's own chips.
static BOOL CLDRowHasSight(UIView *sec) {
    for (UIView *v in sec.subviews) {
        if (v.hidden || v.alpha < 0.05 || v.bounds.size.width < 8 || v.bounds.size.height < 8) continue;
        if ([v isKindOfClass:CLDProfileCapsule.class]) return YES;
        if ([v isKindOfClass:UICollectionViewCell.class] && !CLDCellBlank(v)) return YES;
    }
    return NO;
}
static CGFloat CLDFootTop(UIView *header, UIView *bioRow) {
    CGFloat F = [objc_getAssociatedObject(bioRow, kBioJoinedKey) doubleValue] + [objc_getAssociatedObject(bioRow, kBioMusicKey) doubleValue];
    CGFloat gap = [objc_getAssociatedObject(bioRow, kBioGapKey) doubleValue];
    UIView *sec = CLDFindClassIn(header, @"TTKProfileAdvancedSectionView", 8), *box = nil;
    if (F > 0 && sec && !sec.hidden && sec.bounds.size.height >= 20 && ![sec isDescendantOfView:bioRow] && CLDRowHasSight(sec)) {
        box = sec;
        while (box.superview && box.superview != header && ![bioRow isDescendantOfView:box.superview]) box = box.superview;
        if ([bioRow isDescendantOfView:box] || CLDPlainY(box, header) < CLDPlainY(bioRow, header) + bioRow.bounds.size.height - 2) box = nil;
    }
    BOOL moved = sec && fabs([objc_getAssociatedObject(sec, CLDFootUpKey()) doubleValue] - (box ? F : 0)) > 0.5;
    for (UIView *u = sec; u && u != header && ![bioRow isDescendantOfView:u]; u = u.superview)
        objc_setAssociatedObject(u, CLDFootUpKey(), box ? @(F) : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (moved) CLDProfileLookAgain(header);   // 25.12: the row goes to its place in this same pass, with the date and the music
    if (!box) {
        CGFloat y = [bioRow convertPoint:CGPointMake(0, bioRow.bounds.size.height - gap - F) toView:header].y;
        CGFloat shown = F > 0 ? CLDBioShownBottom(header, bioRow) : -1;
        if (shown > y + 2) {   // the block has no room for the rows yet: under the text, and TikTok measures again
            static int told;
            if (told++ < 4) CLDLog(@"profile rows: foot %.0f inside the bio (its text ends at %.0f) — under it, measuring again", y, shown);
            CLDAskRemeasure(bioRow);
            y = shown;
        }
        return y;
    }
    // the chips' foot as TikTok laid them out, then where they are shown: the card's lift (the bio block's) and the room
    CGFloat bottom = 0;
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithArray:sec.subviews];
    for (int n = 0; q.count && n < 200; n++) {
        UIView *v = q.firstObject; [q removeObjectAtIndex:0];
        if (v.hidden || v.alpha < 0.05 || CLDCellBlank(v)) continue;
        if ([v isKindOfClass:UICollectionViewCell.class] || [v isKindOfClass:UIControl.class] || [v isKindOfClass:UILabel.class]) {
            if (v.bounds.size.height > 4) bottom = MAX(bottom, CLDPlainY(v, header) + v.bounds.size.height);
            continue;
        }
        [q addObjectsFromArray:v.subviews];
    }
    if (bottom <= 0) bottom = CLDPlainY(sec, header) + sec.bounds.size.height - 4;
    // 23.12: the chip row has a shift of its own (the bio card's gap between the text and the chips, CLDProfileLook.x)
    CGFloat shift = [sec convertPoint:CGPointMake(0, sec.bounds.origin.y) toView:header].y - CLDPlainY(sec, header);
    if (shift > -F + 30) shift = [bioRow convertPoint:CGPointZero toView:header].y - CLDPlainY(bioRow, header) - F;   // not raised yet
    return bottom + shift;
}

// The line under the bio card (the room is given by the block's height hook)
static void CLDPlaceJoined(UIView *header, UIView *bioRow, NSString *uid, CGFloat footTop) {
    if (!bioRow || !header) return;
    CLDJoinedLine *line = nil;
    for (UIView *v in header.subviews) if ([v isKindOfClass:CLDJoinedLine.class]) { line = (CLDJoinedLine *)v; break; }
    for (UIView *v in bioRow.subviews.copy) if ([v isKindOfClass:CLDJoinedLine.class]) [v removeFromSuperview];
    CGFloat room = [objc_getAssociatedObject(bioRow, kBioJoinedKey) doubleValue];
    if (room <= 0 || !CLDJoinedShown(uid)) { [line removeFromSuperview]; return; }
    if (!line) { line = [CLDJoinedLine new]; [header addSubview:line]; }
    line.uid = uid;
    UIFont *font = [CLDTheme.shared bodyFontOfSize:13 weight:UIFontWeightRegular];
    if (line.font != font) line.font = font;
    line.textColor = [UIColor.labelColor colorWithAlphaComponent:0.6];
    NSString *t = CLDJoinedText(CLDJoinedDate(uid));
    if (![line.text isEqualToString:t]) line.text = t;
    CGFloat W = header.bounds.size.width;
    // 2.1.107 (owner: «должен быть снизу капсулы с описанием, как у эталона»): the card (CLDProfileLook.x) ends 14 pt under
    // the last of the bio, the line 6 pt under the card
    CGRect f = CGRectMake(16, footTop + 20, MAX(0, W - 32), room - 22);
    if (!CGRectEqualToRect(line.frame, f)) line.frame = f;
    CLDFrontAll(header, @[line]);
}

static const void *kStripKey = &kStripKey;
// Where the mod's chips go: YES — into TikTok's row; NO — the row at the bio's foot (or, with no room there yet, the line of
// the @handle). When the bio was measured for the other place, TikTok is asked to measure it again.
static BOOL CLDChooseRow(UIView *header, UIView *bioRow, UIScrollView *row, NSString *uid) {
    BOOL shows = CLDRowShows(row, header);
    if (!bioRow || !bioRow.window || !objc_getAssociatedObject(bioRow, kBioMeasuredKey)) return shows;
    NSInteger items = CLDRowItems(CLDProfileHeaderComponent(header));
    NSNumber *dead = objc_getAssociatedObject(bioRow, kBioDeadKey);
    if (dead && dead.integerValue != items) { objc_setAssociatedObject(bioRow, kBioDeadKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); dead = nil; }
    if (dead) shows = NO;
    BOOL foot = [objc_getAssociatedObject(bioRow, kBioCapsKey) boolValue], noRow = dead || items == 0 || (items < 0 && !shows);
    if (items > 0 && !shows && !dead) {   // TikTok has chips and may still be laying its row out: a second for that
        CFTimeInterval age = CACurrentMediaTime() - [objc_getAssociatedObject(bioRow, kBioMeasuredAtKey) doubleValue];
        noRow = foot || age > 1;
        static const void *kLookKey = &kLookKey;
        if (!noRow && !objc_getAssociatedObject(bioRow, kLookKey)) {
            objc_setAssociatedObject(bioRow, kLookKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            __weak UIView *wh = header, *wb = bioRow;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                UIView *b = wb;
                if (b) objc_setAssociatedObject(b, kLookKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                [wh setNeedsLayout];
            });
        }
    }
    objc_setAssociatedObject(bioRow, kBioNoRowKey, @(noRow), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSUInteger chips = CLDFootChips(uid);
    BOOL want = noRow && chips > 0;
    static NSString *said;
    static int told;
    NSString *now = [NSString stringWithFormat:@"%d %ld %d %d %lu", objc_getAssociatedObject(bioRow, kBioBtnKey) != nil, (long)items, shows, foot, (unsigned long)chips];
    if (told < 12 && ![now isEqualToString:said]) {
        told++; said = now;
        CLDLog(@"profile chips: own %d, TikTok's %ld, its row %.0fx%.0f shows %d (inset %.0f, offset %.0f), at the bio's foot %d, ours %lu, extra %.0f",
               objc_getAssociatedObject(bioRow, kBioBtnKey) != nil, (long)items, row.bounds.size.width, row.bounds.size.height, shows,
               row.contentInset.left, row.contentOffset.x, foot, (unsigned long)chips, [objc_getAssociatedObject(bioRow, kBioExtraKey) doubleValue]);
    }
    if (want != foot) CLDAskRemeasure(bioRow);
    return shows && !foot;
}

// 23.12: what of the chip can be seen: its box less all that cuts it (lists, clipped boxes, the card's mask on TikTok's row).
static CGRect CLDSeenPart(UIView *v, UIView *header) {
    CGRect r = [v convertRect:v.bounds toView:header];
    for (UIView *u = v.superview; u; u = u.superview) {
        if (u.hidden || u.alpha < 0.05) return CGRectZero;
        if (u.clipsToBounds) r = CGRectIntersection(r, [u convertRect:u.bounds toView:header]);
        if ([u.layer.mask.name isEqualToString:@"cld.chipsMask"]) r = CGRectIntersection(r, [u convertRect:u.layer.mask.frame toView:header]);
        if (CGRectIsNull(r) || u == header) break;
    }
    return CGRectIsNull(r) ? CGRectZero : r;
}
// The header stands as it was last measured: the bio at its height, nothing of it under the header's edge, no measure just made.
static BOOL CLDHeaderSettled(UIView *header, UIView *bio) {
    if (!CLDBioTaken(bio)) return NO;
    CFTimeInterval last = MAX([objc_getAssociatedObject(bio, kBioAskKey) doubleValue], [objc_getAssociatedObject(bio, kBioMeasuredAtKey) doubleValue]);
    if (CACurrentMediaTime() - last < 0.5) return NO;
    return CLDPlainY(bio, header) + bio.bounds.size.height <= header.bounds.size.height + 1.5;
}
// What stands between a view and the header, for the log: frames, offsets, what clips.
static NSString *CLDChainText(UIView *v, UIView *header) {
    NSMutableArray<NSString *> *all = [NSMutableArray array];
    for (UIView *u = v; u && all.count < 8; u = u.superview) {
        CALayer *m = u.layer.mask;
        [all addObject:[NSString stringWithFormat:@"%@ %.0f,%.0f %.0fx%.0f%@%@%@%@", NSStringFromClass(u.class), u.center.x - u.bounds.size.width / 2,
                        u.center.y - u.bounds.size.height / 2, u.bounds.size.width, u.bounds.size.height,
                        fabs(u.bounds.origin.x) + fabs(u.bounds.origin.y) > 0.5 ? [NSString stringWithFormat:@" at %.0f,%.0f", u.bounds.origin.x, u.bounds.origin.y] : @"",
                        fabs(u.transform.ty) > 0.5 ? [NSString stringWithFormat:@" up %.0f", -u.transform.ty] : @"", u.clipsToBounds ? @" clips" : @"",
                        m ? [NSString stringWithFormat:@" mask %.0f,%.0f %.0fx%.0f", m.frame.origin.x, m.frame.origin.y, m.frame.size.width, m.frame.size.height] : @""]];
        if (u == header) break;
    }
    return [all componentsJoinedByString:@" < "];
}
// The row was given up. Its chips are out of it now; when TikTok's own is not seen either, the row is an empty strip on the
// page, and it takes no room until TikTok has other chips for it.
static void CLDRowGoneSoon(UIView *header, UIView *bioRow, UIScrollView *row, int tries) {
    __weak UIView *wh = header, *wb = bioRow;
    __weak UIScrollView *wr = row;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIView *h = wh, *b = wb;
        UIScrollView *w = wr;
        NSNumber *dead = b ? objc_getAssociatedObject(b, kBioDeadKey) : nil;
        if (!h || !w || !dead) return;
        if (!h.window || !CLDHeaderSettled(h, b)) { if (tries < 10) CLDRowGoneSoon(h, b, w, tries + 1); return; }
        CLDRowStraight(w);
        [w layoutIfNeeded];
        CLDProfileLookAgain(h);
        for (UIView *c in w.subviews) {
            if (![c isKindOfClass:UICollectionViewCell.class] || c.hidden || c.alpha < 0.05 || CLDCellBlank(c)) continue;
            CGRect s = CLDSeenPart(c, h);
            if (s.size.width > 20 && s.size.height > c.bounds.size.height * 0.6) { [h setNeedsLayout]; return; }   // TikTok's chip is there: its row stays, under the mod's
        }
        id adv = CLDKV(CLDProfileHeaderComponent(h), @"advancedComponent");
        if (!adv) return;
        CLDLog(@"profile row: nothing of it is seen, it takes no room now: %@", CLDChainText(w, h));
        objc_setAssociatedObject(adv, kRowGoneKey, dead, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CLDAskRemeasure(b);
    });
}
// The chips are in TikTok's row: a moment later, when both have been laid out, the first one is looked for on the screen. If it
// cannot be seen the row is given up and the chips get their own at the bio's foot.
// 25.12: looked for only on a header that stands, and twice. In the middle of a measure the row was under the header's edge,
// and a good row was given up for the page's life: the chips got a second row, TikTok's stayed in the card empty.
static void CLDCheckRowSoon(UIView *header, UIView *bioRow, UIScrollView *row, UIView *chip) {
    static const void *kCheckKey = &kCheckKey;
    if (!bioRow || !header.window || objc_getAssociatedObject(bioRow, kCheckKey)) return;
    objc_setAssociatedObject(bioRow, kCheckKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak UIView *wh = header, *wb = bioRow, *wc = chip;
    __weak UIScrollView *wr = row;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.55 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIView *h = wh, *b = wb, *c = wc;
        UIScrollView *w = wr;
        if (b) objc_setAssociatedObject(b, kCheckKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (!h.window || !b || !w || !c || c.superview != w || w.isTracking || w.isDragging || w.isDecelerating) return;
        if (!CLDRowShows(w, h)) { [h setNeedsLayout]; return; }   // hidden meanwhile: CLDChooseRow's to decide
        if (w.contentOffset.x > -w.contentInset.left + 1 && w.contentOffset.x != 0) return;   // the finger moved it
        // 25.12 (Saved 338629: a chip row of its own under an empty one): judged in the middle of a measure, or by a card
        // measured before the chips were in the row (its mask cut them off whole), a good row was given up for the page's life
        static const void *kTriesKey = &kTriesKey, *kMissKey = &kMissKey;
        NSInteger tries = [objc_getAssociatedObject(b, kTriesKey) integerValue];
        if (!CLDHeaderSettled(h, b) && tries < 8) {
            objc_setAssociatedObject(b, kTriesKey, @(tries + 1), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [h setNeedsLayout];
            return;
        }
        CLDRowStraight(w);
        CLDRowRoom(w, [objc_getAssociatedObject(w, kRowRoomKey) doubleValue]);
        CLDProfileLookAgain(h);
        CGRect seen = CLDSeenPart(c, h);
        BOOL good = seen.size.width >= MIN(40, c.bounds.size.width * 0.5) && seen.size.height >= c.bounds.size.height * 0.6;
        BOOL missed = [objc_getAssociatedObject(b, kMissKey) boolValue];
        objc_setAssociatedObject(b, kTriesKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(b, kMissKey, good || missed ? nil : @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (good) {
            static int told;
            if (told++ < 2) CLDLog(@"profile chips: seen in TikTok's row (%.0fx%.0f)", seen.size.width, seen.size.height);
            return;
        }
        if (!missed) { [h setNeedsLayout]; return; }   // once more, from a fresh layout
        NSInteger items = CLDRowItems(CLDProfileHeaderComponent(h));
        CLDLog(@"profile chips: not seen in TikTok's row (%ld of its own, %.0fx%.0f, content %.0f, inset %.0f, offset %.0f, seen %.0fx%.0f): to the bio's foot. %@",
               (long)items, w.bounds.size.width, w.bounds.size.height, w.contentSize.width, w.contentInset.left, w.contentOffset.x, seen.size.width, seen.size.height,
               CLDChainText(c, h));
        objc_setAssociatedObject(b, kBioDeadKey, @(items), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [h setNeedsLayout];
        CLDRowGoneSoon(h, b, w, 0);
    });
}
// 25.12 (owner: «в самом начале, когда заходишь туда, плашка тг, рекомендованно могут быть у ника»): with the new look the chips
// belong in the bio card, and the card is there a moment after the page. Until then they went to the line of the nickname, the
// place for a profile with no bio. They wait out of sight now: 3 s while a bio is there or on its way, none when TikTok's own
// data says there is no bio block. YES: still waiting.
static const void *kWaitKey = &kWaitKey;   // on the header: whose chips wait, and since when
static BOOL CLDChipsWait(UIView *header, UIView *bioRow, NSString *uid) {
    static const void *kWakeKey = &kWakeKey;
    CFTimeInterval now = CACurrentMediaTime(), left = 0.3;
    if (header.window) {
        NSArray *w = objc_getAssociatedObject(header, kWaitKey);
        if (![w.firstObject isEqual:uid ?: @""]) {
            w = @[uid ?: @"", @(now)];
            objc_setAssociatedObject(header, kWaitKey, w, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        id comp = CLDProfileHeaderComponent(header), bio = CLDKV(comp, @"bioComponent");
        SEL show = NSSelectorFromString(@"shouldComponentShow"), served = NSSelectorFromString(@"isDataFromServer");
        BOOL there = [bio respondsToSelector:show] ? ((BOOL (*)(id, SEL))objc_msgSend)(bio, show) : bioRow != nil;
        BOOL known = [comp respondsToSelector:served] && ((BOOL (*)(id, SEL))objc_msgSend)(comp, served);
        left = (!there && known ? 0 : 3) - (now - [w[1] doubleValue]);
        if (left <= 0) return NO;
    }
    if (!objc_getAssociatedObject(header, kWakeKey)) {
        objc_setAssociatedObject(header, kWakeKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        __weak UIView *wh = header;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((MIN(left, 1) + 0.05) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIView *h = wh;
            if (!h) return;
            objc_setAssociatedObject(h, kWakeKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [h setNeedsLayout];
        });
    }
    return YES;
}
// A chip put where there was none comes in by itself, not at a stroke.
static void CLDChipComes(CLDProfileCapsule *c, UIView *into) {
    if (c.superview == into) return;
    BOOL fresh = !c.superview && into.window;
    [into addSubview:c];
    if (!fresh) return;
    CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"opacity"];
    a.fromValue = @0; a.toValue = @1;
    a.duration = 0.2;
    a.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    [c.layer addAnimation:a forKey:@"cld.comes"];
}
static void CLDLayoutCapsules(UIView *header) {
    UIView *bioRow = CLDFindBioRow(header);
    NSString *uid = objc_getAssociatedObject(bioRow, kBioUIDKey) ?: CLDHeaderUID(header);
    if (!uid.length && CLDOnOwnProfileScreen(header)) uid = [CLDRegistry.shared currentUID];   // 23.12: measured before TikTok knew whose it is
    CGFloat footTop = 0;
    if ([CLDSettings.shared boolForKey:@"feature.m3Profile"]) {
        UIView *list = CLDFindClassIn(header, @"TTKProfileAdvancedSectionView", 8);
        if (list && CLDRowStraight((UIScrollView *)list)) { [list layoutIfNeeded]; CLDProfileLookAgain(header); }   // the card is measured by what is in it
    }
    @try { if (bioRow) footTop = CLDFootTop(header, bioRow); CLDPlaceJoined(header, bioRow, uid, footTop); } @catch (__unused NSException *e) {}
    // 2.1.126 (owner 10.12: plates only with the new look off, capsules with it on): a plate left on the header goes
    for (UIView *v in header.subviews.copy) if ([v.accessibilityIdentifier isEqualToString:@"cld.framePlate"]) [v removeFromSuperview];
    // TikTok measured the block before it knew it was your profile (no room for the buttons): now, on screen, it is known
    // — the block is marked and TikTok is asked to measure again.
    if (bioRow && bioRow.window && [CLDSettings.shared boolForKey:@"feature.m3Profile"] && !objc_getAssociatedObject(bioRow, kBioBtnKey)) {
        NSString *me = [CLDRegistry.shared currentUID];
        if (CLDOnOwnProfileScreen(header) || (uid.length && me.length && [uid isEqualToString:me])) {
            if (!objc_getAssociatedObject(bioRow, kBioMineKey)) CLDLog(@"profile buttons: own profile known only on screen, asking TikTok to measure again");
            objc_setAssociatedObject(bioRow, kBioMineKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            CLDAskRemeasure(bioRow);
        }
    }
    // 2.1.126 (owner 10.12: «вкладки в профиле наезжают иногда»): the date line and the music row came after TikTok had
    // measured the block (the account's music and its date arrive later), and the tabs below kept the old place under them.
    // What the foot needs now is compared with what was measured; a difference asks TikTok to measure again.
    if (bioRow && bioRow.window && [CLDSettings.shared boolForKey:@"feature.m3Profile"] && uid.length && objc_getAssociatedObject(bioRow, kBioGapKey)) {
        CGFloat wantJoined = CLDJoinedShown(uid) ? kJoinedH : 0;
        CGFloat wantMusic = CLDMusicFor(uid, nil).count > 0 ? CLDMusicRoom(wantJoined) : 0;   // 2.1.131: no room for a «+ музыка» capsule
        CGFloat hadJoined = [objc_getAssociatedObject(bioRow, kBioJoinedKey) doubleValue], hadMusic = [objc_getAssociatedObject(bioRow, kBioMusicKey) doubleValue];
        if (fabs(wantJoined - hadJoined) > 0.5 || fabs(wantMusic - hadMusic) > 0.5) {
            static int told;
            if (told++ < 4) CLDLog(@"profile rows: date %.0f→%.0f, music %.0f→%.0f — asking TikTok to measure again", hadJoined, wantJoined, hadMusic, wantMusic);
            CLDAskRemeasure(bioRow);
        }
    }
    // 25.12: the header lower than what is in it (TikTok took a measure of the bio, not the new total): the tabs stand over it
    if (bioRow && bioRow.window && CLDBioTaken(bioRow)) {
        static const void *kOverKey = &kOverKey;
        id comp = CLDProfileHeaderComponent(header);
        CGFloat end = CLDPlainY(bioRow, header) + bioRow.bounds.size.height, H = header.bounds.size.height;
        CGFloat total = [comp respondsToSelector:@selector(height)] ? ((double (*)(id, SEL))objc_msgSend)(comp, @selector(height)) : 0;   // the total TikTok added up last
        BOOL off = H > 40 && (end > H + 1.5 || (total > 40 && fabs(total - H) > 1.5));
        NSString *over = off ? [NSString stringWithFormat:@"%.0f %.0f %.0f", end, H, total] : nil;
        if (over && ![over isEqualToString:objc_getAssociatedObject(header, kOverKey)]) CLDAskRemeasure(bioRow);   // once for these three
        objc_setAssociatedObject(header, kOverKey, over, OBJC_ASSOCIATION_COPY_NONATOMIC);
    }
    NSMutableArray<NSString *> *kinds = [NSMutableArray array];
    // 2.1.19: without the new profile look «рекомендовано» / «не рекомендовано» is a badge in the badge row (CLDBadgeHook).
    BOOL newLook = [CLDSettings.shared boolForKey:@"feature.m3Profile"];
    if (newLook && uid && CLDSocialRec(uid)) [kinds addObject:CLDSocialRecIsBad(CLDSocialRec(uid)) ? @"bad" : @"rec"];
    // 2.1.12 (owner: «не отображается капсула с названием твоей рамки»): every frame the account wears, not only «rays».
    BOOL plated = !newLook && bioRow && CLDLayoutPlates(bioRow, uid);
    if (uid && !plated && [CLDRegistry.shared frameIDForUID:uid].length) [kinds addObject:@"frame"];
    if (uid && CLDTelegramFor(uid)) [kinds addObject:@"tg"];
    // 2.1.74 (owner: «добавь такое же добавление музыки в профиль»): the account's music first; on your own profile with none
    // yet, a capsule to add it
    NSArray *music = uid ? CLDMusicFor(uid, header) : nil;
    BOOL mineHere = uid.length && [uid isEqualToString:[CLDRegistry.shared currentUID] ?: @""];
    if (music.count) [kinds insertObject:@"music" atIndex:0];
    // 2.1.75: the capsule to add music never showed (its branch could not be reached)
    // 2.1.131 (owner 11.12: «капсула "+музыка" … должна не отображаться», when no track is added): no capsule to add one —
    // a track is put on the profile from the player (music tab → profile button)
    if (mineHere) {   // 2.1.74: your stickers, put on the header from here
        NSArray *items = [CLDCosmeticsFor(uid, header)[@"items"] isKindOfClass:NSArray.class] ? CLDCosmeticsFor(uid, header)[@"items"] : nil;
        if (items.count) [kinds addObject:@"stickers"];
    }
    // 2.1.79 (owner: «систему подарков, скайтокенов удали полностью»): the gift capsules are gone
    // 2.1.78 (owner: «не отображается то, когда ты в TikTok впервые зашёл»): the date was the last words of a row that
    // scrolls sideways, out of sight; it now comes right after the music (first when there is none)
    // 2.1.99: with the new look it is the reference's own line under the block (CLDPlaceJoined), not a chip
    if (!newLook && uid && CLDJoinedDate(uid) && ![CLDSettings.shared boolForKey:@"profile.noJoined"])
        [kinds insertObject:@"since" atIndex:[kinds.firstObject isEqualToString:@"music"] ? 1 : 0];
    // 2.1.74 (owner: «лайки/дизлайки, наверное, лучше удали»): the capsule is gone (the code stays for later)
    // 2.1.75: in the order the account set (me.json "caps"); what it did not place keeps its place after them
    NSArray *capsOrder = uid ? CLDCapsOrderFor(uid) : nil;
    if (capsOrder.count && kinds.count > 1) {
        NSArray *sorted = [kinds sortedArrayWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSString *a, NSString *b) {
            NSUInteger ia = [capsOrder indexOfObject:CLDCapKey(a)], ib = [capsOrder indexOfObject:CLDCapKey(b)];
            return ia == ib ? NSOrderedSame : ia < ib ? NSOrderedAscending : NSOrderedDescending;
        }];
        [kinds setArray:sorted];
    }
    if (mineHere) { gCLDOwnKinds = [kinds copy]; gCLDOwnHeader = header; }
    NSMutableArray<CLDProfileCapsule *> *caps = objc_getAssociatedObject(header, kCapsulesKey);
    if (!caps) { caps = [NSMutableArray array]; objc_setAssociatedObject(header, kCapsulesKey, caps, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    while (caps.count > kinds.count) { [caps.lastObject removeFromSuperview]; [caps removeLastObject]; }
    // 2.1.14 (owner: «кнопки «Изменить» и «Поделиться» часто пропадают»): they were laid out only after the plates, so a
    // profile with no plate yet (the list of recommendations and frames not loaded) had none.
    @try { CLDLayoutOwnButtons(header, bioRow); } @catch (__unused NSException *e) {}
    UIScrollView *row0 = newLook ? (UIScrollView *)CLDFindClassIn(header, @"TTKProfileAdvancedSectionView", 8) : nil;
    BOOL inRow = newLook && CLDChooseRow(header, bioRow, row0, uid);
    if ((!inRow || !kinds.count) && [objc_getAssociatedObject(row0, kRowRoomKey) doubleValue] > 0) {
        CLDRowRoom(row0, 0);
        [row0 layoutIfNeeded];   // TikTok's chips back at once: the card is measured by them in this same pass
    }
    CLDChipStrip *strip = objc_getAssociatedObject(header, kStripKey);
    if (!kinds.count) { [strip removeFromSuperview]; return; }
    while (caps.count < kinds.count) [caps addObject:[CLDProfileCapsule new]];
    UIColor *acc = CLDTheme.shared.accentBright;
    for (NSUInteger i = 0; i < kinds.count; i++) {
        CLDProfileCapsule *c = caps[i];
        c.kind = kinds[i]; c.uid = uid;
        c.m3Chip = NO;   // a reused capsule: the new profile's chip rows set it again
        c.accessibilityLabel = nil;
        c.label.font = [CLDTheme.shared bodyFontOfSize:14 weight:UIFontWeightSemibold];   // a reused capsule loses the quiet look
        NSString *fid = [CLDRegistry.shared frameIDForUID:uid];
        BOOL frame = [kinds[i] isEqualToString:@"frame"];
        // 2.1.13 (owner: «рамка должна показываться не смайликом, а её картинкой»): the frame's own picture, then its name.
        BOOL bad = [kinds[i] isEqualToString:@"bad"];
        if ([kinds[i] isEqualToString:@"plike"]) {
            c.icon.image = nil;
            c.icon.hidden = YES;
            c.label.attributedText = CLDPLikeText(CLDPLikeFor(uid, nil), c.label.font, UIColor.labelColor);
            c.backgroundColor = [UIColor.labelColor colorWithAlphaComponent:0.07];
            continue;
        }
        if ([kinds[i] isEqualToString:@"stickers"]) {
            c.icon.image = [UIImage systemImageNamed:@"face.smiling"];
            c.icon.hidden = NO;
            c.icon.tintColor = acc;
            c.label.text = CLDL(@"Стикеры");
            c.label.textColor = UIColor.labelColor;
            c.backgroundColor = [UIColor.labelColor colorWithAlphaComponent:0.07];
            objc_setAssociatedObject(c, @selector(layoutSubviews), header, OBJC_ASSOCIATION_ASSIGN);
            continue;
        }
        if ([kinds[i] isEqualToString:@"music"] || [kinds[i] isEqualToString:@"musicAdd"]) {
            BOOL add = [kinds[i] isEqualToString:@"musicAdd"];
            NSDictionary *first = add ? nil : music.firstObject;
            c.icon.hidden = NO;
            c.icon.tintColor = acc;
            if (add) {
                c.icon.image = [UIImage systemImageNamed:@"plus"];
                c.label.text = CLDL(@"Музыка");
            } else {
                // 2.1.79 (owner's photo 2, the reference: «[обложка] ▶ Wild Side»): the track's cover in a circle, then the
                // play / pause sign and the name
                static NSCache<NSString *, UIImage *> *round;
                if (!round) round = CLDCacheOf(24);
                NSString *cv = [first[@"cover"] isKindOfClass:NSString.class] ? first[@"cover"] : nil;
                UIImage *pic = cv ? [round objectForKey:cv] : nil;
                if (!pic && cv) {
                    __weak UIView *wh = header;
                    CLDMusicCoverFor(first, ^(UIImage *img) {
                        if (!img) return;
                        CGFloat s2 = 44;
                        UIImage *r = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(s2, s2)] imageWithActions:^(__unused UIGraphicsImageRendererContext *x) {
                            [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(0, 0, s2, s2)] addClip];
                            CGFloat k = MAX(s2 / img.size.width, s2 / img.size.height);
                            CGSize d = CGSizeMake(img.size.width * k, img.size.height * k);
                            [img drawInRect:CGRectMake((s2 - d.width) / 2, (s2 - d.height) / 2, d.width, d.height)];
                        }];
                        [round setObject:[r imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal] forKey:cv];
                        [wh setNeedsLayout];
                    });
                }
                [c trackNamed:[first[@"title"] isKindOfClass:NSString.class] && [first[@"title"] length] ? first[@"title"] : CLDL(@"Музыка") cover:pic
                          own:[uid isEqualToString:CLDRegistry.shared.currentUID ?: @""]];
            }
            c.label.textColor = UIColor.labelColor;
            // 2.1.121: the screenshot's pill — a breath of the text over the page and a quiet outline (CLDProfileCapsule)
            // 25.12: Material's own tone, as in the reference (its surface container high)
            c.backgroundColor = CLDTheme.shared.design == CLDDesignMaterial
                ? [CLDTheme m3Tone:[CLDTheme m3Seed] chroma:5 turn:0 tone:CLDThemeTextIsLight() ? 17 : 92] : [UIColor.labelColor colorWithAlphaComponent:0.06];
            objc_setAssociatedObject(c, @selector(layoutSubviews), header, OBJC_ASSOCIATION_ASSIGN);
            continue;
        }
        if ([kinds[i] isEqualToString:@"since"]) {
            // 2.1.72 (owner's photo: «В TikTok с 19 сентября 2025»): the whole date; 2.1.74 (owner: «надпись должна быть просто
            // текстом, как на фото»): no chip — quiet words, no picture, no plate
            c.icon.image = nil;
            c.icon.hidden = YES;
            c.label.text = CLDJoinedText(CLDJoinedDate(uid));
            c.label.textColor = UIColor.secondaryLabelColor;
            c.label.font = [CLDTheme.shared bodyFontOfSize:13 weight:UIFontWeightRegular];
            c.backgroundColor = UIColor.clearColor;
            continue;
        }
        if ([kinds[i] isEqualToString:@"tg"]) {
            UIColor *tgBlue = [UIColor colorWithRed:0x2A / 255.0 green:0xAB / 255.0 blue:0xEE / 255.0 alpha:1];
            c.icon.image = [UIImage systemImageNamed:@"paperplane.fill"];
            c.icon.hidden = NO;
            c.icon.tintColor = tgBlue;
            c.label.text = @"Telegram";
            c.label.textColor = UIColor.labelColor;
            c.backgroundColor = [UIColor.labelColor colorWithAlphaComponent:0.07];
            continue;
        }
        // 2.1.82 (owner, photo 1: «на «Рекомендовано» такой же смайлик из этого же шрифта, а на «не рекомендовано» — крестик»):
        // the emoji ✅ / ❌ themselves (Apple's emoji font), drawn into the chip's picture
        UIImage *pic = frame ? CLDFramePic(fid) : CLDEmojiPic(bad ? @"❌" : @"✅");
        c.icon.image = pic;
        c.icon.hidden = pic == nil;
        c.icon.tintColor = bad ? UIColor.systemRedColor : acc;
        NSString *frameName = CLDFrameName(fid);
        c.label.text = frame ? (pic ? frameName : [@"🖼 " stringByAppendingString:frameName])
                     : bad ? CLDL(@"Не рекомендовано") : CLDL(@"Рекомендовано");
        c.label.textColor = UIColor.labelColor;
        // Material 3 tonal chips: one surface, a breath of the accent (red for «не рекомендовано»); the icon tells them apart
        // 2.1.52: TikTok's own chips — a neutral surface; only the icon carries the colour
        c.backgroundColor = [UIColor.labelColor colorWithAlphaComponent:0.1];
    }
    CGFloat musicRoom = newLook && bioRow ? [objc_getAssociatedObject(bioRow, kBioMusicKey) doubleValue] : 0;
    for (CLDProfileCapsule *c in caps) if ([c.accessibilityIdentifier isEqualToString:@"cld.musicRow"]) c.accessibilityIdentifier = nil;
    if (musicRoom > 0) {   // 2.1.110: the music pill on its own row, centred, under the date line (2.1.121: on every profile)
        CLDProfileCapsule *mc = nil;
        for (CLDProfileCapsule *c in caps) if ([c.kind isEqualToString:@"music"] || [c.kind isEqualToString:@"musicAdd"]) { mc = c; break; }
        if (mc) {
            CGFloat W = header.bounds.size.width, joinedH = [objc_getAssociatedObject(bioRow, kBioJoinedKey) doubleValue];
            mc.label.font = [CLDTheme.shared bodyFontOfSize:14 weight:UIFontWeightMedium];   // 18.12: 14 (photo 01)
            mc.bounds = CGRectMake(0, 0, 100, kMusicCapH);
            CGFloat w = MIN([mc fitWidth], W - 32);   // 23.12: as wide as its words, 16 from the screen's edges at least
            if (mc.superview != header) [header addSubview:mc];
            mc.accessibilityIdentifier = @"cld.musicRow";   // the bio card leaves it out (CLDProfileLook.x)
            mc.frame = CGRectMake(round((W - w) / 2.0), footTop + (joinedH > 0 ? joinedH : 14) + kMusicOver, w, kMusicCapH);
            [mc setNeedsLayout];
            CLDFrontAll(header, @[mc]);
            NSMutableArray *rest = [caps mutableCopy];
            [rest removeObject:mc];
            caps = rest;
        }
    }
    // 2.1.13 (owner: «новый вид профиля как у эталон, прям такой же»): the mod's plates are chips at the START of TikTok's
    // own row of chips (TTKProfileAdvancedSectionView: «TikTok Studio» …), inside the bio card. TikTok's chips move right
    // by their room (the list's left inset), so nothing overlaps and no height is needed.
    if (inRow) {
        UIScrollView *adv = row0;
        [strip removeFromSuperview];
        objc_setAssociatedObject(header, kWaitKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        {
            // 19.12 (owner, Saved 327343, 331603: «такие же отступы у капсулы «Ангельское свечение», все точно также»): the
            // reference's chip — 32 high, 8 corners, 8 between chips, the tonal accent container (CLDChipLook)
            // 22.12: the row starts as far in as the bio's text (CLDProfileSideExtra — TikTok's chips move by its section inset)
            CGFloat base = 16 + CLDProfileSideExtra();
            CGFloat h = MIN(32, adv.bounds.size.height - 2), y = (adv.bounds.size.height - h) / 2, x = base, gap = 8;
            adv.clipsToBounds = YES;   // 2.1.54: never past the capsule
            // 2.1.62 (owner's photo: the frame chip lay over «+ Добавить описание»): TikTok may put a chip of its own on the
            // same line OUTSIDE this list (an empty bio's «Добавить описание»). The mod's chips start after it.
            CGFloat start = base;
            {
                CGRect band = [adv convertRect:CGRectMake(0, y, adv.bounds.size.width, h) toView:header];
                NSMutableArray<UIView *> *q = [NSMutableArray arrayWithArray:header.subviews];
                for (int n = 0; q.count && n < 600; n++) {
                    UIView *v = q.firstObject; [q removeObjectAtIndex:0];
                    if (v.hidden || v.alpha < 0.05 || v == adv || [v isDescendantOfView:adv] || [v isKindOfClass:CLDProfileCapsule.class]) continue;
                    BOOL leaf = [v isKindOfClass:UIControl.class] || [v isKindOfClass:UILabel.class];
                    if (!leaf) { [q addObjectsFromArray:v.subviews]; continue; }
                    CGRect r = [v convertRect:v.bounds toView:header];
                    if (r.size.width < 20 || r.size.width > band.size.width * 0.8) continue;
                    if (CGRectGetMaxY(r) <= CGRectGetMinY(band) + 4 || CGRectGetMinY(r) >= CGRectGetMaxY(band) - 4) continue;
                    CGFloat right = [header convertPoint:CGPointMake(CGRectGetMaxX(r), 0) toView:adv].x - adv.contentOffset.x;
                    if (right > start && right < adv.bounds.size.width * 0.75) start = right + gap;
                }
            }
            x = start;
            NSMutableArray<CLDProfileCapsule *> *placed = [NSMutableArray array];
            for (CLDProfileCapsule *c in caps) {
                CLDChipLook(c);
                c.bounds = CGRectMake(0, 0, 100, h);
                CGFloat w = MIN(240, [c fitWidth]);
                CLDChipComes(c, adv);
                c.bounds = CGRectMake(0, 0, w, h);
                [placed addObject:c];
                x += w + gap;
            }
            CGFloat room = placed.count ? x - base : 0;   // with the room before them (start > base)
            CLDRowRoom(adv, room);
            // in the list's content space: left of TikTok's first chip, which now starts after them
            CGFloat cx = start - room;
            for (CLDProfileCapsule *c in placed) { c.frame = CGRectMake(cx, y, c.bounds.size.width, h); cx += c.bounds.size.width + gap; }
            CLDFrontAll(adv, placed);
            CLDClipToCapsule(adv);
            // TikTok lets its list scroll only when its own chips do not fit; with the mod's it may be longer than the row
            if (room > 0 && !adv.scrollEnabled && adv.contentSize.width + adv.contentInset.left > adv.bounds.size.width + 1) adv.scrollEnabled = YES;
            // the card is measured by what is in it, and its mask cuts the row: again once the chips are there
            static const void *kRowLooksKey = &kRowLooksKey;
            NSString *looks = [NSString stringWithFormat:@"%lu %.0f %lu", (unsigned long)placed.count, room, (unsigned long)([adv isKindOfClass:UICollectionView.class] ? ((UICollectionView *)adv).visibleCells.count : 0)];
            if (![looks isEqualToString:objc_getAssociatedObject(adv, kRowLooksKey)]) {
                objc_setAssociatedObject(adv, kRowLooksKey, looks, OBJC_ASSOCIATION_COPY_NONATOMIC);
                CLDProfileLookAgain(header);
            }
            if (placed.count) CLDCheckRowSoon(header, bioRow, adv, placed.firstObject);
            return;
        }
    }
    CGFloat bioGap = [objc_getAssociatedObject(bioRow, kBioGapKey) doubleValue] + musicRoom;
    CGFloat joinedH = [objc_getAssociatedObject(bioRow, kBioJoinedKey) doubleValue];   // 2.1.99: the date line's room is not the chips'
    if (newLook && bioRow && [objc_getAssociatedObject(bioRow, kBioRowKey) doubleValue] - joinedH > bioGap + 1) {
        // as wide as the card (12 from the header's sides), so a chip scrolled away is cut at the card's edge; the first one
        // is in line with the bio's text (22.12)
        CGFloat W = header.bounds.size.width, cardX = 12, pad = 16 + CLDProfileSideExtra() - cardX, bh = MIN(32, kCapRowH - 4), bx = pad;
        CGFloat left = [header convertPoint:CGPointMake(cardX, 0) toView:bioRow].x;
        if (!strip) {
            strip = [CLDChipStrip new];
            objc_setAssociatedObject(header, kStripKey, strip, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        objc_setAssociatedObject(header, kWaitKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        BOOL placedNow = strip.superview != bioRow;
        if (placedNow) [bioRow addSubview:strip];
        CGRect sf = CGRectMake(left, bioRow.bounds.size.height - bioGap - joinedH - kCapRowH + (kCapRowH - bh) / 2, W - 2 * cardX, bh);
        if (!CGRectEqualToRect(strip.frame, sf)) strip.frame = sf;
        for (CLDProfileCapsule *c in caps) {
            CLDChipLook(c);
            c.bounds = CGRectMake(0, 0, 100, bh);
            CGFloat w = MIN(240, [c fitWidth]);
            CLDChipComes(c, strip);
            c.frame = CGRectMake(bx, 0, w, bh);
            bx += w + 8;
        }
        CGSize all = CGSizeMake(bx - 8 + pad, bh);
        if (!CGSizeEqualToSize(strip.contentSize, all)) strip.contentSize = all;
        CGFloat most = MAX(0, all.width - sf.size.width);
        if (strip.contentOffset.x > most) strip.contentOffset = CGPointMake(most, 0);
        CLDFrontAll(bioRow, @[strip]);
        CLDClipToCapsule(bioRow);
        if (placedNow) CLDProfileLookAgain(header);   // 24.12: the card was measured before the strip was in the bio
        return;
    }
    [strip removeFromSuperview];
    if (newLook && caps.count && CLDChipsWait(header, bioRow, uid)) {
        for (CLDProfileCapsule *c in caps) [c removeFromSuperview];
        return;
    }
    // a) the own profile's pill row («TikTok Studio» …)
    UIView *studio = CLDFindLabel(header, ^BOOL(NSString *t) { return [t containsString:@"TikTok Studio"]; }, 12);
    UIView *pill = nil;
    for (UIView *v = studio; v && v != header; v = v.superview) {
        CGFloat h = v.bounds.size.height;
        if (h >= 26 && h <= 48 && v.bounds.size.width > studio.bounds.size.width + 10) { pill = v; break; }
    }
    UIView *row = pill.superview;
    CGFloat x = 0, midY = 0, h = 34, endX = 0;
    BOOL compact = NO;   // the nickname line of TikTok's own header: an emoji-only chip when the words do not fit
    if (pill && row) {
        CGRect pf = pill.frame;
        x = CGRectGetMaxX(pf) + 8; midY = CGRectGetMidY(pf); h = MIN(pf.size.height, 36);
        endX = row.bounds.size.width - 8;
        for (UIView *s in row.subviews) {   // TikTok's own pills after Studio come first
            if (s == pill || s.hidden || [s isKindOfClass:CLDProfileCapsule.class]) continue;
            if (fabs(CGRectGetMidY(s.frame) - midY) < 6 && CGRectGetMinX(s.frame) >= CGRectGetMaxX(pf) - 1) x = MAX(x, CGRectGetMaxX(s.frame) + 8);
        }
    } else {
        // b) the @handle line, after everything already on it
        UIView *handle = CLDFindLabel(header, ^BOOL(NSString *t) { return [t hasPrefix:@"@"]; }, 10);
        // c) 2.1.7 (owner: «сделай, чтобы даже без нового вида профиля «рекомендовано» отображалось»): TikTok's own
        // header has no @handle line (the handle is in the top bar), so the capsule had nowhere to go. Then it goes
        // after the nickname: the header label whose text is this user's nickname (TikTok may cut it with «…»).
        if (!handle) {
            NSString *nick = CLDHeaderNick(header);
            if (nick.length)
                handle = CLDFindLabel(header, ^BOOL(NSString *t) {
                    NSString *x = [t stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@" \n▼▾…."]];
                    return x.length >= MIN((NSUInteger)3, nick.length) && ([x isEqualToString:nick] || [nick hasPrefix:x] || [x hasPrefix:nick]);
                }, 12);
            compact = handle != nil;
        }
        row = handle.superview;
        while (row.superview && row.superview != header && row.bounds.size.width < 200) row = row.superview;
        if (!handle || !row) { for (UIView *c in caps) [c removeFromSuperview]; return; }
        CGRect hf = [handle convertRect:handle.bounds toView:row];
        if (compact && [handle isKindOfClass:UILabel.class]) {
            // The nickname label is often as wide as the header with its text centred: the capsule goes after the
            // text itself, not after the label's frame.
            UILabel *l = (UILabel *)handle;
            CGFloat tw = MIN(hf.size.width, ceil([l sizeThatFits:CGSizeMake(CGFLOAT_MAX, hf.size.height)].width));
            CGFloat x0 = l.textAlignment == NSTextAlignmentCenter ? CGRectGetMinX(hf) + (hf.size.width - tw) / 2
                       : l.textAlignment == NSTextAlignmentRight ? CGRectGetMaxX(hf) - tw : CGRectGetMinX(hf);
            hf = CGRectMake(x0, hf.origin.y, tw, hf.size.height);
        }
        midY = CGRectGetMidY(hf); h = 24;
        x = CGRectGetMaxX(hf) + 6;
        for (UIView *s in row.subviews) {
            if (s.hidden || [s isKindOfClass:CLDProfileCapsule.class]) continue;
            if (compact && (s == handle || [handle isDescendantOfView:s])) continue;   // the nickname's own (wide) box
            if (fabs(CGRectGetMidY(s.frame) - midY) < 9 && CGRectGetMinX(s.frame) >= CGRectGetMinX(hf)) x = MAX(x, CGRectGetMaxX(s.frame) + 6);
        }
        endX = row.bounds.size.width - 6;
        // 2.1.12 (owner: «плашка «Рекомендовано» налезает на бейджи»): the mod's badge row on this line comes first.
        Class bv = NSClassFromString(@"CLDBadgeView");
        NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:header];
        for (int n = 0; q.count && n < 400 && bv; n++) {
            UIView *v = q.firstObject; [q removeObjectAtIndex:0];
            // 24.12 (Saved 337338: «On TikTok since …» went under the avatar): an avatar on this line ends it
            if (v.bounds.size.width >= 56 && v.bounds.size.width < 200 && !v.hidden && CLDClassHas(v.class, @"Avatar")) {
                CGRect af = [v convertRect:v.bounds toView:row];
                if (CGRectGetMinY(af) < midY + h / 2 && CGRectGetMaxY(af) > midY - h / 2 && CGRectGetMidX(af) > x) endX = MIN(endX, CGRectGetMinX(af) - 8);
                continue;
            }
            if ([v isKindOfClass:bv] && !v.hidden && v.alpha > 0.05) {
                CGRect bf = [v convertRect:v.bounds toView:row];
                if (fabs(CGRectGetMidY(bf) - midY) < 14) x = MAX(x, CGRectGetMaxX(bf) + 6);
                continue;
            }
            [q addObjectsFromArray:v.subviews];
        }
    }
    // 21.12 (spec «реальный профиль TikTok»: the frame chip 32 high, corners 8 — not a 16 pill —, 16 of padding, 14 medium,
    // 8 apart): with the new profile look every chip on this line is the same Material 3 chip as inside the bio card
    BOOL m3Line = [CLDSettings.shared boolForKey:@"feature.m3Profile"] && !compact;
    if (m3Line) h = MIN(32, MAX(h, 28));
    for (CLDProfileCapsule *c in caps) {
        if (m3Line) CLDChipLook(c);
        else c.label.font = [CLDTheme.shared bodyFontOfSize:h >= 30 ? 14 : 12 weight:UIFontWeightSemibold];
        CGFloat w = [c fitWidth];
        // 24.12 (support chat: «сначала показывает кнопку тг а потом она пропадает»): the badges come onto this line a moment
        // later and push the chip out of its room. It was taken away then; now it folds to its picture on the @handle's line too.
        if (x + w > endX) {   // only the icon (or the emoji), the words open on a tap as before
            BOOL pic = c.icon.image && !c.icon.hidden;
            c.accessibilityLabel = c.label.text;   // VoiceOver still says the words
            c.label.text = pic ? @"" : [c.kind isEqualToString:@"rec"] ? @"✅" : @"😇";
            c.bounds = CGRectMake(0, 0, 100, h);
            w = [c fitWidth];
        }
        if (x + w > endX) {   // no room on this line: never over TikTok's own
            static int told;
            if (told++ < 6) CLDLog(@"profile chips: «%@» has no room on the name's line (from %.0f, %.0f wide, up to %.0f)", c.kind, x, w, endX);
            [c removeFromSuperview];
            continue;
        }
        if (c.superview != row) [row addSubview:c];
        c.frame = CGRectMake(x, round(midY - h / 2), w, h);
        x += w + (m3Line ? 8 : 6);
    }
    CLDFrontAll(row, caps);
}

static void CLDLayoutPlate(UIView *header) {
    @try { CLDLayoutCapsules(header); } @catch (__unused NSException *e) {}
    @try { CLDLayoutProfileStickers(header, CLDHeaderUID(header)); } @catch (__unused NSException *e) {}
    NSDictionary *rec = CLDSocialRec(CLDHeaderUID(header));
    // TikTok never measured the header through -viewHeight (47.6+): the @handle line instead.
    if (!objc_getAssociatedObject(header, kPlateHKey)) {
        // 0.71: it is a chip in the badge row now (CLDBadgeHook, CLDStyleWithRec).
        [(UIView *)objc_getAssociatedObject(header, kPlateKey) removeFromSuperview];
        [(UIView *)objc_getAssociatedObject(header, kChipKey) removeFromSuperview];
        return;
    }
    CLDRecPlate *plate = objc_getAssociatedObject(header, kPlateKey);
    NSArray<UIView *> *kids = [header.subviews filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(UIView *v, __unused id b) {
        return ![v isKindOfClass:CLDRecPlate.class];
    }]];
    CGFloat h = CLDRecHeight(rec, header.bounds.size.width);
    UIView *top = kids.firstObject;
    // Draw only when TikTok's height already has the plate in it (0.49, owner's photo: on another
    // user's profile the height was taken before the user was known, so the plate and the moved
    // buttons fell over the tabs and the grid). Otherwise ask TikTok to measure again.
    CGFloat counted = [objc_getAssociatedObject(header, kPlateHKey) doubleValue];
    static const void *kAskKey = &kAskKey;
    NSInteger asked = [objc_getAssociatedObject(header, kAskKey) integerValue];
    if (h && fabs(counted - h) > 0.5) {
        h = 0;
        if (asked >= 3) goto noPlate;   // TikTok does not measure again here: no plate rather than overlap
        objc_setAssociatedObject(header, kAskKey, @(asked + 1), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        SEL upd = NSSelectorFromString(@"setUpdateHeightIfNeed");
        @try { [header setValue:@YES forKey:@"needUpdateHeight"]; } @catch (__unused NSException *e) {}
        if ([header respondsToSelector:upd]) ((void (*)(id, SEL))objc_msgSend)(header, upd);
        dispatch_async(dispatch_get_main_queue(), ^{ [header.superview setNeedsLayout]; [header setNeedsLayout]; });
    } else if (h) objc_setAssociatedObject(header, kAskKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
noPlate:
    if (!h || !top) {
        [plate removeFromSuperview];
        for (UIView *v in kids) if (v.transform.ty != 0) v.transform = CGAffineTransformIdentity;
        return;
    }
    if (!plate) {
        plate = [CLDRecPlate new];
        objc_setAssociatedObject(header, kPlateKey, plate, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (plate.superview != header) [header addSubview:plate];
    [plate fill:rec];
    CGFloat y = CGRectGetMaxY(top.frame) + 4;
    plate.maxW = header.bounds.size.width - 32;
    plate.frame = CGRectMake(16, y, [plate fitWidth], kRecH);
    // Every block below the counters moves down by the plate.
    for (UIView *v in kids) {
        if (v == top) continue;
        CGAffineTransform t = CGRectGetMinY(v.frame) - v.transform.ty >= CGRectGetMaxY(top.frame) - 1
            ? CGAffineTransformMakeTranslation(0, h) : CGAffineTransformIdentity;
        if (!CGAffineTransformEqualToTransform(v.transform, t)) v.transform = t;
    }
}

static const void *kCompRowsKey = &kCompRowsKey;   // on the bio component: the mod's rows in its height
static BOOL gInBioMeasure;
%group BioRow
%hook TTKProfileBIOComponent
// 24.12 (Saved 337355, 337356: «рекомендованно и т. д. пропадает просто», the video: the card shrinks, the chips hang half out of
// it, then they are gone while their room stays): each time TikTok refreshes the bio it takes every view out of the block, the
// mod's too, and puts back only its own. The mod's come back at once, and the header is laid out for the new bio.
- (void)updateUIContent {
    SEL g = NSSelectorFromString(@"getView");
    UIView *v = nil;
    NSMutableArray<UIView *> *ours = [NSMutableArray array];
    @try {
        v = [(id)self respondsToSelector:g] ? ((id (*)(id, SEL))objc_msgSend)((id)self, g) : nil;
        if (![v isKindOfClass:UIView.class]) v = nil;
        for (UIView *s in v.subviews) if ([NSStringFromClass(s.class) hasPrefix:@"CLD"]) [ours addObject:s];
    } @catch (__unused NSException *e) {}
    %orig;
    if (!ours.count) return;
    for (UIView *s in ours) if (!s.superview) [v addSubview:s];
    Class header = objc_getClass("TTKProfileHeaderView");
    for (UIView *u = v.superview; u; u = u.superview) if (header && [u isKindOfClass:header]) { [u setNeedsLayout]; break; }
    static int told;
    if (told++ < 3) CLDLog(@"profile chips: %lu of the mod's views kept through TikTok's refresh of the bio", (unsigned long)ours.count);
}
// TikTok's header adds up its blocks' -height: the mod's rows go in there (not while the block measures itself).
- (double)height {
    double h = %orig;
    if (gInBioMeasure || h <= 0) return h;
    return h + [objc_getAssociatedObject(self, kCompRowsKey) doubleValue];
}
- (double)viewHeight {
    BOOL was = gInBioMeasure;
    gInBioMeasure = YES;
    double h = %orig;
    gInBioMeasure = was;
    @try {
        SEL g = NSSelectorFromString(@"getView");
        id me = (id)self;
        UIView *v = [me respondsToSelector:g] ? ((id (*)(id, SEL))objc_msgSend)(me, g) : nil;
        if (![v isKindOfClass:UIView.class]) return h;
        BOOL look = [CLDSettings.shared boolForKey:@"feature.m3Profile"] && h > 4;
        // 2.1.13 (owner's dump: the buttons vanished while the bio stayed moved down, over «TikTok Studio»): whose profile
        // it is came from the view, which is not on screen yet when TikTok measures — it often said «not yours». TikTok's
        // own page context knows it then already.
        id ctx = CLDKV(me, @"profileContext");
        id pageUser = CLDKV(ctx, @"currentPageUser");
        NSString *uid = pageUser ? [CLDRegistry.shared uidFromUser:pageUser] : nil;
        if (!uid.length) uid = CLDHeaderUID(v);
        if (!uid.length && CLDOnOwnProfileScreen(v)) uid = [CLDRegistry.shared currentUID];
        id isCur = CLDKV(ctx, @"isCurrentUser");
        BOOL mine = look && ([isCur respondsToSelector:@selector(boolValue)] ? [isCur boolValue]
                                                                              : (uid.length && [uid isEqualToString:[CLDRegistry.shared currentUID]]));
        // 2.1.15: what the screen showed it (once on screen) or the Profile tab's own screen says «yours» too
        if (look && !mine && ([objc_getAssociatedObject(v, kBioMineKey) boolValue] || CLDOnOwnProfileScreen(v))) mine = YES;
        // With a row of TikTok's own chips («TikTok Studio») the mod's go there, no room needed. Without one: a row at the
        // bio's foot (23.12: on your own profile too).
        NSInteger items = CLDRowItems(CLDKV(me, @"p_parentViewComponent"));
        NSNumber *seen = objc_getAssociatedObject(v, kBioNoRowKey);
        BOOL noRow = items == 0 || (seen ? seen.boolValue : items < 0 && !mine);
        BOOL caps = look && noRow && CLDFootChips(uid) > 0;
        objc_setAssociatedObject(v, kBioCapsKey, caps ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        // 24.12 (the owner's own profile, Saved 338110: 27 pt from the link to «Рекомендовано»): TikTok's margin under the last
        // line came off only over the mod's own row; with the chips in TikTok's row («TikTok Studio» further on) it stayed.
        BOOL tight = caps || (look && !noRow);
        objc_setAssociatedObject(v, kBioTightKey, tight ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(v, kBioUIDKey, uid, OBJC_ASSOCIATION_COPY_NONATOMIC);
        // 2.1.23: the old look's plates (recommendation, frame) at the bio's foot
        BOOL oldLook = ![CLDSettings.shared boolForKey:@"feature.m3Profile"] && h > 4;
        CGFloat plateW = (v.bounds.size.width > 100 ? v.bounds.size.width : UIScreen.mainScreen.bounds.size.width) - 32;
        CGFloat plates = oldLook ? CLDPlatesHeight(CLDPlateKinds(uid), uid, plateW) : 0;
        objc_setAssociatedObject(v, kBioPlatesKey, plates > 0 ? @(plates) : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (plates > 0 && CLDSocialRec(uid) && ![CLDPlatedUIDs() containsObject:uid]) {
            [CLDPlatedUIDs() addObject:uid];   // the recommendation is a plate here now: the profile's badge row drops it
            dispatch_async(dispatch_get_main_queue(), ^{ [NSNotificationCenter.defaultCenter postNotificationName:@"CLDSocialChanged" object:nil]; });
        }
        CGFloat joinedH = look && CLDJoinedShown(uid) ? kJoinedH : 0;
        objc_setAssociatedObject(v, kBioJoinedKey, joinedH > 0 ? @(joinedH) : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

        // 2.1.110: the music row under the date line (only once the account's music is known; until then it stays a chip)
        BOOL hasMusic = look && uid.length && CLDMusicFor(uid, nil).count > 0;   // 2.1.131: no «+ музыка» capsule
        CGFloat musicH = hasMusic ? CLDMusicRoom(joinedH) : 0;
        objc_setAssociatedObject(v, kBioMusicKey, musicH > 0 ? @(musicH) : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        // 25.12: TikTok's row has room of its own over and under it, and the row goes up into the card without it: with the date
        // or the music under the card that room came on top of the gap (39 pt from the music to the tabs, 25 without a row)
        CGFloat gap = look ? kBioGapH : 0;
        if (look && !noRow && joinedH + musicH > 0) {
            id adv = CLDKV(CLDKV(me, @"p_parentViewComponent"), @"advancedComponent");
            CGFloat pads = 0;
            for (NSString *n in @[@"topPadding", @"bottomPadding"]) {
                SEL s = NSSelectorFromString(n);
                if ([adv respondsToSelector:s]) pads += ((double (*)(id, SEL))objc_msgSend)(adv, s);
            }
            gap = MAX(0, MIN(kBioGapH, kBioGapH + 1.5 - pads));
        }
        CGFloat foot = (caps ? kCapRowH : 0) + joinedH + musicH + gap + plates;
        objc_setAssociatedObject(v, kBioRowKey, foot > 0 ? @(foot) : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(v, kBioGapKey, look ? @(gap) : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(v, kBioBtnKey, mine ? @(kBtnRowH) : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        h += foot;
        if (mine) h += kBtnRowH;
        // 2.1.14: the room a scaled font needs on top of TikTok's measure (CLDFitBio)
        CGFloat extra = foot > 0 || mine ? [objc_getAssociatedObject(v, kBioExtraKey) doubleValue] : 0;
        if (!(foot > 0 || mine)) objc_setAssociatedObject(v, kBioExtraKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CGFloat cut = tight ? [objc_getAssociatedObject(v, kBioCutKey) doubleValue] : 0;
        if (!tight) objc_setAssociatedObject(v, kBioCutKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        h += extra - cut;
        objc_setAssociatedObject(me, kCompRowsKey, @(foot + (mine ? kBtnRowH : 0) + extra - cut), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(v, kBioUsedKey, @(extra), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        NSNumber *was = objc_getAssociatedObject(v, kBioMeasuredKey);
        if (was && fabs(was.doubleValue - h) > 1.5) objc_setAssociatedObject(v, kBioBeforeKey, @(v.bounds.size.height), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(v, kBioMeasuredKey, @(h), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(v, kBioMeasuredAtKey, @(CACurrentMediaTime()), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } @catch (__unused NSException *e) {}
    return h;
}
%end
// 23.12: after signing in to another account TikTok puts its row back to its start (0); with the mod's chips it starts earlier
%hook TTKProfileAdvancedSectionView
- (void)layoutSubviews {
    %orig;
    if (!objc_getAssociatedObject(self, kRowStraightKey) || fabs(((UIScrollView *)self).contentOffset.y) <= 0.5) return;
    static const void *kTimesKey = &kTimesKey;
    NSInteger n = [objc_getAssociatedObject(self, kTimesKey) integerValue];
    if (n >= 40) return;   // whatever puts it off does it at every pass: no endless contest
    objc_setAssociatedObject(self, kTimesKey, @(n + 1), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CLDRowStraight((UIScrollView *)self);
}
- (void)setContentOffset:(CGPoint)p {   // the same without animation: a refresh of the list (not the finger, not its glide)
    UIScrollView *me = (UIScrollView *)self;
    if (objc_getAssociatedObject(self, kRowStraightKey)) p.y = 0;
    if (p.x == 0 && [objc_getAssociatedObject(self, kRowRoomKey) doubleValue] > 0 && !me.isTracking && !me.isDragging && !me.isDecelerating) p.x = -me.contentInset.left;
    %orig(p);
}
- (void)setContentOffset:(CGPoint)p animated:(BOOL)animated {
    if (objc_getAssociatedObject(self, kRowStraightKey)) p.y = 0;
    if (p.x == 0 && [objc_getAssociatedObject(self, kRowRoomKey) doubleValue] > 0) p.x = -((UIScrollView *)self).contentInset.left;
    %orig(p, animated);
}
%end
// 2.1.14: TikTok lays its bio out again by itself (a translation arriving, «…ещё»): the room for the mod's rows is kept.
%hook TTKProfileAdvancedComponent
- (double)viewHeight {
    double h = %orig;
    NSNumber *gone = objc_getAssociatedObject(self, kRowGoneKey);
    if (!gone) return h;
    NSArray *kids = CLDKV((id)self, @"childComponents");
    BOOL same = [kids isKindOfClass:NSArray.class] && (NSInteger)kids.count == gone.integerValue;
    if (same && [CLDSettings.shared boolForKey:@"feature.m3Profile"]) return 0;
    objc_setAssociatedObject(self, kRowGoneKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return h;
}
%end
%hook TTKProfileBIOSectionView
- (void)layoutSubviews {
    %orig;
    @try { CLDFitBio((UIView *)self); } @catch (__unused NSException *e) {}
}
%end
%end

%hook TTKProfileHeaderView
- (double)viewHeight {
    double h = %orig;
    @try {
        UIView *v = (UIView *)self;
        CGFloat add = 0;   // 2.1.4: capsules sit on existing lines — no extra height
        (void)v;
        objc_setAssociatedObject(self, kPlateHKey, @(add), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        h += add;
    } @catch (__unused NSException *e) {}
    return h;
}
- (void)layoutSubviews {
    %orig;
    @try { CLDLayoutPlate((UIView *)self); } @catch (__unused NSException *e) {}
}
%end

// 2.1.1 version gate: a revoked version installs none of these hooks (explicit %ctor instead of Logos auto-init).
BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    %init;
    Class bio = objc_getClass("TTKProfileBIOComponent");
    Method vh = bio ? class_getInstanceMethod(bio, @selector(viewHeight)) : NULL;
    char rt[4] = {0};
    if (vh) method_getReturnType(vh, rt, sizeof rt);
    if (vh && rt[0] == 'd') %init(BioRow);
}

#pragma mark - the order of the capsules (2.1.75)

static NSString *CLDCapName(NSString *key) {
    NSDictionary *m = @{ @"rec": CLDL(@"Рекомендовано"), @"frame": CLDL(@"Рамка"), @"tg": @"Telegram", @"music": CLDL(@"Музыка"),
                         @"since": CLDL(@"Дата в TikTok"), @"stickers": CLDL(@"Стикеры"), @"plike": CLDL(@"Оценки") };
    return m[key] ?: key;
}
@interface CLDCapsOrderVC : CLDM3List
@property (nonatomic, strong) NSMutableArray<NSString *> *keys;
@property (nonatomic, copy) NSArray<NSString *> *rest;   // placed before, not on the profile now: kept after these
@end
@implementation CLDCapsOrderVC {
    BOOL _saving;
}
// 23.12: the page of the menu's long lists in Material 3
- (NSString *)pageCaption { return CLDL(@"Под описанием профиля"); }
- (NSString *)pageBackGlyph { return @"xmark"; }
- (void)pageBack { [self cancel]; }
- (NSArray<CLDM3Round *> *)pageButtons {
    __weak CLDCapsOrderVC *ws = self;
    CLDM3Round *ok = [CLDM3Round glyph:@"checkmark" label:CLDL(@"Готово") tap:^{ [ws save]; }];
    ok.filled = YES;
    ok.enabled = !_saving;
    return @[ok];
}
- (void)busy:(BOOL)on {
    _saving = on;
    self.navigationItem.rightBarButtonItem.enabled = !on;
    [self pageChanged];
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = CLDL(@"Порядок капсул");
    self.tableView.editing = YES;
    if (self.m3) return;
    [self.tableView registerClass:UITableViewCell.class forCellReuseIdentifier:@"c"];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(save)];
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(cancel)];
}
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return (NSInteger)self.keys.count; }
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    if (self.m3) {
        UITableViewCell *m = CLDListCell(tv, UITableViewCellStyleDefault, @"c");
        m.textLabel.text = CLDCapName(self.keys[(NSUInteger)ip.row]);
        m.selectionStyle = UITableViewCellSelectionStyleNone;
        m.showsReorderControl = YES;
        return m;
    }
    UITableViewCell *c = [tv dequeueReusableCellWithIdentifier:@"c" forIndexPath:ip];
    c.textLabel.text = CLDCapName(self.keys[(NSUInteger)ip.row]);
    c.textLabel.font = [CLDTheme.shared bodyFontOfSize:16 weight:UIFontWeightMedium];
    return c;
}
- (BOOL)tableView:(UITableView *)tv canMoveRowAtIndexPath:(NSIndexPath *)ip { return YES; }
- (UITableViewCellEditingStyle)tableView:(UITableView *)tv editingStyleForRowAtIndexPath:(NSIndexPath *)ip { return UITableViewCellEditingStyleNone; }
- (BOOL)tableView:(UITableView *)tv shouldIndentWhileEditingRowAtIndexPath:(NSIndexPath *)ip { return NO; }
- (void)tableView:(UITableView *)tv moveRowAtIndexPath:(NSIndexPath *)from toIndexPath:(NSIndexPath *)to {
    NSString *k = self.keys[(NSUInteger)from.row];
    [self.keys removeObjectAtIndex:(NSUInteger)from.row];
    [self.keys insertObject:k atIndex:(NSUInteger)to.row];
    if (!self.m3) return;
    NSInteger n = (NSInteger)self.keys.count;   // the group's outer corners go with the places, not with the rows
    dispatch_async(dispatch_get_main_queue(), ^{
        for (CLDM3Cell *c in tv.visibleCells) {
            NSIndexPath *p = [tv indexPathForCell:c];
            if (p && [c isKindOfClass:CLDM3Cell.class]) [c first:p.row == 0 last:p.row + 1 == n];
        }
    });
}
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    return CLDL(@"Перетащи капсулы за полоски справа. Этот порядок видят все, у кого стоит SkyTok.");
}
- (void)cancel { [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)save {
    NSMutableArray *all = [self.keys mutableCopy];
    for (NSString *k in self.rest) if (![all containsObject:k] && all.count < 10) [all addObject:k];
    if (_saving) return;
    [self busy:YES];
    __weak CLDCapsOrderVC *ws = self;
    CLDSocialPublishMe(@{ @"caps": all }, ^(BOOL ok, NSString *msg) {
        dispatch_async(dispatch_get_main_queue(), ^{
            CLDCapsOrderVC *s = ws;
            if (!ok) {
                [s busy:NO];
                if (CLDM3Say(CLDL(@"Не сохранилось"), msg ?: CLDL(@"Попробуй позже."), CLDL(@"Понятно"))) return;
                UIAlertController *a = [UIAlertController alertControllerWithTitle:CLDL(@"Не сохранилось") message:msg ?: CLDL(@"Попробуй позже.") preferredStyle:UIAlertControllerStyleAlert];
                [a addAction:[UIAlertAction actionWithTitle:CLDL(@"Понятно") style:UIAlertActionStyleCancel handler:nil]];
                [s presentViewController:a animated:YES completion:nil];
                return;
            }
            [gCLDOwnHeader setNeedsLayout];
            [s dismissViewControllerAnimated:YES completion:nil];
        });
    });
}
@end

static void CLDCapsReorder(UIViewController *host) {
    NSMutableArray<NSString *> *keys = [NSMutableArray array];
    for (NSString *k in gCLDOwnKinds ?: @[]) { NSString *key = CLDCapKey(k); if (![keys containsObject:key]) [keys addObject:key]; }
    if (keys.count < 2) {
        [CLDInfoCard showWithIcon:[UIImage systemImageNamed:@"arrow.up.arrow.down"] tint:CLDTheme.shared.accentBright title:CLDL(@"Порядок капсул")
                             body:gCLDOwnKinds ? CLDL(@"Менять местами можно, когда в профиле две капсулы и больше.")
                                               : CLDL(@"Открой свой профиль в TikTok и зажми любую капсулу под описанием.") details:@[]];
        return;
    }
    CLDCapsOrderVC *vc = [CLDCapsOrderVC new];
    vc.keys = keys;
    NSString *me = [CLDRegistry.shared currentUID];
    vc.rest = me ? CLDCapsOrderFor(me) : nil;
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:CLDM3Paged(vc)];
    if (vc.m3) nav.navigationBarHidden = YES;
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    if (@available(iOS 15.0, *)) {
        nav.sheetPresentationController.detents = @[UISheetPresentationControllerDetent.mediumDetent, UISheetPresentationControllerDetent.largeDetent];
        nav.sheetPresentationController.prefersGrabberVisible = YES;
    }
    [host presentViewController:nav animated:YES completion:nil];
}
void CLDCapsReorderOpen(UIViewController *host) { CLDCapsReorder(host); }   // the menu's row
