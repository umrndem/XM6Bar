#import <Foundation/Foundation.h>
#import "controls.h"

// Synthetic reports only. No AppKit, Bluetooth, or live command path.
#define CHECK(e) do { if (!(e)) { NSLog(@"Failed line %d: %s",__LINE__,#e); exit(1); } } while(0)
#define PACK(...) [NSData dataWithBytes:(UInt8[]){__VA_ARGS__} length:sizeof((UInt8[]){__VA_ARGS__})]

static void verify(NSData *set, Request expected, NSData *reply) {
    CHECK(verificationFor(set)==expected);
    const UInt8 *p=reply.bytes;
    CHECK(reads[expected][0]==12 && (reads[expected][1]+1==p[0] || reads[expected][1]+3==p[0]));
    CHECK(reads[expected][2]==p[1]);
    Detail after=emptyDetail();
    CHECK(!matchesReport(set,after));
    CHECK(acceptDetail(&after,reply.bytes,reply.length));
    CHECK(matchesReport(set,currentDetail(after)));
    CHECK(verificationFor(reply)==ReadCount);
    CHECK(verificationFor([set subdataWithRange:NSMakeRange(0,set.length-1)])==ReadCount);
}

static void testCurve(Detail d) {
    const int8_t steps[]={-6,-4,-2,-1,0,1,2,3,4,6};
    NSData *gains=[NSData dataWithBytes:steps length:sizeof steps];
    NSData *reply=PACK(0x59,4,0xa0,10,0,2,4,5,6,7,8,9,10,12);
    CHECK(!planChange(d,ChangeBands,1));
    CHECK(!planCurve(d,nil) && !planCurve(d,PACK(0,0,0,0,0,0,0,0,0,7)));
    CHECK(!planCurve(emptyDetail(),gains));
    Detail disabled=d; disabled.eq=0;
    CHECK(!planCurve(disabled,gains) && planChange(disabled,ChangeEQ,0xa0).count==1);
    Detail nonstandard=d; nonstandard.modes.bgm=1;
    CHECK(!planCurve(nonstandard,gains));
    NSArray *plan=planCurve(d,gains);
    CHECK(plan.count==1 && !matchesReport(plan[0],d));
    verify(plan[0],EQStatus,reply);
    CHECK(acceptDetail(&d,reply.bytes,reply.length));
    CHECK(d.hasBands && !memcmp(d.gains,steps,sizeof steps));
    CHECK([planCurve(d,gains) isEqual:@[]]);
    Detail stale=d; stale.eqStamp-=66;
    stale=currentDetail(stale);
    CHECK(!stale.hasBands && !matchesReport(plan[0],stale) && !planCurve(stale,gains));
    d.gains[3]=0;
    CHECK(!matchesReport(plan[0],d) && planCurve(d,gains).count==1);
    d.gains[3]=-1;
    CHECK(acceptDetail(&d,(UInt8[]){0x57,4,0xa0,0},4));
    CHECK(!d.hasBands && !matchesReport(plan[0],d));
}

