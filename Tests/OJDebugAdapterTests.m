//
//  OJDebugAdapterTests.m
//  ObjJKitTests
//
//  objj-dap: a script's source map, the browsers found, and a session
//  with a real browser where one (and node) is installed: of a folder it
//  serves, and of a page a server of the project's settings serves, its
//  URLs mapped back to the project's files.
//

#import <XCTest/XCTest.h>
#import <ObjJKit/ObjJKit.h>
#import <LSPServerKit/LSPServerKit.h>
#import "OJBrowser.h"
#import "OJDebugAdapter.h"
#import "OJSourceFiles.h"
#import "OJSourceMap.h"
#import "OJWebSocket.h"
#import "OJTestSupport.h"

@interface OJDebugAdapterTests : XCTestCase
@property (nonatomic, copy) NSString *folder;
@property (nonatomic, strong) OJDebugAdapter *adapter;
@property (nonatomic) dispatch_queue_t queue;
@property (nonatomic) FILE *written, *read;
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *messages;
@property (nonatomic) NSInteger seq;
@end

@implementation OJDebugAdapterTests

- (void)setUp {
    [super setUp];
    self.folder = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSUUID UUID].UUIDString];
    [[NSFileManager defaultManager] createDirectoryAtPath:self.folder withIntermediateDirectories:YES attributes:nil error:NULL];
    self.messages = [NSMutableArray array];
}

- (void)tearDown {
    if (self.adapter) {
        OJDebugAdapter *adapter = self.adapter;
        dispatch_sync(self.queue, ^{ [adapter end]; });
    }
    if (self.written) fclose(self.written);
    if (self.read) fclose(self.read);
    [[NSFileManager defaultManager] removeItemAtPath:self.folder error:NULL];
    [super tearDown];
}

// MARK: The source map

- (void)testASourceMapSaysWhereALineIsAndBack {
    // the first lines of a compiled AppController.j's map
    NSDictionary *map = @{ @"version": @3, @"sources": @[ @"AppController.j" ], @"names": @[], @"file": @"AppController.js",
                           @"sourceRoot": @"http://127.0.0.1:8000/",
                           @"mappings": @";;AAQA,kB,8BACA,kB,sBAEA;AAAA;AAAA,2B;6BAIA" };
    NSString *json = [[NSJSONSerialization dataWithJSONObject:map options:0 error:NULL] base64EncodedStringWithOptions:0];
    OJSourceMap *read = [OJSourceMap sourceMapOfURL:[@"data:application/json;charset=utf-8;base64," stringByAppendingString:json]
                                          scriptURL:@"http://127.0.0.1:8000/AppController.js"];
    NSString *source = @"http://127.0.0.1:8000/AppController.j";
    XCTAssertEqualObjects(read.sources, @[ source ]);
    NSUInteger line = 0, column = 0, sourceLine = 0;
    XCTAssertTrue([read getLine:&line column:&column sourceLine:&sourceLine forSource:source line:8]);
    XCTAssertTrue(line == 2 && column == 0 && sourceLine == 8, @"%lu %lu %lu", (unsigned long)line, (unsigned long)column, (unsigned long)sourceLine);
    XCTAssertTrue([read getLine:&line column:&column sourceLine:&sourceLine forSource:source line:9]);
    XCTAssertTrue(line == 2 && column == 48 && sourceLine == 9, @"%lu %lu %lu", (unsigned long)line, (unsigned long)column, (unsigned long)sourceLine);
    XCTAssertTrue([read getLine:&line column:&column sourceLine:&sourceLine forSource:source line:10], @"its next line that has any");
    XCTAssertTrue(line == 2 && column == 88 && sourceLine == 11, @"%lu %lu %lu", (unsigned long)line, (unsigned long)column, (unsigned long)sourceLine);
    XCTAssertTrue([read getLine:&line column:&column sourceLine:&sourceLine forSource:source line:12]);
    XCTAssertTrue(line == 5 && column == 29 && sourceLine == 15, @"%lu %lu %lu", (unsigned long)line, (unsigned long)column, (unsigned long)sourceLine);
    XCTAssertFalse([read getLine:&line column:&column sourceLine:&sourceLine forSource:source line:16]);
    XCTAssertFalse([read getLine:&line column:&column sourceLine:&sourceLine forSource:@"http://127.0.0.1:8000/Other.j" line:0]);

    NSString *found = nil;
    XCTAssertTrue([read getSource:&found line:&line column:&column forLine:2 column:50]);
    XCTAssertTrue([found isEqualToString:source] && line == 9, @"%@ %lu", found, (unsigned long)line);
    XCTAssertTrue([read getSource:&found line:&line column:&column forLine:2 column:200]);
    XCTAssertEqual(line, 11u);
    XCTAssertTrue([read getSource:&found line:&line column:&column forLine:3 column:5]);
    XCTAssertEqual(line, 11u);
    XCTAssertFalse([read getSource:&found line:&line column:&column forLine:0 column:0], @"the function's own first lines are no source's");
    XCTAssertNil([OJSourceMap sourceMapOfURL:@"App.js.map" scriptURL:@"http://127.0.0.1:8000/App.js"], @"only one carried in the URL");
    XCTAssertNil([OJSourceMap sourceMapOfURL:@"data:application/json;base64,bm90IGpzb24=" scriptURL:@"http://127.0.0.1:8000/App.js"]);
}

