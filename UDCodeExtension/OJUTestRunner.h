//
//  OJUTestRunner.h
//  Objective-J, the UDCode extension
//
//  UDCode's test runner for a Cappuccino project's OJUnit tests (the
//  folder's, else those of the projects in its folders): its test files'
//  cases in the catalog, the toolchain's command for some of them or
//  all, and a run's lines read with the toolchain's reader. Debugged, the
//  command runs with Node waiting on a port, which objj-dap attaches to.
//  A .j file (or what makes a folder a project) changing finds the tests
//  again; a .j file of a project changing makes its tests' results outdated.
//

#import <UDCodeKit/UDCodeKit.h>

/// The kind of the suites it finds and runs.
extern NSString *const OJUTestKind;

@interface OJUTestRunner : UDTestRunner
@end
