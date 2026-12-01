//
//  URKFileInfo-Private.h
//  UnrarKit
//

#import <UnrarKit/URKFileInfo.h>

@interface URKFileInfo ()

// Byte offset within the volume, or -1 for metadata created through the public factory.
@property (nonatomic, readonly) int64_t headerOffset;

+ (instancetype)fileInfo:(struct RARHeaderDataEx *)fileHeader headerOffset:(int64_t)headerOffset;

@end
