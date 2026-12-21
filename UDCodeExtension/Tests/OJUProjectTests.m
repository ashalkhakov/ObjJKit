//
//  OJUProjectTests.m
//  ObjectiveJTests
//
//  A Cappuccino project as UDCode has it: its build system's commands and
//  issues, and its tests in the catalog; a folder's applications in its
//  folders (a server's web applications), a scheme each.
//

#import <XCTest/XCTest.h>
#import <UDCodeKit/UDCodeKit.h>
#import "OJUBrowserDebugger.h"
#import "OJUBuildSystem.h"
#import <ObjJKit/ObjJKit.h>
#import "OJUExtension.h"
#import "OJUTestRunner.h"

@interface OJUProjectTests : XCTestCase
@property (nonatomic, copy) NSString *folder;
@property (nonatomic, strong) UDProject *project;
@end

@implementation OJUProjectTests

- (void)write:(NSString *)text to:(NSString *)name {
    NSString *path = [self.folder stringByAppendingPathComponent:name];
    [[NSFileManager defaultManager] createDirectoryAtPath:path.stringByDeletingLastPathComponent
                              withIntermediateDirectories:YES attributes:nil error:NULL];
    [text writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:NULL];
}

/// The project's own tools (its node_modules/.bin), which a toolchain finds first.
- (NSString *)tool:(NSString *)name {
#if defined(_WIN32)
    name = [name stringByAppendingString:@".exe"];
#endif
    NSString *inside = [@"node_modules/.bin" stringByAppendingPathComponent:name];
    [self write:@"#!/bin/sh\nexit 0\n" to:inside];
    NSString *path = [self.folder stringByAppendingPathComponent:inside];
    [[NSFileManager defaultManager] setAttributes:@{ NSFilePosixPermissions: @0755 } ofItemAtPath:path error:NULL];
    return path;
}

- (void)setUp {
    [super setUp];
    NSString *folder = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
    [[NSFileManager defaultManager] createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:NULL];
    self.folder = [[UDProject alloc] initWithFolderURL:[NSURL fileURLWithPath:folder]].folderURL.path;
    [self write:@"{ CPBundleName = Hello; }" to:@"Info.plist"];
    [self write:@"// tasks\n" to:@"Jakefile"];
    [self write:@"@implementation HelloTest : OJTestCase\n\n- (void)testPasses\n{\n}\n\n- (void)testFails\n{\n}\n\n@end\n"
             to:@"Test/HelloTest.j"];
    [self write:@"@implementation OtherTest : OJTestCase\n- (void)testOne\n{\n}\n@end\n" to:@"Test/OtherTest.j"];
    self.project = [[UDProject alloc] initWithFolderURL:[NSURL fileURLWithPath:self.folder]];
}

- (void)tearDown {
    [[NSFileManager defaultManager] removeItemAtPath:self.folder error:NULL];
    [super tearDown];
}

- (void)testItBuildsACappuccinoProjectAndNoOther {
    XCTAssertTrue([OJUBuildSystem buildsProject:self.project]);
    XCTAssertEqualObjects([OJUBuildSystem name], @"Cappuccino");
    [self write:@"{ CFBundleName = Hello; }" to:@"Info.plist"];
    XCTAssertFalse([OJUBuildSystem buildsProject:self.project]);
}

- (void)testItsCommandsAreTheToolchains {
    NSString *jake = [self tool:@"jake"], *ojtest = [self tool:@"ojtest"];
    [self tool:@"node"];
    OJUBuildSystem *build = [[OJUBuildSystem alloc] initWithProject:self.project];
    NSDictionary *expected = @{ @"build": jake, @"clean": [jake stringByAppendingString:@" clean"] };
    XCTAssertEqualObjects(build.inferredSettings, expected);
    // Run: a page of the project's, in a browser
    [self write:@"<html></html>" to:@"index.html"];
    NSMutableDictionary *withPage = [expected mutableCopy];
    withPage[@"debugger"] = @"objj";
    withPage[@"run"] = @{ @"program": @"index.html" };
    XCTAssertEqualObjects(build.inferredSettings, withPage);
    [self write:@"<html></html>" to:@"index-debug.html"];
    XCTAssertEqualObjects(build.inferredSettings[@"run"], @{ @"program": @"index-debug.html" }, @"the one that loads its sources as they are");
    NSString *all = [ojtest stringByAppendingString:@" Test/HelloTest.j Test/OtherTest.j"];
    XCTAssertEqualObjects(build.testCommand, all);
    XCTAssertTrue([build.testRunners.firstObject isKindOfClass:[OJUTestRunner class]]);
}

