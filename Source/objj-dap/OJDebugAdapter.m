//
//  OJDebugAdapter.m
//  objj-dap
//

#import "OJDebugAdapter.h"
#import "OJBrowser.h"
#import "OJSourceFiles.h"
#import "OJSourceMap.h"
#import "OJWebSocket.h"
#import <ObjJKit/ObjJKit.h>

/// A script the page ran: the browser's id of it, its URL, its map.
@interface OJScript : NSObject
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, copy) NSString *URL;
@property (nonatomic, strong, nullable) OJSourceMap *map;
@end

@implementation OJScript
@end

/// A breakpoint asked for at a line of a file, and where the browser has it.
@interface OJBreakpoint : NSObject
@property (nonatomic) NSInteger identifier;
@property (nonatomic) NSInteger line;                     // as asked, from 1
@property (nonatomic, copy, nullable) NSString *condition;
@property (nonatomic) BOOL verified;
@property (nonatomic) NSInteger actualLine;
@property (nonatomic, strong) NSMutableArray<NSString *> *browserIDs;
@end

@implementation OJBreakpoint

- (NSDictionary *)protocolValue {
    return @{ @"id": @(_identifier), @"verified": @(_verified), @"line": @(_verified && _actualLine ? _actualLine : _line) };
}

@end

@implementation OJDebugAdapter {
    dispatch_queue_t _queue;
    OJSourceFiles *_files;
    NSString *_folder;                  // the project's, which is served
    NSString *_baseURL;                 // where: http://127.0.0.1:<port>/
    NSString *_pageURL;
    NSTask *_server;
    OJBrowser *_browser;
    uint16_t _inspectorPort;            // an attach's: Node's inspector, there once the tests start
    NSString *_exceptions;              // where it pauses on exceptions ("all", "uncaught", "none")
    BOOL _ended;

    NSMutableDictionary<NSString *, OJScript *> *_scripts;                       // by the browser's id
    NSMutableDictionary<NSString *, NSMutableArray<OJBreakpoint *> *> *_breakpoints;   // by file
    NSInteger _lastBreakpoint;

    NSArray<NSDictionary *> *_frames;   // where it is stopped; nil: running
    NSMutableArray<NSString *> *_handles;     // objects handed out: a variablesReference is an index + 1
    BOOL _reported;                     // the stop was told
    NSString *_step;                    // the step being made (the browser's command), over one source line
    NSString *_stepFile;
    NSUInteger _stepLine, _stepDepth, _stepRepeats;
}

- (instancetype)initWithQueue:(dispatch_queue_t)queue output:(FILE *)output {
    if (!(self = [super init])) return nil;
    _queue = queue;
    _connection = [[UDDAPConnection alloc] initWithTarget:self queue:queue output:output];
    _scripts = [NSMutableDictionary dictionary];
    _breakpoints = [NSMutableDictionary dictionary];
    _handles = [NSMutableArray array];
    NSDictionary<NSString *, NSString *> *actions = @{
        @"initialize": @"initialize:", @"launch": @"launch:", @"attach": @"attach:", @"setBreakpoints": @"setBreakpoints:",
        @"setExceptionBreakpoints": @"setExceptionBreakpoints:", @"configurationDone": @"configurationDone:",
        @"threads": @"threads:", @"stackTrace": @"stackTrace:", @"scopes": @"scopes:", @"variables": @"variables:",
        @"evaluate": @"evaluate:", @"source": @"source:", @"continue": @"resume:", @"next": @"next:", @"stepIn": @"stepIn:",
        @"stepOut": @"stepOut:", @"pause": @"pause:", @"disconnect": @"disconnect:", @"terminate": @"disconnect:",
    };
    for (NSString *command in actions) [_connection setRequestAction:NSSelectorFromString(actions[command]) forCommand:command];
    return self;
}

+ (NSString *)nameOfFunction:(NSString *)function {
    NSRange apart = [function rangeOfString:@"__"];
    if (![function hasPrefix:@"$"] || apart.location == NSNotFound || apart.location < 2) return function;
    NSString *class = [function substringWithRange:NSMakeRange(1, apart.location - 1)];
    NSString *selector = [function substringFromIndex:NSMaxRange(apart)];
    NSUInteger own = 0;
    while (own < selector.length && [selector characterAtIndex:own] == '_') own++;
    selector = [[selector substringToIndex:own] stringByAppendingString:
        [[selector substringFromIndex:own] stringByReplacingOccurrencesOfString:@"_" withString:@":"]];
    return [NSString stringWithFormat:@"[%@ %@]", class, selector];
}

// MARK: Files and URLs

/// Where a place of a script is in its sources. NO: nothing says (the
/// script has no map, or its source no file and no text).
- (BOOL)getPath:(NSString **)path line:(NSUInteger *)line column:(NSUInteger *)column ofLocation:(NSDictionary *)location {
    OJScript *script = _scripts[location[@"scriptId"] ?: @""];
    NSString *source = nil;
    if (![script.map getSource:&source line:line column:column
                       forLine:[location[@"lineNumber"] unsignedIntegerValue] column:[location[@"columnNumber"] unsignedIntegerValue]]) return NO;
    *path = [_files fileOfSource:source ofMap:script.map scriptURL:script.URL];
    if (*path) [_files keepSource:source ofMap:script.map scriptURL:script.URL];
    return *path != nil;
}

// MARK: Starting and ending

- (void)initialize:(UDDAPRequest *)request {
    [request respondWithBody:@{
        @"supportsConfigurationDoneRequest": @YES, @"supportsConditionalBreakpoints": @YES,
        @"supportsEvaluateForHovers": @YES, @"supportsTerminateRequest": @YES,
        @"exceptionBreakpointFilters": @[ @{ @"filter": @"all", @"label": @"All Exceptions" },
                                          @{ @"filter": @"uncaught", @"label": @"Uncaught Exceptions" } ],
    }];
}

