// Offline AppKit test. No app delegate, Bluetooth session or saved profile writes.
#define XM6_TEST_PANEL
#define main menu_main
#include "menu.m"
#undef main
#include <assert.h>

// In-memory substitute so the test has no dependency on a user's saved EQ.
@interface TestEditor : CurveEditor
@property(copy) NSData *slot;
@property BOOL simulateMotion;
@end
@implementation TestEditor
- (BOOL)canAnimate { return _simulateMotion; }
- (NSData *)storedCurve:(NSInteger)i { return i==2 ? _slot : nil; }
@end

static Detail reportWithCurve(NSData *curve) {
    Detail d=emptyDetail();
    UInt8 background[]={0xe7,9,1,1}, cinema[]={0xe7,4,1};
    assert(acceptDetail(&d,background,sizeof background));
    assert(acceptDetail(&d,cinema,sizeof cinema));
    NSMutableData *report=[xm6EQSetBands(curve) mutableCopy];
    assert(report.length==14);
    ((UInt8 *)report.mutableBytes)[0]=0x59;
    assert(acceptDetail(&d,report.bytes,report.length));
    return d;
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyProhibited];
        NSArray<NSString *> *names=xm6ProfileNames();
        assert([names containsObject:@"Rock"] && [names containsObject:@"Jazz"]);
        assert([NSSet setWithArray:names].count==names.count);
        for(NSString *name in names) {
            NSData *curve=xm6ProfileCurve(name);
            assert(name.length && curve.length==10 && xm6EQIsBandSet(xm6EQSetBands(curve)));
            assert([xm6MatchProfile(curve) isEqualToString:name]);
            Detail d=reportWithCurve(curve);
            assert([xm6ActiveEQ(d) isEqualToString:name]);
            // A coincidental band match must not relabel Sony presets or Off.
            for(NSNumber *code in @[@0,@0x30,@0x31,@0x32,@0x33,@0xa1]) {
                d.eq=code.intValue;
                assert([xm6ActiveEQ(d) isEqualToString:xm6EQName(d.eq)]);
            }
            UInt8 presetOnly[]={0x57,4,0xa0,0};
            assert(acceptDetail(&d,presetOnly,sizeof presetOnly));
            assert(!d.hasBands && [xm6ActiveEQ(d) isEqualToString:@"Custom"]);
        }
        int8_t other[]={-6,6,-5,5,-4,4,-3,3,-2,2};
        NSData *unknown=[NSData dataWithBytes:other length:sizeof other];
        assert(!xm6MatchProfile(unknown) && !xm6MatchProfile(nil));
        assert([xm6ActiveEQ(reportWithCurve(unknown)) isEqualToString:@"Custom"]);
        puts("PASS distinct ten-band profiles and exact matching on reported Custom curves only");

        TestEditor *editor=[[TestEditor alloc] initWithFrame:NSMakeRect(0,0,364,366)];
        editor.backDefaults=[[NSUserDefaults alloc] initWithSuiteName:NSUUID.UUID.UUIDString];
        __block NSUInteger sends=0,commits=0,resets=0,backs=0;
        __block NSData *sent=nil;
        editor.send=^(NSData *gains){ ++sends; sent=[gains copy]; };
        editor.commit=^{ ++commits; };
        editor.resetPreview=^{ ++resets; };
        editor.dismiss=^{ ++backs; };
        NSData *rock=xm6ProfileCurve(@"Rock"), *jazz=xm6ProfileCurve(@"Jazz");
        Detail original=reportWithCurve(rock), target=reportWithCurve(jazz);
        [editor start:original];
        [editor previewProfile:@"Rock"];
        assert([editor.curve isEqualToData:rock] && !sends && !editor.draft && !editor.apply.enabled);
        [editor previewProfile:@"Jazz"];
        assert(sends==1 && [sent isEqualToData:jazz] && editor.draft && !editor.apply.enabled);
        assert([editor.heading.stringValue isEqualToString:@"Preview"]);
        assert([editor.hint.stringValue containsString:@"Back asks"]);
        editor.sendingBands=YES;
        [editor syncDevice:reportWithCurve(unknown)];
        assert([editor.curve isEqualToData:jazz] && editor.draft);
        [editor syncDevice:target]; [editor applyDraft:nil];
        assert(!commits && !editor.apply.enabled);
        editor.sendingBands=NO;
        Detail partial=target;
        UInt8 presetOnly[]={0x57,4,0xa0,0};
        assert(acceptDetail(&partial,presetOnly,sizeof presetOnly));
        [editor syncDevice:partial]; [editor applyDraft:nil];
        assert(!commits && !editor.apply.enabled && editor.draft && editor.graph.hidden);
        Detail wrong=target; wrong.eq=0x30;
        [editor syncDevice:wrong]; [editor applyDraft:nil];
        assert(!commits && !editor.apply.enabled);
        [editor syncDevice:target];
        assert(editor.draft && editor.apply.enabled && [editor.curve isEqualToData:jazz]);
        [editor applyDraft:nil];
        assert(commits==1 && sends==1 && !resets);
        puts("PASS instant profile preview, Apply after exact echo only, no duplicate write on commit");

        [editor start:original];
        NSSlider *first=editor.bands.firstObject;
        first.doubleValue=2.4; [editor moved:first];
        assert(first.doubleValue==2 && !editor.draft && sends==1);
        first.doubleValue=2.6; [editor moved:first];
        assert(first.doubleValue==3 && editor.draft && sends==2 && !editor.apply.enabled);
        NSData *intermediate=sent;
        assert([editor.numbers.firstObject.stringValue isEqualToString:@"+3"]);
        editor.sendingBands=YES;
        first.intValue=5; [editor moved:first]; [editor syncDevice:reportWithCurve(intermediate)];
        assert(sends==3 && editor.draft && first.intValue==5 && [editor.curve isEqualToData:sent]);
        first.intValue=2; [editor moved:first];
        assert(!editor.draft && !editor.apply.enabled && !editor.reset.enabled && resets==1);
        [editor syncDevice:reportWithCurve(intermediate)];
        assert([editor.curve isEqualToData:rock]);
        editor.sendingBands=NO; [editor syncDevice:original];
        assert([editor.bands.lastObject.accessibilityLabel isEqualToString:@"16 kHz"]);
        assert([xm6CurveSummary(editor.device) containsString:@"1 kHz"]);
        puts("PASS snapped real-time gains, old echoes, rapid reversal to original and accessible frequencies");

        [editor start:partial]; [editor previewProfile:@"Jazz"]; [editor applyDraft:nil];
        assert(!editor.curve && !editor.apply.enabled && !editor.load.enabled && !editor.save.enabled);
        assert(!first.enabled && [editor.numbers.firstObject.stringValue isEqualToString:@"—"]);
        assert(editor.graph.hidden && !editor.graph.points && sends==3);
        [editor start:original];
        [editor previewProfile:@"Jazz"];
        [editor syncDevice:target];
        [editor syncDevice:reportWithCurve(unknown)];
        [editor resetToDevice:nil];
        assert(!editor.draft && [editor.curve isEqualToData:rock] && resets==2);
        [editor syncDevice:original]; [editor previewProfile:@"Jazz"];
        [editor goBack:nil];
        assert(!backs && editor.prompt.superview && !editor.prompt.save.enabled);
        [editor confirmExit:editor.prompt.discard];
        assert(backs==1 && commits==1 && sends==5);
        puts("PASS unavailable bands block previews, Revert restores opening curve and Back offers Discard");

        Detail heavy=original,clear=original;
        heavy.eq=0x30; clear.eq=0x31;
        [editor start:heavy]; [editor previewPreset:clear];
        assert(editor.draft && editor.targetPreset==0x31 && editor.apply.enabled && sends==5);
        [editor syncDevice:original];
        assert(!editor.apply.enabled);
        [editor syncDevice:clear]; [editor applyDraft:nil];
        assert(commits==2);
        first.intValue=4; [editor moved:first];
        assert(sends==6 && editor.targetPreset==0xa0 && !editor.apply.enabled);
        [editor syncDevice:reportWithCurve(sent)];
        assert(editor.apply.enabled && editor.draft);
        [editor resetToDevice:nil];
        assert(resets==3 && editor.targetPreset==0x30 && !editor.draft);
        puts("PASS Sony preset changes with identical gains, editing targets Custom, Revert restores preset identity");

        [editor start:original];
        assert(editor.savedHeader.hidden && editor.savedSeparator.hidden);
        editor.slot=[NSData data]; [editor updateSlots];
        NSMenuItem *slot=[editor.load.menu itemWithTag:2];
        assert(!slot.enabled && slot.hidden);
        editor.slot=jazz; [editor updateSlots];
        assert(slot.enabled && !slot.hidden && !editor.savedHeader.hidden);
        [editor loadProfile:slot];
        assert(editor.draft && [editor.curve isEqualToData:jazz] && sends==7);
        [editor previewFailed]; [editor syncDevice:target]; [editor applyDraft:nil];
        assert(!editor.apply.enabled && commits==2);
        [editor enableChanges:NO]; [editor previewProfile:@"Flat"];
        assert(!first.enabled && !editor.load.enabled && sends==7);
        [editor enableChanges:YES]; [editor loadProfile:slot];
        assert(sends==8 && !editor.apply.enabled);
        [editor syncDevice:target]; assert(editor.apply.enabled);
        puts("PASS saved profiles preview live, failed writes block Apply and permit retry");

        [editor start:original]; editor.simulateMotion=YES;
        [editor previewProfile:@"Jazz"];
        assert(editor.motion && [editor.curve isEqualToData:jazz] && sends==9);
        first.intValue=6; [editor moved:first];
        assert(!editor.motion && sends==10 && first.intValue==6);
        const int8_t *out=sent.bytes,*desired=jazz.bytes;
        assert(out[0]==6 && !memcmp(out+1,desired+1,9));
        [editor previewProfile:@"Pop"];
        NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:1.0];
        while(editor.motion && deadline.timeIntervalSinceNow>0)
            [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.025]];
        assert(!editor.motion && sends==11 && [sent isEqualToData:xm6ProfileCurve(@"Pop")]);
        for(int i=0;i<10;i++) assert(editor.bands[i].doubleValue==((const int8_t *)sent.bytes)[i]);
        puts("PASS animated sliders never send intermediate curves or delay direct manipulation");

        [editor start:heavy]; editor.simulateMotion=NO;
        AudioSlider *tracking=(AudioSlider *)first;
        tracking.trackingDrag=YES;
        tracking.intValue=3; [editor moved:tracking];
        tracking.intValue=2; [editor moved:tracking];
        assert([sent isEqualToData:rock] && editor.resetOnRelease && resets==3);
        tracking.intValue=1; [editor moved:tracking];
        tracking.trackingDrag=NO; tracking.dragFinished();
        assert(!editor.resetOnRelease && first.intValue==1 && resets==3);
        tracking.trackingDrag=YES;
        tracking.intValue=2; [editor moved:tracking];
        tracking.trackingDrag=NO; tracking.dragFinished();
        assert(resets==4 && !editor.draft && editor.targetPreset==heavy.eq);
        [editor start:partial]; [editor enableChanges:YES]; [editor previewPreset:heavy];
        assert(!editor.curve && !first.enabled && !editor.apply.enabled && !editor.load.enabled && !editor.save.enabled);
        puts("PASS crossing the original gain keeps dragging live and release restores the original preset");
    }
    return 0;
}
