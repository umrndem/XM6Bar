#import <IOBluetooth/IOBluetooth.h>
#include <libkern/OSByteOrder.h>
#include <sys/file.h>
#include <mach-o/dyld.h>
#include "display.h"

static double deadline;
static void tick(double seconds) {
    double end=now()+seconds;
    do {
        @autoreleasepool {
            keys();
            if (once && now()>=deadline) {done=1;break;}
            if (!demo && (state==Worn || state==Removed) && now()-lastRead>3.5) update(Waiting);
            paint(NO);
            if (done) break;
            double wait=MIN(0.08,end-now());
            if (wait>0) [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:wait]];
        }
    } while (now()<end && !done);
}

#include "reader.h"

#ifndef XM6_TEST
#include "share.h"
static BOOL mirrorMenu(void) {
    CFMessagePortRef port=CFMessagePortCreateRemote(NULL,SNAPSHOT_PORT);
    if(!port) return NO;
    while(!done) @autoreleasepool {
        CFDataRef data=NULL;
        SInt32 rc=CFMessagePortSendRequest(port,1,NULL,0.2,0.5,kCFRunLoopDefaultMode,&data);
        if (rc!=kCFMessagePortSuccess || !data || CFDataGetLength(data)!=1) {
            if(data) CFRelease(data);
            break;
        }
        UInt8 value=*CFDataGetBytePtr(data);
        CFRelease(data);
        if(value<Disconnected || value>Removed) break;
        update((State)value);
        if(!done) tick(.35);
    }
    CFRelease(port);
    if(!done) {update(Connecting); tick(.4);}
    return done;
}

int main(int argc,const char **argv) {
    @autoreleasepool {
        if (argc==2 && !strcmp(argv[1],"--once")) once=YES;
        else if (argc==2 && !strcmp(argv[1],"--demo")) demo=YES;
        else if (argc==2 && !strcmp(argv[1],"--plain")) plain=YES;
        else if (argc>1) {
            puts("Usage: xm6 [--once | --plain | --demo]\n"
                 "Watch the Sony WH-1000XM6 wear sensor. Press q or Ctrl-C to quit.\n"
                 "--once   Print one live reading and exit (exit 1 if unavailable)\n"
                 "--plain  Print one timestamped line per change. Stop with Ctrl-C.\n"
                 "--demo   Preview the display without Bluetooth.");
            return argc==2 && !strcmp(argv[1],"--help") ? 0:2;
        }
        setupUI();
        double start=now(); deadline=start+8;
        if (demo) {
            State cycle[]={Worn,Removed,Disconnected,Worn};
            while(!done) @autoreleasepool {
                update(cycle[((int)((now()-start)/1.5))%4]); tick(.06);
            }
            return 0;
        }
        if (!mirrorMenu()) {
            int lock=takeReaderLock();
            if(lock<0) {
                restore(); interactive=NO;
                fputs("Another XM6 reader is active. Use the open monitor or try again.\n",stderr);
                return 2;
            }
            runReader();
            close(lock);
        }
        if (once && state!=Removed && state!=Worn) {
            if (state!=Disconnected) puts("NO READING");
            return 1;
        }
    }
    return 0;
}
#endif
