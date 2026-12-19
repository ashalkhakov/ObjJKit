//
//  OJToolchain.m
//  ObjJKit
//

#import "OJToolchain.h"
#import "OJProject.h"
#import "OJTemplate.h"
#import "OJToolOutputPrivate.h"

#if defined(_WIN32)
#include <winsock2.h>
#include <ws2tcpip.h>
#else
#include <sys/socket.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <unistd.h>
#endif

uint16_t OJFreeLocalPort(void) {
#if defined(_WIN32)
    WSADATA data;
    if (WSAStartup(MAKEWORD(2, 2), &data) != 0) return 0;
    SOCKET listener = socket(AF_INET, SOCK_STREAM, 0);
    if (listener == INVALID_SOCKET) {
        WSACleanup();
        return 0;
    }
#else
    int listener = socket(AF_INET, SOCK_STREAM, 0);
    if (listener < 0) return 0;
#endif
    struct sockaddr_in address;
    memset(&address, 0, sizeof address);
    address.sin_family = AF_INET;
    address.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    socklen_t length = sizeof address;
    uint16_t port = 0;
    if (bind(listener, (struct sockaddr *)&address, sizeof address) == 0
        && getsockname(listener, (struct sockaddr *)&address, &length) == 0) port = ntohs(address.sin_port);
#if defined(_WIN32)
    closesocket(listener);
    WSACleanup();
#else
    close(listener);
#endif
    return port;
}

NSString *OJShellCommandLine(NSArray<NSString *> *command) {
    NSMutableCharacterSet *plain = [NSMutableCharacterSet alphanumericCharacterSet];
    [plain addCharactersInString:@"_-+=:,./@%"];
    NSMutableArray<NSString *> *words = [NSMutableArray array];
    for (NSString *word in command) {
        if (word.length && [word rangeOfCharacterFromSet:plain.invertedSet].location == NSNotFound) {
            [words addObject:word];
        } else {
            [words addObject:[NSString stringWithFormat:@"'%@'", [word stringByReplacingOccurrencesOfString:@"'" withString:@"'\\''"]]];
        }
    }
    return [words componentsJoinedByString:@" "];
}

@implementation OJToolchain

+ (NSArray<Class> *)classes {
    return @[ [OJNodeToolchain class] ];
}

+ (NSArray<NSString *> *)defaultToolFolders {
    NSDictionary<NSString *, NSString *> *environment = [NSProcessInfo processInfo].environment;
    NSMutableArray<NSString *> *folders = [NSMutableArray array];
#if defined(_WIN32)
    NSString *separator = @";";
#else
    NSString *separator = @":";
#endif
    for (NSString *folder in [environment[@"PATH"] ?: @"" componentsSeparatedByString:separator]) {
        if (folder.length && ![folders containsObject:folder]) [folders addObject:folder];
    }
    NSMutableArray<NSString *> *npms = [NSMutableArray array];
    NSString *prefix = environment[@"NPM_CONFIG_PREFIX"] ?: environment[@"npm_config_prefix"];
#if defined(_WIN32)
    if (prefix.length) [npms addObject:prefix];
    if (environment[@"APPDATA"].length) [npms addObject:[environment[@"APPDATA"] stringByAppendingPathComponent:@"npm"]];
#else
    if (prefix.length) [npms addObject:[prefix stringByAppendingPathComponent:@"bin"]];
    for (NSString *name in @[ @".npm/bin", @".npm-global/bin", @".local/bin" ]) {
        [npms addObject:[NSHomeDirectory() stringByAppendingPathComponent:name]];
    }
    [npms addObjectsFromArray:@[ @"/opt/homebrew/bin", @"/usr/local/bin" ]];
#endif
    for (NSString *folder in npms) {
        if (![folders containsObject:folder]) [folders addObject:folder];
    }
    return folders;
}

+ (OJToolchain *)toolchainForProject:(OJProject *)project {
    return [self toolchainForProject:project toolFolders:[self defaultToolFolders]];
}

+ (OJToolchain *)toolchainForProject:(OJProject *)project toolFolders:(NSArray<NSString *> *)folders {
    if (!project) return nil;
    NSString *named = project.toolchainName;
    OJToolchain *serving = nil;
    for (Class kind in [self classes]) {
        if (named && ![[kind name] isEqualToString:named]) continue;
        OJToolchain *toolchain = [[kind alloc] initWithToolFolders:folders];
        // the one the settings name is the project's, installed or not:
        // what it cannot do says so
        if (named || [toolchain buildsProject:project]) return toolchain;
        if (!serving && [toolchain serveCommandForProject:project port:1]) serving = toolchain;
    }
    // a project nothing builds (no Jakefile: its page compiles its files) is run still
    return serving;
}

