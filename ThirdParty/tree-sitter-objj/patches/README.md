# Patches to tree-sitter-objj

Applied in order by `Scripts/update-grammar.sh` to the grammar at
`UPSTREAM`'s commit, before its parser is generated.

- `0001-untyped-methods-ref-type-subscripts-in-dictionaries.patch`:
  Objective-J the grammar did not read. A method with no return type
  (`- makeModel`, which returns `id`); `@ref` as a type
  (`- (BOOL)save:(@ref)anError`); a subscript as a dictionary literal's key
  or value (`@{ @"count": counts[name] }`).

Not read yet: a selector part named `in` after a conditional expression
(`[self select:a ? b : c in:list]`), which the grammar takes for
JavaScript's `in` operator.
