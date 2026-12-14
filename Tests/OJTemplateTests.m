//
//  OJTemplateTests.m
//  ObjJKitTests
//
//  What a new project and a new class start as.
//

#import <XCTest/XCTest.h>
#import <ObjJKit/ObjJKit.h>
#import "OJTestSupport.h"

@interface OJTemplateTests : XCTestCase
@property (nonatomic, copy) NSString *folder;
@property (nonatomic, strong) OJProject *project;
@end

@implementation OJTemplateTests

- (void)setUp {
    [super setUp];
    self.folder = OJCopyOfFixtureProject(@"Hello");
    self.project = [OJProject projectAtURL:[NSURL fileURLWithPath:self.folder]];
}

- (void)tearDown {
    [[NSFileManager defaultManager] removeItemAtPath:self.folder.stringByDeletingLastPathComponent error:NULL];
    [super tearDown];
}

- (OJTemplate *)classTemplateNamed:(NSString *)name {
    for (OJTemplate *template in [OJTemplate classTemplates]) {
        if ([template.name isEqualToString:name]) return template;
    }
    return nil;
}

- (void)testEveryClassTemplatesTextIsAClassOfItsSuperclass {
    NSArray<OJTemplate *> *templates = [OJTemplate classTemplates];
    NSArray *names = @[ @"Class", @"View", @"View Controller", @"Window Controller", @"Test Case" ];
    XCTAssertEqualObjects([templates valueForKey:@"name"], names);
    for (OJTemplate *template in templates) {
        XCTAssertEqual(template.kind, OJTemplateKindClass);
        XCTAssertTrue(template.summary.length > 0);
        NSString *text = [template textForClassNamed:@"ThingTest" superclassName:nil import:nil];
        OJSourceFile *file = [[OJSourceFile alloc] initWithText:text path:@"/ThingTest.j"];
        XCTAssertEqualObjects([[OJParser new] treeOfText:text].errorRanges, @[], @"%@:\n%@", template.name, text);
        XCTAssertEqual(file.declarations.count, 1u);
        XCTAssertEqualObjects(file.declarations.firstObject.name, @"ThingTest");
        XCTAssertEqualObjects(file.declarations.firstObject.superclassName, template.superclassName);
        XCTAssertTrue(file.declarations.firstObject.members.count > 0, @"%@ starts with a method", template.name);
    }
}

- (void)testATemplateSaysWhatANameLacks {
    OJTemplate *class = [self classTemplateNamed:@"Class"], *test = [self classTemplateNamed:@"Test Case"];
    XCTAssertNil([class problemWithClassName:@"Model_2"]);
    XCTAssertNotNil([class problemWithClassName:@""]);
    XCTAssertNotNil([class problemWithClassName:@"2Model"]);
    XCTAssertNotNil([class problemWithClassName:@"My Model"]);
    XCTAssertNotNil([class problemWithClassName:@"Modèle"]);
    XCTAssertNil([test problemWithClassName:@"ModelTest"]);
    XCTAssertNotNil([test problemWithClassName:@"Model"], @"ojtest runs …Test.j");
    XCTAssertNotNil([test problemWithClassName:@"Test"]);
    XCTAssertNil([class problemWithSuperclassName:@""], @"its own superclass");
    XCTAssertNil([test problemWithSuperclassName:@"Base"]);
    XCTAssertNotNil([class problemWithSuperclassName:@"My Base"]);
}

- (void)testAProjectAddsAClassesFile {
    NSError *error = nil;
    NSString *path = [self.project addClassNamed:@"Model" superclassName:nil template:[self classTemplateNamed:@"Class"] error:&error];
    XCTAssertEqualObjects(path, [self.folder stringByAppendingPathComponent:@"Model.j"], @"%@", error);
    NSString *text = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:NULL];
    XCTAssertTrue([text hasPrefix:@"@import <Foundation/Foundation.j>\n\n@implementation Model : CPObject\n{\n}\n"], @"%@", text);
    XCTAssertTrue([self.project.sourceFiles containsObject:path]);

    XCTAssertNil([self.project addClassNamed:@"Model" superclassName:nil template:[self classTemplateNamed:@"View"] error:&error]);
    XCTAssertEqual(error.code, OJErrorFileExists);
    XCTAssertEqualObjects(error.localizedDescription, @"Model.j is there already.");
    XCTAssertEqualObjects([NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:NULL], text, @"left as it was");
    XCTAssertNil([self.project addClassNamed:@"1st" superclassName:nil template:[self classTemplateNamed:@"Class"] error:&error]);
    XCTAssertEqual(error.code, OJErrorClassName);
    XCTAssertNil([self.project addClassNamed:@"Second" superclassName:@"a b" template:[self classTemplateNamed:@"Class"] error:&error]);
    XCTAssertEqual(error.code, OJErrorSuperclassName);
}

