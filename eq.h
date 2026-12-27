#pragma once
#import <Foundation/Foundation.h>

// XM6 EQEBB parameter family (MDR-v2), based on the wire descriptions in
// ruimartins23/xm6-control @ 3c5afa7 and mos9527/SonyHeadphonesClient @ 5e02de2.
// Query 56 04 on channel 0C. Only an actual report can confirm a selection.
static inline NSArray<NSNumber *> *xm6EQChoices(void) {
    return @[@0x00, @0x30, @0x31, @0x32, @0x33, @0xa0];
}

static inline NSString *xm6EQName(int code) {
    switch (code) {
        case 0x00: return @"Off";
        case 0x30: return @"Heavy";
        case 0x31: return @"Clear";
        case 0x32: return @"Hard";
        case 0x33: return @"Soft";
        case 0xa0: return @"Custom";
        default:
            if (code >= 0xa1 && code <= 0xa5)
                return [NSString stringWithFormat:@"User %d",code - 0xa0];
            return @"Unavailable";
    }
}

static inline int xm6EQDecode(const UInt8 *b, size_t n) {
    if (!b || (n != 4 && n != 14)) return -1;
    if ((b[0] != 0x57 && b[0] != 0x59) || b[1] != 0x04 || b[3] != n-4) return -1;
    // Ten gains, each normalized to 0…12, or a preset-only response.
    for (size_t i=4; i<n; ++i) if (b[i] > 12) return -1;
    int code=b[2];
    if (code >= 0xa1 && code <= 0xa5) return code; // Stored slots are display only.
    return [xm6EQChoices() containsObject:@(code)] ? code : -1;
}

static inline NSData *xm6EQSet(int code) {
    if (![xm6EQChoices() containsObject:@(code)]) return nil;
    // A fixed zero band count selects the preset without supplying any curve.
    const UInt8 payload[]={0x58,0x04,(UInt8)code,0};
    return [NSData dataWithBytes:payload length:sizeof payload];
}

// Signed gain steps in low-to-high order. A four-byte preset-only report has
// no curve and must not be treated as a report of ten neutral gains.
static inline NSData *xm6EQBands(const UInt8 *b,size_t n) {
    if (n!=14 || xm6EQDecode(b,n)<0) return nil;
    int8_t gains[10];
    for (size_t i=0; i<10; ++i) gains[i]=(int8_t)(b[4+i]-6);
    return [NSData dataWithBytes:gains length:sizeof gains];
}

// Only the Custom (0xA0) curve can be written. The caller cannot specify a
// destination slot or a band count. Reject invalid values without clamping.
static inline NSData *xm6EQSetBands(NSData *gains) {
    if (gains.length!=10) return nil;
    const int8_t *steps=gains.bytes;
    UInt8 set[14]={0x58,0x04,0xa0,0x0a};
    for (size_t i=0; i<10; ++i) {
        if (steps[i]<-6 || steps[i]>6) return nil;
        set[4+i]=(UInt8)(steps[i]+6);
    }
    return [NSData dataWithBytes:set length:sizeof set];
}

static inline BOOL xm6EQIsBandSet(NSData *payload) {
    if (payload.length!=14) return NO;
    const UInt8 *b=payload.bytes;
    if (b[0]!=0x58 || b[1]!=4 || b[2]!=0xa0 || b[3]!=10) return NO;
    for (size_t i=4; i<14; ++i) if (b[i]>12) return NO;
    return YES;
}

// Supply the preset and gains from the same post-write report. A preset-only
// echo or an acknowledgement cannot verify a custom curve.
static inline BOOL xm6EQMatchesBands(NSData *payload,int preset,NSData *gains) {
    return preset==0xa0 && xm6EQIsBandSet(payload) && [xm6EQSetBands(gains) isEqualToData:payload];
}
