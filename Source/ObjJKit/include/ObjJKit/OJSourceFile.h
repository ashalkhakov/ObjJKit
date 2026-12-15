//
//  OJSourceFile.h
//  ObjJKit
//
//  One Objective-J file as the grammar reads it: what it imports and what it
//  declares. Ranges are the text's own (UTF-16, as NSString's).
//

#import <Foundation/Foundation.h>
#import <ObjJKit/OJDefines.h>

NS_ASSUME_NONNULL_BEGIN

@class OJSyntaxTree, OJSourceFile;

typedef NS_ENUM(NSInteger, OJDeclarationKind) {
    OJDeclarationKindClass,             /* @implementation X : Y */
    OJDeclarationKindCategory,          /* @implementation X (C) */
    OJDeclarationKindProtocol,
    OJDeclarationKindMethod,
    OJDeclarationKindInstanceVariable,
    OJDeclarationKindFunction,
    OJDeclarationKindGlobal,            /* a file's var, @global */
    OJDeclarationKindTypedef,
};

@interface OJDeclaration : NSObject
- (instancetype)init NS_UNAVAILABLE;

@property (nonatomic, readonly) OJDeclarationKind kind;
/// Its name; a method's selector ("greet:with:"); a category's class.
@property (nonatomic, readonly, copy) NSString *name;
/// All of it, and its name alone (a method's first selector part).
@property (nonatomic, readonly) NSRange range;
@property (nonatomic, readonly) NSRange nameRange;
@property (nonatomic, readonly, weak, nullable) OJSourceFile *file;
/// A method's or instance variable's class, category or protocol.
@property (nonatomic, readonly, weak, nullable) OJDeclaration *owner;
/// What a class, category or protocol has, in order.
@property (nonatomic, readonly, copy) NSArray<OJDeclaration *> *members;

@property (nonatomic, readonly, copy, nullable) NSString *superclassName;
@property (nonatomic, readonly, copy, nullable) NSString *categoryName;
@property (nonatomic, readonly, copy) NSArray<NSString *> *protocolNames;
/// A method: whether it is the class's (+), its parameters' names, its
/// return type as written; an instance variable's or parameter's type.
@property (nonatomic, readonly, getter=isClassMethod) BOOL classMethod;
@property (nonatomic, readonly, copy) NSArray<NSString *> *parameterNames;
@property (nonatomic, readonly, copy, nullable) NSString *typeName;
/// A method's parameters' types, where they are written (a source's only
/// where every parameter has one).
@property (nonatomic, readonly, copy) NSArray<NSString *> *parameterTypes;
/// One read from a compiled framework: the framework's name ("AppKit") and
/// its file there ("CPView.j"). It has no source: no file, empty ranges.
@property (nonatomic, readonly, copy, nullable) NSString *frameworkName;
@property (nonatomic, readonly, copy, nullable) NSString *frameworkFile;

/// The comment right above it in its source, its markers left out; nil: none.
@property (nonatomic, readonly, copy, nullable) NSString *comment;
/// As it is declared, on one line: "- (void)setFrame:(CGRect)aFrame
/// display:(BOOL)shouldDisplay", "@implementation CPView : CPResponder".
@property (nonatomic, readonly, copy) NSString *signature;
/// What completing it writes: its name; a method's selector with its
/// parameters between the parts ("setFrame:aFrame display:shouldDisplay"),
/// each a snippet's placeholder (@a placeholders: "${1:aFrame}"), from the
/// part numbered @a part on (0: all of it).
- (NSString *)completionFromPart:(NSUInteger)part placeholders:(BOOL)placeholders;

/// A class's tests, as OJUnit runs them: its instance methods named test…
/// that take nothing.
@property (nonatomic, readonly, copy) NSArray<OJDeclaration *> *testMethods;

@end

typedef NS_ENUM(NSInteger, OJUseKind) {
    OJUseKindName,          /* an identifier: a class, a variable, a function */
    OJUseKindSelector,      /* a message sent, a method declared, @selector(…) */
};

/// A name or a selector where the text has it.
@interface OJUse : NSObject
@property (nonatomic, readonly) OJUseKind kind;
/// The identifier, or the whole selector ("setTitle:", "greet:with:").
@property (nonatomic, readonly, copy) NSString *name;
/// Where it is written: an identifier's range; a selector's parts', in
/// order (NSValues of NSRanges).
@property (nonatomic, readonly, copy) NSArray<NSValue *> *ranges;
/// A selector's: whether a message sends it, and then its receiver where
/// that is one name (self, super, a class or a variable); whether it is a
/// method's own, where it is declared.
@property (nonatomic, readonly, getter=isMessage) BOOL message;
@property (nonatomic, readonly, copy, nullable) NSString *receiverName;
@property (nonatomic, readonly, getter=isDeclaration) BOOL declaration;
/// A name's: whether a variable is declared here (var, a parameter).
@property (nonatomic, readonly, getter=isVariableDeclaration) BOOL variableDeclaration;
@end

@interface OJImport : NSObject
/// The file named ("Foundation/CPObject.j"), whether a framework's (<…>),
/// and where the name is, its quotes or brackets left out.
@property (nonatomic, readonly, copy) NSString *name;
@property (nonatomic, readonly, getter=isFramework) BOOL framework;
@property (nonatomic, readonly) NSRange nameRange;
@end

@interface OJSourceFile : NSObject

/// @a text read as the file at @a path (nil: one not saved yet).
- (instancetype)initWithText:(NSString *)text path:(nullable NSString *)path;
/// The file at @a path, read; nil: it cannot be read as UTF-8.
+ (nullable instancetype)sourceFileAtPath:(NSString *)path;
- (instancetype)init NS_UNAVAILABLE;

@property (nonatomic, readonly, copy, nullable) NSString *path;
@property (nonatomic, readonly, copy) NSString *text;
@property (nonatomic, readonly, strong) OJSyntaxTree *tree;
@property (nonatomic, readonly, copy) NSArray<OJImport *> *imports;
/// What it declares at its top, in order; their members are theirs.
@property (nonatomic, readonly, copy) NSArray<OJDeclaration *> *declarations;

/// The class OJUnit runs as this file's tests: the one named as the file
/// (HelloTest.j's HelloTest); nil: it declares none.
@property (nonatomic, readonly, nullable) OJDeclaration *testCase;

/// Every name and selector it has, in the text's order.
@property (nonatomic, readonly, copy) NSArray<OJUse *> *uses;
/// The one @a index is in, or at the end of; nil: none.
- (nullable OJUse *)useAtIndex:(NSUInteger)index;
/// The method @a index is in, else the class, category, protocol or
/// function; nil: it is in none.
- (nullable OJDeclaration *)declarationAtIndex:(NSUInteger)index;
/// The class or category @a index is in, in a method of it or not; nil: it
/// is in none.
- (nullable OJDeclaration *)classAtIndex:(NSUInteger)index;
/// The variables of the method or function @a index is in: the names of
/// its parameters and of what it declares (var).
- (NSArray<NSString *> *)variablesAtIndex:(NSUInteger)index;

/// The line (from 1) @a index of the text is on, and how far into it (in
/// UTF-16 units, from 0).
- (NSUInteger)lineOfIndex:(NSUInteger)index;
- (NSUInteger)columnOfIndex:(NSUInteger)index;

@end

NS_ASSUME_NONNULL_END
