#define XM6_TEST_PANEL
#define main menu_main
#include "menu.m"
#undef main
#include <assert.h>

// Offline stand-in. No menu extra, Bluetooth session or app delegate.
@interface TestBarItem : NSObject
@property(getter=isVisible) BOOL visible;
@property NSButton *button;
@end
@implementation TestBarItem
@end

// Compare the visible silhouettes at Retina resolution, ignoring transparent padding.
static double centerX(NSImage *photo,NSSize size) {
    NSInteger width=2*size.width,height=2*size.height;
    NSBitmapImageRep *pixels=[[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
        pixelsWide:width pixelsHigh:height bitsPerSample:8 samplesPerPixel:4
        hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    [NSGraphicsContext saveGraphicsState];
    NSGraphicsContext.currentContext=[NSGraphicsContext graphicsContextWithBitmapImageRep:pixels];
    NSRect rect=NSMakeRect(0,0,width,height);
    [photo drawInRect:rect fromRect:NSZeroRect operation:NSCompositingOperationCopy fraction:1];
    [NSGraphicsContext restoreGraphicsState];
    double total=0,weighted=0;
    for(NSInteger y=0;y<height;y++) {
        unsigned char *row=pixels.bitmapData+y*pixels.bytesPerRow;
        for(NSInteger x=0;x<width;x++) {
            unsigned char alpha=row[4*x+3];
            total+=alpha; weighted+=alpha*(x+.5);
        }
    }
    assert(total>0);
    return weighted/total;
}

static void previewIcons(NSArray<NSImage *> *icons) {
    NSSize size=NSMakeSize(36*icons.count,64);
    NSBitmapImageRep *rep=[[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
        pixelsWide:2*size.width pixelsHigh:2*size.height bitsPerSample:8 samplesPerPixel:4
        hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    [NSGraphicsContext saveGraphicsState];
    NSGraphicsContext.currentContext=[NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
    NSAffineTransform *scale=[NSAffineTransform transform];
    [scale scaleBy:2];
    [scale concat];
    for(int row=0;row<2;row++) {
        [[NSColor colorWithWhite:row ? .94 : .12 alpha:1] setFill];
        NSRectFill(NSMakeRect(0,32*row,size.width,32));
        for(NSUInteger i=0;i<icons.count;i++) {
            NSSize s=icons[i].size;
            NSRect r=NSMakeRect(36*i+(36-s.width)/2,32*row+(32-s.height)/2,s.width,s.height);
            [icons[i] drawInRect:r fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1];
        }
    }
    [NSGraphicsContext restoreGraphicsState];
    rep.size=size;
    NSData *png=[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
    assert([png writeToFile:@"build/menu-icons.png" atomically:YES]);
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyProhibited];
        sound=emptyDetail();
        TestBarItem *bar=[TestBarItem new];
        bar.button=[NSButton new];
        bar.button.imagePosition=NSImageLeft;
        item=(NSStatusItem *)bar;
        show(Connecting);
        assert(bar.button.image && bar.button.image.isTemplate==!originalPhoto(0));
        simulateOfflinePhotos=YES;
        assert(menuPhoto(1).isTemplate && finishPhoto(13).isTemplate);
        assert(!validPhotoBytes([@"bogus" dataUsingEncoding:NSUTF8StringEncoding],@"black.png",@"bad"));
        simulateOfflinePhotos=NO;
        assert([photoFilename(0) isEqualToString:@"black.png"]);
        NSMutableArray<NSImage *> *icons=[NSMutableArray array];
        // A separate fixture catches swapped photos even if names and paths
        // are internally consistent. Exercise every possible final byte.
        NSDictionary *expected=@{@1:@"black",@3:@"silver",@5:@"blue",@6:@"pink",@8:@"olive",@13:@"sandstone"};
        Detail sample=emptyDetail();
        assert(sample.finish==-1 && !finishKey(sample.finish));
        for(int i=0;i<256;i++) {
            UInt8 reply[]={5,3,0x30,(UInt8)i};
            assert(acceptDetail(&sample,reply,4) && sample.finish==i);
            NSString *key=expected[@(i)];
            assert(key ? [finishKey(i) isEqual:key] : finishKey(i)==nil);
            NSString *filename=[(key ?: @"black") stringByAppendingPathExtension:@"png"];
            assert([photoFilename(i) isEqual:filename]);
            if(!key) assert([finishName(i) isEqual:@"Unknown"]);
        }
        UInt8 malformed[]={5,3,0x30,5,0};
        assert(!acceptDetail(&sample,malformed,3) && !acceptDetail(&sample,malformed,5));
        malformed[2]=0x10;
        assert(!acceptDetail(&sample,malformed,4) && sample.finish==255);
        puts("PASS all 256 finish bytes, default, unsupported values, wrong series and invalid lengths");
        NSArray<NSNumber *> *finishes=@[@1,@3,@5,@6,@8,@13];
        for(NSNumber *code in finishes) {
            UInt8 product[]={0x05,0x03,0x30,code.unsignedCharValue};
            assert(acceptDetail(&sound,product,sizeof product) && sound.finish==code.intValue);
            show(Worn);
            NSImage *icon=bar.button.image;
            NSString *original=[@"photos" stringByAppendingPathComponent:[finishKey(sound.finish) stringByAppendingPathExtension:@"png"]];
            NSData *photo=[NSData dataWithContentsOfFile:original];
            if(!originalPhoto(sound.finish)) {
                assert(icon && icon.isTemplate);
                show(Removed);
                continue;
            }
            assert(photo.length);
            assert(!validPhotoBytes(photo,@"other.png",[NSString stringWithContentsOfFile:@"photos/SHA256SUMS" encoding:NSUTF8StringEncoding error:nil]));
            assert(bar.visible && [bar.button.title.uppercaseString isEqualToString:@"WORN"]);
            assert(icon && !icon.isTemplate && ![icons containsObject:icon]);
            assert(icon.size.width>0 && icon.size.width<=26 && icon.size.height>0 && icon.size.height<=26);
            [icons addObject:icon];
            repaint();
            assert(bar.button.image==icon);
            show(Removed);
            assert(bar.visible && [bar.button.title.uppercaseString isEqualToString:@"NOT WORN"]);
            assert(bar.button.image==icon);
        }
        if(icons.count!=finishes.count) {
            show(Disconnected);
            assert(!bar.visible);
            puts("PASS offline and partial artwork fallback");
            return 0;
        }
        NSSize header=NSMakeSize(104,104),picker=NSMakeSize(29,29);
        NSImage *black=finishPhoto(1);
        double headerX=centerX(black,header),pickerX=centerX(black,picker);
        double menuX=centerX(icons.firstObject,icons.firstObject.size);
        for(NSUInteger i=0;i<icons.count;i++) {
            int code=finishes[i].intValue;
            NSImage *photo=finishPhoto(code);
            assert(fabs(centerX(photo,header)-headerX)<1);
            assert(fabs(centerX(photo,picker)-pickerX)<1);
            assert(fabs(centerX(icons[i],icons[i].size)-menuX)<1);
        }
        puts("PASS all six finishes line up within one Retina pixel in the panel, picker and menu bar");
        show(Disconnected);
        assert(!bar.visible);
        previewIcons(icons);
        puts("PASS menu photos, finish changes, image reuse and wear labels");
    }
}
