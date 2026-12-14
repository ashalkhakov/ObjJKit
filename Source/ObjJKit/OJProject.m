//
//  OJProject.m
//  ObjJKit
//

#import "OJProject.h"

@implementation OJProject {
    NSDictionary *_info;
    NSString *_folder;
}

+ (instancetype)projectAtURL:(NSURL *)folder {
    return [[self alloc] initWithFolderURL:folder];
}

- (NSString *)existing:(NSString *)name {
    NSString *path = [_folder stringByAppendingPathComponent:name];
    return [[NSFileManager defaultManager] fileExistsAtPath:path] ? path : nil;
}

- (instancetype)initWithFolderURL:(NSURL *)folder {
    if (!(self = [super init])) return nil;
    // as it is named: what names its files elsewhere names them the same
    _folder = [folder.path copy];
    _folderURL = [NSURL fileURLWithPath:_folder isDirectory:YES];
    NSData *data = [NSData dataWithContentsOfFile:[_folder stringByAppendingPathComponent:@"Info.plist"]];
    id info = data ? [NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:NULL error:NULL] : nil;
    if (![info isKindOfClass:[NSDictionary class]]) return nil;
    BOOL cappuccinos = NO;
    for (NSString *key in info) cappuccinos = cappuccinos || [key hasPrefix:@"CP"];
    if (!cappuccinos) return nil;
    _info = info;
    _jakefilePath = [[self existing:@"Jakefile"] ?: [self existing:@"Jakefile.j"] copy];
    _mainFilePath = [[self existing:@"main.j"] copy];
    if (!_jakefilePath && !_mainFilePath) return nil;
    return self;
}

- (NSString *)stringOfKey:(NSString *)key {
    id value = _info[key];
    return [value isKindOfClass:[NSString class]] && [value length] ? value : nil;
}

- (OJProjectKind)kind {
    return [[self stringOfKey:@"CPBundlePackageType"] isEqualToString:@"FMWK"] ? OJProjectKindFramework : OJProjectKindApplication;
}

- (NSString *)name {
    return [self stringOfKey:@"CPBundleName"] ?: _folder.lastPathComponent;
}

- (NSString *)principalClass {
    return [self stringOfKey:@"CPPrincipalClass"];
}

- (NSString *)page {
    return [self existing:@"index.html"] ? @"index.html" : nil;
}

- (NSString *)debugPage {
    return [self existing:@"index-debug.html"] ? @"index-debug.html" : self.page;
}

- (id)JSONOfFile:(NSString *)name {
    NSData *data = [NSData dataWithContentsOfFile:[_folder stringByAppendingPathComponent:name]];
    id value = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
    return [value isKindOfClass:[NSDictionary class]] ? value : nil;
}

- (NSArray<NSString *> *)frameworkFolders {
    NSDictionary *package = [self JSONOfFile:@"package.json"];
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (NSString *key in @[ @"objj-debug-frameworks", @"objj-frameworks" ]) {
        id listed = package[key];
        if (![listed isKindOfClass:[NSArray class]]) continue;
        for (id name in listed) {
            if ([name isKindOfClass:[NSString class]]) [names addObject:name];
        }
    }
    if (!names.count) [names addObjectsFromArray:@[ @"Frameworks/Debug", @"Frameworks" ]];
    NSMutableArray<NSString *> *folders = [NSMutableArray array];
    for (NSString *name in names) {
        NSString *path = [name isAbsolutePath] ? name : [_folder stringByAppendingPathComponent:name];
        BOOL directory = NO;
        if ([[NSFileManager defaultManager] fileExistsAtPath:path isDirectory:&directory] && directory
            && ![folders containsObject:path]) {
            [folders addObject:path];
        }
    }
    return folders;
}

/// The Objective-J files in @a folder and the folders in it, but those of
/// @a others' names and the hidden.
- (void)addSourcesIn:(NSString *)folder butIn:(NSSet<NSString *> *)others to:(NSMutableArray<NSString *> *)files {
    NSFileManager *manager = [NSFileManager defaultManager];
    for (NSString *name in [manager contentsOfDirectoryAtPath:folder error:NULL]) {
        if ([name hasPrefix:@"."] || [others containsObject:name]) continue;
        NSString *path = [folder stringByAppendingPathComponent:name];
        BOOL directory = NO;
        if (![manager fileExistsAtPath:path isDirectory:&directory]) continue;
        if (directory) [self addSourcesIn:path butIn:others to:files];
        else if ([name.pathExtension isEqualToString:@"j"]) [files addObject:path];
    }
}

- (NSArray<NSString *> *)sourceFiles {
    NSMutableArray<NSString *> *files = [NSMutableArray array];
    [self addSourcesIn:_folder butIn:[NSSet setWithArray:@[ @"Frameworks", @"Build", @"node_modules" ]] to:files];
    return [files sortedArrayUsingSelector:@selector(compare:)];
}

- (NSArray<NSString *> *)testFiles {
    NSMutableArray<NSString *> *files = [NSMutableArray array];
    for (NSString *path in self.sourceFiles) {
        if (![path.lastPathComponent hasSuffix:@"Test.j"]) continue;
        NSArray<NSString *> *inside = [[path substringFromIndex:_folder.length] pathComponents];
        if ([inside containsObject:@"Test"] || [inside containsObject:@"Tests"]) [files addObject:path];
    }
    return files;
}

- (NSString *)toolchainName {
    id cappuccino = [self JSONOfFile:@".udcode/settings.json"][@"cappuccino"];
    id name = [cappuccino isKindOfClass:[NSDictionary class]] ? cappuccino[@"toolchain"] : nil;
    return [name isKindOfClass:[NSString class]] && [name length] ? name : nil;
}

- (NSString *)pathOfImport:(NSString *)name framework:(BOOL)framework fromFile:(NSString *)file {
    NSArray<NSString *> *folders = framework ? self.frameworkFolders
        : @[ file ? file.stringByDeletingLastPathComponent : _folder ];
    for (NSString *folder in folders) {
        NSString *path = [folder stringByAppendingPathComponent:name].stringByStandardizingPath;
        BOOL directory = NO;
        if ([[NSFileManager defaultManager] fileExistsAtPath:path isDirectory:&directory] && !directory) return path;
    }
    return nil;
}

@end
