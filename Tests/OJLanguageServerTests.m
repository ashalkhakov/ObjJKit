//
//  OJLanguageServerTests.m
//  ObjJKitTests
//
//  objj-lsp as an editor talks to it: requests in, LSP's answers out.
//

#import <XCTest/XCTest.h>
#import <ObjJKit/ObjJKit.h>
#import "OJLanguageServer.h"
#import "OJWorkspace.h"
#import "OJTestSupport.h"

@interface OJLanguageServerTests : XCTestCase
@property (nonatomic, copy) NSString *folder;
@property (nonatomic, strong) OJLanguageServer *server;
@property (nonatomic, copy) NSString *subText;
@property (nonatomic) NSInteger nextID;
@end

@implementation OJLanguageServerTests

- (NSString *)path:(NSString *)name {
    return [self.folder stringByAppendingPathComponent:name];
}

- (NSString *)uri:(NSString *)name {
    return [OJWorkspace URIOfPath:[self path:name]];
}

- (id)request:(NSString *)method params:(NSDictionary *)params {
    NSDictionary *response = [self.server.connection replyToMessage:@{ @"jsonrpc": @"2.0", @"id": @(++_nextID), @"method": method,
                                                                         @"params": params }];
    return response[@"result"] ?: response[@"error"];
}

- (void)notify:(NSString *)method params:(NSDictionary *)params {
    [self.server.connection replyToMessage:@{ @"jsonrpc": @"2.0", @"method": method, @"params": params }];
}

- (void)open:(NSString *)name text:(NSString *)text {
    [self notify:@"textDocument/didOpen" params:@{ @"textDocument": @{ @"uri": [self uri:name], @"languageId": @"objective-j",
                                                                       @"version": @1, @"text": text } }];
}

/// A request's params at the first @a marker of @a text (@a offset into it), in the document @a name.
- (NSDictionary *)at:(NSString *)marker plus:(NSUInteger)offset in:(NSString *)text of:(NSString *)name {
    NSUInteger index = [text rangeOfString:marker].location + offset;
    NSString *before = [text substringToIndex:index];
    NSArray<NSString *> *lines = [before componentsSeparatedByString:@"\n"];
    return @{ @"textDocument": @{ @"uri": [self uri:name] },
              @"position": @{ @"line": @(lines.count - 1), @"character": @(lines.lastObject.length) } };
}

- (void)setUp {
    [super setUp];
    self.folder = OJCopyOfFixtureProject(@"Hello");
    [[NSFileManager defaultManager] removeItemAtPath:[self path:@"Frameworks"] error:NULL];
    OJWrite(OJSmallAppKit(), [self path:@"Frameworks/AppKit/Browser.environment/AppKit.sj"]);
    self.subText = @"@import \"AppController.j\"\n@import <AppKit/CPView.j>\n\n"
        @"// A controller that counts.\n@implementation Sub : AppController\n{\n    int _count;\n}\n\n"
        @"- (void)applicationDidFinishLaunching:(CPNotification)aNotification\n{\n"
        @"    [super applicationDidFinishLaunching:aNotification];\n    var view = [[CPView alloc] init];\n"
        @"    [view setFrame:nil display:YES];\n    _count = 1;\n    [self runWith:view times:_count];\n}\n\n"
        @"// Runs it.\n- (void)runWith:(CPView)aView times:(int)times\n{\n    var view = aView;\n}\n\n@end\n";
    OJWrite(self.subText, [self path:@"Sub.j"]);
    self.server = [[OJLanguageServer alloc] init];
    NSDictionary *result = [self request:@"initialize" params:@{ @"rootUri": [OJWorkspace URIOfPath:self.folder], @"capabilities": @{} }];
    XCTAssertEqualObjects([result valueForKeyPath:@"capabilities.renameProvider.prepareProvider"], @YES);
    XCTAssertEqualObjects([result valueForKeyPath:@"capabilities.definitionProvider"], @YES);
    [self open:@"Sub.j" text:self.subText];
}

