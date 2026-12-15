//
//  OJSourceIndex.m
//  ObjJKit
//

#import "OJSourceIndex.h"
#import "OJProject.h"
#import "OJSourceFile.h"
#import "OJCompiledFramework.h"
#import "OJDeclarationPrivate.h"

@interface OJUseInFile ()
- (instancetype)initWithFile:(OJSourceFile *)file use:(OJUse *)use;
@end

@implementation OJUseInFile

- (instancetype)initWithFile:(OJSourceFile *)file use:(OJUse *)use {
    if ((self = [super init])) {
        _file = file;
        _use = use;
    }
    return self;
}

@end

@implementation OJSourceIndex {
    NSArray<NSString *> *_paths;
    NSMutableDictionary<NSString *, OJSourceFile *> *_files;
    NSMutableDictionary<NSString *, NSString *> *_texts;
    NSArray<OJCompiledFramework *> *_frameworks;
    NSArray<OJDeclaration *> *_frameworkDeclarations;
    NSArray<OJSourceFile *> *_libraryFiles;
    NSDictionary<NSString *, NSArray<OJDeclaration *> *> *_byName;
    NSDictionary<NSString *, NSArray<OJDeclaration *> *> *_bySelector;
    NSArray<OJDeclaration *> *_declarations;
}

- (instancetype)initWithProject:(OJProject *)project {
    if ((self = [super init])) {
        _project = project;
        _files = [NSMutableDictionary dictionary];
        _texts = [NSMutableDictionary dictionary];
        _libraryFolders = @[];
    }
    return self;
}

- (void)setLibraryFolders:(NSArray<NSString *> *)folders {
    _libraryFolders = [folders copy] ?: @[];
    _libraryFiles = nil;
    _frameworkDeclarations = nil;
    [self forgetWhatIsDeclared];
}

- (NSArray<OJSourceFile *> *)libraryFiles {
    if (!_libraryFiles) {
        NSMutableArray<OJSourceFile *> *files = [NSMutableArray array];
        for (NSString *folder in _libraryFolders) {
            NSArray<NSString *> *names = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:folder error:NULL];
            for (NSString *name in [names sortedArrayUsingSelector:@selector(compare:)]) {
                if (![name.pathExtension isEqualToString:@"j"]) continue;
                OJSourceFile *file = [OJSourceFile sourceFileAtPath:[folder stringByAppendingPathComponent:name]];
                if (!file) continue;
                // its folder's, as a framework's are their framework's
                for (OJDeclaration *declaration in file.declarations) {
                    for (OJDeclaration *each in [@[ declaration ] arrayByAddingObjectsFromArray:declaration.members]) {
                        each.frameworkName = folder.lastPathComponent;
                        each.frameworkFile = name;
                    }
                }
                [files addObject:file];
            }
        }
        _libraryFiles = [files copy];
    }
    return _libraryFiles;
}

// MARK: The project's files

