;; An Objective-J file's symbols: its classes, categories and protocols,
;; their instance variables and methods (by selector), and JavaScript's
;; functions and top-level variables.
(objj_class_implementation name: (identifier) @name !category) @symbol.class
(objj_class_implementation name: (identifier) @name category: (identifier) @name) @symbol.class
(objj_protocol_declaration name: (identifier) @name) @symbol.interface
(objj_field_definition name: (identifier) @name) @symbol.field
(objj_method_declaration method_name: (objj_selector_identifier) @name) @symbol.method
(objj_method_declaration (objj_method_parameter_part name_part: (objj_selector_identifier) @selector)+) @symbol.method
(objj_method_definition method_name: (objj_selector_identifier) @name) @symbol.method
(objj_method_definition (objj_method_parameter_part name_part: (objj_selector_identifier) @selector)+) @symbol.method
(function_declaration name: (identifier) @name) @symbol.function
(program (variable_declaration (variable_declarator name: (identifier) @name) @symbol.variable))
(program (lexical_declaration (variable_declarator name: (identifier) @name) @symbol.variable))
(objj_global_declaration name: (identifier) @name) @symbol.variable
(objj_typedef name: (identifier) @name) @symbol.class
