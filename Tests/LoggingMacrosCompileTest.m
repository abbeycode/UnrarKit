#import <Foundation/Foundation.h>
#import "UnrarKitMacros.h"

#if !UNIFIED_LOGGING_SUPPORTED
#error Expected unified logging on supported deployment targets
#endif

// The including file must still receive its own -Wundef diagnostics.
#if URK_UNDEFINED_IN_CONSUMER // expected-warning {{'URK_UNDEFINED_IN_CONSUMER' is not defined}}
#endif

void checkConditionalLogging(BOOL initialize, int status) {
    if (initialize)
        URKLogInit();
    else
        URKLog("Skipping initialization");

    if (status == 1)
        URKLogError("Error");
    else if (status == 2)
        URKLogFault("Fault");
    else
        URKLogInfo("Status: %d", status);
}
