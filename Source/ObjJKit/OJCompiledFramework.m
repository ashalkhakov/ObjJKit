//
//  OJCompiledFramework.m
//  ObjJKit
//
//  A static file is "@STATIC;1.0;" and records, each a letter, a length and
//  that many characters: p, a file's path; t, its text, itself a static
//  file whose t is the compiled JavaScript. There the compiler's own calls
//  say what the file declares:
//
//    objj_allocateClassPair(CPResponder, "CPView")       a class
//    objj_getClass("CPObject")                           a category of it
//    objj_allocateProtocol("CPCoding")                   a protocol
//    objj_allocateTypeDef("CGPoint")                     a typedef
//    new objj_ivar("_frame", "CGRect")                   an instance variable
//    class_addMethods(the_class | meta_class, [          instance or class methods
//    new objj_method(sel_getUid("setFrame:"), function $CPView__setFrame_(self, _cmd, aFrame)
//    { … }
//    ,["void","CGRect"])                                 a method, its types last
//

#import "OJCompiledFramework.h"
#import "OJDeclarationPrivate.h"

static NSString *const OJStaticHeader = @"@STATIC;1.0;";

/// One record at @a at of @a text, its letter and its content's range; NO at the end.
static BOOL OJNextRecord(NSString *text, NSUInteger *at, unichar *letter, NSRange *content) {
    NSUInteger length = text.length, i = *at;
    if (i + 2 >= length || [text characterAtIndex:i + 1] != ';') return NO;
    *letter = [text characterAtIndex:i];
    NSUInteger digits = i + 2, count = 0;
    while (digits < length && [text characterAtIndex:digits] >= '0' && [text characterAtIndex:digits] <= '9') {
        count = count * 10 + ([text characterAtIndex:digits] - '0');
        digits++;
    }
    if (digits == i + 2 || digits >= length || [text characterAtIndex:digits] != ';' || digits + 1 + count > length) return NO;
    *content = NSMakeRange(digits + 1, count);
    *at = NSMaxRange(*content);
    return YES;
}

/// The string literal that starts at @a at of @a text ("…"), unescaped where
/// a name could need it; nil: none starts there.
static NSString *OJQuoted(NSString *text, NSUInteger at, NSUInteger *end) {
    NSUInteger length = text.length;
    if (at >= length || [text characterAtIndex:at] != '"') return nil;
    NSRange close = [text rangeOfString:@"\"" options:0 range:NSMakeRange(at + 1, MIN(length - at - 1, (NSUInteger)512))];
    if (close.location == NSNotFound) return nil;
    if (end) *end = NSMaxRange(close);
    return [text substringWithRange:NSMakeRange(at + 1, close.location - at - 1)];
}

@implementation OJCompiledFramework {
    NSString *_text;
    NSArray<NSString *> *_fileNames;
    NSArray<OJDeclaration *> *_declarations;
}

+ (instancetype)frameworkAtPath:(NSString *)folder {
    NSFileManager *manager = [NSFileManager defaultManager];
    NSString *name = folder.lastPathComponent;
    NSString *file = [name stringByAppendingPathExtension:@"sj"];
    NSMutableArray<NSString *> *environments = [NSMutableArray arrayWithObject:@"Browser.environment"];
    for (NSString *entry in [[manager contentsOfDirectoryAtPath:folder error:NULL] sortedArrayUsingSelector:@selector(compare:)]) {
        if ([entry.pathExtension isEqualToString:@"environment"] && ![environments containsObject:entry]) [environments addObject:entry];
    }
    for (NSString *environment in environments) {
        NSString *path = [[folder stringByAppendingPathComponent:environment] stringByAppendingPathComponent:file];
        NSString *text = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:NULL];
        if ([text hasPrefix:OJStaticHeader]) return [[self alloc] initWithName:name staticText:text];
    }
    return nil;
}

- (instancetype)initWithName:(NSString *)name staticText:(NSString *)text {
    if ((self = [super init])) {
        _name = [name copy];
        _text = [text copy];
    }
    return self;
}

