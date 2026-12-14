//
//  OJLanguageServer.m
//  objj-lsp
//

#import "OJLanguageServer.h"
#import "OJWorkspace.h"
#import "OJCompletion.h"
#import "OJNavigation.h"
#import "OJRenaming.h"

@implementation OJLanguageServer {
    OJCompletion *_completion;
    OJNavigation *_navigation;
    OJRenaming *_renaming;
}

- (instancetype)init {
    if ((self = [super initWithName:@"objj-lsp"])) {
        [self workIn:nil];
        UDJSONRPCConnection *connection = self.connection;
        [connection setRequestAction:@selector(completion:) forMethod:@"textDocument/completion"];
        [connection setRequestAction:@selector(definition:) forMethod:@"textDocument/definition"];
        [connection setRequestAction:@selector(references:) forMethod:@"textDocument/references"];
        [connection setRequestAction:@selector(hover:) forMethod:@"textDocument/hover"];
        [connection setRequestAction:@selector(documentSymbol:) forMethod:@"textDocument/documentSymbol"];
        [connection setRequestAction:@selector(workspaceSymbol:) forMethod:@"workspace/symbol"];
        [connection setRequestAction:@selector(prepareRename:) forMethod:@"textDocument/prepareRename"];
        [connection setRequestAction:@selector(rename:) forMethod:@"textDocument/rename"];
        [connection setNotificationAction:@selector(didChangeWatchedFiles:) forMethod:@"workspace/didChangeWatchedFiles"];
        [connection setNotificationAction:@selector(didSave:) forMethod:@"textDocument/didSave"];
    }
    return self;
}

- (void)workIn:(NSString *)folder {
    _workspace = [[OJWorkspace alloc] initWithFolder:folder];
    _completion = [[OJCompletion alloc] initWithWorkspace:_workspace];
    _navigation = [[OJNavigation alloc] initWithWorkspace:_workspace];
    _renaming = [[OJRenaming alloc] initWithWorkspace:_workspace];
}

- (NSDictionary *)capabilities {
    return @{ @"completionProvider": @{ @"triggerCharacters": @[ @"<", @"/", @"\"" ] },
              @"definitionProvider": @YES,
              @"referencesProvider": @YES,
              @"hoverProvider": @YES,
              @"documentSymbolProvider": @YES,
              @"workspaceSymbolProvider": @YES,
              @"renameProvider": @{ @"prepareProvider": @YES } };
}

- (void)serverWillInitialize {
    NSDictionary *params = self.initializeParams;
    id root = params[@"rootUri"];
    NSArray *folders = params[@"workspaceFolders"];
    if (![root isKindOfClass:[NSString class]] && [folders isKindOfClass:[NSArray class]] && folders.count) {
        root = [folders.firstObject isKindOfClass:[NSDictionary class]] ? folders.firstObject[@"uri"] : nil;
    }
    NSString *folder = [root isKindOfClass:[NSString class]] ? [OJWorkspace pathOfURI:root] : nil;
    if (!folder && [params[@"rootPath"] isKindOfClass:[NSString class]]) folder = params[@"rootPath"];
    [self workIn:folder];
    id snippets = [params valueForKeyPath:@"capabilities.textDocument.completion.completionItem.snippetSupport"];
    _completion.snippets = [snippets respondsToSelector:@selector(boolValue)] && [snippets boolValue];
}

- (void)documentDidChange:(NSString *)uri {
    [_workspace setText:[self openTextOfDocument:uri] ofDocument:uri];
    [self.connection sendNotification:@"textDocument/publishDiagnostics"
                               params:@{ @"uri": uri, @"diagnostics": [_workspace diagnosticsOfDocument:uri] }];
}

- (void)didChangeWatchedFiles:(NSDictionary *)params {
    [_workspace.index filesDidChange];
}

- (void)didSave:(NSDictionary *)params {
    [_workspace.index filesDidChange];
}

/// A request's document as read and the index of its position; nil: it has none.
- (OJSourceFile *)fileOfParams:(NSDictionary *)params index:(NSUInteger *)index {
    NSString *uri = nil;
    NSString *text = [self textOfPositionParams:params uri:&uri index:index];
    if (!uri) return nil;
    OJSourceFile *file = [_workspace fileOfDocument:uri];
    if (!file || *index == NSNotFound) return nil;
    // the open text is the index's too: the same indexes
    return !text || [file.text isEqualToString:text] ? file : nil;
}

- (id)completion:(NSDictionary *)params {
    NSUInteger index = 0;
    OJSourceFile *file = [self fileOfParams:params index:&index];
    return @{ @"isIncomplete": @NO, @"items": file ? [_completion itemsAtIndex:index inFile:file] : @[] };
}

- (id)definition:(NSDictionary *)params {
    NSUInteger index = 0;
    OJSourceFile *file = [self fileOfParams:params index:&index];
    return file ? [_navigation definitionsAtIndex:index inFile:file] : @[];
}

- (id)references:(NSDictionary *)params {
    NSUInteger index = 0;
    OJSourceFile *file = [self fileOfParams:params index:&index];
    id declarations = [params valueForKeyPath:@"context.includeDeclaration"];
    BOOL including = ![declarations respondsToSelector:@selector(boolValue)] || [declarations boolValue];
    return file ? [_navigation referencesAtIndex:index inFile:file includingDeclarations:including] : @[];
}

- (id)hover:(NSDictionary *)params {
    NSUInteger index = 0;
    OJSourceFile *file = [self fileOfParams:params index:&index];
    return (file ? [_navigation hoverAtIndex:index inFile:file] : nil) ?: [NSNull null];
}

- (id)documentSymbol:(NSDictionary *)params {
    id uri = [params valueForKeyPath:@"textDocument.uri"];
    OJSourceFile *file = [uri isKindOfClass:[NSString class]] ? [_workspace fileOfDocument:uri] : nil;
    return file ? [_navigation symbolsOfFile:file] : @[];
}

- (id)workspaceSymbol:(NSDictionary *)params {
    id query = params[@"query"];
    return [_navigation symbolsMatching:[query isKindOfClass:[NSString class]] ? query : @""];
}

- (NSError *)refusal:(NSString *)reason {
    return [NSError errorWithDomain:UDJSONRPCErrorDomain code:UDJSONRPCInvalidParams
                           userInfo:@{ NSLocalizedDescriptionKey: reason ?: @"It cannot be renamed." }];
}

- (id)prepareRename:(NSDictionary *)params {
    NSUInteger index = 0;
    OJSourceFile *file = [self fileOfParams:params index:&index];
    NSString *reason = nil;
    return (file ? [_renaming renameableAtIndex:index inFile:file reason:&reason] : nil) ?: [self refusal:reason];
}

- (id)rename:(NSDictionary *)params {
    NSUInteger index = 0;
    OJSourceFile *file = [self fileOfParams:params index:&index];
    id name = params[@"newName"];
    NSString *reason = nil;
    if (!file || ![name isKindOfClass:[NSString class]]) return [self refusal:nil];
    return [_renaming editsRenamingAtIndex:index inFile:file to:name reason:&reason] ?: [self refusal:reason];
}

@end
