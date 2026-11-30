; # x-lib-serial -- serial ports
;
; ## tests/harness.x -- what the spec harness adds to the dialect
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; The bundle kit's generator writes tests/lib/harness.gen.x: the dialect
; bundle.xon declares, the bundle's lib/ on the import path, then this file.
; A pseudo-terminal's slave stands in for a port: it takes a port's
; settings, and has no modem lines.

(import x/sys/file)
(import x/sys/pty)
(import serial/port Serial)

; A pseudo-terminal: (MASTER . SLAVE-PATH).
(def spec-pty (fn (_) (Pty open)))
