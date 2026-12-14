//
//  OJSourceMap.m
//  objj-dap
//

#import "OJSourceMap.h"

/// One mapping: a place of the script, and the source's place it is.
typedef struct {
    uint32_t line, column;
    uint32_t source, sourceLine, sourceColumn;
} OJMapping;

@implementation OJSourceMap {
    NSData *_mappings;      // OJMappings, in the script's order
    NSArray *_contents;     // the sources' text, as the map has it
}

- (NSString *)contentOfSource:(NSString *)source {
    NSUInteger index = [_sources indexOfObject:source];
    id content = index < _contents.count ? _contents[index] : nil;
    return [content isKindOfClass:[NSString class]] ? content : nil;
}

+ (instancetype)sourceMapOfURL:(NSString *)sourceMapURL scriptURL:(NSString *)scriptURL {
    if (![sourceMapURL hasPrefix:@"data:"]) return nil;
    NSRange comma = [sourceMapURL rangeOfString:@","];
    if (comma.location == NSNotFound) return nil;
    NSString *kind = [sourceMapURL substringToIndex:comma.location], *text = [sourceMapURL substringFromIndex:NSMaxRange(comma)];
    NSData *data = [kind hasSuffix:@";base64"] ? [[NSData alloc] initWithBase64EncodedString:text options:NSDataBase64DecodingIgnoreUnknownCharacters]
                                               : [text.stringByRemovingPercentEncoding dataUsingEncoding:NSUTF8StringEncoding];
    id map = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
    return [map isKindOfClass:[NSDictionary class]] ? [[self alloc] initWithJSON:map scriptURL:scriptURL] : nil;
}

/// The value of one base 64 digit of a VLQ; -1: not one.
static int OJDigit(unichar c) {
    if (c >= 'A' && c <= 'Z') return c - 'A';
    if (c >= 'a' && c <= 'z') return c - 'a' + 26;
    if (c >= '0' && c <= '9') return c - '0' + 52;
    return c == '+' ? 62 : c == '/' ? 63 : -1;
}

- (instancetype)initWithJSON:(NSDictionary *)map scriptURL:(NSString *)scriptURL {
    if (!(self = [super init])) return nil;
    NSArray *names = map[@"sources"];
    NSString *mappings = map[@"mappings"];
    if (![names isKindOfClass:[NSArray class]] || ![mappings isKindOfClass:[NSString class]]) return nil;
    NSString *root = [map[@"sourceRoot"] isKindOfClass:[NSString class]] ? map[@"sourceRoot"] : @"";
    NSURL *base = [NSURL URLWithString:scriptURL];
    NSMutableArray<NSString *> *sources = [NSMutableArray array];
    for (id name in names) {
        NSString *named = [name isKindOfClass:[NSString class]] ? name : @"";
        if (root.length) named = [root hasSuffix:@"/"] ? [root stringByAppendingString:named] : [NSString stringWithFormat:@"%@/%@", root, named];
        NSURL *url = [NSURL URLWithString:named relativeToURL:base];
        [sources addObject:url.absoluteString ?: named];
    }
    _sources = [sources copy];
    _contents = [map[@"sourcesContent"] isKindOfClass:[NSArray class]] ? [map[@"sourcesContent"] copy] : @[];

    // each line's segments, apart by commas, lines by semicolons: the
    // fields of a segment are counted on from the one before
    NSMutableData *all = [NSMutableData data];
    int64_t field[5] = { 0, 0, 0, 0, 0 }, value = 0;
    int count = 0, shift = 0;
    uint32_t line = 0;
    NSUInteger length = mappings.length;
    for (NSUInteger i = 0; i <= length; i++) {
        unichar c = i < length ? [mappings characterAtIndex:i] : ';';
        if (c == ',' || c == ';') {
            if (count >= 4 && field[0] >= 0 && field[1] >= 0 && field[1] < (int64_t)sources.count && field[2] >= 0 && field[3] >= 0) {
                OJMapping mapping = { line, (uint32_t)field[0], (uint32_t)field[1], (uint32_t)field[2], (uint32_t)field[3] };
                [all appendBytes:&mapping length:sizeof mapping];
            }
            count = 0;
            if (c == ';') {
                line++;
                field[0] = 0;
            }
            continue;
        }
        int digit = OJDigit(c);
        if (digit < 0) return nil;
        value |= (int64_t)(digit & 31) << shift;
        shift += 5;
        if (digit & 32) continue;
        int64_t delta = value & 1 ? -(value >> 1) : value >> 1;
        if (count < 5) field[count] += delta;
        count++;
        value = 0;
        shift = 0;
    }
    _mappings = all;
    return self;
}

- (BOOL)getLine:(NSUInteger *)line column:(NSUInteger *)column sourceLine:(NSUInteger *)sourceLine
      forSource:(NSString *)source line:(NSUInteger)wanted {
    NSUInteger index = [_sources indexOfObject:source];
    if (index == NSNotFound) return NO;
    const OJMapping *all = _mappings.bytes, *best = NULL;
    NSUInteger count = _mappings.length / sizeof(OJMapping);
    for (NSUInteger i = 0; i < count; i++) {
        const OJMapping *each = &all[i];
        if (each->source != index || each->sourceLine < wanted) continue;
        // the nearest source line, and of it the script's first place
        if (!best || each->sourceLine < best->sourceLine) best = each;
    }
    if (!best) return NO;
    *line = best->line;
    *column = best->column;
    if (sourceLine) *sourceLine = best->sourceLine;
    return YES;
}

- (BOOL)getSource:(NSString **)source line:(NSUInteger *)line column:(NSUInteger *)column
          forLine:(NSUInteger)scriptLine column:(NSUInteger)scriptColumn {
    const OJMapping *all = _mappings.bytes, *best = NULL;
    NSUInteger count = _mappings.length / sizeof(OJMapping);
    // (in the script's order: lines, then columns)
    NSUInteger low = 0, high = count;
    while (low < high) {
        NSUInteger middle = (low + high) / 2;
        if (all[middle].line < scriptLine) low = middle + 1;
        else high = middle;
    }
    for (NSUInteger i = low; i < count && all[i].line == scriptLine; i++) {
        if (all[i].column <= scriptColumn || !best) best = &all[i];
        if (all[i].column > scriptColumn) break;
    }
    if (!best) return NO;
    *source = _sources[best->source];
    *line = best->sourceLine;
    *column = best->sourceColumn;
    return YES;
}

@end