int main(void) {
    @autoreleasepool {
        Detail d=emptyDetail();
        for (NSData *report in @[PACK(0x67,25,1,1,1,0,9,0,0),PACK(0xa7,32,12),
            PACK(0x57,4,0x30,0),PACK(0xf7,12,1,1),PACK(0xe7,9,1,1),PACK(0xe7,4,1),
            PACK(0x23,0,88,0),PACK(0xf7,1,0),PACK(0x27,5,0x10,0)])
            CHECK(acceptDetail(&d,report.bytes,report.length));
        d=currentDetail(d);
        CHECK(d.percent==88 && d.pause==1 && listeningMode(d.modes)==0);
        Detail old=d; old.noiseStamp-=33; old.mode=NoiseCancelling;
        CHECK(acceptDetail(&old,(UInt8[]){0x67,25,1,0,0,0,9},7) && old.mode==AncOrOff);
        old.volumeStamp=now()+10;
        CHECK(currentDetail(old).volume==-1);
        CHECK(!planChange(d,ChangeListening,1));
        CHECK(acceptDetail(&d,(UInt8[]){0xe3,9,0,0},4));
        CHECK(planChange(d,ChangeListening,1).count==1);
        Detail bg=d; bg.modes.bgm=1;
        Detail cinema=d; cinema.modes.cinema=1;
        struct Case { Control kind; int before, target, invalid; Request read; };
        const struct Case cases[]={
            {ChangeNoise,Ambient,NoiseCancelling,AncOrOff,NoiseStatus},
            {ChangeLevel,9,20,21,NoiseStatus}, {ChangeVoice,0,1,2,NoiseStatus},
            {ChangeVolume,12,30,31,VolumeStatus}, {ChangeEQ,0x30,0x31,0xa1,EQStatus},
            {ChangeChat,0,1,2,ChatStatus}, {ChangeListening,0,2,3,CinemaStatus},
            {ChangeRoom,1,0,3,BackgroundStatus}, {ChangePause,1,0,2,PauseStatus},
            {ChangeAutoPowerOff,1,0,2,AutoPowerOffStatus}
        };
        NSArray *replies=@[PACK(0x69,25,1,1,0,0,9),PACK(0x67,25,1,1,1,0,20),
            PACK(0x69,25,1,1,1,1,9),PACK(0xa9,32,30),PACK(0x57,4,0x31,0),
            PACK(0xf9,12,0,1),PACK(0xe7,4,0),PACK(0xe9,9,0,0),PACK(0xf9,1,1),
            PACK(0x29,5,0x11,0)];
        for (size_t i=0; i<sizeof cases/sizeof *cases; ++i) {
            struct Case c=cases[i];
            Detail before=c.kind==ChangeRoom ? bg : d;
            NSArray *plan=planChange(before,c.kind,c.target);
            CHECK(plan.count==1 && !matchesReport(plan[0],before));
            verify(plan[0],c.read,replies[i]);
            CHECK([planChange(before,c.kind,c.before) isEqual:@[]]);
            CHECK(!planChange(before,c.kind,c.invalid) && !planChange(before,c.kind,-1));
            CHECK(!planChange(emptyDetail(),c.kind,c.target));
            switch(c.read) {
                case NoiseStatus: before.noiseStamp-=33; break;
                case VolumeStatus: before.volumeStamp-=36; break;
                case EQStatus: before.eqStamp-=66; break;
                case ChatStatus: before.modes.chatStamp-=66; break;
                case BackgroundStatus: before.modes.bgmStamp-=66; break;
                case CinemaStatus: before.modes.cinemaStamp-=66; break;
                case PauseStatus: before.pauseStamp-=76; break;
                case AutoPowerOffStatus: before.autoPowerOffStamp-=76; break;
                default: CHECK(NO);
            }
            CHECK(!planChange(currentDetail(before),c.kind,c.target));
        }
        testCurve(d);
        Detail manual=d;
        CHECK(acceptDetail(&manual,(UInt8[]){0x29,5,0x11,0},4));
        CHECK(manual.autoPowerOff==0 && manual.pause==1 && manual.percent==88);
        verify(planChange(manual,ChangeAutoPowerOff,1).firstObject,AutoPowerOffStatus,PACK(0x27,5,0x10,0));
        CHECK(!acceptDetail(&manual,(UInt8[]){0x27,5,0x04,0},4));
        CHECK(manual.autoPowerOff<0 && !planChange(manual,ChangeAutoPowerOff,1));
        Detail pausedOff=d; pausedOff.pause=0;
        verify(planChange(pausedOff,ChangePause,1).firstObject,PauseStatus,PACK(0xf7,1,0));
        CHECK(!planChange(bg,ChangeEQ,0x31) && !planChange(cinema,ChangeRoom,0));
        Detail blocked=bg;
        blocked.modes.availabilityStamp-=66;
        CHECK(!planChange(currentDetail(blocked),ChangeRoom,2));
        CHECK(acceptDetail(&blocked,(UInt8[]){0xe5,9,1,1,2},5));
        CHECK(!planChange(blocked,ChangeRoom,2) && planChange(blocked,ChangeListening,0).count==1);
        CHECK(!planChange(d,(Control)999,0));
        NSArray *cross=planChange(cinema,ChangeListening,1);
        CHECK(cross.count==2);
        verify(cross[0],CinemaStatus,PACK(0xe9,4,1));
        verify(cross[1],BackgroundStatus,PACK(0xe9,9,0,1));
        NSData *off=planChange(d,ChangeNoise,NoiseOff).firstObject;
        verify(off,NoiseStatus,PACK(0x69,25,1,0,0,0,9));
        d.mode=AncOrOff;
        CHECK(!matchesReport(off,d) && !planChange(d,ChangeLevel,0) && !planChange(d,ChangeVoice,1));
        d.batteryStamp-=46; d.pauseStamp-=76; d.eqStamp-=66;
        d=currentDetail(d);
        CHECK(d.percent==-1 && d.charge==-1 && d.pause==-1 && d.eq==-1 && d.volume==12);
        CHECK(verificationFor(nil)==ReadCount);
        for (NSData *bad in @[PACK(0xf8,1,0,1),PACK(0xf8,12,1,0),PACK(0x68,23,1,0,1,0,9),
            PACK(0x68,23,1,1,1,0,21),PACK(0xa8,32,31),PACK(0x58,4,0xa0,1),
            PACK(0xe8,9,0,3),PACK(0xe8,4,2),PACK(0xf8,1,2),PACK(0x30,0,0),
            PACK(0x58,4,0xa1,10,0,2,4,5,6,7,8,9,10,12)]) {
            CHECK(verificationFor(bad)==ReadCount && !matchesReport(bad,d));
        }
        puts("PASS all eleven controls, auto power off, pause inversion, custom EQ verification, stale and duplicate changes");
    }
}