+ (OJToolchain *)installedToolchain {
    for (Class kind in [self classes]) {
        OJToolchain *toolchain = [[kind alloc] initWithToolFolders:[self defaultToolFolders]];
        if (toolchain.installed) return toolchain;
    }
    return nil;
}

+ (NSString *)name {
    return NSStringFromClass(self);
}

+ (NSString *)displayName {
    return [self name];
}

- (instancetype)initWithToolFolders:(NSArray<NSString *> *)folders {
    if ((self = [super init])) _toolFolders = [folders copy];
    return self;
}

- (NSString *)pathOfTool:(NSString *)name forProject:(OJProject *)project {
    NSMutableArray<NSString *> *folders = [NSMutableArray array];
    if (project) [folders addObject:[project.folderURL.path stringByAppendingPathComponent:@"node_modules/.bin"]];
    [folders addObjectsFromArray:_toolFolders];
#if defined(_WIN32)
    // a program, else npm's script for a shell, else its script for cmd
    NSArray<NSString *> *names = @[ [name stringByAppendingString:@".exe"], name, [name stringByAppendingString:@".cmd"] ];
#else
    NSArray<NSString *> *names = @[ name ];
#endif
    for (NSString *folder in folders) {
        for (NSString *file in names) {
            NSString *path = [folder stringByAppendingPathComponent:file];
            BOOL directory = NO;
            if (![[NSFileManager defaultManager] fileExistsAtPath:path isDirectory:&directory] || directory) continue;
#if !defined(_WIN32)
            if (![[NSFileManager defaultManager] isExecutableFileAtPath:path]) continue;
#endif
            return path;
        }
    }
    return nil;
}

