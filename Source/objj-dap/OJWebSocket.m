//
//  OJWebSocket.m
//  objj-dap
//

#import "OJWebSocket.h"

#if defined(_WIN32)
#include <winsock2.h>
#include <ws2tcpip.h>
typedef SOCKET OJSocket;
#define OJNoSocket INVALID_SOCKET
#define OJCloseSocket closesocket
#else
#include <sys/socket.h>
#include <netinet/in.h>
#include <netinet/tcp.h>
#include <arpa/inet.h>
#include <unistd.h>
#include <signal.h>
typedef int OJSocket;
#define OJNoSocket (-1)
#define OJCloseSocket close
#endif

static void OJStartSockets(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
#if defined(_WIN32)
        WSADATA data;
        WSAStartup(MAKEWORD(2, 2), &data);
#else
        // a write to a socket the other side closed is an error, not a signal
        signal(SIGPIPE, SIG_IGN);
#endif
    });
}

static struct sockaddr_in OJLocalAddress(uint16_t port) {
    struct sockaddr_in address;
    memset(&address, 0, sizeof address);
    address.sin_family = AF_INET;
    address.sin_port = htons(port);
    address.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    return address;
}

uint16_t OJFreeLocalPort(void) {
    OJStartSockets();
    OJSocket listener = socket(AF_INET, SOCK_STREAM, 0);
    if (listener == OJNoSocket) return 0;
    struct sockaddr_in address = OJLocalAddress(0);
    socklen_t length = sizeof address;
    uint16_t port = 0;
    if (bind(listener, (struct sockaddr *)&address, sizeof address) == 0
        && getsockname(listener, (struct sockaddr *)&address, &length) == 0) port = ntohs(address.sin_port);
    OJCloseSocket(listener);
    return port;
}

static OJSocket OJConnectedSocket(uint16_t port) {
    OJStartSockets();
    OJSocket connection = socket(AF_INET, SOCK_STREAM, 0);
    if (connection == OJNoSocket) return OJNoSocket;
    struct sockaddr_in address = OJLocalAddress(port);
    if (connect(connection, (struct sockaddr *)&address, sizeof address) != 0) {
        OJCloseSocket(connection);
        return OJNoSocket;
    }
    return connection;
}

BOOL OJLocalPortAccepts(uint16_t port) {
    OJSocket connection = OJConnectedSocket(port);
    if (connection == OJNoSocket) return NO;
    OJCloseSocket(connection);
    return YES;
}

@implementation OJWebSocket {
    OJSocket _socket;
    NSLock *_sending;
    BOOL _closed;
}

- (BOOL)writeBytes:(const void *)bytes length:(NSUInteger)length {
    const char *next = bytes;
    while (length > 0) {
        long sent = send(_socket, next, (int)MIN(length, (NSUInteger)1 << 20), 0);
        if (sent <= 0) return NO;
        next += sent;
        length -= (NSUInteger)sent;
    }
    return YES;
}

- (BOOL)readBytes:(void *)bytes length:(NSUInteger)length {
    char *next = bytes;
    while (length > 0) {
        long got = recv(_socket, next, (int)MIN(length, (NSUInteger)1 << 20), 0);
        if (got <= 0) return NO;
        next += got;
        length -= (NSUInteger)got;
    }
    return YES;
}

+ (instancetype)socketToLocalPort:(uint16_t)port path:(NSString *)path error:(NSError **)error {
    OJWebSocket *socket = [[self alloc] initPrivate];
    NSString *problem = nil;
    socket->_socket = OJConnectedSocket(port);
    if (socket->_socket == OJNoSocket) {
        problem = [NSString stringWithFormat:@"Nothing answers on port %d.", port];
    } else {
        int on = 1;
        setsockopt(socket->_socket, IPPROTO_TCP, TCP_NODELAY, (const char *)&on, sizeof on);
        uint8_t random[16];
        [[NSUUID UUID] getUUIDBytes:random];
        NSString *key = [[NSData dataWithBytes:random length:16] base64EncodedStringWithOptions:0];
        // (no Origin: a browser's endpoint takes a client that is no page)
        NSString *request = [NSString stringWithFormat:@"GET %@ HTTP/1.1\r\nHost: 127.0.0.1:%d\r\nUpgrade: websocket\r\n"
                             @"Connection: Upgrade\r\nSec-WebSocket-Key: %@\r\nSec-WebSocket-Version: 13\r\n\r\n", path, port, key];
        NSData *sent = [request dataUsingEncoding:NSUTF8StringEncoding];
        NSMutableData *answer = [NSMutableData data];
        BOOL whole = [socket writeBytes:sent.bytes length:sent.length];
        // the answer's head, to its empty line
        while (whole && answer.length < 8192) {
            char c;
            if (![socket readBytes:&c length:1]) whole = NO;
            else [answer appendBytes:&c length:1];
            const char *bytes = answer.bytes;
            if (answer.length >= 4 && memcmp(bytes + answer.length - 4, "\r\n\r\n", 4) == 0) break;
        }
        NSString *head = [[NSString alloc] initWithData:answer encoding:NSISOLatin1StringEncoding] ?: @"";
        if (!whole || ![head hasPrefix:@"HTTP/1.1 101"]) {
            NSString *first = [head componentsSeparatedByString:@"\r\n"].firstObject;
            problem = [NSString stringWithFormat:@"Port %d does not take a WebSocket%@%@.", port, first.length ? @": " : @"", first ?: @""];
        }
    }
    if (problem) {
        [socket close];
        if (error) *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadUnknownError userInfo:@{ NSLocalizedDescriptionKey: problem }];
        return nil;
    }
    return socket;
}

