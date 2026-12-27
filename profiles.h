#pragma once
#import "controls.h"

// Local starting points in XM6 gain steps, low to high. These are not
// headset preset codes. The wire only ever sees a validated Custom curve.
typedef struct {
    const char *title;
    int8_t steps[10];
    const char *description;
} EQProfile;
static const EQProfile localEQ[]={
    {"Rock",        { 2, 3, 2, 0,-1, 0, 2, 2, 1, 1}, "Punchy drums and more guitar presence"},
    {"Jazz",        { 1, 1, 2, 1, 0, 1, 1, 0, 1, 2}, "Warm bass with a light lift for cymbals"},
    {"Pop",         { 1, 2, 1, 0,-1, 1, 2, 1, 2, 1}, "Clear vocals over a fuller beat"},
    {"Hip-Hop",     { 4, 3, 2, 0,-1, 0, 1, 1, 1, 0}, "Deeper kicks with space for vocals"},
    {"Electronic",  { 3, 3, 1,-1,-1, 0, 1, 2, 2, 2}, "Deep bass and crisp synths"},
    {"R&B",         { 2, 2, 2, 1, 0, 1, 1, 0, 0, 1}, "Rounded lows and smooth vocals"},
    {"Acoustic",    {-1, 0, 0, 1, 1, 1, 2, 1, 1, 1}, "More detail in strings and vocals"},
    {"Classical",   { 1, 1, 0, 0, 0, 0, 0, 1, 1, 2}, "A subtle lift at both ends"},
    {"Bass Boost",  { 4, 4, 3, 1, 0, 0, 0, 0, 0, 0}, "Extra weight in the low end"},
    {"Vocal",       {-2,-1, 0, 0, 1, 2, 2, 1, 0, 0}, "Bring voices forward"},
    {"Podcast",     {-3,-2,-1, 0, 1, 2, 2, 1,-1,-2}, "Less rumble and clearer speech"},
    {"Flat",        { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0}, "All ten bands at zero"}
};
static inline NSArray<NSString *> *xm6Frequencies(void) {
    return @[@"31",@"63",@"125",@"250",@"500",@"1k",@"2k",@"4k",@"8k",@"16k"];
}
static inline NSString *xm6FrequencyLabel(NSUInteger index) {
    NSString *value=xm6Frequencies()[index];
    if([value hasSuffix:@"k"]) return [NSString stringWithFormat:@"%ld kHz",(long)value.integerValue];
    return [value stringByAppendingString:@" Hz"];
}
static inline NSArray<NSString *> *xm6ProfileNames(void) {
    static NSArray *names;
    static dispatch_once_t once;
    dispatch_once(&once,^{
        NSMutableArray *list=[NSMutableArray array];
        for(size_t i=0;i<sizeof(localEQ)/sizeof(*localEQ);i++)
            [list addObject:[NSString stringWithUTF8String:localEQ[i].title]];
        names=[list copy];
    });
    return names;
}
static inline const EQProfile *xm6Profile(NSString *name) {
    if(!name.length) return NULL;
    NSUInteger i=[xm6ProfileNames() indexOfObject:name];
    return i==NSNotFound ? NULL : &localEQ[i];
}
static inline NSData *xm6ProfileCurve(NSString *name) {
    const EQProfile *p=xm6Profile(name);
    return p ? [NSData dataWithBytes:p->steps length:10] : nil;
}
static inline NSString *xm6MatchProfile(NSData *curve) {
    if(curve.length!=10) return nil;
    for(size_t i=0;i<sizeof(localEQ)/sizeof(*localEQ);i++)
        if(!memcmp(curve.bytes,localEQ[i].steps,10)) return xm6ProfileNames()[i];
    return nil;
}
static inline NSString *xm6ActiveEQ(Detail d) {
    if(d.eq==0xa0 && d.hasBands) {
        NSString *match=xm6MatchProfile(curveData(d));
        if(match) return match;
    }
    return xm6EQName(d.eq);
}
static inline NSString *xm6CurveSummary(Detail d) {
    if(d.eq<0) return @"Equalizer unavailable";
    NSString *title=xm6ActiveEQ(d);
    if(d.eq==0xa0 && ![title isEqualToString:@"Custom"]) title=[title stringByAppendingString:@" (Custom)"];
    if(!d.hasBands) return [title stringByAppendingString:@" · Band values unavailable"];
    NSMutableArray *values=[NSMutableArray array];
    for(int i=0;i<10;i++) {
        NSString *gain=d.gains[i] ? [NSString stringWithFormat:@"%+d",d.gains[i]] : @"0";
        [values addObject:[NSString stringWithFormat:@"%@  %@",xm6FrequencyLabel(i),gain]];
    }
    return [NSString stringWithFormat:@"%@\n%@",title,[values componentsJoinedByString:@"  ·  "]];
}
