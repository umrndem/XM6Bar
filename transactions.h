// Included inside Monitor. Only the reader worker initiates requests. Delegate
// replies may arrive on a different thread, including during writeSync.
- (void)resetReports {
    @synchronized(self) { _reports=emptyDetail(); }
}
- (Detail)reportsSoFar {
    @synchronized(self) { return _reports; }
}
- (BOOL)activeAction:(AudioAction *)a {
    double sensorStamp=lastRead, t=now();
    return a && !a.cancelled && self.session && a.session==self.session &&
        !done && self.channel && self.ready && !self.closed &&
        recentReport(sensorStamp,t,3.5) && recentReport(a.created,t,5);
}
// Notifications update the display but cannot stand in for the explicit
// preflight GET. Stop multi-request checks if the user moved on meanwhile.
- (BOOL)read:(Request)q forAction:(AudioAction *)a {
    return [self activeAction:a] && [self query:q] && [self activeAction:a];
}
- (BOOL)applyPayload:(NSData *)payload forAction:(AudioAction *)a {
    Request q=verificationFor(payload);
    if(q==ReadCount || ![self activeAction:a]) return NO;
    [self resetReports];
    UInt8 seq=self.seq;
    NSData *wire=xm6Frame(12,seq,payload);
    if(!wire || ![self activeAction:a]) return NO;
    if([self.channel writeSync:(void *)wire.bytes length:(UInt16)wire.length]) {
        self.closed=YES;
        return NO;
    }
    double start=now();
    double settle=continuousControl(a.kind) ? .085 : .34;
    while(!self.closed && !done && now()-start<settle) {
        if(a.cancelled && self.seq!=seq) return NO;
        if(self.seq!=seq && matchesReport(payload,[self reportsSoFar])) return [self activeAction:a];
        tick(.005);
    }
    // No blind resend. If receipt was acknowledged but the feature did not
    // notify, request one fresh measurement after the firmware settles.
    if(self.seq==seq || ![self activeAction:a]) return NO;
    [self query:q];
    if(![self activeAction:a]) return NO;
    if(matchesReport(payload,[self reportsSoFar])) return YES;
    // Some firmware returns the old setting briefly. Recheck the final
    // idle value once, never repeat the write or delay a newer slider move.
    if(continuousControl(a.kind) && [self activeAction:a]) {
        while(!a.cancelled && !self.closed && !done && now()-start<.36) {
            if(matchesReport(payload,[self reportsSoFar])) return [self activeAction:a];
            tick(.008);
        }
        if([self activeAction:a]) [self query:q];
    }
    return [self activeAction:a] && matchesReport(payload,[self reportsSoFar]);
}
- (BOOL)performChange:(AudioAction *)a {
    if(a.selectForPreview) {
        a.selectedBands=nil;
        if(a.kind!=ChangeEQ || a.value<=0 || !xm6EQSet(a.value)) return NO;
    }
    BOOL customOnly=a.previewBands || a.restoringBands;
    if(customOnly && a.kind!=ChangeBands) return NO;
    if(![self activeAction:a] || now()-a.created>2.8) return NO;
    // Volume is an absolute single-field write. Live EQ sends the whole curve.
    // During a drag, use the current session's own reports to avoid extra round
    // trips. Require a fresh Standard mode check before the first curve.
    if(continuousControl(a.kind) && !a.restoringBands) {
        Detail recent;
        @synchronized(self) { recent=currentDetail(_latest); }
        BOOL recentEQ=a.kind==ChangeBands && now()-recent.eqStamp<5 &&
            now()-recent.modes.bgmStamp<5 && now()-recent.modes.cinemaStamp<5;
        if(recentEQ && customOnly && recent.eq!=0xa0) return NO;
        if((a.kind==ChangeVolume || recentEQ) && canEdit(recent,a.kind)) {
            NSArray *plan=a.kind==ChangeBands ? planCurve(recent,a.gains) : planChange(recent,a.kind,a.value);
            if(!plan) return NO;
            if(plan.count) return [self applyPayload:plan.firstObject forAction:a];
            // A value matching our cache can be the last step of a drag.
            // Read it back before considering that final selection confirmed.
        }
    }
    [self resetReports];
    // Re-read all coupled settings before constructing a command. Never fill
    // missing fields with defaults or reuse state from an earlier connection.
    switch(a.kind) {
        case ChangeNoise: case ChangeLevel: case ChangeVoice:
            if(![self read:NoiseStatus forAction:a]) return NO;
            break;
        case ChangePause: if(![self read:PauseStatus forAction:a]) return NO; break;
        case ChangeAutoPowerOff: if(![self read:AutoPowerOffStatus forAction:a]) return NO; break;
        case ChangeChat: if(![self read:ChatStatus forAction:a]) return NO; break;
        case ChangeVolume: if(![self read:VolumeStatus forAction:a]) return NO; break;
        case ChangeListening: case ChangeRoom: case ChangeEQ: case ChangeBands:
            if(![self read:BackgroundStatus forAction:a] || ![self read:CinemaStatus forAction:a]) return NO;
            if((a.kind==ChangeEQ || a.kind==ChangeBands) && ![self read:EQStatus forAction:a]) return NO;
            if((a.kind==ChangeRoom || (a.kind==ChangeListening && a.value==1)) &&
               ![self read:BGMAvailability forAction:a]) return NO;
            break;
        default: return NO;
    }
    if(![self activeAction:a]) return NO;
    Detail fresh=[self reportsSoFar];
    if(customOnly && fresh.eq!=0xa0) return NO;
    // Off or a display-only User slot cannot start a reversible preview.
    if(a.selectForPreview && (fresh.eq<=0 || !xm6EQSet(fresh.eq))) return NO;
    NSArray<NSData *> *commands=a.kind==ChangeBands ? planCurve(fresh,a.gains) : planChange(fresh,a.kind,a.value);
    if(!commands) return NO;
    for(NSData *command in commands) {
        if(![self applyPayload:command forAction:a]) return NO;
    }
    if(a.selectForPreview) {
        // For an already-active preset, the preflight GET is the snapshot.
        // After a SET, only accept a full response seen after that write.
        Detail selected=[self reportsSoFar];
        if(selected.eq!=a.value) return NO;
        if(!selected.hasBands) {
            [self resetReports];
            if(![self read:EQStatus forAction:a]) return NO;
            selected=[self reportsSoFar];
        }
        if(selected.eq!=a.value || !selected.hasBands || ![self activeAction:a]) return NO;
        a.selectedBands=curveData(selected);
        return YES;
    }
    if(a.kind==ChangeRoom || a.kind==ChangeListening) {
        [self resetReports];
        if(![self read:BackgroundStatus forAction:a] || ![self read:CinemaStatus forAction:a]) return NO;
        AudioModes m=[self reportsSoFar].modes;
        [self query:EQStatus];
        return a.kind==ChangeRoom ? (listeningMode(m)==1 && m.room==a.value) :
            (listeningMode(m)==a.value && (a.value!=1 || m.room==fresh.modes.room));
    }
    return YES;
}
- (void)handlePending {
    AudioAction *a=takeChange(self.session);
    if(!a) return;
    if(continuousControl(a.kind)) self.lastAdjust=now();
    BOOL ok=[self performChange:a];
    completeChange(a,ok);
}
