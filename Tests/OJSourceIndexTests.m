//
//  OJSourceIndexTests.m
//  ObjJKitTests
//

#import <XCTest/XCTest.h>
#import <ObjJKit/ObjJKit.h>
#import "OJTestSupport.h"

@interface OJSourceIndexTests : XCTestCase
@property (nonatomic, copy) NSString *folder;
@property (nonatomic, strong) OJSourceIndex *index;
@end

@implementation OJSourceIndexTests

- (NSString *)path:(NSString *)name {
    return [self.folder stringByAppendingPathComponent:name];
}

- (void)setUp {
    [super setUp];
    self.folder = OJCopyOfFixtureProject(@"Hello");
    // its frameworks compiled, as an application has them
    [[NSFileManager defaultManager] removeItemAtPath:[self path:@"Frameworks"] error:NULL];
    OJWrite(OJSmallAppKit(), [self path:@"Frameworks/AppKit/Browser.environment/AppKit.sj"]);
    OJWrite(@"@import \"AppController.j\"\n\n@implementation Sub : AppController\n{\n    int _count;\n}\n\n"
            @"- (void)applicationDidFinishLaunching:(CPNotification)aNotification\n{\n"
            @"    [super applicationDidFinishLaunching:aNotification];\n    var view = [[CPView alloc] init];\n"
            @"    [view setFrame:nil display:YES];\n    [self run];\n}\n\n- (void)run\n{\n}\n\n+ (id)make\n{\n    return [self new];\n}\n\n@end\n\n"
            @"@implementation AppController (More)\n- (void)more\n{\n}\n@end\n", [self path:@"Sub.j"]);
    self.index = [[OJSourceIndex alloc] initWithProject:[OJProject projectAtURL:[NSURL fileURLWithPath:self.folder]]];
}

- (void)tearDown {
    [[NSFileManager defaultManager] removeItemAtPath:self.folder.stringByDeletingLastPathComponent error:NULL];
    [super tearDown];
}

- (void)testItHasTheProjectsFilesAndItsFrameworks {
    XCTAssertEqualObjects(self.index.paths, self.index.project.sourceFiles);
    XCTAssertEqualObjects([self.index fileAtPath:[self path:@"Sub.j"]].imports.firstObject.name, @"AppController.j");
    XCTAssertNil([self.index fileAtPath:[self path:@"None.j"]]);
    XCTAssertEqualObjects(self.index.frameworkNames, @[ @"AppKit" ]);
    XCTAssertEqualObjects([self.index filesOfFramework:@"AppKit"], (@[ @"CPResponder.j", @"CPView.j" ]));
    XCTAssertEqualObjects([self.index filesOfFramework:@"Foundation"], @[]);
}

- (void)testDeclarationsByNameAndSelector {
    NSArray<OJDeclaration *> *controllers = [self.index declarationsNamed:@"AppController"];
    XCTAssertEqual(controllers.count, 2u, @"the class and its category");
    XCTAssertEqual([self.index classNamed:@"AppController"].kind, OJDeclarationKindClass);
    XCTAssertEqualObjects([self.index classNamed:@"CPView"].frameworkName, @"AppKit");
    XCTAssertNil([self.index classNamed:@"CPViewDelegate"], @"a protocol");
    NSArray<OJDeclaration *> *launches = [self.index methodsWithSelector:@"applicationDidFinishLaunching:"];
    XCTAssertEqualObjects([launches valueForKeyPath:@"owner.name"], (@[ @"AppController", @"Sub" ]));
    XCTAssertEqual([self.index methodsWithSelector:@"setFrame:display:"].count, 1u);
    XCTAssertEqual([self.index methodsWithSelector:@"noSuch"].count, 0u);
}

