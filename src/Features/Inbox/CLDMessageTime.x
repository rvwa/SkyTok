// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// «Точное время сообщений» (chat.exactTime, 2.1.17, owner: «добавь функцию, которая в лс отображает точное время сообщений»,
// photo: «23:01:45» under each message). Every message in a chat gets its time to the second under it, on its own side.
// TikTok measures a message's row in -[AWEIMMessageBaseCellView calculateCellHeight]: the row is made one line taller
// there, and the time sits in that line, so nothing overlaps the next message.
// 2.1.20 (owner: «в чатах время сообщений съезжает, скопируй с маргиТ»): placed as the reference does it — in the room
// added under the message itself (20 pt), right under the bubble: an incoming one from the bubble's left edge (not the
// avatar's), your own at the bubble's right edge. 11 pt, 65 %, white on a dark chat and near-black on a light one.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDSettings.h"
#import "CLDSafeKV.h"

static const CGFloat kTimeLine = 20;
static const void *kTimeKey = &kTimeKey;

static BOOL CLDTimeOn(void) { return [CLDSettings.shared boolForKey:@"chat.exactTime"]; }

// The message's time in seconds since 1970 (TikTok keeps it in seconds or in milliseconds), 0 when it has none.
static NSTimeInterval CLDMessageTime(id msg) {
    if (!msg) return 0;
    for (NSString *k in @[@"createTimeInterval", @"createTime", @"serverCreateTime", @"timestamp"]) {
        id v = CLDSafeKV(msg, k);
        double t = [v respondsToSelector:@selector(doubleValue)] ? [v doubleValue] : 0;
        if (t > 1e15) t /= 1e6;        // microseconds
        else if (t > 1e12) t /= 1e3;   // milliseconds
        if (t > 1e9) return t;
    }
    return 0;
}

static NSString *CLDTimeText(NSTimeInterval t) {
    static NSDateFormatter *f;
    if (!f) { f = [NSDateFormatter new]; f.dateFormat = @"HH:mm:ss"; }
    return [f stringFromDate:[NSDate dateWithTimeIntervalSince1970:t]];
}

// The message's bubble in the row: TikTok's «…Bubble…» view if there is one (the biggest), else the biggest box that is
// neither the row's own width nor an avatar-sized square.
static CGRect CLDBubbleIn(UIView *row, UIView *skip) {
    CGFloat W = row.bounds.size.width;
    CGRect named = CGRectNull, any = CGRectNull;
    CGFloat namedArea = 0, anyArea = 0;
    NSMutableArray<UIView *> *level = [NSMutableArray arrayWithArray:row.subviews];
    for (int d = 0; d < 5 && level.count; d++) {
        NSMutableArray *next = [NSMutableArray array];
        for (UIView *v in level) {
            if (v == skip || v.hidden || v.alpha < 0.05) continue;
            CGSize z = v.bounds.size;
            if (z.width < 24 || z.height < 18) { [next addObjectsFromArray:v.subviews]; continue; }
            CGRect f = [v convertRect:v.bounds toView:row];
            BOOL wide = f.size.width >= W - 2;
            BOOL avatarish = fabs(z.width - z.height) < 2 && z.width <= 56;
            CGFloat area = z.width * z.height;
            if (!wide && [NSStringFromClass(v.class) containsString:@"Bubble"] && area > namedArea) { namedArea = area; named = f; }
            if (!wide && !avatarish && d <= 2 && area > anyArea) { anyArea = area; any = f; }
            [next addObjectsFromArray:v.subviews];
        }
        level = next;
    }
    return !CGRectIsNull(named) ? named : any;
}

static BOOL gTaller;   // the row height hook is in: there is a line for the time under the message
%group TimeHeight
%hook AWEIMMessageBaseCellView
- (CGFloat)calculateCellHeight {
    CGFloat h = %orig;
    if (!CLDTimeOn() || h <= 0) return h;
    id msg = CLDSafeKV(self, @"message");
    return CLDMessageTime(msg) > 0 ? h + kTimeLine : h;
}
%end
%end

%hook AWEIMMessageBaseCellView
- (void)layoutSubviews {
    %orig;
    @try {
        UIView *me = (UIView *)self;
        UILabel *l = objc_getAssociatedObject(me, kTimeKey);
        NSTimeInterval t = CLDTimeOn() && gTaller ? CLDMessageTime(CLDSafeKV(self, @"message")) : 0;
        if (t <= 0) { l.hidden = YES; return; }
        if (!l) {
            l = [UILabel new];
            l.userInteractionEnabled = NO;
            l.font = [UIFont monospacedDigitSystemFontOfSize:11 weight:UIFontWeightRegular];
            objc_setAssociatedObject(me, kTimeKey, l, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (l.superview != me) [me addSubview:l];
        l.hidden = NO;
        l.text = CLDTimeText(t);
        BOOL dark = me.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
        l.textColor = dark ? UIColor.whiteColor : [UIColor colorWithRed:0x16 / 255.0 green:0x18 / 255.0 blue:0x23 / 255.0 alpha:1];
        l.alpha = 0.65;
        CGFloat W = me.bounds.size.width, H = me.bounds.size.height;
        CGRect bubble = CLDBubbleIn(me, l);
        CGSize ts = [l sizeThatFits:CGSizeMake(200, kTimeLine)];
        BOOL right = !CGRectIsNull(bubble) && CGRectGetMidX(bubble) > W / 2;
        // 2.1.28 (owner: «время сообщений полностью как у эталона, то же место»): its place exactly — an incoming message's time
        // starts at the message's own left edge, an outgoing one's ends at its right edge, and it sits at the bottom of the
        // 20 pt strip added under the message.
        CGFloat x = CGRectIsNull(bubble) ? 16 : right ? CGRectGetMaxX(bubble) - ts.width : CGRectGetMinX(bubble);
        CGFloat y = CGRectIsNull(bubble) ? H - ts.height : CGRectGetMaxY(bubble) + kTimeLine - ts.height;
        y = MIN(y, H - ts.height - 1);
        l.frame = CGRectMake(MAX(4, MIN(W - ts.width - 4, x)), round(y), ts.width, ts.height);
        [me bringSubviewToFront:l];
    } @catch (__unused NSException *e) {}
}
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    Class c = objc_getClass("AWEIMMessageBaseCellView");
    if (!c) return;
    %init;
    // only when TikTok measures the row with a double, as written against (else no room, and no time)
    Method m = class_getInstanceMethod(c, @selector(calculateCellHeight));
    char rt[4] = {0};
    if (m) method_getReturnType(m, rt, sizeof rt);
    if (m && rt[0] == 'd' && method_getNumberOfArguments(m) == 2) { %init(TimeHeight); gTaller = YES; }
}
