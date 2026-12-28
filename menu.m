#import <AppKit/AppKit.h>
#import <CoreBluetooth/CoreBluetooth.h>
#include <stdatomic.h>
#include "share.h"
#include "panel.h"
#include "glass.h"
#define XM6_MENU
static _Atomic bool done;
static _Atomic double lastRead;
static Detail sound;
static State current=Disconnected;
static double began;
static NSDate *observed;
static NSStatusItem *item;
static int barFinish=-1, barChoice=-1;
static NSImage *barPhoto;
static XM6Window *popover;
static WearPanel *panel;
static CFMessagePortRef service;
static NSString *statusName(State s) {
    return [NSString stringWithUTF8String:label[s]];
}
static BOOL live(State s) {return s==Worn||s==Removed;}
static _Atomic bool panelOpen,changeWaiting;
static unsigned activeSession;
static _Atomic unsigned readerSession;
static AudioAction *pending,*queued;
static Detail fresh(void) { return currentDetail(sound); }
static void cancelPending(void) {
    pending.cancelled=YES;
    pending=nil;
    @synchronized(AudioAction.class) { queued=nil; changeWaiting=false; }
    panel.busy=NO; panel.adjustment=nil;
}
static Detail forDisplay(State state) {
    if(live(state)) return fresh();
    Detail blank=emptyDetail();
    blank.finish=sound.finish;
    return blank;
}
// Ignore polling timestamps. Re-render controls only for values the user can see.
static BOOL sameSettings(Detail a, Detail b) {
    return a.percent==b.percent && a.charge==b.charge && a.finish==b.finish &&
        a.mode==b.mode && a.level==b.level && a.voice==b.voice &&
        a.volume==b.volume && a.pause==b.pause && a.autoPowerOff==b.autoPowerOff &&
        a.eq==b.eq && a.hasBands==b.hasBands &&
        (!a.hasBands || !memcmp(a.gains,b.gains,sizeof a.gains)) &&
        a.modes.bgm==b.modes.bgm && a.modes.room==b.modes.room &&
        a.modes.chat==b.modes.chat && a.modes.cinema==b.modes.cinema &&
        a.modes.bgmAvailable==b.modes.bgmAvailable;
}
static Detail rendered;
static void repaint(void);
#include "preview.h"
static void repaint(void) {
    if(preview && (!live(current) || sound.eq==0 || listeningMode(sound.modes)>0)) {
        rememberInterruptedPreview();
        clearPreview();
        [panel endEditingSound];
        cancelPending();
    }
    if (!live(current) && pending) {
        cancelPending();
    }
    if (current==Disconnected) {
        [popover close];
        item.visible=NO;
        barFinish=barChoice=-1;
        barPhoto=nil;
        sound=emptyDetail();
        return;
    }
    Detail d=rendered=forDisplay(current);
    int choice=displayCode(d.finish);
    if(!barPhoto || barFinish!=d.finish || barChoice!=choice) {
        barFinish=d.finish;
        barChoice=choice;
        barPhoto=menuPhoto(choice);
        item.button.image=barPhoto;
    }
    NSString *title=live(current) ? statusName(current) : @"XM6 …";
    if(![item.button.title isEqualToString:title]) item.button.title=title;
    NSString *access=[@"XM6 Bar, " stringByAppendingString:statusName(current)];
    if(![item.button.accessibilityLabel isEqualToString:access]) item.button.accessibilityLabel=access;
    if(!item.visible) item.visible=YES;
    NSString *power=d.percent>=0 ? [NSString stringWithFormat:@" · %d%% · %@",d.percent,chargeName(d.charge)] : @"";
    NSString *tip=[NSString stringWithFormat:@"WH-1000XM6 · %@%@\n%@",statusName(current),power,noiseName(d.mode)];
    if(![item.button.toolTip isEqualToString:tip]) {
        item.button.accessibilityValue=[NSString stringWithFormat:@"%@%@",noiseName(d.mode),power];
        item.button.toolTip=tip;
    }
    if(popover.shown) [panel refresh:current detail:d since:began at:observed];
}
static void show(State s) {
    if(live(s)) observed=[NSDate date];
    BOOL changed=s!=current;
    if (changed) {began=now(); current=s; [panel recordWear:s];}
    if(changed) repaint();
}
// Only the active channel may refresh the sensor clock. A delayed reply
// from the previous connection must not revive its label or enable writes.
static void updateForSession(State s,unsigned token) {
    if(!token || readerSession!=token) return;
    double received=now();
    dispatch_async(dispatch_get_main_queue(),^{
        if(readerSession!=token || activeSession!=token) return;
        if(live(s)) {
            if(received<lastRead || now()-received>3.5) return;
            lastRead=received;
        }
        show(s);
    });
}
static void update(State s) {
    dispatch_async(dispatch_get_main_queue(),^{ show(s); });
}
static unsigned newSession(void) {
    static unsigned counter;
    unsigned token=++counter;
    readerSession=token;
    dispatch_async(dispatch_get_main_queue(),^{
        cancelPending();
        rememberInterruptedPreview();
        clearPreview();
        [panel endEditingSound];
        panel.lastPreset=0xa0;
        activeSession=token;
        lastRead=0; observed=nil;
        sound=emptyDetail();
        repaint();
    });
    return token;
}
static void endSession(unsigned token) {
    unsigned expected=token;
    atomic_compare_exchange_strong(&readerSession,&expected,0);
    dispatch_async(dispatch_get_main_queue(),^{
        if(activeSession!=token) return;
        rememberInterruptedPreview();
        clearPreview();
        activeSession=0;
        observed=nil;
        [panel endEditingSound];
        cancelPending();
        sound=emptyDetail();
        if(current==Waiting) repaint();
        else if(current!=Disconnected) show(Waiting);
    });
}
static void submitChange(Control kind,int value,NSData *gains) {
    if(!panelOpen || !activeSession || activeSession!=readerSession) return;
    if(preview || kind==ChangeBands || gains) return;
    if(pending && (pending.kind!=kind || !continuousControl(kind))) return;
    if(pending && pending.value==value) return;
    NSArray *plan=planChange(fresh(),kind,value);
    if(!live(current) || now()-lastRead>3.5 || !plan) {
        repaint(); return;
    }
    if(!pending && !plan.count) { repaint(); return; }
    AudioAction *a=[AudioAction new];
    a.kind=kind; a.value=value;
    queueAction(a);
}
static AudioAction *takeChange(unsigned session) {
    @synchronized(AudioAction.class) {
        if(!session || readerSession!=session || !queued || queued.session!=session) return nil;
        AudioAction *a=queued;
        queued=nil; changeWaiting=false;
        return a;
    }
}
static void completeChange(AudioAction *a,BOOL ok) {
    dispatch_async(dispatch_get_main_queue(),^{
        if(activeSession!=a.session || a!=pending) return;
        pending=nil; panel.busy=NO; panel.adjustment=nil;
        if(preview && preview.session==a.session && preview.step!=PreviewIdle) previewFinished(a,ok);
        if(!ok && a.kind==ChangeNoise && sound.mode!=Ambient) sound.mode=AncOrOff;
        repaint();
    });
}
static void details(const UInt8 *b, size_t n,unsigned token) {
    if(!b || n<2 || n>16) return;
    NSData *payload=[NSData dataWithBytes:b length:n];
    dispatch_async(dispatch_get_main_queue(),^{
        if(!token || activeSession!=token || readerSession!=token) return;
        Detail before=sound;
        if(!acceptDetail(&sound,payload.bytes,payload.length)) {
            if(!sameSettings(before,sound)) repaint();
            return;
        }
        if(sound.eqStamp!=before.eqStamp) [panel observePreset:sound.eq];
        if(sound.percent!=before.percent || sound.charge!=before.charge) [panel recordPower:sound];
        if(!sameSettings(rendered,forDisplay(current))) repaint();
    });
}
static void tick(double seconds) {
    double until=now()+seconds;
    do @autoreleasepool {
        double slice=MIN(.25,until-now());
        if(slice>0) [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:slice]];
    } while (!done && now()<until);
}
#include "reader.h"

