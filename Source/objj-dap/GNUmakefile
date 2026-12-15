# objj-dap, the debug adapter of a Cappuccino application in a browser: on
# ObjJKit's library (built first, the top GNUmakefile) and LSPServerKit
# (.github/pins.env's LSPSERVERKIT_VERSION, installed). It ships in UDCode's extension, beside
# its binary (UDCodeExtension/GNUmakefile copies it there), not on its own.
ifeq ($(GNUSTEP_MAKEFILES),)
$(error Set GNUSTEP_MAKEFILES (source GNUstep.sh).)
endif

include $(GNUSTEP_MAKEFILES)/common.make

CC = clang
OBJC = clang

TOOL_NAME = objj-dap
STANDARD_INSTALL = no

objj-dap_OBJC_FILES = \
	main.m \
	OJBrowser.m \
	OJDebugAdapter.m \
	OJSourceFiles.m \
	OJSourceMap.m \
	OJWebSocket.m

objj-dap_INCLUDE_DIRS = -I. -I../ObjJKit/include
objj-dap_LIB_DIRS = -L../../obj
objj-dap_TOOL_LIBS += -lObjJKit -lLSPServerKit -ldispatch
ifneq ($(filter mingw% windows%,$(GNUSTEP_TARGET_OS)),)
objj-dap_TOOL_LIBS += -lws2_32
endif
ifeq ($(filter mingw% windows%,$(GNUSTEP_TARGET_OS)),)
objj-dap_LDFLAGS += -Wl,-rpath,'$$ORIGIN'
endif

ADDITIONAL_OBJCFLAGS += -fobjc-arc -fblocks -fobjc-runtime=gnustep-2.0 \
	-fconstant-string-class=NSConstantString -fobjc-exceptions -Wall -Wno-unused-parameter

include $(GNUSTEP_MAKEFILES)/tool.make
