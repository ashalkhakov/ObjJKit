//
//  OJUBuildSystem.h
//  Objective-J, the UDCode extension
//
//  UDCode's build system for a Cappuccino project: the toolchain's commands
//  carried to UDCode, and its build's lines read with the toolchain's reader.
//  For a folder that is none, but has applications in its folders (a
//  server's web applications in Web/), a scheme for each, its commands run
//  in its folder, its page served as its settings say.
//

#import <UDCodeKit/UDCodeKit.h>

@class OJProject, OJToolchain;

@interface OJUBuildSystem : UDBuildSystem
/// The Cappuccino project the folder is (nil: it is none), and the toolchain
/// it uses, or its first application's (nil: none is installed), as they are now.
@property (nonatomic, readonly) OJProject *cappuccinoProject;
@property (nonatomic, readonly) OJToolchain *toolchain;
@end
