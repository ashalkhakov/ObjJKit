@import <Foundation/CPObject.j>
@import "Other.j"

@global CPApp
@class CPView

var kLimit = 10;

@protocol Greeting <CPObject>
- (CPString)greet:(CPString)aName;
@optional
- (void)wave;
@end

// The application's delegate.
@implementation AppController : CPObject <Greeting>
{
    @outlet CPWindow theWindow;
    CPString _name @accessors(property=name);
}

+ (id)shared
{
    return [[self alloc] init];
}

- (void)applicationDidFinishLaunching:(CPNotification)aNotification
{
    var x = [CPString stringWithFormat:@"%@ %d", _name, kLimit];
    [theWindow setTitle:x];
    [[CPApp mainWindow] orderFront:self];
    var sel = @selector(greet:), d = @{ @"a": 1 }, a = @[1, 2];
    if ([self respondsToSelector:sel])
        [self performSelector:sel withObject:@"x"];
}

- (CPString)greet:(CPString)aName with:(int)count, ...
{
    return "Hello " + aName;
}

@end

@implementation CPString (Shout)
- (CPString)shout { return [self uppercaseString] + "!"; }
@end

function helper(a, b) { return a + b; }
