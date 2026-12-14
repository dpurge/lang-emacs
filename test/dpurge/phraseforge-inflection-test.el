(load (expand-file-name "test-setup.el"
                        (file-name-directory (or load-file-name buffer-file-name))))

;; Uses `dpurge-test-with-ff-buffer' and `dpurge-test-ff-goto' from
;; phraseforge-test.el, which run-tests.el loads first.

(defconst dpurge-test-inflection-body
  (concat "=== كتاب ===\n"
          "كتاب {N} [kitāb] = książka (uwaga)\n"
          "## ind pres\n"
          "كُتُبٌ {pl} [kutub] (note) = x\n"
          "// كتاب [kitāb]\n"
          "=== بيت ===\n"
          "## tag\n"
          "بيت {N} [bayt] = dom\n"
          "بيوت [buyūt]\n"))

(defmacro dpurge-test-with-inflection (&rest forms)
  (declare (indent 0))
  `(dpurge-test-with-ff-buffer "inflection" dpurge-test-inflection-body ,@forms))

(defun dpurge-test-field-is (text field &optional ime direction)
  "Go after TEXT; check FIELD, IME (nil = none) and DIRECTION when given."
  (dpurge-test-ff-goto text)
  (should (eq dpurge-field-current-field-state field))
  (should (equal dpurge-field-current-input-method ime))
  (when direction
    (should (equal bidi-paragraph-direction direction))))

(defun dpurge-test-no-state (text)
  (dpurge-test-ff-goto text)
  (should-not dpurge-field-current-field-state)
  (should-not dpurge-field-current-input-method))

(ert-deftest dpurge-phraseforge-inflection-id-text-is-phrase ()
  (dpurge-test-with-inflection
    (dpurge-test-field-is "=== كتا" 'phrase "dpurge-ara" 'right-to-left)
    (should (eq dpurge-field-block-type 'inflection))))

(ert-deftest dpurge-phraseforge-inflection-id-delimiters-have-no-state ()
  (dpurge-test-with-inflection
    (dpurge-test-ff-goto "كتا")
    (dpurge-test-no-state "==")
    (dpurge-test-ff-goto "كتا")
    (dpurge-test-no-state "=== كتاب ")
    (dpurge-test-ff-goto "كتا")
    (goto-char (line-beginning-position))
    (dpurge-phraseforge-update-block-mode)
    (should-not dpurge-field-current-field-state)))

(ert-deftest dpurge-phraseforge-inflection-malformed-id-has-no-state ()
  (dpurge-test-with-ff-buffer "inflection" "=== broken\nx\n"
    (dpurge-test-no-state "=== bro")))

(ert-deftest dpurge-phraseforge-inflection-lemma-fields ()
  (dpurge-test-with-inflection
    (dpurge-test-field-is "كتا" 'phrase "dpurge-ara" 'right-to-left)
    (dpurge-test-field-is "{N" 'grammar nil)
    (dpurge-test-field-is "[kit" 'transcription "dpurge-semitic-postfix")
    (dpurge-test-field-is "= ksi" 'translation nil 'left-to-right)
    (dpurge-test-field-is "(uw" 'notes)))

(ert-deftest dpurge-phraseforge-inflection-lemma-without-translation-header ()
  (with-temp-buffer
    (insert "type: inflection\ndata:\n  language: arb\n  script: arab\n\n"
            "=== x ===\nكتاب = dom\n")
    (dpurge-phraseforge-mode)
    (dpurge-test-ff-goto "= do")
    (should (eq dpurge-field-current-field-state 'translation))
    (should-not dpurge-field-current-input-method)))

(ert-deftest dpurge-phraseforge-inflection-block-line-is-grammar-without-ime ()
  (dpurge-test-with-inflection
    (dpurge-test-field-is "كتاب" 'phrase "dpurge-ara")
    (dpurge-test-field-is "## ind" 'grammar nil 'left-to-right)
    (dpurge-test-ff-goto "كتاب")
    (dpurge-test-no-state "##")
    (dpurge-test-ff-goto "كتاب")
    (dpurge-test-field-is "## " 'grammar nil)))

(ert-deftest dpurge-phraseforge-inflection-form-fields ()
  (dpurge-test-with-inflection
    (dpurge-test-field-is "كُتُ" 'phrase "dpurge-ara" 'right-to-left)
    (dpurge-test-field-is "{p" 'grammar nil)
    (dpurge-test-field-is "[kut" 'transcription "dpurge-semitic-postfix")
    (dpurge-test-field-is "(no" 'notes)))

(ert-deftest dpurge-phraseforge-inflection-form-has-no-translation-field ()
  (dpurge-test-with-inflection
    (dpurge-test-ff-goto "(note) = ")
    (should-not (eq dpurge-field-current-field-state 'translation))
    (dpurge-test-ff-goto "(note) = x")
    (should-not (eq dpurge-field-current-field-state 'translation))
    (should (equal (plist-get (dpurge-vocabulary-line-info t) 'translation) nil)))
  (dpurge-test-with-ff-buffer "inflection" "=== a ===\nlemma\nform = x\n"
    (dpurge-test-ff-goto "form = x")
    (should (eq dpurge-field-current-field-state 'phrase))
    (dpurge-test-ff-goto "form = ")
    (should (eq dpurge-field-current-field-state 'phrase))))

(ert-deftest dpurge-phraseforge-inflection-comment-line-has-no-state ()
  (dpurge-test-with-inflection
    (dpurge-test-ff-goto "كتاب")
    (should dpurge-field-current-input-method)
    (dpurge-test-ff-goto "// كتا")
    (should-not dpurge-field-current-field-state)
    (should-not dpurge-field-current-input-method)
    (should-not current-input-method)
    (dpurge-test-ff-goto "// كتاب [kit")
    (should-not dpurge-field-current-field-state)))

(ert-deftest dpurge-phraseforge-inflection-comment-is-not-a-lemma ()
  (dpurge-test-with-ff-buffer "inflection" "=== a ===\n// c\nlemma = tr\nform = x\n"
    (dpurge-test-ff-goto "= tr")
    (should (eq dpurge-field-current-field-state 'translation))
    (should (eq (progn (forward-line 1) (dpurge-inflection-line-kind)) 'form))))

(ert-deftest dpurge-phraseforge-inflection-line-kinds ()
  (dpurge-test-with-ff-buffer "inflection"
      "=== a ===\n\n## t\n// c\nlemma = x\nform\n\nform2\n=== b ===\n## u\nlemma2\n"
    (let (kinds)
      (goto-char (point-min))
      (search-forward "=== a")
      (while (not (eobp))
        (push (dpurge-inflection-line-kind) kinds)
        (forward-line 1))
      (should (equal (nreverse kinds)
                     '(id blank block comment lemma form blank form
                          id block lemma))))))

(ert-deftest dpurge-phraseforge-inflection-lemma-after-block-line ()
  (dpurge-test-with-inflection
    (dpurge-test-field-is "= dom" 'translation nil 'left-to-right)
    (dpurge-test-field-is "بيوت" 'phrase "dpurge-ara")
    (dpurge-test-ff-goto "[buy")
    (should (eq dpurge-field-current-field-state 'transcription))))

(ert-deftest dpurge-phraseforge-inflection-second-entry-lemma ()
  (dpurge-test-with-inflection
    (dpurge-test-ff-goto "=== بيت ")
    (goto-char (point-min))
    (search-forward "بيت {N}")
    (should (eq (dpurge-inflection-line-kind) 'lemma))
    (dpurge-test-ff-goto "{N} [bayt] = d")
    (should (eq dpurge-field-current-field-state 'translation))))

(ert-deftest dpurge-phraseforge-inflection-lines-before-first-id-skip-preamble ()
  (dpurge-test-with-ff-buffer "inflection" "first = t\nnext\n"
    (dpurge-test-ff-goto "= t")
    (should (eq dpurge-field-current-field-state 'translation))))

(ert-deftest dpurge-phraseforge-inflection-fonts-follow-data-script ()
  (dpurge-test-with-inflection
    (dpurge-test-ff-goto "كتاب")
    (should (equal dpurge-field-current-font '(:height 192)))
    (should (equal (dpurge-phraseforge-script-at-position (point)) "arab"))
    (dpurge-test-ff-goto "= ksi")
    (should-not dpurge-field-current-font)))

(ert-deftest dpurge-phraseforge-vocabulary-comment-line-has-no-ime ()
  (dpurge-test-with-ff-buffer "vocabulary" "// كتاب [kitāb] = książka\nكتاب\n"
    (goto-char (point-max))
    (forward-line -1)
    (end-of-line)
    (dpurge-phraseforge-update-block-mode)
    (should (equal dpurge-field-current-input-method "dpurge-ara"))
    (goto-char (point-min))
    (search-forward "// كتا")
    (dpurge-phraseforge-update-block-mode)
    (should-not dpurge-field-current-field-state)
    (should-not dpurge-field-current-input-method)
    (should-not dpurge-field-edit-mode)
    (dpurge-test-ff-goto "= ksi")
    (should-not dpurge-field-current-field-state)))

;;; Step 2: TAB, M-RET and lookup

(defun dpurge-test-tab ()
  (call-interactively #'dpurge-field-tab-dispatch))

(defun dpurge-test-goto-line-end (text)
  "Put point at the end of the line containing TEXT and refresh the state."
  (goto-char (point-min))
  (search-forward text)
  (end-of-line)
  (dpurge-phraseforge-update-block-mode))

(defun dpurge-test-line ()
  (buffer-substring-no-properties (line-beginning-position) (line-end-position)))

(ert-deftest dpurge-phraseforge-inflection-edit-mode-is-on-in-the-body ()
  (dpurge-test-with-inflection
    (dpurge-test-ff-goto "كتا")
    (should dpurge-field-edit-mode)
    (dpurge-test-ff-goto "// كتا")
    (should dpurge-field-edit-mode)
    (should-not dpurge-field-current-field-state)
    (goto-char (point-min))
    (dpurge-phraseforge-update-block-mode)
    (should-not dpurge-field-edit-mode)))

(ert-deftest dpurge-phraseforge-inflection-tab-builds-a-lemma-line ()
  (dpurge-test-with-ff-buffer "inflection" "=== a ===\nكتاب\n"
    (dpurge-test-goto-line-end "كتاب")
    (dpurge-test-tab)
    (should (equal (dpurge-test-line) "كتاب {}"))
    (should (eq dpurge-field-current-field-state 'grammar))
    (insert "N")
    (dpurge-test-tab)
    (should (equal (dpurge-test-line) "كتاب {N} []"))
    (should (eq dpurge-field-current-field-state 'transcription))
    (should (equal dpurge-field-current-input-method "dpurge-semitic-postfix"))
    (insert "k")
    (dpurge-test-tab)
    (should (equal (dpurge-test-line) "كتاب {N} [k] = "))
    (should (eq dpurge-field-current-field-state 'translation))
    (should-not dpurge-field-current-input-method)
    (insert "dom")
    (dpurge-test-tab)
    (should (equal (dpurge-test-line) "كتاب {N} [k] = dom ()"))
    (should (eq dpurge-field-current-field-state 'notes))
    (insert "n")
    (dpurge-test-tab)
    (should (equal (dpurge-test-line) "كتاب {N} [k] = dom (n)"))
    (should (eq dpurge-field-current-field-state 'done))
    (should (eolp))))

(ert-deftest dpurge-phraseforge-inflection-tab-cycles-existing-lemma-fields ()
  (dpurge-test-with-ff-buffer "inflection" "=== a ===\nكتاب {N} [k] = d (n)\n"
    (dpurge-test-ff-goto "=== a ===\n")
    (dpurge-test-tab)
    (should (eq dpurge-field-current-field-state 'grammar))
    (dpurge-test-tab)
    (should (eq dpurge-field-current-field-state 'transcription))
    (dpurge-test-tab)
    (should (eq dpurge-field-current-field-state 'translation))
    (dpurge-test-tab)
    (should (eq dpurge-field-current-field-state 'notes))
    (dpurge-test-tab)
    (should (eq dpurge-field-current-field-state 'done))
    (should (equal (dpurge-test-line) "كتاب {N} [k] = d (n)"))))

(ert-deftest dpurge-phraseforge-inflection-tab-on-empty-grammar-skips-to-transcription ()
  (dpurge-test-with-ff-buffer "inflection" "=== a ===\nكتاب\n"
    (dpurge-test-goto-line-end "كتاب")
    (dpurge-test-tab)
    (dpurge-test-tab)
    (should (equal (dpurge-test-line) "كتاب []"))
    (should (eq dpurge-field-current-field-state 'transcription))))

(ert-deftest dpurge-phraseforge-inflection-tab-on-form-line-never-adds-translation ()
  (dpurge-test-with-ff-buffer "inflection" "=== a ===\nكتاب = d\nكُتُب\n"
    (dpurge-test-goto-line-end "كُتُب")
    (dpurge-test-tab)
    (should (equal (dpurge-test-line) "كُتُب {}"))
    (insert "pl")
    (dpurge-test-tab)
    (should (equal (dpurge-test-line) "كُتُب {pl} []"))
    (should (eq dpurge-field-current-field-state 'transcription))
    (insert "kutub")
    (dpurge-test-tab)
    (should (equal (dpurge-test-line) "كُتُب {pl} [kutub] ()"))
    (should (eq dpurge-field-current-field-state 'notes))
    (insert "n")
    (dpurge-test-tab)
    (should (eq dpurge-field-current-field-state 'done))
    (should-not (string-match-p "=" (dpurge-test-line)))))

(ert-deftest dpurge-phraseforge-inflection-tab-on-existing-form-skips-translation ()
  (dpurge-test-with-ff-buffer "inflection" "=== a ===\nlemma\nform {g} [t] (n)\n"
    (dpurge-test-ff-goto "lemma\n")
    (should (eq dpurge-field-current-field-state 'phrase))
    (dpurge-test-tab)
    (should (eq dpurge-field-current-field-state 'grammar))
    (dpurge-test-tab)
    (should (eq dpurge-field-current-field-state 'transcription))
    (dpurge-test-tab)
    (should (eq dpurge-field-current-field-state 'notes))))

(ert-deftest dpurge-phraseforge-inflection-tab-on-tags-line-goes-to-line-end ()
  (dpurge-test-with-ff-buffer "inflection" "=== a ===\nx\n## ind pres\n"
    (dpurge-test-ff-goto "## i")
    (dpurge-test-tab)
    (should (eolp))
    (should (equal (dpurge-test-line) "## ind pres"))
    (dpurge-phraseforge-update-block-mode)
    (should (eq dpurge-field-current-field-state 'grammar))))

(ert-deftest dpurge-phraseforge-inflection-tab-on-id-line-goes-to-next-line ()
  (dpurge-test-with-ff-buffer "inflection" "=== a ===\nlemma\n"
    (dpurge-test-ff-goto "=== a")
    (dpurge-test-tab)
    (should (bolp))
    (should (equal (dpurge-test-line) "lemma"))
    (dpurge-phraseforge-update-block-mode)
    (should (eq dpurge-field-current-field-state 'phrase))
    (dpurge-test-ff-goto "=== a ===")
    (dpurge-test-tab)
    (should (equal (dpurge-test-line) "lemma"))))

(ert-deftest dpurge-phraseforge-inflection-tab-on-comment-line-only-indents ()
  (dpurge-test-with-ff-buffer "inflection" "=== a ===\nx\n// note\n"
    (dpurge-test-goto-line-end "// note")
    (let ((text (buffer-string)))
      (dpurge-test-tab)
      (should-not dpurge-field-current-field-state)
      (should (equal (string-trim-right (buffer-string)) (string-trim-right text))))))

(ert-deftest dpurge-phraseforge-inflection-meta-ret-opens-form-line ()
  (dpurge-test-with-ff-buffer "inflection" "=== a ===\nlemma = x\n"
    (dolist (text '("=== a ===" "lemma = x"))
      (dpurge-test-goto-line-end text)
      (call-interactively #'dpurge-field-meta-ret)
      (should (bolp))
      (should (eolp))
      (should (equal (dpurge-test-line) ""))
      (should (eq dpurge-field-current-field-state 'phrase))
      (should (equal dpurge-field-current-input-method "dpurge-ara"))
      (dpurge-phraseforge-update-block-mode)
      (should (eq dpurge-field-current-field-state 'phrase))
      (should (equal dpurge-field-current-input-method "dpurge-ara"))
      (delete-char -1))
    (should (equal (buffer-substring-no-properties (point-min) (point-max))
                   (concat (format dpurge-test-ff-preamble "inflection")
                           "=== a ===\nlemma = x\n")))))

(ert-deftest dpurge-phraseforge-inflection-meta-ret-from-form-and-tags-lines ()
  (dpurge-test-with-ff-buffer "inflection" "=== a ===\nlemma\nform\n## t\nlast\n"
    (dolist (text '("form" "## t"))
      (dpurge-test-goto-line-end text)
      (let ((line (dpurge-test-line)))
        (call-interactively #'dpurge-field-meta-ret)
        (should (equal (dpurge-test-line) ""))
        (forward-line -1)
        (should (equal (dpurge-test-line) line))))
    (goto-char (point-min))
    (search-forward "form\n\n")
    (should (looking-at "## t\n\nlast"))))

(ert-deftest dpurge-phraseforge-inflection-prefix-meta-ret-opens-tags-line ()
  (dpurge-test-with-ff-buffer "inflection" "=== a ===\nlemma\nnext\n"
    (dpurge-test-goto-line-end "lemma")
    (let ((current-prefix-arg '(4)))
      (call-interactively #'dpurge-field-meta-ret))
    (should (equal (dpurge-test-line) "## "))
    (should (eolp))
    (should (eq dpurge-field-current-field-state 'grammar))
    (should-not dpurge-field-current-input-method)
    (dpurge-phraseforge-update-block-mode)
    (should (eq dpurge-field-current-field-state 'grammar))
    (forward-line 1)
    (should (looking-at "next"))))

(ert-deftest dpurge-phraseforge-inflection-meta-ret-on-comment-line-does-nothing ()
  (dpurge-test-with-ff-buffer "inflection" "=== a ===\nx\n// c\n"
    (dpurge-test-goto-line-end "// c")
    (let ((text (buffer-string)))
      (call-interactively #'dpurge-field-meta-ret)
      (should (equal (buffer-string) text)))))

(ert-deftest dpurge-phraseforge-inflection-lookup-uses-phrase-of-lemma-and-form ()
  (dpurge-test-with-ff-buffer "inflection"
      "=== a ===\nكتاب {N} = d\n## t\nكُتُب = z\n// c\n"
    (let (looked-up)
      (cl-letf (((symbol-function 'dpurge-dictionary-lookup)
                 (lambda (word lang script) (push (list word lang script) looked-up))))
        (dpurge-test-ff-goto "كتا")
        (call-interactively #'dpurge-vocabulary-lookup)
        (dpurge-test-ff-goto "كُتُ")
        (call-interactively #'dpurge-vocabulary-lookup)
        (should (equal (reverse looked-up)
                       '(("كتاب" "arb" "arab") ("كُتُب = z" "arb" "arab"))))
        (dolist (text '("=== a" "## t" "// c"))
          (dpurge-test-ff-goto text)
          (should-error (call-interactively #'dpurge-vocabulary-lookup)
                        :type 'user-error))
        (should (= (length looked-up) 2))))))
