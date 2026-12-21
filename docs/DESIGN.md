# Design

ObjJKit's objects are designed by their responsibilities, after Wirfs-Brock
and Wilkerson: each object has a role, knows some things, decides some
things, does some things, and works with a few others. This document has the
roles, where each kind of responsibility goes, and a card for each main
object.

There are four parts:

- **ObjJKit**, a library (Foundation only, prefix `OJ`): a Cappuccino
  project, its toolchain, its sources as an index of what they declare, and
  what the tools print, read.
- **objj-lsp**, a tool: the Objective-J language server, over ObjJKit's
  index.
- **objj-dap**, a tool: the debug adapter, between UDCode and the browser
  the application runs in, or Node running its tests.

  Both tools speak their protocols through LSPServerKit (UDQuakeTools'
  language-server framework): `UDLanguageServer` for LSP's lifecycle and
  the open documents' text, `UDJSONRPCConnection` under it,
  `UDDAPConnection` for DAP, `UDStandardStreams` for the standard streams
  as bytes. ObjJKit has no protocol code of its own.
- **Objective-J**, the UDCode extension (`UDCodeExtension/`, prefix `OJU`):
  the language mode, and UDCode's build system, test runner and debugger for
  a Cappuccino project.

## Roles

| Role | Here |
|---|---|
| **Information holder** | `OJProject`, `OJSourceFile`, `OJDeclaration` (a class, protocol, method, instance variable, function or global), `OJTemplate`, `OJIssue` (a tool's error or warning), `OJTestEvent`. |
| **Structurer** | `OJSourceIndex`: the files and what they declare, by name and by selector. `OJWorkspace` (objj-lsp): the open documents over the folder's files. |
| **Service provider** | `OJToolchain` and its subclasses (`OJNodeToolchain`, `OJGoToolchain`), `OJBuildOutput`, `OJTestOutput`, the language server's answers (`OJCompletion`, `OJNavigation`, `OJRenaming`). |
| **Coordinator** | `OJLanguageServer` (a request to the object that answers it), `OJDebugAdapter` (a debugging session: the editor's requests and the browser's events). |
| **Controller** | The dialogs of the extension's templates (`OJUNewProjectDialog`, `OJUNewClassDialog`): they show the template and what is typed, and ask the toolchain or the project to make it. |
| **Interfacer** | `OJParser` (tree-sitter-objj), `OJCompiledFramework` (a framework's static file), `OJBrowser` (the browser's process and its DevTools connection), `OJUExtension`, `OJUBuildSystem`, `OJUTestRunner`, `OJUBrowserDebugger` (UDCode's side). |

## Where responsibilities go

- **The tools do the work.** Building, testing, scaffolding and serving are
  the toolchain's own commands. ObjJKit says which command, runs it through
  UDCode, and reads what it prints. Nothing of a tool is reimplemented.
- **Which toolchain** is `OJToolchain`'s to decide, and nothing else asks.
  A project's settings can name it (`"cappuccino": { "toolchain": "node" }`
  in `.udcode/settings.json`); otherwise it is the first one installed that
  the project can be built with. Everything that differs between the
  toolchains (where the tools are, the command lines, the output's format,
  the templates) is behind `OJToolchain`'s methods, one subclass per
  toolchain.
- **What a folder is** (a Cappuccino application, a framework, neither) is
  `OJProject`'s to decide, from its `Info.plist`, its Jakefile and its
  sources.
- **What the sources declare** is read by tree-sitter-objj and nothing
  else: the editor's colours and outline (the grammar's queries, in
  process), and the index (`OJParser`, in objj-lsp and wherever tests are
  looked for). No regular expressions over source text. A framework a
  project carries compiled has no sources: what it declares is read from
  its static file (`OJCompiledFramework`), where the compiler's own calls
  say it.
