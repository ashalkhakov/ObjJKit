//
//  OJSourceFile.m
//  ObjJKit
//

#import "OJSourceFile.h"
#import "OJSyntaxPrivate.h"
#import "OJDeclarationPrivate.h"
#include <string.h>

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
        _parameterTypes = @[];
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

/// A method's selector's parts ("setFrame", "display"); a unary one's is its name.
- (NSArray<NSString *> *)selectorParts {
    if (![_name hasSuffix:@":"]) return @[ _name ];
    NSArray<NSString *> *parts = [_name componentsSeparatedByString:@":"];
    return [parts subarrayWithRange:NSMakeRange(0, parts.count - 1)];
}

- (NSString *)signature {
    switch (_kind) {
        case OJDeclarationKindClass:
            return _superclassName ? [NSString stringWithFormat:@"@implementation %@ : %@", _name, _superclassName]
                                   : [NSString stringWithFormat:@"@implementation %@", _name];
        case OJDeclarationKindCategory:
            return [NSString stringWithFormat:@"@implementation %@ (%@)", _name, _categoryName ?: @""];
        case OJDeclarationKindProtocol:
            return [NSString stringWithFormat:@"@protocol %@", _name];
        case OJDeclarationKindInstanceVariable:
            return _typeName ? [NSString stringWithFormat:@"%@ %@", _typeName, _name] : _name;
        case OJDeclarationKindFunction:
            return [NSString stringWithFormat:@"function %@(%@)", _name, [_parameterNames componentsJoinedByString:@", "]];
        case OJDeclarationKindGlobal:
            return _name;
        case OJDeclarationKindTypedef:
            return [NSString stringWithFormat:@"@typedef %@", _name];
        case OJDeclarationKindMethod:
            break;
    }
    NSMutableString *signature = [NSMutableString stringWithFormat:@"%@ (%@)", _classMethod ? @"+" : @"-", _typeName ?: @"id"];
    if (![_name hasSuffix:@":"]) {
        [signature appendString:_name];
        return signature;
    }
    NSArray<NSString *> *parts = [self selectorParts];
    for (NSUInteger i = 0; i < parts.count; i++) {
        if (i) [signature appendString:@" "];
        [signature appendFormat:@"%@:", parts[i]];
        if (i < _parameterTypes.count) [signature appendFormat:@"(%@)", _parameterTypes[i]];
        if (i < _parameterNames.count) [signature appendString:_parameterNames[i]];
    }
    return signature;
}

- (NSString *)completionFromPart:(NSUInteger)part placeholders:(BOOL)placeholders {
    if (_kind != OJDeclarationKindMethod || ![_name hasSuffix:@":"]) return _name;
    NSArray<NSString *> *parts = [self selectorParts];
    NSMutableString *text = [NSMutableString string];
    for (NSUInteger i = part; i < parts.count; i++) {
        if (i > part) [text appendString:@" "];
        NSString *parameter = i < _parameterNames.count ? _parameterNames[i] : @"value";
        if (placeholders) [text appendFormat:@"%@:${%lu:%@}", parts[i], (unsigned long)(i - part + 1), parameter];
        else [text appendFormat:@"%@:%@", parts[i], parameter];
    }
    return text;
}

@end

@interface OJUse ()
@property (nonatomic) OJUseKind kind;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSArray<NSValue *> *ranges;
@property (nonatomic) BOOL message;
@property (nonatomic, copy) NSString *receiverName;
@property (nonatomic) BOOL declaration;
@property (nonatomic) BOOL variableDeclaration;
@end

@implementation OJUse

