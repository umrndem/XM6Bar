#pragma once
#import <Foundation/Foundation.h>

// MDR frames reserve three bytes, including when one occurs in the checksum.
static NSData *xm6Frame(UInt8 table,UInt8 seq,NSData *payload) {
    if((table!=12 && table!=14) || seq>1 || payload.length<2 || payload.length>16) return nil;
    UInt8 raw[23]={table,seq,0,0,0,(UInt8)payload.length};
    memcpy(raw+6,payload.bytes,payload.length);
    NSUInteger end=6+payload.length;
    for(NSUInteger i=0;i<end;i++) raw[end]+=raw[i];
    UInt8 encoded[48]={0x3e};
    NSUInteger count=1;
    for(NSUInteger i=0;i<=end;i++) {
        UInt8 b=raw[i];
        if(b>=0x3c && b<=0x3e) { encoded[count++]=0x3d; b-=0x10; }
        encoded[count++]=b;
    }
    encoded[count++]=0x3c;
    return [NSData dataWithBytes:encoded length:count];
}
