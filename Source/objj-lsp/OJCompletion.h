//
//  OJCompletion.h
//  objj-lsp
//
//  What can be typed at a position: after "[receiver ", the receiver's
//  methods; after "@import <", frameworks and their files; else what is in
//  scope and what is declared. LSP's CompletionItems.
//

#import "OJWorkspace.h"

NS_ASSUME_NONNULL_BEGIN

@interface OJCompletion : NSObject

- (instancetype)initWithWorkspace:(OJWorkspace *)workspace;

/// Whether what is completed is written as a snippet, its parameters
/// placeholders (the editor says it takes them).
@property (nonatomic) BOOL snippets;

- (NSArray<NSDictionary *> *)itemsAtIndex:(NSUInteger)index inFile:(OJSourceFile *)file;

@end

NS_ASSUME_NONNULL_END
