#pragma once
// Main-thread state for one editor on one live headset. Sony's Custom slot is
// shared by all ten-band writes. Capture it before the first audible edit,
// and keep it separate from the original (possibly factory) preset.
typedef enum {
    PreviewIdle, SelectingPreset, ReadingCustom, PlayingCurve, RestoringCurve, RestoringPreset
} PreviewStep;
@interface EQPreview : NSObject
@property unsigned session;
@property Detail original;
@property(copy) NSData *saved, *desired;
@property PreviewStep step;
@property BOOL switched, wrote, reverting, exiting, failed;
@end
@implementation EQPreview
@end
static EQPreview *preview;
// Never replay a write after a disconnect. Keep the old gains in memory
// so the user can explicitly preview and apply them after reconnecting.
static void rememberInterruptedPreview(void) {
    if(preview.wrote && xm6EQSetBands(preview.saved)) {
        panel.editor.recoveryCurve=preview.saved;
        [panel.editor updateSlots];
    }
}
static void clearPreview(void) {
    preview=nil;
    panel.resettingPreview=NO;
}
static BOOL previewAvailable(void) {
    return preview && preview.session && preview.session==activeSession &&
        readerSession==activeSession && live(current) && recentReport(lastRead,now(),3.5) &&
        canEdit(fresh(),ChangeBands);
}
static void queueAction(AudioAction *a) {
    a.session=activeSession;
    a.created=now();
    pending.cancelled=YES;
    pending=a;
    panel.busy=YES;
    panel.adjustment=a;
    @synchronized(AudioAction.class) { queued=a; changeWaiting=true; }
    repaint();
}
static void audition(PreviewStep step,int preset,NSData *gains) {
    AudioAction *a=[AudioAction new];
    preview.step=step;
    if(gains) {
        a.kind=ChangeBands;
        a.gains=gains;
        a.previewBands=YES;
        a.restoringBands=step==RestoringCurve;
    } else {
        a.kind=ChangeEQ;
        a.value=preset;
        a.selectForPreview=YES;
    }
    queueAction(a);
}
static void playLatestCurve(void) {
    if(!previewAvailable() || !xm6EQSetBands(preview.saved) || !xm6EQSetBands(preview.desired)) {
        [panel.editor previewFailed];
        return;
    }
    preview.wrote=YES;
    audition(PlayingCurve,0,preview.desired);
}
static void previewGains(NSData *gains) {
    if(!panelOpen || panel.editor.hidden || !previewAvailable() ||
       preview.reverting || !xm6EQSetBands(gains)) return;
    preview.desired=gains;
    // Coalesce slider motion while selecting Custom. Never write over an
    // unmeasured curve, even when a preset-only reply arrives first.
    if(preview.step==ReadingCustom || preview.step==SelectingPreset) return;
    if(fresh().eq!=0xa0 || !preview.saved) {
        preview.switched=YES;
        audition(ReadingCustom,0xa0,nil);
    } else playLatestCurve();
}
static void selectPreview(int preset) {
    if(!panelOpen || !previewAvailable() || pending || preset<=0 || !xm6EQSet(preset)) return;
    preview.switched=YES;
    panel.editor.selectingPreset=YES;
    panel.resettingPreview=YES;
    audition(SelectingPreset,preset,nil);
}
static void finishReturn(BOOL restored) {
    if(!restored) rememberInterruptedPreview();
    BOOL exiting=preview.exiting;
    BOOL failed=preview.failed || !restored;
    if(exiting) clearPreview();
    else {
        preview.step=PreviewIdle;
        preview.desired=nil;
        preview.reverting=NO;
        preview.failed=NO;
        panel.resettingPreview=NO;
        if(failed) [panel.editor previewFailed];
    }
    repaint();
}
static void continueReturn(void) {
    if(!previewAvailable()) { finishReturn(NO); return; }
    if(preview.wrote) {
        if(!xm6EQSetBands(preview.saved)) { finishReturn(NO); return; }
        audition(RestoringCurve,0,preview.saved);
    } else if(preview.switched) {
        audition(RestoringPreset,preview.original.eq,nil);
    } else finishReturn(YES);
}
// Discard, outside dismissal and Revert share a rollback. If a write
// is already in flight, wait for it before taking a fresh read for the undo.
static void returnPreview(BOOL exiting) {
    if(exiting) [panel endEditingSound];
    if(!preview) return;
    // During a confirmation another controller can change the headset.
    // A different preset or full curve after an acknowledged preview belongs
    // to that controller. Do not overwrite it when leaving the editor.
    if(exiting && !preview.reverting && !pending && panel.editor.draft && !panel.editor.failed) {
        Detail latest=fresh();
        if(latest.eq>0 && (latest.eq!=panel.editor.targetPreset ||
            (latest.hasBands && ![panel.editor matchesTarget:latest]))) {
            rememberInterruptedPreview();
            clearPreview();
            repaint();
            return;
        }
    }
    preview.exiting|=exiting;
    if(preview.reverting) return;
    preview.reverting=YES;
    panel.resettingPreview=YES;
    preview.desired=nil;
    [panel.editor enableChanges:NO];
    if(!pending) continueReturn();
}
static void keepPreview(void) {
    Detail latest=fresh();
    if(!panelOpen || !previewAvailable() || pending || preview.reverting ||
       !panel.editor.canApply || !latest.hasBands ||
       latest.eq!=panel.editor.targetPreset || ![panel.editor.curve isEqualToData:curveData(latest)]) return;
    if(latest.eq==0xa0 && [panel.editor.recoveryCurve isEqualToData:panel.editor.curve])
        panel.editor.recoveryCurve=nil;
    // The verified preview is already playing. Apply commits by releasing the
    // rollback snapshot. No second headset write or audible glitch.
    clearPreview();
    [panel endEditingSound];
    repaint();
}
static void previewFinished(AudioAction *a,BOOL ok) {
    PreviewStep step=preview.step;
    if(step==SelectingPreset) panel.editor.selectingPreset=NO;
    preview.step=PreviewIdle;
    panel.resettingPreview=preview.reverting;
    if(!previewAvailable()) {
        rememberInterruptedPreview();
        clearPreview();
        [panel endEditingSound];
        return;
    }
    if(step==RestoringCurve) {
        if(!ok) { finishReturn(NO); return; }
        preview.wrote=NO;
        continueReturn();
        return;
    }
    if(step==RestoringPreset) {
        if(ok) preview.switched=NO;
        finishReturn(ok);
        return;
    }
    if(preview.reverting) { continueReturn(); return; }
    if(step==SelectingPreset || step==ReadingCustom) {
        if(!ok || !xm6EQSetBands(a.selectedBands) || fresh().eq!=a.value) {
            preview.failed=YES;
            returnPreview(NO);
            return;
        }
        if(a.value==0xa0 && !preview.saved) preview.saved=a.selectedBands;
        if(preview.desired) playLatestCurve();
        else {
            Detail confirmed=fresh();
            confirmed.hasBands=YES;
            [a.selectedBands getBytes:confirmed.gains length:10];
            [panel.editor previewPreset:confirmed];
        }
    } else if(!ok) [panel.editor previewFailed];
}
static void configurePreview(void) {
    panel.beginPreview=^(Detail start) {
        preview=[EQPreview new];
        preview.original=start;
        preview.session=activeSession;
        if(start.eq==0xa0) preview.saved=curveData(start);
    };
    panel.choosePreset=^(int target){selectPreview(target);};
    panel.editor.send=^(NSData *gains){previewGains(gains);};
    panel.editor.commit=^{keepPreview();};
    panel.editor.dismiss=^{returnPreview(YES);};
    panel.editor.resetPreview=^{returnPreview(NO);};
}
