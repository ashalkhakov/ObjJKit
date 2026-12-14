//
//  OJCompiledFrameworkTests.m
//  ObjJKitTests
//

#import <XCTest/XCTest.h>
#import <ObjJKit/ObjJKit.h>
#import "OJTestSupport.h"

@interface OJCompiledFrameworkTests : XCTestCase
@property (nonatomic, strong) OJCompiledFramework *framework;
@end

@implementation OJCompiledFrameworkTests

- (void)setUp {
    [super setUp];
    self.framework = [[OJCompiledFramework alloc] initWithName:@"AppKit" staticText:OJSmallAppKit()];
}

- (OJDeclaration *)declarationNamed:(NSString *)name kind:(OJDeclarationKind)kind {
    for (OJDeclaration *declaration in self.framework.declarations) {
        if (declaration.kind == kind && [declaration.name isEqualToString:name]) return declaration;
    }
    return nil;
}

- (void)testItsFilesAreTheStaticFilesPaths {
    XCTAssertEqualObjects(self.framework.fileNames, (@[ @"CPResponder.j", @"CPView.j" ]));
}

- (void)testItDeclaresWhatTheCompilerRegistered {
    NSArray *names = [self.framework.declarations valueForKey:@"name"];
    XCTAssertEqualObjects(names, (@[ @"CPResponder", @"CPViewAutoresizing", @"CPViewDelegate", @"CPView", @"CPObject" ]));
    XCTAssertNotNil([self declarationNamed:@"CPViewAutoresizing" kind:OJDeclarationKindTypedef]);
    OJDeclaration *view = [self declarationNamed:@"CPView" kind:OJDeclarationKindClass];
    XCTAssertEqualObjects(view.superclassName, @"CPResponder");
    XCTAssertEqualObjects(view.frameworkName, @"AppKit");
    XCTAssertEqualObjects(view.frameworkFile, @"CPView.j");
    XCTAssertNil(view.file);
    XCTAssertEqualObjects([self declarationNamed:@"CPResponder" kind:OJDeclarationKindClass].superclassName, @"CPObject");
}

- (void)testAClasssMembersHaveTheirTypes {
    OJDeclaration *view = [self declarationNamed:@"CPView" kind:OJDeclarationKindClass];
    XCTAssertEqualObjects([view.members valueForKey:@"name"],
                          (@[ @"_frame", @"_tag", @"frame", @"setFrame:display:", @"keyPathsForValuesAffectingFrame" ]));
    XCTAssertEqualObjects(view.members[0].typeName, @"CGRect");
    OJDeclaration *frame = view.members[2], *setFrame = view.members[3], *keyPaths = view.members[4];
    XCTAssertEqualObjects(frame.typeName, @"CGRect");
    XCTAssertEqualObjects(frame.parameterNames, @[]);
    XCTAssertFalse(frame.classMethod);
    XCTAssertEqualObjects(setFrame.typeName, @"void");
    XCTAssertEqualObjects(setFrame.parameterNames, (@[ @"aFrame", @"shouldDisplay" ]));
    XCTAssertEqualObjects(setFrame.parameterTypes, (@[ @"CGRect", @"BOOL" ]));
    XCTAssertEqual(setFrame.owner, view);
    XCTAssertTrue(keyPaths.classMethod);
}

- (void)testCategoriesAndProtocolsHaveTheirMethods {
    OJDeclaration *category = [self declarationNamed:@"CPObject" kind:OJDeclarationKindCategory];
    XCTAssertEqualObjects([category.members valueForKey:@"name"], @[ @"viewValue" ]);
    OJDeclaration *protocol = [self declarationNamed:@"CPViewDelegate" kind:OJDeclarationKindProtocol];
    XCTAssertEqualObjects([protocol.members valueForKey:@"name"], @[ @"viewDidLayout:" ]);
    XCTAssertEqualObjects(protocol.members[0].parameterTypes, @[ @"CPView" ]);
    XCTAssertFalse(protocol.members[0].classMethod);
}

- (void)testAFolderWithItsStaticFileIsAFramework {
    NSString *folder = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
    NSString *appKit = [folder stringByAppendingPathComponent:@"AppKit"];
    XCTAssertNil([OJCompiledFramework frameworkAtPath:appKit]);
    OJWrite(OJSmallAppKit(), [appKit stringByAppendingPathComponent:@"ObjJ.environment/AppKit.sj"]);
    OJWrite(@"not one", [appKit stringByAppendingPathComponent:@"Browser.environment/AppKit.sj"]);
    OJCompiledFramework *framework = [OJCompiledFramework frameworkAtPath:appKit];
    XCTAssertEqualObjects(framework.name, @"AppKit");
    XCTAssertEqual(framework.declarations.count, 5u);
    [[NSFileManager defaultManager] removeItemAtPath:folder error:NULL];
}

@end
