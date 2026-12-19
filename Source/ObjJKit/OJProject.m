//
//  OJProject.m
//  ObjJKit
//

#import "OJProject.h"
#import "OJTemplate.h"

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

- (NSString *)addClassNamed:(NSString *)name superclassName:(NSString *)superclassName
                   template:(OJTemplate *)template error:(NSError **)error {
    NSString *problem = [template problemWithClassName:name];
    NSInteger code = OJErrorClassName;
    if (!problem && superclassName.length) {
        problem = [template problemWithSuperclassName:superclassName];
        code = OJErrorSuperclassName;
    }
    if (problem) {
        if (error) *error = [NSError errorWithDomain:OJErrorDomain code:code userInfo:@{ NSLocalizedDescriptionKey: problem }];
        return nil;
    }
    NSFileManager *files = [NSFileManager defaultManager];
    NSString *inside = @"";
    if (template.testCase) inside = [self existing:@"Tests"] && ![self existing:@"Test"] ? @"Tests" : @"Test";
    NSString *folder = [_folder stringByAppendingPathComponent:inside];
    NSString *path = [folder stringByAppendingPathComponent:[name stringByAppendingPathExtension:@"j"]];
    if ([files fileExistsAtPath:path]) {
        NSString *said = [NSString stringWithFormat:@"%@ is there already.", [inside stringByAppendingPathComponent:path.lastPathComponent]];
        if (error) *error = [NSError errorWithDomain:OJErrorDomain code:OJErrorFileExists userInfo:@{ NSLocalizedDescriptionKey: said }];
        return nil;
    }
    // a superclass of the project's own: the file named for it
    NSString *import = nil;
    if (superclassName.length && ![superclassName isEqualToString:template.superclassName]) {
        NSString *wanted = [superclassName stringByAppendingPathExtension:@"j"];
        for (NSString *source in self.sourceFiles) {
            if (![source.lastPathComponent isEqualToString:wanted]) continue;
            NSString *fromFolder = [source substringFromIndex:_folder.length + 1];
            import = inside.length ? [@"../" stringByAppendingString:fromFolder] : fromFolder;
            if ([fromFolder hasPrefix:[inside stringByAppendingString:@"/"]]) import = [fromFolder substringFromIndex:inside.length + 1];
            break;
        }
    }
    NSString *text = [template textForClassNamed:name superclassName:superclassName import:import];
    if (![files createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:error]
        || ![text writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:error]) return nil;
    if (inside.length && ![self keepFolderOutOfTheBuild:inside error:error]) return nil;
    return path;
}

- (NSString *)jakefileTextBuildingWithoutFolder:(NSString *)folder {
    NSString *text = _jakefilePath ? [NSString stringWithContentsOfFile:_jakefilePath encoding:NSUTF8StringEncoding error:NULL] : nil;
    if (!text) return nil;
    // every .j of the project, less what is excluded
    NSRegularExpression *sources = [NSRegularExpression regularExpressionWithPattern:
        @"new\\s+FileList\\(\\s*[\"']\\*\\*/\\*\\.j[\"']\\s*\\)(?:\\s*\\.exclude\\((?:[^()]|\\([^()]*\\))*\\))*" options:0 error:NULL];
    NSString *named = [NSString stringWithFormat:@"[\"']%@[\"'/]", folder];
    NSMutableString *changed = [text mutableCopy];
    for (NSTextCheckingResult *found in [sources matchesInString:text options:0 range:NSMakeRange(0, text.length)].reverseObjectEnumerator) {
        NSString *list = [text substringWithRange:found.range];
        if ([list rangeOfString:named options:NSRegularExpressionSearch].location != NSNotFound) continue;
        [changed insertString:[NSString stringWithFormat:@".exclude(\"%@/**\")", folder] atIndex:NSMaxRange(found.range)];
    }
    return [changed isEqualToString:text] ? nil : changed;
}

- (BOOL)keepFolderOutOfTheBuild:(NSString *)folder error:(NSError **)error {
    NSString *text = [self jakefileTextBuildingWithoutFolder:folder];
    return !text || [text writeToFile:_jakefilePath atomically:YES encoding:NSUTF8StringEncoding error:error];
}

- (NSString *)toolchainName {
    id cappuccino = [self JSONOfFile:@".udcode/settings.json"][@"cappuccino"];
    id name = [cappuccino isKindOfClass:[NSDictionary class]] ? cappuccino[@"toolchain"] : nil;
    return [name isKindOfClass:[NSString class]] && [name length] ? name : nil;
}

- (NSString *)sourceFolderOfFramework:(NSString *)name {
    id cappuccino = [self JSONOfFile:@".udcode/settings.json"][@"cappuccino"];
    id sources = [cappuccino isKindOfClass:[NSDictionary class]] ? cappuccino[@"sources"] : nil;
    id folder = [sources isKindOfClass:[NSDictionary class]] ? sources[name] : nil;
    if (![folder isKindOfClass:[NSString class]] || ![folder length]) return nil;
    NSString *path = [folder stringByExpandingTildeInPath];
    if (!path.isAbsolutePath) path = [_folder stringByAppendingPathComponent:path];
    return path.stringByStandardizingPath;
}

+ (NSArray<OJProject *> *)projectsInFolderURL:(NSURL *)folder {
    OJProject *itself = [self projectAtURL:folder];
    if (itself) return @[ itself ];
    NSMutableArray<OJProject *> *found = [NSMutableArray array];
    [self addProjectsInFolder:folder.path depth:3 to:found];
    [found sortUsingDescriptors:@[ [NSSortDescriptor sortDescriptorWithKey:@"folderURL.path" ascending:YES] ]];
    return found;
}