- (void)testItsDebuggerIsTheBrowsers {
    XCTAssertEqualObjects([[[OJUExtension alloc] init] debuggerClasses], @[ [OJUBrowserDebugger class] ]);
    XCTAssertEqualObjects([OJUBrowserDebugger name], @"objj");
    XCTAssertTrue([OJUBrowserDebugger isAdapterCommand:@[ @"/x/ObjectiveJ.bundle/objj-dap" ]]);
    XCTAssertTrue([OJUBrowserDebugger isAdapterCommand:@[ @"C:/x/ObjectiveJ.bundle/objj-dap.exe" ]]);
    XCTAssertFalse([OJUBrowserDebugger isAdapterCommand:@[ @"/usr/bin/lldb-dap" ]]);
    // a page is run as it is: no executable of that name is looked for
    [self write:@"<html></html>" to:@"index-debug.html"];
    NSString *page = [self.folder stringByAppendingPathComponent:@"index-debug.html"];
    XCTAssertEqualObjects([OJUBrowserDebugger programAtPath:page], page);
    XCTAssertNil([OJUBrowserDebugger programAtPath:[self.folder stringByAppendingPathComponent:@"index.html"]]);
    XCTAssertNil([OJUBrowserDebugger programAtPath:self.folder]);
    NSDictionary *launch = [OJUBrowserDebugger launchArgumentsForProgram:page arguments:@[] directory:self.folder environment:@{}];
    XCTAssertEqualObjects(launch, (@{ @"program": page, @"cwd": self.folder }));
}

- (void)testABuildsLinesAreIssues {
    [self tool:@"jake"];
    [self tool:@"node"];
    OJUBuildSystem *build = [[OJUBuildSystem alloc] initWithProject:self.project];
    UDDiagnosticItem *item = nil;
    NSString *path = nil;
    XCTAssertFalse([build readLine:@"    var x = ;" inFolder:self.folder diagnostic:&item path:&path]);
    XCTAssertFalse([build readLine:@"            ^" inFolder:self.folder diagnostic:&item path:&path]);
    NSString *file = [self.folder stringByAppendingPathComponent:@"AppController.j"];
    NSString *line = [NSString stringWithFormat:@"ERROR line 18 in file:%@:18: Unexpected token (18:12)", file];
    XCTAssertTrue([build readLine:line inFolder:self.folder diagnostic:&item path:&path]);
    XCTAssertEqualObjects(path, file);
    XCTAssertEqual(item.line, 18);
    XCTAssertEqual(item.column, 12);
    XCTAssertEqual(item.severity, UDDiagnosticSeverityError);
    XCTAssertEqualObjects(item.message, @"Unexpected token (18:12)");
    line = [NSString stringWithFormat:@"WARNING line 3 in file:%@:3: Variable 'q' is never read", file];
    XCTAssertTrue([build readLine:line inFolder:self.folder diagnostic:&item path:&path]);
    XCTAssertEqual(item.severity, UDDiagnosticSeverityWarning);
    XCTAssertFalse([build readLine:@"a.c:3:1: error: a compiler's" inFolder:self.folder diagnostic:&item path:&path]);
}