- (void)testASubclassOfTheProjectsOwnImportsItsFile {
    NSString *path = [self.project addClassNamed:@"Special" superclassName:@"AppController"
                                        template:[self classTemplateNamed:@"Class"] error:NULL];
    NSString *text = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:NULL];
    XCTAssertTrue([text containsString:@"\n@import \"AppController.j\"\n\n@implementation Special : AppController\n"], @"%@", text);
    NSString *framework = [self.project addClassNamed:@"Panel" superclassName:@"CPPanel"
                                             template:[self classTemplateNamed:@"Window Controller"] error:NULL];
    text = [NSString stringWithContentsOfFile:framework encoding:NSUTF8StringEncoding error:NULL];
    XCTAssertTrue([text containsString:@"@import <AppKit/AppKit.j>\n\n@implementation Panel : CPPanel\n"], @"%@", text);
}

- (void)testATestCaseGoesWithTheProjectsTests {
    NSString *path = [self.project addClassNamed:@"ModelTest" superclassName:nil template:[self classTemplateNamed:@"Test Case"] error:NULL];
    XCTAssertEqualObjects(path, [self.folder stringByAppendingPathComponent:@"Test/ModelTest.j"]);
    XCTAssertTrue([self.project.testFiles containsObject:path]);
    OJSourceFile *file = [[OJSourceFile alloc] initWithText:[NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:NULL]
                                                       path:path];
    XCTAssertEqualObjects(file.testCase.name, @"ModelTest");
    XCTAssertEqualObjects([file.testCase.testMethods valueForKey:@"name"], @[ @"testExample" ]);
    NSString *based = [self.project addClassNamed:@"BasedTest" superclassName:@"AppController"
                                         template:[self classTemplateNamed:@"Test Case"] error:NULL];
    NSString *text = [NSString stringWithContentsOfFile:based encoding:NSUTF8StringEncoding error:NULL];
    XCTAssertTrue([text containsString:@"@import \"../AppController.j\"\n"], @"%@", text);
}