- (void)say:(NSString *)text category:(NSString *)category {
    [_connection sendEvent:@"output" body:@{ @"category": category, @"output": [text stringByAppendingString:@"\n"] }];
}

- (void)launch:(UDDAPRequest *)request {
    NSDictionary *arguments = request.arguments;
    NSString *program = [arguments[@"program"] isKindOfClass:[NSString class]] ? arguments[@"program"] : nil;
    // the project: the folder it is run in, else the one its page is in
    NSString *folder = [arguments[@"cwd"] isKindOfClass:[NSString class]] && [arguments[@"cwd"] length] ? arguments[@"cwd"]
                     : program.stringByDeletingLastPathComponent;
    OJProject *project = folder.length ? [OJProject projectAtURL:[NSURL fileURLWithPath:folder isDirectory:YES]] : nil;
    if (!project && program.isAbsolutePath) {
        project = [OJProject projectAtURL:[NSURL fileURLWithPath:program.stringByDeletingLastPathComponent isDirectory:YES]];
        if (project) folder = program.stringByDeletingLastPathComponent;
    }
    OJToolchain *toolchain = project ? [OJToolchain toolchainForProject:project] : nil;
    // served by something of its own (its settings' url), or its folder by its toolchain
    NSString *served = project.servedURL;
    NSURL *servedURL = served ? [NSURL URLWithString:served] : nil;
    uint16_t port = 0;
    NSArray<NSString *> *serve = nil;
    NSString *page = nil, *problem = nil;
    if (servedURL) {
        port = servedURL.port ? servedURL.port.unsignedShortValue : [servedURL.scheme isEqualToString:@"https"] ? 443 : 80;
        serve = [self commandServing:project toolchain:toolchain problem:&problem];
        if (!servedURL.host) problem = [NSString stringWithFormat:@"%@ is no URL to open.", served];
    } else {
        port = [arguments[@"port"] respondsToSelector:@selector(integerValue)] ? (uint16_t)[arguments[@"port"] integerValue] : 0;
        if (!port) port = OJFreeLocalPort();
        serve = port ? [toolchain serveCommandForProject:project port:port] : nil;
        // the page: the program, when it is one of the folder's; else the project's
        page = program.length && [program hasPrefix:[folder stringByAppendingString:@"/"]] ? [program substringFromIndex:folder.length + 1]
             : program.length && !program.isAbsolutePath ? program : project.debugPage;
    }
    if (!project) {
        problem = [NSString stringWithFormat:@"%@ is no Cappuccino project.", folder ?: @"(no folder)"];
    } else if (!problem && !servedURL) {
        problem = !toolchain ? @"No Cappuccino toolchain that builds or serves this project is installed."
                : !serve ? [NSString stringWithFormat:@"%@ has nothing that serves a project's folder.", [[toolchain class] displayName]]
                : !page ? @"The project has no page to open (index-debug.html, index.html)." : nil;
    }
    if (problem) {
        [request failWithMessage:problem];
        return;
    }
    _folder = [project.folderURL.path copy];
    if (servedURL) {
        _pageURL = [served copy];
        NSString *bare = [served componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"?#"]].firstObject;
        _baseURL = [bare substringToIndex:[bare rangeOfString:@"/" options:NSBackwardsSearch].location + 1];
    } else {
        _baseURL = [NSString stringWithFormat:@"http://127.0.0.1:%d/", port];
    }
    _files = [[OJSourceFiles alloc] initWithProject:project baseURL:_baseURL keptFolder:nil];
    // what serves it already is used as it is
    BOOL local = !servedURL || [@[ @"127.0.0.1", @"localhost", @"::1" ] containsObject:servedURL.host.lowercaseString];
    BOOL serving = servedURL && (!local || OJLocalPortAccepts(port));
    if (!serving && serve) {
        _server = [[NSTask alloc] init];
        _server.launchPath = serve.firstObject;
        _server.arguments = [serve subarrayWithRange:NSMakeRange(1, serve.count - 1)];
        _server.currentDirectoryPath = _folder;
        _server.standardInput = [NSFileHandle fileHandleWithNullDevice];
        _server.standardOutput = [NSFileHandle fileHandleWithNullDevice];
        _server.standardError = [NSFileHandle fileHandleWithNullDevice];
        @try {
            [_server launch];
            for (int i = 0; i < 100 && !serving && _server.isRunning; i++) {
                serving = OJLocalPortAccepts(port);
                if (!serving) [NSThread sleepForTimeInterval:0.1];
            }
        } @catch (NSException *exception) {
        }
    }
    if (!serving) {
        [self end];
        [request failWithMessage:!serve ? [NSString stringWithFormat:@"Nothing serves %@: start what serves it, or name it in the project's "
                                                                      @".udcode/settings.json (\"cappuccino\": { \"serve\": [ … ] }).", served]
                                         : [NSString stringWithFormat:@"%@ did not start serving %@.", serve.firstObject.lastPathComponent,
                                                                      served ?: _folder]];
        return;
    }
    if (!servedURL) {
        NSMutableCharacterSet *plain = [NSMutableCharacterSet alphanumericCharacterSet];
        [plain addCharactersInString:@"-._~/?=&#"];
        _pageURL = [_baseURL stringByAppendingString:[page stringByAddingPercentEncodingWithAllowedCharacters:plain]];
        [self say:[NSString stringWithFormat:@"Serving %@ at %@", _folder, _baseURL] category:@"console"];
    } else {
        [self say:[NSString stringWithFormat:@"Opening %@, served from %@", _pageURL, _folder] category:@"console"];
    }

    if ([arguments[@"noDebug"] boolValue]) {
        // run alone: the page in the user's own browser
        NSArray<NSString *> *open = [OJBrowser commandOpeningURL:_pageURL];
        @try {
            [NSTask launchedTaskWithLaunchPath:open.firstObject arguments:[open subarrayWithRange:NSMakeRange(1, open.count - 1)]];
        } @catch (NSException *exception) {
            [self say:[NSString stringWithFormat:@"The page could not be opened (%@): open %@ in a browser.", exception.reason, _pageURL]
             category:@"stderr"];
        }
        [request respondWithBody:nil];
        [_connection sendEvent:@"initialized" body:nil];
        return;
    }

    NSString *named = [arguments[@"browser"] isKindOfClass:[NSString class]] && [arguments[@"browser"] length] ? arguments[@"browser"]
                    : project.browserPath;
    NSString *path = named ?: [OJBrowser installedPaths].firstObject;
    if (!path) {
        [self end];
        [request failWithMessage:@"No browser that can be debugged (Chrome, Chromium, Edge or Brave) was found. Name one in the project's "
                                 @".udcode/settings.json: \"cappuccino\": { \"browser\": \"<its program's path>\" }."];
        return;
    }
    _browser = [[OJBrowser alloc] initWithPath:path queue:_queue];
    _browser.headless = _headless || [arguments[@"headless"] boolValue];
    NSError *error = nil;
    if (![_browser start:&error]) {
        [self end];
        [request failWithMessage:error.localizedDescription ?: @"The browser did not start."];
        return;
    }
    __weak OJDebugAdapter *weak = self;
    _browser.eventHandler = ^(NSString *method, NSDictionary *params) { [weak browserEvent:method params:params]; };
    _browser.closeHandler = ^{ [weak browserDidClose]; };
    [_browser send:@"Runtime.enable" params:nil completion:nil];
    [_browser send:@"Page.enable" params:nil completion:nil];
    [_browser send:@"Debugger.enable" params:nil completion:nil];
    // steps go through what has sources: not the runtime, and (as each
    // script comes) not a framework's file that has no source map
    [_browser send:@"Debugger.setBlackboxPatterns" params:@{ @"patterns": @[ @"Objective-J\\.js" ] } completion:nil];
    // the page's compiler flags, whichever it sets, with what debugging needs:
    // each file's source map, and its methods' functions named
    [_browser send:@"Page.addScriptToEvaluateOnNewDocument" params:@{ @"source": [OJDebugAdapter flagsScript] } completion:nil];
    // each script waits for its breakpoints before it runs
    [_browser send:@"Debugger.setInstrumentationBreakpoint" params:@{ @"instrumentation": @"beforeScriptWithSourceMapExecution" }
        completion:^(NSDictionary *result, NSString *said) {
            [request respondWithBody:nil];
            [weak.connection sendEvent:@"initialized" body:nil];
        }];
}