- (void)testItsTestsAreInTheCatalogAndARunMarksThem {
    NSString *ojtest = [self tool:@"ojtest"];
    [self tool:@"jake"];
    [self tool:@"node"];
    OJUTestRunner *runner = [[OJUTestRunner alloc] initWithProject:self.project];
    UDTestCatalog *catalog = [[UDTestCatalog alloc] init];
    catalog.runners = @[ runner ];
    [runner addTestsToCatalog:catalog];
    XCTAssertEqualObjects([catalog.suites valueForKey:@"name"], (@[ @"HelloTest", @"OtherTest" ]));
    UDTestSuite *hello = [catalog suiteNamed:@"HelloTest"];
    XCTAssertEqualObjects([hello.tests valueForKey:@"name"], (@[ @"testPasses", @"testFails" ]));
    XCTAssertEqualObjects(hello.path, [self.folder stringByAppendingPathComponent:@"Test/HelloTest.j"]);
    XCTAssertEqual(hello.line, 1);
    UDTest *passes = hello.tests[0], *fails = hello.tests[1], *one = [catalog suiteNamed:@"OtherTest"].tests[0];
    XCTAssertEqual(fails.line, 7);
    XCTAssertTrue([runner runsSuite:hello]);

    // one test is named; a suite asked for whole is its file
    XCTAssertEqualObjects([runner commandRunningTests:@[ fails ]], [ojtest stringByAppendingString:@" Test/HelloTest.j:testFails"]);
    NSArray *asked = @[ passes, fails, one ];
    XCTAssertEqualObjects([runner commandRunningTests:asked], [ojtest stringByAppendingString:@" Test/HelloTest.j Test/OtherTest.j"]);

    // debugged: Node waits for objj-dap, which attaches to its inspector
    NSString *reason = nil;
    UDTestDebugPlan *plan = [runner debugPlanForTests:@[ fails ] reason:&reason];
    XCTAssertNil(plan.buildCommand);
    UDLaunchConfiguration *attach = plan.configuration;
    XCTAssertEqualObjects(attach.request, @"attach");
    XCTAssertEqualObjects(attach.debugger, @"objj");
    XCTAssertEqualObjects(attach.directory, self.folder);
    XCTAssertGreaterThan(attach.port, 0);
    XCTAssertEqualObjects(plan.testCommand, ([NSString stringWithFormat:@"NODE_OPTIONS=--inspect-brk=127.0.0.1:%ld %@ Test/HelloTest.j:testFails",
                                                                        (long)attach.port, ojtest]));
    XCTAssertEqualObjects([runner commandRunningTests:nil], [ojtest stringByAppendingString:@" Test/HelloTest.j Test/OtherTest.j"]);

    UDTestFailure *failure = nil;
    XCTAssertTrue([runner readLine:@"HelloTest.." inCatalog:catalog failure:&failure]);
    XCTAssertEqual(passes.status, UDTestStatusRunning);
    XCTAssertEqual(one.status, UDTestStatusNotRun);
    XCTAssertTrue([runner readLine:@"addFailure test=[HelloTest testFails]: sum expected:<3> but was:<2>" inCatalog:catalog failure:&failure]);
    XCTAssertEqual(failure.test, fails);
    XCTAssertEqualObjects(failure.file, hello.path);
    XCTAssertEqual(failure.line, 7);
    XCTAssertEqualObjects(failure.message, @"sum expected:<3> but was:<2>");
    XCTAssertEqual(fails.status, UDTestStatusFailed);
    failure = nil;
    XCTAssertFalse([runner readLine:@"Trace not implemented" inCatalog:catalog failure:&failure]);
    XCTAssertFalse([runner readLine:@"Unrelated" inCatalog:catalog failure:&failure], @"no suite of its");
    XCTAssertTrue([runner readLine:@"Test suite failed with 0 errors and 1 failures and 1 successes" inCatalog:catalog failure:&failure]);
    XCTAssertNil(failure);
    XCTAssertEqual(passes.status, UDTestStatusPassed);
    XCTAssertEqual(fails.status, UDTestStatusFailed);
    XCTAssertEqual(one.status, UDTestStatusNotRun, @"its suite did not run");
}

