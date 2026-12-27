// CBManager.authorization is a passive status check. Bluetooth access is
// requested by the existing IOBluetooth reader, never by a second scan.
static BOOL accessBlocked(CBManagerAuthorization auth) {
    return auth==CBManagerAuthorizationDenied || auth==CBManagerAuthorizationRestricted;
}
static BOOL presentedAccessHelp;
static NSAlert *connectionHelp;
static void showConnectionHelp(CBManagerAuthorization auth) {
    if(connectionHelp) { [connectionHelp.window orderFrontRegardless]; return; }
    BOOL blocked=accessBlocked(auth);
    NSAlert *alert=[NSAlert new];
    connectionHelp=alert;
    alert.messageText=blocked ? @"XM6 Bar needs Bluetooth access" : @"Connect your WH-1000XM6";
    if(auth==CBManagerAuthorizationRestricted) {
        alert.informativeText=@"This Mac restricts Bluetooth access. Check Privacy & Security in System Settings or contact your administrator.";
    } else if(blocked) {
        alert.informativeText=@"In System Settings, open Privacy & Security → Bluetooth and allow XM6 Bar. The menu bar icon appears when your headphones connect.";
    } else {
        alert.informativeText=@"Connect your headphones in Bluetooth settings and allow XM6 Bar access if asked. Renamed pairs are recognized by their Bluetooth product ID. If the icon stays hidden, reconnect the headphones.";
    }
    [alert addButtonWithTitle:blocked ? @"Open Privacy Settings" : @"Open Bluetooth Settings"];
    [alert addButtonWithTitle:@"Close"];
    NSModalResponse answer=[alert runModal];
    connectionHelp=nil;
    if(answer==NSAlertFirstButtonReturn) {
        NSString *link=blocked ? @"x-apple.systempreferences:com.apple.preference.security?Privacy_Bluetooth"
            : @"x-apple.systempreferences:com.apple.BluetoothSettings";
        [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:link]];
    }
}
static void checkBluetoothAccess(void) {
    CBManagerAuthorization auth=CBManager.authorization;
    if(!accessBlocked(auth)) {presentedAccessHelp=NO; return;}
    if(!presentedAccessHelp && !connectionHelp) {
        presentedAccessHelp=YES;
        showConnectionHelp(auth);
    }
}
