//
//  OJWorkspace.h
//  objj-lsp
//
//  The folder a server works in: its project and its index, the open
//  documents' text in place of their files', and LSP's ways of naming
//  things (a document's URI, a position's line and character) turned into
//  the library's (a path, an index) and back.
//

#import <Foundation/Foundation.h>
#import <ObjJKit/ObjJKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface OJWorkspace : NSObject

/// The workspace of @a folder (nil: of the open documents alone): its
/// Cappuccino project's, where it is one.
- (instancetype)initWithFolder:(nullable NSString *)folder;

@property (nonatomic, readonly, strong, nullable) OJProject *project;
@property (nonatomic, readonly, strong) OJSourceIndex *index;

/// A document's text changed (nil: it closed, and its file's is its text again).
- (void)setText:(nullable NSString *)text ofDocument:(NSString *)uri;
/// The document as read; nil: it is no file, or there is none.
- (nullable OJSourceFile *)fileOfDocument:(NSString *)uri;

/// What is wrong in a document that the index can say: an import that
/// names no file, a class whose superclass nothing declares. LSP Diagnostics.
- (NSArray<NSDictionary *> *)diagnosticsOfDocument:(NSString *)uri;

/// A file's path of its URI and back; nil: not a file's.
+ (nullable NSString *)pathOfURI:(NSString *)uri;
+ (NSString *)URIOfPath:(NSString *)path;
/// LSP's Range of @a range in @a file, and its Location.
+ (NSDictionary *)range:(NSRange)range inFile:(OJSourceFile *)file;
+ (nullable NSDictionary *)locationOfRange:(NSRange)range inFile:(OJSourceFile *)file;

@end

NS_ASSUME_NONNULL_END
