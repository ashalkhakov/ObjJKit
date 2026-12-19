//
//  OJBrowser.m
//  objj-dap
//

#import "OJBrowser.h"
#import "OJWebSocket.h"

@implementation OJBrowser {
    NSString *_path;
    dispatch_queue_t _queue;
    NSTask *_task;
    NSString *_profile;
    OJWebSocket *_socket;
    NSString *_session;                 // the page's, which commands go to
    uint16_t _inspectorPort;            // Node's: where its inspector listens
    NSInteger _lastID;
    NSMutableDictionary<NSNumber *, void (^)(NSDictionary *, NSString *)> *_waiting;
    BOOL _stopped;
}

+ (NSArray<NSString *> *)pathsInFolders:(NSArray<NSString *> *)folders applications:(NSArray<NSString *> *)applications {
    NSFileManager *files = [NSFileManager defaultManager];
    NSMutableArray<NSString *> *candidates = [NSMutableArray array];
#if defined(__APPLE__)
    for (NSString *name in @[ @"Google Chrome", @"Chromium", @"Microsoft Edge", @"Brave Browser" ]) {
        for (NSString *folder in applications) {
            [candidates addObject:[NSString stringWithFormat:@"%@/%@.app/Contents/MacOS/%@", folder, name, name]];
        }
    }
#elif defined(_WIN32)
    for (NSString *inside in @[ @"Google/Chrome/Application/chrome.exe", @"Chromium/Application/chrome.exe",
                                @"Microsoft/Edge/Application/msedge.exe", @"BraveSoftware/Brave-Browser/Application/brave.exe" ]) {
        for (NSString *folder in applications) [candidates addObject:[folder stringByAppendingPathComponent:inside]];
    }
#else
    (void)applications;
#endif
    for (NSString *name in @[ @"google-chrome", @"google-chrome-stable", @"chromium", @"chromium-browser", @"microsoft-edge", @"brave-browser" ]) {
        for (NSString *folder in folders) {
#if defined(_WIN32)
            [candidates addObject:[[folder stringByAppendingPathComponent:name] stringByAppendingPathExtension:@"exe"]];
#else
            [candidates addObject:[folder stringByAppendingPathComponent:name]];
#endif
        }
    }
    NSMutableArray<NSString *> *found = [NSMutableArray array];
    for (NSString *candidate in candidates) {
        BOOL directory = NO;
        if ([files fileExistsAtPath:candidate isDirectory:&directory] && !directory && [files isExecutableFileAtPath:candidate]
            && ![found containsObject:candidate]) [found addObject:candidate];
    }
    return found;
}

+ (NSArray<NSString *> *)installedPaths {
    NSDictionary<NSString *, NSString *> *environment = [NSProcessInfo processInfo].environment;
#if defined(_WIN32)
    NSString *separator = @";";
#else
    NSString *separator = @":";
#endif
    NSMutableArray<NSString *> *folders = [NSMutableArray array], *applications = [NSMutableArray array];
    for (NSString *folder in [environment[@"PATH"] ?: @"" componentsSeparatedByString:separator]) {
        if (folder.length) [folders addObject:folder];
    }
#if defined(__APPLE__)
    [applications addObject:@"/Applications"];
    [applications addObject:[NSHomeDirectory() stringByAppendingPathComponent:@"Applications"]];
#elif defined(_WIN32)
    for (NSString *key in @[ @"ProgramFiles", @"ProgramFiles(x86)", @"LOCALAPPDATA" ]) {
        if (environment[key].length) [applications addObject:environment[key]];
    }
#endif
    return [self pathsInFolders:folders applications:applications];
}

+ (NSArray<NSString *> *)commandOpeningURL:(NSString *)url {
#if defined(__APPLE__)
    return @[ @"/usr/bin/open", url ];
#elif defined(_WIN32)
    NSString *shell = [NSProcessInfo processInfo].environment[@"ComSpec"] ?: @"cmd.exe";
    return @[ shell, @"/c", @"start", @"", url ];
#else
    return @[ @"/usr/bin/env", @"xdg-open", url ];
#endif
}

- (instancetype)initWithPath:(NSString *)path queue:(dispatch_queue_t)queue {
    if (!(self = [super init])) return nil;
    _path = [path copy];
    _queue = queue;
    _waiting = [NSMutableDictionary dictionary];
    return self;
}

- (instancetype)initWithInspectorPort:(uint16_t)port queue:(dispatch_queue_t)queue {
    if (!(self = [self initWithPath:@"node" queue:queue])) return nil;
    _inspectorPort = port;
    return self;
}

static NSError *OJBrowserError(NSString *said) {
    return [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadUnknownError userInfo:@{ NSLocalizedDescriptionKey: said }];
}

