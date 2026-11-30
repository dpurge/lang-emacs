;;; dpurge-lang-fonts.el --- Per-script font configuration -*- lexical-binding: t; -*-

;; One row per ISO 15924 script code.  A row gives the Emacs character
;; scripts (see `char-script-table') it covers and the font to use:
;;   :family  font family name, nil keeps the default family
;;   :height  absolute height in 1/10 pt (like `dpurge-base-font-height'),
;;            nil keeps the default size
;; A row with neither :family nor :height changes nothing.  Edit this
;; table to choose fonts; every DPurge mode shares it through
;; `dpurge-lang-fonts-setup'.

(require 'cl-lib)

(defvar dpurge-lang-fonts-config
  '(("arab" :scripts (arabic) :family nil :height 192)
    ("hebr" :scripts (hebrew) :family nil :height 192)
    ("hans" :scripts (han) :family nil :height 192)
    ("hant" :scripts (han) :family nil :height 192)
    ("jpan" :scripts (han kana) :family nil :height 192)
    ("kore" :scripts (hangul han) :family nil :height 192)
    ("thai" :scripts (thai) :family nil :height 192)
    ("deva" :scripts (devanagari) :family nil :height 192)
    ("cyrl" :scripts (cyrillic) :family nil :height nil)
    ("grek" :scripts (greek) :family nil :height nil)
    ("latn" :scripts (latin) :family nil :height nil)
    ("armn" :scripts (armenian) :family nil :height nil)
    ("geor" :scripts (georgian) :family nil :height nil))
  "Font settings per ISO 15924 script code.")

(defvar-local dpurge-lang-fonts-script-function nil
  "Function returning the script code in effect at a buffer position.
Called with one argument, the position.  Modes set it buffer-locally
(Markdown: the enclosing block's `script='; PhraseForge: the preamble's
`data: script').  It selects among rows that share a character script,
such as the Han rows hans, hant, jpan and kore.  When nil, or when it
returns nil, the first matching row is used.")

(defun dpurge-lang-fonts--face (props)
  "Return a face plist built from the :family and :height of PROPS."
  (let (face)
    (dolist (key '(:family :height))
      (let ((value (plist-get props key)))
        (when value
          (setq face (append face (list key value))))))
    face))

;; Lookup index: Emacs character script -> list of (CODE . FACE) in table
;; order.  Built once per config value so that looking up a character
;; allocates nothing.  Assign a new list to `dpurge-lang-fonts-config'
;; (do not modify it in place) so the index is rebuilt.
(defvar dpurge-lang-fonts--index nil
  "Cons (CONFIG . TABLE) caching the lookup index built from CONFIG.")

(defun dpurge-lang-fonts--index-table ()
  "Return the lookup index for the current `dpurge-lang-fonts-config'."
  (unless (eq (car dpurge-lang-fonts--index) dpurge-lang-fonts-config)
    (let ((table (make-hash-table :test #'eq)))
      (dolist (row (reverse dpurge-lang-fonts-config))
        (let ((entry (cons (car row) (dpurge-lang-fonts--face (cdr row)))))
          (dolist (char-script (plist-get (cdr row) :scripts))
            (puthash char-script (cons entry (gethash char-script table))
                     table))))
      (setq dpurge-lang-fonts--index (cons dpurge-lang-fonts-config table))))
  (cdr dpurge-lang-fonts--index))

(defun dpurge-lang-fonts-for-script (script)
  "Return the font plist (:family, :height) configured for SCRIPT, or nil."
  (dpurge-lang-fonts--face (cdr (assoc script dpurge-lang-fonts-config))))

(defun dpurge-lang-fonts--entries (char)
  "Return the (CODE . FACE) entries of the rows covering CHAR."
  (gethash (aref char-script-table char) (dpurge-lang-fonts--index-table)))

(defun dpurge-lang-fonts--pick (entries script)
  "Return the face of the entry for SCRIPT in ENTRIES, else of the first."
  (cdr (or (and script (assoc script entries)) (car entries))))

(defun dpurge-lang-fonts-face-for-char (char &optional script)
  "Return the face plist for CHAR, or nil when it needs no special font.
SCRIPT is the script code in effect; it picks among rows that share
CHAR's character script.  When nil the first matching row is used."
  (dpurge-lang-fonts--pick (dpurge-lang-fonts--entries char) script))

(defun dpurge-lang-fonts-apply-overlays (beg end)
  "Apply per-script font overlays between BEG and END."
  (save-excursion
    (goto-char beg)
    (remove-overlays beg end 'dpurge-script-font-overlay t)
    (let ((cached-line nil) (cached-script nil))
      (cl-labels ((script-here ()
                  ;; A line never spans two blocks: ask once per line, and
                  ;; only for characters that several rows cover.
                  (let ((line (line-beginning-position)))
                    (unless (eql line cached-line)
                      (setq cached-line line
                            cached-script
                            (and dpurge-lang-fonts-script-function
                                 (funcall dpurge-lang-fonts-script-function
                                          line))))
                    cached-script))
                (face-here ()
                  (let* ((char (char-after))
                         (entries (and char (dpurge-lang-fonts--entries char))))
                    (cond ((null entries) nil)
                          ((null (cdr entries)) (cdar entries))
                          (t (dpurge-lang-fonts--pick entries (script-here)))))))
        (while (< (point) end)
          (let ((face (face-here)))
            (if face
                (let ((start (point)))
                  (while (and (< (point) end)
                              (equal face (face-here)))
                    (forward-char 1))
                  (let ((overlay (make-overlay start (point) nil t nil)))
                    (overlay-put overlay 'dpurge-script-font-overlay t)
                    (overlay-put overlay 'evaporate t)
                    (overlay-put overlay 'face face)))
              (forward-char 1))))))))

(defun dpurge-lang-fonts-fontify (beg end)
  "JIT-lock function applying script fonts between BEG and END."
  (dpurge-lang-fonts-apply-overlays beg end))

(defun dpurge-lang-fonts-setup ()
  "Enable per-script fonts in the current buffer."
  (jit-lock-register #'dpurge-lang-fonts-fontify t)
  (dpurge-lang-fonts-fontify (point-min) (point-max)))

(provide 'dpurge-lang-fonts)

;;; dpurge-lang-fonts.el ends here
