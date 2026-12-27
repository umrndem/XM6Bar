#pragma once

typedef NS_ENUM(NSInteger, EQBackAction) { EQBackAsk, EQBackSave, EQBackDiscard };
static NSString *const EQBackKey=@"EQBackAction";

// Offscreen rendering lacks AppKit's live backdrop blur. Use an opaque
// surface there and whenever Reduce Transparency is enabled.
@interface EQPromptContent : WearView
@end
@implementation EQPromptContent
- (void)drawRect:(NSRect)dirty {
    (void)dirty;
    BOOL solid=!self.window.visible || NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceTransparency;
    NSColor *background=NSColor.windowBackgroundColor;
    fillRect(self.bounds,22,[background colorWithAlphaComponent:solid ? 1 : .72]);
    [NSColor.separatorColor setStroke];
    NSBezierPath *edge=[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds,.5,.5) xRadius:21.5 yRadius:21.5];
    edge.lineWidth=1; [edge stroke];
}
@end

// Keep the confirmation in the nonactivating panel, so a separate modal
// window cannot steal focus, dismiss the panel or outlive the connection.
@interface EQExitPrompt : WearView
@property NSVisualEffectView *card;
@property NSTextField *message;
@property NSButton *remember,*discard,*cancel,*save;
- (void)presentIn:(NSView *)host;
@end
@implementation EQExitPrompt
- (instancetype)initWithFrame:(NSRect)frame {
    if(!(self=[super initWithFrame:frame])) return nil;
    self.wantsLayer=YES;
    _card=[[NSVisualEffectView alloc] initWithFrame:NSMakeRect(0,0,320,194)];
    _card.material=NSVisualEffectMaterialPopover;
    _card.blendingMode=NSVisualEffectBlendingModeWithinWindow;
    _card.state=NSVisualEffectStateActive;
    _card.wantsLayer=YES;
    _card.layer.cornerRadius=22;
    _card.layer.cornerCurve=kCACornerCurveContinuous;
    _card.layer.masksToBounds=YES;
    [self addSubview:_card];
    WearView *content=[[EQPromptContent alloc] initWithFrame:_card.bounds];
    [_card addSubview:content];
    NSTextField *title=textAt(content,@"Save EQ changes?",NSMakeRect(12,20,296,24),17,NSFontWeightSemibold,NSColor.labelColor);
    title.alignment=NSTextAlignmentCenter;
    _message=textAt(content,@"",NSMakeRect(12,51,296,44),13,NSFontWeightRegular,[NSColor.labelColor colorWithAlphaComponent:.85]);
    _message.alignment=NSTextAlignmentCenter;
    _message.maximumNumberOfLines=2;
    _message.lineBreakMode=NSLineBreakByWordWrapping;
    _remember=[NSButton checkboxWithTitle:@"Don’t ask again" target:nil action:nil];
    [_remember sizeToFit];
    [_remember setFrameOrigin:NSMakePoint(round((320-NSWidth(_remember.frame))/2),104)];
    [content addSubview:_remember];
    _discard=[NSButton buttonWithTitle:@"Discard" target:nil action:nil];
    _discard.hasDestructiveAction=YES;
    _cancel=[NSButton buttonWithTitle:@"Cancel" target:nil action:nil];
    _save=[NSButton buttonWithTitle:@"Save" target:nil action:nil];
    _save.keyEquivalent=@"\r";
    _save.bezelColor=NSColor.controlAccentColor;
    _discard.frame=NSMakeRect(12,140,96,36);
    _cancel.frame=NSMakeRect(117,140,91,36);
    _save.frame=NSMakeRect(217,140,91,36);
    for(NSButton *button in @[_discard,_cancel,_save]) [content addSubview:button];
    return self;
}
- (void)drawRect:(NSRect)dirty {
    (void)dirty;
    [[NSColor colorWithWhite:0 alpha:.30] setFill];
    NSRectFillUsingOperation(self.bounds,NSCompositingOperationSourceOver);
}
- (void)presentIn:(NSView *)host {
    self.frame=host.bounds;
    _remember.state=NSControlStateValueOff;
    [_card setFrameOrigin:NSMakePoint(round(NSMidX(self.bounds)-NSWidth(_card.frame)/2),
                                     round(NSMidY(self.bounds)-NSHeight(_card.frame)/2))];
    [host addSubview:self];
    [self scrollRectToVisible:_card.frame];
    reveal(_card,0,-10);
}
@end
