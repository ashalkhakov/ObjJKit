//
//  OJTemplate.h
//  ObjJKit
//
//  What a new project or a new class starts as: a toolchain's project
//  template (capp gen's Application), or a class's first text.
//

#import <Foundation/Foundation.h>
#import <ObjJKit/OJDefines.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, OJTemplateKind) {
    OJTemplateKindProject,
    OJTemplateKindClass,
};

@interface OJTemplate : NSObject

/// A toolchain's project template, as its tool names it ("NibApplication").
+ (instancetype)projectTemplateNamed:(NSString *)name;
/// The classes a file can start as: a class, a view, a view controller, a
/// window controller, a test case.
+ (NSArray<OJTemplate *> *)classTemplates;

@property (nonatomic, readonly) OJTemplateKind kind;
/// A project's: its tool's name for it. A class's: what it is called.
@property (nonatomic, readonly, copy) NSString *name;
/// What it makes, in a sentence.
@property (nonatomic, readonly, copy) NSString *summary;

// A project's:
/// What keeps @a name from being its project's (its folder's) name; nil:
/// nothing does.
- (nullable NSString *)problemWithProjectName:(NSString *)name;

// A class's:
/// What its class is a subclass of, unless another is asked for.
@property (nonatomic, readonly, copy, nullable) NSString *superclassName;
/// Whether it is a test case, a file of the project's tests.
@property (nonatomic, readonly, getter=isTestCase) BOOL testCase;
/// What keeps @a name from being its class's name; nil: nothing does.
- (nullable NSString *)problemWithClassName:(NSString *)name;
/// What keeps @a name from being its superclass's name; nil: nothing does
/// (an empty one neither: the class is then a subclass of its own).
- (nullable NSString *)problemWithSuperclassName:(NSString *)name;
/// The file's text for the class @a name, a subclass of @a superclassName
/// (nil: its own), which @a import brings in (`"Base.j"`; nil: its
/// frameworks do).
- (NSString *)textForClassNamed:(NSString *)name superclassName:(nullable NSString *)superclassName
                         import:(nullable NSString *)import;

@end

NS_ASSUME_NONNULL_END
