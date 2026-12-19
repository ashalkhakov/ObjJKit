//
//  OJUNewProjectDialog.h
//  Objective-J, the UDCode extension
//
//  A new Cappuccino project (OJUNewProject.xib): a toolchain's template, a
//  name and where its folder goes; Create has the toolchain make it.
//

#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

@class OJToolchain, OJProject, OJTemplate;

@interface OJUNewProjectDialog : NSWindowController <NSTextFieldDelegate>

/// Projects of @a toolchain's templates, offered in the folder @a location.
- (instancetype)initWithToolchain:(OJToolchain *)toolchain location:(NSString *)location;
/// Projects of @a templates (one: the template UDCode's chooser chose, shown
/// but not to be changed).
- (instancetype)initWithToolchain:(OJToolchain *)toolchain templates:(NSArray<OJTemplate *> *)templates location:(NSString *)location;

@property (nonatomic, weak) IBOutlet NSPopUpButton *templatePopUp;
@property (nonatomic, weak) IBOutlet NSTextField *summaryField;
/// What is wrong with the templates, under them.
@property (nonatomic, weak) IBOutlet NSTextField *templateProblemField;
@property (nonatomic, weak) IBOutlet NSTextField *nameField;
/// What is wrong with the name, under it.
@property (nonatomic, weak) IBOutlet NSTextField *nameProblemField;
@property (nonatomic, weak) IBOutlet NSTextField *locationField;
/// What the toolchain said when it made no project there.
@property (nonatomic, weak) IBOutlet NSTextField *problemField;
@property (nonatomic, weak) IBOutlet NSButton *createButton;

/// Shows it until it is created or cancelled.
- (NSModalResponse)runModal;
/// What Create made; nil: nothing yet.
@property (nonatomic, readonly, nullable) OJProject *madeProject;

- (IBAction)templateChanged:(nullable id)sender;
- (IBAction)chooseLocation:(nullable id)sender;
- (IBAction)create:(nullable id)sender;
- (IBAction)cancel:(nullable id)sender;

@end

NS_ASSUME_NONNULL_END
