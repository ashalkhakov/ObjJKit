//
//  OJSourceFile.m
//  ObjJKit
//

#import "OJSourceFile.h"
#import "OJSyntaxPrivate.h"
#include <string.h>

@interface OJDeclaration ()
@property (nonatomic) OJDeclarationKind kind;
@property (nonatomic, copy) NSString *name;
@property (nonatomic) NSRange range;
@property (nonatomic) NSRange nameRange;
@property (nonatomic, weak) OJSourceFile *file;
@property (nonatomic, weak) OJDeclaration *owner;
@property (nonatomic, copy) NSArray<OJDeclaration *> *members;
@property (nonatomic, copy) NSString *superclassName;
@property (nonatomic, copy) NSString *categoryName;
@property (nonatomic, copy) NSArray<NSString *> *protocolNames;
@property (nonatomic) BOOL classMethod;
@property (nonatomic, copy) NSArray<NSString *> *parameterNames;
@property (nonatomic, copy) NSString *typeName;
@end

@implementation OJDeclaration

- (instancetype)initWithKind:(OJDeclarationKind)kind name:(NSString *)name range:(NSRange)range nameRange:(NSRange)nameRange {
    if ((self = [super init])) {
        _kind = kind;
        _name = [name copy];
        _range = range;
        _nameRange = nameRange;
        _members = @[];
        _protocolNames = @[];
        _parameterNames = @[];
    }
    return self;
}

- (NSArray<OJDeclaration *> *)testMethods {
    NSMutableArray<OJDeclaration *> *tests = [NSMutableArray array];
    for (OJDeclaration *member in _members) {
        if (member.kind == OJDeclarationKindMethod && !member.classMethod && [member.name hasPrefix:@"test"]
            && ![member.name hasSuffix:@":"]) {
            [tests addObject:member];
        }
    }
    return tests;
}

- (NSString *)description {
    return [NSString stringWithFormat:@"%@%@", _classMethod ? @"+" : @"", _name];
}

@end

@interface OJImport ()
- (instancetype)initWithName:(NSString *)name framework:(BOOL)framework nameRange:(NSRange)nameRange;
@end

@implementation OJImport

- (instancetype)initWithName:(NSString *)name framework:(BOOL)framework nameRange:(NSRange)nameRange {
    if ((self = [super init])) {
        _name = [name copy];
        _framework = framework;
        _nameRange = nameRange;
    }
    return self;
}

@end

static BOOL OJNodeIs(TSNode node, const char *type) {
    return strcmp(ts_node_type(node), type) == 0;
}

static TSNode OJField(TSNode node, const char *name) {
    if (ts_node_is_null(node)) return node;
    return ts_node_child_by_field_name(node, name, (uint32_t)strlen(name));
}

@implementation OJSourceFile {
    NSArray<OJImport *> *_imports;
    NSArray<OJDeclaration *> *_declarations;
    NSArray<NSNumber *> *_lineStarts;
}

+ (OJParser *)parser {
    // a parser a thread: tree-sitter's parsers are not shared between them
    NSMutableDictionary *thread = [NSThread currentThread].threadDictionary;
    OJParser *parser = thread[@"OJSourceFileParser"];
    if (!parser) {
        parser = [[OJParser alloc] init];
        thread[@"OJSourceFileParser"] = parser;
    }
    return parser;
}

+ (instancetype)sourceFileAtPath:(NSString *)path {
    NSString *text = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:NULL];
    return text ? [[self alloc] initWithText:text path:path] : nil;
}

- (instancetype)initWithText:(NSString *)text path:(NSString *)path {
    if ((self = [super init])) {
        _text = [text copy];
        _path = [path copy];
        _tree = [[OJSourceFile parser] treeOfText:_text];
    }
    return self;
}

- (NSString *)textOfNode:(TSNode)node {
    return ts_node_is_null(node) ? nil : [_text substringWithRange:OJRangeOfNode(node)];
}

- (NSArray<NSString *> *)namesIn:(TSNode)list {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    if (ts_node_is_null(list)) return names;
    for (uint32_t i = 0, count = ts_node_named_child_count(list); i < count; i++) {
        TSNode child = ts_node_named_child(list, i);
        if (OJNodeIs(child, "identifier")) [names addObject:[self textOfNode:child]];
    }
    return names;
}

