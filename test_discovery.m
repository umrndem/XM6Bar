// Offline. Only the UUID and attribute constants come from IOBluetooth.
#include "discovery.h"
#include <assert.h>

@interface FakeIDField : NSObject
@property NSNumber *value;
@end
@implementation FakeIDField
- (NSNumber *)getNumberValue { return self.value; }
@end

@interface FakePairedDevice : NSObject
@property NSString *name;
@property BOOL isConnected;
@property NSDictionary *attributes;
@end
@implementation FakePairedDevice
- (id)getServiceRecordForUUID:(IOBluetoothSDPUUID *)uuid {
    assert(self.isConnected);
    assert([uuid isEqual:[IOBluetoothSDPUUID uuid16:0x1200]]);
    return self.attributes ? self : nil;
}
- (id)getAttributeDataElement:(UInt16)attribute {
    FakeIDField *field=[FakeIDField new];
    field.value=self.attributes[@(attribute)];
    return field;
}
@end

int main(void) {
    @autoreleasepool {
        assert(xm6Match(nil,@2,@0x054c,@0x0f8a)==XM6ProductMatch);
        assert(xm6Match(@"Desk",nil,@0x054c,@0x0f8a)==XM6ProductMatch);
        assert(xm6Match(@"XM6",@1,@0x054c,@0x0f8a)==XM6NoMatch);
        assert(xm6Match(@"WH-1000XM6",@2,@0x054c,@0x0f8b)==XM6NoMatch);
        assert(xm6Match(@"XM6",nil,@0x1234,nil)==XM6NoMatch);
        assert(xm6Match(@"Desk",@2,@0x054c,nil)==XM6NoMatch);
        assert(xm6Match(@"WH-1000XM5",nil,nil,nil)==XM6NoMatch);
        assert(xm6Match(@"WF-1000XM6",nil,nil,nil)==XM6NoMatch);
        assert(xm6Match(@"my XM6",nil,nil,nil)==XM6NoMatch);
        assert(xm6Match(@"xm6",nil,nil,nil)==XM6NameMatch);
        assert(xm6Match(@"wh-1000xm6",@2,@0x054c,nil)==XM6NameMatch);
        FakePairedDevice *named=[FakePairedDevice new], *renamed=[FakePairedDevice new];
        named.isConnected=YES;
        named.name=@"XM6";
        renamed.name=@"Desk headphones";
        renamed.attributes=@{@0x0201:@0x054c,@0x0202:@0x0f8a,@0x0205:@2};
        NSArray *devices=@[named,renamed];
        assert((id)xm6FromPaired(devices)==named);
        renamed.isConnected=YES;
        assert((id)xm6FromPaired(devices)==renamed);
        renamed.attributes=@{@0x0201:@0x054c,@0x0202:@0x0001,@0x0205:@2};
        named.attributes=renamed.attributes;
        assert(!xm6FromPaired(devices));
        puts("PASS XM6 cached Device ID, rename, name fallback and conflicting identities");
    }
}
