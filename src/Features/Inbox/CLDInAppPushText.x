// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// 19.12 (owner, Saved 326635, 331605: «когда приходит уведомление внутри приложения, не написано что тебе отправили, там
// пусто»): TikTok's in-app banner for a new DM (AWEIMInAppPushMessageTask → TTKInAppPushMiddleTemplateView: titleLabel =
// the sender, descLabel = the message) sometimes came with the sender and nothing under it. The line is filled only when
// it is really empty once TikTok has drawn the banner: with the message's own text when the banner may show content
// (pushModel.needShowContent, TikTok's preview setting), otherwise — and for anything without text — a neutral
// «Новое сообщение». Hidden content is never shown. The log gets lengths and flags only, never the message.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CLDSafeKV.h"
#import "CLDLogger.h"
#import "CLDLoc.h"

static NSString *CLDTrimmed(NSString *s) {
    return [s isKindOfClass:NSString.class] ? [s stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] : @"";
}

// What the label shows (an inline picture — U+FFFC — counts: an emoji or a sticker drawn in the text).
static NSString *CLDShownText(id l) {
    NSString *t = nil;
    if ([l respondsToSelector:@selector(attributedText)]) t = [[(UILabel *)l attributedText] string];
    if (!t.length && [l respondsToSelector:@selector(text)]) t = [(UILabel *)l text];
    return CLDTrimmed(t);
}

// 19.12, 2.1.168 (owner: «в уведомлениях TikTok просто не видно, что тебе отправили, там только ник»; his log: «title 9, line 0
// → neutral line, content allowed 1»): the message's attributedContent is made lazily and was still empty when the banner
// came. The text is read from the message itself then — its attributed content made on the spot (only through a method
// that returns it), else the «text» of its content — and from the newest of the banner's messages. A message TikTok
// hides (isContentHidden) or a banner without preview stays «Новое сообщение».
static BOOL CLDFlag(id o, NSString *k) {
    id v = CLDSafeKV(o, k);
    return [v respondsToSelector:@selector(boolValue)] && [v boolValue];
}
static NSString *CLDMessageText(id msg) {
    if (!msg || CLDFlag(msg, @"isContentHidden")) return @"";
    NSAttributedString *a = CLDSafeKV(msg, @"attributedContent");
    if (![a isKindOfClass:NSAttributedString.class] || !CLDTrimmed(a.string).length) {
        SEL calc = NSSelectorFromString(@"calculateAttributedContent");
        Method m = class_getInstanceMethod(object_getClass(msg), calc);
        const char *enc = m ? method_getTypeEncoding(m) : NULL;
        if (enc && enc[0] == '@') {   // only a method that hands the text back is asked
            id r = nil;
            @try { r = ((id (*)(id, SEL))objc_msgSend)(msg, calc); } @catch (__unused NSException *e) { r = nil; }
            if ([r isKindOfClass:NSAttributedString.class]) a = r;
        }
    }
    NSString *s = [a isKindOfClass:NSAttributedString.class] ? a.string : nil;
    if (!CLDTrimmed(s).length) {
        NSDictionary *d = CLDSafeKV(msg, @"fullContentDict");
        if ([d isKindOfClass:NSDictionary.class])
            for (NSString *k in @[@"text", @"content", @"desc"]) if ([d[k] isKindOfClass:NSString.class] && CLDTrimmed(d[k]).length) { s = d[k]; break; }
    }
    s = [s stringByReplacingOccurrencesOfString:@"\uFFFC" withString:@""];
    return CLDTrimmed(s);
}
static NSString *CLDPushLine(id model, BOOL *fromMessage) {
    *fromMessage = NO;
    if (CLDFlag(model, @"needShowContent")) {
        NSMutableArray *msgs = [NSMutableArray array];
        id m = CLDSafeKV(model, @"message");
        if (m) [msgs addObject:m];
        NSArray *more = CLDSafeKV(model, @"messages");
        if ([more isKindOfClass:NSArray.class]) for (id x in more.reverseObjectEnumerator) if (x != m) [msgs addObject:x];
        for (id x in msgs) {
            NSString *t = CLDMessageText(x);
            if (t.length) { *fromMessage = YES; return t; }
        }
    }
    return CLDL(@"Новое сообщение");
}

static void CLDFixPushIn(UIView *root, id task) {
    static Class tplCls;
    if (!tplCls) tplCls = NSClassFromString(@"TTKInAppPushMiddleTemplateView");
    if (![root isKindOfClass:UIView.class] || !tplCls) return;
    id model = CLDSafeKV(task, @"pushModel");
    // A message banner only: no message (activity status and the like) or a change of an old one (a reaction) is left as is.
    id change = CLDSafeKV(model, @"isPropertyChangeMessage");
    if (!model || !CLDSafeKV(model, @"message") || ([change respondsToSelector:@selector(boolValue)] && [change boolValue])) return;
    NSMutableArray<UIView *> *level = [NSMutableArray arrayWithObject:root];
    for (int d = 0; d < 10 && level.count; d++) {
        NSMutableArray *next = [NSMutableArray array];
        for (UIView *v in level) {
            if (![v isKindOfClass:tplCls]) { [next addObjectsFromArray:v.subviews]; continue; }
            UILabel *title = CLDSafeKV(v, @"titleLabel"), *desc = CLDSafeKV(v, @"descLabel");
            if (![desc isKindOfClass:UILabel.class] || ![title isKindOfClass:UILabel.class]) continue;
            NSString *t = CLDShownText(title), *dsc = CLDShownText(desc);
            BOOL filled = NO, fromMessage = NO;
            if (t.length && !dsc.length) {
                desc.text = CLDPushLine(model, &fromMessage);
                if (desc.hidden) desc.hidden = NO;   // a stack view lays it out again
                [v setNeedsLayout];
                filled = YES;
            }
            static int logged;
            if (logged < 4 && (filled || logged < 1)) {
                logged++;
                id show = CLDSafeKV(model, @"needShowContent");
                CLDLog(@"in-app push: title %lu, line %lu%@, content allowed %d", (unsigned long)t.length, (unsigned long)dsc.length,
                       filled ? (fromMessage ? @" → filled from the message" : @" → neutral line") : @"",
                       [show respondsToSelector:@selector(boolValue)] ? [show boolValue] : -1);
            }
        }
        level = next;
    }
}

static void CLDFixPushSoon(id task, id arg) {
    UIView *root = [arg isKindOfClass:UIView.class] ? arg : CLDSafeKV(task, @"contentView");
    if (![root isKindOfClass:UIView.class]) return;
    CLDFixPushIn(root, task);
    __weak UIView *wr = root;
    __weak id wt = task;
    dispatch_async(dispatch_get_main_queue(), ^{
        @try { if (wr && wt) CLDFixPushIn(wr, wt); } @catch (__unused NSException *e) {}
    });
}

%hook AWEIMInAppPushMessageTask
- (void)containerViewWillShow:(id)container {
    %orig;
    @try { CLDFixPushSoon(self, container); } @catch (__unused NSException *e) {}
}
- (void)containerViewDidShow:(id)container {
    %orig;
    @try { CLDFixPushSoon(self, container); } @catch (__unused NSException *e) {}
}
- (void)updateContent {
    %orig;
    @try { CLDFixPushSoon(self, nil); } @catch (__unused NSException *e) {}
}
%end

BOOL CLDModDisabled(void);
%ctor {
    if (CLDModDisabled()) return;
    %init;
}
