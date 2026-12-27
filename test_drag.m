#import <Foundation/Foundation.h>
#import <IOBluetooth/IOBluetooth.h>
#import "controls.h"
#include <assert.h>
#include <stdio.h>

// Exercise the reader as an in-memory client. No app delegate, discovery,
// wireless channel or actual Bluetooth operations are involved.
#define XM6_MENU
static BOOL done,changeWaiting,panelOpen,confirmed;
static double lastRead;
static AudioAction *queued;
static unsigned completions;
static void tick(double seconds) { [NSThread sleepForTimeInterval:seconds]; }
static void update(State state) { (void)state; }
static void updateForSession(State state,unsigned token) { (void)state; (void)token; }
static void details(const UInt8 *p,size_t n,unsigned session) { (void)p; (void)n; (void)session; }
static unsigned newSession(void) { return 8; }
static void endSession(unsigned token) { (void)token; }
static AudioAction *takeChange(unsigned session) {
    if(!queued || queued.session!=session) return nil;
    AudioAction *a=queued;
    queued=nil; changeWaiting=NO;
    return a;
}
static void completeChange(AudioAction *a,BOOL ok) {
    assert(a); confirmed=ok; completions++;
}
#include "reader.h"

#define Wire(...) [NSData dataWithBytes:(const UInt8[]){__VA_ARGS__} length:sizeof((const UInt8[]){__VA_ARGS__})]

// Each step specifies exactly one allowed outbound payload, then an optional
// device response. ACKs are automatic. This rejects extra GETs and retries.
@interface DragChannel : NSObject
@property(weak) Monitor *reader;
@property(copy) NSArray<NSArray<NSData *> *> *script;
@property NSUInteger index;
@property UInt8 seq;
@end
@implementation DragChannel
- (void)receive:(NSData *)frame {
    assert(frame);
    [_reader rfcommChannelData:(id)self data:(void *)frame.bytes length:frame.length];
}
- (IOReturn)writeSync:(void *)bytes length:(UInt16)n {
    NSData *packet=[NSData dataWithBytes:bytes length:n];
    if([packet isEqualToData:Wire(0x3e,1,1,0,0,0,0,2,0x3c)]) return kIOReturnSuccess;
    assert(_index<_script.count);
    NSArray<NSData *> *step=_script[_index++];
    assert([packet isEqualToData:xm6Frame(12,_seq,step[0])]);
    _seq^=1;
    [self receive:Wire(0x3e,1,_seq,0,0,0,0,1+_seq,0x3c)];
    if(step.count==2) [self receive:xm6Frame(12,0,step[1])];
    return kIOReturnSuccess;
}
@end

static void drag(DragChannel *channel,int value,NSData *curve,NSArray *steps,BOOL expect) {
    Monitor *m=channel.reader;
    channel.script=steps; channel.index=0;
    queued=[AudioAction new]; queued.session=m.session;
    queued.kind=curve ? ChangeBands : ChangeVolume;
    queued.value=value; queued.gains=curve; queued.created=lastRead=now();
    changeWaiting=YES; completions=0;
    [m handlePending];
    [m handlePending];
    assert(!changeWaiting && !queued && completions==1 && confirmed==expect);
    assert(channel.index==steps.count && m.lastAdjust>=lastRead);
}

static void runAction(DragChannel *c,AudioAction *a,NSArray *script,BOOL expected) {
    c.script=script; c.index=0;
    a.created=lastRead=now();
    assert([c.reader performChange:a]==expected && c.index==script.count);
}

