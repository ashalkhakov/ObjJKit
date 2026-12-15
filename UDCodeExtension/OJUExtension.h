//
//  OJUExtension.h
//  Objective-J, the UDCode extension
//
//  What UDCode asks the extension (UDExtension): the Objective-J mode's
//  grammar, ObjJKit's.
//

#import <Foundation/Foundation.h>
#import <UDCodeKit/UDExtension.h>

NS_ASSUME_NONNULL_BEGIN

/// The mode's identifier in LanguageInfo.plist.
extern NSString *const OJUObjectiveJMode;

@interface OJUExtension : NSObject <UDExtension>
@end

NS_ASSUME_NONNULL_END
