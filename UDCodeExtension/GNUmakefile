# UDCode's Objective-J extension (docs/UDCODE.md): ObjectiveJ.bundle. Built
# against UDCode's SDK (its udcodekit archive, .github/pins.env's
# UDCODEKIT_VERSION) installed on the same GNUstep stack as UDCode's; the top
# GNUmakefile builds it only where that SDK is. Scripts/udcx.sh packages it,
# its library inside it.
ifeq ($(GNUSTEP_MAKEFILES),)
$(error Set GNUSTEP_MAKEFILES (source GNUstep.sh).)
endif

include $(GNUSTEP_MAKEFILES)/common.make

CC = clang
OBJC = clang

BUNDLE_NAME = ObjectiveJ
BUNDLE_EXTENSION = .bundle
ObjectiveJ_PRINCIPAL_CLASS = OJUExtension
ObjectiveJ_NEEDS_GUI = yes
ObjectiveJ_STANDARD_INSTALL = no

ObjectiveJ_OBJC_FILES = \
	OJUBrowserDebugger.m \
	OJUBuildSystem.m \
	OJUCommands.m \
	OJUExtension.m \
	OJUNewClassDialog.m \
	OJUNewProjectDialog.m \
	OJUTestRunner.m
ObjectiveJ_RESOURCE_FILES = \
	Resources/LanguageInfo.plist \
	Resources/OJUMenu.xib \
	Resources/OJUNewClass.xib \
	Resources/OJUNewProject.xib \
	Resources/highlights-objj.scm \
	Resources/outline-objj.scm

ObjectiveJ_INCLUDE_DIRS = -I. -I../Source/ObjJKit/include
ObjectiveJ_LIB_DIRS = -L../obj
# Its own library, which the package puts beside its binary: found from
# where the binary is. UDCode's own (UDCodeKit, GNUstep's) are the running
# UDCode's: on Linux left for it, as UDCode's own plug-ins leave them; a
# Windows DLL is linked against all it uses.
ObjectiveJ_BUNDLE_LIBS += -lObjJKit
ifneq ($(filter mingw% windows%,$(GNUSTEP_TARGET_OS)),)
ObjectiveJ_BUNDLE_LIBS += -lUDCodeKit -lUDPieceTable -lLSPKit -lgnustep-gui -lgnustep-base -lobjc
else
ObjectiveJ_LDFLAGS += -Wl,-rpath,'$$ORIGIN'
endif

ADDITIONAL_OBJCFLAGS += -fobjc-arc -fblocks -fobjc-runtime=gnustep-2.0 \
	-fconstant-string-class=NSConstantString -fobjc-exceptions -Wall -Wno-unused-parameter

include $(GNUSTEP_MAKEFILES)/bundle.make

# The language server and the debug adapter it starts, beside its binary,
# where -pathForAuxiliaryExecutable: finds them.
OJU_TOOLS = ../Source/objj-lsp/$(GNUSTEP_OBJ_DIR_NAME)/objj-lsp$(EXEEXT) \
	../Source/objj-dap/$(GNUSTEP_OBJ_DIR_NAME)/objj-dap$(EXEEXT)
after-all::
	@for t in $(OJU_TOOLS); do [ -f $$t ] && cp $$t $(GNUSTEP_BUILD_DIR)/$(BUNDLE_NAME)$(BUNDLE_EXTENSION)/ || true; done