/// Node running the project's tests, which waits on @a port for a
/// debugger (VS Code's node attach): attached to once it is configured
/// and Node listens; the session ends with Node's run.
- (void)attach:(UDDAPRequest *)request {
    NSDictionary *arguments = request.arguments;
    NSInteger port = [arguments[@"port"] respondsToSelector:@selector(integerValue)] ? [arguments[@"port"] integerValue] : 0;
    NSString *folder = [arguments[@"cwd"] isKindOfClass:[NSString class]] ? arguments[@"cwd"] : nil;
    OJProject *project = folder.length ? [OJProject projectAtURL:[NSURL fileURLWithPath:folder isDirectory:YES]] : nil;
    if (port <= 0 || port > UINT16_MAX) {
        [request failWithMessage:@"An attach names the port Node's inspector listens on (\"port\")."];
        return;
    }
    if (!project) {
        [request failWithMessage:[NSString stringWithFormat:@"%@ is no Cappuccino project.", folder ?: @"(no folder)"]];
        return;
    }
    _inspectorPort = (uint16_t)port;
    _folder = [project.folderURL.path copy];
    _baseURL = [_folder stringByAppendingString:@"/"];
    _files = [[OJSourceFiles alloc] initWithProject:project baseURL:_baseURL keptFolder:nil];
    [self say:[NSString stringWithFormat:@"Waiting to attach to Node at 127.0.0.1:%u", _inspectorPort] category:@"console"];
    [request respondWithBody:nil];
    [_connection sendEvent:@"initialized" body:nil];
}

/// Attached to Node's inspector once it listens: what debugging needs
/// asked of it, then Node let run.
- (void)attachToInspector {
    uint16_t port = _inspectorPort;
    dispatch_queue_t queue = _queue;
    __weak OJDebugAdapter *weak = self;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        BOOL listening = NO;
        for (int i = 0; i < 1200 && !listening; i++) {
            OJDebugAdapter *adapter = weak;
            if (!adapter || adapter->_ended) return;
            listening = OJLocalPortAccepts(port);
            if (!listening) [NSThread sleepForTimeInterval:0.1];
        }
        dispatch_async(queue, ^{ [weak inspectorListens:listening]; });
    });
}

- (void)inspectorListens:(BOOL)listening {
    if (_ended) return;
    NSError *error = nil;
    if (listening) {
        _browser = [[OJBrowser alloc] initWithInspectorPort:_inspectorPort queue:_queue];
        if (![_browser start:&error]) _browser = nil;
    }
    if (!_browser) {
        [self say:error.localizedDescription ?: [NSString stringWithFormat:@"Nothing listened on port %u.", _inspectorPort] category:@"stderr"];
        [self browserDidClose];
        return;
    }
    __weak OJDebugAdapter *weak = self;
    _browser.eventHandler = ^(NSString *method, NSDictionary *params) { [weak browserEvent:method params:params]; };
    _browser.closeHandler = ^{ [weak browserDidClose]; };
    [_browser send:@"Runtime.enable" params:nil completion:nil];
    [_browser send:@"Debugger.enable" params:nil completion:nil];
    [_browser send:@"Debugger.setBlackboxPatterns" params:@{ @"patterns": @[ @"/node_modules/@objj/runtime/", @"^node:" ] } completion:nil];
    if (_exceptions) [_browser send:@"Debugger.setPauseOnExceptions" params:@{ @"state": _exceptions } completion:nil];
    [_browser send:@"Debugger.setInstrumentationBreakpoint" params:@{ @"instrumentation": @"beforeScriptWithSourceMapExecution" }
        completion:nil];
    [_browser send:@"Runtime.runIfWaitingForDebugger" params:nil completion:nil];
}

