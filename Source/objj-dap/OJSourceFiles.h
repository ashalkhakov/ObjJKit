//
//  OJSourceFiles.h
//  objj-dap
//
//  Where the sources of a served project's scripts are, as files an editor
//  opens: the project's own files, a framework's sources where they are on
//  this machine, and a copy it keeps of those that are on no disk here but
//  in the script's source map.
//

#import <Foundation/Foundation.h>

@class OJProject, OJSourceMap;

NS_ASSUME_NONNULL_BEGIN

@interface OJSourceFiles : NSObject

/// The files of @a project's scripts, its folder served at @a baseURL
/// ("http://127.0.0.1:8000/"), or where its pathMapping says, when it is
/// served by something of its own (a URL path of @a baseURL's origin, or a
/// URL, to a folder). @a keptFolder: where the copies are kept; nil: the
/// project's own folder of the user's caches.
- (instancetype)initWithProject:(OJProject *)project baseURL:(NSString *)baseURL keptFolder:(nullable NSString *)keptFolder;
- (instancetype)init NS_UNAVAILABLE;

@property (nonatomic, readonly, copy) NSString *keptFolder;

/// The file a served URL is: the longest of the path mapping's that it is
/// in, else the served folder's; nil: no file of them.
- (nullable NSString *)pathOfURL:(NSString *)URL;

/// The framework the script at @a scriptURL is of, and its file's name
/// there as its sources have it ("AppKit", "CoreGraphics/CGGeometry.j");
/// nil: the application's own.
- (nullable NSString *)frameworkOfScriptURL:(NSString *)scriptURL file:(NSString *_Nullable *_Nullable)file;

/// The file @a source of the map of the script at @a scriptURL is: the
/// project's own, served; a framework's where its sources are (the folder
/// the project's settings name, the one it was built from, its framework's
/// folder there); else where its text, when the map carries it, is kept
/// (-keepSource:ofMap:scriptURL:). nil: none.
- (nullable NSString *)fileOfSource:(NSString *)source ofMap:(OJSourceMap *)map scriptURL:(NSString *)scriptURL;

/// Has the file of a source that is on no disk here hold its text, for
/// reading only. A source that has a file of its own is left alone.
- (void)keepSource:(NSString *)source ofMap:(OJSourceMap *)map scriptURL:(NSString *)scriptURL;

/// Whether two paths name one file, however its folders are named.
+ (BOOL)isFile:(NSString *)one theFile:(NSString *)other;

@end

NS_ASSUME_NONNULL_END
