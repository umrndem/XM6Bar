// The installer caches optional Sony PNGs outside the signed application.
// Validate the exact bytes passed to AppKit against the bundled manifest.
#import <CommonCrypto/CommonDigest.h>

static NSString *photoFilename(int code) {
    return [(finishKey(code) ?: @"black") stringByAppendingPathExtension:@"png"];
}
static BOOL validPhotoBytes(NSData *bytes,NSString *filename,NSString *manifest) {
    if(!bytes.length || bytes.length>4*1024*1024 || !manifest.length) return NO;
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(bytes.bytes,(CC_LONG)bytes.length,digest);
    NSMutableString *line=[NSMutableString stringWithCapacity:96];
    for(unsigned i=0;i<sizeof digest;i++) [line appendFormat:@"%02x",digest[i]];
    [line appendFormat:@"  photos/%@",filename];
    return [[manifest componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet] containsObject:line];
}
#ifdef XM6_TEST_PANEL
static BOOL simulateOfflinePhotos;
#endif
static NSImage *originalPhoto(int choice) {
#ifdef XM6_TEST_PANEL
    if(simulateOfflinePhotos) return nil;
    NSString *directory=@"photos";
    NSString *checksums=@"photos/SHA256SUMS";
#else
    NSString *directory=[NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory,NSUserDomainMask,YES).firstObject
        stringByAppendingPathComponent:@"XM6 Bar/Finishes"];
    NSString *checksums=[NSBundle.mainBundle pathForResource:@"SHA256SUMS" ofType:nil];
#endif
    static NSMutableDictionary<NSString *,id> *cache;
    if(!cache) cache=[NSMutableDictionary dictionary];
    NSString *filename=photoFilename(choice);
    if(cache[filename]) return cache[filename]==NSNull.null ? nil : cache[filename];
    NSString *path=[directory stringByAppendingPathComponent:filename];
    NSDictionary *info=path ? [NSFileManager.defaultManager attributesOfItemAtPath:path error:nil] : nil;
    NSImage *image=nil;
    if([info.fileType isEqual:NSFileTypeRegular] && info.fileSize<=4*1024*1024 && checksums) {
        NSData *bytes=[NSData dataWithContentsOfFile:path];
        NSString *manifest=[NSString stringWithContentsOfFile:checksums encoding:NSUTF8StringEncoding error:nil];
        if(validPhotoBytes(bytes,filename,manifest)) image=[[NSImage alloc] initWithData:bytes];
    }
    if(!image.isValid) image=nil;
    cache[filename]=image ?: (id)NSNull.null;
    return image;
}