- (void)tearDown {
    [[NSFileManager defaultManager] removeItemAtPath:self.folder.stringByDeletingLastPathComponent error:NULL];
    [super tearDown];
}

- (NSArray<NSString *> *)labelsCompleting:(NSString *)typed {
    // typed where the first method's body begins
    NSString *text = [self.subText stringByReplacingOccurrencesOfString:@"    _count = 1;\n"
                                                             withString:[NSString stringWithFormat:@"    %@\n", typed]];
    [self notify:@"textDocument/didChange" params:@{ @"textDocument": @{ @"uri": [self uri:@"Sub.j"], @"version": @2 },
                                                     @"contentChanges": @[ @{ @"text": text } ] }];
    NSDictionary *result = [self request:@"textDocument/completion" params:[self at:typed plus:typed.length in:text of:@"Sub.j"]];
    return [result[@"items"] valueForKey:@"label"];
}

- (void)testCompletionOfAMessageIsTheReceiversMethods {
    NSArray *ofSelf = [self labelsCompleting:@"[self "];
    XCTAssertTrue([ofSelf containsObject:@"runWith:times:"], @"%@", ofSelf);
    XCTAssertTrue([ofSelf containsObject:@"applicationDidFinishLaunching:"]);
    XCTAssertTrue([ofSelf containsObject:@"viewValue"], @"a framework's category of CPObject");
    XCTAssertFalse([ofSelf containsObject:@"setFrame:display:"], @"another class's");
    XCTAssertEqualObjects([self labelsCompleting:@"[self run"], @[ @"runWith:times:" ]);
    NSArray *ofClass = [self labelsCompleting:@"[CPView "];
    XCTAssertEqualObjects(ofClass, @[ @"keyPathsForValuesAffectingFrame" ], @"the class's own side");
    NSArray *ofVariable = [self labelsCompleting:@"[view setF"];
    XCTAssertEqualObjects(ofVariable, @[ @"setFrame:display:" ], @"nothing says its class: every class's");
    XCTAssertEqualObjects([self labelsCompleting:@"[[CPView alloc] fr"], @[ @"frame" ]);
}

- (void)testCompletionGoesOnWithASelectorsNextPart {
    NSString *typed = @"[self runWith:view ti";
    NSString *text = [self.subText stringByReplacingOccurrencesOfString:@"    _count = 1;\n" withString:[NSString stringWithFormat:@"    %@\n", typed]];
    [self notify:@"textDocument/didChange" params:@{ @"textDocument": @{ @"uri": [self uri:@"Sub.j"], @"version": @2 },
                                                     @"contentChanges": @[ @{ @"text": text } ] }];
    NSArray *items = [self request:@"textDocument/completion" params:[self at:typed plus:typed.length in:text of:@"Sub.j"]][@"items"];
    XCTAssertEqual(items.count, 1u);
    XCTAssertEqualObjects(items.firstObject[@"label"], @"runWith:times:");
    XCTAssertEqualObjects(items.firstObject[@"insertText"], @"times:times");
    XCTAssertNil(items.firstObject[@"insertTextFormat"], @"the editor did not say it takes snippets");
    XCTAssertEqualObjects([self labelsCompleting:@"[self runWith:vi"], @[ @"view" ], @"an argument is a name");
}

- (void)testCompletionOfNamesAndImports {
    NSArray *names = [self labelsCompleting:@"var x = CPV"];
    XCTAssertEqualObjects(names, (@[ @"CPViewAutoresizing", @"CPViewDelegate", @"CPView" ]));
    XCTAssertEqualObjects([self labelsCompleting:@"_co"], @[ @"_count" ]);
    XCTAssertEqualObjects([self labelsCompleting:@"aNot"], @[ @"aNotification" ]);
    XCTAssertEqualObjects([self labelsCompleting:@"@import <"], @[ @"AppKit" ]);
    XCTAssertEqualObjects([self labelsCompleting:@"@import <AppKit/"], (@[ @"CPResponder.j", @"CPView.j" ]));
    NSArray *local = [self labelsCompleting:@"@import \""];
    XCTAssertTrue([local containsObject:@"AppController.j"] && [local containsObject:@"Test/HelloTest.j"], @"%@", local);
}

