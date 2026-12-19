//
//  OJUBrowserDebugger.h
//  Objective-J, the UDCode extension
//
//  UDCode's debugger of a Cappuccino application: objj-dap, in the bundle,
//  which serves the project's folder and opens its page in a browser. Run
//  Without Debugging is the same launch (noDebug): the page in the user's
//  own browser. An attach is to Node's inspector, running the tests.
//

#import <UDCodeKit/UDCodeKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Its name in a project's settings ("debugger").
extern NSString *const OJUBrowserDebuggerName;

@interface OJUBrowserDebugger : UDDebugger

/// What it runs of the program at @a path, a page: the file itself, where
/// it is there (UDCode's own debuggers run a program the build made, on
/// Windows hello.exe for hello).
+ (nullable NSString *)programAtPath:(NSString *)path;

@end

NS_ASSUME_NONNULL_END
