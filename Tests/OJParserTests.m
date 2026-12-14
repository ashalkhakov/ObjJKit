//
//  OJParserTests.m
//  ObjJKitTests
//

#import <XCTest/XCTest.h>
#import <ObjJKit/ObjJKit.h>
#import "OJTestSupport.h"

@interface OJParserTests : XCTestCase
@property (nonatomic, strong) OJParser *parser;
@end

@implementation OJParserTests

- (void)setUp {
    [super setUp];
    self.parser = [[OJParser alloc] init];
}

- (void)testObjectiveJParsesWithoutErrors {
    OJSyntaxTree *tree = [self.parser treeOfText:OJFixture(@"AppController.j")];
    XCTAssertEqualObjects(tree.errorRanges, @[]);
}

- (void)testWhatThePatchesAddParses {
    NSString *text = @"@implementation Model : CPObject\n"
                     @"- makeModel { return self; }\n"
                     @"+ contextWithModel:model { return model; }\n"
                     @"- (BOOL)save:(@ref)anError { return YES; }\n"
                     @"- (id)summary { return @{ @\"count\": counts[name], keys[0]: 1 }; }\n"
                     @"@end\n";
    XCTAssertEqualObjects([self.parser treeOfText:text].errorRanges, @[]);
    OJSourceFile *file = [[OJSourceFile alloc] initWithText:text path:nil];
    XCTAssertEqualObjects([file.declarations.firstObject.members valueForKey:@"name"],
                          (@[ @"makeModel", @"contextWithModel:", @"save:", @"summary" ]));
    XCTAssertTrue(file.declarations.firstObject.members[1].classMethod);
}

- (void)testAnErrorHasItsRange {
    NSString *text = @"var a = 1;\n@implementation Broken : CPObject\n- (void)run { var b = ; }\n@end\n";
    OJSyntaxTree *tree = [self.parser treeOfText:text];
    XCTAssertGreaterThan(tree.errorRanges.count, 0u);
    NSRange first = tree.errorRanges.firstObject.rangeValue;
    NSRange method = [text rangeOfString:@"- (void)run { var b = ; }"];
    XCTAssertTrue(NSLocationInRange(first.location, method) || first.location == NSMaxRange(method));
}

- (void)testRangesAreTheTextsOwnPastCharactersOutsideASCII {
    // é is one UTF-16 unit and two UTF-8 bytes; 😀 two units and four bytes
    NSString *text = @"var s = \"é😀\";\nfunction after() {}\n";
    OJSyntaxTree *tree = [self.parser treeOfText:text];
    XCTAssertEqualObjects(tree.errorRanges, @[]);
    OJQuery *query = [[OJQuery alloc] initWithSource:@"(function_declaration name: (identifier) @name)" error:NULL];
    NSArray<OJCapture *> *captures = [tree capturesOfQuery:query];
    XCTAssertEqual(captures.count, 1u);
    XCTAssertEqual(captures[0].range.location, [text rangeOfString:@"after"].location);
    XCTAssertEqualObjects([tree textOfCapture:captures[0]], @"after");
}

- (void)testAQuerysCapturesComeInTheTextsOrderWithTheirMatch {
    OJSyntaxTree *tree = [self.parser treeOfText:@"@implementation A : B\n@end\n@implementation C : D\n@end\n"];
    NSError *error = nil;
    OJQuery *query = [[OJQuery alloc] initWithSource:@"(objj_class_implementation name: (identifier) @class superclass: (identifier) @super)"
                                               error:&error];
    XCTAssertNotNil(query, @"%@", error);
    XCTAssertEqualObjects(query.captureNames, (@[ @"class", @"super" ]));
    NSArray<OJCapture *> *captures = [tree capturesOfQuery:query];
    NSMutableArray<NSString *> *seen = [NSMutableArray array];
    for (OJCapture *capture in captures) {
        [seen addObject:[NSString stringWithFormat:@"%@=%@/%lu", capture.name, [tree textOfCapture:capture], (unsigned long)capture.matchIndex]];
    }
    XCTAssertEqualObjects(seen, (@[ @"class=A/0", @"super=B/0", @"class=C/1", @"super=D/1" ]));
}

- (void)testAQueryThatDoesNotCompileSaysWhere {
    NSError *error = nil;
    OJQuery *query = [[OJQuery alloc] initWithSource:@"(comment) @comment\n(no_such_node) @x\n" error:&error];
    XCTAssertNil(query);
    XCTAssertEqualObjects(error.domain, OJErrorDomain);
    XCTAssertEqual(error.code, OJErrorQuery);
    XCTAssertTrue([error.localizedDescription containsString:@"unknown node type"], @"%@", error.localizedDescription);
    XCTAssertTrue([error.localizedDescription containsString:@"line 2"], @"%@", error.localizedDescription);
}

- (void)testTheGrammarIsWhatAnEditorTakes {
    XCTAssertTrue(OJObjectiveJLanguageFunction() != NULL);
}

@end
