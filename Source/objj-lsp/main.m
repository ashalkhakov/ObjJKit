/*
 * objj-lsp — the language server for Objective-J.
 *
 * Usage:
 *   objj-lsp
 *
 * Serves the Cappuccino project in the folder "initialize" names (its
 * sources and its frameworks), or, where that is none, the open documents
 * alone. Messages come on stdin and responses go to stdout, as LSP's base
 * protocol frames them; what goes wrong goes to stderr.
 */

#import <Foundation/Foundation.h>
#import "OJLanguageServer.h"

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        UDStandardStreamsForMessages();
        OJLanguageServer *server = [[OJLanguageServer alloc] init];
        [server.connection runWithInput:stdin output:stdout];
    }
    return 0;
}
