# ObjJKit on GNUstep (Linux, Windows): make, make check, make install.
# Requires clang + libobjc2 (the modern runtime); GCC's libobjc will not do.
#
#   . /usr/share/GNUstep/Makefiles/GNUstep.sh
#   make
#   make check
#   make install
#
# Apple's platforms: Makefile.apple.

ifeq ($(GNUSTEP_MAKEFILES),)
$(error Set GNUSTEP_MAKEFILES (source GNUstep.sh).)
endif

include $(GNUSTEP_MAKEFILES)/common.make

CC = clang
OBJC = clang

ifeq ($(findstring gcc,$(CC)),gcc)
$(error ObjJKit requires clang + libobjc2. GCC's libobjc is the old fragile runtime.)
endif

LIBRARY_NAME = ObjJKit

# Windows: a DLL exports what it marks; the library's constants and
# functions are marked by OBJJKIT_EXPORT (OJDefines.h).
ifneq ($(filter mingw% windows%,$(GNUSTEP_TARGET_OS)),)
ObjJKit_CPPFLAGS += "-DOBJJKIT_EXPORT=__declspec(dllexport) extern"
ObjJKit_LIBRARIES_DEPEND_UPON += -lws2_32
endif

ObjJKit_NEEDS_GUI = no
ObjJKit_OBJC_FILES = \
	Source/ObjJKit/OJCompiledFramework.m \
	Source/ObjJKit/OJParser.m \
	Source/ObjJKit/OJProject.m \
	Source/ObjJKit/OJSourceFile.m \
	Source/ObjJKit/OJSourceIndex.m \
	Source/ObjJKit/OJTemplate.m \
	Source/ObjJKit/OJToolOutput.m \
	Source/ObjJKit/OJToolchain.m

# The tree-sitter runtime (ThirdParty/tree-sitter, MIT) and the Objective-J
# grammar (ThirdParty/tree-sitter-objj, MIT; Scripts/update-grammar.sh
# generates its parser): built into the library. The runtime's symbols are
# not exported: UDCode has a runtime of its own in the same process.
ObjJKit_C_FILES = \
	ThirdParty/tree-sitter/lib/src/lib.c \
	ThirdParty/tree-sitter-objj/src/parser.c \
	ThirdParty/tree-sitter-objj/src/scanner.c

ObjJKit_HEADER_FILES = \
	OJCompiledFramework.h \
	OJDefines.h \
	OJParser.h \
	OJProject.h \
	OJSourceFile.h \
	OJSourceIndex.h \
	OJTemplate.h \
	OJToolOutput.h \
	OJToolchain.h \
	ObjJKit.h

ObjJKit_HEADER_FILES_DIR = Source/ObjJKit/include/ObjJKit
ObjJKit_HEADER_FILES_INSTALL_DIR = ObjJKit
ObjJKit_INCLUDE_DIRS = -ISource/ObjJKit/include -ISource/ObjJKit/include/ObjJKit -ISource/ObjJKit \
	-IThirdParty/tree-sitter/lib/include -IThirdParty/tree-sitter/lib/src -IThirdParty/tree-sitter-objj/src
ObjJKit_OBJCFLAGS += -fobjc-arc -fblocks -fobjc-runtime=gnustep-2.0 \
	-fconstant-string-class=NSConstantString -fobjc-exceptions -Wall -Wno-unused-parameter
ObjJKit_CFLAGS += -std=gnu11 -fvisibility=hidden -DTREE_SITTER_HIDE_SYMBOLS -DTREE_SITTER_HIDDEN_SYMBOLS -w
ObjJKit_LIBRARIES_DEPEND_UPON += $(FND_LIBS) $(OBJC_LIBS)

-include GNUmakefile.preamble
include $(GNUSTEP_MAKEFILES)/library.make
-include GNUmakefile.postamble

# UDCode's Objective-J extension (UDCodeExtension/, docs/UDCODE.md), where
# UDCode's SDK is installed (.github/pins.env's UDCODEKIT_VERSION): built,
# not installed; Scripts/udcx.sh packages it.
OJ_UDCODE = $(if $(wildcard $(GNUSTEP_LOCAL_HEADERS)/UDCodeKit/UDExtension.h $(GNUSTEP_SYSTEM_HEADERS)/UDCodeKit/UDExtension.h),UDCodeExtension)

# The tools (Source/objj-lsp, Source/objj-dap), on LSPServerKit (.github/pins.env's
# LSPSERVERKIT_VERSION), where it is installed: built before the extension,
# which carries them.
OJ_TOOLS = $(if $(wildcard $(GNUSTEP_LOCAL_HEADERS)/LSPServerKit/LSPServerKit.h $(GNUSTEP_SYSTEM_HEADERS)/LSPServerKit/LSPServerKit.h),Source/objj-lsp)

after-all::
	$(if $(OJ_TOOLS),$(MAKE) -C Source/objj-lsp)
	$(if $(OJ_TOOLS),$(MAKE) -C Source/objj-dap)
	$(if $(OJ_UDCODE),$(MAKE) -C UDCodeExtension)

# make check: the tests (Tests/), an XCTest bundle, against the library as
# built here; the extension's (UDCodeExtension/Tests), where it is built.
check::
	$(MAKE) -C Tests run-tests
	$(if $(OJ_UDCODE),$(MAKE) -C UDCodeExtension/Tests run-tests)

after-clean::
	$(MAKE) -C Tests clean
	$(if $(OJ_TOOLS),$(MAKE) -C Source/objj-lsp clean)
	$(if $(OJ_TOOLS),$(MAKE) -C Source/objj-dap clean)
	$(if $(OJ_UDCODE),$(MAKE) -C UDCodeExtension clean)
	$(if $(OJ_UDCODE),$(MAKE) -C UDCodeExtension/Tests clean)
