#!/usr/bin/env python3
"""Write ObjJKit.xcodeproj from the same source lists the GNUmakefiles use.

    python3 .tools/genxcodeproj.py

Regenerate after adding a source file rather than editing project.pbxproj by
hand; object ids are derived from names, so the output is stable and diffs
stay small. GNUstep does not read any of this -- it builds with make.
"""
import hashlib
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def oid(*parts):
    return hashlib.md5("/".join(parts).encode()).hexdigest()[:24].upper()


def make_list(path, var):
    text = open(os.path.join(ROOT, path)).read().replace("\\\n", " ")
    m = re.search(r"^%s\s*\+?=\s*(.*)$" % re.escape(var), text, re.M)
    return m.group(1).split()


SOURCES = make_list("GNUmakefile", "ObjJKit_OBJC_FILES")      # Source/ObjJKit/X.m
C_SOURCES = make_list("GNUmakefile", "ObjJKit_C_FILES")       # ThirdParty/...
HEADERS = make_list("GNUmakefile", "ObjJKit_HEADER_FILES")    # X.h
TESTS = make_list("Tests/GNUmakefile", "ObjJKitTests_OBJC_FILES")  # X.m
TEST_RESOURCES = make_list("Tests/GNUmakefile", "ObjJKitTests_RESOURCE_FILES")  # Fixtures, ../UDCodeExtension/Resources/X.scm
# UDCode's Objective-J extension: its sources and resources, and its tests'
# own sources (the rest are the extension's).
# objj-lsp, the language server: its sources; all but its main are the
# tests' too.
LSP_SOURCES = make_list("Source/objj-lsp/GNUmakefile", "objj-lsp_OBJC_FILES")  # X.m
# objj-dap, the debug adapter: the same.
DAP_SOURCES = make_list("Source/objj-dap/GNUmakefile", "objj-dap_OBJC_FILES")  # X.m
EXT_SOURCES = make_list("UDCodeExtension/GNUmakefile", "ObjectiveJ_OBJC_FILES")  # X.m
EXT_RESOURCES = make_list("UDCodeExtension/GNUmakefile", "ObjectiveJ_RESOURCE_FILES")  # Resources/X
EXT_TESTS = [t for t in make_list("UDCodeExtension/Tests/GNUmakefile", "ObjectiveJTests_OBJC_FILES") if not t.startswith("../")]
# The C sources' flags, as the GNUmakefile gives them: tree-sitter's and the
# generated parser's own warnings left alone, their symbols not exported.
C_FLAGS = "-fvisibility=hidden -DTREE_SITTER_HIDE_SYMBOLS -DTREE_SITTER_HIDDEN_SYMBOLS -w"

objects = {}
project_id = oid("project")
CONFIGS = ["Common.xcconfig", "Debug.xcconfig", "Release.xcconfig"]


def add(ident, comment, fields):
    objects[ident] = (comment, fields)
    return ident


def q(s):
    if re.match(r"^[A-Za-z0-9_./$]+$", s):
        return s
    return '"%s"' % s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")


def ftype(name):
    return {".m": "sourcecode.c.objc", ".c": "sourcecode.c.c", ".h": "sourcecode.c.h",
            ".xcconfig": "text.xcconfig", ".py": "text.script.python", ".yaml": "text.yaml",
            ".make": "sourcecode.make", ".xib": "file.xib", ".scm": "text", ".j": "text", ".plist": "text.plist.xml", ".json": "text.json"}.get(os.path.splitext(name)[1], "text")


def fileref(path, name, kind):
    return add(oid("ref", path), name, [
        ("isa", "PBXFileReference"),
        ("lastKnownFileType", kind),
        ("name", q(name)),
        ("path", q(path)),
        ("sourceTree", '"<group>"'),
    ])


def folderref(path, name):
    return add(oid("ref", path), name, [
        ("isa", "PBXFileReference"),
        ("lastKnownFileType", "folder"),
        ("name", q(name)),
        ("path", q(path)),
        ("sourceTree", '"<group>"'),
    ])


def product(name, ext, kind):
    return add(oid("product", name), name + ext, [
        ("isa", "PBXFileReference"),
        ("explicitFileType", kind),
        ("includeInIndex", "0"),
        ("path", q(name + ext)),
        ("sourceTree", "BUILT_PRODUCTS_DIR"),
    ])


