# The Objective-J extension's tests (an XCTest bundle; tools-xctest),
# against UDCode's SDK installed: the extension's sources compiled in (its
# resources in this bundle, as in ObjectiveJ.bundle), UDCodeKit linked.
#
#   make            build the bundle
#   make run-tests  build and run it (under xvfb-run where there is no display)
ifeq ($(GNUSTEP_MAKEFILES),)
$(error Set GNUSTEP_MAKEFILES (source GNUstep.sh).)
endif

include $(GNUSTEP_MAKEFILES)/common.make

CC = clang
OBJC = clang

BUNDLE_NAME = ObjectiveJTests
ObjectiveJTests_STANDARD_INSTALL = no

ObjectiveJTests_OBJC_FILES = \
	OJUCommandsTests.m \
	OJUProjectTests.m \
	OJUTests.m \
	../OJUBrowserDebugger.m \
	../OJUBuildSystem.m \
	../OJUCommands.m \
	../OJUExtension.m \
	../OJUNewClassDialog.m \
	../OJUNewProjectDialog.m \
	../OJUTestRunner.m
ObjectiveJTests_RESOURCE_FILES = \
	../Resources/LanguageInfo.plist \
	../Resources/OJUMenu.xib \
	../Resources/OJUNewClass.xib \
	../Resources/OJUNewProject.xib \
	../Resources/highlights-objj.scm \
	../Resources/outline-objj.scm

ObjectiveJTests_INCLUDE_DIRS = -I.. -I../../Source/ObjJKit/include
ObjectiveJTests_LIB_DIRS = -L../../obj
ObjectiveJTests_BUNDLE_LIBS += -lObjJKit -lUDCodeKit -lUDPieceTable -lLSPKit -lXCTest
ObjectiveJTests_NEEDS_GUI = yes

ADDITIONAL_OBJCFLAGS += -fobjc-arc -fblocks -fobjc-runtime=gnustep-2.0 \
	-fconstant-string-class=NSConstantString -fobjc-exceptions -Wall -Wno-unused-parameter

include $(GNUSTEP_MAKEFILES)/bundle.make

XCTEST ?= xctest
TEST_TIMEOUT ?= 600
XVFB = $(if $(DISPLAY),,$(shell command -v xvfb-run >/dev/null 2>&1 && echo xvfb-run -a))

.PHONY: run-tests
run-tests: all
	LD_LIBRARY_PATH="$(CURDIR)/../../obj:$$LD_LIBRARY_PATH" PATH="$(CURDIR)/../../obj:$$PATH" \
	  timeout -s ABRT $(TEST_TIMEOUT) $(XVFB) $(XCTEST) $(BUNDLE_NAME).bundle
