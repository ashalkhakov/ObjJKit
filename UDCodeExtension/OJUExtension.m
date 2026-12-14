//
//  OJUExtension.m
//  Objective-J, the UDCode extension
//

#import "OJUExtension.h"
#import <ObjJKit/ObjJKit.h>

NSString *const OJUObjectiveJMode = @"objj";

@implementation OJUExtension

- (void)extensionDidLoad:(NSBundle *)bundle {
}

- (void)extensionWillUnload:(NSBundle *)bundle {
}

- (const void *)languageFuncForIdentifier:(NSString *)identifier {
    return [identifier isEqualToString:OJUObjectiveJMode] ? OJObjectiveJLanguageFunction() : NULL;
}

@end
