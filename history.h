#pragma once

// Keep event dates and raw readings separate from their localized display.
@interface XM6Event : NSObject
@property NSDate *date;
@property(readonly) NSString *line, *title;
+ (instancetype)wear:(State)state;
+ (instancetype)power:(Detail)detail;
@end

@implementation XM6Event {
    State _state;
    int _percent, _charge;
    BOOL _power;
}
+ (instancetype)wear:(State)state {
    XM6Event *event=[self new];
    event.date=NSDate.date;
    event->_state=state;
    return event;
}
+ (instancetype)power:(Detail)detail {
    XM6Event *event=[self new];
    event.date=NSDate.date;
    event->_power=YES;
    event->_percent=detail.percent;
    event->_charge=detail.charge;
    return event;
}
- (NSString *)title {
    if(_power) return [NSString stringWithFormat:@"%d%%  ·  %@",_percent,chargeName(_charge)];
    switch(_state) {
        case Worn: return @"Worn";
        case Removed: return @"Not worn";
        case Disconnected: return @"Disconnected";
        case Connecting: return @"Connecting";
        default: return @"No reading";
    }
}
- (NSString *)line {
    NSString *stamp=[NSDateFormatter localizedStringFromDate:_date dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterMediumStyle];
    return _power ? [NSString stringWithFormat:@"%@   ·   %d%%   ·   %@",stamp,_percent,chargeName(_charge)] :
                    [NSString stringWithFormat:@"%@   ·   %@",stamp,self.title.uppercaseString];
}
- (NSImage *)glyph {
    NSString *name;
    if(_power) {
        if(_charge==1) name=@"battery.100.bolt";
        else if(_percent<=12) name=@"battery.0";
        else if(_percent<=37) name=@"battery.25";
        else if(_percent<=62) name=@"battery.50";
        else if(_percent<=87) name=@"battery.75";
        else name=@"battery.100";
    } else switch(_state) {
        case Worn: name=@"headphones"; break;
        case Removed: name=@"headphones.circle"; break;
        case Disconnected: name=@"bolt.horizontal.circle"; break;
        case Connecting: name=@"antenna.radiowaves.left.and.right"; break;
        default: name=@"questionmark.circle"; break;
    }
    return symbol(name,14) ?: symbol(_power ? @"battery.100" : @"headphones",14);
}
- (NSColor *)tint {
    if(_power) {
        if(_charge==1) return NSColor.systemGreenColor;
        return _percent<=15 ? NSColor.systemRedColor : NSColor.labelColor;
    }
    if(_state==Worn) return NSColor.systemGreenColor;
    if(_state==Removed) return NSColor.systemBlueColor;
    if(_state==Waiting) return NSColor.systemOrangeColor;
    return NSColor.secondaryLabelColor;
}
@end

@interface XM6HistoryRows : WearView
@property NSArray<NSNumber *> *separators;
@end
@implementation XM6HistoryRows
- (void)drawRect:(NSRect)dirty {
    [NSColor.separatorColor setFill];
    for(NSNumber *y in _separators) {
        NSRect line=NSMakeRect(44,y.doubleValue,NSWidth(self.bounds)-60,.5);
        if(NSIntersectsRect(dirty,line)) NSRectFillUsingOperation(line,NSCompositingOperationSourceOver);
    }
}
@end

