//
//  OJUTests.m
//  ObjectiveJTests
//
//  The extension as UDCode meets it: its modes as LanguageInfo.plist names
//  them, their queries among its resources, and its grammar in UDCode's own
//  tree-sitter runtime.
//

#import <XCTest/XCTest.h>
#import <UDCodeKit/UDCodeKit.h>
#import "OJUExtension.h"

@interface OJUTests : XCTestCase
@property (nonatomic, strong) OJUExtension *extension;
@property (nonatomic, copy) NSDictionary *mode;
@end

@implementation OJUTests

- (NSString *)resource:(NSString *)name {
    return [[[NSBundle bundleForClass:[self class]] resourcePath] stringByAppendingPathComponent:name];
}

- (void)setUp {
    [super setUp];
    self.extension = [[OJUExtension alloc] init];
    NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile:[self resource:@"LanguageInfo.plist"]];
    XCTAssertEqual([info[@"languageModes"] count], 1u);
    self.mode = [info[@"languageModes"] firstObject];
}

- (void)testTheModeIsObjectiveJsFilesAndJakefiles {
    XCTAssertEqualObjects(self.mode[@"identifier"], OJUObjectiveJMode);
    XCTAssertEqualObjects(self.mode[@"displayName"], @"Objective-J");
    XCTAssertEqualObjects(self.mode[@"fileExtensions"], (@[ @"j", @"jake" ]));
    XCTAssertEqualObjects(self.mode[@"fileNames"], @[ @"Jakefile" ]);
}

- (void)testTheModesQueriesAreItsResources {
    for (NSString *key in @[ @"highlightsQueryFile", @"outlineQueryFile" ]) {
        NSString *file = self.mode[key];
        XCTAssertNotNil(file, @"%@", key);
        XCTAssertTrue([[NSFileManager defaultManager] fileExistsAtPath:[self resource:file]], @"%@", file);
    }
}

- (void)testItsGrammarIsTheModesAlone {
    XCTAssertTrue([self.extension languageFuncForIdentifier:OJUObjectiveJMode] != NULL);
    XCTAssertTrue([self.extension languageFuncForIdentifier:@"objc"] == NULL);
}

- (void)testUDCodesRuntimeTakesTheGrammarAndItsOutlineQuery {
    LanguageFunc language = (LanguageFunc)[self.extension languageFuncForIdentifier:OJUObjectiveJMode];
    NSString *query = [NSString stringWithContentsOfFile:[self resource:self.mode[@"outlineQueryFile"]]
                                                encoding:NSUTF8StringEncoding error:NULL];
    XCTAssertNotNil([[UDTreeSitterOutline alloc] initWithLanguageFunc:language query:query]);
    XCTAssertNil([[UDTreeSitterOutline alloc] initWithLanguageFunc:language query:@"(no_such_node) @symbol.class"]);
}

/// The built extension: beside the tests' bundle (Xcode), or above its folder (gnustep-make).
- (NSBundle *)builtExtension {
    NSString *tests = [NSBundle bundleForClass:[self class]].bundlePath.stringByDeletingLastPathComponent;
    NSBundle *bundle = nil;
    for (NSString *folder in @[ tests, tests.stringByDeletingLastPathComponent ]) {
        bundle = bundle ?: [NSBundle bundleWithPath:[folder stringByAppendingPathComponent:@"ObjectiveJ.bundle"]];
    }
    return bundle;
}

- (void)testItsToolsAreInTheBundle {
    NSBundle *bundle = [self builtExtension];
    XCTAssertNotNil(bundle);
    OJUExtension *extension = [[OJUExtension alloc] init];
    [extension extensionDidLoad:bundle];
    NSArray<NSString *> *command = [extension languageServerCommandForIdentifier:OJUObjectiveJMode];
    XCTAssertEqual(command.count, 1u);
    XCTAssertEqualObjects(command.firstObject.lastPathComponent.stringByDeletingPathExtension, @"objj-lsp");
    XCTAssertNil([extension languageServerCommandForIdentifier:@"javascript"]);
    // (GNUstep on Windows names a tool without its .exe, which NSTask adds)
    NSFileManager *files = [NSFileManager defaultManager];
    NSString *adapter = [bundle pathForAuxiliaryExecutable:@"objj-dap"];
    for (NSString *tool in @[ command.firstObject ?: @"", adapter ?: @"" ]) {
        XCTAssertTrue([files fileExistsAtPath:tool] || [files fileExistsAtPath:[tool stringByAppendingPathExtension:@"exe"]], @"%@", tool);
    }
}

@end
