//
//  OJProject.h
//  ObjJKit
//
//  A folder that is a Cappuccino project: what its Info.plist, its Jakefile
//  and its files say of it.
//

#import <Foundation/Foundation.h>
#import <ObjJKit/OJDefines.h>

NS_ASSUME_NONNULL_BEGIN

@class OJTemplate;

typedef NS_ENUM(NSInteger, OJProjectKind) {
    OJProjectKindApplication,
    OJProjectKindFramework,
};

@interface OJProject : NSObject

/// The project @a folder is; nil: it is no Cappuccino project (it has no
/// Info.plist of Cappuccino's, or neither a Jakefile nor a main file).
+ (nullable instancetype)projectAtURL:(NSURL *)folder;
/// The projects of @a folder: itself when it is one, else those in its
/// folders, three deep (a server's folder with its web applications in
/// Web/), by path. Hidden folders, packages' (node_modules), builds' (Build)
/// and frameworks' (Frameworks) are not looked in.
+ (NSArray<OJProject *> *)projectsInFolderURL:(NSURL *)folder;
- (instancetype)init NS_UNAVAILABLE;

@property (nonatomic, readonly, copy) NSURL *folderURL;
@property (nonatomic, readonly) OJProjectKind kind;
/// Its Info.plist's CPBundleName, else its folder's name.
@property (nonatomic, readonly, copy) NSString *name;
@property (nonatomic, readonly, copy, nullable) NSString *principalClass;

/// Absolute paths, nil where it has none.
@property (nonatomic, readonly, copy, nullable) NSString *jakefilePath;
@property (nonatomic, readonly, copy, nullable) NSString *mainFilePath;
/// Its pages, as its folder names them: index.html, and the one that loads
/// its sources as they are (index-debug.html, else index.html).
@property (nonatomic, readonly, copy, nullable) NSString *page;
@property (nonatomic, readonly, copy, nullable) NSString *debugPage;

/// The folders its frameworks are in (absolute, those that are there):
/// package.json's objj-debug-frameworks and objj-frameworks, else
/// Frameworks/Debug and Frameworks.
@property (nonatomic, readonly, copy) NSArray<NSString *> *frameworkFolders;
/// Its own Objective-J files (absolute, sorted): not its frameworks', its
/// build's or its packages'.
@property (nonatomic, readonly, copy) NSArray<NSString *> *sourceFiles;
/// Its test files: those of sourceFiles in Test or Tests named …Test.j.
@property (nonatomic, readonly, copy) NSArray<NSString *> *testFiles;

/// A new file of its own for the class @a name, started from @a template
/// as a subclass of @a superclassName (nil: the template's; one a file of
/// the project is named for is imported): beside the project's main file,
/// a test case in its tests' folder, which is then kept out of the build
/// (-keepFolderOutOfTheBuild:error:). Its path; nil: a name can't be a
/// class's, or its file is there already (@a error says).
- (nullable NSString *)addClassNamed:(NSString *)name superclassName:(nullable NSString *)superclassName
                            template:(OJTemplate *)template error:(NSError **)error;
/// Its Jakefile's text with @a folder (`Test`) excluded from each list of
/// every .j file (`new FileList("**/*.j")`, as capp's templates write it)
/// that does not exclude it yet: jake compiles what is listed, and a test
/// case's superclass is ojtest's, which the app does not have. nil: there
/// is nothing to change.
- (nullable NSString *)jakefileTextBuildingWithoutFolder:(NSString *)folder;
/// Has its Jakefile build without @a folder (-jakefileTextBuildingWithoutFolder:).
/// NO: the Jakefile could not be written (@a error says).
- (BOOL)keepFolderOutOfTheBuild:(NSString *)folder error:(NSError **)error;

/// The toolchain its settings name (.udcode/settings.json's
/// "cappuccino": { "toolchain": … }); nil: they name none.
@property (nonatomic, readonly, copy, nullable) NSString *toolchainName;
/// The browser its settings name for debugging ("cappuccino":
/// { "browser": its program's path }); nil: they name none.
@property (nonatomic, readonly, copy, nullable) NSString *browserPath;
/// The folder its settings say the sources of the framework @a name are in
/// ("cappuccino": { "sources": { "AppKit": a folder, from the project's
/// when it is relative } }); nil: they name none.
- (nullable NSString *)sourceFolderOfFramework:(NSString *)name;

/// Served by something of its own, not as its folder is (a build of it, with
/// a server's API on the same origin), as its settings say, in
/// vscode-js-debug's terms ("cappuccino": { "url", "serve", "pathMapping" }):
/// the page's URL there; nil: the debugger serves its folder.
@property (nonatomic, readonly, copy, nullable) NSString *servedURL;
/// What serves it ("serve": a program and its arguments, run in its folder;
/// a program without a folder is looked for as a toolchain's tools are);
/// nil: nothing need start, it is served already.
@property (nonatomic, readonly, copy, nullable) NSArray<NSString *> *serveCommand;
/// Its settings say @a url and @a serve from now on (nil: none), the rest of
/// them as they were; NO, @a error set, when they could not be written.
- (BOOL)saveServedURL:(nullable NSString *)url serveCommand:(nullable NSArray<NSString *> *)serve error:(NSError **)error;
/// The command line that builds it, run in its folder ("build"); nil: its
/// toolchain's.
@property (nonatomic, readonly, copy, nullable) NSString *buildCommandLine;
/// Where the files it is served from are: each URL path ("/desk/OFKit/") or
/// URL to the folder whose files it serves (absolute; from the project's
/// when relative), the servedURL's own folder to the project's unless
/// "pathMapping" names it.
@property (nonatomic, readonly, copy) NSDictionary<NSString *, NSString *> *pathMapping;

/// The file an @import names, from @a file (nil: from the folder): a local
/// one ("File.j") beside the importing file, a framework's
/// (<AppKit/CPView.j>) in the framework folders. nil: no such file.
- (nullable NSString *)pathOfImport:(NSString *)name framework:(BOOL)framework fromFile:(nullable NSString *)file;

@end

NS_ASSUME_NONNULL_END
