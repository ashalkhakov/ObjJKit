//
//  OJUTestRunner.m
//  Objective-J, the UDCode extension
//

#import "OJUTestRunner.h"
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

- (NSString *)commandRunningTests:(NSArray<UDTest *> *)tests {
    OJProject *project = self.cappuccinoProject;
    OJToolchain *toolchain = project ? [OJToolchain toolchainForProject:project] : nil;
    _asked = [tests copy];
    _output = nil;
    NSArray<NSString *> *command = nil;
    if (!tests) {
        command = [toolchain testCommandForProject:project files:nil tests:nil];
    } else {
        // a suite asked for whole is its file; of another, the tests named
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
        if (files.count || named.count) command = [toolchain testCommandForProject:project files:files tests:named];
    }
    return command ? OJShellCommandLine(command) : nil;
}

- (UDTestDebugPlan *)debugPlanForTests:(NSArray<UDTest *> *)tests reason:(NSString **)reason {
    if (reason) *reason = @"OJUnit tests run in Node, outside the browser's debugger.";
    return nil;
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
