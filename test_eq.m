#include "eq.h"
#include <assert.h>
#include <limits.h>

static void testCustom(void) {
    // XM6 example confirmed in the protocol notes in Commands.swift.
    int8_t steps[]={3,2,1,0,-1,-2,-3,0,0,0};
    UInt8 b[]={0x58,4,0xa0,10,9,8,7,6,5,4,3,6,6,6};
    NSData *g=[NSData dataWithBytes:steps length:10];
    NSData *set=xm6EQSetBands(g);
    assert(xm6EQIsBandSet(set) && !memcmp(set.bytes,b,sizeof b));
    assert(!xm6EQBands(b,14) && !xm6EQBands(NULL,14));
    assert(!xm6EQSetBands(nil) && !xm6EQIsBandSet(nil));
    assert(!xm6EQSetBands([NSMutableData dataWithLength:9]));
    assert(!xm6EQSetBands([NSMutableData dataWithLength:11]));
    assert(!xm6EQMatchesBands(set,0xa0,nil));
    assert(!xm6EQMatchesBands(set,0xa1,g));
    assert(!xm6EQMatchesBands(xm6EQSet(0xa0),0xa0,g));
    for (int i=0; i<4; ++i) {
        UInt8 original=b[i];
        for (int v=0; v<=255; ++v) {
            b[i]=(UInt8)v;
            assert(xm6EQIsBandSet([NSData dataWithBytes:b length:14])==(v==original));
        }
        b[i]=original;
    }
    b[0]=0x57;
    assert([xm6EQBands(b,14) isEqualToData:g]);
    assert(!xm6EQBands(b,4) && !xm6EQBands(b,13));
    b[0]=0x59;
    assert(xm6EQMatchesBands(set,xm6EQDecode(b,14),xm6EQBands(b,14)));
    b[13]=5; assert(!xm6EQMatchesBands(set,0xa0,xm6EQBands(b,14)));
    for (int i=0; i<10; ++i) {
        int8_t prev=steps[i];
        for (int v=-128; v<=127; ++v) @autoreleasepool {
            steps[i]=(int8_t)v;
            NSData *input=[NSData dataWithBytes:steps length:10];
            NSData *out=xm6EQSetBands(input);
            assert((out!=nil)==(v>=-6 && v<=6));
            if (out) {
                [out getBytes:b length:14];
                assert(xm6EQIsBandSet(out) && b[4+i]==v+6);
                b[0]=0x57;
                assert([xm6EQBands(b,14) isEqualToData:input]);
                b[0]=0x58; b[4+i]=13;
                assert(!xm6EQIsBandSet([NSData dataWithBytes:b length:14]));
            }
        }
        steps[i]=prev;
    }
    puts("PASS Custom EQ, 10 signed bands, slot protection and exact curve confirmation");
}

int main(void) {
    @autoreleasepool {
        assert(!xm6EQSet(INT_MIN) && !xm6EQSet(INT_MAX));
        assert(xm6EQDecode(NULL,4)==-1);
        assert(xm6EQChoices().count==6);
        for (int c=-256; c<=511; ++c) {
            BOOL allowed=c==0 || (c>=0x30 && c<=0x33) || c==0xa0;
            NSData *set=xm6EQSet(c);
            assert((set!=nil)==allowed);
            if (allowed) {
                UInt8 expected[]={0x58,0x04,(UInt8)c,0};
                assert(set.length==4 && !memcmp(expected,set.bytes,4));
                assert(xm6EQDecode(set.bytes,set.length)==-1);
            }
            if (c<0 || c>255) continue;
            int readCode=(allowed || (c>=0xa1 && c<=0xa5)) ? c : -1;
            UInt8 preset[]={0x57,4,(UInt8)c,0};
            UInt8 curve[]={0x59,4,(UInt8)c,10,0,2,3,4,5,6,7,8,9,12};
            assert(xm6EQDecode(preset,sizeof preset)==readCode);
            assert(xm6EQDecode(curve,sizeof curve)==readCode);
            if (readCode>=0) assert(![xm6EQName(c) isEqualToString:@"Unavailable"]);
        }
        UInt8 p[]={0x57,4,0xa0,10,1,2,3,4,5,6,7,8,9,10,0};
        for (size_t n=0; n<=sizeof p; n++) assert(xm6EQDecode(p,n)==(n==14 ? 0xa0 : -1));
        p[13]=13; assert(xm6EQDecode(p,14)==-1);
        p[13]=12; p[1]=0; assert(xm6EQDecode(p,14)==-1);
        p[1]=4; p[3]=6; assert(xm6EQDecode(p,14)==-1);
        puts("PASS XM6 preset selection, user slot protection, strict EQ replies");
        testCustom();
    }
    return 0;
}
