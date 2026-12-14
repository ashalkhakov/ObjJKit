//
//  OJLanguageServer.h
//  objj-lsp
//
//  Objective-J's language server: LSPServerKit's lifecycle and open
//  documents, and each request handed to the object that answers it.
//

#import <LSPServerKit/LSPServerKit.h>

@class OJWorkspace;

NS_ASSUME_NONNULL_BEGIN

@interface OJLanguageServer : UDLanguageServer

- (instancetype)init;

/// The workspace of the folder "initialize" named; before it, of no folder.
@property (nonatomic, readonly, strong) OJWorkspace *workspace;

@end

NS_ASSUME_NONNULL_END
