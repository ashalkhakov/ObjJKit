//
//  OJSourceFiles.m
//  objj-dap
//

#import "OJSourceFiles.h"
#import "OJSourceMap.h"
#import <ObjJKit/ObjJKit.h>

static NSInteger OJLongerPrefixFirst(NSArray<NSString *> *a, NSArray<NSString *> *b, void *context) {
    NSUInteger one = [a[0] length], other = [b[0] length];
    return one > other ? NSOrderedAscending : one < other ? NSOrderedDescending : NSOrderedSame;
}

@implementation OJSourceFiles {
    OJProject *_project;
    NSString *_folder;
    NSString *_baseURL;
    NSArray<NSArray<NSString *> *> *_mapping;              // URL prefix, folder: the longest first
    NSMutableDictionary<NSString *, NSString *> *_files;    // a script's source's file, once looked for
    NSMutableSet<NSString *> *_kept;                        // those of them that are copies
}

- (instancetype)initWithProject:(OJProject *)project baseURL:(NSString *)baseURL keptFolder:(NSString *)keptFolder {
    if (!(self = [super init])) return nil;
    _project = project;
    _folder = [project.folderURL.path copy];
    _baseURL = [baseURL copy];
    NSURL *base = [NSURL URLWithString:baseURL];
    NSString *origin = base.host ? [NSString stringWithFormat:@"%@://%@%@", base.scheme, base.host,
                                    base.port ? [NSString stringWithFormat:@":%@", base.port] : @""] : @"";
    NSMutableArray<NSArray<NSString *> *> *mapping = [NSMutableArray array];
    NSDictionary<NSString *, NSString *> *paths = project.pathMapping;
    for (NSString *key in paths) {
        NSString *prefix = [key rangeOfString:@"://"].location != NSNotFound ? key : [origin stringByAppendingString:key];
        if (![prefix hasSuffix:@"/"]) prefix = [prefix stringByAppendingString:@"/"];
        [mapping addObject:@[ prefix, paths[key] ]];
    }
    [mapping sortUsingFunction:OJLongerPrefixFirst context:NULL];
    _mapping = mapping;
    _files = [NSMutableDictionary dictionary];
    _kept = [NSMutableSet set];
    if (!keptFolder) {
        NSString *caches = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject ?: NSTemporaryDirectory();
        uint64_t hash = 14695981039346656037ULL;
        for (const char *each = _folder.UTF8String ?: ""; *each; each++) hash = (hash ^ (uint8_t)*each) * 1099511628211ULL;
        NSString *named = [NSString stringWithFormat:@"%@-%016llx", _folder.lastPathComponent ?: @"project", (unsigned long long)hash];
        keptFolder = [[caches stringByAppendingPathComponent:@"objj-dap"] stringByAppendingPathComponent:named];
    }
    _keptFolder = [keptFolder copy];
    return self;
}

- (NSString *)pathOfURL:(NSString *)URL {
    for (NSArray<NSString *> *mapped in _mapping) {
        NSString *path = [self pathOfURL:URL under:mapped[0] in:mapped[1]];
        if (path) return path;
    }
    return [self pathOfURL:URL under:_baseURL in:_folder];
}

/// The file in @a folder that @a URL is, served under @a prefix.
- (NSString *)pathOfURL:(NSString *)URL under:(NSString *)prefix in:(NSString *)folder {
    if (![URL hasPrefix:prefix]) return nil;
    NSString *inside = [URL substringFromIndex:prefix.length];
    NSRange end = [inside rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"?#"]];
    if (end.location != NSNotFound) inside = [inside substringToIndex:end.location];
    NSString *path = [folder stringByAppendingPathComponent:inside.stringByRemovingPercentEncoding ?: inside];
    BOOL directory = NO;
    return [[NSFileManager defaultManager] fileExistsAtPath:path isDirectory:&directory] && !directory ? path : nil;
}

