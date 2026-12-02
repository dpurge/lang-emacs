(load (expand-file-name "test-setup.el"
                        (file-name-directory (or load-file-name buffer-file-name))))

(defconst dpurge-test-ff-preamble
  "document: sample\ntype: %s\ndescription: Sample: with colon\ndata:\n  language: arb\n  script: arab\ntranslation:\n  language: pol\n  script: latn\n\n")

(defmacro dpurge-test-with-ff-buffer (type body &rest forms)
  "Run FORMS in a phraseforge buffer of TYPE holding BODY after the preamble."
  (declare (indent 2))
  `(with-temp-buffer
     (insert (format dpurge-test-ff-preamble ,type) ,body)
     (dpurge-phraseforge-mode)
     ,@forms))

(defun dpurge-test-ff-goto (text)
  "Move point just after TEXT and refresh the field state."
  (goto-char (point-min))
  (search-forward text)
  (dpurge-phraseforge-update-block-mode))

(ert-deftest dpurge-phraseforge-ff-extension-selects-mode ()
  (should (eq (assoc-default "lesson.ff" auto-mode-alist #'string-match)
              'dpurge-phraseforge-mode)))

(ert-deftest dpurge-phraseforge-preamble-is-parsed ()
  (dpurge-test-with-ff-buffer "vocabulary" "كتاب [kitāb] = książka\n"
    (let ((meta (dpurge-phraseforge-parse-preamble)))
      (should (equal (plist-get meta :type) "vocabulary"))
      (should (equal (plist-get meta :lang) "arb"))
      (should (equal (plist-get meta :script) "arab"))
      (should (equal (plist-get meta :translation-lang) "pol"))
      (should (equal (plist-get meta :translation-script) "latn")))))

(ert-deftest dpurge-phraseforge-phrase-field-uses-source-ime-and-direction ()
  (dpurge-test-with-ff-buffer "vocabulary" "كتاب [kitāb] = książka\n"
    (dpurge-test-ff-goto "كتا")
    (should dpurge-field-edit-mode)
    (should (eq dpurge-field-block-type 'vocabulary))
    (should (eq dpurge-field-current-field-state 'phrase))
    (should (equal dpurge-field-current-input-method "dpurge-ara"))
    (should (equal bidi-paragraph-direction 'right-to-left))))

(ert-deftest dpurge-phraseforge-transcription-field-switches-ime ()
  (dpurge-test-with-ff-buffer "vocabulary" "كتاب [kitāb] = książka\n"
    (dpurge-test-ff-goto "kit")
    (should (eq dpurge-field-current-field-state 'transcription))
    (should (equal dpurge-field-current-input-method
                   "dpurge-semitic-postfix"))))

(ert-deftest dpurge-phraseforge-grammar-field-has-no-ime ()
  (dpurge-test-with-ff-buffer "vocabulary" "كُتُبٌ {pl} [kutub] = książki\n"
    (dpurge-test-ff-goto "{p")
    (should (eq dpurge-field-current-field-state 'grammar))
    (should-not dpurge-field-current-input-method)))

(ert-deftest dpurge-phraseforge-translation-without-config-has-no-ime-and-is-ltr ()
  (dpurge-test-with-ff-buffer "vocabulary" "كتاب [kitāb] = książka\n"
    (dpurge-test-ff-goto "كتا")
    (should (equal bidi-paragraph-direction 'right-to-left))
    (dpurge-test-ff-goto "ksi")
    (should (eq dpurge-field-current-field-state 'translation))
    (should-not dpurge-field-current-input-method)
    (should (equal bidi-paragraph-direction 'left-to-right))))

(ert-deftest dpurge-phraseforge-translation-uses-translation-language-ime ()
  (let ((dpurge-vocabulary-language-config
         (cons '(("pol" "latn")
                 :direction left-to-right
                 :fields ((phrase :input-method "dpurge-pol-test")))
               dpurge-vocabulary-language-config)))
    (dpurge-test-with-ff-buffer "vocabulary" "كتاب [kitāb] = książka\n"
      (dpurge-test-ff-goto "ksi")
      (should (eq dpurge-field-current-field-state 'translation))
      (should (equal dpurge-field-current-input-method "dpurge-pol-test")))))

(ert-deftest dpurge-phraseforge-preamble-and-separator-lines-have-no-field-state ()
  (dpurge-test-with-ff-buffer "vocabulary" "=== 6 ===\n\nكتاب [kitāb] = książka\n"
    (dpurge-test-ff-goto "كتا")
    (should dpurge-field-edit-mode)
    (dpurge-test-ff-goto "language: arb")
    (should-not dpurge-field-edit-mode)
    (should-not dpurge-field-current-field-state)
    (dpurge-test-ff-goto "كتا")
    (dpurge-test-ff-goto "=== 6")
    (should-not dpurge-field-edit-mode)
    (should-not dpurge-field-current-field-state)))

(ert-deftest dpurge-phraseforge-unknown-type-is-ignored-without-error ()
  (dpurge-test-with-ff-buffer "unheard-of" "كتاب [kitāb] = książka\n"
    (dpurge-test-ff-goto "كتا")
    (should-not dpurge-field-edit-mode)
    (should-not dpurge-field-current-field-state)))

(ert-deftest dpurge-phraseforge-tab-moves-to-next-field ()
  (dpurge-test-with-ff-buffer "vocabulary" "كتاب\n"
    (goto-char (point-max))
    (forward-line -1)
    (end-of-line)
    (dpurge-phraseforge-update-block-mode)
    (should (eq dpurge-field-current-field-state 'phrase))
    (call-interactively #'dpurge-field-tab)
    (should (eq dpurge-field-current-field-state 'grammar))))

(ert-deftest dpurge-phraseforge-arb-config-matches-ara ()
  (should (equal (dpurge-field-language-settings "arb" "arab")
                 (dpurge-field-language-settings "ara" "arab"))))

(ert-deftest dpurge-phraseforge-markdown-mode-feature-is-provided ()
  (should (featurep 'dpurge-markdown-mode)))

(ert-deftest dpurge-phraseforge-mode-does-not-require-markdown-mode ()
  (with-temp-buffer
    (insert-file-contents
     (expand-file-name "../../src/dpurge/dpurge-phraseforge-mode.el"
                       dpurge-test-directory))
    (should-not (string-match-p "(require 'dpurge-markdown" (buffer-string)))))

(ert-deftest dpurge-phraseforge-preamble-inline-comments-are-stripped ()
  (with-temp-buffer
    (insert "type: vocabulary # kind\ndata:\n  language: \"arb\" # source\n"
            "  script: arab   # script\ntranslation:\n  language: pol\n"
            "  script: latn\n\nx\n")
    (dpurge-phraseforge-mode)
    (let ((meta (dpurge-phraseforge-parse-preamble)))
      (should (equal (plist-get meta :type) "vocabulary"))
      (should (equal (plist-get meta :lang) "arb"))
      (should (equal (plist-get meta :script) "arab")))))

(ert-deftest dpurge-phraseforge-preamble-is-cached-until-it-is-edited ()
  (dpurge-test-with-ff-buffer "vocabulary" "كتاب = x\n"
    (let ((first (dpurge-phraseforge-parse-preamble)))
      (should (eq first (dpurge-phraseforge-parse-preamble)))
      (goto-char (point-max))
      (insert "more body\n")
      (should (eq first (dpurge-phraseforge-parse-preamble)))
      (goto-char (point-min))
      (search-forward "script: arab")
      (delete-region (match-beginning 0) (match-end 0))
      (insert "script: hebr")
      (let ((second (dpurge-phraseforge-parse-preamble)))
        (should-not (eq first second))
        (should (equal (plist-get second :script) "hebr"))))))

(ert-deftest dpurge-phraseforge-meta-ret-without-binding-does-not-error ()
  (dpurge-test-with-ff-buffer "vocabulary" "كتاب = x\n"
    (dpurge-test-ff-goto "كتا")
    (should dpurge-field-edit-mode)
    (should-not (commandp (let ((dpurge-field-edit-mode nil))
                            (key-binding (kbd "M-RET")))))
    (call-interactively #'dpurge-field-meta-ret)))

(ert-deftest dpurge-phraseforge-meta-ret-runs-the-mode-binding ()
  (dpurge-test-with-ff-buffer "vocabulary" "كتاب = x\n"
    (let ((called nil))
      (use-local-map (let ((map (make-sparse-keymap)))
                       (set-keymap-parent map (current-local-map))
                       (define-key map (kbd "M-RET")
                                   (lambda () (interactive) (setq called t)))
                       map))
      (dpurge-test-ff-goto "كتا")
      (call-interactively #'dpurge-field-meta-ret)
      (should called))))

(dolist (type '("dialog" "text"))
  (let ((type type))
    (eval
     `(ert-deftest ,(intern (format "dpurge-phraseforge-%s-body-uses-source-ime-and-direction" type)) ()
        (dpurge-test-with-ff-buffer ,type "=== 1a ===\n\nكتاب جديد\nسلام\n"
          (dpurge-test-ff-goto "جدي")
          (should (eq dpurge-field-block-type ',(intern type)))
          (should (equal dpurge-field-block-as "source"))
          (should (eq dpurge-field-current-field-state 'phrase))
          (should (equal dpurge-field-current-input-method "dpurge-ara"))
          (should (equal bidi-paragraph-direction 'right-to-left))
          (dpurge-test-ff-goto "سلا")
          (should (eq dpurge-field-current-field-state 'phrase))))
     t)
    (eval
     `(ert-deftest ,(intern (format "dpurge-phraseforge-%s-preamble-and-separator-have-no-field-state" type)) ()
        (dpurge-test-with-ff-buffer ,type "=== 1a ===\n\nكتاب\n"
          (dpurge-test-ff-goto "كتا")
          (should (eq dpurge-field-current-field-state 'phrase))
          (dpurge-test-ff-goto "language: arb")
          (should-not dpurge-field-current-field-state)
          (dpurge-test-ff-goto "=== 1a")
          (should-not dpurge-field-current-field-state)))
     t)
    (eval
     `(ert-deftest ,(intern (format "dpurge-phraseforge-%s-tab-does-not-error" type)) ()
        (dpurge-test-with-ff-buffer ,type "=== 1a ===\n\nكتاب\n"
          (dpurge-test-ff-goto "كتا")
          (call-interactively #'dpurge-field-tab)
          (should (eq dpurge-field-block-type ',(intern type)))))
     t)))
