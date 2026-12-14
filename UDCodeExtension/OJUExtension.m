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
    NSMapTable<id<UDWorkbench>, OJUCommands *> *_commands;     // a window's, while it is there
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

- (NSArray<NSMenuItem *> *)editorMenuItemsForWorkbench:(id<UDWorkbench>)workbench {
    if (!_commands) _commands = [NSMapTable weakToStrongObjectsMapTable];
    OJUCommands *commands = [_commands objectForKey:workbench];
    if (!commands) {
        commands = [[OJUCommands alloc] initWithWorkbench:workbench];
        [_commands setObject:commands forKey:workbench];
    }
    return commands.menuItems;
}

- (const void *)languageFuncForIdentifier:(NSString *)identifier {
    return [identifier isEqualToString:OJUObjectiveJMode] ? OJObjectiveJLanguageFunction() : NULL;
}

@end
