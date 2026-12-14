//
//  OJSourceFileTests.m
//  ObjJKitTests
//

#import <XCTest/XCTest.h>
#import <ObjJKit/ObjJKit.h>
#import "OJTestSupport.h"

@interface OJSourceFileTests : XCTestCase
@property (nonatomic, strong) OJSourceFile *file;
@end

@implementation OJSourceFileTests

- (void)setUp {
    [super setUp];
    self.file = [[OJSourceFile alloc] initWithText:OJFixture(@"AppController.j") path:@"/p/AppController.j"];
}

- (OJDeclaration *)declarationNamed:(NSString *)name kind:(OJDeclarationKind)kind {
    for (OJDeclaration *declaration in self.file.declarations) {
        if (declaration.kind == kind && [declaration.name isEqualToString:name]) return declaration;
    }
    return nil;
}

- (void)testItsImports {
    XCTAssertEqual(self.file.imports.count, 2u);
    XCTAssertEqualObjects(self.file.imports[0].name, @"Foundation/CPObject.j");
    XCTAssertTrue(self.file.imports[0].framework);
    XCTAssertEqualObjects(self.file.imports[1].name, @"Other.j");
    XCTAssertFalse(self.file.imports[1].framework);
    XCTAssertEqualObjects([self.file.text substringWithRange:self.file.imports[1].nameRange], @"Other.j");
}

- (void)testWhatItDeclares {
    NSArray *names = [self.file.declarations valueForKey:@"name"];
    XCTAssertEqualObjects(names, (@[ @"CPApp", @"kLimit", @"Greeting", @"AppController", @"CPString", @"helper" ]));
    XCTAssertEqual([self declarationNamed:@"CPApp" kind:OJDeclarationKindGlobal].range.length, 13u);
    XCTAssertEqualObjects([self declarationNamed:@"helper" kind:OJDeclarationKindFunction].parameterNames, (@[ @"a", @"b" ]));
    XCTAssertEqualObjects([self declarationNamed:@"Greeting" kind:OJDeclarationKindProtocol].protocolNames, @[ @"CPObject" ]);
}

- (void)testAClassHasItsMembers {
    OJDeclaration *class = [self declarationNamed:@"AppController" kind:OJDeclarationKindClass];
    XCTAssertEqualObjects(class.superclassName, @"CPObject");
    XCTAssertEqualObjects(class.protocolNames, @[ @"Greeting" ]);
    XCTAssertEqualObjects([class.members valueForKey:@"name"],
                          (@[ @"theWindow", @"_name", @"shared", @"applicationDidFinishLaunching:", @"greet:with:" ]));
    XCTAssertEqual(class.members[0].kind, OJDeclarationKindInstanceVariable);
    OJDeclaration *shared = class.members[2], *greet = class.members[4];
    XCTAssertTrue(shared.classMethod);
    XCTAssertFalse(greet.classMethod);
    XCTAssertEqualObjects(greet.parameterNames, (@[ @"aName", @"count" ]));
    XCTAssertEqualObjects(greet.typeName, @"CPString");
    XCTAssertEqualObjects([self.file.text substringWithRange:greet.nameRange], @"greet");
    XCTAssertEqual(greet.owner, class);
    XCTAssertEqual(greet.file, self.file);
    XCTAssertEqual([self.file lineOfIndex:greet.nameRange.location], 37u);
    XCTAssertEqual([self.file lineOfIndex:0], 1u);

    OJDeclaration *category = [self declarationNamed:@"CPString" kind:OJDeclarationKindCategory];
    XCTAssertEqualObjects(category.categoryName, @"Shout");
    XCTAssertEqualObjects([category.members valueForKey:@"name"], @[ @"shout" ]);
    OJDeclaration *protocol = [self declarationNamed:@"Greeting" kind:OJDeclarationKindProtocol];
    XCTAssertEqualObjects([protocol.members valueForKey:@"name"], (@[ @"greet:", @"wave" ]));
}

- (void)testATestFilesCaseIsTheClassNamedAsTheFile {
    OJSourceFile *test = [OJSourceFile sourceFileAtPath:OJResourcePath(@"Fixtures/Hello/Test/HelloTest.j")];
    XCTAssertEqualObjects(test.testCase.name, @"HelloTest");
    XCTAssertEqualObjects([test.testCase.testMethods valueForKey:@"name"], (@[ @"testPasses", @"testFails" ]));
    XCTAssertNil([[OJSourceFile alloc] initWithText:self.file.text path:@"/p/Other.j"].testCase);
    XCTAssertNil([OJSourceFile sourceFileAtPath:@"/no/such/File.j"]);
}

@end
