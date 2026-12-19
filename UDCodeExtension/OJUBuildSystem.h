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

/// A Cappuccino application's scheme, as Xcode's scheme editor shows it:
/// Run's Info is the page's URL where something of its own serves it, Run
/// takes no arguments, and its one Pre-action is what serves it (run in its
/// folder while the page is open, when nothing answers at the URL). Saved in
/// its folder's settings ("cappuccino": { "url", "serve" }), each value
/// edited in their text by UDCode's UDProject. Its run options
/// (UDSchemeRunOptions, UDSchemeAction) are made by name, so that the
/// extension loads in an UDCode whose SDK has none.
@interface OJUScheme : UDScheme
- (instancetype)initWithName:(NSString *)name buildSystem:(UDBuildSystem *)buildSystem settings:(NSDictionary *)settings
           cappuccinoProject:(OJProject *)project;
@property (nonatomic, readonly) OJProject *cappuccinoProject;
/// What Edit Scheme… shows (a UDSchemeRunOptions); nil in an UDCode without them.
- (id)runOptions;
/// @a options' URL and pre-action written to its settings.
- (BOOL)saveRunOptions:(id)options error:(NSError **)error;
@end
