#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#include "controls.h"

static NSString *shortTime(NSDate *date) {
    return [NSDateFormatter localizedStringFromDate:date dateStyle:NSDateFormatterNoStyle timeStyle:NSDateFormatterMediumStyle];
}
static NSImage *symbol(NSString *name,CGFloat size) {
    NSImage *image=[NSImage imageWithSystemSymbolName:name accessibilityDescription:nil];
    return [image imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPointSize:size weight:NSFontWeightMedium]];
}
static NSString *overrideKey(int code) {
    return [NSString stringWithFormat:@"PhotoForFinish%02X", code];
}
static NSUserDefaults *photoDefaults(void) {
#ifdef XM6_TEST_PANEL
    static NSUserDefaults *isolated;
    if(!isolated) isolated=[[NSUserDefaults alloc] initWithSuiteName:NSUUID.UUID.UUIDString];
    return isolated;
#else
    return NSUserDefaults.standardUserDefaults;
#endif
}
static int manualPhoto(int code) {
    if(code<0) return 0;
    int manual=(int)[photoDefaults() integerForKey:overrideKey(code)];
    if(manual==0x0b) return 0x0d; // v2.3 saved Sandstone with this menu tag.
    return finishKey(manual) ? manual : 0;
}
static int displayCode(int code) {
    int manual=manualPhoto(code);
    return manual ? manual : code;
}
#include "artwork.h"
static NSImage *finishPhoto(int choice) {
    NSImage *source=originalPhoto(choice);
    if(!source) return symbol(@"headphones",72);
    if(choice!=0x0d) return source;
    // Sony's 800 px Sandstone canvas places the silhouette 37 px left of
    // the other five finishes. Translate only the artwork, at any size.
    return [NSImage imageWithSize:source.size flipped:NO drawingHandler:^BOOL(NSRect rect) {
        NSRect aligned=NSOffsetRect(rect,NSWidth(rect)*37.0/800.0,0);
        [source drawInRect:aligned fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil];
        return YES;
    }];
}
static NSImage *menuPhoto(int choice) {
    NSImage *source=finishPhoto(choice);
    if(!source || source.isTemplate) return symbol(@"headphones",15);
    NSImage *photo=[NSImage imageWithSize:NSMakeSize(18,20) flipped:NO drawingHandler:^BOOL(NSRect rect) {
        [NSGraphicsContext saveGraphicsState];
        NSGraphicsContext.currentContext.imageInterpolation=NSImageInterpolationHigh;
        CGFloat side=NSHeight(rect);
        NSRect bounds=NSMakeRect(NSMidX(rect)-side/2, NSMidY(rect)-side/2, side, side);
        [source drawInRect:bounds fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil];
        [NSGraphicsContext restoreGraphicsState];
        return YES;
    }];
    photo.template=NO;
    return photo;
}
static void fadeChange(NSView *view) {
    if(!view.window.visible || !view.layer || NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion) return;
    CATransition *fade=[CATransition animation];
    fade.type=kCATransitionFade;
    fade.duration=.16;
    [view.layer addAnimation:fade forKey:@"statusFade"];
}
static BOOL animates(NSView *v) {
    return v.window.visible && !NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion;
}
// Animate presentation only. Hit targets and accessibility bounds always
// describe the final layout, even through a fast double click.
static void reveal(NSView *view,CGFloat dx,CGFloat dy) {
    if(!animates(view) || !view.layer) return;
    CABasicAnimation *move=[CABasicAnimation animationWithKeyPath:@"transform.translation"];
    move.fromValue=[NSValue valueWithSize:NSMakeSize(dx,dy)];
    move.toValue=[NSValue valueWithSize:NSZeroSize];
    CABasicAnimation *appear=[CABasicAnimation animationWithKeyPath:@"opacity"];
    appear.fromValue=@.15; appear.toValue=@1;
    CAAnimationGroup *group=[CAAnimationGroup animation];
    group.animations=@[move,appear]; group.duration=.21;
    group.timingFunction=[CAMediaTimingFunction functionWithControlPoints:.22 :.84 :.27 :1];
    [view.layer addAnimation:group forKey:@"xm6Reveal"];
}
static void moveGroup(NSView *view,NSRect frame) {
    NSRect from=view.frame;
    if(NSEqualRects(frame,from)) return;
    view.frame=frame;
    if(!animates(view) || !view.layer || view.hidden) return;
    if(NSMinY(from)!=NSMinY(frame)) {
        CABasicAnimation *shift=[CABasicAnimation animationWithKeyPath:@"transform.translation.y"];
        shift.fromValue=@(NSMinY(from)-NSMinY(frame)); shift.toValue=@0;
        shift.duration=.20;
        shift.timingFunction=[CAMediaTimingFunction functionWithControlPoints:.22 :.88 :.28 :1];
        [view.layer addAnimation:shift forKey:@"xm6RowPosition"];
    }
    if(NSHeight(from)!=NSHeight(frame)) fadeChange(view);
}
static BOOL darkAppearance(NSView *v) {
    return [[v.effectiveAppearance bestMatchFromAppearancesWithNames:@[NSAppearanceNameDarkAqua,NSAppearanceNameAqua]] isEqualToString:NSAppearanceNameDarkAqua];
}
static void fillRect(NSRect r,CGFloat radius,NSColor *color) {
    [color setFill];
    [[NSBezierPath bezierPathWithRoundedRect:r xRadius:radius yRadius:radius] fill];
}
@interface WearView : NSView
@end
@implementation WearView
- (BOOL)isFlipped {return YES;}
@end

// Subtle system fills on one continuous glass surface. These are grouping
// backgrounds, never separate sheets of glass.
@interface SoundGroup : WearView
@property NSArray<NSNumber *> *lines;
@end
@implementation SoundGroup
- (void)drawRect:(NSRect)dirty {
    (void)dirty;
    BOOL high=NSWorkspace.sharedWorkspace.accessibilityDisplayShouldIncreaseContrast;
    BOOL solid=NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceTransparency;
    fillRect(self.bounds,18,solid ? NSColor.controlBackgroundColor :
        [NSColor.labelColor colorWithAlphaComponent:high ? .115 : darkAppearance(self) ? .077 : .05]);
    for(NSNumber *line in self.lines) {
        [(high ? NSColor.secondaryLabelColor : NSColor.separatorColor) setFill];
        NSRectFillUsingOperation(NSMakeRect(40,line.doubleValue,self.frame.size.width-56,.5),NSCompositingOperationSourceOver);
    }
}
@end
static SoundGroup *groupAt(NSView *view,CGFloat y,CGFloat height,NSArray *lines) {
    SoundGroup *group=[[SoundGroup alloc] initWithFrame:NSMakeRect(14,y,336,height)];
    group.wantsLayer=YES;
    group.lines=lines;
    [view addSubview:group];
    return group;
}
@interface AudioSlider : NSSlider
@property BOOL trackingDrag;
@property(copy) void (^dragFinished)(void);
@end
@implementation AudioSlider
- (void)mouseDown:(NSEvent *)event {
    _trackingDrag=YES;
    @try { [super mouseDown:event]; }
    @finally {
        _trackingDrag=NO;
        if(_dragFinished) _dragFinished();
    }
}
@end

