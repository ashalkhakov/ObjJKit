; Objective-J highlights, in the capture names UDCode's theme styles. No
; predicates: UDCode's highlighter evaluates none.

(comment) @comment
(string) @string
(template_string) @string
(system_lib_string) @string
(objj_string_literal) @string
(regex) @regexp
(number) @number
(escape_sequence) @escape

[(true) (false) (null) (undefined)] @constant.builtin
[(this) (super)] @variable.builtin

; Objective-J's directives
[
  "@implementation" "@protocol" "@end" "@class" "@global" "@typedef" "@import"
  "@selector" "@optional" "@required" "@accessors" "@outlet" "@IBOutlet" "@action"
  "@ref" "@deref"
] @keyword
(objj_visibility_specifier) @keyword
(objj_ivar_modifier) @keyword

; JavaScript's keywords
[
  "var" "let" "const" "function" "new" "delete" "typeof" "instanceof" "in" "of"
  "void" "class" "extends" "static" "get" "set" "async" "import" "export" "from" "as"
  "with" "debugger"
] @keyword
[
  "if" "else" "for" "while" "do" "switch" "case" "default" "break" "continue"
  "return" "try" "catch" "finally" "throw" "await" "yield"
] @keyword.control

; Classes, protocols and types
(objj_class_implementation name: (identifier) @type)
(objj_class_implementation superclass: (identifier) @type)
(objj_class_implementation category: (identifier) @namespace)
(objj_protocol_declaration name: (identifier) @type)
(objj_protocol_reference_list (identifier) @type)
(objj_protocol_expression protocol: (identifier) @type)
(objj_class_forward_declaration name: (identifier) @type)
(objj_typedef name: (identifier) @type)
(objj_type (identifier) @type)
(objj_multi_word_type) @type.builtin
(objj_method_type "void" @type.builtin)

; Instance variables and their accessors
(objj_field_definition name: (identifier) @property)
(objj_accessor_attribute (identifier) @attribute)

; Methods: a selector's parts where it is declared, and where it is sent
(objj_method_declaration method_name: (objj_selector_identifier) @function.method)
(objj_method_definition method_name: (objj_selector_identifier) @function.method)
(objj_method_parameter_part name_part: (objj_selector_identifier) @function.method)
(objj_method_parameter_part parameter_name: (identifier) @variable.parameter)
(objj_message_selector (objj_selector_identifier) @function.call)
(objj_message_keyword_argument keyword: (objj_selector_identifier) @function.call)
(objj_selector_name (objj_selector_identifier) @function.call)
["+" "-"] @operator

(objj_global_declaration name: (identifier) @variable)

; Functions
(function_declaration name: (identifier) @function)
(function_expression name: (identifier) @function)
(method_definition name: (property_identifier) @function.method)
(call_expression function: (identifier) @function.call)
(call_expression function: (member_expression property: (property_identifier) @function.call))
(formal_parameters (identifier) @variable.parameter)
(pair key: (property_identifier) @property)

[
  "=" "+=" "-=" "*=" "/=" "%=" "&=" "|=" "^=" "<<=" ">>=" ">>>="
  "==" "===" "!=" "!==" "<" ">" "<=" ">=" "&&" "||" "??"
  "*" "/" "%" "&" "|" "^" "!" "~" "++" "--" "<<" ">>" ">>>" "=>" "?"
] @operator

["(" ")" "[" "]" "{" "}"] @punctuation.bracket
[";" "," "." ":"] @punctuation
