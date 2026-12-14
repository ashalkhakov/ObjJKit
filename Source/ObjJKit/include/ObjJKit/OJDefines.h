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
    OJErrorClassName,       /* a new class's name that can't be one */
    OJErrorSuperclassName,  /* a new class's superclass's name that can't be one */
    OJErrorFileExists,      /* a new class's file, or a new project's folder, is there already */
    OJErrorTool,            /* a toolchain's tool did not do what was asked */
};
