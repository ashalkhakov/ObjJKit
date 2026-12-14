#!/bin/bash
# The Objective-J grammar's parser (ThirdParty/tree-sitter-objj/src), made
# from its source as ThirdParty/tree-sitter-objj/UPSTREAM pins it, with
# ThirdParty/tree-sitter-objj/patches applied: the grammar's repository
# commits no parser.
#
#   Scripts/update-grammar.sh
#
# Needs git, node and the tree-sitter CLI of UPSTREAM's version. To move the
# grammar, edit UPSTREAM and run this; the mode's queries
# (UDCodeExtension/Resources) name the grammar's nodes, and Tests/ check them.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
dest=$root/ThirdParty/tree-sitter-objj
. "$dest/UPSTREAM"

have=$(tree-sitter --version | awk '{print $2}')
[ "$have" = "$TREE_SITTER_CLI" ] || { echo "update-grammar: tree-sitter $have, UPSTREAM names $TREE_SITTER_CLI" >&2; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fetch() {  # <repository> <commit> <directory>
  git init -q "$3"
  git -C "$3" fetch -q --depth 1 "$1" "$2"
  git -C "$3" checkout -q FETCH_HEAD
}
fetch "$GRAMMAR_REPOSITORY" "$GRAMMAR_COMMIT" "$work/grammar"
# The JavaScript grammar it extends, where its grammar.js requires it.
fetch "$JAVASCRIPT_REPOSITORY" "$JAVASCRIPT_COMMIT" "$work/grammar/node_modules/tree-sitter-javascript"

# What the grammar does not read yet (patches/, in order).
for patch in "$dest"/patches/*.patch; do
  [ -e "$patch" ] || continue
  git -C "$work/grammar" apply "$patch"
  echo "update-grammar: applied $(basename "$patch")"
done

(cd "$work/grammar" && tree-sitter generate --abi "$ABI")
rm -rf "$dest/src"
mkdir -p "$dest/src"
cp "$work/grammar/src/parser.c" "$work/grammar/src/scanner.c" "$dest/src/"
cp -R "$work/grammar/src/tree_sitter" "$dest/src/"
cp "$work/grammar/LICENSE.txt" "$dest/LICENSE.txt"
echo "update-grammar: $dest/src at $GRAMMAR_COMMIT"