// Same-user, read-only snapshot for the terminal viewer. No saved history.
// CFMessagePort releases the data returned by its callback.
static CFDataRef snapshot(CFMessagePortRef port, SInt32 msg, CFDataRef data, void *ctx) CF_RETURNS_RETAINED {
    (void)port; (void)data; (void)ctx;
    UInt8 s=(live(current) && now()-lastRead>3.5) ? Waiting : current;
    if(msg==1) return CFDataCreate(NULL,&s,1);
#ifndef XM6_TEST_PANEL
    return NULL;
#else
    // Only offline UI tests use the detailed inspection snapshot.
    if(msg!=2) return NULL;
    Detail d=forDisplay(s);
    NSMutableArray *steps=[NSMutableArray array];
    if(d.hasBands) for(int i=0;i<10;i++) [steps addObject:@(d.gains[i])];
    NSDictionary *response=@{@"eqBands":steps,@"eqProfile":xm6ActiveEQ(d),@"state":statusName(s),@"visible":@(item.visible),
        @"title":(item.visible ? item.button.title : @""),@"percentage":@(d.percent),
        @"barPhoto":@(item.visible && barPhoto && item.button.image==barPhoto && !barPhoto.isTemplate),
        @"barFinish":(barPhoto ? (finishKey(barChoice) ? finishName(barChoice) : @"Black") : @""),
        @"photoSource":(!barPhoto ? @"None" : manualPhoto(d.finish) ? @"Manual" : finishKey(d.finish) ? @"Detected" : @"Default"),
        @"autoPowerOff":@(d.autoPowerOff),
        @"volume":@(d.volume),@"eq":xm6EQName(d.eq),@"chat":@(d.modes.chat),@"reportedBands":@(d.hasBands ? 10 : 0),
        @"listening":listeningName(listeningMode(d.modes)),@"room":@(d.modes.room),@"bgmAvailable":@(d.modes.bgmAvailable),
        @"batteryEvents":@(panel.batteryLog.count),@"wearEvents":@(panel.wearLog.count),
        @"panel":NSStringFromClass(popover.contentView.class) ?: @"",@"pending":@(pending!=nil),
        @"editing":@(!panel.editor.hidden),@"preview":@(preview && panel.editor.draft),
        @"recoveryAvailable":@(panel.editor.recoveryCurve!=nil),
        @"power":chargeName(d.charge),@"mode":noiseName(d.mode),
        @"finishCode":@(d.finish),@"photoOverride":@(manualPhoto(d.finish)!=0),
        @"finish":finishName(d.finish),@"photo":@(item.visible && originalPhoto(displayCode(d.finish))!=nil),@"ambient":@(d.level),@"focus":@(d.voice),@"pause":@(d.pause),
        @"time":(observed && live(s) ? shortTime(observed) : @"")};
    return CFBridgingRetain([NSJSONSerialization dataWithJSONObject:response options:0 error:NULL]);
#endif
}
static void serviceTimer(void) {
    if(live(current) && now()-lastRead>3.5) { show(Waiting); return; }
    if(pending && now()-pending.created>5) {
        AudioAction *expired=pending;
        cancelPending();
        if(preview) previewFinished(expired,NO);
        repaint();
        return;
    }
    if(!live(current)) return;
    if(!sameSettings(rendered,fresh())) repaint();
    else if(popover.shown) [panel refreshClock:current since:began at:observed];
}
#include "connection.h"
@interface WearApp : NSObject<NSApplicationDelegate>
@end
@implementation WearApp
- (void)applicationDidFinishLaunching:(NSNotification *)note {
    (void)note;
    sound=emptyDetail();
    item=[NSStatusBar.systemStatusBar statusItemWithLength:NSVariableStatusItemLength];
    item.visible=NO;
    item.button.target=self;
    item.button.action=@selector(toggle:);
    [item.button sendActionOn:NSEventMaskLeftMouseUp | NSEventMaskRightMouseUp];
    item.button.imagePosition=NSImageLeft;
    item.button.font=[NSFont systemFontOfSize:11.5 weight:NSFontWeightMedium];
    item.button.imageHugsTitle=YES;
    panel=[WearPanel new];
    panel.photoChanged=^{ repaint(); };
    panel.change=^(Control kind,int value){submitChange(kind,value,nil);};
    popover=[[XM6Window alloc] initWithPanel:panel];
    configurePreview();
    popover.handleEscape=^BOOL{
        if(panel.page!=SoundPage) { [panel backPage:nil]; return YES; }
        if(panel.editor.hidden) return NO;
        [panel.editor goBack:nil];
        return YES;
    };
    panel.volumeSlider.dragFinished=panel.levelSlider.dragFinished=^{ if(popover.shown) repaint(); };
    panel.sizeChanged=^(NSSize size){[popover fitContentSize:size];};
    popover.visibility=^(BOOL visible){
        panelOpen=visible;
        if(!visible) {
            returnPreview(YES);
            if(panel.page!=SoundPage) [panel navigate:SoundPage parent:SoundPage];
        }
        [item.button highlight:visible];
    };
    service=CFMessagePortCreateLocal(NULL,SNAPSHOT_PORT,snapshot,NULL,NULL);
    if (service) {
        CFRunLoopSourceRef src=CFMessagePortCreateRunLoopSource(NULL,service,0);
        CFRunLoopAddSource(CFRunLoopGetMain(),src,kCFRunLoopCommonModes);
        CFRelease(src);
    }
    NSTimer *timer=[NSTimer timerWithTimeInterval:.75 repeats:YES block:^(NSTimer *t) {
        (void)t;
        serviceTimer();
        // A denial should never leave a completely invisible background app.
        if(!live(current)) checkBluetoothAccess();
    }];
    timer.tolerance=.15;
    [NSRunLoop.mainRunLoop addTimer:timer forMode:NSRunLoopCommonModes];
    [NSWorkspace.sharedWorkspace.notificationCenter addObserver:self selector:@selector(wake:) name:NSWorkspaceDidWakeNotification object:nil];
    [NSThread detachNewThreadWithBlock:^{
        @autoreleasepool {
            NSThread.currentThread.name=@"XM6 Bluetooth status";
            // A background NSRunLoop with no input sources returns immediately.
            // A private port lets it sleep even when Bluetooth delivers on main.
            NSMachPort *wakePort=[NSMachPort new];
            [NSRunLoop.currentRunLoop addPort:wakePort forMode:NSDefaultRunLoopMode];
            int lock;
            while((lock=takeReaderLock())<0 && !done) [NSThread sleepForTimeInterval:1.0];
            if(!done) runReader();
            if(lock>=0) close(lock);
            [wakePort invalidate];
        }
    }];
}
- (BOOL)applicationShouldHandleReopen:(NSApplication *)app hasVisibleWindows:(BOOL)visible {
    (void)app; (void)visible;
    if(!item.visible) showConnectionHelp(CBManager.authorization);
    else if(!popover.shown) [popover present:item.button];
    return NO;
}
- (void)wake:(NSNotification *)note {
    (void)note;
    if (live(current) && now()-lastRead>3.5) { sound=emptyDetail(); show(Waiting); }
}
- (void)toggle:(id)sender {
    (void)sender;
    if(!item.visible) return;
    serviceTimer();
    NSEvent *event=NSApp.currentEvent;
    if(event.type==NSEventTypeRightMouseUp || (event.modifierFlags & NSEventModifierFlagControl)) {
        [panel refresh:current detail:forDisplay(current) since:began at:observed];
        if(panel.page!=SettingsPage) [panel navigate:SettingsPage parent:SoundPage];
        if(!popover.shown) [popover present:item.button];
        return;
    }
    if(popover.shown) { [popover close]; return; }
    [panel refresh:current detail:forDisplay(current) since:began at:observed];
    [popover present:item.button];
}
- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)sender {
    if(!preview) return NSTerminateNow;
    returnPreview(YES);
    if(!preview) return NSTerminateNow;
    // Allow a normal Quit from More to finish the same undo as Discard.
    double deadline=now()+6;
    NSTimer *finish=[NSTimer timerWithTimeInterval:.08 repeats:YES block:^(NSTimer *timer) {
        if(!preview || now()>=deadline) {
            [timer invalidate];
            [sender replyToApplicationShouldTerminate:YES];
        }
    }];
    [NSRunLoop.mainRunLoop addTimer:finish forMode:NSRunLoopCommonModes];
    return NSTerminateLater;
}
- (void)applicationWillTerminate:(NSNotification *)note {
    (void)note;
    done=true;
    cancelPending();
    if(service){CFMessagePortInvalidate(service); CFRelease(service);}
    [NSStatusBar.systemStatusBar removeStatusItem:item];
}
@end

int main(void) {
    @autoreleasepool {
        NSApplication *app=NSApplication.sharedApplication;
        [app setActivationPolicy:NSApplicationActivationPolicyAccessory];
        WearApp *delegate=[WearApp new];
        app.delegate=delegate;
        [app run];
        (void)delegate;
    }
    return 0;
}
