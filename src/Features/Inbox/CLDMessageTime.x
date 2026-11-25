// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// «Точное время сообщений» (chat.exactTime, 2.1.17, owner: «добавь функцию, которая в лс отображает точное время сообщений»,
// photo: «23:01:45» under each message). Every message in a chat gets its time to the second under it, on its own side.
// TikTok measures a message's row in -[AWEIMMessageBaseCellView calculateCellHeight]: the row is made one line taller
// there, and the time sits in that line, so nothing overlaps the next message.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CLDSettings.h"
#import "CLDSafeKV.h"

static const CGFloat kTimeLine = 16;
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
            l.font = [UIFont monospacedDigitSystemFontOfSize:11 weight:UIFontWeightMedium];
            l.textColor = UIColor.secondaryLabelColor;
            objc_setAssociatedObject(me, kTimeKey, l, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (l.superview != me) [me addSubview:l];
        l.hidden = NO;
        l.text = CLDTimeText(t);
        // the message's own side: where its content lies in the row
        CGRect content = CGRectNull;
        for (UIView *v in me.subviews) {
            if (v == l || v.hidden || v.alpha < 0.05 || v.bounds.size.width < 8 || v.bounds.size.height < 8) continue;
            if (v.bounds.size.width >= me.bounds.size.width - 2) continue;   // a row-wide background
            content = CGRectUnion(content, v.frame);
        }
        CGSize ts = [l sizeThatFits:CGSizeMake(200, kTimeLine)];
        CGFloat W = me.bounds.size.width, y = me.bounds.size.height - kTimeLine + 1;
        BOOL right = !CGRectIsNull(content) && CGRectGetMidX(content) > W / 2;
        CGFloat x = CGRectIsNull(content) ? 16 : right ? CGRectGetMaxX(content) - ts.width - 4 : CGRectGetMinX(content) + 4;
        l.frame = CGRectMake(MAX(4, MIN(W - ts.width - 4, x)), y, ts.width, kTimeLine - 2);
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
