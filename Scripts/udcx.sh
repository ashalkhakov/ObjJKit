#!/bin/bash
# UDCode's Objective-J extension as a package (a .udcx, laid out as VS
# Code's .vsix: UDCode's docs/extensions.md), for this platform, from the
# tree as `make` built it:
#
#   Scripts/udcx.sh <version> <directory>   writes <directory>/objj-<version>-<platform>.udcx
#
# On a Mac, from the Release build (make -f Makefile.apple), one for each of
# darwin-arm64 and darwin-x64 (the bundle is universal), signed with
# $CODESIGN_IDENTITY when it is set: UDCode loads only code its own team
# signed (UDCode's docs/extensions.md).
#
# extension/ holds package.json (its version <version>), ObjectiveJ.bundle
# with what it starts and links inside it (objj-lsp, the language server,
# and objj-dap, the debug adapter, beside its binary; ObjJKit's library and LSPServerKit there too on
# GNUstep, on a Mac in its Contents/Frameworks), and the licences:
# ObjJKit's (MIT) and those of what is compiled into it, the tree-sitter
# runtime and the Objective-J grammar (both MIT). What UDCode has itself (GNUstep, UDCodeKit) and the
# system's are left out: the running UDCode's are used.
set -euo pipefail
version=${1:?version}
out=${2:?directory}
root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"

case "$(uname -s):$(uname -m)" in
  Linux:x86_64) platform=linux-x64 ;;
  Linux:aarch64|Linux:arm64) platform=linux-arm64 ;;
  MINGW*:x86_64|MSYS*:x86_64) platform=win32-x64 ;;
  Darwin:*) platform=darwin ;;
  *) echo "udcx: no package for $(uname -s) $(uname -m)" >&2; exit 1 ;;
esac

if [ "$platform" = darwin ]; then
  bundle=${OBJECTIVEJ_BUNDLE:-build/DerivedData/Build/Products/Release/ObjectiveJ.bundle}
else
  bundle=UDCodeExtension/ObjectiveJ.bundle
fi
[ -d "$bundle" ] || { echo "udcx: no $bundle: make builds it where UDCode's SDK is installed" >&2; exit 1; }
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
ext=$stage/extension
mkdir -p "$ext/Licenses"
if [ "$platform" = darwin ]; then
  # Xcode put what it carries in Contents/Frameworks (its Embed Frameworks phase)
  ditto "$bundle" "$ext/ObjectiveJ.bundle"
  for tool in objj-lsp objj-dap; do
    [ -x "$ext/ObjectiveJ.bundle/Contents/MacOS/$tool" ] || { echo "udcx: no $tool in $bundle" >&2; exit 1; }
  done
  if [ -n "${CODESIGN_IDENTITY:-}" ]; then
    for framework in "$ext/ObjectiveJ.bundle/Contents/Frameworks/"*.framework; do
      codesign --force --timestamp --options runtime --sign "$CODESIGN_IDENTITY" "$framework"
    done
    for tool in objj-lsp objj-dap; do
      codesign --force --timestamp --options runtime --sign "$CODESIGN_IDENTITY" "$ext/ObjectiveJ.bundle/Contents/MacOS/$tool"
    done
    codesign --force --timestamp --options runtime --sign "$CODESIGN_IDENTITY" "$ext/ObjectiveJ.bundle"
  fi
