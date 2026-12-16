;;; -*- lexical-binding: t; -*-

(require 'quail)

(quail-define-package
  "dpurge-mnc" "UTF-8" "mnc<" t
  "Manchu input method."
  nil t nil nil nil nil nil nil nil nil t)

(quail-define-rules
 ("a" ?ᠠ)
 ("e" ?ᡝ)
 ("i" ?ᡳ)
 ("I" " ᡳ")
 ("o" ?ᠣ)
 ("u" ?ᡠ)
 ("v" ?ᡡ)
 ("U" ?ᡡ)
 ("i'" ?ᡟ)

 ("n" ?ᠨ)
 ("N" "ᠨ᠌")
 ("ng" ?ᠩ)
 ("k" ?ᡴ)
 ("g" ?ᡤ)
 ("h" ?ᡥ)
 ("b" ?ᠪ)
 ("p" ?ᡦ)
 ("s" ?ᠰ)
 ("S" ?ᡧ)
 ("t" ?ᡨ)
 ("T" "ᡨ᠌")
 ("d" ?ᡩ)
 ("l" ?ᠯ)
 ("m" ?ᠮ)
 ("c" ?ᠴ)
 ("j" ?ᠵ)
 ("y" ?ᠶ)
 ("r" ?ᡵ)
 ("f" ?ᡶ)
 ("w" ?ᠸ)
 ("K" ?ᠺ)
 ("G" ?ᡬ)
 ("H" ?ᡭ)
 ("q" ?ᡮ)
 ("z" ?ᡯ)
 ("Z" ?ᡰ)
 ("R" ?ᡰ)
 ("C" ?ᡱ)
 ("J" ?ᡷ)

 ("," ?᠈)
 ("." ?᠉))

(provide 'dpurge-mnc)
