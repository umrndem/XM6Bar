#pragma once
// Inline pages share the panel's glass surface and its live device header.
typedef NS_ENUM(NSInteger, XM6Page) { SoundPage, SettingsPage, WearPage, BatteryPage, PhotoPage };

@interface XM6ActionRow : NSButton
@property NSTrackingArea *tracking;
@property BOOL hovering;
@end
@implementation XM6ActionRow
- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    if(_tracking) [self removeTrackingArea:_tracking];
    _tracking=[[NSTrackingArea alloc] initWithRect:NSZeroRect options:NSTrackingMouseEnteredAndExited|NSTrackingActiveAlways|NSTrackingInVisibleRect owner:self userInfo:nil];
    [self addTrackingArea:_tracking];
}
- (void)mouseEntered:(NSEvent *)event { (void)event; _hovering=YES; self.needsDisplay=YES; }
- (void)mouseExited:(NSEvent *)event { (void)event; _hovering=NO; self.needsDisplay=YES; }
- (void)drawRect:(NSRect)dirty {
    (void)dirty;
    if(self.enabled && (_hovering || self.highlighted))
        fillRect(NSInsetRect(self.bounds,5,3),12,[NSColor.labelColor colorWithAlphaComponent:self.highlighted?.15:.08]);
}
@end

static NSButton *actionRow(SoundGroup *group,NSInteger index,NSString *icon,NSString *title,NSString *detail,
                           BOOL disclosure,id target,SEL action) {
    CGFloat y=index*42;
    if(icon) iconAt(group,icon,y+11.5);
    [textAt(group,title,NSMakeRect(40,y+12,detail?146:252,19),13,NSFontWeightRegular,NSColor.labelColor) setAccessibilityElement:NO];
    if(detail.length) {
        NSTextField *value=textAt(group,detail,NSMakeRect(181,y+12,disclosure?119:137,19),12,NSFontWeightRegular,NSColor.secondaryLabelColor);
        value.alignment=NSTextAlignmentRight;
        [value setAccessibilityElement:NO];
    }
    if(disclosure) {
        NSImageView *arrow=iconAt(group,@"chevron.right",y+12);
        arrow.frame=NSMakeRect(309,y+14,11,14); arrow.image=symbol(@"chevron.right",11);
    }
    XM6ActionRow *row=[[XM6ActionRow alloc] initWithFrame:NSMakeRect(0,y,336,42)];
    row.title=@""; row.bordered=NO;
    row.target=target; row.action=action;
    row.accessibilityLabel=title;
    if(detail.length) row.accessibilityValueDescription=detail;
    [group addSubview:row];
    return row;
}

static SoundGroup *rowGroup(WearView *screenView,CGFloat y,NSInteger count) {
    NSMutableArray *lines=[NSMutableArray array];
    for(NSInteger i=1;i<count;i++) [lines addObject:@(i*42)];
    return groupAt(screenView,y,42*count,lines);
}
static NSButton *footerButton(WearView *pane, NSString *title, NSRect frame, id target, SEL action) {
    NSButton *button=[NSButton buttonWithTitle:title target:target action:action];
    button.frame=frame; button.bezelStyle=NSBezelStyleRounded;
    [pane addSubview:button]; return button;
}