- (OJDeclaration *)declarationOfKind:(OJDeclarationKind)kind node:(TSNode)node name:(TSNode)name {
    if (ts_node_is_null(name)) return nil;
    OJDeclaration *declaration = [[OJDeclaration alloc] initWithKind:kind name:[self textOfNode:name]
                                                               range:OJRangeOfNode(node) nameRange:OJRangeOfNode(name)];
    declaration.file = self;
    return declaration;
}

/// A method's: its selector from its parts ("greet:with:"), or its one name.
- (OJDeclaration *)methodOfNode:(TSNode)node {
    TSNode unary = OJField(node, "method_name");
    NSMutableString *selector = [NSMutableString string];
    NSMutableArray<NSString *> *parameters = [NSMutableArray array];
    NSRange nameRange = ts_node_is_null(unary) ? NSMakeRange(NSNotFound, 0) : OJRangeOfNode(unary);
    if (!ts_node_is_null(unary)) [selector appendString:[self textOfNode:unary]];
    for (uint32_t i = 0, count = ts_node_named_child_count(node); i < count; i++) {
        TSNode part = ts_node_named_child(node, i);
        if (!OJNodeIs(part, "objj_method_parameter_part")) continue;
        TSNode word = OJField(part, "name_part");
        if (!ts_node_is_null(word)) {
            [selector appendString:[self textOfNode:word]];
            if (nameRange.location == NSNotFound) nameRange = OJRangeOfNode(word);
        }
        [selector appendString:@":"];
        NSString *parameter = [self textOfNode:OJField(part, "parameter_name")];
        if (parameter) [parameters addObject:parameter];
    }
    if (!selector.length) return nil;
    if (nameRange.location == NSNotFound) nameRange = NSMakeRange(OJRangeOfNode(node).location, 0);
    OJDeclaration *method = [[OJDeclaration alloc] initWithKind:OJDeclarationKindMethod name:selector
                                                          range:OJRangeOfNode(node) nameRange:nameRange];
    method.file = self;
    method.classMethod = [_text characterAtIndex:method.range.location] == '+';
    method.parameterNames = parameters;
    TSNode type = OJField(OJField(node, "return_type"), "type");
    method.typeName = [self textOfNode:type];
    return method;
}

/// What @a node, a class's, category's or protocol's, has: its instance
/// variables and methods, wherever the grammar nests them, bodies left alone.
- (void)addMembersOf:(TSNode)node to:(NSMutableArray<OJDeclaration *> *)members {
    for (uint32_t i = 0, count = ts_node_named_child_count(node); i < count; i++) {
        TSNode child = ts_node_named_child(node, i);
        OJDeclaration *member = nil;
        if (OJNodeIs(child, "objj_method_definition") || OJNodeIs(child, "objj_method_declaration")) {
            member = [self methodOfNode:child];
        } else if (OJNodeIs(child, "objj_field_definition")) {
            member = [self declarationOfKind:OJDeclarationKindInstanceVariable node:child name:OJField(child, "name")];
            member.typeName = [self textOfNode:OJField(child, "type")];
        } else if (OJNodeIs(child, "objj_instance_variables") || OJNodeIs(child, "objj_instance_variable")
                   || OJNodeIs(child, "objj_implementation_member")) {
            [self addMembersOf:child to:members];
        }
        if (member) [members addObject:member];
    }
}