/// What its settings say serves @a project ("serve"), its program found: a
/// path from its folder, or a name looked for as the toolchain's tools are.
/// nil: they name none, or (@a problem says) it was not found.
- (NSArray<NSString *> *)commandServing:(OJProject *)project toolchain:(OJToolchain *)toolchain problem:(NSString **)problem {
    NSArray<NSString *> *serve = project.serveCommand;
    if (!serve) return nil;
    NSString *program = serve.firstObject, *found = nil;
    if ([program rangeOfString:@"/"].location != NSNotFound || [program rangeOfString:@"\\"].location != NSNotFound) {
        found = program.isAbsolutePath ? program : [project.folderURL.path stringByAppendingPathComponent:program].stringByStandardizingPath;
        if (![[NSFileManager defaultManager] isExecutableFileAtPath:found]) found = nil;
    } else {
        found = [toolchain ?: [OJToolchain installedToolchain] pathOfTool:program forProject:project];
    }
    if (!found) {
        *problem = [NSString stringWithFormat:@"%@, which the project's settings say serves it, wasn't found.", program];
        return nil;
    }
    return [@[ found ] arrayByAddingObjectsFromArray:[serve subarrayWithRange:NSMakeRange(1, serve.count - 1)]];
}

+ (NSString *)flagsScript {
    return @"(function () {"
           @"  var flags;"
           @"  Object.defineProperty(window, 'OBJJ_COMPILER_FLAGS', { configurable: true, enumerable: true,"
           @"    get: function () { return flags; },"
           @"    set: function (given) {"
           @"      flags = given;"
           @"      if (!Array.isArray(given)) return;"
           @"      flags = given.slice();"
           @"      ['SourceMap', 'IncludeDebugSymbols'].forEach(function (flag) { if (flags.indexOf(flag) < 0) flags.push(flag); });"
           @"    } });"
           @"})();";
}

- (void)configurationDone:(UDDAPRequest *)request {
    if (!_browser) {
        [request respondWithBody:nil];
        if (_inspectorPort) [self attachToInspector];
        return;
    }
    [_browser send:@"Page.navigate" params:@{ @"url": _pageURL } completion:^(NSDictionary *result, NSString *said) {
        NSString *failed = said ?: ([result[@"errorText"] isKindOfClass:[NSString class]] ? result[@"errorText"] : nil);
        if (failed) [request failWithMessage:[NSString stringWithFormat:@"%@ did not open: %@", self->_pageURL, failed]];
        else [request respondWithBody:nil];
    }];
}

/// The browser and the server ended.
- (void)end {
    OJBrowser *browser = _browser;
    _browser = nil;
    browser.closeHandler = nil;
    browser.eventHandler = nil;
    [browser stop];
    @try {
        if (_server.isRunning) [_server terminate];
    } @catch (NSException *exception) {
    }
    _server = nil;
    _frames = nil;
}

- (void)browserDidClose {
    if (_ended) return;
    _browser = nil;
    [self end];
    [_connection sendEvent:@"terminated" body:nil];
}

- (void)disconnect:(UDDAPRequest *)request {
    BOOL first = !_ended;
    _ended = YES;
    [self end];
    [request respondWithBody:nil];
    if (!first) return;
    [_connection sendEvent:@"terminated" body:nil];
    if (_endHandler) _endHandler();
}

// MARK: Breakpoints

/// @a breakpoint of the file served as @a source set in @a script, where
/// the script's map puts its line.
- (void)set:(OJBreakpoint *)breakpoint ofSource:(NSString *)source inScript:(OJScript *)script then:(void (^)(void))then {
    NSUInteger line = 0, column = 0, sourceLine = 0;
    if (![script.map getLine:&line column:&column sourceLine:&sourceLine forSource:source line:(NSUInteger)MAX(breakpoint.line - 1, 0)]) {
        then();
        return;
    }
    NSMutableDictionary *params = [@{ @"location": @{ @"scriptId": script.identifier, @"lineNumber": @(line), @"columnNumber": @(column) } } mutableCopy];
    if (breakpoint.condition.length) params[@"condition"] = breakpoint.condition;
    [_browser send:@"Debugger.setBreakpoint" params:params completion:^(NSDictionary *result, NSString *said) {
        NSString *identifier = result[@"breakpointId"];
        if (identifier) {
            [breakpoint.browserIDs addObject:identifier];
            breakpoint.verified = YES;
            // where the browser put it, as the source's line
            NSString *path = nil;
            NSUInteger actual = sourceLine, actualColumn = 0;
            if ([result[@"actualLocation"] isKindOfClass:[NSDictionary class]]
                && [self getPath:&path line:&actual column:&actualColumn ofLocation:result[@"actualLocation"]] && actual >= sourceLine) {
                breakpoint.actualLine = (NSInteger)actual + 1;
            } else {
                breakpoint.actualLine = (NSInteger)sourceLine + 1;
            }
        }
        then();
    }];
}

