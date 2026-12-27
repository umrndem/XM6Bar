#import <Foundation/Foundation.h>
#import "frame.h"
#include <assert.h>
#include <stdio.h>

#define Bytes(...) [NSData dataWithBytes:(const UInt8[]){__VA_ARGS__} length:sizeof((const UInt8[]){__VA_ARGS__})]

static void checkFrame(UInt8 table, UInt8 seq, NSData *payload, NSData *expected) {
    NSData *actual=xm6Frame(table, seq, payload);
    assert([actual isEqualToData:expected]);
}

int main(void) {
    @autoreleasepool {
        // Noise query, second-table wear query and committed Ambient level 10.
        checkFrame(12,0,Bytes(0x66,0x19),
            Bytes(0x3e,12,0,0,0,0,2,0x66,0x19,0x8d,0x3c));
        checkFrame(14,1,Bytes(0xf2,0),
            Bytes(0x3e,14,1,0,0,0,2,0xf2,0,0x03,0x3c));
        checkFrame(12,1,Bytes(0x68,0x17,1,1,1,0,10),
            Bytes(0x3e,12,1,0,0,0,7,0x68,0x17,1,1,1,0,10,0xa0,0x3c));

        // Escapes must affect neither the length field nor the checksum.
        checkFrame(12,0,Bytes(0x3c,0x3d,0x3e),
            Bytes(0x3e,12,0,0,0,0,3,0x3d,0x2c,0x3d,0x2d,0x3d,0x2e,0xc6,0x3c));
        for(UInt8 n=0;n<3;n++) {
            // Sums 0x3c, 0x3d and 0x3e must themselves be escaped.
            checkFrame(14,0,Bytes(0x2c+n,0),
                Bytes(0x3e,14,0,0,0,0,2,0x2c+n,0,0x3d,0x2c+n,0x3c));
        }
        puts("PASS XM6 wire frames, both tables, sequence bits and escaped checksums");
    }
    return 0;
}
