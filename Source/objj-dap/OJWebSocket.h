//
//  OJWebSocket.h
//  objj-dap
//
//  A WebSocket (RFC 6455) to a server on this machine, as a browser's
//  DevTools endpoint is: text messages sent and read. Reading blocks, so
//  it is done on a thread of its own; sending is safe from any.
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// A port of this machine nothing listens on now; 0: none could be had.
extern uint16_t OJFreeLocalPort(void);
/// Whether something accepts connections on @a port of this machine.
extern BOOL OJLocalPortAccepts(uint16_t port);

@interface OJWebSocket : NSObject

/// ws://127.0.0.1:@a port @a path, connected and upgraded; nil: it could
/// not be (@a error says).
+ (nullable instancetype)socketToLocalPort:(uint16_t)port path:(NSString *)path error:(NSError **)error;
- (instancetype)init NS_UNAVAILABLE;

/// NO: it is closed.
- (BOOL)sendText:(NSString *)text;
/// The next text message, waited for; nil: it closed.
- (nullable NSString *)readText;
- (void)close;

@end

NS_ASSUME_NONNULL_END
