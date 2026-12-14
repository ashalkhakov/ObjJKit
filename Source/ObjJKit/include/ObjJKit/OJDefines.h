//
//  OJDefines.h
//  ObjJKit
//
//  What the library exports besides its classes: "export" while it is built
//  as a Windows DLL (the GNUmakefile says so), FOUNDATION_EXPORT's import
//  everywhere else.
//

#import <Foundation/Foundation.h>

#ifndef OBJJKIT_EXPORT
#define OBJJKIT_EXPORT FOUNDATION_EXPORT
#endif

OBJJKIT_EXPORT NSErrorDomain const OJErrorDomain;

typedef NS_ENUM(NSInteger, OJErrorCode) {
    OJErrorQuery = 1,       /* a query that does not compile */
};
