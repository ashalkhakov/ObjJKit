//
//  OJUCommandsTests.m
//  ObjectiveJTests
//
//  The extension's commands in File › New's menus and their dialogs: the
//  commands declared and registered, the XIBs load connected, and what is
//  typed makes a project's class or says why not.
//

#import <XCTest/XCTest.h>
#import <UDCodeKit/UDCodeKit.h>
#import <ObjJKit/ObjJKit.h>
#import <objc/runtime.h>
#import "OJUExtension.h"
#import "OJUCommands.h"
#import "OJUNewClassDialog.h"
#import "OJUNewProjectDialog.h"

/// A window as the commands ask one: its project.
@interface OJUTestWorkbench : NSObject
@property (nonatomic, strong, nullable) UDProject *project;
@end

@implementation OJUTestWorkbench
- (NSWindow *)window { return nil; }
@end

@interface OJUCommandsTests : XCTestCase
@property (nonatomic, copy) NSString *folder;
@property (nonatomic, strong) OJUTestWorkbench *workbench;
@end

@implementation OJUCommandsTests

- (void)write:(NSString *)text to:(NSString *)name {
    NSString *path = [self.folder stringByAppendingPathComponent:name];
    [[NSFileManager defaultManager] createDirectoryAtPath:path.stringByDeletingLastPathComponent
                              withIntermediateDirectories:YES attributes:nil error:NULL];
    [text writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:NULL];
}

- (void)setUp {
    [super setUp];
    [NSApplication sharedApplication];
    self.folder = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSUUID UUID].UUIDString];
    [self write:@"<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<plist version=\"1.0\"><dict><key>CPBundleName</key><string>Hello</string></dict></plist>" to:@"Info.plist"];
    [self write:@"" to:@"Jakefile"];
    [self write:@"@implementation AppController : CPObject\n@end\n" to:@"AppController.j"];
    self.workbench = [[OJUTestWorkbench alloc] init];
    self.workbench.project = [[UDProject alloc] initWithFolderURL:[NSURL fileURLWithPath:self.folder]];
}

- (void)tearDown {
    [[NSFileManager defaultManager] removeItemAtPath:self.folder error:NULL];
    [super tearDown];
}

- (void)type:(NSString *)text into:(NSTextField *)field {
    field.stringValue = text;
    [(id)field.delegate controlTextDidChange:[NSNotification notificationWithName:NSControlTextDidChangeNotification object:field]];
}

/// New Cappuccino Project… in File › New › Project…'s menu, New Cappuccino
/// Class… in File from Template…'s, as LanguageInfo.plist declares them;
/// their handlers registered as the extension loads.
- (void)testTheCommandsAreInFileNewsMenus {
    NSString *path = [[NSBundle bundleForClass:[OJUCommandsTests class]] pathForResource:@"LanguageInfo" ofType:@"plist"];
    NSDictionary *contributes = [NSDictionary dictionaryWithContentsOfFile:path][@"contributes"];
    XCTAssertNotNil(contributes, @"%@", path);
    UDCommandRegistry *commands = [[UDCommandRegistry alloc] init];
    [commands addContributions:contributes source:@"Objective-J"];
    NSArray<UDMenuEntry *> *projects = [commands entriesOfMenu:UDMenuNewProject], *files = [commands entriesOfMenu:UDMenuNewFile];
    XCTAssertEqualObjects([projects valueForKey:@"command"], @[ OJUNewProjectCommand ]);
    XCTAssertEqualObjects([projects valueForKey:@"title"], @[ @"Cappuccino Project…" ]);
    XCTAssertEqualObjects([files valueForKey:@"command"], @[ OJUNewClassCommand ]);
    XCTAssertEqualObjects([files valueForKey:@"title"], @[ @"Cappuccino Class…" ]);
    XCTAssertEqualObjects([[projects arrayByAddingObjectsFromArray:files] valueForKey:@"group"], (@[ @"Cappuccino", @"Cappuccino" ]));

    [[[OJUExtension alloc] init] extensionDidLoad:[NSBundle bundleForClass:[OJUCommandsTests class]]];
    XCTAssertTrue([[UDCommandRegistry sharedRegistry] hasCommand:OJUNewProjectCommand]);
    XCTAssertTrue([[UDCommandRegistry sharedRegistry] hasCommand:OJUNewClassCommand]);
}

