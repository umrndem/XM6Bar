// Replay the XM6 status and change payloads from the two removal tests.
// Wrap them in synthetic transport frames and split the input across callbacks.
#define XM6_TEST
#import "xm6.m"
#include <assert.h>

static void inject(Monitor *m, UInt8 table, const UInt8 *payload, size_t n, BOOL bad) {
    UInt8 frame[24]={0x3e,table,0,0,0,0,(UInt8)n};
    memcpy(frame+7,payload,n);
    for (size_t i=1;i<n+7;i++) frame[n+7]+=frame[i];
    if (bad) frame[n+7]^=1;
    frame[n+8]=0x3c;
    [m rfcommChannelData:nil data:frame length:4];
    [m rfcommChannelData:nil data:frame+4 length:n+5];
}
int main(void) {
    @autoreleasepool {
        Monitor *m=[Monitor new];
        UInt8 first[]={0xf3,0x10,0}, second[]={0xf3,0,0}, notice[]={0xf5,0x10,1,1};
        inject(m,12,first,3,YES); assert(state==Start);
        inject(m,12,first,3,NO); assert(state==Worn);
        inject(m,14,second,3,NO); assert(state==Worn && !recent[1].s);
        inject(m,12,notice,4,NO); assert(state==Removed && recent[1].s==Worn);
        first[2]=1; second[2]=4;
        inject(m,12,first,3,NO); assert(state==Removed);
        inject(m,14,second,3,NO); assert(state==Removed);
        notice[3]=0;
        inject(m,12,notice,4,NO); assert(state==Worn && recent[1].s==Removed);
        second[2]=2;
        inject(m,14,second,3,NO); assert(state==Worn);
        // 0xf1 + 0x10 wraps to 1. This illegal escape would have produced
        // an otherwise valid "removed" event, including a valid checksum.
        UInt8 badEscape[]={0x3e,12,0,0,0,0,3,0xf3,0x10,0x3d,0xf1,0x13,0x3c};
        [m rfcommChannelData:nil data:badEscape length:sizeof badEscape];
        assert(state==Worn && !m.fragment);
        lastRead=now()-4; tick(0); assert(state==Waiting);
        update(Disconnected); assert(state==Disconnected);
        update(Connecting); inject(m,12,first,3,NO); assert(state==Removed);
        puts("PASS sensor replies, notifications, malformed data, stale state, reconnect");
    }
}
