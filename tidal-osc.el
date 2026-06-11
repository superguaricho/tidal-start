;;; tidal-osc.el --- OSC communication for SuperCollider in Emacs

;; Author: Numa Tortolero
;; Package-Requires: (osc)
;; Keywords: SuperCollider, OSC, Audio

;;; Commentary:
;; This file provides functions to communicate with SuperCollider's
;; synthesis server (scsynth) directly via OSC from Emacs Lisp.

;;; Code:

(require 'osc)
(require 'sclang)

(defgroup tidal-osc nil
  "OSC communication for SuperCollider."
  :group 'tidal)

(defcustom tidal-osc-scsynth-port 57110
  "Default port for SuperCollider's scsynth server."
  :type 'integer
  :group 'tidal-osc)

(defcustom tidal-osc-scsynth-host "127.0.0.1"
  "Default host for SuperCollider's scsynth server."
  :type 'string
  :group 'tidal-osc)

(defvar tidal-osc--client nil
  "Internal OSC client process for scsynth.")

(defun tidal-osc-get-client ()
  "Get or create the OSC client for scsynth."
  (unless (and tidal-osc--client
            (process-live-p tidal-osc--client))
    (setq tidal-osc--client
      (osc-make-client tidal-osc-scsynth-host
        tidal-osc-scsynth-port)))
  tidal-osc--client)

;;;###autoload
(defun tidal-osc-play-default (&optional freq)
  "Produce a 3-second sound using SuperCollider's default oscillator.
FREQ defaults to 440Hz if not specified."
  (interactive "P")
  (let* ((client (tidal-osc-get-client))
          (node-id 1001) ; Unique ID for this synth node
          (frequency (or freq 440)))

    ;; Send /s_new message: [synthName, nodeID, addAction, targetID, args...]
    ;; addAction 1 = add to head of group
    ;; targetID 1 = default group
    (osc-send-message client "/s_new" "default" node-id 1 1
      "freq" (float frequency)
      "amp" 0.2
      "gate" 1)

    (message "🔊 Playing default synth at %dHz for 3 seconds..." frequency)

    ;; Schedule the release after 3 seconds
    (run-at-time 3 nil
      (lambda (c nid)
        (osc-send-message c "/n_set" nid "gate" 0)
        (message "🔇 Synth released."))
      client node-id)))

;;;###autoload
(defun tidal-osc-define-simple-synth ()
  "Define a simple sine synth in SuperCollider from Emacs."
  (interactive)
  (sclang-eval-string
    "(
    SynthDef(\"emacs_sine\", { |out=0, freq=440, amp=0.2, gate=1|
        var env = EnvGen.kr(Env.asr(0.01, 1, 0.1), gate, doneAction: 2);
        var sig = SinOsc.ar(freq) * env * amp;
        Out.ar(out, sig ! 2);
    }).add;
    \"🎹 [Emacs] SynthDef 'emacs_sine' has been added to the server.\".postln;
    )")
  (message "🎹 Sending SynthDef 'emacs_sine' to SuperCollider..."))

;;;###autoload
(defun tidal-osc-play-simple-synth (&optional freq)
  "Play the custom \\emacs_sine synth for 3 seconds.
Optional FREQ defaults to 440Hz if not specified."
  (interactive "P")
  (let* ((client (tidal-osc-get-client))
          (node-id 2001)
          (frequency (or freq 440)))

    ;; Create the synth
    (osc-send-message client "/s_new" "emacs_sine" node-id 1 1
      "freq" (float frequency)
      "amp" 0.3
      "gate" 1)

    (message "🎶 Playing \\emacs_sine at %dHz..." frequency)

    ;; Release after 3 seconds
    (run-at-time 3 nil
      (lambda (c nid)
        (osc-send-message c "/n_set" nid "gate" 0)
        (message "🔇 \\emacs_sine released."))
      client node-id)))

(defun tidal-osc-panic ()
  "Stop all sounds, free all nodes, and stop all sequences."
  (interactive)
  (let ((client (tidal-osc-get-client)))
    ;; 1. Stop Elisp-side sequencer if it exists
    (when (fboundp 'tidal-seq-stop)
      (tidal-seq-stop))

    ;; 2. Stop any Tidal-like patterns if they exist
    (when (fboundp 'hush)
      (hush))

    ;; 3. Free ALL nodes on the server (starting from root node 0)
    (osc-send-message client "/g_freeAll" 0)

    ;; 4. Clear server-side scheduler
    (osc-send-message client "/clearSched")

    ;; 5. Recreate default group (1) and any other essential SuperDirt groups
    ;; Recreating group 1 under the root node 0
    (osc-send-message client "/g_new" 1 0 0)

    (message "🔇 TOTAL PANIC: Server cleaned and reset (Group 1 restored).")))

(provide 'tidal-osc)
;;; tidal-osc.el ends here