else
  cp -R "$bundle" "$ext/ObjectiveJ.bundle"
  rm -f "$ext/ObjectiveJ.bundle/stamp.make"

  inside=$ext/ObjectiveJ.bundle

  # What it carries: what its binary and its language server link that the
  # tree built or the stack's Local domain holds (LSPServerKit), but
  # UDCode's own.
  own='^(lib)?(gnustep-|objc|dispatch|BlocksRuntime|DiagramKit|UDCodeKit|UDPieceTable|LSPKit)'
  dirs="$root/obj"
  for var in GNUSTEP_LOCAL_LIBRARIES GNUSTEP_SYSTEM_LIBRARIES; do
    dir=$(gnustep-config --variable=$var 2>/dev/null || true)
    [ -n "$dir" ] && dirs="$dirs:$dir"
  done
  if [ "$platform" = win32-x64 ]; then
    binaries=$(ls "$inside"/*.dll "$inside"/*.exe 2>/dev/null)
  else
    binaries="$inside/ObjectiveJ $(ls "$inside"/objj-lsp "$inside"/objj-dap 2>/dev/null)"
  fi
  for tool in objj-lsp objj-dap; do
    [ -e "$inside/$tool" ] || [ -e "$inside/$tool.exe" ] || { echo "udcx: no $tool in $bundle" >&2; exit 1; }
  done
  count=0
  for binary in $binaries; do
    if [ "$platform" = win32-x64 ]; then
      linked=$(PATH="$dirs:$PATH" ldd "$binary")
      carried=$(echo "$linked" | awk '{print $3}' | grep -iE "/GNUstep/Local/|^$root/obj/" || true)
    else
      linked=$(LD_LIBRARY_PATH="$dirs${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" ldd "$binary")
      carried=$(echo "$linked" | awk '$3 ~ /^\// {print $3}' | grep -E "/gnustep/Local/|^$root/obj/" || true)
    fi
    # (Windows' API sets, api-ms-win-*, are no files: ldd finds none)
    if echo "$linked" | grep -v "api-ms-win-" | grep -q "not found"; then
      echo "udcx: what $(basename "$binary") links is not all found:" >&2
      echo "$linked" | grep -v "api-ms-win-" | grep "not found" >&2
      exit 1
    fi
    for lib in $carried; do
      name=$(basename "$lib")
      if echo "$name" | grep -qE "$own"; then continue; fi
      count=$((count + 1))
      [ -e "$inside/$name" ] && continue
      cp -L "$lib" "$inside/$name"
      echo "udcx: carries $name"
    done
  done
  [ "$count" -gt 0 ] || { echo "udcx: the bundle links none of the tree's libraries (ObjJKit)" >&2; exit 1; }

  # On Linux each carried library, and each tool, finds the others beside it,
  # as the bundle's binary does: a runpath is only its own file's. patchelf
  # sets it.
  if [ "$platform" != win32-x64 ]; then
    command -v patchelf >/dev/null || { echo "udcx: patchelf is needed (apt install patchelf)" >&2; exit 1; }
    for file in "$inside"/lib*.so* "$inside"/objj-lsp "$inside"/objj-dap; do
      [ -e "$file" ] && patchelf --set-rpath '$ORIGIN' "$file"
    done
  fi
fi

# The manifest, and its vsix one: what platform it is for.
sed "s/\"version\": \"0.0.0\"/\"version\": \"$version\"/" UDCodeExtension/package.json > "$ext/package.json"
cp LICENSE "$ext/LICENSE"
cp ThirdParty/tree-sitter/LICENSE "$ext/Licenses/tree-sitter.txt"
cp ThirdParty/tree-sitter-objj/LICENSE.txt "$ext/Licenses/tree-sitter-objj.txt"

mkdir -p "$out"
targets=$platform
[ "$platform" = darwin ] && targets="darwin-arm64 darwin-x64"
for target in $targets; do
  cat > "$stage/extension.vsixmanifest" <<XML
<?xml version="1.0" encoding="utf-8"?>
<PackageManifest Version="2.0.0" xmlns="http://schemas.microsoft.com/developer/vsx-schema/2011">
  <Metadata>
    <Identity Language="en-US" Id="objj" Version="$version" Publisher="ashalkhakov" TargetPlatform="$target"/>
    <DisplayName>Objective-J</DisplayName>
    <Description xml:space="preserve">Cappuccino applications in UDCode: Objective-J edited, built, tested and run</Description>
    <License>extension/LICENSE</License>
  </Metadata>
  <Installation><InstallationTarget Id="UDCode"/></Installation>
</PackageManifest>
XML
  package=$(cd "$out" && pwd)/objj-$version-$target.udcx
  rm -f "$package"
  # zip keeps the framework's links (-y), which unzip, ditto and bsdtar make again
  (cd "$stage" && if command -v zip >/dev/null; then zip -qry "$package" extension extension.vsixmanifest;
    else python3 -m zipfile -c "$package" extension extension.vsixmanifest; fi)
  echo "udcx: $package"
done
