//
//  OJTestSupport.h
//  ObjJKitTests
//
//  The tests' fixtures (Tests/Fixtures) and the mode's queries, from the
//  test bundle's resources.
//

#import <XCTest/XCTest.h>

/// The path of the bundle's resource @a name ("Fixtures/AppController.j",
/// "highlights-objj.scm"): looked for part by part, as GNUstep's
/// -pathForResource: does not take a name with a slash.
static inline NSString *OJResourcePath(NSString *name) {
    NSString *path = [NSBundle bundleForClass:NSClassFromString(@"OJParserTests")].resourcePath;
    return [path stringByAppendingPathComponent:name];
}

static inline NSString *OJResource(NSString *name) {
    NSString *text = [NSString stringWithContentsOfFile:OJResourcePath(name) encoding:NSUTF8StringEncoding error:NULL];
    if (!text) [NSException raise:NSInternalInconsistencyException format:@"no resource %@", name];
    return text;
}

static inline NSString *OJFixture(NSString *name) {
    return OJResource([@"Fixtures" stringByAppendingPathComponent:name]);
}
