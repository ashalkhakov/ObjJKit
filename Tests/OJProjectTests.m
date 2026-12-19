//
//  OJProjectTests.m
//  ObjJKitTests
//

#import <XCTest/XCTest.h>
#import <ObjJKit/ObjJKit.h>
#import "OJTestSupport.h"

@interface OJProjectTests : XCTestCase
@property (nonatomic, copy) NSString *folder;
@property (nonatomic, strong) OJProject *project;
@end

@implementation OJProjectTests

- (void)setUp {
    [super setUp];
    self.folder = OJCopyOfFixtureProject(@"Hello");
    self.project = [OJProject projectAtURL:[NSURL fileURLWithPath:self.folder]];
}

- (void)tearDown {
    [[NSFileManager defaultManager] removeItemAtPath:self.folder.stringByDeletingLastPathComponent error:NULL];
    [super tearDown];
}

- (NSString *)path:(NSString *)name {
    return [self.folder stringByAppendingPathComponent:name];
}

- (void)testAnApplicationSaysWhatItIs {
    XCTAssertNotNil(self.project);
    XCTAssertEqual(self.project.kind, OJProjectKindApplication);
    XCTAssertEqualObjects(self.project.name, @"Hello");
    XCTAssertEqualObjects(self.project.principalClass, @"CPApplication");
    XCTAssertEqualObjects(self.project.jakefilePath, [self path:@"Jakefile"]);
    XCTAssertEqualObjects(self.project.mainFilePath, [self path:@"main.j"]);
    XCTAssertEqualObjects(self.project.page, @"index.html");
    XCTAssertEqualObjects(self.project.debugPage, @"index-debug.html");
    XCTAssertNil(self.project.toolchainName);
}

- (void)testAFolderThatIsNoneIsNoProject {
    XCTAssertNil([OJProject projectAtURL:[NSURL fileURLWithPath:self.folder.stringByDeletingLastPathComponent]]);
    // an Info.plist of something else's, a Jakefile beside it
    OJWrite(@"{ CFBundleName = Other; }", [self path:@"Info.plist"]);
    XCTAssertNil([OJProject projectAtURL:[NSURL fileURLWithPath:self.folder]]);
    // Cappuccino's Info.plist, and nothing to build or run
    OJWrite(@"{ CPBundleName = Other; }", [self path:@"Info.plist"]);
    XCTAssertNotNil([OJProject projectAtURL:[NSURL fileURLWithPath:self.folder]]);
    [[NSFileManager defaultManager] removeItemAtPath:[self path:@"Jakefile"] error:NULL];
    [[NSFileManager defaultManager] removeItemAtPath:[self path:@"main.j"] error:NULL];
    XCTAssertNil([OJProject projectAtURL:[NSURL fileURLWithPath:self.folder]]);
}

- (void)testAFrameworkIsOneByItsPackageType {
    OJWrite(@"{ CPBundlePackageType = FMWK; CPPrincipalClass = Kit; }", [self path:@"Info.plist"]);
    [[NSFileManager defaultManager] removeItemAtPath:[self path:@"index-debug.html"] error:NULL];
    OJProject *framework = [OJProject projectAtURL:[NSURL fileURLWithPath:self.folder]];
    XCTAssertEqual(framework.kind, OJProjectKindFramework);
    XCTAssertEqualObjects(framework.name, @"Hello", @"its folder's name");
    XCTAssertEqualObjects(framework.debugPage, @"index.html");
}

- (void)testAFrameworksCheckoutIsOneByTheInfoPlistItsJakefileNames {
    NSFileManager *files = [NSFileManager defaultManager];
    [files removeItemAtPath:[self path:@"Info.plist"] error:NULL];
    [files removeItemAtPath:[self path:@"main.j"] error:NULL];
    XCTAssertNil([OJProject projectAtURL:[NSURL fileURLWithPath:self.folder]]);
    OJWrite(@"{ CPBundleName = Kit; CPBundlePackageType = FMWK; }", [self path:@"Kit/Info.plist"]);
    OJWrite(@"framework (\"Kit\", function(task)\n{\n    task.setInfoPlistPath( \"Kit/Info.plist\" );\n});\n", [self path:@"Jakefile"]);
    OJWrite(@"@import <OJUnit/OJTestCase.j>\n", [self path:@"Tests/KitTest.j"]);
    OJProject *checkout = [OJProject projectAtURL:[NSURL fileURLWithPath:self.folder]];
    XCTAssertEqualObjects(checkout.name, @"Kit");
    XCTAssertEqual(checkout.kind, OJProjectKindFramework);
    XCTAssertEqualObjects(checkout.testFiles, (@[ [self path:@"Test/HelloTest.j"], [self path:@"Tests/KitTest.j"] ]));
    XCTAssertEqualObjects([[OJProject projectsInFolderURL:[NSURL fileURLWithPath:self.folder]] valueForKeyPath:@"name"], @[ @"Kit" ]);
}

