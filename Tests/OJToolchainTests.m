//
//  OJToolchainTests.m
//  ObjJKitTests
//

#import <XCTest/XCTest.h>
#import <ObjJKit/ObjJKit.h>
#import "OJTestSupport.h"

@interface OJToolchainTests : XCTestCase
@property (nonatomic, copy) NSString *folder;
@property (nonatomic, copy) NSString *tools;
@property (nonatomic, strong) OJProject *project;
@end

@implementation OJToolchainTests

- (void)setUp {
    [super setUp];
    self.folder = OJCopyOfFixtureProject(@"Hello");
    self.tools = [self.folder.stringByDeletingLastPathComponent stringByAppendingPathComponent:@"bin"];
    self.project = [OJProject projectAtURL:[NSURL fileURLWithPath:self.folder]];
}

- (void)tearDown {
    [[NSFileManager defaultManager] removeItemAtPath:self.folder.stringByDeletingLastPathComponent error:NULL];
    [super tearDown];
}

- (NSString *)tool:(NSString *)name {
#if defined(_WIN32)
    name = [name stringByAppendingString:@".exe"];
#endif
    return [self.tools stringByAppendingPathComponent:name];
}

- (void)installTools {
    for (NSString *name in @[ @"jake", @"node", @"ojtest" ]) OJWriteTool([self tool:name]);
}

- (void)testNoToolsNoToolchain {
    XCTAssertNil([OJToolchain toolchainForProject:self.project toolFolders:@[ self.tools ]]);
    XCTAssertFalse([[OJNodeToolchain alloc] initWithToolFolders:@[ self.tools ]].installed);
}

- (void)testTheNodeToolchainBuildsAProjectWithAJakefile {
    [self installTools];
    OJToolchain *toolchain = [OJToolchain toolchainForProject:self.project toolFolders:@[ self.tools ]];
    XCTAssertTrue([toolchain isKindOfClass:[OJNodeToolchain class]]);
    XCTAssertTrue(toolchain.installed);
    XCTAssertEqualObjects([[toolchain class] name], @"node");
    XCTAssertEqualObjects([toolchain buildCommandForProject:self.project], @[ [self tool:@"jake"] ]);
    XCTAssertEqualObjects([toolchain cleanCommandForProject:self.project], (@[ [self tool:@"jake"], @"clean" ]));

    [[NSFileManager defaultManager] removeItemAtPath:[self.folder stringByAppendingPathComponent:@"Jakefile"] error:NULL];
    OJProject *jakeless = [OJProject projectAtURL:[NSURL fileURLWithPath:self.folder]];
    XCTAssertNotNil(jakeless);
    OJToolchain *serving = [OJToolchain toolchainForProject:jakeless toolFolders:@[ self.tools ]];
    XCTAssertTrue([serving isKindOfClass:[OJNodeToolchain class]], @"nothing to build: its page compiles it, and it is served");
    XCTAssertNil([serving buildCommandForProject:jakeless]);
    XCTAssertNotNil([serving serveCommandForProject:jakeless port:8000]);
}

- (void)testAProjectsOwnToolsComeFirst {
    [self installTools];
    NSString *own = [self.folder stringByAppendingPathComponent:@"node_modules/.bin/jake"];
#if defined(_WIN32)
    own = [own stringByAppendingString:@".exe"];
#endif
    OJWriteTool(own);
    OJToolchain *toolchain = [OJToolchain toolchainForProject:self.project toolFolders:@[ self.tools ]];
    XCTAssertEqualObjects([toolchain buildCommandForProject:self.project], @[ own ]);
    XCTAssertEqualObjects([toolchain pathOfTool:@"jake" forProject:nil], [self tool:@"jake"]);
}

