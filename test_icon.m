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
        assert(bar.button.image && !bar.button.image.isTemplate);
        assert([photoURL(0).lastPathComponent isEqualToString:@"black.png"]);
        NSMutableArray<NSImage *> *icons=[NSMutableArray array];
        for(NSNumber *code in @[@1,@3,@5,@6,@8,@11]) {
            UInt8 product[]={0x05,0x03,0x30,code.unsignedCharValue};
            assert(acceptDetail(&sound,product,sizeof product) && sound.finish==code.intValue);
            show(Worn);
            NSImage *icon=bar.button.image;
            NSString *original=[@"photos" stringByAppendingPathComponent:[finishKey(sound.finish) stringByAppendingPathExtension:@"png"]];
            NSData *bundled=[NSData dataWithContentsOfURL:photoURL(sound.finish)];
            assert([bundled isEqualToData:[NSData dataWithContentsOfFile:original]]);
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
        show(Disconnected);
        assert(!bar.visible);
        previewIcons(icons);
        puts("PASS menu photos, finish changes, image reuse and wear labels");
    }
}
