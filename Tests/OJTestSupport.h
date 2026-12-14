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

/// A framework's static file, as Cappuccino's compiler writes one: each of
/// @a files (name, compiled JavaScript, in pairs) a path record and a text
/// record, the text a static file of its own with what it imports.
static inline NSString *OJStaticFile(NSArray<NSString *> *files) {
    NSMutableString *text = [NSMutableString stringWithString:@"@STATIC;1.0;"];
    for (NSUInteger i = 0; i + 1 < files.count; i += 2) {
        NSString *code = files[i + 1];
        NSString *inner = [NSString stringWithFormat:@"@STATIC;1.0;I;21;Foundation/CPObject.jS;4;e30=t;%lu;%@",
                           (unsigned long)code.length, code];
        [text appendFormat:@"p;%lu;%@t;%lu;%@", (unsigned long)files[i].length, files[i], (unsigned long)inner.length, inner];
    }
    return text;
}

/// A small AppKit: CPResponder, CPView on it with an instance variable, a
/// class method and two instance methods, a category of CPObject, a
/// protocol and a typedef.
static inline NSString *OJSmallAppKit(void) {
    NSString *responder = @"{var the_class = objj_allocateClassPair(CPObject, \"CPResponder\"),\nmeta_class = the_class.isa;"
        @"objj_registerClassPair(the_class);\nclass_addMethods(the_class, [new objj_method(sel_getUid(\"nextResponder\"), "
        @"function $CPResponder__nextResponder(self, _cmd)\n{\n    return self._next;\n}\n\n,[\"CPResponder\"])]);\n}\n";
    NSString *view = @"objj_executeFile(\"CPResponder.j\", YES);var CPViewFlags = [\"a\", \"b\"];\n"
        @"{var the_typedef = objj_allocateTypeDef(\"CPViewAutoresizing\");\nobjj_registerTypeDef(the_typedef);}"
        @"{var the_protocol = objj_allocateProtocol(\"CPViewDelegate\");\nobjj_registerProtocol(the_protocol);\n"
        @"protocol_addMethodDescriptions(the_protocol, [new objj_method(sel_getUid(\"viewDidLayout:\"), Nil\n,[\"void\",\"CPView\"])], true, true);\n}\n"
        @"{var the_class = objj_allocateClassPair(CPResponder, \"CPView\"),\nmeta_class = the_class.isa;"
        @"class_addIvars(the_class, [new objj_ivar(\"_frame\", \"CGRect\"), new objj_ivar(\"_tag\", \"int\")]);objj_registerClassPair(the_class);\n"
        @"class_addMethods(the_class, [new objj_method(sel_getUid(\"frame\"), function $CPView__frame(self, _cmd)\n{\n"
        @"    return [self._frame, objj_getClass(\"CPView\")][0];\n}\n\n,[\"CGRect\"]), "
        @"new objj_method(sel_getUid(\"setFrame:display:\"), function $CPView__setFrame_display_(self, _cmd, aFrame, shouldDisplay)\n{\n"
        @"    self._frame = aFrame;\n}\n\n,[\"void\",\"CGRect\",\"BOOL\"])]);\n"
        @"class_addMethods(meta_class, [new objj_method(sel_getUid(\"keyPathsForValuesAffectingFrame\"), "
        @"function $CPView__keyPathsForValuesAffectingFrame(self, _cmd)\n{\n    return nil;\n}\n\n,[\"CPSet\"])]);\n}\n"
        @"{\nvar the_class = objj_getClass(\"CPObject\")\nif(!the_class) throw new SyntaxError(\"*** Could not find definition for class \\\"CPObject\\\"\");\n"
        @"var meta_class = the_class.isa;class_addMethods(the_class, [new objj_method(sel_getUid(\"viewValue\"), "
        @"function $CPObject__viewValue(self, _cmd)\n{\n    return nil;\n}\n\n,[\"id\"])]);\n}\n";
    return OJStaticFile(@[ @"CPResponder.j", responder, @"CPView.j", view ]);
}
