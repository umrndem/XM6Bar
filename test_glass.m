// Optional local visual test with synthetic data and backdrop. No radio access.
#define XM6_TEST_PANEL
#import "panel.h"
#import "glass.h"
#include <assert.h>
@interface Backdrop : NSView
@end
@implementation Backdrop
- (void)drawRect:(NSRect)r {
    (void)r;
    NSGradient *g=[[NSGradient alloc] initWithStartingColor:[NSColor colorWithSRGBRed:.12 green:.17 blue:.55 alpha:1]
        endingColor:[NSColor colorWithSRGBRed:.3 green:.81 blue:.83 alpha:1]];
    [g drawInRect:self.bounds angle:35];
    [NSColor.systemPurpleColor setFill]; [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(-90,300,290,400)] fill];
}
@end
int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
        WearPanel *ui=[WearPanel new];
        Detail data=emptyDetail();
        data.finish=1; data.percent=87; data.charge=0; data.mode=Ambient; data.voice=1; data.level=11;
        data.pause=1; data.volume=14; data.eq=0x30; data.modes=(AudioModes){.chat=0,.bgm=0,.room=0,.cinema=0,.bgmAvailable=1};
        [ui refresh:Worn detail:data since:now()-288 at:NSDate.date];
        NSRect screen=NSScreen.mainScreen.visibleFrame;
        NSWindow *bg=[[NSWindow alloc] initWithContentRect:NSMakeRect(NSMaxX(screen)-412,NSMaxY(screen)-660,400,650) styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
        bg.contentView=[[Backdrop alloc] initWithFrame:bg.contentView.bounds];
        bg.level=NSFloatingWindowLevel;
        NSView *anchor=[[NSView alloc] initWithFrame:NSMakeRect(187,634,26,16)];
        [bg.contentView addSubview:anchor];
        NSSize expected=ui.view.frame.size;
        XM6Window *window=[[XM6Window alloc] initWithPanel:ui];
        ui.sizeChanged=^(NSSize size){ [window fitContentSize:size]; };
        if(@available(macOS 26.0,*)) assert([window.contentView isKindOfClass:NSGlassEffectView.class]);
        [bg orderFrontRegardless];
        [window present:anchor];
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.42]];
        printf("panel: %s, key %d, visible %d, %.0fx%.0f. Body %.0fx%.0f\n",NSStringFromClass(window.contentView.class).UTF8String,window.keyWindow,window.visible,window.frame.size.width,window.frame.size.height,ui.view.frame.size.width,ui.view.frame.size.height);
        assert(window.visible && ui.view.window==window && NSEqualSizes(ui.view.frame.size,expected) && NSContainsRect(screen,window.frame));
        if(getenv("XM6_CAPTURE_PREVIEW")) {
            NSRect r=window.frame;
            NSString *rect=[NSString stringWithFormat:@"-R%.0f,%.0f,%.0f,%.0f",r.origin.x, NSMaxY(NSScreen.screens.firstObject.frame)-NSMaxY(r),r.size.width,r.size.height];
            if(NSContainsRect(bg.frame,r)) {
                NSTask *task=[NSTask new]; task.executableURL=[NSURL fileURLWithPath:@"/usr/sbin/screencapture"];
                task.arguments=@[@"-x",rect,@"build/glass.png"];
                [task launchAndReturnError:NULL]; [task waitUntilExit];
            }
        }
        [window cancelOperation:nil]; [bg orderOut:nil];
        assert(!window.visible);
        puts("PASS panel presentation and dismissal");
    }
    return 0;
}