// MARK: The sources' files

- (OJSourceMap *)mapOfSources:(NSArray<NSString *> *)sources contents:(NSArray *)contents root:(NSString *)root script:(NSString *)scriptURL {
    return [[OJSourceMap alloc] initWithJSON:@{ @"version": @3, @"sources": sources, @"sourcesContent": contents, @"names": @[],
                                                @"sourceRoot": root, @"mappings": @"AAAA" } scriptURL:scriptURL];
}

- (void)testASourceIsTheFileItsFolderOrItsBuildHas {
    NSString *app = [self.folder stringByAppendingPathComponent:@"App"], *built = [self.folder stringByAppendingPathComponent:@"Built"];
    NSString *kept = [self.folder stringByAppendingPathComponent:@"Kept"], *base = @"http://127.0.0.1:8000/";
    OJWrite(@"{ CPBundleName = App; }", [app stringByAppendingPathComponent:@"Info.plist"]);
    OJWrite(@"", [app stringByAppendingPathComponent:@"main.j"]);
    OJWrite(@"", [app stringByAppendingPathComponent:@"AppController.j"]);
    OJProject *project = [OJProject projectAtURL:[NSURL fileURLWithPath:app]];
    XCTAssertNotNil(project);
    OJSourceFiles *files = [[OJSourceFiles alloc] initWithProject:project baseURL:base keptFolder:kept];

    NSString *file = nil;
    XCTAssertNil([files frameworkOfScriptURL:@"http://127.0.0.1:8000/AppController.js" file:&file]);
    XCTAssertEqualObjects([files frameworkOfScriptURL:@"http://127.0.0.1:8000/Frameworks/Debug/AppKit/CoreGraphics/CGGeometry.js" file:&file], @"AppKit");
    XCTAssertEqualObjects(file, @"CoreGraphics/CGGeometry.j");
    XCTAssertEqualObjects([files frameworkOfScriptURL:@"http://127.0.0.1:8000/Frameworks/Foundation/CPObject.js?1" file:&file], @"Foundation");
    XCTAssertEqualObjects(file, @"CPObject.j");
    XCTAssertNil([files frameworkOfScriptURL:@"http://elsewhere/Frameworks/Foundation/CPObject.js" file:&file]);

    // the application's own, served
    NSString *script = @"http://127.0.0.1:8000/AppController.js";
    OJSourceMap *map = [self mapOfSources:@[ @"AppController.j", @"Gone.j" ] contents:@[ @"own", [NSNull null] ] root:base script:script];
    XCTAssertEqualObjects([files fileOfSource:map.sources[0] ofMap:map scriptURL:script], [app stringByAppendingPathComponent:@"AppController.j"]);
    XCTAssertNil([files fileOfSource:map.sources[1] ofMap:map scriptURL:script], @"no file, no text");
    [files keepSource:map.sources[0] ofMap:map scriptURL:script];
    XCTAssertEqualObjects([NSString stringWithContentsOfFile:[app stringByAppendingPathComponent:@"AppController.j"] encoding:NSUTF8StringEncoding error:NULL],
                          @"", @"a file of its own is left alone");

    // a framework built on this machine: its sources where it was built from
    NSString *root = [NSURL fileURLWithPath:built isDirectory:YES].absoluteString;
    OJWrite(@"store", [built stringByAppendingPathComponent:@"CoreData/CDStore.j"]);
    script = @"http://127.0.0.1:8000/Frameworks/Debug/CoreData/CDStore.js";
    map = [self mapOfSources:@[ @"CDStore.j", @"undefined_CDStore_Accessors" ] contents:@[ @"store", @"made up" ] root:root script:script];
    NSString *found = [files fileOfSource:map.sources[0] ofMap:map scriptURL:script];
    XCTAssertTrue(found && [OJSourceFiles isFile:found theFile:[built stringByAppendingPathComponent:@"CoreData/CDStore.j"]], @"%@", found);
    // what the compiler made up beside it is no file of the sources: kept
    NSString *madeUp = [kept stringByAppendingPathComponent:@"CoreData/undefined_CDStore_Accessors"];
    XCTAssertEqualObjects([files fileOfSource:map.sources[1] ofMap:map scriptURL:script], madeUp);

    // one built elsewhere: its text, kept as a file once it is asked for
    script = @"http://127.0.0.1:8000/Frameworks/Debug/Foundation/CPObject.js";
    map = [self mapOfSources:@[ @"CPObject.j" ] contents:@[ @"@implementation CPObject\n@end\n" ] root:@"file:/nowhere/cappuccino/Foundation/" script:script];
    NSString *copy = [kept stringByAppendingPathComponent:@"Foundation/CPObject.j"];
    XCTAssertEqualObjects([files fileOfSource:map.sources[0] ofMap:map scriptURL:script], copy);
    XCTAssertFalse([[NSFileManager defaultManager] fileExistsAtPath:copy]);
    [files keepSource:map.sources[0] ofMap:map scriptURL:script];
    XCTAssertEqualObjects([NSString stringWithContentsOfFile:copy encoding:NSUTF8StringEncoding error:NULL], @"@implementation CPObject\n@end\n");
    // and again, its text another
    OJSourceMap *later = [self mapOfSources:@[ @"CPObject.j" ] contents:@[ @"later" ] root:@"file:/nowhere/cappuccino/Foundation/" script:script];
    [files keepSource:later.sources[0] ofMap:later scriptURL:script];
    XCTAssertEqualObjects([NSString stringWithContentsOfFile:copy encoding:NSUTF8StringEncoding error:NULL], @"later");
    OJSourceMap *bare = [self mapOfSources:@[ @"CPArray.j" ] contents:@[] root:@"file:/nowhere/cappuccino/Foundation/" script:script];
    XCTAssertNil([files fileOfSource:bare.sources[0] ofMap:bare scriptURL:@"http://127.0.0.1:8000/Frameworks/Debug/Foundation/CPArray.js"]);

    // the folder the settings name for a framework comes first
    OJWrite(@"mine", [self.folder stringByAppendingPathComponent:@"Mine/CPObject.j"]);
    OJWrite(@"{ \"cappuccino\": { \"sources\": { \"Foundation\": \"../Mine\" } } }", [app stringByAppendingPathComponent:@".udcode/settings.json"]);
    files = [[OJSourceFiles alloc] initWithProject:[OJProject projectAtURL:[NSURL fileURLWithPath:app]] baseURL:base keptFolder:kept];
    found = [files fileOfSource:map.sources[0] ofMap:map scriptURL:script];
    XCTAssertTrue(found && [OJSourceFiles isFile:found theFile:[self.folder stringByAppendingPathComponent:@"Mine/CPObject.j"]], @"%@", found);
}

