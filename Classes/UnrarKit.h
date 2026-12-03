//
//  UnrarKit.h
//  UnrarKit
//
//  Created by Dov Frankel on 1/9/2015.
//  Copyright (c) 2015 Abbey Code. All rights reserved.
//

#import <Foundation/Foundation.h>

//! Build number within the marketing version, or zero when unavailable.
FOUNDATION_EXPORT double UnrarKitVersionNumber;

//! Full release tag, or "development" for an untagged build.
FOUNDATION_EXPORT const unsigned char UnrarKitVersionString[];


#import <UnrarKit/URKArchive.h>
#import <UnrarKit/URKFileInfo.h>
