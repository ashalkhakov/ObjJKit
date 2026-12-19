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

- (OJProject *)cappuccinoProject {
    NSURL *folder = self.project.folderURL;
    return folder ? [OJProject projectAtURL:folder] : nil;
}

- (void)addTestsToCatalog:(UDTestCatalog *)catalog {
    OJProject *project = self.cappuccinoProject;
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

- (BOOL)runsSuite:(UDTestSuite *)suite {
    return [suite.kind isEqualToString:OJUTestKind] && suite.path;
}

/// What runs @a tests (nil: all): a suite asked for whole is its file; of
/// another, the tests named. nil: none of them is its.
- (NSArray<NSString *> *)commandOfTests:(NSArray<UDTest *> *)tests project:(OJProject *)project toolchain:(OJToolchain *)toolchain {
    _asked = [tests copy];
    _output = nil;
    if (!tests) return [toolchain testCommandForProject:project files:nil tests:nil];
    NSMutableArray<NSString *> *files = [NSMutableArray array];
    NSMutableDictionary<NSString *, NSMutableArray<NSString *> *> *named = [NSMutableDictionary dictionary];
    NSMutableArray<UDTestSuite *> *suites = [NSMutableArray array];
    for (UDTest *test in tests) {
        if ([self runsSuite:test.suite] && ![suites containsObject:test.suite]) [suites addObject:test.suite];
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

- (NSString *)commandRunningTests:(NSArray<UDTest *> *)tests {
    OJProject *project = self.cappuccinoProject;
    OJToolchain *toolchain = project ? [OJToolchain toolchainForProject:project] : nil;
    NSArray<NSString *> *command = [self commandOfTests:tests project:project toolchain:toolchain];
    return command ? OJShellCommandLine(command) : nil;
}

/// The tests run under Node waiting for the debugger, which attaches to
/// Node's inspector on a port of this machine (VS Code's node attach).
- (UDTestDebugPlan *)debugPlanForTests:(NSArray<UDTest *> *)tests reason:(NSString **)reason {
    OJProject *project = self.cappuccinoProject;
    OJToolchain *toolchain = project ? [OJToolchain toolchainForProject:project] : nil;
    uint16_t port = OJFreeLocalPort();
    NSDictionary<NSString *, NSString *> *environment = [toolchain testEnvironmentDebuggedAtPort:port];
    NSArray<NSString *> *command = environment ? [self commandOfTests:tests project:project toolchain:toolchain] : nil;
    if (!command) {
        if (reason) *reason = !toolchain ? @"No Cappuccino toolchain that runs this project's tests is installed."
                            : !environment ? [NSString stringWithFormat:@"%@ runs no tests a debugger can attach to.", [[toolchain class] displayName]]
                            : @"None of these tests is an OJUnit test of the project.";
        return nil;
    }
    NSMutableArray<NSString *> *settings = [NSMutableArray array];
    for (NSString *name in [environment.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        [settings addObject:[NSString stringWithFormat:@"%@=%@", name, OJShellCommandLine(@[ environment[name] ])]];
    }
    UDTestDebugPlan *plan = [UDTestDebugPlan planBuilding:nil
                                                debugging:[UDLaunchConfiguration configurationAttachingToPort:port
                                                                                                     debugger:OJUBrowserDebuggerName
                                                                                                    directory:project.folderURL.path]];
    plan.testCommand = [NSString stringWithFormat:@"%@ %@", [settings componentsJoinedByString:@" "], OJShellCommandLine(command)];
    return plan;
}

- (BOOL)asked:(UDTest *)test {
    return !_asked || [_asked containsObject:test];
}

- (BOOL)readLine:(NSString *)line inCatalog:(UDTestCatalog *)catalog failure:(UDTestFailure **)failure {
    if (!_output) {
        OJProject *project = self.cappuccinoProject;
        _output = [[OJToolchain toolchainForProject:project] testOutput];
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
