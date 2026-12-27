#define XM6_TEST_PANEL
#define main menu_main
#include "menu.m"
#undef main
#include <assert.h>
// Local stand-in for the menu extra. Tests never add a live menu item.
@interface TestBarItem : NSObject
@property(getter=isVisible) BOOL visible;
@property NSButton *button;
@end
@implementation TestBarItem
@end

static void draw(NSString *name, NSString *appearance) {
    NSView *v=panel.view;
    v.appearance=[NSAppearance appearanceNamed:appearance];
    NSWindow *w=[[NSWindow alloc] initWithContentRect:v.bounds styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    w.appearance=v.appearance;
    NSBox *bg=[[NSBox alloc] initWithFrame:v.bounds];
    bg.boxType=NSBoxCustom; bg.borderWidth=0; bg.contentViewMargins=NSZeroSize;
    bg.fillColor=NSColor.windowBackgroundColor;
    w.contentView=bg;
    [bg.contentView addSubview:v];
    w.backgroundColor=NSColor.windowBackgroundColor;
    [w.contentView layoutSubtreeIfNeeded];
    NSBitmapImageRep *img=[bg bitmapImageRepForCachingDisplayInRect:bg.bounds];
    [bg cacheDisplayInRect:bg.bounds toBitmapImageRep:img];
    assert([[img representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:name atomically:YES]);
    [v removeFromSuperview]; w.contentView=nil;
}
int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyProhibited];
        NSApp.applicationIconImage=[[NSImage alloc] initWithContentsOfFile:@"build/AppIcon.icns"];
        sound=emptyDetail();
        panel=[WearPanel new];
        UInt8 product[]={0x05,0x03,0x30,0x01};
        assert(acceptDetail(&sound,product,4) && sound.finish==1);
        UInt8 battery[]={0x23,0,88,0}, anc[]={0x67,0x19,1,1,0,0,20,0,0}, pause[]={0xf7,1,0};
        assert(acceptDetail(&sound,battery,sizeof battery));
        assert(acceptDetail(&sound,anc,sizeof anc));
        assert(acceptDetail(&sound,pause,sizeof pause));
        assert(sound.percent==88 && sound.charge==0 && sound.mode==NoiseCancelling && sound.pause==1);
        UInt8 bg[]={0xe7,9,1,1}, cn[]={0xe7,4,1}, av[]={0xe3,9,0,0}, chat[]={0xf7,12,1,1}, eq[]={0x57,4,0x30,10,9,9,7,6,5,6,7,8,8,7}, vol[]={0xa7,32,14};
        assert(acceptDetail(&sound,bg,sizeof bg) && acceptDetail(&sound,cn,sizeof cn));
        assert(acceptDetail(&sound,av,sizeof av) && acceptDetail(&sound,chat,sizeof chat));
        assert(acceptDetail(&sound,eq,sizeof eq) && acceptDetail(&sound,vol,sizeof vol));
        [panel refresh:Worn detail:fresh() since:now()-318 at:NSDate.date];
        __block int click=0;
        __block Control key=0;
        __block int val=0;
        panel.change=^(Control k,int value){key=k; val=value; click++;};
        assert(panel.noise.enabled && !panel.focus.enabled && !panel.levelSlider.enabled);
        assert(panel.volumeSlider.enabled && panel.eq.enabled && panel.chat.enabled && panel.pause.enabled);
        assert(panel.ambientRows.hidden && !panel.presetRow.hidden && !panel.eqGraph.hidden);
        CGFloat standardHeight=NSHeight(panel.view.frame);
        assert(standardHeight==438 && NSMaxY(panel.voiceGroup.frame)==standardHeight-14);
        assert(panel.wearHistory.action==@selector(showWearLog:));
        assert(!panel.logArrow.hidden && NSMinX(panel.logArrow.frame)>NSMinX(panel.elapsed.frame));
        [panel refreshClock:Worn since:now()-3617 at:NSDate.date];
        assert([panel.summary containsString:@"1:00:17"]);
        assert(NSMaxX(panel.logArrow.frame)<NSMaxX(panel.wearHistory.frame));
        [panel changed:panel.focus]; assert(click==0);
        panel.noise.selectedSegment=1; [panel changed:panel.noise];
        assert(click==1 && key==ChangeNoise && val==Ambient);
        [panel.eq selectItemWithTag:0x31]; [panel changed:panel.eq];
        assert(click==2 && key==ChangeEQ && val==0x31);
        panel.volumeSlider.doubleValue=7.3; [panel changed:panel.volumeSlider];
        assert(click==3 && key==ChangeVolume && val==7);
        panel.busy=YES; [panel changed:panel.volumeSlider]; assert(click==3);
        [panel refresh:Worn detail:fresh() since:now()-318 at:NSDate.date];
        assert([panel.readingTime hasPrefix:@"Updated "] && ![panel.summary containsString:@"confirmation"]);
        panel.busy=NO;
        [panel refresh:Worn detail:fresh() since:now()-318 at:NSDate.date];
        assert(click==3 && panel.noise.selectedSegment==0 && panel.eq.selectedTag==0x30);
        draw(@"build/dark.png",NSAppearanceNameDarkAqua);
        assert(panel.product.image && panel.product.image.isTemplate==!originalPhoto(panel.shownFinish));
        draw(@"build/black-light.png",NSAppearanceNameAqua);
        panel.pause.state=NSControlStateValueOff;
        [panel changed:panel.pause]; assert(click==4 && key==ChangePause && val==0);
        [panel refresh:Worn detail:fresh() since:now()-318 at:NSDate.date];
        __block int sends=0;
        panel.editor.send=^(NSData *curve){assert(xm6EQSetBands(curve)); sends++;};
        [panel customize:nil]; assert(!panel.editor.hidden && panel.editor.bands.count==10);
        int values[]={3,2,1,-1,-2,-1,0,2,3,2};
        for(int i=0;i<10;i++) {
            panel.editor.bands[i].intValue=values[i];
            [panel.editor moved:panel.editor.bands[i]];
        }
        assert(sends>0 && !panel.editor.apply.enabled);
        int sent=sends; [panel.editor applyDraft:nil]; assert(sends==sent);
        panel.editor.bands[0].intValue=4; [panel.editor moved:panel.editor.bands[0]];
        assert(sends==sent+1);
        draw(@"build/eq-editor.png",NSAppearanceNameDarkAqua);
        [panel endEditingSound]; assert(panel.editor.hidden);
        __block int eqClicks=0;
        panel.change=^(Control k,int value){assert(k==ChangeEQ); val=value; eqClicks++;};
        assert(panel.eqPower.enabled && panel.eqPower.state==NSControlStateValueOn && panel.editEQ.enabled);
        panel.eqPower.state=NSControlStateValueOff;
        [panel changed:panel.eqPower]; assert(eqClicks==1 && val==0);
        Detail disabled=fresh(); disabled.eq=0;
        memset(disabled.gains,0,10);
        [panel refresh:Worn detail:disabled since:now()-318 at:NSDate.date];
        assert(panel.eqPower.enabled && !panel.eqPower.state && !panel.eq.enabled && !panel.editEQ.enabled);
        assert(panel.presetRow.hidden && panel.eqGraph.hidden && NSHeight(panel.view.frame)==standardHeight-40);
        draw(@"build/eq-off.png",NSAppearanceNameDarkAqua);
        panel.eqPower.state=NSControlStateValueOn;
        [panel changed:panel.eqPower]; assert(eqClicks==2 && val==0x30);
        panel.lastPreset=0xa0;
        [panel changed:panel.eqPower]; assert(eqClicks==3 && val==0xa0);
        [panel refresh:Worn detail:fresh() since:now()-318 at:NSDate.date];
        [panel.eq selectItemWithTag:1001];
        [panel changed:panel.eq];
        assert(!panel.editor.hidden && [panel.editor.curve isEqualToData:xm6ProfileCurve(@"Jazz")]);
        assert(panel.eq.selectedTag==0x30 && eqClicks==3 && sends==sent+2);

        Detail custom=fresh(); custom.eq=0xa0;
        [xm6ProfileCurve(@"Jazz") getBytes:custom.gains length:10];
        [panel refresh:Worn detail:custom since:now()-318 at:NSDate.date];
        draw(@"build/eq-jazz.png",NSAppearanceNameDarkAqua);
        draw(@"build/eq-jazz-light.png",NSAppearanceNameAqua);
        assert(panel.editor.draft && panel.editor.apply.enabled && [panel.editor.active.stringValue containsString:@"Jazz"]);
        [panel endEditingSound];
        assert([panel.eq.title containsString:@"Jazz"] && [panel.summary containsString:@"31 Hz"]);
        draw(@"build/eq-active.png",NSAppearanceNameDarkAqua);
        [panel refresh:Worn detail:fresh() since:now()-318 at:NSDate.date];
        assert(eqClicks==3 && sends==sent+2 && panel.eq.selectedTag==0x30);
        puts("PASS EQ off, on, retained preset, first-use Custom, genre preview and synchronized active profile");
        puts("PASS pause toggle, live EQ, confirmed Apply and leaving the editor");
        UInt8 amb[]={0x69,0x19,1,1,1,1,8,0,0}, off[]={0x69,0x19,1,0,0,0,20,0,0};
        UInt8 charging[]={0x25,0,100,1};
        assert(acceptDetail(&sound,amb,sizeof amb) && acceptDetail(&sound,charging,sizeof charging));
        assert(sound.percent==100 && sound.charge==1 && sound.mode==Ambient && sound.level==8 && sound.voice==1);
        product[3]=3;
        assert(acceptDetail(&sound,product,4) && sound.finish==3);
        [panel refresh:Removed detail:fresh() since:now()-6 at:NSDate.date];
        assert(panel.shownFinish==3 && [panel.product.toolTip containsString:@"Silver"]);
        assert(panel.levelSlider.enabled && panel.focus.enabled);
        assert(!panel.ambientRows.hidden && NSHeight(panel.view.frame)==standardHeight+80);
        draw(@"build/light.png",NSAppearanceNameAqua);
        Detail music=fresh(); music.modes.bgm=1;
        [panel refresh:Removed detail:music since:now()-6 at:NSDate.date];
        assert(panel.room.enabled && panel.eqRow.hidden && !panel.roomRow.hidden && !panel.eq.enabled);
        assert(panel.presetRow.hidden && NSHeight(panel.view.frame)==standardHeight+40);
        draw(@"build/music.png",NSAppearanceNameDarkAqua);
        Detail cinema=fresh(); cinema.modes.cinema=1;
        [panel refresh:Removed detail:cinema since:now()-6 at:NSDate.date];
        assert(panel.eqRow.hidden && panel.roomRow.hidden && panel.presetRow.hidden);
        assert(NSHeight(panel.soundGroup.frame)==80 && NSMaxY(panel.voiceGroup.frame)==NSHeight(panel.view.frame)-14);
        puts("PASS compact layouts, direct wear log, timer, Ambient, Standard, Background Music and Cinema");
        [panel refresh:Waiting detail:music since:now() at:nil];
        assert(!panel.chat.enabled && !panel.volumeSlider.enabled && !panel.noise.enabled && !panel.listening.enabled);
        assert(click==4);
        puts("PASS control mappings, user actions, no writes from refresh, gated controls");
        for (NSNumber *c in @[@1,@3,@5,@6,@8,@13]) {
            product[3]=c.unsignedCharValue;
            assert(acceptDetail(&sound,product,4));
            [panel refresh:Removed detail:fresh() since:now()-6 at:NSDate.date];
            assert(panel.shownFinish==c.intValue && panel.product.image && panel.product.image.isTemplate==!originalPhoto(panel.shownFinish));
            assert([panel.product.toolTip containsString:finishName(c.intValue)]);
            if(c.intValue<16) draw([NSString stringWithFormat:@"build/%@.png",finishKey(c.intValue)],NSAppearanceNameDarkAqua);
        }
        product[3]=0xfe;
        assert(acceptDetail(&sound,product,4));
        [panel refresh:Removed detail:fresh() since:now()-6 at:NSDate.date];
        assert(panel.shownFinish==0xfe && [photoFilename(0xfe) isEqualToString:@"black.png"]);
        assert([panel.product.toolTip isEqualToString:@"Sony WH-1000XM6"]);
        [panel selectPhoto:13 forFinish:0xfe];
        assert(displayCode(0xfe)==13 && [panel.product.toolTip containsString:@"Sandstone"]);
        assert(displayCode(1)==1 && displayCode(0)==0);
        [panel selectPhoto:0 forFinish:0xfe];
        assert(displayCode(0xfe)==0xfe);
        [panel updatePhoto:0];
        [panel selectPhoto:3 forFinish:0];
        assert(displayCode(0)==3 && displayCode(-1)==-1);
        [panel selectPhoto:0 forFinish:0];
        assert(displayCode(0)==0);
        [photoDefaults() setInteger:11 forKey:overrideKey(5)];
        assert(displayCode(5)==13 && !finishKey(11));
        [photoDefaults() removeObjectForKey:overrideKey(5)];
        puts("PASS six automatic photos, unsupported and default overrides, Automatic reset and legacy manual Sandstone");
        assert(acceptDetail(&sound,off,sizeof off) && sound.mode==NoiseOff);
        UInt8 partial[]={0x67,0x19,1,0,0,0,20,0,0};
        assert(acceptDetail(&sound,partial,sizeof partial) && sound.mode==NoiseOff);
        sound=emptyDetail();
        assert(acceptDetail(&sound,partial,sizeof partial) && sound.mode==AncOrOff);
        assert(!acceptDetail(&sound,battery,2) && sound.percent==-1);
        sound.noiseStamp-=50;
        assert(fresh().mode==UnknownNoise);
        TestBarItem *bar=[TestBarItem new]; bar.button=[NSButton new];
        item=(NSStatusItem *)bar;
        show(Connecting); assert(bar.visible);
        show(Worn); assert(bar.visible && [bar.button.title isEqualToString:@"WORN"]);
        show(Removed); assert(bar.visible && [bar.button.title isEqualToString:@"NOT WORN"]);
        show(Waiting); assert(![bar.button.title containsString:@"WORN"]);
        assert(acceptDetail(&sound,battery,sizeof battery));
        show(Disconnected); assert(!bar.visible && sound.percent==-1);
        show(Connecting); assert(bar.visible);
        show(Removed); assert([bar.button.title isEqualToString:@"NOT WORN"]);
        show(Disconnected); assert(!bar.visible);
        assert(panel.wearLog.count>=3 && [panel.wearLog.lastObject.line containsString:@"DISCONNECTED"]);
        for(int i=0;i<100;i++) [panel recordWear:i%2 ? Worn : Removed];
        assert(panel.wearLog.count==50 && [panel.wearLog.lastObject.line containsString:@"WORN"]);
        [panel showWearLog:nil];
        assert(panel.page==WearPage && panel.history && panel.mainContent.hidden);
        NSScrollView *scroll=(NSScrollView *)panel.history.subviews.firstObject;
        [scroll.documentView scrollPoint:NSMakePoint(0,82)];
        [panel recordWear:Removed];
        assert(panel.wearLog.count==50 && fabs(scroll.contentView.bounds.origin.y-122)<1);
        [panel showBatteryLog:nil]; [panel showWearLog:nil];
        assert(panel.page==WearPage && panel.parentPage==SoundPage);
        assert(panel.logCopyButton.enabled && [panel.logCopyButton.title isEqual:@"Copy Log"]);
        [panel clearLog:nil];
        assert(!panel.wearLog.count && !panel.logCopyButton.enabled && !panel.clearEvents.enabled);
        [panel backPage:nil]; assert(!panel.mainContent.hidden && panel.page==SoundPage);
        Detail power=emptyDetail(); power.percent=87;
        for(int flag=0;flag<=3;flag++) { power.charge=flag; [panel recordPower:power]; }
        assert(panel.batteryLog.count==4 && [panel.batteryLog[1].line containsString:@"87%"] && [panel.batteryLog[1].line containsString:@"Charging"]);
        assert([panel.batteryLog[2].line containsString:@"unknown"] && [panel.batteryLog[3].line containsString:@"complete"]);
        [panel options:nil]; assert(panel.page==SettingsPage && panel.detailPane.superview==panel.view);
        [panel showBatteryLog:nil]; assert(panel.page==BatteryPage && panel.history && panel.logCopyButton.enabled);
        [panel showWearLog:nil]; [panel showBatteryLog:nil];
        assert(panel.parentPage==SettingsPage);
        [panel clearLog:nil]; assert(!panel.batteryLog.count && !panel.clearEvents.enabled);
        [panel recordPower:power]; assert(panel.logCopyButton.enabled && panel.batteryLog.count==1);
        [panel backPage:nil]; assert(panel.page==SettingsPage && !panel.history);
        [panel showPhotos:nil]; assert(panel.page==PhotoPage);
        [panel backPage:nil]; assert(panel.page==SettingsPage);
        [panel backPage:nil]; assert(panel.page==SoundPage && !panel.detailPane);
        puts("PASS inline settings, photos, direct and nested log navigation, live updates and empty states");
        puts("PASS bounded wear history, charging at 87%, unknown and completed flags, clearing");
        puts("PASS connected, wear change, timeout, hidden on disconnect, reappearance");
        puts("PASS readout, power flags, ANC, ambient, voice, ambiguous, off, stale data");
    }
}
