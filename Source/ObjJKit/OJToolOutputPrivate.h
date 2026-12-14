//
//  OJToolOutputPrivate.h
//  ObjJKit
//
//  How the readers make what they answer.
//

#import "OJToolOutput.h"

@interface OJIssue ()
- (instancetype)initWithPath:(NSString *)path line:(NSUInteger)line column:(NSUInteger)column
                    severity:(OJIssueSeverity)severity message:(NSString *)message;
@end

@interface OJTestEvent ()
- (instancetype)initWithKind:(OJTestEventKind)kind suite:(NSString *)suite test:(NSString *)test
                     message:(NSString *)message error:(BOOL)error;
@end

/// jake's (the Objective-J compiler's): the source's line, a caret under the
/// column, then "ERROR line 18 in file:<path>:18: <message>".
@interface OJJakeBuildOutput : OJBuildOutput
@end

/// ojtest's: "<Suite>." with a dot a test, "addFailure test=[<Suite>
/// <test>]: <message>", "addError …", and a last line of totals.
@interface OJUnitTestOutput : OJTestOutput
@end
