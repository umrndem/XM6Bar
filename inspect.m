#import <Foundation/Foundation.h>
#import "wear.h"
int main(void) {
 @autoreleasepool {
    CFMessagePortRef p=CFMessagePortCreateRemote(NULL,SNAPSHOT_PORT);
    if(!p) {puts("XM6 Bar service is offline");return 1;}
    CFDataRef d=NULL;
    int rc=CFMessagePortSendRequest(p,2,NULL,.5,1,kCFRunLoopDefaultMode,&d);
    CFRelease(p);
    if(rc || !d) return 2;
    fwrite(CFDataGetBytePtr(d),1,CFDataGetLength(d),stdout);
    puts("");
    CFRelease(d);
 }
}
