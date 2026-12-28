#pragma once
typedef enum { Version, Capabilities, FirstWear, SecondCapabilities, SecondWear, ChargeStatus, NoiseStatus, PauseStatus, FinishStatus, VolumeStatus, EQStatus, ChatStatus, BackgroundStatus, CinemaStatus, BGMAvailability, AutoPowerOffStatus, ReadCount } Request;
static const UInt8 reads[ReadCount][3]={
    {12,0,0}, {12,6,0}, {12,0xf2,16}, {14,6,0}, {14,0xf2,0},
    {12,0x22,0}, {12,0x66,0x19}, {12,0xf6,1}, {12,0x04,0x03},
    {12,0xa6,0x20}, {12,0x56,4}, {12,0xf6,0x0c}, {12,0xe6,9}, {12,0xe6,4}, {12,0xe2,9},
    {12,0x26,0x05}
};
