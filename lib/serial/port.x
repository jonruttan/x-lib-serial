; # x-lib-serial -- serial ports
;
; ## serial/port.x -- a serial port: opened, set, its lines, and given back
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; A port is opened read-write, not as this process's controlling
; terminal, and without waiting for a carrier.  It is then set to the
; speed both ways, 8 data bits, no parity and one stop bit, with no flow
; control, the modem lines ignored, and every byte passed through as it
; is in both directions.  Reads then wait again: a program polls before
; it reads.  An open port is claimed with TIOCEXCL until it is closed, so a
; second program is refused it rather than given some of its bytes.
;
; The settings it had are kept, and put back when it is closed, all but
; HUPCL, which stays off: closing the port leaves DTR and RTS as they
; are, so closing does not reset a board wired to them.  Opening it can:
; the kernel raises both on every open, and an FTDI adapter's driver first
; resets the adapter, which drops them (Linux's ftdi_sio.h, "Reset SIO").
;
; A port's modem lines are read with TIOCMGET and set with TIOCMBIS and
; TIOCMBIC.  ioctl goes as a syscall, as x/repl/term's measure reaches
; it: ioctl is variadic, and on Apple arm64 the fixed-signature ffi door
; does not put its argument where the kernel reads it.  The requests are
; Darwin's sys/ttycom.h, TIOCMGET _IOR('t', 106, int), TIOCMBIS
; _IOW('t', 108, int) and TIOCMBIC _IOW('t', 107, int), and Linux's
; asm-generic/ioctls.h, 0x5415, 0x5416 and 0x5417.  TIOCEXCL and TIOCNXCL
; are _IO('t', 13) and _IO('t', 14), and 0x540C and 0x540D.  The line bits
; are the same on both: ttycom.h's TIOCM_DTR 0002, TIOCM_RTS 0004, TIOCM_CTS 0040,
; TIOCM_CAR 0100, TIOCM_RNG 0200 and TIOCM_DSR 0400, octal, as
; asm-generic/termios.h has them in hex.  A break is tcsendbreak's.

(module serial/port)
(import x/type/class)
(import x/sys/file)
(import x/sys/posix)
(import x/repl/term)
(import x/platform/syscall)
(import x/core/doors str-make str->ptr ptr-ref ptr-set! ptr-call mem-set ffi-dlopen ffi-dlsym)

(def %sp-tiocmget (match (os-darwin? 0x4004746a) (#t 0x5415)))
(def %sp-tiocmbis (match (os-darwin? 0x8004746c) (#t 0x5416)))
(def %sp-tiocmbic (match (os-darwin? 0x8004746b) (#t 0x5417)))
(def %sp-tiocexcl (match (os-darwin? 0x2000740d) (#t 0x540c)))
(def %sp-tiocnxcl (match (os-darwin? 0x2000740e) (#t 0x540d)))
(def %sp-ebusy 16)   ; EBUSY, the same number on both
(def %sp-bits
  (list (pair (lit dtr) 0x2) (pair (lit rts) 0x4) (pair (lit cts) 0x20)
        (pair (lit dsr) 0x100) (pair (lit cd) 0x40) (pair (lit ri) 0x80)))

; The modes a port is set to at BAUD, by Term's names.
(def %sp-modes
  (fn (_ baud)
    (list (pair (lit ispeed) baud) (pair (lit ospeed) baud)
      (pair (lit cs8) #t) (pair (lit parenb) #f) (pair (lit cstopb) #f) (pair (lit crtscts) #f)
      (pair (lit clocal) #t) (pair (lit cread) #t) (pair (lit hupcl) #f)
      (pair (lit ignbrk) #f) (pair (lit brkint) #f) (pair (lit parmrk) #f) (pair (lit istrip) #f)
      (pair (lit inlcr) #f) (pair (lit igncr) #f) (pair (lit icrnl) #f)
      (pair (lit ixon) #f) (pair (lit ixoff) #f) (pair (lit ixany) #f)
      (pair (lit opost) #f)
      (pair (lit echo) #f) (pair (lit echonl) #f) (pair (lit icanon) #f) (pair (lit isig) #f) (pair (lit iexten) #f)
      (pair (lit vmin) 1) (pair (lit vtime) 0))))

(def %sp-baud?
  (fn (_ baud) (match ((< 0 baud) (List any? (fn (_ b) (= b baud)) (Term bauds))) (#t #f))))

(def %sp-refuse (fn (_ path text) (Err raise (lit io) (Str8 append path ": " text) ())))

; ioctl REQUEST on FD with a 4-byte word W: whether it was taken.
(def %sp-ioctl
  (fn (_ fd request w)
    (def id (syscall-id (lit ioctl)))
    (match ((< id 0) #f) (#t (<= 0 (Sys %sign-fold (syscall id fd request w)))))))

; The port claimed, or given up: while it is claimed the kernel refuses
; another open of it, root's aside.  Two readers of one port each take
; some of its bytes.  A device that has no claim to give is opened as it
; is; a macOS pseudo-terminal takes one and refuses nobody.
(def %sp-claim! (fn (_ fd) (%sp-ioctl fd %sp-tiocexcl 0)))
(def %sp-unclaim! (fn (_ fd) (%sp-ioctl fd %sp-tiocnxcl 0)))

(def %sp-open
  (fn (_ path baud)
    (match ((%sp-baud? baud) ()) (#t (%sp-refuse path "no such speed")))
    (def fd (File open path (list (lit rdwr) (lit noctty) (lit nonblock))))
    (match ((< fd 0) (%sp-refuse path (match ((= (Err errno-of fd) %sp-ebusy) "in use by another program")
                                             (#t "cannot open"))))
           (#t ()))
    (def saved (Term settings fd))
    (match ((null? saved) (do (File close fd) (%sp-refuse path "not a terminal"))) (#t ()))
    (%sp-claim! fd)
    (match ((Term modes! fd (%sp-modes baud)) ())
           (#t (do (%sp-unclaim! fd) (File close fd) (%sp-refuse path "settings refused"))))
    (Sys nonblock! fd #f)
    (pair fd saved)))

(def %sp-close
  (fn (_ port)
    (Term setting! (rest port) (lit hupcl) #f)
    (Term apply! (first port) (rest port))
    (%sp-unclaim! (first port))
    (File close (first port))))

(def %sp-word (fn (_) ((fn (_ w) (do (mem-set (str->ptr w) 0 8) w)) (str-make 8))))

(def %sp-lines
  (fn (_ port)
    (def w (%sp-word))
    (match ((%sp-ioctl (first port) %sp-tiocmget w)
             ((fn (_ bits)
                (List map (fn (_ b) (first b)) (List filter (fn (_ b) (not (= 0 (& bits (rest b))))) %sp-bits)))
              (ptr-ref (str->ptr w) 0 4)))
           (#t ()))))

(def %sp-line!
  (fn (_ port line on)
    (def b (match ((eq? line (lit dtr)) (List find (fn (_ r) (eq? (first r) line)) %sp-bits))
                  ((eq? line (lit rts)) (List find (fn (_ r) (eq? (first r) line)) %sp-bits))
                  (#t ())))
    (match ((null? b) #f)
           (#t ((fn (_ w)
                  (do (ptr-set! (str->ptr w) 0 (rest b) 4)
                      (%sp-ioctl (first port) (match (on %sp-tiocmbis) (#t %sp-tiocmbic)) w)))
                (%sp-word))))))

; tcsendbreak is looked up at each break: a library handle is a fact of
; the process, and a state image carries the heap of the one that wrote it.
(def %sp-break!
  (fn (_ port)
    (def f (ffi-dlsym (ffi-dlopen () 1) "tcsendbreak"))
    (match ((null? f) #f) (#t (<= 0 (Sys %sign-fold (ptr-call f (first port) 0)))))))

(def-class Serial ()
  (doc "A serial port: opened at a speed, 8 data bits, no parity, one stop bit and no flow control, every byte passed as it is; its modem lines read and set; a break; and its settings given back on close."
    (example "(Serial baud? 9600)" "#t")
    (see open) (see close) (see lines) (see line!) (see break!))
  (static
    (method open (self (param path STRING "The device, as /dev/ttyUSB0 or /dev/cu.usbserial-A105QHUK")
                       (param baud INTEGER "The speed, one of (Term bauds)"))
      (doc "The port at PATH opened and set to BAUD 8N1, raw, no flow control, the modem lines ignored and HUPCL off, and claimed, so that until it is closed another open of it is refused, but for root: (FD . SAVED), SAVED the settings it had. Opening can reset a board wired to DTR or RTS, however the port was last closed. Raises a label 'io naming PATH when BAUD is no speed, or PATH cannot be opened, is in use by another program, is not a terminal, or will not take the settings."
        (returns PAIR "The port")
        (sample "(Serial open \"/dev/ttyUSB0\" 9600)" "(5 . SETTINGS)"))
      (%sp-open path baud))
    (method close (self (param port PAIR "A port, as open answers it"))
      (doc "PORT given back: the settings it had, HUPCL off so DTR and RTS stay as they are, its claim dropped, then closed."
        (returns ANY "nil")
        (see open))
      (%sp-close port))
    (method fd (self (param port PAIR "A port"))
      (doc "PORT's descriptor, to read, write and poll."
        (returns INTEGER "The descriptor")
        (example "(Serial fd (pair 5 ()))" "5"))
      (first port))
    (method baud (self (param port PAIR "A port"))
      (doc "PORT's speed now, in baud."
        (returns INTEGER "The speed"))
      (Term setting (Term settings (first port)) (lit ospeed)))
    (method baud? (self (param baud INTEGER "A speed"))
      (doc "Whether BAUD is a speed a port can be set to: one this OS has a code for, and not 0, which hangs the line up."
        (returns BOOL "Whether it is")
        (example "(Serial baud? 9600)" "#t")
        (example "(Serial baud? 0)" "#f")
        (example "(Serial baud? 9601)" "#f"))
      (%sp-baud? baud))
    (method modes (self (param baud INTEGER "A speed"))
      (doc "The modes open sets at BAUD, as Term modes! takes them."
        (returns LIST "(NAME . VALUE) pairs")
        (example "(first (Serial modes 9600))" "('ispeed . 9600)"))
      (%sp-modes baud))
    (method lines (self (param port PAIR "A port"))
      (doc "The modem lines that are on, from TIOCMGET: of dtr, rts, cts, dsr, cd and ri, in that order. Answers nil where there are none, as on a pseudo-terminal, or the descriptor is no terminal."
        (returns LIST "The lines that are on")
        (see line!)
        (example "(Serial lines (pair -1 ()))" "")
        (sample "(Serial lines port)" "('dtr 'rts 'cts), at a serial port"))
      (%sp-lines port))
    (method line! (self (param port PAIR "A port") (param line SYMBOL "dtr or rts")
                        (param on BOOL "#t to raise the line, #f to drop it"))
      (doc "Raise or drop the output line LINE, dtr or rts, with TIOCMBIS or TIOCMBIC, the others left as they are. Answers #f when LINE is another name, or the change is refused."
        (returns BOOL "Whether the line was set")
        (see lines)
        (example "(Serial line! (pair -1 ()) 'dtr #t)" "#f")
        (example "(Serial line! (pair -1 ()) 'cts #t)" "#f")
        (sample "(Serial line! port 'dtr #f)" "#t, at a serial port, which then has no dtr in (Serial lines port)"))
      (%sp-line! port line on))
    (method break! (self (param port PAIR "A port"))
      (doc "Send a break: the line held at zero for tcsendbreak's default time, at least a quarter of a second and at most half of one. Answers #f when the break is refused."
        (returns BOOL "Whether the break was sent")
        (example "(Serial break! (pair -1 ()))" "#f"))
      (%sp-break! port))))

(provide serial/port Serial)
