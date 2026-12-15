//
//  OJToolOutput.m
//  ObjJKit
//

#import "OJToolOutputPrivate.h"

@implementation OJIssue

- (instancetype)initWithPath:(NSString *)path line:(NSUInteger)line column:(NSUInteger)column
                    severity:(OJIssueSeverity)severity message:(NSString *)message {
    if ((self = [super init])) {
        _path = [path copy];
        _line = line;
        _column = column;
        _severity = severity;
        _message = [message copy];
    }
    return self;
}

@end

@implementation OJBuildOutput

- (OJIssue *)issueOfLine:(NSString *)line {
    return nil;
}

@end

@implementation OJTestEvent

- (instancetype)initWithKind:(OJTestEventKind)kind suite:(NSString *)suite test:(NSString *)test
                     message:(NSString *)message error:(BOOL)error {
    if ((self = [super init])) {
        _kind = kind;
        _suite = [suite copy];
        _test = [test copy];
        _message = [message copy];
        _error = error;
    }
    return self;
}

@end

@implementation OJTestOutput

- (OJTestEvent *)eventOfLine:(NSString *)line {
    return nil;
}

- (BOOL)namesPassingTests {
    return NO;
}

@end

static NSString *OJTrimmed(NSString *line) {
    return [line stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

@implementation OJJakeBuildOutput {
    NSUInteger _column;
    BOOL _hasColumn;
}

- (OJIssue *)issueOfLine:(NSString *)line {
    // the caret under the source's line: the column of the issue that follows
    if ([OJTrimmed(line) isEqualToString:@"^"]) {
        _column = [line rangeOfString:@"^"].location;
        _hasColumn = YES;
        return nil;
    }
    OJIssueSeverity severity = OJIssueSeverityError;
    NSString *rest = nil;
    if ([line hasPrefix:@"ERROR line "]) rest = [line substringFromIndex:11];
    else if ([line hasPrefix:@"WARNING line "]) {
        rest = [line substringFromIndex:13];
        severity = OJIssueSeverityWarning;
    }
    NSRange inFile = rest ? [rest rangeOfString:@" in file:"] : NSMakeRange(NSNotFound, 0);
    if (inFile.location == NSNotFound) return nil;
    // "<line> in file:<path>:<line>: <message>"; a line the compiler did
    // not know is "undefined", and the path has no line after it
    NSString *number = [rest substringToIndex:inFile.location];
    NSString *where = [rest substringFromIndex:NSMaxRange(inFile)];
    NSUInteger lineNumber = 0;
    NSRange end = NSMakeRange(NSNotFound, 0);
    if (number.length && [number rangeOfCharacterFromSet:[NSCharacterSet decimalDigitCharacterSet].invertedSet].location == NSNotFound) {
        lineNumber = (NSUInteger)number.integerValue;
        end = [where rangeOfString:[NSString stringWithFormat:@":%@: ", number]];
    }
    if (end.location == NSNotFound) end = [where rangeOfString:@": "];
    if (end.location == NSNotFound || end.location == 0) return nil;
    OJIssue *issue = [[OJIssue alloc] initWithPath:[where substringToIndex:end.location] line:lineNumber
                                            column:_hasColumn && lineNumber ? _column : NSNotFound severity:severity
                                           message:OJTrimmed([where substringFromIndex:NSMaxRange(end)])];
    _hasColumn = NO;
    return issue;
}

@end

@implementation OJUnitTestOutput

- (OJTestEvent *)eventOfLine:(NSString *)line {
    line = OJTrimmed(line);
    for (NSString *said in @[ @"addFailure test=[", @"addError test=[" ]) {
        if (![line hasPrefix:said]) continue;
        NSRange close = [line rangeOfString:@"]: "];
        if (close.location == NSNotFound) return nil;
        NSString *named = [line substringWithRange:NSMakeRange(said.length, close.location - said.length)];
        NSRange space = [named rangeOfString:@" "];
        if (space.location == NSNotFound) return nil;
        return [[OJTestEvent alloc] initWithKind:OJTestEventTestFailed suite:[named substringToIndex:space.location]
                                            test:[named substringFromIndex:NSMaxRange(space)]
                                         message:[line substringFromIndex:NSMaxRange(close)]
                                           error:[said hasPrefix:@"addError"]];
    }
    if ([line hasPrefix:@"Test suite failed with "] || [line hasPrefix:@"All tests passed"]) {
        return [[OJTestEvent alloc] initWithKind:OJTestEventRunEnded suite:nil test:nil message:line error:NO];
    }
    // "<Suite>" and a dot for each of its tests as it runs
    NSString *name = [line stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"."]];
    NSMutableCharacterSet *identifier = [NSMutableCharacterSet alphanumericCharacterSet];
    [identifier addCharactersInString:@"_$"];
    if (!name.length || ![line hasPrefix:name] || [name rangeOfCharacterFromSet:identifier.invertedSet].location != NSNotFound
        || [[NSCharacterSet decimalDigitCharacterSet] characterIsMember:[name characterAtIndex:0]]) {
        return nil;
    }
    return [[OJTestEvent alloc] initWithKind:OJTestEventSuiteStarted suite:name test:nil message:nil error:NO];
}

@end