/// The loaded scripts' sources that are the file @a path: a script and its
/// source, each.
- (NSArray<NSArray *> *)sourcesOfFile:(NSString *)path {
    NSMutableArray<NSArray *> *found = [NSMutableArray array];
    for (OJScript *script in _scripts.allValues) {
        for (NSString *source in script.map.sources) {
            NSString *file = [_files fileOfSource:source ofMap:script.map scriptURL:script.URL];
            if (file && [OJSourceFiles isFile:file theFile:path]) [found addObject:@[ script, source ]];
        }
    }
    return found;
}

- (void)setBreakpoints:(UDDAPRequest *)request {
    NSString *path = [request.arguments valueForKeyPath:@"source.path"];
    NSArray *wanted = [request.arguments[@"breakpoints"] isKindOfClass:[NSArray class]] ? request.arguments[@"breakpoints"] : @[];
    if (![path isKindOfClass:[NSString class]]) {
        [request failWithMessage:@"A breakpoint is in a file."];
        return;
    }
    for (OJBreakpoint *old in _breakpoints[path]) {
        for (NSString *identifier in old.browserIDs) [_browser send:@"Debugger.removeBreakpoint" params:@{ @"breakpointId": identifier } completion:nil];
    }
    NSMutableArray<OJBreakpoint *> *breakpoints = [NSMutableArray array];
    for (NSDictionary *each in wanted) {
        OJBreakpoint *breakpoint = [[OJBreakpoint alloc] init];
        breakpoint.identifier = ++_lastBreakpoint;
        breakpoint.line = [each[@"line"] integerValue];
        breakpoint.condition = [each[@"condition"] isKindOfClass:[NSString class]] ? each[@"condition"] : nil;
        breakpoint.browserIDs = [NSMutableArray array];
        [breakpoints addObject:breakpoint];
    }
    _breakpoints[path] = breakpoints;
    // in the scripts that are loaded now; in the others as each loads
    NSArray<NSArray *> *sources = _browser ? [self sourcesOfFile:path] : @[];
    __block NSUInteger left = sources.count * breakpoints.count;
    void (^answer)(void) = ^{
        [request respondWithBody:@{ @"breakpoints": [breakpoints valueForKey:@"protocolValue"] }];
    };
    if (!left) {
        answer();
        return;
    }
    for (NSArray *each in sources) {
        for (OJBreakpoint *breakpoint in breakpoints) {
            [self set:breakpoint ofSource:each[1] inScript:each[0] then:^{
                if (--left == 0) answer();
            }];
        }
    }
}

/// A script is about to run: its files' breakpoints are set in it first.
- (void)scriptWillRun:(NSString *)identifier {
    OJScript *script = _scripts[identifier ?: @""];
    NSMutableArray<void (^)(void (^)(void))> *work = [NSMutableArray array];
    NSMutableArray<OJBreakpoint *> *set = [NSMutableArray array];
    for (NSString *source in script.map.sources) {
        NSString *path = _breakpoints.count ? [_files fileOfSource:source ofMap:script.map scriptURL:script.URL] : nil;
        for (OJBreakpoint *breakpoint in path ? [self breakpointsOfFile:path] : @[]) {
            [set addObject:breakpoint];
            [work addObject:^(void (^then)(void)) { [self set:breakpoint ofSource:source inScript:script then:then]; }];
        }
    }
    __block NSUInteger left = work.count;
    void (^run)(void) = ^{
        for (OJBreakpoint *breakpoint in set) {
            [self->_connection sendEvent:@"breakpoint" body:@{ @"reason": @"changed", @"breakpoint": breakpoint.protocolValue }];
        }
        [self->_browser send:@"Debugger.resume" params:nil completion:nil];
    };
    if (!left) {
        [_browser send:@"Debugger.resume" params:nil completion:nil];
        return;
    }
    for (void (^each)(void (^)(void)) in work) {
        each(^{
            if (--left == 0) run();
        });
    }
}

/// The breakpoints of the file @a path, however its folder is named.
- (NSArray<OJBreakpoint *> *)breakpointsOfFile:(NSString *)path {
    NSArray<OJBreakpoint *> *breakpoints = _breakpoints[path];
    if (breakpoints) return breakpoints;
    NSString *resolved = path.stringByResolvingSymlinksInPath;
    for (NSString *each in _breakpoints) {
        if ([each.stringByResolvingSymlinksInPath isEqualToString:resolved]) return _breakpoints[each];
    }
    return @[];
}

- (void)setExceptionBreakpoints:(UDDAPRequest *)request {
    NSArray *filters = [request.arguments[@"filters"] isKindOfClass:[NSArray class]] ? request.arguments[@"filters"] : @[];
    NSString *state = [filters containsObject:@"all"] ? @"all" : [filters containsObject:@"uncaught"] ? @"uncaught" : @"none";
    _exceptions = state;
    [_browser send:@"Debugger.setPauseOnExceptions" params:@{ @"state": state } completion:nil];
    [request respondWithBody:nil];
}

// MARK: What the browser says

/// A value of the page as it is shown: its text, its type, and (an
/// object's) what its properties are asked by.
- (NSDictionary *)variableOfObject:(NSDictionary *)object {
    NSString *type = [object[@"type"] isKindOfClass:[NSString class]] ? object[@"type"] : @"undefined";
    NSString *subtype = object[@"subtype"], *description = object[@"description"], *text = nil;
    id value = object[@"value"];
    if ([type isEqualToString:@"string"]) text = [NSString stringWithFormat:@"\"%@\"", value ?: @""];
    else if ([type isEqualToString:@"undefined"]) text = @"undefined";
    else if ([subtype isEqual:@"null"]) text = @"null";
    else if ([type isEqualToString:@"boolean"]) text = [value boolValue] ? @"true" : @"false";
    else if (object[@"unserializableValue"]) text = [object[@"unserializableValue"] description];
    else if ([type isEqualToString:@"function"]) text = [description componentsSeparatedByString:@"\n"].firstObject ?: @"function";
    else text = description ?: [value description] ?: type;
    if (text.length > 400) text = [[text substringToIndex:400] stringByAppendingString:@"…"];
    NSInteger reference = 0;
    NSString *identifier = object[@"objectId"];
    if ([identifier isKindOfClass:[NSString class]] && [type isEqualToString:@"object"]) reference = [self handleOfObject:identifier];
    return @{ @"value": text, @"type": [object[@"className"] isKindOfClass:[NSString class]] ? object[@"className"] : type,
              @"variablesReference": @(reference) };
}

