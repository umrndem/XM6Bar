#pragma once
#import "graph.h"
#import "eqexit.h"
// The opening snapshot, the user's preview and headset telemetry are distinct.
// A preview echo confirms what is audible. Only Apply accepts that preview.
@interface CurveEditor : WearView
@property NSMutableArray<NSSlider *> *bands;
@property NSMutableArray<NSTextField *> *numbers;
@property NSTextField *heading,*original,*hint;
@property Detail baseline;
@property int targetPreset;
@property(copy) NSData *curve;
@property NSTimer *motion;
@property BOOL confirmed,failed,deferredReading,resetOnRelease;
@property(copy) void (^commit)(void);
@property(copy) void (^resetPreview)(void);
- (void)previewPreset:(Detail)d;
- (void)previewFailed;
@property NSButton *apply,*back,*reset;
@property EQExitPrompt *prompt;
@property(weak) NSView *promptHost;
@property NSUserDefaults *backDefaults;
@property BOOL selectingPreset;
@property(copy) void (^promptVisible)(BOOL);
- (EQBackAction)backAction;
- (void)resetBackAction:(id)sender;
- (void)cancelExit:(id)sender;
- (void)goBack:(id)sender;
- (BOOL)canApply;
@property EQGraph *graph;
@property NSTextField *active;
@property Detail device;
@property BOOL draft;
@property(nonatomic) BOOL sendingBands;
@property NSMenuItem *savedHeader,*savedSeparator,*recoveryItem;
@property(copy) NSData *recoveryCurve;
- (void)previewProfile:(NSString *)name;
- (void)syncDevice:(Detail)d;
- (void)resetToDevice:(id)sender;
@property NSPopUpButton *save,*load;
@property NSTextField *note;
@property(copy) void (^send)(NSData *);
@property(copy) void (^dismiss)(void);
@property BOOL ready;
- (void)start:(Detail)d;
- (void)enableChanges:(BOOL)enabled;
@end
@implementation CurveEditor
- (instancetype)initWithFrame:(NSRect)frame {
    if(!(self=[super initWithFrame:frame])) return nil;
    _bands=[NSMutableArray array]; _numbers=[NSMutableArray array];
    _back=[NSButton buttonWithTitle:@"Back" image:symbol(@"chevron.left",12) target:self action:@selector(goBack:)];
    _back.bordered=NO; _back.frame=NSMakeRect(14,0,68,30); [self addSubview:_back];
    _heading=textAt(self,@"Equalizer",NSMakeRect(100,4,164,24),16,NSFontWeightSemibold,NSColor.labelColor);
    _heading.alignment=NSTextAlignmentCenter;
    _heading.wantsLayer=YES;
    _reset=[NSButton buttonWithTitle:@"Revert" target:self action:@selector(resetToDevice:)];
    _reset.frame=NSMakeRect(275,0,75,29);
    _reset.toolTip=@"Restore the EQ from before this preview";
    [self addSubview:_reset];
    _active=textAt(self,@"",NSMakeRect(19,39,201,20),13,NSFontWeightMedium,NSColor.labelColor);
    _graph=[[EQGraph alloc] initWithFrame:NSMakeRect(225,33,119,28)];
    [self addSubview:_graph];
    [_graph setAccessibilityElement:NO];
    SoundGroup *sliders=groupAt(self,106,161,@[]);
    NSArray *names=xm6Frequencies();
    __weak CurveEditor *weakSelf=self;
    for(int i=0;i<10;i++) {
        CGFloat x=24+32*i;
        NSTextField *val=textAt(sliders,@"0",NSMakeRect(x-16,9,32,17),12,NSFontWeightMedium,NSColor.labelColor);
        val.font=[NSFont monospacedDigitSystemFontOfSize:12 weight:NSFontWeightMedium];
        [val setAccessibilityElement:NO];
        val.alignment=NSTextAlignmentCenter; [_numbers addObject:val];
        AudioSlider *band=[[AudioSlider alloc] initWithFrame:NSMakeRect(x-13,29,26,102)];
        band.vertical=YES; band.minValue=-6; band.maxValue=6; band.intValue=0;
        band.tag=i; band.continuous=YES; band.altIncrementValue=1; band.target=self; band.action=@selector(moved:);
        band.accessibilityLabel=xm6FrequencyLabel(i);
        band.accessibilityHelp=@"Adjust the gain from minus six to plus six.";
        band.dragFinished=^{
            CurveEditor *editor=weakSelf;
            if(!editor.resetOnRelease) return;
            editor.resetOnRelease=NO;
            if(!editor.hidden) [editor resetToDevice:nil];
        };
        [sliders addSubview:band]; [_bands addObject:band];
        NSTextField *hz=textAt(sliders,names[i],NSMakeRect(x-16,136,32,17),11,NSFontWeightMedium,NSColor.secondaryLabelColor);
        hz.alignment=NSTextAlignmentCenter; [hz setAccessibilityElement:NO];
    }
    _load=[self profileMenu:NO]; _save=[self profileMenu:YES];
    _original=textAt(self,@"",NSMakeRect(19,288,180,21),13,NSFontWeightMedium,NSColor.labelColor);
    _apply=[NSButton buttonWithTitle:@"Apply" target:self action:@selector(applyDraft:)];
    _apply.frame=NSMakeRect(206,280,144,34);
    _apply.bezelColor=NSColor.controlAccentColor;
    _apply.toolTip=@"Keep the preview on your XM6";
    [self addSubview:_apply];
    _note=textAt(self,@"",NSMakeRect(12,321,340,18),12,NSFontWeightRegular,NSColor.labelColor);
    _note.alignment=NSTextAlignmentCenter;
    _backDefaults=NSUserDefaults.standardUserDefaults;
    _hint=textAt(self,@"",NSMakeRect(8,343,348,19),11.5,NSFontWeightRegular,NSColor.secondaryLabelColor);
    _hint.alignment=NSTextAlignmentCenter;
    _note.wantsLayer=_active.wantsLayer=_graph.wantsLayer=YES;
    return self;
}
- (NSString *)profileKey:(NSInteger)i { return [NSString stringWithFormat:@"MacEQProfile%ld",(long)i]; }
- (NSPopUpButton *)profileMenu:(BOOL)save {
    NSPopUpButton *button=[[NSPopUpButton alloc] initWithFrame:NSMakeRect(save ? 206 : 14,66,save ? 144 : 184,31) pullsDown:YES];
    button.autoenablesItems=NO;
    [button addItemWithTitle:save ? @"Save on Mac" : @"Choose Profile"];
    button.accessibilityLabel=save ? @"Save on Mac" : @"Equalizer profiles";
    if(!save) {
        for(NSString *name in xm6ProfileNames()) {
            NSMenuItem *it=[[NSMenuItem alloc] initWithTitle:name action:@selector(pickGenre:) keyEquivalent:@""];
            it.target=self; it.representedObject=name;
            it.toolTip=[NSString stringWithUTF8String:xm6Profile(name)->description];
            [button.menu addItem:it];
        }
        _recoveryItem=[button.menu addItemWithTitle:@"Previous Custom" action:@selector(recoverCurve:) keyEquivalent:@""];
        _recoveryItem.target=self;
        _recoveryItem.hidden=YES;
        _recoveryItem.toolTip=@"Preview the Custom curve from before an interrupted edit";
        _savedSeparator=NSMenuItem.separatorItem;
        [button.menu addItem:_savedSeparator];
        _savedHeader=[button.menu addItemWithTitle:@"Saved on This Mac" action:nil keyEquivalent:@""];
        _savedHeader.enabled=NO;
    }
    for(int i=1;i<=5;i++) {
        NSMenuItem *it=[[NSMenuItem alloc] initWithTitle:[NSString stringWithFormat:@"Profile %d",i] action:save ? @selector(saveProfile:) : @selector(loadProfile:) keyEquivalent:@""];
        it.tag=i; it.target=self; [button.menu addItem:it];
    }
    [self addSubview:button]; return button;
}
- (NSData *)storedCurve:(NSInteger)i {
    if(i<1 || i>5) return nil;
    return [NSUserDefaults.standardUserDefaults dataForKey:[self profileKey:i]];
}
- (void)updateSlots {
    BOOL any=NO;
    for(int i=1;i<=5;i++) {
        NSData *gains=[self storedCurve:i];
        BOOL valid=xm6EQSetBands(gains)!=nil;
        [_load.menu itemWithTag:i].enabled=valid;
        [_load.menu itemWithTag:i].hidden=!valid;
        any |= valid;
        [_save.menu itemWithTag:i].title=[NSString stringWithFormat:valid ? @"Replace Profile %d" : @"Save as Profile %d",i];
    }
    _savedHeader.hidden=_savedSeparator.hidden=!any;
    _recoveryItem.hidden=!xm6EQSetBands(_recoveryCurve);
}
- (void)showValue:(NSInteger)i gain:(int)gain {
    NSSlider *band=_bands[i];
    NSString *step=gain ? [NSString stringWithFormat:@"%+d",gain] : @"0";
    _numbers[i].stringValue=step;
    _numbers[i].textColor=gain ? NSColor.labelColor : NSColor.secondaryLabelColor;
    band.accessibilityValueDescription=step;
    band.toolTip=[NSString stringWithFormat:@"%@  ·  %@",xm6FrequencyLabel(i),step];
}
// Animation changes presentation only. The complete target curve is already
// available for radio writes, Apply and the next drag on the very first frame.
- (BOOL)canAnimate {
    return self.window.visible && !self.hiddenOrHasHiddenAncestor &&
        !NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion;
}
- (void)loadCurve:(NSData *)gains animated:(BOOL)animated {
    [_motion invalidate]; _motion=nil;
    NSData *previous=_curve;
    self.curve=xm6EQSetBands(gains) ? gains : nil;
    const int8_t *v=_curve.bytes;
    const int8_t *old=previous.bytes;
    BOOL animate=v && animated && [self canAnimate];
    NSMutableArray<NSNumber *> *start=animate ? [NSMutableArray arrayWithCapacity:10] : nil;
    for(int i=0;i<10;i++) {
        NSSlider *band=_bands[i];
        if(animate) [start addObject:@(band.doubleValue)];
        else if(band.doubleValue!=(v ? v[i] : 0)) band.intValue=v ? v[i] : 0;
        if(v) {
            if(!old || old[i]!=v[i]) [self showValue:i gain:v[i]];
        }
        else {
            _numbers[i].stringValue=@"—";
            _numbers[i].textColor=NSColor.secondaryLabelColor;
            band.accessibilityValueDescription=@"Unavailable";
            band.toolTip=@"Band unavailable";
        }
    }
    if(!animate) return;
    double began=CACurrentMediaTime();
    __weak CurveEditor *weakSelf=self;
    _motion=[NSTimer timerWithTimeInterval:1./60 repeats:YES block:^(NSTimer *timer) {
        CurveEditor *editor=weakSelf;
        if(editor.motion!=timer) { [timer invalidate]; return; }
        double t=[editor canAnimate] ? MIN(1.,(CACurrentMediaTime()-began)/.20) : 1.;
        double ease=1-(1-t)*(1-t)*(1-t);
        const int8_t *end=editor.curve.bytes;
        for(int i=0;i<10;i++) {
            double from=start[i].doubleValue;
            editor.bands[i].doubleValue=from+(end[i]-from)*ease;
        }
        if(t>=1) { [timer invalidate]; editor.motion=nil; }
    }];
    [NSRunLoop.mainRunLoop addTimer:_motion forMode:NSRunLoopCommonModes];
}
- (void)updateProfileTitle:(NSString *)name {
    NSString *title=name ?: @"Choose Profile";
    if([[_load itemAtIndex:0].title isEqualToString:title]) return;
    [_load itemAtIndex:0].title=title;
    for(NSMenuItem *it in _load.menu.itemArray) {
        if(it.representedObject || it.tag>0) it.state=[it.title isEqualToString:name] ? NSControlStateValueOn : NSControlStateValueOff;
    }
}
- (BOOL)matchesTarget:(Detail)d {
    return d.eq==_targetPreset && d.hasBands && [_curve isEqualToData:curveData(d)];
}
- (BOOL)canApply {
    return _ready && _curve && _baseline.hasBands && _draft && !_failed && !_sendingBands &&
        !_selectingPreset && _confirmed && [self matchesTarget:_device];
}
- (void)updateControls {
    BOOL editing=!_prompt.superview;
    BOOL canPreview=editing && _ready && _curve && _baseline.hasBands;
    _back.enabled=editing;
    _save.enabled=editing && _curve!=nil;
    _load.enabled=canPreview;
    for(NSSlider *band in _bands) if(band.enabled!=canPreview) band.enabled=canPreview;
    _reset.enabled=canPreview && (_draft || _failed);
    _apply.enabled=editing && [self canApply];
    if(!editing) {
        _prompt.save.enabled=[self canApply];
        _prompt.message.stringValue=_prompt.save.enabled ?
            @"Save keeps this EQ on your headphones.\nDiscard restores your previous EQ." :
            @"Save needs a matching EQ reading.\nCancel to edit or discard changes.";
    }
    NSString *title=_draft ? @"Preview" : @"Equalizer";
    if(![_heading.stringValue isEqualToString:title]) {
        fadeChange(_heading);
        _heading.stringValue=title;
    }
}
- (void)setSendingBands:(BOOL)sending {
    if(_sendingBands==sending) return;
    _sendingBands=sending;
    if(!sending && _deferredReading) [self syncDevice:_device];
    [self updateControls];
}
- (void)syncDevice:(Detail)d {
    BOOL changed=_device.eq!=d.eq || _device.hasBands!=d.hasBands ||
        (d.hasBands && memcmp(d.gains,_device.gains,sizeof d.gains));
    _device=d;
    _confirmed=[self matchesTarget:d];
    // A preset switch may briefly report the old Custom curve. Don't replace
    // the preview sliders or label that temporary reading as the new profile.
    if(changed) _deferredReading=YES;
    if(_deferredReading && (!_sendingBands || _confirmed)) {
        _deferredReading=NO;
        NSString *current=[@"On XM6  ·  " stringByAppendingString:xm6ActiveEQ(d)];
        if(![_active.stringValue isEqualToString:current]) {
            fadeChange(_active);
            _active.stringValue=current;
        }
        _active.toolTip=xm6CurveSummary(d);
        [_graph displayReading:d];
    }
    [self updateControls];
}
- (void)showOriginal:(BOOL)animated {
    _draft=_failed=_confirmed=_resetOnRelease=NO;
    _targetPreset=_baseline.eq;
    NSData *original=curveData(_baseline);
    [self loadCurve:original animated:animated];
    [self updateProfileTitle:_targetPreset==0xa0 ? xm6MatchProfile(original) : nil];
    _note.stringValue=original ? @"Changes play as you adjust the bands." : @"Band values unavailable.";
    [self updateControls];
}
- (void)resetToDevice:(id)sender {
    (void)sender;
    if(!_reset.enabled || !_resetPreview) return;
    [self showOriginal:YES];
    _resetPreview();
}
- (void)start:(Detail)d {
    [self cancelExit:nil];
    [self updateBackHint];
    _selectingPreset=NO;
    [self updateSlots];
    if(d.eq<=0 || !xm6EQSet(d.eq) || !xm6EQSetBands(curveData(d))) d.hasBands=NO;
    _baseline=d;
    _original.stringValue=[@"Original  ·  " stringByAppendingString:xm6ActiveEQ(d)];
    _original.toolTip=xm6CurveSummary(d);
    _device=(Detail){.eq=-2};
    _sendingBands=NO;
    _ready=d.hasBands && d.eq>0 && canEdit(d,ChangeBands);
    [self showOriginal:NO];
    [self syncDevice:d];
}
- (void)previewPreset:(Detail)d {
    if(!_baseline.hasBands || !d.hasBands || d.eq<=0 || !xm6EQSet(d.eq) || !xm6EQSetBands(curveData(d))) return;
    _targetPreset=d.eq;
    _failed=NO;
    [self loadCurve:curveData(d) animated:YES];
    _draft=![self matchesTarget:_baseline];
    [self updateProfileTitle:d.eq==0xa0 ? xm6MatchProfile(_curve) : nil];
    _note.stringValue=@"Adjust a band to customize this preset.";
    [self syncDevice:d];
}
- (void)previewFailed {
    _failed=YES;
    _confirmed=NO;
    _note.stringValue=@"Move a band or choose a profile to try again.";
    [self updateControls];
}
- (void)previewCurve:(NSData *)curve name:(NSString *)name hint:(NSString *)hint animated:(BOOL)animated {
    if(!_load.enabled || !_send || !xm6EQSetBands(curve)) return;
    if(!_failed && [_curve isEqualToData:curve]) return;
    if(animated) _resetOnRelease=NO;
    if(!_resetOnRelease && [curve isEqualToData:curveData(_baseline)]) {
        [self resetToDevice:nil];
        return;
    }
    _draft=YES;
    _failed=_confirmed=NO;
    _targetPreset=0xa0;
    if(animated) fadeChange(_note);
    [self loadCurve:curve animated:animated];
    [self updateControls];
    [self updateProfileTitle:name];
    _note.stringValue=hint;
    _send(curve);
}
- (void)previewProfile:(NSString *)name {
    const EQProfile *profile=xm6Profile(name);
    if(profile) [self previewCurve:xm6ProfileCurve(name) name:name hint:[NSString stringWithUTF8String:profile->description] animated:YES];
}
- (void)pickGenre:(NSMenuItem *)sender { [self previewProfile:sender.representedObject]; }
- (void)enableChanges:(BOOL)enabled {
    if(_ready==enabled) return;
    _ready=enabled;
    [self updateControls];
}
- (void)saveProfile:(NSMenuItem *)it {
    if(!_save.enabled || it.tag<1 || it.tag>5 || !xm6EQSetBands(_curve)) return;
    [NSUserDefaults.standardUserDefaults setObject:_curve forKey:[self profileKey:it.tag]];
    [self updateSlots];
    _note.stringValue=[NSString stringWithFormat:@"Saved Profile %ld on this Mac",(long)it.tag];
}
- (void)recoverCurve:(id)sender {
    (void)sender;
    [self previewCurve:_recoveryCurve name:@"Previous Custom" hint:@"Apply to restore your previous Custom EQ." animated:YES];
}
- (void)loadProfile:(NSMenuItem *)it {
    [self previewCurve:[self storedCurve:it.tag] name:it.title hint:@"Previewing your saved profile." animated:YES];
}
- (EQBackAction)backAction {
    NSInteger choice=[_backDefaults integerForKey:EQBackKey];
    return choice==EQBackSave || choice==EQBackDiscard ? choice : EQBackAsk;
}
- (void)updateBackHint {
    EQBackAction action=self.backAction;
    _hint.stringValue=action==EQBackSave ? @"Apply or Back keeps the confirmed EQ." :
        action==EQBackDiscard ? @"Apply keeps this EQ. Back discards the preview." :
        @"Apply keeps this EQ. Back asks before leaving.";
    _back.toolTip=action==EQBackSave ? @"Go back and save the preview" :
        action==EQBackDiscard ? @"Go back and discard the preview" : @"Go back";
}
- (void)resetBackAction:(id)sender {
    (void)sender;
    [_backDefaults removeObjectForKey:EQBackKey];
    [self updateBackHint];
}
- (void)cancelExit:(id)sender {
    (void)sender;
    if(!_prompt.superview) return;
    [_prompt removeFromSuperview];
    _prompt.remember.state=NSControlStateValueOff;
    if(_promptVisible) _promptVisible(NO);
    [self updateControls];
    if(sender) {
        reveal(self,0,4);
        if(NSApp.fullKeyboardAccessEnabled) [self.window makeFirstResponder:_back];
    }
}
- (void)confirmExit:(NSButton *)sender {
    if(!_prompt.superview || !sender.enabled || self.hidden) return;
    BOOL save=sender==_prompt.save;
    BOOL remember=_prompt.remember.state==NSControlStateValueOn;
    if(save) [self applyDraft:sender];
    else if(sender==_prompt.discard && _dismiss) _dismiss();
    // Both actions close the editor synchronously on acceptance. A stale
    // session can still reject Save between the last repaint and the click.
    if(remember && self.hidden) [_backDefaults setInteger:(save ? EQBackSave : EQBackDiscard) forKey:EQBackKey];
}
- (void)goBack:(id)sender {
    (void)sender;
    if(self.hidden) return;
    if(_prompt.superview) { [self cancelExit:_prompt.cancel]; return; }
    if((!_draft && !_selectingPreset) || self.backAction==EQBackDiscard) {
        if(_dismiss) _dismiss();
        return;
    }
    if(self.backAction==EQBackSave && self.canApply) {
        [self applyDraft:nil];
        if(self.hidden) return;
    }
    if(!_prompt) {
        _prompt=[[EQExitPrompt alloc] initWithFrame:self.bounds];
        _prompt.cancel.target=_prompt.discard.target=_prompt.save.target=self;
        _prompt.cancel.action=@selector(cancelExit:);
        _prompt.save.action=_prompt.discard.action=@selector(confirmExit:);
    }
    [_prompt presentIn:_promptHost ?: self.superview ?: self];
    if(_promptVisible) _promptVisible(YES);
    [self updateControls];
    [self.window makeFirstResponder:NSApp.fullKeyboardAccessEnabled ? _prompt.cancel : nil];
}
- (void)moved:(NSSlider *)sender {
    if(!sender.enabled || sender.tag<0 || sender.tag>=10 || sender!=_bands[sender.tag] || !_curve) return;
    int8_t gains[10];
    [_curve getBytes:gains length:sizeof gains];
    int gain=(int)lround(sender.doubleValue);
    if(_motion) [self loadCurve:_curve animated:NO];
    sender.intValue=gain;
    if(gains[sender.tag]==gain) return;
    gains[sender.tag]=(int8_t)gain;
    NSData *next=[NSData dataWithBytes:gains length:sizeof gains];
    // A rollback can need a preset switch and disable all sliders. Crossing
    // the original value mid-drag should remain audible without freezing it.
    _resetOnRelease=((AudioSlider *)sender).trackingDrag && [next isEqualToData:curveData(_baseline)];
    [self previewCurve:next name:xm6MatchProfile(next) ?: @"Custom" hint:@"Changes play as you adjust the bands." animated:NO];
}
- (void)applyDraft:(id)sender {
    if(_prompt.superview && sender!=_prompt.save) return;
    if([self canApply] && _commit) _commit();
}
@end
