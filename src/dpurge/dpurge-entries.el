;;; dpurge-entries.el --- Entry parsing and navigation for DPurge -*- lexical-binding: t; -*-

;; Shared by every DPurge mode: the edit minor mode, vocabulary / models /
;; questions / parallel entry parsing, TAB navigation between fields and
;; dictionary lookup.  Free of Markdown specifics.

(require 'subr-x)
(require 'dpurge-fields)
(require 'dpurge-dictionary)

(defvar dpurge-field-edit-mode-map
  (let ((map (make-sparse-keymap)))
    (define-key map (kbd "TAB") #'dpurge-field-tab-dispatch)
    (define-key map (kbd "M-RET") #'dpurge-field-meta-ret)
    map)
  "Keymap for `dpurge-field-edit-mode'.")

(define-minor-mode dpurge-field-edit-mode
  "Minor mode active while editing structured entries (vocabulary, models, ...)."
  :lighter " Fields"
  :keymap dpurge-field-edit-mode-map)

(defun dpurge-field-text-field-for-as (as)
  "Return the logical field for text block variant AS."
  (cond
   ((equal as "source") 'phrase)
   ((equal as "transcription") 'transcription)
   ((equal as "translation") 'translation)
   ((equal as "grammar") 'grammar)
   (t nil)))

(defun dpurge-parallel-current-field ()
  "Return the current field within a parallel/parallel-dialog block by
scanning backward.

Counts lone `---' separator lines above point's line since the
nearest record start (`===' line or `{start-parallel...}' opener --
the `[^}]*' wildcard also matches `{start-parallel-dialog...}', so
this covers both block types with no separate regex).  Returns
`phrase', `translation', or `transcription'."
  (save-excursion
    (let* ((line-start (line-beginning-position))
           (boundary
            (progn
              (goto-char line-start)
              (if (re-search-backward
                   "^===$\\|^{start-parallel[^}]*}$"
                   nil t)
                  (line-beginning-position 2)
                (point-min))))
           (count 0))
      (save-excursion
        (goto-char boundary)
        (while (< (point) line-start)
          (when (looking-at "^---$")
            (setq count (1+ count)))
          (forward-line 1)))
      (pcase (min count 2)
        (0 'phrase)
        (1 'translation)
        (_ 'transcription)))))

;;; Inflection tables (`type: inflection' in PhraseForge files)

(defun dpurge-inflection-entry-start ()
  "Return the position where the entry around point starts looking upward.
This is the line after the nearest preceding `===' line, else the line
after the first blank line (the end of the preamble), else `point-min'."
  (save-excursion
    (forward-line 0)
    (if (re-search-backward "^===" nil t)
        (line-beginning-position 2)
      (goto-char (point-min))
      (if (re-search-forward "^[ \t]*$" nil t)
          (line-beginning-position 2)
        (point-min)))))

(defun dpurge-inflection-content-line-p ()
  "Return non-nil when the current line is not blank, a comment or a `##' line."
  (save-excursion
    (forward-line 0)
    (not (looking-at-p "[ \t]*\\(?:$\\|//\\|##\\)"))))

(defun dpurge-inflection-line-kind ()
  "Return the kind of the current line of an inflection table.
One of `id' (`=== id ==='), `comment', `blank', `block' (`## ...'),
`lemma' (first content line after an `===' line) or `form'."
  (save-excursion
    (forward-line 0)
    (cond
     ((looking-at-p "===") 'id)
     ((looking-at-p "[ \t]*//") 'comment)
     ((looking-at-p "[ \t]*$") 'blank)
     ((looking-at-p "[ \t]*##") 'block)
     (t
      (let ((start (dpurge-inflection-entry-start))
            (kind 'lemma))
        (while (and (eq kind 'lemma) (> (point) start))
          (forward-line -1)
          (when (and (>= (point) start) (dpurge-inflection-content-line-p))
            (setq kind 'form)))
        kind)))))

(defun dpurge-inflection-current-field ()
  "Return the field at point in an inflection table, or nil for none."
  (let ((pt (point)))
    (pcase (dpurge-inflection-line-kind)
      ('id (save-excursion
             (forward-line 0)
             (and (looking-at "=== \\(.+\\) ===[ \t]*$")
                  (<= (match-beginning 1) pt (match-end 1))
                  'phrase)))
      ('block (save-excursion
                (forward-line 0)
                (and (looking-at "[ \t]*## ?")
                     (>= pt (match-end 0))
                     'grammar)))
      ('lemma (dpurge-vocabulary-point-field (dpurge-vocabulary-line-info)))
      ('form (dpurge-vocabulary-point-field (dpurge-vocabulary-line-info t)))
      ('blank 'phrase)
      (_ nil))))

(defun dpurge-inflection-new-line (&optional tags)
  "Open a new empty form line below the current inflection line.
With TAGS, open a `## ' line instead.  Return non-nil when a line was
opened; comment and blank lines are left alone."
  (when (memq (dpurge-inflection-line-kind) '(id lemma form block))
    (end-of-line)
    (insert "\n" (if tags "## " ""))
    (dpurge-field-setup-field-editing (if tags 'grammar 'phrase))
    t))

(defun dpurge-inflection-tab ()
  "TAB in an inflection table: cycle fields, or move by line kind."
  (pcase (dpurge-inflection-line-kind)
    ((or 'lemma 'form) (dpurge-vocabulary-next-field))
    ('block (end-of-line))
    ('id (forward-line 1))
    (_ (indent-for-tab-command))))

(defun dpurge-field-current-field ()
  "Return the current editable field based on block type and point."
  (cond
   ((eq dpurge-field-block-type 'vocabulary)
    (dpurge-vocabulary-point-field (dpurge-vocabulary-line-info)))
   ((eq dpurge-field-block-type 'inflection)
    (dpurge-inflection-current-field))
   ((eq dpurge-field-block-type 'models)
    (dpurge-model-point-field (dpurge-model-line-info)))
   ((eq dpurge-field-block-type 'questions)
    (dpurge-questions-point-field (dpurge-questions-line-info)))
   ((memq dpurge-field-block-type '(text dialog))
    (dpurge-field-text-field-for-as dpurge-field-block-as))
   ((memq dpurge-field-block-type '(parallel parallel-dialog))
    (dpurge-parallel-current-field))
   (t nil)))

(defun dpurge-field-apply-current-block (block)
  "Apply BLOCK metadata and field setup to the current buffer."
  (let ((type (plist-get block :type))
        (lang (plist-get block :lang))
        (script (plist-get block :script))
        (as (plist-get block :as)))
    (setq-local dpurge-field-block-type type)
    (setq-local dpurge-field-block-lang lang)
    (setq-local dpurge-field-block-script script)
    (setq-local dpurge-field-block-as as)
    (if (dpurge-field-structured-block-p type)
        (unless dpurge-field-edit-mode
          (dpurge-field-edit-mode 1))
      (when dpurge-field-edit-mode
        (dpurge-field-edit-mode -1)))
    (let ((field (dpurge-field-current-field)))
      (unless (eq field dpurge-field-current-field-state)
        (dpurge-field-setup-field-editing field)))))

(defun dpurge-vocabulary-region-empty-p (start end)
  "Return non-nil when buffer text between START and END is only whitespace."
  (string-empty-p (string-trim (buffer-substring-no-properties start end))))

(defun dpurge-vocabulary-line-info (&optional form-p)
  "Return parsed field positions for the current vocabulary line.
With FORM-P, parse an inflection form line instead: it has no
translation, so `=' is ordinary phrase text and notes `(..)' follow the
transcription directly."
  (save-excursion
    (let* ((line-start (line-beginning-position))
           (line-end (line-end-position))
           (content-end (save-excursion
                          (goto-char line-end)
                          (skip-chars-backward " \t" line-start)
                          (point)))
           (pos line-start)
           phrase grammar transcription translation notes)
      (goto-char line-start)
      (skip-chars-forward " \t" content-end)
      (setq pos (point))
      (let ((phrase-end pos))
        (while (and (< phrase-end content-end)
                    (not (memq (char-after phrase-end)
                               (if form-p '(123 91 40) '(123 91 61 40)))))
          (setq phrase-end (1+ phrase-end)))
        (when (> phrase-end pos)
          (setq phrase (cons pos phrase-end)))
        (setq pos phrase-end))
      (goto-char pos)
      (skip-chars-forward " \t" content-end)
      (setq pos (point))
      (when (eq (char-after pos) 123)
        (let ((close (save-excursion
                       (goto-char (1+ pos))
                       (search-forward "}" line-end t))))
          (when close
            (setq grammar (cons (1+ pos) (1- close)))
            (setq pos close))))
      (goto-char pos)
      (skip-chars-forward " \t" content-end)
      (setq pos (point))
      (when (eq (char-after pos) 91)
        (let ((close (save-excursion
                       (goto-char (1+ pos))
                       (search-forward "]" line-end t))))
          (when close
            (setq transcription (cons (1+ pos) (1- close)))
            (setq pos close))))
      (goto-char pos)
      (skip-chars-forward " \t" content-end)
      (setq pos (point))
      (when (and form-p (eq (char-after pos) 40))
        (let ((close (save-excursion
                       (goto-char (1+ pos))
                       (search-forward ")" line-end t))))
          (when close
            (setq notes (cons pos close)))))
      (when (and (not form-p) (eq (char-after pos) 61))
        (let* ((translation-start (progn
                                    (goto-char (1+ pos))
                                    (skip-chars-forward " \t" content-end)
                                    (point)))
               (notes-open (save-excursion
                             (goto-char translation-start)
                             (when (search-forward "(" line-end t)
                               (1- (point)))))
               (notes-close (and notes-open
                                 (save-excursion
                                   (goto-char (1+ notes-open))
                                   (search-forward ")" line-end t)))))
          (setq translation (cons translation-start
                                  (or (and notes-open (1- notes-open)) content-end)))
          (when notes-close
            (setq notes (cons notes-open notes-close)))))
      (list :line-start line-start :line-end line-end :content-end content-end
            'phrase phrase 'grammar grammar 'transcription transcription
            'translation translation 'notes notes))))

(defun dpurge-vocabulary-point-field (info)
  "Return the vocabulary field at point using INFO."
  (let ((pt (point))
        (phrase (plist-get info 'phrase))
        (grammar (plist-get info 'grammar))
        (transcription (plist-get info 'transcription))
        (translation (plist-get info 'translation))
        (notes (plist-get info 'notes))
        (content-end (plist-get info :content-end)))
    (cond
     ((<= content-end (line-beginning-position)) 'phrase)
     ((and notes (<= (car notes) pt) (<= pt (cdr notes))) 'notes)
     ((and translation (<= (car translation) pt)
           (<= pt (if notes (car notes) (line-end-position)))) 'translation)
     ((and grammar (<= (1- (car grammar)) pt) (<= pt (1+ (cdr grammar)))) 'grammar)
     ((and transcription (<= (1- (car transcription)) pt)
           (<= pt (1+ (cdr transcription)))) 'transcription)
     ((and phrase (<= (car phrase) pt) (<= pt (cdr phrase))) 'phrase)
     ((and grammar (< pt (1- (car grammar)))) 'phrase)
     ((and transcription (< pt (1- (car transcription)))) 'grammar)
     ((and translation (< pt (car translation))) 'transcription)
     ((and notes (< pt (car notes))) 'translation)
     (t 'phrase))))

(defun dpurge-questions-line-info ()
  "Return parsed field positions for the current questions line."
  (save-excursion
    (let* ((line-start (line-beginning-position))
           (line-end (line-end-position))
           (content-end (save-excursion
                          (goto-char line-end)
                          (skip-chars-backward " \t" line-start)
                          (point)))
           (pos line-start)
           question question-transcription answer answer-transcription)
      (goto-char line-start)
      (skip-chars-forward " \t" content-end)
      (setq pos (point))
      (let ((question-end pos))
        (while (and (< question-end content-end)
                    (not (memq (char-after question-end) '(91 61))))
          (setq question-end (1+ question-end)))
        (when (> question-end pos)
          (setq question (cons pos question-end)))
        (setq pos question-end))
      (goto-char pos)
      (skip-chars-forward " \t" content-end)
      (setq pos (point))
      (when (eq (char-after pos) 91)
        (let ((close (save-excursion
                       (goto-char (1+ pos))
                       (search-forward "]" line-end t))))
          (when close
            (setq question-transcription (cons (1+ pos) (1- close)))
            (setq pos close))))
      (goto-char pos)
      (skip-chars-forward " \t" content-end)
      (setq pos (point))
      (when (eq (char-after pos) 61)
        (let ((answer-start (progn
                              (goto-char (1+ pos))
                              (skip-chars-forward " \t" content-end)
                              (point))))
          (setq pos answer-start)
          (let ((answer-end pos))
            (while (and (< answer-end content-end)
                        (not (eq (char-after answer-end) 91)))
              (setq answer-end (1+ answer-end)))
            (setq answer (cons pos answer-end))
            (setq pos answer-end))))
      (goto-char pos)
      (skip-chars-forward " \t" content-end)
      (setq pos (point))
      (when (eq (char-after pos) 91)
        (let ((close (save-excursion
                       (goto-char (1+ pos))
                       (search-forward "]" line-end t))))
          (when close
            (setq answer-transcription (cons (1+ pos) (1- close))))))
      (list :line-start line-start :line-end line-end :content-end content-end
            'question question 'question-transcription question-transcription
            'answer answer 'answer-transcription answer-transcription))))

(defun dpurge-questions-point-field (info)
  "Return the questions field at point using INFO."
  (let ((pt (point))
        (question (plist-get info 'question))
        (question-transcription (plist-get info 'question-transcription))
        (answer (plist-get info 'answer))
        (answer-transcription (plist-get info 'answer-transcription))
        (content-end (plist-get info :content-end)))
    (cond
     ((<= content-end (line-beginning-position)) 'question)
     ((and answer-transcription (<= (1- (car answer-transcription)) pt)
           (<= pt (1+ (cdr answer-transcription)))) 'answer-transcription)
     ((and answer (<= (car answer) pt)
           (<= pt (if answer-transcription (1- (car answer-transcription)) (line-end-position)))) 'answer)
     ((and question-transcription (<= (1- (car question-transcription)) pt)
           (<= pt (1+ (cdr question-transcription)))) 'question-transcription)
     ((and question (<= (car question) pt) (<= pt (cdr question))) 'question)
     ((and question-transcription (< pt (1- (car question-transcription)))) 'question)
     ((and answer (< pt (car answer))) 'question-transcription)
     ((and answer-transcription (< pt (1- (car answer-transcription)))) 'answer)
     (t 'question))))

(defun dpurge-model-line-info ()
  "Return parsed field positions for the current models line."
  (save-excursion
    (let* ((line-start (line-beginning-position))
           (line-end (line-end-position))
           (content-end (save-excursion
                          (goto-char line-end)
                          (skip-chars-backward " \t" line-start)
                          (point)))
           (pos line-start)
           phrase transcription translation notes)
      (goto-char line-start)
      (skip-chars-forward " \t" content-end)
      (setq pos (point))
      (let ((phrase-end pos))
        (while (and (< phrase-end content-end)
                    (not (memq (char-after phrase-end) '(91 61 40))))
          (setq phrase-end (1+ phrase-end)))
        (when (> phrase-end pos)
          (setq phrase (cons pos phrase-end)))
        (setq pos phrase-end))
      (goto-char pos)
      (skip-chars-forward " \t" content-end)
      (setq pos (point))
      (when (eq (char-after pos) 91)
        (let ((close (save-excursion
                       (goto-char (1+ pos))
                       (search-forward "]" line-end t))))
          (when close
            (setq transcription (cons (1+ pos) (1- close)))
            (setq pos close))))
      (goto-char pos)
      (skip-chars-forward " \t" content-end)
      (setq pos (point))
      (when (eq (char-after pos) 61)
        (let* ((translation-start (progn
                                    (goto-char (1+ pos))
                                    (skip-chars-forward " \t" content-end)
                                    (point)))
               (notes-open (save-excursion
                             (goto-char translation-start)
                             (when (search-forward "(" line-end t)
                               (1- (point)))))
               (notes-close (and notes-open
                                 (save-excursion
                                   (goto-char (1+ notes-open))
                                   (search-forward ")" line-end t)))))
          (setq translation (cons translation-start
                                  (or (and notes-open (1- notes-open)) content-end)))
          (when notes-close
            (setq notes (cons notes-open notes-close)))))
      (list :line-start line-start :line-end line-end :content-end content-end
            'phrase phrase 'transcription transcription
            'translation translation 'notes notes))))

(defun dpurge-model-point-field (info)
  "Return the models field at point using INFO."
  (let ((pt (point))
        (phrase (plist-get info 'phrase))
        (transcription (plist-get info 'transcription))
        (translation (plist-get info 'translation))
        (notes (plist-get info 'notes))
        (content-end (plist-get info :content-end)))
    (cond
     ((<= content-end (line-beginning-position)) 'phrase)
     ((and notes (<= (car notes) pt) (<= pt (cdr notes))) 'notes)
     ((and translation (<= (car translation) pt)
           (<= pt (if notes (car notes) (line-end-position)))) 'translation)
     ((and transcription (<= (1- (car transcription)) pt)
           (<= pt (1+ (cdr transcription)))) 'transcription)
     ((and phrase (<= (car phrase) pt) (<= pt (cdr phrase))) 'phrase)
     ((and transcription (< pt (1- (car transcription)))) 'phrase)
     ((and translation (< pt (car translation))) 'transcription)
     ((and notes (< pt (car notes))) 'translation)
     (t 'phrase))))

(defun dpurge-field-move-to-existing-field (info field)
  "Move point into existing FIELD using INFO and set editing context."
  (let ((region (plist-get info field)))
    (goto-char
     (pcase field
       ('phrase (if region (car region) (plist-get info :line-start)))
       ('notes (1+ (car region)))
       (_ (car region)))))
  (dpurge-field-setup-field-editing field))

(defun dpurge-field-insert-missing-field (type info field)
  "Insert missing FIELD for block TYPE using INFO and enter it."
  (delete-region (plist-get info :content-end) (plist-get info :line-end))
  (goto-char (plist-get info :content-end))
  (pcase-let* ((`(,with-prefix ,without-prefix ,with-offset ,without-offset)
                (dpurge-field-field-template type field))
               (text (if (or (plist-get info 'phrase)
                             (plist-get info 'question))
                         with-prefix
                       without-prefix))
               (offset (if (string-prefix-p " " text)
                           (or with-offset (length text))
                         (or without-offset (length text)))))
    (dpurge-vocabulary-insert-and-enter text offset field)))

(defun dpurge-vocabulary-field-empty-p (field info)
  "Return non-nil when FIELD in INFO is present and empty."
  (pcase field
    ('grammar
     (let ((region (plist-get info 'grammar)))
       (and region (dpurge-vocabulary-region-empty-p (car region) (cdr region)))))
    ((or 'transcription 'question-transcription 'answer-transcription)
     (let ((region (plist-get info field)))
       (and region (dpurge-vocabulary-region-empty-p (car region) (cdr region)))))
    ('notes
     (let ((region (plist-get info 'notes)))
       (and region (dpurge-vocabulary-region-empty-p (1+ (car region)) (1- (cdr region))))))
    (_ nil)))

(defun dpurge-vocabulary-delete-empty-field (field info)
  "Delete FIELD from current line when it is empty according to INFO."
  (pcase field
    ('grammar
     (let ((region (plist-get info 'grammar)))
       (when region
         (save-excursion
           (goto-char (1- (car region)))
           (skip-chars-backward " \t" (plist-get info :line-start))
           (delete-region (point) (1+ (cdr region)))))))
    ('transcription
     (let ((region (plist-get info 'transcription)))
       (when region
         (save-excursion
           (goto-char (1- (car region)))
           (skip-chars-backward " \t" (plist-get info :line-start))
           (delete-region (point) (1+ (cdr region)))))))
    ('question-transcription
     (let ((region (plist-get info 'question-transcription)))
       (when region
         (save-excursion
           (goto-char (1- (car region)))
           (skip-chars-backward " \t" (plist-get info :line-start))
           (delete-region (point) (1+ (cdr region)))))))
    ('answer-transcription
     (let ((region (plist-get info 'answer-transcription)))
       (when region
         (save-excursion
           (goto-char (1- (car region)))
           (skip-chars-backward " \t" (plist-get info :line-start))
           (delete-region (point) (1+ (cdr region)))))))
    ('notes
     (let ((region (plist-get info 'notes)))
       (when region
         (save-excursion
           (goto-char (car region))
           (skip-chars-backward " \t" (plist-get info :line-start))
           (delete-region (point) (cdr region))))))))

(defun dpurge-vocabulary-insert-and-enter (text offset field)
  "Insert TEXT, move to OFFSET within it, and set FIELD editing context."
  (let ((start (point)))
    (insert text)
    (goto-char (+ start offset))
    (dpurge-field-setup-field-editing field)))

(defun dpurge-vocabulary-insert-missing-field (field info)
  "Insert missing FIELD using INFO and enter it."
  (delete-region (plist-get info :content-end) (plist-get info :line-end))
  (goto-char (plist-get info :content-end))
  (pcase field
    ('grammar
     (let ((text (if (plist-get info 'phrase) " {}" "{}")))
       (dpurge-vocabulary-insert-and-enter text (if (string-prefix-p " " text) 2 1) 'grammar)))
    ('transcription
     (let ((text (if (or (plist-get info 'phrase) (plist-get info 'grammar)) " []" "[]")))
       (dpurge-vocabulary-insert-and-enter text (if (string-prefix-p " " text) 2 1) 'transcription)))
    ('translation
     (let ((text (if (or (plist-get info 'phrase) (plist-get info 'grammar) (plist-get info 'transcription)) " = " "= ")))
       (dpurge-vocabulary-insert-and-enter text (length text) 'translation)))
    ('notes
     (let ((text (if (> (plist-get info :content-end) (plist-get info :line-start)) " ()" "()")))
       (dpurge-vocabulary-insert-and-enter text (if (string-prefix-p " " text) 2 1) 'notes)))))

(defun dpurge-vocabulary-move-to-existing (field info)
  "Move point into existing FIELD using INFO and set editing context."
  (pcase field
    ('phrase (let ((region (plist-get info 'phrase)))
               (goto-char (if region (car region) (plist-get info :line-start)))))
    ('grammar (goto-char (car (plist-get info 'grammar))))
    ('transcription (goto-char (car (plist-get info 'transcription))))
    ('translation (goto-char (car (plist-get info 'translation))))
    ('notes (goto-char (1+ (car (plist-get info 'notes))))))
  (dpurge-field-setup-field-editing field))

(defun dpurge-parallel-new-record ()
  "Finish the current parallel record and start a new one.

Inserts a lone `===' separator at the end of the current field
(regardless of where point sits within the field) and enters the
new source field (`phrase').  Guards on block type so it is safe
to call from the M-RET dispatcher.  Shared by `parallel' and
`parallel-dialog', which use the identical row/field grammar."
  (unless (memq dpurge-field-block-type '(parallel parallel-dialog))
    (user-error "Not inside a parallel block"))
  (let* ((fstart (dpurge-parallel-field-start))
         (fend (dpurge-parallel-field-end fstart)))
    (goto-char fend)
    (insert "\n\n===\n\n")
    (dpurge-field-setup-field-editing 'phrase)))

(defun dpurge-field-meta-ret (&optional tags)
  "M-RET dispatcher: new record in parallel blocks, new line in inflection
tables (a `## ' line with prefix argument TAGS), fallthrough elsewhere."
  (interactive "P")
  (cond
   ((memq dpurge-field-block-type '(parallel parallel-dialog))
    (dpurge-parallel-new-record))
   ((and (eq dpurge-field-block-type 'inflection)
         (dpurge-inflection-new-line tags)))
   (t
    (let* ((dpurge-field-edit-mode nil)
           (command (key-binding (kbd "M-RET"))))
      ;; Some modes (e.g. `text-mode') bind nothing to M-RET.
      (when (commandp command)
        (call-interactively command))))))

(defun dpurge-parallel-field-end (field-start)
  "Return the position at the end of the parallel field that begins at FIELD-START.

Scans forward from FIELD-START to just before the next lone `---',
`===' separator, or `{end-parallel}'/`{end-parallel-dialog}' line.  The
returned position is the end of the last content line of the current
field, regardless of where point currently sits within the field."
  (save-excursion
    (goto-char field-start)
    (let ((result field-start))
      (while (and (not (eobp))
                  (not (looking-at "^---$"))
                  (not (looking-at "^===$"))
                  (not (looking-at "^{end-parallel}$\\|^{end-parallel-dialog}$")))
        (setq result (line-end-position))
        (forward-line 1))
      result)))

(defun dpurge-parallel-field-start ()
  "Return the start of the current parallel field.

Scans backward to the nearest record start or block opener, then
forward past the `---' separators already crossed, landing on the
first line of the current field."
  (save-excursion
    (let* ((line-start (line-beginning-position))
           (boundary
            (progn
              (goto-char line-start)
              (if (re-search-backward
                   "^===$\\|^{start-parallel[^}]*}$"
                   nil t)
                  (line-beginning-position 2)
                (point-min))))
           (count 0)
           (pos boundary))
      (save-excursion
        (goto-char boundary)
        (while (< (point) line-start)
          (when (looking-at "^---$")
            (setq count (1+ count)))
          (forward-line 1)))
      (setq count (min count 2))
      ;; Now walk forward from boundary past `count' separators to find field start
      (goto-char pos)
      (let ((remaining count))
        (while (and (> remaining 0) (not (eobp)))
          (when (looking-at "^---$")
            (setq remaining (1- remaining))
            (forward-line 1)
            (setq pos (point)))
          (unless (looking-at "^---$")
            (forward-line 1))))
      pos)))

(defun dpurge-parallel-next-field ()
  "Advance to the next field in a parallel block, inserting `---' as needed."
  (unless (memq dpurge-field-block-type '(parallel parallel-dialog))
    (user-error "Not inside a parallel block"))
  (let* ((field (dpurge-parallel-current-field))
         (next (dpurge-field-next-field-name dpurge-field-block-type field))
         (fstart (dpurge-parallel-field-start))
         (fend (dpurge-parallel-field-end fstart)))
    (if (eq next 'done)
        ;; Code-review fix: `dpurge-field-finish-field-editing' is SHARED
        ;; with vocabulary/models/questions and moves to (line-end-position)
        ;; of point's OWN line -- correct for those single-line fields, but
        ;; wrong for parallel's (possibly multi-line) transcription: it would
        ;; leave point mid-field instead of at the field's real end. Move to
        ;; the real field end first (no shared-function behavior change).
        (progn
          (goto-char fend)
          (dpurge-field-setup-field-editing 'done))
      (progn
        (goto-char fend)
        (insert "\n---\n")
        (dpurge-field-setup-field-editing next)))))

(defun dpurge-vocabulary-next-field-name (field form-p)
  "Return the field after FIELD; inflection form lines (FORM-P) skip translation."
  (let ((next (dpurge-field-next-field-name 'vocabulary field)))
    (if (and form-p (eq next 'translation)) 'notes next)))

(defun dpurge-vocabulary-next-field ()
  "Move to the next vocabulary field, inserting syntax as needed.
Also used for lemma and form lines of inflection tables."
  (interactive)
  (unless (memq dpurge-field-block-type '(vocabulary inflection))
    (user-error "Not inside a vocabulary block"))
  (let* ((form-p (and (eq dpurge-field-block-type 'inflection)
                      (eq (dpurge-inflection-line-kind) 'form)))
         (info (dpurge-vocabulary-line-info form-p))
         (field (dpurge-vocabulary-point-field info)))
    (when (dpurge-vocabulary-field-empty-p field info)
      (pcase field
        ((or 'grammar 'transcription)
         (dpurge-vocabulary-delete-empty-field field info)
         (setq info (dpurge-vocabulary-line-info form-p))
         (let ((next (dpurge-vocabulary-next-field-name field form-p)))
           (if (plist-get info next)
               (dpurge-vocabulary-move-to-existing next info)
             (dpurge-vocabulary-insert-missing-field next info)))
         (setq field nil))
        ('notes
         (dpurge-vocabulary-delete-empty-field 'notes info)
         (dpurge-field-finish-field-editing)
         (setq field nil))))
    (when field
      (let ((next (dpurge-vocabulary-next-field-name field form-p)))
        (if (eq next 'done)
            (dpurge-field-finish-field-editing)
          (if (plist-get info next)
              (dpurge-vocabulary-move-to-existing next info)
            (dpurge-vocabulary-insert-missing-field next info)))))))

(defun dpurge-model-next-field ()
  "Move to the next models field, inserting syntax as needed."
  (interactive)
  (unless (eq dpurge-field-block-type 'models)
    (user-error "Not inside a models block"))
  (let* ((info (dpurge-model-line-info))
         (field (dpurge-model-point-field info)))
    (when (dpurge-vocabulary-field-empty-p field info)
      (pcase field
        ('transcription
         (dpurge-vocabulary-delete-empty-field 'transcription info)
         (setq info (dpurge-model-line-info))
         (let ((next (dpurge-field-next-field-name 'models field)))
           (if (plist-get info next)
               (dpurge-field-move-to-existing-field info next)
             (dpurge-field-insert-missing-field 'models info next)))
         (setq field nil))
        ('notes
         (dpurge-vocabulary-delete-empty-field 'notes info)
         (dpurge-field-finish-field-editing)
         (setq field nil))))
    (when field
      (let ((next (dpurge-field-next-field-name 'models field)))
        (if (eq next 'done)
            (dpurge-field-finish-field-editing)
          (if (plist-get info next)
              (dpurge-field-move-to-existing-field info next)
            (dpurge-field-insert-missing-field 'models info next)))))))

(defun dpurge-questions-next-field ()
  "Move to the next questions field, inserting syntax as needed."
  (interactive)
  (unless (eq dpurge-field-block-type 'questions)
    (user-error "Not inside a questions block"))
  (let* ((info (dpurge-questions-line-info))
         (field (dpurge-questions-point-field info)))
    (when (dpurge-vocabulary-field-empty-p field info)
      (pcase field
        ('question-transcription
         (dpurge-vocabulary-delete-empty-field 'question-transcription info)
         (setq info (dpurge-questions-line-info))
         (let ((next (dpurge-field-next-field-name 'questions field)))
           (if (plist-get info next)
               (dpurge-field-move-to-existing-field info next)
             (dpurge-field-insert-missing-field 'questions info next)))
         (setq field nil))
        ('answer-transcription
         (dpurge-vocabulary-delete-empty-field 'answer-transcription info)
         (dpurge-field-finish-field-editing)
         (setq field nil))))
    (when field
      (let ((next (dpurge-field-next-field-name 'questions field)))
        (if (eq next 'done)
            (dpurge-field-finish-field-editing)
          (if (plist-get info next)
              (dpurge-field-move-to-existing-field info next)
            (dpurge-field-insert-missing-field 'questions info next)))))))

(defun dpurge-field-lookup-line-kind ()
  "Return `entry' outside inflection tables, else the inflection line kind."
  (if (eq dpurge-field-block-type 'inflection)
      (dpurge-inflection-line-kind)
    'entry))

(defun dpurge-vocabulary-lookup ()
  "Look up the phrase from the current vocabulary entry line."
  (interactive)
  (unless dpurge-field-edit-mode
    (user-error "Not inside a vocabulary block"))
  (unless (memq (dpurge-field-lookup-line-kind) '(entry lemma form))
    (user-error "No phrase on this line"))
  (let* ((info (dpurge-vocabulary-line-info
                (eq (dpurge-field-lookup-line-kind) 'form)))
         (phrase-region (plist-get info 'phrase))
         (phrase (and phrase-region
                      (string-trim
                       (buffer-substring-no-properties
                        (car phrase-region)
                        (cdr phrase-region))))))
    (unless (and phrase (not (string-empty-p phrase)))
      (user-error "No phrase on current vocabulary line"))
    (dpurge-dictionary-lookup phrase
                              dpurge-field-block-lang
                              dpurge-field-block-script)))

(defvar-local dpurge-field-tab-function #'dpurge-field-tab
  "Command run by TAB while `dpurge-field-edit-mode' is active.
Modes with extra TAB behaviour set this buffer-locally.")

(defun dpurge-field-tab ()
  "Move to the next field of the current structured entry, else indent."
  (interactive)
  (pcase dpurge-field-block-type
    ('vocabulary (dpurge-vocabulary-next-field))
    ('inflection (dpurge-inflection-tab))
    ('models (dpurge-model-next-field))
    ('questions (dpurge-questions-next-field))
    ((or 'parallel 'parallel-dialog) (dpurge-parallel-next-field))
    (_ (indent-for-tab-command))))

(defun dpurge-field-tab-dispatch ()
  "Run `dpurge-field-tab-function'."
  (interactive)
  (call-interactively dpurge-field-tab-function))

(provide 'dpurge-entries)

;;; dpurge-entries.el ends here
