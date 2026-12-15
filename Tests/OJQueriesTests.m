//
//  OJQueriesTests.m
//  ObjJKitTests
//
//  The Objective-J mode's queries (UDCodeExtension/Resources), against the
//  grammar: that they compile, and what they capture.
//

#import <XCTest/XCTest.h>
#import <ObjJKit/ObjJKit.h>
#import "OJTestSupport.h"

@interface OJQueriesTests : XCTestCase
@property (nonatomic, strong) OJSyntaxTree *tree;
@end

@implementation OJQueriesTests

- (void)setUp {
    [super setUp];
    self.tree = [[[OJParser alloc] init] treeOfText:OJFixture(@"AppController.j")];
}

- (OJQuery *)queryNamed:(NSString *)name {
    NSError *error = nil;
    OJQuery *query = [[OJQuery alloc] initWithSource:OJResource(name) error:&error];
    XCTAssertNotNil(query, @"%@: %@", name, error.localizedDescription);
    return query;
}

/// The texts captured as @a name, in order.
- (NSArray<NSString *> *)texts:(NSString *)name ofQuery:(OJQuery *)query {
    NSMutableArray<NSString *> *texts = [NSMutableArray array];
    for (OJCapture *capture in [self.tree capturesOfQuery:query]) {
        if ([capture.name isEqualToString:name]) [texts addObject:[self.tree textOfCapture:capture]];
    }
    return texts;
}

- (void)testHighlightsNameWhatTheThemeStyles {
    OJQuery *query = [self queryNamed:@"highlights-objj.scm"];
    // UDCode's TreeSitterTheme's names
    NSSet<NSString *> *styled = [NSSet setWithArray:@[
        @"attribute", @"comment", @"constant", @"constant.builtin", @"escape", @"function", @"function.call",
        @"function.method", @"keyword", @"keyword.control", @"namespace", @"number", @"operator", @"property",
        @"punctuation", @"punctuation.bracket", @"regexp", @"string", @"type", @"type.builtin", @"variable",
        @"variable.builtin", @"variable.parameter" ]];
    for (NSString *name in query.captureNames) XCTAssertTrue([styled containsObject:name], @"@%@ has no style", name);
}

- (void)testHighlights {
    OJQuery *query = [self queryNamed:@"highlights-objj.scm"];
    NSArray<NSString *> *types = [self texts:@"type" ofQuery:query];
    for (NSString *type in @[ @"AppController", @"CPObject", @"Greeting", @"CPWindow", @"CPNotification", @"CPView" ]) {
        XCTAssertTrue([types containsObject:type], @"%@ in %@", type, types);
    }
    XCTAssertEqualObjects([self texts:@"namespace" ofQuery:query], @[ @"Shout" ]);
    XCTAssertEqualObjects([self texts:@"property" ofQuery:query], (@[ @"theWindow", @"_name" ]));
    NSArray<NSString *> *methods = [self texts:@"function.method" ofQuery:query];
    XCTAssertEqualObjects(methods, (@[ @"greet", @"wave", @"shared", @"applicationDidFinishLaunching", @"greet", @"with", @"shout" ]));
    NSArray<NSString *> *sent = [self texts:@"function.call" ofQuery:query];
    for (NSString *part in @[ @"alloc", @"init", @"stringWithFormat", @"setTitle", @"orderFront", @"performSelector", @"withObject" ]) {
        XCTAssertTrue([sent containsObject:part], @"%@ in %@", part, sent);
    }
    XCTAssertTrue([[self texts:@"function" ofQuery:query] containsObject:@"helper"]);
    NSArray<NSString *> *keywords = [self texts:@"keyword" ofQuery:query];
    for (NSString *keyword in @[ @"@import", @"@implementation", @"@protocol", @"@end", @"@optional", @"@outlet", @"@accessors",
                                 @"@selector", @"@global", @"@class", @"var", @"function" ]) {
        XCTAssertTrue([keywords containsObject:keyword], @"%@ in %@", keyword, keywords);
    }
    XCTAssertEqualObjects([self texts:@"variable.parameter" ofQuery:query], (@[ @"aName", @"aNotification", @"aName", @"count", @"a", @"b" ]));
    XCTAssertTrue([[self texts:@"string" ofQuery:query] containsObject:@"<Foundation/CPObject.j>"]);
    XCTAssertTrue([[self texts:@"comment" ofQuery:query] containsObject:@"// The application's delegate."]);
}

- (void)testOutline {
    OJQuery *query = [self queryNamed:@"outline-objj.scm"];
    // each symbol's name parts, by its match
    NSMutableDictionary<NSNumber *, NSMutableArray<NSString *> *> *names = [NSMutableDictionary dictionary];
    NSMutableDictionary<NSNumber *, NSString *> *kinds = [NSMutableDictionary dictionary];
    NSMutableArray<NSNumber *> *order = [NSMutableArray array];
    for (OJCapture *capture in [self.tree capturesOfQuery:query]) {
        NSNumber *match = @(capture.matchIndex);
        if ([capture.name hasPrefix:@"symbol."]) {
            kinds[match] = [capture.name substringFromIndex:7];
            [order addObject:match];
        } else {
            if (!names[match]) names[match] = [NSMutableArray array];
            [names[match] addObject:[capture.name isEqualToString:@"selector"]
                                        ? [[self.tree textOfCapture:capture] stringByAppendingString:@":"]
                                        : [self.tree textOfCapture:capture]];
        }
    }
    NSMutableArray<NSString *> *symbols = [NSMutableArray array];
    for (NSNumber *match in order) {
        NSString *joined = [names[match] componentsJoinedByString:[kinds[match] isEqualToString:@"method"] ? @"" : @" "];
        [symbols addObject:[NSString stringWithFormat:@"%@ %@", kinds[match], joined]];
    }
    XCTAssertEqualObjects(symbols, (@[
        @"variable CPApp",
        @"variable kLimit",
        @"interface Greeting",
        @"method greet:",
        @"method wave",
        @"class AppController",
        @"field theWindow",
        @"field _name",
        @"method shared",
        @"method applicationDidFinishLaunching:",
        @"method greet:with:",
        @"class CPString Shout",
        @"method shout",
        @"function helper",
    ]));
}

@end