def buildfile(target, ref, comment, settings=None):
    fields = [("isa", "PBXBuildFile"), ("fileRef", "%s /* %s */" % (ref, comment))]
    if settings:
        fields.append(("settings", settings))
    return add(oid("build", target, ref), comment, fields)


def names(ids):
    return ["%s /* %s */" % (i, objects[i][0]) for i in ids]


def phase(isa, target, name, files):
    return add(oid("phase", target, isa), name, [
        ("isa", isa),
        ("buildActionMask", "2147483647"),
        ("files", names(files)),
        ("runOnlyForDeploymentPostprocessing", "0"),
    ])


def group(key, name, children, path=None):
    fields = [("isa", "PBXGroup"), ("children", names(children))]
    if name:
        fields.append(("name", q(name)))
    if path:
        fields.append(("path", q(path)))
    fields.append(("sourceTree", '"<group>"'))
    return add(oid("group", key), name or "", fields)


cfg_refs = {c: fileref("Xcode/Configs/" + c, c, "text.xcconfig") for c in CONFIGS}

# ---------------------------------------------------------------- files
src_refs = [fileref(p, os.path.basename(p), ftype(p)) for p in SOURCES]
c_refs = [fileref(p, "/".join(p.split("/")[1:]), ftype(p)) for p in C_SOURCES]
header_refs = [fileref("Source/ObjJKit/include/ObjJKit/" + h, h, ftype(h)) for h in HEADERS]
private_headers = sorted(p for p in os.listdir(os.path.join(ROOT, "Source/ObjJKit")) if p.endswith(".h"))
private_refs = [fileref("Source/ObjJKit/" + h, h, ftype(h)) for h in private_headers]
test_refs = [fileref("Tests/" + t, t, ftype(t)) for t in TESTS if not t.startswith("../")]
lsp_refs = [fileref("Source/objj-lsp/" + t, t, ftype(t)) for t in LSP_SOURCES]
lsp_headers = [fileref("Source/objj-lsp/" + h, h, ftype(h))
               for h in sorted(p for p in os.listdir(os.path.join(ROOT, "Source/objj-lsp")) if p.endswith(".h"))]
dap_refs = [fileref("Source/objj-dap/" + t, t, ftype(t)) for t in DAP_SOURCES]
dap_headers = [fileref("Source/objj-dap/" + h, h, ftype(h))
               for h in sorted(p for p in os.listdir(os.path.join(ROOT, "Source/objj-dap")) if p.endswith(".h"))]
test_support = [fileref("Tests/" + h, h, ftype(h)) for h in sorted(p for p in os.listdir(os.path.join(ROOT, "Tests")) if p.endswith(".h"))]
fixtures = folderref("Tests/Fixtures", "Fixtures")

ext_refs = {f: fileref("UDCodeExtension/" + f, os.path.basename(f), ftype(f))
            for f in EXT_SOURCES + EXT_RESOURCES + ["Resources/Info.plist", "package.json"]
            + sorted(p for p in os.listdir(os.path.join(ROOT, "UDCodeExtension")) if p.endswith(".h"))}
ext_test_refs = [fileref("UDCodeExtension/Tests/" + t, t, ftype(t)) for t in EXT_TESTS]
# The tests' resources that are the extension's (its queries).
test_resource_refs = [fixtures if r == "Fixtures" else ext_refs[r.replace("../UDCodeExtension/", "")] for r in TEST_RESOURCES]


def sdk_framework(name):
    return add(oid("ref", name + ".framework"), name + ".framework", [
        ("isa", "PBXFileReference"),
        ("lastKnownFileType", "wrapper.framework"),
        ("name", name + ".framework"),
        ("path", "System/Library/Frameworks/%s.framework" % name),
        ("sourceTree", "SDKROOT"),
    ])


def xcframework(name):
    return add(oid("ref", "deps", name), name + ".xcframework", [
        ("isa", "PBXFileReference"),
        ("lastKnownFileType", "wrapper.xcframework"),
        ("name", name + ".xcframework"),
        ("path", ".deps/%s.xcframework" % name),
        ("sourceTree", '"<group>"'),
    ])