- (void)testANewClassIsAFileOfTheProject {
    OJProject *project = [OJProject projectAtURL:[NSURL fileURLWithPath:self.folder]];
    OJUNewClassDialog *dialog = [[OJUNewClassDialog alloc] initWithProject:project templates:[OJTemplate classTemplates]];
    XCTAssertNotNil(dialog.window, @"OJUNewClass.xib");
    for (id outlet in @[ @"templatePopUp", @"summaryField", @"nameField", @"nameProblemField", @"superclassField", @"superclassProblemField", @"createButton" ]) {
        XCTAssertNotNil([dialog valueForKey:outlet], @"%@", outlet);
    }
    XCTAssertEqualObjects(dialog.templatePopUp.itemTitles, (@[ @"Class", @"View", @"View Controller", @"Window Controller", @"Test Case" ]));
    XCTAssertEqualObjects(dialog.summaryField.stringValue, @"A class of Foundation's CPObject.");
    XCTAssertEqualObjects([dialog.superclassField.cell placeholderString], @"CPObject");
    XCTAssertFalse([dialog.createButton isEnabled], @"no name yet");
    XCTAssertEqualObjects(dialog.nameProblemField.stringValue, @"");

    [self type:@"2nd" into:dialog.nameField];
    XCTAssertFalse([dialog.createButton isEnabled]);
    XCTAssertTrue(dialog.nameProblemField.stringValue.length > 0);
    XCTAssertEqualObjects(dialog.superclassProblemField.stringValue, @"");
    [self type:@"Model" into:dialog.nameField];
    XCTAssertTrue([dialog.createButton isEnabled]);
    XCTAssertEqualObjects(dialog.nameProblemField.stringValue, @"");
    [self type:@"App Controller" into:dialog.superclassField];
    XCTAssertFalse([dialog.createButton isEnabled]);
    XCTAssertEqualObjects(dialog.nameProblemField.stringValue, @"");
    XCTAssertTrue(dialog.superclassProblemField.stringValue.length > 0, @"under the field it is about");
    [self type:@"" into:dialog.superclassField];
    XCTAssertTrue([dialog.createButton isEnabled]);
    XCTAssertEqualObjects(dialog.superclassProblemField.stringValue, @"");
    [dialog.templatePopUp selectItemAtIndex:4];
    [dialog templateChanged:dialog.templatePopUp];
    XCTAssertEqualObjects([dialog.superclassField.cell placeholderString], @"OJTestCase");
    XCTAssertFalse([dialog.createButton isEnabled], @"a test case's name ends in Test");
    [dialog.templatePopUp selectItemAtIndex:0];
    [dialog templateChanged:dialog.templatePopUp];

    dialog.superclassField.stringValue = @"AppController";
    [dialog create:nil];
    NSString *made = [self.folder stringByAppendingPathComponent:@"Model.j"];
    XCTAssertEqualObjects(dialog.madeFile, made);
    NSString *text = [NSString stringWithContentsOfFile:made encoding:NSUTF8StringEncoding error:NULL];
    XCTAssertTrue([text containsString:@"@import \"AppController.j\"\n\n@implementation Model : AppController\n"], @"%@", text);

    OJUNewClassDialog *again = [[OJUNewClassDialog alloc] initWithProject:project templates:[OJTemplate classTemplates]];
    XCTAssertNotNil(again.window);
    [self type:@"Model" into:again.nameField];
    [again create:nil];
    XCTAssertNil(again.madeFile);
    XCTAssertEqualObjects(again.nameProblemField.stringValue, @"Model.j is there already.");
}

