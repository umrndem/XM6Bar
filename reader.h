#import <IOBluetooth/IOBluetooth.h>
#include <libkern/OSByteOrder.h>
// Sony wear status, as observed on the WH-1000XM6. Both replies describe
// the same wear decision. Reject unknown values rather than guessing.
static State decode(const UInt8 *p, NSUInteger n) {
    if(n==10 && p[0]==0x0c && p[6]==0xf3 && p[7]==0x10 && p[8]<=1)
        return p[8] ? Removed : Worn;
    if(n==10 && p[0]==0x0e && p[6]==0xf3 && p[7]==0x00 && (p[8]==0 || p[8]==4))
        return p[8] ? Removed : Worn;
    if(n==11 && p[0]==0x0c && p[6]==0xf5 && p[7]==0x10 && p[8]==1 && p[9]<=1)
        return p[9] ? Removed : Worn;
    return Start;
}
#include "frame.h"
#include "requests.h"
@interface Monitor : NSObject<IOBluetoothRFCOMMChannelDelegate>
@property (strong) IOBluetoothRFCOMMChannel *channel;
@property (strong) NSMutableData *fragment;
@property BOOL ready, closed, escaped, answered;
@property UInt8 seq;
@property Request expecting;
#ifdef XM6_MENU
@property unsigned session;
@property(nonatomic) Detail reports,latest;
@property(nonatomic) double lastAdjust;
#endif
@end
@implementation Monitor
- (void)rfcommChannelOpenComplete:(IOBluetoothRFCOMMChannel*)ch status:(IOReturn)r {
    if(self.closed || self.ready) return;
    if (r) self.closed=YES;
    else {self.channel=ch; self.ready=YES;}
}
- (void)publishWear:(State)s {
#ifdef XM6_MENU
    unsigned token=self.session;
    if(token) updateForSession(s,token);
#else
    update(s);
#endif
}
- (void)rfcommChannelClosed:(IOBluetoothRFCOMMChannel*)ch {
    if(self.closed || (self.channel && ch!=self.channel)) return;
    self.closed=YES;
    if (self.ready) [self publishWear:Waiting];
}
- (void)received:(NSData *)packet from:(IOBluetoothRFCOMMChannel*)ch {
    const UInt8 *p=packet.bytes;
    NSUInteger n=packet.length;
    if(n<7 || p[1]>1 || OSReadBigInt32(p,2)!=n-7) return;
    UInt8 sum=0;
    for (NSUInteger j=0; j<n-1; j++) sum+=p[j];
    if (sum!=p[n-1]) return;
    if (p[0]==1) {if(n==7) self.seq=p[1]; return;}
    UInt8 seq=p[1]^1;
    UInt8 ack[]={0x3e,1,seq,0,0,0,0,(UInt8)(1+seq),0x3c};
    if([ch writeSync:ack length:sizeof ack]) { self.closed=YES; return; }
    if(n<9) return;
    Request expected=self.expecting;
    BOOL reply=NO;
    if((NSUInteger)expected<ReadCount) {
        const UInt8 *req=reads[expected];
        reply=p[0]==req[0] && p[6]==req[1]+1 && p[7]==req[2];
    }

#ifdef XM6_MENU
    BOOL validDetail=NO;
    if (p[0]==12 && n<=23) {
        @synchronized(self) {
            validDetail=acceptDetail(&_reports,p+6,n-7);
            acceptDetail(&_latest,p+6,n-7);
        }
        details(p+6,n-7,self.session);
    }
    if(expected>=ChargeStatus && !validDetail) reply=NO;
#endif
    State decoded=decode(p,n);
    if(decoded!=Start) [self publishWear:decoded];
    else if(expected==FirstWear || expected==SecondWear) reply=NO;
    if(reply && self.expecting==expected) self.answered=YES;
}
- (void)rfcommChannelData:(IOBluetoothRFCOMMChannel*)ch data:(void*)bytes length:(size_t)len {
    if(!bytes || (self.channel && ch!=self.channel)) return;
    const UInt8 *b=bytes;
    for (size_t i=0; i<len && !self.closed; i++) {
        UInt8 x=b[i];
        if(x==0x3e) {self.fragment=[NSMutableData data]; self.escaped=NO; continue;}
        if(!self.fragment) continue;
        if(self.escaped && (x<0x2c || x>0x2e)) {
            // Only 3c, 3d and 3e can be escaped. Reject the entire fragment
            // instead of wrapping unrelated bytes into valid status fields.
            self.fragment=nil; self.escaped=NO;
        } else if(x==0x3c) {
            NSData *full=self.fragment; self.fragment=nil;
            [self received:full from:ch];
        } else if(x==0x3d) {
            self.escaped=YES;
        } else {
            if(self.escaped) {x+=16; self.escaped=NO;}
            if(self.fragment.length>=8192) {self.fragment=nil; continue;}
            [self.fragment appendBytes:&x length:1];
        }
    }
}
- (BOOL)query:(Request)q {
    if(done || self.closed || !self.ready || !self.channel || (NSUInteger)q>=ReadCount) return NO;
    const UInt8 *r=reads[q];
    self.expecting=q; self.answered=NO;
    NSData *packet=xm6Frame(r[0],self.seq,[NSData dataWithBytes:r+1 length:2]);
    if(!packet || [self.channel writeSync:(void *)packet.bytes length:(UInt16)packet.length]) { self.closed=YES; return NO; }
    double until=now()+1.25;
    while(!self.answered && !self.closed && !done && now()<until) tick(.005);
    self.expecting=ReadCount;
    return self.answered && !self.closed && !done;
}
#ifdef XM6_MENU
#include "transactions.h"
// A burst of background GETs can otherwise delay a slider until several
// 1.25 s timeouts expire. Yield between requests, never inside a transaction.
- (void)poll:(Request)q {
    if(changeWaiting && now()-self.lastAdjust>=.072) [self handlePending];
    [self query:q];
}
#endif
@end

