;;; -*- lexical-binding: t; -*-

(require 'quail)

(quail-define-package
  "dpurge-uzb" "UTF-8" "uzb<" t
  "Uzbek input method."
  nil t nil nil nil nil nil nil nil nil t)

(quail-define-rules
("O`" "Ö")
("o`" "ö")
("O``" "Oʻ")
("o``" "oʻ")
("G`" "Ğ")
("g`" "ğ")
("G``" "Gʻ")
("g``" "gʻ")
("S`" "Ş")
("s`" "ş")
("S``" "Sh")
("s``" "sh")
("C`" "Ç")
("c`" "ç")
("C``" "Ch")
("c``" "ch")
)

(provide 'dpurge-uzb)