- (void)testTheSettingsToolchainIsTheProjects {
    [self installTools];
    OJWrite(@"{ \"cappuccino\": { \"toolchain\": \"node\" } }", [self.folder stringByAppendingPathComponent:@".udcode/settings.json"]);
    XCTAssertTrue([[OJToolchain toolchainForProject:self.project toolFolders:@[]] isKindOfClass:[OJNodeToolchain class]],
                  @"named, it is the project's though its tools are not there");
    OJWrite(@"{ \"cappuccino\": { \"toolchain\": \"none\" } }", [self.folder stringByAppendingPathComponent:@".udcode/settings.json"]);
    XCTAssertNil([OJToolchain toolchainForProject:self.project toolFolders:@[ self.tools ]]);
}

- (void)testItsTestCommandNamesFilesAndTests {
    [self installTools];
    OJToolchain *toolchain = [OJToolchain toolchainForProject:self.project toolFolders:@[ self.tools ]];
    NSString *ojtest = [self tool:@"ojtest"];
    NSString *hello = [self.folder stringByAppendingPathComponent:@"Test/HelloTest.j"];
    XCTAssertEqualObjects([toolchain testCommandForProject:self.project files:nil tests:nil], (@[ ojtest, @"Test/HelloTest.j" ]));
    XCTAssertEqualObjects([toolchain testCommandForProject:self.project files:@[ hello ] tests:nil], (@[ ojtest, @"Test/HelloTest.j" ]));
    NSArray *some = [toolchain testCommandForProject:self.project files:@[] tests:@{ hello: @[ @"testPasses", @"testFails" ] }];
    XCTAssertEqualObjects(some, (@[ ojtest, @"Test/HelloTest.j:testPasses", @"Test/HelloTest.j:testFails" ]));
    XCTAssertNil([toolchain testCommandForProject:self.project files:@[] tests:@{}]);
    XCTAssertEqualObjects([toolchain testEnvironmentDebuggedAtPort:9339], @{ @"NODE_OPTIONS": @"--inspect-brk=127.0.0.1:9339" },
                          @"Node waits for the debugger on the port");
}

- (void)testItServesTheProjectsFolderWithNode {
    [self installTools];
    OJToolchain *toolchain = [OJToolchain toolchainForProject:self.project toolFolders:@[ self.tools ]];
    NSArray<NSString *> *command = [toolchain serveCommandForProject:self.project port:8123];
    XCTAssertEqual(command.count, 5u);
    XCTAssertEqualObjects(command[0], [self tool:@"node"]);
    XCTAssertEqualObjects(command[1], @"-e");
    XCTAssertEqualObjects(command[3], self.folder);
    XCTAssertEqualObjects(command[4], @"8123");
}

- (void)testACommandLineIsItsWordsQuotedWhereAShellNeedsIt {
    XCTAssertEqualObjects(OJShellCommandLine((@[ @"/usr/bin/jake", @"clean" ])), @"/usr/bin/jake clean");
    XCTAssertEqualObjects(OJShellCommandLine((@[ @"/my tools/jake", @"it's", @"" ])), @"'/my tools/jake' 'it'\\''s' ''");
}

- (void)testTheTestLibraryIsOjtestsOwn {
    OJToolchain *toolchain = [[OJNodeToolchain alloc] initWithToolFolders:@[ self.tools ]];
    XCTAssertEqualObjects([toolchain testLibraryFoldersForProject:self.project], @[], @"no ojtest");
    [self installTools];
    XCTAssertEqualObjects([toolchain testLibraryFoldersForProject:self.project], @[], @"no package beside the tool");
    NSString *library = [self.tools.stringByDeletingLastPathComponent
        stringByAppendingPathComponent:@"lib/node_modules/@objj/cappuccino/node_modules/@objj/ojtest/Frameworks/OJUnit"];
    [[NSFileManager defaultManager] createDirectoryAtPath:library withIntermediateDirectories:YES attributes:nil error:NULL];
    XCTAssertEqualObjects([toolchain testLibraryFoldersForProject:self.project], @[ library.stringByResolvingSymlinksInPath ]);
    XCTAssertEqualObjects([[[OJNodeToolchain alloc] initWithToolFolders:@[]] testLibraryFoldersForProject:self.project], @[]);
}

@end
