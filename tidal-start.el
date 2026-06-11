;;; tidal-start.el --- TidalCycles startup (Synchronized) -*- lexical-binding: t -*-
;;
;; Filename: tidal-start.el
;; Description: TidalCycles startup (Synchronized)
;; Author: Numa Tortolero
;; created: vie ene 23 22:36:06 2026 (-0400)
;; Version: 0.1.0
;; Package-Requires: ((osc "0.4") (haskell-mode "17.5"))
;; url: https://github.com/superguaricho/tidal-start
;; keywords: (emacs supercollider superdirt osc)
;; compatibility: emacs 27.1 and later
;;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;
;;; commentary:
;;   This Emacs Lisp file provides functions to start TidalCycles
;;       in a synchronized manner using ghci through haskell-live.
;;       It includes functions to initialize TidalCycles, send
;;       commands to it, and manage the ghci session.
;;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;
;; This program is free software: you can redistribute it and/or modify
;; it under the terms of the gnu general public license as published by
;; the free software foundation, either version 3 of the license, or (at
;; your option) any later version.
;;
;; This program is distributed in the hope that it will be useful, but
;; without any warranty; without even the implied warranty of
;; merchantability or fitness for a particular purpose.  See the gnu
;; general public license for more details.
;;
;; You should have received a copy of the gnu general public license
;; along with gnu emacs.  if not, see <https://www.gnu.org/licenses/>.
;;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;; code:

(add-to-list 'load-path
  (file-name-directory (or load-file-name buffer-file-name)))

(require 'haskell-live)
(require 'sclang)
(require 'tidal-layouts nil t)
(require 'tidal-superdirt-start nil t)
(require 'tidal-install nil t)

(defgroup tidal-start nil
  "TidalCycles startup (Synchronized)."
  :group 'tidal-start)

(defcustom tidal-start-haskell-dir (expand-file-name "~/.local/share/haskell")
  "Base directory for local haskell projects."
  :type 'string
  :group 'tidal-start)

(defcustom tidal-start-version "1.10.1"
  "The version of tidalcycles to use."
  :type 'integer
  :group 'tidal-start)

(defcustom tidal-start-dir
  (expand-file-name
    (format "tidal-%s" tidal-start-version) tidal-start-haskell-dir)
  "The directory where tidalcycles is installed."
  :type 'string
  :group 'tidal-start)

(defvar tidal-start-session-name "tidalcycles"
  "Name of the tidalcycles session.")

(defun tidal-start-get-command ()
  (let ((script (expand-file-name "loadme.ghci" tidal-start-dir)))
    (if (file-exists-p script)
      (format ":script %s" script)
      (message
        "⚠️ loadme.ghci not found in %s. Run `tidal-install' to install tidalcycles."
        tidal-start-dir))))

(defvar tidal-start-command (tidal-start-get-command)
  "Command to load tidalcycles in ghci.")

(declare-function tidal-layouts-layout-3 "tidal-layouts" () t)

(defun tidal-start-up ()
  "This function run when ghci start. it use the command queue for sync."
  (let* ((session (haskell-live-get-session-by-name
                    tidal-start-session-name))
          (proc (and session (haskell-session-process session))))
    (if proc
      (haskell-process-queue-command
        proc
        (make-haskell-command
          :state proc
          :go
          (lambda (p)
            (message "⏳ loading %s..."
              (haskell-process-name (haskell-session-process session)))
            (haskell-process-send-string p tidal-start-command))
          :complete
          (lambda (_p _r)
            (tidal-layouts-layout-3)
            (message "🚀 %s started!"
              (haskell-process-name (haskell-session-process session))))))
      (message "⚠️ haskell process %s has not been found."
        (haskell-process-name (haskell-session-process session))))))

;;;###autoload
(defun tidal-start-run ()
  "Start tidalcycles through `haskell-live' with native sync.
You can run this function over a buffer in `haskell-mode' to
add it to a running tidalcycles session. If the session is not
running, it will be started automatically. This function will
not start sclang nor superdirt, so make sure to start them before
using it or use `tidal-start-sclang' to start everything together."
  (interactive)
  (let ((haskell-buffer (haskell-live-get-haskell-buffer)))
    (setq tidal-superdirt-startup-functions
      (delete 'tidal-start-run tidal-superdirt-startup-functions))
    (if (not (get-buffer (format "*%s*" tidal-start-session-name)))
      (let* ((session
               (haskell-live-get-session-by-name tidal-start-session-name))
              (proc (and session (haskell-session-process session))))
        (and proc (process-live-p (haskell-process-process proc))
          (kill-process (haskell-process-process proc)))
        (setq haskell-process-type 'cabal-repl)
        (message "🔄 starting %s session..." tidal-start-session-name)
        (if haskell-buffer
          (with-current-buffer haskell-buffer
            (haskell-live-process-start
              tidal-start-session-name
              tidal-start-dir
              nil
              'tidal-start-up))
          (haskell-live-process-start
            tidal-start-session-name
            tidal-start-dir
            nil
            'tidal-start-up)))
      (haskell-live-add-to-session tidal-start-session-name))))

;;;###autoload
(defalias 'tidal-run 'tidal-start-run)
(keymap-set haskell-mode-map "C-c y" #'tidal-start-run)

;;;###autoload
(defun tidal-start-sclang ()
  "Start sclang and tidal using osc synchronization."
  (interactive)
  (add-hook 'sclang-library-startup-hook #'tidal-start-superdirt 95)
  (add-to-list 'tidal-superdirt-startup-functions 'tidal-start-run t)
  (sclang-start))

;;;###autoload
(defalias 'tidal-start 'tidal-start-sclang)
(keymap-set haskell-mode-map "C-c C-y" #'tidal-start-sclang)

;;;

(defun kill-sc-buffers ()
  "Kill the supercollider buffers."
  (interactive)
  (let ((wsbuf (get-buffer "*sclang:workspace*"))
         (postbuf (get-buffer sclang-post-buffer)))
    (and wsbuf (kill-buffer wsbuf))
    (and postbuf (kill-buffer postbuf))))

(defun tidal-start-kill-sclang ()
  "Kill the supercollider system."
  (interactive)
  (sclang-kill)
  (kill-sc-buffers))

;;;###autoload
(defun tidal-start-kill-tidal ()
  "Kill sclang and the ghci tidalcycles session."
  (interactive)
  (let ((main-buffer (current-buffer)))
    (if (or (get-process sclang-process)
          (get-buffer sclang-post-buffer))
      (tidal-start-kill-sclang))
    (progn (select-window (tidal-layouts-get-main-window))
      (delete-other-windows))
    (if (get-buffer "*tidalcycles*")
      (kill-buffer (get-buffer "*tidalcycles*")))
    (switch-to-buffer main-buffer)))
(keymap-set haskell-mode-map "C-c k" #'tidal-start-kill-tidal)

(add-to-list 'auto-mode-alist '("\\.tidal\\'" . haskell-mode))

(provide 'tidal-start)
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;; tidal-start.el ends here
