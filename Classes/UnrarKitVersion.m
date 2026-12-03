#import "UnrarKit.h"

#ifndef SWIFT_PACKAGE
#import "URKBuildVersion.h"
#endif

#define URK_STRINGIFY_VALUE(value) #value
#define URK_STRINGIFY(value) URK_STRINGIFY_VALUE(value)

double UnrarKitVersionNumber = URK_BUILD;
const unsigned char UnrarKitVersionString[] = URK_STRINGIFY(URK_RELEASE);
