//
//  OJNavigation.h
//  objj-lsp
//
//  Where the name at a position is declared, where it is used, what it is,
//  and a file's and the workspace's symbols: LSP's answers.
//

#import "OJWorkspace.h"

NS_ASSUME_NONNULL_BEGIN

@interface OJNavigation : NSObject

- (instancetype)initWithWorkspace:(OJWorkspace *)workspace;

/// What the name or selector at @a index of @a file can mean, the likeliest
/// first: a message to self, super or a class by name is that class's
/// method (its superclasses' too); to anything else, every class's of that
/// selector. A name is the method's variable, the class's instance
/// variable, else what is declared by it.
- (NSArray<OJDeclaration *> *)declarationsAtIndex:(NSUInteger)index inFile:(OJSourceFile *)file;

/// Locations.
- (NSArray<NSDictionary *> *)definitionsAtIndex:(NSUInteger)index inFile:(OJSourceFile *)file;
- (NSArray<NSDictionary *> *)referencesAtIndex:(NSUInteger)index inFile:(OJSourceFile *)file includingDeclarations:(BOOL)declarations;
/// A Hover, or nil.
- (nullable NSDictionary *)hoverAtIndex:(NSUInteger)index inFile:(OJSourceFile *)file;
/// DocumentSymbols, a class's members its children.
- (NSArray<NSDictionary *> *)symbolsOfFile:(OJSourceFile *)file;
/// SymbolInformation of the project's own declarations whose names have @a query.
- (NSArray<NSDictionary *> *)symbolsMatching:(NSString *)query;

@end

NS_ASSUME_NONNULL_END
