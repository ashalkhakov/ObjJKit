//
//  OJUNewClassDialog.m
//  Objective-J, the UDCode extension
//

#import "OJUNewClassDialog.h"
#import <ObjJKit/ObjJKit.h>

@implementation OJUNewClassDialog {
    OJProject *_project;
    NSArray<OJTemplate *> *_templates;
    BOOL _modal;
}

- (instancetype)initWithProject:(OJProject *)project templates:(NSArray<OJTemplate *> *)templates {
    // its XIB from the bundle it is in, not the app's
    NSBundle *bundle = [NSBundle bundleForClass:[OJUNewClassDialog class]];
    self = [super initWithWindowNibPath:[bundle pathForResource:@"OJUNewClass" ofType:@"nib"] ?: [bundle pathForResource:@"OJUNewClass" ofType:@"xib"]
                                  owner:self];
    if (!self) return nil;
    _project = project;
    _templates = [templates copy];
    return self;
}

- (void)windowDidLoad {
    [super windowDidLoad];
    [self.templatePopUp removeAllItems];
    [self.templatePopUp addItemsWithTitles:[_templates valueForKey:@"name"]];
    self.templatePopUp.enabled = _templates.count > 1;
    [self templateChanged:nil];
}

- (OJTemplate *)template {
    NSInteger chosen = self.templatePopUp.indexOfSelectedItem;
    return chosen >= 0 && chosen < (NSInteger)_templates.count ? _templates[(NSUInteger)chosen] : nil;
}

- (NSString *)name {
    return [self.nameField.stringValue stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

- (NSString *)superclassName {
    return [self.superclassField.stringValue stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

/// What is typed, as the template takes it: each field's problem under it,
/// and Create only for what can be made.
- (void)showWhatIsTyped {
    OJTemplate *template = self.template;
    NSString *name = self.name;
    NSString *problem = name.length ? [template problemWithClassName:name] : nil;
    NSString *superclassProblem = [template problemWithSuperclassName:self.superclassName];
    self.nameProblemField.stringValue = problem ?: @"";
    self.superclassProblemField.stringValue = superclassProblem ?: @"";
    self.createButton.enabled = template && name.length && !problem && !superclassProblem;
}

- (IBAction)templateChanged:(id)sender {
    OJTemplate *template = self.template;
    self.summaryField.stringValue = template.summary ?: @"";
    // the template's own superclass, unless another is typed
    [self.superclassField.cell setPlaceholderString:template.superclassName ?: @""];
    [self.nameField.cell setPlaceholderString:template.testCase ? @"MyClassTest" : @"MyClass"];
    [self showWhatIsTyped];
}

- (void)controlTextDidChange:(NSNotification *)notification {
    [self showWhatIsTyped];
}

- (NSModalResponse)runModal {
    [self.window center];
    _modal = YES;
    NSModalResponse response = [NSApp runModalForWindow:self.window];
    _modal = NO;
    return response;
}

- (void)endWithResponse:(NSModalResponse)response {
    if (_modal) [NSApp stopModalWithCode:response];
    [self.window orderOut:nil];
}

- (IBAction)create:(id)sender {
    [self showWhatIsTyped];
    if (![self.createButton isEnabled]) return;
    NSString *superclass = self.superclassName;
    NSError *error = nil;
    _madeFile = [[_project addClassNamed:self.name superclassName:superclass.length ? superclass : nil template:self.template error:&error] copy];
    if (!_madeFile) {
        NSTextField *field = error.code == OJErrorSuperclassName ? self.superclassProblemField : self.nameProblemField;
        field.stringValue = error.localizedDescription ?: @"";
        return;
    }
    [self endWithResponse:NSModalResponseOK];
}

- (IBAction)cancel:(id)sender {
    [self endWithResponse:NSModalResponseCancel];
}

@end