- (void)testAClassHasItsCategoriesAndItsSuperclassesMembers {
    XCTAssertEqualObjects([self.index lineageOfClassNamed:@"Sub"], (@[ @"Sub", @"AppController", @"CPObject" ]));
    XCTAssertEqualObjects([self.index lineageOfClassNamed:@"CPView"], (@[ @"CPView", @"CPResponder", @"CPObject" ]));
    XCTAssertEqualObjects([[self.index membersOfClassNamed:@"Sub" inherited:NO] valueForKey:@"name"],
                          (@[ @"_count", @"applicationDidFinishLaunching:", @"run", @"make" ]));
    NSArray *all = [[self.index membersOfClassNamed:@"Sub" inherited:YES] valueForKey:@"name"];
    NSArray *expected = @[ @"_count", @"applicationDidFinishLaunching:", @"run", @"make", @"more", @"viewValue" ];
    XCTAssertEqualObjects(all, expected, @"the overridden once, a category's, a framework's category of CPObject");
    NSArray *view = [[self.index membersOfClassNamed:@"CPView" inherited:YES] valueForKey:@"name"];
    XCTAssertTrue([view containsObject:@"nextResponder"]);
}

- (void)testAReceiversClass {
    OJSourceFile *sub = [self.index fileAtPath:[self path:@"Sub.j"]];
    BOOL classSide = YES;
    NSUInteger inMethod = [sub.text rangeOfString:@"[self run]"].location;
    XCTAssertEqualObjects([self.index classOfReceiver:@"self" inFile:sub atIndex:inMethod classSide:&classSide], @"Sub");
    XCTAssertFalse(classSide);
    XCTAssertEqualObjects([self.index classOfReceiver:@"super" inFile:sub atIndex:inMethod classSide:&classSide], @"AppController");
    XCTAssertEqualObjects([self.index classOfReceiver:@"CPView" inFile:sub atIndex:inMethod classSide:&classSide], @"CPView");
    XCTAssertTrue(classSide);
    XCTAssertNil([self.index classOfReceiver:@"view" inFile:sub atIndex:inMethod classSide:&classSide], @"a variable");
    NSUInteger inClassMethod = [sub.text rangeOfString:@"[self new]"].location;
    XCTAssertEqualObjects([self.index classOfReceiver:@"self" inFile:sub atIndex:inClassMethod classSide:&classSide], @"Sub");
    XCTAssertTrue(classSide);
}

- (void)testWhereASelectorAndANameAreUsed {
    NSArray<OJUseInFile *> *launches = [self.index usesOfSelector:@"applicationDidFinishLaunching:"];
    XCTAssertEqual(launches.count, 3u, @"declared twice, sent to super once");
    XCTAssertEqualObjects([launches valueForKeyPath:@"file.path.lastPathComponent"], (@[ @"AppController.j", @"Sub.j", @"Sub.j" ]));
    XCTAssertEqual([self.index usesOfName:@"AppController"].count, 3u, @"its implementation, Sub's superclass, the category");
    XCTAssertEqual([self.index usesOfName:@"NoSuch"].count, 0u);
}

- (void)testAnEditorsTextIsTheFiles {
    NSString *path = [self path:@"AppController.j"];
    [self.index setText:@"@implementation Renamed : CPObject\n- (void)fresh\n{\n}\n@end\n" forPath:path];
    XCTAssertNil([self.index classNamed:@"AppController"]);
    XCTAssertNotNil([self.index classNamed:@"Renamed"]);
    XCTAssertEqual([self.index methodsWithSelector:@"fresh"].count, 1u);
    [self.index setText:nil forPath:path];
    XCTAssertNotNil([self.index classNamed:@"AppController"]);

    NSString *unsaved = [self path:@"Unsaved.j"];
    [self.index setText:@"@implementation Unsaved : CPObject\n@end\n" forPath:unsaved];
    XCTAssertTrue([self.index.paths containsObject:unsaved]);
    XCTAssertNotNil([self.index classNamed:@"Unsaved"]);
    [self.index setText:nil forPath:unsaved];
    XCTAssertFalse([self.index.paths containsObject:unsaved]);

    OJWrite(@"@implementation Added : CPObject\n@end\n", [self path:@"Added.j"]);
    XCTAssertNil([self.index classNamed:@"Added"]);
    [self.index filesDidChange];
    XCTAssertNotNil([self.index classNamed:@"Added"]);
}

@end
