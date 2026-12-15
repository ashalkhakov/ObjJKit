//
//  OJCompletion.m
//  objj-lsp
//
//  The text before the position says what is being typed: while a line is
//  being written its tree is not yet the one it will be.
//

#import "OJCompletion.h"

static const NSUInteger OJMostItems = 400;

static BOOL OJIsNameCharacter(unichar c) {
    return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '_' || c == '$';
}

@implementation OJCompletion {
    OJWorkspace *_workspace;
}

- (instancetype)initWithWorkspace:(OJWorkspace *)workspace {
    if ((self = [super init])) _workspace = workspace;
    return self;
}

- (NSDictionary *)itemLabelled:(NSString *)label kind:(NSInteger)kind detail:(NSString *)detail insert:(NSString *)insert snippet:(BOOL)snippet {
    NSMutableDictionary *item = [@{ @"label": label, @"kind": @(kind) } mutableCopy];
    if (detail.length) item[@"detail"] = detail;
    if (insert && ![insert isEqualToString:label]) item[@"insertText"] = insert;
    if (snippet) item[@"insertTextFormat"] = @2;
    return item;
}

// MARK: @import

/// The files an @import can name, where the line before @a index is one's start; nil: it is none.
- (NSArray<NSDictionary *> *)importsBefore:(NSString *)line inFile:(OJSourceFile *)file {
    NSString *trimmed = [line stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    if (![trimmed hasPrefix:@"@import"]) return nil;
    NSString *rest = [[trimmed substringFromIndex:7] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    NSMutableArray<NSDictionary *> *items = [NSMutableArray array];
    if ([rest hasPrefix:@"<"]) {
        NSString *typed = [rest substringFromIndex:1];
        NSRange slash = [typed rangeOfString:@"/"];
        if (slash.location == NSNotFound) {
            for (NSString *framework in _workspace.index.frameworkNames) {
                [items addObject:[self itemLabelled:framework kind:9 detail:nil insert:[framework stringByAppendingString:@"/"] snippet:NO]];
            }
        } else {
            NSString *framework = [typed substringToIndex:slash.location];
            for (NSString *name in [_workspace.index filesOfFramework:framework]) {
                [items addObject:[self itemLabelled:name kind:17 detail:framework insert:nil snippet:NO]];
            }
        }
        return items;
    }
    if ([rest hasPrefix:@"\""]) {
        // the project's files, as this file names them
        NSString *folder = file.path.stringByDeletingLastPathComponent;
        for (NSString *path in _workspace.index.paths) {
            if ([path isEqualToString:file.path]) continue;
            NSArray<NSString *> *from = folder.pathComponents, *to = path.pathComponents;
            NSUInteger shared = 0;
            while (shared < from.count && shared < to.count - 1 && [from[shared] isEqualToString:to[shared]]) shared++;
            NSMutableArray<NSString *> *parts = [NSMutableArray array];
            for (NSUInteger i = shared; i < from.count; i++) [parts addObject:@".."];
            [parts addObjectsFromArray:[to subarrayWithRange:NSMakeRange(shared, to.count - shared)]];
            [items addObject:[self itemLabelled:[parts componentsJoinedByString:@"/"] kind:17 detail:nil insert:nil snippet:NO]];
        }
        return items;
    }
    return nil;
}

// MARK: A message

/// Where the message being written before @a index opens: its "[", with
/// brackets, parentheses and strings between passed over; NSNotFound: none.
- (NSUInteger)openBracketBefore:(NSUInteger)index inText:(NSString *)text {
    NSInteger square = 0, round = 0, curly = 0;
    NSUInteger at = index, floor = index > 4000 ? index - 4000 : 0;
    while (at > floor) {
        unichar c = [text characterAtIndex:--at];
        if (c == '"' || c == '\'') {
            // a string, back to where it opens
            while (at > floor && [text characterAtIndex:at - 1] != c) at--;
            if (at > floor) at--;
        } else if (c == ']') square++;
        else if (c == ')') round++;
        else if (c == '}') curly++;
        else if (c == '(') {
            if (round == 0) return NSNotFound;
            round--;
        } else if (c == '{') {
            if (curly == 0) return NSNotFound;
            curly--;
        } else if (c == ';' && square == 0 && round == 0 && curly == 0) {
            return NSNotFound;
        } else if (c == '[') {
            if (square == 0) return round == 0 && curly == 0 ? at : NSNotFound;
            square--;
        }
    }
    return NSNotFound;
}

/// A message's methods, where the text before @a index is one being
/// written ("[receiver setFr", "[view setFrame:r disp"); nil: it is none.
- (NSArray<NSDictionary *> *)messagesAtIndex:(NSUInteger)index inFile:(OJSourceFile *)file {
    NSString *text = file.text;
    NSUInteger open = [self openBracketBefore:index inText:text];
    if (open == NSNotFound) return nil;
    NSUInteger at = open + 1;
    while (at < index && [[NSCharacterSet whitespaceAndNewlineCharacterSet] characterIsMember:[text characterAtIndex:at]]) at++;
    // the receiver: a name, or what brackets or parentheses hold
    NSString *receiver = nil;
    NSUInteger afterReceiver = at;
    if (at < index && OJIsNameCharacter([text characterAtIndex:at])) {
        while (afterReceiver < index && OJIsNameCharacter([text characterAtIndex:afterReceiver])) afterReceiver++;
        receiver = [text substringWithRange:NSMakeRange(at, afterReceiver - at)];
        // name.property, name(…), name[…]: what it gives is no name's
        while (afterReceiver < index) {
            unichar c = [text characterAtIndex:afterReceiver];
            if (c != '.' && c != '(' && c != '[') break;
            receiver = nil;
            NSInteger depth = 0;
            do {
                c = [text characterAtIndex:afterReceiver++];
                if (c == '(' || c == '[') depth++;
                else if (c == ')' || c == ']') depth--;
            } while (afterReceiver < index && (depth > 0 || OJIsNameCharacter([text characterAtIndex:afterReceiver]) || [text characterAtIndex:afterReceiver] == '.'));
        }
    } else if (at < index && ([text characterAtIndex:at] == '[' || [text characterAtIndex:at] == '(' || [text characterAtIndex:at] == '@')) {
        NSInteger depth = 0;
        do {
            unichar c = [text characterAtIndex:afterReceiver++];
            if (c == '(' || c == '[' || c == '{') depth++;
            else if (c == ')' || c == ']' || c == '}') depth--;
        } while (afterReceiver < index && depth > 0);
    } else {
        return nil;
    }
    // something is between the receiver and what is typed: a space at least
    if (afterReceiver >= index || !([[NSCharacterSet whitespaceAndNewlineCharacterSet] characterIsMember:[text characterAtIndex:afterReceiver]])) {
        return nil;
    }
    // the parts already written (each "name:" outside any bracket), and the word being typed
    NSMutableString *written = [NSMutableString string];
    NSUInteger wordStart = index;
    while (wordStart > afterReceiver && OJIsNameCharacter([text characterAtIndex:wordStart - 1])) wordStart--;
    NSString *typed = [text substringWithRange:NSMakeRange(wordStart, index - wordStart)];
    NSInteger depth = 0;
    NSUInteger parts = 0;
    for (NSUInteger i = afterReceiver; i < wordStart; i++) {
        unichar c = [text characterAtIndex:i];
        if (c == '(' || c == '[' || c == '{') depth++;
        else if (c == ')' || c == ']' || c == '}') depth--;
        else if (c == '"' || c == '\'') {
            i++;
            while (i < wordStart && [text characterAtIndex:i] != c) i++;
        } else if (c == ':' && depth == 0) {
            NSUInteger start = i;
            while (start > afterReceiver && OJIsNameCharacter([text characterAtIndex:start - 1])) start--;
            // "a ? b : c" has a colon too: a part's name touches its colon
            if (start == i && parts) continue;
            [written appendFormat:@"%@:", [text substringWithRange:NSMakeRange(start, i - start)]];
            parts++;
        }
    }
    // a part written and no space after its argument yet: the argument is being typed, not a part
    if (parts && wordStart > 0 && [text characterAtIndex:wordStart - 1] == ':') return nil;

    OJSourceIndex *all = _workspace.index;
    BOOL classSide = NO;
    NSString *class = receiver ? [all classOfReceiver:receiver inFile:file atIndex:index classSide:&classSide] : nil;
    NSMutableArray<OJDeclaration *> *methods = [NSMutableArray array];
    if (class) {
        for (OJDeclaration *member in [all membersOfClassNamed:class inherited:YES]) {
            if (member.kind == OJDeclarationKindMethod && member.classMethod == classSide) [methods addObject:member];
        }
    } else {
        // a receiver nothing says the class of: every class's methods, once each
        NSMutableSet<NSString *> *seen = [NSMutableSet set];
        for (OJDeclaration *declaration in all.declarations) {
            for (OJDeclaration *member in declaration.members) {
                if (member.kind != OJDeclarationKindMethod || member.classMethod || [seen containsObject:member.name]) continue;
                [seen addObject:member.name];
                [methods addObject:member];
            }
        }
    }
    NSString *prefix = [written stringByAppendingString:typed];
    NSMutableArray<NSDictionary *> *items = [NSMutableArray array];
    for (OJDeclaration *method in methods) {
        if (items.count >= OJMostItems) break;
        if (prefix.length && ![method.name hasPrefix:prefix]) continue;
        // of one whose first parts are written, the parts that are left
        if (parts && ![method.name hasSuffix:@":"]) continue;
        OJDeclaration *owner = method.owner;
        NSString *detail = [NSString stringWithFormat:@"%@ %@", method.typeName ?: @"id", owner.name ?: @""];
        [items addObject:[self itemLabelled:method.name kind:2 detail:detail
                                     insert:[method completionFromPart:parts placeholders:_snippets]
                                    snippet:_snippets && [method.name hasSuffix:@":"]]];
    }
    return items;
}

// MARK: A name

- (NSArray<NSDictionary *> *)namesAtIndex:(NSUInteger)index inFile:(OJSourceFile *)file {
    NSString *text = file.text;
    NSUInteger start = index;
    while (start > 0 && OJIsNameCharacter([text characterAtIndex:start - 1])) start--;
    NSString *typed = [text substringWithRange:NSMakeRange(start, index - start)];
    // after a dot it is a JavaScript property, which nothing here knows
    if (!typed.length || (start > 0 && [text characterAtIndex:start - 1] == '.')) return @[];
    NSMutableArray<NSDictionary *> *items = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (NSString *variable in [file variablesAtIndex:index]) {
        if (![variable hasPrefix:typed] || [variable isEqualToString:typed] || [seen containsObject:variable]) continue;
        [seen addObject:variable];
        [items addObject:[self itemLabelled:variable kind:6 detail:nil insert:nil snippet:NO]];
    }
    OJSourceIndex *all = _workspace.index;
    OJDeclaration *class = [file classAtIndex:index];
    if (class) {
        for (OJDeclaration *member in [all membersOfClassNamed:class.name inherited:YES]) {
            if (member.kind != OJDeclarationKindInstanceVariable || ![member.name hasPrefix:typed] || [seen containsObject:member.name]) continue;
            [seen addObject:member.name];
            [items addObject:[self itemLabelled:member.name kind:5 detail:member.typeName insert:nil snippet:NO]];
        }
    }
    for (OJDeclaration *declaration in all.declarations) {
        if (items.count >= OJMostItems) break;
        if (declaration.kind == OJDeclarationKindCategory || ![declaration.name hasPrefix:typed] || [seen containsObject:declaration.name]) continue;
        [seen addObject:declaration.name];
        NSInteger kind = declaration.kind == OJDeclarationKindFunction ? 3 : declaration.kind == OJDeclarationKindGlobal ? 6
                       : declaration.kind == OJDeclarationKindProtocol ? 8 : 7;
        [items addObject:[self itemLabelled:declaration.name kind:kind detail:declaration.frameworkName insert:nil snippet:NO]];
    }
    return items;
}

- (NSArray<NSDictionary *> *)itemsAtIndex:(NSUInteger)index inFile:(OJSourceFile *)file {
    NSString *text = file.text;
    if (index > text.length) return @[];
    NSRange lineStart = [text rangeOfString:@"\n" options:NSBackwardsSearch range:NSMakeRange(0, index)];
    NSUInteger from = lineStart.location == NSNotFound ? 0 : NSMaxRange(lineStart);
    NSArray<NSDictionary *> *items = [self importsBefore:[text substringWithRange:NSMakeRange(from, index - from)] inFile:file];
    if (!items) items = [self messagesAtIndex:index inFile:file];
    if (!items) items = [self namesAtIndex:index inFile:file];
    return items;
}

@end