@interface XM6History : WearView
- (void)showEntries:(NSArray<XM6Event *> *)entries battery:(BOOL)battery;
@end
@implementation XM6History {
    NSScrollView *_scroll;
    XM6HistoryRows *_rows;
    NSArray<XM6Event *> *_events;
    NSArray<NSNumber *> *_offsets;
    BOOL _battery;
    NSDate *_day;
}
- (instancetype)initWithFrame:(NSRect)frame {
    if(!(self=[super initWithFrame:frame])) return nil;
    _scroll=[[NSScrollView alloc] initWithFrame:self.bounds];
    _scroll.autoresizingMask=NSViewWidthSizable|NSViewHeightSizable;
    _scroll.drawsBackground=NO;
    _scroll.borderType=NSNoBorder;
    _scroll.scrollerStyle=NSScrollerStyleOverlay;
    _scroll.hasVerticalScroller=YES;
    _scroll.autohidesScrollers=YES;
    _scroll.verticalLineScroll=40;
    _rows=[[XM6HistoryRows alloc] initWithFrame:self.bounds];
    _scroll.documentView=_rows;
    [self addSubview:_scroll];
    return self;
}
- (void)showEmptyState {
    CGFloat center=round(NSMidY(self.bounds)), width=NSWidth(self.bounds);
    NSImageView *icon=[[NSImageView alloc] initWithFrame:NSMakeRect(0,center-53,width,34)];
    icon.image=symbol(_battery ? @"battery.75" : @"headphones",26);
    icon.contentTintColor=NSColor.secondaryLabelColor;
    [icon setAccessibilityElement:NO];
    [_rows addSubview:icon];
    NSTextField *heading=textAt(_rows,_battery ? @"No battery events yet" : @"No wear events yet",
        NSMakeRect(8,center-6,width-16,22),14,NSFontWeightSemibold,NSColor.labelColor);
    heading.alignment=NSTextAlignmentCenter;
    NSString *hint=_battery ? @"Changes in battery level and charging\nwill appear here." :
                              @"Wear changes will appear here when you\nput your headphones on or take them off.";
    NSTextField *detail=textAt(_rows,hint,NSMakeRect(8,center+20,width-16,43),12,NSFontWeightRegular,NSColor.secondaryLabelColor);
    detail.alignment=NSTextAlignmentCenter;
    detail.maximumNumberOfLines=2;
    detail.lineBreakMode=NSLineBreakByWordWrapping;
}
- (void)addEvent:(XM6Event *)event atY:(CGFloat)y {
    CGFloat width=NSWidth(_rows.bounds);
    NSImageView *icon=[[NSImageView alloc] initWithFrame:NSMakeRect(11,y+8,26,24)];
    icon.image=event.glyph;
    icon.contentTintColor=event.tint;
    [icon setAccessibilityElement:NO];
    [_rows addSubview:icon];
    NSString *stamp=shortTime(event.date);
    NSTextField *time=textAt(_rows,stamp,NSZeroRect,12,NSFontWeightRegular,NSColor.labelColor);
    time.alphaValue=.78;
    time.font=[NSFont monospacedDigitSystemFontOfSize:12 weight:NSFontWeightRegular];
    CGFloat tw=MAX(93,ceil([stamp sizeWithAttributes:@{NSFontAttributeName:time.font}].width)+10);
    time.alignment=NSTextAlignmentRight;
    time.frame=NSMakeRect(width-15-tw,y+12,tw,18);
    NSTextField *name=textAt(_rows,event.title,NSMakeRect(43,y+11,width-66-tw,20),13,NSFontWeightMedium,NSColor.labelColor);
    name.toolTip=time.toolTip=event.line;
}
- (void)showEntries:(NSArray<XM6Event *> *)entries battery:(BOOL)battery {
    NSCalendar *cal=NSCalendar.currentCalendar;
    NSDate *today=[cal startOfDayForDate:NSDate.date];
    if(_battery==battery && [_day isEqualToDate:today] && [_events isEqualToArray:entries]) return;

    // Stay at the live edge or preserve the reader's place as rows arrive.
    CGFloat origin=_scroll.contentView.bounds.origin.y;
    XM6Event *anchor=nil;
    CGFloat delta=0;
    if(origin>0 && battery==_battery) {
        for(NSUInteger i=0;i<_offsets.count;i++) {
            CGFloat y=_offsets[i].doubleValue;
            if(y+40>origin) { anchor=_events[_events.count-i-1]; delta=origin-y; break; }
        }
    }
    _events=[entries copy]; _battery=battery; _day=today;
    _rows.subviews=@[];
    CGFloat y=0, newOrigin=0;
    NSMutableArray *offsets=[NSMutableArray array], *lines=[NSMutableArray array];
    NSDate *previous=nil;
    if(!_events.count) [self showEmptyState];
    for(XM6Event *event in _events.reverseObjectEnumerator) {
        if(!previous || ![cal isDate:event.date inSameDayAsDate:previous]) {
            if(previous) y+=4;
            NSString *header=[cal isDateInToday:event.date] ? @"Today" : [cal isDateInYesterday:event.date] ? @"Yesterday" :
                [NSDateFormatter localizedStringFromDate:event.date dateStyle:NSDateFormatterMediumStyle timeStyle:NSDateFormatterNoStyle];
            NSTextField *day=textAt(_rows,header,NSMakeRect(14,y+10,NSWidth(self.bounds)-28,18),
                11.5,NSFontWeightSemibold,NSColor.labelColor);
            day.alphaValue=.78;
            y+=31;
        } else [lines addObject:@(y)];
        [offsets addObject:@(y)];
        if(event==anchor) newOrigin=y+delta;
        [self addEvent:event atY:y];
        y+=40;
        previous=event.date;
    }
    _offsets=offsets;
    _rows.separators=lines;
    [_rows setFrameSize:NSMakeSize(NSWidth(self.bounds),MAX(NSHeight(self.bounds),y+6))];
    [_rows scrollPoint:NSMakePoint(0,MAX(0,newOrigin))];
    _rows.needsDisplay=YES;
}
@end