@interface BatteryGlyph : NSView
@property NSInteger level;
@property BOOL plugged;
@end
@implementation BatteryGlyph
- (BOOL)isFlipped {return YES;}
- (void)viewDidChangeEffectiveAppearance { [super viewDidChangeEffectiveAppearance]; self.needsDisplay=YES; }
- (void)drawRect:(NSRect)dirty {
    (void)dirty;
    NSColor *ink=NSColor.secondaryLabelColor;
    [ink setStroke];
    NSBezierPath *outer=[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(.5,1.5,23,12) xRadius:3.2 yRadius:3.2];
    outer.lineWidth=1; [outer stroke];
    fillRect(NSMakeRect(24.7,5.2,1.7,4.6),.85,ink);
    if(_level<0) return;
    NSColor *t=_plugged ? NSColor.systemGreenColor : (darkAppearance(self) ? NSColor.whiteColor : NSColor.labelColor);
    CGFloat length=MIN(20,MAX(0,20*_level/100.));
    if(length>0) fillRect(NSMakeRect(2,3,length,9),MIN(1.7,length/2),t);
    if(_plugged) {
        NSImage *bolt=symbol(@"bolt.fill",11);
        [bolt drawInRect:NSMakeRect(7.5,.5,9,14) fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil];
    }
}
@end

static NSTextField *textAt(NSView *v,NSString *s,NSRect f,CGFloat size,NSFontWeight weight,NSColor *color) {
    NSTextField *l=[NSTextField labelWithString:s];
    l.lineBreakMode=NSLineBreakByTruncatingTail;
    l.maximumNumberOfLines=1;
    l.font=[NSFont systemFontOfSize:size weight:weight];
    l.textColor=color; l.frame=f;
    [v addSubview:l];
    return l;
}
static NSImageView *iconAt(NSView *v,NSString *name,CGFloat y) {
    NSImageView *im=[[NSImageView alloc] initWithFrame:NSMakeRect(13,y,19,19)];
    im.image=symbol(name,15); im.imageScaling=NSImageScaleProportionallyDown;
    im.contentTintColor=NSColor.secondaryLabelColor;
    [im setAccessibilityElement:NO];
    [v addSubview:im]; return im;
}
static void rowHeading(NSView *g,CGFloat y,NSString *image,NSString *label) {
    iconAt(g,image,y+10.5);
    textAt(g,label,NSMakeRect(40,y+11,130,19),13,NSFontWeightRegular,NSColor.labelColor);
}
static NSSwitch *switchAt(NSView *g,CGFloat y,NSString *name,Control kind,id target) {
    NSSwitch *sw=[[NSSwitch alloc] initWithFrame:NSMakeRect(270,y+8,54,24)];
    sw.tag=kind; sw.target=target; sw.action=@selector(changed:);
    [sw setAccessibilityLabel:name];
    [g addSubview:sw];
    return sw;
}
static AudioSlider *sliderAt(NSView *g,CGFloat y,NSString *name,Control kind,int max,id target) {
    AudioSlider *sl=[[AudioSlider alloc] initWithFrame:NSMakeRect(138,y+8,138,24)];
    sl.minValue=0; sl.maxValue=max; sl.altIncrementValue=1; sl.continuous=YES;
    sl.tag=kind; sl.target=target; sl.action=@selector(changed:);
    [sl setAccessibilityLabel:name];
    [g addSubview:sl];
    return sl;
}
static NSTextField *readingAt(NSView *g,CGFloat y) {
    NSTextField *t=textAt(g,@"—",NSMakeRect(275,y+12,48,18),12,NSFontWeightRegular,NSColor.secondaryLabelColor);
    t.font=[NSFont monospacedDigitSystemFontOfSize:12 weight:NSFontWeightRegular];
    t.alignment=NSTextAlignmentRight;
    return t;
}
static NSPopUpButton *pickerAt(NSView *g,CGFloat y,NSString *name,Control kind,NSArray<NSNumber *> *codes, id target) {
    NSPopUpButton *picker=[[NSPopUpButton alloc] initWithFrame:NSMakeRect(148,y+6,176,28) pullsDown:NO];
    picker.autoenablesItems=NO;
    picker.tag=kind; picker.target=target; picker.action=@selector(changed:);
    [picker setAccessibilityLabel:name];
    for(NSNumber *number in codes) {
        int code=number.intValue;
        NSString *title=kind==ChangeListening ? listeningName(code) : kind==ChangeRoom ? roomName(code) :
            xm6EQName(code);
        [picker addItemWithTitle:title]; picker.lastItem.tag=code;
    }
    [picker addItemWithTitle:@"Unavailable"]; picker.lastItem.tag=-1;
    picker.lastItem.enabled=NO;
    [g addSubview:picker];
    return picker;
}
static void syncPicker(NSPopUpButton *p,int value,BOOL enabled) {
    if([p indexOfItemWithTag:value]<0) value=-1;
    if(p.selectedTag!=value) [p selectItemWithTag:value];
    p.enabled=enabled;
    p.lastItem.hidden=value>=0;
}

