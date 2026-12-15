//
//  OJWorkspace.m
//  objj-lsp
//

#import "OJWorkspace.h"

@implementation OJWorkspace

- (instancetype)initWithFolder:(NSString *)folder {
    if ((self = [super init])) {
        _project = folder ? [OJProject projectAtURL:[NSURL fileURLWithPath:folder]] : nil;
        _index = [[OJSourceIndex alloc] initWithProject:_project];
        if (_project) _index.libraryFolders = [[OJToolchain toolchainForProject:_project] testLibraryFoldersForProject:_project];
    }
    return self;
}

+ (NSString *)pathOfURI:(NSString *)uri {
    NSURL *url = [NSURL URLWithString:uri];
    if (![url.scheme isEqualToString:@"file"]) return nil;
    NSString *path = url.path;
    // file:///C:/x names C:/x
    if (path.length >= 3 && [path characterAtIndex:0] == '/' && [path characterAtIndex:2] == ':') path = [path substringFromIndex:1];
    return path.length ? path : nil;
}

+ (NSString *)URIOfPath:(NSString *)path {
    NSMutableCharacterSet *plain = [NSMutableCharacterSet alphanumericCharacterSet];
    [plain addCharactersInString:@"-._~/:"];
    NSString *escaped = [path stringByAddingPercentEncodingWithAllowedCharacters:plain];
    return [escaped hasPrefix:@"/"] ? [@"file://" stringByAppendingString:escaped] : [@"file:///" stringByAppendingString:escaped];
}

+ (NSDictionary *)position:(NSUInteger)index inFile:(OJSourceFile *)file {
    return @{ @"line": @([file lineOfIndex:index] - 1), @"character": @([file columnOfIndex:index]) };
}

+ (NSDictionary *)range:(NSRange)range inFile:(OJSourceFile *)file {
    return @{ @"start": [self position:range.location inFile:file], @"end": [self position:NSMaxRange(range) inFile:file] };
}

+ (NSDictionary *)locationOfRange:(NSRange)range inFile:(OJSourceFile *)file {
    if (!file.path) return nil;
    return @{ @"uri": [self URIOfPath:file.path], @"range": [self range:range inFile:file] };
}

- (void)setText:(NSString *)text ofDocument:(NSString *)uri {
    NSString *path = [OJWorkspace pathOfURI:uri];
    if (path) [_index setText:text forPath:path];
}

- (OJSourceFile *)fileOfDocument:(NSString *)uri {
    NSString *path = [OJWorkspace pathOfURI:uri];
    return path ? [_index fileAtPath:path] : nil;
}

- (NSDictionary *)diagnostic:(NSString *)message range:(NSRange)range inFile:(OJSourceFile *)file {
    return @{ @"range": [OJWorkspace range:range inFile:file], @"severity": @1, @"source": @"objj", @"message": message };
}

- (NSArray<NSDictionary *> *)diagnosticsOfDocument:(NSString *)uri {
    OJSourceFile *file = [self fileOfDocument:uri];
    NSMutableArray<NSDictionary *> *diagnostics = [NSMutableArray array];
    if (!file || !_project) return diagnostics;
    NSArray<NSString *> *frameworks = _index.frameworkNames;
    for (OJImport *import in file.imports) {
        if (!import.framework) {
            if (![_project pathOfImport:import.name framework:NO fromFile:file.path]) {
                [diagnostics addObject:[self diagnostic:[NSString stringWithFormat:@"No file \"%@\"", import.name]
                                                  range:import.nameRange inFile:file]];
            }
            continue;
        }
        // a framework's: one the index reads says which files it has
        NSRange slash = [import.name rangeOfString:@"/"];
        NSString *framework = slash.location == NSNotFound ? nil : [import.name substringToIndex:slash.location];
        if (!framework || ![frameworks containsObject:framework]) continue;
        NSString *named = [import.name substringFromIndex:NSMaxRange(slash)];
        if (![[_index filesOfFramework:framework] containsObject:named]
            && ![_project pathOfImport:import.name framework:YES fromFile:file.path]) {
            [diagnostics addObject:[self diagnostic:[NSString stringWithFormat:@"%@ has no file \"%@\"", framework, named]
                                              range:import.nameRange inFile:file]];
        }
    }
    // a superclass nothing declares, where the frameworks' classes are known
    if ([_index classNamed:@"CPObject"]) {
        for (OJDeclaration *declaration in file.declarations) {
            NSString *superclass = declaration.kind == OJDeclarationKindClass ? declaration.superclassName : nil;
            if (!superclass || [_index classNamed:superclass]) continue;
            NSRange found = [file.text rangeOfString:superclass options:NSLiteralSearch
                                               range:NSMakeRange(NSMaxRange(declaration.nameRange), NSMaxRange(declaration.range) - NSMaxRange(declaration.nameRange))];
            [diagnostics addObject:[self diagnostic:[NSString stringWithFormat:@"No class \"%@\"", superclass]
                                              range:found.location == NSNotFound ? declaration.nameRange : found inFile:file]];
        }
    }
    return diagnostics;
}

@end
