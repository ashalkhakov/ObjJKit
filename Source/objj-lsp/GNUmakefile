# objj-lsp, Objective-J's language server: on ObjJKit's library (built
# first, the top GNUmakefile) and LSPServerKit (.github/pins.env's
# LSPSERVERKIT_VERSION, installed). It ships in UDCode's extension, beside
# its binary (UDCodeExtension/GNUmakefile copies it there), not on its own.
ifeq ($(GNUSTEP_MAKEFILES),)
$(error Set GNUSTEP_MAKEFILES (source GNUstep.sh).)
endif

include $(GNUSTEP_MAKEFILES)/common.make

CC = clang
OBJC = clang

TOOL_NAME = objj-lsp
STANDARD_INSTALL = no

objj-lsp_OBJC_FILES = \
	main.m \
	OJCompletion.m \
	OJLanguageServer.m \
	OJNavigation.m \
	OJRenaming.m \
	OJWorkspace.m

objj-lsp_INCLUDE_DIRS = -I. -I../ObjJKit/include
objj-lsp_LIB_DIRS = -L../../obj
objj-lsp_TOOL_LIBS += -lObjJKit -lLSPServerKit
ifeq ($(filter mingw% windows%,$(GNUSTEP_TARGET_OS)),)
objj-lsp_LDFLAGS += -Wl,-rpath,'$$ORIGIN'
endif

ADDITIONAL_OBJCFLAGS += -fobjc-arc -fblocks -fobjc-runtime=gnustep-2.0 \
	-fconstant-string-class=NSConstantString -fobjc-exceptions -Wall -Wno-unused-parameter

include $(GNUSTEP_MAKEFILES)/tool.make
