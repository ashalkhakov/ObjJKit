//
//  OJUExtension.m
//  Objective-J, the UDCode extension
//

#import "OJUExtension.h"
#import "OJUBrowserDebugger.h"
#import "OJUBuildSystem.h"
#import "OJUCommands.h"
#import <ObjJKit/ObjJKit.h>

NSString *const OJUObjectiveJMode = @"objj";

@implementation OJUExtension {
    NSBundle *_bundle;
}

- (void)extensionDidLoad:(NSBundle *)bundle {
    _bundle = bundle;
    [OJUCommands registerCommands];
}

- (void)extensionWillUnload:(NSBundle *)bundle {
}

- (NSArray<Class> *)buildSystemClasses {
    return @[ [OJUBuildSystem class] ];
}

- (NSArray<Class> *)debuggerClasses {
    return @[ [OJUBrowserDebugger class] ];
}

- (NSArray<NSString *> *)languageServerCommandForIdentifier:(NSString *)identifier {
    if (![identifier isEqualToString:OJUObjectiveJMode]) return nil;
    NSString *tool = [_bundle ?: [NSBundle bundleForClass:[self class]] pathForAuxiliaryExecutable:@"objj-lsp"];
    return tool ? @[ tool ] : nil;
}

- (const void *)languageFuncForIdentifier:(NSString *)identifier {
    return [identifier isEqualToString:OJUObjectiveJMode] ? OJObjectiveJLanguageFunction() : NULL;
}

@end