- (void)testItsSourcesAreItsOwn {
    OJWrite(@"// built\n", [self path:@"Build/Debug/Hello/Built.j"]);
    OJWrite(@"// a package's\n", [self path:@"node_modules/pkg/Pkg.j"]);
    OJWrite(@"// hidden\n", [self path:@".cache/Hidden.j"]);
    NSArray *expected = @[ [self path:@"AppController.j"], [self path:@"Test/HelloTest.j"], [self path:@"Test/Support.j"],
                           [self path:@"main.j"] ];
    XCTAssertEqualObjects(self.project.sourceFiles, expected);
    XCTAssertEqualObjects(self.project.testFiles, @[ [self path:@"Test/HelloTest.j"] ]);
}

- (void)testItsFrameworkFoldersAreItsPackagesElseTheUsual {
    XCTAssertEqualObjects(self.project.frameworkFolders, (@[ [self path:@"Frameworks/Debug"], [self path:@"Frameworks"] ]));
    OJWrite(@"{ \"objj-frameworks\": [\"Frameworks\", \"Missing\"], \"objj-debug-frameworks\": [\"Frameworks/Debug\"] }",
            [self path:@"package.json"]);
    XCTAssertEqualObjects(self.project.frameworkFolders, (@[ [self path:@"Frameworks/Debug"], [self path:@"Frameworks"] ]));
    OJWrite(@"{ \"objj-frameworks\": [\"Frameworks\"] }", [self path:@"package.json"]);
    XCTAssertEqualObjects(self.project.frameworkFolders, @[ [self path:@"Frameworks"] ]);
}

- (void)testAnImportNamesAFile {
    NSString *test = [self path:@"Test/HelloTest.j"];
    XCTAssertEqualObjects([self.project pathOfImport:@"../AppController.j" framework:NO fromFile:test], [self path:@"AppController.j"]);
    XCTAssertEqualObjects([self.project pathOfImport:@"AppController.j" framework:NO fromFile:nil], [self path:@"AppController.j"]);
    XCTAssertNil([self.project pathOfImport:@"AppController.j" framework:NO fromFile:test]);
    XCTAssertEqualObjects([self.project pathOfImport:@"AppKit/CPView.j" framework:YES fromFile:test],
                          [self path:@"Frameworks/Debug/AppKit/CPView.j"]);
    XCTAssertNil([self.project pathOfImport:@"AppKit/CPNone.j" framework:YES fromFile:test]);
}

- (void)testItsSettingsNameItsToolchain {
    OJWrite(@"{ \"cappuccino\": { \"toolchain\": \"go\" } }", [self path:@".udcode/settings.json"]);
    XCTAssertEqualObjects(self.project.toolchainName, @"go");
    OJWrite(@"{ \"cappuccino\": \"go\" }", [self path:@".udcode/settings.json"]);
    XCTAssertNil(self.project.toolchainName);
}

- (void)testItsSettingsNameWhereAFrameworksSourcesAre {
    XCTAssertNil([self.project sourceFolderOfFramework:@"AppKit"]);
    OJWrite(@"{}", [self path:@".udcode/settings.json"]);
    NSString *elsewhere = [self.folder.stringByDeletingLastPathComponent stringByAppendingPathComponent:@"cappuccino/AppKit"];
    NSDictionary *settings = @{ @"cappuccino": @{ @"sources": @{ @"AppKit": elsewhere, @"CoreData": @"../CoreData", @"Other": @1 } } };
    [[NSJSONSerialization dataWithJSONObject:settings options:0 error:NULL] writeToFile:[self path:@".udcode/settings.json"] atomically:YES];
    XCTAssertEqualObjects([self.project sourceFolderOfFramework:@"AppKit"], elsewhere);
    XCTAssertEqualObjects([self.project sourceFolderOfFramework:@"CoreData"],
                          [self.folder.stringByDeletingLastPathComponent stringByAppendingPathComponent:@"CoreData"]);
    XCTAssertNil([self.project sourceFolderOfFramework:@"Other"]);
    XCTAssertNil([self.project sourceFolderOfFramework:@"Foundation"]);
}