- (NSInteger)handleOfObject:(NSString *)identifier {
    [_handles addObject:identifier];
    return (NSInteger)_handles.count;
}

/// What a console call or an exception says, as text.
- (NSString *)textOfObject:(NSDictionary *)object {
    if ([object[@"type"] isEqual:@"string"]) return [object[@"value"] description] ?: @"";
    return [object[@"description"] isKindOfClass:[NSString class]] ? object[@"description"] : [self variableOfObject:object][@"value"];
}

- (void)browserEvent:(NSString *)method params:(NSDictionary *)params {
    if ([method isEqualToString:@"Debugger.scriptParsed"]) {
        OJScript *script = [[OJScript alloc] init];
        script.identifier = params[@"scriptId"];
        script.URL = [params[@"url"] isKindOfClass:[NSString class]] ? params[@"url"] : @"";
        NSString *map = params[@"sourceMapURL"];
        if ([map isKindOfClass:[NSString class]] && map.length) script.map = [OJSourceMap sourceMapOfURL:map scriptURL:script.URL];
        if (script.identifier) _scripts[script.identifier] = script;
        if (script.identifier && !script.map && [_files frameworkOfScriptURL:script.URL file:NULL]) {
            [_browser send:@"Debugger.setBlackboxedRanges"
                    params:@{ @"scriptId": script.identifier, @"positions": @[ @{ @"lineNumber": @0, @"columnNumber": @0 } ] } completion:nil];
        }
    } else if (_inspectorPort && [method isEqualToString:@"Runtime.executionContextDestroyed"]) {
        // Node's run is over: it waits for the debugger to let go before it ends
        [_browser stop];
        [self browserDidClose];
    } else if ([method isEqualToString:@"Runtime.executionContextsCleared"]) {
        // the page went (reloaded): its scripts and what was set in them with it
        [_scripts removeAllObjects];
        for (NSArray<OJBreakpoint *> *breakpoints in _breakpoints.allValues) {
            for (OJBreakpoint *breakpoint in breakpoints) [breakpoint.browserIDs removeAllObjects];
        }
    } else if ([method isEqualToString:@"Debugger.paused"]) {
        [self didPause:params];
    } else if ([method isEqualToString:@"Debugger.resumed"]) {
        _frames = nil;
        [_handles removeAllObjects];
        if (_reported) [_connection sendEvent:@"continued" body:@{ @"threadId": @1, @"allThreadsContinued": @YES }];
        _reported = NO;
    } else if ([method isEqualToString:@"Runtime.consoleAPICalled"]) {
        NSMutableArray<NSString *> *words = [NSMutableArray array];
        for (NSDictionary *argument in params[@"args"]) [words addObject:[self textOfObject:argument]];
        NSString *kind = params[@"type"];
        [self say:[words componentsJoinedByString:@" "] category:[kind isEqual:@"error"] || [kind isEqual:@"assert"] ? @"stderr" : @"stdout"];
    } else if ([method isEqualToString:@"Runtime.exceptionThrown"]) {
        NSDictionary *details = params[@"exceptionDetails"];
        NSDictionary *exception = details[@"exception"];
        [self say:exception ? [self textOfObject:exception] : ([details[@"text"] description] ?: @"Exception") category:@"stderr"];
    }
}

- (void)didPause:(NSDictionary *)params {
    NSString *reason = params[@"reason"];
    if ([reason isEqual:@"instrumentation"]) {
        [self scriptWillRun:[params valueForKeyPath:@"data.scriptId"]];
        return;
    }
    if (_inspectorPort && [reason isEqual:@"Break on start"]) {
        // Node's --inspect-brk waits at its first line: the breakpoints are what stop it
        [_browser send:@"Debugger.resume" params:nil completion:nil];
        return;
    }
    NSArray<NSDictionary *> *frames = [params[@"callFrames"] isKindOfClass:[NSArray class]] ? params[@"callFrames"] : @[];
    NSArray *hit = [params[@"hitBreakpoints"] isKindOfClass:[NSArray class]] ? params[@"hitBreakpoints"] : @[];
    BOOL stepped = _step != nil;
    if (stepped && !hit.count && frames.count == _stepDepth && _stepRepeats < 50) {
        // a line of Objective-J is several statements of JavaScript: a step is to its next line
        NSString *path = nil;
        NSUInteger line = 0, column = 0;
        if ([self getPath:&path line:&line column:&column ofLocation:frames.firstObject[@"location"]]
            && line == _stepLine && [path isEqualToString:_stepFile]) {
            _stepRepeats++;
            _frames = frames;
            [_browser send:_step params:nil completion:nil];
            return;
        }
    }
    _step = nil;
    _frames = frames;
    [_handles removeAllObjects];
    _reported = YES;
    NSMutableDictionary *body = [@{ @"threadId": @1, @"allThreadsStopped": @YES } mutableCopy];
    if (hit.count) {
        body[@"reason"] = @"breakpoint";
    } else if ([reason isEqual:@"exception"] || [reason isEqual:@"promiseRejection"]) {
        body[@"reason"] = @"exception";
        NSDictionary *thrown = [params[@"data"] isKindOfClass:[NSDictionary class]] ? params[@"data"] : nil;
        NSString *said = thrown ? [[self textOfObject:thrown] componentsSeparatedByString:@"\n"].firstObject : nil;
        if (said.length) {
            body[@"description"] = said;
            body[@"text"] = said;
        }
    } else {
        body[@"reason"] = stepped ? @"step" : @"pause";
    }
    [_connection sendEvent:@"stopped" body:body];
}