static void testPreview(DragChannel *c) {
    NSArray *background=@[Wire(0xe6,9),Wire(0xe7,9,1,1)], *cinema=@[Wire(0xe6,4),Wire(0xe7,4,1)];
    NSData *get=Wire(0x56,4), *select=Wire(0x58,4,0xa0,0), *heavy=Wire(0x57,4,0x30,0);
    NSData *full=Wire(0x57,4,0xa0,10,0,2,4,5,6,7,8,9,10,12), *partial=Wire(0x57,4,0xa0,0);
    NSData *notify=Wire(0x59,4,0xa0,10,0,2,4,5,6,7,8,9,10,12);
    NSData *original=xm6EQBands(full.bytes,full.length);
    AudioAction *a=[AudioAction new]; a.session=c.reader.session;
    a.kind=ChangeEQ; a.value=0xa0; a.selectForPreview=YES;
    runAction(c,a,@[background,cinema,@[get,heavy],@[select,notify]],YES);
    assert([a.selectedBands isEqualToData:original]);
    runAction(c,a,@[background,cinema,@[get,full]],YES); // Already selected.
    assert([a.selectedBands isEqualToData:original]);
    runAction(c,a,@[background,cinema,@[get,heavy],@[select,Wire(0x59,4,0xa0,0)],@[get,full]],YES);
    assert([a.selectedBands isEqualToData:original]);
    runAction(c,a,@[background,cinema,@[get,partial],@[get,partial]],NO);
    assert(!a.selectedBands);
    runAction(c,a,@[background,cinema,@[get,heavy],@[select,Wire(0x59,4,0xa0,0)],@[get,heavy]],NO);
    assert(!a.selectedBands);
    runAction(c,a,@[background,cinema,@[get,Wire(0x57,4,0xa1,0)]],NO);
    runAction(c,a,@[background,cinema,@[get,Wire(0x57,4,0,0)]],NO);
    a.value=0xa1; runAction(c,a,@[],NO);
    a.value=0xa0; a.session++; runAction(c,a,@[],NO);
    puts("PASS Custom capture requires verified ten-band data, protects Off and read-only slots");

    AudioAction *preview=[AudioAction new]; preview.session=c.reader.session;
    preview.kind=ChangeBands; preview.previewBands=YES;
    preview.gains=[NSMutableData dataWithLength:10];
    runAction(c,preview,@[],NO); // Off
    [c receive:xm6Frame(12,0,heavy)];
    runAction(c,preview,@[],NO); // Built-in
    [c receive:xm6Frame(12,0,full)];
    NSData *flat=Wire(0x57,4,0xa0,10,6,6,6,6,6,6,6,6,6,6);
    runAction(c,preview,@[@[xm6EQSetBands(preview.gains),flat]],YES);
    preview.restoringBands=YES; preview.gains=original;
    runAction(c,preview,@[background,cinema,@[get,flat],@[xm6EQSetBands(original),notify]],YES);
    runAction(c,preview,@[background,cinema,@[get,full]],YES); // No redundant SET.
    preview.previewBands=NO;
    runAction(c,preview,@[background,cinema,@[get,heavy]],NO);
    runAction(c,preview,@[background,cinema,@[get,Wire(0x57,4,0,0)]],NO);
    puts("PASS live edits require Custom, discard reads fresh and respects a changed preset");
}

