//
//  OJUCommands.h
//  Objective-J, the UDCode extension
//
//  A window's Cappuccino commands, the Editor menu's items of the extension
//  (OJUMenu.xib): New Cappuccino Project…, New Objective-J Class….
//

#import <AppKit/AppKit.h>
#import <UDCodeKit/UDCodeKit.h>

NS_ASSUME_NONNULL_BEGIN

@class OJProject;

@interface OJUCommands : NSObject

- (instancetype)initWithWorkbench:(id<UDWorkbench>)workbench;
- (instancetype)init NS_UNAVAILABLE;

@property (nonatomic, strong, nullable) IBOutlet NSMenu *menu;
/// The menu's items, taken out of it: UDCode puts them in its Editor menu.
@property (nonatomic, readonly, copy) NSArray<NSMenuItem *> *menuItems;
/// The window's project, when it is a Cappuccino one.
@property (nonatomic, readonly, nullable) OJProject *project;

- (IBAction)newProject:(nullable id)sender;
- (IBAction)newClass:(nullable id)sender;

@end

NS_ASSUME_NONNULL_END
