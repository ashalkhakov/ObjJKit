//
//  OJRenaming.m
//  objj-lsp
//

#import "OJRenaming.h"

@implementation OJRenaming {
    OJWorkspace *_workspace;
}

- (instancetype)initWithWorkspace:(OJWorkspace *)workspace {
    if ((self = [super init])) _workspace = workspace;
    return self;
}

static BOOL OJIsIdentifier(NSString *name) {
    if (!name.length) return NO;
    NSMutableCharacterSet *allowed = [NSMutableCharacterSet alphanumericCharacterSet];
    [allowed addCharactersInString:@"_$"];
    return [name rangeOfCharacterFromSet:allowed.invertedSet].location == NSNotFound
        && ![[NSCharacterSet decimalDigitCharacterSet] characterIsMember:[name characterAtIndex:0]];
}

/// The places (file, range) that are the name or selector at @a index, each
/// selector's parts in order; nil, with @a reason, when it is not the
/// project's to rename.
- (NSArray<NSArray *> *)placesAtIndex:(NSUInteger)index inFile:(OJSourceFile *)file use:(OJUse **)found reason:(NSString **)reason {
    OJUse *use = [file useAtIndex:index];
    OJSourceIndex *all = _workspace.index;
    NSString *why = nil;
    NSMutableArray<NSArray *> *places = [NSMutableArray array];
    if (found) *found = use;
    if (!use) {
        why = @"Nothing to rename here.";
    } else if (use.kind == OJUseKindSelector) {
        NSArray<OJDeclaration *> *methods = [all methodsWithSelector:use.name];
        for (OJDeclaration *method in methods) {
            if (method.frameworkName) why = [NSString stringWithFormat:@"%@ is %@'s.", use.name, method.frameworkName];
        }
        if (!methods.count) why = [NSString stringWithFormat:@"No method %@ is declared in the project.", use.name];
        NSUInteger parts = use.ranges.count;
        for (OJUseInFile *each in why ? @[] : [all usesOfSelector:use.name]) {
            // a part with no name (":") has nothing to rename
            if (each.use.ranges.count != parts) {
                why = [NSString stringWithFormat:@"%@ is written with a part that has no name.", use.name];
                break;
            }
            for (NSValue *range in each.use.ranges) [places addObject:@[ each.file, range ]];
        }
    } else if ([[file variablesAtIndex:index] containsObject:use.name]) {
        OJDeclaration *inside = [file declarationAtIndex:index];
        for (OJUse *other in file.uses) {
            NSRange range = other.ranges.firstObject.rangeValue;
            if (other.kind == OJUseKindName && [other.name isEqualToString:use.name] && NSLocationInRange(range.location, inside.range)) {
                [places addObject:@[ file, other.ranges.firstObject ]];
            }
        }
    } else {
        OJDeclaration *inside = [file declarationAtIndex:index];
        OJDeclaration *class = inside.kind == OJDeclarationKindMethod ? inside.owner : inside;
        OJDeclaration *variable = nil;
        if (class.kind == OJDeclarationKindClass || class.kind == OJDeclarationKindCategory) {
            for (OJDeclaration *member in [all membersOfClassNamed:class.name inherited:YES]) {
                if (member.kind == OJDeclarationKindInstanceVariable && [member.name isEqualToString:use.name]) variable = member;
            }
        }
        if (variable) {
            if (variable.frameworkName) {
                why = [NSString stringWithFormat:@"%@ is %@'s.", use.name, variable.frameworkName];
            } else {
                // in every class that has it (its own and those under it), where no variable of a method hides it
                NSString *owner = variable.owner.name;
                for (NSString *path in all.paths) {
                    OJSourceFile *other = [all fileAtPath:path];
                    for (OJDeclaration *declaration in other.declarations) {
                        if (declaration.kind != OJDeclarationKindClass && declaration.kind != OJDeclarationKindCategory) continue;
                        if (![[all lineageOfClassNamed:declaration.name] containsObject:owner]) continue;
                        for (OJUse *each in other.uses) {
                            NSRange range = each.ranges.firstObject.rangeValue;
                            if (each.kind != OJUseKindName || ![each.name isEqualToString:use.name] || !NSLocationInRange(range.location, declaration.range)) continue;
                            if ([[other variablesAtIndex:range.location] containsObject:use.name]) continue;
                            [places addObject:@[ other, each.ranges.firstObject ]];
                        }
                    }
                }
            }
        } else {
            NSArray<OJDeclaration *> *declared = [all declarationsNamed:use.name];
            for (OJDeclaration *declaration in declared) {
                if (declaration.frameworkName) why = [NSString stringWithFormat:@"%@ is %@'s.", use.name, declaration.frameworkName];
            }
            if (!declared.count) why = [NSString stringWithFormat:@"Nothing named %@ is declared in the project.", use.name];
            for (OJUseInFile *each in why ? @[] : [all usesOfName:use.name]) {
                NSRange range = each.use.ranges.firstObject.rangeValue;
                // a method's variable of the same name is another thing
                if ([[each.file variablesAtIndex:range.location] containsObject:use.name]) continue;
                [places addObject:@[ each.file, each.use.ranges.firstObject ]];
            }
        }
    }
    if (why) {
        if (reason) *reason = why;
        return nil;
    }
    return places;
}

