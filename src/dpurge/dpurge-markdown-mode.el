;;; dpurge-markdown-mode.el --- Markdown extension editing -*- lexical-binding: t; -*-

(require 'subr-x)
(require 'dpurge-entries)

(defun dpurge-markdown-current-block ()
  "Return information about the special block containing point.

Returns a plist, or nil when point is outside a block."
  (save-excursion
    (let ((pos (point)) start type attributes)
      (goto-char pos)
      (when (re-search-backward
             "^{start-\\([[:alnum:]_-]+\\)\\(.*\\)}$"
             nil t)
        (setq start (point)
              type (match-string-no-properties 1)
              attributes (match-string-no-properties 2))
        (goto-char pos)
        (unless (re-search-backward
                 (format "^{end-%s}$" (regexp-quote type))
                 start t)
          (list
           :type (intern type)
           :lang (when (string-match "\\blang=\\([^[:space:]}]+\\)" attributes)
                   (match-string 1 attributes))
           :script (when (string-match "\\bscript=\\([^[:space:]}]+\\)" attributes)
                     (match-string 1 attributes))
           :as (when (string-match "\\bas=\\([^[:space:]}]+\\)" attributes)
                 (match-string 1 attributes))))))))

(defun dpurge-markdown-supported-mode-p ()
  "Return non-nil when current buffer is a supported Markdown mode."
  (or (derived-mode-p 'markdown-mode)
      (derived-mode-p 'markdown-ts-mode)))

(defun dpurge-markdown-update-block-mode ()
  "Update the Markdown block editing mode according to point position."
  (when (dpurge-markdown-supported-mode-p)
    (let ((block (dpurge-markdown-current-block)))
      (if block
          (dpurge-field-apply-current-block block)
        (when dpurge-field-edit-mode
          (dpurge-field-edit-mode -1))
        (dpurge-field-clear-structured-state)))))

(defun dpurge-markdown-script-at-position (position)
  "Return the `script=' of the block containing POSITION, or nil."
  (save-excursion
    (goto-char position)
    (plist-get (dpurge-markdown-current-block) :script)))

(defun dpurge-markdown-blocks-setup ()
  "Enable special Markdown block detection."
  (setq-local dpurge-field-tab-function #'dpurge-markdown-tab)
  (add-hook 'post-command-hook #'dpurge-markdown-update-block-mode nil t)
  (setq-local dpurge-lang-fonts-script-function
              #'dpurge-markdown-script-at-position)
  (dpurge-lang-fonts-setup)
  (dpurge-markdown-update-block-mode))

(add-hook 'markdown-mode-hook #'dpurge-markdown-blocks-setup)

(add-hook 'markdown-ts-mode-hook #'dpurge-markdown-blocks-setup)

(defun dpurge-markdown-end-marker-line-p ()
  "Return non-nil when point is on a supported block end marker line."
  (save-excursion
    (beginning-of-line)
    (or (looking-at-p "^{end-vocabulary}$")
        (looking-at-p "^{end-models}$")
        (looking-at-p "^{end-questions}$")
        (looking-at-p "^{end-parallel}$")
        (looking-at-p "^{end-parallel-dialog}$"))))

(defun dpurge-markdown-open-entry-line ()
  "Create a new empty entry line before a supported block end marker."
  (if (memq dpurge-field-block-type '(parallel parallel-dialog))
      (dpurge-markdown-open-parallel-entry-line)
    (beginning-of-line)
    (open-line 1)
    (dpurge-markdown-update-block-mode)
    (dpurge-field-setup-field-editing 'phrase)))

(defun dpurge-markdown-open-parallel-entry-line ()
  "Open a new source line before the block's end marker, inserting `===' if
needed.  Shared by `parallel' and `parallel-dialog' end markers."
  (beginning-of-line)
  ;; Check if the block already has record content above the end marker.
  (let ((prev-non-blank
         (save-excursion
           (forward-line -1)
           (while (and (not (bobp))
                       (looking-at "^[[:space:]]*$"))
             (forward-line -1))
           (buffer-substring-no-properties
            (line-beginning-position)
            (line-end-position)))))
    (if (or (string-match-p "^{start-parallel" prev-non-blank)
            (string= prev-non-blank ""))
        ;; Empty block: just open a blank line before {end-parallel}
        (progn
          (open-line 1)
          (dpurge-markdown-update-block-mode)
          (dpurge-field-setup-field-editing 'phrase))
      ;; Non-empty block: insert `===' separator + blank line unless already ===
      (unless (string= prev-non-blank "===")
        (insert "===\n"))
      (open-line 1)
      (dpurge-markdown-update-block-mode)
      (dpurge-field-setup-field-editing 'phrase))))

(defun dpurge-markdown-tab ()
  "Handle TAB in Markdown buffers, including structured block editing."
  (interactive)
  (cond
   ((dpurge-markdown-end-marker-line-p) (dpurge-markdown-open-entry-line))
   ((dpurge-field-structured-block-p dpurge-field-block-type) (dpurge-field-tab))
   ((and (derived-mode-p 'markdown-mode) (commandp dpurge-markdown-tab-fallback))
    (call-interactively dpurge-markdown-tab-fallback))
   ((and (derived-mode-p 'markdown-ts-mode) (commandp dpurge-markdown-ts-tab-fallback))
    (call-interactively dpurge-markdown-ts-tab-fallback))
   (t (indent-for-tab-command))))

(provide 'dpurge-markdown-mode)

;;; dpurge-markdown-mode.el ends here