- (NSArray<NSString *> *)paths {
    if (!_paths) {
        NSMutableArray<NSString *> *paths = [NSMutableArray arrayWithArray:_project.sourceFiles ?: @[]];
        // an editor's file not saved yet is the project's too
        for (NSString *path in [_texts.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
            if (![paths containsObject:path]) [paths addObject:path];
        }
        _paths = [paths copy];
    }
    return _paths;
}

- (void)forgetWhatIsDeclared {
    _byName = nil;
    _bySelector = nil;
    _declarations = nil;
}

- (OJSourceFile *)fileAtPath:(NSString *)path {
    OJSourceFile *file = _files[path];
    if (!file) {
        NSString *text = _texts[path];
        file = text ? [[OJSourceFile alloc] initWithText:text path:path] : [OJSourceFile sourceFileAtPath:path];
        if (file) _files[path] = file;
    }
    return file;
}

- (void)setText:(NSString *)text forPath:(NSString *)path {
    if (text) _texts[path] = [text copy];
    else [_texts removeObjectForKey:path];
    [_files removeObjectForKey:path];
    if (![_paths containsObject:path] || !text) _paths = nil;
    [self forgetWhatIsDeclared];
}

- (void)filesDidChange {
    _paths = nil;
    [_files removeAllObjects];
    [self forgetWhatIsDeclared];
}

// MARK: The frameworks

- (NSArray<OJCompiledFramework *> *)frameworks {
    if (!_frameworks) {
        NSMutableArray<OJCompiledFramework *> *frameworks = [NSMutableArray array];
        NSMutableSet<NSString *> *names = [NSMutableSet set];
        NSFileManager *manager = [NSFileManager defaultManager];
        for (NSString *folder in _project.frameworkFolders) {
            for (NSString *name in [[manager contentsOfDirectoryAtPath:folder error:NULL] sortedArrayUsingSelector:@selector(compare:)]) {
                if ([names containsObject:name]) continue;
                OJCompiledFramework *framework = [OJCompiledFramework frameworkAtPath:[folder stringByAppendingPathComponent:name]];
                if (!framework) continue;
                [frameworks addObject:framework];
                [names addObject:name];
            }
        }
        _frameworks = [frameworks copy];
    }
    return _frameworks;
}

- (NSArray<NSString *> *)frameworkNames {
    return [self.frameworks valueForKey:@"name"];
}

- (NSArray<NSString *> *)filesOfFramework:(NSString *)name {
    for (OJCompiledFramework *framework in self.frameworks) {
        if ([framework.name isEqualToString:name]) return framework.fileNames;
    }
    return @[];
}

// MARK: What is declared

- (NSArray<OJDeclaration *> *)declarations {
    if (!_declarations) {
        NSMutableArray<OJDeclaration *> *declarations = [NSMutableArray array];
        for (NSString *path in self.paths) [declarations addObjectsFromArray:[self fileAtPath:path].declarations];
        if (!_frameworkDeclarations) {
            NSMutableArray<OJDeclaration *> *theirs = [NSMutableArray array];
            for (OJCompiledFramework *framework in self.frameworks) [theirs addObjectsFromArray:framework.declarations];
            for (OJSourceFile *file in self.libraryFiles) [theirs addObjectsFromArray:file.declarations];
            _frameworkDeclarations = [theirs copy];
        }
        [declarations addObjectsFromArray:_frameworkDeclarations];
        _declarations = [declarations copy];
    }
    return _declarations;
}

- (void)index {
    NSMutableDictionary<NSString *, NSMutableArray<OJDeclaration *> *> *byName = [NSMutableDictionary dictionary];
    NSMutableDictionary<NSString *, NSMutableArray<OJDeclaration *> *> *bySelector = [NSMutableDictionary dictionary];
    for (OJDeclaration *declaration in self.declarations) {
        if (!byName[declaration.name]) byName[declaration.name] = [NSMutableArray array];
        [byName[declaration.name] addObject:declaration];
        for (OJDeclaration *member in declaration.members) {
            if (member.kind != OJDeclarationKindMethod) continue;
            if (!bySelector[member.name]) bySelector[member.name] = [NSMutableArray array];
            [bySelector[member.name] addObject:member];
        }
    }
    _byName = byName;
    _bySelector = bySelector;
}

- (NSArray<OJDeclaration *> *)declarationsNamed:(NSString *)name {
    if (!_byName) [self index];
    return _byName[name] ?: @[];
}

- (NSArray<OJDeclaration *> *)methodsWithSelector:(NSString *)selector {
    if (!_bySelector) [self index];
    return _bySelector[selector] ?: @[];
}

- (OJDeclaration *)classNamed:(NSString *)name {
    for (OJDeclaration *declaration in [self declarationsNamed:name]) {
        if (declaration.kind == OJDeclarationKindClass) return declaration;
    }
    return nil;
}

- (NSString *)superclassOfClassNamed:(NSString *)name {
    return [self classNamed:name].superclassName;
}

- (NSArray<NSString *> *)lineageOfClassNamed:(NSString *)name {
    NSMutableArray<NSString *> *lineage = [NSMutableArray array];
    while (name && ![lineage containsObject:name]) {
        [lineage addObject:name];
        name = [self superclassOfClassNamed:name];
    }
    return lineage;
}

- (NSArray<OJDeclaration *> *)membersOfClassNamed:(NSString *)name inherited:(BOOL)inherited {
    NSMutableArray<OJDeclaration *> *members = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    NSArray<NSString *> *classes = inherited ? [self lineageOfClassNamed:name] : @[ name ];
    for (NSString *class in classes) {
        for (OJDeclaration *declaration in [self declarationsNamed:class]) {
            if (declaration.kind != OJDeclarationKindClass && declaration.kind != OJDeclarationKindCategory) continue;
            for (OJDeclaration *member in declaration.members) {
                NSString *key = [NSString stringWithFormat:@"%d%d%@", (int)member.kind, (int)member.classMethod, member.name];
                if ([seen containsObject:key]) continue;
                [seen addObject:key];
                [members addObject:member];
            }
        }
    }
    return members;
}

- (NSString *)classOfReceiver:(NSString *)receiver inFile:(OJSourceFile *)file atIndex:(NSUInteger)index classSide:(BOOL *)classSide {
    BOOL isSelf = [receiver isEqualToString:@"self"], isSuper = [receiver isEqualToString:@"super"];
    if (isSelf || isSuper) {
        // text being typed may not read as a method yet: its class still says whose it is
        OJDeclaration *inside = [file declarationAtIndex:index];
        OJDeclaration *class = [file classAtIndex:index];
        if (!class) return nil;
        if (classSide) *classSide = inside.kind == OJDeclarationKindMethod && inside.classMethod;
        return isSelf ? class.name : [self superclassOfClassNamed:class.name];
    }
    // a variable of that name hides a class's
    if ([[file variablesAtIndex:index] containsObject:receiver]) return nil;
    if (![self classNamed:receiver]) return nil;
    if (classSide) *classSide = YES;
    return receiver;
}

// MARK: What is used

- (NSArray<OJUseInFile *> *)usesOfKind:(OJUseKind)kind named:(NSString *)name {
    NSMutableArray<OJUseInFile *> *found = [NSMutableArray array];
    for (NSString *path in self.paths) {
        OJSourceFile *file = [self fileAtPath:path];
        // a file that does not have the word has no use of it
        NSString *word = kind == OJUseKindSelector ? [name componentsSeparatedByString:@":"].firstObject : name;
        if (word.length && [file.text rangeOfString:word options:NSLiteralSearch].location == NSNotFound) continue;
        for (OJUse *use in file.uses) {
            if (use.kind == kind && [use.name isEqualToString:name]) [found addObject:[[OJUseInFile alloc] initWithFile:file use:use]];
        }
    }
    return found;
}

- (NSArray<OJUseInFile *> *)usesOfSelector:(NSString *)selector {
    return [self usesOfKind:OJUseKindSelector named:selector];
}

- (NSArray<OJUseInFile *> *)usesOfName:(NSString *)name {
    return [self usesOfKind:OJUseKindName named:name];
}

@end
