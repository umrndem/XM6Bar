#import <Foundation/Foundation.h>
#import <IOBluetooth/IOBluetooth.h>
#import "controls.h"
#include <assert.h>
#include <stdio.h>

// Only Monitor's in-memory parser and transaction methods run here. Never
// enter watch() or runReader(), open a device, or start an application.
#define XM6_MENU
static BOOL done, changeWaiting, panelOpen, confirmed;
static double simulatedTime=100, lastRead;
#define now() simulatedTime
static unsigned completions;
static AudioAction *queued;
static void tick(double seconds) { simulatedTime+=seconds; }
static void details(const UInt8 *p,size_t n,unsigned token) { (void)p; (void)n; (void)token; }
static void update(State state) { (void)state; }
static unsigned wearToken;
static State wearState;
static void updateForSession(State state,unsigned token) { wearToken=token; wearState=state; }
static unsigned newSession(void) { return 7; }
static void endSession(unsigned token) { (void)token; }
static AudioAction *takeChange(unsigned token) {
    if(!queued || queued.session!=token) return nil;
    AudioAction *a=queued; queued=nil; changeWaiting=NO;
    return a;
}
static void completeChange(AudioAction *a,BOOL ok) {
    assert(a); completions++; confirmed=ok;
}
#include "reader.h"

#define Bytes(...) [NSData dataWithBytes:(const UInt8[]){__VA_ARGS__} length:sizeof((const UInt8[]){__VA_ARGS__})]
typedef enum { Notify, Readback, AckOnly, Ambiguous, MissingAck, StaleMode, NoPreflight,
               ShortPreflight, InvalidReadback, WrongReadback, AlreadySet,
               NotificationOnly, CancelDuringReadback, UnsupportedTimer,
               UnknownLastSelection, UnrelatedReport } Scenario;

@interface MockChannel : NSObject
@property(weak) Monitor *reader;
@property Scenario scenario;
@property unsigned gets, sets, acks;
@property UInt8 seq;
@property AudioAction *action;
@end
@implementation MockChannel
- (void)receive:(NSData *)packet {
    // Split frames across delegate callbacks, including replies during writeSync.
    UInt8 *p=(UInt8 *)packet.bytes;
    [_reader rfcommChannelData:(id)self data:p length:3];
    [_reader rfcommChannelData:(id)self data:p+3 length:packet.length-3];
}
- (IOReturn)writeSync:(void *)bytes length:(UInt16)n {
    NSData *frame=[NSData dataWithBytes:bytes length:n];
    const UInt8 *p=bytes;
    assert(n>=9);
    if(p[1]==1) {
        assert([frame isEqualToData:Bytes(0x3e,1,1,0,0,0,0,2,0x3c)]);
        _acks++;
        return kIOReturnSuccess;
    }
    BOOL power=_action.kind==ChangeAutoPowerOff, pause=_action.kind==ChangePause;
    UInt8 target=power ? (_action.value ? 0x10 : 0x11) : !_action.value;
    NSData *read=power ? Bytes(0x26,5) : pause ? Bytes(0xf6,1) : Bytes(0x66,0x19);
    BOOL isGet=[frame isEqualToData:xm6Frame(12,_seq,read)];
    if(isGet) _gets++;
    else {
        // Pause has inverted semantics and no fourth byte. Noise commands
        // must preserve the newly read voice and level fields.
        NSData *write=power ? Bytes(0x28,5,target,0) :
            pause ? Bytes(0xf8,1,target) : Bytes(0x68,0x17,1,1,0,1,12);
        assert([frame isEqualToData:xm6Frame(12,_seq,write)]);
        assert(_gets==1);
        _sets++;
        assert(_sets==1);
        if(_scenario==MissingAck) return kIOReturnSuccess;
    }
    _seq^=1;
    [self receive:Bytes(0x3e,1,_seq,0,0,0,0,1+_seq,0x3c)];
    if(power || pause) {
        UInt8 before=target^1;
        NSData *reply=nil;
        if(isGet && _gets==1) {
            if(_scenario==ShortPreflight)
                reply=power ? Bytes(0x27,5,before) : Bytes(0xf7,1);
            else if(_scenario==NotificationOnly)
                reply=power ? Bytes(0x29,5,before,0) : Bytes(0xf9,1,before);
            else if(_scenario==UnsupportedTimer)
                reply=Bytes(0x27,5,4,0);
            else if(_scenario==UnknownLastSelection)
                reply=Bytes(0x27,5,before,0xfe);
            else if(_scenario!=NoPreflight) {
                UInt8 current=_scenario==AlreadySet ? target : before;
                reply=power ? Bytes(0x27,5,current,0) : Bytes(0xf7,1,current);
            }
        } else if(!isGet && _scenario==Notify) {
            reply=power ? Bytes(0x29,5,target,0) : Bytes(0xf9,1,target);
        } else if(!isGet && _scenario==UnrelatedReport) {
            reply=power ? Bytes(0xf9,1,!_action.value) : Bytes(0x29,5,_action.value ? 0x10 : 0x11,0);
        } else if(isGet && (_scenario==Readback || _scenario==CancelDuringReadback)) {
            if(_scenario==CancelDuringReadback) _action.cancelled=YES;
            reply=power ? Bytes(0x27,5,target,0) : Bytes(0xf7,1,target);
        } else if(isGet && _scenario==InvalidReadback) {
            reply=power ? Bytes(0x27,5,0xff,0) : Bytes(0xf7,1,2);
        } else if(isGet && _scenario==WrongReadback) {
            reply=power ? Bytes(0x27,5,before,0) : Bytes(0xf7,1,before);
        }
        if(reply) [self receive:xm6Frame(12,0,reply)];
        return kIOReturnSuccess;
    }
    if(isGet && _gets==1 && _scenario!=NoPreflight) {
        UInt8 ambient=_scenario!=StaleMode;
        [self receive:xm6Frame(12,0,Bytes(0x67,0x19,1,1,ambient,1,12,0,0))];
    } else if(!isGet && _scenario==Notify) {
        [self receive:xm6Frame(12,0,Bytes(0x69,0x19,1,1,0,1,12,0,0))];
    } else if(isGet && (_scenario==Ambiguous || _scenario==Readback)) {
        UInt8 on=_scenario==Readback;
        [self receive:xm6Frame(12,0,Bytes(0x67,0x19,1,on,0,1,12,0,0))];
    }
    return kIOReturnSuccess;
}
@end

