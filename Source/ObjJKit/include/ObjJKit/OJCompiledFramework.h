//
//  OJCompiledFramework.h
//  ObjJKit
//
//  A framework as a project carries it, compiled: Cappuccino's static file
//  (Frameworks/AppKit/Browser.environment/AppKit.sj), which holds each of
//  the framework's files as the compiler wrote it. Read for the files it has
//  and what they declare; a framework that is there as sources is read as
//  any source.
//

#import <Foundation/Foundation.h>
#import <ObjJKit/OJDefines.h>

NS_ASSUME_NONNULL_BEGIN

@class OJDeclaration;

@interface OJCompiledFramework : NSObject

/// The framework in @a folder (…/Frameworks/AppKit); nil: the folder has no
/// static file of its name.
+ (nullable instancetype)frameworkAtPath:(NSString *)folder;
/// One of @a name whose static file's text is @a text.
- (instancetype)initWithName:(NSString *)name staticText:(NSString *)text;
- (instancetype)init NS_UNAVAILABLE;

@property (nonatomic, readonly, copy) NSString *name;
/// Its files, as an @import names them after the framework ("CPView.j").
@property (nonatomic, readonly, copy) NSArray<NSString *> *fileNames;
/// What its files declare: classes, categories and protocols with their
/// members, and typedefs.
@property (nonatomic, readonly, copy) NSArray<OJDeclaration *> *declarations;

@end

NS_ASSUME_NONNULL_END
