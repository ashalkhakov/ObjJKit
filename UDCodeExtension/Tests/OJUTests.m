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

- (void)testItsLanguageServerIsInTheBundle {
    // the built extension: beside the tests' bundle (Xcode), or above its folder (gnustep-make)
    NSString *tests = [NSBundle bundleForClass:[self class]].bundlePath.stringByDeletingLastPathComponent;
    NSBundle *bundle = nil;
    for (NSString *folder in @[ tests, tests.stringByDeletingLastPathComponent ]) {
        bundle = bundle ?: [NSBundle bundleWithPath:[folder stringByAppendingPathComponent:@"ObjectiveJ.bundle"]];
    }
    XCTAssertNotNil(bundle);
    OJUExtension *extension = [[OJUExtension alloc] init];
    [extension extensionDidLoad:bundle];
    NSArray<NSString *> *command = [extension languageServerCommandForIdentifier:OJUObjectiveJMode];
    XCTAssertEqual(command.count, 1u);
    XCTAssertEqualObjects(command.firstObject.lastPathComponent.stringByDeletingPathExtension, @"objj-lsp");
    // (GNUstep on Windows names it without its .exe, which NSTask adds)
    NSFileManager *files = [NSFileManager defaultManager];
    XCTAssertTrue([files fileExistsAtPath:command.firstObject]
                  || [files fileExistsAtPath:[command.firstObject stringByAppendingPathExtension:@"exe"]], @"%@", command);
    XCTAssertNil([extension languageServerCommandForIdentifier:@"javascript"]);
}

@end