- (void)testACompiledMethodIsNamedByItsMessage {
    XCTAssertEqualObjects([OJDebugAdapter nameOfFunction:@"$AppController__applicationDidFinishLaunching_"],
                          @"[AppController applicationDidFinishLaunching:]");
    XCTAssertEqualObjects([OJDebugAdapter nameOfFunction:@"$CPView__setFrame_display_"], @"[CPView setFrame:display:]");
    XCTAssertEqualObjects([OJDebugAdapter nameOfFunction:@"$CPObject__init"], @"[CPObject init]");
    XCTAssertEqualObjects([OJDebugAdapter nameOfFunction:@"$CPView___setWindow_"], @"[CPView _setWindow:]");
    XCTAssertEqualObjects([OJDebugAdapter nameOfFunction:@"main"], @"main");
    XCTAssertEqualObjects([OJDebugAdapter nameOfFunction:@"$"], @"$");
}

- (void)testBrowsersAreLookedForWhereTheyAreInstalled {
    NSString *bin = [self.folder stringByAppendingPathComponent:@"bin"], *applications = [self.folder stringByAppendingPathComponent:@"Apps"];
    XCTAssertEqualObjects([OJBrowser pathsInFolders:@[ bin ] applications:@[ applications ]], @[]);
#if defined(_WIN32)
    NSString *onPath = [bin stringByAppendingPathComponent:@"chromium.exe"];
    NSString *installed = [applications stringByAppendingPathComponent:@"Microsoft/Edge/Application/msedge.exe"];
#elif defined(__APPLE__)
    NSString *onPath = [bin stringByAppendingPathComponent:@"chromium"];
    NSString *installed = [applications stringByAppendingPathComponent:@"Google Chrome.app/Contents/MacOS/Google Chrome"];
#else
    NSString *onPath = [bin stringByAppendingPathComponent:@"chromium"];
    NSString *installed = [bin stringByAppendingPathComponent:@"google-chrome"];
#endif
    OJWriteTool(onPath);
    OJWriteTool(installed);
    OJWrite(@"", [bin stringByAppendingPathComponent:@"firefox"]);
    NSArray *expected = @[ installed, onPath ];
    XCTAssertEqualObjects([OJBrowser pathsInFolders:@[ bin ] applications:@[ applications ]], expected);
    XCTAssertEqual([OJBrowser commandOpeningURL:@"http://127.0.0.1:1/"].lastObject, @"http://127.0.0.1:1/");
    uint16_t port = OJFreeLocalPort();
    XCTAssertTrue(port > 0);
    XCTAssertFalse(OJLocalPortAccepts(port));
    XCTAssertNil([OJWebSocket socketToLocalPort:port path:@"/" error:NULL]);
}

