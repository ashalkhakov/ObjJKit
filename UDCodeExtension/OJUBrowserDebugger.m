//
//  OJUBrowserDebugger.m
//  Objective-J, the UDCode extension
//

#import "OJUBrowserDebugger.h"

NSString *const OJUBrowserDebuggerName = @"objj";

@implementation OJUBrowserDebugger

+ (NSString *)name {
    return OJUBrowserDebuggerName;
}

+ (NSString *)displayName {
    return @"Browser (Cappuccino)";
}

+ (NSArray<NSString *> *)adapterCommand {
    NSString *tool = [[NSBundle bundleForClass:self] pathForAuxiliaryExecutable:@"objj-dap"];
    return tool ? @[ tool ] : nil;
}

+ (BOOL)isAdapterCommand:(NSArray<NSString *> *)command {
    return [command.firstObject.lastPathComponent.stringByDeletingPathExtension isEqualToString:@"objj-dap"];
}

+ (NSString *)programAtPath:(NSString *)path {
    BOOL directory = NO;
    return [[NSFileManager defaultManager] fileExistsAtPath:path isDirectory:&directory] && !directory ? path : nil;
}

+ (NSDictionary *)launchArgumentsForProgram:(NSString *)program arguments:(NSArray<NSString *> *)arguments
                                  directory:(NSString *)directory
                                environment:(NSDictionary<NSString *, NSString *> *)environment {
    return @{ @"program": program, @"cwd": directory };
}

@end