- (void)read {
    NSMutableArray<OJImport *> *imports = [NSMutableArray array];
    NSMutableArray<OJDeclaration *> *declarations = [NSMutableArray array];
    TSNode root = _tree.rootNode;
    for (uint32_t i = 0, count = ts_node_named_child_count(root); i < count; i++) {
        TSNode node = ts_node_named_child(root, i);
        OJDeclaration *declaration = nil;
        if (OJNodeIs(node, "objj_import")) {
            TSNode path = OJField(node, "path");
            NSRange range = ts_node_is_null(path) ? NSMakeRange(0, 0) : OJRangeOfNode(path);
            if (range.length >= 2) {
                range = NSMakeRange(range.location + 1, range.length - 2);
                [imports addObject:[[OJImport alloc] initWithName:[_text substringWithRange:range]
                                                        framework:OJNodeIs(path, "system_lib_string") nameRange:range]];
            }
        } else if (OJNodeIs(node, "objj_class_implementation")) {
            TSNode category = OJField(node, "category");
            declaration = [self declarationOfKind:ts_node_is_null(category) ? OJDeclarationKindClass : OJDeclarationKindCategory
                                             node:node name:OJField(node, "name")];
            declaration.superclassName = [self textOfNode:OJField(node, "superclass")];
            declaration.categoryName = [self textOfNode:category];
            declaration.protocolNames = [self namesIn:OJField(node, "protocols")];
        } else if (OJNodeIs(node, "objj_protocol_declaration")) {
            declaration = [self declarationOfKind:OJDeclarationKindProtocol node:node name:OJField(node, "name")];
            declaration.protocolNames = [self namesIn:OJField(node, "protocols")];
        } else if (OJNodeIs(node, "function_declaration")) {
            declaration = [self declarationOfKind:OJDeclarationKindFunction node:node name:OJField(node, "name")];
            declaration.parameterNames = [self namesIn:OJField(node, "parameters")];
        } else if (OJNodeIs(node, "objj_global_declaration")) {
            declaration = [self declarationOfKind:OJDeclarationKindGlobal node:node name:OJField(node, "name")];
        } else if (OJNodeIs(node, "objj_typedef")) {
            declaration = [self declarationOfKind:OJDeclarationKindTypedef node:node name:OJField(node, "name")];
        } else if (OJNodeIs(node, "variable_declaration") || OJNodeIs(node, "lexical_declaration")) {
            for (uint32_t j = 0, declarators = ts_node_named_child_count(node); j < declarators; j++) {
                TSNode declarator = ts_node_named_child(node, j);
                TSNode name = OJField(declarator, "name");
                if (!OJNodeIs(declarator, "variable_declarator") || ts_node_is_null(name) || !OJNodeIs(name, "identifier")) continue;
                OJDeclaration *global = [self declarationOfKind:OJDeclarationKindGlobal node:declarator name:name];
                if (global) [declarations addObject:global];
            }
        }
        if (!declaration) continue;
        if (declaration.kind == OJDeclarationKindClass || declaration.kind == OJDeclarationKindCategory
            || declaration.kind == OJDeclarationKindProtocol) {
            NSMutableArray<OJDeclaration *> *members = [NSMutableArray array];
            [self addMembersOf:node to:members];
            for (OJDeclaration *member in members) member.owner = declaration;
            declaration.members = members;
        }
        [declarations addObject:declaration];
    }
    _imports = [imports copy];
    _declarations = [declarations copy];
}

- (NSArray<OJImport *> *)imports {
    if (!_imports) [self read];
    return _imports;
}

- (NSArray<OJDeclaration *> *)declarations {
    if (!_declarations) [self read];
    return _declarations;
}

- (OJDeclaration *)testCase {
    NSString *named = _path.lastPathComponent.stringByDeletingPathExtension;
    for (OJDeclaration *declaration in self.declarations) {
        if (declaration.kind == OJDeclarationKindClass && [declaration.name isEqualToString:named]) return declaration;
    }
    return nil;
}

- (NSUInteger)lineOfIndex:(NSUInteger)index {
    if (!_lineStarts) {
        NSMutableArray<NSNumber *> *starts = [NSMutableArray arrayWithObject:@0];
        NSUInteger length = _text.length, at = 0;
        while (at < length) {
            NSRange newline = [_text rangeOfString:@"\n" options:0 range:NSMakeRange(at, length - at)];
            if (newline.location == NSNotFound) break;
            at = NSMaxRange(newline);
            [starts addObject:@(at)];
        }
        _lineStarts = starts;
    }
    NSUInteger low = 0, high = _lineStarts.count;
    while (high - low > 1) {
        NSUInteger middle = (low + high) / 2;
        if (_lineStarts[middle].unsignedIntegerValue <= index) low = middle;
        else high = middle;
    }
    return low + 1;
}

@end