// MARK: A session

- (void)send:(NSString *)command arguments:(NSDictionary *)arguments {
    NSDictionary *message = @{ @"seq": @(++_seq), @"type": @"request", @"command": command, @"arguments": arguments ?: @{} };
    OJDebugAdapter *adapter = self.adapter;
    dispatch_async(self.queue, ^{ [adapter.connection handleMessage:message]; });
}

/// The first message not yet taken that @a wanted takes, waited for.
- (NSDictionary *)messageThat:(BOOL (^)(NSDictionary *message))wanted {
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:30];
    for (;;) {
        for (NSDictionary *message in self.messages) {
            if (!wanted(message)) continue;
            [self.messages removeObject:message];
            return message;
        }
        long start = ftell(self.read);
        NSData *body = [UDJSONRPCConnection readMessageFromFile:self.read];
        id message = body ? [NSJSONSerialization JSONObjectWithData:body options:0 error:NULL] : nil;
        if ([message isKindOfClass:[NSDictionary class]]) {
            [self.messages addObject:message];
            continue;
        }
        if ([until timeIntervalSinceNow] < 0) return nil;
        clearerr(self.read);
        fseek(self.read, start, SEEK_SET);
        [NSThread sleepForTimeInterval:0.02];
    }
}

- (NSDictionary *)answerOf:(NSString *)command arguments:(NSDictionary *)arguments {
    [self send:command arguments:arguments];
    NSInteger seq = _seq;
    NSDictionary *response = [self messageThat:^BOOL(NSDictionary *message) {
        return [message[@"type"] isEqual:@"response"] && [message[@"request_seq"] integerValue] == seq;
    }];
    XCTAssertNotNil(response, @"%@ was not answered", command);
    XCTAssertEqualObjects(response[@"success"], @YES, @"%@: %@", command, response[@"message"]);
    return response[@"body"] ?: @{};
}

- (NSDictionary *)event:(NSString *)event {
    NSDictionary *message = [self messageThat:^BOOL(NSDictionary *each) {
        return [each[@"type"] isEqual:@"event"] && [each[@"event"] isEqual:event];
    }];
    XCTAssertNotNil(message, @"no %@ event", event);
    return message[@"body"] ?: @{};
}

- (void)startAdapter {
    NSString *log = [self.folder stringByAppendingString:@".out"];
    self.written = fopen(log.fileSystemRepresentation, "w+b");
    self.read = fopen(log.fileSystemRepresentation, "rb");
    self.queue = dispatch_queue_create("objj-dap.tests", DISPATCH_QUEUE_SERIAL);
    self.adapter = [[OJDebugAdapter alloc] initWithQueue:self.queue output:self.written];
    self.adapter.headless = YES;
}

- (void)testALaunchOfWhatIsNoProjectSaysSo {
    [self startAdapter];
    [self send:@"initialize" arguments:@{ @"adapterID": @"objj" }];
    [self send:@"launch" arguments:@{ @"program": [self.folder stringByAppendingPathComponent:@"index.html"], @"cwd": self.folder }];
    NSDictionary *response = [self messageThat:^BOOL(NSDictionary *message) { return [message[@"command"] isEqual:@"launch"]; }];
    XCTAssertEqualObjects(response[@"success"], @NO);
    XCTAssertEqualObjects(response[@"message"], ([NSString stringWithFormat:@"%@ is no Cappuccino project.", self.folder]));
    NSDictionary *capabilities = [self messageThat:^BOOL(NSDictionary *message) { return [message[@"command"] isEqual:@"initialize"]; }][@"body"];
    XCTAssertEqualObjects(capabilities[@"supportsConfigurationDoneRequest"], @YES);
    XCTAssertEqualObjects([self answerOf:@"threads" arguments:nil][@"threads"], (@[ @{ @"id": @1, @"name": @"Main" } ]));
}

