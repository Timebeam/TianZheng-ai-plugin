;;; t20_wall_width_probe.lsp -- opt-in, real-instance probe for one straight wall.
;;;
;;; Run INSIDE Tianzheng/AutoCAD. Nothing is written until you explicitly set
;;; tzp:target-width to a positive real. Use only a disposable blank drawing
;;; containing one isolated, centered TDbWall.
;;;
;;; Read-only example (replace paths):
;;;   (setq tzp:handle "2CE" tzp:target-width nil
;;;         tzp:output "C:/Users/me/AppData/Local/Temp/tz_wall_width_probe.txt")
;;;   (load "C:/path/to/repro/t20_wall_width_probe.lsp")
;;;
;;; Omit tzp:handle to select one wall interactively. For the write check set
;;; tzp:target-width to the desired TOTAL width in drawing units (mm), e.g.
;;; 200.0 on a 240-wide centered sample. The script divides it by two and writes
;;; LeftWidth, RightWidth in that order. Both PUTs and Regen(1) share one undo
;;; mark. Inspect the log, then issue AutoCAD U once to undo the whole probe.
;;;
;;; Log tags: PUT-LeftWidth, PUT-RightWidth, AFTER-Regen, MODELSPACE-COUNT,
;;; READ-ONLY-COMPLETE, SKIPPED-<reason>, PROBE-ERROR-<stage>. This probe does
;;; not create walls, persist settings, synthesize undo, or promise rollback.
;;; It does not test openings, HoleArea, command fallbacks, axis grids, parking,
;;; external pywin32 dispatch, or save/reopen behavior.

(vl-load-com)

(defun tzp:pget (obj key / value)
  (if (not (vlax-property-available-p obj key))
    "MISSING"
    (progn
      (setq value (vl-catch-all-apply 'vlax-get-property (list obj key)))
      (if (vl-catch-all-error-p value)
        (strcat "ERROR: " (vl-catch-all-error-message value))
        value))))

(defun tzp:state (obj)
  (list (vla-get-Handle obj)
        (tzp:pget obj "LeftWidth")
        (tzp:pget obj "RightWidth")
        (tzp:pget obj "TotalWidth")
        (tzp:pget obj "Height")))

(defun tzp:valid-state-p (state)
  (and (numberp (nth 1 state)) (numberp (nth 2 state)) (numberp (nth 3 state))))

(defun tzp:log (tag state)
  (write-line (vl-prin1-to-string (cons tag state)) tzp:port))

(defun tzp:close-log ()
  (if tzp:port
    (progn (close tzp:port) (setq tzp:port nil))))

(defun tzp:resolve (handle / en)
  (if (and (= (type handle) 'STR) (/= handle ""))
    (progn
      (setq en (handent handle))
      (if en (vlax-ename->vla-object en)))
    (progn
      (setq en (car (entsel "\nSelect one isolated centered straight TDbWall: ")))
      (if en (vlax-ename->vla-object en)))))

(defun *error* (message)
  (if tzp:port
    (progn
      (write-line (strcat "PROBE-ERROR *error*: " message) tzp:port)
      (tzp:close-log)))
  (princ))

(if (null tzp:output)
  (setq tzp:output "tz_wall_width_probe.txt"))

(setq tzp:port (open tzp:output "w"))

(if (null tzp:port)
  (princ "\nTZ_WALL_WIDTH_PROBE_FAILED: cannot open output file.\n")
  (progn
    (setq tzp:acad (vlax-get-acad-object)
          tzp:doc (vla-get-ActiveDocument tzp:acad)
          tzp:obj (tzp:resolve tzp:handle))

    (if (null tzp:obj)
      (tzp:log "PROBE-ERROR-NO-WALL" (list tzp:output))
      (progn
        (setq tzp:before (tzp:state tzp:obj))
        (tzp:log "START"
                 (append tzp:before
                         (list (vla-get-ObjectName tzp:obj)
                               (getvar "DWGNAME")
                               (vla-get-Count (vla-get-ModelSpace tzp:doc))
                               tzp:output)))
        (cond
          ((not (tzp:valid-state-p tzp:before))
           (tzp:log "SKIPPED-NOT-NUMERIC-OR-MISSING-WIDTH" tzp:before))
          ((null tzp:target-width)
           (tzp:log "READ-ONLY-COMPLETE" tzp:before))
          ((not (and (= (type tzp:target-width) 'REAL) (> tzp:target-width 0.0)))
           (tzp:log "SKIPPED-TARGET-NOT-POSITIVE-REAL" tzp:before))
          ((not (and (equal (nth 1 tzp:before) (nth 2 tzp:before) 0.01)
                     (equal (+ (nth 1 tzp:before) (nth 2 tzp:before)) (nth 3 tzp:before) 0.01)))
           (tzp:log "SKIPPED-NOT-CENTERED-OR-WIDTH-MISMATCH" tzp:before))
          (T
           ;; Explicit opt-in write: only an isolated centered sample.
           (setq tzp:half (/ tzp:target-width 2.0)
                 tzp:failed nil)
           (vla-StartUndoMark tzp:doc)
           (foreach pair (list (list "LeftWidth" tzp:half)
                               (list "RightWidth" tzp:half))
             (setq tzp:result
                   (vl-catch-all-apply 'vlax-put-property
                                       (list tzp:obj (car pair) (cadr pair))))
             (tzp:log (strcat "PUT-" (car pair)) (tzp:state tzp:obj))
             (if (vl-catch-all-error-p tzp:result)
               (progn
                 (setq tzp:failed tzp:result)
                 (write-line
                   (strcat "PROBE-ERROR-PUT: " (vl-catch-all-error-message tzp:result))
                   tzp:port))))
           (if (null tzp:failed)
             (progn
               (vla-Regen tzp:doc 1)
               (tzp:log "AFTER-Regen" (tzp:state tzp:obj))
               (tzp:log "MODELSPACE-COUNT"
                        (list (vla-get-Count (vla-get-ModelSpace tzp:doc)))))
             (tzp:log "REGEN-SKIPPED-AFTER-PUT-ERROR" (tzp:state tzp:obj)))
           ;; The operator can issue U once; the probe does not call undo.
           (vla-EndUndoMark tzp:doc)))))

    (tzp:close-log)
    (princ "\nTZ_WALL_WIDTH_PROBE_OK: inspect the log file before issuing U or saving.\n")))

(princ)
