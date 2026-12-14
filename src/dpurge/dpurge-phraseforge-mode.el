;;; dpurge-phraseforge-mode.el --- Major mode for PhraseForge .ff files -*- lexical-binding: t; -*-

;; A PhraseForge file starts with a YAML preamble (lines up to the first
;; blank line) that names the document type and the languages, followed by
;; the body.  The preamble drives the same field/IME switching that
;; the shared field code provides inside Markdown blocks.

(require 'subr-x)
(require 'dpurge-fields)
(require 'dpurge-entries)
(require 'dpurge-lang-fonts)

(defconst dpurge-phraseforge-document-types
  '(("vocabulary" vocabulary nil)
    ("inflection" inflection nil)
    ("dialog" dialog "source")
    ("text" text "source"))
  "Map the preamble `type:' value to (BLOCK-TYPE AS).
BLOCK-TYPE is a `dpurge-field' block type; AS is the markdown `as='
variant (nil when the type has none).  Types missing here are parsed but
get no field editing.")

(defun dpurge-phraseforge--unquote (value)
  "Return VALUE without a trailing `# comment', whitespace or matching quotes."
  (let ((trimmed (string-trim value)))
    (cond
     ((string-match
       "\\`\\([\"']\\)\\(.*?\\)\\1\\(?:[ \t]+#.*\\)?\\'" trimmed)
      (match-string 2 trimmed))
     ((string-prefix-p "#" trimmed) "")
     (t (string-trim-right
         (replace-regexp-in-string "[ \t]+#.*\\'" "" trimmed))))))

(defun dpurge-phraseforge--parse-preamble ()
  "Parse the YAML preamble of the current buffer.

The preamble is the run of lines before the first blank line.  Returns
a plist with :type, :lang, :script (from `data:'), :translation-lang,
:translation-script (from `translation:') and :end, the buffer position
where the body starts."
  (save-excursion
    (goto-char (point-min))
    (let ((end (if (re-search-forward "^[ \t]*$" nil t)
                   (match-beginning 0)
                 (1+ (point-max))))
          section type lang script translation-lang translation-script)
      (dolist (line (split-string
                     (buffer-substring-no-properties
                      (point-min) (min end (point-max)))
                     "\n"))
        (cond
         ((string-match "\\`\\([[:alnum:]_-]+\\):[ \t]*\\(.*\\)\\'" line)
          (setq section (match-string 1 line))
          (when (equal section "type")
            (setq type (dpurge-phraseforge--unquote (match-string 2 line)))))
         ((string-match
           "\\`[ \t]+\\(language\\|script\\):[ \t]*\\(.*\\)\\'" line)
          (let ((key (match-string 1 line))
                (value (dpurge-phraseforge--unquote (match-string 2 line))))
            (cond
             ((and (equal section "data") (equal key "language"))
              (setq lang value))
             ((and (equal section "data") (equal key "script"))
              (setq script value))
             ((and (equal section "translation") (equal key "language"))
              (setq translation-lang value))
             ((and (equal section "translation") (equal key "script"))
              (setq translation-script value)))))))
      (list :type type :lang lang :script script
            :translation-lang translation-lang
            :translation-script translation-script
            :end end))))

(defvar-local dpurge-phraseforge--preamble-cache nil
  "Parsed preamble of the current buffer, or nil when it must be re-parsed.")

(defun dpurge-phraseforge--invalidate-preamble (beg _end _length)
  "Drop the cached preamble when a change at BEG touches it."
  (when (and dpurge-phraseforge--preamble-cache
             (<= beg (plist-get dpurge-phraseforge--preamble-cache :end)))
    (setq dpurge-phraseforge--preamble-cache nil)))

(defun dpurge-phraseforge-parse-preamble ()
  "Return the parsed preamble of the current buffer (see `--parse-preamble').
The result is cached until a change touches the preamble."
  (or dpurge-phraseforge--preamble-cache
      (setq dpurge-phraseforge--preamble-cache
            (dpurge-phraseforge--parse-preamble))))

(defun dpurge-phraseforge-separator-line-p ()
  "Return non-nil when point is on a `=== N ===' separator line."
  (save-excursion
    (beginning-of-line)
    (looking-at-p "===")))

(defun dpurge-phraseforge-comment-line-p ()
  "Return non-nil when point is on a `//' comment line."
  (save-excursion
    (forward-line 0)
    (looking-at-p "[ \t]*//")))

(defun dpurge-phraseforge-inert-line-p (block-type)
  "Return non-nil when point's line gets no block state for BLOCK-TYPE.
Inflection tables never do: their lines without a field keep the block
(and its keys) and only drop the field state, see
`dpurge-phraseforge-update-block-mode'."
  (and (not (eq block-type 'inflection))
       (or (dpurge-phraseforge-separator-line-p)
           (and (eq block-type 'vocabulary)
                (dpurge-phraseforge-comment-line-p)))))

(defun dpurge-phraseforge-drop-field-editing ()
  "Turn off the input method and font of the previous field."
  (when current-input-method
    (deactivate-input-method))
  (setq-local dpurge-field-current-input-method nil)
  (setq-local dpurge-field-current-font nil))

(defun dpurge-phraseforge-update-block-mode ()
  "Update field editing state from the preamble and point position."
  (when (derived-mode-p 'dpurge-phraseforge-mode)
    (let* ((meta (dpurge-phraseforge-parse-preamble))
           (document-type (cdr (assoc (plist-get meta :type)
                                      dpurge-phraseforge-document-types)))
           (block-type (car document-type)))
      (if (or (null block-type)
              (< (point) (plist-get meta :end))
              (dpurge-phraseforge-inert-line-p block-type))
          (progn
            (when dpurge-field-edit-mode
              (dpurge-field-edit-mode -1))
            (when current-input-method
              (deactivate-input-method))
            (dpurge-field-clear-structured-state))
        (setq-local dpurge-field-translation-lang
                    (plist-get meta :translation-lang))
        (setq-local dpurge-field-translation-script
                    (plist-get meta :translation-script))
        (dpurge-field-apply-current-block
         (list :type block-type
               :as (cadr document-type)
               :lang (plist-get meta :lang)
               :script (plist-get meta :script)))
        (unless dpurge-field-current-field-state
          (dpurge-phraseforge-drop-field-editing))))))

(defun dpurge-phraseforge-script-at-position (_position)
  "Return the preamble's `data: script', the same for the whole file."
  (plist-get (dpurge-phraseforge-parse-preamble) :script))

(define-derived-mode dpurge-phraseforge-mode text-mode "PhraseForge"
  "Major mode for editing PhraseForge `.ff' files."
  (setq dpurge-phraseforge--preamble-cache nil)
  (add-hook 'after-change-functions #'dpurge-phraseforge--invalidate-preamble nil t)
  (add-hook 'post-command-hook #'dpurge-phraseforge-update-block-mode nil t)
  (dpurge-phraseforge-update-block-mode)
  (setq-local dpurge-lang-fonts-script-function
              #'dpurge-phraseforge-script-at-position)
  (dpurge-lang-fonts-setup))

(define-key dpurge-phraseforge-mode-map (kbd "TAB") #'dpurge-field-tab)
(define-key dpurge-phraseforge-mode-map (kbd "<tab>") #'dpurge-field-tab)
(define-key dpurge-phraseforge-mode-map (kbd "C-c d") #'dpurge-vocabulary-lookup)

(provide 'dpurge-phraseforge-mode)

;;; dpurge-phraseforge-mode.el ends here
