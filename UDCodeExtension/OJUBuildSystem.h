//
//  OJUBuildSystem.h
//  Objective-J, the UDCode extension
//
//  UDCode's build system for a Cappuccino project: the toolchain's commands
//  carried to UDCode, and its build's lines read with the toolchain's reader.
//

#import <UDCodeKit/UDCodeKit.h>

@class OJProject, OJToolchain;

@interface OJUBuildSystem : UDBuildSystem
/// The Cappuccino project the folder is, and the toolchain it uses (nil:
/// none is installed), as they are now.
@property (nonatomic, readonly) OJProject *cappuccinoProject;
@property (nonatomic, readonly) OJToolchain *toolchain;

/// One line of its build's output: the issue the toolchain's reader finds
/// in it. UDCode asks this of a project's build system where its
/// UDBuildSystem has the method (UDCodeKit#98); an older UDCode reads a
/// compiler's lines only, and the build's issues stay in its log.
- (BOOL)readLine:(NSString *)line inFolder:(NSString *)folder
      diagnostic:(UDDiagnosticItem **)diagnostic path:(NSString **)path;
@end
