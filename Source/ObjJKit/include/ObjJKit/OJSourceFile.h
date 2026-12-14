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

/// A class's tests, as OJUnit runs them: its instance methods named test…
/// that take nothing.
@property (nonatomic, readonly, copy) NSArray<OJDeclaration *> *testMethods;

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

/// The line (from 1) @a index of the text is on.
- (NSUInteger)lineOfIndex:(NSUInteger)index;

@end

NS_ASSUME_NONNULL_END