static void exerciseChange(Control kind,int target,Scenario scenario,BOOL success,unsigned gets,unsigned sets,unsigned acks) {
    Monitor *monitor=[Monitor new];
    MockChannel *channel=[MockChannel new];
    channel.reader=monitor; channel.scenario=scenario;
    monitor.channel=(id)channel; monitor.ready=YES; monitor.session=newSession();
    monitor.latest=emptyDetail();
    lastRead=now();
    AudioAction *a=[AudioAction new];
    a.kind=kind; a.value=target; a.session=newSession(); a.created=now();
    channel.action=a;
    a.created-=6; assert(![monitor performChange:a]);
    a.created=now(); a.session++; assert(![monitor performChange:a]);
    a.session--; a.cancelled=YES; assert(![monitor performChange:a]);
    a.cancelled=NO; lastRead-=4; assert(![monitor performChange:a]);
    lastRead=now();
    assert(![monitor applyPayload:Bytes(0xf8,2,0) forAction:a]);
    assert(![monitor applyPayload:Bytes(0xf8,1,2) forAction:a]);
    assert(![monitor applyPayload:Bytes(0xf8,1,0,1) forAction:a]);
    assert(![monitor applyPayload:Bytes(0x24,3,0) forAction:a]); // Immediate shutdown
    assert(![monitor applyPayload:Bytes(0x28,5,0x10) forAction:a]);
    assert(![monitor applyPayload:Bytes(0x28,5,0x11,0xfe) forAction:a]);
    assert(![monitor applyPayload:Bytes(0x28,5,4,0) forAction:a]);
    assert(!channel.gets && !channel.sets && !channel.acks);

    // A stale success from an earlier action must never satisfy this action.
    Detail prior=emptyDetail(); prior.mode=NoiseCancelling; prior.level=12; prior.voice=1;
    if(kind==ChangePause) prior.pause=target;
    if(kind==ChangeAutoPowerOff) prior.autoPowerOff=target;
    monitor.reports=prior;
    if(scenario==StaleMode) { a.kind=ChangeLevel; a.value=8; }
    completions=0; confirmed=!success; queued=a; changeWaiting=YES;
    [monitor handlePending];
    [monitor handlePending]; // queue drained, no replay
    assert(!changeWaiting && !queued && completions==1 && confirmed==success);
    assert(channel.gets==gets && channel.sets==sets && channel.acks==acks);
    if(success && kind==ChangeAutoPowerOff)
        assert(monitor.latest.autoPowerOff==target && monitor.latest.pause==-1);
    if(success && kind==ChangePause)
        assert(monitor.latest.pause==target && monitor.latest.autoPowerOff==-1);
}
static void exercise(Scenario scenario,BOOL success,unsigned gets,unsigned sets,unsigned acks) {
    exerciseChange(ChangeNoise,NoiseCancelling,scenario,success,gets,sets,acks);
}
int main(void) {
    @autoreleasepool {
        Monitor *m=[Monitor new];
        MockChannel *link=[MockChannel new];
        m.channel=(id)link; m.ready=YES; m.session=42; link.reader=m;
        assert(![m query:ReadCount] && ![m query:(Request)-1]);
        m.expecting=ReadCount;
        [link receive:xm6Frame(12,0,Bytes(0xf3,0x10,0))];
        assert(wearToken==42 && wearState==Worn && !m.answered);
        for(UInt8 percent=60; percent<=62; percent++) {
            NSData *packet=xm6Frame(12,0,Bytes(0x25,0,percent,0));
            for(NSUInteger i=0;i<packet.length;i++)
                [m rfcommChannelData:(id)link data:(UInt8 *)packet.bytes+i length:1];
            assert(m.latest.percent==percent && !m.answered);
        }
        assert(link.acks==4);
        puts("PASS out-of-range requests and split escape sequences at 60–62 percent");
        [m rfcommChannelClosed:(id)link];
        assert(wearToken==42 && wearState==Waiting);
        wearToken=0;
        [m rfcommChannelOpenComplete:(id)link status:0];
        [link receive:xm6Frame(12,0,Bytes(0xf3,0x10,1))];
        [m rfcommChannelClosed:(id)link];
        assert(!wearToken && m.closed && link.acks==4);
        puts("PASS wear and close session identity, late and duplicate callback suppression");
        exercise(Notify,YES,1,1,2);
        exercise(Readback,YES,2,1,2);
        exercise(AckOnly,NO,2,1,1);
        exercise(Ambiguous,NO,2,1,2);
        exercise(MissingAck,NO,1,1,1);
        exercise(StaleMode,NO,1,0,1);
        exercise(NoPreflight,NO,1,0,0);
        puts("PASS mock transactions, stale and cancelled requests, fresh state, ACK and readback verification, no replay");
        for(int i=0;i<2;i++) {
            Control kind=i ? ChangeAutoPowerOff : ChangePause;
            for(int target=0;target<=1;target++) {
                exerciseChange(kind,target,Notify,YES,1,1,2);
                exerciseChange(kind,target,Readback,YES,2,1,2);
                exerciseChange(kind,target,AlreadySet,YES,1,0,1);
                exerciseChange(kind,target,AckOnly,NO,2,1,1);
                exerciseChange(kind,target,MissingAck,NO,1,1,1);
                exerciseChange(kind,target,NoPreflight,NO,1,0,0);
                exerciseChange(kind,target,ShortPreflight,NO,1,0,1);
                exerciseChange(kind,target,NotificationOnly,NO,1,0,1);
                exerciseChange(kind,target,CancelDuringReadback,NO,2,1,2);
                exerciseChange(kind,target,InvalidReadback,NO,2,1,2);
                exerciseChange(kind,target,WrongReadback,NO,2,1,2);
                exerciseChange(kind,target,UnrelatedReport,NO,2,1,2);
                if(kind==ChangeAutoPowerOff) {
                    exerciseChange(kind,target,UnsupportedTimer,NO,1,0,1);
                    exerciseChange(kind,target,UnknownLastSelection,NO,1,0,1);
                }
            }
        }
        puts("PASS Pause on Removal and Auto Power Off, both directions, isolated writes, no-op, malformed and missing replies");
    }
    return 0;
}