+ (void)addProjectsInFolder:(NSString *)folder depth:(NSUInteger)depth to:(NSMutableArray<OJProject *> *)found {
    if (!depth) return;
    NSFileManager *files = [NSFileManager defaultManager];
    NSSet *skipped = [NSSet setWithObjects:@"node_modules", @"Build", @"build", @"Frameworks", nil];
    for (NSString *name in [files contentsOfDirectoryAtPath:folder error:NULL]) {
        if ([name hasPrefix:@"."] || [skipped containsObject:name]) continue;
        NSString *path = [folder stringByAppendingPathComponent:name];
        BOOL directory = NO;
        if (![files fileExistsAtPath:path isDirectory:&directory] || !directory) continue;
        OJProject *project = [self projectAtURL:[NSURL fileURLWithPath:path isDirectory:YES]];
        if (project) [found addObject:project];
        else [self addProjectsInFolder:path depth:depth - 1 to:found];
    }
}

- (NSDictionary *)cappuccinoSettings {
    id cappuccino = [self JSONOfFile:@".udcode/settings.json"][@"cappuccino"];
    return [cappuccino isKindOfClass:[NSDictionary class]] ? cappuccino : @{};
}

/// @a path from the project's folder, standardized.
- (NSString *)absolutePath:(NSString *)path {
    path = [path stringByExpandingTildeInPath];
    if (!path.isAbsolutePath) path = [_folder stringByAppendingPathComponent:path];
    return path.stringByStandardizingPath;
}

- (NSString *)servedURL {
    id url = self.cappuccinoSettings[@"url"];
    return [url isKindOfClass:[NSString class]] && [url length] ? url : nil;
}

- (NSArray<NSString *> *)serveCommand {
    id serve = self.cappuccinoSettings[@"serve"];
    if (![serve isKindOfClass:[NSArray class]] || ![serve count]) return nil;
    for (id each in serve) if (![each isKindOfClass:[NSString class]]) return nil;
    return serve;
}

- (BOOL)saveServedURL:(NSString *)url serveCommand:(NSArray<NSString *> *)serve error:(NSError **)error {
    NSString *path = [_folder stringByAppendingPathComponent:@".udcode/settings.json"];
    NSData *data = [NSData dataWithContentsOfFile:path];
    id settings = data ? [NSJSONSerialization JSONObjectWithData:data options:NSJSONReadingMutableContainers error:error] : [NSMutableDictionary dictionary];
    if (!settings) return NO;
    if (![settings isKindOfClass:[NSMutableDictionary class]]) {
        if (error) *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadCorruptFileError userInfo:@{ NSFilePathErrorKey: path }];
        return NO;
    }
    NSMutableDictionary *cappuccino = [settings[@"cappuccino"] isKindOfClass:[NSDictionary class]] ? [settings[@"cappuccino"] mutableCopy]
                                                                                                    : [NSMutableDictionary dictionary];
    if (url.length) cappuccino[@"url"] = url;
    else [cappuccino removeObjectForKey:@"url"];
    if (serve.count) cappuccino[@"serve"] = serve;
    else [cappuccino removeObjectForKey:@"serve"];
    if (cappuccino.count) settings[@"cappuccino"] = cappuccino;
    else [settings removeObjectForKey:@"cappuccino"];
    NSData *written = [NSJSONSerialization dataWithJSONObject:settings options:NSJSONWritingPrettyPrinted error:error];
    if (!written) return NO;
    if (![[NSFileManager defaultManager] createDirectoryAtPath:path.stringByDeletingLastPathComponent withIntermediateDirectories:YES
                                                    attributes:nil error:error]) return NO;
    return [written writeToFile:path options:NSDataWritingAtomic error:error];
}

- (NSString *)buildCommandLine {
    id build = self.cappuccinoSettings[@"build"];
    return [build isKindOfClass:[NSString class]] && [build length] ? build : nil;
}

/// The served URL's folder, as its text says it (Foundation's URL paths
/// lose a trailing slash): /desk/ of …/desk/ and of …/desk/index.html.
- (NSString *)servedFolderPath {
    NSString *url = self.servedURL;
    NSRange scheme = url ? [url rangeOfString:@"://"] : NSMakeRange(NSNotFound, 0);
    if (scheme.location == NSNotFound) return nil;
    NSUInteger start = NSMaxRange(scheme);
    NSRange end = [url rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"?#"]
                                       options:0 range:NSMakeRange(start, url.length - start)];
    NSString *rest = [url substringWithRange:NSMakeRange(start, (end.location == NSNotFound ? url.length : end.location) - start)];
    NSRange slash = [rest rangeOfString:@"/"];
    if (slash.location == NSNotFound) return @"/";
    NSString *path = [rest substringFromIndex:slash.location];
    return [path substringToIndex:[path rangeOfString:@"/" options:NSBackwardsSearch].location + 1];
}

- (NSDictionary<NSString *, NSString *> *)pathMapping {
    NSMutableDictionary<NSString *, NSString *> *mapping = [NSMutableDictionary dictionary];
    NSString *own = self.servedFolderPath;
    if (own) mapping[own] = _folder;
    id named = self.cappuccinoSettings[@"pathMapping"];
    if ([named isKindOfClass:[NSDictionary class]]) {
        for (id key in named) {
            id folder = named[key];
            if ([key isKindOfClass:[NSString class]] && [folder isKindOfClass:[NSString class]] && [folder length]) {
                mapping[key] = [self absolutePath:folder];
            }
        }
    }
    return mapping;
}

- (NSString *)browserPath {
    id cappuccino = [self JSONOfFile:@".udcode/settings.json"][@"cappuccino"];
    id path = [cappuccino isKindOfClass:[NSDictionary class]] ? cappuccino[@"browser"] : nil;
    return [path isKindOfClass:[NSString class]] && [path length] ? path : nil;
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