- (void)testTheProjectsOfAFolderAreItselfElseThoseInIt {
    NSString *top = self.folder.stringByDeletingLastPathComponent;
    XCTAssertEqualObjects([[OJProject projectsInFolderURL:[NSURL fileURLWithPath:self.folder]] valueForKeyPath:@"folderURL.path"],
                          @[ self.project.folderURL.path ], @"a project is its own");
    NSString *server = [top stringByAppendingPathComponent:@"Server"];
    for (NSString *app in @[ @"Web/Shop", @"Web/Desk", @"Web/node_modules/Other", @"Web/.hidden/Other", @"Build/Desk", @"a/b/c/Deep" ]) {
        NSString *folder = [server stringByAppendingPathComponent:app];
        OJWrite(@"{ CPBundleName = App; }", [folder stringByAppendingPathComponent:@"Info.plist"]);
        OJWrite(@"", [folder stringByAppendingPathComponent:@"main.j"]);
    }
    OJWrite(@"", [server stringByAppendingPathComponent:@"Web/OFKit/OFKit.j"]);
    NSArray *found = [[OJProject projectsInFolderURL:[NSURL fileURLWithPath:server]] valueForKeyPath:@"folderURL.path.lastPathComponent"];
    XCTAssertEqualObjects(found, (@[ @"Desk", @"Shop" ]), @"three deep, not a package's, a hidden one's or a build's");
    XCTAssertEqualObjects([OJProject projectsInFolderURL:[NSURL fileURLWithPath:[server stringByAppendingPathComponent:@"Web/OFKit"]]], @[]);
}

- (void)testItsSettingsSayWhatServesIt {
    XCTAssertNil(self.project.servedURL);
    XCTAssertNil(self.project.serveCommand);
    XCTAssertNil(self.project.buildCommandLine);
    XCTAssertEqualObjects(self.project.pathMapping, @{});
    NSDictionary *settings = @{ @"cappuccino": @{ @"url": @"http://127.0.0.1:8080/desk/index.html",
                                                  @"serve": @[ @"node", @"../serve.js", @"8080" ],
                                                  @"build": @"make -C .. web",
                                                  @"pathMapping": @{ @"/desk/OFKit/": @"../OFKit", @"/bad/": @2 } } };
    OJWrite(@"{}", [self path:@".udcode/settings.json"]);
    [[NSJSONSerialization dataWithJSONObject:settings options:0 error:NULL] writeToFile:[self path:@".udcode/settings.json"] atomically:YES];
    XCTAssertEqualObjects(self.project.servedURL, @"http://127.0.0.1:8080/desk/index.html");
    XCTAssertEqualObjects(self.project.serveCommand, (@[ @"node", @"../serve.js", @"8080" ]));
    XCTAssertEqualObjects(self.project.buildCommandLine, @"make -C .. web");
    NSString *top = self.folder.stringByDeletingLastPathComponent;
    XCTAssertEqualObjects(self.project.pathMapping, (@{ @"/desk/": self.project.folderURL.path,
                                                         @"/desk/OFKit/": [top stringByAppendingPathComponent:@"OFKit"] }),
                          @"the page's own folder is the project's");
    OJWrite(@"{ \"cappuccino\": { \"url\": \"http://localhost:8080/desk/\" } }", [self path:@".udcode/settings.json"]);
    XCTAssertEqualObjects(self.project.pathMapping, (@{ @"/desk/": self.project.folderURL.path }), @"a folder's URL");
    OJWrite(@"{ \"cappuccino\": { \"url\": \"http://localhost:8080/desk/?from=/shop/\" } }", [self path:@".udcode/settings.json"]);
    XCTAssertEqualObjects(self.project.pathMapping, (@{ @"/desk/": self.project.folderURL.path }), @"not its query");
    OJWrite(@"{ \"cappuccino\": { \"url\": \"http://localhost:8080\" } }", [self path:@".udcode/settings.json"]);
    XCTAssertEqualObjects(self.project.pathMapping, (@{ @"/": self.project.folderURL.path }), @"an origin");
    OJWrite(@"{ \"cappuccino\": { \"serve\": \"node serve.js\" } }", [self path:@".udcode/settings.json"]);
    XCTAssertNil(self.project.serveCommand, @"a program and its arguments, not a line");
}

@end
