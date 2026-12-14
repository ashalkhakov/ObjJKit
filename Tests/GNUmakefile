# ObjJKit's tests: an XCTest bundle (GNUstep's tools-xctest).
#
#   make -C Tests run-tests
#   # or from the root: make check

ifeq ($(GNUSTEP_MAKEFILES),)
$(error Set GNUSTEP_MAKEFILES (source GNUstep.sh).)
endif

include $(GNUSTEP_MAKEFILES)/common.make

CC = clang
OBJC = clang

BUNDLE_NAME = ObjJKitTests
ObjJKitTests_NEEDS_GUI = no
ObjJKitTests_OBJC_FILES = \
	OJCompiledFrameworkTests.m \
	OJParserTests.m \
	OJProjectTests.m \
	OJQueriesTests.m \
	OJSourceFileTests.m \
	OJSourceIndexTests.m \
	OJTemplateTests.m \
	OJToolOutputTests.m \
	OJToolchainTests.m \
	OJDebugAdapterTests.m \
	OJLanguageServerTests.m \
	../Source/objj-dap/OJBrowser.m \
	../Source/objj-dap/OJDebugAdapter.m \
	../Source/objj-dap/OJSourceFiles.m \
	../Source/objj-dap/OJSourceMap.m \
	../Source/objj-dap/OJWebSocket.m \
	../Source/objj-lsp/OJCompletion.m \
	../Source/objj-lsp/OJLanguageServer.m \
	../Source/objj-lsp/OJNavigation.m \
	../Source/objj-lsp/OJRenaming.m \
	../Source/objj-lsp/OJWorkspace.m

# The mode's queries, the extension's: tested here, where the parser is.
ObjJKitTests_RESOURCE_FILES = \
	Fixtures \
	../UDCodeExtension/Resources/highlights-objj.scm \
	../UDCodeExtension/Resources/outline-objj.scm
ObjJKitTests_INCLUDE_DIRS = -I../Source/ObjJKit/include -I. -I../Source/objj-lsp -I../Source/objj-dap
ObjJKitTests_LIB_DIRS = -L../obj
ObjJKitTests_OBJC_LIBS += -lObjJKit -lLSPServerKit -lXCTest -ldispatch
ifneq ($(filter mingw% windows%,$(GNUSTEP_TARGET_OS)),)
ObjJKitTests_OBJC_LIBS += -lws2_32
endif

ADDITIONAL_OBJCFLAGS += -fobjc-arc -fblocks -fobjc-runtime=gnustep-2.0 \
	-fconstant-string-class=NSConstantString -fobjc-exceptions -Wall -Wno-unused-parameter

XCTEST ?= xctest

.PHONY: run-tests
run-tests: all
	LD_LIBRARY_PATH="$(CURDIR)/../obj$${LD_LIBRARY_PATH:+:$$LD_LIBRARY_PATH}" \
	PATH="$(CURDIR)/../obj:$$PATH" $(XCTEST) "$(BUNDLE_NAME).bundle"

-include GNUmakefile.preamble
include $(GNUSTEP_MAKEFILES)/bundle.make
-include GNUmakefile.postamble
