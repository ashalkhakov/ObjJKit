//
//  OJRenaming.h
//  objj-lsp
//
//  Whether the name at a position can be renamed (a class, a method's
//  selector, an instance variable, a method's variable, a function or a
//  global of the project's; nothing of a framework's) and the edits that
//  rename it everywhere.
//

#import "OJWorkspace.h"

NS_ASSUME_NONNULL_BEGIN

@interface OJRenaming : NSObject

- (instancetype)initWithWorkspace:(OJWorkspace *)workspace;

/// What is renamed at @a index: its range and its name as it is
/// (prepareRename's answer); nil, with @a reason, when nothing can be.
- (nullable NSDictionary *)renameableAtIndex:(NSUInteger)index inFile:(OJSourceFile *)file reason:(NSString *_Nullable *_Nullable)reason;

/// The WorkspaceEdit that renames it to @a name; nil, with @a reason, when
/// it cannot be.
- (nullable NSDictionary *)editsRenamingAtIndex:(NSUInteger)index inFile:(OJSourceFile *)file to:(NSString *)name
                                         reason:(NSString *_Nullable *_Nullable)reason;

@end

NS_ASSUME_NONNULL_END
