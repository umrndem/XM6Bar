#pragma once
#import <IOBluetooth/IOBluetooth.h>

// Device ID (SDP 0x1200) survives user renames. Source 2 is the USB-IF
// namespace. The product is independent of the device's firmware version.
// Observed on a WH-1000XM6 and corroborated by
// https://github.com/VyomJain6904/sony-headphones-linux/issues/2
typedef enum { XM6NoMatch, XM6NameMatch, XM6ProductMatch } XM6Match;
static XM6Match xm6Match(NSString *name, NSNumber *source, NSNumber *vendor, NSNumber *product) {
    if ((source && ![source isEqualToNumber:@2]) ||
        (vendor && ![vendor isEqualToNumber:@0x054c]) ||
        (product && ![product isEqualToNumber:@0x0f8a])) return XM6NoMatch;
    if (vendor && product) return XM6ProductMatch;
    // Older or incomplete SDP caches can lack Device ID. Keep the previous
    // exact-name behavior only if no available attribute contradicts it.
    NSString *upper=name.uppercaseString;
    return [upper isEqualToString:@"WH-1000XM6"] || [upper isEqualToString:@"XM6"]
        ? XM6NameMatch : XM6NoMatch;
}

static IOBluetoothDevice *xm6FromPaired(NSArray<IOBluetoothDevice *> *paired) {
    IOBluetoothDevice *fallback=nil;
    IOBluetoothSDPUUID *pnp=[IOBluetoothSDPUUID uuid16:kBluetoothSDPUUID16ServiceClassPnPInformation];
    for (IOBluetoothDevice *device in paired) {
        if (!device.isConnected) continue;
        IOBluetoothSDPServiceRecord *record=[device getServiceRecordForUUID:pnp];
        NSNumber *source=[[record getAttributeDataElement:kBluetoothSDPAttributeDeviceIdentifierVendorIDSource] getNumberValue];
        NSNumber *vendor=[[record getAttributeDataElement:kBluetoothSDPAttributeDeviceIdentifierVendorID] getNumberValue];
        NSNumber *product=[[record getAttributeDataElement:kBluetoothSDPAttributeDeviceIdentifierProductID] getNumberValue];
        XM6Match match=xm6Match(device.name,source,vendor,product);
        if (match==XM6ProductMatch) return device;
        if (match==XM6NameMatch && !fallback) fallback=device;
    }
    return fallback;
}