appkit = sdk_framework("AppKit")
# UDCode's SDK (its udcodekit archive, in .deps): what the extension builds
# on, the running UDCode's at run time.
udcode_sdk = [xcframework(n) for n in ("UDCodeKit", "UDPieceTable", "LSPKit")]
# What the tools speak LSP with (.deps too): linked by them, carried by the extension.
lsp_server_kit = xcframework("LSPServerKit")

p_fw = product("ObjJKit", ".framework", "wrapper.framework")
p_tests = product("ObjJKitTests", ".xctest", "wrapper.cfbundle")
p_lsp = product("objj-lsp", "", "compiled.mach-o.executable")
p_dap = product("objj-dap", "", "compiled.mach-o.executable")
p_ext = product("ObjectiveJ", ".bundle", "wrapper.cfbundle")
p_ext_tests = product("ObjectiveJTests", ".xctest", "wrapper.cfbundle")

# ---------------------------------------------------------------- phases
fw_headers = phase("PBXHeadersBuildPhase", "ObjJKit", "Headers",
                   [buildfile("ObjJKit", r, objects[r][0], "{ATTRIBUTES = (Public, ); }") for r in header_refs])
fw_sources = phase("PBXSourcesBuildPhase", "ObjJKit", "Sources",
                   [buildfile("ObjJKit", r, objects[r][0]) for r in src_refs]
                   + [buildfile("ObjJKit", r, objects[r][0], '{COMPILER_FLAGS = "%s"; }' % C_FLAGS) for r in c_refs])
fw_frameworks = phase("PBXFrameworksBuildPhase", "ObjJKit", "Frameworks", [])

lsp_sources = phase("PBXSourcesBuildPhase", "objj-lsp", "Sources",
                    [buildfile("objj-lsp", r, objects[r][0]) for r in lsp_refs])
lsp_frameworks = phase("PBXFrameworksBuildPhase", "objj-lsp", "Frameworks",
                       [buildfile("objj-lsp", p_fw, "ObjJKit.framework"),
                        buildfile("objj-lsp", lsp_server_kit, "LSPServerKit.framework")])

dap_sources = phase("PBXSourcesBuildPhase", "objj-dap", "Sources",
                    [buildfile("objj-dap", r, objects[r][0]) for r in dap_refs])
dap_frameworks = phase("PBXFrameworksBuildPhase", "objj-dap", "Frameworks",
                       [buildfile("objj-dap", p_fw, "ObjJKit.framework"),
                        buildfile("objj-dap", lsp_server_kit, "LSPServerKit.framework")])

t_sources = phase("PBXSourcesBuildPhase", "ObjJKitTests", "Sources",
                  [buildfile("ObjJKitTests", r, objects[r][0]) for r in test_refs]
                  + [buildfile("ObjJKitTests", r, objects[r][0]) for r in lsp_refs + dap_refs if objects[r][0] != "main.m"])
t_frameworks = phase("PBXFrameworksBuildPhase", "ObjJKitTests", "Frameworks",
                     [buildfile("ObjJKitTests", p_fw, "ObjJKit.framework"),
                      buildfile("ObjJKitTests", lsp_server_kit, "LSPServerKit.framework")])
t_resources = phase("PBXResourcesBuildPhase", "ObjJKitTests", "Resources",
                    [buildfile("ObjJKitTests", r, objects[r][0]) for r in test_resource_refs])

EMBED = "{ATTRIBUTES = (CodeSignOnCopy, RemoveHeadersOnCopy, ); }"
EXT_LINKED = [(p_fw, "ObjJKit.framework"), (appkit, "AppKit.framework")] + [(r, objects[r][0]) for r in udcode_sdk]
ext_sources = phase("PBXSourcesBuildPhase", "ObjectiveJ", "Sources",
                    [buildfile("ObjectiveJ", ext_refs[f], objects[ext_refs[f]][0]) for f in EXT_SOURCES])
ext_resources = phase("PBXResourcesBuildPhase", "ObjectiveJ", "Resources",
                      [buildfile("ObjectiveJ", ext_refs[f], objects[ext_refs[f]][0]) for f in EXT_RESOURCES])
ext_frameworks = phase("PBXFrameworksBuildPhase", "ObjectiveJ", "Frameworks",
                       [buildfile("ObjectiveJ", r, c) for r, c in EXT_LINKED])