- (void)testTheTestsOfTheProjectsInAFoldersFoldersRunInTheirFolders {
    NSString *server = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
    NSString *saved = self.folder;
    [[NSFileManager defaultManager] createDirectoryAtPath:server withIntermediateDirectories:YES attributes:nil error:NULL];
#ifdef _WIN32
    self.folder = server;
#else
    char real[PATH_MAX];
    self.folder = realpath(server.fileSystemRepresentation, real) ? @(real) : server;
#endif
    [self write:@"server: tool.make\n" to:@"GNUmakefile"];
    [self write:@"{ CPBundleName = Desk; }" to:@"Web/Desk/Info.plist"];
    [self write:@"" to:@"Web/Desk/main.j"];
    [self write:@"{ CPBundleName = Kit; CPBundlePackageType = FMWK; }" to:@"Web/Kit/Info.plist"];
    [self write:@"" to:@"Web/Kit/Jakefile"];
    [self write:@"@implementation KitTest : OJTestCase\n- (void)testOne\n{\n}\n- (void)testTwo\n{\n}\n@end\n" to:@"Web/Kit/Test/KitTest.j"];
    NSString *ojtest = nil;
    for (NSString *name in @[ @"ojtest", @"jake", @"node" ]) {
        NSString *inside = [@"Web/Kit/node_modules/.bin" stringByAppendingPathComponent:name];
        [self write:@"#!/bin/sh\nexit 0\n" to:inside];
        NSString *path = [self.folder stringByAppendingPathComponent:inside];
        [[NSFileManager defaultManager] setAttributes:@{ NSFilePosixPermissions: @0755 } ofItemAtPath:path error:NULL];
        if (!ojtest) ojtest = path;
    }
    UDProject *project = [[UDProject alloc] initWithFolderURL:[NSURL fileURLWithPath:self.folder]];
    OJUTestRunner *runner = [[OJUTestRunner alloc] initWithProject:project];
    UDTestCatalog *catalog = [[UDTestCatalog alloc] init];
    catalog.runners = @[ runner ];
    [runner addTestsToCatalog:catalog];
    XCTAssertEqualObjects([catalog.suites valueForKey:@"name"], @[ @"KitTest" ], @"the framework's, in the server's folder");
    UDTestSuite *kit = [catalog suiteNamed:@"KitTest"];
    XCTAssertEqualObjects(kit.path, [self.folder stringByAppendingPathComponent:@"Web/Kit/Test/KitTest.j"]);
    XCTAssertEqual(kit.tests[1].line, 5);
    XCTAssertEqualObjects([runner commandRunningTests:nil], ([NSString stringWithFormat:@"cd Web/Kit && %@ Test/KitTest.j", ojtest]));
    XCTAssertEqualObjects([runner commandRunningTests:@[ kit.tests[1] ]], ([NSString stringWithFormat:@"cd Web/Kit && %@ Test/KitTest.j:testTwo", ojtest]));
    NSString *reason = nil;
    UDTestDebugPlan *plan = [runner debugPlanForTests:@[ kit.tests[1] ] reason:&reason];
    XCTAssertEqualObjects(plan.configuration.directory, [self.folder stringByAppendingPathComponent:@"Web/Kit"], @"%@", reason);
    XCTAssertEqualObjects(plan.testCommand, ([NSString stringWithFormat:@"cd Web/Kit && NODE_OPTIONS=--inspect-brk=127.0.0.1:%ld %@ Test/KitTest.j:testTwo",
                                                                        (long)plan.configuration.port, ojtest]));
    UDTestFailure *failure = nil;
    XCTAssertTrue([runner readLine:@"addFailure test=[KitTest testTwo]: no" inCatalog:catalog failure:&failure]);
    XCTAssertEqual(failure.test, kit.tests[1]);

    // a .j file of a project's, a new test case's or what it tests: found again; changed, its project's results outdated
    NSString *source = [self.folder stringByAppendingPathComponent:@"Web/Kit/Kit.j"];
    XCTAssertTrue([runner findsTestsInFile:source]);
    XCTAssertTrue([runner findsTestsInFile:[self.folder stringByAppendingPathComponent:@"Web/Shop/Info.plist"]], @"a new project's");
    XCTAssertFalse([runner findsTestsInFile:[self.folder stringByAppendingPathComponent:@"Web/Kit/README.md"]]);
    XCTAssertEqualObjects([runner testsOf:kit.tests outdatedByChangesAtPaths:[NSSet setWithObject:source]], kit.tests);
    XCTAssertEqualObjects([runner testsOf:kit.tests outdatedByChangesAtPaths:[NSSet setWithObject:[self.folder stringByAppendingPathComponent:@"Web/Desk/main.j"]]], @[],
                          @"another project's");

    // a folder with no Cappuccino project in it: nothing found, and a run's lines are no OJUnit's
    [[NSFileManager defaultManager] removeItemAtPath:[self.folder stringByAppendingPathComponent:@"Web"] error:NULL];
    OJUTestRunner *none = [[OJUTestRunner alloc] initWithProject:project];
    XCTAssertNil([none commandRunningTests:nil]);
    XCTAssertNil([none debugPlanForTests:@[ kit.tests[0] ] reason:&reason]);
    XCTAssertFalse([none readLine:@"Test Case '-[OFLocalizationTests testA]' passed (0.016 seconds)." inCatalog:catalog failure:&failure]);
    [[NSFileManager defaultManager] removeItemAtPath:server error:NULL];
    self.folder = saved;
}

