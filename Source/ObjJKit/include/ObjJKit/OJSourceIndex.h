//
//  OJSourceIndex.h
//  ObjJKit
//
//  What a project's files declare and use, together: its own sources, each
//  read when first asked for, and its frameworks (their sources where a
//  framework folder has them, else their compiled files).
//

#import <Foundation/Foundation.h>
#import <ObjJKit/OJDefines.h>

NS_ASSUME_NONNULL_BEGIN

@class OJProject, OJSourceFile, OJDeclaration, OJUse;

/// A use, in its file.
@interface OJUseInFile : NSObject
@property (nonatomic, readonly, strong) OJSourceFile *file;
@property (nonatomic, readonly, strong) OJUse *use;
@end

@interface OJSourceIndex : NSObject

/// @a project's; nil: of the files texts are given for, and no others.
- (instancetype)initWithProject:(nullable OJProject *)project;
- (instancetype)init NS_UNAVAILABLE;

@property (nonatomic, readonly, strong, nullable) OJProject *project;

/// The project's own files' paths, and each as read: the text given for it
/// (an editor's), else the file's. nil: no such file.
@property (nonatomic, readonly, copy) NSArray<NSString *> *paths;
- (nullable OJSourceFile *)fileAtPath:(NSString *)path;
/// An editor's text for @a path (nil: the file's again, as it is on disk now).
- (void)setText:(nullable NSString *)text forPath:(NSString *)path;
/// The project's files are looked for again (one was added or removed).
- (void)filesDidChange;

/// Folders of sources that are not the project's and that its files use
/// unimported (the test runner's: -[OJToolchain
/// testLibraryFoldersForProject:]): what their .j files declare is declared,
/// as a framework's of the folder's name (OJUnit).
@property (nonatomic, copy) NSArray<NSString *> *libraryFolders;

/// The frameworks' names ("AppKit"), and a framework's files as an @import
/// names them after it ("CPView.j").
@property (nonatomic, readonly, copy) NSArray<NSString *> *frameworkNames;
- (NSArray<NSString *> *)filesOfFramework:(NSString *)name;

/// Everything declared at a file's top, the project's first.
@property (nonatomic, readonly, copy) NSArray<OJDeclaration *> *declarations;
/// Those named @a name (a class and its categories, a protocol, a function,
/// a global, a typedef).
- (NSArray<OJDeclaration *> *)declarationsNamed:(NSString *)name;
/// The methods whose selector is @a selector, every class's.
- (NSArray<OJDeclaration *> *)methodsWithSelector:(NSString *)selector;

/// The class named @a name (not its categories); its superclass's name;
/// itself and its superclasses' names, nearest first.
- (nullable OJDeclaration *)classNamed:(NSString *)name;
- (nullable NSString *)superclassOfClassNamed:(NSString *)name;
- (NSArray<NSString *> *)lineageOfClassNamed:(NSString *)name;
/// What the class named @a name has: its own and its categories' members,
/// then (@a inherited) its superclasses', nearest first. One declared again
/// nearer hides the farther.
- (NSArray<OJDeclaration *> *)membersOfClassNamed:(NSString *)name inherited:(BOOL)inherited;

/// The class the receiver named @a receiver of a message in @a file at
/// @a index is: self's and super's from the method they are in, a class's
/// own name; nil: a variable's, which nothing says. @a classSide: whether
/// the message goes to the class itself.
- (nullable NSString *)classOfReceiver:(NSString *)receiver inFile:(OJSourceFile *)file atIndex:(NSUInteger)index
                             classSide:(BOOL *)classSide;

/// Where the project's own files use the selector, or the name.
- (NSArray<OJUseInFile *> *)usesOfSelector:(NSString *)selector;
- (NSArray<OJUseInFile *> *)usesOfName:(NSString *)name;

@end

NS_ASSUME_NONNULL_END
