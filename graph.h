#pragma once
#import "profiles.h"

// Draw actual reported steps with a zero reference line. Missing data
// intentionally leaves a blank space, distinct from a flat curve.
@interface EQGraph : NSView
@property(nonatomic,copy) NSData *points;
- (void)displayReading:(Detail)d;
@end
@implementation EQGraph
- (NSView *)hitTest:(NSPoint)point { (void)point; return nil; }
- (void)viewDidChangeEffectiveAppearance { [super viewDidChangeEffectiveAppearance]; self.needsDisplay=YES; }
- (void)displayReading:(Detail)d {
    NSData *next=curveData(d);
    if(self.hidden!=(next==nil)) self.hidden=!next;
    if(_points!=next && ![_points isEqualToData:next]) {
        self.points=next;
        self.needsDisplay=YES;
    }
}
- (void)drawRect:(NSRect)dirty {
    (void)dirty;
    if(_points.length!=10) return;
    const int8_t *steps=_points.bytes;
    NSRect r=NSInsetRect(self.bounds,2,2);
    CGFloat zero=NSMidY(r);
    BOOL high=NSWorkspace.sharedWorkspace.accessibilityDisplayShouldIncreaseContrast;
    [(high ? NSColor.secondaryLabelColor : NSColor.separatorColor) setStroke];
    [NSBezierPath strokeLineFromPoint:NSMakePoint(NSMinX(r),zero) toPoint:NSMakePoint(NSMaxX(r),zero)];
    NSBezierPath *curve=[NSBezierPath bezierPath],*nodes=[NSBezierPath bezierPath];
    for(int i=0;i<10;i++) {
        NSPoint p=NSMakePoint(NSMinX(r)+NSWidth(r)*i/9.0,zero+steps[i]*NSHeight(r)/12.);
        if(i==0) [curve moveToPoint:p]; else [curve lineToPoint:p];
        [nodes appendBezierPathWithOvalInRect:NSMakeRect(p.x-1.5,p.y-1.5,3,3)];
    }
    [NSColor.labelColor set];
    curve.lineWidth=high ? 1.75 : 1.15; curve.lineJoinStyle=NSLineJoinStyleRound;
    [curve stroke]; [nodes fill];
}
@end
