//
//  OJToolOutput.h
//  ObjJKit
//
//  What a toolchain's tools print, read a line at a time: a build's issues
//  (OJBuildOutput) and a test run's events (OJTestOutput). Each toolchain
//  makes the readers of its own tools' formats.
//

#import <Foundation/Foundation.h>
#import <ObjJKit/OJDefines.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, OJIssueSeverity) {
    OJIssueSeverityError,
    OJIssueSeverityWarning,
};

/// What a build says is wrong, and where.
@interface OJIssue : NSObject
@property (nonatomic, readonly, copy) NSString *path;
/// The line, from 1; 0: the build named none.
@property (nonatomic, readonly) NSUInteger line;
/// The column, from 0; NSNotFound: the build named none.
@property (nonatomic, readonly) NSUInteger column;
@property (nonatomic, readonly) OJIssueSeverity severity;
@property (nonatomic, readonly, copy) NSString *message;
@end

@interface OJBuildOutput : NSObject
/// The issue @a line reports; nil: none (a line of something else, or one
/// that an issue's line will complete).
- (nullable OJIssue *)issueOfLine:(NSString *)line;
@end

typedef NS_ENUM(NSInteger, OJTestEventKind) {
    OJTestEventSuiteStarted,    /* suite */
    OJTestEventTestFailed,      /* suite, test, message; error: it threw */
    OJTestEventRunEnded,        /* nothing ran after it */
};

@interface OJTestEvent : NSObject
@property (nonatomic, readonly) OJTestEventKind kind;
@property (nonatomic, readonly, copy, nullable) NSString *suite;
@property (nonatomic, readonly, copy, nullable) NSString *test;
@property (nonatomic, readonly, copy, nullable) NSString *message;
@property (nonatomic, readonly) BOOL error;
@end

@interface OJTestOutput : NSObject
/// What @a line says happened; nil: nothing.
- (nullable OJTestEvent *)eventOfLine:(NSString *)line;
/// Whether the tool names the tests that pass. One that does not is silent
/// about them: a test of a suite that started and was not said to fail
/// passed, once the run ended.
@property (nonatomic, readonly) BOOL namesPassingTests;
@end

NS_ASSUME_NONNULL_END
