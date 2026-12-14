//
//  OJSourceMap.h
//  objj-dap
//
//  A script's source map (version 3), as Objective-J's compiler in the
//  browser attaches one to each file it runs: which place of the compiled
//  JavaScript a place of the Objective-J file is, and back. Lines and
//  columns count from 0, as the map's and the browser's do.
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface OJSourceMap : NSObject

/// The map a script names by @a sourceMapURL, when it carries it in the
/// URL itself (a data: URL, as the compiler's is); nil: any other, or not
/// a map. @a scriptURL: what its sources' names are relative to.
+ (nullable instancetype)sourceMapOfURL:(NSString *)sourceMapURL scriptURL:(NSString *)scriptURL;
- (nullable instancetype)initWithJSON:(NSDictionary *)map scriptURL:(NSString *)scriptURL;
- (instancetype)init NS_UNAVAILABLE;

/// Its sources, each as a URL (the map's sourceRoot and the script's URL
/// say where a relative name is).
@property (nonatomic, readonly, copy) NSArray<NSString *> *sources;
/// The text of @a source, when the map carries it (sourcesContent); nil: it
/// does not.
- (nullable NSString *)contentOfSource:(NSString *)source;

/// The first place of the script that is @a source's line @a line, or its
/// next line that has any. NO: none from there on. @a sourceLine: the line
/// taken.
- (BOOL)getLine:(NSUInteger *)line column:(NSUInteger *)column sourceLine:(nullable NSUInteger *)sourceLine
      forSource:(NSString *)source line:(NSUInteger)wanted;
/// Where in which source the script's place is: the mapping at or before
/// it on its line. NO: the line has none there.
- (BOOL)getSource:(NSString *_Nullable *_Nonnull)source line:(NSUInteger *)line column:(NSUInteger *)column
          forLine:(NSUInteger)scriptLine column:(NSUInteger)scriptColumn;

@end

NS_ASSUME_NONNULL_END
