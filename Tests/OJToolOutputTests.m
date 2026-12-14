//
//  OJToolOutputTests.m
//  ObjJKitTests
//
//  The Node toolchain's tools' output, as jake and ojtest print it.
//

#import <XCTest/XCTest.h>
#import <ObjJKit/ObjJKit.h>

@interface OJToolOutputTests : XCTestCase
@property (nonatomic, strong) OJToolchain *toolchain;
@end

@implementation OJToolOutputTests

- (void)setUp {
    [super setUp];
    self.toolchain = [[OJNodeToolchain alloc] initWithToolFolders:@[]];
}

- (NSArray<OJIssue *> *)issuesOf:(NSArray<NSString *> *)lines {
    OJBuildOutput *output = [self.toolchain buildOutput];
    NSMutableArray<OJIssue *> *issues = [NSMutableArray array];
    for (NSString *line in lines) {
        OJIssue *issue = [output issueOfLine:line];
        if (issue) [issues addObject:issue];
    }
    return issues;
}

- (void)testJakesErrorsAndWarningsAreIssues {
    NSArray<OJIssue *> *issues = [self issuesOf:@[
        @"(in /p/Hello)",
        @"Compiling [Browser] AppController.j",
        @"    var aNotification = 1;",
        @"        ^",
        @"WARNING line 19 in file:/p/Hello/AppController.j:19: Variable 'aNotification' is never read",
        @"",
        @"    var x = ;",
        @"            ^",
        @"ERROR line 18 in file:/p/Hello/AppController.j:18: Unexpected token (18:12)",
        @"....",
        @"Build took 489 millseconds",
    ]];
    XCTAssertEqual(issues.count, 2u);
    XCTAssertEqualObjects(issues[0].path, @"/p/Hello/AppController.j");
    XCTAssertEqual(issues[0].line, 19u);
    XCTAssertEqual(issues[0].column, 8u);
    XCTAssertEqual(issues[0].severity, OJIssueSeverityWarning);
    XCTAssertEqualObjects(issues[0].message, @"Variable 'aNotification' is never read");
    XCTAssertEqual(issues[1].line, 18u);
    XCTAssertEqual(issues[1].column, 12u);
    XCTAssertEqual(issues[1].severity, OJIssueSeverityError);
    XCTAssertEqualObjects(issues[1].message, @"Unexpected token (18:12)");
}

- (void)testAnErrorWithNoLineIsItsFiles {
    NSArray<OJIssue *> *issues = [self issuesOf:@[
        @"    var x = ;",
        @"            ^",
        @"ERROR line undefined in file:/p/Hello/AppController.j: Cannot read properties of undefined (reading 'type')",
        @"ERROR line 3 in file:/p/Hello/Test/HelloTest.j:3: Can't find superclass OJTestCase",
    ]];
    XCTAssertEqual(issues.count, 2u);
    XCTAssertEqualObjects(issues[0].path, @"/p/Hello/AppController.j");
    XCTAssertEqual(issues[0].line, 0u);
    XCTAssertEqual(issues[0].column, (NSUInteger)NSNotFound);
    XCTAssertEqualObjects(issues[0].message, @"Cannot read properties of undefined (reading 'type')");
    XCTAssertEqual(issues[1].column, (NSUInteger)NSNotFound, @"a caret is the next issue's alone");
    XCTAssertEqualObjects(issues[1].message, @"Can't find superclass OJTestCase");
}

- (void)testOtherLinesAreNoIssues {
    NSArray<NSString *> *lines = @[ @"ERROR line", @"TypeError: Cannot read properties of null (reading 'apply')",
                                    @"    at Executable.execute (/x/objective-j.js:3858:37)", @"^" ];
    XCTAssertEqual([self issuesOf:lines].count, 0u);
}

- (void)testOjtestsLinesAreEvents {
    OJTestOutput *output = [self.toolchain testOutput];
    XCTAssertFalse(output.namesPassingTests);
    OJTestEvent *started = [output eventOfLine:@"HelloTest.."];
    XCTAssertEqual(started.kind, OJTestEventSuiteStarted);
    XCTAssertEqualObjects(started.suite, @"HelloTest");
    OJTestEvent *failed = [output eventOfLine:@"addFailure test=[HelloTest testFails]: sum expected:<3> but was:<2>"];
    XCTAssertEqual(failed.kind, OJTestEventTestFailed);
    XCTAssertEqualObjects(failed.suite, @"HelloTest");
    XCTAssertEqualObjects(failed.test, @"testFails");
    XCTAssertEqualObjects(failed.message, @"sum expected:<3> but was:<2>");
    XCTAssertFalse(failed.error);
    OJTestEvent *threw = [output eventOfLine:@"addError test=[HelloTest testThrows]: went wrong"];
    XCTAssertTrue(threw.error);
    XCTAssertEqualObjects(threw.test, @"testThrows");
    XCTAssertEqual([output eventOfLine:@"Test suite failed with 1 errors and 1 failures and 1 successes"].kind, OJTestEventRunEnded);
    XCTAssertEqual([output eventOfLine:@"All tests passed in the test suite."].kind, OJTestEventRunEnded);
    NSArray<NSString *> *others = @[ @"", @".", @"Trace not implemented", @"Total tests : 3", @"9lives." ];
    for (NSString *line in others) {
        XCTAssertNil([output eventOfLine:line], @"%@", line);
    }
}

@end