/// A page that runs a file as Objective-J's runtime in a browser does: a
/// function made of its compiled text, named by a sourceURL, with its map.
- (void)writeProject {
    OJWrite(@"<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<plist version=\"1.0\"><dict><key>CPBundleName</key><string>Counted</string></dict></plist>",
            [self.folder stringByAppendingPathComponent:@"Info.plist"]);
    OJWrite(@"", [self.folder stringByAppendingPathComponent:@"Jakefile"]);
    OJWrite(@"var total = 0;\nfor (var i = 0; i < 3; i++)\n    total += i;\nconsole.log('total ' + total);\nwindow.done = total;\n",
            [self.folder stringByAppendingPathComponent:@"App.j"]);
    OJWrite(@"<!DOCTYPE html><html><body><script>\n"
            @"var code = \"var total = 0;\\nfor (var i = 0; i < 3; i++)\\n    total += i;\\nconsole.log('total ' + total);\\nwindow.done = total;\\n\";\n"
            @"var map = { version: 3, sources: ['App.j'], names: [], mappings: ';;AAAA;AACA;AACA;AACA;AACA', file: 'App.js', sourceRoot: location.origin + '/' };\n"
            @"var run = new Function('global', code + '/**/\\n//# sourceURL=' + location.origin + '/App.js\\n"
            @"//# sourceMappingURL=data:application/json;charset=utf-8;base64,' + btoa(JSON.stringify(map)));\n"
            @"run(window);\n</script></body></html>\n", [self.folder stringByAppendingPathComponent:@"index.html"]);
}

- (void)testASessionStopsAtABreakpointOfAnObjectiveJFile {
    [self writeProject];
    OJProject *project = [OJProject projectAtURL:[NSURL fileURLWithPath:self.folder]];
    OJToolchain *toolchain = [OJToolchain toolchainForProject:project];
    if (![toolchain serveCommandForProject:project port:1] || ![OJBrowser installedPaths].count) {
        NSLog(@"No Cappuccino toolchain or no browser here: the session with a browser is not run.");
        return;
    }
    [self startAdapter];
    [self answerOf:@"initialize" arguments:@{ @"adapterID": @"objj" }];
    NSString *file = [self.folder stringByAppendingPathComponent:@"App.j"];
    [self answerOf:@"launch" arguments:@{ @"program": [self.folder stringByAppendingPathComponent:@"index.html"], @"cwd": self.folder }];
    [self event:@"initialized"];
    NSArray *set = [self answerOf:@"setBreakpoints" arguments:@{ @"source": @{ @"path": file }, @"breakpoints": @[ @{ @"line": @3 } ] }][@"breakpoints"];
    XCTAssertEqualObjects([set.firstObject objectForKey:@"verified"], @NO, @"its script is not loaded yet");
    [self answerOf:@"configurationDone" arguments:nil];

    XCTAssertEqualObjects([self event:@"breakpoint"][@"breakpoint"], (@{ @"id": set.firstObject[@"id"], @"verified": @YES, @"line": @3 }));
    XCTAssertEqualObjects([self event:@"stopped"][@"reason"], @"breakpoint");
    NSArray *frames = [self answerOf:@"stackTrace" arguments:@{ @"threadId": @1 }][@"stackFrames"];
    XCTAssertEqualObjects([frames.firstObject valueForKeyPath:@"source.path"], file);
    XCTAssertEqualObjects(frames.firstObject[@"line"], @3);
    NSArray *scopes = [self answerOf:@"scopes" arguments:@{ @"frameId": frames.firstObject[@"id"] }][@"scopes"];
    XCTAssertEqualObjects(scopes.firstObject[@"name"], @"Local");
    NSArray *variables = [self answerOf:@"variables" arguments:@{ @"variablesReference": scopes.firstObject[@"variablesReference"] }][@"variables"];
    NSDictionary *byName = [NSDictionary dictionaryWithObjects:[variables valueForKey:@"value"] forKeys:[variables valueForKey:@"name"]];
    XCTAssertEqualObjects(byName[@"total"], @"0");
    XCTAssertEqualObjects(byName[@"i"], @"0");
    NSDictionary *value = [self answerOf:@"evaluate" arguments:@{ @"expression": @"'i is ' + i", @"frameId": frames.firstObject[@"id"] }];
    XCTAssertEqualObjects(value[@"result"], @"\"i is 0\"");
    // an Objective-J object is its class, which its isa names
    value = [self answerOf:@"evaluate" arguments:@{ @"expression": @"({ isa: { name: 'CPView' }, _frame: 1 })", @"frameId": frames.firstObject[@"id"],
                                                    @"context": @"hover" }];
    XCTAssertEqualObjects(value[@"result"], @"CPView");
    XCTAssertGreaterThan([value[@"variablesReference"] integerValue], 0);

    // a step is to the next line of the source; the loop comes round to the breakpoint
    [self answerOf:@"next" arguments:@{ @"threadId": @1 }];
    XCTAssertEqualObjects([self event:@"stopped"][@"reason"], @"step");
    frames = [self answerOf:@"stackTrace" arguments:@{ @"threadId": @1 }][@"stackFrames"];
    XCTAssertEqualObjects(frames.firstObject[@"line"], @2);
    [self answerOf:@"continue" arguments:@{ @"threadId": @1 }];
    XCTAssertEqualObjects([self event:@"stopped"][@"reason"], @"breakpoint");
    value = [self answerOf:@"evaluate" arguments:@{ @"expression": @"i", @"frameId": @1 }];
    XCTAssertEqualObjects(value[@"result"], @"1");

    [self answerOf:@"setBreakpoints" arguments:@{ @"source": @{ @"path": file }, @"breakpoints": @[] }];
    [self answerOf:@"continue" arguments:@{ @"threadId": @1 }];
    NSDictionary *said = [self messageThat:^BOOL(NSDictionary *each) {
        return [each[@"event"] isEqual:@"output"] && [[each valueForKeyPath:@"body.category"] isEqual:@"stdout"];
    }];
    XCTAssertEqualObjects([said valueForKeyPath:@"body.output"], @"total 3\n");
    [self answerOf:@"disconnect" arguments:nil];
    [self event:@"terminated"];
}