- (void)testTheApplicationsInAFoldersFoldersAreItsSchemes {
    NSString *server = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
    NSString *saved = self.folder;
    self.folder = server;
    [self write:@"server: tool.make\n" to:@"GNUmakefile"];
    [self write:@"{ CPBundleName = Desk; }" to:@"Web/Desk/Info.plist"];
    [self write:@"" to:@"Web/Desk/main.j"];
    [self write:@"<html></html>" to:@"Web/Desk/index.html"];
    [self write:@"{ \"cappuccino\": { \"url\": \"http://127.0.0.1:8080/desk/\", \"build\": \"make -C ../.. web\" } }"
             to:@"Web/Desk/.udcode/settings.json"];
    [self write:@"{ CPBundleName = Shop; }" to:@"Web/Shop/Info.plist"];
    [self write:@"" to:@"Web/Shop/main.j"];
    [self write:@"<html></html>" to:@"Web/Shop/index.html"];
    [self write:@"{ CPBundleName = Kit; CPBundlePackageType = FMWK; }" to:@"Web/Kit/Info.plist"];
    [self write:@"" to:@"Web/Kit/Jakefile"];
    UDProject *project = [[UDProject alloc] initWithFolderURL:[NSURL fileURLWithPath:server]];
    XCTAssertTrue([OJUBuildSystem buildsProject:project]);
    OJUBuildSystem *build = [[OJUBuildSystem alloc] initWithProject:project];
    XCTAssertNil(build.cappuccinoProject, @"the folder is none itself");
    NSArray<UDScheme *> *schemes = build.schemes;
    XCTAssertEqualObjects([schemes valueForKey:@"name"], (@[ @"Desk", @"Shop" ]), @"its applications, not a framework");
    UDScheme *desk = schemes[0];
    XCTAssertEqualObjects(desk.identifier, @"Cappuccino: Desk");
    XCTAssertEqualObjects(desk.settings[@"build"], @"cd Web/Desk && make -C ../.. web", @"its settings' build, in its folder");
    XCTAssertEqualObjects(desk.settings[@"run"], (@{ @"program": @"Web/Desk/index.html", @"directory": @"Web/Desk" }));
    XCTAssertEqualObjects(desk.settings[@"debugger"], @"objj");
    XCTAssertEqualObjects(desk.program, @"Web/Desk/index.html");
    XCTAssertTrue([desk isKindOfClass:[OJUScheme class]]);
    XCTAssertEqualObjects(((OJUScheme *)desk).cappuccinoProject.name, @"Desk");
    [[NSFileManager defaultManager] removeItemAtPath:server error:NULL];
    self.folder = saved;
}


