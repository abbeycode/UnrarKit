//
//  NSString+UnrarKit.m
//  UnrarKit
//
//

#import "NSString+UnrarKit.h"
#include <wchar.h>

@implementation NSString (UnrarKit)

+ (instancetype)stringWithUnichars:(wchar_t *)unichars {
    return [[NSString alloc] initWithBytes:unichars
                                    length:wcslen(unichars) * sizeof(*unichars)
                                  encoding:NSUTF32LittleEndianStringEncoding];
}

@end