- (void)testAnAttachStopsAtABreakpointOfATestNodeRuns {
    NSString *folder = OJCopyOfFixtureProject(@"Hello");
    OJProject *project = [OJProject projectAtURL:[NSURL fileURLWithPath:folder]];
    OJToolchain *toolchain = [OJToolchain toolchainForProject:project];
    NSArray<NSString *> *command = [toolchain testCommandForProject:project files:nil tests:nil];
    uint16_t port = OJFreeLocalPort();
    NSDictionary *environment = [toolchain testEnvironmentDebuggedAtPort:port];
    if (!command || !environment) {
        NSLog(@"No Cappuccino toolchain here: the session with Node is not run.");
        [[NSFileManager defaultManager] removeItemAtPath:folder.stringByDeletingLastPathComponent error:NULL];
        return;
    }
    [self startAdapter];
    [self answerOf:@"initialize" arguments:@{ @"adapterID": @"objj" }];
    [self answerOf:@"attach" arguments:@{ @"port": @(port), @"cwd": folder }];
    NSDictionary *said = [self messageThat:^BOOL(NSDictionary *each) { return [each[@"event"] isEqual:@"output"]; }];
    XCTAssertEqualObjects([said valueForKeyPath:@"body.output"], ([NSString stringWithFormat:@"Waiting to attach to Node at 127.0.0.1:%u\n", port]));
    [self event:@"initialized"];
    NSString *file = [folder stringByAppendingPathComponent:@"Test/HelloTest.j"];
    [self answerOf:@"setBreakpoints" arguments:@{ @"source": @{ @"path": file }, @"breakpoints": @[ @{ @"line": @11 } ] }];
    [self answerOf:@"configurationDone" arguments:nil];

    NSTask *tests = [[NSTask alloc] init];
    tests.launchPath = command.firstObject;
    tests.arguments = [command subarrayWithRange:NSMakeRange(1, command.count - 1)];
    tests.currentDirectoryPath = folder;
    NSMutableDictionary *inherited = [[NSProcessInfo processInfo].environment mutableCopy];
    [inherited addEntriesFromDictionary:environment];
    tests.environment = inherited;
    NSPipe *output = [NSPipe pipe];
    tests.standardOutput = output;
    tests.standardError = output;
    [tests launch];

    XCTAssertEqualObjects([self event:@"breakpoint"][@"breakpoint"][@"verified"], @YES);
    XCTAssertEqualObjects([self event:@"stopped"][@"reason"], @"breakpoint");
    NSArray *frames = [self answerOf:@"stackTrace" arguments:@{ @"threadId": @1 }][@"stackFrames"];
    XCTAssertTrue([OJSourceFiles isFile:[frames.firstObject valueForKeyPath:@"source.path"] theFile:file], @"%@", frames.firstObject);
    XCTAssertEqualObjects(frames.firstObject[@"line"], @11);
    XCTAssertEqualObjects(frames.firstObject[@"name"], @"[HelloTest testPasses]");
    [self answerOf:@"continue" arguments:@{ @"threadId": @1 }];
    [self event:@"terminated"];
    for (int i = 0; i < 300 && tests.isRunning; i++) [NSThread sleepForTimeInterval:0.1];
    XCTAssertFalse(tests.isRunning, @"Node ends once let go");
    if (tests.isRunning) [tests terminate];
    [tests waitUntilExit];
    NSString *ran = [[NSString alloc] initWithData:[output.fileHandleForReading readDataToEndOfFile] encoding:NSUTF8StringEncoding];
    XCTAssertTrue([ran containsString:@"Total tests : 2"], @"%@", ran);
    [[NSFileManager defaultManager] removeItemAtPath:folder.stringByDeletingLastPathComponent error:NULL];
}

