//
//  OJUCommands.m
//  Objective-J, the UDCode extension
//

#import "OJUCommands.h"
#import "OJUNewProjectDialog.h"
#import "OJUNewClassDialog.h"
#import <ObjJKit/ObjJKit.h>
#import <objc/runtime.h>

@implementation OJUCommands {
    __weak id<UDWorkbench> _workbench;
}

- (instancetype)initWithWorkbench:(id<UDWorkbench>)workbench {
    if (!(self = [super init])) return nil;
    _workbench = workbench;
    NSNib *nib = [[NSNib alloc] initWithNibNamed:@"OJUMenu" bundle:[NSBundle bundleForClass:[OJUCommands class]]];
    [nib instantiateWithOwner:self topLevelObjects:NULL];
    _menuItems = [_menu.itemArray copy];
    [_menu removeAllItems];
    return self;
}

- (OJProject *)project {
    NSURL *folder = _workbench.project.folderURL;
    return folder ? [OJProject projectAtURL:folder] : nil;
}

- (BOOL)validateMenuItem:(NSMenuItem *)item {
    if (sel_isEqual(item.action, @selector(newProject:))) return [OJToolchain installedToolchain] != nil;
    if (sel_isEqual(item.action, @selector(newClass:))) return self.project != nil;
    return YES;
}

- (IBAction)newProject:(id)sender {
    OJToolchain *toolchain = [OJToolchain installedToolchain];
    if (!toolchain) return;
    // beside the window's project, else in the user's documents
    NSString *location = _workbench.project.folderURL.path.stringByDeletingLastPathComponent
        ?: NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject ?: NSHomeDirectory();
    OJUNewProjectDialog *dialog = [[OJUNewProjectDialog alloc] initWithToolchain:toolchain location:location];
    if ([dialog runModal] != NSModalResponseOK || !dialog.madeProject) return;
    // a folder shown is a project opened, in a window of its own
    [_workbench showURL:dialog.madeProject.folderURL];
}

- (IBAction)newClass:(id)sender {
    OJProject *project = self.project;
    if (!project) return;
    OJToolchain *toolchain = [OJToolchain toolchainForProject:project];
    NSArray<OJTemplate *> *templates = toolchain ? [toolchain classTemplates] : [OJTemplate classTemplates];
    OJUNewClassDialog *dialog = [[OJUNewClassDialog alloc] initWithProject:project templates:templates];
    if ([dialog runModal] != NSModalResponseOK || !dialog.madeFile) return;
    [_workbench showURL:[NSURL fileURLWithPath:dialog.madeFile]];
}

@end
