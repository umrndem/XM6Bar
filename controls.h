#pragma once
#import "sound.h"
#import "requests.h"

// This is the complete set of intents accepted from AppKit. No arbitrary
// data or setting changes can enter through the Terminal status port.
typedef enum {
    ChangeNoise=1, ChangeLevel, ChangeVoice, ChangeVolume, ChangeEQ,
    ChangeChat, ChangeListening, ChangeRoom, ChangePause, ChangeBands, ChangeAutoPowerOff
} Control;
@interface AudioAction : NSObject
@property Control kind;
@property int value;
@property unsigned session;
@property double created;
@property BOOL cancelled;
@property(copy) NSData *gains;
// A reversible edit first captures the actual selected curve. The output
// remains nil unless the headset supplied all ten bands in this transaction.
@property BOOL selectForPreview;
@property(copy) NSData *selectedBands;
@property BOOL previewBands, restoringBands;
@end
@implementation AudioAction
@end

static Detail currentDetail(Detail d) {
    double t=now();
    if(!recentReport(d.batteryStamp,t,45)) d.percent=d.charge=-1;
    if(!recentReport(d.noiseStamp,t,NoiseReportLifetime)) { d.mode=UnknownNoise; d.level=d.voice=-1; }
    if(!recentReport(d.pauseStamp,t,75)) d.pause=-1;
    if(!recentReport(d.autoPowerOffStamp,t,75)) d.autoPowerOff=-1;
    if(!recentReport(d.volumeStamp,t,35)) d.volume=-1;
    if(!recentReport(d.eqStamp,t,65)) {d.eq=-1; d.hasBands=NO;}
    if(!recentReport(d.modes.availabilityStamp,t,65)) d.modes.bgmAvailable=-1;
    if(!recentReport(d.modes.chatStamp,t,65)) d.modes.chat=-1;
    if(!recentReport(d.modes.bgmStamp,t,65)) d.modes.bgm=d.modes.room=-1;
    if(!recentReport(d.modes.cinemaStamp,t,65)) d.modes.cinema=-1;
    return d;
}
static BOOL canEdit(Detail d,Control kind) {
    switch(kind) {
        case ChangeLevel: case ChangeVoice:
            if(d.mode!=Ambient) return NO;
            // fall through
        case ChangeNoise:
            return d.mode!=UnknownNoise && d.level>=0 && d.level<=20 && d.voice>=0 && d.voice<=1;
        case ChangeVolume: return d.volume>=0 && d.volume<=30;
        case ChangeBands: return d.eq>0 && listeningMode(d.modes)==0;
        case ChangeEQ: return d.eq>=0 && listeningMode(d.modes)==0;
        case ChangePause: return d.pause==0 || d.pause==1;
        case ChangeAutoPowerOff: return d.autoPowerOff==0 || d.autoPowerOff==1;
        case ChangeChat: return d.modes.chat==0 || d.modes.chat==1;
        case ChangeListening: return listeningMode(d.modes)>=0;
        case ChangeRoom: return listeningMode(d.modes)==1 && d.modes.bgmAvailable==1;
    }
    return NO;
}
static NSArray<NSData *> *planChange(Detail d,Control kind,int value) {
    if(!canEdit(d,kind)) return nil;
    switch(kind) {
        case ChangeNoise: case ChangeLevel: case ChangeVoice: {
            int mode=kind==ChangeNoise ? value : (int)d.mode;
            int level=kind==ChangeLevel ? value : d.level;
            int voice=kind==ChangeVoice ? value : d.voice;
            if(mode<NoiseOff || mode>Ambient || level<0 || level>20 || voice<0 || voice>1) return nil;
            if(mode==(int)d.mode && level==d.level && voice==d.voice) return @[];
            const UInt8 fields[]={0x68,0x17,1,mode!=NoiseOff,mode==Ambient,(UInt8)voice,(UInt8)level};
            return @[[NSData dataWithBytes:fields length:sizeof fields]];
        }
        case ChangeVolume: {
            if(value<0 || value>30) return nil;
            if(value==d.volume) return @[];
            const UInt8 fields[]={0xa8,0x20,(UInt8)value};
            return @[[NSData dataWithBytes:fields length:sizeof fields]];
        }
        case ChangeEQ: {
            NSData *payload=xm6EQSet(value);
            if(!payload) return nil;
            return d.eq==value ? @[] : @[payload];
        }
        case ChangePause: {
            if(value<0 || value>1) return nil;
            if(value==d.pause) return @[];
            const UInt8 fields[]={0xf8,1,(UInt8)!value};
            return @[[NSData dataWithBytes:fields length:sizeof fields]];
        }
        case ChangeAutoPowerOff: {
            if(value<0 || value>1) return nil;
            if(value==d.autoPowerOff) return @[];
            const UInt8 fields[]={0x28,0x05,value ? 0x10 : 0x11,0};
            return @[[NSData dataWithBytes:fields length:sizeof fields]];
        }
        case ChangeBands: return nil; // Only planCurve accepts signed gains.
        case ChangeChat: {
            if(value==d.modes.chat) return @[];
            NSData *payload=chatPayload(d.modes,value);
            return payload ? @[payload] : nil;
        }
        case ChangeListening: return listeningPayloads(d.modes,value,-1);
        case ChangeRoom: return value<0 ? nil : listeningPayloads(d.modes,1,value);
    }
    return nil;
}