- (void)testANewProjectIsWhatTheToolchainMakes {
    NSString *tools = [self.folder stringByAppendingPathComponent:@"bin"];
    OJToolchain *toolchain = [[OJNodeToolchain alloc] initWithToolFolders:@[ tools ]];
    OJUNewProjectDialog *none = [[OJUNewProjectDialog alloc] initWithToolchain:toolchain location:self.folder];
    XCTAssertNotNil(none.window, @"OJUNewProject.xib");
    for (id outlet in @[ @"templatePopUp", @"summaryField", @"templateProblemField", @"nameField", @"nameProblemField", @"locationField", @"problemField", @"createButton" ]) {
        XCTAssertNotNil([none valueForKey:outlet], @"%@", outlet);
    }
    XCTAssertEqualObjects(none.locationField.stringValue, self.folder);
    XCTAssertFalse([none.createButton isEnabled]);
    XCTAssertEqualObjects(none.templateProblemField.stringValue, @"Cappuccino 1 (Node) has no templates.");
#if !defined(_WIN32)
    // capp as it is: its templates listed, a project's folder made
    NSString *capp = [tools stringByAppendingPathComponent:@"capp"];
    [self write:@"#!/bin/sh\nif [ \"$2\" = --list-templates ]; then echo Application; echo NibApplication; exit 0; fi\n"
                @"[ \"$3\" = Application ] || { echo \"no template $3\"; exit 0; }\n"
                @"mkdir \"$4\" && printf '<?xml version=\"1.0\" encoding=\"UTF-8\"?>\\n<plist version=\"1.0\"><dict><key>CPBundleName</key><string>New</string></dict></plist>' > \"$4/Info.plist\""
                @" && touch \"$4/Jakefile\"\n" to:@"bin/capp"];
    [[NSFileManager defaultManager] setAttributes:@{ NSFilePosixPermissions: @0755 } ofItemAtPath:capp error:NULL];
    OJUNewProjectDialog *dialog = [[OJUNewProjectDialog alloc] initWithToolchain:toolchain location:self.folder];
    XCTAssertNotNil(dialog.window);
    XCTAssertEqualObjects(dialog.templatePopUp.itemTitles, (@[ @"Application", @"NibApplication" ]));
    // one template: shown but not to be changed
    OJUNewProjectDialog *one = [[OJUNewProjectDialog alloc] initWithToolchain:toolchain templates:@[ [toolchain projectTemplates][1] ] location:self.folder];
    XCTAssertNotNil(one.window);
    XCTAssertEqualObjects(one.templatePopUp.itemTitles, @[ @"NibApplication" ]);
    XCTAssertFalse([one.templatePopUp isEnabled]);
    XCTAssertTrue(dialog.summaryField.stringValue.length > 0);
    XCTAssertFalse([dialog.createButton isEnabled], @"no name yet");
    [self type:@"a/b" into:dialog.nameField];
    XCTAssertFalse([dialog.createButton isEnabled]);
    XCTAssertTrue(dialog.nameProblemField.stringValue.length > 0);
    XCTAssertEqualObjects(dialog.templateProblemField.stringValue, @"");
    [self type:@"New" into:dialog.nameField];
    XCTAssertTrue([dialog.createButton isEnabled]);
    XCTAssertEqualObjects(dialog.nameProblemField.stringValue, @"");

    [dialog.templatePopUp selectItemAtIndex:1];
    [dialog templateChanged:dialog.templatePopUp];
    [dialog create:nil];
    XCTAssertNil(dialog.madeProject);
    XCTAssertEqualObjects(dialog.problemField.stringValue, @"capp made no project of the template NibApplication.\nno template NibApplication");
    [dialog.templatePopUp selectItemAtIndex:0];
    [dialog templateChanged:dialog.templatePopUp];
    [dialog create:nil];
    XCTAssertEqualObjects(dialog.madeProject.folderURL.path, [self.folder stringByAppendingPathComponent:@"New"]);
    XCTAssertEqualObjects(dialog.madeProject.name, @"New");
#endif
}

@end
