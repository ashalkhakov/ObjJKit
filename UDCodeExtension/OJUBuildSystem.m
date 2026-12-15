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
    return project.folderURL && [OJProject projectAtURL:project.folderURL] != nil;
}

+ (NSString *)name {
    return @"Cappuccino";
}

- (OJProject *)cappuccinoProject {
    NSURL *folder = self.project.folderURL;
    return folder ? [OJProject projectAtURL:folder] : nil;
}

- (OJToolchain *)toolchain {
    OJProject *project = self.cappuccinoProject;
    return project ? [OJToolchain toolchainForProject:project] : nil;
}

- (NSDictionary *)inferredSettings {
    OJProject *project = self.cappuccinoProject;
    OJToolchain *toolchain = project ? [OJToolchain toolchainForProject:project] : nil;
    NSMutableDictionary *settings = [NSMutableDictionary dictionary];
    NSArray<NSString *> *build = [toolchain buildCommandForProject:project];
    NSArray<NSString *> *clean = [toolchain cleanCommandForProject:project];
    if (build) settings[@"build"] = OJShellCommandLine(build);
    if (clean) settings[@"clean"] = OJShellCommandLine(clean);
    // Run: the page that loads its sources as they are, in a browser
    NSString *page = project.debugPage;
    if (page && [toolchain serveCommandForProject:project port:1]) {
        settings[@"run"] = @{ @"program": page };
        settings[@"debugger"] = OJUBrowserDebuggerName;
    }
    return settings;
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
