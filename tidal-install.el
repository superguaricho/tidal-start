;;; tidal-install.el --- Installer for a local TidalCycles environment -*- lexical-binding: t -*-

;; Author: Numa Tortolero
;; URL: https://github.com/superguaricho/tidal-start
;; Keywords: TidalCycles, Install, Haskell

;;; Commentary:
;; This file provides a command to autonomously install TidalCycles
;; in a local directory (`tidal-install-haskell-dir') and configure
;; the necessary startup scripts: `tidal-install-build'.
;;
;; You can install the Haskell Tidal package without building it
;; by running `tidal-install-repo', or build it if you have already
;; installed it by running `tidal-build-repo'. But if you want start
;; Tidal and SuperCollider from Emacs using `tidal-start', you need
;; to have the scripts installed by running `tidal-install-scripts',
;; this function creates (1) a bash script to start Tidal in
;; `tidal-install-bin-dir'; (2) a GHCi script to load Tidal in
;; `tidal-install-dir'. You can also install these scripts separately
;; with `tidal-install-bash-script' and `tidal-install-ghci-script'.
;;
;; The main function `tidal-install' chains all the steps together.
;;
;; The  bash script is very useful if you want to start the Tidal
;; installation outside of Emacs, for example in a terminal or with
;; a different editor. The GHCi script is used by the bash script
;; to load Tidal with the correct paths, but you need it to load Tidal
;; in Emacs with `tidal-start'.

;;; Code:

(defgroup tidal-install nil
  "TidalCycles startup (Synchronized)."
  :group 'tidal-install)

(defcustom tidal-install-haskell-dir (expand-file-name "~/.local/share/haskell")
  "Base directory for local haskell projects."
  :type 'string
  :group 'tidal-install)

(defcustom tidal-install-version "1.10.1"
  "The version of tidalcycles to use."
  :type 'integer
  :group 'tidal-install)

(defvar tidal-install-name "tidal"
  "Name of this package")

(defcustom tidal-install-dir (expand-file-name
                               (format "%s-%s"
                                 tidal-install-name
                                 tidal-install-version)
                               tidal-install-haskell-dir)
  "The directory where tidalcycles is installed."
  :type 'string
  :group 'tidal-install)

(defcustom tidal-install-bin-dir (expand-file-name "~/.local/bin")
  "Directory where the Tidal executable script will be placed."
  :type 'string
  :group 'tidal-install)

(defvar tidal-install-bash-script
  (expand-file-name tidal-install-name tidal-install-bin-dir)
  "Path to the Tidal executable script.")

(defvar tidal-install-buffer "*Tidal installation*")

(defvar tidal-install--spinner-state 0
  "Internal state for the installation spinner animation.")

(defconst tidal-install--spinner-chars ["|" "/" "-" "\\"]
  "Characters used for the spinner animation in the mode-line.")

(defun tidal-install--update-spinner (proc)
  "Update the spinner in the mode-line for PROC."
  (when (process-live-p proc)
    (with-current-buffer (process-buffer proc)
      (setq tidal-install--spinner-state (% (1+ tidal-install--spinner-state) 4))
      (setq mode-line-process
        (format " [%s] %s"
          (aref tidal-install--spinner-chars tidal-install--spinner-state)
          (process-status proc)))
      (force-mode-line-update))))

(defun tidal-install-process-filter (proc string)
  "Process PROC filter for process tidal installation output STRING.
Updates the buffer with output from proc and string, and updates the spinner."
  (tidal-install--update-spinner proc)
  (let ((buffer (process-buffer proc)))
    (when (buffer-live-p buffer)
      (with-current-buffer buffer
        (let ((inhibit-read-only t)
               (moving (= (point) (process-mark proc))))
          (save-excursion
            (goto-char (process-mark proc))
            (dolist (c (append string nil))
              (cond
                ((= c ?\r)
                  (goto-char (line-beginning-position))
                  (set-marker (process-mark proc) (point)))
                ((= c ?\n)
                  (goto-char (point-max))
                  (insert "\n")
                  (set-marker (process-mark proc) (point)))
                (t
                  (goto-char (process-mark proc))
                  (unless (eolp) (delete-char 1))
                  (insert c)
                  (set-marker (process-mark proc) (point))))))
          (ansi-color-apply-on-region (line-beginning-position) (point-max))
          (when moving
            (goto-char (process-mark proc))
            (dolist (win (get-buffer-window-list buffer nil t))
              (set-window-point win (process-mark proc)))))))))

;;;###autoload
(defun tidal-install-stop ()
  "Stop any active Tidal installation process."
  (interactive)
  (let ((proc (get-buffer-process tidal-install-buffer)))
    (if (and proc (process-live-p proc))
      (progn
        (set-process-sentinel proc nil) ;; Remove sentinel to avoid triggering build steps
        (kill-process proc)
        (message "🛑 Tidal installation process stopped."))
      (message "No active installation process found."))))

(defun tidal-install-repo ()
  "Install the Tidal package from git using cabal.
Returns the process object."
  (interactive)
  (or (file-directory-p tidal-install-haskell-dir)
    (make-directory tidal-install-haskell-dir t))
  (let ((coding-system-for-read 'utf-8-unix)
         (process-connection-type t))
    (with-current-buffer (get-buffer-create tidal-install-buffer)
      (let ((inhibit-read-only t))
        (erase-buffer))
      (setq-local window-point-insertion-type t)
      (setq-local scroll-conservatively 101)
      (add-hook 'kill-buffer-hook
        (lambda ()
          (let ((p (get-buffer-process (current-buffer))))
            (when (and p (process-live-p p)) (kill-process p))))
        nil t)
      (cd tidal-install-haskell-dir)
      (let ((proc (start-process
                    "Tidal Installation"
                    tidal-install-buffer
                    "cabal" "get"
                    (format "%s-%s"
                      tidal-install-name
                      tidal-install-version))))
        (when proc
          (set-process-filter proc 'tidal-install-process-filter)
          (display-buffer tidal-install-buffer
            '((display-buffer-reuse-window display-buffer-at-bottom)
               (window-height . 0.1)
               (side . bottom))))
        proc))))

(defun tidal-build-repo ()
  "Compiles the Tidal package during the installation.
Returns the process object or nil if fails."
  (interactive)
  (if (and (executable-find "cabal")
        (file-directory-p tidal-install-dir))
    (let ((coding-system-for-read 'utf-8-unix)
           (process-connection-type t))
      (with-current-buffer (get-buffer-create tidal-install-buffer)
        (goto-char (point-max))
        (let ((inhibit-read-only t))
          (insert "\n--- Starting Cabal Build ---\n"))
        (cd tidal-install-dir)
        (let ((proc (start-process-shell-command
                      "Tidal build"
                      tidal-install-buffer
                      "cabal build")))
          (set-process-filter proc 'tidal-install-process-filter)
          (display-buffer tidal-install-buffer
            '((display-buffer-reuse-window display-buffer-at-bottom)
               (window-height . 0.4)
               (side . bottom)))
          proc)))
    (message "⚠️ Cabal not found or Tidal directory missing.")
    nil))

;;;###autoload
(defun tidal-install-build ()
  "Install and build Tidal sequentially."
  (interactive)
  (let ((clone-proc (tidal-install-repo)))
    (if clone-proc
      (set-process-sentinel
        clone-proc
        (lambda (p event)
          (when (string-match-p "finished" event)
            (message "✅ Package installed. Starting build...")
            (let ((build-proc (tidal-build-repo)))
              (when build-proc
                (set-process-sentinel
                  build-proc
                  (lambda (p2 event2)
                    (if (string-match-p "finished" event2)
                      (progn
                        (message "✅ Tidal built successfully!")
                        (tidal-install-scripts))
                      (message "❌ Build failed: %s" event2)))))))))
      (message "❌ Install failed: %s" event))))

;;;###autoload
(defun tidal-install-bash-script ()
  "Install the Tidal executable bash script in `tidal-install-bin-dir'."
  (interactive)
  (unless (file-directory-p tidal-install-bin-dir)
    (make-directory tidal-install-bin-dir t))
  (if (file-directory-p tidal-install-bin-dir)
    (progn
      (with-temp-file tidal-install-bash-script
        (insert tidal-install-bash-script-string))
      (set-file-modes tidal-install-bash-script #o755)
      (message "✅ Tidal bash script installed at %s"
        tidal-install-bash-script))
    (message "❌ Error: Could not create directory %s" tidal-install-bin-dir)))

;;;###autoload
(defun tidal-install-ghci-script ()
  "Install the loadme.ghci boot file in `tidal-install-dir'.
If `tidal-install-dir' does not exist, it tries to install the repo first."
  (interactive)
  (unless (file-directory-p tidal-install-dir)
    (tidal-install-repo))
  (let ((ghci-path
          (expand-file-name "loadme.ghci" tidal-install-dir)))
    (with-temp-file ghci-path
      (insert tidal-install-ghci-script-string))
    (message "✅ Tidal GHCi script installed at %s" ghci-path)))

;;;###autoload
(defun tidal-install-scripts ()
  "Install both bash and GHCi scripts."
  (interactive)
  (tidal-install-bash-script)
  (tidal-install-ghci-script))

;;;###autoload
(defun tidal-install ()
  "Perform the complete Tidal installation.
This chains: clone -> build -> script installation."
  (interactive)
  (message "🚀 Starting Tidal installation...")
  (tidal-install-build)
  (tidal-install-scripts))

;;;;

(defun tidal-quit-install-buffer ()
  "Close the Tidal installation buffer if it exists and delete its window."
  (interactive)
  (let ((buffer (get-buffer tidal-install-buffer)))
    (and buffer
      (let ((window (get-buffer-window buffer)))
        (and window (quit-window t window))
        (and buffer (buffer-live-p buffer) (kill-buffer buffer))))))
(defalias 'quit-install-buf 'tidal-quit-install-buffer)

(defun tidal-clean-installation ()
  "Remove Tidal installation files and directories."
  (interactive)
  (when (file-directory-p tidal-install-dir)
    (delete-directory tidal-install-dir t))
  (when (file-exists-p tidal-install-bash-script)
    (delete-file tidal-install-bash-script))
  (let ((ghci-path (expand-file-name "loadme.ghci"
                     tidal-install-haskell-dir)))
    (when (file-exists-p ghci-path)
      (delete-file ghci-path)))
  (message "🧹 Tidal installation cleaned."))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(defvar tidal-install-url "https://github.com/tidalcycles/Tidal/archive/refs/heads/main.tar.gz"
  "URL to download the TidalCycles source code.")

(defconst tidal-install-bash-script-string
  (format "#!/bin/bash
PACK=%s
VERSION=%s
PACKPATH=$HOME/.local/share/haskell/${PACK}-${VERSION}
cd $PACKPATH
cabal repl --repl-options=\"-ghci-script BootTidal.hs\" --repl-options=-Wno-missing-home-modules"
    tidal-install-name
    tidal-install-version)
  "Content of the Tidal executable bash script.")

(defconst tidal-install-ghci-script-string
  ":script BootTidal.hs
:set prompt \"\\4\"
"
  "Template for the loadme.ghci file with Emacs support.")


(provide 'tidal-install)
;;; tidal-install.el ends here