- (OJDeclaration *)declarationOfKind:(OJDeclarationKind)kind name:(NSString *)name file:(NSString *)file {
    OJDeclaration *declaration = [[OJDeclaration alloc] initWithKind:kind name:name range:NSMakeRange(0, 0)
                                                           nameRange:NSMakeRange(0, 0)];
    declaration.frameworkName = _name;
    declaration.frameworkFile = file;
    return declaration;
}

/// What the compiled JavaScript in @a range, of @a file, declares.
- (void)addDeclarationsIn:(NSRange)range ofFile:(NSString *)file to:(NSMutableArray<OJDeclaration *> *)declarations {
    // every place one of the compiler's calls is at, in the text's order
    NSArray<NSString *> *calls = @[ @"objj_allocateClassPair(", @"objj_getClass(\"", @"objj_allocateProtocol(\"",
                                    @"objj_allocateTypeDef(\"", @"new objj_ivar(\"", @"class_addMethods(",
                                    @"new objj_method(sel_getUid(\"" ];
    NSMutableArray<NSArray<NSNumber *> *> *places = [NSMutableArray array];
    for (NSUInteger call = 0; call < calls.count; call++) {
        NSUInteger at = range.location;
        while (at < NSMaxRange(range)) {
            NSRange found = [_text rangeOfString:calls[call] options:NSLiteralSearch range:NSMakeRange(at, NSMaxRange(range) - at)];
            if (found.location == NSNotFound) break;
            at = NSMaxRange(found);
            // objj_getClass("X") opens a category only as "the_class = objj_getClass(": elsewhere it is a method's own code
            if (call == 1 && (found.location < 12 || [_text compare:@"the_class = " options:NSLiteralSearch
                                                               range:NSMakeRange(found.location - 12, 12)] != NSOrderedSame)) {
                continue;
            }
            [places addObject:@[ @(found.location), @(call), @(NSMaxRange(found)) ]];
        }
    }
    [places sortUsingComparator:^NSComparisonResult(NSArray<NSNumber *> *a, NSArray<NSNumber *> *b) {
        return [a[0] compare:b[0]];
    }];

    OJDeclaration *owner = nil;
    NSMutableArray<OJDeclaration *> *members = nil;
    BOOL classMethods = NO;
    for (NSUInteger i = 0; i < places.count; i++) {
        NSUInteger call = places[i][1].unsignedIntegerValue, after = places[i][2].unsignedIntegerValue;
        NSUInteger next = i + 1 < places.count ? places[i + 1][0].unsignedIntegerValue : NSMaxRange(range);
        OJDeclaration *opened = nil;
        if (call == 0) {
            // (Super, "Name")
            NSRange comma = [_text rangeOfString:@", \"" options:NSLiteralSearch range:NSMakeRange(after, MIN(next - after, (NSUInteger)256))];
            NSString *name = comma.location == NSNotFound ? nil : OJQuoted(_text, NSMaxRange(comma) - 1, NULL);
            if (!name.length) continue;
            opened = [self declarationOfKind:OJDeclarationKindClass name:name file:file];
            NSString *superclass = [_text substringWithRange:NSMakeRange(after, comma.location - after)];
            if (![superclass isEqualToString:@"Nil"]) opened.superclassName = superclass;
        } else if (call >= 1 && call <= 3) {
            NSString *name = OJQuoted(_text, after - 1, NULL);
            if (!name.length) continue;
            if (call == 3) {
                [declarations addObject:[self declarationOfKind:OJDeclarationKindTypedef name:name file:file]];
                continue;
            }
            opened = [self declarationOfKind:call == 1 ? OJDeclarationKindCategory : OJDeclarationKindProtocol name:name file:file];
        } else if (call == 4) {
            NSUInteger end = 0;
            NSString *name = OJQuoted(_text, after - 1, &end);
            if (!name.length || !owner) continue;
            OJDeclaration *variable = [self declarationOfKind:OJDeclarationKindInstanceVariable name:name file:file];
            if (end + 2 < _text.length && [[_text substringWithRange:NSMakeRange(end, 2)] isEqualToString:@", "]) {
                variable.typeName = OJQuoted(_text, end + 2, NULL);
            }
            variable.owner = owner;
            [members addObject:variable];
        } else if (call == 5) {
            classMethods = [_text compare:@"meta_class" options:NSLiteralSearch range:NSMakeRange(after, MIN(next - after, (NSUInteger)10))] == NSOrderedSame;
        } else {
            NSUInteger end = 0;
            NSString *selector = OJQuoted(_text, after - 1, &end);
            if (!selector.length || !owner) continue;
            OJDeclaration *method = [self declarationOfKind:OJDeclarationKindMethod name:selector file:file];
            method.classMethod = classMethods && owner.kind != OJDeclarationKindProtocol;
            NSRange body = NSMakeRange(end, next - end);
            // function $Class__selector_(self, _cmd, aFrame): the parameters after the two every method has
            NSRange open = [_text rangeOfString:@"(self, _cmd" options:NSLiteralSearch range:NSMakeRange(body.location, MIN(body.length, (NSUInteger)512))];
            if (open.location != NSNotFound) {
                NSRange close = [_text rangeOfString:@")" options:NSLiteralSearch range:NSMakeRange(NSMaxRange(open), NSMaxRange(body) - NSMaxRange(open))];
                if (close.location != NSNotFound) {
                    NSMutableArray<NSString *> *names = [NSMutableArray array];
                    NSString *list = [_text substringWithRange:NSMakeRange(NSMaxRange(open), close.location - NSMaxRange(open))];
                    for (NSString *part in [list componentsSeparatedByString:@","]) {
                        NSString *parameter = [part stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
                        if (parameter.length) [names addObject:parameter];
                    }
                    method.parameterNames = names;
                }
            }
            // ,["void","CGRect"]) closes it: the last before the next call
            NSRange types = [_text rangeOfString:@",[\"" options:NSLiteralSearch | NSBackwardsSearch range:body];
            NSRange closing = types.location == NSNotFound ? types
                : [_text rangeOfString:@"\"])" options:NSLiteralSearch range:NSMakeRange(NSMaxRange(types), NSMaxRange(body) - NSMaxRange(types))];
            if (closing.location != NSNotFound) {
                NSString *list = [_text substringWithRange:NSMakeRange(NSMaxRange(types), closing.location - NSMaxRange(types))];
                NSArray<NSString *> *all = [list componentsSeparatedByString:@"\",\""];
                method.typeName = all.firstObject;
                if (all.count > 1) method.parameterTypes = [all subarrayWithRange:NSMakeRange(1, all.count - 1)];
            }
            method.owner = owner;
            [members addObject:method];
        }
        if (opened) {
            owner.members = members;
            owner = opened;
            members = [NSMutableArray array];
            classMethods = NO;
            [declarations addObject:opened];
        }
    }
    owner.members = members;
}

- (void)read {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    NSMutableArray<OJDeclaration *> *declarations = [NSMutableArray array];
    NSUInteger at = OJStaticHeader.length;
    unichar letter = 0;
    NSRange content = NSMakeRange(0, 0);
    NSString *file = nil;
    while ([_text hasPrefix:OJStaticHeader] && OJNextRecord(_text, &at, &letter, &content)) {
        if (letter == 'p') {
            file = [_text substringWithRange:content];
            [names addObject:file];
        } else if (letter == 't' && file) {
            // the file's own static text: its last record is the JavaScript
            NSRange code = content;
            if ([_text compare:OJStaticHeader options:NSLiteralSearch range:NSMakeRange(content.location, MIN(content.length, OJStaticHeader.length))] == NSOrderedSame) {
                NSUInteger inner = content.location + OJStaticHeader.length;
                unichar kind = 0;
                NSRange part = NSMakeRange(0, 0);
                while (inner < NSMaxRange(content) && OJNextRecord(_text, &inner, &kind, &part)) {
                    if (kind == 't') code = part;
                }
            }
            [self addDeclarationsIn:code ofFile:file to:declarations];
        }
    }
    _fileNames = [names copy];
    _declarations = [declarations copy];
}

- (NSArray<NSString *> *)fileNames {
    if (!_fileNames) [self read];
    return _fileNames;
}

- (NSArray<OJDeclaration *> *)declarations {
    if (!_declarations) [self read];
    return _declarations;
}

@end
