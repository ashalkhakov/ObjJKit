//
//  OJDebugAdapterTests.m
//  ObjJKitTests
//
//  objj-dap: a script's source map, the browsers found, and a session
//  with a real browser where one (and node) is installed.
//

#import <XCTest/XCTest.h>
#import <ObjJKit/ObjJKit.h>
#import <LSPServerKit/LSPServerKit.h>
#import "OJBrowser.h"
#import "OJDebugAdapter.h"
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

- (void)testACompiledMethodIsNamedByItsMessage {
    XCTAssertEqualObjects([OJDebugAdapter nameOfFunction:@"$AppController__applicationDidFinishLaunching_"],
                          @"[AppController applicationDidFinishLaunching:]");
    XCTAssertEqualObjects([OJDebugAdapter nameOfFunction:@"$CPView__setFrame_display_"], @"[CPView setFrame:display:]");
    XCTAssertEqualObjects([OJDebugAdapter nameOfFunction:@"$CPObject__init"], @"[CPObject init]");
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

@end
