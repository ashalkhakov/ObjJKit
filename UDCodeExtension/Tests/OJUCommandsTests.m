//
//  OJUCommandsTests.m
//  ObjectiveJTests
//
//  The extension's commands and their dialogs: the XIBs load connected, and
//  what is typed makes a project's class or says why not.
//

#import <XCTest/XCTest.h>
#import <UDCodeKit/UDCodeKit.h>
#import <ObjJKit/ObjJKit.h>
#import <objc/runtime.h>
#import "OJUExtension.h"
#import "OJUCommands.h"
#import "OJUNewClassDialog.h"
#import "OJUNewProjectDialog.h"

/// A window as the commands ask one: its project, and what it was told to show.
@interface OJUTestWorkbench : NSObject
@property (nonatomic, strong, nullable) UDProject *project;
@property (nonatomic, strong) NSMutableArray<NSURL *> *shown;
@end

@implementation OJUTestWorkbench
- (NSWindow *)window { return nil; }
- (void)showURL:(NSURL *)url { [self.shown addObject:url]; }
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
    self.workbench.shown = [NSMutableArray array];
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

- (void)testTheMenusItemsAreTheCommands {
    OJUExtension *extension = [[OJUExtension alloc] init];
    NSArray<NSMenuItem *> *items = [extension editorMenuItemsForWorkbench:(id<UDWorkbench>)self.workbench];
    XCTAssertEqualObjects([items valueForKey:@"title"], (@[ @"New Cappuccino Project…", @"New Objective-J Class…" ]));
    XCTAssertTrue([items.firstObject.target isKindOfClass:[OJUCommands class]]);
    XCTAssertTrue(sel_isEqual(items[0].action, @selector(newProject:)) && sel_isEqual(items[1].action, @selector(newClass:)));
    XCTAssertEqual(items[1].target, items[0].target);
    XCTAssertEqual([extension editorMenuItemsForWorkbench:(id<UDWorkbench>)self.workbench].firstObject, items.firstObject, @"a window's, once");
    OJUCommands *commands = items[1].target;
    XCTAssertTrue([commands validateMenuItem:items[1]], @"a class, in a Cappuccino project");
    [[NSFileManager defaultManager] removeItemAtPath:[self.folder stringByAppendingPathComponent:@"Info.plist"] error:NULL];
    XCTAssertFalse([commands validateMenuItem:items[1]], @"and in no other folder");
    self.workbench.project = nil;
    XCTAssertFalse([commands validateMenuItem:items[1]]);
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
