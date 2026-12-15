/*
 * objj-dap — the debug adapter of a Cappuccino application in a browser.
 *
 * Usage:
 *   objj-dap
 *
 * Speaks the Debug Adapter Protocol on stdin and stdout, as LSP's base
 * protocol frames it; what goes wrong goes to stderr. A launch request
 * names the project's folder (cwd) and its page (program). See
 * OJDebugAdapter.
 */

#import <Foundation/Foundation.h>
#import <LSPServerKit/LSPServerKit.h>

#import "OJDebugAdapter.h"

@interface OJDebugAdapterMain : NSObject
@property (nonatomic, strong) OJDebugAdapter *adapter;
@end

@implementation OJDebugAdapterMain

/// The client went: the adapter goes too, and what it started with it.
- (void)connectionDidClose:(UDDAPConnection *)connection {
    [self.adapter end];
    exit(0);
}

@end

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (argc > 1) {
            fprintf(stderr, "Usage: objj-dap\n");
            return 2;
        }
        UDStandardStreamsForMessages();
        static OJDebugAdapter *adapter;
        static OJDebugAdapterMain *closer;
        adapter = [[OJDebugAdapter alloc] initWithQueue:dispatch_get_main_queue() output:stdout];
        // (what was answered is written before it ends)
        adapter.endHandler = ^{
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                fflush(stdout);
                exit(0);
            });
        };
        closer = [[OJDebugAdapterMain alloc] init];
        closer.adapter = adapter;
        adapter.connection.closeTarget = closer;
        adapter.connection.closeAction = @selector(connectionDidClose:);
        [adapter.connection startReadingInput:stdin];
    }
    dispatch_main();
}
