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
@end
