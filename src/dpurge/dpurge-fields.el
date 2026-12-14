;;; dpurge-fields.el --- Field state and IME switching for DPurge -*- lexical-binding: t; -*-

;; Shared by every DPurge mode: buffer-local field state, per-field IME,
;; direction and font setup, and block schema accessors.

(require 'subr-x)
(require 'dpurge-ime-config)
(require 'dpurge-lang-fonts)
(require 'dpurge-schema-config)

(defconst dpurge-field-directory
  (file-name-directory (or load-file-name buffer-file-name default-directory))
  "Directory containing `dpurge-fields.el'.")

(defvar-local dpurge-field-block-type nil
  "Type of the structured block or document at point (e.g. `vocabulary').\nSet from a Markdown block header or a PhraseForge preamble.")

(defvar-local dpurge-field-block-lang nil
  "Source language of the current block or document.")

(defvar-local dpurge-field-block-script nil
  "Source script of the current block or document.")

(defvar-local dpurge-field-block-as nil
  "Value of the `as' attribute of the current Markdown block, if any.")

(defvar-local dpurge-field-current-field-state nil
  "Current structured field at point.")

(defvar-local dpurge-field-current-input-method nil
  "Configured input method name for the current field.")

(defvar-local dpurge-field-current-font nil
  "Configured font descriptor for the current field.")

(defvar-local dpurge-field-current-setup-function nil
  "Configured setup function for the current field.")

(defvar-local dpurge-field-translation-lang nil
  "Language of the translation field, when it differs from the block language.
Set by `dpurge-phraseforge-mode' from the file preamble.")

(defvar-local dpurge-field-translation-script nil
  "Script of the translation field; see `dpurge-field-translation-lang'.")

(defvar-local dpurge-questions-current-field nil
  "Current questions field at point.")

(defun dpurge-field-language-settings (lang script)
  "Return config for LANG and SCRIPT."
  (cdr (assoc (list lang script) dpurge-vocabulary-language-config)))

(defun dpurge-field-config-for-field (lang script field)
  "Return field settings for FIELD under LANG and SCRIPT."
  (let* ((config (dpurge-field-language-settings lang script))
         (fields (plist-get config :fields)))
    (cdr (assoc field fields))))

(defun dpurge-field-effective-field (field)
  "Map FIELD to config field used for IME setup."
  (pcase field
    ((or 'answer 'question) 'phrase)
    ((or 'answer-transcription 'question-transcription) 'transcription)
    (_ field)))

(defun dpurge-field-load-input-method (file)
  "Load input method implementation FILE from the local ime directory."
  (when file
    (load (expand-file-name (concat "ime/" file ".el") dpurge-field-directory)
          nil t)))

(defun dpurge-vocabulary-setup-cmn-phrase ()
  "Configure shuangpin support for Mandarin phrase editing."
  (when (featurep 'pyim)
    (when (fboundp 'pyim-basedict-enable)
      (pyim-basedict-enable))
    (when (boundp 'pyim-default-scheme)
      (setq-local pyim-default-scheme 'microsoft-shuangpin))))

(defalias 'dpurge-vocabulary-setup-cmn-hans-phrase
  #'dpurge-vocabulary-setup-cmn-phrase)

(defun dpurge-field-activate-input-method (input-method)
  "Activate INPUT-METHOD if available, ignoring unsupported methods."
  (condition-case nil
      (set-input-method input-method)
    (error nil)))

(defun dpurge-field-apply-field-settings (field)
  "Apply configured editing settings for FIELD."
  (let* ((translation-p (and (eq field 'translation)
                             dpurge-field-translation-lang))
         (lang (if translation-p
                   dpurge-field-translation-lang
                 dpurge-field-block-lang))
         (script (if translation-p
                     dpurge-field-translation-script
                   dpurge-field-block-script))
         (effective-field (if translation-p
                              'phrase
                            (dpurge-field-effective-field field)))
         (config (dpurge-field-language-settings lang script))
         (field-config (dpurge-field-config-for-field
                        lang script effective-field))
         (field-directions (plist-get (dpurge-field-block-schema
                                       dpurge-field-block-type)
                                      :field-directions))
         (override-dir (alist-get effective-field field-directions))
         (direction (or override-dir (plist-get config :direction)
                       (and translation-p 'left-to-right)))
         (input-method (plist-get field-config :input-method))
         (input-method-file (plist-get field-config :input-method-file))
         (font (or (plist-get field-config :font)
                   (and (eq effective-field 'phrase)
                        (dpurge-lang-fonts-for-script script))))
         (setup-function (plist-get field-config :setup-function)))
    (when direction
      (setq-local bidi-paragraph-direction direction))
    (when input-method-file
      (dpurge-field-load-input-method input-method-file))
    (when (functionp setup-function)
      (funcall setup-function))
    (setq-local dpurge-field-current-input-method input-method)
    (setq-local dpurge-field-current-font font)
    (setq-local dpurge-field-current-setup-function setup-function)
    (if input-method
        (dpurge-field-activate-input-method input-method)
      (cond
       ((fboundp 'deactivate-input-method) (deactivate-input-method))
       ((fboundp 'inactivate-input-method) (inactivate-input-method))
       (t (setq current-input-method nil))))))

(defun dpurge-field-setup-field-editing (field)
  "Apply editing setup for FIELD."
  (setq-local dpurge-field-current-field-state field)
  (setq-local dpurge-questions-current-field field)
  (when (and (memq dpurge-field-block-type '(vocabulary inflection models questions text dialog parallel parallel-dialog))
             field
             (not (eq field 'done)))
    (dpurge-field-apply-field-settings field)))

(defun dpurge-field-clear-structured-state ()
  "Clear block and field editing state for the current buffer."
  (setq-local dpurge-field-block-type nil)
  (setq-local dpurge-field-block-lang nil)
  (setq-local dpurge-field-block-script nil)
  (setq-local dpurge-field-block-as nil)
  (setq-local dpurge-field-current-field-state nil)
  (setq-local dpurge-field-current-input-method nil)
  (setq-local dpurge-field-current-font nil)
  (setq-local dpurge-field-current-setup-function nil)
  (setq-local dpurge-questions-current-field nil))

(defun dpurge-field-structured-block-p (type)
  "Return non-nil when TYPE supports structured field navigation."
  (memq type '(vocabulary inflection models questions parallel parallel-dialog)))

(defun dpurge-field-finish-field-editing ()
  "Move to end of line and mark structured field editing as done."
  (goto-char (line-end-position))
  (dpurge-field-setup-field-editing 'done))

(defun dpurge-field-block-schema (type)
  "Return structured editing schema for block TYPE."
  (alist-get type dpurge-field-block-schemas))

(defun dpurge-field-next-field-name (type field)
  "Return next field after FIELD for block TYPE."
  (alist-get field (plist-get (dpurge-field-block-schema type) :transitions)))

(defun dpurge-field-field-template (type field)
  "Return insertion template metadata for FIELD in block TYPE."
  (alist-get field (plist-get (dpurge-field-block-schema type) :insert-templates)))

(provide 'dpurge-fields)

;;; dpurge-fields.el ends here