- (NSString *)description {
    return [NSString stringWithFormat:@"%@ %@", _name, _ranges];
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
    NSArray<OJUse *> *_uses;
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

/// The comment whose last line is right above @a node (or above what wraps
/// it alone), without its markers.
- (NSString *)commentAbove:(TSNode)node {
    TSNode parent = ts_node_parent(node);
    if (!ts_node_is_null(parent) && (OJNodeIs(parent, "objj_implementation_member") || OJNodeIs(parent, "objj_instance_variable"))) {
        node = parent;
    }
    TSNode before = ts_node_prev_named_sibling(node);
    if (ts_node_is_null(before) || !OJNodeIs(before, "comment")) return nil;
    if (ts_node_end_point(before).row + 1 < ts_node_start_point(node).row) return nil;
    // the // lines above it are one comment
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    TSNode comment = before;
    for (;;) {
        NSString *text = [self textOfNode:comment];
        if ([text hasPrefix:@"/*"]) {
            text = [text substringWithRange:NSMakeRange(2, text.length >= 4 ? text.length - 4 : 0)];
            for (NSString *line in [[text componentsSeparatedByString:@"\n"] reverseObjectEnumerator]) {
                NSString *trimmed = [line stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
                while ([trimmed hasPrefix:@"*"]) trimmed = [[trimmed substringFromIndex:1] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
                [lines insertObject:trimmed atIndex:0];
            }
            break;
        }
        while ([text hasPrefix:@"/"]) text = [text substringFromIndex:1];
        [lines insertObject:[text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] atIndex:0];
        TSNode earlier = ts_node_prev_named_sibling(comment);
        if (ts_node_is_null(earlier) || !OJNodeIs(earlier, "comment") || ts_node_end_point(earlier).row + 1 != ts_node_start_point(comment).row
            || [[self textOfNode:earlier] hasPrefix:@"/*"]) {
            break;
        }
        comment = earlier;
    }
    NSString *joined = [[lines componentsJoinedByString:@"\n"] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    return joined.length ? joined : nil;
}

- (OJDeclaration *)declarationOfKind:(OJDeclarationKind)kind node:(TSNode)node name:(TSNode)name {
    if (ts_node_is_null(name)) return nil;
    OJDeclaration *declaration = [[OJDeclaration alloc] initWithKind:kind name:[self textOfNode:name]
                                                               range:OJRangeOfNode(node) nameRange:OJRangeOfNode(name)];
    declaration.file = self;
    declaration.comment = [self commentAbove:node];
    return declaration;
}

/// A method's: its selector from its parts ("greet:with:"), or its one name.
- (OJDeclaration *)methodOfNode:(TSNode)node {
    TSNode unary = OJField(node, "method_name");
    NSMutableString *selector = [NSMutableString string];
    NSMutableArray<NSString *> *parameters = [NSMutableArray array], *types = [NSMutableArray array];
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
        NSString *type = [self textOfNode:OJField(OJField(part, "parameter_type"), "type")];
        if (type) [types addObject:type];
    }
    if (!selector.length) return nil;
    if (nameRange.location == NSNotFound) nameRange = NSMakeRange(OJRangeOfNode(node).location, 0);
    OJDeclaration *method = [[OJDeclaration alloc] initWithKind:OJDeclarationKindMethod name:selector
                                                          range:OJRangeOfNode(node) nameRange:nameRange];
    method.file = self;
    method.comment = [self commentAbove:node];
    method.classMethod = [_text characterAtIndex:method.range.location] == '+';
    method.parameterNames = parameters;
    if (types.count == parameters.count) method.parameterTypes = types;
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

/// A selector's use from the nodes of its parts (each a selector
/// identifier, or null for a part with no name) and whether colons follow them.
- (OJUse *)selectorUseOfParts:(TSNode *)parts count:(NSUInteger)count colons:(BOOL)colons {
    NSMutableString *name = [NSMutableString string];
    NSMutableArray<NSValue *> *ranges = [NSMutableArray array];
    for (NSUInteger i = 0; i < count; i++) {
        if (!ts_node_is_null(parts[i])) {
            [name appendString:[self textOfNode:parts[i]]];
            [ranges addObject:[NSValue valueWithRange:OJRangeOfNode(parts[i])]];
        }
        if (colons) [name appendString:@":"];
    }
    if (!ranges.count) return nil;
    OJUse *use = [[OJUse alloc] init];
    use.kind = OJUseKindSelector;
    use.name = name;
    use.ranges = ranges;
    return use;
}

/// The selector of @a node, a method's or a message's selector: its one
/// name (@a unary), else its children of @a partType's @a field.
- (OJUse *)selectorUseOf:(TSNode)node unary:(TSNode)unary partType:(const char *)partType field:(const char *)field {
    if (!ts_node_is_null(unary) && OJNodeIs(unary, "objj_selector_identifier")) {
        return [self selectorUseOfParts:&unary count:1 colons:NO];
    }
    TSNode parts[32];
    NSUInteger count = 0;
    for (uint32_t i = 0, children = ts_node_named_child_count(node); i < children && count < 32; i++) {
        TSNode child = ts_node_named_child(node, i);
        if (OJNodeIs(child, partType)) parts[count++] = OJField(child, field);
    }
    return count ? [self selectorUseOfParts:parts count:count colons:YES] : nil;
}

- (void)addUsesUnder:(TSNode)node to:(NSMutableArray<OJUse *> *)uses {
    OJUse *use = nil;
    if (OJNodeIs(node, "objj_message_expression")) {
        TSNode selector = OJField(node, "selector");
        TSNode unary = ts_node_is_null(selector) || ts_node_named_child_count(selector) != 1 ? selector : ts_node_named_child(selector, 0);
        if (!ts_node_is_null(selector)) {
            use = [self selectorUseOf:selector unary:unary partType:"objj_message_keyword_argument" field:"keyword"];
        }
        use.message = YES;
        TSNode receiver = OJField(node, "receiver");
        if (!ts_node_is_null(receiver) && (OJNodeIs(receiver, "identifier") || OJNodeIs(receiver, "super") || OJNodeIs(receiver, "this"))) {
            use.receiverName = [self textOfNode:receiver];
        }
    } else if (OJNodeIs(node, "objj_method_definition") || OJNodeIs(node, "objj_method_declaration")) {
        use = [self selectorUseOf:node unary:OJField(node, "method_name") partType:"objj_method_parameter_part" field:"name_part"];
        use.declaration = YES;
    } else if (OJNodeIs(node, "objj_selector_name")) {
        // @selector(a:b:): its text is the selector, its identifiers the parts
        NSMutableArray<NSValue *> *ranges = [NSMutableArray array];
        for (uint32_t i = 0, children = ts_node_named_child_count(node); i < children; i++) {
            TSNode child = ts_node_named_child(node, i);
            if (OJNodeIs(child, "objj_selector_identifier")) [ranges addObject:[NSValue valueWithRange:OJRangeOfNode(child)]];
        }
        if (ranges.count) {
            use = [[OJUse alloc] init];
            use.kind = OJUseKindSelector;
            use.ranges = ranges;
            NSArray<NSString *> *words = [[self textOfNode:node] componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            use.name = [words componentsJoinedByString:@""];
        }
    } else if (OJNodeIs(node, "identifier")) {
        TSNode parent = ts_node_parent(node);
        if (ts_node_is_null(parent) || !OJNodeIs(parent, "objj_selector_identifier")) {
            use = [[OJUse alloc] init];
            use.kind = OJUseKindName;
            use.name = [self textOfNode:node];
            use.ranges = @[ [NSValue valueWithRange:OJRangeOfNode(node)] ];
            if (!ts_node_is_null(parent)) {
                BOOL declared = (OJNodeIs(parent, "variable_declarator") && ts_node_eq(OJField(parent, "name"), node))
                    || (OJNodeIs(parent, "objj_method_parameter_part") && ts_node_eq(OJField(parent, "parameter_name"), node))
                    || OJNodeIs(parent, "formal_parameters");
                use.variableDeclaration = declared;
            }
        }
    }
    if (use) [uses addObject:use];
    for (uint32_t i = 0, children = ts_node_named_child_count(node); i < children; i++) {
        [self addUsesUnder:ts_node_named_child(node, i) to:uses];
    }
}

- (NSArray<OJUse *> *)uses {
    if (!_uses) {
        NSMutableArray<OJUse *> *uses = [NSMutableArray array];
        [self addUsesUnder:_tree.rootNode to:uses];
        [uses sortUsingComparator:^NSComparisonResult(OJUse *a, OJUse *b) {
            NSUInteger first = a.ranges.firstObject.rangeValue.location, second = b.ranges.firstObject.rangeValue.location;
            return first < second ? NSOrderedAscending : first > second ? NSOrderedDescending : NSOrderedSame;
        }];
        _uses = [uses copy];
    }
    return _uses;
}

- (OJUse *)useAtIndex:(NSUInteger)index {
    for (OJUse *use in self.uses) {
        for (NSValue *value in use.ranges) {
            NSRange range = value.rangeValue;
            if (index >= range.location && index <= NSMaxRange(range)) return use;
        }
    }
    return nil;
}

- (OJDeclaration *)declarationAtIndex:(NSUInteger)index {
    for (OJDeclaration *declaration in self.declarations) {
        if (!NSLocationInRange(index, declaration.range) && index != NSMaxRange(declaration.range)) continue;
        for (OJDeclaration *member in declaration.members) {
            if (member.kind == OJDeclarationKindMethod && (NSLocationInRange(index, member.range) || index == NSMaxRange(member.range))) return member;
        }
        return declaration;
    }
    return nil;
}

- (OJDeclaration *)classAtIndex:(NSUInteger)index {
    OJDeclaration *inside = [self declarationAtIndex:index];
    if (inside.kind == OJDeclarationKindMethod) inside = inside.owner;
    return inside.kind == OJDeclarationKindClass || inside.kind == OJDeclarationKindCategory ? inside : nil;
}

- (NSArray<NSString *> *)variablesAtIndex:(NSUInteger)index {
    OJDeclaration *inside = [self declarationAtIndex:index];
    if (inside.kind != OJDeclarationKindMethod && inside.kind != OJDeclarationKindFunction) return @[];
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (OJUse *use in self.uses) {
        if (use.variableDeclaration && NSLocationInRange(use.ranges.firstObject.rangeValue.location, inside.range)
            && ![names containsObject:use.name]) {
            [names addObject:use.name];
        }
    }
    return names;
}

- (NSUInteger)columnOfIndex:(NSUInteger)index {
    NSUInteger line = [self lineOfIndex:index];
    return index - _lineStarts[line - 1].unsignedIntegerValue;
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