static IOBluetoothDevice *connectedXM6(void) {
    for (IOBluetoothDevice *d in [IOBluetoothDevice pairedDevices]) {
        NSString *name=d.name.uppercaseString;
        if (([name isEqualToString:@"WH-1000XM6"] || [name isEqualToString:@"XM6"]) && d.isConnected) return d;
    }
    return nil;
}
static void watch(IOBluetoothDevice *device) {
    const UInt8 bytes[]={0x95,0x6c,0x7b,0x26,0xd4,0x9a,0x4b,0xa8,0xb0,0x3f,0xb1,0x7d,0x39,0x3c,0xb6,0xe2};
    IOBluetoothSDPUUID *idn=[IOBluetoothSDPUUID uuidWithBytes:bytes length:sizeof bytes];
    IOBluetoothSDPServiceRecord *record=[device getServiceRecordForUUID:idn];
    BluetoothRFCOMMChannelID number=0;
    if (!record || [record getRFCOMMChannelID:&number]) return;
    Monitor *monitor=[Monitor new];
    IOBluetoothRFCOMMChannel *ch=nil;
    IOReturn r=[device openRFCOMMChannelAsync:&ch withChannelID:number delegate:monitor];
    if (r) return;
    double until=now()+4;
    while(!done && !monitor.closed && !monitor.ready && now()<until) tick(.05);
    if (monitor.ready && !done && !monitor.closed) {
#ifdef XM6_MENU
        monitor.session=newSession();
        monitor.latest=emptyDetail();
        [monitor resetReports];
#endif
        tick(.12);
        [monitor query:Version];
        [monitor query:Capabilities];
        [monitor query:FirstWear];
        [monitor query:SecondCapabilities];
        double start=now();
        // Push events are processed by the run loop even between polls.
        // Poll about once a second in case the headset omitted an event.
        for(unsigned i=0; !done && !monitor.closed && device.isConnected; i++) @autoreleasepool {
            [monitor query:(i%5==4 ? FirstWear : SecondWear)];
#ifdef XM6_MENU
            // A busy headset may miss the initial information request. Retry
            // sparingly until it has supplied a non-default finish.
            if(i==0 || i==7 || i%60==30) {
                BOOL needsFinish;
                @synchronized(monitor) { needsFinish=monitor.latest.finish<=0; }
                if(needsFinish) [monitor poll:FinishStatus];
            }
            if(i%15==0 || (panelOpen && i%3==0 && !changeWaiting)) [monitor poll:ChargeStatus];
            if(i%10==1) [monitor poll:NoiseStatus];
            if(i%30==2) [monitor poll:PauseStatus];
            if(i%15==1 || (panelOpen && !changeWaiting)) [monitor poll:VolumeStatus];
            if(i%25==2) [monitor poll:EQStatus];
            if(i%25==3) [monitor poll:ChatStatus];
            if(i%25==4) [monitor poll:BackgroundStatus];
            if(i%25==5) [monitor poll:CinemaStatus];
            if(i%25==6) [monitor poll:BGMAvailability];
#endif
            if (now()-MAX(start,lastRead)>5.0) break;
#ifdef XM6_MENU
            double next=now()+(i<6 ? .09 : .92);
            while(!monitor.closed && !done && now()<next) {
                if(changeWaiting && now()-monitor.lastAdjust>=.072) [monitor handlePending];
                if(now()<next) tick(MIN(next-now(),panelOpen ? .012 : .46));
            }
#else
            if (!monitor.closed && !done) tick(.92);
#endif
        }
    }
    BOOL shouldClose=!monitor.closed || ch.isOpen;
    monitor.closed=YES;
#ifdef XM6_MENU
    if(monitor.session) endSession(monitor.session);
#endif
    [ch setDelegate:nil];
    if(shouldClose) [ch closeChannel];
    monitor.channel=nil;
}

static void runReader(void) {
    int failures=0;
    while (!done) @autoreleasepool {
        IOBluetoothDevice *d=connectedXM6();
        if(!d) {
            failures=0;
            update(Disconnected);
            if (!done) tick(1);
            continue;
        }
        if (!failures) update(Connecting);
        double before=now();
        watch(d);
        if(done) break;
        if(!d.isConnected) {update(Disconnected); failures=0; continue;}
        update(Waiting);
        failures=(lastRead>=before) ? 0 : MIN(4,failures+1);
        tick(failures ? MIN(8,1<<(failures-1)) : .8);
    }
}