- (void)testDefinitionGoesToWhereItIsDeclared {
    NSArray *super_ = [self request:@"textDocument/definition" params:[self at:@"[super applicationDid" plus:10 in:self.subText of:@"Sub.j"]];
    XCTAssertEqual(super_.count, 1u);
    XCTAssertEqualObjects(super_.firstObject[@"uri"], [self uri:@"AppController.j"]);
    XCTAssertEqualObjects([super_.firstObject valueForKeyPath:@"range.start.line"], @4);
    NSArray *own = [self request:@"textDocument/definition" params:[self at:@"times:_count" plus:2 in:self.subText of:@"Sub.j"]];
    XCTAssertEqualObjects(own.firstObject[@"uri"], [self uri:@"Sub.j"]);
    XCTAssertEqualObjects([own.firstObject valueForKeyPath:@"range.start.line"], @19);
    NSArray *variable = [self request:@"textDocument/definition" params:[self at:@"[view setFrame" plus:2 in:self.subText of:@"Sub.j"]];
    XCTAssertEqualObjects([variable.firstObject valueForKeyPath:@"range.start.line"], @12);
    NSArray *ivar = [self request:@"textDocument/definition" params:[self at:@"_count = 1" plus:1 in:self.subText of:@"Sub.j"]];
    XCTAssertEqualObjects([ivar.firstObject valueForKeyPath:@"range.start.line"], @6);
    NSArray *import = [self request:@"textDocument/definition" params:[self at:@"\"AppController.j\"" plus:3 in:self.subText of:@"Sub.j"]];
    XCTAssertEqualObjects(import.firstObject[@"uri"], [self uri:@"AppController.j"]);
    NSArray *frameworks = [self request:@"textDocument/definition" params:[self at:@"setFrame:nil" plus:2 in:self.subText of:@"Sub.j"]];
    XCTAssertEqualObjects(frameworks, @[], @"a compiled framework's has no source");
}

- (void)testHoverSaysWhatItIs {
    NSDictionary *framework = [self request:@"textDocument/hover" params:[self at:@"setFrame:nil" plus:2 in:self.subText of:@"Sub.j"]];
    NSString *said = [framework valueForKeyPath:@"contents.value"];
    XCTAssertTrue([said containsString:@"- (void)setFrame:(CGRect)aFrame display:(BOOL)shouldDisplay"], @"%@", said);
    XCTAssertTrue([said containsString:@"<AppKit/CPView.j>"], @"%@", said);
    NSDictionary *own = [self request:@"textDocument/hover" params:[self at:@"[self runWith" plus:8 in:self.subText of:@"Sub.j"]];
    said = [own valueForKeyPath:@"contents.value"];
    XCTAssertTrue([said containsString:@"- (void)runWith:(CPView)aView times:(int)times"] && [said containsString:@"Runs it."], @"%@", said);
    XCTAssertTrue([said containsString:@"@implementation Sub : AppController"], @"%@", said);
    XCTAssertEqualObjects([self request:@"textDocument/hover" params:[self at:@"{\n    int" plus:0 in:self.subText of:@"Sub.j"]], [NSNull null]);
}

- (void)testReferencesAreEveryUse {
    NSDictionary *params = [[self at:@"[super applicationDid" plus:10 in:self.subText of:@"Sub.j"] mutableCopy];
    [(NSMutableDictionary *)params setObject:@{ @"includeDeclaration": @YES } forKey:@"context"];
    NSArray *all = [self request:@"textDocument/references" params:params];
    XCTAssertEqual(all.count, 3u);
    [(NSMutableDictionary *)params setObject:@{ @"includeDeclaration": @NO } forKey:@"context"];
    XCTAssertEqual([[self request:@"textDocument/references" params:params] count], 1u);
    NSArray *variable = [self request:@"textDocument/references" params:[self at:@"[view setFrame" plus:2 in:self.subText of:@"Sub.j"]];
    XCTAssertEqual(variable.count, 3u, @"the first method's view: declared, sent to, passed; not the second method's");
}

