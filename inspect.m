#import "wear.h"
int main(void) {
    @autoreleasepool {
        CFMessagePortRef p=CFMessagePortCreateRemote(NULL,SNAPSHOT_PORT);
        if(!p) {puts("XM6 Bar service is offline");return 1;}
        CFDataRef d=NULL;
        int rc=CFMessagePortSendRequest(p,1,NULL,.5,1,kCFRunLoopDefaultMode,&d);
        CFRelease(p);
        UInt8 state=(!rc && d && CFDataGetLength(d)==1) ? *CFDataGetBytePtr(d) : Start;
        if(d) CFRelease(d);
        if(state<Disconnected || state>Removed) return 2;
        puts(label[state]);
        return 0;
    }
}