- (void)testAServedSourceIsTheFileItsPathMappingSays {
    NSString *desk = [self.folder stringByAppendingPathComponent:@"Web/Desk"], *kit = [self.folder stringByAppendingPathComponent:@"Web/OFKit"];
    OJWrite(@"{ CPBundleName = Desk; }", [desk stringByAppendingPathComponent:@"Info.plist"]);
    OJWrite(@"", [desk stringByAppendingPathComponent:@"main.j"]);
    OJWrite(@"", [desk stringByAppendingPathComponent:@"AppController.j"]);
    OJWrite(@"", [kit stringByAppendingPathComponent:@"OFForm.j"]);
    OJWrite(@"{ \"cappuccino\": { \"url\": \"http://127.0.0.1:8080/desk/\", \"pathMapping\": { \"/desk/OFKit/\": \"../OFKit\" } } }",
            [desk stringByAppendingPathComponent:@".udcode/settings.json"]);
    OJProject *project = [OJProject projectAtURL:[NSURL fileURLWithPath:desk]];
    OJSourceFiles *files = [[OJSourceFiles alloc] initWithProject:project baseURL:@"http://127.0.0.1:8080/desk/"
                                                       keptFolder:[self.folder stringByAppendingPathComponent:@"Kept"]];
    XCTAssertTrue([OJSourceFiles isFile:[files pathOfURL:@"http://127.0.0.1:8080/desk/AppController.j"]
                                theFile:[desk stringByAppendingPathComponent:@"AppController.j"]]);
    XCTAssertTrue([OJSourceFiles isFile:[files pathOfURL:@"http://127.0.0.1:8080/desk/OFKit/OFForm.j?2"]
                                theFile:[kit stringByAppendingPathComponent:@"OFForm.j"]], @"the longest mapping");
    XCTAssertNil([files pathOfURL:@"http://127.0.0.1:8080/desk/Classes/Model/Order.j"], @"made by the build: in no folder here");
    XCTAssertNil([files pathOfURL:@"http://127.0.0.1:8080/shop/AppController.j"]);
    XCTAssertNil([files pathOfURL:@"http://127.0.0.1:8080/desk/OFKit/"], @"a folder is no file");
}

- (void)testALaunchOfAPageNothingServesSaysSo {
    OJWrite(@"{ CPBundleName = Desk; }", [self.folder stringByAppendingPathComponent:@"Info.plist"]);
    OJWrite(@"", [self.folder stringByAppendingPathComponent:@"main.j"]);
    OJWrite(@"<html></html>", [self.folder stringByAppendingPathComponent:@"index.html"]);
    uint16_t port = OJFreeLocalPort();
    NSString *url = [NSString stringWithFormat:@"http://127.0.0.1:%d/desk/", port];
    OJWrite([NSString stringWithFormat:@"{ \"cappuccino\": { \"url\": \"%@\" } }", url],
            [self.folder stringByAppendingPathComponent:@".udcode/settings.json"]);
    [self startAdapter];
    [self send:@"initialize" arguments:@{ @"adapterID": @"objj" }];
    [self send:@"launch" arguments:@{ @"program": [self.folder stringByAppendingPathComponent:@"index.html"], @"cwd": self.folder }];
    NSDictionary *response = [self messageThat:^BOOL(NSDictionary *message) { return [message[@"command"] isEqual:@"launch"]; }];
    XCTAssertEqualObjects(response[@"success"], @NO);
    NSString *nothing = [NSString stringWithFormat:@"Nothing serves %@", url];
    XCTAssertTrue([response[@"message"] hasPrefix:nothing], @"%@", response[@"message"]);

    OJWrite([NSString stringWithFormat:@"{ \"cappuccino\": { \"url\": \"%@\", \"serve\": [ \"no-such-server\" ] } }", url],
            [self.folder stringByAppendingPathComponent:@".udcode/settings.json"]);
    [self send:@"launch" arguments:@{ @"program": [self.folder stringByAppendingPathComponent:@"index.html"], @"cwd": self.folder }];
    response = [self messageThat:^BOOL(NSDictionary *message) { return [message[@"command"] isEqual:@"launch"]; }];
    XCTAssertEqualObjects(response[@"message"], @"no-such-server, which the project's settings say serves it, wasn't found.");
}

