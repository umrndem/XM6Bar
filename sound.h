#pragma once
#import <Foundation/Foundation.h>
#import "wear.h"
#import "modes.h"
#import "eq.h"

typedef enum { UnknownNoise, NoiseOff, NoiseCancelling, Ambient, AncOrOff } NoiseMode;
static BOOL recentReport(double stamp,double t,double lifespan) {
    return stamp>0 && t>=stamp && t-stamp<=lifespan;
}
enum { NoiseReportLifetime=32 };
typedef struct {
    int percent, charge, level, voice, pause, finish, autoPowerOff;
    NoiseMode mode;
    double batteryStamp, noiseStamp, pauseStamp, eqStamp, volumeStamp, autoPowerOffStamp;
    int eq, volume;
    BOOL hasBands;
    int8_t gains[10];
    AudioModes modes;
} Detail;
static Detail emptyDetail(void) {
    return (Detail){.finish=-1,.percent=-1,.charge=-1,.level=-1,.voice=-1,.pause=-1,.autoPowerOff=-1,.volume=-1,.eq=-1,.modes=emptyModes()};
}
// MDR v2 Auto Power Off with wearing detection. The final byte is a
// separate last-selection field. Only accept the XM6's known layout.
static BOOL validAutoPowerOff(const UInt8 *b,size_t n) {
    return n==4 && b[1]==0x05 && (b[2]==0x10 || b[2]==0x11) && b[3]==0;
}
static NSString *autoPowerOffName(int value) {
    return value==1 ? @"When Not Worn" : value==0 ? @"Never" : @"Unavailable";
}
// MDR v2 CONNECT_RET_DEVICE_INFO / SERIES_AND_COLOR_INFO.
// These are the WH-1000XM6 Sound Connect artwork codes (see ASSETS.md).
// -1 is waiting for a reply, 0 is Sony's default artwork, not proof of Black.
// Other Sony models can have more colors. Never mask or infer extra aliases.
static NSString *finishKey(int code) {
    switch(code) {
        case 0x01: return @"black";
        case 0x03: return @"silver";
        case 0x05: return @"blue";
        case 0x06: return @"pink";
        case 0x08: return @"olive";
        case 0x0d: return @"sandstone";
        default: return nil;
    }
}
static NSString *finishName(int code) {
    return @{@"black":@"Black",@"silver":@"Platinum Silver",@"blue":@"Midnight Blue",@"pink":@"Sand Pink",@"olive":@"Olive Gray",@"sandstone":@"Sandstone"}[finishKey(code) ?: @""] ?: @"Unknown";
}
static BOOL acceptDetail(Detail *d, const UInt8 *b, size_t n) {
    if(!d || !b || n<2) return NO;
    if(acceptModes(&d->modes,b,n,now())) return YES;
    int eq=xm6EQDecode(b,n);
    if(eq>=0) {
        d->eq=eq; d->eqStamp=now();
        NSData *curve=xm6EQBands(b,n);
        d->hasBands=curve!=nil;
        if(curve) [curve getBytes:d->gains length:10];
        else memset(d->gains,0,10);
        return YES;
    }
    if(n==3 && (b[0]==0xa7 || b[0]==0xa9) && b[1]==0x20 && b[2]<=30) {
        d->volume=b[2]; d->volumeStamp=now();
        return YES;
    }
    if (n==4 && b[0]==0x05 && b[1]==0x03 && b[2]==0x30) {
        d->finish=b[3];
        return YES;
    }
    // Sony MDR single-battery replies and live notifications.
    if ((b[0]==0x23 || b[0]==0x25) && b[1]==0 && n==4 && b[2]<=100) {
        d->percent=b[2];
        d->charge=b[3];
        d->batteryStamp=now();
        return YES;
    }
    if ((b[0]==0x27 || b[0]==0x29) && b[1]==0x05) {
        if(!validAutoPowerOff(b,n)) {
            d->autoPowerOff=-1;
            d->autoPowerOffStamp=0;
            return NO;
        }
        d->autoPowerOff=b[2]==0x10;
        d->autoPowerOffStamp=now();
        return YES;
    }
    if ((b[0]==0xf7 || b[0]==0xf9) && b[1]==1 && n==3 && b[2]<=1) {
        d->pause=b[2]==0;
        d->pauseStamp=now();
        return YES;
    }
    // Firmware 3.1.5 sometimes replies with on=0 in both ANC and Off.
    // Preserve a confirmed change event instead of treating uncertainty as Off.
    if ((b[0]==0x67 || b[0]==0x69) && b[1]==0x19 && (n==7 || n==9) &&
        b[3]<=1 && b[4]<=1 && b[5]<=1 && b[6]<=20) {
        if (b[0]==0x67) {
            BOOL empty=YES;
            for (size_t i=2; i<n; i++) if(b[i]) empty=NO;
            if (empty) return NO;
        }
        if (b[0]==0x69 && !b[3]) d->mode=NoiseOff;
        else if(b[4]) d->mode=Ambient;
        else if(b[3]) d->mode=NoiseCancelling;
        else if((d->mode!=NoiseOff && d->mode!=NoiseCancelling) ||
                !recentReport(d->noiseStamp,now(),NoiseReportLifetime)) d->mode=AncOrOff;
        d->level=b[6]; d->voice=b[5]; d->noiseStamp=now();
        return YES;
    }
    return NO;
}
static NSString *noiseName(NoiseMode mode) {
    switch(mode) {
        case NoiseOff:return @"Off";
        case NoiseCancelling:return @"Noise Cancelling";
        case Ambient:return @"Ambient Sound";
        case AncOrOff:return @"ANC or Off";
        default:return @"Unavailable";
    }
}
static NSString *chargeName(int charge) {
    switch(charge) {
        case 0: return @"Not charging";
        case 1: return @"Charging";
        case 3: return @"Charge complete";
        default: return @"Power unknown";
    }
}
