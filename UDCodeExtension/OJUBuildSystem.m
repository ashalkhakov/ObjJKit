//
//  OJUBuildSystem.m
//  Objective-J, the UDCode extension
//

#import "OJUBuildSystem.h"
#import "OJUBrowserDebugger.h"
#import "OJUTestRunner.h"
#import <ObjJKit/ObjJKit.h>

@implementation OJUBuildSystem {
    OJBuildOutput *_output;
}

+ (BOOL)buildsProject:(UDProject *)project {
    return project.folderURL && [OJProject projectsInFolderURL:project.folderURL].count > 0;
}

+ (NSString *)name {
    return @"Cappuccino";
}

- (OJProject *)cappuccinoProject {
    NSURL *folder = self.project.folderURL;
    return folder ? [OJProject projectAtURL:folder] : nil;
}

- (OJToolchain *)toolchain {
    OJProject *project = self.cappuccinoProject ?: [OJProject projectsInFolderURL:self.project.folderURL].firstObject;
    return project ? [OJToolchain toolchainForProject:project] : nil;
}

- (NSDictionary *)inferredSettings {
    OJProject *project = self.cappuccinoProject;
    return project ? [self settingsOfProject:project inFolder:nil] : @{};
}

/// What @a project's scheme says: its build and clean (its settings', else
/// its toolchain's), and its page run in a browser (served by what its
/// settings name, else by its toolchain). @a folder: where it is in the
/// folder UDCode opened, its commands run there; nil: it is that folder.
- (NSDictionary *)settingsOfProject:(OJProject *)project inFolder:(NSString *)folder {
    OJToolchain *toolchain = [OJToolchain toolchainForProject:project];
    NSMutableDictionary *settings = [NSMutableDictionary dictionary];
    NSArray<NSString *> *build = [toolchain buildCommandForProject:project];
    NSArray<NSString *> *clean = [toolchain cleanCommandForProject:project];
    NSString *there = folder ? [OJShellCommandLine(@[ @"cd", folder ]) stringByAppendingString:@" && "] : @"";
    NSString *buildLine = project.buildCommandLine ?: build ? OJShellCommandLine(build) : nil;
    if (buildLine) settings[@"build"] = [there stringByAppendingString:buildLine];
    if (clean) settings[@"clean"] = [there stringByAppendingString:OJShellCommandLine(clean)];
    // Run: the page that loads its sources as they are, in a browser
    NSString *page = project.debugPage;
    if (page && (project.servedURL || [toolchain serveCommandForProject:project port:1])) {
        settings[@"run"] = folder ? @{ @"program": [folder stringByAppendingPathComponent:page], @"directory": folder }
                                  : @{ @"program": page };
        settings[@"debugger"] = OJUBrowserDebuggerName;
    }
    return settings;
}

/// The folder's own project's scheme, else one for each application in its
/// folders (a server's web applications), named as each is.
- (NSArray<UDScheme *> *)schemes {
    if (self.cappuccinoProject) return [super schemes];
    NSString *root = self.project.folderURL.path;
    NSMutableArray<UDScheme *> *schemes = [NSMutableArray array];
    for (OJProject *each in [OJProject projectsInFolderURL:self.project.folderURL]) {
        if (each.kind != OJProjectKindApplication) continue;
        NSString *path = each.folderURL.path;
        if (![path hasPrefix:[root stringByAppendingString:@"/"]]) continue;
        NSString *folder = [path substringFromIndex:root.length + 1];
        [schemes addObject:[[UDScheme alloc] initWithName:each.name buildSystem:self
                                                 settings:[self settingsOfProject:each inFolder:folder]]];
    }
    return schemes;
}

- (NSString *)testCommand {
    OJProject *project = self.cappuccinoProject;
    NSArray<NSString *> *command = [[OJToolchain toolchainForProject:project] testCommandForProject:project files:nil tests:nil];
    return command ? OJShellCommandLine(command) : nil;
}

- (NSArray<UDTestRunner *> *)testRunners {
    return @[ [[OJUTestRunner alloc] initWithProject:self.project] ];
}

- (BOOL)readLine:(NSString *)line inFolder:(NSString *)folder diagnostic:(UDDiagnosticItem **)diagnostic path:(NSString **)path {
    if (!_output) _output = [self.toolchain buildOutput];
    OJIssue *issue = [_output issueOfLine:line];
    if (!issue) return NO;
    NSString *file = issue.path.isAbsolutePath ? issue.path : [folder stringByAppendingPathComponent:issue.path];
    *path = file.stringByStandardizingPath;
    *diagnostic = [[UDDiagnosticItem alloc] initWithLine:(NSInteger)MAX(issue.line, 1u)
                                                  column:issue.column == NSNotFound ? 0 : (NSInteger)issue.column
                                                 message:issue.message
                                                severity:issue.severity == OJIssueSeverityWarning ? UDDiagnosticSeverityWarning
                                                                                                  : UDDiagnosticSeverityError
                                                  source:UDDiagnosticSourceBuild];
    return YES;
}

@end
