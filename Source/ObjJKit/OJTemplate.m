//
//  OJTemplate.m
//  ObjJKit
//

#import "OJTemplate.h"

@implementation OJTemplate {
    NSString *_body;
    BOOL _appKit;
}

- (instancetype)initWithKind:(OJTemplateKind)kind name:(NSString *)name summary:(NSString *)summary {
    if (!(self = [super init])) return nil;
    _kind = kind;
    _name = [name copy];
    _summary = [summary copy];
    return self;
}

+ (instancetype)projectTemplateNamed:(NSString *)name {
    NSDictionary<NSString *, NSString *> *known = @{
        @"Application": @"An application whose window and views are made in code.",
        @"NibApplication": @"An application whose main window is laid out in a xib (MainMenu.xib, compiled by nib2cib).",
        @"Framework": @"A framework: classes other applications import.",
        @"ThemeDescriptor": @"A theme: how AppKit's controls look, described in code.",
    };
    return [[self alloc] initWithKind:OJTemplateKindProject name:name
                              summary:known[name] ?: [NSString stringWithFormat:@"The toolchain's %@ template.", name]];
}

+ (instancetype)classTemplateNamed:(NSString *)name summary:(NSString *)summary superclass:(NSString *)superclass
                            appKit:(BOOL)appKit body:(NSString *)body {
    OJTemplate *template = [[self alloc] initWithKind:OJTemplateKindClass name:name summary:summary];
    template->_superclassName = [superclass copy];
    template->_appKit = appKit;
    template->_body = [body copy];
    return template;
}

+ (NSArray<OJTemplate *> *)classTemplates {
    NSString *initBody = @"- (id)init\n{\n    self = [super init];\n\n    if (self)\n    {\n    }\n\n    return self;\n}\n";
    NSString *viewBody = @"- (id)initWithFrame:(CGRect)aFrame\n{\n    self = [super initWithFrame:aFrame];\n\n    if (self)\n    {\n    }\n\n"
                         @"    return self;\n}\n\n- (void)drawRect:(CGRect)aRect\n{\n}\n";
    OJTemplate *test = [self classTemplateNamed:@"Test Case" summary:@"A test case, run by ojtest: each method named test… is a test."
                                     superclass:@"OJTestCase" appKit:NO
                                           body:@"- (void)setUp\n{\n}\n\n- (void)testExample\n{\n    [self assertTrue:YES];\n}\n"];
    test->_testCase = YES;
    return @[
        [self classTemplateNamed:@"Class" summary:@"A class of Foundation's CPObject." superclass:@"CPObject" appKit:NO body:initBody],
        [self classTemplateNamed:@"View" summary:@"A view that draws itself." superclass:@"CPView" appKit:YES body:viewBody],
        [self classTemplateNamed:@"View Controller" summary:@"A controller of a view and what it shows." superclass:@"CPViewController"
                          appKit:YES body:@"- (void)viewDidLoad\n{\n    [super viewDidLoad];\n}\n"],
        [self classTemplateNamed:@"Window Controller" summary:@"A controller of a window." superclass:@"CPWindowController"
                          appKit:YES body:@"- (void)windowDidLoad\n{\n    [super windowDidLoad];\n}\n"],
        test,
    ];
}

- (NSString *)problemWithProjectName:(NSString *)name {
    if (!name.length) return @"A project has a name.";
    if ([name hasPrefix:@"."] || [name rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"/\\:*?\"<>|"]].location != NSNotFound) {
        return @"No / \\ : * ? \" < > | in a project's name, and no dot first.";
    }
    return nil;
}

static NSString *const OJNameRule = @"A class's name is letters, digits and _, and starts with a letter.";

/// Whether @a name can name a class: letters, digits, _ and $, no digit first.
static BOOL OJNamesAClass(NSString *name) {
    NSMutableCharacterSet *letters = [NSMutableCharacterSet characterSetWithCharactersInString:@"_$"];
    [letters formUnionWithCharacterSet:[NSCharacterSet characterSetWithRange:NSMakeRange('a', 26)]];
    [letters formUnionWithCharacterSet:[NSCharacterSet characterSetWithRange:NSMakeRange('A', 26)]];
    NSMutableCharacterSet *rest = [letters mutableCopy];
    [rest formUnionWithCharacterSet:[NSCharacterSet characterSetWithRange:NSMakeRange('0', 10)]];
    return name.length && [letters characterIsMember:[name characterAtIndex:0]]
        && [name rangeOfCharacterFromSet:rest.invertedSet].location == NSNotFound;
}

- (NSString *)problemWithClassName:(NSString *)name {
    if (!name.length) return @"A class has a name.";
    if (!OJNamesAClass(name)) return OJNameRule;
    if (_testCase && (![name hasSuffix:@"Test"] || name.length == 4)) {
        return @"A test case's name ends in Test: ojtest runs the files named so.";
    }
    return nil;
}

- (NSString *)problemWithSuperclassName:(NSString *)name {
    if (!name.length || OJNamesAClass(name)) return nil;
    return OJNameRule;
}

- (NSString *)textForClassNamed:(NSString *)name superclassName:(NSString *)superclassName import:(NSString *)import {
    NSMutableString *text = [NSMutableString stringWithString:@"@import <Foundation/Foundation.j>\n"];
    if (_appKit) [text appendString:@"@import <AppKit/AppKit.j>\n"];
    if (import.length) [text appendFormat:@"\n@import \"%@\"\n", import];
    [text appendFormat:@"\n@implementation %@ : %@\n", name, superclassName.length ? superclassName : _superclassName];
    if (!_testCase) [text appendString:@"{\n}\n"];
    [text appendFormat:@"\n%@\n@end\n", _body ?: @""];
    return text;
}

@end
