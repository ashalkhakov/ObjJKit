//
//  OJSyntaxPrivate.h
//  ObjJKit
//
//  The tree-sitter side of OJParser's objects, for ObjJKit's own sources.
//

#import "OJParser.h"
#include <tree_sitter/api.h>

@interface OJQuery ()
@property (nonatomic, readonly) TSQuery *query;
@end

@interface OJCapture ()
- (instancetype)initWithName:(NSString *)name range:(NSRange)range patternIndex:(NSUInteger)patternIndex
                  matchIndex:(NSUInteger)matchIndex;
@end

@interface OJSyntaxTree ()
- (instancetype)initWithTree:(TSTree *)tree text:(NSString *)text;
@property (nonatomic, readonly) TSNode rootNode;
@end

/// A node's range in its text (the tree is of UTF-16).
extern NSRange OJRangeOfNode(TSNode node);
