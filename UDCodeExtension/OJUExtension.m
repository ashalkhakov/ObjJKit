//
//  OJUExtension.m
//  Objective-J, the UDCode extension
//

#import "OJUExtension.h"
#import "OJUBrowserDebugger.h"
#import "OJUBuildSystem.h"
#import "OJUTemplate.h"
#import <ObjJKit/ObjJKit.h>

NSString *const OJUObjectiveJMode = @"objj";

@implementation OJUExtension {
    NSBundle *_bundle;
}

- (void)extensionDidLoad:(NSBundle *)bundle {
    _bundle = bundle;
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

- (NSArray<UDTemplate *> *)projectTemplates {
    OJToolchain *toolchain = [OJToolchain installedToolchain];
    NSMutableArray<UDTemplate *> *templates = [NSMutableArray array];
    for (OJTemplate *template in toolchain ? [toolchain projectTemplates] : @[])
        [templates addObject:[[OJUTemplate alloc] initWithProjectTemplate:template toolchain:(OJToolchain *)toolchain]];
    return templates;
}

- (NSArray<UDTemplate *> *)fileTemplatesForWorkbench:(id<UDWorkbench>)workbench {
    NSURL *folder = workbench.project.folderURL;
    OJProject *project = folder ? [OJProject projectAtURL:folder] : nil;
    if (!project) return @[];
    OJToolchain *toolchain = [OJToolchain toolchainForProject:project];
    NSMutableArray<UDTemplate *> *templates = [NSMutableArray array];
    for (OJTemplate *template in toolchain ? [toolchain classTemplates] : [OJTemplate classTemplates])
        [templates addObject:[[OJUTemplate alloc] initWithClassTemplate:template project:project]];
    return templates;
}

- (const void *)languageFuncForIdentifier:(NSString *)identifier {
    return [identifier isEqualToString:OJUObjectiveJMode] ? OJObjectiveJLanguageFunction() : NULL;
}

@end