- (void)testRenamingASelectorRenamesItsParts {
    NSDictionary *at = [self at:@"[self runWith" plus:8 in:self.subText of:@"Sub.j"];
    NSDictionary *prepared = [self request:@"textDocument/prepareRename" params:at];
    XCTAssertEqualObjects(prepared[@"placeholder"], @"runWith:times:");
    NSMutableDictionary *params = [at mutableCopy];
    params[@"newName"] = @"startWith:count:";
    NSArray *edits = [self request:@"textDocument/rename" params:params][@"changes"][[self uri:@"Sub.j"]];
    XCTAssertEqualObjects([edits valueForKey:@"newText"], (@[ @"startWith", @"count", @"startWith", @"count" ]));
    params[@"newName"] = @"start:";
    XCTAssertNotNil([self request:@"textDocument/rename" params:params][@"message"], @"two parts, one given");
    params[@"newName"] = @"start";
    XCTAssertNotNil([self request:@"textDocument/rename" params:params][@"message"]);
}

- (void)testRenamingKeepsToWhatIsTheProjects {
    NSDictionary *framework = [self request:@"textDocument/prepareRename" params:[self at:@"setFrame:nil" plus:2 in:self.subText of:@"Sub.j"]];
    XCTAssertEqualObjects(framework[@"message"], @"setFrame:display: is AppKit's.");
    NSMutableDictionary *variable = [[self at:@"[view setFrame" plus:2 in:self.subText of:@"Sub.j"] mutableCopy];
    variable[@"newName"] = @"panel";
    NSArray *edits = [self request:@"textDocument/rename" params:variable][@"changes"][[self uri:@"Sub.j"]];
    XCTAssertEqual(edits.count, 3u, @"the method's own, not the other method's view");
    NSMutableDictionary *ivar = [[self at:@"_count = 1" plus:1 in:self.subText of:@"Sub.j"] mutableCopy];
    ivar[@"newName"] = @"_total";
    edits = [self request:@"textDocument/rename" params:ivar][@"changes"][[self uri:@"Sub.j"]];
    XCTAssertEqual(edits.count, 3u, @"declared, set, passed");
    NSMutableDictionary *class = [[self at:@"Sub : AppController" plus:8 in:self.subText of:@"Sub.j"] mutableCopy];
    class[@"newName"] = @"MainController";
    NSDictionary *changes = [self request:@"textDocument/rename" params:class][@"changes"];
    XCTAssertEqual([changes[[self uri:@"Sub.j"]] count], 1u);
    XCTAssertEqual([changes[[self uri:@"AppController.j"]] count], 1u);
    class[@"newName"] = @"9lives";
    XCTAssertNotNil([self request:@"textDocument/rename" params:class][@"message"]);
}

- (void)testSymbolsOfAFileAndOfTheWorkspace {
    NSArray *symbols = [self request:@"textDocument/documentSymbol" params:@{ @"textDocument": @{ @"uri": [self uri:@"Sub.j"] } }];
    XCTAssertEqualObjects([symbols valueForKey:@"name"], @[ @"Sub" ]);
    XCTAssertEqualObjects([symbols.firstObject[@"children"] valueForKey:@"name"],
                          (@[ @"_count", @"-applicationDidFinishLaunching:", @"-runWith:times:" ]));
    NSArray *found = [self request:@"workspace/symbol" params:@{ @"query": @"runw" }];
    XCTAssertEqualObjects([found valueForKey:@"name"], @[ @"-runWith:times:" ]);
    XCTAssertEqualObjects(found.firstObject[@"containerName"], @"Sub");
    XCTAssertEqual([[self request:@"workspace/symbol" params:@{ @"query": @"CPView" }] count], 0u, @"a framework's has no place to go to");
}

