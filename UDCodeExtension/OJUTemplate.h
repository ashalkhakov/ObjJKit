//
//  OJUTemplate.h
//  Objective-J, the UDCode extension
//
//  A Cappuccino template in UDCode's chooser, its Cappuccino section: a
//  toolchain's project template (File › New › Project…), made in
//  OJUNewProjectDialog; a class template (File › New › File from
//  Template…), added to the window's project in OJUNewClassDialog.
//

#import <AppKit/AppKit.h>
#import <UDCodeKit/UDCodeKit.h>

NS_ASSUME_NONNULL_BEGIN

@class OJProject, OJTemplate, OJToolchain;

@interface OJUTemplate : UDTemplate

/// A project of @a template, made by @a toolchain.
- (instancetype)initWithProjectTemplate:(OJTemplate *)template toolchain:(OJToolchain *)toolchain;
/// A class of @a template, added to @a project.
- (instancetype)initWithClassTemplate:(OJTemplate *)template project:(OJProject *)project;

/// ObjJKit's template it stands for.
@property (nonatomic, readonly) OJTemplate *template;

@end

NS_ASSUME_NONNULL_END
