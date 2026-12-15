# ObjJKit

[Cappuccino](https://www.cappuccino.dev) in
[UDCode](https://github.com/ashalkhakov/UDCodeKit): an extension that makes
UDCode an editor for Objective-J and a place to build, run, test and debug
Cappuccino applications, on macOS, Linux and Windows.

![UDCode stopped at a breakpoint in a Cappuccino application's AppController.j: the Objective-J stack, the method's variables](Screenshots/udcode-debugger-macos.png)

ObjJKit runs the project's own Cappuccino toolchain and reimplements none of
its tools. [docs/DESIGN.md](docs/DESIGN.md) has the objects and what each is
responsible for.

## What is here

- **ObjJKit**, the library: Objective-J parsed with
  [tree-sitter-objj](https://github.com/enquora-net/tree-sitter-objj)
  (`OJParser`, `OJSyntaxTree`, `OJQuery`), a file's declarations
  and uses (`OJSourceFile`), a project's and its compiled frameworks'
  declarations by name and by selector (`OJSourceIndex`,
  `OJCompiledFramework`), a project (`OJProject`) and its toolchain's
  commands and output (`OJToolchain`, `OJBuildOutput`, `OJTestOutput`),
  what a new project or class starts as (`OJTemplate`).
- **objj-lsp** (`Source/objj-lsp`), the Objective-J language server, on
  [LSPServerKit](https://github.com/ashalkhakov/LSPServerKit): completion,
  definitions, references, hover, rename, symbols and diagnostics.
- **objj-dap** (`Source/objj-dap`), the debug adapter: serves a project's
  folder and debugs its page in Chrome, Chromium, Edge or Brave over the
  Chrome DevTools Protocol, breakpoints, steps and stacks in the `.j`
  sources, the project's and its Debug frameworks'.
- **UDCodeExtension**, UDCode's Objective-J extension
  ([docs/UDCODE.md](docs/UDCODE.md)): `.j` files and Jakefiles coloured and
  outlined, with objj-lsp as their language server; a Cappuccino project
  built with its toolchain, its errors in
  Issues, its OJUnit tests in the Test navigator; Run and Debug in a
  browser; new projects from the toolchain's templates, and new classes.

## Building

On GNUstep (Linux, Windows), with clang and libobjc2:

    . /usr/share/GNUstep/Makefiles/GNUstep.sh
    make
    make check

On macOS:

    python3 .tools/genxcodeproj.py
    make -f Makefile.apple
    make -f Makefile.apple check

The extension is built where UDCode's SDK is: installed on GNUstep, in
`.deps` on macOS. `.github/pins.env` names the versions, and
gnustep-release-actions' `scripts/deps.sh` fetches them.
`Scripts/udcx.sh <version> <directory>` packages the extension as a `.udcx`
for UDCode's Extensions view.

## Licence

MIT. See [LICENSE](LICENSE). The tree-sitter runtime and the Objective-J
grammar compiled into the library (`ThirdParty/`) are MIT too, each under
its own licence file.