/// A command sent on the connection itself, or (@a session) to the page;
/// its answer waited for, as starting is done before anything else is.
- (NSDictionary *)answerOf:(NSString *)method params:(NSDictionary *)params session:(NSString *)session error:(NSError **)error {
    NSMutableDictionary *message = [@{ @"id": @(++_lastID), @"method": method, @"params": params ?: @{} } mutableCopy];
    if (session) message[@"sessionId"] = session;
    NSData *data = [NSJSONSerialization dataWithJSONObject:message options:0 error:NULL];
    BOOL sent = [_socket sendText:[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding]];
    while (sent) {
        NSString *text = [_socket readText];
        if (!text) break;
        NSDictionary *answer = [NSJSONSerialization JSONObjectWithData:[text dataUsingEncoding:NSUTF8StringEncoding] options:0 error:NULL];
        if (![answer isKindOfClass:[NSDictionary class]] || ![answer[@"id"] isEqual:message[@"id"]]) continue;
        if (answer[@"result"]) return answer[@"result"];
        if (error) *error = OJBrowserError([NSString stringWithFormat:@"%@: %@", method, [answer valueForKeyPath:@"error.message"] ?: @"failed"]);
        return nil;
    }
    if (error) *error = OJBrowserError([NSString stringWithFormat:@"%@ did not answer %@.", _path.lastPathComponent, method]);
    return nil;
}

/// Node's inspector: its one target's WebSocket, which /json/list names.
- (BOOL)connectToInspector:(NSError **)error {
    NSURL *list = [NSURL URLWithString:[NSString stringWithFormat:@"http://127.0.0.1:%u/json/list", _inspectorPort]];
    NSData *data = [NSData dataWithContentsOfURL:list];
    id targets = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
    NSString *address = [targets isKindOfClass:[NSArray class]] && [targets count] && [[targets firstObject] isKindOfClass:[NSDictionary class]]
                      ? [targets firstObject][@"webSocketDebuggerUrl"] : nil;
    NSURL *URL = [address isKindOfClass:[NSString class]] ? [NSURL URLWithString:address] : nil;
    NSError *problem = nil;
    if (URL.path.length) _socket = [OJWebSocket socketToLocalPort:_inspectorPort path:URL.path error:&problem];
    if (!_socket) {
        if (error) *error = problem ?: OJBrowserError([NSString stringWithFormat:@"Nothing on port %u is Node's inspector.", _inspectorPort]);
        [self stop];
        return NO;
    }
    [NSThread detachNewThreadSelector:@selector(readMessages:) toTarget:self withObject:_socket];
    return YES;
}

- (BOOL)start:(NSError **)error {
    if (_inspectorPort) return [self connectToInspector:error];
    NSFileManager *files = [NSFileManager defaultManager];
    _profile = [NSTemporaryDirectory() stringByAppendingPathComponent:[@"objj-dap-" stringByAppendingString:[NSUUID UUID].UUIDString]];
    [files createDirectoryAtPath:_profile withIntermediateDirectories:YES attributes:nil error:NULL];
    // the port is the browser's choice: it writes it into its profile
    NSMutableArray<NSString *> *arguments = [@[ @"--remote-debugging-port=0", [@"--user-data-dir=" stringByAppendingString:_profile],
                                                @"--no-first-run", @"--no-default-browser-check" ] mutableCopy];
    if (_headless) [arguments addObject:@"--headless=new"];
    [arguments addObject:@"about:blank"];
    _task = [[NSTask alloc] init];
    _task.launchPath = _path;
    _task.arguments = arguments;
    _task.standardInput = [NSFileHandle fileHandleWithNullDevice];
    _task.standardOutput = [NSFileHandle fileHandleWithNullDevice];
    _task.standardError = [NSFileHandle fileHandleWithNullDevice];
    @try {
        [_task launch];
    } @catch (NSException *exception) {
        if (error) *error = OJBrowserError([NSString stringWithFormat:@"%@ did not start: %@", _path, exception.reason]);
        [self stop];
        return NO;
    }
    NSString *active = [_profile stringByAppendingPathComponent:@"DevToolsActivePort"];
    NSArray<NSString *> *lines = nil;
    for (int i = 0; i < 300 && lines.count < 2 && _task.isRunning; i++) {
        [NSThread sleepForTimeInterval:0.1];
        lines = [[NSString stringWithContentsOfFile:active encoding:NSUTF8StringEncoding error:NULL]
                 componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]];
    }
    NSError *problem = nil;
    if (lines.count < 2 || lines[0].integerValue <= 0) {
        problem = OJBrowserError([NSString stringWithFormat:@"%@ did not say where its DevTools are.", _path.lastPathComponent]);
    } else {
        _socket = [OJWebSocket socketToLocalPort:(uint16_t)lines[0].integerValue path:lines[1] error:&problem];
    }
    // its page: the one it opened, attached to with a session of its own
    NSString *page = nil;
    if (_socket) {
        for (int i = 0; i < 50 && !page && !problem; i++) {
            NSDictionary *targets = [self answerOf:@"Target.getTargets" params:nil session:nil error:&problem];
            for (NSDictionary *target in targets[@"targetInfos"]) {
                if ([target[@"type"] isEqual:@"page"]) page = page ?: target[@"targetId"];
            }
            if (!page) [NSThread sleepForTimeInterval:0.1];
        }
        if (!page && !problem) problem = OJBrowserError([NSString stringWithFormat:@"%@ opened no page.", _path.lastPathComponent]);
    }
    if (page) {
        _session = [[self answerOf:@"Target.attachToTarget" params:@{ @"targetId": page, @"flatten": @YES } session:nil error:&problem][@"sessionId"] copy];
    }
    if (!_session) {
        if (error) *error = problem ?: OJBrowserError([NSString stringWithFormat:@"%@ gave no session of its page.", _path.lastPathComponent]);
        [self stop];
        return NO;
    }
    [NSThread detachNewThreadSelector:@selector(readMessages:) toTarget:self withObject:_socket];
    return YES;
}