# Its own framework inside it; UDCode's are the running UDCode's.
ext_embed = add(oid("phase", "ObjectiveJ", "embed"), "Embed Frameworks", [
    ("isa", "PBXCopyFilesBuildPhase"),
    ("buildActionMask", "2147483647"),
    ("dstPath", '""'),
    ("dstSubfolderSpec", "10"),
    ("files", names([buildfile("ObjectiveJ.embed", r, c, EMBED)
                     for r, c in EXT_LINKED[:1] + [(lsp_server_kit, "LSPServerKit.framework")]])),
    ("name", '"Embed Frameworks"'),
    ("runOnlyForDeploymentPostprocessing", "0"),
])
# The tools it starts, beside its binary (-[NSBundle pathForAuxiliaryExecutable:]).
ext_tools = add(oid("phase", "ObjectiveJ", "tools"), "Copy Tools", [
    ("isa", "PBXCopyFilesBuildPhase"),
    ("buildActionMask", "2147483647"),
    ("dstPath", '""'),
    ("dstSubfolderSpec", "6"),
    ("files", names([buildfile("ObjectiveJ.tools", p, n, "{ATTRIBUTES = (CodeSignOnCopy, ); }")
                     for p, n in ((p_lsp, "objj-lsp"), (p_dap, "objj-dap"))])),
    ("name", '"Copy Tools"'),
    ("runOnlyForDeploymentPostprocessing", "0"),
])
ext_tests_sources = phase("PBXSourcesBuildPhase", "ObjectiveJTests", "Sources",
                          [buildfile("ObjectiveJTests", r, objects[r][0]) for r in ext_test_refs]
                          + [buildfile("ObjectiveJTests", ext_refs[f], objects[ext_refs[f]][0]) for f in EXT_SOURCES])
ext_tests_resources = phase("PBXResourcesBuildPhase", "ObjectiveJTests", "Resources",
                            [buildfile("ObjectiveJTests", ext_refs[f], objects[ext_refs[f]][0]) for f in EXT_RESOURCES])
ext_tests_frameworks = phase("PBXFrameworksBuildPhase", "ObjectiveJTests", "Frameworks",
                             [buildfile("ObjectiveJTests", r, c) for r, c in EXT_LINKED])

# ---------------------------------------------------------------- groups
g_products = group("products", "Products", [p_fw, p_tests, p_lsp, p_dap, p_ext, p_ext_tests])
g_main = group("main", None, [
    group("source", "ObjJKit", [group("public", "Public", header_refs)] + private_refs + src_refs),
    group("objj-lsp", "objj-lsp", lsp_headers + lsp_refs),
    group("objj-dap", "objj-dap", dap_headers + dap_refs),
    group("thirdparty", "ThirdParty", c_refs),
    group("tests", "Tests", test_support + test_refs + [fixtures]),
    group("extension", "UDCodeExtension", sorted(ext_refs.values(), key=lambda r: objects[r][0].lower())
          + [group("extension-tests", "Tests", ext_test_refs)]),
    group("configs", "Configs", [cfg_refs[c] for c in CONFIGS]),
    group("frameworks", "Frameworks", [appkit] + udcode_sdk + [lsp_server_kit]),
    g_products,
])


# ---------------------------------------------------------------- settings
def settings(d):
    return "{\n%s\t\t\t}" % "".join("\t\t\t\t%s = %s;\n" % (k, v) for k, v in sorted(d.items()))


def configs(key, debug, release, base=True):
    ids = []
    for cfg, s in (("Debug", debug), ("Release", release)):
        fields = [("isa", "XCBuildConfiguration")]
        if base:
            fields.append(("baseConfigurationReference",
                           "%s /* %s.xcconfig */" % (cfg_refs[cfg + ".xcconfig"], cfg)))
        fields += [("buildSettings", settings(s)), ("name", cfg)]
        ids.append(add(oid("config", key, cfg), cfg, fields))
    return add(oid("configlist", key), 'Build configuration list for %s' % key, [
        ("isa", "XCConfigurationList"),
        ("buildConfigurations", names(ids)),
        ("defaultConfigurationIsVisible", "0"),
        ("defaultConfigurationName", "Release"),
    ])


