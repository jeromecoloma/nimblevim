;; extends

(method_declaration
  name: (name) @method.name) @method.outer

(method_declaration
  body: (compound_statement
    .
    "{"
    _+ @method.inner
    "}"))