// MARK: Where it is stopped

- (void)threads:(UDDAPRequest *)request {
    [request respondWithBody:@{ @"threads": @[ @{ @"id": @1, @"name": @"Main" } ] }];
}

- (void)stackTrace:(UDDAPRequest *)request {
    NSMutableArray<NSDictionary *> *frames = [NSMutableArray array];
    NSUInteger number = 0;
    for (NSDictionary *frame in _frames) {
        number++;
        NSDictionary *location = frame[@"location"];
        OJScript *script = _scripts[location[@"scriptId"] ?: @""];
        NSString *name = [frame[@"functionName"] isKindOfClass:[NSString class]] && [frame[@"functionName"] length]
            ? [OJDebugAdapter nameOfFunction:frame[@"functionName"]] : @"(anonymous)";
        NSString *path = nil;
        NSUInteger line = 0, column = 0;
        if ([self getPath:&path line:&line column:&column ofLocation:location]) {
            [frames addObject:@{ @"id": @(number), @"name": name, @"line": @(line + 1), @"column": @(column + 1),
                                 @"source": @{ @"name": path.lastPathComponent, @"path": path } }];
            continue;
        }
        // not the project's: the script itself, as the browser has it
        NSString *shown = script.URL.length ? script.URL.lastPathComponent : @"(script)";
        [frames addObject:@{ @"id": @(number), @"name": name, @"line": @([location[@"lineNumber"] integerValue] + 1),
                             @"column": @([location[@"columnNumber"] integerValue] + 1), @"presentationHint": @"subtle",
                             @"source": @{ @"name": shown, @"sourceReference": @([location[@"scriptId"] integerValue]),
                                           @"presentationHint": @"deemphasize" } }];
    }
    NSUInteger start = MIN((NSUInteger)MAX([request.arguments[@"startFrame"] integerValue], 0), frames.count);
    NSInteger levels = [request.arguments[@"levels"] integerValue];
    NSUInteger count = levels > 0 ? MIN((NSUInteger)levels, frames.count - start) : frames.count - start;
    [request respondWithBody:@{ @"stackFrames": [frames subarrayWithRange:NSMakeRange(start, count)], @"totalFrames": @(frames.count) }];
}

- (void)source:(UDDAPRequest *)request {
    NSInteger reference = [request.arguments[@"sourceReference"] integerValue] ?: [[request.arguments valueForKeyPath:@"source.sourceReference"] integerValue];
    [_browser send:@"Debugger.getScriptSource" params:@{ @"scriptId": [NSString stringWithFormat:@"%ld", (long)reference] }
        completion:^(NSDictionary *result, NSString *said) {
            if (result[@"scriptSource"]) [request respondWithBody:@{ @"content": result[@"scriptSource"], @"mimeType": @"text/javascript" }];
            else [request failWithMessage:said ?: @"The script is gone."];
        }];
}

- (NSDictionary *)frameOfRequest:(UDDAPRequest *)request {
    NSInteger number = [request.arguments[@"frameId"] integerValue];
    return number >= 1 && number <= (NSInteger)_frames.count ? _frames[(NSUInteger)number - 1] : nil;
}

- (void)scopes:(UDDAPRequest *)request {
    NSDictionary<NSString *, NSString *> *names = @{ @"local": @"Local", @"closure": @"Closure", @"block": @"Block", @"catch": @"Catch",
                                                     @"script": @"Script", @"global": @"Global", @"with": @"With", @"module": @"Module" };
    NSMutableArray<NSDictionary *> *scopes = [NSMutableArray array];
    for (NSDictionary *scope in [self frameOfRequest:request][@"scopeChain"]) {
        NSString *identifier = [scope valueForKeyPath:@"object.objectId"], *type = scope[@"type"];
        if (![identifier isKindOfClass:[NSString class]]) continue;
        BOOL global = [type isEqual:@"global"];
        [scopes addObject:@{ @"name": names[type ?: @""] ?: @"Scope", @"variablesReference": @([self handleOfObject:identifier]),
                             @"expensive": @(global), @"presentationHint": [type isEqual:@"local"] ? @"locals" : @"registers" }];
    }
    [request respondWithBody:@{ @"scopes": scopes }];
}

- (void)variables:(UDDAPRequest *)request {
    NSInteger reference = [request.arguments[@"variablesReference"] integerValue];
    if (reference < 1 || reference > (NSInteger)_handles.count) {
        [request respondWithBody:@{ @"variables": @[] }];
        return;
    }
    [_browser send:@"Runtime.getProperties" params:@{ @"objectId": _handles[(NSUInteger)reference - 1], @"ownProperties": @YES }
        completion:^(NSDictionary *result, NSString *said) {
            NSMutableArray<NSMutableDictionary *> *variables = [NSMutableArray array];
            for (NSDictionary *property in result[@"result"]) {
                NSDictionary *value = property[@"value"];
                if (![value isKindOfClass:[NSDictionary class]] || ![property[@"name"] isKindOfClass:[NSString class]]) continue;
                NSMutableDictionary *variable = [[self variableOfObject:value] mutableCopy];
                variable[@"name"] = property[@"name"];
                [variables addObject:variable];
            }
            // an Objective-J object is shown as its class, which its isa names:
            // a compressed runtime's constructors all have one name
            [self->_browser send:@"Runtime.callFunctionOn"
                          params:@{ @"objectId": self->_handles[(NSUInteger)reference - 1], @"returnByValue": @YES, @"silent": @YES,
                                    @"functionDeclaration": [OJDebugAdapter classNamesFunction] }
                      completion:^(NSDictionary *named, NSString *failed) {
                          NSDictionary *names = [named valueForKeyPath:@"result.value"];
                          if ([names isKindOfClass:[NSDictionary class]]) {
                              for (NSMutableDictionary *variable in variables) {
                                  NSString *name = names[variable[@"name"]];
                                  if ([name isKindOfClass:[NSString class]] && name.length) variable[@"value"] = name;
                              }
                          }
                          [request respondWithBody:@{ @"variables": variables }];
                      }];
        }];
}

