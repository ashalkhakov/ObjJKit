//
//  OJToolchain.h
//  ObjJKit
//
//  A Cappuccino toolchain: where its tools are, and the command line for
//  each thing done to a project. Everything that differs between the
//  toolchains is behind these methods, a subclass a toolchain.
//

#import <Foundation/Foundation.h>
#import <ObjJKit/OJDefines.h>

NS_ASSUME_NONNULL_BEGIN

@class OJProject, OJBuildOutput, OJTestOutput, OJTemplate;

@interface OJToolchain : NSObject

/// The toolchains, in the order they are tried.
+ (NSArray<Class> *)classes;
/// The one @a project uses: the one its settings name, else the first
/// that builds it, else (a project with nothing to build: no Jakefile, its
/// page compiles its files) the first that serves it; nil: none (or no
/// project).
+ (nullable OJToolchain *)toolchainForProject:(nullable OJProject *)project;
/// The same, its tools looked for in @a folders and no others.
+ (nullable OJToolchain *)toolchainForProject:(nullable OJProject *)project toolFolders:(NSArray<NSString *> *)folders;
/// The first installed, for what is done without a project (making one).
+ (nullable OJToolchain *)installedToolchain;

/// Where tools are looked for: PATH's folders, then those npm installs
/// its global packages' commands in.
+ (NSArray<NSString *> *)defaultToolFolders;

/// Its name in the settings ("node"), and as the user knows it.
+ (NSString *)name;
+ (NSString *)displayName;

- (instancetype)initWithToolFolders:(NSArray<NSString *> *)folders;
- (instancetype)init NS_UNAVAILABLE;

@property (nonatomic, readonly, copy) NSArray<NSString *> *toolFolders;
/// The tool named @a name: @a project's own (its node_modules/.bin), else
/// the first in the tool folders; nil: it is nowhere.
- (nullable NSString *)pathOfTool:(NSString *)name forProject:(nullable OJProject *)project;

// Each says (subclasses):

/// Whether its tools are on this machine.
@property (nonatomic, readonly, getter=isInstalled) BOOL installed;
/// What its tool says its version is; nil: it is not installed.
@property (nonatomic, readonly, copy, nullable) NSString *version;
/// Whether @a project is one of its kind and its tools for it are there.
- (BOOL)buildsProject:(OJProject *)project;

/// Command lines, each a program and its arguments, run in the project's
/// folder; nil: it has none for that.
- (nullable NSArray<NSString *> *)buildCommandForProject:(OJProject *)project;
- (nullable NSArray<NSString *> *)cleanCommandForProject:(OJProject *)project;
/// @a files (absolute) run whole, and of @a tests' files (absolute) the
/// tests named; both nil: all the project's tests.
- (nullable NSArray<NSString *> *)testCommandForProject:(OJProject *)project
                                                  files:(nullable NSArray<NSString *> *)files
                                                  tests:(nullable NSDictionary<NSString *, NSArray<NSString *> *> *)tests;
/// What the test command's environment has when its tests are debugged:
/// what runs them waits, before it starts, for a debugger on @a port of
/// this machine (Node's inspector); nil: its tests can't be debugged.
- (nullable NSDictionary<NSString *, NSString *> *)testEnvironmentDebuggedAtPort:(uint16_t)port;
/// The folders of what its test runner gives every test file unimported,
/// as sources (ojtest's OJUnit, with OJTestCase); none: it is not there.
- (NSArray<NSString *> *)testLibraryFoldersForProject:(nullable OJProject *)project;
/// Serves the project's folder at http://127.0.0.1:<port>/ until it is ended.
- (nullable NSArray<NSString *> *)serveCommandForProject:(OJProject *)project port:(NSUInteger)port;

/// What a new project can start as: its tool's templates; none: its tool
/// is not there.
- (NSArray<OJTemplate *> *)projectTemplates;
/// Makes a project of @a template in the folder @a path, which is not
/// there yet. Its tool may end well having made nothing:
/// +[OJProject projectAtURL:] of the folder says whether it did.
- (nullable NSArray<NSString *> *)commandMakingProjectAtPath:(NSString *)path template:(OJTemplate *)template;
/// A new project of @a template in the folder @a path, made by its tool,
/// run in the folder above it; nil: the folder is there already, or the
/// tool made no project (@a error has what it said).
- (nullable OJProject *)makeProjectAtPath:(NSString *)path template:(OJTemplate *)template error:(NSError **)error;
/// What a new class can start as.
- (NSArray<OJTemplate *> *)classTemplates;
/// The readers of its tools' output, each new.
- (OJBuildOutput *)buildOutput;
- (OJTestOutput *)testOutput;

@end

/// Cappuccino 1.x, npm's @objj/cappuccino: jake, ojtest, capp.
@interface OJNodeToolchain : OJToolchain
@end

/// A port of this machine nothing listens on now; 0: none could be had.
OBJJKIT_EXPORT uint16_t OJFreeLocalPort(void);

/// @a command as one line a POSIX shell (and MSYS2's) reads as its words.
OBJJKIT_EXPORT NSString *OJShellCommandLine(NSArray<NSString *> *command);

NS_ASSUME_NONNULL_END