static NSData *curveData(Detail d) {
    return d.hasBands ? [NSData dataWithBytes:d.gains length:10] : nil;
}
static NSArray<NSData *> *planCurve(Detail d,NSData *gains) {
    if(!gains || !canEdit(d,ChangeBands)) return nil;
    NSData *payload=xm6EQSetBands(gains);
    if(!payload) return nil;
    if(d.eq==0xa0 && [curveData(d) isEqualToData:gains]) return @[];
    return @[payload];
}
static BOOL continuousControl(Control kind) {
    return kind==ChangeVolume || kind==ChangeLevel || kind==ChangeBands;
}
// Validate again at the transport boundary. Each write has exactly one
// corresponding read. In particular 0xf8 is restricted to pause on removal and Speak-to-Chat.
static Request verificationFor(NSData *payload) {
    const UInt8 *p=payload.bytes;
    size_t n=payload.length;
    if(n==7 && p[0]==0x68 && p[1]==0x17 && p[2]==1 && p[3]<=1 && p[4]<=p[3] && p[5]<=1 && p[6]<=20) return NoiseStatus;
    if(n==3 && p[0]==0xa8 && p[1]==0x20 && p[2]<=30) return VolumeStatus;
    if(xm6EQIsBandSet(payload)) return EQStatus;
    if(n==4 && p[0]==0x58 && [xm6EQSet(p[2]) isEqualToData:payload]) return EQStatus;
    if(n==4 && p[0]==0xf8 && p[1]==0x0c && p[2]<=1 && p[3]==1) return ChatStatus;
    if(n==4 && p[0]==0xe8 && p[1]==9 && p[2]<=1 && p[3]<=2) return BackgroundStatus;
    if(n==3 && p[0]==0xe8 && p[1]==4 && p[2]<=1) return CinemaStatus;
    if(n==3 && p[0]==0xf8 && p[1]==1 && p[2]<=1) return PauseStatus;
    if(validAutoPowerOff(p,n) && p[0]==0x28) return AutoPowerOffStatus;
    return ReadCount;
}
// d must contain ONLY data observed after this particular send. A protocol
// ACK or ambiguous ANC/Off response cannot confirm a change.
static BOOL matchesReport(NSData *payload,Detail d) {
    const UInt8 *p=payload.bytes;
    switch(verificationFor(payload)) {
        case NoiseStatus: return d.mode==(!p[3] ? NoiseOff : p[4] ? Ambient : NoiseCancelling) && d.voice==p[5] && d.level==p[6];
        case VolumeStatus: return d.volume==p[2];
        case EQStatus: return payload.length==14 ? xm6EQMatchesBands(payload,d.eq,curveData(d)) : d.eq==p[2];
        case ChatStatus: return d.modes.chat==!p[2];
        case BackgroundStatus: return d.modes.bgm==!p[2] && d.modes.room==p[3];
        case PauseStatus: return d.pause==!p[2];
        case AutoPowerOffStatus: return d.autoPowerOff==(p[2]==0x10);
        case CinemaStatus: return d.modes.cinema==!p[2];
        default: return NO;
    }
}
