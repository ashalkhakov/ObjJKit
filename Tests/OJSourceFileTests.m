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

- (NSArray<NSString *> *)selectorsWhere:(BOOL (^)(OJUse *use))wanted {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (OJUse *use in self.file.uses) {
        if (use.kind == OJUseKindSelector && wanted(use)) [names addObject:use.name];
    }
    return names;
}

- (void)testTheSelectorsItHas {
    NSArray *declared = [self selectorsWhere:^BOOL(OJUse *use) { return use.declaration; }];
    XCTAssertEqualObjects(declared, (@[ @"greet:", @"wave", @"shared", @"applicationDidFinishLaunching:", @"greet:with:", @"shout" ]));
    NSArray *sent = [self selectorsWhere:^BOOL(OJUse *use) { return use.message; }];
    NSArray *expected = @[ @"alloc", @"init", @"stringWithFormat:", @"setTitle:", @"mainWindow", @"orderFront:", @"respondsToSelector:",
                           @"performSelector:withObject:", @"uppercaseString" ];
    XCTAssertEqualObjects(sent, expected);
    NSArray *named = [self selectorsWhere:^BOOL(OJUse *use) { return !use.message && !use.declaration; }];
    XCTAssertEqualObjects(named, @[ @"greet:" ], @"@selector's");

    NSUInteger at = [self.file.text rangeOfString:@"withObject"].location;
    OJUse *perform = [self.file useAtIndex:at + 3];
    XCTAssertEqualObjects(perform.name, @"performSelector:withObject:");
    XCTAssertEqual(perform.ranges.count, 2u);
    XCTAssertEqualObjects([self.file.text substringWithRange:perform.ranges[1].rangeValue], @"withObject");
    XCTAssertEqualObjects(perform.receiverName, @"self");
    OJUse *format = [self.file useAtIndex:[self.file.text rangeOfString:@"stringWithFormat"].location];
    XCTAssertEqualObjects(format.receiverName, @"CPString");
    XCTAssertNil([self.file useAtIndex:[self.file.text rangeOfString:@"orderFront"].location].receiverName,
                 @"its receiver is a message's result");
}

- (void)testTheNamesItHasAndAMethodsVariables {
    NSUInteger at = [self.file.text rangeOfString:@"[theWindow setTitle"].location;
    OJUse *window = [self.file useAtIndex:at + 1];
    XCTAssertEqual(window.kind, OJUseKindName);
    XCTAssertEqualObjects(window.name, @"theWindow");
    XCTAssertFalse(window.variableDeclaration);
    OJDeclaration *method = [self.file declarationAtIndex:at];
    XCTAssertEqualObjects(method.name, @"applicationDidFinishLaunching:");
    XCTAssertEqualObjects([self.file variablesAtIndex:at], (@[ @"aNotification", @"x", @"sel", @"d", @"a" ]));
    NSUInteger inHelper = [self.file.text rangeOfString:@"return a + b"].location;
    XCTAssertEqualObjects([self.file variablesAtIndex:inHelper], (@[ @"a", @"b" ]));
    XCTAssertEqualObjects([self.file declarationAtIndex:inHelper].name, @"helper");
    XCTAssertEqualObjects([self.file variablesAtIndex:0], @[]);
    XCTAssertNil([self.file declarationAtIndex:0]);
    XCTAssertEqualObjects([self.file declarationAtIndex:[self.file.text rangeOfString:@"@outlet"].location].name, @"AppController");
}

- (void)testADeclarationSaysHowItReads {
    OJDeclaration *class = [self declarationNamed:@"AppController" kind:OJDeclarationKindClass];
    XCTAssertEqualObjects(class.signature, @"@implementation AppController : CPObject");
    XCTAssertEqualObjects(class.comment, @"The application's delegate.");
    OJDeclaration *greet = class.members[4], *shared = class.members[2];
    XCTAssertEqualObjects(greet.signature, @"- (CPString)greet:(CPString)aName with:(int)count");
    XCTAssertEqualObjects(shared.signature, @"+ (id)shared");
    XCTAssertNil(greet.comment);
    XCTAssertEqualObjects([greet completionFromPart:0 placeholders:YES], @"greet:${1:aName} with:${2:count}");
    XCTAssertEqualObjects([greet completionFromPart:1 placeholders:NO], @"with:count");
    XCTAssertEqualObjects([shared completionFromPart:0 placeholders:YES], @"shared");
    XCTAssertEqualObjects(class.members[0].signature, @"CPWindow theWindow");
    XCTAssertEqualObjects([self declarationNamed:@"helper" kind:OJDeclarationKindFunction].signature, @"function helper(a, b)");
    XCTAssertEqualObjects([self declarationNamed:@"CPString" kind:OJDeclarationKindCategory].signature, @"@implementation CPString (Shout)");

    OJSourceFile *commented = [[OJSourceFile alloc] initWithText:@"@implementation A : B\n\n// Runs it,\n// twice.\n- (void)run\n{\n}\n\n"
                               @"/*\n * Stops it.\n */\n- (void)stop\n{\n}\n\n// far above\n\n- (void)other\n{\n}\n@end\n" path:nil];
    NSArray<OJDeclaration *> *members = commented.declarations.firstObject.members;
    XCTAssertEqualObjects(members[0].comment, @"Runs it,\ntwice.");
    XCTAssertEqualObjects(members[1].comment, @"Stops it.");
    XCTAssertNil(members[2].comment);
    XCTAssertEqual([commented columnOfIndex:members[0].nameRange.location], 8u);
    XCTAssertEqual([commented lineOfIndex:members[0].nameRange.location], 5u);
}

- (void)testATestFilesCaseIsTheClassNamedAsTheFile {
    OJSourceFile *test = [OJSourceFile sourceFileAtPath:OJResourcePath(@"Fixtures/Hello/Test/HelloTest.j")];
    XCTAssertEqualObjects(test.testCase.name, @"HelloTest");
    XCTAssertEqualObjects([test.testCase.testMethods valueForKey:@"name"], (@[ @"testPasses", @"testFails" ]));
    XCTAssertNil([[OJSourceFile alloc] initWithText:self.file.text path:@"/p/Other.j"].testCase);
    XCTAssertNil([OJSourceFile sourceFileAtPath:@"/no/such/File.j"]);
}

@end