- (void)testDiagnosticsAreWhatTheIndexCanSay {
    // the frameworks' classes are known once Foundation's are read
    OJWrite(OJStaticFile(@[ @"CPObject.j", @"{var the_class = objj_allocateClassPair(Nil, \"CPObject\"),\nmeta_class = the_class.isa;"
                            @"objj_registerClassPair(the_class);\n}\n" ]),
            [self path:@"Frameworks/Foundation/Browser.environment/Foundation.sj"]);
    self.server = [[OJLanguageServer alloc] init];
    [self request:@"initialize" params:@{ @"rootUri": [OJWorkspace URIOfPath:self.folder], @"capabilities": @{} }];
    NSString *log = [self.folder.stringByDeletingLastPathComponent stringByAppendingPathComponent:@"out"];
    FILE *output = fopen(log.fileSystemRepresentation, "w+b");
    self.server.connection.output = output;
    NSString *text = @"@import \"Missing.j\"\n@import <AppKit/CPNone.j>\n@import <AppKit/CPView.j>\n@import <Other/Thing.j>\n\n"
                     @"@implementation Lost : NoSuchClass\n@end\n\n@implementation Fine : CPView\n@end\n";
    [self open:@"Lost.j" text:text];
    self.server.connection.output = NULL;
    rewind(output);
    NSData *body = [UDJSONRPCConnection readMessageFromFile:output];
    fclose(output);
    NSDictionary *message = [NSJSONSerialization JSONObjectWithData:body options:0 error:NULL];
    XCTAssertEqualObjects(message[@"method"], @"textDocument/publishDiagnostics");
    NSArray *diagnostics = message[@"params"][@"diagnostics"];
    NSArray *expected = @[ @"No file \"Missing.j\"", @"AppKit has no file \"CPNone.j\"", @"No class \"NoSuchClass\"" ];
    XCTAssertEqualObjects([diagnostics valueForKey:@"message"], expected);
    XCTAssertEqualObjects([diagnostics[2] valueForKeyPath:@"range.start.line"], @5);
    XCTAssertEqualObjects([diagnostics[2] valueForKeyPath:@"range.start.character"], @23);
}

- (void)testATestCasesSuperclassIsTheTestLibrarys {
    OJWrite(OJStaticFile(@[ @"CPObject.j", @"{var the_class = objj_allocateClassPair(Nil, \"CPObject\"),\nmeta_class = the_class.isa;"
                            @"objj_registerClassPair(the_class);\n}\n" ]),
            [self path:@"Frameworks/Foundation/Browser.environment/Foundation.sj"]);
    NSString *library = [self.folder.stringByDeletingLastPathComponent stringByAppendingPathComponent:@"OJUnit"];
    OJWrite(@"@implementation OJTestCase : CPObject\n- (void)assertTrue:(BOOL)aCondition\n{\n}\n@end\n", [library stringByAppendingPathComponent:@"OJTestCase.j"]);
    self.server = [[OJLanguageServer alloc] init];
    [self request:@"initialize" params:@{ @"rootUri": [OJWorkspace URIOfPath:self.folder], @"capabilities": @{} }];
    self.server.workspace.index.libraryFolders = @[ library ];
    NSString *text = @"@implementation NewTest : OJTestCase\n- (void)testIt\n{\n    [self assertTrue:YES];\n}\n@end\n";
    [self open:@"Test/NewTest.j" text:text];
    XCTAssertEqualObjects([[self.server.workspace diagnosticsOfDocument:[self uri:@"Test/NewTest.j"]] valueForKey:@"message"], @[]);

    NSArray *locations = [self request:@"textDocument/definition" params:[self at:@"OJTestCase" plus:2 in:text of:@"Test/NewTest.j"]];
    XCTAssertEqualObjects([locations valueForKey:@"uri"], @[ [OJWorkspace URIOfPath:[library stringByAppendingPathComponent:@"OJTestCase.j"]] ]);
    NSDictionary *refused = [self request:@"textDocument/rename" params:({
        NSMutableDictionary *params = [[self at:@"assertTrue" plus:2 in:text of:@"Test/NewTest.j"] mutableCopy];
        params[@"newName"] = @"assertYes";
        params;
    })];
    XCTAssertEqualObjects(refused[@"message"], @"assertTrue: is OJUnit's.");
}

@end
