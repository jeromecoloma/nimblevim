" Without the bash parser (editor.syntax off), the shell syntax colours .env files.
if exists("b:current_syntax")
  finish
endif
runtime! syntax/sh.vim
let b:current_syntax = "dotenv"
