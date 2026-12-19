//
//  OJUTestRunner.m
//  Objective-J, the UDCode extension
//

#import "OJUTestRunner.h"
#import "OJUBrowserDebugger.h"
#import <ObjJKit/ObjJKit.h>

NSString *const OJUTestKind = @"ojunit";

@implementation OJUTestRunner {
    OJTestOutput *_output;
    NSArray<UDTest *> *_asked;
}

/// The Cappuccino projects whose tests it runs: the folder, when it is
/// one; else those in its folders (a server's web applications and their
/// frameworks).
- (NSArray<OJProject *> *)cappuccinoProjects {
    NSURL *folder = self.project.folderURL;
    if (!folder) return @[];
    OJProject *itself = [OJProject projectAtURL:folder];
    return itself ? @[ itself ] : [OJProject projectsInFolderURL:folder];
}

/// The one of @a projects that the file @a path is in.
- (OJProject *)projectOfFile:(NSString *)path among:(NSArray<OJProject *> *)projects {
    for (OJProject *project in projects) {
        if ([path hasPrefix:[project.folderURL.path stringByAppendingString:@"/"]]) return project;
    }
    return nil;
}

- (void)addTestsToCatalog:(UDTestCatalog *)catalog {
    for (OJProject *project in self.cappuccinoProjects) {
        NSArray<NSString *> *files = project.testFiles;
        if (files.count) [catalog addSourcePaths:files];
        for (NSString *path in files) {
            OJSourceFile *file = [OJSourceFile sourceFileAtPath:path];
            OJDeclaration *testCase = file.testCase;
            if (!testCase) continue;
            UDTestSuite *suite = [catalog addSuiteNamed:testCase.name];
            suite.kind = OJUTestKind;
            suite.path = path;
            suite.line = (NSInteger)[file lineOfIndex:testCase.nameRange.location];
            suite.runner = self;
            for (OJDeclaration *method in testCase.testMethods) {
                UDTest *test = [catalog addTest:method.name toSuite:suite];
                test.path = path;
                test.line = (NSInteger)[file lineOfIndex:method.nameRange.location];
            }
        }
    }
}

- (BOOL)runsSuite:(UDTestSuite *)suite {
    return [suite.kind isEqualToString:OJUTestKind] && suite.path;
}

/// A source file (a new test case's) or what makes a folder a project.
- (BOOL)findsTestsInFile:(NSString *)path {
    NSString *name = path.lastPathComponent;
    if (![path.pathExtension isEqualToString:@"j"] && ![@[ @"Info.plist", @"Jakefile", @"Jakefile.j" ] containsObject:name]) return NO;
    NSString *folder = [self.project.folderURL.path stringByAppendingString:@"/"];
    return [path hasPrefix:folder];
}

/// Its tests import their project's sources: a change to any of them makes
/// the results of all that project's tests outdated.
- (NSArray<UDTest *> *)testsOf:(NSArray<UDTest *> *)tests outdatedByChangesAtPaths:(NSSet<NSString *> *)paths {
    NSArray<OJProject *> *projects = self.cappuccinoProjects;
    NSMutableSet<NSString *> *changed = [NSMutableSet set];
    for (NSString *path in paths) {
        OJProject *project = [path.pathExtension isEqualToString:@"j"] ? [self projectOfFile:path among:projects] : nil;
        if (project) [changed addObject:[project.folderURL.path stringByAppendingString:@"/"]];
    }
    NSMutableArray<UDTest *> *outdated = [NSMutableArray array];
    for (UDTest *test in tests) {
        for (NSString *folder in changed) {
            if ([test.suite.path hasPrefix:folder]) [outdated addObject:test];
        }
    }
    return outdated;
}

/// What runs @a tests (nil: all) of @a project: a suite asked for whole is
/// its file; of another, the tests named. nil: none of them is its.
- (NSArray<NSString *> *)commandOfTests:(NSArray<UDTest *> *)tests project:(OJProject *)project toolchain:(OJToolchain *)toolchain {
    if (!tests) return project.testFiles.count ? [toolchain testCommandForProject:project files:nil tests:nil] : nil;
    NSMutableArray<NSString *> *files = [NSMutableArray array];
    NSMutableDictionary<NSString *, NSMutableArray<NSString *> *> *named = [NSMutableDictionary dictionary];
    NSMutableArray<UDTestSuite *> *suites = [NSMutableArray array];
    NSString *inside = [project.folderURL.path stringByAppendingString:@"/"];
    for (UDTest *test in tests) {
        if ([self runsSuite:test.suite] && [test.suite.path hasPrefix:inside] && ![suites containsObject:test.suite]) [suites addObject:test.suite];
    }
    for (UDTestSuite *suite in suites) {
        NSMutableArray<NSString *> *names = [NSMutableArray array];
        for (UDTest *test in suite.tests) {
            if ([tests containsObject:test]) [names addObject:test.name];
        }
        if (names.count == suite.tests.count) [files addObject:suite.path];
        else named[suite.path] = names;
    }
    return files.count || named.count ? [toolchain testCommandForProject:project files:files tests:named] : nil;
}

