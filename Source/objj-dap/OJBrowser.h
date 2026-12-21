//
//  OJBrowser.h
//  objj-dap
//
//  A browser that speaks the Chrome DevTools Protocol (Chrome, Chromium,
//  Edge, Brave), started for one debugging session: its own profile, one
//  page, commands sent to the page and its events delivered. Or Node's
//  inspector, which speaks the same, of a process started by another.
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface OJBrowser : NSObject

/// The browsers of this kind on this machine, the first the one to use.
+ (NSArray<NSString *> *)installedPaths;
/// The same, looked for in @a folders (PATH's) and @a applications
/// (where applications are installed) and nowhere else.
+ (NSArray<NSString *> *)pathsInFolders:(NSArray<NSString *> *)folders applications:(NSArray<NSString *> *)applications;
/// The command that opens @a url in the user's own browser, which is not
/// debugged.
+ (NSArray<NSString *> *)commandOpeningURL:(NSString *)url;

/// The browser at @a path; what it answers and its events come on @a queue.
- (instancetype)initWithPath:(NSString *)path queue:(dispatch_queue_t)queue;
/// The inspector of the Node process that listens on @a port of this
/// machine, which it neither starts nor ends.
- (instancetype)initWithInspectorPort:(uint16_t)port queue:(dispatch_queue_t)queue;
- (instancetype)init NS_UNAVAILABLE;

/// No window (tests).
@property (nonatomic) BOOL headless;
/// A page's event: its method ("Debugger.paused") and params.
@property (nonatomic, copy, nullable) void (^eventHandler)(NSString *method, NSDictionary *params);
/// It ended: quit by the user, or gone.
@property (nonatomic, copy, nullable) void (^closeHandler)(void);

/// Starts it on an empty page and connects to the page (Node's: connects
/// to its inspector). NO: it did not start or did not answer (@a error says).
- (BOOL)start:(NSError **)error;
/// A command to the page; @a completion gets its result, or nil and what
/// the browser said was wrong.
- (void)send:(NSString *)method params:(nullable NSDictionary *)params
  completion:(nullable void (^)(NSDictionary *_Nullable result, NSString *_Nullable problem))completion;
/// Ends it, and removes its profile (Node's: lets go of it).
- (void)stop;

@end

NS_ASSUME_NONNULL_END
