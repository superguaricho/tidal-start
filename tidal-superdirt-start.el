;;; tidal-superdirt-start.el --- SuperDirt initialization for sclang in Emacs -*- lexical-binding: t -*-
;;
;; Filename: tidal-superdirt-start.el
;; Description: SuperDirt initialization for sclang in Emacs
;; Author: Numa Tortolero
;; Maintainer: Numa Tortolero
;; Created: vie ene 23 22:36:06 2026 (-0400)
;; URL: https://github.com/superguaricho/tidal-start
;; Keywords: (Emacs SuperCollider SuperDirt OSC)
;; Compatibility: Emacs 27.1 and later
;;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;
;;; Commentary:
;;   This Emacs Lisp file provides initialization for SuperDirt
;;   when using SuperCollider (sclang) within Emacs. It includes
;;   functions to start SuperDirt with enhanced memory settings,

;;   set up an OSC listener in Emacs to monitor SuperDirt's status,
;;   and display notifications when SuperCollider and SuperDirt
;;   are ready.
;;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;; Code:

(require 'sclang)
(require 'tidal-osc)
(require 'tidal-superdirt-install)

(declare-function haskell-interactive-switch "haskell")

(add-to-list 'load-path
  (file-name-directory (or load-file-name buffer-file-name)))

(setq sclang-show-workspace-on-startup nil)

(defvar tidal-superdirt-startup-functions nil
  "List of functions to run when SuperDirt starts up.")

;; -----------------------------------------------------------------------------
;; OSC Monitor for SuperDirt
;; -----------------------------------------------------------------------------

(defvar tidal-emacs-osc-server nil)
(defvar tidal-superdirt-boot-hook nil)
(defvar tidal-osc-server nil
  "OSC server process in Emacs for SuperDirt communication.")

(defun tidal-on-superdirt-ready-osc ()
  "Action when Emacs receives OSC from SuperDirt."
  (message "📡 OSCSIGNAL -> SuperDirt is READY! 📡")
  (beep)
  (and tidal-superdirt-startup-functions
    (mapc #'funcall tidal-superdirt-startup-functions)))

(defun tidal-remove-emacs-osc-listener ()
  "Stop the OSC listener in Emacs on port 7777."
  (interactive)
  (and (get-process "OSCserver")
    (ignore-errors (delete-process "OSCserver")))
  (and tidal-osc-server
    (process-status tidal-osc-server)
    (delete-process tidal-osc-server)))

(defun tidal-start-emacs-osc-listener ()
  "Restart the OSC listener in Emacs on port 7777."
  (interactive)
  (tidal-remove-emacs-osc-listener)
  (message "👂 Emacs: Starting OSC listener on port 7777...")
  (setq tidal-osc-server
    (osc-make-server "127.0.0.1" 7777
      (lambda (path &rest args)
        (cond
          ((string= path "/superdirt/ready")
            (run-hooks 'tidal-superdirt-boot-hook)))))))

(add-hook 'tidal-superdirt-boot-hook #'tidal-on-superdirt-ready-osc)

;;;###autoload
(defun tidal-start-superdirt ()
  "Start SuperDirt with extended memory options."
  (interactive)
  (remove-hook 'sclang-library-startup-hook 'tidal-start-superdirt)
  (tidal-start-emacs-osc-listener)
  (sclang-eval-string
    "(
    s.options.memSize = 8192 * 128;

    // We increase interconnect buffers to avoid 'exceeded number of interconnect buffers'
    s.options.numWireBufs = 256;

    // More global buffers if needed
    s.options.numBuffers = 1024 * 256;

    // Increase maximum nodes
    s.options.maxNodes = 1024 * 32;

    // Set server latency to a safe value (0.5 for slower hardware)
    s.latency = 0.5;

    s.waitForBoot {
        \"-> Server booted successfully.\".postln;
        \"-> Starting SuperDirt...\".postln;

        ~dirt = SuperDirt(2, s);
        ~dirt.loadSynthDefs;
        ~dirt.loadSoundFiles;

        s.sync;

        ~dirt.start(57120, 0 ! 12);

        NetAddr(\"127.0.0.1\", 7777).sendMsg(\"/superdirt/ready\");
        \"-> SuperDirt started successfully.\".postln;
    };
    )"))


(provide 'tidal-superdirt-start)
;;; tidal-superdirt-start.el ends here