- (NSDictionary *)renameableAtIndex:(NSUInteger)index inFile:(OJSourceFile *)file reason:(NSString **)reason {
    OJUse *use = nil;
    if (![self placesAtIndex:index inFile:file use:&use reason:reason]) return nil;
    // a selector is renamed as a whole: all of it, from its first part to its last
    NSRange first = use.ranges.firstObject.rangeValue, last = use.ranges.lastObject.rangeValue;
    if (use.kind == OJUseKindSelector && use.ranges.count > 1) {
        for (NSValue *value in use.ranges) {
            NSRange range = value.rangeValue;
            if (index >= range.location && index <= NSMaxRange(range)) first = last = range;
        }
    }
    NSRange range = NSMakeRange(first.location, NSMaxRange(last) - first.location);
    return @{ @"range": [OJWorkspace range:range inFile:file], @"placeholder": use.name };
}

- (NSDictionary *)editsRenamingAtIndex:(NSUInteger)index inFile:(OJSourceFile *)file to:(NSString *)name reason:(NSString **)reason {
    OJUse *use = nil;
    NSArray<NSArray *> *places = [self placesAtIndex:index inFile:file use:&use reason:reason];
    if (!places) return nil;
    NSArray<NSString *> *parts = @[ name ];
    if (use.kind == OJUseKindSelector) {
        BOOL keyword = [use.name hasSuffix:@":"];
        if (keyword != [name hasSuffix:@":"]) {
            if (reason) *reason = keyword ? @"A selector that takes arguments ends with a colon." : @"This selector takes no argument.";
            return nil;
        }
        parts = [name componentsSeparatedByString:@":"];
        if (keyword) parts = [parts subarrayWithRange:NSMakeRange(0, parts.count - 1)];
        if (parts.count != use.ranges.count) {
            if (reason) *reason = [NSString stringWithFormat:@"%@ has %lu parts.", use.name, (unsigned long)use.ranges.count];
            return nil;
        }
    }
    for (NSString *part in parts) {
        if (!OJIsIdentifier(part)) {
            if (reason) *reason = [NSString stringWithFormat:@"\"%@\" is no name.", part];
            return nil;
        }
    }
    NSMutableDictionary<NSString *, NSMutableArray<NSDictionary *> *> *changes = [NSMutableDictionary dictionary];
    NSUInteger part = 0;
    for (NSArray *place in places) {
        OJSourceFile *where = place[0];
        if (!where.path) continue;
        NSString *uri = [OJWorkspace URIOfPath:where.path];
        if (!changes[uri]) changes[uri] = [NSMutableArray array];
        [changes[uri] addObject:@{ @"range": [OJWorkspace range:[place[1] rangeValue] inFile:where], @"newText": parts[part] }];
        part = (part + 1) % parts.count;
    }
    return @{ @"changes": changes };
}

@end
