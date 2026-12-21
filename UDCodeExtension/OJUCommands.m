//
//  OJUCommands.m
//  Objective-J, the UDCode extension
//

#import "OJUCommands.h"
#import "OJUNewProjectDialog.h"
#import "OJUNewClassDialog.h"
#import <ObjJKit/ObjJKit.h>

NSString *const OJUNewProjectCommand = @"objj.newProject";
NSString *const OJUNewClassCommand = @"objj.newClass";

@implementation OJUCommands

+ (void)registerCommands {
    UDCommandRegistry *commands = [UDCommandRegistry sharedRegistry];
    [commands registerCommand:OJUNewProjectCommand handler:^id(id<UDWorkbench> workbench, NSArray *arguments) {
        return [OJUCommands makeProjectForWorkbench:workbench];
    }];
    [commands registerCommand:OJUNewClassCommand handler:^id(id<UDWorkbench> workbench, NSArray *arguments) {
        return [OJUCommands makeClassForWorkbench:workbench];
    }];
}

/// What can't be made, told in @a workbench's window (else on its own).
+ (void)_tell:(NSString *)message detail:(NSString *)detail workbench:(nullable id<UDWorkbench>)workbench {
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = message;
    alert.informativeText = detail;
    if (workbench.window) [alert beginSheetModalForWindow:(NSWindow *)workbench.window modalDelegate:nil didEndSelector:NULL contextInfo:NULL];
    else [alert runModal];
}

+ (nullable NSURL *)makeProjectForWorkbench:(nullable id<UDWorkbench>)workbench {
    OJToolchain *toolchain = [OJToolchain installedToolchain];
    if (!toolchain) {
        [self _tell:@"No Cappuccino toolchain is installed." detail:@"Install Cappuccino, then make the project again." workbench:workbench];
        return nil;
    }
    NSString *location = workbench.project.folderURL.URLByDeletingLastPathComponent.path
        ?: NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject ?: NSHomeDirectory();
    OJUNewProjectDialog *dialog = [[OJUNewProjectDialog alloc] initWithToolchain:toolchain location:location];
    if ([dialog runModal] != NSModalResponseOK || !dialog.madeProject) return nil;
    NSURL *folder = dialog.madeProject.folderURL;
    [[UDCommandRegistry sharedRegistry] executeCommand:@"vscode.openFolder" workbench:workbench arguments:@[ folder ]];
    return folder;
}

+ (nullable NSURL *)makeClassForWorkbench:(nullable id<UDWorkbench>)workbench {
    NSURL *folder = workbench.project.folderURL;
    OJProject *project = folder ? [OJProject projectAtURL:folder] : nil;
    if (!project) {
        [self _tell:@"A Cappuccino class goes in a Cappuccino project." detail:@"Open the project, then make the class in its window." workbench:workbench];
        return nil;
    }
    OJToolchain *toolchain = [OJToolchain toolchainForProject:project];
    OJUNewClassDialog *dialog = [[OJUNewClassDialog alloc] initWithProject:project
                                                                  templates:toolchain ? [toolchain classTemplates] : [OJTemplate classTemplates]];
    if ([dialog runModal] != NSModalResponseOK || !dialog.madeFile) return nil;
    NSURL *file = [NSURL fileURLWithPath:dialog.madeFile];
    [[UDCommandRegistry sharedRegistry] executeCommand:@"vscode.open" workbench:workbench arguments:@[ file ]];
    return file;
}

@end
