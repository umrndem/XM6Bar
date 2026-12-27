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
               NotificationOnly, CancelDuringReadback } Scenario;

@interface MockChannel : NSObject
@property(weak) Monitor *reader;
@property Scenario scenario;
@property unsigned gets, sets, acks;
@property UInt8 seq;
@property BOOL pauseAction, pauseTarget;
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
    NSData *read=_pauseAction ? Bytes(0xf6,1) : Bytes(0x66,0x19);
    BOOL isGet=[frame isEqualToData:xm6Frame(12,_seq,read)];
    if(isGet) _gets++;
    else {
        // Pause has inverted semantics and no fourth byte. Noise commands
        // must preserve the newly read voice and level fields.
        NSData *write=_pauseAction ? Bytes(0xf8,1,!_pauseTarget) : Bytes(0x68,0x17,1,1,0,1,12);
        assert([frame isEqualToData:xm6Frame(12,_seq,write)]);
        assert(_gets==1);
        _sets++;
        assert(_sets==1);
        if(_scenario==MissingAck) return kIOReturnSuccess;
    }
    _seq^=1;
    [self receive:Bytes(0x3e,1,_seq,0,0,0,0,1+_seq,0x3c)];
    if(_pauseAction) {
        UInt8 target=!_pauseTarget;
        if(isGet && _gets==1) {
            if(_scenario==ShortPreflight)
                [self receive:xm6Frame(12,0,Bytes(0xf7,1))];
            else if(_scenario==NotificationOnly)
                [self receive:xm6Frame(12,0,Bytes(0xf9,1,!target))];
            else if(_scenario!=NoPreflight)
                [self receive:xm6Frame(12,0,Bytes(0xf7,1,_scenario==AlreadySet ? target : !target))];
        } else if(!isGet && _scenario==Notify) {
            [self receive:xm6Frame(12,0,Bytes(0xf9,1,target))];
        } else if(isGet && (_scenario==Readback || _scenario==CancelDuringReadback)) {
            if(_scenario==CancelDuringReadback) _action.cancelled=YES;
            [self receive:xm6Frame(12,0,Bytes(0xf7,1,target))];
        } else if(isGet && _scenario==InvalidReadback) {
            [self receive:xm6Frame(12,0,Bytes(0xf7,1,2))];
        } else if(isGet && _scenario==WrongReadback) {
            [self receive:xm6Frame(12,0,Bytes(0xf7,1,!target))];
        }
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

static AudioAction *intent(void) {
    AudioAction *a=[AudioAction new];
    a.kind=ChangeNoise; a.value=NoiseCancelling; a.session=newSession(); a.created=now();
    return a;
}
static void exerciseChange(Scenario scenario,BOOL success,unsigned gets,unsigned sets,unsigned acks,int pauseTarget) {
    Monitor *monitor=[Monitor new];
    MockChannel *channel=[MockChannel new];
    channel.reader=monitor; channel.scenario=scenario;
    monitor.channel=(id)channel; monitor.ready=YES; monitor.session=newSession();
    lastRead=now();
    AudioAction *a=intent();
    channel.action=a;
    if(pauseTarget>=0) {
        channel.pauseAction=YES; channel.pauseTarget=pauseTarget;
        a.kind=ChangePause; a.value=pauseTarget;
    }
    a.created-=6; assert(![monitor performChange:a]);
    a.created=now(); a.session++; assert(![monitor performChange:a]);
    a.session--; a.cancelled=YES; assert(![monitor performChange:a]);
    a.cancelled=NO; lastRead-=4; assert(![monitor performChange:a]);
    lastRead=now();
    assert(![monitor applyPayload:Bytes(0xf8,2,0) forAction:a]);
    assert(![monitor applyPayload:Bytes(0xf8,1,2) forAction:a]);
    assert(![monitor applyPayload:Bytes(0xf8,1,0,1) forAction:a]);
    assert(!channel.gets && !channel.sets && !channel.acks);

    // A stale success from an earlier action must never satisfy this action.
    Detail prior=emptyDetail(); prior.mode=NoiseCancelling; prior.level=12; prior.voice=1;
    prior.pause=pauseTarget;
    monitor.reports=prior;
    if(scenario==StaleMode) { a.kind=ChangeLevel; a.value=8; }
    completions=0; confirmed=!success; queued=a; changeWaiting=YES;
    [monitor handlePending];
    [monitor handlePending]; // queue drained, no replay
    assert(!changeWaiting && !queued && completions==1 && confirmed==success);
    assert(channel.gets==gets && channel.sets==sets && channel.acks==acks);
}
static void exercise(Scenario scenario,BOOL success,unsigned gets,unsigned sets,unsigned acks) {
    exerciseChange(scenario,success,gets,sets,acks,-1);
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
        for(int target=0;target<=1;target++) {
            exerciseChange(Notify,YES,1,1,2,target);
            exerciseChange(Readback,YES,2,1,2,target);
            exerciseChange(AlreadySet,YES,1,0,1,target);
            exerciseChange(AckOnly,NO,2,1,1,target);
            exerciseChange(MissingAck,NO,1,1,1,target);
            exerciseChange(NoPreflight,NO,1,0,0,target);
            exerciseChange(ShortPreflight,NO,1,0,1,target);
            exerciseChange(NotificationOnly,NO,1,0,1,target);
            exerciseChange(CancelDuringReadback,NO,2,1,2,target);
            exerciseChange(InvalidReadback,NO,2,1,2,target);
            exerciseChange(WrongReadback,NO,2,1,2,target);
        }
        puts("PASS Pause on Removal on/off, exact GET/SET, notifications, no-op, malformed and missing replies");
    }
    return 0;
}