+ (NSString *)classNamesFunction {
    return @"function () {"
           @"  var names = {}, keys = Object.getOwnPropertyNames(this);"
           @"  for (var i = 0; i < keys.length; i++) {"
           @"    try {"
           @"      var value = this[keys[i]];"
           @"      if (value && typeof value === 'object' && value.isa && typeof value.isa.name === 'string') names[keys[i]] = value.isa.name;"
           @"    } catch (e) {}"
           @"  }"
           @"  return names;"
           @"}";
}

- (void)evaluate:(UDDAPRequest *)request {
    NSString *expression = [request.arguments[@"expression"] isKindOfClass:[NSString class]] ? request.arguments[@"expression"] : @"";
    [self evaluate:expression inFrame:[self frameOfRequest:request] request:request retried:NO];
}

/// @a expression is JavaScript, as the page's code is where it is stopped.
/// A name that is none there is tried as an instance variable of self.
- (void)evaluate:(NSString *)expression inFrame:(NSDictionary *)frame request:(UDDAPRequest *)request retried:(BOOL)retried {
    if (!_browser) {
        [request failWithMessage:@"Nothing is being debugged."];
        return;
    }
    NSMutableDictionary *params = [@{ @"expression": expression, @"objectGroup": @"objj-dap", @"silent": @YES,
                                      @"includeCommandLineAPI": @([request.arguments[@"context"] isEqual:@"repl"]) } mutableCopy];
    if (frame[@"callFrameId"]) params[@"callFrameId"] = frame[@"callFrameId"];
    [_browser send:frame ? @"Debugger.evaluateOnCallFrame" : @"Runtime.evaluate" params:params completion:^(NSDictionary *result, NSString *said) {
        NSDictionary *details = result[@"exceptionDetails"];
        if (!result || details) {
            NSString *thrown = [[details valueForKeyPath:@"exception.description"] isKindOfClass:[NSString class]]
                ? [[details valueForKeyPath:@"exception.description"] componentsSeparatedByString:@"\n"].firstObject : nil;
            NSCharacterSet *other = [NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_$"].invertedSet;
            BOOL name = expression.length && [expression rangeOfCharacterFromSet:other].location == NSNotFound;
            if (frame && name && !retried && [thrown hasPrefix:@"ReferenceError"]) {
                [self evaluate:[@"self." stringByAppendingString:expression] inFrame:frame request:request retried:YES];
                return;
            }
            [request failWithMessage:thrown ?: said ?: [details[@"text"] description] ?: @"It could not be evaluated."];
            return;
        }
        NSDictionary *variable = [self variableOfObject:result[@"result"] ?: @{}];
        NSString *object = [result valueForKeyPath:@"result.objectId"];
        void (^answer)(NSString *) = ^(NSString *value) {
            [request respondWithBody:@{ @"result": value, @"type": variable[@"type"], @"variablesReference": variable[@"variablesReference"] }];
        };
        if (![object isKindOfClass:[NSString class]]) {
            answer(variable[@"value"]);
            return;
        }
        // an Objective-J object as its class, as the variables show it
        [self->_browser send:@"Runtime.callFunctionOn"
                      params:@{ @"objectId": object, @"returnByValue": @YES, @"silent": @YES,
                                @"functionDeclaration": @"function () { return this && this.isa && typeof this.isa.name === 'string' ? this.isa.name : ''; }" }
                  completion:^(NSDictionary *named, NSString *failed) {
                      NSString *name = [named valueForKeyPath:@"result.value"];
                      answer([name isKindOfClass:[NSString class]] && name.length ? name : variable[@"value"]);
                  }];
    }];
}

// MARK: Going on

- (void)send:(NSString *)command for:(UDDAPRequest *)request {
    if (!_browser) {
        [request failWithMessage:@"Nothing is being debugged."];
        return;
    }
    [_browser send:command params:nil completion:^(NSDictionary *result, NSString *said) {
        if (result) [request respondWithBody:@{ @"allThreadsContinued": @YES }];
        else [request failWithMessage:said ?: @"The browser did not take it."];
    }];
}

/// A step from the line it is stopped at, which the next stop is compared with.
- (void)step:(NSString *)command for:(UDDAPRequest *)request {
    NSString *path = nil;
    NSUInteger line = 0, column = 0;
    _step = command;
    _stepRepeats = 0;
    _stepDepth = _frames.count;
    _stepFile = _frames.count && [self getPath:&path line:&line column:&column ofLocation:_frames.firstObject[@"location"]] ? path : nil;
    _stepLine = line;
    [self send:command for:request];
}

- (void)resume:(UDDAPRequest *)request {
    _step = nil;
    [self send:@"Debugger.resume" for:request];
}

- (void)next:(UDDAPRequest *)request {
    [self step:@"Debugger.stepOver" for:request];
}

- (void)stepIn:(UDDAPRequest *)request {
    [self step:@"Debugger.stepInto" for:request];
}

- (void)stepOut:(UDDAPRequest *)request {
    [self step:@"Debugger.stepOut" for:request];
    _stepFile = nil;
}

- (void)pause:(UDDAPRequest *)request {
    _step = nil;
    [self send:@"Debugger.pause" for:request];
}

@end
