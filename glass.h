#pragma once
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>

// Coordinates are in screen points. A second display can have negative origins.
// Keep a small gap beneath the menu bar and leave the Dock unobstructed.
static NSRect xm6PanelFrame(NSRect anchor, NSRect available, NSSize size) {
    CGFloat top=MIN(NSMaxY(available),NSMinY(anchor))-5;
    CGFloat left=NSMinX(available)+8, bottom=NSMinY(available)+6;
    CGFloat width=MIN(size.width,MAX(1,NSWidth(available)-16));
    CGFloat height=MIN(size.height,MAX(1,top-bottom));
    CGFloat x=MIN(NSMaxX(available)-width-8,MAX(left,floor(NSMidX(anchor)-width/2)));
    return NSMakeRect(x,top-height,width,height);
}

// Let AppKit resize the glass without resizing the controller at every
// intermediate step. Its layout is computed once at the destination size.
@interface XM6Viewport : NSView
@end
@implementation XM6Viewport
- (BOOL)isFlipped { return YES; }
@end

// A clear, nonactivating status panel lets the system material sample the
// desktop directly. No opaque popover chrome, tint simulation or nested glass.
@interface XM6Window : NSPanel <NSWindowDelegate>
@property(nonatomic,weak) NSView *anchor;
@property(nonatomic,readonly,getter=isShown) BOOL shown;
@property(nonatomic,copy) void (^visibility)(BOOL);
@property(nonatomic,copy) BOOL (^handleEscape)(void);
- (instancetype)initWithPanel:(NSViewController *)controller;
- (void)present:(NSView *)anchor;
- (void)fitContentSize:(NSSize)size;
@end
@implementation XM6Window {
    NSView *_body;
    XM6Viewport *_viewport;
    NSRect _destination;
    __weak NSWindow *_host;
    NSSize _preferred;
    NSScrollView *_scroll;
    NSUInteger _presentation, _tracking;
}
- (instancetype)initWithPanel:(NSViewController *)controller {
    NSView *body=controller.view;
    self=[super initWithContentRect:body.bounds styleMask:NSWindowStyleMaskBorderless|NSWindowStyleMaskNonactivatingPanel backing:NSBackingStoreBuffered defer:NO];
    if(!self) return nil;
    _body=body;
    _preferred=body.bounds.size;
    _destination=self.frame;
    _viewport=[[XM6Viewport alloc] initWithFrame:body.bounds];
    _viewport.autoresizingMask=NSViewWidthSizable|NSViewHeightSizable;
    _viewport.autoresizesSubviews=NO;
#if __MAC_OS_X_VERSION_MAX_ALLOWED >= 140000
    _viewport.clipsToBounds=YES;
#endif
    [_viewport addSubview:body];
    self.opaque=NO;
    self.backgroundColor=NSColor.clearColor;
    self.hasShadow=NO;
    self.releasedWhenClosed=NO;
    self.level=NSPopUpMenuWindowLevel;
    self.hidesOnDeactivate=NO;
    self.title=@"XM6 Bar";
    self.collectionBehavior=NSWindowCollectionBehaviorMoveToActiveSpace|NSWindowCollectionBehaviorFullScreenAuxiliary|NSWindowCollectionBehaviorTransient;
    self.delegate=self;
#if __MAC_OS_X_VERSION_MAX_ALLOWED >= 260000
    if(@available(macOS 26.0,*)) {
        NSGlassEffectView *surface=[[NSGlassEffectView alloc] initWithFrame:body.bounds];
        surface.style=NSGlassEffectViewStyleRegular;
        surface.cornerRadius=28;
#if __MAC_OS_X_VERSION_MAX_ALLOWED >= 270000
        if(@available(macOS 27.0,*)) surface.effectIsInteractive=YES;
#endif
        surface.contentView=_viewport;
        self.contentView=surface;
    } else
#endif
    {
        NSVisualEffectView *surface=[[NSVisualEffectView alloc] initWithFrame:body.bounds];
        surface.material=NSVisualEffectMaterialPopover;
        surface.blendingMode=NSVisualEffectBlendingModeBehindWindow;
        surface.state=NSVisualEffectStateActive;
        surface.wantsLayer=YES;
        surface.layer.cornerRadius=21;
        surface.layer.masksToBounds=YES;
        [surface addSubview:_viewport]; self.contentView=surface;
    }
    return self;
}
- (BOOL)canBecomeKeyWindow { return YES; }
- (BOOL)isShown { return self.visible; }
- (NSRect)buttonFrame {
    NSView *anchor=self.anchor;
    return [anchor.window convertRectToScreen:[anchor convertRect:anchor.bounds toView:nil]];
}
- (BOOL)motionEnabled {
    return !NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion;
}
// A zero-duration animation on the same proxy also cancels a previous one.
// A direct setFrame alone would let old interpolation continue after reopening.
- (void)moveTo:(NSRect)rect duration:(NSTimeInterval)duration reveal:(BOOL)reveal {
    _destination=rect;
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *context) {
        context.duration=duration;
        context.timingFunction=[CAMediaTimingFunction functionWithControlPoints:.22 :.88 :.28 :1];
        [[self animator] setFrame:rect display:self.visible];
        if(reveal) [[self animator] setAlphaValue:1];
    } completionHandler:nil];
}
- (void)fitContentSize:(NSSize)size {
    if(size.width<=0 || size.height<=0) return;
    _preferred=size;
    NSRect rect=self.frame;
    rect.origin.y+=NSHeight(rect)-size.height;
    rect.size=size;
    NSWindow *host=self.anchor.window;
    if(host) {
        NSScreen *screen=host.screen ?: NSScreen.mainScreen;
        rect=xm6PanelFrame(self.buttonFrame,screen.visibleFrame,size);
    }
    BOOL limited=!NSEqualSizes(rect.size,size);
    if(!NSEqualRects(_destination,rect)) {
        BOOL resize=self.visible && !_scroll && !limited && [self motionEnabled] &&
                    !NSEqualSizes(rect.size,_destination.size);
        if(self.visible) [self moveTo:rect duration:resize ? .20 : 0 reveal:NO];
        else { _destination=rect; [self setFrame:rect display:NO]; }
    }
    // On a short display keep all controls reachable at their native size.
    if(limited!=(_scroll!=nil)) {
        if(_scroll) _scroll.documentView=nil;
        [(_scroll ?: _body) removeFromSuperview];
        _scroll=nil;
        if(limited) {
            _scroll=[[NSScrollView alloc] initWithFrame:self.contentView.bounds];
            _scroll.drawsBackground=NO;
            _scroll.borderType=NSNoBorder;
            _scroll.scrollerStyle=NSScrollerStyleOverlay;
            _scroll.autohidesScrollers=YES;
            _scroll.documentView=_body;
        }
        [_viewport addSubview:_scroll ?: _body];
    }
    if(_scroll) {
        _scroll.frame=self.contentView.bounds;
        _scroll.hasVerticalScroller=NSHeight(rect)<size.height;
        _scroll.hasHorizontalScroller=NSWidth(rect)<size.width;
    }
    if(!NSEqualSizes(_body.frame.size,size)) [_body setFrameSize:size];
}
- (void)motionChanged:(NSNotification *)note {
    (void)note;
    if(self.visible && ![self motionEnabled]) [self moveTo:_destination duration:0 reveal:YES];
}
- (void)anchorChanged:(NSNotification *)note {
    (void)note;
    if(!_host || self.anchor.window!=_host) { [self close]; return; }
    [self fitContentSize:_preferred];
}
- (void)leaveScreen:(NSNotification *)note { (void)note; [self close]; }
- (void)menuOpened:(NSNotification *)note { (void)note; _tracking++; }
- (void)menuClosed:(NSNotification *)note {
    (void)note;
    if(_tracking && --_tracking==0 && !self.keyWindow) [self checkFocus];
}
- (void)observeAnchor:(BOOL)active {
    // Scope observation to one presentation. No global input monitor is needed.
    NSNotificationCenter *center=NSNotificationCenter.defaultCenter;
    NSNotificationCenter *workspace=NSWorkspace.sharedWorkspace.notificationCenter;
    for(NSString *name in @[NSWindowDidMoveNotification,NSWindowDidResizeNotification,NSWindowDidChangeScreenNotification]) {
        if(active) [center addObserver:self selector:@selector(anchorChanged:) name:name object:_host];
        else [center removeObserver:self name:name object:_host];
    }
    for(NSString *name in @[NSWorkspaceActiveSpaceDidChangeNotification,NSWorkspaceWillSleepNotification]) {
        if(active) [workspace addObserver:self selector:@selector(leaveScreen:) name:name object:nil];
        else [workspace removeObserver:self name:name object:nil];
    }
    if(active) {
        [workspace addObserver:self selector:@selector(motionChanged:) name:NSWorkspaceAccessibilityDisplayOptionsDidChangeNotification object:nil];
        [center addObserver:self selector:@selector(leaveScreen:) name:NSWindowWillCloseNotification object:_host];
        [center addObserver:self selector:@selector(anchorChanged:) name:NSViewFrameDidChangeNotification object:_anchor];
        [center addObserver:self selector:@selector(anchorChanged:) name:NSApplicationDidChangeScreenParametersNotification object:nil];
        [center addObserver:self selector:@selector(menuOpened:) name:NSMenuDidBeginTrackingNotification object:nil];
        [center addObserver:self selector:@selector(menuClosed:) name:NSMenuDidEndTrackingNotification object:nil];
    } else {
        [workspace removeObserver:self name:NSWorkspaceAccessibilityDisplayOptionsDidChangeNotification object:nil];
        [center removeObserver:self name:NSWindowWillCloseNotification object:_host];
        [center removeObserver:self name:NSViewFrameDidChangeNotification object:_anchor];
        [center removeObserver:self name:NSApplicationDidChangeScreenParametersNotification object:nil];
        [center removeObserver:self name:NSMenuDidBeginTrackingNotification object:nil];
        [center removeObserver:self name:NSMenuDidEndTrackingNotification object:nil];
    }
}
- (void)present:(NSView *)anchor {
    if(!anchor.window) return;
    if(self.visible && anchor==self.anchor) { [self fitContentSize:_preferred]; return; }
    [self close];
    _anchor=anchor;
    _host=anchor.window;
    _presentation++;
    [self fitContentSize:_preferred];
    if(_scroll) [_body scrollPoint:NSZeroPoint];
    self.animationBehavior=NSWindowAnimationBehaviorNone;
    BOOL reveal=[self motionEnabled];
    if(reveal) {
        self.alphaValue=0;
        [self setFrame:NSOffsetRect(_destination,0,5) display:NO];
    }
    [self makeKeyAndOrderFront:nil];
    if(reveal) [self moveTo:_destination duration:.18 reveal:YES];
    [self observeAnchor:YES];
    if(self.visibility) self.visibility(YES);
}
- (void)close {
    if(!self.visible && !_anchor) return;
    _presentation++;
    [self observeAnchor:NO];
    _tracking=0;
    _anchor=nil;
    _host=nil;
    // AppKit performs the utility-panel dismissal after retiring the window
    // from hit testing, so rapid reopens never race a delayed orderOut.
    self.animationBehavior=[self motionEnabled] ? NSWindowAnimationBehaviorUtilityWindow : NSWindowAnimationBehaviorNone;
    [self orderOut:nil];
    [self moveTo:_destination duration:0 reveal:YES];
    if(self.visibility) self.visibility(NO);
}
- (void)cancelOperation:(id)sender {
    (void)sender;
    if(!self.handleEscape || !self.handleEscape()) [self close];
}
- (void)windowDidResignKey:(NSNotification *)notification {
    (void)notification;
    [self checkFocus];
}
- (void)checkFocus {
    if(_tracking || !self.visible) return;
    NSUInteger presentation=_presentation;
    dispatch_async(dispatch_get_main_queue(),^{
        if(presentation!=self->_presentation || self->_tracking || self.keyWindow || !self.visible) return;
        // The status item's own mouse-up action closes it when toggled.
        if(self.anchor && (NSEvent.pressedMouseButtons&3) && NSPointInRect(NSEvent.mouseLocation,self.buttonFrame)) return;
        [self close];
    });
}
@end