HEADERS_PATHS = ('("$(SRCROOT)/Source/ObjJKit/include", "$(SRCROOT)/Source/ObjJKit/include/ObjJKit", "$(SRCROOT)/Source/ObjJKit", '
                 '"$(SRCROOT)/ThirdParty/tree-sitter/lib/include", "$(SRCROOT)/ThirdParty/tree-sitter/lib/src", '
                 '"$(SRCROOT)/ThirdParty/tree-sitter-objj/src")')
FRAMEWORK = {
    "DEFINES_MODULE": "YES",
    "DYLIB_COMPATIBILITY_VERSION": "1",
    "DYLIB_CURRENT_VERSION": "1",
    "DYLIB_INSTALL_NAME_BASE": '"@rpath"',
    "HEADER_SEARCH_PATHS": HEADERS_PATHS,
    "INSTALL_PATH": '"$(LOCAL_LIBRARY_DIR)/Frameworks"',
    "LD_RUNPATH_SEARCH_PATHS": '("$(inherited)", "@executable_path/../Frameworks", "@loader_path/Frameworks")',
    "PRODUCT_BUNDLE_IDENTIFIER": "io.github.ashalkhakov.ObjJKit",
    "SKIP_INSTALL": "YES",
}
# In the extension's Contents/MacOS: the frameworks it loads are the
# extension's (Contents/Frameworks); beside it where it is built.
TOOL_SETTINGS = {
    "LD_RUNPATH_SEARCH_PATHS": '("$(inherited)", "@executable_path/../Frameworks", "@executable_path")',
    "PRODUCT_NAME": q("$(TARGET_NAME)"),
    "SKIP_INSTALL": "YES",
}
TESTS_SETTINGS = {
    "HEADER_SEARCH_PATHS": '("$(SRCROOT)/Tests", "$(SRCROOT)/Source/objj-lsp", "$(SRCROOT)/Source/objj-dap")',
    "LD_RUNPATH_SEARCH_PATHS": '("$(inherited)", "@executable_path/../Frameworks", "@loader_path/../Frameworks")',
    "PRODUCT_BUNDLE_IDENTIFIER": "io.github.ashalkhakov.ObjJKitTests",
}
# Loaded by UDCode: its framework in its Contents/Frameworks, UDCode's own
# found through UDCode's runpath.
EXT_SETTINGS = {
    "GENERATE_INFOPLIST_FILE": "NO",
    "INFOPLIST_FILE": q("UDCodeExtension/Resources/Info.plist"),
    "LD_RUNPATH_SEARCH_PATHS": '("$(inherited)", "@loader_path/../Frameworks")',
    "MACOSX_DEPLOYMENT_TARGET": "12.4",
    "PRODUCT_BUNDLE_IDENTIFIER": "io.github.ashalkhakov.udcode.objj",
    "PRODUCT_NAME": q("$(TARGET_NAME)"),
    "SKIP_INSTALL": "YES",
    "WRAPPER_EXTENSION": "bundle",
}
EXT_TESTS_SETTINGS = {
    "GENERATE_INFOPLIST_FILE": "YES",
    "HEADER_SEARCH_PATHS": '("$(SRCROOT)/UDCodeExtension")',
    "LD_RUNPATH_SEARCH_PATHS": '("$(inherited)", "@executable_path/../Frameworks", "@loader_path/../Frameworks")',
    "MACOSX_DEPLOYMENT_TARGET": "12.4",
    "PRODUCT_BUNDLE_IDENTIFIER": "io.github.ashalkhakov.ObjectiveJTests",
    "PRODUCT_NAME": q("$(TARGET_NAME)"),
}
cl_project = configs("PBXProject \"ObjJKit\"", {}, {}, base=False)
cl_fw = configs("PBXNativeTarget \"ObjJKit\"", FRAMEWORK, FRAMEWORK)
cl_tests = configs("PBXNativeTarget \"ObjJKitTests\"", TESTS_SETTINGS, TESTS_SETTINGS)
cl_lsp = configs("PBXNativeTarget \"objj-lsp\"", TOOL_SETTINGS, TOOL_SETTINGS)
cl_dap = configs("PBXNativeTarget \"objj-dap\"", TOOL_SETTINGS, TOOL_SETTINGS)
cl_ext = configs("PBXNativeTarget \"ObjectiveJ\"", EXT_SETTINGS, EXT_SETTINGS)
cl_ext_tests = configs("PBXNativeTarget \"ObjectiveJTests\"", EXT_TESTS_SETTINGS, EXT_TESTS_SETTINGS)