- (instancetype)initPrivate {
    if (!(self = [super init])) return nil;
    _socket = OJNoSocket;
    _sending = [[NSLock alloc] init];
    return self;
}

- (void)dealloc {
    [self close];
}

- (void)close {
    @synchronized (self) {
        if (_closed) return;
        _closed = YES;
    }
    if (_socket != OJNoSocket) {
#if defined(_WIN32)
        shutdown(_socket, SD_BOTH);
#else
        shutdown(_socket, SHUT_RDWR);
#endif
        OJCloseSocket(_socket);
    }
}

/// One frame from here: masked, as a client's are.
- (BOOL)sendFrame:(uint8_t)opcode payload:(NSData *)payload {
    NSMutableData *frame = [NSMutableData dataWithCapacity:payload.length + 14];
    uint8_t head[10] = { (uint8_t)(0x80 | opcode) };
    NSUInteger length = payload.length, headLength = 2;
    if (length < 126) {
        head[1] = (uint8_t)(0x80 | length);
    } else if (length < 65536) {
        head[1] = 0x80 | 126;
        head[2] = (uint8_t)(length >> 8);
        head[3] = (uint8_t)length;
        headLength = 4;
    } else {
        head[1] = 0x80 | 127;
        for (int i = 0; i < 8; i++) head[2 + i] = (uint8_t)((uint64_t)length >> (8 * (7 - i)));
        headLength = 10;
    }
    [frame appendBytes:head length:headLength];
    uint8_t random[16], *mask = random;
    [[NSUUID UUID] getUUIDBytes:random];
    [frame appendBytes:mask length:4];
    NSUInteger start = frame.length;
    [frame appendData:payload];
    uint8_t *bytes = (uint8_t *)frame.mutableBytes + start;
    for (NSUInteger i = 0; i < length; i++) bytes[i] ^= mask[i & 3];
    [_sending lock];
    BOOL sent = !_closed && [self writeBytes:frame.bytes length:frame.length];
    [_sending unlock];
    return sent;
}

- (BOOL)sendText:(NSString *)text {
    return [self sendFrame:1 payload:[text dataUsingEncoding:NSUTF8StringEncoding]];
}

- (NSString *)readText {
    NSMutableData *message = [NSMutableData data];
    for (;;) {
        uint8_t head[2];
        if (![self readBytes:head length:2]) return nil;
        BOOL final = (head[0] & 0x80) != 0, masked = (head[1] & 0x80) != 0;
        uint8_t opcode = head[0] & 0x0F;
        uint64_t length = head[1] & 0x7F;
        if (length == 126) {
            uint8_t more[2];
            if (![self readBytes:more length:2]) return nil;
            length = ((uint64_t)more[0] << 8) | more[1];
        } else if (length == 127) {
            uint8_t more[8];
            if (![self readBytes:more length:8]) return nil;
            length = 0;
            for (int i = 0; i < 8; i++) length = (length << 8) | more[i];
        }
        uint8_t mask[4] = { 0, 0, 0, 0 };
        if (masked && ![self readBytes:mask length:4]) return nil;
        if (length > ((uint64_t)1 << 31)) return nil;
        NSMutableData *payload = [NSMutableData dataWithLength:(NSUInteger)length];
        if (length && ![self readBytes:payload.mutableBytes length:(NSUInteger)length]) return nil;
        if (masked) {
            uint8_t *bytes = payload.mutableBytes;
            for (NSUInteger i = 0; i < length; i++) bytes[i] ^= mask[i & 3];
        }
        if (opcode == 8) return nil;                                            // closed
        if (opcode == 9) { [self sendFrame:10 payload:payload]; continue; }     // a ping, answered
        if (opcode == 10) continue;
        [message appendData:payload];
        if (!final) continue;
        NSString *text = [[NSString alloc] initWithData:message encoding:NSUTF8StringEncoding];
        if (text) return text;
        [message setLength:0];
    }
}

@end
