//
//  OJUNewClassDialog.h
//  Objective-J, the UDCode extension
//
//  A new Objective-J class (OJUNewClass.xib): what the class starts as, its
//  name and its superclass; Create has the project add its file.
//

#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

@class OJProject, OJTemplate;

@interface OJUNewClassDialog : NSWindowController <NSTextFieldDelegate>

/// A class of one of @a templates, for @a project.
- (instancetype)initWithProject:(OJProject *)project templates:(NSArray<OJTemplate *> *)templates;

@property (nonatomic, weak) IBOutlet NSPopUpButton *templatePopUp;
@property (nonatomic, weak) IBOutlet NSTextField *summaryField;
@property (nonatomic, weak) IBOutlet NSTextField *nameField;
/// What is wrong with the name, under it.
@property (nonatomic, weak) IBOutlet NSTextField *nameProblemField;
@property (nonatomic, weak) IBOutlet NSTextField *superclassField;
/// What is wrong with the superclass, under it.
@property (nonatomic, weak) IBOutlet NSTextField *superclassProblemField;
@property (nonatomic, weak) IBOutlet NSButton *createButton;

/// Shows it until it is created or cancelled.
- (NSModalResponse)runModal;
/// The file Create made; nil: none yet.
@property (nonatomic, readonly, copy, nullable) NSString *madeFile;

- (IBAction)templateChanged:(nullable id)sender;
- (IBAction)create:(nullable id)sender;
- (IBAction)cancel:(nullable id)sender;

@end

NS_ASSUME_NONNULL_END
