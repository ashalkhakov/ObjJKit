//
//  OJDeclarationPrivate.h
//  ObjJKit
//
//  How what reads declarations (a source file, a compiled framework) makes them.
//

#import "OJSourceFile.h"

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
@property (nonatomic, copy) NSArray<NSString *> *parameterTypes;
@property (nonatomic, copy) NSString *frameworkName;
@property (nonatomic, copy) NSString *frameworkFile;
@property (nonatomic, copy) NSString *comment;

- (instancetype)initWithKind:(OJDeclarationKind)kind name:(NSString *)name range:(NSRange)range nameRange:(NSRange)nameRange;
@end