/// @a command as a line run in @a project's folder, with @a environment.
- (NSString *)lineOfCommand:(NSArray<NSString *> *)command project:(OJProject *)project
                environment:(NSDictionary<NSString *, NSString *> *)environment {
    NSMutableArray<NSString *> *words = [NSMutableArray array];
    for (NSString *name in [environment.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        [words addObject:[NSString stringWithFormat:@"%@=%@", name, OJShellCommandLine(@[ environment[name] ])]];
    }
    [words addObject:OJShellCommandLine(command)];
    NSString *line = [words componentsJoinedByString:@" "];
    NSString *folder = self.project.folderURL.path, *own = project.folderURL.path;
    if ([own isEqualToString:folder] || ![own hasPrefix:[folder stringByAppendingString:@"/"]]) return line;
    return [NSString stringWithFormat:@"cd %@ && %@", OJShellCommandLine(@[ [own substringFromIndex:folder.length + 1] ]), line];
}

- (NSString *)commandRunningTests:(NSArray<UDTest *> *)tests {
    _asked = [tests copy];
    _output = nil;
    NSMutableArray<NSString *> *steps = [NSMutableArray array];
    for (OJProject *project in self.cappuccinoProjects) {
        OJToolchain *toolchain = [OJToolchain toolchainForProject:project];
        NSArray<NSString *> *command = [self commandOfTests:tests project:project toolchain:toolchain];
        if (command) [steps addObject:[self lineOfCommand:command project:project environment:nil]];
    }
    return [UDTestRunner commandOfSteps:steps];
}

/// The tests (of the first one's project) run under Node waiting for the
/// debugger, which attaches to Node's inspector on a port of this machine
/// (VS Code's node attach).
- (UDTestDebugPlan *)debugPlanForTests:(NSArray<UDTest *> *)tests reason:(NSString **)reason {
    NSArray<OJProject *> *projects = self.cappuccinoProjects;
    UDTest *first = tests.firstObject;
    OJProject *project = first ? [self projectOfFile:first.suite.path ?: first.path among:projects] : nil;
    if (!first) {
        for (OJProject *each in projects) {
            if (each.testFiles.count) {
                project = each;
                break;
            }
        }
    }
    OJToolchain *toolchain = project ? [OJToolchain toolchainForProject:project] : nil;
    uint16_t port = OJFreeLocalPort();
    NSDictionary<NSString *, NSString *> *environment = [toolchain testEnvironmentDebuggedAtPort:port];
    _asked = [tests copy];
    _output = nil;
    NSArray<NSString *> *command = environment ? [self commandOfTests:tests project:project toolchain:toolchain] : nil;
    if (!command) {
        if (reason) *reason = !project ? @"None of these tests is an OJUnit test of the project."
                            : !toolchain ? @"No Cappuccino toolchain that runs this project's tests is installed."
                            : !environment ? [NSString stringWithFormat:@"%@ runs no tests a debugger can attach to.", [[toolchain class] displayName]]
                            : @"None of these tests is an OJUnit test of the project.";
        return nil;
    }
    UDTestDebugPlan *plan = [UDTestDebugPlan planBuilding:nil
                                                debugging:[UDLaunchConfiguration configurationAttachingToPort:port
                                                                                                     debugger:OJUBrowserDebuggerName
                                                                                                    directory:project.folderURL.path]];
    plan.testCommand = [self lineOfCommand:command project:project environment:environment];
    return plan;
}

- (BOOL)asked:(UDTest *)test {
    return !_asked || [_asked containsObject:test];
}

- (BOOL)readLine:(NSString *)line inCatalog:(UDTestCatalog *)catalog failure:(UDTestFailure **)failure {
    if (!_output) {
        OJProject *project = self.cappuccinoProjects.firstObject;
        _output = project ? [[OJToolchain toolchainForProject:project] testOutput] : nil;
        if (!_output) return NO;
    }
    OJTestEvent *event = [_output eventOfLine:line];
    if (!event) return NO;
    switch (event.kind) {
        case OJTestEventSuiteStarted: {
            UDTestSuite *suite = [catalog suiteNamed:event.suite];
            if (![self runsSuite:suite]) return NO;
            for (UDTest *test in suite.tests) {
                if ([self asked:test] && test.status == UDTestStatusNotRun) test.status = UDTestStatusRunning;
            }
            return YES;
        }
        case OJTestEventTestFailed: {
            UDTestSuite *suite = [catalog addSuiteNamed:event.suite];
            UDTest *test = [catalog addTest:event.test toSuite:suite];
            NSString *message = event.message ?: @"";
            [test.failures addObject:message];
            test.status = UDTestStatusFailed;
            *failure = [UDTestFailure failureOfTest:test file:test.path line:test.line message:message];
            return YES;
        }
        case OJTestEventRunEnded:
            // the tool names only the tests that fail: the rest of what ran passed
            if (!_output.namesPassingTests) {
                for (UDTest *test in catalog.allTests) {
                    if ([self runsSuite:test.suite] && test.status == UDTestStatusRunning) test.status = UDTestStatusPassed;
                }
            }
            return YES;
    }
    return NO;
}

@end