def dependency(target, on_id, on_name):
    proxy = add(oid("proxy", target, on_name), "PBXContainerItemProxy", [
        ("isa", "PBXContainerItemProxy"),
        ("containerPortal", "%s /* Project object */" % project_id),
        ("proxyType", "1"),
        ("remoteGlobalIDString", on_id),
        ("remoteInfo", on_name),
    ])
    return add(oid("dep", target, on_name), "PBXTargetDependency", [
        ("isa", "PBXTargetDependency"),
        ("target", "%s /* %s */" % (on_id, on_name)),
        ("targetProxy", "%s /* PBXContainerItemProxy */" % proxy),
    ])


def target(name, cfglist, phases, deps, prod, ptype, rules=()):
    return add(oid("target", name), name, [
        ("isa", "PBXNativeTarget"),
        ("buildConfigurationList", '%s /* Build configuration list for PBXNativeTarget "%s" */' % (cfglist, name)),
        ("buildPhases", names(phases)),
        ("buildRules", names(rules)),
        ("dependencies", names(deps)),
        ("name", q(name)),
        ("productName", q(name)),
        ("productReference", "%s /* %s */" % (prod, objects[prod][0])),
        ("productType", '"%s"' % ptype),
    ])


t_fw = target("ObjJKit", cl_fw, [fw_headers, fw_sources, fw_frameworks], [], p_fw,
              "com.apple.product-type.framework")
t_tests = target("ObjJKitTests", cl_tests, [t_sources, t_frameworks, t_resources],
                 [dependency("ObjJKitTests", t_fw, "ObjJKit")], p_tests,
                 "com.apple.product-type.bundle.unit-test")
t_lsp = target("objj-lsp", cl_lsp, [lsp_sources, lsp_frameworks], [dependency("objj-lsp", t_fw, "ObjJKit")], p_lsp,
               "com.apple.product-type.tool")
t_dap = target("objj-dap", cl_dap, [dap_sources, dap_frameworks], [dependency("objj-dap", t_fw, "ObjJKit")], p_dap,
               "com.apple.product-type.tool")
t_ext = target("ObjectiveJ", cl_ext, [ext_sources, ext_resources, ext_frameworks, ext_embed, ext_tools],
               [dependency("ObjectiveJ", t_fw, "ObjJKit"), dependency("ObjectiveJ", t_lsp, "objj-lsp"),
                dependency("ObjectiveJ", t_dap, "objj-dap")], p_ext,
               "com.apple.product-type.bundle")
t_ext_tests = target("ObjectiveJTests", cl_ext_tests, [ext_tests_sources, ext_tests_resources, ext_tests_frameworks],
                     [dependency("ObjectiveJTests", t_fw, "ObjJKit")], p_ext_tests, "com.apple.product-type.bundle.unit-test")

add(project_id, "Project object", [
    ("isa", "PBXProject"),
    ("attributes", "{\n\t\t\t\tBuildIndependentTargetsInParallel = 1;\n\t\t\t\tLastUpgradeCheck = 1600;\n\t\t\t}"),
    ("buildConfigurationList", '%s /* Build configuration list for PBXProject "ObjJKit" */' % cl_project),
    ("compatibilityVersion", '"Xcode 14.0"'),
    ("developmentRegion", "en"),
    ("hasScannedForEncodings", "0"),
    ("knownRegions", ["en", "Base"]),
    ("mainGroup", g_main),
    ("productRefGroup", "%s /* Products */" % g_products),
    ("projectDirPath", '""'),
    ("projectRoot", '""'),
    ("targets", names([t_fw, t_tests, t_lsp, t_dap, t_ext, t_ext_tests])),
])


# ---------------------------------------------------------------- serialise
def value(v, indent):
    if isinstance(v, list):
        if not v:
            return "(\n%s)" % ("\t" * indent)
        inner = "".join("%s%s,\n" % ("\t" * (indent + 1), x) for x in v)
        return "(\n%s%s)" % (inner, "\t" * indent)
    return v


