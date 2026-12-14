//
//  OJNavigation.m
//  objj-lsp
//

#import "OJNavigation.h"

@implementation OJNavigation {
    OJWorkspace *_workspace;
}

- (instancetype)initWithWorkspace:(OJWorkspace *)workspace {
    if ((self = [super init])) _workspace = workspace;
    return self;
}

/// Of @a members, the methods of @a selector on the side asked for.
static NSArray<OJDeclaration *> *OJMethodsNamed(NSArray<OJDeclaration *> *members, NSString *selector, BOOL classSide) {
    NSMutableArray<OJDeclaration *> *found = [NSMutableArray array];
    for (OJDeclaration *member in members) {
        if (member.kind == OJDeclarationKindMethod && member.classMethod == classSide && [member.name isEqualToString:selector]) {
            [found addObject:member];
        }
    }
    return found;
}

- (NSArray<OJDeclaration *> *)declarationsAtIndex:(NSUInteger)index inFile:(OJSourceFile *)file {
    OJUse *use = [file useAtIndex:index];
    OJSourceIndex *all = _workspace.index;
    if (!use) return @[];
    if (use.kind == OJUseKindSelector) {
        if (use.declaration) {
            OJDeclaration *method = [file declarationAtIndex:use.ranges.firstObject.rangeValue.location];
            if (method.kind == OJDeclarationKindMethod) return @[ method ];
        }
        if (use.message && use.receiverName) {
            BOOL classSide = NO;
            NSString *class = [all classOfReceiver:use.receiverName inFile:file atIndex:index classSide:&classSide];
            NSArray<OJDeclaration *> *its = class ? OJMethodsNamed([all membersOfClassNamed:class inherited:YES], use.name, classSide) : @[];
            if (its.count) return its;
        }
        return [all methodsWithSelector:use.name];
    }
    // a variable of the method it is in
    if ([[file variablesAtIndex:index] containsObject:use.name]) return @[];
    // an instance variable of the class it is in
    OJDeclaration *inside = [file declarationAtIndex:index];
    OJDeclaration *class = inside.kind == OJDeclarationKindMethod ? inside.owner : inside;
    if (class.kind == OJDeclarationKindClass || class.kind == OJDeclarationKindCategory) {
        for (OJDeclaration *member in [all membersOfClassNamed:class.name inherited:YES]) {
            if (member.kind == OJDeclarationKindInstanceVariable && [member.name isEqualToString:use.name]) return @[ member ];
        }
    }
    return [all declarationsNamed:use.name];
}

/// The use that declares the variable @a name of the method @a index is in.
- (OJUse *)variableNamed:(NSString *)name atIndex:(NSUInteger)index inFile:(OJSourceFile *)file {
    OJDeclaration *inside = [file declarationAtIndex:index];
    for (OJUse *use in file.uses) {
        if (use.variableDeclaration && [use.name isEqualToString:name]
            && NSLocationInRange(use.ranges.firstObject.rangeValue.location, inside.range)) {
            return use;
        }
    }
    return nil;
}

- (NSArray<NSDictionary *> *)definitionsAtIndex:(NSUInteger)index inFile:(OJSourceFile *)file {
    NSMutableArray<NSDictionary *> *locations = [NSMutableArray array];
    // an import's name: its file
    for (OJImport *import in file.imports) {
        if (index < import.nameRange.location || index > NSMaxRange(import.nameRange)) continue;
        NSString *path = [_workspace.project pathOfImport:import.name framework:import.framework fromFile:file.path];
        if (path) [locations addObject:@{ @"uri": [OJWorkspace URIOfPath:path],
                                          @"range": @{ @"start": @{ @"line": @0, @"character": @0 }, @"end": @{ @"line": @0, @"character": @0 } } }];
        return locations;
    }
    OJUse *use = [file useAtIndex:index];
    if (use.kind == OJUseKindName && [[file variablesAtIndex:index] containsObject:use.name]) {
        OJUse *declared = [self variableNamed:use.name atIndex:index inFile:file];
        NSDictionary *location = declared ? [OJWorkspace locationOfRange:declared.ranges.firstObject.rangeValue inFile:file] : nil;
        return location ? @[ location ] : @[];
    }
    for (OJDeclaration *declaration in [self declarationsAtIndex:index inFile:file]) {
        OJSourceFile *where = declaration.file;
        NSDictionary *location = where ? [OJWorkspace locationOfRange:declaration.nameRange inFile:where] : nil;
        if (location) [locations addObject:location];
    }
    return locations;
}

- (NSArray<NSDictionary *> *)referencesAtIndex:(NSUInteger)index inFile:(OJSourceFile *)file includingDeclarations:(BOOL)declarations {
    OJUse *use = [file useAtIndex:index];
    NSMutableArray<NSDictionary *> *locations = [NSMutableArray array];
    if (!use) return locations;
    if (use.kind == OJUseKindName && [[file variablesAtIndex:index] containsObject:use.name]) {
        OJDeclaration *inside = [file declarationAtIndex:index];
        for (OJUse *other in file.uses) {
            NSRange range = other.ranges.firstObject.rangeValue;
            if (other.kind != OJUseKindName || ![other.name isEqualToString:use.name] || !NSLocationInRange(range.location, inside.range)) continue;
            if (other.variableDeclaration && !declarations) continue;
            NSDictionary *location = [OJWorkspace locationOfRange:range inFile:file];
            if (location) [locations addObject:location];
        }
        return locations;
    }
    NSArray<OJUseInFile *> *found = use.kind == OJUseKindSelector ? [_workspace.index usesOfSelector:use.name]
                                                                 : [_workspace.index usesOfName:use.name];
    for (OJUseInFile *each in found) {
        if (each.use.declaration && !declarations) continue;
        NSDictionary *location = [OJWorkspace locationOfRange:each.use.ranges.firstObject.rangeValue inFile:each.file];
        if (location) [locations addObject:location];
    }
    return locations;
}

