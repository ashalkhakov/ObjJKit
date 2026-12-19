//
//  OJUNewProjectDialog.m
//  Objective-J, the UDCode extension
//

#import "OJUNewProjectDialog.h"
#import <ObjJKit/ObjJKit.h>

@implementation OJUNewProjectDialog {
    OJToolchain *_toolchain;
    NSArray<OJTemplate *> *_templates;
    NSString *_location;
    BOOL _modal;
}

- (instancetype)initWithToolchain:(OJToolchain *)toolchain location:(NSString *)location {
    return [self initWithToolchain:toolchain templates:[toolchain projectTemplates] location:location];
}

- (instancetype)initWithToolchain:(OJToolchain *)toolchain templates:(NSArray<OJTemplate *> *)templates location:(NSString *)location {
    // its XIB from the bundle it is in, not the app's
    NSBundle *bundle = [NSBundle bundleForClass:[OJUNewProjectDialog class]];
    self = [super initWithWindowNibPath:[bundle pathForResource:@"OJUNewProject" ofType:@"nib"] ?: [bundle pathForResource:@"OJUNewProject" ofType:@"xib"]
                                  owner:self];
    if (!self) return nil;
    _toolchain = toolchain;
    _templates = [templates copy];
    _location = [location copy];
    return self;
}

- (void)windowDidLoad {
    [super windowDidLoad];
    [self.templatePopUp removeAllItems];
    [self.templatePopUp addItemsWithTitles:[_templates valueForKey:@"name"]];
    self.templatePopUp.enabled = _templates.count > 1;
    self.locationField.stringValue = _location;
    [self templateChanged:nil];
}

- (OJTemplate *)template {
    NSInteger chosen = self.templatePopUp.indexOfSelectedItem;
    return chosen >= 0 && chosen < (NSInteger)_templates.count ? _templates[(NSUInteger)chosen] : nil;
}

- (NSString *)name {
    return [self.nameField.stringValue stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

- (NSString *)location {
    return [self.locationField.stringValue stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].stringByExpandingTildeInPath;
}

/// What is typed, as the template takes it: each field's problem under it,
/// and Create only for what can be made.
- (void)showWhatIsTyped {
    OJTemplate *template = self.template;
    NSString *name = self.name;
    NSString *problem = template && name.length ? [template problemWithProjectName:name] : nil;
    self.templateProblemField.stringValue = template ? @"" : [NSString stringWithFormat:@"%@ has no templates.", [[_toolchain class] displayName]];
    self.nameProblemField.stringValue = problem ?: @"";
    self.problemField.stringValue = @"";
    self.createButton.enabled = template && name.length && self.location.length && !problem;
}

- (IBAction)templateChanged:(id)sender {
    self.summaryField.stringValue = self.template.summary ?: @"";
    [self showWhatIsTyped];
}

- (void)controlTextDidChange:(NSNotification *)notification {
    [self showWhatIsTyped];
}

- (IBAction)chooseLocation:(id)sender {
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.canChooseFiles = NO;
    panel.canChooseDirectories = YES;
    panel.canCreateDirectories = YES;
    panel.allowsMultipleSelection = NO;
    panel.prompt = @"Choose";
    NSString *location = self.location;
    if (location.length) panel.directoryURL = [NSURL fileURLWithPath:location isDirectory:YES];
    if ([panel runModal] != NSModalResponseOK || !panel.URLs.count) return;
    self.locationField.stringValue = [(NSURL *)panel.URLs.firstObject path];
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
    NSError *error = nil;
    _madeProject = [_toolchain makeProjectAtPath:[self.location stringByAppendingPathComponent:self.name] template:self.template error:&error];
    if (!_madeProject) {
        NSString *said = error.localizedRecoverySuggestion;
        NSTextField *field = error.code == OJErrorFileExists ? self.nameProblemField : self.problemField;
        field.stringValue = said.length ? [NSString stringWithFormat:@"%@\n%@", error.localizedDescription, said]
                                                    : error.localizedDescription ?: @"";
        return;
    }
    [self endWithResponse:NSModalResponseOK];
}

- (IBAction)cancel:(id)sender {
    [self endWithResponse:NSModalResponseCancel];
}

@end
