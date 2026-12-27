// Exercise the real AppKit view hierarchy without ordering a window on screen,
// creating a menu extra, or interacting with the keyboard or Bluetooth.
#import "glass.h"
#include <assert.h>

@interface TestPanel : XM6Window
@property BOOL ordered;
@property BOOL focused;
@property BOOL animate;
@end
@implementation TestPanel
- (void)makeKeyAndOrderFront:(id)sender { (void)sender; _ordered=YES; _focused=YES; }
- (void)orderOut:(id)sender { (void)sender; _ordered=NO; _focused=NO; }
- (BOOL)isVisible { return _ordered; }
- (BOOL)motionEnabled { return _animate; }
- (BOOL)isKeyWindow { return _focused; }
@end

static void runDeferred(void) {
    [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.025]];
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyProhibited];
        NSSize normal=NSMakeSize(364,516),small=NSMakeSize(364,355);
        NSRect space=NSMakeRect(-1600,94,1520,876);
        for(int i=0;i<=1600;i+=20) {
            NSRect button=NSMakeRect(-1600+i,970,90,24);
            NSRect pos=xm6PanelFrame(button,space,normal);
            NSRect tight=xm6PanelFrame(button,space,small);
            assert(NSContainsRect(space,pos) && NSContainsRect(space,tight));
            assert(NSMaxY(pos)==965 && NSMaxY(tight)==965);
            assert(NSEqualSizes(pos.size,normal));
            assert(NSMinX(pos)>=NSMinX(space)+8 && NSMaxX(pos)<=NSMaxX(space)-8);
        }
        puts("PASS panel alignment on secondary displays and Dock boundaries");
        NSRect visible=NSScreen.mainScreen.visibleFrame;
        NSWindow *host=[[NSWindow alloc] initWithContentRect:NSMakeRect(NSMidX(visible)-60,NSMaxY(visible)-30,120,24)
            styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
        NSView *button=[[NSView alloc] initWithFrame:host.contentView.bounds];
        [host.contentView addSubview:button];
        NSViewController *controller=[NSViewController new];
        NSView *body=[[NSView alloc] initWithFrame:(NSRect){NSZeroPoint,normal}];
        controller.view=body;
        TestPanel *panel=[[TestPanel alloc] initWithPanel:controller];
        assert(!panel.hasShadow && !panel.opaque && panel.backgroundColor.alphaComponent==0);
        if(@available(macOS 26.0,*)) {
            assert([panel.contentView isKindOfClass:NSGlassEffectView.class]);
            assert([body isDescendantOf:((NSGlassEffectView *)panel.contentView).contentView]);
        }
        __block int opens=0,closes=0;
        panel.visibility=^(BOOL visible){ if(visible) opens++; else closes++; };
        [panel present:[NSView new]];
        assert(!panel.isShown && opens==0);
        [panel fitContentSize:small];
        [panel present:button];
        [panel present:button];
        assert(opens==1 && !closes && panel.isShown);
        assert(NSEqualSizes(panel.frame.size,small));
        CGFloat top=NSMaxY(panel.frame);
        [body setFrameSize:normal];
        [panel fitContentSize:normal];
        assert(NSMaxY(panel.frame)==top && NSEqualSizes(body.frame.size,normal));
        NSSize huge=NSMakeSize(364,NSHeight(visible)+50);
        [panel fitContentSize:huge];
        [panel.contentView layoutSubtreeIfNeeded];
        assert(body.enclosingScrollView && body.enclosingScrollView.hasVerticalScroller);
        assert(NSContainsRect(visible,panel.frame) && NSEqualSizes(body.frame.size,huge));
        [panel fitContentSize:small];
        [panel.contentView layoutSubtreeIfNeeded];
        assert(!body.enclosingScrollView && body.window==panel && NSEqualSizes(body.frame.size,small));
        CGFloat x=NSMinX(panel.frame);
        [button setFrameOrigin:NSMakePoint(40,0)];
        [NSNotificationCenter.defaultCenter postNotificationName:NSWindowDidResizeNotification object:host];
        assert(NSMinX(panel.frame)==x+40);
        puts("PASS native glass, dynamic size, anchor changes and short-display scrolling");
        NSNotification *resigned=[NSNotification notificationWithName:NSWindowDidResignKeyNotification object:panel];
        __block BOOL escapeHandled=NO;
        panel.handleEscape=^BOOL{ escapeHandled=YES; return YES; };
        [panel cancelOperation:nil];
        assert(escapeHandled && panel.shown && closes==0);
        panel.handleEscape=nil;
        NSMenu *menu=[[NSMenu alloc] initWithTitle:@"Test"];
        [NSNotificationCenter.defaultCenter postNotificationName:NSMenuDidBeginTrackingNotification object:menu];
        panel.focused=NO;
        [panel windowDidResignKey:resigned];
        runDeferred();
        assert(panel.shown);
        panel.focused=YES;
        [NSNotificationCenter.defaultCenter postNotificationName:NSMenuDidEndTrackingNotification object:menu];
        runDeferred();
        assert(panel.shown && closes==0);
        panel.focused=NO;
        [panel windowDidResignKey:resigned];
        [panel cancelOperation:nil];
        [panel close];
        [panel present:button];
        panel.focused=NO;
        runDeferred();
        assert(panel.shown && opens==2 && closes==1);
        [panel windowDidResignKey:resigned];
        runDeferred();
        assert(!panel.shown && closes==2);
        [panel present:button];
        [NSNotificationCenter.defaultCenter postNotificationName:NSMenuDidBeginTrackingNotification object:menu];
        panel.focused=NO;
        [panel windowDidResignKey:resigned];
        [NSNotificationCenter.defaultCenter postNotificationName:NSMenuDidEndTrackingNotification object:menu];
        runDeferred();
        assert(!panel.shown && !panel.anchor && opens==3 && closes==3);
        [panel present:button];
        [panel leaveScreen:nil];
        assert(!panel.shown && !panel.anchor && opens==4 && closes==4);
        NSRect final=panel.frame;
        [button setFrameOrigin:NSZeroPoint];
        [NSNotificationCenter.defaultCenter postNotificationName:NSWindowDidResizeNotification object:host];
        assert(NSEqualRects(final,panel.frame));
        puts("PASS menu focus, Escape, outside dismissal, stale callbacks and observer cleanup");
        assert(panel.animationBehavior==NSWindowAnimationBehaviorNone);
        panel.animate=YES;
        [panel fitContentSize:small];
        [panel present:button];
        assert(panel.shown);
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.3]];
        assert(panel.alphaValue==1 && NSMaxY(panel.frame)==top);
        [panel fitContentSize:normal];
        runDeferred();
        assert(NSEqualSizes(body.frame.size,normal) && NSMaxY(panel.frame)==top);
        assert(NSMinY(body.frame)==0);
        [panel fitContentSize:small];
        [panel fitContentSize:small];
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.3]];
        assert(NSEqualSizes(body.frame.size,small) && NSEqualSizes(panel.frame.size,small));
        assert(NSMaxY(panel.frame)==top);
        [panel fitContentSize:normal];
        runDeferred();
        [panel close];
        assert(!panel.shown && panel.animationBehavior==NSWindowAnimationBehaviorUtilityWindow);
        [panel fitContentSize:small];
        [panel present:button];
        [panel close];
        [panel present:button];
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.3]];
        assert(panel.shown && panel.alphaValue==1 && NSEqualSizes(panel.frame.size,small));
        assert(NSMaxY(panel.frame)==top && NSEqualSizes(body.frame.size,small));
        [panel fitContentSize:normal];
        panel.animate=NO;
        [panel motionChanged:nil];
        assert(NSEqualSizes(panel.frame.size,normal) && panel.alphaValue==1);
        [panel close];
        assert(opens==closes);
        puts("PASS animated reveal, anchored resize, interruption, reopen and Reduce Motion");
    }
    return 0;
}