- (NSDictionary *)hoverAtIndex:(NSUInteger)index inFile:(OJSourceFile *)file {
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    NSArray<OJDeclaration *> *declarations = [self declarationsAtIndex:index inFile:file];
    // a class says what it is; its categories add nothing to that
    BOOL classFound = [[declarations valueForKey:@"kind"] containsObject:@(OJDeclarationKindClass)];
    for (OJDeclaration *declaration in declarations) {
        if (parts.count >= 5) break;
        if (classFound && declaration.kind == OJDeclarationKindCategory) continue;
        NSMutableString *text = [NSMutableString stringWithFormat:@"```objective-j\n%@\n```", declaration.signature];
        OJDeclaration *owner = declaration.owner;
        if (owner) [text appendFormat:@"\n\n%@", owner.signature.length ? [NSString stringWithFormat:@"`%@`", owner.signature] : owner.name];
        if (declaration.frameworkName) [text appendFormat:@"\n\n<%@/%@>", declaration.frameworkName, declaration.frameworkFile ?: @""];
        if (declaration.comment) [text appendFormat:@"\n\n%@", declaration.comment];
        if (![parts containsObject:text]) [parts addObject:text];
    }
    if (!parts.count) return nil;
    return @{ @"contents": @{ @"kind": @"markdown", @"value": [parts componentsJoinedByString:@"\n\n---\n\n"] } };
}

/// LSP's SymbolKind of a declaration.
static NSInteger OJSymbolKind(OJDeclaration *declaration) {
    switch (declaration.kind) {
        case OJDeclarationKindClass:
        case OJDeclarationKindCategory: return 5;
        case OJDeclarationKindProtocol: return 11;
        case OJDeclarationKindMethod: return 6;
        case OJDeclarationKindInstanceVariable: return 8;
        case OJDeclarationKindFunction: return 12;
        case OJDeclarationKindGlobal: return 13;
        case OJDeclarationKindTypedef: return 26;
    }
    return 13;
}

/// A declaration's name as a list of symbols shows it.
static NSString *OJSymbolName(OJDeclaration *declaration) {
    if (declaration.kind == OJDeclarationKindCategory) return [NSString stringWithFormat:@"%@ (%@)", declaration.name, declaration.categoryName ?: @""];
    if (declaration.kind == OJDeclarationKindMethod) return [NSString stringWithFormat:@"%@%@", declaration.classMethod ? @"+" : @"-", declaration.name];
    return declaration.name;
}

- (NSDictionary *)symbolOf:(OJDeclaration *)declaration inFile:(OJSourceFile *)file {
    NSMutableDictionary *symbol = [@{ @"name": OJSymbolName(declaration), @"kind": @(OJSymbolKind(declaration)),
                                      @"range": [OJWorkspace range:declaration.range inFile:file],
                                      @"selectionRange": [OJWorkspace range:declaration.nameRange inFile:file] } mutableCopy];
    if (declaration.members.count) {
        NSMutableArray<NSDictionary *> *children = [NSMutableArray array];
        for (OJDeclaration *member in declaration.members) [children addObject:[self symbolOf:member inFile:file]];
        symbol[@"children"] = children;
    }
    return symbol;
}

- (NSArray<NSDictionary *> *)symbolsOfFile:(OJSourceFile *)file {
    NSMutableArray<NSDictionary *> *symbols = [NSMutableArray array];
    for (OJDeclaration *declaration in file.declarations) [symbols addObject:[self symbolOf:declaration inFile:file]];
    return symbols;
}

- (NSArray<NSDictionary *> *)symbolsMatching:(NSString *)query {
    NSMutableArray<NSDictionary *> *symbols = [NSMutableArray array];
    void (^add)(OJDeclaration *) = ^(OJDeclaration *declaration) {
        OJSourceFile *file = declaration.file;
        if (!file.path || symbols.count >= 500) return;
        if (query.length && [declaration.name rangeOfString:query options:NSCaseInsensitiveSearch].location == NSNotFound) return;
        NSMutableDictionary *symbol = [@{ @"name": OJSymbolName(declaration), @"kind": @(OJSymbolKind(declaration)),
                                          @"location": [OJWorkspace locationOfRange:declaration.nameRange inFile:file] } mutableCopy];
        OJDeclaration *owner = declaration.owner;
        if (owner) symbol[@"containerName"] = owner.name;
        [symbols addObject:symbol];
    };
    for (OJDeclaration *declaration in _workspace.index.declarations) {
        add(declaration);
        for (OJDeclaration *member in declaration.members) add(member);
    }
    return symbols;
}

@end
