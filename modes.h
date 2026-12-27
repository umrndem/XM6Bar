#pragma once
#import <Foundation/Foundation.h>
#include <math.h>

// WH-1000XM6, MDR v2 table 1. Layout references: xm6-control
// (SonyHeadphonesKit/Protocol/Commands.swift, ListeningMode.swift) and
// libmdr ProtocolV2T1.hpp (Audio*Param, System*ParamSmartTalking).
// All booleans in this struct are normalised. Unknown is -1.
typedef struct {
    int chat, bgm, room, cinema, bgmAvailable;
    double chatStamp, bgmStamp, cinemaStamp, availabilityStamp;
} AudioModes;

static inline AudioModes emptyModes(void) {
    return (AudioModes){.chat=-1,.bgm=-1,.room=-1,.cinema=-1,.bgmAvailable=-1};
}

static inline BOOL acceptModes(AudioModes *m,const UInt8 *b,size_t n,double stamp) {
    if(!m || !b || n<2 || !isfinite(stamp) || stamp<=0) return NO;
    if((b[0]==0xe3 || b[0]==0xe5) && b[1]==0x09) {
        // AudioRetStatusBGMModeErrorCode. Some configurations (e.g., voice
        // assistants) block BGM even when its current setting is readable.
        // A malformed or unfamiliar status must revoke any earlier permission.
        if(n<4 || b[2]>1 || n!=4u+b[3]) {
            m->bgmAvailable=-1;
            m->availabilityStamp=0;
            return NO;
        }
        m->bgmAvailable=(b[2]==0 && b[3]==0);
        m->availabilityStamp=stamp;
        return YES;
    }
    if(n<3 || b[2]>1) return NO;
    int enabled=b[2]==0;
    if((b[0]==0xf7 || b[0]==0xf9) && b[1]==0x0c && n==4 && b[3]<=1) {
        // Preview mode belongs to Sound Connect. Block edits during a preview.
        m->chat=b[3]==1 ? enabled : -1;
        m->chatStamp=stamp;
        return YES;
    }
    if(b[0]!=0xe7 && b[0]!=0xe9) return NO;
    if(b[1]==0x09 && n==4 && b[3]<=2) {
        m->bgm=enabled;
        m->room=b[3];
        m->bgmStamp=stamp;
        return YES;
    }
    if(b[1]==0x04 && n==3) {
        m->cinema=enabled;
        m->cinemaStamp=stamp;
        return YES;
    }
    return NO;
}

// Require a coherent report from both features before changing either.
static inline int listeningMode(AudioModes m) {
    if(m.bgm<0 || m.bgm>1 || m.cinema<0 || m.cinema>1 || m.room<0 || m.room>2 ||
       (m.bgm && m.cinema)) return -1;
    return m.bgm ? 1 : m.cinema ? 2 : 0;
}

static inline NSString *listeningName(int mode) {
    switch(mode) {
        case 0: return @"Standard";
        case 1: return @"Background Music";
        case 2: return @"Cinema";
        default: return @"Unavailable";
    }
}

static inline NSString *roomName(int room) {
    switch(room) {
        case 0: return @"My Room";
        case 1: return @"Living Room";
        case 2: return @"Cafe";
        default: return @"Unavailable";
    }
}

// Callers check freshness, session identity and explicit user intent.
static inline NSData *chatPayload(AudioModes m,int on) {
    if(m.chat<0 || m.chat>1 || on<0 || on>1 || m.chat==on) return nil;
    const UInt8 fields[]={0xf8,0x0c,(UInt8)!on,0x01};
    return [NSData dataWithBytes:fields length:sizeof fields];
}

// room=-1 keeps the saved room. Only a Background Music selection can
// change the room. For cross-mode changes, confirm the disable before
// sending the enable. Empty array = already selected, nil = invalid.
static inline NSArray<NSData *> *listeningPayloads(AudioModes m,int mode,int room) {
    if(listeningMode(m)<0 || mode<0 || mode>2 || room< -1 || room>2) return nil;
    if(mode!=1 && room>=0 && room!=m.room) return nil;
    if(room<0) room=m.room;
    BOOL bgm=mode==1, cinema=mode==2;
    if(bgm && (!m.bgm || room!=m.room) && m.bgmAvailable!=1) return nil;
    NSMutableArray<NSData *> *plan=[NSMutableArray arrayWithCapacity:2];
    if(m.bgm!=bgm || room!=m.room) {
        const UInt8 fields[]={0xe8,0x09,(UInt8)!bgm,(UInt8)room};
        [plan addObject:[NSData dataWithBytes:fields length:sizeof fields]];
    }
    if(m.cinema!=cinema) {
        const UInt8 fields[]={0xe8,0x04,(UInt8)!cinema};
        NSData *change=[NSData dataWithBytes:fields length:sizeof fields];
        [plan insertObject:change atIndex:cinema ? plan.count : 0];
    }
    return [plan copy];
}
