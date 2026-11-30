(load (expand-file-name "test-setup.el"
                        (file-name-directory (or load-file-name buffer-file-name))))

(defun dpurge-test-face-at (position)
  "Return the script-font overlay face at POSITION, or nil."
  (cl-some (lambda (overlay)
             (and (overlay-get overlay 'dpurge-script-font-overlay)
                  (overlay-get overlay 'face)))
           (overlays-at position)))

(ert-deftest dpurge-lang-fonts-default-scripts-keep-height-192 ()
  (dolist (script '("hans" "hant" "jpan" "kore" "arab" "hebr" "thai" "deva"))
    (should (equal (dpurge-lang-fonts-for-script script) '(:height 192)))))

(ert-deftest dpurge-lang-fonts-kore-cyrl-grek-are-configurable ()
  (dolist (script '("kore" "cyrl" "grek" "latn" "armn" "geor"))
    (should (assoc script dpurge-lang-fonts-config)))
  (should-not (dpurge-lang-fonts-for-script "cyrl"))
  (let ((dpurge-lang-fonts-config
         '(("kore" :scripts (hangul) :family "Font K" :height 200)
           ("cyrl" :scripts (cyrillic) :family "Font C")
           ("grek" :scripts (greek) :height 180))))
    (should (equal (dpurge-lang-fonts-for-script "kore")
                   '(:family "Font K" :height 200)))
    (should (equal (dpurge-lang-fonts-for-script "cyrl") '(:family "Font C")))
    (should (equal (dpurge-lang-fonts-for-script "grek") '(:height 180)))
    (with-temp-buffer
      (insert "abc 한 д α")
      (dpurge-lang-fonts-apply-overlays (point-min) (point-max))
      (should (equal (dpurge-test-face-at 5) '(:family "Font K" :height 200)))
      (should (equal (dpurge-test-face-at 7) '(:family "Font C")))
      (should (equal (dpurge-test-face-at 9) '(:height 180)))
      (should-not (dpurge-test-face-at 1)))))

(ert-deftest dpurge-lang-fonts-han-uses-script-function-row ()
  (let ((dpurge-lang-fonts-config
         '(("hans" :scripts (han) :family "Simp")
           ("hant" :scripts (han) :family "Trad"))))
    (with-temp-buffer
      (insert "你")
      (dpurge-lang-fonts-apply-overlays (point-min) (point-max))
      (should (equal (dpurge-test-face-at 1) '(:family "Simp")))
      (setq-local dpurge-lang-fonts-script-function (lambda (_pos) "hant"))
      (dpurge-lang-fonts-apply-overlays (point-min) (point-max))
      (should (equal (dpurge-test-face-at 1) '(:family "Trad"))))))

(defconst dpurge-test-han-fonts
  '(("hans" :scripts (han) :family "Simp")
    ("hant" :scripts (han) :family "Trad")))

(ert-deftest dpurge-lang-fonts-markdown-han-follows-each-block-script ()
  (let ((dpurge-lang-fonts-config dpurge-test-han-fonts))
    (with-temp-buffer
      (insert "{start-vocabulary lang=zho script=hant}\n你\n{end-vocabulary}\n"
              "{start-vocabulary lang=zho script=hans}\n你\n{end-vocabulary}\n")
      (markdown-mode)
      (run-hooks 'markdown-mode-hook)
      (goto-char (point-min))
      (search-forward "你")
      (should (equal (dpurge-test-face-at (1- (point))) '(:family "Trad")))
      (search-forward "你")
      (should (equal (dpurge-test-face-at (1- (point))) '(:family "Simp"))))))

(ert-deftest dpurge-lang-fonts-phraseforge-han-matches-markdown ()
  (let ((dpurge-lang-fonts-config dpurge-test-han-fonts))
    (dolist (case '(("hant" . "Trad") ("hans" . "Simp")))
      (with-temp-buffer
        (insert "type: vocabulary\ndata:\n  language: zho\n  script: "
                (car case) "\n\n你\n")
        (dpurge-phraseforge-mode)
        (goto-char (point-min))
        (search-forward "你")
        (should (equal (dpurge-test-face-at (1- (point)))
                       (list :family (cdr case))))))))

(ert-deftest dpurge-lang-fonts-overlays-in-markdown-buffers ()
  (with-temp-buffer
    (insert "abc 你好 שלום नमस्ते")
    (markdown-mode)
    (run-hooks 'markdown-mode-hook)
    (should (equal (dpurge-test-face-at 5) '(:height 192)))
    (should-not (dpurge-test-face-at 1))))

(ert-deftest dpurge-lang-fonts-overlays-in-phraseforge-buffers ()
  (with-temp-buffer
    (insert "type: vocabulary\ndata:\n  language: arb\n  script: arab\n\nكتاب = x\n")
    (dpurge-phraseforge-mode)
    (goto-char (point-min))
    (search-forward "كتا")
    (should (equal (dpurge-test-face-at (1- (point))) '(:height 192)))
    (goto-char (point-min))
    (should-not (dpurge-test-face-at (point)))))

(ert-deftest dpurge-lang-fonts-script-function-not-called-for-unambiguous-text ()
  (with-temp-buffer
    (insert "plain ascii\nשלום\nplain again\n")
    (let ((calls 0))
      (setq-local dpurge-lang-fonts-script-function
                  (lambda (_pos) (cl-incf calls) nil))
      (dpurge-lang-fonts-apply-overlays (point-min) (point-max))
      (should (= calls 0))
      (should (dpurge-test-face-at 14)))))

(ert-deftest dpurge-lang-fonts-script-function-called-once-per-line-for-han ()
  (with-temp-buffer
    (insert "你好你\n你\n")
    (let ((calls 0))
      (setq-local dpurge-lang-fonts-script-function
                  (lambda (_pos) (cl-incf calls) nil))
      (dpurge-lang-fonts-apply-overlays (point-min) (point-max))
      (should (= calls 2)))))

(ert-deftest dpurge-lang-fonts-index-follows-a-new-config-value ()
  (should (equal (dpurge-lang-fonts-face-for-char ?ש) '(:height 192)))
  (let ((dpurge-lang-fonts-config
         '(("hebr" :scripts (hebrew) :family "Heb" :height 150))))
    (should (equal (dpurge-lang-fonts-face-for-char ?ש)
                   '(:family "Heb" :height 150))))
  (should (equal (dpurge-lang-fonts-face-for-char ?ש) '(:height 192))))

(ert-deftest dpurge-lang-fonts-unconfigured-script-has-no-face ()
  (should-not (dpurge-lang-fonts-face-for-char ?a))
  (should-not (dpurge-lang-fonts-face-for-char ?д)))