- **Making and finding** are the owning class's: `+[OJProject
  projectAtURL:]`, `+[OJToolchain toolchainForProject:]`, `-[OJSourceIndex
  declarationsNamed:]`. A declaration answers for itself: its range, its
  selector, its completion text, its documentation comment.
- **A tool's output** is read a line at a time by the object for that tool
  (`OJBuildOutput`, `OJTestOutput`), which the toolchain makes: the
  toolchain knows its own tools' formats.
- **UDCode's side** is thin. `OJUBuildSystem`, `OJUTestRunner` and
  `OJUBrowserDebugger` are UDCode's subclasses and only carry questions to
  `OJProject` and `OJToolchain` and their answers back.
- **User interface** is in XIBs: the dialogs.
- **Free C functions** only for value arithmetic: positions between UTF-8
  bytes (tree-sitter's) and UTF-16 units (LSP's), a path made relative.

## Cards: ObjJKit

### OJProject — information holder

- **Knows:** its folder; its `Info.plist` (the bundle's name, its principal
  class), its own or the one its Jakefile's `setInfoPlistPath` names (a
  framework's checkout: `CoreData/Info.plist`); its Jakefile, if it has one; its main file and its pages
  (`index.html`, `index-debug.html`); the folders its frameworks are in
  (`Frameworks`, `Frameworks/Debug`, `package.json`'s `objj-frameworks`);
  its source files and its test files (`…Test.j` in `Test` or `Tests`);
  the toolchain its settings name, and the folders they say frameworks'
  sources are in; when something of its own serves it, the URL it is
  served at, what serves it, what builds it and which URL paths serve
  which folders (`servedURL`, `serveCommand`, `buildCommandLine`,
  `pathMapping`).
- **Decides:** whether a folder is a Cappuccino project (`+projectAtURL:`
  answers nil for any other), and which projects a folder has (itself, else
  those in its folders: `+projectsInFolderURL:`); which kind it is (application, framework);
  which file an `@import` names, local (`"File.j"`) or a framework's
  (`<AppKit/CPView.j>`); where a new class's file goes (beside its main
  file; a test case with its tests) and what it imports; what its
  Jakefile's sources are without its tests' folder
  (`-jakefileTextBuildingWithoutFolder:`).
- **Does:** adds a class's file from a template
  (`-addClassNamed:superclassName:template:error:`), and with a test case
  keeps its tests out of the build (`-keepFolderOutOfTheBuild:error:`).
- **Collaborates with:** `OJToolchain`, `OJTemplate`.

### OJToolchain — service provider

- **Knows:** its name (`node`, `go`) and what the user calls it; where its
  tools are (a project's `node_modules/.bin`, then PATH and npm's global
  folder; the `cappuccino` binary); its version; where its test runner's
  own library is (`-testLibraryFoldersForProject:`: ojtest's OJUnit, as
  sources in its package).
- **Decides:** whether it is installed; whether it builds a given project
  (the project is of its kind and its tools for it are there); which
  toolchain a project uses (`+toolchainForProject:`: the settings', else
  the first that builds it, else the first that serves it: a project
  with no Jakefile is compiled by its page and only run).
- **Does:** gives the command line for each thing done to a project: build
  (debug or release), clean, run its tests (all, some files, one test),
  serve it on a port, make a project from a template; the environment of
  its tests debugged (Node waiting for a debugger on a port). Lists its project
  templates (capp's) and its class templates. Makes a project
  (`-makeProjectAtPath:template:error:`: runs its tool, and says what the
  tool said when no project came of it). Makes the readers of its tools'
  output.
- **Collaborates with:** `OJProject`, `OJBuildOutput`, `OJTestOutput`,
  `OJTemplate`.
- **Subclasses:** `OJNodeToolchain` (Cappuccino 1.x: `jake`, `ojtest`,
  `capp gen`; serving by a script of ObjJKit's own run by `node`, which
  that toolchain always has). `OJGoToolchain` (Cappuccino 2: `cappuccino
  build`, `serve`, `scaffold`).

### OJBuildOutput, OJTestOutput — service providers

- **Know:** the format of one tool's output.
- **Do:** read a line and answer what it says, or nothing: `OJBuildOutput`
  an `OJIssue` (file, line, column, severity, message); `OJTestOutput` an
  `OJTestEvent` (a suite started, a test failed with its message, the run
  ended), and whether its tool names the tests that pass (ojtest does not:
  what ran and was not said to fail passed).
- **Collaborate with:** `OJToolchain`, which makes them.

### OJTemplate — information holder

- **Knows:** its name, what it makes (a project, a class), its description;
  a class's: its superclass and its first text.
- **Decides:** what keeps a name from being its project's or its class's
  (a test case's ends in Test).

### OJParser — interfacer

- **Does:** parses Objective-J text with tree-sitter-objj into a tree
  (`OJSyntaxTree`), which runs a query (`OJQuery`) over itself and says
  where its syntax errors are.
- **Collaborates with:** `OJSourceFile`.

### OJSourceFile — information holder

- **Knows:** its path, its text and its tree; what it declares
  (`OJDeclaration`s) and what it imports; the selectors it sends and the
  names it uses, each with its range; which line an index is on.
- **Decides:** what is at a position (a class's name, a message's selector,
  a variable) and what is in scope there (the method's parameters and
  locals, the class's instance variables); which class is its test case
  (the one named as the file, as OJUnit runs it).
- **Collaborates with:** `OJParser`, `OJDeclaration`.

### OJCompiledFramework — interfacer

- **Knows:** a framework's name and its static file
  (`Frameworks/AppKit/Browser.environment/AppKit.sj`): the files in it, as
  an `@import` names them.
- **Does:** reads what those files declare from the compiled JavaScript
  (classes with their superclasses, categories, protocols, typedefs,
  instance variables and methods with their parameters' names and types)
  as `OJDeclaration`s that have a framework and a file there, and no
  source.
- **Collaborates with:** `OJDeclaration`, `OJSourceIndex`.

### OJDeclaration — information holder

- **Knows:** its kind (class, category, protocol, method, instance
  variable, accessor, function, global, typedef), its name or selector, its
  file and range, its owner (a method's class), a class's superclass and
  protocols, a method's parameters and return type, the comment above it.
- **Decides:** how it reads as a completion (a method as its selector's
  parts with placeholders) and as a hover (its signature and comment).

### OJSourceIndex — structurer

- **Knows:** the project's source files and its frameworks' (found as
  `OJProject` says), each read when first asked for; the library folders
  it is given (`libraryFolders`: the test runner's sources, which test
  files use unimported), read as a framework's; every declaration by
  name and by selector; who imports whom.
- **Decides:** which declarations a name or selector at a position can mean
  (a message to `self` or `super` or to a class by name is that class's and
  its superclasses'; to anything else, every class's method of that
  selector); what a class has, inherited members included; where a name is
  used.
- **Does:** adds, changes and removes files as they change on disk or in an
  editor.
- **Collaborates with:** `OJProject`, `OJSourceFile`.

## Cards: objj-lsp

### OJLanguageServer — coordinator (LSPServerKit's UDLanguageServer)

- **Knows:** its capabilities, the workspace. The lifecycle and the open
  documents' text are its superclass's.
- **Does:** registers its requests on the connection and hands each to the
  object that answers: a document's change to `OJWorkspace`; completion to
  `OJCompletion`; definition, references, hover, document and workspace
  symbols to `OJNavigation`; rename to `OJRenaming`. Publishes a document's
  diagnostics when it changes.
- **Collaborates with:** `OJWorkspace`, the answers.

### OJWorkspace — structurer

- **Knows:** the folder's `OJProject` and its `OJSourceIndex`, which it
  gives the toolchain's test library; the open documents, whose text is
  the editor's and not the file's.
- **Does:** gives a changed document's text to its `OJSourceFile`; gives a
  document's diagnostics (an import that names no file, a class implemented
  with no such superclass).

### OJCompletion, OJNavigation, OJRenaming — service providers

- **OJCompletion:** what can be typed at a position: after `[receiver `, the
  receiver's methods; after `@import <`, frameworks and their files; a
  class's name; what is in scope.
- **OJNavigation:** where the name at a position is declared, where it is
  used, what it is (hover), a file's symbols and the workspace's.
- **OJRenaming:** whether the name at a position can be renamed (a class,
  a method's selector, an instance variable, a local; nothing of a
  framework's) and the edits that rename it everywhere.
- **Collaborate with:** `OJSourceIndex`, `OJSourceFile`.

## Cards: objj-dap

### OJDebugAdapter — coordinator

- **Knows:** the session: the project's folder and the URL it is served at
  (an attach's: the port Node's inspector listens on), the breakpoints
  asked for, the threads, frames and variables handed out.
- **Decides:** which scripts steps pass over (the runtime, a framework's
  file with no source map); which of the browser's pauses are the user's (a breakpoint,
  a step, an exception) and which are passed over.
- **Does:** on launch starts what serves the folder (the toolchain's
  command), or for a project served by something of its own, what its
  settings say serves it unless it is served already, and opens the page:
  in a browser it debugs, or (noDebug) in the user's own. On attach, once
  configured, waits for Node's inspector on the port, connects, lets Node
  run past its first line, and ends the session when Node's run is over
  (Node waits for it to let go). Answers DAP requests (breakpoints, continue and step,
  stack, scopes, variables, evaluate, disconnect) by asking the browser,
  and turns the browser's events into DAP's. Sets a file's breakpoints in
  its script before the script runs, and makes a step one of a source
  line.
- **Collaborates with:** LSPServerKit's `UDDAPConnection`, `OJBrowser`,
  `OJSourceMap`, `OJSourceFiles`, `OJProject` and its `OJToolchain` (what
  serves the folder).

### OJBrowser — interfacer

- **Knows:** which browsers that speak the Chrome DevTools Protocol are on
  this machine (Chrome, Chromium, Edge, Brave) and where.
- **Does:** starts one on an empty page with a profile of its own and
  remote debugging on, connects to the page, sends commands and delivers
  events, and ends the browser with the session. Or connects to the
  inspector of a Node process on a port (the target `/json/list` names),
  which it neither starts nor ends. Gives the command that
  opens a URL in the user's own browser.
- **Collaborates with:** `OJWebSocket`.

### OJWebSocket — interfacer

- **Does:** connects to a WebSocket of this machine (the browser's
  DevTools endpoint), sends text messages and reads them.

### OJSourceFiles — service provider

- **Knows:** the served folder and its URL, the project's path mapping,
  and where it keeps the copies of sources that are on no disk here.
- **Decides:** which file a served URL is (the longest mapping it is in,
  else the served folder's); which framework a script is of, and which file
  a source of its map is: the project's own, the framework's (the folder
  the settings name, the one it was built from), else a copy of its text.
- **Does:** writes that copy, for reading only, when the source is shown.
- **Collaborates with:** `OJProject` (the settings), `OJSourceMap` (a
  source's text).

### OJSourceMap — information holder

- **Knows:** a script's source map: its sources, their text when it
  carries it, and which place of the compiled JavaScript each place of a
  source is.
- **Decides:** where in the script a source's line starts (its next line
  that has any place), and which source's place a place of the script is.

## Cards: Objective-J, the UDCode extension

The mode is `objj`: `.j` files and files named `Jakefile` or ending in
`.jake`. Its commands are in File › New's menus, declared in its
LanguageInfo.plist's `contributes` as a VS Code extension's are: a project
is made from any window, or from none; a class in a Cappuccino project's
window.

### OJUExtension — interfacer

- **Does:** answers UDCode (`UDExtension`): the grammar; `objj-lsp`'s
  command; its build system, debugger and test runners; registers its
  commands as it loads (`OJUCommands`).

### OJUBuildSystem — interfacer (UDBuildSystem)

- **Does:** says whether it builds a folder (`OJProject` says: a project,
  or one with projects in its folders), and gives UDCode the toolchain's
  build and clean commands, what Run starts, and its test runners; for a
  folder that is no project, a scheme for each application in its folders,
  its commands run in its folder. Reads the build's lines with the toolchain's
  `OJBuildOutput`.
- **Collaborates with:** `OJProject`, `OJToolchain`.

### OJUScheme — interfacer (UDScheme)

- **Knows:** its application (`OJProject`).
- **Does:** gives Edit Scheme… its run options as Xcode's editor shows
  them: Info's URL, no arguments, what serves the page as its one
  pre-action; saves them in its application's settings, each value edited
  in their text by UDCode's `UDProject`. UDCode's run options classes are
  made by name, so the extension loads in an UDCode without them.
- **Collaborates with:** `OJProject`, `OJUBuildSystem`, which makes it.

### OJUTestRunner — interfacer (UDTestRunner)

- **Knows:** its Cappuccino projects: the folder, when it is one; else
  those in its folders.
- **Does:** adds the projects' suites and tests to UDCode's catalog (the
  test files' `OJTestCase` subclasses and their `test…` methods, from
  `OJSourceFile`); gives the toolchain's command for some tests or all,
  each project's run in its folder;
  for debugging, that command in the toolchain's debugged environment on a
  free port, and an attach of `objj-dap` to the port; reads the run's
  lines with `OJTestOutput` and marks the catalog.
- **Decides:** that a `.j` file, or what makes a folder a project
  (`Info.plist`, a Jakefile), changing may change which tests there are;
  that a project's `.j` file changing makes the results of all that
  project's tests outdated (they import its sources).
- **Collaborates with:** `OJProject`, `OJToolchain`, `OJSourceFile`.

### OJUBrowserDebugger — interfacer (UDDebugger)

- **Does:** names `objj-dap`, in the bundle, as its adapter and gives its
  launch arguments: the page and the folder it is run in. The test
  runner's attach names it too. Says that a page
  is run as it is (`+programAtPath:`). Run Without Debugging is the same
  launch, with noDebug.

### OJUCommands — interfacer (UDCode's commands)

- **Knows:** the extension's commands, `objj.newProject` and
  `objj.newClass`, and their handlers.
- **Does:** registers them with UDCode's `UDCommandRegistry`; when one is
  run for a window, finds what it needs (the installed toolchain; the
  window's Cappuccino project), says so when there is none, runs its
  dialog on every template, and opens what was made with UDCode's commands:
  a project's folder (`vscode.openFolder`), a class's file (`vscode.open`).
- **Collaborates with:** the dialogs, `OJToolchain`, `OJProject`,
  `UDCommandRegistry`.

### OJUNewProjectDialog, OJUNewClassDialog — controllers

- **Do:** show the templates and the values asked for (a name, a folder; a
  class's name and superclass), the template's problem with what is typed
  under the field it is about, and on Create ask for it to be made:
  `-[OJToolchain makeProjectAtPath:template:error:]`,
  `-[OJProject addClassNamed:superclassName:template:error:]`. What could
  not be made is said under the field its error is about. Each has its XIB
  (`OJUNewProject.xib`, `OJUNewClass.xib`).
- **Collaborate with:** `OJToolchain`, `OJProject`, `OJTemplate`.
