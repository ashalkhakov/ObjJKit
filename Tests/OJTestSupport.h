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

/// A copy of the fixture project @a name in a folder of its own, to change;
/// the caller removes it.
static inline NSString *OJCopyOfFixtureProject(NSString *name) {
    NSString *folder = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
    [[NSFileManager defaultManager] createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:NULL];
    NSString *copy = [folder stringByAppendingPathComponent:name];
    NSError *error = nil;
    if (![[NSFileManager defaultManager] copyItemAtPath:OJResourcePath([@"Fixtures" stringByAppendingPathComponent:name])
                                                 toPath:copy error:&error]) {
        [NSException raise:NSInternalInconsistencyException format:@"no copy of %@: %@", name, error];
    }
    return [NSURL fileURLWithPath:copy].URLByResolvingSymlinksInPath.path;
}

static inline void OJWrite(NSString *text, NSString *path) {
    [[NSFileManager defaultManager] createDirectoryAtPath:path.stringByDeletingLastPathComponent
                              withIntermediateDirectories:YES attributes:nil error:NULL];
    [text writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:NULL];
}

/// A file at @a path that runs: a tool, for a toolchain to find.
static inline void OJWriteTool(NSString *path) {
    OJWrite(@"#!/bin/sh\nexit 0\n", path);
    [[NSFileManager defaultManager] setAttributes:@{ NSFilePosixPermissions: @0755 } ofItemAtPath:path error:NULL];
}
