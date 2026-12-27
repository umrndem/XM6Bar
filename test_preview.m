// Drive the real editor and action queue with a deterministic fake headset.
// No real menu extra, radio connection, app preferences or output device.
#define XM6_TEST_PANEL
#define main menu_main
#include "menu.m"
#undef main
#include <assert.h>

@interface PreviewHost : NSObject
@property(getter=isShown) BOOL shown;
@end
@implementation PreviewHost
- (void)close { self.shown=NO; }
@end
@interface PreviewBar : NSObject
@property(getter=isVisible) BOOL visible;
@property NSButton *button;
@end
@implementation PreviewBar
@end
static void settle(void) {
    [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.018]];
}
static void report(int preset, NSData *bands) {
    UInt8 eq[14]={0x59,4,(UInt8)preset,0};
    if(bands) {
        NSData *payload=xm6EQSetBands(bands);
        assert(payload);
        [payload getBytes:eq length:14]; eq[0]=0x59; eq[2]=preset;
    }
    details(eq,bands ? 14 : 4,activeSession);
    settle();
}
static AudioAction *take(PreviewStep step) {
    assert(pending && preview && preview.step==step && panel.busy);
    AudioAction *action=takeChange(activeSession);
    assert(action==pending);
    return action;
}
static void confirm(AudioAction *action,NSData *stored) {
    assert(action && !action.cancelled);
    if(action.kind==ChangeEQ) {
        assert(action.selectForPreview && stored.length==10);
        action.selectedBands=stored;
        report(action.value,stored);
    } else {
        assert(action.previewBands && action.kind==ChangeBands && action.gains.length==10);
        report(0xa0,action.gains);
    }
    completeChange(action,YES);
    settle();
}
static void openEditor(void) {
    assert(!pending && !preview);
    [panel customize:nil];
    assert(preview && !panel.editor.hidden && !panel.editor.apply.enabled);
}
int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyProhibited];
        PreviewBar *bar=[PreviewBar new]; bar.button=[NSButton new];
        item=(NSStatusItem *)bar;
        panel=[WearPanel new]; (void)panel.view;
        NSString *suite=NSUUID.UUID.UUIDString;
        panel.editor.backDefaults=[[NSUserDefaults alloc] initWithSuiteName:suite];
        panel.change=^(Control kind,int value){submitChange(kind,value,nil);};
        PreviewHost *host=[PreviewHost new]; host.shown=YES;
        popover=(XM6Window *)host;
        configurePreview();
        activeSession=41; readerSession=41; lastRead=now(); panelOpen=true;
        sound=emptyDetail(); sound.finish=1;
        UInt8 bgm[]={0xe7,9,1,1},cinema[]={0xe7,4,1};
        assert(acceptDetail(&sound,bgm,sizeof bgm) && acceptDetail(&sound,cinema,sizeof cinema));
        show(Worn);
        NSData *rock=xm6ProfileCurve(@"Rock"), *jazz=xm6ProfileCurve(@"Jazz"), *saved=xm6ProfileCurve(@"Vocal");
        report(0xa0,saved);
        openEditor();
        [panel.editor previewProfile:@"Jazz"];
        AudioAction *play=take(PlayingCurve);
        assert([play.gains isEqualToData:jazz] && !panel.editor.apply.enabled);
        confirm(play,nil);
        assert(panel.editor.apply.enabled && panel.editor.draft);
        [panel.editor goBack:nil];
        EQExitPrompt *prompt=panel.editor.prompt;
        assert(prompt.superview==panel.view && !panel.editor.hidden && prompt.save.enabled);
        assert(!panel.editor.back.enabled && !panel.editor.apply.enabled && !panel.more.enabled);
        assert(!prompt.remember.state && !panel.editor.bands[0].enabled);
        prompt.remember.state=NSControlStateValueOn;
        [panel.editor cancelExit:prompt.cancel];
        assert(!prompt.superview && panel.editor.backAction==EQBackAsk && !prompt.remember.state);
        assert(panel.editor.apply.enabled && panel.editor.draft && panel.more.enabled);
        assert(!pending && [panel.editor.curve isEqualToData:jazz]);
        [panel.editor goBack:nil];
        assert(!prompt.remember.state);
        [panel.editor confirmExit:prompt.discard];
        assert(panel.editor.hidden);
        AudioAction *restore=take(RestoringCurve);
        assert(restore.restoringBands && [restore.gains isEqualToData:saved]);
        confirm(restore,nil);
        assert(!preview && !pending && [curveData(sound) isEqualToData:saved]);
        openEditor();
        [panel.editor previewProfile:@"Rock"];
        confirm(take(PlayingCurve),nil);
        [panel.editor applyDraft:nil];
        assert(!pending && !preview && panel.editor.hidden && [curveData(sound) isEqualToData:rock]);
        puts("PASS live preview, Cancel leaves changes intact, Discard rolls back, Apply skips the prompt");

        report(0x30,jazz);
        openEditor();
        [panel.editor previewProfile:@"Rock"];
        AudioAction *select=take(ReadingCustom);
        [panel.editor previewProfile:@"Vocal"];
        assert(pending==select && !preview.saved);
        confirm(select,rock);
        play=take(PlayingCurve);
        assert([play.gains isEqualToData:saved] && [preview.saved isEqualToData:rock]);
        confirm(play,nil);
        [panel.editor resetToDevice:nil];
        confirm(take(RestoringCurve),nil);
        restore=take(RestoringPreset);
        assert(restore.value==0x30 && [curveData(sound) isEqualToData:rock]);
        confirm(restore,jazz);
        assert(!panel.editor.hidden && panel.editor.ready && !panel.editor.draft && !pending && sound.eq==0x30);
        [panel.editor goBack:nil];
        assert(!preview && !pending);
        puts("PASS original Sony preset and hidden Custom gains both restored after rapid edits and Revert");

        [panel.eq selectItemWithTag:0x31]; [panel changed:panel.eq];
        assert(!panel.editor.hidden);
        [panel.editor goBack:nil];
        assert(prompt.superview && !prompt.save.enabled && !panel.editor.load.enabled);
        confirm(take(SelectingPreset),rock);
        assert(prompt.save.enabled && !panel.editor.apply.enabled && panel.editor.targetPreset==0x31);
        [panel.editor confirmExit:prompt.discard];
        confirm(take(RestoringPreset),jazz);
        assert(!pending && !preview && sound.eq==0x30);
        openEditor();
        [panel.editor previewProfile:@"Vocal"];
        select=take(ReadingCustom);
        report(0xa0,nil);
        completeChange(select,NO); settle();
        assert(!preview.wrote && !preview.saved);
        confirm(take(RestoringPreset),jazz);
        assert(!pending && !panel.editor.apply.enabled && panel.editor.failed);
        [panel.editor goBack:nil];
        assert(prompt.superview && !prompt.save.enabled);
        [panel.editor confirmExit:prompt.discard];
        assert(!pending && !preview);
        puts("PASS Sony preset audition, missing Custom snapshot blocks overwrite and restores factory selection");

        report(0xa0,saved); openEditor();
        panel.editor.bands[0].intValue=3; [panel.editor moved:panel.editor.bands[0]];
        AudioAction *early=take(PlayingCurve);
        panel.editor.bands[0].intValue=4; [panel.editor moved:panel.editor.bands[0]];
        assert(early.cancelled);
        play=take(PlayingCurve);
        assert(((int8_t *)play.gains.bytes)[0]==4);
        panelOpen=false; host.shown=NO;
        returnPreview(YES);
        completeChange(early,NO); settle();
        assert(pending==play && preview.exiting);
        confirm(play,nil);
        restore=take(RestoringCurve);
        assert([restore.gains isEqualToData:saved]);
        confirm(restore,nil);
        assert(!pending && !preview);
        host.shown=YES; panelOpen=true; repaint();
        openEditor(); [panel.editor previewProfile:@"Jazz"];
        [panel.editor goBack:nil]; assert(prompt.superview);
        report(0,nil);
        assert(!preview && !pending && !panel.busy && panel.editor.hidden && sound.eq==0 && !prompt.superview);
        report(0xa1,saved); assert(!panel.editEQ.enabled);
        report(0xa0,nil); assert(!panel.editEQ.enabled);
        report(0xa0,saved); openEditor(); [panel.editor previewProfile:@"Rock"];
        [panel.editor goBack:nil]; assert(prompt.superview);
        endSession(41); settle();
        assert(!pending && !preview && !changeWaiting && panel.editor.hidden && !prompt.superview);
        assert([panel.editor.recoveryCurve isEqualToData:saved]);
        activeSession=42; readerSession=42; lastRead=now();
        assert(acceptDetail(&sound,bgm,sizeof bgm) && acceptDetail(&sound,cinema,sizeof cinema));
        show(Worn); report(0xa0,rock); openEditor();
        assert(!pending && !changeWaiting && !panel.editor.recoveryItem.hidden);
        [panel.editor recoverCurve:nil];
        confirm(take(PlayingCurve),nil);
        [panel.editor applyDraft:nil];
        assert(!preview && !pending && !panel.editor.recoveryCurve && [curveData(sound) isEqualToData:saved]);
        puts("PASS dismiss during a drag, external Off, read-only slots and no replay across disconnect");
        puts("PASS explicit recovery after interruption without changing the five saved profiles");
        openEditor(); [panel.editor previewProfile:@"Rock"];
        play=take(PlayingCurve);
        [panel.editor goBack:nil];
        assert(prompt.superview && !prompt.save.enabled);
        prompt.remember.state=NSControlStateValueOn;
        [panel.editor confirmExit:prompt.save];
        assert(!panel.editor.hidden && panel.editor.backAction==EQBackAsk && pending==play);
        [panel.editor cancelExit:prompt.cancel];
        assert(!prompt.superview && panel.editor.draft && !panel.editor.apply.enabled && pending==play);
        confirm(play,nil);
        assert(panel.editor.apply.enabled && [panel.editor.curve isEqualToData:rock]);
        [panel options:nil]; [panel showWearLog:nil];
        assert(panel.page==WearPage && panel.mainContent.hidden && preview && !pending);
        [panel backPage:nil]; [panel backPage:nil];
        assert(panel.page==SoundPage && !panel.mainContent.hidden && !panel.editor.hidden);
        assert(panel.editor.apply.enabled && [panel.editor.curve isEqualToData:rock] && preview && !pending);
        puts("PASS opening a log and returning preserves the confirmed EQ preview");
        [panel.editor goBack:nil];
        assert(prompt.superview && !prompt.remember.state && prompt.save.enabled);
        prompt.remember.state=NSControlStateValueOn;
        lastRead=now()-4;
        [panel.editor confirmExit:prompt.save];
        assert(preview && prompt.superview && panel.editor.backAction==EQBackAsk);
        lastRead=now();
        [panel.editor confirmExit:prompt.save];
        assert(!pending && !preview && panel.editor.hidden && !prompt.superview);
        assert([curveData(sound) isEqualToData:rock]);
        panel.editor.backDefaults=[[NSUserDefaults alloc] initWithSuiteName:suite];
        assert(panel.editor.backAction==EQBackSave);
        openEditor(); [panel.editor previewProfile:@"Vocal"];
        [panel.editor goBack:nil]; // A remembered Save must still wait for matching data.
        assert(prompt.superview && !prompt.save.enabled && pending);
        confirm(take(PlayingCurve),nil);
        assert(prompt.save.enabled && !panel.editor.bands[0].enabled && !panel.editor.load.enabled);
        [panel.editor goBack:nil]; // Escape a second time cancels the prompt.
        assert(!prompt.superview && panel.editor.apply.enabled);
        [panel.editor goBack:nil];
        assert(!prompt.superview && !preview && !pending && [curveData(sound) isEqualToData:saved]);
        [panel.editor resetBackAction:nil];
        assert(panel.editor.backAction==EQBackAsk);
        puts("PASS pending and stale Save blocked, confirmed Save remembered, Cancel retains draft, reset restores Ask");
        openEditor(); [panel.editor previewProfile:@"Jazz"]; confirm(take(PlayingCurve),nil);
        [panel.editor goBack:nil];
        prompt.remember.state=NSControlStateValueOn;
        [panel.editor confirmExit:prompt.discard];
        confirm(take(RestoringCurve),nil);
        panel.editor.backDefaults=[[NSUserDefaults alloc] initWithSuiteName:suite];
        assert(panel.editor.backAction==EQBackDiscard && !preview && !prompt.superview);
        openEditor(); [panel.editor previewProfile:@"Rock"]; confirm(take(PlayingCurve),nil);
        [panel.editor goBack:nil];
        assert(!prompt.superview && panel.editor.hidden);
        confirm(take(RestoringCurve),nil);
        assert([curveData(sound) isEqualToData:saved]);
        openEditor(); [panel.editor previewProfile:@"Jazz"]; confirm(take(PlayingCurve),nil);
        [panel.editor applyDraft:nil];
        assert(!preview && !pending && [curveData(sound) isEqualToData:jazz]);
        [panel.editor.backDefaults removePersistentDomainForName:suite];
        puts("PASS remembered Discard restores exactly, explicit Apply overrides it");
        openEditor(); [panel.editor previewProfile:@"Rock"]; confirm(take(PlayingCurve),nil);
        [panel.editor goBack:nil]; assert(prompt.save.enabled);
        report(0xa0,saved); // A different controller changed the active curve.
        assert(prompt.superview && !prompt.save.enabled && !panel.editor.load.enabled);
        [panel.editor confirmExit:prompt.discard];
        assert(!preview && !pending && !changeWaiting && [curveData(sound) isEqualToData:saved]);
        assert([panel.editor.recoveryCurve isEqualToData:jazz]);
        puts("PASS Discard preserves a newer external EQ and offers recovery instead of overwriting it");
    }
}