#import "editor.h"
#import "history.h"
#import "navigation.h"
@interface WearPanel : NSViewController
@property NSTextField *wear,*elapsed,*power,*level,*volume;
@property(copy) NSString *readingTime;
@property NSButton *wearHistory;
@property NSImageView *logArrow,*powerArrow;
@property WearView *ambientRows,*presetRow;
@property SoundGroup *noiseGroup,*soundGroup,*voiceGroup;
@property(copy) void (^sizeChanged)(NSSize);
- (void)layoutSections;
- (void)refreshClock:(State)s since:(double)started at:(NSDate *)read;
- (void)applyPower:(Detail)d;
@property NSImageView *product,*dot;
@property BatteryGlyph *battery;
@property NSButton *more,*editEQ;
@property CurveEditor *editor;
@property NSSwitch *eqPower;
@property EQGraph *eqGraph;
@property int lastPreset;
- (void)observePreset:(int)code;
@property NSArray<NSView *> *sections;
@property NSMutableArray<XM6Event *> *wearLog,*batteryLog;
@property WearView *mainContent,*detailPane;
@property XM6History *history;
@property XM6Page page,parentPage;
@property NSButton *batteryHistory,*logCopyButton,*clearEvents;
- (void)navigate:(XM6Page)page parent:(XM6Page)parent;
- (void)backPage:(id)sender;
- (void)selectPhoto:(int)tag forFinish:(int)code;
- (void)refreshHistory;
- (void)recordPower:(Detail)d;
- (void)recordWear:(State)s;
@property(copy) void (^beginPreview)(Detail);
@property(copy) void (^choosePreset)(int);
@property BOOL resettingPreview;
@property AudioAction *adjustment;
@property Detail displayed;
- (void)endEditingSound;
@property NSSegmentedControl *noise;
@property NSSwitch *focus,*chat,*pause,*autoPowerOff;
@property NSPopUpButton *eq,*listening,*room;
@property AudioSlider *volumeSlider,*levelSlider;
@property WearView *eqRow,*roomRow;
@property int shownFinish;
@property(readonly) NSString *summary;
@property(copy) void (^photoChanged)(void);
@property(copy) void (^change)(Control,int);
@property BOOL busy;
- (void)options:(id)sender;
- (void)refresh:(State)s detail:(Detail)d since:(double)started at:(NSDate *)read;
- (void)changed:(NSControl *)sender;
@end
@implementation WearPanel
- (void)loadView {
    WearView *v=[[WearView alloc] initWithFrame:NSMakeRect(0,0,364,558)];
    self.view=v;
    _mainContent=[[WearView alloc] initWithFrame:v.bounds];
    _mainContent.wantsLayer=YES;
    [v addSubview:_mainContent];
    NSColor *text=NSColor.labelColor,*sub=NSColor.secondaryLabelColor;
    _shownFinish=-1;
    _product=[[NSImageView alloc] initWithFrame:NSMakeRect(11,7,104,104)];
    _product.imageScaling=NSImageScaleProportionallyUpOrDown;
    _product.wantsLayer=YES;
    _product.layer.shadowColor=NSColor.blackColor.CGColor;
    _product.layer.shadowOpacity=NSWorkspace.sharedWorkspace.accessibilityDisplayShouldIncreaseContrast ? 0 : .19;
    _product.layer.shadowOffset=CGSizeMake(0,-4);
    _product.layer.shadowRadius=6;
    [v addSubview:_product];
    _dot=[[NSImageView alloc] initWithFrame:NSMakeRect(124,81,8,8)];
    _dot.image=symbol(@"circle.fill",7);
    _dot.imageScaling=NSImageScaleProportionallyUpOrDown;
    [_dot setAccessibilityElement:NO]; [v addSubview:_dot];
    _wear=textAt(v,@"Worn",NSMakeRect(137,76,92,19),12.5,NSFontWeightMedium,text);
    _wear.wantsLayer=_dot.wantsLayer=YES;
    _elapsed=textAt(v,@"",NSMakeRect(196,77,85,17),11.5,NSFontWeightRegular,sub);
    _elapsed.font=[NSFont monospacedDigitSystemFontOfSize:11.5 weight:NSFontWeightRegular];
    _logArrow=[[NSImageView alloc] initWithFrame:NSMakeRect(223,79,8,12)];
    _logArrow.image=symbol(@"chevron.right",10);
    _logArrow.contentTintColor=NSColor.tertiaryLabelColor;
    [_logArrow setAccessibilityElement:NO]; [v addSubview:_logArrow];
    _wearHistory=[NSButton buttonWithTitle:@"" target:self action:@selector(showWearLog:)];
    _wearHistory.bordered=NO;
    _wearHistory.frame=NSMakeRect(118,71,205,28);
    _wearHistory.accessibilityLabel=@"Wear Log";
    [_wear setAccessibilityElement:NO]; [_elapsed setAccessibilityElement:NO];
    [v addSubview:_wearHistory];
    _more=[NSButton buttonWithImage:symbol(@"gearshape",16) target:self action:@selector(options:)];
    _more.bordered=NO;
    _more.contentTintColor=NSColor.labelColor;
    _more.frame=NSMakeRect(312,14,36,32);
    _more.imagePosition=NSImageOnly; _more.toolTip=@"Settings";
    [_more setAccessibilityLabel:@"Settings"]; [v addSubview:_more];
    NSTextField *name=textAt(v,@"WH-1000XM6",NSMakeRect(120,18,191,27),19,NSFontWeightSemibold,text);
    name.alignment=NSTextAlignmentLeft;
    _power=textAt(v,@"",NSMakeRect(155,50,200,21),13,NSFontWeightRegular,sub);
    _battery=[[BatteryGlyph alloc] initWithFrame:NSMakeRect(123,51,27,16)];
    _battery.wantsLayer=YES;
    [_battery setAccessibilityElement:NO];
    [v addSubview:_battery];
    _powerArrow=[[NSImageView alloc] initWithFrame:NSMakeRect(310,53,8,12)];
    _powerArrow.image=_logArrow.image;
    _powerArrow.contentTintColor=NSColor.tertiaryLabelColor;
    [_powerArrow setAccessibilityElement:NO]; [v addSubview:_powerArrow];
    _batteryHistory=[NSButton buttonWithTitle:@"" target:self action:@selector(showBatteryLog:)];
    _batteryHistory.frame=NSMakeRect(118,44,230,27);
    _batteryHistory.bordered=NO;
    _batteryHistory.accessibilityLabel=@"Battery Log";
    _batteryHistory.toolTip=@"Battery Log";
    [v addSubview:_batteryHistory];
    SoundGroup *noise=_noiseGroup=groupAt(_mainContent,116,128,@[@88]);
    _noise=[NSSegmentedControl segmentedControlWithLabels:@[@"Noise Cancelling",@"Ambient",@"Off"] trackingMode:NSSegmentSwitchTrackingSelectOne target:self action:@selector(changed:)];
    _noise.frame=NSMakeRect(9,9,318,30); _noise.tag=ChangeNoise;
    [_noise setWidth:138 forSegment:0]; [_noise setWidth:96 forSegment:1]; [_noise setWidth:64 forSegment:2];
    [_noise setAccessibilityLabel:@"Noise Control"];
    [noise addSubview:_noise];
    _ambientRows=[[WearView alloc] initWithFrame:NSMakeRect(0,48,336,80)];
    [noise addSubview:_ambientRows];
    rowHeading(_ambientRows,0,@"ear",@"Ambient Level");
    _levelSlider=sliderAt(_ambientRows,0,@"Ambient Level",ChangeLevel,20,self);
    _level=readingAt(_ambientRows,0);
    rowHeading(_ambientRows,40,@"person.wave.2",@"Focus on Voice");
    _focus=switchAt(_ambientRows,40,@"Focus on Voice",ChangeVoice,self);
    SoundGroup *sound=_soundGroup=groupAt(_mainContent,254,160,@[@40,@80,@120]);
    rowHeading(sound,0,@"speaker.wave.2",@"Volume");
    _volumeSlider=sliderAt(sound,0,@"Headphone Volume",ChangeVolume,30,self);
    _volume=readingAt(sound,0);
    _volumeSlider.toolTip=@"Headphone volume for the current audio source";
    rowHeading(sound,40,@"headphones",@"Listening Mode");
    _listening=pickerAt(sound,40,@"Listening Mode",ChangeListening,@[@0,@1,@2],self);
    _eqRow=[[WearView alloc] initWithFrame:NSMakeRect(0,80,336,40)];
    [sound addSubview:_eqRow];
    rowHeading(_eqRow,0,@"slider.horizontal.3",@"Equalizer");
    _lastPreset=0xa0;
    _eqPower=switchAt(_eqRow,0,@"Equalizer",ChangeEQ,self);
    _eqPower.toolTip=@"Turn equalization on or off without changing the saved curve";
    _eqGraph=[[EQGraph alloc] initWithFrame:NSMakeRect(148,7,106,26)];
    [_eqRow addSubview:_eqGraph];
    _roomRow=[[WearView alloc] initWithFrame:_eqRow.frame]; [sound addSubview:_roomRow];
    rowHeading(_roomRow,0,@"sofa",@"Room Size");
    _room=pickerAt(_roomRow,0,@"Room Size",ChangeRoom,@[@0,@1,@2],self);
    _presetRow=[[WearView alloc] initWithFrame:NSMakeRect(0,120,336,40)];
    [sound addSubview:_presetRow];
    iconAt(_presetRow,@"slider.vertical.3",10.5);
    _editEQ=[NSButton buttonWithTitle:@"Edit EQ" target:self action:@selector(customize:)];
    _editEQ.frame=NSMakeRect(42,2,97,36); _editEQ.bordered=NO;
    _editEQ.alignment=NSTextAlignmentLeft; _editEQ.font=[NSFont systemFontOfSize:13 weight:NSFontWeightMedium];
    _editEQ.contentTintColor=NSColor.labelColor;
    _editEQ.toolTip=@"Edit all ten bands and save profiles on this Mac";
    [_presetRow addSubview:_editEQ];
    _editEQ.image=symbol(@"chevron.right",11);
    _editEQ.imagePosition=NSImageRight;
    _eq=pickerAt(_presetRow,0,@"Equalizer Presets",ChangeEQ,xm6EQChoices(),self);
    NSInteger insert=_eq.numberOfItems-1;
    [_eq.menu insertItem:NSMenuItem.separatorItem atIndex:insert++];
    NSMenuItem *section=[_eq.menu insertItemWithTitle:@"Preview a Profile" action:nil keyEquivalent:@"" atIndex:insert++];
    section.enabled=NO; section.tag=-2;
    int tag=1000;
    for(NSString *genre in xm6ProfileNames()) {
        NSMenuItem *entry=[_eq.menu insertItemWithTitle:[genre stringByAppendingString:@"…"] action:nil keyEquivalent:@"" atIndex:insert++];
        entry.tag=tag++; entry.representedObject=genre;
        entry.toolTip=[NSString stringWithUTF8String:xm6Profile(genre)->description];
    }
    SoundGroup *voice=_voiceGroup=groupAt(_mainContent,424,120,@[@40,@80]);
    rowHeading(voice,0,@"quote.bubble",@"Speak-to-Chat");
    _chat=switchAt(voice,0,@"Speak-to-Chat",ChangeChat,self);
    rowHeading(voice,40,@"pause.circle",@"Pause on Removal");
    _pause=switchAt(voice,40,@"Pause on Removal",ChangePause,self);
    _pause.toolTip=@"Pause when removed and resume when worn";
    rowHeading(voice,80,@"power",@"Auto Power Off");
    _autoPowerOff=switchAt(voice,80,@"Auto Power Off",ChangeAutoPowerOff,self);
    _autoPowerOff.enabled=NO;
    _autoPowerOff.accessibilityHelp=@"Turn off the headphones after 15 minutes off your head.";
    _sections=@[noise,sound,voice];
    _editor=[[CurveEditor alloc] initWithFrame:NSMakeRect(0,116,364,366)];
    _editor.hidden=YES;
    _editor.wantsLayer=YES;
    __weak WearPanel *weakSelf=self;
    _editor.dismiss=^{[weakSelf endEditingSound];};
    _editor.promptVisible=^(BOOL visible){
        weakSelf.more.enabled=weakSelf.wearHistory.enabled=weakSelf.batteryHistory.enabled=!visible;
    };
    _editor.promptHost=v;
    [_mainContent addSubview:_editor];
    [NSWorkspace.sharedWorkspace.notificationCenter addObserver:self selector:@selector(appearanceChanged:) name:NSWorkspaceAccessibilityDisplayOptionsDidChangeNotification object:nil];

}
- (void)layoutSections {
    if(!_noiseGroup) return;
    CGFloat noiseHeight=_ambientRows.hidden ? 48 : 128;
    CGFloat soundHeight=!_presetRow.hidden ? 160 : (!_eqRow.hidden || !_roomRow.hidden) ? 120 : 80;
    if(NSHeight(_noiseGroup.frame)!=noiseHeight) {
        moveGroup(_noiseGroup,NSMakeRect(14,116,336,noiseHeight));
        _noiseGroup.lines=_ambientRows.hidden ? @[] : @[@88];
        _noiseGroup.needsDisplay=YES;
    }
    CGFloat y=NSMaxY(_noiseGroup.frame)+10;
    if(NSHeight(_soundGroup.frame)!=soundHeight || NSMinY(_soundGroup.frame)!=y) {
        moveGroup(_soundGroup,NSMakeRect(14,y,336,soundHeight));
        _soundGroup.lines=soundHeight==160 ? @[@40,@80,@120] : soundHeight==120 ? @[@40,@80] : @[@40];
        _soundGroup.needsDisplay=YES;
    }
    CGFloat voiceY=NSMaxY(_soundGroup.frame)+10;
    moveGroup(_voiceGroup,NSMakeRect(14,voiceY,336,120));
    CGFloat height=_editor.hidden ? NSMaxY(_voiceGroup.frame) : NSMaxY(_editor.frame);
    [_mainContent setFrameSize:NSMakeSize(364,height+14)];
    NSSize size=NSMakeSize(364,(_detailPane ? NSMaxY(_detailPane.frame) : height)+14);
    if(!NSEqualSizes(self.view.frame.size,size)) {
        [self.view setFrameSize:size];
        if(_sizeChanged) _sizeChanged(size);
    }
}
- (void)observePreset:(int)code {
    if(code>0) _lastPreset=xm6EQSet(code) ? code : 0xa0;
}
- (void)customize:(id)sender {
    (void)sender;
    if(_page!=SoundPage || !_editEQ.enabled || _presetRow.hidden || !_editor.hidden) return;
    [_editor start:_displayed];
    if(_beginPreview) _beginPreview(_displayed);
    for(NSView *view in _sections) view.hidden=YES;
    _editor.hidden=NO;
    [self layoutSections];
    reveal(_editor,16,0);
}
- (void)endEditingSound {
    if(!_editor || _editor.hidden) return;
    [_editor cancelExit:nil];
    _editor.hidden=YES;
    for(NSView *view in _sections) { view.hidden=NO; reveal(view,-14,0); }
    [self layoutSections];
}
- (void)changed:(NSControl *)sender {
    if(!sender.enabled || sender.hiddenOrHasHiddenAncestor || !self.change || (self.busy && (_adjustment.kind!=sender.tag || !continuousControl(_adjustment.kind)))) return;
    int value=-1;
    if(sender==_eqPower) {
        value=_eqPower.state==NSControlStateValueOn ? _lastPreset : 0;
    } else if(sender==_eq && _eq.selectedItem.representedObject) {
        NSString *profile=_eq.selectedItem.representedObject;
        syncPicker(_eq,_displayed.eq,_eq.enabled);
        if(_editEQ.enabled && xm6Profile(profile)) {
            [self customize:nil];
            [_editor previewProfile:profile];
        }
        return;
    } else if(sender==_eq && self.choosePreset) {
        int preset=(int)_eq.selectedTag;
        syncPicker(_eq,_displayed.eq,_eq.enabled);
        if(_editEQ.enabled && preset>0 && preset!=_displayed.eq && xm6EQSet(preset)) {
            [self customize:nil];
            self.choosePreset(preset);
        }
        return;
    } else if(sender==_noise) {
        NSInteger i=_noise.selectedSegment;
        if(i<0 || i>2) return;
        value=i==0 ? NoiseCancelling : i==1 ? Ambient : NoiseOff;
    } else if([sender isKindOfClass:NSSlider.class]) {
        value=(int)lround(sender.doubleValue);
        if(sender.doubleValue!=value) sender.intValue=value;
        if(sender==_volumeSlider) _volume.stringValue=[NSString stringWithFormat:@"%d%%",(int)lround(100.*value/30)];
        if(sender==_levelSlider) _level.stringValue=[NSString stringWithFormat:@"%d/20",value];
    } else if([sender isKindOfClass:NSSwitch.class]) {
        value=((NSSwitch *)sender).state==NSControlStateValueOn;
    } else if([sender isKindOfClass:NSPopUpButton.class]) {
        value=(int)((NSPopUpButton *)sender).selectedTag;
    }
    if(value>=0) self.change((Control)sender.tag,value);
}
- (void)appearanceChanged:(NSNotification *)note {
    (void)note;
    self.view.needsDisplay=YES; for(NSView *v in self.view.subviews) v.needsDisplay=YES;
    _product.layer.shadowOpacity=NSWorkspace.sharedWorkspace.accessibilityDisplayShouldIncreaseContrast ? 0 : .19;
}
- (void)recordWear:(State)s {
    if(s!=Worn && s!=Removed && s!=Disconnected && s!=Waiting) return;
    if(!_wearLog.count && s==Disconnected) return;
    if(!_wearLog) _wearLog=[NSMutableArray array];
    [_wearLog addObject:[XM6Event wear:s]];
    if(_wearLog.count>50) [_wearLog removeObjectAtIndex:0];
    if(_page==WearPage) [self refreshHistory];
}
- (void)recordPower:(Detail)d {
    if(d.percent<0 || d.percent>100) return;
    if(!_batteryLog) _batteryLog=[NSMutableArray array];
    [_batteryLog addObject:[XM6Event power:d]];
    if(_batteryLog.count>50) [_batteryLog removeObjectAtIndex:0];
    if(_page==BatteryPage) [self refreshHistory];
}
- (NSMutableArray<XM6Event *> *)pageEntries {
    return _page==BatteryPage ? _batteryLog : _page==WearPage ? _wearLog : nil;
}
- (void)refreshHistory {
    NSArray *entries=self.pageEntries;
    [_history showEntries:entries ?: @[] battery:_page==BatteryPage];
    _logCopyButton.enabled=_clearEvents.enabled=entries.count>0;
}
- (void)copyLog:(NSButton *)sender {
    NSArray *entries=self.pageEntries;
    if(!entries.count) return;
    [NSPasteboard.generalPasteboard clearContents];
    [NSPasteboard.generalPasteboard setString:[[entries valueForKey:@"line"] componentsJoinedByString:@"\n"] forType:NSPasteboardTypeString];
    sender.title=@"Copied";
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),dispatch_get_main_queue(),^{ sender.title=@"Copy Log"; });
}
- (void)clearLog:(id)sender {
    (void)sender;
    [self.pageEntries removeAllObjects];
    [self refreshHistory];
}
- (XM6Page)logParent {
    if(_page==WearPage || _page==BatteryPage) return _parentPage;
    return _page==SoundPage ? SoundPage : SettingsPage;
}
- (void)showWearLog:(id)sender {
    (void)sender;
    if(_page!=WearPage) [self navigate:WearPage parent:self.logParent];
}
- (void)showBatteryLog:(id)sender {
    (void)sender;
    if(_page!=BatteryPage) [self navigate:BatteryPage parent:self.logParent];
}
- (void)showPhotos:(id)sender { (void)sender; [self navigate:PhotoPage parent:SettingsPage]; }
- (void)options:(id)sender {
    (void)sender;
    [self navigate:_page==SoundPage ? SettingsPage : SoundPage parent:SoundPage];
}
- (void)backPage:(id)sender {
    (void)sender;
    if(_page!=SoundPage) [self navigate:_parentPage parent:SoundPage];
}
- (void)resetEQChoice:(id)sender {
    [_editor resetBackAction:sender];
    [self navigate:SettingsPage parent:SoundPage];
}
- (void)installSettingsRows {
    SoundGroup *logs=rowGroup(_detailPane,42,2);
    actionRow(logs,0,@"clock.arrow.circlepath",@"Wear Log",nil,YES,self,@selector(showWearLog:));
    actionRow(logs,1,@"battery.75percent",@"Battery Log",nil,YES,self,@selector(showBatteryLog:));
    BOOL reset=_editor.backAction!=EQBackAsk;
    SoundGroup *prefs=rowGroup(_detailPane,136,reset?4:3);
    int manual=manualPhoto(_shownFinish);
    actionRow(prefs,0,@"photo",@"Headphone Photo",manual?finishName(manual):@"Automatic",YES,self,@selector(showPhotos:));
    actionRow(prefs,1,@"doc.on.doc",@"Copy Status",nil,NO,self,@selector(copyStatus:));
    actionRow(prefs,2,@"gearshape",@"Bluetooth Settings",nil,YES,self,@selector(openBluetooth:));
    if(reset) actionRow(prefs,3,@"questionmark.bubble",@"Ask Before Leaving EQ",nil,NO,self,@selector(resetEQChoice:));
    CGFloat base=NSMaxY(prefs.frame)+12;
    NSString *version=[NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
    NSString *name=version ? [@"XM6 Bar " stringByAppendingString:version] : @"XM6 Bar";
    textAt(_detailPane,name,NSMakeRect(26,base+7,166,19),12,NSFontWeightRegular,NSColor.secondaryLabelColor);
    footerButton(_detailPane,@"Quit XM6 Bar",NSMakeRect(223,base,124,32),NSApp,@selector(terminate:));
    [_detailPane setFrameSize:NSMakeSize(364,base+36)];
}
- (void)installPhotoRows {
    int selected=manualPhoto(_shownFinish);
    NSString *autoName=finishKey(_shownFinish) ? finishName(_shownFinish) : @"Default Black";
    SoundGroup *list=rowGroup(_detailPane,42,7);
    int colors[]={0,1,3,5,6,8,13};
    for(int i=0;i<7;i++) {
        int code=colors[i];
        if(code) {
            NSImageView *photo=[[NSImageView alloc] initWithFrame:NSMakeRect(9,42*i+5,29,32)];
            photo.imageScaling=NSImageScaleProportionallyUpOrDown;
            photo.image=finishPhoto(code);
            [photo setAccessibilityElement:NO]; [list addSubview:photo];
        }
        if(selected==code) {
            NSImageView *check=iconAt(list,@"checkmark",42*i+11.5);
            [check setFrameOrigin:NSMakePoint(301,42*i+11.5)];
            check.contentTintColor=NSColor.controlAccentColor;
        }
        NSButton *row=actionRow(list,i,code?nil:@"wand.and.stars",code?finishName(code):@"Automatic",
                                code ? nil : (selected==0 ? nil : autoName),NO,self,@selector(choosePhoto:));
        row.tag=code; row.enabled=_shownFinish>=0;
        if(selected==code) row.accessibilityValueDescription=@"Selected";
    }
    NSString *info=_shownFinish<0 ? @"Waiting for headphone details" :
        !finishKey(_shownFinish) ? @"Black is the default for an unknown finish." :
        [NSString stringWithFormat:@"Detected finish · %@",autoName];
    NSTextField *foot=textAt(_detailPane,info,NSMakeRect(14,348,336,18),12,NSFontWeightRegular,NSColor.secondaryLabelColor);
    foot.alignment=NSTextAlignmentCenter;
    [_detailPane setFrameSize:NSMakeSize(364,370)];
}
- (void)choosePhoto:(NSButton *)sender {
    if(_page!=PhotoPage || !sender.enabled || sender.window!=_detailPane.window) return;
    [self selectPhoto:(int)sender.tag forFinish:_shownFinish];
}
- (void)navigate:(XM6Page)page parent:(XM6Page)parent {
    if(_editor.prompt.superview) return;
    BOOL changingPage=page!=_page;
    BOOL returning=page==SoundPage || (_page!=SettingsPage && page==SettingsPage && _page!=SoundPage);
    [_detailPane removeFromSuperview];
    _detailPane=nil; _history=nil; _logCopyButton=nil; _clearEvents=nil;
    _page=page; _parentPage=parent;
    BOOL home=page==SoundPage;
    _mainContent.hidden=!home;
    _more.image=symbol(home?@"gearshape":@"xmark.circle.fill",home?16:17);
    _more.toolTip=home?@"Settings":@"Close settings";
    _more.accessibilityLabel=_more.toolTip;
    if(!home) {
        _detailPane=[[WearView alloc] initWithFrame:NSMakeRect(0,116,364,364)];
        _detailPane.wantsLayer=YES;
        [self.view addSubview:_detailPane];
        NSButton *back=[NSButton buttonWithTitle:@"Back" image:symbol(@"chevron.left",12) target:self action:@selector(backPage:)];
        back.frame=NSMakeRect(14,0,68,30); back.bordered=NO; [_detailPane addSubview:back];
        NSString *title=page==SettingsPage ? @"Settings" : page==WearPage ? @"Wear Log" : page==BatteryPage ? @"Battery Log" : @"Headphone Photo";
        NSTextField *heading=textAt(_detailPane,title,NSMakeRect(82,3,200,24),16,NSFontWeightSemibold,NSColor.labelColor);
        heading.alignment=NSTextAlignmentCenter;
        if(page==SettingsPage) [self installSettingsRows];
        else if(page==PhotoPage) [self installPhotoRows];
        else {
            SoundGroup *box=groupAt(_detailPane,42,278,@[]);
            _history=[[XM6History alloc] initWithFrame:box.bounds];
            [box addSubview:_history];
            _clearEvents=footerButton(_detailPane,@"Clear Log",NSMakeRect(17,331,105,32),self,@selector(clearLog:));
            _clearEvents.hasDestructiveAction=YES;
            _logCopyButton=footerButton(_detailPane,@"Copy Log",NSMakeRect(242,331,105,32),self,@selector(copyLog:));
            [self refreshHistory];
        }
    }
    [self layoutSections];
    if(changingPage) {
        [self.view scrollPoint:NSZeroPoint];
        reveal(home?_mainContent:_detailPane,returning?-24:24,0);
    } else fadeChange(_detailPane);
    if(self.view.window.visible) NSAccessibilityPostNotification(self.view,NSAccessibilityLayoutChangedNotification);
}
- (void)openBluetooth:(id)sender {
    (void)sender;
    [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:@"x-apple.systempreferences:com.apple.BluetoothSettings"]];
}
- (void)selectPhoto:(int)tag forFinish:(int)code {
    if(code!=_shownFinish || code<0 || (tag && !finishKey(tag))) return;
    NSString *key=overrideKey(code);
    if(tag==0) [photoDefaults() removeObjectForKey:key];
    else [photoDefaults() setInteger:tag forKey:key];
    _shownFinish=-1;
    [self updatePhoto:code];
    if(self.photoChanged) self.photoChanged();
}
- (void)copyStatus:(id)sender {
    (void)sender;
    NSString *summary=self.summary;
    if(!summary.length) return;
    [NSPasteboard.generalPasteboard clearContents];
    [NSPasteboard.generalPasteboard setString:summary forType:NSPasteboardTypeString];
}
- (void)updatePhoto:(int)code {
    if(code==_shownFinish && _product.image) return;
    _shownFinish=code;
    NSImage *photo=finishPhoto(displayCode(code));
    fadeChange(_product);
    _product.image=photo;
    NSString *name=finishName(displayCode(code));
    _product.toolTip=finishKey(displayCode(code)) ? [NSString stringWithFormat:@"Sony WH-1000XM6 · %@",name] : @"Sony WH-1000XM6";
    [_product setAccessibilityLabel:_product.toolTip];
    if(_page==PhotoPage || _page==SettingsPage) [self navigate:_page parent:_parentPage];
    WearView *v=(WearView *)self.view;
    v.needsDisplay=YES;
}
- (void)refreshClock:(State)s since:(double)started at:(NSDate *)read {
    BOOL valid=s==Worn || s==Removed;
    NSInteger age=MAX(0,(NSInteger)(now()-started));
    _elapsed.stringValue=!valid ? @"" : age>=3600 ?
        [NSString stringWithFormat:@"%ld:%02ld:%02ld",age/3600,age%3600/60,age%60] :
        [NSString stringWithFormat:@"%02ld:%02ld",age/60,age%60];
    CGFloat end=ceil(_wear.intrinsicContentSize.width)+NSMinX(_wear.frame);
    [_elapsed setFrameOrigin:NSMakePoint(end+7,77)];
    _logArrow.hidden=!valid;
    if(valid) [_logArrow setFrameOrigin:NSMakePoint(NSMinX(_elapsed.frame)+ceil(_elapsed.intrinsicContentSize.width)+5,79)];
    NSString *time=valid && read ? [@"Updated " stringByAppendingString:shortTime(read)] : @"—";
    _readingTime=time;
    _wearHistory.toolTip=valid ? [NSString stringWithFormat:@"Wear Log · %@",time] : @"Wear Log";
    _wearHistory.accessibilityValue=[NSString stringWithFormat:@"%@ %@, %@",_wear.stringValue,_elapsed.stringValue,time];
}
- (void)applyPower:(Detail)d {
    if(!_battery.hidden && d.percent>=0) fadeChange(_battery);
    _battery.hidden=d.percent<0;
    _battery.level=d.percent; _battery.plugged=d.charge==1;
    _battery.needsDisplay=YES;
    NSString *pct=d.percent<0 ? @"" : [NSString stringWithFormat:@"%d%%",d.percent];
    NSString *phrase=d.percent<0 ? @"Battery unavailable" : [NSString stringWithFormat:@"%@  ·  %@",pct,chargeName(d.charge)];
    _power.toolTip=_battery.toolTip=@"Battery Log";
    _batteryHistory.accessibilityValue=phrase;
    [_power setAccessibilityElement:NO];
    NSMutableAttributedString *power=[[NSMutableAttributedString alloc] initWithString:phrase attributes:@{NSForegroundColorAttributeName:NSColor.secondaryLabelColor,NSFontAttributeName:[NSFont systemFontOfSize:13]}];
    if(pct.length) [power addAttributes:@{NSForegroundColorAttributeName:NSColor.labelColor,NSFontAttributeName:[NSFont systemFontOfSize:13 weight:NSFontWeightMedium]} range:NSMakeRange(0,pct.length)];
    _power.attributedStringValue=power;
    _power.frame=_battery.hidden ? NSMakeRect(120,49,226,21) : NSMakeRect(155,49,191,21);
    CGFloat edge=NSMinX(_power.frame)+ceil(_power.intrinsicContentSize.width)+5;
    _powerArrow.hidden=edge>337;
    [_powerArrow setFrameOrigin:NSMakePoint(edge,53)];
}
- (void)refresh:(State)s detail:(Detail)d since:(double)started at:(NSDate *)read {
    (void)self.view;
    [self updatePhoto:d.finish];
    BOOL valid=s==Worn||s==Removed;
    NSString *wear=s==Worn ? @"Worn" : s==Removed ? @"Not worn" : s==Connecting ? @"Connecting…" : @"No reading";
    if(![_wear.stringValue isEqualToString:wear]) {
        fadeChange(_wear); fadeChange(_dot);
        _wear.stringValue=wear;
    }
    _dot.contentTintColor=s==Worn ? NSColor.systemGreenColor : s==Removed ? NSColor.systemBlueColor : NSColor.systemOrangeColor;
    [self refreshClock:s since:started at:read];
    if(!_power.stringValue.length || d.percent!=_displayed.percent || d.charge!=_displayed.charge) [self applyPower:d];
    _displayed=d;
    [self observePreset:d.eq];
    [_eqGraph displayReading:d];
    _editor.sendingBands=self.busy && (_adjustment.kind==ChangeBands || _adjustment.kind==ChangeEQ);
    if(!_editor.hidden) [_editor syncDevice:d];
    BOOL edit=valid && !self.busy;
    Control moving=self.busy ? _adjustment.kind : 0;
    // Show the user's intent immediately while the live readout stays separate.
    if(moving==ChangeNoise) d.mode=_adjustment.value;
    if(moving==ChangeVolume) d.volume=_adjustment.value;
    if(moving==ChangeLevel) d.level=_adjustment.value;
    if(moving==ChangeVoice) d.voice=_adjustment.value;
    if(moving==ChangePause) d.pause=_adjustment.value;
    if(moving==ChangeAutoPowerOff) d.autoPowerOff=_adjustment.value;
    if(moving==ChangeEQ) d.eq=_adjustment.value;
    if(moving==ChangeChat) d.modes.chat=_adjustment.value;
    if(moving==ChangeRoom) d.modes.room=_adjustment.value;
    if(_ambientRows.hidden && d.mode==Ambient) reveal(_ambientRows,0,-6);
    _ambientRows.hidden=d.mode!=Ambient;
    NSInteger segment=d.mode==NoiseCancelling ? 0 : d.mode==Ambient ? 1 : d.mode==NoiseOff ? 2 : -1;
    if(_noise.selectedSegment!=segment) _noise.selectedSegment=segment;
    _noise.enabled=edit && canEdit(d,ChangeNoise);
    _noise.toolTip=d.mode==AncOrOff ? @"Headphones report either ANC or Off. Select a mode to choose." : noiseName(d.mode);
    _levelSlider.enabled=(edit || (valid && moving==ChangeLevel)) && canEdit(d,ChangeLevel);
    _focus.enabled=edit && canEdit(d,ChangeVoice);
    _levelSlider.toolTip=_focus.toolTip=d.mode==Ambient ? @"Adjust Ambient Sound" : @"Select Ambient to adjust";
    if(!_levelSlider.trackingDrag) _levelSlider.intValue=MAX(0,d.level);
    if(!_levelSlider.trackingDrag) _level.stringValue=d.level<0 ? @"—" : [NSString stringWithFormat:@"%d/20",d.level];
    _focus.state=d.voice==1 ? NSControlStateValueOn : NSControlStateValueOff;
    _volumeSlider.enabled=(edit || (valid && moving==ChangeVolume)) && canEdit(d,ChangeVolume);
    if(!_volumeSlider.trackingDrag) _volumeSlider.intValue=MAX(0,d.volume);
    NSString *volume=d.volume<0 ? @"—" : [NSString stringWithFormat:@"%d%%",(int)lround(100.*d.volume/30)];
    if(!_volumeSlider.trackingDrag) _volume.stringValue=volume;
    _volumeSlider.accessibilityValueDescription=_volume.stringValue;
    _levelSlider.accessibilityValueDescription=_level.stringValue;
    int mode=moving==ChangeListening ? _adjustment.value : listeningMode(d.modes);
    syncPicker(_listening,mode,edit && canEdit(d,ChangeListening));
    [_listening.menu itemWithTag:1].enabled=d.modes.bgmAvailable==1;
    [_listening.menu itemWithTag:1].toolTip=d.modes.bgmAvailable==1 ? nil : @"Background Music is unavailable on the headphones";
    _roomRow.hidden=mode!=1; _eqRow.hidden=mode!=0;
    syncPicker(_room,d.modes.room,edit && canEdit(d,ChangeRoom));
    NSString *other=d.eq>=0xa1 && d.eq<=0xa5 ? xm6EQName(d.eq) : @"Unavailable";
    if(![_eq.lastItem.title isEqualToString:other]) _eq.lastItem.title=other;
    BOOL eqOn=d.eq>0;
    if(_presetRow.hidden && mode==0 && eqOn) reveal(_presetRow,0,-6);
    _presetRow.hidden=mode!=0 || !eqOn;
    _eqGraph.hidden=!eqOn || !_displayed.hasBands || d.eq!=_displayed.eq;
    _eqPower.enabled=edit && canEdit(d,ChangeEQ);
    _eqPower.state=eqOn ? NSControlStateValueOn : NSControlStateValueOff;
    _eqPower.accessibilityValueDescription=xm6ActiveEQ(_displayed);
    _eqPower.toolTip=xm6CurveSummary(_displayed);
    _eqGraph.toolTip=_eqPower.toolTip;
    NSString *genre=(_displayed.eq==0xa0 && d.eq==0xa0) ? xm6MatchProfile(curveData(_displayed)) : nil;
    NSString *custom=genre ? [@"Custom · " stringByAppendingString:genre] : @"Custom";
    NSMenuItem *customItem=[_eq.menu itemWithTag:0xa0];
    if(![customItem.title isEqualToString:custom]) customItem.title=custom;
    [_eq.menu itemWithTag:0].hidden=eqOn;
    BOOL reversible=eqOn && d.hasBands && xm6EQSet(d.eq) && canEdit(d,ChangeBands);
    syncPicker(_eq,d.eq,edit && reversible);
    _eq.toolTip=mode==0 ? (eqOn ? @"Select a headphone preset or preview a profile" : @"Turn on Equalizer to edit") : @"Select Standard to change the equalizer";
    _editEQ.enabled=edit && reversible;
    _editEQ.toolTip=eqOn ? xm6CurveSummary(_displayed) : @"Turn on Equalizer to edit";
    if(eqOn && !reversible) _eq.toolTip=_editEQ.toolTip=@"Preview requires a restorable preset and all ten band values.";
    if((d.eq==0 || mode==1 || mode==2) && !_editor.hidden) [self endEditingSound];
    [_editor enableChanges:!_resettingPreview && valid && (edit || moving==ChangeBands || moving==ChangeEQ) && eqOn && canEdit(d,ChangeBands)];
    _chat.enabled=edit && canEdit(d,ChangeChat);
    _chat.state=d.modes.chat==1 ? NSControlStateValueOn : NSControlStateValueOff;
    _chat.toolTip=d.modes.chat<0 ? @"Status unavailable" : @"Pause playback when you speak";
    _pause.enabled=edit && canEdit(d,ChangePause);
    _pause.state=d.pause==1 ? NSControlStateValueOn : NSControlStateValueOff;
    _autoPowerOff.enabled=edit && canEdit(d,ChangeAutoPowerOff);
    _autoPowerOff.state=d.autoPowerOff==1 ? NSControlStateValueOn : NSControlStateValueOff;
    _autoPowerOff.accessibilityValueDescription=autoPowerOffName(d.autoPowerOff);
    _autoPowerOff.toolTip=d.autoPowerOff<0 ? @"Status unavailable" : _autoPowerOff.accessibilityHelp;
    [self layoutSections];
}
// Build on demand from the latest confirmed report. Never copy an
// optimistic slider position or an old wear timer into a diagnostic.
- (NSString *)summary {
    Detail d=_displayed;
    int mode=listeningMode(d.modes);
    NSString *volume=d.volume<0 ? @"—" : [NSString stringWithFormat:@"%d%%",(int)lround(100.*d.volume/30)];
    NSString *level=d.level<0 ? @"—" : [NSString stringWithFormat:@"%d/20",d.level];
    return [NSString stringWithFormat:@"Sony WH-1000XM6 · %@\n%@ · %@\n%@\nNoise Control: %@\nAmbient Level: %@\nFocus on Voice: %@\nVolume: %@\nListening Mode: %@\nEqualizer: %@\nSpeak-to-Chat: %@\nPause on Removal: %@\nAuto Power Off: %@\n%@",finishName(d.finish),_wear.stringValue,_elapsed.stringValue,_power.stringValue,noiseName(d.mode),level,d.voice<0?@"—":d.voice?@"On":@"Off",volume,listeningName(mode),xm6CurveSummary(d),d.modes.chat<0?@"—":d.modes.chat?@"On":@"Off",d.pause<0?@"—":d.pause?@"On":@"Off",autoPowerOffName(d.autoPowerOff),_readingTime];
}
@end
