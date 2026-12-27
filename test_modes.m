#import "modes.h"
#include <assert.h>

// Synthesise replies and acknowledgements in memory. No device access.
static AudioModes initialMode(int mode,int room) {
    AudioModes m=emptyModes();
    UInt8 b[]={0xe7,0x09,(UInt8)(mode!=1),(UInt8)room};
    UInt8 c[]={0xe7,0x04,(UInt8)(mode!=2)};
    assert(acceptModes(&m,b,sizeof b,1) && m.bgmStamp==1 && m.room==room);
    assert(listeningMode(m)==-1);
    assert(acceptModes(&m,c,sizeof c,2) && m.cinemaStamp==2);
    assert(listeningMode(m)==mode);
    UInt8 available[]={0xe3,9,0,0};
    assert(acceptModes(&m,available,sizeof available,2) && m.bgmAvailable==1);
    return m;
}

int main(void) {
    @autoreleasepool {
        AudioModes m=emptyModes();
        assert(!listeningPayloads(m,1,2) && !chatPayload(m,0));
        UInt8 chat[]={0xf7,0x0c,1,1};
        assert(acceptModes(&m,chat,sizeof chat,1) && m.chat==0 && m.chatStamp==1);
        UInt8 enable[]={0xf8,0x0c,0,1};
        NSData *payload=chatPayload(m,1);
        assert(payload.length==4 && !memcmp(payload.bytes,enable,4));
        assert(!chatPayload(m,0) && !chatPayload(m,-1) && !chatPayload(m,2));
        chat[0]=0xf9; chat[2]=0;
        assert(acceptModes(&m,chat,sizeof chat,2) && m.chat==1);
        UInt8 disable[]={0xf8,0x0c,1,1};
        payload=chatPayload(m,0);
        assert(payload.length==4 && !memcmp(payload.bytes,disable,4));
        chat[3]=0;
        assert(acceptModes(&m,chat,sizeof chat,3) && m.chat==-1 && !chatPayload(m,1));
        chat[3]=2;
        assert(!acceptModes(&m,chat,sizeof chat,4) && m.chatStamp==3);
        chat[1]=1; chat[3]=1;
        assert(!acceptModes(&m,chat,sizeof chat,4));
        for(int from=0;from<=2;from++) for(int room=0;room<=2;room++)
        for(int to=0;to<=2;to++) for(int goal=-1;goal<=(to==1 ? 2 : -1);goal++) {
            m=initialMode(from,room);
            int expectRoom=goal==-1 ? room : goal;
            NSArray<NSData *> *plan=listeningPayloads(m,to,goal);
            int expected=((from==1)!=(to==1) || room!=expectRoom) + ((from==2)!=(to==2));
            assert(plan && plan.count==(NSUInteger)expected);
            int step=0;
            for(NSData *entry in plan) {
                assert(entry.length==3 || entry.length==4);
                UInt8 buf[4]={0};
                [entry getBytes:buf length:entry.length];
                assert(buf[0]==0xe8 && buf[2]<=1);
                assert((entry.length==3 && buf[1]==4) || (entry.length==4 && buf[1]==9 && buf[3]==expectRoom));
                assert(!acceptModes(&m,buf,entry.length,3));
                if(expected==2) assert(buf[2]==(step==0));
                buf[0]=0xe9;
                assert(acceptModes(&m,buf,entry.length,3+step));
                assert(listeningMode(m)>=0);
                step++;
            }
            assert(listeningMode(m)==to && m.room==expectRoom && m.chat==-1);
        }
        m=initialMode(0,1);
        assert(!listeningPayloads(m,3,1) && !listeningPayloads(m,-1,1));
        assert(!listeningPayloads(m,1,-2) && !listeningPayloads(m,1,3));
        assert(!listeningPayloads(m,2,0) && !listeningPayloads(m,0,0));
        UInt8 blocked[]={0xe5,9,1,1,6};
        assert(acceptModes(&m,blocked,5,3) && !m.bgmAvailable && m.availabilityStamp==3);
        assert(!listeningPayloads(m,1,-1) && listeningPayloads(m,2,-1).count==1);
        m=initialMode(1,1);
        blocked[2]=0;
        assert(acceptModes(&m,blocked,5,4) && !m.bgmAvailable);
        assert(!listeningPayloads(m,1,2) && listeningPayloads(m,0,-1).count==1);
        m=initialMode(0,1);
        assert(!acceptModes(&m,blocked,4,3) && m.bgmAvailable==-1 && m.availabilityStamp==0);
        assert(!listeningPayloads(m,1,-1));
        UInt8 bad[]={0xe7,9,0,3,0};
        for(int n=0;n<=5;n++) assert(!acceptModes(&m,bad,n,3));
        bad[3]=1; bad[2]=2;
        assert(!acceptModes(&m,bad,4,3) && m.bgmStamp==1);
        bad[2]=1; bad[1]=4;
        assert(!acceptModes(&m,bad,4,3) && m.cinemaStamp==2);
        m.bgm=m.cinema=1;
        assert(listeningMode(m)<0 && !listeningPayloads(m,0,-1));
        puts("PASS Speak-to-Chat, listening mode transitions, room preservation and invalid replies");
    }
    return 0;
}