def render():
    by_isa = {}
    for ident, (comment, fields) in objects.items():
        by_isa.setdefault(dict(fields)["isa"], []).append((ident, comment, fields))
    out = ["// !$*UTF8*$!", "{", "\tarchiveVersion = 1;", "\tclasses = {", "\t};",
           "\tobjectVersion = 56;", "\tobjects = {", ""]
    for isa in sorted(by_isa):
        out.append("/* Begin %s section */" % isa)
        for ident, comment, fields in sorted(by_isa[isa]):
            head = "\t\t%s%s = {" % (ident, " /* %s */" % comment if comment else "")
            if isa in ("PBXBuildFile", "PBXFileReference"):
                out.append(head + " " + " ".join("%s = %s;" % (k, value(v, 0)) for k, v in fields) + " };")
            else:
                out.append(head)
                for k, v in fields:
                    out.append("\t\t\t%s = %s;" % (k, value(v, 3)))
                out.append("\t\t};")
        out.append("/* End %s section */" % isa)
        out.append("")
    out += ["\t};", "\trootObject = %s /* Project object */;" % project_id, "}", ""]
    return "\n".join(out)


proj = os.path.join(ROOT, "ObjJKit.xcodeproj")
os.makedirs(os.path.join(proj, "xcshareddata", "xcschemes"), exist_ok=True)
with open(os.path.join(proj, "project.pbxproj"), "w") as f:
    f.write(render())


# ---------------------------------------------------------------- schemes
def ref(tid, name, product_name):
    return ('<BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "%s" '
            'BuildableName = "%s" BlueprintName = "%s" '
            'ReferencedContainer = "container:ObjJKit.xcodeproj"></BuildableReference>'
            % (tid, product_name, name))


def scheme(name, build, test=None):
    entries = "".join(
        '<BuildActionEntry buildForTesting = "YES" buildForRunning = "YES" buildForProfiling = "YES" '
        'buildForArchiving = "YES" buildForAnalyzing = "YES">%s</BuildActionEntry>' % r for r in build)
    testables = ('<TestableReference skipped = "NO">%s</TestableReference>' % test) if test else ""
    xml = ('<?xml version="1.0" encoding="UTF-8"?>\n'
           '<Scheme LastUpgradeVersion = "1600" version = "1.7">'
           '<BuildAction parallelizeBuildables = "YES" buildImplicitDependencies = "YES">'
           '<BuildActionEntries>%s</BuildActionEntries></BuildAction>'
           '<TestAction buildConfiguration = "Debug" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" '
           'selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv = "YES">'
           '<Testables>%s</Testables></TestAction>'
           '<LaunchAction buildConfiguration = "Debug" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" '
           'selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle = "0" '
           'useCustomWorkingDirectory = "NO" ignoresPersistentStateOnLaunch = "NO" debugDocumentVersioning = "YES" '
           'debugServiceExtension = "internal" allowLocationSimulation = "YES"></LaunchAction>'
           '<ProfileAction buildConfiguration = "Release" shouldUseLaunchSchemeArgsEnv = "YES" savedToolIdentifier = "" '
           'useCustomWorkingDirectory = "NO" debugDocumentVersioning = "YES"></ProfileAction>'
           '<AnalyzeAction buildConfiguration = "Debug"></AnalyzeAction>'
           '<ArchiveAction buildConfiguration = "Release" revealArchiveInOrganizer = "YES"></ArchiveAction>'
           '</Scheme>\n') % (entries, testables)
    with open(os.path.join(proj, "xcshareddata", "xcschemes", name + ".xcscheme"), "w") as f:
        f.write(xml)


fw_ref = ref(t_fw, "ObjJKit", "ObjJKit.framework")
tests_ref = ref(t_tests, "ObjJKitTests", "ObjJKitTests.xctest")
scheme("ObjJKit", [fw_ref], test=tests_ref)
ext_ref = ref(t_ext, "ObjectiveJ", "ObjectiveJ.bundle")
ext_tests_ref = ref(t_ext_tests, "ObjectiveJTests", "ObjectiveJTests.xctest")
scheme("ObjectiveJ", [ext_ref], test=ext_tests_ref)
print("wrote", proj)
