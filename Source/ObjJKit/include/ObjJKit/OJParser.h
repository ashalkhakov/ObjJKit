//
//  OJParser.h
//  ObjJKit
//
//  Objective-J text as tree-sitter-objj reads it: the tree of a text, where
//  its syntax errors are, and what a query captures in it. Ranges are the
//  text's own (UTF-16, as NSString's).
//

#import <Foundation/Foundation.h>
#import <ObjJKit/OJDefines.h>

NS_ASSUME_NONNULL_BEGIN

/// The grammar, as an editor takes it: tree-sitter's language function
/// (const TSLanguage *(*)(void)).
OBJJKIT_EXPORT const void *OJObjectiveJLanguageFunction(void);

/// A query in tree-sitter's query language, compiled for Objective-J.
@interface OJQuery : NSObject
/// nil, with @a error saying where, when @a source does not compile.
- (nullable instancetype)initWithSource:(NSString *)source error:(NSError *_Nullable *_Nullable)error;
- (instancetype)init NS_UNAVAILABLE;
/// Its captures' names, as the source names them (without the @).
@property (nonatomic, readonly, copy) NSArray<NSString *> *captureNames;
@end

/// One capture of a query's match.
@interface OJCapture : NSObject
@property (nonatomic, readonly, copy) NSString *name;
@property (nonatomic, readonly) NSRange range;
/// Which of the query's patterns matched, and which match of the run it is
/// part of: a match's captures share it.
@property (nonatomic, readonly) NSUInteger patternIndex;
@property (nonatomic, readonly) NSUInteger matchIndex;
@end

/// A text, parsed.
@interface OJSyntaxTree : NSObject
- (instancetype)init NS_UNAVAILABLE;
@property (nonatomic, readonly, copy) NSString *text;
/// Where the text is not Objective-J: each error's range (NSValues of
/// NSRanges), in order. What is missing has an empty range, where it should be.
@property (nonatomic, readonly, copy) NSArray<NSValue *> *errorRanges;
/// What @a query captures, in the order of the text.
- (NSArray<OJCapture *> *)capturesOfQuery:(OJQuery *)query;
/// The text of @a capture.
- (NSString *)textOfCapture:(OJCapture *)capture;
@end

@interface OJParser : NSObject
- (OJSyntaxTree *)treeOfText:(NSString *)text;
@end

NS_ASSUME_NONNULL_END
