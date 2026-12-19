//
//  OJUTemplate.m
//  Objective-J, the UDCode extension
//

#import "OJUTemplate.h"
#import "OJUNewProjectDialog.h"
#import "OJUNewClassDialog.h"
#import <ObjJKit/ObjJKit.h>

@implementation OJUTemplate {
    OJToolchain *_toolchain;
    OJProject *_project;
}

- (instancetype)initWithProjectTemplate:(OJTemplate *)template toolchain:(OJToolchain *)toolchain {
    if (!(self = [super initWithName:template.name section:@"Cappuccino" summary:template.summary])) return nil;
    _template = template;
    _toolchain = toolchain;
    return self;
}

- (instancetype)initWithClassTemplate:(OJTemplate *)template project:(OJProject *)project {
    if (!(self = [super initWithName:template.name section:@"Cappuccino" summary:template.summary])) return nil;
    _template = template;
    _project = project;
    return self;
}

- (nullable NSURL *)makeInFolderURL:(nullable NSURL *)folder {
    if (_project) {
        OJUNewClassDialog *dialog = [[OJUNewClassDialog alloc] initWithProject:_project templates:@[ _template ]];
        if ([dialog runModal] != NSModalResponseOK || !dialog.madeFile) return nil;
        return [NSURL fileURLWithPath:dialog.madeFile];
    }
    NSString *location = folder.path
        ?: NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject ?: NSHomeDirectory();
    OJUNewProjectDialog *dialog = [[OJUNewProjectDialog alloc] initWithToolchain:_toolchain templates:@[ _template ] location:location];
    if ([dialog runModal] != NSModalResponseOK || !dialog.madeProject) return nil;
    return dialog.madeProject.folderURL;
}

@end