int main(void) {
    @autoreleasepool {
        Monitor *m=[Monitor new];
        DragChannel *c=[DragChannel new]; c.reader=m;
        m.channel=(id)c; m.ready=YES; m.session=newSession();
        m.latest=emptyDetail(); [m resetReports];
        [c receive:xm6Frame(12,0,Wire(0xa7,0x20,9))];
        assert(m.latest.volume==9 && m.latest.volumeStamp>0);
        // Fresh drag steps go straight to SET. Each notify updates the cache.
        for(UInt8 value=10;value<=14;value++) {
            drag(c,value,nil,@[@[Wire(0xa8,0x20,value),Wire(0xa9,0x20,value)]],YES);
            assert(m.latest.volume==value && [m reportsSoFar].volume==value);
        }
        NSData *getVolume=Wire(0xa6,0x20);
        drag(c,17,nil,@[@[Wire(0xa8,0x20,17)],@[getVolume,Wire(0xa7,0x20,17)]],YES);
        assert(m.latest.volume==17);
        // Same final value needs a fresh GET but no duplicate SET.
        drag(c,17,nil,@[@[getVolume,Wire(0xa7,0x20,17)]],YES);
        drag(c,18,nil,@[@[Wire(0xa8,0x20,18)],@[getVolume,Wire(0xa7,0x20,16)],@[getVolume,Wire(0xa7,0x20,16)]],NO);
        assert(m.latest.volume==16);
        drag(c,31,nil,@[],NO);
        Detail old=m.latest; old.volumeStamp-=36; m.latest=old;
        drag(c,15,nil,@[@[getVolume,Wire(0xa7,0x20,16)],@[Wire(0xa8,0x20,15),Wire(0xa9,0x20,15)]],YES);
        assert(m.latest.volume==15);
        puts("PASS continuous volume, fresh and stale cache, ACK + notify, ACK + GET, mismatch and final value");

        const int8_t steps[10]={-6,-4,-2,-1,0,1,2,3,4,6};
        NSData *gains=[NSData dataWithBytes:steps length:sizeof steps];
        NSData *getEQ=Wire(0x56,4);
        NSData *setEQ=Wire(0x58,4,0xa0,10,0,2,4,5,6,7,8,9,10,12);
        NSData *exact=Wire(0x57,4,0xa0,10,0,2,4,5,6,7,8,9,10,12);
        // First curve requires fresh reports of Standard listening mode and EQ.
        drag(c,0,gains,@[@[Wire(0xe6,9),Wire(0xe7,9,1,1)],@[Wire(0xe6,4),Wire(0xe7,4,1)],
                         @[getEQ,Wire(0x57,4,0x30,0)],@[setEQ],@[getEQ,exact]],YES);
        assert([curveData(m.latest) isEqualToData:gains]);
        // A preset-only echo and a readback differing by one band do not verify.
        NSData *flat=[NSMutableData dataWithLength:10];
        NSData *flatSet=Wire(0x58,4,0xa0,10,6,6,6,6,6,6,6,6,6,6);
        drag(c,0,flat,@[@[flatSet,Wire(0x59,4,0xa0,0)],
                        @[getEQ,Wire(0x57,4,0xa0,10,6,6,6,6,6,6,6,6,6,7)],
                        @[getEQ,Wire(0x57,4,0xa0,10,6,6,6,6,6,6,6,6,6,7)]],NO);
        assert(m.latest.gains[9]==1);
        drag(c,0,flat,@[@[flatSet,Wire(0x59,4,0xa0,10,6,6,6,6,6,6,6,6,6,6)]],YES);
        assert([curveData(m.latest) isEqualToData:flat] && m.latest.volume==15);
        // A second controller turned off EQ while a slider action was pending.
        [c receive:xm6Frame(12,0,Wire(0x59,4,0,0))];
        drag(c,0,gains,@[@[Wire(0xe6,9),Wire(0xe7,9,1,1)],@[Wire(0xe6,4),Wire(0xe7,4,1)],
                         @[getEQ,Wire(0x57,4,0,0)]],NO);
        assert(m.latest.eq==0);
        puts("PASS queued EQ edits cannot overwrite a newer Off selection");
        // The pending drag should run before, not after, the next scheduled GET.
        m.lastAdjust=0; completions=0; changeWaiting=YES;
        queued=[AudioAction new]; queued.session=m.session;
        queued.kind=ChangeVolume; queued.value=12; queued.created=lastRead=now();
        c.index=0;
        c.script=@[@[Wire(0xa8,0x20,12),Wire(0xa9,0x20,12)],
                   @[Wire(0x22,0),Wire(0x23,0,78,0)]];
        [m poll:ChargeStatus];
        assert(confirmed && completions==1 && c.index==2 && !changeWaiting);
        assert(m.latest.volume==12 && m.latest.percent==78);
        puts("PASS queued slider takes priority between periodic reads");
        puts("PASS continuous custom EQ, exact ten-band echo and readback, rejected partial and mismatched reports");
        testPreview(c);
    }
    return 0;
}