- (NSString *)frameworkOfScriptURL:(NSString *)scriptURL file:(NSString **)file {
    if (![scriptURL hasPrefix:_baseURL]) return nil;
    NSString *inside = [scriptURL substringFromIndex:_baseURL.length];
    NSRange end = [inside rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"?#"]];
    if (end.location != NSNotFound) inside = [inside substringToIndex:end.location];
    NSArray<NSString *> *parts = [inside.stringByRemovingPercentEncoding ?: inside componentsSeparatedByString:@"/"];
    NSUInteger at = [parts indexOfObject:@"Frameworks"];
    if (at == NSNotFound) return nil;
    at++;
    if (at < parts.count && [parts[at] isEqualToString:@"Debug"]) at++;
    if (at + 1 >= parts.count) return nil;
    NSString *named = [[parts subarrayWithRange:NSMakeRange(at + 1, parts.count - at - 1)] componentsJoinedByString:@"/"];
    if (file) *file = [named.stringByDeletingPathExtension stringByAppendingPathExtension:@"j"];
    return parts[at];
}

- (NSString *)fileOfSource:(NSString *)source ofMap:(OJSourceMap *)map scriptURL:(NSString *)scriptURL {
    NSString *key = [NSString stringWithFormat:@"%@\n%@", scriptURL, source];
    NSString *known = _files[key];
    if (known) return known.length ? known : nil;
    NSString *found = [self pathOfURL:source];
    if (!found) {
        NSFileManager *files = [NSFileManager defaultManager];
        NSURL *URL = [NSURL URLWithString:source];
        NSString *built = URL.isFileURL ? URL.path : nil;
        NSString *name = built.lastPathComponent ?: source.lastPathComponent;
        NSString *file = nil, *framework = [self frameworkOfScriptURL:scriptURL file:&file];
        // a script's other sources (what the compiler made up) are not its file
        if (![file.lastPathComponent isEqualToString:name]) file = nil;
        NSMutableArray<NSString *> *places = [NSMutableArray array];
        NSString *named = framework ? [_project sourceFolderOfFramework:framework] : nil;
        if (named && file) [places addObject:[named stringByAppendingPathComponent:file]];
        if (named) [places addObject:[named stringByAppendingPathComponent:name]];
        if (built) [places addObject:built];
        if (built && framework) {
            NSString *beside = [built.stringByDeletingLastPathComponent stringByAppendingPathComponent:framework];
            if (file) [places addObject:[beside stringByAppendingPathComponent:file]];
            [places addObject:[beside stringByAppendingPathComponent:name]];
        }
        for (NSString *place in places) {
            BOOL folder = NO;
            if (![files fileExistsAtPath:place isDirectory:&folder] || folder) continue;
            found = place;
            break;
        }
        if (!found && name.length && [map contentOfSource:source]) {
            found = [[_keptFolder stringByAppendingPathComponent:framework ?: @"Sources"] stringByAppendingPathComponent:file ?: name];
            [_kept addObject:found];
        }
    }
    _files[key] = found ?: @"";
    return found;
}

- (void)keepSource:(NSString *)source ofMap:(OJSourceMap *)map scriptURL:(NSString *)scriptURL {
    NSString *path = [self fileOfSource:source ofMap:map scriptURL:scriptURL], *text = [map contentOfSource:source];
    if (!path || !text || ![_kept containsObject:path]) return;
    if ([[NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:NULL] isEqualToString:text]) return;
    NSFileManager *files = [NSFileManager defaultManager];
    [files createDirectoryAtPath:path.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:NULL];
    [files removeItemAtPath:path error:NULL];
    if ([text writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:NULL]) {
        [files setAttributes:@{ NSFilePosixPermissions: @0444 } ofItemAtPath:path error:NULL];
    }
}

+ (BOOL)isFile:(NSString *)one theFile:(NSString *)other {
    return [one isEqualToString:other] || [one.stringByResolvingSymlinksInPath isEqualToString:other.stringByResolvingSymlinksInPath];
}

@end