/// The project in App/ of a folder a server of its own serves (node, as
/// the settings name it), its page at /App/: a breakpoint in its file stops.
- (void)testASessionOfAServedPageStopsAtABreakpointOfItsFile {
    NSString *top = self.folder;
    self.folder = [top stringByAppendingPathComponent:@"App"];
    [self writeProject];
    NSString *page = [NSString stringWithContentsOfFile:[self.folder stringByAppendingPathComponent:@"index.html"] encoding:NSUTF8StringEncoding error:NULL];
    page = [page stringByReplacingOccurrencesOfString:@"location.origin + '/'" withString:@"location.origin + '/App/'"];
    page = [page stringByReplacingOccurrencesOfString:@"location.origin + '/App.js" withString:@"location.origin + '/App/App.js"];
    OJWrite(page, [self.folder stringByAppendingPathComponent:@"index.html"]);
    OJWrite(@"var http = require('http'), fs = require('fs'), path = require('path');\n"
            @"http.createServer(function (q, r) { fs.readFile(path.join('..', decodeURIComponent(q.url.split('?')[0])), function (e, d) {"
            @" if (e) { r.writeHead(404); r.end(); } else { r.writeHead(200); r.end(d); } }); }).listen(+process.argv[2], '127.0.0.1');\n",
            [top stringByAppendingPathComponent:@"serve.js"]);
    OJProject *project = [OJProject projectAtURL:[NSURL fileURLWithPath:self.folder]];
    NSString *node = [[OJToolchain installedToolchain] pathOfTool:@"node" forProject:project];
    if (!node || ![OJBrowser installedPaths].count) {
        NSLog(@"No node or no browser here: the session with a browser is not run.");
        self.folder = top;
        return;
    }
    uint16_t port = OJFreeLocalPort();
    NSDictionary *settings = @{ @"cappuccino": @{ @"url": [NSString stringWithFormat:@"http://127.0.0.1:%d/App/index.html", port],
                                                  @"serve": @[ @"node", @"../serve.js", [NSString stringWithFormat:@"%d", port] ] } };
    OJWrite(@"", [self.folder stringByAppendingPathComponent:@".udcode/settings.json"]);
    [[NSJSONSerialization dataWithJSONObject:settings options:0 error:NULL]
        writeToFile:[self.folder stringByAppendingPathComponent:@".udcode/settings.json"] atomically:YES];
    [self startAdapter];
    [self answerOf:@"initialize" arguments:@{ @"adapterID": @"objj" }];
    NSString *file = [self.folder stringByAppendingPathComponent:@"App.j"];
    [self answerOf:@"launch" arguments:@{ @"program": [self.folder stringByAppendingPathComponent:@"index.html"], @"cwd": self.folder }];
    [self event:@"initialized"];
    NSArray *set = [self answerOf:@"setBreakpoints" arguments:@{ @"source": @{ @"path": file }, @"breakpoints": @[ @{ @"line": @3 } ] }][@"breakpoints"];
    [self answerOf:@"configurationDone" arguments:nil];
    XCTAssertEqualObjects([self event:@"breakpoint"][@"breakpoint"], (@{ @"id": set.firstObject[@"id"], @"verified": @YES, @"line": @3 }));
    XCTAssertEqualObjects([self event:@"stopped"][@"reason"], @"breakpoint");
    NSArray *frames = [self answerOf:@"stackTrace" arguments:@{ @"threadId": @1 }][@"stackFrames"];
    XCTAssertEqualObjects([frames.firstObject valueForKeyPath:@"source.path"], file);
    XCTAssertEqualObjects(frames.firstObject[@"line"], @3);
    self.folder = top;
}

@end