- (void)testTheNodeToolchainsProjectsAreCappsTemplates {
    NSString *tools = [self.folder.stringByDeletingLastPathComponent stringByAppendingPathComponent:@"bin"];
    OJToolchain *toolchain = [[OJNodeToolchain alloc] initWithToolFolders:@[ tools ]];
    XCTAssertEqualObjects([toolchain projectTemplates], @[], @"no capp");
    OJTemplate *application = [OJTemplate projectTemplateNamed:@"Application"];
    XCTAssertNil([toolchain commandMakingProjectAtPath:@"/tmp/New" template:application]);
    XCTAssertEqual(application.kind, OJTemplateKindProject);
    XCTAssertNil([application problemWithProjectName:@"My App 2"]);
    XCTAssertNotNil([application problemWithProjectName:@""]);
    XCTAssertNotNil([application problemWithProjectName:@"a/b"]);
    XCTAssertNotNil([application problemWithProjectName:@".hidden"]);
    XCTAssertTrue(application.summary.length > 0 && [OJTemplate projectTemplateNamed:@"Other"].summary.length > 0);
    XCTAssertEqual([toolchain classTemplates].count, 5u);
#if !defined(_WIN32)
    NSString *capp = [tools stringByAppendingPathComponent:@"capp"];
    OJWrite(@"#!/bin/sh\n[ \"$1 $2\" = \"gen --list-templates\" ] || exit 1\necho Application\necho NibApplication\n", capp);
    [[NSFileManager defaultManager] setAttributes:@{ NSFilePosixPermissions: @0755 } ofItemAtPath:capp error:NULL];
    XCTAssertEqualObjects([[toolchain projectTemplates] valueForKey:@"name"], (@[ @"Application", @"NibApplication" ]));
    NSArray *command = @[ capp, @"gen", @"-t", @"Application", @"/tmp/New" ];
    XCTAssertEqualObjects([toolchain commandMakingProjectAtPath:@"/tmp/New" template:application], command);

    // capp gen as it is: the folder made, ending 0 whether it made one or not
    OJWrite(@"#!/bin/sh\n[ \"$3\" = Application ] || { echo \"no template $3\" >&2; exit 0; }\n"
            @"mkdir \"$4\" && printf '<plist version=\"1.0\"><dict><key>CPBundleName</key><string>New</string></dict></plist>' > \"$4/Info.plist\""
            @" && touch \"$4/Jakefile\"\n", capp);
    [[NSFileManager defaultManager] setAttributes:@{ NSFilePosixPermissions: @0755 } ofItemAtPath:capp error:NULL];
    NSString *made = [self.folder.stringByDeletingLastPathComponent stringByAppendingPathComponent:@"New"];
    NSError *error = nil;
    OJProject *project = [toolchain makeProjectAtPath:made template:application error:&error];
    XCTAssertEqualObjects(project.name, @"New", @"%@", error);
    XCTAssertNil([toolchain makeProjectAtPath:made template:application error:&error]);
    XCTAssertEqual(error.code, OJErrorFileExists);
    XCTAssertEqualObjects(error.localizedDescription, @"New is there already.");
    NSString *other = [made stringByAppendingString:@"2"];
    XCTAssertNil([toolchain makeProjectAtPath:other template:[OJTemplate projectTemplateNamed:@"Other"] error:&error]);
    XCTAssertEqual(error.code, OJErrorTool);
    XCTAssertEqualObjects(error.localizedDescription, @"capp made no project of the template Other.");
    XCTAssertEqualObjects(error.localizedRecoverySuggestion, @"no template Other");
    XCTAssertNil([toolchain makeProjectAtPath:[other stringByAppendingPathComponent:@"In/Side"] template:application error:&error]);
#endif
}

- (void)testATestCaseKeepsItsFolderOutOfTheBuild {
    NSString *jakefile = [self.folder stringByAppendingPathComponent:@"Jakefile"];
    NSString *listed = @"    task.setSources(new FileList(\"**/*.j\").exclude(path.join(\"Build\", \"**\")).exclude(path.join(\"Frameworks\", \"Source\", \"**\")));\n"
                       @"    task.setResources(new FileList(\"Resources/**\"));\n";
    [listed writeToFile:jakefile atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    OJProject *project = [OJProject projectAtURL:[NSURL fileURLWithPath:self.folder]];
    XCTAssertNotNil([project addClassNamed:@"Model" superclassName:nil template:[self classTemplateNamed:@"Class"] error:NULL]);
    XCTAssertEqualObjects([NSString stringWithContentsOfFile:jakefile encoding:NSUTF8StringEncoding error:NULL], listed, @"no test case: as it was");

    NSError *error = nil;
    XCTAssertNotNil([project addClassNamed:@"ModelTest" superclassName:nil template:[self classTemplateNamed:@"Test Case"] error:&error], @"%@", error);
    NSString *kept = @"    task.setSources(new FileList(\"**/*.j\").exclude(path.join(\"Build\", \"**\")).exclude(path.join(\"Frameworks\", \"Source\", \"**\")).exclude(\"Test/**\"));\n"
                     @"    task.setResources(new FileList(\"Resources/**\"));\n";
    XCTAssertEqualObjects([NSString stringWithContentsOfFile:jakefile encoding:NSUTF8StringEncoding error:NULL], kept);
    XCTAssertNotNil([project addClassNamed:@"OtherTest" superclassName:nil template:[self classTemplateNamed:@"Test Case"] error:&error], @"%@", error);
    XCTAssertEqualObjects([NSString stringWithContentsOfFile:jakefile encoding:NSUTF8StringEncoding error:NULL], kept, @"once");
    XCTAssertNil([project jakefileTextBuildingWithoutFolder:@"Test"]);

    [@"task.setSources(new FileList('**/*.j').exclude(FILE.join('Test', '**')));\n" writeToFile:jakefile atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    XCTAssertNil([project jakefileTextBuildingWithoutFolder:@"Test"], @"excluded already");
    [@"task.setSources(sources);\n" writeToFile:jakefile atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    XCTAssertNil([project jakefileTextBuildingWithoutFolder:@"Test"], @"listed another way: left as it is");
}

@end
