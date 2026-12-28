// Offline integration of reader callbacks, AppKit actions, and the CLI snapshot.
// No app delegate, real menu bar item, hardware connection or Bluetooth writes.
#define XM6_TEST_PANEL
#define main menu_main
#include "menu.m"
#undef main
#include <assert.h>
@interface SessionItem : NSObject
@property(getter=isVisible) BOOL visible;
@property NSButton *button;
@end
@implementation SessionItem
@end
// Allow repaint() to reach the controls without showing a window.
@interface SessionPopover : NSObject
@end
@implementation SessionPopover
- (BOOL)isShown {return panelOpen;}
- (NSView *)contentView {return panel.view;}
- (void)close {panelOpen=false;}
@end
static void drain(void) {
    [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.015]];
}
static NSDictionary *status(void) {
    NSData *json=CFBridgingRelease(snapshot(NULL,2,NULL,NULL));
    return [NSJSONSerialization JSONObjectWithData:json options:0 error:NULL];
}
static void deliver(unsigned token,int volume) {
    UInt8 power[]={0x23,0,86,0}, finish[]={5,3,0x30,1}, vol[]={0xa7,0x20,volume};
    UInt8 noise[]={0x69,0x19,1,1,0,0,18,0,0}, pause[]={0xf7,1,0};
    UInt8 eq[]={0x57,4,0x30,10,9,9,7,6,5,6,7,8,8,7},chat[]={0xf7,12,1,1};
    UInt8 bgm[]={0xe7,9,1,1},cinema[]={0xe7,4,1};
    updateForSession(Worn,token);
#define DELIVER(bytes) details(bytes,sizeof bytes,token)
    DELIVER(finish); DELIVER(power); DELIVER(vol); DELIVER(noise); DELIVER(pause);
    DELIVER(eq); DELIVER(chat); DELIVER(bgm); DELIVER(cinema);
#undef DELIVER
    drain();
}
int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyProhibited];
        assert(accessBlocked(CBManagerAuthorizationDenied));
        assert(accessBlocked(CBManagerAuthorizationRestricted));
        assert(!accessBlocked(CBManagerAuthorizationAllowedAlways));
        assert(!accessBlocked(CBManagerAuthorizationNotDetermined));
        assert(snapshot(NULL,3,NULL,NULL)==NULL);
        NSData *one=CFBridgingRelease(snapshot(NULL,1,NULL,NULL));
        assert(one.length==1 && *(const UInt8 *)one.bytes==Disconnected);
        SessionItem *bar=[SessionItem new];
        bar.button=[NSButton new]; item=(NSStatusItem *)bar;
        panel=[WearPanel new]; (void)panel.view;
        popover=(XM6Window *)[SessionPopover new];
        panel.change=^(Control kind,int value){submitChange(kind,value,nil);};
        sound=emptyDetail();
        show(Connecting);
        unsigned first=newSession();
        drain();
        assert([status()[@"barFinish"] isEqual:@"Black"] && [status()[@"photoSource"] isEqual:@"Default"]);
        assert([status()[@"finishCode"] intValue]==-1 && [status()[@"finish"] isEqual:@"Unknown"]);
        UInt8 zero[]={5,3,0x30,0}, mystery[]={5,3,0x30,0xfe}, blue[]={5,3,0x30,5};
        details(zero,sizeof zero,first); drain();
        assert([status()[@"finishCode"] intValue]==0 && [status()[@"photoSource"] isEqual:@"Default"]);
        details(blue,sizeof blue,first); drain();
        assert([status()[@"barFinish"] isEqual:@"Midnight Blue"] && [status()[@"photoSource"] isEqual:@"Detected"]);
        details(mystery,sizeof mystery,first); drain();
        assert([status()[@"barFinish"] isEqual:@"Black"] && [status()[@"finish"] isEqual:@"Unknown"]);
        deliver(first,12);
        assert([status()[@"finishCode"] intValue]==1 && [status()[@"photoSource"] isEqual:@"Detected"]);
        assert([status()[@"barFinish"] isEqual:@"Black"] && [status()[@"finish"] isEqual:@"Black"]);
        puts("PASS Black fallback differs from detected Black, survives unknown replies and switches to Blue");
        assert(current==Worn && [status()[@"volume"] intValue]==12 && panel.batteryLog.count==1);
        double stamp=lastRead;
        deliver(first,12);
        assert(lastRead>=stamp && panel.batteryLog.count==1 && panel.wearLog.count==1);
        assert([status()[@"eq"] isEqual:@"Heavy"]);
        submitChange(ChangeVolume,17,nil);
        assert(!pending && !changeWaiting);
        panelOpen=true;
        assert(!panel.autoPowerOff.enabled);
        UInt8 automatic[]={0x27,5,0x10,0}, manual[]={0x29,5,0x11,0};
        details(automatic,sizeof automatic,first); drain();
        assert(panel.autoPowerOff.enabled && panel.autoPowerOff.state==NSControlStateValueOn);
        panel.autoPowerOff.state=NSControlStateValueOff;
        [panel changed:panel.autoPowerOff];
        AudioAction *timer=takeChange(first);
        assert(timer && timer.kind==ChangeAutoPowerOff && timer.value==0);
        assert(panel.autoPowerOff.state==NSControlStateValueOff && !panel.autoPowerOff.enabled);
        assert([status()[@"autoPowerOff"] intValue]==1);
        completeChange(timer,NO); drain();
        assert(panel.autoPowerOff.state==NSControlStateValueOn && panel.autoPowerOff.enabled);
        details(manual,sizeof manual,first); drain();
        assert(panel.autoPowerOff.state==NSControlStateValueOff && sound.pause==1 && panel.batteryLog.count==1);
        assert([panel.summary containsString:@"Auto Power Off: Off"]);
        panel.autoPowerOff.state=NSControlStateValueOn;
        [panel changed:panel.autoPowerOff];
        AudioAction *enableTimer=takeChange(first);
        assert(enableTimer && enableTimer.kind==ChangeAutoPowerOff && enableTimer.value==1);
        assert(!panel.autoPowerOff.enabled && [panel.summary containsString:@"Auto Power Off: Off"]);
        details(automatic,sizeof automatic,first);
        completeChange(enableTimer,YES); drain();
        assert(panel.autoPowerOff.enabled && panel.autoPowerOff.state==NSControlStateValueOn);
        assert(sound.pause==1 && panel.pause.state==NSControlStateValueOn && panel.batteryLog.count==1);
        assert([panel.summary containsString:@"Auto Power Off: On"]);
        puts("PASS Auto Power Off switch, rollback, external updates and confirmation independent of Pause on Removal");
        submitChange(ChangeBands,0,nil);
        assert(!pending && !changeWaiting);
        submitChange(ChangeVolume,17,nil);
        AudioAction *initial=takeChange(first);
        assert(initial && initial.value==17 && !changeWaiting);
        submitChange(ChangeVolume,14,nil);
        submitChange(ChangeVolume,12,nil);
        completeChange(initial,YES); drain();
        assert(initial.cancelled && pending && pending.value==12 && changeWaiting);
        assert(!takeChange(first+1) && changeWaiting);
        AudioAction *final=takeChange(first);
        assert(final.value==12);
        completeChange(final,YES); drain();
        assert(!panel.busy && !pending && !changeWaiting);
        puts("PASS isolated connection, deduplicated wear and power, rapid drag reversal, stale completion");
        submitChange(ChangePause,0,nil);
        assert(pending && changeWaiting);
        AudioAction *old=pending;
        updateForSession(Removed,first);
        endSession(first);
        assert(!takeChange(first));
        unsigned second=newSession();
        deliver(second,24);
        details(automatic,sizeof automatic,first); drain();
        assert(!panel.autoPowerOff.enabled && panel.autoPowerOff.state==NSControlStateValueOff);
        assert(!pending && old.cancelled && !changeWaiting && !panel.busy);
        assert(current==Worn && [status()[@"volume"] intValue]==24);
        double latest=lastRead;
        updateForSession(Removed,first);
        updateForSession(Waiting,first);
        UInt8 stale[]={0xa7,0x20,9}; details(stale,sizeof stale,first);
        endSession(first); drain();
        assert(current==Worn && latest==lastRead && sound.volume==24 && activeSession==second && readerSession==second);
        puts("PASS reconnect cancels old work and ignores old wear, audio and close callbacks");
        submitChange(ChangePause,0,nil);
        assert(pending);
        lastRead=now()-4;
        assert([status()[@"state"] isEqual:@"NO READING"] && [status()[@"volume"] intValue]<0);
        serviceTimer();
        assert(current==Waiting && !pending && !panel.busy && !changeWaiting);
        submitChange(ChangeVolume,5,nil); assert(!pending);
        assert(bar.visible && ![bar.button.title containsString:@"WORN"]);
        updateForSession(Removed,second); drain();
        assert(current==Removed && [status()[@"volume"] intValue]==24);
        submitChange(ChangePause,0,nil);
        AudioAction *wedged=pending;
        assert(wedged); wedged.created=now()-6; serviceTimer();
        assert(wedged.cancelled && !pending && !panel.busy);
        sound.batteryStamp=now()-47;
        serviceTimer(); assert(rendered.percent<0 && ![bar.button.toolTip containsString:@"86%"]);
        endSession(second); update(Disconnected); drain();
        assert(!bar.visible && ![status()[@"photo"] boolValue] && sound.volume<0);
        puts("PASS stale sensor snapshot, timed-out controls, power expiry, recovery and hide on disconnect");
    }
}
