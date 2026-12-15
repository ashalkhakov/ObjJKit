@import "../AppController.j"

@implementation HelloTest : OJTestCase

- (void)setUp
{
}

- (void)testPasses
{
    [self assert:2 equals:1 + 1];
}

- (void)testFails
{
    [self assert:3 equals:1 + 1 message:"sum"];
}

- (void)testWith:(id)anArgument
{
}

+ (void)testOfTheClass
{
}

@end

@implementation HelloTestHelper : CPObject
@end
