//
//  OJParser.m
//  ObjJKit
//

#import "OJParser.h"
#import "OJSyntaxPrivate.h"

NSErrorDomain const OJErrorDomain = @"OJErrorDomain";

const TSLanguage *tree_sitter_objj(void);

const void *OJObjectiveJLanguageFunction(void) {
    return tree_sitter_objj;
}

@implementation OJQuery {
    TSQuery *_query;
}

- (instancetype)initWithSource:(NSString *)source error:(NSError **)error {
    if (!(self = [super init])) return nil;
    NSData *bytes = [source dataUsingEncoding:NSUTF8StringEncoding];
    uint32_t offset = 0;
    TSQueryError kind = TSQueryErrorNone;
    _query = ts_query_new(tree_sitter_objj(), bytes.bytes, (uint32_t)bytes.length, &offset, &kind);
    if (!_query) {
        if (error) {
            static NSString *const kinds[] = { @"no error", @"a syntax error", @"an unknown node type", @"an unknown field",
                                               @"an unknown capture", @"an impossible pattern", @"a language error" };
            NSString *prefix = [[NSString alloc] initWithBytes:bytes.bytes length:MIN((NSUInteger)offset, bytes.length)
                                                      encoding:NSUTF8StringEncoding] ?: @"";
            NSUInteger line = [prefix componentsSeparatedByString:@"\n"].count;
            NSString *what = kind < sizeof(kinds) / sizeof(kinds[0]) ? kinds[kind] : @"an error";
            *error = [NSError errorWithDomain:OJErrorDomain code:OJErrorQuery
                                     userInfo:@{ NSLocalizedDescriptionKey:
                                                     [NSString stringWithFormat:@"The query has %@ at line %lu.", what, (unsigned long)line] }];
        }
        return nil;
    }
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (uint32_t i = 0, count = ts_query_capture_count(_query); i < count; i++) {
        uint32_t length = 0;
        const char *name = ts_query_capture_name_for_id(_query, i, &length);
        [names addObject:[[NSString alloc] initWithBytes:name length:length encoding:NSUTF8StringEncoding] ?: @""];
    }
    _captureNames = [names copy];
    return self;
}

- (void)dealloc {
    if (_query) ts_query_delete(_query);
}

- (TSQuery *)query {
    return _query;
}

@end

@implementation OJCapture

- (instancetype)initWithName:(NSString *)name range:(NSRange)range patternIndex:(NSUInteger)patternIndex
                  matchIndex:(NSUInteger)matchIndex {
    if (!(self = [super init])) return nil;
    _name = [name copy];
    _range = range;
    _patternIndex = patternIndex;
    _matchIndex = matchIndex;
    return self;
}

- (NSString *)description {
    return [NSString stringWithFormat:@"@%@ %@", _name, NSStringFromRange(_range)];
}

@end

NSRange OJRangeOfNode(TSNode node) {
    uint32_t start = ts_node_start_byte(node), end = ts_node_end_byte(node);
    return NSMakeRange(start / 2, (end - start) / 2);
}

/// The errors under @a node, in order: an ERROR node whole, a MISSING one
/// as the empty range where it should be.
static void OJCollectErrors(TSNode node, NSMutableArray<NSValue *> *ranges) {
    if (ts_node_is_missing(node)) {
        [ranges addObject:[NSValue valueWithRange:NSMakeRange(ts_node_start_byte(node) / 2, 0)]];
        return;
    }
    if (ts_node_is_error(node)) {
        [ranges addObject:[NSValue valueWithRange:OJRangeOfNode(node)]];
        return;
    }
    if (!ts_node_has_error(node)) return;
    for (uint32_t i = 0, count = ts_node_child_count(node); i < count; i++) {
        OJCollectErrors(ts_node_child(node, i), ranges);
    }
}

@implementation OJSyntaxTree {
    TSTree *_tree;
    NSArray<NSValue *> *_errorRanges;
}

- (instancetype)initWithTree:(TSTree *)tree text:(NSString *)text {
    if (!(self = [super init])) return nil;
    _tree = tree;
    _text = [text copy];
    return self;
}

- (void)dealloc {
    if (_tree) ts_tree_delete(_tree);
}

- (TSNode)rootNode {
    return ts_tree_root_node(_tree);
}

- (NSArray<NSValue *> *)errorRanges {
    if (!_errorRanges) {
        NSMutableArray<NSValue *> *ranges = [NSMutableArray array];
        OJCollectErrors(ts_tree_root_node(_tree), ranges);
        _errorRanges = [ranges copy];
    }
    return _errorRanges;
}

- (NSArray<OJCapture *> *)capturesOfQuery:(OJQuery *)query {
    NSMutableArray<OJCapture *> *captures = [NSMutableArray array];
    NSArray<NSString *> *names = query.captureNames;
    TSQueryCursor *cursor = ts_query_cursor_new();
    ts_query_cursor_exec(cursor, query.query, ts_tree_root_node(_tree));
    TSQueryMatch match;
    NSUInteger matchIndex = 0;
    while (ts_query_cursor_next_match(cursor, &match)) {
        for (uint16_t i = 0; i < match.capture_count; i++) {
            TSQueryCapture capture = match.captures[i];
            [captures addObject:[[OJCapture alloc] initWithName:names[capture.index] range:OJRangeOfNode(capture.node)
                                                   patternIndex:match.pattern_index matchIndex:matchIndex]];
        }
        matchIndex++;
    }
    ts_query_cursor_delete(cursor);
    [captures sortUsingComparator:^NSComparisonResult(OJCapture *a, OJCapture *b) {
        if (a.range.location != b.range.location) return a.range.location < b.range.location ? NSOrderedAscending : NSOrderedDescending;
        if (a.range.length != b.range.length) return a.range.length > b.range.length ? NSOrderedAscending : NSOrderedDescending;
        if (a.matchIndex != b.matchIndex) return a.matchIndex < b.matchIndex ? NSOrderedAscending : NSOrderedDescending;
        return NSOrderedSame;
    }];
    return captures;
}

- (NSString *)textOfCapture:(OJCapture *)capture {
    return NSMaxRange(capture.range) <= _text.length ? [_text substringWithRange:capture.range] : @"";
}

@end

@implementation OJParser {
    TSParser *_parser;
}

- (instancetype)init {
    if (!(self = [super init])) return nil;
    _parser = ts_parser_new();
    ts_parser_set_language(_parser, tree_sitter_objj());
    return self;
}

- (void)dealloc {
    if (_parser) ts_parser_delete(_parser);
}

- (OJSyntaxTree *)treeOfText:(NSString *)text {
    // as UTF-16, so that a node's bytes are the text's own indexes, twice
    NSUInteger length = text.length;
    unichar *characters = malloc(MAX(length, (NSUInteger)1) * sizeof(unichar));
    [text getCharacters:characters range:NSMakeRange(0, length)];
    TSInputEncoding encoding = NSHostByteOrder() == NS_BigEndian ? TSInputEncodingUTF16BE : TSInputEncodingUTF16LE;
    TSTree *tree = ts_parser_parse_string_encoding(_parser, NULL, (const char *)characters,
                                                   (uint32_t)(length * sizeof(unichar)), encoding);
    free(characters);
    return [[OJSyntaxTree alloc] initWithTree:tree text:text];
}

@end
