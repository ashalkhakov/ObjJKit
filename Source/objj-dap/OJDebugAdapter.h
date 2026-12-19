//
//  OJDebugAdapter.h
//  objj-dap
//
//  The debug adapter of a Cappuccino application in a browser: the Debug
//  Adapter Protocol on one side, the browser's DevTools protocol on the
//  other. A launch serves the project's folder and opens its page: in a
//  browser of its own that it debugs, or (noDebug) in the user's. An
//  attach is to Node's inspector, of a process that runs the project's
//  tests and waits for it on a port.
//

#import <Foundation/Foundation.h>
#import <LSPServerKit/LSPServerKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface OJDebugAdapter : NSObject

- (instancetype)initWithQueue:(dispatch_queue_t)queue output:(FILE *)output;
- (instancetype)init NS_UNAVAILABLE;

@property (nonatomic, readonly) UDDAPConnection *connection;
/// Its browser shows no window (tests).
@property (nonatomic) BOOL headless;
/// The session is over (disconnect answered): the process may end.
@property (nonatomic, copy, nullable) void (^endHandler)(void);

/// Ends what a launch started: the browser it debugs and the server.
- (void)end;

/// What a compiled method's function is called in a stack: the message it
/// answers ("$AppController__applicationDidFinishLaunching_" is
/// "[AppController applicationDidFinishLaunching:]"); any other name as it is.
+ (NSString *)nameOfFunction:(NSString *)function;

@end

NS_ASSUME_NONNULL_END