/// What the browser says, each message handled on the queue; at the
/// connection's end, the close.
- (void)readMessages:(OJWebSocket *)socket {
    @autoreleasepool {
        for (;;) {
            @autoreleasepool {
                NSString *text = [socket readText];
                if (!text) break;
                NSDictionary *message = [NSJSONSerialization JSONObjectWithData:[text dataUsingEncoding:NSUTF8StringEncoding] options:0 error:NULL];
                if (![message isKindOfClass:[NSDictionary class]]) continue;
                dispatch_async(_queue, ^{ [self handle:message]; });
            }
        }
        dispatch_async(_queue, ^{ [self didClose]; });
    }
}

- (void)handle:(NSDictionary *)message {
    if (_stopped) return;
    NSNumber *number = message[@"id"];
    if (number) {
        void (^completion)(NSDictionary *, NSString *) = _waiting[number];
        [_waiting removeObjectForKey:number];
        if (!completion) return;
        NSDictionary *result = message[@"result"];
        completion(result, result ? nil : ([message valueForKeyPath:@"error.message"] ?: @"failed"));
        return;
    }
    NSString *method = message[@"method"];
    // the page's own events, and the browser's word that the page is gone
    if ([method isEqual:@"Target.detachedFromTarget"] || [method isEqual:@"Target.targetDestroyed"]) {
        if (!message[@"sessionId"]) [self didClose];
        return;
    }
    if ((_session && ![message[@"sessionId"] isEqual:_session]) || ![method isKindOfClass:[NSString class]]) return;
    if (_eventHandler) _eventHandler(method, [message[@"params"] isKindOfClass:[NSDictionary class]] ? message[@"params"] : @{});
}

- (void)didClose {
    if (_stopped) return;
    void (^handler)(void) = _closeHandler;
    [self stop];
    if (handler) handler();
}

- (void)send:(NSString *)method params:(NSDictionary *)params completion:(void (^)(NSDictionary *, NSString *))completion {
    if (_stopped || !_socket) {
        if (completion) completion(nil, @"The browser is gone.");
        return;
    }
    NSNumber *number = @(++_lastID);
    if (completion) _waiting[number] = [completion copy];
    NSMutableDictionary *message = [@{ @"id": number, @"method": method, @"params": params ?: @{} } mutableCopy];
    if (_session) message[@"sessionId"] = _session;
    NSData *data = [NSJSONSerialization dataWithJSONObject:message options:0 error:NULL];
    if (![_socket sendText:[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding]] && completion) {
        [_waiting removeObjectForKey:number];
        completion(nil, @"The browser is gone.");
    }
}

- (void)stop {
    if (_stopped) return;
    _stopped = YES;
    // asked to close, so it leaves no crash to restore; then ended
    if (_socket && _task) {
        NSData *data = [NSJSONSerialization dataWithJSONObject:@{ @"id": @(++_lastID), @"method": @"Browser.close" } options:0 error:NULL];
        [_socket sendText:[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding]];
    }
    for (int i = 0; i < 20 && _task.isRunning && _socket; i++) [NSThread sleepForTimeInterval:0.05];
    [_socket close];
    @try {
        if (_task.isRunning) [_task terminate];
    } @catch (NSException *exception) {
    }
    NSArray *waiting = _waiting.allValues;
    [_waiting removeAllObjects];
    for (void (^completion)(NSDictionary *, NSString *) in waiting) completion(nil, @"The browser is gone.");
    // (its files are let go of a moment after it ends)
    NSFileManager *files = [NSFileManager defaultManager];
    for (int i = 0; i < 20 && _profile && [files fileExistsAtPath:_profile] && ![files removeItemAtPath:_profile error:NULL]; i++) {
        [NSThread sleepForTimeInterval:0.1];
    }
}

@end
