//
//  OJUCommands.h
//  Objective-J, the UDCode extension
//
//  The extension's commands (LanguageInfo.plist's contributes): New
//  Cappuccino Project… (objj.newProject, File › New › Project…'s), a project
//  of one of the installed toolchain's templates, made in
//  OJUNewProjectDialog and opened; New Cappuccino Class… (objj.newClass,
//  File › New › File from Template…'s), a class added to the window's
//  Cappuccino project in OJUNewClassDialog and opened in a tab.
//

#import <AppKit/AppKit.h>
#import <UDCodeKit/UDCodeKit.h>

NS_ASSUME_NONNULL_BEGIN

extern NSString *const OJUNewProjectCommand;
extern NSString *const OJUNewClassCommand;

@interface OJUCommands : NSObject

/// Their handlers, registered with UDCode's (as the extension loads).
+ (void)registerCommands;

/// New Cappuccino Project…: the project made beside @a workbench's (else in
/// the user's documents), opened; nil when cancelled, or no toolchain is
/// installed (said).
+ (nullable NSURL *)makeProjectForWorkbench:(nullable id<UDWorkbench>)workbench;
/// New Cappuccino Class…: the class's file made in @a workbench's project,
/// opened in it; nil when cancelled, or the window's is no Cappuccino
/// project (said).
+ (nullable NSURL *)makeClassForWorkbench:(nullable id<UDWorkbench>)workbench;

@end

NS_ASSUME_NONNULL_END