/// What @a command prints, trimmed; nil: it could not run, or failed.
/// What @a command, run in @a folder (nil: here), wrote, its errors too
/// when @a errors; nil: it did not start. @a status: how it ended.
- (NSString *)outputOfCommand:(NSArray<NSString *> *)command inFolder:(NSString *)folder errors:(BOOL)errors status:(int *)status {
    NSTask *task = [[NSTask alloc] init];
    task.launchPath = command.firstObject;
    task.arguments = [command subarrayWithRange:NSMakeRange(1, command.count - 1)];
    if (folder) task.currentDirectoryPath = folder;
    NSPipe *output = [NSPipe pipe];
    task.standardOutput = output;
    task.standardError = errors ? (id)output : [NSFileHandle fileHandleWithNullDevice];
    task.standardInput = [NSFileHandle fileHandleWithNullDevice];
    @try {
        [task launch];
    } @catch (NSException *exception) {
        return nil;
    }
    NSData *data = [output.fileHandleForReading readDataToEndOfFile];
    [task waitUntilExit];
    if (status) *status = task.terminationStatus;
    NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"";
    return [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

- (NSString *)outputOfCommand:(NSArray<NSString *> *)command {
    int status = 0;
    NSString *text = [self outputOfCommand:command inFolder:nil errors:NO status:&status];
    return status == 0 ? text : nil;
}

- (OJProject *)makeProjectAtPath:(NSString *)path template:(OJTemplate *)template error:(NSError **)error {
    NSString *problem = nil;
    NSInteger code = OJErrorTool;
    NSArray<NSString *> *command = [self commandMakingProjectAtPath:path template:template];
    NSFileManager *files = [NSFileManager defaultManager];
    BOOL folder = NO;
    if (!command) {
        problem = [NSString stringWithFormat:@"%@ has no tool that makes a project.", [[self class] displayName]];
    } else if ([files fileExistsAtPath:path]) {
        problem = [NSString stringWithFormat:@"%@ is there already.", path.lastPathComponent];
        code = OJErrorFileExists;
    } else if (![files fileExistsAtPath:path.stringByDeletingLastPathComponent isDirectory:&folder] || !folder) {
        problem = [NSString stringWithFormat:@"There is no folder %@.", path.stringByDeletingLastPathComponent];
    }
    if (problem) {
        if (error) *error = [NSError errorWithDomain:OJErrorDomain code:code
                                            userInfo:@{ NSLocalizedDescriptionKey: problem }];
        return nil;
    }
    // (a tool may end well having made nothing: the folder says)
    NSString *said = [self outputOfCommand:command inFolder:path.stringByDeletingLastPathComponent errors:YES status:NULL];
    OJProject *project = [OJProject projectAtURL:[NSURL fileURLWithPath:path isDirectory:YES]];
    if (!project && error) {
        NSArray<NSString *> *lines = [said ?: @"" componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]];
        if (lines.count > 12) lines = [lines subarrayWithRange:NSMakeRange(lines.count - 12, 12)];
        NSString *tool = [command.firstObject lastPathComponent];
        *error = [NSError errorWithDomain:OJErrorDomain code:OJErrorTool userInfo:@{
            NSLocalizedDescriptionKey: [NSString stringWithFormat:@"%@ made no project of the template %@.", tool, template.name],
            NSLocalizedRecoverySuggestionErrorKey: said ? [lines componentsJoinedByString:@"\n"] : [tool stringByAppendingString:@" did not start."] }];
    }
    return project;
}

- (BOOL)isInstalled {
    return NO;
}

- (NSArray<OJTemplate *> *)projectTemplates {
    return @[];
}

- (NSArray<NSString *> *)commandMakingProjectAtPath:(NSString *)path template:(OJTemplate *)template {
    return nil;
}

- (NSArray<OJTemplate *> *)classTemplates {
    return [OJTemplate classTemplates];
}

- (NSString *)version {
    return nil;
}

- (BOOL)buildsProject:(OJProject *)project {
    return NO;
}

- (NSArray<NSString *> *)buildCommandForProject:(OJProject *)project {
    return nil;
}

- (NSArray<NSString *> *)cleanCommandForProject:(OJProject *)project {
    return nil;
}

- (NSArray<NSString *> *)testCommandForProject:(OJProject *)project files:(NSArray<NSString *> *)files
                                         tests:(NSDictionary<NSString *, NSArray<NSString *> *> *)tests {
    return nil;
}

- (NSDictionary<NSString *, NSString *> *)testEnvironmentDebuggedAtPort:(uint16_t)port {
    return nil;
}

- (NSArray<NSString *> *)testLibraryFoldersForProject:(OJProject *)project {
    return @[];
}

- (NSArray<NSString *> *)serveCommandForProject:(OJProject *)project port:(NSUInteger)port {
    return nil;
}

- (OJBuildOutput *)buildOutput {
    return [[OJBuildOutput alloc] init];
}

- (OJTestOutput *)testOutput {
    return [[OJTestOutput alloc] init];
}

@end

/// What node runs to serve a folder: its files, by their types, to this
/// machine alone. Cappuccino's own tools have no server.
static NSString *const OJNodeServer =
    @"const http=require('http'),fs=require('fs'),path=require('path');"
    @"const root=path.resolve(process.argv[1]),port=+process.argv[2];"
    @"const types={'.html':'text/html','.js':'text/javascript','.j':'text/plain','.sj':'text/plain',"
    @"'.css':'text/css','.json':'application/json','.plist':'text/plain','.cib':'text/plain',"
    @"'.png':'image/png','.jpg':'image/jpeg','.gif':'image/gif','.svg':'image/svg+xml',"
    @"'.woff':'font/woff','.woff2':'font/woff2','.map':'application/json'};"
    @"http.createServer((q,s)=>{"
    @"let name;try{name=decodeURIComponent(q.url.split('?')[0]);}catch(e){s.writeHead(400);s.end();return;}"
    @"let file=path.join(root,name);"
    @"if(file!==root&&!file.startsWith(root+path.sep)){s.writeHead(403);s.end();return;}"
    @"fs.stat(file,(e,st)=>{"
    @"if(!e&&st.isDirectory())file=path.join(file,'index.html');"
    @"fs.readFile(file,(e,data)=>{"
    @"if(e){s.writeHead(404,{'Content-Type':'text/plain'});s.end('Not found');return;}"
    @"s.writeHead(200,{'Content-Type':types[path.extname(file).toLowerCase()]||'application/octet-stream',"
    @"'Cache-Control':'no-store'});s.end(data);});});"
    @"}).listen(port,'127.0.0.1',()=>console.log('Serving '+root+' at http://127.0.0.1:'+port+'/'));";

@implementation OJNodeToolchain

+ (NSString *)name {
    return @"node";
}

+ (NSString *)displayName {
    return @"Cappuccino 1 (Node)";
}

- (BOOL)isInstalled {
    return [self pathOfTool:@"jake" forProject:nil] && [self pathOfTool:@"node" forProject:nil];
}

- (NSString *)version {
    NSString *capp = [self pathOfTool:@"capp" forProject:nil];
    return capp ? [self outputOfCommand:@[ capp, @"--version" ]] : nil;
}

- (NSArray<OJTemplate *> *)projectTemplates {
    NSString *capp = [self pathOfTool:@"capp" forProject:nil];
    NSString *listed = capp ? [self outputOfCommand:@[ capp, @"gen", @"--list-templates" ]] : nil;
    NSMutableArray<OJTemplate *> *templates = [NSMutableArray array];
    for (NSString *line in [listed componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]]) {
        NSString *name = [line stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if (name.length) [templates addObject:[OJTemplate projectTemplateNamed:name]];
    }
    return templates;
}

- (NSArray<NSString *> *)commandMakingProjectAtPath:(NSString *)path template:(OJTemplate *)template {
    NSString *capp = [self pathOfTool:@"capp" forProject:nil];
    return capp ? @[ capp, @"gen", @"-t", template.name, path ] : nil;
}

- (BOOL)buildsProject:(OJProject *)project {
    return project.jakefilePath && [self pathOfTool:@"jake" forProject:project] && [self pathOfTool:@"node" forProject:project];
}

- (NSArray<NSString *> *)buildCommandForProject:(OJProject *)project {
    NSString *jake = [self pathOfTool:@"jake" forProject:project];
    return jake && project.jakefilePath ? @[ jake ] : nil;
}

- (NSArray<NSString *> *)cleanCommandForProject:(OJProject *)project {
    NSString *jake = [self pathOfTool:@"jake" forProject:project];
    return jake && project.jakefilePath ? @[ jake, @"clean" ] : nil;
}

/// @a path as the tool is given it: from the project's folder, where it runs.
- (NSString *)nameOfFile:(NSString *)path inProject:(OJProject *)project {
    NSString *folder = [project.folderURL.path stringByAppendingString:@"/"];
    return [path hasPrefix:folder] ? [path substringFromIndex:folder.length] : path;
}

- (NSArray<NSString *> *)testLibraryFoldersForProject:(OJProject *)project {
    NSString *ojtest = [self pathOfTool:@"ojtest" forProject:project];
    if (!ojtest) return @[];
    // the package ojtest is of, as node finds it from the tool: beside it or
    // above, on its own or as cappuccino's
    NSArray<NSString *> *packages = @[ @"node_modules/@objj/ojtest", @"node_modules/@objj/cappuccino/node_modules/@objj/ojtest",
                                       @"lib/node_modules/@objj/ojtest", @"lib/node_modules/@objj/cappuccino/node_modules/@objj/ojtest" ];
    NSFileManager *files = [NSFileManager defaultManager];
    NSString *folder = ojtest.stringByResolvingSymlinksInPath.stringByDeletingLastPathComponent;
    while (folder.length > 1) {
        for (NSString *package in packages) {
            NSString *library = [[folder stringByAppendingPathComponent:package] stringByAppendingPathComponent:@"Frameworks/OJUnit"];
            BOOL directory = NO;
            if ([files fileExistsAtPath:library isDirectory:&directory] && directory) return @[ library ];
        }
        NSString *above = folder.stringByDeletingLastPathComponent;
        if ([above isEqualToString:folder]) break;
        folder = above;
    }
    return @[];
}

- (NSArray<NSString *> *)testCommandForProject:(OJProject *)project files:(NSArray<NSString *> *)files
                                         tests:(NSDictionary<NSString *, NSArray<NSString *> *> *)tests {
    NSString *ojtest = [self pathOfTool:@"ojtest" forProject:project];
    if (!ojtest) return nil;
    if (!files && !tests) files = project.testFiles;
    NSMutableArray<NSString *> *command = [NSMutableArray arrayWithObject:ojtest];
    for (NSString *file in files) [command addObject:[self nameOfFile:file inProject:project]];
    for (NSString *file in [tests.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        for (NSString *test in tests[file]) {
            [command addObject:[NSString stringWithFormat:@"%@:%@", [self nameOfFile:file inProject:project], test]];
        }
    }
    return command.count > 1 ? command : nil;
}

- (NSDictionary<NSString *, NSString *> *)testEnvironmentDebuggedAtPort:(uint16_t)port {
    return port ? @{ @"NODE_OPTIONS": [NSString stringWithFormat:@"--inspect-brk=127.0.0.1:%u", port] } : nil;
}

- (NSArray<NSString *> *)serveCommandForProject:(OJProject *)project port:(NSUInteger)port {
    NSString *node = [self pathOfTool:@"node" forProject:project];
    if (!node) return nil;
    return @[ node, @"-e", OJNodeServer, project.folderURL.path, [NSString stringWithFormat:@"%lu", (unsigned long)port] ];
}

- (OJBuildOutput *)buildOutput {
    return [[OJJakeBuildOutput alloc] init];
}

- (OJTestOutput *)testOutput {
    return [[OJUnitTestOutput alloc] init];
}

@end