/// Edit Scheme… on an application's scheme: its URL, no arguments, what
/// serves it as its one pre-action; saved in its own settings, the rest kept.
- (void)testAnApplicationsSchemeEditsItsURLAndWhatServesIt {
    NSString *server = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
    NSString *saved = self.folder;
    self.folder = server;
    [self write:@"{ CPBundleName = Desk; }" to:@"Web/Desk/Info.plist"];
    [self write:@"" to:@"Web/Desk/main.j"];
    [self write:@"<html></html>" to:@"Web/Desk/index.html"];
    [self write:@"{ \"cappuccino\": { \"url\": \"http://localhost:8080/desk/\", \"build\": \"make -C ../.. web\", "
                @"\"serve\": [ \"node\", \"../serve.js\", \"8080\", \"http://127.0.0.1:8081\" ] }, \"editor\": { \"tabSize\": 4 } }"
             to:@"Web/Desk/.udcode/settings.json"];
    UDProject *project = [[UDProject alloc] initWithFolderURL:[NSURL fileURLWithPath:server]];
    OJUScheme *desk = (OJUScheme *)[[OJUBuildSystem alloc] initWithProject:project].schemes.firstObject;
    id options = desk.runOptions;
    // UDCode's settings editing reads their text with its JSON grammar
    BOOL editsSettings = [[[UDLanguageModeRegistry sharedRegistry] modeForIdentifier:@"json"].identifier isEqualToString:@"json"];
    if (!NSClassFromString(@"UDSchemeRunOptions") || !editsSettings) {
        if (!NSClassFromString(@"UDSchemeRunOptions")) XCTAssertNil(options, @"an UDCode without run options");
        [[NSFileManager defaultManager] removeItemAtPath:server error:NULL];
        self.folder = saved;
        return;
    }
    XCTAssertEqualObjects([options valueForKey:@"executableTitle"], @"URL");
    XCTAssertEqualObjects([options valueForKey:@"executable"], @"http://localhost:8080/desk/");
    XCTAssertEqualObjects([options valueForKey:@"takesArguments"], @NO);
    XCTAssertEqualObjects([options valueForKey:@"preActionLimit"], @1);
    XCTAssertEqualObjects([[options valueForKey:@"preActions"] valueForKey:@"title"], (@[ @"Serve" ]));
    XCTAssertEqualObjects([[options valueForKey:@"preActions"] valueForKey:@"script"], (@[ @"node ../serve.js 8080 http://127.0.0.1:8081" ]));
    [options setValue:@"http://localhost:8090/desk/" forKey:@"executable"];
    [[[options valueForKey:@"preActions"] firstObject] setValue:@"node ../serve.js 8090 'http://127.0.0.1:8082'" forKey:@"script"];
    NSError *error = nil;
    XCTAssertTrue([desk saveRunOptions:options error:&error], @"%@", error);
    OJProject *app = [OJProject projectAtURL:[NSURL fileURLWithPath:[server stringByAppendingPathComponent:@"Web/Desk"]]];
    XCTAssertEqualObjects(app.servedURL, @"http://localhost:8090/desk/");
    XCTAssertEqualObjects(app.serveCommand, (@[ @"node", @"../serve.js", @"8090", @"http://127.0.0.1:8082" ]));
    NSString *text = [NSString stringWithContentsOfFile:[server stringByAppendingPathComponent:@"Web/Desk/.udcode/settings.json"]
                                               encoding:NSUTF8StringEncoding error:NULL];
    XCTAssertTrue([text hasPrefix:@"{ \"cappuccino\": { \"url\": \"http://localhost:8090/desk/\", \"build\": \"make -C ../.. web\", "],
                  @"the rest of the text as it was:\n%@", text);
    XCTAssertTrue([text hasSuffix:@"\"editor\": { \"tabSize\": 4 } }"], @"%@", text);
    [[[options valueForKey:@"preActions"] firstObject] setValue:@"" forKey:@"script"];
    [options setValue:@"" forKey:@"executable"];
    XCTAssertTrue([desk saveRunOptions:options error:&error], @"%@", error);
    app = [OJProject projectAtURL:app.folderURL];
    XCTAssertNil(app.servedURL, @"none: served from its folder");
    XCTAssertNil(app.serveCommand);
    XCTAssertEqualObjects(app.buildCommandLine, @"make -C ../.. web", @"the rest of its settings kept");
    [[NSFileManager defaultManager] removeItemAtPath:server error:NULL];
    self.folder = saved;
}

@end
